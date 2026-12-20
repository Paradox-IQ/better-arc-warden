# Changelog / История обновлений

## v1.1.1

### Русский
- **Бинды и реальные клавиши способностей:** исправлена блокировка редактирования всех шести клавиш Arc Pro при смене героя и выходе в главное меню (в Binds Island клавиши по-прежнему видны только на Arc Warden). `H.spell_key` читает реальные назначения из Dota 2 через `Ability.GetKeybind` с кэшем 0,25 с: панель клона, уведомления о призыве и запасные подписи таймеров используют актуальные клавиши независимо от дополнительного списка. В панель клавиш добавлен опциональный блок игровых способностей (`Настройки панели -> Панель клавиш -> шестерёнка -> Клавиши способностей`, по умолчанию выключен).
- **Упрощённое меню и предметы:** по умолчанию Spark перенесён в "Комбо" (для двойного Magnetic Field оставлена отдельная группа), а "Для фарма" показывает семь значков в одном списке. Режим "Расширенное меню" (`Основные настройки -> Комбо -> Включить -> шестерёнка -> Расширенное меню`) возвращает раздельные ряды фарма, фильтр, раскрытие сетки и "Расставить панели" с X/Y. В тактике предметов BKB и Blink получили отдельные шестерёнки (далее Pike, Manta, Satanic, Harpoon и Lotus в конце); настройки Blink клона или отключённый Blink не расширяют дальность входа героя. Убраны дублирующиеся настройки перехвата снарядов клоном (единый выбор угроз по иконкам).
- **Удалён встроенный Авто-Мидас:** Midas полностью убран у героя и клона, включая фарм и метку слота. Теперь за Midas отвечает исключительно Umbrella. Старые значения переносятся, в профилях `AWP2` позиция Мидаса зарезервирована для совместимости.
- **Руны:** память уже замеченных рун работает постоянно. Переработаны настройки радиуса, значков, таймеров, подсказок и визуализации; в разделе "Авто-использование -> Действия с рунами -> Только подсказки" можно временно отключить автодействия с сохранением настроек.
- **HUD, клики и новые стили:** переключатель "Скрывать HUD под меню" получил приоритет над "Расставить панели" и скрывает панели, статус над клоном, бейджи инвентаря, уведомления и таймер у курсора (блокируя клики по скрытым элементам, метки на карте остаются видны). Исправлены перетаскивание панелей вне окна меню, клики по маршруту фарма, положение значков, обработка мыши и раздвижение накладывающихся таймеров без соединительных линий. Добавлены стили HUD и колец "Жидкое стекло" и "Аура Арка" (убраны префиксы Dota), раздельные цвета колец Spark, купола, рун и цели, а также обновлённые подсказки RU/EN.
- **Иллюзии Manta и диагностика:** исправлено поведение иллюзий после исчезновения клона (ссылка на последнего владельца при позднем обнаружении, управление свободными копиями во время комбо героя и даже при смерти обоих владельцев, пересмотр старой точки фарма, отбрасывание дальних целей позади по линии, проверка атаки до обхода, преимущество текущей цели 120 единиц и сброс устаревшей оценки застревания после атаки). В строках журнала `MANTA` добавлены `td=0`/`td=1` и `iatk`.
- **Совместимость и намеренно удалённые ключи меню:** старые параметры Spark (`mig_spark_menu`), списки фарма и ограничения угроз (`H.migrate_controls`, `H.migrate_threats`) переносятся автоматически; улучшена совместимость старых профилей. Ключи меню `arc_midas_external`, `arc_auto_midas_main`, `arc_auto_midas_clone` и `arc_vis_rune_fog` намеренно удалены (встроенный Авто-Мидас убран, а память рун теперь работает постоянно).

