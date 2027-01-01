# Building Perpetuity 0.7.5 Experimental

Setup uses the VISE paths in `installer/Payload.cs` to detect a complete installation for Perpetuity-only mode. This check permits writing only Perpetuity files. Keep the normal loader verification and replacement rules separate.

For the pinned runtime, download the [VISE 1.2.6 Windows runner bundle](https://github.com/letilav0/VISE/releases/tag/v1.2.6). These steps are for developers.

## Windows x64

Install Node.js (tested with 24), Visual Studio 2022 Build Tools with Desktop development with C++ and the Windows SDK, and the .NET Framework 4.x compiler. Open an x64 Native Tools prompt and run this from the repository root.

    powershell -NoProfile -File .\build.ps1 -ViseZip C:\Downloads\VISE-Runner-Bundle-1.2.6-windows-x64.zip

The build packages the Luau modules, compiles the legacy companion for compatibility tests, and runs `native/storage-build.cmd` for the new SQLite plugin and its tests. It stages the mod in `build/Files/Perpetuity` and compiles `build/Install Perpetuity.exe`. It never launches the game. To work on scripts alone, run `node source/build.cjs --release`. The generated scripts are under `source/release/Perpetuity/scripts`. With the Luau CLI available, run `luau source/tests/Run.luau` after packaging to exercise the campaign.

For the two-guard workflow, run `escort71.luau` both directly and with `-a packaged`. The `-a pair` variant of `bodyguard-mock.luau` checks two calls through F3 and the bundled NPC director across a short fade, mission cleanup, pursuit and automatic return. Run `escortDefense.luau`, `guardcontrols.luau`, `duty71.luau` and `escortWorld71.luau` in `source/tests` as well. Keep the original defense, ride and campaign suites in the run. Use a disposable save for the final in-game checks of salon transitions, posture, passenger windows, attachments and police AI.

After packaging, run `luau source/tests/diagnostics71.luau` to check script event filtering, heartbeat timing and source positions. The native storage build exercises recorder rotation and interrupted sessions. The main build runs `SupportSystemTests`, `SupportReportTests` and `SupportUiTests` against fixtures. For a manual check, choose a disposable runner in Setup, generate a report offline and inspect `summary.txt`, `sessions.txt` and `activity.txt`. Verify cancellation and duplicate filenames leave existing files untouched. Check that a missing log produces a partial report and that personal paths and arbitrary error text never appear.

## 0.7.5 checks

Run `node source/build.cjs --release --legacy-limit` to check the older 256 KiB per-file limit on all eleven scripts. The standard build permits the 1 MiB default in VISE 1.2.6. Neither switch changes a player's RAM allowance or storage. Regenerate the Classic signature with `node source/classicbrand.cjs` if its paths or colors change. Keep the Luau CLI on PATH.

Run the scripts `smooth74.luau`, `markerBudget74.luau`, `peopleBudget74.luau`, `languages60.luau`, `sandbox.luau`, `map55-mock.luau` and `wallinput60.luau` from source/tests. Verify all three languages and cold-start fallback. The fixtures measure requests and behavior. Check actual frame times with frame generation on and off in Story Mode.

## Try a local build

Include `luau source/tests/paging70.luau` in regression runs. Test large People histories with VISE's default 16 MiB ceiling and with a 32 MiB ceiling. The default full install adds `[luau]` `max_memory_bytes = 33554432` only when absent. Test the mod-only route with an unchanged configuration. Keep the storage plugin and scripts from the same build together.

After packaging, run `luau source/tests/vault70.luau` and `luau source/tests/archive70.luau` for migration, transaction failures, long histories and browsing the archive. These tests use disposable in-memory stores. The native build also exercises real SQLite files. Keep `luau source/tests/savebudget.luau` and `luau source/tests/progress60.luau` in regression runs for legacy storage pressure, partial journal blocks, independent ledgers, sharing backups and interrupted payments.

Use the matching 0.7.5 installer. Package `plugins/PerpetuityStorage.asi` together with all eleven Perpetuity scripts. WinSQLite comes from Windows. The entry point is `scripts/InPerpetuity.luau`. The ten libraries in `scripts/lib` use the `inperpetuity_` prefix and the names `content`, `crew`, `people`, `world`, `words`, `stories`, `letters`, `handwriting`, `gameplay` and `extended`. All are required even when playing in English. After editing either Patrick Hand font, regenerate the glyphs and ink masks with `node source/lettering.cjs` and `node source/handwriting.cjs` using `@napi-rs/canvas`.

Edit translations in [source/i18n](source/i18n), then run the normal packager. **Options → System → Language** switches between English, French and Spanish per campaign. Untranslated strings fall back to English. Offline checks exercise the scripts and installer. They cannot confirm rendering, physical input, live character visibility, vehicle behavior or access to native storage menus in the game.

Run `luau source/tests/interfacemode60.luau` and `luau source/tests/hunt5-mock.luau -a layouts` after packaging. These cover layout persistence, shortcuts, capture guards, menu transitions and the shared campaign. The F3 layout uses the runner-local storage key `PerpetuityInterface1`.

Use a fresh staging folder. The optional `-ViseZip` step verifies the complete upstream archive and copies the 12 pinned components to `build/Files/VISE`. Include that folder, the license notices, current guide and INSTALL.txt with the following files.

- `Files/Perpetuity` contains 55 files. Include the SQLite plugin and all 26 PNGs from [source/art/InPerpetuityWalls](source/art/InPerpetuityWalls) under `scripts/InPerpetuityWalls` alongside the eleven scripts, six fonts, four font licenses and seven sound cues. Keep the plugin under `plugins`. The 12 VISE files bring the installer manifest to 67 files.
- `Install Perpetuity.exe` checks your rebuilt files and the pinned VISE 1.2.6 runtime against the embedded manifest.
- Include `VISE-compatible.txt` at the ZIP root. Each row gives the version and lowercase SHA-256 hashes of xinput1_4.dll, vise_core.dll and plugins/vise-luau.asi, separated by spaces. List only sets whose remaining files match the baseline. The online updater reads this list from the verified Perpetuity package.

Follow [the installation guide](INSTALL.txt). Back up saves and campaign data before playtesting. Keep the manifest in `installer/Payload.cs` up to date if you add or rename files. The build refreshes hashes for existing mod files automatically.

With `-ViseZip`, Setup embeds the official `vise-mnk.asi` for automatic CNF v2 installation. Update the separate pin in `Setup.InputHash` when changing the bundled runtime. Keep the plugin out of the 12 common files. Latest official VISE reads it from the verified matching ZIP for CNF v2.

## GitHub updates

The player-facing label is **0.7.5 Experimental**. Existing installers recognize the tag `v0.7.5-alpha` and archive `Perpetuity-0.7.5-Alpha-Windows.zip`. Keep those names for compatibility. Earlier installers need the automatic Setup update first. Setup pins the storage plugin hash to the binary staged at build time for both direct and downloaded installs.

The build runs the offline installer tests in `installer/UpdateTests.cs`. These include uninstall, rollback and reinstall in disposable runner and LocalAppData directories. Keep the campaign filename list in installer/Uninstall.cs synchronized with native/storage.hpp and storage-wire.hpp. Check the three recorder filenames against native/diagnostics.hpp. Verify keep-saves retains them, full uninstall removes them and both leave exported ZIPs intact. A new database layout needs new removal tests.

Release the same setup binary as both Install-Perpetuity.exe and the ZIP's Install Perpetuity.exe. Keep version numbers in sync in setup, native plugin and Luau. The script header identifies the installed version.

The installer checks the most recent 30 public releases for the highest numeric vX.Y.Z-alpha or vX.Y.Z with a matching Windows ZIP. Publish SHA-256 for both the ZIP and Install-Perpetuity.exe in SHA256SUMS.txt at the tagged commit, with two spaces before each filename. GitHub's asset digests must match. Both checks trust the project’s GitHub account. They do not authenticate the publisher independently. Keep the assembly name “Install Perpetuity” and version X.Y.Z.0 for restart verification. Run the ZIP through a prior installer before publishing.

## Where to edit

- [Luau modules](source/src) cover gameplay, menus, contracts and the simulation. [The packager](source/build.cjs) enforces the VISE script size limit.
- [Art and audio](source/art) contain the portrait, fonts and sound cues.
- [Native plugins](native/README.md) cover the SQLite save protocol, backup recovery, story slots, input fallback and the payment adapter.
- [Installer](installer) contains the Windows installer and baseline file manifest.
- [Tests](source/tests) include simulation scenarios and mock host fixtures.

The [MIT license](LICENSE) covers original Perpetuity code. Third-party code, fonts and other components retain their own licenses. See [credits](NOTICE.md), [catalog notices](NOTICES.txt), [Kerosene](native/LICENSE-KEROSENE.txt), [VISE](native/LICENSE-VISE.txt) and the [font licenses](source/art/InPerpetuityFonts).
