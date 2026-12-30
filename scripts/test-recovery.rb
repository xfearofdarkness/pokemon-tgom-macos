# frozen_string_literal: true
# Invoked by test-smoke.rb. Use temporary files and synthetic archives only.
require "digest"
require "rbconfig"

section "Save rotation and interrupted map writes"

Dir.mktmpdir("tg-recovery") do |tmp|
  root = File.join(tmp, "checkout")
  game = File.join(root, "game", "Pokemon TGOM 4.2.3")
  FileUtils.mkdir_p(File.join(game, "Data"))
  %w[scripts game-overlay patches].each { |dir| FileUtils.cp_r(File.join(ROOT, dir), root) }
  scripts = File.join(root, "scripts")
  support = File.join(tmp, "runtime")
  env = { "TGOM_SUPPORT" => support, "MKXP_APP" => nil, "MKXP_BIN" => nil,
          "TGOM_PROFILE" => nil, "TGOM_SOUNDFONT" => nil, "TGOM_SMOKE" => nil }
  run = lambda do |*args|
    msg, status = Open3.capture2e(env, *args)
    raise "#{args.first} failed: #{msg}" unless status.success?
    msg
  end
  save = File.join(game, "Game.rxdata")
  tool = File.join(scripts, "save.sh")
  6.times do |n|
    File.binwrite(save, "save-#{n}")
    run.call(tool, "backup")
  end
  run.call(tool, "backup")
  snapshots = Dir[File.join(root, "backups", "*.rxdata")].sort
  if snapshots.map { |f| File.read(f) } == (1..5).map { |n| "save-#{n}" }
    pass "five saves retained, duplicate and oldest skipped"
  else
    fail "save rotation", snapshots.inspect
  end
  File.write(save, "latest")
  run.call(tool, "restore", File.basename(snapshots.first))
  if File.read(save) == "save-1" && File.read(File.join(root, "backups", "Game-00000007.rxdata")) == "latest"
    pass "restore protects current save even when restoring the oldest"
  else
    fail "restore lost a save"
  end

  map = File.join(game, "Data", "Map001.rxdata")
  patch = File.join(scripts, "patch-map001-gender.rb")
  run.call(RbConfig.ruby, "-e", <<~'CODE', map)
    module RPG
      class Map; attr_accessor :events; end
      class Event; attr_accessor :pages; class Page; attr_accessor :list; end; end
      class EventCommand; attr_accessor :code, :parameters; end
    end
    m = RPG::Map.new
    event = RPG::Event.new
    page = RPG::Event::Page.new
    cmd = RPG::EventCommand.new
    cmd.code, cmd.parameters = 231, [5, "trainer000", 1, 0, -180, 178]
    page.list, event.pages, m.events = [cmd], [page], { 1 => event }
    File.binwrite(ARGV.first, Marshal.dump(m))
  CODE
  original = File.binread(map)
  fault = 'File.define_singleton_method(:rename) { |*| exit!(77) }; load ARGV.shift'
  _, status = Open3.capture2e(RbConfig.ruby, "-e", fault, patch, map)
  if status.exitstatus == 77 && File.binread(map) == original
    pass "interrupted map replacement leaves the original intact"
  else
    fail "map write interruption"
  end
  run.call(RbConfig.ruby, patch, map)
  if File.binread(map) != original && run.call(RbConfig.ruby, patch, map).include?("already OK")
    pass "map edit retries successfully and is idempotent"
  else
    fail "map recovery"
  end

  section "Pinned installer and diagnostics"
  File.write(File.join(game, "Data", "Scripts.rxdata"), "fixture")
  downloads = File.join(support, "downloads")
  FileUtils.mkdir_p(downloads)
  File.write(File.join(support, "GMGSx.SF2"), "optional fixture")
  pointer = File.join(support, "active-runtime")
  File.write(pointer, "runtime.OLD123\n")
  previous = File.join(support, "runtime.OLD123")
  FileUtils.mkdir_p(previous)
  File.write(File.join(previous, "sentinel"), "old runtime")
  setup = File.join(scripts, "setup-mkxpz.sh")
  installer = File.read(setup)
  engine = "Z-universal.app/Contents/MacOS/Z-universal"
  FileUtils.mkdir_p(File.dirname(File.join(tmp, engine)))
  FileUtils.mkdir_p(File.join(tmp, "kawariki"))
  File.write(File.join(tmp, "kawariki", "preload.rb"), "# fixture")
  File.write(File.join(tmp, engine), <<~'SH')
    #!/bin/bash
    [[ ! -e Game.rxdata ]] || exit 13
    echo "failed=$FAKE_FAILURE" > "$TGOM_LOGS/smoke_boot_result.txt"
  SH
  # Only change the pins in the test copy to match local synthetic archives.
  %w[engine kaw].zip(["Z-universal.app", "kawariki"]).each do |name, folder|
    id = installer[/^#{name}_id=(\d+)/, 1]
    archive = File.join(downloads, id)
    Dir.chdir(tmp) { run.call("zip", "-qr", "#{archive}.zip", folder) }
    File.rename("#{archive}.zip", archive)
    installer.sub!(/^#{name}_sha=.*/, "#{name}_sha=#{Digest::SHA256.file(archive).hexdigest}")
  end
  File.write(setup, installer)
  env["FAKE_FAILURE"] = "true"
  msg, status = Open3.capture2e(env, setup)
  if !status.success? && msg.include?("Boot failed") && File.read(pointer).strip == "runtime.OLD123" &&
     !File.exist?(File.join(game, "mkxp.json"))
    pass "failed candidate cannot change the active runtime or game config"
  else
    fail "failed boot activation", msg
  end
  env["FAKE_FAILURE"] = "false"
  run.call(setup)
  selected = File.read(pointer).strip
  if selected != "runtime.OLD123" && File.read(File.join(previous, "sentinel")) == "old runtime" &&
     File.read(save) == "save-1" && File.read(File.join(game, "mkxp.json")).include?(selected)
    pass "tested candidate activated, previous version and save preserved"
  else
    fail "candidate activation"
  end
  File.write(File.join(downloads, installer[/^engine_id=(\d+)/, 1]), "corrupt")
  msg, status = Open3.capture2e(env, setup, "--reinstall")
  if !status.success? && msg.include?("Checksum mismatch") && File.read(pointer).strip == selected
    pass "bad checksum stops installation before extraction"
  else
    fail "bad checksum accepted", msg
  end
  log = File.join(root, "logs", "mkxpz_run.log")
  File.write(log, "Path cache completed.\n" + "Warning: Trainer PrivateName at #{tmp}\n" * 3)
  File.write(File.join(game, "errorlog.txt"), "Exception: NoMethodError\r\nMessage: PrivateName\nException: PrivateName\n")
  doctor = File.join(scripts, "doctor.sh")
  report = run.call(doctor, "--redact")
  if report.include?("3x Other warning") && report.include?("engine path cache") &&
      report.include?("1x NoMethodError") && !report.include?("PrivateName") && !report.include?(tmp)
    pass "redacted report retains counts and last stage without names or paths"
  else
    fail "diagnostic redaction", report
  end
  File.write(File.join(game, "map_fix.kawariki.rb"), "# stale")
  report, status = Open3.capture2e(env, doctor)
  if !status.success? && report.include?("CHECK  map_fix.kawariki.rb") && report.include?(selected)
    pass "doctor reports active path and stale overlays"
  else
    fail "missing stale overlay warning", report
  end
end
