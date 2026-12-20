# Better Arc Warden (`Arc Pro`) - Full Feature Guide

[Русский](FEATURES.md) | English | [README](README.md) | [Changelog](CHANGELOG.md)

---

> **v1.0.0 Status:** this is the first public release, still in active development and a bit raw in places - bugs are expected. If you hit weird behavior, please share a clip along with `debug.log` (captured after closing Dota 2) or the detailed debug log from the menu.

## Quick Start

1. Download [Better Arc Warden v1.0.1](https://github.com/Paradox-IQ/better-arc-warden/releases/latest/download/arc_pro.lua) and place it into Umbrella's `scripts` folder.
2. **Disable Umbrella's built-in Arc Warden script** so order issuers do not conflict.
3. Open menu: `Heroes -> Arc Pro`.
4. Bind your Main+Clone combo key, optional standalone Clone combo key, and any utility binds (Auto-Farm, Double Field, Escape Push, Save Me).

---

## 1. Dual-Body Combat (Main + Clone)

- **Two bodies & sticky focus:** synchronized Main and Clone combo, dedicated **Capture** target-lock mode, 5 target selection modes (Cursor Lock, Cursor Switch, Nearest, Lowest HP, Situational), and optional summon targeting.
- **Speed profiles:** `Standard`, `Legit` (softer timings and humanizer-safe mode), and `Rage` (fast orders), plus manual Clone pause timer when you issue direct orders.
- **Smart Spark Wraith:** trajectory-based interception math, **corridor stagger** (second Spark lands behind the first rather than overshooting on stops), edge-of-cast-range firing, creep avoidance, anti-strafe, **Smart Late-Game Spark Skip** (auto-overrides vs Ethereal/Ghost, Astral, Eul, traps, and lethal hits), and slow-extend casting on fleeing targets.
- **Bloodthorn under Hex (6 modes + gear options):**
  - Chain (default), Lethal Only, Anti-Evasion, Adaptive, Instant DPS, Manual Only.
  - Extra options: teamfight handling (defaults to Same as main mode), reserve second Hex for another target, enemy dispel check, extend silence with second Bloodthorn, and skip already-doomed targets.
- **Blade Mail (2 modes):** `Full Stop` (blocks attacks and spells into active Blade Mail) and `Smart` (evaluates HP, incoming damage, barriers, and remaining Clone TTL), plus an option for Clone to ignore Blade Mail.
- **Items & checks:** auto Linken's Sphere breaker, cluster Gleipnir, Ethereal Blade sync, flexible Blink / Hurricane Pike / Manta Style controls (including Manta field behavior and post-fight push), BKB and Lotus Orb respect.
- **Patch 7.42 Neutral Artifacts:** supports all 19 active neutral items in the current patch (Brick, Metamorphic Mandible, Idol of Scree'Auk, Witchbane, Riftshadow Prism, Demonicon, Fallen Sky, Psychic Headband, Crippling Crossbow, Polliwog Charm, Mana Draught, etc.) with zero removed legacy items.

---

## 2. Hybrid Clone Auto-Farm & Split-Push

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

- **Bodyguard Blocker:** automatically positions Clone to intercept Pudge Hook, Earth Spirit Rolling Boulder, Mirana Arrow, Clockwerk Hookshot, and Hoodwink Sharpshooter.
- **Smart Double Field:** manual key and automatic activation against Omnislash/Duel or approaching melee carries without hard CC.
- **Auto-Save & Before-Death Gift:** automatic and manual Main save (with fountain and real-threat checks), plus casting useful buffs/heals as Clone expires.
- **Fast Escape Push (Hurricane Pike / Force Staff):** dedicated bind with optional Tempest Double cast and fountain direction.
- **Auto-Midas:** independent Main and Clone toggles (also toggleable directly via inventory badges).

---

## 4. Rune Assistant

- **Auto Rune Pull (Magnetic Field):** works for both Main and Clone, coordinates active fields so both bodies do not waste double pulls on the same rune, and respects enemy towers.
- **Clickable world spots & pull rings:** left-click any highlighted spot to cast Magnetic Field and pull the rune immediately.
- **Cursor rune countdown:** subtle near-cursor alert for upcoming active runes (no Wisdom rune clutter).

---

## 5. HUD, Configs & Auto-Updater

- **Live HUD theme:** syncs with Umbrella's `Menu.Style` palette and blur, hides under the open menu, and supports dragging (`Ctrl+Drag`).
- **Clone panel:** status badge, remaining TTL, HP/MP bars, 6 live Clone item icons with cooldowns and charges, quick Farm toggle, and optional route drawer.
- **Clickable 6-slot Inventory Badges (`ON` / `OFF`):** rendered right over the selected unit's inventory (Main or Clone) for instant item toggling on the first click, safe against stash drag-and-drop.
- **Keybinds panel:** shows active Arc Pro and related Umbrella keybinds.
- **Config sharing & Auto-Updater:** export/import profiles via compact share codes (`AWP2`, backward-compatible with `AWP1`), 4-mirror update checks (GitHub Raw + 3 jsDelivr CDNs), `What's New` card, and duplicate-file guard inside `scripts`.
