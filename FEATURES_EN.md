# Better Arc Warden (`Arc Pro`) - Full Feature Guide

[Русский](FEATURES.md) | English | [README](README.md) | [Changelog](CHANGELOG.md)

---

> **v1.2.1 Status:** this script is in active development and may contain bugs. If you hit weird behavior, please share a clip along with `debug.log` (captured after closing Dota 2) or the detailed debug log from the menu.
> **Config Rollback Warning:** new `AWP2` codes include all 8 lists (including 3 separate clone lists). Release `v1.1.1` cannot import them - keep your old profile codes saved if you may need to roll back.

## Quick Start

1. Download [Better Arc Warden v1.2.1](https://github.com/Paradox-IQ/better-arc-warden/releases/latest/download/arc_pro.lua) and place it into Umbrella's `scripts` folder.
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
- **Shared combo synergy:** during the main Hero combo, both units attack the same target. Fixed Hex and Orchid ordering on a shared target with chain control enabled; Bloodthorn accounts for the item owner's mode and the partner's Hex availability.
- **Double Magnetic Field (Hero tab):** **In hero combo** and **When to cast** offer two modes:
  - **Immediate** - tries to drop two Fields on a visible enemy hero within 1100 when both bodies have Magnetic Field enabled and ready, a valid point, and order availability.
  - **On threat** - evaluates enemy roster, distance and damage.
  - The manual Double Field hotkey and Duel / Omnislash defense keep separate rules.
- **Speed profiles & built-in presets:** `Standard` and `Rage` use **Immediate** double Field (`Rage` also sets clone target priorities), while `Legit` uses **On threat** and disables clone auto-fight. Changing the tempo selector alone does not load a preset.
- **Keybind editing:** all six Arc Pro hotkeys remain editable after switching heroes or returning to the main menu (Binds Island still displays them only on Arc Warden).
- **Smart Spark Wraith:** trajectory-based interception math, corridor stagger, edge-of-cast-range firing, creep avoidance, anti-strafe, late-game Spark skip (auto-overridden vs Ethereal/Ghost, Astral, Eul, traps, and lethal hits), and slow-extend casts on fleeing targets.
- **Item conditions:** all groups are visible immediately for both hero and clone with no category filter, starting with BKB. BKB and Blink have separate gears (followed by Pike, Manta, Satanic, Harpoon and Lotus at the end). Disabled Blink or clone Blink settings do not extend hero engage range. Reflection protection retains Counterspell and 14 Lotus Orb exclusions (retired Mirror Shield was removed).
- **Bloodthorn under Hex (6 modes):** `Chain (After Hex)`, `Instant DPS`, `Lethal Only`, `Anti-Evasion`, `Adaptive`, and `Manual Only`. Teamfight and repeat-silence settings sit in the gear.
- **Blade Mail (2 modes):** `Full Stop` and `Smart` (evaluates HP, incoming damage, barriers, and remaining Clone TTL), plus an option for Clone to ignore Blade Mail.
- **Manta & illusions:** gear settings for hero split, entering Magnetic Field, and post-combat push. Free illusions keep pushing while farm waits, during a targetless combo, and during an active hero combo after the clone expires (even if both owners die). After clone expiry, old farm spots are reconsidered, distant targets behind the lane are skipped, attack range is checked before detours (120-unit bonus for current target), and stale stall checks clear after an observed attack. `MANTA` log entries include `td=0`/`td=1`, `iatk`, `ipush`, and `reroute`.
- **Patch 7.42 Neutral Artifacts:** supports all 19 active neutral items in the current patch without removed legacy items.

---

## 2. Farm & Split-Push (Clone Tab)

- **Unified `Usage` row:** all 7 farm items/abilities (5 items and 2 spells) sit in one row. Legacy selections migrate automatically on first launch (`mig_farm_row`).
- **TTL-aware waves + jungle:** evaluates remaining Clone lifetime and clears nearby jungle camps only when the detour pays off. Fogged camp scouting moves cleanly without stalling.
- **Smart TP:** supports TP Scroll and Boots of Travel. Before 14 min avoids ally lanes; before 22 min avoids lanes with a farming ally; skips backwards base TPs; prioritizes outer T1/T2 towers.
- **Magnetic Field tower siege:** inside an active Magnetic Field, Clone and illusions keep hammering the standing tower (or in-range targets) instead of walking out.
- **Tower de-aggro:** A-clicks only allied creeps/illusions at >= 50% HP (no accidental denies).
- **Parallel lane pathing, enemy TP Spark watch, and exact ranged-creep math:** preserved in full.

---

## 3. Defense, Escape, Midas & Runes

- **Bodyguard Blocker:** unified icon selection with no duplicate clone-only toggles (Hook, Rolling Boulder, Arrow, Hookshot, Sharpshooter). Hook keeps its own ally setting; Rolling Boulder keeps its direction setting.
- **Auto-Save & Before-Death Gift:** automatic and manual Main save (with fountain and real-threat checks), plus casting useful buffs/heals as Clone expires.
- **Fast Escape Push (Hurricane Pike / Force Staff):** dedicated bind with optional clone summon and fountain direction.
- **Midas:** built-in Auto Midas has been completely removed. Configure Midas exclusively inside Umbrella.
- **Runes & persistent memory:** sighting memory for spotted runes is always active. Under **Hero -> Rune actions -> Guides only**, you can temporarily disable automatic actions and marker clicks while preserving your selections. Fogged invisible runes cannot be clicked. Capture rings show radii 800 / 1200 / 1600 / 2000.

---

## 4. Panels & Markers (Redesigned HUD)

- **Clone panel:** refreshed design (`224 x 91` px at 100% with items and route, `224 x 77` px without clone, `+46` px when the farm route drawer expands). Updated fonts, icons, item sizes (`H.hud_image`), spacing and alignment. Improved cooldown and charge display including two green charge dots for Midas (display only; Arc Pro does not cast Midas), with contrast backing for item cooldown timers on light themes. Redundant readiness elements are removed when no clone is active.
- **Animations & Umbrella theme sync:** `MuseoSansEx 500` font, smooth panel open/close transitions, animated Farm Route drawer (`+46` px), dynamic panel resizing, item changes, hover, and highlights. Clone panel, route drawer, and cursor pill automatically sync colors with Umbrella's theme and adapt contrast for light and dark themes.
- **Clone world status:** displays the combo target portrait in combat and a blue icon during farm and push. Fixed both the `24.0s` lock and remaining-lifetime timer jumps when modifier data is briefly missed. Added an icon for the HP-bar offset slider.
- **Cursor pill (no side toasts):** Arc Pro's own side toasts and side rune card were removed (updater alerts remain). Rune reminders and clone status share a single smooth cursor pill (smooth resizing, flips at screen edges). **Icon and time** now applies exclusively to the cursor pill. **Bounty rune reminders default to off** and can be enabled in the reminder gear.
- **HUD & ring styles:** three locked panel styles - `Minimal` (0), `Classic` (1), and `Glow` (2) (Liquid Glass and Arc Aura were removed; legacy indices migrate to Glow). Unified 13-style ring rendering respects Fog of War (preserving shape with adjusted opacity) and supports individual ring colors.
- **Hide HUD & arrangement:** **Hide HUD under menu** takes priority over Arrange HUD (hides panels, status, badges and cursor pill, blocking clicks). Advanced menu unlocks the expanded combat grid and X/Y arrangement sliders.
- **Hotkeys panel:** reads real Dota 2 ability bindings via `Ability.GetKeybind` (optional Dota 2 section inside the Hotkeys gear, off by default), accurately tracks Last Hit Helper hold mode, and respects overlapping tooltip priority.
- **Clickable 6-slot Inventory Badges (`ON` / `OFF`):** rendered over the selected unit's slots (Main or Clone) for quick item toggling.

---

## 5. Configs & Auto-Updater

- **Storage & migration:** uses Umbrella `db` keys prefixed with `arc_pro_` only (legacy `Config` removed). One-time `mig_layout_v3` migrates legacy `Auto Usage` settings and creates an initial `My Backup`.
- **Share codes (`AWP2` / `AWP1`):** new `AWP2` codes store all 8 lists (including three separate clone lists). Legacy `AWP1` and `AWP2` imports still work. **Save your old profile codes before upgrading if you may need to roll back to `v1.1.1`.**
- **Auto-updater:** checks 4 mirrors (GitHub Raw + 3 jsDelivr CDNs), includes a `What's New` card, and guards against duplicate script files inside `scripts`.
