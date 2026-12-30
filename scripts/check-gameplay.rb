# Only loaded by playtest.sh --check in a disposable game, after boot.
# Supply menu selections and text instead of waiting for human input.
class TgTestLoadMenu
  def pbStartScene(*); end
  def pbSetParty(*); end
  def pbStartScene2; end
  def pbEndScene; end
  def pbChoose(_commands)
    0 # New Game for a fresh game, Continue once there is a save
  end
end

def tg_check_gameplay
  profile = ENV.fetch("TGOM_PROFILE")
  raise "Expected a temporary profile" unless profile.match?(/\Acheck\.[a-zA-Z0-9]{6}\z/)
  game = File.join(ENV.fetch("TGOM_ROOT"), "game", profile, "Pokemon TGOM 4.2.3")
  save = File.expand_path(RTP.getSaveFileName("Game.rxdata"))
  unless File.realpath(game) == Dir.pwd && save == File.join(Dir.pwd, "Game.rxdata") &&
         !File.exist?(save) && !File.symlink?(save)
    raise "Refusing to run outside a fresh playtest"
  end
  # The process exits at the end of the test. Avoid modal dialogs and audio.
  Object.send(:define_method, :pbMessage) { |*_args| 0 }
  Object.send(:define_method, :pbEnterPlayerName) { |*_args| "Test" }
  Object.send(:define_method, :pbPlayDecisionSE) {}
  Object.send(:define_method, :pbAutoplayOnSave) {}
  Game_Map.send(:define_method, :autoplay) {}
  # Fail on the first battle exception instead of opening a debug dialog.
  PBDebug.define_singleton_method(:logonerr) { |&block| block.call }
  srand(42)
  $data_animations = pbLoadRxData("Data/Animations")
  $data_tilesets = pbLoadRxData("Data/Tilesets")
  $data_common_events = pbLoadRxData("Data/CommonEvents")
  $data_system = pbLoadRxData("Data/System")
  PokemonLoadScreen.new(TgTestLoadMenu.new).pbStartLoadScreen
  raise "Wrong start map" unless $game_map.map_id == $data_system.start_map_id
  pbTrainerName
  raise "Name entry failed" unless $Trainer.name == "Test"
  raise "Item pickup failed" unless pbItemBall(:POTION) && $PokemonBag.pbQuantity(:POTION) == 1
  Preload.print "playtest: new game, trainer and pickup passed"

  # Run an uneven single battle using the engine's own noninteractive battle scene.
  $Trainer.party << PokeBattle_Pokemon.new(1, 2, $Trainer)
  foe = PokeBattle_Trainer.new("Rival", $Trainer.trainertype)
  foe.party << PokeBattle_Pokemon.new(4, 50, foe)
  scene = PokeBattle_DebugSceneNoLogging.new
  # The bundled debug scene predates several Essentials 18 visual callbacks.
  %i[pbRefreshOne pbBeginEndOfRoundPhase pbHitAndHPLossAnimation pbUpdate
     pbShowAbilitySplash pbHideAbilitySplash pbReplaceAbilitySplash].each do |callback|
    scene.define_singleton_method(callback) { |*_args| }
  end
  battle = PokeBattle_Battle.new(scene, $Trainer.party, foe.party, $Trainer, foe)
  battle.controlPlayer = true
  battle.internalBattle = false
  raise "Expected defeat" unless battle.pbStartBattle == 2 && $Trainer.party.first.hp == 0
  Preload.print "playtest: battle and defeat passed"

  $PokemonGlobal.pokecenterMapId = 52 # absent in this release
  pbStartOver(true)
  home = pbGetMetadata(0, MetadataHome)
  raise "Respawn failed" unless $game_map.map_id == home[0] && $Trainer.party.first.hp > 0
  raise "Map transfer failed" unless [$game_player.x, $game_player.y] == home[1, 2]
  Preload.print "playtest: respawn and transfer passed"

  # macOS switches asynchronously. Poll the actual state as frames advance.
  [true, false].each do |full|
    pbSetResizeFactor(full ? 3 : 0)
    180.times do
      Graphics.update
      break if Graphics.fullscreen == full
    end
    raise "Fullscreen switch to #{full} failed" unless Graphics.fullscreen == full
  end
  Preload.print "playtest: fullscreen round trip passed"

  raise "Save failed" unless pbSave && File.size?(save)
  $Trainer.name = "Changed"
  $PokemonBag = PokemonBag.new
  PokemonLoadScreen.new(TgTestLoadMenu.new).pbStartLoadScreen
  raise "Reload failed" unless $Trainer.name == "Test" && $game_map.map_id == home[0] &&
    $PokemonBag.pbQuantity(:POTION) == 1 && $Trainer.party.length == 1
  Preload.print "playtest: save and continue passed"
  true
end
