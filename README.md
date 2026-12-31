<p align="center">
  <img src="assets/perpetuity.png" alt="Perpetuity" width="360">
</p>

# Perpetuity 0.6.4 Experimental

**An offline Story Mode mod for Grand Theft Auto VI on Windows x64.**

The gunman who escaped your last fight might come back for revenge. He might take his boss’s place. And if you agree to a truce, he could be the one who warns you about a raid.
Is John Dog the generic NPC behind the e-mails that he seems?

**[Windows installer](https://github.com/wShimp/Perpetuity/releases/download/v0.6.4-alpha/Install-Perpetuity.exe)** | [Offline ZIP](https://github.com/wShimp/Perpetuity/releases/download/v0.6.4-alpha/Perpetuity-0.6.4-Alpha-Windows.zip) | [Release notes](https://github.com/wShimp/Perpetuity/releases/tag/v0.6.4-alpha) | [Player guide](GUIDE.md) | [Join the Discord for release announcements](https://discord.gg/apZ7tyZ4EK)

> **Experimental build. Expect bugs.** Back up your Story Mode saves and Perpetuity campaign together. Use a separate Story slot with **Per save** enabled. Controls, site encounters and wardrobe or locker interactions still need in-game testing across runners. The tag and ZIP retain “alpha” for compatibility with existing installers.

## What changes in Story Mode

**New in 0.6.4** — The 50 contract locations now have their own routines. Watch for test drives, motorcycle rides, boat trips, an airboat in the swamp and helicopter flights. John Dog gives you a clue about what to look for. Ordinary street groups also check for a business or recent foot traffic and a safe place to meet.

In **Options → Gameplay**, choose **Contracts only** for John Dog’s jobs or switch individual features on and off. Each campaign remembers its own settings. Turning the preset off restores your previous choices.

- **Up to 10,000 persistent NPCs per campaign.** Survivors remember wounds, interrogations and broken truces. Rivals can earn nicknames, come back stronger or join your crew.
- **38 bases you can capture and staff with your gang.** Eight rival gangs fight for territory even when you’re elsewhere. Follow the money, hunt down officers and watch who takes over when a leader falls.
- **Your own crew.** Start with room for 12 hires and expand to 40 through **Crew → Upgrades**. Assign managers and fund raids. Pick a color, emblem and look in **Crew → Style**. Bring a bodyguard on foot, in a car or on a two-seat bike.
- **Interceptions.** An approaching raid can put two cars and four attackers on a nearby road. If the road or vehicles are unsuitable, look for scouts on foot. Stopping attackers can reduce the force that reaches your site.
- **50 contracts from John Dog.** A story unfolds across 100 emails. Read the clues, find the landmark and pick your target out of a crowd with binoculars, a DSLR or a rifle scope.
- **Street encounters.** Interrupt a shakedown, protect a defector, survive a drive-by or attend a funeral for someone you killed. Look for white question marks.
- **People.** Question wounded enemies about raids and weak sites. Inspect recorded hits and estimated bullet paths. Highlight a known person nearby in clear view and hold **Enter**, **A** or **Cross** to see them live in the inspector.
- **Campaign news.** Read about betrayals, promotions and takeovers you missed. Campaigns are separate by default. In **Options → System → Campaign saving**, link selected Story slots or share a campaign across this runner.

## Thanks to Bessv2

[Perpetuity Extended](https://github.com/Bessv2/Perpetuity-Extended/tree/cd339d0ddef7a50bc3b6c13bec44193d0103b5db) is Bessv2’s independent fork. We adapted its delivery runs, target routines, conversations, rival tactics, guidance, map and VISE work for the main Perpetuity release. They’re included here. Install one version at a time.

We kept the two F3 layouts and the existing John Dog letters. Optional hints cover the next step without interrupting a job for a tour. See [the guide](GUIDE.md) and [credits](NOTICE.md) for details.

## Install or update

Setup now detects Suspect Classic and Native, additional launcher profiles and existing VISE-Hook installations. See [runner selection](INSTALL.txt) for details.

You need game build **1.0.2.1** and a compatible Windows x64 runner. Back up your saves and the runner's `scripts\.data` folder together. Close the game and runner before updating.

1. **Already have Setup 0.5.14 or later?** Open your existing copy and choose **Check for updates**. Approve the Setup update and restart if prompted, then choose the mod update. Setup downloads both for you. For a first install, use the linked installer. For offline setup, extract the ZIP, run `Install Perpetuity.exe` beside the `Files` folder and choose bundled VISE.
2. Select the runner you play with. Use **Browse** if needed. Review the version and choose **Install** or **Update to**. Setup backs up changed files. The installer is unsigned. Keep antivirus enabled and pause if anything is blocked.
3. In Story Mode free roam, press **F3** or hold **R3** and tap **D-pad Down**.

**Prefer the old F3 menu?** Press **Tab** or both controller shoulders together to switch between **Classic** and **Experimental**. If you bound Tab to open the menu, use **F2** instead. You can also select **Use Classic** on the wall or **Menu layout** in Options. Your campaign and in-world controls stay the same. In Classic, use **Q / E** or the shoulders to switch tabs.

In Experimental, each of the six tags on the opening wall leads to a painted section. Point with the mouse or left stick. Tap **WASD**, an arrow key or the D-pad to move between controls. Click or press **Enter**, **A** or **Cross** to open a tag. Use the wheel or right stick to zoom on Map and Crew or to scroll the newspaper in News. **Backspace**, **B** or **Circle** takes you back one level. Your menu hotkey closes the menu directly.

**Options → System → Language** offers English, Français and Español. Some text may still appear in English.

New installs use VISE directly. Save GTA once to keep your campaign ID. If a Save As copy inherited that ID, choose **Separate copy** in Campaign saving, save into the copy and reload. Keep any existing combined Perpetuity companion when updating for physical slot detection and raw mouse input. Without it, try VISE’s F2 Mouse Look with its virtual controller. Keyboard and controller navigation are available if your setup doesn't forward mouse movement or wheel input.

Use **Check for updates** in Setup. Existing installations with the optional legacy companion can also preview notes from **Options → System → Check for updates**. Close GTA and the runner before using Setup to install an update.

If you opt into a Setup update from an offline kit, keep using the new copy in `Online Setup`. The offline kit stays intact.

Standalone Setup downloads the latest official Windows VISE bundle and checks its SHA-256 against GitHub. The 0.6.4 offline package includes VISE 1.2.2. **Restore bundled VISE 1.2.2** returns a verified newer version to the packaged version. Other mods sharing that runner use the same VISE files.

**Already running a trusted copy of VISE?** Select **Perpetuity only (VISE detected)** to leave your loader, VISE files and `vise.ini` untouched. This also works with a custom `xinput1_4.dll`. Setup checks for required files. You’re responsible for verifying the existing loader, compatibility and settings. Choose this option again on future installs.

[Setup, backups and removal](INSTALL.txt) | [SHA-256 checksums](SHA256SUMS.txt) | [Release notes](https://github.com/wShimp/Perpetuity/releases/tag/v0.6.4-alpha)

## Report a bug

[Open an issue](https://github.com/wShimp/Perpetuity/issues/new) with the runner and version, what you did, what you expected and what happened. For a spawn or turf war problem, include the site or NPC name. Remove personal information from screenshots and log excerpts. Keep saves, keys and game files private.

## Open source

Perpetuity is open source under the [MIT license](LICENSE). [Build from source](BUILD.md) or explore the [gameplay scripts](source/src), [native plugin](native) and [installer](installer). Third-party components retain their own licenses.

## Unofficial project

Perpetuity contains **no Rockstar Games or Take-Two Interactive game source code**. The download includes no game executable, game scripts, extracted game art or audio, game keys or runner. It includes third-party VISE compatibility data such as build identifiers, offsets and short byte signatures. You supply the game.

This independent project has no affiliation with or endorsement from Rockstar Games or Take-Two Interactive. Grand Theft Auto and related marks belong to their respective owners. [Third-party credits and distribution notice](NOTICE.md).
