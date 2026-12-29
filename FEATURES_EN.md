# Better Arc Warden (`Arc Pro`) - Full Feature Guide

[Русский](FEATURES.md) | English | [README](README.md) | [Changelog](CHANGELOG.md)

---

> **v1.3.2 Status:** this script is in active development and may contain bugs. Offline checks passed (`5295` Lua 5.4 checks, `0` warnings, audit `PASS`) and prior baseline flows were checked in Demo Hero (`0` Lua errors in `debug.log`); live verification of `v1.3.1`/`v1.3.2` changes in Dota 2 and online matches is still pending. If you hit weird behavior, please share a clip along with `debug.log` (captured after closing Dota 2) or the detailed debug log from the menu.
> **Config Rollback Warning:** new `AWP2` codes include all 8 lists (including 3 separate clone lists). Release `v1.1.1` cannot import them - keep your old profile codes saved if you may need to roll back.

## Quick Start

1. Download [Better Arc Warden v1.3.2](https://github.com/Paradox-IQ/better-arc-warden/releases/latest/download/arc_pro.lua) and place it into Umbrella's `scripts` folder.
2. **Disable Umbrella's built-in Arc Warden script** so order issuers do not conflict.
3. Open menu: `Heroes -> Arc Pro`.
4. Bind your hotkeys on the **Hero** and **Clone** tabs (Main+Clone combo, standalone Clone combo, Auto-Farm, Double Field, Escape Push, Save).
5. The main toggle shows a warning icon and tooltip about account risk. For manual R control, adjust summon rules on the **Hero** tab - control over an already summoned clone remains available.

---

## Menu Layout (4 Tabs)

| Tab | Left Column | Right Column |
| --- | --- | --- |
| **Hero** (`Main Settings`) | Enable, combo, spells & summon rules, target, tempo, kiting, Spark. Below: hero support, save and rune actions | Hero items, Linken breaker, conditions, Bloodthorn and escape. Below: double Magnetic Field |
| **Clone** (`Clone Settings`) | Combo, three spells, kiting, post-fight behavior. Below: farm & push with unified `Usage` row | Clone items, Linken breaker, conditions and Bloodthorn. Below: target selection, auto-fight, interception, parting gift and kill-steal |
| **Panels & Markers** (`Panel Settings`) | Panels, appearance, HUD controls and inventory badges | Markers, rings, timers and cursor reminder |
| **Configs** (`Configs`) | Built-in and personal profiles | Share codes and auto-updater |

---

## 1. Hero & Clone (Independent Combat Logic)

- **Fully independent settings:** Hero and Clone have separate combat items, abilities, usage conditions, Linken breaker priority, Bloodthorn options, target priorities (for standalone clone combo and auto-fight), and kiting.
- **Copy Hero Settings:** inside the Combo Key gear on the **Clone** tab, copy the hero's spells, items, Linken order, target and kiting settings in one click (excluding Tempest Double). Farm settings and assigned keys stay intact.
- **Shared combo synergy & Blink -> Hex:** during the main Hero combo, both units attack the same target. Hero combo summoning is now controlled by the **Tempest Double** icon in the abilities list (the duplicate Summon Clone toggle was removed). Fixed premature Spark Wraith before Blink -> Hex for both hero and clone: when Blink and Hex are ready and allowed, both units approach, Blink, and open with Hex. As of `v1.3.1`, disable chaining accounts for full round-trip latency (incoming and outgoing), adds an **Early Overlap** slider (`0..250 ms`, default `60 ms`) inside the **Chain disables** gear, pre-casts Bloodthorn and Orchid before Hex expires (with real partner-Hex usability checks and extended reserves), and holds long spell cast points right before disables end to eliminate BKB gaps.
- **Clone combo mode `Switch Target`:** initial lock near the cursor, automatically switches to the nearest visible enemy within 1600 after the target dies, and cancels on a second press. Old binds and Hold/Toggle modes are preserved.
- **Combo priority over Auto-Farm & clone lifecycle (v1.2.9):** main combo and clone combo take priority over autofarm. The clone stays in fights instead of leaving to farm, skips farm TP during local fights (`local_combat`), can cancel its own automatic farm TP for a visible combo target, supports ranged Spark assist while farming, and no longer resets farm toggle state after exiting clone combo (panel and hotkey toggling are unified). Fixed post-summon clone delays and target loss on hero combo key release (target inheritance for the continue-combo duration), added transient disappearance guards, optimized clone lookup, and added `spawn` / `spawn_cast` diagnostics. Manual orders and distant independent split-push remain preserved.
- **Double Magnetic Field (Hero tab):** **In hero combo** and **When to cast** offer two modes:
  - **Immediate** - tries to drop two Fields on a visible enemy hero within 1100 when both bodies have Magnetic Field enabled and ready, a valid point, and order availability.
  - **On threat** - evaluates enemy roster, distance and damage; `v1.2.3` improves threat evaluation for multiple simultaneous melee attackers (including Meepo clones) by factoring combined physical damage while keeping minimum enemy count settings.
  - The manual Double Field hotkey keeps separate rules; as of `v1.3.2`, pressing it after placing Field 1 manually puts Field 2 with its rim directly under your hero (scanning safe angles away from enemies within 1100 including invulnerable Omnislashing Juggernaut, preventing stacked fields, and keeping the thin tangent lens near the rim; wide overlaps hold cleanly without recasting and yield to Omnislash defense). Omnislash and Swift Slash defense (v1.2.11) preserves double Field priority, and when a pair is unavailable it places a single Field perpendicular to Juggernaut's jumps and holds the safe edge (when **Stay in field** is enabled, temporarily blocking extra movement, Blink, Pike, Fallen Sky, and Flicker); edge selection no longer depends on field iteration order, validates remaining field lifetime, walk time, and the jump axis, and casts a fresh Magnetic Field when standing outside while rooted or with **Stay in field** off; clone defense outside a living hero's double field is fixed and holding combo avoids spending double Field on ambiguous clone slashes (consistent net-origin check); a living clone covers main on cooldown, short range, silence, stun, or low mana (**Summon for Omnislash** remains off by default in **Custom** mode and was not expanded). Duel defense remains separate.
- **Speed profiles & built-in presets:** `Standard` and `Rage` use **Immediate** double Field (`Rage` also sets clone target priorities), while `Legit` uses **On threat** and disables clone auto-fight. Changing the tempo selector alone does not load a preset.
- **Keybind editing:** all six Arc Pro hotkeys remain editable after switching heroes or returning to the main menu (Binds Island still displays them only on Arc Warden).
- **Smart Spark Wraith & physical attack priority (v1.3.0):** interception tuned for the `375` radius without forced over-leading, using optimal back-margin geometry (covering runs up to `750-800` MS while forgiving stops/turns), anchor-direction straight tracking tolerant of facing jitter, zigzag compression, isolated brief cast-pause bias (up to `0.55s`, zero `fog_vx/vy` leak, instant clear on Blink), improved prediction after direction changes and two-Spark placement (second Spark spreads forward toward the arrival point with walkability and `duplicate_prediction` guards), wider hero/clone stagger, fog-stale/uncertain guards, remaining root and caster turn-time factors, capped creep-avoidance offset (other enemy heroes are no longer treated as creeps), edge-of-cast-range firing, anti-strafe, slow-extend casts, refined English/Russian lead tooltips, and `spark_check` hit/miss logging. Right-click vs Spark Wraith DPS evaluation now covers the full attack range `atk_r`: accounts for attack speed, physical damage, armor, evasion, physical and universal barriers, projectile flight time, and the attack window on escaping or hexed targets (without double-counting turn time); both units prefer right-click finishing when faster and avoid interrupting an attack windup for Spark. Spell casting stays enabled vs Ethereal/Ghost, while disarmed, and when Blade Mail blocks attacks. Inside Viper's Nethertoxin, with safe HP margin, hero and clone can finish an in-range lethal target or hold combo instead of walking out immediately.
- **Item conditions:** all groups are visible immediately for both hero and clone with no category filter, starting with BKB. BKB and Blink have separate gears (followed by Pike, Manta, Satanic, Harpoon and Lotus at the end). Disabled Blink or clone Blink settings do not extend hero engage range. Reflection protection retains Counterspell and 14 Lotus Orb exclusions (retired Mirror Shield was removed).
- **Bloodthorn under Hex (6 modes):** `Chain (After Hex)`, `Instant DPS`, `Lethal Only`, `Anti-Evasion`, `Adaptive`, and `Manual Only`. Teamfight and repeat-silence settings sit in the gear.
- **Blade Mail (2 modes):** `Full Stop` and `Smart` (evaluates HP, incoming damage, barriers, and remaining Clone TTL), plus an option for Clone to ignore Blade Mail.
- **Manta & illusions:** gear settings for hero split, entering Magnetic Field, and post-combat push. Free illusions keep pushing while farm waits, during a targetless combo, and during an active hero combo after the clone expires (even if both owners die). After clone expiry, old farm spots are reconsidered, distant targets behind the lane are skipped, attack range is checked before detours (120-unit bonus for current target), and stale stall checks clear after an observed attack. `MANTA` log entries include `td=0`/`td=1`, `iatk`, `ipush`, and `reroute`.
- **Patch 7.42 Neutral Artifacts:** supports all 19 active neutral items in the current patch without removed legacy items.

---

## 2. Farm & Split-Push (Clone Tab)

- **Unified `Usage` row:** all 7 farm items/abilities (5 items and 2 spells) sit in one row. Legacy selections migrate automatically on first launch (`mig_farm_row`). Blink here controls route travel; emergency retreat still uses Blink and Glimmer to save the clone. Clone farm-TP cancellation (v1.2.11) is synchronized with real combat casting (Flux talent range, Linken rules, muted Flux check, and ready clone combat items) while preserving manual TP protection.
- **Lane wave & jungle priorities:** the nearest safe lane wave (within 2100) takes priority over jungle camps. Auto mode restricts pointless long walks between lanes and adds escorting allied waves to the tower zone. The clone factors remaining lifetime and late-lifetime seconds carefully.
- **Dual-camp farming attempts:** inside autofarm with jungle and Spark enabled (level 18+, 180+ damage, 72%+ HP, <= 0.55s attack interval, Maelstrom/Mjollnir in main slots, two normal camps with 2+ visible stationary neutrals), the clone tries to stand between the camps, attack the closer camp, and cast Spark at the farther camp while checking vision, armor, threats, incoming damage, and a 2.5s lifetime reserve (one attempt per clone lifetime; cancels if vision drops, danger appears, or time runs short). *Simulation-tested; clearing both camps simultaneously is not guaranteed and still requires live match testing.*
- **Smart TP & Blink:** supports TP Scroll and Boots of Travel. Before 14 min avoids ally lanes; before 22 min avoids lanes with a farming ally; skips backwards base TPs; prioritizes outer T1/T2 towers. Blink keeps safe distance from visible neutrals, validates landing spots, and skips Blink on an empty route.
- **Tower siege & Magnetic Field:** inside an active Magnetic Field, Clone and illusions keep hammering the standing tower (or in-range targets) instead of walking out. In jungle, Magnetic Field centers behind the clone with a 36-unit margin and saves W if visible neutrals would fall inside.
- **Tower de-aggro:** checked even under Magnetic Field, restricts allied targets to tower range, and A-clicks only allied creeps/illusions at >= 50% HP (no accidental denies). Reduced Field offset near towers.
- **Auto-Farm stability & diagnostics (v1.2.3):** reduced ping-ponging between jungle camps and lanes and added short-term direction memory toward the last visible neutral creep in fog, keeping route re-evaluation on higher-priority targets or danger. Detailed logs include `farm_route`, `farm_goal`, `farm_pair`, `farm_camp_w`, `farm_pack`, `farm_spark`, `farm_rune`, plus expanded logging for Spark Wraith, double fields, combo priority, and automatic TP cancellation (distance, movement/speed, HP, ethereal/attack-immunity state, active field count over hero, calculated Spark point, and field/TP decision reasons).
- **Parallel lane pathing, enemy TP Spark watch, and exact ranged-creep math:** preserved in full.

---

## 3. Defense, Escape, Midas & Runes

- **Bodyguard Blocker:** unified icon selection with no duplicate clone-only toggles (**Meat Hook**, **Rolling Boulder**, **Sacred Arrow**, **Sharpshooter**; **Hookshot** and red trajectory markers were removed). Uses observed Meat Hook casts (live projectile data takes priority), a clone spawn buffer, and trajectory width filtering. Hook keeps its own ally setting; Rolling Boulder keeps its direction setting. In Fog of War without projectile data, interception is not guaranteed.
- **Auto-Save & Before-Death Gift:** automatic and manual Main save (with fountain and real-threat checks), plus casting useful buffs/heals as Clone expires.
- **Fast Escape Push (Hurricane Pike / Force Staff):** dedicated bind with optional clone summon and fountain direction.
- **Midas:** built-in Auto Midas has been completely removed. Configure Midas exclusively inside Umbrella.
- **Runes & persistent memory:** rune sighting memory is fixed across the fog-of-war edge and ambiguous water-rune pickup messages. Added safe on-route rune pickup (factoring detour and time) without unnecessarily spending Magnetic Field; distant runes still use W pull. Under **Hero -> Rune actions -> Guides only**, you can temporarily disable automatic actions and marker clicks while preserving your selections. Fogged invisible runes cannot be clicked. Capture rings show radii 800 / 1200 / 1600 / 2000.

---

## 4. Panels & Markers (Redesigned HUD)

- **Clone panel:** refreshed design (`224 x 91` px at 100% with items and route, `224 x 77` px without clone, `+46` px when the farm route drawer expands). Updated fonts, icons, item sizes (`H.hud_image`), spacing and alignment. The clone panel and cursor pill now separate **Farming** (jungle), **Split push** (lane/travel/TP), and **Push** (tower target) statuses, and before spawning show **Farm on** / **Farm off** / **No clone** / **MANUAL**. An optional **Reset on Clone Death** toggle lives inside the Activation Key gear (off by default). Improved cooldown and charge display including two green charge dots for Midas (display only; Arc Pro does not cast Midas), with contrast backing for item cooldown timers on light themes. Redundant readiness elements are removed when no clone is active.
- **Animations & Umbrella theme sync:** `MuseoSansEx 500` font, smooth panel open/close transitions, animated Farm Route drawer (`+46` px), dynamic panel resizing, item changes, hover, and highlights. Clone panel, route drawer, and cursor pill automatically sync colors with Umbrella's theme and adapt contrast for light and dark themes.
- **Clone world status:** compact **Show Mode and Timer** overhead badge (on by default, no `Render.Blur`) displays the current mode and remaining lifetime in every state (highlighted red at `<= 3s`), with the combo target portrait or farm/push icon stacked cleanly above it. Fixed both the `24.0s` lock and remaining-lifetime timer jumps when modifier data is briefly missed. Added an icon for the HP-bar offset slider.
- **Cursor pill (no side toasts):** Arc Pro's own side toasts and side rune card were removed (updater alerts remain). Rune reminders and clone status share a single smooth cursor pill (smooth resizing, flips at screen edges). **Icon and time** now applies exclusively to the cursor pill. **Bounty rune reminders default to off** and can be enabled in the reminder gear.
- **HUD & ring styles:** three locked panel styles - `Minimal` (0), `Classic` (1), and `Glow` (2) (Liquid Glass and Arc Aura were removed; legacy indices migrate to Glow). Unified 13-style ring rendering respects Fog of War (preserving shape with adjusted opacity) and supports individual ring colors.
- **Hide HUD & arrangement:** **Hide HUD under menu** takes priority over Arrange HUD (hides panels, status, badges and cursor pill, blocking clicks). Advanced menu unlocks the expanded combat grid and X/Y arrangement sliders.
- **Hotkeys panel:** reads real Dota 2 ability bindings via `Ability.GetKeybind` (optional Dota 2 section inside the Hotkeys gear, off by default), accurately tracks Last Hit Helper hold mode, and respects overlapping tooltip priority.
- **Clickable 6-slot Inventory Badges (`ON` / `OFF` / `DBL`):** rendered over the selected unit's slots (Main or Clone) for quick item toggling. Clicks confirm on `KEY_UP` with popup and live `Alt` checks to prevent accidental toggles during drags or open popups. As of `v1.3.2`, `Alt + LMB` and `Ctrl + Alt + LMB` always pass straight through to Dota 2 across the whole slot (including directly over the badge) for pinging items to allies, while holding `Alt` suppresses badge hover highlight and tooltips. As of `v1.3.0`, the hero's Blink slot displays `DBL` (`КЛОН` in Russian) with a hover hint when set to **Clone Only** mode, while the clone's slot stays `ON`.

---

## 5. Configs & Auto-Updater

- **Storage & migration:** uses Umbrella `db` keys prefixed with `arc_pro_` only (legacy `Config` removed). One-time `mig_layout_v3` migrates legacy `Auto Usage` settings and creates an initial `My Backup`.
- **Share codes (`AWP2` / `AWP1`):** new `AWP2` codes store all 8 lists (including three separate clone lists). Legacy `AWP1` and `AWP2` imports still work. **Save your old profile codes before upgrading if you may need to roll back to `v1.1.1`.**
- **Auto-updater:** checks 4 mirrors (GitHub Raw + 3 jsDelivr CDNs), includes a `What's New` card (uses Umbrella theme blur when `Menu Blur` is active and an opaque fallback with dark light-theme protection when disabled, plus a Minimal-style drop shadow), and guards against duplicate script files inside `scripts`.
