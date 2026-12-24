# AquaAnimon

## Usage

Join **Anímon**, then run this loader in a compatible executor:

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/aquapy1075-blip/AquaAnimon/main/AquaAnimon.luau"))()
```

The script waits for the game, LocalPlayer, PlayerGui, and required replicated data to load, then waits another two seconds before starting. The same one-line loader can be used in AutoExec; no separate loading wrapper or local build file is required.

**RightShift** opens the menu, **F6** stops Auto Hop, **F8** pauses, and **End** unloads. Current build: **v2.2.87**. Executor API support varies; a Roblox LocalScript alone cannot run this loader.

## Dabura-only Auto Hop

**v2.2.80** fixes **Auto Hunt Dabura + Auto Hop Server** staying on "Waiting for Meteor Crash" when no other boss hunt is enabled. With Auto Hop enabled, an absent Meteor Crash or a completed Dabura proceeds through the normal hunt cycle and server-hop pipeline. With Auto Hop disabled, the watcher stays in the current server and releases farming between spawns. A new Meteor Crash during server discovery cancels the pending hop so Dabura is rechecked; co-op Host waits for its configured group, and Member follows Host. Scheduler, late teleport and existing regression tests pass; a live cross-server run remains unverified.

## Submarine

**Submarine → Teleport to Submarine** uses the existing route to Dawn Island, hovers above the water 35 studs in front of the cave entrance, clicks the nearby water and confirms the native **SURF?** prompt, then sails from outside into the black gate. The Travel tab's **Submarine Lab** destination uses the same route. Arrival requires the actual `Map3(SubmarineLab)` map; accepting a travel call alone is not success. Automation pauses after the trip so it does not immediately take the player away; **F8** resumes it. **Cancel Submarine Travel** stops movement and pauses automation.

**Auto Diving** waits for a free dive on the server, travels to the lab, tries to jump ashore and starts the NPC dialogue. It pauses for manual play when the dive opens. Press F8 after finishing. Automatic dismount and dialogue confirmation still need a complete live test.

**Diving cooldown** displays the remaining free dive time and paid dive credits from the server's read-only status response. It counts down locally, refreshes every 60 seconds and provides a manual refresh button. Missing, timed-out and stale responses are labelled rather than treated as a ready dive. Travel and cooldown display do not start a dive or buy a recharge.

## Multi-member co-op raids

**v2.2.83** Each client removes Members absent from the Host server for over 10 continuous minutes and saves the shorter roster. The last Member leaving switches Host to Off after the timeout. Members never remove Host. Timers start locally and reset on rejoin, reload or server change.

**v2.2.79** fixes Members readying before the entire configured group has joined the raid lobby. Each account enters every other teammate's Roblox username, separated by commas. Host lists all Members; each Member lists **Host first, then all other Members**, omitting its own name. No player-count setting is needed: the group is the local account plus its configured teammates, up to eight total. Every named player must occupy a distinct lobby slot with a lineup before any Member sends Ready. Host readies after every configured Member is Ready. Outsiders cannot replace a missing named teammate; a departing teammate causes Ready to be withdrawn or the lobby to be retried.

For a three-player team with Host `HostUser` and Members `Alpha`, `Beta`: Host enters `Alpha, Beta`; Alpha enters `HostUser, Beta`; Beta enters `HostUser, Alpha`. Click **Apply Raid Partners** on every account. Existing Member configs containing only Host remain two-player configs until the other Members are added. Each account must configure the same group.

`coopPeerId` / `coopPeerName` identify Host on a Member, and mirror the first Member on Host. `coopMembers` stores Host's Members or a Member's other Members. Load, import and live apply validate the full roster, rejecting duplicate, self and over-limit entries. Host waits for every Member to be present and settled and chooses hop servers with enough slots for the whole group. Member follows only Host via native Link with friend fallback, and waits locally when Host is present but another Member is absent. Simulated readiness tests cover three named players, outsiders, missing lineups, duplicate slots and Ready withdrawal; a live three-client raid remains unverified.

## Canonical catch targets for all native variants

**v2.2.76** fixes selected variants being attacked despite Weaken being off: native species 242 is named **Ice Mage** in Anidex but its model is **Festive Ice Mage**, so the former direct model-name comparison missed it. Target matching now prefers `ScoutSpecies` → canonical Anidex name. Before that attribute replicates, exact native `model`/`variantName` aliases map to the same canonical choice; arbitrary prefixes are not stripped. The shared target check protects the catch branch, late attack guard, wild-mode flee guard and native horde members. Catch Once also removes the canonical saved selection only after native catch confirmation. Weaken's species lookup retains authoritative IDs instead of discarding a record because its display/model name differs; this release does not remove Weaken's existing critical-hit risk.

A read-only audit ran the updated production name/index/attack/flee helpers against **all 186 native Anidex entries**, including **22 differing model names**. All **5,328 checks** passed across native names, model/variant aliases, normal/Shiny suffixes, with/without replicated IDs, empty selections and selected-target protection. Examples beyond Festive Ice Mage include Corrupted Tyrant V2–V4, Big Purple, Dr. Stone and other Festive forms. This validates recognition and guards, not a live successful capture of every species or a guarantee against every gameplay failure. Offline regressions include the actual catch branch with Weaken off, exhausted balls, Catch Once and HordeFx variant membership. Per-area selections, ball ordering, shiny filters, Signature behavior, profiles and private settings are unchanged. Keep **Weaken Before Catch off** when no attacks are wanted.

`tests/build_catch_audit.ps1` generates a bounded, read-only diagnostic from the current production helpers for repeat auditing against the game's replicated Anidex. It uses isolated option/model doubles and does not battle, throw balls, move the character or modify the running controller.

## Present landing validation

**v2.2.75** addresses reported underground Present teleports. Gift placement now uses short ground probes near the gift's height, accepts only Christmas map/terrain support, checks four footprint corners and overhead body clearance, and places HumanoidRootPart directly using character hip/root height. Neighboring spots are preferred; a center-only spot uses an explicit nonzero facing direction instead of constructing a look-at frame from two identical points. After settling, a fallen or displaced landing cancels the click and restores the previous root frame when the same character/map remains and no battle/cutscene has begun. Missing support or clearance skips that attempt; no movement is forced through unverified ground. Existing bounded retries, native ClickDetector pickup and event priority remain unchanged. Offline regression coverage and compilation pass; live landing verification is still pending because the connected client did not respond during inspection. No personal settings were changed.

## Native Link-first Member follow

**v2.2.74** makes Member prefer the game's **Teleport → Link → Find** mechanism: `Travel_Find(configuredUsername)` resolves the exact Host, then `Travel_Go("Main", jobId)` requests the native join. Native lookup is throttled to once per eight seconds; the existing 35-second friend discovery runs as fallback, with up to three seconds of initial preference for a pending Link lookup. Missing, rejected or slow native lookup permits friend fallback. A failed native join opens an eight-second fallback window; joins themselves are serialized, with immediate failure handling, a 30-second completion bound and three-second retry delay. Rate limits back off for at least 30 seconds. A still-unanswered join holds the duplicate-teleport lock rather than racing a second request; a late reply adds a transit grace period.

Native responses must match the configured Host user ID, main Animon destination and a valid server ID; current/full servers and stale responses cannot trigger relocation through cached fallback data. Config save and queued post-teleport loader remain mandatory. Host behavior, boss/event priorities, combat/lobby blocking, profiles, macros and private settings are unchanged. Read-only live inspection confirmed the native protocol and a same-server lookup returned in about 0.28 seconds; **cross-server Member join speed remains user-test pending**. Offline follow/priority regressions and wrapped compilation pass. This does not promise faster Roblox loading.

## Bounded Present pickup retries

**v2.2.73** gives native Present availability two seconds to settle after arrival and retries enabled gifts over at most three sweeps before releasing lower-priority bosses. Failed approaches and unacknowledged clicks no longer silently consume the only attempt. Ground placement checks the gift center and additional nearby offsets with a larger vertical probe, while retaining slope, native interaction-distance and priority checks. Overview reports gifts still enabled after bounded failures rather than hiding them behind a zero-attempt completion. Death Note still preempts gifts, and active battles/raid lobbies finish first. The existing 120-second visit and 30-click limits remain; this is one bounded visit, not waiting for new spawns. Personal configuration is unchanged. Offline regression tests and compilation pass; live pickup confirmation remains unverified.

## Statue-first Auto Clown Pirate

**v2.2.72** adds **Auto Clown Pirate** to Events (off by default). It uses the native event-open flag and expiry, travels to Big Top, reads `ClownPirates_Sync`, and teleports beside the available statue before using its native ClickDetector. A wild Clown Pirate (`speciesId 209`) in Big Top becomes a catch target without changing saved Target Species; existing normal/shiny ball priorities, shiny filters and Signature waiting rules remain. Intercepting trainer fights in Big Top can be handled without sweeping the full crew. Auto NPC's existing home/selection restore is preserved before an outbound trip. Status stays in Overview's activity field.

Native server `statueDone` ends attempts for that visit; a sent click alone never claims success. Missing, stale, inactive or locked statue data holds rather than enabling a detector or inventing unlock progress. Up to three unacknowledged clicks are allowed; toggle the feature off/on to retry after checking prerequisites. Only the exact standard `BATTLE?` confirmation near the statue after its own click is accepted automatically. Other prompts require manual confirmation. Enabled, unfinished Clown work blocks a pending hop, while Death Note/Comet priority remains ahead of it. This does not add Clown-only server hopping.

Live inspection reached Big Top and observed `active=true`, `statueDone=false`, `shiny=false`, an empty broken-panel list and a statue detector range of 24. It also exposed the entry bug: ShipEntrance is about 54 studs deep, so a 6-stud retry stays inside its bounds. Big Top travel now steps beyond the entire gate before entering; the actual transition was verified. **Whether the server permits the statue encounter without defeating any crew, and the complete automated catch, are not yet verified.** The controller waits if prerequisites remain locked; it does not claim to automate an unknown crew-unlock chain.

## Death Note-only server hopping

**v2.2.71** supports **Auto Death Note + Auto Hop Server** without enabling Giant, Dabura, Krampus or Raid hunts and without a saved raid profile. It observes the server for five seconds before searching, then uses the established queued-loader/server-hop pipeline. Active Death Note targets, battles, post-event grace, travel, loading/cutscenes, pause, Fly and co-op Member mode prevent this standalone hop. The late teleport validation also rechecks for a newly appearing event. Disabling Death Note changes the hunt signature so pending automatic searches cannot continue under the old selection. Existing mixed-boss scheduling, F6 cancellation, teleport retries and duplicate-execution protections remain in place. The note-only controller throttles new searches to once per minute; the existing hop retry system handles transient failures. Regression coverage includes the production scheduler and its late hop guard; a live cross-server Note-only run is not yet verified.

## Remaining Shadow trainers fixed

**v2.2.70** fixes the incorrect assumption that ShadowTrainer6–10 are all on the main Shibuya map: **1–5 are in Timber Town, 6–8 in Shibuya, 9 in Shibuya Mall, and 10 in Shibuya Station**. Mall #9 and Station #10 were located directly in the live game with enabled native ClickDetectors. The controller now reads all ten boolean results from the native `Trainer_GetDefeated` batch query, travels to the maps of the actual remaining IDs, scans the map's descendants, and returns to the giver only after the server reports 10/10. Missing/incomplete/stale progress waits rather than guessing completion. Remaining unloaded targets show their ID and map instead of a generic repeated countdown. Existing quest selection, teleport approaches, battle toggle and sacrifice protections are unchanged. Live diagnosis confirmed 8/10 with #9 and #10 still false; a complete automated two-trainer victory run has not yet been verified.

**v2.2.69** requires destination-map confirmation for every map-travel leg, including Tunnel → Timber Town. A missed initial touch now retries from outside the gate instead of advancing to a final destination wait without re-touching. Existing attempt/time limits remain. Shadow trainer streaming checks show the remaining seconds of their 15-second grace period.

**v2.2.68** teleports beside NPCs and interaction targets for **all Auto Side Quest tasks** instead of walking/pathfinding toward them. Placement requires nearby collidable ground with a suitable slope; missing ground waits rather than falling back to walking. Interaction happens on a later tick. Room-entry triggers teleport nearby first and keep the final short native movement to activate the entrance. Map transitions, wild farming objectives, other automation systems and Route 3 Surf are unchanged.

## Quest of Adaptation: Shadow trainers

**v2.2.67** adds support for **step 2** of Quest of Adaptation through the existing **Side Quest • NPC** selector and **Auto Side Quest** toggle. Enable **Auto Battle** separately. The controller reads server quest progress, targets only `NPCs/Trainers/ShadowTrainers/ShadowTrainer1..10` in Timber Town and Shibuya, skips native defeated/disabled trainers and rematches, checks both maps with a streaming grace period, and returns to the House9 quest giver. Interaction failures retry with backoff rather than claiming a win. Missing folders wait instead of counting as completed maps. Progress messages use the existing central status/Overview channel.

This release is the trainer step, not the full ritual automation: mastery farming, the wheel-door minigame, sacrifice, and Divine General catching are not implemented by this adapter. It does not repeat mastery when the server already reports step 2, and stops trainer actions at step 3 or later. No party member is sacrificed. Offline regression tests and wrapped compilation pass; live metadata/quest-state checks confirmed the account is at step 2, but a complete live ten-trainer run remains unverified.

## Icy-Hot Legend Mode override

**v2.2.66** also counts Icy-Hot (`speciesId 243`) as a **Legend Mode** match even without native tags. Singles use the existing catch path and hordes pause for manual catching. This script-local classification does not mutate game data or personal selections; other untagged species remain unchanged.

## Expanded Legend Mode

**v2.2.65** treats any of the game's `legendary`, `mythic`, or `limited` tags as a **Legend Mode** match. This includes Ice Queen, Festive Last Great Mage, and the limited Digger line without changing native game tags or personal selections. Wild singles use the existing catch path; protected hordes pause for manual catching. Missing tag data still waits, and untagged species still require Target Species or another matching mode. Signature handling and the v2.2.64 Target Species flee guard are unchanged.

## Target Species kept before wild-mode flee

**v2.2.64** makes an active Wild Farm encounter that matches **Target Species** count as a keep before Auto Farm's wild-mode filter can flee it. This fixes Hawk Eyes (`speciesId 158`, game tags `{}`, not `legendary`) being fled under Legend Mode even though Hawk Eyes was selected in `Target Species → Route 2`: the old wild-mode decision only checked Shiny/Legend/Signature/Item/Horde modes and ran before the Target Species catch path. Target-matched singles and hordes now stay in battle and use the normal catch path; late Target Species matches also block a pending Run click. Non-target encounters keep the existing wild-mode and Signature-unknown waiting rules.

## Horde target detection fix

**v2.2.63** fixes Auto Battle pausing on a horde whose enemies do not match Target Species when your own active Animon has a targeted species name. Horde target and shiny/rarity checks now read the game's real `HordeFx` member models instead of scanning every workspace model owned by the player. A horde that actually contains a selected species or shiny still pauses for manual catching; your own active Animon and fainted horde members no longer count. If `HordeFx` is unavailable, target detection fails safe without scanning workspace allies. Verified live on `v2.2.62`: a Pirate Hunter horde was paused because the player's own lead `King of Curses` was matched against `Target Species → Route 2`.

## Multi-slot Auto Heal

**v2.2.62** replaces the single Party Slot slider with **Auto Heal Slots**, a multi-select dropdown (Slots 1–5). Auto Heal triggers after battle when **any selected slot** is fainted or has no remaining PP on its attack moves. Unselected slots neither trigger nor block healing, and clearing every slot is refused so at least one remains selected.

- Old single-slot configs, imports and saved profiles migrate to a one-slot selection (legacy `healSlot` is retained as a mirror of the first selected slot).
- Party snapshots are re-checked for the selected slots during battle; changing the selection cancels stale in-flight checks and any unstarted pending heal while leaving an active heal visit untouched.
- Unknown party data fails closed and retries; duplicate on-screen species are not guessed as the active slot, so PP triggers wait for the next native party snapshot.
- Export/import validates the slot list (non-empty, unique integers 1–5).

All offline suites and wrapped compilation pass, including **80 multi-slot heal checks** and updated config-transfer coverage.

## Route 2 direct approach restored

**v2.2.61** corrects the scope of v2.2.60: **land trainers, including Dawn Route2Pair trainers, keep their original direct placement beside the NPC. They do not walk or use encounter-avoidance pathfinding.** Only swimming trainers inside `Section(Route3)` use native Surf plus seaweed detours. Trainer Surf speed control (16–60, default 40), native shore entry, Wild farming, trainer selections and event-return logic are unchanged. The obsolete land avoidance planner is removed.

Read-only diagnosis of the user's v2.2.60 session confirmed the selected `Route2Pair1 / Islander13` was about 789 studs away with a positive native input range, while the unnecessary land avoidance guide chose an elevated intermediate surface and native navigation returned `NoPath`. The correction restores the requested direct approach rather than trying to improve walking the user never requested. Regression tests execute the actual production trainer step for distant Route 2, swimming Route 3 and non-swimming Route 3 trainers. No personal settings were changed and no controller was live-reloaded during diagnosis.

## Trainer encounter avoidance and Surf speed

The following describes **v2.2.60's historical implementation**; its land walking behavior is superseded by v2.2.61 above.

**v2.2.60** routes Auto NPC travel around loaded native `WildEncounters` grass/moss/seaweed models and parts. Rotated bounds receive a conservative 5-stud horizontal margin. Land approach now walks through native navigation instead of placing the character beside the trainer; every native path segment is checked against encounter bounds. Failed navigation has no direct-through-grass fallback. Surf keeps native shore entry and the existing Route 3 corridor, adding bounded detours around encounter patches without repositioning an active surfer. Loaded bounds refresh after map changes and periodically during travel. Missing routes, destinations inside padded patches or starting inside a patch stop movement rather than force a crossing; move into clear ground/water if necessary. This uses loaded geometry, not an encounter-disabling switch or a guarantee against every server encounter.

In **Trainers → Trainer Surf Speed (studs/s)**, choose **16–60**, default **40** (previous trainer drive cap: 28). The drive brakes near its next waypoint or trainer. Actual movement remains subject to the game's constraints. Intentional Wild grass/seaweed farming keeps its existing routing and Surf speed. Pausing, battles, travel, healing, stale steering and unloading clear the script's last Surf drive instead of leaving its old velocity active. Existing profiles, private webhooks and farming priorities are unchanged.

All offline suites and wrapped compilation pass, including **81 trainer-travel checks** for rotated/overlapping regions, detours, blocked routes, native path failures, live-leg revalidation, speed bounds/braking, Wild isolation and movement cleanup. A read-only production-planner check on loaded Dawn Island found **95 encounter patches** and produced collision-clear sample land and sea detours. No updated controller was installed for that check: complete trainer navigation, increased Surf speed in motion, battle selection and event-return cycles still need end-to-end live verification.

## Double spread moves and trainer-trip recovery

**v2.2.59** gives Auto Battle's **Double** fights a preference for native foe-only spread attacks (`target=allAdjacentFoes`, such as Malevolent Shrine) when both visible, non-fainted foes have positive per-foe effectiveness scores and the move has PP. Among eligible spread moves, existing damage/fallback estimates decide. If only one foe remains, one is immune, metadata is missing or spread PP is exhausted, normal selection remains available. Multi-hit attacks on a single target and ally-hitting moves receive no spread priority. This does not override saved raid macros, catching/weakening or single-fight choices.

The Trainers catalog now discovers native **DoubleBattles** groups as well as nested **Trainers** groups. Read-only execution of the updated production catalog on Dawn Island found **21 trainers: 13 regular and 8 double trainers**, including `MapBuilds.Npcs.DoubleBattles.Route2Pair1`–`Route2Pair4`. Existing selection labels remain stable. Temporarily disabled native ClickDetectors no longer remove trainer choices from the dropdown, but movement/interaction still requires positive native activation distance; templates without inputs and hidden battle/unspawned copies stay excluded.

While Auto NPC is running, the trainer selector stays pinned to its farm map: a temporary event trip does not refresh it into the destination's list or clear selections. Script-managed travel saves the original NPC map/position and retains route progress. Once higher-priority event/gift/boss/shop work and rewards finish, Auto NPC returns and continues without toggling itself off for a temporary map mismatch. Nested trips cannot overwrite the original origin. Turning Auto NPC off or changing its farming session cancels return; unmanaged manual map changes keep their prior stop behavior. To intentionally select another farming location, turn Auto NPC off first. Saved profiles, private webhooks and automation priorities are unchanged.

All offline suites and wrapped compilation pass, including Double-only spread preference, PP/immunity/fainted-target fallbacks, Dawn catalog coverage, pinned selections, event return, interruption/cancellation and retry cases. The live catalog count is verified; updated battle selection and a complete event-to-NPC return have not yet been tested end-to-end on a running updated controller.

## Fast NPC Dialogue

**v2.2.58** adds **Trainers → Fast NPC Dialogue** (on by default, only active with Auto NPC). It uses the game's native `Dialogue_ForceClose` BindableEvent to reveal typewriter text and wake the normal continue waiter. Only the current selected trainer in the active Auto NPC map/group qualifies, with native `Talking=true`, `DialogueOpen=true`, a visible bubble, a nearby character and no conflicting confirmation. Rematch Yes keeps its existing selected-trainer and exact `REMATCH?` checks; no arbitrary Yes/No choices are accepted. It does not accelerate manual, quest, nurse, shop, story, raid or active-battle dialogue, and does not change global text preferences, force native flags, delete dialogue UI or send battle-start remotes.

A non-yielding heartbeat pulse services the native event at most once per 0.15 seconds (polling every 0.1 seconds), without waiting for the ordinary farming update. Repeated pulses cover the native typewriter/continue subscription race. A continuous session stops accelerating after 12 seconds or 60 pulses; missing/failed native events fall back to normal dialogue input. Stopping Auto NPC or losing speaker ownership clears the session. Existing teams, saved profiles, priorities and other dialogue handlers remain unchanged. Native source flow and offline ownership/exclusion/race/cooldown tests are verified; an end-to-end live timing improvement has not yet been measured.

## Presents ahead of bosses

**v2.2.57** changes the enabled-work priority to **Death Note → Christmas Presents → Comet Shower → Dabura → Krampus → Raid → Giant → Pawn Shop → Wild/NPC**, per request. Enable **Events → Collect Presents Per Server** as before; the script does not change existing selections. The gift pass now runs before co-op boss waiting and boss/shop scanning, rather than at the bottom of the boss cycle. During collection, only Death Note (including its reward/settling window) preempts it; Comet/Meteor and raid availability do not. Already active battles, raid lobbies, travel and healing are not forcibly cancelled. A completed gift pass yields to lower priorities and does not take a farming-return detour ahead of enabled bosses. Existing one-pass-per-server deduplication, timeouts, native confirmation, full-bag handling and autoexec guards remain unchanged. Offline regression tests cover the new ordering and preemption; a full live gift-to-boss cycle is not yet verified.

## Overview startup fix

**v2.2.56** fixes the `route → control → Paragraph` startup failure (`ipairs: table expected, got nil`) introduced with Overview. The custom UI adapter had no Overview layout schema or sidebar entry; both are now registered, and routing provides a default section for future tabs instead of crashing on a missing schema. All 15 content tabs are checked against navigation and actual routing in a dedicated regression suite. A live UI-only smoke test successfully constructed all 15 tabs and the three Overview cards, selected Overview and destroyed only the test window; the existing farming controller was unchanged. This is a UI startup check, not an end-to-end gift/hop test. No settings, teams, profiles or webhooks are changed by this fix.

## Presents on every boss-hop server

**v2.2.55** adds **Events → Collect Presents Per Server** (off until enabled). Order is **priority Events → enabled bosses → Pawn Shop → Christmas Presents → Wild/NPC**, with the gift pass completing **before the next automatic server hop**. Unlike nearby Auto Collect Events, this visits Christmas Island through the native map route. The boss/shop availability guard is reused during travel and before gift interactions; an interruption returns control to higher priorities and preserves the remaining pass. Pending Pawn Shop purchases hold gifts/hop as before. Changing the gift toggle invalidates stale automatic-hop signatures.

Each server JobId gets one bounded pass: only enabled native gift spots are attempted, at most once per spot, with no waiting for Santa or replenishment. Empty/full bags, unreachable routes, unstreamed spots and missing acknowledgements cannot create an endless visit (120-second pass bound, 8-second spot-loading bound, 2.5-second acknowledgement bound). Attempts and native-state confirmations are reported separately. A new server resets visit state; re-entering the scheduler in the same server does not repeat a completed pass. Native per-account gift cooldowns still apply, so hopping does not guarantee new gifts. When not hopping, an enabled Wild/NPC farm's original map/position is saved and restored without changing its settings. Gift progress is shown centrally in Overview.

This adds **no Snowflake farm**, gift purchases or automatic opening. All offline suites and wrapped compilation pass, including per-server deduplication, interruption/resume, pending-shop priority, boss-cycle hop ordering and bounded missing-state handling. A live end-to-end gift travel/collection/hop cycle has not yet been verified on the updated controller.

Automatic post-hop execution is retained. It waits for the game, LocalPlayer/PlayerGui, AnimonData, BattleGuiModules and RaidRemotes (up to 120 seconds). Both the queued loader and main script skip execution while any Aqua controller is active or a fresh startup lock exists; a second manual/autoexec launch cannot stack or replace it. To deliberately update an already running controller, press **End** to unload first, then run the loader. Internal config import also unloads explicitly before its controlled reload. Existing external autoexec files are not edited.

## Overview and Christmas pickups

**v2.2.54** puts **Overview** first. Two cards group current activity/location, co-op role/partner, the latest hunt/shop notes, healing phase/retry countdown, boss timers and world events. Separate Hunt status, Co-op status, Pawn Shop status, Ancient Giant timer and Meteor Crash cards no longer scatter across settings tabs; their existing writers feed central channels instead. **Now** shows the current activity/blocker (or pause); older subsystem notes show their age. Running healing/shop operations take precedence over stale hunt notes. Refresh is isolated from the farming scheduler and performs no remote requests. Existing settings, priorities, saved profiles, macros and private webhook configuration are unchanged.

**Auto Collect Events** / **Event ESP** now recognize the exact native `Map(Christmas)/Present Spawn/Present` models. Only account-enabled native ClickDetectors are eligible; masked-out spots, starter props, shops and similarly named objects elsewhere are excluded. Existing battle/dialogue/travel guards and local-map collection behavior remain. Native `ChristmasPresent_State` receipts confirm collection or a full inventory; a full bag backs off for a minute instead of repeatedly clicking. No auto-purchase, opening, Snowflake spending or automatic new travel is added. Overview distinguishes collectible presents from total loaded spots and reports unstreamed spots as unknown, not zero.

The native Christmas configs also define **Santa Flyover**, which refreshes present availability, and **Snowfall** in Route 1. **Snowflakes** are seasonal Wild reward currency, not a ground pickup: the native reward table lists 10–20 on Christmas Island and 10 in Route 1 during Snowfall; actual reward eligibility is server-controlled. Existing Wild catch/fight/run filters remain unchanged, so enabling Auto Collect Events does not silently enable a Snowflake battle farm. Overview shows observed world IDs/assets, not a claim that rewards have been received.

Read-only live inspection found **3 enabled presents among 11 loaded spots** on aquachillguy1's Christmas Island. The updated overview and actual auto-collection have not yet been verified in a live reloaded controller; offline regression tests cover centralized state, stale/disabled notes, gift scope, native visibility, acknowledgements, full-bag backoff and unloaded maps.

## Signature catches and ball priorities

**v2.2.53** adds **Signature Mode** under **Wild Farm Modes**. It checks each enemy's actual rolled ability using the native Shiny Hunter classification, not merely the species' signature definition. Matching single enemies are **caught, never attacked**, even when **Weaken Before Catch** is enabled. Unknown ability metadata waits instead of authorizing Run. Modes combine with OR; a Signature found in a horde pauses for manual catching. Existing shiny-species protection still applies, including unselected shinies. Raid/trainer/event logic and saved teams/macros are unchanged.

**Catch Ball** and **Shiny Catch Ball** now each select multiple allowed types with independent priority orders. The order paragraph shows the exact sequence. Use **move to first** to promote a selected type; repeating this arranges any order. Existing single-ball settings migrate to a one-entry list without adding rare balls. The first stocked type is used until empty, then the next selected type; an unselected ball is never substituted. Stock comes from the game's native complete inventory request and is invalidated after every throw. Missing/malformed inventory or all selected types exhausted pauses catching. Existing shiny one-attempt protection is unchanged; fallback does not grant extra shiny throws.

Live read-only evidence: aquachillguy1's Wild Longnose exposed `ability=IronWall` (common), distinct from its species signature `SniperKing`; native inventory returned cell IDs and quantities. Positive Signature encounters and actual last-ball fallback have not yet been observed in a live updated controller. Offline tests cover classification, unknown metadata, horde protection, no-attack Signature catching, ordered fallback, inventory failures, legacy migration and priority UI edits.

## Healing from Krampus / cave lighting areas

**v2.2.52** extends actual-room detection to raid and farm healing. `InIndoorArea=true` alone no longer causes an endless `Exit the current room before healing` retry when standing in Christmas Cave after Krampus. Healing can enter the native AniCenter, confirm every party member's HP/PP, leave the real room and restore the saved cave position even if the area's indoor-lighting flag stays true. Real `CurrentRoom` / `RestoreRoom` values still block healing from unrelated rooms; the direct shared-nurse fallback cannot bypass that guard. Already-full teams in non-room cave regions do not make an unnecessary nurse trip. Native room/indoor flags are never forced off.

This is distinct from team validation: logs showing `lineup submitted` and `battle active` prove those earlier attempts entered the lobby. The partner's reported v2.2.51 loop was failing at the subsequent healing step, not at saved-team lookup. Saved teams and macros are unchanged. Simulated healing/room regression tests pass; the fix has not been verified on the partner's machine.

## Post-Krampus Pawn Shop travel

**v2.2.51** fixes Visit Pawn Shop getting stuck after Krampus with `Exit the current room first`. Native `InIndoorArea` also describes lighting regions such as **Christmas Cave**, even when `CurrentRoom` and `RestoreRoom` are empty. These regions are not Rooms with a door exit. Pawn Shop travel now resolves actual room names, exits real rooms through their native doors, and otherwise proceeds through the Christmas portal to Shibuya. Cave/indoor-lighting farm positions can also be saved and restored. It never forces indoor/battle flags off, and combat/cutscene guards remain in place.

Hunt status now displays its actual latest blocker. A cleared co-op wait updates stale co-op text without overwriting a newer shop/travel status. Purchase selections, quantities, receipts, retry rules and partner readiness checks are unchanged.

## Auto Krampus and hop stop key

**v2.2.50** adds a dedicated **Boss Hunt → Auto Hunt Krampus** section. Choose **Krampus Loader 1/2/3**, arrange your party, and use **Save Krampus Party** before enabling it. Each slot has its own move sequence, stored under `Krampus/1`–`Krampus/3`; existing boss teams and macros are not replaced or borrowed. Krampus starts disabled.

The script reads the standing raid definition from native `RaidConfig.EventRaids.Krampus`, uses replicated `Krampus_StartedAt` / `Krampus_RespawnAt` to distinguish available/cooldown/loading, travels through the normal Christmas Island portal, and interacts with the native raid pad/holder. It reuses verified team switching, healing, lineup checks, co-op readiness, combat macros, post-fight capture and confirmed-rewards reporting. It does **not** use the normal Remote Raid Pass. A missing click target or unreplicated state holds hopping rather than assuming the boss is absent. A new spawn invalidates stale hunt/hop intent.

**Auto Catch After Fight - Krampus** controls normal boss captures. Shiny captures still obey **Catch Selected Shinies Only**: include **Krampus** via **Shiny Select Area → Other / Special** (or All Areas) if that filter is enabled. Shiny horde/manual-catching rules and appearance/rewards webhook separation are unchanged. Save each co-op account's own Krampus team and enable the same hunt on both accounts. End-to-end live Krampus combat has not yet been verified.

**F6** immediately disables Auto Hop, updates its switch, saves the setting and cancels queued retries/in-progress server queries without disabling hunts or farming. It works even with chat/text input focused and never toggles hopping back on. Roblox may still complete a teleport it already accepted. F9 is left for Roblox's developer console.

## Faster hop retries

**v2.2.49** reduces ordinary retry backoff from 10/20/40/60 seconds to **1/2/4/8 seconds**, capped at eight. Explicit rejected/full targets advance after **0.15 seconds** instead of one second. The initial teleport observation loop returns after 0.5 seconds instead of three; the pending request and late-failure listener remain active, so this does not fire duplicate teleports. Server-list requests poll every 0.1 seconds with a ten-second timeout instead of fifteen seconds.

HTTP 429 and teleport Flooded/throttling errors use a separate 30–120 second backoff; numeric server `Retry-After` headers can extend that wait. HTTP 429 does not trigger another transport request, and Cancel/pressing Hop does not bypass an active rate limit. The existing 60-second confirmation window for an accepted Roblox teleport is unchanged. Boss/event/shop priorities, co-op partner checks, two-slot Host selection and Member follow behavior are unchanged. These changes reduce script-side waiting, not Roblox loading or network transit time.

## Faster flee presentation

**v2.2.47** also applies **Fast Battle** to automatic Wild/Horde escape outros, only after the server sends `Battle_End("run")`. It replaces the long owned-unit recall visual with local hiding and the native completion callback, and caps the native exit close/open fades at 0.05 seconds each. It does not send extra battle acknowledgements, force `InBattle` off, skip failed-escape turns, or change capture decisions. Server release and camera restoration still run normally. Pausing or disabling Fast Battle delegates subsequent calls to native behavior; unload/new battle restores local visual state. Trainer, raid, story, follower recalls and unknown battle kinds are excluded.

On one live client, server-confirmed escape to `BattleOutroDone` measured about 4.8 seconds before and 1.4 seconds afterward in two samples each. This measures the native outro marker, not guaranteed total time until the next encounter.

## Shiny catch selection and encounter webhook

In **Auto Catch**, enable **Catch Selected Shinies Only**, then select **Shiny Species To Catch**. This global filter applies to automatic shiny catches, including raid drops and catches requested by Wild modes or Target Species. Selections are exact species (choose evolutions separately). An empty enabled filter catches none; the default disabled filter preserves the previous catch-all behavior. Unselected shinies pause for manual action instead of being attacked or discarded by active Wild modes. Existing capture toggles and horde manual-catch limitations still apply.

**v2.2.48** adds **Shiny Select Area** above the species list. Each wild area shows its native encounter/evolution families plus **Cursed King** roaming (and its evolution); the story unlock is still required. Switching areas only changes the visible list/checkmarks. Editing or clearing one area's visible choices preserves hidden selections from other areas. **Other / Special** contains units absent from ordinary wild regions; **All Areas** provides the optional complete list. Existing shiny selections remain global and are not cleared by this update. The last viewed area is saved independently of farm/catch-area settings.

**Battle → Discord Webhook • Shiny Encounter** now reports a confirmed shiny appearance, not a successful catch. It includes shiny horde members and unselected shinies, once per enemy, independent of the catch filter. Normal hordes do not produce this webhook. Enter the URL for the current session; the separate boss-rewards webhook is unchanged. No webhook URL is published or included in clipboard exports.

## New-update farming compatibility

**v2.2.46** labels Christmas snow patches using native `EncounterTables.Places`, so **Encounter Area → Christmas Island** matches **Catch Area → Christmas Island**. After arriving, use **Refresh Areas** if the island is not listed. Target Species reads the current wild pool and evolution families, including rare entries; fishing, fossil, quest/reset-only and raid-only units are not added as ordinary snow encounters. Game display names may differ from patch-note names.

**Travel → Destination** adds **Christmas Island** and **Submarine Lab**, with gate paths read from native `PlaceConfig`. Christmas exits honor `CameFromMap` and the native default instead of pretending the return portal can choose any city. Submarine Lab travel requires entering Surf manually first; this update does not automate the submarine activity. Baratie remains an in-map Route 3 location, not an invented separate map. Auto NPC discovers nested `Trainers` folders on the current map, excludes battle-scene/unspawned copies, and keeps existing NPC labels and selections.

Saved teams, macros, legacy farm-area labels and private webhook handling are unchanged. Fast Battle is unchanged. Krampus, presents, fishing, submarine minigames and starter/Black Leg reset automation are not included in this compatibility update.

## Fast Wild encounters and shiny notifications

**v2.2.45** extends **Fast Battle** to shorten the actual automatic Wild entry/reveal cutscene, rather than only the waiting camera. It preserves the native reveal/completion callbacks and server handoff; shiny/item checks still precede Run/catch decisions. Manual, trainer, raid, horde and special-story intros remain unchanged. Turning Fast Battle off delegates to the original presentation, and unloading restores the native functions. On one live client, encounter start to visible battle buttons measured about 9.8 seconds before and 5.4–5.6 seconds with the new adapter; these are sample timings, not guaranteed rates.

The original v2.2.45 capture-only shiny notification was replaced by the encounter notification in v2.2.47, as described above. **Catch Once** still removes ordinary Target Species selections only after capture confirmation.

## Automation priority

**v2.2.42** fixes Item Mode reading only `heldItem` while visible wild loot is stored in `carriedItem`/`carriedCount`. Either equipment or carried loot now keeps the encounter. Rejected encounters are rechecked, including immediately before escape input, so late item metadata can cancel a Run decision; accepted encounters remain protected if their item is consumed. Enable Auto Battle to fight item carriers; Item Mode itself does not auto-catch them.

**v2.2.41** includes **Cursed King** in Auto Catch → Target Species for every encounter region, alongside its evolution under the existing family-selection rules. It is a story-unlocked roaming encounter, not a normal area-table entry; selecting it does not unlock its quest requirement. Targets remain selected per region, and existing choices are preserved.

Highest first: **Death Note → Christmas Presents → Comet Shower → Dabura → Krampus → Raid → Giant → Pawn Shop → Auto Wild Farm / Auto NPC**. Krampus is a dedicated seasonal raid at the raid tier; existing bosses retain their relative priority. Wild and NPC are equal-priority alternatives: enabling either disables the other and updates its switch. With Auto Hop off, completed enabled gift work plus boss/shop scanning releases movement to the enabled farming mode between scans. Death Note can interrupt a gift visit; new bosses are checked after that visit finishes. Unknown/loading raid state does not count as an absent boss. Auto Hop still follows completed enabled work.

## Pawn Shop auto-buy

In the dedicated **Pawn Shop** tab, choose **Pawn Item Rarities**, select **Pawn Items To Buy**, set **Pawn Quantity Per Item / Reset** and an optional **Pawn Keep Berry** reserve, then enable **Auto Buy Pawn Shop**. **Teleport to Pawn Shop** is also in this tab, not Travel. Nothing is selected by default. Both the selected item and its rarity must match; hiding a rarity preserves its selections but prevents those purchases.

In **v2.2.43**, **Pawn Items To Buy** includes **Select All** and **Deselect All** at the top of its list. Both apply only to the currently selected rarities: selecting Rare + Legendary, then Select All, selects every Rare and Legendary item. Hidden selections from other rarities remain unchanged. Actions update the checkmarks and save item IDs without resetting purchase receipts or processed stock.

**v2.2.44** saves the active Wild Farm map, position and area before an automatic Visit-mode shop trip. After buying (or a rejected purchase), it exits, travels back through normal map routes if necessary, confirms the original map, and restores the saved position before resuming Wild Farm. Failed returns retain the original snapshot and retry after five seconds independently of processed stock. Event/boss priorities can defer return; disabling Wild, choosing another area, respawning, or changing servers cancels stale return intent. Remote mode does not move the character. This return flow has simulated regression coverage; live cross-map return has not yet been verified.

**Pawn Shop Buy Mode** has two choices:
- **Remote** sends the native stock/purchase requests from the current location. The server may refuse remote access; the refusal is shown and backed off, not silently retried as a success.
- **Visit Pawn Shop** travels to Shibuya through the existing map routes, then teleports onto the real Pawn Shop entrance pad so the native door transition enters `Room(PawnShop)`, teleports next to the shopkeeper, and opens the shop before buying. It does not walk to the gate or the NPC. It closes the shop and teleports to the room exit afterward. Auto Hop is held while a selected purchase is still pending for the current stock rotation, and resumes only after the stock is processed or otherwise handled.

Enabled events and selected raid/Giant/Dabura hunts come first. Only when the hunt scheduler confirms no enabled boss is available does it run the shop phase, then Auto Hop. New priority targets interrupt shopping before the next buy. A Member also stops shopping when its Host leaves. With no active boss hunt, buying runs during idle time after event checks.

Only **Rare/Quick** purchase stock is processed; **Deals** is a sell-to-shop section and is never auto-sold. Completed stock periods and confirmed purchase quantities are saved per account, so hopping or reloading does not buy the same rotation again. Hourly Quick and daily Rare resets become eligible independently. Sold-out, unselected or unaffordable stock is considered processed for that rotation. Purchase receipts are saved before dispatch; an unknown/timeout reply blocks that transaction until reset rather than risking another charge. The feature defaults off and has simulated transaction, priority and visit-order tests; real remote-buy acceptance and purchases have not been live-verified.

## Clipboard config transfer (same account)

In **Settings**, click **Export Config** to copy JSON to the clipboard. On another installation using the **same Roblox account**, paste that JSON into **Import Config JSON**, then click **Import Config**. Pasting alone does not change anything. Saved teams, per-boss move sequences, raid boss targets and other settings are included. The account ID is checked because saved Animon IDs are account-bound.

Discord webhooks are excluded from the clipboard export; importing preserves the destination's existing webhook. Imports validate settings and macros, back up the previous config to `AquaAnimon_before_import_<UserId>_<GUID>.json`, verify the file write, and roll back failed writes. After a successful save, the script reloads paused; press **F8** to resume. If reloading fails, run the loader again; the imported config remains saved. Import outside travel, healing and raid combat. Maximum pasted JSON size is 512 KB.

## Raid combat sequences

Saved move sequences run once per Animon per raid, not in a loop. For example, **1:11111** uses party slot 1's first move five times, then switches to the next living saved teammate. If the next configured move runs out of PP, it switches early instead of using another move or restarting the sequence. Steps advance only after a submitted move's PP actually decreases, not when a click is attempted. Switching follows party slot order and skips fainted or completed units. When all configured units are exhausted, macro automation stops for that raid rather than cycling back to slot 1. **auto** retains automatic move choice until that unit runs out of usable attacks. Each new raid starts fresh. Team changing and healing are unchanged by this combat setting.

**v2.2.38** retries the same macro step after three seconds without a PP decrement, so a click the game did not accept cannot stall the sequence forever. Retries do not consume configured actions; delayed callbacks cannot overwrite a later step. Waiting for acknowledgement is displayed separately from an out-of-PP result.

Each player configures their own saved teams and optional Discord webhook. Personal configuration files and webhook URLs are not included in this repository.

## Discord boss drops

In **Boss Hunt**, paste a channel webhook into **Discord Webhook • Rewards Only**. **Test Event Webhook** checks delivery without pinging anyone. Keep that URL private. **Ping Drop Targets** applies to caught Animon, not every item receipt.

Raid item loot is collected from authoritative `Battle_TurnResult` actions and the final actions in the **second argument of `Battle_End`**, such as `<your username> received Soul Essence!`, with the exact local username required. The same receipt is also recognized in reward UI, deduplicated, and included in the existing end-of-raid reward webhook. This avoids missing post-battle item drops or mistaking another player's loot, faint messages, EXP, or “dropped an item?” for a confirmed receipt. No test item drop is fabricated or sent. A successful connection test (`HTTP 204`) verifies delivery to the configured channel, not the capture of a new random loot drop.

## Healing visits

**v2.2.39** drains leftover nurse dialogue while waiting for indoor movement, before walking, and after a refusal. Native close events missed during typewriter playback are retried at one-second intervals within a bounded wait; a refusal cannot count as healing. This fixes the repeated `waiting for indoor movement` loop without forcing character movement flags or changing saved teams.

On maps with a loaded AniCenter, healing jumps to its entrance and walks to the nurse at normal speed after indoor entry. Caves such as Dabura's Secret Lair do not load an outdoor AniCenter: there the original direct shared-nurse visit is restored, with immediate nurse interaction and full HP/PP verification before a direct jump back to the saved cave position. It does not attempt a cached entrance in an unloaded map, chain map gates, or repeatedly request an arbitrary map change.

The entire party's HP and every move's PP must match their maximum values, the dialogue must close, and movement must be unlocked before returning. Ordinary indoor visits walk to the exit first; direct cave visits return straight to the saved raid position. A single recovery owner prevents farming/hunting and speed boosts from interrupting the visit. Raid Heal is independent of the farm/NPC Auto Heal toggle: a failed raid visit retains its own retry and return snapshot, rather than asking for that unrelated toggle.

Nurse interaction requires a distance of at most 4.5 studs, not merely ClickDetector range: a live request at roughly 6 studs was refused with `far`, while a closer request succeeded. Indoor visits walk toward a point two studs in front of the nurse and allow replication to settle before interacting. The nurse's explicit failure message is closed through the game's own dialogue-close event before retrying; it never counts as a successful heal. **Hunt status** now displays the recovery phase while healing instead of remaining on **checking team**. PC/team switching behavior is unchanged.

**v2.2.28** fixes the v2.2.27 recovery-status callback calling `describe` before its local declaration (the repeated `loadstring:5839: attempt to call a nil value` error). Regression tests execute the actual status setup and callback, including a destroyed status widget. Party verification now waits up to eight seconds for PC/party replication to agree instead of treating a short replication delay as changed moves. A genuine move mismatch identifies its party slot, move slot and saved/current move IDs without overwriting saved teams or macros. This does not change PC access requirements.

## Raid detection and automatic hopping

Both **Travel → Hop Server** and automatic Boss Hunt hopping retry temporary server-list, empty-list and join failures with delays of **10 / 20 / 40 / 60 seconds**, capped at 60. Server-list requests have a 15-second timeout. Fresh servers are preferred; if all eligible servers were visited recently, the oldest visited open servers are considered instead of permanently exhausting a small server pool. Host still requires two free slots; Member never hops independently.

**v2.2.37** fetches server lists with the executor's `request`/`http_request` first, falling back to `game:HttpGet`. This fixes a live case where HttpGet returned an error envelope while request returned HTTP 200 with valid servers. Failed requests now retain their HTTP status in the retry message.

A teleport call being accepted does not mean the client changed server. The script retains the failure listener and waits up to 60 seconds before declaring an unconfirmed transfer and retrying. `IsTeleporting` waits for the existing request instead of sending more teleports. Automatic retries go through boss detection again; manual Travel retries continue until cancelled. **Travel → Cancel Hop Retry** stops scheduled retries (it cannot undo a teleport already being processed by Roblox). These paths are covered by simulated retry/timeout tests; real Roblox availability still determines whether a join succeeds.

In **Boss Hunt → Raid Boss Targets**, select the normal raid bosses to hunt. Unselected bosses are skipped before changing teams, healing or opening Remote Raid Pass; the scheduler checks other enabled bosses before Auto Hop. With Auto Hop off it waits instead. An empty selection skips all normal raids, not Dabura or Giant. Targets are saved per account, and existing configurations initially select all six bosses. Host and Member should select the same targets. **Raid Loader** still selects which boss's saved party/macro to edit; it is separate from this filter. An already-running fight is not interrupted when targets change.

The hunt reads the game's current `Raid_State` to resolve `speciesId` through `AnimonData.Anidex`. It does not open Remote Raid Pass just to identify the server's boss. The pass is still used when actually entering a saved boss's raid.

An explicit inactive normal raid lets the scheduler check the other enabled bosses and then use **Auto Hop Server**. Missing/loading state or an unknown boss ID instead retries without hopping. An active Meteor Crash retains Dabura priority; Member still follows Host rather than hopping independently.

Personal raid outcomes (`result = "win"`, `"lost"` or `"timeout"`) also make the raid unavailable to this account even when its world totem still says `active=true`. Completed raids are skipped before healing or opening Remote Raid Pass. The teleport loader waits for replicated game data and prefers its matching local build. An already active controller of any version, or a fresh startup in progress, blocks another queued/manual launch; updates require an explicit unload first.

Raid combat uses `RaidFx.active()` and excludes spectators because `InBattle` can be absent and lobby ticks can stop with `fighting=false` before the actual battle opens. This applies to normal raids, Dabura and Giant. If RaidFx cannot be read, the local member's current `Raid_LobbyTick` fighting state is a fallback. A mounted battle screen alone does not count as combat. Reading server raid availability from the original RaidClient handlers requires the executor's connection/upvalue inspection APIs.

## Co-op raids with native Link and friend fallback

Run the same loader on every account. No external relay is required.

1. Become Roblox friends and allow friends to join your experience to keep the fallback available; native Link follows the game's own availability rules.
2. In **Boss Hunt**, choose **Co-op Raid Role → Host** on one account and **Member** on all others.
3. Enter all other teammates' Roblox usernames on every account. Member puts Host first, followed by all other Members. Omit your own username and click **Apply Raid Partners**.
4. Enable the same boss hunts and save each account's own party. For Remote Raid Pass, choose the matching Raid Loader profile.
5. Enable **Auto Hop Server** on Host. Member follows Host instead of choosing random servers.

Host waits for all configured Members to be in its server before hunting. In the raid lobby, every account waits for all named teammates and their lineups; Members then Ready, followed by Host after every Member is Ready. Account credentials are not shared.

Member tries native Link first and uses friend-location teleport if native lookup/join fails or times out. The fallback friend-location API has an approximately 30-second cache. A full server or unavailable join can still delay following. Host selects servers with enough free slots for the configured group, but Roblox does not reserve them.

Lobby membership snapshots remain valid between state-change events; silence is not treated as a failed five-second heartbeat. A matched pair can finish the normal ten-second Ready countdown without an automatic leave. A missing partner still triggers a retry in the final three seconds. A battle-start event never triggers a lobby leave. Host waits for the partner's raid/catch phase to finish before auto-hopping. **Off** keeps solo behavior.

Party HP/PP is verified again immediately before raid entry. Healing cannot start or schedule a retry while already in a raid lobby, and a completed healing retry restores its saved outside position even if the party was already healed. Concurrent AutoExec/teleport startup attempts are deduplicated while initialization is in progress.

## Tests

The tests use simulated game state and do not teleport or start raids. With the standalone Luau CLI installed:

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tests\run.ps1 -Luau "C:\path\to\luau.exe"
```
