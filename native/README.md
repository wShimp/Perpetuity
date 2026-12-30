# Perpetuity native plugin

This document describes the legacy companion. Starting with 0.6.2 the package uses VISE directly on new installs. Setup preserves an existing combined companion for physical slot identification, raw input and in-game update checks. If an installed reader returns an ambiguous result, the script waits for a matching reply. Without one, the script assigns a VISE tag to an untagged save. See the [player guide](../GUIDE.md) before copying a campaign.

## Story slot helper

InPerpetuity.asi includes the story slot helper, the DualSense fallback and the payment adapter. Remove the former separate Bank and Slots plugins before installing. It uses the ABI 1.5 event interface to answer a script query on a story load. This version recognizes both the older root-only startup line and VISE 1.2.2's versioned line. It reads the VISE log beside vise_core.dll, counts new title loads since bootstrap and ignores repeated reads of the same load. Keep info logging enabled. The script compares the count with the generation from vise.gameui.save_get. A missing, incomplete or ambiguous result keeps the script waiting. It retries once per second. The plugin has no save writer and does not modify GTA saves. The included build.cmd compiles the combined plugin and runs the offline tests.

When VISE reports no gamepad, the script can request [Windows controller input](https://learn.microsoft.com/en-us/windows/win32/api/joystickapi/ns-joystickapi-joyinfoex) for a standard DualSense (054C/0CE6). With the game in the foreground, the helper reports the D-pad, ×, ○, L1, R1, R3, left stick and right-stick vertical axis to an open menu. GameInput can also request the fallback axes while keeping its own button presses. Active VISE axes take priority. While driving with the menu closed, the helper reports only R3 and D-pad Down for the shortcut. For questioning on foot, it reports only L2 and D-pad Right. Each request expires after 1.1 seconds without a renewal. The helper leaves controller bindings alone.

The wall sends an `inperpetuity.wall.watch` request while open. Its one-second lease allows the plugin to observe mouse input only in the foreground game. It checks the existing raw-input window on each renewal and forwards relative mouse movement and wheel steps through `inperpetuity.wall.pointer`. When the game already uses SDL 3.2 or later, [SDL_AddEventWatch](https://wiki.libsdl.org/SDL3/SDL_AddEventWatch) provides another source for relative motion and wheel movement. The bridge chooses one source per input to avoid counting the same motion twice. Legacy mouse messages and cursor deltas provide fallback movement. A return to the window center does not move the wall cursor. Closing the wall or losing foreground focus removes the observers with [SDL_RemoveEventWatch](https://wiki.libsdl.org/SDL3/SDL_RemoveEventWatch) and the corresponding Win32 cleanup. The plugin leaves device registration and message delivery to the game.

The controller helper accepts boolean flags on `inperpetuity.pad.watch`. Send `{"active":true}` for menu input. Set `drive` or `query` to true for the corresponding shortcut. Both flags default to false. Disabling `active`, enabling both shortcuts at once or sending a malformed request stops polling. Only questioning responses on `inperpetuity.pad.cross` include `"query":true`. Their `nav` mask uses bit 512 for L2 (JOY_BUTTON7) and bit 128 for D-pad Right, with `down` and `drive` both false.

## Manual release check

Selecting **Options → Check for updates** sends `inperpetuity.update.check` with a numeric request ID. A Windows worker fetches public release metadata from a fixed GitHub endpoint over HTTPS. It uses the same tag and Windows package rules as Setup, including alpha releases. The request contains no save data, paths or IDs. The script thread returns the matching ID, tag and a bounded notes excerpt or an error via `inperpetuity.update.result`. Checks never install anything. The plugin can unload without waiting for the network.

Build tests use a local fixture. To exercise the public endpoint separately, run `build\release-tests.exe --check-public-release` from the repository root. No game or installer is required.

## InPerpetuityBank

The combined plugin contains the optional Windows x64 story-mode payment adapter. It uses the original VISE 0.5.0 ABI 1.5 headers with VISE 1.2.2 and game build 1.0.2.1. Perpetuity 0.3.0 prefers the VISE bank functions and can use the plugin when those functions are absent. It never submits to both for one payment. Copy only the compiled .asi into the VISE plugins folder. Leave these sources and notices in the distribution. No ViceHook or Kerosene installation is required.

## Scope and test status

This is an experimental build. Offline tests exercise plugin startup, wire messages, request handling and simulated banking. They cannot confirm acceptance, persistence, display or spendability of real credits in a running game. The $2,000,000 ceiling is a rule chosen for Perpetuity. The game may reject smaller credits.

The companion checks the host and build, checks function signatures, allows only story protagonist models, and uses the game's bank balance getter and bank transaction path. It never writes balances directly. A response confirms a credit only if the controlled character and inventory remain unchanged and the balance increases by exactly the submitted amount. A coincident unrelated transfer of precisely that amount cannot be distinguished. Use a separate test save, keep other currency tools off, avoid switching characters during settlement and verify one small deposit from the in-game bank app before booking more.

If the transaction is refused or the bank is full, Perpetuity queues the unpaid amount. A native fault or ambiguous result disables further companion credits until restart. The script treats an interrupted submission as sent once and never resubmits that amount. This prevents duplicate payouts, though an interruption can leave an uncredited request counted as sent. Only a confirmed deposit creates a receipt.

## Build and tests

Run build.cmd from a Visual Studio 2022 x64 developer prompt or with MSVC Build Tools 2022 in its default location. The script builds InPerpetuity.asi in ../release/plugins with intermediate files and three test executables in ../build. It runs offline checks using synthetic balances and a mock VISE host. The official VISE SDK's vise-sdk-host.exe can separately check the lifecycle with the full absolute plugin path. Neither test starts the game. The static C++ runtime and bundled SDK headers avoid extra runtime dependencies.

## Event contract

Use VISE's script-thread event bridge. Only load trusted scripts in the same runner. VISE event names are shared within the process.

* Send inperpetuity.bank.ping to request inperpetuity.bank.ready with a version of 1. The companion answers only on a compatible target. This checks compatibility, not current availability of the player's account.
* Persist a journal entry before emitting inperpetuity.bank.request with exactly two positive signed 32-bit integer fields, id and amount. Amounts are in whole dollars. IDs must increase monotonically for this process. Use one in-flight request. Replays, malformed messages and stale IDs are ignored.
* Listen for inperpetuity.bank.result with id, status, before, after and amount. A value of -1 means the corresponding balance was unavailable. Amount is the confirmed credit, zero for every status except paid. Other statuses are full, rejected, unavailable and uncertain.
* Expect a deferred callback. Verify the ID and exact delta again before reducing the pending amount. Keep the remainder of any partial credit. A timeout or interrupted game session cannot prove the transaction failed.

## Third-party code

The transaction adapter is adapted from [ACDevkit/Kerosene PR 125](https://github.com/ACDevkit/Kerosene/pull/125) by AC-Storm-YT, commit e5c6d78eec654e7460d17ddef6f27f00bee228b2, src/wallet.cpp. It uses the upstream bank transaction sequence and build checks. InPerpetuityBank omits the trainer, other buckets and direct-write fallback. The upstream project credits woxa99 and worldsmith contributors for earlier transaction research. See LICENSE-KEROSENE.txt.

VISE public headers and build metadata are from [letilav0/VISE](https://github.com/letilav0/VISE) at 64e08a19a3322dfa526a4c59d3ff502d7c775131. See LICENSE-VISE.txt. No proprietary game files, textures, models or audio are included.
