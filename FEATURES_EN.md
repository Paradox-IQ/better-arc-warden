# Better Arc Warden (`Arc Pro`) - Full Feature Guide

[Русский](FEATURES.md) | English | [README](README.md) | [Changelog](CHANGELOG.md)

---

> **v1.1.1 Status:** this script is in active development and may contain bugs. If you hit weird behavior, please share a clip along with `debug.log` (captured after closing Dota 2) or the detailed debug log from the menu.

## Quick Start

1. Download [Better Arc Warden v1.1.1](https://github.com/Paradox-IQ/better-arc-warden/releases/latest/download/arc_pro.lua) and place it into Umbrella's `scripts` folder.
2. **Disable Umbrella's built-in Arc Warden script** so order issuers do not conflict.
3. Open menu: `Heroes -> Arc Pro`.
4. Bind your Main+Clone combo key, optional standalone Clone combo key, and any utility binds (Auto-Farm, Double Field, Escape Push, Save Me).
5. For full manual control of R, choose **Combo → Summon rules → Manual**. The script can still control an existing clone.

---

## 1. Dual-Body Combat (Main + Clone)

- **Two bodies & sticky focus:** synchronized Main and Clone combo, dedicated **Capture** target-lock mode, 5 target selection modes (Cursor Lock, Cursor Switch, Nearest, Lowest HP, Situational), and optional summon targeting.
- **Summon rules** defaults to Custom. No blocks prevents Bodyguard from spending R. Manual blocks all script summon paths. Open the gear to grant separate permissions to the Double Field and Save keys. Show reason for R displays the order when HUD notifications are on.
- **Hero combo → gear → R in main combo.** This switch mirrors the R icon under Abilities. Turn either off to prevent summons in Hold and Capture. Other hotkeys and Bodyguard have separate permissions.
- **Clone combo → gear → Summon on this key.** By default Toggle permits summoning in the first 0.6 s after activation. Summon again allows new summons without a fresh press, even without a target. Hold can summon while the key stays down.
- **After main combo** sets how long the clone keeps attacking after releasing the main Hold key. Capture hides this slider. Follow cursor without target works in both Hold and Toggle for the independent clone combo.
- **Speed profiles:** `Standard`, `Legit` (softer timings and humanizer-safe mode), and `Rage` (fast orders), plus manual Clone pause timer when you issue direct orders.
- **Smart Spark Wraith:** trajectory-based interception math, **corridor stagger** (second Spark lands behind the first rather than overshooting on stops), edge-of-cast-range firing, creep avoidance, anti-strafe, **Smart Late-Game Spark Skip** (auto-overrides vs Ethereal/Ghost, Astral, Eul, traps, and lethal hits), and slow-extend casting on fleeing targets.
- **Arsenal and Tactics → Combat items.** Open the compact list of 23 icons. Drag them to set one priority order for the hero and clone. Enable **Advanced menu** (**Main Settings → Combo → Enable → gear → Advanced menu**) to expand the grid on the main page. Linken Breaker uses its own list of 13 options including Flux.
- **Item conditions.** Choose All, Survival, Movement, Damage and control, or Reflections. The filter only changes which controls you see. It preserves their values and cast priority. BKB and Blink now have their own gears, followed by Pike, Manta, Satanic, Harpoon, and Lotus at the end.
  - BKB defaults to two enemies within 760 units or HP at or below 40% with at least one nearby enemy. Set either threshold to zero to disable that trigger. The radius ranges from 350 to 1400.
  - Clone Blink settings or a disabled Blink do not extend the hero's engage range.
  - Satanic defaults to 45% HP and needs a viable target within attack range plus 80. Harpoon starts at a distance of 320 in combos by default.
  - Open Reflections with reflection protection enabled. All 14 icons under Block against Lotus start checked. Clear an icon to accept the risk of reflection during combos and Linken breaking. Flux and neutral items remain protected. Counterspell and Mirror Shield have separate switches.
- **Bloodthorn under Hex (6 modes + gear options):**
  - Chain (After Hex) waits for Hex to end. Instant DPS permits overlap. Manual Only also keeps Bloodthorn out of Linken breaking.
  - Lethal Only compares health to estimated attack damage with and without Bloodthorn over the remaining Hex, capped at 3 s. This estimate excludes the final silence burst. Anti-Evasion checks for at least 20% evasion and the minimum damage gain. Adaptive accepts either condition.
  - For teamfights, keep the duel mode, force Chain or save Bloodthorn during Hex. Turning off Repeat Bloodthorn or Orchid adds a 1.5 s pause on that target after the item silence ends. A second Hex can interrupt another channel while the primary target is disabled.
- **Blade Mail (2 modes):** `Full Stop` (blocks attacks and spells into active Blade Mail) and `Smart` (evaluates HP, incoming damage, barriers, and remaining Clone TTL), plus an option for Clone to ignore Blade Mail.
- **Items & checks:** auto Linken's Sphere breaker, cluster Gleipnir, Ethereal Blade sync, flexible Blink / Hurricane Pike / Manta Style controls (including Manta field behavior and post-fight push), BKB and Lotus Orb respect.
  - Cluster Gleipnir starts enabled. It considers extra enemies while keeping the predicted primary target within the area. Single-target mode also checks cast range.
- **Manta.** Open Item conditions and then the gear next to Manta. Hero split for damage allows an offensive split on the main hero. Dispel Only disables this control. Enter the field can also delay a split by up to 0.35s for an available field. Push after combat sends idle Arc Warden illusions down a lane. Existing illusions can be controlled independently of combo use.
  - Free illusions can push while farm is waiting, when a combo key has no target, and during an active hero combo after the clone expires (or even if both owners have died). After the clone dies, the old farm point is reconsidered, distant targets behind the lane are skipped, attacks are checked before attempting detours (current target keeps a 120-unit bonus), and stale stall checks clear after an observed attack. When movement genuinely stalls, the illusion tries a walkable side step. Direct orders pause the selected illusions for the manual pause duration.
  - To investigate a stall, open **Combo → Enable → gear → Detailed log**. Search `debug.log` for `MANTA`. Each record identifies an illusion, its estimated owner, clone presence (`td=0`/`td=1`), action (`iatk` attack in range, `ipush` attack-move push, `reroute` detour), position and destination. An order alone does not confirm movement.
- **Spark.** With 95% lead, a projected movement of 400 units contributes 380 before other corrections. Setting 0% removes movement lead. Prefer attacks late accounts for Blink with Bloodthorn, level, time and control. A zero level or minute disables just that threshold. A zero distance uses attack range plus 35.
- **Patch 7.42 Neutral Artifacts:** supports all 19 active neutral items in the current patch (Brick, Metamorphic Mandible, Idol of Scree'Auk, Witchbane, Riftshadow Prism, Demonicon, Fallen Sky, Psychic Headband, Crippling Crossbow, Polliwog Charm, Mana Draught, etc.) with zero removed legacy items.

---

## 2. Hybrid Clone Auto-Farm & Split-Push

- **Farm tools & simplified menu.** By default, Spark sits inside Combo and **Farm tools** shows 7 icons (5 items and 2 abilities) in one list; double Magnetic Field keeps its own group with hotkey and automation. Enable **Main Settings → Combo → Enable → gear → Advanced menu** to restore separate item/ability farm rows, the category filter, the expanded combat grid, and Arrange HUD with X/Y sliders. The combined list stays synchronized with separate selections on load, view switch, and profile import.
- **Starting farm.** Standard defaults to Escort. Select Clone Idle Behavior → Auto Push and Farm and set the idle delay (3 seconds by default). A manual command adds its own pause before the idle countdown. Toggle farm to skip the idle delay once the clone is free. Resume paused farming on the panel.
- **Escort.** A clone near the hero can wait for its entire lifetime. Nearby camp farming only considers safe camps within reach after the delay.
- **TTL-aware waves + jungle:** evaluates remaining Clone lifetime and takes nearby jungle camps only when the detour pays off. Fogged camp scouting moves cleanly without stalling at camp edges.
- **Smart TP (with early lane protection):** supports TP Scroll and Boots of Travel. Before 14 min Auto stays on your own/Mid lane; before 22 min avoids TPing onto lanes where an allied hero is already farming; rejects backwards base TPs; prioritizes outer T1/T2 towers in Auto mode.
- **Magnetic Field tower siege:** evaluates Clone DPS, allied tanks, and tower HP; while inside an active Magnetic Field, **both Clone and Manta/Prism illusions** stay inside hammering the standing tower (or in-range targets) instead of stepping out toward arriving creeps.
- **Tower de-aggro:** cleanly resets tower aggro by A-clicking **only allied creeps/illusions at >= 50% HP** (no accidental denies), skips while under Magnetic Field evasion buff, and requires an allied tank closer to the tower.
- **Parallel lane pathing:** shifts laterally beside crowding allied lane creeps so Clone doesn't get bodyblocked walking down lane.
- **Enemy TP Spark watch:** detects incoming enemy teleports on the tower being pushed, drops Spark Wraith, and backs out.
- **Exact ranged-creep math:** tracks incoming allied projectiles so Spark Wraith secures ranged and flagbearer creeps efficiently.
- **Optional HUD Route Drawer:** expandable strip under the Clone panel with `[AUTO] [TOP] [MID] [BOT] [JGL]` one-click toggles (disabled by default in HUD settings).

---

## 3. Defense, Escape & Utilities

- **Bodyguard.** Unified threat selection by icons with no duplicate clone-only interceptor toggles. Deselect a spell icon such as Sacred Arrow to prevent both movement and summoning against it. Hook has its own ally setting. Roll uses the chosen direction. The script checks travel time to the interception point for live projectiles.
  - Enable Named projectiles only to require a matching projectile name before spending R. If the client omits the name, an existing clone can still block. With the setting off, the script estimates projectile type from the source hero. Roll checks direction and time to intercept separately.
- **Double Field.** Overlap per Field sets the inward distance from each edge along the center axis, from 2 to 25. Two Fields with radius 300 and depth 3 have centers 594 units apart and an overlap 6 units wide on that axis. Older profiles with 0 or 1 import as 2. The hero tries to stay in the shared area while a nearby clone can fight separately.
- **Check chase before Field.** Single Field estimates whether the hero can reach attack range inside the Field using cast time, movement speeds and the edge margin. Double Field and close-range defense remain independent.
- **Auto-Save & Before-Death Gift:** automatic and manual Main save (with fountain and real-threat checks), plus casting useful buffs/heals as Clone expires.
- **Clone support.** Use the separate gears for Linken’s Sphere and Solar Crest. By default, either main combo or an enemy within 1500 of the hero is enough. Combo only skips the radius check. Enemy nearby checks distance even during combo. The 400–2000 slider affects enemy detection only. The item still needs to be in cast range.
  - **Break Nightmare.** After invulnerability ends, the clone can attack the hero and take the sleep. Approach distance adds to attack range. With 600 range and 260 extra, the clone can receive the order at 860. Set 0 to require attack range.
  - Support uses an existing clone and never spends R. The HP save and the parting gift operate separately. The gift can still transfer Linken’s or Solar just before the clone expires. Check that setting too to prevent these transfers.
- **Fast Escape Push (Hurricane Pike / Force Staff):** dedicated bind with optional Tempest Double cast and fountain direction.
- **Midas (managed solely by Umbrella).** Built-in Auto Midas has been completely removed for both hero and clone, including the farm list and inventory badge. Configure Midas exclusively inside Umbrella. Legacy menu keys `arc_midas_external`, `arc_auto_midas_main`, and `arc_auto_midas_clone` were intentionally removed; `AWP2` profiles reserve the legacy Midas slot for compatibility.

---

## 4. Rune Assistant

- **Auto Rune Pull (Magnetic Field):** works for both Main and Clone, coordinates active fields so both bodies do not waste double pulls on the same rune, and respects enemy towers.
- **Rune actions & memory.** Sighting memory for spotted runes is always enabled (legacy key `arc_vis_rune_fog` was intentionally removed). The menu provides Rune Pull Capture Ring, markers and timers. Select **Auto-use → Rune actions → Guides only** to temporarily disable all automatic rune pulls, pickups and marker clicks while keeping your selections intact. Manual orders remain available.
- **Rune Pull Capture Ring.** Centered on each rune. With W learned the radii are 800, 1200, 1600 and 2000. Cooldown, Alt and the minute cutoff do not hide rings. Dim rings are last sightings or predicted Bounty spawns. Fog information may be stale.
- **Line and Magnetic Field marker.** Independent controls in the ring gear. Guides appear on visible runes beyond 140 units and within cast range plus pull radius minus 65. With level-one W at 900 range, the upper limit is 1635. Clicking requires permission and a ready W. Limit markers to Alt or a match minute. Zero removes the time limit.
- **Rune Spawn Reminder.** Choose 5–30 seconds of lead time and enable the cursor timer, side card or both. Cards require side toasts. Right-click dismisses a card. Left-click does not move the camera for an event without a position.

---

## 5. HUD, Configs & Auto-Updater

- **Hide HUD under menu & arrangement.** **Hide HUD under menu** takes priority over Arrange HUD: enabling it exits arrangement mode, hides panels, clone status, inventory badges, alerts and the cursor timer, and blocks clicks on hidden elements (map markers stay visible). When disabled, dragging panels, farm route clicks, the farm button, inventory badges (with Ctrl check), and notifications remain interactive outside the menu window. Arrange HUD with X/Y sliders is available in Advanced menu. Editing all six keybinds no longer locks after switching heroes or returning to the main menu.
- **HUD & ring styles.** Added an independent **Liquid Glass** option (gradient, border and native blur when permitted; rings render three contours without scene refraction). The former Energy style is renamed **Arc Aura**, and Dota prefixes were removed from style names. Set separate colors for Spark, Field, runes and target (particle tinting depends on each effect's color support).
- **Timers and rings.** Select 10–18 px text and 65–100% background opacity. Timers start opaque. Spark shows tenths of a second while arming and rounded-up seconds after activation. Open Field or Spark settings to choose the ring and timer independently. Each ring can override the shared style. Extra Dota styles depend on Umbrella. Missing effects fall back to Glow. Overlapping timers separate cleanly without connector lines.
  - **Map and timers → Clone status.** Choose Above clone, At cursor or both. Adjust the gap above the health bar. Icon and time shortens the label to a portrait or mode icon and remaining life. The cursor timer shares space with the rune reminder.
  - **Combo target.** Choose a ring, crosshair, arrows or no marker. Enable tether lines separately. The custom color affects the marker and lines.
  - Theme follows the menu palette. Graphite uses a dark backdrop. Compact reduces padding. Separate overlapping timers moves Field and Spark timers to nearby rows with leader lines when space permits.
  - The default hotkey panel position accounts for the farm drawer. Manual placement takes priority. Clicking a panel or notification over a rune marker does not issue a rune pull order.
  - The target marker tracks the active combo or capture. Clone-only combat draws a line from the clone. The marker clears on release, loss of a clone-only participant or capture cancellation.
- **Clone panel.** The top row shows the current action. The second row shows remaining life or R availability (with the real Dota 2 Tempest Double hotkey from `Ability.GetKeybind` when space permits). The lower-right button controls permission to farm. The countdown above it shows when farming can start. Hide health and mana together or hide the six items separately. Hiding items stops this panel from polling inventory.
- **Panel hints.** Hover over the farm switch, clone panel or a hotkey row for 0.45s. Hints are optional. By default, Ctrl + drag moves a panel and a normal click outside the farm switch focuses the living clone.
- **Notifications.** The gear scales cards and their click areas from 75 to 150%. Right-click dismisses a card. Left-click focuses the camera when the card has map coordinates.
- **Clickable 6-slot Inventory Badges (`ON` / `OFF`):** rendered right over the selected unit's inventory (Main or Clone) for instant item toggling on the first click, safe against stash drag-and-drop.
- **Hotkeys.** Shows assigned Arc Pro shortcuts and selected Umbrella shortcuts. Enable **Panel Settings → Hotkeys → gear → Dota ability keys** to add an optional Dota 2 section (Flux, Magnetic Field, Spark Wraith, Tempest Double) read directly via `Ability.GetKeybind` (off by default). Summon notifications and fallback timer labels also use real ability keys. Action icons, active-only filtering and external shortcuts are independent. Switch languages through Umbrella settings.
- **Config sharing & Auto-Updater:** export/import profiles via compact share codes (`AWP2`, backward-compatible with `AWP1`), 4-mirror update checks (GitHub Raw + 3 jsDelivr CDNs), `What's New` card, and duplicate-file guard inside `scripts`.
