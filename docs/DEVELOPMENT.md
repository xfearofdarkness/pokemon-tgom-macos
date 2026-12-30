# Development

How the compatibility layer is structured and how to change it.

## Requirements

Smoke tests need Ruby. Set `RUBY` to an interpreter, or use one from Command Line Tools / Homebrew.

The game folder and `TGOM_SUPPORT` (default `~/Library/Application Support/TGOM/4.2.3`) must be writable. First engine install needs network access. A failed soundfont download is a warning; mkxp-z and Kawariki failing to download is a hard error.

Optional overrides (absolute paths): `TGOM_SUPPORT`, `MKXP_APP`, `MKXP_BIN`, `TGOM_SOUNDFONT`, `RUBY`.

## Workflow

```bash
./scripts/setup-mkxpz.sh   # engine, Kawariki, soundfont; copies ports into kawariki/
./scripts/setup-game.sh    # copy game-overlay/ and write Game.ini + mkxp.json
./scripts/play.sh          # launch
./scripts/test-smoke.sh    # offline checks
```

`play.sh` checks the game archive before installing dependencies. If the engine, Kawariki preload, or a required port is missing, it runs `setup-mkxpz.sh`. A custom engine must already be executable. Set `MKXP_APP` to direct the config copy to a different app bundle.

`play.sh` runs `setup-game.sh` when a generated config or overlay is missing or the configured paths are stale. If only the app's config differs, the launcher copies the game folder's config to the app. It does not compare the contents of installed overlays and ports against the repository. After pulling code changes, use the commands below.

| After you edit | Run |
|----------------|-----|
| `game-overlay/` | `setup-game.sh` |
| `patches/dummyPSystem_Utilities.rb`, `ruby18.rb`, `Win32API.rb` | `setup-mkxpz.sh` (copies into `kawariki/`) |
| `patches/early_compat.rb`, `input_fix.rb` | next launch (`mkxp.json` already points at these files) |

`TGOM_VERBOSE=1 ./scripts/play.sh` prints the last lines of the mkxp log after launch. `play.sh` copies the newest `errorlog.txt` or `Game.rxdata.errorlog.txt` from the game folder to `logs/errorlog-latest.txt` at launch, and again if the process exits within a few seconds.

## Runtime installs

