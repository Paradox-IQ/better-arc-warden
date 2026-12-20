# Better Arc Warden (`Arc Pro`)

Better Arc Warden (Patch 7.42) for Umbrella Dota 2: dual-body Main + Clone combo, hybrid TTL-aware Auto-Farm & Split-Push, Bodyguard Blocker, Auto Rune Pull, customizable HUD, and built-in auto-updater.

Better Arc Warden (Патч 7.42) для Umbrella (Dota 2): комбо Мейн + Клон, гибридный Автофарм и Сплитпуш по TTL, Телохранитель, Авто-притяжка рун, настраиваемый HUD и встроенное автообновление.

Latest Version: **v1.1.0** (`799498` bytes, SHA-256 `74E2AE604F45C4539F69F09B2AF7D5F7D3B12065A64BEAAADE874DAF945B3AE6`)

---

## Download / Скачать

| Resource | Link |
| --- | --- |
| **Direct Download / Скачать скрипт** | [Better Arc Warden v1.1.0](https://github.com/Paradox-IQ/better-arc-warden/releases/latest/download/arc_pro.lua) |
| **Raw Mirror / Зеркало (Raw)** | [GitHub Raw](https://raw.githubusercontent.com/Paradox-IQ/better-arc-warden/main/arc_pro.lua) |
| **Feature Guide / Описание функций** | [Русский](FEATURES.md) \| [English](FEATURES_EN.md) |
| **Changelog / История обновлений** | [CHANGELOG.md](CHANGELOG.md) |

---

## Quick Start / Быстрый старт

- **Menu / Меню:** `Heroes -> Arc Pro`
- **RU:** Обязательно **отключите встроенный скрипт Arc Warden** в Umbrella, чтобы не было конфликтов ордеров.
- **EN:** Make sure to **disable Umbrella's built-in Arc Warden script** to avoid order conflicts.

- Для автоматического старта на фарм выберите **Поведение клона -> Автофарм**. В режиме "Сопровождать" клон остаётся у героя. Если оставляете Midas модулю Umbrella, включите **Только внешний Мидас**.
- For automatic farming, select **Clone Idle Behavior -> Auto Push and Farm**. Escort keeps the clone nearby. If Umbrella handles Midas, turn on **Use external Midas only**.

> **Beta / Публичный тест (v1.1.0):**
> - **RU:** Скрипт всё ещё активно развивается - баги и странное поведение могут встречаться. Пожалуйста, сообщайте о любых проблемах в тему с клипом и логом (`debug.log` после выхода из Dota 2 или лог подробного режима из меню).
> - **EN:** The script is still in active development - bugs and quirks may appear. Please report any issues with a clip and your `debug.log` (captured after closing Dota 2) or the detailed debug log from the menu.

---

## Highlights / Главное

| Module / Модуль | Русский | English |
| --- | --- | --- |
| **Dual-Body Combo** | Мейн + Клон, Захват цели, 5 режимов таргета, Спарк с коридорным шагом, 6 режимов Bloodthorn под Hex, 2 режима Blade Mail, 19 нейтралок 7.42 | Main + Clone combo, Capture mode, 5 target modes, corridor-stagger Spark Wraith, 6 Bloodthorn-under-Hex modes, 2 Blade Mail modes, 19 Patch 7.42 neutrals |
| **Auto-Farm & Push** | Волны + лес по TTL с лимитом обхода и разведкой тумана, умный ТП (защита чужих лайнов до 14/22 мин), осада вышек в куполе (клон и манта), деагро, бег параллельно крипам, панель маршрутов | Lane waves + TTL jungle with detour budget & fog camp scout, smart TP (early ally lane protection), Magnetic Field tower siege (Clone & Manta), de-aggro, parallel lane pathing, route drawer |
| **Defense & Runes** | Телохранитель (Hook, Roll, Arrow, Hookshot, Sharpshooter), умный двойной купол, Авто-Сейв, Прощальный дар, Авто-Мидас, авто-притяжка рун с синхронизацией полей и кликабельными точками | Bodyguard Blocker (Hook, Roll, Arrow, Hookshot, Sharpshooter), smart Double Field, Auto-Save, Before-Death Gift, Auto-Midas, Auto Rune Pull with double-field sync & clickable spots |
| **HUD & Updater** | Пресеты Standard / Legit / Rage, кликабельные бейджи `ВКЛ/ВЫКЛ` на 6 слотах, Панель биндов, HUD клона, коды конфигов и автообновление через 4 зеркала | Standard / Legit / Rage presets, clickable 6-slot `ON/OFF` inventory badges, Keybinds Panel, live Clone HUD, config share codes and 4-mirror auto-updater |

---

## What's New in v1.1.0 / Что нового в v1.1.0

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