### English
- **Keybinds & Real Ability Hotkeys:** fixed all six Arc Pro keybinds locking after switching heroes or returning to the main menu (Binds Island still shows them only on Arc Warden). `H.spell_key` reads real Dota 2 assignments via `Ability.GetKeybind` (0.25s cache), so the clone panel, summon alerts and fallback timer labels reflect actual bindings regardless of the optional list. Added an optional Dota 2 abilities block inside the hotkeys panel (`Panel Settings -> Hotkeys -> gear -> Dota ability keys`, off by default).
- **Simplified Menu & Items:** by default, Spark sits under Combo (double Magnetic Field keeps its own group) and Farm tools shows seven icons in one list. **Advanced menu** (`Main Settings -> Combo -> Enable -> gear -> Advanced menu`) restores separate farm rows, the category filter, the expanded combat grid and Arrange HUD with X/Y sliders. BKB and Blink now have their own gears (followed by Pike, Manta, Satanic, Harpoon and Lotus at the end); clone Blink settings or a disabled Blink do not extend hero engage range. Duplicate clone projectile interceptor toggles were removed in favor of unified icon selection.
- **Removed Built-in Auto Midas:** built-in Midas logic is completely removed for both hero and clone, including farming and the slot badge. Midas is now handled solely by Umbrella. Legacy selections migrate cleanly and `AWP2` profiles reserve the old Midas slot for compatibility.
- **Runes:** sighting memory for spotted runes is always enabled. Reworked rune radius, icons, timers, tooltips and visualization; **Auto-use -> Rune actions -> Guides only** temporarily disables automatic rune actions while preserving your choices.
- **HUD, Input & New Styles:** **Hide HUD under menu** takes priority over Arrange HUD and hides panels, clone status, inventory badges, alerts and the cursor timer (blocking clicks on hidden elements while keeping map markers visible). Fixed dragging outside the menu, farm route clicks, icon alignment, mouse event handling and overlapping timer separation without connector lines. Added **Liquid Glass** and **Arc Aura** styles for HUD and rings (Dota prefixes removed), individual colors for Spark, Field, rune and target rings, and updated RU/EN tooltips.
- **Manta Illusions & Diagnostics:** fixed illusion behavior after clone expiry (remembering the last clone owner on late detection, keeping free copies active during hero combos and even after both owners die, reconsidering old farm points, skipping distant targets behind the lane, checking attack range before detours, giving the current target a 120-unit bonus and clearing stale stall timers after an attack). `MANTA` log entries now include `td=0`/`td=1` and `iatk`.
- **Compatibility & Removed Menu Keys:** legacy Spark options (`mig_spark_menu`), farm lists and threat exclusions (`H.migrate_controls`, `H.migrate_threats`) migrate automatically; older profile compatibility is improved. Menu keys `arc_midas_external`, `arc_auto_midas_main`, `arc_auto_midas_clone` and `arc_vis_rune_fog` were intentionally removed (built-in Auto Midas was removed and rune memory is now always on).

## v1.1.0

### Русский
- **Управление призывом R:** добавлены общие правила призыва ("По правилам", "Без блока", "Вручную"), отдельный переключатель R для основного комбо (связанный с иконкой R), права для клавиш спасения и двух куполов, а также опциональный показ причины приказа R. Для отдельного комбо клона в режиме переключателя повторный призыв включается отдельной галочкой. Сохранены управление живым клоном, ручная пауза и защита ввода при открытом чате.
- **Бой и предметы:** исправлены и уточнены цепочки второго Hex и Bloodthorn/Orchid, приоритет прерываний, выбор между героем и клоном по дальности и времени попадания, резервы маны и подтверждение приказов. Отдельные настройки для Bloodthorn под Hex и в массовом бою. Уточнены двойной купол с учётом разных радиусов и коротких шагов, проверка погони, прогноз Spark и выбор точки для Gleipnir (по дальности и прогнозу движения основной цели).
- **Клон и иллюзии Манты:** подбор волн для ТП на фарме учитывает канал, подход, замах и остаток жизни. Свободные иллюзии Манты продолжают пуш при комбо без цели, пробуют обход препятствий при застревании и уступают управление после ручной команды (отдельная диагностика `MANTA` в подробном журнале).
- **Поддержка и совместимость:** Телохранитель учитывает пять отдельных переключателей способностей (уточнена модель Rolling Boulder). Вынесены шестерёнки и отдельные настройки для Манты, Linken's Sphere, Solar Crest, снятия Nightmare и спасения по HP, а также защита от Lotus Orb, Counterspell и Mirror Shield. Внешний Midas отключает собственный расход у героя и клона (включая фарм). Уточнена совместная работа с Kill Stealer в Umbrella.
- **Интерфейс, HUD и руны:** раздельные масштаб и размещение панелей и уведомлений, статус клона с временем жизни и отсчётом автофарма (кнопка фарма остаётся видимой при длинном статусе), раздельные переключатели радиусов и таймеров купола и спарков, эффекты Umbrella, цвет и форма метки цели (сброс при выходе из комбо), статус клона у курсора, опциональные иконки клавиш и скрытие полос/предметов, режим только показа для рун и фильтры условий предметов по категориям.
- **Подсказки и документация:** переписаны 219 подсказок на русском и английском (438 строк словаря, ручные переносы до 4 строк и до 50 символов). Все ключи, настройки и бинды сохранены.

