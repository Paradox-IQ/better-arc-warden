# Better Arc Warden (`Arc Pro`)

Better Arc Warden (Patch 7.42) for Umbrella Dota 2: dual-body Main + Clone combo, hybrid TTL-aware Auto-Farm & Split-Push, Bodyguard Blocker, Auto Rune Pull, customizable HUD, and built-in auto-updater.

Better Arc Warden (Патч 7.42) для Umbrella (Dota 2): комбо Мейн + Клон, гибридный Автофарм и Сплитпуш по TTL, Телохранитель, Авто-притяжка рун, настраиваемый HUD и встроенное автообновление.

Latest Version: **v1.1.1** (`820471` bytes, SHA-256 `4A31EA6A459E6A97B536E9124AE978153CE86AEE8E86C66FBB867EB1F25F29EB`)

---

## Download / Скачать

| Resource | Link |
| --- | --- |
| **Direct Download / Скачать скрипт** | [Better Arc Warden v1.1.1](https://github.com/Paradox-IQ/better-arc-warden/releases/latest/download/arc_pro.lua) |
| **Raw Mirror / Зеркало (Raw)** | [GitHub Raw](https://raw.githubusercontent.com/Paradox-IQ/better-arc-warden/main/arc_pro.lua) |
| **Feature Guide / Описание функций** | [Русский](FEATURES.md) \| [English](FEATURES_EN.md) |
| **Changelog / История обновлений** | [CHANGELOG.md](CHANGELOG.md) |

---

## Quick Start / Быстрый старт

- **Menu / Меню:** `Heroes -> Arc Pro`
- **RU:** Обязательно **отключите встроенный скрипт Arc Warden** в Umbrella, чтобы не было конфликтов ордеров.
- **EN:** Make sure to **disable Umbrella's built-in Arc Warden script** to avoid order conflicts.

- Для автоматического старта на фарм выберите **Поведение клона -> Автофарм**. В режиме "Сопровождать" клон остаётся у героя. Встроенный Авто-Мидас удалён: за Midas отвечает исключительно Umbrella.
- For automatic farming, select **Clone Idle Behavior -> Auto Push and Farm**. Escort keeps the clone nearby. Built-in Auto Midas has been removed: Midas is managed solely by Umbrella.

> **Beta / Публичный тест (v1.1.1):**
> - **RU:** Скрипт всё ещё активно развивается - баги и странное поведение могут встречаться. Пожалуйста, сообщайте о любых проблемах в тему с клипом и логом (`debug.log` после выхода из Dota 2 или лог подробного режима из меню).
> - **EN:** The script is still in active development - bugs and quirks may appear. Please report any issues with a clip and your `debug.log` (captured after closing Dota 2) or the detailed debug log from the menu.

---

## Highlights / Главное

| Module / Модуль | Русский | English |
| --- | --- | --- |
| **Dual-Body Combo** | Мейн + Клон, Захват цели, 5 режимов таргета, Спарк с коридорным шагом, 6 режимов Bloodthorn под Hex, 2 режима Blade Mail, 19 нейтралок 7.42 | Main + Clone combo, Capture mode, 5 target modes, corridor-stagger Spark Wraith, 6 Bloodthorn-under-Hex modes, 2 Blade Mail modes, 19 Patch 7.42 neutrals |
| **Auto-Farm & Push** | Волны + лес по TTL с лимитом обхода и разведкой тумана, умный ТП (защита чужих лайнов до 14/22 мин), осада вышек в куполе (клон и манта), деагро, бег параллельно крипам, панель маршрутов | Lane waves + TTL jungle with detour budget & fog camp scout, smart TP (early ally lane protection), Magnetic Field tower siege (Clone & Manta), de-aggro, parallel lane pathing, route drawer |
| **Defense & Runes** | Телохранитель (единый выбор угроз по иконкам), умный двойной купол, Авто-Сейв, Прощальный дар, постоянная память рун, авто-притяжка рун и режим только подсказок | Bodyguard Blocker (unified threat selector), smart Double Field, Auto-Save, Before-Death Gift, persistent rune memory, Auto Rune Pull and guides-only mode |
| **HUD & Updater** | Пресеты Standard / Legit / Rage, стили Жидкое стекло и Аура Арка, реальные клавиши Dota 2, бейджи `ВКЛ/ВЫКЛ`, Панель биндов, HUD клона, коды `AWP2`/`AWP1` и автообновление через 4 зеркала | Standard / Legit / Rage presets, Liquid Glass & Arc Aura styles, real Dota 2 hotkeys, `ON/OFF` inventory badges, Keybinds Panel, live Clone HUD, `AWP2`/`AWP1` share codes and 4-mirror auto-updater |

---

## What's New in v1.1.1 / Что нового в v1.1.1

### Русский
- Исправлена блокировка редактирования всех шести биндов при смене героя и выходе в главное меню. Панель клона и уведомления читают реальные клавиши способностей из Dota 2.
- В панель клавиш добавлен опциональный блок игровых способностей. Упрощено меню с расширенным режимом, переработаны настройки BKB, Blink, Manta, Pike, Lotus и единый выбор перехвата угроз.
- Убран встроенный Авто-Мидас (теперь за Midas отвечает только Umbrella). Обновлены настройки рун: постоянная память замеченных рун и режим только подсказок.
- Исправлено скрытие HUD под меню для панелей, бейджей, уведомлений и таймеров, а также перетаскивание, клики по маршрутам фарма и раздвижение таймеров.
- Добавлены стили HUD и колец Жидкое стекло и Аура Арка, раздельные цвета колец и обновлённые подсказки на русском и английском.
- Исправлены иллюзии Манты после исчезновения клона: ложный обход, возврат к старой точке фарма и управление во время комбо героя. Улучшена совместимость старых профилей.

*Удалённые ключи меню:* `arc_midas_external`, `arc_auto_midas_main`, `arc_auto_midas_clone` (Авто-Мидас удалён) и `arc_vis_rune_fog` (память рун теперь работает постоянно).

### English
- Fixed all six keybinds locking after hero switches or returning to the main menu. The clone panel and alerts now read real Dota 2 ability hotkeys.
- Added an optional Dota 2 ability keys section to the hotkeys panel. Simplified menu with an advanced mode, reworked BKB, Blink, Manta, Pike and Lotus settings, and unified threat blocking.
- Removed built-in Auto Midas (Midas is now managed solely by Umbrella). Reworked rune settings with persistent sighting memory and guides-only mode.
- Fixed hiding HUD under the menu for panels, inventory badges, alerts and timers, along with panel dragging, farm route clicks and overlapping timer separation.
- Added Liquid Glass and Arc Aura styles for HUD and rings, individual ring colors, and updated tooltips in English and Russian.
- Fixed Manta illusions after the clone expires: false detours, returning to old farm spots and orders during hero combos. Improved compatibility with older profiles.

*Removed menu keys:* `arc_midas_external`, `arc_auto_midas_main`, `arc_auto_midas_clone` (Auto Midas removed) and `arc_vis_rune_fog` (rune memory is now always enabled).

---

## Previous: v1.1.0

### Русский
- Настройте призыв клона для разных действий. Для повторного призыва есть отдельный переключатель.
- Улучшены цепочки Hex и Bloodthorn, прерывания и выбор предметов героя и клона.
- Уточнены двойной купол, прогноз Spark и выбор точки для Gleipnir.
- Клон лучше оценивает ТП на фарме. Иллюзии Манты пробуют обойти препятствия и слушаются ручных команд.
- Выбирайте способности для перехвата и способ применения Midas. Уточнена совместная работа с Kill Stealer.
- Обновлены панели, таймеры, метки и показ рун. Переписаны 219 подсказок на русском и английском.

### English
- Control when the clone can be summoned. Repeated summons have a separate switch.
- Improved Hex and Bloodthorn timing, interrupts and item use across the hero and clone.
- Refined double Magnetic Field placement, Spark prediction and Gleipnir targeting.
- The clone plans farming teleports more carefully. Manta illusions try detours and respect manual orders.
- Choose which spells to intercept and how to handle Midas. Improved coordination with Kill Stealer.
- Updated panels, timers, markers and rune guides. Rewrote 219 tooltips in both English and Russian.

---

## Previous: v1.0.1

### Русский
- Фикс срыва Bloodthorn и других 0-cp предметов в режиме Рейдж: шифт-очередь бурста больше не отменяется ранним кастом Tempest Double или скиллов до тика сервера
- Поведение Bloodthorn в массовой драке теперь по умолчанию совпадает с основным режимом (Сразу ради DPS больше не сбрасывается скрыто в Цепочку при 2+ врагах рядом)
- Манекен в Пробе героя больше не засчитывается вторым вражеским героем для режима массовой драки Bloodthorn

### English
- Fixed Bloodthorn and other 0-cp burst items getting cancelled in Rage mode by early Tempest Double / spell casts before the server tick completes
- Bloodthorn Teamfight Behavior now defaults to Same as Main Mode so Instant DPS is no longer silently overridden back to Chain when 2+ enemies are nearby
- Demo Hero Target Dummy is no longer counted as an extra enemy hero for Bloodthorn teamfight detection

---

## Previous: v1.0.0

### Русский
- Полный релиз Better Arc Warden v1.0.0: комбо Мейн+Клон, гибридный Автофарм, Телохранитель, Руны и полный HUD
- Умный пропуск Spark в лейт-АА (Блинк+Блуторн / уровень / минута) с авто-исключением под Гост, Астрал, Эул и добивание
- Гибридный Автофарм и Сплитпуш клона: пачки + ближайший лес по TTL, учет урона Spark по дальникам, ТП, деагро вышек и спарк в вражеский ТП
- Телохранитель (блок хука Pudge, переката Earth Spirit, стрелы Mirana, Hookshot, Sharpshooter), Авто-Мидас, Авто-Сейв, Прощальный дар и Авто-притяжка рун
- Кликабельные бейджи инвентаря (ВКЛ/ВЫКЛ), Панель биндов, 6 слотов клона в HUD, точки и кольца притяжки рун и таймер рун у курсора

### English
- Full Better Arc Warden v1.0.0 release: dual-body combo, hybrid Auto-Farm, Bodyguard Blocker, Runes and full HUD suite
- Smart Late-Game Spark Skip (Blink+Bloodthorn / level / minute) while still firing vs Ethereal, traps, out-of-range and lethal targets
- Hybrid TTL-aware Clone Auto-Farm & Split-Push: lane waves + opportunistic jungle camps, exact ranged-creep Spark math, BoT TP, tower de-aggro and enemy TP Spark watch
- Bodyguard Blocker (Pudge Hook, Earth Spirit Roll, Mirana Arrow, Clockwerk Hookshot, Hoodwink Sharpshooter), Auto-Midas, Auto-Save, Before-Death Gift and Auto Rune Pull
- Clickable 6-slot Inventory Item Badges, Keybinds Panel, live Clone 6-slot HUD icons, Rune Field Helper spots/rings and subtle cursor rune countdown
