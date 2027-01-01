# Perpetuity 0.7.5 Experimental

GTA VI Story Mode · Windows x64 · VISE 1.2.6

See INSTALL.txt for setup. This experimental version may have undiscovered bugs. Back up your Story Mode saves, the runner’s `scripts/.data` folder and `%LOCALAPPDATA%\Perpetuity\Runners` together. For testing, use a separate Story slot with **Per save** selected. The game keeps running with the menu open.

## From Perpetuity Extended

These features adapt [Bessv2’s Perpetuity Extended RC20](https://github.com/Bessv2/Perpetuity-Extended/tree/cd339d0ddef7a50bc3b6c13bec44193d0103b5db). They work in both F3 layouts.

- **Crew → Runs.** Choose a product and buyer, then drive or dispatch a reserve. Stop at pickup and delivery for two seconds in the driver’s seat with no wanted level. Another buyer can pay more while demand recovers. Interception tips use discovered rival operations. Clear their defenders and approach on foot. Runs require Operations and Operation income.
- **Watch a target.** Follow an identified outdoor target through two stops unseen. Look for a chance to draw them away. Check People for leads. Calm leaders and trusted bodyguards have conversations that can continue on later days. Use your Question control near them.
- **Look for scouts.** When warned, stop the named scout to delay that specific raid by six in-game hours. Rivals can add up to three guards against ordered crew attacks after losses. Their preparations wear off. Gameplay has separate switches for Drug runs, Target routines and Tougher targets.
- **Map and instructions.** Set a route to a waiting job on GTA’s map and move six metres to read the offer when safe. You still decide whether to accept. Route on acceptance respects an existing route. Clear guidance starts off. Enable it for brief next steps, or move messages to the top center. In Experimental these settings are under **Alerts & jobs**.
- **Options → Compatibility** checks Story identity, storage, controller support and BuckMe. New installs use VISE directly. An existing Perpetuity companion can still supply older slot IDs, raw pointer events and update checks. Without it, use Setup for updates. For mouse movement with VISE’s named virtual controller, enable F2 Mouse Look. Keyboard and physical controller controls remain available.
- **CNF v2 (experimental)** gets VISE keyboard and mouse support automatically with a full install. Existing control setups stay in place. With the plugin running, disconnect physical controllers, focus the game and press **F2** for mouse look. Check [INSTALL.txt](INSTALL.txt) for compatibility limits.

## Find your way around

Press **F3** in free roam, or hold **R3** and tap **D-pad Down**. With the menu open, press **Tab** or both shoulders together (**LB + RB** or **L1 + R1**) to switch layouts. If Tab opens your menu, use **F2** to switch. The choice stays with this installation across Story slots. Both layouts use the same campaign, settings, world interactions and interrogation system.

**Classic** uses the compact tabs from 0.5.16. Press **Q / E** or tap a shoulder to change tabs. Use arrows, WASD or the D-pad to move, Enter or the controller confirm button to select, and Backspace or the controller back button to back out. In Crew, use **Space** or **X** on Xbox to mark recruits or select an assignment for GPS. **Menu layout** is the second item in Options.

**Experimental** opens at the crowned skunk by default. Select **Use Classic** below the title or choose **Options → Display → Menu layout** to switch. Contracts, Crew and Map are on the left. People, News and Options are on the right. Select a tag to open that area. Only the area you are using is drawn.

- Move the cursor with the mouse or left stick. Each tap of WASD, an arrow or the D-pad moves to the next target in that direction.
- Hover over the Map or Crew map to zoom around the pointer with the wheel or right stick. Drag to pan. The skunk and other areas stay at a fixed size.
- In News, the counter shows which story you are reading and how many are available. Scroll with the wheel or right stick, drag the scrollbar or click its track.
- Click or press Enter, A or Cross to select. Use the painted back arrow, Backspace, B or Circle to go back. The menu hotkey closes the wall.
- Use H or D-pad Left to help when prompted outside the menu. Use U or hold L2 or LT and tap D-pad Right to question a downed person.

The wall holds Perpetuity’s campaign timers. GTA’s world can keep moving while you read.

You can also select **Perpetuity** on the in-game phone in free roam. Look for the crowned skunk. If the first page is full, press Down on the bottom row to check the next page. The shortcut needs the VISE phone bridge. Perpetuity alerts appear as brief on-screen notices.

In **Options → System → Menu hotkey**, select the binding and press your preferred key. Escape cancels capture. The controller shortcut stays the same. For labels, use the switches, choices and sliders in **Display** and watch the preview.

If VISE stops a menu draw, Perpetuity switches to a standby renderer. If the entire overlay stops, the menu gives controls back within about two seconds while the script is running. Press your menu key to reopen once the overlay is available. Your campaign stays in place.

On first use, a campaign without a saved language follows VISE when it is set to English, French or Spanish. Other languages default to English. Existing choices take priority.

In **Options → System → Language**, press Enter, choose **English**, **Français** or **Español** with Left and Right, then press Enter to apply. Menus, conversations, alerts, news and John Dog’s letters follow the campaign language. Names, older records and text without a translation may still appear in English.

In **Options → System → Check for updates**, press Enter or the controller confirm button to compare your version with the latest public Windows release and preview its notes. You can keep playing while it checks GitHub. If an update is available, close GTA and your runner. In Setup 0.5.14 or later, choose **Check for updates**, approve the Setup update and restart if prompted, then choose the mod update. Setup downloads the files for you.

## Report a crash or freeze

1. Open Setup soon after the problem, ideally before restarting the game. Select the runner you were playing on.
2. Click **Generate Support Report → Choose location…** and save a new ZIP outside the runner and campaign folders. You can do this offline.
3. Read the three text files before you share them. If you choose to send the ZIP with a bug report, include the approximate time and time zone, what you were doing just before it happened and whether you can reproduce it.

The storage plugin keeps up to three sessions per runner, each with up to 64 records. These cover events such as opening a menu, starting a raid, saving and script errors. A missing shutdown marker can also mean you closed the runner by force. It doesn't identify the cause.

- **summary.txt** lists available versions, file checks, selected VISE limits and frame generation settings, Windows and hardware details, plus up to three matching Windows errors or hangs from the last seven days.
- **sessions.txt** shows recorded events in order with UTC times and, when available, the Perpetuity script and line where an error occurred.
- **activity.txt** summarizes recognized events from the end of the VISE log. It can show which overlay VISE selected, the last recorded startup stages and samples of slow frames. First-chance exceptions may be handled normally. Their presence alone cannot tell you what caused a crash.

Setup leaves out saves, usernames, file paths, raw logs, configuration files and memory dumps. Nothing uploads automatically. Keeping saves during uninstall keeps the local diagnostics too. Full uninstall clears them for that runner. Delete exported ZIPs yourself when you’re done.

## Campaign saving

Open **Options → System → Campaign saving** and select a choice. Check the campaign ID and completed jobs, confirm the switch, then load a Story save. Until you reload, the current campaign stays active.

- **Per save** is the default. Each distinct Story ID has its own campaign. VISE stores the ID the next time you save GTA. An older, untagged save without the previous slot reader gets a new ID. If you expected your existing progress, use **Link** and check the source ID and job count.
- **Separate copy** appears for VISE-tagged saves. Autosaves and Save As copies can inherit a tag. Leave All saves first. Load the copy, confirm Separate copy, save GTA into that copy, and reload it to begin a fresh campaign. Keep the original Story slot intact. The current session remains on the old campaign until reload. With the existing physical slot reader, separate slots already have their own IDs.
- **Link** lets this slot continue another campaign on the same runner. For example, open your manual save first and note the campaign ID. Load your autosave and link it to that ID. Repeat for each additional slot you want to use.
- **All saves** uses one campaign for every Story slot on this runner, including unrelated playthroughs. This can carry spoilers into a new game. It does not synchronize with another runner, computer or Rockstar account.

Sharing includes territory, jobs, crew reserves, records and campaign options. Each Story slot keeps its own BuckMe balance, pending payments and receipts within that campaign. The first link needs space for a backup of the source campaign. A link leaves the other campaign in place. Returning to **Per save** restores separate progress on this slot. Existing links on other slots can resume when you leave **All saves**.

### Campaign storage in 0.7.0

On first launch, let Perpetuity finish copying and verifying your VISE data. Check your territory, jobs, crew and funds. The original `scripts/.data` stays in place. Downgrading will only see your earlier progress. Once imported, your campaigns use SQLite. VISE still runs the mod and provides Story IDs on supported installs.

**Options → Compatibility** identifies the storage system. Setup shows the correct folder under `%LOCALAPPDATA%\Perpetuity\Runners`. Each runner path has a different folder. Close the game and runner and copy the entire folder before moving your runner or restoring data. Keep your Story saves and original `scripts/.data` too. See INSTALL.txt for how to recover from one of the three rotating backups. Restoring one rolls back every campaign on that runner.

New People records can pass the old 10,000 limit. Inspect People for contact and injury history, open a site for its leadership changes, check Crew for balance changes, or scroll back through earlier news. Cash history records the change between successful saves. Earlier events already discarded by older versions cannot be reconstructed.

If saving fails, check `vise.log`, disk space, folder access and whether PerpetuityStorage.asi loaded. Keep the original files. A legacy import may still need the VISE storage setting in INSTALL.txt. Avoid switching campaigns until saving recovers.

### Who remembers what

The following records use the local 0.7.0 campaign database. On an existing campaign, family history starts with the territory each family actually holds when tracking begins. Shorter histories from earlier versions remain available where they were saved.

- **Friends and grudges.** Returning guards can become friends while working the same post. When one dies, the survivor can remember who did it. Check their People history or talk to them. An officer lead from a successful interview can point to the killer if that exact person still holds a hostile post. A cause of death the mod couldn't verify stays unknown.
- **Getting by.** A civilian low on cash may run from a collector. A person you helped while they were struggling can be more interested in a steady job. Paid crew wages can help them get back on their feet. People shows a short financial description. These are simulated personal savings, separate from your Story bank balance.
- **Returning a favor.** After two in-game days, someone you helped may identify an officer at a familiar site, warn you of an actual raid or buy supplies for your crew. They need an opportunity to help. Only one favor can come back per game day. Repeated treatment won't stack rewards, and hurting someone yourself can cost you their help.
- **Recognizable rides.** Look for a vehicle number and trip count when a convoy car returns. Wrecking it or taking the wheel can put a different car on the next run. Assigned contract vehicles also get a number. Ordinary traffic records what someone was seen driving. Seeing the same model twice doesn't establish that it's the same car.
- **A family's rise and fall.** Check peak territory, gains, losses and changes of command. A gang can lose its last operation and later make a comeback. Undiscovered locations stay unnamed. A site waiting for your crew to move in counts when they actually take over.

**Experimental** — Open Crew and select **History** above the roster for your own crew, or select a rival family first. Switch to **Vehicles** when there are trips on record. Use the wheel or right stick over the list, or select **Older** and **Newer**. In People, select a name and choose **History** or **Vehicles**.

**Classic** — Choose a family on the Map and press **Space** or Xbox **X** for its history. The same shortcut opens the selected person's history in People. Use up and down to scroll, left and right to switch to vehicle records when available, and Back to return.

BuckMe deposits settle automatically. A full account or a refused deposit leaves the unpaid amount for the next payday. If a transfer is interrupted after submission, Perpetuity counts it as sent once. Later earnings remain eligible for deposit. The last-credit receipt shows only confirmed deposits.

## Street reports and injury records

These two preferences apply across campaigns on the same runner.

- **Options → Alerts & jobs → Quiet street reports** suppresses routine patrol, drive-by and wire alerts. It starts off.
- **Options → Display → Poses and gunshot paths** starts on. People records poses and draws gunshot paths when the game supplies enough information. Turn it off to save basic injury details and outcomes for new encounters. Existing records stay intact.

## Choose your crew’s look

Open **Crew → Style**. Choose **Color**, **Emblem** or **Crew look**, then select a style directly. **Mixed** keeps a varied roster. Streetwear, Hip-hop, Downtown, Nightlife, Formal and Sportswear use different character models and can change faces. Under **Recruits**, choose whether hires keep their original looks or follow your crew look.

Open **Crew → Reserve** and choose **Manage** beside a hire to change their appearance or weapon. **Original** restores their saved appearance on the next call or assignment. **Crew look** follows your Style settings. Use **Crew → Upgrades → Bodyguard kits** to review the cost of equipping multiple hires. Purchases come from crew reserves. If the game cannot equip an item, the guard uses their standard kit.

In **Crew → Funds → Earnings**, choose whether to hold earnings in Perpetuity or resume automatic BuckMe payouts.

## Intercept an incoming raid

Follow the advance-party marker from the rival’s nearest staffed site toward its target. At a distance it shows an estimated position. Travel time counts toward the response window.

With **Street encounters** and **Drive-bys** on, a nearby party can arrive in two cars with four attackers. The convoy needs a clear, dry road, room for both vehicles and time to approach. The game checks the occupants before sending the cars out. If you take a vehicle, Perpetuity releases it from convoy control. Cars stop when there’s no usable road ahead. If a convoy can’t form, up to two scouts can appear on foot when the area is clear.

Stop attackers before they arrive to reduce the force at the site. Only confirmed defeats count. The site display separates incoming waves, missing posts and incapacitated defenders. Attack a family and its other sites stay alert for six game hours.

**Seek lead** marks a known site with a gold question mark on the Perpetuity map. You can also choose an officer through Crew. An ally from that gang can tell you who runs the site during a peaceful reunion. Stay in sight on foot within 8 meters for three seconds. You can also listen to a meeting between two members within 12 meters for three seconds. Losing sight of the speaker or interrupting the conversation resets the listening time. Check People to see who helped. A change of command makes the old tip expire.

When questioning a downed gang member, compare the willingness score to the requirement beside a question. **Press for an answer** previews three approaches. You can back out freely before committing. A rival may recognize a tactic you tried before. Once you commit, the conversation shows how the person reacted and the change in willingness.

When a patrol stops to talk, stay on foot within 12 meters and keep the speaker in sight for three seconds. You can overhear a tip about the officer at their home site. Combat interrupts the conversation.

## Choose what runs

Open **Options → Gameplay**. Use Up and Down to highlight a feature and Enter or the controller confirm button to switch it on or off. Each campaign keeps its own choices.

**Contracts only** keeps John Dog’s letters, searches, targets, guards, bonuses and BuckMe payments. Other automatic activity pauses and only targets get name labels. Turn the preset off to restore your previous choices. Your crew, site ownership and history stay saved.

For a custom setup, leave Contracts only off and choose individual features.

| Setting | What changes when you switch it off |
|---|---|
| Hitman contracts | John Dog holds an unanswered offer. You can finish an accepted job. New letters wait until you switch it back on. |
| Operations | GTA handles the sites. Perpetuity pauses operation spawns, site income, leadership changes, handoffs, takeovers and wars. |
| Site takeovers | Killing a leader leaves the family in control. Existing claims and handoffs can finish. Turf wars can still change ownership. |
| Gang wars | No new automatic wars, raid tips or crew raid orders. An active battle plays out. |
| Raids on your crew | Rivals can still attack one another. Your crew gets no new attacks. |
| Operation income | Your sites pause pay and Trust cycles. Pending payments still arrive. Missed cycles earn no back pay. |
| Leadership challenges | Veterans stop ousting living leaders. Vacancies can still be filled. |
| Street encounters | Random street scenes end. Contract parties stay in place. |
| Reprisals, Drive-bys, Funerals | Turn off each type of future encounter separately. Funerals also controls tips and markers for gatherings. |
| Questioning | The prompt and both input shortcuts turn off. |
| Bystander records | People stops recording new bystanders and wildlife. Characters involved in jobs, crew and encounters still keep their records. |
| News feed | New stories stop. Earlier reports stay in the archive. |

Turning off a parent setting keeps the choices beneath it. Switching off wars, disabling operations or enabling Contracts only cancels scheduled attacks. Switching off raids on your crew cancels only scheduled attacks against you. Finish an active battle or resolve a takeover claim before pausing operations or enabling Contracts only.

## Play in Sandbox

Open **F3 → Options → Sandbox**. In Classic, choose Sandbox below Menu layout. In Experimental, choose the Sandbox tab. Every switch starts off. Each campaign remembers its own settings, so Story saves linked to the same campaign share them.

- **Bodyguards** — Make both active hires invincible, give them unlimited ammunition without reloads, or set accuracy to 100. Each switch works independently. Invincibility prevents new damage and leaves existing injuries alone. Hold fire still works.
- **Crew wins turf wars** — Your crew wins when a raid resolves, on attack or defense, including off-screen battles. Raid costs and casualties still count.
- **Empty gang sites** — Leave the area and return to skip regular staff and guard dogs. Your roster and home furniture stay intact. Battles, active claims, outstanding objectives, contract characters and bystanders can still appear. Turn this off and revisit to meet a leader for a takeover.
- **Guaranteed takeovers** — Eligible claims get a 100% roll. Defeat the leader or clear a genuinely vacant post, complete any site objectives and leave the area. The usual handoff still applies.
- **Crew and income** — Double future gross site income, waive future wages, earn manager Trust four times as fast or move home without waiting 24 hours. Existing debts, signing fees, pending payments and contract rewards stay unchanged.

**Reset sandbox** turns off all ten assists. Money earned, territory gained, casualties and other campaign changes remain. Use a separate campaign if you want to keep a regular playthrough untouched.

## Read the map

Move over the map to zoom in around the cursor. Your position and known operations share a north-up view. Hover over a family above the key to see its holdings. Point at a site and move to the nearby actions for GPS or site history. Browsing leaves your route alone.

In **Options**, look under **Display** on the wall or **Gameplay and display** in Classic. Each campaign remembers two independent settings for the Perpetuity map.

- **Fog of war** starts on. Terrain follows GTA’s exploration where available, or your travels this session. Turn it off to see the full terrain.
- **Show all gang sites** starts off. Turn it on to see and route to every active site, even in fog. Viewing a location leaves visit records and leader intel unchanged. GTA’s own map keeps its usual discovery rules.

**Options → System → Map Key** explains the symbols. Crossed flags mean a turf war. A clock in a gang’s color means its crew is moving in. A yellow question mark inside a search circle belongs to a contract. A white question mark signals a street encounter. Hold **D-pad Down** for nearby sites within one mile. Your route, active objectives and raids remain visible. A new campaign can start with no known sites. Visit an operation in free roam or follow a tip to reveal it. Owned and previously held sites, pending claims and handoffs can also appear. If a familiar map looks empty, check your Story slot and campaign ID before changing any save settings.

## Visit an owned site

Approach the manager or site toolbox on foot during a quiet visit. Press **H** or **D-pad Left**. Move with the mouse, left stick or directions. Confirm with Enter or A and back out with Backspace or B. The manager sees the same site settings as the toolbox.

* **Guards** sets a target of two to five for your next visit. The manager is separate. Each extra post above the current allowance costs $1,250 once while you hold that site. Reducing the shift keeps the paid capacity.
* **Breed** buys a guard dog for $1,800 from Crew reserves. Check the replacement warning before confirming. **Name** lets you rename the current dog for free.
* **Sleep** lets you choose one to eight hours. Confirm to rest. Avoid active jobs, encounters and turf wars. **Coffee** restores stamina and **Snack** restores up to 15% of maximum health. Stay through the animation. Each refreshment has a 90-second cooldown.
* If a station is too far away, back out and follow its compass direction and mint marker. You can also use **H** or **D-pad Left** at that station. The manager offers the activity directly when furniture cannot be placed.

A wardrobe or gun locker may appear at the site. These are experimental. A marker alone does not confirm that GTA can open the storage menu or show your character’s belongings. Keep using your usual storage locations if no working prompt appears.

## Develop your crew

Open **Crew → Upgrades**. Equipment and training affect eligible fighters on their next deployment. Purchases spend reserves and stay with the crew through site losses. Each tier is bought separately, in order.

| Upgrade | Tiers and prices |
| --- | --- |
| Equipment | Security $10,000 · FIB $45,000 · SWAT $145,000 · Military $500,000 |
| Training | Range drills $5,000 · Marksmen $25,000 · Sharpshooters $100,000 |
| Recruiting | 20 hires $15,000 · 30 hires $60,000 · 40 hires $200,000 |

## Fund and order a raid

In **Crew → Funds**, choose **Add to reserves** to set aside pending BuckMe earnings, or **Withdraw** to put money back into your next BuckMe payout. Use the amount controls, then **Review** and **Confirm**. **Earnings** changes future payouts. It does not withdraw existing funds. **Max** selects the available amount. Crew reserves hold up to **$1,000,000**. Money already paid into your bank stays there.

Once you have an operating site, select a rival site on **Map** and choose **Order raid**. The review shows the target, distance, deployment cost and remaining reserves. Back out for free or choose **Send raid** to attack immediately.

Deployment costs **$240–$690** depending on your reserves. Better-funded crews can send reinforcements sooner. You pay once, even if the attack fails. Join the fight within **six minutes** or let your crew handle it. Wait for any planned or active turf war to finish before ordering another.

## Who runs a site

At a site you own, each confirmed guard recognizes you as a friendly when they arrive. They keep their posts. When a rival attacks, they switch to defending the operation. Returning to the site applies the same check to anyone who has just arrived.

**Crew → Roster** lists both kinds of site lead. A foreman is the local who runs an operation until you send someone. They draw no crew wage and use no roster slot. A manager is a recruit you put in charge. They earn Trust and can be transferred or recalled. Each owned site has a tile pinned to its location on one shared map. Follow the line from a crowded tile to its pin. Zoom in for the hierarchy. Select recruits beside the map, then choose a destination. Use the actions beside a member to manage their assignment.

## Who you’ll meet

Women make up about one in three new gang members selected by Perpetuity over time. Each fresh post gets its own roll. A trio can have anywhere from zero to three women, and the next group has no quota to make up. Your crew and the unaffiliated gangs draw from their own pools. The eight named rival gangs use their own female models.

The starting leaders, named contract parties and people already in your campaign keep their identities. The game also provides its own residents, so individual locations can look quite different. Women can become rivals, take charge of a site, join your crew or serve as your bodyguard.

## Follow a rival’s money

Rival families can hold up to **$25,000**. Operations bring in money and cost money to maintain. Families also pay to send people into the streets and launch raids. Well-funded rivals can bring their next wave in up to nine seconds sooner. Deals and extortion can turn a profit if they go through.

Check a family’s balance and most recent transaction after a deployment. Interrupt an exchange and see what the gang misses out on. Your own contract rates and crew pay are unchanged.

## Approach a white question mark

Ordinary groups look for a business or recent pedestrian activity nearby. They need a safe place to stand and a connected path, so quiet stretches of road can stay quiet. Drive-bys still need room to drive. Memorials and raid convoys have their own destinations.

Ordinary street encounters now use four times the previous interval between opportunities. Actual timing depends on your route and nearby activity. Look farther down the street as well as close by. When only one eligible gang is present nearby, ordinary encounters favor that gang. A boss can travel in a convoy leaving their site. After fast travel or stepping out of a vehicle, you get at least **30 seconds** before a new random street group can appear. Traveling and fighting at a site leave tension intact.

Travel away from busy sites and contract parties. Slow below about 18 mph and get a clear view within **24 m** to reveal the scene. You can pull over and come back if you pass it at speed. For a **Help** action, get out of your vehicle, close the menu, keep a clear view and tap **H** or **D-pad Left**.

| Scene | What to try |
|---|---|
| Extortion | Use **Help** within 9 m of the collector before the exchange ends. |
| Execution | Use **Help** within 10 m of the captive and keep them alive until they escape. |
| Defection | Use **Help** within 5 m, then stay within 7 m for six seconds. Check **Crew → Recruits** after the encounter. |
| Wounded survivor | Use **Help** within 3 m. Stay beside them for two seconds. |
| Deal | Watch the dealer from 3–10 m away for three uninterrupted seconds. Get too close and the buyer may leave. |
| Informant | Approach on foot within 5 m for a tip about a leader or raid. |
| Reunion | Get within 8 m in clear view. Wait for recognition, then leave peacefully until you are more than 32 m apart. |
| Funeral | Stand quietly on foot with the lead mourner in view within 7 m for 20 continuous seconds. |
| Ambush | Look to either side for a rival’s backup. |
| Drive-by | Watch the passenger and the rival on the roadside. |

If you kill a family member, the family can hold a wake at its own gathering place. Ask another member **“What is your crew planning?”** to learn where. An imminent raid takes priority. You can also pass within 110 m of the location during the hour after a loss. The family needs at least a minute to gather, a living host and clear ground. The white question mark appears once the group is there, or earlier if someone tips you off.

New street groups wait while you search for a contract target. People in an undiscovered encounter keep their identities hidden until you approach or deliberately interact with them.

Someone you wounded might confront you, set an ambush or come after you in a passing car. A driver needs money and a clear stretch of road. A quiet reunion is rare, and an existing truce or alliance still protects you from that person's revenge.

An encounter can continue after a truce, a rescue or a word of thanks. Moving well away, entering another operation or starting a battle can still end it.

Look under **News** for follow-up stories and **People** for individual histories. **Brief alerts** and **Menu and event sounds** can be switched off separately in Options.

## How rivalries start

Someone who defeats you or escapes two separate fights can become a rival. A first escape can also count if you questioned them, both of you drew blood, you wounded them repeatedly, you broke a truce or they lost a friend. An officer with a grudge can lead a reprisal. Discover the encounter to meet your new rival. Driving past an unopened question mark won’t create one.

Routine member and raider deaths stay in **People**. Higher ranks and your assigned crew still get a brief alert with a short click.

## Work a contract

With **Options → Gameplay → Target routines** on, new targets can be halfway through an errand when you arrive. At the diner, watch for a rider with a passenger. At Swampy Sal’s, check the water for an airboat. Two locations have helicopter flights. Existing offers keep their original behavior.

If traffic, terrain or the runner prevents a departure, the same target can continue on foot. Check the letter again for the updated clue. Once you identify someone on foot, follow them unseen through two stops to look for a chance to draw them away.

Read John Dog’s letter on the wall. Use Up and Down to shuffle between jobs. The bold text below his signature gives mission details. Choose **Accept** or **Decline** to mark the line with a red X. John stamps **Complete** the first time you see the finished job. Search the lot and nearby paths first.

All 50 contracts can use indoor locations once you’re inside. The game must confirm a loaded room and a walkable surface on your floor. The guards must arrive in the same room and on the same level as the target. At **Status Auto Imports**, check the showroom if you can walk inside. If the building is inaccessible, check the frontage by the EV chargers and reread the letter. The search circle stays the same size. At **Gino’s Ice Cream**, the party avoids a section of the parking garage where the floor was unusable.

Center the target in your binoculars, DSLR viewfinder or zoomed rifle scope for about two thirds of a second. Only one visible person is identified at a time. Moving to someone else starts a fresh look. No photo or shot is needed. Lowering the optic keeps the record in People and restores your normal name distance. Floating names must be enabled.

If nobody appears, stand near the entrance or outside at street level and choose **Contracts → active letter → Retry spawn**. **Easy contract mode** under **Options → Alerts & jobs** shows a crosshair from acceptance.

Contract fees scale with story progress. The quoted fee stays fixed once John sends the offer.

## Bring a bodyguard

Open **F3 → Crew → Roster** in Classic or **F3 → Crew → Reserve** in Experimental. Choose an off-duty hire, then **Manage → Bring as bodyguard**. Repeat for a second hire. Each has their own call, shield, Trust and first-aid attempt. A mint shield marks a companion. If the shield turns gold with a cross, stand within 3.5 m on foot, select that hire again and choose **First aid**. You can still call the second guard while the first needs help.

Select the active hire for their orders in either F3 layout.

- **Wait** keeps that person in place. **Follow** brings them back. A following guard can match your crouch and sneak on foot when free to move.
- **Defensive only** makes a guard ignore passing rivals until there’s an attack. Regular duty keeps the usual rival response. **Hold fire** takes priority over both.
- **Rejoin after load** remembers the hire and their firing orders in this campaign. It waits for safe free roam on foot. A waiting position, car and seat are temporary. **Dismiss bodyguard** clears the assignment.
- **Lower window** and **Raise window** control the window next to that passenger in a supported seat. The two guards reserve different seats. A two-seat bike only has room for one passenger.

Guards can respond to attacks from vehicles and attempts to pull you out of a car. A police pursuit alone won’t order them to fire. Guards can defend against an officer who actually attacks. The game still controls pathfinding and some reactions.

For a suppressor, choose an off-duty reserve and equip an AZ1200, VF5 or Duke 556. **Buy suppressor** costs $250 from crew reserves for that hire and weapon. Once bought, removing and refitting it is free. It goes on their issued gun when deployed. If you recall someone already out in the world, they keep their current equipment. If the game refuses a component, the purchase stays in their kit.

If the game takes a moment to register a recruit, the call waits for that person. A friendly recruit can still follow you when there’s no party slot. A guard who falls behind on foot can jog to catch up once free to move.

Your crew can respond to a nearby attacker while your weapon is holstered. Your active bodyguard is excluded from hostage selection where the game supports it. If a robbery still makes them surrender, they can recover on foot when able to move. When a contract or reunion ends, fallen people can stay for up to 90 seconds after cleanup before the game takes over. Leaving the area or reaching the 16-body limit can return them to the game sooner.

## Fight for a site

If a family keeps a site after losing its leader, it takes **48 to 72 in-game hours** to appoint a replacement. A truly vacant post allows a lower-chance takeover once you clear the defenders. A leader who hasn’t loaded still holds the job. Each distinct unnamed defender you kill at the site adds three percentage points to **Takeover**. Clearing every defender at a vacant post still leaves a chance of failure. Check the displayed odds, then leave the area to resolve the claim. A successful roll with GTA objectives outstanding stays pending until the game reports completion.

With **Brief alerts** on, the site display shows your role and the fighters actually standing on each side. A blocked approach means deployment is retrying. The minimap marks opposing defenders at a rival site or attackers at yours. Real crew members protect the site when attacked. When the fight is down to one or two defenders, look for a compass direction, distance and, when available, a floor or interior hint. **Last seen** marks the last confirmed location until contact returns.

A former ally who takes charge of a rival site used your friendship to rise through the ranks. Their promotion ends the alliance. Check People and News for the story.

New attacks on your crew give you five minutes plus 15 seconds per kilometer of travel, up to seven minutes. If you never show up and the attackers win, they now have a 65% chance of taking the site, up from 50%. Home stays protected.

If the clock runs out while you’re at a contested site, the timer reads **Live**. Neither side wins by having more people there. The fight stays open until one side runs out of fighters, including any remaining waves. Defeating the defending leader preserves your chance to claim the site while the fight continues.

When you leave, the campaign can settle the fight as usual. Surviving defenders keep their identities through a takeover. Results already recorded in your campaign stand.

## Raid sizes

The first local visit to a new raid allows at least 60 seconds for two waves or 90 seconds for three. Large garrisons can draw extra attackers up to the 12-person limit. An attack already underway keeps the force it committed. These are the planned minimums. Arrivals still depend on clear ground and successful spawns.

| Attackers | Waves | Sites |
|---|---|---|
| 12 | 4 + 4 + 4 | La Cascara Motel, Nova Auto Junkyard, Industrial Weed Grow, Kingpin Bowling, Palmer Fishing Warehouse, Saber Shipping Facility, Sunrise RV Park |
| 10 | 4 + 3 + 3 | Brooks Boatworks, Casa Guardia, Farm Fix Meth Lab, Mill Station Radar Base, Saber Shipping Yard, Watson Bay Safehouse, Weed Grow |
| 8 | 4 + 4 | Chatfield Storage & Logistics, Fishing Shacks, Irons Building Supply, JanJak's Garage, Kamar Devon Community Center, La Perle Trap House, Leonida Carrier Warehouse, Manatee Motel, Parlor Apartments, Sound4Sound Studio, Stash House, Vespucci Mansion, Walker Farm |
| 6 | 3 + 3 | Biker Hideout, Carter Mining Boathouse, Cigar Import Front, Exotic Animals Front, Gas Station Meth Front, Hog Stars Garage, Illegal Sneaker Trade, June Warehouse, Ocean Beach Lab, Slator Towing Inc, Southside Trap House |

## Journal

In **People**, scroll the names on the left. **Filters** opens beside the list. The selected person’s details and injuries remain visible on the wall.

Select a person to see their latest recorded hit on the rotating wireframe. The dashed line shows the estimated direction of impact. For gunshots with enough recorded detail, the solid line shows where that direction crosses the injured part of the model. It cannot establish whether a bullet actually exited. **Simulated path** lists up to three structures the shot may have crossed. These estimates have no effect on health or combat. Earlier recorded hits appear under **Hit history**.

Open **People** and select a wildlife encounter. Color variants such as Leonida Wild White Tom now use their species' wireframe, including older English entries. If the game saved only a partial pose, the viewer uses a complete anatomical reference and overlays any recorded hit direction.