### English
- **R Summon Controls:** added global summon rules (Custom, No blocks, Manual), a separate R switch for the main combo (synced with the R icon), per-key permissions for Save and Double Field, and optional R order reason alerts. Repeated summons in standalone clone Toggle mode have an opt-in switch. Control of a live clone, manual pause, and open-chat input protection are preserved.
- **Combat & Items:** refined secondary Hex and Bloodthorn/Orchid chains, interrupt priority, hero-vs-clone selection by range and travel time, mana reserves, and order confirmation. Separate Bloodthorn modes during Hex and teamfights. Updated double Magnetic Field for unequal radii and short steps, improved chase checks, Spark prediction, and Gleipnir placement using range and main-target prediction.
- **Clone & Manta Illusions:** farming TP wave selection accounts for channel time, walk-up, swing, and remaining lifetime. Free Manta illusions keep pushing during a targetless combo, attempt detours when blocked, and yield control after manual orders (with dedicated `MANTA` diagnostics in the detailed log).
- **Support & Compatibility:** Bodyguard respects five individual spell toggles (refined Rolling Boulder model). Added separate gears and settings for Manta, Linken's Sphere, Solar Crest, Nightmare purge, and HP save, plus independent handling for Lotus Orb, Counterspell, and Mirror Shield. External Midas mode disables built-in Midas usage for both hero and clone (including farming). Improved coordination with Umbrella's Kill Stealer.
- **HUD, Visuals & Runes:** separate scaling and positioning for panels and alerts, clone lifetime and auto-farm countdown (farm toggle stays visible with long status labels), independent Field/Spark rings and timers, Umbrella ring effects, target marker shape and color (clears on combo exit), optional clone status at the cursor, action icons, toggleable vitals/items, display-only rune guides, and categorized item condition filters.
- **Tooltips & Guides:** rewrote 219 tooltips in both Russian and English (438 dictionary lines, manual wraps up to 4 lines and 50 chars). All menu keys, settings, and binds are preserved.

## v1.0.1

### Русский
- Фикс срыва Bloodthorn и других 0-cp предметов в режиме Рейдж: шифт-очередь бурста больше не отменяется ранним кастом Tempest Double или скиллов до тика сервера
- Поведение Bloodthorn в массовой драке теперь по умолчанию совпадает с основным режимом (Сразу ради DPS больше не сбрасывается скрыто в Цепочку при 2+ врагах рядом)
- Манекен в Пробе героя больше не засчитывается вторым вражеским героем для режима массовой драки Bloodthorn

### English
- Fixed Bloodthorn and other 0-cp burst items getting cancelled in Rage mode by early Tempest Double / spell casts before the server tick completes
- Bloodthorn Teamfight Behavior now defaults to Same as Main Mode so Instant DPS is no longer silently overridden back to Chain when 2+ enemies are nearby
- Demo Hero Target Dummy is no longer counted as an extra enemy hero for Bloodthorn teamfight detection

## v1.0.0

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
