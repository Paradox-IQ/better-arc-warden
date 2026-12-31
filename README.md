# Better Arc Warden (`Arc Pro`)

Better Arc Warden (Patch 7.42) for Umbrella Dota 2: 4-tab menu with fully independent Hero & Clone combat setups, hybrid TTL-aware Auto-Farm & Split-Push, Bodyguard Blocker, Auto Rune Pull, animated Umbrella-themed Clone HUD, and built-in auto-updater.

Better Arc Warden (Патч 7.42) для Umbrella (Dota 2): меню на 4 вкладки с полностью раздельными настройками Героя и Клона, гибридный Автофарм и Сплитпуш по TTL, Телохранитель, Авто-притяжка рун, анимированная панель клона с темой Umbrella и встроенное автообновление.

Latest Version: **v1.4.2** (`1097482` bytes, SHA-256 `4BABCF84696E7CA1445C34EA247BC899F48CD229BE0AF2775679ED45163BBBE5`)

---

## Download / Скачать

| Resource | Link |
| --- | --- |
| **Direct Download / Скачать скрипт** | [Better Arc Warden v1.4.2](https://github.com/Paradox-IQ/better-arc-warden/releases/latest/download/arc_pro.lua) |
| **Raw Mirror / Зеркало (Raw)** | [GitHub Raw](https://raw.githubusercontent.com/Paradox-IQ/better-arc-warden/main/arc_pro.lua) |
| **Feature Guide / Описание функций** | [Русский](FEATURES.md) \| [English](FEATURES_EN.md) |
| **Changelog / История обновлений** | [CHANGELOG.md](CHANGELOG.md) |

---

## Quick Start / Быстрый старт

- **Menu / Меню:** `Heroes -> Arc Pro` (4 вкладки: **Герой**, **Клон**, **Панели и метки**, **Конфиги** / **Hero**, **Clone**, **Panels & Markers**, **Configs**)
- **RU:** Обязательно **отключите встроенный скрипт Arc Warden** в Umbrella, чтобы не было конфликтов ордеров.
- **EN:** Make sure to **disable Umbrella's built-in Arc Warden script** to avoid order conflicts.
- **RU:** Встроенный Авто-Мидас удалён: за Midas отвечает исключительно Umbrella. Для фарма задайте режим на вкладке **Клон**.
- **EN:** Built-in Auto Midas has been removed: Midas is managed solely by Umbrella. Configure farming on the **Clone** tab.

> **Config Rollback Warning / Важно про откат конфигов:**
> - **RU:** Новые коды `AWP2` в `v1.2.0` включают все 8 списков (в том числе 3 отдельных списка клона). Релиз `v1.1.1` их не прочитает - **сохраните старые коды профилей на случай отката**.
> - **EN:** New `AWP2` codes in `v1.2.0` include all 8 lists (including 3 separate clone lists). Release `v1.1.1` cannot import them - **save your old profile codes before upgrading if you may need to roll back**.

> **Beta / Публичный тест (v1.4.2):**
> - **RU:** Скрипт всё ещё активно развивается - баги и странное поведение могут встречаться. Пожалуйста, сообщайте о любых проблемах в тему с клипом и логом (`debug.log` после выхода из Dota 2 или лог подробного режима из меню).
> - **EN:** The script is still in active development - bugs and quirks may appear. Please report any issues with a clip and your `debug.log` (captured after closing Dota 2) or the detailed debug log from the menu.

---

## Highlights / Главное

| Module / Модуль | Русский | English |
| --- | --- | --- |
| **4-Tab Menu & Split Combo** | Вкладки Герой / Клон / Панели и метки / Конфиги, полностью раздельные предметы и условия, копирование комбо героя на клона, двойной купол **Сразу / По угрозе** | Hero / Clone / Panels & Markers / Configs tabs, fully independent hero & clone items and conditions, one-click combo copy, double Field **Immediate / On threat** |
| **Auto-Farm & Push** | Приоритет безопасной волны над лесом, сопровождение волны к башне, умный ТП/Blink, сброс агро, попытка фарма двух лагерей (тест в симуляциях) | Safe lane wave priority over jungle, allied wave escort to tower, smart TP/Blink, de-aggro, dual-camp farming attempts (simulation-tested) |
| **Defense & Runes** | Телохранитель (Hook, Roll, Arrow, Sharpshooter; без Hookshot и красных линий), память рун на границе тумана, подбор безопасной руны по пути | Bodyguard Blocker (Hook, Roll, Arrow, Sharpshooter; Hookshot & red lines removed), fog-edge rune memory, safe on-route rune pickup |
| **HUD, Styles & Updater** | Новая анимированная панель клона с темой Umbrella (светлый/тёмный контраст), плашка у курсора, 3 стиля HUD, 13 стилей колец в тумане, `AWP2`/`AWP1` и 4 зеркала | Redesigned animated Clone panel with Umbrella theme sync (light/dark contrast), edge-aware cursor pill, 3 HUD styles, 13 ring styles in fog, `AWP2`/`AWP1` & 4 mirrors |

---

## What's New in v1.4.2 / Что нового в v1.4.2

### Русский
- **Автофарм, память лагерей и двойные кемпы:** усилен приоритет лайновых крипов и подходящих волн перед лесом и ТП (с точной оценкой состава и золота волн), разделена память пустых, невидимых и недоступных лагерей (с проверкой проходимости и сбросом при появлении крипов), доработано подтверждение и повтор Spark при фарме двойных кемпов.
- **Удержание клона в бою и прерванные касты:** клон дольше удерживается в локальной драке и не уходит раньше времени на фарм, отдельная команда клону сбрасывает возврат к старой цели основного комбо, улучшено сохранение цели при кратковременной потере обзора, а прерванные ручным приказом касты корректно освобождают резервы контроля.
- **Bloodthorn, Safe Blink, опасные зоны и инвентарь:** уточнён расчёт добивания Bloodthorn по обновлённому прогнозу входящего урона, безопасный Blink требует быстрого добивания и запаса HP для риска под башней/группой (без шага назад сразу после прыжка), двойной купол не мешает выходу из Static Storm (плюс уточнено добивание в луже Viper с руки и Dagon), исправлены ложные клики по бейджам при перетаскивании предметов, обновлены RU/EN подсказки и расширена отладка (`6014` проверок, `0` предупреждений; в реальном матче ещё не проверялось).

### English
- **Autofarm, Camp Memory & Dual-Camp Pulls:** strengthened lane creep and inbound wave priority over jungle and TP (accurate wave roster and gold checks), separated cleared, unseen, and unreachable camp memory (pathing checks and reset on visible neutrals), and refined Spark order confirmation and retries for dual-camp pulls.
- **Clone Combat Hold & Interrupted Casts:** keeps the clone committed to local fights instead of leaving early to farm, clears return to the previous main combo target on standalone clone commands, retains the target across brief visibility dips, and releases control reserves cleanly after manual cast interrupts.
- **Bloodthorn, Safe Blink, Hazards & Badges:** improved Bloodthorn lethal calculation using updated incoming damage prediction, tightened Safe Blink exceptions under towers or enemy groups to check a quick finish and post-jump HP margin (no immediate kite step back right after blinking), stopped double fields from blocking Static Storm escape (plus refined Viper Nethertoxin attack/Dagon finishing), fixed badge toggles during item drags, updated RU/EN tooltips, and expanded debug tracing (`6014` checks, `0` warnings; live match check still pending).

---

## Previous: v1.4.1

### Русский
- **Убран ложный `РУЧНОЙ` при удержании комбо:** общий приказ мейну и клону (автовыбор призванных / оба выделены) и атака текущей цели комбо больше не ставят ручную паузу на клона при зажатом основном комбо; зажатое комбо клона в режиме **Удержание** тоже не сбивается случайным ПКМ. Ручной отвод только клона, сплит-фокус на другого героя или иллюзию и режимы **Вкл/выкл** и **Смена цели** сохранены.
- **Сброс залипаний и выход из чата/лавки:** статус `РУЧНОЙ` сбрасывается вместе с таймером паузы (старт комбо, фарм, захват, смена цели, смерть/появление клона); бинды скрипта не ставят ложный ручной ввод (кроме стандартных клавиш приказов `A`, `S`, `H`, `M` и кнопок мыши); `capture_wait_up` проверяет физическое удержание клавиш (`Buttons()` + `Input.IsKeyDown`). Добавлена трасса `manual_pause` и защита от не-entity целей (`5402` проверок, `0` предупреждений, аудит `PASS`; живая проверка в Dota 2 ещё требуется).

### English
- **No More False `MANUAL` Pauses During Held Combo:** shared hero+clone orders (Auto Select Summoned Units / both selected) and right-clicking the current combo target no longer pause the clone during held main combo, and stray clicks no longer interrupt held clone combo (Hold mode). Single-clone manual micro, split-focus onto another hero or illusion, and Toggle/Switch modes stay preserved.
- **Stale Status Reset & Post-Chat Fix:** `MANUAL` resets cleanly wherever pause clears or expires (combo start, farm toggle, capture, target switch, clone disappearance/spawn); script binds no longer stamp manual input timestamps (standard `A`, `S`, `H`, `M` and mouse buttons stay preserved); `capture_wait_up` checks physical key state (`Buttons()` + `Input.IsKeyDown`). Added `manual_pause` tracing and non-entity target safety (`5402` checks, `0` warnings, audit `PASS`; live Dota 2 verification is still pending).

---

## Previous: v1.4.0

### Русский
- **Heaven's Halberd и Skypiercer (Патч 7.42):** один общий пункт в списках героя и клона (автоопределение улучшения), метки на обоих слотах инвентаря, защита от Lotus (вкл. по умолчанию с сохранением совместимости старых `AWP2` кодов и 14-битных масок `v1.3.3`), сбитие Linken (выкл. по умолчанию), отзыв с фарм-ТП и последовательный Disarm (клон открывает первым).
- **Silver Edge (`Продлевать истощение`) и Nullifier:** новая опция отдельно для героя и клона - бьют по очереди с учётом fade time, разворота, анимации и полёта снаряда (не тратится второй Silver Edge поверх активного инвиза или летящей тычки партнёра), плюс упреждение полёта для второго Nullifier.
- **Согласованные цепочки контроля и исправления:** ожидание взрыва Bloodthorn/Orchid не рвётся спарком (под Hex, станом и чистым салом), авто-двойной купол уступает 0-cp контролю и сбитию канала, корни Atos/Gleipnir отделены от жёсткого контроля, Abyssal/Nullifier не пропускаются в `hold_first` под BKB; исправлен ряд багов боя, фарма, перехвата Hook в Рейдже, Dagon в луже Viper, подбора рун и UI (`5371` проверок, `0` предупреждений, аудит `PASS`; живая проверка в онлайн-матчах ещё требуется).

### English
- **Heaven's Halberd & Skypiercer (Patch 7.42):** one shared entry in Hero and Clone lists (auto-detecting the upgrade), badges on both inventory slots, Lotus protection (on by default while preserving legacy `AWP2` codes and 14-bit `v1.3.3` masks), Linken breaking (off by default), farm-TP recall, and chained Disarm (clone opens first).
- **Silver Edge (`Chain Break`) & Nullifier:** new toggle separate for Hero and Clone - alternate strikes using fade time, turn, windup, and projectile flight (never wastes a second Silver Edge while the partner is already invisible or has a shot in flight), plus projectile-lead chaining for Nullifier.
- **Control-Chain Sync & Fixes:** Bloodthorn/Orchid burn-pop waiting no longer breaks on Spark cast points (Hex, Stun, and pure silence), auto double Magnetic Field yields to instant CC and channel interrupts, Atos/Gleipnir roots are separated from hard disables, and Abyssal/Nullifier stay active in `hold_first` against BKB; fixed multiple combat, farm, Rage Hook-blocker, Viper pool Dagon, rune, and UI issues (`5371` checks, `0` warnings, audit `PASS`; live online-match verification is still pending).

---

## Previous: v1.3.3

### Русский
- **Bloodthorn и Orchid взрываются в контроле:** в шестерёнку настроек Bloodthorn (отдельно для героя и клона) добавлена опция **Давать взорваться в контроле** (включена по умолчанию). Пока враг в Hex или стане (без корней и Nightmare), скрипт не обновляет активный Bloodthorn/Orchid заранее, давая первому взорваться, а повторный каст выпускает с учётом `impact_time` и входящего пинга, чтобы накрыть цель до конца контроля без окна под BKB и диспел (`5319` проверок, `0` предупреждений, аудит `PASS`; живая проверка в онлайн-матчах ещё требуется).

### English
- **Let Bloodthorn & Orchid Pop in Control:** added **Let Burn Pop in Control** inside the Bloodthorn gear (separate for Hero and Clone, enabled by default). While an enemy is held in Hex or Stun (roots and Nightmare excluded), the script avoids refreshing an active Bloodthorn/Orchid too early so its end damage detonates first, then releases the follow-up cast using `impact_time` and incoming ping to land before control expires without leaving a BKB/dispel gap (`5319` checks, `0` warnings, audit `PASS`; live online-match verification is still pending).

---

## Previous: v1.3.2

### Русский
- **Пинг предметов союзникам (`Alt + ЛКМ` / `Ctrl + Alt + ЛКМ`):** удержание `Alt` больше не расширяет хитбокс индикатора на весь слот и всегда пропускает клик в Dota 2 даже поверх самой метки (Mjollnir, Manta и остальные предметы пингуются без переключения статуса), при этом подсветка и подсказка Blink `КЛОН`/`DBL` при `Alt` скрываются.
- **Достройка второго Magnetic Field под героя:** после ручной установки первого купола бинд двойного купола ставит второй краем прямо под героя, обходя врагов в радиусе `1100` (включая неуязвимого Juggernaut в Omnislash) и сохраняя узкую линзу у края поля. Широкое пересечение корректно удерживает позицию, не вызывает повторный каст и уступает `defend_slash` против Omnislash (`5295` проверок, `0` предупреждений, аудит `PASS`; живая проверка в Dota 2 / Demo Hero ещё требуется).

### English
- **Item Pinging (`Alt + LMB` / `Ctrl + Alt + LMB`):** holding `Alt` no longer expands the badge hitbox to the entire slot and always passes clicks through to Dota 2 even directly over the badge (items like Mjollnir or Manta ping without toggling), suppressing badge hover highlight and the Blink `DBL`/`КЛОН` tooltip while `Alt` is held.
- **Second Magnetic Field Under Hero:** after manually placing Field 1, the double-field bind now places Field 2 with its rim directly under your hero, scanning safe angles away from enemies within `1100` (including invulnerable Omnislashing Juggernaut) while preserving the thin tangent lens near the rim. Wide overlaps hold cleanly without recasting and yield to `defend_slash` during Omnislash (`5295` checks, `0` warnings, audit `PASS`; live Dota 2 / Demo Hero testing is still pending).

---

## Previous: v1.3.1

### Русский
- **Цепочка контроля без окна на пинге:** учитывается полный сетевой пинг (входящий и исходящий) и добавлен ползунок **Запас на пинг (наложение)** (`0..250 ms`, по умолчанию `60 ms`) в шестерёнке **Цепочка контроля**. Перед концом контроля скрипт не начинает долгий каст `Tempest Double`, `Flux`, `Magnetic Field`, `Spark Wraith` или `Fallen Sky`, если у юнита готов следующий `Hex`, `Abyssal`, `Atos`, `Gleipnir`, `Bloodthorn` или `Orchid` (атаки с руки продолжаются, защитный купол от Omnislash/Duel не блокируется).
- **Упреждение Bloodthorn и Orchid:** Bloodthorn в режиме **Цепочка** (и fallback в режимах **Добивание** / **Уклонение** / **Адаптивный**) больше не ждёт полного окончания Hex, а уступает готовому Hex партнёра с реальной проверкой доступности. Расширены резервы `cc_reserve_until` и `sil_reserve_until` на высоком пинге, сохранены `bt_teamfight == 2` и поведение при выключенной **Цепочке контроля** (`5265` проверок, `0` предупреждений, аудит `PASS`; живая проверка в онлайн-матчах ещё требуется).

### English
- **Zero-Gap Disable Chaining on Online Ping:** accounts for full round-trip latency (incoming and outgoing) and adds an **Early Overlap** slider (`0..250 ms`, default `60 ms`) inside the **Chain disables** gear. Holds `Tempest Double`, `Flux`, `Magnetic Field`, `Spark Wraith`, and `Fallen Sky` right before a disable expires when a ready `Hex`, `Abyssal`, `Atos`, `Gleipnir`, `Bloodthorn`, or `Orchid` is ready to chain (right-clicks continue, defensive Omnislash/Duel field is unaffected).
- **Bloodthorn & Orchid Pre-Cast Timing:** Bloodthorn in **Chain** mode (and **Lethal** / **Evasion** / **Adaptive** fallbacks) no longer waits for Hex to expire completely, while deferring to a partner's usable Hex when available. Extended `cc_reserve_until` and `sil_reserve_until` on high latency, preserving `bt_teamfight == 2` and disabled-chain behavior (`5265` checks, `0` warnings, audit `PASS`; live online-match verification is still pending).

---

## Previous: v1.3.0

### Русский
- **Spark Wraith и тычки по всей дальности атаки:** проверка боя расширена с ближней зоны на всю дистанцию атаки. Учитываются окно попаданий по убегающей и хексованной цели (без ложной фиксации `hold_t` по хексу), время полёта снаряда и физические/универсальные барьеры до `attack_finish`, устраняя лишние траты Spark при добивании с руки. Эвристика давления `e.attacking` оставлена вблизи (`<= 350`), добивания, замедление убегающего врага, Ethereal, разоружение и Blade Mail сохранены.
- **Бейдж Blink `КЛОН` / `DBL` на инвентаре героя:** в режиме **Только клон** у героя отображается подпись `КЛОН` (`DBL` на английском) с мягкой подсветкой, защитой узких слотов и подсказкой при наведении (с проверкой живого `Alt`). Слот клона остаётся `ON`, порядок списков и конфиги не изменены (`5225` проверок, `0` предупреждений; проверено в Demo Hero и по `debug.log` без ошибок от скрипта, полная проверка в реальных матчах ещё требуется).

### English
- **Full-Range Spark Wraith vs Right-Click DPS:** expanded combat evaluation across the full attack range. Accounts for the attack window on escaping and hexed targets (excluding `hex_rem` from `hold_t`), projectile flight time, and physical/universal barriers before `attack_finish` so lethal targets are finished with right-clicks instead of wasting Spark. Close-pressure `e.attacking` stays within `350`, and lethal finishes, chase slow, Ethereal, disarm, and Blade Mail handling remain preserved.
- **Hero Blink `DBL` / `КЛОН` Inventory Badge:** when set to **Clone Only**, the hero's Blink slot shows `DBL` (`КЛОН` in Russian) with soft tinting, narrow-slot clamping, and a hover hint honoring live `Alt`. The clone's slot stays `ON`, and saved config lists are unchanged (`5225` checks, `0` warnings; verified in Demo Hero with `0` script errors in `debug.log`, full live-match testing is still pending).

---

## Previous: v1.2.11

### Русский
- **Защита от Omnislash и Swift Slash:** разделены текущее прикрытие и точка подхода, убрана зависимость от порядка куполов, добавлена проверка остатка жизни поля и оси прыжка, герой в руте или без **Оставаться в куполе** больше не пропускает собственный Magnetic Field снаружи старого поля.
- **Клон и удержание комбо:** исправлена защита клона рядом с двойным куполом живого героя, устранен лишний расход двойного купола при удержании комбо на неизвестной цели (по сетевым координатам), а живой клон прикрывает героя при сайленсе, стане, нехватке маны или отказе приказа (автопризыв не расширен).
- **Отмена фарм-ТП клона:** учитываются талант дальности Flux, сбитие Linken, запрет Flux по союзным крипам и готовые боевые предметы клона, защита ручного ТП сохранена.
- **Точечные исправления и диагностика:** привязка нажатий `DOWN -> UP` на карточке обновлений, подтверждение кликов по бейджам на `KEY_UP` с проверками `popup` и `Alt`, учёт разворота Spark Wraith по TP/BKB, статус `BLOCK` только после движения, выход из зависшего двойного лагеря, подсказка Blink на фарме, разделитель матчей в логе и новые трассы (`5196` проверок, `0` предупреждений; проверено в Demo Hero, матчи ещё впереди).

### English
- **Omnislash & Swift Slash Defense:** separated current cover from reachable edge goals, removed field-order bias, validated field lifetime and jump axis, and stopped skipping fresh Magnetic Field when standing outside while rooted or with **Stay in field** off.
- **Clone & Held Combo:** fixed clone defense outside a living hero's double field, prevented spending double Field while holding combo on ambiguous clone slashes (consistent net-origin check), and allowed a living clone to cover main under silence, stun, low mana, or rejected cast orders without expanding auto-summon.
- **Clone Farm-TP Cancellation:** synced with real combat casting (Flux talent range, Linken rules, muted Flux check, and ready clone combat items) while keeping manual TP protection.
- **Targeted Fixes & Diagnostics:** update card `DOWN -> UP` binding, inventory badge `KEY_UP` confirmation with popup/Alt guards, Spark Wraith turn-time for TP/BKB, Blocker `BLOCK` status on actual movement, stuck double-camp exit, farm Blink tooltip, debug buffer match separator, and extra traces (`5196` checks, `0` warnings; checked in Demo Hero, live-match testing pending).

---

## Previous: v1.2.10

### Русский
- **Защита от Omnislash и Swift Slash:** при недоступности двойного купола Арк ставит одиночный Magnetic Field перпендикулярно прыжкам Juggernaut и автоматически удерживается на его границе (при включённой опции **Оставаться в куполе**), временно блокируя лишние перемещения, Blink, Pike, Fallen Sky и Flicker.
- **Приоритет двойного купола:** при живом клоне и готовности обоих куполов пара по-прежнему ставится первой; ручные команды мейну важнее.
- **Страховка клоном и опциональный призыв:** добавлена помощь куполом клона и новая опция **Призыв против Omnislash** (выключена по умолчанию, режим **По правилам**).
- **Точность и диагностика:** определение цели по `GetNetOrigin` и `m_hTarget`, обновлённые RU/EN подсказки и лог `omni_field` (`5139` проверок, `0` предупреждений, `704` ключа; в реальной игре пока не проверено).

### English
- **Omnislash & Swift Slash Defense:** when double Field is unavailable, Arc places a single Magnetic Field perpendicular to Juggernaut's jumps and automatically holds the safe edge (with **Stay in field** enabled), temporarily blocking extra movement, Blink, Pike, Fallen Sky, and Flicker.
- **Double Field Priority:** with a living clone and both fields ready, the pair still takes precedence; manual main hero orders keep priority.
- **Clone Backup & Optional Summon:** added clone field backup and a new **Summon for Omnislash** toggle (off by default, requires **Custom** mode).
- **Detection & Diagnostics:** target detection via `GetNetOrigin` and `m_hTarget`, updated English/Russian tooltips, and `omni_field` logging (`5139` checks, `0` warnings, `704` keys; live-match testing is still pending).

---

## Previous: v1.2.9

### Русский
- **Призыв клона и сохранение цели:** исправлены задержки клона после призыва в автокомбо и потеря цели при отпускании клавиши комбо - клон наследует цель активного комбо (по таймеру продолжения комбо) и сразу вступает в бой.
- **Устранены конфликты комбо и автофарма:** клон не улетает на ТП в локальной драке, помогает спарком на дистанции во время фарма, быстрее подключается к ближнему бою и не сбрасывает переключатель фарма после комбо клона.
- **Жизненный цикл и поиск клона:** защита от ложных сбросов при кратковременном пропадании клона и оптимизация поиска через кэш и корректную проверку кулдауна ульты.
- **Spark Wraith и два спарка:** улучшены предикт при смене направления и расстановка двух Spark (второй выносится вперед с проверкой проходимости и защитой от дубликатов).
- **Переключатель, подсказки и диагностика:** унифицировано переключение фарма с панели и по клавише, уточнены RU/EN подсказки упреждения Spark и добавлены метки `spawn` / `spawn_cast` в лог решений (`4876` проверок, `0` предупреждений; в реальном матче ещё не проверялось).

### English
- **Clone Summon & Target Retention:** fixed post-summon clone delays in auto-combo and target loss when releasing the hero combo key - the clone inherits the combo target (for the continue-combo duration) and engages immediately.
- **Combo vs. Auto-Farm Conflicts:** skips farm TP during local fights, supports ranged Spark assist while farming, joins nearby engagements more reliably, and avoids resetting farm toggle state after exiting clone combo.
- **Clone Lifecycle & Lookup:** added transient disappearance guards preventing false resets, and optimized clone lookup using cached refs and valid cooldown checks.
- **Spark Wraith & Dual Placement:** improved prediction after target direction changes and two-Spark placement (second Spark spreads forward with walkability and duplicate-prediction guards).
- **Toggle, Tooltips & Diagnostics:** unified farm toggling between panel click and hotkey, refined English/Russian Spark lead tooltips, and added `spawn` / `spawn_cast` logging (`4876` checks, `0` warnings; live-match testing is still pending).

---

## Previous: v1.2.8

### Русский
- **Устранение микрофризов в рендере и UI:** кэш всех 6 валидных Panorama-панелей инвентаря с обновлением границ без повторного обхода дерева, кэш виджетов `Menu.Find` в панели биндов с живым откликом и удаление `World.GetGroundZ` из отрисовки и памяти рун.
- **Снижена нагрузка в колбэках и автофарме:** ранние выходы до FFI в `OnParticleCreate`, `OnModifierCreate`, `OnUnitAnimation` и `OnProjectile`, а также локальный `NPCs.InRadius` вместо полного обхода крипов в `farm_pick_macro_goal`.
- **Переработан предикт Spark Wraith под радиус `375`:** убрано принудительное переупреждение, добавлены оптимальный задний запас (до `750-800` MS), якорный трекинг прямой, сжатие зигзага, изолированное смещение на коротких паузах каста (до `0.55с`, без утечки в туман и с мгновенным сбросом при Blink) и более широкий разнос пары герой/клон.
- **Профилировщик пиков:** добавлен опциональный `[Arc Pro][PERF]` (порог `30` мс при включённом логе решений); офлайн-проверка пройдена (`4689` проверок Lua 5.4, `0` предупреждений), живая проверка в матчах ещё требуется.

### English
- **Micro-freeze reduction in rendering and UI:** cached all 6 valid Panorama inventory panels with bounds refresh and no tree traversal, cached `Menu.Find` widgets in the keybinds panel with live toggle support, and removed `World.GetGroundZ` from draw loops and rune memory.
- **Lower overhead in callbacks and autofarm:** early exits before FFI calls in `OnParticleCreate`, `OnModifierCreate`, `OnUnitAnimation`, and `OnProjectile`, plus local `NPCs.InRadius` instead of full-map creep scans in `farm_pick_macro_goal`.
- **Reworked Spark Wraith prediction for its `375` radius:** removed forced over-leading, added optimal back-margin geometry (up to `750-800` MS), anchor-direction tracking, zigzag compression, isolated brief cast-pause bias (up to `0.55s`, zero fog leak, instant clear on Blink), and wider hero/clone stagger.
- **Spike profiler:** added an opt-in `[Arc Pro][PERF]` logger (`30` ms threshold when Combat Decisions logging is enabled); offline checks passed (`4689` Lua 5.4 checks, `0` warnings), live-match testing is still pending.

---

## Previous: v1.2.7

### Русский
- **Клавиша автофарма в режиме `Автофарм`:** полноценно включает и выключает сплитпуш при `Поведение без цели = Автофарм`, синхронизируется с паузой и сразу останавливает текущий фарм/авто-ТП клона.
- **Индикатор автофарма до призыва:** на верхней панели клона видно состояние `Фарм вкл` / `Фарм выкл` / `Нет клона` / `ВРУЧНУЮ` при нажатии клавиши или клике.
- **Сброс после смерти клона:** новая опция в шестерёнке клавиши фарма (выключена по умолчанию), чтобы следующий клон не уходил фармить сам.
- **Плашка над клоном:** компактный индикатор **Режим и таймер над клоном** (включён по умолчанию, без `Render.Blur`) во всех состояниях с красным выделением последних `3с` и портретом/значком сверху.

### English
- **Auto-farm hotkey in `Auto-farm` idle mode:** properly toggles split-push on and off when `Idle Behavior` is `Auto-farm`, syncing pause state and immediately stopping active farming or the clone's own farm TP.
- **Pre-spawn auto-farm indicator:** the Clone panel shows `Farm on` / `Farm off` / `No clone` / `MANUAL` before spawning on hotkey press or click.
- **Reset on Clone Death:** optional toggle in the Activation Key gear (off by default) so the next clone does not automatically run off to farm.
- **Overhead badge above the clone:** compact **Show Mode and Timer** pill (on by default, no `Render.Blur`) across every state, highlighting the final `3s`, with the portrait or farm icon stacked above it.

---

## Previous: v1.2.6

### Русский
- **Оптимизация FPS и устранение статтеров:** убран лишний полноэкранный блюр с маленькой плашки у курсора, добавлен двухуровневый кэш замеров текста, отсечение мировых колец по камере, `10 Гц` кэш проверок Panorama и оптимизации `OnUpdate` (`4653` проверки Lua 5.4, `0` предупреждений).

### English
- **FPS & Stutter Optimization:** removed full-screen blur from the small cursor pill, split text measurement caching into two tiers, added camera frustum culling for world rings, `10 Hz` Panorama visibility caching, and `OnUpdate` optimizations (`4653` Lua 5.4 checks, `0` warnings).

---

## Previous: v1.2.3

### Русский
- **Приоритет комбо над автофармом:** клон не уходит фармить посреди драки, умеет отменять свой авто-ТП ради видимой цели комбо и не срывается обратно при короткой потере цели, сохраняя дальний сплитпуш и ручные команды.
- **Предикт Spark Wraith:** уменьшено переупреждение на остановках и резких разворотах, учтены остаток рута и время разворота кастера, переработано распределение спарков, ограничен обход крипов, вражеские герои больше не считаются крипами.
- **Приоритет тычек с руки:** вблизи учтены скорость атаки, физ. урон, броня, уклонение и задержка Spark; добавлена защита замаха, добивание с руки, оценка DPS при нулевых порогах и сохранена магия против Ethereal/разоружения.
- **Двойной Magnetic Field:** улучшена оценка угрозы от нескольких ближних атакующих одновременно (включая клонов Meepo) с учетом их суммарного физ. урона и настроек минимального числа врагов.
- **Стабильность автофарма:** устранены метания клона между лесом и линией и добавлена короткая память направления к последнему видимому нейтралу в тумане без блокировки смены маршрута.
- **Диагностика:** расширено логирование для Spark Wraith, двойных куполов, приоритета комбо и отмены авто-ТП; обновлены RU/EN подсказки. Пройдены офлайн-проверки (4548 проверок, 864 комбинации движения Spark, 0 предупреждений); полная проверка в реальных матчах еще не проводилась.

### English
- **Combo priority over Auto-Farm:** clone stays in fights instead of leaving to farm, can cancel its own auto-farm TP for a visible combo target, and avoids returning on brief target loss while keeping distant split-push and manual orders.
- **Spark Wraith prediction:** reduced over-leading on stops and sharp turns, factored remaining root and caster turn time, reworked hero/clone Spark spread, capped creep-avoidance offset, and stopped treating enemy heroes as creeps.
- **Physical attack priority:** close-range logic factors attack speed, physical damage, armor, evasion, and Spark delay; added attack windup protection, right-click finishing, zero-threshold DPS evaluation, and kept magic vs Ethereal/disarm.
- **Double Magnetic Field:** improved threat check against multiple simultaneous melee attackers (including Meepo clones) using combined physical damage while keeping minimum enemy count settings.
- **Auto-Farm stability:** reduced ping-ponging between jungle camps and lanes and added short-term direction memory toward the last seen neutral creep in fog without blocking higher-priority route switches.
- **Diagnostics:** expanded debug logging for Spark Wraith, double fields, combo priority, and auto-TP cancel; updated RU/EN tooltips. Offline checks passed (4548 checks, 864 Spark motion combinations, 0 warnings); full live-match testing has not been completed yet.

---

## Previous: v1.2.2

### Русский
- Добавлен режим комбо клона **Переключать цель** (первый захват у курсора, затем ближайший видимый враг; старые бинды сохранены). Убран дубль **Призывать клона** (`arc_td_main`) - за призыв отвечает значок Tempest Double.
- Исправлен преждевременный Spark перед связкой Blink и Hex у героя и клона. Доработан телохранитель и перехват Meat Hook; убраны Hookshot и красные индикаторы траекторий.
- Переработаны приоритеты автофарма: ближайшая безопасная волна выше леса, ограничены дальние переходы пешком между линиями, добавлено сопровождение своей волны к башне.
- Улучшены ТП, Blink, сброс агро башни, размещение Magnetic Field и использование последних секунд клона. Добавлена попытка одновременного фарма двух лагерей через атаку и Spark (проверено в симуляциях, гарантированная зачистка не обещается).
- Исправлена память рун на границе обзора и добавлен подбор безопасной руны по пути без лишней траты Magnetic Field.
- Разделены статусы **Фарм**, **Сплитпуш** и **Пуш** на панели клона и у курсора, расширена диагностика автофарма.

### English
- Added **Switch Target** clone combo mode (initial lock near cursor, then nearest visible enemy; old binds preserved). Removed duplicate **Summon Clone** toggle (`arc_td_main`) - Tempest Double icon in abilities now controls it.
- Fixed premature Spark Wraith before Blink into Hex for both hero and clone. Improved Bodyguard and Meat Hook interception; removed Hookshot and red trajectory markers.
- Reworked autofarm priorities: nearest safe lane wave beats jungle, restricted pointless long walks between lanes, and added escorting allied waves to towers.
- Improved TP, Blink, tower de-aggro, Magnetic Field placement and late-lifetime clone decisions. Added dual-camp farming attempts using attacks on the near camp and Spark on the far camp (simulation-tested; clearing both camps is not guaranteed).
- Fixed rune sighting memory at the fog-of-war edge and added safe on-route rune pickup without unnecessarily spending Magnetic Field.
- Separated **Farming**, **Split push** and **Push** statuses on the clone panel and cursor pill, and expanded autofarm diagnostics.

---

## Previous: v1.2.1

### Русский
- Полностью обновлён HUD по доработанному дизайну **flatixxx**: обновлённая панель клона (`224x91` px, `224x77` px без клона), шрифты, иконки, размеры предметов, отступы и выравнивание.
- Доработаны плавные анимации, раскрытие маршрута фарма (`+46` px), динамическое изменение размеров панелей и синхронизация с цветовой темой Umbrella (включая контраст таймеров на светлой теме).
- Обновлены индикаторы над клоном (портрет цели в бою, синий значок при фарме и пуше) и плашка возле курсора (режим **Иконка и время** теперь относится только к ней).
- Улучшено отображение перезарядок и зарядов предметов, включая две зелёные точки зарядов Midas (только отображение), и убраны лишние элементы при отсутствии клона.
- Исправлен скачок таймера оставшегося времени жизни клона при временной потере данных модификатора и пропуск первого хука Pudge при устаревшем списке противников.
- Полная совместимость конфигов, пресетов и ключей меню с `v1.2.0` сохранена; уточнены подсказки и добавлена иконка отступа над HP.

### English
- Updated the HUD with **flatixxx**'s refined design: refreshed clone panel (`224x91` px, `224x77` px without clone), fonts, icons, item sizes, spacing and alignment.
- Polished smooth animations, farm route drawer (`+46` px), dynamic panel sizing and Umbrella theme color sync (including contrast backing for item timers on light themes).
- Updated clone world indicators (combat target portrait in fights, blue icon during farm and push) and the cursor info pill (**Icon and time** now applies only to the cursor pill).
- Improved item cooldown and charge display, including two green charge dots for Midas (display only), and removed redundant UI elements when no clone is active.
- Fixed clone remaining-lifetime timer jumps when modifier data is briefly missed and fixed missing Pudge's first Meat Hook when the enemy roster cache is stale.
- Full config, preset and menu compatibility with `v1.2.0` is preserved; refined tooltips and added an icon for the HP-bar offset slider.

---

## Previous: v1.2.0

### Русский
- Меню переработано в 4 вкладки (Герой, Клон, Панели и метки, Конфиги) с полностью раздельными настройками героя и клона, кнопкой копирования комбо и миграцией старых профилей.
- Переработан двойной купол (режимы Сразу и По угрозе), обновлены профили Legit, Standard и Rage, исправлен порядок Hex и Orchid на общей цели. Старые коды AWP2 сохраняйте для отката.
- Новый дизайн панели клона: компактные HP/MP, слоты с правильными пропорциями, раздельные заряды и КД, плавные анимации раскрытия маршрута и полная синхронизация с темой Umbrella.
- Обновлены статус над клоном (портрет цели, индикатор фарма и фикс таймера на 24с), плашка у курсора с адаптацией к краям экрана и единая отрисовка 13 стилей колец в тумане.
- Доработана панель клавиш (режим удержания Last Hit Helper), убраны боковые уведомления, фильтр условий, устаревший щит отражения (Mirror Shield) и лишние стили (**Жидкое стекло**, **Аура Арка**); напоминания о рунах богатства выключены по умолчанию.
- Отдельная благодарность **flatixxx** за доработку визуалов и помощь в тестировании обновления.

*Удалённые/перенесённые элементы меню:* `arc_td_notify`, `arc_item_view`, `arc_guard_mirror`, `arc_farm_tools`, `arc_hud_toasts`, `arc_gear_toast`, `arc_toast_scale`, `arc_rune_card`.

### English
- Rebuilt the menu into 4 tabs (Hero, Clone, Panels & Markers, Configs) with fully independent hero and clone settings, combo copy button and automatic migration of older profiles.
- Reworked double Magnetic Field (Immediate and On Threat modes), updated Legit, Standard and Rage presets, and fixed Hex/Orchid ordering on a shared target. Keep old AWP2 codes for rollback.
- Redesigned the clone panel with compact HP/MP bars, proper item proportions, separated charges and cooldowns, smooth route animations and automatic Umbrella theme sync with light/dark contrast.
- Updated clone world status (target portrait, farm badge and 24s lifetime timer fix), smooth edge-aware cursor pill and unified 13-style ring rendering in fog of war.
- Improved the hotkeys panel (Last Hit Helper hold mode), removed side toasts, item filter, retired Mirror Shield and deprecated styles (**Liquid Glass**, **Arc Aura**), and disabled Bounty reminders by default.
- Special thanks to **flatixxx** for working on the visuals and helping test this release.

*Removed/moved menu entries:* `arc_td_notify`, `arc_item_view`, `arc_guard_mirror`, `arc_farm_tools`, `arc_hud_toasts`, `arc_gear_toast`, `arc_toast_scale`, `arc_rune_card`.

---

## Previous: v1.1.1

### Русский
- Исправлена блокировка редактирования всех шести биндов при смене героя и выходе в главное меню. Панель клона и уведомления читают реальные клавиши способностей из Dota 2.
- В панель клавиш добавлен опциональный блок игровых способностей. Упрощено меню с расширенным режимом, переработаны настройки BKB, Blink, Manta, Pike, Lotus и единый выбор перехвата угроз.
- Убран встроенный Авто-Мидас (теперь за Midas отвечает только Umbrella). Обновлены настройки рун: постоянная память замеченных рун и режим только подсказок.
- Исправлено скрытие HUD под меню для панелей, бейджей, уведомлений и таймеров, а также перетаскивание, клики по маршрутам фарма и раздвижение таймеров.
- Добавлены стили HUD и колец Жидкое стекло и Аура Арка, раздельные цвета колец и обновлённые подсказки на русском и английском.
- Исправлены иллюзии Манты после исчезновения клона: ложный обход, возврат к старой точке фарма и управление во время комбо героя. Улучшена совместимость старых профилей.

### English
- Fixed all six keybinds locking after hero switches or returning to the main menu. The clone panel and alerts now read real Dota 2 ability hotkeys.
- Added an optional Dota 2 ability keys section to the hotkeys panel. Simplified menu with an advanced mode, reworked BKB, Blink, Manta, Pike and Lotus settings, and unified threat blocking.
- Removed built-in Auto Midas (Midas is now managed solely by Umbrella). Reworked rune settings with persistent sighting memory and guides-only mode.
- Fixed hiding HUD under the menu for panels, inventory badges, alerts and timers, along with panel dragging, farm route clicks and overlapping timer separation.
- Added Liquid Glass and Arc Aura styles for HUD and rings, individual ring colors, and updated tooltips in English and Russian.
- Fixed Manta illusions after the clone expires: false detours, returning to old farm spots and orders during hero combos. Improved compatibility with older profiles.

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
