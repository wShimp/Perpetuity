<p align="center">
  <img src="assets/perpetuity.png" alt="Perpetuity" width="360">
</p>

# Perpetuity 0.7.5 Experimental

**An offline Story Mode mod for Grand Theft Auto VI on Windows x64.**

The gunman who escaped your last fight might come back for revenge. He might take his boss’s place. And if you agree to a truce, he could be the one who warns you about a raid.
Is John Dog the generic NPC behind the e-mails that he seems?

**[Windows installer](https://github.com/wShimp/Perpetuity/releases/download/v0.7.5-alpha/Install-Perpetuity.exe)** | [Offline ZIP](https://github.com/wShimp/Perpetuity/releases/download/v0.7.5-alpha/Perpetuity-0.7.5-Alpha-Windows.zip) | [Release notes](https://github.com/wShimp/Perpetuity/releases/tag/v0.7.5-alpha) | [Player guide](GUIDE.md) | [Discord](https://discord.gg/apZ7tyZ4EK)

> **Experimental build. Expect bugs.** Close the game and runner. Back up your Story saves, the runner’s `scripts\.data` folder and `%LOCALAPPDATA%\Perpetuity\Runners` if it exists. In Setup 0.5.14 or later, click **Check for updates**, let Setup restart and install 0.7.5 into the same runner. [Read the migration guide](GUIDE.md#campaign-storage-in-070).

## What changed in 0.7.5

- **CNF v2 detection.** Setup finds extracted builds in Downloads, including nested folders. Select **CNF v2** and check the build name. You can also browse to `launch.cmd` or `bin\cnf.exe`. Both select the same `bin` folder.
- **Keyboard and mouse.** A clean CNF v2 install automatically includes VISE’s `vise-mnk.asi`. Disconnect physical controllers and press **F2** for mouse look. **F3** opens Perpetuity in free roam. Setup preserves existing input plugins and bindings.
- **Compatibility.** We verified installation and updates offline. CNF v2 still needs in-game testing. Perpetuity and the input plugin both require VISE to load. Switching runners changes the campaign folder. [CNF v2 instructions](INSTALL.txt)

## Also in 0.7.4

- **Menus.** Classic caches its logo. Shuffling contracts spreads the next letter’s handwriting uploads across two frames. People decodes the selected person’s full injury history, keeping each Classic row’s health summary.
- **Map and radar.** The Perpetuity map has independent settings for fog of war (on by default) and showing all gang sites (off by default). Panning reuses the current territory counts. Distant icons return in batches after expanded radar closes. Opening GTA’s pause map restores the known sites immediately. Battle areas and raid origins respect discovery.
- **VISE 1.2.6.** The offline kit includes the updated runtime. Setup distinguishes older LMB launcher layouts from newer root installations and recognizes the Bloody native host. Support reports summarize VISE activity and timing samples.
- **Language and Sandbox.** Campaigns without a saved language can use VISE’s English, French or Spanish setting. Instant identification has been removed. Center a visible person for about two thirds of a second with any supported optic.

## Returning features from 0.7.3

- **Finding the last defenders.** Brief alerts show direction, distance and a floor or interior clue when available. A lost contact switches to **Last seen**. Enemy dots remain on the minimap. Both the hint and attacking NPCs now skip an expensive search through every door in the world.
- **Combat performance.** Repeated shots reuse bone lookups while reading the current pose at every impact. Guard scans and site arrivals spread work across updates. Offline raid tests saw fewer calls during the busiest updates. In-game frame times still need testing.
- **[Sandbox](GUIDE.md#play-in-sandbox).** Open F3 → Options → Sandbox in either layout for 10 optional assists covering bodyguards, turf wars, income, Trust and home moves. All start off. Reset switches them off and keeps what happened while they were enabled.

## Also in 0.7.2

- **Two bodyguards.** Give each guard separate Wait, Follow, Hold fire or Defensive only orders. They can rejoin after loading, take different passenger seats and respond to carjackings. You can control each passenger’s window and buy suppressors for compatible weapons. [Bodyguard controls](GUIDE.md#bring-a-bodyguard)
- **Local crash reports.** After a crash or freeze, select the affected runner in Setup and choose **Generate Support Report**. Review the ZIP before sharing it. Nothing uploads automatically. [What the report includes](GUIDE.md#report-a-crash-or-freeze)

## Setup 0.7.5

Select your runner and click **Uninstall**. Setup keeps your Perpetuity saves and local diagnostics by default. **Full uninstall** also deletes that runner’s Perpetuity campaigns, automatic backups and local diagnostics after a second confirmation. Both options leave GTA Story saves, VISE and other mods alone.

## What’s new in 0.7.0

Stop a shakedown today and the person you helped might tip you off about a raid days later. Let a convoy escape and you might recognize the lead car next time.

| Follow | What changes over time |
| --- | --- |
| **Friends** | Returning guards can form friendships. A survivor who knows the killer can give you a lead during questioning if the killer still holds a hostile post. |
| **Personal finances** | A local who’s short on cash may run from a collector. Steady work can be more appealing after a rough patch, and paid wages help crew members recover. |
| **Favors** | After two game days, someone you helped can warn you about a raid, identify an officer at a known site or bring your crew supplies. |
| **Vehicles** | Convoy cars keep a number and trip history. Wreck or take one and watch for its replacement. Contract rides also get numbers. Ordinary traffic gets driver and model sightings. |
| **Families** | Track gains, peak holdings, succession, collapse and a return to power. An existing campaign starts with its current territory. |

Look in **People** for individual records. For family and fleet history, choose **Crew → History** on the wall or select a family on **Map** and press **Space** or Xbox **X** in Classic. [How the records work](GUIDE.md#who-remembers-what)

**Longer campaigns.** A local SQLite database replaces the old campaign storage limit and keeps up to three rotating backups per runner. VISE still runs gameplay. You can keep Story slots separate or share a campaign. Older builds see only the data from before the switch.

**Less work per frame.** People reads small batches and sends large sorts to a background worker. The wall cursor can draw in one call, down from 34 for the pointer and 46 for the grab hand. Offline tests covered 100,000 People records at 16 and 32 MiB. The smaller budget triggered memory warnings. Live performance still needs testing.

## What changes in Story Mode

In **Options → Gameplay**, choose **Contracts only** for John Dog’s jobs or switch individual features on and off. Each campaign remembers its own settings. Turning the preset off restores your previous choices.

- **Persistent NPC histories.** Survivors remember wounds, interrogations and broken truces. Rivals can earn nicknames, come back stronger or join your crew. The new database removes the old 10,000-person cutoff and keeps detailed history separately from the active campaign.
- **38 bases you can capture and staff with your gang.** Eight rival gangs fight for territory even when you’re elsewhere. Follow the money, hunt down officers and watch who takes over when a leader falls.
- **Your own crew.** Start with room for 12 hires and expand to 40 through **Crew → Upgrades**. Assign managers and fund raids. Pick a color, emblem and look in **Crew → Style**. Bring up to two bodyguards, give individual orders and choose who rejoins after loading. Coordinate passenger seats and buy suppressors for compatible kits.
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

Standalone Setup downloads the latest official Windows VISE bundle and checks its SHA-256 against GitHub. The 0.7.5 offline package includes VISE 1.2.6. **Restore bundled VISE 1.2.6** returns a verified newer version to the packaged version. Other mods sharing that runner use the same VISE files.

**Already running a trusted copy of VISE?** Select **Perpetuity only (VISE detected)** to leave your loader, VISE files and `vise.ini` untouched. This also works with a custom `xinput1_4.dll`. Setup checks for required files. You’re responsible for verifying the existing loader, compatibility and settings. Choose this option again on future installs.

[Setup, backups and removal](INSTALL.txt) | [Release checksums](SHA256SUMS.txt) | [Release notes](https://github.com/wShimp/Perpetuity/releases/tag/v0.7.5-alpha)

## Report a bug

[Open an issue](https://github.com/wShimp/Perpetuity/issues/new) with the runner and version, what you did, what you expected and what happened. For a spawn or turf war problem, include the site or NPC name. For a crash or freeze, [generate a support report](GUIDE.md#report-a-crash-or-freeze). Include the time and time zone. Review any attachments before posting to a public issue. Keep saves, keys and game files private.

## Open source

Perpetuity is open source under the [MIT license](LICENSE). [Build from source](BUILD.md) or explore the [gameplay scripts](source/src), [native plugin](native) and [installer](installer). Third-party components retain their own licenses.

## Unofficial project

Perpetuity contains **no Rockstar Games or Take-Two Interactive game source code**. The download includes no game executable, game scripts, extracted game art or audio, game keys or runner. It includes third-party VISE compatibility data such as build identifiers, offsets and short byte signatures. You supply the game.

This independent project has no affiliation with or endorsement from Rockstar Games or Take-Two Interactive. Grand Theft Auto and related marks belong to their respective owners. [Third-party credits and distribution notice](NOTICE.md).
