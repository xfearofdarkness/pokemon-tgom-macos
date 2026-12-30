# frozen_string_literal: true
# Called by test-smoke.rb before loading the compatibility shims.
require "tmpdir"
require "open3"

section "Launcher in a disposable install"

Dir.mktmpdir("tg-launcher") do |tmp|
  root = File.join(tmp, "Moved checkout")
  game = File.join(root, "game", "Pokemon TGOM 4.2.3")
  app = File.join(tmp, "Custom Engine.app")
  support = File.join(tmp, "Support")
  engine = File.join(app, "Contents", "MacOS", "Z-universal")
  sf = File.join(tmp, "Custom.sf2")
  FileUtils.mkdir_p([File.join(game, "Data"), File.dirname(engine), File.join(support, "kawariki")])
  %w[scripts game-overlay patches].each { |dir| FileUtils.cp_r(File.join(ROOT, dir), root) }
  File.write(File.join(game, "Data", "Scripts.rxdata"), "fixture")
  File.write(File.join(support, "kawariki", "preload.rb"), "# fixture")
  File.write(sf, "fixture")
  File.write(engine, <<~'SH')
    #!/bin/bash
    set -eu
    [[ "$1" == "$PWD" ]]
    if [[ "${TGOM_PROFILE:-}" == playtest ]]; then
      [[ ! -e Game.rxdata ]]
      echo "playtest only" > Game.rxdata
    fi
    if [[ -z "${TGOM_SMOKE:-}" ]]; then
      cmp -s Game.rxdata "$TGOM_BACKUPS/Game-00000001.rxdata" || exit 9
      echo "backup ready"
      exit 1
    fi
    if [[ "$RESULT" != "absent" ]]; then
      echo "failed=$RESULT" > "$TGOM_LOGS/smoke_boot_result.txt"
    fi
    exit "$STATUS"
  SH
  File.chmod(0755, engine)
  env = { "TGOM_SUPPORT" => support, "MKXP_APP" => app, "MKXP_BIN" => nil,
          "TGOM_SOUNDFONT" => sf, "TGOM_SMOKE" => "true" }
  run = lambda do |label, result, code, expected|
    vars = env.merge("RESULT" => result, "STATUS" => code.to_s)
    output, status = Open3.capture2e(vars, "/bin/bash", File.join(root, "scripts", "play.sh"))
    if status.exitstatus == expected && !File.exist?(File.join(root, "logs", "mkxp.pid"))
      pass label
    else
      fail label, output
    end
  end

  run.call("partial install repaired, successful smoke exits cleanly", "false", 0, 0)
  cfg = File.join(game, "mkxp.json")
  bundled = File.join(app, "Contents", "Game", "mkxp.json")
  settings = JSON.parse(File.read(cfg))
  if settings["gameFolder"] == game && settings["midiSoundFont"] == sf &&
      FileUtils.compare_file(cfg, bundled) && File.file?(File.join(support, "kawariki", "libs", "Win32API.rb"))
    pass "custom app, support and soundfont paths respected"
  else
    fail "custom setup paths", settings.inspect
  end

  [cfg, bundled].each { |path| File.write(path, File.read(path).gsub(root, "/old/checkout")) }
  run.call("stale smoke pass ignored when engine exits without a report", "absent", 0, 1)
  if JSON.parse(File.read(cfg))["gameFolder"] == game && FileUtils.compare_file(cfg, bundled)
    pass "moved checkout rewrites both absolute configs"
  else
    fail "moved checkout still has stale paths"
  end
  run.call("failed checks propagate even with a zero engine exit", "true", 0, 1)
  run.call("engine failure overrides a passing report", "false", 1, 1)

  save = File.join(game, "Game.rxdata")
  File.write(save, "real save")
  before = File.read(bundled)
  output, status = Open3.capture2e(env.merge("RESULT" => "false", "STATUS" => "0"),
    "/bin/bash", File.join(root, "scripts", "playtest.sh"))
  test_save = File.join(root, "game", "playtest", "Pokemon TGOM 4.2.3", "Game.rxdata")
  if status.success? && File.read(test_save).strip == "playtest only" &&
      File.read(save) == "real save" && File.read(bundled) == before
    pass "persistent playtest uses a separate save and app config"
  else
    fail "playtest isolation", output
  end
  output, status = Open3.capture2e(env.merge("TGOM_SMOKE" => nil),
    "/bin/bash", File.join(root, "scripts", "play.sh"))
  if !status.success? && output.include?("backup ready")
    pass "save is backed up before an engine that immediately fails"
  else
    fail "launcher backup ordering", output
  end
end
