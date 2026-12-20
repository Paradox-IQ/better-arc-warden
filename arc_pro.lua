local qLocalization = (function()
	local lib = {}

	local a = function(...)
		return ...
	end

	local state = {
		lang = Menu.Find("SettingsHidden", "", "", "", "Main", "Language"),
		instances = {},
	}

	local setters = {
		ToolTip = "tooltip",
	}

	local helpers
	do
		helpers = {
			resolve = a(function(root, path)
				for key in path:gmatch("[^.]+") do
					if type(root) ~= "table" then
						return
					end

					root = root[key]
				end

				return root
			end),

			is_object = a(function(value)
				return type(value) == "table" or type(value) == "userdata"
			end),

			has_method = a(function(object, name)
				return helpers.is_object(object) and type(object[name]) == "function"
			end),

			is_menu_object = a(function(value)
				return helpers.has_method(value, "Name") and helpers.has_method(value, "Type")
			end),

			is_list = a(function(value)
				if type(value) ~= "table" or #value == 0 then
					return false
				end

				for i = 1, #value do
					if type(value[i]) ~= "string" then
						return false
					end
				end

				return true
			end),

			is_indexed_list = a(function(object)
				return helpers.has_method(object, "List") and not helpers.has_method(object, "ListEnabled")
			end),
		}
	end

	function lib.new(translations)
		local languages = {}

		for i, name in ipairs(state.lang and state.lang:List() or {}) do
			local code = name:match("%a+")

			if code and translations[code] then
				languages[i - 1] = code
			end
		end

		local localization = {
			translations = translations,
			languages = languages,
			objects = {},
		}

		local methods
		do
			methods = {
				get_language = a(function(language_index)
					if language_index == nil and state.lang then
						language_index = state.lang:Get()
					end

					return localization.languages[language_index] or "en"
				end),

				localize = a(function(path, language_index)
					if type(path) ~= "string" then
						return path
					end

					local language = methods.get_language(language_index)

					return helpers.resolve(localization.translations[language], path)
						or helpers.resolve(localization.translations.en, path)
						or path
				end),

				has = a(function(path)
					if type(path) ~= "string" then
						return false
					end

					return helpers.resolve(localization.translations.en, path) ~= nil
						or helpers.resolve(localization.translations[methods.get_language()], path) ~= nil
				end),

				localize_items = a(function(items, language_index)
					local result, localized = {}, false

					for i = 1, #items do
						local value = items[i]

						if methods.has(value) then
							result[i] = methods.localize(value, language_index)
							localized = true
						else
							result[i] = value
						end
					end

					return result, localized
				end),

				apply = a(function(object, kind, path, language_index)
					if kind == "label" then
						object:ForceLocalization(methods.localize(path, language_index))
					elseif kind == "tooltip" then
						object:ToolTip(methods.localize(path, language_index))
					elseif kind == "items" then
						local value = object:Get()

						object:Update((methods.localize_items(path, language_index)))
						object:Set(value)
					end
				end),

				track = a(function(object, kind, path, apply_now)
					local record = localization.objects[object]

					if record == nil then
						record = {}
						localization.objects[object] = record
					end

					record[kind] = path

					if apply_now then
						methods.apply(object, kind, path)
					end
				end),

				register = a(function(object, path)
					if not methods.has(path) or not helpers.has_method(object, "ForceLocalization") then
						return
					end

					methods.track(object, "label", path, true)
				end),

				update = a(function(language_index)
					for object, record in pairs(localization.objects) do
						for kind, path in pairs(record) do
							methods.apply(object, kind, path, language_index)
						end
					end
				end),

				wrap = a(function(target, bind_self)
					if not helpers.is_object(target) then
						return target
					end

					local proxy

					proxy = setmetatable({}, {
						__index = function(_, key)
							local member = target[key]

							if type(member) ~= "function" then
								return member
							end

							return function(...)
								local args = table.pack(...)

								if bind_self and args[1] == proxy then
									table.remove(args, 1)
									args.n = args.n - 1
								end

								if key == "Switch" and args.n < 2 then
									args[2] = false
									args.n = 2
								end

								local name_path, item_paths

								if setters[key] then
									if methods.has(args[1]) then
										methods.track(target, setters[key], args[1], false)

										args[1] = methods.localize(args[1])
									end
								else
									local name_index = bind_self and 1 or args.n

									if methods.has(args[name_index]) then
										name_path = args[name_index]
									end

									local items_index

									if key == "Combo" then
										items_index = 2
									elseif key == "Update" and helpers.is_indexed_list(target) then
										items_index = 1
									end

									if items_index ~= nil and helpers.is_list(args[items_index]) then
										local items, localized = methods.localize_items(args[items_index])

										if localized then
											item_paths = args[items_index]
											args[items_index] = items
										end
									end
								end

								local results

								if bind_self then
									results = table.pack(member(target, table.unpack(args, 1, args.n)))
								else
									results = table.pack(member(table.unpack(args, 1, args.n)))
								end

								for i = 1, results.n do
									local result = results[i]

									if helpers.is_menu_object(result) then
										if name_path then
											methods.register(result, name_path)
										end

										if item_paths then
											methods.track(result, "items", item_paths, false)
											item_paths = nil
										end

										results[i] = methods.wrap(result, true)
									end
								end

								if item_paths then
									methods.track(target, "items", item_paths, false)
								end

								return table.unpack(results, 1, results.n)
							end
						end,

						__newindex = function(_, key, value)
							target[key] = value
						end,
					})

					return proxy
				end),
			}
		end

		state.instances[methods] = true

		return {
			GetLanguage = methods.get_language,

			Get = methods.localize,
			Localize = methods.localize,

			Update = methods.update,
			Register = methods.register,

			Wrap = methods.wrap,

			WrapLibrary = function(library)
				return methods.wrap(library, false)
			end,
		}
	end

	if state.lang then
		state.lang:SetCallback(function(this)
			local language_index = this:Get()

			for methods in pairs(state.instances) do
				methods.update(language_index)
			end
		end, true)
	else
		Log.Write("[qLocalization] Language widget not found, using English fallback")
	end

	return lib
end)()
local localization = qLocalization.new({
	en = {
		arc_group_main = "Core and Combo",
		arc_group_field = "Field and Sparks",
		arc_group_items = "Arsenal and Tactics",
		arc_group_update = "Auto Update",
		arc_group_farm = "Auto Farm and Split Push",
		arc_group_utility = "Saves, Runes and Utility",
		arc_group_hud = "HUD and Theme",
		arc_group_world = "World Visuals",
		arc_group_presets = "Profiles",
		arc_group_share = "Export and Import",
		arc_enable = "Enable",
		arc_enable_tip = "Master switch for Better Arc Warden.",
		arc_gear_extra = "Extra Settings",
		arc_debug = "Debug Log",
		arc_debug_tip = "Records combat and state telemetry to debug.log and memory buffer.",
		arc_trace = "Debug Combat Trace",
		arc_trace_tip = "Logs CAST/SKIP decision changes to debug.log (zero overhead when off).",
		arc_debug_dump = "Save Debug Log",
		arc_debug_dump_tip = "Writes telemetry and last 500 events to scripts/arc_pro_debug.log.",
		arc_manual_pause = "Manual Click Pause",
		arc_manual_pause_tip = "Pauses automated Clone orders after you manually command the Clone.",
		arc_umbrella_synergy = "Last Hit Helper Synergy",
		arc_umbrella_synergy_tip = "Yields idle actions while Umbrella Last Hit Helper key is held.",
		arc_ks_warn = "Disable Arc Warden in Kill Stealer",
		arc_ks_warn_tip = "Umbrella General -> Kill Stealer is enabled. Turn off Arc Warden skills and\nattack-steal calculation there so it does not cancel attacks in combo.",
		arc_combo_key = "Combo Key",
		arc_combo_key_tip = "Hold to run synchronized Main + Tempest Double combo.",
		arc_combo_key_mode = "Combo Key Style",
		arc_combo_key_mode_tip = "Hold keeps combo active while held. Capture locks one visible target on press until kill, timeout, range limit, re-press, or manual move.",
		arc_ckm_capture = "Capture (Lock)",
		arc_capture_ttl = "Capture Duration",
		arc_capture_ttl_tip = "Maximum duration of one Capture lock before auto-cancel.",
		arc_capture_range = "Capture Max Range",
		arc_capture_range_tip = "Cancels Capture lock if target moves farther than this distance from your active bodies.",
		arc_hud_capture_tag = "LOCK",
		arc_bind_combo_name = "Arc Pro: Combo",
		arc_gear_combo = "Main Combo Options",
		arc_clone_combo_key = "Clone Combo Key",
		arc_clone_combo_key_tip = "Run combat with Tempest Double independently.",
		arc_bind_clone_combo_name = "Arc Pro: Clone Combo",
		arc_gear_clone_combo = "Clone Combo Options",
		arc_clone_key_mode = "Clone Key Style",
		arc_clone_key_mode_tip = "Hold keeps Clone fighting while held. Toggle locks Clone onto the target.",
		arc_ckm_hold = "Hold",
		arc_ckm_toggle = "Toggle",
		arc_clone_spawn_for_combo = "Summon Clone for Clone Key",
		arc_clone_spawn_for_combo_tip = "Automatically casts Tempest Double if dead when pressing Clone Combo.",
		arc_clone_after_combo = "Clone Linger After Combo",
		arc_clone_after_combo_tip = "Clone continues fighting your last target for N seconds after releasing Combo.",
		arc_clone_move_cursor = "Move Clone to Cursor if No Target",
		arc_clone_move_cursor_tip = "Moves Clone toward cursor while holding Clone Combo without a target.",
		arc_clone_auto_fight = "Clone Auto-Engage Nearby",
		arc_clone_auto_fight_tip = "Clone automatically fights nearby enemy heroes without pressing Combo.",
		arc_clone_auto_radius = "Auto-Engage Radius",
		arc_clone_auto_radius_tip = "Maximum range around Clone or Hero for automatic Clone combat.",
		arc_target_mode = "Target Selection",
		arc_target_mode_tip = "How target is chosen when starting combo.",
		arc_gear_target = "Target and Vision",
		arc_tm_cursor_lock = "Cursor Locked",
		arc_tm_cursor_switch = "Cursor Switching",
		arc_tm_nearest = "Nearest Hero",
		arc_tm_lowest = "Lowest HP",
		arc_tm_situational = "Combat Priority",
		arc_target_radius = "Target Search Radius",
		arc_target_radius_tip = "Maximum cursor search radius to acquire a target.",
		arc_combo_mode = "Execution Style",
		arc_combo_mode_tip = "Standard: balanced. Legit: humanized delays. Rage: fastest fast-order cadence.",
		arc_cm_std = "Standard",
		arc_cm_legit = "Legit (Humanizer)",
		arc_cm_rage = "Rage (Max Speed)",
		arc_gear_timing = "Cadence and Safety",
		arc_order_gap = "Per-Unit Order Gap",
		arc_order_gap_tip = "Minimum delay between orders sent to the same body.",
		arc_fast_orders = "Fast Orders",
		arc_fast_orders_tip = "Bypasses internal delay queues for instant combo responsiveness.",
		arc_humanizer_safe = "Humanizer Safe Target",
		arc_humanizer_safe_tip = "Checks Humanizer.IsSafeTarget before off-camera offensive casts.",
		arc_hold_first = "Hold-First Opener",
		arc_hold_first_tip = "Prioritizes Hex, Atos or Gleipnir before Flux and Spark to prevent BKB.",
		arc_cc_chain = "Coordinated CC Chain",
		arc_cc_chain_tip = "Main and Clone chain disables and silences without overlapping durations.",
		arc_respect_bkb = "Respect Debuff Immunity",
		arc_respect_bkb_tip = "Skips non-piercing spells and items on BKB, Rage, Blade Fury and Repel.",
		arc_respect_lotus = "Respect Lotus and Counterspell",
		arc_respect_lotus_tip = "Avoids single-target spells into active Lotus Orb or Counterspell.",
		arc_respect_bm = "Respect Blade Mail",
		arc_respect_bm_tip = "Holds attacks and damage spells against active Blade Mail (configure Full Stop or Smart mode in gear).",
		arc_gear_bm = "Blade Mail Options",
		arc_bm_mode = "Blade Mail Behavior",
		arc_bm_mode_tip = "Full Stop: stops all attacks and damage spells while Blade Mail is active (Hex/Atos/saves still work). Smart: evaluates HP, barriers and incoming damage.",
		arc_bmm_stop = "Full Stop (No Attacks)",
		arc_bmm_smart = "Smart (HP and Barriers)",
		arc_bm_clone_ignore = "Clone Ignores Blade Mail",
		arc_bm_clone_ignore_tip = "Allows Tempest Double to keep attacking and nuking into Blade Mail while Main holds fire.",
		arc_flux_skip_muted = "Skip Flux Near Enemy Allies",
		arc_flux_skip_muted_tip = "Skips Flux when victim has a living ally within 225u (casts anyway for Linken break).",
		arc_flux_scep_stack = "Stack Scepter Flux for Burst",
		arc_flux_scep_stack_tip = "Casts both Main and Clone Flux immediately even with Aghanim Scepter for max burst instead of chaining silences.",
		arc_target_summons = "Focus Heavy Summons",
		arc_target_summons_tip = "Allows combo to target Lone Druid Spirit Bear, Warlock Golem, Brewmaster Split, Visage Familiars and Beastmaster summons (Venge Scepter ghost is always targeted).",
		arc_abilities_main = "Combo Abilities",
		arc_abilities_main_tip = "Enabled abilities and their priority order (drag to reorder).",
		arc_td_spawn_mode = "Tempest Double Spawn",
		arc_td_spawn_mode_tip = "Where Tempest Double spawns during combo.",
		arc_td_opt = "Optimal Attack Range",
		arc_td_near_me = "Near Hero",
		arc_td_near_tgt = "Closer to Target",
		arc_orbwalk = "Orbwalker and Kiting",
		arc_orbwalk_tip = "Smooth hit-and-run between shots without cancelling attack windup.",
		arc_gear_orbwalk = "Orbwalk Options",
		arc_keep_dist = "Preferred Attack Distance",
		arc_keep_dist_tip = "Target distance as percentage of attack range while kiting.",
		arc_move_cursor_no_target = "Move to Cursor Without Target",
		arc_move_cursor_no_target_tip = "Walks Hero toward cursor while holding Combo Key with no enemy in range.",
		arc_double_first = "Dynamic Clone Priority",
		arc_double_first_tip = "Runs Clone before Hero when Clone can land a stun or interrupt faster.",
		arc_aoe_escape = "Evade Enemy AoE Zones",
		arc_aoe_escape_tip = "Steps out of lethal enemy ground zones (Static Storm, Smoke Screen, Pit of Malice, Macropyre, Acid Spray) while fighting.",
		arc_dfield_key = "Double Magnetic Field Key",
		arc_dfield_key_tip = "Hold or press to place overlapping Double Magnetic Field and stay inside.",
		arc_bind_dfield_name = "Arc Pro: Double Field",
		arc_dfield_auto = "Smart Double Magnetic Field",
		arc_dfield_auto_tip = "Proactively sets up overlapping Double Field before a dangerous melee carry jumps in or under multi-enemy physical pressure.",
		arc_gear_dfield = "Magnetic Field Geometry",
		arc_dfield_enemies = "Auto Double Field Min Enemies",
		arc_dfield_enemies_tip = "How many dangerous physical enemies nearby (<=520u) trigger Double Field automatically (proactive solo melee carry threat and Omnislash/Duel trigger separately).",
		arc_dfield_overlap = "Double Field Overlap Radius",
		arc_dfield_overlap_tip = "Half-width of shared safe lens (3-25u makes melee and ranged hits miss).",
		arc_dfield_omnislash = "Auto Edge-Field vs Omnislash and Duel",
		arc_dfield_omnislash_tip = "Places defensive edge-bubble instantly against Juggernaut Omnislash or Duel.",
		arc_dfield_stay = "Stay Inside Own Magnetic Field",
		arc_dfield_stay_tip = "Main and Clone actively hold position inside active single or double bubbles.",
		arc_field_mode = "Single Field Style",
		arc_field_mode_tip = "How single Magnetic Field is positioned in combat.",
		arc_fm_auto = "Smart Auto",
		arc_fm_edge = "Edge-Stand Defensive",
		arc_fm_off = "Max-Uptime Offensive",
		arc_fm_seq = "Sequential 100% Uptime",
		arc_field_edge_margin = "Edge-Stand Inner Margin",
		arc_field_edge_margin_tip = "Distance inside the bubble rim when standing on the edge against melee.",
		arc_field_no_waste = "No-Waste Field Check",
		arc_field_no_waste_tip = "Avoids dropping Field at max chase range where target can step away.",
		arc_spark_smart = "Smart Spark Wraith",
		arc_spark_smart_tip = "Creep-avoiding geometry, anti-strafe damping and guaranteed trap timings.",
		arc_gear_spark = "Spark Wraith Solver",
		arc_spark_avoid_creeps = "Avoid Creep Block",
		arc_spark_avoid_creeps_tip = "Offsets Spark around target so the hero is closer to center than any creep.",
		arc_spark_strict_creeps = "Strict Creep Skip",
		arc_spark_strict_creeps_tip = "Skips Spark when no creep-free offset exists and target is not lethal.",
		arc_spark_lead = "Prediction Lead",
		arc_spark_lead_tip = "Velocity prediction multiplier for moving targets.",
		arc_spark_anti_strafe = "Anti-Strafe Damping",
		arc_spark_anti_strafe_tip = "Reduces over-leading when enemy is turning or zig-zagging.",
		arc_spark_traps = "Guaranteed Trap Timings",
		arc_spark_traps_tip = "Times Spark onto Eul, Astral, Disruption and incoming TP landings.",
		arc_spark_stagger = "Stagger Double Sparks",
		arc_spark_stagger_tip = "Offsets Clone Spark slightly from Hero Spark to blanket escape paths.",
		arc_spark_skip_late = "Skip Spark in Late-Game AA",
		arc_spark_skip_late_tip = "Skips Spark in attack range once Blink + Bloodthorn (or level/minute) is online so 0.3s cast does not lose DPS. Still casts vs Ethereal, Ghost, traps, out of range or lethal.",
		arc_spark_skip_lvl = "Skip Spark After Level",
		arc_spark_skip_lvl_tip = "Hero level from which close-range Spark is skipped (0 = item check only).",
		arc_spark_skip_min = "Skip Spark After Minute",
		arc_spark_skip_min_tip = "Match minute from which close-range Spark is skipped (0 = disabled).",
		arc_spark_skip_dist = "Skip Spark Below Dist (Late)",
		arc_spark_skip_dist_tip = "Max distance inside which late-game AA skips Spark (0 = full attack range). Beyond this distance Spark is cast even in late-game.",
		arc_spark_chase_slow = "Spark to Slow Fleeing Target",
		arc_spark_chase_slow_tip = "Even in late-game AA, casts Spark from mid-range (~52% attack range) when an uncontrolled enemy runs away, extending slow to prevent escape.",
		arc_fog_memory = "Fog-of-War Spark Memory",
		arc_fog_memory_tip = "Seconds to remember and throw vision/damage Spark after target steps into trees or fog.",
		arc_use_items = "Combat Items",
		arc_use_items_tip = "Items used in Main and Clone combo (drag to change priority).",
		arc_linken_pop = "Linken Breaker",
		arc_linken_pop_tip = "Abilities and items allowed to break enemy Linken Sphere.",
		arc_item_rules = "Item Conditions and Tactics",
		arc_item_rules_tip = "Fine-tune Blink, Pike, Manta, BKB, Ethereal Blade and active neutral items.",
		arc_gear_items = "Item Tactics",
		arc_blink_mode = "Blink Dagger Mode",
		arc_blink_mode_tip = "Controls Blink gap-close during combo.",
		arc_bm_safe = "Smart Safe",
		arc_bm_aggr = "Aggressive",
		arc_bm_clone = "Clone Only",
		arc_bm_off = "Off",
		arc_blink_td_relay = "Long-Range Blink + Clone Relay",
		arc_blink_td_relay_tip = "When target is very far, Main Blinks max range then spawns Tempest Double even further forward while throwing Sparks.",
		arc_pike_mode = "Hurricane Pike Mode",
		arc_pike_mode_tip = "When to use Hurricane Pike automatically in fights.",
		arc_pm_both = "Offense and Disengage",
		arc_pm_save = "Disengage Only",
		arc_pm_manual = "Disabled",
		arc_manta_mode = "Manta Style Logic",
		arc_manta_mode_tip = "Adaptive dispels roots and silences first, then splits for damage.",
		arc_mm_auto = "Adaptive",
		arc_mm_dispel = "Dispel Only",
		arc_mm_off = "Always Split",
		arc_mm_disabled = "Off",
		arc_manta_main = "Use Manta on Main Hero",
		arc_manta_main_tip = "Allow Main Arc Warden to pop Manta offensively in combo (turn off to save Main Manta strictly for dispel/Dodger while Clone still uses Manta).",
		arc_manta_in_field = "Move Illusions Into Magnetic Field",
		arc_manta_in_field_tip = "Steps nearby Manta illusions straight inside active Magnetic Field without wasting DPS.",
		arc_manta_idle_push = "Send Idle Manta Illusions to Push",
		arc_manta_idle_push_tip = "After a fight ends, sends free Manta illusions to farm nearby creeps or attack-move down the nearest lane.",
		arc_bkb_enemies = "BKB Minimum Enemies",
		arc_bkb_enemies_tip = "Minimum nearby enemies for offensive BKB (0 = off, emergency save stays active).",
		arc_eblade_sync = "Sync Burst to Ethereal Blade",
		arc_eblade_sync_tip = "Holds Dagon and Shiva on both bodies while E-Blade projectile is in flight.",
		arc_use_neutrals = "Smart Active Neutral Items",
		arc_use_neutrals_tip = "Automatically uses supported active neutral items (save, chase, escape, burst, mana).",
		arc_bt_hex_mode = "Bloodthorn Under Hex",
		arc_bt_hex_mode_tip = "Controls Bloodthorn usage while target is Hexed or Hex is pending.",
		arc_btm_chain = "Chain (After Hex)",
		arc_btm_lethal = "Lethal Only",
		arc_btm_evasion = "Anti-Evasion",
		arc_btm_adapt = "Adaptive",
		arc_btm_dps = "Instant DPS",
		arc_btm_manual = "Manual Only",
		arc_gear_bt = "Bloodthorn Options",
		arc_bt_teamfight = "Teamfight Behavior",
		arc_bt_teamfight_tip = "Overrides Bloodthorn mode when two or more enemy heroes are nearby.",
		arc_bttf_same = "Same as Duel",
		arc_bttf_chain = "Chain in Teamfight",
		arc_bttf_save = "Save in Teamfight",
		arc_bt_reserve_hex = "Reserve 2nd Hex for Threat",
		arc_bt_reserve_hex_tip = "In teamfights, saves second Hex for another enemy channel or threat instead of overlapping.",
		arc_bt_check_dispel = "Account for Enemy Dispel",
		arc_bt_check_dispel_tip = "Checks ready enemy dispel before chaining Bloodthorn right after Hex.",
		arc_bt_extend_sil = "Extend Silence with 2nd BT",
		arc_bt_extend_sil_tip = "Allows chaining another Bloodthorn or Orchid right after the first silence expires.",
		arc_bt_skip_dying = "Save BT if Target Dying",
		arc_bt_skip_dying_tip = "Skips Bloodthorn when confirmed incoming damage already kills the target.",
		arc_bt_min_gain = "Min Expected Damage Gain",
		arc_bt_min_gain_tip = "Minimum estimated damage gain required for Anti-Evasion or Adaptive BT under Hex.",
		arc_cluster_gleipnir = "Cluster Gleipnir",
		arc_cluster_gleipnir_tip = "Shifts Gleipnir center to catch multiple heroes while always hitting the main target.",
		arc_escape_push_key = "Pike Escape Key",
		arc_escape_push_key_tip = "Pushes Hero toward fountain or cursor with Pike/Force Staff (and chains Clone push if enabled).",
		arc_bind_epush_name = "Arc Pro: Pike Escape",
		arc_gear_escape = "Pike Escape Options",
		arc_escape_use_ult = "Summon Clone for 2x Push",
		arc_escape_use_ult_tip = "Automatically summons Tempest Double for a double Pike escape if Clone is not alive.",
		arc_escape_to_fountain = "Aim Toward Fountain",
		arc_escape_to_fountain_tip = "Turns Hero toward own fountain before pushing (off = push toward cursor).",
		arc_farm_key = "Auto Push and Farm Key",
		arc_farm_key_tip = "Toggle autonomous Clone wave push and jungle farm.",
		arc_bind_farm_name = "Arc Pro: Auto Farm",
		arc_idle_mode = "Clone Idle Behavior",
		arc_idle_mode_tip = "What Clone does when no combo key is active.",
		arc_gear_idle = "Idle and Runes",
		arc_im_manual = "Manual",
		arc_im_escort = "Escort Hero",
		arc_im_farm = "Auto Push and Farm",
		arc_idle_delay = "Auto-Start Idle Delay",
		arc_idle_delay_tip = "Seconds Clone stands idle before starting autonomous push or farm.",
		arc_farm_lane_mode = "Lane Priority",
		arc_farm_lane_mode_tip = "How Clone selects which lane to push.",
		arc_flm_smart = "Smart Best Value",
		arc_flm_max = "Most Pushed Lane",
		arc_flm_min = "Least Pushed Lane",
		arc_flm_def = "Base Defense First",
		arc_farm_jungle = "Farm Neutral Camps",
		arc_farm_jungle_tip = "Clears nearby neutral camps between lane waves.",
		arc_gear_jungle = "Jungle Options",
		arc_farm_ancients = "Include Ancient Camps",
		arc_farm_ancients_tip = "Allows Clone to farm Ancient camps when high enough level.",
		arc_farm_tp = "Use Teleport in Farm",
		arc_farm_tp_tip = "Teleports Clone to distant waves when net travel time saved is positive.",
		arc_gear_tp = "Teleport Options",
		arc_farm_tp_bot_only = "Only With Boots of Travel",
		arc_farm_tp_bot_only_tip = "Restricts Clone farm TP until Boots of Travel 1 or 2 are owned.",
		arc_farm_tp_auto = "Auto Best Lane",
		arc_farm_tp_auto_tip = "Automatically picks the safest high-value lane (disables manual lane checkboxes below).",
		arc_farm_tp_early_own = "Protect Ally Lanes Early",
		arc_farm_tp_early_own_tip = "Before 14 min, Auto TP stays on your own/Mid lane; before 22 min, avoids TPing onto lanes where an allied hero is already farming.",
		arc_farm_tp_top = "Top Lane",
		arc_farm_tp_top_tip = "Allow Clone to teleport to Top lane.",
		arc_farm_tp_mid = "Mid Lane",
		arc_farm_tp_mid_tip = "Allow Clone to teleport to Mid lane.",
		arc_farm_tp_bot = "Bot Lane",
		arc_farm_tp_bot_tip = "Allow Clone to teleport to Bot lane.",
		arc_farm_tp_min_ttl = "Minimum Clone TTL for TP",
		arc_farm_tp_min_ttl_tip = "Minimum remaining Clone lifetime seconds required to start a TP.",
		arc_farm_tower_push = "Siege Enemy Towers",
		arc_farm_tower_push_tip = "Pushes unguarded enemy towers with waves (saves Magnetic Field for towers and heroes).",
		arc_gear_siege = "Tower and Wave Options",
		arc_farm_tower_deaggro = "Auto Tower De-Aggro",
		arc_farm_tower_deaggro_tip = "Drops enemy tower aggro onto allied creeps automatically.",
		arc_farm_tp_spark = "Spark on Enemy Tower TP",
		arc_farm_tp_spark_tip = "Drops Spark Wraith on incoming enemy TP at pushed tower and retreats.",
		arc_farm_fight_1v1 = "Engage Winnable Threats",
		arc_farm_fight_1v1_tip = "Clone fights back during split-push when threat evaluator says the skirmish is winnable (including weak supports).",
		arc_farm_last_stand = "Last Stand When Trapped",
		arc_farm_last_stand_tip = "If Clone cannot escape alive or is about to expire naturally, dumps full combo instead of running.",
		arc_farm_retreat_gank = "Smart Danger Response",
		arc_farm_retreat_gank_tip = "Evaluates incoming DPS, escape tools and remaining TTL to decide whether to fight, retreat or last-stand.",
		arc_gear_gank = "Threat Response",
		arc_farm_spark_ranged = "Smart Ranged Creep Spark Math",
		arc_farm_spark_ranged_tip = "Computes exact Spark + attack damage on ranged creeps and switches target immediately once kill is guaranteed.",
		arc_farm_auto_rune = "Clone Auto-Pickup Runes",
		arc_farm_auto_rune_tip = "Clone automatically detours to grab nearby runes for permanent Runic Infusion stats.",
		arc_escort_camp = "Escort Near Camp Farm",
		arc_escort_camp_tip = "In Escort mode, clears a nearby safe neutral camp while Main Hero is safe and Clone is idle.",
		arc_escort_camp_rad = "Escort Camp Radius",
		arc_escort_camp_rad_tip = "Maximum distance from Main Hero for safe camp farming during Escort.",
		arc_farm_usage = "Farm Spells and Items",
		arc_farm_usage_tip = "Spells and items Clone may use while clearing waves and camps.",
		arc_save_me_key = "Clone Save Me Key",
		arc_save_me_key_tip = "Hold to make Clone cast defensive items onto Main Hero.",
		arc_bind_save_name = "Arc Pro: Save Me",
		arc_save_auto = "Auto Clone Save",
		arc_save_auto_tip = "Clone automatically casts defensive items when Main Hero HP drops low.",
		arc_gear_save = "Save Options",
		arc_save_hp_pct = "Auto Save HP Threshold",
		arc_save_hp_pct_tip = "Main Hero HP percentage below which Clone casts save items.",
		arc_save_items = "Save Items",
		arc_save_items_tip = "Items Clone can cast onto Main Hero (drag to prioritize).",
		arc_auto_midas_main = "Auto Midas (Hero)",
		arc_auto_midas_main_tip = "Automatically uses Hand of Midas on highest XP creep near Main Hero.",
		arc_auto_midas_clone = "Auto Midas (Clone)",
		arc_auto_midas_clone_tip = "Automatically uses Hand of Midas on highest XP creep near Clone.",
		arc_clone_support = "Clone Support and Dispel",
		arc_clone_support_tip = "Auto Linken transfer, Solar Crest buff and Nightmare wake-up.",
		arc_gear_support = "Support Settings",
		arc_auto_linken = "Auto Linken Transfer",
		arc_auto_linken_tip = "Clone transfers Linken Sphere onto Main Hero when in range.",
		arc_auto_solar = "Auto Solar Crest Helper",
		arc_auto_solar_tip = "Uses Clone Solar Crest onto Main Hero in combat.",
		arc_before_death = "Before-Death Clone Gift",
		arc_before_death_tip = "Casts Mjollnir, Linken, Solar, Glimmer or Manta right before Clone expires.",
		arc_auto_unsleep = "Auto Unsleep (Nightmare)",
		arc_auto_unsleep_tip = "Clone attacks sleeping Main Hero to break Bane Nightmare when safe.",
		arc_clone_ks = "Clone Killsteal (Dagon / Spark)",
		arc_clone_ks_tip = "Clone finishes low-HP killable enemies with Dagon or Spark Wraith.",
		arc_rune_pull = "Auto Rune Pull (Magnetic Field)",
		arc_rune_pull_tip = "Uses Magnetic Field rune pull radius to secure nearby runes safely.",
		arc_gear_rune = "Rune Helper and Alerts",
		arc_rune_click_cast = "Interactive Rune Pull Marker",
		arc_rune_click_cast_tip = "Shows dynamic Magnetic Field cast markers near active runes and casts Field on click.",
		arc_rune_alt_only = "Pull Markers Only on Alt",
		arc_rune_alt_only_tip = "Displays dynamic rune pull markers only while holding Alt.",
		arc_rune_cutoff_min = "Hide Pull Markers After Min",
		arc_rune_cutoff_min_tip = "Hides rune pull markers after this match minute (0 = always shown).",
		arc_rune_remind_sec = "Rune Spawn Alert Lead",
		arc_rune_remind_sec_tip = "Seconds before Power, Water or Bounty rune spawn to show countdown.",
		arc_anti_init = "Bodyguard and Anti-Initiation",
		arc_anti_init_tip = "Blocks Meat Hook, Rolling Boulder, Sacred Arrow, Hookshot and Sharpshooter with Clone or Tempest Double.",
		arc_gear_anti_init = "Bodyguard Settings",
		arc_ai_hook = "Block Pudge Meat Hook",
		arc_ai_hook_tip = "Steps live Clone or spawns Tempest Double onto incoming Meat Hook trajectory.",
		arc_ai_hook_allies = "Save Allies From Hook",
		arc_ai_hook_allies_tip = "Intercepts enemy hooks flying toward nearby teammates as well.",
		arc_ai_roll = "Block Earth Spirit Roll",
		arc_ai_roll_tip = "Body-blocks Earth Spirit Rolling Boulder with Clone or Tempest Double.",
		arc_air_off = "Off",
		arc_air_in = "Rolling At Us",
		arc_air_out = "Escaping Only",
		arc_air_both = "Both Directions",
		arc_ai_skillshots = "Block Arrow / Hookshot / Shot",
		arc_ai_skillshots_tip = "Intercepts Mirana Sacred Arrow, Clockwerk Hookshot and Hoodwink Sharpshooter.",
		arc_ai_use_ult = "Allow Tempest Double Cast",
		arc_ai_use_ult_tip = "Spawns Tempest Double to block if no Clone is nearby (turn off to use live Clone only).",
		arc_ui_style = "HUD Style",
		arc_ui_style_tip = "Visual style synced with Umbrella Menu.Style palette and blur.",
		arc_st_min = "Minimal",
		arc_st_cls = "Classic",
		arc_st_glow = "Glow",
		arc_st_arc = "Arcane",
		arc_hide_under_menu = "Hide HUD Under Menu",
		arc_hide_under_menu_tip = "Hides script panels while Umbrella menu is open.",
		arc_hud_ctrl_drag = "Require Ctrl to Drag HUD",
		arc_hud_ctrl_drag_tip = "Prevents accidental dragging of HUD panels in teamfights.",
		arc_clone_panel = "Clone Status Panel",
		arc_clone_panel_tip = "Shows Clone state, remaining lifetime bar, HP/MP and item cooldowns.",
		arc_gear_cpanel = "Clone Panel Options",
		arc_clone_panel_scale = "Panel Scale",
		arc_clone_panel_scale_tip = "Scale percentage of Clone Status Panel.",
		arc_hud_farm_ctrl = "Farm Route Drawer",
		arc_hud_farm_ctrl_tip = "Adds an optional expandable strip under the Clone panel to toggle Auto, Top, Mid, Bot and Jungle farming in one click.",
		arc_kb_panel = "Keybinds Panel",
		arc_kb_panel_tip = "Shows active Arc Pro binds and selected Umbrella binds.",
		arc_gear_kbpanel = "Keybinds Options",
		arc_kb_only_active = "Show Active Only",
		arc_kb_only_active_tip = "Displays only currently held or toggled binds.",
		arc_kb_umbrella = "Include Umbrella Binds",
		arc_kb_umbrella_tip = "Also tracks built-in Umbrella Last Hit and utility binds.",
		arc_kb_scale = "Keybinds Scale",
		arc_kb_scale_tip = "Scale percentage of Keybinds Panel.",
		arc_inv_badges = "Inventory Item Badges",
		arc_inv_badges_tip = "Clickable ON/OFF badges over the 6 lower-HUD inventory slots.",
		arc_gear_inv = "Inventory Badge Options",
		arc_inv_ctrl = "Require Ctrl for Inventory Click",
		arc_inv_ctrl_tip = "Requires holding Ctrl while clicking inventory badges to toggle items.",
		arc_hud_toasts = "Clickable Side Toasts",
		arc_hud_toasts_tip = "Compact notifications on right edge (LMB jumps camera, RMB dismisses).",
		arc_vis_spark = "Spark Wraith Timers and Rings",
		arc_vis_spark_tip = "Draws Spark Wraith activation rings and live countdown timers.",
		arc_vis_field = "Magnetic Field and Double Lens",
		arc_vis_field_tip = "Draws active Magnetic Field rings, timers and Double-Field safe lens.",
		arc_vis_rune_ring = "Rune Pull Capture Ring",
		arc_vis_rune_ring_tip = "Shows Magnetic Field rune pull range around Hero when runes are active.",
		arc_vis_target = "Target Lock and Tether",
		arc_vis_target_tip = "Highlights combo target with a ring and tether lines from Main and Clone.",
		arc_vis_clone_head = "Clone Overhead and Cursor Alerts",
		arc_vis_clone_head_tip = "Shows Clone mode above Clone and off-camera threat alerts near cursor.",
		arc_vis_rune_remind = "Rune Spawn Reminder",
		arc_vis_rune_remind_tip = "Alerts before upcoming Water, Power and Bounty runes.",
		arc_cfg_profile = "Profile",
		arc_cfg_profile_tip = "Select a built-in preset (Standard, Legit, Rage) or saved user profile.",
		arc_pre_std = "Standard",
		arc_pre_legit = "Legit",
		arc_pre_rage = "Rage",
		arc_cfg_load = "Load Profile",
		arc_cfg_load_tip = "Applies the selected profile without changing your hotkeys.",
		arc_cfg_save = "Save to Selected",
		arc_cfg_save_tip = "Overwrites the selected user profile with current settings.",
		arc_cfg_name = "New Profile Name",
		arc_cfg_name_tip = "Enter a name for a new profile and click Save As.",
		arc_cfg_save_as = "Save As New",
		arc_cfg_save_as_tip = "Creates a new profile from current settings.",
		arc_cfg_delete = "Delete Profile",
		arc_cfg_delete_tip = "Deletes the selected custom profile (built-in presets are protected).",
		arc_cfg_reset = "Reset to Standard",
		arc_cfg_reset_tip = "Resets all combat, farm and visual settings to Standard preset.",
		arc_cfg_status_lbl = "Ready",
		arc_cfg_code = "Share Code (AWP2/AWP1)",
		arc_cfg_code_tip = "Paste an AWP2 or AWP1 code to import, or export your profile including priority lists.",
		arc_cfg_export = "Export Code",
		arc_cfg_export_tip = "Generates a compact AWP2 share code with all 5 priority lists and CRC16.",
		arc_cfg_import = "Import Code",
		arc_cfg_import_tip = "Validates CRC16 and imports AWP2 or legacy AWP1 code safely.",
		arc_cfg_st_loaded = "Loaded: %s",
		arc_cfg_st_saved = "Saved: %s",
		arc_cfg_st_deleted = "Deleted: %s",
		arc_cfg_st_protected = "Built-in preset is read-only",
		arc_cfg_st_bad_name = "Enter a valid profile name",
		arc_cfg_st_exported = "Exported (%d chars)",
		arc_cfg_st_imported = "Imported: %s",
		arc_cfg_st_bad_code = "Invalid or corrupted share code",
		arc_cfg_st_partial = "Imported (lists kept): %s",
		arc_cfg_st_renamed = "Imported as copy: %s",
		arc_hud_no_mana = "NO MP",
		arc_hud_not_learned = "NO R",
		arc_hud_mode_farm_paused = "FARM PAUSED",
		arc_hud_sec_int_fmt = "%ds",
		arc_kb_more = "+%d more",
		arc_toast_log_fail = "Failed to save debug log",
		arc_hud_clone_title = "TEMPEST DOUBLE",
		arc_hud_ready = "READY",
		arc_hud_cd_fmt = "CD %.0fs",
		arc_hud_sec_fmt = "%.1fs",
		arc_hud_mode_farm_on = "FARM ON",
		arc_hud_mode_farm_off = "FARM OFF",
		arc_hud_mode_escort = "ESCORT",
		arc_hud_fd_auto = "AUTO",
		arc_hud_fd_top = "TOP",
		arc_hud_fd_mid = "MID",
		arc_hud_fd_bot = "BOT",
		arc_hud_fd_jgl = "JGL",
		arc_hud_fd_off = "OFF",
		arc_hud_st_dead = "DEAD",
		arc_hud_st_idle = "IDLE",
		arc_hud_st_combo = "COMBO",
		arc_hud_st_farm = "AUTO FARM",
		arc_hud_st_dfield = "DOUBLE FIELD",
		arc_hud_st_push = "PUSH",
		arc_hud_st_manual = "MANUAL",
		arc_hud_st_retreat = "RETREAT",
		arc_hud_st_laststand = "LAST STAND",
		arc_hud_st_save = "SAVE",
		arc_hud_st_block = "BLOCK",
		arc_hud_st_rune = "RUNE",
		arc_hud_lens_lbl = "SAFE LENS",
		arc_badge_on = "ON",
		arc_badge_off = "OFF",
		arc_kb_hdr = "KEYBINDS",
		arc_kb_empty = "No binds assigned",
		arc_kb_sec_arc = "ARC PRO",
		arc_kb_sec_umb = "UMBRELLA",
		arc_kb_st_hold = "HOLD",
		arc_kb_st_on = "ON",
		arc_kb_u_aggro = "Creep Aggro",
		arc_kb_u_deaggro = "Creep Deaggro",
		arc_kb_u_block = "Creep Blocker",
		arc_kb_u_lasthit = "Last Hit Helper",
		arc_kb_u_stack = "Auto Stack",
		arc_kb_u_dodger = "Dodger Panel",
		arc_kb_u_ks = "Kill Stealer",
		arc_kb_u_smoke = "Instant Smoke",
		arc_kb_u_blink = "Blink Spam",
		arc_kb_u_ill_j = "Illusions Jungle",
		arc_kb_u_ill_l = "Illusions Lanes",
		arc_kb_u_abuse = "Bubble Abuse",
		arc_rune_power = "POWER RUNE",
		arc_rune_water = "WATER RUNE",
		arc_rune_bounty = "BOUNTY",
		arc_toast_gank_ttl = "Clone ambushed",
		arc_toast_gank_sub = "Click to view Clone",
		arc_toast_rune_sub = "Spawns in %ds",
		arc_toast_log_saved = "Debug log saved",
		arc_toast_log_empty = "Debug buffer is empty",
		arc_upd_mode = "Mode",
		arc_upd_mode_tip = "Ask: shows update card. Auto: installs silently in main menu. Off: manual only.",
		arc_upd_m_ask = "Ask me",
		arc_upd_m_auto = "Auto",
		arc_upd_m_off = "Off",
		arc_upd_status_lbl = "v1.0.0",
		arc_upd_check = "Check / Update",
		arc_upd_check_tip = "Check GitHub for a newer version and open the update card.",
		arc_upd_changelog = "What's New",
		arc_upd_changelog_tip = "Open a compact summary of changes for this version.",
		arc_upd_reload = "Reload Scripts",
		arc_upd_reload_tip = "Reload Umbrella scripts now to apply the update.",
		arc_upd_st_idle = "%s (latest)",
		arc_upd_st_checking = "%s (checking...)",
		arc_upd_st_downloading = "Downloading %s...",
		arc_upd_st_avail = "Available: %s",
		arc_upd_st_ready = "Installed %s (reload)",
		arc_upd_st_err = "%s (no response)",
		arc_upd_st_nowrite = "%s (write error)",
		arc_upd_st_off = "%s (auto off)",
		arc_upd_st_dup = "%s (duplicates: %d)",
		arc_upd_st_local = "%s (local build)",
		arc_upd_card_title = "Better Arc Warden",
		arc_upd_card_sub_avail = "Update available",
		arc_upd_card_sub_done = "Updated",
		arc_upd_card_sub_cur = "What's new",
		arc_upd_card_dl = "Downloading update...",
		arc_upd_card_ready = "Update installed. Reload scripts to apply.",
		arc_upd_card_fallback = "Stability fixes and improvements.",
		arc_upd_btn_update = "Update",
		arc_upd_btn_later = "Later",
		arc_upd_btn_skip = "Skip",
		arc_upd_btn_reload = "Reload now",
		arc_upd_btn_ok = "Got it",
		arc_upd_toast_ready = "[Arc Pro] Updated to %s! Reloading...",
		arc_upd_toast_avail = "[Arc Pro] New version %s is available",
		arc_upd_toast_latest = "[Arc Pro] Already on the latest version (%s)",
		arc_upd_toast_dedup = "[Arc Pro] Removed %d duplicate copy(ies), kept %s.",
		arc_upd_toast_dedup_lock = "[Arc Pro] Found %d duplicate file(s) in scripts/. Remove extra copies manually.",
	},
	ru = {
		arc_group_main = "Основа и Комбо",
		arc_group_field = "Купол и Спарки",
		arc_group_items = "Арсенал и Тактика",
		arc_group_update = "Автообновление",
		arc_group_farm = "Автофарм и Сплитпуш",
		arc_group_utility = "Сейв, Руны и Утилиты",
		arc_group_hud = "HUD и Тема",
		arc_group_world = "Мировые визуалы",
		arc_group_presets = "Профили",
		arc_group_share = "Экспорт и Импорт",
		arc_enable = "Включить",
		arc_enable_tip = "Главный переключатель Better Arc Warden.",
		arc_gear_extra = "Дополнительно",
		arc_debug = "Подробный лог",
		arc_debug_tip = "Пишет диагностику комбо и состояний в debug.log и кольцевой буфер.",
		arc_trace = "Трасса боевки (Combat Trace)",
		arc_trace_tip = "Пишет CAST/SKIP причины в debug.log только при смене решения (0 нагрузки при выкл).",
		arc_debug_dump = "Сохранить debug-лог",
		arc_debug_dump_tip = "Сохраняет телеметрию и до 500 последних событий в scripts/arc_pro_debug.log.",
		arc_manual_pause = "Пауза после ручного клика",
		arc_manual_pause_tip = "Приостанавливает автологику клона после ручного приказа игрока.",
		arc_umbrella_synergy = "Синергия с Last Hit Helper",
		arc_umbrella_synergy_tip = "Уступает действия при зажатой клавише встроенного Last Hit Helper.",
		arc_ks_warn = "Отключите Arc Warden в Kill Stealer",
		arc_ks_warn_tip = "Включен встроенный General -> Kill Stealer. Отключите там скиллы Арка и\nподсчет стила с руки, чтобы не сбивались тычки в комбо.",
		arc_combo_key = "Клавиша комбо",
		arc_combo_key_tip = "Удерживайте для синхронного комбо Мейна и Клона.",
		arc_combo_key_mode = "Режим клавиши комбо",
		arc_combo_key_mode_tip = "Удержание: комбо работает пока клавиша зажата. Захват: фиксирует одну видимую цель по нажатию до убийства, таймера, дистанции, повторного нажатия или ручного клика.",
		arc_ckm_capture = "Захват (цель)",
		arc_capture_ttl = "Время захвата",
		arc_capture_ttl_tip = "Максимальное время удержания одного захвата цели до автосброса.",
		arc_capture_range = "Макс. дистанция захвата",
		arc_capture_range_tip = "Сбрасывает захват, если цель ушла дальше указанной дистанции от ваших живых тел.",
		arc_hud_capture_tag = "ЗАХВАТ",
		arc_bind_combo_name = "Arc Pro: Комбо",
		arc_gear_combo = "Параметры основного комбо",
		arc_clone_combo_key = "Клавиша комбо клона",
		arc_clone_combo_key_tip = "Запускает комбо только для Tempest Double.",
		arc_bind_clone_combo_name = "Arc Pro: Комбо клона",
		arc_gear_clone_combo = "Настройки комбо клона",
		arc_clone_key_mode = "Режим клавиши клона",
		arc_clone_key_mode_tip = "Удержание: клон бьет пока зажата клавиша. Переключатель: фиксирует цель.",
		arc_ckm_hold = "Удержание",
		arc_ckm_toggle = "Переключатель",
		arc_clone_spawn_for_combo = "Призывать клона по клавише",
		arc_clone_spawn_for_combo_tip = "Автоматически призывает Tempest Double при нажатии комбо клона.",
		arc_clone_after_combo = "Добивание клоном после комбо",
		arc_clone_after_combo_tip = "Клон продолжает бить цель указанное время после отпускания клавиши комбо.",
		arc_clone_move_cursor = "Вести клона к курсору без цели",
		arc_clone_move_cursor_tip = "Двигает клона к курсору, если при зажатой клавише нет цели рядом.",
		arc_clone_auto_fight = "Клон сам атакует врагов рядом",
		arc_clone_auto_fight_tip = "Клон автоматически вступает в бой с врагами поблизости без нажатия комбо.",
		arc_clone_auto_radius = "Радиус авто-боя клона",
		arc_clone_auto_radius_tip = "Максимальная дистанция, на которой клон сам атакует ближайшего врага.",
		arc_target_mode = "Выбор цели",
		arc_target_mode_tip = "Принцип захвата врага при запуске комбо.",
		arc_gear_target = "Цель и Вижн",
		arc_tm_cursor_lock = "У курсора (фиксация)",
		arc_tm_cursor_switch = "У курсора (смена)",
		arc_tm_nearest = "Ближайший враг",
		arc_tm_lowest = "Меньше всего HP",
		arc_tm_situational = "Боевой приоритет",
		arc_target_radius = "Радиус поиска цели",
		arc_target_radius_tip = "Максимальный радиус захвата цели вокруг курсора.",
		arc_combo_mode = "Стиль исполнения",
		arc_combo_mode_tip = "Стандарт: баланс. Легит: плавные паузы. Рейдж: максимальная скорость.",
		arc_cm_std = "Стандарт",
		arc_cm_legit = "Легит (Хуманайзер)",
		arc_cm_rage = "Рейдж (Макс скорость)",
		arc_gear_timing = "Тайминги и Защита",
		arc_order_gap = "Пауза приказов на тело",
		arc_order_gap_tip = "Минимальный интервал между приказами одному юниту.",
		arc_fast_orders = "Быстрые приказы",
		arc_fast_orders_tip = "Убирает лишние задержки очереди для мгновенного прокаста.",
		arc_humanizer_safe = "Проверка Humanizer",
		arc_humanizer_safe_tip = "Учитывает Humanizer.IsSafeTarget перед атакующими кастами.",
		arc_hold_first = "Сначала контроль (Hold-First)",
		arc_hold_first_tip = "Дает Hex, Atos или Gleipnir до Flux и Spark, не давая нажать BKB.",
		arc_cc_chain = "Цепочка контроля Мейн+Клон",
		arc_cc_chain_tip = "Синхронизирует станы, хексы и сайленсы двух тел без наложения.",
		arc_respect_bkb = "Учет иммунитета к эффектам",
		arc_respect_bkb_tip = "Не тратит не-пробивающие скиллы и предметы в BKB, Rage, Blade Fury и Repel.",
		arc_respect_lotus = "Учет Lotus и Counterspell",
		arc_respect_lotus_tip = "Не кидает направленные скиллы в активный Lotus Orb или Counterspell.",
		arc_respect_bm = "Учет Blade Mail",
		arc_respect_bm_tip = "Останавливает атаки и урон в активный Blade Mail (выбор режима Полный стоп или Умный в шестеренке).",
		arc_gear_bm = "Настройки Blade Mail",
		arc_bm_mode = "Поведение против Blade Mail",
		arc_bm_mode_tip = "Полный стоп: полностью прекращает тычки и уронные скиллы в активный Blade Mail (Hex/Atos/сейвы работают). Умный: считает HP, барьеры и входящий урон.",
		arc_bmm_stop = "Полный стоп (не бить)",
		arc_bmm_smart = "Умный (по HP и щитам)",
		arc_bm_clone_ignore = "Клон игнорирует Blade Mail",
		arc_bm_clone_ignore_tip = "Разрешает клону продолжать бить и прокастить в Blade Mail, пока Мейн ждет окончания возвратки.",
		arc_flux_skip_muted = "Пропуск Flux рядом с союзником врага",
		arc_flux_skip_muted_tip = "Не тратит Flux, если в 225u от цели есть ее союзник (для сбития Линки все равно кидает).",
		arc_flux_scep_stack = "Стакать Flux со Scepter сразу",
		arc_flux_scep_stack_tip = "Кидает оба Flux сразу даже с Аганимом ради максимального урона вместо продления сайленса.",
		arc_target_summons = "Фокус жирных саммонов",
		arc_target_summons_tip = "Разрешает бить комбой медведя Lone Druid, големов Warlock, панд Brewmaster, птиц Visage и саммонов Beastmaster (призрак Venge с Аганимом фокусится всегда).",
		arc_abilities_main = "Способности в комбо",
		arc_abilities_main_tip = "Активные скиллы и их приоритет (перетаскивайте иконки).",
		arc_td_spawn_mode = "Позиция призыва клона",
		arc_td_spawn_mode_tip = "Куда призывать Tempest Double в комбо.",
		arc_td_opt = "Оптимальная дистанция атаки",
		arc_td_near_me = "Рядом с героем",
		arc_td_near_tgt = "Ближе к цели",
		arc_orbwalk = "Орбволкер и кайт",
		arc_orbwalk_tip = "Плавный шаг между тычками без срыва анимации замаха.",
		arc_gear_orbwalk = "Настройки орбволка",
		arc_keep_dist = "Дистанция кайта",
		arc_keep_dist_tip = "Желаемая дистанция до цели в процентах от дальности атаки.",
		arc_move_cursor_no_target = "Идти к курсору без цели",
		arc_move_cursor_no_target_tip = "Ведет героя к курсору, пока зажата клавиша комбо без цели.",
		arc_double_first = "Приоритет быстрого клона",
		arc_double_first_tip = "Клон действует раньше мейна, если быстрее сбивает ченнел или дает Hex.",
		arc_aoe_escape = "Выход из опасных AoE-зон",
		arc_aoe_escape_tip = "Отводит героя из опасных вражеских зон (Static Storm, Smoke Screen, Pit of Malice, Macropyre, Acid Spray) во время боя.",
		arc_dfield_key = "Клавиша двойного купола",
		arc_dfield_key_tip = "Ставит двойной пересекающийся купол и удерживает обоих внутри.",
		arc_bind_dfield_name = "Arc Pro: Двойной купол",
		arc_dfield_auto = "Авто двойной купол",
		arc_dfield_auto_tip = "Заранее ставит двойной купол до залета опасного мили-керри (Блинк, Гарпун, сближение) или при давлении нескольких физиков.",
		arc_gear_dfield = "Геометрия купола",
		arc_dfield_enemies = "Врагов для авто 2x-купола",
		arc_dfield_enemies_tip = "Сколько опасных физиков рядом (<=520u) нужно для авто-двойного купола (опасный мили-керри с прыжком и Omnislash/Duel срабатывают заранее отдельно).",
		arc_dfield_overlap = "Радиус пересечения двойного купола",
		arc_dfield_overlap_tip = "Ширина общей зоны (3-25u дает максимальное уклонение даже вплотную).",
		arc_dfield_omnislash = "Авто-купол от Omnislash и Duel",
		arc_dfield_omnislash_tip = "Ставит краевой купол против ульты Juggernaut и Legion Commander.",
		arc_dfield_stay = "Держаться внутри своего купола",
		arc_dfield_stay_tip = "Мейн и клон стараются не выходить из активного одиночного или двойного купола.",
		arc_field_mode = "Стиль одиночного купола",
		arc_field_mode_tip = "Как выбирать центр одиночного Magnetic Field в бою.",
		arc_fm_auto = "Умный авто",
		arc_fm_edge = "Стояние на границе (защита)",
		arc_fm_off = "Макс время внутри (атака)",
		arc_fm_seq = "Последовательно 100% аптайм",
		arc_field_edge_margin = "Запас от края купола",
		arc_field_edge_margin_tip = "Отступ внутрь от границы купола при защитном стоянии на краю.",
		arc_field_no_waste = "Не сливать купол на краю файта",
		arc_field_no_waste_tip = "Не ставит купол на пределе дальности, если враг убегает за один шаг.",
		arc_spark_smart = "Умный Spark Wraith",
		arc_spark_smart_tip = "Обход крипов, защита от стрейфа и точные тайминги под Eul/Astral/TP.",
		arc_gear_spark = "Алгоритм спарков",
		arc_spark_avoid_creeps = "Обход крипов",
		arc_spark_avoid_creeps_tip = "Смещает спарк вбок от цели, чтобы герой был ближе к центру, чем крипы.",
		arc_spark_strict_creeps = "Строгий пропуск при крипах",
		arc_spark_strict_creeps_tip = "Не кидает спарк, если все точки перекрыты крипами и цель не умирает.",
		arc_spark_lead = "Сила упреждения",
		arc_spark_lead_tip = "Коэффициент предикта для движущейся цели.",
		arc_spark_anti_strafe = "Анти-стрейф демпфер",
		arc_spark_anti_strafe_tip = "Снижает упреждение при резких разворотах цели, чтобы спарк не улетал мимо.",
		arc_spark_traps = "Тайминги под контроль и TP",
		arc_spark_traps_tip = "Кидает спарк точно под приземление Eul, Astral, Disruption и вражеского TP.",
		arc_spark_stagger = "Разносить спарки мейна и клона",
		arc_spark_stagger_tip = "Сдвигает второй спарк по траектории отхода, а не в одну и ту же точку.",
		arc_spark_skip_late = "Пропуск Spark в лейт-АА",
		arc_spark_skip_late_tip = "В дальности атаки пропускает Spark при Блинке + Блуторне (или после уровня/минуты), чтобы 0.3с каст не крал DPS. В Гост/Астрал/Эул/вне радиуса/на добивание все равно кидает.",
		arc_spark_skip_lvl = "Пропуск Spark после уровня",
		arc_spark_skip_lvl_tip = "Уровень героя, после которого Spark в дальности атаки пропускается (0 = только по слотам).",
		arc_spark_skip_min = "Пропуск Spark после минуты",
		arc_spark_skip_min_tip = "Минута матча, после которой Spark в дальности атаки пропускается (0 = выкл).",
		arc_spark_skip_dist = "Не кидать Spark ближе (лейт)",
		arc_spark_skip_dist_tip = "Дистанция, ближе которой в лейт-АА Spark пропускается (0 = вся дальность атаки). Дальше этого порога Spark кидается всегда.",
		arc_spark_chase_slow = "Spark в догонку (продление замедления)",
		arc_spark_chase_slow_tip = "Даже в лейт-АА кидает Spark со средней дистанции (~52% дальности атаки), когда враг без контроля начинает убегать, чтобы продлить замедление и не отпустить.",
		arc_fog_memory = "Память цели в тумане (Spark)",
		arc_fog_memory_tip = "Сколько секунд помнить цель после ухода в туман/деревья и кидать туда Spark на вижн и урон.",
		arc_use_items = "Боевые предметы",
		arc_use_items_tip = "Предметы в комбо мейна и клона (перетаскивайте для приоритета).",
		arc_linken_pop = "Сбитие Линки",
		arc_linken_pop_tip = "Скиллы и предметы, которыми можно сбивать Linken Sphere.",
		arc_item_rules = "Условия и тактика предметов",
		arc_item_rules_tip = "Тонкая настройка Blink, Pike, Manta, BKB, Ethereal Blade и активных нейтралок.",
		arc_gear_items = "Тактика предметов",
		arc_blink_mode = "Режим Blink Dagger",
		arc_blink_mode_tip = "Как использовать Блинк для сокращения дистанции в комбо.",
		arc_bm_safe = "Умный безопасный",
		arc_bm_aggr = "Агрессивный",
		arc_bm_clone = "Только клон",
		arc_bm_off = "Выкл",
		arc_blink_td_relay = "Дальний каскад Блинк + Клон",
		arc_blink_td_relay_tip = "Если цель далеко, Мейн блинкуется на максимум, сразу призывает Клона еще ближе к врагу и накидывает Спарки вдогонку.",
		arc_pike_mode = "Режим Hurricane Pike",
		arc_pike_mode_tip = "Когда автоматически применять Пику в бою.",
		arc_pm_both = "Атака и разрыв",
		arc_pm_save = "Только разрыв",
		arc_pm_manual = "Выкл",
		arc_manta_mode = "Логика Manta Style",
		arc_manta_mode_tip = "Адаптивный режим сначала снимает рут/сайленс, затем жмет в урон.",
		arc_mm_auto = "Адаптивный",
		arc_mm_dispel = "Только диспел",
		arc_mm_off = "Всегда в урон",
		arc_mm_disabled = "Выкл",
		arc_manta_main = "Жать Манту на основном герое",
		arc_manta_main_tip = "Разрешает Мейну жать Manta в атаку (выкл = беречь Манту мейна только под диспел/Доджер, пока клон жмет сам).",
		arc_manta_in_field = "Заводить иллюзии Манты в купол",
		arc_manta_in_field_tip = "Коротким шагом заводит ближайших иллюзий Manta в активный купол без потери ДПС.",
		arc_manta_idle_push = "Отправлять свободных иллюзий Manta пушить",
		arc_manta_idle_push_tip = "После боя отправляет свободных иллюзий Manta добивать ближайших крипов или пушить ближайшую линию.",
		arc_bkb_enemies = "Мин. врагов для BKB",
		arc_bkb_enemies_tip = "Минимум врагов рядом для боевого BKB (0 = выкл, экстренный сейв работает).",
		arc_eblade_sync = "Синхронизация с Ethereal Blade",
		arc_eblade_sync_tip = "Придерживает Dagon и Shiva на обоих телах до прилета снаряда E-Blade.",
		arc_use_neutrals = "Умные активные нейтралки",
		arc_use_neutrals_tip = "Автоматически применяет поддерживаемые активные нейтралки (сейв, догнать, эскейп, урон, мана).",
		arc_bt_hex_mode = "Bloodthorn под Hex",
		arc_bt_hex_mode_tip = "Управляет расходом Bloodthorn, пока цель в Hex или Hex уже летит.",
		arc_btm_chain = "Цепочка (после Hex)",
		arc_btm_lethal = "Только добивание",
		arc_btm_evasion = "Против уклонений",
		arc_btm_adapt = "Адаптивный",
		arc_btm_dps = "Сразу ради DPS",
		arc_btm_manual = "Только вручную",
		arc_gear_bt = "Параметры Bloodthorn",
		arc_bt_teamfight = "Поведение в массовой драке",
		arc_bt_teamfight_tip = "Переопределяет режим Bloodthorn, когда рядом два или более вражеских героя.",
		arc_bttf_same = "Как в дуэли",
		arc_bttf_chain = "Цепочка в драке",
		arc_bttf_save = "Беречь в драке",
		arc_bt_reserve_hex = "Беречь второй Hex",
		arc_bt_reserve_hex_tip = "В массовой драке оставляет второй Hex под другой канал или угрозу вместо наложения.",
		arc_bt_check_dispel = "Учитывать диспел врага",
		arc_bt_check_dispel_tip = "Проверяет готовый диспел цели перед цепочкой Bloodthorn сразу после Hex.",
		arc_bt_extend_sil = "Продлевать тишину вторым BT",
		arc_bt_extend_sil_tip = "Разрешает давать второй Bloodthorn или Orchid после окончания первой тишины.",
		arc_bt_skip_dying = "Беречь BT, если цель гибнет",
		arc_bt_skip_dying_tip = "Не тратит Bloodthorn, если подтвержденный входящий урон уже добивает цель.",
		arc_bt_min_gain = "Мин. прибавка урона",
		arc_bt_min_gain_tip = "Минимальный ожидаемый прирост урона для режимов Против уклонений и Адаптивный.",
		arc_cluster_gleipnir = "Кластерный Gleipnir",
		arc_cluster_gleipnir_tip = "Сдвигает центр Gleipnir, чтобы зацепить несколько врагов без потери главной цели.",
		arc_escape_push_key = "Отход Пикой",
		arc_escape_push_key_tip = "Толкает героя Пикой/Форсом к фонтану или курсору (и цепляет второй отскок клоном).",
		arc_bind_epush_name = "Arc Pro: Отход Пикой",
		arc_gear_escape = "Настройки отхода Пикой",
		arc_escape_use_ult = "Призывать клона для 2x-отскока",
		arc_escape_use_ult_tip = "Если клон мертв, автоматически призывает Tempest Double для второго толчка и замедления погони.",
		arc_escape_to_fountain = "Разворот к фонтану",
		arc_escape_to_fountain_tip = "Автоматически разворачивает героя в сторону своей базы (выкл = толкать к курсору).",
		arc_farm_key = "Клавиша автофарма",
		arc_farm_key_tip = "Включает и выключает автономный сплитпуш и фарм клоном.",
		arc_bind_farm_name = "Arc Pro: Автофарм",
		arc_idle_mode = "Поведение клона",
		arc_idle_mode_tip = "Что делает клон, когда не зажаты клавиши комбо.",
		arc_gear_idle = "Простой и Руны",
		arc_im_manual = "Ручное",
		arc_im_escort = "Сопровождать",
		arc_im_farm = "Автофарм",
		arc_idle_delay = "Задержка авто-старта",
		arc_idle_delay_tip = "Через сколько секунд простоя клон сам переходит к фарму.",
		arc_farm_lane_mode = "Выбор линии",
		arc_farm_lane_mode_tip = "Как клон выбирает лучшую линию для пуша.",
		arc_flm_smart = "Умный (выгода)",
		arc_flm_max = "Самая дальняя",
		arc_flm_min = "Ближайшая",
		arc_flm_def = "Защита базы",
		arc_farm_jungle = "Фарм леса",
		arc_farm_jungle_tip = "Зачищает ближайшие лесные кемпы, пока нет выгодной волны.",
		arc_gear_jungle = "Настройки леса",
		arc_farm_ancients = "Фармить Древних",
		arc_farm_ancients_tip = "Разрешает клону заходить на эншентов при достаточном уровне.",
		arc_farm_tp = "ТП в фарме",
		arc_farm_tp_tip = "Телепортирует клона на дальние волны при реальной экономии времени.",
		arc_gear_tp = "Настройки ТП",
		arc_farm_tp_bot_only = "Только с Boots of Travel",
		arc_farm_tp_bot_only_tip = "Не тратит обычный свиток ТП до покупки Тревелов.",
		arc_farm_tp_auto = "Авто-выбор линии",
		arc_farm_tp_auto_tip = "Сам выбирает лучшую безопасную линию (отключает ручные галочки ниже).",
		arc_farm_tp_early_own = "Не забирать чужие лайны вначале",
		arc_farm_tp_early_own_tip = "До 14 минуты Авто-ТП идет только на твою линию (Мид); до 22 минуты не мешает союзным героям на чужих лайнах.",
		arc_farm_tp_top = "Линия Топ",
		arc_farm_tp_top_tip = "Разрешить клону ТП на Топ.",
		arc_farm_tp_mid = "Линия Мид",
		arc_farm_tp_mid_tip = "Разрешить клону ТП на Мид.",
		arc_farm_tp_bot = "Линия Бот",
		arc_farm_tp_bot_tip = "Разрешить клону ТП на Бот.",
		arc_farm_tp_min_ttl = "Мин. время жизни для ТП",
		arc_farm_tp_min_ttl_tip = "Сколько секунд жизни должно оставаться у клона перед ТП.",
		arc_farm_tower_push = "Пуш вышек",
		arc_farm_tower_push_tip = "Бьет открытые вышки с пачкой (купол бережет для вышек и героев, не тратит на крипов).",
		arc_gear_siege = "Вышки и Крипы",
		arc_farm_tower_deaggro = "Авто-деагро вышки",
		arc_farm_tower_deaggro_tip = "Сбрасывает агр вышки на союзного крипа при фокусе клона.",
		arc_farm_tp_spark = "Спарк в ТП врага на вышку",
		arc_farm_tp_spark_tip = "Ставит спарк в точку прилета врага на пушимую вышку и отходит.",
		arc_farm_fight_1v1 = "Боевой ответ по угрозе",
		arc_farm_fight_1v1_tip = "Клон принимает бой при сплитпуше, если оценка урона и выживаемости в его пользу (включая слабых саппортов).",
		arc_farm_last_stand = "Биться до конца, если не уйти",
		arc_farm_last_stand_tip = "Если клон точно не успеет уйти живым или скоро исчезнет сам, он отдает весь прокаст вместо бегства.",
		arc_farm_retreat_gank = "Оценка угрозы и отход",
		arc_farm_retreat_gank_tip = "Оценивает входящий урон, сейвы и остаток времени жизни клона: драться, отступать или биться до конца.",
		arc_gear_gank = "Реакция на врагов",
		arc_farm_spark_ranged = "Умный Spark по дальнику",
		arc_farm_spark_ranged_tip = "Считает точный урон Spark + тычек по дальнику и сразу переключает клона, когда добивание гарантировано.",
		arc_farm_auto_rune = "Авто-подбор рун клоном",
		arc_farm_auto_rune_tip = "Клон сам забирает ближайшие руны для постоянных статов Runic Infusion.",
		arc_escort_camp = "Ближний лес в Эскорте",
		arc_escort_camp_tip = "В режиме Сопровождения зачищает ближайший безопасный кемп, пока герой в безопасности и клон свободен.",
		arc_escort_camp_rad = "Радиус кемпа в Эскорте",
		arc_escort_camp_rad_tip = "Максимальное расстояние от основного героя для безопасного кемпа в Эскорте.",
		arc_farm_usage = "Скиллы и предметы в фарме",
		arc_farm_usage_tip = "Что клону разрешено жать по пачкам крипов и вышкам.",
		arc_save_me_key = "Клон, спаси меня",
		arc_save_me_key_tip = "Клон применяет защитные предметы на основного героя.",
		arc_bind_save_name = "Arc Pro: Спаси меня",
		arc_save_auto = "Автосейв клоном",
		arc_save_auto_tip = "Клон сам кидает сейвы на мейна при падении здоровья.",
		arc_gear_save = "Настройки сейва",
		arc_save_hp_pct = "Порог HP автосейва",
		arc_save_hp_pct_tip = "Процент здоровья мейна, ниже которого срабатывает автосейв.",
		arc_save_items = "Предметы сейва",
		arc_save_items_tip = "Какие предметы клон кидает на мейна (перетаскивайте для приоритета).",
		arc_auto_midas_main = "Авто-Мидас (Герой)",
		arc_auto_midas_main_tip = "Автоматически жмет Hand of Midas в самого жирного по опыту крипа.",
		arc_auto_midas_clone = "Авто-Мидас (Клон)",
		arc_auto_midas_clone_tip = "Клон сам жмет Hand of Midas в лучшего крипа рядом.",
		arc_clone_support = "Поддержка и диспел клона",
		arc_clone_support_tip = "Авто-передача Linken, бафф Solar Crest и снятие сна Bane.",
		arc_gear_support = "Настройки поддержки",
		arc_auto_linken = "Авто-передача Linken",
		arc_auto_linken_tip = "Клон автоматически вешает Linken Sphere на основного героя.",
		arc_auto_solar = "Помощник Solar Crest",
		arc_auto_solar_tip = "Клон вешает Solar Crest на основного героя в бою.",
		arc_before_death = "Прощальный дар клона",
		arc_before_death_tip = "Перед исчезновением клон вешает Mjollnir, Linken, Solar, Glimmer или жмет Manta.",
		arc_auto_unsleep = "Авто-пробуждение (Nightmare)",
		arc_auto_unsleep_tip = "Клон атакует спящего основного героя, чтобы сбить сон Bane.",
		arc_clone_ks = "Авто-добивание клоном",
		arc_clone_ks_tip = "Клон добивает лоу-ХП врагов Дагоном или Spark Wraith.",
		arc_rune_pull = "Притяжка рун",
		arc_rune_pull_tip = "Притягивает ближайшую руну радиусом Magnetic Field, когда безопасно.",
		arc_gear_rune = "Помощник рун и таймеры",
		arc_rune_click_cast = "Кликабельный маркер притяжки",
		arc_rune_click_cast_tip = "Показывает динамическую точку притяжки у активных рун и ставит купол по клику.",
		arc_rune_alt_only = "Маркеры рун только по Alt",
		arc_rune_alt_only_tip = "Показывает маркеры притяжки рун только при зажатом Alt.",
		arc_rune_cutoff_min = "Скрывать маркеры после мин",
		arc_rune_cutoff_min_tip = "Скрывает маркеры притяжки рун после указанной минуты (0 = всегда показывать).",
		arc_rune_remind_sec = "Упреждение таймера рун",
		arc_rune_remind_sec_tip = "За сколько секунд до появления руны силы, воды или богатства предупреждать.",
		arc_anti_init = "Телохранитель",
		arc_anti_init_tip = "Перехватывает хук Пуджа, перекат Земли, стрелу Мираны, хукшот Клока и выстрел Худвинк клоном или ультой.",
		arc_gear_anti_init = "Настройки телохранителя",
		arc_ai_hook = "Блок хука Pudge",
		arc_ai_hook_tip = "Подставляет живого клона или призывает Tempest Double на траекторию Meat Hook.",
		arc_ai_hook_allies = "Спасать союзников от хука",
		arc_ai_hook_allies_tip = "Перехватывает вражеские хуки, летящие и в тиммейтов рядом.",
		arc_ai_roll = "Блок переката Earth Spirit",
		arc_ai_roll_tip = "Перекрывает Rolling Boulder клоном или призывом Tempest Double.",
		arc_air_off = "Выкл",
		arc_air_in = "Катится на нас",
		arc_air_out = "Только побег",
		arc_air_both = "В обе стороны",
		arc_ai_skillshots = "Блок Arrow / Hookshot / Shot",
		arc_ai_skillshots_tip = "Перехватывает Sacred Arrow Мираны, Hookshot Клока и Sharpshooter Худвинк.",
		arc_ai_use_ult = "Призывать Tempest Double",
		arc_ai_use_ult_tip = "Тратит ульт для блока, если живой клон не успевает (выкл = только живым клоном).",
		arc_ui_style = "Стиль HUD",
		arc_ui_style_tip = "Оформление панелей с синхронизацией темы и блюра Umbrella.",
		arc_st_min = "Минимализм",
		arc_st_cls = "Классика",
		arc_st_glow = "Свечение",
		arc_st_arc = "Энергия Арка",
		arc_hide_under_menu = "Скрывать HUD под меню",
		arc_hide_under_menu_tip = "Прячет панели скрипта, пока открыто меню Umbrella.",
		arc_hud_ctrl_drag = "Перетаскивание через Ctrl",
		arc_hud_ctrl_drag_tip = "Защита от случайного смещения панелей в замесе.",
		arc_clone_panel = "Панель статуса клона",
		arc_clone_panel_tip = "Показывает состояние, таймер жизни, HP/MP и КД предметов клона.",
		arc_gear_cpanel = "Настройки панели клона",
		arc_clone_panel_scale = "Масштаб панели",
		arc_clone_panel_scale_tip = "Размер панели статуса клона в процентах.",
		arc_hud_farm_ctrl = "Панель маршрута фарма",
		arc_hud_farm_ctrl_tip = "Добавляет опциональную раскрывающуюся полоску под панелью клона для переключения Авто, Топ, Мид, Бот и Леса в один клик.",
		arc_kb_panel = "Панель биндов",
		arc_kb_panel_tip = "Показывает активные клавиши Arc Pro и встроенные бинды Umbrella.",
		arc_gear_kbpanel = "Настройки панели биндов",
		arc_kb_only_active = "Только активные",
		arc_kb_only_active_tip = "Показывать только зажатые или включенные бинды.",
		arc_kb_umbrella = "Показывать бинды Umbrella",
		arc_kb_umbrella_tip = "Отображать также Last Hit Helper и другие бинды чита.",
		arc_kb_scale = "Масштаб биндов",
		arc_kb_scale_tip = "Размер панели биндов в процентах.",
		arc_inv_badges = "Бейджи инвентаря",
		arc_inv_badges_tip = "Кликабельные метки ВКЛ/ВЫКЛ поверх 6 слотов инвентаря.",
		arc_gear_inv = "Настройки бейджей",
		arc_inv_ctrl = "Клик по слоту через Ctrl",
		arc_inv_ctrl_tip = "Переключать предмет по слоту инвентаря только при зажатом Ctrl.",
		arc_hud_toasts = "Кликабельные уведомления",
		arc_hud_toasts_tip = "Компактные карточки справа (ЛКМ переносит камеру, ПКМ скрывает).",
		arc_vis_spark = "Таймеры и кольца спарков",
		arc_vis_spark_tip = "Рисует радиусы активации и обратный отсчет Spark Wraith.",
		arc_vis_field = "Купола и зона двойного купола",
		arc_vis_field_tip = "Показывает радиус, таймер купола и безопасную линзу двойного купола.",
		arc_vis_rune_ring = "Кольцо притяжки рун",
		arc_vis_rune_ring_tip = "Показывает радиус притяжки рун Magnetic Field вокруг героя.",
		arc_vis_target = "Подсветка захвата цели",
		arc_vis_target_tip = "Подсветка текущей цели комбо и линии наведения от мейна и клона.",
		arc_vis_clone_head = "Статус над клоном и у курсора",
		arc_vis_clone_head_tip = "Показывает режим над клоном и предупреждения у курсора вне экрана.",
		arc_vis_rune_remind = "Напоминание о рунах",
		arc_vis_rune_remind_tip = "Предупреждает до появления рун воды, силы и богатства.",
		arc_cfg_profile = "Профиль",
		arc_cfg_profile_tip = "Выберите встроенный пресет (Standard, Legit, Rage) или свой профиль.",
		arc_pre_std = "Стандарт",
		arc_pre_legit = "Легит",
		arc_pre_rage = "Рейдж",
		arc_cfg_load = "Загрузить профиль",
		arc_cfg_load_tip = "Применяет выбранный профиль без сброса ваших биндов.",
		arc_cfg_save = "Сохранить в выбранный",
		arc_cfg_save_tip = "Перезаписывает выбранный пользовательский профиль текущими настройками.",
		arc_cfg_name = "Имя нового профиля",
		arc_cfg_name_tip = "Введите имя и нажмите Сохранить как новый.",
		arc_cfg_save_as = "Сохранить как новый",
		arc_cfg_save_as_tip = "Создает новый профиль из текущих настроек.",
		arc_cfg_delete = "Удалить профиль",
		arc_cfg_delete_tip = "Удаляет выбранный пользовательский профиль (встроенные защищены).",
		arc_cfg_reset = "Сбросить на Standard",
		arc_cfg_reset_tip = "Возвращает все боевые, фарм и визуальные настройки к Standard.",
		arc_cfg_status_lbl = "Готово",
		arc_cfg_code = "Код профиля (AWP2/AWP1)",
		arc_cfg_code_tip = "Вставьте код AWP2 или AWP1 для импорта или скопируйте экспортированный со списками.",
		arc_cfg_export = "Экспорт кода",
		arc_cfg_export_tip = "Генерирует компактный код AWP2 со всеми 5 списками приоритетов и проверкой CRC16.",
		arc_cfg_import = "Импорт кода",
		arc_cfg_import_tip = "Проверяет CRC16 и безопасно импортирует код AWP2 или старый AWP1.",
		arc_cfg_st_loaded = "Загружен: %s",
		arc_cfg_st_saved = "Сохранен: %s",
		arc_cfg_st_deleted = "Удален: %s",
		arc_cfg_st_protected = "Встроенный пресет защищен от перезаписи",
		arc_cfg_st_bad_name = "Введите корректное имя профиля",
		arc_cfg_st_exported = "Экспортирован (%d симв.)",
		arc_cfg_st_imported = "Импортирован: %s",
		arc_cfg_st_bad_code = "Неверный или поврежденный код профиля",
		arc_cfg_st_partial = "Импорт (списки сохранены): %s",
		arc_cfg_st_renamed = "Импортирован как копия: %s",
		arc_hud_no_mana = "МАЛО MP",
		arc_hud_not_learned = "НЕТ R",
		arc_hud_mode_farm_paused = "ФАРМ ПАУЗА",
		arc_hud_sec_int_fmt = "%dс",
		arc_kb_more = "еще %d",
		arc_toast_log_fail = "Ошибка записи debug-лога",
		arc_hud_clone_title = "КЛОН",
		arc_hud_ready = "ГОТОВ",
		arc_hud_cd_fmt = "КД %.0fс",
		arc_hud_sec_fmt = "%.1fс",
		arc_hud_mode_farm_on = "ФАРМ ВКЛ",
		arc_hud_mode_farm_off = "ФАРМ ВЫКЛ",
		arc_hud_mode_escort = "ЭСКОРТ",
		arc_hud_fd_auto = "АВТО",
		arc_hud_fd_top = "ТОП",
		arc_hud_fd_mid = "МИД",
		arc_hud_fd_bot = "БОТ",
		arc_hud_fd_jgl = "ЛЕС",
		arc_hud_fd_off = "ВЫКЛ",
		arc_hud_st_dead = "МЕРТВ",
		arc_hud_st_idle = "ОЖИДАНИЕ",
		arc_hud_st_combo = "КОМБО",
		arc_hud_st_farm = "АВТОФАРМ",
		arc_hud_st_dfield = "2X КУПОЛ",
		arc_hud_st_push = "ПУШ",
		arc_hud_st_manual = "РУЧНОЙ",
		arc_hud_st_retreat = "ОТХОД",
		arc_hud_st_laststand = "ДО КОНЦА",
		arc_hud_st_save = "СЕЙВ",
		arc_hud_st_block = "БЛОК",
		arc_hud_st_rune = "РУНА",
		arc_hud_lens_lbl = "ЗОНА 2X",
		arc_badge_on = "ВКЛ",
		arc_badge_off = "ВЫКЛ",
		arc_kb_hdr = "БИНДЫ",
		arc_kb_empty = "Бинды не назначены",
		arc_kb_sec_arc = "ARC PRO",
		arc_kb_sec_umb = "UMBRELLA",
		arc_kb_st_hold = "ЗАЖАТ",
		arc_kb_st_on = "ВКЛ",
		arc_kb_u_aggro = "Агр крипов",
		arc_kb_u_deaggro = "Деагр крипов",
		arc_kb_u_block = "Блок крипов",
		arc_kb_u_lasthit = "Ластхит хелпер",
		arc_kb_u_stack = "Авто-стак",
		arc_kb_u_dodger = "Доджер",
		arc_kb_u_ks = "Киллстилер",
		arc_kb_u_smoke = "Быстрый смок",
		arc_kb_u_blink = "Спам блинка",
		arc_kb_u_ill_j = "Иллюзии в лес",
		arc_kb_u_ill_l = "Иллюзии на лайн",
		arc_kb_u_abuse = "Абуз купола",
		arc_rune_power = "РУНА СИЛЫ",
		arc_rune_water = "РУНА ВОДЫ",
		arc_rune_bounty = "БОГАТСТВО",
		arc_toast_gank_ttl = "На клона напали",
		arc_toast_gank_sub = "Клик для камеры",
		arc_toast_rune_sub = "Через %d сек.",
		arc_toast_log_saved = "Debug-лог сохранен",
		arc_toast_log_empty = "Буфер лога пуст",
		arc_upd_mode = "Режим",
		arc_upd_mode_tip = "Спрашивать: показывает карточку. Авто: ставит сам в меню. Выкл: вручную.",
		arc_upd_m_ask = "Спрашивать",
		arc_upd_m_auto = "Авто",
		arc_upd_m_off = "Выкл",
		arc_upd_status_lbl = "v1.0.0",
		arc_upd_check = "Проверить / Обновить",
		arc_upd_check_tip = "Проверить новую версию на GitHub и открыть карточку обновления.",
		arc_upd_changelog = "Что нового",
		arc_upd_changelog_tip = "Открыть краткий список изменений текущей версии.",
		arc_upd_reload = "Перезагрузить скрипты",
		arc_upd_reload_tip = "Перезагрузить скрипты Umbrella для применения обновления.",
		arc_upd_st_idle = "%s (последняя)",
		arc_upd_st_checking = "%s (проверка...)",
		arc_upd_st_downloading = "Скачивание %s...",
		arc_upd_st_avail = "Доступна %s",
		arc_upd_st_ready = "Готова %s (релоад)",
		arc_upd_st_err = "%s (нет ответа)",
		arc_upd_st_nowrite = "%s (ошибка записи)",
		arc_upd_st_off = "%s (авто выкл)",
		arc_upd_st_dup = "%s (дубликаты: %d)",
		arc_upd_st_local = "%s (локальная)",
		arc_upd_card_title = "Better Arc Warden",
		arc_upd_card_sub_avail = "Доступно обновление",
		arc_upd_card_sub_done = "Установлено",
		arc_upd_card_sub_cur = "Что нового",
		arc_upd_card_dl = "Скачиваем обновление...",
		arc_upd_card_ready = "Обновление готово. Перезагрузите скрипты.",
		arc_upd_card_fallback = "Улучшения стабильности и новые функции.",
		arc_upd_btn_update = "Обновить",
		arc_upd_btn_later = "Позже",
		arc_upd_btn_skip = "Пропустить",
		arc_upd_btn_reload = "Перезагрузить",
		arc_upd_btn_ok = "Понятно",
		arc_upd_toast_ready = "[Arc Pro] Обновлен до %s! Перезагрузка...",
		arc_upd_toast_avail = "[Arc Pro] Доступна новая версия %s",
		arc_upd_toast_latest = "[Arc Pro] У вас уже последняя версия (%s)",
		arc_upd_toast_dedup = "[Arc Pro] Удалены дубликаты (%d шт.), оставлен %s.",
		arc_upd_toast_dedup_lock = "[Arc Pro] Найдены дубликаты (%d шт.) в scripts/. Удалите лишние копии вручную.",
	},
})

local UI = localization.WrapLibrary(Menu)
local L = localization.Get

local K = {
	HERO_NAME = "npc_dota_hero_arc_warden",
	HERO_ICON = "panorama/images/heroes/icons/npc_dota_hero_arc_warden_png.vtex_c",
	TAB_NAME = "Arc Pro",
	SCRIPT_TITLE = "Better Arc Warden",
	DB_KEY = "arc_pro",
	FINGERPRINT_KEY = "arc_group_main",
	VERSION = "v1.0.1",
	DUP_GUARD_MIN_VER = { 1, 0, 0 },
	CHANGELOG = {
		ru = {
			"Фикс срыва Bloodthorn и других 0-cp предметов в режиме Рейдж: шифт-очередь бурста больше не отменяется ранним кастом Tempest Double или скиллов до тика сервера (спасибо expmyhead за репорт!)",
			"Поведение Bloodthorn в массовой драке теперь по умолчанию совпадает с основным режимом (Сразу ради DPS больше не сбрасывается скрыто в Цепочку при 2+ врагах рядом)",
			"Манекен в Пробе героя больше не засчитывается вторым вражеским героем для режима массовой драки Bloodthorn",
		},
		en = {
			"Fixed Bloodthorn and other 0-cp burst items getting cancelled in Rage mode by early Tempest Double / spell casts before the server tick completes (thanks expmyhead for the report!)",
			"Bloodthorn Teamfight Behavior now defaults to Same as Main Mode so Instant DPS is no longer silently overridden back to Chain when 2+ enemies are nearby",
			"Demo Hero Target Dummy is no longer counted as an extra enemy hero for Bloodthorn teamfight detection",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v1.0.1",
			ru = {
				"Фикс срыва Bloodthorn и других 0-cp предметов в режиме Рейдж: шифт-очередь бурста больше не отменяется ранним кастом Tempest Double или скиллов до тика сервера (спасибо expmyhead за репорт!)",
				"Поведение Bloodthorn в массовой драке теперь по умолчанию совпадает с основным режимом (Сразу ради DPS больше не сбрасывается скрыто в Цепочку при 2+ врагах рядом)",
				"Манекен в Пробе героя больше не засчитывается вторым вражеским героем для режима массовой драки Bloodthorn",
			},
			en = {
				"Fixed Bloodthorn and other 0-cp burst items getting cancelled in Rage mode by early Tempest Double / spell casts before the server tick completes (thanks expmyhead for the report!)",
				"Bloodthorn Teamfight Behavior now defaults to Same as Main Mode so Instant DPS is no longer silently overridden back to Chain when 2+ enemies are nearby",
				"Demo Hero Target Dummy is no longer counted as an extra enemy hero for Bloodthorn teamfight detection",
			},
		},
		{
			ver = "v1.0.0",
			ru = {
				"Полный релиз Better Arc Warden v1.0.0: комбо Мейн+Клон, гибридный Автофарм, Телохранитель, Руны и полный HUD",
				"Умный пропуск Spark в лейт-АА (Блинк+Блуторн / уровень / минута) с авто-исключением под Гост, Астрал, Эул и добивание",
				"Гибридный Автофарм и Сплитпуш клона: пачки + ближайший лес по TTL, учет урона Spark по дальникам, ТП, деагро вышек и спарк в вражеский ТП",
				"Телохранитель (блок хука Pudge, переката Earth Spirit, стрелы Mirana, Hookshot, Sharpshooter), Авто-Мидас, Авто-Сейв, Прощальный дар и Авто-притяжка рун",
				"Кликабельные бейджи инвентаря (ВКЛ/ВЫКЛ), Панель биндов, 6 слотов клона в HUD, точки и кольца притяжки рун и таймер рун у курсора",
			},
			en = {
				"Full Better Arc Warden v1.0.0 release: dual-body combo, hybrid Auto-Farm, Bodyguard Blocker, Runes and full HUD suite",
				"Smart Late-Game Spark Skip (Blink+Bloodthorn / level / minute) while still firing vs Ethereal, traps, out-of-range and lethal targets",
				"Hybrid TTL-aware Clone Auto-Farm & Split-Push: lane waves + opportunistic jungle camps, exact ranged-creep Spark math, BoT TP, tower de-aggro and enemy TP Spark watch",
				"Bodyguard Blocker (Pudge Hook, Earth Spirit Roll, Mirana Arrow, Clockwerk Hookshot, Hoodwink Sharpshooter), Auto-Midas, Auto-Save, Before-Death Gift and Auto Rune Pull",
				"Clickable 6-slot Inventory Item Badges, Keybinds Panel, live Clone 6-slot HUD icons, Rune Field Helper spots/rings and subtle cursor rune countdown",
			},
		},
	},
	UPD_MIRRORS = {
		{ name = "GitHub Raw", base = "https://raw.githubusercontent.com/Paradox-IQ/better-arc-warden/", bust = true },
		{ name = "jsDelivr GCore", base = "https://gcore.jsdelivr.net/gh/Paradox-IQ/better-arc-warden@", bust = false },
		{ name = "jsDelivr Fastly", base = "https://fastly.jsdelivr.net/gh/Paradox-IQ/better-arc-warden@", bust = false },
		{ name = "jsDelivr CDN", base = "https://cdn.jsdelivr.net/gh/Paradox-IQ/better-arc-warden@", bust = false },
	},
	UPD_FILE = "arc_pro.lua",
	UPD_MIN_BYTES = 20000,
	UPD_CHECK_SEC = 1800,
	DAGON_NAMES = { "item_dagon_5", "item_dagon_4", "item_dagon_3", "item_dagon_2", "item_dagon" },
	BLINK_NAMES = { "item_swift_blink", "item_overwhelming_blink", "item_arcane_blink", "item_blink" },
	HARD_CC_MODS = {
		"modifier_sheepstick_debuff",
		"modifier_lion_voodoo",
		"modifier_shadow_shaman_voodoo",
		"modifier_rod_of_atos_debuff",
		"modifier_gungnir_debuff",
		"modifier_bashed",
		"modifier_stunned",
	},
	SILENCE_MODS = {
		"modifier_bloodthorn_debuff",
		"modifier_orchid_malevolence_debuff",
		"modifier_silence",
	},
	INVULN_MODS = {
		"modifier_eul_cyclone",
		"modifier_invoker_tornado",
		"modifier_brewmaster_storm_cyclone",
		"modifier_obsidian_destroyer_astral_imprisonment_prison",
		"modifier_shadow_demon_disruption",
	},
	DANGER_AOE_MODS = {
		"modifier_disruptor_static_storm",
		"modifier_riki_smoke_screen",
		"modifier_abyssal_underlord_pit_of_malice_ensare",
		"modifier_jakiro_macropyre_burn",
		"modifier_alchemist_acid_spray",
		"modifier_enigma_midnight_pulse",
		"modifier_ancient_apparition_ice_vortex",
		"modifier_viper_nethertoxin",
	},
	BKB_MODS = {
		"modifier_black_king_bar_immune",
		"modifier_life_stealer_rage",
		"modifier_juggernaut_blade_fury",
		"modifier_omniknight_repel",
		"modifier_item_minotaur_horn",
		"modifier_legion_commander_press_the_attack_immunity",
		"modifier_pangolier_gyroshell",
		"modifier_huskar_life_break_charge",
		"modifier_grimstroke_scepter_buff",
	},
	PURGEABLE_ENEMY_BUFFS = {
		"modifier_ghost_state",
		"modifier_item_ethereal_blade_ethereal",
		"modifier_item_glimmer_cape_fade",
		"modifier_item_glimmer_cape_invisible",
		"modifier_item_aeon_disk_buff",
		"modifier_item_solar_crest_armor_addition",
		"modifier_item_pavise_shield",
		"modifier_item_pipe_barrier",
		"modifier_item_ash_legion_shield_barrier",
		"modifier_item_idol_of_screeauk_active",
		"modifier_item_metamorphic_mandible",
		"modifier_windrunner_windrun",
		"modifier_dark_seer_surge",
		"modifier_ember_spirit_flame_guard",
		"modifier_necrolyte_sadist_active",
		"modifier_pugna_decrepify",
		"modifier_lich_frost_shield",
		"modifier_ogre_magi_bloodlust",
		"modifier_invoker_alacrity",
		"modifier_ursa_overpower",
		"modifier_legion_commander_press_the_attack",
		"modifier_omniknight_guardian_angel",
		"modifier_treant_living_armor",
		"modifier_item_spirit_vessel_heal",
		"modifier_item_urn_heal",
	},
	HEAVY_SUMMON_PREFIXES = {
		"npc_dota_lone_druid_bear",
		"npc_dota_warlock_golem",
		"npc_dota_brewmaster_earth",
		"npc_dota_brewmaster_storm",
		"npc_dota_brewmaster_fire",
		"npc_dota_brewmaster_void",
		"npc_dota_visage_familiar",
		"npc_dota_beastmaster_boar",
		"npc_dota_beastmaster_hawk",
	},
	ESCAPE_HERO_ABILITIES = {
		npc_dota_hero_antimage = "antimage_blink",
		npc_dota_hero_queenofpain = "queenofpain_blink",
		npc_dota_hero_morphling = "morphling_waveform",
		npc_dota_hero_faceless_void = "faceless_void_time_walk",
		npc_dota_hero_puck = "puck_phase_shift",
		npc_dota_hero_ember_spirit = "ember_spirit_activate_fire_remnant",
		npc_dota_hero_storm_spirit = "storm_spirit_ball_lightning",
		npc_dota_hero_slark = "slark_pounce",
		npc_dota_hero_weaver = "weaver_time_lapse",
		npc_dota_hero_void_spirit = "void_spirit_dissimilate",
	},
	MELEE_GAPCLOSE_HEROES = {
		npc_dota_hero_phantom_assassin = true,
		npc_dota_hero_riki = true,
		npc_dota_hero_antimage = true,
		npc_dota_hero_slark = true,
		npc_dota_hero_monkey_king = true,
		npc_dota_hero_ursa = true,
		npc_dota_hero_sven = true,
		npc_dota_hero_void_spirit = true,
		npc_dota_hero_faceless_void = true,
		npc_dota_hero_juggernaut = true,
		npc_dota_hero_troll_warlord = true,
		npc_dota_hero_broodmother = true,
		npc_dota_hero_marci = true,
		npc_dota_hero_spirit_breaker = true,
		npc_dota_hero_night_stalker = true,
		npc_dota_hero_bloodseeker = true,
		npc_dota_hero_chaos_knight = true,
		npc_dota_hero_legion_commander = true,
		npc_dota_hero_life_stealer = true,
		npc_dota_hero_lycan = true,
		npc_dota_hero_meepo = true,
		npc_dota_hero_spectre = true,
		npc_dota_hero_skeleton_king = true,
		npc_dota_hero_phantom_lancer = true,
		npc_dota_hero_kez = true,
		npc_dota_hero_primal_beast = true,
		npc_dota_hero_dawnbreaker = true,
	},
	NON_STATIC_BANISH = {
		modifier_bex_engorge_victim = true,
		modifier_tusk_snowball_movement = true,
		modifier_wind_waker = true,
	},
	SPAM_CHANNELS = {
		windrunner_powershot = true,
		monkey_king_primal_spring = true,
		keeper_of_the_light_illuminate = true,
		oracle_fortunes_end = true,
		lion_mana_drain = true,
		ringmaster_impalement = true,
		bex_shriek = true,
	},
	ALLIED_BIG_CC = {
		"modifier_faceless_void_chronosphere_freeze",
		"modifier_enigma_black_hole_pull",
		"modifier_magnataur_reverse_polarity",
		"modifier_legion_commander_duel",
		"modifier_mars_arena_of_blood_leash",
	},
	FIELD_THINKER_MODS = {
		modifier_arc_warden_magnetic_field_thinker_evasion = true,
		modifier_arc_warden_magnetic_field_thinker_attack_speed = true,
	},
	FIELD_BUFF_MODS = {
		"modifier_arc_warden_magnetic_field_evasion",
		"modifier_arc_warden_magnetic_field_attack_speed",
		"modifier_arc_warden_magnetic_field_attack_range",
	},
	HUD_INV_ITEMS = {
		item_sheepstick = { w = "use_items", item = "item_sheepstick" },
		item_bloodthorn = { w = "use_items", item = "item_bloodthorn" },
		item_orchid = { w = "use_items", item = "item_orchid" },
		item_rod_of_atos = { w = "use_items", item = "item_rod_of_atos" },
		item_gungir = { w = "use_items", item = "item_gungir" },
		item_abyssal_blade = { w = "use_items", item = "item_abyssal_blade" },
		item_nullifier = { w = "use_items", item = "item_nullifier" },
		item_ethereal_blade = { w = "use_items", item = "item_ethereal_blade" },
		item_dagon = { w = "use_items", item = "item_dagon_5" },
		item_dagon_2 = { w = "use_items", item = "item_dagon_5" },
		item_dagon_3 = { w = "use_items", item = "item_dagon_5" },
		item_dagon_4 = { w = "use_items", item = "item_dagon_5" },
		item_dagon_5 = { w = "use_items", item = "item_dagon_5" },
		item_shivas_guard = { w = "use_items", item = "item_shivas_guard" },
		item_mjollnir = { w = "use_items", item = "item_mjollnir" },
		item_manta = { w = "use_items", item = "item_manta" },
		item_disperser = { w = "use_items", item = "item_disperser" },
		item_diffusal_blade = { w = "use_items", item = "item_diffusal_blade" },
		item_hurricane_pike = { w = "use_items", item = "item_hurricane_pike" },
		item_silver_edge = { w = "use_items", item = "item_silver_edge" },
		item_harpoon = { w = "use_items", item = "item_harpoon" },
		item_black_king_bar = { w = "use_items", item = "item_black_king_bar" },
		item_satanic = { w = "use_items", item = "item_satanic" },
		item_mask_of_madness = { w = "use_items", item = "item_mask_of_madness" },
		item_solar_crest = { w = "use_items", item = "item_solar_crest" },
		item_lotus_orb = { w = "use_items", item = "item_lotus_orb" },
		item_blink = { w = "blink_mode", blink = true },
		item_swift_blink = { w = "blink_mode", blink = true },
		item_overwhelming_blink = { w = "blink_mode", blink = true },
		item_arcane_blink = { w = "blink_mode", blink = true },
		item_hand_of_midas = { w = "auto_midas_main" },
		item_sphere = { w = "auto_linken" },
		item_glimmer_cape = { w = "save_items", item = "item_glimmer_cape" },
		item_pavise = { w = "save_items", item = "item_pavise" },
		item_force_staff = { w = "save_items", item = "item_force_staff" },
		item_cyclone = { w = "save_items", item = "item_cyclone" },
		item_wind_waker = { w = "save_items", item = "item_wind_waker" },
	},
	LANE_ROUTES = {
		{ { -5700, -4800 }, { -6250, 5950 }, { 4800, 5700 } },
		{ { -5300, -4900 }, { 0, 0 }, { 5200, 4800 } },
		{ { -4800, -5700 }, { 6250, -5950 }, { 5700, 4800 } },
	},
	BUILTIN_NAMES = { "Standard", "Legit", "Rage" },
	MS_DEFAULTS = {
		am = {
			w = "abilities_main",
			expanded = true,
			rows = {
				{ "arc_warden_tempest_double", "panorama/images/spellicons/arc_warden_tempest_double_png.vtex_c", true },
				{ "arc_warden_magnetic_field", "panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c", true },
				{ "arc_warden_flux", "panorama/images/spellicons/arc_warden_flux_png.vtex_c", true },
				{ "arc_warden_spark_wraith", "panorama/images/spellicons/arc_warden_spark_wraith_png.vtex_c", true },
			},
		},
		it = {
			w = "use_items",
			expanded = true,
			rows = {
				{ "item_sheepstick", "panorama/images/items/sheepstick_png.vtex_c", true },
				{ "item_bloodthorn", "panorama/images/items/bloodthorn_png.vtex_c", true },
				{ "item_orchid", "panorama/images/items/orchid_png.vtex_c", true },
				{ "item_rod_of_atos", "panorama/images/items/rod_of_atos_png.vtex_c", true },
				{ "item_gungir", "panorama/images/items/gungir_png.vtex_c", true },
				{ "item_abyssal_blade", "panorama/images/items/abyssal_blade_png.vtex_c", true },
				{ "item_nullifier", "panorama/images/items/nullifier_png.vtex_c", true },
				{ "item_ethereal_blade", "panorama/images/items/ethereal_blade_png.vtex_c", true },
				{ "item_dagon_5", "panorama/images/items/dagon_5_png.vtex_c", true },
				{ "item_shivas_guard", "panorama/images/items/shivas_guard_png.vtex_c", true },
				{ "item_mjollnir", "panorama/images/items/mjollnir_png.vtex_c", true },
				{ "item_manta", "panorama/images/items/manta_png.vtex_c", true },
				{ "item_disperser", "panorama/images/items/disperser_png.vtex_c", true },
				{ "item_diffusal_blade", "panorama/images/items/diffusal_blade_png.vtex_c", true },
				{ "item_hurricane_pike", "panorama/images/items/hurricane_pike_png.vtex_c", true },
				{ "item_blink", "panorama/images/items/blink_png.vtex_c", true },
				{ "item_silver_edge", "panorama/images/items/silver_edge_png.vtex_c", true },
				{ "item_harpoon", "panorama/images/items/harpoon_png.vtex_c", true },
				{ "item_black_king_bar", "panorama/images/items/black_king_bar_png.vtex_c", true },
				{ "item_satanic", "panorama/images/items/satanic_png.vtex_c", true },
				{ "item_mask_of_madness", "panorama/images/items/mask_of_madness_png.vtex_c", true },
				{ "item_solar_crest", "panorama/images/items/solar_crest_png.vtex_c", true },
				{ "item_lotus_orb", "panorama/images/items/lotus_orb_png.vtex_c", true },
			},
		},
		lp = {
			w = "linken_pop",
			expanded = false,
			rows = {
				{ "arc_warden_flux", "panorama/images/spellicons/arc_warden_flux_png.vtex_c", true },
				{ "item_force_staff", "panorama/images/items/force_staff_png.vtex_c", true },
				{ "item_hurricane_pike", "panorama/images/items/hurricane_pike_png.vtex_c", true },
				{ "item_rod_of_atos", "panorama/images/items/rod_of_atos_png.vtex_c", true },
				{ "item_cyclone", "panorama/images/items/cyclone_png.vtex_c", true },
				{ "item_diffusal_blade", "panorama/images/items/diffusal_blade_png.vtex_c", true },
				{ "item_disperser", "panorama/images/items/disperser_png.vtex_c", true },
				{ "item_nullifier", "panorama/images/items/nullifier_png.vtex_c", true },
				{ "item_orchid", "panorama/images/items/orchid_png.vtex_c", true },
				{ "item_bloodthorn", "panorama/images/items/bloodthorn_png.vtex_c", true },
				{ "item_ethereal_blade", "panorama/images/items/ethereal_blade_png.vtex_c", false },
				{ "item_dagon_5", "panorama/images/items/dagon_5_png.vtex_c", false },
				{ "item_sheepstick", "panorama/images/items/sheepstick_png.vtex_c", false },
			},
		},
		fu = {
			w = "farm_usage",
			expanded = true,
			rows = {
				{ "item_hand_of_midas", "panorama/images/items/hand_of_midas_png.vtex_c", true },
				{ "item_manta", "panorama/images/items/manta_png.vtex_c", true },
				{ "item_mjollnir", "panorama/images/items/mjollnir_png.vtex_c", true },
				{ "item_shivas_guard", "panorama/images/items/shivas_guard_png.vtex_c", true },
				{ "item_demonicon", "panorama/images/items/demonicon_png.vtex_c", true },
				{ "item_blink", "panorama/images/items/blink_png.vtex_c", false },
				{ "arc_warden_spark_wraith", "panorama/images/spellicons/arc_warden_spark_wraith_png.vtex_c", true },
				{ "arc_warden_magnetic_field", "panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c", true },
			},
		},
		sv = {
			w = "save_items",
			expanded = true,
			rows = {
				{ "item_sphere", "panorama/images/items/sphere_png.vtex_c", true },
				{ "item_solar_crest", "panorama/images/items/solar_crest_png.vtex_c", true },
				{ "item_pavise", "panorama/images/items/pavise_png.vtex_c", true },
				{ "item_glimmer_cape", "panorama/images/items/glimmer_cape_png.vtex_c", true },
				{ "item_ethereal_blade", "panorama/images/items/ethereal_blade_png.vtex_c", true },
				{ "item_hurricane_pike", "panorama/images/items/hurricane_pike_png.vtex_c", true },
				{ "item_force_staff", "panorama/images/items/force_staff_png.vtex_c", true },
				{ "item_cyclone", "panorama/images/items/cyclone_png.vtex_c", false },
				{ "item_wind_waker", "panorama/images/items/wind_waker_png.vtex_c", false },
				{ "item_mjollnir", "panorama/images/items/mjollnir_png.vtex_c", true },
			},
		},
	},
	BUILTIN_PROFILES = {
		Standard = {
			cm = 0, og = 50, fo = true, hs = false, hf = true, cc = true,
			rb = true, rl = true, rm = true, rmm = 0, rmc = false, fsm = false, fss = false, tsm = true, ow = false, kd = 78, df = true, ae = true,
			dfa = true, dfe = 2, dfo = 3, dfom = true, dfs = true, fm = 0, fem = 22, fnw = true,
			sp = true, sac = true, ssc = false, spl = 95, sas = true, spt = true, sps = true,
			ssl = true, ssv = 0, ssm = 0, ssd = 0, scs = true, fogm = 1.5,
			bm = 0, btr = true, pm = 0, mm = 0, mmn = true, mif = true, mip = true, bkb = 2, eb = true,
			eu = true, ef = true,
			im = 1, ft = true, fta = true, fto = true, fttop = true, ftmid = true, ftbot = true, fj = true, fa = false, f1 = true, fls = true, fr = true, fsr = true, far = true,
			ai = true, aih = true, aiha = true, air = 1, ais = true, aiu = true,
			rp = false, rcc = true, rao = false, rcm = 20, rrs = 15,
			caf = true, car = 1050, mp = 4.0, un = true, ic = false, hfc = false,
		},
		Legit = {
			cm = 1, og = 125, fo = false, hs = true, hf = true, cc = true,
			rb = true, rl = true, rm = true, rmm = 0, rmc = false, fsm = false, fss = false, tsm = false, ow = false, kd = 80, df = false, ae = false,
			dfa = true, dfe = 3, dfo = 4, dfom = true, dfs = true, fm = 0, fem = 26, fnw = true,
			sp = true, sac = true, ssc = true, spl = 90, sas = true, spt = true, sps = true,
			ssl = true, ssv = 0, ssm = 0, ssd = 0, scs = true, fogm = 1.0,
			bm = 3, btr = false, pm = 1, mm = 1, mmn = false, mif = false, mip = false, bkb = 2, eb = true,
			eu = false, ef = true,
			im = 0, ft = false, fta = true, fto = true, fttop = true, ftmid = true, ftbot = true, fj = true, fa = false, f1 = false, fls = false, fr = true, fsr = true, far = true,
			ai = false, aih = true, aiha = false, air = 0, ais = false, aiu = false,
			rp = false, rcc = false, rao = true, rcm = 16, rrs = 15,
			caf = false, car = 900, mp = 5.0, un = true, ic = false, hfc = false,
		},
		Rage = {
			cm = 2, og = 22, fo = true, hs = false, hf = true, cc = true,
			rb = true, rl = true, rm = true, rmm = 0, rmc = false, fsm = false, fss = false, tsm = true, ow = false, kd = 76, df = true, ae = true,
			dfa = true, dfe = 2, dfo = 2, dfom = true, dfs = true, fm = 0, fem = 16, fnw = true,
			sp = true, sac = true, ssc = false, spl = 98, sas = true, spt = true, sps = true,
			ssl = true, ssv = 0, ssm = 0, ssd = 0, scs = true, fogm = 2.0,
			bm = 1, btr = true, pm = 0, mm = 2, mmn = true, mif = true, mip = true, bkb = 2, eb = true,
			eu = true, ef = true,
			im = 2, ft = true, fta = true, fto = true, fttop = true, ftmid = true, ftbot = true, fj = true, fa = true, f1 = true, fls = true, fr = true, fsr = true, far = true,
			ai = true, aih = true, aiha = true, air = 3, ais = true, aiu = true,
			rp = false, rcc = true, rao = false, rcm = 0, rrs = 15,
			caf = true, car = 1200, mp = 3.0, un = true, ic = false, hfc = false,
		},
	},
}

local H = {}

function H.upd_escape_pat(s)
	return (tostring(s or ""):gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1"))
end

function H.upd_parse_ver(s)
	local t = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
	local a, b, c = t:match("^v?(%d+)%.(%d+)%.(%d+)$")
	if not a then return nil end
	return { tonumber(a), tonumber(b), tonumber(c) }
end

function H.upd_ver_cmp(va, vb)
	if not va or not vb then return nil end
	for i = 1, 3 do
		if va[i] < vb[i] then return -1 end
		if va[i] > vb[i] then return 1 end
	end
	return 0
end

function H.upd_path_safe(path)
	if type(path) ~= "string" or #path == 0 or #path > 240 then return false end
	if path:find("..", 1, true) then return false end
	for i = 1, #path do
		local b = string.byte(path, i)
		if b < 32 or b > 126 then return false end
	end
	return true
end

function H.upd_read_file(path)
	if not H.upd_path_safe(path) or not io or type(io.open) ~= "function" then return nil end
	local f = io.open(path, "rb")
	if not f then return nil end
	local data = f:read("*a")
	f:close()
	return data
end

function H.upd_archive_old_file(path, ver, bytes)
	if not H.upd_path_safe(path) or type(bytes) ~= "string" or not io or type(io.open) ~= "function" then return nil end
	local safe_v = tostring(ver or "v0"):gsub("[^%w%._%-]", "_")
	local bak_path = path .. ".old_" .. safe_v .. ".bak"
	if not H.upd_path_safe(bak_path) then return nil end
	if H.upd_read_file(bak_path) ~= nil then
		local idx = 2
		while idx <= 20 do
			local cand = path .. ".old_" .. safe_v .. "_" .. tostring(idx) .. ".bak"
			if H.upd_path_safe(cand) and H.upd_read_file(cand) == nil then
				bak_path = cand
				break
			end
			idx = idx + 1
		end
	end
	local fb = io.open(bak_path, "wb")
	if not fb then return nil end
	local ok_w = fb:write(bytes)
	local ok_f = fb:flush()
	local ok_c = fb:close()
	if ok_w and ok_f and ok_c and H.upd_read_file(bak_path) == bytes then
		return bak_path
	end
	return nil
end

function H.upd_write_file(path, content)
	if not H.upd_path_safe(path) or type(content) ~= "string" or not io or type(io.open) ~= "function" then return false end
	local orig = H.upd_read_file(path)
	local has_orig = (orig ~= nil and #orig > 0)
	local bak = path .. ".backup"
	local tmp = path .. ".tmp"
	local swap = path .. ".swap"
	local has_rm = os and type(os.remove) == "function"
	local has_rn = os and type(os.rename) == "function"
	local bak_ok = false
	if has_orig then
		local fb = io.open(bak, "wb")
		if fb then
			local ok_bw = fb:write(orig)
			local ok_bf = fb:flush()
			local ok_bc = fb:close()
			if ok_bw and ok_bf and ok_bc and H.upd_read_file(bak) == orig then
				bak_ok = true
			end
		end
		if not bak_ok then return false end
	end
	local ft = io.open(tmp, "wb")
	if not ft then return false end
	local ok_tw = ft:write(content)
	local ok_tf = ft:flush()
	local ok_tc = ft:close()
	local verify = H.upd_read_file(tmp)
	if not (ok_tw and ok_tf and ok_tc and verify == content) then
		if has_rm then os.remove(tmp) end
		return false
	end
	if not has_rn then
		if has_rm then os.remove(tmp) end
		return false
	end
	local ok_ren = os.rename(tmp, path)
	if ok_ren then
		if H.upd_read_file(path) == content then return true end
		if has_orig and bak_ok then
			if has_rm then os.remove(swap) end
			if os.rename(path, swap) and os.rename(bak, path) and H.upd_read_file(path) == orig then
				if has_rm then os.remove(swap) end
			end
		end
		return false
	end
	if not has_orig then
		if has_rm then os.remove(tmp) end
		return false
	end
	if has_rm and H.upd_read_file(swap) ~= nil then
		os.remove(swap)
	end
	if not os.rename(path, swap) then
		if has_rm then os.remove(tmp) end
		return false
	end
	if os.rename(tmp, path) and H.upd_read_file(path) == content then
		if has_rm then os.remove(swap) end
		return true
	end
	local restored = false
	if H.upd_read_file(path) ~= nil and has_rm then
		os.remove(path)
	end
	if os.rename(swap, path) and H.upd_read_file(path) == orig then
		restored = true
	end
	if (not restored) and bak_ok then
		if os.rename(bak, path) and H.upd_read_file(path) == orig then
			restored = true
		end
	end
	if has_rm then os.remove(tmp) end
	if not restored and Log and type(Log.Write) == "function" then
		Log.Write("[Arc Pro] Update rollback failed; backup kept at: " .. bak)
	end
	return false
end

function H.upd_validate_script(body, target_ver)
	if type(body) ~= "string" or #body < K.UPD_MIN_BYTES then return false end
	if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
	if body:find("^%s*<") then return false end
	local rv = body:match('^%s*VERSION%s*=%s*"([^"]+)"') or body:match('\r?\n%s*VERSION%s*=%s*"([^"]+)"')
	local rv_t = H.upd_parse_ver(rv)
	local tv_t = H.upd_parse_ver(target_ver)
	if not rv_t or not tv_t or H.upd_ver_cmp(rv_t, tv_t) ~= 0 then return false end
	if not body:find("return%s+script%s*$") then return false end
	if type(load) == "function" then
		local chunk = load(body, K.DB_KEY .. "_upd", "t")
		if not chunk then return false end
	end
	return true
end

function H.upd_kv_get(key, def)
	if type(db) == "userdata" or type(db) == "table" then
		local v = db[K.DB_KEY .. "_" .. key]
		if v ~= nil and v ~= "" then return v end
	end
	if Config and type(Config.ReadString) == "function" then
		local cv = Config.ReadString(K.DB_KEY, key, "")
		if cv ~= nil and cv ~= "" then return cv end
	end
	return def
end

function H.upd_kv_set(key, val)
	if type(db) == "userdata" or type(db) == "table" then
		if val == nil or val == "" then
			db[K.DB_KEY .. "_" .. key] = nil
		else
			db[K.DB_KEY .. "_" .. key] = val
		end
	end
	if Config and type(Config.WriteString) == "function" then
		Config.WriteString(K.DB_KEY, key, val == nil and "" or tostring(val))
	end
end

function H.upd_can_open(path)
	if not H.upd_path_safe(path) or not io or type(io.open) ~= "function" then return false end
	local f = io.open(path, "rb")
	if not f then return false end
	f:close()
	return true
end

function H.upd_scripts_dir()
	if H.upd_can_open("scripts/" .. K.UPD_FILE) or H.upd_can_open("debug.log") or H.upd_can_open("gui.json") then
		return "scripts", "."
	end
	local dir = ""
	if Engine and type(Engine.GetCheatDirectory) == "function" then
		dir = tostring(Engine.GetCheatDirectory() or ""):gsub("\\", "/"):gsub("/+$", "")
	end
	if dir ~= "" and H.upd_path_safe(dir) and (H.upd_can_open(dir .. "/scripts/" .. K.UPD_FILE) or H.upd_can_open(dir .. "/debug.log") or H.upd_can_open(dir .. "/gui.json")) then
		return dir .. "/scripts", dir
	end
	if dir ~= "" and H.upd_path_safe(dir) then return dir .. "/scripts", dir end
	return nil, nil
end

function H.upd_is_browser_dup_name(fname)
	local low = tostring(fname or ""):lower()
	local canon_low = K.UPD_FILE:lower()
	if low == "" or low == canon_low then return false end
	local stem = canon_low:gsub("%.lua$", "")
	local esc = H.upd_escape_pat(stem)
	if low:match("^" .. esc .. "%s*%(%d+%)") then return true end
	if low:match("^" .. esc .. "[_%-]%d+%.lua$") then return true end
	if low:match("^" .. esc .. "%s*%-") then return true end
	return false
end

function H.upd_read_log_scripts(cheat_dir)
	local out = {}
	if not cheat_dir or not io or type(io.open) ~= "function" then return out end
	local log_path = (cheat_dir == "." or cheat_dir == "") and "debug.log" or (cheat_dir .. "/debug.log")
	if not H.upd_path_safe(log_path) then return out end
	local f = io.open(log_path, "rb")
	if not f then return out end
	local txt = nil
	if type(f.seek) == "function" then
		local sz = f:seek("end")
		if type(sz) == "number" then
			f:seek("set", math.max(0, sz - 65536))
			txt = f:read(65536)
		end
	end
	if not txt then txt = f:read("*a") end
	f:close()
	if type(txt) ~= "string" or #txt == 0 then return out end
	local last_pos = nil
	local from = 1
	while true do
		local p = txt:find("loaded userscripts:", from, true)
		if not p then break end
		last_pos = p + 19
		from = last_pos
	end
	if not last_pos then return out end
	local chunk = txt:sub(last_pos):gsub("\r\n", "\n"):gsub("\r", "\n")
	local started = false
	for raw in chunk:gmatch("([^\n]*)\n?") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		if line == "" then
			if started then break end
		else
			local valid = H.upd_path_safe(line) and line:find("%.lua$") and (not line:find('[/\\:%*%?"<>|]')) and (not line:find("..", 1, true))
			if not valid then
				if started then break end
			else
				started = true
				out[#out + 1] = line
			end
		end
	end
	return out
end

function H.upd_inspect_file(path, fname)
	if not H.upd_path_safe(path) or not io or type(io.open) ~= "function" then return nil end
	local f = io.open(path, "rb")
	if not f then return nil end
	local sz = nil
	local head_txt, tail_txt = nil, nil
	if type(f.seek) == "function" then
		sz = f:seek("end")
		if type(sz) == "number" then
			if sz < K.UPD_MIN_BYTES then
				f:close()
				return nil
			end
			f:seek("set", 0)
			head_txt = f:read(math.min(sz, 393216))
			f:seek("set", math.max(0, sz - 128))
			tail_txt = f:read(128)
		end
	end
	if not head_txt then
		head_txt = f:read("*a")
		tail_txt = head_txt and head_txt:sub(-128) or ""
		sz = head_txt and #head_txt or 0
	end
	f:close()
	if type(head_txt) ~= "string" or #head_txt < K.UPD_MIN_BYTES or type(tail_txt) ~= "string" then return nil end
	if not head_txt:find(K.FINGERPRINT_KEY, 1, true) then return nil end
	if not head_txt:find('HERO_NAME%s*=%s*"' .. H.upd_escape_pat(K.HERO_NAME) .. '"') then return nil end
	if not head_txt:find('DB_KEY%s*=%s*"' .. H.upd_escape_pat(K.DB_KEY) .. '"') then return nil end
	if not tail_txt:find("return%s+script%s*$") then return nil end
	local ver = head_txt:match('\r?\n%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"') or head_txt:match('^%s*VERSION%s*=%s*"(v?%d+%.%d+%.%d+)"')
	local ver_t = H.upd_parse_ver(ver) or { 0, 0, 0 }
	return {
		name = fname,
		path = path,
		size = sz,
		ver = ver or "v0.0.0",
		ver_t = ver_t,
		is_canon = (fname:lower() == K.UPD_FILE:lower()),
	}
end

function H.upd_scan_files(include_log)
	local sdir, cdir = H.upd_scripts_dir()
	if not sdir then return {} end
	local cands = {}
	local seen = {}
	local function add_cand(nm)
		if type(nm) ~= "string" or nm == "" or not H.upd_path_safe(nm) then return end
		local low = nm:lower()
		if not seen[low] then
			seen[low] = true
			cands[#cands + 1] = nm
		end
	end
	if include_log and cdir then
		local logged = H.upd_read_log_scripts(cdir)
		for i = 1, #logged do add_cand(logged[i]) end
	end
	local stem = K.UPD_FILE:gsub("%.lua$", "")
	add_cand(K.UPD_FILE)
	for i = 1, 25 do add_cand(stem .. " (" .. tostring(i) .. ").lua") end
	for i = 1, 15 do
		add_cand(stem .. "(" .. tostring(i) .. ").lua")
		add_cand(stem .. "_" .. tostring(i) .. ".lua")
		add_cand(stem .. "-" .. tostring(i) .. ".lua")
	end
	add_cand(stem .. " (1) (1).lua")
	add_cand(stem .. " - Copy.lua")
	local found = {}
	for i = 1, #cands do
		local nm = cands[i]
		local rec = H.upd_inspect_file(sdir .. "/" .. nm, nm)
		if rec then found[#found + 1] = rec end
	end
	return found
end

function H.upd_consolidate_files()
	local sdir = H.upd_scripts_dir()
	if not sdir then return 0, 0, false end
	local files = H.upd_scan_files(true)
	if #files <= 1 then return 0, 0, false end
	local best, canon, had_prefix_old = nil, nil, false
	for i = 1, #files do
		local f = files[i]
		if f.is_canon then canon = f end
		if H.upd_ver_cmp(f.ver_t, K.DUP_GUARD_MIN_VER) < 0 then had_prefix_old = true end
		if not best then
			best = f
		else
			local cmp = H.upd_ver_cmp(f.ver_t, best.ver_t)
			if cmp > 0 or (cmp == 0 and f.is_canon and not best.is_canon) then best = f end
		end
	end
	local my_ver_t = H.upd_parse_ver(K.VERSION)
	if not best or (my_ver_t and H.upd_ver_cmp(best.ver_t, my_ver_t) < 0) then
		return 0, #files, false
	end
	local canon_path = sdir .. "/" .. K.UPD_FILE
	local canon_ok = false
	local canon_bytes = nil
	if canon and H.upd_ver_cmp(canon.ver_t, best.ver_t) == 0 then
		local cb = H.upd_read_file(canon.path)
		if cb and H.upd_validate_script(cb, canon.ver) then
			canon_ok = true
			canon_path = canon.path
			canon_bytes = cb
		end
	end
	if not canon_ok then
		local src_bytes = H.upd_read_file(best.path)
		if src_bytes and H.upd_validate_script(src_bytes, best.ver) then
			if src_bytes:sub(1, 3) == "\239\187\191" then src_bytes = src_bytes:sub(4) end
			if H.upd_write_file(canon_path, src_bytes) and H.upd_read_file(canon_path) == src_bytes then
				canon_ok = true
				canon_bytes = src_bytes
			end
		end
	end
	if not canon_ok or not canon_bytes then return 0, #files - 1, false end
	local canon_low = canon_path:lower()
	local removed, locked = 0, 0
	for i = 1, #files do
		local f = files[i]
		if f.path:lower() ~= canon_low and not f.is_canon and H.upd_path_safe(f.path) then
			local fb = H.upd_read_file(f.path)
			if fb == nil then
				locked = locked + 1
				if Log and type(Log.Write) == "function" then
					Log.Write("[Arc Pro] Unreadable duplicate kept: " .. f.name .. " (" .. f.ver .. ")")
				end
			elseif fb == canon_bytes then
				if os and type(os.remove) == "function" then os.remove(f.path) end
				if H.upd_read_file(f.path) == nil then
					removed = removed + 1
					if Log and type(Log.Write) == "function" then
						Log.Write("[Arc Pro] Removed identical duplicate script: " .. f.name .. " (" .. f.ver .. ")")
					end
				else
					locked = locked + 1
					if Log and type(Log.Write) == "function" then
						Log.Write("[Arc Pro] Failed to remove duplicate script: " .. f.name)
					end
				end
			elseif H.upd_ver_cmp(f.ver_t, best.ver_t) < 0 then
				local bak_p = H.upd_archive_old_file(f.path, f.ver, fb)
				if bak_p then
					if os and type(os.remove) == "function" then os.remove(f.path) end
					if H.upd_read_file(f.path) == nil then
						removed = removed + 1
						if Log and type(Log.Write) == "function" then
							Log.Write("[Arc Pro] Archived differing old script " .. f.name .. " (" .. f.ver .. ") to " .. bak_p)
						end
					else
						locked = locked + 1
					end
				else
					locked = locked + 1
					if Log and type(Log.Write) == "function" then
						Log.Write("[Arc Pro] Kept old script (backup failed): " .. f.name .. " (" .. f.ver .. ")")
					end
				end
			else
				locked = locked + 1
				if Log and type(Log.Write) == "function" then
					Log.Write("[Arc Pro] Conflict: kept differing script " .. f.name .. " (" .. f.ver .. ")")
				end
			end
		end
	end
	local need_reload = had_prefix_old or (my_ver_t ~= nil and H.upd_ver_cmp(best.ver_t, my_ver_t) > 0)
	return removed, locked, need_reload
end

do
	local inst_key = "__" .. K.DB_KEY .. "_inst"
	local scan_key = "__" .. K.DB_KEY .. "_scan"
	local cb_mgr = _G and _G["CallbacksManager"]
	local load_gen = (type(cb_mgr) == "table" and tonumber(cb_mgr.load_count)) or 0
	local now_clk = (os and type(os.clock) == "function") and os.clock() or 0
	local prev = _G and _G[inst_key] or nil
	local same_pass = type(prev) == "table" and prev.loaded == false and prev.gen == load_gen and math.abs(now_clk - (prev.at or 0)) < 15.0
	if same_pass then
		prev.blocked = (prev.blocked or 0) + 1
		if Log and type(Log.Write) == "function" then
			Log.Write("[Arc Pro] Skipped duplicate instance (" .. K.VERSION .. "), primary " .. tostring(prev.ver or "") .. " is already active")
		end
		return {}
	end
	local scan = _G and _G[scan_key] or nil
	local disk_files = nil
	if type(scan) == "table" and scan.gen == load_gen and math.abs(now_clk - (scan.at or 0)) < 15.0 and type(scan.files) == "table" then
		disk_files = scan.files
	else
		disk_files = H.upd_scan_files(true)
		if _G then _G[scan_key] = { gen = load_gen, at = now_clk, files = disk_files } end
	end
	local my_ver_t = H.upd_parse_ver(K.VERSION)
	if my_ver_t and #disk_files >= 2 then
		for i = 1, #disk_files do
			local f = disk_files[i]
			if H.upd_ver_cmp(f.ver_t, my_ver_t) > 0 then
				if Log and type(Log.Write) == "function" then
					Log.Write("[Arc Pro] Yielding " .. K.VERSION .. " to newer file " .. f.name .. " (" .. f.ver .. ")")
				end
				return {}
			end
		end
	end
	local prev_menu = Menu and type(Menu.Find) == "function" and Menu.Find("Heroes", "Hero List", K.TAB_NAME, "Main Settings", K.FINGERPRINT_KEY, "arc_enable") ~= nil
	if prev_menu and #disk_files >= 2 then
		local shim_inst = { gen = load_gen, loaded = false, ver = K.VERSION, at = now_clk, cleanup_only = true }
		if _G then _G[inst_key] = shim_inst end
		local shim_done = false
		local shim_reload_at = nil
		return {
			OnScriptsLoaded = function()
				shim_inst.loaded = true
				if shim_done then return end
				shim_done = true
				if _G then _G[scan_key] = nil end
				local removed, locked = H.upd_consolidate_files()
				if removed > 0 then
					H.upd_kv_set("dup_cleaned", tostring(removed))
					local now_ts = (os and type(os.time) == "function") and os.time() or 0
					local last_ts = tonumber(H.upd_kv_get("dup_reload_at", 0)) or 0
					if now_ts == 0 or (now_ts - last_ts) >= 60 then
						shim_reload_at = ((os and type(os.clock) == "function") and os.clock() or 0) + 1.0
					elseif Render and type(Render.CenteredNotification) == "function" then
						Render.CenteredNotification(string.format(L("arc_upd_toast_dedup"), removed, K.UPD_FILE), 7.0)
					end
				elseif locked > 0 and Render and type(Render.CenteredNotification) == "function" then
					Render.CenteredNotification(string.format(L("arc_upd_toast_dedup_lock"), locked), 9.0)
				end
			end,
			OnUpdateEx = function()
				if not shim_reload_at then return end
				local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
				if in_game then return end
				local clk = (os and type(os.clock) == "function") and os.clock() or 0
				if clk >= shim_reload_at then
					shim_reload_at = nil
					local now_ts = (os and type(os.time) == "function") and os.time() or 0
					if now_ts > 0 then H.upd_kv_set("dup_reload_at", now_ts) end
					if Engine and type(Engine.ReloadScriptSystem) == "function" then
						Engine.ReloadScriptSystem()
					end
				end
			end,
		}
	end
	if _G then
		_G[inst_key] = { gen = load_gen, loaded = false, ver = K.VERSION, at = now_clk, cleanup_only = false }
	end
end

local ui = {}

do
	local tab = UI.Create("Heroes", "Hero List", K.TAB_NAME)
	tab:Image(K.HERO_ICON)

	local p_main = tab:Create("Main Settings")
	local g_main = p_main:Create("arc_group_main", Enum.GroupSide.Left)
	local g_field = p_main:Create("arc_group_field", Enum.GroupSide.Left)
	local g_items = p_main:Create("arc_group_items", Enum.GroupSide.Right)
	local g_upd = p_main:Create("arc_group_update", Enum.GroupSide.Right)

	ui.enable = g_main:Switch("arc_enable", true, "\u{f011}")
	ui.enable:ToolTip("arc_enable_tip")
	local g_extra = ui.enable:Gear("arc_gear_extra")
	ui.debug = g_extra:Switch("arc_debug", false, "\u{f188}")
	ui.debug:ToolTip("arc_debug_tip")
	ui.trace = g_extra:Switch("arc_trace", false, "\u{f120}")
	ui.trace:ToolTip("arc_trace_tip")
	ui.debug_dump = g_extra:Button("arc_debug_dump", function() end)
	ui.debug_dump:Icon("\u{f0c7}")
	ui.debug_dump:ToolTip("arc_debug_dump_tip")
	ui.manual_pause = g_extra:Slider("arc_manual_pause", 0.0, 20.0, 4.0, "%.1f s")
	ui.manual_pause:Icon("\u{f256}")
	ui.manual_pause:ToolTip("arc_manual_pause_tip")
	ui.umbrella_synergy = g_extra:Switch("arc_umbrella_synergy", true, "\u{f0c1}")
	ui.umbrella_synergy:ToolTip("arc_umbrella_synergy_tip")

	ui.ks_warn = g_main:Label("arc_ks_warn", "\u{f05a}")
	ui.ks_warn:ToolTip("arc_ks_warn_tip")
	ui.ks_warn:Visible(false)

	ui.combo_key = g_main:Bind("arc_combo_key", Enum.ButtonCode.KEY_NONE, "\u{f0e7}")
	ui.combo_key:ToolTip("arc_combo_key_tip")
	ui.combo_key:Properties(L("arc_bind_combo_name"))
	local g_cmb = ui.combo_key:Gear("arc_gear_combo")
	ui.combo_key_mode = g_cmb:Combo("arc_combo_key_mode", { "arc_ckm_hold", "arc_ckm_capture" }, 0)
	ui.combo_key_mode:Icon("\u{f023}")
	ui.combo_key_mode:ToolTip("arc_combo_key_mode_tip")
	ui.capture_ttl = g_cmb:Slider("arc_capture_ttl", 2.0, 10.0, 5.0, "%.1f s")
	ui.capture_ttl:Icon("\u{f017}")
	ui.capture_ttl:ToolTip("arc_capture_ttl_tip")
	ui.capture_range = g_cmb:Slider("arc_capture_range", 900, 2200, 1600, "%d")
	ui.capture_range:Icon("\u{f337}")
	ui.capture_range:ToolTip("arc_capture_range_tip")
	ui.td_spawn_mode = g_cmb:Combo("arc_td_spawn_mode", { "arc_td_opt", "arc_td_near_me", "arc_td_near_tgt" }, 0)
	ui.td_spawn_mode:Icon("\u{f3c5}")
	ui.td_spawn_mode:ToolTip("arc_td_spawn_mode_tip")
	ui.double_first = g_cmb:Switch("arc_double_first", true, "\u{f0e7}")
	ui.double_first:ToolTip("arc_double_first_tip")
	ui.move_cursor_no_target = g_cmb:Switch("arc_move_cursor_no_target", true, "\u{f245}")
	ui.move_cursor_no_target:ToolTip("arc_move_cursor_no_target_tip")

	ui.clone_combo_key = g_main:Bind("arc_clone_combo_key", Enum.ButtonCode.KEY_NONE, "\u{f24d}")
	ui.clone_combo_key:ToolTip("arc_clone_combo_key_tip")
	ui.clone_combo_key:Properties(L("arc_bind_clone_combo_name"))
	local g_cc = ui.clone_combo_key:Gear("arc_gear_clone_combo")
	ui.clone_key_mode = g_cc:Combo("arc_clone_key_mode", { "arc_ckm_hold", "arc_ckm_toggle" }, 0)
	ui.clone_key_mode:Icon("\u{f205}")
	ui.clone_key_mode:ToolTip("arc_clone_key_mode_tip")
	ui.clone_spawn_for_combo = g_cc:Switch("arc_clone_spawn_for_combo", true, "\u{f0e7}")
	ui.clone_spawn_for_combo:ToolTip("arc_clone_spawn_for_combo_tip")
	ui.clone_after_combo = g_cc:Slider("arc_clone_after_combo", 0.0, 8.0, 3.0, "%.1f s")
	ui.clone_after_combo:Icon("\u{f017}")
	ui.clone_after_combo:ToolTip("arc_clone_after_combo_tip")
	ui.clone_move_cursor = g_cc:Switch("arc_clone_move_cursor", true, "\u{f245}")
	ui.clone_move_cursor:ToolTip("arc_clone_move_cursor_tip")
	ui.clone_auto_fight = g_cc:Switch("arc_clone_auto_fight", true, "\u{f71c}")
	ui.clone_auto_fight:ToolTip("arc_clone_auto_fight_tip")
	ui.clone_auto_radius = g_cc:Slider("arc_clone_auto_radius", 400, 1600, 1050, "%d")
	ui.clone_auto_radius:Icon("\u{f1ce}")
	ui.clone_auto_radius:ToolTip("arc_clone_auto_radius_tip")

	ui.target_mode = g_main:Combo("arc_target_mode", { "arc_tm_cursor_lock", "arc_tm_cursor_switch", "arc_tm_nearest", "arc_tm_lowest", "arc_tm_situational" }, 0)
	ui.target_mode:Icon("\u{f05b}")
	ui.target_mode:ToolTip("arc_target_mode_tip")
	local g_tgt = ui.target_mode:Gear("arc_gear_target")
	ui.target_radius = g_tgt:Slider("arc_target_radius", 200, 1500, 700, "%d")
	ui.target_radius:Icon("\u{f1ce}")
	ui.target_radius:ToolTip("arc_target_radius_tip")
	ui.target_summons = g_tgt:Switch("arc_target_summons", true, "\u{f6d5}")
	ui.target_summons:ToolTip("arc_target_summons_tip")
	ui.fog_memory = g_tgt:Slider("arc_fog_memory", 0.0, 3.0, 1.5, "%.1f s")
	ui.fog_memory:Icon("\u{f070}")
	ui.fog_memory:ToolTip("arc_fog_memory_tip")

	ui.combo_mode = g_main:Combo("arc_combo_mode", { "arc_cm_std", "arc_cm_legit", "arc_cm_rage" }, 0)
	ui.combo_mode:Icon("\u{f1de}")
	ui.combo_mode:ToolTip("arc_combo_mode_tip")
	local g_tim = ui.combo_mode:Gear("arc_gear_timing")
	ui.order_gap = g_tim:Slider("arc_order_gap", 15, 200, 50, "%d ms")
	ui.order_gap:Icon("\u{f017}")
	ui.order_gap:ToolTip("arc_order_gap_tip")
	ui.fast_orders = g_tim:Switch("arc_fast_orders", true, "\u{f0e7}")
	ui.fast_orders:ToolTip("arc_fast_orders_tip")
	ui.humanizer_safe = g_tim:Switch("arc_humanizer_safe", false, "\u{f132}")
	ui.humanizer_safe:ToolTip("arc_humanizer_safe_tip")
	ui.hold_first = g_tim:Switch("arc_hold_first", true, "\u{f023}")
	ui.hold_first:ToolTip("arc_hold_first_tip")
	ui.cc_chain = g_tim:Switch("arc_cc_chain", true, "\u{f0c1}")
	ui.cc_chain:ToolTip("arc_cc_chain_tip")
	ui.respect_bkb = g_tim:Switch("arc_respect_bkb", true, "\u{f132}")
	ui.respect_bkb:ToolTip("arc_respect_bkb_tip")
	ui.respect_lotus = g_tim:Switch("arc_respect_lotus", true, "\u{f2f1}")
	ui.respect_lotus:ToolTip("arc_respect_lotus_tip")
	ui.respect_bm = g_tim:Switch("arc_respect_bm", true, "\u{f71c}")
	ui.respect_bm:ToolTip("arc_respect_bm_tip")
	local g_bm = ui.respect_bm:Gear("arc_gear_bm")
	ui.bm_mode = g_bm:Combo("arc_bm_mode", { "arc_bmm_stop", "arc_bmm_smart" }, 0)
	ui.bm_mode:Icon("\u{f05e}")
	ui.bm_mode:ToolTip("arc_bm_mode_tip")
	ui.bm_clone_ignore = g_bm:Switch("arc_bm_clone_ignore", false, "\u{f24d}")
	ui.bm_clone_ignore:ToolTip("arc_bm_clone_ignore_tip")
	ui.flux_skip_muted = g_tim:Switch("arc_flux_skip_muted", false, "\u{f0c0}")
	ui.flux_skip_muted:ToolTip("arc_flux_skip_muted_tip")
	ui.flux_scep_stack = g_tim:Switch("arc_flux_scep_stack", false, "\u{f0e7}")
	ui.flux_scep_stack:ToolTip("arc_flux_scep_stack_tip")

	ui.abilities_main = g_main:MultiSelect("arc_abilities_main", K.MS_DEFAULTS.am.rows, true)
	ui.abilities_main:DragAllowed(true)
	ui.abilities_main:ToolTip("arc_abilities_main_tip")

	ui.orbwalk = g_main:Switch("arc_orbwalk", false, "\u{f70c}")
	ui.orbwalk:ToolTip("arc_orbwalk_tip")
	local g_ow = ui.orbwalk:Gear("arc_gear_orbwalk")
	ui.keep_dist = g_ow:Slider("arc_keep_dist", 45, 95, 78, "%d%%")
	ui.keep_dist:Icon("\u{f337}")
	ui.keep_dist:ToolTip("arc_keep_dist_tip")
	ui.aoe_escape = g_ow:Switch("arc_aoe_escape", true, "\u{f3ed}")
	ui.aoe_escape:ToolTip("arc_aoe_escape_tip")

	ui.dfield_key = g_field:Bind("arc_dfield_key", Enum.ButtonCode.KEY_NONE, "\u{f3ed}")
	ui.dfield_key:ToolTip("arc_dfield_key_tip")
	ui.dfield_key:Properties(L("arc_bind_dfield_name"))
	ui.dfield_auto = g_field:Switch("arc_dfield_auto", true, "\u{f132}")
	ui.dfield_auto:ToolTip("arc_dfield_auto_tip")
	local g_df = ui.dfield_auto:Gear("arc_gear_dfield")
	ui.field_mode = g_df:Combo("arc_field_mode", { "arc_fm_auto", "arc_fm_edge", "arc_fm_off", "arc_fm_seq" }, 0)
	ui.field_mode:Icon("\u{f1de}")
	ui.field_mode:ToolTip("arc_field_mode_tip")
	ui.field_edge_margin = g_df:Slider("arc_field_edge_margin", 10, 60, 22, "%d")
	ui.field_edge_margin:Icon("\u{f337}")
	ui.field_edge_margin:ToolTip("arc_field_edge_margin_tip")
	ui.field_no_waste = g_df:Switch("arc_field_no_waste", true, "\u{f05e}")
	ui.field_no_waste:ToolTip("arc_field_no_waste_tip")
	ui.dfield_enemies = g_df:Slider("arc_dfield_enemies", 1, 5, 2, "%d")
	ui.dfield_enemies:Icon("\u{f0c0}")
	ui.dfield_enemies:ToolTip("arc_dfield_enemies_tip")
	ui.dfield_overlap = g_df:Slider("arc_dfield_overlap", 0, 25, 3, "%d")
	ui.dfield_overlap:Icon("\u{f1ce}")
	ui.dfield_overlap:ToolTip("arc_dfield_overlap_tip")
	ui.dfield_omnislash = g_df:Switch("arc_dfield_omnislash", true, "\u{f71c}")
	ui.dfield_omnislash:ToolTip("arc_dfield_omnislash_tip")
	ui.dfield_stay = g_df:Switch("arc_dfield_stay", true, "\u{f3c5}")
	ui.dfield_stay:ToolTip("arc_dfield_stay_tip")

	ui.spark_smart = g_field:Switch("arc_spark_smart", true, "\u{f0eb}")
	ui.spark_smart:ToolTip("arc_spark_smart_tip")
	local g_sp = ui.spark_smart:Gear("arc_gear_spark")
	ui.spark_avoid_creeps = g_sp:Switch("arc_spark_avoid_creeps", true, "\u{f05b}")
	ui.spark_avoid_creeps:ToolTip("arc_spark_avoid_creeps_tip")
	ui.spark_strict_creeps = g_sp:Switch("arc_spark_strict_creeps", false, "\u{f05e}")
	ui.spark_strict_creeps:ToolTip("arc_spark_strict_creeps_tip")
	ui.spark_lead = g_sp:Slider("arc_spark_lead", 0, 130, 95, "%d%%")
	ui.spark_lead:Icon("\u{f140}")
	ui.spark_lead:ToolTip("arc_spark_lead_tip")
	ui.spark_anti_strafe = g_sp:Switch("arc_spark_anti_strafe", true, "\u{f074}")
	ui.spark_anti_strafe:ToolTip("arc_spark_anti_strafe_tip")
	ui.spark_traps = g_sp:Switch("arc_spark_traps", true, "\u{f017}")
	ui.spark_traps:ToolTip("arc_spark_traps_tip")
	ui.spark_stagger = g_sp:Switch("arc_spark_stagger", true, "\u{f5fd}")
	ui.spark_stagger:ToolTip("arc_spark_stagger_tip")
	ui.spark_skip_late = g_sp:Switch("arc_spark_skip_late", true, "\u{f0e7}")
	ui.spark_skip_late:ToolTip("arc_spark_skip_late_tip")
	ui.spark_skip_lvl = g_sp:Slider("arc_spark_skip_lvl", 0, 30, 0, "%d")
	ui.spark_skip_lvl:Icon("\u{f102}")
	ui.spark_skip_lvl:ToolTip("arc_spark_skip_lvl_tip")
	ui.spark_skip_min = g_sp:Slider("arc_spark_skip_min", 0, 60, 0, "%d m")
	ui.spark_skip_min:Icon("\u{f017}")
	ui.spark_skip_min:ToolTip("arc_spark_skip_min_tip")
	ui.spark_skip_dist = g_sp:Slider("arc_spark_skip_dist", 0, 900, 0, "%d")
	ui.spark_skip_dist:Icon("\u{f337}")
	ui.spark_skip_dist:ToolTip("arc_spark_skip_dist_tip")
	ui.spark_chase_slow = g_sp:Switch("arc_spark_chase_slow", true, "\u{f70c}")
	ui.spark_chase_slow:ToolTip("arc_spark_chase_slow_tip")

	ui.use_items = g_items:MultiSelect("arc_use_items", K.MS_DEFAULTS.it.rows, true)
	ui.use_items:DragAllowed(true)
	ui.use_items:ToolTip("arc_use_items_tip")

	ui.linken_pop = g_items:MultiSelect("arc_linken_pop", K.MS_DEFAULTS.lp.rows, false)
	ui.linken_pop:DragAllowed(true)
	ui.linken_pop:ToolTip("arc_linken_pop_tip")

	ui.item_rules_lbl = g_items:Label("arc_item_rules", "\u{f1de}")
	ui.item_rules_lbl:ToolTip("arc_item_rules_tip")
	local g_ir = ui.item_rules_lbl:Gear("arc_gear_items")
	ui.blink_mode = g_ir:Combo("arc_blink_mode", { "arc_bm_safe", "arc_bm_aggr", "arc_bm_clone", "arc_bm_off" }, 0)
	ui.blink_mode:Icon("\u{f0e7}")
	ui.blink_mode:ToolTip("arc_blink_mode_tip")
	ui.blink_td_relay = g_ir:Switch("arc_blink_td_relay", true, "\u{f24d}")
	ui.blink_td_relay:ToolTip("arc_blink_td_relay_tip")
	ui.pike_mode = g_ir:Combo("arc_pike_mode", { "arc_pm_both", "arc_pm_save", "arc_pm_manual" }, 0)
	ui.pike_mode:Icon("\u{f70c}")
	ui.pike_mode:ToolTip("arc_pike_mode_tip")
	ui.manta_mode = g_ir:Combo("arc_manta_mode", { "arc_mm_auto", "arc_mm_dispel", "arc_mm_off", "arc_mm_disabled" }, 0)
	ui.manta_mode:Icon("\u{f0c0}")
	ui.manta_mode:ToolTip("arc_manta_mode_tip")
	ui.manta_main = g_ir:Switch("arc_manta_main", true, "\u{f007}")
	ui.manta_main:ToolTip("arc_manta_main_tip")
	ui.manta_in_field = g_ir:Switch("arc_manta_in_field", true, "\u{f3ed}")
	ui.manta_in_field:ToolTip("arc_manta_in_field_tip")
	ui.manta_idle_push = g_ir:Switch("arc_manta_idle_push", true, "\u{f061}")
	ui.manta_idle_push:ToolTip("arc_manta_idle_push_tip")
	ui.bkb_enemies = g_ir:Slider("arc_bkb_enemies", 0, 5, 2, "%d")
	ui.bkb_enemies:Icon("\u{f132}")
	ui.bkb_enemies:ToolTip("arc_bkb_enemies_tip")
	ui.eblade_sync = g_ir:Switch("arc_eblade_sync", true, "\u{f0e7}")
	ui.eblade_sync:ToolTip("arc_eblade_sync_tip")
	ui.use_neutrals = g_ir:Switch("arc_use_neutrals", true, "\u{f6d5}")
	ui.use_neutrals:ToolTip("arc_use_neutrals_tip")
	ui.cluster_gleipnir = g_ir:Switch("arc_cluster_gleipnir", true, "\u{f0c0}")
	ui.cluster_gleipnir:ToolTip("arc_cluster_gleipnir_tip")

	ui.bt_hex_mode = g_items:Combo("arc_bt_hex_mode", { "arc_btm_chain", "arc_btm_lethal", "arc_btm_evasion", "arc_btm_adapt", "arc_btm_dps", "arc_btm_manual" }, 0)
	ui.bt_hex_mode:Icon("\u{f135}")
	ui.bt_hex_mode:ToolTip("arc_bt_hex_mode_tip")
	local g_bt = ui.bt_hex_mode:Gear("arc_gear_bt")
	ui.bt_teamfight = g_bt:Combo("arc_bt_teamfight", { "arc_bttf_same", "arc_bttf_chain", "arc_bttf_save" }, 0)
	ui.bt_teamfight:Icon("\u{f0c0}")
	ui.bt_teamfight:ToolTip("arc_bt_teamfight_tip")
	ui.bt_reserve_hex = g_bt:Switch("arc_bt_reserve_hex", true, "\u{f3ed}")
	ui.bt_reserve_hex:ToolTip("arc_bt_reserve_hex_tip")
	ui.bt_check_dispel = g_bt:Switch("arc_bt_check_dispel", true, "\u{f0e2}")
	ui.bt_check_dispel:ToolTip("arc_bt_check_dispel_tip")
	ui.bt_extend_sil = g_bt:Switch("arc_bt_extend_sil", true, "\u{f0c1}")
	ui.bt_extend_sil:ToolTip("arc_bt_extend_sil_tip")
	ui.bt_skip_dying = g_bt:Switch("arc_bt_skip_dying", true, "\u{f54c}")
	ui.bt_skip_dying:ToolTip("arc_bt_skip_dying_tip")
	ui.bt_min_gain = g_bt:Slider("arc_bt_min_gain", 0, 500, 120, "%d")
	ui.bt_min_gain:Icon("\u{f0e7}")
	ui.bt_min_gain:ToolTip("arc_bt_min_gain_tip")

	ui.escape_push_key = g_items:Bind("arc_escape_push_key", Enum.ButtonCode.KEY_NONE, "\u{f70c}")
	ui.escape_push_key:ToolTip("arc_escape_push_key_tip")
	ui.escape_push_key:Properties(L("arc_bind_epush_name"))
	local g_esc = ui.escape_push_key:Gear("arc_gear_escape")
	ui.escape_use_ult = g_esc:Switch("arc_escape_use_ult", true, "\u{f24d}")
	ui.escape_use_ult:ToolTip("arc_escape_use_ult_tip")
	ui.escape_to_fountain = g_esc:Switch("arc_escape_to_fountain", true, "\u{f015}")
	ui.escape_to_fountain:ToolTip("arc_escape_to_fountain_tip")

	ui.upd_mode = g_upd:Combo("arc_upd_mode", { "arc_upd_m_ask", "arc_upd_m_auto", "arc_upd_m_off" }, 0)
	ui.upd_mode:Icon("\u{f021}")
	ui.upd_mode:ToolTip("arc_upd_mode_tip")
	ui.upd_status = g_upd:Label("arc_upd_status_lbl", "\u{f05a}")
	ui.upd_check = g_upd:Button("arc_upd_check", function() end)
	ui.upd_check:Icon("\u{f019}")
	ui.upd_check:ToolTip("arc_upd_check_tip")
	ui.upd_changelog = g_upd:Button("arc_upd_changelog", function() end)
	ui.upd_changelog:Icon("\u{f15c}")
	ui.upd_changelog:ToolTip("arc_upd_changelog_tip")
	ui.upd_reload = g_upd:Button("arc_upd_reload", function() end)
	ui.upd_reload:Icon("\u{f2f1}")
	ui.upd_reload:ToolTip("arc_upd_reload_tip")
	ui.upd_reload:Visible(false)

	local p_farm = tab:Create("Auto Usage")
	local g_farm = p_farm:Create("arc_group_farm", Enum.GroupSide.Left)
	local g_util = p_farm:Create("arc_group_utility", Enum.GroupSide.Right)

	ui.farm_key = g_farm:Bind("arc_farm_key", Enum.ButtonCode.KEY_NONE, "\u{f11c}")
	ui.farm_key:ToolTip("arc_farm_key_tip")
	ui.farm_key:Properties(L("arc_bind_farm_name"), nil, true)
	ui.idle_mode = g_farm:Combo("arc_idle_mode", { "arc_im_manual", "arc_im_escort", "arc_im_farm" }, 1)
	ui.idle_mode:Icon("\u{f013}")
	ui.idle_mode:ToolTip("arc_idle_mode_tip")
	local g_idl = ui.idle_mode:Gear("arc_gear_idle")
	ui.idle_delay = g_idl:Slider("arc_idle_delay", 1, 15, 3, "%d s")
	ui.idle_delay:Icon("\u{f017}")
	ui.idle_delay:ToolTip("arc_idle_delay_tip")
	ui.farm_auto_rune = g_idl:Switch("arc_farm_auto_rune", true, "\u{f3a5}")
	ui.farm_auto_rune:ToolTip("arc_farm_auto_rune_tip")
	ui.escort_camp = g_idl:Switch("arc_escort_camp", false, "\u{f1bb}")
	ui.escort_camp:ToolTip("arc_escort_camp_tip")
	ui.escort_camp_rad = g_idl:Slider("arc_escort_camp_rad", 450, 1100, 750, "%d")
	ui.escort_camp_rad:Icon("\u{f337}")
	ui.escort_camp_rad:ToolTip("arc_escort_camp_rad_tip")
	ui.farm_lane_mode = g_farm:Combo("arc_farm_lane_mode", { "arc_flm_smart", "arc_flm_max", "arc_flm_min", "arc_flm_def" }, 0)
	ui.farm_lane_mode:Icon("\u{f4d7}")
	ui.farm_lane_mode:ToolTip("arc_farm_lane_mode_tip")
	ui.farm_jungle = g_farm:Switch("arc_farm_jungle", true, "\u{f1bb}")
	ui.farm_jungle:ToolTip("arc_farm_jungle_tip")
	local g_jng = ui.farm_jungle:Gear("arc_gear_jungle")
	ui.farm_ancients = g_jng:Switch("arc_farm_ancients", false, "\u{f6d5}")
	ui.farm_ancients:ToolTip("arc_farm_ancients_tip")
	ui.farm_tp = g_farm:Switch("arc_farm_tp", true, "\u{f1d8}")
	ui.farm_tp:ToolTip("arc_farm_tp_tip")
	local g_tp = ui.farm_tp:Gear("arc_gear_tp")
	ui.farm_tp_bot_only = g_tp:Switch("arc_farm_tp_bot_only", true, "\u{f54b}")
	ui.farm_tp_bot_only:ToolTip("arc_farm_tp_bot_only_tip")
	ui.farm_tp_auto = g_tp:Switch("arc_farm_tp_auto", true, "\u{f0e8}")
	ui.farm_tp_auto:ToolTip("arc_farm_tp_auto_tip")
	ui.farm_tp_early_own = g_tp:Switch("arc_farm_tp_early_own", true, "\u{f132}")
	ui.farm_tp_early_own:ToolTip("arc_farm_tp_early_own_tip")
	ui.farm_tp_top = g_tp:Switch("arc_farm_tp_top", true, "\u{f062}")
	ui.farm_tp_top:ToolTip("arc_farm_tp_top_tip")
	ui.farm_tp_mid = g_tp:Switch("arc_farm_tp_mid", true, "\u{f061}")
	ui.farm_tp_mid:ToolTip("arc_farm_tp_mid_tip")
	ui.farm_tp_bot = g_tp:Switch("arc_farm_tp_bot", true, "\u{f063}")
	ui.farm_tp_bot:ToolTip("arc_farm_tp_bot_tip")
	ui.farm_tp_min_ttl = g_tp:Slider("arc_farm_tp_min_ttl", 4, 14, 6, "%d s")
	ui.farm_tp_min_ttl:Icon("\u{f017}")
	ui.farm_tp_min_ttl:ToolTip("arc_farm_tp_min_ttl_tip")
	ui.farm_tower_push = g_farm:Switch("arc_farm_tower_push", true, "\u{f447}")
	ui.farm_tower_push:ToolTip("arc_farm_tower_push_tip")
	local g_sg = ui.farm_tower_push:Gear("arc_gear_siege")
	ui.farm_tower_deaggro = g_sg:Switch("arc_farm_tower_deaggro", true, "\u{f3ed}")
	ui.farm_tower_deaggro:ToolTip("arc_farm_tower_deaggro_tip")
	ui.farm_tp_spark = g_sg:Switch("arc_farm_tp_spark", true, "\u{f0eb}")
	ui.farm_tp_spark:ToolTip("arc_farm_tp_spark_tip")
	ui.farm_spark_ranged = g_sg:Switch("arc_farm_spark_ranged", true, "\u{f06d}")
	ui.farm_spark_ranged:ToolTip("arc_farm_spark_ranged_tip")
	ui.farm_retreat_gank = g_farm:Switch("arc_farm_retreat_gank", true, "\u{f70c}")
	ui.farm_retreat_gank:ToolTip("arc_farm_retreat_gank_tip")
	local g_gk = ui.farm_retreat_gank:Gear("arc_gear_gank")
	ui.farm_fight_1v1 = g_gk:Switch("arc_farm_fight_1v1", true, "\u{f71c}")
	ui.farm_fight_1v1:ToolTip("arc_farm_fight_1v1_tip")
	ui.farm_last_stand = g_gk:Switch("arc_farm_last_stand", true, "\u{f54c}")
	ui.farm_last_stand:ToolTip("arc_farm_last_stand_tip")
	ui.farm_usage = g_farm:MultiSelect("arc_farm_usage", K.MS_DEFAULTS.fu.rows, true)
	ui.farm_usage:ToolTip("arc_farm_usage_tip")

	ui.save_me_key = g_util:Bind("arc_save_me_key", Enum.ButtonCode.KEY_NONE, "\u{f0fa}")
	ui.save_me_key:ToolTip("arc_save_me_key_tip")
	ui.save_me_key:Properties(L("arc_bind_save_name"))
	ui.save_auto = g_util:Switch("arc_save_auto", true, "\u{f3ed}")
	ui.save_auto:ToolTip("arc_save_auto_tip")
	local g_sv = ui.save_auto:Gear("arc_gear_save")
	ui.save_hp_pct = g_sv:Slider("arc_save_hp_pct", 15, 75, 38, "%d%%")
	ui.save_hp_pct:Icon("\u{f004}")
	ui.save_hp_pct:ToolTip("arc_save_hp_pct_tip")
	ui.save_items = g_sv:MultiSelect("arc_save_items", K.MS_DEFAULTS.sv.rows, true)
	ui.save_items:DragAllowed(true)
	ui.save_items:ToolTip("arc_save_items_tip")
	ui.anti_init = g_util:Switch("arc_anti_init", true, "\u{f132}")
	ui.anti_init:ToolTip("arc_anti_init_tip")
	local g_ai = ui.anti_init:Gear("arc_gear_anti_init")
	ui.ai_hook = g_ai:Switch("arc_ai_hook", true, "\u{f132}")
	ui.ai_hook:ToolTip("arc_ai_hook_tip")
	ui.ai_hook_allies = g_ai:Switch("arc_ai_hook_allies", true, "\u{f0c0}")
	ui.ai_hook_allies:ToolTip("arc_ai_hook_allies_tip")
	ui.ai_roll = g_ai:Combo("arc_ai_roll", { "arc_air_off", "arc_air_in", "arc_air_out", "arc_air_both" }, 1)
	ui.ai_roll:Icon("\u{f111}")
	ui.ai_roll:ToolTip("arc_ai_roll_tip")
	ui.ai_skillshots = g_ai:Switch("arc_ai_skillshots", true, "\u{f05b}")
	ui.ai_skillshots:ToolTip("arc_ai_skillshots_tip")
	ui.ai_use_ult = g_ai:Switch("arc_ai_use_ult", true, "\u{f24d}")
	ui.ai_use_ult:ToolTip("arc_ai_use_ult_tip")
	ui.rune_pull = g_util:Switch("arc_rune_pull", false, "\u{f0e7}")
	ui.rune_pull:ToolTip("arc_rune_pull_tip")
	local g_rp = ui.rune_pull:Gear("arc_gear_rune")
	ui.rune_click_cast = g_rp:Switch("arc_rune_click_cast", true, "\u{f245}")
	ui.rune_click_cast:ToolTip("arc_rune_click_cast_tip")
	ui.rune_alt_only = g_rp:Switch("arc_rune_alt_only", false, "\u{f11c}")
	ui.rune_alt_only:ToolTip("arc_rune_alt_only_tip")
	ui.rune_cutoff_min = g_rp:Slider("arc_rune_cutoff_min", 0, 60, 20, "%d m")
	ui.rune_cutoff_min:Icon("\u{f017}")
	ui.rune_cutoff_min:ToolTip("arc_rune_cutoff_min_tip")
	ui.rune_remind_sec = g_rp:Slider("arc_rune_remind_sec", 5, 30, 15, "%d s")
	ui.rune_remind_sec:Icon("\u{f0f3}")
	ui.rune_remind_sec:ToolTip("arc_rune_remind_sec_tip")
	ui.auto_midas_main = g_util:Switch("arc_auto_midas_main", true, "\u{f51e}")
	ui.auto_midas_main:ToolTip("arc_auto_midas_main_tip")
	ui.auto_midas_clone = g_util:Switch("arc_auto_midas_clone", true, "\u{f51e}")
	ui.auto_midas_clone:ToolTip("arc_auto_midas_clone_tip")
	ui.before_death = g_util:Switch("arc_before_death", true, "\u{f06b}")
	ui.before_death:ToolTip("arc_before_death_tip")
	ui.clone_ks = g_util:Switch("arc_clone_ks", true, "\u{f71c}")
	ui.clone_ks:ToolTip("arc_clone_ks_tip")
	ui.clone_support_lbl = g_util:Label("arc_clone_support", "\u{f3ed}")
	ui.clone_support_lbl:ToolTip("arc_clone_support_tip")
	local g_sup = ui.clone_support_lbl:Gear("arc_gear_support")
	ui.auto_linken = g_sup:Switch("arc_auto_linken", true, "\u{f3ed}")
	ui.auto_linken:ToolTip("arc_auto_linken_tip")
	ui.auto_solar = g_sup:Switch("arc_auto_solar", true, "\u{f185}")
	ui.auto_solar:ToolTip("arc_auto_solar_tip")
	ui.auto_unsleep = g_sup:Switch("arc_auto_unsleep", true, "\u{f186}")
	ui.auto_unsleep:ToolTip("arc_auto_unsleep_tip")

	local p_vis = tab:Create("Panel Settings")
	local g_hud = p_vis:Create("arc_group_hud", Enum.GroupSide.Left)
	local g_world = p_vis:Create("arc_group_world", Enum.GroupSide.Right)

	ui.ui_style = g_hud:Combo("arc_ui_style", { "arc_st_min", "arc_st_cls", "arc_st_glow", "arc_st_arc" }, 2)
	ui.ui_style:Icon("\u{f53f}")
	ui.ui_style:ToolTip("arc_ui_style_tip")
	ui.hide_under_menu = g_hud:Switch("arc_hide_under_menu", true, "\u{f070}")
	ui.hide_under_menu:ToolTip("arc_hide_under_menu_tip")
	ui.hud_ctrl_drag = g_hud:Switch("arc_hud_ctrl_drag", true, "\u{f047}")
	ui.hud_ctrl_drag:ToolTip("arc_hud_ctrl_drag_tip")
	ui.clone_panel = g_hud:Switch("arc_clone_panel", true, "\u{f2d0}")
	ui.clone_panel:ToolTip("arc_clone_panel_tip")
	local g_cp = ui.clone_panel:Gear("arc_gear_cpanel")
	ui.clone_panel_scale = g_cp:Slider("arc_clone_panel_scale", 75, 150, 100, "%d%%")
	ui.clone_panel_scale:Icon("\u{f065}")
	ui.clone_panel_scale:ToolTip("arc_clone_panel_scale_tip")
	ui.hud_farm_ctrl = g_hud:Switch("arc_hud_farm_ctrl", false, "\u{f279}")
	ui.hud_farm_ctrl:ToolTip("arc_hud_farm_ctrl_tip")
	ui.kb_panel = g_hud:Switch("arc_kb_panel", true, "\u{f11c}")
	ui.kb_panel:ToolTip("arc_kb_panel_tip")
	local g_kb = ui.kb_panel:Gear("arc_gear_kbpanel")
	ui.kb_only_active = g_kb:Switch("arc_kb_only_active", false, "\u{f06e}")
	ui.kb_only_active:ToolTip("arc_kb_only_active_tip")
	ui.kb_umbrella = g_kb:Switch("arc_kb_umbrella", true, "\u{f0e9}")
	ui.kb_umbrella:ToolTip("arc_kb_umbrella_tip")
	ui.kb_scale = g_kb:Slider("arc_kb_scale", 75, 150, 100, "%d%%")
	ui.kb_scale:Icon("\u{f065}")
	ui.kb_scale:ToolTip("arc_kb_scale_tip")
	ui.inv_badges = g_hud:Switch("arc_inv_badges", true, "\u{f552}")
	ui.inv_badges:ToolTip("arc_inv_badges_tip")
	local g_ib = ui.inv_badges:Gear("arc_gear_inv")
	ui.inv_ctrl = g_ib:Switch("arc_inv_ctrl", false, "\u{f11c}")
	ui.inv_ctrl:ToolTip("arc_inv_ctrl_tip")
	ui.hud_toasts = g_hud:Switch("arc_hud_toasts", true, "\u{f0f3}")
	ui.hud_toasts:ToolTip("arc_hud_toasts_tip")

	ui.vis_spark = g_world:Switch("arc_vis_spark", true, "\u{f0eb}")
	ui.vis_spark:ToolTip("arc_vis_spark_tip")
	ui.vis_field = g_world:Switch("arc_vis_field", true, "\u{f3ed}")
	ui.vis_field:ToolTip("arc_vis_field_tip")
	ui.vis_rune_ring = g_world:Switch("arc_vis_rune_ring", true, "\u{f1ce}")
	ui.vis_rune_ring:ToolTip("arc_vis_rune_ring_tip")
	ui.vis_target = g_world:Switch("arc_vis_target", true, "\u{f05b}")
	ui.vis_target:ToolTip("arc_vis_target_tip")
	ui.vis_clone_head = g_world:Switch("arc_vis_clone_head", true, "\u{f05a}")
	ui.vis_clone_head:ToolTip("arc_vis_clone_head_tip")
	ui.vis_rune_remind = g_world:Switch("arc_vis_rune_remind", true, "\u{f017}")
	ui.vis_rune_remind:ToolTip("arc_vis_rune_remind_tip")

	local p_cfg = tab:Create("Configs")
	local g_pre = p_cfg:Create("arc_group_presets", Enum.GroupSide.Left)
	local g_shr = p_cfg:Create("arc_group_share", Enum.GroupSide.Right)

	ui.cfg_profile = g_pre:Combo("arc_cfg_profile", { "arc_pre_std", "arc_pre_legit", "arc_pre_rage" }, 0)
	ui.cfg_profile:Icon("\u{f07c}")
	ui.cfg_profile:ToolTip("arc_cfg_profile_tip")
	ui.cfg_load = g_pre:Button("arc_cfg_load", function() end)
	ui.cfg_load:Icon("\u{f07c}")
	ui.cfg_load:ToolTip("arc_cfg_load_tip")
	ui.cfg_save = g_pre:Button("arc_cfg_save", function() end)
	ui.cfg_save:Icon("\u{f0c7}")
	ui.cfg_save:ToolTip("arc_cfg_save_tip")
	ui.cfg_name = g_pre:Input("arc_cfg_name", "", "\u{f304}")
	ui.cfg_name:ToolTip("arc_cfg_name_tip")
	ui.cfg_save_as = g_pre:Button("arc_cfg_save_as", function() end)
	ui.cfg_save_as:Icon("\u{f055}")
	ui.cfg_save_as:ToolTip("arc_cfg_save_as_tip")
	ui.cfg_delete = g_pre:Button("arc_cfg_delete", function() end)
	ui.cfg_delete:Icon("\u{f2ed}")
	ui.cfg_delete:ToolTip("arc_cfg_delete_tip")
	ui.cfg_reset = g_pre:Button("arc_cfg_reset", function() end)
	ui.cfg_reset:Icon("\u{f0e2}")
	ui.cfg_reset:ToolTip("arc_cfg_reset_tip")
	ui.cfg_status = g_pre:Label("arc_cfg_status_lbl", "\u{f05a}")

	ui.cfg_code = g_shr:Input("arc_cfg_code", "", "\u{f121}")
	ui.cfg_code:ToolTip("arc_cfg_code_tip")
	ui.cfg_export = g_shr:Button("arc_cfg_export", function() end)
	ui.cfg_export:Icon("\u{f0c5}")
	ui.cfg_export:ToolTip("arc_cfg_export_tip")
	ui.cfg_import = g_shr:Button("arc_cfg_import", function() end)
	ui.cfg_import:Icon("\u{f090}")
	ui.cfg_import:ToolTip("arc_cfg_import_tip")
end

local state = {
	upd = {
		st = "idle",
		latest = nil,
		err = nil,
		start_clock = os.clock(),
		busy_since = 0,
		next_tick = 0,
		last_tick = 0,
		first = true,
		reload_at = nil,
		pending_reload = false,
		force_reload = false,
		notified = nil,
		auto_shown = nil,
		last_lang = nil,
		last_mode = nil,
		checked_latest = false,
		dup_warn = nil,
		dup_reload_at = nil,
		layout_cache = nil,
		card_open = false,
		card_mode = "whatsnew",
		card_opened_at = 0,
		card_rect = nil,
		btns = {},
		mouse_down = false,
		remote_notes = nil,
		post_checked = false,
		scroll = 0,
		max_scroll = 0,
		req_id = 0,
		_stack_db_at = 0,
		_stack_db_h = 0,
		_stack_op_ep = 0,
	},
	dbg = {
		buf = {},
		head = 0,
		count = 0,
		last_msg = nil,
		last_at = 0,
	},
	trace = {
		last = {},
	},
	cfg = {
		loaded = false,
		applying = false,
		user_map = {},
		names = {},
	},
	toasts = {},
	ks_check_at = 0,
	ks_widget = nil,
	is_hero_active = false,
	was_enabled = false,
	capture_wait_up = false,
	push_wait_up = false,
	capture = nil,
	combo_press_edge = false,
	binds_hero_sig = nil,
	last_sim_tick = nil,
	last_sim_now = nil,
	last_game_time = nil,
	last_user_input_at = -99,
	last_user_main_at = -99,
	last_bg_tick = -1,
	last_illu_bg_tick = -1,
	clone_handled_tick = -1,
	rune_alert_at = -999,
	last_manta_tick_at = -99,
	last_manta_idle_at = -99,
	was_any_key_down = false,
	was_key_states = {},
	last_manta_cast_main = -99,
	last_manta_cast_clone = -99,
	bg_mode = false,
	was_in_combo = false,
	was_in_clone_combo = false,
	clone_toggle_target = nil,
	clone_manual_until = 0,
	clone_ref = nil,
	clone_born_ref = nil,
	clone_born_at = 0,
	clone_born_idx = 0,
	clone_prev_idx = 0,
	clone_dur = 18,
	clone_mode_str = "IDLE",
	enemies = {},
	enemy_list = {},
	fields = {},
	sparks = {},
	orders = {},
	atk = {},
	illu_atk = {},
	illu_owner = {},
	dp_cache = {},
	clone_in_main_combo = false,
	rune_alert_cache = nil,
	combat = {
		seq = 0,
		target = nil,
		last_target_idx_main = nil,
		last_target_idx_clone = nil,
		after_target = nil,
		after_until = 0,
		cc_reserve_until = 0,
		cc_reserve_target = nil,
		cc_reserve_seq = 0,
		sil_reserve_until = 0,
		sil_reserve_target = nil,
		sil_reserve_seq = 0,
		linken_reserve_until = 0,
		linken_reserve_target = nil,
		linken_reserve_seq = 0,
		eblade_land_at = 0,
		eblade_target = nil,
		bt_relay_until = 0,
		bt_relay_target = nil,
		last_spark_at = 0,
		last_spark_target = nil,
		last_spark_pos = nil,
		last_spark_dir_x = 0,
		last_spark_dir_y = 0,
		spent_mp = {},
		dispel_cd = {},
		save_pending = {},
		dfield = {
			active = false,
			pair_sent_at = 0,
			protect_until = 0,
			c1 = nil,
			c2 = nil,
			r = 300,
			first_sent_at = -999,
			sent_zones = {},
			anchor = nil,
		},
		pike_volley_until = {},
		invis_hold_until = {},
		ash_shield_at = 0,
		pollen_at = 0,
		kobold_at = {},
		satchel_at = {},
		widen = 0,
	},
	push = nil,
	omni = {},
	enemy_tps = {},
	farm = {
		idle_since = 0,
		pending_spark = {},
		ally_proj = {},
		danger_mem = {},
		deaggro_at = -999,
		gank_toast_at = 0,
		dest_pos = nil,
		dest_kind = nil,
		locked_creep = nil,
		last_tp_at = -999,
		empty_camps = {},
		empty_waves = {},
		macro_goal = nil,
		macro_kind = nil,
		macro_ent = nil,
		macro_at = -999,
		macro_lock_until = 0,
		macro_skip = false,
		skip_tw_until = 0,
		avoid_tw_pos = nil,
		avoid_tw_until = 0,
		scout_edge_at = 0,
		clearing_neut_x = nil,
		clearing_neut_y = nil,
		clearing_neut_at = -99,
		tp_eval_at = -999,
		lane_lock = nil,
		home_lane = nil,
		home_lane_t = { 0, 0, 0 },
		home_lane_at = -999,
		stuck_at = 0,
		stuck_dist = 1e9,
		stuck_x = 0,
		stuck_y = 0,
		pulled_rune_at = -99,
		pulled_rune_pos = nil,
		enemy_towers = {},
		enemy_towers_at = -999,
		prune_at = 0,
	},
	util = {
		last_midas_at = -999,
		last_rune_pull_at = -999,
		rune_pull_spots = {},
		last_rune_toast_key = nil,
		rune_spot_captured = false,
	},
	blocker = {
		roster_at = -999,
		has_any = false,
		has_pudge = false,
		has_es = false,
		has_mirana = false,
		has_clock = false,
		has_hood = false,
		shots = {},
		rolls = {},
		cd_cache = {},
		last_order_at = -999,
		last_pos = nil,
	},
	hud = {
		cpanel_x = nil,
		cpanel_y = nil,
		cpanel_drag = nil,
		cpanel_rect = nil,
		cpanel_farm_rect = nil,
		farm_paused_auto = false,
		farm_drawer_open = nil,
		cpanel_fd_tog_rect = nil,
		cpanel_fd_rect = nil,
		cpanel_fd_btns = {},
		cpanel_btn_down = false,
		kb_x = nil,
		kb_y = nil,
		kb_drag = nil,
		kb_rect = nil,
	},
}

local R = {
	font_b = nil,
	font_n = nil,
	imgs = {},
	tsz_cache = {},
	tsz_count = 0,
	panel_theme = nil,
	panel_theme_prev = nil,
	panel_theme_next = 0,
	panel_theme_menu = nil,
	panel_blur = nil,
	panel_blur_strength = 0,
	panel_time = 0,
	panel_dt = 0.016,
	ring_20 = nil,
	ring_pts = {},
	lower_hud_panel = nil,
	inv_rects = {},
	inv_panels = {},
	inv_rects_at = -999,
	inv_rects_w = 0,
	inv_rects_h = 0,
	inv_badge_cache = nil,
	inv_badge_cache_at = -999,
	inv_badge_unit = nil,
	inv_hits = {},
	inv_swallow_up = false,
	inv_lmb_down = false,
	inv_down = nil,
	inv_last_at = 0,
	inv_last_w = nil,
	last_blink_mode = 0,
	scr_w = 1920,
	scr_h = 1080,
	key_names = nil,
	kb_umb_defs = nil,
	kb_umb_cache = nil,
	kb_umb_probed_at = -999,
	kb_lh_cache = nil,
	kb_lh_at = -999,
	kb_entries = nil,
	kb_entries_at = -999,
	kb_anim = nil,
	rune_spot_hits = {},
}

local function refresh_disabled()
	local on = ui.enable:Get()
	ui.debug:Disabled(not on)
	ui.trace:Disabled(not on)
	ui.debug_dump:Disabled(not on)
	ui.manual_pause:Disabled(not on)
	ui.umbrella_synergy:Disabled(not on)
	ui.combo_key:Disabled(not on)
	ui.combo_key_mode:Disabled(not on)
	local cap_on = on and ui.combo_key_mode:Get() == 1
	ui.capture_ttl:Disabled(not cap_on)
	ui.capture_range:Disabled(not cap_on)
	ui.clone_combo_key:Disabled(not on)
	ui.clone_key_mode:Disabled(not on)
	ui.clone_spawn_for_combo:Disabled(not on)
	ui.clone_after_combo:Disabled(not on)
	ui.clone_move_cursor:Disabled(not on)
	ui.clone_auto_fight:Disabled(not on)
	ui.clone_auto_radius:Disabled(not (on and ui.clone_auto_fight:Get()))
	ui.target_mode:Disabled(not on)
	ui.target_radius:Disabled(not on)
	ui.combo_mode:Disabled(not on)
	ui.order_gap:Disabled(not on)
	ui.fast_orders:Disabled(not on)
	ui.humanizer_safe:Disabled(not on)
	ui.hold_first:Disabled(not on)
	ui.cc_chain:Disabled(not on)
	ui.respect_bkb:Disabled(not on)
	ui.respect_lotus:Disabled(not on)
	ui.respect_bm:Disabled(not on)
	local bm_on = on and ui.respect_bm:Get()
	ui.bm_mode:Disabled(not bm_on)
	ui.bm_clone_ignore:Disabled(not bm_on)
	ui.flux_skip_muted:Disabled(not on)
	ui.flux_scep_stack:Disabled(not on)
	ui.target_summons:Disabled(not on)
	ui.abilities_main:Disabled(not on)
	ui.td_spawn_mode:Disabled(not on)
	ui.orbwalk:Disabled(not on)
	local ow = on and ui.orbwalk:Get()
	ui.keep_dist:Disabled(not ow)
	ui.move_cursor_no_target:Disabled(not on)
	ui.double_first:Disabled(not on)
	ui.aoe_escape:Disabled(not on)
	ui.dfield_key:Disabled(not on)
	ui.dfield_auto:Disabled(not on)
	ui.dfield_enemies:Disabled(not (on and ui.dfield_auto:Get()))
	ui.dfield_overlap:Disabled(not on)
	ui.dfield_omnislash:Disabled(not on)
	ui.dfield_stay:Disabled(not on)
	ui.field_mode:Disabled(not on)
	ui.field_edge_margin:Disabled(not on)
	ui.field_no_waste:Disabled(not on)
	ui.spark_smart:Disabled(not on)
	local sp = on and ui.spark_smart:Get()
	ui.spark_avoid_creeps:Disabled(not sp)
	ui.spark_strict_creeps:Disabled(not (sp and ui.spark_avoid_creeps:Get()))
	ui.spark_lead:Disabled(not sp)
	ui.spark_anti_strafe:Disabled(not sp)
	ui.spark_traps:Disabled(not sp)
	ui.spark_stagger:Disabled(not sp)
	ui.spark_skip_late:Disabled(not on)
	local ssl = on and ui.spark_skip_late:Get()
	ui.spark_skip_lvl:Disabled(not ssl)
	ui.spark_skip_min:Disabled(not ssl)
	ui.spark_skip_dist:Disabled(not ssl)
	ui.spark_chase_slow:Disabled(not ssl)
	ui.fog_memory:Disabled(not on)
	ui.use_items:Disabled(not on)
	ui.linken_pop:Disabled(not on)
	ui.item_rules_lbl:Disabled(not on)
	ui.blink_mode:Disabled(not on)
	ui.blink_td_relay:Disabled(not (on and ui.blink_mode:Get() ~= 3))
	ui.pike_mode:Disabled(not on)
	ui.manta_mode:Disabled(not on)
	ui.manta_main:Disabled(not (on and ui.manta_mode:Get() ~= 3))
	ui.manta_in_field:Disabled(not on)
	ui.manta_idle_push:Disabled(not on)
	ui.bkb_enemies:Disabled(not on)
	ui.eblade_sync:Disabled(not on)
	ui.use_neutrals:Disabled(not on)
	ui.cluster_gleipnir:Disabled(not on)
	ui.bt_hex_mode:Disabled(not on)
	local bt_on = on and ui.bt_hex_mode:Get() ~= 5
	local btm = ui.bt_hex_mode:Get()
	ui.bt_teamfight:Disabled(not bt_on)
	ui.bt_reserve_hex:Disabled(not bt_on)
	ui.bt_check_dispel:Disabled(not bt_on)
	ui.bt_extend_sil:Disabled(not bt_on)
	ui.bt_skip_dying:Disabled(not bt_on)
	ui.bt_min_gain:Disabled(not (bt_on and (btm == 2 or btm == 3)))
	ui.escape_push_key:Disabled(not on)
	ui.escape_use_ult:Disabled(not on)
	ui.escape_to_fountain:Disabled(not on)
	ui.farm_key:Disabled(not on)
	ui.idle_mode:Disabled(not on)
	ui.idle_delay:Disabled(not on)
	local esc_on = on and ui.idle_mode:Get() == 1
	ui.escort_camp:Disabled(not esc_on)
	ui.escort_camp_rad:Disabled(not (esc_on and ui.escort_camp:Get()))
	ui.farm_lane_mode:Disabled(not on)
	ui.farm_jungle:Disabled(not on)
	ui.farm_ancients:Disabled(not (on and ui.farm_jungle:Get()))
	ui.farm_tp:Disabled(not on)
	local ftp = on and ui.farm_tp:Get()
	ui.farm_tp_bot_only:Disabled(not ftp)
	ui.farm_tp_auto:Disabled(not ftp)
	ui.farm_tp_early_own:Disabled(not (ftp and ui.farm_tp_auto:Get()))
	local ftp_man = ftp and not ui.farm_tp_auto:Get()
	ui.farm_tp_top:Disabled(not ftp_man)
	ui.farm_tp_mid:Disabled(not ftp_man)
	ui.farm_tp_bot:Disabled(not ftp_man)
	ui.farm_tp_min_ttl:Disabled(not ftp)
	ui.farm_tower_push:Disabled(not on)
	ui.farm_tower_deaggro:Disabled(not on)
	ui.farm_tp_spark:Disabled(not on)
	ui.farm_fight_1v1:Disabled(not on)
	ui.farm_last_stand:Disabled(not on)
	ui.farm_retreat_gank:Disabled(not on)
	ui.farm_spark_ranged:Disabled(not on)
	ui.farm_auto_rune:Disabled(not on)
	ui.farm_usage:Disabled(not on)
	ui.save_me_key:Disabled(not on)
	ui.save_auto:Disabled(not on)
	local sv = on and ui.save_auto:Get()
	ui.save_hp_pct:Disabled(not sv)
	ui.save_items:Disabled(not on)
	ui.auto_midas_main:Disabled(not on)
	ui.auto_midas_clone:Disabled(not on)
	ui.clone_support_lbl:Disabled(not on)
	ui.auto_linken:Disabled(not on)
	ui.auto_solar:Disabled(not on)
	ui.before_death:Disabled(not on)
	ui.auto_unsleep:Disabled(not on)
	ui.clone_ks:Disabled(not on)
	ui.rune_pull:Disabled(not on)
	ui.rune_click_cast:Disabled(not on)
	ui.rune_alt_only:Disabled(not (on and ui.rune_click_cast:Get()))
	ui.rune_cutoff_min:Disabled(not (on and ui.rune_click_cast:Get()))
	ui.rune_remind_sec:Disabled(not on)
	ui.anti_init:Disabled(not on)
	local ai_on = on and ui.anti_init:Get()
	ui.ai_hook:Disabled(not ai_on)
	ui.ai_hook_allies:Disabled(not (ai_on and ui.ai_hook:Get()))
	ui.ai_roll:Disabled(not ai_on)
	ui.ai_skillshots:Disabled(not ai_on)
	ui.ai_use_ult:Disabled(not ai_on)
	ui.ui_style:Disabled(not on)
	ui.hide_under_menu:Disabled(not on)
	ui.hud_ctrl_drag:Disabled(not on)
	ui.clone_panel:Disabled(not on)
	ui.clone_panel_scale:Disabled(not (on and ui.clone_panel:Get()))
	ui.hud_farm_ctrl:Disabled(not (on and ui.clone_panel:Get()))
	ui.kb_panel:Disabled(not on)
	local kb = on and ui.kb_panel:Get()
	ui.kb_only_active:Disabled(not kb)
	ui.kb_umbrella:Disabled(not kb)
	ui.kb_scale:Disabled(not kb)
	ui.inv_badges:Disabled(not on)
	ui.inv_ctrl:Disabled(not (on and ui.inv_badges:Get()))
	ui.hud_toasts:Disabled(not on)
	ui.vis_spark:Disabled(not on)
	ui.vis_field:Disabled(not on)
	ui.vis_rune_ring:Disabled(not on)
	ui.vis_target:Disabled(not on)
	ui.vis_clone_head:Disabled(not on)
	ui.vis_rune_remind:Disabled(not on)
	state.binds_hero_sig = nil
end

ui.enable:SetCallback(refresh_disabled)
ui.clone_auto_fight:SetCallback(refresh_disabled)
ui.orbwalk:SetCallback(refresh_disabled)
ui.dfield_auto:SetCallback(refresh_disabled)
ui.dfield_omnislash:SetCallback(refresh_disabled)
ui.respect_bm:SetCallback(refresh_disabled)
ui.spark_smart:SetCallback(refresh_disabled)
ui.spark_avoid_creeps:SetCallback(refresh_disabled)
ui.spark_skip_late:SetCallback(refresh_disabled)
ui.farm_jungle:SetCallback(refresh_disabled)
ui.farm_tp:SetCallback(refresh_disabled)
ui.farm_tp_auto:SetCallback(refresh_disabled)
ui.save_auto:SetCallback(refresh_disabled)
ui.rune_click_cast:SetCallback(refresh_disabled)
ui.anti_init:SetCallback(refresh_disabled)
ui.ai_hook:SetCallback(refresh_disabled)
ui.blink_mode:SetCallback(refresh_disabled)
ui.manta_mode:SetCallback(refresh_disabled)
ui.bt_hex_mode:SetCallback(refresh_disabled)
ui.idle_mode:SetCallback(function()
	if not (state.cfg and state.cfg.applying) then
		state.hud.farm_paused_auto = false
	end
	refresh_disabled()
end)
ui.escort_camp:SetCallback(refresh_disabled)
ui.clone_panel:SetCallback(refresh_disabled)
ui.kb_panel:SetCallback(refresh_disabled)
ui.inv_badges:SetCallback(refresh_disabled)
ui.combo_key_mode:SetCallback(function()
	state.capture = nil
	refresh_disabled()
end)
ui.clone_key_mode:SetCallback(function()
	local is_tog = ui.clone_key_mode:Get() == 1
	ui.clone_combo_key:Properties(L("arc_bind_clone_combo_name"), nil, is_tog)
end, true)
ui.combo_mode:SetCallback(function(w)
	if state.cfg and state.cfg.applying then return end
	local m = w:Get()
	if m == 1 then
		ui.order_gap:Set(125)
		ui.fast_orders:Set(false)
		ui.humanizer_safe:Set(true)
	elseif m == 2 then
		ui.order_gap:Set(22)
		ui.fast_orders:Set(true)
		ui.humanizer_safe:Set(false)
	else
		ui.order_gap:Set(50)
		ui.fast_orders:Set(true)
		ui.humanizer_safe:Set(false)
	end
end)
refresh_disabled()

local script = {}

K.CC_STATE_SET = {
	[Enum.ModifierState.MODIFIER_STATE_STUNNED] = true,
	[Enum.ModifierState.MODIFIER_STATE_HEXED] = true,
	[Enum.ModifierState.MODIFIER_STATE_NIGHTMARED] = true,
}
K.ROOT_STATE_SET = {
	[Enum.ModifierState.MODIFIER_STATE_ROOTED] = true,
	[Enum.ModifierState.MODIFIER_STATE_TETHERED] = true,
}
K.SIL_STATE_SET = {
	[Enum.ModifierState.MODIFIER_STATE_SILENCED] = true,
	[Enum.ModifierState.MODIFIER_STATE_HEXED] = true,
}
K.IMMUNE_STATE_SET = {
	[Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE] = true,
	[Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE] = true,
}
K.ALLIED_BIG_CC_SET = {}
for i = 1, #K.ALLIED_BIG_CC do
	K.ALLIED_BIG_CC_SET[K.ALLIED_BIG_CC[i]] = true
end
K.FIELD_BUFF_SET = {}
for i = 1, #K.FIELD_BUFF_MODS do
	K.FIELD_BUFF_SET[K.FIELD_BUFF_MODS[i]] = true
end
K.DANGER_AOE_SET = {}
for i = 1, #K.DANGER_AOE_MODS do
	K.DANGER_AOE_SET[K.DANGER_AOE_MODS[i]] = true
end

function H.clamp(v, lo, hi)
	if v < lo then return lo end
	if v > hi then return hi end
	return v
end

function H.dist2d(a, b)
	if not a or not b then return 999999 end
	local dx, dy = a.x - b.x, a.y - b.y
	return math.sqrt(dx * dx + dy * dy)
end

function H.dist2d_xy(ax, ay, bx, by)
	local dx, dy = ax - bx, ay - by
	return math.sqrt(dx * dx + dy * dy)
end

function H.dota_time()
	local gt = (GameRules and GameRules.GetGameTime) and GameRules.GetGameTime() or 0
	local st = (GameRules and GameRules.GetGameStartTime) and GameRules.GetGameStartTime() or 0
	if st and st > 0 then
		return gt - st
	end
	return gt
end

function H.ping_out()
	if NetChannel and type(NetChannel.GetAvgLatency) == "function" then
		local p = NetChannel.GetAvgLatency(Enum.Flow.FLOW_OUTGOING)
		if type(p) == "number" and p >= 0 and p < 1.0 then
			return p
		end
	end
	return 0.04
end

function H.get_pos(u)
	if not u then return nil end
	return Entity.GetAbsOrigin(u)
end

function H.ground_pos(x, y)
	local z = (World and World.GetGroundZ) and World.GetGroundZ(x, y) or 128
	return Vector(x, y, z)
end

function H.is_walkable(x, y)
	if not GridNav or type(GridNav.IsTraversable) ~= "function" then
		return true
	end
	local ok = GridNav.IsTraversable(H.ground_pos(x, y))
	return ok == true
end

function H.nearest_walkable_pos(x, y, max_r)
	if H.is_walkable(x, y) then
		return x, y
	end
	local lim = max_r or 160
	local step = 48
	local rad = step
	while rad <= lim do
		for k = 0, 7 do
			local a = k * (math.pi * 0.25)
			local tx = x + math.cos(a) * rad
			local ty = y + math.sin(a) * rad
			if H.is_walkable(tx, ty) then
				return tx, ty
			end
		end
		rad = rad + step
	end
	return nil, nil
end

function H.get_charges_typed(ab, is_item)
	if not ab then return nil end
	if is_item then
		if Item and type(Item.GetCurrentCharges) == "function" then
			return Item.GetCurrentCharges(ab)
		end
		return nil
	end
	if Ability and type(Ability.GetCurrentCharges) == "function" then
		return Ability.GetCurrentCharges(ab)
	end
	return nil
end

function H.available_mana(u, now)
	if not u then return 0 end
	local obs = NPC.GetMana(u) or 0
	local idx = Entity.GetIndex(u)
	local rec = state.combat.spent_mp and state.combat.spent_mp[idx] or nil
	if not rec then return obs end
	local t_now = now or state.last_sim_now or ((GameRules and GameRules.GetGameTime) and GameRules.GetGameTime() or 0)
	if t_now >= (rec.expire or 0) or obs < (rec.base_mp or 0) - 0.5 then
		state.combat.spent_mp[idx] = nil
		return obs
	end
	return math.max(0, obs - (rec.amt or 0))
end

function H.reserve_mana(u, cost, now)
	if not u or not cost or cost <= 0 then return end
	local idx = Entity.GetIndex(u)
	if not state.combat.spent_mp then state.combat.spent_mp = {} end
	local obs = NPC.GetMana(u) or 0
	local cur = state.combat.spent_mp[idx]
	local prev_amt = (cur and now < (cur.expire or 0) and obs >= (cur.base_mp or 0) - 0.5) and (cur.amt or 0) or 0
	state.combat.spent_mp[idx] = {
		amt = prev_amt + cost,
		base_mp = obs,
		expire = now + 0.35,
	}
end

function H.is_unit_channelling(u)
	if not u then return false end
	if NPC.HasModifier(u, "modifier_teleporting") then return true end
	if NPC.IsChannellingAbility(u) then return true end
	local xh = _G and _G["XHelpers"]
	local xn = xh and xh.XNPC
	if xn and type(xn.IsChannellingAbilityOrItem) == "function" then
		if xn:IsChannellingAbilityOrItem(u) == true then return true end
	end
	if Ability and type(Ability.IsChannelling) == "function" then
		for slot = 0, 5 do
			local it = NPC.GetItemByIndex(u, slot)
			if it and Entity.IsAbility(it) and Ability.IsChannelling(it) then return true end
		end
		for _, slot in ipairs({ 15, 16 }) do
			local it = NPC.GetItemByIndex(u, slot)
			if it and Entity.IsAbility(it) and Ability.IsChannelling(it) then return true end
		end
	end
	return false
end

function H.get_barriers(u)
	local phys, magic, all = 0, 0, 0
	if u and NPC and type(NPC.GetBarriers) == "function" then
		local b = NPC.GetBarriers(u)
		if type(b) == "table" then
			if type(b.physical) == "table" then phys = math.max(0, tonumber(b.physical.current) or 0) end
			if type(b.magic) == "table" then magic = math.max(0, tonumber(b.magic.current) or 0) end
			if type(b.all) == "table" then all = math.max(0, tonumber(b.all.current) or 0) end
		end
	end
	return phys, magic, all
end

function H.get_incoming_dmg(u, horizon_sec, now)
	if not u or not Entity.IsNPC(u) or not Entity.IsAlive(u) then return 0, 0, 0 end
	local t_now = now or state.last_sim_now or ((GameRules and GameRules.GetGameTime) and GameRules.GetGameTime() or 0)
	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or math.floor(t_now * 30)
	local idx = Entity.GetIndex(u)
	local cache = state.dp_cache
	local c = cache and cache[idx] or nil
	if c and c.tick == tick and c.ent == u and math.abs((c.hz or 0) - horizon_sec) < 0.05 then
		return c.tot, c.phys, c.mag
	end
	local tot, phys, mag = 0, 0, 0
	local dp = _G and _G["LIB_DAMAGE_PREDICTION"]
	if dp and type(dp.begin_outgoing) == "function" and type(dp.collect_attacks) == "function" then
		local hp = Entity.GetHealth(u) or 0
		local mhp = math.max(1, Entity.GetMaxHealth(u) or 1)
		dp:begin_outgoing(u, hp, mhp)
		dp:collect_attacks(u, true)
		if type(dp.collect_projectiles) == "function" then dp:collect_projectiles(u) end
		if type(dp.collect_ability_projectiles) == "function" then dp:collect_ability_projectiles(u) end
		if type(dp.collect_modifiers) == "function" then dp:collect_modifiers(u) end
		if type(dp.collect_reflected_damage) == "function" then dp:collect_reflected_damage(u) end
		local pred = dp.targets and dp.targets[u] or nil
		if pred and type(pred.attacks) == "table" then
			local lim = t_now + horizon_sec
			for i = 1, #pred.attacks do
				local hit = pred.attacks[i]
				local ttd = hit and hit.time_to_damage
				local dmg = hit and tonumber(hit.damage) or 0
				if dmg > 0 and (not ttd or (ttd > t_now and ttd <= lim)) then
					tot = tot + dmg
					if hit.damage_type == 2 or hit.is_magic then
						mag = mag + dmg
					else
						phys = phys + dmg
					end
				end
			end
		end
	else
		local upos = H.get_pos(u)
		if upos and state.enemy_list then
			local my_team = Entity.GetTeamNum(u)
			local is_enemy_u = (my_team ~= (Heroes.GetLocal() and Entity.GetTeamNum(Heroes.GetLocal()) or my_team))
			if not is_enemy_u then
				local arm_m = math.max(0.25, NPC.GetArmorDamageMultiplier(u) or 1.0)
				for i = 1, #state.enemy_list do
					local e = state.enemy_list[i]
					if e and e.visible and e.attacking then
						local d = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
						local er = (e.is_melee and 240 or 720)
						if d <= er then
							local est = (e.phys_dps or 60) * arm_m * math.min(horizon_sec, 0.85)
							tot = tot + est
							phys = phys + est
						end
					end
				end
			end
		end
	end
	if cache then
		cache[idx] = { tick = tick, ent = u, hz = horizon_sec, tot = tot, phys = phys, mag = mag }
	end
	return tot, phys, mag
end

function H.is_clone_farm_active()
	if ui.farm_key and ui.farm_key:IsToggled() then return true end
	if ui.idle_mode and ui.idle_mode:Get() == 2 and not (state.hud and state.hud.farm_paused_auto) then
		return true
	end
	return false
end

function H.is_clone_combo_active(captured)
	if captured or not ui.clone_combo_key then return false end
	if ui.clone_key_mode and ui.clone_key_mode:Get() == 1 then
		return ui.clone_combo_key:IsToggled() == true
	end
	return ui.clone_combo_key:IsDown() == true
end

function H.unit_spell_amp(u)
	if not u then return 1.0 end
	local base_a = (NPC and type(NPC.GetBaseSpellAmp) == "function") and (NPC.GetBaseSpellAmp(u) or 0) or 0
	if base_a > 1.5 then
		base_a = base_a * 0.01
	end
	local mod_a = 0
	if NPC and type(NPC.GetModifierProperty) == "function" then
		mod_a = NPC.GetModifierProperty(u, Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE) or 0
	end
	local uniq_a = 0
	if NPC and type(NPC.GetModifierPropertyHighest) == "function" then
		uniq_a = NPC.GetModifierPropertyHighest(u, Enum.ModifierFunction.MODIFIER_PROPERTY_SPELL_AMPLIFY_PERCENTAGE_UNIQUE) or 0
	end
	return math.max(0.1, 1.0 + base_a + (mod_a + uniq_a) * 0.01)
end

function H.unit_aoe_bonus(u)
	if not u or not NPC or type(NPC.GetModifierProperty) ~= "function" then
		return 0
	end
	local c = NPC.GetModifierProperty(u, Enum.ModifierFunction.MODIFIER_PROPERTY_AOE_BONUS_CONSTANT) or 0
	local cs = NPC.GetModifierProperty(u, Enum.ModifierFunction.MODIFIER_PROPERTY_AOE_BONUS_CONSTANT_STACKING) or 0
	return c + cs
end

function H.ability_sv(ab, key, def)
	if not ab then return def or 0 end
	local fn = Ability["GetLevelSpecialValueForFloat"] or Ability.GetLevelSpecialValueFor
	local v = fn and fn(ab, key, -1) or nil
	if type(v) == "number" and v ~= 0 then
		return v
	end
	return def or 0
end

function H.ability_range(u, ab, fallback)
	if not u or not ab then return fallback or 0 end
	local base = Ability.GetCastRange(ab) or 0
	if base <= 0 then
		base = fallback or 0
	end
	if base <= 0 then return 0 end
	return base + (NPC.GetCastRangeBonus(u) or 0)
end

function H.attack_range(u)
	if not u then return 625 end
	return (NPC.GetAttackRange(u) or 625) + (NPC.GetAttackRangeBonus(u) or 0)
end

function H.is_ability_ready(u, ab, now)
	if not u or not ab or not Entity.IsAbility(ab) then return false end
	if Ability.GetLevel(ab) <= 0 then return false end
	if Ability.CanBeExecuted(ab) ~= -1 then return false end
	return Ability.IsCastable(ab, H.available_mana(u, now))
end

function H.is_item_ready(u, item, now)
	if not u or not item or not Entity.IsAbility(item) then return false end
	if Item and type(Item.IsItemEnabled) == "function" and not Item.IsItemEnabled(item) then
		return false
	end
	if Ability.CanBeExecuted(item) ~= -1 then return false end
	return Ability.IsCastable(item, H.available_mana(u, now))
end

function H.find_item(u, name)
	if not u or not name then return nil end
	if name == "item_dagon_5" or name == "item_dagon" then
		for i = 1, #K.DAGON_NAMES do
			local it = NPC.GetItem(u, K.DAGON_NAMES[i], true)
			if it then return it end
		end
		return nil
	end
	if name == "item_blink" then
		for i = 1, #K.BLINK_NAMES do
			local it = NPC.GetItem(u, K.BLINK_NAMES[i], true)
			if it then return it end
		end
		return nil
	end
	return NPC.GetItem(u, name, true)
end

function H.find_double(me)
	if not me then return nil end
	local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
	if ult and CustomEntities and type(CustomEntities.GetTempestDouble) == "function" then
		local td = CustomEntities.GetTempestDouble(ult)
		if td and Entity.IsNPC(td) and Entity.IsAlive(td) and not Entity.IsDormant(td) then
			return td
		end
	end
	local my_team = Entity.GetTeamNum(me)
	local pl = Players.GetLocal()
	local pid = pl and Player.GetPlayerID(pl) or nil
	local heroes = Heroes.GetAll()
	for i = 1, #heroes do
		local h = heroes[i]
		if h and h ~= me and Entity.IsAlive(h) and not Entity.IsDormant(h)
			and Entity.GetTeamNum(h) == my_team
			and NPC.GetUnitName(h) == K.HERO_NAME
			and NPC.HasModifier(h, "modifier_arc_warden_tempest_double")
			and ((not pid) or Entity.IsControllableByPlayer(h, pid))
		then
			return h
		end
	end
	return nil
end

function H.double_remaining(clone, now)
	if not clone then return 0, 18 end
	local rem = 0
	local dur = H.clamp(state.clone_dur or 18, 16, 30)
	local mk = NPC.GetModifier(clone, "modifier_kill")
	if mk then
		local dt = Modifier.GetDieTime(mk) or 0
		if dt > now then
			rem = math.max(rem, dt - now)
			local ct = Modifier.GetCreationTime and Modifier.GetCreationTime(mk) or 0
			if dt > ct and ct > 0 and (dt - ct) >= 14 and (dt - ct) <= 32 then
				dur = dt - ct
			end
		end
	end
	local mt = NPC.GetModifier(clone, "modifier_arc_warden_tempest_double")
	if mt then
		local dt = Modifier.GetDieTime(mt) or 0
		if dt > now then
			rem = math.max(rem, dt - now)
		end
	end
	if rem <= 0 and (state.clone_born_at or 0) > 0 then
		rem = math.max(0, (state.clone_born_at + dur) - now)
	end
	if rem > dur and rem <= 32 then dur = rem end
	return rem, math.max(1, dur)
end

function H.dbg_push(line)
	local d = state.dbg
	local cap = 500
	local idx = ((d.head or 0) % cap) + 1
	d.buf[idx] = line
	d.head = idx
	local cnt = (d.count or 0) + 1
	if cnt > cap then cnt = cap end
	d.count = cnt
end

function H.log_dbg(msg)
	local dbg_on = ui.debug and ui.debug:Get()
	local trace_on = ui.trace and ui.trace:Get()
	if not dbg_on and not trace_on then return end
	local clk = os.clock()
	local d = state.dbg
	if msg == d.last_msg and (clk - (d.last_at or 0)) < 1.2 then
		return
	end
	d.last_msg = msg
	d.last_at = clk
	local dt = math.floor(math.max(0, H.dota_time()))
	local line = string.format("[%02d:%02d] %s", math.floor(dt / 60), dt % 60, tostring(msg))
	H.dbg_push(line)
	if dbg_on and Log and type(Log.Write) == "function" then
		Log.Write("[Arc Pro] " .. line)
	end
end

function H.trace_decision(u, act, tgt, res, why, now)
	if not (ui.trace and ui.trace:Get()) then return end
	local uidx = (u and Entity.IsEntity(u)) and Entity.GetIndex(u) or 0
	local tidx = (tgt and Entity.IsEntity(tgt)) and Entity.GetIndex(tgt) or 0
	local key = tostring(uidx) .. ":" .. tostring(act)
	local sig = tostring(tidx) .. "|" .. tostring(res) .. "|" .. tostring(why or "")
	local rec = state.trace.last[key]
	local t_now = now or 0
	if rec and rec.sig == sig and (res ~= "CAST" or (t_now - (rec.at or 0)) < 0.15) then
		return
	end
	state.trace.last[key] = { sig = sig, at = t_now }
	local u_lbl = (u == state.clone_ref) and "CLONE" or "MAIN"
	local t_lbl = (tgt and Entity.IsNPC(tgt)) and (NPC.GetUnitName(tgt) or tostring(tidx)) or tostring(tidx)
	local msg = string.format("[Arc Pro][TRACE] t=%.2f u=%s act=%s tgt=%s res=%s why=%s", t_now, u_lbl, tostring(act), t_lbl, tostring(res), tostring(why or ""))
	H.dbg_push(msg)
	if Log and type(Log.Write) == "function" then
		Log.Write(msg)
	end
end

function H.dump_debug_log()
	local d = state.dbg
	local cnt = d.count or 0
	if cnt == 0 then
		H.push_toast("info", K.SCRIPT_TITLE, L("arc_toast_log_empty"), nil, K.HERO_NAME, nil, 3.0)
		return
	end
	local sdir = H.upd_scripts_dir() or "scripts"
	local path = sdir .. "/arc_pro_debug.log"
	local me = Heroes.GetLocal()
	local cl = me and H.find_double(me) or nil
	local hdr = {
		"Better Arc Warden " .. K.VERSION .. " Debug Dump",
		"Mode=" .. tostring(ui.combo_mode:Get()) .. " OrderGap=" .. tostring(ui.order_gap:Get()) .. "ms Fast=" .. tostring(ui.fast_orders:Get()),
		"Hero=" .. tostring(me and NPC.GetUnitName(me) or "none") .. " Clone=" .. tostring(cl ~= nil) .. " CloneMode=" .. tostring(state.clone_mode_str),
		"Events=" .. tostring(cnt),
		"----------------------------------------",
	}
	local cap = 500
	local start = ((d.head or 0) - cnt) % cap
	for i = 1, cnt do
		local line = d.buf[((start + i - 1) % cap) + 1]
		if line then hdr[#hdr + 1] = line end
	end
	local ok = H.upd_write_file(path, table.concat(hdr, "\n") .. "\n")
	if ok then
		H.push_toast("info", K.SCRIPT_TITLE, L("arc_toast_log_saved"), nil, K.HERO_NAME, nil, 3.5)
	else
		H.push_toast("warn", K.SCRIPT_TITLE, L("arc_toast_log_fail"), nil, K.HERO_NAME, nil, 4.0)
	end
end

function H.sync_ks_warn(clk)
	if not ui.ks_warn then return end
	if not (Menu and Menu.Opened and Menu.Opened()) then return end
	if (clk - (state.ks_check_at or 0)) < 0.75 then return end
	state.ks_check_at = clk
	if not state.ks_widget and Menu and Menu.Find then
		state.ks_widget = Menu.Find("General", "Main", "Kill Stealer", "Main", "Main Settings", "Enable")
			or Menu.Find("General", "Main", "Kill Stealer", "Main", "Enable")
			or Menu.Find("General", "Kill Stealer", "Main", "Main", "Enable")
			or Menu.Find("General", "Main", "Kill Stealer", "Settings", "Enable")
	end
	local ks_on = state.ks_widget ~= nil and type(state.ks_widget.Get) == "function" and state.ks_widget:Get() == true
	ui.ks_warn:Visible(ui.enable:Get() and ks_on)
end

function H.sync_hero_binds(me)
	local is_hero = me ~= nil and NPC.GetUnitName(me) == K.HERO_NAME
	local on = ui.enable:Get()
	local show_island = is_hero and on
	local allow_bind = on and (me == nil or is_hero)
	local sig = (show_island and 1 or 0) + (allow_bind and 2 or 0)
	if state.binds_hero_sig == sig then return end
	state.binds_hero_sig = sig
	local binds = {
		ui.combo_key,
		ui.clone_combo_key,
		ui.dfield_key,
		ui.escape_push_key,
		ui.farm_key,
		ui.save_me_key,
	}
	for i = 1, #binds do
		local b = binds[i]
		if b then
			b:ShowInBindIsland(show_island)
			b:Disabled(not allow_bind)
		end
	end
end

function H.reset_match_state()
	state.is_hero_active = false
	state.was_enabled = false
	state.capture_wait_up = false
	state.push_wait_up = false
	state.capture = nil
	state.combo_press_edge = false
	state.was_in_combo = false
	state.was_in_clone_combo = false
	state.clone_toggle_target = nil
	state.clone_manual_until = 0
	state.clone_ref = nil
	state.clone_born_ref = nil
	state.clone_born_at = 0
	state.clone_born_idx = 0
	state.clone_prev_idx = 0
	state.clone_dur = 18
	state.clone_mode_str = "IDLE"
	state.last_sim_tick = nil
	state.last_sim_now = nil
	state.last_game_time = nil
	state.binds_hero_sig = nil
	state.enemies = {}
	state.enemy_list = {}
	state.fields = {}
	state.sparks = {}
	state.orders = {}
	state.atk = {}
	state.illu_atk = {}
	state.illu_owner = {}
	state.dp_cache = {}
	state.clone_in_main_combo = false
	state.rune_alert_cache = nil
	state.push = nil
	state.omni = {}
	state.enemy_tps = {}
	state.last_user_input_at = -99
	state.last_user_main_at = -99
	state.last_bg_tick = -1
	state.last_illu_bg_tick = -1
	state.clone_handled_tick = -1
	state.rune_alert_at = -999
	state.last_manta_tick_at = -99
	state.last_manta_idle_at = -99
	R.live_runes_cache = nil
	R.live_runes_at = -999
	state.was_any_key_down = false
	state.was_key_states = {}
	state.last_manta_cast_main = -99
	state.last_manta_cast_clone = -99
	state.bg_mode = false
	state.toasts = {}
	if state.hud then
		state.hud.kb_rect = nil
		state.hud.cpanel_rect = nil
		state.hud.cpanel_farm_rect = nil
		state.hud.cpanel_fd_tog_rect = nil
		state.hud.cpanel_fd_rect = nil
		state.hud.cpanel_fd_btns = {}
		state.hud.cpanel_btn_down = false
		state.hud.cpanel_drag = nil
		state.hud.kb_drag = nil
		state.hud.farm_paused_auto = false
	end
	if state.trace then
		state.trace.last = {}
	end
	if state.farm then
		H.farm_reset_ephemeral(false)
	end
	if state.util then
		state.util.last_midas_at = -999
		state.util.last_rune_pull_at = -999
		state.util.rune_pull_spots = {}
		state.util.last_rune_toast_key = nil
		state.util.rune_spot_captured = false
	end
	if state.blocker then
		state.blocker.roster_at = -999
		state.blocker.has_any = false
		state.blocker.shots = {}
		state.blocker.rolls = {}
		state.blocker.cd_cache = {}
		state.blocker.last_order_at = -999
	end
	R.inv_rects = {}
	R.inv_panels = {}
	R.inv_rects_at = -999
	R.inv_rects_h = 0
	R.inv_badge_cache = nil
	R.inv_badge_cache_at = -999
	R.inv_hits = {}
	R.inv_swallow_up = false
	R.inv_lmb_down = false
	R.inv_down = nil
	R.rune_spot_hits = {}
	local cb = state.combat
	cb.target = nil
	cb.last_target_idx_main = nil
	cb.last_target_idx_clone = nil
	cb.after_target = nil
	cb.after_until = 0
	cb.cc_reserve_until = 0
	cb.cc_reserve_target = nil
	cb.cc_reserve_seq = 0
	cb.sil_reserve_until = 0
	cb.sil_reserve_target = nil
	cb.sil_reserve_seq = 0
	cb.linken_reserve_until = 0
	cb.linken_reserve_target = nil
	cb.linken_reserve_seq = 0
	cb.eblade_land_at = 0
	cb.eblade_target = nil
	cb.bt_relay_until = 0
	cb.bt_relay_target = nil
	cb.last_spark_at = 0
	cb.last_spark_target = nil
	cb.last_spark_pos = nil
	cb.last_spark_dir_x = 0
	cb.last_spark_dir_y = 0
	cb.spent_mp = {}
	cb.dispel_cd = {}
	cb.save_pending = {}
	cb.dfield.active = false
	cb.dfield.pair_sent_at = 0
	cb.dfield.protect_until = 0
	cb.dfield.first_sent_at = -999
	cb.dfield.sent_zones = {}
	cb.dfield.c1 = nil
	cb.dfield.c2 = nil
	cb.dfield.anchor = nil
	cb.pike_volley_until = {}
	cb.invis_hold_until = {}
	cb.manta_wait_since = {}
	cb.ash_shield_at = 0
	cb.pollen_at = 0
	cb.kobold_at = {}
	cb.satchel_at = {}
	cb.widen = 0
	R.tsz_cache = {}
	R.tsz_count = 0
	H.sync_hero_binds(nil)
end

function H.ensure_render()
	if not R.font_b then
		R.font_b = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
		R.font_n = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	end
	if not R.ring_20 then
		local t = {}
		local n = 28
		for i = 0, n - 1 do
			local a = (i / n) * math.pi * 2
			t[i + 1] = { math.cos(a), math.sin(a) }
		end
		R.ring_20 = t
	end
end

function H.img(path)
	if not path then return nil end
	local h = R.imgs[path]
	if h == nil then
		h = Render.LoadImage(path)
		R.imgs[path] = h
	end
	return h
end

function H.text_size(font, sz, txt)
	local k = (font == R.font_b and "b:" or "n:") .. tostring(sz) .. ":" .. tostring(txt)
	local v = R.tsz_cache[k]
	if v then return v end
	if R.tsz_count > 512 then
		R.tsz_cache = {}
		R.tsz_count = 0
	end
	v = Render.TextSize(font, sz, txt)
	R.tsz_cache[k] = v
	R.tsz_count = R.tsz_count + 1
	return v
end

function H.primary_color()
	if Menu and Menu.Style then
		local c = Menu.Style("primary")
		if c then return c end
	end
	return Color(76, 198, 255, 255)
end

function H.panel_style()
	return (ui.ui_style and ui.ui_style:Get()) or 2
end

function H.panel_alpha(color, alpha)
	local a = H.clamp(alpha or 1, 0, 1)
	if not color then
		return Color(255, 255, 255, math.floor(255 * a + 0.5))
	end
	return Color(color.r or 255, color.g or 255, color.b or 255, math.floor((color.a or 255) * a + 0.5))
end

function H.panel_lerp_col(c1, c2, t, alpha_mul)
	local k = H.clamp(t or 0, 0, 1)
	local am = H.clamp(alpha_mul or 1, 0, 1)
	local r = math.floor((c1.r or 255) + ((c2.r or 255) - (c1.r or 255)) * k + 0.5)
	local g = math.floor((c1.g or 255) + ((c2.g or 255) - (c1.g or 255)) * k + 0.5)
	local b = math.floor((c1.b or 255) + ((c2.b or 255) - (c1.b or 255)) * k + 0.5)
	local a = math.floor(((c1.a or 255) + ((c2.a or 255) - (c1.a or 255)) * k) * am + 0.5)
	return Color(r, g, b, a)
end

function H.panel_orb_colors(t, alpha)
	local p = (t or 0) * 1.4
	local q = Color(64, 224, 255, 240)
	local w = Color(110, 128, 255, 240)
	local e = Color(188, 98, 255, 240)
	local function sample(ph)
		local m = ph % 3
		if m < 1 then
			return H.panel_lerp_col(q, w, m, alpha)
		elseif m < 2 then
			return H.panel_lerp_col(w, e, m - 1, alpha)
		else
			return H.panel_lerp_col(e, q, m - 2, alpha)
		end
	end
	return sample(p), sample(p + 0.85), sample(p + 1.70), sample(p + 2.45)
end

function H.panel_theme()
	local clk = os.clock()
	local m_open = (Menu and Menu.Opened and Menu.Opened()) == true
	local rewound = (R.panel_theme_prev ~= nil and clk < R.panel_theme_prev)
	R.panel_theme_prev = clk
	if not R.panel_theme or rewound or clk >= (R.panel_theme_next or 0) or m_open ~= R.panel_theme_menu then
		local s = (Menu and Menu.Style and Menu.Style()) or {}
		local fb_pri = s.primary or H.primary_color()
		R.panel_theme = {
			main_background = s.main_background or Color(14, 16, 22, 236),
			left_tabs_background = s.left_tabs_background or Color(19, 22, 30, 244),
			group_background = s.group_background or Color(22, 26, 36, 215),
			button_background = s.button_background or Color(32, 36, 48, 225),
			button_active_background = s.button_active_background or Color(46, 54, 70, 235),
			input_text_bg = s.input_text_bg or Color(18, 21, 28, 230),
			outline = s.outline or Color(255, 255, 255, 34),
			primary = fb_pri,
			primary_first_tab_text = s.primary_first_tab_text or Color(242, 244, 248, 255),
			primary_widgets_text = s.primary_widgets_text or Color(172, 178, 192, 235),
			active_widgets_text = s.active_widgets_text or Color(245, 247, 252, 255),
			section_group_text = s.section_group_text or Color(148, 156, 170, 225),
			indication_active = s.indication_active or Color(94, 224, 140, 240),
			indication_inactive = s.indication_inactive or Color(232, 92, 86, 235),
		}
		if not R.panel_blur and Menu and Menu.Find then
			R.panel_blur = Menu.Find("SettingsHidden", "", "", "", "Visual", "Menu Blur Factor")
		end
		local bval = R.panel_blur and R.panel_blur:Get() or 0
		R.panel_blur_strength = H.clamp(tonumber(bval) or 0, 0, 1.5)
		R.panel_theme_menu = m_open
		R.panel_theme_next = clk + (m_open and 0.15 or 1.50)
	end
	return R.panel_theme
end

function H.panel_fill(x, y, w, h, color, radius)
	local ix = math.floor(x + 0.5)
	local iy = math.floor(y + 0.5)
	local iw = math.max(1, math.floor(w + 0.5))
	local ih = math.max(1, math.floor(h + 0.5))
	Render.FilledRect(Vec2(ix, iy), Vec2(ix + iw, iy + ih), color, radius or 0, Enum.DrawFlags.RoundCornersAll)
end

function H.panel_frame(x, y, w, h, theme, color, radius, alpha, frameless, no_blur)
	local ix = math.floor(x + 0.5)
	local iy = math.floor(y + 0.5)
	local iw = math.max(2, math.floor(w + 0.5))
	local ih = math.max(2, math.floor(h + 0.5))
	local rad = radius or 0
	local al = H.clamp(alpha or 1, 0, 1)
	local st = H.panel_style()
	local a = Vec2(ix, iy)
	local b = Vec2(ix + iw, iy + ih)
	if st >= 1 and al >= 0.08 and iw >= 6 and ih >= 6 then
		if st == 1 then
			Render.Shadow(a, b, Color(0, 0, 0, math.floor(105 * al + 0.5)), 12, rad, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 2))
		elseif st == 2 then
			Render.Shadow(a, b, H.panel_alpha(theme.primary, 0.40 * al), 16, rad, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 0))
		elseif st == 3 then
			local o1 = H.panel_orb_colors(R.panel_time, 0.48 * al)
			Render.Shadow(a, b, o1, 18, rad, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 0))
		end
		if (not no_blur) and (R.panel_blur_strength or 0) > 0.02 and ((color and color.a or 255) * al) < 235 then
			Render.Blur(a, b, R.panel_blur_strength, al, rad, Enum.DrawFlags.RoundCornersAll)
		end
	end
	Render.FilledRect(a, b, H.panel_alpha(color, al), rad, Enum.DrawFlags.RoundCornersAll)
	if st >= 1 and iw > rad * 2 + 8 and al >= 0.15 then
		local sheen = math.floor(18 * al + 0.5)
		Render.Gradient(Vec2(ix + rad, iy + 1), Vec2(ix + iw - rad, iy + 2), Color(255, 255, 255, 0), Color(255, 255, 255, sheen), Color(255, 255, 255, 0), Color(255, 255, 255, sheen))
	end
	if st == 2 then
		local pulse = 0.48 + 0.34 * math.sin((R.panel_time or 0) * 2.4)
		local c_pri = H.panel_alpha(theme.primary, pulse * al)
		local c_out = H.panel_alpha(theme.outline, al)
		Render.OutlineGradient(a, b, c_pri, c_out, c_out, c_pri, rad, Enum.DrawFlags.RoundCornersAll, 1.2)
	elseif st == 3 then
		local o1, o2, o3, o4 = H.panel_orb_colors(R.panel_time, al * 0.88)
		Render.OutlineGradient(a, b, o1, o2, o4, o3, rad, Enum.DrawFlags.RoundCornersAll, 1.35)
	elseif not frameless then
		Render.Rect(a, b, H.panel_alpha(theme.outline, al), rad, Enum.DrawFlags.RoundCornersAll, 1)
	end
end

function H.ctrl_held()
	return Input.IsKeyDown(Enum.ButtonCode.KEY_LCONTROL, true) or Input.IsKeyDown(Enum.ButtonCode.KEY_RCONTROL, true)
end

function H.can_drag_hud()
	if ui.hud_ctrl_drag and ui.hud_ctrl_drag:Get() then
		return H.ctrl_held()
	end
	return true
end

function H.push_toast(kind, title, sub, pos, hero_uname, icon_path, dur, now)
	if not (ui.hud_toasts and ui.hud_toasts:Get()) then return end
	local t_now = now or ((GameRules and GameRules.GetGameTime) and GameRules.GetGameTime() or os.clock())
	local list = state.toasts
	for i = #list, 1, -1 do
		local cur = list[i]
		if cur.kind == kind and cur.hero_uname == hero_uname and (t_now - cur.at) < 1.2 then
			cur.expire_at = t_now + (dur or 4.0)
			cur.sub = sub or cur.sub
			if pos then cur.pos = pos end
			return
		end
	end
	if #list >= 3 then
		table.remove(list, 1)
	end
	list[#list + 1] = {
		kind = kind,
		title = title or "",
		sub = sub or "",
		pos = pos,
		hero_uname = hero_uname,
		icon_path = icon_path,
		at = t_now,
		dur = dur or 4.0,
		expire_at = t_now + (dur or 4.0),
		rect = nil,
	}
end

function H.toasts_on_key(data)
	local list = state.toasts
	if not list or #list == 0 or not data then return true end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 and data.key ~= Enum.ButtonCode.KEY_MOUSE2 then
		return true
	end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		local mx, my = Input.GetCursorPos()
		for i = 1, #list do
			local r = list[i].rect
			if r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
				return false
			end
		end
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_UP then return true end
	local mx, my = Input.GetCursorPos()
	for i = #list, 1, -1 do
		local t = list[i]
		local r = t.rect
		if r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h then
			if data.key == Enum.ButtonCode.KEY_MOUSE2 then
				table.remove(list, i)
			elseif t.pos and Engine and type(Engine.ExecuteCommand) == "function" then
				Engine.ExecuteCommand(string.format("dota_camera_set_lookatpos %.1f %.1f", t.pos.x, t.pos.y))
			end
			return false
		end
	end
	return true
end

function H.draw_toasts(scr, now)
	if not (ui.hud_toasts and ui.hud_toasts:Get()) then
		state.toasts = {}
		return
	end
	local list = state.toasts
	if not list or #list == 0 then return end
	for i = #list, 1, -1 do
		local t = list[i]
		if (not t) or now >= (t.expire_at or 0) or now < (t.at or 0) - 0.1 then
			table.remove(list, i)
		end
	end
	if #list == 0 then return end
	H.ensure_render()
	local theme = H.panel_theme()
	local accent = theme.primary
	local tw = 198
	local th = 38
	local base_x = math.max(12, math.floor(scr.x - tw - 14))
	local base_y = math.floor(scr.y * 0.28)
	for i = 1, #list do
		local t = list[i]
		local ty = base_y + (i - 1) * (th + 6)
		local rem = math.max(0, (t.expire_at or now) - now)
		local pct = H.clamp(rem / math.max(0.5, t.dur or 4.0), 0, 1)
		local fade = H.clamp(rem / 0.25, 0, 1)
		local hov = Input.IsCursorInRect(base_x, ty, tw, th)
		t.rect = { x = base_x, y = ty, w = tw, h = th }
		local col_k = (t.kind == "warn") and Color(235, 95, 90, 255) or ((t.kind == "field") and Color(90, 215, 255, 255) or accent)
		H.panel_frame(base_x, ty, tw, th, theme, theme.main_background, 6, fade * 0.92, false, true)
		H.panel_fill(base_x + 2, ty + 5, 2, th - 10, H.panel_alpha(col_k, fade * 0.90), 1)
		if hov then
			Render.Rect(Vec2(base_x, ty), Vec2(base_x + tw, ty + th), H.panel_alpha(col_k, fade * 0.85), 6, Enum.DrawFlags.RoundCornersAll, 1.2)
		end
		local a_fg = math.floor(255 * fade + 0.5)
		local cur_x = base_x + 9
		local hi = t.hero_uname and H.img("panorama/images/heroes/icons/" .. tostring(t.hero_uname) .. "_png.vtex_c") or nil
		if hi then
			Render.Image(hi, Vec2(cur_x, ty + 8), Vec2(20, 20), Color(255, 255, 255, a_fg), 4, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
			cur_x = cur_x + 25
		end
		Render.Text(R.font_b, 11, t.title, Vec2(cur_x, ty + 5), H.panel_alpha(theme.active_widgets_text, fade))
		Render.Text(R.font_n, 10, t.sub, Vec2(cur_x, ty + 19), H.panel_alpha(col_k, fade * 0.92))
		local ab_ic = t.icon_path and H.img(t.icon_path) or nil
		if ab_ic then
			Render.Image(ab_ic, Vec2(base_x + tw - 24, ty + 9), Vec2(18, 18), Color(255, 255, 255, a_fg), 4, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
		end
		local bw = math.max(2, math.floor((tw - 14) * pct + 0.5))
		H.panel_fill(base_x + 7, ty + th - 3, bw, 1.5, H.panel_alpha(col_k, fade * 0.72), 1)
	end
end

function H.upd_script_path()
	local sdir = H.upd_scripts_dir()
	if debug and type(debug.getinfo) == "function" then
		local info = debug.getinfo(1, "S")
		local src = info and info.source
		if type(src) == "string" and src:sub(1, 1) == "@" then
			local cand = src:sub(2):gsub("\\", "/")
			local base = cand:match("([^/]+)$")
			if cand ~= "" and cand:find("%.lua$") and base and H.upd_path_safe(cand) and not H.upd_is_browser_dup_name(base) and H.upd_read_file(cand) ~= nil then
				return cand
			end
		end
	end
	local files = H.upd_scan_files(true)
	if #files == 1 and not H.upd_is_browser_dup_name(files[1].name) then
		return files[1].path
	end
	if sdir then
		return sdir .. "/" .. K.UPD_FILE
	end
	return nil
end

function H.upd_refresh_ui()
	if not ui.upd_status then return end
	local u = state.upd
	local st = u.st
	local cur = K.VERSION
	local lat = u.latest or cur
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	local text = cur
	if (u.dup_warn or 0) > 0 then
		text = string.format(L("arc_upd_st_dup"), cur, u.dup_warn)
	elseif type(K.UPD_MIRRORS) ~= "table" or #K.UPD_MIRRORS == 0 then
		text = string.format(L("arc_upd_st_local"), cur)
	elseif u.checked_latest then
		text = string.format(L("arc_upd_st_idle"), cur)
	elseif mode == 2 then
		text = string.format(L("arc_upd_st_off"), cur)
	end
	if st == "checking" then
		text = string.format(L("arc_upd_st_checking"), cur)
	elseif st == "downloading" then
		text = string.format(L("arc_upd_st_downloading"), lat)
	elseif st == "avail" then
		text = string.format(L("arc_upd_st_avail"), lat)
	elseif st == "ready" then
		text = string.format(L("arc_upd_st_ready"), lat)
	elseif st == "err" then
		text = string.format(L("arc_upd_st_err"), cur)
	elseif st == "nowrite" then
		text = string.format(L("arc_upd_st_nowrite"), lat)
	end
	u.last_lang = localization.GetLanguage()
	u.last_mode = mode
	ui.upd_status:ForceLocalization(text)
	ui.upd_status:Name(text)
	if ui.upd_reload then
		ui.upd_reload:Visible(u.pending_reload == true or u.dup_reload_at ~= nil)
	end
end

function H.upd_mirror_url(mirror, ref, file)
	local url = mirror.base .. ref .. "/" .. file
	if mirror.bust and ref == "main" and os and type(os.time) == "function" then
		url = url .. "?t=" .. tostring(math.floor(os.time()))
	end
	return url
end

function H.upd_fetch(urls, idx, timeout_sec, validate_fn, on_done, is_stale_fn)
	if is_stale_fn and is_stale_fn() then return end
	if not HTTP or type(HTTP.Request) ~= "function" then
		on_done(false, "no_http")
		return
	end
	local url = urls[idx]
	if not url then
		on_done(false, "no_url")
		return
	end
	local sent = HTTP.Request("GET", url, { timeout = timeout_sec or 8, headers = { ["User-Agent"] = "Umbrella-" .. K.DB_KEY } }, function(res)
		if is_stale_fn and is_stale_fn() then return end
		local body = res and res.response or nil
		local ok = res and tonumber(res.code) == 200 and type(body) == "string" and #body > 0
		if ok and validate_fn then
			ok = validate_fn(body) == true
		end
		if ok then
			on_done(true, body)
			return
		end
		if idx < #urls then
			H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else
			local err = res and (res.error_message or tostring(res.code or "err")) or "err"
			on_done(false, err)
		end
	end, K.DB_KEY .. "_upd_" .. tostring(idx))
	if sent == false then
		if idx < #urls then
			H.upd_fetch(urls, idx + 1, timeout_sec, validate_fn, on_done, is_stale_fn)
		else
			on_done(false, "send_fail")
		end
	end
end

function H.upd_parse_changelog(body, target_ver)
	if type(body) ~= "string" or #body == 0 then return nil end
	local ru_list, en_list = {}, {}
	local tgt_v = H.upd_parse_ver(target_ver)
	local in_target = false
	local matched_any = false
	local cur_lang = nil
	for raw in body:gmatch("[^\r\n]+") do
		local line = raw:gsub("^%s+", ""):gsub("%s+$", "")
		local hdr = line:match("^%[(.-)%]$")
		if hdr then
			local hv = H.upd_parse_ver(hdr)
			if tgt_v and hv and H.upd_ver_cmp(hv, tgt_v) == 0 then
				in_target = true
				matched_any = true
				cur_lang = nil
			elseif not tgt_v and not matched_any then
				in_target = true
				matched_any = true
				cur_lang = nil
			elseif in_target then
				break
			end
		elseif in_target or not matched_any then
			local low = line:lower()
			if low == "ru:" then
				cur_lang = "ru"
			elseif low == "en:" then
				cur_lang = "en"
			elseif cur_lang and (line:sub(1, 1) == "-" or line:sub(1, 1) == "*") then
				local item = line:sub(2):gsub("^%s+", ""):gsub("%s+$", "")
				if item ~= "" then
					local dst = (cur_lang == "ru") and ru_list or en_list
					if #dst < 6 then dst[#dst + 1] = item end
				end
			end
		end
	end
	if #ru_list == 0 and #en_list == 0 then return nil end
	if #ru_list == 0 then ru_list = en_list end
	if #en_list == 0 then en_list = ru_list end
	return { ru = ru_list, en = en_list }
end

function H.upd_fetch_changelog(target_ver, on_done)
	local urls = {}
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, target_ver, "changelog.txt")
	end
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, "main", "changelog.txt")
	end
	H.upd_fetch(urls, 1, 6, function(body)
		return type(body) == "string" and #body > 0 and not body:find("^%s*<")
	end, function(ok, body)
		if ok then
			on_done(H.upd_parse_changelog(body, target_ver))
		else
			on_done(nil)
		end
	end)
end

function H.upd_open_card(mode)
	local u = state.upd
	u.card_open = true
	u.card_mode = mode or "whatsnew"
	u.card_opened_at = os.clock()
	u.mouse_down = false
	u.scroll = 0
	u.max_scroll = 0
	u.sb_rect = nil
	u.sb_drag = nil
end

function H.upd_wrap_lines(font, fsz, text, max_w)
	local lines = {}
	local cur = ""
	for word in tostring(text or ""):gmatch("%S+") do
		local cand = (cur == "") and word or (cur .. " " .. word)
		if cur ~= "" and Render.TextSize(font, fsz, cand).x > max_w then
			lines[#lines + 1] = cur
			cur = word
		else
			cur = cand
		end
	end
	if cur ~= "" then lines[#lines + 1] = cur end
	if #lines == 0 then lines[1] = "" end
	return lines
end

function H.upd_notes_for_card()
	local u = state.upd
	local is_ru = (localization.GetLanguage() == "ru")
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		if u.remote_notes then
			local list = is_ru and u.remote_notes.ru or u.remote_notes.en
			if list and #list > 0 then return list end
		end
		return { L("arc_upd_card_fallback") }
	end
	local local_list = is_ru and K.CHANGELOG.ru or K.CHANGELOG.en
	if local_list and #local_list > 0 then return local_list end
	return K.CHANGELOG.en or { L("arc_upd_card_fallback") }
end

function H.upd_sections_for_card()
	local u = state.upd
	if u.card_mode == "avail" or u.card_mode == "downloading" or u.card_mode == "ready" then
		return { { ver = tostring(u.latest or K.VERSION), items = H.upd_notes_for_card() } }
	end
	local is_ru = (localization.GetLanguage() == "ru")
	local hist = K.CHANGELOG_HISTORY
	if type(hist) == "table" and #hist > 0 then
		local out = {}
		for i = 1, #hist do
			local e = hist[i]
			local list = (is_ru and e.ru or e.en) or e.en
			if list and #list > 0 then
				out[#out + 1] = { ver = e.ver, items = list }
			end
		end
		if #out > 0 then return out end
	end
	return { { ver = K.VERSION, items = H.upd_notes_for_card() } }
end

function H.upd_get_layout(text_w)
	local u = state.upd
	local lang = localization.GetLanguage()
	local c = u.layout_cache
	if c and c.mode == u.card_mode and c.latest == u.latest and c.notes == u.remote_notes
		and c.lang == lang and c.text_w == text_w and c.font_n == R.font_n and c.font_b == R.font_b
	then
		return c
	end
	local sections = H.upd_sections_for_card()
	local multi_ver = (#sections > 1)
	local wrapped_secs = {}
	local y = 0
	for s_i = 1, #sections do
		local sec = sections[s_i]
		local s_items = sec.items or {}
		local sy0 = y
		local v_lbl = tostring(sec.ver or "")
		local vpw = 0
		if multi_ver then
			vpw = Render.TextSize(R.font_b, 11, v_lbl).x + 12
			y = y + 24
		end
		local w_bullets = {}
		for b_i = 1, #s_items do
			local lines = H.upd_wrap_lines(R.font_n, 13, s_items[b_i], text_w)
			local bh = #lines * 17
			local by0 = y
			w_bullets[#w_bullets + 1] = { lines = lines, bh = bh, y0 = by0, y1 = by0 + bh }
			y = y + bh + 6
		end
		if multi_ver and s_i < #sections then y = y + 8 end
		wrapped_secs[#wrapped_secs + 1] = { ver = v_lbl, vpw = vpw, y0 = sy0, y1 = y, bullets = w_bullets }
	end
	c = {
		mode = u.card_mode,
		latest = u.latest,
		notes = u.remote_notes,
		lang = lang,
		text_w = text_w,
		font_n = R.font_n,
		font_b = R.font_b,
		multi_ver = multi_ver,
		content_h = y,
		sections = wrapped_secs,
	}
	u.layout_cache = c
	return c
end

function H.upd_install(target_ver, manual)
	local u = state.upd
	if u.st == "downloading" and (os.clock() - (u.busy_since or 0)) <= 125 then return end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st = "downloading"
	u.busy_since = os.clock()
	u.latest = target_ver
	H.upd_refresh_ui()
	local urls = {}
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, target_ver, K.UPD_FILE)
	end
	H.upd_fetch(urls, 1, 15, function(body)
		return H.upd_validate_script(body, target_ver)
	end, function(ok, body)
		if u.req_id ~= my_id then return end
		if not ok then
			u.st = "err"
			u.err = tostring(body or "dl")
			H.upd_refresh_ui()
			return
		end
		if body:sub(1, 3) == "\239\187\191" then body = body:sub(4) end
		local path = H.upd_script_path()
		local wrote = path ~= nil and H.upd_write_file(path, body) and H.upd_read_file(path) == body
		if not wrote then
			local fname = (path and path:match("([^/]+)$")) or K.UPD_FILE
			local rel_path = "scripts/" .. fname
			if rel_path ~= path and H.upd_write_file(rel_path, body) and H.upd_read_file(rel_path) == body then
				path = rel_path
				wrote = true
			end
		end
		if not wrote then
			if Log and type(Log.Write) == "function" then
				Log.Write("[Arc Pro] Update write failed: " .. tostring(path or "nil"))
			end
			u.st = "nowrite"
			u.err = "write"
			H.upd_refresh_ui()
			return
		end
		local path_low = path:lower()
		local tv_t = H.upd_parse_ver(target_ver)
		local all_files = H.upd_scan_files(true)
		for i = 1, #all_files do
			local f = all_files[i]
			if f.path:lower() ~= path_low and H.upd_path_safe(f.path) then
				local fb = H.upd_read_file(f.path)
				if fb ~= nil then
					if fb == body then
						if os and type(os.remove) == "function" then os.remove(f.path) end
					elseif tv_t and H.upd_ver_cmp(f.ver_t, tv_t) < 0 then
						local bak_p = H.upd_archive_old_file(f.path, f.ver, fb)
						if bak_p and os and type(os.remove) == "function" then
							os.remove(f.path)
						end
					elseif Log and type(Log.Write) == "function" then
						Log.Write("[Arc Pro] Conflict after update: kept " .. f.name .. " (" .. f.ver .. ")")
					end
				end
			end
		end
		H.upd_kv_set("upd_post_ver", target_ver)
		u.st = "ready"
		u.pending_reload = true
		local in_game_now = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
		u.force_reload = (manual and not in_game_now) and true or false
		u.reload_at = os.clock() + 1.2
		if u.card_open then u.card_mode = "ready" end
		H.upd_refresh_ui()
		if Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("arc_upd_toast_ready"), target_ver), 5.0)
		end
	end, function()
		return u.req_id ~= my_id
	end)
end

function H.upd_check(manual)
	local u = state.upd
	local clk = os.clock()
	if u.st == "downloading" and (clk - (u.busy_since or 0)) <= 125 then return end
	if u.st == "checking" and (clk - (u.busy_since or 0)) <= 30 then return end
	if type(K.UPD_MIRRORS) ~= "table" or #K.UPD_MIRRORS == 0 then
		H.upd_refresh_ui()
		if manual then H.upd_open_card("whatsnew") end
		return
	end
	local mode = ui.upd_mode and ui.upd_mode:Get() or 0
	if not manual and mode == 2 then return end
	u.req_id = (u.req_id or 0) + 1
	local my_id = u.req_id
	u.st = "checking"
	u.busy_since = clk
	H.upd_refresh_ui()
	local urls = {}
	for _, m in ipairs(K.UPD_MIRRORS) do
		urls[#urls + 1] = H.upd_mirror_url(m, "main", "version.txt")
	end
	H.upd_fetch(urls, 1, 6, function(body)
		return H.upd_parse_ver(body) ~= nil and not body:find("<")
	end, function(ok, body)
		if u.req_id ~= my_id then return end
		if not ok then
			u.st = "err"
			u.err = tostring(body or "ver")
			H.upd_refresh_ui()
			return
		end
		local rv_t = H.upd_parse_ver(body)
		local cv_t = H.upd_parse_ver(K.VERSION)
		if not rv_t or not cv_t then
			u.st = "err"
			H.upd_refresh_ui()
			return
		end
		local rv = string.format("v%d.%d.%d", rv_t[1], rv_t[2], rv_t[3])
		if H.upd_ver_cmp(rv_t, cv_t) <= 0 then
			u.checked_latest = true
			u.st = u.pending_reload and "ready" or "idle"
			H.upd_refresh_ui()
			if manual and not u.pending_reload and Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(L("arc_upd_toast_latest"), K.VERSION), 4.0)
			end
			return
		end
		u.latest = rv
		local cur_mode = ui.upd_mode and ui.upd_mode:Get() or 0
		if not manual and cur_mode == 1 then
			H.upd_install(rv, false)
			return
		end
		u.st = "avail"
		H.upd_refresh_ui()
		H.upd_fetch_changelog(rv, function(notes)
			if u.req_id ~= my_id then return end
			u.remote_notes = notes
			local skip_ver = tostring(H.upd_kv_get("upd_skip_ver", "") or "")
			local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
			if manual or ((not in_game) and rv ~= skip_ver and u.auto_shown ~= rv) then
				u.auto_shown = rv
				H.upd_open_card("avail")
			elseif u.notified ~= rv then
				u.notified = rv
				if Render and type(Render.CenteredNotification) == "function" then
					Render.CenteredNotification(string.format(L("arc_upd_toast_avail"), rv), 6.0)
				end
			end
		end)
	end, function()
		return u.req_id ~= my_id
	end)
end

function H.upd_dedup_on_load()
	local inst_key = "__" .. K.DB_KEY .. "_inst"
	local scan_key = "__" .. K.DB_KEY .. "_scan"
	local inst = _G and _G[inst_key] or nil
	if type(inst) == "table" then inst.loaded = true end
	if _G then _G[scan_key] = nil end
	local u = state.upd
	local removed, locked, need_reload = H.upd_consolidate_files()
	u.dup_warn = (locked > 0) and locked or nil
	if locked > 0 and Render and type(Render.CenteredNotification) == "function" then
		Render.CenteredNotification(string.format(L("arc_upd_toast_dedup_lock"), locked), 9.0)
	end
	if removed > 0 then
		if need_reload then
			H.upd_kv_set("dup_cleaned", tostring(removed))
			local now_ts = (os and type(os.time) == "function") and os.time() or 0
			local last_ts = tonumber(H.upd_kv_get("dup_reload_at", 0)) or 0
			if now_ts == 0 or (now_ts - last_ts) >= 60 then
				u.dup_reload_at = os.clock() + 1.0
				u.pending_reload = true
			elseif Render and type(Render.CenteredNotification) == "function" then
				Render.CenteredNotification(string.format(L("arc_upd_toast_dedup"), removed, K.UPD_FILE), 7.0)
			end
		elseif Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("arc_upd_toast_dedup"), removed, K.UPD_FILE), 7.0)
		end
	end
	local prev_cleaned = tonumber(H.upd_kv_get("dup_cleaned", "")) or 0
	if prev_cleaned > 0 and not u.dup_reload_at then
		H.upd_kv_set("dup_cleaned", nil)
		if Render and type(Render.CenteredNotification) == "function" then
			Render.CenteredNotification(string.format(L("arc_upd_toast_dedup"), prev_cleaned, K.UPD_FILE), 7.0)
		end
	end
end

function H.upd_tick()
	local u = state.upd
	local clk = os.clock()
	if clk - (u.last_tick or 0) < 0.05 then return end
	u.last_tick = clk
	local lang = localization.GetLanguage()
	local cur_mode_ui = ui.upd_mode and ui.upd_mode:Get() or 0
	if u.last_lang ~= lang or u.last_mode ~= cur_mode_ui then
		H.upd_refresh_ui()
	end
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	if (not u.post_checked) and not in_game then
		u.post_checked = true
		local pv = tostring(H.upd_kv_get("upd_post_ver", "") or "")
		if pv == K.VERSION then
			H.upd_kv_set("upd_post_ver", nil)
			H.upd_open_card("done")
		end
	end
	if u.dup_reload_at and clk >= u.dup_reload_at and not in_game then
		u.dup_reload_at = nil
		local now_ts = (os and type(os.time) == "function") and os.time() or 0
		if now_ts > 0 then H.upd_kv_set("dup_reload_at", now_ts) end
		if Engine and type(Engine.ReloadScriptSystem) == "function" then
			Engine.ReloadScriptSystem()
		end
		return
	end
	if u.pending_reload and u.reload_at and clk >= u.reload_at then
		if (not in_game) or u.force_reload then
			u.reload_at = nil
			if Engine and type(Engine.ReloadScriptSystem) == "function" then
				Engine.ReloadScriptSystem()
			end
			return
		end
	end
	if cur_mode_ui == 2 then return end
	if u.first then
		if clk - u.start_clock >= 2.0 then
			u.first = false
			u.next_tick = clk + K.UPD_CHECK_SEC
			H.upd_check(false)
		end
	elseif clk >= u.next_tick then
		u.next_tick = clk + K.UPD_CHECK_SEC
		H.upd_check(false)
	end
end

function H.upd_draw_btn(id, bx, by, bw, bh, label, accent_fill, e, ac)
	local hov = Input.IsCursorInRect(bx, by, bw, bh)
	local u = state.upd
	u.btns[#u.btns + 1] = { id = id, x = bx, y = by, w = bw, h = bh }
	local bg, bdr, txt
	if accent_fill == "primary" then
		local boost = hov and 18 or 0
		bg = Color(math.min(255, ac.r + boost), math.min(255, ac.g + boost), math.min(255, ac.b + boost), math.floor((hov and 245 or 220) * e))
		bdr = Color(math.min(255, ac.r + 25), math.min(255, ac.g + 25), math.min(255, ac.b + 25), math.floor(235 * e))
		txt = Color(255, 255, 255, math.floor(255 * e))
	elseif accent_fill == "soft" then
		bg = Color(255, 255, 255, math.floor((hov and 26 or 14) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 46 or 24) * e))
		txt = Color(230, 234, 242, math.floor(245 * e))
	else
		bg = Color(255, 255, 255, math.floor((hov and 18 or 6) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 30 or 14) * e))
		txt = Color(168, 175, 190, math.floor(235 * e))
	end
	Render.FilledRect(Vec2(bx, by), Vec2(bx + bw, by + bh), bg, 6, Enum.DrawFlags.RoundCornersAll)
	Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), bdr, 6, Enum.DrawFlags.RoundCornersAll, 1)
	local tsz = H.text_size(R.font_b, 12, label)
	Render.Text(R.font_b, 12, label, Vec2(bx + math.floor((bw - tsz.x) * 0.5), by + math.floor((bh - tsz.y) * 0.5)), txt)
end

function H.upd_stack_clear()
	local reg = _G and _G.__better_upd_cards
	if type(reg) == "table" and reg[K.DB_KEY] ~= nil then reg[K.DB_KEY] = nil end
	local u = state.upd
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if has_db and (not u or u._stack_db_at ~= 0) then
		if db["__better_uc_" .. K.DB_KEY] ~= nil then
			db["__better_uc_" .. K.DB_KEY] = nil
		end
	end
	if u then
		u._stack_db_at = 0
		u._stack_db_h = 0
		u._stack_op_ep = 0
	end
end

function H.upd_stack_collect(clk)
	local out = {}
	local seen = {}
	local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(clk)
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if has_db then
		local ids = { "invoker_pro", "tinker_pro", "arc_pro", "chen_pro", "meepo_pro", "techies_pro", "rubick_pro", K.DB_KEY }
		local idx_s = db["__better_uc_ids"]
		if type(idx_s) == "string" and idx_s ~= "" then
			for tok in idx_s:gmatch("[^,]+") do
				if tok ~= "" then ids[#ids + 1] = tok end
			end
		end
		for i = 1, #ids do
			local id = ids[i]
			if not seen[id] then
				local raw = db["__better_uc_" .. id]
				if type(raw) == "string" and raw ~= "" then
					local hs, os_s, ts_s = raw:match("^(%d+)|([%d%.]+)|(%d+)$")
					local h_v, op_v, ts_v = tonumber(hs), tonumber(os_s), tonumber(ts_s)
					if h_v and op_v and ts_v and math.abs(now_ep - ts_v) <= 3 then
						seen[id] = true
						out[#out + 1] = { id = id, h = h_v, opened_at = op_v }
					elseif ts_v and math.abs(now_ep - ts_v) > 8 then
						db["__better_uc_" .. id] = nil
					end
				end
			end
		end
	end
	local reg = _G and _G.__better_upd_cards
	if type(reg) == "table" then
		for k, v in pairs(reg) do
			if type(v) == "table" and (clk - (v.ts or 0)) <= 0.45 then
				if not seen[v.id] then
					seen[v.id] = true
					out[#out + 1] = { id = v.id, h = v.h or 260, opened_at = v.opened_at or 0 }
				end
			else
				reg[k] = nil
			end
		end
	end
	table.sort(out, function(a, b)
		if a.opened_at ~= b.opened_at then
			return (a.opened_at or 0) < (b.opened_at or 0)
		end
		return tostring(a.id) < tostring(b.id)
	end)
	return out
end

function H.upd_stack_pos(w, h, scr, clk)
	local now_ep = (os and type(os.time) == "function") and os.time() or math.floor(clk)
	local op_ep = state.upd and state.upd._stack_op_ep
	if not op_ep or op_ep <= 0 then
		op_ep = now_ep
		if state.upd then state.upd._stack_op_ep = op_ep end
	end
	if _G then
		if type(_G.__better_upd_cards) ~= "table" then _G.__better_upd_cards = {} end
		_G.__better_upd_cards[K.DB_KEY] = { id = K.DB_KEY, w = w, h = h, opened_at = op_ep, ts = clk }
	end
	local has_db = (type(db) == "userdata" or type(db) == "table")
	if has_db and state.upd then
		local h_i = math.floor(h)
		if (clk - (state.upd._stack_db_at or 0)) >= 0.45 or state.upd._stack_db_h ~= h_i then
			if (state.upd._stack_db_at or 0) == 0 then
				local idx_s = db["__better_uc_ids"]
				local cur_i = (type(idx_s) == "string") and idx_s or ""
				if not ("," .. cur_i .. ","):find("," .. K.DB_KEY .. ",", 1, true) then
					db["__better_uc_ids"] = (cur_i == "") and K.DB_KEY or (cur_i .. "," .. K.DB_KEY)
				end
			end
			state.upd._stack_db_at = clk
			state.upd._stack_db_h = h_i
			db["__better_uc_" .. K.DB_KEY] = string.format("%d|%.2f|%d", h_i, op_ep, now_ep)
		end
	end
	local list = H.upd_stack_collect(clk)
	if #list == 0 then
		return math.max(12, math.floor(scr.x - w - 20)), 64
	end
	local col = 0
	local y_cur = 64
	for i = 1, #list do
		local it = list[i]
		if it.id == K.DB_KEY then
			if y_cur > 64 and (y_cur + h) > (scr.y - 24) then
				col = col + 1
				y_cur = 64
			end
			break
		end
		local ih = it.h or 260
		if y_cur > 64 and (y_cur + ih) > (scr.y - 24) then
			col = col + 1
			y_cur = 64
		end
		y_cur = y_cur + ih + 12
	end
	return math.max(12, math.floor(scr.x - w - 20 - col * (w + 14))), y_cur
end

function H.upd_is_top_card(clk)
	local list = H.upd_stack_collect(clk)
	if #list == 0 then return true end
	return list[#list].id == K.DB_KEY
end

function H.upd_draw_card()
	local u = state.upd
	if not u.card_open then
		H.upd_stack_clear()
		if u.card_rect ~= nil then
			u.card_rect = nil
			u.btns = {}
			u.sb_rect = nil
			u.sb_drag = nil
		end
		return
	end
	local in_game = Engine and type(Engine.IsInGame) == "function" and Engine.IsInGame()
	if in_game and u.card_mode == "done" then
		u.card_open = false
		H.upd_stack_clear()
		u.card_rect = nil
		u.btns = {}
		u.sb_rect = nil
		u.sb_drag = nil
		return
	end
	H.ensure_render()
	local scr = Render.ScreenSize()
	local theme = H.panel_theme()
	local ac = theme.primary
	local clk = os.clock()
	R.panel_time = clk
	local t = H.clamp((clk - (u.card_opened_at or clk)) / 0.18, 0, 1)
	local inv_t = 1 - t
	local e = 1 - inv_t * inv_t * inv_t

	local w = 368
	local pad = 16
	local text_w = w - pad * 2 - 26
	local layout = H.upd_get_layout(text_w)
	local wrapped_secs = layout.sections
	local multi_ver = layout.multi_ver
	local content_h = layout.content_h
	local max_view_h = math.max(150, math.min(310, math.floor(scr.y * 0.42)))
	local view_h = math.min(content_h, max_view_h)
	u.max_scroll = math.max(0, content_h - view_h)
	u.scroll = H.clamp(u.scroll or 0, 0, u.max_scroll)

	local is_dl = (u.st == "downloading")
	local is_ready = (u.pending_reload == true) or (u.card_mode == "ready")
	local is_avail = (u.card_mode == "avail") and (not is_ready)
	local extra_h = (is_dl or is_ready) and 28 or 0
	local header_h = 46
	local footer_h = 30
	local h = pad + header_h + 10 + view_h + extra_h + 10 + footer_h + pad

	local px_s, py_s = H.upd_stack_pos(w, h, scr, clk)
	local px = px_s
	local py = math.floor(py_s + (1 - e) * 8)
	u.card_rect = { x = px, y = py, w = w, h = h }
	u.btns = {}

	H.panel_frame(px, py, w, h, theme, theme.main_background, 10, e * 0.96, false)

	local ih = H.img(K.HERO_ICON)
	local ix = px + pad
	local iy = py + pad + 2
	if ih then
		Render.Image(ih, Vec2(ix, iy), Vec2(24, 24), Color(255, 255, 255, math.floor(255 * e)), 5, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
	end

	local tx = ix + 34
	Render.Text(R.font_b, 14, L("arc_upd_card_title"), Vec2(tx, py + pad - 1), Color(242, 244, 248, math.floor(255 * e)))
	local sub_key = "arc_upd_card_sub_cur"
	if u.card_mode == "done" or is_ready then
		sub_key = "arc_upd_card_sub_done"
	elseif is_avail then
		sub_key = "arc_upd_card_sub_avail"
	end
	Render.Text(R.font_n, 12, L(sub_key), Vec2(tx, py + pad + 17), Color(158, 165, 178, math.floor(230 * e)))

	local pill_text = K.VERSION
	local pill_col = Color(ac.r, ac.g, ac.b, math.floor(225 * e))
	local pill_bg = Color(ac.r, ac.g, ac.b, math.floor(38 * e))
	if is_avail or is_dl then
		pill_text = K.VERSION .. " -> " .. tostring(u.latest or K.VERSION)
	elseif is_ready or u.card_mode == "done" then
		pill_text = tostring(u.latest or K.VERSION)
		pill_col = Color(94, 224, 140, math.floor(245 * e))
		pill_bg = Color(94, 224, 140, math.floor(36 * e))
	end
	local psz = H.text_size(R.font_b, 11, pill_text)
	local pw = psz.x + 14
	local ph = 20
	local cx = px + w - pad - 20
	local cy = py + pad + 1
	local pbx = cx - pw - 8
	local pby = cy + 1
	Render.FilledRect(Vec2(pbx, pby), Vec2(pbx + pw, pby + ph), pill_bg, 5, Enum.DrawFlags.RoundCornersAll)
	Render.Text(R.font_b, 11, pill_text, Vec2(pbx + 7, pby + 3), pill_col)

	local xhov = Input.IsCursorInRect(cx, cy, 20, 20)
	u.btns[#u.btns + 1] = { id = "close", x = cx, y = cy, w = 20, h = 20 }
	Render.FilledRect(Vec2(cx, cy), Vec2(cx + 20, cy + 20), Color(255, 255, 255, math.floor((xhov and 30 or 12) * e)), 5, Enum.DrawFlags.RoundCornersAll)
	Render.Text(R.font_b, 11, "X", Vec2(cx + 6, cy + 3), Color(210, 215, 224, math.floor((xhov and 255 or 200) * e)))

	local div_y = py + pad + header_h
	Render.FilledRect(Vec2(px + pad, div_y), Vec2(px + w - pad, div_y + 1), Color(255, 255, 255, math.floor(16 * e)))

	local body_top = div_y + 10
	local body_bot = body_top + view_h
	if (u.max_scroll or 0) > 0 and content_h > 0 then
		local trk_x = px + w - 12
		local trk_y0 = body_top + 2
		local trk_h = math.max(24, view_h - 4)
		local th_h = math.max(24, math.floor(trk_h * (view_h / content_h)))
		local travel = math.max(1, trk_h - th_h)
		if u.sb_drag then
			if Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
				local _, cur_my = Input.GetCursorPos()
				local new_ty = H.clamp(cur_my - (u.sb_drag.grab or 0), trk_y0, trk_y0 + travel)
				u.scroll = H.clamp(((new_ty - trk_y0) / travel) * u.max_scroll, 0, u.max_scroll)
			else
				u.sb_drag = nil
			end
		end
		local th_y = trk_y0 + math.floor(travel * ((u.scroll or 0) / u.max_scroll))
		u.sb_rect = {
			x = trk_x - 8, y = trk_y0 - 4, w = 20, h = trk_h + 8,
			trk_x = trk_x, trk_y0 = trk_y0, trk_h = trk_h,
			th_y = th_y, th_h = th_h, travel = travel,
		}
	else
		u.sb_rect = nil
		u.sb_drag = nil
	end
	local scroll_px = math.floor(u.scroll or 0)
	local base_y = body_top - scroll_px
	local vis_top = scroll_px - 24
	local vis_bot = scroll_px + view_h + 24
	local col_cur_bg = Color(ac.r, ac.g, ac.b, math.floor(38 * e))
	local col_cur_fg = Color(ac.r, ac.g, ac.b, math.floor(240 * e))
	local col_old_bg = Color(255, 255, 255, math.floor(16 * e))
	local col_old_fg = Color(175, 182, 196, math.floor(225 * e))
	local col_rule = Color(255, 255, 255, math.floor(14 * e))
	local col_dot = Color(ac.r, ac.g, ac.b, math.floor(235 * e))
	local col_txt = Color(224, 228, 236, math.floor(245 * e))
	Render.PushClip(Vec2(px + pad, body_top), Vec2(px + w - pad, body_bot), false)
	for s_i = 1, #wrapped_secs do
		local sec = wrapped_secs[s_i]
		if sec.y0 > vis_bot then break end
		if sec.y1 >= vis_top then
			if multi_ver then
				local sy = base_y + sec.y0
				if sy + 20 >= body_top and sy <= body_bot then
					local vpw = sec.vpw
					local is_cur_v = (s_i == 1)
					Render.FilledRect(Vec2(px + pad, sy), Vec2(px + pad + vpw, sy + 18), is_cur_v and col_cur_bg or col_old_bg, 4, Enum.DrawFlags.RoundCornersAll)
					Render.Text(R.font_b, 11, sec.ver, Vec2(px + pad + 6, sy + 2), is_cur_v and col_cur_fg or col_old_fg)
					Render.FilledRect(Vec2(px + pad + vpw + 8, sy + 9), Vec2(px + w - pad - 10, sy + 10), col_rule)
				end
			end
			local w_bullets = sec.bullets
			for b_i = 1, #w_bullets do
				local b = w_bullets[b_i]
				if b.y0 > vis_bot then break end
				if b.y1 >= vis_top then
					local by = base_y + b.y0
					Render.FilledCircle(Vec2(px + pad + 4, by + 8), 2.5, col_dot)
					local lines = b.lines
					for j = 1, #lines do
						local ly = by + (j - 1) * 17
						if ly + 17 >= body_top and ly <= body_bot then
							Render.Text(R.font_n, 13, lines[j], Vec2(px + pad + 14, ly), col_txt)
						end
					end
				end
			end
		end
	end
	Render.PopClip()

	if u.sb_rect then
		local sb = u.sb_rect
		local sb_hov = (u.sb_drag ~= nil) or Input.IsCursorInRect(sb.x, sb.y, sb.w, sb.h)
		Render.FilledRect(Vec2(sb.trk_x, sb.trk_y0), Vec2(sb.trk_x + 6, sb.trk_y0 + sb.trk_h), Color(255, 255, 255, math.floor((sb_hov and 28 or 18) * e)), 3, Enum.DrawFlags.RoundCornersAll)
		Render.FilledRect(Vec2(sb.trk_x, sb.th_y), Vec2(sb.trk_x + 6, sb.th_y + sb.th_h), Color(ac.r, ac.g, ac.b, math.floor((sb_hov and 245 or 185) * e)), 3, Enum.DrawFlags.RoundCornersAll)
	end

	local fy_base = body_bot
	if is_dl then
		Render.Text(R.font_n, 12, L("arc_upd_card_dl"), Vec2(px + pad, fy_base), Color(180, 186, 198, math.floor(240 * e)))
		local bar_y = fy_base + 17
		local bar_w = w - pad * 2
		Render.FilledRect(Vec2(px + pad, bar_y), Vec2(px + pad + bar_w, bar_y + 4), Color(255, 255, 255, math.floor(20 * e)), 2, Enum.DrawFlags.RoundCornersAll)
		local seg_w = math.floor(bar_w * 0.35)
		local travel = bar_w - seg_w
		local phase = (clk * 1.4) % 1
		local sx = px + pad + math.floor(travel * phase)
		Render.FilledRect(Vec2(sx, bar_y), Vec2(sx + seg_w, bar_y + 4), Color(ac.r, ac.g, ac.b, math.floor(235 * e)), 2, Enum.DrawFlags.RoundCornersAll)
	elseif is_ready then
		Render.Text(R.font_n, 12, L("arc_upd_card_ready"), Vec2(px + pad, fy_base + 4), Color(94, 224, 140, math.floor(245 * e)))
	end

	local fy = py + h - pad - footer_h
	local inner_w = w - pad * 2
	if is_ready then
		local bw1 = math.floor((inner_w - 8) * 0.6)
		local bw2 = inner_w - 8 - bw1
		H.upd_draw_btn("reload", px + pad, fy, bw1, footer_h, L("arc_upd_btn_reload"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + 8, fy, bw2, footer_h, L("arc_upd_btn_later"), "soft", e, ac)
	elseif is_avail then
		local gap = 6
		local bw3 = math.floor((inner_w - gap * 2) * 0.30)
		local bw2 = math.floor((inner_w - gap * 2) * 0.28)
		local bw1 = inner_w - gap * 2 - bw2 - bw3
		H.upd_draw_btn("update", px + pad, fy, bw1, footer_h, L("arc_upd_btn_update"), "primary", e, ac)
		H.upd_draw_btn("later", px + pad + bw1 + gap, fy, bw2, footer_h, L("arc_upd_btn_later"), "soft", e, ac)
		H.upd_draw_btn("skip", px + pad + bw1 + gap + bw2 + gap, fy, bw3, footer_h, L("arc_upd_btn_skip"), "ghost", e, ac)
	else
		H.upd_draw_btn("ok", px + pad, fy, inner_w, footer_h, L("arc_upd_btn_ok"), "soft", e, ac)
	end
end

function H.upd_on_key(data)
	local u = state.upd
	if not u.card_open or not data then return true end
	if data.key == Enum.ButtonCode.KEY_ESCAPE and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		if not H.upd_is_top_card(os.clock()) then return true end
		u.card_open = false
		H.upd_stack_clear()
		u.sb_drag = nil
		return false
	end
	local mx, my = Input.GetCursorPos()
	local r = u.card_rect
	local inside = r and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
	local is_scroll_up = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_UP)
		or (data.key == Enum.ButtonCode.KEY_MWHEELUP and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	local is_scroll_down = (data.event == Enum.EKeyEvent.EKeyEvent_SCROLL_DOWN)
		or (data.key == Enum.ButtonCode.KEY_MWHEELDOWN and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN)
	if (is_scroll_up or is_scroll_down) and inside then
		if (u.max_scroll or 0) > 0 then
			u.scroll = H.clamp((u.scroll or 0) + (is_scroll_up and -42 or 42), 0, u.max_scroll)
		end
		return false
	end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		local sb = u.sb_rect
		if sb and (u.max_scroll or 0) > 0 and mx >= sb.x and mx <= sb.x + sb.w and my >= sb.y and my <= sb.y + sb.h then
			if my >= sb.th_y and my <= sb.th_y + sb.th_h then
				u.sb_drag = { grab = my - sb.th_y }
			else
				local new_ty = H.clamp(my - sb.th_h * 0.5, sb.trk_y0, sb.trk_y0 + sb.travel)
				u.scroll = H.clamp(((new_ty - sb.trk_y0) / sb.travel) * u.max_scroll, 0, u.max_scroll)
				u.sb_drag = { grab = sb.th_h * 0.5 }
			end
			u.mouse_down = true
			return false
		end
		if inside then
			u.mouse_down = true
			return false
		end
		return true
	elseif data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if u.sb_drag then
			u.sb_drag = nil
			u.mouse_down = false
			return false
		end
		if not u.mouse_down then return true end
		u.mouse_down = false
		if inside then
			for i = 1, #u.btns do
				local b = u.btns[i]
				if mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
					if b.id == "close" or b.id == "later" or b.id == "ok" then
						u.card_open = false
						H.upd_stack_clear()
					elseif b.id == "skip" then
						if u.latest then H.upd_kv_set("upd_skip_ver", u.latest) end
						u.card_open = false
						H.upd_stack_clear()
					elseif b.id == "update" then
						if u.latest then H.upd_install(u.latest, true) end
					elseif b.id == "reload" then
						if Engine and type(Engine.ReloadScriptSystem) == "function" then
							H.upd_stack_clear()
							Engine.ReloadScriptSystem()
						end
					end
					break
				end
			end
			return false
		end
	end
	return true
end

function H.cfg_schema()
	return {
		{ k = "mp", w = "manual_pause", t = "f", def = 4.0 },
		{ k = "us", w = "umbrella_synergy", t = "b", def = true },
		{ k = "ckm", w = "clone_key_mode", t = "i", def = 0 },
		{ k = "csc", w = "clone_spawn_for_combo", t = "b", def = true },
		{ k = "cac", w = "clone_after_combo", t = "f", def = 3.0 },
		{ k = "cmc", w = "clone_move_cursor", t = "b", def = true },
		{ k = "caf", w = "clone_auto_fight", t = "b", def = true },
		{ k = "car", w = "clone_auto_radius", t = "i", def = 1050 },
		{ k = "tm", w = "target_mode", t = "i", def = 0 },
		{ k = "tr", w = "target_radius", t = "i", def = 700 },
		{ k = "cm", w = "combo_mode", t = "i", def = 0 },
		{ k = "og", w = "order_gap", t = "i", def = 50 },
		{ k = "fo", w = "fast_orders", t = "b", def = true },
		{ k = "hs", w = "humanizer_safe", t = "b", def = false },
		{ k = "hf", w = "hold_first", t = "b", def = true },
		{ k = "cc", w = "cc_chain", t = "b", def = true },
		{ k = "rb", w = "respect_bkb", t = "b", def = true },
		{ k = "rl", w = "respect_lotus", t = "b", def = true },
		{ k = "rm", w = "respect_bm", t = "b", def = true },
		{ k = "rmm", w = "bm_mode", t = "i", def = 0, min = 0, max = 1 },
		{ k = "rmc", w = "bm_clone_ignore", t = "b", def = false },
		{ k = "fsm", w = "flux_skip_muted", t = "b", def = false },
		{ k = "fss", w = "flux_scep_stack", t = "b", def = false },
		{ k = "tsm", w = "target_summons", t = "b", def = true },
		{ k = "tdm", w = "td_spawn_mode", t = "i", def = 0 },
		{ k = "ow", w = "orbwalk", t = "b", def = false },
		{ k = "kd", w = "keep_dist", t = "i", def = 78 },
		{ k = "mcnt", w = "move_cursor_no_target", t = "b", def = true },
		{ k = "df", w = "double_first", t = "b", def = true },
		{ k = "ae", w = "aoe_escape", t = "b", def = true },
		{ k = "dfa", w = "dfield_auto", t = "b", def = true },
		{ k = "dfe", w = "dfield_enemies", t = "i", def = 2 },
		{ k = "dfo", w = "dfield_overlap", t = "i", def = 3 },
		{ k = "dfom", w = "dfield_omnislash", t = "b", def = true },
		{ k = "dfs", w = "dfield_stay", t = "b", def = true },
		{ k = "fm", w = "field_mode", t = "i", def = 0 },
		{ k = "fem", w = "field_edge_margin", t = "i", def = 22 },
		{ k = "fnw", w = "field_no_waste", t = "b", def = true },
		{ k = "sp", w = "spark_smart", t = "b", def = true },
		{ k = "sac", w = "spark_avoid_creeps", t = "b", def = true },
		{ k = "ssc", w = "spark_strict_creeps", t = "b", def = false },
		{ k = "spl", w = "spark_lead", t = "i", def = 95, min = 0, max = 130 },
		{ k = "sas", w = "spark_anti_strafe", t = "b", def = true },
		{ k = "spt", w = "spark_traps", t = "b", def = true },
		{ k = "sps", w = "spark_stagger", t = "b", def = true },
		{ k = "ssl", w = "spark_skip_late", t = "b", def = true },
		{ k = "ssv", w = "spark_skip_lvl", t = "i", def = 0 },
		{ k = "ssm", w = "spark_skip_min", t = "i", def = 0 },
		{ k = "ssd", w = "spark_skip_dist", t = "i", def = 0, min = 0, max = 900 },
		{ k = "scs", w = "spark_chase_slow", t = "b", def = true },
		{ k = "fogm", w = "fog_memory", t = "f", def = 1.5 },
		{ k = "bm", w = "blink_mode", t = "i", def = 0 },
		{ k = "btr", w = "blink_td_relay", t = "b", def = true },
		{ k = "pm", w = "pike_mode", t = "i", def = 0 },
		{ k = "mm", w = "manta_mode", t = "i", def = 0 },
		{ k = "mmn", w = "manta_main", t = "b", def = true },
		{ k = "mif", w = "manta_in_field", t = "b", def = true },
		{ k = "mip", w = "manta_idle_push", t = "b", def = true },
		{ k = "bkb", w = "bkb_enemies", t = "i", def = 2 },
		{ k = "eb", w = "eblade_sync", t = "b", def = true },
		{ k = "un", w = "use_neutrals", t = "b", def = true },
		{ k = "eu", w = "escape_use_ult", t = "b", def = true },
		{ k = "ef", w = "escape_to_fountain", t = "b", def = true },
		{ k = "im", w = "idle_mode", t = "i", def = 1 },
		{ k = "id", w = "idle_delay", t = "i", def = 3 },
		{ k = "flm", w = "farm_lane_mode", t = "i", def = 0 },
		{ k = "fj", w = "farm_jungle", t = "b", def = true },
		{ k = "fa", w = "farm_ancients", t = "b", def = false },
		{ k = "ft", w = "farm_tp", t = "b", def = true },
		{ k = "ftb", w = "farm_tp_bot_only", t = "b", def = true },
		{ k = "fta", w = "farm_tp_auto", t = "b", def = true },
		{ k = "fto", w = "farm_tp_early_own", t = "b", def = true },
		{ k = "fttop", w = "farm_tp_top", t = "b", def = true },
		{ k = "ftmid", w = "farm_tp_mid", t = "b", def = true },
		{ k = "ftbot", w = "farm_tp_bot", t = "b", def = true },
		{ k = "ftt", w = "farm_tp_min_ttl", t = "i", def = 6 },
		{ k = "ftp", w = "farm_tower_push", t = "b", def = true },
		{ k = "ftd", w = "farm_tower_deaggro", t = "b", def = true },
		{ k = "fts", w = "farm_tp_spark", t = "b", def = true },
		{ k = "f1", w = "farm_fight_1v1", t = "b", def = true },
		{ k = "fls", w = "farm_last_stand", t = "b", def = true },
		{ k = "fr", w = "farm_retreat_gank", t = "b", def = true },
		{ k = "fsr", w = "farm_spark_ranged", t = "b", def = true },
		{ k = "far", w = "farm_auto_rune", t = "b", def = true },
		{ k = "sa", w = "save_auto", t = "b", def = true },
		{ k = "shp", w = "save_hp_pct", t = "i", def = 38 },
		{ k = "amm", w = "auto_midas_main", t = "b", def = true },
		{ k = "amc", w = "auto_midas_clone", t = "b", def = true },
		{ k = "al", w = "auto_linken", t = "b", def = true },
		{ k = "as", w = "auto_solar", t = "b", def = true },
		{ k = "bd", w = "before_death", t = "b", def = true },
		{ k = "au", w = "auto_unsleep", t = "b", def = true },
		{ k = "cks", w = "clone_ks", t = "b", def = true },
		{ k = "rp", w = "rune_pull", t = "b", def = false },
		{ k = "rcc", w = "rune_click_cast", t = "b", def = true },
		{ k = "rao", w = "rune_alt_only", t = "b", def = false },
		{ k = "rcm", w = "rune_cutoff_min", t = "i", def = 20 },
		{ k = "rrs", w = "rune_remind_sec", t = "i", def = 15 },
		{ k = "ai", w = "anti_init", t = "b", def = true },
		{ k = "aih", w = "ai_hook", t = "b", def = true },
		{ k = "aiha", w = "ai_hook_allies", t = "b", def = true },
		{ k = "air", w = "ai_roll", t = "i", def = 1 },
		{ k = "ais", w = "ai_skillshots", t = "b", def = true },
		{ k = "aiu", w = "ai_use_ult", t = "b", def = true },
		{ k = "uis", w = "ui_style", t = "i", def = 2 },
		{ k = "hum", w = "hide_under_menu", t = "b", def = true },
		{ k = "hcd", w = "hud_ctrl_drag", t = "b", def = true },
		{ k = "cp", w = "clone_panel", t = "b", def = true },
		{ k = "cps", w = "clone_panel_scale", t = "i", def = 100 },
		{ k = "hfc", w = "hud_farm_ctrl", t = "b", def = false },
		{ k = "kbp", w = "kb_panel", t = "b", def = true },
		{ k = "kbo", w = "kb_only_active", t = "b", def = false },
		{ k = "kbu", w = "kb_umbrella", t = "b", def = true },
		{ k = "kbs", w = "kb_scale", t = "i", def = 100 },
		{ k = "ib", w = "inv_badges", t = "b", def = true },
		{ k = "ic", w = "inv_ctrl", t = "b", def = false },
		{ k = "ht", w = "hud_toasts", t = "b", def = true },
		{ k = "vsp", w = "vis_spark", t = "b", def = true },
		{ k = "vf", w = "vis_field", t = "b", def = true },
		{ k = "vrr", w = "vis_rune_ring", t = "b", def = true },
		{ k = "vt", w = "vis_target", t = "b", def = true },
		{ k = "vch", w = "vis_clone_head", t = "b", def = true },
		{ k = "vrm", w = "vis_rune_remind", t = "b", def = true },
		{ k = "bthm", w = "bt_hex_mode", t = "i", def = 0, min = 0, max = 5 },
		{ k = "bttf", w = "bt_teamfight", t = "i", def = 0, min = 0, max = 2 },
		{ k = "btrh", w = "bt_reserve_hex", t = "b", def = true },
		{ k = "btcd", w = "bt_check_dispel", t = "b", def = true },
		{ k = "btes", w = "bt_extend_sil", t = "b", def = true },
		{ k = "btsd", w = "bt_skip_dying", t = "b", def = true },
		{ k = "btmg", w = "bt_min_gain", t = "i", def = 120, min = 0, max = 500 },
		{ k = "cgp", w = "cluster_gleipnir", t = "b", def = true },
		{ k = "ecmp", w = "escort_camp", t = "b", def = false },
		{ k = "ecmr", w = "escort_camp_rad", t = "i", def = 750, min = 450, max = 1100 },
		{ k = "mkm", w = "combo_key_mode", t = "i", def = 0, min = 0, max = 1 },
		{ k = "cttl", w = "capture_ttl", t = "f", def = 5.0, min = 2.0, max = 10.0 },
		{ k = "crng", w = "capture_range", t = "i", def = 1600, min = 900, max = 2200 },
	}
end

function H.cfg_default_lists()
	local out = {}
	for lk, spec in pairs(K.MS_DEFAULTS) do
		local arr = {}
		for i = 1, #spec.rows do
			arr[i] = { id = spec.rows[i][1], on = spec.rows[i][3] == true }
		end
		out[lk] = arr
	end
	return out
end

function H.cfg_capture_lists()
	local out = {}
	for lk, spec in pairs(K.MS_DEFAULTS) do
		local w = ui[spec.w]
		local arr = {}
		local valid = {}
		for i = 1, #spec.rows do valid[spec.rows[i][1]] = true end
		local seen = {}
		if w and type(w.List) == "function" then
			local cur = w:List() or {}
			for i = 1, #cur do
				local id = cur[i]
				if valid[id] and not seen[id] then
					seen[id] = true
					arr[#arr + 1] = { id = id, on = (w:Get(id) == true) }
				end
			end
		end
		for i = 1, #spec.rows do
			local id = spec.rows[i][1]
			if not seen[id] then
				arr[#arr + 1] = { id = id, on = spec.rows[i][3] == true }
			end
		end
		out[lk] = arr
	end
	return out
end

function H.cfg_apply_lists(lists)
	if type(lists) ~= "table" then return end
	for lk, spec in pairs(K.MS_DEFAULTS) do
		local arr = lists[lk]
		local w = ui[spec.w]
		if w and type(arr) == "table" and type(w.Update) == "function" then
			local by_id = {}
			for i = 1, #spec.rows do
				by_id[spec.rows[i][1]] = spec.rows[i]
			end
			local rows = {}
			local seen = {}
			for i = 1, #arr do
				local entry = arr[i]
				local src = entry and by_id[entry.id] or nil
				if src and not seen[entry.id] then
					seen[entry.id] = true
					rows[#rows + 1] = { src[1], src[2], entry.on == true }
				end
			end
			for i = 1, #spec.rows do
				local src = spec.rows[i]
				if not seen[src[1]] then
					rows[#rows + 1] = { src[1], src[2], src[3] == true }
				end
			end
			w:Update(rows, spec.expanded == true, true)
		end
	end
end

function H.cfg_encode_lists(lists)
	local order = { "am", "it", "lp", "fu", "sv" }
	local out = {}
	for oi = 1, #order do
		local lk = order[oi]
		local spec = K.MS_DEFAULTS[lk]
		local arr = lists and lists[lk] or nil
		if spec and type(arr) == "table" then
			local idx_map = {}
			for i = 1, #spec.rows do idx_map[spec.rows[i][1]] = i end
			local toks = {}
			local same = (#arr == #spec.rows)
			for i = 1, #arr do
				local r = arr[i]
				local idn = r and idx_map[r.id] or nil
				if idn then
					toks[#toks + 1] = (r.on and "+" or "-") .. tostring(idn)
					if idn ~= i or (r.on == true) ~= (spec.rows[i][3] == true) then
						same = false
					end
				end
			end
			if not same and #toks == #spec.rows then
				out[#out + 1] = "@" .. lk .. "=" .. table.concat(toks, ",")
			end
		end
	end
	return out
end

function H.cfg_decode_list(lk, raw)
	local spec = K.MS_DEFAULTS[lk]
	if not spec or type(raw) ~= "string" then return nil end
	local n = #spec.rows
	local seen = {}
	local arr = {}
	for tok in raw:gmatch("[^,]+") do
		local sign, num_s = tok:match("^([%+%-])(%d+)$")
		local idn = num_s and tonumber(num_s) or nil
		if not sign or not idn or idn < 1 or idn > n or seen[idn] then
			return nil
		end
		seen[idn] = true
		arr[#arr + 1] = { id = spec.rows[idn][1], on = (sign == "+") }
	end
	if #arr ~= n then return nil end
	return arr
end

function H.cfg_unique_user_name(base_nm)
	if not state.cfg.user_map[base_nm] and not H.cfg_is_builtin(base_nm) then
		return base_nm
	end
	local i = 2
	while i <= 99 do
		local cand = base_nm .. " (" .. tostring(i) .. ")"
		if not state.cfg.user_map[cand] and not H.cfg_is_builtin(cand) then
			return cand
		end
		i = i + 1
	end
	return base_nm .. " (copy)"
end

function H.cfg_crc16(s)
	local crc = 0xFFFF
	for i = 1, #s do
		crc = crc ~ string.byte(s, i)
		for _ = 1, 8 do
			if (crc & 1) ~= 0 then
				crc = (crc >> 1) ~ 0xA001
			else
				crc = crc >> 1
			end
		end
	end
	return string.format("%04X", crc & 0xFFFF)
end

function H.cfg_set_status(msg)
	if not ui.cfg_status then return end
	local s = tostring(msg or "")
	ui.cfg_status:ForceLocalization(s)
	ui.cfg_status:Name(s)
end

function H.cfg_capture_current()
	local snap = {}
	local schema = H.cfg_schema()
	for i = 1, #schema do
		local sc = schema[i]
		local w = ui[sc.w]
		if w and type(w.Get) == "function" then
			snap[sc.k] = w:Get()
		else
			snap[sc.k] = sc.def
		end
	end
	return snap
end

function H.cfg_apply_snapshot(snap, lists)
	if type(snap) ~= "table" then return end
	state.cfg.applying = true
	local schema = H.cfg_schema()
	for i = 1, #schema do
		local sc = schema[i]
		local w = ui[sc.w]
		local val = snap[sc.k]
		if val == nil then val = sc.def end
		if w and type(w.Set) == "function" and val ~= nil then
			if sc.t == "b" then
				w:Set(val == true or val == 1 or val == "1")
			elseif sc.t == "i" then
				local nv = math.floor(tonumber(val) or sc.def)
				if sc.min and nv < sc.min then nv = sc.min end
				if sc.max and nv > sc.max then nv = sc.max end
				w:Set(nv)
			else
				local nv = tonumber(val) or sc.def
				if sc.min and nv < sc.min then nv = sc.min end
				if sc.max and nv > sc.max then nv = sc.max end
				w:Set(nv)
			end
		end
	end
	if lists then
		H.cfg_apply_lists(lists)
	end
	state.cfg.applying = false
	refresh_disabled()
end

function H.cfg_clean_name(name)
	return tostring(name or ""):gsub("[#;|=\r\n]", ""):gsub("^%s+", ""):gsub("%s+$", "")
end

function H.cfg_encode(name, snap, lists)
	local schema = H.cfg_schema()
	local parts = {}
	for i = 1, #schema do
		local sc = schema[i]
		local v = snap[sc.k]
		if v ~= nil and v ~= sc.def then
			if sc.t == "b" then
				parts[#parts + 1] = sc.k .. "=" .. (v and "1" or "0")
			elseif sc.t == "f" then
				parts[#parts + 1] = sc.k .. "=" .. string.format("%.1f", tonumber(v) or sc.def)
			else
				parts[#parts + 1] = sc.k .. "=" .. tostring(math.floor(tonumber(v) or sc.def))
			end
		end
	end
	if lists then
		local list_parts = H.cfg_encode_lists(lists)
		for i = 1, #list_parts do
			parts[#parts + 1] = list_parts[i]
		end
	end
	local clean_name = H.cfg_clean_name(name)
	if clean_name == "" then clean_name = "Custom" end
	local hdr = lists and "AWP2#" or "AWP1#"
	local body = hdr .. clean_name .. "#" .. table.concat(parts, ";")
	return body .. "#" .. H.cfg_crc16(body)
end

function H.cfg_decode(code)
	if type(code) ~= "string" or #code > 4096 then return nil, nil, nil, false end
	local s = code:gsub("^%s+", ""):gsub("%s+$", "")
	local hdr, nm_raw, payload, crc = s:match("^(AWP[12])#([^#]+)#([^#]*)#([0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f])$")
	if not hdr then return nil, nil, nil, false end
	local body = hdr .. "#" .. nm_raw .. "#" .. payload
	if H.cfg_crc16(body) ~= crc:upper() then return nil, nil, nil, false end
	local nm = H.cfg_clean_name(nm_raw)
	if nm == "" then return nil, nil, nil, false end
	local schema = H.cfg_schema()
	local by_k = {}
	local snap = {}
	for i = 1, #schema do
		local sc = schema[i]
		by_k[sc.k] = sc
		snap[sc.k] = sc.def
	end
	local is_v2 = (hdr == "AWP2")
	local lists = is_v2 and H.cfg_default_lists() or nil
	local seen_k = {}
	for tok in payload:gmatch("[^;]+") do
		if is_v2 and tok:sub(1, 1) == "@" then
			local lk, raw_l = tok:match("^@([a-z]+)=(.+)$")
			if not lk or seen_k["@" .. lk] then return nil, nil, nil, false end
			seen_k["@" .. lk] = true
			local dec = H.cfg_decode_list(lk, raw_l)
			if not dec then return nil, nil, nil, false end
			lists[lk] = dec
		else
			local k, v = tok:match("^([%w_]+)=(.+)$")
			if not k or seen_k[k] then return nil, nil, nil, false end
			seen_k[k] = true
			local sc = by_k[k]
			if sc then
				if sc.t == "b" then
					if v == "1" or v == "true" then
						snap[k] = true
					elseif v == "0" or v == "false" then
						snap[k] = false
					else
						return nil, nil, nil, false
					end
				elseif sc.t == "i" then
					local nv = tonumber(v)
					if not nv or math.floor(nv) ~= nv then return nil, nil, nil, false end
					if (sc.min and nv < sc.min) or (sc.max and nv > sc.max) then return nil, nil, nil, false end
					snap[k] = nv
				else
					local nv = tonumber(v)
					if not nv or nv ~= nv or math.abs(nv) == math.huge then return nil, nil, nil, false end
					if (sc.min and nv < sc.min) or (sc.max and nv > sc.max) then return nil, nil, nil, false end
					snap[k] = nv
				end
			end
		end
	end
	return nm, snap, lists, (not is_v2)
end

function H.cfg_is_builtin(name)
	for i = 1, #K.BUILTIN_NAMES do
		if K.BUILTIN_NAMES[i] == name then return true end
	end
	return false
end

function H.cfg_save_store()
	local chunks = {}
	for nm, rec in pairs(state.cfg.user_map) do
		if type(nm) == "string" and nm ~= "" and type(rec) == "table" then
			local snap = rec.snap or rec
			local lists = rec.snap and rec.lists or nil
			chunks[#chunks + 1] = H.cfg_encode(nm, snap, lists)
		end
	end
	table.sort(chunks)
	H.upd_kv_set("profiles_v1", table.concat(chunks, "\n"))
end

function H.cfg_rebuild_combo(select_name)
	local names = {}
	local disp = { "arc_pre_std", "arc_pre_legit", "arc_pre_rage" }
	for i = 1, #K.BUILTIN_NAMES do
		names[#names + 1] = K.BUILTIN_NAMES[i]
	end
	local ulist = {}
	for nm in pairs(state.cfg.user_map) do
		ulist[#ulist + 1] = nm
	end
	table.sort(ulist)
	for i = 1, #ulist do
		names[#names + 1] = ulist[i]
		disp[#disp + 1] = ulist[i]
	end
	state.cfg.names = names
	local idx = 0
	if select_name then
		for i = 1, #names do
			if names[i] == select_name then
				idx = i - 1
				break
			end
		end
	end
	if ui.cfg_profile then
		ui.cfg_profile:Update(disp, idx)
	end
end

function H.cfg_init()
	if state.cfg.loaded then return end
	state.cfg.loaded = true
	local raw = tostring(H.upd_kv_get("profiles_v1", "") or "")
	if raw ~= "" then
		for line in raw:gmatch("[^\r\n]+") do
			local nm, snap, lists = H.cfg_decode(line)
			if nm and snap and not H.cfg_is_builtin(nm) then
				state.cfg.user_map[nm] = { snap = snap, lists = lists }
			end
		end
	end
	if not state.cfg.user_map["My Backup"] and H.upd_kv_get("backup_init", "") == "" then
		state.cfg.user_map["My Backup"] = { snap = H.cfg_capture_current(), lists = H.cfg_capture_lists() }
		H.upd_kv_set("backup_init", "1")
		H.cfg_save_store()
	end
	H.cfg_rebuild_combo("Standard")
end

function H.cfg_selected_name()
	local idx = (ui.cfg_profile and ui.cfg_profile:Get() or 0) + 1
	return state.cfg.names[idx] or "Standard"
end

function H.cfg_load_by_name(nm)
	if H.cfg_is_builtin(nm) then
		local base = {}
		local schema = H.cfg_schema()
		for i = 1, #schema do
			base[schema[i].k] = schema[i].def
		end
		local ov = K.BUILTIN_PROFILES[nm]
		if ov then
			for k, v in pairs(ov) do base[k] = v end
		end
		H.cfg_apply_snapshot(base, H.cfg_default_lists())
		H.cfg_set_status(string.format(L("arc_cfg_st_loaded"), nm))
		return
	end
	local rec = state.cfg.user_map[nm]
	if rec then
		local snap = rec.snap or rec
		local lists = rec.snap and rec.lists or nil
		H.cfg_apply_snapshot(snap, lists)
		H.cfg_set_status(string.format(L("arc_cfg_st_loaded"), nm))
	end
end

function H.wire_ui_buttons()
	if ui.debug_dump then
		ui.debug_dump:SetCallback(function() H.dump_debug_log() end)
	end
	if ui.upd_check then
		ui.upd_check:SetCallback(function() H.upd_check(true) end)
	end
	if ui.upd_changelog then
		ui.upd_changelog:SetCallback(function() H.upd_open_card("whatsnew") end)
	end
	if ui.upd_reload then
		ui.upd_reload:SetCallback(function()
			if Engine and type(Engine.ReloadScriptSystem) == "function" then
				H.upd_stack_clear()
				Engine.ReloadScriptSystem()
			end
		end)
	end
	if ui.cfg_load then
		ui.cfg_load:SetCallback(function()
			H.cfg_load_by_name(H.cfg_selected_name())
		end)
	end
	if ui.cfg_save then
		ui.cfg_save:SetCallback(function()
			local nm = H.cfg_selected_name()
			if H.cfg_is_builtin(nm) then
				H.cfg_set_status(L("arc_cfg_st_protected"))
				return
			end
			state.cfg.user_map[nm] = { snap = H.cfg_capture_current(), lists = H.cfg_capture_lists() }
			H.cfg_save_store()
			H.cfg_set_status(string.format(L("arc_cfg_st_saved"), nm))
		end)
	end
	if ui.cfg_save_as then
		ui.cfg_save_as:SetCallback(function()
			local raw = ui.cfg_name and ui.cfg_name:Get() or ""
			local nm = H.cfg_clean_name(raw)
			if nm == "" or H.cfg_is_builtin(nm) then
				H.cfg_set_status(L("arc_cfg_st_bad_name"))
				return
			end
			nm = H.cfg_unique_user_name(nm)
			state.cfg.user_map[nm] = { snap = H.cfg_capture_current(), lists = H.cfg_capture_lists() }
			H.cfg_save_store()
			H.cfg_rebuild_combo(nm)
			if ui.cfg_name then ui.cfg_name:Set("") end
			H.cfg_set_status(string.format(L("arc_cfg_st_saved"), nm))
		end)
	end
	if ui.cfg_delete then
		ui.cfg_delete:SetCallback(function()
			local nm = H.cfg_selected_name()
			if H.cfg_is_builtin(nm) then
				H.cfg_set_status(L("arc_cfg_st_protected"))
				return
			end
			state.cfg.user_map[nm] = nil
			H.cfg_save_store()
			H.cfg_rebuild_combo("Standard")
			H.cfg_set_status(string.format(L("arc_cfg_st_deleted"), nm))
		end)
	end
	if ui.cfg_reset then
		ui.cfg_reset:SetCallback(function()
			H.cfg_load_by_name("Standard")
			H.cfg_rebuild_combo("Standard")
		end)
	end
	if ui.cfg_export then
		ui.cfg_export:SetCallback(function()
			local code = H.cfg_encode(H.cfg_selected_name(), H.cfg_capture_current(), H.cfg_capture_lists())
			if ui.cfg_code then ui.cfg_code:Set(code) end
			H.cfg_set_status(string.format(L("arc_cfg_st_exported"), #code))
		end)
	end
	if ui.cfg_import then
		ui.cfg_import:SetCallback(function()
			local raw = ui.cfg_code and ui.cfg_code:Get() or ""
			local nm, snap, lists, is_legacy = H.cfg_decode(raw)
			if not nm or not snap then
				H.cfg_set_status(L("arc_cfg_st_bad_code"))
				return
			end
			H.cfg_apply_snapshot(snap, lists)
			local saved_nm = nm
			local renamed = false
			if not H.cfg_is_builtin(nm) then
				saved_nm = H.cfg_unique_user_name(nm)
				renamed = (saved_nm ~= nm)
				state.cfg.user_map[saved_nm] = { snap = snap, lists = lists }
				H.cfg_save_store()
				H.cfg_rebuild_combo(saved_nm)
			end
			if is_legacy then
				H.cfg_set_status(string.format(L("arc_cfg_st_partial"), saved_nm))
			elseif renamed then
				H.cfg_set_status(string.format(L("arc_cfg_st_renamed"), saved_nm))
			else
				H.cfg_set_status(string.format(L("arc_cfg_st_imported"), saved_nm))
			end
		end)
	end
end

function H.angle_diff_rad(a, b)
	local d = (a - b) % (math.pi * 2)
	if d > math.pi then d = d - math.pi * 2 end
	return d
end

function H.is_venge_scepter_ghost(h, _)
	if not h then return false end
	if NPC.GetUnitName(h) ~= "npc_dota_hero_vengefulspirit" then return false end
	if NPC.HasModifier(h, "modifier_vengefulspirit_hybrid_special")
		or NPC.HasModifier(h, "modifier_vengefulspirit_command_aura_illusion")
	then
		return true
	end
	return false
end

function H.is_heavy_summon(u)
	if not u then return false end
	local nm = NPC.GetUnitName(u)
	if not nm then return false end
	for i = 1, #K.HEAVY_SUMMON_PREFIXES do
		local pref = K.HEAVY_SUMMON_PREFIXES[i]
		if nm:sub(1, #pref) == pref then
			return true
		end
	end
	return false
end

function H.update_enemies(me, now)
	local my_team = Entity.GetTeamNum(me)
	local heroes = Heroes.GetAll()
	local elist = state.enemy_list
	local n_out = 0
	local seen = {}

	local real_venge_dead = false
	for i = 1, #heroes do
		local h = heroes[i]
		if h and Entity.GetTeamNum(h) ~= my_team and not NPC.IsIllusion(h)
			and NPC.GetUnitName(h) == "npc_dota_hero_vengefulspirit"
		then
			if not Entity.IsAlive(h) then
				real_venge_dead = true
			end
		end
	end

	local function record_unit(h, is_summon, is_venge_ghost)
		local idx = Entity.GetIndex(h)
		seen[idx] = true
		local e = state.enemies[idx]
		if not e or e.ent ~= h then
			e = { idx = idx, ent = h, vx = 0, vy = 0, spd = 0, strafe_score = 0, yaw = 0, last_t = now, straight_since = now }
			state.enemies[idx] = e
		end
		local x, y, z = Entity.GetAbsOriginXYZ(h)
		local is_vis = NPC.IsVisible(h) == true
		local is_running = NPC.IsRunning(h)
		local _, yaw_deg = Entity.GetRotationPYR(h)
		local yaw = (yaw_deg or 0) * (math.pi / 180)
		local dt = now - (e.last_t or now)
		if dt >= 0.015 and dt <= 0.45 and e.x and not e.dormant and is_vis then
			local rvx = (x - e.x) / dt
			local rvy = (y - e.y) / dt
			local rspd = math.sqrt(rvx * rvx + rvy * rvy)
			if (not is_running) or rspd > 1350 then
				if (e.spd or 0) > 60 and not is_running then
					e.stopped_at = now
				end
				e.vx, e.vy, e.spd = 0, 0, 0
				e.last_move_vx, e.last_move_vy = 0, 0
				e.straight_since = now
			elseif rspd < 18 then
				e.vx, e.vy = (e.vx or 0) * 0.15, (e.vy or 0) * 0.15
				e.spd = math.sqrt(e.vx * e.vx + e.vy * e.vy)
				if e.spd < 15 then
					e.vx, e.vy, e.spd = 0, 0, 0
					e.last_move_vx, e.last_move_vy = 0, 0
				end
			else
				local old_spd = e.spd or 0
				local sharp_turn = old_spd > 45 and ((rvx * (e.vx or 0) + rvy * (e.vy or 0)) / math.max(1, rspd * old_spd)) < 0.60
				if sharp_turn then
					e.vx, e.vy = rvx, rvy
				else
					local alpha = 0.65
					e.vx = (e.vx or 0) + (rvx - (e.vx or 0)) * alpha
					e.vy = (e.vy or 0) + (rvy - (e.vy or 0)) * alpha
				end
				e.spd = math.sqrt(e.vx * e.vx + e.vy * e.vy)
				if e.spd > 45 then
					e.last_move_vx = e.vx
					e.last_move_vy = e.vy
				end
			end
			local dyaw = math.abs(H.angle_diff_rad(yaw, e.yaw or yaw)) / dt
			local ss = math.min(4.0, dyaw * 0.45)
			e.strafe_score = (e.strafe_score or 0) * 0.58 + ss * 0.42
			if dyaw > 2.2 then
				e.zigzag_until = now + 0.55
				e.straight_since = now
			end
		elseif dt > 0.45 or e.dormant then
			e.vx, e.vy, e.spd, e.strafe_score = 0, 0, 0, 0
			e.straight_since = now
		end
		e.ent = h
		e.uname = NPC.GetUnitName(h) or ""
		e.is_summon = is_summon == true
		e.is_venge_ghost = is_venge_ghost == true
		e.dormant = false
		e.visible = is_vis
		if is_vis then
			e.x, e.y, e.z = x, y, z
			e.last_seen_x, e.last_seen_y = x, y
			e.last_seen_at = now
			if not e.is_summon and state.farm and state.farm.danger_mem then
				state.farm.danger_mem[idx] = { x = x, y = y, until_t = now + 6.0 }
			end
		elseif not e.x then
			e.x, e.y, e.z = x, y, z
		end
		e.yaw = yaw
		e.last_fwd_x = math.cos(yaw)
		e.last_fwd_y = math.sin(yaw)
		e.last_t = now
		e.hp = Entity.GetHealth(h) or 0
		e.max_hp = math.max(1, Entity.GetMaxHealth(h) or 1)
		e.hp_pct = e.hp / e.max_hp
		e.ms = NPC.GetMoveSpeed(h) or 300
		e.is_melee = not NPC.IsRanged(h)
		e.running = is_running
		e.turning = (type(NPC.IsTurning) == "function") and (NPC.IsTurning(h) == true) or false
		e.attacking = NPC.IsAttacking(h)
		e.killable = NPC.IsKillable(h)
		local spa = math.max(0.20, NPC.GetSecondsPerAttack(h, false) or 1.0)
		local tdmg = NPC.GetTrueDamage(h) or 60
		e.phys_dps = tdmg / spa
		e.debuff_immune = NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE)
		e.magic_immune = NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE)
		e.ethereal = NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_ATTACK_IMMUNE)
		e.invuln = NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
			or NPC.HasState(h, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)

		local bkb_rem = 0
		if e.debuff_immune or e.magic_immune then
			for m_i = 1, #K.BKB_MODS do
				local m = NPC.GetModifier(h, K.BKB_MODS[m_i])
				if m then
					local rem = (Modifier.GetDieTime(m) or 0) - now
					if rem > bkb_rem then bkb_rem = rem end
				end
			end
			if bkb_rem <= 0.05 then
				local st_imm = NPC.GetStatesDuration(h, K.IMMUNE_STATE_SET, true)
				if type(st_imm) == "table" then
					for _, v in pairs(st_imm) do
						if type(v) == "number" and v > bkb_rem then bkb_rem = v end
					end
				end
			end
		end
		e.bkb_rem = math.max(0, bkb_rem)

		local cc_rem = 0
		local st_cc = NPC.GetStatesDuration(h, K.CC_STATE_SET, true)
		if type(st_cc) == "table" then
			for _, v in pairs(st_cc) do
				if type(v) == "number" and v > cc_rem then cc_rem = v end
			end
		end
		for m_i = 1, #K.HARD_CC_MODS do
			local m = NPC.GetModifier(h, K.HARD_CC_MODS[m_i])
			if m then
				local rem = (Modifier.GetDieTime(m) or 0) - now
				if rem > cc_rem then cc_rem = rem end
			end
		end
		e.cc_rem = math.max(0, cc_rem)

		local sil_rem = 0
		local st_sil = NPC.GetStatesDuration(h, K.SIL_STATE_SET, true)
		if type(st_sil) == "table" then
			for _, v in pairs(st_sil) do
				if type(v) == "number" and v > sil_rem then sil_rem = v end
			end
		end
		for m_i = 1, #K.SILENCE_MODS do
			local m = NPC.GetModifier(h, K.SILENCE_MODS[m_i])
			if m then
				local rem = (Modifier.GetDieTime(m) or 0) - now
				if rem > sil_rem then sil_rem = rem end
			end
		end
		e.sil_rem = math.max(0, sil_rem)

		local root_rem = 0
		local st_root = NPC.GetStatesDuration(h, K.ROOT_STATE_SET, true)
		if type(st_root) == "table" then
			for _, v in pairs(st_root) do
				if type(v) == "number" and v > root_rem then root_rem = v end
			end
		end
		e.root_rem = math.max(0, root_rem)

		local trap_rem = 0
		local non_static = false
		for mod_nm in pairs(K.NON_STATIC_BANISH) do
			if NPC.HasModifier(h, mod_nm) then
				non_static = true
				break
			end
		end
		if not non_static then
			for m_i = 1, #K.INVULN_MODS do
				local m = NPC.GetModifier(h, K.INVULN_MODS[m_i])
				if m then
					local rem = (Modifier.GetDieTime(m) or 0) - now
					if rem > 0.05 and rem > trap_rem then
						trap_rem = rem
					end
				end
			end
		end
		e.trap_rem = trap_rem

		e.mirror = (not is_summon) and (NPC.IsMirrorProtected ~= nil and NPC.IsMirrorProtected(h) == true)
		e.linken = (not is_summon) and (NPC.IsLinkensProtected(h) or NPC.HasModifier(h, "modifier_item_sphere_target"))
		e.lotus = NPC.HasModifier(h, "modifier_item_lotus_orb_active")
		e.counterspell = NPC.HasModifier(h, "modifier_antimage_counterspell")
		e.blade_mail = NPC.HasModifier(h, "modifier_item_blade_mail_reflect")
		e.has_mkb = (not is_summon) and NPC.HasItem(h, "item_monkey_king_bar", true)
		e.has_gapclose = (not is_summon) and (
			K.MELEE_GAPCLOSE_HEROES[e.uname] == true
			or H.find_item(h, "item_blink") ~= nil
			or NPC.HasItem(h, "item_harpoon", true)
			or NPC.HasItem(h, "item_abyssal_blade", true)
			or NPC.HasItem(h, "item_silver_edge", true)
		)
		e.allied_big_cc = NPC.HasAnyModifier(h, K.ALLIED_BIG_CC_SET)
		e.is_omnislash = NPC.HasModifier(h, "modifier_juggernaut_omnislash")
			or NPC.HasModifier(h, "modifier_juggernaut_omnislash_invulnerability")
			or NPC.HasModifier(h, "modifier_juggernaut_swift_slash")
		e.is_duel = NPC.HasModifier(h, "modifier_legion_commander_duel")
		e.has_flux = NPC.HasModifier(h, "modifier_arc_warden_flux")
		e.has_eblade = NPC.HasModifier(h, "modifier_item_ethereal_blade_ethereal")
		e.has_break = NPC.HasModifier(h, "modifier_silver_edge_debuff")

		local ch = false
		if NPC.IsChannellingAbility(h) then
			local cab = NPC.GetChannellingAbility(h)
			local cname = cab and Ability.GetName(cab) or ""
			if not K.SPAM_CHANNELS[cname] then ch = true end
		end
		e.channeling = ch

		n_out = n_out + 1
		elist[n_out] = e
	end

	local fog_win = ui.fog_memory and ui.fog_memory:Get() or 1.5
	local xh = _G and _G["XHelpers"] and _G["XHelpers"].XHero
	local has_dorm_pos = (type(xh) == "table" and type(xh.GetDormantPosition) == "function")
	local has_dorm_time = (type(xh) == "table" and type(xh.GetDormantTime) == "function")

	for i = 1, #heroes do
		local h = heroes[i]
		if h and Entity.IsAlive(h) and Entity.GetTeamNum(h) ~= my_team then
			local is_illu = NPC.IsIllusion(h)
			if not Entity.IsDormant(h) then
				if not is_illu then
					record_unit(h, false, false)
				elseif H.is_venge_scepter_ghost(h, real_venge_dead) then
					record_unit(h, false, true)
				end
			elseif (not is_illu) and has_dorm_pos and has_dorm_time then
				local dpos = xh:GetDormantPosition(h)
				local dt_d = xh:GetDormantTime(h)
				if dpos and type(dpos.x) == "number" and type(dpos.y) == "number"
					and (math.abs(dpos.x) > 1 or math.abs(dpos.y) > 1)
					and type(dt_d) == "number" and dt_d >= 0 and dt_d <= 6.0
				then
					local seen_t = now - dt_d
					local hidx = Entity.GetIndex(h)
					if (seen_t + 6.0) > now and state.farm and state.farm.danger_mem then
						local dm_cur = state.farm.danger_mem[hidx]
						if (not dm_cur) or (seen_t + 6.0) > (dm_cur.until_t or 0) then
							state.farm.danger_mem[hidx] = { x = dpos.x, y = dpos.y, until_t = seen_t + 6.0 }
						end
					end
					if fog_win > 0.05 and (now - seen_t) <= fog_win then
						local e = state.enemies[hidx]
						if (not e) or e.ent ~= h or seen_t > (e.last_seen_at or -99) then
							local keep_vel = (e ~= nil and e.ent == h and e.x ~= nil and e.y ~= nil and H.dist2d_xy(e.x, e.y, dpos.x, dpos.y) <= 30)
							e = (e and e.ent == h) and e or { idx = hidx, ent = h, vx = 0, vy = 0, spd = 0, strafe_score = 0, yaw = 0, last_t = seen_t, straight_since = seen_t }
							e.ent = h
							e.idx = hidx
							e.uname = NPC.GetUnitName(h) or e.uname or ""
							e.is_summon = false
							e.dormant = true
							e.visible = false
							e.x, e.y, e.z = dpos.x, dpos.y, dpos.z or e.z or 128
							e.last_seen_x, e.last_seen_y = dpos.x, dpos.y
							e.last_seen_at = seen_t
							if not keep_vel then
								e.fog_vx, e.fog_vy = 0, 0
							end
							state.enemies[hidx] = e
							seen[hidx] = true
						end
					end
				end
			end
		end
	end

	if ui.target_summons and ui.target_summons:Get() then
		local mpos = H.get_pos(me)
		if mpos then
			local near_u = NPCs.InRadius(mpos, 2600, my_team, Enum.TeamType.TEAM_ENEMY)
			for i = 1, #near_u do
				local u = near_u[i]
				if u and Entity.IsAlive(u) and not Entity.IsDormant(u) and not Entity.IsHero(u)
					and not NPC.IsStructure(u) and not NPC.IsCourier(u)
					and H.is_heavy_summon(u)
				then
					record_unit(u, true, false)
				end
			end
		end
	end
	for idx, e in pairs(state.enemies) do
		if not seen[idx] then
			local ent = e.ent
			local alive = ent and Entity.IsNPC(ent) and Entity.IsAlive(ent) and not NPC.IsWaitingToSpawn(ent)
			local fog_el = now - (e.last_seen_at or 0)
			if alive and (not e.is_summon) and fog_win > 0.05 and fog_el <= fog_win then
				if not e.dormant then
					local fvx = (math.abs(e.vx or 0) > 20 or math.abs(e.vy or 0) > 20) and e.vx or (e.last_move_vx or 0)
					local fvy = (math.abs(e.vx or 0) > 20 or math.abs(e.vy or 0) > 20) and e.vy or (e.last_move_vy or 0)
					local flen = math.sqrt(fvx * fvx + fvy * fvy)
					if flen < 35 and e.running and e.last_fwd_x and e.last_fwd_y then
						local ms = e.ms or 300
						fvx, fvy = e.last_fwd_x * ms, e.last_fwd_y * ms
					elseif flen >= 40 and e.last_fwd_x and e.last_fwd_y then
						local dot = (fvx * e.last_fwd_x + fvy * e.last_fwd_y) / flen
						if dot < 0.65 then
							local fspd = math.min(flen, e.ms or flen)
							fvx, fvy = e.last_fwd_x * fspd, e.last_fwd_y * fspd
						end
					end
					e.fog_vx = fvx
					e.fog_vy = fvy
					e.dormant = true
				end
				e.visible = false
			else
				state.enemies[idx] = nil
			end
		end
	end

	for j = #elist, n_out + 1, -1 do
		elist[j] = nil
	end
end

function H.prune_thinkers(now)
	for k, f in pairs(state.fields) do
		if (not f) or (f.die_time and now > f.die_time + 0.1) or (f.ent and ((not Entity.IsEntity(f.ent)) or (not Entity.IsAlive(f.ent)))) then
			state.fields[k] = nil
		end
	end
	for k, sp in pairs(state.sparks) do
		if (not sp) or (sp.die_time and now > sp.die_time + 0.1) or (sp.ent and ((not Entity.IsEntity(sp.ent)) or (not Entity.IsAlive(sp.ent)))) then
			state.sparks[k] = nil
		end
	end
end

function H.order_slot(u)
	local idx = Entity.GetIndex(u)
	local s = state.orders[idx]
	if not s then
		s = {
			last_at = 0,
			next_at = 0,
			last_imm_at = 0,
			last_cast_at = 0,
			last_move_at = 0,
			last_move_x = 0,
			last_move_y = 0,
			last_atk_at = 0,
			last_atk_idx = 0,
			atk_cast_at = 0,
			pending = nil,
			backoff = {},
			cast_lock = {},
			instant_tick = -1,
			instant_cnt = 0,
		}
		state.orders[idx] = s
	end
	return s
end

function H.unit_order_gap(now, is_move)
	local base = (ui.order_gap and ui.order_gap:Get() or 50) * 0.001
	local mode = ui.combo_mode and ui.combo_mode:Get() or 0
	if mode == 1 then
		local jit = ((math.floor(now * 100) * 37) % 31) * 0.001
		base = math.max(0.095, base) + jit
	elseif mode == 2 then
		base = math.max(0.016, base) + (state.combat.widen or 0)
	end
	if is_move then
		return math.max(mode == 2 and 0.055 or 0.09, base)
	end
	return base
end

function H.is_unit_in_cast_phase(u)
	if not u then return false end
	local s = H.order_slot(u)
	if s.pending and s.pending.ab then
		if Entity.IsAbility(s.pending.ab) then
			if Ability.IsInAbilityPhase(s.pending.ab) then
				return true
			end
		else
			s.pending = nil
		end
	end
	local q = NPC.GetAbility(u, "arc_warden_flux")
	if q and Entity.IsAbility(q) and Ability.IsInAbilityPhase(q) then return true end
	local w = NPC.GetAbility(u, "arc_warden_magnetic_field")
	if w and Entity.IsAbility(w) and Ability.IsInAbilityPhase(w) then return true end
	local e = NPC.GetAbility(u, "arc_warden_spark_wraith")
	if e and Entity.IsAbility(e) and Ability.IsInAbilityPhase(e) then return true end
	local r = NPC.GetAbility(u, "arc_warden_tempest_double")
	if r and Entity.IsAbility(r) and Ability.IsInAbilityPhase(r) then return true end
	return false
end

function H.check_order_ack(u, now)
	local s = H.order_slot(u)
	local p = s.pending
	if not p then return false end
	local ab = p.ab
	local timed_out = now > (p.deadline or (p.sent_at + 0.45))
	if ab then
		if not Entity.IsAbility(ab) then
			s.pending = nil
			return false
		end
		if (not timed_out) and Ability.IsInAbilityPhase(ab) then
			p.saw_phase = true
			return true
		end
		local cd = Ability.GetCooldown(ab) or 0
		local ch = H.get_charges_typed(ab, p.is_item)
		local mp_now = NPC.GetMana(u) or 0
		local mp_spent = (p.mp_cost and p.mp_cost > 0 and p.mp_before and mp_now <= p.mp_before - p.mp_cost * 0.6)
		if cd > (p.cd_before or 0) + 0.05 or (cd > 0 and (p.cd_before or 0) <= 0)
			or (p.ch_before and ch and ch < p.ch_before)
			or mp_spent
		then
			state.combat.widen = math.max(0, (state.combat.widen or 0) - 0.008)
			if p.key and s.backoff then s.backoff[p.key] = 0 end
			if p.is_turn_burst then
				s.next_at = math.min(s.next_at or now, now)
			end
			s.pending = nil
			return false
		end
	end
	if (not timed_out) and now < (p.free_at or 0) then
		return true
	end
	if timed_out then
		local cb = state.combat
		if p.tag == "cc" and cb.cc_reserve_target == p.target and (cb.cc_reserve_seq or 0) == (p.seq or 0) then
			cb.cc_reserve_until = 0
		elseif p.tag == "sil" and cb.sil_reserve_target == p.target and (cb.sil_reserve_seq or 0) == (p.seq or 0) then
			cb.sil_reserve_until = 0
		elseif p.tag == "linken" and cb.linken_reserve_target == p.target and (cb.linken_reserve_seq or 0) == (p.seq or 0) then
			cb.linken_reserve_until = 0
		end
		if p.prev_reserves then
			local mp_now = NPC.GetMana(u) or 0
			for ri = 1, #p.prev_reserves do
				local pr = p.prev_reserves[ri]
				local fired = false
				if pr.ab and Entity.IsAbility(pr.ab) then
					if Ability.IsInAbilityPhase(pr.ab) then
						fired = true
					else
						local pcd = Ability.GetCooldown(pr.ab) or 0
						local pch = H.get_charges_typed(pr.ab, pr.is_item)
						local pmp = (pr.mp_cost and pr.mp_cost > 0 and pr.mp_before and mp_now <= pr.mp_before - pr.mp_cost * 0.6)
						if pcd > (pr.cd_before or 0) + 0.05 or (pcd > 0 and (pr.cd_before or 0) <= 0)
							or (pr.ch_before and pch and pch < pr.ch_before)
							or pmp
						then
							fired = true
						end
					end
				end
				if not fired then
					if pr.tag == "cc" and cb.cc_reserve_target == pr.target and (cb.cc_reserve_seq or 0) == (pr.seq or 0) then
						cb.cc_reserve_until = 0
					elseif pr.tag == "sil" and cb.sil_reserve_target == pr.target and (cb.sil_reserve_seq or 0) == (pr.seq or 0) then
						cb.sil_reserve_until = 0
					elseif pr.tag == "linken" and cb.linken_reserve_target == pr.target and (cb.linken_reserve_seq or 0) == (pr.seq or 0) then
						cb.linken_reserve_until = 0
					end
				end
			end
		end
		if p.key and s.backoff then
			s.backoff[p.key] = now + (p.saw_phase and 0.12 or 0.25)
		end
		if ui.combo_mode and ui.combo_mode:Get() == 2 then
			cb.widen = math.min(0.045, (cb.widen or 0) + 0.01)
		end
		s.pending = nil
		return false
	end
	return true
end

function H.is_immediate_ability(ab)
	if not ab then return false end
	local beh = Ability.GetBehavior(ab) or 0
	return (beh & 2048) ~= 0
end

function H.is_blink_ability(ab)
	if not ab then return false end
	local nm = Ability.GetName(ab) or ""
	return nm == "item_blink" or nm == "item_swift_blink" or nm == "item_overwhelming_blink" or nm == "item_arcane_blink"
end

function H.is_zero_cp_item(ab)
	if not ab then return false end
	if H.is_blink_ability(ab) then return false end
	local nm = Ability.GetName(ab) or ""
	if nm:sub(1, 5) ~= "item_" then return false end
	return (Ability.GetCastPoint(ab) or 0) <= 0.02
end

function H.ability_in_backoff(u, ab, now)
	if not u or not ab then return false end
	local s = H.order_slot(u)
	local key = Ability.GetName(ab)
	if not key then return false end
	if s.cast_lock and now < (s.cast_lock[key] or 0) then return true end
	if s.backoff and now < (s.backoff[key] or 0) then return true end
	return false
end

function H.queue_len()
	if not Humanizer or type(Humanizer.GetOrderQueue) ~= "function" then return 0 end
	local q = Humanizer.GetOrderQueue()
	return type(q) == "table" and #q or 0
end

function H.is_umbrella_dodger_busy(u, now)
	if not (ui.umbrella_synergy and ui.umbrella_synergy:Get()) then return false end
	local ds = _G and _G["DODGER_SLEEPS"]
	if type(ds) == "table" then
		local me = Heroes.GetLocal()
		if u == me and type(ds.ALL) == "number" and ds.ALL > now then return true end
		if u and type(ds.is_destroying_mine) == "function" and ds.is_destroying_mine(u) then return true end
	end
	return false
end

function H.bg_budget_ok(u, now, is_illu)
	if not state.bg_mode then return true end
	local me = Heroes.GetLocal()
	if (not is_illu) and (u == nil or u == me) and (now - (state.last_user_main_at or -99)) < 0.24 then return false end
	local cap = is_illu and 8 or 6
	if H.queue_len() >= cap then return false end
	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or nil
	if tick then
		if is_illu then
			if state.last_illu_bg_tick == tick then return false end
		elseif state.last_bg_tick == tick then
			return false
		end
	end
	return true
end

function H.mark_bg_order(is_illu)
	if not state.bg_mode then return end
	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or nil
	if tick then
		if is_illu then
			state.last_illu_bg_tick = tick
		else
			state.last_bg_tick = tick
		end
	end
end

function H.can_order(u, now, is_imm, is_zero_cp)
	if not u or not Entity.IsNPC(u) or not Entity.IsAlive(u) then return false end
	local is_cl = (u == state.clone_ref)
	if H.is_unit_channelling(u) then return false end
	if H.is_umbrella_dodger_busy(u, now) then
		if is_cl then H.log_dbg("Clone blocked: dodger_busy") end
		return false
	end
	if NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_STUNNED)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_HEXED)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_COMMAND_RESTRICTED)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_NIGHTMARED)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_FEARED)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_TAUNTED)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_FROZEN)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
	then
		return false
	end
	local cm = ui.combo_mode and ui.combo_mode:Get() or 0
	if state.bg_mode and not H.bg_budget_ok(u, now, false) then
		if is_cl and H.queue_len() >= 6 then
			H.log_dbg("Clone blocked: bg_queue=" .. tostring(H.queue_len()))
		end
		return false
	end
	local fg_cap = (cm == 2) and 10 or 7
	if (not state.bg_mode) and H.queue_len() >= fg_cap then
		if is_cl then H.log_dbg("Clone blocked: fg_queue=" .. tostring(H.queue_len())) end
		return false
	end
	local s = H.order_slot(u)
	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or math.floor(now * 30)
	local max_burst = (cm == 2) and 3 or 2
	if is_imm then
		if s.instant_tick == tick and (s.instant_cnt or 0) >= max_burst then
			return false
		end
		return (now - (s.last_imm_at or 0)) >= 0.02
	end
	local fast_burst_ok = is_zero_cp and (not state.bg_mode) and cm ~= 1 and ui.fast_orders and ui.fast_orders:Get()
		and H.queue_len() < ((cm == 2) and 6 or 4)
	local ack_busy = H.check_order_ack(u, now)
	if ack_busy then
		if fast_burst_ok and s.pending and s.pending.is_turn_burst
			and s.burst_cleared_tick == tick and s.instant_tick == tick
			and (s.instant_cnt or 0) > 0 and (s.instant_cnt or 0) < max_burst
		then
			return true
		end
		return false
	end
	if H.is_unit_in_cast_phase(u) then return false end
	if fast_burst_ok then
		if s.instant_tick ~= tick then
			s.instant_tick = tick
			s.instant_cnt = 0
		end
		if s.instant_cnt < max_burst then
			return true
		end
		return false
	end
	return now >= (s.next_at or 0)
end

function H.is_winding_up(u, now)
	if not u then return false end
	local idx = Entity.GetIndex(u)
	local a = state.atk[idx]
	if not a then return false end
	if a.released then return false end
	return now >= a.start_at and now < a.release_at
end

function H.is_humanizer_ok(target)
	if not (ui.humanizer_safe and ui.humanizer_safe:Get()) then return true end
	if not target or not Humanizer or type(Humanizer.IsSafeTarget) ~= "function" then return true end
	return Humanizer.IsSafeTarget(target) == true
end

function H.should_queue_burst(u, is_imm, is_zcp, now)
	if is_imm or not is_zcp or state.bg_mode then return false end
	local s = H.order_slot(u)
	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or math.floor(now * 30)
	return (s.burst_cleared_tick == tick) and (s.instant_tick == tick) and ((s.instant_cnt or 0) > 0)
end

function H.mark_cast_order(u, ab, now, is_imm, tag, target, cast_pos, is_zero_cp, pre)
	local s = H.order_slot(u)
	s.last_cast_at = now
	state.combat.seq = (state.combat.seq or 0) + 1
	local seq = state.combat.seq
	local key = (pre and pre.key) or (ab and Ability.GetName(ab)) or tostring(tag or "")
	local is_item = pre and pre.is_item or (key:sub(1, 5) == "item_")
	local cd_before = pre and pre.cd_before or (ab and (Ability.GetCooldown(ab) or 0) or 0)
	local ch_before = pre and pre.ch_before or H.get_charges_typed(ab, is_item)
	local mp_before = pre and pre.mp_before or (NPC.GetMana(u) or 0)
	local mp_cost = pre and pre.mp_cost or (ab and (Ability.GetManaCost(ab) or 0) or 0)
	if mp_cost > 0 then
		H.reserve_mana(u, mp_cost, now)
	end
	if key ~= "" and s.cast_lock then
		s.cast_lock[key] = now + 0.30
	end
	if key == "item_manta" then
		if u == state.clone_ref then
			state.last_manta_cast_clone = now
		else
			state.last_manta_cast_main = now
		end
	end
	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or math.floor(now * 30)
	if is_imm then
		s.last_imm_at = now
		if s.instant_tick ~= tick then
			s.instant_tick = tick
			s.instant_cnt = 1
		else
			s.instant_cnt = (s.instant_cnt or 0) + 1
		end
		s.last_seq = seq
		return seq
	end
	s.burst_cleared_tick = tick
	local cm = ui.combo_mode and ui.combo_mode:Get() or 0
	local turn = 0
	local aim_pos = cast_pos or ((target and target ~= u) and H.get_pos(target) or nil)
	if aim_pos then
		turn = math.min(0.24, NPC.GetTimeToFacePosition(u, aim_pos) or 0)
	end
	local ping = H.ping_out()
	local is_rage = (cm == 2)
	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	local legit_pad = (not fast) and 0.35 or 0
	if is_zero_cp and (not state.bg_mode) and cm ~= 1 and fast then
		if s.instant_tick ~= tick then
			s.instant_tick = tick
			s.instant_cnt = 1
		else
			s.instant_cnt = (s.instant_cnt or 0) + 1
		end
		s.last_at = now
		local burst_wait = math.max(is_rage and 0.042 or 0.050, turn + math.min(0.06, ping) + (is_rage and 0.018 or 0.028))
		s.next_at = math.max(s.next_at or 0, now + burst_wait)
		if ab and (turn > 0.03 or s.instant_cnt >= 2 or not s.pending) then
			local prev_p = s.pending
			local prev_reserves = nil
			if prev_p then
				if prev_p.prev_reserves then
					prev_reserves = {}
					for ri = 1, #prev_p.prev_reserves do
						prev_reserves[ri] = prev_p.prev_reserves[ri]
					end
				end
				if prev_p.tag == "cc" or prev_p.tag == "sil" or prev_p.tag == "linken" then
					if not prev_reserves then prev_reserves = {} end
					prev_reserves[#prev_reserves + 1] = {
						ab = prev_p.ab,
						is_item = prev_p.is_item,
						tag = prev_p.tag,
						target = prev_p.target,
						seq = prev_p.seq,
						cd_before = prev_p.cd_before,
						ch_before = prev_p.ch_before,
						mp_before = prev_p.mp_before,
						mp_cost = prev_p.mp_cost,
					}
				end
			end
			s.pending = {
				ab = ab,
				key = key,
				seq = seq,
				is_item = is_item,
				sent_at = now,
				cd_before = cd_before,
				ch_before = ch_before,
				mp_before = mp_before,
				mp_cost = mp_cost,
				free_at = math.max(prev_p and prev_p.free_at or 0, now + burst_wait),
				deadline = math.max(prev_p and prev_p.deadline or 0, now + turn + ping * 2 + 0.18 + legit_pad),
				saw_phase = false,
				tag = tag,
				target = target,
				is_turn_burst = true,
				prev_reserves = prev_reserves,
			}
		end
		s.last_seq = seq
		return seq
	end
	local gap = H.unit_order_gap(now, false)
	local cp = ab and math.max(0, Ability.GetCastPoint(ab) or 0) or 0
	local is_blk = H.is_blink_ability(ab)
	local wait_t
	if is_blk then
		wait_t = is_rage and 0.022 or math.min(0.065, turn * 0.4 + 0.04)
	elseif cp > 0.02 then
		wait_t = cp + turn + math.min(0.10, ping) + (is_rage and 0.012 or 0.025)
	else
		wait_t = (turn > 0.03 and turn or 0) + (is_rage and gap or (gap + 0.015))
	end
	s.last_at = now
	s.next_at = now + math.max(is_blk and (is_rage and 0.022 or 0.045) or gap, cp > 0.02 and wait_t or gap)
	if ab then
		s.pending = {
			ab = ab,
			key = key,
			seq = seq,
			is_item = is_item,
			sent_at = now,
			cd_before = cd_before,
			ch_before = ch_before,
			mp_before = mp_before,
			mp_cost = mp_cost,
			free_at = now + wait_t,
			deadline = now + cp + turn + ping * 2 + (cp > 0.02 and 0.24 or 0.12) + legit_pad,
			saw_phase = false,
			tag = tag,
			target = target,
		}
	end
	s.last_seq = seq
	return seq
end

function H.snap_cast_pre(u, ab, tag)
	local nm = ab and Ability.GetName(ab) or tostring(tag or "")
	local is_item = (nm:sub(1, 5) == "item_")
	return {
		key = nm,
		is_item = is_item,
		cd_before = ab and (Ability.GetCooldown(ab) or 0) or 0,
		ch_before = H.get_charges_typed(ab, is_item),
		mp_before = NPC.GetMana(u) or 0,
		mp_cost = ab and (Ability.GetManaCost(ab) or 0) or 0,
	}
end

function H.cast_no_target(u, ab, now, tag, target)
	if not ab then return false end
	H.check_order_ack(u, now)
	if H.ability_in_backoff(u, ab, now) then return false end
	local is_imm = H.is_immediate_ability(ab)
	local is_zcp = H.is_zero_cp_item(ab)
	if not H.can_order(u, now, is_imm, is_zcp) then return false end
	local pl = Players.GetLocal()
	if not pl then return false end
	local pre = H.snap_cast_pre(u, ab, tag)
	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	local use_q = H.should_queue_burst(u, is_imm, is_zcp, now)
	Player.PrepareUnitOrders(
		pl,
		Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET,
		nil,
		Vector(0, 0, 0),
		ab,
		Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
		u,
		use_q,
		false,
		false,
		fast,
		"arc_pro",
		false
	)
	H.mark_cast_order(u, ab, now, is_imm, tag, target, nil, is_zcp, pre)
	H.mark_bg_order(false)
	return true
end

function H.cast_target(u, ab, target, now, tag)
	if not ab or not target then return false end
	H.check_order_ack(u, now)
	if H.ability_in_backoff(u, ab, now) then return false end
	local is_imm = H.is_immediate_ability(ab)
	local is_zcp = H.is_zero_cp_item(ab)
	if not H.can_order(u, now, is_imm, is_zcp) then return false end
	if Entity.GetTeamNum(target) ~= Entity.GetTeamNum(u) and not H.is_humanizer_ok(target) then
		return false
	end
	local pl = Players.GetLocal()
	if not pl then return false end
	local pre = H.snap_cast_pre(u, ab, tag)
	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	local use_q = H.should_queue_burst(u, is_imm, is_zcp, now)
	Player.PrepareUnitOrders(
		pl,
		Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET,
		target,
		Vector(0, 0, 0),
		ab,
		Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
		u,
		use_q,
		false,
		false,
		fast,
		"arc_pro",
		false
	)
	H.mark_cast_order(u, ab, now, is_imm, tag, target, nil, is_zcp, pre)
	H.mark_bg_order(false)
	return true
end

function H.cast_pos(u, ab, pos, now, tag, target, use_minimap)
	if not ab or not pos then return false end
	H.check_order_ack(u, now)
	if H.ability_in_backoff(u, ab, now) then return false end
	local is_imm = H.is_immediate_ability(ab)
	local is_zcp = H.is_zero_cp_item(ab)
	if not H.can_order(u, now, is_imm, is_zcp) then return false end
	local pl = Players.GetLocal()
	if not pl then return false end
	local pre = H.snap_cast_pre(u, ab, tag)
	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	local use_q = H.should_queue_burst(u, is_imm, is_zcp, now)
	Player.PrepareUnitOrders(
		pl,
		Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION,
		nil,
		pos,
		ab,
		Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
		u,
		use_q,
		false,
		false,
		fast,
		"arc_pro",
		use_minimap == true
	)
	H.mark_cast_order(u, ab, now, is_imm, tag, target, pos, is_zcp, pre)
	H.mark_bg_order(false)
	return true
end

function H.move_unit(u, pos, now, force, min_int, use_minimap)
	if not u or not pos then return false end
	local upos = H.get_pos(u)
	if upos and (not force) and H.dist2d_xy(upos.x, upos.y, pos.x, pos.y) < 28 then
		return false
	end
	if not H.can_order(u, now, false) then return false end
	if (not force) and H.is_winding_up(u, now) then return false end
	local s = H.order_slot(u)
	local dt_m = now - (s.last_move_at or 0)
	local wait_m = min_int or 0.16
	if (not force) and dt_m < wait_m
		and H.dist2d_xy(pos.x, pos.y, s.last_move_x or 0, s.last_move_y or 0) < 75
	then
		return false
	end
	local pl = Players.GetLocal()
	if not pl then return false end
	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	Player.PrepareUnitOrders(
		pl,
		Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION,
		nil,
		pos,
		nil,
		Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
		u,
		false,
		false,
		false,
		fast,
		"arc_pro",
		use_minimap == true
	)
	s.last_move_at = now
	s.last_move_x = pos.x
	s.last_move_y = pos.y
	s.last_atk_idx = 0
	s.last_at = now
	s.next_at = now + H.unit_order_gap(now, true)
	H.mark_bg_order()
	return true
end

function H.attack_unit(u, target, now, force)
	if not u or not target then return false end
	if not H.can_order(u, now, false) then return false end
	if NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DISARMED) then return false end
	local s = H.order_slot(u)
	local tidx = Entity.GetIndex(target)
	local upos = H.get_pos(u)
	local tpos = H.get_pos(target)
	local dist = (upos and tpos) and H.dist2d(upos, tpos) or 0
	local atk_r = H.attack_range(u)
	local same_t = (s.last_atk_idx == tidx)
	local resumed = (s.last_cast_at or 0) > (s.atk_cast_at or 0)
	if (not force) and same_t and not resumed then
		if NPC.IsAttacking(u) and dist <= atk_r + 120 then
			return false
		end
		local spa = math.max(0.15, NPC.GetSecondsPerAttack(u, false) or 0.7)
		local dt = now - (s.last_atk_at or 0)
		if dt < 0.30 then
			return false
		end
		if dist <= atk_r + 100 and dt < spa + 0.15 then
			return false
		end
		if NPC.IsRunning(u) and dt < 0.55 then
			return false
		end
	end
	local pl = Players.GetLocal()
	if not pl then return false end
	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	Player.PrepareUnitOrders(
		pl,
		Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET,
		target,
		Vector(0, 0, 0),
		nil,
		Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
		u,
		false,
		false,
		false,
		fast,
		"arc_pro",
		false
	)
	s.last_atk_at = now
	s.last_atk_idx = tidx
	s.atk_cast_at = s.last_cast_at or 0
	s.last_at = now
	s.next_at = now + H.unit_order_gap(now, true)
	H.mark_bg_order()
	return true
end

function H.hold_unit(u, now)
	if not u or not H.can_order(u, now, false) then return false end
	local pl = Players.GetLocal()
	if not pl then return false end
	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	Player.HoldPosition(pl, u, false, false, fast, "arc_pro")
	local s = H.order_slot(u)
	s.last_at = now
	s.next_at = now + H.unit_order_gap(now, true)
	return true
end

function H.enemy_has_instant_escape(e)
	if not e or not e.ent or e.is_summon then return false end
	local ab_nm = K.ESCAPE_HERO_ABILITIES[e.uname or ""]
	if not ab_nm then return false end
	local ab = NPC.GetAbility(e.ent, ab_nm)
	if not ab or (Ability.GetLevel(ab) or 0) <= 0 then return false end
	if (Ability.GetCooldown(ab) or 0) > 0.35 then return false end
	local mc = Ability.GetManaCost(ab) or 0
	if (NPC.GetMana(e.ent) or 0) < mc then return false end
	return true
end

function H.should_skip_spark_late(u, ab, e, now)
	if not (ui.spark_skip_late and ui.spark_skip_late:Get()) then return false end
	if not u or not e or not e.ent then return false end
	if e.dormant or e.ethereal or e.invuln or (e.trap_rem or 0) > 0 then return false end
	if (e.bkb_rem or 0) > 0.05 then return false end
	local upos = H.get_pos(u)
	if not upos then return false end
	local atk_r = H.attack_range(u)
	local dist = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
	local skip_lim = ui.spark_skip_dist and ui.spark_skip_dist:Get() or 0
	local lim = (skip_lim > 0) and skip_lim or (atk_r + 35)
	if dist > lim then return false end
	if (e.hp or 9999) <= H.spark_damage(u, ab, e.ent) * 1.15 then return false end
	local has_blink = H.find_item(u, "item_blink") ~= nil
	local has_bt = H.find_item(u, "item_bloodthorn") ~= nil
	local lvl_thr = ui.spark_skip_lvl and ui.spark_skip_lvl:Get() or 0
	local min_thr = ui.spark_skip_min and ui.spark_skip_min:Get() or 0
	local lvl_hit = lvl_thr > 0 and (NPC.GetCurrentLevel(u) or 1) >= lvl_thr
	local min_hit = min_thr > 0 and (H.dota_time() / 60) >= min_thr
	local would_skip = (has_blink and has_bt) or lvl_hit or min_hit
		or (((e.cc_rem or 0) >= 1.2 or (e.sil_rem or 0) >= 1.2) and has_bt and dist <= atk_r)
	if not would_skip then return false end
	if (ui.spark_chase_slow == nil or ui.spark_chase_slow:Get())
		and dist >= math.max(300, atk_r * 0.52)
		and (e.cc_rem or 0) < 0.35 and e.running and (e.spd or 0) >= 180
	then
		local away_spd = ((e.vx or 0) * (e.x - upos.x) + (e.vy or 0) * (e.y - upos.y)) / math.max(1, dist)
		if away_spd >= 140 then
			local recent_sp = (state.combat.last_spark_target == e.ent) and ((now - (state.combat.last_spark_at or 0)) < 1.15)
			local sp_mod = NPC.GetModifier(e.ent, "modifier_arc_warden_spark_wraith_purge")
			local sp_rem = sp_mod and ((Modifier.GetDieTime(sp_mod) or 0) - now) or 0
			local fx_mod = NPC.GetModifier(e.ent, "modifier_arc_warden_flux")
			local fx_rem = fx_mod and ((Modifier.GetDieTime(fx_mod) or 0) - now) or 0
			if (not recent_sp) and sp_rem <= 0.55 and (fx_rem <= 1.65 or dist >= atk_r * 0.70) then
				return false
			end
		end
	end
	return true
end

function H.solve_spark_pos(u, ab, e, now, is_clone)
	if not u or not ab or not e or not e.ent then return nil end
	local upos = H.get_pos(u)
	if not upos then return nil end
	local cast_r = H.ability_range(u, ab, 2000)
	local radius = H.ability_sv(ab, "radius", 375) + H.unit_aoe_bonus(u)
	local act_delay = H.ability_sv(ab, "base_activation_delay", 1.5)
	local think_pad = H.ability_sv(ab, "think_interval", 0.2) * 0.5
	local cp = Ability.GetCastPoint(ab) or 0.3
	local total_delay = cp + act_delay + think_pad + H.ping_out()
	local smart = ui.spark_smart and ui.spark_smart:Get()

	local px, py = e.x, e.y
	if e.dormant then
		local fog_el = math.max(0, now - (e.last_seen_at or now))
		local fvx, fvy = e.fog_vx or 0, e.fog_vy or 0
		local flen = math.sqrt(fvx * fvx + fvy * fvy)
		local ext_t = math.min(1.65, fog_el + math.max(0, total_delay * 0.65 - (e.cc_rem or 0)))
		if flen >= 40 and ext_t > 0.05 then
			local use_spd = math.min(flen, (e.ms or 300) * 1.02)
			local dx = (fvx / flen) * use_spd * ext_t
			local dy = (fvy / flen) * use_spd * ext_t
			local lx, ly = e.last_seen_x or e.x, e.last_seen_y or e.y
			for step = 1, 8 do
				local frac = step / 8
				local tx, ty = (e.last_seen_x or e.x) + dx * frac, (e.last_seen_y or e.y) + dy * frac
				if H.is_walkable(tx, ty) then
					lx, ly = tx, ty
				else
					break
				end
			end
			px, py = lx, ly
		end
		if H.dist2d_xy(upos.x, upos.y, px, py) > cast_r then
			return nil
		end
		return H.ground_pos(px, py)
	end

	local is_trap = false
	local tp_mod = NPC.GetModifier(e.ent, "modifier_teleporting")
	if tp_mod then
		local tp_rem = (Modifier.GetDieTime(tp_mod) or 0) - now
		if tp_rem <= total_delay + 0.15 then
			H.trace_decision(u, "spark", e.ent, "SKIP", "tp_leaves_early", now)
			return nil
		end
		is_trap = true
	elseif smart and ui.spark_traps and ui.spark_traps:Get() and (e.trap_rem or 0) > 0 then
		if e.trap_rem > total_delay + 0.12 then
			return nil
		end
		if e.trap_rem >= cp + 0.04 then
			if H.enemy_has_instant_escape(e) and e.trap_rem > total_delay - 0.12 then
				return nil
			end
			is_trap = true
		else
			return nil
		end
	elseif e.invuln then
		return nil
	end

	local move_dir_x, move_dir_y = 0, 0
	local is_moving_pred = false
	local move_t = 0
	if (not is_trap) and smart then
		move_t = math.max(0, total_delay - (e.cc_rem or 0))
		if e.attacking or e.channeling or (not e.running) then
			move_t = 0
		end
		if move_t > 0 then
			local lead = (ui.spark_lead and ui.spark_lead:Get() or 95) * 0.01
			local vx, vy = e.vx or 0, e.vy or 0
			local spd = e.spd or 0
			local fx, fy = math.cos(e.yaw or 0), math.sin(e.yaw or 0)
			if spd < 35 and e.running then
				vx, vy = fx * (e.ms or 300), fy * (e.ms or 300)
				spd = e.ms or 300
			end
			local nx, ny = fx, fy
			if spd >= 35 then
				nx, ny = vx / spd, vy / spd
			end
			local erratic = false
			if ui.spark_anti_strafe and ui.spark_anti_strafe:Get() then
				local dot_f = nx * fx + ny * fy
				local is_zig = now < (e.zigzag_until or 0)
				if e.turning or dot_f < 0.72 then
					erratic = true
					if dot_f < 0.25 and e.running then
						nx, ny = fx, fy
					else
						local bx, by = nx * 0.35 + fx * 0.65, ny * 0.35 + fy * 0.65
						local bl = math.max(0.001, math.sqrt(bx * bx + by * by))
						nx, ny = bx / bl, by / bl
					end
					lead = lead * (is_zig and 0.48 or 0.62)
				elseif is_zig then
					erratic = true
					lead = lead * 0.60
				else
					local turn_damp = 1.0 / (1.0 + (e.strafe_score or 0) * 0.35)
					lead = lead * turn_damp
				end
			end
			local use_spd = math.min(math.max(spd, (e.running and (e.ms or 300) * 0.85 or spd)), (e.ms or 320) * 1.05)
			if (not erratic) and (now - (e.straight_since or now)) >= 0.22 and e.running and (e.ms or 0) >= 280 then
				use_spd = math.max(use_spd, e.ms * 0.98)
			end
			if e.has_flux and move_t > 0.2 then
				local fx_mod = NPC.GetModifier(e.ent, "modifier_arc_warden_flux")
				local fx_rem = fx_mod and math.max(0, (Modifier.GetDieTime(fx_mod) or 0) - now) or 0
				if fx_rem > 0 and fx_rem < move_t then
					use_spd = use_spd * ((fx_rem + (move_t - fx_rem) * 1.18) / move_t)
				end
			end
			local trig_r = radius + 16
			local raw_d = use_spd * move_t
			local disp = raw_d * lead
			if (not erratic) and (now - (e.straight_since or now)) >= 0.22 and e.running and lead >= 0.65 then
				disp = math.max(disp, math.max(0, raw_d - trig_r * 0.60))
			end
			if erratic then
				disp = math.min(disp, trig_r * 0.90)
			end
			local max_disp = erratic and (trig_r * 0.90) or math.min(1150, radius * 3.05)
			if disp > max_disp then
				disp = max_disp
			end
			move_dir_x, move_dir_y = nx, ny
			is_moving_pred = disp > 20
			local dx, dy = nx * disp, ny * disp
			local last_x, last_y = e.x, e.y
			for step = 1, 8 do
				local frac = step / 8
				local tx = e.x + dx * frac
				local ty = e.y + dy * frac
				if H.is_walkable(tx, ty) then
					last_x, last_y = tx, ty
				else
					break
				end
			end
			px, py = last_x, last_y
		end
	elseif not is_trap then
		local t_fb = math.max(0, total_delay * 0.65 - (e.cc_rem or 0))
		if e.running and not e.attacking then
			px = e.x + (e.vx or 0) * t_fb
			py = e.y + (e.vy or 0) * t_fb
		end
	end

	local pred_x, pred_y = px, py
	local cb = state.combat
	if smart and (not is_trap) and is_moving_pred and move_t > 0.25 and e.running and (e.spd or 0) >= 120
		and (e.cc_rem or 0) < 0.5 and ui.spark_stagger and ui.spark_stagger:Get()
		and cb.last_spark_target == e.ent and cb.last_spark_pos and (now - (cb.last_spark_at or 0)) < 1.15
	then
		local dprev = H.dist2d_xy(px, py, cb.last_spark_pos.x, cb.last_spark_pos.y)
		if dprev < radius * 0.65 then
			local cur_lead_d = H.dist2d_xy(e.x, e.y, pred_x, pred_y)
			local back_step = math.min(cur_lead_d, radius * 0.88)
			local bx = pred_x - move_dir_x * back_step
			local by = pred_y - move_dir_y * back_step
			if H.is_walkable(bx, by) then
				px, py = bx, by
				pred_x, pred_y = bx, by
			end
		end
	end

	if H.dist2d_xy(upos.x, upos.y, px, py) > cast_r then
		local dpx = math.max(1, H.dist2d_xy(upos.x, upos.y, px, py))
		local clx = upos.x + ((px - upos.x) / dpx) * (cast_r - 8)
		local cly = upos.y + ((py - upos.y) / dpx) * (cast_r - 8)
		local miss_d = H.dist2d_xy(clx, cly, pred_x, pred_y)
		local de_u = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
		local edge_allow = radius + 45
		if de_u <= cast_r + 60 and (e.has_flux or (e.hp_pct or 1) <= 0.35 or (e.cc_rem or 0) > 0) then
			edge_allow = radius + 115
		end
		if miss_d > edge_allow then
			return nil
		end
		px, py = clx, cly
	end

	if smart and ui.spark_avoid_creeps and ui.spark_avoid_creeps:Get() then
		local scan_pos = H.ground_pos(px, py)
		local my_team = Entity.GetTeamNum(u)
		local units = NPCs.InRadius(scan_pos, radius * 2.25, my_team, Enum.TeamType.TEAM_ENEMY)
		local creeps = {}
		local nc = 0
		for i = 1, #units do
			local c = units[i]
			if c and c ~= e.ent and Entity.IsAlive(c) and not Entity.IsDormant(c)
				and not NPC.IsStructure(c) and not NPC.IsCourier(c)
				and not NPC.HasState(c, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
			then
				local cx, cy = Entity.GetAbsOriginXYZ(c)
				nc = nc + 1
				creeps[nc] = { x = cx, y = cy }
			end
		end
		if nc > 0 then
			local base_dh = H.dist2d_xy(px, py, pred_x, pred_y)
			local max_dh = math.max(radius * 0.90, base_dh + 12)
			local cands = { { px, py } }
			local r1 = radius * 0.42
			local r2 = radius * 0.76
			for k = 0, 7 do
				local a = k * (math.pi * 0.25)
				cands[#cands + 1] = { px + math.cos(a) * r1, py + math.sin(a) * r1 }
			end
			for k = 0, 11 do
				local a = k * (math.pi / 6)
				cands[#cands + 1] = { px + math.cos(a) * r2, py + math.sin(a) * r2 }
			end
			local best_x, best_y = nil, nil
			local best_score = -1e12
			local best_blocked = true
			for i = 1, #cands do
				local cx, cy = cands[i][1], cands[i][2]
				if H.dist2d_xy(upos.x, upos.y, cx, cy) <= cast_r then
					local dh = H.dist2d_xy(cx, cy, pred_x, pred_y)
					if dh <= max_dh then
						local blockers = 0
						local in_ring = 0
						local min_margin = 9999
						for j = 1, nc do
							local dc = H.dist2d_xy(cx, cy, creeps[j].x, creeps[j].y)
							if dc <= radius + 24 then
								in_ring = in_ring + 1
								local margin = dc - dh
								if margin < min_margin then min_margin = margin end
								if dc <= dh + 28 then
									blockers = blockers + 1
								end
							end
						end
						local sc = 0
						if blockers == 0 then sc = sc + 10000 end
						if in_ring == 0 then sc = sc + 2500 end
						sc = sc - blockers * 1800 - in_ring * 120
						if min_margin < 9999 then
							sc = sc + math.min(400, min_margin) * 2.5
						end
						sc = sc - dh * 0.65
						if sc > best_score then
							best_score = sc
							best_x, best_y = cx, cy
							best_blocked = (blockers > 0)
						end
					end
				end
			end
			if best_x then
				if best_blocked and ui.spark_strict_creeps and ui.spark_strict_creeps:Get() then
					local sdmg = H.spark_damage(u, ab, e.ent)
					if (e.hp or 9999) > sdmg * 1.1 then
						H.trace_decision(u, "spark", e.ent, "SKIP", "strict_creeps", now)
						return nil
					end
				end
				px, py = best_x, best_y
			elseif ui.spark_strict_creeps and ui.spark_strict_creeps:Get() then
				H.trace_decision(u, "spark", e.ent, "SKIP", "outside_trigger", now)
				return nil
			end
		end
	end

	return H.ground_pos(px, py)
end

function H.bm_safe_to_burst(u, e, exp_dmg, dmg_type, now, eff_dmg)
	if not (ui.respect_bm and ui.respect_bm:Get()) then return true end
	if not e or not e.blade_mail then return true end
	if not u or not Entity.IsAlive(u) then return false end
	local is_cl = (u == state.clone_ref)
	if is_cl and ui.bm_clone_ignore and ui.bm_clone_ignore:Get() then
		return true
	end
	local bmm = ui.bm_mode and ui.bm_mode:Get() or 0
	if bmm == 0 then
		return false
	end
	local hp = Entity.GetHealth(u) or 0
	local mhp = math.max(1, Entity.GetMaxHealth(u) or 1)
	local bp, bm, ba = H.get_barriers(u)
	local inc_tot = H.get_incoming_dmg(u, 0.85, now)
	local mult = 1.0
	if dmg_type == "phys" then
		mult = math.max(0.15, NPC.GetArmorDamageMultiplier(u) or 1.0)
	else
		mult = math.max(0.1, NPC.GetMagicalArmorDamageMultiplier(u) or 0.75)
	end
	local raw_ret = math.max(0, exp_dmg or 0) * mult
	local sh_spec = (dmg_type == "phys") and bp or bm
	local rem_ret = math.max(0, raw_ret - sh_spec)
	local total_loss = inc_tot + rem_ret
	local after_bar = math.max(0, total_loss - ba)
	local hp_left = hp - after_bar
	if is_cl then
		local rem = H.double_remaining(u, now)
		local kill_dmg = eff_dmg or exp_dmg or 0
		if rem <= 2.5 or ((e.hp or 9999) <= kill_dmg * 0.92 and not e.invuln) then
			return true
		end
		return hp_left > mhp * 0.12
	end
	local floor_hp = math.max(180, mhp * 0.16)
	return hp_left > floor_hp
end

function H.bm_blocks_attack(u, e, now)
	if not (ui.respect_bm and ui.respect_bm:Get()) then return false end
	if not e or not e.blade_mail then return false end
	if not u or not Entity.IsAlive(u) then return true end
	if u == state.clone_ref and ui.bm_clone_ignore and ui.bm_clone_ignore:Get() then
		return false
	end
	if (ui.bm_mode and ui.bm_mode:Get() or 0) == 0 then
		return true
	end
	local raw_aa = math.max(50, NPC.GetTrueDamage(u) or 80) * 2.0
	local eff_aa = raw_aa * math.max(0.15, NPC.GetArmorDamageMultiplier(e.ent) or 0.7)
	return not H.bm_safe_to_burst(u, e, raw_aa, "phys", now, eff_aa)
end

function H.bm_hold_fire(u, e, now, stay_pos, in_bubble_mode, upos, atk_r, dist)
	local s = H.order_slot(u)
	local winding = H.is_winding_up(u, now)
	if stay_pos then
		if H.move_unit(u, stay_pos, now, winding, 0.18) then
			s.last_atk_idx = 0
			return
		end
	elseif (not in_bubble_mode) and upos and e then
		local dl = math.max(1, dist or H.dist2d_xy(upos.x, upos.y, e.x, e.y))
		local dx, dy = (upos.x - e.x) / dl, (upos.y - e.y) / dl
		local goal_d = atk_r * 0.82
		local mx, my = nil, nil
		if dl < atk_r * 0.72 then
			mx, my = e.x + dx * goal_d, e.y + dy * goal_d
		elseif dl > atk_r * 0.90 then
			mx, my = e.x + dx * goal_d, e.y + dy * goal_d
		end
		if mx then
			local wx, wy = H.nearest_walkable_pos(mx, my, 96)
			if wx and H.move_unit(u, H.ground_pos(wx, wy), now, winding, 0.22) then
				s.last_atk_idx = 0
				return
			end
		end
	end
	local tidx = (e and e.ent) and Entity.GetIndex(e.ent) or 0
	if (NPC.IsAttacking(u) or winding or (tidx ~= 0 and s.last_atk_idx == tidx))
		and (now - (s.last_bm_hold_at or 0)) >= 0.24
	then
		if H.hold_unit(u, now) then
			s.last_bm_hold_at = now
			s.last_atk_idx = 0
		end
	end
end

function H.try_spark_wraith(u, e, now, is_clone)
	if not ui.abilities_main:Get("arc_warden_spark_wraith") then return false end
	local ab = NPC.GetAbility(u, "arc_warden_spark_wraith")
	if not H.is_ability_ready(u, ab, now) then return false end
	if H.should_skip_spark_late(u, ab, e, now) then
		H.trace_decision(u, "spark", e.ent, "SKIP", "skip_late", now)
		return false
	end
	local act_delay = H.ability_sv(ab, "base_activation_delay", 1.5)
	local think_pad = H.ability_sv(ab, "think_interval", 0.2) * 0.5
	local cp = Ability.GetCastPoint(ab) or 0.3
	local total_delay = cp + act_delay + think_pad + H.ping_out()
	if ui.respect_bkb:Get() and (e.debuff_immune or e.magic_immune) then
		local brem = e.bkb_rem or 0
		if brem <= 0.05 or brem > total_delay + 0.08 then
			H.trace_decision(u, "spark", e.ent, "SKIP", "bkb", now)
			return false
		end
	end
	if e.blade_mail and not H.bm_safe_to_burst(u, e, H.spark_damage(u, ab, nil), "magic", now, H.spark_damage(u, ab, e.ent)) then
		H.trace_decision(u, "spark", e.ent, "SKIP", "blade_mail", now)
		return false
	end
	local pos = H.solve_spark_pos(u, ab, e, now, is_clone)
	if not pos then return false end
	if H.cast_pos(u, ab, pos, now, "spark", e.ent) then
		state.combat.last_spark_at = now
		state.combat.last_spark_target = e.ent
		state.combat.last_spark_pos = pos
		H.trace_decision(u, "spark", e.ent, "CAST", "ok", now)
		return true
	end
	return false
end

function H.active_fields_list(now)
	local out = {}
	for _, f in pairs(state.fields) do
		if f and (f.die_time or 0) > now + 0.12 then
			out[#out + 1] = f
		end
	end
	return out
end

function H.find_double_lens(fields, ref_x, ref_y)
	local best = nil
	local best_d = 1e9
	for i = 1, #fields do
		local f1 = fields[i]
		for j = i + 1, #fields do
			local f2 = fields[j]
			local r1, r2 = f1.r or 300, f2.r or 300
			local dx, dy = f2.x - f1.x, f2.y - f1.y
			local D = math.sqrt(dx * dx + dy * dy)
			local min_r = math.min(r1, r2)
			local half_w = (r1 + r2 - D) * 0.5
			if D >= min_r * 1.45 and D < (r1 + r2 - 1.0) and half_w <= 48 then
				local a = (r1 * r1 - r2 * r2 + D * D) / (2 * D)
				local h2 = r1 * r1 - a * a
				if h2 > 16 then
					local ux, uy = dx / D, dy / D
					local mx = f1.x + ux * a
					local my = f1.y + uy * a
					local half_ch = math.sqrt(h2)
					local dd = H.dist2d_xy(mx, my, ref_x, ref_y)
					if dd < best_d then
						best_d = dd
						best = {
							f1 = f1, f2 = f2,
							mx = mx, my = my,
							ux = ux, uy = uy,
							px = -uy, py = ux,
							half_ch = half_ch,
							half_w = math.max(0.5, half_w),
							die_time = math.min(f1.die_time, f2.die_time),
						}
					end
				end
			end
		end
	end
	return best
end

function H.lens_attack_point(upos, tpos, atk_r, lens)
	local f1, f2 = lens.f1, lens.f2
	local raw_r1 = f1.r or 300
	local raw_r2 = f2.r or 300
	local d_cc = H.dist2d_xy(f1.x, f1.y, f2.x, f2.y)
	local half_ov = math.max(0.5, (raw_r1 + raw_r2 - d_cc) * 0.5)
	local shrink = math.min(2.5, math.max(0.4, half_ov * 0.35))
	local r1 = raw_r1 - shrink
	local r2 = raw_r2 - shrink
	local cands = {
		{ upos.x, upos.y },
		{ lens.mx, lens.my },
		{ tpos.x, tpos.y },
	}
	local hch = math.max(0, (lens.half_ch or 0) - 2)
	if hch > 4 then
		local fracs = { -0.82, -0.45, 0.45, 0.82 }
		for fi = 1, #fracs do
			local off = hch * fracs[fi]
			cands[#cands + 1] = { lens.mx + lens.px * off, lens.my + lens.py * off }
		end
	end
	local cs = { { f1.x, f1.y, r1 }, { f2.x, f2.y, r2 }, { tpos.x, tpos.y, atk_r - 12 } }
	for i = 1, 3 do
		local d = H.dist2d_xy(upos.x, upos.y, cs[i][1], cs[i][2])
		if d > 1 then
			cands[#cands + 1] = {
				cs[i][1] + (upos.x - cs[i][1]) * cs[i][3] / d,
				cs[i][2] + (upos.y - cs[i][2]) * cs[i][3] / d,
			}
		end
	end
	for i = 1, 2 do
		for j = i + 1, 3 do
			local dx, dy = cs[j][1] - cs[i][1], cs[j][2] - cs[i][2]
			local d = math.sqrt(dx * dx + dy * dy)
			local ra, rb = cs[i][3], cs[j][3]
			if d > 1 and d <= ra + rb and d >= math.abs(ra - rb) then
				local a = (ra * ra - rb * rb + d * d) / (2 * d)
				local h = math.sqrt(math.max(0, ra * ra - a * a))
				local ux, uy = dx / d, dy / d
				cands[#cands + 1] = { cs[i][1] + a * ux - h * uy, cs[i][2] + a * uy + h * ux }
				cands[#cands + 1] = { cs[i][1] + a * ux + h * uy, cs[i][2] + a * uy - h * ux }
			end
		end
	end
	local best_x, best_y, best_d = nil, nil, 1e9
	for i = 1, #cands do
		local qx, qy = cands[i][1], cands[i][2]
		if H.dist2d_xy(qx, qy, f1.x, f1.y) <= raw_r1 - 0.2
			and H.dist2d_xy(qx, qy, f2.x, f2.y) <= raw_r2 - 0.2
			and H.dist2d_xy(qx, qy, tpos.x, tpos.y) <= atk_r
			and H.is_walkable(qx, qy)
		then
			local du = H.dist2d_xy(upos.x, upos.y, qx, qy)
			if du < best_d then
				best_d = du
				best_x, best_y = qx, qy
			end
		end
	end
	if best_x then return H.ground_pos(best_x, best_y) end
	return nil
end

function H.flux_range(u, ab)
	local r = H.ability_range(u, ab, 625)
	local tal = NPC.GetAbility(u, "special_bonus_unique_arc_warden_5")
	if tal and Ability.GetLevel(tal) > 0 then
		local lvl = math.max(1, Ability.GetLevel(ab) or 1)
		local std_base = 625 + (lvl - 1) * 75
		local base = Ability.GetCastRange(ab) or 0
		if base > 0 and base <= std_base + 15 then
			r = math.max(r, base + 200 + (NPC.GetCastRangeBonus(u) or 0))
		end
	end
	return r
end

function H.spark_damage(u, ab, target_ent)
	local lvl = ab and H.clamp(Ability.GetLevel(ab) or 1, 1, 4) or 2
	local base_tbl = { 100, 170, 240, 310 }
	local base_exp = base_tbl[lvl] or 240
	local dmg = H.ability_sv(ab, "spark_damage_base", base_exp)
	local tal = NPC.GetAbility(u, "special_bonus_unique_arc_warden")
	if tal and Ability.GetLevel(tal) > 0 and dmg <= base_exp + 15 then
		dmg = dmg + 240
	end
	dmg = dmg * H.unit_spell_amp(u)
	if target_ent and Entity.IsNPC(target_ent) then
		dmg = dmg * (NPC.GetMagicalArmorDamageMultiplier(target_ent) or 0.75)
	end
	return dmg
end

function H.bubble_stay_pos(u, target_pos, atk_r, now, is_clone, force_stay, e)
	if not (ui.dfield_stay and ui.dfield_stay:Get()) then return nil, false, false end
	local upos = H.get_pos(u)
	if not upos then return nil, false, false end
	if (not force_stay) and (not target_pos) and H.count_enemies_near(upos.x, upos.y, 1350) == 0 then
		return nil, false, false
	end
	local fields = H.active_fields_list(now)
	if #fields == 0 then return nil, false, false end

	local me = Heroes.GetLocal()
	local main_alive_near = (me ~= nil and Entity.IsAlive(me))
		and (H.dist2d(upos, H.get_pos(me)) <= 1400)
	local omni = H.has_omnislash_or_duel(u)

	local lens = H.find_double_lens(fields, upos.x, upos.y)
	if lens and H.dist2d_xy(upos.x, upos.y, lens.mx, lens.my) <= 340 then
		if is_clone and main_alive_near then
			return nil, false, false
		end
		local r1 = lens.f1.r or 300
		local r2 = lens.f2.r or 300
		local in_f1 = H.dist2d_xy(upos.x, upos.y, lens.f1.x, lens.f1.y) <= r1 - 0.8
		local in_f2 = H.dist2d_xy(upos.x, upos.y, lens.f2.x, lens.f2.y) <= r2 - 0.8
		if target_pos and (not force_stay) and (not omni) then
			local lp = H.lens_attack_point(upos, target_pos, atk_r, lens)
			if not lp then
				if H.count_enemies_near(upos.x, upos.y, 520) == 0 then
					return nil, false, false
				end
			else
				if in_f1 and in_f2 and H.dist2d_xy(upos.x, upos.y, target_pos.x, target_pos.y) <= atk_r then
					return nil, true, false
				end
				return lp, true, true
			end
		end
		if in_f1 and in_f2 then
			return nil, true, false
		end
		if H.is_walkable(lens.mx, lens.my) then
			return H.ground_pos(lens.mx, lens.my), true, true
		end
		return nil, true, false
	end

	local best_f = nil
	local best_fd = 1e9
	for i = 1, #fields do
		local f = fields[i]
		local d = H.dist2d_xy(upos.x, upos.y, f.x, f.y)
		if d < (f.r or 300) + 125 and d < best_fd then
			best_fd = d
			best_f = f
		end
	end
	if not best_f then return nil, false, false end
	local r = best_f.r or 300
	local safe_r = math.max(30, r - (ui.field_edge_margin and ui.field_edge_margin:Get() or 22))

	if omni then
		local dx, dy = best_f.x - omni.x, best_f.y - omni.y
		local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
		local gx = best_f.x + (dx / dl) * safe_r
		local gy = best_f.y + (dy / dl) * safe_r
		if H.dist2d_xy(upos.x, upos.y, gx, gy) > 44 and H.is_walkable(gx, gy) then
			return H.ground_pos(gx, gy), true, true
		end
		return nil, true, false
	end

	if target_pos then
		local dx, dy = target_pos.x - best_f.x, target_pos.y - best_f.y
		local d_f_t = math.sqrt(dx * dx + dy * dy)
		local fx, fy = best_f.x, best_f.y
		if d_f_t > 1 then
			local step_f = math.min(safe_r, d_f_t)
			fx = best_f.x + (dx / d_f_t) * step_f
			fy = best_f.y + (dy / d_f_t) * step_f
		end
		local dist_front_to_t = H.dist2d_xy(fx, fy, target_pos.x, target_pos.y)
		if dist_front_to_t > atk_r - 12 then
			return nil, false, false
		end
		local dist_u_t = H.dist2d_xy(upos.x, upos.y, target_pos.x, target_pos.y)
		if dist_u_t > atk_r - 10 then
			if H.is_walkable(fx, fy) then
				return H.ground_pos(fx, fy), true, true
			end
			return nil, false, false
		end
		local running_away = false
		if e and (e.spd or 0) > 60 and dist_u_t > 1 then
			local ux, uy = (e.x - upos.x) / dist_u_t, (e.y - upos.y) / dist_u_t
			if ((e.vx or 0) * ux + (e.vy or 0) * uy) > 45 then
				running_away = true
			end
		end
		if running_away and H.dist2d_xy(upos.x, upos.y, fx, fy) > 48 and H.is_walkable(fx, fy) then
			return H.ground_pos(fx, fy), true, false
		end
	end

	if best_fd <= r - 12 then
		return nil, true, false
	end
	if best_fd <= r + 115 then
		local dx, dy = upos.x - best_f.x, upos.y - best_f.y
		local dl = math.max(1, best_fd)
		local gx = best_f.x + (dx / dl) * (safe_r - 12)
		local gy = best_f.y + (dy / dl) * (safe_r - 12)
		if H.is_walkable(gx, gy) and ((not target_pos) or H.dist2d_xy(gx, gy, target_pos.x, target_pos.y) <= atk_r) then
			return H.ground_pos(gx, gy), true, false
		end
	end
	return nil, false, false
end

function H.count_enemies_near(x, y, rad, include_summons, skip_dummy)
	local n = 0
	local elist = state.enemy_list
	for i = 1, #elist do
		local e = elist[i]
		if e and (include_summons or not e.is_summon)
			and ((not skip_dummy) or e.uname ~= "npc_dota_hero_target_dummy")
			and H.dist2d_xy(x, y, e.x, e.y) <= rad
		then
			n = n + 1
		end
	end
	return n
end

function H.has_omnislash_or_duel(u)
	if not u then return nil end
	local upos = H.get_pos(u)
	if not upos then return nil end
	local now = GameRules.GetGameTime()
	for k, rec in pairs(state.omni) do
		if rec and now < (rec.expire or 0) and rec.jugg and Entity.IsNPC(rec.jugg) and Entity.IsAlive(rec.jugg) then
			if rec.target == u then
				local jp = H.get_pos(rec.jugg)
				if jp then
					return { ent = rec.jugg, x = jp.x, y = jp.y, z = jp.z }
				end
			end
		else
			state.omni[k] = nil
		end
	end
	local elist = state.enemy_list
	for i = 1, #elist do
		local e = elist[i]
		if (e.is_omnislash and H.dist2d_xy(upos.x, upos.y, e.x, e.y) <= 460)
			or (e.is_duel and H.dist2d_xy(upos.x, upos.y, e.x, e.y) <= 320 and NPC.HasModifier(u, "modifier_legion_commander_duel"))
		then
			return e
		end
	end
	return nil
end

function H.solve_double_field(me, clone, now)
	local w_me = NPC.GetAbility(me, "arc_warden_magnetic_field")
	local w_cl = clone and NPC.GetAbility(clone, "arc_warden_magnetic_field") or nil
	if not (H.is_ability_ready(me, w_me) and H.is_ability_ready(clone, w_cl)) then
		return nil
	end
	local mpos = H.get_pos(me)
	local cpos = H.get_pos(clone)
	if not mpos or not cpos then return nil end

	local r1 = H.ability_sv(w_me, "radius", 300) + H.unit_aoe_bonus(me)
	local r2 = H.ability_sv(w_cl, "radius", 300) + H.unit_aoe_bonus(clone)
	local cr_me = H.ability_range(me, w_me, 900)
	local cr_cl = H.ability_range(clone, w_cl, 900)
	local ov = H.clamp(ui.dfield_overlap and ui.dfield_overlap:Get() or 3, 0, 25)
	local ov_eff = math.max(ov, 1.5)
	local off1 = H.clamp(r1 - ov_eff, r1 * 0.50, r1 - 1.5)
	local off2 = H.clamp(r2 - ov_eff, r2 * 0.50, r2 - 1.5)

	local ax, ay = mpos.x, mpos.y

	local threats = {}
	local nt = 0
	local pri_dx, pri_dy, pri_d = 0, 0, 1e9
	local elist = state.enemy_list
	for i = 1, #elist do
		local e = elist[i]
		local d = H.dist2d_xy(ax, ay, e.x, e.y)
		if d <= 1100 then
			nt = nt + 1
			threats[nt] = { x = e.x, y = e.y, w = e.is_melee and 2.5 or 1.0 }
			if d < pri_d then
				pri_d = d
				pri_dx, pri_dy = e.x - ax, e.y - ay
			end
		end
	end
	local p_len = math.sqrt(pri_dx * pri_dx + pri_dy * pri_dy)
	if p_len > 1 then
		pri_dx, pri_dy = pri_dx / p_len, pri_dy / p_len
	else
		pri_dx, pri_dy = 1, 0
	end

	local best_c1, best_c2 = nil, nil
	local best_score = -1e12
	for k = 0, 23 do
		local ang = k * (math.pi / 12)
		local ux, uy = math.cos(ang), math.sin(ang)
		local c1x, c1y = ax + ux * off1, ay + uy * off1
		local c2x, c2y = ax - ux * off2, ay - uy * off2
		local ok_me = H.dist2d_xy(mpos.x, mpos.y, c1x, c1y) <= cr_me - 8
		local ok_cl = H.dist2d_xy(cpos.x, cpos.y, c2x, c2y) <= cr_cl - 8
		if ok_me and ok_cl then
			local sc = 0
			for j = 1, nt do
				local th = threats[j]
				local in1 = H.dist2d_xy(th.x, th.y, c1x, c1y) <= r1 + 12
				local in2 = H.dist2d_xy(th.x, th.y, c2x, c2y) <= r2 + 12
				if in1 and in2 then
					sc = sc - 8000 * th.w
				elseif in1 or in2 then
					sc = sc - 120 * th.w
				end
			end
			local align = math.abs(ux * pri_dx + uy * pri_dy)
			sc = sc + align * 950
			if sc > best_score then
				best_score = sc
				best_c1 = H.ground_pos(c1x, c1y)
				best_c2 = H.ground_pos(c2x, c2y)
			end
		end
	end
	if not best_c1 then return nil end
	return { c1 = best_c1, c2 = best_c2, anchor = H.ground_pos(ax, ay), r = r1, w_me = w_me, w_cl = w_cl }
end

function H.needs_auto_double_field(me, clone, fields, now)
	if not me or not Entity.IsAlive(me) then return false end
	local mpos = H.get_pos(me)
	if not mpos then return false end
	if ui.dfield_omnislash and ui.dfield_omnislash:Get() and H.has_omnislash_or_duel(me) then
		return true
	end
	if not (ui.dfield_auto and ui.dfield_auto:Get()) then return false end
	if not clone then return false end
	local cpos = H.get_pos(clone)
	if not cpos or H.dist2d(mpos, cpos) > 880 then return false end

	local my_hp = math.max(1, Entity.GetHealth(me) or 1)
	local my_max = math.max(1, Entity.GetMaxHealth(me) or 1)
	local my_hp_pct = my_hp / my_max

	local me_bt_marked = NPC.HasModifier(me, "modifier_bloodthorn_debuff")
	local elist = state.enemy_list
	local close_danger = 0
	local proactive_melee = false
	for i = 1, #elist do
		local e = elist[i]
		if e and (not e.is_summon) and (not e.has_mkb) and (not me_bt_marked) and (e.cc_rem or 0) < 0.45 then
			local dm = H.dist2d_xy(mpos.x, mpos.y, e.x, e.y)
			local dps = e.phys_dps or 60
			local real_phys = (dps >= 115) or (dps >= my_hp * 0.14) or (my_hp_pct < 0.36 and dps >= 65)
			if real_phys and ((e.is_melee and dm <= 520) or dm <= 420) then
				close_danger = close_danger + 1
			end
			local heavy_melee = e.is_melee and ((dps >= 130) or (dps >= my_hp * 0.14) or (my_hp_pct < 0.36 and dps >= 80))
			if heavy_melee and dm <= 860 then
				if dm <= 580 then
					proactive_melee = true
				else
					local tx, ty = (mpos.x - e.x) / math.max(1, dm), (mpos.y - e.y) / math.max(1, dm)
					local vel_toward = (e.vx or 0) * tx + (e.vy or 0) * ty
					local facing_me = (math.cos(e.yaw or 0) * tx + math.sin(e.yaw or 0) * ty) > 0.68
					local approaching = (vel_toward > 85) or (e.running and facing_me)
					if e.has_gapclose or approaching then
						proactive_melee = true
					end
				end
			end
		end
	end

	if proactive_melee then
		return true
	end
	local min_e = H.clamp(ui.dfield_enemies and ui.dfield_enemies:Get() or 2, 1, 5)
	return close_danger >= min_e
end

function H.tick_double_field(me, clone, in_combo, now)
	local key_down = ui.dfield_key and ui.dfield_key:IsDown() and not Input.IsInputCaptured()
	local mpos = H.get_pos(me)
	if not mpos or not Entity.IsAlive(me) then return false end

	local df = state.combat.dfield
	local fields = H.active_fields_list(now)
	local want_auto = (not key_down) and in_combo and H.needs_auto_double_field(me, clone, fields, now)
	if not (key_down or want_auto) then
		df.active = false
		return false
	end

	local cur_lens = H.find_double_lens(fields, mpos.x, mpos.y)
	if cur_lens and H.dist2d_xy(mpos.x, mpos.y, cur_lens.mx, cur_lens.my) <= 340 then
		df.active = true
		if key_down then
			local e_near = H.pick_target(me, mpos, state.combat.target, now)
			local tpos = e_near and H.ground_pos(e_near.x, e_near.y) or nil
			local p_me = H.bubble_stay_pos(me, tpos, H.attack_range(me), now, false, true)
			if p_me then
				if e_near and H.bm_blocks_attack(me, e_near, now) then
					H.bm_hold_fire(me, e_near, now, p_me, true, mpos, H.attack_range(me), H.dist2d_xy(mpos.x, mpos.y, e_near.x, e_near.y))
				else
					H.move_unit(me, p_me, now, false)
				end
			elseif e_near and H.bm_blocks_attack(me, e_near, now) then
				H.bm_hold_fire(me, e_near, now, nil, true, mpos, H.attack_range(me), H.dist2d_xy(mpos.x, mpos.y, e_near.x, e_near.y))
			elseif e_near and H.dist2d_xy(mpos.x, mpos.y, e_near.x, e_near.y) <= H.attack_range(me) then
				H.attack_unit(me, e_near.ent, now)
			end
			if clone and e_near then
				local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
				state.clone_handled_tick = tick
				state.clone_in_main_combo = true
				state.clone_mode_str = "COMBO"
				H.tick_combat_unit(clone, me, e_near, now, true)
			end
			H.tick_manta_block(me, clone, e_near, now, "both")
			return true
		end
		return false
	end

	if (now - (df.pair_sent_at or 0)) < 0.65 then
		if key_down and clone then
			state.clone_handled_tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
			state.clone_in_main_combo = true
		end
		return key_down
	end

	if not clone then
		if key_down then
			local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
			if H.is_ability_ready(me, ult) and H.can_order(me, now, false) then
				local wx, wy = H.nearest_walkable_pos(mpos.x + 120, mpos.y + 60, 220)
				local sp = wx and H.ground_pos(wx, wy) or mpos
				H.cast_pos(me, ult, sp, now, "ult_df", nil)
				return true
			end
			local w_me = NPC.GetAbility(me, "arc_warden_magnetic_field")
			if H.is_ability_ready(me, w_me) and H.can_order(me, now, false) then
				local r = H.ability_sv(w_me, "radius", 300) + H.unit_aoe_bonus(me)
				local edge = r - (ui.field_edge_margin and ui.field_edge_margin:Get() or 22)
				local elist = state.enemy_list
				local bx, by = mpos.x, mpos.y
				if #elist > 0 then
					local dx, dy = mpos.x - elist[1].x, mpos.y - elist[1].y
					local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
					bx, by = mpos.x + (dx / dl) * edge, mpos.y + (dy / dl) * edge
				end
				if H.cast_pos(me, w_me, H.ground_pos(bx, by), now, "field", nil) then
					df.pair_sent_at = now
				end
				return true
			end
		end
		return false
	end

	local sol = H.solve_double_field(me, clone, now)
	if not sol then
		if #fields >= 1 then
			local f1, f1_d = nil, 1e9
			for fi = 1, #fields do
				local fc = fields[fi]
				local dd = H.dist2d_xy(mpos.x, mpos.y, fc.x, fc.y)
				if dd < f1_d then
					f1_d = dd
					f1 = fc
				end
			end
			local r1 = f1 and (f1.r or 300) or 300
			if f1 and f1_d <= r1 + 15 then
				local w_me = NPC.GetAbility(me, "arc_warden_magnetic_field")
				local w_cl = NPC.GetAbility(clone, "arc_warden_magnetic_field")
				local partner, pab = nil, nil
				if H.is_ability_ready(clone, w_cl) and H.can_order(clone, now, false) then
					partner, pab = clone, w_cl
				elseif H.is_ability_ready(me, w_me) and H.can_order(me, now, false) then
					partner, pab = me, w_me
				end
				if partner and pab then
					local ppos = H.get_pos(partner)
					local cr = H.ability_range(partner, pab, 900)
					local r2 = H.ability_sv(pab, "radius", 300) + H.unit_aoe_bonus(partner)
					local ov = H.clamp(ui.dfield_overlap and ui.dfield_overlap:Get() or 3, 0, 25)
					local ov_eff = math.max(ov, 1.5)
					local dx, dy = mpos.x - f1.x, mpos.y - f1.y
					local d1 = math.sqrt(dx * dx + dy * dy)
					if d1 <= r1 + 15 then
						local ux, uy = 1, 0
						if d1 > 5 then
							ux, uy = dx / d1, dy / d1
						elseif #state.enemy_list > 0 then
							local ne, nd = nil, 1e9
							for ei = 1, #state.enemy_list do
								local en = state.enemy_list[ei]
								if en and not en.is_summon then
									local dd = H.dist2d_xy(mpos.x, mpos.y, en.x, en.y)
									if dd < nd then
										nd = dd
										ne = en
									end
								end
							end
							if ne and nd > 1 then
								ux, uy = (mpos.x - ne.x) / nd, (mpos.y - ne.y) / nd
							end
						end
						local sep = math.max(r1 * 0.5 + r2 * 0.5, r1 + r2 - 2 * ov_eff)
						local c2x = f1.x + ux * sep
						local c2y = f1.y + uy * sep
						local lens_x = f1.x + ux * (sep * 0.5)
						local lens_y = f1.y + uy * (sep * 0.5)
						local me_ms = math.max(250, NPC.GetMoveSpeed(me) or 310)
						local walk_eta = H.dist2d_xy(mpos.x, mpos.y, lens_x, lens_y) / me_ms
						local f1_rem = (f1.die_time or now) - now
						if ppos and H.dist2d_xy(ppos.x, ppos.y, c2x, c2y) <= cr - 8 and walk_eta + 0.35 < f1_rem then
							if H.cast_pos(partner, pab, H.ground_pos(c2x, c2y), now, "dfield2", nil) then
								df.active = true
								df.pair_sent_at = now
								df.protect_until = now + 1.2
								if partner == clone then
									state.clone_handled_tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
								end
								H.log_dbg("Double Field completed Bubble 2")
							end
							return key_down
						end
					end
				end
			end
		end
		if key_down then
			local cpos = H.get_pos(clone)
			local w_cl = NPC.GetAbility(clone, "arc_warden_magnetic_field")
			if cpos and H.is_ability_ready(clone, w_cl) and H.dist2d(mpos, cpos) > 850 then
				state.clone_mode_str = "DOUBLE FIELD"
				H.move_unit(clone, mpos, now, false)
				return true
			end
		end
		return key_down
	end

	if not (H.can_order(me, now, false) and H.can_order(clone, now, false)) then
		if key_down then
			state.clone_handled_tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
			state.clone_in_main_combo = true
		end
		return key_down
	end
	df.c1 = sol.c1
	df.c2 = sol.c2
	df.anchor = sol.anchor
	df.r = sol.r
	local c1_ok = H.cast_pos(me, sol.w_me, sol.c1, now, "dfield1", nil)
	local c2_ok = H.cast_pos(clone, sol.w_cl, sol.c2, now, "dfield2", nil)
	if c1_ok and c2_ok then
		df.active = true
		df.pair_sent_at = now
		df.protect_until = now + 1.2
		state.clone_handled_tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
		state.clone_in_main_combo = true
		H.log_dbg("Double Field placed overlap=" .. tostring(ui.dfield_overlap:Get()))
	elseif c1_ok or c2_ok then
		df.active = false
		df.pair_sent_at = now
		if c2_ok then
			state.clone_handled_tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
		end
	end
	return key_down
end

function H.try_single_field(u, partner, e, now)
	if not ui.abilities_main:Get("arc_warden_magnetic_field") then return false end
	local ab = NPC.GetAbility(u, "arc_warden_magnetic_field")
	if not H.is_ability_ready(u, ab) then return false end
	local upos = H.get_pos(u)
	if not upos then return false end

	local r = H.ability_sv(ab, "radius", 300) + H.unit_aoe_bonus(u)
	local edge_m = ui.field_edge_margin and ui.field_edge_margin:Get() or 22
	local fmode = ui.field_mode and ui.field_mode:Get() or 0
	local atk_r = H.attack_range(u)

	local omni = (ui.dfield_omnislash and ui.dfield_omnislash:Get()) and H.has_omnislash_or_duel(u) or nil
	if omni then
		local dx, dy = upos.x - omni.x, upos.y - omni.y
		local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
		local off = math.max(40, r - math.min(edge_m, 20))
		local cx, cy = upos.x + (dx / dl) * off, upos.y + (dy / dl) * off
		if H.cast_pos(u, ab, H.ground_pos(cx, cy), now, "field_def", nil) then
			state.combat.dfield.first_sent_at = now
			H.log_dbg("Edge-Field vs Omnislash/Duel")
			return true
		end
		return false
	end

	local fields = H.active_fields_list(now)
	local expiring_cover = false
	for i = 1, #fields do
		local f = fields[i]
		local fr = f.r or 300
		local df_u = H.dist2d_xy(upos.x, upos.y, f.x, f.y)
		local rem = (f.die_time or 0) - now
		if fmode == 3 then
			if df_u <= fr + 45 then
				if rem > 0.55 then
					H.trace_decision(u, "field", e and e.ent or nil, "SKIP", "seq_active", now)
					return false
				end
				expiring_cover = true
			end
		elseif fmode == 2 then
			if rem > 0.45 and df_u <= fr + 20 then
				return false
			end
		else
			if rem > 0.65 and df_u <= fr + 90 then
				return false
			end
		end
	end

	local zones = state.combat.dfield.sent_zones or {}
	for i = #zones, 1, -1 do
		if (not zones[i]) or (now - (zones[i].at or 0)) >= 1.15 then
			table.remove(zones, i)
		end
	end
	state.combat.dfield.sent_zones = zones
	if not expiring_cover then
		for i = 1, #zones do
			if H.dist2d_xy(upos.x, upos.y, zones[i].x, zones[i].y) <= math.max(r, zones[i].r or 300) * 1.4 then
				return false
			end
		end
	end

	local elist = state.enemy_list
	local closest_enemy = nil
	local closest_d = 1e9
	local melee_threat = nil
	local melee_d = 420
	for i = 1, #elist do
		local en = elist[i]
		if en and not en.is_summon then
			local d = H.dist2d_xy(upos.x, upos.y, en.x, en.y)
			if d < closest_d then
				closest_d = d
				closest_enemy = en
			end
			if en.is_melee and d < melee_d then
				melee_d = d
				melee_threat = en
			end
		end
	end

	if not melee_threat and e then
		local dist_t = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
		if dist_t > atk_r + r * 0.72 then
			return false
		end
		if ui.field_no_waste and ui.field_no_waste:Get()
			and dist_t > atk_r + 140 and (e.cc_rem or 0) < 0.4 and (not e.has_flux) and (e.spd or 0) > 480
		then
			local dir_x = (e.x - upos.x) / math.max(1, dist_t)
			local dir_y = (e.y - upos.y) / math.max(1, dist_t)
			if ((e.vx or 0) * dir_x + (e.vy or 0) * dir_y) > 360 then
				return false
			end
		end
	end

	local gx, gy, gcnt = upos.x, upos.y, 1
	local ppos = partner and Entity.IsAlive(partner) and H.get_pos(partner) or nil
	local has_near_partner = (ppos ~= nil) and (H.dist2d(upos, ppos) <= r * 1.45)
	if has_near_partner then
		gx = gx + ppos.x
		gy = gy + ppos.y
		gcnt = gcnt + 1
	end
	local my_team = Entity.GetTeamNum(u)
	local near_al = NPCs.InRadius(upos, r * 1.35, my_team, Enum.TeamType.TEAM_FRIEND)
	for i = 1, #near_al do
		local al = near_al[i]
		if al and al ~= u and al ~= partner and Entity.IsAlive(al) and NPC.IsIllusion(al) then
			local ap = H.get_pos(al)
			if ap then
				gx = gx + ap.x * 0.5
				gy = gy + ap.y * 0.5
				gcnt = gcnt + 0.5
			end
		end
	end
	gx, gy = gx / gcnt, gy / gcnt

	local cx, cy = gx, gy
	local max_shift = has_near_partner and math.max(20, r - 35 - H.dist2d_xy(upos.x, upos.y, gx, gy)) or math.max(40, r - edge_m)
	local close_any = (closest_enemy ~= nil) and (closest_d <= r + 135)
	if fmode == 1 or (fmode == 0 and (melee_threat ~= nil or close_any)) then
		local th = melee_threat or closest_enemy or e
		if th then
			local dx, dy = gx - th.x, gy - th.y
			local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
			local need_away = math.max(0, (r + 38) - dl)
			local off = math.min(max_shift, math.max(need_away, has_near_partner and math.min(max_shift, r * 0.55) or (r - edge_m)))
			cx = gx + (dx / dl) * off
			cy = gy + (dy / dl) * off
		end
	elseif e then
		local tx = e.x + (e.vx or 0) * 0.25
		local ty = e.y + (e.vy or 0) * 0.25
		local dx, dy = tx - gx, ty - gy
		local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
		local safe_fwd = dl - (r + 80)
		local forward_off = math.min(max_shift, math.max(0, safe_fwd))
		if forward_off >= 25 then
			cx = gx + (dx / dl) * forward_off
			cy = gy + (dy / dl) * forward_off
		else
			local off = math.min(max_shift, math.max(30, r * 0.50))
			cx = gx - (dx / dl) * off
			cy = gy - (dy / dl) * off
		end
	end

	local enemy_in_cand = false
	for i = 1, #elist do
		local en = elist[i]
		if en and not en.is_summon and H.dist2d_xy(cx, cy, en.x, en.y) <= r + 24 then
			enemy_in_cand = true
			break
		end
	end
	if enemy_in_cand and closest_enemy then
		local dx, dy = upos.x - closest_enemy.x, upos.y - closest_enemy.y
		local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
		local off = math.max(40, r - edge_m)
		cx = upos.x + (dx / dl) * off
		cy = upos.y + (dy / dl) * off
	end

	if H.dist2d_xy(upos.x, upos.y, cx, cy) > r - 18 then
		local dx, dy = cx - upos.x, cy - upos.y
		local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
		cx = upos.x + (dx / dl) * (r - 22)
		cy = upos.y + (dy / dl) * (r - 22)
	end

	local cast_r = H.ability_range(u, ab, 900)
	if H.dist2d_xy(upos.x, upos.y, cx, cy) > cast_r then
		cx, cy = upos.x, upos.y
	end
	if H.cast_pos(u, ab, H.ground_pos(cx, cy), now, "field", nil) then
		local zones = state.combat.dfield.sent_zones or {}
		zones[#zones + 1] = { x = cx, y = cy, r = r, at = now }
		state.combat.dfield.sent_zones = zones
		state.combat.dfield.first_sent_at = now
		return true
	end
	return false
end

function H.pick_target(me, ref_pos, cur_target, now, is_clone)
	local mode = ui.target_mode and ui.target_mode:Get() or 0
	local max_r = ui.target_radius and ui.target_radius:Get() or 700
	local cursor = Input.GetWorldCursorPos()
	local elist = state.enemy_list

	if mode == 0 and cur_target and Entity.IsNPC(cur_target) and Entity.IsAlive(cur_target) and not Entity.IsDormant(cur_target) then
		local e = state.enemies[Entity.GetIndex(cur_target)]
		if e and e.visible and (not e.invuln or (e.trap_rem or 0) > 0) and H.dist2d_xy(ref_pos.x, ref_pos.y, e.x, e.y) <= 2550 then
			return e
		end
	end

	local best_e = nil
	local best_score = -1e12
	for i = 1, #elist do
		local e = elist[i]
		if e and e.ent and e.visible and (not e.invuln or (e.trap_rem or 0) > 0) then
			local dc = cursor and H.dist2d_xy(cursor.x, cursor.y, e.x, e.y) or 99999
			local du = H.dist2d_xy(ref_pos.x, ref_pos.y, e.x, e.y)
			local ok = false
			if mode == 0 or mode == 1 then
				ok = dc <= max_r and du <= 2550
			elseif mode == 2 or mode == 3 then
				ok = du <= math.max(1600, max_r + 600)
			else
				ok = (dc <= max_r + 180 and du <= 2550) or du <= 1250
			end
			if ok then
				local sc = 0
				if mode == 0 or mode == 1 then
					sc = -dc - (e.is_summon and 180 or 0)
				elseif mode == 2 then
					sc = -du - (e.is_summon and 220 or 0)
				elseif mode == 3 then
					sc = -(e.hp or 9999) - du * 0.15 - (e.is_summon and 600 or 0)
				else
					sc = -dc * 1.15 - du * 0.35 + (1 - (e.hp_pct or 1)) * 650
					if e.channeling then sc = sc + 700 end
					if e.ent == cur_target then sc = sc + 240 end
					if e.invuln then sc = sc - 300 end
					if e.is_summon then sc = sc - 260 end
				end
				if sc > best_score then
					best_score = sc
					best_e = e
				end
			end
		end
	end
	if best_e then
		if is_clone then
			state.combat.last_target_idx_clone = best_e.idx
		else
			state.combat.last_target_idx_main = best_e.idx
		end
	end
	return best_e
end

function H.find_fog_target(me, now, is_clone)
	local fog_win = ui.fog_memory and ui.fog_memory:Get() or 1.5
	if fog_win <= 0.05 then return nil end
	local idx = is_clone and state.combat.last_target_idx_clone or state.combat.last_target_idx_main
	if idx then
		local e = state.enemies[idx]
		if e and e.dormant and (now - (e.last_seen_at or 0)) <= fog_win then
			return e
		end
	end
	local cur = Input.GetWorldCursorPos()
	local best, best_d = nil, 1e9
	for _, e in pairs(state.enemies) do
		if e and e.dormant and not e.is_summon and (now - (e.last_seen_at or 0)) <= fog_win then
			local d = cur and H.dist2d_xy(cur.x, cur.y, e.x, e.y) or 0
			if d < best_d and d <= 950 then
				best_d = d
				best = e
			end
		end
	end
	return best
end

function H.solve_td_spawn_pos(me, e)
	local mpos = H.get_pos(me)
	if not mpos then return nil end
	local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
	local cr = H.ability_range(me, ult, 700)
	local smode = ui.td_spawn_mode and ui.td_spawn_mode:Get() or 0
	if smode == 1 or not e then
		local best = mpos
		for k = 0, 7 do
			local a = k * (math.pi * 0.25)
			local px, py = mpos.x + math.cos(a) * 165, mpos.y + math.sin(a) * 165
			if H.is_walkable(px, py) then
				best = H.ground_pos(px, py)
				break
			end
		end
		return best
	end
	local atk_r = H.attack_range(me)
	local dist_e = H.dist2d_xy(mpos.x, mpos.y, e.x, e.y)
	local far_relay = (ui.blink_td_relay and ui.blink_td_relay:Get()) and dist_e > atk_r + 180
	if smode == 2 or far_relay then
		local dx, dy = e.x - mpos.x, e.y - mpos.y
		local d = math.max(1, math.sqrt(dx * dx + dy * dy))
		local step = far_relay and math.min(cr - 15, math.max(260, d - atk_r * 0.60)) or math.min(cr - 20, math.max(120, d - 280))
		local px, py = mpos.x + (dx / d) * step, mpos.y + (dy / d) * step
		local wx, wy = H.nearest_walkable_pos(px, py, 160)
		if wx and H.dist2d_xy(mpos.x, mpos.y, wx, wy) <= cr then
			return H.ground_pos(wx, wy)
		end
	end
	local rings = { math.min(128, cr - 20), math.min(195, cr - 20) }
	local best_x, best_y = mpos.x, mpos.y
	local best_sc = -1e12
	local elist = state.enemy_list
	for ri = 1, #rings do
		local rad = rings[ri]
		for k = 0, 15 do
			local a = k * (math.pi / 8)
			local px, py = mpos.x + math.cos(a) * rad, mpos.y + math.sin(a) * rad
			if H.is_walkable(px, py) then
				local dt = H.dist2d_xy(px, py, e.x, e.y)
				local dm = H.dist2d_xy(px, py, mpos.x, mpos.y)
				local sc = -math.abs(dt - atk_r * 0.84) * 1.5
				if dt <= atk_r then sc = sc + 460 end
				if dm >= 95 and dm <= 180 then sc = sc + 380 end
				for j = 1, #elist do
					local en = elist[j]
					local de = H.dist2d_xy(px, py, en.x, en.y)
					if en.is_melee and de < 360 then
						sc = sc - (360 - de) * 2.2
					end
				end
				if sc > best_sc then
					best_sc = sc
					best_x, best_y = px, py
				end
			end
		end
	end
	return H.ground_pos(best_x, best_y)
end

function H.can_target_spell(e, pierces_bkb, is_single_target, is_burst, u, exp_dmg, now, eff_dmg)
	if not e or not e.ent then return false end
	if e.invuln then return false end
	if (not pierces_bkb) and ui.respect_bkb:Get() and (e.debuff_immune or e.magic_immune) then
		return false
	end
	if is_single_target and ui.respect_lotus:Get() and (e.lotus or e.counterspell or e.mirror) then
		return false
	end
	if is_burst and ui.respect_bm:Get() and e.blade_mail then
		if u then
			return H.bm_safe_to_burst(u, e, exp_dmg or 500, "magic", now, eff_dmg)
		end
		if (ui.bm_mode and ui.bm_mode:Get() or 0) == 0 or (e.hp or 9999) > 420 then
			return false
		end
	end
	return true
end

function H.try_aoe_danger_escape(u, now)
	if not (ui.aoe_escape and ui.aoe_escape:Get()) then return false end
	if not u or not Entity.IsAlive(u) then return false end
	if NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_ROOTED)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE)
	then
		return false
	end
	if H.has_omnislash_or_duel(u) then return false end
	local upos = H.get_pos(u)
	if not upos then return false end
	local fields = H.active_fields_list(now)
	if #fields >= 2 then
		local lens = H.find_double_lens(fields, upos.x, upos.y)
		if lens and H.dist2d_xy(upos.x, upos.y, lens.mx, lens.my) <= 80 then
			return false
		end
	end
	if not NPC.HasAnyModifier(u, K.DANGER_AOE_SET) then
		return false
	end
	local fpos = H.fountain_pos(u)
	local dx, dy = fpos.x - upos.x, fpos.y - upos.y
	local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
	dx, dy = dx / dl, dy / dl
	local elist = state.enemy_list
	local best_e, best_d = nil, 900
	for i = 1, #elist do
		local en = elist[i]
		if en and not en.is_summon then
			local d = H.dist2d_xy(upos.x, upos.y, en.x, en.y)
			if d < best_d then
				best_d = d
				best_e = en
			end
		end
	end
	if best_e and best_d > 1 then
		local ax, ay = (upos.x - best_e.x) / best_d, (upos.y - best_e.y) / best_d
		local bx, by = dx * 0.45 + ax * 0.55, dy * 0.45 + ay * 0.55
		local bl = math.sqrt(bx * bx + by * by)
		if bl > 0.1 then
			dx, dy = bx / bl, by / bl
		end
	end
	local wx, wy = H.nearest_walkable_pos(upos.x + dx * 280, upos.y + dy * 280, 140)
	if wx then
		if H.move_unit(u, H.ground_pos(wx, wy), now, false, 0.14) then
			H.trace_decision(u, "aoe_escape", nil, "MOVE", "danger_aoe", now)
			return true
		end
		local s = H.order_slot(u)
		if (now - (s.last_move_at or 0)) < 0.25 and H.dist2d_xy(wx, wy, s.last_move_x or 0, s.last_move_y or 0) < 95 then
			return true
		end
	end
	return false
end

function H.enemy_has_purgeable_buff(ent)
	if not ent then return false end
	local list = K.PURGEABLE_ENEMY_BUFFS
	if list then
		for i = 1, #list do
			if NPC.HasModifier(ent, list[i]) then
				return true
			end
		end
	end
	return false
end

function H.unit_has_field_buff(u)
	if not u then return false end
	local list = K.FIELD_BUFF_MODS
	if list then
		for i = 1, #list do
			if NPC.HasModifier(u, list[i]) then
				return true
			end
		end
	end
	return false
end

function H.stonefeather_mode(u)
	if not u or type(NPC.GetModifiers) ~= "function" or type(Modifier.GetName) ~= "function" then
		return nil
	end
	local mods = NPC.GetModifiers(u)
	if type(mods) ~= "table" then return nil end
	local found = nil
	for i = 1, #mods do
		local m = mods[i]
		local nm = m and tostring(Modifier.GetName(m) or ""):lower() or ""
		local tail = nm:match("stonefeather(.*)")
		if tail then
			local mode = nil
			if tail:find("rock", 1, true) or tail:find("stone", 1, true) then
				mode = "rocks"
			elseif tail:find("feather", 1, true) then
				mode = "feathers"
			end
			if mode then
				if found and found ~= mode then
					return nil
				end
				found = mode
			end
		end
	end
	return found
end

function H.try_stonefeather_toggle(u, want_mode, now)
	if not (ui.use_neutrals and ui.use_neutrals:Get()) then return false end
	local uidx = Entity.GetIndex(u)
	local cb = state.combat
	if cb and cb.satchel_at and now < (cb.satchel_at[uidx] or 0) then
		return false
	end
	local it = NPC.GetItem(u, "item_stonefeather_satchel", true)
	if not H.is_item_ready(u, it, now) then return false end
	if cb and cb.satchel_at then
		cb.satchel_at[uidx] = now + 0.35
	end
	local cur = H.stonefeather_mode(u)
	if cur and cur ~= want_mode then
		return H.cast_no_target(u, it, now, "n_satchel", nil)
	end
	return false
end

function H.has_close_phys_threat(upos, melee_rad, ranged_rad)
	if not upos then return false end
	local mr = melee_rad or 420
	local rr = ranged_rad or 820
	local elist = state.enemy_list
	for i = 1, #elist do
		local en = elist[i]
		if en and en.ent and en.visible and not en.invuln and (en.cc_rem or 0) < 0.35 then
			local d = H.dist2d_xy(upos.x, upos.y, en.x, en.y)
			if en.is_melee and d <= mr then
				return true
			elseif (not en.is_summon or (en.phys_dps or 0) >= 140) and (en.phys_dps or 0) >= 140 and d <= rr then
				return true
			end
		end
	end
	return false
end

function H.try_fallen_sky_combat(u, e, now, dist, is_clone)
	if not (ui.use_neutrals and ui.use_neutrals:Get()) or not e or not e.ent then return false end
	local upos = H.get_pos(u)
	if not upos then return false end
	local rooted = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_ROOTED)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_TETHERED)
	if rooted or not H.can_target_spell(e, false, false, true, u, 300, now) then return false end
	local it = NPC.GetItem(u, "item_fallen_sky", true)
	if not H.is_item_ready(u, it, now) then return false end
	local cb = state.combat
	if cb.cc_reserve_target == e.ent and now < (cb.cc_reserve_until or 0) then return false end
	local cc_rem = e.cc_rem or 0
	if cc_rem > 1.15 then return false end
	if not is_clone and not (cc_rem >= 0.45 or e.channeling) then return false end
	if is_clone and not (cc_rem >= 0.45 or (not e.running) or e.channeling) then return false end
	local dx, dy = upos.x - e.x, upos.y - e.y
	local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
	local pull = math.min(220, dl * 0.5)
	local lx = e.x + (dx / dl) * pull
	local ly = e.y + (dy / dl) * pull
	local wx, wy = H.nearest_walkable_pos(lx, ly, 120)
	if wx and H.dist2d_xy(wx, wy, e.x, e.y) <= 270 then
		lx, ly = wx, wy
	end
	local hp_pct = (Entity.GetHealth(u) or 0) / math.max(1, Entity.GetMaxHealth(u) or 1)
	local cr_fs = H.ability_range(u, it, 1200)
	local main_ok = is_clone or (hp_pct >= 0.65 and H.count_enemies_near(lx, ly, 500) <= 1 and (not e.is_melee or cc_rem >= 0.45))
	if main_ok and H.dist2d_xy(upos.x, upos.y, lx, ly) <= cr_fs and H.is_landing_safe(u, lx, ly, e.ent) then
		if H.cast_pos(u, it, H.ground_pos(lx, ly), now, "n_aoe", e.ent) then
			cb.cc_reserve_target = e.ent
			cb.cc_reserve_until = now + 0.75
			cb.cc_reserve_seq = H.order_slot(u).last_seq or 0
			return true
		end
	end
	return false
end

function H.try_neutral_save(u, e, now, hp_pct, debuffed)
	if not (ui.use_neutrals and ui.use_neutrals:Get()) then return false end
	local upos = H.get_pos(u)
	if not upos then return false end
	local uidx = Entity.GetIndex(u)
	local near = H.count_enemies_near(upos.x, upos.y, 780)
	local omni = H.has_omnislash_or_duel(u) ~= nil
	local hp = Entity.GetHealth(u) or 0
	local inc = H.get_incoming_dmg(u, 1.0, now)
	local rooted = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_ROOTED)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_TETHERED)
	local silenced = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_SILENCED)
	local disarmed = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DISARMED)
	local atk_r = H.attack_range(u)
	local cb = state.combat
	local kobold_cd = (type(cb.kobold_at) == "table") and (cb.kobold_at[uidx] or 0) or 0

	local it
	if debuffed or near >= 2 or (near >= 1 and (hp_pct <= 0.48 or (hp > 0 and inc >= hp * 0.30))) then
		it = NPC.GetItem(u, "item_minotaur_horn", true)
		if H.is_item_ready(u, it, now) and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE) then
			if H.cast_no_target(u, it, now, "n_save", nil) then return true end
		end
	end
	if debuffed then
		local only_aura_sil = silenced and (not rooted) and (not disarmed)
			and (NPC.HasModifier(u, "modifier_disruptor_static_storm") or NPC.HasModifier(u, "modifier_riki_smoke_screen"))
		if not only_aura_sil then
			it = NPC.GetItem(u, "item_heavy_blade", true)
			if H.is_item_ready(u, it, now) and H.cast_pos(u, it, upos, now, "n_cleanse", nil) then
				return true
			end
		end
	end
	if (not rooted) and (omni or (near >= 1 and (not H.unit_has_field_buff(u)) and (silenced or disarmed or hp_pct <= 0.35))) then
		it = NPC.GetItem(u, "item_flicker", true)
		if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_save", nil) then
			return true
		end
	end
	if omni or (hp_pct <= 0.80 and near >= 1) or ((NPC.GetMoveSpeed(u) or 320) < 280 and near >= 1) then
		it = NPC.GetItem(u, "item_idol_of_screeauk", true)
		if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_shield", nil) then
			return true
		end
	end
	local chasing_far = e and H.dist2d_xy(upos.x, upos.y, e.x, e.y) > atk_r + 140 and hp_pct > 0.65 and inc < 100
	if (not chasing_far) and (omni or (near >= 1 and (hp_pct <= 0.80 or inc >= 100)))
		and now >= (cb.ash_shield_at or 0)
		and not NPC.HasModifier(u, "modifier_item_ash_legion_shield_barrier")
	then
		it = NPC.GetItem(u, "item_ash_legion_shield", true)
		if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_shield", nil) then
			cb.ash_shield_at = now + 0.60
			return true
		end
	end
	if (not omni) and hp_pct <= 0.68 and near >= 1 and (not H.has_close_phys_threat(upos, 420, 820)) then
		it = NPC.GetItem(u, "item_metamorphic_mandible", true)
		if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_def", nil) then
			return true
		end
	end
	if hp_pct <= 0.68 and near >= 1 then
		it = NPC.GetItem(u, "item_seeds_of_serenity", true)
		if H.is_item_ready(u, it, now) and H.cast_pos(u, it, upos, now, "n_heal", nil) then
			return true
		end
	end
	if hp_pct <= 0.55 and near >= 1 and now >= kobold_cd and not NPC.HasModifier(u, "modifier_item_kobold_cup_buff") then
		it = NPC.GetItem(u, "item_kobold_cup", true)
		if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_esc", nil) then
			if type(cb.kobold_at) == "table" then cb.kobold_at[uidx] = now + 0.60 end
			return true
		end
	end
	if e and (not e.allied_big_cc) and (not e.linken) and H.can_target_spell(e, false, true, false) then
		local de = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
		if (de <= 360 and e.is_melee) or (de <= 300 and hp_pct <= 0.52) then
			it = NPC.GetItem(u, "item_psychic_headband", true)
			if H.is_item_ready(u, it, now) and de <= H.ability_range(u, it, 650) then
				if H.cast_target(u, it, e.ent, now, "n_push") then return true end
			end
		end
	end
	if (omni or (hp_pct <= 0.85 and near >= 1)) and H.try_stonefeather_toggle(u, "rocks", now) then
		return true
	end
	return false
end

function H.try_neutral_combat(u, e, now, dist, atk_r, is_clone, defer_fs)
	if not (ui.use_neutrals and ui.use_neutrals:Get()) or not e or not e.ent then return false end
	local upos = H.get_pos(u)
	if not upos then return false end
	local uidx = Entity.GetIndex(u)
	local cb = state.combat
	local rooted = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_ROOTED)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_TETHERED)
	local hp_pct = (Entity.GetHealth(u) or 0) / math.max(1, Entity.GetMaxHealth(u) or 1)
	local kobold_cd = (type(cb.kobold_at) == "table") and (cb.kobold_at[uidx] or 0) or 0
	local it
	local used = 0
	local cap = state.bg_mode and 1 or 2

	if dist <= atk_r + 220 then
		if hp_pct > 0.15 then
			it = NPC.GetItem(u, "item_riftshadow_prism", true)
			if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_buff", e.ent) then
				if is_clone then
					state.last_manta_cast_clone = now
				else
					state.last_manta_cast_main = now
				end
				used = used + 1
				if used >= cap or not H.is_immediate_ability(it) then return true end
			end
		end
		it = NPC.GetItem(u, "item_demonicon", true)
		if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_buff", e.ent) then
			used = used + 1
			if used >= cap or not H.is_immediate_ability(it) then return true end
		end
	end

	local bkb_block = ui.respect_bkb and ui.respect_bkb:Get() and (e.debuff_immune or e.magic_immune)
	if not bkb_block then
		it = NPC.GetItem(u, "item_heavy_blade", true)
		if H.is_item_ready(u, it, now) and (not e.invuln) and H.enemy_has_purgeable_buff(e.ent) then
			local cr = H.ability_range(u, it, 700)
			if dist <= cr + 240 then
				local tx = e.x + (dist > cr and (e.vx or 0) * 0.12 or 0)
				local ty = e.y + (dist > cr and (e.vy or 0) * 0.12 or 0)
				local td = H.dist2d_xy(upos.x, upos.y, tx, ty)
				local dl = math.max(1, td)
				local cdist = math.min(td, math.max(0, cr - 10))
				local px = upos.x + ((tx - upos.x) / dl) * cdist
				local py = upos.y + ((ty - upos.y) / dl) * cdist
				if H.cast_pos(u, it, H.ground_pos(px, py), now, "n_purge", e.ent) then
					return true
				end
			end
		end
	end

	if (not e.linken) and H.can_target_spell(e, false, true, true, u, 150, now) then
		it = NPC.GetItem(u, "item_brick", true)
		if H.is_item_ready(u, it, now) and dist <= H.ability_range(u, it, 600) then
			local bp, bm, ba = H.get_barriers(e.ent)
			local has_bar = (bp + bm + ba) > 0
			if has_bar or (not e.invuln) then
				if H.cast_target(u, it, e.ent, now, "n_tgt") then
					used = used + 1
					if used >= cap or not H.is_immediate_ability(it) then return true end
				end
			end
		end
	end

	if dist <= 860 and now >= (cb.pollen_at or 0)
		and not NPC.HasModifier(e.ent, "modifier_item_jidi_pollen_bag_debuff")
		and H.can_target_spell(e, false, false, true, u, 250, now)
	then
		it = NPC.GetItem(u, "item_jidi_pollen_bag", true)
		if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_dmg", e.ent) then
			cb.pollen_at = now + 0.50
			used = used + 1
			if used >= cap then return true end
		end
	end

	if (not e.linken) and H.can_target_spell(e, false, true, true, u, 25, now) then
		it = NPC.GetItem(u, "item_crippling_crossbow", true)
		if H.is_item_ready(u, it, now) and dist <= H.ability_range(u, it, 700) then
			if H.cast_target(u, it, e.ent, now, "n_tgt") then
				used = used + 1
				if used >= cap or not H.is_immediate_ability(it) then return true end
			end
		end
	end

	if (not defer_fs) and H.try_fallen_sky_combat(u, e, now, dist, is_clone) then
		return true
	end

	if dist > atk_r + 140 and hp_pct > 0.65 then
		if H.try_stonefeather_toggle(u, "feathers", now) then
			used = used + 1
			if used >= cap then return true end
		end
	elseif dist <= atk_r + 120 then
		if H.try_stonefeather_toggle(u, "rocks", now) then
			used = used + 1
			if used >= cap then return true end
		end
	end

	if dist > atk_r + 60 then
		if now >= kobold_cd and not NPC.HasModifier(u, "modifier_item_kobold_cup_buff") then
			it = NPC.GetItem(u, "item_kobold_cup", true)
			if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_chase", nil) then
				if type(cb.kobold_at) == "table" then cb.kobold_at[uidx] = now + 0.60 end
				used = used + 1
				if used >= cap then return true end
			end
		end
		if not H.has_close_phys_threat(upos, 420, 820) then
			it = NPC.GetItem(u, "item_metamorphic_mandible", true)
			if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_chase", nil) then
				used = used + 1
				if used >= cap then return true end
			end
		end
		if (NPC.GetMoveSpeed(u) or 320) < 280 then
			it = NPC.GetItem(u, "item_idol_of_screeauk", true)
			if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_chase", nil) then
				used = used + 1
				if used >= cap then return true end
			end
		end
		if (not rooted) and (not H.unit_has_field_buff(u)) and dist > atk_r + 220 then
			local face_a = NPC.FindRotationAngle(u, H.ground_pos(e.x, e.y)) or 1
			if face_a < 0.28 then
				it = NPC.GetItem(u, "item_pogo_stick", true)
				if H.is_item_ready(u, it, now) then
					local _, yaw_deg = Entity.GetRotationPYR(u)
					local yrad = math.rad(yaw_deg or 0)
					local lx = upos.x + math.cos(yrad) * 350
					local ly = upos.y + math.sin(yrad) * 350
					if H.is_walkable(lx, ly) and H.is_landing_safe(u, lx, ly, e.ent) then
						if H.cast_no_target(u, it, now, "n_chase", nil) then return true end
					end
				end
			end
		end
	end

	return used > 0
end

function H.try_neutral_escape(u, now, allow_blink, allow_pogo, aim_pos)
	if not (ui.use_neutrals and ui.use_neutrals:Get()) then return false end
	local upos = H.get_pos(u)
	local fpos = H.fountain_pos(u)
	local uidx = Entity.GetIndex(u)
	local rooted = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_ROOTED)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_TETHERED)
	local omni = H.has_omnislash_or_duel(u) ~= nil
	local cb = state.combat
	local kobold_cd = (type(cb.kobold_at) == "table") and (cb.kobold_at[uidx] or 0) or 0
	local target_dir = aim_pos or fpos
	local it

	if allow_blink and (not rooted) and upos and fpos then
		local dx, dy = fpos.x - upos.x, fpos.y - upos.y
		local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
		it = NPC.GetItem(u, "item_fallen_sky", true)
		if H.is_item_ready(u, it, now) then
			local cr = H.ability_range(u, it, 1200)
			local bx = upos.x + (dx / dl) * math.min(dl, cr - 40)
			local by = upos.y + (dy / dl) * math.min(dl, cr - 40)
			local wx, wy = H.nearest_walkable_pos(bx, by, 140)
			if wx and H.dist2d_xy(upos.x, upos.y, wx, wy) <= cr then
				if H.cast_pos(u, it, H.ground_pos(wx, wy), now, "n_esc", nil) then return true end
			end
		end
		it = NPC.GetItem(u, "item_flicker", true)
		if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_esc", nil) then
			return true
		end
	end

	local used_non_imm = false
	it = NPC.GetItem(u, "item_idol_of_screeauk", true)
	if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_esc", nil) and not H.is_immediate_ability(it) then
		used_non_imm = true
	end
	if now >= kobold_cd and not NPC.HasModifier(u, "modifier_item_kobold_cup_buff") then
		it = NPC.GetItem(u, "item_kobold_cup", true)
		if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_esc", nil) then
			if type(cb.kobold_at) == "table" then cb.kobold_at[uidx] = now + 0.60 end
			if not H.is_immediate_ability(it) then used_non_imm = true end
		end
	end
	if (not omni) and (not H.has_close_phys_threat(upos, 420, 820)) then
		it = NPC.GetItem(u, "item_metamorphic_mandible", true)
		if H.is_item_ready(u, it, now) and H.cast_no_target(u, it, now, "n_esc", nil) and not H.is_immediate_ability(it) then
			used_non_imm = true
		end
	end
	if not omni then
		H.try_stonefeather_toggle(u, "feathers", now)
	end
	if (allow_pogo ~= false) and (not rooted) and upos and target_dir and (NPC.FindRotationAngle(u, target_dir) or 1) < 0.55 then
		it = NPC.GetItem(u, "item_pogo_stick", true)
		if H.is_item_ready(u, it, now) then
			local _, yaw_deg = Entity.GetRotationPYR(u)
			local yrad = math.rad(yaw_deg or 0)
			local lx = upos.x + math.cos(yrad) * 350
			local ly = upos.y + math.sin(yrad) * 350
			if H.is_walkable(lx, ly) and H.cast_no_target(u, it, now, "n_esc", nil) then
				return true
			end
		end
	end
	return used_non_imm
end

function H.try_neutral_sustain(me, clone, in_combo, now, main_quiet)
	if not (ui.use_neutrals and ui.use_neutrals:Get()) then return false end
	local function unit_in_fountain(u, upos)
		local fpos = H.fountain_pos(u)
		return NPC.HasModifier(u, "modifier_fountain_aura_buff")
			and fpos ~= nil and H.dist2d_xy(upos.x, upos.y, fpos.x, fpos.y) <= 1200
	end
	local function sustain_unit(u, is_cl)
		if not u or not Entity.IsAlive(u) then return false end
		if H.is_unit_channelling(u) or NPC.HasModifier(u, "modifier_teleporting") then return false end
		if H.has_invis_or_fade(u, now, is_cl) then return false end
		local upos = H.get_pos(u)
		if not upos then return false end
		if unit_in_fountain(u, upos) then return false end
		if H.count_enemies_near(upos.x, upos.y, 950) > 0 then return false end
		if H.get_incoming_dmg(u, 1.0, now) > 0 then return false end
		local hp_pct = (Entity.GetHealth(u) or 0) / math.max(1, Entity.GetMaxHealth(u) or 1)
		local mp_pct = (NPC.GetMana(u) or 0) / math.max(1, NPC.GetMaxMana(u) or 1)
		local it
		if hp_pct <= 0.80 and not NPC.HasModifier(u, "modifier_item_polliwog_charm_buff") then
			it = NPC.GetItem(u, "item_polliwog_charm", true)
			if H.is_item_ready(u, it, now) and H.cast_target(u, it, u, now, "n_heal") then
				return true
			end
		end
		if mp_pct <= 0.65 and not NPC.HasModifier(u, "modifier_item_mana_draught_regen") then
			it = NPC.GetItem(u, "item_mana_draught", true)
			if H.is_item_ready(u, it, now) and H.cast_target(u, it, u, now, "n_mana") then
				return true
			end
		end
		if hp_pct <= 0.58 and (not NPC.IsRunning(u)) then
			it = NPC.GetItem(u, "item_seeds_of_serenity", true)
			if H.is_item_ready(u, it, now) and H.cast_pos(u, it, upos, now, "n_heal", nil) then
				return true
			end
		end
		if (not in_combo) and H.try_stonefeather_toggle(u, "feathers", now) then
			return true
		end
		return false
	end

	if (not in_combo) and (main_quiet ~= false) then
		sustain_unit(me, false)
	end
	if clone and Entity.IsAlive(clone) and now >= (state.clone_manual_until or 0) and state.clone_mode_str ~= "RETREAT" then
		if sustain_unit(clone, true) then
			return true
		end
		if me and Entity.IsAlive(me)
			and (not H.is_unit_channelling(clone))
			and (not NPC.HasModifier(clone, "modifier_teleporting"))
			and (not H.has_invis_or_fade(clone, now, true))
			and (not H.has_invis_or_fade(me, now, false))
		then
			local mpos = H.get_pos(me)
			local cpos = H.get_pos(clone)
			if mpos and cpos and (not unit_in_fountain(me, mpos))
				and H.count_enemies_near(mpos.x, mpos.y, 950) == 0
				and H.get_incoming_dmg(me, 1.0, now) <= 0
			then
				local d_mc = H.dist2d(mpos, cpos)
				local m_hp_pct = (Entity.GetHealth(me) or 0) / math.max(1, Entity.GetMaxHealth(me) or 1)
				local m_mp_pct = (NPC.GetMana(me) or 0) / math.max(1, NPC.GetMaxMana(me) or 1)
				if m_hp_pct <= 0.80 and not NPC.HasModifier(me, "modifier_item_polliwog_charm_buff") then
					local pc = NPC.GetItem(clone, "item_polliwog_charm", true)
					if H.is_item_ready(clone, pc, now) and d_mc <= H.ability_range(clone, pc, 1000)
						and H.cast_target(clone, pc, me, now, "n_heal")
					then
						return true
					end
				end
				if m_mp_pct <= 0.65 and not NPC.HasModifier(me, "modifier_item_mana_draught_regen") then
					local md = NPC.GetItem(clone, "item_mana_draught", true)
					if H.is_item_ready(clone, md, now) and d_mc <= H.ability_range(clone, md, 650)
						and H.cast_target(clone, md, me, now, "n_mana")
					then
						return true
					end
				end
			end
		end
	end
	return false
end

function H.try_smart_saves(u, e, now)
	local upos = H.get_pos(u)
	if not upos then return false end
	local hp = Entity.GetHealth(u) or 0
	local max_hp = math.max(1, Entity.GetMaxHealth(u) or 1)
	local hp_pct = hp / max_hp
	local rooted = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_ROOTED)
	local silenced = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_SILENCED)
	local disarmed = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DISARMED)
	local debuffed = rooted or silenced or disarmed

	if debuffed then
		local uidx = Entity.GetIndex(u)
		local disp_cd = state.combat.dispel_cd[uidx] or 0
		if now >= disp_cd then
			local mm = ui.manta_mode and ui.manta_mode:Get() or 0
			if mm ~= 3 and ui.use_items:Get("item_manta") then
				local manta = H.find_item(u, "item_manta")
				if H.is_item_ready(u, manta, now) then
					if H.cast_no_target(u, manta, now, "manta_disp", nil) then
						state.combat.dispel_cd[uidx] = now + 0.45
						H.log_dbg("Manta dispel before BKB")
						return true
					end
				end
			end
			if ui.use_items:Get("item_disperser") then
				local disp = H.find_item(u, "item_disperser")
				if H.is_item_ready(u, disp, now) then
					if H.cast_target(u, disp, u, now, "disp_self") then
						state.combat.dispel_cd[uidx] = now + 0.45
						H.log_dbg("Disperser self-cleanse before BKB")
						return true
					end
				end
			end
			if ui.use_items:Get("item_lotus_orb") then
				local lot = H.find_item(u, "item_lotus_orb")
				if H.is_item_ready(u, lot, now) then
					if H.cast_target(u, lot, u, now, "lotus_self") then
						state.combat.dispel_cd[uidx] = now + 0.45
						return true
					end
				end
			end
		end
	end

	if hp_pct <= 0.45 and e and (not disarmed) and (not e.ethereal) and (not e.invuln) and (not H.bm_blocks_attack(u, e, now)) and ui.use_items:Get("item_satanic") then
		local sat = H.find_item(u, "item_satanic")
		if H.is_item_ready(u, sat, now) and H.dist2d_xy(upos.x, upos.y, e.x, e.y) <= H.attack_range(u) + 80 then
			if H.cast_no_target(u, sat, now, "satanic", nil) then return true end
		end
	end

	if ui.use_items:Get("item_black_king_bar") and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE) then
		local bkb = H.find_item(u, "item_black_king_bar")
		if H.is_item_ready(u, bkb) then
			local min_e = ui.bkb_enemies and ui.bkb_enemies:Get() or 2
			local near = H.count_enemies_near(upos.x, upos.y, 760)
			local emerg = (hp_pct <= 0.40 and near >= 1)
			local off_ok = (min_e > 0 and near >= min_e)
			if emerg or off_ok then
				if H.cast_no_target(u, bkb, now, "bkb", nil) then
					H.log_dbg("BKB activated near=" .. tostring(near))
					return true
				end
			end
		end
	end

	if H.try_neutral_save(u, e, now, hp_pct, debuffed) then
		return true
	end

	return false
end

function H.try_linken_break(u, e, now)
	if not e or not e.linken or e.invuln then return false end
	if ui.respect_lotus:Get() and (e.lotus or e.counterspell or e.mirror) then
		H.trace_decision(u, "linken", e.ent, "SKIP", e.mirror and "mirror" or "lotus", now)
		return false
	end
	local cb = state.combat
	if cb.linken_reserve_target == e.ent and now < (cb.linken_reserve_until or 0) then
		return false
	end
	local upos = H.get_pos(u)
	if not upos then return false end
	local dist = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
	local bkb_on = ui.respect_bkb:Get() and (e.debuff_immune or e.magic_immune)
	if (not bkb_on) and ui.use_neutrals and ui.use_neutrals:Get() then
		local poppers = {
			{ "item_psychic_headband", 650 },
			{ "item_brick", 600 },
			{ "item_crippling_crossbow", 700 },
		}
		for i = 1, #poppers do
			local pnm = poppers[i][1]
			if not (pnm == "item_psychic_headband" and e.allied_big_cc) then
				local pit = NPC.GetItem(u, pnm, true)
				if H.is_item_ready(u, pit, now) and dist <= H.ability_range(u, pit, poppers[i][2]) then
					if H.cast_target(u, pit, e.ent, now, "linken") then
						cb.linken_reserve_target = e.ent
						cb.linken_reserve_until = now + math.max(0.35, H.impact_time(u, pit, pnm, e) + 0.12)
						cb.linken_reserve_seq = H.order_slot(u).last_seq or 0
						H.trace_decision(u, "linken", e.ent, "CAST", pnm, now)
						return true
					end
				end
			end
		end
	end
	local list = ui.linken_pop and ui.linken_pop:ListEnabled() or {}
	for i = 1, #list do
		local nm = list[i]
		local pierces = (nm == "item_nullifier")
		local disrupts_cc = (nm == "item_cyclone" or nm == "item_wind_waker" or nm == "item_force_staff" or nm == "item_hurricane_pike")
		if (not bkb_on or pierces) and (not (e.allied_big_cc and disrupts_cc)) then
			if nm == "arc_warden_flux" then
				local ab = NPC.GetAbility(u, "arc_warden_flux")
				if H.is_ability_ready(u, ab, now) and dist <= H.flux_range(u, ab) then
					if H.cast_target(u, ab, e.ent, now, "linken") then
						cb.linken_reserve_target = e.ent
						cb.linken_reserve_until = now + math.max(0.35, H.impact_time(u, ab, nm, e) + 0.12)
						cb.linken_reserve_seq = H.order_slot(u).last_seq or 0
						H.trace_decision(u, "linken", e.ent, "CAST", nm, now)
						return true
					end
				end
			else
				local it = H.find_item(u, nm)
				local cr = (nm == "item_hurricane_pike") and (425 + (NPC.GetCastRangeBonus(u) or 0)) or H.ability_range(u, it, 800)
				if H.is_item_ready(u, it, now) and dist <= cr then
					if H.cast_target(u, it, e.ent, now, "linken") then
						cb.linken_reserve_target = e.ent
						cb.linken_reserve_until = now + math.max(0.35, H.impact_time(u, it, nm, e) + 0.12)
						cb.linken_reserve_seq = H.order_slot(u).last_seq or 0
						H.trace_decision(u, "linken", e.ent, "CAST", nm, now)
						return true
					end
				end
			end
		end
	end
	return false
end

function H.try_blink_gapclose(u, e, now, is_clone, partner)
	if not ui.use_items:Get("item_blink") then return false end
	local bmode = ui.blink_mode and ui.blink_mode:Get() or 0
	if bmode == 3 then return false end
	if bmode == 2 and not is_clone then return false end
	local blink = H.find_item(u, "item_blink")
	if not H.is_item_ready(u, blink, now) then return false end
	local upos = H.get_pos(u)
	if not upos then return false end
	local atk_r = H.attack_range(u)
	local dist = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
	if dist <= atk_r + 160 then return false end
	local cr = H.ability_range(u, blink, 1200)
	if cr <= 0 then cr = 1200 end
	local ult = (not is_clone) and (not (partner and Entity.IsAlive(partner))) and NPC.GetAbility(u, "arc_warden_tempest_double") or nil
	local relay_ready = (ui.blink_td_relay and ui.blink_td_relay:Get()) and ult and H.is_ability_ready(u, ult, now) and ui.abilities_main:Get("arc_warden_tempest_double")
	local max_reach = relay_ready and (cr + 700 + atk_r * 0.80) or (cr + atk_r * 0.90)
	if dist > max_reach then return false end
	local desired = (bmode == 1) and (atk_r * 0.78) or (atk_r * 0.85)
	local dx, dy = e.x - upos.x, e.y - upos.y
	local step = math.min(cr - 25, math.max(300, dist - desired))
	if relay_ready and dist > cr + atk_r * 0.55 then
		step = cr - 20
	end
	local bx = upos.x + (dx / dist) * step
	local by = upos.y + (dy / dist) * step
	local wx, wy = H.nearest_walkable_pos(bx, by, 140)
	if not wx or H.dist2d_xy(upos.x, upos.y, wx, wy) > cr then
		H.trace_decision(u, "blink", e.ent, "SKIP", "unwalkable", now)
		return false
	end
	if bmode == 0 and (e.hp_pct or 1) > 0.35 then
		local enemies_at_land = H.count_enemies_near(wx, wy, 650)
		if enemies_at_land >= 3 then
			H.trace_decision(u, "blink", e.ent, "SKIP", "crowded", now)
			return false
		end
		if Towers and type(Towers.GetAll) == "function" then
			local my_team = Entity.GetTeamNum(u)
			local towers = Towers.GetAll()
			for i = 1, #towers do
				local t = towers[i]
				if t and Entity.IsAlive(t) and Entity.GetTeamNum(t) ~= my_team then
					local tx, ty = Entity.GetAbsOriginXYZ(t)
					if H.dist2d_xy(wx, wy, tx, ty) <= 840 then
						H.trace_decision(u, "blink", e.ent, "SKIP", "enemy_tower", now)
						return false
					end
				end
			end
		end
	end
	if H.cast_pos(u, blink, H.ground_pos(wx, wy), now, "blink", e.ent) then
		H.trace_decision(u, "blink", e.ent, "CAST", "gapclose", now)
		return true
	end
	return false
end

function H.impact_time(u, ab, name, e)
	local cp = ab and math.max(0, Ability.GetCastPoint(ab) or 0) or 0
	local turn = e and math.min(0.25, NPC.GetTimeToFacePosition(u, H.ground_pos(e.x, e.y)) or 0) or 0
	local dly = math.min(0.32, H.ping_out() + turn) + cp
	if (name == "item_rod_of_atos" or name == "item_nullifier" or name == "item_ethereal_blade" or name == "item_brick" or name == "item_crippling_crossbow") and e then
		local upos = H.get_pos(u)
		local dist = upos and H.dist2d_xy(upos.x, upos.y, e.x, e.y) or 600
		local def_spd = (name == "item_nullifier") and 1800 or ((name == "item_ethereal_blade" or name == "item_brick" or name == "item_crippling_crossbow") and 1400 or 1500)
		local spd = (name == "item_rod_of_atos" or name == "item_brick" or name == "item_crippling_crossbow") and H.ability_sv(ab, "projectile_speed", def_spd) or def_spd
		dly = dly + dist / math.max(300, spd)
	elseif name == "item_gungir" then
		dly = dly + H.ability_sv(ab, "impact_delay", 0.30)
	end
	return dly
end

function H.is_landing_safe(u, x, y, ignore_ent)
	if not H.is_walkable(x, y) then return false end
	local my_team = Entity.GetTeamNum(u)
	if Towers and type(Towers.GetAll) == "function" then
		local towers = Towers.GetAll()
		for i = 1, #towers do
			local t = towers[i]
			if t and Entity.IsAlive(t) and Entity.GetTeamNum(t) ~= my_team then
				local tx, ty = Entity.GetAbsOriginXYZ(t)
				if H.dist2d_xy(x, y, tx, ty) <= 840 then
					return false
				end
			end
		end
	end
	local elist = state.enemy_list
	for i = 1, #elist do
		local en = elist[i]
		if en.ent ~= ignore_ent and H.dist2d_xy(x, y, en.x, en.y) < 420 then
			return false
		end
	end
	return true
end

function H.try_pike_combat(u, e, now)
	if not ui.use_items:Get("item_hurricane_pike") then return false end
	if now < (state.combat.dfield.protect_until or 0) then return false end
	local pmode = ui.pike_mode and ui.pike_mode:Get() or 0
	if pmode == 2 or e.allied_big_cc then return false end
	if (e.cc_rem or 0) > 0.45 then return false end
	local pike = H.find_item(u, "item_hurricane_pike")
	if not H.is_item_ready(u, pike) then return false end
	local upos = H.get_pos(u)
	if not upos then return false end
	local dist = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
	local cr = 425 + (NPC.GetCastRangeBonus(u) or 0)
	if dist > cr then return false end
	if not H.can_target_spell(e, false, true, false) then return false end
	if e.linken then return false end
	local fields = H.active_fields_list(now)
	for fi = 1, #fields do
		local f = fields[fi]
		local fr = f.r or 300
		if (f.die_time or 0) > now + 0.5
			and H.dist2d_xy(upos.x, upos.y, f.x, f.y) <= fr - 10
			and H.dist2d_xy(e.x, e.y, f.x, f.y) > fr + 15
		then
			return false
		end
	end
	local hp_pct = (Entity.GetHealth(u) or 0) / math.max(1, Entity.GetMaxHealth(u) or 1)
	local need_save = (e.is_melee and dist <= 220) or (hp_pct < 0.35 and dist <= 265)
	if pmode == 1 and not need_save then return false end
	if not need_save and pmode == 0 and (not e.is_melee or dist > 235) then return false end
	local dx, dy = upos.x - e.x, upos.y - e.y
	local dl = math.max(1, dist)
	local land_x = upos.x + (dx / dl) * 425
	local land_y = upos.y + (dy / dl) * 425
	if not H.is_landing_safe(u, land_x, land_y, e.ent) then return false end
	if H.cast_target(u, pike, e.ent, now, "pike") then
		state.combat.pike_volley_until[Entity.GetIndex(u)] = now + 0.65
		return true
	end
	return false
end

function H.enemy_has_ready_dispel(e)
	if not e or not e.ent then return false end
	local mp = NPC.GetMana(e.ent) or 0
	local items = { "item_manta", "item_black_king_bar", "item_lotus_orb", "item_disperser", "item_cyclone", "item_wind_waker" }
	for i = 1, #items do
		local it = H.find_item(e.ent, items[i])
		if it and Entity.IsAbility(it) then
			local en_ok = (not (Item and type(Item.IsItemEnabled) == "function")) or Item.IsItemEnabled(it)
			if en_ok and (Ability.GetCooldown(it) or 0) <= 0.25 and Ability.IsCastable(it, mp) then
				return true
			end
		end
	end
	return false
end

function H.enemy_evasion(e)
	if not e or not e.ent then return 0 end
	local prop = 0
	if NPC.GetModifierProperty and Enum.ModifierFunction and Enum.ModifierFunction.MODIFIER_PROPERTY_EVASION_CONSTANT then
		prop = NPC.GetModifierProperty(e.ent, Enum.ModifierFunction.MODIFIER_PROPERTY_EVASION_CONSTANT) or 0
	end
	if prop >= 10 then
		return math.min(100, prop)
	end
	if NPC.HasModifier(e.ent, "modifier_windrunner_windrun")
		or NPC.HasModifier(e.ent, "modifier_arc_warden_magnetic_field_evasion")
	then
		return 100
	end
	if NPC.HasModifier(e.ent, "modifier_phantom_assassin_blur_active") then
		return 50
	end
	if H.find_item(e.ent, "item_butterfly") then
		return 35
	end
	if H.find_item(e.ent, "item_radiance") then
		return 15
	end
	return math.max(0, math.min(100, prop))
end

function H.should_cast_bloodthorn(u, partner, e, now, is_clone)
	local bt_mode = ui.bt_hex_mode and ui.bt_hex_mode:Get() or 0
	if bt_mode == 5 then return false end
	if ui.bt_skip_dying and ui.bt_skip_dying:Get() then
		if H.get_incoming_dmg(e.ent, 0.75, now) >= (e.hp or 9999) * 1.08 then
			H.trace_decision(u, "bt", e.ent, "SKIP", "dying", now)
			return false
		end
	end
	local cb = state.combat
	local hex_active = (e.cc_rem or 0) > 0.30 or (cb.cc_reserve_target == e.ent and now < (cb.cc_reserve_until or 0))
	local is_tf = H.count_enemies_near(e.x, e.y, 1100, false, true) >= 2
	local eff_mode = bt_mode
	if is_tf then
		local tf = ui.bt_teamfight and ui.bt_teamfight:Get() or 0
		if tf == 2 and hex_active then
			H.trace_decision(u, "bt", e.ent, "SKIP", "tf_save", now)
			return false
		end
		if tf == 1 then
			eff_mode = 0
		end
	end
	if eff_mode == 4 then
		return true
	end
	if eff_mode == 0 then
		if hex_active then
			H.trace_decision(u, "bt", e.ent, "SKIP", "hex_chain", now)
			return false
		end
		if ui.bt_check_dispel and ui.bt_check_dispel:Get() and H.enemy_has_ready_dispel(e) then
			local uhex = (ui.use_items and ui.use_items:Get("item_sheepstick")) and H.find_item(u, "item_sheepstick") or nil
			local upos = H.get_pos(u)
			if uhex and upos and H.is_item_ready(u, uhex, now)
				and H.dist2d_xy(upos.x, upos.y, e.x, e.y) <= H.ability_range(u, uhex, 800)
			then
				H.trace_decision(u, "bt", e.ent, "SKIP", "wait_hex_dispel", now)
				return false
			end
			if partner and Entity.IsAlive(partner) then
				local phex = (ui.use_items and ui.use_items:Get("item_sheepstick")) and H.find_item(partner, "item_sheepstick") or nil
				local ppos = H.get_pos(partner)
				if phex and ppos and H.is_item_ready(partner, phex, now)
					and H.dist2d_xy(ppos.x, ppos.y, e.x, e.y) <= H.ability_range(partner, phex, 800)
				then
					H.trace_decision(u, "bt", e.ent, "SKIP", "wait_hex_dispel", now)
					return false
				end
			end
		end
		return true
	end
	if not hex_active then
		return true
	end
	local win = math.min(3.0, math.max(0.9, (e.cc_rem or 0)))
	local armor_m = math.max(0.15, NPC.GetArmorDamageMultiplier(e.ent) or 0.7)
	local mag_m = math.max(0.1, NPC.GetMagicalArmorDamageMultiplier(e.ent) or 0.75)
	local ev = math.min(95, H.enemy_evasion(e)) / 100
	local spa = math.max(0.18, NPC.GetSecondsPerAttack(u, false) or 0.65)
	local hits = math.max(1, win / spa)
	local ev_u = H.find_item(u, "item_monkey_king_bar") and (ev * 0.2) or ev
	local raw_u = hits * math.max(40, NPC.GetTrueDamage(u) or 60) * armor_m
	local base_dmg = raw_u * (1 - ev_u)
	local bt_raw = raw_u + hits * 50 * mag_m
	if partner and Entity.IsAlive(partner) then
		local ppos = H.get_pos(partner)
		if ppos and H.dist2d_xy(ppos.x, ppos.y, e.x, e.y) <= H.attack_range(partner) + 120 then
			local p_spa = math.max(0.18, NPC.GetSecondsPerAttack(partner, false) or 0.65)
			local p_hits = math.max(1, win / p_spa)
			local ev_p = H.find_item(partner, "item_monkey_king_bar") and (ev * 0.2) or ev
			local raw_p = p_hits * math.max(40, NPC.GetTrueDamage(partner) or 60) * armor_m
			base_dmg = base_dmg + raw_p * (1 - ev_p)
			bt_raw = bt_raw + raw_p + p_hits * 50 * mag_m
		end
	end
	local bt_full = bt_raw * 1.30
	local gain = bt_full - base_dmg
	local ehp = e.hp or 9999
	local min_gain = ui.bt_min_gain and ui.bt_min_gain:Get() or 120
	local is_lethal = (base_dmg < ehp) and (bt_full >= ehp * 1.15)
	local is_ev = (ev >= 0.20) and (gain >= min_gain)
	if eff_mode == 1 then
		if not is_lethal then H.trace_decision(u, "bt", e.ent, "SKIP", "not_lethal", now) end
		return is_lethal
	elseif eff_mode == 2 then
		if not is_ev then H.trace_decision(u, "bt", e.ent, "SKIP", "low_ev_gain", now) end
		return is_ev
	elseif eff_mode == 3 then
		local ok = is_lethal or is_ev
		if not ok then H.trace_decision(u, "bt", e.ent, "SKIP", "adapt_skip", now) end
		return ok
	end
	return false
end

function H.solve_gleipnir_cluster(u, it, e, imp_t)
	local upos = H.get_pos(u)
	local t_pred = math.min(0.4, imp_t or 0.35)
	local px0 = e.x + (e.vx or 0) * t_pred
	local py0 = e.y + (e.vy or 0) * t_pred
	if not upos then return px0, py0 end
	local rad = H.ability_sv(it, "radius", 340) + H.unit_aoe_bonus(u)
	local cr = H.ability_range(u, it, 1100)
	local hit_r = math.max(80, rad - 15)
	local pts = { { x = px0, y = py0 } }
	local elist = state.enemy_list
	for i = 1, #elist do
		if #pts >= 5 then break end
		local en = elist[i]
		if en and en.ent and en.ent ~= e.ent and en.visible and (not en.is_summon) and (not en.invuln)
			and (not (ui.respect_bkb:Get() and (en.debuff_immune or en.magic_immune)))
		then
			local ex = en.x + (en.vx or 0) * t_pred
			local ey = en.y + (en.vy or 0) * t_pred
			if H.dist2d_xy(px0, py0, ex, ey) <= rad * 2.1 then
				pts[#pts + 1] = { x = ex, y = ey }
			end
		end
	end
	if #pts <= 1 then return px0, py0 end
	local cands = { { x = px0, y = py0 } }
	for i = 1, #pts do
		for j = i + 1, #pts do
			local ax, ay = pts[i].x, pts[i].y
			local bx, by = pts[j].x, pts[j].y
			cands[#cands + 1] = { x = (ax + bx) * 0.5, y = (ay + by) * 0.5 }
		end
	end
	local ir = math.max(60, rad - 18)
	for i = 2, #pts do
		local sx, sy = pts[i].x, pts[i].y
		local dx, dy = sx - px0, sy - py0
		local d = math.sqrt(dx * dx + dy * dy)
		if d > 1 and d <= ir * 2 then
			local mx, my = (px0 + sx) * 0.5, (py0 + sy) * 0.5
			local h = math.sqrt(math.max(0, ir * ir - (d * 0.5) * (d * 0.5)))
			local nx, ny = -dy / d, dx / d
			cands[#cands + 1] = { x = mx + nx * h, y = my + ny * h }
			cands[#cands + 1] = { x = mx - nx * h, y = my - ny * h }
		end
	end
	local best_x, best_y, best_hits, best_d = px0, py0, 0, 1e9
	for i = 1, #cands do
		local cx, cy = cands[i].x, cands[i].y
		if H.dist2d_xy(upos.x, upos.y, cx, cy) <= cr then
			local d0 = H.dist2d_xy(cx, cy, px0, py0)
			if d0 <= hit_r then
				local hits = 0
				for j = 1, #pts do
					if H.dist2d_xy(cx, cy, pts[j].x, pts[j].y) <= hit_r then
						hits = hits + 1
					end
				end
				if hits > best_hits or (hits == best_hits and d0 < best_d) then
					best_hits = hits
					best_d = d0
					best_x = cx
					best_y = cy
				end
			end
		end
	end
	if best_hits == 0 and H.dist2d_xy(upos.x, upos.y, px0, py0) > cr then
		local dx, dy = px0 - upos.x, py0 - upos.y
		local d = math.max(1, math.sqrt(dx * dx + dy * dy))
		local step = math.max(0, cr - 10)
		local cx, cy = upos.x + (dx / d) * step, upos.y + (dy / d) * step
		if H.dist2d_xy(cx, cy, px0, py0) <= hit_r then
			return cx, cy
		end
	end
	return best_x, best_y
end

function H.try_item_by_name(u, name, e, now, hold_only, is_clone, partner)
	local is_hold = (name == "item_sheepstick" or name == "item_bloodthorn" or name == "item_orchid" or name == "item_rod_of_atos" or name == "item_gungir" or name == "item_abyssal_blade" or name == "item_nullifier")
	if hold_only and not is_hold then return false end

	local cb = state.combat
	local upos = H.get_pos(u)
	if not upos then return false end
	local dist = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
	local it = H.find_item(u, name)
	if not H.is_item_ready(u, it, now) then return false end

	local imp_t = is_hold and H.impact_time(u, it, name, e) or 0.15
	local cc_thresh = math.max(0.18, imp_t + 0.04)
	local ch_override = e.channeling and (name == "item_sheepstick" or name == "item_abyssal_blade" or name == "item_bloodthorn" or name == "item_orchid")
	local cc_res = (cb.cc_reserve_target == e.ent and now < (cb.cc_reserve_until or 0))
	local sil_res = (cb.sil_reserve_target == e.ent and now < (cb.sil_reserve_until or 0))
	local cc_busy = ui.cc_chain:Get() and (cc_res or ((not ch_override) and (e.cc_rem or 0) > cc_thresh))
	local sil_busy = ui.cc_chain:Get() and (sil_res or ((not ch_override) and (e.sil_rem or 0) > 0.30))
	local ext_ok = (ui.bt_extend_sil == nil) or ui.bt_extend_sil:Get()
	local bt_relay = ext_ok and (cb.bt_relay_target == e.ent and now < (cb.bt_relay_until or 0)) and (e.sil_rem or 0) <= 0.25 and (not sil_res)

	if name == "item_sheepstick" then
		if cc_busy or e.linken then return false end
		if not H.can_target_spell(e, false, true, false) then return false end
		if dist <= H.ability_range(u, it, 800) then
			if H.cast_target(u, it, e.ent, now, "cc") then
				cb.cc_reserve_target = e.ent
				cb.cc_reserve_until = now + math.max(0.38, imp_t + 0.16)
				cb.cc_reserve_seq = H.order_slot(u).last_seq or 0
				return true
			end
		end
	elseif name == "item_abyssal_blade" then
		if cc_busy or e.linken then return false end
		if not H.can_target_spell(e, true, true, false) then return false end
		if dist <= H.ability_range(u, it, 150) then
			if H.cast_target(u, it, e.ent, now, "cc") then
				cb.cc_reserve_target = e.ent
				cb.cc_reserve_until = now + math.max(0.38, imp_t + 0.16)
				cb.cc_reserve_seq = H.order_slot(u).last_seq or 0
				return true
			end
		end
	elseif name == "item_rod_of_atos" then
		if cc_busy or e.linken then return false end
		if not H.can_target_spell(e, false, true, false) then return false end
		if dist <= H.ability_range(u, it, 1150) then
			if H.cast_target(u, it, e.ent, now, "cc") then
				cb.cc_reserve_target = e.ent
				cb.cc_reserve_until = now + math.max(0.42, imp_t + 0.18)
				cb.cc_reserve_seq = H.order_slot(u).last_seq or 0
				return true
			end
		end
	elseif name == "item_gungir" then
		if cc_busy then return false end
		if not H.can_target_spell(e, false, false, false) then return false end
		if dist <= H.ability_range(u, it, 1100) then
			local px, py
			if ui.cluster_gleipnir and ui.cluster_gleipnir:Get() then
				px, py = H.solve_gleipnir_cluster(u, it, e, imp_t)
			else
				px = e.x + (e.vx or 0) * math.min(0.4, imp_t)
				py = e.y + (e.vy or 0) * math.min(0.4, imp_t)
			end
			if H.cast_pos(u, it, H.ground_pos(px, py), now, "cc", e.ent) then
				cb.cc_reserve_target = e.ent
				cb.cc_reserve_until = now + math.max(0.45, imp_t + 0.18)
				cb.cc_reserve_seq = H.order_slot(u).last_seq or 0
				return true
			end
		end
	elseif name == "item_bloodthorn" or name == "item_orchid" then
		if name == "item_bloodthorn" and (ui.bt_hex_mode and ui.bt_hex_mode:Get() or 0) == 5 then
			return false
		end
		if (sil_busy and not bt_relay) or e.linken then return false end
		if not H.can_target_spell(e, false, true, false) then return false end
		if name == "item_bloodthorn" and (not bt_relay) and (not H.should_cast_bloodthorn(u, partner, e, now, is_clone)) then
			return false
		end
		if name == "item_bloodthorn" and bt_relay and ui.bt_skip_dying and ui.bt_skip_dying:Get()
			and H.get_incoming_dmg(e.ent, 0.75, now) >= (e.hp or 9999) * 1.08
		then
			return false
		end
		if dist <= H.ability_range(u, it, 900) then
			if H.cast_target(u, it, e.ent, now, "sil") then
				cb.sil_reserve_target = e.ent
				cb.sil_reserve_until = now + 0.40
				cb.sil_reserve_seq = H.order_slot(u).last_seq or 0
				cb.bt_relay_until = 0
				return true
			end
		end
	elseif name == "item_nullifier" then
		if e.linken then return false end
		if not H.can_target_spell(e, true, true, false) then return false end
		if dist <= H.ability_range(u, it, 900) and not NPC.HasModifier(e.ent, "modifier_item_nullifier_mute") then
			return H.cast_target(u, it, e.ent, now, "nullifier")
		end
	elseif name == "item_ethereal_blade" then
		if e.linken or e.has_eblade then return false end
		local int_v = (Entity.IsHero(u) and Hero.GetIntellectTotal) and (Hero.GetIntellectTotal(u) or 100) or 100
		local eb_dmg = (H.ability_sv(it, "blast_damage_base", 50) + int_v * 1.5) * H.unit_spell_amp(u)
		local eb_eff = eb_dmg * (NPC.GetMagicalArmorDamageMultiplier(e.ent) or 0.75)
		if not H.can_target_spell(e, false, true, true, u, eb_dmg, now, eb_eff) then return false end
		if dist <= H.ability_range(u, it, 800) then
			if H.cast_target(u, it, e.ent, now, "eblade") then
				cb.eblade_target = e.ent
				cb.eblade_land_at = now + (dist / 1400) + 0.08
				return true
			end
		end
	elseif name == "item_dagon_5" then
		if e.linken then return false end
		local dag_dmg = H.ability_sv(it, "damage", 400) * H.unit_spell_amp(u)
		local dag_eff = dag_dmg * (NPC.GetMagicalArmorDamageMultiplier(e.ent) or 0.75)
		if not H.can_target_spell(e, false, true, true, u, dag_dmg, now, dag_eff) then return false end
		if ui.eblade_sync:Get() and cb.eblade_target == e.ent and now < (cb.eblade_land_at or 0) and not e.has_eblade then
			return false
		end
		if dist <= H.ability_range(u, it, 800) then
			return H.cast_target(u, it, e.ent, now, "dagon")
		end
	elseif name == "item_shivas_guard" then
		local sh_dmg = H.ability_sv(it, "blast_damage", 200) * H.unit_spell_amp(u)
		local sh_eff = sh_dmg * (NPC.GetMagicalArmorDamageMultiplier(e.ent) or 0.75)
		if not H.can_target_spell(e, false, false, true, u, sh_dmg, now, sh_eff) then return false end
		if ui.eblade_sync:Get() and cb.eblade_target == e.ent and now < (cb.eblade_land_at or 0) and not e.has_eblade then
			return false
		end
		if dist <= 860 then
			return H.cast_no_target(u, it, now, "shiva", e.ent)
		end
	elseif name == "item_diffusal_blade" or name == "item_disperser" then
		if e.linken then return false end
		if not H.can_target_spell(e, false, true, false) then return false end
		if dist <= H.ability_range(u, it, 600) and not NPC.HasModifier(e.ent, "modifier_item_diffusal_blade_slow") then
			return H.cast_target(u, it, e.ent, now, "diffusal")
		end
	elseif name == "item_harpoon" then
		if e.linken or e.allied_big_cc then return false end
		if not H.can_target_spell(e, false, true, false) then return false end
		if dist <= H.ability_range(u, it, 700) and dist >= 320 then
			return H.cast_target(u, it, e.ent, now, "harpoon")
		end
	elseif name == "item_mjollnir" then
		if dist <= H.attack_range(u) + 250 and not NPC.HasModifier(u, "modifier_item_mjollnir_static") then
			return H.cast_target(u, it, u, now, "mjollnir")
		end
	elseif name == "item_manta" then
		local mm = ui.manta_mode and ui.manta_mode:Get() or 0
		if (not is_clone) and ui.manta_main and not ui.manta_main:Get() then
			return false
		end
		if (mm == 0 or mm == 2) and dist <= H.attack_range(u) + 120 then
			local uidx = Entity.GetIndex(u)
			local w_ab = NPC.GetAbility(u, "arc_warden_magnetic_field")
			if ui.manta_in_field and ui.manta_in_field:Get()
				and ui.abilities_main:Get("arc_warden_magnetic_field")
				and H.is_ability_ready(u, w_ab, now)
			then
				local fields = H.active_fields_list(now)
				local covered = false
				for fi = 1, #fields do
					if H.dist2d_xy(upos.x, upos.y, fields[fi].x, fields[fi].y) <= (fields[fi].r or 300) then
						covered = true
						break
					end
				end
				if not covered then
					local ws = cb.manta_wait_since or {}
					cb.manta_wait_since = ws
					if not ws[uidx] then ws[uidx] = now end
					if (now - ws[uidx]) < 0.35 then
						return false
					end
				end
			end
			if cb.manta_wait_since then cb.manta_wait_since[uidx] = nil end
			return H.cast_no_target(u, it, now, "manta", e.ent)
		end
	elseif name == "item_solar_crest" then
		if dist <= H.attack_range(u) + 180 and not NPC.HasModifier(u, "modifier_item_solar_crest_armor_addition") then
			return H.cast_target(u, it, u, now, "solar")
		end
	elseif name == "item_mask_of_madness" then
		if H.bm_blocks_attack(u, e, now) then return false end
		local w_ab = NPC.GetAbility(u, "arc_warden_magnetic_field")
		local q_ab = NPC.GetAbility(u, "arc_warden_flux")
		if (not H.is_ability_ready(u, w_ab, now)) and (not H.is_ability_ready(u, q_ab, now)) and dist <= H.attack_range(u) then
			return H.cast_no_target(u, it, now, "mom", e.ent)
		end
	elseif name == "item_silver_edge" then
		if H.bm_blocks_attack(u, e, now) then return false end
		if (not e.ethereal) and (not e.invuln) and (not e.has_break)
			and dist <= H.attack_range(u) + 45
			and not NPC.HasModifier(u, "modifier_item_silver_edge_windwalk")
		then
			return H.cast_no_target(u, it, now, "sedge", e.ent)
		end
	elseif name == "item_lotus_orb" then
		if dist <= 900 and not NPC.HasModifier(u, "modifier_item_lotus_orb_active") then
			return H.cast_target(u, it, u, now, "lotus")
		end
	end
	return false
end

function H.is_flux_muted_target(e)
	if not e or not e.ent then return false end
	local tpos = H.ground_pos(e.x, e.y)
	local allies = NPCs.InRadius(tpos, 232, Entity.GetTeamNum(e.ent), Enum.TeamType.TEAM_FRIEND)
	for i = 1, #allies do
		local a = allies[i]
		if a and a ~= e.ent and Entity.IsAlive(a) and not Entity.IsDormant(a)
			and not NPC.IsStructure(a) and not NPC.IsCourier(a) and not NPC.IsWard(a)
			and not NPC.HasState(a, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
			and not NPC.HasState(a, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
		then
			return true
		end
	end
	return false
end

function H.tick_combat_unit(u, partner, e, now, is_clone)
	if not u or not Entity.IsAlive(u) or not e or not e.ent then return end
	local cast_busy = H.check_order_ack(u, now) or H.is_unit_in_cast_phase(u)
	local upos = H.get_pos(u)
	if not upos then return end
	local idx = Entity.GetIndex(u)
	local atk_r = H.attack_range(u)
	local dist = H.dist2d_xy(upos.x, upos.y, e.x, e.y)

	if now < (state.combat.invis_hold_until[idx] or 0)
		and NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_INVISIBLE)
		and not NPC.HasModifier(u, "modifier_item_silver_edge_windwalk")
	then
		H.trace_decision(u, "combat", e.ent, "SKIP", "invis_hold", now)
		return
	end

	if H.try_smart_saves(u, e, now) then return end
	if cast_busy then return end
	if H.try_aoe_danger_escape(u, now) then return end

	local bm_no_atk = H.bm_blocks_attack(u, e, now)
	if NPC.HasModifier(u, "modifier_item_silver_edge_windwalk") and dist <= atk_r + 45 then
		if not e.ethereal and not e.invuln and not bm_no_atk then
			H.attack_unit(u, e.ent, now)
			return
		end
	end

	local volley_active = (now < (state.combat.pike_volley_until[idx] or 0))
		or NPC.HasModifier(u, "modifier_item_hurricane_pike_range")

	if H.try_pike_combat(u, e, now) then return end
	if (not volley_active) and H.try_blink_gapclose(u, e, now, is_clone, partner) then return end

	if e.linken then
		if H.try_linken_break(u, e, now) then return end
	end

	local items_enabled = ui.use_items:ListEnabled()
	local ab_enabled = ui.abilities_main:ListEnabled()

	local cm = ui.combo_mode and ui.combo_mode:Get() or 0
	local burst_fast = (not state.bg_mode) and cm ~= 1 and ui.fast_orders and ui.fast_orders:Get()

	if ui.bt_reserve_hex and ui.bt_reserve_hex:Get() and partner and Entity.IsAlive(partner)
		and (e.cc_rem or 0) > 0.35 and H.count_enemies_near(e.x, e.y, 1100) >= 2
	then
		local hex_u = H.find_item(u, "item_sheepstick")
		local hex_p = H.find_item(partner, "item_sheepstick")
		if H.is_item_ready(u, hex_u, now) and H.is_item_ready(partner, hex_p, now) then
			local hr = H.ability_range(u, hex_u, 800)
			local elist = state.enemy_list
			for ei = 1, #elist do
				local oe = elist[ei]
				if oe and oe.ent and oe.ent ~= e.ent and oe.visible and (not oe.is_summon)
					and oe.channeling and (not oe.linken)
					and (oe.cc_rem or 0) <= 0.25
					and not (state.combat.cc_reserve_target == oe.ent and now < (state.combat.cc_reserve_until or 0))
					and H.dist2d_xy(e.x, e.y, oe.x, oe.y) <= 1100
					and H.dist2d_xy(upos.x, upos.y, oe.x, oe.y) <= hr
					and H.can_target_spell(oe, false, true, false)
				then
					if H.cast_target(u, hex_u, oe.ent, now, "cc_side") then
						state.combat.cc_reserve_target = oe.ent
						state.combat.cc_reserve_until = now + 0.45
						state.combat.cc_reserve_seq = H.order_slot(u).last_seq or 0
						H.trace_decision(u, "hex_side", oe.ent, "CAST", "reserve_interrupt", now)
						return
					end
				end
			end
		end
	end

	if ui.hold_first:Get() and (not e.debuff_immune) and (not e.linken) and (not e.invuln) then
		for i = 1, #items_enabled do
			local nm = items_enabled[i]
			if H.try_item_by_name(u, nm, e, now, true, is_clone, partner) then
				if not burst_fast then return end
			end
		end
	end

	for i = 1, #items_enabled do
		local nm = items_enabled[i]
		local it_chk = H.find_item(u, nm)
		if it_chk then
			local is_imm = H.is_immediate_ability(it_chk)
			local is_zcp = H.is_zero_cp_item(it_chk)
			if H.try_item_by_name(u, nm, e, now, false, is_clone, partner) then
				if nm == "item_silver_edge" then
					if dist <= atk_r + 50 and not bm_no_atk then
						H.attack_unit(u, e.ent, now)
						return
					end
				end
				if (not is_imm) and (not (burst_fast and is_zcp)) then
					return
				end
			end
		end
	end

	local defer_fs = (not is_clone) and ui.abilities_main:Get("arc_warden_tempest_double") and not (partner and Entity.IsAlive(partner))
	if H.try_neutral_combat(u, e, now, dist, atk_r, is_clone, defer_fs) then
		if not burst_fast then return end
	end

	local ult_has_entry = false
	for i = 1, #ab_enabled do
		if ab_enabled[i] == "arc_warden_tempest_double" then
			ult_has_entry = true
			break
		end
	end

	for i = 1, #ab_enabled do
		local ab_nm = ab_enabled[i]
		if ab_nm == "arc_warden_tempest_double" or ((not ult_has_entry) and i == 1 and ui.abilities_main:Get("arc_warden_tempest_double")) then
			if (not is_clone) and ui.abilities_main:Get("arc_warden_tempest_double") and not (partner and Entity.IsAlive(partner)) then
				local ult = NPC.GetAbility(u, "arc_warden_tempest_double")
				local blink_ok = ui.blink_td_relay and ui.blink_td_relay:Get()
					and ui.use_items:Get("item_blink") and ui.blink_mode:Get() ~= 3
					and H.is_item_ready(u, H.find_item(u, "item_blink"), now)
				local relay_ext = blink_ok and 2350 or 1650
				if H.is_ability_ready(u, ult, now) and dist <= relay_ext then
					local sp = H.solve_td_spawn_pos(u, e)
					if sp and H.cast_pos(u, ult, sp, now, "ult", e.ent) then
						return
					end
				end
			end
		end
		if ab_nm == "arc_warden_magnetic_field" then
			if H.try_single_field(u, partner, e, now) then
				return
			end
		elseif ab_nm == "arc_warden_flux" then
			local q = NPC.GetAbility(u, "arc_warden_flux")
			if H.is_ability_ready(u, q, now) and dist <= H.flux_range(u, q) and (not e.linken) then
				local flux_dps = H.ability_sv(q, "damage_per_second", 45) * (NPC.HasScepter(u) and 1.5 or 1.0)
				local flux_raw = flux_dps * math.min(4.0, H.ability_sv(q, "duration", 6)) * H.unit_spell_amp(u)
				local flux_eff = flux_raw * (NPC.GetMagicalArmorDamageMultiplier(e.ent) or 0.75)
				if H.can_target_spell(e, false, true, true, u, flux_raw, now, flux_eff) then
					local scep = NPC.HasScepter(u)
					local stack_scep = ui.flux_scep_stack and ui.flux_scep_stack:Get() == true
					local skip_muted = ui.flux_skip_muted and ui.flux_skip_muted:Get() and H.is_flux_muted_target(e)
					local sil_busy = ui.cc_chain:Get() and ((e.sil_rem or 0) > 0.30 or (state.combat.sil_reserve_target == e.ent and now < (state.combat.sil_reserve_until or 0)))
					local hold_for_sil = scep and (not stack_scep) and sil_busy
					if skip_muted then
						H.trace_decision(u, "flux", e.ent, "SKIP", "muted", now)
					elseif hold_for_sil then
						H.trace_decision(u, "flux", e.ent, "SKIP", "scep_sil_chain", now)
					else
						if H.cast_target(u, q, e.ent, now, scep and "sil" or "flux") then
							if scep then
								state.combat.sil_reserve_target = e.ent
								state.combat.sil_reserve_until = now + 0.62
								state.combat.sil_reserve_seq = H.order_slot(u).last_seq or 0
							end
							H.trace_decision(u, "flux", e.ent, "CAST", scep and (stack_scep and "scep_stack" or "scep_sil") or "dps", now)
							return
						end
					end
				end
			end
		elseif ab_nm == "arc_warden_spark_wraith" then
			if H.try_spark_wraith(u, e, now, is_clone) then
				return
			end
		end
	end

	if defer_fs and H.try_fallen_sky_combat(u, e, now, dist, is_clone) then
		return
	end

	local tpos = H.ground_pos(e.x, e.y)
	local stay_pos, in_bubble_mode, stay_urgent = H.bubble_stay_pos(u, tpos, atk_r, now, is_clone, false, e)
	local omni_emerg = (ui.dfield_omnislash and ui.dfield_omnislash:Get()) and (H.has_omnislash_or_duel(u) ~= nil)

	if stay_pos and omni_emerg then
		H.move_unit(u, stay_pos, now, false, 0.14)
		return
	end

	if e.invuln or e.ethereal then
		if stay_pos then
			H.move_unit(u, stay_pos, now, false, 0.18)
		elseif not in_bubble_mode and dist > atk_r * 0.82 then
			local dx, dy = upos.x - e.x, upos.y - e.y
			local dl = math.max(1, dist)
			H.move_unit(u, H.ground_pos(e.x + (dx / dl) * (atk_r * 0.78), e.y + (dy / dl) * (atk_r * 0.78)), now, false, 0.22)
		end
		return
	end

	if bm_no_atk then
		H.bm_hold_fire(u, e, now, stay_pos, in_bubble_mode, upos, atk_r, dist)
		H.trace_decision(u, "attack", e.ent, "SKIP", "blade_mail", now)
		return
	end

	if volley_active then
		H.attack_unit(u, e.ent, now)
		return
	end

	local a = state.atk[idx]
	local atk_cd_ready = (not a) or (now >= (a.next_ready_at or 0) - 0.05)
	local winding = H.is_winding_up(u, now)

	if dist <= atk_r + 18 then
		if atk_cd_ready or winding then
			H.attack_unit(u, e.ent, now)
			return
		end
		if stay_pos and stay_urgent then
			H.move_unit(u, stay_pos, now, false, 0.16)
			return
		end
		if in_bubble_mode or not ui.orbwalk:Get() then
			H.attack_unit(u, e.ent, now)
			return
		end
		local keep_d = atk_r * ((ui.keep_dist and ui.keep_dist:Get() or 78) * 0.01)
		local dx, dy = upos.x - e.x, upos.y - e.y
		local dl = math.max(1, dist)
		local mx, my = nil, nil
		if dist < keep_d - 60 then
			mx = upos.x + (dx / dl) * 145
			my = upos.y + (dy / dl) * 145
		elseif dist > keep_d + 80 then
			mx = upos.x - (dx / dl) * 145
			my = upos.y - (dy / dl) * 145
		end
		if mx then
			local wx, wy = H.nearest_walkable_pos(mx, my, 96)
			if wx then
				H.move_unit(u, H.ground_pos(wx, wy), now, false, 0.22)
			else
				H.attack_unit(u, e.ent, now)
			end
		else
			H.attack_unit(u, e.ent, now)
		end
	else
		if stay_pos and stay_urgent then
			H.move_unit(u, stay_pos, now, false, 0.16)
		else
			H.attack_unit(u, e.ent, now)
		end
	end
end

function H.get_illusion_owner(il, me, clone, now)
	local idx = Entity.GetIndex(il)
	local cur = state.illu_owner[idx]
	if cur and type(cur) == "table" and cur.ref == il then
		return cur.own
	end
	if Entity and type(Entity.GetOwner) == "function" then
		local ow = Entity.GetOwner(il)
		if clone and ow == clone then
			state.illu_owner[idx] = { ref = il, own = "clone" }
			return "clone"
		elseif me and ow == me then
			state.illu_owner[idx] = { ref = il, own = "main" }
			return "main"
		end
	end
	local t_now = now or GameRules.GetGameTime()
	local m_recent = (t_now - (state.last_manta_cast_main or -99)) <= 0.85
	local c_recent = (t_now - (state.last_manta_cast_clone or -99)) <= 0.85
	if c_recent and not m_recent then
		state.illu_owner[idx] = { ref = il, own = "clone" }
		return "clone"
	elseif m_recent and not c_recent then
		state.illu_owner[idx] = { ref = il, own = "main" }
		return "main"
	end
	local ip = H.get_pos(il)
	local mp = (me and Entity.IsAlive(me)) and H.get_pos(me) or nil
	local cp = (clone and Entity.IsAlive(clone)) and H.get_pos(clone) or nil
	local dm = (ip and mp) and H.dist2d(ip, mp) or 999999
	local dc = (ip and cp) and H.dist2d(ip, cp) or 999999
	local own = (dc < dm) and "clone" or "main"
	state.illu_owner[idx] = { ref = il, own = own }
	return own
end

function H.tick_manta_block(me, clone, e, now, owner_filter)
	if (now - (state.last_manta_tick_at or -99)) < 0.24 then return end
	if state.bg_mode and not H.bg_budget_ok(clone, now, true) then return end
	local pl = Players.GetLocal()
	if not pl then return end
	local pid = Player.GetPlayerID(pl)
	local my_team = Entity.GetTeamNum(me)
	local fields = (ui.manta_in_field and ui.manta_in_field:Get()) and H.active_fields_list(now) or nil
	local has_fields = fields ~= nil and #fields > 0
	local has_target = (e ~= nil and e.ent ~= nil and not e.invuln)
	if (not has_target) and (not has_fields) then return end
	state.last_manta_tick_at = now

	local scan_pts = {}
	local mp = (me and Entity.IsAlive(me)) and H.get_pos(me) or nil
	local cp = (clone and Entity.IsAlive(clone)) and H.get_pos(clone) or nil
	if mp then
		scan_pts[#scan_pts + 1] = mp
	elseif e and e.x and e.y then
		scan_pts[#scan_pts + 1] = H.ground_pos(e.x, e.y)
	end
	if cp and ((not mp) or H.dist2d(mp, cp) > 900) then
		scan_pts[#scan_pts + 1] = cp
	end
	local illus = {}
	local seen_il = {}
	for si = 1, #scan_pts do
		local units = NPCs.InRadius(scan_pts[si], 1550, my_team, Enum.TeamType.TEAM_FRIEND)
		for i = 1, #units do
			local u = units[i]
			if u and u ~= me and u ~= clone and Entity.IsAlive(u)
				and NPC.IsIllusion(u) and not NPC.IsCourier(u) and not NPC.IsStructure(u)
				and Entity.IsControllableByPlayer(u, pid)
			then
				local ii = Entity.GetIndex(u)
				if not seen_il[ii] then
					seen_il[ii] = true
					local own = H.get_illusion_owner(u, me, clone, now)
					if (not owner_filter) or owner_filter == "both" or own == owner_filter then
						illus[#illus + 1] = u
					end
				end
			end
		end
	end
	if #illus == 0 then return end

	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	local atk_r = H.attack_range(illus[1])

	local tidx = has_target and Entity.GetIndex(e.ent) or 0
	local issued = 0
	local cm = ui.combo_mode and ui.combo_mode:Get() or 0
	local fg_cap = (cm == 2) and 8 or 5
	local max_per_tick = state.bg_mode and 1 or 2
	for i = 1, math.min(#illus, 6) do
		if issued >= max_per_tick then break end
		if (not state.bg_mode) and H.queue_len() >= fg_cap then break end
		local il = illus[i]
		local ii = Entity.GetIndex(il)
		local rec = state.illu_atk[ii]
		local ix, iy = Entity.GetAbsOriginXYZ(il)
		local handled = H.is_unit_channelling(il)
		if has_fields then
			local in_any = false
			local near_f, near_d = nil, 1e9
			for fi = 1, #fields do
				local f = fields[fi]
				local fr = f.r or 300
				if (f.die_time or 0) > now + 0.65 then
					local d_if = H.dist2d_xy(ix, iy, f.x, f.y)
					if d_if <= fr - 14 then
						in_any = true
						break
					end
					if d_if <= fr + 210 and d_if < near_d then
						if (not has_target) or H.dist2d_xy(f.x, f.y, e.x, e.y) <= atk_r + fr - 45 then
							near_d = d_if
							near_f = f
						end
					end
				end
			end
			if (not in_any) and near_f and near_d > 1 then
				local fr = near_f.r or 300
				local step_r = math.max(30, fr - 58)
				local tx = near_f.x + ((ix - near_f.x) / near_d) * step_r
				local ty = near_f.y + ((iy - near_f.y) / near_d) * step_r
				if (not has_target) or H.dist2d_xy(tx, ty, e.x, e.y) <= atk_r + 15 then
					if (not rec) or rec.kind ~= "mv" or (now - rec.at) >= 0.55 then
						NPC.MoveTo(il, H.ground_pos(tx, ty), false, false, false, fast, "arc_pro", false)
						state.illu_atk[ii] = { kind = "mv", tidx = 0, at = now }
						H.mark_bg_order(true)
						issued = issued + 1
					end
					handled = true
				end
			end
		end
		if (not handled) and has_target and not e.ethereal then
			local il_bm_stop = ui.respect_bm and ui.respect_bm:Get() and (ui.bm_mode and ui.bm_mode:Get() or 0) == 0 and e.blade_mail
				and not (ui.bm_clone_ignore and ui.bm_clone_ignore:Get() and H.get_illusion_owner(il, me, clone, now) == "clone")
			if not il_bm_stop then
				local need_atk = (not rec) or rec.kind ~= "atk" or rec.tidx ~= tidx
					or ((now - rec.at) >= 0.75 and not NPC.IsAttacking(il))
				if need_atk then
					Player.AttackTarget(pl, il, e.ent, false, false, fast, "arc_pro", false)
					state.illu_atk[ii] = { kind = "atk", tidx = tidx, at = now }
					H.mark_bg_order(true)
					issued = issued + 1
				end
			elseif (NPC.IsAttacking(il) or (rec and rec.kind == "atk")) and ((not rec) or rec.kind ~= "bm_h" or (now - rec.at) >= 0.30) then
				Player.HoldPosition(pl, il, false, false, fast, "arc_pro")
				state.illu_atk[ii] = { kind = "bm_h", tidx = 0, at = now }
				H.mark_bg_order(true)
				issued = issued + 1
			end
		end
	end
end

function H.tick_idle_manta_illusions(me, clone, now, clone_busy)
	if not (ui.manta_idle_push and ui.manta_idle_push:Get()) then return end
	if not H.bg_budget_ok(clone, now, true) then return end
	if (now - (state.last_manta_idle_at or -99)) < 0.55 then return end
	if H.queue_len() >= 5 then return end
	local pl = Players.GetLocal()
	if not pl then return end
	local pid = Player.GetPlayerID(pl)
	local my_team = Entity.GetTeamNum(me)
	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
	local skip_clone_il = (clone_busy == true)
		or (state.clone_handled_tick == tick)
		or (now < (state.combat.after_until or 0))
		or (now < (state.clone_manual_until or 0))
		or (clone ~= nil and Entity.IsAlive(clone) and H.is_clone_farm_active())
	local cpos = (clone and Entity.IsAlive(clone)) and H.get_pos(clone) or nil
	local all_h = Heroes.GetAll()
	if not all_h then return end
	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	state.last_manta_idle_at = now
	local issued = 0
	for i = 1, #all_h do
		if issued >= 2 or H.queue_len() >= 5 then return end
		local il = all_h[i]
		if il and il ~= me and il ~= clone and Entity.IsAlive(il) and not Entity.IsDormant(il)
			and Entity.GetTeamNum(il) == my_team
			and NPC.IsIllusion(il) and NPC.GetUnitName(il) == K.HERO_NAME
			and Entity.IsControllableByPlayer(il, pid)
			and not NPC.IsAttacking(il)
			and not H.is_unit_channelling(il)
		then
			local ix, iy = Entity.GetAbsOriginXYZ(il)
			local own = H.get_illusion_owner(il, me, clone, now)
			local near_active_clone = (cpos ~= nil) and (H.dist2d_xy(ix, iy, cpos.x, cpos.y) <= 1350)
			if not (skip_clone_il and own == "clone" and near_active_clone) then
				local ii = Entity.GetIndex(il)
				local rec = state.illu_atk[ii]
				if (not rec) or (now - (rec.at or 0)) >= 1.15 then
					local dest = nil
					local near_e = NPCs.InRadius(H.ground_pos(ix, iy), 1500, my_team, Enum.TeamType.TEAM_ENEMY)
					local best_u, best_d = nil, 1e9
					for ni = 1, #near_e do
						local u = near_e[ni]
						if u and Entity.IsAlive(u) and not Entity.IsDormant(u)
							and not NPC.IsCourier(u) and not NPC.IsWard(u)
							and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
						then
							local unm = tostring(NPC.GetUnitName(u) or ""):lower()
							if (not unm:find("watch_tower", 1, true)) and (not unm:find("roshan", 1, true)) and (not unm:find("miniboss", 1, true)) then
								local ux, uy = Entity.GetAbsOriginXYZ(u)
								local d = H.dist2d_xy(ix, iy, ux, uy)
								if d < best_d then
									best_d = d
									best_u = u
								end
							end
						end
					end
					if best_u then
						local ux, uy = Entity.GetAbsOriginXYZ(best_u)
						dest = H.ground_pos(ux, uy)
					else
						dest = H.farm_lane_forward_pos(ix, iy, my_team, nil)
					end
					if dest then
						Player.PrepareUnitOrders(
							pl, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE, nil, dest, nil,
							Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, il,
							false, false, false, fast, "arc_pro", false
						)
						state.illu_atk[ii] = { kind = "ipush", tidx = 0, at = now }
						H.mark_bg_order(true)
						issued = issued + 1
					end
				end
			end
		end
	end
end

function H.farm_command_clone_illusions(me, clone, target_ent, dest_pos, now, siege_bldg)
	if not clone or not Entity.IsAlive(clone) then return end
	if state.bg_mode and not H.bg_budget_ok(clone, now, true) then return end
	local pl = Players.GetLocal()
	if not pl then return end
	local pid = Player.GetPlayerID(pl)
	local cpos = H.get_pos(clone)
	if not cpos then return end
	local my_team = Entity.GetTeamNum(me)
	local fields = H.active_fields_list(now)
	local sb_alive = siege_bldg ~= nil
		and Entity.IsAlive(siege_bldg)
		and not NPC.HasState(siege_bldg, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
	local sb_pos = sb_alive and H.get_pos(siege_bldg) or nil
	local sb_hull = (sb_alive and NPC.GetHullRadius and NPC.GetHullRadius(siege_bldg)) or 120
	if sb_hull <= 0 then sb_hull = 120 end
	local units = NPCs.InRadius(cpos, 1300, my_team, Enum.TeamType.TEAM_FRIEND)
	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	local issued = 0
	for i = 1, #units do
		if issued >= 2 or H.queue_len() >= 6 then return end
		local il = units[i]
		if il and il ~= me and il ~= clone and Entity.IsAlive(il)
			and NPC.IsIllusion(il) and not NPC.IsCourier(il) and not NPC.IsStructure(il)
			and Entity.IsControllableByPlayer(il, pid)
			and not H.is_unit_channelling(il)
			and H.get_illusion_owner(il, me, clone, now) == "clone"
		then
			local il_pos = H.get_pos(il)
			local il_atk_r = math.max(150, NPC.GetAttackRange(il) and H.attack_range(il) or H.attack_range(clone))
			local il_hull = (NPC.GetHullRadius and NPC.GetHullRadius(il)) or 24
			if il_hull <= 0 then il_hull = 24 end
			local il_in_field = NPC.HasModifier(il, "modifier_arc_warden_magnetic_field_attack_speed")
				or NPC.HasModifier(il, "modifier_arc_warden_magnetic_field_evasion")
			if (not il_in_field) and il_pos and #fields > 0 then
				for fi = 1, #fields do
					local f = fields[fi]
					if f and H.dist2d_xy(il_pos.x, il_pos.y, f.x, f.y) <= (f.r or 300) - 10 then
						il_in_field = true
						break
					end
				end
			end
			local use_tgt = target_ent
			if il_in_field and il_pos then
				local sb_in_r = false
				if sb_alive and sb_pos then
					local sd = H.dist2d_xy(il_pos.x, il_pos.y, sb_pos.x, sb_pos.y)
					if sd <= il_atk_r + il_hull + sb_hull - 10 then
						use_tgt = siege_bldg
						sb_in_r = true
					end
				end
				if not sb_in_r then
					local need_in_r = false
					if use_tgt and Entity.IsAlive(use_tgt) then
						local tp = H.get_pos(use_tgt)
						local thull = (NPC.GetHullRadius and NPC.GetHullRadius(use_tgt)) or 24
						if thull <= 0 then thull = 24 end
						if tp and H.dist2d_xy(il_pos.x, il_pos.y, tp.x, tp.y) > il_atk_r + il_hull + thull - 10 then
							need_in_r = true
						end
					elseif use_tgt == nil and dest_pos ~= nil then
						need_in_r = true
					end
					if need_in_r then
						local cands = NPCs.InRadius(il_pos, il_atk_r + 180, my_team, Enum.TeamType.TEAM_ENEMY)
						local best_c, best_cd = nil, 1e9
						for ci = 1, #cands do
							local cand = cands[ci]
							if cand and Entity.IsAlive(cand) and not Entity.IsDormant(cand)
								and not Entity.IsHero(cand) and not NPC.IsCourier(cand) and not NPC.IsWard(cand)
								and not NPC.HasState(cand, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
							then
								local cand_ok = true
								local cnm = tostring(NPC.GetUnitName(cand) or ""):lower()
								if cnm:find("roshan", 1, true) or cnm:find("miniboss", 1, true) or cnm:find("watch_tower", 1, true) then
									cand_ok = false
								elseif NPC.IsStructure(cand) then
									if NPC.HasModifier(cand, "modifier_backdoor_protection_active")
										or NPC.HasModifier(cand, "modifier_fountain_glyph")
									then
										cand_ok = false
									end
								end
								if cand_ok then
									local cp = H.get_pos(cand)
									local chull = (NPC.GetHullRadius and NPC.GetHullRadius(cand)) or (NPC.IsStructure(cand) and 120 or 24)
									if chull <= 0 then chull = NPC.IsStructure(cand) and 120 or 24 end
									if cp then
										local cd = H.dist2d_xy(il_pos.x, il_pos.y, cp.x, cp.y)
										if cd <= il_atk_r + il_hull + chull - 10 and cd < best_cd then
											best_cd = cd
											best_c = cand
										end
									end
								end
							end
						end
						if best_c then
							use_tgt = best_c
						end
					end
				end
			end
			local ii = Entity.GetIndex(il)
			local rec = state.illu_atk[ii]
			if use_tgt and Entity.IsAlive(use_tgt) then
				local use_tidx = Entity.GetIndex(use_tgt)
				if (not rec) or rec.kind ~= "fatk" or rec.tidx ~= use_tidx or ((now - rec.at) >= 0.80 and not NPC.IsAttacking(il)) then
					Player.AttackTarget(pl, il, use_tgt, false, false, fast, "arc_pro", false)
					state.illu_atk[ii] = { kind = "fatk", tidx = use_tidx, at = now }
					H.mark_bg_order(true)
					issued = issued + 1
				end
			elseif dest_pos then
				if (not rec) or rec.kind ~= "fmv" or (now - rec.at) >= 0.90 then
					Player.PrepareUnitOrders(
						pl, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE, nil, dest_pos, nil,
						Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, il,
						false, false, false, fast, "arc_pro", false
					)
					state.illu_atk[ii] = { kind = "fmv", tidx = 0, at = now }
					H.mark_bg_order(true)
					issued = issued + 1
				end
			end
		end
	end
end

function H.find_push_item(u)
	if not u then return nil end
	local pike = H.find_item(u, "item_hurricane_pike")
	if H.is_item_ready(u, pike) then return pike end
	local fs = H.find_item(u, "item_force_staff")
	if H.is_item_ready(u, fs) then return fs end
	return nil
end

function H.clone_peel_pursuer(clone, me, now)
	if not clone or not Entity.IsAlive(clone) then return end
	local mpos = H.get_pos(me)
	local cpos = H.get_pos(clone)
	if not mpos or not cpos then return end
	local best, bd = nil, 950
	for i = 1, #state.enemy_list do
		local e = state.enemy_list[i]
		if e and e.ent and e.visible and not e.invuln then
			local d = H.dist2d_xy(mpos.x, mpos.y, e.x, e.y)
			if d < bd then
				bd = d
				best = e
			end
		end
	end
	if not best then return end
	local q = NPC.GetAbility(clone, "arc_warden_flux")
	if H.is_ability_ready(clone, q) and H.dist2d_xy(cpos.x, cpos.y, best.x, best.y) <= H.flux_range(clone, q)
		and (not best.linken) and H.can_target_spell(best, false, true, false)
	then
		if H.cast_target(clone, q, best.ent, now, "peel_q") then return end
	end
	H.try_spark_wraith(clone, best, now, true)
	if ui.use_neutrals and ui.use_neutrals:Get() then
		if (not best.linken) and H.can_target_spell(best, false, true, true, clone, 25, now) then
			local cb_it = NPC.GetItem(clone, "item_crippling_crossbow", true)
			if H.is_item_ready(clone, cb_it, now) and H.dist2d_xy(cpos.x, cpos.y, best.x, best.y) <= H.ability_range(clone, cb_it, 700) then
				if H.cast_target(clone, cb_it, best.ent, now, "peel_cb") then return end
			end
		end
		if (not best.linken) and (not best.allied_big_cc) and H.can_target_spell(best, false, true, false) then
			local dot_away = (best.x - cpos.x) * (best.x - mpos.x) + (best.y - cpos.y) * (best.y - mpos.y)
			if dot_away > 0 then
				local ph_it = NPC.GetItem(clone, "item_psychic_headband", true)
				if H.is_item_ready(clone, ph_it, now) and H.dist2d_xy(cpos.x, cpos.y, best.x, best.y) <= H.ability_range(clone, ph_it, 650) then
					if H.cast_target(clone, ph_it, best.ent, now, "peel_ph") then return end
				end
			end
		end
	end
end

function H.tick_push_chain(me, clone, now)
	local ep_down = ui.escape_push_key and ui.escape_push_key:IsDown() and not Input.IsInputCaptured()
	if not ep_down then
		state.push = nil
		state.push_wait_up = false
		return false
	end
	if state.push_wait_up then
		return false
	end
	if not Entity.IsAlive(me) then
		state.push = nil
		return false
	end
	state.bg_mode = false
	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
	local mpos = H.get_pos(me)
	if not mpos then return false end
	local P = state.push
	if not P then
		local aim = (ui.escape_to_fountain and ui.escape_to_fountain:Get()) and H.fountain_pos(me) or Input.GetWorldCursorPos()
		if not aim then
			state.push_wait_up = true
			return false
		end
		local rx, ry = aim.x - mpos.x, aim.y - mpos.y
		local rl = math.sqrt(rx * rx + ry * ry)
		if rl <= 30 then
			state.push_wait_up = true
			return false
		end
		local dx, dy = rx / rl, ry / rl
		local use_ult = ui.escape_use_ult and ui.escape_use_ult:Get()
		local clone_near = false
		if clone and Entity.IsAlive(clone) then
			local c_it = H.find_push_item(clone)
			local cpos = H.get_pos(clone)
			if c_it and cpos and H.dist2d(mpos, cpos) <= H.ability_range(clone, c_it, 600) + 40 then
				clone_near = true
			end
		end
		P = {
			stage = "turn",
			use_ult = use_ult == true,
			self_first = use_ult and (not clone_near),
			dx = dx, dy = dy,
			started = now,
			turn_sent = nil,
			pushed_at = 0,
			ult_sent_at = 0,
		}
		state.push = P
	end
	if now - P.started > 4.5 then
		state.push = nil
		state.push_wait_up = true
		return false
	end
	if P.stage == "turn" then
		local ahead = H.ground_pos(mpos.x + P.dx * 65, mpos.y + P.dy * 65)
		local ang = NPC.FindRotationAngle(me, ahead) or 0
		if ang > 0.25 then
			if not P.turn_sent then
				if H.move_unit(me, ahead, now, true) then P.turn_sent = now end
			elseif (now - P.turn_sent) >= 0.55 then
				state.push = nil
				state.push_wait_up = true
				return false
			end
			return true
		end
		if H.hold_unit(me, now) then
			P.hold_at = now
			P.stage = "settle"
		end
		return true
	end
	if P.stage == "settle" then
		if (now - (P.hold_at or 0)) < 0.07 then return true end
		P.stage = P.self_first and "self_first" or "clone_first"
	end
	if P.stage == "self_first" then
		H.try_neutral_escape(me, now, false, false, H.ground_pos(mpos.x + P.dx * 500, mpos.y + P.dy * 500))
		local m_it = H.find_push_item(me)
		if m_it then
			if H.cast_target(me, m_it, me, now, "push_me") then
				P.pushed_at = now
				P.stage = "wait_self"
			end
			return true
		end
		P.stage = P.use_ult and "spawn_clone" or "done"
	end
	if P.stage == "wait_self" then
		if now - P.pushed_at < 0.52 then return true end
		P.stage = P.use_ult and "spawn_clone" or "done"
	end
	if P.stage == "spawn_clone" then
		if not clone then
			local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
			if H.is_ability_ready(me, ult, now) then
				local sp = H.ground_pos(mpos.x - P.dx * 115, mpos.y - P.dy * 115)
				if not H.is_walkable(sp.x, sp.y) then sp = mpos end
				if H.cast_pos(me, ult, sp, now, "ult_push", nil) then
					P.ult_sent_at = now
				end
				return true
			elseif (now - (P.ult_sent_at or 0)) < 0.55 then
				return true
			end
			P.stage = "done"
			return true
		end
		local c_it = H.find_push_item(clone)
		local cpos = H.get_pos(clone)
		if c_it and cpos and H.dist2d(mpos, cpos) <= H.ability_range(clone, c_it, 600) + 40 then
			state.clone_handled_tick = tick
			state.clone_mode_str = "PUSH"
			if H.cast_target(clone, c_it, me, now, "push_cl") then
				P.pushed_at = now
				P.stage = "peel"
			end
			return true
		end
		P.stage = "peel"
	end
	if P.stage == "clone_first" then
		if clone then
			local c_it = H.find_push_item(clone)
			local cpos = H.get_pos(clone)
			if c_it and cpos and H.dist2d(mpos, cpos) <= H.ability_range(clone, c_it, 600) + 40 then
				state.clone_handled_tick = tick
				state.clone_mode_str = "PUSH"
				if H.cast_target(clone, c_it, me, now, "push_cl") then
					P.pushed_at = now
					P.stage = "wait_clone"
				end
				return true
			end
		end
		P.stage = "self_second"
	end
	if P.stage == "wait_clone" then
		if clone then state.clone_handled_tick = tick end
		if now - P.pushed_at < 0.52 then return true end
		P.stage = "self_second"
	end
	if P.stage == "self_second" then
		H.try_neutral_escape(me, now, false, false, H.ground_pos(mpos.x + P.dx * 500, mpos.y + P.dy * 500))
		local m_it = H.find_push_item(me)
		if m_it then
			if H.cast_target(me, m_it, me, now, "push_me") then
				P.stage = "peel"
			end
			return true
		end
		P.stage = "peel"
	end
	if P.stage == "peel" then
		if clone and Entity.IsAlive(clone) then state.clone_handled_tick = tick end
		H.clone_peel_pursuer(clone, me, now)
		P.stage = "done"
	end
	if P.stage == "done" then
		local run_to = (ui.escape_to_fountain and ui.escape_to_fountain:Get()) and H.fountain_pos(me) or Input.GetWorldCursorPos()
		if run_to then
			H.move_unit(me, run_to, now, false, 0.20)
		end
	end
	return true
end

function H.pick_clone_auto_target(me, clone, rad, now)
	local cpos = H.get_pos(clone)
	if not cpos then return nil end
	local t_now = now or GameRules.GetGameTime()
	local mpos = Entity.IsAlive(me) and H.get_pos(me) or nil
	local at = state.combat.after_target
	if t_now < (state.combat.after_until or 0) and at and Entity.IsNPC(at) and Entity.IsAlive(at) and not Entity.IsDormant(at) then
		local ae = state.enemies[Entity.GetIndex(at)]
		if ae and ae.visible and (not ae.invuln or (ae.trap_rem or 0) > 0) then
			if H.dist2d_xy(cpos.x, cpos.y, ae.x, ae.y) <= rad + 350 then
				return ae
			end
		end
	end
	local elist = state.enemy_list
	local best_e, best_sc = nil, -1e12
	for i = 1, #elist do
		local e = elist[i]
		if e and e.ent and e.visible and (not e.invuln or (e.trap_rem or 0) > 0) then
			local dc = H.dist2d_xy(cpos.x, cpos.y, e.x, e.y)
			local dm = mpos and H.dist2d_xy(mpos.x, mpos.y, e.x, e.y) or 99999
			if dc <= rad or (dm <= rad and dc <= rad + 450) then
				local sc = -dc + (1 - (e.hp_pct or 1)) * 500
				if e.channeling then sc = sc + 700 end
				if dm <= 650 then sc = sc + 280 end
				if sc > best_sc then
					best_sc = sc
					best_e = e
				end
			end
		end
	end
	return best_e
end

function H.clear_capture(clear_after)
	state.capture = nil
	if clear_after then
		state.combat.after_until = 0
		state.combat.after_target = nil
	end
end

function H.eval_capture_state(me, clone, now, cap_edge, ref_pos, main_alive)
	local cap_ttl = ui.capture_ttl and ui.capture_ttl:Get() or 5.0
	local cap_rng = ui.capture_range and ui.capture_range:Get() or 1600
	local cl_alive = (clone ~= nil and Entity.IsAlive(clone))
	if cap_edge then
		if state.capture ~= nil then
			H.clear_capture(true)
			return nil, false
		end
		if not ref_pos then return nil, false end
		local e = H.pick_target(me, ref_pos, nil, now, not main_alive)
		if e and e.ent and e.visible and H.dist2d_xy(ref_pos.x, ref_pos.y, e.x, e.y) <= cap_rng then
			state.capture = {
				ent = e.ent,
				idx = e.idx,
				started_at = now,
				last_seen_at = now,
				used_main = main_alive == true,
				used_clone = cl_alive == true,
			}
			if me then
				state.combat.invis_hold_until[Entity.GetIndex(me)] = 0
			end
			state.clone_manual_until = 0
			return e, true
		end
		return nil, false
	end
	local cap = state.capture
	if not cap then return nil, false end
	if (now - (cap.started_at or 0)) > cap_ttl then
		H.clear_capture(true)
		return nil, false
	end
	if (not main_alive) and (not cl_alive) then
		H.clear_capture(true)
		return nil, false
	end
	if not (cap.ent and Entity.IsNPC(cap.ent) and Entity.IsAlive(cap.ent) and not NPC.IsWaitingToSpawn(cap.ent)) then
		H.clear_capture(true)
		return nil, false
	end
	local ce = state.enemies[cap.idx]
	if ce and ce.ent == cap.ent and ce.visible and (not ce.invuln or (ce.trap_rem or 0) > 0) then
		cap.last_seen_at = now
		local min_d = 1e9
		if main_alive then
			local mp = H.get_pos(me)
			if mp then
				local dm = H.dist2d_xy(mp.x, mp.y, ce.x, ce.y)
				if dm < min_d then min_d = dm end
			end
		end
		if cl_alive and now >= (state.clone_manual_until or 0) then
			local cp = H.get_pos(clone)
			if cp then
				local dc = H.dist2d_xy(cp.x, cp.y, ce.x, ce.y)
				if dc < min_d then min_d = dc end
			end
		end
		if min_d > cap_rng then
			H.clear_capture(true)
			return nil, false
		end
		return ce, true
	end
	local fog_grace = math.max(0.95, ui.fog_memory and ui.fog_memory:Get() or 1.5)
	if (now - (cap.last_seen_at or cap.started_at or 0)) > fog_grace then
		H.clear_capture(true)
	end
	return nil, false
end

function H.tick_combo(me, clone, now)
	state.clone_in_main_combo = false
	local cap_mode = (ui.combo_key_mode and ui.combo_key_mode:Get() == 1) == true
	local cap_edge = (state.combo_press_edge == true)
	state.combo_press_edge = false
	if H.tick_push_chain(me, clone, now) then
		return true
	end

	local captured = Input.IsInputCaptured()
	local main_alive = Entity.IsAlive(me)
	local mpos = H.get_pos(me)
	local cpos_now = clone and H.get_pos(clone) or nil
	local ref_pos = (main_alive and mpos) or cpos_now or mpos

	local main_down = false
	local cap_e, cap_active = nil, false
	if cap_mode then
		if not captured then
			cap_e, cap_active = H.eval_capture_state(me, clone, now, cap_edge, ref_pos, main_alive)
		end
	else
		state.capture = nil
		main_down = ui.combo_key and ui.combo_key:IsDown() and not captured
	end
	local clone_down = H.is_clone_combo_active(captured)

	if H.tick_double_field(me, clone, main_down or cap_active, now) then
		state.bg_mode = false
		return true
	end

	if not ref_pos then return false end

	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
	local function clone_can_join(tgt_e)
		if not clone or now < (state.clone_manual_until or 0) then return false end
		if not cpos_now then return true end
		local farm_on = H.is_clone_farm_active()
		local d_cl_e = H.dist2d_xy(cpos_now.x, cpos_now.y, tgt_e.x, tgt_e.y)
		local cl_blink = ui.use_items:Get("item_blink") and ui.blink_mode:Get() ~= 3 and H.is_item_ready(clone, H.find_item(clone, "item_blink"), now)
		local cl_sp = NPC.GetAbility(clone, "arc_warden_spark_wraith")
		local cl_sp_rdy = ui.abilities_main:Get("arc_warden_spark_wraith") and H.is_ability_ready(clone, cl_sp, now)
		local sticky = (state.combat.after_target == tgt_e.ent and now < (state.combat.after_until or 0)) or (state.combat.last_target_idx_clone == tgt_e.idx)
		local max_join
		if sticky then
			max_join = farm_on and (cl_blink and 2250 or 2050) or (cl_blink and 2650 or 2350)
		elseif not farm_on then
			max_join = cl_blink and 2350 or (cl_sp_rdy and 2100 or 1850)
		else
			max_join = cl_blink and 1650 or 1250
		end
		return d_cl_e <= max_join
	end
	if cap_active and cap_e then
		state.bg_mode = false
		state.was_in_combo = true
		state.combat.target = cap_e.ent
		if (not main_alive) and clone and cpos_now then
			if now >= (state.clone_manual_until or 0) then
				state.clone_in_main_combo = true
				state.clone_handled_tick = tick
				state.clone_mode_str = "COMBO"
				state.combat.after_target = cap_e.ent
				state.combat.after_until = now + (ui.clone_after_combo and ui.clone_after_combo:Get() or 3.0)
				H.tick_combat_unit(clone, nil, cap_e, now, true)
				H.tick_manta_block(me, clone, cap_e, now, "clone")
			end
			return true
		end
		local clone_ok = clone_can_join(cap_e)
		state.clone_in_main_combo = clone_ok
		if clone_ok then
			state.clone_handled_tick = tick
			state.combat.after_target = cap_e.ent
			state.combat.after_until = now + (ui.clone_after_combo and ui.clone_after_combo:Get() or 3.0)
		end
		local run_clone_first = false
		if clone_ok and ui.double_first:Get() then
			local dc = cpos_now and H.dist2d_xy(cpos_now.x, cpos_now.y, cap_e.x, cap_e.y) or 99999
			local dm = mpos and H.dist2d_xy(mpos.x, mpos.y, cap_e.x, cap_e.y) or 99999
			if cap_e.channeling or dc + 120 < dm then
				run_clone_first = true
			end
		end
		if run_clone_first then
			state.clone_mode_str = "COMBO"
			H.tick_combat_unit(clone, me, cap_e, now, true)
			H.tick_combat_unit(me, clone, cap_e, now, false)
		else
			H.tick_combat_unit(me, clone_ok and clone or nil, cap_e, now, false)
			if clone_ok then
				state.clone_mode_str = "COMBO"
				H.tick_combat_unit(clone, me, cap_e, now, true)
			end
		end
		H.tick_manta_block(me, clone, cap_e, now, clone_ok and "both" or "main")
		return true
	end
	if cap_mode and (not cap_active) and state.capture ~= nil then
		local cap = state.capture
		local ce_f = state.enemies[cap.idx]
		if ce_f and ce_f.ent == cap.ent and ce_f.dormant then
			if main_alive then
				H.try_spark_wraith(me, ce_f, now, false)
				if H.dist2d_xy(mpos.x, mpos.y, ce_f.x, ce_f.y) > 220 then
					H.move_unit(me, H.ground_pos(ce_f.x, ce_f.y), now, false, 0.22)
				end
			end
			if clone and now >= (state.clone_manual_until or 0) and cpos_now
				and H.dist2d_xy(cpos_now.x, cpos_now.y, ce_f.x, ce_f.y) <= 2250
			then
				state.clone_in_main_combo = true
				state.clone_handled_tick = tick
				state.clone_mode_str = "COMBO"
				H.try_spark_wraith(clone, ce_f, now, true)
				if H.dist2d_xy(cpos_now.x, cpos_now.y, ce_f.x, ce_f.y) > 220 then
					H.move_unit(clone, H.ground_pos(ce_f.x, ce_f.y), now, false, 0.22)
				end
			end
			return true
		end
	end

	if main_down then
		state.bg_mode = false
		if not state.was_in_combo then
			state.combat.invis_hold_until[Entity.GetIndex(me)] = 0
		end
		state.was_in_combo = true
		if (not main_alive) and clone and cpos_now then
			local e_inh = H.pick_target(me, cpos_now, state.combat.target, now, true)
			state.combat.target = e_inh and e_inh.ent or nil
			if e_inh and now >= (state.clone_manual_until or 0) then
				state.clone_in_main_combo = true
				state.clone_handled_tick = tick
				state.clone_mode_str = "COMBO"
				state.combat.after_target = e_inh.ent
				state.combat.after_until = now + (ui.clone_after_combo and ui.clone_after_combo:Get() or 3.0)
				H.tick_combat_unit(clone, nil, e_inh, now, true)
				H.tick_manta_block(me, clone, e_inh, now, "clone")
			elseif not e_inh then
				local fog_e = H.find_fog_target(me, now, true)
				if fog_e and now >= (state.clone_manual_until or 0) and H.dist2d_xy(cpos_now.x, cpos_now.y, fog_e.x, fog_e.y) <= 2100 then
					state.clone_in_main_combo = true
					state.clone_handled_tick = tick
					state.clone_mode_str = "COMBO"
					H.try_spark_wraith(clone, fog_e, now, true)
					if H.dist2d_xy(cpos_now.x, cpos_now.y, fog_e.x, fog_e.y) > 220 then
						H.move_unit(clone, H.ground_pos(fog_e.x, fog_e.y), now, false, 0.22)
					end
				elseif ui.move_cursor_no_target:Get() and now >= (state.clone_manual_until or 0) then
					state.clone_handled_tick = tick
					local cur = Input.GetWorldCursorPos()
					if cur then H.move_unit(clone, cur, now, false, 0.20) end
				end
			end
			return true
		end
		local e = H.pick_target(me, ref_pos, state.combat.target, now, false)
		state.combat.target = e and e.ent or nil
		if e then
			local clone_ok = clone_can_join(e)
			state.clone_in_main_combo = clone_ok
			if clone_ok then
				state.clone_handled_tick = tick
				state.combat.after_target = e.ent
				state.combat.after_until = now + (ui.clone_after_combo and ui.clone_after_combo:Get() or 3.0)
			end
			local run_clone_first = false
			if clone_ok and ui.double_first:Get() then
				local dc = cpos_now and H.dist2d_xy(cpos_now.x, cpos_now.y, e.x, e.y) or 99999
				local dm = mpos and H.dist2d_xy(mpos.x, mpos.y, e.x, e.y) or 99999
				if e.channeling or dc + 120 < dm then
					run_clone_first = true
				end
			end
			if run_clone_first then
				state.clone_mode_str = "COMBO"
				H.tick_combat_unit(clone, me, e, now, true)
				H.tick_combat_unit(me, clone, e, now, false)
			else
				H.tick_combat_unit(me, clone_ok and clone or nil, e, now, false)
				if clone_ok then
					state.clone_mode_str = "COMBO"
					H.tick_combat_unit(clone, me, e, now, true)
				end
			end
			H.tick_manta_block(me, clone, e, now, clone_ok and "both" or "main")
		else
			local traced = false
			local fog_e = H.find_fog_target(me, now, false)
			if fog_e then
				if main_alive then
					H.try_spark_wraith(me, fog_e, now, false)
				end
				if clone and now >= (state.clone_manual_until or 0) and cpos_now then
					local d_cf = H.dist2d_xy(cpos_now.x, cpos_now.y, fog_e.x, fog_e.y)
					local f_sticky = (state.combat.after_target == fog_e.ent) or (state.combat.last_target_idx_clone == fog_e.idx)
					if d_cf <= (f_sticky and 2250 or 1950) then
						state.clone_in_main_combo = true
						state.clone_handled_tick = tick
						state.clone_mode_str = "COMBO"
						H.try_spark_wraith(clone, fog_e, now, true)
						if d_cf > 220 then
							H.move_unit(clone, H.ground_pos(fog_e.x, fog_e.y), now, false, 0.22)
						end
					end
				end
				if main_alive and H.dist2d_xy(mpos.x, mpos.y, fog_e.x, fog_e.y) > 220 then
					H.move_unit(me, H.ground_pos(fog_e.x, fog_e.y), now, false, 0.22)
					traced = true
				end
			end
			if (not traced) and main_alive and ui.move_cursor_no_target:Get() then
				local cur = Input.GetWorldCursorPos()
				if cur then H.move_unit(me, cur, now, false, 0.20) end
			end
		end
		return true
	end

	if (not captured) and cap_mode and (not cap_active) then
		state.was_in_combo = false
		state.combat.target = nil
	elseif (not captured) and state.was_in_combo then
		state.was_in_combo = false
		state.combat.target = nil
	end

	if clone_down then
		state.bg_mode = false
		state.was_in_clone_combo = true
		if (not clone) and main_alive and ui.clone_spawn_for_combo:Get() then
			local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
			if H.is_ability_ready(me, ult, now) then
				local cur = Input.GetWorldCursorPos()
				local e_pre = H.pick_target(me, cur or mpos, state.clone_toggle_target, now, true)
				local sp = H.solve_td_spawn_pos(me, e_pre)
				if sp then H.cast_pos(me, ult, sp, now, "ult_cl", nil) end
			end
			return true
		end
		if clone and now >= (state.clone_manual_until or 0) then
			local cpos = H.get_pos(clone)
			local e = H.pick_target(me, cpos or mpos, state.clone_toggle_target, now, true)
			state.clone_toggle_target = e and e.ent or nil
			if e then
				state.clone_handled_tick = tick
				state.clone_mode_str = "COMBO"
				H.tick_combat_unit(clone, main_alive and me or nil, e, now, true)
				H.tick_manta_block(me, clone, e, now, "clone")
			else
				local fog_ce = H.find_fog_target(me, now, true)
				if fog_ce and cpos and H.dist2d_xy(cpos.x, cpos.y, fog_ce.x, fog_ce.y) <= 2100 then
					state.clone_handled_tick = tick
					state.clone_mode_str = "COMBO"
					H.try_spark_wraith(clone, fog_ce, now, true)
					if H.dist2d_xy(cpos.x, cpos.y, fog_ce.x, fog_ce.y) > 220 then
						H.move_unit(clone, H.ground_pos(fog_ce.x, fog_ce.y), now, false, 0.22)
					end
				elseif ui.clone_move_cursor:Get() then
					state.clone_handled_tick = tick
					state.clone_mode_str = "COMBO"
					local cur = Input.GetWorldCursorPos()
					if cur then H.move_unit(clone, cur, now, false, 0.20) end
				end
			end
		end
		return true
	end

	if (not captured) and state.was_in_clone_combo then
		state.was_in_clone_combo = false
		state.clone_toggle_target = nil
	end

	if (not captured) and (not cap_mode) and clone and now < (state.combat.after_until or 0) and now >= (state.clone_manual_until or 0) then
		local at = state.combat.after_target
		if at and Entity.IsNPC(at) and Entity.IsAlive(at) and not Entity.IsDormant(at) then
			local ae = state.enemies[Entity.GetIndex(at)]
			if ae and ae.visible and cpos_now and H.dist2d_xy(cpos_now.x, cpos_now.y, ae.x, ae.y) <= 2200 then
				state.bg_mode = true
				state.clone_handled_tick = tick
				state.clone_mode_str = "COMBO"
				H.tick_combat_unit(clone, main_alive and me or nil, ae, now, true)
				H.tick_manta_block(me, clone, ae, now, "clone")
				state.bg_mode = false
				return false
			elseif ae and (not ae.visible) and ae.dormant and cpos_now
				and (now - (ae.last_seen_at or 0)) <= math.min(2.0, ui.fog_memory and ui.fog_memory:Get() or 1.5)
				and H.dist2d_xy(cpos_now.x, cpos_now.y, ae.x, ae.y) <= 1950
			then
				state.bg_mode = true
				state.clone_handled_tick = tick
				state.clone_mode_str = "COMBO"
				H.try_spark_wraith(clone, ae, now, true)
				if H.dist2d_xy(cpos_now.x, cpos_now.y, ae.x, ae.y) > 220 then
					H.move_unit(clone, H.ground_pos(ae.x, ae.y), now, false, 0.22)
				end
				state.bg_mode = false
				return false
			end
		end
	end

	return false
end

function H.fountain_pos(me)
	local team = me and Entity.GetTeamNum(me) or 2
	if team == 3 then
		return H.ground_pos(7050, 6500)
	end
	return H.ground_pos(-7150, -6650)
end

function H.is_valid_midas_target(c, my_team)
	if not c or not Entity.IsAlive(c) or Entity.IsDormant(c) then return false end
	if Entity.GetTeamNum(c) == my_team then return false end
	if Entity.IsHero(c) or NPC.IsIllusion(c) or NPC.IsStructure(c) or NPC.IsCourier(c) or NPC.IsWard(c) then return false end
	if not NPC.IsCreep(c) then return false end
	if NPC.IsAncient(c) or NPC.IsWaitingToSpawn(c) then return false end
	if NPC.HasState(c, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
		or NPC.HasState(c, Enum.ModifierState.MODIFIER_STATE_MAGIC_IMMUNE)
		or NPC.HasState(c, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE)
		or NPC.HasState(c, Enum.ModifierState.MODIFIER_STATE_OUT_OF_GAME)
	then
		return false
	end
	local nm = tostring(NPC.GetUnitName(c) or ""):lower()
	if nm:find("roshan", 1, true) or nm:find("miniboss", 1, true) or nm:find("tormentor", 1, true)
		or nm:find("siege", 1, true) or nm:find("golem", 1, true) or nm:find("bear", 1, true)
	then
		return false
	end
	return true
end

function H.has_invis_or_fade(u, now, ignore_rune_invis)
	if not u then return false end
	local uidx = Entity.GetIndex(u)
	if now and now < (state.combat.invis_hold_until[uidx] or 0) then return true end
	if NPC.HasModifier(u, "modifier_item_glimmer_cape_fade")
		or NPC.HasModifier(u, "modifier_item_glimmer_cape_invisible")
		or NPC.HasModifier(u, "modifier_item_invisibility_edge_windwalk")
		or NPC.HasModifier(u, "modifier_item_silver_edge_windwalk")
		or NPC.HasModifier(u, "modifier_smoke_of_deceit")
	then
		return true
	end
	if ignore_rune_invis then
		return false
	end
	return NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_INVISIBLE)
end

function H.try_auto_midas_unit(u, my_team, now)
	if not u or not Entity.IsNPC(u) or not Entity.IsAlive(u) then return false end
	if H.is_unit_channelling(u) or NPC.HasModifier(u, "modifier_teleporting") then return false end
	if H.has_invis_or_fade(u, now, u == state.clone_ref) then return false end
	local midas = NPC.GetItem(u, "item_hand_of_midas", true)
	if not H.is_item_ready(u, midas, now) then return false end
	local upos = H.get_pos(u)
	if not upos then return false end
	local cr = H.ability_range(u, midas, 600)
	local creeps = NPCs.InRadius(upos, cr, my_team, Enum.TeamType.TEAM_ENEMY)
	local best, best_xp = nil, -1
	for i = 1, #creeps do
		local c = creeps[i]
		if H.is_valid_midas_target(c, my_team) then
			local cx, cy = Entity.GetAbsOriginXYZ(c)
			if H.dist2d_xy(upos.x, upos.y, cx, cy) <= cr then
				local xp = (NPC.GetBountyXP(c) or 0) * 10 + (Entity.GetMaxHealth(c) or 0) * 0.05
				if xp > best_xp then
					best_xp = xp
					best = c
				end
			end
		end
	end
	if best then
		return H.cast_target(u, midas, best, now, "midas")
	end
	return false
end

function H.pickup_rune_unit(u, rune, now)
	if not u or not rune then return false end
	if not H.can_order(u, now, false) then return false end
	local pl = Players.GetLocal()
	if not pl then return false end
	local s = H.order_slot(u)
	if (now - (s.last_move_at or 0)) < 0.25 then return false end
	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	Player.PrepareUnitOrders(
		pl,
		Enum.UnitOrder.DOTA_UNIT_ORDER_PICKUP_RUNE,
		rune,
		Vector(0, 0, 0),
		nil,
		Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY,
		u,
		false, false, false, fast, "arc_pro", false
	)
	s.last_move_at = now
	s.last_at = now
	s.next_at = now + H.unit_order_gap(now, true)
	H.mark_bg_order()
	return true
end

function H.is_ranged_lane_creep(c)
	local nm = tostring(NPC.GetUnitName(c) or ""):lower()
	return nm:find("creep_", 1, true) ~= nil and nm:find("ranged", 1, true) ~= nil
		and not nm:find("siege", 1, true)
end

function H.is_flagbearer_creep(c)
	if NPC.HasModifier(c, "modifier_creep_flagbearer") then return true end
	local nm = tostring(NPC.GetUnitName(c) or ""):lower()
	return nm:find("flagbearer", 1, true) ~= nil
end

function H.is_siege_lane_creep(c)
	local nm = tostring(NPC.GetUnitName(c) or ""):lower()
	return nm:find("_siege", 1, true) ~= nil
end

function H.farm_incoming_dmg(creep, horizon, now)
	local idx = Entity.GetIndex(creep)
	local total = 0
	local ps = state.farm.pending_spark[idx]
	if ps then
		if now > (ps.expire or 0) then
			state.farm.pending_spark[idx] = nil
		else
			local land_at = ps.land_at or ps.expire or 0
			if now < land_at and land_at <= horizon then
				total = total + (ps.dmg or 0)
			end
		end
	end
	local ap = state.farm.ally_proj[idx]
	if ap then
		local keep = {}
		for i = 1, #ap do
			local shot = ap[i]
			if shot.land_at > now then
				keep[#keep + 1] = shot
				if shot.land_at <= horizon then
					total = total + (shot.dmg or 0)
				end
			end
		end
		state.farm.ally_proj[idx] = #keep > 0 and keep or nil
	end
	return total
end

function H.farm_reset_ephemeral(keep_empty)
	local fm = state.farm
	if not fm then return end
	fm.idle_since = 0
	fm.dest_pos = nil
	fm.dest_kind = nil
	fm.locked_creep = nil
	fm.macro_goal = nil
	fm.macro_kind = nil
	fm.macro_ent = nil
	fm.macro_at = -999
	fm.macro_lock_until = 0
	fm.macro_skip = false
	fm.skip_tw_until = 0
	fm.avoid_tw_pos = nil
	fm.avoid_tw_until = 0
	fm.par_side = nil
	fm.par_side_at = -99
	fm.scout_edge_at = 0
	fm.clearing_neut_x = nil
	fm.clearing_neut_y = nil
	fm.clearing_neut_at = -99
	fm.tp_eval_at = -999
	fm.lane_lock = nil
	fm.stuck_at = 0
	fm.stuck_dist = 1e9
	fm.stuck_x = 0
	fm.stuck_y = 0
	if not keep_empty then
		fm.pending_spark = {}
		fm.ally_proj = {}
		fm.danger_mem = {}
		fm.deaggro_at = -999
		fm.gank_toast_at = 0
		fm.last_tp_at = -999
		fm.empty_camps = {}
		fm.empty_waves = {}
		fm.pulled_rune_at = -99
		fm.pulled_rune_pos = nil
		fm.home_lane = nil
		fm.home_lane_t = { 0, 0, 0 }
		fm.home_lane_at = -999
		fm.enemy_towers = {}
		fm.enemy_towers_at = -999
		fm.prune_at = 0
	end
end

function H.farm_mark_wave_empty(x, y, dur, now)
	local fm = state.farm
	if not fm then return end
	if not fm.empty_waves then fm.empty_waves = {} end
	local list = fm.empty_waves
	local until_t = now + dur
	for i = 1, #list do
		if H.dist2d_xy(x, y, list[i].x, list[i].y) <= 360 then
			list[i].until_t = math.max(list[i].until_t, until_t)
			return
		end
	end
	list[#list + 1] = { x = x, y = y, until_t = until_t }
end

function H.farm_is_wave_empty(x, y, now)
	local list = state.farm and state.farm.empty_waves or nil
	if not list then return false end
	for i = #list, 1, -1 do
		local rec = list[i]
		if now >= (rec.until_t or 0) then
			table.remove(list, i)
		elseif H.dist2d_xy(x, y, rec.x, rec.y) <= 400 then
			return true
		end
	end
	return false
end

function H.farm_standoff_pos(from_pos, tgt_pos, standoff_dist)
	if not tgt_pos then return nil end
	if not from_pos then return H.ground_pos(tgt_pos.x, tgt_pos.y) end
	local d = H.dist2d(from_pos, tgt_pos)
	local keep = math.max(80, standoff_dist or 450)
	if d <= keep then
		return H.ground_pos(from_pos.x, from_pos.y)
	end
	local min_step = math.min(90, keep * 0.25)
	local step = math.min(d, math.max(min_step, d - keep))
	local ratio = math.min(1.0, step / math.max(1, d))
	local gx = from_pos.x + (tgt_pos.x - from_pos.x) * ratio
	local gy = from_pos.y + (tgt_pos.y - from_pos.y) * ratio
	local wx, wy = H.nearest_walkable_pos(gx, gy, 140)
	if (not wx)
		or H.dist2d_xy(wx, wy, from_pos.x, from_pos.y) < 35
		or H.dist2d_xy(wx, wy, tgt_pos.x, tgt_pos.y) >= d - 20
	then
		return H.ground_pos(tgt_pos.x, tgt_pos.y)
	end
	return H.ground_pos(wx, wy)
end

function H.farm_camp_center(camp)
	if not camp then return nil, nil end
	local ep = H.get_pos(camp)
	local box = (Camp and type(Camp.GetCampBox) == "function") and Camp.GetCampBox(camp) or nil
	if box and box.min and box.max then
		local cx = (box.min.x + box.max.x) * 0.5
		local cy = (box.min.y + box.max.y) * 0.5
		if ep then
			local half_w = math.abs(box.max.x - box.min.x) * 0.5
			local half_h = math.abs(box.max.y - box.min.y) * 0.5
			local box_local = (math.abs(cx) <= math.max(120, half_w + 60))
				and (math.abs(cy) <= math.max(120, half_h + 60))
				and (math.abs(ep.x) > half_w + 450 or math.abs(ep.y) > half_h + 450)
			if box_local then
				return ep.x + cx, ep.y + cy
			end
		end
		if math.abs(cx) > 10 or math.abs(cy) > 10 then
			return cx, cy
		end
	end
	if ep and (math.abs(ep.x) > 10 or math.abs(ep.y) > 10) then
		return ep.x, ep.y
	end
	return nil, nil
end

function H.farm_is_early_mid(clone, atk_dmg, spa)
	local lvl = (clone and NPC.GetCurrentLevel and NPC.GetCurrentLevel(clone)) or 1
	local dmg = atk_dmg or math.max(35, (clone and NPC.GetTrueDamage(clone)) or 60)
	local s = spa or ((clone and NPC.GetSecondsPerAttack(clone, false)) or 0)
	if dmg >= 165 then return false end
	if lvl <= 14 then return true end
	return dmg < 155 and (s <= 0 or s >= 0.62)
end

function H.record_rune_pull(x, y, now, caster_is_clone, ttl)
	if not state.util or not x or not y then return end
	local list = state.util.rune_pull_spots
	if not list then
		list = {}
		state.util.rune_pull_spots = list
	end
	for i = #list, 1, -1 do
		if (not list[i]) or now >= (list[i].until_t or 0) then
			table.remove(list, i)
		end
	end
	list[#list + 1] = { x = x, y = y, until_t = now + (ttl or 3.2), by_clone = caster_is_clone == true }
end

function H.is_rune_being_pulled(rp, pull_r, now, ignore_clone_own, me, clone)
	if not rp then return false end
	local rad = (pull_r or 800) + 80
	local cl_idx = (clone and Entity.IsEntity(clone)) and Entity.GetIndex(clone) or -1
	local fields = H.active_fields_list(now)
	for i = 1, #fields do
		local f = fields[i]
		if f and ((not ignore_clone_own) or (f.caster_idx or 0) ~= cl_idx) then
			if H.dist2d_xy(f.x, f.y, rp.x, rp.y) <= rad then
				return true
			end
		end
	end
	local spots = state.util and state.util.rune_pull_spots
	if spots then
		for i = #spots, 1, -1 do
			local s = spots[i]
			if (not s) or now >= (s.until_t or 0) then
				table.remove(spots, i)
			elseif ((not ignore_clone_own) or (not s.by_clone)) and H.dist2d_xy(s.x, s.y, rp.x, rp.y) <= rad then
				return true
			end
		end
	end
	local check_u = { me, (not ignore_clone_own) and clone or nil }
	for ui_i = 1, 2 do
		local u = check_u[ui_i]
		if u and Entity.IsAlive(u) then
			local w_ab = NPC.GetAbility(u, "arc_warden_magnetic_field")
			if w_ab and Ability.IsInAbilityPhase(w_ab) then
				local up = H.get_pos(u)
				local cr = H.ability_range(u, w_ab, 900)
				if up and H.dist2d_xy(up.x, up.y, rp.x, rp.y) <= cr + rad then
					return true
				end
			end
		end
	end
	return false
end

function H.farm_solve_field_pos(me, clone, field, my_team, now, target_pos)
	local cpos = H.get_pos(clone)
	if not cpos then return nil end
	if not field then return cpos end
	local r = H.ability_sv(field, "radius", 300) + H.unit_aoe_bonus(clone)
	local cr = H.ability_range(clone, field, 900)
	local max_off = math.max(10, math.min(r - 25, cr - 10))
	local d_c_tgt = target_pos and H.dist2d_xy(cpos.x, cpos.y, target_pos.x, target_pos.y) or nil
	local tw_list = {}
	local all_tws = H.farm_enemy_towers(my_team, now)
	for i = 1, #all_tws do
		local tw = all_tws[i]
		if tw and H.dist2d_xy(cpos.x, cpos.y, tw.x, tw.y) <= 1150 then
			tw_list[#tw_list + 1] = tw
		end
	end
	local allies = NPCs.InRadius(cpos, r * 2.2, my_team, Enum.TeamType.TEAM_FRIEND)
	local illus, creeps = {}, {}
	for i = 1, #allies do
		local a = allies[i]
		if a and a ~= me and a ~= clone and Entity.IsAlive(a) and not Entity.IsDormant(a) and not NPC.IsStructure(a) then
			if NPC.IsIllusion(a) then
				if H.get_illusion_owner(a, me, clone, now) == "clone" then
					local ax, ay = Entity.GetAbsOriginXYZ(a)
					illus[#illus + 1] = { x = ax, y = ay }
				end
			elseif NPC.IsLaneCreep(a) then
				local ax, ay = Entity.GetAbsOriginXYZ(a)
				if H.dist2d_xy(cpos.x, cpos.y, ax, ay) <= r * 2.0 then
					creeps[#creeps + 1] = { x = ax, y = ay, siege = H.is_siege_lane_creep(a) }
				end
			end
		end
	end
	local cands = { { cpos.x, cpos.y } }
	if #illus > 0 then
		local sx, sy = cpos.x, cpos.y
		for i = 1, #illus do
			sx = sx + illus[i].x
			sy = sy + illus[i].y
		end
		local n = #illus + 1
		cands[#cands + 1] = { sx / n, sy / n }
	end
	if #creeps > 0 then
		local csx, csy = 0, 0
		for i = 1, #creeps do
			csx = csx + creeps[i].x
			csy = csy + creeps[i].y
		end
		local ccx, ccy = csx / #creeps, csy / #creeps
		local dc_cc = H.dist2d_xy(cpos.x, cpos.y, ccx, ccy)
		if dc_cc > 1 then
			local step_half = math.min(max_off, dc_cc * 0.5)
			local step_full = math.min(max_off, dc_cc)
			local ux, uy = (ccx - cpos.x) / dc_cc, (ccy - cpos.y) / dc_cc
			cands[#cands + 1] = { cpos.x + ux * step_half, cpos.y + uy * step_half }
			cands[#cands + 1] = { cpos.x + ux * step_full, cpos.y + uy * step_full }
		end
	end
	local r1, r2 = math.min(max_off, r * 0.35), math.min(max_off, r * 0.72)
	for k = 0, 11 do
		local a = k * (math.pi / 6)
		local ca, sa = math.cos(a), math.sin(a)
		cands[#cands + 1] = { cpos.x + ca * r1, cpos.y + sa * r1 }
		cands[#cands + 1] = { cpos.x + ca * r2, cpos.y + sa * r2 }
	end
	for i = 1, #tw_list do
		local tw = tw_list[i]
		local d_tw = H.dist2d_xy(cpos.x, cpos.y, tw.x, tw.y)
		if d_tw > 1 and d_tw < r + 60 then
			local dx, dy = (cpos.x - tw.x) / d_tw, (cpos.y - tw.y) / d_tw
			cands[#cands + 1] = { cpos.x + dx * max_off, cpos.y + dy * max_off }
		end
	end
	local best_ok_x, best_ok_y, best_ok_sc = nil, nil, -1e12
	local best_fb_x, best_fb_y, best_fb_tw, best_fb_sc = nil, nil, -1e12, -1e12
	for i = 1, #cands do
		local cx, cy = cands[i][1], cands[i][2]
		local dc = H.dist2d_xy(cx, cy, cpos.x, cpos.y)
		if dc <= max_off + 0.5 then
			local min_tw = 1e9
			local tw_ok = true
			for ti = 1, #tw_list do
				local dt = H.dist2d_xy(cx, cy, tw_list[ti].x, tw_list[ti].y)
				if dt < min_tw then min_tw = dt end
				if dt <= r + 25 then tw_ok = false end
			end
			local sc = -dc * 0.35
			if d_c_tgt then
				local fwd_gain = H.clamp((d_c_tgt - H.dist2d_xy(cx, cy, target_pos.x, target_pos.y)) * 0.50, -80, 160)
				sc = sc + fwd_gain
			end
			for ii = 1, #illus do
				if H.dist2d_xy(cx, cy, illus[ii].x, illus[ii].y) <= r - 18 then
					sc = sc + 500
				end
			end
			for ci = 1, #creeps do
				if H.dist2d_xy(cx, cy, creeps[ci].x, creeps[ci].y) <= r - 15 then
					sc = sc + (creeps[ci].siege and 180 or 110)
				end
			end
			if tw_ok then
				if sc > best_ok_sc then
					best_ok_sc = sc
					best_ok_x, best_ok_y = cx, cy
				end
			else
				if min_tw > best_fb_tw + 1 or (math.abs(min_tw - best_fb_tw) <= 1 and sc > best_fb_sc) then
					best_fb_tw = min_tw
					best_fb_sc = sc
					best_fb_x, best_fb_y = cx, cy
				end
			end
		end
	end
	if best_ok_x then
		return H.ground_pos(best_ok_x, best_ok_y)
	end
	if best_fb_x then
		return H.ground_pos(best_fb_x, best_fb_y)
	end
	return H.ground_pos(cpos.x, cpos.y)
end

function H.farm_tower_worth_siege(clone, bldg, ally_creeps, has_field_buff, w_ready, mt_ready, rem)
	if not clone or not bldg then return false end
	if (ally_creeps or 0) >= 1 then return true end
	local eff_t = math.max(0, (rem or 0) - 1.5)
	if eff_t <= 1.2 then return false end
	local b_arm = math.max(0.15, NPC.GetArmorDamageMultiplier(bldg) or 0.45)
	local hit_dmg = math.max(35, NPC.GetTrueDamage(clone) or 60) * b_arm * 0.50
	local aps = 1.0 / math.max(0.16, NPC.GetSecondsPerAttack(clone, false) or 0.70)
	local boost = (mt_ready and 1.50 or 1.0) * ((has_field_buff or w_ready) and 1.25 or 1.0)
	local est_dmg = hit_dmg * aps * eff_t * boost
	local bldg_hp = Entity.GetHealth(bldg) or 1800
	local bldg_max = math.max(1, Entity.GetMaxHealth(bldg) or 1800)
	if est_dmg >= bldg_hp * 0.75 or (bldg_hp / bldg_max) <= 0.25 then
		return true
	end
	if (has_field_buff or w_ready or mt_ready) and est_dmg >= math.max(450, bldg_max * 0.28) then
		return true
	end
	return false
end

function H.find_clone_tp_item(clone)
	if not clone then return nil, false end
	local bot2 = NPC.GetItem(clone, "item_travel_boots_2", true)
	local bot1 = NPC.GetItem(clone, "item_travel_boots", true)
	local has_bot = (bot2 ~= nil or bot1 ~= nil)
	local tp = NPC.GetItemByIndex(clone, 15)
	if tp and Ability.GetName(tp) == "item_tpscroll" and H.is_item_ready(clone, tp) then
		return tp, has_bot
	end
	tp = NPC.GetItemByIndex(clone, 16)
	if tp and Ability.GetName(tp) == "item_tpscroll" and H.is_item_ready(clone, tp) then
		return tp, has_bot
	end
	tp = NPC.GetItem(clone, "item_tpscroll", true)
	if tp and H.is_item_ready(clone, tp) then
		return tp, has_bot
	end
	return nil, has_bot
end

function H.farm_lane_allowed(lane_id)
	if ui.farm_tp_auto and ui.farm_tp_auto:Get() then
		return true
	end
	if lane_id == 1 then return ui.farm_tp_top and ui.farm_tp_top:Get() == true end
	if lane_id == 2 then return ui.farm_tp_mid and ui.farm_tp_mid:Get() == true end
	if lane_id == 3 then return ui.farm_tp_bot and ui.farm_tp_bot:Get() == true end
	return false
end

function H.farm_enemy_towers(my_team, now)
	local fm = state.farm
	if (now - (fm.enemy_towers_at or -999)) < 0.65 and now >= (fm.enemy_towers_at or 0) then
		return fm.enemy_towers
	end
	fm.enemy_towers_at = now
	local out = {}
	if Towers and type(Towers.GetAll) == "function" then
		local tws = Towers.GetAll()
		for i = 1, #tws do
			local t = tws[i]
			if t and Entity.IsAlive(t) and Entity.GetTeamNum(t) ~= my_team then
				local tnm = tostring(NPC.GetUnitName(t) or ""):lower()
				if not tnm:find("watch_tower", 1, true) then
					local tx, ty = Entity.GetAbsOriginXYZ(t)
					out[#out + 1] = { ent = t, x = tx, y = ty }
				end
			end
		end
	end
	fm.enemy_towers = out
	return out
end

function H.farm_near_enemy_tower(x, y, rad, my_team, now)
	local tws = H.farm_enemy_towers(my_team, now)
	for i = 1, #tws do
		if H.dist2d_xy(x, y, tws[i].x, tws[i].y) <= rad then
			return true
		end
	end
	return false
end

function H.farm_enemies_near_safe(x, y, rad, now)
	local n = H.count_enemies_near(x, y, rad)
	if n > 0 then return n end
	local dm = state.farm and state.farm.danger_mem
	if dm then
		for k, rec in pairs(dm) do
			if (not rec) or now >= (rec.until_t or 0) then
				dm[k] = nil
			elseif H.dist2d_xy(x, y, rec.x or 0, rec.y or 0) <= rad then
				n = n + 1
			end
		end
	end
	return n
end

function H.farm_mark_empty(x, y, dur, now)
	local list = state.farm.empty_camps
	local until_t = now + dur
	for i = 1, #list do
		if H.dist2d_xy(x, y, list[i].x, list[i].y) <= 320 then
			list[i].until_t = math.max(list[i].until_t, until_t)
			return
		end
	end
	list[#list + 1] = { x = x, y = y, until_t = until_t }
end

function H.farm_is_empty(x, y, now)
	local list = state.farm.empty_camps
	for i = #list, 1, -1 do
		local rec = list[i]
		if now >= (rec.until_t or 0) then
			table.remove(list, i)
		elseif H.dist2d_xy(x, y, rec.x, rec.y) <= 340 then
			return true
		end
	end
	return false
end

function H.prune_farm_caches(now)
	local fm = state.farm
	if (now - (fm.prune_at or 0)) < 4.0 and now >= (fm.prune_at or 0) then
		return
	end
	fm.prune_at = now
	for idx, ps in pairs(fm.pending_spark) do
		if (not ps) or now > (ps.expire or 0) then
			fm.pending_spark[idx] = nil
		end
	end
	for idx, arr in pairs(fm.ally_proj) do
		if type(arr) ~= "table" or #arr == 0 then
			fm.ally_proj[idx] = nil
		else
			local keep = {}
			for i = 1, #arr do
				if arr[i] and (arr[i].land_at or 0) > now - 0.1 then
					keep[#keep + 1] = arr[i]
				end
			end
			fm.ally_proj[idx] = #keep > 0 and keep or nil
		end
	end
	for idx, rec in pairs(state.illu_atk) do
		if (not rec) or (now - (rec.at or 0)) > 15.0 then
			state.illu_atk[idx] = nil
			state.illu_owner[idx] = nil
		end
	end
	for k, tp_rec in pairs(state.enemy_tps) do
		if (not tp_rec) or now >= (tp_rec.expire or 0) then
			state.enemy_tps[k] = nil
		end
	end
end

function H.farm_project_lane(x, y, pref_lane, only_lane, my_team)
	local best, best_sc = nil, 1e12
	local routes = K.LANE_ROUTES
	for lane = 1, 3 do
		if (not only_lane) or lane == only_lane then
			local pts = routes[lane]
			local d1 = H.dist2d_xy(pts[1][1], pts[1][2], pts[2][1], pts[2][2])
			local d2 = H.dist2d_xy(pts[2][1], pts[2][2], pts[3][1], pts[3][2])
			local tot = math.max(1, d1 + d2)
			for seg = 1, 2 do
				local ax, ay = pts[seg][1], pts[seg][2]
				local bx, by = pts[seg + 1][1], pts[seg + 1][2]
				local dx, dy = bx - ax, by - ay
				local len2 = dx * dx + dy * dy
				local t = (len2 > 1) and H.clamp(((x - ax) * dx + (y - ay) * dy) / len2, 0, 1) or 0
				local px, py = ax + dx * t, ay + dy * t
				local gap = H.dist2d_xy(x, y, px, py)
				local sc = gap - ((pref_lane == lane) and 420 or 0)
				if sc < best_sc then
					best_sc = sc
					local along = (seg == 1) and (d1 * t) or (d1 + d2 * t)
					local prog = (my_team == 3) and (1.0 - along / tot) or (along / tot)
					best = { lane = lane, seg = seg, px = px, py = py, gap = gap, prog = H.clamp(prog, 0, 1) }
				end
			end
		end
	end
	return best
end

function H.farm_lane_forward_pos(x, y, my_team, lock_lane)
	local site = H.farm_project_lane(x, y, lock_lane, lock_lane, my_team)
	if not site then return nil end
	local pts = K.LANE_ROUTES[site.lane]
	local step = (my_team == 3) and -1 or 1
	local wp_i = (step == 1) and (site.seg + 1) or site.seg
	local wx, wy = pts[wp_i][1], pts[wp_i][2]
	local d_wp = H.dist2d_xy(site.px, site.py, wx, wy)
	if d_wp < 460 and pts[wp_i + step] then
		wp_i = wp_i + step
		wx, wy = pts[wp_i][1], pts[wp_i][2]
		d_wp = H.dist2d_xy(site.px, site.py, wx, wy)
	end
	if d_wp < 360 then
		local end_pt = (step == 1) and K.LANE_ROUTES[2][3] or K.LANE_ROUTES[2][1]
		return H.ground_pos(end_pt[1], end_pt[2])
	end
	local adv = math.min(1350, d_wp)
	local gx = site.px + ((wx - site.px) / math.max(1, d_wp)) * adv
	local gy = site.py + ((wy - site.py) / math.max(1, d_wp)) * adv
	return H.ground_pos(gx, gy)
end

function H.farm_try_tp(me, clone, rem, wave_pos, now)
	if not (ui.farm_tp and ui.farm_tp:Get()) then return false end
	if (now - (state.farm.last_tp_at or 0)) < 2.2 then return false end
	local min_ttl = ui.farm_tp_min_ttl and ui.farm_tp_min_ttl:Get() or 6
	local tp_it, has_bot = H.find_clone_tp_item(clone)
	if not tp_it then return false end
	local via_tp = has_bot and 3.2 or 3.5
	if rem <= via_tp + 2.0 or rem < min_ttl then return false end
	if ui.farm_tp_bot_only and ui.farm_tp_bot_only:Get() and not has_bot then return false end
	local cpos = H.get_pos(clone)
	if not cpos then return false end
	if H.count_enemies_near(cpos.x, cpos.y, 1300) > 0 then return false end
	if (now - (state.farm.tp_eval_at or -999)) < 0.50 and now >= (state.farm.tp_eval_at or 0) then
		return false
	end
	state.farm.tp_eval_at = now

	local auto_tp = (not ui.farm_tp_auto) or ui.farm_tp_auto:Get()
	if (not auto_tp)
		and (not (ui.farm_tp_top and ui.farm_tp_top:Get()))
		and (not (ui.farm_tp_mid and ui.farm_tp_mid:Get()))
		and (not (ui.farm_tp_bot and ui.farm_tp_bot:Get()))
	then
		return false
	end

	local ms = math.max(260, NPC.GetMoveSpeed(clone) or 320)
	local my_team = Entity.GetTeamNum(me)
	local mpos = Entity.IsAlive(me) and H.get_pos(me) or nil
	local dtime = H.dota_time()
	local cl_site = H.farm_project_lane(cpos.x, cpos.y, state.farm.lane_lock, nil, my_team)
	local cl_on_lane = (cl_site and cl_site.gap <= 1650) and cl_site.lane or nil
	local protect_early = auto_tp and ((not ui.farm_tp_early_own) or ui.farm_tp_early_own:Get())
	local early_own_lane = (protect_early and dtime < 14 * 60) and (state.farm.home_lane or 2) or nil
	local ally_heroes_xy = {}
	if protect_early and dtime < 22 * 60 and Heroes and type(Heroes.GetAll) == "function" then
		local ah_list = Heroes.GetAll()
		for hi = 1, #ah_list do
			local ah = ah_list[hi]
			if ah and ah ~= me and ah ~= clone and Entity.IsAlive(ah) and not Entity.IsDormant(ah)
				and not NPC.IsIllusion(ah) and Entity.GetTeamNum(ah) == my_team
			then
				local ax, ay = Entity.GetAbsOriginXYZ(ah)
				ally_heroes_xy[#ally_heroes_xy + 1] = { x = ax, y = ay }
			end
		end
	end
	local function ally_farming_near(x, y, rad)
		for hi = 1, #ally_heroes_xy do
			if H.dist2d_xy(x, y, ally_heroes_xy[hi].x, ally_heroes_xy[hi].y) <= rad then
				return true
			end
		end
		return false
	end
	local lmode = ui.farm_lane_mode and ui.farm_lane_mode:Get() or 0
	local min_tp_d = math.max(1950, math.min(2900, ms * 4.2))

	local lane_gold = { 0, 0, 0 }
	local lane_wpos = { nil, nil, nil }
	local lane_wbest = { -1, -1, -1 }
	local enemy_creeps_xy = {}
	local all_lc = NPCs.GetAll(Enum.UnitTypeFlags.TYPE_LANE_CREEP)
	for i = 1, #all_lc do
		local c = all_lc[i]
		if c and Entity.IsAlive(c) and not Entity.IsDormant(c) and Entity.GetTeamNum(c) ~= my_team then
			local ex, ey = Entity.GetAbsOriginXYZ(c)
			enemy_creeps_xy[#enemy_creeps_xy + 1] = { x = ex, y = ey }
			if H.farm_enemies_near_safe(ex, ey, 1450, now) == 0 then
				local st = H.farm_project_lane(ex, ey, nil, nil, my_team)
				if st and st.gap <= 1450 then
					local g = H.is_siege_lane_creep(c) and 75 or (H.is_ranged_lane_creep(c) and 55 or 40)
					lane_gold[st.lane] = lane_gold[st.lane] + g
					if lane_gold[st.lane] > lane_wbest[st.lane] then
						lane_wbest[st.lane] = lane_gold[st.lane]
						lane_wpos[st.lane] = { x = ex, y = ey }
					end
				end
			end
		end
	end
	local lgm = _G and _G["LaneGroupsManager"]
	if type(lgm) == "table" then
		local seen_w = {}
		local lists = { lgm.visible_enemy, lgm.invisible_enemy, lgm.groups_enemy, lgm.w2s_enemy }
		for li = 1, 4 do
			local arr = lists[li]
			if type(arr) == "table" then
				for i = 1, #arr do
					local w = arr[i]
					local wp = w and w.position_
					local wid = w and w.index_
					if wp and (not wid or not seen_w[wid]) and H.farm_enemies_near_safe(wp.x, wp.y, 1450, now) == 0 then
						if wid then seen_w[wid] = true end
						local st = H.farm_project_lane(wp.x, wp.y, nil, nil, my_team)
						if st and st.gap <= 1450 then
							local g = (w.get_gold_bounty_cache and w.get_gold_bounty_cache.value) or 160
							lane_gold[st.lane] = math.max(lane_gold[st.lane], g)
							if not lane_wpos[st.lane] then
								lane_wpos[st.lane] = { x = wp.x, y = wp.y }
							end
						end
					end
				end
			end
		end
	end

	local lane_outer_tier = { 4, 4, 4 }
	local etws = H.farm_enemy_towers(my_team, now)
	for i = 1, #etws do
		local tw = etws[i]
		if tw and tw.ent then
			local tnm = tostring(NPC.GetUnitName(tw.ent) or ""):lower()
			local tier = nil
			if tnm:find("_tower1_", 1, true) then tier = 1
			elseif tnm:find("_tower2_", 1, true) then tier = 2
			elseif tnm:find("_tower3_", 1, true) then tier = 3 end
			if tier then
				local tl = nil
				if tnm:find("_top", 1, true) then tl = 1
				elseif tnm:find("_mid", 1, true) then tl = 2
				elseif tnm:find("_bot", 1, true) then tl = 3
				else
					local st = H.farm_project_lane(tw.x, tw.y, nil, nil, my_team)
					if st and st.gap <= 1550 then tl = st.lane end
				end
				if tl and tier < lane_outer_tier[tl] then
					lane_outer_tier[tl] = tier
				end
			end
		end
	end
	local function tier_bonus(l)
		local tr = lane_outer_tier[l] or 4
		if tr == 1 then return 1750 end
		if tr == 2 then return 1100 end
		if tr == 3 then return 520 end
		return 0
	end

	local best_anchor, best_sc, best_lane = nil, -1e12, nil
	if has_bot then
		local all_lane_front = { -1, -1, -1 }
		for i = 1, #all_lc do
			local c = all_lc[i]
			if c and Entity.IsAlive(c) and not Entity.IsDormant(c) and Entity.GetTeamNum(c) == my_team then
				local cx, cy = Entity.GetAbsOriginXYZ(c)
				local st = H.farm_project_lane(cx, cy, nil, nil, my_team)
				if st and st.gap <= 1450 and st.prog > all_lane_front[st.lane] then
					all_lane_front[st.lane] = st.prog
				end
			end
		end
		local cands = {}
		local lane_front = { 0, 0, 0 }
		for i = 1, #all_lc do
			local c = all_lc[i]
			if c and Entity.IsAlive(c) and not Entity.IsDormant(c) and Entity.GetTeamNum(c) == my_team then
				local hp_pct = (Entity.GetHealth(c) or 0) / math.max(1, Entity.GetMaxHealth(c) or 1)
				if hp_pct >= 0.68 then
					local cx, cy = Entity.GetAbsOriginXYZ(c)
					local st = H.farm_project_lane(cx, cy, nil, nil, my_team)
					if st and st.gap <= 1450 and H.farm_lane_allowed(st.lane)
						and (all_lane_front[st.lane] - st.prog) <= 0.14
						and ((not early_own_lane) or st.lane == early_own_lane)
						and (not (#ally_heroes_xy > 0 and ally_farming_near(cx, cy, 1850)))
					then
						local wref = lane_wpos[st.lane] or (wave_pos and { x = wave_pos.x, y = wave_pos.y } or nil)
						local route_ok = true
						if wref then
							local d_cl_w = H.dist2d_xy(cpos.x, cpos.y, wref.x, wref.y)
							local d_c_w = H.dist2d_xy(cx, cy, wref.x, wref.y)
							if cl_on_lane == st.lane then
								if d_cl_w <= 1950 then
									route_ok = false
								elseif d_c_w + 1400 >= d_cl_w then
									route_ok = false
								elseif st.prog <= cl_site.prog + 0.08 and d_c_w + 1600 >= d_cl_w then
									route_ok = false
								end
							else
								if d_c_w > 3200 or (d_c_w + 900 >= d_cl_w) then
									route_ok = false
								end
							end
						elseif cl_on_lane == st.lane or st.prog < 0.45 then
							route_ok = false
						end
						local d_from_cl = H.dist2d_xy(cpos.x, cpos.y, cx, cy)
						if route_ok and d_from_cl >= min_tp_d
							and H.farm_enemies_near_safe(cx, cy, 1550, now) == 0
							and not H.farm_near_enemy_tower(cx, cy, 870, my_team, now)
						then
							if st.prog > lane_front[st.lane] then
								lane_front[st.lane] = st.prog
							end
							cands[#cands + 1] = { c = c, x = cx, y = cy, lane = st.lane, prog = st.prog, hp = hp_pct, d_cl = d_from_cl }
						end
					end
				end
			end
		end

		for i = 1, #cands do
			local rec = cands[i]
			local l = rec.lane
			local is_sg = H.is_siege_lane_creep(rec.c)
			local is_rng = H.is_ranged_lane_creep(rec.c)
			local behind = math.max(0, lane_front[l] - rec.prog)
			local in_front_wave = behind <= 0.11
			local sc = 0
			if lmode == 0 then
				sc = lane_gold[l] * 6.5 + tier_bonus(l) + rec.prog * 480
			elseif lmode == 1 then
				sc = rec.prog * 3400 + lane_gold[l] * 2.5
			elseif lmode == 2 then
				sc = (1.0 - rec.prog) * 2600 + lane_gold[l] * 4.5
			else
				sc = (1.0 - rec.prog) * 3600 + lane_gold[l] * 3.0
			end
			if in_front_wave then
				sc = sc + 1600
				if behind > 0.004 then
					sc = sc + math.min(650, behind * 14000)
				end
			end
			if is_sg then
				sc = sc + 2600
			elseif is_rng then
				sc = sc + 1450
			else
				local under_fire = (rec.hp < 0.88)
				if not under_fire then
					for ei = 1, #enemy_creeps_xy do
						if H.dist2d_xy(rec.x, rec.y, enemy_creeps_xy[ei].x, enemy_creeps_xy[ei].y) <= 340 then
							under_fire = true
							break
						end
					end
				end
				if under_fire then
					sc = sc - 1800
				end
			end
			sc = sc + rec.hp * 900
			local wref = lane_wpos[l] or (wave_pos and { x = wave_pos.x, y = wave_pos.y } or nil)
			if wref then
				local dw = H.dist2d_xy(rec.x, rec.y, wref.x, wref.y)
				if dw <= 3400 then sc = sc + (3400 - dw) * 0.55 end
			end
			if mpos then
				local dm = H.dist2d_xy(rec.x, rec.y, mpos.x, mpos.y)
				if dm < 2600 then sc = sc - (2600 - dm) * 0.55 end
			end
			if sc > best_sc then
				best_sc = sc
				best_anchor = H.ground_pos(rec.x, rec.y)
				best_lane = l
			end
		end
	end

	if not best_anchor and Towers and type(Towers.GetAll) == "function" then
		local tws = Towers.GetAll()
		for i = 1, #tws do
			local t = tws[i]
			if t and Entity.IsAlive(t) and Entity.GetTeamNum(t) == my_team
				and (Entity.GetHealth(t) / math.max(1, Entity.GetMaxHealth(t))) >= 0.35
			then
				local tnm = tostring(NPC.GetUnitName(t) or ""):lower()
				if not tnm:find("watch_tower", 1, true) then
					local tx, ty = Entity.GetAbsOriginXYZ(t)
					local st = H.farm_project_lane(tx, ty, nil, nil, my_team)
					if st and H.farm_lane_allowed(st.lane) and lane_gold[st.lane] > 0
						and ((not early_own_lane) or st.lane == early_own_lane)
						and (not (#ally_heroes_xy > 0 and ally_farming_near(tx, ty, 1850)))
					then
						local wref = lane_wpos[st.lane]
						local tw_ok = false
						if wref then
							local d_cl_w = H.dist2d_xy(cpos.x, cpos.y, wref.x, wref.y)
							local d_t_w = H.dist2d_xy(tx, ty, wref.x, wref.y)
							if d_t_w <= 2600 and (d_t_w + 1400 < d_cl_w) then
								if cl_on_lane == st.lane and st.prog <= cl_site.prog + 0.05 then
									tw_ok = (d_t_w <= 1800 and d_t_w + 1600 < d_cl_w)
								else
									tw_ok = true
								end
							end
						end
						local d_from_cl = H.dist2d_xy(cpos.x, cpos.y, tx, ty)
						if tw_ok and d_from_cl >= min_tp_d + 200 and H.farm_enemies_near_safe(tx, ty, 1550, now) == 0 then
							local sc
							if lmode == 0 then
								sc = lane_gold[st.lane] * 5.0 + tier_bonus(st.lane) + st.prog * 480
							elseif lmode == 1 then
								sc = st.prog * 3400 + lane_gold[st.lane] * 2.5
							elseif lmode == 2 then
								sc = (1.0 - st.prog) * 2600 + lane_gold[st.lane] * 4.5
							else
								sc = (1.0 - st.prog) * 3600 + lane_gold[st.lane] * 3.0
							end
							local wref = lane_wpos[st.lane]
							if wref then
								local dw = H.dist2d_xy(tx, ty, wref.x, wref.y)
								if dw <= 3400 then sc = sc + (3400 - dw) * 0.55 end
							end
							if sc > best_sc then
								best_sc = sc
								best_anchor = H.ground_pos(tx, ty)
								best_lane = st.lane
							end
						end
					end
				end
			end
		end
	end

	if best_anchor then
		if H.cast_pos(clone, tp_it, best_anchor, now, "farm_tp", nil, true) then
			state.farm.last_tp_at = now
			state.farm.macro_at = -999
			state.farm.macro_goal = nil
			state.farm.macro_kind = nil
			state.farm.macro_ent = nil
			state.farm.macro_lock_until = 0
			state.farm.avoid_tw_pos = nil
			state.farm.avoid_tw_until = 0
			state.farm.scout_edge_at = 0
			state.farm.clearing_neut_x = nil
			state.farm.clearing_neut_y = nil
			state.farm.clearing_neut_at = -99
			state.farm.locked_creep = nil
			state.farm.lane_lock = best_lane
			state.farm.stuck_at = 0
			state.farm.stuck_dist = 1e9
			local fwd = H.farm_lane_forward_pos(cpos.x, cpos.y, my_team, nil)
			if fwd then
				H.farm_command_clone_illusions(me, clone, nil, fwd, now)
			end
			H.trace_decision(clone, "farm_tp", nil, "CAST", has_bot and "bot_backline_tp" or "scroll_tp", now)
			return true
		end
	end
	return false
end

function H.farm_pick_macro_goal(me, clone, rem, now, skip_tower)
	local fm = state.farm
	local cpos = H.get_pos(clone)
	if not cpos then return nil, nil end
	local ms = math.max(250, NPC.GetMoveSpeed(clone) or 310)
	local my_team = Entity.GetTeamNum(me)
	local auto_lanes = (not ui.farm_tp_auto) or ui.farm_tp_auto:Get()
	local any_lane_allowed = auto_lanes
		or (ui.farm_tp_top and ui.farm_tp_top:Get())
		or (ui.farm_tp_mid and ui.farm_tp_mid:Get())
		or (ui.farm_tp_bot and ui.farm_tp_bot:Get())
	local avoid_tw = (fm.avoid_tw_pos and now < (fm.avoid_tw_until or 0)) and fm.avoid_tw_pos or nil
	local cur_site = H.farm_project_lane(cpos.x, cpos.y, fm.lane_lock, nil, my_team)
	local cur_lane = cur_site and cur_site.lane or fm.lane_lock
	local avoid_site = avoid_tw and H.farm_project_lane(avoid_tw.x, avoid_tw.y, cur_lane, nil, my_team) or nil

	local function wave_blocked_by_skip(wx, wy, st)
		if avoid_tw then
			if H.dist2d_xy(wx, wy, avoid_tw.x, avoid_tw.y) <= 1050 then return true end
			if st and avoid_site and st.lane == avoid_site.lane and st.prog >= avoid_site.prog - 0.04 then
				return true
			end
		end
		if skip_tower then
			if H.farm_near_enemy_tower(wx, wy, 1050, my_team, now) then return true end
			if st and cur_lane and st.lane == cur_lane and cur_site and st.prog >= cur_site.prog - 0.04 then
				return true
			end
		end
		return false
	end

	local locked = (now < (fm.macro_lock_until or 0)) or ((now - (fm.macro_at or -999)) < 0.45)
	if locked and now >= (fm.macro_at or 0) then
		if fm.macro_goal == nil then
			if (now - (fm.macro_at or -999)) < 0.45 and fm.macro_skip == skip_tower then
				return nil, nil
			end
		else
			local mg = fm.macro_goal
			local mk = fm.macro_kind
			local dmg_g = H.dist2d(cpos, mg)
			local stop_d = (mk == "jungle") and 220 or 260
			local tw_bad = false
			local route_bad = false
			local mg_st = (mk == "lane" or mk == "tower" or mk == "lane_march") and H.farm_project_lane(mg.x, mg.y, nil, nil, my_team) or nil
			if mk == "jungle" then
				if not (ui.farm_jungle and ui.farm_jungle:Get()) then
					route_bad = true
				end
			elseif mk == "lane" or mk == "tower" or mk == "lane_march" then
				if not any_lane_allowed then
					route_bad = true
				elseif not auto_lanes then
					local ml = nil
					if mk == "tower" and fm.macro_ent and Entity.IsEntity(fm.macro_ent) then
						local tnm = tostring(NPC.GetUnitName(fm.macro_ent) or ""):lower()
						if tnm:find("_top", 1, true) then ml = 1
						elseif tnm:find("_mid", 1, true) then ml = 2
						elseif tnm:find("_bot", 1, true) then ml = 3 end
					end
					if not ml then
						ml = mg_st and mg_st.lane or nil
					end
					if ml and not H.farm_lane_allowed(ml) then
						route_bad = true
					end
				end
				if (not route_bad) and (mk == "lane" or mk == "lane_march") and wave_blocked_by_skip(mg.x, mg.y, mg_st) then
					tw_bad = true
				end
			end
			if mk == "tower" then
				local me_tw = fm.macro_ent
				if skip_tower
					or (avoid_tw and H.dist2d_xy(mg.x, mg.y, avoid_tw.x, avoid_tw.y) <= 250)
					or (not me_tw)
					or (not Entity.IsAlive(me_tw))
					or NPC.HasState(me_tw, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
					or NPC.HasModifier(me_tw, "modifier_backdoor_protection_active")
					or NPC.HasModifier(me_tw, "modifier_fountain_glyph")
				then
					tw_bad = true
				end
			end
			local w_bad = (mk == "lane") and H.farm_is_wave_empty(mg.x, mg.y, now)
			if (not tw_bad) and (not route_bad) and (not w_bad) and dmg_g > stop_d and ((dmg_g / ms) + 1.5) < rem
				and (not H.farm_is_empty(mg.x, mg.y, now))
				and H.farm_enemies_near_safe(mg.x, mg.y, 1250, now) == 0
			then
				return mg, mk
			end
		end
	end
	local prev_goal, prev_kind = fm.macro_goal, fm.macro_kind
	fm.macro_at = now

	local lmode = ui.farm_lane_mode and ui.farm_lane_mode:Get() or 0

	local function lane_of_tw(tw)
		if tw.ent then
			local tnm = tostring(NPC.GetUnitName(tw.ent) or ""):lower()
			if tnm:find("_top", 1, true) then return 1 end
			if tnm:find("_mid", 1, true) then return 2 end
			if tnm:find("_bot", 1, true) then return 3 end
		end
		local st = H.farm_project_lane(tw.x, tw.y, nil, nil, my_team)
		return st and st.lane or nil
	end

	local best_wave, best_wave_sc, best_wave_dist = nil, -1e12, 1e9
	if any_lane_allowed then
		local lgm = _G and _G["LaneGroupsManager"]
		local waves_checked = 0
		if type(lgm) == "table" then
			local seen_w = {}
			local lists = { lgm.visible_enemy, lgm.invisible_enemy, lgm.groups_enemy, lgm.w2s_enemy }
			for li = 1, 4 do
				local arr = lists[li]
				local is_fog_wave = (li == 2 or li == 4)
				if type(arr) == "table" then
					for i = 1, #arr do
						local w = arr[i]
						local wp = w and w.position_
						local wid = w and w.index_
						if wp and (not wid or not seen_w[wid]) then
							if wid then seen_w[wid] = true end
							local d_cl = H.dist2d_xy(cpos.x, cpos.y, wp.x, wp.y)
							if (not (is_fog_wave and d_cl <= 360))
								and (not H.farm_is_wave_empty(wp.x, wp.y, now))
								and (d_cl / ms) + 2.0 < rem
								and H.farm_enemies_near_safe(wp.x, wp.y, 1350, now) == 0
							then
								local st = H.farm_project_lane(wp.x, wp.y, cur_lane, nil, my_team)
								if (auto_lanes or (st and H.farm_lane_allowed(st.lane))) and not wave_blocked_by_skip(wp.x, wp.y, st) then
									if not is_fog_wave then
										waves_checked = waves_checked + 1
									end
									local same_l = (st and cur_lane and st.lane == cur_lane) and 750 or 0
									local hyst = (prev_kind == "lane" and prev_goal and H.dist2d_xy(wp.x, wp.y, prev_goal.x, prev_goal.y) <= 750) and 600 or 0
									local gold = (w.get_gold_bounty_cache and w.get_gold_bounty_cache.value) or 160
									local sc = same_l + hyst - d_cl * 0.45 + gold * 2.2
									if lmode == 1 and st then sc = sc + st.prog * 1200
									elseif lmode == 2 and st then sc = sc + (1.0 - st.prog) * 900
									elseif lmode == 3 and st then sc = sc + (1.0 - st.prog) * 1400 end
									if sc > best_wave_sc then
										best_wave_sc = sc
										best_wave = H.ground_pos(wp.x, wp.y)
										best_wave_dist = d_cl
									end
								end
							end
						end
					end
				end
			end
		end
		if waves_checked == 0 then
			local creeps = NPCs.GetAll(Enum.UnitTypeFlags.TYPE_LANE_CREEP)
			for i = 1, #creeps do
				local c = creeps[i]
				if c and Entity.IsAlive(c) and not Entity.IsDormant(c) and Entity.GetTeamNum(c) ~= my_team then
					local cx, cy = Entity.GetAbsOriginXYZ(c)
					local d_cl = H.dist2d_xy(cpos.x, cpos.y, cx, cy)
					if (not H.farm_is_wave_empty(cx, cy, now))
						and (d_cl / ms) + 2.0 < rem
						and H.farm_enemies_near_safe(cx, cy, 1350, now) == 0
					then
						local st = H.farm_project_lane(cx, cy, cur_lane, nil, my_team)
						if (auto_lanes or (st and H.farm_lane_allowed(st.lane))) and not wave_blocked_by_skip(cx, cy, st) then
							local same_l = (st and cur_lane and st.lane == cur_lane) and 750 or 0
							local hyst = (prev_kind == "lane" and prev_goal and H.dist2d_xy(cx, cy, prev_goal.x, prev_goal.y) <= 750) and 600 or 0
							local sc = same_l + hyst - d_cl * 0.45
							if lmode == 1 and st then sc = sc + st.prog * 1200
							elseif lmode == 2 and st then sc = sc + (1.0 - st.prog) * 900
							elseif lmode == 3 and st then sc = sc + (1.0 - st.prog) * 1400 end
							if sc > best_wave_sc then
								best_wave_sc = sc
								best_wave = H.ground_pos(cx, cy)
								best_wave_dist = d_cl
							end
						end
					end
				end
			end
		end
	end

	local best_tw, best_tw_ent, best_tw_d = nil, nil, 2200
	if any_lane_allowed and (not skip_tower) and ui.farm_tower_push and ui.farm_tower_push:Get() then
		local tws = H.farm_enemy_towers(my_team, now)
		local w_ab = NPC.GetAbility(clone, "arc_warden_magnetic_field")
		local w_rdy = ui.farm_usage:Get("arc_warden_magnetic_field") and H.is_ability_ready(clone, w_ab)
		local mt_it = NPC.GetItem(clone, "item_manta", true)
		local mt_rdy = ui.farm_usage:Get("item_manta") and H.is_item_ready(clone, mt_it)
		for i = 1, #tws do
			local tw = tws[i]
			if tw.ent and Entity.IsAlive(tw.ent)
				and not (avoid_tw and H.dist2d_xy(tw.x, tw.y, avoid_tw.x, avoid_tw.y) <= 250)
				and not NPC.HasState(tw.ent, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
				and not NPC.HasModifier(tw.ent, "modifier_backdoor_protection_active")
				and not NPC.HasModifier(tw.ent, "modifier_fountain_glyph")
			then
				local tw_lane = (not auto_lanes) and lane_of_tw(tw) or nil
				if auto_lanes or (tw_lane and H.farm_lane_allowed(tw_lane)) then
					local d = H.dist2d_xy(cpos.x, cpos.y, tw.x, tw.y)
					local rem_arr = rem - (d / ms)
					if d < best_tw_d and rem_arr > 2.2 and H.farm_enemies_near_safe(tw.x, tw.y, 1350, now) == 0 then
						local tw_g = H.ground_pos(tw.x, tw.y)
						local ally_n = 0
						local al_u = NPCs.InRadius(tw_g, 920, my_team, Enum.TeamType.TEAM_FRIEND)
						for ai = 1, #al_u do
							local a = al_u[ai]
							if a and a ~= clone and Entity.IsAlive(a) and (NPC.IsLaneCreep(a) or NPC.IsIllusion(a)) then
								ally_n = ally_n + 1
								break
							end
						end
						if H.farm_tower_worth_siege(clone, tw.ent, ally_n, false, w_rdy, mt_rdy, rem_arr) then
							best_tw_d = d
							best_tw = tw_g
							best_tw_ent = tw.ent
						end
					end
				end
			end
		end
	end

	local fwd = nil
	if any_lane_allowed and (not skip_tower) and (not avoid_tw) then
		local march_lane = (cur_lane and H.farm_lane_allowed(cur_lane)) and cur_lane or nil
		if march_lane then
			local cand_fwd = H.farm_lane_forward_pos(cpos.x, cpos.y, my_team, march_lane)
			if cand_fwd and H.farm_enemies_near_safe(cand_fwd.x, cand_fwd.y, 1250, now) == 0
				and not H.farm_near_enemy_tower(cand_fwd.x, cand_fwd.y, 950, my_team, now)
			then
				fwd = cand_fwd
			end
		end
	end

	local lane_obj, lane_obj_d, lane_obj_kind = nil, 1e9, nil
	if best_tw and (not best_wave or best_wave_dist > 1400) then
		lane_obj, lane_obj_d, lane_obj_kind = best_tw, best_tw_d, "tower"
	elseif best_wave then
		lane_obj, lane_obj_d, lane_obj_kind = best_wave, best_wave_dist, "lane"
	elseif fwd then
		lane_obj, lane_obj_d, lane_obj_kind = fwd, H.dist2d(cpos, fwd), "lane_march"
	end

	local best_camp, best_camp_sc = nil, -1e12
	local best_side_camp, best_side_camp_sc = nil, -1e12
	local allow_side = (lane_obj ~= nil)
		and (lane_obj_kind ~= "tower" or lane_obj_d > 1400)
		and (lane_obj_kind ~= "lane" or lane_obj_d > 1100)
	if ui.farm_jungle and ui.farm_jungle:Get() and rem >= 3.8 then
		local allow_anc = (ui.farm_ancients and ui.farm_ancients:Get()) and (NPC.GetCurrentLevel(me) or 1) >= 13
		local seen_camps = {}
		local function eval_camp_cand(cx, cy, vis_bonus)
			local d_cl = H.dist2d_xy(cpos.x, cpos.y, cx, cy)
			if d_cl <= 2400 and (d_cl / ms) + 2.2 < rem
				and not H.farm_is_empty(cx, cy, now)
				and H.farm_enemies_near_safe(cx, cy, 1250, now) == 0
				and not H.farm_near_enemy_tower(cx, cy, 920, my_team, now)
			then
				local hyst = (prev_kind == "jungle" and prev_goal and H.dist2d_xy(cx, cy, prev_goal.x, prev_goal.y) <= 450) and 600 or 0
				local sc = vis_bonus - d_cl + hyst
				if sc > best_camp_sc then
					best_camp_sc = sc
					best_camp = H.ground_pos(cx, cy)
				end
				if allow_side and d_cl <= 1150 then
					local detour = math.max(0, d_cl + H.dist2d_xy(cx, cy, lane_obj.x, lane_obj.y) - lane_obj_d)
					if detour <= 680 then
						local ssc = vis_bonus - d_cl - detour * 0.65 + hyst
						if ssc > best_side_camp_sc then
							best_side_camp_sc = ssc
							best_side_camp = H.ground_pos(cx, cy)
						end
					end
				end
				return true
			end
			return false
		end
		local neuts = NPCs.GetAll(Enum.UnitTypeFlags.TYPE_CREEP)
		for i = 1, #neuts do
			local c = neuts[i]
			if c and Entity.IsAlive(c) and not Entity.IsDormant(c) and NPC.IsNeutral(c) and ((not NPC.IsAncient(c)) or allow_anc) then
				local nm = tostring(NPC.GetUnitName(c) or ""):lower()
				if not nm:find("roshan", 1, true) and not nm:find("miniboss", 1, true) then
					local cx, cy = Entity.GetAbsOriginXYZ(c)
					if eval_camp_cand(cx, cy, 450) then
						seen_camps[#seen_camps + 1] = { x = cx, y = cy }
					end
				end
			end
		end
		if Camps and type(Camps.GetAll) == "function" then
			local all_c = Camps.GetAll()
			for i = 1, #all_c do
				local camp = all_c[i]
				if camp then
					local is_anc = (Camp.GetType(camp) == 3)
					local is_clr = (type(Camp.IsKnownClear) == "function") and (Camp.IsKnownClear(camp) == true) or false
					if (not is_clr) and ((not is_anc) or allow_anc) then
						local cx, cy = H.farm_camp_center(camp)
						if cx and cy then
							local dup = false
							for si = 1, #seen_camps do
								if H.dist2d_xy(cx, cy, seen_camps[si].x, seen_camps[si].y) <= 450 then
									dup = true
									break
								end
							end
							if not dup then
								eval_camp_cand(cx, cy, 0)
							end
						end
					end
				end
			end
		end
	end

	local goal, gkind, lock_dur = nil, nil, 0
	if best_tw and (not best_wave or best_wave_dist > 1400) then
		goal, gkind, lock_dur = best_tw, "tower", 2.4
	elseif best_wave and best_wave_dist <= 1100 then
		goal, gkind, lock_dur = best_wave, "lane", 2.4
	elseif best_side_camp then
		goal, gkind, lock_dur = best_side_camp, "jungle", 3.0
	elseif best_wave then
		goal, gkind, lock_dur = best_wave, "lane", 2.4
	elseif fwd then
		goal, gkind, lock_dur = fwd, "lane_march", 1.2
	elseif best_camp then
		goal, gkind, lock_dur = best_camp, "jungle", 3.2
	end

	fm.macro_goal = goal
	fm.macro_kind = gkind
	fm.macro_ent = (gkind == "tower") and best_tw_ent or nil
	fm.macro_skip = skip_tower
	fm.macro_lock_until = goal and (now + lock_dur) or 0
	return goal, gkind
end

function H.eval_clone_threat(clone, near_enemies, rem)
	if #near_enemies == 0 then return "NONE", nil end
	local hp = Entity.GetHealth(clone) or 0
	local max_hp = math.max(1, Entity.GetMaxHealth(clone) or 1)
	local hp_pct = hp / max_hp
	local arm_m = math.max(0.25, NPC.GetArmorDamageMultiplier(clone) or 1.0)
	local mag_m = math.max(0.15, NPC.GetMagicalArmorDamageMultiplier(clone) or 0.75)
	local cl_ms = NPC.GetMoveSpeed(clone) or 310
	local my_dps = (NPC.GetTrueDamage(clone) or 60) / math.max(0.18, NPC.GetSecondsPerAttack(clone, false) or 0.7)

	local phys_dps_sum = 0
	local spell_burst_sum = 0
	local max_en_ms = 0
	local closest_d = 9999
	local best_tgt = near_enemies[1].e
	local best_sc = -1e9
	for i = 1, #near_enemies do
		local rec = near_enemies[i]
		local e = rec.e
		local d = rec.d
		if d < closest_d then closest_d = d end
		if (e.ms or 300) > max_en_ms then max_en_ms = e.ms or 300 end
		local edps = math.max(55, e.phys_dps or 60) * (d <= 650 and 1.15 or 0.85) + (e.has_gapclose and 35 or 0)
		phys_dps_sum = phys_dps_sum + edps
		if e.ent and Entity.IsNPC(e.ent)
			and not NPC.HasState(e.ent, Enum.ModifierState.MODIFIER_STATE_SILENCED)
			and (NPC.GetMana(e.ent) or 0) >= 120
		then
			local lvl = NPC.GetCurrentLevel(e.ent) or 6
			spell_burst_sum = spell_burst_sum + (lvl * 32) * (d <= 850 and 1.0 or 0.55)
		end
		local tsc = (1.0 - (e.hp_pct or 1)) * 600 - d * 0.45 - (e.hp or 1000) * 0.08
		if tsc > best_sc then
			best_sc = tsc
			best_tgt = e
		end
	end

	local phys_eff = phys_dps_sum * arm_m
	local magic_burst_eff = spell_burst_sum * mag_m
	local total_eff_dps = phys_eff + (magic_burst_eff / 2.6)
	local ttd = hp / math.max(1, total_eff_dps)
	local burst_lethal = (magic_burst_eff >= hp * 0.72)
	local has_blink = H.is_item_ready(clone, H.find_item(clone, "item_blink"))
	local has_glim = H.is_item_ready(clone, NPC.GetItem(clone, "item_glimmer_cape", true))
	local can_outrun = (cl_ms >= max_en_ms + 20 and closest_d >= 460)
	local cl_rooted = NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_ROOTED)
		or NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_TETHERED)
	local has_neut_esc = (ui.use_neutrals and ui.use_neutrals:Get()) and (not cl_rooted)
		and (H.is_item_ready(clone, NPC.GetItem(clone, "item_fallen_sky", true))
			or H.is_item_ready(clone, NPC.GetItem(clone, "item_flicker", true)))
	local has_escape = has_blink or has_glim or can_outrun or has_neut_esc

	local allow_fight = ui.farm_fight_1v1 and ui.farm_fight_1v1:Get()
	if rem <= 3.0 and (allow_fight or (ui.farm_last_stand and ui.farm_last_stand:Get()))
		and (not burst_lethal) and ttd > rem * 0.75
	then
		return "FIGHT", best_tgt
	end

	if allow_fight and not burst_lethal then
		if #near_enemies == 1 and hp_pct > 0.36 and ttd >= 3.2 and (my_dps * 1.15 >= phys_dps_sum or (best_tgt.hp_pct or 1) < 0.42) then
			return "FIGHT", best_tgt
		end
		if #near_enemies >= 2 and hp_pct > 0.55 and ttd >= 6.0 and my_dps >= phys_dps_sum * 0.85 then
			return "FIGHT", best_tgt
		end
	end

	if ui.farm_retreat_gank and ui.farm_retreat_gank:Get() then
		local trapped = (not has_escape) and (hp_pct < 0.34 or ttd < 2.3 or burst_lethal or closest_d < 340)
		if trapped and ui.farm_last_stand and ui.farm_last_stand:Get() then
			return "LAST_STAND", best_tgt
		end
		return "RETREAT", best_tgt
	end

	if allow_fight then
		return "FIGHT", best_tgt
	end
	return "NONE", nil
end

function H.farm_parallel_creep_offset(cpos, move_pos, my_team, detour_tw, now)
	if not cpos or not move_pos then return move_pos, false end
	local dx, dy = move_pos.x - cpos.x, move_pos.y - cpos.y
	local dist = math.sqrt(dx * dx + dy * dy)
	if dist < 160 then return move_pos, false end
	local fx, fy = dx / dist, dy / dist
	local lx, ly = -fy, fx
	local allies = NPCs.InRadius(cpos, 290, my_team, Enum.TeamType.TEAM_FRIEND)
	local block_cnt, sum_lat = 0, 0
	for i = 1, #allies do
		local a = allies[i]
		if a and Entity.IsAlive(a) and NPC.IsLaneCreep(a) then
			local ax, ay = Entity.GetAbsOriginXYZ(a)
			local rx, ry = ax - cpos.x, ay - cpos.y
			local along = rx * fx + ry * fy
			local lat = rx * lx + ry * ly
			if along >= -45 and along <= 255 and math.abs(lat) <= 95 then
				block_cnt = block_cnt + 1
				sum_lat = sum_lat + lat
			end
		end
	end
	if block_cnt == 0 then return move_pos, false end
	local fm = state.farm
	local side
	if math.abs(sum_lat) < 18 and fm.par_side and (now - (fm.par_side_at or -99)) <= 1.2 then
		side = fm.par_side
	else
		side = (sum_lat >= 0) and -1 or 1
	end
	local fwd = math.min(340, dist)
	local tws = H.farm_enemy_towers(my_team, now)
	local cands = {
		{ side, 135 },
		{ -side, 135 },
		{ side, 100 },
		{ -side, 100 },
	}
	for ci = 1, #cands do
		local s = cands[ci][1]
		local lat_d = cands[ci][2]
		local tx = cpos.x + fx * fwd + lx * s * lat_d
		local ty = cpos.y + fy * fwd + ly * s * lat_d
		local wx, wy = H.nearest_walkable_pos(tx, ty, 70)
		if wx then
			local ok = true
			if detour_tw and H.dist2d_xy(wx, wy, detour_tw.x, detour_tw.y) < 860 then
				ok = false
			end
			if ok then
				for ti = 1, #tws do
					local tw = tws[ti]
					if tw and H.dist2d_xy(wx, wy, tw.x, tw.y) < 860 and H.dist2d_xy(move_pos.x, move_pos.y, tw.x, tw.y) >= 860 then
						ok = false
						break
					end
				end
			end
			if ok then
				fm.par_side = s
				fm.par_side_at = now
				return H.ground_pos(wx, wy), true
			end
		end
	end
	return move_pos, false
end

function H.tick_clone_farm(me, clone, now)
	if not clone or not Entity.IsAlive(clone) then return false end
	H.prune_farm_caches(now)
	if H.is_unit_channelling(clone) or NPC.HasModifier(clone, "modifier_teleporting") then
		state.clone_mode_str = "AUTO FARM"
		return true
	end
	local cpos = H.get_pos(clone)
	if not cpos then return false end
	local my_team = Entity.GetTeamNum(me)
	local rem = H.double_remaining(clone, now)
	local atk_r = H.attack_range(clone)

	if ui.farm_tp_spark and ui.farm_tp_spark:Get() then
		local spark = NPC.GetAbility(clone, "arc_warden_spark_wraith")
		local can_sp = ui.farm_usage:Get("arc_warden_spark_wraith") and H.is_ability_ready(clone, spark, now)
		for k, tp_rec in pairs(state.enemy_tps) do
			if (not tp_rec) or now >= (tp_rec.expire or 0) then
				state.enemy_tps[k] = nil
			elseif tp_rec.pos then
				local d_tp = H.dist2d(cpos, tp_rec.pos)
				if d_tp <= 1950 then
					local t_left = (tp_rec.expire or now) - now
					if can_sp and not tp_rec.sparked and t_left <= 2.2 then
						if H.cast_pos(clone, spark, tp_rec.pos, now, "farm_tp_sp", nil) then
							tp_rec.sparked = true
							state.clone_mode_str = "RETREAT"
							return true
						end
					end
					if ui.farm_retreat_gank:Get() and d_tp <= 1150 then
						local fpos = H.fountain_pos(me)
						local dx, dy = fpos.x - cpos.x, fpos.y - cpos.y
						local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
						state.clone_mode_str = "RETREAT"
						H.move_unit(clone, H.ground_pos(cpos.x + (dx / dl) * 520, cpos.y + (dy / dl) * 520), now, false, 0.25)
						return true
					end
				end
			end
		end
	end

	local near_enemies = {}
	for i = 1, #state.enemy_list do
		local e = state.enemy_list[i]
		if e and e.ent and e.visible and not e.is_summon then
			local d = H.dist2d_xy(cpos.x, cpos.y, e.x, e.y)
			if d <= 1250 then
				near_enemies[#near_enemies + 1] = { e = e, d = d }
			end
		end
	end

	local stance, threat_e = H.eval_clone_threat(clone, near_enemies, rem)
	if stance == "RETREAT" then
		state.clone_mode_str = "RETREAT"
		if (now - (state.farm.gank_toast_at or 0)) >= 8.0 then
			state.farm.gank_toast_at = now
			H.push_toast("warn", L("arc_toast_gank_ttl"), L("arc_toast_gank_sub"), cpos, nil, "panorama/images/spellicons/arc_warden_tempest_double_png.vtex_c", 4.0, now)
		end
		if H.has_omnislash_or_duel(clone) then
			if H.try_single_field(clone, me, threat_e, now) then return true end
		end
		local glim = NPC.GetItem(clone, "item_glimmer_cape", true)
		if H.is_item_ready(clone, glim, now) then
			if H.cast_target(clone, glim, clone, now, "farm_glim") then
				state.combat.invis_hold_until[Entity.GetIndex(clone)] = now + 0.65
				return true
			end
		end
		if H.try_neutral_escape(clone, now, true) then
			return true
		end
		local fpos = H.fountain_pos(me)
		local dx, dy = fpos.x - cpos.x, fpos.y - cpos.y
		local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
		local bl = H.find_item(clone, "item_blink")
		if H.is_item_ready(clone, bl) then
			local cr = H.ability_range(clone, bl, 1200)
			local bx, by = cpos.x + (dx / dl) * (cr - 40), cpos.y + (dy / dl) * (cr - 40)
			if H.is_walkable(bx, by) and H.cast_pos(clone, bl, H.ground_pos(bx, by), now, "farm_ret_bl", nil) then
				return true
			end
		end
		H.move_unit(clone, H.ground_pos(cpos.x + (dx / dl) * 580, cpos.y + (dy / dl) * 580), now, false, 0.22)
		return true
	elseif (stance == "FIGHT" or stance == "LAST_STAND") and threat_e then
		state.clone_mode_str = (stance == "LAST_STAND") and "LAST STAND" or "COMBO"
		H.tick_combat_unit(clone, me, threat_e, now, true)
		H.tick_manta_block(me, clone, threat_e, now, "clone")
		return true
	end

	state.clone_mode_str = "AUTO FARM"
	local cl_invis = H.has_invis_or_fade(clone, now, true)
	local w_ab = NPC.GetAbility(clone, "arc_warden_magnetic_field")
	local w_ready = ui.farm_usage:Get("arc_warden_magnetic_field") and H.is_ability_ready(clone, w_ab, now)

	local field_buff_rem = 0
	for bmod, _ in pairs(K.FIELD_BUFF_SET) do
		local m = NPC.GetModifier(clone, bmod)
		if m then
			local mr = math.max(0, (Modifier.GetDieTime(m) or 0) - now)
			if mr > field_buff_rem then field_buff_rem = mr end
		end
	end
	local has_field_buff = field_buff_rem > 0
	local has_evasion_buff = NPC.HasModifier(clone, "modifier_arc_warden_magnetic_field_evasion") == true
	if (not cl_invis) and (not has_evasion_buff) and ui.farm_tower_deaggro and ui.farm_tower_deaggro:Get()
		and (now - (state.farm.deaggro_at or -999)) >= 1.15
	then
		local tws = Towers.InRadius(cpos, 960, my_team, Enum.TeamType.TEAM_ENEMY)
		local aggr_tw = nil
		if #tws > 0 then
			for i = 1, #tws do
				local tw = tws[i]
				if tw and Entity.IsAlive(tw) and Tower.GetAttackTarget(tw) == clone then
					aggr_tw = tw
					break
				end
			end
			if not aggr_tw then
				local dp = _G and _G["LIB_DAMAGE_PREDICTION"]
				if type(dp) == "table" and type(dp.attacked_by_tower) == "table" and dp.attacked_by_tower[clone] then
					local best_td = 1e9
					for i = 1, #tws do
						local tw = tws[i]
						if tw and Entity.IsAlive(tw) then
							local tp = H.get_pos(tw)
							local td = tp and H.dist2d(cpos, tp) or 1e9
							if td < best_td then
								best_td = td
								aggr_tw = tw
							end
						end
					end
				end
			end
		end
		if aggr_tw then
			local aggr_p = H.get_pos(aggr_tw)
			local has_tank = false
			if aggr_p then
				local clone_tw_d = H.dist2d(cpos, aggr_p)
				local tw_allies = NPCs.InRadius(aggr_p, 850, my_team, Enum.TeamType.TEAM_FRIEND)
				for i = 1, #tw_allies do
					local a = tw_allies[i]
					if a and a ~= clone and Entity.IsAlive(a) and (NPC.IsLaneCreep(a) or NPC.IsIllusion(a)) then
						local ap = H.get_pos(a)
						if ap then
							local ad = H.dist2d(aggr_p, ap)
							if ad <= 780 and ad <= clone_tw_d + 60 then
								has_tank = true
								break
							end
						end
					end
				end
			end
			if has_tank then
				local allies = NPCs.InRadius(cpos, 1600, my_team, Enum.TeamType.TEAM_FRIEND)
				local bait, bd = nil, 1e9
				local bait_il, bd_il = nil, 1e9
				for i = 1, #allies do
					local a = allies[i]
					if a and a ~= clone and Entity.IsAlive(a) and (NPC.IsLaneCreep(a) or NPC.IsIllusion(a)) then
						local ap = H.get_pos(a)
						if ap then
							local ahp_pct = (Entity.GetHealth(a) or 0) / math.max(1, Entity.GetMaxHealth(a) or 1)
							if ahp_pct >= 0.50 then
								local d_tw = aggr_p and H.dist2d(aggr_p, ap) or H.dist2d(cpos, ap)
								if NPC.IsLaneCreep(a) then
									if d_tw < bd then
										bd = d_tw
										bait = a
									end
								elseif d_tw < bd_il then
									bd_il = d_tw
									bait_il = a
								end
							end
						end
					end
				end
				local use_bait = bait or bait_il
				if use_bait and H.attack_unit(clone, use_bait, now, true) then
					state.farm.deaggro_at = now
					H.trace_decision(clone, "farm_deaggro", aggr_tw, "CAST", "creep_aclick", now)
					return true
				end
			end
			if field_buff_rem <= 0.7 and w_ready and (not has_field_buff) then
				local fpos = H.farm_solve_field_pos(me, clone, w_ab, my_team, now)
				if fpos and H.cast_pos(clone, w_ab, fpos, now, "farm_tw_def_w", nil) then
					return true
				end
			end
		end
	end

	if (not cl_invis) and ui.farm_usage:Get("item_hand_of_midas") then
		if H.try_auto_midas_unit(clone, my_team, now) then return true end
	end

	local allow_anc = (ui.farm_ancients and ui.farm_ancients:Get()) and (NPC.GetCurrentLevel(me) or 1) >= 13
	local near_u = NPCs.InRadius(cpos, 1380, my_team, Enum.TeamType.TEAM_ENEMY)
	local lane_creeps, neut_creeps = {}, {}
	local open_bldg, open_bldg_sc, open_bldg_d = nil, -1e9, 1e9
	for i = 1, #near_u do
		local c = near_u[i]
		if c and Entity.IsAlive(c) and not Entity.IsDormant(c)
			and not Entity.IsHero(c) and not NPC.IsCourier(c) and not NPC.IsWard(c)
			and not NPC.HasState(c, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
		then
			if NPC.IsStructure(c) then
				if ui.farm_tower_push and ui.farm_tower_push:Get()
					and not NPC.HasModifier(c, "modifier_backdoor_protection_active")
					and not NPC.HasModifier(c, "modifier_fountain_glyph")
				then
					local bnm = tostring(NPC.GetUnitName(c) or ""):lower()
					local pri = nil
					if bnm:find("fort", 1, true) then
						pri = 2200
					elseif bnm:find("tower", 1, true) and not bnm:find("watch_tower", 1, true) then
						pri = 1400
					elseif bnm:find("rax", 1, true) then
						pri = 1100
					end
					if pri then
						local bx, by = Entity.GetAbsOriginXYZ(c)
						local bd = H.dist2d_xy(cpos.x, cpos.y, bx, by)
						local bsc = pri - bd
						if bsc > open_bldg_sc then
							open_bldg_sc = bsc
							open_bldg_d = bd
							open_bldg = c
						end
					end
				end
			elseif NPC.IsLaneCreep(c) then
				lane_creeps[#lane_creeps + 1] = c
			elseif ui.farm_jungle:Get() and NPC.IsNeutral(c) and ((not NPC.IsAncient(c)) or allow_anc) then
				local nm = tostring(NPC.GetUnitName(c) or ""):lower()
				if not nm:find("roshan", 1, true) and not nm:find("miniboss", 1, true) then
					neut_creeps[#neut_creeps + 1] = c
				end
			end
		end
	end

	if (not open_bldg) and ui.farm_tower_push and ui.farm_tower_push:Get() then
		local tws = Towers.InRadius(cpos, 1450, my_team, Enum.TeamType.TEAM_ENEMY)
		for i = 1, #tws do
			local t = tws[i]
			if t and Entity.IsAlive(t)
				and not NPC.HasState(t, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
				and not NPC.HasModifier(t, "modifier_backdoor_protection_active")
				and not NPC.HasModifier(t, "modifier_fountain_glyph")
			then
				local tnm = tostring(NPC.GetUnitName(t) or ""):lower()
				if not tnm:find("watch_tower", 1, true) then
					local tx, ty = Entity.GetAbsOriginXYZ(t)
					local td = H.dist2d_xy(cpos.x, cpos.y, tx, ty)
					if td < open_bldg_d then
						open_bldg_d = td
						open_bldg = t
					end
				end
			end
		end
	end

	local ch_r = NPC.GetHullRadius and NPC.GetHullRadius(clone) or 0
	local bh_r = (open_bldg and NPC.GetHullRadius) and NPC.GetHullRadius(open_bldg) or 0
	local bldg_atk_r = open_bldg and (atk_r + ((ch_r and ch_r > 0) and ch_r or 24) + ((bh_r and bh_r > 0) and bh_r or 120) - 25) or atk_r

	if open_bldg and open_bldg_d <= bldg_atk_r + 140 and #lane_creeps > 0 then
		local bp = H.get_pos(open_bldg)
		local keep_lc = {}
		for i = 1, #lane_creeps do
			local c = lane_creeps[i]
			local cp = H.get_pos(c)
			if cp and (H.dist2d(cpos, cp) <= 720 or (bp and H.dist2d(bp, cp) <= 650)) then
				keep_lc[#keep_lc + 1] = c
			end
		end
		lane_creeps = keep_lc
	end
	local open_bldg_tp = open_bldg and H.get_pos(open_bldg) or nil
	local open_bldg_mt = NPC.GetItem(clone, "item_manta", true)
	local open_bldg_mt_ready = ui.farm_usage:Get("item_manta") and rem >= 2.2 and H.is_item_ready(clone, open_bldg_mt)
	local open_bldg_ally_n = 0
	if open_bldg_tp then
		local ally_near_tw = NPCs.InRadius(open_bldg_tp, 920, my_team, Enum.TeamType.TEAM_FRIEND)
		for i = 1, #ally_near_tw do
			local a = ally_near_tw[i]
			if a ~= clone and Entity.IsAlive(a) and (NPC.IsLaneCreep(a) or NPC.IsIllusion(a)) then
				open_bldg_ally_n = open_bldg_ally_n + 1
			end
		end
	end
	local atk_dmg_base = math.max(35, NPC.GetTrueDamage(clone) or 60)
	local open_bldg_siege = (open_bldg_tp ~= nil) and H.farm_tower_worth_siege(clone, open_bldg, open_bldg_ally_n, has_field_buff, w_ready, open_bldg_mt_ready, rem) or false
	if open_bldg_tp and (not open_bldg_siege) and open_bldg_ally_n == 0 and #lane_creeps > 0 then
		local safe_lc = {}
		for i = 1, #lane_creeps do
			local c = lane_creeps[i]
			local cp = H.get_pos(c)
			if cp and (H.dist2d(cp, open_bldg_tp) >= 820 or H.dist2d(cpos, cp) <= atk_r + 15) then
				safe_lc[#safe_lc + 1] = c
			end
		end
		lane_creeps = safe_lc
	end
	local bldg_nm = open_bldg and tostring(NPC.GetUnitName(open_bldg) or ""):lower() or ""
	local bldg_is_fort = bldg_nm:find("fort", 1, true) ~= nil
	local bldg_low = open_bldg and ((Entity.GetHealth(open_bldg) or 9999) <= math.max(380, atk_dmg_base * 2.5)) or false
	local prioritize_bldg = open_bldg_siege and open_bldg_d <= bldg_atk_r + 20 and (bldg_is_fort or bldg_low or has_field_buff)
	local pack = {}
	if (not cl_invis) and (not prioritize_bldg) then
		if #lane_creeps > 0 and #neut_creeps > 0 and (not open_bldg_siege) then
			local min_lc_d, min_nc_d = 1e9, 1e9
			for i = 1, #lane_creeps do
				local lp = H.get_pos(lane_creeps[i])
				if lp then
					local ld = H.dist2d(cpos, lp)
					if ld < min_lc_d then min_lc_d = ld end
				end
			end
			for i = 1, #neut_creeps do
				local np = H.get_pos(neut_creeps[i])
				if np then
					local nd = H.dist2d(cpos, np)
					if nd < min_nc_d then min_nc_d = nd end
				end
			end
			if min_nc_d <= atk_r + 60 and min_lc_d > atk_r + 220 then
				pack = neut_creeps
			else
				pack = lane_creeps
			end
		elseif #lane_creeps > 0 then
			pack = lane_creeps
		elseif (not open_bldg_siege) and #neut_creeps > 0 then
			pack = neut_creeps
		end
	end
	if (not cl_invis) and (not has_field_buff) and w_ready and (#pack > 0 or open_bldg_siege) then
		local near_tws = Towers.InRadius(cpos, 860, my_team, Enum.TeamType.TEAM_ENEMY)
		local nearest_pack_p, nearest_pack_d = nil, 1e9
		for pi = 1, #pack do
			local pp = H.get_pos(pack[pi])
			if pp then
				local pd = H.dist2d(cpos, pp)
				if pd < nearest_pack_d then
					nearest_pack_d = pd
					nearest_pack_p = pp
				end
			end
		end
		local can_hit_now = (nearest_pack_d <= atk_r + 15) or (open_bldg_siege and open_bldg_d <= bldg_atk_r + 20)
		for ti = 1, #near_tws do
			local tw = near_tws[ti]
			if tw and Entity.IsAlive(tw) then
				local twp = H.get_pos(tw)
				local hit_me = (Tower.GetAttackTarget(tw) == clone)
				local need_w = hit_me
				if (not need_w) and can_hit_now and twp and H.dist2d(cpos, twp) <= 735 then
					local tw_allies = NPCs.InRadius(twp, 860, my_team, Enum.TeamType.TEAM_FRIEND)
					local ally_tanks = 0
					for ai = 1, #tw_allies do
						local a = tw_allies[ai]
						if a and a ~= clone and Entity.IsAlive(a) and NPC.IsLaneCreep(a) then
							ally_tanks = ally_tanks + 1
							break
						end
					end
					if ally_tanks == 0 then need_w = true end
				end
				if need_w then
					local f_tgt = nearest_pack_p or open_bldg_tp or twp
					local fpos = H.farm_solve_field_pos(me, clone, w_ab, my_team, now, f_tgt)
					if fpos and H.cast_pos(clone, w_ab, fpos, now, "farm_tw_def_w", nil) then
						return true
					end
					break
				end
			end
		end
	end
	if #pack > 0 then
		local is_jungle_pack = (#neut_creeps > 0 and pack == neut_creeps)
		state.farm.stuck_at = 0
		state.farm.stuck_dist = 1e9
		state.farm.scout_edge_at = 0
		if not is_jungle_pack then
			local st_l = H.farm_project_lane(cpos.x, cpos.y, state.farm.lane_lock, nil, my_team)
			if st_l and st_l.gap <= 1450 then state.farm.lane_lock = st_l.lane end
		end
		if ui.farm_usage:Get("item_shivas_guard") and #pack >= 3 then
			local sh = NPC.GetItem(clone, "item_shivas_guard", true)
			if H.is_item_ready(clone, sh) then
				local close_n = 0
				for i = 1, #pack do
					if H.dist2d(cpos, H.get_pos(pack[i])) <= 700 then close_n = close_n + 1 end
				end
				if close_n >= 3 and H.cast_no_target(clone, sh, now, "farm_shiva", nil) then return true end
			end
		end
		if ui.farm_usage:Get("item_mjollnir") then
			local mj = NPC.GetItem(clone, "item_mjollnir", true)
			if H.is_item_ready(clone, mj) and not NPC.HasModifier(clone, "modifier_item_mjollnir_static") then
				local target_mj = clone
				local allies = NPCs.InRadius(cpos, 750, my_team, Enum.TeamType.TEAM_FRIEND)
				for i = 1, #allies do
					local a = allies[i]
					if a and a ~= clone and Entity.IsAlive(a) and NPC.IsLaneCreep(a) and not NPC.IsRanged(a)
						and not NPC.HasModifier(a, "modifier_item_mjollnir_static")
					then
						target_mj = a
						break
					end
				end
				if H.cast_target(clone, mj, target_mj, now, "farm_mj") then return true end
			end
		end
		local atk_dmg = atk_dmg_base
		local spa = NPC.GetSecondsPerAttack(clone, false) or 0
		local eff_spa = (spa > 0.12) and spa or 0.70
		local my_dps = atk_dmg / eff_spa
		local early_mid = H.farm_is_early_mid(clone, atk_dmg, spa)
		local in_r_cnt, in_r_hp, min_pk_d = 0, 0, 1e9
		local best_pp, best_pd = nil, 1e9
		for i = 1, #pack do
			local pp = H.get_pos(pack[i])
			if pp then
				local pd = H.dist2d(cpos, pp)
				if pd < min_pk_d then min_pk_d = pd end
				if pd <= atk_r + 35 then
					in_r_cnt = in_r_cnt + 1
					in_r_hp = in_r_hp + (Entity.GetHealth(pack[i]) or 0)
				end
				if pd < best_pd then
					best_pd = pd
					best_pp = pp
				end
			end
		end
		local clear_eta = in_r_hp / math.max(1, my_dps)
		if ui.farm_usage:Get("item_manta") and min_pk_d <= atk_r + 120
			and (((not is_jungle_pack) and #lane_creeps >= 3 and rem >= 3.5)
				or (is_jungle_pack and #neut_creeps >= 2 and in_r_hp >= 1100 and rem >= 4.5))
		then
			local mt = NPC.GetItem(clone, "item_manta", true)
			if H.is_item_ready(clone, mt) and H.cast_no_target(clone, mt, now, "farm_manta", nil) then return true end
		end
		local cl_hp_pct = (Entity.GetHealth(clone) or 0) / math.max(1, Entity.GetMaxHealth(clone) or 1)
		if ui.use_neutrals and ui.use_neutrals:Get() and rem >= 4.0 and cl_hp_pct > 0.20 and min_pk_d <= atk_r + 120
			and (((not is_jungle_pack) and #lane_creeps >= 3) or (is_jungle_pack and in_r_hp >= 1100))
		then
			local rp = NPC.GetItem(clone, "item_riftshadow_prism", true)
			if H.is_item_ready(clone, rp, now) and H.cast_no_target(clone, rp, now, "farm_prism", nil) then
				state.last_manta_cast_clone = now
				return true
			end
		end
		if ui.use_neutrals and ui.use_neutrals:Get() and ui.farm_usage:Get("item_demonicon") then
			local dm = NPC.GetItem(clone, "item_demonicon", true)
			if H.is_item_ready(clone, dm, now) and H.cast_no_target(clone, dm, now, "farm_demo", nil) then return true end
		end
		local tw_excl_r = is_jungle_pack and 1400 or 2400
		if w_ready and (not has_field_buff) and rem >= 4.2 and open_bldg == nil
			and not H.farm_near_enemy_tower(cpos.x, cpos.y, tw_excl_r, my_team, now)
		then
			local want_wave_w = (is_jungle_pack and in_r_cnt >= 2 and in_r_hp >= 850 and clear_eta >= 3.0)
				or ((not is_jungle_pack) and #lane_creeps >= 3 and ((early_mid and in_r_cnt >= 3 and in_r_hp >= 950 and clear_eta >= 4.2) or (in_r_cnt >= 5 and in_r_hp >= 1500 and clear_eta >= 3.5)))
			if want_wave_w then
				local fpos = H.farm_solve_field_pos(me, clone, w_ab, my_team, now, best_pp)
				if fpos and H.cast_pos(clone, w_ab, fpos, now, "farm_wave_w", nil) then
					return true
				end
			end
		end

		local spark = NPC.GetAbility(clone, "arc_warden_spark_wraith")
		local can_spark = ui.farm_usage:Get("arc_warden_spark_wraith") and (not H.is_winding_up(clone, now)) and H.is_ability_ready(clone, spark)
		local sp_cr = can_spark and H.ability_range(clone, spark, 2000) or 0
		local best_c, best_sc = nil, -1e9
		local sp_tgt, sp_cp, sp_dmg, sp_hp = nil, nil, 0, 0
		for i = 1, #pack do
			local c = pack[i]
			local cp = H.get_pos(c)
			local d = cp and H.dist2d(cpos, cp) or 9999
			local hp = Entity.GetHealth(c) or 0
			local am = NPC.GetArmorDamageMultiplier(c) or 1.0
			local my_hit = atk_dmg * am
			local eta = 0.25 + d / 900
			local pend = H.farm_incoming_dmg(c, now + eta + 0.15, now)
			local rem_hp = hp - pend
			if rem_hp > 0 then
				local is_rng = H.is_ranged_lane_creep(c)
				local is_flg = H.is_flagbearer_creep(c)
				local is_sg = H.is_siege_lane_creep(c)
				local c_static = (not NPC.IsRunning(c)) or NPC.IsAttacking(c)
				local idx_c = Entity.GetIndex(c)
				if can_spark and ui.farm_spark_ranged and ui.farm_spark_ranged:Get()
					and c_static and (is_rng or is_flg) and d <= sp_cr and rem > 2.4
					and (early_mid or d > atk_r + 60)
				then
					local sdmg = H.spark_damage(clone, spark, c)
					if not state.farm.pending_spark[idx_c] and rem_hp > my_hit * 1.15 and rem_hp <= sdmg + my_hit * 2.2 then
						if H.cast_pos(clone, spark, cp, now, "farm_sp", c) then
							local act_delay = H.ability_sv(spark, "base_activation_delay", 1.5)
							local cp_s = math.max(0, Ability.GetCastPoint(spark) or 0)
							state.farm.pending_spark[idx_c] = { dmg = sdmg, land_at = now + act_delay + cp_s + 0.25, expire = now + 2.8 }
							return true
						end
					end
				end
				if can_spark and (is_jungle_pack or early_mid) and c_static and d <= atk_r + 260 and rem > 2.5
					and clear_eta >= 2.2 and not state.farm.pending_spark[idx_c] and rem_hp > my_hit * 2.2
				then
					local sdmg = H.spark_damage(clone, spark, c)
					local sp_rf_ok = (ui.farm_spark_ranged == nil) or ui.farm_spark_ranged:Get()
					local worth_sp = is_jungle_pack or is_sg or (sp_rf_ok and (is_flg or is_rng)) or (rem_hp >= sdmg * 0.65)
					if worth_sp and rem_hp > sp_hp then
						sp_hp = rem_hp
						sp_tgt = c
						sp_cp = cp
						sp_dmg = sdmg
					end
				end
				local sc = -d * 0.25
				if d > atk_r + 10 then
					sc = sc - 950
					if open_bldg_tp and (not open_bldg_siege) and cp and H.dist2d(cp, open_bldg_tp) < 820 then
						sc = sc - 1400
					end
				end
				if has_field_buff and d <= atk_r + 15 then
					sc = sc + 3500
				end
				if rem_hp <= my_hit * 1.12 then
					sc = sc + 1600
				end
				if is_rng then sc = sc + 650 end
				if is_flg then sc = sc + 500 end
				sc = sc - (rem_hp * 0.4)
				if sc > best_sc then
					best_sc = sc
					best_c = c
				end
			end
		end
		if sp_tgt and sp_cp then
			if H.cast_pos(clone, spark, sp_cp, now, "farm_sp_fast", sp_tgt) then
				local act_delay = H.ability_sv(spark, "base_activation_delay", 1.5)
				local cp_s = math.max(0, Ability.GetCastPoint(spark) or 0)
				state.farm.pending_spark[Entity.GetIndex(sp_tgt)] = { dmg = sp_dmg, land_at = now + act_delay + cp_s + 0.25, expire = now + 2.8 }
				return true
			end
		end
		local lc_keep = state.farm.locked_creep
		if lc_keep and lc_keep ~= best_c and H.is_winding_up(clone, now) then
			for i = 1, #pack do
				if pack[i] == lc_keep and Entity.IsAlive(lc_keep) then
					local lcp = H.get_pos(lc_keep)
					if lcp and H.dist2d(cpos, lcp) <= atk_r + 25 then
						best_c = lc_keep
					end
					break
				end
			end
		end
		if best_c then
			local bp = H.get_pos(best_c)
			if is_jungle_pack and bp then
				local ncx, ncy = bp.x, bp.y
				if Camps and type(Camps.InRadius) == "function" then
					local near_c = Camps.InRadius(bp, 450)
					local best_cd = 1e9
					for ci = 1, #near_c do
						local cx, cy = H.farm_camp_center(near_c[ci])
						if cx and cy then
							local cd = H.dist2d_xy(bp.x, bp.y, cx, cy)
							if cd < best_cd then
								best_cd = cd
								ncx, ncy = cx, cy
							end
						end
					end
				end
				state.farm.clearing_neut_x = ncx
				state.farm.clearing_neut_y = ncy
				state.farm.clearing_neut_at = now
			end
			local d_best = bp and H.dist2d(cpos, bp) or 9999
			if bp and ((has_field_buff and d_best > atk_r + 20) or ((not has_field_buff) and d_best > atk_r + 5)) then
				local keep_r = is_jungle_pack and math.max(220, atk_r - 85) or math.max(180, atk_r - 75)
				local st_c = H.farm_standoff_pos(cpos, bp, keep_r)
				H.move_unit(clone, st_c or bp, now, false, 0.24)
			else
				state.farm.locked_creep = best_c
				H.attack_unit(clone, best_c, now)
			end
			H.farm_command_clone_illusions(me, clone, best_c, nil, now, open_bldg_siege and open_bldg or nil)
			return true
		end
	else
		local fm = state.farm
		if (not cl_invis) and #neut_creeps == 0 and fm.clearing_neut_x
			and (now - (fm.clearing_neut_at or -99)) <= 1.2
			and H.dist2d_xy(cpos.x, cpos.y, fm.clearing_neut_x, fm.clearing_neut_y) <= math.max(420, atk_r + 60)
		then
			local npos_g = H.ground_pos(fm.clearing_neut_x, fm.clearing_neut_y)
			local vis_ok = (not (FogOfWar and type(FogOfWar.IsPointVisible) == "function")) or FogOfWar.IsPointVisible(npos_g)
			if not vis_ok and Camps and type(Camps.InRadius) == "function" and type(Camp.IsKnownClear) == "function" then
				local nc_l = Camps.InRadius(npos_g, 300)
				for ci = 1, #nc_l do
					if Camp.IsKnownClear(nc_l[ci]) == true then
						vis_ok = true
						break
					end
				end
			end
			if vis_ok then
				local wait_s = H.clamp(60 - (H.dota_time() % 60) + 1.5, 2.0, 61.0)
				H.farm_mark_empty(fm.clearing_neut_x, fm.clearing_neut_y, wait_s, now)
				if fm.macro_kind == "jungle" and fm.macro_goal
					and H.dist2d_xy(fm.macro_goal.x, fm.macro_goal.y, fm.clearing_neut_x, fm.clearing_neut_y) <= 520
				then
					fm.macro_goal = nil
					fm.macro_kind = nil
					fm.macro_ent = nil
					fm.macro_lock_until = 0
					fm.macro_at = -999
					fm.scout_edge_at = 0
				end
				fm.clearing_neut_x = nil
				fm.clearing_neut_y = nil
				fm.clearing_neut_at = -99
			end
		end
	end

	local skip_tower_macro = false
	if (not cl_invis) and open_bldg_tp then
		if open_bldg_siege then
			state.farm.stuck_at = 0
			state.farm.stuck_dist = 1e9
			state.farm.skip_tw_until = 0
			state.farm.avoid_tw_pos = nil
			state.farm.avoid_tw_until = 0
			local st_t = H.farm_project_lane(open_bldg_tp.x, open_bldg_tp.y, state.farm.lane_lock, nil, my_team)
			if st_t and st_t.gap <= 1450 then state.farm.lane_lock = st_t.lane end
			if w_ready and (not has_field_buff) and open_bldg_d <= bldg_atk_r + 20 then
				local fpos = H.farm_solve_field_pos(me, clone, w_ab, my_team, now, open_bldg_tp)
				if fpos and H.cast_pos(clone, w_ab, fpos, now, "farm_tw_w", nil) then
					return true
				end
			end
			if open_bldg_mt_ready and open_bldg_d <= bldg_atk_r + 20 then
				if H.cast_no_target(clone, open_bldg_mt, now, "farm_tw_mt", nil) then
					return true
				end
			end
			if ui.use_neutrals and ui.use_neutrals:Get() and ui.farm_usage:Get("item_demonicon") and open_bldg_d <= bldg_atk_r + 120 then
				local dm = NPC.GetItem(clone, "item_demonicon", true)
				if H.is_item_ready(clone, dm, now) and H.cast_no_target(clone, dm, now, "farm_tw_demo", nil) then
					return true
				end
			end
			if ui.use_neutrals and ui.use_neutrals:Get() and rem >= 4.0 and open_bldg_d <= bldg_atk_r + 20 then
				local cl_hp_pct = (Entity.GetHealth(clone) or 0) / math.max(1, Entity.GetMaxHealth(clone) or 1)
				if cl_hp_pct > 0.20 then
					local rp = NPC.GetItem(clone, "item_riftshadow_prism", true)
					if H.is_item_ready(clone, rp, now) and H.cast_no_target(clone, rp, now, "farm_tw_prism", nil) then
						state.last_manta_cast_clone = now
						return true
					end
				end
			end
			if ui.use_neutrals and ui.use_neutrals:Get()
				and (not has_field_buff)
				and open_bldg_d > bldg_atk_r + 120
				and open_bldg_d <= 1250
				and (open_bldg_ally_n >= 1 or bldg_low)
				and not NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_ROOTED)
				and not NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_TETHERED)
				and H.count_enemies_near(open_bldg_tp.x, open_bldg_tp.y, 1400) == 0
			then
				local fs = NPC.GetItem(clone, "item_fallen_sky", true)
				if H.is_item_ready(clone, fs, now) then
					local dx, dy = cpos.x - open_bldg_tp.x, cpos.y - open_bldg_tp.y
					local dl = math.max(1, open_bldg_d)
					local pull = math.min(230, dl * 0.5)
					local lx = open_bldg_tp.x + (dx / dl) * pull
					local ly = open_bldg_tp.y + (dy / dl) * pull
					local wx, wy = H.nearest_walkable_pos(lx, ly, 120)
					if wx and H.dist2d_xy(wx, wy, open_bldg_tp.x, open_bldg_tp.y) <= 270 then
						lx, ly = wx, wy
					end
					local ef_x = (my_team == 3) and -7150 or 7050
					local ef_y = (my_team == 3) and -6650 or 6500
					local fs_safe = H.is_walkable(lx, ly)
						and H.dist2d_xy(lx, ly, ef_x, ef_y) > 1200
						and H.dist2d_xy(cpos.x, cpos.y, lx, ly) <= H.ability_range(clone, fs, 1200)
					if fs_safe then
						local tws = H.farm_enemy_towers(my_team, now)
						for ti = 1, #tws do
							local tw = tws[ti]
							if tw and tw.ent ~= open_bldg and H.dist2d_xy(lx, ly, tw.x, tw.y) <= 840 then
								fs_safe = false
								break
							end
						end
					end
					if fs_safe and H.cast_pos(clone, fs, H.ground_pos(lx, ly), now, "farm_tw_fs", open_bldg) then
						return true
					end
				end
			end
			if open_bldg_d > bldg_atk_r + 20 then
				local st_b = H.farm_standoff_pos(cpos, open_bldg_tp, math.max(220, bldg_atk_r - 45))
				H.move_unit(clone, st_b or open_bldg_tp, now, false, 0.25)
			else
				H.attack_unit(clone, open_bldg, now)
			end
			H.farm_command_clone_illusions(me, clone, open_bldg, nil, now, open_bldg_siege and open_bldg or nil)
			return true
		else
			skip_tower_macro = true
			state.farm.avoid_tw_pos = { x = open_bldg_tp.x, y = open_bldg_tp.y }
			state.farm.avoid_tw_until = now + 4.5
			if open_bldg_d < 860 then
				state.farm.skip_tw_until = now + 1.2
			end
			local ret_r = (now < (state.farm.skip_tw_until or 0)) and 980 or 860
			if open_bldg_d < ret_r then
				local dx, dy = cpos.x - open_bldg_tp.x, cpos.y - open_bldg_tp.y
				local dl = math.max(1, open_bldg_d)
				H.move_unit(clone, H.ground_pos(open_bldg_tp.x + (dx / dl) * 1010, open_bldg_tp.y + (dy / dl) * 1010), now, false, 0.25)
				return true
			end
		end
	end

	if (not cl_invis) and ui.farm_auto_rune and ui.farm_auto_rune:Get() and Runes and type(Runes.GetAll) == "function" then
		local runes = Runes.GetAll()
		local w_ab = NPC.GetAbility(clone, "arc_warden_magnetic_field")
		local can_pull = ui.farm_usage:Get("arc_warden_magnetic_field")
			and H.is_ability_ready(clone, w_ab)
			and open_bldg == nil
			and not H.farm_near_enemy_tower(cpos.x, cpos.y, 1750, my_team, now)
		local pull_r = H.ability_sv(w_ab, "rune_pull_radius", 800)
		local cr_w = can_pull and H.ability_range(clone, w_ab, 900) or 900
		local max_pull_step = math.min(cr_w - 30, 300)
		local best_pull_r, best_pull_pos = nil, nil
		local recent_pull = (now - (state.farm.pulled_rune_at or -99)) < 2.4
		local best_walk_r, best_walk_d = nil, recent_pull and 520 or 380
		for i = 1, #runes do
			local rn = runes[i]
			if rn and Entity.IsEntity(rn) and not Entity.IsDormant(rn) then
				local rp = H.get_pos(rn)
				if rp and H.count_enemies_near(rp.x, rp.y, 1000) == 0 then
					local d = H.dist2d(cpos, rp)
					if d < best_walk_d then
						if recent_pull or not H.is_rune_being_pulled(rp, pull_r, now, true, me, clone) then
							best_walk_d = d
							best_walk_r = rn
						end
					elseif can_pull and d <= max_pull_step + pull_r - 90 and not best_pull_r then
						if not H.is_rune_being_pulled(rp, pull_r, now, false, me, clone) then
							local dx, dy = rp.x - cpos.x, rp.y - cpos.y
							local step = math.max(0, math.min(max_pull_step, d - (pull_r - 90)))
							local cx = cpos.x + (dx / math.max(1, d)) * step
							local cy = cpos.y + (dy / math.max(1, d)) * step
							if H.dist2d_xy(cx, cy, rp.x, rp.y) <= pull_r - 35 then
								best_pull_r = rn
								best_pull_pos = H.ground_pos(cx, cy)
							end
						end
					end
				end
			end
		end
		if best_walk_r then
			state.clone_mode_str = "RUNE"
			H.pickup_rune_unit(clone, best_walk_r, now)
			return true
		elseif best_pull_r and best_pull_pos then
			if H.cast_pos(clone, w_ab, best_pull_pos, now, "farm_rune_w", nil) then
				state.farm.pulled_rune_at = now
				state.farm.pulled_rune_pos = { x = best_pull_pos.x, y = best_pull_pos.y }
				H.record_rune_pull(best_pull_pos.x, best_pull_pos.y, now, true)
				state.clone_mode_str = "RUNE"
				return true
			end
		end
	end

	local skip_tp_linger = (state.capture ~= nil)
	if (not skip_tp_linger) and now < (state.combat.after_until or 0) and state.combat.after_target then
		local at = state.combat.after_target
		if Entity.IsNPC(at) and Entity.IsAlive(at) then
			if not Entity.IsDormant(at) then
				local ap = H.get_pos(at)
				if ap and H.dist2d(cpos, ap) <= 2200 then
					skip_tp_linger = true
				end
			else
				local ae = state.enemies[Entity.GetIndex(at)]
				if ae and (now - (ae.last_seen_at or 0)) <= 2.0 and H.dist2d_xy(cpos.x, cpos.y, ae.x, ae.y) <= 2200 then
					skip_tp_linger = true
				end
			end
		end
	end
	if (not skip_tp_linger) and H.farm_try_tp(me, clone, rem, nil, now) then
		return true
	end

	local goal, gkind = H.farm_pick_macro_goal(me, clone, rem, now, skip_tower_macro)
	if goal then
		local dg = H.dist2d(cpos, goal)
		local fm = state.farm
		local detour_tw = (skip_tower_macro and open_bldg_tp) or ((fm.avoid_tw_pos and now < (fm.avoid_tw_until or 0)) and fm.avoid_tw_pos or nil)
		local j_goal_vis = true
		if gkind == "jungle" then
			if cl_invis then
				fm.scout_edge_at = 0
				fm.stuck_at = 0
				fm.stuck_dist = 1e9
			else
				j_goal_vis = (not (FogOfWar and type(FogOfWar.IsPointVisible) == "function")) or FogOfWar.IsPointVisible(goal)
				if #neut_creeps == 0 and ((j_goal_vis and dg <= 340) or dg <= 190) then
					if (fm.scout_edge_at or 0) <= 0 then
						fm.scout_edge_at = now
					end
				elseif dg > 380 or ((not j_goal_vis) and dg > 200) then
					fm.scout_edge_at = 0
				end
				local arrived_empty = (#neut_creeps == 0)
					and ((dg <= 185 and (j_goal_vis or ((fm.scout_edge_at or 0) > 0 and (now - fm.scout_edge_at) >= 0.25)))
						or (dg <= 340 and j_goal_vis and (fm.scout_edge_at or 0) > 0 and (now - fm.scout_edge_at) >= 0.35))
				local same_j = H.dist2d_xy(goal.x, goal.y, fm.stuck_x or 0, fm.stuck_y or 0) <= 200
				local stuck_j = false
				local stuck_lim = j_goal_vis and 2.0 or 3.0
				if same_j then
					if (fm.stuck_at or 0) <= 0 or dg < (fm.stuck_dist or 1e9) - 50 then
						fm.stuck_dist = dg
						fm.stuck_at = now
					elseif (now - fm.stuck_at) >= stuck_lim then
						stuck_j = true
					end
				else
					fm.stuck_x = goal.x
					fm.stuck_y = goal.y
					fm.stuck_dist = dg
					fm.stuck_at = now
				end
				if arrived_empty or stuck_j then
					local wait_s = arrived_empty and H.clamp(60 - (H.dota_time() % 60) + 1.5, 2.0, 61.0) or 12.0
					H.farm_mark_empty(goal.x, goal.y, wait_s, now)
					fm.macro_goal = nil
					fm.macro_kind = nil
					fm.macro_ent = nil
					fm.macro_lock_until = 0
					fm.macro_at = -999
					fm.scout_edge_at = 0
					fm.stuck_at = 0
					fm.stuck_dist = 1e9
					goal, gkind = H.farm_pick_macro_goal(me, clone, rem, now, skip_tower_macro)
					if not goal then return false end
					dg = H.dist2d(cpos, goal)
					if gkind == "jungle" then
						j_goal_vis = (not (FogOfWar and type(FogOfWar.IsPointVisible) == "function")) or FogOfWar.IsPointVisible(goal)
					end
				end
			end
		else
			fm.stuck_at = 0
			fm.stuck_dist = 1e9
			fm.scout_edge_at = 0
			if dg <= 260 then
				if gkind == "lane" and #lane_creeps == 0 then
					H.farm_mark_wave_empty(goal.x, goal.y, 8.0, now)
				end
				local prev_g = goal
				fm.macro_goal = nil
				fm.macro_kind = nil
				fm.macro_ent = nil
				fm.macro_lock_until = 0
				fm.macro_at = -999
				goal, gkind = H.farm_pick_macro_goal(me, clone, rem, now, skip_tower_macro)
				if (not goal) or H.dist2d(goal, prev_g) <= 260 then return false end
				dg = H.dist2d(cpos, goal)
			end
		end
		if ui.farm_usage:Get("item_blink") and dg >= 780
			and not NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_ROOTED)
			and not NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_MUTED)
		then
			local bl = H.find_item(clone, "item_blink")
			if H.is_item_ready(clone, bl) then
				local cr = H.ability_range(clone, bl, 1200)
				local bl_keep = (gkind == "jungle") and math.max(360, atk_r - 120) or ((gkind == "tower") and math.max(720, atk_r + 80) or 260)
				local step = math.min(cr - 35, dg - bl_keep)
				if step >= 420 then
					local dx, dy = goal.x - cpos.x, goal.y - cpos.y
					local bx, by = cpos.x + (dx / dg) * step, cpos.y + (dy / dg) * step
					local wx, wy = H.nearest_walkable_pos(bx, by, 140)
					if wx and H.dist2d_xy(cpos.x, cpos.y, wx, wy) <= cr and H.farm_enemies_near_safe(wx, wy, 1100, now) == 0 then
						local bl_ok = true
						if detour_tw then
							local qx, qy = H.closest_on_seg_2d(detour_tw.x, detour_tw.y, cpos.x, cpos.y, wx, wy)
							if H.dist2d_xy(detour_tw.x, detour_tw.y, qx, qy) < 840 or H.dist2d_xy(wx, wy, detour_tw.x, detour_tw.y) < 920 then
								bl_ok = false
							end
						end
						if bl_ok then
							local bl_tws = H.farm_enemy_towers(my_team, now)
							local allow_tgt_tw = (gkind == "tower") and (not skip_tower_macro) and fm.macro_ent
							for ti = 1, #bl_tws do
								local tw = bl_tws[ti]
								if tw and H.dist2d_xy(wx, wy, tw.x, tw.y) < 900 then
									if not (allow_tgt_tw and tw.ent == allow_tgt_tw and H.dist2d_xy(wx, wy, goal.x, goal.y) >= math.max(720, atk_r + 80)) then
										bl_ok = false
										break
									end
								end
							end
						end
						if bl_ok and H.cast_pos(clone, bl, H.ground_pos(wx, wy), now, "farm_bl", nil) then
							return true
						end
					end
				end
			end
		end
		local move_pos = nil
		if gkind == "jungle" then
			if not j_goal_vis then
				if dg > 130 then
					move_pos = H.farm_standoff_pos(cpos, goal, 110)
				end
			elseif dg > 260 then
				move_pos = H.farm_standoff_pos(cpos, goal, 220)
			end
		elseif gkind == "tower" then
			local tw_keep = math.max(660, atk_r + 45)
			if dg > tw_keep then
				move_pos = H.farm_standoff_pos(cpos, goal, tw_keep)
			end
		elseif dg > 200 then
			move_pos = H.farm_standoff_pos(cpos, goal, 200)
		end
		if move_pos then
			local detoured = false
			if detour_tw then
				local qx, qy = H.closest_on_seg_2d(detour_tw.x, detour_tw.y, cpos.x, cpos.y, move_pos.x, move_pos.y)
				if H.dist2d_xy(detour_tw.x, detour_tw.y, qx, qy) < 840 then
					local rx, ry = cpos.x - detour_tw.x, cpos.y - detour_tw.y
					local rl = math.max(1, math.sqrt(rx * rx + ry * ry))
					rx, ry = rx / rl, ry / rl
					local tx1, ty1 = -ry, rx
					local tx2, ty2 = ry, -rx
					local gdx, gdy = move_pos.x - cpos.x, move_pos.y - cpos.y
					local dot1 = tx1 * gdx + ty1 * gdy
					local dot2 = tx2 * gdx + ty2 * gdy
					local sx, sy = (dot1 >= dot2) and tx1 or tx2, (dot1 >= dot2) and ty1 or ty2
					local tries = {
						{ sx, sy, 980 },
						{ -sx, -sy, 980 },
						{ sx, sy, 1060 },
						{ -sx, -sy, 1060 },
					}
					for ti = 1, #tries do
						local tr = tries[ti]
						local wx = detour_tw.x + (rx * 0.55 + tr[1] * 0.84) * tr[3]
						local wy = detour_tw.y + (ry * 0.55 + tr[2] * 0.84) * tr[3]
						local nx, ny = H.nearest_walkable_pos(wx, wy, 160)
						if nx and H.dist2d_xy(nx, ny, detour_tw.x, detour_tw.y) >= 860 then
							move_pos = H.ground_pos(nx, ny)
							detoured = true
							break
						end
					end
					if not detoured then
						move_pos = H.ground_pos(detour_tw.x + rx * 1010, detour_tw.y + ry * 1010)
						detoured = true
					end
				end
			end
			local par_used = false
			if (not detoured) and (gkind == "lane" or gkind == "tower") then
				move_pos, par_used = H.farm_parallel_creep_offset(cpos, move_pos, my_team, detour_tw, now)
			end
			H.move_unit(clone, move_pos, now, false, 0.35, (not detoured) and (not par_used) and (dg > 1100))
		end
		H.farm_command_clone_illusions(me, clone, nil, goal, now, open_bldg_siege and open_bldg or nil)
		return true
	end
	H.log_dbg("AutoFarm: no macro goal found (rem=" .. string.format("%.1f", rem) .. ")")
	return false
end

function H.tick_save_me(me, clone, now)
	if not me or not Entity.IsAlive(me) then return false end
	local mpos = H.get_pos(me)
	if not mpos then return false end
	local midx = Entity.GetIndex(me)
	local hp = Entity.GetHealth(me) or 0
	local max_hp = math.max(1, Entity.GetMaxHealth(me) or 1)
	local hp_pct = (hp / max_hp) * 100
	local inc = H.get_incoming_dmg(me, 1.0, now)
	local near = H.count_enemies_near(mpos.x, mpos.y, 900)
	local key_down = ui.save_me_key and ui.save_me_key:IsDown() and not Input.IsInputCaptured()
	local auto_need = false
	if (not key_down) and ui.save_auto and ui.save_auto:Get() and clone then
		local thr = ui.save_hp_pct and ui.save_hp_pct:Get() or 38
		local fpos = H.fountain_pos(me)
		local in_fountain = NPC.HasModifier(me, "modifier_fountain_aura_buff")
			and (fpos ~= nil and H.dist2d_xy(mpos.x, mpos.y, fpos.x, fpos.y) <= 1200)
		if ((not in_fountain) or inc > 0 or near >= 1)
			and hp_pct <= thr and (inc > 0 or near >= 1 or hp_pct <= thr * 0.65)
		then
			auto_need = true
		end
	end
	if not (key_down or auto_need) then return false end
	if now < (state.combat.save_pending[midx] or 0) then return false end

	if not clone then
		if key_down then
			local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
			if H.is_ability_ready(me, ult, now) then
				local sp = H.ground_pos(mpos.x + 120, mpos.y + 60)
				if not H.is_walkable(sp.x, sp.y) then sp = mpos end
				H.cast_pos(me, ult, sp, now, "ult_save", nil)
				return true
			end
		end
		return false
	end

	local cpos = H.get_pos(clone)
	if not cpos then return false end
	local d_mc = H.dist2d(mpos, cpos)
	local items = ui.save_items:ListEnabled()
	local any_ready = false
	local ch_me = H.is_unit_channelling(me)
	local lethal = (inc >= hp * 0.85)
	for i = 1, #items do
		local nm = items[i]
		local it = H.find_item(clone, nm)
		if H.is_item_ready(clone, it, now) then
			any_ready = true
			local cr = H.ability_range(clone, it, 700)
			if d_mc <= cr then
				local skip = false
				if nm == "item_sphere" and (NPC.IsLinkensProtected(me) or NPC.HasModifier(me, "modifier_item_sphere_target")) then
					skip = true
				elseif nm == "item_solar_crest" and NPC.HasModifier(me, "modifier_item_solar_crest_armor_addition") then
					skip = true
				elseif nm == "item_mjollnir" and NPC.HasModifier(me, "modifier_item_mjollnir_static") then
					skip = true
				elseif nm == "item_glimmer_cape" and NPC.HasModifier(me, "modifier_item_glimmer_cape_fade") then
					skip = true
				elseif nm == "item_ethereal_blade" then
					if NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_ATTACK_IMMUNE) then
						skip = true
					elseif (not key_down) and (near == 0 and inc <= 0) then
						skip = true
					end
				elseif nm == "item_force_staff" or nm == "item_hurricane_pike" then
					if ch_me and not lethal then
						skip = true
					else
						local _, yaw_deg = Entity.GetRotationPYR(me)
						local yrad = math.rad(yaw_deg or 0)
						local lx = mpos.x + math.cos(yrad) * 600
						local ly = mpos.y + math.sin(yrad) * 600
						if not H.is_landing_safe(me, lx, ly, nil) then
							skip = true
						end
					end
				end
				if not skip then
					state.clone_mode_str = "SAVE"
					if H.cast_target(clone, it, me, now, "save_me") then
						state.combat.save_pending[midx] = now + 0.45
						if nm == "item_glimmer_cape" then
							state.combat.invis_hold_until[midx] = now + 0.65
						end
						return true
					end
				end
			end
		end
	end
	if ui.use_neutrals and ui.use_neutrals:Get() then
		local me_deb = NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_ROOTED)
			or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_SILENCED)
			or NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_DISARMED)
		if me_deb then
			local hb = NPC.GetItem(clone, "item_heavy_blade", true)
			if H.is_item_ready(clone, hb, now) and d_mc <= H.ability_range(clone, hb, 700) then
				state.clone_mode_str = "SAVE"
				if H.cast_pos(clone, hb, mpos, now, "save_me_cl", nil) then
					state.combat.save_pending[midx] = now + 0.45
					return true
				end
			end
		end
		if (near >= 1 or inc >= 100) and d_mc <= 760
			and now >= (state.combat.ash_shield_at or 0)
			and not NPC.HasModifier(me, "modifier_item_ash_legion_shield_barrier")
		then
			local ash = NPC.GetItem(clone, "item_ash_legion_shield", true)
			if H.is_item_ready(clone, ash, now) then
				state.clone_mode_str = "SAVE"
				if H.cast_no_target(clone, ash, now, "save_me_ash", nil) then
					state.combat.ash_shield_at = now + 0.60
					state.combat.save_pending[midx] = now + 0.45
					return true
				end
			end
		end
		if hp_pct <= 72 then
			local ss = NPC.GetItem(clone, "item_seeds_of_serenity", true)
			if H.is_item_ready(clone, ss, now) and d_mc <= H.ability_range(clone, ss, 350) then
				state.clone_mode_str = "SAVE"
				if H.cast_pos(clone, ss, mpos, now, "save_me_hd", nil) then
					state.combat.save_pending[midx] = now + 0.45
					return true
				end
			end
		end
	end
	if key_down and any_ready and d_mc > 550 then
		state.clone_mode_str = "SAVE"
		H.move_unit(clone, mpos, now, false, 0.22)
		return true
	end
	return false
end

function H.is_umbrella_lh_busy(now)
	if not (ui.umbrella_synergy and ui.umbrella_synergy:Get()) then return false end
	if (not R.kb_lh_cache) or (now - (R.kb_lh_probed_at or -999)) >= 3.0 or now < (R.kb_lh_probed_at or 0) then
		R.kb_lh_probed_at = now
		R.kb_lh_cache = false
		if Menu and type(Menu.Find) == "function" then
			local en = Menu.Find("Creeps", "Main", "[v2]Last Hit Helper", "Main", "Global Settings", "Enable")
			local kw = Menu.Find("Creeps", "Main", "[v2]Last Hit Helper", "Main", "Global Settings", "Key")
			local mw = Menu.Find("Creeps", "Main", "[v2]Last Hit Helper", "Main", "Global Settings", "Bind Type")
			if not (kw and type(kw.Buttons) == "function") then
				en = Menu.Find("Creeps", "Main", "Last Hit Helper", "Main", "Global Settings", "Enable")
				kw = Menu.Find("Creeps", "Main", "Last Hit Helper", "Main", "Global Settings", "Key")
				mw = nil
			end
			if kw and type(kw.Buttons) == "function" then
				local is_tog = false
				if mw and type(mw.Get) == "function" then
					local mv = mw:Get()
					if mv == 1 or mv == true then is_tog = true end
				end
				R.kb_lh_cache = { en = en, w = kw, is_tog = is_tog }
			end
		end
	end
	local c = R.kb_lh_cache
	if type(c) ~= "table" or not c.w then return false end
	if c.en and type(c.en.Get) == "function" and c.en:Get() == false then return false end
	if Input.IsInputCaptured() then return false end
	if c.is_tog then
		return type(c.w.IsToggled) == "function" and (c.w:IsToggled() == true)
	end
	return type(c.w.IsDown) == "function" and (c.w:IsDown() == true)
end

function H.tick_utilities(me, clone, in_combo, now)
	local my_team = Entity.GetTeamNum(me)
	local mpos = Entity.IsAlive(me) and H.get_pos(me) or nil
	local cpos = clone and H.get_pos(clone) or nil

	if ui.auto_unsleep and ui.auto_unsleep:Get() and Entity.IsAlive(me)
		and NPC.HasModifier(me, "modifier_bane_nightmare")
		and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
	then
		if clone and cpos and mpos and H.dist2d(cpos, mpos) <= H.attack_range(clone) + 260 then
			state.clone_mode_str = "SAVE"
			if H.attack_unit(clone, me, now) then return true end
		end
	end

	if clone and ui.before_death and ui.before_death:Get() then
		local rem = H.double_remaining(clone, now)
		local chp = (Entity.GetHealth(clone) or 0) / math.max(1, Entity.GetMaxHealth(clone) or 1)
		local dying = (rem > 0.12 and rem <= 1.85) or (chp < 0.22 and cpos and H.count_enemies_near(cpos.x, cpos.y, 900) >= 1)
		if dying then
			if Entity.IsAlive(me) and mpos and cpos then
				local d_mc = H.dist2d(mpos, cpos)
				local gifts = { "item_sphere", "item_solar_crest", "item_pavise", "item_mjollnir", "item_glimmer_cape", "item_lotus_orb" }
				for i = 1, #gifts do
					local nm = gifts[i]
					local it = NPC.GetItem(clone, nm, true)
					if H.is_item_ready(clone, it) and d_mc <= H.ability_range(clone, it, 700) then
						local has_b = (nm == "item_sphere" and (NPC.IsLinkensProtected(me) or NPC.HasModifier(me, "modifier_item_sphere_target")))
							or (nm == "item_solar_crest" and NPC.HasModifier(me, "modifier_item_solar_crest_armor_addition"))
							or (nm == "item_mjollnir" and NPC.HasModifier(me, "modifier_item_mjollnir_static"))
							or (nm == "item_lotus_orb" and NPC.HasModifier(me, "modifier_item_lotus_orb_active"))
						if not has_b and H.cast_target(clone, it, me, now, "gift") then
							if nm == "item_glimmer_cape" then
								state.combat.invis_hold_until[Entity.GetIndex(me)] = now + 0.65
							end
							return true
						end
					end
				end
				if ui.use_neutrals and ui.use_neutrals:Get()
					and (not H.has_invis_or_fade(clone, now, true))
					and (not H.has_invis_or_fade(me, now, false))
				then
					local m_near_950 = H.count_enemies_near(mpos.x, mpos.y, 950)
					local m_inc = H.get_incoming_dmg(me, 1.0, now)
					local m_hp_pct = (Entity.GetHealth(me) or 0) / math.max(1, Entity.GetMaxHealth(me) or 1)
					local m_mp_pct = (NPC.GetMana(me) or 0) / math.max(1, NPC.GetMaxMana(me) or 1)
					if m_near_950 == 0 and m_inc <= 0 then
						if m_hp_pct < 0.92 and not NPC.HasModifier(me, "modifier_item_polliwog_charm_buff") then
							local pc = NPC.GetItem(clone, "item_polliwog_charm", true)
							if H.is_item_ready(clone, pc, now) and d_mc <= H.ability_range(clone, pc, 1000) and H.cast_target(clone, pc, me, now, "gift") then
								return true
							end
						end
						if m_mp_pct < 0.85 and not NPC.HasModifier(me, "modifier_item_mana_draught_regen") then
							local md = NPC.GetItem(clone, "item_mana_draught", true)
							if H.is_item_ready(clone, md, now) and d_mc <= H.ability_range(clone, md, 650) and H.cast_target(clone, md, me, now, "gift") then
								return true
							end
						end
					elseif m_near_950 >= 1 then
						if d_mc <= 760 and now >= (state.combat.ash_shield_at or 0) and not NPC.HasModifier(me, "modifier_item_ash_legion_shield_barrier") then
							local ash = NPC.GetItem(clone, "item_ash_legion_shield", true)
							if H.is_item_ready(clone, ash, now) and H.cast_no_target(clone, ash, now, "gift", nil) then
								state.combat.ash_shield_at = now + 0.60
								return true
							end
						end
						if m_hp_pct < 0.85 then
							local ss = NPC.GetItem(clone, "item_seeds_of_serenity", true)
							if H.is_item_ready(clone, ss, now) and d_mc <= H.ability_range(clone, ss, 350) and H.cast_pos(clone, ss, mpos, now, "gift", nil) then
								return true
							end
						end
					end
				end
			end
			local mt = NPC.GetItem(clone, "item_manta", true)
			if H.is_item_ready(clone, mt) and cpos then
				local useful_manta = (H.count_enemies_near(cpos.x, cpos.y, 780) >= 1)
				if not useful_manta then
					local nc = NPCs.InRadius(cpos, 720, my_team, Enum.TeamType.TEAM_ENEMY)
					if nc and #nc >= 2 then useful_manta = true end
				end
				if useful_manta and H.cast_no_target(clone, mt, now, "gift_mt", nil) then
					return true
				end
			end
		end
	end

	if clone and Entity.IsAlive(me) and mpos and cpos then
		local d_mc = H.dist2d(mpos, cpos)
		local fight_near = in_combo or H.count_enemies_near(mpos.x, mpos.y, 1500) >= 1
		if fight_near then
			if ui.auto_linken and ui.auto_linken:Get()
				and not NPC.IsLinkensProtected(me) and not NPC.HasModifier(me, "modifier_item_sphere_target")
			then
				local sp = NPC.GetItem(clone, "item_sphere", true)
				if H.is_item_ready(clone, sp) and d_mc <= H.ability_range(clone, sp, 700) then
					if H.cast_target(clone, sp, me, now, "auto_lnk") then return true end
				end
			end
			if ui.auto_solar and ui.auto_solar:Get()
				and not NPC.HasModifier(me, "modifier_item_solar_crest_armor_addition")
			then
				local sc = NPC.GetItem(clone, "item_solar_crest", true)
				if H.is_item_ready(clone, sc) and d_mc <= H.ability_range(clone, sc, 1000) then
					if H.cast_target(clone, sc, me, now, "auto_sol") then return true end
				end
			end
		end
	end

	if clone and ui.clone_ks and ui.clone_ks:Get() and cpos and now >= (state.clone_manual_until or 0) then
		local amp = H.unit_spell_amp(clone)
		local dagon = H.find_item(clone, "item_dagon_5")
		local dag_ready = H.is_item_ready(clone, dagon, now)
		local dag_dmg = 0
		if dag_ready then
			dag_dmg = H.ability_sv(dagon, "damage", 400) * amp
		end
		local spark = NPC.GetAbility(clone, "arc_warden_spark_wraith")
		local sp_ready = H.is_ability_ready(clone, spark, now)
		local elist = state.enemy_list
		for i = 1, #elist do
			local e = elist[i]
			if e and e.ent and e.visible and not e.is_summon and not e.invuln and e.killable
				and not e.debuff_immune and not e.magic_immune and not e.blade_mail
			then
				local m_mult = NPC.GetMagicalArmorDamageMultiplier(e.ent) or 0.75
				local d_ce = H.dist2d_xy(cpos.x, cpos.y, e.x, e.y)
				if dag_ready and not e.linken and not e.lotus and not e.counterspell and not e.mirror
					and d_ce <= H.ability_range(clone, dagon, 700)
					and (e.hp or 9999) <= dag_dmg * m_mult * 0.94
				then
					if H.cast_target(clone, dagon, e.ent, now, "ks_dag") then return true end
				end
				if sp_ready and d_ce <= H.ability_range(clone, spark, 2000)
					and (e.hp or 9999) <= H.spark_damage(clone, spark, e.ent) * 0.92
					and ((e.cc_rem or 0) > 0.6 or not e.running or e.attacking)
				then
					local sp_pos = H.solve_spark_pos(clone, spark, e, now, true)
					if sp_pos and H.cast_pos(clone, spark, sp_pos, now, "ks_sp", e.ent) then return true end
				end
			end
		end
	end

	local main_quiet = (now - (state.last_user_main_at or 0)) >= 0.65
	if (not in_combo) and (now - (state.util.last_midas_at or 0)) >= 0.40 then
		if main_quiet and (not H.is_umbrella_lh_busy(now)) and ui.auto_midas_main and ui.auto_midas_main:Get() and Entity.IsAlive(me) then
			if H.try_auto_midas_unit(me, my_team, now) then
				state.util.last_midas_at = now
				return true
			end
		end
		if ui.auto_midas_clone and ui.auto_midas_clone:Get() and clone and now >= (state.clone_manual_until or 0) then
			if H.try_auto_midas_unit(clone, my_team, now) then
				state.util.last_midas_at = now
				return true
			end
		end
	end

	if (not in_combo) and ui.rune_pull and ui.rune_pull:Get()
		and (now - (state.util.last_rune_pull_at or 0)) >= 0.45
		and Runes and type(Runes.GetAll) == "function"
	then
		local runes = Runes.GetAll()
		if #runes > 0 then
			local cl_farming = H.is_clone_farm_active()
			local actors = { main_quiet and me or nil, (clone and (not cl_farming) and now >= (state.clone_manual_until or 0)) and clone or nil }
			for ai = 1, 2 do
				local u = actors[ai]
				if u and Entity.IsAlive(u) and not H.is_unit_channelling(u) and not H.has_invis_or_fade(u, now, u == state.clone_ref) then
					local w_ab = NPC.GetAbility(u, "arc_warden_magnetic_field")
					if H.is_ability_ready(u, w_ab, now) then
						local upos = H.get_pos(u)
						local pull_r = H.ability_sv(w_ab, "rune_pull_radius", 800)
						local cr = H.ability_range(u, w_ab, 900)
						for ri = 1, #runes do
							local rn = runes[ri]
							if rn and Entity.IsEntity(rn) and not Entity.IsDormant(rn) then
								local rp = H.get_pos(rn)
								if rp and upos then
									local d = H.dist2d(upos, rp)
									local contested = H.count_enemies_near(rp.x, rp.y, 650) >= 1
									if d > 170 and d <= cr + pull_r - 80 and (d <= pull_r - 50 or contested)
										and not H.is_rune_being_pulled(rp, pull_r, now, false, me, clone)
									then
										local dx, dy = rp.x - upos.x, rp.y - upos.y
										local step = math.max(0, math.min(cr - 30, d - (pull_r - 90)))
										local cx = upos.x + (dx / math.max(1, d)) * step
										local cy = upos.y + (dy / math.max(1, d)) * step
										if H.dist2d_xy(cx, cy, rp.x, rp.y) <= pull_r - 35 then
											if H.cast_pos(u, w_ab, H.ground_pos(cx, cy), now, "rune_pull", nil) then
												state.util.last_rune_pull_at = now
												H.record_rune_pull(cx, cy, now, u == clone)
												return true
											end
										end
									end
								end
							end
						end
					end
				end
			end
		end
	end
	if H.try_neutral_sustain(me, clone, in_combo, now, main_quiet) then
		return true
	end
	return false
end

function H.refresh_blocker_roster(me, now)
	local blk = state.blocker
	if (now - (blk.roster_at or -999)) < 3.5 then return blk.has_any end
	blk.roster_at = now
	blk.has_pudge, blk.has_es, blk.has_mirana, blk.has_clock, blk.has_hood = false, false, false, false, false
	local my_team = Entity.GetTeamNum(me)
	local all_h = Heroes.GetAll()
	for i = 1, #all_h do
		local h = all_h[i]
		if h and Entity.GetTeamNum(h) ~= my_team and not NPC.IsIllusion(h) then
			local nm = NPC.GetUnitName(h)
			if nm == "npc_dota_hero_pudge" then blk.has_pudge = true
			elseif nm == "npc_dota_hero_earth_spirit" then blk.has_es = true
			elseif nm == "npc_dota_hero_mirana" then blk.has_mirana = true
			elseif nm == "npc_dota_hero_rattletrap" then blk.has_clock = true
			elseif nm == "npc_dota_hero_hoodwink" then blk.has_hood = true end
		end
	end
	blk.has_any = blk.has_pudge or blk.has_es or blk.has_mirana or blk.has_clock or blk.has_hood
	return blk.has_any
end

function H.ray_project_2d(px, py, ox, oy, dx, dy, max_len)
	local vx, vy = px - ox, py - oy
	local t = vx * dx + vy * dy
	if t < -25 or t > max_len + 40 then return nil, nil, nil, nil end
	local tc = H.clamp(t, 0, max_len)
	local cx, cy = ox + dx * tc, oy + dy * tc
	local lat = H.dist2d_xy(px, py, cx, cy)
	return tc, lat, cx, cy
end

function H.closest_on_seg_2d(px, py, ax, ay, bx, by)
	local abx, aby = bx - ax, by - ay
	local ab2 = abx * abx + aby * aby
	if ab2 < 1 then return ax, ay end
	local t = H.clamp(((px - ax) * abx + (py - ay) * aby) / ab2, 0, 1)
	return ax + abx * t, ay + aby * t
end

function H.tick_blocker(me, clone, now)
	if not (ui.anti_init and ui.anti_init:Get()) then return false end
	if not me or not Entity.IsAlive(me) then return false end
	if not H.refresh_blocker_roster(me, now) then return false end
	local blk = state.blocker

	for k, sh in pairs(blk.shots) do
		if not sh or now > (sh.expire or 0) then blk.shots[k] = nil end
	end
	for k, rl in pairs(blk.rolls) do
		if not rl or now > (rl.expire or 0) then blk.rolls[k] = nil end
	end

	local my_team = Entity.GetTeamNum(me)
	local mpos = H.get_pos(me)
	if not mpos then return false end
	local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
	local can_ult = (ui.ai_use_ult and ui.ai_use_ult:Get()) and H.is_ability_ready(me, ult)
	local ult_r = ult and H.ability_range(me, ult, 700) or 700
	local can_cl = clone ~= nil and Entity.IsAlive(clone) and not NPC.IsStunned(clone)
	if not (can_cl or can_ult) then return false end

	if blk.has_pudge and ui.ai_hook and ui.ai_hook:Get() then
		for i = 1, #state.enemy_list do
			local e = state.enemy_list[i]
			if e and e.uname == "npc_dota_hero_pudge" and e.ent and e.visible then
				local hk = NPC.GetAbility(e.ent, "pudge_meat_hook")
				if hk then
					local pidx = e.idx
					local cd = Ability.GetCooldown(hk) or 0
					local prev = blk.cd_cache[pidx]
					blk.cd_cache[pidx] = { cd = cd, t = now }
					local has_lp = false
					for sk, sh in pairs(blk.shots) do
						if sh and type(sk) == "string" and sk:sub(1, 3) == "lp_" and sh.src_idx == pidx then
							has_lp = true
							break
						end
					end
					if not has_lp then
						local cd_edge = (type(prev) == "table" and (now - prev.t) <= 0.35 and prev.cd == 0 and cd > 0)
						local cast_edge = Ability.IsInAbilityPhase(hk) or cd_edge
						if cast_edge and (not blk.shots["ph_" .. pidx] or (now - blk.shots["ph_" .. pidx].born) > 0.45) then
							local hr = math.max(1000, H.ability_range(e.ent, hk, 1300))
							blk.shots["ph_" .. pidx] = {
								kind = "hook",
								src_idx = pidx,
								ox = e.x, oy = e.y,
								dx = math.cos(e.yaw or 0), dy = math.sin(e.yaw or 0),
								speed = 1600, max_dist = hr,
								born = now, expire = now + (hr / 1600) + 0.35,
							}
						end
					end
				end
			end
		end
	end

	if LinearProjectiles and type(LinearProjectiles.GetAll) == "function" then
		local lps = LinearProjectiles.GetAll()
		for i = 1, #lps do
			local p = lps[i]
			local src = p and p.source
			if src and Entity.IsEntity(src) and Entity.IsNPC(src) and Entity.GetTeamNum(src) ~= my_team then
				local sname = NPC.GetUnitName(src) or ""
				local kind = nil
				if sname == "npc_dota_hero_pudge" and ui.ai_hook:Get() then
					kind = "hook"
				elseif ui.ai_skillshots and ui.ai_skillshots:Get() then
					if sname == "npc_dota_hero_mirana" then kind = "arrow"
					elseif sname == "npc_dota_hero_rattletrap" then kind = "hookshot"
					elseif sname == "npc_dota_hero_hoodwink" then kind = "sharp" end
				end
				if kind and p.velocity then
					local vlen = p.velocity:Length2D()
					if vlen > 250 then
						local sp = p.position or p.start_position
						if sp then
							local sidx = Entity.GetIndex(src)
							local rem_max = math.max(900, p.max_dist or 1600)
							if p.position and p.start_position then
								local done = H.dist2d_xy(p.start_position.x, p.start_position.y, p.position.x, p.position.y)
								rem_max = math.max(100, (p.max_dist or 1600) - done)
							end
							blk.shots["ph_" .. tostring(sidx)] = nil
							local key = "lp_" .. tostring(p.handle or i)
							blk.shots[key] = {
								kind = kind,
								src_idx = sidx,
								ox = sp.x, oy = sp.y,
								dx = p.velocity.x / vlen, dy = p.velocity.y / vlen,
								speed = math.max(600, p.max_speed or vlen),
								max_dist = rem_max,
								born = now, expire = now + 1.35,
							}
						end
					end
				end
			end
		end
	end

	if next(blk.shots) ~= nil then
		local victims = { { ent = me, is_me = true, x = mpos.x, y = mpos.y } }
		if ui.ai_hook_allies and ui.ai_hook_allies:Get() then
			local all_h = Heroes.GetAll()
			for i = 1, #all_h do
				local a = all_h[i]
				if a and a ~= me and a ~= clone and Entity.GetTeamNum(a) == my_team
					and Entity.IsAlive(a) and not Entity.IsDormant(a) and not NPC.IsIllusion(a)
				then
					local ax, ay = Entity.GetAbsOriginXYZ(a)
					if H.dist2d_xy(mpos.x, mpos.y, ax, ay) <= 1450 then
						victims[#victims + 1] = { ent = a, is_me = false, x = ax, y = ay }
					end
				end
			end
		end

		for sk, sh in pairs(blk.shots) do
			local is_lp = (type(sk) == "string" and sk:sub(1, 3) == "lp_")
			local el = math.max(0, now - (sh.born or now))
			local trav = math.min(sh.max_dist, sh.speed * el)
			local rem_d = sh.max_dist - trav
			if rem_d > 30 then
				local cur_x = sh.ox + sh.dx * trav
				local cur_y = sh.oy + sh.dy * trav
				for vi = 1, #victims do
					local v = victims[vi]
					if v.is_me or sh.kind == "hook" then
						local tc, lat, cx, cy = H.ray_project_2d(v.x, v.y, cur_x, cur_y, sh.dx, sh.dy, rem_d)
						if tc and tc > 45 and lat <= 170 then
							local t_hit = tc / math.max(400, sh.speed)
							local hi_l = math.min(210, tc - 25)
							local lead = H.clamp(tc * 0.42, math.min(40, hi_l), hi_l)
							local ix, iy = cx - sh.dx * lead, cy - sh.dy * lead
							sh.ix, sh.iy = ix, iy
							if (now - (blk.last_order_at or 0)) >= 0.09 then
								if can_cl then
									local cpos = H.get_pos(clone)
									local cms = math.max(250, NPC.GetMoveSpeed(clone) or 310)
									if cpos and (H.dist2d_xy(cpos.x, cpos.y, ix, iy) / cms) <= (t_hit + 0.16) then
										state.bg_mode = false
										state.clone_mode_str = "BLOCK"
										if H.move_unit(clone, H.ground_pos(ix, iy), now, true, 0.08) then
											blk.last_order_at = now
											H.log_dbg("Blocker Clone intercept: " .. sh.kind)
											return true
										end
									end
								end
								if can_ult and is_lp then
									local sx, sy = ix, iy
									if H.dist2d_xy(mpos.x, mpos.y, sx, sy) > ult_r - 12 then
										sx, sy = H.closest_on_seg_2d(mpos.x, mpos.y, cur_x, cur_y, cx, cy)
									end
									if H.dist2d_xy(mpos.x, mpos.y, sx, sy) <= ult_r - 8
										and H.dist2d_xy(cur_x, cur_y, sx, sy) >= 45
										and H.is_walkable(sx, sy)
									then
										state.bg_mode = false
										if H.cast_pos(me, ult, H.ground_pos(sx, sy), now, "blk_ult", nil) then
											blk.last_order_at = now
											H.log_dbg("Blocker Tempest Double intercept: " .. sh.kind)
											return true
										end
									end
								end
							end
						end
					end
				end
			end
		end
	end

	local rmode = ui.ai_roll and ui.ai_roll:Get() or 0
	if blk.has_es and rmode > 0 then
		for i = 1, #state.enemy_list do
			local e = state.enemy_list[i]
			if e and e.uname == "npc_dota_hero_earth_spirit" and e.ent and e.visible then
				local rab = NPC.GetAbility(e.ent, "earth_spirit_rolling_boulder")
				local r_slu = (rab and Ability.SecondsSinceLastUse) and (Ability.SecondsSinceLastUse(rab) or 99) or 99
				local rolling = (rab and Ability.IsInAbilityPhase(rab))
					or NPC.HasModifier(e.ent, "modifier_earth_spirit_rolling_boulder_caster")
					or ((e.spd or 0) > 520 and r_slu >= 0 and r_slu <= 2.0)
				if rolling then
					local rspd = math.max(800, e.spd or 800)
					local rdx, rdy = math.cos(e.yaw or 0), math.sin(e.yaw or 0)
					if (e.spd or 0) > 250 then
						rdx, rdy = e.vx / e.spd, e.vy / e.spd
					end
					local tc, lat = H.ray_project_2d(mpos.x, mpos.y, e.x, e.y, rdx, rdy, 1550)
					local toward_me = (tc ~= nil and tc > 0 and lat <= 220)
					local d_me = H.dist2d_xy(mpos.x, mpos.y, e.x, e.y)
					local away_me = (d_me <= 1050) and (((mpos.x - e.x) * rdx + (mpos.y - e.y) * rdy) / math.max(1, d_me) < -0.25)
					local want = (rmode == 1 and toward_me) or (rmode == 2 and away_me) or (rmode == 3 and (toward_me or away_me))
					if want then
						local lead = H.clamp(rspd * 0.20 + 45, 165, 340)
						local bx, by = e.x + rdx * lead, e.y + rdy * lead
						blk.rolls[e.idx] = { x = bx, y = by, expire = now + 0.35 }
						if (now - (blk.last_order_at or 0)) >= 0.10 then
							if can_cl then
								local cpos = H.get_pos(clone)
								local cms = math.max(250, NPC.GetMoveSpeed(clone) or 310)
								if cpos and (H.dist2d_xy(cpos.x, cpos.y, bx, by) / cms) <= (lead / rspd + 0.16) then
									state.bg_mode = false
									state.clone_mode_str = "BLOCK"
									if H.move_unit(clone, H.ground_pos(bx, by), now, true, 0.08) then
										blk.last_order_at = now
										return true
									end
								end
							end
							if can_ult and H.dist2d_xy(mpos.x, mpos.y, bx, by) <= ult_r + 15 and H.is_walkable(bx, by) then
								state.bg_mode = false
								if H.cast_pos(me, ult, H.ground_pos(bx, by), now, "blk_roll", nil) then
									blk.last_order_at = now
									return true
								end
							end
						end
					end
				end
			end
		end
	end
	return false
end

function H.tick_background(me, clone, in_combo, now)
	local fm_h = state.farm
	if fm_h and me and Entity.IsAlive(me) then
		local dt_m = H.dota_time()
		if dt_m > 0 and dt_m < 12 * 60 and (now - (fm_h.home_lane_at or -999)) >= 1.0 then
			local step_t = (fm_h.home_lane_at and fm_h.home_lane_at > 0) and H.clamp(now - fm_h.home_lane_at, 0.25, 2.0) or 0.5
			fm_h.home_lane_at = now
			local mp_h = H.get_pos(me)
			if mp_h then
				local mst = H.farm_project_lane(mp_h.x, mp_h.y, fm_h.home_lane, nil, Entity.GetTeamNum(me))
				if mst and mst.gap <= 1400 and mst.prog >= 0.16 then
					if not fm_h.home_lane_t then fm_h.home_lane_t = { 0, 0, 0 } end
					fm_h.home_lane_t[mst.lane] = (fm_h.home_lane_t[mst.lane] or 0) + step_t
					local best_hl, best_ht = nil, 4.0
					for li = 1, 3 do
						if (fm_h.home_lane_t[li] or 0) >= best_ht then
							best_ht = fm_h.home_lane_t[li]
							best_hl = li
						end
					end
					if best_hl then fm_h.home_lane = best_hl end
				end
			end
		end
	end
	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
	if H.tick_blocker(me, clone, now) then return end
	if H.tick_save_me(me, clone, now) then return end
	if in_combo then
		H.tick_utilities(me, clone, true, now)
		if clone and (not state.clone_in_main_combo) and state.clone_handled_tick ~= tick and now >= (state.clone_manual_until or 0) then
			local farm_toggled = ui.farm_key and ui.farm_key:IsToggled()
			local idle_m = ui.idle_mode and ui.idle_mode:Get() or 1
			local idle_d = ui.idle_delay and ui.idle_delay:Get() or 3
			local auto_farm_idle = (idle_m == 2) and (not (state.hud and state.hud.farm_paused_auto)) and ((now - (state.farm.idle_since or 0)) >= idle_d)
			if farm_toggled or auto_farm_idle then
				state.bg_mode = true
				H.tick_clone_farm(me, clone, now)
				state.bg_mode = false
			end
		end
		return
	end
	if ui.dfield_omnislash and ui.dfield_omnislash:Get() then
		state.bg_mode = false
		if Entity.IsAlive(me) and H.has_omnislash_or_duel(me) then
			if clone then
				H.tick_double_field(me, clone, true, now)
			end
			local df = state.combat.dfield
			local fields = H.active_fields_list(now)
			local mpos = H.get_pos(me)
			local cur_lens = mpos and H.find_double_lens(fields, mpos.x, mpos.y) or nil
			if cur_lens and H.dist2d_xy(mpos.x, mpos.y, cur_lens.mx, cur_lens.my) > 340 then
				cur_lens = nil
			end
			local df_ok = (cur_lens ~= nil) or ((now - (df.pair_sent_at or 0)) < 0.65)
			if df_ok and cur_lens and ui.dfield_stay and ui.dfield_stay:Get() and (now - (state.last_user_main_at or 0)) >= 0.25 then
				local stay_pos = H.bubble_stay_pos(me, nil, H.attack_range(me), now, false, true)
				if stay_pos then
					H.move_unit(me, stay_pos, now, false, 0.14)
				end
			elseif not df_ok then
				H.try_single_field(me, clone, nil, now)
			end
		end
		if clone and state.clone_handled_tick ~= tick and H.has_omnislash_or_duel(clone) then
			H.try_single_field(clone, me, nil, now)
		end
	end
	state.bg_mode = true
	if H.tick_utilities(me, clone, false, now) then
		state.bg_mode = false
		return
	end
	state.bg_mode = false

	local clone_busy = false
	if clone then
		if state.clone_handled_tick == tick then
			clone_busy = true
		elseif now < (state.clone_manual_until or 0) then
			state.clone_mode_str = "MANUAL"
			state.farm.idle_since = now
			clone_busy = true
		else
			state.bg_mode = true
			local farm_toggled = ui.farm_key and ui.farm_key:IsToggled()
			local idle_m = ui.idle_mode and ui.idle_mode:Get() or 1
			local idle_d = ui.idle_delay and ui.idle_delay:Get() or 3
			local auto_farm_idle = (idle_m == 2) and (not (state.hud and state.hud.farm_paused_auto)) and ((now - (state.farm.idle_since or 0)) >= idle_d)
			if farm_toggled or auto_farm_idle then
				H.tick_clone_farm(me, clone, now)
				clone_busy = true
			else
				local fought = false
				if ui.clone_auto_fight and ui.clone_auto_fight:Get() then
					local rad = ui.clone_auto_radius and ui.clone_auto_radius:Get() or 1050
					local auto_e = H.pick_clone_auto_target(me, clone, rad, now)
					if auto_e then
						state.farm.idle_since = now
						state.clone_mode_str = "COMBO"
						H.tick_combat_unit(clone, me, auto_e, now, true)
						H.tick_manta_block(me, clone, auto_e, now, "clone")
						fought = true
						clone_busy = true
					end
				end
				if not fought then
					if (state.farm.idle_since or 0) == 0 then state.farm.idle_since = now end
					state.clone_mode_str = "IDLE"
					if idle_m == 1 and Entity.IsAlive(me) and now >= (state.combat.after_until or 0) then
						local mp = H.get_pos(me)
						local cp = H.get_pos(clone)
						if mp and cp then
							local farmed_camp = false
							if ui.escort_camp and ui.escort_camp:Get() and (not H.has_invis_or_fade(clone, now, true))
								and ((now - (state.farm.idle_since or 0)) >= idle_d)
							then
								local camp_r = ui.escort_camp_rad and ui.escort_camp_rad:Get() or 750
								local d_mc = H.dist2d(mp, cp)
								if d_mc <= camp_r + 150
									and H.farm_enemies_near_safe(mp.x, mp.y, 1400, now) == 0
									and H.farm_enemies_near_safe(cp.x, cp.y, 1400, now) == 0
								then
									local my_team = Entity.GetTeamNum(me)
									local ms = math.max(250, NPC.GetMoveSpeed(clone) or 310)
									local rem = H.double_remaining(clone, now)
									local allow_anc = (ui.farm_ancients and ui.farm_ancients:Get()) and (NPC.GetCurrentLevel(me) or 1) >= 13
									local neuts = NPCs.InRadius(mp, camp_r, my_team, Enum.TeamType.TEAM_ENEMY)
									local best_nc, best_nd = nil, 1e9
									for ni = 1, #neuts do
										local nc = neuts[ni]
										if nc and Entity.IsAlive(nc) and not Entity.IsDormant(nc)
											and NPC.IsNeutral(nc) and ((not NPC.IsAncient(nc)) or allow_anc)
											and not NPC.HasState(nc, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
										then
											local nnm = tostring(NPC.GetUnitName(nc) or ""):lower()
											if not nnm:find("roshan", 1, true) and not nnm:find("miniboss", 1, true) then
												local np = H.get_pos(nc)
												local dc_n = np and H.dist2d(cp, np) or 9999
												if dc_n < best_nd and rem > (dc_n / ms) * 2 + 3.0 then
													best_nd = dc_n
													best_nc = nc
												end
											end
										end
									end
									if best_nc then
										state.clone_mode_str = "AUTO FARM"
										H.attack_unit(clone, best_nc, now)
										H.farm_command_clone_illusions(me, clone, best_nc, nil, now)
										farmed_camp = true
										clone_busy = true
									end
								end
							end
							if not farmed_camp then
								local d = H.dist2d(mp, cp)
								if d > 480 and d < 3200 then
									local dx, dy = cp.x - mp.x, cp.y - mp.y
									local gx = mp.x + (dx / d) * 230
									local gy = mp.y + (dy / d) * 230
									H.move_unit(clone, H.ground_pos(gx, gy), now, false, 0.45)
								end
							end
						end
					end
				end
			end
			state.bg_mode = false
		end
	else
		state.clone_mode_str = "DEAD"
		H.farm_reset_ephemeral(true)
	end
	state.bg_mode = true
	H.tick_idle_manta_illusions(me, clone, now, clone_busy)
	state.bg_mode = false
end

function H.draw_world_ring(cx, cy, cz, radius, color, thickness)
	local ring = R.ring_20
	if not ring then return end
	local sc0, vis0 = Render.WorldToScreen(Vector(cx, cy, cz))
	if not vis0 and sc0 then
		local sw = R.scr_w or 1920
		local sh = R.scr_h or 1080
		local pad = math.min(720, math.max(280, radius * 1.15))
		if sc0.x < -pad or sc0.x > sw + pad or sc0.y < -pad or sc0.y > sh + pad then
			return
		end
	end
	local pts = R.ring_pts
	if not pts then
		pts = {}
		R.ring_pts = pts
	end
	local n_pts = 0
	local vis_any = false
	for i = 1, #ring do
		local c = ring[i]
		local sp, vis = Render.WorldToScreen(Vector(cx + c[1] * radius, cy + c[2] * radius, cz))
		if sp then
			n_pts = n_pts + 1
			pts[n_pts] = sp
			if vis then vis_any = true end
		end
	end
	for j = #pts, n_pts + 1, -1 do
		pts[j] = nil
	end
	if vis_any and n_pts >= 4 then
		Render.PolyLine(pts, color, thickness or 1.6)
	end
end

function H.update_rune_alert(now)
	if (now - (state.rune_alert_at or -999)) < 0.25 and now >= (state.rune_alert_at or 0) then
		return
	end
	state.rune_alert_at = now
	if ui.vis_rune_remind and ui.vis_rune_remind:Get() then
		local lead = ui.rune_remind_sec and ui.rune_remind_sec:Get() or 15
		local al = H.next_rune_alert(now)
		if al then
			local sec = math.max(1, math.ceil(al.rem))
			if sec <= lead and state.util.last_rune_toast_key ~= al.key then
				state.util.last_rune_toast_key = al.key
				H.push_toast("info", al.lbl, string.format(L("arc_toast_rune_sub"), sec), nil, nil, "panorama/images/spellicons/arc_warden_runic_infusion_png.vtex_c", 4.5, now)
			end
			state.rune_alert_cache = { lbl = al.lbl, sec = sec, col = al.col }
		else
			state.rune_alert_cache = nil
		end
	else
		state.rune_alert_cache = nil
	end
end

function H.next_rune_alert(now)
	local dt = H.dota_time()
	if dt < 15 then return nil end
	local lead = ui.rune_remind_sec and ui.rune_remind_sec:Get() or 15
	local b_int = 240
	local xr = _G and _G["XHelpers"] and _G["XHelpers"].XRune
	if type(xr) == "table" and type(xr.bounty_spawn_interval) == "number" and xr.bounty_spawn_interval >= 120 then
		b_int = xr.bounty_spawn_interval
	end
	local cands = {}
	if dt < 240 then
		local nxt_w = (dt < 120) and 120 or 240
		cands[#cands + 1] = { key = "water_" .. nxt_w, lbl = L("arc_rune_water"), rem = nxt_w - dt, col = Color(86, 210, 255, 255) }
	else
		local nxt_p = math.ceil(math.max(360, dt) / 120) * 120
		if nxt_p <= dt then nxt_p = nxt_p + 120 end
		cands[#cands + 1] = { key = "power_" .. nxt_p, lbl = L("arc_rune_power"), rem = nxt_p - dt, col = Color(255, 188, 72, 255) }
	end
	local nxt_b = math.ceil(dt / b_int) * b_int
	if nxt_b <= dt then nxt_b = nxt_b + b_int end
	cands[#cands + 1] = { key = "bounty_" .. nxt_b, lbl = L("arc_rune_bounty"), rem = nxt_b - dt, col = Color(255, 224, 96, 255) }
	local best = nil
	local best_sec = 1e9
	for i = 1, #cands do
		local c = cands[i]
		if c.rem > 0 and c.rem <= lead then
			local cs = math.max(1, math.ceil(c.rem))
			if (not best) or cs < best_sec then
				best_sec = cs
				best = { key = c.key, lbl = c.lbl, rem = c.rem, col = c.col }
			elseif cs == best_sec then
				best.key = best.key .. "_" .. c.key
				best.lbl = best.lbl .. " + " .. c.lbl
			end
		end
	end
	return best
end

function H.draw_world_visuals(me, clone, now)
	H.ensure_render()
	R.rune_spot_hits = {}
	local theme = H.panel_theme()
	local ac = theme.primary

	if ui.vis_field and ui.vis_field:Get() then
		local fields = H.active_fields_list(now)
		for i = 1, #fields do
			local f = fields[i]
			local rem = math.max(0, (f.die_time or now) - now)
			H.draw_world_ring(f.x, f.y, f.z or 128, f.r or 300, Color(84, 214, 255, 165), 1.5)
			local sc, vis = Render.WorldToScreen(Vector(f.x, f.y, (f.z or 128) + 20))
			if vis and sc then
				local txt = string.format(L("arc_hud_sec_fmt"), rem)
				local ts = H.text_size(R.font_b, 11, txt)
				local pw, ph = ts.x + 10, ts.y + 4
				H.panel_fill(sc.x - pw * 0.5, sc.y - ph * 0.5, pw, ph, Color(12, 16, 24, 195), 4)
				Render.Rect(Vec2(sc.x - pw * 0.5, sc.y - ph * 0.5), Vec2(sc.x + pw * 0.5, sc.y + ph * 0.5), Color(84, 214, 255, 175), 4, Enum.DrawFlags.RoundCornersAll, 1)
				Render.Text(R.font_b, 11, txt, Vec2(sc.x - ts.x * 0.5, sc.y - ts.y * 0.5), Color(230, 246, 255, 255))
			end
		end
		local mpos = H.get_pos(me)
		if mpos and #fields >= 2 then
			local lens = H.find_double_lens(fields, mpos.x, mpos.y)
			if lens then
				local lz = (World and World.GetGroundZ) and World.GetGroundZ(lens.mx, lens.my) or mpos.z
				local sp, vis = Render.WorldToScreen(Vector(lens.mx, lens.my, lz + 15))
				if vis and sp then
					Render.FilledCircle(sp, 5, Color(94, 245, 195, 225))
					Render.Circle(sp, 10, Color(94, 245, 195, 230), 1.6)
					local lbl = L("arc_hud_lens_lbl")
					local ls = H.text_size(R.font_b, 10, lbl)
					H.panel_fill(sp.x - ls.x * 0.5 - 5, sp.y - 24, ls.x + 10, ls.y + 4, Color(10, 22, 22, 210), 4)
					Render.Text(R.font_b, 10, lbl, Vec2(sp.x - ls.x * 0.5, sp.y - 22), Color(94, 245, 195, 255))
				end
			end
		end
	end

	if ui.vis_spark and ui.vis_spark:Get() then
		for _, spk in pairs(state.sparks) do
			if spk and (spk.die_time or 0) > now then
				local arm = (spk.activate_at or 0) - now
				local col = (arm > 0) and Color(255, 196, 82, 155) or Color(92, 198, 255, 125)
				H.draw_world_ring(spk.x, spk.y, spk.z or 128, spk.r or 375, col, 1.25)
				local sc, vis = Render.WorldToScreen(Vector(spk.x, spk.y, (spk.z or 128) + 18))
				if vis and sc then
					local txt = (arm > 0) and string.format(L("arc_hud_sec_fmt"), arm) or string.format("%.0f", math.max(0, spk.die_time - now))
					local ts = H.text_size(R.font_b, 10, txt)
					H.panel_fill(sc.x - ts.x * 0.5 - 4, sc.y - ts.y * 0.5 - 2, ts.x + 8, ts.y + 4, Color(12, 15, 22, 185), 4)
					Render.Text(R.font_b, 10, txt, Vec2(sc.x - ts.x * 0.5, sc.y - ts.y * 0.5), col)
				end
			end
		end
	end

	if (ui.vis_rune_ring and ui.vis_rune_ring:Get()) or (ui.rune_click_cast and ui.rune_click_cast:Get()) then
		local w_ab = NPC.GetAbility(me, "arc_warden_magnetic_field")
		local w_lvl = w_ab and (Ability.GetLevel(w_ab) or 0) or 0
		if w_lvl > 0 then
			local pull_r = H.ability_sv(w_ab, "rune_pull_radius", 800)
			local cr = H.ability_range(me, w_ab, 900)
			local mp = H.get_pos(me)
			local alt_held = Input.IsKeyDown(Enum.ButtonCode.KEY_LALT, true) or Input.IsKeyDown(Enum.ButtonCode.KEY_RALT, true)
			local cutoff = ui.rune_cutoff_min and ui.rune_cutoff_min:Get() or 0
			local allow_click = (ui.rune_click_cast and ui.rune_click_cast:Get())
				and (cutoff == 0 or (H.dota_time() / 60) < cutoff)
				and ((not (ui.rune_alt_only and ui.rune_alt_only:Get())) or alt_held)
			local show_rings = ui.vis_rune_ring and ui.vis_rune_ring:Get()
			local mx, my = Input.GetCursorPos()

			if (not R.live_runes_cache) or (now - (R.live_runes_at or -999)) >= 0.15 or now < (R.live_runes_at or 0) then
				R.live_runes_at = now
				local cached = {}
				if Runes and type(Runes.GetAll) == "function" then
					local runes = Runes.GetAll()
					for i = 1, #runes do
						local rn = runes[i]
						if rn and Entity.IsEntity(rn) and not Entity.IsDormant(rn) then
							local rp = H.get_pos(rn)
							if rp then
								cached[#cached + 1] = { x = rp.x, y = rp.y, z = rp.z, live = true }
							end
						end
					end
				end
				R.live_runes_cache = cached
			end
			local spots = R.live_runes_cache or {}

			for si = 1, #spots do
				local pt = spots[si]
				if mp then
					local d_mr = H.dist2d_xy(mp.x, mp.y, pt.x, pt.y)
					if d_mr <= pull_r + cr + 380 then
						local in_self = (d_mr <= pull_r - 35)
						local r_col = in_self and Color(94, 240, 186, 155) or Color(255, 206, 86, 130)
						if show_rings then
							H.draw_world_ring(pt.x, pt.y, (pt.z or 128) + 8, pull_r, r_col, 1.35)
						end
						if allow_click and d_mr > 140 and d_mr <= pull_r + cr - 30 then
							local dx, dy = pt.x - mp.x, pt.y - mp.y
							local dl = math.max(1, d_mr)
							local cast_step = math.max(0, math.min(cr - 30, d_mr - (pull_r - 65)))
							local cast_pos = H.ground_pos(mp.x + (dx / dl) * cast_step, mp.y + (dy / dl) * cast_step)
							local vis_step = (cast_step < 75) and math.min(d_mr * 0.45, 115) or cast_step
							local vis_pos = H.ground_pos(mp.x + (dx / dl) * vis_step, mp.y + (dy / dl) * vis_step)
							local sp, vis = Render.WorldToScreen(vis_pos)
							local sr, vr = Render.WorldToScreen(Vector(pt.x, pt.y, (pt.z or 128) + 12))
							if vis and sp then
								if vr and sr then
									Render.Line(sp, sr, H.panel_alpha(r_col, 0.55), 1.1)
								end
								local hs = 12
								local hov = mx >= sp.x - hs and mx <= sp.x + hs and my >= sp.y - hs and my <= sp.y + hs
								H.panel_fill(sp.x - hs, sp.y - hs, hs * 2, hs * 2, H.panel_alpha(theme.main_background, hov and 0.96 or 0.80), 6)
								local ih = H.img("panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c")
								if ih then
									Render.Image(ih, Vec2(sp.x - 9, sp.y - 9), Vec2(18, 18), Color(255, 255, 255, hov and 255 or 220), 4, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
								end
								Render.Rect(Vec2(sp.x - hs, sp.y - hs), Vec2(sp.x + hs, sp.y + hs), hov and ac or r_col, 6, Enum.DrawFlags.RoundCornersAll, hov and 1.5 or 1.1)
								R.rune_spot_hits[#R.rune_spot_hits + 1] = { x = sp.x - hs, y = sp.y - hs, w = hs * 2, h = hs * 2, pos = cast_pos }
							end
						end
					end
				end
			end
		end
	end

	if ui.vis_target and ui.vis_target:Get() then
		local tgt = state.combat.target or state.clone_toggle_target
		if tgt and Entity.IsNPC(tgt) and Entity.IsAlive(tgt) and not Entity.IsDormant(tgt) then
			local tp = H.get_pos(tgt)
			local mp = H.get_pos(me)
			if tp then
				H.draw_world_ring(tp.x, tp.y, tp.z, 66, Color(ac.r, ac.g, ac.b, 200), 1.7)
				local st, vt = Render.WorldToScreen(tp)
				if vt and st and state.capture ~= nil and tgt == state.capture.ent then
					local lbl = L("arc_hud_capture_tag")
					local ls = H.text_size(R.font_b, 10, lbl)
					local pw, ph = ls.x + 10, ls.y + 4
					H.panel_fill(st.x - pw * 0.5, st.y + 18, pw, ph, Color(12, 16, 24, 210), 4)
					Render.Rect(Vec2(st.x - pw * 0.5, st.y + 18), Vec2(st.x + pw * 0.5, st.y + 18 + ph), Color(ac.r, ac.g, ac.b, 200), 4, Enum.DrawFlags.RoundCornersAll, 1)
					Render.Text(R.font_b, 10, lbl, Vec2(st.x - ls.x * 0.5, st.y + 20), ac)
				end
				if vt and st and mp then
					local sm, vm = Render.WorldToScreen(mp)
					if vm and sm then
						Render.Line(sm, st, Color(ac.r, ac.g, ac.b, 95), 1.2)
					end
					if clone and Entity.IsNPC(clone) and Entity.IsAlive(clone)
						and (state.clone_in_main_combo or state.was_in_clone_combo)
					then
						local cp = H.get_pos(clone)
						local sc, vc = nil, false
						if cp then sc, vc = Render.WorldToScreen(cp) end
						if vc and sc then
							Render.Line(sc, st, Color(94, 224, 255, 115), 1.2)
						end
					end
				end
			end
		end
	end

	if ui.vis_clone_head and ui.vis_clone_head:Get() and clone and Entity.IsNPC(clone) and Entity.IsAlive(clone) then
		local cp = H.get_pos(clone)
		if cp then
			local sc, vc = Render.WorldToScreen(Vector(cp.x, cp.y, cp.z + 185))
			if vc and sc then
				local lbl, col = H.clone_status_label(state.clone_mode_str, now)
				local rem = H.double_remaining(clone, now)
				local txt = lbl .. " " .. string.format(L("arc_hud_sec_fmt"), rem)
				local ts = H.text_size(R.font_b, 10, txt)
				local pw, ph = ts.x + 10, ts.y + 4
				H.panel_fill(sc.x - pw * 0.5, sc.y - ph, pw, ph, Color(12, 16, 24, 200), 4)
				Render.Rect(Vec2(sc.x - pw * 0.5, sc.y - ph), Vec2(sc.x + pw * 0.5, sc.y), H.panel_alpha(col, 0.65), 4, Enum.DrawFlags.RoundCornersAll, 1)
				Render.Text(R.font_b, 10, txt, Vec2(sc.x - ts.x * 0.5, sc.y - ph + 2), col)
			end
		end
	end

	if ui.anti_init and ui.anti_init:Get() and state.blocker.has_any then
		for _, sh in pairs(state.blocker.shots) do
			if sh and now < (sh.expire or 0) then
				local el = math.max(0, now - (sh.born or now))
				local trav = math.min(sh.max_dist, sh.speed * el)
				local p1 = H.ground_pos(sh.ox + sh.dx * trav, sh.oy + sh.dy * trav)
				local p2 = H.ground_pos(sh.ox + sh.dx * sh.max_dist, sh.oy + sh.dy * sh.max_dist)
				local s1, v1 = Render.WorldToScreen(p1)
				local s2, v2 = Render.WorldToScreen(p2)
				if v1 and v2 and s1 and s2 then
					Render.Line(s1, s2, Color(255, 76, 76, 210), 2.0)
				end
				if sh.ix and sh.iy then
					local si, vi = Render.WorldToScreen(H.ground_pos(sh.ix, sh.iy))
					if vi and si then
						Render.Circle(si, 11, Color(255, 196, 68, 240), 2.0)
					end
				end
			end
		end
	end
end

function H.draw_rune_cursor()
	if not state.is_hero_active or not ui.enable:Get() then return end
	local al = state.rune_alert_cache
	if not al then return end
	if Menu and Menu.Opened and Menu.Opened() then return end
	H.ensure_render()
	local theme = H.panel_theme()
	local mx, my = Input.GetCursorPos()
	local txt = al.lbl .. " " .. string.format(L("arc_hud_sec_int_fmt"), al.sec)
	local ts = H.text_size(R.font_b, 10, txt)
	local pw, ph = ts.x + 10, ts.y + 4
	local bx, by = mx + 18, my + 18
	H.panel_fill(bx, by, pw, ph, H.panel_alpha(theme.main_background, 0.84), 4)
	Render.Rect(Vec2(bx, by), Vec2(bx + pw, by + ph), H.panel_alpha(al.col, 0.65), 4, Enum.DrawFlags.RoundCornersAll, 1)
	Render.Text(R.font_b, 10, txt, Vec2(bx + 5, by + 2), al.col)
end

function H.rune_markers_on_key(data)
	if not state.is_hero_active or not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if state.util.rune_spot_captured then
			state.util.rune_spot_captured = false
			return false
		end
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	if Input.IsInputCaptured() or (Menu and Menu.Opened and Menu.Opened()) then return true end
	local hits = R.rune_spot_hits or {}
	if #hits == 0 then return true end
	local mx, my = Input.GetCursorPos()
	for i = 1, #hits do
		local h = hits[i]
		if mx >= h.x and mx <= h.x + h.w and my >= h.y and my <= h.y + h.h then
			local me = Heroes.GetLocal()
			local w_ab = me and NPC.GetAbility(me, "arc_warden_magnetic_field") or nil
			local now_rk = GameRules.GetGameTime()
			if me and Entity.IsAlive(me) and H.is_ability_ready(me, w_ab, now_rk) then
				if H.cast_pos(me, w_ab, h.pos, now_rk, "rune_click", nil) and h.pos then
					H.record_rune_pull(h.pos.x, h.pos.y, now_rk, false)
				end
				state.util.rune_spot_captured = true
				return false
			end
			return true
		end
	end
	return true
end

function H.clone_status_label(mode_str, now)
	if mode_str == "COMBO" then return L("arc_hud_st_combo"), Color(245, 96, 96, 255) end
	if mode_str == "DOUBLE FIELD" then return L("arc_hud_st_dfield"), Color(84, 232, 255, 255) end
	if mode_str == "AUTO FARM" then return L("arc_hud_st_farm"), Color(94, 224, 140, 255) end
	if mode_str == "PUSH" then return L("arc_hud_st_push"), Color(255, 198, 72, 255) end
	if mode_str == "MANUAL" then
		local mrem = math.max(0, (state.clone_manual_until or 0) - (now or 0))
		local lbl = mrem > 0.1 and (L("arc_hud_st_manual") .. " " .. string.format(L("arc_hud_sec_int_fmt"), math.ceil(mrem))) or L("arc_hud_st_manual")
		return lbl, Color(255, 188, 92, 255)
	end
	if mode_str == "RETREAT" then return L("arc_hud_st_retreat"), Color(255, 138, 86, 255) end
	if mode_str == "LAST STAND" then return L("arc_hud_st_laststand"), Color(255, 92, 68, 255) end
	if mode_str == "SAVE" then return L("arc_hud_st_save"), Color(102, 232, 168, 255) end
	if mode_str == "BLOCK" then return L("arc_hud_st_block"), Color(255, 102, 140, 255) end
	if mode_str == "RUNE" then return L("arc_hud_st_rune"), Color(255, 224, 96, 255) end
	if mode_str == "IDLE" then return L("arc_hud_st_idle"), Color(168, 184, 212, 240) end
	return L("arc_hud_st_dead"), Color(138, 144, 158, 215)
end

function H.selected_hud_unit(me, clone)
	if not me then return nil end
	local pl = Players.GetLocal()
	if not pl then return nil end
	local sel = Player.GetSelectedUnits(pl)
	if type(sel) ~= "table" or #sel == 0 then return nil end
	local u = sel[1]
	if u ~= me and (not clone or u ~= clone) then return nil end
	if R.lower_hud_panel and R.lower_hud_panel:IsValid() and not R.lower_hud_panel:IsVisible() then
		return nil
	end
	return u
end

function H.refresh_inv_rects(scr, now)
	local has_inv = next(R.inv_rects) ~= nil
	local ttl = has_inv and 2.5 or 0.65
	if (now >= (R.inv_rects_at or 0)) and (now - (R.inv_rects_at or 0) < ttl) and R.inv_rects_w == scr.x and R.inv_rects_h == scr.y then return end
	R.inv_rects_at = now
	R.inv_rects_w = scr.x
	R.inv_rects_h = scr.y
	R.inv_rects = {}
	R.inv_panels = {}
	if not Panorama or type(Panorama.GetPanelByPath) ~= "function" then return end
	local hud = Panorama.GetPanelByPath({ "DotaHud", "Hud", "HUDElements", "lower_hud" })
	R.lower_hud_panel = hud
	for slot = 0, 5 do
		local name = "inventory_slot_" .. slot
		local p = hud and hud:FindChildTraverse(name) or (Panorama.GetPanelByName and Panorama.GetPanelByName(name, false))
		if p and p:IsValid() and p:IsVisible() then
			local b = p:GetBounds()
			if b and b.w and b.w > 12 and b.h > 12 and b.x >= 0 and b.x < scr.x and b.y >= 0 and b.y < scr.y then
				R.inv_rects[slot] = { x = b.x, y = b.y, w = b.w, h = b.h }
				R.inv_panels[slot] = p
			end
		end
	end
end

function H.draw_inventory_badges(me, clone, scr, now)
	R.inv_hits = {}
	if not (ui.inv_badges and ui.inv_badges:Get()) then return end
	if Menu and type(Menu.Opened) == "function" and Menu.Opened() then return end
	local hud_u = H.selected_hud_unit(me, clone)
	if not hud_u then return end
	H.ensure_render()
	H.refresh_inv_rects(scr, now)
	local need_cache = (R.inv_badge_unit ~= hud_u)
		or (not R.inv_badge_cache_at)
		or (now - R.inv_badge_cache_at) >= 0.10
		or now < R.inv_badge_cache_at
	if need_cache then
		R.inv_badge_unit = hud_u
		R.inv_badge_cache_at = now
		local nc = {}
		for slot = 0, 5 do
			local it = NPC.GetItemByIndex(hud_u, slot)
			if it then
				local inm = Ability.GetName(it) or ""
				local info = (inm == "item_hand_of_midas" and clone and hud_u == clone)
					and { w = "auto_midas_clone" }
					or K.HUD_INV_ITEMS[inm]
				if info and ui[info.w] then
					local is_on = false
					if info.blink then
						is_on = (ui.use_items:Get("item_blink") == true) and (ui[info.w]:Get() ~= 3)
					elseif info.item then
						is_on = (ui[info.w]:Get(info.item) == true)
					else
						is_on = (ui[info.w]:Get() == true)
					end
					nc[slot] = { info = info, on = is_on, item_nm = inm }
				end
			end
		end
		R.inv_badge_cache = nc
	end
	if not R.inv_badge_cache or next(R.inv_badge_cache) == nil then return end
	local th = H.panel_theme()
	local accent = th.primary
	local fsz = math.max(9, math.floor(scr.y / 102))
	local on_lbl = L("arc_badge_on")
	local off_lbl = L("arc_badge_off")
	local bw_fixed = math.max(30, math.floor(math.max(H.text_size(R.font_b, fsz, on_lbl).x, H.text_size(R.font_b, fsz, off_lbl).x) + 10))
	local ctrl_req = ui.inv_ctrl and ui.inv_ctrl:Get()
	local ctrl_down = ctrl_req and H.ctrl_held()
	local alt_down = (not ctrl_req) and (Input.IsKeyDown(Enum.ButtonCode.KEY_LALT, true) or Input.IsKeyDown(Enum.ButtonCode.KEY_RALT, true))
	local mx, my = Input.GetCursorPos()
	if R.inv_swallow_up and (os.clock() - (R.inv_last_at or 0)) > 1.0 and not Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
		R.inv_swallow_up = false
	end
	for slot = 0, 5 do
		local b = R.inv_rects[slot]
		local entry = R.inv_badge_cache[slot]
		local sp = R.inv_panels and R.inv_panels[slot]
		local sp_vis = (sp ~= nil) and sp:IsValid() and sp:IsVisible()
		if b and entry and sp_vis then
			local info = entry.info
			local is_on = entry.on
			local lbl = is_on and on_lbl or off_lbl
			local bw = bw_fixed
			local tsz = H.text_size(R.font_b, fsz, lbl)
			local bh = math.max(16, math.floor(tsz.y + 5))
			local bx = math.floor(b.x + b.w - bw - 1)
			local by = math.floor(b.y + 1)
			local full_slot = ctrl_req or alt_down
			local hx, hy, hw, hh
			if full_slot then
				hx, hy, hw, hh = b.x, b.y, b.w, b.h
			else
				hx = math.max(b.x, bx - 2)
				hy = math.max(b.y, by - 2)
				hw = math.min(b.x + b.w - hx, bw + 4)
				hh = math.min(b.y + b.h - hy, bh + 4)
			end
			local hov = (not ctrl_req or ctrl_down) and (mx >= hx and mx <= hx + hw and my >= hy and my <= hy + hh)
			H.panel_fill(bx, by, bw, bh, H.panel_alpha(th.main_background, 0.92), 3)
			if is_on then
				H.panel_fill(bx, by, bw, bh, H.panel_alpha(accent, 0.16), 3)
			end
			Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), hov and accent or (is_on and H.panel_alpha(accent, 0.58) or th.outline), 3, Enum.DrawFlags.RoundCornersAll, 1.0)
			Render.Text(R.font_b, fsz, lbl, Vec2(bx + math.floor((bw - tsz.x) * 0.5), by + math.floor((bh - tsz.y) * 0.5)), is_on and accent or th.primary_widgets_text)
			if not ctrl_req or ctrl_down then
				R.inv_hits[#R.inv_hits + 1] = { x = hx, y = hy, w = hw, h = hh, slot = slot, info = info, unit = hud_u, item_nm = entry.item_nm }
			end
		end
	end
end

function H.inv_badges_on_key(data)
	if not state.is_hero_active or not data then return true end
	if not (ui.inv_badges and ui.inv_badges:Get()) then return true end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if R.inv_swallow_up then
			R.inv_swallow_up = false
			return false
		end
		R.inv_badge_cache_at = -999
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	if Input.IsInputCaptured() then return true end
	if Menu and type(Menu.Opened) == "function" and Menu.Opened() then return true end
	if ui.inv_ctrl and ui.inv_ctrl:Get() and not H.ctrl_held() then return true end
	local hits = R.inv_hits or {}
	if #hits == 0 then return true end
	local mx, my = Input.GetCursorPos()
	for i = 1, #hits do
		local h = hits[i]
		if mx >= h.x and mx <= h.x + h.w and my >= h.y and my <= h.y + h.h then
			local me = Heroes.GetLocal()
			local cl = (state.clone_ref and Entity.IsNPC(state.clone_ref) and Entity.IsAlive(state.clone_ref)) and state.clone_ref or nil
			local cur_u = H.selected_hud_unit(me, cl)
			local cur_it = (cur_u and h.slot ~= nil) and NPC.GetItemByIndex(cur_u, h.slot) or nil
			local cur_nm = cur_it and (Ability.GetName(cur_it) or "") or ""
			if cur_u ~= nil and cur_u == h.unit and cur_nm == h.item_nm then
				local clk = os.clock()
				local wkey = h.info.item or h.info.w
				local same_w = (R.inv_last_w == wkey)
				if (clk - (R.inv_last_at or 0)) >= (same_w and 0.16 or 0.06) then
					local w = ui[h.info.w]
					if w then
						local new_on
						if h.info.blink then
							local cur_b = w:Get()
							local is_on_now = (ui.use_items:Get("item_blink") == true) and (cur_b ~= 3)
							if is_on_now then
								if cur_b == 0 or cur_b == 1 or cur_b == 2 then
									R.last_blink_mode = cur_b
								end
								w:Set(3)
								new_on = false
							else
								ui.use_items:Set("item_blink", true)
								if (ui.use_items:Get("item_blink") == true) ~= true and type(ui.use_items.ListEnabled) == "function" then
									local bl_cur = ui.use_items:ListEnabled() or {}
									local bl_next = {}
									local bl_has = false
									for li = 1, #bl_cur do
										bl_next[#bl_next + 1] = bl_cur[li]
										if bl_cur[li] == "item_blink" then bl_has = true end
									end
									if not bl_has then bl_next[#bl_next + 1] = "item_blink" end
									ui.use_items:Set(bl_next)
								end
								local restore = (R.last_blink_mode == 0 or R.last_blink_mode == 1 or R.last_blink_mode == 2) and R.last_blink_mode or 0
								w:Set(restore)
								new_on = true
							end
						elseif h.info.item then
							new_on = not (w:Get(h.info.item) == true)
							w:Set(h.info.item, new_on)
							if (w:Get(h.info.item) == true) ~= new_on and type(w.Set) == "function" and type(w.ListEnabled) == "function" then
								local cur_list = w:ListEnabled() or {}
								local next_list = {}
								local inserted = false
								for li = 1, #cur_list do
									local id_l = cur_list[li]
									if id_l == h.info.item then
										if new_on then
											next_list[#next_list + 1] = id_l
											inserted = true
										end
									else
										next_list[#next_list + 1] = id_l
									end
								end
								if new_on and not inserted then
									next_list[#next_list + 1] = h.info.item
								end
								w:Set(next_list)
								new_on = (w:Get(h.info.item) == true)
							end
						else
							new_on = not (w:Get() == true)
							w:Set(new_on)
						end
						refresh_disabled()
						if R.inv_badge_cache and h.slot ~= nil and R.inv_badge_cache[h.slot] then
							R.inv_badge_cache[h.slot].on = new_on
						end
						R.inv_badge_cache_at = -999
						R.inv_last_at = clk
						R.inv_last_w = wkey
						R.inv_swallow_up = true
						H.log_dbg("INV BADGE " .. tostring(wkey) .. " -> " .. tostring(new_on))
						return false
					end
				else
					R.inv_swallow_up = true
					return false
				end
			end
		end
	end
	return true
end

function H.draw_clone_panel(me, clone, scr, now)
	if not (ui.clone_panel and ui.clone_panel:Get()) then
		state.hud.cpanel_rect = nil
		state.hud.cpanel_farm_rect = nil
		state.hud.cpanel_fd_tog_rect = nil
		state.hud.cpanel_fd_rect = nil
		state.hud.cpanel_fd_btns = {}
		return
	end
	H.ensure_render()
	local theme = H.panel_theme()
	local sc = H.clamp((ui.clone_panel_scale and ui.clone_panel_scale:Get() or 100) * 0.01, 0.75, 1.5)
	local pad = math.floor(8 * sc)
	local slot_w = math.floor(32 * sc)
	local slot_h = math.floor(23 * sc)
	local slot_gap = math.max(3, math.floor(4 * sc))
	local bar_w = slot_w * 6 + slot_gap * 5
	local w = bar_w + pad * 2
	local ic_sz = math.floor(20 * sc)
	local bar_ttl_h = math.max(4, math.floor(4 * sc))
	local bar_hp_h = math.max(10, math.floor(11 * sc))

	local cl_alive = (clone ~= nil and Entity.IsNPC(clone) and Entity.IsAlive(clone))
	local has_cl_items = false
	local cl_items = {}
	if cl_alive then
		for slot = 0, 5 do
			local it = NPC.GetItemByIndex(clone, slot)
			if it then
				local inm = Ability.GetName(it) or ""
				if inm ~= "" then
					has_cl_items = true
					cl_items[slot + 1] = {
						nm = inm,
						cd = Ability.GetCooldown(it) or 0,
						ch = (Item and type(Item.GetCurrentCharges) == "function") and (Item.GetCurrentCharges(it) or 0) or 0,
					}
				end
			end
		end
	end

	local h = pad + ic_sz + math.floor(6 * sc) + bar_ttl_h + pad
	if cl_alive then
		h = h + math.floor(5 * sc) + bar_hp_h
	end
	if has_cl_items then
		h = h + math.floor(6 * sc) + slot_h
	end

	local show_fd = (ui.hud_farm_ctrl and ui.hud_farm_ctrl:Get()) == true
	if show_fd and state.hud.farm_drawer_open == nil then
		state.hud.farm_drawer_open = (H.upd_kv_get("hud_fdraw", "0") == "1")
	end
	local fd_gap = math.max(3, math.floor(4 * sc))
	local fd_tog_h = math.max(18, math.floor(20 * sc))
	local fd_bar_h = math.max(26, math.floor(28 * sc))
	if state.hud.cpanel_btn_down and (os.clock() - (state.hud.cpanel_click_at or 0)) > 1.0 and not Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
		state.hud.cpanel_btn_down = false
	end
	local extra_h = show_fd and (fd_gap + fd_tog_h + (state.hud.farm_drawer_open and (fd_gap + fd_bar_h) or 0)) or 0

	if state.hud.cpanel_x == nil then
		local sx = tonumber(H.upd_kv_get("hud_cp_x", ""))
		local sy = tonumber(H.upd_kv_get("hud_cp_y", ""))
		state.hud.cpanel_x = sx or math.floor(scr.x * 0.02)
		state.hud.cpanel_y = sy or math.floor(scr.y * 0.42)
	end
	if state.hud.cpanel_drag then
		if Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
			local mx, my = Input.GetCursorPos()
			state.hud.cpanel_x = H.clamp(mx - state.hud.cpanel_drag.ox, 6, scr.x - w - 6)
			state.hud.cpanel_y = H.clamp(my - state.hud.cpanel_drag.oy, 6, scr.y - (h + extra_h) - 6)
		else
			H.upd_kv_set("hud_cp_x", tostring(math.floor(state.hud.cpanel_x)))
			H.upd_kv_set("hud_cp_y", tostring(math.floor(state.hud.cpanel_y)))
			state.hud.cpanel_drag = nil
		end
	end
	local px = math.floor(H.clamp(state.hud.cpanel_x, 6, scr.x - w - 6))
	local py = math.floor(H.clamp(state.hud.cpanel_y, 6, scr.y - (h + extra_h) - 6))
	state.hud.cpanel_rect = { x = px, y = py, w = w, h = h }

	H.panel_frame(px, py, w, h, theme, theme.main_background, 7, 0.92, false)

	local ih = H.img("panorama/images/spellicons/arc_warden_tempest_double_png.vtex_c")
	if ih then
		Render.Image(ih, Vec2(px + pad, py + pad), Vec2(ic_sz, ic_sz), Color(255, 255, 255, cl_alive and 255 or 115), 4, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
	end
	local tx = px + pad + ic_sz + math.floor(6 * sc)
	local f_ttl = math.max(10, math.floor(11 * sc))
	local f_sm = math.max(8, math.floor(9.5 * sc))
	Render.Text(R.font_b, f_ttl, L("arc_hud_clone_title"), Vec2(tx, py + pad - 1), theme.active_widgets_text)

	local rem, dur = H.double_remaining(cl_alive and clone or nil, now)
	local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
	local ult_lvl = ult and (Ability.GetLevel(ult) or 0) or 0
	local ult_cd = ult and (Ability.GetCooldown(ult) or 0) or 0
	local ult_max_cd = ult and math.max(1, Ability.GetCooldownLength(ult) or 50) or 50
	local sub_t, sub_col
	if cl_alive then
		sub_t, sub_col = string.format(L("arc_hud_sec_fmt"), rem), theme.primary
	elseif ult_lvl <= 0 then
		sub_t, sub_col = L("arc_hud_not_learned"), Color(160, 168, 184, 215)
	elseif ult_cd > 0.1 then
		sub_t, sub_col = string.format(L("arc_hud_cd_fmt"), ult_cd), theme.primary_widgets_text
	elseif not Ability.IsCastable(ult, NPC.GetMana(me) or 0) then
		sub_t, sub_col = L("arc_hud_no_mana"), Color(255, 168, 86, 235)
	else
		sub_t, sub_col = L("arc_hud_ready"), Color(94, 224, 140, 240)
	end
	Render.Text(R.font_b, f_sm, sub_t, Vec2(tx, py + pad + math.floor(11 * sc)), sub_col)

	local st_lbl, st_col = H.clone_status_label(cl_alive and state.clone_mode_str or "DEAD", now)
	local st_sz = H.text_size(R.font_b, f_sm, st_lbl)
	local st_pw = st_sz.x + 8
	local st_ph = st_sz.y + 4
	local st_x = px + w - pad - st_pw
	local st_y = py + pad
	H.panel_fill(st_x, st_y, st_pw, st_ph, Color(st_col.r, st_col.g, st_col.b, 30), 4)
	Render.Rect(Vec2(st_x, st_y), Vec2(st_x + st_pw, st_y + st_ph), Color(st_col.r, st_col.g, st_col.b, 95), 4, Enum.DrawFlags.RoundCornersAll, 1)
	Render.Text(R.font_b, f_sm, st_lbl, Vec2(st_x + 4, st_y + 2), st_col)

	local farm_tog = (ui.farm_key and ui.farm_key:IsToggled()) == true
	local idle_m = ui.idle_mode and ui.idle_mode:Get() or 1
	local farm_armed = H.is_clone_farm_active()
	local fm_lbl, fm_col
	if farm_armed then
		fm_lbl, fm_col = L("arc_hud_mode_farm_on"), Color(94, 224, 140, 245)
	elseif idle_m == 2 and (not farm_tog) and state.hud and state.hud.farm_paused_auto then
		fm_lbl, fm_col = L("arc_hud_mode_farm_paused"), Color(255, 198, 86, 235)
	elseif idle_m == 1 then
		fm_lbl, fm_col = L("arc_hud_mode_escort"), Color(148, 174, 212, 225)
	else
		fm_lbl, fm_col = L("arc_hud_mode_farm_off"), Color(152, 158, 172, 210)
	end
	local fm_sz = H.text_size(R.font_b, f_sm, fm_lbl)
	local fm_pw = fm_sz.x + 8
	local fm_ph = fm_sz.y + 4
	local fm_x = st_x - fm_pw - 4
	local fm_y = st_y
	if fm_x > tx + 34 then
		local mx_c, my_c = Input.GetCursorPos()
		local fm_hov = mx_c >= fm_x and mx_c <= fm_x + fm_pw and my_c >= fm_y and my_c <= fm_y + fm_ph
		H.panel_fill(fm_x, fm_y, fm_pw, fm_ph, Color(fm_col.r, fm_col.g, fm_col.b, fm_hov and 48 or 24), 4)
		Render.Rect(Vec2(fm_x, fm_y), Vec2(fm_x + fm_pw, fm_y + fm_ph), Color(fm_col.r, fm_col.g, fm_col.b, fm_hov and 180 or 80), 4, Enum.DrawFlags.RoundCornersAll, 1)
		Render.Text(R.font_b, f_sm, fm_lbl, Vec2(fm_x + 4, fm_y + 2), fm_col)
		state.hud.cpanel_farm_rect = { x = fm_x, y = fm_y, w = fm_pw, h = fm_ph }
	else
		state.hud.cpanel_farm_rect = nil
	end

	local bar_x = px + pad
	local cur_y = py + pad + ic_sz + math.floor(6 * sc)
	local bar_pct = cl_alive and H.clamp(rem / dur, 0, 1) or (ult_cd > 0.1 and H.clamp(1.0 - (ult_cd / ult_max_cd), 0, 1) or 1.0)
	local bar_col = cl_alive and theme.primary or (ult_cd > 0.1 and Color(130, 142, 168, 165) or Color(94, 224, 140, 195))
	H.panel_fill(bar_x, cur_y, bar_w, bar_ttl_h, Color(255, 255, 255, 18), 2)
	if bar_pct > 0.005 then
		H.panel_fill(bar_x, cur_y, math.max(3, bar_w * bar_pct), bar_ttl_h, bar_col, 2)
	end
	cur_y = cur_y + bar_ttl_h

	if cl_alive then
		cur_y = cur_y + math.floor(5 * sc)
		local half_w = math.floor((bar_w - 4) * 0.5)
		local hp_cur = math.floor(Entity.GetHealth(clone) or 0)
		local hp_max = math.max(1, Entity.GetMaxHealth(clone) or 1)
		local mp_cur = math.floor(NPC.GetMana(clone) or 0)
		local mp_max = math.max(1, NPC.GetMaxMana(clone) or 1)
		local hp_pct = H.clamp(hp_cur / hp_max, 0, 1)
		local mp_pct = H.clamp(mp_cur / mp_max, 0, 1)
		H.panel_fill(bar_x, cur_y, half_w, bar_hp_h, Color(20, 34, 26, 210), 3)
		if hp_pct > 0 then
			H.panel_fill(bar_x, cur_y, math.max(3, half_w * hp_pct), bar_hp_h, Color(64, 198, 114, 225), 3)
		end
		local hp_t = tostring(hp_cur)
		local hp_ts = H.text_size(R.font_b, f_sm, hp_t)
		Render.Text(R.font_b, f_sm, hp_t, Vec2(bar_x + (half_w - hp_ts.x) * 0.5, cur_y + (bar_hp_h - hp_ts.y) * 0.5), Color(242, 252, 246, 245))

		local mp_x = bar_x + half_w + 4
		H.panel_fill(mp_x, cur_y, half_w, bar_hp_h, Color(18, 28, 42, 210), 3)
		if mp_pct > 0 then
			H.panel_fill(mp_x, cur_y, math.max(3, half_w * mp_pct), bar_hp_h, Color(62, 152, 242, 225), 3)
		end
		local mp_t = tostring(mp_cur)
		local mp_ts = H.text_size(R.font_b, f_sm, mp_t)
		Render.Text(R.font_b, f_sm, mp_t, Vec2(mp_x + (half_w - mp_ts.x) * 0.5, cur_y + (bar_hp_h - mp_ts.y) * 0.5), Color(240, 248, 255, 245))
		cur_y = cur_y + bar_hp_h
	end

	if has_cl_items then
		cur_y = cur_y + math.floor(6 * sc)
		local f_cd = math.max(8, math.floor(9.5 * sc))
		for s = 1, 6 do
			local sx = bar_x + (s - 1) * (slot_w + slot_gap)
			H.panel_fill(sx, cur_y, slot_w, slot_h, Color(255, 255, 255, 12), 4)
			local rec = cl_items[s]
			if rec then
				local short = rec.nm:gsub("^item_", "")
				local tex = H.img("panorama/images/items/" .. short .. "_png.vtex_c")
				if tex then
					local on_cd = rec.cd > 0.1
					Render.Image(tex, Vec2(sx, cur_y), Vec2(slot_w, slot_h), Color(255, 255, 255, on_cd and 115 or 248), 4, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
					if on_cd then
						H.panel_fill(sx, cur_y, slot_w, slot_h, Color(8, 10, 16, 148), 4)
						local ct = string.format("%.0f", math.ceil(rec.cd))
						local cts = H.text_size(R.font_b, f_cd, ct)
						Render.Text(R.font_b, f_cd, ct, Vec2(sx + (slot_w - cts.x) * 0.5, cur_y + (slot_h - cts.y) * 0.5), Color(248, 250, 255, 255))
					elseif rec.ch > 0 and rec.ch <= 99 then
						local cht = tostring(rec.ch)
						local chts = H.text_size(R.font_b, math.max(8, f_cd - 1), cht)
						H.panel_fill(sx + slot_w - chts.x - 4, cur_y + slot_h - chts.y - 2, chts.x + 3, chts.y + 1, Color(10, 12, 18, 190), 2)
						Render.Text(R.font_b, math.max(8, f_cd - 1), cht, Vec2(sx + slot_w - chts.x - 2, cur_y + slot_h - chts.y - 1), Color(255, 232, 130, 255))
					end
				end
			end
			Render.Rect(Vec2(sx, cur_y), Vec2(sx + slot_w, cur_y + slot_h), H.panel_alpha(theme.outline, rec and 0.85 or 0.45), 4, Enum.DrawFlags.RoundCornersAll, 1)
		end
	end

	if show_fd then
		local is_auto = (ui.farm_tp_auto and ui.farm_tp_auto:Get()) == true
		local is_top = (ui.farm_tp_top and ui.farm_tp_top:Get()) == true
		local is_mid = (ui.farm_tp_mid and ui.farm_tp_mid:Get()) == true
		local is_bot = (ui.farm_tp_bot and ui.farm_tp_bot:Get()) == true
		local is_jgl = (ui.farm_jungle and ui.farm_jungle:Get()) == true
		local lparts = {}
		if is_auto then
			lparts[#lparts + 1] = L("arc_hud_fd_auto")
		else
			if is_top then lparts[#lparts + 1] = L("arc_hud_fd_top") end
			if is_mid then lparts[#lparts + 1] = L("arc_hud_fd_mid") end
			if is_bot then lparts[#lparts + 1] = L("arc_hud_fd_bot") end
		end
		local sum_t = (#lparts > 0) and table.concat(lparts, "/") or ""
		if is_jgl then
			sum_t = (sum_t ~= "") and (sum_t .. " + " .. L("arc_hud_fd_jgl")) or L("arc_hud_fd_jgl")
		elseif sum_t == "" then
			sum_t = L("arc_hud_fd_off")
		end
		local mx_f, my_f = Input.GetCursorPos()
		local ty = py + h + fd_gap
		local t_hov = mx_f >= px and mx_f <= px + w and my_f >= ty and my_f <= ty + fd_tog_h
		H.panel_frame(px, ty, w, fd_tog_h, theme, theme.main_background, 5, t_hov and 0.96 or 0.88, false)
		if t_hov then
			Render.Rect(Vec2(px, ty), Vec2(px + w, ty + fd_tog_h), H.panel_alpha(theme.primary, 0.72), 5, Enum.DrawFlags.RoundCornersAll, 1)
		end
		local s_sz = H.text_size(R.font_b, f_sm, sum_t)
		Render.Text(R.font_b, f_sm, sum_t, Vec2(px + pad, math.floor(ty + (fd_tog_h - s_sz.y) * 0.5)), t_hov and theme.active_widgets_text or theme.primary_widgets_text)
		local chev = state.hud.farm_drawer_open and "-" or "+"
		local c_sz = H.text_size(R.font_b, f_sm, chev)
		Render.Text(R.font_b, f_sm, chev, Vec2(px + w - pad - c_sz.x, math.floor(ty + (fd_tog_h - c_sz.y) * 0.5)), theme.primary)
		state.hud.cpanel_fd_tog_rect = { x = px, y = ty, w = w, h = fd_tog_h }

		if state.hud.farm_drawer_open then
			local by = ty + fd_tog_h + fd_gap
			H.panel_frame(px, by, w, fd_bar_h, theme, theme.main_background, 5, 0.92, false)
			state.hud.cpanel_fd_rect = { x = px, y = by, w = w, h = fd_bar_h }
			local bgap = math.max(3, math.floor(4 * sc))
			local pad_v = math.max(4, math.floor(4 * sc))
			local bh = fd_bar_h - pad_v * 2
			local defs = {
				{ id = "auto", lbl = L("arc_hud_fd_auto"), act = is_auto, soft = false, acc = theme.primary },
				{ id = "top", lbl = L("arc_hud_fd_top"), act = (not is_auto) and is_top, soft = is_auto, acc = theme.primary },
				{ id = "mid", lbl = L("arc_hud_fd_mid"), act = (not is_auto) and is_mid, soft = is_auto, acc = theme.primary },
				{ id = "bot", lbl = L("arc_hud_fd_bot"), act = (not is_auto) and is_bot, soft = is_auto, acc = theme.primary },
				{ id = "jgl", lbl = L("arc_hud_fd_jgl"), act = is_jgl, soft = false, acc = Color(94, 224, 140, 245) },
			}
			local btns = {}
			for bi = 1, 5 do
				local d = defs[bi]
				local bx1 = bar_x + math.floor((bi - 1) * (bar_w + bgap) / 5)
				local bx2 = bar_x + math.floor(bi * (bar_w + bgap) / 5) - bgap
				local bw = math.max(16, bx2 - bx1)
				local bby = by + pad_v
				local hx = math.max(px, bx1 - math.floor(bgap * 0.5))
				local hx2 = math.min(px + w, bx2 + math.ceil(bgap * 0.5))
				local hy = by
				local hh = fd_bar_h
				local b_hov = mx_f >= hx and mx_f <= hx2 and my_f >= hy and my_f <= hy + hh
				local fill_a = d.act and (b_hov and 64 or 44) or (d.soft and (b_hov and 34 or 16) or (b_hov and 28 or 10))
				local brd_a = d.act and 210 or (d.soft and 75 or (b_hov and 130 or 45))
				local tc = d.act and d.acc or (d.soft and H.panel_alpha(d.acc, 0.65) or (b_hov and theme.active_widgets_text or Color(152, 158, 172, 200)))
				H.panel_fill(bx1, bby, bw, bh, Color(d.acc.r, d.acc.g, d.acc.b, fill_a), 3)
				Render.Rect(Vec2(bx1, bby), Vec2(bx1 + bw, bby + bh), Color(d.acc.r, d.acc.g, d.acc.b, brd_a), 3, Enum.DrawFlags.RoundCornersAll, 1)
				local bts = H.text_size(R.font_b, f_sm, d.lbl)
				Render.Text(R.font_b, f_sm, d.lbl, Vec2(math.floor(bx1 + (bw - bts.x) * 0.5), math.floor(bby + (bh - bts.y) * 0.5)), tc)
				btns[bi] = { id = d.id, x = hx, y = hy, w = hx2 - hx, h = hh }
			end
			state.hud.cpanel_fd_btns = btns
		else
			state.hud.cpanel_fd_rect = nil
			state.hud.cpanel_fd_btns = {}
		end
	else
		state.hud.cpanel_fd_tog_rect = nil
		state.hud.cpanel_fd_rect = nil
		state.hud.cpanel_fd_btns = {}
	end
end

function H.key_code_name(code)
	if not code or code <= 0 then return nil end
	if not R.key_names then
		local map = {}
		local bc = Enum and Enum.ButtonCode
		if bc then
			local chars = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ"
			for ci = 1, #chars do
				local ch = chars:sub(ci, ci)
				local kv = bc["KEY_" .. ch]
				if type(kv) == "number" and kv > 0 then map[kv] = ch end
			end
			for fi = 1, 24 do
				local fn = "F" .. tostring(fi)
				local kv = bc["KEY_" .. fn]
				if type(kv) == "number" and kv > 0 then map[kv] = fn end
			end
			local custom = {
				{ bc.KEY_MOUSE1, "LMB" }, { bc.KEY_MOUSE2, "RMB" }, { bc.KEY_MOUSE3, "MMB" },
				{ bc.KEY_MOUSE4, "M4" }, { bc.KEY_MOUSE5, "M5" },
				{ bc.KEY_MWHEELUP, "MWU" }, { bc.KEY_MWHEELDOWN, "MWD" },
				{ bc.KEY_LCONTROL, "LCTRL" }, { bc.KEY_RCONTROL, "RCTRL" },
				{ bc.KEY_LSHIFT, "LSHFT" }, { bc.KEY_RSHIFT, "RSHFT" },
				{ bc.KEY_LALT, "LALT" }, { bc.KEY_RALT, "RALT" },
				{ bc.KEY_SPACE, "SPACE" }, { bc.KEY_TAB, "TAB" }, { bc.KEY_CAPSLOCK, "CAPS" },
				{ bc.KEY_BACKQUOTE, "~" }, { bc.KEY_MINUS, "-" }, { bc.KEY_EQUAL, "=" },
				{ bc.KEY_LBRACKET, "[" }, { bc.KEY_RBRACKET, "]" },
				{ bc.KEY_COMMA, "," }, { bc.KEY_PERIOD, "." }, { bc.KEY_SLASH, "/" },
			}
			for i = 1, #custom do
				if type(custom[i][1]) == "number" and custom[i][1] > 0 then
					map[custom[i][1]] = custom[i][2]
				end
			end
		end
		R.key_names = map
	end
	return R.key_names[code] or ("K" .. tostring(code))
end

function H.format_bind_keys(w)
	if not w or type(w.Buttons) ~= "function" then return nil end
	local b1, b2 = w:Buttons()
	local k1 = (b1 and b1 > 0) and H.key_code_name(b1) or nil
	local k2 = (b2 and b2 > 0) and H.key_code_name(b2) or nil
	if k1 and k2 and b1 ~= b2 then return k1 .. "+" .. k2 end
	return k1 or k2
end

function H.probe_umbrella_binds(now)
	local ttl = (Menu and Menu.Opened and Menu.Opened()) and 0.65 or 6.0
	if R.kb_umb_cache and (now - (R.kb_umb_probed_at or -999)) < ttl and now >= (R.kb_umb_probed_at or 0) then
		return R.kb_umb_cache
	end
	R.kb_umb_probed_at = now
	if not Menu or type(Menu.Find) ~= "function" then
		R.kb_umb_cache = {}
		return R.kb_umb_cache
	end
	if not R.kb_umb_defs then
		R.kb_umb_defs = {
			{ lk = "arc_kb_u_aggro", mode = "hold", p = { "Creeps", "Main", "Aggro Deaggro", "Main", "Settings", "Aggro Key" }, en = { "Creeps", "Main", "Aggro Deaggro", "Main", "Settings", "Enable" } },
			{ lk = "arc_kb_u_deaggro", mode = "hold", p = { "Creeps", "Main", "Aggro Deaggro", "Main", "Settings", "Deaggro Key" }, en = { "Creeps", "Main", "Aggro Deaggro", "Main", "Settings", "Enable" } },
			{ lk = "arc_kb_u_block", mode = "hold", p = { "Creeps", "Main", "Creep Blocker", "Main", "General", "Key" }, en = { "Creeps", "Main", "Creep Blocker", "Main", "General", "Enable" } },
			{ lk = "arc_kb_u_lasthit", mode = "hold", mode_p = { "Creeps", "Main", "[v2]Last Hit Helper", "Main", "Global Settings", "Bind Type" }, p = { "Creeps", "Main", "[v2]Last Hit Helper", "Main", "Global Settings", "Key" }, en = { "Creeps", "Main", "[v2]Last Hit Helper", "Main", "Global Settings", "Enable" }, fb = { "Creeps", "Main", "Last Hit Helper", "Main", "Global Settings", "Key" }, fb_en = { "Creeps", "Main", "Last Hit Helper", "Main", "Global Settings", "Enable" } },
			{ lk = "arc_kb_u_stack", mode = "hold", p = { "Creeps", "Main", "Auto Stack", "Main", "General", "Stack Key" }, en = { "Creeps", "Main", "Auto Stack", "Main", "General", "Enable" } },
			{ lk = "arc_kb_u_dodger", mode = "toggle", p = { "General", "Main", "Dodger", "Main", "General", "Panel Key" }, fb = { "General", "Main", "Dodger", "Main", "General", "Open Panel" }, en = { "General", "Main", "Dodger", "Main", "General", "Enable" } },
			{ lk = "arc_kb_u_ks", mode = "toggle", p = { "General", "Main", "Kill Stealer", "Main", "Panel Settings", "Panel" }, en = { "General", "Main", "Kill Stealer", "Main", "Main Settings", "Enable" } },
			{ lk = "arc_kb_u_smoke", mode = "hold", p = { "General", "Main", "Items Manager", "General", "General", "Instantly Smoke Key" }, en = { "General", "Main", "Items Manager", "General", "General", "Enable Script" } },
			{ lk = "arc_kb_u_blink", mode = "hold", p = { "General", "Main", "Items Manager", "General", "General", "Blink Spam" }, en = { "General", "Main", "Items Manager", "General", "General", "Enable Script" } },
			{ lk = "arc_kb_u_ill_j", mode = "hold", p = { "Creeps", "Main", "Illusion Controller", "Main", "General", "Send to Jungle" }, en = { "Creeps", "Main", "Illusion Controller", "Main", "General", "Enable" } },
			{ lk = "arc_kb_u_ill_l", mode = "hold", p = { "Creeps", "Main", "Illusion Controller", "Main", "General", "Send to Lanes" }, en = { "Creeps", "Main", "Illusion Controller", "Main", "General", "Enable" } },
			{ lk = "arc_kb_u_abuse", mode = "hold", p = { "General", "Main", "Abuse", "Main", "General", "Auto for Bubble" }, en = { "General", "Main", "Abuse", "Main", "General", "Enable" } },
		}
	end
	local function f_bind(p)
		if not p then return nil end
		local w = Menu.Find(p[1], p[2], p[3], p[4], p[5], p[6])
		return (w and type(w.Buttons) == "function") and w or nil
	end
	local function mod_on(p)
		if not p then return true end
		local sw = Menu.Find(p[1], p[2], p[3], p[4], p[5], p[6])
		return not (sw and type(sw.Get) == "function" and sw:Get() == false)
	end
	local out = {}
	for i = 1, #R.kb_umb_defs do
		local sp = R.kb_umb_defs[i]
		local w = mod_on(sp.en) and f_bind(sp.p) or nil
		if sp.fb and (not w or not H.format_bind_keys(w)) then
			local w2 = mod_on(sp.fb_en or sp.en) and f_bind(sp.fb) or nil
			if w2 and (not w or H.format_bind_keys(w2)) then w = w2 end
		end
		if w then
			local m = sp.mode
			if sp.mode_p then
				local mw = Menu.Find(sp.mode_p[1], sp.mode_p[2], sp.mode_p[3], sp.mode_p[4], sp.mode_p[5], sp.mode_p[6])
				if mw and type(mw.Get) == "function" then
					local mv = mw:Get()
					if mv == 1 or mv == true then m = "toggle" end
				end
			end
			if sp.lk == "arc_kb_u_lasthit" then
				local en_w = Menu.Find(sp.en[1], sp.en[2], sp.en[3], sp.en[4], sp.en[5], sp.en[6])
				if not en_w and sp.fb_en then
					en_w = Menu.Find(sp.fb_en[1], sp.fb_en[2], sp.fb_en[3], sp.fb_en[4], sp.fb_en[5], sp.fb_en[6])
				end
				R.kb_lh_probed_at = now
				R.kb_lh_cache = { en = en_w, w = w, is_tog = (m == "toggle") }
			end
			out[#out + 1] = { id = "u_" .. i, label_key = sp.lk, w = w, mode = m }
		end
	end
	R.kb_umb_cache = out
	return out
end

function H.refresh_kb_entries(now)
	if R.kb_entries and (now - (R.kb_entries_at or -999)) < 0.25 and now >= (R.kb_entries_at or 0) then
		return R.kb_entries
	end
	R.kb_entries_at = now
	local list = {}
	local function add(id, lbl, w, sec, mode)
		local keys = H.format_bind_keys(w)
		if keys then
			list[#list + 1] = { id = id, label = lbl, keys = keys, w = w, sec = sec, mode = mode or "hold" }
		end
	end
	add("combo", L("arc_combo_key"), ui.combo_key, "arc", (ui.combo_key_mode and ui.combo_key_mode:Get() == 1) and "capture" or "hold")
	add("cl_combo", L("arc_clone_combo_key"), ui.clone_combo_key, "arc", (ui.clone_key_mode and ui.clone_key_mode:Get() == 1) and "toggle" or "hold")
	add("dfield", L("arc_dfield_key"), ui.dfield_key, "arc", "hold")
	add("farm", L("arc_farm_key"), ui.farm_key, "arc", "toggle")
	add("save", L("arc_save_me_key"), ui.save_me_key, "arc", "hold")
	add("epush", L("arc_escape_push_key"), ui.escape_push_key, "arc", "hold")
	if ui.kb_umbrella and ui.kb_umbrella:Get() then
		local umb = H.probe_umbrella_binds(now)
		for i = 1, #umb do
			add(umb[i].id, L(umb[i].label_key), umb[i].w, "umb", umb[i].mode)
		end
	end
	R.kb_entries = list
	return list
end

function H.draw_keybinds_panel(scr, now)
	if not (ui.kb_panel and ui.kb_panel:Get()) then
		state.hud.kb_rect = nil
		return
	end
	H.ensure_render()
	local entries = H.refresh_kb_entries(now)
	local only_active = ui.kb_only_active and ui.kb_only_active:Get()
	if not R.kb_anim then R.kb_anim = {} end
	local captured = Input.IsInputCaptured()
	local dt_r = (R.panel_dt or 0.016) / 0.14
	local rows, active_cnt = {}, 0
	for i = 1, #entries do
		local e = entries[i]
		local is_tog = (e.mode == "toggle")
		local is_cap = (e.mode == "capture")
		local down = (not captured) and type(e.w.IsDown) == "function" and (e.w:IsDown() == true)
		local tog = is_tog and type(e.w.IsToggled) == "function" and (e.w:IsToggled() == true)
		local active
		if is_cap then
			active = (state.capture ~= nil)
		elseif is_tog then
			active = tog
		else
			active = down
		end
		if active then active_cnt = active_cnt + 1 end
		local a = H.clamp((R.kb_anim[e.id] or 0) + (active and dt_r or -dt_r), 0, 1)
		R.kb_anim[e.id] = a
		if (not only_active) or active or a > 0.03 then
			rows[#rows + 1] = {
				id = e.id, label = e.label, keys = e.keys, sec = e.sec,
				anim = a, is_hold = (not is_tog and not is_cap),
			}
		end
	end
	if only_active and #rows == 0 and not state.hud.kb_drag then
		state.hud.kb_rect = nil
		return
	end
	local sc = H.clamp((ui.kb_scale and ui.kb_scale:Get() or 100) * 0.01, 0.75, 1.5)
	local pad = math.max(5, math.floor(7 * sc))
	local hdr_h = math.max(20, math.floor(24 * sc))
	local row_h = math.max(18, math.floor(21 * sc))
	local row_gap = math.max(2, math.floor(3 * sc))
	local sec_h = math.max(14, math.floor(16 * sc))
	local f_ttl = math.max(10, math.floor(12 * sc))
	local f_row = math.max(10, math.floor(11 * sc))
	local f_sm = math.max(8, math.floor(10 * sc))
	local has_arc, has_umb = false, false
	for i = 1, #rows do
		if rows[i].sec == "umb" then has_umb = true else has_arc = true end
	end
	local show_secs = has_arc and has_umb
	local req_w = math.floor(215 * sc)
	for i = 1, #rows do
		local r = rows[i]
		r.kw = math.max(math.floor(22 * sc), H.text_size(R.font_b, f_sm, r.keys).x + math.floor(12 * sc))
		local rw_need = pad * 2 + H.text_size(R.font_n, f_row, r.label).x + r.kw + math.floor(54 * sc)
		if rw_need > req_w then req_w = rw_need end
	end
	local w = H.clamp(math.floor(req_w), math.floor(205 * sc), math.floor(325 * sc))
	local max_body_h = math.max(row_h * 2, scr.y - 24 - hdr_h - pad * 2)
	local hidden_cnt = 0
	local visible_n = #rows
	local body_h = (#rows == 0) and row_h or 0
	if #rows > 0 then
		local prev_s = nil
		local used_h = 0
		for i = 1, #rows do
			local add_h = row_h
			if show_secs and rows[i].sec ~= prev_s then
				if i > 1 then add_h = add_h + row_gap end
				add_h = add_h + sec_h + row_gap
				prev_s = rows[i].sec
			elseif i > 1 then
				add_h = add_h + row_gap
			end
			if (i < #rows) and (used_h + add_h + row_gap + row_h > max_body_h) then
				visible_n = i - 1
				hidden_cnt = #rows - visible_n
				used_h = used_h + (visible_n > 0 and row_gap or 0) + row_h
				break
			end
			used_h = used_h + add_h
		end
		body_h = used_h
	end
	local h = hdr_h + pad + body_h + pad

	if state.hud.kb_x == nil then
		local sx = tonumber(H.upd_kv_get("hud_kb_x", ""))
		local sy = tonumber(H.upd_kv_get("hud_kb_y", ""))
		state.hud.kb_x = sx or math.floor(scr.x * 0.02)
		state.hud.kb_y = sy or math.floor(scr.y * 0.56)
	end
	if state.hud.kb_drag then
		if Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
			local mx, my = Input.GetCursorPos()
			state.hud.kb_x = H.clamp(mx - state.hud.kb_drag.ox, 6, scr.x - w - 6)
			state.hud.kb_y = H.clamp(my - state.hud.kb_drag.oy, 6, scr.y - h - 6)
		else
			H.upd_kv_set("hud_kb_x", tostring(math.floor(state.hud.kb_x)))
			H.upd_kv_set("hud_kb_y", tostring(math.floor(state.hud.kb_y)))
			state.hud.kb_drag = nil
		end
	end
	local px = math.floor(H.clamp(state.hud.kb_x, 6, scr.x - w - 6))
	local py = math.floor(H.clamp(state.hud.kb_y, 6, scr.y - h - 6))
	state.hud.kb_rect = { x = px, y = py, w = w, h = h }

	local theme = H.panel_theme()
	H.panel_frame(px, py, w, h, theme, theme.main_background, 7, 0.94, false)
	H.panel_fill(px, py, w, hdr_h, theme.left_tabs_background, 7)
	local hts = H.text_size(R.font_b, f_ttl, L("arc_kb_hdr"))
	Render.Text(R.font_b, f_ttl, L("arc_kb_hdr"), Vec2(px + pad, math.floor(py + (hdr_h - hts.y) * 0.5)), theme.active_widgets_text)
	if active_cnt > 0 then
		local ct = tostring(active_cnt)
		local cts = H.text_size(R.font_b, f_sm, ct)
		local cw = math.max(math.floor(16 * sc), cts.x + 8)
		local ch = math.max(math.floor(13 * sc), cts.y + 2)
		local cx = px + w - pad - cw
		local cy0 = math.floor(py + (hdr_h - ch) * 0.5)
		H.panel_fill(cx, cy0, cw, ch, H.panel_alpha(theme.primary, 0.24), 4)
		Render.Text(R.font_b, f_sm, ct, Vec2(cx + (cw - cts.x) * 0.5, cy0 + (ch - cts.y) * 0.5), theme.primary)
	end

	local cy = py + hdr_h + pad
	if #rows == 0 then
		local ets = H.text_size(R.font_n, f_row, L("arc_kb_empty"))
		Render.Text(R.font_n, f_row, L("arc_kb_empty"), Vec2(px + (w - ets.x) * 0.5, cy + (row_h - ets.y) * 0.5), theme.primary_widgets_text)
		return
	end
	local prev_s = nil
	for i = 1, visible_n do
		local r = rows[i]
		if show_secs and r.sec ~= prev_s then
			if i > 1 then cy = cy + row_gap end
			local sl = (r.sec == "umb") and L("arc_kb_sec_umb") or L("arc_kb_sec_arc")
			Render.Text(R.font_b, f_sm, sl, Vec2(px + pad, cy + 2), theme.section_group_text)
			cy = cy + sec_h + row_gap
			prev_s = r.sec
		elseif i > 1 then
			cy = cy + row_gap
		end
		local rx, rw = px + pad, w - pad * 2
		local ac_col = r.is_hold and theme.primary or theme.indication_active
		local bg = H.panel_lerp_col(H.panel_alpha(theme.input_text_bg, 0.62), H.panel_alpha(ac_col, 0.22), r.anim, 1)
		H.panel_fill(rx, cy, rw, row_h, bg, 4)
		local ind_col = H.panel_lerp_col(H.panel_alpha(theme.outline, 0.75), ac_col, r.anim, 1)
		H.panel_fill(rx + 2, cy + 3, 3, row_h - 6, ind_col, 1)
		local kx = rx + rw - r.kw - 2
		local ky = cy + 2
		local kh = row_h - 4
		H.panel_fill(kx, ky, r.kw, kh, H.panel_lerp_col(theme.button_background, H.panel_alpha(ac_col, 0.34), r.anim, 1), 4)
		Render.Rect(Vec2(kx, ky), Vec2(kx + r.kw, ky + kh), H.panel_lerp_col(H.panel_alpha(theme.outline, 0.88), ac_col, r.anim, 1), 4, Enum.DrawFlags.RoundCornersAll, 1)
		local kts = H.text_size(R.font_b, f_sm, r.keys)
		Render.Text(R.font_b, f_sm, r.keys, Vec2(kx + (r.kw - kts.x) * 0.5, ky + (kh - kts.y) * 0.5), H.panel_lerp_col(theme.primary_widgets_text, theme.active_widgets_text, r.anim, 1))
		local lts = H.text_size(R.font_n, f_row, r.label)
		Render.Text(R.font_n, f_row, r.label, Vec2(rx + 9, cy + (row_h - lts.y) * 0.5), H.panel_lerp_col(theme.primary_widgets_text, theme.active_widgets_text, r.anim, 1))
		cy = cy + row_h
	end
	if hidden_cnt > 0 then
		if visible_n > 0 then cy = cy + row_gap end
		local mt = string.format(L("arc_kb_more"), hidden_cnt)
		local mts = H.text_size(R.font_n, f_sm, mt)
		Render.Text(R.font_n, f_sm, mt, Vec2(px + (w - mts.x) * 0.5, cy + (row_h - mts.y) * 0.5), theme.section_group_text)
	end
end

function H.kb_panel_on_key(data)
	local r = state.hud.kb_rect
	if not r or not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		local mx, my = Input.GetCursorPos()
		if mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h and H.can_drag_hud() then
			state.hud.kb_drag = { ox = mx - r.x, oy = my - r.y }
			return false
		end
	end
	return true
end

function H.clone_panel_on_key(data)
	local r = state.hud.cpanel_rect
	if not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if state.hud.cpanel_btn_down then
			state.hud.cpanel_btn_down = false
			return false
		end
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	if state.hud.cpanel_btn_down then return false end
	if not (ui.clone_panel and ui.clone_panel:Get()) or Input.IsInputCaptured() or (Menu and type(Menu.Opened) == "function" and Menu.Opened()) then
		return true
	end
	local clk = os.clock()
	local debounced = (clk - (state.hud.cpanel_click_at or 0)) < 0.08
	local mx, my = Input.GetCursorPos()
	local tr = state.hud.cpanel_fd_tog_rect
	if tr and mx >= tr.x and mx <= tr.x + tr.w and my >= tr.y and my <= tr.y + tr.h then
		state.hud.cpanel_btn_down = true
		if debounced then return false end
		state.hud.farm_drawer_open = not state.hud.farm_drawer_open
		H.upd_kv_set("hud_fdraw", state.hud.farm_drawer_open and "1" or "0")
		state.hud.cpanel_click_at = clk
		return false
	end
	local fbtns = state.hud.cpanel_fd_btns
	if fbtns and #fbtns > 0 then
		for i = 1, #fbtns do
			local b = fbtns[i]
			if b and mx >= b.x and mx <= b.x + b.w and my >= b.y and my <= b.y + b.h then
				state.hud.cpanel_btn_down = true
				if debounced then return false end
				if b.id == "auto" then
					if ui.farm_tp_auto then
						local next_auto = not ui.farm_tp_auto:Get()
						ui.farm_tp_auto:Disabled(false)
						ui.farm_tp_auto:Set(next_auto)
						if not next_auto then
							if ui.farm_tp_top then ui.farm_tp_top:Disabled(false) end
							if ui.farm_tp_mid then ui.farm_tp_mid:Disabled(false) end
							if ui.farm_tp_bot then ui.farm_tp_bot:Disabled(false) end
							local any_l = (ui.farm_tp_top and ui.farm_tp_top:Get() == true)
								or (ui.farm_tp_mid and ui.farm_tp_mid:Get() == true)
								or (ui.farm_tp_bot and ui.farm_tp_bot:Get() == true)
							if not any_l then
								if ui.farm_tp_top then ui.farm_tp_top:Set(true) end
								if ui.farm_tp_mid then ui.farm_tp_mid:Set(true) end
								if ui.farm_tp_bot then ui.farm_tp_bot:Set(true) end
							end
						end
					end
				elseif b.id == "jgl" then
					if ui.farm_jungle then
						ui.farm_jungle:Disabled(false)
						ui.farm_jungle:Set(not ui.farm_jungle:Get())
					end
				elseif b.id == "top" or b.id == "mid" or b.id == "bot" then
					if ui.farm_tp_auto and ui.farm_tp_auto:Get() then
						ui.farm_tp_auto:Disabled(false)
						ui.farm_tp_auto:Set(false)
						if ui.farm_tp_top then ui.farm_tp_top:Disabled(false); ui.farm_tp_top:Set(b.id == "top") end
						if ui.farm_tp_mid then ui.farm_tp_mid:Disabled(false); ui.farm_tp_mid:Set(b.id == "mid") end
						if ui.farm_tp_bot then ui.farm_tp_bot:Disabled(false); ui.farm_tp_bot:Set(b.id == "bot") end
					else
						local w = (b.id == "top" and ui.farm_tp_top) or (b.id == "mid" and ui.farm_tp_mid) or ui.farm_tp_bot
						if w then w:Disabled(false); w:Set(not w:Get()) end
					end
				end
				refresh_disabled()
				local fm = state.farm
				if fm then
					fm.macro_goal = nil
					fm.macro_kind = nil
					fm.macro_ent = nil
					fm.macro_lock_until = 0
					fm.macro_at = -999
					fm.tp_eval_at = -999
					fm.lane_lock = nil
				end
				state.hud.cpanel_click_at = clk
				return false
			end
		end
	end
	local fdr = state.hud.cpanel_fd_rect
	if fdr and mx >= fdr.x and mx <= fdr.x + fdr.w and my >= fdr.y and my <= fdr.y + fdr.h then
		state.hud.cpanel_btn_down = true
		if not debounced then state.hud.cpanel_click_at = clk end
		return false
	end
	if not r then return true end
	local inside = mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h
	if inside then
		state.hud.cpanel_btn_down = true
		if debounced then return false end
		local fr = state.hud.cpanel_farm_rect
		if fr and mx >= fr.x and mx <= fr.x + fr.w and my >= fr.y and my <= fr.y + fr.h then
			local idle_m = ui.idle_mode and ui.idle_mode:Get() or 1
			if H.is_clone_farm_active() then
				if ui.farm_key and ui.farm_key:IsToggled() and type(ui.farm_key.SetToggled) == "function" then
					ui.farm_key:SetToggled(false)
				end
				if idle_m == 2 then
					state.hud.farm_paused_auto = true
				end
			else
				if idle_m == 2 then
					state.hud.farm_paused_auto = false
				elseif ui.farm_key and type(ui.farm_key.SetToggled) == "function" then
					ui.farm_key:SetToggled(true)
				end
			end
			state.hud.cpanel_click_at = clk
			return false
		end
		if H.can_drag_hud() then
			state.hud.cpanel_drag = { ox = mx - r.x, oy = my - r.y }
			state.hud.cpanel_click_at = clk
			return false
		end
		local cl = state.clone_ref
		if cl and Entity.IsNPC(cl) and Entity.IsAlive(cl) and Engine and type(Engine.ExecuteCommand) == "function" then
			local cp = H.get_pos(cl)
			if cp then
				Engine.ExecuteCommand(string.format("dota_camera_set_lookatpos %.1f %.1f", cp.x, cp.y))
				state.hud.cpanel_click_at = clk
				return false
			end
		end
		state.hud.cpanel_btn_down = false
	end
	return true
end

function script.OnUpdate()
	local me = Heroes.GetLocal()
	if not me then
		if state.is_hero_active then H.reset_match_state() end
		return
	end
	local is_arc = (NPC.GetUnitName(me) == K.HERO_NAME)
	if not is_arc then
		if state.is_hero_active then H.reset_match_state() end
		H.sync_hero_binds(me)
		return
	end
	state.is_hero_active = true
	H.sync_hero_binds(me)
	if not ui.enable:Get() then
		if state.was_enabled then
			H.reset_match_state()
			state.is_hero_active = true
			state.was_enabled = false
		end
		return
	end
	state.was_enabled = true
	if GameRules.IsPaused and GameRules.IsPaused() then return end

	local now = GameRules.GetGameTime()
	if state.last_game_time and (now + 1.0) < state.last_game_time then
		H.reset_match_state()
		state.is_hero_active = true
		state.was_enabled = true
		H.sync_hero_binds(me)
	end
	state.last_game_time = now

	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or nil
	local captured = Input.IsInputCaptured()
	local ks = {
		combo = (ui.combo_key and ui.combo_key:IsDown()) == true,
		clone = H.is_clone_combo_active(false),
		dfield = (ui.dfield_key and ui.dfield_key:IsDown()) == true,
		epush = (ui.escape_push_key and ui.escape_push_key:IsDown()) == true,
		save = (ui.save_me_key and ui.save_me_key:IsDown()) == true,
	}
	local any_held_raw = ks.combo or (ui.clone_combo_key and ui.clone_combo_key:IsDown() == true) or ks.dfield or ks.epush or ks.save
	if captured then
		state.capture_wait_up = true
		state.was_key_states = ks
	elseif state.capture_wait_up then
		if not any_held_raw then
			state.capture_wait_up = false
		end
		state.was_key_states = ks
	end
	local cap_mode = (ui.combo_key_mode and ui.combo_key_mode:Get() == 1) == true
	local just_pressed = false
	local clear_locks = false
	local any_key_now = false
	if (not captured) and (not state.capture_wait_up) then
		local prev = state.was_key_states or {}
		for k, v in pairs(ks) do
			if v then any_key_now = true end
			if v and not prev[k] then
				just_pressed = true
				if k == "combo" then
					state.combo_press_edge = true
					if not cap_mode then clear_locks = true end
				else
					clear_locks = true
				end
			end
		end
		state.was_key_states = ks
	end
	state.was_any_key_down = any_key_now
	if clear_locks then
		state.clone_manual_until = 0
		state.combat.invis_hold_until[Entity.GetIndex(me)] = 0
	end
	if (not just_pressed) and tick and state.last_sim_tick == tick then
		return
	end
	state.last_sim_tick = tick
	state.last_sim_now = now
	H.update_rune_alert(now)

	local clone = H.find_double(me)
	state.clone_ref = clone
	if clone then
		local cidx = Entity.GetIndex(clone)
		if state.clone_born_idx ~= cidx or state.clone_born_ref ~= clone then
			state.clone_born_idx = cidx
			state.clone_born_ref = clone
			state.clone_prev_idx = cidx
			state.clone_born_at = now
			H.farm_reset_ephemeral(true)
			state.farm.idle_since = now
			state.orders[cidx] = nil
			state.atk[cidx] = nil
			local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
			state.clone_dur = H.ability_sv(ult, "duration", 18)
		end
	else
		if state.clone_prev_idx and state.clone_prev_idx ~= 0 then
			state.orders[state.clone_prev_idx] = nil
			state.atk[state.clone_prev_idx] = nil
			state.clone_prev_idx = 0
		end
		state.clone_born_idx = 0
		state.clone_born_ref = nil
	end
	H.update_enemies(me, now)
	H.prune_thinkers(now)
	if not Entity.IsAlive(me) and not clone then
		state.clone_mode_str = "DEAD"
		return
	end

	local in_combo = H.tick_combo(me, clone, now)
	H.tick_background(me, clone, in_combo, now)
end

function script.OnDraw()
	if not state.is_hero_active or not ui.enable:Get() then return end
	local me = Heroes.GetLocal()
	if not me then return end
	local scr = Render.ScreenSize()
	R.scr_w = scr.x
	R.scr_h = scr.y
	local now = GameRules.GetGameTime()
	local now_clk = os.clock()
	R.panel_dt = H.clamp(now_clk - (R.panel_time or now_clk), 0.001, 0.08)
	R.panel_time = now_clk
	local cl = (state.clone_ref and Entity.IsNPC(state.clone_ref) and Entity.IsAlive(state.clone_ref)) and state.clone_ref or nil
	H.draw_world_visuals(me, cl, now)
	if ui.hide_under_menu:Get() and Menu and Menu.Opened and Menu.Opened() then
		state.hud.kb_rect = nil
		state.hud.cpanel_rect = nil
		state.hud.cpanel_farm_rect = nil
		state.hud.cpanel_fd_tog_rect = nil
		state.hud.cpanel_fd_rect = nil
		state.hud.cpanel_fd_btns = {}
		R.inv_hits = {}
		for ti = 1, #state.toasts do
			if state.toasts[ti] then state.toasts[ti].rect = nil end
		end
		return
	end
	H.draw_clone_panel(me, cl, scr, now)
	H.draw_keybinds_panel(scr, now)
	H.draw_inventory_badges(me, cl, scr, now)
	H.draw_toasts(scr, now)
end

function script.OnFrame()
	H.upd_draw_card()
	H.draw_rune_cursor()
end

function script.OnUpdateEx()
	local clk = os.clock()
	H.upd_tick()
	H.sync_ks_warn(clk)
	if not (Engine and Engine.IsInGame and Engine.IsInGame()) then
		if state.is_hero_active then H.reset_match_state() end
	end
end

function script.OnKeyEvent(data)
	if H.upd_on_key(data) == false then return false end
	if state.is_hero_active and ui.enable:Get() then
		if H.inv_badges_on_key(data) == false then return false end
		if H.rune_markers_on_key(data) == false then return false end
		if H.toasts_on_key(data) == false then return false end
		if H.clone_panel_on_key(data) == false then return false end
		if H.kb_panel_on_key(data) == false then return false end
		if data and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN
			and not Input.IsInputCaptured()
			and not (Menu and Menu.Opened and Menu.Opened())
			and GameRules and type(GameRules.GetGameTime) == "function"
		then
			state.last_user_input_at = GameRules.GetGameTime()
		end
	end
	return true
end

function script.OnModifierCreate(entity, mod)
	if not state.is_hero_active or not ui.enable:Get() or not entity or not mod then return end
	local me = Heroes.GetLocal()
	if not me then return end
	local nm = Modifier.GetName(mod)
	if not nm then return end
	local now = GameRules.GetGameTime()
	local my_team = Entity.GetTeamNum(me)

	if K.FIELD_THINKER_MODS[nm] then
		local caster = Modifier.GetCaster(mod)
		if (caster and Entity.GetTeamNum(caster) == my_team) or Entity.GetTeamNum(entity) == my_team then
			local x, y, z = Entity.GetAbsOriginXYZ(entity)
			local r = 300 + (caster and H.unit_aoe_bonus(caster) or 0)
			local idx = Entity.GetIndex(entity)
			state.fields[idx] = {
				ent = entity,
				x = x, y = y, z = z,
				r = r,
				die_time = Modifier.GetDieTime(mod) or (now + 5.0),
				caster_idx = caster and Entity.GetIndex(caster) or 0,
			}
		end
	elseif nm == "modifier_arc_warden_spark_wraith_thinker" then
		local caster = Modifier.GetCaster(mod)
		if (caster and Entity.GetTeamNum(caster) == my_team) or Entity.GetTeamNum(entity) == my_team then
			local x, y, z = Entity.GetAbsOriginXYZ(entity)
			local r = 375 + (caster and H.unit_aoe_bonus(caster) or 0)
			local ab = (caster and Entity.IsNPC(caster)) and NPC.GetAbility(caster, "arc_warden_spark_wraith") or nil
			local act = H.ability_sv(ab, "base_activation_delay", 1.5)
			local idx = Entity.GetIndex(entity)
			state.sparks[idx] = {
				ent = entity,
				x = x, y = y, z = z,
				r = r,
				activate_at = now + act,
				die_time = Modifier.GetDieTime(mod) or (now + 16.0),
			}
		end
	elseif nm == "modifier_item_hurricane_pike_range" then
		local idx = Entity.GetIndex(entity)
		if entity == me or entity == state.clone_ref then
			state.combat.pike_volley_until[idx] = now + 0.65
		end
	elseif nm == "modifier_juggernaut_omnislash" or nm == "modifier_juggernaut_swift_slash" then
		if Entity.GetTeamNum(entity) ~= my_team then
			local tgt = nil
			if Modifier and type(Modifier.GetField) == "function" then
				local fh = Modifier.GetField(mod, "m_hTarget")
				if fh and type(fh) == "userdata" then
					tgt = fh
				elseif type(fh) == "number" and fh > 0 then
					local want_idx = fh & 0x3FFF
					local all_h = Heroes.GetAll()
					for hi = 1, #all_h do
						local hh = all_h[hi]
						if hh and Entity.GetIndex(hh) == want_idx then
							tgt = hh
							break
						end
					end
				end
			end
			state.omni[Entity.GetIndex(entity)] = {
				jugg = entity,
				target = tgt,
				expire = Modifier.GetDieTime(mod) or (now + 4.5),
			}
		end
	end
end

function script.OnModifierDestroy(entity, mod)
	if not state.is_hero_active or not ui.enable:Get() or not entity or not mod then return end
	local nm = Modifier.GetName(mod)
	if not nm then return end
	local idx = Entity.GetIndex(entity)
	if K.FIELD_THINKER_MODS[nm] then
		state.fields[idx] = nil
	elseif nm == "modifier_arc_warden_spark_wraith_thinker" then
		state.sparks[idx] = nil
	elseif nm == "modifier_bloodthorn_debuff" or nm == "modifier_orchid_malevolence_debuff" then
		local me = Heroes.GetLocal()
		if (ui.bt_extend_sil == nil or ui.bt_extend_sil:Get()) and me and Entity.GetTeamNum(entity) ~= Entity.GetTeamNum(me) then
			state.combat.bt_relay_target = entity
			state.combat.bt_relay_until = GameRules.GetGameTime() + 1.5
		end
	elseif nm == "modifier_juggernaut_omnislash" or nm == "modifier_juggernaut_swift_slash" then
		state.omni[idx] = nil
	end
end

function script.OnUnitAnimation(data)
	if not state.is_hero_active or not ui.enable:Get() or not data or not data.unit then return end
	local u = data.unit
	local me = Heroes.GetLocal()
	if u ~= me and u ~= state.clone_ref then return end
	local sname = tostring(data.sequenceName or ""):lower()
	local is_atk = sname:find("attack", 1, true) ~= nil
		or data.activity == Enum.GameActivity.ACT_DOTA_ATTACK
		or data.activity == Enum.GameActivity.ACT_DOTA_ATTACK2
	if not is_atk then return end
	local now = GameRules.GetGameTime()
	local spa = math.max(0.14, NPC.GetSecondsPerAttack(u, false) or 0.70)
	local anim_pt = NPC.GetAttackAnimPoint(u) or 0.30
	local windup = math.max(0.06, math.min(spa * 0.65, anim_pt * spa))
	state.atk[Entity.GetIndex(u)] = {
		start_at = now,
		windup = windup,
		release_at = now + windup,
		next_ready_at = now + spa,
		released = false,
	}
end

function script.OnUnitAnimationEnd(data)
	if not state.is_hero_active or not ui.enable:Get() or not data or not data.unit then return end
	local u = data.unit
	local me = Heroes.GetLocal()
	if u ~= me and u ~= state.clone_ref then return end
	local idx = Entity.GetIndex(u)
	local a = state.atk[idx]
	if a and not a.released then
		state.atk[idx] = nil
	end
end

function script.OnProjectile(data)
	if not state.is_hero_active or not ui.enable:Get() or not data or not data.isAttack or not data.source then return end
	local u = data.source
	local me = Heroes.GetLocal()
	if not me then return end
	if u == me or u == state.clone_ref then
		local a = state.atk[Entity.GetIndex(u)]
		if a then a.released = true end
	end
	local cl = state.clone_ref
	if not (cl and Entity.IsNPC(cl) and Entity.IsAlive(cl)) then return end
	if not H.is_clone_farm_active() then return end
	local tgt = data.target
	if tgt and Entity.IsAlive(tgt) and NPC.IsLaneCreep(tgt)
		and Entity.GetTeamNum(u) == Entity.GetTeamNum(me)
		and Entity.GetTeamNum(tgt) ~= Entity.GetTeamNum(me)
	then
		local cx, cy = Entity.GetAbsOriginXYZ(cl)
		local tx, ty = Entity.GetAbsOriginXYZ(tgt)
		if H.dist2d_xy(cx, cy, tx, ty) <= 1650 then
			local sx, sy = Entity.GetAbsOriginXYZ(u)
			local spd = math.max(300, data.moveSpeed or NPC.GetAttackProjectileSpeed(u) or 900)
			local land_at = GameRules.GetGameTime() + H.dist2d_xy(sx, sy, tx, ty) / spd
			local vs_m = (NPC.GetDamageMultiplierVersus and NPC.GetDamageMultiplierVersus(u, tgt)) or 1.0
			local dmg = math.max(0, (NPC.GetTrueDamage(u) or 25) * (NPC.GetArmorDamageMultiplier(tgt) or 1.0) * vs_m)
			local tidx = Entity.GetIndex(tgt)
			local arr = state.farm.ally_proj[tidx] or {}
			arr[#arr + 1] = { dmg = dmg, land_at = land_at }
			state.farm.ally_proj[tidx] = arr
		end
	end
end

function script.OnLinearProjectileCreate(data)
	if not state.is_hero_active or not data or not ui.enable:Get() then return end
	if not (ui.anti_init and ui.anti_init:Get() and state.blocker.has_any) then return end
	local src = data.source
	local me = Heroes.GetLocal()
	if not me or not src or (not Entity.IsEntity(src)) or (not Entity.IsNPC(src)) or Entity.GetTeamNum(src) == Entity.GetTeamNum(me) then return end
	local sname = NPC.GetUnitName(src) or ""
	local kind = nil
	if sname == "npc_dota_hero_pudge" and ui.ai_hook and ui.ai_hook:Get() then
		kind = "hook"
	elseif ui.ai_skillshots and ui.ai_skillshots:Get() then
		if sname == "npc_dota_hero_mirana" then kind = "arrow"
		elseif sname == "npc_dota_hero_rattletrap" then kind = "hookshot"
		elseif sname == "npc_dota_hero_hoodwink" then kind = "sharp" end
	end
	if not kind or not data.origin or not data.velocity then return end
	local vlen = data.velocity:Length2D()
	if vlen < 200 then return end
	local now = GameRules.GetGameTime()
	local max_d = math.max(900, data.distance or 1600)
	local spd = math.max(600, data.maxSpeed or vlen)
	local sidx = Entity.GetIndex(src)
	state.blocker.shots["ph_" .. tostring(sidx)] = nil
	local key = "lp_" .. tostring(data.handle or 0)
	state.blocker.shots[key] = {
		kind = kind,
		src_idx = sidx,
		ox = data.origin.x, oy = data.origin.y,
		dx = data.velocity.x / vlen, dy = data.velocity.y / vlen,
		speed = spd, max_dist = max_d,
		born = now, expire = now + (max_d / spd) + 0.35,
	}
end

function script.OnLinearProjectileDestroy(data)
	if not state.is_hero_active or not data or not data.handle then return end
	state.blocker.shots["lp_" .. tostring(data.handle)] = nil
end

function script.OnParticleCreate(data)
	if not state.is_hero_active or not data or data.index == nil or not ui.enable:Get() then return end
	if not (ui.farm_tp_spark and ui.farm_tp_spark:Get()) then return end
	local nm = tostring(data.name or data.fullName or ""):lower()
	if nm:find("teleport_end", 1, true) then
		local me = Heroes.GetLocal()
		local ent = data.entity or data.entityForModifiers
		if me and ent and Entity.IsEntity(ent) and Entity.GetTeamNum(ent) ~= Entity.GetTeamNum(me) then
			local now = GameRules.GetGameTime()
			state.enemy_tps[data.index] = {
				pos = H.get_pos(ent),
				born = now,
				expire = now + 3.1,
				sparked = false,
			}
		end
	end
end

function script.OnParticleUpdate(data)
	if not state.is_hero_active or not data then return end
	local rec = state.enemy_tps[data.index]
	if rec and data.controlPoint == 0 and data.position then
		rec.pos = data.position
	end
end

function script.OnParticleDestroy(data)
	if not state.is_hero_active or not data then return end
	state.enemy_tps[data.index] = nil
end

function script.OnPrepareUnitOrders(data)
	if not state.is_hero_active or not ui.enable:Get() or not data then return true end
	if data.identifier == "arc_pro" then return true end
	local me = Heroes.GetLocal()
	local cl = state.clone_ref
	local hard_hold = (ui.dfield_key and ui.dfield_key:IsDown())
		or (ui.escape_push_key and ui.escape_push_key:IsDown())
		or (ui.save_me_key and ui.save_me_key:IsDown())
	local o = data.order
	local valid_ord = (o == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_POSITION)
		or (o == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_TARGET)
		or (o == Enum.UnitOrder.DOTA_UNIT_ORDER_MOVE_TO_DIRECTION)
		or (o == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE)
		or (o == Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_TARGET)
		or (o == Enum.UnitOrder.DOTA_UNIT_ORDER_HOLD_POSITION)
		or (o == Enum.UnitOrder.DOTA_UNIT_ORDER_STOP)
		or (o == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET)
		or (o == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET)
		or (o == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET_TREE)
		or (o == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION)
		or (o == Enum.UnitOrder.DOTA_UNIT_ORDER_DROP_ITEM)
	if not valid_ord then return true end
	local hit_me = (me ~= nil and data.npc == me)
	local hit_clone = (cl ~= nil and Entity.IsNPC(cl) and Entity.IsAlive(cl) and data.npc == cl)
	if data.orderIssuer ~= Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY then
		local pl = data.player or Players.GetLocal()
		local sel = pl and Player.GetSelectedUnits(pl) or nil
		if sel then
			for i = 1, #sel do
				if me and sel[i] == me then hit_me = true end
				if cl and Entity.IsNPC(cl) and Entity.IsAlive(cl) and sel[i] == cl then hit_clone = true end
			end
		end
	end
	local now = GameRules.GetGameTime()
	if (hit_me or hit_clone)
		and o == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION
		and data.ability and Ability.GetName(data.ability) == "arc_warden_magnetic_field"
		and data.position and data.position.x and data.position.y
	then
		H.record_rune_pull(data.position.x, data.position.y, now, hit_clone and not hit_me, 0.9)
	end
	local rmb_held = (not Input.IsInputCaptured())
		and (not (Menu and Menu.Opened and Menu.Opened()))
		and Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE2, true)
	local real_input = ((now - (state.last_user_input_at or -99)) <= 0.32) or rmb_held
	if not real_input then
		if hit_me and me then
			local s_me = state.orders[Entity.GetIndex(me)]
			if s_me then s_me.pending = nil end
		end
		if hit_clone and cl then
			local s_cl = state.orders[Entity.GetIndex(cl)]
			if s_cl then s_cl.pending = nil end
		end
		return true
	end
	if state.capture ~= nil then
		local cap_hit_me = (hit_me and state.capture.used_main)
		local cap_hit_cl = (hit_clone and ((not state.capture.used_main) or not (me and Entity.IsAlive(me))))
		if cap_hit_me or cap_hit_cl then
			H.clear_capture(true)
		end
	end
	if hit_me and me then
		state.last_user_main_at = now
		local s_me = state.orders[Entity.GetIndex(me)]
		if s_me then s_me.pending = nil end
	end
	if hit_clone and cl then
		local s_cl = state.orders[Entity.GetIndex(cl)]
		if s_cl then s_cl.pending = nil end
		if not hard_hold then
			local pause = ui.manual_pause and ui.manual_pause:Get() or 4.0
			if pause > 0.05 then
				state.clone_manual_until = now + pause
				state.combat.after_until = 0
				state.clone_mode_str = "MANUAL"
			end
		end
	end
	return true
end

function script.OnGameEnd()
	H.reset_match_state()
end

function script.OnScriptsLoaded()
	H.upd_dedup_on_load()
	H.cfg_init()
	if H.upd_kv_get("mig_bttf_101", "") ~= "1" then
		if ui.bt_teamfight and ui.bt_teamfight:Get() == 1 then
			ui.bt_teamfight:Set(0)
		end
		H.upd_kv_set("mig_bttf_101", "1")
	end
	H.upd_refresh_ui()
end

H.wire_ui_buttons()
H.cfg_init()
H.upd_refresh_ui()

return script