The default installer uses specific assets from the [upstream launcher release](https://github.com/m5kro/mkxp-z/releases/tag/launcher). The asset IDs and SHA-256 values live in `scripts/setup-mkxpz.sh`. Update them together when upgrading.

| Asset | GitHub asset ID | Hash source |
| --- | --- | --- |
| Z-universal 2.4.2, build `a4f4500` | 508356553 | [Release metadata](https://api.github.com/repos/m5kro/mkxp-z/releases/assets/508356553) |
| Kawariki, 2025-01-18 | 221307931 | Locally calculated from the [upstream archive](https://api.github.com/repos/m5kro/mkxp-z/releases/assets/221307931). GitHub lists no digest for this older asset. |
| GMGSx.SF2 | 453264345 | [Release metadata](https://api.github.com/repos/m5kro/mkxp-z/releases/assets/453264345) |

The installer verifies new and cached files in `TGOM_SUPPORT/downloads/` before extraction. On a checksum mismatch, move the flagged file aside and retry. The soundfont is optional. Running setup without game files populates the cache only.

Each managed runtime has its own `runtime.XXXXXX/` folder. Setup tests a candidate with a disposable copy before atomically updating `active-runtime`. A failure leaves the selected runtime unchanged. Previously activated folders remain available. Use `./scripts/setup-mkxpz.sh --reinstall` to stage a fresh copy from verified downloads. External `MKXP_APP` or `MKXP_BIN` overrides are user-managed. Setup leaves their binaries alone and applies the project ports directly to the configured Kawariki directory.

## Diagnostics

`./scripts/doctor.sh` compares the installed overlays and ports with the checkout, checks paths and both configs, and reports the last launch stage and warning counts. Exit 1 flags an install problem. `./scripts/doctor.sh --redact > logs/report.txt` produces a local summary for sharing. It uses fixed labels and counts instead of reproducing log text. Neither command uploads anything.

The offline suite also uses synthetic archives to exercise checksum rejection and failed activation. For a real disposable save and battle, see the [gameplay checklist](PLAYTEST.md).

## How a boot is assembled

Runtime shims are preferred over rewriting `Data/Scripts.rxdata`. The optional Map001 edit uses Ruby to write and sync a temporary file beside the map, compare the bytes, deserialize the result and rename it over the original.

`mkxp.json` `preloadScript` order: `patches/early_compat.rb`, then Kawariki `preload.rb`, then `patches/input_fix.rb`. Kawariki loads `*.kawariki.rb` from the game folder in filename order during preload. Their `Preload.on_boot` callbacks run just before the game's final script, after Essentials has defined its methods. Define replacements for top-level Essentials helpers at the top level inside those callbacks. A method on `Kernel` loses to an existing method on `Object`.

| Layer | File | When |
|-------|------|------|
| `ruby18` | `patches/ruby18.rb`, copied to `kawariki/libs/ruby18.rb` | Required from `early_compat` (support copy first, then the file next to `early_compat.rb`) |
| sprintf, MRI snapshot, TEMP | `patches/early_compat.rb` (`TGMriCompat`) | First `preloadScript` |
| Win32 stubs | `patches/Win32API.rb`, copied to `kawariki/libs/Win32API.rb` | Kawariki load |
| `PSystem_Utilities` replace | `patches/dummyPSystem_Utilities.rb`, copied to `kawariki/ports/` | Kawariki port replace |
| Input | `input_fix.kawariki.rb` (real hook). `patches/input_fix.rb` only logs that preload ran. | Overlay after scripts |
| Boot nets | `fonts_fix`, `map_fix`, `safety_net`, `utilities_fix` | After scripts |
| Display | `display_fix.kawariki.rb` | After scripts |
| In-engine smoke | `zz_smoke_boot.kawariki.rb` (last by name) | Always loads; checks run only if `TGOM_SMOKE=1` |

`setup-game.sh` also writes `Game.ini`, copies `introBoy`/`introGirl` to `trainer000`/`trainer001` when those pictures exist, and may patch Map001 coordinates.

`TGMriCompat.restore!` runs from `safety_net` on boot, after PE scripts have clobbered MRI methods.

## Display

Logical size is 512×384. `mkxp.json` sets `fixedAspectRatio` on and integer scaling off.

On boot, `display_fix` sizes the window to the largest integer multiple of 512×384 that fits the Finder desktop bounds minus a 64×120 inset, then centers it. If desktop size cannot be read, it uses 2×.

In-game **Options → Screen Size** is the game’s setting:

| Screen Size | Meaning |
|-------------|---------|
| S / M / L   | 1× / 2× / 3×, capped to the same max as boot |
| Full        | Fullscreen 4:3 fill (`Graphics.fullscreen = true`) |

Alt+Enter also toggles mkxp fullscreen (`anyAltToggleFS`). Integer scaling stays off so 512×384 grows uniformly until one side of the monitor is filled (side bars on a 16:9 screen).

The macOS green button only resizes the window. `display_fix` applies the 4:3 fill if `Graphics.fullscreen` becomes true; if the OS never sets that flag, fill mode does not change.

## Ruby 1.8 / Windows shims

Pokémon Essentials / RPG Maker XP was written for Ruby 1.8.7 inside RGSS. mkxp-z runs modern MRI (3/4).

| 1.8 behavior | Modern Ruby | Symptom | Mitigation |
|--------------|-------------|---------|------------|
| `s[0]` → **Fixnum** byte | `s[0]` → **String** | `sprintf("%02x", s[0])` ArgumentError | `early_compat` sprintf/`%` shim |
| `sprintf("%d", nil)` often coerced | TypeError | Crash on bad format args | sprintf shim (`nil` → `0`) |
| `str[i] == 0xNN` (byte) | `str[i]` is String | GIF magic, BOM, trailing `/` checks always fail | `String#==` single-byte vs Integer |
| `ENV["TEMP"]+"\\file"` | Unix TEMP + backslash | wrong path (`/tmp\\file`) | `String#+` joins as `File.join` on Unix |
| `Thread.critical` | Removed | BitmapCache WeakRef NameError | `ruby18` polyfill |
| `Object#type` | Removed | NoMethodError | `ruby18` → `class` |
| `Hash#index(val)` | Renamed `#key` | NoMethodError | `ruby18` alias |
| `Array#choice` | Removed | NoMethodError | `ruby18` → `sample` |
| `Array#nitems` | Removed | NoMethodError | `ruby18` polyfill |
| `methods.include?("x")` | Symbols only | false negatives | `ruby18` string-friendly arrays |
| `File.exists?` / `Dir.exists?` | Removed 3.2+ | NoMethodError (compiler/PBS) | `ruby18` → `exist?` |
| `Fixnum` / `Bignum` | Merged into `Integer` | NameError if referenced | constants aliased to `Integer` |
| `(0x80).chr` without encoding | May RangeError | Binary string build fails | `Integer#chr` → ASCII-8BIT for 0..255 |
| JSON regex `\x80-\x9f` without `/n` | invalid multibyte escape | Boot crash | E18 dummy + `/n` fix |
| Empty `character_name` path | `EISDIR` on `Characters/` | New Game crash | `map_fix` |
| Stale PE17 bag API | `POCKETAUTOSORT` | Item ball crash | E18 dummy + `utilities_fix` |
| PE `String#bytesize` → `size` | Bytes vs characters | Binary/`String#==` shim wrong | `TGMriCompat` snapshot + restore |
| PE `"".capitalize` | `nil.upcase` | Name/text crash | empty-safe capitalize restore |
| PE `Array#first` no-arg only | `first(n)` ArgumentError | Latent crash | restore MRI `first`/`last` |
| Missing Map052–075 / 87 | leftover Essentials IDs | Fly / heal / roam `load_data` | `safety_net` refuses any missing `MapXXX.rxdata` |
| `File.open(directory)` | `EISDIR` on macOS | charset / bitmap | `safeExists?` treats dirs as missing |
| `.PNG` vs `.png` | case-sensitive volume | Bag / PC / Town Map | `pbResolveBitmap` also tries `.PNG` / `.gif` / `.GIF` |
| `RegOpenKeyExA` / registry | stub used to return 0 (success) | PE thought a key opened | Advapi32 open/query return 1 (fail) |
| `SHGetSpecialFolderLocation` | stub 0 looked like success | bad Windows folder paths | Shell32 stubs fail |
| `GetUserNameA` missing | empty / crash | trainer / save name | Advapi32 writes `$USER`, else `$LOGNAME`, else `Player` |
| Unknown `Win32API.new` | used to return `nil` | `if api.call != 0` TypeError | default stub returns `0` |

Hotspots still in TGOM scripts: `Sockets` URL-encode `sprintf('%%%02x', s[0])`, `Thread.critical` in BitmapCache/Audio, `File.exists?` in Compiler_PBS, high-byte `.chr` in FileTests, Win32 sockets. Lower risk: `when 1:` colon form, `Hash#select` return type, UTF-8 default encoding. Still fine: `each_line`, `Proc.new`, `?\n`, `pack`/`unpack`, normal `sprintf("%03d", int)`.

When adding PE plugins, watch for string byte indexing used as integers, `sprintf`/`%` with non-Integer numeric formats, removed 1.8 APIs above, Win32-only DLLs, map/fly/roam IDs whose `Data/MapXXX.rxdata` is not in the TGOM tree, and PE `Ruby Utilities` redefining `String#bytesize` / `Array#first`.

To re-audit: extend `./scripts/test-smoke.sh`, or inflate `Scripts.rxdata` and grep for `Fixnum`, `exists?`, `sprintf` + `[0]`, `Thread.critical`.

## Smoke tests

```bash
./scripts/test-smoke.sh
```

The offline suite runs setup and launcher tests with a simulated engine in a temporary directory. It skips the deployed port comparison when Kawariki is absent. With a local game under `game/Pokemon TGOM 4.2.3/`, more checks run (map data, scripts, overlays). Without it, tooling and Ruby shims still run; map and Scripts scans are skipped. Window-scale assertions live in `scripts/test-smoke.rb`.

In-engine smoke is `game-overlay/zz_smoke_boot.kawariki.rb`. The `zz_` name puts it last among overlays.

```bash
TGOM_SMOKE=1 ./scripts/play.sh
```

`TGOM_SMOKE=true` is also accepted. This mode skips the Finder desktop query, waits up to 60 seconds for the engine to exit, and requires a fresh passing report and a zero exit status. If it times out, check the game window for a dialog and close it before retrying. Normal launches look for the last overlay's boot message for up to 10 seconds and warn if startup is still unconfirmed.

The result is written to `logs/smoke_boot_result.txt` when that directory exists, otherwise next to the game or `/tmp`. Recopy overlays with `setup-game.sh` first if you changed `zz_smoke_boot` or the hooks it calls.

A check is a pass only if it returns literal `true`. Skipped or unrun paths (for example “no bag yet”) are failures. The bag check constructs a `PokemonBag` and stores a Potion; it does not wait for New Game.
