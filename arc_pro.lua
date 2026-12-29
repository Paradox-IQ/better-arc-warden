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
		["Main Settings"] = "Hero",
		["Clone Settings"] = "Double",
		["Panel Settings"] = "HUD and markers",
		["Configs"] = "Profiles",
		arc_clone_group = "Clone Settings",
		arc_clone_search = "Target selection",
		arc_clone_tasks = "Clone Utilities",
		arc_clone_copy = "Copy Hero Settings",
		arc_clone_copy_tip = "Replace the double's spells, items, Linken\norder, target and kiting rules with the hero's.\nThis is a one-time copy. Farm settings and\nhotkeys stay as they are.",
		arc_clone_target = "In Combo",
		arc_clone_target_tip = "Used when you press the double's combo key.\nIn the hero's combo they share one target.\nSet the search radius in the gear.",
		arc_clone_auto_target = "In Auto-Combo",
		arc_clone_auto_target_tip = "After follow-up ends, choose a nearby target\nby range, health or priority. Priority favors\nchanneling enemies and threats to your hero.",
		arc_dfield_trigger = "Trigger Conditions",
		arc_dft_danger = "On threat",
		arc_dft_now = "Right away",
		arc_dfield_trigger_tip = "Right away tries both fields when your hero\nhas a visible enemy hero within 1100 in combo.\nOn threat checks physical damage, range and\nthreat count. Duel has its own switch.",
		arc_clone_gear = "Clone Item Settings",
		arc_clone_spells = "Abilities",
		arc_clone_spells_tip = "Choose spells for the double's combo and\ndrag to reorder. The double cannot summon.\nThe manual double field key is independent.",
		arc_clone_items_tip = "Select combat items for the double only.\nDrag to set priority. Linken breaking, saves\nand farm have separate permissions.",
		arc_clone_seeded = "Saved double setup",
		arc_clone_keys_moved = "Double key migrated",
		arc_group_main = "Hero settings",
		arc_group_field = "Double Magnetic Field",
		arc_group_items = "Item Settings",
		arc_group_update = "Auto Update",
		arc_group_farm = "Farming Settings",
		arc_group_utility = "Utilities",
		arc_group_hud = "HUD Settings",
		arc_group_world = "Indicators and Timers",
		arc_group_presets = "Profiles",
		arc_group_share = "Export and Import",
		arc_enable = "Enable",
		arc_enable_tip = "WARNING • ACCOUNT AT RISK\nArc Pro automates in-game actions.\nUsing it can lead to a ban.\nNo preset guarantees safety.",
		arc_gear_extra = "Manual control and diagnostics",
		arc_debug = "Detailed log",
		arc_debug_tip = "Records fights and mode changes in debug.log.\nSearch for MANTA to see who made each\nillusion and where it was sent.",
		arc_trace = "Combat decisions",
		arc_trace_tip = "Look for TRACE in debug.log to see why\nthe hero or clone tried a spell or item (CAST)\nor skipped it (SKIP).",
		arc_debug_dump = "Save log",
		arc_debug_dump_tip = "Saves combo settings and up to 500 events\nto scripts/arc_pro_debug.log. Enable logging\nor combat decisions first to collect events.",
		arc_menu_details = "Advanced menu",
		arc_menu_details_tip = "Show the item grid option and the controls\nfor positioning panels by X and Y.",
		arc_manual_pause = "Manual pause",
		arc_manual_pause_tip = "Set the pause after a manual order to your\nclone or selected illusions. A new combo\nor save ends the clone's pause early.\nEach illusion has its own timer.",
		arc_ks_warn = "Kill Stealer is on",
		arc_ks_warn_tip = "Umbrella's Kill Stealer is on. You can keep it.\nIf both scripts cast on the same enemy,\nturn off Clone Finisher in Arc Pro.\nUmbrella will still finish enemies.",
		arc_combo_key = "Combo Key",
		arc_combo_key_tip = "Start the hero combo. A nearby clone can\njoin even if summoning is off. Open the gear\nto choose Hold or Lock.",
		arc_gear_lnk = "Linken’s Sphere",
		arc_gear_sol = "Solar Crest",
		arc_gear_wake = "Nightmare",
		arc_sup_when = "When",
		arc_sup_near = "Enemy nearby",
		arc_sup_combo = "Combo only",
		arc_sup_either = "Combo or nearby",
		arc_sup_when_tip = "Combo or nearby needs either condition.\nCombo only limits support to combos.\nEnemy nearby requires an enemy in range\neven during a combo.",
		arc_sup_radius = "Enemies near hero",
		arc_sup_radius_tip = "Set how close an enemy must be to your hero\nto trigger support. The clone still needs\nto be in range to use the item.",
		arc_wake_extra = "Approach distance",
		arc_wake_extra_tip = "Set how far the clone can walk to wake your\nhero. At 0, it only tries if your hero is\nalready in attack range.",
		arc_gear_manta = "Manta and illusions",
		arc_hud_x_tip = "Move the panel horizontally.\n0% puts it at the left edge of the screen.\n100% puts it at the right edge.",
		arc_hud_y_tip = "Move the panel vertically.\n0% puts it at the top of the screen.\n100% puts it at the bottom.",
		arc_cp_vitals = "Health and mana",
		arc_cp_vitals_tip = "Show the clone's health and mana bars.\nThe lifetime timer stays visible either way.",
		arc_cp_items = "Show Items",
		arc_cp_items_tip = "Shows six slots with cooldowns and charges.\nWhen the clone is away, the row shows\nthe hero's inventory.",
		arc_kb_icons = "Action icons",
		arc_kb_icons_tip = "Show icons beside Arc Pro hotkeys.\nTurn off for a text-only list.",
		arc_kb_modes = "Input modes",
		arc_kb_modes_tip = "Show how Arc Pro and Last Hit Helper keys work.\nMode labels hide first if space runs out.",
		arc_kb_m_hold = "Hold",
		arc_kb_m_toggle = "Toggle",
		arc_kb_m_lock = "Lock",
		arc_hud_blocked = "UNAVAILABLE",
		arc_hud_r_manual = "MANUAL",
		arc_hud_short_title = "CLONE",
		arc_hud_farm_pause = "PAUSED",
		arc_hud_hp_fmt = "HP %d",
		arc_hud_mp_fmt = "MP %d",
		arc_hud_fd_route = "Route",
		arc_hud_fd_lanes = "All lanes",
		arc_k_combo = "Combo",
		arc_k_clone = "Clone combo",
		arc_k_field = "Double field",
		arc_k_farm = "Farm",
		arc_k_save = "Protect hero",
		arc_k_retreat = "Escape",
		arc_hud_hints = "Panel hints",
		arc_hud_hints_tip = "Hover for 0.45 s to see the action or key mode.\nHints hide while dragging or using the menu.",
		arc_hint_on = "Left-click to start farming",
		arc_hint_off = "Left-click to pause farming",
		arc_hint_ctrl = "Ctrl + drag to move the panel",
		arc_hint_drag = "Drag to move the panel",
		arc_hint_focus = "Left-click to focus the clone",
		arc_hint_capture = "Press to lock a target",
		arc_hint_toggle = "Press to toggle",
		arc_hint_hold = "Hold to activate",
		arc_hint_route_show = "Click to show farm routes",
		arc_hint_route_hide = "Click to hide farm routes",
		arc_hint_lane_solo = "Select only this lane",
		arc_hint_lane_manual = "Automatic lane selection will turn off",
		arc_hint_lane_add = "Add this lane to the route",
		arc_hint_lane_drop = "Remove this lane from the route",
		arc_hint_auto_on = "Let the clone choose a lane",
		arc_hint_auto_off = "Return to manual lane selection",
		arc_hint_forest_on = "Include jungle camps",
		arc_hint_forest_off = "Skip jungle camps",
		arc_td_policy = "Summon Settings",
		arc_td_policy_tip = "Custom follows each action's summon setting.\nNo blocks prevents summons for interceptions.\nManual leaves all summons to you. You can\nuse a living clone in every mode.",
		arc_td_rules = "Custom",
		arc_td_noblock = "No blocks",
		arc_td_manual = "Manual",
		arc_td_gear = "Summon permissions",
		arc_td_field = "Double Field key",
		arc_td_field_tip = "Allow the double field key to summon a clone.\nIf disabled and no clone is alive, the hero\ncan still place one field.",
		arc_td_omni = "Summon for Omnislash",
		arc_td_omni_tip = "If the hero's field is on cooldown or out of\nrange, let a new clone cover the hero.\nRequires Custom mode and Omnislash defense.\nAn available clone can help without a summon.",
		arc_td_save = "Save key",
		arc_td_save_tip = "Allow the Save hero key to summon a clone.\nAutomatic saves at low HP still need a clone\nthat is already alive.",
		arc_td_repeat = "Summon When Ready",
		arc_td_repeat_tip = "In Toggle mode, summon again as soon as\nTempest Double is ready, even without a target.\nWhen off, only one summon is allowed during\nthe first 0.6 seconds after activation.",
		arc_td_verified = "Identified Threats Only",
		arc_td_verified_tip = "Use this to avoid unnecessary summons.\nRequire a recognized projectile, a confirmed\nhook cast or an Earth Spirit roll.\nA live clone can still react to the path.",
		arc_combo_key_mode = "Bind Mode",
		arc_combo_key_mode_tip = "Hold to fight or tap to lock one visible enemy.\nTap again or give a manual order to cancel.\nThe lock ends if time runs out or the target\ndies, goes too far or stays out of sight.",
		arc_ckm_capture = "Lock",
		arc_capture_ttl = "Capture Duration",
		arc_capture_ttl_tip = "Choose how long to lock onto one enemy.\nWhen time runs out, press the hero combo\nkey again to pick a target.",
		arc_capture_range = "Lock range",
		arc_capture_range_tip = "The target must start within the hero's range.\nIf the hero is dead, the clone sets the range.\nEither can then maintain the lock. A clone\nunder manual control does not count.",
		arc_hud_capture_tag = "LOCK",
		arc_bind_combo_name = "Arc Pro: Combo",
		arc_gear_combo = "Hero Combo Settings",
		arc_clone_combo_key = "Combo Key",
		arc_clone_combo_key_tip = "Fight with the double while you steer the hero.\nUse the gear for key mode, summoning and\ncopying the hero's combo settings.",
		arc_bind_clone_combo_name = "Arc Pro: Clone Combo",
		arc_gear_clone_combo = "Clone Combo Options",
		arc_clone_key_mode = "Bind Mode",
		arc_clone_key_mode_tip = "Hold to fight or toggle with a key press.\nSwitch Target locks a hero near the cursor.\nOn a kill, pick the nearest hero within 1600.\nPress again to stop.",
		arc_ckm_switch = "Switch Target",
		arc_ckm_hold = "Hold",
		arc_ckm_toggle = "Toggle",
		arc_clone_spawn_for_combo = "Summon on Key Press",
		arc_clone_spawn_for_combo_tip = "This key can summon a clone without a target.\nTurn off to control an existing clone only.\nHero combo has its own summon switch.",
		arc_clone_after_combo = "Continue Combo With Clone",
		arc_clone_after_combo_tip = "Choose how long the clone stays on the same\ntarget after you release the hero combo key.\nSet to 0 to skip the extra chase.",
		arc_clone_move_cursor = "Move to Cursor Without a Target",
		arc_clone_move_cursor_tip = "During a clone combo with no target,\nthe clone follows your cursor. In Toggle mode,\npress the key again to stop following.",
		arc_clone_auto_fight = "Automatic Combo",
		arc_clone_auto_fight_tip = "An idle double can attack nearby enemies.\nChoose the search radius in the gear.\nFarming uses its own combat rules.",
		arc_clone_auto_radius = "Auto-Combo Radius",
		arc_clone_auto_radius_tip = "The clone looks for enemies in this radius.\nIt can reach 350 farther for the last combo\ntarget or 450 farther if the enemy is also\nwithin this radius of the hero.",
		arc_target_mode = "Target Selection",
		arc_target_mode_tip = "Cursor lock keeps your first target.\nSwitch follows the cursor to another enemy.\nNearest favors range. Low HP favors low health.\nPriority weighs range, HP and channeling.",
		arc_gear_target = "Target and Vision",
		arc_tm_cursor_lock = "Cursor lock",
		arc_tm_cursor_switch = "Switch",
		arc_tm_nearest = "Nearest",
		arc_tm_lowest = "Low HP",
		arc_tm_situational = "Priority",
		arc_target_radius = "Search Radius",
		arc_target_radius_tip = "Cursor modes search around your pointer.\nNearest and Low HP add 600 with a minimum\nradius of 1600 around the attacker. Priority\nadds 180 at the cursor and checks 1250 nearby.",
		arc_combo_mode = "Combo Tempo",
		arc_combo_mode_tip = "Switching tempo resets the order gap to 50 ms\nin Standard, 125 ms in Legit or 22 ms in Rage.\nOnly Legit turns on Humanizer and disables\nFast Orders. The other modes do the reverse.",
		arc_cm_std = "Standard",
		arc_cm_legit = "Legit",
		arc_cm_rage = "Rage",
		arc_gear_timing = "Timing and protection",
		arc_order_gap = "Order Delay",
		arc_order_gap_tip = "Set the usual delay between orders. The hero\nand clone each have their own timer. Legit\nuses at least 95 ms and Rage at least 16 ms.",
		arc_fast_orders = "Fast Orders",
		arc_fast_orders_tip = "Chain instant items in a combo, up to two\nat once in Standard or three in Rage.\nBlink and Legit mode skip these quick chains.",
		arc_humanizer_safe = "Humanizer Safe Target",
		arc_humanizer_safe_tip = "Skip spells and items aimed at an enemy\nif Humanizer flags that target as unsafe.\nGround spells don't need this check.",
		arc_hold_first = "Control first",
		arc_hold_first_tip = "Try to pin down or silence the enemy before\ndealing damage. Ready items like Hex, Atos\nand Orchid move up in the combo.",
		arc_cc_chain = "Chain disables",
		arc_cc_chain_tip = "The hero and clone take turns disabling\nand silencing the target. Open the gear\nto adjust early overlap for online ping.",
		arc_gear_cc = "Chain Disable Settings",
		arc_cc_overlap = "Early Overlap",
		arc_cc_overlap_tip = "Cast the next Hex, root or silence earlier\nbefore the current disable ends to cover\nping and server ticks. Raise if enemies\nmanage to press BKB between disables.",
		arc_respect_bkb = "Debuff immunity",
		arc_respect_bkb_tip = "Save spells and items that can't pierce BKB,\nRage or similar protection. Spark can be\nplaced early to hit as the protection ends.",
		arc_respect_lotus = "Targeted spell protection",
		arc_respect_lotus_tip = "Avoid targeted spells and items against\nLotus Orb and Counterspell. Set exceptions\nfor Lotus Orb under Item Conditions.",
		arc_respect_bm = "Respect Blade Mail",
		arc_respect_bm_tip = "Avoid attacks and damaging spells that would\nhurt you through Blade Mail. Use the gear\nto choose Full stop or Smart and set clone rules.",
		arc_gear_bm = "Blade Mail Options",
		arc_bm_mode = "Blade Mail",
		arc_bm_mode_tip = "Full stop holds attacks and damage spells.\nHex, Atos and saves still work. Smart checks\nshields and incoming damage. The hero needs\nover 16% HP left and more than 180 HP.",
		arc_bmm_stop = "Full stop",
		arc_bmm_smart = "Smart",
		arc_bm_clone_ignore = "Clone Ignores Blade Mail",
		arc_bm_clone_ignore_tip = "Let the clone attack and cast into Blade Mail.\nSmart normally wants over 12% HP left unless\nthe clone can finish the kill or has 2.5 s\nor less to live. Hero rules stay the same.",
		arc_flux_skip_muted = "Wait for isolation",
		arc_flux_skip_muted_tip = "Hold Flux if an ally of the target is nearby,\neven a creep. Arc Pro checks 232 units\nfor a 225-unit radius. Breaking Linken's\ncan still use Flux if allowed.",
		arc_flux_scep_stack = "Double Flux with Scepter",
		arc_flux_scep_stack_tip = "With Scepter, let the hero and clone cast\nFlux together for faster damage. Turn this\noff and use Chain disables to keep the enemy\nsilenced longer with the second Flux.",
		arc_target_summons = "Target Summoned Units",
		arc_target_summons_tip = "Adds Spirit Bear, Warlock golems, Brewlings,\nVisage Familiars, boars and hawks within 2600\nof your hero. Venge's Scepter ghost remains\na possible target with this option off.",
		arc_abilities_main = "Abilities",
		arc_abilities_main_tip = "Drag to order the hero's spells in combat.\nThe ultimate allows a combo summon.\nChoose the double's spells on its own tab.",
		arc_td_spawn_mode = "Summon Position",
		arc_td_spawn_mode_tip = "Choose where to summon the clone in a combo.\nIt can appear by the hero, closer to the enemy\nor in attack range. With no target it always\nappears by the hero.",
		arc_td_opt = "Attack range",
		arc_td_near_me = "By hero",
		arc_td_near_tgt = "By target",
		arc_orbwalk = "Hit & Run Settings",
		arc_orbwalk_tip = "Move between attacks to keep your distance.\nStaying inside the field takes priority.\nEach unit has its own setting.",
		arc_gear_orbwalk = "Attack and Movement Settings",
		arc_keep_dist = "Maintain Distance",
		arc_keep_dist_tip = "Preferred distance as a percentage of attack\nrange. Raise it to stay farther from the enemy.",
		arc_move_cursor_no_target = "Move to Cursor Without a Target",
		arc_move_cursor_no_target_tip = "With no target, hold the hero combo key\nto move towards the cursor. If the hero dies,\nthe clone follows the cursor instead.",
		arc_double_first = "Clone priority",
		arc_double_first_tip = "The faster interrupt goes first. If timing is\nclose, the clone can use its item first when\nit's nearer to the enemy or about to expire.",
		arc_aoe_escape = "Avoid Dangerous Areas",
		arc_aoe_escape_tip = "Try to leave hazards like Static Storm even\nwith kiting off. Stay put while rooted,\nimmune to debuffs or in the centre of two\noverlapping fields.",
		arc_dfield_key = "Key",
		arc_dfield_key_tip = "Hold to place two fields that overlap\nunder your hero. With no clone alive, the hero\nsummons one if allowed or casts one field.",
		arc_bind_dfield_name = "Arc Pro: Double Field",
		arc_dfield_auto = "In Combo",
		arc_dfield_auto_tip = "Both units need Magnetic Field enabled,\nready and in range. Choose when to cast below.\nThis switch never summons the double.\nThe manual key works independently.",
		arc_gear_dfield = "Magnetic Field Settings",
		arc_dfield_enemies = "Minimum Nearby Enemies",
		arc_dfield_enemies_tip = "Set how many threats trigger two fields.\nMelee threats count within 520, ranged within 420.\nOne strong melee enemy can be enough.\nDuel and Omnislash have their own rule.",
		arc_dfield_overlap = "Overlap Radius",
		arc_dfield_overlap_tip = "Higher values give your hero more room\nto stand inside both fields at once.\nAt 3, the shared strip is 6 units wide.",
		arc_dfield_omnislash = "Defend Against Duel and Omnislash",
		arc_dfield_omnislash_tip = "Tries both fields even with auto placement off.\nOne field goes sideways against Omnislash.\nEnable Stay in field to follow the edge.",
		arc_dfield_stay = "Stay in field",
		arc_dfield_stay_tip = "The hero tries to stay where both fields\noverlap. A nearby clone can fight freely.\nWith one field, both try to stay inside.",
		arc_field_mode = "Single Field Placement",
		arc_field_mode_tip = "Edge helps keep enemies outside the field.\nInside gives you room to chase and attack.\nAuto favors Edge when enemies get close.\nIn sequence allows a new field with 0.55 s left.",
		arc_fm_auto = "Auto",
		arc_fm_edge = "Edge",
		arc_fm_off = "Inside",
		arc_fm_seq = "In sequence",
		arc_field_edge_margin = "Field Edge Margin",
		arc_field_edge_margin_tip = "Set how far back to stand from the edge.\nA larger gap lets you move farther\nwithout stepping out of the field.",
		arc_field_no_waste = "Check if the Target Will Escape",
		arc_field_no_waste_tip = "Skips a single field if you cannot catch\nand hit a fleeing enemy from inside it.\nEdge mode and double fields are unaffected.",
		arc_spark_smart = "Smart Spark",
		arc_spark_smart_tip = "Aims Spark ahead of moving enemies.\nUse the gear to adjust how it handles\ncreeps, sharp turns and trapped targets.",
		arc_gear_spark = "Spark Wraith Settings",
		arc_spark_avoid_creeps = "Account for Creeps",
		arc_spark_avoid_creeps_tip = "Looks for a spot where the chosen target\nwill be closer to Spark than nearby creeps.",
		arc_spark_strict_creeps = "Skip Spark Near Creeps",
		arc_spark_strict_creeps_tip = "Skips Spark if creeps block every spot.\nStill tries to finish the target if its HP\nis at most 110% of Spark damage.",
		arc_spark_lead = "Lead distance",
		arc_spark_lead_tip = "Sets the requested lead for Spark.\nMovement and trigger radius limit the offset.\nAt 0%, movement lead is disabled.",
		arc_spark_anti_strafe = "Adjust for Target Turns",
		arc_spark_anti_strafe_tip = "Aims Spark closer to the enemy on sharp turns\nor zigzags so it is less likely to overshoot.",
		arc_spark_traps = "Spark on Disabled or Teleporting Targets",
		arc_spark_traps_tip = "Times Spark to catch enemies as Eul, Tornado,\nAstral or Disruption ends. A separate check\nskips Spark if the enemy will TP away first.",
		arc_spark_stagger = "Alternate Hero and Clone Sparks",
		arc_spark_stagger_tip = "If two Sparks would land almost together\nwithin 1.15 s, the second moves closer\nto the running target to cover more of its path.",
		arc_spark_skip_late = "Prioritize Attacks",
		arc_spark_skip_late_tip = "Favors attacks with Blink and Bloodthorn, with\nBloodthorn and 1.2s of control or silence, or at\nthe chosen level or minute. Checks close kills.\nBoth at 0 also weigh attack damage and speed.",
		arc_spark_skip_lvl = "From level",
		arc_spark_skip_lvl_tip = "From this level on, attacks take priority\nover Spark. Set to 0 to ignore level only.",
		arc_spark_skip_min = "From minute",
		arc_spark_skip_min_tip = "From this minute on, attacks take priority\nover Spark. Set to 0 to ignore match time only.",
		arc_spark_skip_dist = "Attack priority range",
		arc_spark_skip_dist_tip = "Set the distance at which attacks take priority\nover Spark. At 0, use attack range plus 35.\nAny other value sets the full distance.",
		arc_spark_chase_slow = "Slow in pursuit",
		arc_spark_chase_slow_tip = "Lets Spark slow an enemy who is getting away\neven when attacks take priority. Checks when\nyou last cast Spark and how much longer Spark\nand Flux will slow the enemy.",
		arc_fog_memory = "Fog Search Duration",
		arc_fog_memory_tip = "Choose how long to pursue a hidden enemy\nand try to reveal them with Spark. At 0,\nthe chase stops, but Lock can still wait\n0.95 seconds for the enemy to reappear.",
		arc_use_items = "Item Usage",
		arc_use_items_tip = "Choose the hero's items and drag to reorder.\nThe double, Linken breaking, saving and farming\nhave their own lists.",
		arc_linken_pop = "Linken Breaker",
		arc_linken_pop_tip = "Set the order for breaking Linken's by dragging\nthe icons. Enabled neutral items go first.\nReflection checks and the manual Bloodthorn\nsetting still apply.",
		arc_item_rules = "Item conditions",
		arc_item_rules_tip = "Open the gear to choose when to use BKB,\nSatanic, movement and attack items.\nYou can also set exceptions for Lotus.",
		arc_gear_items = "Item Conditions",
		arc_bkb_settings = "BKB Settings",
		arc_gear_bkb = "Black King Bar",
		arc_bkb_settings_tip = "Use BKB for a group or at low HP with\nat least one nearby enemy. Both checks use\nthe radius around the unit holding BKB.",
		arc_blink_settings = "Blink Settings",
		arc_gear_blink = "Blink Dagger",
		arc_blink_settings_tip = "Choose when to Blink towards a target.\nThe hero's settings also control summoning\na double after a Blink.",
		arc_item_expanded = "Expand item grid",
		arc_item_expanded_tip = "Show all combat items on both tabs.\nSelections and priorities stay the same.",
		arc_bkb_low = "Use Below This Health",
		arc_bkb_low_tip = "Uses BKB at or below this HP percentage\nif at least one enemy is nearby. Set to 0\nto disable only the low HP trigger.",
		arc_bkb_radius = "Enemy Search Radius",
		arc_bkb_radius_tip = "Count enemies around the unit using BKB.\nBoth BKB rules use this radius.",
		arc_sat_low = "Satanic at HP",
		arc_sat_low_tip = "Uses Satanic at or below this HP percentage\nif you can attack and a target is within\nattack range plus 80. Set to 0 to disable.",
		arc_harpoon_min = "Harpoon range",
		arc_harpoon_min_tip = "In a combo, Harpoon pulls enemies from this\ndistance up to its cast range. If the enemy\nis closer, Harpoon stays ready.",
		arc_lotus_block = "Respect Lotus Orb",
		arc_lotus_block_tip = "Checked items are blocked against Lotus\nin combos and when breaking Linken's.\nUncheck an item to risk a reflection.\nTargeted spells and neutrals stay protected.",
		arc_guard_counter = "Avoid Counterspell",
		arc_guard_counter_tip = "Blocks targeted spells and items against\nan active Counterspell, even if you allowed\nthem against Lotus.",
		arc_timer_stack = "Separate Overlapping Timers",
		arc_timer_stack_tip = "Separate overlapping Field and Spark timers.",
		arc_timer_style = "Timer Style",
		arc_ts_theme = "Umbrella",
		arc_ts_dark = "Graphite",
		arc_ts_min = "Compact",
		arc_timer_style_tip = "Theme uses Umbrella colours. Graphite uses\na dark background. Both show field and spark\nicons when available. Compact hides the icons.",
		arc_blink_mode = "Mode",
		arc_blink_mode_tip = "Safe avoids towers and groups of 3 or more\nunless the target has 35% HP or less.\nClone Only stops the hero from blinking.\nThe double uses its own Blink mode.",
		arc_clone_blink_tip = "Safe checks towers and nearby enemies.\nAggressive jumps closer. Keep Range aims for\n85% of attack range without safety checks.\nOff disables Blink in the double's combo.",
		arc_bm_range = "Keep Range",
		arc_bm_safe = "Safe",
		arc_bm_aggr = "Aggressive",
		arc_bm_clone = "Clone Only",
		arc_bm_off = "Off",
		arc_blink_td_relay = "Blink with clone",
		arc_blink_td_relay_tip = "To catch a distant enemy, the hero can Blink\nnearly the full distance, then summon a clone\ncloser to the target. Requires permission to\nsummon in the hero combo.",
		arc_pike_mode = "Pike Settings",
		arc_pike_mode_tip = "Disengage pushes melee enemies within 220.\nBelow 35% HP, it pushes any enemy within 265.\nBoth also lets you use Pike offensively\nagainst melee enemies within 235.",
		arc_pm_both = "Both",
		arc_pm_save = "Disengage",
		arc_pm_manual = "Disabled",
		arc_manta_mode = "Manta Settings",
		arc_manta_mode_tip = "Dispel saves Manta for a root, silence\nor disarm. Adaptive and Damage also let you\nuse Manta for damage in combos.\nFarming uses separate rules.",
		arc_mm_auto = "Adaptive",
		arc_mm_dispel = "Dispel",
		arc_mm_off = "Damage",
		arc_mm_disabled = "Off",
		arc_manta_main = "Hero Manta for Damage",
		arc_manta_main_tip = "Lets the hero use Manta for damage in combos.\nTurn it off to save Manta for dispels.\nThe clone can still use it for damage.",
		arc_manta_in_field = "Move Illusions Into the Field",
		arc_manta_in_field_tip = "Moves nearby illusions into an active field\nif they can attack from it. In a combo,\nManta for damage can wait up to 0.35 s\nfor a field that is ready to cast.",
		arc_manta_idle_push = "Push after combat",
		arc_manta_idle_push_tip = "Idle illusions push the lane, attack enemies\nand try to go around obstacles. Your orders\npause this for the selected illusions.",
		arc_bkb_enemies = "Minimum enemies",
		arc_bkb_enemies_tip = "Uses BKB when at least this many enemies\nare nearby. Set to 0 to ignore the count.\nBKB can still trigger at low HP.",
		arc_eblade_sync = "Wait for Ethereal Blade to Hit",
		arc_eblade_sync_tip = "Dagon and Shiva wait while Ethereal Blade\nis flying to the target. Even with this off,\nthe hero and clone avoid sending a second\nEthereal Blade at the same target.",
		arc_use_neutrals = "Neutral items",
		arc_use_neutrals_tip = "Uses supported neutral items automatically\nto deal damage, chase, escape, restore mana\nor stay alive.",
		arc_bt_hex_mode = "Bloodthorn Settings",
		arc_bt_hex_mode_tip = "Use Bloodthorn after Hex, right away or by hand.\nLethal allows an early cast for a kill.\nEvasion checks for misses during Hex.\nAdaptive uses either condition.",
		arc_btm_chain = "After Hex",
		arc_btm_lethal = "Lethal",
		arc_btm_evasion = "Evasion",
		arc_btm_adapt = "Adaptive",
		arc_btm_dps = "Burst",
		arc_btm_manual = "Manual",
		arc_gear_bt = "Bloodthorn Settings",
		arc_bt_teamfight = "In Team Fights",
		arc_bt_teamfight_tip = "Applies with at least 2 enemy heroes within\n1100 of the target, counting the target.\nKeep your mode, switch to After Hex or save\nBloodthorn while Hex is active or incoming.",
		arc_bttf_same = "Same",
		arc_bttf_chain = "After Hex",
		arc_bttf_save = "Save",
		arc_bt_reserve_hex = "Reserve 2nd Hex for Threat",
		arc_bt_reserve_hex_tip = "In a fight with 2+ enemies within 1100,\nuse Hex to interrupt a second enemy if control\non the main target lasts over 0.35 s.\nBoth units must be alive and Hex enabled.",
		arc_bt_check_dispel = "Check dispel",
		arc_bt_check_dispel_tip = "In After Hex mode, if the enemy can dispel\nthe silence, Bloodthorn waits for the hero\nor clone to use an available Hex.",
		arc_bt_extend_sil = "Reapply Silence",
		arc_bt_extend_sil_tip = "Lets Orchid or Bloodthorn silence the target\nagain as soon as the first silence ends.\nTurn off to wait 1.5 s on that target.\nHex and team fight rules still apply.",
		arc_bt_pop_in_cc = "Let Burn Pop in Control",
		arc_bt_pop_in_cc_tip = "Wait for an active Bloodthorn or Orchid\nto expire and deal end damage while the\ntarget is held in Hex or Stun.\nSilence still chains normally outside control.",
		arc_bt_skip_dying = "Skip Dying Targets",
		arc_bt_skip_dying_tip = "Save Bloodthorn if damage due in the next\n0.75 s is at least 108% of the target's\nremaining HP.",
		arc_bt_min_gain = "Min Expected Damage Gain",
		arc_bt_min_gain_tip = "Sets how much extra damage Bloodthorn must\nadd during Hex against at least 20% evasion.\nAdaptive can still use it to secure a kill\neven if the extra damage falls short.",
		arc_cluster_gleipnir = "Group Gleipnir",
		arc_cluster_gleipnir_tip = "Aims Gleipnir to root extra enemies while\nkeeping the main target's predicted position\ninside the area.",
		arc_escape_push_key = "Pike Retreat Key",
		arc_escape_push_key_tip = "Hold to escape with Pike or Force Staff.\nA nearby clone can push the hero too,\nthen try to slow the pursuer. Release the key\nand hold again for another escape.",
		arc_bind_epush_name = "Arc Pro: Pike Escape",
		arc_gear_escape = "Pike Escape Options",
		arc_escape_use_ult = "Summon Clone for Two Pushes",
		arc_escape_use_ult_tip = "With Pike or Force Staff and no living clone,\nthe hero can summon one for a second push.\nManual mode blocks this.",
		arc_escape_to_fountain = "Retreat Toward Fountain",
		arc_escape_to_fountain_tip = "Face your fountain before the push, then keep\nrunning towards it. Turn off to escape towards\nyour cursor instead.",
		arc_farm_key = "Activation Key",
		arc_farm_key_tip = "Press to start farming with a living clone.\nPress again to return to its idle settings.\nThis key never summons a clone.",
		arc_bind_farm_name = "Arc Pro: Auto Farm",
		arc_idle_mode = "Idle Behavior",
		arc_idle_mode_tip = "Choose what an idle clone does. It can wait\nfor orders, follow your hero or start farming\nafter the delay you set.",
		arc_gear_idle = "Clone Idle Behavior and Runes",
		arc_im_manual = "Manual",
		arc_im_escort = "Escort",
		arc_im_farm = "Auto Push and Farm",
		arc_idle_delay = "Auto-Farm Delay",
		arc_idle_delay_tip = "Set how long the clone waits before farming\nor checking for camps in Escort mode.\nManual orders restart the wait.",
		arc_farm_lane_mode = "Lane Priority",
		arc_farm_lane_mode_tip = "Smart weighs gold and travel distance.\nAdvanced favors waves near the enemy base.\nReceding favors waves near your base.\nDefend gives those waves even more priority.",
		arc_flm_smart = "Smart",
		arc_flm_max = "Advanced",
		arc_flm_min = "Receding",
		arc_flm_def = "Defend",
		arc_farm_jungle = "Farm Neutral Camps",
		arc_farm_jungle_tip = "Clears camps between waves. From level 18, a clone\nwith Maelstrom or Mjollnir can pull a second visible\ncamp with Spark if it has enough health, damage\nand time to clear both.",
		arc_gear_jungle = "Jungle Options",
		arc_farm_ancients = "Farm Ancient Creeps",
		arc_farm_ancients_tip = "Once your hero reaches level 13, the clone\ncan farm Ancients, including in Escort mode.",
		arc_farm_tp = "Teleport Settings",
		arc_farm_tp_tip = "The clone can TP to a distant lane to save\ntime. It skips the TP if an enemy is within\n1300 of the clone.",
		arc_gear_tp = "Teleport Options",
		arc_farm_tp_bot_only = "Only With Boots of Travel",
		arc_farm_tp_bot_only_tip = "The clone needs Boots of Travel of either\nlevel to TP while farming. Turn this off\nto allow a regular TP Scroll.",
		arc_farm_tp_auto = "Auto-Select Lane",
		arc_farm_tp_auto_tip = "The clone chooses a lane for farming and TP.\nTurn this off to pick the lanes yourself.",
		arc_farm_tp_early_own = "Prioritize Own Lane",
		arc_farm_tp_early_own_tip = "Before minute 14, the clone only teleports\nto your lane, or mid if your lane is unknown.\nUntil minute 22, it also avoids landing\nwithin 1850 of an allied hero.",
		arc_farm_tp_top = "Top Lane",
		arc_farm_tp_top_tip = "Let the clone choose top for farming and TP.",
		arc_farm_tp_mid = "Mid Lane",
		arc_farm_tp_mid_tip = "Let the clone choose mid for farming and TP.",
		arc_farm_tp_bot = "Bottom Lane",
		arc_farm_tp_bot_tip = "Let the clone choose bottom for farming and TP.",
		arc_farm_tp_min_ttl = "Minimum Lifetime for Teleport",
		arc_farm_tp_min_ttl_tip = "Set the minimum time left on the clone for TP.\nIf the wave is known, the clone also checks\nthat it can get there and fire a shot.",
		arc_farm_tower_push = "Attack Towers",
		arc_farm_tower_push_tip = "The clone attacks exposed towers, barracks\nand the Ancient. It can go in without allied\ncreeps if it can deal enough damage.",
		arc_gear_siege = "Tower Attack Settings",
		arc_farm_tower_deaggro = "Drop Tower Aggro",
		arc_farm_tower_deaggro_tip = "If a tower targets the clone, it tries\nto shift fire to an allied creep or illusion.\nIf that fails, it can cast Magnetic Field.",
		arc_farm_tp_spark = "Spark on Enemy Tower Teleports",
		arc_farm_tp_spark_tip = "The clone can place Spark where an enemy\nis about to TP if Spark is allowed for farming.\nWith retreat on, the clone backs off\nif the landing spot is within 1150.",
		arc_farm_fight_1v1 = "Engage Winnable Fights",
		arc_farm_fight_1v1_tip = "The clone can fight several enemies with enough\nHP and damage. When retreat is off, it takes\nrisky fights too.",
		arc_farm_last_stand = "Fight When Escape Is Impossible",
		arc_farm_last_stand_tip = "If the clone is trapped, it uses its combo.\nIt may also fight in its last 3 seconds\nif it can survive long enough.",
		arc_farm_retreat_gank = "Retreat From Threats",
		arc_farm_retreat_gank_tip = "The clone can retreat from enemies within\n1250, using Blink or Glimmer if ready.\nIt weighs HP, incoming damage and time left.",
		arc_gear_gank = "Threat Response",
		arc_farm_spark_ranged = "Last-Hit Ranged Creeps With Spark",
		arc_farm_spark_ranged_tip = "The clone uses Spark and attacks to finish\nranged creeps and flagbearers. It switches\ntargets if damage on the way is enough.",
		arc_farm_auto_rune = "Collect Runes While Farming",
		arc_farm_auto_rune_tip = "The farming clone can collect a visible rune\nif no enemy is within 1000 of it. It can\nalso cast Magnetic Field if you allow that\nspell for farming.",
		arc_escort_camp = "Farm Nearby Camps",
		arc_escort_camp_tip = "In Escort mode, the clone can clear a camp\nif it has time to get back and no enemies\nare within 1400 of you or the clone.",
		arc_escort_camp_rad = "Camp range",
		arc_escort_camp_rad_tip = "Set how far from your hero the clone looks\nfor neutral creeps in Escort mode.",
		arc_farm_usage = "Usage",
		arc_farm_usage_tip = "Choose the items and abilities the clone\ncan use while farming. Blink here controls\nroute travel; emergency retreat still uses\nBlink and Glimmer to save the clone.",
		arc_farm_spells = "Farm spells",
		arc_farm_spells_tip = "Allow Spark Wraith and Magnetic Field\nwhile farming. This does not enable\ncombo casts or automatic rune collection.",
		arc_save_me_key = "Clone, Save Me!",
		arc_save_me_key_tip = "Hold to have the clone protect your hero\nwith selected items. If no clone is alive,\nthe key can summon one when allowed.",
		arc_bind_save_name = "Arc Pro: Save Me",
		arc_save_auto = "Protect Hero at Low Health",
		arc_save_auto_tip = "A living clone uses items in range to protect\nyour hero at low HP. It never summons a clone.\nManual control of the clone pauses auto save.",
		arc_gear_save = "Protection Settings",
		arc_save_hp_pct = "Hero Health Threshold",
		arc_save_hp_pct_tip = "At this HP or lower, help if damage is coming\nor an enemy is within 900. With no threat,\nhelp only outside the fountain at up to 65%\nof this threshold (26% HP for a 40% setting).",
		arc_save_items = "Defensive Items",
		arc_save_items_tip = "Choose items for automatic saves and the save\nkey. Drag an item to the front of the list\nto have the clone try it first.",
		arc_clone_support = "Clone support",
		arc_gear_support = "Support Settings",
		arc_auto_linken = "Auto Linken’s",
		arc_auto_linken_tip = "The clone shares Linken's Sphere when your\nhero is in range and has no spell block.\nIt can replace a block an enemy just broke.",
		arc_auto_solar = "Solar Crest Helper",
		arc_auto_solar_tip = "The clone uses Solar Crest on your hero\nwhen in range if the effect is missing.\nOther actions can still use Solar Crest.",
		arc_before_death = "Use Before Death",
		arc_before_death_tip = "The clone can use items in its last 1.85 s\nor below 22% HP with an enemy within 900.\nIt can give your hero Linken's or Solar Crest\neven with regular support off.",
		arc_auto_unsleep = "Auto-Break Nightmare",
		arc_auto_unsleep_tip = "Once invulnerability ends, the clone attacks\nyour hero to break Bane's Nightmare.\nThe clone may fall asleep in your place.",
		arc_clone_ks = "Finish Off Enemies",
		arc_clone_ks_tip = "A free clone finishes enemies with Dagon\nor Spark. It skips a target if incoming damage\nin the next 0.35 s is at least 108% of its HP.\nThis only controls Arc Pro.",
		arc_rune_pull = "Auto-Pull Runes",
		arc_rune_pull_tip = "Outside a combo, your hero or an idle clone\ncan cast Magnetic Field to pull a visible\nrune. The farming clone uses its own option.",
		arc_gear_rune = "Rune reminders",
		arc_rune_click_cast = "Cast Magnetic Field on Click",
		arc_rune_click_cast_tip = "Left-click the Magnetic Field marker to cast.\nYour hero needs a visible rune and a ready\nspell. Faint rings cannot be clicked.",
		arc_rune_alt_only = "Line and icon only with Alt",
		arc_rune_alt_only_tip = "Hold Alt to see the line and marker and use\nclick-to-cast if enabled. Rings remain visible\nwhen you release Alt.",
		arc_rune_cutoff_min = "Hide after",
		arc_rune_cutoff_min_tip = "Hide the line and marker at this game minute.\nThis also disables marker clicks. Set 0 for\nno limit. Rings remain visible.",
		arc_rune_remind_sec = "Advance notice",
		arc_rune_remind_sec_tip = "Set the countdown for water and power runes.\nBounty reminders are optional.",
		arc_anti_init = "Bodyguard",
		arc_anti_init_tip = "The clone tries to block incoming spells.\nChoose which spells to intercept and whether\nto allow summoning a clone to block them.",
		arc_ai_spells = "Abilities to Block",
		arc_ai_spells_tip = "Choose which spells the clone can intercept.\nTurn off an icon to skip that spell entirely,\neven when Tempest Double is ready.",
		arc_hud_edit = "Arrange panels",
		arc_hud_edit_tip = "Turn off Hide HUD Under Menu first.\nDrag panels outside the menu or use X and Y.\nOnly dragging is active in this mode.",
		arc_hud_place = "Panel positions",
		arc_hud_px = "Clone X",
		arc_hud_py = "Clone Y",
		arc_hud_bx = "Hotkeys X",
		arc_hud_by = "Hotkeys Y",
		arc_timer_size = "Digits",
		arc_timer_size_tip = "Set the text size in pixels for field, spark,\nclone and rune timers.",
		arc_timer_alpha = "Background opacity",
		arc_timer_alpha_tip = "Change only the timer background opacity.\nAt 100% the background is solid.\nDigits and rings keep their colours.",
		arc_rune_cursor = "Reminder at Cursor",
		arc_bounty_alert = "Bounty reminders",
		arc_bounty_alert_tip = "Include bounty runes in reminders.\nRing visibility and rune pickup are unchanged.",
		arc_farm_in = "Farm %.1fs",
		arc_hud_wait_farm = "Seeking farm",
		arc_gear_anti_init = "Bodyguard Settings",
		arc_ai_hook = "Meat Hook",
		arc_ai_hook_allies = "Protect Allies From Hook",
		arc_ai_hook_allies_tip = "The clone can intercept Meat Hook for allies\nwithin 1450 of your hero. It only blocks\nother spells for your own hero.",
		arc_ai_roll = "Roll",
		arc_ai_direction = "Roll Direction",
		arc_ai_roll_tip = "Block Earth Spirit as he rolls toward your\nhero, rolls away or both. To stop an escape,\nEarth Spirit must be within 1050 of your hero.",
		arc_air_off = "Off",
		arc_air_in = "Incoming",
		arc_air_out = "Escape",
		arc_air_both = "Both",
		arc_ai_skillshots = "Other projectiles",
		arc_ai_use_ult = "Summon Clone to Block",
		arc_ai_use_ult_tip = "With Custom rules and no living clone, your\nhero can summon one outside a combo if it can\nintercept in time. Turn off to use only\na living clone.",
		arc_ui_style = "HUD Style",
		arc_ui_style_tip = "Choose a look for both panels.\nColours follow the Umbrella theme.\nMap rings have their own style.",
		arc_st_min = "Minimal",
		arc_st_cls = "Classic",
		arc_st_glow = "Glow",
		arc_hide_under_menu = "Hide HUD Under Menu",
		arc_hide_under_menu_tip = "Hide panels, clone status, item badges,\nand cursor timers when the menu opens.\nTurn this off to use the HUD outside the menu.\nMap markers stay visible.",
		arc_hud_ctrl_drag = "Require Ctrl to Drag Panels",
		arc_hud_ctrl_drag_tip = "With the menu closed, hold Ctrl to drag.\nA plain click focuses the live clone.\nWith the menu open you can always drag\nvisible panels outside it without Ctrl.",
		arc_clone_panel = "Clone Info Panel",
		arc_clone_panel_tip = "Click the status to pause or resume farming.\nThe timer shows the clone's remaining life\nor the time until the next summon.",
		arc_gear_cpanel = "Clone Panel Options",
		arc_clone_panel_scale = "Panel Scale",
		arc_clone_panel_scale_tip = "Resize the clone panel, including its text,\nbars, icons and buttons.",
		arc_hud_farm_ctrl = "Farm routes",
		arc_hud_farm_ctrl_tip = "Expand the bar below the clone panel.\nPick lanes yourself or enable Auto.\nToggle jungle farming separately.",
		arc_kb_panel = "Hotkey Panel",
		arc_kb_panel_tip = "Show assigned Arc Pro hotkeys. Open the gear\nto add Dota ability keys or Umbrella hotkeys,\nfilter the list or resize the panel.",
		arc_gear_kbpanel = "Hotkey panel",
		arc_kb_only_active = "Active only",
		arc_kb_only_active_tip = "Keep held keys, active toggles and locks.\nWhile editing the layout, the panel shows\nall assigned keys.",
		arc_kb_spells = "Dota ability keys",
		arc_kb_spells_tip = "Show the hero's assigned Dota ability keys\nseparately from Arc Pro commands. Unbound\nspells are skipped. Active only hides this\nreference list.",
		arc_kb_sec_spells = "DOTA 2",
		arc_hint_spell = "Ability key set in Dota 2",
		arc_kb_umbrella = "Umbrella shortcuts",
		arc_kb_umbrella_tip = "An assigned key can appear while idle.\nLast Hit Helper lights up while held or\nwhen toggled on. Kill Stealer and Dodger\nshortcuts open their panels.",
		arc_kb_scale = "Scale",
		arc_kb_scale_tip = "Resize the hotkey panel and its contents.\nThe clone panel keeps its own size.",
		arc_inv_badges = "Item Indicators",
		arc_inv_badges_tip = "Click to change the selected unit's item list.\nShared support actions stay global.\nClicking a badge never casts the item.\nAlt + left click always pings the item.",
		arc_gear_inv = "Inventory marks",
		arc_inv_ctrl = "Require Ctrl to Toggle Items",
		arc_inv_ctrl_tip = "Require Ctrl + left click on an item badge\nto change automatic use.\nA plain click leaves the setting alone.",
		arc_vis_spark = "Spark Wraith Indicator",
		arc_vis_spark_tip = "Show Spark Wraith on the map.\nUse the gear to choose its trigger radius,\ntimer or both.",
		arc_vis_field = "Magnetic Field Indicator",
		arc_vis_field_tip = "Show Magnetic Field on the map.\nUse the gear to choose the radius and timer.\nThe overlap marker is part of the radius.",
		arc_vis_rune_ring = "Rune capture radius",
		arc_vis_rune_ring_tip = "Cast Magnetic Field inside the ring around\nthe rune to pull it. The radius follows the\nspell level. Faint rings show remembered\nrunes or expected bounty spawns.",
		arc_rune_actions = "Rune actions",
		arc_rune_actions_tip = "Choose how your hero and clone interact\nwith runes. For click-to-cast, enable the\nMagnetic Field marker in Rune capture radius.",
		arc_rune_view_only = "Guides only",
		arc_rune_view_only_tip = "Keep the guides and reminders you selected.\nDisable automatic pulls, marker clicks and\nfarm detours. Turn this off to restore\nyour previous choices.",
		arc_vis_target = "Combo target indicator",
		arc_vis_target_tip = "Highlight the current combo target.\nChoose the marker, colour and connecting lines\nin the gear menu.",
		arc_vis_clone_head = "Clone status",
		arc_vis_clone_head_tip = "Show the target or push icon above the clone.\nShow the mode and time by the cursor.",
		arc_vis_radius = "Show Radius",
		arc_vis_radius_tip = "Draw the radius on the map.\nTurn off to hide the ring and keep the timer.",
		arc_gear_clone_mark = "Clone indicator",
		arc_clone_above = "Show Above Clone",
		arc_clone_above_tip = "Show the target's portrait in combat and\na blue icon while farming or pushing.",
		arc_clone_cursor = "Show at Cursor",
		arc_clone_cursor_tip = "Shows the status and rune timer in one badge.\nHidden while typing or using a popup.",
		arc_clone_lift = "Gap Above Health Bar",
		arc_clone_lift_tip = "Raise the indicator by this many pixels\nto clear other bars above the clone.",
		arc_clone_mini = "Icon and time",
		arc_clone_mini_tip = "Hide the mode name by the cursor.\nKeep the icon and remaining time.",
		arc_target_lines = "Tether lines",
		arc_target_lines_tip = "Draw a line to the target from each unit\nparticipating in the combo.",
		arc_target_mark = "Marker",
		arc_target_mark_tip = "Choose a ring, crosshair or arrows under\nthe target. Hiding the marker keeps lines\nand the lock label available.",
		arc_mark_ring = "Ring",
		arc_mark_sight = "Crosshair",
		arc_mark_arrows = "Arrows",
		arc_mark_none = "Off",
		arc_target_tint = "Custom marker color",
		arc_target_tint_tip = "Use your own colour for the marker and lines.\nTurn off to restore the theme colour.",
		arc_target_rgb = "Marker color",
		arc_ring_tint = "Custom ring color",
		arc_ring_tint_tip = "Choose a separate color for this ring.\nTurn off to use the current HUD theme.",
		arc_ring_rgb = "Ring color",
		arc_ring_rgb_tip = "Colors the outline and highlights.\nTimer colors stay the same.",
		arc_rfx_native0 = "Solid",
		arc_rfx_native1 = "Solid Glow",
		arc_rfx_native2 = "Dotted",
		arc_rfx_native3 = "Fade",
		arc_rfx_native4 = "Shimmer",
		arc_rfx_native5 = "Dust",
		arc_rfx_native6 = "Fog",
		arc_rfx_native7 = "Classic",
		arc_vis_rune_remind = "Rune Spawn Reminder",
		arc_vis_rune_remind_tip = "Show a countdown by the cursor before a rune\nspawns. Use the gear to set the lead time\nand include bounty runes.",
		arc_cfg_profile = "Profile",
		arc_cfg_profile_tip = "Load applies settings to both units.\nLegit waits for danger before pairing fields.\nStandard and Rage try to pair right away.\nPersonal profiles keep both sets of items.",
		arc_pre_std = "Standard",
		arc_pre_legit = "Legit",
		arc_pre_rage = "Rage",
		arc_cfg_load = "Load Profile",
		arc_cfg_load_tip = "Replace current settings with the selected\nprofile. Your hotkeys stay assigned.",
		arc_cfg_save = "Save to Selected",
		arc_cfg_save_tip = "Overwrite the selected personal profile\nwith your current settings.\nBuilt-in profiles are protected.",
		arc_cfg_name = "New Profile Name",
		arc_cfg_name_tip = "Enter a name and press Save As New.\nBuilt-in names are reserved.",
		arc_cfg_save_as = "Save As New",
		arc_cfg_save_as_tip = "Save the current settings as a new profile.\nIf the name is taken, a suffix is added.",
		arc_cfg_delete = "Delete Profile",
		arc_cfg_delete_tip = "Immediately delete the selected personal\nprofile. Current settings stay in effect.\nBuilt-in profiles cannot be deleted.",
		arc_cfg_reset = "Reset to Standard",
		arc_cfg_reset_tip = "Apply Standard now. Your hotkeys and saved\nprofiles are kept.",
		arc_cfg_status_lbl = "Ready",
		arc_cfg_code = "Share Code (AWP2/AWP1)",
		arc_cfg_code_tip = "Paste an AWP2 or AWP1 code here to import.\nAfter export, copy the code from this field.",
		arc_cfg_export = "Export Code",
		arc_cfg_export_tip = "Make an AWP2 code for both units, including\nall eight lists. Copy the text to share it.\nKey assignments stay local.",
		arc_cfg_import = "Import Code",
		arc_cfg_import_tip = "Check and apply the code now. Personal profiles\nare saved as new copies. Built-in names are\nprotected. AWP1 keeps your current lists.",
		arc_cfg_st_loaded = "Loaded: %s",
		arc_cfg_st_saved = "Saved: %s",
		arc_cfg_st_deleted = "Deleted: %s",
		arc_cfg_st_protected = "Built-in preset is read-only",
		arc_cfg_st_bad_name = "Enter a valid profile name",
		arc_cfg_st_exported = "Exported (%d chars)",
		arc_cfg_st_imported = "Imported: %s",
		arc_cfg_st_bad_code = "Invalid or corrupted share code",
		arc_cfg_st_write_fail = "Profile changes could not be saved",
		arc_cfg_st_partial = "Imported (lists kept): %s",
		arc_cfg_st_renamed = "Imported as copy: %s",
		arc_hud_no_mana = "LOW MANA",
		arc_hud_mode_farm_paused = "FARM PAUSED",
		arc_hud_sec_int_fmt = "%ds",
		arc_kb_more = "+%d more",
		arc_dump_fail = "Failed to save debug log",
		arc_hud_clone_title = "TEMPEST DOUBLE",
		arc_hud_sec_fmt = "%.1fs",
		arc_hud_mode_farm_on = "FARM ON",
		arc_hud_mode_farm_off = "FARM OFF",
		arc_hud_mode_escort = "ESCORT",
		arc_hud_panel_idle = "Idle",
		arc_hud_panel_farm = "Farming",
		arc_hud_panel_combo = "Combo",
		arc_hud_panel_retreat = "Retreat",
		arc_hud_panel_push = "Push",
		arc_hud_panel_split = "Split push",
		arc_hud_panel_absent = "No clone",
		arc_hud_farm_on = "Farm on",
		arc_hud_farm_off = "Farm off",
		arc_gear_farm_key = "Activation Key Settings",
		arc_farm_reset_on_death = "Reset on Clone Death",
		arc_farm_reset_on_death_tip = "Automatically turns off auto-farm when the clone\ndies or expires, so the next clone stays ready.",
		arc_clone_above_timer = "Show Mode and Timer",
		arc_clone_above_timer_tip = "Show a compact status and remaining lifetime\nbadge above the clone in every mode.",
		arc_hud_fd_auto = "Auto",
		arc_hud_fd_top = "Top",
		arc_hud_fd_mid = "Mid",
		arc_hud_fd_bot = "Bot",
		arc_hud_fd_jgl = "Jungle",
		arc_hud_fd_off = "OFF",
		arc_hud_st_dead = "NO CLONE",
		arc_hud_st_idle = "IDLE",
		arc_hud_st_combo = "COMBO",
		arc_hud_st_farm = "AUTO FARM",
		arc_hud_st_dfield = "DOUBLE FIELD",
		arc_vis_ring_fx = "Radius Effect",
		arc_vis_ring_fx_tip = "Sets the default style for all rings.\nRunes keep the same pattern in fog of war.\nSelection highlights four arcs. Shimmer\nmoves a highlight around the ring.",
		arc_rfx_def = "Default",
		arc_rfx_thin = "Thin Line",
		arc_rfx_glow = "Glow",
		arc_rfx_dash = "Dashed",
		arc_rfx_dbl = "Double",
		arc_rfx_part = "Selection",
		arc_gear_vis_spark = "Spark Visuals",
		arc_gear_vis_field = "Field Visuals",
		arc_gear_vis_rune = "Rune guides",
		arc_gear_vis_target = "Target Indicator Settings",
		arc_vis_spark_fx = "Radius Effect",
		arc_vis_field_fx = "Radius Effect",
		arc_vis_rune_fx = "Radius Effect",
		arc_vis_target_fx = "Radius Effect",
		arc_vis_fx_ov_tip = "Default follows the global ring style.\nFade dims one side of the ring.\nDust adds fine grains along the edge.\nFog adds a soft halo.",
		arc_vis_spark_timer = "Show Timer",
		arc_vis_spark_timer_tip = "Tenths of a second count down to activation.\nAfter that, whole seconds show how long\nthe spark can still trigger.",
		arc_vis_field_timer = "Show Timer",
		arc_vis_field_timer_tip = "Show seconds left in the centre of the field.\nIf you use the Umbrella timer, you can hide\nthis one and keep the ring.",
		arc_vis_rune_line = "Show Pull Line",
		arc_vis_rune_line_tip = "Draw a line from the suggested field centre\nto a visible rune within reach.",
		arc_vis_rune_icon = "Magnetic Field marker",
		arc_vis_rune_icon_tip = "The marker shows where to cast Magnetic Field.\nThe number shows seconds left on cooldown.\nTo cast on click, open Rune actions.",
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
		arc_badge_clone = "DBL",
		arc_hint_blink_clone = "Blink is set to Clone Only",
		arc_hint_blink_clone_note = "Hero will not blink, click toggles the list",
		arc_kb_hdr = "HOTKEYS",
		arc_kb_empty = "No hotkeys set",
		arc_kb_sec_arc = "ARC PRO",
		arc_kb_sec_umb = "UMBRELLA",
		arc_kb_st_hold = "HOLD",
		arc_kb_st_on = "ON",
		arc_kb_u_aggro = "Creep Aggro",
		arc_kb_u_deaggro = "Creep Deaggro",
		arc_kb_u_block = "Creep Blocker",
		arc_kb_u_lasthit = "Last Hit Helper",
		arc_kb_u_stack = "Auto Stack",
		arc_kb_u_dodger = "Dodger panel",
		arc_kb_u_ks = "Kill Stealer panel",
		arc_kb_u_smoke = "Instant Smoke",
		arc_kb_u_blink = "Blink Spam",
		arc_kb_u_ill_j = "Illusions Jungle",
		arc_kb_u_ill_l = "Illusions Lanes",
		arc_kb_u_abuse = "Bubble Abuse",
		arc_rune_power = "POWER RUNE",
		arc_rune_water = "WATER RUNE",
		arc_rune_bounty = "BOUNTY",
		arc_dump_saved = "Debug log saved",
		arc_dump_empty = "Debug buffer is empty",
		arc_upd_mode = "Mode",
		arc_upd_mode_tip = "Ask me lets you review updates first.\nAuto installs them and reloads in the menu.\nOff leaves only manual checks.",
		arc_upd_m_ask = "Ask me",
		arc_upd_m_auto = "Auto",
		arc_upd_m_off = "Off",
		arc_upd_status_lbl = "v1.0.0",
		arc_upd_check = "Check / Update",
		arc_upd_check_tip = "Check for a new version now. If one is\navailable, you can review it before installing.",
		arc_upd_changelog = "What's New",
		arc_upd_changelog_tip = "See what changed in your version of Arc Pro.",
		arc_upd_reload = "Reload Scripts",
		arc_upd_reload_tip = "Reload all Umbrella scripts now to apply\nthe update, even during a match.",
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
		["Main Settings"] = "Герой",
		["Clone Settings"] = "Клон",
		["Panel Settings"] = "Панели и метки",
		["Configs"] = "Конфиги",
		arc_clone_group = "Настройки клона",
		arc_clone_search = "Выбор цели",
		arc_clone_tasks = "Утилиты клона",
		arc_clone_copy = "Копировать настройки героя",
		arc_clone_copy_tip = "Заменяет умения, предметы, сбитие Линки,\nвыбор цели и кайт клона настройками героя.\nКопирует один раз. Фарм и клавиши сохраняются.",
		arc_clone_target = "В комбо",
		arc_clone_target_tip = "Для отдельной клавиши комбо клона.\nВ совместном комбо цель выбирает герой.\nРадиус поиска задаётся в шестерёнке.",
		arc_clone_auto_target = "В автокомбо",
		arc_clone_auto_target_tip = "После добивания клон выбирает врага рядом\nпо расстоянию, здоровью или приоритету.\nПриоритет учитывает касты и угрозу герою.",
		arc_dfield_trigger = "Условия срабатывания",
		arc_dft_danger = "По угрозе",
		arc_dft_now = "Сразу",
		arc_dfield_trigger_tip = "Сразу пробует поставить оба купола в комбо\nгероя по видимому врагу в радиусе 1100.\nПо угрозе учитывает урон с руки, расстояние\nи число врагов. У Дуэли своё правило.",
		arc_clone_gear = "Настройки предметов клона",
		arc_clone_spells = "Способности",
		arc_clone_spells_tip = "Выберите способности клона для комбо.\nПеретащите значки для смены порядка.\nКнопка двойного купола работает отдельно.",
		arc_clone_items_tip = "Предметы комбо только для клона.\nПеретащите значки для смены порядка.\nСбитие Линки, спасение и фарм отдельно.",
		arc_clone_seeded = "Своя настройка клона",
		arc_clone_keys_moved = "Клавиша клона перенесена",
		arc_group_main = "Настройки героя",
		arc_group_field = "Двойной Magnetic Field",
		arc_group_items = "Настройки предметов",
		arc_group_update = "Автообновление",
		arc_group_farm = "Настройки фарма",
		arc_group_utility = "Утилиты",
		arc_group_hud = "Настройки HUD",
		arc_group_world = "Индикаторы и таймеры",
		arc_group_presets = "Профили",
		arc_group_share = "Экспорт и импорт",
		arc_enable = "Включить",
		arc_enable_tip = "ВНИМАНИЕ • РИСК БЛОКИРОВКИ\nArc Pro автоматически отдаёт приказы в игре.\nЗа использование скрипта возможен бан.\nБезопасных настроек нет.",
		arc_gear_extra = "Управление и диагностика",
		arc_debug = "Подробный журнал",
		arc_debug_tip = "Пишет события боя и смену режимов в debug.log.\nПо метке MANTA видно, кто создал иллюзию\nи куда её отправили.",
		arc_trace = "Решения в бою",
		arc_trace_tip = "По метке TRACE в debug.log видно, почему\nгерой или клон попытался применить предмет\nили способность (CAST) или пропустил их (SKIP).",
		arc_debug_dump = "Сохранить журнал",
		arc_debug_dump_tip = "Сохраняет настройки комбо и до 500 событий\nв scripts/arc_pro_debug.log. Сначала включите\nподробный журнал или запись решений в бою.",
		arc_menu_details = "Расширенное меню",
		arc_menu_details_tip = "Открывает выбор вида сетки предметов\nи расстановку панелей по X и Y.",
		arc_manual_pause = "Ручная пауза",
		arc_manual_pause_tip = "Сколько времени клон и выбранные иллюзии\nостаются под вашим управлением после приказа.\nНовое комбо или спасение снимет паузу с клона.\nУ каждой иллюзии свой таймер.",
		arc_ks_warn = "Килл-стилер включён",
		arc_ks_warn_tip = "Kill Stealer в Umbrella можно оставить включённым.\nЕсли оба скрипта тратят умения на одну цель,\nотключите Добивание клоном в Arc Pro.\nВ Umbrella добивание продолжит работать.",
		arc_combo_key = "Клавиша комбо",
		arc_combo_key_tip = "Запускает комбо героя. Клон поблизости может\nпомочь, даже если отключить призыв.\nВ шестерёнке выберите удержание или захват.",
		arc_gear_lnk = "Передача Линки",
		arc_gear_sol = "Щит Solar Crest",
		arc_gear_wake = "Сон Bane",
		arc_sup_when = "Когда",
		arc_sup_near = "Враг рядом",
		arc_sup_combo = "Только комбо",
		arc_sup_either = "Комбо или враг",
		arc_sup_when_tip = "Клон может помочь в комбо или при враге рядом.\nМожно ограничить помощь только комбо\nили всегда требовать врага рядом с героем.",
		arc_sup_radius = "Враги у героя",
		arc_sup_radius_tip = "Задайте радиус поиска врагов вокруг героя.\nКлон по-прежнему должен быть достаточно\nблизко к герою, чтобы применить предмет.",
		arc_wake_extra = "Дистанция подхода",
		arc_wake_extra_tip = "На какое расстояние клон может подойти,\nчтобы разбудить героя. При 0 он снимет сон,\nтолько если герой уже в радиусе атаки.",
		arc_gear_manta = "Манта и иллюзии",
		arc_hud_x_tip = "Двигает панель по горизонтали.\nПри 0% панель у левого края экрана,\nпри 100% у правого.",
		arc_hud_y_tip = "Двигает панель по вертикали.\nПри 0% панель у верхнего края экрана,\nпри 100% у нижнего.",
		arc_cp_vitals = "Здоровье и мана",
		arc_cp_vitals_tip = "Показывает здоровье и ману клона.\nЕсли скрыть полосы, таймер жизни останется.",
		arc_cp_items = "Отображать предметы",
		arc_cp_items_tip = "Показывает шесть слотов, заряды и время\nдо готовности предметов. Пока клона нет,\nвидны предметы героя.",
		arc_kb_icons = "Иконки действий",
		arc_kb_icons_tip = "Добавляет значки к клавишам Arc Pro.\nВыключите, чтобы оставить только текст.",
		arc_kb_modes = "Режимы клавиш",
		arc_kb_modes_tip = "Показывает режим клавиш Arc Pro и Last Hit Helper.\nЕсли места мало, первым скрывается режим.",
		arc_kb_m_hold = "Держать",
		arc_kb_m_toggle = "Вкл/выкл",
		arc_kb_m_lock = "Захват",
		arc_hud_blocked = "НЕДОСТУПНО",
		arc_hud_r_manual = "ВРУЧНУЮ",
		arc_hud_short_title = "КЛОН",
		arc_hud_farm_pause = "ПАУЗА",
		arc_hud_hp_fmt = "HP %d",
		arc_hud_mp_fmt = "MP %d",
		arc_hud_fd_route = "Маршрут",
		arc_hud_fd_lanes = "Все линии",
		arc_k_combo = "Комбо",
		arc_k_clone = "Комбо клона",
		arc_k_field = "Два купола",
		arc_k_farm = "Фарм",
		arc_k_save = "Защита",
		arc_k_retreat = "Отход",
		arc_hud_hints = "Подсказки панелей",
		arc_hud_hints_tip = "Наведите курсор на 0,45 с, чтобы увидеть\nдействие или режим клавиши. При переносе\nи в открытом меню подсказки скрыты.",
		arc_hint_on = "ЛКМ включит фарм",
		arc_hint_off = "ЛКМ приостановит фарм",
		arc_hint_ctrl = "Ctrl + ЛКМ для переноса панели",
		arc_hint_drag = "Зажмите ЛКМ для переноса панели",
		arc_hint_focus = "ЛКМ перенесёт камеру к клону",
		arc_hint_capture = "Нажатие захватывает цель",
		arc_hint_toggle = "Нажатие переключает режим",
		arc_hint_hold = "Работает при удержании",
		arc_hint_route_show = "ЛКМ откроет выбор маршрута",
		arc_hint_route_hide = "ЛКМ свернёт выбор маршрута",
		arc_hint_lane_solo = "Оставить только эту линию",
		arc_hint_lane_manual = "Автовыбор линии отключится",
		arc_hint_lane_add = "Добавить линию в маршрут",
		arc_hint_lane_drop = "Убрать линию из маршрута",
		arc_hint_auto_on = "Поручить выбор линии клону",
		arc_hint_auto_off = "Вернуться к ручному выбору линий",
		arc_hint_forest_on = "Добавить лесные лагеря",
		arc_hint_forest_off = "Пропускать лесные лагеря",
		arc_td_policy = "Настройки призыва",
		arc_td_policy_tip = "Режим По правилам учитывает разрешения\nкаждой функции. Без блока запрещает призыв\nдля перехвата. Вручную оставляет призыв за вами.\nЖивым клоном можно управлять во всех режимах.",
		arc_td_rules = "По правилам",
		arc_td_noblock = "Без блока",
		arc_td_manual = "Вручную",
		arc_td_gear = "Разрешения на призыв",
		arc_td_field = "Клавиша двух куполов",
		arc_td_field_tip = "Клавиша двух куполов может призвать клона.\nЕсли призыв выключен и клона нет, герой\nможет поставить один купол.",
		arc_td_omni = "Призыв против Omnislash",
		arc_td_omni_tip = "Если купол героя на перезарядке или не достаёт,\nпризвать клона для защиты. Нужен режим По правилам\nи защита от Omnislash. Живой клон поможет\nи без этой настройки.",
		arc_td_save = "Клавиша спасения",
		arc_td_save_tip = "Клавиша спасения героя может призвать клона.\nДля автоматического спасения при низком HP\nпо-прежнему нужен живой клон.",
		arc_td_repeat = "Призывать по готовности",
		arc_td_repeat_tip = "В режиме Вкл/выкл клон может появиться снова\nпосле перезарядки ульты, даже без цели.\nБез повтора призыв доступен только один раз\nв первые 0,6 с после включения комбо.",
		arc_td_verified = "Только распознанные угрозы",
		arc_td_verified_tip = "Включите, если клон призывается зря.\nНужен распознанный снаряд, подтверждённый\nхук Пуджа либо перекат Earth Spirit.\nЖивой клон может блокировать по траектории.",
		arc_combo_key_mode = "Режим клавиши",
		arc_combo_key_mode_tip = "Удерживайте клавишу для боя или нажмите один\nраз для захвата. Повторный клик или ваш приказ\nснимает захват. Он также спадёт по таймеру\nили при потере цели.",
		arc_ckm_capture = "Захват",
		arc_capture_ttl = "Время захвата",
		arc_capture_ttl_tip = "Задайте время захвата одной цели в секундах.\nКогда время выйдет, снова нажмите клавишу\nкомбо, чтобы выбрать цель.",
		arc_capture_range = "Дальность захвата",
		arc_capture_range_tip = "Сначала цель должна быть в радиусе героя\nили клона, если герой погиб. Дальше достаточно\nлюбого из них рядом с целью. Клон на ручном\nуправлении не учитывается.",
		arc_hud_capture_tag = "ЗАХВАТ",
		arc_bind_combo_name = "Arc Pro: Комбо",
		arc_gear_combo = "Настройки комбо героя",
		arc_clone_combo_key = "Клавиша комбо",
		arc_clone_combo_key_tip = "Управляйте героем, пока клон ведёт бой.\nВ шестерёнке можно выбрать режим клавиши,\nнастроить призыв и скопировать комбо героя.",
		arc_bind_clone_combo_name = "Arc Pro: Комбо клона",
		arc_gear_clone_combo = "Настройки комбо клона",
		arc_clone_key_mode = "Режим клавиши",
		arc_clone_key_mode_tip = "Удерживайте клавишу или включайте комбо нажатием.\nСмена цели начинается с героя у курсора.\nПосле смерти цели клон ищет врага в радиусе 1600.\nЕщё одно нажатие завершает бой.",
		arc_ckm_switch = "Переключать цель",
		arc_ckm_hold = "Удержание",
		arc_ckm_toggle = "Вкл/выкл",
		arc_clone_spawn_for_combo = "Призывать по клавише",
		arc_clone_spawn_for_combo_tip = "Клавиша комбо клона может призвать его\nдаже без цели. Если выключить, клавиша\nуправляет только живым клоном.\nУ комбо героя свой переключатель призыва.",
		arc_clone_after_combo = "Продолжать комбо клоном",
		arc_clone_after_combo_tip = "Сколько ещё секунд клон будет атаковать ту же\nцель, когда вы отпустите клавишу комбо героя.\nЗначение 0 отключает продление комбо.",
		arc_clone_move_cursor = "Перемещение к курсору без цели",
		arc_clone_move_cursor_tip = "Без цели клон идёт к курсору, пока активно\nего комбо. В режиме Вкл/выкл нажмите клавишу\nещё раз, чтобы остановить его.",
		arc_clone_auto_fight = "Автоматическое комбо",
		arc_clone_auto_fight_tip = "Свободный клон сам атакует врагов рядом.\nРадиус поиска задаётся в шестерёнке.\nНа фарме действуют отдельные правила.",
		arc_clone_auto_radius = "Радиус автокомбо",
		arc_clone_auto_radius_tip = "Клон ищет врагов в этом радиусе от себя.\nДля последней цели комбо добавляет 350.\nЕсли враг в таком же радиусе от героя,\nклон может заметить его на 450 дальше.",
		arc_target_mode = "Выбор цели",
		arc_target_mode_tip = "Фиксация держит цель. Смена следует за курсором.\nБлижний ищет врага рядом с атакующим.\nМеньше HP выбирает врага с низким здоровьем.\nПриоритет учитывает дистанцию, HP и касты.",
		arc_gear_target = "Цель и Вижн",
		arc_tm_cursor_lock = "Фиксация",
		arc_tm_cursor_switch = "Смена",
		arc_tm_nearest = "Ближний",
		arc_tm_lowest = "Меньше HP",
		arc_tm_situational = "Приоритет",
		arc_target_radius = "Радиус поиска",
		arc_target_radius_tip = "У курсора действует выбранный радиус.\nБлижний и Меньше HP добавляют 600\nи ищут минимум на 1600 вокруг атакующего.\nПриоритет даёт +180 у курсора и 1250 вокруг.",
		arc_combo_mode = "Темп комбо",
		arc_combo_mode_tip = "Смена темпа меняет паузу между приказами.\nСтандарт даёт 50 мс, Легит 125 мс, Рейдж 22 мс.\nТолько Легит включает проверку Humanizer\nи отключает быстрые приказы.",
		arc_cm_std = "Стандарт",
		arc_cm_legit = "Легит",
		arc_cm_rage = "Рейдж",
		arc_gear_timing = "Приказы и защита",
		arc_order_gap = "Задержка между приказами",
		arc_order_gap_tip = "Задайте паузу между приказами. У героя и клона\nтаймеры отдельные. В режиме Легит пауза\nне меньше 95 мс, в режиме Рейдж не меньше 16 мс.",
		arc_fast_orders = "Быстрые приказы",
		arc_fast_orders_tip = "В комбо можно сразу применить до двух\nмгновенных предметов в режиме Стандарт\nили до трёх в режиме Рейдж. Это не работает\nс Blink и в режиме Легит.",
		arc_humanizer_safe = "Проверка Humanizer",
		arc_humanizer_safe_tip = "Если Humanizer отклонит цель, герой и клон\nпропустят направленные на неё заклинания\nи предметы. Заклинаний по области это не касается.",
		arc_hold_first = "Сначала контроль",
		arc_hold_first_tip = "В начале комбо герой и клон стараются\nзадержать врага или наложить молчание.\nВ приоритете Hex, Atos, Orchid и другие\nпредметы для контроля.",
		arc_cc_chain = "Цепочка контроля",
		arc_cc_chain_tip = "Герой и клон по очереди применяют контроль\nи молчание. В шестерёнке можно настроить\nзапас на пинг, чтобы не было окна.",
		arc_gear_cc = "Настройки цепочки контроля",
		arc_cc_overlap = "Запас на пинг (наложение)",
		arc_cc_overlap_tip = "Кидает следующий Hex, рут или молчание\nзаранее до конца текущего контроля с учётом\nпинга и тиков сервера. Увеличьте, если\nвраги успевают нажать BKB между хексами.",
		arc_respect_bkb = "Защита от эффектов",
		arc_respect_bkb_tip = "Бережёт способности и предметы, которые\nне пробивают BKB, Rage и похожую защиту.\nSpark можно поставить заранее, чтобы попасть\nпо врагу в момент окончания защиты.",
		arc_respect_lotus = "Защита от отражения",
		arc_respect_lotus_tip = "Учитывает отражение от Lotus Orb и Counterspell.\nИсключения для Lotus Orb можно выбрать\nв условиях предметов.",
		arc_respect_bm = "Учитывать Blade Mail",
		arc_respect_bm_tip = "Защищает от ответного урона Blade Mail.\nВ шестерёнке выберите полный стоп или умный\nрежим и настройте исключение для клона.",
		arc_gear_bm = "Настройки Blade Mail",
		arc_bm_mode = "Blade Mail",
		arc_bm_mode_tip = "Полный стоп сдерживает атаки и заклинания\nс уроном. Hex, Atos и спасение доступны. Умный\nрежим учитывает щиты и входящий урон. У героя\nдолжно остаться больше 16% HP и больше 180 HP.",
		arc_bmm_stop = "Полный стоп",
		arc_bmm_smart = "Умный",
		arc_bm_clone_ignore = "Клон игнорирует Blade Mail",
		arc_bm_clone_ignore_tip = "Клон игнорирует Blade Mail. Для героя правила\nпрежние. Обычно умный режим бережёт 12% HP\nклона, кроме случаев, когда он может добить\nврага или исчезнет через 2,5 с либо раньше.",
		arc_flux_skip_muted = "Flux по одиночной цели",
		arc_flux_skip_muted_tip = "Бережёт Flux, если рядом с целью её союзник,\nдаже крип. Радиус Flux равен 225, скрипт\nпроверяет 232 с запасом. Для сбития Линки\nFlux всё ещё доступен, если вы его разрешили.",
		arc_flux_scep_stack = "Два Flux с Аганимом",
		arc_flux_scep_stack_tip = "С Аганимом герой и клон могут дать два Flux\nсразу, чтобы быстрее нанести урон. Для более\nдолгого молчания оставьте эту опцию выключенной\nи включите цепочку контроля.",
		arc_target_summons = "Атаковать призванных существ",
		arc_target_summons_tip = "В радиусе 2600 от героя комбо может выбрать\nмедведя, големов Warlock, панд, птиц Visage,\nкабанов и ястребов Beastmaster. Призрак Venge\nс Аганимом доступен и без этой галочки.",
		arc_abilities_main = "Способности",
		arc_abilities_main_tip = "Перетащите значки для выбора порядка.\nУльт разрешает призыв в комбо героя.\nУ клона свой список на его вкладке.",
		arc_td_spawn_mode = "Позиция призыва",
		arc_td_spawn_mode_tip = "В комбо клон может появиться рядом с героем,\nближе к врагу или на дистанции атаки.\nБез цели клон появится у героя.",
		arc_td_opt = "Для атаки",
		arc_td_near_me = "У героя",
		arc_td_near_tgt = "У цели",
		arc_orbwalk = "Настройки Hit & Run",
		arc_orbwalk_tip = "Между атаками персонаж меняет позицию,\nчтобы держать дистанцию. Приоритет у купола.\nДля героя и клона кайт задаётся отдельно.",
		arc_gear_orbwalk = "Настройки движения и атаки",
		arc_keep_dist = "Сохранять дистанцию",
		arc_keep_dist_tip = "Желаемая дистанция в процентах от дальности\nатаки. Чем больше значение, тем дальше\nперсонаж держится от врага.",
		arc_move_cursor_no_target = "Перемещение к курсору без цели",
		arc_move_cursor_no_target_tip = "Без цели герой идёт к курсору, пока вы держите\nклавишу основного комбо. Если герой погиб,\nк курсору идёт клон.",
		arc_double_first = "Приоритет клона",
		arc_double_first_tip = "Первым действует тот, кто быстрее прервёт врага.\nЕсли разница мала, клон может применить предмет\nпервым, когда он ближе или скоро исчезнет.",
		arc_aoe_escape = "Выходить из опасных зон",
		arc_aoe_escape_tip = "В бою герой и клон пытаются выйти из зон вроде\nStatic Storm даже без кайта. Они не отступают\nв корнях, под защитой от эффектов или в центре\nпересечения двух куполов.",
		arc_dfield_key = "Клавиша",
		arc_dfield_key_tip = "Зажмите клавишу, чтобы поставить два купола.\nОни пересекутся под героем. Если клона нет,\nгерой призовёт его, когда это разрешено.\nИначе поставит один купол.",
		arc_bind_dfield_name = "Arc Pro: Двойной купол",
		arc_dfield_auto = "В комбо",
		arc_dfield_auto_tip = "Обоим нужен готовый и разрешённый купол.\nКлон должен быть в радиусе применения.\nМомент выбирается ниже. Призыва здесь нет.\nКлавиша двух куполов работает отдельно.",
		arc_gear_dfield = "Настройки Magnetic Field",
		arc_dfield_enemies = "Мин. врагов рядом",
		arc_dfield_enemies_tip = "Задаёт число опасных врагов для двух куполов.\nДля ближнего боя радиус 520, для дальнего 420.\nХватит и одного сильного врага ближнего боя.\nУ Duel и Omnislash своё правило.",
		arc_dfield_overlap = "Радиус общей зоны",
		arc_dfield_overlap_tip = "Чем больше значение, тем проще герою\nоставаться в обоих куполах сразу.\nПри значении 3 ширина общей зоны равна 6.",
		arc_dfield_omnislash = "Защита от Duel и Omnislash",
		arc_dfield_omnislash_tip = "Приоритет у двух куполов даже без автоустановки.\nПротив Omnislash один купол ставится сбоку.\nЧтобы держаться у края, включите настройку\nОставаться в куполе.",
		arc_dfield_stay = "Оставаться в куполе",
		arc_dfield_stay_tip = "Герой старается держаться там, где купола\nпересекаются. Клон рядом может бить отдельно.\nЕсли купол один, оба стараются быть внутри.",
		arc_field_mode = "Установка одного купола",
		arc_field_mode_tip = "На краю проще оставить врага вне купола.\nВнутри больше места для погони и атак.\nАвто выбирает край, если враг близко.\nПо очереди разрешает смену за 0,55 с до конца.",
		arc_fm_auto = "Авто",
		arc_fm_edge = "На краю",
		arc_fm_off = "Внутри",
		arc_fm_seq = "По очереди",
		arc_field_edge_margin = "Отступ от края купола",
		arc_field_edge_margin_tip = "Задаёт отступ от края купола внутрь.\nЧем он больше, тем меньше риск случайно\nвыйти из купола при движении.",
		arc_field_no_waste = "Учитывать уход цели",
		arc_field_no_waste_tip = "Не тратит купол в погоне, если из него\nне получится достать врага атакой.\nВ режиме На краю и для двух куполов\nпроверка не действует.",
		arc_spark_smart = "Умный Spark",
		arc_spark_smart_tip = "Ставит Spark на пути бегущей цели.\nВ шестерёнке можно настроить обход крипов,\nпоправку на повороты и ловушки.",
		arc_gear_spark = "Настройки Spark Wraith",
		arc_spark_avoid_creeps = "Учитывать крипов",
		arc_spark_avoid_creeps_tip = "Ставит Spark так, чтобы выбранный враг\nоказался к нему ближе, чем крипы.",
		arc_spark_strict_creeps = "Не ставить рядом с крипами",
		arc_spark_strict_creeps_tip = "Пропускает Spark, если везде мешают крипы.\nВсё же пробует добить цель, если её HP\nне превышает 110% от урона Spark.",
		arc_spark_lead = "Упреждение",
		arc_spark_lead_tip = "Задаёт желаемое упреждение Spark.\nСмещение ограничено радиусом и движением цели.\nПри 0% упреждение отключено.",
		arc_spark_anti_strafe = "Учитывать повороты цели",
		arc_spark_anti_strafe_tip = "Ставит Spark чуть ближе к цели, если она\nрезко меняет направление или бежит зигзагом.",
		arc_spark_traps = "Spark по контролю и телепорту",
		arc_spark_traps_tip = "Ставит Spark к концу Eul, Tornado, Astral\nили Disruption. Если враг успеет уйти на ТП,\nSpark пропускается даже без этой настройки.",
		arc_spark_stagger = "Чередовать Spark героя и клона",
		arc_spark_stagger_tip = "При повторе в течение 1,15 с второй Spark\nсдвигается ближе к бегущей цели, если точки\nпочти совпадают. Так проще перекрыть путь.",
		arc_spark_skip_late = "Приоритет атак",
		arc_spark_skip_late_tip = "Атаки важнее с Blink и Bloodthorn, с заданного\nуровня или минуты, с Bloodthorn и контролем\nили безмолвием от 1,2 с. Вблизи добивает с руки.\nПри двух нулях учитывает урон и скорость атак.",
		arc_spark_skip_lvl = "С уровня",
		arc_spark_skip_lvl_tip = "С этого уровня атаки важнее Spark.\nПри 0 не учитывается только уровень.",
		arc_spark_skip_min = "С минуты",
		arc_spark_skip_min_tip = "С этой минуты матча атаки важнее Spark.\nПри 0 не учитывается только время матча.",
		arc_spark_skip_dist = "Радиус приоритета",
		arc_spark_skip_dist_tip = "Задаёт расстояние, на котором атаки могут\nзаменить Spark. При 0 берётся дальность\nатаки + 35. Другое число задаёт весь радиус.",
		arc_spark_chase_slow = "Замедлять в погоне",
		arc_spark_chase_slow_tip = "Замедляет быстро убегающую цель с помощью\nSpark, даже если атаки важнее. Учитывает,\nкогда вы применяли Spark и сколько ещё\nпродлятся замедления от Spark и Flux.",
		arc_fog_memory = "Время поиска в тумане",
		arc_fog_memory_tip = "Сколько секунд идти за целью в туман\nи искать её с помощью Spark. При 0 погони\nне будет, но захват может продержаться 0,95 с.",
		arc_use_items = "Использование предметов",
		arc_use_items_tip = "Выберите предметы героя и их порядок.\nУ клона, сбития Линки, спасения и фарма\nсвои списки.",
		arc_linken_pop = "Сбитие Линки",
		arc_linken_pop_tip = "Задайте отдельный порядок сбития Линки.\nВключённые нейтралки идут первыми. Защита\nот отражения и ручной режим Bloodthorn\nпродолжают действовать.",
		arc_item_rules = "Условия предметов",
		arc_item_rules_tip = "В шестерёнке выберите, когда применять BKB,\nSatanic и предметы для движения и атаки.\nЗдесь же можно задать исключения для Lotus.",
		arc_gear_items = "Условия предметов",
		arc_bkb_settings = "Настройки BKB",
		arc_gear_bkb = "Black King Bar",
		arc_bkb_settings_tip = "Включает BKB против группы или при низком HP,\nесли рядом есть хотя бы один враг.\nРадиус отсчитывается от владельца BKB.",
		arc_blink_settings = "Настройки Blink",
		arc_gear_blink = "Blink Dagger",
		arc_blink_settings_tip = "Выберите, когда прыгать к цели.\nПризыв клона после прыжка можно\nнастроить во вкладке героя.",
		arc_item_expanded = "Раскрыть сетку предметов",
		arc_item_expanded_tip = "Развернуть иконки боевых предметов на обеих\nвкладках. Выбор и порядок сохраняются.",
		arc_bkb_low = "Применять при здоровье ниже",
		arc_bkb_low_tip = "Включает BKB при этом проценте HP или ниже,\nесли поблизости есть хотя бы один враг.\nПри 0 отключается только проверка HP.",
		arc_bkb_radius = "Радиус поиска врагов",
		arc_bkb_radius_tip = "Враги считаются вокруг владельца BKB.\nРадиус общий для обоих условий BKB.",
		arc_sat_low = "Satanic при HP",
		arc_sat_low_tip = "Включает Satanic при этом проценте HP и ниже.\nНужна возможность атаковать и цель в пределах\nдальности атаки + 80. При 0 не срабатывает.",
		arc_harpoon_min = "Дистанция Harpoon",
		arc_harpoon_min_tip = "В комбо Harpoon не тратится, если враг\nближе указанной дистанции. Максимальное\nрасстояние зависит от дальности применения.",
		arc_lotus_block = "Учитывать Lotus Orb",
		arc_lotus_block_tip = "Отметьте предметы, которые нельзя применять\nпо врагу под Lotus в комбо и при сбитии Линки.\nСнимите отметку, если готовы рискнуть.\nЗаклинания и нейтралки останутся под защитой.",
		arc_guard_counter = "Учитывать Counterspell",
		arc_guard_counter_tip = "Не даёт применять направленные заклинания\nи предметы по врагу с активным Counterspell.\nИсключения для Lotus здесь не действуют.",
		arc_timer_stack = "Раздвигать таймеры",
		arc_timer_stack_tip = "Раздвигает таймеры куполов и спарков,\nкогда они перекрывают друг друга.",
		arc_timer_style = "Стиль таймеров",
		arc_ts_theme = "Umbrella",
		arc_ts_dark = "Графит",
		arc_ts_min = "Компактный",
		arc_timer_style_tip = "Тема берёт цвета Umbrella, графит даёт тёмный\nфон. Оба стиля показывают доступные значки\nкупола и спарка. Компактный стиль их скрывает.",
		arc_blink_mode = "Режим",
		arc_blink_mode_tip = "Безопасный режим избегает башен и групп\nот трёх врагов, пока у цели больше 35% HP.\nТолько клон отключает прыжок у героя.\nУ клона свой режим прыжка.",
		arc_clone_blink_tip = "Безопасный режим учитывает башни и врагов.\nВ агрессивном клон прыгает ближе к цели.\nРежим На дистанции оставляет до цели 85%\nдальности атаки без проверки угроз.",
		arc_bm_range = "На дистанции",
		arc_bm_safe = "Безопасно",
		arc_bm_aggr = "Агрессивный",
		arc_bm_clone = "Только клон",
		arc_bm_off = "Выкл",
		arc_blink_td_relay = "Blink с клоном",
		arc_blink_td_relay_tip = "Чтобы догнать далёкую цель, герой может\nпрыгнуть с Blink почти на всю дальность\nи призвать клона ещё ближе к врагу.\nДля этого разрешите призыв в комбо героя.",
		arc_pike_mode = "Настройки Pike",
		arc_pike_mode_tip = "Для отхода Пика отталкивает врага ближнего\nбоя в пределах 220. Если у вас меньше 35% HP,\nподойдёт любой враг в пределах 265. Для атаки\nПика работает по врагам ближнего боя до 235.",
		arc_pm_both = "Оба",
		arc_pm_save = "Отход",
		arc_pm_manual = "Выкл",
		arc_manta_mode = "Настройки Manta",
		arc_manta_mode_tip = "Диспел бережёт Манту для снятия корней,\nбезмолвия и обезоруживания. Режимы Адаптивный\nи В урон разрешают её и для атак в комбо.\nДля фарма действуют отдельные настройки.",
		arc_mm_auto = "Адаптивный",
		arc_mm_dispel = "Диспел",
		arc_mm_off = "В урон",
		arc_mm_disabled = "Выкл",
		arc_manta_main = "Manta героя для урона",
		arc_manta_main_tip = "Разрешает герою применять Манту для урона\nв комбо. Если выключить, герой всё ещё может\nснять эффекты, а клон может бить с иллюзиями.",
		arc_manta_in_field = "Заводить иллюзии в купол",
		arc_manta_in_field_tip = "Заводит иллюзии в ближайший купол,\nесли оттуда можно атаковать. В комбо Манта\nдля урона может подождать до 0,35 с,\nесли купол готов к применению.",
		arc_manta_idle_push = "Пуш после боя",
		arc_manta_idle_push_tip = "Свободные иллюзии идут по линии, атакуют\nближайших врагов и пробуют обойти препятствия.\nПосле вашего приказа выбранные иллюзии\nвременно перестают действовать сами.",
		arc_bkb_enemies = "Мин. врагов",
		arc_bkb_enemies_tip = "Включает BKB, когда рядом хотя бы столько\nврагов. При 0 остаётся только условие по HP.",
		arc_eblade_sync = "Дождаться попадания Ethereal Blade",
		arc_eblade_sync_tip = "Пока Ethereal Blade летит в цель, Dagon\nи Shiva ждут. Даже если отключить эту опцию,\nгерой и клон не отправят второй Ethereal\nв ту же цель.",
		arc_use_neutrals = "Нейтральные предметы",
		arc_use_neutrals_tip = "Автоматически применяет подходящие нейтралки,\nчтобы нанести урон, догнать врага, спастись\nили восстановить ману.",
		arc_bt_hex_mode = "Настройки Bloodthorn",
		arc_bt_hex_mode_tip = "Bloodthorn можно дать после Hex, сразу\nили вручную. Добивание проверяет, хватит ли\nурона для убийства. Уклонение учитывает риск\nпромаха. Адаптивно проверяет оба условия.",
		arc_btm_chain = "После Hex",
		arc_btm_lethal = "Добивание",
		arc_btm_evasion = "Уклонение",
		arc_btm_adapt = "Адаптивно",
		arc_btm_dps = "Сразу",
		arc_btm_manual = "Вручную",
		arc_gear_bt = "Настройки Bloodthorn",
		arc_bt_teamfight = "В массовой драке",
		arc_bt_teamfight_tip = "Если в радиусе 1100 от цели есть хотя бы два\nвражеских героя, включая цель, можно оставить\nсвой режим, выбрать После Hex или поберечь\nBloodthorn, пока Hex применяется или действует.",
		arc_bttf_same = "Как обычно",
		arc_bttf_chain = "После Hex",
		arc_bttf_save = "Беречь",
		arc_bt_reserve_hex = "Беречь второй Hex",
		arc_bt_reserve_hex_tip = "Если в радиусе 1100 от цели есть второй враг,\nHex может сбить ему заклинание. На первой\nцели нужно больше 0,35 с контроля. Включите\nHex в предметах. Герой и клон должны быть живы.",
		arc_bt_check_dispel = "Учитывать развеивание",
		arc_bt_check_dispel_tip = "Если враг может снять безмолвие, в режиме\nПосле Hex герой или клон сначала применит\nготовый Hex, а потом Bloodthorn.",
		arc_bt_extend_sil = "Обновлять безмолвие",
		arc_bt_extend_sil_tip = "Разрешает повторить безмолвие от Orchid\nили Bloodthorn сразу после первого. Если\nвыключить, для этой цели будет пауза 1,5 с.\nПравила Hex и командного боя сохраняются.",
		arc_bt_pop_in_cc = "Давать взорваться в контроле",
		arc_bt_pop_in_cc_tip = "Даёт активному Bloodthorn или Orchid\nдотикать и нанести урон, пока цель\nв Hex или стане. Вне контроля\nбезмолвие продлевается как обычно.",
		arc_bt_skip_dying = "Пропускать погибающую цель",
		arc_bt_skip_dying_tip = "Бережёт Bloodthorn, если за ближайшие 0,75 с\nцель и так получит урон не меньше 108%\nот оставшихся HP.",
		arc_bt_min_gain = "Мин. прибавка урона",
		arc_bt_min_gain_tip = "Задаёт минимальную прибавку урона от Bloodthorn\nво время Hex, если уклонение врага от 20%.\nВ адаптивном режиме для добивания хватит\nи меньшей прибавки.",
		arc_cluster_gleipnir = "Gleipnir по группе",
		arc_cluster_gleipnir_tip = "Gleipnir старается поймать сразу нескольких\nврагов, учитывая, где окажется основная цель\nк моменту срабатывания.",
		arc_escape_push_key = "Клавиша отхода Pike",
		arc_escape_push_key_tip = "Зажмите клавишу, чтобы уйти на Пике или Форсе.\nКлон рядом тоже может толкнуть героя,\nа затем замедлить преследователя.\nДля повтора отпустите клавишу и зажмите снова.",
		arc_bind_epush_name = "Arc Pro: Отход Пикой",
		arc_gear_escape = "Настройки отхода Пикой",
		arc_escape_use_ult = "Призывать клона для двух отскоков",
		arc_escape_use_ult_tip = "Если клона нет, а у героя есть Пика или Форс,\nгерой может призвать клона для второго толчка.\nРучной режим запрещает такой призыв.",
		arc_escape_to_fountain = "Отходить к фонтану",
		arc_escape_to_fountain_tip = "Герой разворачивается к своему фонтану\nперед толчком и продолжает бежать к нему.\nЕсли выключить, герой направится к курсору.",
		arc_farm_key = "Клавиша включения",
		arc_farm_key_tip = "Нажмите, чтобы отправить живого клона на фарм.\nНажмите ещё раз, чтобы вернуть прежний режим.\nЭта клавиша не призывает клона.",
		arc_bind_farm_name = "Arc Pro: Автофарм",
		arc_idle_mode = "Поведение без цели",
		arc_idle_mode_tip = "Выберите, что делать свободному клону.\nОн может ждать команды, идти за героем\nили начать фармить после заданной паузы.",
		arc_gear_idle = "Простой клона и руны",
		arc_im_manual = "Вручную",
		arc_im_escort = "Рядом",
		arc_im_farm = "Автофарм",
		arc_idle_delay = "Задержка автофарма",
		arc_idle_delay_tip = "Задайте паузу перед автофармом или поиском\nлагеря в режиме Рядом. После ручной команды\nотсчёт начнётся заново.",
		arc_farm_lane_mode = "Приоритет линии",
		arc_farm_lane_mode_tip = "Выгода учитывает золото и путь до волны.\nДальняя ведёт клона ближе к базе врага.\nБлижняя даёт приоритет волнам у своей базы.\nЗащита ещё сильнее повышает их приоритет.",
		arc_flm_smart = "Выгода",
		arc_flm_max = "Дальняя",
		arc_flm_min = "Ближняя",
		arc_flm_def = "Защита",
		arc_farm_jungle = "Фармить лес",
		arc_farm_jungle_tip = "Клон зачищает лагеря между волнами. С 18-го уровня\nс Maelstrom или Mjollnir может зацепить второй\nвидимый лагерь через Spark, если хватит здоровья,\nурона и времени на оба.",
		arc_gear_jungle = "Настройки леса",
		arc_farm_ancients = "Фармить древних крипов",
		arc_farm_ancients_tip = "С 13-го уровня героя клон может фармить\nдревних крипов, в том числе в режиме Рядом.",
		arc_farm_tp = "Настройка телепорта",
		arc_farm_tp_tip = "Клон может сделать ТП на дальнюю линию,\nчтобы сэкономить время. Если в радиусе 1300\nот клона есть враг, клон не тратит ТП.",
		arc_gear_tp = "Настройки телепорта",
		arc_farm_tp_bot_only = "Только с Boots of Travel",
		arc_farm_tp_bot_only_tip = "Для ТП на фарме клону нужны Boots of Travel\nлюбого уровня. Выключите, чтобы разрешить\nобычный свиток ТП.",
		arc_farm_tp_auto = "Автовыбор линии",
		arc_farm_tp_auto_tip = "Клон сам выбирает линию для фарма и ТП.\nВыключите, чтобы выбрать линии вручную.",
		arc_farm_tp_early_own = "Приоритет своей линии",
		arc_farm_tp_early_own_tip = "До 14-й минуты клон делает ТП только на вашу\nлинию. Пока она не определена, летит в мид.\nДо 22-й минуты также избегает ТП в радиусе\n1850 от союзных героев.",
		arc_farm_tp_top = "Верхняя линия",
		arc_farm_tp_top_tip = "Разрешает клону выбрать топ для фарма и ТП.",
		arc_farm_tp_mid = "Средняя линия",
		arc_farm_tp_mid_tip = "Разрешает клону выбрать мид для фарма и ТП.",
		arc_farm_tp_bot = "Нижняя линия",
		arc_farm_tp_bot_tip = "Разрешает клону выбрать бот для фарма и ТП.",
		arc_farm_tp_min_ttl = "Мин. время жизни для телепорта",
		arc_farm_tp_min_ttl_tip = "Задайте, сколько секунд жизни нужно клону\nдля ТП. Если известно, где волна, он проверит,\nуспеет ли подойти и выстрелить.",
		arc_farm_tower_push = "Атаковать вышки",
		arc_farm_tower_push_tip = "Клон атакует открытые вышки, казармы и трон.\nМожет пойти без союзных крипов, если успеет\nнанести достаточно урона.",
		arc_gear_siege = "Настройки атаки вышек",
		arc_farm_tower_deaggro = "Сбрасывать агро вышек",
		arc_farm_tower_deaggro_tip = "Если вышка бьёт клона, он пытается перевести\nогонь на союзного крипа или иллюзию.\nЕсли не выходит, ставит Magnetic Field.",
		arc_farm_tp_spark = "Spark против телепорта к вышке",
		arc_farm_tp_spark_tip = "Клон ставит Spark в точку ТП врага, если\nSpark разрешён для фарма. Если включён отход,\nклон отступает при ТП в радиусе 1150.",
		arc_farm_fight_1v1 = "Вступать в выгодный бой",
		arc_farm_fight_1v1_tip = "Клон может дать бой даже нескольким врагам,\nесли хватает HP и урона. При выключенном\nотходе он вступает и в рискованные бои.",
		arc_farm_last_stand = "Сражаться, если не уйти",
		arc_farm_last_stand_tip = "Если клону не уйти, он применяет комбо.\nВ последние 3 секунды он тоже может вступить\nв бой, если успеет нанести урон.",
		arc_farm_retreat_gank = "Отходить при угрозе",
		arc_farm_retreat_gank_tip = "Если враг в радиусе 1250, клон решает,\nпора ли отойти. Учитывает HP, урон и время\nдо исчезновения. Для отхода может применить\nBlink или Glimmer.",
		arc_gear_gank = "Реакция на врагов",
		arc_farm_spark_ranged = "Добивать дальних крипов через Spark",
		arc_farm_spark_ranged_tip = "Клон добивает дальних крипов и знаменосцев\nс помощью Spark и обычных атак. Если урона\nуже хватит, переключается на другую цель.",
		arc_farm_auto_rune = "Подбирать руны на фарме",
		arc_farm_auto_rune_tip = "Клон на фарме подбирает видимую руну, если\nв радиусе 1000 от неё нет врагов. Он может\nпритянуть её с помощью Magnetic Field,\nесли купол разрешён для фарма.",
		arc_escort_camp = "Фармить ближайшие лагеря",
		arc_escort_camp_tip = "Когда клон идёт за героем, он может зачистить\nлагерь, если успеет вернуться. В радиусе 1400\nот героя и клона не должно быть врагов.",
		arc_escort_camp_rad = "Радиус поиска",
		arc_escort_camp_rad_tip = "Задайте радиус поиска лесных крипов вокруг\nгероя, пока клон его сопровождает.",
		arc_farm_usage = "Использование",
		arc_farm_usage_tip = "Выберите предметы и способности для фарма.\nBlink здесь отвечает за перелеты по маршруту,\nа при опасном отходе клон все равно может\nспастись через Blink или Glimmer.",
		arc_farm_spells = "Умения фарма",
		arc_farm_spells_tip = "Разрешите клону применять Spark Wraith\nи Magnetic Field на фарме. Комбо и подбор\nрун настраиваются отдельно.",
		arc_save_me_key = "Клон, спаси меня!",
		arc_save_me_key_tip = "Удерживайте, чтобы клон защитил героя\nвыбранными предметами. Если клона нет,\nклавиша может призвать его, когда это\nразрешено в настройках призыва.",
		arc_bind_save_name = "Arc Pro: Спаси меня",
		arc_save_auto = "Защищать героя при низком здоровье",
		arc_save_auto_tip = "При низком HP героя живой клон помогает\nпредметами, если хватает дальности.\nАвтосейв не призывает клона и отключается\nна время ручного управления клоном.",
		arc_gear_save = "Настройки защиты",
		arc_save_hp_pct = "Порог здоровья героя",
		arc_save_hp_pct_tip = "При этом HP и ниже клон помогает, если герою\nгрозит урон или враг в радиусе 900. Без угрозы\nнужно быть вне фонтана и иметь не больше 65%\nот порога. При пороге 40% это 26% HP.",
		arc_save_items = "Предметы защиты",
		arc_save_items_tip = "Выберите предметы для автосейва и спасения\nпо клавише. Перетащите предмет в начало\nсписка, чтобы клон попробовал его первым.",
		arc_clone_support = "Поддержка клоном",
		arc_gear_support = "Настройки поддержки",
		arc_auto_linken = "Авто Linken",
		arc_auto_linken_tip = "Клон передаёт Линку, если герой в радиусе\nприменения и у него нет блока заклинаний.\nМожет дать её сразу после снятия защиты.",
		arc_auto_solar = "Хелпер Solar Crest",
		arc_auto_solar_tip = "Клон даёт герою Solar Crest, если хватает\nдальности и эффект ещё не действует. Клон\nможет потратить предмет и на другие действия.",
		arc_before_death = "Использовать перед смертью",
		arc_before_death_tip = "Клон помогает герою за 1,85 с до исчезновения\nили когда у клона меньше 22% HP и в радиусе\n900 есть враг. Может дать Линку или Solar Crest\nдаже при выключенной поддержке.",
		arc_auto_unsleep = "Авто-сброс сна",
		arc_auto_unsleep_tip = "Когда пройдёт неуязвимость, клон ударит героя,\nчтобы снять сон Bane. После удара клон может\nсам уснуть вместо героя.",
		arc_clone_ks = "Добивать врагов",
		arc_clone_ks_tip = "Свободный клон добивает Дагоном или Spark.\nПропускает цель, если за 0,35 с она и так\nполучит урон не меньше 108% от оставшихся HP.\nНастройка влияет только на Arc Pro.",
		arc_rune_pull = "Автопритяжка рун",
		arc_rune_pull_tip = "Вне комбо герой или свободный клон может\nпритянуть видимую руну с помощью Magnetic Field.\nУ клона на фарме отдельная настройка.",
		arc_gear_rune = "Напоминания о рунах",
		arc_rune_click_cast = "Применять Magnetic Field по клику",
		arc_rune_click_cast_tip = "Нажмите ЛКМ на метку Magnetic Field.\nГерой поставит купол, если он готов и руна\nвидна. По памяти купол не ставится.",
		arc_rune_alt_only = "Линия и иконка по Alt",
		arc_rune_alt_only_tip = "Удерживайте Alt для линии, метки и клика,\nесли он разрешён. Отпустите Alt, чтобы скрыть\nподсказки. Кольца останутся видны.",
		arc_rune_cutoff_min = "Скрыть после",
		arc_rune_cutoff_min_tip = "С этой минуты матча пропадут линия и метка.\nПрименить купол по метке уже нельзя.\nПри 0 ограничения нет. Кольца остаются.",
		arc_rune_remind_sec = "Напомнить за",
		arc_rune_remind_sec_tip = "За сколько секунд напоминать о рунах воды\nи силы. Богатство включается отдельно.",
		arc_anti_init = "Телохранитель",
		arc_anti_init_tip = "Клон пытается принять удар на себя. Выберите,\nкакие способности он будет перехватывать\nи можно ли призывать его для перехвата.",
		arc_ai_spells = "Какие способности блокировать",
		arc_ai_spells_tip = "Выберите, какие способности перехватывать.\nЕсли убрать значок, клон пропустит эту\nспособность. Призыва тоже не будет.",
		arc_hud_edit = "Расставить панели",
		arc_hud_edit_tip = "Сначала выключите скрытие HUD под меню.\nДвигайте панели вне меню без Ctrl или задайте\nкоординаты X и Y. В этом режиме кнопки HUD\nвременно заблокированы.",
		arc_hud_place = "Позиции панелей",
		arc_hud_px = "Клон X",
		arc_hud_py = "Клон Y",
		arc_hud_bx = "Клавиши X",
		arc_hud_by = "Клавиши Y",
		arc_timer_size = "Размер цифр",
		arc_timer_size_tip = "Размер цифр в пикселях для таймеров купола,\nспарка, клона и рун.",
		arc_timer_alpha = "Плотность фона",
		arc_timer_alpha_tip = "Меняет прозрачность фона таймеров.\nПри 100% фон полностью непрозрачный.\nЦвет цифр и колец остаётся прежним.",
		arc_rune_cursor = "Напоминание у курсора",
		arc_bounty_alert = "Руны богатства",
		arc_bounty_alert_tip = "Добавить богатство в таймер у курсора.\nНа кольца и захват рун это не влияет.",
		arc_farm_in = "Фарм %.1fс",
		arc_hud_wait_farm = "Поиск фарма",
		arc_gear_anti_init = "Настройки телохранителя",
		arc_ai_hook = "Хук Pudge",
		arc_ai_hook_allies = "Прикрывать союзников от хука",
		arc_ai_hook_allies_tip = "Клон также защищает от хука Pudge союзников\nв радиусе 1450 от вашего героя. От других\nспособностей прикрывает только героя.",
		arc_ai_roll = "Перекат",
		arc_ai_direction = "Направление переката",
		arc_ai_roll_tip = "Клон может остановить перекат Earth Spirit\nк герою, от героя или в обе стороны.\nПри побеге враг должен быть в радиусе\n1050 от героя.",
		arc_air_off = "Выкл",
		arc_air_in = "На нас",
		arc_air_out = "Побег",
		arc_air_both = "Оба",
		arc_ai_skillshots = "Другие снаряды",
		arc_ai_use_ult = "Призывать клона для блока",
		arc_ai_use_ult_tip = "В режиме По правилам герой может призвать\nклона для перехвата даже вне комбо, если\nуспеет. Выключите, чтобы блокировать только\nуже призванным клоном.",
		arc_ui_style = "Стиль HUD",
		arc_ui_style_tip = "Задаёт стиль панелей клона и клавиш.\nЦвета зависят от темы Umbrella.\nСтиль колец на карте выбирается отдельно.",
		arc_st_min = "Минимализм",
		arc_st_cls = "Классика",
		arc_st_glow = "Свечение",
		arc_hide_under_menu = "Скрывать HUD под меню",
		arc_hide_under_menu_tip = "Скрывает панели, статус клона, бейджи\nи таймеры у курсора. Метки на\nкарте остаются. Выключите скрытие для кликов\nпо HUD за пределами меню.",
		arc_hud_ctrl_drag = "Перетаскивать панели с Ctrl",
		arc_hud_ctrl_drag_tip = "В игре двигайте панели с Ctrl и ЛКМ.\nОбычный клик покажет живого клона.\nПри открытом меню видимые панели можно\nдвигать за его пределами без Ctrl.",
		arc_clone_panel = "Инфопанель клона",
		arc_clone_panel_tip = "Клик по статусу ставит фарм на паузу\nили возобновляет его. Таймер показывает\nоставшееся время жизни клона или время\nдо следующего призыва.",
		arc_gear_cpanel = "Настройки панели клона",
		arc_clone_panel_scale = "Масштаб панели",
		arc_clone_panel_scale_tip = "Меняет размер панели клона вместе с текстом,\nполосами, значками и кнопками.",
		arc_hud_farm_ctrl = "Маршрут фарма",
		arc_hud_farm_ctrl_tip = "Раскройте строку под панелью клона.\nВыберите линии вручную или включите авто.\nФарм леса включается отдельно.",
		arc_kb_panel = "Панель клавиш",
		arc_kb_panel_tip = "Показывает клавиши Arc Pro. В шестерёнке\nможно добавить клавиши способностей Dota 2\nи команды Umbrella, выбрать фильтр\nи размер панели.",
		arc_gear_kbpanel = "Панель клавиш",
		arc_kb_only_active = "Только активные",
		arc_kb_only_active_tip = "Оставляет зажатые клавиши, включённые режимы\nи захват цели. Пока вы расставляете панели,\nвидны все назначенные клавиши.",
		arc_kb_spells = "Клавиши способностей",
		arc_kb_spells_tip = "Показывает назначенные в Dota клавиши умений\nгероя отдельно от команд Arc Pro. Умения без\nклавиш пропускаются. В режиме Только активные\nэтот список скрыт.",
		arc_kb_sec_spells = "DOTA 2",
		arc_hint_spell = "Клавиша способности из настроек Dota 2",
		arc_kb_umbrella = "Клавиши Umbrella",
		arc_kb_umbrella_tip = "В списке видны и отпущенные клавиши.\nЛастхит хелпер подсвечен при удержании\nили включённом переключателе. Клавиши\nKill Stealer и Dodger открывают их панели.",
		arc_kb_scale = "Масштаб",
		arc_kb_scale_tip = "Меняет размер панели клавиш и её содержимого.\nРазмер панели клона остаётся прежним.",
		arc_inv_badges = "Индикаторы предметов",
		arc_inv_badges_tip = "Клик меняет выбор предмета у выделенного\nперсонажа. Поддержка остаётся общей.\nПри клике предмет не применяется.\nAlt + ЛКМ всегда пингует предмет союзникам.",
		arc_gear_inv = "Метки в инвентаре",
		arc_inv_ctrl = "Переключать предметы с Ctrl",
		arc_inv_ctrl_tip = "Для смены режима предмета нажмите Ctrl + ЛКМ\nпо метке. Обычный клик настройку не изменит.",
		arc_vis_spark = "Индикатор Spark Wraith",
		arc_vis_spark_tip = "Отмечает спарки на карте. В шестерёнке\nможно включить радиус срабатывания, таймер\nили оба индикатора.",
		arc_vis_field = "Индикатор Magnetic Field",
		arc_vis_field_tip = "Отмечает купол на карте. В шестерёнке\nотдельно включаются радиус и таймер.\nВключите радиус, чтобы видеть зону пересечения\nдвух куполов.",
		arc_vis_rune_ring = "Радиус захвата рун",
		arc_vis_rune_ring_tip = "Поставьте центр Magnetic Field внутри\nкольца вокруг руны. Радиус зависит от уровня\nкупола. Тусклые кольца отмечают последние\nпозиции рун и места появления рун богатства.",
		arc_rune_actions = "Действия с рунами",
		arc_rune_actions_tip = "Выберите, как герой и клон берут руны.\nДля клика включите метку Magnetic Field\nв настройках радиуса захвата рун.",
		arc_rune_view_only = "Только подсказки",
		arc_rune_view_only_tip = "Оставляет выбранные метки и напоминания.\nГерой и клон не тратят купол на руны, клик\nпо метке отключён, клон не меняет маршрут.\nВыключите, чтобы вернуть свои настройки.",
		arc_vis_target = "Индикатор цели комбо",
		arc_vis_target_tip = "Выделяет текущую цель комбо.\nВ шестерёнке выберите метку, цвет и линии\nот героя и клона к цели.",
		arc_vis_clone_head = "Статус клона",
		arc_vis_clone_head_tip = "Над клоном видна цель или значок пуша.\nУ курсора видны режим и время жизни.",
		arc_vis_radius = "Показывать радиус",
		arc_vis_radius_tip = "Показывает радиус на карте.\nМожно убрать кольцо и оставить таймер.",
		arc_gear_clone_mark = "Индикатор клона",
		arc_clone_above = "Показывать над клоном",
		arc_clone_above_tip = "В бою показывает портрет цели клона.\nНа фарме и при пуше виден синий значок.",
		arc_clone_cursor = "Показывать у курсора",
		arc_clone_cursor_tip = "Статус и таймер руны на одной плашке.\nСкрывается при вводе текста и во всплывающих\nокнах игры.",
		arc_clone_lift = "Отступ над полосой здоровья",
		arc_clone_lift_tip = "Поднимает метку над клоном на заданное число\nпикселей, чтобы её не закрывали другие полосы.",
		arc_clone_mini = "Иконка и время",
		arc_clone_mini_tip = "Скрывает название режима у курсора.\nОставляет значок и время жизни клона.",
		arc_target_lines = "Линии к цели",
		arc_target_lines_tip = "Проводит линию к цели от героя и клона.\nЛиния есть только у участника комбо.",
		arc_target_mark = "Метка",
		arc_target_mark_tip = "Выберите кольцо, прицел или стрелки под целью.\nЛинии и подпись захвата можно оставить,\nдаже если убрать метку.",
		arc_mark_ring = "Кольцо",
		arc_mark_sight = "Прицел",
		arc_mark_arrows = "Стрелки",
		arc_mark_none = "Выкл.",
		arc_target_tint = "Свой цвет метки",
		arc_target_tint_tip = "Задаёт свой цвет метки и линий к цели.\nВыключите, чтобы вернуть цвет темы.",
		arc_target_rgb = "Цвет метки",
		arc_ring_tint = "Свой цвет кольца",
		arc_ring_tint_tip = "Задаёт цвет только этому кольцу.\nВыключите, чтобы вернуть цвет темы.",
		arc_ring_rgb = "Цвет кольца",
		arc_ring_rgb_tip = "Меняет цвет контура и бликов.\nЦвет таймера остаётся прежним.",
		arc_rfx_native0 = "Сплошная",
		arc_rfx_native1 = "Сияние",
		arc_rfx_native2 = "Точки",
		arc_rfx_native3 = "Затухание",
		arc_rfx_native4 = "Перелив",
		arc_rfx_native5 = "Пыль",
		arc_rfx_native6 = "Туман",
		arc_rfx_native7 = "Классика",
		arc_vis_rune_remind = "Напоминание о рунах",
		arc_vis_rune_remind_tip = "Показывает отсчёт у курсора перед появлением\nруны. В шестерёнке можно задать время\nи включить напоминания о рунах богатства.",
		arc_cfg_profile = "Профиль",
		arc_cfg_profile_tip = "Загрузка меняет настройки обоих персонажей.\nЛегит ставит пару при угрозе. Стандарт\nи Рейдж пробуют поставить её сразу.\nЛичные профили сохраняют оба набора.",
		arc_pre_std = "Стандарт",
		arc_pre_legit = "Легит",
		arc_pre_rage = "Рейдж",
		arc_cfg_load = "Загрузить профиль",
		arc_cfg_load_tip = "Заменяет текущие настройки выбранным профилем.\nНазначенные клавиши сохраняются.",
		arc_cfg_save = "Сохранить в выбранный",
		arc_cfg_save_tip = "Записывает текущие настройки поверх выбранного\nличного профиля. Встроенные профили защищены.",
		arc_cfg_name = "Имя нового профиля",
		arc_cfg_name_tip = "Введите имя и нажмите Сохранить как новый.\nИмена встроенных профилей заняты.",
		arc_cfg_save_as = "Сохранить как новый",
		arc_cfg_save_as_tip = "Создаёт профиль из текущих настроек.\nЕсли имя занято, скрипт подберёт новое.",
		arc_cfg_delete = "Удалить профиль",
		arc_cfg_delete_tip = "Сразу удаляет выбранный личный профиль.\nТекущие настройки продолжат действовать.\nВстроенные профили удалить нельзя.",
		arc_cfg_reset = "Сбросить на Standard",
		arc_cfg_reset_tip = "Сразу применяет Standard.\nВаши клавиши и сохранённые профили останутся.",
		arc_cfg_status_lbl = "Готово",
		arc_cfg_code = "Код профиля (AWP2/AWP1)",
		arc_cfg_code_tip = "Вставьте сюда код AWP2 или AWP1 для импорта.\nПосле экспорта скопируйте код из этого поля.",
		arc_cfg_export = "Экспорт кода",
		arc_cfg_export_tip = "Создаёт код AWP2 для героя и клона со всеми\nвосемью списками. Скопируйте текст из поля.\nНазначенные клавиши в код не входят.",
		arc_cfg_import = "Импорт кода",
		arc_cfg_import_tip = "Проверяет код и сразу применяет настройки.\nЛичный профиль сохранится как новый.\nВстроенные профили защищены. При импорте\nAWP1 текущие списки останутся на месте.",
		arc_cfg_st_loaded = "Загружен: %s",
		arc_cfg_st_saved = "Сохранен: %s",
		arc_cfg_st_deleted = "Удален: %s",
		arc_cfg_st_protected = "Встроенный пресет защищен от перезаписи",
		arc_cfg_st_bad_name = "Введите корректное имя профиля",
		arc_cfg_st_exported = "Экспортирован (%d симв.)",
		arc_cfg_st_imported = "Импортирован: %s",
		arc_cfg_st_bad_code = "Неверный или поврежденный код профиля",
		arc_cfg_st_write_fail = "Не удалось записать изменения профиля",
		arc_cfg_st_partial = "Импорт (списки сохранены): %s",
		arc_cfg_st_renamed = "Импортирован как копия: %s",
		arc_hud_no_mana = "МАЛО МАНЫ",
		arc_hud_mode_farm_paused = "ФАРМ ПАУЗА",
		arc_hud_sec_int_fmt = "%dс",
		arc_kb_more = "еще %d",
		arc_dump_fail = "Ошибка записи debug-лога",
		arc_hud_clone_title = "КЛОН",
		arc_hud_sec_fmt = "%.1fс",
		arc_hud_mode_farm_on = "ФАРМ ВКЛ",
		arc_hud_mode_farm_off = "ФАРМ ВЫКЛ",
		arc_hud_mode_escort = "ЭСКОРТ",
		arc_hud_panel_idle = "Бездействие",
		arc_hud_panel_farm = "Фарм",
		arc_hud_panel_combo = "Комбо",
		arc_hud_panel_retreat = "Отход",
		arc_hud_panel_push = "Пуш",
		arc_hud_panel_split = "Сплитпуш",
		arc_hud_panel_absent = "Нет клона",
		arc_hud_farm_on = "Фарм вкл",
		arc_hud_farm_off = "Фарм выкл",
		arc_gear_farm_key = "Настройки клавиши фарма",
		arc_farm_reset_on_death = "Сбрасывать после смерти клона",
		arc_farm_reset_on_death_tip = "Автоматически выключает автофарм после смерти\nили исчезновения клона, чтобы следующий не убегал.",
		arc_clone_above_timer = "Режим и таймер над клоном",
		arc_clone_above_timer_tip = "Показывает компактную плашку со статусом и\nтаймером жизни над клоном в любом режиме.",
		arc_hud_fd_auto = "Авто",
		arc_hud_fd_top = "Верх",
		arc_hud_fd_mid = "Центр",
		arc_hud_fd_bot = "Низ",
		arc_hud_fd_jgl = "Лес",
		arc_hud_fd_off = "ВЫКЛ",
		arc_hud_st_dead = "НЕТ КЛОНА",
		arc_hud_st_idle = "ОЖИДАНИЕ",
		arc_hud_st_combo = "КОМБО",
		arc_hud_st_farm = "АВТОФАРМ",
		arc_hud_st_dfield = "2X КУПОЛ",
		arc_vis_ring_fx = "Эффект радиуса",
		arc_vis_ring_fx_tip = "Общий стиль колец. В тумане войны кольцо\nруны тускнеет и сохраняет свой рисунок.\nВыделение подчёркивает четыре дуги.\nУ Перелива по контуру движется блик.",
		arc_rfx_def = "По умолчанию",
		arc_rfx_thin = "Тонкая линия",
		arc_rfx_glow = "Свечение",
		arc_rfx_dash = "Пунктир",
		arc_rfx_dbl = "Двойное",
		arc_rfx_part = "Выделение",
		arc_gear_vis_spark = "Настройки спарков",
		arc_gear_vis_field = "Настройки купола",
		arc_gear_vis_rune = "Подсказки для рун",
		arc_gear_vis_target = "Настройки индикатора цели",
		arc_vis_spark_fx = "Эффект радиуса",
		arc_vis_field_fx = "Эффект радиуса",
		arc_vis_rune_fx = "Эффект радиуса",
		arc_vis_target_fx = "Эффект радиуса",
		arc_vis_fx_ov_tip = "По умолчанию действует общий стиль.\nЗатухание приглушает одну сторону кольца.\nПыль добавляет мелкие точки по краю.\nТуман даёт мягкий ореол.",
		arc_vis_spark_timer = "Показывать таймер",
		arc_vis_spark_timer_tip = "До активации спарка видны десятые доли секунды.\nЗатем идёт отсчёт в целых секундах\nдо исчезновения спарка.",
		arc_vis_field_timer = "Показывать таймер",
		arc_vis_field_timer_tip = "В центре купола видно, сколько секунд осталось.\nЕсли хватает таймера Umbrella, этот можно\nвыключить и оставить кольцо.",
		arc_vis_rune_line = "Линия притяжки",
		arc_vis_rune_line_tip = "Соединяет место для купола с видимой руной,\nесли её можно притянуть.",
		arc_vis_rune_icon = "Метка Magnetic Field",
		arc_vis_rune_icon_tip = "Метка показывает, где поставить Magnetic Field.\nЧисло на ней показывает секунды до готовности.\nКлик включается в разделе Действия с рунами.",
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
		arc_badge_clone = "КЛОН",
		arc_hint_blink_clone = "Blink в режиме Только клон",
		arc_hint_blink_clone_note = "Герой не прыгает, клик переключает список",
		arc_kb_hdr = "КЛАВИШИ",
		arc_kb_empty = "Нет назначенных клавиш",
		arc_kb_sec_arc = "ARC PRO",
		arc_kb_sec_umb = "UMBRELLA",
		arc_kb_st_hold = "ЗАЖАТ",
		arc_kb_st_on = "ВКЛ",
		arc_kb_u_aggro = "Агр крипов",
		arc_kb_u_deaggro = "Деагр крипов",
		arc_kb_u_block = "Блок крипов",
		arc_kb_u_lasthit = "Ластхит хелпер",
		arc_kb_u_stack = "Авто-стак",
		arc_kb_u_dodger = "Панель доджера",
		arc_kb_u_ks = "Панель Килл-стилера",
		arc_kb_u_smoke = "Быстрый смок",
		arc_kb_u_blink = "Спам блинка",
		arc_kb_u_ill_j = "Иллюзии в лес",
		arc_kb_u_ill_l = "Иллюзии на лайн",
		arc_kb_u_abuse = "Абуз купола",
		arc_rune_power = "РУНА СИЛЫ",
		arc_rune_water = "РУНА ВОДЫ",
		arc_rune_bounty = "БОГАТСТВО",
		arc_dump_saved = "Debug-лог сохранен",
		arc_dump_empty = "Буфер лога пуст",
		arc_upd_mode = "Режим",
		arc_upd_mode_tip = "В режиме Авто скрипт сам ставит обновления\nи перезапускается в меню. Можно включить\nзапрос перед установкой или проверять\nобновления только вручную.",
		arc_upd_m_ask = "Спрашивать",
		arc_upd_m_auto = "Авто",
		arc_upd_m_off = "Выкл",
		arc_upd_status_lbl = "v1.0.0",
		arc_upd_check = "Проверить / Обновить",
		arc_upd_check_tip = "Проверьте, вышла ли новая версия Arc Pro.\nПеред установкой можно посмотреть изменения.",
		arc_upd_changelog = "Что нового",
		arc_upd_changelog_tip = "Изменения в установленной версии Arc Pro.",
		arc_upd_reload = "Перезагрузить скрипты",
		arc_upd_reload_tip = "Сразу перезапускает все скрипты Umbrella,\nчтобы применить обновление даже в матче.",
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
	VERSION = "v1.3.3",
	DUP_GUARD_MIN_VER = { 1, 0, 0 },
	CHANGELOG = {
		ru = {
			"В шестеренку настроек Bloodthorn (для героя и клона отдельно) добавлена опция Давать взорваться в контроле (включена по умолчанию): если враг удерживается в Hex или стане дольше остатка текущего Bloodthorn или Orchid, скрипт не перенакладывает предмет поверх первого, дает ему взорваться и сразу продолжает цепочку без паузы. Вне жесткого контроля (включая обычные корни) безмолвие продлевается без окна.",
		},
		en = {
			"Added a Let Burn Pop in Control option inside the Bloodthorn gear (independently for Hero and Clone, enabled by default): when an enemy is held in Hex or Stun longer than an active Bloodthorn or Orchid debuff, the script avoids refreshing it early so the end damage detonates first, then resumes the chain without pause. Outside hard disable (including roots), silence still chains seamlessly.",
		},
	},
	CHANGELOG_HISTORY = {
		{
			ver = "v1.3.3",
			ru = {
				"В шестеренку настроек Bloodthorn (для героя и клона отдельно) добавлена опция Давать взорваться в контроле (включена по умолчанию): если враг удерживается в Hex или стане дольше остатка текущего Bloodthorn или Orchid, скрипт не перенакладывает предмет поверх первого, дает ему взорваться и сразу продолжает цепочку без паузы. Вне жесткого контроля (включая обычные корни) безмолвие продлевается без окна.",
			},
			en = {
				"Added a Let Burn Pop in Control option inside the Bloodthorn gear (independently for Hero and Clone, enabled by default): when an enemy is held in Hex or Stun longer than an active Bloodthorn or Orchid debuff, the script avoids refreshing it early so the end damage detonates first, then resumes the chain without pause. Outside hard disable (including roots), silence still chains seamlessly.",
			},
		},
		{
			ver = "v1.3.2",
			ru = {
				"Исправлен пинг предметов союзникам через Alt + ЛКМ (и Ctrl + Alt + ЛКМ): удержание Alt больше не расширяет зону клика индикатора на весь слот и не перехватывает нажатие даже поверх самой метки, поэтому предметы вроде Mjollnir или Manta спокойно пингуются без переключения статуса.",
				"Улучшена достройка второго Magnetic Field при нажатии бинда двойного купола после ручной установки первого: второй купол теперь ставится краем прямо под героя (герой сразу оказывается внутри обоих полей без лишней ходьбы), с обходом врагов в радиусе 1100, защитой от наложения купола поверх первого и сохранением узкой линзы у края поля.",
			},
			en = {
				"Fixed pinging inventory items to allies with Alt + LMB (and Ctrl + Alt + LMB): holding Alt no longer expands the badge hitbox to the whole slot and always passes clicks through to Dota 2 even directly over the badge, so items like Mjollnir or Manta can be pinged without toggling.",
				"Improved completing the second Magnetic Field when pressing the double-field bind after placing the first field manually: the second field is now placed with its edge directly under your hero (immediate double-field cover without walking), scanning safe angles to keep enemies outside the overlap, preventing stacked fields, and keeping the thin tangent lens when standing near the rim.",
			},
		},
		{
			ver = "v1.3.1",
			ru = {
				"Устранено окно после Hex и других контролей в онлайн-матчах: цепочка контроля теперь учитывает полный сетевой пинг (входящий и исходящий) и не начинает долгий каст Flux, Magnetic Field или Spark Wraith прямо перед окончанием контроля, если у юнита готов следующий Hex, Bloodthorn, Orchid, Abyssal, Atos или Gleipnir.",
				"Исправлено упреждение Bloodthorn после Hex (включая режим Цепочка и fallback в режимах Добивание/Уклонение/Адаптивный) и работа Orchid при большом наложении. В шестеренку Цепочки контроля добавлен ползунок Запас на пинг (0-250 мс, по умолчанию 60 мс).",
			},
			en = {
				"Eliminated the post-Hex and disable-chain gap in online matches: chain timing now accounts for full round-trip latency (incoming and outgoing) and holds 0.15-0.30 s spell cast points (Flux, Magnetic Field, Spark Wraith, Tempest Double) right before a disable ends when the unit has a ready Hex, Bloodthorn, Orchid, Abyssal, Atos, or Gleipnir to chain.",
				"Fixed Bloodthorn pre-cast timing after Hex (in Chain mode and Lethal/Evasion/Adaptive fallbacks) and Orchid chaining at higher overlap margins. Added an adjustable Early Overlap slider (0-250 ms, default 60 ms) inside the Chain disables gear.",
			},
		},
		{
			ver = "v1.3.0",
			ru = {
				"Расширено сравнение урона с руки и Spark Wraith на всю дистанцию атаки: учитываются окно попаданий по убегающей и хексованной цели, время полета снаряда и физические/универсальные барьеры (без двойного учета времени разворота), с сохранением добиваний, замедления убегающего врага, Ethereal, разоружения и Blade Mail.",
				"На бейдже Blink в инвентаре героя при режиме Только клон теперь отображается подпись КЛОН (DBL на английском) с поясняющей подсказкой при наведении. Слот клона и порядок списков в конфигах не изменены.",
			},
			en = {
				"Expanded Spark Wraith vs right-click DPS evaluation across the full attack range: accounts for the attack window on escaping and hexed targets, projectile flight time, and physical/universal barriers (without double-counting turn time) while preserving lethal finishes, chase slow, Ethereal, disarm, and Blade Mail handling.",
				"The hero's Blink inventory badge now shows DBL (КЛОН in Russian) with a hover hint when set to Clone Only mode. The clone's slot and saved config list order stay unchanged.",
			},
		},
		{
			ver = "v1.2.11",
			ru = {
				"Улучшена защита от Omnislash и Swift Slash: выбор края купола больше не зависит от порядка куполов, учитывается оставшееся время жизни купола и время подхода, а при руте или выключенном удержании герой больше не пропускает собственный Magnetic Field, если стоит снаружи.",
				"Исправлена защита клона рядом с двойным куполом живого героя, устранен лишний расход двойного купола при удержании комбо на неизвестной цели (используются сетевые координаты), а живой клон теперь прикрывает героя и при сайленсе, стане или нехватке маны (автопризыв не расширен).",
				"Отмена фарм-ТП клона синхронизирована с реальным боем: учитываются талант дальности Flux, сбитие Linken, запрет по союзным крипам и готовые боевые предметы клона, с сохранением защиты ручного ТП.",
				"Исправлены привязка нажатий DOWN -> UP на карточке обновлений, подтверждение кликов и проверка popup/Alt на бейджах инвентаря, учет разворота Spark Wraith по TP и BKB, статус BLOCK в телохранителе, выход из зависшего двойного лагеря, подсказка Blink на фарме, разделитель матчей в отладочном буфере и дополнительные трассировки решений.",
			},
			en = {
				"Improved Omnislash and Swift Slash defense: edge selection no longer depends on field iteration order, expiring fields account for walk time, and rooted units or disabled Stay in field no longer skip casting a fresh Magnetic Field when standing outside.",
				"Fixed clone defense outside a living hero's double field, prevented spending double Magnetic Field while holding combo when an ambiguous slash targets the clone (consistent net-origin comparison), and allowed a living clone to cover main when main is silenced, stunned, or low on mana without expanding auto-summon.",
				"Synchronized clone farm-TP cancellation with real combat casting: includes Flux talent range, Linken breaking rules, muted Flux check, and ready clone combat items while preserving manual TP protection.",
				"Fixed update card DOWN -> UP button binding, inventory badge KEY_UP confirmation with popup/Alt checks, Spark Wraith turn-time for TP and BKB thresholds, Blocker BLOCK status updates, stuck double-camp exit, farm Blink tooltip, debug buffer match separator, and extra decision traces.",
			},
		},
		{
			ver = "v1.2.10",
			ru = {
				"Переработана защита от Omnislash и Swift Slash: при недоступности двойного купола Арк ставит одиночный Magnetic Field перпендикулярно прыжкам Juggernaut и автоматически удерживается на его границе (при включенной опции Оставаться в куполе), временно блокируя лишние перемещения, Blink, Pike, Fallen Sky и Flicker.",
				"Приоритет двойного купола сохранен: при наличии живого клона и готовности обоих куполов сначала ставится пара, а ручное управление мейном сохраняет приоритет.",
				"Добавлена страховка куполом клона и новая опция Призыв против Omnislash в настройках призыва (по умолчанию выключена, работает в режиме По правилам): если свой купол героя на перезарядке или не достает, живой клон прикроет героя, либо скрипт опционально призовет клона для спасения.",
				"Уточнено определение цели Omnislash/Swift Slash (по сетевым координатам и m_hTarget), обновлены RU/EN подсказки и добавлено логирование omni_field; пройдено 5139 офлайн-проверок (0 предупреждений), проверка в реальной игре еще требуется.",
			},
			en = {
				"Reworked Omnislash and Swift Slash defense: when double Field is unavailable, Arc places a single Magnetic Field perpendicular to Juggernaut's jumps and automatically holds the safe edge (when Stay in field is enabled), temporarily blocking extra movement, Blink, Pike, Fallen Sky, and Flicker.",
				"Double Magnetic Field priority is preserved: when a clone is alive and both fields are ready, the pair still takes precedence, while manual main hero orders keep priority.",
				"Added clone Magnetic Field backup and a new Summon for Omnislash switch in Summon permissions (off by default, requires Custom mode): when the hero's field is on cooldown or out of range, a living clone can cover the hero, or a new clone can optionally be summoned to save them.",
				"Refined Omnislash/Swift Slash target detection (via net origin and m_hTarget), updated English/Russian tooltips, and added omni_field decision logging; 5139 offline checks passed (0 warnings), live-match verification is still pending.",
			},
		},
		{
			ver = "v1.2.9",
			ru = {
				"Исправлены задержки клона после призыва и потеря цели при отпускании клавиши комбо: клон наследует цель активного комбо (по таймеру продолжения комбо) и сразу вступает в бой после появления.",
				"Устранены конфликты комбо и автофарма: клон не улетает на ТП во время локальной драки, помогает спарком на дистанции при активном фарме, быстрее присоединяется к ближнему бою и не сбрасывает состояние переключателя фарма после комбо клона.",
				"Улучшена обработка появления и кратковременного пропадания клона (защита от ложных сбросов ручного управления, переключения целей и повторных призывов), а поиск клона оптимизирован с учетом кэша и корректной проверки времени последнего применения ульты.",
				"Улучшен предикт Spark Wraith при смене направления движения противника и расстановка двух Spark: второй спарк выносится вперед на точку прихода вместо наложения на первый с проверкой проходимости и защитой от дубликатов.",
				"Унифицировано переключение автофарма с панели клона и по клавише, уточнены подсказки упреждения Spark Wraith на русском и английском языках.",
				"Расширена диагностика появления клона и первого каста (spawn / spawn_cast в логе решений); пройдено 4876 офлайн-проверок (0 предупреждений), проверка в реальном матче еще требуется.",
			},
			en = {
				"Fixed post-summon clone delays and target loss when releasing the hero combo key: the clone inherits the combo target (for the continue-combo duration) and engages immediately upon spawning.",
				"Resolved combo vs. auto-farm conflicts: the clone skips farm TP during local fights, can assist with Spark at range while farming, joins nearby engagements more reliably, and no longer resets farm toggle state after exiting clone combo.",
				"Improved clone spawn and brief disappearance handling (preventing false resets of manual pause, target switch, and duplicate summon attempts) and optimized clone lookup using cached refs and valid cooldown checks.",
				"Improved Spark Wraith prediction after target direction changes and two-Spark placement: the second Spark spreads forward toward the arrival point instead of stacking on the first, with walkability and duplicate-prediction guards.",
				"Unified auto-farm toggling between the hotkey and clone panel click, and refined Spark Wraith lead tooltips in English and Russian.",
				"Expanded clone spawn and first-cast diagnostics (spawn / spawn_cast in Combat Decisions logging); 4876 offline checks passed (0 warnings), live-match verification is still pending.",
			},
		},
		{
			ver = "v1.2.8",
			ru = {
				"Устранение микрофризов в рендере и UI: кэширование валидных Panorama-панелей инвентаря без повторных обходов дерева, кэш виджетов Menu.Find в панели биндов с живым откликом на переключения и удаление World.GetGroundZ из циклов отрисовки и памяти рун.",
				"Снижена нагрузка в частых колбэках и автофарме: добавлены ранние выходы до FFI-вызовов в OnParticleCreate, OnModifierCreate, OnUnitAnimation и OnProjectile, а макро-поиск нейтральных лагерей переведен на локальный NPCs.InRadius вместо полного обхода крипов карты.",
				"Переработан предикт Spark Wraith под радиус 375: убрано принудительное переупреждение, добавлены оптимальный задний запас (покрывает бег до 750-800 MS и прощает торможение/разворот), якорный трекинг прямой с защитой от дрожания модели, сжатие зигзага, смещение на коротких паузах каста (до 0.55с) и более широкий разнос пары герой/клон.",
				"Добавлен опциональный профилировщик пиков OnUpdate/OnDraw ([Arc Pro][PERF], порог 30 мс при включенном логе решений); офлайн-проверка пройдена, живая проверка в матчах еще требуется.",
			},
			en = {
				"Micro-freeze reduction in rendering and UI: cached valid Panorama inventory panels to skip repeated tree traversals, cached resolved Menu.Find widgets in the keybinds panel while honoring live toggles, and removed World.GetGroundZ from draw loops and rune memory updates.",
				"Lower overhead in high-frequency callbacks and autofarm: added early exits before FFI calls in OnParticleCreate, OnModifierCreate, OnUnitAnimation, and OnProjectile, and switched jungle camp macro scanning to local NPCs.InRadius instead of full-map creep scans.",
				"Reworked Spark Wraith prediction for its 375 radius: removed forced over-leading, added optimal back-margin geometry (covering high-MS runs up to 750-800 MS while forgiving stops/turns), anchor-direction straight tracking tolerant of facing jitter, zigzag compression, brief cast-pause bias (up to 0.55s), and wider hero/clone stagger.",
				"Added an opt-in OnUpdate/OnDraw spike profiler ([Arc Pro][PERF], 30 ms threshold when Combat Decisions logging is enabled); offline checks passed, live-match verification is still pending.",
			},
		},
		{
			ver = "v1.2.7",
			ru = {
				"Клавиша автофарма теперь полноценно включает и выключает сплитпуш в режиме Поведение без цели: Автофарм, синхронизируясь с паузой и сразу останавливая текущий фарм или свой авто-ТП клона.",
				"На верхней панели клона до призыва теперь сразу видно состояние автофарма (Фарм вкл / Фарм выкл / Нет клона) с плавным переключением при нажатии клавиши или клике.",
				"В шестеренку клавиши фарма добавлена опция Сбрасывать после смерти клона (выключена по умолчанию), чтобы следующий клон не уходил фармить автоматически.",
				"Добавлена компактная плашка Режим и таймер над клоном (в шестеренке Статус клона, включена по умолчанию): показывает текущий режим и оставшееся время жизни во всех состояниях с красным выделением последних 3 секунд, без Render.Blur.",
			},
			en = {
				"The auto-farm hotkey now properly toggles split-push on and off while Idle Behavior is set to Auto-farm, syncing pause state and immediately stopping active farming or the clone's own farm TP.",
				"The Clone panel now shows pre-spawn auto-farm status (Farm on / Farm off / No clone) with smooth transitions when toggling via hotkey or panel click.",
				"Added an optional Reset on Clone Death toggle inside the Activation Key gear (off by default) so the next clone does not automatically run off to farm.",
				"Added a compact Show Mode and Timer overhead badge above the clone (inside Clone status gear, on by default) showing current mode and remaining lifetime in every state, highlighting the final 3 seconds without Render.Blur.",
			},
		},
		{
			ver = "v1.2.6",
			ru = {
				"Оптимизация FPS и устранение статтеров: убран лишний полноэкранный блюр с маленькой плашки у курсора (с сохранением читаемого фона на прозрачных темах), добавлен двухуровневый кэш замеров текста без массовых сбросов и переиспользование цветов панели клавиш.",
				"Ускорена отрисовка мировых колец и HUD: добавлено отсечение колец за экраном по позиции камеры и ранний выход при невидимом контуре, кэш цветов обводок, а также 10 Гц кэширование проверок Panorama для бейджей инвентаря и кэш подписей панели клона.",
				"Снижена нагрузка в OnUpdate: кэширование имени героя и плоская проверка клавиш без аллокаций на каждый кадр, кэш состава матча и своих иллюзий в update_enemies, троттлинг сканов предметов врагов и саммонов, ускорение макро-выбора фарма и find_double.",
				"Офлайн-проверка пройдена (4653 проверки Lua 5.4, 0 предупреждений статической проверки); замер прироста FPS в реальных матчах Dota 2 еще требуется.",
			},
			en = {
				"FPS and stutter optimization: removed full-screen blur from the small cursor pill (keeping readable alpha on translucent themes), split text measurement caching into static and dynamic tiers to prevent cache-wipe hitches, and cached steady-state keybinds panel colors.",
				"Faster world rings and HUD rendering: added camera-distance frustum culling and Pass-1 early exit for off-screen rings, cached stroke colors and compact visible segment lists, cached Panorama visibility checks at 10 Hz for inventory badges, and cached clone panel route/HP strings.",
				"Lower OnUpdate CPU load: cached hero identity and zero-allocation key polling before the 30 Hz gate, added match roster and friendly illusion caching in update_enemies, throttled enemy item/summon scans, and optimized autofarm macro scoring and find_double.",
				"Offline checks passed (4653 Lua 5.4 checks, 0 static warnings); live-match FPS verification in Dota 2 is still pending.",
			},
		},
		{
			ver = "v1.2.5",
			ru = {
				"Карточка обновлений: включен блюр темы Umbrella (как у Tinker и Invoker) во всех стилях HUD, включая Минимализм, когда в настройках Umbrella активен Menu Blur.",
				"Если блюр в Umbrella отключен, карточка сохраняет непрозрачный фон цвета темы (с темным откатом на светлой теме) и тень в стиле Минимализм.",
			},
			en = {
				"Update card: enabled Umbrella theme blur (matching Tinker and Invoker) across all HUD styles, including Minimal, whenever Umbrella Menu Blur is active.",
				"When Menu Blur is disabled in Umbrella, the card falls back to an opaque theme-colored background (dark fallback on light themes) with a Minimal-style drop shadow.",
			},
		},
		{
			ver = "v1.2.4",
			ru = {
				"Карточка обновлений: убрана прозрачность фона (сохраняется цвет темной темы Umbrella с полной непрозрачностью и темным откатом на светлой теме), добавлена тень в стиле Минимализм и выровнены кнопки как у Tinker.",
				"Улучшен предикт Spark Wraith в бою и по туману войны: добавлены проверки устаревания и неопределенности в тумане, учет коротких пауз/разгона/виляний, уточнение разворота кастера и лог проверки попадания spark_check.",
				"Умный выход из Nethertoxin (Viper): при безопасном запасе HP герой и клон могут добить цель в радиусе тычкой или Spark либо доиграть комбо вместо мгновенного отхода.",
				"Исправлен расчет таймера рун богатства до выхода крипов (учет фактического старта матча). Полная проверка в реальных матчах еще не проводилась.",
			},
			en = {
				"Update card: removed background transparency (keeps dark Umbrella theme RGB at full opacity with dark fallback on light themes), added a drop shadow in Minimal style, and synced button styling with Tinker.",
				"Refined Spark Wraith prediction in combat and Fog of War: added fog-stale/uncertain guards, brief pause/start-run/weave sampling, refined caster turn-time aim check, and spark_check hit/miss diagnostic logging.",
				"Smarter Viper Nethertoxin handling in AoE Danger Escape: with safe HP margin, hero and clone can finish an in-range lethal target with right-click or Spark or hold combo instead of walking out immediately.",
				"Fixed pre-horn Bounty rune cycle timing (now waits for actual match start). Full live-match testing has not been completed yet.",
			},
		},
		{
			ver = "v1.2.3",
			ru = {
				"Приоритет комбо над автофармом: клон не уходит фармить посреди драки, умеет отменять свой авто-ТП ради видимой цели комбо и не срывается обратно при короткой потере цели, сохраняя дальний сплитпуш.",
				"Предикт Spark Wraith: уменьшено переупреждение на остановках и разворотах, учтены остаток рута и время разворота кастера, переработано распределение спарков, ограничен обход крипов, вражеские герои больше не считаются крипами.",
				"Приоритет тычек с руки: вблизи учтены скорость атаки, физ. урон, броня, уклонение и задержка Spark; добавлена защита замаха, добивание с руки, оценка DPS при нулевых порогах и сохранена магия против Ethereal/разоружения.",
				"Двойной Magnetic Field: улучшена оценка угрозы от нескольких ближних атакующих одновременно (включая клонов Meepo) с учетом их суммарного физ. урона и настроек минимального числа врагов.",
				"Стабильность автофарма: устранены метания клона между лесом и линией и добавлена короткая память направления к последнему видимому нейтралу в тумане без блокировки смены маршрута.",
				"Расширена диагностика в логах для Spark Wraith, двойных куполов, приоритета комбо и отмены авто-ТП; обновлены RU/EN подсказки. Полная проверка в реальных матчах еще не проводилась.",
			},
			en = {
				"Combo priority over Auto-Farm: clone stays in fights instead of leaving to farm, can cancel its own auto-farm TP for a visible combo target, and avoids returning on brief target loss while keeping distant split-push.",
				"Spark Wraith prediction: reduced over-leading on stops and sharp turns, factored remaining root and caster turn time, reworked hero/clone Spark spread, capped creep-avoidance offset, and stopped treating enemy heroes as creeps.",
				"Physical attack priority: close-range logic factors attack speed, physical damage, armor, evasion, and Spark delay; added attack windup protection, right-click finishing, zero-threshold DPS evaluation, and kept magic vs Ethereal/disarm.",
				"Double Magnetic Field: improved threat check against multiple simultaneous melee attackers (including Meepo clones) using combined physical damage while keeping minimum enemy count settings.",
				"Auto-Farm stability: reduced ping-ponging between jungle camps and lanes and added short-term direction memory toward the last seen neutral creep in fog without blocking higher-priority route switches.",
				"Expanded debug diagnostics for Spark Wraith, double fields, combo priority, and auto-TP cancel; updated RU/EN tooltips. Full live-match testing has not been completed yet.",
			},
		},
		{
			ver = "v1.2.2",
			ru = {
				"Добавлен режим комбо клона Переключать цель (первый захват у курсора, затем ближайший видимый враг; старые бинды сохранены). Убран дубль Призывать клона - за призыв отвечает значок Tempest Double.",
				"Исправлен преждевременный Spark перед связкой Blink и Hex у героя и клона. Доработан телохранитель и перехват Meat Hook; убраны Hookshot и красные индикаторы траекторий.",
				"Переработаны приоритеты автофарма: ближайшая безопасная волна выше леса, ограничены дальние переходы пешком между линиями, добавлено сопровождение своей волны к башне.",
				"Улучшены ТП, Blink, сброс агро башни, размещение Magnetic Field и использование последних секунд клона. Добавлена попытка одновременного фарма двух лагерей через атаку и Spark.",
				"Исправлена память рун на границе обзора и добавлен подбор безопасной руны по пути без лишней траты Magnetic Field.",
				"Разделены статусы Фарм, Сплитпуш и Пуш на панели клона и у курсора, расширена диагностика автофарма.",
			},
			en = {
				"Added Switch Target clone combo mode (initial lock near cursor, then nearest visible enemy; old binds preserved). Removed duplicate Summon Clone toggle - Tempest Double icon in abilities now controls it.",
				"Fixed premature Spark Wraith before Blink into Hex for both hero and clone. Improved Bodyguard and Meat Hook interception; removed Hookshot and red trajectory markers.",
				"Reworked autofarm priorities: nearest safe lane wave beats jungle, restricted pointless long walks between lanes, and added escorting allied waves to towers.",
				"Improved TP, Blink, tower de-aggro, Magnetic Field placement and late-lifetime clone decisions. Added dual-camp farming attempts using attacks on the near camp and Spark on the far camp.",
				"Fixed rune sighting memory at the fog-of-war edge and added safe on-route rune pickup without unnecessarily spending Magnetic Field.",
				"Separated Farming, Split push and Push statuses on the clone panel and cursor pill, and expanded autofarm diagnostics.",
			},
		},
		{
			ver = "v1.2.1",
			ru = {
				"Полностью обновлён HUD по доработанному дизайну flatixxx: обновлённая панель клона (224x91 px, 224x77 px без клона), шрифты, иконки, размеры предметов, отступы и выравнивание.",
				"Доработаны плавные анимации, раскрытие маршрута фарма (+46 px), динамическое изменение размеров панелей и синхронизация с цветовой темой Umbrella (включая контраст таймеров на светлой теме).",
				"Обновлены индикаторы над клоном (портрет цели в бою, синий значок при фарме и пуше) и плашка возле курсора (режим Иконка и время теперь относится только к ней).",
				"Улучшено отображение перезарядок и зарядов предметов, включая две зелёные точки зарядов Midas (только отображение), и убраны лишние элементы при отсутствии клона.",
				"Исправлен скачок таймера оставшегося времени жизни клона при временной потере данных модификатора и пропуск первого хука Pudge при устаревшем списке противников.",
				"Полная совместимость конфигов, пресетов и ключей меню с v1.2.0 сохранена; уточнены подсказки и добавлена иконка отступа над HP.",
			},
			en = {
				"Updated the HUD with flatixxx's refined design: refreshed clone panel (224x91 px, 224x77 px without clone), fonts, icons, item sizes, spacing and alignment.",
				"Polished smooth animations, farm route drawer (+46 px), dynamic panel sizing and Umbrella theme color sync (including contrast backing for item timers on light themes).",
				"Updated clone world indicators (combat target portrait in fights, blue icon during farm and push) and the cursor info pill (Icon and time now applies only to the cursor pill).",
				"Improved item cooldown and charge display, including two green charge dots for Midas (display only), and removed redundant UI elements when no clone is active.",
				"Fixed clone remaining-lifetime timer jumps when modifier data is briefly missed and fixed missing Pudge's first Meat Hook when the enemy roster cache is stale.",
				"Full config, preset and menu compatibility with v1.2.0 is preserved; refined tooltips and added an icon for the HP-bar offset slider.",
			},
		},
		{
			ver = "v1.2.0",
			ru = {
				"Меню переработано в 4 вкладки (Герой, Клон, Панели и метки, Конфиги) с полностью раздельными настройками героя и клона, кнопкой копирования комбо и миграцией старых профилей.",
				"Переработан двойной купол (режимы Сразу и По угрозе), обновлены профили Legit, Standard и Rage, исправлен порядок Hex и Orchid на общей цели. Старые коды AWP2 сохраняйте для отката.",
				"Новый дизайн панели клона: компактные HP/MP, слоты с правильными пропорциями, раздельные заряды и КД, плавные анимации раскрытия маршрута и полная синхронизация с темой Umbrella.",
				"Обновлены статус над клоном (портрет цели, индикатор фарма и фикс таймера на 24с), плашка у курсора с адаптацией к краям экрана и единая отрисовка 13 стилей колец в тумане.",
				"Доработана панель клавиш (режим удержания Last Hit Helper), убраны боковые уведомления, фильтр условий, устаревший щит отражения и лишние стили; напоминания о рунах богатства выключены по умолчанию.",
				"Отдельная благодарность flatixxx за доработку визуалов и помощь в тестировании обновления.",
			},
			en = {
				"Rebuilt the menu into 4 tabs (Hero, Clone, Panels & Markers, Configs) with fully independent hero and clone settings, combo copy button and automatic migration of older profiles.",
				"Reworked double Magnetic Field (Immediate and On Threat modes), updated Legit, Standard and Rage presets, and fixed Hex/Orchid ordering on a shared target. Keep old AWP2 codes for rollback.",
				"Redesigned the clone panel with compact HP/MP bars, proper item proportions, separated charges and cooldowns, smooth route animations and automatic Umbrella theme sync with light/dark contrast.",
				"Updated clone world status (target portrait, farm badge and 24s lifetime timer fix), smooth edge-aware cursor pill and unified 13-style ring rendering in fog of war.",
				"Improved the hotkeys panel (Last Hit Helper hold mode), removed side toasts, item filter, retired reflection shield and deprecated styles, and disabled Bounty reminders by default.",
				"Special thanks to flatixxx for working on the visuals and helping test this release.",
			},
		},
		{
			ver = "v1.1.1",
			ru = {
				"Исправлена блокировка редактирования всех шести биндов при смене героя и выходе в главное меню. Панель клона и уведомления читают реальные клавиши способностей из Dota 2.",
				"В панель клавиш добавлен опциональный блок игровых способностей. Упрощено меню с расширенным режимом, переработаны настройки BKB, Blink, Manta, Pike, Lotus и единый выбор перехвата угроз.",
				"Убран встроенный Авто-Мидас (теперь за Midas отвечает только Umbrella). Обновлены настройки рун: постоянная память замеченных рун и режим только подсказок.",
				"Исправлено скрытие HUD под меню для панелей, бейджей, уведомлений и таймеров, а также перетаскивание, клики по маршрутам фарма и раздвижение таймеров.",
				"Обновлены стили панелей, добавлены отдельные цвета колец и новые подсказки на русском и английском.",
				"Исправлены иллюзии Манты после исчезновения клона: ложный обход, возврат к старой точке фарма и управление во время комбо героя. Улучшена совместимость старых профилей.",
			},
			en = {
				"Fixed all six keybinds locking after hero switches or returning to the main menu. The clone panel and alerts now read real Dota 2 ability hotkeys.",
				"Added an optional Dota 2 ability keys section to the hotkeys panel. Simplified menu with an advanced mode, reworked BKB, Blink, Manta, Pike and Lotus settings, and unified threat blocking.",
				"Removed built-in Auto Midas (Midas is now managed solely by Umbrella). Reworked rune settings with persistent sighting memory and guides-only mode.",
				"Fixed hiding HUD under the menu for panels, inventory badges, alerts and timers, along with panel dragging, farm route clicks and overlapping timer separation.",
				"Updated panel styles, individual ring colors and tooltips in English and Russian.",
				"Fixed Manta illusions after the clone expires: false detours, returning to old farm spots and orders during hero combos. Improved compatibility with older profiles.",
			},
		},
		{
			ver = "v1.1.0",
			ru = {
				"Настройте призыв клона для разных действий. Для повторного призыва есть отдельный переключатель.",
				"Улучшены цепочки Hex и Bloodthorn, прерывания и выбор предметов героя и клона.",
				"Уточнены двойной купол, прогноз Spark и выбор точки для Gleipnir.",
				"Клон лучше оценивает ТП на фарме. Иллюзии Манты пробуют обойти препятствия и слушаются ручных команд.",
				"Выбирайте способности для перехвата и способ применения Midas. Уточнена совместная работа с Kill Stealer.",
				"Обновлены панели, таймеры, метки и показ рун. Переписаны 219 подсказок на русском и английском.",
			},
			en = {
				"Control when the clone can be summoned. Repeated summons have a separate switch.",
				"Improved Hex and Bloodthorn timing, interrupts and item use across the hero and clone.",
				"Refined double Magnetic Field placement, Spark prediction and Gleipnir targeting.",
				"The clone plans farming teleports more carefully. Manta illusions try detours and respect manual orders.",
				"Choose which spells to intercept and how to handle Midas. Improved coordination with Kill Stealer.",
				"Updated panels, timers, markers and rune guides. Rewrote 219 tooltips in both English and Russian.",
			},
		},
		{
			ver = "v1.0.1",
			ru = {
				"Фикс срыва Bloodthorn и других 0-cp предметов в режиме Рейдж: шифт-очередь бурста больше не отменяется ранним кастом Tempest Double или скиллов до тика сервера",
				"Поведение Bloodthorn в массовой драке теперь по умолчанию совпадает с основным режимом (Сразу ради DPS больше не сбрасывается скрыто в Цепочку при 2+ врагах рядом)",
				"Манекен в Пробе героя больше не засчитывается вторым вражеским героем для режима массовой драки Bloodthorn",
			},
			en = {
				"Fixed Bloodthorn and other 0-cp burst items getting cancelled in Rage mode by early Tempest Double / spell casts before the server tick completes",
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
	HEX_MODS = {
		modifier_sheepstick_debuff = true, modifier_lion_voodoo = true, modifier_shadow_shaman_voodoo = true,
	},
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
			expanded = false,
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
			dft = 1, catg = 0, cdtm = 0,
			cm = 0, og = 50, fo = true, hs = false, hf = true, cc = true,
			rb = true, rl = true, rm = true, rmm = 0, rmc = false, fsm = false, fss = false, tsm = true, ow = false, kd = 78, df = true, ae = true,
			dfa = true, dfe = 2, dfo = 3, dfom = true, dfs = true, fm = 0, fem = 22, fnw = true,
			sp = true, sac = true, ssc = false, spl = 95, sas = true, spt = true, sps = true,
			ssl = true, ssv = 0, ssm = 0, ssd = 0, scs = true, fogm = 1.5,
			bm = 0, btr = true, pm = 0, mm = 0, mmn = true, mif = true, mip = true, bkb = 2, eb = true,
			eu = true, ef = true,
			im = 1, ft = true, fta = true, fto = true, fttop = true, ftmid = true, ftbot = true, fj = true, fa = false, f1 = true, fls = true, fr = true, fsr = true, far = true,
			ai = true, aif = 31, aiha = true, air = 1, aiu = true,
			rp = false, rcc = true, rao = false, rcm = 20, rrs = 15,
			caf = true, car = 1050, mp = 4.0, un = true, ic = false, hfc = false,
		},
		Legit = {
			dft = 0, catg = 0, cdtm = 0,
			cm = 1, og = 125, fo = false, hs = true, hf = true, cc = true,
			rb = true, rl = true, rm = true, rmm = 0, rmc = false, fsm = false, fss = false, tsm = false, ow = false, kd = 80, df = false, ae = false,
			dfa = true, dfe = 3, dfo = 4, dfom = true, dfs = true, fm = 0, fem = 26, fnw = true,
			sp = true, sac = true, ssc = true, spl = 90, sas = true, spt = true, sps = true,
			ssl = true, ssv = 0, ssm = 0, ssd = 0, scs = true, fogm = 1.0,
			bm = 3, btr = false, pm = 1, mm = 1, mmn = false, mif = false, mip = false, bkb = 2, eb = true,
			eu = false, ef = true,
			im = 0, ft = false, fta = true, fto = true, fttop = true, ftmid = true, ftbot = true, fj = true, fa = false, f1 = false, fls = false, fr = true, fsr = true, far = true,
			ai = false, aif = 1, aiha = false, air = 1, aiu = false,
			rp = false, rcc = false, rao = true, rcm = 16, rrs = 15,
			caf = false, car = 900, mp = 5.0, un = true, ic = false, hfc = false,
		},
		Rage = {
			dft = 1, catg = 2, cdtm = 4,
			cm = 2, og = 22, fo = true, hs = false, hf = true, cc = true,
			rb = true, rl = true, rm = true, rmm = 0, rmc = false, fsm = false, fss = false, tsm = true, ow = false, kd = 76, df = true, ae = true,
			dfa = true, dfe = 2, dfo = 2, dfom = true, dfs = true, fm = 0, fem = 16, fnw = true,
			sp = true, sac = true, ssc = false, spl = 98, sas = true, spt = true, sps = true,
			ssl = true, ssv = 0, ssm = 0, ssd = 0, scs = true, fogm = 2.0,
			bm = 1, btr = true, pm = 0, mm = 2, mmn = true, mif = true, mip = true, bkb = 2, eb = true,
			eu = true, ef = true,
			im = 2, ft = true, fta = true, fto = true, fttop = true, ftmid = true, ftbot = true, fj = true, fa = true, f1 = true, fls = true, fr = true, fsr = true, far = true,
			ai = true, aif = 31, aiha = true, air = 3, aiu = true,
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
	local g_util = p_main:Create("arc_group_utility", Enum.GroupSide.Left)
	local g_items = p_main:Create("arc_group_items", Enum.GroupSide.Right)
	local g_field = p_main:Create("arc_group_field", Enum.GroupSide.Right)
	local p_clone = tab:Create("Clone Settings")
	local g_clone = p_clone:Create("arc_clone_group", Enum.GroupSide.Left)
	local g_farm = p_clone:Create("arc_group_farm", Enum.GroupSide.Left)
	local g_clone_items = p_clone:Create("arc_clone_gear", Enum.GroupSide.Right)
	local g_search = p_clone:Create("arc_clone_search", Enum.GroupSide.Right)
	local g_tasks = p_clone:Create("arc_clone_tasks", Enum.GroupSide.Right)

	ui.enable = g_main:Switch("arc_enable", true, "\u{f011}")
	if type(ui.enable.Unsafe) == "function" then ui.enable:Unsafe(true) end
	ui.enable:ToolTip("arc_enable_tip")
	local g_extra = ui.enable:Gear("arc_gear_extra")
	ui.menu_details = g_extra:Switch("arc_menu_details", false, "\u{f1de}")
	ui.menu_details:ToolTip("arc_menu_details_tip")
	ui.manual_pause = g_extra:Slider("arc_manual_pause", 0.0, 20.0, 4.0, "%.1f s")
	ui.manual_pause:Icon("\u{f256}")
	ui.manual_pause:ToolTip("arc_manual_pause_tip")
	ui.debug = g_extra:Switch("arc_debug", false, "\u{f188}")
	ui.debug:ToolTip("arc_debug_tip")
	ui.trace = g_extra:Switch("arc_trace", false, "\u{f120}")
	ui.trace:ToolTip("arc_trace_tip")
	ui.debug_dump = g_extra:Button("arc_debug_dump", function() end)
	ui.debug_dump:Icon("\u{f0c7}")
	ui.debug_dump:ToolTip("arc_debug_dump_tip")
	ui.dump_status = g_extra:Label("arc_dump_empty", "\u{f05a}")
	ui.dump_status:Visible(false)

	ui.combo_key = g_main:Bind("arc_combo_key", Enum.ButtonCode.KEY_NONE, "\u{e1c1}")
	ui.combo_key:ToolTip("arc_combo_key_tip")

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

	ui.abilities_main = g_main:MultiSelect("arc_abilities_main", K.MS_DEFAULTS.am.rows, true)
	ui.abilities_main:DragAllowed(true)
	ui.abilities_main:ToolTip("arc_abilities_main_tip")
	if type(ui.abilities_main.Icon) == "function" then ui.abilities_main:Icon("\u{f890}") end

	ui.td_policy = g_main:Combo("arc_td_policy", { "arc_td_rules", "arc_td_noblock", "arc_td_manual" }, 0)
	ui.td_policy:ToolTip("arc_td_policy_tip")
	if type(ui.td_policy.Image) == "function" then ui.td_policy:Image("panorama/images/spellicons/arc_warden_tempest_double_png.vtex_c") end
	local g_td = ui.td_policy:Gear("arc_td_gear")
	ui.td_field = g_td:Switch("arc_td_field", true)
	ui.td_field:ToolTip("arc_td_field_tip")
	if type(ui.td_field.Image) == "function" then ui.td_field:Image("panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c") end
	ui.td_omni = g_td:Switch("arc_td_omni", false)
	ui.td_omni:ToolTip("arc_td_omni_tip")
	ui.td_save = g_td:Switch("arc_td_save", true, "\u{f0fa}")
	ui.td_save:ToolTip("arc_td_save_tip")
	local restore_layout = (type(db) == "table" or type(db) == "userdata")
		and H.upd_kv_get("mig_layout_v3", "") ~= "1" and type(p_clone.Visible) == "function"
	local function clone_controls(group, target, legacy)
		target.clone_combo_key = group:Bind("arc_clone_combo_key", Enum.ButtonCode.KEY_NONE, "\u{e1c1}")
		target.clone_combo_key:ToolTip("arc_clone_combo_key_tip")

		local g_cc = target.clone_combo_key:Gear("arc_gear_clone_combo")
		target.clone_key_mode = g_cc:Combo("arc_clone_key_mode", { "arc_ckm_hold", "arc_ckm_toggle", "arc_ckm_switch" }, 0)
		target.clone_key_mode:Icon("\u{f205}")
		target.clone_key_mode:ToolTip("arc_clone_key_mode_tip")
		target.clone_spawn_for_combo = g_cc:Switch("arc_clone_spawn_for_combo", true, "\u{f0e7}")
		target.clone_spawn_for_combo:ToolTip("arc_clone_spawn_for_combo_tip")
		if type(target.clone_spawn_for_combo.Image) == "function" then target.clone_spawn_for_combo:Image("panorama/images/spellicons/arc_warden_tempest_double_png.vtex_c") end
		target.td_repeat = g_cc:Switch("arc_td_repeat", false, "\u{f01e}")
		target.td_repeat:ToolTip("arc_td_repeat_tip")
		target.clone_after_combo = g_cc:Slider("arc_clone_after_combo", 0.0, 8.0, 3.0, "%.1f s")
		target.clone_after_combo:Icon("\u{f017}")
		target.clone_after_combo:ToolTip("arc_clone_after_combo_tip")
		target.clone_move_cursor = g_cc:Switch("arc_clone_move_cursor", true, "\u{f245}")
		target.clone_move_cursor:ToolTip("arc_clone_move_cursor_tip")
		if legacy then
			target.clone_auto_fight = g_cc:Switch("arc_clone_auto_fight", true, "\u{f71c}")
			target.clone_auto_fight:ToolTip("arc_clone_auto_fight_tip")
			target.clone_auto_radius = g_cc:Slider("arc_clone_auto_radius", 400, 1600, 1050, "%d")
			target.clone_auto_radius:Icon("\u{f1ce}")
			target.clone_auto_radius:ToolTip("arc_clone_auto_radius_tip")
		else
			if restore_layout then
				ui.prior_auto = {
					clone_auto_fight = g_cc:Switch("arc_clone_auto_fight", true),
					clone_auto_radius = g_cc:Slider("arc_clone_auto_radius", 400, 1600, 1050, "%d")
				}
				ui.prior_auto.clone_auto_fight:Visible(false)
				ui.prior_auto.clone_auto_radius:Visible(false)
			end
			target.clone_copy = g_cc:Button("arc_clone_copy", function() H.seed_double(true) end)
			target.clone_copy:Icon("\u{f0c5}")
			target.clone_copy:ToolTip("arc_clone_copy_tip")
		end
	end
	ui.clone_keys_moved = g_clone:Switch("arc_clone_keys_moved", false)
	ui.clone_keys_moved:Visible(false)
	if not ui.clone_keys_moved:Get() then
		local old = {}
		clone_controls(g_main, old, true)
		old.clone_combo_key:Visible(false)
		old.clone_combo_key:Disabled(true)
		if type(old.clone_combo_key.ShowInBindIsland) == "function" then old.clone_combo_key:ShowInBindIsland(false) end
		ui.old_clone_keys = old
	end
	clone_controls(g_clone, ui, false)
	ui.clone_seeded = g_clone:Switch("arc_clone_seeded", false)
	ui.clone_seeded:Visible(false)
	local specs = K.MS_DEFAULTS
	local function copy_rows(rows, skip)
		local result = {}
		for _, row in ipairs(rows) do
			if row[1] ~= skip then result[#result + 1] = { row[1], row[2], row[3] } end
		end
		return result
	end
	local spells = copy_rows(specs.am.rows, "arc_warden_tempest_double")
	specs.ca = { w = "cd_abilities_main", expanded = true, rows = spells }
	specs.ci = { w = "cd_use_items", expanded = false, rows = copy_rows(specs.it.rows) }
	specs.clp = { w = "cd_linken_pop", expanded = false, rows = copy_rows(specs.lp.rows) }
	ui.double = {}
	ui.double.abilities_main = g_clone:MultiSelect("arc_clone_spells", spells, true)
	ui.double.abilities_main:Icon("\u{f890}")
	ui.double.abilities_main:DragAllowed(true)
	ui.double.abilities_main:ToolTip("arc_clone_spells_tip")
	local d = ui.double
	d.orbwalk = g_clone:Switch("arc_orbwalk", false, "\u{f70c}")
	d.orbwalk:ToolTip("arc_orbwalk_tip")
	local g_kite = d.orbwalk:Gear("arc_gear_orbwalk")
	d.keep_dist = g_kite:Slider("arc_keep_dist", 45, 95, 78, "%d%%")
	d.keep_dist:Icon("\u{f337}")
	d.keep_dist:ToolTip("arc_keep_dist_tip")
	d.aoe_escape = g_kite:Switch("arc_aoe_escape", true, "\u{f3ed}")
	d.aoe_escape:ToolTip("arc_aoe_escape_tip")

	d.target_mode = g_search:Combo("arc_clone_target", { "arc_tm_cursor_lock", "arc_tm_cursor_switch", "arc_tm_nearest", "arc_tm_lowest", "arc_tm_situational" }, 0)
	d.target_mode:Icon("\u{f05b}")
	d.target_mode:ToolTip("arc_clone_target_tip")
	local g_find = d.target_mode:Gear("arc_gear_target")
	d.target_radius = g_find:Slider("arc_target_radius", 200, 1500, 700, "%d")
	d.target_radius:Icon("\u{f1ce}")
	d.target_radius:ToolTip("arc_target_radius_tip")
	ui.clone_auto_fight = g_search:Switch("arc_clone_auto_fight", true, "\u{f71c}")
	ui.clone_auto_fight:ToolTip("arc_clone_auto_fight_tip")
	local g_auto = ui.clone_auto_fight:Gear("arc_clone_search")
	ui.clone_auto_radius = g_auto:Slider("arc_clone_auto_radius", 400, 1600, 1050, "%d")
	ui.clone_auto_radius:Icon("\u{f1ce}")
	ui.clone_auto_radius:ToolTip("arc_clone_auto_radius_tip")
	ui.clone_auto_target = g_search:Combo("arc_clone_auto_target", { "arc_tm_situational", "arc_tm_nearest", "arc_tm_lowest" }, 0)
	ui.clone_auto_target:Icon("\u{f002}")
	ui.clone_auto_target:ToolTip("arc_clone_auto_target_tip")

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
	local g_cc = ui.cc_chain:Gear("arc_gear_cc")
	ui.cc_overlap = g_cc:Slider("arc_cc_overlap", 0, 250, 60, "%d ms")
	ui.cc_overlap:Icon("\u{f017}")
	ui.cc_overlap:ToolTip("arc_cc_overlap_tip")
	ui.respect_bkb = g_tim:Switch("arc_respect_bkb", true, "\u{f132}")
	ui.respect_bkb:ToolTip("arc_respect_bkb_tip")
	ui.respect_lotus = g_tim:Switch("arc_respect_lotus", true, "\u{f2f1}")
	if type(ui.respect_lotus.Image) == "function" then ui.respect_lotus:Image("panorama/images/items/lotus_orb_png.vtex_c") end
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

	ui.orbwalk = g_main:Switch("arc_orbwalk", false, "\u{f70c}")
	ui.orbwalk:ToolTip("arc_orbwalk_tip")
	local g_ow = ui.orbwalk:Gear("arc_gear_orbwalk")
	ui.keep_dist = g_ow:Slider("arc_keep_dist", 45, 95, 78, "%d%%")
	ui.keep_dist:Icon("\u{f337}")
	ui.keep_dist:ToolTip("arc_keep_dist_tip")
	ui.aoe_escape = g_ow:Switch("arc_aoe_escape", true, "\u{f3ed}")
	ui.aoe_escape:ToolTip("arc_aoe_escape_tip")

	local function spark_menu(parent, controls)
		controls.spark_smart = parent:Switch("arc_spark_smart", true, "\u{f0eb}")
		if type(controls.spark_smart.Image) == "function" then controls.spark_smart:Image("panorama/images/spellicons/arc_warden_spark_wraith_png.vtex_c") end
		controls.spark_smart:ToolTip("arc_spark_smart_tip")
		local g_sp = controls.spark_smart:Gear("arc_gear_spark")
		controls.spark_avoid_creeps = g_sp:Switch("arc_spark_avoid_creeps", true, "\u{f05b}")
		controls.spark_avoid_creeps:ToolTip("arc_spark_avoid_creeps_tip")
		controls.spark_strict_creeps = g_sp:Switch("arc_spark_strict_creeps", false, "\u{f05e}")
		controls.spark_strict_creeps:ToolTip("arc_spark_strict_creeps_tip")
		controls.spark_lead = g_sp:Slider("arc_spark_lead", 0, 130, 95, "%d%%")
		controls.spark_lead:Icon("\u{f140}")
		controls.spark_lead:ToolTip("arc_spark_lead_tip")
		controls.spark_anti_strafe = g_sp:Switch("arc_spark_anti_strafe", true, "\u{f074}")
		controls.spark_anti_strafe:ToolTip("arc_spark_anti_strafe_tip")
		controls.spark_traps = g_sp:Switch("arc_spark_traps", true, "\u{f017}")
		controls.spark_traps:ToolTip("arc_spark_traps_tip")
		controls.spark_stagger = g_sp:Switch("arc_spark_stagger", true, "\u{f5fd}")
		controls.spark_stagger:ToolTip("arc_spark_stagger_tip")
		controls.spark_skip_late = g_sp:Switch("arc_spark_skip_late", true, "\u{f0e7}")
		controls.spark_skip_late:ToolTip("arc_spark_skip_late_tip")
		controls.spark_skip_lvl = g_sp:Slider("arc_spark_skip_lvl", 0, 30, 0, "%d")
		controls.spark_skip_lvl:Icon("\u{f102}")
		controls.spark_skip_lvl:ToolTip("arc_spark_skip_lvl_tip")
		controls.spark_skip_min = g_sp:Slider("arc_spark_skip_min", 0, 60, 0, "%d m")
		controls.spark_skip_min:Icon("\u{f017}")
		controls.spark_skip_min:ToolTip("arc_spark_skip_min_tip")
		controls.spark_skip_dist = g_sp:Slider("arc_spark_skip_dist", 0, 900, 0, "%d")
		controls.spark_skip_dist:Icon("\u{f337}")
		controls.spark_skip_dist:ToolTip("arc_spark_skip_dist_tip")
		controls.spark_chase_slow = g_sp:Switch("arc_spark_chase_slow", true, "\u{f70c}")
		controls.spark_chase_slow:ToolTip("arc_spark_chase_slow_tip")
	end
	spark_menu(g_main, ui)
	if (type(db) == "table" or type(db) == "userdata")
		and H.upd_kv_get("mig_spark_menu", "") ~= "1" then
		local prior = {}
		spark_menu(g_field, prior)
		ui.legacy_spark = {
			spark_smart = { prior.spark_smart, true },
			spark_avoid_creeps = { prior.spark_avoid_creeps, true },
			spark_strict_creeps = { prior.spark_strict_creeps, false },
			spark_lead = { prior.spark_lead, 95 },
			spark_anti_strafe = { prior.spark_anti_strafe, true },
			spark_traps = { prior.spark_traps, true },
			spark_stagger = { prior.spark_stagger, true },
			spark_skip_late = { prior.spark_skip_late, true },
			spark_skip_lvl = { prior.spark_skip_lvl, 0 },
			spark_skip_min = { prior.spark_skip_min, 0 },
			spark_skip_dist = { prior.spark_skip_dist, 0 },
			spark_chase_slow = { prior.spark_chase_slow, true },
		}
		for _, pair in pairs(ui.legacy_spark) do pair[1]:Visible(false) end
	end

	ui.dfield_key = g_field:Bind("arc_dfield_key", Enum.ButtonCode.KEY_NONE, "panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c")
	ui.dfield_key:ToolTip("arc_dfield_key_tip")
	ui.dfield_auto = g_field:Switch("arc_dfield_auto", true, "\u{f132}")
	if type(ui.dfield_auto.Image) == "function" then ui.dfield_auto:Image("panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c") end
	ui.dfield_auto:ToolTip("arc_dfield_auto_tip")
	local g_df = ui.dfield_auto:Gear("arc_gear_dfield")
	ui.dfield_trigger = g_field:Combo("arc_dfield_trigger", { "arc_dft_danger", "arc_dft_now" }, 1)
	ui.dfield_trigger:Icon("\u{f0e7}")
	ui.dfield_trigger:ToolTip("arc_dfield_trigger_tip")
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
	ui.dfield_overlap = g_field:Slider("arc_dfield_overlap", 2, 25, 3, "%d")
	ui.dfield_overlap:Icon("\u{f1ce}")
	ui.dfield_overlap:ToolTip("arc_dfield_overlap_tip")
	ui.dfield_omnislash = g_df:Switch("arc_dfield_omnislash", true, "\u{f71c}")
	ui.dfield_omnislash:ToolTip("arc_dfield_omnislash_tip")
	ui.dfield_stay = g_df:Switch("arc_dfield_stay", true, "\u{f3c5}")
	ui.dfield_stay:ToolTip("arc_dfield_stay_tip")
	if type(ui.dfield_stay.Image) == "function" then ui.dfield_stay:Image("panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c") end

	local function item_image(w, name)
		if type(w.Image) == "function" then w:Image("panorama/images/items/" .. name .. "_png.vtex_c") end
	end
	K.lotus_ids = { "item_sheepstick", "item_bloodthorn", "item_orchid", "item_abyssal_blade", "item_nullifier", "item_rod_of_atos", "item_ethereal_blade", "item_dagon_5", "item_diffusal_blade", "item_disperser", "item_harpoon", "item_hurricane_pike", "item_force_staff", "item_cyclone" }
	K.lotus_set = {}
	for _, id in ipairs(K.lotus_ids) do K.lotus_set[id] = true end
	local function make_items(group, panel, copy)
		local spec = copy and K.MS_DEFAULTS.ci or K.MS_DEFAULTS.it
		panel.use_items = group:MultiSelect("arc_use_items", spec.rows, spec.expanded)
		panel.use_items:DragAllowed(true)
		if copy then panel.use_items:ToolTip("arc_clone_items_tip") else panel.use_items:ToolTip("arc_use_items_tip") end
		panel.use_items:Icon("\u{e196}")

		local pop = copy and K.MS_DEFAULTS.clp or K.MS_DEFAULTS.lp
		panel.linken_pop = group:MultiSelect("arc_linken_pop", pop.rows, pop.expanded)
		panel.linken_pop:DragAllowed(true)
		panel.linken_pop:ToolTip("arc_linken_pop_tip")
		item_image(panel.linken_pop, "sphere")

		panel.item_rules_lbl = group:Label("arc_item_rules", "\u{f1de}")
		panel.item_rules_lbl:ToolTip("arc_item_rules_tip")
		local g_ir = panel.item_rules_lbl:Gear("arc_gear_items")
		panel.bkb_settings = g_ir:Label("arc_bkb_settings")
		item_image(panel.bkb_settings, "black_king_bar")
		panel.bkb_settings:ToolTip("arc_bkb_settings_tip")
		local g_bkb = panel.bkb_settings:Gear("arc_gear_bkb")
		panel.bkb_enemies = g_bkb:Slider("arc_bkb_enemies", 0, 5, 2, "%d")
		item_image(panel.bkb_enemies, "black_king_bar")
		panel.bkb_enemies:ToolTip("arc_bkb_enemies_tip")
		panel.bkb_low = g_bkb:Slider("arc_bkb_low", 0, 100, 40, "%d%%")
		item_image(panel.bkb_low, "black_king_bar")
		panel.bkb_low:ToolTip("arc_bkb_low_tip")
		panel.bkb_radius = g_bkb:Slider("arc_bkb_radius", 350, 1400, 760, "%d")
		item_image(panel.bkb_radius, "black_king_bar")
		panel.bkb_radius:ToolTip("arc_bkb_radius_tip")
		panel.blink_settings = g_ir:Label("arc_blink_settings")
		item_image(panel.blink_settings, "blink")
		panel.blink_settings:ToolTip("arc_blink_settings_tip")
		local g_blink = panel.blink_settings:Gear("arc_gear_blink")
		panel.blink_mode = g_blink:Combo("arc_blink_mode", { "arc_bm_safe", "arc_bm_aggr", copy and "arc_bm_range" or "arc_bm_clone", "arc_bm_off" }, 0)
		item_image(panel.blink_mode, "blink")
		if copy then panel.blink_mode:ToolTip("arc_clone_blink_tip") else panel.blink_mode:ToolTip("arc_blink_mode_tip") end
		if not copy then
			panel.blink_td_relay = g_blink:Switch("arc_blink_td_relay", true)
			item_image(panel.blink_td_relay, "blink")
			panel.blink_td_relay:ToolTip("arc_blink_td_relay_tip")
		end
		panel.pike_mode = g_ir:Combo("arc_pike_mode", { "arc_pm_both", "arc_pm_save", "arc_pm_manual" }, 0)
		item_image(panel.pike_mode, "hurricane_pike")
		panel.pike_mode:ToolTip("arc_pike_mode_tip")
		panel.manta_mode = g_ir:Combo("arc_manta_mode", { "arc_mm_auto", "arc_mm_dispel", "arc_mm_off", "arc_mm_disabled" }, 0)
		item_image(panel.manta_mode, "manta")
		panel.manta_mode:ToolTip("arc_manta_mode_tip")
		local g_mt = panel.manta_mode:Gear("arc_gear_manta")
		if not copy then
			panel.manta_main = g_mt:Switch("arc_manta_main", true, "\u{f007}")

			panel.manta_main:ToolTip("arc_manta_main_tip")
		end
		panel.manta_in_field = g_mt:Switch("arc_manta_in_field", true, "\u{f1db}")
		if type(panel.manta_in_field.Image) == "function" then panel.manta_in_field:Image("panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c") end
		panel.manta_in_field:ToolTip("arc_manta_in_field_tip")
		if not copy then
			panel.manta_idle_push = g_mt:Switch("arc_manta_idle_push", true, "\u{f101}")

			panel.manta_idle_push:ToolTip("arc_manta_idle_push_tip")
		end
		panel.sat_low = g_ir:Slider("arc_sat_low", 0, 100, 45, "%d%%")
		item_image(panel.sat_low, "satanic")
		panel.sat_low:ToolTip("arc_sat_low_tip")
		panel.harpoon_min = g_ir:Slider("arc_harpoon_min", 0, 700, 320, "%d")
		item_image(panel.harpoon_min, "harpoon")
		panel.harpoon_min:ToolTip("arc_harpoon_min_tip")
		panel.eblade_sync = g_ir:Switch("arc_eblade_sync", true)
		item_image(panel.eblade_sync, "ethereal_blade")
		panel.eblade_sync:ToolTip("arc_eblade_sync_tip")
		panel.use_neutrals = g_ir:Switch("arc_use_neutrals", true, "\u{f6d5}")
		panel.use_neutrals:ToolTip("arc_use_neutrals_tip")
		panel.cluster_gleipnir = g_ir:Switch("arc_cluster_gleipnir", true)
		item_image(panel.cluster_gleipnir, "gungir")
		panel.cluster_gleipnir:ToolTip("arc_cluster_gleipnir_tip")
		if not copy then
			panel.item_expanded = g_ir:Switch("arc_item_expanded", false)
			panel.item_expanded:ToolTip("arc_item_expanded_tip")
		end
		panel.guard_counter = g_ir:Switch("arc_guard_counter", true)
		panel.guard_counter:ToolTip("arc_guard_counter_tip")
		if type(panel.guard_counter.Image) == "function" then panel.guard_counter:Image("panorama/images/spellicons/antimage_counterspell_png.vtex_c") end
		local reflect_rows = {}
		for i, id in ipairs(K.lotus_ids) do
			reflect_rows[i] = { id, "panorama/images/items/" .. id:sub(6) .. "_png.vtex_c", true }
		end
		panel.lotus_block = g_ir:MultiSelect("arc_lotus_block", reflect_rows, false)
		panel.lotus_block:DragAllowed(false)
		panel.lotus_block:ToolTip("arc_lotus_block_tip")
		item_image(panel.lotus_block, "lotus_orb")

		panel.bt_hex_mode = group:Combo("arc_bt_hex_mode", { "arc_btm_chain", "arc_btm_lethal", "arc_btm_evasion", "arc_btm_adapt", "arc_btm_dps", "arc_btm_manual" }, 0)
		item_image(panel.bt_hex_mode, "bloodthorn")
		panel.bt_hex_mode:ToolTip("arc_bt_hex_mode_tip")
		local g_bt = panel.bt_hex_mode:Gear("arc_gear_bt")
		panel.bt_teamfight = g_bt:Combo("arc_bt_teamfight", { "arc_bttf_same", "arc_bttf_chain", "arc_bttf_save" }, 0)
		panel.bt_teamfight:Icon("\u{f0c0}")
		panel.bt_teamfight:ToolTip("arc_bt_teamfight_tip")
		panel.bt_reserve_hex = g_bt:Switch("arc_bt_reserve_hex", true)
		item_image(panel.bt_reserve_hex, "sheepstick")
		panel.bt_reserve_hex:ToolTip("arc_bt_reserve_hex_tip")
		panel.bt_check_dispel = g_bt:Switch("arc_bt_check_dispel", true, "\u{f0e2}")
		panel.bt_check_dispel:ToolTip("arc_bt_check_dispel_tip")
		panel.bt_extend_sil = g_bt:Switch("arc_bt_extend_sil", true)
		item_image(panel.bt_extend_sil, "orchid")
		panel.bt_extend_sil:ToolTip("arc_bt_extend_sil_tip")
		panel.bt_pop_in_cc = g_bt:Switch("arc_bt_pop_in_cc", true, "\u{f06d}")
		panel.bt_pop_in_cc:ToolTip("arc_bt_pop_in_cc_tip")
		panel.bt_skip_dying = g_bt:Switch("arc_bt_skip_dying", true, "\u{f54c}")
		panel.bt_skip_dying:ToolTip("arc_bt_skip_dying_tip")
		panel.bt_min_gain = g_bt:Slider("arc_bt_min_gain", 0, 500, 120, "%d")
		item_image(panel.bt_min_gain, "bloodthorn")
		panel.bt_min_gain:ToolTip("arc_bt_min_gain_tip")
		return g_ir
	end
	local g_ir = make_items(g_items, ui, false)
	make_items(g_clone_items, ui.double, true)
	for name, control in pairs(ui.double) do ui["cd_" .. name] = control end

	ui.escape_push_key = g_items:Bind("arc_escape_push_key", Enum.ButtonCode.KEY_NONE, "panorama/images/items/hurricane_pike_png.vtex_c")
	ui.escape_push_key:ToolTip("arc_escape_push_key_tip")
	local g_esc = ui.escape_push_key:Gear("arc_gear_escape")
	ui.escape_use_ult = g_esc:Switch("arc_escape_use_ult", true, "\u{f24d}")
	ui.escape_use_ult:ToolTip("arc_escape_use_ult_tip")
	ui.escape_to_fountain = g_esc:Switch("arc_escape_to_fountain", true, "\u{f015}")
	ui.escape_to_fountain:ToolTip("arc_escape_to_fountain_tip")

	local restore_controls = (type(db) == "table" or type(db) == "userdata")
		and H.upd_kv_get("mig_controls_v2", "") ~= "1"
	local function build_routines(g_farm, g_owner, g_util, g_tasks, panel, legacy)
		panel.farm_key = g_farm:Bind("arc_farm_key", Enum.ButtonCode.KEY_NONE, "\u{e1c1}")
		panel.farm_key:ToolTip("arc_farm_key_tip")
		if not legacy then
			local g_fk = panel.farm_key:Gear("arc_gear_farm_key")
			panel.farm_reset_on_death = g_fk:Switch("arc_farm_reset_on_death", false, "\u{f2f9}")
			panel.farm_reset_on_death:ToolTip("arc_farm_reset_on_death_tip")
		end
		panel.idle_mode = g_owner:Combo("arc_idle_mode", { "arc_im_manual", "arc_im_escort", "arc_im_farm" }, 1)
		panel.idle_mode:Icon("\u{f013}")
		panel.idle_mode:ToolTip("arc_idle_mode_tip")
		local g_idl = panel.idle_mode:Gear("arc_gear_idle")
		panel.idle_delay = g_idl:Slider("arc_idle_delay", 1, 15, 3, "%d s")
		panel.idle_delay:Icon("\u{f017}")
		panel.idle_delay:ToolTip("arc_idle_delay_tip")
		panel.escort_camp = g_idl:Switch("arc_escort_camp", false, "\u{f1bb}")
		panel.escort_camp:ToolTip("arc_escort_camp_tip")
		panel.escort_camp_rad = g_idl:Slider("arc_escort_camp_rad", 450, 1100, 750, "%d")
		panel.escort_camp_rad:Icon("\u{f337}")
		panel.escort_camp_rad:ToolTip("arc_escort_camp_rad_tip")
		panel.farm_lane_mode = g_farm:Combo("arc_farm_lane_mode", { "arc_flm_smart", "arc_flm_max", "arc_flm_min", "arc_flm_def" }, 0)
		panel.farm_lane_mode:Icon("\u{f4d7}")
		panel.farm_lane_mode:ToolTip("arc_farm_lane_mode_tip")
		panel.farm_jungle = g_farm:Switch("arc_farm_jungle", true, "\u{f1bb}")
		panel.farm_jungle:ToolTip("arc_farm_jungle_tip")
		local g_jng = panel.farm_jungle:Gear("arc_gear_jungle")
		panel.farm_ancients = g_jng:Switch("arc_farm_ancients", false, "\u{f6d5}")
		panel.farm_ancients:ToolTip("arc_farm_ancients_tip")
		panel.farm_tp = g_farm:Switch("arc_farm_tp", true, "\u{f1d8}")
		panel.farm_tp:ToolTip("arc_farm_tp_tip")
		local g_tp = panel.farm_tp:Gear("arc_gear_tp")
		panel.farm_tp_bot_only = g_tp:Switch("arc_farm_tp_bot_only", true, "\u{f54b}")
		panel.farm_tp_bot_only:ToolTip("arc_farm_tp_bot_only_tip")
		panel.farm_tp_auto = g_tp:Switch("arc_farm_tp_auto", true, "\u{f0e8}")
		panel.farm_tp_auto:ToolTip("arc_farm_tp_auto_tip")
		panel.farm_tp_early_own = g_tp:Switch("arc_farm_tp_early_own", true, "\u{f132}")
		panel.farm_tp_early_own:ToolTip("arc_farm_tp_early_own_tip")
		panel.farm_tp_top = g_tp:Switch("arc_farm_tp_top", true, "\u{f062}")
		panel.farm_tp_top:ToolTip("arc_farm_tp_top_tip")
		panel.farm_tp_mid = g_tp:Switch("arc_farm_tp_mid", true, "\u{f061}")
		panel.farm_tp_mid:ToolTip("arc_farm_tp_mid_tip")
		panel.farm_tp_bot = g_tp:Switch("arc_farm_tp_bot", true, "\u{f063}")
		panel.farm_tp_bot:ToolTip("arc_farm_tp_bot_tip")
		panel.farm_tp_min_ttl = g_tp:Slider("arc_farm_tp_min_ttl", 4, 14, 6, "%d s")
		panel.farm_tp_min_ttl:Icon("\u{f017}")
		panel.farm_tp_min_ttl:ToolTip("arc_farm_tp_min_ttl_tip")
		panel.farm_tower_push = g_farm:Switch("arc_farm_tower_push", true, "\u{f447}")
		panel.farm_tower_push:ToolTip("arc_farm_tower_push_tip")
		local g_sg = panel.farm_tower_push:Gear("arc_gear_siege")
		panel.farm_tower_deaggro = g_sg:Switch("arc_farm_tower_deaggro", true, "\u{f3ed}")
		panel.farm_tower_deaggro:ToolTip("arc_farm_tower_deaggro_tip")
		panel.farm_tp_spark = g_sg:Switch("arc_farm_tp_spark", true, "\u{f0eb}")
		panel.farm_tp_spark:ToolTip("arc_farm_tp_spark_tip")
		panel.farm_spark_ranged = g_sg:Switch("arc_farm_spark_ranged", true, "\u{f06d}")
		panel.farm_spark_ranged:ToolTip("arc_farm_spark_ranged_tip")
		panel.farm_retreat_gank = g_farm:Switch("arc_farm_retreat_gank", true, "\u{f70c}")
		panel.farm_retreat_gank:ToolTip("arc_farm_retreat_gank_tip")
		local g_gk = panel.farm_retreat_gank:Gear("arc_gear_gank")
		panel.farm_fight_1v1 = g_gk:Switch("arc_farm_fight_1v1", true, "\u{f71c}")
		panel.farm_fight_1v1:ToolTip("arc_farm_fight_1v1_tip")
		panel.farm_last_stand = g_gk:Switch("arc_farm_last_stand", true, "\u{f54c}")
		panel.farm_last_stand:ToolTip("arc_farm_last_stand_tip")
		panel.farm_usage = g_farm:MultiSelect("arc_farm_usage", K.MS_DEFAULTS.fu.rows, true)
		panel.farm_usage:ToolTip("arc_farm_usage_tip")
		panel.farm_usage:Icon("\u{f890}")
		if legacy or ((type(db) == "table" or type(db) == "userdata") and not restore_layout and H.upd_kv_get("mig_farm_row", "") ~= "1") then
			local spells = {}
			for _, row in ipairs(K.MS_DEFAULTS.fu.rows) do
				if row[1]:sub(1, 5) ~= "item_" then spells[#spells + 1] = row end
			end
			local previous = g_farm:MultiSelect("arc_farm_spells", spells, false)
			previous:Visible(false)
			if legacy then panel.farm_spells = previous else panel.prior_farm_spells = previous end
		end

		panel.save_me_key = g_util:Bind("arc_save_me_key", Enum.ButtonCode.KEY_NONE, "\u{e1c1}")
		panel.save_me_key:ToolTip("arc_save_me_key_tip")
		panel.save_auto = g_util:Switch("arc_save_auto", true, "\u{f3ed}")
		panel.save_auto:ToolTip("arc_save_auto_tip")
		local g_sv = panel.save_auto:Gear("arc_gear_save")
		panel.save_hp_pct = g_sv:Slider("arc_save_hp_pct", 15, 75, 38, "%d%%")
		panel.save_hp_pct:Icon("\u{f004}")
		panel.save_hp_pct:ToolTip("arc_save_hp_pct_tip")
		panel.save_items = g_sv:MultiSelect("arc_save_items", K.MS_DEFAULTS.sv.rows, true)
		panel.save_items:DragAllowed(true)
		panel.save_items:ToolTip("arc_save_items_tip")
		local g_sup = g_util
		if legacy then
			local prior = g_util:Label("arc_clone_support", "\u{f3ed}")
			g_sup = prior:Gear("arc_gear_support")
		end
		panel.auto_linken = g_sup:Switch("arc_auto_linken", true, "\u{f3ed}")
		panel.auto_linken:ToolTip("arc_auto_linken_tip")
		item_image(panel.auto_linken, "sphere")
		local g_lnk = panel.auto_linken:Gear("arc_gear_lnk")
		panel.linken_when = g_lnk:Combo("arc_sup_when", { "arc_sup_either", "arc_sup_combo", "arc_sup_near" }, 0)
		panel.linken_when:ToolTip("arc_sup_when_tip")
		panel.linken_radius = g_lnk:Slider("arc_sup_radius", 400, 2000, 1500, "%d")
		panel.linken_radius:ToolTip("arc_sup_radius_tip")
		panel.auto_solar = g_sup:Switch("arc_auto_solar", true, "\u{f185}")
		panel.auto_solar:ToolTip("arc_auto_solar_tip")
		item_image(panel.auto_solar, "solar_crest")
		local g_sol = panel.auto_solar:Gear("arc_gear_sol")
		panel.solar_when = g_sol:Combo("arc_sup_when", { "arc_sup_either", "arc_sup_combo", "arc_sup_near" }, 0)
		panel.solar_when:ToolTip("arc_sup_when_tip")
		panel.solar_radius = g_sol:Slider("arc_sup_radius", 400, 2000, 1500, "%d")
		panel.solar_radius:ToolTip("arc_sup_radius_tip")
		panel.auto_unsleep = g_sup:Switch("arc_auto_unsleep", true, "\u{f186}")
		if type(panel.auto_unsleep.Image) == "function" then panel.auto_unsleep:Image("panorama/images/spellicons/bane_nightmare_png.vtex_c") end
		panel.auto_unsleep:ToolTip("arc_auto_unsleep_tip")
		local g_wake = panel.auto_unsleep:Gear("arc_gear_wake")
		panel.wake_extra = g_wake:Slider("arc_wake_extra", 0, 260, 260, "%d")
		panel.wake_extra:ToolTip("arc_wake_extra_tip")
		panel.anti_init = g_tasks:Switch("arc_anti_init", true, "\u{f132}")
		panel.anti_init:ToolTip("arc_anti_init_tip")
		if type(panel.anti_init.Image) == "function" then panel.anti_init:Image("panorama/images/spellicons/pudge_meat_hook_png.vtex_c") end
		local g_ai = panel.anti_init:Gear("arc_gear_anti_init")
		K.blocker_ids = { "pudge_meat_hook", "earth_spirit_rolling_boulder", "mirana_arrow", "hoodwink_sharpshooter" }
		panel.ai_spells = g_ai:MultiSelect("arc_ai_spells", {
			{ "pudge_meat_hook", "panorama/images/spellicons/pudge_meat_hook_png.vtex_c", true },
			{ "earth_spirit_rolling_boulder", "panorama/images/spellicons/earth_spirit_rolling_boulder_png.vtex_c", true },
			{ "mirana_arrow", "panorama/images/spellicons/mirana_arrow_png.vtex_c", true },
			{ "hoodwink_sharpshooter", "panorama/images/spellicons/hoodwink_sharpshooter_png.vtex_c", true },
		}, true)
		panel.ai_spells:DragAllowed(false)
		panel.ai_spells:ToolTip("arc_ai_spells_tip")
		panel.ai_spells:Icon("\u{f05b}")
		if legacy and (type(db) == "table" or type(db) == "userdata")
			and H.upd_kv_get("mig_threats_v2", "") ~= "1" then
			local old = {
				hook = g_ai:Switch("arc_ai_hook", true),
				shots = g_ai:Switch("arc_ai_skillshots", true),
				roll = g_ai:Combo("arc_ai_roll", { "arc_air_off", "arc_air_in", "arc_air_out", "arc_air_both" }, 1)
			}
			old.hook:Visible(false)
			old.shots:Visible(false)
			old.roll:Visible(false)
			ui.legacy_threats = old
		end
		panel.ai_hook_allies = g_ai:Switch("arc_ai_hook_allies", true, "\u{f0c0}")
		panel.ai_hook_allies:ToolTip("arc_ai_hook_allies_tip")
		panel.ai_roll = g_ai:Combo("arc_ai_direction", { "arc_air_in", "arc_air_out", "arc_air_both" }, 0)
		panel.ai_roll:Icon("\u{f111}")
		panel.ai_roll:ToolTip("arc_ai_roll_tip")
		if type(panel.ai_roll.Image) == "function" then panel.ai_roll:Image("panorama/images/spellicons/earth_spirit_rolling_boulder_png.vtex_c") end
		panel.ai_use_ult = g_ai:Switch("arc_ai_use_ult", true, "\u{f24d}")
		panel.ai_use_ult:ToolTip("arc_ai_use_ult_tip")
		if type(panel.ai_use_ult.Image) == "function" then panel.ai_use_ult:Image("panorama/images/spellicons/arc_warden_tempest_double_png.vtex_c") end
		panel.td_verified = g_ai:Switch("arc_td_verified", false, "\u{f00c}")
		panel.td_verified:ToolTip("arc_td_verified_tip")
		panel.rune_actions_lbl = g_util:Label("arc_rune_actions", "\u{f3a5}")
		panel.rune_actions_lbl:ToolTip("arc_rune_actions_tip")
		local g_ra = panel.rune_actions_lbl:Gear("arc_rune_actions")
		panel.rune_view_only = g_ra:Switch("arc_rune_view_only", false, "\u{f06e}")
		panel.rune_view_only:ToolTip("arc_rune_view_only_tip")
		panel.rune_pull = g_ra:Switch("arc_rune_pull", false, "\u{f0e7}")
		panel.rune_pull:ToolTip("arc_rune_pull_tip")
		if type(panel.rune_pull.Image) == "function" then panel.rune_pull:Image("panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c") end
		panel.farm_auto_rune = g_ra:Switch("arc_farm_auto_rune", true, "\u{f3a5}")
		panel.farm_auto_rune:ToolTip("arc_farm_auto_rune_tip")
		panel.rune_click_cast = g_ra:Switch("arc_rune_click_cast", true, "\u{f245}")
		panel.rune_click_cast:ToolTip("arc_rune_click_cast_tip")
		panel.before_death = g_tasks:Switch("arc_before_death", true, "\u{f06b}")
		panel.before_death:ToolTip("arc_before_death_tip")
		panel.clone_ks = g_tasks:Switch("arc_clone_ks", true, "\u{f71c}")
		panel.clone_ks:ToolTip("arc_clone_ks_tip")
		item_image(panel.clone_ks, "dagon_5")
		panel.ks_warn = g_tasks:Label("arc_ks_warn", "\u{f05a}")
		panel.ks_warn:ToolTip("arc_ks_warn_tip")
		panel.ks_warn:Visible(false)
		return g_idl
	end
	local g_idl = build_routines(g_farm, g_clone, g_util, g_tasks, ui, false)
	local prior_util = g_util
	if restore_layout then
		local previous = tab:Create("Auto Usage")
		previous:Visible(false)
		local prior_farm = previous:Create("arc_group_farm", Enum.GroupSide.Left)
		prior_util = previous:Create("arc_group_utility", Enum.GroupSide.Right)
		local old = ui.prior_auto or {}
		ui.prior_auto = nil
		old.dfield_overlap = g_df:Slider("arc_dfield_overlap", 2, 25, 3, "%d")
		old.dfield_overlap:Visible(false)
		if type(g_items.Visible) == "function" then
			local old_update = p_main:Create("arc_group_update", Enum.GroupSide.Right)
			old_update:Visible(false)
			old.upd_mode = old_update:Combo("arc_upd_mode", { "arc_upd_m_ask", "arc_upd_m_auto", "arc_upd_m_off" }, 0)
		end
		g_idl = build_routines(prior_farm, prior_farm, prior_util, prior_util, old, true)
		for _, key in ipairs({old.farm_key, old.save_me_key}) do
			key:Disabled(true)
			if type(key.ShowInBindIsland) == "function" then key:ShowInBindIsland(false) end
		end
		ui.prior_layout = old
	end


	local p_vis = tab:Create("Panel Settings")
	local g_hud = p_vis:Create("arc_group_hud", Enum.GroupSide.Left)
	local g_world = p_vis:Create("arc_group_world", Enum.GroupSide.Right)

	ui.ui_style = g_hud:Combo("arc_ui_style", { "arc_st_min", "arc_st_cls", "arc_st_glow" }, 2)
	ui.ui_style:Icon("\u{f53f}")
	ui.ui_style:ToolTip("arc_ui_style_tip")
	ui.hide_under_menu = g_hud:Switch("arc_hide_under_menu", true, "\u{f070}")
	ui.hide_under_menu:ToolTip("arc_hide_under_menu_tip")
	ui.hud_edit = g_hud:Switch("arc_hud_edit", false, "\u{f0b2}")
	ui.hud_edit:ToolTip("arc_hud_edit_tip")
	local g_pos = ui.hud_edit:Gear("arc_hud_place")
	ui.hud_px = g_pos:Slider("arc_hud_px", 0, 100, 2, "%d%%")
	ui.hud_px:ToolTip("arc_hud_x_tip")
	ui.hud_py = g_pos:Slider("arc_hud_py", 0, 100, 42, "%d%%")
	ui.hud_py:ToolTip("arc_hud_y_tip")
	ui.hud_bx = g_pos:Slider("arc_hud_bx", 0, 100, 2, "%d%%")
	ui.hud_bx:ToolTip("arc_hud_x_tip")
	ui.hud_by = g_pos:Slider("arc_hud_by", 0, 100, 56, "%d%%")
	ui.hud_by:ToolTip("arc_hud_y_tip")
	ui.clone_panel = g_hud:Switch("arc_clone_panel", true, "\u{f2d0}")
	if type(ui.clone_panel.Image) == "function" then ui.clone_panel:Image("panorama/images/spellicons/arc_warden_tempest_double_png.vtex_c") end
	ui.clone_panel:ToolTip("arc_clone_panel_tip")
	local g_cp = ui.clone_panel:Gear("arc_gear_cpanel")
	ui.clone_panel_scale = g_cp:Slider("arc_clone_panel_scale", 75, 150, 100, "%d%%")
	ui.clone_panel_scale:Icon("\u{f065}")
	ui.clone_panel_scale:ToolTip("arc_clone_panel_scale_tip")
	ui.cp_vitals = g_cp:Switch("arc_cp_vitals", true, "\u{f21e}")
	ui.cp_vitals:ToolTip("arc_cp_vitals_tip")
	ui.cp_items = g_cp:Switch("arc_cp_items", true, "\u{f466}")
	ui.cp_items:ToolTip("arc_cp_items_tip")
	ui.hud_farm_ctrl = g_hud:Switch("arc_hud_farm_ctrl", false, "\u{f279}")
	ui.hud_farm_ctrl:ToolTip("arc_hud_farm_ctrl_tip")
	ui.kb_panel = g_hud:Switch("arc_kb_panel", true, "\u{f11c}")
	ui.kb_panel:ToolTip("arc_kb_panel_tip")
	local g_kb = ui.kb_panel:Gear("arc_gear_kbpanel")
	ui.kb_only_active = g_kb:Switch("arc_kb_only_active", false, "\u{f06e}")
	ui.kb_only_active:ToolTip("arc_kb_only_active_tip")
	ui.kb_spells = g_kb:Switch("arc_kb_spells", false, "\u{f890}")
	ui.kb_spells:ToolTip("arc_kb_spells_tip")
	ui.kb_umbrella = g_kb:Switch("arc_kb_umbrella", true, "\u{f0e9}")
	ui.kb_umbrella:ToolTip("arc_kb_umbrella_tip")
	ui.kb_scale = g_kb:Slider("arc_kb_scale", 75, 150, 100, "%d%%")
	ui.kb_scale:Icon("\u{f065}")
	ui.kb_scale:ToolTip("arc_kb_scale_tip")
	ui.kb_icons = g_kb:Switch("arc_kb_icons", true, "\u{f03e}")
	ui.kb_icons:ToolTip("arc_kb_icons_tip")
	ui.kb_modes = g_kb:Switch("arc_kb_modes", true, "\u{f11c}")
	ui.kb_modes:ToolTip("arc_kb_modes_tip")
	ui.inv_badges = g_hud:Switch("arc_inv_badges", true, "\u{f552}")
	ui.inv_badges:ToolTip("arc_inv_badges_tip")
	local g_ib = ui.inv_badges:Gear("arc_gear_inv")
	ui.inv_ctrl = g_ib:Switch("arc_inv_ctrl", false, "\u{f11c}")
	ui.inv_ctrl:ToolTip("arc_inv_ctrl_tip")
	ui.hud_ctrl_drag = g_hud:Switch("arc_hud_ctrl_drag", true, "\u{f047}")
	ui.hud_ctrl_drag:ToolTip("arc_hud_ctrl_drag_tip")
	ui.hud_hints = g_hud:Switch("arc_hud_hints", true, "\u{f059}")
	ui.hud_hints:ToolTip("arc_hud_hints_tip")
	local fx_opts = { "arc_rfx_def", "arc_rfx_thin", "arc_rfx_glow", "arc_rfx_dash", "arc_rfx_dbl", "arc_rfx_part", "arc_rfx_native0", "arc_rfx_native1", "arc_rfx_native2", "arc_rfx_native3", "arc_rfx_native4", "arc_rfx_native5", "arc_rfx_native6", "arc_rfx_native7" }
	ui.vis_ring_fx = g_world:Combo("arc_vis_ring_fx", { "arc_rfx_thin", "arc_rfx_glow", "arc_rfx_dash", "arc_rfx_dbl", "arc_rfx_part", "arc_rfx_native0", "arc_rfx_native1", "arc_rfx_native2", "arc_rfx_native3", "arc_rfx_native4", "arc_rfx_native5", "arc_rfx_native6", "arc_rfx_native7" }, 1)
	ui.vis_ring_fx:Icon("\u{f1ce}")
	ui.vis_ring_fx:ToolTip("arc_vis_ring_fx_tip")
	ui.vis_spark = g_world:Switch("arc_vis_spark", true, "\u{f0eb}")
	if type(ui.vis_spark.Image) == "function" then ui.vis_spark:Image("panorama/images/spellicons/arc_warden_spark_wraith_png.vtex_c") end
	ui.vis_spark:ToolTip("arc_vis_spark_tip")
	local g_vsp = ui.vis_spark:Gear("arc_gear_vis_spark")
	ui.vis_spark_radius = g_vsp:Switch("arc_vis_radius", true, "\u{f1ce}")
	ui.vis_spark_radius:ToolTip("arc_vis_radius_tip")
	ui.vis_spark_fx = g_vsp:Combo("arc_vis_spark_fx", fx_opts, 0)
	ui.vis_spark_fx:Icon("\u{f1ce}")
	ui.vis_spark_fx:ToolTip("arc_vis_fx_ov_tip")
	ui.vis_spark_tint = g_vsp:Switch("arc_ring_tint", false, "\u{f53f}")
	ui.vis_spark_tint:ToolTip("arc_ring_tint_tip")
	ui.vis_spark_rgb = g_vsp:ColorPicker("arc_ring_rgb", Color(104, 210, 255, 255))
	if type(ui.vis_spark_rgb.HideAlphaBar) == "function" then ui.vis_spark_rgb:HideAlphaBar(true) end
	ui.vis_spark_rgb:ToolTip("arc_ring_rgb_tip")
	ui.vis_spark_timer = g_vsp:Switch("arc_vis_spark_timer", true, "\u{f017}")
	ui.vis_spark_timer:ToolTip("arc_vis_spark_timer_tip")
	ui.vis_field = g_world:Switch("arc_vis_field", true, "\u{f3ed}")
	if type(ui.vis_field.Image) == "function" then ui.vis_field:Image("panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c") end
	ui.vis_field:ToolTip("arc_vis_field_tip")
	local g_vfl = ui.vis_field:Gear("arc_gear_vis_field")
	ui.vis_field_radius = g_vfl:Switch("arc_vis_radius", true, "\u{f1ce}")
	ui.vis_field_radius:ToolTip("arc_vis_radius_tip")
	ui.vis_field_fx = g_vfl:Combo("arc_vis_field_fx", fx_opts, 0)
	ui.vis_field_fx:Icon("\u{f1ce}")
	ui.vis_field_fx:ToolTip("arc_vis_fx_ov_tip")
	ui.vis_field_tint = g_vfl:Switch("arc_ring_tint", false, "\u{f53f}")
	ui.vis_field_tint:ToolTip("arc_ring_tint_tip")
	ui.vis_field_rgb = g_vfl:ColorPicker("arc_ring_rgb", Color(163, 145, 255, 255))
	if type(ui.vis_field_rgb.HideAlphaBar) == "function" then ui.vis_field_rgb:HideAlphaBar(true) end
	ui.vis_field_rgb:ToolTip("arc_ring_rgb_tip")
	ui.vis_field_timer = g_vfl:Switch("arc_vis_field_timer", true, "\u{f017}")
	ui.vis_field_timer:ToolTip("arc_vis_field_timer_tip")
	ui.vis_target = g_world:Switch("arc_vis_target", true, "\u{f05b}")
	ui.vis_target:ToolTip("arc_vis_target_tip")
	local g_vtg = ui.vis_target:Gear("arc_gear_vis_target")
	ui.vis_target_mark = g_vtg:Combo("arc_target_mark", { "arc_mark_ring", "arc_mark_sight", "arc_mark_arrows", "arc_mark_none" }, 0)
	ui.vis_target_mark:Icon("\u{f05b}")
	ui.vis_target_mark:ToolTip("arc_target_mark_tip")
	ui.vis_target_fx = g_vtg:Combo("arc_vis_target_fx", fx_opts, 0)
	ui.vis_target_fx:Icon("\u{f1ce}")
	ui.vis_target_fx:ToolTip("arc_vis_fx_ov_tip")
	ui.vis_target_lines = g_vtg:Switch("arc_target_lines", true, "\u{f0c1}")
	ui.vis_target_lines:ToolTip("arc_target_lines_tip")
	ui.vis_target_tint = g_vtg:Switch("arc_target_tint", false, "\u{f53f}")
	ui.vis_target_tint:ToolTip("arc_target_tint_tip")
	ui.vis_target_rgb = g_vtg:ColorPicker("arc_target_rgb", Color(255, 190, 85, 255))
	if type(ui.vis_target_rgb.HideAlphaBar) == "function" then ui.vis_target_rgb:HideAlphaBar(true) end
	ui.vis_clone_head = g_world:Switch("arc_vis_clone_head", true, "\u{f05a}")
	if type(ui.vis_clone_head.Image) == "function" then ui.vis_clone_head:Image("panorama/images/spellicons/arc_warden_tempest_double_png.vtex_c") end
	ui.vis_clone_head:ToolTip("arc_vis_clone_head_tip")
	local g_vcl = ui.vis_clone_head:Gear("arc_gear_clone_mark")
	ui.clone_above = g_vcl:Switch("arc_clone_above", true, "\u{f062}")
	ui.clone_above:ToolTip("arc_clone_above_tip")
	ui.clone_lift = g_vcl:Slider("arc_clone_lift", 0, 100, 12, "%d px")
	ui.clone_lift:Icon("\u{f338}")
	ui.clone_lift:ToolTip("arc_clone_lift_tip")
	ui.clone_above_timer = g_vcl:Switch("arc_clone_above_timer", true, "\u{f017}")
	ui.clone_above_timer:ToolTip("arc_clone_above_timer_tip")
	ui.clone_cursor = g_vcl:Switch("arc_clone_cursor", false, "\u{f245}")
	ui.clone_cursor:ToolTip("arc_clone_cursor_tip")
	ui.clone_mini = g_vcl:Switch("arc_clone_mini", false, "\u{f2f2}")
	ui.clone_mini:ToolTip("arc_clone_mini_tip")
	ui.vis_rune_ring = g_world:Switch("arc_vis_rune_ring", true, "\u{f1ce}")
	ui.vis_rune_ring:ToolTip("arc_vis_rune_ring_tip")
	local g_vrn = ui.vis_rune_ring:Gear("arc_gear_vis_rune")
	ui.vis_rune_fx = g_vrn:Combo("arc_vis_rune_fx", fx_opts, 0)
	ui.vis_rune_fx:Icon("\u{f1ce}")
	ui.vis_rune_fx:ToolTip("arc_vis_fx_ov_tip")
	ui.vis_rune_tint = g_vrn:Switch("arc_ring_tint", false, "\u{f53f}")
	ui.vis_rune_tint:ToolTip("arc_ring_tint_tip")
	ui.vis_rune_rgb = g_vrn:ColorPicker("arc_ring_rgb", Color(255, 198, 84, 255))
	if type(ui.vis_rune_rgb.HideAlphaBar) == "function" then ui.vis_rune_rgb:HideAlphaBar(true) end
	ui.vis_rune_rgb:ToolTip("arc_ring_rgb_tip")
	ui.vis_rune_line = g_vrn:Switch("arc_vis_rune_line", true, "\u{f0c1}")
	ui.vis_rune_line:ToolTip("arc_vis_rune_line_tip")
	ui.vis_rune_icon = g_vrn:Switch("arc_vis_rune_icon", true, "\u{f245}")
	ui.vis_rune_icon:ToolTip("arc_vis_rune_icon_tip")
	if restore_controls then
		ui.legacy_controls = {
			bkb_enemies = { g_ir:Slider("arc_bkb_enemies", 0, 5, 2, "%d"), 2 },
			bkb_low = { g_ir:Slider("arc_bkb_low", 0, 100, 40, "%d%%"), 40 },
			bkb_radius = { g_ir:Slider("arc_bkb_radius", 350, 1400, 760, "%d"), 760 },
			blink_mode = { g_ir:Combo("arc_blink_mode", { "arc_bm_safe", "arc_bm_aggr", "arc_bm_clone", "arc_bm_off" }, 0), 0 },
			blink_td_relay = { g_ir:Switch("arc_blink_td_relay", true), true },
			rune_view_only = { g_world:Switch("arc_rune_view_only", false), false },
			rune_pull = { prior_util:Switch("arc_rune_pull", false), false },
			farm_auto_rune = { g_idl:Switch("arc_farm_auto_rune", true), true },
			rune_click_cast = { g_vrn:Switch("arc_rune_click_cast", true), true },
		}
		for _, pair in pairs(ui.legacy_controls) do pair[1]:Visible(false) end
	end
	if type(ui.vis_rune_icon.Image) == "function" then ui.vis_rune_icon:Image("panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c") end
	ui.rune_alt_only = g_vrn:Switch("arc_rune_alt_only", false, "\u{f11c}")
	ui.rune_alt_only:ToolTip("arc_rune_alt_only_tip")
	ui.rune_cutoff_min = g_vrn:Slider("arc_rune_cutoff_min", 0, 60, 20, "%d m")
	ui.rune_cutoff_min:Icon("\u{f017}")
	ui.rune_cutoff_min:ToolTip("arc_rune_cutoff_min_tip")
	ui.vis_rune_remind = g_world:Switch("arc_vis_rune_remind", true, "\u{f017}")
	ui.vis_rune_remind:ToolTip("arc_vis_rune_remind_tip")
	local g_rp = ui.vis_rune_remind:Gear("arc_gear_rune")
	ui.rune_remind_sec = g_rp:Slider("arc_rune_remind_sec", 5, 30, 15, "%d s")
	ui.rune_remind_sec:Icon("\u{f0f3}")
	ui.rune_remind_sec:ToolTip("arc_rune_remind_sec_tip")
	if ui.prior_layout then
		ui.prior_layout.cursor = g_rp:Switch("arc_rune_cursor", true)
		ui.prior_layout.cursor:Visible(false)
	end
	ui.bounty_alert = g_rp:Switch("arc_bounty_alert", false, "\u{f51e}")
	ui.bounty_alert:ToolTip("arc_bounty_alert_tip")

	ui.timer_style = g_world:Combo("arc_timer_style", { "arc_ts_theme", "arc_ts_dark", "arc_ts_min" }, 0)
	ui.timer_style:ToolTip("arc_timer_style_tip")
	ui.timer_style:Icon("\u{f017}")
	ui.timer_stack = g_world:Switch("arc_timer_stack", true)
	ui.timer_stack:ToolTip("arc_timer_stack_tip")
	ui.timer_stack:Icon("\u{f5fd}")
	ui.timer_size = g_world:Slider("arc_timer_size", 10, 18, 12, "%d px")
	ui.timer_size:Icon("\u{f031}")
	ui.timer_size:ToolTip("arc_timer_size_tip")
	ui.timer_alpha = g_world:Slider("arc_timer_alpha", 65, 100, 100, "%d%%")
	ui.timer_alpha:Icon("\u{f042}")
	ui.timer_alpha:ToolTip("arc_timer_alpha_tip")

	local p_cfg = tab:Create("Configs")
	local g_pre = p_cfg:Create("arc_group_presets", Enum.GroupSide.Left)
	local g_shr = p_cfg:Create("arc_group_share", Enum.GroupSide.Right)
	local g_upd = p_cfg:Create("arc_group_update", Enum.GroupSide.Right)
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
	ks_check_at = nil,
	ks_cast_until = 0,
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
		cc_reserve_hex = false,
		cc_reserve_root = false,
		sil_reserve_until = 0,
		sil_reserve_target = nil,
		sil_reserve_seq = 0,
		linken_reserve_until = 0,
		linken_reserve_target = nil,
		linken_reserve_seq = 0,
		flights = {},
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
		last_rune_pull_at = -999,
		rune_pull_spots = {},
		rune_spot_captured = false,
		known_runes = {},
		bounty_spawners = {},
		spawners_scanned_at = -999,
		spawners_scanned_ok = false,
		spawners_tries = 0,
	},
	blocker = {
		roster_at = -999,
		has_any = false,
		has_pudge = false,
		has_es = false,
		has_mirana = false,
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
	ring_steps = {},
	ring_edges = {},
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
	scr_w = 1920,
	scr_h = 1080,
	key_names = nil,
	kb_umb_defs = nil,
	kb_umb_cache = nil,
	kb_umb_probed_at = -999,
	kb_lh_cache = nil,
	kb_lh_probed_at = -999,
	kb_entries = nil,
	kb_entries_at = -999,
	kb_anim = nil,
	rune_spot_hits = {},
	fx_frame = 0,
	fix_w = nil,
	fix_w_lang = nil,
}

local function refresh_disabled()
	local on = ui.enable:Get()
	ui.debug:Disabled(not on)
	ui.trace:Disabled(not on)
	ui.debug_dump:Disabled(not on)
	ui.manual_pause:Disabled(not on)
	ui.combo_key:Disabled(not on)
	ui.combo_key_mode:Disabled(not on)
	local cap_on = on and ui.combo_key_mode:Get() == 1
	ui.capture_ttl:Disabled(not cap_on)
	ui.capture_range:Disabled(not cap_on)
	ui.capture_ttl:Visible(ui.combo_key_mode:Get() == 1)
	ui.capture_range:Visible(ui.combo_key_mode:Get() == 1)
	ui.clone_combo_key:Disabled(not on)
	ui.clone_key_mode:Disabled(not on)
	local can_spawn = on and ui.td_policy:Get() ~= 2
	local toggle = ui.clone_key_mode:Get() == 1
	ui.td_policy:Disabled(not on)
	ui.td_field:Disabled(not can_spawn)
	ui.td_omni:Disabled(not (on and ui.td_policy:Get() == 0 and ui.dfield_omnislash:Get()))
	ui.td_save:Disabled(not can_spawn)
	ui.clone_spawn_for_combo:Disabled(not can_spawn)
	ui.td_repeat:Visible(toggle and ui.clone_spawn_for_combo:Get())
	ui.td_repeat:Disabled(not (toggle and can_spawn and ui.clone_spawn_for_combo:Get()))
	ui.clone_after_combo:Visible(ui.combo_key_mode:Get() == 0)
	ui.clone_after_combo:Disabled(not on or cap_on)
	ui.clone_move_cursor:Disabled(not on or ui.clone_key_mode:Get() == 2)
	ui.clone_auto_fight:Disabled(not on)
	ui.clone_auto_radius:Disabled(not (on and ui.clone_auto_fight:Get()))
	ui.clone_auto_radius:Visible(ui.clone_auto_fight:Get())
	ui.target_mode:Disabled(not on)
	ui.target_radius:Disabled(not on)
	ui.combo_mode:Disabled(not on)
	ui.order_gap:Disabled(not on)
	ui.fast_orders:Disabled(not on)
	ui.humanizer_safe:Disabled(not on)
	ui.hold_first:Disabled(not on)
	ui.cc_chain:Disabled(not on)
	if ui.cc_overlap then ui.cc_overlap:Disabled(not (on and ui.cc_chain:Get())) end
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
	ui.td_spawn_mode:Disabled(not can_spawn)
	ui.orbwalk:Disabled(not on)
	local ow = on and ui.orbwalk:Get()
	ui.keep_dist:Disabled(not ow)
	ui.move_cursor_no_target:Disabled(not on)
	ui.double_first:Disabled(not on)
	ui.aoe_escape:Disabled(not on)
	ui.dfield_key:Disabled(not on)
	ui.dfield_auto:Disabled(not on)
	ui.dfield_trigger:Disabled(not (on and ui.dfield_auto:Get()))
	local by_threat = ui.dfield_auto:Get() and ui.dfield_trigger:Get() == 0
	ui.dfield_enemies:Disabled(not (on and by_threat))
	ui.dfield_enemies:Visible(by_threat)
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
	ui.spark_strict_creeps:Visible(ui.spark_avoid_creeps:Get())
	local late = ui.spark_skip_late:Get()
	ui.spark_skip_lvl:Visible(late)
	ui.spark_skip_min:Visible(late)
	ui.spark_skip_dist:Visible(late)
	ui.spark_chase_slow:Visible(late)
	ui.fog_memory:Disabled(not on)
	local details = ui.menu_details:Get()
	ui.menu_details:Disabled(not on)
	ui.item_expanded:Visible(details)
	ui.item_expanded:Disabled(not on or not details)
	ui.timer_style:Disabled(not on)
	ui.timer_stack:Disabled(not on)
	local function item_state(panel, on)
		panel.use_items:Disabled(not on)
		panel.linken_pop:Disabled(not on)
		panel.item_rules_lbl:Disabled(not on)
		panel.bkb_settings:Disabled(not on)
		panel.blink_settings:Disabled(not on)
		panel.bkb_low:Disabled(not on)
		panel.bkb_radius:Disabled(not on)
		panel.sat_low:Disabled(not on)
		panel.harpoon_min:Disabled(not on)
		local reflect = on and ui.respect_lotus:Get()
		panel.lotus_block:Disabled(not reflect)
		panel.guard_counter:Disabled(not reflect)
		panel.blink_mode:Disabled(not on)
		panel.pike_mode:Disabled(not on)
		panel.manta_mode:Disabled(not on)
		panel.manta_in_field:Disabled(not on)
		panel.bkb_enemies:Disabled(not on)
		panel.eblade_sync:Disabled(not on)
		panel.use_neutrals:Disabled(not on)
		panel.cluster_gleipnir:Disabled(not on)
		panel.bt_hex_mode:Disabled(not on)
		local bt_on = on and panel.bt_hex_mode:Get() ~= 5
		local btm = panel.bt_hex_mode:Get()
		panel.bt_teamfight:Disabled(not bt_on)
		panel.bt_reserve_hex:Disabled(not on)
		panel.bt_check_dispel:Disabled(not bt_on)
		panel.bt_extend_sil:Disabled(not on)
		panel.bt_pop_in_cc:Disabled(not (on and panel.bt_extend_sil:Get()))
		panel.bt_skip_dying:Disabled(not bt_on)
		panel.bt_min_gain:Disabled(not (bt_on and (btm == 2 or btm == 3)))
		panel.bt_min_gain:Visible(btm == 2 or btm == 3)
		panel.bt_teamfight:Visible(btm ~= 5)
		panel.bt_check_dispel:Visible(btm ~= 5)
		panel.bt_skip_dying:Visible(btm ~= 5)
	end
	item_state(ui, on)
	ui.blink_td_relay:Disabled(not (on and ui.blink_mode:Get() < 2))
	ui.manta_main:Disabled(not (on and (ui.manta_mode:Get() == 0 or ui.manta_mode:Get() == 2)))
	ui.manta_idle_push:Disabled(not on)
	item_state(ui.double, on)
	ui.double.abilities_main:Disabled(not on)
	ui.clone_copy:Disabled(not on)
	ui.double.orbwalk:Disabled(not on)
	ui.double.keep_dist:Disabled(not (on and ui.double.orbwalk:Get()))
	ui.double.aoe_escape:Disabled(not on)
	ui.double.target_mode:Disabled(not on)
	ui.double.target_radius:Disabled(not on)
	ui.clone_auto_target:Disabled(not (on and ui.clone_auto_fight:Get()))
	ui.escape_push_key:Disabled(not on)
	ui.escape_use_ult:Disabled(not can_spawn)
	ui.escape_to_fountain:Disabled(not on)
	ui.farm_key:Disabled(not on)
	if ui.farm_reset_on_death then ui.farm_reset_on_death:Disabled(not on) end
	ui.idle_mode:Disabled(not on)
	ui.idle_delay:Disabled(not (on and (ui.idle_mode:Get() == 2 or (ui.idle_mode:Get() == 1 and ui.escort_camp:Get()))))
	local esc_on = on and ui.idle_mode:Get() == 1
	ui.escort_camp:Disabled(not esc_on)
	ui.escort_camp_rad:Disabled(not (esc_on and ui.escort_camp:Get()))
	local escort = ui.idle_mode:Get() == 1
	ui.escort_camp:Visible(escort)
	ui.escort_camp_rad:Visible(escort and ui.escort_camp:Get())
	ui.idle_delay:Visible(ui.idle_mode:Get() == 2 or (escort and ui.escort_camp:Get()))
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
	local lane_auto = ui.farm_tp_auto:Get()
	ui.farm_tp_early_own:Visible(lane_auto)
	ui.farm_tp_top:Visible(not lane_auto)
	ui.farm_tp_mid:Visible(not lane_auto)
	ui.farm_tp_bot:Visible(not lane_auto)
	ui.farm_tower_push:Disabled(not on)
	ui.farm_tower_deaggro:Disabled(not on)
	ui.farm_tp_spark:Disabled(not on)
	ui.farm_fight_1v1:Disabled(not on)
	ui.farm_last_stand:Disabled(not on)
	ui.farm_retreat_gank:Disabled(not on)
	ui.farm_spark_ranged:Disabled(not on)
	ui.rune_actions_lbl:Disabled(not on)
	ui.rune_view_only:Disabled(not on)
	ui.rune_pull:Visible(not ui.rune_view_only:Get())
	ui.farm_auto_rune:Visible(not ui.rune_view_only:Get())
	local rune_actions = on and not ui.rune_view_only:Get()
	ui.farm_auto_rune:Disabled(not rune_actions)
	ui.farm_usage:Disabled(not on)
	ui.save_me_key:Disabled(not on)
	ui.save_auto:Disabled(not on)
	local sv = on and ui.save_auto:Get()
	ui.save_hp_pct:Disabled(not sv)
	ui.save_items:Disabled(not on)
	ui.auto_linken:Disabled(not on)
	ui.auto_solar:Disabled(not on)
	ui.before_death:Disabled(not on)
	ui.auto_unsleep:Disabled(not on)
	ui.linken_when:Disabled(not (on and ui.auto_linken:Get()))
	ui.linken_radius:Disabled(not (on and ui.auto_linken:Get() and ui.linken_when:Get() ~= 1))
	ui.solar_when:Disabled(not (on and ui.auto_solar:Get()))
	ui.solar_radius:Disabled(not (on and ui.auto_solar:Get() and ui.solar_when:Get() ~= 1))
	ui.wake_extra:Disabled(not (on and ui.auto_unsleep:Get()))
	ui.linken_radius:Visible(ui.linken_when:Get() ~= 1)
	ui.solar_radius:Visible(ui.solar_when:Get() ~= 1)
	ui.clone_ks:Disabled(not on)
	if not on or not ui.clone_ks:Get() then ui.ks_warn:Visible(false) end
	state.ks_check_at = nil
	ui.rune_pull:Disabled(not rune_actions)
	ui.rune_click_cast:Disabled(not (rune_actions and ui.vis_rune_icon:Get()))
	local guide_on = on and (ui.vis_rune_icon:Get() or ui.vis_rune_line:Get())
	ui.rune_alt_only:Disabled(not guide_on)
	ui.rune_cutoff_min:Disabled(not guide_on)
	local guide = ui.vis_rune_icon:Get() or ui.vis_rune_line:Get()
	ui.rune_alt_only:Visible(guide)
	ui.rune_cutoff_min:Visible(guide)
	ui.rune_click_cast:Visible(ui.vis_rune_icon:Get() and not ui.rune_view_only:Get())
	local remind = on and ui.vis_rune_remind:Get()
	ui.rune_remind_sec:Disabled(not remind)
	ui.bounty_alert:Disabled(not remind)
	ui.anti_init:Disabled(not on)
	local ai_on = on and ui.anti_init:Get()
	ui.ai_spells:Disabled(not ai_on)
	local hook = ui.ai_spells:Get(K.blocker_ids[1])
	local roll = ui.ai_spells:Get(K.blocker_ids[2])
	local other = ui.ai_spells:Get(K.blocker_ids[3]) or ui.ai_spells:Get(K.blocker_ids[4])
	ui.ai_hook_allies:Visible(hook)
	ui.ai_roll:Visible(roll)
	ui.ai_hook_allies:Disabled(not (ai_on and hook))
	ui.ai_roll:Disabled(not (ai_on and roll))
	local can_block = hook or roll or other
	ui.ai_use_ult:Disabled(not (ai_on and can_block and ui.td_policy:Get() == 0))
	ui.td_verified:Disabled(not (ai_on and can_block and ui.td_policy:Get() == 0 and ui.ai_use_ult:Get()))
	ui.td_verified:Visible(ui.ai_use_ult:Get() and ui.td_policy:Get() == 0 and can_block)
	ui.ui_style:Disabled(not on)
	ui.hide_under_menu:Disabled(not on)
	local can_edit = details and not ui.hide_under_menu:Get()
	if not can_edit and ui.hud_edit:Get() then ui.hud_edit:Set(false) end
	ui.hud_edit:Visible(details)
	ui.hud_edit:Disabled(not on or not can_edit)
	local editing = on and can_edit and ui.hud_edit:Get()
	ui.hud_px:Disabled(not (editing and ui.clone_panel:Get()))
	ui.hud_py:Disabled(not (editing and ui.clone_panel:Get()))
	ui.hud_bx:Disabled(not (editing and ui.kb_panel:Get()))
	ui.hud_by:Disabled(not (editing and ui.kb_panel:Get()))
	ui.timer_size:Disabled(not on)
	ui.timer_alpha:Disabled(not on)
	ui.hud_ctrl_drag:Disabled(not on)
	ui.clone_panel:Disabled(not on)
	ui.clone_panel_scale:Disabled(not (on and ui.clone_panel:Get()))
	ui.cp_vitals:Disabled(not (on and ui.clone_panel:Get()))
	ui.cp_items:Disabled(not (on and ui.clone_panel:Get()))
	ui.hud_hints:Disabled(not (on and (ui.clone_panel:Get() or ui.kb_panel:Get())))
	ui.hud_farm_ctrl:Disabled(not (on and ui.clone_panel:Get()))
	ui.kb_panel:Disabled(not on)
	local kb = on and ui.kb_panel:Get()
	ui.kb_only_active:Disabled(not kb)
	ui.kb_spells:Disabled(not kb)
	ui.kb_umbrella:Disabled(not kb)
	ui.kb_scale:Disabled(not kb)
	ui.kb_icons:Disabled(not kb)
	ui.kb_modes:Disabled(not kb)
	ui.inv_badges:Disabled(not on)
	ui.inv_ctrl:Disabled(not (on and ui.inv_badges:Get()))
	ui.vis_ring_fx:Disabled(not on)
	ui.vis_spark:Disabled(not on)
	local vsp = on and ui.vis_spark:Get()
	ui.vis_spark_radius:Disabled(not vsp)
	ui.vis_spark_fx:Disabled(not (vsp and ui.vis_spark_radius:Get()))
	ui.vis_spark_tint:Disabled(not (vsp and ui.vis_spark_radius:Get()))
	ui.vis_spark_rgb:Visible(ui.vis_spark_tint:Get())
	ui.vis_spark_rgb:Disabled(not (vsp and ui.vis_spark_radius:Get() and ui.vis_spark_tint:Get()))
	ui.vis_spark_timer:Disabled(not vsp)
	ui.vis_field:Disabled(not on)
	local vfl = on and ui.vis_field:Get()
	ui.vis_field_radius:Disabled(not vfl)
	ui.vis_field_fx:Disabled(not (vfl and ui.vis_field_radius:Get()))
	ui.vis_field_tint:Disabled(not (vfl and ui.vis_field_radius:Get()))
	ui.vis_field_rgb:Visible(ui.vis_field_tint:Get())
	ui.vis_field_rgb:Disabled(not (vfl and ui.vis_field_radius:Get() and ui.vis_field_tint:Get()))
	ui.vis_field_timer:Disabled(not vfl)
	ui.vis_rune_ring:Disabled(not on)
	local vrn = on and ui.vis_rune_ring:Get()
	ui.vis_rune_fx:Disabled(not vrn)
	ui.vis_rune_tint:Disabled(not (vrn))
	ui.vis_rune_rgb:Visible(ui.vis_rune_tint:Get())
	ui.vis_rune_rgb:Disabled(not (vrn and ui.vis_rune_tint:Get()))
	ui.vis_rune_line:Disabled(not on)
	ui.vis_rune_icon:Disabled(not on)
	ui.vis_target:Disabled(not on)
	local vt, vc = on and ui.vis_target:Get(), on and ui.vis_clone_head:Get()
	ui.vis_target_mark:Disabled(not vt)
	ui.vis_target_fx:Visible(ui.vis_target_mark:Get() == 0)
	ui.vis_target_fx:Disabled(not (vt and ui.vis_target_mark:Get() == 0))
	ui.vis_target_lines:Disabled(not vt)
	ui.vis_target_tint:Disabled(not vt)
	ui.vis_target_rgb:Visible(ui.vis_target_tint:Get())
	ui.vis_target_rgb:Disabled(not (vt and ui.vis_target_tint:Get()))
	ui.vis_clone_head:Disabled(not on)
	ui.clone_above:Disabled(not vc)
	ui.clone_cursor:Disabled(not vc)
	ui.clone_lift:Visible(ui.clone_above:Get())
	ui.clone_lift:Disabled(not (vc and ui.clone_above:Get()))
	if ui.clone_above_timer then
		ui.clone_above_timer:Visible(ui.clone_above:Get())
		ui.clone_above_timer:Disabled(not (vc and ui.clone_above:Get()))
	end
	ui.clone_mini:Disabled(not (vc and ui.clone_cursor:Get()))
	ui.vis_rune_remind:Disabled(not on)
	state.binds_hero_sig = nil
end

ui.td_policy:SetCallback(function()
	state.td_window = nil
	refresh_disabled()
end)
ui.clone_spawn_for_combo:SetCallback(refresh_disabled)
ui.ai_use_ult:SetCallback(refresh_disabled)
ui.enable:SetCallback(refresh_disabled)
ui.clone_auto_fight:SetCallback(refresh_disabled)
ui.orbwalk:SetCallback(refresh_disabled)
ui.dfield_auto:SetCallback(refresh_disabled)
ui.dfield_trigger:SetCallback(refresh_disabled)
ui.dfield_omnislash:SetCallback(refresh_disabled)
ui.respect_bm:SetCallback(refresh_disabled)
ui.cc_chain:SetCallback(refresh_disabled)
ui.menu_details:SetCallback(function()
	if H.sync_combat_layout then H.sync_combat_layout() end
	refresh_disabled()
end)
ui.double.orbwalk:SetCallback(refresh_disabled)
ui.double.blink_mode:SetCallback(refresh_disabled)
ui.double.manta_mode:SetCallback(refresh_disabled)
ui.double.bt_hex_mode:SetCallback(refresh_disabled)
ui.double.bt_extend_sil:SetCallback(refresh_disabled)
ui.respect_lotus:SetCallback(refresh_disabled)
ui.item_expanded:SetCallback(function()
	if H.sync_combat_layout then H.sync_combat_layout() end
end)
ui.spark_smart:SetCallback(refresh_disabled)
ui.spark_avoid_creeps:SetCallback(refresh_disabled)
ui.spark_skip_late:SetCallback(refresh_disabled)
ui.farm_jungle:SetCallback(refresh_disabled)
ui.farm_tp:SetCallback(refresh_disabled)
ui.farm_tp_auto:SetCallback(refresh_disabled)
ui.save_auto:SetCallback(refresh_disabled)
ui.auto_linken:SetCallback(refresh_disabled)
ui.linken_when:SetCallback(refresh_disabled)
ui.auto_solar:SetCallback(refresh_disabled)
ui.solar_when:SetCallback(refresh_disabled)
ui.auto_unsleep:SetCallback(refresh_disabled)
ui.rune_click_cast:SetCallback(refresh_disabled)
ui.anti_init:SetCallback(refresh_disabled)
ui.ai_spells:SetCallback(refresh_disabled)
ui.ai_roll:SetCallback(refresh_disabled)
ui.blink_mode:SetCallback(refresh_disabled)
ui.manta_mode:SetCallback(refresh_disabled)
ui.bt_hex_mode:SetCallback(refresh_disabled)
ui.bt_extend_sil:SetCallback(refresh_disabled)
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
ui.vis_spark:SetCallback(refresh_disabled)
ui.vis_field:SetCallback(refresh_disabled)
ui.vis_rune_ring:SetCallback(refresh_disabled)
ui.vis_rune_icon:SetCallback(refresh_disabled)
ui.vis_rune_line:SetCallback(refresh_disabled)
ui.vis_rune_remind:SetCallback(refresh_disabled)
ui.clone_ks:SetCallback(refresh_disabled)
ui.hide_under_menu:SetCallback(refresh_disabled)
ui.hud_edit:SetCallback(refresh_disabled)
ui.rune_view_only:SetCallback(refresh_disabled)
ui.vis_target:SetCallback(refresh_disabled)
ui.vis_field_radius:SetCallback(refresh_disabled)
ui.vis_spark_radius:SetCallback(refresh_disabled)
ui.vis_target_mark:SetCallback(refresh_disabled)
ui.vis_target_tint:SetCallback(refresh_disabled)
ui.vis_spark_tint:SetCallback(refresh_disabled)
ui.vis_field_tint:SetCallback(refresh_disabled)
ui.vis_rune_tint:SetCallback(refresh_disabled)
ui.vis_clone_head:SetCallback(refresh_disabled)
ui.clone_above:SetCallback(refresh_disabled)
ui.clone_cursor:SetCallback(refresh_disabled)
ui.combo_key_mode:SetCallback(function()
	state.capture = nil
	refresh_disabled()
end)
ui.clone_key_mode:SetCallback(function()
	local is_tog = ui.clone_key_mode:Get() == 1
	ui.clone_combo_key:Properties(L("arc_bind_clone_combo_name"), nil, is_tog)
	state.td_window, state.clone_switch, state.clone_switch_press = nil, nil, nil
	if type(ui.clone_combo_key.SetToggled) == "function" then ui.clone_combo_key:SetToggled(false) end
	refresh_disabled()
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
K.LINKEN_POPPERS = {
	{ "item_psychic_headband", 650 },
	{ "item_brick", 600 },
	{ "item_crippling_crossbow", 700 },
}
K.FARM_RECALL_ITEMS = {
	{ "item_sheepstick", 800, false, true, false },
	{ "item_abyssal_blade", 175, true, true, false },
	{ "item_rod_of_atos", 1100, false, true, false },
	{ "item_gungir", 1100, false, false, false },
	{ "item_bloodthorn", 900, false, true, false },
	{ "item_orchid", 900, false, true, false },
	{ "item_nullifier", 900, true, true, false },
	{ "item_ethereal_blade", 800, false, true, true },
	{ "item_dagon_5", 800, false, true, true },
	{ "item_shivas_guard", 840, false, false, true },
	{ "item_diffusal_blade", 600, false, true, false },
	{ "item_disperser", 600, false, true, false },
	{ "item_harpoon", 700, false, true, false },
}
K.CC_CHAIN_ITEMS = {
	{ nm = "item_sheepstick", range = 800, kind = "cc", pierce_bkb = false, check_lotus = true },
	{ nm = "item_abyssal_blade", range = 175, kind = "cc", pierce_bkb = true, check_lotus = true },
	{ nm = "item_rod_of_atos", range = 1100, kind = "cc", pierce_bkb = false, check_lotus = true },
	{ nm = "item_gungir", range = 1100, kind = "cc", pierce_bkb = false, check_lotus = false },
	{ nm = "item_bloodthorn", range = 900, kind = "sil", pierce_bkb = false, check_lotus = true },
	{ nm = "item_orchid", range = 900, kind = "sil", pierce_bkb = false, check_lotus = true },
}
K.ALLIED_BIG_CC_SET = {}
for i = 1, #K.ALLIED_BIG_CC do
	K.ALLIED_BIG_CC_SET[K.ALLIED_BIG_CC[i]] = true
end
K.DANGER_AOE_SET = {}
for i = 1, #K.DANGER_AOE_MODS do
	K.DANGER_AOE_SET[K.DANGER_AOE_MODS[i]] = true
end
K.LANE_SEG_LEN = {}
for lane = 1, 3 do
	local pts = K.LANE_ROUTES[lane]
	local dx1, dy1 = pts[2][1] - pts[1][1], pts[2][2] - pts[1][2]
	local dx2, dy2 = pts[3][1] - pts[2][1], pts[3][2] - pts[2][2]
	local d1 = math.sqrt(dx1 * dx1 + dy1 * dy1)
	local d2 = math.sqrt(dx2 * dx2 + dy2 * dy2)
	K.LANE_SEG_LEN[lane] = { d1, d2, math.max(1, d1 + d2) }
end
K.SUMMON_HEROES = {
	npc_dota_hero_lone_druid = true,
	npc_dota_hero_warlock = true,
	npc_dota_hero_brewmaster = true,
	npc_dota_hero_visage = true,
	npc_dota_hero_beastmaster = true,
	npc_dota_hero_rubick = true,
	npc_dota_hero_morphling = true,
}
K.BIG_CC_HEROES = {
	npc_dota_hero_faceless_void = true,
	npc_dota_hero_enigma = true,
	npc_dota_hero_magnataur = true,
	npc_dota_hero_legion_commander = true,
	npc_dota_hero_mars = true,
	npc_dota_hero_rubick = true,
}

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

function H.dota_time(require_start)
	local gt = (GameRules and GameRules.GetGameTime) and GameRules.GetGameTime() or 0
	local st = (GameRules and GameRules.GetGameStartTime) and GameRules.GetGameStartTime() or 0
	if st and st > 0 then
		return gt - st
	end
	if require_start then return -1 end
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

function H.ping_in()
	if NetChannel and type(NetChannel.GetAvgLatency) == "function"
		and Enum and Enum.Flow and Enum.Flow.FLOW_INCOMING ~= nil
	then
		local p = NetChannel.GetAvgLatency(Enum.Flow.FLOW_INCOMING)
		if type(p) == "number" and p >= 0 and p < 1.0 then
			return p
		end
	end
	return H.ping_out()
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

function H.available_mana(u, now, observed)
	if not u then return 0 end
	local obs = observed or NPC.GetMana(u) or 0
	local idx = Entity.GetIndex(u)
	local rec = state.combat.spent_mp and state.combat.spent_mp[idx] or nil
	if not rec or rec.owner ~= u then return obs end
	local t_now = now or state.last_sim_now or ((GameRules and GameRules.GetGameTime) and GameRules.GetGameTime() or 0)
	local delta = math.max(0, rec.base_mp - obs)
	rec.base_mp = obs
	if delta > 0 and #rec > 1 then
		for i = 1, #rec do
			local m = rec[i]
			if not m.failed and m.ab and Entity.IsAbility(m.ab) then
				local cd = Ability.GetCooldown(m.ab) or 0
				local ch = H.get_charges_typed(m.ab, m.is_item)
				if cd > (m.cd_before or 0) + 0.05 or (m.ch_before and ch and ch < m.ch_before) then
					local paid = math.min(delta, m.left)
					delta = delta - paid
					m.left = m.left - paid
					if delta <= 0 then break end
				end
			end
		end
	end
	local keep, reserved = 0, 0
	for i = 1, #rec do
		local m = rec[i]
		if not m.failed then
			local paid = math.min(delta, m.left)
			delta = delta - paid
			m.left = m.left - paid
			if m.left > 0 and t_now < m.expire then
				keep = keep + 1
				rec[keep] = m
				reserved = reserved + m.left
			end
		end
	end
	for i = keep + 1, #rec do rec[i] = nil end
	if keep == 0 then state.combat.spent_mp[idx] = nil end
	return math.max(0, obs - reserved)
end

function H.reserve_mana(u, cost, now, seq, before)
	if not u or not cost or cost <= 0 then return end
	local idx = Entity.GetIndex(u)
	local cb = state.combat
	if not cb.spent_mp then cb.spent_mp = {} end
	local obs = before or NPC.GetMana(u) or 0
	local rec = cb.spent_mp[idx]
	if rec then
		H.available_mana(u, now, obs)
		rec = cb.spent_mp[idx]
	end
	if not rec or rec.owner ~= u then
		rec = { owner = u, base_mp = obs }
		cb.spent_mp[idx] = rec
	end
	local m = { seq = seq, cost = cost, left = cost, expire = now + 0.35 }
	rec[#rec + 1] = m
	return m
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

function H.get_incoming_dmg(u, horizon_sec, now, confirmed_only)
	if not u or not Entity.IsNPC(u) or not Entity.IsAlive(u) then return 0, 0, 0 end
	local t_now = now or state.last_sim_now or ((GameRules and GameRules.GetGameTime) and GameRules.GetGameTime() or 0)
	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or math.floor(t_now * 30)
	local idx = Entity.GetIndex(u)
	local cache = state.dp_cache
	local c = cache and cache[idx] or nil
	if c and c.tick == tick and c.ent == u and math.abs((c.hz or 0) - horizon_sec) < 0.05 and (not confirmed_only or c.hz == horizon_sec) then
		if confirmed_only then return c.confirmed or 0, c.shots end
		return c.tot, c.phys, c.mag
	end
	local tot, phys, mag, confirmed, shots = 0, 0, 0, 0, nil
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
			local proj_type = dp.attack_types and dp.attack_types.proj or 5
			for i = 1, #pred.attacks do
				local hit = pred.attacks[i]
				local ttd = hit and tonumber(hit.time_to_damage)
				local dmg = hit and tonumber(hit.damage) or 0
				if ttd and ttd > t_now and not hit.is_risk and hit.type == proj_type and hit.attacker then
					shots = shots or {}
					shots[#shots + 1] = hit
				end
				if dmg > 0 and (not ttd or (ttd > t_now and ttd <= lim)) then
					if ttd and not hit.is_risk then confirmed = confirmed + dmg end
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
		cache[idx] = { tick = tick, ent = u, hz = horizon_sec, tot = tot, phys = phys, mag = mag, confirmed = confirmed, shots = shots }
	end
	if confirmed_only then return confirmed, shots end
	return tot, phys, mag
end

function H.is_clone_farm_active()
	if ui.farm_key and ui.farm_key:IsToggled() then return true end
	if ui.idle_mode and ui.idle_mode:Get() == 2 and not (state.hud and state.hud.farm_paused_auto) then
		return true
	end
	return false
end

function H.apply_farm_toggle_state(me, now, want_on)
	local tnow = now or 0
	if ui.idle_mode and ui.idle_mode:Get() == 2 and state.hud then
		state.hud.farm_paused_auto = not want_on
	end
	if ui.farm_key and type(ui.farm_key.SetToggled) == "function" and ui.farm_key:IsToggled() ~= want_on then
		ui.farm_key:SetToggled(want_on)
	end
	state.was_farm_toggled = ui.farm_key and ui.farm_key:IsToggled() == true or false
	local cl = state.clone_ref
	if cl and not (Entity.IsNPC(cl) and Entity.IsAlive(cl)) then cl = nil end
	local fm = state.farm
	if want_on then
		state.clone_manual_until = 0
		if fm then
			fm.idle_since = tnow - 99
			fm.fight_until = 0
			fm.macro_lock_until = 0
			fm.macro_at = -999
			fm.tp_eval_at = -999
		end
		return
	end
	local own_tp = fm and fm.own_tp and fm.own_tp.unit == cl and cl and NPC.HasModifier(cl, "modifier_teleporting")
	local mode = state.clone_mode_str
	local in_farm_act = own_tp or mode == "AUTO FARM" or mode == "SPLIT" or mode == "PUSH" or mode == "RUNE"
	if H.farm_reset_ephemeral then H.farm_reset_ephemeral(true) end
	if cl and in_farm_act and (not state.clone_in_main_combo) and (not state.visual_clone_key) and tnow >= (state.clone_manual_until or 0) then
		local pl = Players.GetLocal()
		if pl then
			Player.PrepareUnitOrders(pl, Enum.UnitOrder.DOTA_UNIT_ORDER_STOP, nil, Vector(0, 0, 0), nil,
				Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, cl, false, false, false,
				ui.fast_orders and ui.fast_orders:Get() == true, "arc_pro", false)
		end
		state.clone_mode_str = "IDLE"
		if fm then fm.idle_since = tnow end
	end
end

function H.on_farm_key_toggled(me, now, new_tog)
	local idle_m = ui.idle_mode and ui.idle_mode:Get() or 1
	local want_on
	if idle_m == 2 then
		local was_active = (state.was_farm_toggled == true) or (not (state.hud and state.hud.farm_paused_auto))
		want_on = not was_active
	else
		want_on = new_tog == true
	end
	H.apply_farm_toggle_state(me, now, want_on)
	return want_on
end

function H.is_clone_combo_active(captured)
	if captured or not ui.clone_combo_key then return false end
	if ui.clone_key_mode and ui.clone_key_mode:Get() == 2 then return state.clone_switch ~= nil end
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
	local base = (Ability and Ability.GetCastRange and Ability.GetCastRange(ab)) or 0
	if base <= 0 then
		base = fallback or 0
	end
	if base <= 0 then return 0 end
	return base + ((NPC and NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(u)) or 0)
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
	if not ult or (Ability.GetLevel(ult) or 0) <= 0 then return nil end
	if CustomEntities and type(CustomEntities.GetTempestDouble) == "function" then
		local td = CustomEntities.GetTempestDouble(ult)
		if td and Entity.IsNPC(td) and Entity.IsAlive(td) and not Entity.IsDormant(td) then
			return td
		end
		local cached = state.clone_ref or (state.clone_missing_at and state.clone_born_ref)
		if cached and Entity.IsNPC(cached) and Entity.IsAlive(cached) and not Entity.IsDormant(cached) then
			return cached
		end
		local now = (GameRules and type(GameRules.GetGameTime) == "function") and GameRules.GetGameTime() or 0
		local since = Ability.SecondsSinceLastUse and Ability.SecondsSinceLastUse(ult)
		local ult_recent = since and since >= 0 and since < 1.5
		local last = state.td_last
		local awaiting = last and not last.seen and last.at and now >= last.at and now - last.at <= 1.5
		if not ult_recent and not awaiting and now >= (state.double_scan_at or 0) and (now - (state.double_scan_at or -99)) < 0.35 then
			return nil
		end
		state.double_scan_at = now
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
	local current = clone == state.clone_born_ref
	if rem > 0 then
		if rem > dur and rem <= 32 then dur = rem end
		if current then
			state.clone_expires_at = now + rem
			state.clone_dur = dur
		end
	elseif current and state.clone_expires_at then
		rem = math.max(0, state.clone_expires_at - now)
	elseif (state.clone_born_at or 0) > 0 or (current and state.clone_born_at) then
		rem = math.max(0, (state.clone_born_at + dur) - now)
	end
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
	if rec and rec.sig == sig and ((res ~= "CAST" and res ~= "ORDER") or (t_now - (rec.at or 0)) < 0.15) then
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
		state.dump_message = "arc_dump_empty"
		ui.dump_status:ForceLocalization(L(state.dump_message))
		ui.dump_status:Visible(true)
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
		"Last R order=" .. (state.td_last and string.format("%.2f %s %s clone_seen=%s", state.td_last.at, state.td_last.tag, state.td_last.detail or "", tostring(state.td_last.seen ~= nil)) or "none"),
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
	state.dump_message = ok and "arc_dump_saved" or "arc_dump_fail"
	ui.dump_status:ForceLocalization(L(state.dump_message))
	ui.dump_status:Visible(true)
end

function H.sync_ks_warn(clk)
	if not ui.ks_warn then return end
	if not (Menu and Menu.Opened and Menu.Opened()) then
		state.ks_check_at = nil
		return
	end
	if state.ks_check_at and clk >= state.ks_check_at and clk - state.ks_check_at < 0.75 then return end
	state.ks_check_at = clk
	local ks = nil
	if ui.enable:Get() and ui.clone_ks:Get() and Menu.Find then
		ks = Menu.Find("General", "Main", "Kill Stealer", "Main", "Main Settings", "Enable")
			or Menu.Find("General", "Main", "Kill Stealer", "Main", "Enable")
			or Menu.Find("General", "Kill Stealer", "Main", "Main", "Enable")
			or Menu.Find("General", "Main", "Kill Stealer", "Settings", "Enable")
	end
	ui.ks_warn:Visible(ks ~= nil and type(ks.Get) == "function" and ks:Get() == true)
end

function H.sync_hero_binds(me, is_arc_known)
	local is_hero
	if is_arc_known ~= nil then
		is_hero = is_arc_known == true
	else
		is_hero = me ~= nil and NPC.GetUnitName(me) == K.HERO_NAME
	end
	local on = ui.enable:Get()
	local show_island = is_hero and on
	local sig = (show_island and 1 or 0) + (on and 2 or 0)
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
			b:Disabled(not on)
		end
	end
end

function H.reset_match_state()
	if R.pending_axes then H.flush_hud_axes(true) end
	if ui.clone_key_mode:Get() == 1 and type(ui.clone_combo_key.SetToggled) == "function" then ui.clone_combo_key:SetToggled(false) end
	state.is_hero_active = false
	state.was_enabled = false
	state.capture_wait_up = false
	state.push_wait_up = false
	state.capture = nil
	state.combo_press_edge = false
	state.was_in_combo = false
	state.was_in_clone_combo = false
	state.was_farm_toggled = nil
	state.was_idle_mode = nil
	state.clone_switch, state.clone_switch_press = nil, nil
	state.clone_toggle_target = nil
	state.td_window, state.td_last, state.td_pending_until = nil, nil, nil
	state.clone_missing_at, state.clone_missing_steps = nil, nil
	state.visual_target, state.visual_main, state.visual_clone = nil, false, false
	state.clone_manual_until = 0
	state.clone_ref = nil
	state.last_double_ref = nil
	state.clone_born_ref = nil
	state.clone_born_at = 0
	state.clone_expires_at = nil
	state.clone_born_idx = 0
	state.clone_prev_idx = 0
	state.clone_dur = 18
	state.clone_mode_str = "IDLE"
	state.last_sim_tick = nil
	state.last_sim_now = nil
	state.last_game_time = nil
	state.binds_hero_sig = nil
	state.local_hero_ref = nil
	state.local_hero_is_arc = false
	state.double_scan_at = -99
	state.roster = nil
	state.my_illusions = nil
	state.my_illusions_tick = nil
	state.summon_scan_at = -99
	state.enemy_seen = nil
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
	state.slash_present, state.slash_lock = false, nil
	state.enemy_tps = {}
	state.last_user_input_at = -99
	state.ks_cast_until, state.ks_cast_owner = 0, nil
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
	if state.hud then
		state.hud.kb_rect = nil
		state.hud.cpanel_rect = nil
	R.hud_cursor, R.clone_motion, state.hud.route_shield = nil, nil, nil
	R.hud_ratios = nil
	R.kb_motion, R.hint_motion, R.clone_layout = nil, nil, nil
		R.inv_press = nil
		R.inv_swallow_up = false
		state.hud.cpanel_farm_rect = nil
		state.hud.cpanel_fd_tog_rect = nil
		state.hud.cpanel_fd_rect = nil
		state.hud.cpanel_fd_btns = {}
		state.hud.cpanel_btn_down = false
		state.hud.cpanel_drag = nil
		state.hud.kb_drag = nil
	state.hud.menu_lmb, state.hud.menu_press = nil, nil
		state.hud.cpanel_x_percent, state.hud.cpanel_y_percent = nil, nil
		state.hud.kb_x_percent, state.hud.kb_y_percent = nil, nil
		state.hud.farm_paused_auto = false
	end
	if state.trace then
		state.trace.last = {}
		state.trace.spark_checks = nil
	end
	if state.dbg then
		local d = state.dbg
		if (d.count or 0) > 0 and d.buf and d.buf[d.head or 0] ~= "========== NEW MATCH ==========" then
			H.dbg_push("========== NEW MATCH ==========")
		end
		d.last_msg = nil
		d.last_at = 0
	end
	if state.farm then
		H.farm_reset_ephemeral(false)
	end
	if state.util then
		state.util.last_rune_pull_at = -999
		state.util.rune_pull_spots = {}
		state.util.rune_spot_captured = false
		state.util.known_runes = {}
		state.util.bounty_spawners = {}
		state.util.spawners_scanned_at = -999
		state.util.spawners_scanned_ok = false
		state.util.spawners_tries = 0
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
	R.lower_hud_panel = nil
	R.lower_hud_vis = nil
	R.lower_hud_vis_at = -999
	R.inv_rects_at = -999
	R.inv_rects_w = 0
	R.inv_rects_h = 0
	R.inv_badge_cache = nil
	R.kb_umb_refs = nil
	R.kb_umb_cache = nil
	R.kb_umb_probed_at = -999
	R.clone_items, R.timer_boxes, R.spark_ids = nil, nil, nil
	R.ring_world, R.kb_visible = nil, nil
	R.spell_keys, R.kb_entries, R.kb_spell_hero = nil, nil, nil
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
	cb.cc_reserve_hex, cb.cc_reserve_root = false, false
	cb.sil_reserve_until = 0
	cb.sil_reserve_target = nil
	cb.sil_reserve_orchid = false
	cb.sil_reserve_seq = 0
	cb.linken_reserve_until = 0
	cb.linken_reserve_target = nil
	cb.linken_reserve_seq = 0
	cb.flights = {}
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
	cb.dfield.pair_sent_at = -999
	cb.dfield.wait_since = nil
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
	R.tsz_dyn = nil
	R.tsz_dyn_count = 0
	R.kb_colors = nil
	R.inv_lbl_cache = nil
	R.lower_hud_vis = nil
	R.lower_hud_vis_at = nil
	R.cam_pos = nil
	H.sync_hero_binds(nil)
end

function H.ensure_render()
	if not R.font_b then
		R.font_b = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.BOLD)
		R.font_n = Render.LoadFont("Inter", Enum.FontCreate.FONTFLAG_ANTIALIAS, Enum.FontWeight.NORMAL)
	end
end

function H.img(path)
	if not path then return nil end
	local h = R.imgs[path]
	if h ~= nil then return h end
	if R.img_retry and R.img_retry[path] and R.img_retry[path] > os.clock() then return nil end
	h = Render.LoadImage(path)
	if not h or h < 0 then
		R.img_retry = R.img_retry or {}
		R.img_retry[path] = os.clock() + 3
		return nil
	end
	R.imgs[path] = h
	return h
end

function H.text_size(font, sz, txt)
	if R.tsz_count == 0 and R.tsz_dyn ~= nil then
		R.tsz_dyn = nil
		R.tsz_dyn_count = 0
	end
	local is_dyn = (type(txt) == "string" and txt:find("%d") ~= nil)
	local root
	if is_dyn then
		root = R.tsz_dyn
		if not root then
			root = {}
			R.tsz_dyn = root
			R.tsz_dyn_count = 0
		end
	else
		root = R.tsz_cache
		if not root then
			root = {}
			R.tsz_cache = root
			R.tsz_count = 0
		end
	end
	local by_font = root[font]
	if by_font then
		local by_sz = by_font[sz]
		if by_sz then
			local v = by_sz[txt]
			if v then return v end
		end
	end
	if is_dyn then
		if (R.tsz_dyn_count or 0) > 512 then
			root = {}
			R.tsz_dyn = root
			R.tsz_dyn_count = 0
		end
	elseif (R.tsz_count or 0) > 1024 then
		root = {}
		R.tsz_cache = root
		R.tsz_count = 0
	end
	by_font = root[font]
	if not by_font then
		by_font = {}
		root[font] = by_font
	end
	local by_sz = by_font[sz]
	if not by_sz then
		by_sz = {}
		by_font[sz] = by_sz
	end
	local v = Render.TextSize(font, sz, txt)
	by_sz[txt] = v
	if is_dyn then
		R.tsz_dyn_count = (R.tsz_dyn_count or 0) + 1
	else
		R.tsz_count = (R.tsz_count or 0) + 1
	end
	return v
end

function H.fit_text(font, sz, txt, width)
	if H.text_size(font, sz, txt).x <= width then return txt end
	local last = R.last_cut
	if last and last.txt == txt and last.font == font and last.sz == sz and last.w == width then return last.cut end
	local suffix = "…"
	if H.text_size(font, sz, suffix).x > width then return "" end
	local i = #txt
	while i > 0 do
		while i > 1 and txt:byte(i) >= 128 and txt:byte(i) < 192 do i = i - 1 end
		i = i - 1
		local cut = txt:sub(1, i) .. suffix
		if H.text_size(font, sz, cut).x <= width then
			R.last_cut = { txt = txt, font = font, sz = sz, w = width, cut = cut }
			return cut
		end
	end
	return suffix
end

function H.primary_color()
	if Menu and Menu.Style then
		local c = Menu.Style("primary")
		if c then return c end
	end
	return Color(76, 198, 255, 255)
end

function H.panel_style()
	local value = (ui.ui_style and ui.ui_style:Get()) or 2
	return (value == 0 or value == 1) and value or 2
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

function H.panel_theme()
	local clk = os.clock()
	local m_open = (Menu and Menu.Opened and Menu.Opened()) == true
	local rewound = (R.panel_theme_prev ~= nil and clk < R.panel_theme_prev)
	R.panel_theme_prev = clk
	if not R.panel_theme or rewound or clk >= (R.panel_theme_next or 0) or m_open ~= R.panel_theme_menu then
		local s = (Menu and Menu.Style and Menu.Style()) or {}
		local fb_pri = s.primary or H.primary_color()
		R.panel_theme = {
			additional_background = s.additional_background or s.main_background or Color(15, 15, 15, 200),
			healthbar_ally = s.healthbar_ally or Color(43,119,86,255),
			healthbar_enemy = s.healthbar_enemy or Color(170,63,66,255),
			manabar = s.manabar or Color(53,110,165,255),
			slider_background = s.slider_background or Color(37,43,52,255),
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
		R.panel_theme_next = clk + (m_open and 0.05 or 0.5)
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

function H.panel_frame(x, y, w, h, theme, color, radius, alpha, frameless, no_blur, hud_blur)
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
		end
	end
	if (st >= 1 or hud_blur) and not no_blur and al >= 0.08 and iw >= 6 and ih >= 6 and R.panel_blur_strength > 0.02 and color.a < 255 then
		Render.Blur(a, b, R.panel_blur_strength, al, rad, Enum.DrawFlags.RoundCornersAll)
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

function H.refresh_bind_names()
	ui.combo_key:Properties(L("arc_bind_combo_name"))
	ui.clone_combo_key:Properties(L("arc_bind_clone_combo_name"), nil, ui.clone_key_mode:Get() == 1)
	ui.dfield_key:Properties(L("arc_bind_dfield_name"))
	ui.escape_push_key:Properties(L("arc_bind_epush_name"))
	ui.farm_key:Properties(L("arc_bind_farm_name"), nil, true)
	ui.save_me_key:Properties(L("arc_bind_save_name"))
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
	local lang = localization.GetLanguage()
	if u.last_lang ~= lang then
		H.refresh_bind_names()
		if state.dump_message then ui.dump_status:ForceLocalization(L(state.dump_message)) end
		u.last_lang = lang
	end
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
	u.press = nil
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
		if u.card_open then
			u.card_mode = "ready"
			u.press = nil
		end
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
		bdr = Color(255, 255, 255, math.floor((hov and 48 or 24) * e))
		txt = Color(230, 234, 242, math.floor(245 * e))
	else
		bg = Color(255, 255, 255, math.floor((hov and 16 or 6) * e))
		bdr = Color(255, 255, 255, math.floor((hov and 30 or 12) * e))
		txt = Color(175, 182, 196, math.floor((hov and 245 or 200) * e))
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
			u.mouse_down = false
			u.press = nil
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
		u.mouse_down = false
		u.press = nil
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

	local src_bg = theme.main_background or Color(14, 16, 22, 236)
	local has_blur = (R.panel_blur_strength or 0) > 0.02
	local card_bg = src_bg
	local card_al = e * 0.96
	local no_blur = false
	if not has_blur then
		card_bg = (H.hud_luminance and H.hud_luminance(src_bg) >= 0.35)
			and Color(14, 16, 22, 255)
			or Color(src_bg.r or 14, src_bg.g or 16, src_bg.b or 22, 255)
		card_al = e
		no_blur = true
	end
	if H.panel_style() == 0 and e >= 0.08 then
		Render.Shadow(Vec2(px, py), Vec2(px + w, py + h), Color(0, 0, 0, math.floor(105 * e + 0.5)), 12, 10, Enum.DrawFlags.ShadowCutOutShapeBackground, Vec2(0, 2))
	end
	H.panel_frame(px, py, w, h, theme, card_bg, 10, card_al, false, no_blur, true)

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
		u.mouse_down = false
		u.press = nil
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
	local function hit_btn(btns, px, py)
		if not btns then return nil end
		for i = 1, #btns do
			local b = btns[i]
			if px >= b.x and px <= b.x + b.w and py >= b.y and py <= b.y + b.h then
				return b
			end
		end
		return nil
	end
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
			u.press = nil
			return false
		end
		if inside then
			u.mouse_down = true
			local b = hit_btn(u.btns, mx, my)
			if b then
				u.press = { id = b.id, mode = u.card_mode, ver = u.latest, st = u.st, ready = (u.pending_reload == true) }
			else
				u.press = nil
			end
			return false
		end
		return true
	elseif data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
		if u.sb_drag then
			u.sb_drag = nil
			u.mouse_down = false
			u.press = nil
			return false
		end
		if not u.mouse_down then return true end
		local press = u.press
		u.mouse_down = false
		u.press = nil
		if inside and press and press.mode == u.card_mode and press.ver == u.latest
			and press.st == u.st and press.ready == (u.pending_reload == true) then
			local b = hit_btn(u.btns, mx, my)
			if b and b.id == press.id then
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
			end
		end
		return false
	end
	return true
end

function H.cfg_schema()
	return {
		{ k = "mp", w = "manual_pause", t = "f", def = 4.0 },
		{ k = "ckm", w = "clone_key_mode", t = "i", def = 0, min = 0, max = 2 },
		{ k = "csc", w = "clone_spawn_for_combo", t = "b", def = true },
		{ k = "tdp", w = "td_policy", t = "i", def = 0, min = 0, max = 2 },
		{ k = "tdf", w = "td_field", t = "b", def = true },
		{ k = "tdom", w = "td_omni", t = "b", def = false },
		{ k = "tds", w = "td_save", t = "b", def = true },
		{ k = "tdr", w = "td_repeat", t = "b", def = false },
		{ k = "tdv", w = "td_verified", t = "b", def = false },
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
		{ k = "cco", w = "cc_overlap", t = "i", def = 60, min = 0, max = 250 },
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
		{ k = "dft", w = "dfield_trigger", t = "i", def = 0, min = 0, max = 1 },
		{ k = "catg", w = "clone_auto_target", t = "i", def = 0, min = 0, max = 2 },
		{ k = "dfe", w = "dfield_enemies", t = "i", def = 2 },
		{ k = "dfo", w = "dfield_overlap", t = "i", def = 3, min = 2, max = 25 },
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
		{ k = "frd", w = "farm_reset_on_death", t = "b", def = false },
		{ k = "id", w = "idle_delay", t = "i", def = 3, min = 1, max = 15 },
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
		{ k = "al", w = "auto_linken", t = "b", def = true },
		{ k = "as", w = "auto_solar", t = "b", def = true },
		{ k = "bd", w = "before_death", t = "b", def = true },
		{ k = "au", w = "auto_unsleep", t = "b", def = true },
		{ k = "lnm", w = "linken_when", t = "i", def = 0, min = 0, max = 2 },
		{ k = "lnr", w = "linken_radius", t = "i", def = 1500, min = 400, max = 2000 },
		{ k = "som", w = "solar_when", t = "i", def = 0, min = 0, max = 2 },
		{ k = "sor", w = "solar_radius", t = "i", def = 1500, min = 400, max = 2000 },
		{ k = "wke", w = "wake_extra", t = "i", def = 260, min = 0, max = 260 },
		{ k = "cks", w = "clone_ks", t = "b", def = true },
		{ k = "rp", w = "rune_pull", t = "b", def = false },
		{ k = "rcc", w = "rune_click_cast", t = "b", def = true },
		{ k = "rao", w = "rune_alt_only", t = "b", def = false },
		{ k = "rcm", w = "rune_cutoff_min", t = "i", def = 20 },
		{ k = "rrs", w = "rune_remind_sec", t = "i", def = 15 },
		{ k = "ai", w = "anti_init", t = "b", def = true },
		{ k = "aiha", w = "ai_hook_allies", t = "b", def = true },
		{ k = "air", w = "ai_roll", t = "i", def = 1, min = 0, max = 3 },
		{ k = "aiu", w = "ai_use_ult", t = "b", def = true },
		{ k = "aif", w = "ai_spells", t = "i", def = 23, min = 0, max = 31 },
		{ k = "lte", w = "lotus_block", t = "i", def = 16383, min = 0, max = 16383 },
		{ k = "csafe", w = "guard_counter", t = "b", def = true },
		{ k = "bklo", w = "bkb_low", t = "i", def = 40, min = 0, max = 100 },
		{ k = "bkr", w = "bkb_radius", t = "i", def = 760, min = 350, max = 1400 },
		{ k = "sath", w = "sat_low", t = "i", def = 45, min = 0, max = 100 },
		{ k = "hrmin", w = "harpoon_min", t = "i", def = 320, min = 0, max = 700 },
		{ k = "tmsty", w = "timer_style", t = "i", def = 0, min = 0, max = 2 },
		{ k = "tmstk", w = "timer_stack", t = "b", def = true },
		{ k = "uis", w = "ui_style", t = "i", def = 2, min = 0, max = 2, retired = 4 },
		{ k = "hum", w = "hide_under_menu", t = "b", def = true },
		{ k = "hcd", w = "hud_ctrl_drag", t = "b", def = true },
		{ k = "cp", w = "clone_panel", t = "b", def = true },
		{ k = "cps", w = "clone_panel_scale", t = "i", def = 100, min = 75, max = 150 },
		{ k = "cpv", w = "cp_vitals", t = "b", def = true },
		{ k = "cpi", w = "cp_items", t = "b", def = true },
		{ k = "hhp", w = "hud_hints", t = "b", def = true },
		{ k = "hfc", w = "hud_farm_ctrl", t = "b", def = false },
		{ k = "kbp", w = "kb_panel", t = "b", def = true },
		{ k = "kbo", w = "kb_only_active", t = "b", def = false },
		{ k = "kbsp", w = "kb_spells", t = "b", def = false },
		{ k = "kbu", w = "kb_umbrella", t = "b", def = true },
		{ k = "kbs", w = "kb_scale", t = "i", def = 100, min = 75, max = 150 },
		{ k = "kbi", w = "kb_icons", t = "b", def = true },
		{ k = "kbm", w = "kb_modes", t = "b", def = true },
		{ k = "ib", w = "inv_badges", t = "b", def = true },
		{ k = "ic", w = "inv_ctrl", t = "b", def = false },
		{ k = "vsp", w = "vis_spark", t = "b", def = true },
		{ k = "vf", w = "vis_field", t = "b", def = true },
		{ k = "vrr", w = "vis_rune_ring", t = "b", def = true },
		{ k = "vt", w = "vis_target", t = "b", def = true },
		{ k = "vch", w = "vis_clone_head", t = "b", def = true },
		{ k = "vfr", w = "vis_field_radius", t = "b", def = true },
		{ k = "vsr", w = "vis_spark_radius", t = "b", def = true },
		{ k = "vco", w = "clone_above", t = "b", def = true },
		{ k = "vcat", w = "clone_above_timer", t = "b", def = true },
		{ k = "vcc", w = "clone_cursor", t = "b", def = false },
		{ k = "vcm", w = "clone_mini", t = "b", def = false },
		{ k = "vcl", w = "clone_lift", t = "i", def = 12, min = 0, max = 100 },
		{ k = "vtm", w = "vis_target_mark", t = "i", def = 0, min = 0, max = 3 },
		{ k = "vtl", w = "vis_target_lines", t = "b", def = true },
		{ k = "vtt", w = "vis_target_tint", t = "b", def = false },
		{ k = "vtr", w = "vis_target_rgb", t = "i", rgb = true, def = 16760405, min = 0, max = 16777215 },
		{ k = "vspt", w = "vis_spark_tint", t = "b", def = false },
		{ k = "vspc", w = "vis_spark_rgb", t = "i", rgb = true, def = 6869759, min = 0, max = 16777215 },
		{ k = "vflt", w = "vis_field_tint", t = "b", def = false },
		{ k = "vflc", w = "vis_field_rgb", t = "i", rgb = true, def = 10719743, min = 0, max = 16777215 },
		{ k = "vrut", w = "vis_rune_tint", t = "b", def = false },
		{ k = "vruc", w = "vis_rune_rgb", t = "i", rgb = true, def = 16762452, min = 0, max = 16777215 },
		{ k = "vrm", w = "vis_rune_remind", t = "b", def = true },
		{ k = "vba", w = "bounty_alert", t = "b", def = false },
		{ k = "tfs", w = "timer_size", t = "i", def = 12, min = 10, max = 18 },
		{ k = "tbg", w = "timer_alpha", t = "i", def = 100, min = 65, max = 100 },
		{ k = "rvonly", w = "rune_view_only", t = "b", def = false },
		{ k = "bthm", w = "bt_hex_mode", t = "i", def = 0, min = 0, max = 5 },
		{ k = "bttf", w = "bt_teamfight", t = "i", def = 0, min = 0, max = 2 },
		{ k = "btrh", w = "bt_reserve_hex", t = "b", def = true },
		{ k = "btcd", w = "bt_check_dispel", t = "b", def = true },
		{ k = "btes", w = "bt_extend_sil", t = "b", def = true },
		{ k = "btpc", w = "bt_pop_in_cc", t = "b", def = true },
		{ k = "btsd", w = "bt_skip_dying", t = "b", def = true },
		{ k = "btmg", w = "bt_min_gain", t = "i", def = 120, min = 0, max = 500 },
		{ k = "cgp", w = "cluster_gleipnir", t = "b", def = true },
		{ k = "ecmp", w = "escort_camp", t = "b", def = false },
		{ k = "ecmr", w = "escort_camp_rad", t = "i", def = 750, min = 450, max = 1100 },
		{ k = "mkm", w = "combo_key_mode", t = "i", def = 0, min = 0, max = 1 },
		{ k = "cttl", w = "capture_ttl", t = "f", def = 5.0, min = 2.0, max = 10.0 },
		{ k = "crng", w = "capture_range", t = "i", def = 1600, min = 900, max = 2200 },
		{ k = "vrfx", w = "vis_ring_fx", t = "i", def = 1, min = 0, max = 12, retired = 13 },
		{ k = "vsfx", w = "vis_spark_fx", t = "i", def = 0, min = 0, max = 13, retired = 14 },
		{ k = "vst", w = "vis_spark_timer", t = "b", def = true },
		{ k = "vffx", w = "vis_field_fx", t = "i", def = 0, min = 0, max = 13, retired = 14 },
		{ k = "vft", w = "vis_field_timer", t = "b", def = true },
		{ k = "vrnfx", w = "vis_rune_fx", t = "i", def = 0, min = 0, max = 13, retired = 14 },
		{ k = "vrl", w = "vis_rune_line", t = "b", def = true },
		{ k = "vri", w = "vis_rune_icon", t = "b", def = true },
		{ k = "vtfx", w = "vis_target_fx", t = "i", def = 0, min = 0, max = 13, retired = 14 },
		{ k = "cdlink", w = "clone_linked", t = "b", def = true },
		{ k = "cdset", w = "clone_seeded", t = "b", def = false },
		{ k = "cdtm", from = "tm", always = true, w = "cd_target_mode", t = "i", def = 0, min = 0, max = 4 },
		{ k = "cdtr", from = "tr", always = true, w = "cd_target_radius", t = "i", def = 700, min = 200, max = 1500 },
		{ k = "cdow", from = "ow", always = true, w = "cd_orbwalk", t = "b", def = false },
		{ k = "cdkd", from = "kd", always = true, w = "cd_keep_dist", t = "i", def = 78, min = 45, max = 95 },
		{ k = "cdae", from = "ae", always = true, w = "cd_aoe_escape", t = "b", def = true },
		{ k = "cdbm", from = "bm", w = "cd_blink_mode", t = "i", def = 0, min = 0, max = 3 },
		{ k = "cdpm", from = "pm", w = "cd_pike_mode", t = "i", def = 0, min = 0, max = 2 },
		{ k = "cdmm", from = "mm", w = "cd_manta_mode", t = "i", def = 0, min = 0, max = 3 },
		{ k = "cdmif", from = "mif", w = "cd_manta_in_field", t = "b", def = true },
		{ k = "cdbkb", from = "bkb", w = "cd_bkb_enemies", t = "i", def = 2, min = 0, max = 5 },
		{ k = "cdeb", from = "eb", w = "cd_eblade_sync", t = "b", def = true },
		{ k = "cdun", from = "un", w = "cd_use_neutrals", t = "b", def = true },
		{ k = "cdlte", from = "lte", w = "cd_lotus_block", t = "i", def = 16383, min = 0, max = 16383 },
		{ k = "cdcsafe", from = "csafe", w = "cd_guard_counter", t = "b", def = true },
		{ k = "cdbklo", from = "bklo", w = "cd_bkb_low", t = "i", def = 40, min = 0, max = 100 },
		{ k = "cdbkr", from = "bkr", w = "cd_bkb_radius", t = "i", def = 760, min = 350, max = 1400 },
		{ k = "cdsath", from = "sath", w = "cd_sat_low", t = "i", def = 45, min = 0, max = 100 },
		{ k = "cdhrmin", from = "hrmin", w = "cd_harpoon_min", t = "i", def = 320, min = 0, max = 700 },
		{ k = "cdbthm", from = "bthm", w = "cd_bt_hex_mode", t = "i", def = 0, min = 0, max = 5 },
		{ k = "cdbttf", from = "bttf", w = "cd_bt_teamfight", t = "i", def = 0, min = 0, max = 2 },
		{ k = "cdbtrh", from = "btrh", w = "cd_bt_reserve_hex", t = "b", def = true },
		{ k = "cdbtcd", from = "btcd", w = "cd_bt_check_dispel", t = "b", def = true },
		{ k = "cdbtes", from = "btes", w = "cd_bt_extend_sil", t = "b", def = true },
		{ k = "cdbtpc", from = "btpc", w = "cd_bt_pop_in_cc", t = "b", def = true },
		{ k = "cdbtsd", from = "btsd", w = "cd_bt_skip_dying", t = "b", def = true },
		{ k = "cdbtmg", from = "btmg", w = "cd_bt_min_gain", t = "i", def = 120, min = 0, max = 500 },
		{ k = "cdcgp", from = "cgp", w = "cd_cluster_gleipnir", t = "b", def = true },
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
		local function capture(control)
			if not control or type(control.List) ~= "function" then return end
			for _, id in ipairs(control:List() or {}) do
				if valid[id] and not seen[id] then
					seen[id] = true
					arr[#arr + 1] = { id = id, on = control:Get(id) == true }
				end
			end
		end
		capture(w)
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

function H.sync_combat_layout()
	local expanded = ui.menu_details:Get() and ui.item_expanded:Get()
	local it, ci = K.MS_DEFAULTS.it, K.MS_DEFAULTS.ci
	if it.expanded == expanded and (not ci or ci.expanded == expanded) then return end
	local order = H.cfg_capture_lists()
	if not order.it or #order.it ~= #it.rows then return end
	it.expanded = expanded
	if ci then ci.expanded = expanded end
	H.cfg_apply_lists({ it = order.it, ci = order.ci })
	ui.use_items:DragAllowed(true)
	if ci then ui.cd_use_items:DragAllowed(true) end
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
	local order = { "am", "it", "lp", "fu", "sv", "ca", "ci", "clp" }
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
					toks[#toks + 1] = (r.on and "+" or "-") .. tostring(lk == "fu" and idn + 1 or idn)
					if idn ~= i or (r.on == true) ~= (spec.rows[i][3] == true) then
						same = false
					end
				end
			end
			if not same and #toks == #spec.rows then
				if lk == "fu" then table.insert(toks, 1, "-1") end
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
	local offset = lk == "fu" and 1 or 0
	local seen = {}
	local arr = {}
	for tok in raw:gmatch("[^,]+") do
		local sign, num_s = tok:match("^([%+%-])(%d+)$")
		local idn = num_s and tonumber(num_s) or nil
		if not sign or not idn or idn < 1 or idn > n + offset or seen[idn] then
			return nil
		end
		seen[idn] = true
		if idn > offset then
			arr[#arr + 1] = { id = spec.rows[idn - offset][1], on = (sign == "+") }
		end
	end
	if #arr ~= n or (offset == 1 and not seen[1]) then return nil end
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
		local ids = (sc.k == "aif" and K.blocker_ids) or ((sc.k == "lte" or sc.k == "cdlte") and K.lotus_ids)
		if ids and w then
			local mask = 0
			for j, id in ipairs(ids) do
				if w:Get(id) then mask = mask + (sc.k == "aif" and j == 4 and 16 or 2 ^ (j - 1)) end
			end
			snap[sc.k] = mask
		elseif w and type(w.Get) == "function" then
			local val = w:Get()
			if sc.retired and type(val) == "number" and val > sc.max and val <= sc.retired then val = sc.def end
			if sc.k == "air" then val = val + 1 end
			if sc.rgb and type(val) ~= "number" then
				val = val.r * 65536 + val.g * 256 + val.b
			end
			snap[sc.k] = val
		else
			snap[sc.k] = sc.def
		end
	end
	if ui.double then snap.cdlink, snap.cdset = false, true end
	return snap
end

function H.cfg_apply_snapshot(snap, lists, seeding)
	if type(snap) ~= "table" then return end
	state.cfg.applying = true
	local shared = not seeding and snap.cdlink ~= false
	local schema = H.cfg_schema()
	for i = 1, #schema do
		local sc = schema[i]
		local w = (not seeding or sc.from) and ui[sc.w]
		local val = snap[(seeding or shared) and sc.from or sc.k]
		if val == nil then val = sc.def end
		if w and type(w.Set) == "function" and val ~= nil then
			if sc.t == "b" then
				w:Set(val == true or val == 1 or val == "1")
			elseif sc.t == "i" then
				local nv = math.floor(tonumber(val) or sc.def)
				if sc.retired and nv > sc.max and nv <= sc.retired then nv = sc.def end
				if sc.min and nv < sc.min then nv = sc.min end
				if sc.max and nv > sc.max then nv = sc.max end
				if sc.k == "air" then nv = math.max(0, nv - 1) end
				local ids = (sc.k == "aif" and K.blocker_ids) or ((sc.k == "lte" or sc.k == "cdlte") and K.lotus_ids)
				if sc.rgb then
					w:Set(Color(math.floor(nv / 65536), math.floor(nv / 256) % 256, nv % 256, 255))
				elseif ids then
					for j, id in ipairs(ids) do
						w:Set(id, math.floor(nv / (sc.k == "aif" and j == 4 and 16 or 2 ^ (j - 1))) % 2 == 1)
					end
				else
					w:Set(nv)
				end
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
		if shared and ui.double and lists.am then
			H.cfg_apply_lists({ ca = lists.am, ci = lists.it, clp = lists.lp })
		end
	end
	if ui.clone_seeded then ui.clone_seeded:Set(true) end
	if R then R.inv_badge_cache_at = -999 end
	state.cfg.applying = false
	refresh_disabled()
end

function H.seed_double(force)
	if state.cfg.applying or (ui.clone_seeded:Get() and not force) then return end
	local lists = H.cfg_capture_lists()
	H.cfg_apply_snapshot(H.cfg_capture_current(), { ca = lists.am, ci = lists.it, clp = lists.lp }, true)
end

function H.combat_ui(unit, is_double)
	if ui.double and (is_double == true or (unit and unit == state.clone_ref)) then return ui.double end
	return ui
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
		if v ~= nil and (sc.always or v ~= sc.def) then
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
	local old_hook, old_shots = true, true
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
			if k == "vrc" then
				if v == "0" or v == "false" then seen_k.cursor_off = true end
			elseif k == "aih" or k == "ais" then
				if v ~= "1" and v ~= "true" and v ~= "0" and v ~= "false" then return nil, nil, nil, false end
				local enabled = v == "1" or v == "true"
				if k == "aih" then old_hook = enabled else old_shots = enabled end
			elseif sc then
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
					if k == "dfo" and (nv == 0 or nv == 1) then nv = 2 end
					if sc.retired and nv > sc.max and nv <= sc.retired then nv = sc.def end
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
	if not old_hook then snap.aif = snap.aif & 30 end
	if not old_shots then snap.aif = snap.aif & 3 end
	if snap.air == 0 then snap.aif, snap.air = snap.aif & 29, 1 end
	if seen_k.cursor_off then snap.vrm = false end
	for _, sc in ipairs(schema) do
		if sc.always and not seen_k[sc.k] then snap[sc.k] = snap[sc.from] end
	end
	return nm, snap, lists, (not is_v2)
end

function H.cfg_is_builtin(name)
	for i = 1, #K.BUILTIN_NAMES do
		if K.BUILTIN_NAMES[i] == name then return true end
	end
	return false
end

function H.cfg_save_store(name, record)
	if name == "" or H.cfg_is_builtin(name) then return false end
	local chunks = {}
	local raw = H.upd_kv_get("profiles_v1", "")
	if type(raw) ~= "string" then return false end
	for line in raw:gmatch("[^\r\n]+") do
		if H.cfg_decode(line) ~= name then chunks[#chunks + 1] = line end
	end
	if record then
		local code = H.cfg_encode(name, record.snap, record.lists)
		if H.cfg_decode(code) ~= name then return false end
		chunks[#chunks + 1] = code
	end
	local updated = table.concat(chunks, "\n")
	H.upd_kv_set("profiles_v1", updated)
	if H.upd_kv_get("profiles_v1", "") ~= updated then return false end
	state.cfg.user_map[name] = record
	return true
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
	H.cfg_rebuild_combo("Standard")
end

function H.cfg_first_backup()
	if state.cfg.user_map["My Backup"] or H.upd_kv_get("backup_init", "") ~= "" then return end
	local snap, lists = H.cfg_capture_current(), H.cfg_capture_lists()
	local code = H.cfg_encode("My Backup", snap, lists)
	local raw = H.upd_kv_get("profiles_v1", "") or ""
	if not H.cfg_decode(code) then return end
	local updated = raw == "" and code or (raw .. "\n" .. code)
	H.upd_kv_set("profiles_v1", updated)
	if H.upd_kv_get("profiles_v1", "") ~= updated then return end
	state.cfg.user_map["My Backup"] = { snap = snap, lists = lists }
	H.upd_kv_set("backup_init", "1")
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
		base.cdlink, base.cdset = false, true
		for _, sc in ipairs(schema) do
			if sc.from and (not ov or ov[sc.k] == nil) then base[sc.k] = base[sc.from] end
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
			if not H.cfg_save_store(nm, { snap = H.cfg_capture_current(), lists = H.cfg_capture_lists() }) then
				H.cfg_set_status(L("arc_cfg_st_write_fail"))
				return
			end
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
			if not H.cfg_save_store(nm, { snap = H.cfg_capture_current(), lists = H.cfg_capture_lists() }) then
				H.cfg_set_status(L("arc_cfg_st_write_fail"))
				return
			end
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
			if not H.cfg_save_store(nm, nil) then
				H.cfg_set_status(L("arc_cfg_st_write_fail"))
				return
			end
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
			local saved_nm = nm
			local renamed = false
			if not H.cfg_is_builtin(nm) then
				saved_nm = H.cfg_unique_user_name(nm)
				renamed = (saved_nm ~= nm)
				if not H.cfg_save_store(saved_nm, { snap = snap, lists = lists }) then
					H.cfg_set_status(L("arc_cfg_st_write_fail"))
					return
				end
				H.cfg_rebuild_combo(saved_nm)
			end
			H.cfg_apply_snapshot(snap, lists)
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
	state.slash_present = false
	local seen = state.enemy_seen
	if not seen then
		seen = {}
		state.enemy_seen = seen
	else
		for k in pairs(seen) do seen[k] = nil end
	end

	local roster = state.roster
	if not roster or roster.count ~= #heroes or now < (roster.at or 0) or (now - (roster.at or -999)) >= 3.0 then
		roster = {
			at = now,
			count = #heroes,
			has_venge = false,
			has_summoner = false,
			has_lc = false,
			has_big_cc = false,
		}
		for i = 1, #heroes do
			local h = heroes[i]
			if h and not NPC.IsIllusion(h) then
				local un = NPC.GetUnitName(h) or ""
				local et = Entity.GetTeamNum(h)
				if et ~= my_team then
					if un == "npc_dota_hero_vengefulspirit" then roster.has_venge = true end
					if K.SUMMON_HEROES[un] then roster.has_summoner = true end
				else
					if K.BIG_CC_HEROES[un] then roster.has_big_cc = true end
				end
				if un == "npc_dota_hero_legion_commander" or un == "npc_dota_hero_rubick" then roster.has_lc = true end
			end
		end
		state.roster = roster
	end

	local my_illu = state.my_illusions
	if not my_illu then
		my_illu = {}
		state.my_illusions = my_illu
	end
	local n_il = 0
	local pl_u = Players and Players.GetLocal and Players.GetLocal() or nil
	local pid_u = pl_u and Player.GetPlayerID(pl_u) or nil

	local real_venge_dead = false
	if roster.has_venge then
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
		if e.roll_speed then e.roll_speed = nil end
		if dt >= 0.015 and dt <= 0.45 and e.x and not e.dormant and e.visible ~= false and is_vis then
			local rvx = (x - e.x) / dt
			local rvy = (y - e.y) / dt
			local rspd = math.sqrt(rvx * rvx + rvy * rvy)
			e.spark_static = not is_running or rspd < 18 or rspd > 1350
			if e.uname == "npc_dota_hero_earth_spirit" and dt <= 0.12 and rspd > 520 and rspd <= 2000 then
				e.roll_speed, e.roll_dx, e.roll_dy = rspd, rvx / rspd, rvy / rspd
			end
			if e.spark_static then
				if is_running and rspd < 18 and e.spark_run_at and (e.spd or 0) >= 120 then
					e.spark_pause_at = now
				end
				e.spark_run_at = nil
			else
				e.spark_pause_at = nil
			end
			if (not is_running) or rspd > 1350 then
				if (e.spd or 0) > 60 and not is_running then
					e.stopped_at = now
				end
				e.vx, e.vy, e.spd = 0, 0, 0
				e.last_move_vx, e.last_move_vy = 0, 0
				e.straight_dir_x, e.straight_dir_y = nil, nil
				e.straight_since = now
				if rspd > 1350 then
					e.idle_since = nil
					e.pause_vx, e.pause_vy, e.pause_spd, e.pause_at = 0, 0, 0, nil
				else
					e.idle_since = e.idle_since or now
					if (now - e.idle_since) >= 0.55 then
						e.pause_vx, e.pause_vy, e.pause_spd, e.pause_at = 0, 0, 0, nil
					end
				end
			elseif rspd < 18 then
				e.vx, e.vy = (e.vx or 0) * 0.15, (e.vy or 0) * 0.15
				e.spd = math.sqrt(e.vx * e.vx + e.vy * e.vy)
				if e.spd < 15 then
					e.vx, e.vy, e.spd = 0, 0, 0
					e.last_move_vx, e.last_move_vy = 0, 0
					e.idle_since = e.idle_since or now
					if (now - e.idle_since) >= 0.55 then
						e.pause_vx, e.pause_vy, e.pause_spd, e.pause_at = 0, 0, 0, nil
					end
				end
			else
				e.idle_since = nil
				local old_spd = e.spd or 0
				local alignment = (rvx * (e.vx or 0) + rvy * (e.vy or 0)) / math.max(1, rspd * old_spd)
				local sharp_turn = old_spd > 45 and alignment < 0.60
				if sharp_turn or old_spd < 35 then e.straight_since = now end
				if not e.spark_run_at or old_spd < 35 or alignment < 0.94 then e.spark_run_at = now end
				if sharp_turn then
					if e.spark_turn_at and now - e.spark_turn_at < 0.5 then e.spark_weave_until = now + 0.35 end
					e.spark_turn_at = now
					e.vx, e.vy = rvx, rvy
				else
					local alpha = 0.65
					e.vx = (e.vx or 0) + (rvx - (e.vx or 0)) * alpha
					e.vy = (e.vy or 0) + (rvy - (e.vy or 0)) * alpha
				end
				e.spd = math.sqrt(e.vx * e.vx + e.vy * e.vy)
				if e.spd >= 55 then
					local vnx, vny = e.vx / e.spd, e.vy / e.spd
					if not e.straight_dir_x then
						e.straight_dir_x, e.straight_dir_y = vnx, vny
						e.last_dir_x, e.last_dir_y = vnx, vny
					else
						local dot_s = vnx * (e.last_dir_x or vnx) + vny * (e.last_dir_y or vny)
						local dot_a = vnx * e.straight_dir_x + vny * e.straight_dir_y
						if dot_s < 0.90 or dot_a < 0.93 then
							e.straight_since = now
							e.straight_dir_x, e.straight_dir_y = vnx, vny
							if dot_s < 0.50 then
								e.zigzag_until = math.max(e.zigzag_until or 0, now + 1.15)
							end
						end
						local lx = (e.last_dir_x or vnx) * 0.4 + vnx * 0.6
						local ly = (e.last_dir_y or vny) * 0.4 + vny * 0.6
						local ll = math.sqrt(lx * lx + ly * ly)
						if ll > 0.001 then
							e.last_dir_x, e.last_dir_y = lx / ll, ly / ll
						end
					end
				end
				if e.spd > 45 then
					e.last_move_vx = e.vx
					e.last_move_vy = e.vy
					e.pause_vx = e.vx
					e.pause_vy = e.vy
					e.pause_spd = e.spd
					e.pause_at = now
				end
			end
			local yaw_step = math.abs(H.angle_diff_rad(yaw, e.yaw or yaw))
			local dyaw = yaw_step / dt
			local ss = math.min(4.0, dyaw * 0.45)
			e.strafe_score = (e.strafe_score or 0) * 0.58 + ss * 0.42
			local yaw_diverges = not e.straight_dir_x
				or (math.cos(yaw) * e.straight_dir_x + math.sin(yaw) * e.straight_dir_y) < 0.72
			if dyaw > 2.2 and (yaw_step > 0.55 or yaw_diverges) then
				e.zigzag_until = math.max(e.zigzag_until or 0, now + 0.95)
				e.straight_since = now
				e.straight_dir_x, e.straight_dir_y = nil, nil
			end
		elseif dt > 0.45 or e.dormant or not is_vis or e.visible == false then
			e.vx, e.vy, e.spd, e.strafe_score = 0, 0, 0, 0
			e.spark_static, e.zigzag_until, e.spark_turn_at = nil, nil, nil
			e.spark_run_at, e.spark_weave_until, e.spark_pause_at = nil, nil, nil
			e.straight_dir_x, e.straight_dir_y, e.last_dir_x, e.last_dir_y = nil, nil, nil, nil
			e.idle_since, e.pause_vx, e.pause_vy, e.pause_spd, e.pause_at = nil, 0, 0, 0, nil
			e.straight_since = now
		end
		e.ent = h
		e.uname = (e.uname and e.uname ~= "") and e.uname or (NPC.GetUnitName(h) or "")
		e.is_summon = is_summon == true
		e.is_venge_ghost = is_venge_ghost == true
		e.dormant = false
		e.visible = is_vis
		if is_vis then
			e.spark_fog_sent = nil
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

		local st_cc = NPC.GetStatesDuration(h, K.CC_STATE_SET, true)
		local cc_rem = 0
		local hard_cc_rem = 0
		local hex_rem = type(st_cc) == "table" and tonumber(st_cc[Enum.ModifierState.MODIFIER_STATE_HEXED]) or 0
		if type(st_cc) == "table" then
			local nm_st = Enum.ModifierState.MODIFIER_STATE_NIGHTMARED
			for st, v in pairs(st_cc) do
				if type(v) == "number" and v > cc_rem then cc_rem = v end
				if type(v) == "number" and st ~= nm_st and v > hard_cc_rem then hard_cc_rem = v end
			end
		end
		local st_root = NPC.GetStatesDuration(h, K.ROOT_STATE_SET, true)
		local root_rem = 0
		if type(st_root) == "table" then
			for _, v in pairs(st_root) do
				if type(v) == "number" and v > root_rem then root_rem = v end
			end
		end
		if cc_rem > 0 or root_rem > 0 or st_cc == nil then
			for m_i = 1, #K.HARD_CC_MODS do
				local m_nm = K.HARD_CC_MODS[m_i]
				local m = NPC.GetModifier(h, m_nm)
				if m then
					local rem = (Modifier.GetDieTime(m) or 0) - now
					if K.HEX_MODS[m_nm] and rem > hex_rem then hex_rem = rem end
					if m_nm ~= "modifier_rod_of_atos_debuff" and m_nm ~= "modifier_gungnir_debuff" and rem > hard_cc_rem then hard_cc_rem = rem end
					if rem > cc_rem then cc_rem = rem end
				end
			end
		end
		e.cc_rem = math.max(0, cc_rem)
		e.hard_cc_rem = math.max(0, hard_cc_rem)
		e.hex_rem = math.max(0, hex_rem)

		local sil_rem = 0
		local st_sil = NPC.GetStatesDuration(h, K.SIL_STATE_SET, true)
		if type(st_sil) == "table" then
			for _, v in pairs(st_sil) do
				if type(v) == "number" and v > sil_rem then sil_rem = v end
			end
		end
		local separate_sil = 0
		local item_sil = 0
		local bt_rem = 0
		local orchid_rem = 0
		if type(st_sil) == "table" then
			local raw = tonumber(st_sil[Enum.ModifierState.MODIFIER_STATE_SILENCED]) or 0
			if raw > e.hex_rem + 0.03 then separate_sil = raw end
		end
		if sil_rem > 0 or st_sil == nil then
			for m_i = 1, #K.SILENCE_MODS do
				local m_nm = K.SILENCE_MODS[m_i]
				local m = NPC.GetModifier(h, m_nm)
				if m then
					local rem = (Modifier.GetDieTime(m) or 0) - now
					if rem > sil_rem then sil_rem = rem end
					if rem > separate_sil then separate_sil = rem end
					if m_nm ~= "modifier_silence" and rem > item_sil then item_sil = rem end
					if m_nm == "modifier_bloodthorn_debuff" and rem > bt_rem then bt_rem = rem end
					if m_nm == "modifier_orchid_malevolence_debuff" and rem > orchid_rem then orchid_rem = rem end
				end
			end
		end
		e.sil_rem = math.max(0, sil_rem)
		e.separate_sil_rem, e.item_sil_rem = separate_sil, item_sil
		e.bt_rem, e.orchid_rem = math.max(0, bt_rem), math.max(0, orchid_rem)

		e.root_rem = math.max(0, root_rem)

		local trap_rem = 0
		if e.invuln then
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
		end
		e.trap_rem = trap_rem

		e.linken = (not is_summon) and (NPC.IsLinkensProtected(h) or NPC.HasModifier(h, "modifier_item_sphere_target"))
		e.lotus = NPC.HasModifier(h, "modifier_item_lotus_orb_active")
		e.counterspell = (e.uname == "npc_dota_hero_antimage" or e.uname == "npc_dota_hero_rubick" or e.uname == "npc_dota_hero_morphling")
			and NPC.HasModifier(h, "modifier_antimage_counterspell")
		e.blade_mail = NPC.HasModifier(h, "modifier_item_blade_mail_reflect")
		if (not is_summon) then
			if (not e.inv_chk_at) or now < e.inv_chk_at or (now - e.inv_chk_at) >= 0.60 then
				e.inv_chk_at = now
				e.has_mkb = NPC.HasItem(h, "item_monkey_king_bar", true)
				e.has_gapclose = (
					K.MELEE_GAPCLOSE_HEROES[e.uname] == true
					or H.find_item(h, "item_blink") ~= nil
					or NPC.HasItem(h, "item_harpoon", true)
					or NPC.HasItem(h, "item_abyssal_blade", true)
					or NPC.HasItem(h, "item_silver_edge", true)
				)
			end
		else
			e.has_mkb = false
			e.has_gapclose = false
		end
		e.allied_big_cc = roster.has_big_cc and NPC.HasAnyModifier(h, K.ALLIED_BIG_CC_SET) or false
		e.is_omnislash = (e.uname == "npc_dota_hero_juggernaut" or e.uname == "npc_dota_hero_rubick" or e.uname == "npc_dota_hero_morphling")
			and (NPC.HasModifier(h, "modifier_juggernaut_omnislash")
				or NPC.HasModifier(h, "modifier_juggernaut_omnislash_invulnerability")
				or NPC.HasModifier(h, "modifier_juggernaut_swift_slash"))
		if e.is_omnislash then state.slash_present = true end
		e.is_duel = roster.has_lc and NPC.HasModifier(h, "modifier_legion_commander_duel") or false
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
		if h and Entity.IsAlive(h) then
			if Entity.GetTeamNum(h) ~= my_team then
				local is_illu = NPC.IsIllusion(h)
				if not Entity.IsDormant(h) then
					if not is_illu then
						record_unit(h, false, false)
					elseif roster.has_venge and H.is_venge_scepter_ghost(h, real_venge_dead) then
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
								e.uname = (e.uname and e.uname ~= "") and e.uname or (NPC.GetUnitName(h) or "")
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
			elseif h ~= me and not Entity.IsDormant(h) and NPC.IsIllusion(h)
				and NPC.GetUnitName(h) == K.HERO_NAME
				and (not pid_u or Entity.IsControllableByPlayer(h, pid_u))
			then
				n_il = n_il + 1
				my_illu[n_il] = h
			end
		end
	end
	for j = #my_illu, n_il + 1, -1 do
		my_illu[j] = nil
	end
	state.my_illusions_tick = state.last_sim_tick

	if ui.target_summons and ui.target_summons:Get()
		and (roster.has_summoner or now < (state.summon_scan_at or 0) or (now - (state.summon_scan_at or -99)) >= 1.5)
	then
		state.summon_scan_at = now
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
	local checks = state.trace and state.trace.spark_checks
	if checks and not (ui.trace and ui.trace:Get()) then
		state.trace.spark_checks = nil
	elseif checks then
		for i = #checks, 1, -1 do
			local shot = checks[i]
			if now >= shot.due then
				local e = state.enemies[shot.idx]
				local status = shot.r and "UNSEEN" or "UNCONFIRMED"
				local detail = string.format("order=%.2f id=%d", shot.order, shot.idx)
				if shot.r and e and e.ent == shot.target and e.visible and not e.dormant and now - shot.due < 0.15 then
					local gap = H.dist2d_xy(e.x, e.y, shot.x, shot.y)
					status = gap <= shot.r and "IN_RADIUS" or "OUTSIDE"
					detail = detail .. string.format(" dist=%.0f r=%.0f target=%.0f,%.0f", gap, shot.r, e.x, e.y)
				end
				H.trace_decision(shot.caster, "spark_check", shot.target, status, detail, now)
				table.remove(checks, i)
			end
		end
		if #checks == 0 then state.trace.spark_checks = nil end
	end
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
	if s.pending and s.pending.ab and Entity.IsAbility(s.pending.ab) and Ability.IsInAbilityPhase(s.pending.ab) then
		return true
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

function H.release_failed_order(cb, p, u)
	if p.mana then p.mana.failed = true end
	if (p.tag == "cc" or p.tag == "cc_side" or p.tag == "n_aoe") and cb.cc_reserve_target == p.target and cb.cc_reserve_seq == p.seq then
		cb.cc_reserve_until = 0
	elseif p.tag == "sil" and cb.sil_reserve_target == p.target and cb.sil_reserve_seq == p.seq then
		cb.sil_reserve_until = 0
	elseif p.tag == "linken" and cb.linken_reserve_target == p.target and cb.linken_reserve_seq == p.seq then
		cb.linken_reserve_until = 0
	elseif (p.tag == "eblade" or p.tag == "nullifier") and cb.flights then
		local list = cb.flights[p.tag]
		local rec = list and list[p.target]
		if rec and rec.seq == p.seq and rec.actor == u then list[p.target] = nil end
	end
end

function H.check_order_ack(u, now)
	local s = H.order_slot(u)
	local p = s.pending
	if not p and not s.unconfirmed then return false end
	local cb = state.combat
	if cb.spent_mp and cb.spent_mp[Entity.GetIndex(u)] then H.available_mana(u, now) end
	local function fired(r)
		if r.mana and r.mana.left <= math.min(r.mana.cost * 0.4, math.max(2, r.mana.cost * 0.10)) then return true end
		if not r.ab or not Entity.IsAbility(r.ab) then return false end
		local cd = Ability.GetCooldown(r.ab) or 0
		local ch = H.get_charges_typed(r.ab, r.is_item)
		return cd > (r.cd_before or 0) + 0.05 or (cd > 0 and (r.cd_before or 0) <= 0)
			or (r.ch_before and ch and ch < r.ch_before)
	end
	local timed_out = p and now > (p.deadline or (p.sent_at + 0.45))
	local valid = p and p.ab and Entity.IsAbility(p.ab)
	local phase = valid and not timed_out and Ability.IsInAbilityPhase(p.ab)
	local accepted = valid and not phase and fired(p)
	if p and (accepted or timed_out or not valid) and p.prev_reserves then
		local waiting = s.unconfirmed or {}
		for i = 1, #p.prev_reserves do
			local r = p.prev_reserves[i]
			r.deadline = p.deadline or (p.sent_at + 0.45)
			waiting[#waiting + 1] = r
		end
		s.unconfirmed = waiting
	end
	if s.unconfirmed then
		local waiting = s.unconfirmed
		local keep = 0
		for i = 1, #waiting do
			local r = waiting[i]
			if not fired(r) then
				if now <= r.deadline and r.ab and Entity.IsAbility(r.ab) then
					keep = keep + 1
					waiting[keep] = r
				elseif not (r.ab and Entity.IsAbility(r.ab) and Ability.IsInAbilityPhase(r.ab)) then
					H.release_failed_order(cb, r, u)
				end
			end
		end
		for i = keep + 1, #waiting do waiting[i] = nil end
		if keep == 0 then s.unconfirmed = nil end
	end
	if not p then return false end
	if phase then p.saw_phase = true end
	if valid and not timed_out and not accepted then return true end
	local birth = u == state.clone_ref and state.td_last
	if birth and birth.first_cast and birth.first_cast == p.seq and ui.trace and ui.trace:Get() then
		H.trace_decision(u, "spawn_cast", p.target, accepted and "ACK" or (timed_out and "TIMEOUT" or "INVALID"),
			string.format("%s r=%.3f wait=%.3f", p.key or "?", birth.at, now - p.sent_at), now)
	end
	if accepted then
		cb.widen = math.max(0, (cb.widen or 0) - 0.008)
		if p.key and s.backoff then s.backoff[p.key] = 0 end
		if p.is_turn_burst then s.next_at = math.min(s.next_at or now, now) end
		s.pending = nil
		return false
	end
	H.release_failed_order(cb, p, u)
	if timed_out then
		if p.key and s.backoff then
			s.backoff[p.key] = now + (p.saw_phase and 0.12 or 0.25)
		end
		if ui.combo_mode and ui.combo_mode:Get() == 2 then
			cb.widen = math.min(0.045, (cb.widen or 0) + 0.01)
		end
	end
	s.pending = nil
	return false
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
	if is_cl and now < (state.clone_manual_until or 0) then return false end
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
	local birth = u == state.clone_ref and state.td_last
	if birth and birth.seen and birth.seen == state.clone_born_at and not birth.first_cast
		and now - birth.seen <= 3 and ui.trace and ui.trace:Get() then
		birth.first_cast = seq
		H.trace_decision(u, "spawn_cast", target, "ORDER", string.format("%s r=%.3f seen_to_cast=%.3f", key, birth.at, now - birth.seen), now)
	end
	local is_item = pre and pre.is_item or (key:sub(1, 5) == "item_")
	local cd_before = pre and pre.cd_before or (ab and (Ability.GetCooldown(ab) or 0) or 0)
	local ch_before = pre and pre.ch_before or H.get_charges_typed(ab, is_item)
	local mp_before = pre and pre.mp_before or (NPC.GetMana(u) or 0)
	local mp_cost = pre and pre.mp_cost or (ab and (Ability.GetManaCost(ab) or 0) or 0)
	local mana = mp_cost > 0 and H.reserve_mana(u, mp_cost, now, seq, mp_before) or nil
	if mana then mana.ab, mana.is_item, mana.cd_before, mana.ch_before = ab, is_item, cd_before, ch_before end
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
			local prev_reserves = prev_p and prev_p.prev_reserves or nil
			if prev_p and (prev_p.mana or prev_p.tag == "cc" or prev_p.tag == "cc_side" or prev_p.tag == "n_aoe"
				or prev_p.tag == "sil" or prev_p.tag == "linken" or prev_p.tag == "eblade" or prev_p.tag == "nullifier") then
				if not prev_reserves then prev_reserves = {} end
				prev_p.prev_reserves = nil
				prev_reserves[#prev_reserves + 1] = prev_p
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
				mana = mana,
				free_at = math.max(prev_p and prev_p.free_at or 0, now + burst_wait),
				deadline = math.max(prev_p and prev_p.deadline or 0, now + turn + ping * 2 + 0.18 + legit_pad),
				saw_phase = false,
				tag = tag,
				target = target,
				is_turn_burst = true,
				prev_reserves = prev_reserves,
			}
			if mana then mana.expire = math.max(mana.expire, s.pending.deadline) end
			if prev_reserves then
				for i = 1, #prev_reserves do
					local m = prev_reserves[i].mana
					if m then m.expire = math.max(m.expire, s.pending.deadline) end
				end
			end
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
			mana = mana,
			free_at = now + wait_t,
			deadline = now + cp + turn + ping * 2 + (cp > 0.02 and 0.24 or 0.12) + legit_pad,
			saw_phase = false,
			tag = tag,
			target = target,
		}
		if mana then mana.expire = math.max(mana.expire, s.pending.deadline) end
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

function H.td_allowed(tag, now)
	local mode = ui.td_policy:Get()
	if mode == 2 or state.clone_missing_at or (state.td_pending_until and now < state.td_pending_until) then return false end
	if state.clone_ref and Entity.IsNPC(state.clone_ref) and Entity.IsAlive(state.clone_ref) then return false end
	if tag == "ult" then return ui.abilities_main:Get("arc_warden_tempest_double") == true end
	if tag == "ult_cl" then
		return ui.clone_spawn_for_combo:Get() and (ui.clone_key_mode:Get() == 0 or (ui.clone_key_mode:Get() == 1 and ui.td_repeat:Get())
			or (state.td_window ~= nil and now <= state.td_window))
	end
	if tag == "ult_df" then return ui.td_field:Get() end
	if tag == "ult_omni" then return mode == 0 and ui.td_omni and ui.td_omni:Get() and ui.dfield_omnislash:Get() end
	if tag == "ult_save" then return ui.td_save:Get() end
	if tag == "ult_push" then return ui.escape_use_ult:Get() end
	if tag == "blk_ult" or tag == "blk_roll" then return mode == 0 and ui.ai_use_ult:Get() end
	return false
end

function H.send_td(me, ult, pos, now, tag, target, detail)
	if not H.td_allowed(tag, now) or not pos or not H.is_ability_ready(me, ult, now) then return false end
	if not H.cast_pos(me, ult, pos, now, tag, target) then return false end
	state.td_window = nil
	state.td_pending_until = now + 0.55
	state.td_last = {at = now, tag = tag, detail = detail, target = target}
	local why = tag .. (detail and (" / " .. detail) or "")
	H.trace_decision(me, "tempest_double", target, "ORDER", why, now)
	H.log_dbg("R order " .. why)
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

function H.move_unit(u, pos, now, force, min_int, use_minimap, min_dist)
	if not u or not pos then return false end
	if state.slash_lock and state.slash_lock[u] then return false end
	local upos = H.get_pos(u)
	if upos and (not force) and H.dist2d_xy(upos.x, upos.y, pos.x, pos.y) < (min_dist or 28) then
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
	if state.slash_lock and state.slash_lock[u] and (not tpos or dist > atk_r) then return false end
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
	if (Ability.GetCooldown(ab) or 0) > math.max(0.35, e.trap_rem or 0) then return false end
	local mc = Ability.GetManaCost(ab) or 0
	if (NPC.GetMana(e.ent) or 0) < mc then return false end
	return true, math.max(0, Ability.GetCastPoint(ab) or 0)
end

function H.should_skip_spark_late(u, ab, e, now, combat_attack)
	if not (ui.spark_skip_late and ui.spark_skip_late:Get()) then return false, "priority_off" end
	if not u or not e or not e.ent then return false end
	if e.dormant then return false, "fog" end
	if e.ethereal then return false, "attack_immune" end
	if e.invuln or (e.trap_rem or 0) > 0 then return false, "trap" end
	if (e.bkb_rem or 0) > 0.05 then return false, "bkb_expiry" end
	local upos = H.get_pos(u)
	if not upos then return false end
	local atk_r = H.attack_range(u)
	local dist = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
	local skip_lim = ui.spark_skip_dist and ui.spark_skip_dist:Get() or 0
	local lim = (skip_lim > 0) and skip_lim or (atk_r + 35)
	if dist > lim then return false, "distance" end
	if NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DISARMED) then return false, "disarmed" end
	if e.blade_mail and H.bm_blocks_attack(u, e, now) then return false, "attack_unsafe" end
	local spark = H.spark_damage(u, ab, e.ent)
	local hp = e.hp or 9999
	local finish = hp <= spark * 1.15
	local has_blink = H.find_item(u, "item_blink") ~= nil
	local has_bt = H.find_item(u, "item_bloodthorn") ~= nil
	local lvl_thr = ui.spark_skip_lvl and ui.spark_skip_lvl:Get() or 0
	local min_thr = ui.spark_skip_min and ui.spark_skip_min:Get() or 0
	local lvl_hit = lvl_thr > 0 and (NPC.GetCurrentLevel(u) or 1) >= lvl_thr
	local min_hit = min_thr > 0 and (H.dota_time() / 60) >= min_thr
	local would_skip = (has_blink and has_bt) or lvl_hit or min_hit
		or (((e.cc_rem or 0) >= 1.2 or (e.sil_rem or 0) >= 1.2) and has_bt and dist <= atk_r)
	local away_spd = (e.running and (e.spd or 0) >= 80 and dist > 1)
		and (((e.vx or 0) * (e.x - upos.x) + (e.vy or 0) * (e.y - upos.y)) / dist) or 0
	local dps_skip = false
	if combat_attack and dist <= atk_r and e.visible and not e.is_summon and H.bt_window_hits then
		local is_close = dist <= 350
		local ping = H.ping_out()
		local turn = math.max(0, NPC.GetTimeToFacePosition(u, H.ground_pos(e.x, e.y)) or 0)
		local cast = Ability.GetCastPoint(ab) or 0.3
		local window = ping + turn + cast + H.ability_sv(ab, "base_activation_delay", 1.5)
		local eff_win = window
		if away_spd > 40 then
			local hold_t = math.max(e.cc_rem or 0, e.root_rem or 0)
			if e.running and (e.spd or 0) >= 35 and (e.hex_rem or 0) >= hold_t then hold_t = e.root_rem or 0 end
			if hold_t < window then
				local pspd = NPC.GetAttackProjectileSpeed and NPC.GetAttackProjectileSpeed(u)
				local flight = dist / (pspd and pspd > 0 and pspd or 900)
				local reach_win = hold_t + math.max(0, atk_r - dist) / away_spd + flight
				if reach_win < eff_win then eff_win = reach_win end
			end
		end
		local hits, early, extra = H.bt_window_hits(u, e, now, eff_win, turn + ping, ping, true)
		local n = hits + early + (extra or 0)
		local hit = math.max(0, NPC.GetTrueDamage(u) or 0) * math.max(0, NPC.GetArmorDamageMultiplier(e.ent) or 0)
		if n > 0 and hit > 0 then
			hit = hit * (1 - H.enemy_evasion(e) / 100)
			local hp_phys = hp
			if H.get_barriers then
				local phys_b, _, all_b = H.get_barriers(e.ent)
				hp_phys = hp + (phys_b or 0) + (all_b or 0)
			end
			if hit * n >= hp_phys * 1.10 then return true, "attack_finish" end
			if H.is_winding_up and H.is_winding_up(u, now) and hit > 0 then return true, "attack_windup" end
			if not would_skip and lvl_thr == 0 and min_thr == 0 and not finish then
				local interval = math.max(0.14, NPC.GetSecondsPerAttack(u, false) or 1)
				local a = state.atk and state.atk[Entity.GetIndex(u)]
				local gap = math.max(0, (a and a.next_ready_at or 0) - now - ping - turn)
				local lost = math.min(n * hit, hit * math.max(0, cast - gap) / interval)
				if lost >= spark or (is_close and e.attacking and n >= 3 and n * hit >= spark * 2 and lost > 0) then
					would_skip = true
					dps_skip = true
				end
			end
		end
	end
	if finish then return false, "spark_finish" end
	if not would_skip then return false, "normal" end
	if (ui.spark_chase_slow == nil or ui.spark_chase_slow:Get())
		and dist >= math.max(300, atk_r * 0.52)
		and (e.cc_rem or 0) < 0.35 and e.running and (e.spd or 0) >= 180
	then
		if away_spd >= 140 then
			local recent_sp = (state.combat.last_spark_target == e.ent) and ((now - (state.combat.last_spark_at or 0)) < 1.15)
			local sp_mod = NPC.GetModifier(e.ent, "modifier_arc_warden_spark_wraith_purge")
			local sp_rem = sp_mod and ((Modifier.GetDieTime(sp_mod) or 0) - now) or 0
			local fx_mod = NPC.GetModifier(e.ent, "modifier_arc_warden_flux")
			local fx_rem = fx_mod and ((Modifier.GetDieTime(fx_mod) or 0) - now) or 0
			if (not recent_sp) and sp_rem <= 0.55 and (fx_rem <= 1.65 or dist >= atk_r * 0.70) then
				return false, "chase_slow"
			end
		end
	end
	return true, dist <= 350 and "attack_close" or (dps_skip and "attack_dps" or "skip_late")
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
	local hold = math.max(e.cc_rem or 0, e.root_rem or 0)
	if e.running and (e.spd or 0) >= 35 and (e.hex_rem or 0) >= hold then hold = e.root_rem or 0 end
	if e.dormant then
		if e.spark_fog_sent or not e.last_seen_at then return nil end
		local fog_el = math.max(0, now - e.last_seen_at)
		local fvx, fvy = e.fog_vx or 0, e.fog_vy or 0
		local flen = math.sqrt(fvx * fvx + fvy * fvy)
		local speed = math.min(flen, (e.ms or 300) * 1.02)
		if fog_el > math.min(0.90, radius * 0.8 / math.max(1, e.ms or speed))
			or (ui.fog_memory and fog_el > ui.fog_memory:Get()) then
			H.trace_decision(u, "spark", e.ent, "SKIP", "fog_stale", now)
			return nil
		end
		px, py = e.last_seen_x or e.x, e.last_seen_y or e.y
		if smart and ui.spark_anti_strafe and ui.spark_anti_strafe:Get() and e.running
			and (flen < 40 or (e.spd or 0) < 35 or e.spark_static or now < (e.spark_weave_until or 0)
				or (e.spark_run_at and e.last_seen_at - e.spark_run_at < 0.10)) then
			H.trace_decision(u, "spark", e.ent, "SKIP", "fog_uncertain", now)
			return nil
		end
		if speed >= 40 then
			local turn = math.max(0, NPC.GetTimeToFacePosition(u, H.ground_pos(px, py)) or 0)
			local elapsed = math.max(0, fog_el - hold)
			local future = math.max(0, total_delay + turn - math.max(0, hold - fog_el))
			local travel = speed * (elapsed + future)
			local lead = smart and (ui.spark_lead and ui.spark_lead:Get() or 95) * 0.01 or 0.65
			local dist = math.min(1150, speed * (elapsed + future * lead))
			if lead >= 0.65 and travel - dist > radius * 0.75 then return nil end
			local dx, dy = fvx / flen * dist, fvy / flen * dist
			local lx, ly = px, py
			for step = 1, 8 do
				local tx, ty = px + dx * (step / 8), py + dy * (step / 8)
				if not H.is_walkable(tx, ty) then break end
				lx, ly = tx, ty
			end
			if H.dist2d_xy(lx, ly, px + dx, py + dy) > radius * 0.65 then return nil end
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
		local tp_turn = math.max(0, NPC.GetTimeToFacePosition(u, H.ground_pos(e.x, e.y)) or 0)
		if tp_rem <= total_delay + tp_turn + 0.15 then
			H.trace_decision(u, "spark", e.ent, "SKIP", "tp_leaves_early", now)
			return nil
		end
		is_trap = true
	elseif smart and ui.spark_traps and ui.spark_traps:Get() and (e.trap_rem or 0) > 0 then
		if e.trap_rem < cp + 0.04 then return nil end
		is_trap = true
	elseif e.invuln then
		return nil
	end

	local arrival_x, arrival_y
	local spread_forward = false
	local move_dir_x, move_dir_y = 0, 0
	local is_moving_pred = false
	local move_t = 0
	local moving_cast = false
	if (not is_trap) and smart then
		local turn = math.max(0, NPC.GetTimeToFacePosition(u, H.ground_pos(e.x, e.y)) or 0)
		move_t = math.max(0, total_delay + turn - hold)
		local lead = (ui.spark_lead and ui.spark_lead:Get() or 95) * 0.01
		local anti = ui.spark_anti_strafe and ui.spark_anti_strafe:Get()
		local run_age = e.spark_run_at and now - e.spark_run_at
		local steady = run_age and run_age >= 0.20
		moving_cast = e.running and not e.channeling and not e.spark_static
			and (not e.attacking or (steady and (e.spd or 0) >= 120))
		if not moving_cast then
			if anti and lead > 0 and e.running and not e.attacking and not e.channeling and e.spark_pause_at
				and now - e.spark_pause_at < 0.055 and move_t * (e.ms or 0) > radius then
				H.trace_decision(u, "spark", e.ent, "SKIP", "sample_stop", now)
				return nil
			end
			move_t = 0
		end
		if move_t == 0 and lead > 0 and (not e.running or e.attacking) and (not e.channeling) and hold < 0.45
			and e.pause_at and (now - e.pause_at) <= 0.55 and (e.pause_spd or 0) >= 100
		then
			local lm_spd = e.pause_spd
			local b_nx, b_ny = (e.pause_vx or 0) / lm_spd, (e.pause_vy or 0) / lm_spd
			local b_dist = math.min(lm_spd * 0.42 * lead, radius * 0.36)
			local bx, by = e.x, e.y
			for step = 1, 4 do
				local frac = step / 4
				local tx, ty = e.x + b_nx * b_dist * frac, e.y + b_ny * b_dist * frac
				if H.is_walkable(tx, ty) then
					bx, by = tx, ty
				else
					break
				end
			end
			px, py = bx, by
		end
		if move_t > 0 then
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
			local straight_age = now - (e.straight_since or now)
			local zigzag, erratic, weaving = false, false, false
			local requested_lead = lead
			if anti then
				local dot_f = nx * fx + ny * fy
				zigzag = now < (e.zigzag_until or 0) and straight_age < 0.18
				weaving = now < (e.spark_weave_until or 0) and not steady
				if not weaving and lead > 0 and move_t * math.max(spd, e.ms or 0) > radius then
					if now - (e.spark_turn_at or -1) < 0.08 then
						H.trace_decision(u, "spark", e.ent, "SKIP", "sample_turn", now)
						return nil
					end
					if (run_age and run_age < 0.06 and straight_age < 0.10)
						or (e.last_t and not run_age and (e.spd or 0) < 35) then
						H.trace_decision(u, "spark", e.ent, "SKIP", "sample_run", now)
						return nil
					end
				end
				erratic = not steady and (weaving or e.turning or dot_f < 0.72 or zigzag)
				if erratic then
					lead = lead * 0.85
				elseif not steady then
					lead = lead / (1 + math.min(0.15, (e.strafe_score or 0) * 0.12))
				end
			end
			local steady_run = (not erratic) and (not zigzag) and (not weaving) and straight_age >= 0.35
			local use_spd = math.min(spd, (e.ms or 320) * 1.05)
			if steady_run and e.running and (e.ms or 0) >= 260 and spd >= (e.ms or 0) * 0.82 then
				use_spd = math.max(use_spd, e.ms * 0.96)
			end
			if e.has_flux and move_t > 0.2 then
				local fx_mod = NPC.GetModifier(e.ent, "modifier_arc_warden_flux")
				local fx_rem = fx_mod and math.max(0, (Modifier.GetDieTime(fx_mod) or 0) - now) or 0
				if fx_rem > 0 and fx_rem < move_t then
					use_spd = use_spd * ((fx_rem + (move_t - fx_rem) * 1.18) / move_t)
				end
			end
			local function calc_disp(raw_d)
				local lead_d = raw_d * lead
				if lead <= 0 then return 0 end
				if (e.spd or 0) < 35 then return math.min(lead_d, radius * 0.55) end
				if weaving then return math.min(lead_d, raw_d * 0.35, radius * 0.38) end
				if zigzag or erratic then return math.min(lead_d, raw_d * 0.48, radius * 0.72) end
				if not steady_run then
					local opt = math.max(raw_d * 0.45, raw_d - radius * 0.72)
					return math.min(lead_d, opt, 1250, radius * 3.15)
				end
				local opt = math.max(raw_d * 0.50, raw_d - radius * 0.65)
				return math.min(lead_d, opt, 1250, radius * 3.35)
			end
			if lead > 0 and (e.spd or 0) >= 35 then
				local d = math.min(cast_r, calc_disp(use_spd * move_t))
				local aim = H.ground_pos(e.x + nx * d, e.y + ny * d)
				local face = math.max(0, NPC.GetTimeToFacePosition(u, aim) or 0)
				move_t = math.max(0, total_delay + face - hold)
			end
			local raw_d = use_spd * move_t
			local disp = calc_disp(raw_d)
			local cb = state.combat
			if not steady_run and not weaving and not e.turning and e.running and (e.spd or 0) >= 120
				and straight_age >= 0.08 and (not run_age or run_age >= 0.08) and now >= (e.spark_weave_until or 0)
				and nx * fx + ny * fy >= 0.72 and (e.cc_rem or 0) < 0.5 and move_t > 0.25
				and requested_lead >= 0.65 and raw_d > radius and ui.spark_stagger and ui.spark_stagger:Get()
				and cb.last_spark_target == e.ent and cb.last_spark_pos and cb.last_spark_at
				and now >= cb.last_spark_at and now - cb.last_spark_at < 1.15
			then
				local prev = cb.last_spark_pos
				local tx, ty = e.x + nx * raw_d, e.y + ny * raw_d
				local next_d = math.min(raw_d * requested_lead, raw_d - radius * 0.45, radius * 3.35, 1250)
				if next_d - disp > radius * 0.12 and raw_d - next_d <= radius * 0.85
					and H.dist2d_xy(prev.x, prev.y, e.x + nx * disp, e.y + ny * disp) < radius * 0.40
					and H.dist2d_xy(prev.x, prev.y, tx, ty) > radius * 0.72 then
					disp, arrival_x, arrival_y, spread_forward = next_d, tx, ty, true
				end
			end
			if steady_run and (e.spd or 0) >= 35 and (not weaving) and requested_lead >= 0.65 then
				if raw_d - disp > radius * 0.85 then
					H.trace_decision(u, "spark", e.ent, "SKIP", "beyond_prediction", now)
					return nil
				end
				arrival_x, arrival_y = e.x + nx * raw_d, e.y + ny * raw_d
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
			if arrival_x and (last_x ~= e.x + dx or last_y ~= e.y + dy)
				and H.dist2d_xy(px, py, arrival_x, arrival_y) > radius * 0.90 then
				H.trace_decision(u, "spark", e.ent, "SKIP", "path_cut_short", now)
				return nil
			end
		end
	elseif not is_trap then
		local t_fb = math.max(0, total_delay * 0.65 - (e.cc_rem or 0))
		if e.running and not e.attacking then
			px = e.x + (e.vx or 0) * t_fb
			py = e.y + (e.vy or 0) * t_fb
		end
	end

	local pred_x, pred_y = px, py
	local anchor_x, anchor_y = arrival_x or px, arrival_y or py
	local error_d = H.dist2d_xy(px, py, anchor_x, anchor_y)
	local budget = math.max(error_d, radius * (arrival_x and 0.88 or 0.72))
	local cb = state.combat
	if smart and not spread_forward and (not is_trap) and is_moving_pred and move_t > 0.25 and e.running and (e.spd or 0) >= 120
		and (e.cc_rem or 0) < 0.5 and ui.spark_stagger and ui.spark_stagger:Get()
		and cb.last_spark_target == e.ent and cb.last_spark_pos and (now - (cb.last_spark_at or 0)) < 1.15
	then
		local dprev = H.dist2d_xy(px, py, cb.last_spark_pos.x, cb.last_spark_pos.y)
		if dprev < radius * 0.40 and arrival_x then
			local cur_lead_d = H.dist2d_xy(e.x, e.y, pred_x, pred_y)
			local back_step = math.min(cur_lead_d, radius * 0.32, math.max(0, radius * 0.90 - error_d))
			local bx = pred_x - move_dir_x * back_step
			local by = pred_y - move_dir_y * back_step
			if H.dist2d_xy(bx, by, cb.last_spark_pos.x, cb.last_spark_pos.y) <= dprev then
				bx, by = anchor_x, anchor_y
			end
			if H.dist2d_xy(bx, by, cb.last_spark_pos.x, cb.last_spark_pos.y) > dprev and H.is_walkable(bx, by) then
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
		local edge_allow = radius
		if arrival_x and H.dist2d_xy(clx, cly, anchor_x, anchor_y) > radius then return nil end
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
				and not Entity.IsHero(c)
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
			local max_dh = math.max(radius * 0.72, base_dh)
			local max_anchor = math.max(budget, H.dist2d_xy(px, py, anchor_x, anchor_y))
			local cands = { { px, py } }
			if arrival_x then cands[2] = { arrival_x, arrival_y } end
			local r1 = radius * 0.42
			local r2 = radius * 0.66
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
					local dh = H.dist2d_xy(cx, cy, anchor_x, anchor_y)
					if dh <= max_anchor and H.dist2d_xy(cx, cy, pred_x, pred_y) <= max_dh
						and (i == 1 or H.is_walkable(cx, cy)) then
						local blockers = 0
						local min_margin = 9999
						for j = 1, nc do
							local dc = H.dist2d_xy(cx, cy, creeps[j].x, creeps[j].y)
							if dc <= radius + 24 then
								local margin = dc - dh
								if margin < min_margin then min_margin = margin end
								if dc <= dh + 28 then
									blockers = blockers + 1
								end
							end
						end
						if i == 1 and blockers == 0 then
							best_x, best_y, best_blocked = cx, cy, false
							break
						end
						local sc = -blockers * 1800 - dh - H.dist2d_xy(cx, cy, px, py) * 0.25
						if blockers == 0 then sc = sc + 10000 end
						sc = sc + math.min(64, min_margin) * 0.5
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

	if spread_forward and (not H.is_walkable(px, py)
		or H.dist2d_xy(px, py, cb.last_spark_pos.x, cb.last_spark_pos.y) < radius * 0.12) then
		H.trace_decision(u, "spark", e.ent, "SKIP", "duplicate_prediction", now)
		return nil
	end
	if arrival_x and H.dist2d_xy(px, py, arrival_x, arrival_y) > radius * 0.96 then
		H.trace_decision(u, "spark", e.ent, "SKIP", "outside_prediction", now)
		return nil
	end
	if not is_trap and not moving_cast and (not e.running or e.attacking or e.channeling or hold >= total_delay)
		and H.dist2d_xy(px, py, e.x, e.y) > radius then
		H.trace_decision(u, "spark", e.ent, "SKIP", "outside_trigger", now)
		return nil
	end
	local pos = H.ground_pos(px, py)
	if is_trap and not tp_mod then
		local tick = GlobalVars and GlobalVars.GetIntervalPerTick and GlobalVars.GetIntervalPerTick() or 0
		if tick <= 0 or tick > 0.1 then tick = 1 / 30 end
		local turn = math.max(0, NPC.GetTimeToFacePosition(u, pos) or 0)
		local ready = total_delay + turn
		local reserve = math.max(0.12, tick * 2)
		local escape, escape_cp = H.enemy_has_instant_escape(e)
		if escape then reserve = reserve + math.max(tick, think_pad - escape_cp) end
		if e.trap_rem > ready + reserve then return nil end
	end
	return pos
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

function H.try_spark_wraith(u, e, now, is_clone, combat_attack)
	local rules = H.combat_ui(u, is_clone)
	if not rules.abilities_main:Get("arc_warden_spark_wraith") then return false end
	local ab = NPC.GetAbility(u, "arc_warden_spark_wraith")
	if not H.is_ability_ready(u, ab, now) then return false end
	local skip, reason = H.should_skip_spark_late(u, ab, e, now, combat_attack)
	if skip then
		H.trace_decision(u, "spark", e.ent, "SKIP", reason or "skip_late", now)
		return false
	end
	local act_delay = H.ability_sv(ab, "base_activation_delay", 1.5)
	local think_pad = H.ability_sv(ab, "think_interval", 0.2) * 0.5
	local cp = Ability.GetCastPoint(ab) or 0.3
	local total_delay = cp + act_delay + think_pad + H.ping_out()
	if ui.respect_bkb and ui.respect_bkb:Get() and (e.debuff_immune or e.magic_immune) then
		local brem = e.bkb_rem or 0
		if brem <= 0.05 or brem > total_delay + 0.65 then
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
	local turn = math.max(0, NPC.GetTimeToFacePosition(u, pos) or 0)
	local eta = total_delay + turn
	if ui.respect_bkb and ui.respect_bkb:Get() and (e.debuff_immune or e.magic_immune) then
		local brem = e.bkb_rem or 0
		if brem <= 0.05 or brem > eta + 0.08 then
			H.trace_decision(u, "spark", e.ent, "SKIP", "bkb", now)
			return false
		end
	end
	if H.cast_pos(u, ab, pos, now, "spark", e.ent) then
		if e.dormant then e.spark_fog_sent = true end
		state.combat.last_spark_at = now
		state.combat.last_spark_target = e.ent
		state.combat.last_spark_pos = pos
		if ui.trace and ui.trace:Get() then
			local p = H.get_pos(u)
			local d = p and H.dist2d_xy(p.x, p.y, e.x, e.y) or -1
			local fields = 0
			for _, f in pairs(state.fields or {}) do
				if p and (f.die_time or 0) > now and H.dist2d_xy(p.x, p.y, f.x, f.y) <= (f.r or 300) then fields = fields + 1 end
			end
			local info = string.format("%s id=%d dist=%.0f hp=%.0f ghost=%d fields=%d target=%.0f,%.0f v=%.0f,%.0f aim=%.0f,%.0f eta=%.2f",
				reason or "normal", e.idx or 0, d, e.hp or -1, e.ethereal and 1 or 0, fields,
				e.x, e.y, e.vx or 0, e.vy or 0, pos.x, pos.y, eta)
			H.trace_decision(u, "spark", e.ent, "CAST", info, now)
			if state.trace and e.idx then
				local checks = state.trace.spark_checks or {}
				state.trace.spark_checks = checks
				checks[#checks + 1] = { caster = u, idx = e.idx, target = e.ent, order = now,
					x = pos.x, y = pos.y, due = now + eta }
			end
		end
		return true
	end
	return false
end

function H.active_fields_list(now, margin)
	local out, until_time = {}, now + (margin or 0.12)
	for _, f in pairs(state.fields) do
		if f and (f.die_time or 0) > until_time then
			out[#out + 1] = f
		end
	end
	return out
end

function H.find_double_lens(fields, ref_x, ref_y, allow_wide)
	local best = nil
	local best_pri = -1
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
			local tight = D >= min_r * 1.45 and D < (r1 + r2 - 1.0) and half_w <= 48
			local wide_ok = allow_wide and not tight and D >= min_r * 0.85 and D < (r1 + r2 - 1.0)
			if tight or wide_ok then
				local a = H.field_lens_axis(r1, r2, D)
				local h2 = r1 * r1 - a * a
				if h2 > 16 then
					local ux, uy = dx / D, dy / D
					local mx = f1.x + ux * a
					local my = f1.y + uy * a
					local half_ch = math.sqrt(h2)
					local dd = H.dist2d_xy(mx, my, ref_x, ref_y)
					local pri
					if tight then
						pri = (dd <= 340) and 3 or 1
					else
						local ref_in = H.dist2d_xy(ref_x, ref_y, f1.x, f1.y) <= r1 + 24
							and H.dist2d_xy(ref_x, ref_y, f2.x, f2.y) <= r2 + 24
						pri = ref_in and 2 or 0
					end
					if pri > best_pri or (pri == best_pri and dd < best_d) then
						best_pri = pri
						best_d = dd
						best = {
							f1 = f1, f2 = f2,
							mx = mx, my = my,
							ux = ux, uy = uy,
							px = -uy, py = ux,
							half_ch = half_ch,
							half_w = math.max(0.5, half_w),
							tight = tight,
							die_time = math.min(f1.die_time, f2.die_time),
						}
					end
				end
			end
		end
	end
	return best
end

function H.double_lens_active(lens, x, y)
	if not lens then return false end
	if lens.tight then return H.dist2d_xy(x, y, lens.mx, lens.my) <= 340 end
	local r1, r2 = lens.f1.r or 300, lens.f2.r or 300
	return H.dist2d_xy(x, y, lens.f1.x, lens.f1.y) <= r1 + 24
		and H.dist2d_xy(x, y, lens.f2.x, lens.f2.y) <= r2 + 24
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
		if H.dist2d_xy(qx, qy, f1.x, f1.y) <= raw_r1 - 0.8
			and H.dist2d_xy(qx, qy, f2.x, f2.y) <= raw_r2 - 0.8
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
	local tal = NPC and NPC.GetAbility and NPC.GetAbility(u, "special_bonus_unique_arc_warden_5")
	if tal and Ability.GetLevel(tal) > 0 then
		local lvl = math.max(1, Ability.GetLevel(ab) or 1)
		local std_base = 625 + (lvl - 1) * 75
		local base = (Ability and Ability.GetCastRange and Ability.GetCastRange(ab)) or 0
		if base > 0 and base <= std_base + 15 then
			r = math.max(r, base + 200 + ((NPC and NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(u)) or 0))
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

	local lens = H.find_double_lens(fields, upos.x, upos.y, true)
	if H.double_lens_active(lens, upos.x, upos.y) then
		if is_clone and main_alive_near then
			return nil, false, false
		end
		if not lens.tight and omni and omni.is_omnislash then return nil, true, false end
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
				return lp, true, true, 0.25
			end
		end
		if in_f1 and in_f2 then
			return nil, true, false
		end
		if not lens.tight then
			local rf, rr
			if not in_f2 then
				rf, rr = lens.f2, r2 - 4
			elseif not in_f1 then
				rf, rr = lens.f1, r1 - 4
			end
			if rf then
				local dx, dy = upos.x - rf.x, upos.y - rf.y
				local d = math.sqrt(dx * dx + dy * dy)
				if d > 1 then
					local rx = rf.x + (dx / d) * rr
					local ry = rf.y + (dy / d) * rr
					if H.dist2d_xy(rx, ry, lens.f1.x, lens.f1.y) <= r1 - 0.8
						and H.dist2d_xy(rx, ry, lens.f2.x, lens.f2.y) <= r2 - 0.8
						and H.is_walkable(rx, ry) then
						return H.ground_pos(rx, ry), true, true, 0.25
					end
				end
			end
		end
		if H.is_walkable(lens.mx, lens.my) then
			return H.ground_pos(lens.mx, lens.my), true, true, 0.25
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

	if omni and omni.is_omnislash then return nil, true, false end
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

function H.slash_origin(unit)
	return (Entity.GetNetOrigin and Entity.GetNetOrigin(unit)) or H.get_pos(unit)
end

function H.slash_source(u, enemy, now)
	if not enemy or not Entity.IsNPC(enemy) or not Entity.IsAlive(enemy) or Entity.IsDormant(enemy) then return nil end
	local p, j = H.slash_origin(u), H.slash_origin(enemy)
	if not p or not j or H.dist2d(p, j) > 150 then return nil end
	local mod = NPC.GetModifier(enemy, "modifier_juggernaut_omnislash")
		or NPC.GetModifier(enemy, "modifier_juggernaut_swift_slash")
	local handle = mod and type(Modifier.GetField) == "function" and Modifier.GetField(mod, "m_hTarget")
	if not mod then mod = NPC.GetModifier(enemy, "modifier_juggernaut_omnislash_invulnerability") end
	if not mod then return nil end
	if type(handle) == "userdata" and handle ~= u then return nil end
	if type(handle) == "number" and handle > 0 and handle % 1 == 0 then
		local id = handle & 0x3FFF
		if id ~= 0 and id ~= 0x3FFF and id ~= Entity.GetIndex(u) then return nil end
	end
	local expiry = Modifier.GetDieTime(mod)
	if expiry and expiry > 0 and expiry <= now then return nil end
	return { ent = enemy, x = j.x, y = j.y, is_omnislash = true, expire = expiry }
end

function H.has_omnislash_or_duel(u, skip_omni, exclude_ent)
	if not u then return nil end
	local upos = H.get_pos(u)
	if not upos then return nil end
	local now = GameRules.GetGameTime()
	if not skip_omni then
		for k, rec in pairs(state.omni) do
			if now < rec.expire and rec.jugg and Entity.IsNPC(rec.jugg) and Entity.IsAlive(rec.jugg) then
				if not exclude_ent or rec.jugg ~= exclude_ent then
					local threat = H.slash_source(u, rec.jugg, now)
					if threat then return threat end
				end
			else
				state.omni[k] = nil
			end
		end
	end
	local elist = state.enemy_list
	for i = 1, #elist do
		local e = elist[i]
		if (not skip_omni) and e.is_omnislash and not state.omni[e.idx] and (not exclude_ent or e.ent ~= exclude_ent) then
			local threat = H.slash_source(u, e.ent, now)
			if threat then return threat end
		end
		if e.is_duel and H.dist2d_xy(upos.x, upos.y, e.x, e.y) <= 320 and NPC.HasModifier(u, "modifier_legion_commander_duel") then
			return e
		end
	end
	return nil
end

function H.slash_center(caster, pos, enemy, offset, reach, walking)
	local dx, dy = enemy.x - pos.x, enemy.y - pos.y
	local len = math.sqrt(dx * dx + dy * dy)
	local from = H.slash_origin(caster)
	if not from or len < 1 or offset <= 0 then return nil end
	local best, cost
	for side = -1, 1, 2 do
		local step = side * offset / len
		local x, y = pos.x - dy * step, pos.y + dx * step
		local dist = H.dist2d_xy(from.x, from.y, x, y)
		if dist <= reach and (not walking or H.is_walkable(x, y)) then
			local center = H.ground_pos(x, y)
			local turn = NPC.GetTimeToFacePosition(caster, center) or 0
			local score = turn + dist * 0.00005
			if not cost or score < cost then best, cost = center, score end
		end
	end
	return best
end

function H.slash_edge(pos, enemy, fields, speed, now)
	local ms = math.max(100, speed or 310)
	local vx, vy = enemy.x - pos.x, enemy.y - pos.y
	local best, travel
	local any_in_cover = false
	for i = 1, #fields do
		local f = fields[i]
		local radius = f.r or 300
		local near = H.dist2d(pos, f)
		if near <= radius + 100 and radius > 2 then
			local rem = (now and f.die_time) and (f.die_time - now) or nil
			local outer = H.dist2d(enemy, f)
			local mirror = H.dist2d_xy(2 * pos.x - enemy.x, 2 * pos.y - enemy.y, f.x, f.y)
			if near < radius and outer > radius and (not rem or rem > 0.18) then
				if mirror > radius then return nil, true end
				any_in_cover = true
			end
			local rim = radius - 1
			local f_best, f_travel
			local function consider(angle, check_axis)
				local x, y = f.x + rim * math.cos(angle), f.y + rim * math.sin(angle)
				local d = H.dist2d_xy(pos.x, pos.y, x, y)
				if d <= radius + 2 and (not f_travel or d < f_travel) and H.is_walkable(x, y)
					and (not check_axis or (
						H.dist2d_xy(x + vx, y + vy, f.x, f.y) > radius
						and H.dist2d_xy(x - vx, y - vy, f.x, f.y) > radius
						and H.dist2d_xy(2 * x - enemy.x, 2 * y - enemy.y, f.x, f.y) > radius
					))
					and (not rem or rem > (d / ms + 0.35)) then
					f_best, f_travel = H.ground_pos(x, y), d
				end
			end
			if outer > radius then
				local axis = math.atan(enemy.y - f.y, enemy.x - f.x)
				local angle = math.acos(rim / outer)
				consider(axis + angle, false)
				consider(axis - angle, false)
			end
			if not f_travel and near > 1 then
				consider(math.atan(pos.y - f.y, pos.x - f.x), true)
			elseif not f_travel then
				local axis = math.atan(enemy.y - f.y, enemy.x - f.x)
				consider(axis + math.pi * 0.5, true)
				consider(axis - math.pi * 0.5, true)
			end
			if f_travel and (not travel or f_travel < travel) then
				best, travel = f_best, f_travel
			end
		end
	end
	if travel and travel <= 0.75 then return nil, any_in_cover end
	return best, any_in_cover
end

function H.cover_slash(u, clone, pos, enemy, now)
	local w = "arc_warden_magnetic_field"
	local function place(caster)
		local ab = NPC.GetAbility(caster, w)
		if not ab or not H.combat_ui(caster).abilities_main:Get(w) then return false, false, false end
		local reach = H.ability_range(caster, ab, 900)
		local offset = H.ability_sv(ab, "radius", 300) + H.unit_aoe_bonus(caster) - 1
		if not H.is_ability_ready(caster, ab, now) then
			return false, true, (Ability.GetCooldown(ab) or 0) > 0
		end
		local center = H.slash_center(caster, pos, enemy, offset, reach, false)
		if not center then
			local short = reach < offset
			return false, short, short
		end
		if H.cast_pos(caster, ab, center, now, "field_def", nil) then
			state.combat.dfield.first_sent_at = now
			H.order_slot(u).slash_wait = now + H.impact_time(caster, ab, w, center) + 0.18
			if caster == state.clone_ref then state.clone_handled_tick = state.last_sim_tick or -1 end
			H.trace_decision(caster, "omni_field", enemy.ent, "ORDER", string.format("center=%.0f,%.0f", center.x, center.y), now)
			return true, false, false
		end
		return false, true, false
	end
	local sent, clone_backup, ult_backup = place(u)
	if sent or u == state.clone_ref then return sent end
	if clone then
		if not clone_backup or now < (state.clone_manual_until or 0) then return false end
		local ok = place(clone)
		return ok
	end
	if not ult_backup then return false end
	if not H.td_allowed("ult_omni", now) or not H.combat_ui(nil, true).abilities_main:Get(w) then return false end
	local ult = NPC.GetAbility(u, "arc_warden_tempest_double")
	if not H.is_ability_ready(u, ult, now) then return false end
	local range = H.ability_range(u, ult, 0)
	local point = H.slash_center(u, pos, enemy, math.min(380, range - 12), range, true)
	if not point then return false end
	local eta = H.impact_time(u, ult, "arc_warden_tempest_double", point) + 0.45
	if enemy.expire and enemy.expire > 0 and enemy.expire - now <= eta then return false end
	local own_field = NPC.GetAbility(u, w)
	local cd = own_field and Ability.GetCooldown(own_field) or 0
	if cd > 0 and cd <= eta then return false end
	return H.send_td(u, ult, point, now, "ult_omni", enemy.ent, "field_backup")
end

function H.defend_slash(u, clone, enemy, now)
	local is_clone = u == state.clone_ref
	if is_clone and now < (state.clone_manual_until or 0) then return end
	local pos = H.slash_origin(u)
	if not pos or H.dist2d(pos, enemy) < 1 then return end
	local fields = H.active_fields_list(now, 0.04)
	local lens = H.find_double_lens(fields, pos.x, pos.y)
	local paired = lens and H.dist2d_xy(pos.x, pos.y, lens.mx, lens.my) <= 340
	local slot = H.order_slot(u)
	local waiting = now < (slot.slash_wait or 0) or (not is_clone and now - (state.combat.dfield.pair_sent_at or -999) < 0.65)
	local stay_on = ui.dfield_stay and ui.dfield_stay:Get() == true
	local manual_main = (not is_clone) and (now - (state.last_user_main_at or -99) < 0.25)
	local rooted = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_ROOTED)
	local can_move = stay_on and (not manual_main) and (not rooted)
	local ms = math.max(100, NPC.GetMoveSpeed(u) or 310)
	local goal, covered
	if paired then
		local r1, r2 = lens.f1.r or 300, lens.f2.r or 300
		local lens_rem = math.min((lens.f1.die_time or (now + 5)) - now, (lens.f2.die_time or (now + 5)) - now)
		local in_both = H.dist2d_xy(pos.x, pos.y, lens.f1.x, lens.f1.y) <= r1 - 0.8
			and H.dist2d_xy(pos.x, pos.y, lens.f2.x, lens.f2.y) <= r2 - 0.8
		if in_both and lens_rem > 0.18 then
			covered = true
		elseif (not is_clone) and can_move and H.is_walkable(lens.mx, lens.my)
			and lens_rem > (H.dist2d_xy(pos.x, pos.y, lens.mx, lens.my) / ms + 0.35) then
			goal = H.ground_pos(lens.mx, lens.my)
		end
	end
	if not covered and not goal then
		goal, covered = H.slash_edge(pos, enemy, fields, ms, now)
	end
	local has_cover = covered or (can_move and goal ~= nil)
	if has_cover then
		slot.slash_wait = nil
	elseif not waiting then
		waiting = H.cover_slash(u, clone, pos, enemy, now)
	end
	if not (has_cover or waiting) then
		if ui.trace and ui.trace:Get() then
			H.trace_decision(u, "omni_slash", enemy.ent, "SKIP", not stay_on and "stay_off" or (rooted and "rooted" or (manual_main and "manual_main" or "no_cover")), now)
		end
		return
	end
	if not stay_on or manual_main then return end
	if not rooted then
		if goal then
			if H.move_unit(u, goal, now, false, 0.085, nil, 0.25) then
				slot.slash_moving = now
				H.trace_decision(u, "omni_slash", enemy.ent, "ORDER", "move_edge", now)
			end
		elseif covered and (NPC.IsRunning(u) or now - (slot.slash_moving or -99) < 0.2) and now >= (slot.slash_hold or 0) then
			if H.hold_unit(u, now) then
				slot.slash_moving, slot.slash_hold = nil, now + 0.12
				H.trace_decision(u, "omni_slash", enemy.ent, "ORDER", "hold_edge", now)
			end
		end
	end
	state.slash_lock = state.slash_lock or {}
	state.slash_lock[u] = true
	if is_clone then state.clone_handled_tick = state.last_sim_tick or -1 end
end

function H.field_offsets(r1, r2)
	local depth = H.clamp(ui.dfield_overlap:Get(), 2, 25)
	return r1 - depth, r2 - depth
end

function H.field_lens_axis(r1, r2, sep)
	return (r1 * r1 - r2 * r2 + sep * sep) / (2 * sep)
end

function H.solve_double_field(me, clone, now)
	local w_me = NPC.GetAbility(me, "arc_warden_magnetic_field")
	local w_cl = clone and NPC.GetAbility(clone, "arc_warden_magnetic_field") or nil
	if not H.is_ability_ready(me, w_me, now) then return nil, "main_w_unavailable" end
	if not H.is_ability_ready(clone, w_cl, now) then return nil, "clone_w_unavailable" end
	local mpos = H.get_pos(me)
	local cpos = H.get_pos(clone)
	if not mpos or not cpos then return nil end

	local r1 = H.ability_sv(w_me, "radius", 300) + H.unit_aoe_bonus(me)
	local r2 = H.ability_sv(w_cl, "radius", 300) + H.unit_aoe_bonus(clone)
	local cr_me = H.ability_range(me, w_me, 900)
	local cr_cl = H.ability_range(clone, w_cl, 900)
	local off1, off2 = H.field_offsets(r1, r2)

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
			sc = sc + (1 - align) * 55
			if sc > best_score then
				best_score = sc
				best_c1 = H.ground_pos(c1x, c1y)
				best_c2 = H.ground_pos(c2x, c2y)
			end
		end
	end
	if not best_c1 then return nil, "cast_range" end
	return { c1 = best_c1, c2 = best_c2, anchor = H.ground_pos(ax, ay), r = r1, w_me = w_me, w_cl = w_cl }
end

function H.solve_second_field(me, partner, pab, f1, now)
	if not me or not partner or not pab or not f1 then return nil end
	local mpos = H.get_pos(me)
	local ppos = H.get_pos(partner)
	if not mpos or not ppos then return nil end
	local r1 = f1.r or 300
	local dx, dy = mpos.x - f1.x, mpos.y - f1.y
	local d1 = math.sqrt(dx * dx + dy * dy)
	if d1 > r1 + 15 then return nil end
	local r2 = H.ability_sv(pab, "radius", 300) + H.unit_aoe_bonus(partner)
	local cr = H.ability_range(partner, pab, 900)
	local off1, off2 = H.field_offsets(r1, r2)
	local ax, ay = mpos.x, mpos.y
	local walk_dist = 0
	if d1 > off1 then
		ax = f1.x + (dx / d1) * off1
		ay = f1.y + (dy / d1) * off1
		if not H.is_walkable(ax, ay) then return nil end
		walk_dist = d1 - off1
	end
	local threats = {}
	local nt = 0
	local away_x, away_y, near_d = 0, 0, 1e9
	local elist = state.enemy_list
	for i = 1, #elist do
		local e = elist[i]
		if e and e.visible ~= false and not e.dormant and (not e.invuln or e.is_omnislash) and not e.is_summon then
			local d = H.dist2d_xy(ax, ay, e.x, e.y)
			if d <= 1100 then
				nt = nt + 1
				threats[nt] = {
					x = e.x, y = e.y,
					w = e.is_melee and 2.5 or 1.0,
					in1 = H.dist2d_xy(e.x, e.y, f1.x, f1.y) <= r1 + 12,
				}
				if d < near_d then
					near_d = d
					away_x, away_y = ax - e.x, ay - e.y
				end
			end
		end
	end
	local a_len = math.sqrt(away_x * away_x + away_y * away_y)
	if a_len > 1 then
		away_x, away_y = away_x / a_len, away_y / a_len
	end
	local min_sep = off2 * 0.95
	local max_sep = r1 + r2 - 1.0
	local inv_sum = 1 / math.max(1, r1 + r2)
	local best_x, best_y = nil, nil
	local best_score = -1e12
	local function eval_dir(ux, uy)
		local c2x, c2y = ax + ux * off2, ay + uy * off2
		if H.dist2d_xy(ppos.x, ppos.y, c2x, c2y) > cr - 8 then return end
		local sep = H.dist2d_xy(f1.x, f1.y, c2x, c2y)
		if sep < min_sep or sep >= max_sep then return end
		local sc = sep * inv_sum * 240
		for j = 1, nt do
			local th = threats[j]
			if H.dist2d_xy(th.x, th.y, c2x, c2y) <= r2 + 12 then
				if th.in1 then
					sc = sc - 8000 * th.w
				else
					sc = sc - 450 * th.w
				end
			end
		end
		if a_len > 1 then
			sc = sc + (ux * away_x + uy * away_y) * 40
		end
		if sc > best_score then
			best_score = sc
			best_x, best_y = c2x, c2y
		end
	end
	if d1 > 5 then eval_dir(dx / d1, dy / d1) end
	if a_len > 1 then eval_dir(away_x, away_y) end
	for k = 0, 23 do
		local ang = k * (math.pi / 12)
		eval_dir(math.cos(ang), math.sin(ang))
	end
	if not best_x then return nil end
	local me_ms = math.max(1, NPC.GetMoveSpeed(me) or 310)
	local walk_eta = walk_dist / me_ms
	local f1_rem = (f1.die_time or now) - now
	local cast_eta = H.impact_time(partner, pab, "arc_warden_magnetic_field", { x = best_x, y = best_y })
	local ready_eta = cast_eta + walk_eta
	if walk_eta > 0 and partner ~= me and NPC.IsRunning(me) then
		local turn = NPC.GetTimeToFacePosition(me, H.ground_pos(ax, ay))
		if turn and turn <= 0.001 then ready_eta = math.max(walk_eta, cast_eta) end
	end
	if ready_eta + 0.15 >= f1_rem then return nil end
	return { c2 = H.ground_pos(best_x, best_y), anchor = H.ground_pos(ax, ay), walk_dist = walk_dist }
end

function H.needs_auto_double_field(me, clone, fields, now, target, main_slash)
	if not me or not Entity.IsAlive(me) then return false end
	local mpos = H.get_pos(me)
	if not mpos then return false end
	if ui.dfield_omnislash and ui.dfield_omnislash:Get() then
		if main_slash then return true end
		if main_slash == false then
			if H.has_omnislash_or_duel(me, true) then return true end
		elseif H.has_omnislash_or_duel(me) then
			return true
		end
	end
	if not (ui.dfield_auto and ui.dfield_auto:Get()) then return false end
	if not clone then return false, "no_clone" end
	local cpos = H.get_pos(clone)
	if not cpos then return false end
	if ui.dfield_trigger and ui.dfield_trigger:Get() == 1 then
		if not target or not target.ent or not target.visible or target.is_summon or target.invuln then
			return false, "no_visible_target"
		end
		if H.dist2d_xy(mpos.x, mpos.y, target.x, target.y) > 1100 then return false, "target_far" end
		return true, "immediate"
	end
	if H.dist2d(mpos, cpos) > 880 then return false, "clone_far" end

	local my_hp = math.max(1, Entity.GetHealth(me) or 1)
	local my_max = math.max(1, Entity.GetMaxHealth(me) or 1)
	local my_hp_pct = my_hp / my_max

	local me_bt_marked = NPC.HasModifier(me, "modifier_bloodthorn_debuff")
	local elist = state.enemy_list
	local close_danger = 0
	local melee_count, melee_dps, extra_melee = 0, 0, 0
	local proactive_melee = false
	for i = 1, #elist do
		local e = elist[i]
		if e and e.visible ~= false and not e.dormant and not e.invuln and not e.is_summon
			and not e.has_mkb and not me_bt_marked and (e.cc_rem or 0) < 0.45 then
			local dm = H.dist2d_xy(mpos.x, mpos.y, e.x, e.y)
			local dps = e.phys_dps or 60
			local real_phys = (dps >= 115) or (dps >= my_hp * 0.14) or (my_hp_pct < 0.36 and dps >= 65)
			if real_phys and ((e.is_melee and dm <= 520) or dm <= 420) then
				close_danger = close_danger + 1
			end
			if e.is_melee and dm <= 520 and e.attacking then
				melee_count = melee_count + 1
				melee_dps = melee_dps + dps
				if not real_phys then extra_melee = extra_melee + 1 end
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

	if proactive_melee then return true, "heavy_melee" end
	local min_e = H.clamp(ui.dfield_enemies and ui.dfield_enemies:Get() or 2, 1, 5)
	if melee_count >= 2 and (melee_dps >= 115 or melee_dps >= my_hp * 0.14) then
		close_danger = close_danger + extra_melee
	end
	local detail
	if ui.trace and ui.trace:Get() then
		detail = string.format("threats=%d/%d melee_attacking=%d", close_danger, min_e, melee_count)
	end
	return close_danger >= min_e, detail
end

function H.tick_double_field(me, clone, in_combo, now, target, main_slash)
	local df = state.combat.dfield
	local trace = ui.trace and ui.trace:Get()
	local function report(result, reason)
		if not trace then return end
		if result == "SKIP" and now < (df.log_after or 0) then return end
		df.log_after = now + 0.45
		H.trace_decision(me, "double_field", target and target.ent, result, reason, now)
	end
	if clone and now < (state.clone_manual_until or 0) then
		if in_combo then report("SKIP", "manual_pause") end
		return false
	end
	local key_down = ui.dfield_key and ui.dfield_key:IsDown() and not state.capture_wait_up and not Input.IsInputCaptured()
	local mpos = H.get_pos(me)
	if not mpos or not Entity.IsAlive(me) then return false end

	local fields = H.active_fields_list(now)
	local want_auto, trigger
	if not key_down and in_combo then
		want_auto, trigger = H.needs_auto_double_field(me, clone, fields, now, target, main_slash)
	end
	if not (key_down or want_auto) then
		if trigger then report("SKIP", trigger) end
		df.wait_since = nil
		df.active = false
		return false
	end

	local cur_lens = H.find_double_lens(fields, mpos.x, mpos.y, true)
	if H.double_lens_active(cur_lens, mpos.x, mpos.y) then
		df.wait_since = nil
		df.active = true
		if key_down then
			local e_near = H.pick_target(me, mpos, state.combat.target, now)
			local tpos = e_near and H.ground_pos(e_near.x, e_near.y) or nil
			local p_me, _, _, step_min = H.bubble_stay_pos(me, tpos, H.attack_range(me), now, false, true)
			if p_me then
				if e_near and H.bm_blocks_attack(me, e_near, now) then
					H.bm_hold_fire(me, e_near, now, p_me, true, mpos, H.attack_range(me), H.dist2d_xy(mpos.x, mpos.y, e_near.x, e_near.y))
				else
					H.move_unit(me, p_me, now, false, nil, nil, step_min)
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

	if (now - (df.pair_sent_at or -999)) < 0.65 then
		if key_down and clone then
			state.clone_handled_tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
			state.clone_in_main_combo = true
		end
		return key_down
	end

	if not clone then
		if key_down then
			local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
			if H.td_allowed("ult_df", now) and H.is_ability_ready(me, ult, now) and H.can_order(me, now, false) then
				local wx, wy = H.nearest_walkable_pos(mpos.x + 120, mpos.y + 60, 220)
				local sp = wx and H.ground_pos(wx, wy) or mpos
				if H.send_td(me, ult, sp, now, "ult_df", nil) then return true end
			end
			if main_slash then return true end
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

	local field_id = "arc_warden_magnetic_field"
	local hero_w = key_down or ui.abilities_main:Get(field_id)
	local clone_w = key_down or H.combat_ui(clone).abilities_main:Get(field_id)
	local sol, unavailable
	if hero_w and clone_w then
		sol, unavailable = H.solve_double_field(me, clone, now)
	else
		unavailable = hero_w and "clone_w_off" or "main_w_off"
	end
	if not sol then
		if want_auto and hero_w and clone_w and state.clone_born_ref == clone and now - (state.clone_born_at or -999) < 0.35 then
			df.wait_since = df.wait_since or now
		else
			df.wait_since = nil
		end
		if #fields >= 1 then
			local f1, f1_die, f1_d = nil, -1e9, 1e9
			for fi = 1, #fields do
				local fc = fields[fi]
				local dd = H.dist2d_xy(mpos.x, mpos.y, fc.x, fc.y)
				local dt = fc.die_time or 0
				if dd <= (fc.r or 300) + 15 and (dt > f1_die or (dt == f1_die and dd < f1_d)) then
					f1_die = dt
					f1_d = dd
					f1 = fc
				end
			end
			if f1 then
				local w_me = NPC.GetAbility(me, "arc_warden_magnetic_field")
				local w_cl = NPC.GetAbility(clone, "arc_warden_magnetic_field")
				local partner, pab, sol2
				if clone_w and H.is_ability_ready(clone, w_cl, now) and H.can_order(clone, now, false)
					and not (H.ability_in_backoff and H.ability_in_backoff(clone, w_cl, now)) then
					sol2 = H.solve_second_field(me, clone, w_cl, f1, now)
					if sol2 then partner, pab = clone, w_cl end
				end
				if not sol2 and hero_w and H.is_ability_ready(me, w_me, now) and H.can_order(me, now, false)
					and not (H.ability_in_backoff and H.ability_in_backoff(me, w_me, now)) then
					sol2 = H.solve_second_field(me, me, w_me, f1, now)
					if sol2 then partner, pab = me, w_me end
				end
				if partner and pab and sol2 then
					if H.cast_pos(partner, pab, sol2.c2, now, "dfield2", nil) then
						report("ORDER", "complete_second")
						df.active = true
						df.anchor = sol2.anchor
						df.pair_sent_at = now
						df.protect_until = now + 1.2
						if partner == clone then
							state.clone_handled_tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
						end
						if sol2.walk_dist > 1 and partner ~= me
							and (key_down or (ui.dfield_stay and ui.dfield_stay:Get()))
							and (now - (state.last_user_main_at or 0)) >= 0.25 then
							H.move_unit(me, sol2.anchor, now, false, 0.14, nil, 0.25)
						end
						H.log_dbg("Double Field completed Bubble 2")
					end
					return key_down
				end
			end
		end
		report("SKIP", unavailable or "no_solution")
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

	local queue_cap = (ui.combo_mode and ui.combo_mode:Get() == 2) and 10 or 7
	local blocked
	if H.queue_len and not state.bg_mode and H.queue_len() + 2 > queue_cap then blocked = "queue"
	elseif not H.can_order(me, now, false) then blocked = "main_busy"
	elseif not H.can_order(clone, now, false) then blocked = "clone_busy"
	elseif H.ability_in_backoff and (H.ability_in_backoff(me, sol.w_me, now) or H.ability_in_backoff(clone, sol.w_cl, now)) then blocked = "backoff" end
	if blocked then
		report("SKIP", blocked)
		df.wait_since = df.wait_since or now
		if key_down then
			state.clone_handled_tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
			state.clone_in_main_combo = true
		end
		return key_down
	end
	df.wait_since = nil
	df.c1 = sol.c1
	df.c2 = sol.c2
	df.anchor = sol.anchor
	df.r = sol.r
	local c1_ok = H.cast_pos(me, sol.w_me, sol.c1, now, "dfield1", nil)
	local c2_ok = H.cast_pos(clone, sol.w_cl, sol.c2, now, "dfield2", nil)
	if c1_ok and c2_ok then report("ORDER", trigger or (key_down and "manual" or "defense"))
	elseif c1_ok or c2_ok then report("ORDER", c1_ok and "main_only" or "clone_only")
	else report("SKIP", "orders_rejected") end
	if c1_ok and c2_ok then
		df.active = true
		df.pair_sent_at = now
		df.protect_until = now + 1.2
		state.clone_handled_tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
		state.clone_in_main_combo = true
		H.log_dbg(string.format("W pair depth=%d c1=(%.0f,%.0f) c2=(%.0f,%.0f)", ui.dfield_overlap:Get(), sol.c1.x, sol.c1.y, sol.c2.x, sol.c2.y))
	elseif c1_ok or c2_ok then
		df.active = false
		df.pair_sent_at = now
		if c2_ok then
			state.clone_handled_tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
		end
	end
	return key_down
end

function H.field_chase_ok(u, ab, upos, e, atk_r, cx, cy, inner)
	local dx, dy = e.x - upos.x, e.y - upos.y
	local d = math.sqrt(dx * dx + dy * dy)
	if d <= 1 or (e.cc_rem or 0) >= 0.4 or e.has_flux then return true end
	local nx, ny = dx / d, dy / d
	local speed = (e.vx or 0) * nx + (e.vy or 0) * ny
	if speed <= 0 then return true end
	local delay = H.impact_time(u, ab, "arc_warden_magnetic_field", {x=cx, y=cy})
	local gap = d + speed * math.max(0, delay - (e.cc_rem or 0)) - atk_r
	if gap <= 0 then return true end
	local ms = NPC.GetMoveSpeed(u) or 0
	if ms <= speed then return false end
	local t = gap / (ms - speed)
	if t >= H.ability_sv(ab, "duration", 4) then return false end
	return H.dist2d_xy(upos.x + nx * ms * t, upos.y + ny * ms * t, cx, cy) <= inner
end

function H.try_single_field(u, partner, e, now)
	local rules = H.combat_ui(u)
	if not rules.abilities_main:Get("arc_warden_magnetic_field") then return false end
	local ab = NPC.GetAbility(u, "arc_warden_magnetic_field")
	if not H.is_ability_ready(u, ab) then return false end
	local upos = H.get_pos(u)
	if not upos then return false end

	local r = H.ability_sv(ab, "radius", 300) + H.unit_aoe_bonus(u)
	local edge_m = ui.field_edge_margin and ui.field_edge_margin:Get() or 22
	local fmode = ui.field_mode and ui.field_mode:Get() or 0
	local atk_r = H.attack_range(u)

	local omni = (ui.dfield_omnislash and ui.dfield_omnislash:Get()) and H.has_omnislash_or_duel(u) or nil
	if omni and omni.is_omnislash then return false end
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

	local df = state.combat.dfield
	if now - (df.pair_sent_at or -999) < 0.65 or (df.wait_since and now - df.wait_since < 0.40) then return false end
	if state.td_pending_until and now < state.td_pending_until and state.td_last and state.td_last.tag == "ult"
		and ui.dfield_auto:Get() and H.combat_ui(nil, true).abilities_main:Get("arc_warden_magnetic_field") then return false end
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

	local inner = math.max(40, r - edge_m)
	if H.dist2d_xy(upos.x, upos.y, cx, cy) > inner then
		local dx, dy = cx - upos.x, cy - upos.y
		local dl = math.max(1, math.sqrt(dx * dx + dy * dy))
		cx = upos.x + (dx / dl) * inner
		cy = upos.y + (dy / dl) * inner
	end

	local cast_r = H.ability_range(u, ab, 900)
	if H.dist2d_xy(upos.x, upos.y, cx, cy) > cast_r then
		cx, cy = upos.x, upos.y
	end
	if e and not melee_threat and not close_any and not has_near_partner and fmode ~= 1
		and ui.field_no_waste:Get() and not H.field_chase_ok(u, ab, upos, e, atk_r, cx, cy, inner) then
		H.trace_decision(u, "field", e.ent, "SKIP", "chase_outside", now)
		return false
	end
	if H.cast_pos(u, ab, H.ground_pos(cx, cy), now, "field", nil) then
		local zones = state.combat.dfield.sent_zones or {}
		zones[#zones + 1] = { x = cx, y = cy, r = r, at = now }
		state.combat.dfield.sent_zones = zones
		state.combat.dfield.first_sent_at = now
		H.trace_decision(u, "field", e and e.ent or nil, "CAST", "single", now)
		return true
	end
	return false
end

function H.pick_target(me, ref_pos, cur_target, now, is_clone)
	local selection = is_clone and ui.double or ui
	local mode = selection.target_mode and selection.target_mode:Get() or 0
	local max_r = selection.target_radius and selection.target_radius:Get() or 700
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
	local far_relay = dist_e > atk_r + 180 and ui.blink_td_relay:Get() and ui.blink_mode:Get() < 2
		and ui.use_items:Get("item_blink") and H.find_item(me, "item_blink")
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

function H.can_target_spell(e, pierces_bkb, is_single_target, is_burst, u, exp_dmg, now, eff_dmg, item_id)
	if not e or not e.ent then return false end
	if e.invuln then return false end
	if (not pierces_bkb) and ui.respect_bkb and ui.respect_bkb:Get() and (e.debuff_immune or e.magic_immune) then
		return false
	end
	if is_single_target and ui.respect_lotus and ui.respect_lotus:Get() then
		local rules = H.combat_ui(u)
		if e.counterspell and (not rules.guard_counter or rules.guard_counter:Get()) then return false end
		if e.lotus then
			if not item_id or not rules.lotus_block or not K.lotus_set[item_id] or rules.lotus_block:Get(item_id) ~= false then return false end
		end
	end
	if is_burst and ui.respect_bm and ui.respect_bm:Get() and e.blade_mail then
		if u then
			return H.bm_safe_to_burst(u, e, exp_dmg or 500, "magic", now, eff_dmg)
		end
		if (ui.bm_mode and ui.bm_mode:Get() or 0) == 0 or (e.hp or 9999) > 420 then
			return false
		end
	end
	return true
end

function H.viper_pool_action(u, e, now, upos, rules)
	if state.bg_mode or not e or state.visual_target ~= e.ent or not e.visible or e.dormant or not e.ent or not e.killable or e.invuln or e.is_summon
		or e.blade_mail or not e.hp or e.hp <= 0 or not Entity.IsAlive(e.ent) then return nil end
	local hp, max_hp = Entity.GetHealth(u), Entity.GetMaxHealth(u)
	if not hp or not max_hp or max_hp <= 0 or hp <= max_hp * 0.35 then return nil end
	local remaining = hp - H.get_incoming_dmg(u, 0.8, now)
	if remaining <= max_hp * 0.25 then return nil end
	local slot = H.order_slot(u)
	local idx = Entity.GetIndex(u)
	local atk = state.atk[idx]
	if now < (slot.zone_shot_until or 0) and slot.last_atk_idx == e.idx
		and (not atk or not atk.released) then return "shot" end
	local dist = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
	local can_attack = not e.ethereal and dist <= H.attack_range(u)
		and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DISARMED)
	local fallback = can_attack and remaining > max_hp * 0.45 and "combo" or nil
	if now < (slot.zone_finish_until or 0) then return fallback end
	local phys, magic, all = H.get_barriers(e.ent)
	local hit = can_attack and (NPC.GetTrueDamage(u) or 0) * (NPC.GetArmorDamageMultiplier(e.ent) or 0) >= e.hp + phys + all
		and H.enemy_evasion(e) <= 0
	local sp = not e.debuff_immune and not e.magic_immune and rules.abilities_main:Get("arc_warden_spark_wraith")
		and NPC.GetAbility(u, "arc_warden_spark_wraith")
	local cast = sp and H.is_ability_ready(u, sp, now) and H.spark_damage(u, sp, e.ent) >= e.hp + magic + all
	if not hit and not cast then return fallback end
	local turn = math.max(0, NPC.GetTimeToFacePosition(u, H.ground_pos(e.x, e.y)) or 0)
	local delay = turn + H.ping_out()
	local limit = 0.60
	if hit then
		local spa = NPC.GetSecondsPerAttack(u, false) or 1
		local release = delay + math.max(0.06, math.min(spa * 0.65, (NPC.GetAttackAnimPoint(u) or 0.30) * spa))
		if H.is_winding_up(u, now) and slot.last_atk_idx == e.idx then return "shot" end
		if release <= limit and (not atk or now >= (atk.next_ready_at or 0)) and H.attack_unit(u, e.ent, now) then
			slot.zone_shot_until = now + math.min(limit, release + 0.06)
			slot.zone_finish_until = now + 1.15
			H.trace_decision(u, "aoe_escape", e.ent, "ATTACK", "finish_in_range", now)
			return "shot"
		end
	end
	if cast and delay + (Ability.GetCastPoint(sp) or 0.3) <= limit and not H.is_winding_up(u, now)
		and H.try_spark_wraith(u, e, now, u == state.clone_ref, false) then
		slot.zone_finish_until = now + 1.15
		H.trace_decision(u, "aoe_escape", e.ent, "CAST", "finish_spark", now)
		return "shot"
	end
	return fallback
end

function H.try_aoe_danger_escape(u, now, e)
	local rules = H.combat_ui(u)
	if not (rules.aoe_escape and rules.aoe_escape:Get()) then return false end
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
	local zone
	for i = 1, #K.DANGER_AOE_MODS do
		local name = K.DANGER_AOE_MODS[i]
		if NPC.HasModifier(u, name) then
			zone = name
			if zone ~= "modifier_viper_nethertoxin" then break end
		end
	end
	if zone == "modifier_viper_nethertoxin" then
		local action = H.viper_pool_action(u, e, now, upos, rules)
		if action == "shot" then return true end
		if action == "combo" then
			H.trace_decision(u, "aoe_escape", e.ent, "HOLD", "nethertoxin_in_range", now)
			return false
		end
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
			H.trace_decision(u, "aoe_escape", e and e.ent, "MOVE", zone or "danger_aoe", now)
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
	local rules = H.combat_ui(u)
	if not (rules.use_neutrals and rules.use_neutrals:Get()) then return false end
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
	if state.slash_lock and state.slash_lock[u] then return false end
	local rules = H.combat_ui(u, is_clone)
	if not (rules.use_neutrals and rules.use_neutrals:Get()) or not e or not e.ent then return false end
	local upos = H.get_pos(u)
	if not upos then return false end
	local rooted = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_ROOTED)
		or NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_TETHERED)
	if rooted or not H.can_target_spell(e, false, false, true, u, 300, now) then return false end
	local it = NPC.GetItem(u, "item_fallen_sky", true)
	if not H.is_item_ready(u, it, now) then return false end
	local cb = state.combat
	if not (e.channeling and cb.cc_reserve_root) and cb.cc_reserve_target == e.ent and now < (cb.cc_reserve_until or 0) then return false end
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
			cb.cc_reserve_hex = false
			cb.cc_reserve_root = false
			cb.cc_reserve_until = now + 0.75
			cb.cc_reserve_seq = H.order_slot(u).last_seq or 0
			return true
		end
	end
	return false
end

function H.try_neutral_save(u, e, now, hp_pct, debuffed)
	local rules = H.combat_ui(u)
	if not (rules.use_neutrals and rules.use_neutrals:Get()) then return false end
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
	if not (state.slash_lock and state.slash_lock[u]) and not rooted
		and (omni or (near >= 1 and (not H.unit_has_field_buff(u)) and (silenced or disarmed or hp_pct <= 0.35))) then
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
	if e and (not e.allied_big_cc) and (not e.linken) and H.can_target_spell(e, false, true, false, u) then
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
	local rules = H.combat_ui(u, is_clone)
	if not (rules.use_neutrals and rules.use_neutrals:Get()) or not e or not e.ent then return false end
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
	local rules = H.combat_ui(u)
	if not (rules.use_neutrals and rules.use_neutrals:Get()) then return false end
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
	local function unit_in_fountain(u, upos)
		local fpos = H.fountain_pos(u)
		return NPC.HasModifier(u, "modifier_fountain_aura_buff")
			and fpos ~= nil and H.dist2d_xy(upos.x, upos.y, fpos.x, fpos.y) <= 1200
	end
	local function sustain_unit(u, is_cl)
		if not u or not Entity.IsAlive(u) then return false end
		local rules = H.combat_ui(u, is_cl)
		if not (rules.use_neutrals and rules.use_neutrals:Get()) then return false end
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
	local rules = H.combat_ui(u)
	local disarmed = NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DISARMED)
	local debuffed = rooted or silenced or disarmed

	if debuffed then
		local uidx = Entity.GetIndex(u)
		local disp_cd = state.combat.dispel_cd[uidx] or 0
		if now >= disp_cd then
			local mm = rules.manta_mode and rules.manta_mode:Get() or 0
			if mm ~= 3 and rules.use_items:Get("item_manta") then
				local manta = H.find_item(u, "item_manta")
				if H.is_item_ready(u, manta, now) then
					if H.cast_no_target(u, manta, now, "manta_disp", nil) then
						state.combat.dispel_cd[uidx] = now + 0.45
						H.log_dbg("Manta dispel before BKB")
						return true
					end
				end
			end
			if rules.use_items:Get("item_disperser") then
				local disp = H.find_item(u, "item_disperser")
				if H.is_item_ready(u, disp, now) then
					if H.cast_target(u, disp, u, now, "disp_self") then
						state.combat.dispel_cd[uidx] = now + 0.45
						H.log_dbg("Disperser self-cleanse before BKB")
						return true
					end
				end
			end
			if rules.use_items:Get("item_lotus_orb") then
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

	local sat_low = rules.sat_low and rules.sat_low:Get() or 45
	if sat_low > 0 and hp_pct <= sat_low / 100 and e and (not disarmed) and (not e.ethereal) and (not e.invuln) and (not H.bm_blocks_attack(u, e, now)) and rules.use_items:Get("item_satanic") then
		local sat = H.find_item(u, "item_satanic")
		if H.is_item_ready(u, sat, now) and H.dist2d_xy(upos.x, upos.y, e.x, e.y) <= H.attack_range(u) + 80 then
			if H.cast_no_target(u, sat, now, "satanic", nil) then return true end
		end
	end

	if rules.use_items:Get("item_black_king_bar") and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DEBUFF_IMMUNE) then
		local bkb = H.find_item(u, "item_black_king_bar")
		if H.is_item_ready(u, bkb) then
			local min_e = rules.bkb_enemies and rules.bkb_enemies:Get() or 2
			local near = H.count_enemies_near(upos.x, upos.y, rules.bkb_radius and rules.bkb_radius:Get() or 760)
			local low = rules.bkb_low and rules.bkb_low:Get() or 40
			local emerg = (low > 0 and hp_pct <= low / 100 and near >= 1)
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
	local rules = H.combat_ui(u)
	local guarded = ui.respect_lotus:Get() and (e.counterspell or e.lotus)
	if guarded and e.counterspell and rules.guard_counter:Get() then
		H.trace_decision(u, "linken", e.ent, "SKIP", "counterspell", now)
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
	if not (guarded and e.lotus) and (not bkb_on) and rules.use_neutrals and rules.use_neutrals:Get() then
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
	local list = rules.linken_pop and rules.linken_pop:ListEnabled() or {}
	for i = 1, #list do
		local nm = list[i]
		local pierces = (nm == "item_nullifier")
		local disrupts_cc = (nm == "item_cyclone" or nm == "item_wind_waker" or nm == "item_force_staff" or nm == "item_hurricane_pike")
		local manual = nm == "item_bloodthorn" and rules.bt_hex_mode:Get() == 5
		if not manual and (not bkb_on or pierces) and not (e.allied_big_cc and disrupts_cc)
			and (not guarded or H.can_target_spell(e, true, true, false, u, nil, now, nil, nm)) then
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
				local cr = H.ability_range(u, it, 800)
				if nm == "item_hurricane_pike" then
					cr = H.ability_sv(it, "cast_range_enemy", 425) + (NPC.GetCastRangeBonus(u) or 0)
				elseif nm == "item_force_staff" then
					cr = H.ability_sv(it, "enemy_cast_range", 850) + (NPC.GetCastRangeBonus(u) or 0)
				end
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
	if state.slash_lock and state.slash_lock[u] then return false end
	local rules = H.combat_ui(u, is_clone)
	if not rules.use_items:Get("item_blink") then return false end
	local bmode = rules.blink_mode and rules.blink_mode:Get() or 0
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
	local relay_ready = (ui.blink_td_relay and ui.blink_td_relay:Get()) and ult and H.is_ability_ready(u, ult, now) and H.td_allowed("ult", now)
	local max_reach = relay_ready and (cr + 700 + atk_r * 0.80) or (cr + atk_r * 0.90)
	if dist > max_reach then
		if not e.linken and not e.invuln and not e.debuff_immune and not e.dormant
			and (e.cc_rem or 0) <= 0.18 and rules.use_items:Get("item_sheepstick")
			and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_ROOTED)
			and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_DISARMED)
			and not H.ability_in_backoff(u, blink, now) then
			local hex = H.find_item(u, "item_sheepstick")
			if hex and H.is_item_ready(u, hex, now) and not H.ability_in_backoff(u, hex, now)
				and H.can_target_spell(e, false, true, false, u, nil, now, nil, "item_sheepstick") then
				return false, max_reach
			end
		end
		return false
	end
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
		local spd = H.ability_sv(ab, "projectile_speed", def_spd)
		dly = dly + dist / math.max(300, spd)
	elseif name == "item_gungir" then
		dly = dly + H.ability_sv(ab, "impact_delay", 0.30)
	end
	return dly
end

function H.cc_chain_thresh(u, it, name, e, imp_t)
	local imp = imp_t or H.impact_time(u, it, name, e)
	local extra = (ui.cc_overlap and ui.cc_overlap:Get() or 60) * 0.001
	local pin = H.ping_in and H.ping_in() or H.ping_out()
	return math.min(0.85, imp + pin + 0.06 + extra)
end

function H.actor_hex_ready(actor, e, now, check_busy)
	if not actor or not Entity.IsAlive(actor) or not e or not e.ent or e.linken then return nil end
	if actor == state.clone_ref and now < (state.clone_manual_until or 0) then return nil end
	if H.is_unit_channelling and H.is_unit_channelling(actor) then return nil end
	if H.is_umbrella_dodger_busy and H.is_umbrella_dodger_busy(actor, now) then return nil end
	if NPC.IsStunned and NPC.IsStunned(actor) then return nil end
	local ms = Enum and Enum.ModifierState
	if NPC.HasState and ms then
		if (ms.MODIFIER_STATE_STUNNED and NPC.HasState(actor, ms.MODIFIER_STATE_STUNNED))
			or (ms.MODIFIER_STATE_HEXED and NPC.HasState(actor, ms.MODIFIER_STATE_HEXED))
			or (ms.MODIFIER_STATE_MUTED and NPC.HasState(actor, ms.MODIFIER_STATE_MUTED))
			or (ms.MODIFIER_STATE_COMMAND_RESTRICTED and NPC.HasState(actor, ms.MODIFIER_STATE_COMMAND_RESTRICTED))
			or (ms.MODIFIER_STATE_INVULNERABLE and NPC.HasState(actor, ms.MODIFIER_STATE_INVULNERABLE))
			or (ms.MODIFIER_STATE_NIGHTMARED and NPC.HasState(actor, ms.MODIFIER_STATE_NIGHTMARED))
			or (ms.MODIFIER_STATE_FEARED and NPC.HasState(actor, ms.MODIFIER_STATE_FEARED))
			or (ms.MODIFIER_STATE_TAUNTED and NPC.HasState(actor, ms.MODIFIER_STATE_TAUNTED))
			or (ms.MODIFIER_STATE_FROZEN and NPC.HasState(actor, ms.MODIFIER_STATE_FROZEN))
			or (ms.MODIFIER_STATE_OUT_OF_GAME and NPC.HasState(actor, ms.MODIFIER_STATE_OUT_OF_GAME))
		then
			return nil
		end
	end
	if check_busy and ((H.check_order_ack and H.check_order_ack(actor, now))
		or (H.is_unit_in_cast_phase and H.is_unit_in_cast_phase(actor)))
	then
		return nil
	end
	if H.is_humanizer_ok and not H.is_humanizer_ok(e.ent) then return nil end
	local a_rules = H.combat_ui(actor)
	if not (a_rules and a_rules.use_items and a_rules.use_items:Get("item_sheepstick")) then return nil end
	local hex = H.find_item and H.find_item(actor, "item_sheepstick") or nil
	if not hex or not (H.is_item_ready and H.is_item_ready(actor, hex, now)) then return nil end
	local pos = H.get_pos and H.get_pos(actor) or nil
	if not pos or H.dist2d_xy(pos.x, pos.y, e.x, e.y) > (H.ability_range and H.ability_range(actor, hex, 800) or 800) then return nil end
	if H.ability_in_backoff and H.ability_in_backoff(actor, hex, now) then return nil end
	if H.can_target_spell and not H.can_target_spell(e, false, true, false, actor, nil, now, nil, "item_sheepstick") then return nil end
	return hex
end

function H.hex_waiting_to_chain(actor, e, now, check_busy)
	local hex = H.actor_hex_ready(actor, e, now, check_busy)
	if not hex then return false end
	local h_thr = H.cc_chain_thresh and H.cc_chain_thresh(actor, hex, "item_sheepstick", e) or 0.18
	return (e.cc_rem or 0) > h_thr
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
	if state.slash_lock and state.slash_lock[u] then return false end
	local rules = H.combat_ui(u)
	if not rules.use_items:Get("item_hurricane_pike") then return false end
	if now < (state.combat.dfield.protect_until or 0) then return false end
	local pmode = rules.pike_mode and rules.pike_mode:Get() or 0
	if pmode == 2 or e.allied_big_cc then return false end
	if (e.cc_rem or 0) > 0.45 then return false end
	local pike = H.find_item(u, "item_hurricane_pike")
	if not H.is_item_ready(u, pike) then return false end
	local upos = H.get_pos(u)
	if not upos then return false end
	local dist = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
	local cr = H.ability_sv(pike, "cast_range_enemy", 425) + (NPC.GetCastRangeBonus(u) or 0)
	if dist > cr then return false end
	if not H.can_target_spell(e, false, true, false, u, nil, now, nil, "item_hurricane_pike") then return false end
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
	if NPC.GetModifierProperty and Enum.ModifierFunction and Enum.ModifierFunction.MODIFIER_PROPERTY_EVASION_CONSTANT then
		local prop = NPC.GetModifierProperty(e.ent, Enum.ModifierFunction.MODIFIER_PROPERTY_EVASION_CONSTANT)
		if type(prop) == "number" then return math.max(0, math.min(100, prop)) end
	end
	if NPC.HasModifier(e.ent, "modifier_windrunner_windrun")
		or NPC.HasModifier(e.ent, "modifier_arc_warden_magnetic_field_evasion") then return 100 end
	local bf = H.find_item(e.ent, "item_butterfly")
	local rad = H.find_item(e.ent, "item_radiance")
	local b = bf and H.ability_sv(bf, "bonus_evasion", 30) or 0
	local r = rad and H.ability_sv(rad, "evasion", 25) or 0
	return 100 * (1 - (1 - b / 100) * (1 - r / 100))
end

function H.bt_window_hits(actor, e, now, win, opens, ping, owner, shots)
	local hits, early, last_release = 0, 0, 0
	if type(shots) == "table" then
		for i = 1, #shots do
			local hit = shots[i]
			if hit.attacker == actor then
				local eta = hit.time_to_damage - now
				if eta > 0 and eta < win then
					if eta > opens then hits = hits + 1 else early = early + 1 end
				end
				if type(hit.anim_time) == "number" and hit.anim_time <= now then last_release = math.max(last_release, hit.anim_time) end
			end
		end
	end
	if not owner and (not state.clone_in_main_combo or state.combat.target ~= e.ent) then return hits, early end
	if actor == state.clone_ref and now < (state.clone_manual_until or 0) then return hits, early end
	if NPC.IsStunned and NPC.IsStunned(actor) then return hits, early end
	local ms = Enum and Enum.ModifierState
	if NPC.HasState and ms and (NPC.HasState(actor, ms.MODIFIER_STATE_DISARMED)
		or NPC.HasState(actor, ms.MODIFIER_STATE_HEXED) or NPC.HasState(actor, ms.MODIFIER_STATE_COMMAND_RESTRICTED)
		or NPC.HasState(actor, ms.MODIFIER_STATE_OUT_OF_GAME) or NPC.HasState(actor, ms.MODIFIER_STATE_NIGHTMARED)
		or NPC.HasState(actor, ms.MODIFIER_STATE_FROZEN) or NPC.HasState(actor, ms.MODIFIER_STATE_FEARED)
		or NPC.HasState(actor, ms.MODIFIER_STATE_TAUNTED)) then return hits, early end
	if H.is_unit_channelling and H.is_unit_channelling(actor) then return hits, early end
	if not owner and H.is_umbrella_dodger_busy and H.is_umbrella_dodger_busy(actor, now) then return hits, early end
	if e.blade_mail and H.bm_blocks_attack(actor, e, now) then return hits, early end
	local pos = H.get_pos(actor)
	if not pos then return hits, early end
	local idx = Entity.GetIndex(actor)
	local dist = H.dist2d_xy(pos.x, pos.y, e.x, e.y)
	local volley = state.combat.pike_volley_until
	if dist > H.attack_range(actor) and not (volley and now < (volley[idx] or 0)) then return hits, early end
	local order = state.orders and state.orders[idx]
	local pending = order and order.pending
	local free = math.max(0, (order and order.next_at or 0) - now, (pending and pending.free_at or 0) - now)
	if not owner and H.is_unit_in_cast_phase and H.is_unit_in_cast_phase(actor)
		and (not pending or (pending.free_at or 0) <= now) then return hits, early end
	if free >= win then return hits, early end
	local spa = NPC.GetSecondsPerAttack(actor, false) or 0
	if spa <= 0 then return hits, early end
	local speed = NPC.GetAttackProjectileSpeed and NPC.GetAttackProjectileSpeed(actor)
	local flight = dist / (speed and speed > 0 and speed or 900)
	if flight >= win then return hits, early end
	local dp = _G and _G["LIB_DAMAGE_PREDICTION"]
	local info = dp and dp.my_units_info and dp.my_units_info[actor]
	local point = info and info.attack_point
	if not (type(point) == "number" and point > 0 and point < spa
		and type(info.between_attack_time) == "number" and math.abs(info.between_attack_time - spa) <= 0.01) then
		point = (NPC.GetAttackAnimPoint and NPC.GetAttackAnimPoint(actor) or 0.3) * spa / 1.7
	end
	local a = state.atk and state.atk[idx]
	local swing = dp and dp.unit_attack and dp.unit_attack[actor]
	local ready = math.max(0, (a and a.next_ready_at or 0) - now)
	if last_release > 0 then ready = math.max(ready, last_release + spa - point - now) end
	local start = swing and swing.start_anim_time
	if type(start) == "number" and start <= now then ready = math.max(ready, start + spa - now) end
	local release = a and not a.released and a.start_at and a.start_at + point
	if not a and type(start) == "number" and start <= now then release = start + point end
	local same = (swing and swing.target == e.ent) or (not swing and order and order.last_atk_idx and order.last_atk_idx == Entity.GetIndex(e.ent))
	local first, natural
	local winding = same and not pending and release and release > now and release > last_release
	if not owner and winding then
		first = release - now + flight
	else
		local turn = owner and (opens - ping) or (NPC.GetTimeToFacePosition and NPC.GetTimeToFacePosition(actor, H.ground_pos(e.x, e.y)) or 0)
		if owner then
			natural = winding and (release - now + flight) or (math.max(ready, free + opens) + point + flight)
			local cm = ui.combo_mode and ui.combo_mode:Get() or 0
			if not state.bg_mode and cm ~= 1 and ui.fast_orders and ui.fast_orders:Get() then
				free = math.max(free, cm == 2 and 0.042 or 0.050, turn + math.min(0.06, ping) + (cm == 2 and 0.018 or 0.028))
			else
				local gap = H.unit_order_gap and H.unit_order_gap(now, false) or 0.05
				free = math.max(free, (turn > 0.03 and turn or 0) + gap + (cm == 2 and 0 or 0.015))
			end
			first = math.max(ready, opens, free + ping) + point + flight
		else
			first = math.max(ready, free + turn + ping) + point + flight
		end
	end
	if actor == state.clone_ref and H.double_remaining then
		local rem = H.double_remaining(actor, now)
		if rem > 0 then win = math.min(win, rem + flight) end
	end
	local count = math.max(0, math.ceil((win - first) / spa - 1e-8))
	local extra = natural and math.max(0, math.ceil((win - natural) / spa - 1e-8) - count) or 0
	local before = math.min(count, math.max(0, math.floor((opens - first) / spa + 1e-8) + 1))
	return hits + count - before, early + before, extra
end

function H.bt_waiting_pop(u, it, name, e, rules)
	if not (rules and rules.bt_pop_in_cc and rules.bt_pop_in_cc:Get()) then return false end
	if name ~= "item_bloodthorn" and name ~= "item_orchid" then return false end
	local same_sil
	if name == "item_bloodthorn" then
		same_sil = (e.bt_rem ~= nil) and e.bt_rem or (e.item_sil_rem or 0)
	else
		same_sil = (e.orchid_rem ~= nil) and e.orchid_rem or (e.item_sil_rem or 0)
	end
	if same_sil <= 0 then return false end
	local lock_rem = math.max(e.hex_rem or 0, e.hard_cc_rem or 0)
	local pin = math.max(0, H.ping_in and H.ping_in() or (H.ping_out and H.ping_out() or 0.04))
	local imp_t = (it and H.impact_time and H.impact_time(u, it, name, e)) or (H.ping_out and H.ping_out() or 0.04)
	local release_at = math.max(0, imp_t + pin - 0.06)
	if same_sil <= release_at then return false end
	local margin = math.max(0.10, pin + 0.05)
	return lock_rem > same_sil + margin, same_sil
end

function H.should_cast_bloodthorn(u, partner, e, now, is_clone, scheduling)
	local rules = H.combat_ui(u, is_clone)
	local bt_mode = rules.bt_hex_mode and rules.bt_hex_mode:Get() or 0
	if bt_mode == 5 then return false end
	local confirmed, shots
	if rules.bt_skip_dying and rules.bt_skip_dying:Get() then
		confirmed, shots = H.get_incoming_dmg(e.ent, 0.75, now, true)
		if confirmed >= (e.hp or 9999) * 1.08 then
			H.trace_decision(u, "bt", e.ent, "SKIP", "dying", now)
			return false
		end
	end
	local cb = state.combat
	local bt_it = H.find_item and H.find_item(u, "item_bloodthorn") or nil
	local chain_on = (ui.cc_chain and ui.cc_chain:Get()) == true
	local bt_thresh = chain_on and ((H.cc_chain_thresh and H.cc_chain_thresh(u, bt_it, "item_bloodthorn", e)) or 0.18) or 0
	local hex_reserved = cb.cc_reserve_hex and cb.cc_reserve_target == e.ent and now < (cb.cc_reserve_until or 0)
	local hex_left = e.hex_rem or e.cc_rem or 0
	local hex_active = hex_reserved or (hex_left > bt_thresh)
	local is_tf = H.count_enemies_near(e.x, e.y, 1100, false, true) >= 2
	local eff_mode = bt_mode
	if is_tf then
		local tf = rules.bt_teamfight and rules.bt_teamfight:Get() or 0
		if tf == 2 and (hex_reserved or hex_left > 0) then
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
		if chain_on and hex_left > 0 and H.hex_waiting_to_chain
			and (H.hex_waiting_to_chain(u, e, now, false) or H.hex_waiting_to_chain(partner, e, now, true))
		then
			H.trace_decision(u, "bt", e.ent, "SKIP", "wait_hex_chain", now)
			return false
		end
		local held = chain_on and not e.channeling and ((e.cc_rem or 0) > bt_thresh
			or (cb.cc_reserve_target == e.ent and now < (cb.cc_reserve_until or 0)))
		if (held or not scheduling) and rules.bt_check_dispel and rules.bt_check_dispel:Get()
			and H.enemy_has_ready_dispel(e)
		then
			local function has_hex(actor)
				if not actor or not Entity.IsAlive(actor) then return false end
				if not H.combat_ui(actor).use_items:Get("item_sheepstick") then return false end
				local hex = H.find_item(actor, "item_sheepstick")
				if not hex or not H.is_item_ready(actor, hex, now) then return false end
				local pos = H.get_pos(actor)
				if not pos or H.dist2d_xy(pos.x, pos.y, e.x, e.y) > H.ability_range(actor, hex, 800) then return false end
				if not scheduling then return true end
				return not H.ability_in_backoff(actor, hex, now)
					and H.can_target_spell(e, false, true, false, actor, nil, now, nil, "item_sheepstick")
					and H.can_order(actor, now, H.is_immediate_ability(hex), H.is_zero_cp_item(hex))
			end
			if has_hex(u) or has_hex(partner) then
				H.trace_decision(u, "bt", e.ent, "SKIP", "wait_hex_dispel", now)
				return false
			end
		end
		return true, true
	end
	if not hex_active then
		if chain_on and hex_left > 0 and H.hex_waiting_to_chain
			and (H.hex_waiting_to_chain(u, e, now, false) or H.hex_waiting_to_chain(partner, e, now, true))
		then
			H.trace_decision(u, "bt", e.ent, "SKIP", "wait_hex_chain", now)
			return false
		end
		return true, chain_on
	end
	local win = math.min(3.0, math.max(0, hex_left))
	if win == 0 or e.ethereal or e.invuln then return false end
	local ping = math.max(0, H.ping_out())
	local opens = ping + math.max(0, NPC.GetTimeToFacePosition and NPC.GetTimeToFacePosition(u, H.ground_pos(e.x, e.y)) or 0)
	if opens >= win then return false end
	if not confirmed then confirmed, shots = H.get_incoming_dmg(e.ent, 0.75, now, true) end
	local armor_m = math.max(0, NPC.GetArmorDamageMultiplier(e.ent) or 0.7)
	local mag_m = math.max(0, NPC.GetMagicalArmorDamageMultiplier(e.ent) or 0.75)
	local ev = H.enemy_evasion(e) / 100
	local proc = H.ability_sv(H.find_item(u, "item_bloodthorn"), "proc_damage_heroes", 50)
	local base_dmg, bt_full = 0, 0
	for slot = 1, 2 do
		local actor = slot == 1 and u or partner
		if actor and (slot == 1 or (actor ~= u and Entity.IsAlive(actor))) then
			local hits, early, extra = H.bt_window_hits(actor, e, now, win, opens, ping, slot == 1, shots)
			if hits + early + (extra or 0) > 0 then
				local mkb = ev > 0 and H.find_item(actor, "item_monkey_king_bar")
				local pierce = mkb and H.clamp(H.ability_sv(mkb, "bonus_chance", 80) / 100, 0, 1) or 0
				local miss = ev * (1 - pierce)
				local damage = math.max(0, NPC.GetTrueDamage(actor) or 0) * armor_m
				base_dmg = base_dmg + (hits + early + (extra or 0)) * damage * (1 - miss)
				bt_full = bt_full + early * damage * (1 - miss) + hits * (damage + proc * mag_m)
			end
		end
	end
	local gain = bt_full - base_dmg
	local ehp = e.hp or 9999
	local min_gain = rules.bt_min_gain and rules.bt_min_gain:Get() or 120
	local is_lethal = (base_dmg < ehp) and (bt_full >= ehp)
	local is_ev = (ev >= 0.20) and (gain > 0) and (gain >= min_gain)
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

function H.solve_gleipnir_cluster(u, it, e, imp_t, single)
	local upos = H.get_pos(u)
	local t_pred = math.min(0.4, imp_t or 0.35)
	local px0 = e.x + (e.vx or 0) * t_pred
	local py0 = e.y + (e.vy or 0) * t_pred
	if not upos then return nil end
	local rad = H.ability_sv(it, "radius", 340) + H.unit_aoe_bonus(u)
	local cr = H.ability_range(u, it, 1100)
	local hit_r = math.max(80, rad - 15)
	local aim_x, aim_y = px0, py0
	local primary_d = H.dist2d_xy(upos.x, upos.y, px0, py0)
	if primary_d > cr then
		local step = math.max(0, cr - 10)
		if primary_d - step > hit_r then return nil end
		local t = step / math.max(1, primary_d)
		aim_x, aim_y = upos.x + (px0 - upos.x) * t, upos.y + (py0 - upos.y) * t
	end
	if single or not state.enemy_list or #state.enemy_list <= 1 then return aim_x, aim_y end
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
	if #pts <= 1 then return aim_x, aim_y end
	local cands = { { x = aim_x, y = aim_y } }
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
	if best_hits == 0 then return aim_x, aim_y end
	return best_x, best_y
end

function H.item_in_flight(tag, e, now)
	local flights = state.combat.flights
	local active = flights and flights[tag]
	local rec = active and active[e.ent]
	if not rec then return false end
	if now >= rec.until_t or (tag == "eblade" and e.has_eblade) then
		active[e.ent] = nil
		return false
	end
	return true
end

function H.reserve_flight(tag, actor, e, now, eta)
	local cb = state.combat
	cb.flights = cb.flights or {}
	local active = cb.flights[tag] or {}
	for target, rec in pairs(active) do
		if now >= rec.until_t then active[target] = nil end
	end
	cb.flights[tag] = active
	active[e.ent] = { actor = actor, seq = H.order_slot(actor).last_seq, until_t = now + eta + 0.06 }
end

function H.try_item_by_name(u, name, e, now, hold_only, is_clone, partner, run_partner)
	local is_hold = (name == "item_sheepstick" or name == "item_bloodthorn" or name == "item_orchid" or name == "item_rod_of_atos" or name == "item_gungir" or name == "item_abyssal_blade" or name == "item_nullifier")
	if hold_only and not is_hold then return false end

	local rules = H.combat_ui(u, is_clone)
	local cb = state.combat
	local upos = H.get_pos(u)
	if not upos then return false end
	local dist = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
	local it = H.find_item(u, name)
	if not H.is_item_ready(u, it, now) then return false end

	local imp_t = is_hold and H.impact_time(u, it, name, e) or 0.15
	local pin = H.ping_in and H.ping_in() or H.ping_out()
	local cc_thresh = H.cc_chain_thresh and H.cc_chain_thresh(u, it, name, e, imp_t) or math.max(0.18, imp_t + 0.04)
	local ch_override = e.channeling and (name == "item_sheepstick" or name == "item_abyssal_blade" or name == "item_bloodthorn" or name == "item_orchid")
	local cc_res = (cb.cc_reserve_target == e.ent and now < (cb.cc_reserve_until or 0))
	local sil_res = (cb.sil_reserve_target == e.ent and now < (cb.sil_reserve_until or 0))
	if e.channeling and sil_res and ui.cc_chain:Get() and (name == "item_rod_of_atos" or name == "item_gungir") then return false end
	local cc_busy = ui.cc_chain:Get() and ((cc_res and not (ch_override and cb.cc_reserve_root)) or ((not ch_override) and (e.cc_rem or 0) > cc_thresh))


	if name == "item_sheepstick" then
		if cc_busy or e.linken or (sil_res and cb.sil_reserve_orchid and ui.cc_chain:Get()) then return false end
		if not H.can_target_spell(e, false, true, false, u, nil, now, nil, name) then return false end
		if dist <= H.ability_range(u, it, 800) then
			if H.cast_target(u, it, e.ent, now, "cc") then
				H.trace_decision(u, "hex", e.ent, "CAST", "control", now)
				cb.cc_reserve_target = e.ent
				cb.cc_reserve_hex = true
				cb.cc_reserve_root = false
				cb.cc_reserve_until = now + math.max(0.38, imp_t + pin + 0.16)
				cb.cc_reserve_seq = H.order_slot(u).last_seq or 0
				return true
			end
		end
	elseif name == "item_abyssal_blade" then
		if cc_busy or e.linken then return false end
		if not H.can_target_spell(e, true, true, false, u, nil, now, nil, name) then return false end
		if dist <= H.ability_range(u, it, 175) then
			if H.cast_target(u, it, e.ent, now, "cc") then
				cb.cc_reserve_target = e.ent
				cb.cc_reserve_hex = false
				cb.cc_reserve_root = false
				cb.cc_reserve_until = now + math.max(0.38, imp_t + pin + 0.16)
				cb.cc_reserve_seq = H.order_slot(u).last_seq or 0
				return true
			end
		end
	elseif name == "item_rod_of_atos" then
		if cc_busy or e.linken then return false end
		if not H.can_target_spell(e, false, true, false, u, nil, now, nil, name) then return false end
		if dist <= H.ability_range(u, it, 1100) then
			if H.cast_target(u, it, e.ent, now, "cc") then
				cb.cc_reserve_target = e.ent
				cb.cc_reserve_hex = false
				cb.cc_reserve_root = true
				cb.cc_reserve_until = now + math.max(0.42, imp_t + pin + 0.18)
				cb.cc_reserve_seq = H.order_slot(u).last_seq or 0
				return true
			end
		end
	elseif name == "item_gungir" then
		if cc_busy then return false end
		if not H.can_target_spell(e, false, false, false) then return false end
		local single = not (rules.cluster_gleipnir and rules.cluster_gleipnir:Get())
		local px, py = H.solve_gleipnir_cluster(u, it, e, imp_t, single)
		if px and py then
			if H.cast_pos(u, it, H.ground_pos(px, py), now, "cc", e.ent) then
				cb.cc_reserve_target = e.ent
				cb.cc_reserve_hex = false
				cb.cc_reserve_root = true
				cb.cc_reserve_until = now + math.max(0.45, imp_t + pin + 0.18)
				cb.cc_reserve_seq = H.order_slot(u).last_seq or 0
				return true
			end
		end
	elseif name == "item_bloodthorn" or name == "item_orchid" then
		if name == "item_bloodthorn" and (rules.bt_hex_mode and rules.bt_hex_mode:Get() or 0) == 5 then
			return false
		end
		if e.linken or sil_res then return false end
		if not H.can_target_spell(e, false, true, false, u, nil, now, nil, name) then return false end
		local extend = rules.bt_extend_sil == nil or rules.bt_extend_sil:Get()
		if not extend and ((e.item_sil_rem or 0) > 0 or now < (e.bt_pause_until or 0)
			or (cb.bt_relay_target == e.ent and now < (cb.bt_relay_until or 0))) then return false end
		if not ch_override and H.bt_waiting_pop and H.bt_waiting_pop(u, it, name, e, rules) then
			if ui.trace and ui.trace:Get() then
				H.trace_decision(u, name == "item_bloodthorn" and "bt" or "orchid", e.ent, "SKIP", "wait_bt_pop", now)
			end
			return false
		end
		local sil_left = e.sil_rem or 0
		if (e.hex_rem or 0) > 0 then
			sil_left = e.separate_sil_rem or 0
		end
		local sil_thresh = math.max(0.30, cc_thresh)
		if ui.cc_chain:Get() and not ch_override and (sil_left > sil_thresh or (e.item_sil_rem or 0) > cc_thresh) then return false end
		if dist <= H.ability_range(u, it, 900) then
			local chain = ui.cc_chain:Get()
			if name == "item_bloodthorn" then
				local allowed
				allowed, chain = H.should_cast_bloodthorn(u, partner, e, now, is_clone, run_partner ~= nil)
				if not allowed then return false end
			elseif chain and ((cc_res and cb.cc_reserve_hex) or ((e.hex_rem or 0) > cc_thresh and not ch_override)) then
				return false
			elseif chain and (e.hex_rem or 0) > 0 and not ch_override and H.hex_waiting_to_chain
				and (H.hex_waiting_to_chain(u, e, now, false) or H.hex_waiting_to_chain(partner, e, now, true))
			then
				return false
			end
			if chain and run_partner ~= nil then
				if rules.use_items:Get("item_sheepstick")
					and H.try_item_by_name(u, "item_sheepstick", e, now, true, is_clone, partner) then return true end
				if run_partner and partner and H.combat_ui(partner).use_items:Get("item_sheepstick") then
					local hex = H.find_item(partner, "item_sheepstick")
					local pos = hex and H.get_pos(partner)
					if pos and H.dist2d_xy(pos.x, pos.y, e.x, e.y) <= H.ability_range(partner, hex, 800)
						and H.is_item_ready(partner, hex, now) and not H.ability_in_backoff(partner, hex, now)
						and (not cc_busy or (not cc_res and (e.cc_rem or 0) <= (H.cc_chain_thresh and H.cc_chain_thresh(partner, hex, "item_sheepstick", e) or math.max(0.18, H.impact_time(partner, hex, "item_sheepstick", e) + 0.04))))
						and H.can_target_spell(e, false, true, false, partner, nil, now, nil, "item_sheepstick")
					then
						run_partner()
						if (cb.cc_reserve_hex and cb.cc_reserve_target == e.ent and now < (cb.cc_reserve_until or 0))
							or (cb.sil_reserve_target == e.ent and now < (cb.sil_reserve_until or 0))
						then return false end
					end
				end
			end
			if H.cast_target(u, it, e.ent, now, "sil") then
				cb.sil_reserve_target = e.ent
				cb.sil_reserve_orchid = name == "item_orchid"
				cb.sil_reserve_until = now + math.max(0.40, imp_t + pin + 0.16)
				cb.sil_reserve_seq = H.order_slot(u).last_seq or 0
				if cb.bt_relay_target == e.ent then cb.bt_relay_until = 0 end
				return true
			end
		end
	elseif name == "item_nullifier" then
		if e.linken or H.item_in_flight("nullifier", e, now) then return false end
		if not H.can_target_spell(e, true, true, false, u, nil, now, nil, name) then return false end
		if dist <= H.ability_range(u, it, 900) and not NPC.HasModifier(e.ent, "modifier_item_nullifier_mute")
			and H.cast_target(u, it, e.ent, now, "nullifier")
		then
			H.reserve_flight("nullifier", u, e, now, imp_t)
			return true
		end
	elseif name == "item_ethereal_blade" then
		if e.linken or e.has_eblade or H.item_in_flight("eblade", e, now) then return false end
		local stats = (Hero.GetStrengthTotal(u) or 0) + (Hero.GetAgilityTotal(u) or 0) + (Hero.GetIntellectTotal(u) or 0)
		local eb_dmg = (H.ability_sv(it, "blast_damage_base", 50) + stats * H.ability_sv(it, "blast_stat_multiplier", 1)) * H.unit_spell_amp(u)
		local eb_eff = eb_dmg * (NPC.GetMagicalArmorDamageMultiplier(e.ent) or 0.75)
		if not H.can_target_spell(e, false, true, true, u, eb_dmg, now, eb_eff, name) then return false end
		if dist <= H.ability_range(u, it, 800) then
			if H.cast_target(u, it, e.ent, now, "eblade") then
				H.reserve_flight("eblade", u, e, now, H.impact_time(u, it, name, e))
				return true
			end
		end
	elseif name == "item_dagon_5" then
		if e.linken then return false end
		local dag_dmg = H.ability_sv(it, "damage", 400) * H.unit_spell_amp(u)
		local dag_eff = dag_dmg * (NPC.GetMagicalArmorDamageMultiplier(e.ent) or 0.75)
		if not H.can_target_spell(e, false, true, true, u, dag_dmg, now, dag_eff, name) then return false end
		if rules.eblade_sync:Get() and H.item_in_flight("eblade", e, now) then
			return false
		end
		if dist <= H.ability_range(u, it, 800) then
			return H.cast_target(u, it, e.ent, now, "dagon")
		end
	elseif name == "item_shivas_guard" then
		local sh_dmg = H.ability_sv(it, "blast_damage", 225) * H.unit_spell_amp(u)
		local sh_eff = sh_dmg * (NPC.GetMagicalArmorDamageMultiplier(e.ent) or 0.75)
		if not H.can_target_spell(e, false, false, true, u, sh_dmg, now, sh_eff) then return false end
		if rules.eblade_sync:Get() and H.item_in_flight("eblade", e, now) then
			return false
		end
		if dist <= H.ability_sv(it, "blast_radius", 840) + H.unit_aoe_bonus(u) then
			return H.cast_no_target(u, it, now, "shiva", e.ent)
		end
	elseif name == "item_diffusal_blade" or name == "item_disperser" then
		if e.linken then return false end
		if not H.can_target_spell(e, false, true, false, u, nil, now, nil, name) then return false end
		if dist <= H.ability_range(u, it, 600) and not NPC.HasModifier(e.ent, "modifier_item_diffusal_blade_slow") then
			return H.cast_target(u, it, e.ent, now, "diffusal")
		end
	elseif name == "item_harpoon" then
		if e.linken or e.allied_big_cc then return false end
		if not H.can_target_spell(e, false, true, false, u, nil, now, nil, name) then return false end
		if dist <= H.ability_range(u, it, 700) and dist >= rules.harpoon_min:Get() then
			return H.cast_target(u, it, e.ent, now, "harpoon")
		end
	elseif name == "item_mjollnir" then
		if dist <= H.attack_range(u) + 250 and not NPC.HasModifier(u, "modifier_item_mjollnir_static") then
			return H.cast_target(u, it, u, now, "mjollnir")
		end
	elseif name == "item_manta" then
		local mm = rules.manta_mode and rules.manta_mode:Get() or 0
		if (not is_clone) and ui.manta_main and not ui.manta_main:Get() then
			return false
		end
		if (mm == 0 or mm == 2) and dist <= H.attack_range(u) + 120 then
			local uidx = Entity.GetIndex(u)
			local w_ab = NPC.GetAbility(u, "arc_warden_magnetic_field")
			if rules.manta_in_field and rules.manta_in_field:Get()
				and rules.abilities_main:Get("arc_warden_magnetic_field")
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
		local wait_w = rules.abilities_main:Get("arc_warden_magnetic_field") and H.is_ability_ready(u, w_ab, now)
		local wait_q = rules.abilities_main:Get("arc_warden_flux") and H.is_ability_ready(u, q_ab, now)
		if not wait_w and not wait_q and dist <= H.attack_range(u) then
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

function H.flux_target_ok(u, q, e, now, allow_linken_pop)
	if not u or not q or not e or not e.ent then return false, "invalid" end
	local rules = H.combat_ui(u)
	if e.linken then
		if not allow_linken_pop then return false, "linken" end
		if not (rules.linken_pop and rules.linken_pop:Get("arc_warden_flux") == true) then
			return false, "linken"
		end
		if ui.respect_bkb and ui.respect_bkb:Get() and (e.debuff_immune or e.magic_immune) then
			return false, "bkb"
		end
		local guarded = ui.respect_lotus and ui.respect_lotus:Get() and (e.counterspell or e.lotus)
		if guarded and e.counterspell and (not rules.guard_counter or rules.guard_counter:Get()) then
			return false, "counterspell"
		end
		if guarded and not H.can_target_spell(e, true, true, false, u, nil, now, nil, "arc_warden_flux") then
			return false, "lotus"
		end
		return true, "flux_linken"
	end
	local scep = (NPC and NPC.HasScepter and NPC.HasScepter(u)) == true
	local flux_dps = H.ability_sv(q, "damage_per_second", 45) * (scep and 1.5 or 1.0)
	local flux_raw = flux_dps * math.min(4.0, H.ability_sv(q, "duration", 6)) * H.unit_spell_amp(u)
	local flux_eff = flux_raw * ((NPC and NPC.GetMagicalArmorDamageMultiplier and NPC.GetMagicalArmorDamageMultiplier(e.ent)) or 0.75)
	if not H.can_target_spell(e, false, true, true, u, flux_raw, now, flux_eff) then
		return false, "spell_guard"
	end
	if ui.flux_skip_muted and ui.flux_skip_muted:Get() and H.is_flux_muted_target(e) then
		return false, "muted"
	end
	local stack_scep = ui.flux_scep_stack and ui.flux_scep_stack:Get() == true
	local sil_busy = ui.cc_chain and ui.cc_chain:Get() and ((e.sil_rem or 0) > 0.30 or (state.combat.sil_reserve_target == e.ent and now < (state.combat.sil_reserve_until or 0)))
	if scep and (not stack_scep) and sil_busy then
		return false, "scep_sil_chain"
	end
	return true, scep and (stack_scep and "scep_stack" or "scep_sil") or "dps"
end

function H.try_side_hex(u, partner, e, upos, now)
	local rules = H.combat_ui(u)
	if rules.use_items:Get("item_sheepstick") and rules.bt_reserve_hex and rules.bt_reserve_hex:Get() and partner and Entity.IsAlive(partner)
		and (e.cc_rem or 0) > 0.35 and H.count_enemies_near(e.x, e.y, 1100) >= 2
	then
		local hex_u = H.find_item(u, "item_sheepstick")
		if H.is_item_ready(u, hex_u, now) then
			local hr = H.ability_range(u, hex_u, 800)
			local elist = state.enemy_list
			for ei = 1, #elist do
				local oe = elist[ei]
				if oe and oe.ent and oe.ent ~= e.ent and oe.visible and (not oe.is_summon)
					and oe.channeling and (not oe.linken)
					and (oe.cc_rem or 0) <= 0.25
					and not (not state.combat.cc_reserve_root and state.combat.cc_reserve_target == oe.ent and now < (state.combat.cc_reserve_until or 0))
					and H.dist2d_xy(e.x, e.y, oe.x, oe.y) <= 1100
					and H.dist2d_xy(upos.x, upos.y, oe.x, oe.y) <= hr
					and H.can_target_spell(oe, false, true, false, u, nil, now, nil, "item_sheepstick")
				then
					if H.cast_target(u, hex_u, oe.ent, now, "cc_side") then
						state.combat.cc_reserve_target = oe.ent
						state.combat.cc_reserve_hex = true
						state.combat.cc_reserve_root = false
						state.combat.cc_reserve_until = now + 0.45
						state.combat.cc_reserve_seq = H.order_slot(u).last_seq or 0
						H.trace_decision(u, "hex_side", oe.ent, "CAST", "reserve_interrupt", now)
						return true
					end
				end
			end
		end
	end
	return false
end

function H.holding_for_cc_chain(u, partner, e, now, is_clone, spell_cp)
	if not (ui.cc_chain and ui.cc_chain:Get()) then return false end
	if not u or not e or not e.ent or e.channeling or e.invuln then return false end
	local cc_rem = e.cc_rem or 0
	local hex_rem = e.hex_rem or 0
	if cc_rem <= 0 and hex_rem <= 0 then return false end
	local cb = state.combat
	if cb.cc_reserve_target == e.ent and now < (cb.cc_reserve_until or 0) then return false end
	local ms = Enum and Enum.ModifierState
	if NPC.HasState and ms and ms.MODIFIER_STATE_MUTED and NPC.HasState(u, ms.MODIFIER_STATE_MUTED) then return false end
	local rules = H.combat_ui(u, is_clone)
	if not (rules and rules.use_items) then return false end
	local upos = H.get_pos(u)
	if not upos then return false end
	local dist = H.dist2d_xy(upos.x, upos.y, e.x, e.y)
	local cp = math.max(0.05, spell_cp or 0.30)
	local pin = H.ping_in and H.ping_in() or H.ping_out()
	local pout = H.ping_out()
	local turn = math.min(0.25, math.max(0, NPC.GetTimeToFacePosition and NPC.GetTimeToFacePosition(u, H.ground_pos(e.x, e.y)) or 0))
	local lock_pad = cp + math.max(pin, pout) + turn + 0.08
	local partner_has_hex = nil
	local hum_ok = nil
	local dying_skip = nil
	local dbg_on = (ui.trace and ui.trace:Get()) or (ui.debug and ui.debug:Get())
	local list = K.CC_CHAIN_ITEMS
	if not list then return false end
	for i = 1, #list do
		local spec = list[i]
		local nm = spec.nm
		if rules.use_items:Get(nm) then
			local target_ok = true
			if nm ~= "item_gungir" then
				if hum_ok == nil then hum_ok = (not H.is_humanizer_ok) or H.is_humanizer_ok(e.ent) end
				target_ok = hum_ok
			end
			local it = target_ok and H.find_item(u, nm) or nil
			if it and H.is_item_ready(u, it, now) and not H.ability_in_backoff(u, it, now)
				and dist <= H.ability_range(u, it, spec.range)
			then
				if spec.kind == "cc" then
					if cc_rem > 0 and (nm == "item_gungir" or not e.linken)
						and H.can_target_spell(e, spec.pierce_bkb, spec.check_lotus, false, u, nil, now, nil, nm)
					then
						local thr = H.cc_chain_thresh(u, it, nm, e)
						if cc_rem > thr and cc_rem <= thr + lock_pad then
							if dbg_on then
								H.trace_decision(u, "cc_hold", e.ent, "HOLD", string.format("%s rem=%.2f thr=%.2f", nm, cc_rem, thr), now)
							end
							return true, nm
						end
					end
				elseif hex_rem > 0 and not e.linken
					and not (cb.sil_reserve_target == e.ent and now < (cb.sil_reserve_until or 0))
				then
					local bt_m = nm == "item_bloodthorn" and (rules.bt_hex_mode and rules.bt_hex_mode:Get() or 0) or 0
					local extend = rules.bt_extend_sil == nil or rules.bt_extend_sil:Get()
					local pop_wait, pop_sil = false, 0
					if H.bt_waiting_pop then pop_wait, pop_sil = H.bt_waiting_pop(u, it, nm, e, rules) end
					local skip_bt = false
					if nm == "item_bloodthorn" and (bt_m == 5 or (bt_m == 4 and not pop_wait)) then
						skip_bt = true
					elseif nm == "item_bloodthorn" and rules.bt_skip_dying and rules.bt_skip_dying:Get() then
						if dying_skip == nil then
							local confirmed = H.get_incoming_dmg and H.get_incoming_dmg(e.ent, 0.75, now, true) or 0
							dying_skip = confirmed >= (e.hp or 9999) * 1.08
						end
						skip_bt = dying_skip
					end
					if (not skip_bt)
						and (extend or ((e.item_sil_rem or 0) <= 0 and now >= (e.bt_pause_until or 0)
							and not (cb.bt_relay_target == e.ent and now < (cb.bt_relay_until or 0))))
						and H.can_target_spell(e, false, true, false, u, nil, now, nil, nm)
					then
						if partner_has_hex == nil then
							partner_has_hex = (H.actor_hex_ready and H.actor_hex_ready(partner, e, now, true) ~= nil) or false
						end
						if not partner_has_hex then
							local thr = H.cc_chain_thresh(u, it, nm, e)
							local sil_ok = (e.separate_sil_rem or 0) <= math.max(0.30, thr)
								or (pop_wait and (e.separate_sil_rem or 0) <= (pop_sil or 0) + 0.02)
							local item_ok = (e.item_sil_rem or 0) <= thr or (pop_wait and (e.item_sil_rem or 0) <= lock_pad)
							if sil_ok and item_ok and hex_rem > thr and hex_rem <= thr + lock_pad then
								if dbg_on then
									H.trace_decision(u, "cc_hold", e.ent, "HOLD", string.format("%s rem=%.2f thr=%.2f", nm, hex_rem, thr), now)
								end
								return true, nm
							end
						end
					end
				end
			end
		end
	end
	return false
end

function H.tick_combat_unit(u, partner, e, now, is_clone, run_partner, paired)
	if not u or not Entity.IsAlive(u) or not e or not e.ent then return end
	if is_clone then state.clone_hud_target = e.ent end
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
	if H.try_aoe_danger_escape(u, now, e) then return end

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
	local blink_reach
	if not volley_active then
		local jumped, approach = H.try_blink_gapclose(u, e, now, is_clone, partner)
		if jumped then return end
		blink_reach = approach
	end

	if e.linken then
		if H.try_linken_break(u, e, now) then return end
	end

	local rules = H.combat_ui(u, is_clone)
	local items_enabled = rules.use_items:ListEnabled()
	local ab_enabled = rules.abilities_main:ListEnabled()

	local acting_partner = (paired or run_partner) and partner or nil
	local cm = ui.combo_mode and ui.combo_mode:Get() or 0
	local burst_fast = (not state.bg_mode) and cm ~= 1 and ui.fast_orders and ui.fast_orders:Get()

	if H.try_side_hex(u, partner, e, upos, now) then return end
	if e.channeling and ui.cc_chain:Get()
		and ((rules.use_items:Get("item_rod_of_atos") and H.is_item_ready(u, H.find_item(u, "item_rod_of_atos"), now))
			or (rules.use_items:Get("item_gungir") and H.is_item_ready(u, H.find_item(u, "item_gungir"), now)))
	then
		local interrupted = false
		for i = 1, #items_enabled do
			local nm = items_enabled[i]
			if nm == "item_sheepstick" or nm == "item_abyssal_blade" or nm == "item_orchid" or nm == "item_bloodthorn" then
				if H.try_item_by_name(u, nm, e, now, true, is_clone, acting_partner, run_partner or false) then
					if not burst_fast then return end
					interrupted = true
					break
				end
			end
		end
		if not interrupted and run_partner then run_partner() end
	end

	if ui.hold_first:Get() and (not e.debuff_immune) and (not e.linken) and (not e.invuln) then
		for i = 1, #items_enabled do
			local nm = items_enabled[i]
			if H.try_item_by_name(u, nm, e, now, true, is_clone, acting_partner, run_partner or false) then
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
			if H.try_item_by_name(u, nm, e, now, false, is_clone, acting_partner, run_partner or false) then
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

	local defer_fs = (not is_clone) and H.td_allowed("ult", now) and not (partner and Entity.IsAlive(partner))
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

	local hold_qwe = H.holding_for_cc_chain and H.holding_for_cc_chain(u, acting_partner, e, now, is_clone, 0.30) or false
	local hold_ult = hold_qwe and (H.holding_for_cc_chain(u, acting_partner, e, now, is_clone, 0.15) == true) or false
	local waiting_field = false
	for i = 1, #ab_enabled do
		local ab_nm = ab_enabled[i]
		if ab_nm == "arc_warden_tempest_double" or ((not ult_has_entry) and i == 1 and H.td_allowed("ult", now)) then
			if (not hold_ult) and (not is_clone) and H.td_allowed("ult", now) and not (partner and Entity.IsAlive(partner)) then
				local ult = NPC.GetAbility(u, "arc_warden_tempest_double")
				local blink_ok = ui.blink_td_relay and ui.blink_td_relay:Get()
					and ui.use_items:Get("item_blink") and ui.blink_mode:Get() < 2
					and H.is_item_ready(u, H.find_item(u, "item_blink"), now)
				local relay_ext = blink_ok and 2350 or 1650
				if H.is_ability_ready(u, ult, now) and dist <= relay_ext then
					local sp = H.solve_td_spawn_pos(u, e)
					if sp and H.send_td(u, ult, sp, now, "ult", e.ent, state.capture and "capture" or "hold") then
						return
					end
				end
			end
			if (not hold_qwe) and waiting_field and H.try_single_field(u, partner, e, now) then return end
			ult_has_entry = false
		end
		if ab_nm == "arc_warden_magnetic_field" then
			waiting_field = defer_fs and ult_has_entry and ui.dfield_auto:Get()
				and ui.dfield_trigger and ui.dfield_trigger:Get() == 1 and dist <= 1100
				and not e.is_summon and not e.invuln and e.visible
				and H.combat_ui(nil, true).abilities_main:Get(ab_nm)
				and H.is_ability_ready(u, NPC.GetAbility(u, "arc_warden_tempest_double"), now)
			if (not hold_qwe) and (not waiting_field) and H.try_single_field(u, partner, e, now) then
				return
			end
		elseif ab_nm == "arc_warden_flux" then
			if not hold_qwe then
				local q = NPC.GetAbility(u, "arc_warden_flux")
				if H.is_ability_ready(u, q, now) and dist <= H.flux_range(u, q) and (not e.linken) then
					local ok, why = H.flux_target_ok(u, q, e, now, false)
					if not ok then
						if why == "muted" or why == "scep_sil_chain" then
							H.trace_decision(u, "flux", e.ent, "SKIP", why, now)
						end
					else
						local scep = NPC.HasScepter(u)
						if H.cast_target(u, q, e.ent, now, scep and "sil" or "flux") then
							if scep then
								state.combat.sil_reserve_target = e.ent
								state.combat.sil_reserve_orchid = false
								state.combat.sil_reserve_until = now + 0.62
								state.combat.sil_reserve_seq = H.order_slot(u).last_seq or 0
							end
							H.trace_decision(u, "flux", e.ent, "CAST", why, now)
							return
						end
					end
				end
			end
		elseif ab_nm == "arc_warden_spark_wraith" then
			if not hold_qwe then
				if blink_reach then
					if ui.trace and ui.trace:Get() then
						H.trace_decision(u, "spark", e.ent, "SKIP", string.format("blink_hex_approach reach=%.0f", blink_reach), now)
					end
				elseif H.try_spark_wraith(u, e, now, is_clone, true) then
					return
				end
			end
		end
	end

	if (not hold_qwe) and defer_fs and H.try_fallen_sky_combat(u, e, now, dist, is_clone) then
		return
	end

	local tpos = H.ground_pos(e.x, e.y)
	local stay_pos, in_bubble_mode, stay_urgent, step_min = H.bubble_stay_pos(u, tpos, atk_r, now, is_clone, false, e)
	local omni_emerg = (ui.dfield_omnislash and ui.dfield_omnislash:Get()) and (H.has_omnislash_or_duel(u) ~= nil)

	if stay_pos and omni_emerg then
		H.move_unit(u, stay_pos, now, false, 0.14, nil, step_min)
		return
	end

	if e.invuln or e.ethereal then
		if stay_pos then
			H.move_unit(u, stay_pos, now, false, 0.18, nil, step_min)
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
			H.move_unit(u, stay_pos, now, false, 0.16, nil, step_min)
			return
		end
		if in_bubble_mode or not rules.orbwalk:Get() then
			H.attack_unit(u, e.ent, now)
			return
		end
		local keep_d = atk_r * ((rules.keep_dist and rules.keep_dist:Get() or 78) * 0.01)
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
			H.move_unit(u, stay_pos, now, false, 0.16, nil, step_min)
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
	state.illu_atk[idx] = nil
	if Entity and type(Entity.GetOwner) == "function" then
		local ow = Entity.GetOwner(il)
		if ow and (ow == clone or ow == state.last_double_ref) then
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

function H.illusion_trace(il, kind, now, dest, target, delay)
	if not ((ui.debug and ui.debug:Get()) or (ui.trace and ui.trace:Get())) then return end
	local idx = Entity.GetIndex(il)
	local info = state.illu_owner[idx]
	if not info or info.ref ~= il then return end
	local tid = target and Entity.GetIndex(target) or 0
	local has_td = state.clone_ref ~= nil
	if info.action == kind and info.tid == tid and info.had_td == has_td and now - (info.logged or -99) < 3.0 then return end
	info.action, info.tid, info.logged, info.had_td = kind, tid, now, has_td
	local x, y = Entity.GetAbsOriginXYZ(il)
	local pos = dest or (target and H.get_pos(target))
	local msg = string.format("MANTA t=%.2f id=%d owner=%s action=%s xy=%.0f,%.0f to=%.0f,%.0f target=%d dt=%.2f td=%d",
		now, idx, info.own, kind, x, y, pos and pos.x or x, pos and pos.y or y, tid, delay or 0, has_td and 1 or 0)
	H.log_dbg(msg)
	if not (ui.debug and ui.debug:Get()) and Log and Log.Write then Log.Write("[Arc Pro][TRACE] " .. msg) end
end

function H.illusion_ready(il, now)
	local info = state.illu_owner[Entity.GetIndex(il)]
	if info and info.ref == il and now < (info.pause or 0) then return false end
	local ms = Enum.ModifierState
	return not H.is_unit_channelling(il) and not NPC.IsWaitingToSpawn(il)
		and not NPC.HasState(il, ms.MODIFIER_STATE_STUNNED) and not NPC.HasState(il, ms.MODIFIER_STATE_COMMAND_RESTRICTED)
		and not NPC.HasState(il, ms.MODIFIER_STATE_OUT_OF_GAME) and not NPC.HasState(il, ms.MODIFIER_STATE_INVULNERABLE)
		and not NPC.HasState(il, ms.MODIFIER_STATE_NIGHTMARED) and not NPC.HasState(il, ms.MODIFIER_STATE_TAUNTED)
end

function H.pause_illusion(il, me, clone, now, external)
	if not il or il == me or il == clone or not me or not Entity.IsNPC(il) or not Entity.IsAlive(il)
		or not NPC.IsIllusion(il) or NPC.GetUnitName(il) ~= K.HERO_NAME or Entity.GetTeamNum(il) ~= Entity.GetTeamNum(me) then return end
	local pl = Players.GetLocal()
	if not pl or not Entity.IsControllableByPlayer(il, Player.GetPlayerID(pl)) then return end
	local duration = external and 1.15 or (ui.manual_pause and ui.manual_pause:Get() or 4)
	if duration <= 0.05 then return end
	H.get_illusion_owner(il, me, clone, now)
	local idx = Entity.GetIndex(il)
	local info = state.illu_owner[idx]
	info.pause = math.max(info.pause or 0, now + duration)
	state.illu_atk[idx] = nil
	H.illusion_trace(il, external and "external" or "manual", now, nil, nil, duration)
end

function H.illusion_target(u)
	if not u or not Entity.IsAlive(u) or Entity.IsDormant(u) or NPC.IsWaitingToSpawn(u)
		or NPC.IsCourier(u) or NPC.IsWard(u) or not (Entity.IsHero(u) or NPC.IsCreep(u) or NPC.IsStructure(u)) then return false end
	local ms = Enum.ModifierState
	if NPC.HasState(u, ms.MODIFIER_STATE_INVULNERABLE) or NPC.HasState(u, ms.MODIFIER_STATE_OUT_OF_GAME)
		or NPC.HasState(u, ms.MODIFIER_STATE_ATTACK_IMMUNE) then return false end
	local nm = NPC.GetUnitName(u) or ""
	return not (nm:find("watch_tower", 1, true) or nm:find("roshan", 1, true) or nm:find("miniboss", 1, true))
end

function H.illusion_push(pl, il, team, now, goal, fast, survivor)
	if NPC.IsAttacking(il) or NPC.HasState(il, Enum.ModifierState.MODIFIER_STATE_ROOTED) then return false end
	local idx = Entity.GetIndex(il)
	local rec = state.illu_atk[idx]
	if rec and rec.contact then rec = nil end
	local dt = rec and now - rec.at or 99
	local x, y = Entity.GetAbsOriginXYZ(il)
	local dest, kind = goal, goal and "fmv" or "ipush"
	local stuck, target = false, nil
	if rec and rec.x then
		local left = H.dist2d_xy(x, y, rec.dx, rec.dy)
		local changed = (survivor and rec.kind == "fmv") or (goal and (rec.kind ~= "fmv" or H.dist2d_xy(goal.x, goal.y, rec.gx, rec.gy) > 320))
		if not changed and left > 120 then
			if dt < 1.15 then return false end
			if H.dist2d_xy(x, y, rec.x, rec.y) >= 50 then
				rec.x, rec.y, rec.at = x, y, now
				if NPC.IsRunning(il) then return false end
			else
				stuck = true
			end
		elseif dt < 0.55 then return false end
	elseif rec and dt < (goal and 0.9 or 1.15) then return false end
	local lane = survivor and H.farm_lane_forward_pos(x, y, team, nil)
	if not dest and (not stuck or survivor) then
		local near = NPCs.InRadius(H.ground_pos(x, y), 1500, team, Enum.TeamType.TEAM_ENEMY)
		local best, reach = 1501, survivor and H.attack_range(il) or 0
		local close, score
		for i = 1, #near do
			local u = near[i]
			if H.illusion_target(u) then
				local tx, ty = Entity.GetAbsOriginXYZ(u)
				local d = H.dist2d_xy(x, y, tx, ty)
				if survivor and d <= reach then
					local same = rec and rec.tidx == Entity.GetIndex(u)
					local priority = d - (same and 120 or 0)
					if (not score or priority < score) and not NPC.HasState(u, Enum.ModifierState.MODIFIER_STATE_INVISIBLE)
						and not (ui.respect_bm and ui.respect_bm:Get() and (not ui.bm_mode or ui.bm_mode:Get() == 0)
							and not (ui.bm_clone_ignore and ui.bm_clone_ignore:Get()) and NPC.HasModifier(u, "modifier_item_blade_mail_reflect"))
					then
						close, score = u, priority
					end
				elseif not stuck and d > 120 and d < best
					and (not lane or (tx - x) * (lane.x - x) + (ty - y) * (lane.y - y) >= 0)
				then
					dest, best, target = H.ground_pos(tx, ty), d, u
				end
			end
		end
		if close then
			Player.AttackTarget(pl, il, close, false, false, fast, "arc_pro", false)
			state.illu_atk[idx] = { kind = "iatk", tidx = Entity.GetIndex(close), at = now }
			H.mark_bg_order(true)
			H.illusion_trace(il, "iatk", now, nil, close, rec and dt or 0)
			return true
		end
	end
	local side = 0
	if stuck then
		local fwd = goal or lane or H.farm_lane_forward_pos(x, y, team, nil)
		if fwd then
			local dx, dy = fwd.x - x, fwd.y - y
			local len = math.max(1, math.sqrt(dx * dx + dy * dy))
			local step = math.min(len, 480)
			side = (rec.side == 1) and -1 or 1
			local ax = x + (dx * step - dy * side * 144) / len
			local ay = y + (dy * step + dx * side * 144) / len
			local wx, wy = H.nearest_walkable_pos(ax, ay, 144)
			if wx then dest = H.ground_pos(wx, wy) end
		end
	end
	if not dest then dest = lane or H.farm_lane_forward_pos(x, y, team, nil) end
	if not dest or H.dist2d_xy(x, y, dest.x, dest.y) < 100 then return false end
	local wx, wy = H.nearest_walkable_pos(dest.x, dest.y, 144)
	if not wx or H.dist2d_xy(x, y, wx, wy) < 100 then
		lane = lane or H.farm_lane_forward_pos(x, y, team, nil)
		if lane then wx, wy = H.nearest_walkable_pos(lane.x, lane.y, 144) end
		if not wx or H.dist2d_xy(x, y, wx, wy) < 100 then
			H.illusion_trace(il, "blocked", now, dest, target)
			return false
		end
		target = nil
	end
	dest = H.ground_pos(wx, wy)
	Player.PrepareUnitOrders(pl, Enum.UnitOrder.DOTA_UNIT_ORDER_ATTACK_MOVE, nil, dest, nil,
		Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, il, false, false, false, fast, "arc_pro", false)
	state.illu_atk[idx] = { kind = kind, tidx = 0, at = now, x = x, y = y, dx = wx, dy = wy,
		gx = goal and goal.x, gy = goal and goal.y, side = side }
	H.mark_bg_order(true)
	H.illusion_trace(il, stuck and "reroute" or kind, now, dest, target, rec and dt or 0)
	return true
end

function H.tick_manta_block(me, clone, e, now, owner_filter)
	if (now - (state.last_manta_tick_at or -99)) < 0.24 then return end
	if state.bg_mode and not H.bg_budget_ok(clone, now, true) then return end
	local pl = Players.GetLocal()
	if not pl then return end
	local pid = Player.GetPlayerID(pl)
	local my_team = Entity.GetTeamNum(me)
	local main_cover = ui.manta_in_field and ui.manta_in_field:Get()
	local copy_rules = H.combat_ui(clone, true)
	local copy_cover = copy_rules.manta_in_field and copy_rules.manta_in_field:Get()
	local fields = (main_cover or copy_cover) and H.active_fields_list(now) or nil
	local has_fields = fields ~= nil and #fields > 0
	local has_target = (e ~= nil and e.ent ~= nil and not e.invuln)
	if (not has_target) and (not has_fields) then return end
	state.last_manta_tick_at = now

	local scan_pts = {}
	local illus = {}
	local seen_il = {}
	local il_fresh = (state.my_illusions ~= nil) and (state.last_sim_tick ~= nil) and (state.my_illusions_tick == state.last_sim_tick)
	if il_fresh then
		local pool = state.my_illusions
		if #pool == 0 then return end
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
		for i = 1, #pool do
			local u = pool[i]
			if u and u ~= me and u ~= clone and Entity.IsAlive(u) and not Entity.IsDormant(u) and H.illusion_ready(u, now) then
				local ux, uy = Entity.GetAbsOriginXYZ(u)
				local near_any = false
				if ux and uy then
					for si = 1, #scan_pts do
						if H.dist2d_xy(ux, uy, scan_pts[si].x, scan_pts[si].y) <= 1550 then
							near_any = true
							break
						end
					end
				end
				if near_any then
					local own = H.get_illusion_owner(u, me, clone, now)
					if (not owner_filter) or owner_filter == "both" or own == owner_filter then
						illus[#illus + 1] = u
					end
				end
			end
		end
	else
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
		for si = 1, #scan_pts do
			local units = NPCs.InRadius(scan_pts[si], 1550, my_team, Enum.TeamType.TEAM_FRIEND)
			for i = 1, #units do
				local u = units[i]
				if u and u ~= me and u ~= clone and Entity.IsAlive(u)
					and NPC.IsIllusion(u) and NPC.GetUnitName(u) == K.HERO_NAME and not Entity.IsDormant(u) and H.illusion_ready(u, now)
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
		local handled = false
		local copy_owner = has_fields and H.get_illusion_owner(il, me, clone, now) == "clone"
		if has_fields and ((copy_owner and copy_cover) or (not copy_owner and main_cover)) then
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
						H.illusion_trace(il, "mv", now, H.ground_pos(tx, ty))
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
					H.illusion_trace(il, "atk", now, nil, e.ent)
					H.mark_bg_order(true)
					issued = issued + 1
				end
			elseif (NPC.IsAttacking(il) or (rec and rec.kind == "atk")) and ((not rec) or rec.kind ~= "bm_h" or (now - rec.at) >= 0.30) then
				Player.HoldPosition(pl, il, false, false, fast, "arc_pro")
				state.illu_atk[ii] = { kind = "bm_h", tidx = 0, at = now }
				H.illusion_trace(il, "bm_h", now, nil)
				H.mark_bg_order(true)
				issued = issued + 1
			end
		end
	end
end

function H.tick_idle_manta_illusions(me, clone, now, clone_busy, only_survivors)
	if not (ui.manta_idle_push and ui.manta_idle_push:Get()) then return end
	if (now - (state.last_manta_idle_at or -99)) < 0.55 then return end
	if not H.bg_budget_ok(clone, now, true) then return end
	if H.queue_len() >= 5 then return end
	local pl = Players.GetLocal()
	if not pl then return end
	local pid = Player.GetPlayerID(pl)
	local my_team = Entity.GetTeamNum(me)
	local live_double = clone and Entity.IsAlive(clone)
	local skip_clone_il = (clone_busy == true) or now < (state.clone_manual_until or 0)
		or now < (state.combat.after_until or 0)
	local il_fresh = (state.my_illusions ~= nil) and (state.last_sim_tick ~= nil) and (state.my_illusions_tick == state.last_sim_tick)
	if il_fresh and #state.my_illusions == 0 then return end
	local all_h = il_fresh and state.my_illusions or Heroes.GetAll()
	if not all_h then return end
	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	state.last_manta_idle_at = now
	local issued = 0
	for i = 1, #all_h do
		if issued >= 2 or H.queue_len() >= 5 then return end
		local il = all_h[i]
		if il and il ~= me and il ~= clone and Entity.IsAlive(il) and not Entity.IsDormant(il)
			and (il_fresh or (Entity.GetTeamNum(il) == my_team
				and NPC.IsIllusion(il) and NPC.GetUnitName(il) == K.HERO_NAME
				and Entity.IsControllableByPlayer(il, pid)))
			and H.illusion_ready(il, now)
		then
			local own = H.get_illusion_owner(il, me, clone, now)
			local survivor = own == "clone" and not live_double
			if (not only_survivors or survivor) and not (skip_clone_il and own == "clone" and live_double) then
				if NPC.IsAttacking(il) then
					local rec = state.illu_atk[Entity.GetIndex(il)]
					if rec and rec.kind == "ipush" then rec.contact = true end
				elseif H.illusion_push(pl, il, my_team, now, nil, fast, survivor) then
					issued = issued + 1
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
	local il_fresh = (state.my_illusions ~= nil) and (state.last_sim_tick ~= nil) and (state.my_illusions_tick == state.last_sim_tick)
	if il_fresh and #state.my_illusions == 0 then return end
	local units = il_fresh and state.my_illusions or NPCs.InRadius(cpos, 1300, my_team, Enum.TeamType.TEAM_FRIEND)
	local fast = ui.fast_orders and ui.fast_orders:Get() == true
	local issued = 0
	for i = 1, #units do
		if issued >= 2 or H.queue_len() >= 6 then return end
		local il = units[i]
		if il and il ~= me and il ~= clone and Entity.IsAlive(il)
			and (not il_fresh or (not Entity.IsDormant(il) and H.dist2d(cpos, H.get_pos(il)) <= 1300))
			and (il_fresh or (NPC.IsIllusion(il) and NPC.GetUnitName(il) == K.HERO_NAME and not Entity.IsDormant(il)
				and Entity.IsControllableByPlayer(il, pid)))
			and H.illusion_ready(il, now)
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
							if H.illusion_target(cand)
								and not Entity.IsHero(cand)
							then
								local cand_ok = true
								if NPC.IsStructure(cand) then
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
			if H.illusion_target(use_tgt) then
				local use_tidx = Entity.GetIndex(use_tgt)
				if (not rec) or rec.kind ~= "fatk" or rec.tidx ~= use_tidx or ((now - rec.at) >= 0.80 and not NPC.IsAttacking(il)) then
					Player.AttackTarget(pl, il, use_tgt, false, false, fast, "arc_pro", false)
					state.illu_atk[ii] = { kind = "fatk", tidx = use_tidx, at = now }
					H.illusion_trace(il, "fatk", now, nil, use_tgt)
					H.mark_bg_order(true)
					issued = issued + 1
				end
			elseif dest_pos and H.illusion_push(pl, il, my_team, now, dest_pos, fast) then
				issued = issued + 1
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
		and (not best.linken) and H.can_target_spell(best, false, true, false, clone)
	then
		if H.cast_target(clone, q, best.ent, now, "peel_q") then return end
	end
	H.try_spark_wraith(clone, best, now, true)
	local rules = H.combat_ui(clone)
	if rules.use_neutrals and rules.use_neutrals:Get() then
		if (not best.linken) and H.can_target_spell(best, false, true, true, clone, 25, now) then
			local cb_it = NPC.GetItem(clone, "item_crippling_crossbow", true)
			if H.is_item_ready(clone, cb_it, now) and H.dist2d_xy(cpos.x, cpos.y, best.x, best.y) <= H.ability_range(clone, cb_it, 700) then
				if H.cast_target(clone, cb_it, best.ent, now, "peel_cb") then return end
			end
		end
		if (not best.linken) and (not best.allied_big_cc) and H.can_target_spell(best, false, true, false, clone) then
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
	local ep_down = ui.escape_push_key and ui.escape_push_key:IsDown() and not state.capture_wait_up and not Input.IsInputCaptured()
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
		local use_ult = H.td_allowed("ult_push", now) and (H.find_item(me, "item_hurricane_pike") or H.find_item(me, "item_force_staff")) ~= nil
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
			if not H.td_allowed("ult_push", now) or not (H.find_item(me, "item_hurricane_pike") or H.find_item(me, "item_force_staff")) then
				if P.ult_sent_at and now - P.ult_sent_at < 0.55 then return true end
				P.stage = "done"
				return true
			end
			local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
			if H.is_ability_ready(me, ult, now) then
				local sp = H.ground_pos(mpos.x - P.dx * 115, mpos.y - P.dy * 115)
				if not H.is_walkable(sp.x, sp.y) then sp = mpos end
				if H.send_td(me, ult, sp, now, "ult_push", nil) then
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
			state.clone_mode_str = "SAVE"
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
				state.clone_mode_str = "SAVE"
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
	local pref = ui.clone_auto_target and ui.clone_auto_target:Get() or 0
	for i = 1, #elist do
		local e = elist[i]
		if e and e.ent and e.visible and (not e.invuln or (e.trap_rem or 0) > 0) then
			local dc = H.dist2d_xy(cpos.x, cpos.y, e.x, e.y)
			local dm = mpos and H.dist2d_xy(mpos.x, mpos.y, e.x, e.y) or 99999
			if dc <= rad or (dm <= rad and dc <= rad + 450) then
				local sc = -dc + (1 - (e.hp_pct or 1)) * 500
				if e.channeling then sc = sc + 700 end
				if dm <= 650 then sc = sc + 280 end
				if pref == 1 then sc = -dc
				elseif pref == 2 then sc = -(e.hp or 99999) - dc * 0.001 end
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

function H.open_td_window(me, now)
	state.td_window = nil
	if ui.clone_key_mode:Get() == 1 and H.is_clone_combo_active(false)
		and ui.clone_combo_key:IsDown() and Entity.IsAlive(me) and not state.clone_ref
		and ui.clone_spawn_for_combo:Get() and ui.td_policy:Get() ~= 2 then
		state.td_window = now + 0.60
	end
end

function H.clear_clone_target()
	state.clone_toggle_target, state.was_in_clone_combo = nil, false
	state.clone_in_main_combo, state.visual_clone = false, false
	if not state.visual_main then state.visual_target = nil end
	state.combat.after_target, state.combat.after_until = nil, 0
	state.combat.last_target_idx_clone = nil
end

function H.combo_marker(me, clone)
	local tgt = state.visual_target
	if not tgt or state.capture_wait_up or Input.IsInputCaptured() then return nil end
	local main = state.visual_main and me and Entity.IsAlive(me)
	local partner = state.visual_clone and clone and Entity.IsAlive(clone)
	if state.visual_clone_key then
		if not partner or not H.is_clone_combo_active(false) then return nil end
	elseif ui.combo_key_mode:Get() == 1 then
		if not state.capture or state.capture.ent ~= tgt then return nil end
	elseif not ui.combo_key:IsDown() then
		return nil
	end
	if main or partner then return tgt, main, partner end
	return nil
end

function H.prefer_clone_item(me, clone, e, now, dc, dm)
	local closer = dc + 120 < dm
	local rem, duration = H.double_remaining(clone, now)
	local expiring = rem > 0 and rem <= math.min(6, duration * 0.25)
	if rem <= H.ping_out() + 0.03 then return false end
	if not (e.channeling or expiring or closer) then return false end
	if e.linken or e.invuln then return closer end
	local rules = H.combat_ui(clone)
	local enabled = rules.use_items:ListEnabled()
	for i = 1, #enabled do
		local id = enabled[i]
		local interrupt = id == "item_sheepstick" or id == "item_abyssal_blade" or id == "item_orchid"
			or (id == "item_bloodthorn" and rules.bt_hex_mode:Get() ~= 5 and ui.bt_hex_mode:Get() ~= 5)
		local shared = id == "item_nullifier" or id == "item_ethereal_blade" or id == "item_rod_of_atos" or id == "item_gungir"
		if (interrupt or (shared and not e.channeling)) and ui.use_items:Get(id) then
			local ci = H.find_item(clone, id)
			local hi = ci and H.find_item(me, id)
			if ci and hi and H.is_item_ready(clone, ci, now) and H.is_item_ready(me, hi, now)
				and not H.ability_in_backoff(clone, ci, now) and not H.ability_in_backoff(me, hi, now)
			then
				local range = id == "item_abyssal_blade" and 175 or ((id == "item_sheepstick" or id == "item_ethereal_blade") and 800
					or ((id == "item_rod_of_atos" or id == "item_gungir") and 1100 or 900))
				local cin = dc <= H.ability_range(clone, ci, range)
				local hin = dm <= H.ability_range(me, hi, range)
				if cin or hin then
					if not cin then return false end
					local ct = H.impact_time(clone, ci, id, e)
					if ct + 0.03 >= rem then return false end
					if not hin then return true end
					local ht = H.impact_time(me, hi, id, e)
					if e.channeling and math.abs(ct - ht) > 0.01 then return ct < ht end
					if math.abs(ct - ht) > 0.04 then return ct < ht end
					return expiring or closer or e.channeling == true
				end
			end
		end
	end
	return closer or e.channeling == true
end

function H.switch_clone_target(me, clone, pos, now, pressed)
	local lock = state.clone_switch
	if pressed and lock then
		state.clone_switch, state.td_window = nil, nil
		H.clear_clone_target()
		return nil
	end
	if not pos or (not lock and not pressed) then return nil end
	if not clone then
		if state.clone_missing_at then return nil end
		if pressed then
			if not Entity.IsAlive(me) or not ui.clone_spawn_for_combo:Get() or ui.td_policy:Get() == 2 then return nil end
			if not H.is_ability_ready(me, NPC.GetAbility(me, "arc_warden_tempest_double"), now) then return nil end
		elseif now > math.max(state.td_window or 0, state.td_pending_until or 0) then
			state.clone_switch, state.td_window = nil, nil
			return nil
		end
	end
	if lock and not Entity.IsNPC(lock.ent) then
		state.clone_switch, state.td_window = nil, nil
		return nil
	end
	if lock and Entity.IsAlive(lock.ent) then
		local e = state.enemies[lock.idx]
		if e and e.ent == lock.ent and e.visible and not Entity.IsDormant(e.ent) and H.dist2d_xy(pos.x, pos.y, e.x, e.y) <= 2550 then
			lock.seen = now
			if not e.invuln or (e.trap_rem or 0) > 0 then return e end
		elseif now - lock.seen > 0.70 then
			state.clone_switch, state.td_window = nil, nil
		end
		return nil
	end
	local origin = pos
	local radius = 1600
	if pressed then
		origin = Input.GetWorldCursorPos()
		if not origin then return nil end
		local selection = ui.double or ui
		radius = selection.target_radius and selection.target_radius:Get() or 700
	end
	local best
	for i = 1, #state.enemy_list do
		local e = state.enemy_list[i]
		if e and e.ent and e.visible and not e.is_summon and not e.invuln and Entity.IsNPC(e.ent)
			and Entity.IsAlive(e.ent) and not Entity.IsDormant(e.ent) and not NPC.IsIllusion(e.ent)
			and H.dist2d_xy(pos.x, pos.y, e.x, e.y) <= 2550 then
			local dist = H.dist2d_xy(origin.x, origin.y, e.x, e.y)
			if dist <= radius then best, radius = e, dist end
		end
	end
	state.clone_switch = best and { ent = best.ent, idx = best.idx, seen = now } or nil
	if not best then
		state.td_window = nil
		if lock then H.clear_clone_target() end
		return nil
	end
	if pressed then
		state.clone_manual_until = 0
		if not clone then state.td_window = now + 0.60 end
	end
	return best
end

function H.tick_combo(me, clone, now)
	state.slash_lock = nil
	state.clone_in_main_combo = false
	state.manta_free = false
	state.visual_target, state.visual_main, state.visual_clone, state.visual_clone_key = nil, false, false, false
	local cap_mode = (ui.combo_key_mode and ui.combo_key_mode:Get() == 1) == true
	local cap_edge = (state.combo_press_edge == true)
	state.combo_press_edge = false
	local switch_press = state.clone_switch_press
	state.clone_switch_press = nil
	if H.tick_push_chain(me, clone, now) then
		return true
	end

	local captured = Input.IsInputCaptured() or state.capture_wait_up
	local main_alive = Entity.IsAlive(me)
	local mpos = H.get_pos(me)
	local cpos_now = clone and H.get_pos(clone) or nil
	local ref_pos = (main_alive and mpos) or cpos_now or mpos

	local main_down = false
	local cap_e, cap_active = nil, false
	if cap_mode then
		if not captured or state.capture then
			cap_e, cap_active = H.eval_capture_state(me, clone, now, cap_edge and not captured, ref_pos, main_alive)
			if captured then cap_e, cap_active = nil, false end
		end
	else
		state.capture = nil
		main_down = ui.combo_key and ui.combo_key:IsDown() and not captured
	end
	local switching = ui.clone_key_mode and ui.clone_key_mode:Get() == 2
	local switched
	if switching and not captured and not main_down and not cap_active then
		switched = H.switch_clone_target(me, clone, cpos_now or mpos, now, switch_press)
	end
	local clone_down = switched ~= nil or (not switching and H.is_clone_combo_active(captured))

	local chosen = cap_e
	local picked = main_down and main_alive and ref_pos and clone and ui.dfield_auto and ui.dfield_auto:Get()
		and ui.dfield_trigger and ui.dfield_trigger:Get() == 1
	if picked then chosen = H.pick_target(me, ref_pos, state.combat.target, now, false) end
	local main_slash, clone_slash
	local slash_checked = false
	if not captured and ui.dfield_omnislash and ui.dfield_omnislash:Get()
		and (state.slash_present or (state.omni and next(state.omni))) then
		slash_checked = true
		local main_threat = main_alive and H.has_omnislash_or_duel(me)
		if main_threat and main_threat.is_omnislash then main_slash = main_threat end
		local clone_threat = clone and H.has_omnislash_or_duel(clone)
		if clone_threat and clone_threat.is_omnislash then clone_slash = clone_threat end
		if main_slash and clone_slash and main_slash.ent == clone_slash.ent then
			if H.dist2d(H.slash_origin(clone), clone_slash) < H.dist2d(H.slash_origin(me), main_slash) then
				local alt = main_alive and H.has_omnislash_or_duel(me, false, clone_slash.ent)
				main_slash = (alt and alt.is_omnislash) and alt or nil
			else
				local alt = clone and H.has_omnislash_or_duel(clone, false, main_slash.ent)
				clone_slash = (alt and alt.is_omnislash) and alt or nil
			end
		end
	end
	local slash_state
	if slash_checked then
		slash_state = main_slash or false
	end
	local use_pair = main_down or cap_active or (main_slash ~= nil and clone ~= nil)
	local manual_field = H.tick_double_field(me, clone, use_pair, now, chosen, slash_state)
	if main_slash and not (manual_field and state.td_pending_until and now < state.td_pending_until) then
		H.defend_slash(me, clone, main_slash, now)
	end
	if clone_slash then H.defend_slash(clone, nil, clone_slash, now) end
	if manual_field then
		state.bg_mode = false
		return true
	end

	if not ref_pos then return false end

	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or -1
	local spark_assist = false
	local function clone_can_join(tgt_e)
		if not clone or now < (state.clone_manual_until or 0) then return false end
		if not cpos_now then return true end
		local farm_on = H.is_clone_farm_active()
		local d_cl_e = H.dist2d_xy(cpos_now.x, cpos_now.y, tgt_e.x, tgt_e.y)
		local rules = H.combat_ui(clone)
		local cl_blink = rules.use_items:Get("item_blink") and rules.blink_mode:Get() ~= 3 and H.is_item_ready(clone, H.find_item(clone, "item_blink"), now)
		local cl_sp = NPC.GetAbility(clone, "arc_warden_spark_wraith")
		local cl_sp_rdy = rules.abilities_main:Get("arc_warden_spark_wraith") and H.is_ability_ready(clone, cl_sp, now)
		local sticky = (state.combat.after_target == tgt_e.ent and now < (state.combat.after_until or 0)) or (state.combat.last_target_idx_clone == tgt_e.idx)
		local separation = mpos and H.dist2d_xy(mpos.x, mpos.y, cpos_now.x, cpos_now.y) or math.huge
		local remote_farm = farm_on and separation > 2200
		local approach = separation <= 900 and H.dist2d_xy(mpos.x, mpos.y, tgt_e.x, tgt_e.y) <= 1850
		local max_join = cl_blink and 2350 or ((cl_sp_rdy or approach) and 2100 or 1850)
		if sticky then
			max_join = math.max(max_join, farm_on and (cl_blink and 2350 or 2100) or (cl_blink and 2650 or 2350))
		elseif remote_farm then
			max_join = cl_blink and 1650 or 1250
		end
		if d_cl_e <= max_join then return true end
		spark_assist = farm_on and cl_sp_rdy and tgt_e.visible and not tgt_e.dormant and not tgt_e.invuln
			and not tgt_e.is_summon and d_cl_e <= H.ability_range(clone, cl_sp, 2000)
			and not H.has_invis_or_fade(clone, now)
		return false
	end
	local function tick_pair(e, joined)
		if not joined then
			H.tick_combat_unit(me, nil, e, now, false)
			if spark_assist and H.try_spark_wraith(clone, e, now, true) then
				state.clone_handled_tick = tick
				state.clone_in_main_combo, state.visual_clone = true, true
				state.clone_mode_str, state.clone_hud_target = "COMBO", e.ent
			end
			return
		end
		local clone_first = false
		if ui.double_first:Get() then
			local dc = cpos_now and H.dist2d_xy(cpos_now.x, cpos_now.y, e.x, e.y) or 99999
			local dm = mpos and H.dist2d_xy(mpos.x, mpos.y, e.x, e.y) or 99999
			if state.clone_born_ref == clone then
				clone_first = H.prefer_clone_item(me, clone, e, now, dc, dm)
			else
				clone_first = e.channeling or dc + 120 < dm
			end
		end
		local first, second = clone_first and clone or me, clone_first and me or clone
		local ran_second = false
		local function run_second()
			if ran_second then return end
			ran_second = true
			H.tick_combat_unit(second, first, e, now, not clone_first, nil, true)
		end
		state.clone_mode_str = "COMBO"
		H.tick_combat_unit(first, second, e, now, clone_first, run_second)
		run_second()
	end
	if cap_active and cap_e then
		state.bg_mode = false
		state.was_in_combo = true
		state.combat.target = cap_e.ent
		if (not main_alive) and clone and cpos_now then
			if now >= (state.clone_manual_until or 0) then
				state.clone_in_main_combo = true
				state.visual_target, state.visual_clone = cap_e.ent, true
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
		state.visual_target, state.visual_main, state.visual_clone = cap_e.ent, main_alive, clone_ok
		if clone_ok then
			state.clone_handled_tick = tick
			state.combat.after_target = cap_e.ent
			state.combat.after_until = now + (ui.clone_after_combo and ui.clone_after_combo:Get() or 3.0)
		end
		tick_pair(cap_e, clone_ok)
		H.tick_manta_block(me, clone, cap_e, now, clone_ok and "both" or "main")
		return true
	end
	if not captured and cap_mode and (not cap_active) and state.capture ~= nil then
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
				state.visual_target, state.visual_clone = e_inh.ent, true
				state.clone_handled_tick = tick
				state.clone_mode_str = "COMBO"
				state.combat.after_target = e_inh.ent
				state.combat.after_until = now + (ui.clone_after_combo and ui.clone_after_combo:Get() or 3.0)
				H.tick_combat_unit(clone, nil, e_inh, now, true)
				H.tick_manta_block(me, clone, e_inh, now, "clone")
			elseif not e_inh then
				local fog_e = H.find_fog_target(me, now, true)
				state.manta_free = not fog_e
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
		local e = chosen
		if not picked then e = H.pick_target(me, ref_pos, state.combat.target, now, false) end
		state.combat.target = e and e.ent or nil
		if e then
			local clone_ok = clone_can_join(e)
			state.clone_in_main_combo = clone_ok
			state.visual_target, state.visual_main, state.visual_clone = e.ent, main_alive, clone_ok
			if clone_ok then
				state.clone_handled_tick = tick
				state.combat.after_target = e.ent
				state.combat.after_until = now + (ui.clone_after_combo and ui.clone_after_combo:Get() or 3.0)
			end
			tick_pair(e, clone_ok)
			H.tick_manta_block(me, clone, e, now, clone_ok and "both" or "main")
		else
			local traced = false
			local fog_e = H.find_fog_target(me, now, false)
			state.manta_free = not fog_e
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
		if (not clone) and main_alive and H.td_allowed("ult_cl", now) then
			local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
			if H.is_ability_ready(me, ult, now) then
				local cur = Input.GetWorldCursorPos()
				local e_pre = switched or H.pick_target(me, cur or mpos, state.clone_toggle_target, now, true)
				local sp = H.solve_td_spawn_pos(me, e_pre)
				if sp and H.send_td(me, ult, sp, now, "ult_cl", nil, switching and "switch" or ui.clone_key_mode:Get() == 1 and "toggle" or "hold") then return true end
			end
		end
		if not clone then
			state.clone_toggle_target = nil
			return false
		end
		if clone and now >= (state.clone_manual_until or 0) then
			local cpos = H.get_pos(clone)
			local e = switched or H.pick_target(me, cpos or mpos, state.clone_toggle_target, now, true)
			state.clone_toggle_target = e and e.ent or nil
			if e then
				state.visual_target, state.visual_clone, state.visual_clone_key = e.ent, true, true
				state.clone_handled_tick = tick
				state.clone_mode_str = "COMBO"
				H.tick_combat_unit(clone, main_alive and me or nil, e, now, true)
				H.tick_manta_block(me, clone, e, now, "clone")
			else
				local fog_ce = H.find_fog_target(me, now, true)
				state.manta_free = not fog_ce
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
		if at and Entity.IsNPC(at) and Entity.IsAlive(at) then
			local ae = state.enemies[Entity.GetIndex(at)]
			if ae and ae.ent == at and ae.visible and not Entity.IsDormant(at) and cpos_now and H.dist2d_xy(cpos_now.x, cpos_now.y, ae.x, ae.y) <= 2200 then
				state.bg_mode = true
				state.clone_handled_tick = tick
				state.clone_mode_str = "COMBO"
				H.tick_combat_unit(clone, main_alive and me or nil, ae, now, true)
				H.tick_manta_block(me, clone, ae, now, "clone")
				state.bg_mode = false
				return false
			elseif ae and ae.ent == at and (not ae.visible) and ae.dormant and cpos_now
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
	fm.own_tp, fm.tp_unsafe_until, fm.fight_until, fm.camp_approach, fm.combo_path = nil, nil, nil, nil, nil
	fm.local_combat = nil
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
	fm.last_no_goal_log, fm.last_goal_debug, fm.tp_reason = nil, nil, nil
	fm.last_pack_kind, fm.last_pack_time, fm.pair_done, fm.pair_plan = nil, nil, nil, nil
	fm.pair_message, fm.pair_log_at, fm.pair_check_at, fm.pair_attack_until, fm.pair_recheck_at = nil, nil, nil, nil, nil
	fm.lane_lock = nil
	fm.stuck_at = 0
	fm.stuck_dist = 1e9
	fm.stuck_x = 0
	fm.stuck_y = 0
	fm.deaggro_at, fm.deaggro_tower, fm.deaggro_pending = -999, nil, nil
	if not keep_empty then
		fm.pending_spark = {}
		fm.ally_proj = {}
		fm.danger_mem = {}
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
		fm.camp_meta = {}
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

function H.farm_standoff_pos(from_pos, tgt_pos, standoff_dist, guarded)
	if not tgt_pos then return nil end
	if not from_pos then return H.ground_pos(tgt_pos.x, tgt_pos.y) end
	local d = H.dist2d(from_pos, tgt_pos)
	local keep = math.max(80, standoff_dist or 450)
	if d <= keep then
		return H.ground_pos(from_pos.x, from_pos.y)
	end
	local min_step = guarded and 32 or math.min(90, keep * 0.25)
	local step = math.min(d, math.max(min_step, d - keep))
	local ratio = math.min(1.0, step / math.max(1, d))
	local gx = from_pos.x + (tgt_pos.x - from_pos.x) * ratio
	local gy = from_pos.y + (tgt_pos.y - from_pos.y) * ratio
	local wx, wy = H.nearest_walkable_pos(gx, gy, 140)
	if guarded then
		local left = wx and H.dist2d_xy(wx, wy, tgt_pos.x, tgt_pos.y)
		if left and left >= keep - 20 and left <= d - 24 then return H.ground_pos(wx, wy) end
		local dx, dy = (from_pos.x - tgt_pos.x) / d, (from_pos.y - tgt_pos.y) / d
		for side = -1, 1, 2 do
			local sx, sy = gx - dy * 96 * side, gy + dx * 96 * side
			if H.dist2d_xy(sx, sy, tgt_pos.x, tgt_pos.y) <= d - 20 and H.is_walkable(sx, sy) then
				return H.ground_pos(sx, sy)
			end
		end
		return H.ground_pos(gx, gy)
	end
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

function H.farm_camp_field(clone, field, cpos, creeps, reach)
	local radius = H.ability_sv(field, "radius", 300) + H.unit_aoe_bonus(clone)
	local offset = math.min(radius - 36, H.ability_range(clone, field, 900) - 12)
	if offset < 1 then return nil end
	local threats, closest, dist = {}, nil, 1e9
	for i = 1, #creeps do
		local pp = H.get_pos(creeps[i])
		if pp then
			local d = H.dist2d(cpos, pp)
			if d <= radius * 2 + 150 then threats[#threats + 1] = pp end
			if d < dist then closest, dist = pp, d end
		end
	end
	if not closest or dist > reach + 10 or dist < 1 then return nil end
	if #threats == 0 then threats[1] = closest end
	local ax, ay = (cpos.x - closest.x) / dist, (cpos.y - closest.y) / dist
	local bx, by, best = nil, nil, radius + 16
	for j = -5, 5 do
		local ca, sa = math.cos(j * math.pi / 12), math.sin(j * math.pi / 12)
		local x = cpos.x + (ax * ca - ay * sa) * offset
		local y = cpos.y + (ay * ca + ax * sa) * offset
		local clearance = 1e9
		for i = 1, #threats do
			local p = threats[i]
			clearance = math.min(clearance, H.dist2d_xy(x, y, p.x, p.y))
		end
		if clearance > best then best, bx, by = clearance, x, y end
	end
	if bx then return H.ground_pos(bx, by) end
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
	if #tw_list > 0 then
		local keep = r * 0.30
		for i = 1, #tw_list do
			local tw = tw_list[i]
			local d = H.dist2d_xy(cpos.x, cpos.y, tw.x, tw.y)
			keep = math.max(keep, r + 30 - d)
		end
		max_off = math.min(max_off, keep, r * 0.68)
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
			local sc = -dc * (#tw_list > 0 and 0.8 or 0.35)
			if d_c_tgt then
				local fwd_gain = H.clamp((d_c_tgt - H.dist2d_xy(cx, cy, target_pos.x, target_pos.y)) * 0.50, -80, 160)
				sc = sc + fwd_gain
			end
			if #tw_list > 0 and d_c_tgt and H.dist2d_xy(cx, cy, target_pos.x, target_pos.y) > d_c_tgt + 12 then
				sc = sc - 5000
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
			local sl = K.LANE_SEG_LEN and K.LANE_SEG_LEN[lane]
			local d1, d2, tot
			if sl then
				d1, d2, tot = sl[1], sl[2], sl[3]
			else
				d1 = H.dist2d_xy(pts[1][1], pts[1][2], pts[2][1], pts[2][2])
				d2 = H.dist2d_xy(pts[2][1], pts[2][2], pts[3][1], pts[3][2])
				tot = math.max(1, d1 + d2)
			end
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

function H.farm_tp_waves(creeps, wave_pos, my_team, now)
	local waves, points, enemies = { {}, {}, {} }, {}, {}
	for i = 1, #creeps do
		local c = creeps[i]
		if c and Entity.IsAlive(c) and not Entity.IsDormant(c) and Entity.GetTeamNum(c) ~= my_team then
			local x, y = Entity.GetAbsOriginXYZ(c)
			local p = { x = x, y = y }
			enemies[#enemies + 1] = p
			local st = H.farm_project_lane(x, y, nil, nil, my_team)
			if st and st.gap <= 1450 and H.farm_enemies_near_safe(x, y, 1450, now) == 0 then
				p.lane, p.prog = st.lane, st.prog
				p.gold = H.is_siege_lane_creep(c) and 75 or (H.is_ranged_lane_creep(c) and 55 or 40)
				points[#points + 1] = p
			end
		end
	end
	table.sort(points, function(a, b)
		if a.lane ~= b.lane then return a.lane < b.lane end
		if a.prog ~= b.prog then return a.prog < b.prog end
		if a.x ~= b.x then return a.x < b.x end
		return a.y < b.y
	end)

	local spread = 900
	local first, group
	for i = 1, #points do
		local p = points[i]
		if not first or p.lane ~= first.lane or H.dist2d_xy(first.x, first.y, p.x, p.y) > spread then
			first, group = p, { x = 0, y = 0, gold = 0, members = {} }
			local line = waves[p.lane]
			line[#line + 1] = group
		end
		local count = #group.members + 1
		group.members[count] = p
		group.x = group.x + (p.x - group.x) / count
		group.y = group.y + (p.y - group.y) / count
		group.gold = group.gold + p.gold
	end

	local lgm = _G and _G["LaneGroupsManager"]
	if type(lgm) == "table" then
		local seen = {}
		local lists = { lgm.visible_enemy, lgm.invisible_enemy, lgm.groups_enemy, lgm.w2s_enemy }
		for li = 1, 4 do
			local arr = lists[li]
			if type(arr) == "table" then
				for i = 1, #arr do
					local w = arr[i]
					local wp, id = w and w.position_, w and w.index_
					if wp and (not id or not seen[id]) and not H.farm_is_wave_empty(wp.x, wp.y, now)
						and H.farm_enemies_near_safe(wp.x, wp.y, 1450, now) == 0 then
						local st = H.farm_project_lane(wp.x, wp.y, nil, nil, my_team)
						if st and st.gap <= 1450 then
							if id then seen[id] = true end
							local line = waves[st.lane]
							local gold = (w.get_gold_bounty_cache and w.get_gold_bounty_cache.value) or 160
							local nearest, gap = nil, spread
							for j = 1, #line do
								local d = H.dist2d_xy(wp.x, wp.y, line[j].x, line[j].y)
								if line[j].members and d <= gap then nearest, gap = line[j], d end
							end
							if nearest then
								nearest.gold = math.max(nearest.gold, gold)
							else
								line[#line + 1] = { x = wp.x, y = wp.y, gold = gold }
							end
						end
					end
				end
			end
		end
	end
	if wave_pos then
		local st = H.farm_project_lane(wave_pos.x, wave_pos.y, nil, nil, my_team)
		if st and st.gap <= 1450 and #waves[st.lane] == 0
			and H.farm_enemies_near_safe(wave_pos.x, wave_pos.y, 1450, now) == 0 then
			waves[st.lane][1] = { x = wave_pos.x, y = wave_pos.y, gold = 0 }
		end
	end
	return waves, enemies
end

function H.farm_tp_timing(clone, tp, has_bot)
	local bot2 = has_bot and NPC.GetItem(clone, "item_travel_boots_2", true)
	local channel = bot2 and H.ability_sv(bot2, "tp_channel_time", 2) or H.ability_sv(tp, "tooltip_channel_time", 3)
	local interval = math.max(0.14, NPC.GetSecondsPerAttack(clone, false) or 0.70)
	local windup = math.max(0.06, math.min(interval * 0.65, (NPC.GetAttackAnimPoint(clone) or 0.30) * interval))
	local travel = channel + H.ping_out()
	return channel + (has_bot and 0.2 or 0.5), travel, travel + windup
end

function H.farm_try_tp(me, clone, rem, wave_pos, now)
	if not (ui.farm_tp and ui.farm_tp:Get()) then return false, "disabled" end
	if state.farm.local_combat then return false, "local_combat" end
	if (now - (state.farm.last_tp_at or 0)) < 2.2 then return false, "recent" end
	local min_ttl = ui.farm_tp_min_ttl and ui.farm_tp_min_ttl:Get() or 6
	if rem < min_ttl then return false, "lifetime" end
	if (now - (state.farm.tp_eval_at or -999)) < 0.50 and now >= (state.farm.tp_eval_at or 0) then
		return false
	end
	local tp_it, has_bot = H.find_clone_tp_item(clone)
	if not tp_it then return false, "no_ready_scroll" end
	if ui.farm_tp_bot_only and ui.farm_tp_bot_only:Get() and not has_bot then return false, "travel_required" end
	local via_tp, tp_cost, tp_release = H.farm_tp_timing(clone, tp_it, has_bot)
	if rem <= via_tp + 2.0 then return false, "channel_time" end
	local cpos = H.get_pos(clone)
	if not cpos then return false, "no_pos" end
	if H.count_enemies_near(cpos.x, cpos.y, 1300) > 0 then
		state.farm.tp_unsafe_until = now + 1.5
		return false, "enemy_nearby"
	end
	if now < (state.farm.tp_unsafe_until or 0) then return false, "enemy_recent" end
	state.farm.tp_eval_at = now

	local auto_tp = (not ui.farm_tp_auto) or ui.farm_tp_auto:Get()
	if (not auto_tp)
		and (not (ui.farm_tp_top and ui.farm_tp_top:Get()))
		and (not (ui.farm_tp_mid and ui.farm_tp_mid:Get()))
		and (not (ui.farm_tp_bot and ui.farm_tp_bot:Get()))
	then
		return false, "lanes_off"
	end

	local speed = math.max(1, NPC.GetMoveSpeed(clone) or 320)
	local ms = math.max(260, speed)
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

	local all_lc = NPCs.GetAll(Enum.UnitTypeFlags.TYPE_LANE_CREEP)
	local waves, enemy_creeps_xy = H.farm_tp_waves(all_lc, wave_pos, my_team, now)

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

	local range = H.attack_range(clone)
	local function pair_score(st, x, y, tower)
		local line = waves[st.lane]
		local ahead = st.prog
		local base, gold_weight
		if lmode == 0 then
			base, gold_weight = tier_bonus(st.lane) + ahead * 480, tower and 5.0 or 6.5
		elseif lmode == 1 then
			base, gold_weight = ahead * 3400, 2.5
		elseif lmode == 2 then
			base, gold_weight = (1.0 - ahead) * 2600, 4.5
		else
			base, gold_weight = (1.0 - ahead) * 3600, 3.0
		end
		local same = cl_on_lane == st.lane

		if not tower and #line == 0 and not same and ahead >= 0.45 then return base, math.huge end
		local score, eta
		for i = 1, #line do
			local wave = line[i]
			local dw = H.dist2d_xy(x, y, wave.x, wave.y)
			local direct = H.dist2d_xy(cpos.x, cpos.y, wave.x, wave.y)
			local ok
			if tower then
				ok = wave.gold > 0 and dw <= 2600 and dw + 1400 < direct
				if same and ahead <= cl_site.prog + 0.05 then
					ok = ok and dw <= 1800 and dw + 1600 < direct
				end
			elseif same then
				ok = direct > 1950 and dw + 1400 < direct
				if ahead <= cl_site.prog + 0.08 then ok = ok and dw + 1600 < direct end
			else
				ok = dw <= 3200 and dw + 900 < direct
			end
			if ok then

				local near, walk = dw, direct
				if wave.members then
					near, walk = math.huge, math.huge
					for j = 1, #wave.members do
						local p = wave.members[j]
						near = math.min(near, H.dist2d_xy(x, y, p.x, p.y))
						walk = math.min(walk, H.dist2d_xy(cpos.x, cpos.y, p.x, p.y))
					end
				end
				local approach = math.max(0, near - range) / speed
				local release = tp_release + approach
				if release < rem and tp_cost + approach < math.max(0, walk - range) / speed then
					local sc = base + wave.gold * gold_weight + math.max(0, 3400 - dw) * 0.55
					if not score or sc > score or (sc == score and release < eta) then
						score, eta = sc, release
					end
				end
			end
		end
		return score, eta
	end

	local best_anchor, best_sc, best_lane, best_eta
	local function consider(x, y, lane, score, eta)
		if best_sc then
			if (eta == math.huge) ~= (best_eta == math.huge) then
				if eta == math.huge then return end
			elseif score ~= best_sc then
				if score < best_sc then return end
			elseif eta ~= best_eta then
				if eta > best_eta then return end
			elseif x > best_anchor.x or (x == best_anchor.x and y >= best_anchor.y) then
				return
			end
		end
		best_anchor, best_sc, best_lane, best_eta = H.ground_pos(x, y), score, lane, eta
	end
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
						local d_from_cl = H.dist2d_xy(cpos.x, cpos.y, cx, cy)
						if d_from_cl >= min_tp_d
							and H.farm_enemies_near_safe(cx, cy, 1550, now) == 0
							and not H.farm_near_enemy_tower(cx, cy, 870, my_team, now)
						then
							local sc, eta = pair_score(st, cx, cy, false)
							if sc then
								lane_front[st.lane] = math.max(lane_front[st.lane], st.prog)
								cands[#cands + 1] = {
									c = c, x = cx, y = cy, lane = st.lane, prog = st.prog, hp = hp_pct,
									score = sc, eta = eta,
								}
							end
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
			local sc = rec.score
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
			if mpos then
				local dm = H.dist2d_xy(rec.x, rec.y, mpos.x, mpos.y)
				if dm < 2600 then sc = sc - (2600 - dm) * 0.55 end
			end
			consider(rec.x, rec.y, l, sc, rec.eta)
		end
	end

	if (not best_anchor or best_eta == math.huge) and Towers and type(Towers.GetAll) == "function" then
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
					if st and H.farm_lane_allowed(st.lane) and #waves[st.lane] > 0
						and ((not early_own_lane) or st.lane == early_own_lane)
						and (not (#ally_heroes_xy > 0 and ally_farming_near(tx, ty, 1850)))
					then
						local d_from_cl = H.dist2d_xy(cpos.x, cpos.y, tx, ty)
						if d_from_cl >= min_tp_d + 200 and H.farm_enemies_near_safe(tx, ty, 1550, now) == 0 then
							local sc, eta = pair_score(st, tx, ty, true)
							if sc then consider(tx, ty, st.lane, sc, eta) end
						end
					end
				end
			end
		end
	end

	if best_anchor then
		if H.cast_pos(clone, tp_it, best_anchor, now, "farm_tp", nil, true) then
			state.farm.last_tp_at = now
			state.farm.own_tp = { unit = clone, at = now, expires = now + tp_cost + 0.8 }
			state.farm.camp_approach = nil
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
	if best_anchor then return false, "order_rejected" end
	if early_own_lane then return false, "no_anchor_home_" .. early_own_lane end
	return false, "no_safe_anchor"
end

function H.farm_siege_support(clone, pos, team)
	local allies = NPCs.InRadius(pos, 920, team, Enum.TeamType.TEAM_FRIEND)
	for i = 1, #allies do
		local a = allies[i]
		if a and a ~= clone and Entity.IsAlive(a) and (NPC.IsLaneCreep(a) or NPC.IsIllusion(a)) then return 1 end
	end
	return 0
end

function H.farm_follow_wave(clone, cpos, tower, team, now, d)
	if d < 1450 or d > 3200 then return nil end
	local allies = NPCs.InRadius(tower, 1950, team, Enum.TeamType.TEAM_FRIEND)
	local dx, dy = (tower.x - cpos.x) / d, (tower.y - cpos.y) / d
	local escort, best = nil, 1e9
	for i = 1, #allies do
		local c = allies[i]
		if c and c ~= clone and Entity.IsAlive(c) and not Entity.IsDormant(c) and NPC.IsLaneCreep(c) then
			local p = H.get_pos(c)
			if p and p.x and p.y then
				local dist = H.dist2d(tower, p)
				local side = math.abs((p.x - cpos.x) * dy - (p.y - cpos.y) * dx)
				if dist > 920 and dist < d + 180 and dist < best and side < 700
					and H.farm_enemies_near_safe(p.x, p.y, 1200, now) == 0 then
					escort, best = p, dist
				end
			end
		end
	end
	return escort
end

function H.farm_pick_macro_goal(me, clone, rem, now, skip_tower)
	local fm = state.farm
	local cpos = H.get_pos(clone)
	if not cpos then return nil, nil end
	local ms = math.max(1, NPC.GetMoveSpeed(clone) or 310)
	local my_team = Entity.GetTeamNum(me)
	local auto_lanes = (not ui.farm_tp_auto) or ui.farm_tp_auto:Get()
	local any_lane_allowed = auto_lanes
		or (ui.farm_tp_top and ui.farm_tp_top:Get())
		or (ui.farm_tp_mid and ui.farm_tp_mid:Get())
		or (ui.farm_tp_bot and ui.farm_tp_bot:Get())
	local avoid_tw = (fm.avoid_tw_pos and now < (fm.avoid_tw_until or 0)) and fm.avoid_tw_pos or nil
	local reach = math.max(0, H.attack_range(clone) - 25)
	local function first_hit(d)
		return math.max(0, d - reach) / ms + 0.9
	end
	local cur_site = H.farm_project_lane(cpos.x, cpos.y, fm.lane_lock, nil, my_team)
	local cur_lane = cur_site and cur_site.lane or fm.lane_lock
	local avoid_site = avoid_tw and H.farm_project_lane(avoid_tw.x, avoid_tw.y, cur_lane, nil, my_team) or nil

	local function local_walk(st, distance, fog)
		if not auto_lanes then return true end
		if fog and distance > 2300 then return false end
		if distance <= 2400 then return true end
		return st and st.lane == cur_lane and distance <= 4200
	end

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
					or (dmg_g >= 2200 and H.farm_siege_support(clone, mg, my_team) == 0)
				then
					tw_bad = true
				end
			end
			local w_bad = (mk == "lane") and H.farm_is_wave_empty(mg.x, mg.y, now)
			if (mk ~= "lane" or local_walk(mg_st, dmg_g, false)) and (not tw_bad) and (not route_bad) and (not w_bad) and dmg_g > stop_d and ((dmg_g / ms) + 1.5) < rem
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
	local best_wave_x, best_wave_y = nil, nil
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
								and (is_fog_wave and (d_cl / ms) + 2.0 < rem or not is_fog_wave and first_hit(d_cl) < rem)
								and H.farm_enemies_near_safe(wp.x, wp.y, 1350, now) == 0
							then
								local st = H.farm_project_lane(wp.x, wp.y, cur_lane, nil, my_team)
								if local_walk(st, d_cl, is_fog_wave) and (auto_lanes or (st and H.farm_lane_allowed(st.lane))) and not wave_blocked_by_skip(wp.x, wp.y, st) then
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
										best_wave_x, best_wave_y = wp.x, wp.y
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
						and first_hit(d_cl) < rem
						and H.farm_enemies_near_safe(cx, cy, 1350, now) == 0
					then
						local st = H.farm_project_lane(cx, cy, cur_lane, nil, my_team)
						if local_walk(st, d_cl, false) and (auto_lanes or (st and H.farm_lane_allowed(st.lane))) and not wave_blocked_by_skip(cx, cy, st) then
							local same_l = (st and cur_lane and st.lane == cur_lane) and 750 or 0
							local hyst = (prev_kind == "lane" and prev_goal and H.dist2d_xy(cx, cy, prev_goal.x, prev_goal.y) <= 750) and 600 or 0
							local sc = same_l + hyst - d_cl * 0.45
							if lmode == 1 and st then sc = sc + st.prog * 1200
							elseif lmode == 2 and st then sc = sc + (1.0 - st.prog) * 900
							elseif lmode == 3 and st then sc = sc + (1.0 - st.prog) * 1400 end
							if sc > best_wave_sc then
								best_wave_sc = sc
								best_wave_x, best_wave_y = cx, cy
								best_wave_dist = d_cl
							end
						end
					end
				end
			end
		end
		if best_wave_x then best_wave = H.ground_pos(best_wave_x, best_wave_y) end
	end

	local escort, escort_d = nil, 3200
	local best_tw, best_tw_ent, best_tw_d = nil, nil, 3200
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
					local hull = NPC.GetHullRadius and NPC.GetHullRadius(tw.ent) or 0
					local rem_arr = rem - math.max(0, d - reach - math.max(0, hull - 20)) / ms
					if d < best_tw_d and rem_arr >= 0.9 and H.farm_enemies_near_safe(tw.x, tw.y, 1350, now) == 0 then
						local tw_g = H.ground_pos(tw.x, tw.y)
						local ally_n = H.farm_siege_support(clone, tw_g, my_team)
						if (ally_n > 0 or (d < 2200 and rem_arr > 2.2)) and H.farm_tower_worth_siege(clone, tw.ent, ally_n, false, w_rdy, mt_rdy, rem_arr) then
							best_tw_d = d
							best_tw = tw_g
							best_tw_ent = tw.ent
						elseif ally_n == 0 and not avoid_tw and d < escort_d and lane_of_tw(tw) == cur_lane then
							local lead = H.farm_follow_wave(clone, cpos, tw_g, my_team, now, d)
							if lead then escort, escort_d = lead, d end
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
	local best_camp_x, best_camp_y, best_side_x, best_side_y = nil, nil, nil, nil
	local allow_side = (lane_obj ~= nil)
		and (lane_obj_kind ~= "tower" or lane_obj_d > 1400)
		and (lane_obj_kind ~= "lane" or lane_obj_d > 1100)
	if ui.farm_jungle and ui.farm_jungle:Get() and rem >= 1.0 then
		local allow_anc = (ui.farm_ancients and ui.farm_ancients:Get()) and (NPC.GetCurrentLevel(me) or 1) >= 13
		local seen_camps = {}
		local function eval_camp_cand(cx, cy, vis_bonus)
			local d_cl = H.dist2d_xy(cpos.x, cpos.y, cx, cy)
			if d_cl <= 2400 and ((vis_bonus > 0 and first_hit(d_cl) < rem) or (rem >= 3.8 and (d_cl / ms) + 2.2 < rem))
				and not H.farm_is_empty(cx, cy, now)
				and H.farm_enemies_near_safe(cx, cy, 1250, now) == 0
				and not H.farm_near_enemy_tower(cx, cy, 920, my_team, now)
			then
				local hyst = (prev_kind == "jungle" and prev_goal and H.dist2d_xy(cx, cy, prev_goal.x, prev_goal.y) <= 450) and 600 or 0
				local sc = vis_bonus - d_cl + hyst
				if sc > best_camp_sc then
					best_camp_sc = sc
					best_camp_x, best_camp_y = cx, cy
				end
				if allow_side and d_cl <= 1150 then
					local detour = math.max(0, d_cl + H.dist2d_xy(cx, cy, lane_obj.x, lane_obj.y) - lane_obj_d)
					if detour <= 680 then
						local ssc = vis_bonus - d_cl - detour * 0.65 + hyst
						if ssc > best_side_camp_sc then
							best_side_camp_sc = ssc
							best_side_x, best_side_y = cx, cy
						end
					end
				end
				return true
			end
			return false
		end
		local neuts = NPCs.InRadius(cpos, 2450, my_team, Enum.TeamType.TEAM_ENEMY)
		for i = 1, #neuts do
			local c = neuts[i]
			if c and Entity.IsAlive(c) and not Entity.IsDormant(c) and NPC.IsNeutral(c) and ((not NPC.IsAncient(c)) or allow_anc) then
				local cx, cy = Entity.GetAbsOriginXYZ(c)
				if H.dist2d_xy(cpos.x, cpos.y, cx, cy) <= 2400 then
					local nm = tostring(NPC.GetUnitName(c) or ""):lower()
					if not nm:find("roshan", 1, true) and not nm:find("miniboss", 1, true) then
						if eval_camp_cand(cx, cy, 450) then
							seen_camps[#seen_camps + 1] = { x = cx, y = cy }
						end
					end
				end
			end
		end
		if rem >= 3.8 and Camps and type(Camps.GetAll) == "function" then
			local cmeta = fm.camp_meta
			if not cmeta then
				cmeta = {}
				fm.camp_meta = cmeta
			end
			local all_c = Camps.GetAll()
			for i = 1, #all_c do
				local camp = all_c[i]
				if camp then
					local m = cmeta[camp]
					if not m then
						local cx, cy = H.farm_camp_center(camp)
						m = { cx = cx, cy = cy, is_anc = (Camp.GetType(camp) == 3) }
						cmeta[camp] = m
					end
					local is_clr = (type(Camp.IsKnownClear) == "function") and (Camp.IsKnownClear(camp) == true) or false
					if (not is_clr) and ((not m.is_anc) or allow_anc) and m.cx and m.cy then
						local dup = false
						for si = 1, #seen_camps do
							if H.dist2d_xy(m.cx, m.cy, seen_camps[si].x, seen_camps[si].y) <= 450 then
								dup = true
								break
							end
						end
						if not dup then
							eval_camp_cand(m.cx, m.cy, 0)
						end
					end
				end
			end
		end
		if best_camp_x then best_camp = H.ground_pos(best_camp_x, best_camp_y) end
		if best_side_x then best_side_camp = H.ground_pos(best_side_x, best_side_y) end
	end

	local goal, gkind, lock_dur = nil, nil, 0
	if best_tw and (not best_wave or best_wave_dist > 1400) then
		goal, gkind, lock_dur = best_tw, "tower", 2.4
	elseif best_wave and best_wave_dist <= 1100 then
		goal, gkind, lock_dur = best_wave, "lane", 2.4
	elseif escort and (not best_wave or best_wave_dist > 2100) then
		goal, gkind, lock_dur = H.ground_pos(escort.x, escort.y), "lane_march", 0.35
	elseif best_side_camp then
		goal, gkind, lock_dur = best_side_camp, "jungle", 3.0
	elseif best_wave then
		goal, gkind, lock_dur = best_wave, "lane", 2.4
	elseif best_camp and fwd and H.dist2d(cpos, best_camp) <= 1650 then
		goal, gkind, lock_dur = best_camp, "jungle", 3.2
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
	local rules = H.combat_ui(clone)
	local has_neut_esc = (rules.use_neutrals and rules.use_neutrals:Get()) and (not cl_rooted)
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

function H.farm_blink_target(goal, kind, team, allow_anc, from)
	if kind == "tower" then
		local tower = state.farm.macro_ent
		return tower and Entity.IsAlive(tower) and not Entity.IsDormant(tower)
			and not NPC.HasState(tower, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
			and not NPC.HasModifier(tower, "modifier_backdoor_protection_active")
			and not NPC.HasModifier(tower, "modifier_fountain_glyph")
	end
	if kind ~= "lane" and kind ~= "jungle" then return false end
	local nearby = NPCs.InRadius(goal, 480, team, Enum.TeamType.TEAM_ENEMY)
	local closest
	for i = 1, #nearby do
		local c = nearby[i]
		if c and Entity.IsAlive(c) and not Entity.IsDormant(c) and not NPC.HasState(c, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then
			if kind == "lane" and NPC.IsLaneCreep(c) then return true end
			if kind == "jungle" and NPC.IsNeutral(c) and (allow_anc or not NPC.IsAncient(c)) then
				local name = (NPC.GetUnitName(c) or ""):lower()
				if not name:find("roshan", 1, true) and not name:find("miniboss", 1, true) then
					if not from then return true end
					local pos = H.get_pos(c)
					local d = pos and H.dist2d(from, pos)
					if d and (not closest or d < closest) then closest = d end
				end
			end
		end
	end
	return closest ~= nil, closest
end

function H.farm_route_log(clone, kind, point, blink, now)
	if not ((ui.debug and ui.debug:Get()) or (ui.trace and ui.trace:Get())) then return end
	local fm = state.farm
	local reason = fm.tp_reason or "none"
	local sig = kind .. "/" .. blink .. "/" .. reason
	local prev = fm.last_goal_debug
	if prev and prev.sig == sig and now - prev.at < 2 and H.dist2d_xy(point.x, point.y, prev.x, prev.y) < 450 then return end
	fm.last_goal_debug = { sig = sig, at = now, x = point.x, y = point.y }
	local msg = string.format("goal=%s xy=%.0f,%.0f blink=%s tp=%s", kind, point.x, point.y, blink, reason)
	if ui.trace and ui.trace:Get() then H.trace_decision(clone, "farm_route", nil, "PLAN", msg, now)
	else H.log_dbg("AutoFarm: " .. msg) end
end

function H.farm_group_neutrals(cpos, pack, focus)
	local anchor, best = nil, 1e9
	for i = 1, #pack do
		local pp = H.get_pos(pack[i])
		if pp then
			local d = H.dist2d(cpos, pp)
			if pack[i] == focus and (d < 880 or state.farm.pair_plan or state.farm.camp_approach) then anchor = pp break end
			if d < best then anchor, best = pp, d end
		end
	end
	if not anchor then return pack end
	local near = {}
	for i = 1, #pack do
		local pp = H.get_pos(pack[i])
		if pp and H.dist2d(anchor, pp) <= 540 then near[#near + 1] = pack[i] end
	end
	return near
end

function H.farm_pair_event(clone, now, status, reason, target)
	if not ((ui.debug and ui.debug:Get()) or (ui.trace and ui.trace:Get())) then return end
	local fm = state.farm
	if status == "SKIP" and now - (fm.pair_log_at or -99) < (fm.pair_message == reason and 3 or 0.6) then return end
	fm.pair_message, fm.pair_log_at = reason, now
	if ui.trace and ui.trace:Get() then H.trace_decision(clone, "farm_pair", target, status, reason, now)
	else H.log_dbg("AutoFarm: farm_pair " .. status .. " " .. reason) end
end

function H.farm_pair_groups(cpos, team, near, reach, now, plan)
	local first_pos = H.get_pos(near[1])
	if not first_pos then return nil, "no_position" end
	local camps = Camps.InRadius(cpos, 2450)
	if not camps or #camps < 2 then return nil, "no_pair" end
	local home, best = nil, 475
	local centers = {}
	for i = 1, #camps do
		local x, y = H.farm_camp_center(camps[i])
		if x and y then
			local p = H.ground_pos(x, y)
			local d = H.dist2d(first_pos, p)
			if d < best then home, best = i, d end
			centers[i] = p
		end
	end
	if not home or Camp.GetType(camps[home]) == 3 then return nil, "first_camp" end
	local a = centers[home]
	local chosen, probe, score, probe_score = nil, nil, 1e9, 1e9
	for i = 1, #camps do
		local b = centers[i]
		if i ~= home and b and Camp.GetType(camps[i]) ~= 3 and (not plan or H.dist2d(plan.far, b) < 280) then
			local gap = H.dist2d(a, b)
			if gap >= 700 and gap <= reach * 2 + 580
				and not H.farm_near_enemy_tower(b.x, b.y, 1000, team, now)
				and H.farm_enemies_near_safe(b.x, b.y, 1300, now) == 0 then
				local dist = H.dist2d(cpos, b)
				local weight = dist + gap * 0.5
				if FogOfWar.IsPointVisible(b) then
					if weight < score then
						local grp = {}
						local units = NPCs.InRadius(b, math.min(460, gap * 0.45), team, Enum.TeamType.TEAM_ENEMY)
						for j = 1, #units do
							local c = units[j]
							if c and Entity.IsAlive(c) and not Entity.IsDormant(c) and NPC.IsNeutral(c)
								and not NPC.IsAncient(c) and not NPC.HasState(c, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE) then
								local p = H.get_pos(c)
								if p and H.dist2d(p, b) < H.dist2d(p, a) then grp[#grp + 1] = c end
							end
						end
						if #grp >= 2 then
							chosen, score = { pos = b, units = grp }, weight
						end
					end
				elseif weight < probe_score and (not plan or plan.scout) and not H.farm_is_empty(b.x, b.y, now) then
					probe, probe_score = { pos = b }, weight
				end
			end
		end
	end
	return chosen or probe, "no_visible_pair"
end

function H.farm_pair_spot(cpos, a, b, reach, team, now)
	local gap = H.dist2d(a, b)
	if gap < 650 or gap > reach * 2 + 640 then return nil end
	local dx, dy = (b.x - a.x) / gap, (b.y - a.y) / gap
	local along = math.min(gap * 0.5, reach - 65)
	local alternate
	for _,off in ipairs({0, 100, -100, 185, -185}) do
		local point = H.ground_pos(a.x + dx * along - dy * off, a.y + dy * along + dx * off)
		local step = H.dist2d(cpos, point)
		if step <= 1200 and H.is_walkable(point.x, point.y) and not H.farm_near_enemy_tower(point.x, point.y, 1200, team, now)
			and H.farm_enemies_near_safe(point.x, point.y, 1300, now) == 0 then
			local clear = step <= 90 or (type(GridNav.IsTraversableFromTo) == "function" and GridNav.IsTraversableFromTo(cpos, point, false))
			if not clear and type(GridNav.IsTraversableFromTo) ~= "function" then
				clear = true
				for i = 1, 4 do
					if not H.is_walkable(cpos.x + (point.x - cpos.x) * i / 5, cpos.y + (point.y - cpos.y) * i / 5) then clear = false break end
				end
			end
			if clear then return point, step end
			if not alternate then alternate = point end
		end
	end
	if not alternate or type(GridNav.BuildPath) ~= "function" then return nil end
	local direct = H.dist2d(cpos, alternate)
	local limit = math.min(1200, direct + 180, direct * 1.35)
	local path = GridNav.BuildPath(cpos, alternate, false)
	if not path or #path == 0 then return nil end
	local dist, prev = 0, cpos
	for i = 1, #path do
		local p = path[i]
		dist = dist + H.dist2d(prev, p)
		if dist > limit or H.farm_near_enemy_tower(p.x, p.y, 1000, team, now)
			or H.farm_enemies_near_safe(p.x, p.y, 1200, now) > 0 then return nil end
		prev = p
	end
	if H.dist2d(prev, alternate) > 90 then return nil end
	dist = dist + H.dist2d(prev, alternate)
	if dist <= limit then return alternate, dist end
end

function H.farm_pull_second(clone, cpos, team, now, rem, reach, dmg, near)
	local fm = state.farm
	local plan = fm.pair_plan
	if fm.pair_done or (not plan and (fm.pair_check_at or 0) > now) then return false end
	local function reject(reason)
		H.farm_pair_event(clone, now, "SKIP", reason)
		fm.pair_check_at = now + 0.3
		return false
	end
	if #near < 2 or rem < 8 then return reject("lifetime_or_count") end
	if not ui.farm_usage:Get("arc_warden_spark_wraith") then return reject("spark_disabled") end
	if dmg < 180 or (NPC.GetCurrentLevel(clone) or 0) < 18 then return reject("level_or_damage") end
	if not Camps or type(Camps.InRadius) ~= "function" or not Camp or type(Camp.GetType) ~= "function"
		or not FogOfWar or type(FogOfWar.IsPointVisible) ~= "function" or not GridNav or type(GridNav.IsTraversable) ~= "function"
		then return reject("missing_data") end
	if NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_DISARMED)
		or NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_ROOTED) then return reject("disabled") end
	if plan and (now < plan.at or now > plan.deadline) then return reject("approach_timeout") end
	if plan and H.dist2d(cpos, plan.mid) > 120 then
		if now < (fm.pair_recheck_at or 0) and now >= (fm.pair_recheck_at or 0) - 0.50 then
			if H.is_winding_up(clone, now) then return true end
			H.move_unit(clone, plan.mid, now, false, 0.25)
			return true
		end
		fm.pair_recheck_at = now + 0.15
	end
	local hp, max_hp = Entity.GetHealth(clone) or 0, Entity.GetMaxHealth(clone) or 0
	local spa = NPC.GetSecondsPerAttack(clone, false) or 0
	if max_hp <= 0 or hp < 0.72 * max_hp or spa < 0.1 or spa > 0.55 then
		return reject(string.format("health_or_speed hp=%.0f spa=%.2f", hp, spa))
	end
	local sp = NPC.GetAbility(clone, "arc_warden_spark_wraith")
	if not H.is_ability_ready(clone, sp, now) then return reject("spark_not_ready") end
	local geared = false
	for i = 0, 5 do
		local it = NPC.GetItemByIndex(clone, i)
		local id = it and Ability.GetName(it)
		if id == "item_mjollnir" or id == "item_maelstrom" then geared = true break end
	end
	if not geared then return reject("equipment") end
	local candidate, why = H.farm_pair_groups(cpos, team, near, reach, now, plan)
	if not candidate then return reject(why) end
	local far = candidate.units
	local scout = not far
	local function center(group, pulling)
		local sx, sy = 0, 0
		for i = 1, #group do
			local c = group[i]
			local pos = H.get_pos(c)
			if not pos or NPC.IsAncient(c) or (pulling and (NPC.IsRunning(c) or NPC.IsAttacking(c)))
				or NPC.HasState(c, Enum.ModifierState.MODIFIER_STATE_ATTACK_IMMUNE)
				or not FogOfWar.IsPointVisible(pos) then return nil end
			sx, sy = sx + pos.x, sy + pos.y
		end
		local point = H.ground_pos(sx / #group, sy / #group)
		for i = 1, #group do
			if H.dist2d(point, H.get_pos(group[i])) > 340 then return nil end
		end
		return point
	end
	local a = center(near, false)
	local b = scout and candidate.pos or center(far, true)
	if not a or not b then return reject("spread_or_moving") end
	if H.farm_enemies_near_safe(cpos.x, cpos.y, 1500, now) > 0 then return reject("danger") end
	local mid, step = H.farm_pair_spot(cpos, a, b, reach, team, now)
	if not mid or (plan and H.dist2d(mid, plan.mid) > 225) then return reject("no_safe_position") end
	local speed = NPC.GetMoveSpeed(clone) or 0
	if speed <= 0 or H.dist2d(mid, b) + 90 > H.ability_range(clone, sp, 2000) then return reject("range") end
	local cast = math.max(0, Ability.GetCastPoint(sp) or 0.3)
	local delay = H.ability_sv(sp, "base_activation_delay", 1.5) + 340 / math.max(1, H.ability_sv(sp, "wraith_speed_base", 550))
	local opener = nil
	local incoming, nearest, first_time, second_time = 0, 1e9, 0, 0
	for _, group in ipairs({near, far}) do
		for i = 1, #group do
			local c = group[i]
			local pos = H.get_pos(c)
			if group == near then
				local dist = H.dist2d(cpos, pos)
				if dist < nearest then nearest, opener = dist, c end
			end
			local mult = NPC.GetArmorDamageMultiplier(c) or 0
			local life = Entity.GetHealth(c) or 0
			local enemy_spa = NPC.GetSecondsPerAttack(c, false) or 0
			local enemy_hit = NPC.GetTrueDamage(c) or 0
			if mult <= 0 or life <= 0 or enemy_spa <= 0 or enemy_hit <= 0 then return reject("unknown_stats") end
			if H.farm_enemies_near_safe(pos.x, pos.y, 1300, now) > 0
				or H.farm_near_enemy_tower(pos.x, pos.y, 920, team, now) then return reject("unsafe_camp") end
			local swings = math.ceil(life / (dmg * math.min(1, mult) * 0.80))
			local time = swings * (spa + 0.035) + 0.12
			if group == near then first_time = first_time + time else second_time = second_time + time end
			incoming = incoming + enemy_hit / enemy_spa
		end
	end
	local approach = step / speed
	local extra = math.max(0, H.dist2d(mid, b) - reach + 65) / speed
	local fight = cast + math.max(first_time, delay) + second_time + extra + reach / 900 + 2.5
	local need = approach + fight
	if scout then
		local detour = step - math.max(0, H.dist2d(cpos, a) - reach + 65)
		if step <= 100 or detour > 550 or need + 7 > rem then return reject("fog") end
	elseif need > rem then
		return reject(string.format("time need=%.1f rem=%.1f", need, rem))
	end
	if incoming * (NPC.GetArmorDamageMultiplier(clone) or 1) * fight > hp * 0.8 then return reject("incoming_damage") end
	if not plan then
		plan = { at = now, focus = near[1], mid = mid, far = candidate.pos, scout = scout, deadline = now + math.max(1.5, approach + 1.0) }
		fm.pair_plan = plan
		H.farm_pair_event(clone, now, "PLAN", string.format("step=%.0f far=%.0f,%.0f scout=%s", step, b.x, b.y, tostring(scout)), near[1])
	elseif not scout then
		plan.scout = false
	end
	if H.is_winding_up(clone, now) then return true end
	if step > 90 or (nearest > reach and step > 30) then
		plan.fails = 0
		H.move_unit(clone, mid, now, false, 0.25)
		return true
	end
	if scout or nearest > reach then return reject("no_pull_angle") end
	if H.cast_pos(clone, sp, b, now, "farm_pair", far[1]) then
		fm.pair_done, fm.pair_plan, fm.locked_creep = true, nil, opener
		fm.pair_attack_until = now + cast + 0.9
		H.farm_pair_event(clone, now, "CAST", string.format("near=%d far=%d need=%.1f rem=%.1f xy=%.0f,%.0f", #near, #far, need, rem, b.x, b.y), far[1])
		return true
	end
	if not H.can_order or H.can_order(clone, now, false) then
		plan.fails = (plan.fails or 0) + 1
		if plan.fails >= 3 then
			fm.pair_plan = nil
			return reject("order_failed")
		end
	end
	return true
end

function H.farm_transfer_aggro(clone, cpos, team, now)
	local fm = state.farm
	local towers = Towers.InRadius(cpos, 960, team, Enum.TeamType.TEAM_ENEMY)
	local tower, possible, best_d = nil, nil, 1e9
	local dp = _G and _G["LIB_DAMAGE_PREDICTION"]
	local incoming = type(dp) == "table" and type(dp.attacked_by_tower) == "table" and dp.attacked_by_tower[clone]
	for i = 1, #towers do
		local tw = towers[i]
		if tw and Entity.IsAlive(tw) then
			local target = Tower.GetAttackTarget(tw)
			if target == clone then
				tower = tw
			elseif target and tw == fm.deaggro_pending then
				if now - fm.deaggro_at <= 1.15 then H.trace_decision(clone, "farm_deaggro", tw, "SEEN", "target_changed", now) end
				fm.deaggro_pending = nil
			elseif not target and incoming then
				local pos = H.get_pos(tw)
				local d = pos and H.dist2d(cpos, pos) or 1e9
				if d < best_d then possible, best_d = tw, d end
			end
		end
	end
	tower = tower or possible
	if not tower then return false end
	if fm.deaggro_tower == tower then
		local dt = now - fm.deaggro_at
		if dt >= 0 and dt < 0.18 and fm.deaggro_pending then return true, tower end
		if dt >= 0 and dt < 1.15 then return false, tower end
	end
	local tp = H.get_pos(tower)
	if not tp then return false, tower end
	local radius = NPC.GetAttackRange(tower) or 0
	if radius <= 0 then radius = 700 end
	local allies = NPCs.InRadius(tp, radius, team, Enum.TeamType.TEAM_FRIEND)
	local bait, score = nil, 1e9
	for i = 1, #allies do
		local a = allies[i]
		if a and a ~= clone and Entity.IsAlive(a) and not Entity.IsDormant(a)
			and (NPC.IsLaneCreep(a) or NPC.IsIllusion(a))
			and not NPC.HasState(a, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
			and (Entity.GetHealth(a) or 0) > (Entity.GetMaxHealth(a) or 1) * 0.50 then
			local ap = H.get_pos(a)
			local d = ap and H.dist2d(tp, ap) or 1e9
			local cost = d + (NPC.IsLaneCreep(a) and 0 or radius)
			if d <= radius and cost < score then bait, score = a, cost end
		end
	end
	if bait and H.attack_unit(clone, bait, now, true) then
		fm.deaggro_at, fm.deaggro_tower, fm.deaggro_pending = now, tower, tower
		H.trace_decision(clone, "farm_deaggro", tower, "ORDER", NPC.IsLaneCreep(bait) and "creep_aclick" or "illusion_aclick", now)
		return true, tower
	end
	return false, tower
end


function H.farm_lane_enabled(pos, team)
	if not pos then return false end
	if not ui.farm_tp_auto or ui.farm_tp_auto:Get() then return true end
	local st = H.farm_project_lane(pos.x, pos.y, nil, nil, team)
	return st and H.farm_lane_allowed(st.lane)
end

function H.farm_wave_before_camp(clone, cpos, team, now, rem, reach, local_wave)
	local fm = state.farm
	local ms = math.max(1, NPC.GetMoveSpeed(clone) or 0)
	local creeps = local_wave or NPCs.InRadius(cpos, 2100, team, Enum.TeamType.TEAM_ENEMY)
	local wave, nearest, best = {}, nil, 2101
	for i = 1, #creeps do
		local c = creeps[i]
		if local_wave or (c and Entity.IsAlive(c) and not Entity.IsDormant(c) and NPC.IsLaneCreep(c)
			and not NPC.HasState(c, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)) then
			local p = H.get_pos(c)
			local d = p and H.dist2d(cpos, p) or 1e9
			if (local_wave or (d > 1380 and d < best and H.farm_lane_enabled(p, team)))
				and (d <= reach or (math.max(0, d - reach + 65) / ms + 0.9 < rem
				and H.farm_enemies_near_safe(p.x, p.y, 1350, now) == 0
				and not H.farm_near_enemy_tower(p.x, p.y, 900, team, now)
				and not (fm.avoid_tw_pos and now < (fm.avoid_tw_until or 0) and H.dist2d(p, fm.avoid_tw_pos) <= 1050))) then
				if local_wave then wave[#wave + 1] = c end
				if d < best then nearest, best = p, d end
			end
		end
	end
	return nearest, wave
end

function H.farm_pack_log(clone, now, cpos, kind, pack, wave, neuts, rem)
	if not ((ui.debug and ui.debug:Get()) or (ui.trace and ui.trace:Get())) then return end
	local fm = state.farm
	if fm.last_pack_kind == kind and now - (fm.last_pack_time or -99) < 3 then return end
	fm.last_pack_kind, fm.last_pack_time = kind, now
	local function closest(list)
		local d = 1e9
		for i = 1, #list do
			local p = H.get_pos(list[i])
			if p then d = math.min(d, H.dist2d(cpos, p)) end
		end
		return d < 1e9 and d or -1
	end
	local msg = string.format("pick=%s from=%.0f,%.0f lane=%.0f camp=%.0f rem=%.1f", kind, cpos.x, cpos.y, closest(wave), closest(neuts), rem)
	if ui.trace and ui.trace:Get() then H.trace_decision(clone, "farm_pack", pack[1], "PLAN", msg, now)
	else H.log_dbg("AutoFarm: " .. msg) end
end

function H.farm_recall_range(clone, dist, e, now)
	now = now or (GameRules and GameRules.GetGameTime and GameRules.GetGameTime() or 0)
	local function ab_after_stop(ab)
		return ab and Ability.GetLevel(ab) > 0 and (Ability.GetCooldown(ab) or 0) <= 0
			and (NPC.GetMana(clone) or 0) >= (Ability.GetManaCost(ab) or 0)
	end
	local function it_after_stop(it)
		return it and (not Item or type(Item.IsItemEnabled) ~= "function" or Item.IsItemEnabled(it))
			and (Ability.GetCooldown(it) or 0) <= 0
			and (NPC.GetMana(clone) or 0) >= (Ability.GetManaCost(it) or 0)
	end
	local disarmed = Enum.ModifierState and Enum.ModifierState.MODIFIER_STATE_DISARMED and NPC.HasState and NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_DISARMED)
	if not e.ethereal and dist <= H.attack_range(clone) and not disarmed
		and not (e.blade_mail and H.bm_blocks_attack and H.bm_blocks_attack(clone, e, now)) then
		return true, "attack"
	end
	local rules = H.combat_ui(clone)
	local bkb_on = ui.respect_bkb and ui.respect_bkb:Get() and (e.magic_immune or e.debuff_immune)
	local silenced = Enum.ModifierState and Enum.ModifierState.MODIFIER_STATE_SILENCED and NPC.HasState and NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_SILENCED)
	if not silenced then
		local q_on = (rules.abilities_main and rules.abilities_main:Get("arc_warden_flux"))
			or (e.linken and rules.linken_pop and rules.linken_pop:Get("arc_warden_flux"))
		local q = q_on and NPC.GetAbility and NPC.GetAbility(clone, "arc_warden_flux")
		if ab_after_stop(q) and dist <= H.flux_range(clone, q) then
			local ok, why = H.flux_target_ok(clone, q, e, now, true)
			if ok then return true, why end
		end
		local sp = rules.abilities_main and rules.abilities_main:Get("arc_warden_spark_wraith")
			and NPC.GetAbility and NPC.GetAbility(clone, "arc_warden_spark_wraith")
		if ab_after_stop(sp) and dist <= H.ability_range(clone, sp, 2000) then
			local bkb_ok = (not bkb_on) or ((e.bkb_rem or 0) > 0.05 and (e.bkb_rem or 0) <= 2.15)
			local bm_ok = not (e.blade_mail and ui.respect_bm and ui.respect_bm:Get()
				and H.bm_safe_to_burst and not H.bm_safe_to_burst(clone, e, H.spark_damage(clone, sp, nil), "magic", now, H.spark_damage(clone, sp, e.ent)))
			if bkb_ok and bm_ok then
				return true, "spark"
			end
		end
	end
	local muted = Enum.ModifierState and Enum.ModifierState.MODIFIER_STATE_MUTED and NPC.HasState and NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_MUTED)
	if NPC and type(NPC.GetItem) == "function" and not muted then
		local guarded = ui.respect_lotus and ui.respect_lotus:Get() and (e.counterspell or e.lotus)
		if e.linken and not (guarded and e.counterspell and (not rules.guard_counter or rules.guard_counter:Get())) then
			if not (guarded and e.lotus) and (not bkb_on) and rules.use_neutrals and rules.use_neutrals:Get() then
				local poppers = K and K.LINKEN_POPPERS or {}
				for i = 1, #poppers do
					local pnm = poppers[i][1]
					if not (pnm == "item_psychic_headband" and e.allied_big_cc) then
						local pit = NPC.GetItem(clone, pnm, true)
						if it_after_stop(pit) and dist <= H.ability_range(clone, pit, poppers[i][2]) then
							return true, "linken:" .. pnm
						end
					end
				end
			end
			local list = rules.linken_pop and rules.linken_pop.ListEnabled and rules.linken_pop:ListEnabled() or {}
			for i = 1, #list do
				local nm = list[i]
				if nm ~= "arc_warden_flux" then
					local pierces = (nm == "item_nullifier")
					local disrupts_cc = (nm == "item_cyclone" or nm == "item_wind_waker" or nm == "item_force_staff" or nm == "item_hurricane_pike")
					local manual = nm == "item_bloodthorn" and rules.bt_hex_mode and rules.bt_hex_mode:Get() == 5
					if not manual and (not bkb_on or pierces) and not (e.allied_big_cc and disrupts_cc)
						and (not guarded or H.can_target_spell(e, true, true, false, clone, nil, now, nil, nm)) then
						local it = H.find_item(clone, nm)
						local cr = H.ability_range(clone, it, 800)
						if nm == "item_hurricane_pike" then
							cr = H.ability_sv(it, "cast_range_enemy", 425) + ((NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(clone)) or 0)
						elseif nm == "item_force_staff" then
							cr = H.ability_sv(it, "enemy_cast_range", 850) + ((NPC.GetCastRangeBonus and NPC.GetCastRangeBonus(clone)) or 0)
						end
						if it_after_stop(it) and dist <= cr then
							return true, "linken:" .. nm
						end
					end
				end
			end
		end
		if rules.use_items then
			local specs = K and K.FARM_RECALL_ITEMS or {}
			local extend_bt = rules.bt_extend_sil == nil or rules.bt_extend_sil:Get()
			for i = 1, #specs do
				local s = specs[i]
				local nm, fb, pierces, single, burst = s[1], s[2], s[3], s[4], s[5]
				if rules.use_items:Get(nm) and not (nm == "item_bloodthorn" and rules.bt_hex_mode and rules.bt_hex_mode:Get() == 5)
					and not (nm == "item_bloodthorn" and (not extend_bt) and (e.item_sil_rem or 0) > 0)
					and not (single and e.linken)
					and not (nm == "item_nullifier" and NPC.HasModifier and NPC.HasModifier(e.ent, "modifier_item_nullifier_mute"))
					and not ((nm == "item_diffusal_blade" or nm == "item_disperser") and NPC.HasModifier and NPC.HasModifier(e.ent, "modifier_item_diffusal_blade_slow"))
					and not (nm == "item_ethereal_blade" and e.has_eblade)
					and not (nm == "item_harpoon" and (e.allied_big_cc or dist < (rules.harpoon_min and rules.harpoon_min:Get() or 0))) then
					local it = H.find_item(clone, nm)
					if it_after_stop(it) then
						local cr
						if nm == "item_gungir" then
							cr = H.ability_range(clone, it, fb) + H.ability_sv(it, "radius", 375) + H.unit_aoe_bonus(clone)
						elseif nm == "item_shivas_guard" then
							cr = H.ability_sv(it, "blast_radius", fb) + H.unit_aoe_bonus(clone)
						else
							cr = H.ability_range(clone, it, fb)
						end
						if dist <= cr then
							local exp_d, eff_d
							if burst then
								local m_mult = (NPC.GetMagicalArmorDamageMultiplier and NPC.GetMagicalArmorDamageMultiplier(e.ent)) or 0.75
								if nm == "item_ethereal_blade" and Hero and Hero.GetStrengthTotal then
									local stats = (Hero.GetStrengthTotal(clone) or 0) + (Hero.GetAgilityTotal(clone) or 0) + (Hero.GetIntellectTotal(clone) or 0)
									exp_d = (H.ability_sv(it, "blast_damage_base", 50) + stats * H.ability_sv(it, "blast_stat_multiplier", 1)) * H.unit_spell_amp(clone)
								elseif nm == "item_dagon_5" then
									exp_d = H.ability_sv(it, "damage", 400) * H.unit_spell_amp(clone)
								elseif nm == "item_shivas_guard" then
									exp_d = H.ability_sv(it, "blast_damage", 225) * H.unit_spell_amp(clone)
								end
								eff_d = exp_d and (exp_d * m_mult) or nil
							end
							if H.can_target_spell(e, pierces, single, burst, clone, exp_d, now, eff_d, single and nm or nil) then
								return true, "item:" .. nm
							end
						end
					end
				end
			end
		end
	end
	return false, "no_action"
end

function H.farm_combat_priority(me, clone, now, tick, combo, main_key, clone_key)
	local fm = state.farm
	local tp = fm.own_tp
	fm.local_combat = nil
	if tp and (tp.unit ~= clone or now > tp.expires or now < tp.at or now < (state.clone_manual_until or 0)) then
		fm.own_tp, tp = nil, nil
	end
	local channel = tp and NPC.HasModifier(clone, "modifier_teleporting")
	if tp and not channel and (tp.seen or now - tp.at > 0.70) then
		fm.own_tp, tp = nil, nil
	elseif channel then
		tp.seen = true
	end
	if now < (state.clone_manual_until or 0) then return end
	local used = state.clone_in_main_combo or state.visual_clone or (state.clone_handled_tick == (tick or -1))
	local engaged = combo and (main_key or clone_key or state.visual_clone_key or state.capture or state.clone_switch)
	local target = engaged and state.visual_target
	local e = target and state.enemies[Entity.GetIndex(target)]
	local cp = engaged and H.get_pos(clone)
	local mp = cp and H.get_pos(me)
	local close = cp and mp and H.dist2d_xy(cp.x, cp.y, mp.x, mp.y) <= 2200
	local dist = cp and e and e.ent == target and e.visible and not e.dormant and not e.invuln
		and not e.is_summon and H.dist2d_xy(cp.x, cp.y, e.x, e.y)
	local recall, recall_why = false, nil
	if channel and dist then
		recall, recall_why = H.farm_recall_range(clone, dist, e, now)
	end
	local seeking = engaged and not target and (close or clone_key)
	fm.local_combat = engaged and close or nil
	if used or recall or seeking then
		fm.idle_since = now
		fm.fight_until = now + 1.25
		fm.camp_approach = nil
	end
	if engaged and not used and state.clone_mode_str == "COMBO" then
		state.clone_mode_str = "IDLE"
	end
	if ui.trace and ui.trace:Get() then
		local mode = not engaged and "none" or (state.visual_clone_key or clone_key) and "clone" or state.capture and "capture" or "main"
		local hold = now < (fm.fight_until or 0)
		local path = mode .. (hold and "_hold" or "_free") .. (channel and "_tp" or "")
		if path ~= (fm.combo_path or "none_free") then
			fm.combo_path = path
			H.trace_decision(clone, "farm_priority", target, hold and "HOLD" or "RELEASE", path, now)
		end
		if channel and dist and not recall then
			H.trace_decision(clone, "farm_tp_keep", target, "SKIP", string.format("dist=%.0f why=%s", dist, recall_why or "no_action"), now)
		end
	end
	if not recall or (tp.stop_at and (now - tp.stop_at < 0.35 or tp.retried)) then return end
	local pl = Players.GetLocal()
	if not pl then return end
	tp.retried, tp.stop_at = tp.stop_at ~= nil, now
	Player.PrepareUnitOrders(pl, Enum.UnitOrder.DOTA_UNIT_ORDER_STOP, nil, Vector(0, 0, 0), nil,
		Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY, clone, false, false, false,
		ui.fast_orders and ui.fast_orders:Get() == true, "arc_pro", false)
	H.trace_decision(clone, "farm_tp_cancel", target, "ORDER", string.format("combo=%s dist=%.0f age=%.2f why=%s", state.visual_clone_key and "clone" or "main", dist, now - tp.at, recall_why or "ok"), now)
end

function H.tick_clone_farm(me, clone, now)
	if not clone or not Entity.IsAlive(clone) then return false end
	if now < (state.farm.fight_until or 0) then return true end
	if state.farm.own_tp and state.farm.own_tp.unit == clone and now - state.farm.own_tp.at <= 0.70 then
		state.clone_mode_str = "SPLIT"
		return true
	end
	H.prune_farm_caches(now)
	if NPC.HasModifier(clone, "modifier_teleporting") then
		state.clone_mode_str = "SPLIT"
		return true
	end
	if H.is_unit_channelling(clone) then return true end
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

	state.clone_mode_str = "IDLE"
	local cl_invis = H.has_invis_or_fade(clone, now, true)
	local w_ab = NPC.GetAbility(clone, "arc_warden_magnetic_field")
	local w_ready = ui.farm_usage:Get("arc_warden_magnetic_field") and H.is_ability_ready(clone, w_ab, now)

	local has_field_buff = H.unit_has_field_buff(clone)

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
				if H.farm_lane_enabled(H.get_pos(c), my_team) then lane_creeps[#lane_creeps + 1] = c end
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
	local pack, approach_wave = {}, nil
	if not cl_invis and not prioritize_bldg then
		if #neut_creeps > 0 and not open_bldg_siege then
			if #lane_creeps > 0 then
				local _, safe = H.farm_wave_before_camp(clone, cpos, my_team, now, rem, atk_r, lane_creeps)
				pack = #safe > 0 and safe or neut_creeps
			elseif not open_bldg_tp then
				approach_wave = H.farm_wave_before_camp(clone, cpos, my_team, now, rem, atk_r)
				if not approach_wave then pack = neut_creeps end
			else
				pack = neut_creeps
			end
		elseif #lane_creeps > 0 then
			pack = lane_creeps
		end
	end
	local approach = state.farm.camp_approach
	if approach then
		local d = H.dist2d(cpos, approach.pos)
		local follow = not cl_invis and not open_bldg_tp and not approach_wave and ui.farm_jungle:Get()
			and (#pack == 0 or pack == neut_creeps) and now - approach.at <= 1.35 and d > atk_r + 5
			and (d - atk_r) / math.max(1, NPC.GetMoveSpeed(clone) or 310) + 0.6 < rem
		if not follow then
			state.farm.camp_approach = nil
		else
			local visible, closer = false, false
			for i = 1, #neut_creeps do
				local np = H.get_pos(neut_creeps[i])
				if np and H.dist2d(np, approach.pos) <= 540 then visible = true end
				if np and H.dist2d(np, cpos) <= atk_r + 5 then closer = true end
			end
			if closer then
				state.farm.camp_approach = nil
			elseif not visible then
				local seen_empty = d <= 1380 and FogOfWar and FogOfWar.IsPointVisible and FogOfWar.IsPointVisible(approach.pos)
				if not seen_empty and H.farm_enemies_near_safe(approach.pos.x, approach.pos.y, 1250, now) == 0
					and not H.farm_near_enemy_tower(approach.pos.x, approach.pos.y, 920, my_team, now) then
					state.clone_mode_str = "AUTO FARM"
					local dest = H.farm_standoff_pos(cpos, approach.pos, math.max(220, atk_r - 85))
					H.move_unit(clone, dest or approach.pos, now, false, 0.24)
					H.farm_route_log(clone, "jungle", approach.pos, "last_seen", now)
					return true
				end
				state.farm.camp_approach = nil
			end
		end
	end
	if state.farm.pair_plan and (pack ~= neut_creeps or #pack < 2) then
		state.farm.pair_plan, state.farm.pair_done = nil, true
		H.farm_pair_event(clone, now, "SKIP", "target_changed")
	end
	if #pack > 0 then
		state.clone_mode_str = pack == neut_creeps and "AUTO FARM" or "SPLIT"
		H.farm_pack_log(clone, now, cpos, pack == neut_creeps and "camp" or "wave", pack, lane_creeps, neut_creeps, rem)
	elseif not cl_invis and open_bldg_siege then
		state.clone_mode_str = bldg_nm:find("tower", 1, true) and "PUSH" or "SPLIT"
	end
	if not cl_invis and ui.farm_tower_deaggro and ui.farm_tower_deaggro:Get() then
		local busy, aggr = H.farm_transfer_aggro(clone, cpos, my_team, now)
		if aggr and state.clone_mode_str == "IDLE" then state.clone_mode_str = "RETREAT" end
		if busy then return true end
		if aggr and not has_field_buff and w_ready then
			local fpos = H.farm_solve_field_pos(me, clone, w_ab, my_team, now, H.get_pos(aggr))
			if fpos and H.cast_pos(clone, w_ab, fpos, now, "farm_tw_def_w", nil) then return true end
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
	local rules = H.combat_ui(clone)
	if #pack > 0 then
		local is_jungle_pack = (#neut_creeps > 0 and pack == neut_creeps)
		if is_jungle_pack and #pack > 1 then
			local focus = state.farm.pair_plan or state.farm.camp_approach
			pack = H.farm_group_neutrals(cpos, pack, focus and focus.focus or state.farm.locked_creep)
			if not open_bldg_tp and not has_field_buff and #lane_creeps == 0 then
				if H.farm_pull_second(clone, cpos, my_team, now, rem, atk_r, atk_dmg_base, pack) then return true end
			elseif not state.farm.pair_done then
				H.farm_pair_event(clone, now, "SKIP", open_bldg_tp and "tower" or has_field_buff and "active_field" or "lane")
			end
		end
		if state.farm.pair_plan then
			state.farm.pair_done, state.farm.pair_plan = true, nil
		end
		if is_jungle_pack and (state.farm.pair_attack_until or 0) > now then
			local opener = state.farm.locked_creep
			for i = 1, #pack do
				if pack[i] == opener and H.dist2d(cpos, H.get_pos(opener)) <= atk_r + 5 then
					if H.is_winding_up(clone, now) or H.attack_unit(clone, opener, now) then
						state.farm.pair_attack_until = nil
					end
					return true
				end
			end
			state.farm.pair_attack_until = nil
		end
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
			and (((not is_jungle_pack) and #pack >= 3 and rem >= 3.5)
				or (is_jungle_pack and #pack >= 2 and in_r_hp >= 1100 and rem >= 4.5))
		then
			local mt = NPC.GetItem(clone, "item_manta", true)
			if H.is_item_ready(clone, mt) and H.cast_no_target(clone, mt, now, "farm_manta", nil) then return true end
		end
		local cl_hp_pct = (Entity.GetHealth(clone) or 0) / math.max(1, Entity.GetMaxHealth(clone) or 1)
		if rules.use_neutrals and rules.use_neutrals:Get() and rem >= 4.0 and cl_hp_pct > 0.20 and min_pk_d <= atk_r + 120
			and (((not is_jungle_pack) and #pack >= 3) or (is_jungle_pack and in_r_hp >= 1100))
		then
			local rp = NPC.GetItem(clone, "item_riftshadow_prism", true)
			if H.is_item_ready(clone, rp, now) and H.cast_no_target(clone, rp, now, "farm_prism", nil) then
				state.last_manta_cast_clone = now
				return true
			end
		end
		if rules.use_neutrals and rules.use_neutrals:Get() and ui.farm_usage:Get("item_demonicon") then
			local dm = NPC.GetItem(clone, "item_demonicon", true)
			if H.is_item_ready(clone, dm, now) and H.cast_no_target(clone, dm, now, "farm_demo", nil) then return true end
		end
		local tw_excl_r = is_jungle_pack and 1400 or 2400
		if w_ready and (not has_field_buff) and rem >= 4.2 and open_bldg == nil
			and not H.farm_near_enemy_tower(cpos.x, cpos.y, tw_excl_r, my_team, now)
		then
			local want_wave_w = (is_jungle_pack and in_r_cnt >= 2 and in_r_hp >= 850 and clear_eta >= 3.0)
				or ((not is_jungle_pack) and #pack >= 3 and ((early_mid and in_r_cnt >= 3 and in_r_hp >= 950 and clear_eta >= 4.2) or (in_r_cnt >= 5 and in_r_hp >= 1500 and clear_eta >= 3.5)))
			if want_wave_w then
				local fpos
				if is_jungle_pack then
					fpos = H.farm_camp_field(clone, w_ab, cpos, neut_creeps, atk_r)
				else
					fpos = H.farm_solve_field_pos(me, clone, w_ab, my_team, now, best_pp)
				end
				if fpos and H.cast_pos(clone, w_ab, fpos, now, "farm_wave_w", nil) then
					if is_jungle_pack and ui.trace and ui.trace:Get() then
						H.trace_decision(clone, "farm_camp_w", nil, "CAST", string.format("offset=%.0f nearest=%.0f", H.dist2d(cpos, fpos), best_pd), now)
					end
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
				if ui.trace and ui.trace:Get() and is_jungle_pack then
					H.trace_decision(clone, "farm_spark", sp_tgt, "CAST", string.format("single xy=%.0f,%.0f", sp_cp.x, sp_cp.y), now)
				end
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
				if is_jungle_pack and not open_bldg_tp then
					local fm = state.farm
					fm.camp_approach = { focus = best_c, pos = H.ground_pos(bp.x, bp.y), at = now }
					if fm.macro_kind == "jungle" and fm.macro_goal and H.dist2d(fm.macro_goal, bp) > 540 then
						fm.macro_goal, fm.macro_kind, fm.macro_at, fm.macro_lock_until = nil, nil, -999, 0
					end
				end
				local keep_r = has_field_buff and math.max(180, atk_r - 12) or is_jungle_pack and math.max(220, atk_r - 85) or math.max(180, atk_r - 75)
				local st_c = H.farm_standoff_pos(cpos, bp, keep_r, has_field_buff or open_bldg_tp ~= nil)
				H.move_unit(clone, st_c or bp, now, false, 0.24)
			else
				state.farm.camp_approach = nil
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
			state.clone_mode_str = bldg_nm:find("tower", 1, true) and "PUSH" or "SPLIT"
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
			if rules.use_neutrals and rules.use_neutrals:Get() and ui.farm_usage:Get("item_demonicon") and open_bldg_d <= bldg_atk_r + 120 then
				local dm = NPC.GetItem(clone, "item_demonicon", true)
				if H.is_item_ready(clone, dm, now) and H.cast_no_target(clone, dm, now, "farm_tw_demo", nil) then
					return true
				end
			end
			if rules.use_neutrals and rules.use_neutrals:Get() and rem >= 4.0 and open_bldg_d <= bldg_atk_r + 20 then
				local cl_hp_pct = (Entity.GetHealth(clone) or 0) / math.max(1, Entity.GetMaxHealth(clone) or 1)
				if cl_hp_pct > 0.20 then
					local rp = NPC.GetItem(clone, "item_riftshadow_prism", true)
					if H.is_item_ready(clone, rp, now) and H.cast_no_target(clone, rp, now, "farm_tw_prism", nil) then
						state.last_manta_cast_clone = now
						return true
					end
				end
			end
			if rules.use_neutrals and rules.use_neutrals:Get()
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
				local st_b = H.farm_standoff_pos(cpos, open_bldg_tp, math.max(220, bldg_atk_r - (has_field_buff and 10 or 45)), true)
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
				state.clone_mode_str = "RETREAT"
				H.move_unit(clone, H.ground_pos(open_bldg_tp.x + (dx / dl) * 1010, open_bldg_tp.y + (dy / dl) * 1010), now, false, 0.25)
				return true
			end
		end
	end

	local function pick_route()
		if approach_wave then return approach_wave, "lane" end
		local goal, kind = H.farm_pick_macro_goal(me, clone, rem, now, skip_tower_macro)
		if kind == "jungle" and not skip_tower_macro and not cl_invis then
			local wave = H.farm_wave_before_camp(clone, cpos, my_team, now, rem, atk_r)
			if wave then return wave, "lane" end
		end
		return goal, kind
	end
	if (not cl_invis) and not (ui.rune_view_only and ui.rune_view_only:Get()) and ui.farm_auto_rune and ui.farm_auto_rune:Get() and Runes and type(Runes.GetAll) == "function" then
		local runes
		if R and R.live_runes_cache and R.live_runes_at and now >= R.live_runes_at and (now - R.live_runes_at) < 0.15 then
			runes = {}
			local rc = R.live_runes_cache
			for ri = 1, #rc do
				local rr = rc[ri]
				if rr and rr.live and rr.ent then runes[#runes + 1] = rr.ent end
			end
		else
			runes = Runes.GetAll()
		end
		local near_tower = open_bldg ~= nil or H.farm_near_enemy_tower(cpos.x, cpos.y, 1750, my_team, now)
		local can_pull = w_ready and not open_bldg_siege and rem > 0.9
			and (not near_tower or (not H.farm_near_enemy_tower(cpos.x, cpos.y, 950, my_team, now)
				and H.count_enemies_near(cpos.x, cpos.y, 1000) == 0))
		local pull_r = H.ability_sv(w_ab, "rune_pull_radius", 800)
		local cr_w = can_pull and H.ability_range(clone, w_ab, 900) or 900
		local max_pull_step = near_tower and 0 or math.max(0, math.min(cr_w - 30, 300))
		local best_pull_r, best_pull_pos = nil, nil
		local recent_pull = (now - (state.farm.pulled_rune_at or -99)) < 2.4
		local best_walk_r, best_walk_d = nil, recent_pull and 520 or 380
		local route, checked_route
		local function on_route(rp, distance)
			if distance > 1450 or distance / math.max(1, NPC.GetMoveSpeed(clone) or 0) + 0.6 >= rem then return false end
			if not checked_route then
				route = pick_route()
				checked_route = true
			end
			if not route then return false end
			local full = H.dist2d(cpos, route)
			if full < distance - 60 or distance + H.dist2d(rp, route) > full + 240 then return false end
			if H.farm_near_enemy_tower(rp.x, rp.y, 1000, my_team, now)
				or H.farm_enemies_near_safe(rp.x, rp.y, 1200, now) > 0 then return false end
			local hx, hy = (rp.x + cpos.x) / 2, (rp.y + cpos.y) / 2
			if H.farm_near_enemy_tower(hx, hy, 960, my_team, now) or H.farm_enemies_near_safe(hx, hy, 1000, now) > 0 then return false end
			if GridNav and type(GridNav.IsTraversableFromTo) == "function" then
				return GridNav.IsTraversableFromTo(cpos, rp, false)
			end
			return true
		end
		for i = 1, #runes do
			local rn = runes[i]
			if rn and Entity.IsEntity(rn) and not Entity.IsDormant(rn) then
				local rp = H.get_pos(rn)
				if rp and H.count_enemies_near(rp.x, rp.y, 1000) == 0 then
					local d = H.dist2d(cpos, rp)
					if (d < best_walk_d or (not best_walk_r and on_route(rp, d))) and not H.farm_near_enemy_tower(rp.x, rp.y, 900, my_team, now) then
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
			if H.pickup_rune_unit(clone, best_walk_r, now) and ui.trace and ui.trace:Get() then
				H.trace_decision(clone, "farm_rune", best_walk_r, "ORDER", string.format("walk=%.0f", best_walk_d), now)
			end
			return true
		elseif best_pull_r and best_pull_pos then
			if H.cast_pos(clone, w_ab, best_pull_pos, now, "farm_rune_w", nil) then
				if ui.trace and ui.trace:Get() then H.trace_decision(clone, "farm_rune", best_pull_r, "CAST", "pull_w", now) end
				state.farm.pulled_rune_at = now
				state.farm.pulled_rune_pos = { x = best_pull_pos.x, y = best_pull_pos.y }
				H.record_rune_pull(best_pull_pos.x, best_pull_pos.y, now, true)
				state.clone_mode_str = "RUNE"
				return true
			end
		end
	end

	local skip_tp_linger = (state.capture ~= nil) or approach_wave ~= nil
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
	if not skip_tp_linger then
		local sent, reason = H.farm_try_tp(me, clone, rem, nil, now)
		if sent then state.clone_mode_str = "SPLIT" return true end
		if reason then state.farm.tp_reason = reason end
	else
		state.farm.tp_reason = approach_wave and "near_wave" or "combo"
	end

	local goal, gkind = pick_route()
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
					goal, gkind = pick_route()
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
				goal, gkind = pick_route()
				if (not goal) or H.dist2d(goal, prev_g) <= 260 then return false end
				dg = H.dist2d(cpos, goal)
			end
		end
		if gkind == "tower" then state.clone_mode_str = "PUSH"
		elseif gkind == "lane_march" or gkind == "lane" then state.clone_mode_str = "SPLIT"
		elseif gkind == "jungle" then state.clone_mode_str = "AUTO FARM" end
		local blink, camp_dist = "walk", nil
		if ui.farm_usage:Get("item_blink") and dg >= 780
			and not NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_ROOTED)
			and not NPC.HasState(clone, Enum.ModifierState.MODIFIER_STATE_MUTED)
		then
			local bl = H.find_item(clone, "item_blink")
			if H.is_item_ready(clone, bl) then
				local confirmed
				confirmed, camp_dist = H.farm_blink_target(goal, gkind, my_team, allow_anc, cpos)
				blink = confirmed and "check" or "unconfirmed"
			end
			if blink == "check" then
				blink = "skipped"
				local cr = H.ability_range(clone, bl, 1200)
				local bl_keep = (gkind == "jungle") and math.max(320, atk_r - 45) or ((gkind == "tower") and math.max(720, atk_r + 80) or 260)
				local step = math.min(cr - 35, math.min(dg, camp_dist or dg) - bl_keep)
				if step >= 420 then
					local dx, dy = goal.x - cpos.x, goal.y - cpos.y
					local bx, by = cpos.x + (dx / dg) * step, cpos.y + (dy / dg) * step
					local wx, wy = H.nearest_walkable_pos(bx, by, 140)
					if wx and H.dist2d_xy(cpos.x, cpos.y, wx, wy) <= cr and H.farm_enemies_near_safe(wx, wy, 1100, now) == 0 then
						local bl_ok = not camp_dist or H.dist2d_xy(cpos.x, cpos.y, wx, wy) <= camp_dist - bl_keep + 8
						if detour_tw then
							local qx, qy = H.closest_on_seg_2d(detour_tw.x, detour_tw.y, cpos.x, cpos.y, wx, wy)
							if H.dist2d_xy(detour_tw.x, detour_tw.y, qx, qy) < 840 or H.dist2d_xy(wx, wy, detour_tw.x, detour_tw.y) < 920 then
								bl_ok = false
							end
						end
						if bl_ok and (gkind == "jungle" or gkind == "lane") then
							local buffer = camp_dist and bl_keep - 10 or 360
							local landing = NPCs.InRadius(H.ground_pos(wx, wy), buffer, my_team, Enum.TeamType.TEAM_ENEMY)
							for i = 1, #landing do
								local n = landing[i]
								if n and Entity.IsAlive(n) and not Entity.IsDormant(n) and NPC.IsNeutral(n) then
									bl_ok = false
									break
								end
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
							H.farm_route_log(clone, gkind, goal, string.format("cast@%.0f,%.0f", wx, wy), now)
							return true
						end
					end
				end
			end
		end
		H.farm_route_log(clone, gkind, goal, blink, now)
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
				move_pos = H.farm_standoff_pos(cpos, goal, tw_keep, true)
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
	state.clone_mode_str = "IDLE"
	if ((ui.debug and ui.debug:Get()) or (ui.trace and ui.trace:Get())) and now - (state.farm.last_no_goal_log or -999) >= 1.0 then
		state.farm.last_no_goal_log = now
		local reason = string.format("rem=%.1f tower=%.0f allies=%d skip=%s invis=%s rune=%s W=%s tp=%s",
			rem, open_bldg and open_bldg_d or -1, open_bldg_ally_n, tostring(skip_tower_macro), tostring(cl_invis),
			tostring(ui.farm_auto_rune:Get() and not ui.rune_view_only:Get()), tostring(w_ready), state.farm.tp_reason or "none")
		local nearest = 1e9
		for _, tw in ipairs(H.farm_enemy_towers(my_team, now)) do
			if tw and Entity.IsAlive(tw.ent) then nearest = math.min(nearest, H.dist2d_xy(cpos.x, cpos.y, tw.x, tw.y)) end
		end
		reason = reason .. string.format(" from=%.0f,%.0f nearest_tw=%.0f range=%.0f speed=%.0f", cpos.x, cpos.y, nearest < 1e9 and nearest or -1, atk_r, NPC.GetMoveSpeed(clone) or 0)
		if ui.trace and ui.trace:Get() then H.trace_decision(clone, "farm_goal", nil, "NONE", reason, now)
		else H.log_dbg("AutoFarm: no macro goal found " .. reason) end
	end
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
	if clone and not key_down and now < (state.clone_manual_until or 0) then return false end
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
		if key_down and H.td_allowed("ult_save", now) then
			local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
			if H.is_ability_ready(me, ult, now) then
				local sp = H.ground_pos(mpos.x + 120, mpos.y + 60)
				if not H.is_walkable(sp.x, sp.y) then sp = mpos end
				return H.send_td(me, ult, sp, now, "ult_save", nil)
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
	local rules = H.combat_ui(clone)
	if rules.use_neutrals and rules.use_neutrals:Get() then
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

function H.last_hit_bind(now)
	local ttl = (Menu and Menu.Opened and Menu.Opened()) and 0.65 or 3.0
	local dt = now - (R.kb_lh_probed_at or -999)
	if R.kb_lh_cache ~= nil and dt >= 0 and dt < ttl then return R.kb_lh_cache end
	R.kb_lh_probed_at, R.kb_lh_cache = now, false
	if not Menu or type(Menu.Find) ~= "function" then return false end
	for i = 1, 2 do
		local name = i == 1 and "[v2]Last Hit Helper" or "Last Hit Helper"
		local en = Menu.Find("Creeps", "Main", name, "Main", "Global Settings", "Enable")
		if not (en and type(en.Get) == "function" and en:Get() == false) then
			local key = Menu.Find("Creeps", "Main", name, "Main", "Global Settings", "Key")
			if key and type(key.Buttons) == "function" then
				local mode = Menu.Find("Creeps", "Main", name, "Main", "Global Settings", "Key", "Key", "Bind Type")
				if not mode or type(mode.Get) ~= "function" or type(mode.Buttons) == "function" then
					mode = Menu.Find("Creeps", "Main", name, "Main", "Global Settings", "Bind Type")
				end
				local candidate = { en = en, w = key, mode = mode }
				if mode and type(mode.List) == "function" then
					local options = mode:List()
					if type(options) == "table" then
						candidate.toggles = {}
						for index, option in ipairs(options) do
							local label = tostring(option):lower()
							if label:find("hold", 1, true) or label:find("держ", 1, true) or label:find("Держ", 1, true) or label:find("Заж", 1, true) or label:find("заж", 1, true) then
								candidate.toggles[index - 1] = false
							elseif label:find("toggle", 1, true) or label:find("switch", 1, true) or label:find("перекл", 1, true) or label:find("Перекл", 1, true) or label:find("нажат", 1, true) or label:find("Нажат", 1, true) then
								candidate.toggles[index - 1] = true
							end
						end
					end
				end
				if H.format_bind_keys(key) or (H.last_hit_toggle(candidate) and type(key.IsToggled) == "function" and key:IsToggled()) then
					R.kb_lh_cache = candidate
					break
				end
				if not R.kb_lh_cache then R.kb_lh_cache = candidate end
			end
		end
	end
	return R.kb_lh_cache
end

function H.last_hit_toggle(c)
	local m = c.mode and type(c.mode.Get) == "function" and c.mode:Get()
	if c.toggles and c.toggles[m] ~= nil then return c.toggles[m] end
	return m == 1 or m == true
end

function H.is_umbrella_lh_busy(now, c, captured)
	c = c or H.last_hit_bind(os.clock())
	if type(c) ~= "table" or not c.w then return false, false end
	local toggle = H.last_hit_toggle(c)
	if c.en and type(c.en.Get) == "function" and c.en:Get() == false then return false, toggle end
	if captured == nil then captured = Input.IsInputCaptured() end
	if captured then return false, toggle end
	if toggle then
		return type(c.w.IsToggled) == "function" and (c.w:IsToggled() == true), true
	end
	return type(c.w.IsDown) == "function" and (c.w:IsDown() == true), false
end

function H.support_flags(in_combo, mpos)
	local a, b = ui.auto_linken:Get(), ui.auto_solar:Get()
	if not a and not b then return false, false end
	local am, bm = ui.linken_when:Get(), ui.solar_when:Get()
	local ar, br = ui.linken_radius:Get(), ui.solar_radius:Get()
	local scan = a and am ~= 1 and (am == 2 or not in_combo)
	local near = scan and H.count_enemies_near(mpos.x, mpos.y, ar) > 0
	local lk = a and ((am ~= 2 and in_combo) or near)
	if not b or bm == 1 or (bm == 0 and in_combo) then return lk, b and in_combo end
	if scan and ar == br then return lk, near end
	return lk, H.count_enemies_near(mpos.x, mpos.y, br) > 0
end

function H.tick_utilities(me, clone, in_combo, now, tick)
	local my_team = Entity.GetTeamNum(me)
	local mpos = Entity.IsAlive(me) and H.get_pos(me) or nil
	local cpos = clone and H.get_pos(clone) or nil
	local clone_free = clone and now >= (state.clone_manual_until or 0)

	if ui.auto_unsleep and ui.auto_unsleep:Get() and Entity.IsAlive(me)
		and NPC.HasModifier(me, "modifier_bane_nightmare")
		and not NPC.HasState(me, Enum.ModifierState.MODIFIER_STATE_INVULNERABLE)
	then
		if clone_free and cpos and mpos and H.dist2d(cpos, mpos) <= H.attack_range(clone) + ui.wake_extra:Get() and H.attack_unit(clone, me, now) then
			state.clone_mode_str = "SAVE"
			return true
		end
	end

	if clone_free and ui.before_death and ui.before_death:Get() then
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
				local rules = H.combat_ui(clone)
				if rules.use_neutrals and rules.use_neutrals:Get()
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

	if clone_free and Entity.IsAlive(me) and mpos and cpos then
		local d_mc = H.dist2d(mpos, cpos)
		local give_linken, give_solar = H.support_flags(in_combo, mpos)
		if give_linken
			and not NPC.IsLinkensProtected(me) and not NPC.HasModifier(me, "modifier_item_sphere_target")
		then
			local sp = NPC.GetItem(clone, "item_sphere", true)
			if H.is_item_ready(clone, sp) and d_mc <= H.ability_range(clone, sp, 700) then
				if H.cast_target(clone, sp, me, now, "auto_lnk") then return true end
			end
		end
		if give_solar
			and not NPC.HasModifier(me, "modifier_item_solar_crest_armor_addition")
		then
			local sc = NPC.GetItem(clone, "item_solar_crest", true)
			if H.is_item_ready(clone, sc) and d_mc <= H.ability_range(clone, sc, 1000) then
				if H.cast_target(clone, sc, me, now, "auto_sol") then return true end
			end
		end
	end

	local used = state.clone_in_main_combo or (tick and tick >= 0 and state.clone_handled_tick == tick)
	local outside_cast = state.ks_cast_owner == clone and now < (state.ks_cast_until or 0)
	if clone_free and cpos and not used and not outside_cast and ui.clone_ks and ui.clone_ks:Get() then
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
				local can_dagon = dag_ready and not e.linken and not e.lotus and not e.counterspell
					and d_ce <= H.ability_range(clone, dagon, 700)
					and (e.hp or 9999) <= dag_dmg * m_mult * 0.94
				local can_spark = sp_ready and d_ce <= H.ability_range(clone, spark, 2000)
					and ((e.cc_rem or 0) > 0.6 or not e.running or e.attacking)
					and (e.hp or 9999) <= H.spark_damage(clone, spark, e.ent) * 0.92
				if (can_dagon or can_spark) and H.get_incoming_dmg(e.ent, 0.35, now, true) < (e.hp or 9999) * 1.08 then
					if can_dagon and H.cast_target(clone, dagon, e.ent, now, "ks_dag") then return true end
					if can_spark then
						local sp_pos = H.solve_spark_pos(clone, spark, e, now, true)
						if sp_pos and H.cast_pos(clone, spark, sp_pos, now, "ks_sp", e.ent) then return true end
					end
				end
			end
		end
	end

	local main_quiet = (now - (state.last_user_main_at or 0)) >= 0.65
	if (not in_combo) and not (ui.rune_view_only and ui.rune_view_only:Get()) and ui.rune_pull and ui.rune_pull:Get()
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
	blk.has_pudge, blk.has_es, blk.has_mirana, blk.has_hood = false, false, false, false
	local my_team = Entity.GetTeamNum(me)
	local all_h = Heroes.GetAll()
	for i = 1, #all_h do
		local h = all_h[i]
		if h and Entity.GetTeamNum(h) ~= my_team and not NPC.IsIllusion(h) then
			local nm = NPC.GetUnitName(h)
			if nm == "npc_dota_hero_pudge" then blk.has_pudge = true
			elseif nm == "npc_dota_hero_earth_spirit" then blk.has_es = true
			elseif nm == "npc_dota_hero_mirana" then blk.has_mirana = true
			elseif nm == "npc_dota_hero_hoodwink" then blk.has_hood = true end
		end
	end
	blk.has_any = blk.has_pudge or blk.has_es or blk.has_mirana or blk.has_hood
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

K.blocker_kind = {
	npc_dota_hero_pudge = "hook", npc_dota_hero_mirana = "arrow",
	npc_dota_hero_hoodwink = "sharp",
}
K.blocker_slot = { hook = 1, roll = 2, arrow = 3, sharp = 4 }

function H.blocker_enabled(kind)
	local slot = K.blocker_slot[kind]
	if not slot or not ui.anti_init:Get() then return false end
	return ui.ai_spells:Get(K.blocker_ids[slot]) == true
end

function H.blocker_named(kind, data)
	local name = (tostring(data.name or "") .. " " .. tostring(data.fullName or "")):lower()
	if kind == "hook" then return name:find("meat_hook", 1, true) ~= nil or name:find("meathook", 1, true) ~= nil or name:find("pudge_hook", 1, true) ~= nil end
	if kind == "arrow" then return name:find("mirana", 1, true) ~= nil and name:find("arrow", 1, true) ~= nil end
	if kind == "sharp" then return name:find("sharpshooter", 1, true) ~= nil end
	return false
end

function H.blocker_time(x, y, sx, sy, sh)
	return ((sx - x) * sh.dx + (sy - y) * sh.dy) / math.max(400, sh.speed)
end

function H.blocker_trace(key, sh, now, reason, lat, eta, flight)
	if sh.last_reason == reason then return end
	sh.last_reason = reason
	local msg = string.format("BLOCK t=%.2f id=%s kind=%s named=%d reason=%s speed=%.0f limit=%.0f offset=%.0f eta=%.3f flight=%.3f",
		now, key, sh.kind, sh.named and 1 or 0, reason, sh.speed, sh.limit or -1, lat or -1, eta or -1, flight or -1)
	H.log_dbg(msg)
	if not (ui.debug and ui.debug:Get()) and Log and Log.Write then Log.Write("[Arc Pro][TRACE] " .. msg) end
end

function H.observe_hooks(blk, now)
	if not blk.has_pudge or not state.enemy_list then return end
	blk.cd_cache = blk.cd_cache or {}
	for i = 1, #state.enemy_list do
		local e = state.enemy_list[i]
		local kind = e and K.blocker_kind[e.uname]
		if kind == "hook" and e.visible and e.ent and e.yaw and H.blocker_enabled(kind) then
			local ab = NPC.GetAbility(e.ent, K.blocker_ids[K.blocker_slot[kind]])
			if ab then
				local id = e.idx
				local prev = blk.cd_cache[id]
				local cd = Ability.GetCooldown(ab)
				local age = Ability.SecondsSinceLastUse and Ability.SecondsSinceLastUse(ab)
				local phase = Ability.IsInAbilityPhase and Ability.IsInAbilityPhase(ab)
				local recent = prev and prev.ent == e.ent and prev.ab == ab and now >= prev.t and now - prev.t <= 0.25
				local start = recent and prev.cd == 0 and cd and cd > 0 and not phase
				local used = recent and age and age >= 0 and age <= 0.15 and prev.age and (prev.age < 0 or prev.age > age + 0.01)
				local windup = recent and prev.phase
				local snap = { ent = e.ent, ab = ab, cd = cd, age = age, t = now, phase = phase, yaw = e.yaw }
				blk.cd_cache[id] = snap
				if phase and not windup and ((ui.trace and ui.trace:Get()) or (ui.debug and ui.debug:Get())) then
					if ui.trace and ui.trace:Get() then H.trace_decision(Heroes.GetLocal(), "hook_windup", e.ent, "SEEN", string.format("%s t=%.2f", kind, now), now)
					else H.log_dbg("Blocker windup: " .. kind) end
				end
				if start or used then
					local speed = H.ability_sv(ab, "hook_speed", 1600)
					local range = H.ability_range(e.ent, ab, 1300)
					local angle = windup and prev.yaw or e.yaw
					local verified = (windup or used) == true
					local tracked = false
					for key, sh in pairs(blk.shots) do
						if key:sub(1, 3) == "lp_" and sh.src_idx == id and sh.kind == kind then
							tracked = true
							if verified then sh.named = true end
						end
					end
					if not tracked and speed > 0 and range > 0 then
						local born = now - (used and math.min(age, now - prev.t) or 0)
						blk.shots["ph_" .. id] = {
							kind = kind, src_idx = id, named = verified, confirmed = true,
							ox = e.x, oy = e.y, dx = math.cos(angle), dy = math.sin(angle),
							speed = speed, max_dist = range, born = born, expire = born + range / speed,
						}
					end
				end
			end
		end
	end
end

function H.tick_blocker(me, clone, now)
	if not (ui.anti_init and ui.anti_init:Get()) then return false end
	if not me or not Entity.IsAlive(me) then return false end
	if not H.refresh_blocker_roster(me, now) then return false end
	local blk = state.blocker

	for k, sh in pairs(blk.shots) do
		if not sh or not H.blocker_enabled(sh.kind) or now > (sh.expire or 0) then blk.shots[k] = nil end
	end
	for k, rl in pairs(blk.rolls) do
		if not rl or now > (rl.expire or 0) then blk.rolls[k] = nil end
	end

	local my_team = Entity.GetTeamNum(me)
	local mpos = H.get_pos(me)
	if not mpos then return false end
	local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
	local can_ult = (not clone) and H.td_allowed("blk_ult", now) and H.is_ability_ready(me, ult, now)
	local ult_r = ult and H.ability_range(me, ult, 700) or 700
	local can_cl = clone ~= nil and now >= (state.clone_manual_until or 0) and Entity.IsAlive(clone) and not NPC.IsStunned(clone)
	local diagnose = (ui.trace and ui.trace:Get()) or (ui.debug and ui.debug:Get())
	H.observe_hooks(blk, now)
	if not (can_cl or can_ult) then
		if diagnose then
			for key, sh in pairs(blk.shots) do
				if (sh.confirmed or key:sub(1, 3) == "lp_") and not sh.last_reason then
					local reason = clone and "clone_busy" or (not H.td_allowed("blk_ult", now) and "summon_restricted" or "ult_not_ready")
					H.blocker_trace(key, sh, now, reason)
				end
			end
		end
		return false
	end

	if (blk.has_pudge or blk.has_mirana or blk.has_hood or (blk.has_pudge == nil and blk.has_mirana == nil and blk.has_hood == nil)) and LinearProjectiles and type(LinearProjectiles.GetAll) == "function" then
		local lps = LinearProjectiles.GetAll()
		for i = 1, #lps do
			local p = lps[i]
			local src = p and p.source
			if src and Entity.IsEntity(src) and Entity.IsNPC(src) and Entity.GetTeamNum(src) ~= my_team then
				local sname = NPC.GetUnitName(src) or ""
				local kind = K.blocker_kind[sname]
				if kind and H.blocker_enabled(kind) and p.velocity then
					local vlen = p.velocity:Length2D()
					if vlen > 250 then
						local sp = p.position or p.start_position
						if sp then
							local sidx = Entity.GetIndex(src)
							local limit = p.max_dist and p.max_dist > 0 and p.max_dist or 1600
							local rem_max = limit
							if p.position and p.start_position then
								local done = H.dist2d_xy(p.start_position.x, p.start_position.y, p.position.x, p.position.y)
								rem_max = math.max(0, limit - done)
							end
							local cast = blk.shots["ph_" .. tostring(sidx)]
							blk.shots["ph_" .. tostring(sidx)] = nil
							local key = "lp_" .. tostring(p.handle or i)
							local prev = p.handle and blk.shots[key]
							blk.shots[key] = {
								kind = kind,
								src_idx = sidx,
								named = prev and prev.src_idx == sidx and prev.kind == kind and prev.named or (cast and cast.kind == kind and cast.named) or false,
								ox = sp.x, oy = sp.y,
								dx = p.velocity.x / vlen, dy = p.velocity.y / vlen,
								speed = math.max(600, vlen, p.max_speed or 0), limit = p.max_speed,
							last_reason = prev and prev.src_idx == sidx and prev.kind == kind and prev.last_reason or nil,
								max_dist = rem_max,
								born = p.position and now or (prev and prev.born or now), expire = now + 1.35,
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
			local launched = sh.confirmed or (type(sk) == "string" and sk:sub(1, 3) == "lp_")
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
						local width = sh.kind == "hook" and 100 or (sh.kind == "arrow" and 115 or 125)
						local hull = NPC.GetHullRadius and NPC.GetHullRadius(v.ent) or 24
						local tolerance = width + (hull > 0 and hull or 24)
						if diagnose and launched and v.is_me and not sh.last_reason then
							if not tc or tc <= 45 or lat > tolerance then
								H.blocker_trace(sk, sh, now, "outside_path", lat)
							elseif can_ult and ui.td_verified:Get() and not sh.named then
								H.blocker_trace(sk, sh, now, "unrecognized", lat)
							elseif can_cl and not can_ult then
								local cpos_t = H.get_pos(clone)
								local cms_t = math.max(250, NPC.GetMoveSpeed(clone) or 310)
								local hi_t = math.min(210, tc - 25)
								local lead_t = H.clamp(tc * 0.42, math.min(40, hi_t), hi_t)
								local ix_t, iy_t = cx - sh.dx * lead_t, cy - sh.dy * lead_t
								local gap_t = cpos_t and H.dist2d_xy(cpos_t.x, cpos_t.y, ix_t, iy_t)
								if not gap_t or (gap_t / cms_t + H.ping_out()) > H.blocker_time(cur_x, cur_y, ix_t, iy_t, sh) then
									H.blocker_trace(sk, sh, now, "clone_alive", lat)
								end
							end
						end
						if tc and tc > 45 and lat <= tolerance then

							local hi_l = math.min(210, tc - 25)
							local lead = H.clamp(tc * 0.42, math.min(40, hi_l), hi_l)
							local ix, iy = cx - sh.dx * lead, cy - sh.dy * lead
							if (now - (blk.last_order_at or 0)) >= 0.09 then
								if can_cl then
									local cpos = H.get_pos(clone)
									local cms = math.max(250, NPC.GetMoveSpeed(clone) or 310)
									local gap = cpos and H.dist2d_xy(cpos.x, cpos.y, ix, iy)
									local eta = gap and (gap / cms + H.ping_out())
									if gap and eta <= H.blocker_time(cur_x, cur_y, ix, iy, sh) + (launched and 0 or 0.16) then
										local prev_bg = state.bg_mode
										state.bg_mode = false
										if H.move_unit(clone, H.ground_pos(ix, iy), now, true, 0.08) then
											state.clone_mode_str = "BLOCK"
											blk.last_order_at = now
											H.log_dbg("Blocker Clone intercept: " .. sh.kind)
											return true
										end
										state.bg_mode = prev_bg
										local skip_why = (state.slash_lock and state.slash_lock[clone]) and "slash_lock" or "clone_move_blocked"
										if diagnose then H.blocker_trace(sk, sh, now, skip_why, lat, eta, H.blocker_time(cur_x, cur_y, ix, iy, sh)) end
										if ui.trace and ui.trace:Get() then H.trace_decision(clone, "blocker_skip", v.ent, "SKIP", skip_why, now) end
									end
								end
								if can_ult and launched and (not ui.td_verified:Get() or sh.named) then
									local sx, sy = ix, iy
									if H.dist2d_xy(mpos.x, mpos.y, sx, sy) > ult_r - 12 then
										sx, sy = H.closest_on_seg_2d(mpos.x, mpos.y, cur_x, cur_y, cx, cy)
									end
									if H.dist2d_xy(mpos.x, mpos.y, sx, sy) <= ult_r - 8
										and H.dist2d_xy(cur_x, cur_y, sx, sy) >= 45
										and H.is_walkable(sx, sy)
									then
										local eta = 0.12 + H.impact_time(me, ult, "arc_warden_tempest_double", { x = sx, y = sy })
										local flight = H.blocker_time(cur_x, cur_y, sx, sy, sh)
										if eta > flight then
											if diagnose then H.blocker_trace(sk, sh, now, "too_late", lat, eta, flight) end
										else
											state.bg_mode = false
											if H.send_td(me, ult, H.ground_pos(sx, sy), now, "blk_ult", v.ent, sh.kind .. (v.is_me and "/self" or "/ally")) then
												blk.last_order_at = now
												if diagnose then H.blocker_trace(sk, sh, now, v.is_me and "order_self" or "order_ally", lat, eta, flight) end
												H.log_dbg("Blocker Tempest Double intercept: " .. sh.kind)
												return true
											elseif diagnose then
												H.blocker_trace(sk, sh, now, H.is_umbrella_dodger_busy(me, now) and "dodger_busy" or "order_blocked", lat, eta, flight)
											end
										end
									elseif diagnose then
										H.blocker_trace(sk, sh, now, "bad_position", lat)
									end
								end
							end
						end
					end
				end
			end
		end
	end

	local rmode = ui.ai_roll and ui.ai_roll:Get() + 1 or 0
	if blk.has_es and H.blocker_enabled("roll") then
		for i = 1, #state.enemy_list do
			local e = state.enemy_list[i]
			if e and e.uname == "npc_dota_hero_earth_spirit" and e.ent and e.visible then
				local rab = NPC.GetAbility(e.ent, "earth_spirit_rolling_boulder")
				local r_slu = (rab and Ability.SecondsSinceLastUse) and (Ability.SecondsSinceLastUse(rab) or 99) or 99
				local phase = rab and Ability.IsInAbilityPhase(rab)
				local active = NPC.HasModifier(e.ent, "modifier_earth_spirit_rolling_boulder_caster")
				local measured = e.roll_speed or 0
				local recent = rab and r_slu >= 0 and r_slu <= 2.0
				if phase or active or (recent and measured > 520) then
					local base = H.ability_sv(rab, "speed", 1000)
					local boosted = H.ability_sv(rab, "rock_speed", 1600)
					local radius = H.ability_sv(rab, "radius", 160)
					local rolling = measured >= base * 0.75
					local rspd = measured >= (base + boosted) * 0.5 and boosted or base
					local rdx, rdy = math.cos(e.yaw or 0), math.sin(e.yaw or 0)
					if rolling then rdx, rdy = e.roll_dx, e.roll_dy end
					local range = H.ability_sv(rab, "distance", 800)
					local max_len = range * H.ability_sv(rab, "rock_distance_multiplier", 2)
					local elapsed = recent and math.max(0, r_slu - H.ability_sv(rab, "delay", 0.6) - 0.08) or 0
					local reach = (rspd == boosted and max_len or range) - elapsed * base
					local tc, lat = H.ray_project_2d(mpos.x, mpos.y, e.x, e.y, rdx, rdy, max_len)
					local contact = radius + math.max(0, NPC.GetHullRadius(me) or 0)
					local toward_me = tc ~= nil and tc > 0 and lat <= contact
					local d_me = H.dist2d_xy(mpos.x, mpos.y, e.x, e.y)
					local away_me = (d_me <= 1050) and (((mpos.x - e.x) * rdx + (mpos.y - e.y) * rdy) / math.max(1, d_me) < -0.25)
					local want = (rmode == 1 and toward_me) or (rmode == 2 and away_me) or (rmode == 3 and (toward_me or away_me))
					local lead = H.clamp(rspd * 0.24 + 45, 165, 520)
					local first_contact = toward_me and tc - math.sqrt(math.max(0, contact * contact - lat * lat)) or nil
					if first_contact then lead = math.min(lead, first_contact - 12) end
					if want and lead > 0 and (phase or active or rolling) then
						local bx, by = e.x + rdx * lead, e.y + rdy * lead
						local arrival = lead / rspd
						blk.rolls[e.idx] = { x = bx, y = by, expire = now + 0.35 }
						if (now - (blk.last_order_at or 0)) >= 0.10 then
							if can_cl then
								local cpos = H.get_pos(clone)
								local cms = math.max(250, NPC.GetMoveSpeed(clone) or 310)
								local gap = cpos and H.dist2d_xy(cpos.x, cpos.y, bx, by)
								local walk = gap and math.max(0, gap - radius * 0.75) / cms
								if walk and walk + H.ping_out() <= arrival and H.is_walkable(bx, by) then
									local prev_bg = state.bg_mode
									state.bg_mode = false
									if H.move_unit(clone, H.ground_pos(bx, by), now, true, 0.08) then
										state.clone_mode_str = "BLOCK"
										blk.last_order_at = now
										return true
									end
									state.bg_mode = prev_bg
									if ui.trace and ui.trace:Get() then
										H.trace_decision(clone, "blocker_skip", e.ent, "SKIP", (state.slash_lock and state.slash_lock[clone]) and "slash_lock" or "clone_move_blocked", now)
									end
								end
							end
							local verified = active or phase or (recent and rolling and not ui.td_verified:Get())
							if can_ult and verified and (first_contact or lead) <= reach
								and H.dist2d_xy(mpos.x, mpos.y, bx, by) <= ult_r - 8 and H.is_walkable(bx, by)
								and H.impact_time(me, ult, "arc_warden_tempest_double", { x = bx, y = by }) + 0.03 <= arrival then
								state.bg_mode = false
								if H.send_td(me, ult, H.ground_pos(bx, by), now, "blk_roll", e.ent, toward_me and "toward" or "away") then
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
		if H.tick_utilities(me, clone, true, now, tick) then return end
		local guard_cl = false
		if clone and (not state.clone_in_main_combo) and state.clone_handled_tick ~= tick and now >= (state.clone_manual_until or 0) then
			local farm_toggled = ui.farm_key and ui.farm_key:IsToggled()
			local idle_m = ui.idle_mode and ui.idle_mode:Get() or 1
			local idle_d = ui.idle_delay and ui.idle_delay:Get() or 3
			local auto_farm_idle = (idle_m == 2) and (not (state.hud and state.hud.farm_paused_auto)) and ((now - (state.farm.idle_since or 0)) >= idle_d)
			if farm_toggled or auto_farm_idle then
				state.bg_mode = true
				local acted = H.tick_clone_farm(me, clone, now)
				guard_cl = acted and (state.clone_mode_str == "COMBO" or state.clone_mode_str == "LAST STAND" or state.clone_mode_str == "RETREAT")
				state.bg_mode = false
			end
		end
		if state.manta_free or not clone then
			state.bg_mode = true
			H.tick_idle_manta_illusions(me, clone, now, guard_cl, not state.manta_free)
			state.bg_mode = false
		end
		return
	end
	if ui.dfield_omnislash and ui.dfield_omnislash:Get() then
		state.bg_mode = false
		local main_threat = Entity.IsAlive(me) and H.has_omnislash_or_duel(me)
		if main_threat and not main_threat.is_omnislash then
			if clone then
				H.tick_double_field(me, clone, true, now)
			end
			local df = state.combat.dfield
			local fields = H.active_fields_list(now)
			local mpos = H.get_pos(me)
			local cur_lens = mpos and H.find_double_lens(fields, mpos.x, mpos.y, true) or nil
			if cur_lens and not H.double_lens_active(cur_lens, mpos.x, mpos.y) then
				cur_lens = nil
			end
			local df_ok = (cur_lens ~= nil) or ((now - (df.pair_sent_at or -999)) < 0.65)
			if df_ok and cur_lens and ui.dfield_stay and ui.dfield_stay:Get() and (now - (state.last_user_main_at or 0)) >= 0.25 then
				local stay_pos, _, _, step_min = H.bubble_stay_pos(me, nil, H.attack_range(me), now, false, true)
				if stay_pos then
					H.move_unit(me, stay_pos, now, false, 0.14, nil, step_min)
				end
			elseif not df_ok then
				H.try_single_field(me, clone, nil, now)
			end
		end
		local clone_threat = clone and now >= (state.clone_manual_until or 0) and state.clone_handled_tick ~= tick and H.has_omnislash_or_duel(clone)
		if clone_threat and not clone_threat.is_omnislash then
			H.try_single_field(clone, me, nil, now)
		end
	end
	state.bg_mode = true
	if H.tick_utilities(me, clone, false, now, tick) then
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
				local acted = H.tick_clone_farm(me, clone, now)
				clone_busy = acted and (state.clone_mode_str == "COMBO" or state.clone_mode_str == "LAST STAND" or state.clone_mode_str == "RETREAT")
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

function H.fixed_timer_w(key, font, fsz, sample_txt)
	local cur_lang = (localization and type(localization.GetLanguage) == "function") and localization.GetLanguage() or "en"
	if (not R.fix_w) or R.fix_w_lang ~= cur_lang then
		R.fix_w = {}
		R.fix_w_lang = cur_lang
	end
	local ckey = key .. "_" .. tostring(fsz)
	local w = R.fix_w[ckey]
	if not w then
		local width = H.text_size(font, fsz, sample_txt).x
		if sample_txt:find("%d") then
			for i = 0, 9 do
				local probe = sample_txt:gsub("%d", tostring(i))
				width = math.max(width, H.text_size(font, fsz, probe).x)
			end
		end
		w = math.ceil(width)
		R.fix_w[ckey] = w
	end
	return w
end

function H.migrate_visual_styles()
	for _, sc in ipairs(H.cfg_schema()) do
		if sc.retired then
			local w = ui[sc.w]
			local v = w and w:Get()
			if type(v) == "number" and v > sc.max and v <= sc.retired then w:Set(sc.def) end
		end
	end
end

function H.resolve_ring_fx(ov_w)
	local ov = ov_w and ov_w:Get() or 0
	if ov > 0 and ov <= 13 then return ov - 1 end
	local fx = ui.vis_ring_fx and ui.vis_ring_fx:Get() or 1
	return (fx >= 0 and fx <= 12) and fx or 1
end

function H.prune_ring_cache(frame_id)
	if not R.ring_world then return end
	for k, rec in pairs(R.ring_world) do
		if rec.seen ~= frame_id then R.ring_world[k] = nil end
	end
end

function H.ring_clip(a, b, w, h)
	local ax, ay, bx, by = a.x, a.y, b.x, b.y
	if (ax < 0 and bx < 0) or (ay < 0 and by < 0) or (ax > w and bx > w) or (ay > h and by > h) then return nil end
	local dx, dy = bx - ax, by - ay
	local lo, hi = 0, 1
	if dx > 0 then
		lo, hi = math.max(lo, -ax / dx), math.min(hi, (w - ax) / dx)
	elseif dx < 0 then
		lo, hi = math.max(lo, (w - ax) / dx), math.min(hi, -ax / dx)
	end
	if dy > 0 then
		lo, hi = math.max(lo, -ay / dy), math.min(hi, (h - ay) / dy)
	elseif dy < 0 then
		lo, hi = math.max(lo, (h - ay) / dy), math.min(hi, -ay / dy)
	end
	if hi <= lo then return nil end
	if lo > 0 then a = Vec2(ax + dx * lo, ay + dy * lo) end
	if hi < 1 then b = Vec2(ax + dx * hi, ay + dy * hi) end
	return a, b
end

function H.ring_boundary(from, to, screen, w, h)
	local lo, hi = 0, 1
	for step = 1, 6 do
		local t = (lo + hi) * 0.5
		local v = Vector(from.x + (to.x - from.x) * t, from.y + (to.y - from.y) * t, from.z)
		local p, vis = Render.WorldToScreen(v)
		if vis and p and p.x >= 0 and p.x <= w and p.y >= 0 and p.y <= h then
			screen, lo = p, t
		else
			hi = t
		end
	end
	return screen
end

function H.ring_project(rec, unit, radius, offset)
	local pts, arcs, n = R.ring_pts, R.ring_edges, #unit
	local w, h = R.scr_w or 1920, R.scr_h or 1080
	for i = #pts + 1, n do pts[i] = false end
	local count, stride, full = 0, n // 8, true
	local xmin, xmax, ymin, ymax = math.huge, -math.huge, math.huge, -math.huge
	for pass = 1, 2 do
		for i = 1, n, pass == 1 and stride or 1 do
			if pass == 1 or (i - 1) % stride ~= 0 then
				local v = rec[offset + i]
				if not v then
					local u = unit[i]
					v = Vector(rec.x + u[1] * radius, rec.y + u[2] * radius, rec.z)
					rec[offset + i] = v
				end
				local s, on = Render.WorldToScreen(v)
				local x, y = s and s.x, s and s.y
				local valid = x and y and math.abs(x) < 16 * w and math.abs(y) < 16 * h
				local inside = valid and x >= 0 and x <= w and y >= 0 and y <= h
				if valid and (on or (not inside and not (x == -1 and y == -1))) then
					pts[i] = s
					if pass == 1 then
						count = count + 1
						xmin, xmax = math.min(xmin, x), math.max(xmax, x)
						ymin, ymax = math.min(ymin, y), math.max(ymax, y)
					end
					if not inside then full = false end
				else
					pts[i], full = false, false
				end
			end
		end
		if pass == 1 and count == 0 then
			local cv = rec.center
			if not cv then
				cv = Vector(rec.x, rec.y, rec.z)
				rec.center = cv
			end
			local cs, con = Render.WorldToScreen(cv)
			local cx, cy = cs and cs.x, cs and cs.y
			local cvalid = cx and cy and math.abs(cx) < 16 * w and math.abs(cy) < 16 * h
			if not cvalid or (not con and (cx == -1 and cy == -1)) then return nil end
			if cx < -w * 0.5 or cx > w * 1.5 or cy < -h * 0.5 or cy > h * 1.5 then return nil end
		end
		if pass == 1 and count == 8 then
			local px, py = 16 + (xmax - xmin) * 0.15, 16 + (ymax - ymin) * 0.15
			if xmax < -px or xmin > w + px or ymax < -py or ymin > h + py then return nil end
		end
	end
	for i = #pts, n + 1, -1 do pts[i] = nil end
	if full then return true end
	local vis_idx = R.ring_vis_idx
	if not vis_idx then
		vis_idx = {}
		R.ring_vis_idx = vis_idx
	end
	local any, budget, vis_n = false, 8, 0
	for i = 1, n do
		local j = i % n + 1
		local a, b = pts[i], pts[j]
		if a and b then
			a, b = H.ring_clip(a, b, w, h)
		elseif (a or b) and budget > 0 then
			local p = a or b
			if p.x >= 0 and p.x <= w and p.y >= 0 and p.y <= h then
				budget = budget - 1
				if a then
					b = H.ring_boundary(rec[offset + i], rec[offset + j], a, w, h)
				else
					a = H.ring_boundary(rec[offset + j], rec[offset + i], b, w, h)
				end
			end
		end
		if a and b and a ~= b then
			arcs[i], arcs[i + n], any = a, b, true
			vis_n = vis_n + 1
			vis_idx[vis_n] = i
		else
			arcs[i], arcs[i + n] = false, false
		end
	end
	R.ring_vis_n = vis_n
	if any then return false end
end

function H.ring_stroke(n, full, color, thickness)
	if full then
		Render.PolyLine(R.ring_pts, color, thickness)
	else
		local arcs = R.ring_edges
		local vis = R.ring_vis_idx
		local vn = R.ring_vis_n
		if vis and vn then
			for k = 1, vn do
				local i = vis[k]
				Render.Line(arcs[i], arcs[i + n], color, thickness)
			end
		else
			for i = 1, n do
				if arcs[i] then Render.Line(arcs[i], arcs[i + n], color, thickness) end
			end
		end
	end
end


function H.ring_marks(n, full, color, th, fx, radius, rec, unit)
	local pts, arcs = R.ring_pts, R.ring_edges
	local w, h = R.scr_w or 1920, R.scr_h or 1080
	local steps = fx == 7 and (radius > 1600 and 3 or radius >= 800 and 2 or 1) or 1
	local c, s, ramp
	if fx == 8 or fx == 9 then
		local phase = fx == 9 and (R.panel_time or os.clock()) * 1.8 or -math.pi * 0.5
		c, s = math.cos(phase), math.sin(phase)
		ramp = rec.ramp
		if not ramp or ramp.fx ~= fx or ramp.r ~= color.r or ramp.g ~= color.g or ramp.b ~= color.b or ramp.a ~= color.a then
			ramp = { fx = fx, r = color.r, g = color.g, b = color.b, a = color.a }
			for k = 0, 24 do
				local t = k / 24
				if fx == 8 then
					ramp[k] = H.panel_alpha(color, 0.30 + 0.70 * t)
				else
					local mix = 0.72 * t ^ 5
					ramp[k] = Color(math.floor(color.r + (255 - color.r) * mix), math.floor(color.g + (255 - color.g) * mix),
						math.floor(color.b + (255 - color.b) * mix), math.floor(color.a * (0.56 + 0.44 * t)))
				end
			end
			rec.ramp = ramp
		end
	end
	for i = 1, n do
		local j = i % n + 1
		local a, b
		if full then
			a, b = pts[i], pts[j]
		else
			a, b = arcs[i], arcs[i + n]
		end
		if a and b then
			if fx == 2 then
				if i % 2 == 1 then Render.Line(a, b, color, th) end
			elseif fx == 4 or fx == 12 then
				local k = (i - 1) % (n // 4)
				local span = fx == 4 and n // 12 or 1
				if k < span or k >= n // 4 - span then Render.Line(a, b, color, th + 1.8) end
			elseif fx == 7 or fx == 10 then
				local p, q = pts[i], pts[j]
				if p and q then
					local dx, dy = q.x - p.x, q.y - p.y
					for m = 0, steps - 1 do
						local t, jitter, size = m / steps, 0, th + 0.7
						if fx == 10 then
							local seed = (i * 73 + m * 41 + i * i * 7) % 101
							t = (m + seed / 101) / steps
							jitter, size = (seed % 11) - 5, 0.85 + (seed % 5) * 0.18
						end
						local x = p.x + dx * t + unit[i][1] * jitter
						local y = p.y + dy * t + unit[i][2] * jitter
						if x >= 0 and x <= w and y >= 0 and y <= h then
							Render.FilledCircle(t == 0 and jitter == 0 and p or Vec2(x, y), size, color, 0, 1, 10)
						end
					end
				elseif pts[i] then
					Render.FilledCircle(pts[i], fx == 7 and th + 0.7 or 1, color, 0, 1, 10)
				end
			elseif ramp then
				local u = unit[i]
				local k = H.clamp(math.floor(12.5 + 12 * (u[1] * c + u[2] * s)), 0, 24)
				Render.Line(a, b, ramp[k], th + 0.6)
			end
		end
	end
end

function H.draw_world_ring(cx, cy, cz, radius, color, thickness, fx_mode, pkey, frame_id)
	if not (radius and radius > 0 and radius < math.huge) or not color or color.a == 0 then return end
	if R.cam_pos and H.dist2d_xy(R.cam_pos.x, R.cam_pos.y, cx, cy) > radius + 4800 then return end
	local fx = fx_mode or H.resolve_ring_fx()
	if fx < 0 or fx > 12 then fx = 1 end
	local n = radius <= 120 and 24 or radius <= 500 and 48 or radius <= 1200 and 72 or 96
	local unit = R.ring_steps[n]
	if not unit then
		unit = {}
		for i = 1, n do
			local a = (i - 1) * 2 * math.pi / n
			unit[i] = { math.cos(a), math.sin(a) }
		end
		R.ring_steps[n] = unit
	end
	R.ring_world = R.ring_world or {}
	local rec = pkey and R.ring_world[pkey]
	if not rec then
		rec = { x = cx, y = cy, z = cz, rad = radius }
		if pkey then R.ring_world[pkey] = rec end
	elseif rec.x ~= cx or rec.y ~= cy or rec.z ~= cz or rec.rad ~= radius then
		rec.x, rec.y, rec.z, rec.rad = cx, cy, cz, radius
		rec.center = nil
		for k in pairs(rec) do
			if type(k) == "number" then rec[k] = nil end
		end
	end
	rec.seen = frame_id or R.fx_frame
	local full = H.ring_project(rec, unit, radius, 0)
	if full == nil then return end
	local th = thickness or 1.6
	if fx == 0 or fx == 5 then
		H.ring_stroke(n, full, color, fx == 0 and 1 or th + 1)
	elseif fx == 1 or fx == 6 or fx == 11 then
		local soft = fx == 11
		local st = rec.strokes
		if not st or st.fx ~= fx or st.r ~= color.r or st.g ~= color.g or st.b ~= color.b or st.a ~= color.a then
			st = {
				fx = fx, r = color.r, g = color.g, b = color.b, a = color.a,
				c1 = H.panel_alpha(color, soft and 0.10 or 0.20),
				c2 = H.panel_alpha(color, soft and 0.18 or 0.42),
				c3 = soft and H.panel_alpha(color, 0.56) or color,
				c4 = fx == 6 and Color(255, 255, 255, math.floor(color.a * 0.65)) or nil,
			}
			rec.strokes = st
		end
		H.ring_stroke(n, full, st.c1, th + (soft and 13 or 5))
		H.ring_stroke(n, full, st.c2, th + (soft and 7 or 2))
		H.ring_stroke(n, full, st.c3, soft and th + 2 or th)
		if fx == 6 then H.ring_stroke(n, full, st.c4, 1) end
	elseif fx == 3 then
		local st = rec.strokes
		if not st or st.fx ~= fx or st.r ~= color.r or st.g ~= color.g or st.b ~= color.b or st.a ~= color.a then
			st = { fx = fx, r = color.r, g = color.g, b = color.b, a = color.a, c1 = H.panel_alpha(color, 0.65) }
			rec.strokes = st
		end
		H.ring_stroke(n, full, color, th)
		local inner = H.ring_project(rec, unit, radius * 0.94, n)
		if inner ~= nil then H.ring_stroke(n, inner, st.c1, th) end
	else
		if fx == 4 or fx == 10 or fx == 12 then
			local st = rec.strokes
			if not st or st.fx ~= fx or st.r ~= color.r or st.g ~= color.g or st.b ~= color.b or st.a ~= color.a then
				st = {
					fx = fx, r = color.r, g = color.g, b = color.b, a = color.a,
					c1 = (fx == 12) and Color(0, 0, 0, math.floor(color.a * 0.72)) or H.panel_alpha(color, 0.46),
				}
				rec.strokes = st
			end
			if fx == 12 then
				H.ring_stroke(n, full, st.c1, th + 2)
				H.ring_stroke(n, full, color, th)
			else
				H.ring_stroke(n, full, st.c1, 1)
			end
		end
		H.ring_marks(n, full, color, th, fx, radius, rec, unit)
	end
end

function H.get_bounty_cycle()
	local dt = H.dota_time(true)
	local b_init, b_int = 0, 240
	local xr = _G and _G["XHelpers"] and _G["XHelpers"].XRune
	if type(xr) == "table" then
		if type(xr.bounty_spawn_initial) == "number" and xr.bounty_spawn_initial >= 0 then
			b_init = xr.bounty_spawn_initial
		end
		if type(xr.bounty_spawn_interval) == "number" and xr.bounty_spawn_interval >= 120 then
			b_int = xr.bounty_spawn_interval
		end
	end
	if dt < 0 then return nil, dt, b_init, b_int end
	if dt < b_init then return -1, dt, b_init, b_int end
	return math.floor((dt - b_init) / b_int), dt, b_init, b_int
end

function H.refresh_rune_spawners(now)
	local ut = state.util
	if not ut then return end
	if not ut.bounty_spawners then ut.bounty_spawners = {} end
	if ut.spawners_scanned_ok then return end
	local tries = ut.spawners_tries or 0
	if tries >= 6 then return end
	local wait_s = (tries < 2) and 5.0 or 15.0
	if tries > 0 and (now - (ut.spawners_scanned_at or -999)) < wait_s and now >= (ut.spawners_scanned_at or 0) then
		return
	end
	ut.spawners_scanned_at = now
	ut.spawners_tries = tries + 1
	if not (Entities and type(Entities.GetAll) == "function" and Entity and type(Entity.GetClassName) == "function") then
		return
	end
	local all_e = Entities.GetAll()
	local found = 0
	for i = 1, #all_e do
		local ent = all_e[i]
		if ent and Entity.GetClassName(ent) == "C_DOTA_Item_RuneSpawner_Bounty" then
			local pos = H.get_pos(ent)
			if pos then
				local dup = false
				for j = 1, #ut.bounty_spawners do
					local sp = ut.bounty_spawners[j]
					if H.dist2d_xy(pos.x, pos.y, sp.x, sp.y) <= 200 then
						dup = true
						break
					end
				end
				if not dup then
					ut.bounty_spawners[#ut.bounty_spawners + 1] = { x = pos.x, y = pos.y, z = pos.z or 128, taken_cycle = nil }
					found = found + 1
				end
			end
		end
	end
	if found > 0 then
		ut.spawners_scanned_ok = true
	end
end

function H.update_rune_memory(me, now)
	if R.live_runes_cache and (now - (R.live_runes_at or -999)) < 0.15 and now >= (R.live_runes_at or 0) then
		return R.live_runes_cache
	end
	R.live_runes_at = now
	local ut = state.util
	if not ut then
		R.live_runes_cache = {}
		return R.live_runes_cache
	end
	if not ut.known_runes then ut.known_runes = {} end
	if not ut.bounty_spawners then ut.bounty_spawners = {} end
	H.refresh_rune_spawners(now)
	local ert = Enum and Enum.RuneType
	local rt_bounty = (ert and ert.DOTA_RUNE_BOUNTY) or 5
	local rt_water = (ert and ert.DOTA_RUNE_WATER) or 7
	local rt_xp = (ert and ert.DOTA_RUNE_XP) or 8
	local cur_b_cyc, dt, b_init, b_int = H.get_bounty_cycle()
	local cur_p_cyc = (dt >= 360) and math.floor((dt - 360) / 120) or nil
	local seen_live = {}
	local live_pts = {}
	if Runes and type(Runes.GetAll) == "function" then
		local runes = Runes.GetAll()
		for i = 1, #runes do
			local rn = runes[i]
			if rn and Entity.IsEntity(rn) and not Entity.IsDormant(rn) then
				local rp = H.get_pos(rn)
				local rtype = (Rune and type(Rune.GetRuneType) == "function") and Rune.GetRuneType(rn) or -1
				if rp and rtype ~= rt_xp then
					local idx = Entity.GetIndex(rn)
					seen_live[idx] = true
					local prev = ut.known_runes[idx]
					if prev and (prev.ent ~= rn or prev.rtype ~= rtype) then prev = nil end
					if rtype == rt_bounty then live_pts[#live_pts + 1] = { x = rp.x, y = rp.y } end
					local cyc = (rtype == rt_bounty) and cur_b_cyc or ((rtype == rt_water) and math.floor(dt / 120) or cur_p_cyc)
					ut.known_runes[idx] = {
						ent = rn,
						idx = idx,
						x = rp.x,
						y = rp.y,
						z = rp.z or 128,
						rtype = rtype,
						seen_at = now,
						live = true,
						cycle = cyc,
					}
					if rtype == rt_bounty then
						local sp = prev and prev.spawner
						if not sp then
							local ox, oy = prev and prev.origin_x or rp.x, prev and prev.origin_y or rp.y
							for j = 1, #ut.bounty_spawners do
								local cand = ut.bounty_spawners[j]
								if H.dist2d_xy(ox, oy, cand.x, cand.y) <= 260 then sp = cand break end
							end
							if not sp and not prev and not ut.spawners_scanned_ok and dt >= math.max(180, b_init + b_int) then
								sp = { x = ox, y = oy, z = rp.z or 128 }
								ut.bounty_spawners[#ut.bounty_spawners + 1] = sp
							end
							ut.known_runes[idx].origin_x, ut.known_runes[idx].origin_y = ox, oy
						end
						ut.known_runes[idx].spawner = sp
						if sp and sp.taken_cycle == cur_b_cyc then sp.taken_cycle = nil end
					end
				end
			end
		end
	end
	local has_fow = (FogOfWar and type(FogOfWar.IsPointVisible) == "function") == true
	for idx, rec in pairs(ut.known_runes) do
		if not seen_live[idx] then
			rec.live = false
			local expired = false
			if rec.rtype == rt_water then
				expired = dt >= 360 or rec.cycle ~= math.floor(dt / 120)
			elseif rec.rtype == rt_bounty then
				expired = (cur_b_cyc == nil) or (rec.cycle ~= cur_b_cyc)
			else
				expired = (cur_p_cyc ~= nil and rec.cycle ~= nil and rec.cycle ~= cur_p_cyc)
			end
			if (not expired) and has_fow then
				local pv = rec.pos_vec
				if not pv then
					pv = Vector(rec.x, rec.y, rec.z or 128)
					rec.pos_vec = pv
				end
				if FogOfWar.IsPointVisible(pv) == true then
					rec.empty_since = rec.empty_since or now
					expired = rec.rtype == rt_bounty or now - rec.empty_since >= 0.35
				else
					rec.empty_since = nil
				end
			else
				rec.empty_since = nil
			end
			if expired then
				ut.known_runes[idx] = nil
			end
		end
	end
	if cur_b_cyc ~= nil and cur_b_cyc >= 0 and (dt - (b_init + cur_b_cyc * b_int)) >= 2.0 and has_fow then
		for j = 1, #ut.bounty_spawners do
			local sp = ut.bounty_spawners[j]
			if sp.taken_cycle ~= cur_b_cyc then
				local spv = sp.pos_vec
				if not spv then
					spv = Vector(sp.x, sp.y, sp.z or 128)
					sp.pos_vec = spv
				end
				if FogOfWar.IsPointVisible(spv) == true then
				local has_live_here = false
				for li = 1, #live_pts do
					if H.dist2d_xy(sp.x, sp.y, live_pts[li].x, live_pts[li].y) <= 260 then
						has_live_here = true
						break
					end
				end
				if not has_live_here then
					sp.taken_cycle = cur_b_cyc
				end
				end
			end
		end
	end
	local out = {}
	for _, rec in pairs(ut.known_runes) do
		out[#out + 1] = {
			idx = rec.idx, ent = rec.ent, spawner = rec.spawner,
			x = rec.x,
			y = rec.y,
			z = rec.z,
			live = rec.live,
			kind = rec.live and "live" or "fog",
			rtype = rec.rtype,
		}
	end
	if cur_b_cyc ~= nil and cur_b_cyc >= 0 then
		for j = 1, #ut.bounty_spawners do
			local sp = ut.bounty_spawners[j]
			if sp.taken_cycle ~= cur_b_cyc then
				local covered = false
				for oi = 1, #out do
					if out[oi].spawner == sp or H.dist2d_xy(sp.x, sp.y, out[oi].x, out[oi].y) <= 260 then
						covered = true
						break
					end
				end
				if not covered then
					out[#out + 1] = {
						x = sp.x,
						y = sp.y,
						z = sp.z or 128,
						live = false,
						kind = "bounty",
						rtype = rt_bounty,
					}
				end
			end
		end
	end
	R.live_runes_cache = out
	return out
end

function H.on_rune_entity_destroy(entity)
	local ut = state.util
	if not ut or not ut.known_runes or not entity then return end
	local idx = Entity.GetIndex(entity)
	local rec = idx and ut.known_runes[idx] or nil
	if not rec or rec.ent ~= entity then return end
	local ert = Enum and Enum.RuneType
	local rt_bounty = (ert and ert.DOTA_RUNE_BOUNTY) or 5
	if rec.rtype ~= rt_bounty and FogOfWar and type(FogOfWar.IsPointVisible) == "function" then
		rec.live, rec.ent, rec.empty_since = false, nil, nil
		R.live_runes_at = -999
		return
	end
	if rec.rtype == rt_bounty and ut.bounty_spawners then
		local cur_b_cyc = H.get_bounty_cycle()
		if cur_b_cyc ~= nil and cur_b_cyc >= 0 and rec.cycle ~= nil and rec.cycle == cur_b_cyc then
			for j = 1, #ut.bounty_spawners do
				local sp = ut.bounty_spawners[j]
				if sp == rec.spawner or (not rec.spawner and H.dist2d_xy(rec.x, rec.y, sp.x, sp.y) <= 300) then
					sp.taken_cycle = rec.cycle
					break
				end
			end
		end
	end
	ut.known_runes[idx] = nil
	R.live_runes_at = -999
end

function H.on_rune_chat_event(data)
	local ut = state.util
	if not ut or not data then return end
	local dcm = Enum and Enum.DotaChatMessage
	local msg_pick = (dcm and dcm.CHAT_MESSAGE_RUNE_PICKUP) or 22
	local msg_bot = (dcm and dcm.CHAT_MESSAGE_RUNE_BOTTLE) or 23
	local msg_bty = (dcm and dcm.CHAT_MESSAGE_BOUNTY) or 109
	local tp = data.type
	if tp ~= msg_pick and tp ~= msg_bot and tp ~= msg_bty then return end
	local ert = Enum and Enum.RuneType
	local rt_bounty = (ert and ert.DOTA_RUNE_BOUNTY) or 5
	local rt_water = (ert and ert.DOTA_RUNE_WATER) or 7
	local rt_xp = (ert and ert.DOTA_RUNE_XP) or 8
	local rt = (tp == msg_bty) and rt_bounty or data.value
	if rt == nil or rt < 0 or rt == rt_xp then return end
	local is_power = (rt == 0 or rt == 1 or rt == 2 or rt == 3 or rt == 4 or rt == 6 or rt == 9)
	if rt ~= rt_bounty and rt ~= rt_water and (not is_power) then return end
	local px, py = nil, nil
	local pid = data.playerid_1
	if pid and pid >= 0 and Heroes and type(Heroes.GetAll) == "function" and Hero and type(Hero.GetPlayerID) == "function" then
		local hs = Heroes.GetAll()
		local now = (GameRules and GameRules.GetGameTime) and GameRules.GetGameTime() or 0
		for i = 1, #hs do
			local h = hs[i]
			if h and (not NPC.IsIllusion(h)) and not (NPC.IsTempestDouble and NPC.IsTempestDouble(h)) then
				if Hero.GetPlayerID(h) == pid then
					if not Entity.IsDormant(h) then
						local hp = H.get_pos(h)
						if hp then px, py = hp.x, hp.y end
					else
						local er = state.enemies and state.enemies[Entity.GetIndex(h)] or nil
						if er and er.last_seen_x and (now - (er.last_seen_at or -99)) <= 4.0 then
							px, py = er.last_seen_x, er.last_seen_y
						end
					end
					break
				end
			end
		end
	end
	if not ut.known_runes then ut.known_runes = {} end
	local cyc = H.get_bounty_cycle()
	local best, best_idx, dist, count, sole = nil, nil, 1400, 0, nil
	local linked = {}
	local function consider(rec, idx)
		count, sole = count + 1, { rec, idx }
		if px and py then
			local d = H.dist2d_xy(px, py, rec.x, rec.y)
			if d <= dist then best, best_idx, dist = rec, idx, d end
		end
	end
	for idx, rec in pairs(ut.known_runes) do
		if rec.rtype == rt and (rt ~= rt_bounty or rec.cycle == cyc) then
			if rec.spawner then linked[rec.spawner] = true end
			consider(rec, idx)
		end
	end
	if rt == rt_bounty and cyc and cyc >= 0 then
		for _, sp in ipairs(ut.bounty_spawners or {}) do
			if sp.taken_cycle ~= cyc and not linked[sp] then consider(sp, nil) end
		end
	end
	if not px and rt ~= rt_water and count == 1 then best, best_idx = sole[1], sole[2] end
	if not best then return end
	if best_idx then ut.known_runes[best_idx] = nil end
	if rt == rt_bounty and cyc and cyc >= 0 then
		local sp = best.spawner or (not best_idx and best)
		if sp then sp.taken_cycle = cyc end
	end
	R.live_runes_at = -999
end

function H.update_rune_alert(now)
	if (now - (state.rune_alert_at or -999)) < 0.25 and now >= (state.rune_alert_at or 0) then
		return
	end
	state.rune_alert_at = now
	if ui.vis_rune_remind and ui.vis_rune_remind:Get() then
		local al = H.next_rune_alert(now)
		if al then
			local sec = math.max(1, math.ceil(al.rem))
			state.rune_alert_cache = { key = al.key, lbl = al.lbl, sec = sec, col = al.col, spawn_at = now + al.rem }
		else
			state.rune_alert_cache = nil
		end
	else
		state.rune_alert_cache = nil
	end
end

function H.next_rune_alert(now)
	local _, dt, b_init, b_int = H.get_bounty_cycle()
	if dt < 15 then return nil end
	local lead = ui.rune_remind_sec and ui.rune_remind_sec:Get() or 15
	local cands = {}
	local th_r = H.panel_theme()
	local pri_r = th_r.primary
	if dt < 240 then
		local nxt_w = (dt < 120) and 120 or 240
		cands[#cands + 1] = { key = "water_" .. nxt_w, lbl = L("arc_rune_water"), rem = nxt_w - dt, col = pri_r }
	else
		local nxt_p = math.ceil(math.max(360, dt) / 120) * 120
		if nxt_p <= dt then nxt_p = nxt_p + 120 end
		cands[#cands + 1] = { key = "power_" .. nxt_p, lbl = L("arc_rune_power"), rem = nxt_p - dt, col = pri_r }
	end
	if ui.bounty_alert:Get() then
		local nxt_b = (dt < b_init) and b_init or (b_init + math.ceil((dt - b_init) / b_int) * b_int)
		if nxt_b <= dt then nxt_b = nxt_b + b_int end
		cands[#cands + 1] = { key = "bounty_" .. nxt_b, lbl = L("arc_rune_bounty"), rem = nxt_b - dt, col = Color(255, 224, 96, 255) }
	end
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

function H.hud_luminance(bg)
	local function linear(v)
		v = v / 255
		if v <= 0.04045 then return v / 12.92 end
		return ((v + 0.055) / 1.055) ^ 2.4
	end
	return linear(bg.r) * 0.2126 + linear(bg.g) * 0.7152 + linear(bg.b) * 0.0722
end

function H.clone_palette(theme)
	if R.clone_colors and R.clone_colors.theme == theme then return R.clone_colors end
	local bg = theme.additional_background
	local base = H.hud_luminance(bg)
	local edge = base >= 0.179 and Color(0,0,0,255) or Color(255,255,255,255)
	local function readable(ink, lum)
		local backdrop = (lum or base) + 0.05
		local original = Color(ink.r, ink.g, ink.b, 255)
		for i = 0, 10 do
			local c = i == 0 and original or H.panel_lerp_col(original, edge, i / 10)
			local fg = H.hud_luminance(c) + 0.05
			if math.max(fg, backdrop) >= 4.5 * math.min(fg, backdrop) then return c end
		end
		return edge
	end
	local primary = readable(theme.primary)
	local normal = readable(theme.active_widgets_text or edge)
	local secondary = theme.primary_widgets_text or normal
	local good = theme.indication_active or Color(140,227,190,255)
	local function wash(ink, amount)
		local light = edge.r == 255
		for i = 4, 1, -1 do
			local mixed = H.panel_lerp_col(bg, ink, amount * i / 4)
			local lum = H.hud_luminance(mixed)
			if (light and lum <= 0.18) or (not light and lum >= 0.175) then return mixed end
		end
		return bg
	end
	local hot = wash(primary, 0.19)
	local route = theme.button_background
	local active = wash(primary, 0.17)
	local jungle = wash(good, 0.17)
	local pressed = H.hud_luminance(hot)
	local colors = {
		theme = theme, bg = bg, text = normal, muted = readable(secondary), accent = primary,
		slot = theme.group_background, farm = readable(good),
		light_slot = H.hud_luminance(theme.group_background or bg) >= 0.179,
		warn = readable(Color(255,183,86,255)), danger = readable(theme.indication_inactive),
		route = route, hot = hot, link = readable(primary, pressed), summary = readable(secondary, pressed),
		active = active, jungle = jungle,
		selected = readable(primary, H.hud_luminance(active)), forest = readable(good, H.hud_luminance(jungle)),
	}
	R.clone_colors = colors
	return colors
end

function H.timer_ink(bg)
	local rgb = bg.r * 65536 + bg.g * 256 + bg.b
	if rgb ~= R.timer_rgb then
		local lum = H.hud_luminance(bg)
		R.timer_rgb = rgb
		R.timer_ink = lum >= 0.179 and Color(0, 0, 0, 255) or Color(255, 255, 255, 255)
	end
	return R.timer_ink
end

function H.rune_guide_visible()
	local cutoff = ui.rune_cutoff_min:Get()
	if cutoff > 0 and H.dota_time() >= cutoff * 60 then return false end
	return not ui.rune_alt_only:Get() or Input.IsKeyDown(Enum.ButtonCode.KEY_LALT, true)
		or Input.IsKeyDown(Enum.ButtonCode.KEY_RALT, true)
end

function H.rune_click_allowed()
	return not ui.rune_view_only:Get() and ui.vis_rune_icon:Get() and ui.rune_click_cast:Get() and H.rune_guide_visible()
		and not Input.IsInputCaptured() and not (Input.IsPopupOpen and Input.IsPopupOpen())
		and not (Menu and Menu.Opened and Menu.Opened())
end

function H.rune_click_valid(hit, me, w, now)
	if not hit.pos or not w or Ability.GetLevel(w) < 1 or now < hit.at or now - hit.at > 0.25 then return false end
	local rec = state.util.known_runes and state.util.known_runes[hit.idx]
	if not rec or not rec.live or rec.ent ~= hit.ent or not Entity.IsEntity(hit.ent) or Entity.IsDormant(hit.ent) then return false end
	local rp, mp = H.get_pos(hit.ent), H.get_pos(me)
	if not rp or not mp then return false end
	return H.dist2d_xy(mp.x, mp.y, hit.pos.x, hit.pos.y) <= H.ability_range(me, w, 900)
		and H.dist2d_xy(rp.x, rp.y, hit.pos.x, hit.pos.y) <= H.ability_sv(w, "rune_pull_radius", 800) - 30
end

function H.timer_position(x, y, w, h)
	local sw, sh = R.scr_w or 1920, R.scr_h or 1080
	x = math.floor(H.clamp(x, 2, sw - w - 2))
	y = math.floor(H.clamp(y, 2, sh - h - 2))
	if not ui.timer_stack:Get() then return x, y end
	local boxes = R.timer_boxes
	if not boxes then boxes = {} R.timer_boxes = boxes end
	local n = R.timer_count or 0
	local bx, by = x, y
	local found = false
	for ring = 0, math.min(8, n + 1) do
		for i = 0, ring * 2 do
			local col = math.ceil(i / 2)
			local tx = x + (i % 2 == 1 and -col or col) * (w + 6)
			if tx >= 2 and tx + w <= sw - 2 then
				local step = (ring - col) * (h + 3)
				for side = 1, step == 0 and 1 or 2 do
					local ty = y + (side == 1 and -step or step)
					if ty >= 2 and ty + h <= sh - 2 then
						local free = true
						for j = 1, n do
							local b = boxes[j]
							if tx < b.x2 + 2 and tx + w + 2 > b.x and ty < b.y2 + 2 and ty + h + 2 > b.y then
								free = false
								break
							end
						end
						if free then bx, by, found = tx, ty, true break end
					end
				end
				if found then break end
			end
		end
		if found then break end
	end
	local b = boxes[n + 1] or {}
	b.x, b.y, b.x2, b.y2 = bx, by, bx + w, by + h
	boxes[n + 1], R.timer_count = b, n + 1
	return bx, by
end

function H.spell_key(id, me)
	if not (Ability and type(Ability.GetKeybind) == "function" and NPC and type(NPC.GetAbility) == "function") then return nil end
	me = me or (Heroes and Heroes.GetLocal and Heroes.GetLocal())
	if not me then return nil end
	local cache = R.spell_keys
	if not cache or cache.hero ~= me then
		cache = { hero = me }
		R.spell_keys = cache
	end
	local now, item = os.clock(), cache[id]
	if item and now >= item.at and now - item.at < 0.25 then return item.key end
	local ab = NPC.GetAbility(me, id)
	local key = ab and Ability.GetKeybind(ab)
	if type(key) == "string" and not key:find("%c") then
		key = key:match("^%s*(.-)%s*$"):upper():gsub("^KEY_", ""):gsub("^MOUSE_?(%d+)$", "M%1")
		if key == "" or key == "NONE" or key == "UNBOUND" or key == "UNASSIGNED" or key == "INVALID" or key == "UNKNOWN" or key == "N/A" then key = nil end
	else
		key = nil
	end
	item = item or {}
	item.at, item.key = now, key
	cache[id] = item
	return key
end

function H.hud_image(tex, pos, size, tint, radius, corners)
	if not tex or size.x <= 0 or size.y <= 0 then return end
	local cache = R.hud_ratios
	if not cache then cache = {} R.hud_ratios = cache end
	local ratio = cache[tex]
	if not ratio and Render.ImageSize then
		local pixels = Render.ImageSize(tex)
		if pixels and pixels.x > 0 and pixels.y > 0 then
			ratio = pixels.x / pixels.y
			cache[tex] = ratio
		end
	end
	local fit = ratio and (size.x / size.y) / ratio or 1
	local u = (1 - math.min(1, fit)) * 0.5
	local v = (1 - math.min(1, 1 / fit)) * 0.5
	Render.Image(tex, pos, size, tint, radius or 0, corners or Enum.DrawFlags.RoundCornersAll, Vec2(u,v), Vec2(1-u,1-v), 0)
end

function H.timer_badge(key, text, sample, x, y, accent, anchor, badge_icon)
	local fs, style = ui.timer_size:Get(), ui.timer_style:Get()
	local bg = style == 1 and Color(18, 19, 23, 255) or H.panel_theme().main_background
	local ink = H.timer_ink(bg)
	local opacity = math.floor(255 * ui.timer_alpha:Get() / 100 + 0.5)
	local fill = Color(bg.r, bg.g, bg.b, opacity)
	local ts = H.text_size(R.font_b, fs, text)
	local spell = badge_icon ~= nil or style ~= 2 and (key == "fld" or key == "spk")
	local icon, bind
	if badge_icon and type(badge_icon) ~= "string" then
		icon = badge_icon
	elseif spell then
		local path = badge_icon or (key == "fld" and "panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c" or "panorama/images/spellicons/arc_warden_spark_wraith_png.vtex_c")
		icon = H.img(path)
		if not icon then
			local id = path:match("/spellicons/(arc_warden_[%w_]+)_png%.vtex_c$")
			if id then bind = H.spell_key(id) end
		end
	end
	local inset = icon and fs + 4 or bind and math.ceil(H.text_size(R.font_b, fs, bind).x) + 4 or 0
	local w = math.max(math.ceil(ts.x), H.fixed_timer_w(key, R.font_b, fs, sample)) + (style == 2 and 8 or 12) + inset
	local h = math.ceil(ts.y) + (style == 2 and 4 or 6)
	local sw, sh = R.scr_w or 1920, R.scr_h or 1080
	if anchor == "cursor" then
		if x + w > sw - 4 then x = x - w - 36 end
		if y + h > sh - 4 then y = y - h - 36 end
		x, y = H.clamp(x, 4, sw - 4 - w), H.clamp(y, 4, sh - 4 - h)
	elseif anchor == "bottom" then
		x, y = H.clamp(x - w * 0.5, 2, sw - w - 2), H.clamp(y - h, 2, sh - h - 2)
	else
		local ox = math.floor(H.clamp(x - w * 0.5, 2, sw - w - 2))
		local oy = math.floor(H.clamp(y - (anchor == "lens" and h or anchor == "lock" and 0 or h * 0.5), 2, sh - h - 2))
		x, y = H.timer_position(ox, oy, w, h)
	end
	x, y = math.floor(x), math.floor(y)
	H.panel_fill(x, y, w, h, fill, 4)
	if style == 2 then
		H.panel_fill(x + 1, y + 3, 2, h - 6, Color(accent.r, accent.g, accent.b, 245), 1)
	else
		Render.Rect(Vec2(x, y), Vec2(x + w, y + h), Color(accent.r, accent.g, accent.b, 230), 4, Enum.DrawFlags.RoundCornersAll, 1)
	end
	if icon or bind then
		local iy = math.floor(y + (h - fs) * 0.5)
		if icon then
			H.hud_image(icon, Vec2(x + 4, iy), Vec2(fs, fs), Color(255,255,255,255), 3)
		else
			Render.Text(R.font_b, fs, bind, Vec2(x + 4, iy), ink)
		end
	end
	local tx, ty = math.floor(x + (w + inset - ts.x) * 0.5), math.floor(y + (h - ts.y) * 0.5)
	if opacity < 230 then
		local v = 255 - ink.r
		Render.Text(R.font_b, fs, text, Vec2(tx, ty + 1), Color(v, v, v, 180))
	end
	Render.Text(R.font_b, fs, text, Vec2(tx, ty), ink)
end

function H.spark_timer_text(arm, life)
	if arm > 0 then return string.format(L("arc_hud_sec_fmt"), math.max(0.1, arm)) end
	return string.format(L("arc_hud_sec_int_fmt"), math.max(0, math.ceil(life)))
end

function H.hud_tween(a, key, target, time, duration, initial)
	local v = a[key]
	if not v then
		local x = initial or target
		v = { from = x, value = x, goal = target, start = time }
		a[key] = v
	end
	if v.goal ~= target then
		v.from, v.goal, v.start = v.value, target, time
	end
	if v.value ~= target then
		local p = (time - v.start) / duration
		if p >= 1 or p < 0 then v.value = target
		else v.value = v.from + (target - v.from) * (p * p * (3 - 2 * p)) end
	end
	return v.value
end

function H.hud_swap(a, key, time, duration)
	if a.key ~= key then
		a.change = a.key and time or nil
		a.key = key
	end
	if not a.change then return 1 end
	local p = (time - a.change) / duration
	if p >= 1 or p < 0 then a.change = nil return 1 end
	return 1 - (1 - p) * (1 - p)
end

function H.ensure_clone_hud()
	H.ensure_render()
	if R.clone_hud_font then return end
	local flags = Enum.FontCreate.FONTFLAG_ANTIALIAS
	local medium = Render.LoadFont("MuseoSansEx", flags, 500)
	local icons = Render.LoadFont("FontAwesomeEx", flags, 400)
	R.clone_hud_font = medium and medium ~= -1 and medium or R.font_n
	R.clone_hud_icons = icons and icons ~= -1 and icons or R.font_b
end

function H.clone_hud_glyph(glyph, x, y, w, h, color, size, inline)
	local fs = math.max(6, math.floor(size + 0.5))
	local dims = H.text_size(R.clone_hud_icons, fs, glyph)
	if inline then y = y - math.max(1, math.floor(fs / 12 + 0.5)) end
	Render.Text(R.clone_hud_icons, fs, glyph, Vec2(math.floor(x + (w - dims.x) * 0.5 + 0.5), math.floor(y + (h - dims.y) * 0.5 + 0.5)), color)
end

function H.clone_hud_text(text, fs, x, y, width, row_h, color, align, fit_height)
	if not text or width < 1 then return end
	local font = R.clone_hud_font
	fs = math.floor(fs + 0.5)
	local ts = H.text_size(font, fs, text)
	if fit_height then
		while fs > 5 and ts.y > row_h do
			fs = fs - 1
			ts = H.text_size(font, fs, text)
		end
	end
	if ts.x > width then
		fs = math.max(math.floor(fs * 0.82), math.floor(fs * width / ts.x))
		text = H.fit_text(font, fs, text, width)
		ts = H.text_size(font, fs, text)
	end
	local dx = align == "right" and width - ts.x or (align == "center" and (width - ts.x) * 0.5 or 0)
	Render.Text(font, fs, text, Vec2(math.floor(x + dx + 0.5), math.floor(y + (row_h - ts.y) * 0.5 + 0.5)), color)
end

function H.clone_target_hero(me, clone)
	local target = state.clone_hud_target
	if not target then
		local marked, _, partner = H.combo_marker(me, clone)
		if partner then target = marked end
	end
	return target and Entity.IsNPC(target) and Entity.IsAlive(target) and not Entity.IsDormant(target) and Entity.IsHero(target) and NPC.GetUnitName(target)
end

function H.clone_hud_mode(me, clone, now, theme, skin)
	if not clone then
		local farm_on = H.is_clone_farm_active and H.is_clone_farm_active()
		local key_on = ui.farm_key and ui.farm_key:IsToggled()
		if ui.td_policy:Get() == 2 and not key_on then
			return L("arc_hud_r_manual"), "\u{f2f9}", skin and skin.accent or Color(170, 181, 199, 255)
		end
		if farm_on then
			return L("arc_hud_farm_on"), "\u{f724}", skin and skin.farm or Color(140, 227, 190, 255)
		end
		if ui.idle_mode and ui.idle_mode:Get() == 2 and state.hud and state.hud.farm_paused_auto then
			return L("arc_hud_farm_off"), "\u{f2f9}", skin and skin.warn or Color(255, 206, 131, 255)
		end
		return L("arc_hud_panel_absent"), "\u{f2f9}", skin and skin.accent or Color(170, 181, 199, 255)
	end
	local mode = state.clone_mode_str
	if mode == "COMBO" then
		local hero = H.clone_target_hero(me, clone)
		local art = hero and H.img("panorama/images/heroes/icons/" .. hero .. "_png.vtex_c")
		return L("arc_hud_panel_combo"), "\u{f71d}", skin and skin.accent or Color(206, 176, 255, 255), art
	end
	if mode == "AUTO FARM" then return L("arc_hud_panel_farm"), "\u{f724}", skin and skin.farm or Color(140, 227, 190, 255) end
	if mode == "SPLIT" then return L("arc_hud_panel_split"), "\u{f101}", skin and skin.accent or Color(206, 176, 255, 255) end
	if mode == "PUSH" then return L("arc_hud_panel_push"), "\u{f70c}", skin and skin.warn or Color(255, 206, 131, 255) end
	if mode == "RETREAT" then return L("arc_hud_panel_retreat"), "\u{f3ed}", skin and skin.danger or Color(255, 141, 135, 255) end
	if mode == "IDLE" and ui.idle_mode:Get() == 0 then return L("arc_hud_panel_idle"), "\u{f880}", skin and skin.muted or Color(213, 217, 227, 255) end
	local label, color, sample = H.clone_status_label(mode, now, theme, skin)
	if skin then
		if mode == "LAST STAND" or mode == "BLOCK" then color = skin.danger
		elseif mode == "SAVE" then color = skin.farm
		elseif mode == "MANUAL" or mode == "RUNE" then color = skin.warn
		elseif mode == "DOUBLE FIELD" then color = skin.accent
		elseif mode ~= "IDLE" then color = skin.muted end
	end
	local glyph = (mode == "DOUBLE FIELD" or mode == "LAST STAND" or mode == "BLOCK" or mode == "SAVE") and "\u{f3ed}" or "\u{f880}"
	return label, glyph, color, nil, sample
end

function H.clone_hud_mark(glyph, art, x, y, size, color, alpha, inline)
	if art then
		H.hud_image(art, Vec2(math.floor(x), math.floor(y)), Vec2(size, size), Color(255, 255, 255, math.floor(255 * alpha)))
	else
		H.clone_hud_glyph(glyph, x, y, size, size, H.panel_alpha(color, alpha), size * 0.8, inline)
	end
end

function H.hud_art(a, key, art, x, y, w, h, alpha, time, radius)
	if a[key] ~= art then
		a.previous, a.since, a[key] = a[key], time, art
	end
	local p = a.previous and H.clamp((time - a.since) / 0.16, 0, 1) or 1
	local pos, size = Vec2(math.floor(x), math.floor(y)), Vec2(w, h)
	if p < 1 then
		H.hud_image(a.previous, pos, size, Color(255, 255, 255, math.floor(255 * alpha * (1 - p))), radius or 0)
	else a.previous = nil end
	H.hud_image(art, pos, size, Color(255, 255, 255, math.floor(255 * alpha * p)), radius or 0)
end

function H.clone_badge(me, clone, now)
	local mode = state.clone_mode_str
	local image
	if mode == "COMBO" or mode == "LAST STAND" then
		local hero = H.clone_target_hero(me, clone)
		if hero then image = H.img("panorama/images/heroes/" .. hero .. "_png.vtex_c") end
	elseif mode == "AUTO FARM" or mode == "SPLIT" or mode == "PUSH" then
		image = H.img("panorama/images/econ/tools/mlg_columbus_battle_bonus_png.vtex_c")
	end
	local show_pill = ui.clone_above_timer and ui.clone_above_timer:Get()
	if not image and not show_pill then return end
	local cp = H.get_pos(clone)
	if not cp then return end
	local height = (NPC.GetHealthBarOffset and NPC.GetHealthBarOffset(clone, true)) or 0
	local pos, visible = Render.WorldToScreen(Vector(cp.x, cp.y, cp.z + (height > 0 and height or 185)))
	if not visible then return end
	local scale = R.scr_h / 1080
	local base_y = pos.y - 18 * scale - ui.clone_lift:Get()
	if show_pill then
		H.ensure_clone_hud()
		local tnow = now or (GameRules and GameRules.GetGameTime and GameRules.GetGameTime()) or 0
		local theme = H.panel_theme()
		local skin = H.clone_palette(theme)
		local label, glyph, ink, art = H.clone_hud_mode(me, clone, tnow, theme, skin)
		local rem = H.double_remaining(clone, tnow)
		local txt = label .. " · " .. string.format(L("arc_hud_sec_fmt"), rem)
		local fs = math.max(10, math.floor(12 * scale + 0.5))
		local ph = math.max(16, math.floor(20 * scale + 0.5))
		local pad = math.max(4, math.floor(6 * scale + 0.5))
		local icon_s = math.max(11, math.floor(14 * scale + 0.5))
		local gap = math.max(3, math.floor(4 * scale + 0.5))
		local tw = math.ceil(H.text_size(R.clone_hud_font, fs, txt).x)
		local pw = pad * 2 + icon_s + gap + tw
		local px = math.floor(pos.x - pw * 0.5 + 0.5)
		local py = math.floor(base_y - ph + 0.5)
		local pill_bg = skin.bg
		if (R.panel_blur_strength or 0) > 0.02 and (pill_bg.a or 255) < 224 then
			pill_bg = Color(pill_bg.r, pill_bg.g, pill_bg.b, 224)
		end
		H.panel_fill(px, py, pw, ph, pill_bg, 4 * scale)
		Render.Rect(Vec2(px, py), Vec2(px + pw, py + ph), H.panel_alpha(ink, 0.45), 4 * scale, Enum.DrawFlags.RoundCornersAll, 1)
		H.clone_hud_mark(glyph, art, px + pad, py + (ph - icon_s) * 0.5, icon_s, ink, 1, true)
		H.clone_hud_text(txt, fs, px + pad + icon_s + gap, py, tw + 2, ph, rem <= 3 and skin.danger or skin.text)
		base_y = py - 2 * scale
	end
	if image then
		local w, h = math.floor(45 * scale + 0.5), math.floor(25 * scale + 0.5)
		local x = math.floor(pos.x - w * 0.5 + 0.5)
		local y = math.floor(base_y - h + 0.5)
		H.hud_image(image, Vec2(x, y), Vec2(w, h), Color(255, 255, 255, 255), 5 * scale, Enum.DrawFlags.RoundCornersTop)
	end
end

function H.target_reticle(point, mark, ink)
	local x, y = math.floor(point.x), math.floor(point.y)
	local halo = Color(14, 15, 21, 200)
	if mark == 1 then
		Render.Circle(point, 11, halo, 3.5)
		Render.Circle(point, 11, ink, 1.6)
	end
	for pass = 1, 2 do
		local col, width = pass == 1 and halo or ink, pass == 1 and 4 or 2
		for sign = -1, 1, 2 do
			if mark == 1 then
				Render.Line(Vec2(x + sign * 7, y), Vec2(x + sign * 16, y), col, width)
				Render.Line(Vec2(x, y + sign * 7), Vec2(x, y + sign * 16), col, width)
			else
				local tip = Vec2(x + sign * 13, y)
				Render.Line(Vec2(x + sign * 20, y - 6), tip, col, width)
				Render.Line(Vec2(x + sign * 20, y + 6), tip, col, width)
			end
		end
	end
end

function H.field_already_shown(fields, i)
	local f = fields[i]
	if i == 1 or not f.created_at or (f.caster_idx or 0) <= 0 then return false end
	for j = 1, i - 1 do
		local other = fields[j]
		if f.caster_idx == other.caster_idx and other.created_at and math.abs(f.created_at - other.created_at) <= 0.06
			and math.abs(f.die_time - other.die_time) <= 0.06 and H.dist2d_xy(f.x, f.y, other.x, other.y) <= 4 then return true end
	end
	return false
end

function H.draw_world_visuals(me, clone, now, hide_hud)
	H.ensure_render()
	R.timer_count = 0
	local hits = R.rune_spot_hits or {}
	for i = #hits, 1, -1 do hits[i] = nil end
	R.rune_spot_hits = hits
	R.fx_frame = (R.fx_frame or 0) + 1
	local fid = R.fx_frame
	local theme = H.panel_theme()
	local ac = theme.primary
	local cam = (Humanizer and type(Humanizer.GetClientCameraPos) == "function") and Humanizer.GetClientCameraPos() or nil
	if cam and type(cam.x) == "number" and type(cam.y) == "number" and (math.abs(cam.x) > 1 or math.abs(cam.y) > 1) then
		R.cam_pos = cam
	else
		R.cam_pos = nil
	end
	local timer_sample, spark_sample

	if ui.vis_field and ui.vis_field:Get() and (state.fields == nil or next(state.fields) ~= nil) then
		local f_fx = H.resolve_ring_fx(ui.vis_field_fx)
		local show_fr = ui.vis_field_radius:Get()
		local show_ft = (ui.vis_field_timer == nil) or ui.vis_field_timer:Get()
		local fields = (show_fr or show_ft) and H.active_fields_list(now, 0) or {}
		local field_color = show_fr and H.panel_alpha(ui.vis_field_tint and ui.vis_field_tint:Get() and ui.vis_field_rgb:Get() or ac, 0.80)
		for i = 1, #fields do
			if not H.field_already_shown(fields, i) then
				local f = fields[i]
				local rem = math.max(0, (f.die_time or now) - now)
				local pkey = f.pkey
				if not pkey then
					pkey = "f_" .. tostring(f.ent and Entity.GetIndex(f.ent) or i)
					f.pkey = pkey
				end
				if show_fr then H.draw_world_ring(f.x, f.y, f.z or 128, f.r or 300, field_color, 1.5, f_fx, pkey, fid) end
				if show_ft then
					local sc, vis = Render.WorldToScreen(Vector(f.x, f.y, f.z or 128))
					if vis and sc then
						local txt = string.format(L("arc_hud_sec_fmt"), math.max(0.1, rem))
						timer_sample = timer_sample or string.format(L("arc_hud_sec_fmt"), 8.8)
						H.timer_badge("fld", txt, timer_sample, sc.x, sc.y, ac)
					end
				end
			end
		end
		local mpos = H.get_pos(me)
		if show_fr and mpos and #fields >= 2 then
			local lens = H.find_double_lens(fields, mpos.x, mpos.y)
			if lens then
				local lz = (fields[1] and fields[1].z) or mpos.z or 128
				local sp, vis = Render.WorldToScreen(Vector(lens.mx, lens.my, lz + 15))
				if vis and sp then
					local ok_c = theme.indication_active
					Render.FilledCircle(sp, 5, H.panel_alpha(ok_c, 0.88))
					Render.Circle(sp, 10, H.panel_alpha(ok_c, 0.90), 1.6)
					local lbl = L("arc_hud_lens_lbl")
					H.timer_badge("lens", lbl, lbl, sp.x, sp.y - 14, ok_c, "lens")
				end
			end
		end
	end

	if ui.vis_spark and ui.vis_spark:Get() and (ui.vis_spark_radius:Get() or ui.vis_spark_timer:Get()) then
		local s_fx = H.resolve_ring_fx(ui.vis_spark_fx)
		local show_sr = ui.vis_spark_radius:Get()
		local show_st = (ui.vis_spark_timer == nil) or ui.vis_spark_timer:Get()
		local ids, count = R.spark_ids or {}, 0
		R.spark_ids = ids
		for idx in pairs(state.sparks) do count = count + 1 ids[count] = idx end
		for i = #ids, count + 1, -1 do ids[i] = nil end
		if count > 1 and show_st and ui.timer_stack:Get() then table.sort(ids) end
		local charging, armed
		local spark_tint = show_sr and ui.vis_spark_tint and ui.vis_spark_tint:Get() and ui.vis_spark_rgb:Get()
		local custom_ring = spark_tint and H.panel_alpha(spark_tint, 0.82)
		for i = 1, count do
			local sidx = ids[i]
			local spk = state.sparks[sidx]
			if spk and (spk.die_time or 0) > now then
				local arm = (spk.activate_at or 0) - now
				local col
				if arm > 0 then
					charging = charging or H.panel_lerp_col(ac, Color(255, 196, 82, 255), 0.65, 0.82)
					col = charging
				else
					armed = armed or H.panel_alpha(ac, 0.68)
					col = armed
				end
				if show_sr then
					local spkey = spk.pkey
					if not spkey then
						spkey = "sp_" .. tostring(sidx)
						spk.pkey = spkey
					end
					H.draw_world_ring(spk.x, spk.y, spk.z or 128, spk.r or 375, custom_ring or col, 1.35, s_fx, spkey, fid)
				end
				if show_st then
					local sc, vis = Render.WorldToScreen(Vector(spk.x, spk.y, spk.z or 128))
					if vis and sc then
						local txt = H.spark_timer_text(arm, spk.die_time - now)
						spark_sample = spark_sample or string.format(L("arc_hud_sec_fmt"), 88.8)
						H.timer_badge("spk", txt, spark_sample, sc.x, sc.y, col)
					end
				end
			end
		end
	end

	local show_rings = ui.vis_rune_ring:Get()
	local guide = (ui.vis_rune_line:Get() or ui.vis_rune_icon:Get()) and H.rune_guide_visible()
	if show_rings or guide then
		local w_ab = NPC.GetAbility(me, "arc_warden_magnetic_field")
		local w_lvl = w_ab and (Ability.GetLevel(w_ab) or 0) or 0
		if w_lvl > 0 then
			local pull_r = H.ability_sv(w_ab, "rune_pull_radius", 800)
			local cr = H.ability_range(me, w_ab, 900)
			local mp = H.get_pos(me)
			local allow_click, cooldown, cd_size, field_icon
			local show_line = guide and ui.vis_rune_line:Get()
			local show_icon = guide and ui.vis_rune_icon:Get()
			local r_fx = H.resolve_ring_fx(ui.vis_rune_fx)
			local rune_tint = show_rings and ui.vis_rune_tint and ui.vis_rune_tint:Get() and ui.vis_rune_rgb:Get()
			local mx, my
			if show_icon then mx, my = Input.GetCursorPos() end
			local spots = H.update_rune_memory(me, now) or {}

			for si = 1, #spots do
				local pt = spots[si]
				if mp then
					local d_mr = H.dist2d_xy(mp.x, mp.y, pt.x, pt.y)
					if show_rings or (pt.live and (show_line or show_icon)) then
						local in_self = (d_mr <= pull_r - 35)
						local r_col
						if not pt.live then
							r_col = H.panel_alpha(ac, 0.43)
						elseif in_self then
							r_col = H.panel_alpha(theme.indication_active, 0.80)
						else
							r_col = H.panel_alpha(ac, 0.78)
						end
						if show_rings then
							local r_pk = pt.pkey
							if not r_pk then
								r_pk = pt.idx and ("rn_live_" .. pt.idx) or "rn_" .. tostring(math.floor(pt.x)) .. "_" .. tostring(math.floor(pt.y))
								pt.pkey = r_pk
							end
							H.draw_world_ring(pt.x, pt.y, (pt.z or 128) + 8, pull_r, rune_tint and H.panel_alpha(rune_tint, pt.live and 0.80 or 0.43) or r_col, 1.35, r_fx, r_pk, fid)
						end
						if pt.live and (show_line or show_icon) and d_mr > 140 and d_mr <= pull_r + cr - 65 then
							local dx, dy = pt.x - mp.x, pt.y - mp.y
							local dl = math.max(1, d_mr)
							local cast_step = math.max(0, math.min(cr - 30, d_mr - (pull_r - 65)))
							local cast_z = pt.z or mp.z or 128
							local cast_pos = Vector(mp.x + (dx / dl) * cast_step, mp.y + (dy / dl) * cast_step, cast_z)
							local origin, on_screen = Render.WorldToScreen(cast_pos)
							if show_line and origin and on_screen then
								local sr, vr = Render.WorldToScreen(Vector(pt.x, pt.y, (pt.z or 128) + 12))
								if vr and sr then Render.Line(origin, sr, H.panel_alpha(r_col, 0.70), 1.2) end
							end
							if show_icon then
								local sp, vis = origin, on_screen
								if cast_step < 75 then
									local step = math.min(d_mr * 0.45, 115)
									sp, vis = Render.WorldToScreen(Vector(mp.x + (dx / dl) * step, mp.y + (dy / dl) * step, cast_z))
								end
								if vis and sp then
									if allow_click == nil then
										allow_click = H.rune_click_allowed() and Entity.IsAlive(me) and H.is_ability_ready(me, w_ab, now)
										field_icon = H.img("panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c")
										local cd = not allow_click and Ability.GetCooldown and Ability.GetCooldown(w_ab) or 0
										if cd > 0.05 then
											cooldown = tostring(math.ceil(cd))
											cd_size = H.text_size(R.font_b, 11, cooldown)
										end
									end
									local hs = 12
									local sx = math.floor(H.clamp(sp.x + 0.5, hs + 2, (R.scr_w or 1920) - hs - 2))
									local sy = math.floor(H.clamp(sp.y + 0.5, hs + 2, (R.scr_h or 1080) - hs - 2))
									local hov = allow_click and mx >= sx - hs and mx <= sx + hs and my >= sy - hs and my <= sy + hs
									local bg = cooldown and Color(15, 17, 22, 246) or H.panel_alpha(theme.main_background, hov and 0.98 or 0.92)
									H.panel_fill(sx - hs, sy - hs, hs * 2, hs * 2, bg, 6)
									if field_icon then
										Render.Image(field_icon, Vec2(sx - 9, sy - 9), Vec2(18, 18), Color(255, 255, 255, cooldown and 65 or (hov and 255 or (allow_click and 235 or 162))), 4, Enum.DrawFlags.RoundCornersAll, Vec2(0, 0), Vec2(1, 1), 0)
									end
									if cooldown then
										Render.Text(R.font_b, 11, cooldown, Vec2(math.floor(sx - cd_size.x * 0.5), math.floor(sy - cd_size.y * 0.5)), Color(255, 255, 255, 255))
									elseif not field_icon then
											local label = H.spell_key("arc_warden_magnetic_field", me) or "MF"
											local size = H.text_size(R.font_b, 11, label)
											if size.x > hs * 2 - 4 then
												label = "MF"
												size = H.text_size(R.font_b, 11, label)
											end
											Render.Text(R.font_b, 11, label, Vec2(math.floor(sx - size.x * 0.5), math.floor(sy - size.y * 0.5)), H.timer_ink(bg))
									end
									Render.Rect(Vec2(sx - hs, sy - hs), Vec2(sx + hs, sy + hs), hov and ac or r_col, 6, Enum.DrawFlags.RoundCornersAll, hov and 1.5 or 1.1)
									if allow_click then
										H.panel_fill(sx - 4, sy + hs - 3, 8, 2, ac, 1)
										R.rune_spot_hits[#R.rune_spot_hits + 1] = { x = sx - hs, y = sy - hs, w = hs * 2, h = hs * 2,
											pos = cast_pos, at = now, idx = pt.idx, ent = pt.ent }
									end
								end
							end
						end
					end
				end
			end
		end
	end

	if ui.vis_target and ui.vis_target:Get() then
		local t_fx = H.resolve_ring_fx(ui.vis_target_fx)
		local tgt, mark_main, mark_clone = H.combo_marker(me, clone)
		if tgt and Entity.IsNPC(tgt) and Entity.IsAlive(tgt) and not Entity.IsDormant(tgt) then
			local tp = H.get_pos(tgt)
			local mp = mark_main and H.get_pos(me) or nil
			if tp then
				local st, vt = Render.WorldToScreen(tp)
				local mark = ui.vis_target_mark and ui.vis_target_mark:Get() or 0
				local tint = ui.vis_target_tint and ui.vis_target_tint:Get() and ui.vis_target_rgb:Get() or ac
				if mark == 0 then
					H.draw_world_ring(tp.x, tp.y, tp.z, 66, H.panel_alpha(tint, 0.84), 1.7, t_fx, "tgt", fid)
				elseif mark ~= 3 and vt and st then
					H.target_reticle(st, mark, tint)
				end
				if vt and st and state.capture ~= nil and tgt == state.capture.ent then
					local lbl = L("arc_hud_capture_tag")
					H.timer_badge("capture", lbl, lbl, st.x, st.y + 18, tint, "lock")
				end
				if vt and st and (not ui.vis_target_lines or ui.vis_target_lines:Get()) then
					if mp then
						local sm, vm = Render.WorldToScreen(mp)
						if vm and sm then Render.Line(sm, st, H.panel_alpha(tint, 0.42), 1.2) end
					end
					if mark_clone and clone and Entity.IsNPC(clone) and Entity.IsAlive(clone)
					then
						local cp = H.get_pos(clone)
						local sc, vc = nil, false
						if cp then sc, vc = Render.WorldToScreen(cp) end
						if vc and sc then
							Render.Line(sc, st, H.panel_alpha(tint, 0.55), 1.2)
						end
					end
				end
			end
		end
	end

	if not hide_hud and clone and ui.vis_clone_head:Get() and ui.clone_above:Get() then H.clone_badge(me, clone, now) end

	R.cam_pos = nil
	H.prune_ring_cache(fid)
end

K.clone_rune_icons = {
	"spellicons/rune_doubledamage", "spellicons/rune_haste", "spellicons/rune_invis", "spellicons/rune_arcane",
	"items/bottle_illusion", "spellicons/rune_regen", "spellicons/rune_shield",
}

function H.cursor_rune_icon(key, time)
	if not key then return nil end
	local bounty = key:find("bounty_", 1, true)
	local water = key:find("water_", 1, true)
	local power = key:find("power_", 1, true)
	local phase = math.floor(time / 1.3)
	if bounty and (not (water or power) or phase % 2 == 0) then
		return H.img("panorama/images/hud/icon_gold_psd.vtex_c")
	elseif water then
		return H.img("panorama/images/items/bottle_water_png.vtex_c")
	elseif power then
		local name = K.clone_rune_icons[math.floor(phase / (bounty and 2 or 1)) % #K.clone_rune_icons + 1]
		return H.img("panorama/images/" .. name .. "_png.vtex_c")
	end
end

function H.draw_rune_cursor()
	if not state.is_hero_active or not ui.enable:Get() or (ui.hide_under_menu:Get() and Menu.Opened())
		or Input.IsInputCaptured() or (Input.IsPopupOpen and Input.IsPopupOpen()) then
		R.hud_cursor = nil
		return
	end
	local al = ui.vis_rune_remind:Get() and state.rune_alert_cache
	local clone = ui.vis_clone_head and ui.vis_clone_head:Get() and ui.clone_cursor:Get() and state.clone_ref
	if clone and not (Entity.IsNPC(clone) and Entity.IsAlive(clone)) then clone = nil end
	if not al and not clone and not R.hud_cursor then return end
	local now, time = GameRules.GetGameTime(), os.clock()
	local sec = al and (al.spawn_at and math.ceil(al.spawn_at - now) or al.sec) or 0
	if not clone and sec < 1 and not R.hud_cursor then return end
	H.ensure_clone_hud()
	local a = R.hud_cursor or {}
	R.hud_cursor = a
	local font, fs, height, pad = R.clone_hud_font, 13, 22, 6
	local theme = H.panel_theme()
	local skin = H.clone_palette(theme)
	local white = skin.text
	local text, glyph, color, art, rune_text, image, marker
	local left, right = 0, 0
	if clone then
		local name, sample
		name, glyph, color, art, sample = H.clone_hud_mode(Heroes.GetLocal(), clone, now, theme, skin)
		local rem = H.double_remaining(clone, now)
		local short = ui.clone_mini:Get()
		local prefix = short and "" or name .. " · "
		local fmt = L("arc_hud_sec_fmt")
		text = prefix .. string.format(fmt, rem)
		local measure = (short and "" or (sample or name) .. " · ") .. string.format(fmt, 88.8)
		left = 21 + math.ceil(math.max(H.text_size(font, fs, text).x, H.text_size(font, fs, measure).x))
		marker = H.hud_swap(a, art or state.clone_mode_str, time, 0.14)
		if rem <= 3 then white = skin.danger end
	end
	if sec >= 1 then
		image = H.cursor_rune_icon(al.key, time)
		local prefix = image and "" or al.lbl .. " "
		local fmt = L("arc_hud_sec_int_fmt")
		rune_text = prefix .. string.format(fmt, sec)
		right = (image and 20 or 0) + math.ceil(math.max(H.text_size(font, fs, rune_text).x, H.text_size(font, fs, prefix .. string.format(fmt, 88)).x))
	end
	local visible = left + right > 0
	local fade = H.hud_tween(a, "visible", visible and 1 or 0, time, visible and 0.14 or 0.12, 0)
	if not visible and fade <= 0 then R.hud_cursor = nil return end
	local cw = H.hud_tween(a, "clone", left, time, 0.17, 0)
	local rw = H.hud_tween(a, "rune", right, time, 0.17, 0)
	local sep = H.hud_tween(a, "divider", left > 0 and right > 0 and 9 or 0, time, 0.17, 0)
	local sw, sh = R.scr_w or 1920, R.scr_h or 1080
	local width = math.min(sw - 8, math.floor(2 * pad + cw + sep + rw + 0.5))
	if fade < 0.005 or width <= 2 * pad then return end
	local mx, my = Input.GetCursorPos()
	local dx, dy = 30, 32
	local extent = math.max(width, left + right + 2 * pad + (left > 0 and right > 0 and 9 or 0))
	if mx + dx + extent > sw - 5 then a.flip_x = true
	elseif mx + dx + extent < sw - 26 then a.flip_x = false end
	if my + dy + height > sh - 6 then a.flip_y = true
	elseif my + dy + height < sh - 22 then a.flip_y = false end
	local x = math.floor(H.clamp(a.flip_x and mx - dx - width or mx + dx, 4, sw - width - 4))
	local y = math.floor(H.clamp(a.flip_y and my - dy - height or my + dy, 4, sh - height - 5))
	local pill_bg = skin.bg
	if (R.panel_blur_strength or 0) > 0.02 and (pill_bg.a or 255) < 224 then
		pill_bg = Color(pill_bg.r, pill_bg.g, pill_bg.b, 224)
	end
	H.panel_fill(x, y, width, height, H.panel_alpha(pill_bg, fade), 5)
	x = x + pad
	if left > 0 then
		a.name, a.glyph, a.ink, a.icon, a.label_w, a.white = text, glyph, color, art, left, white
	elseif cw > 1 and a.label_w then
		text, glyph, color, art, left, white, marker = a.name, a.glyph, a.ink, a.icon, a.label_w, a.white, 1
	end
	if right > 0 then
		a.count, a.rune_icon, a.rune_w = rune_text, image, right
	elseif rw > 1 and a.rune_w then
		rune_text, image, right = a.count, a.rune_icon, a.rune_w
	end
	if left > 0 and cw > 1 then
		local opacity = math.min(fade, cw / left, a.clone.goal == 0 and (cw / left) ^ 2 or 1)
		local clip = cw + 0.5 < left
		if clip then Render.PushClip(Vec2(x, y), Vec2(x + cw, y + height), false) end
		H.clone_hud_mark(glyph, art, x, y + 2, 18, color, opacity * (0.45 + 0.55 * marker), true)
		H.clone_hud_text(text, fs, x + 21, y, left - 21, height, H.panel_alpha(white, opacity))
		if clip then Render.PopClip() end
	end
	x = x + cw
	if sep > 1 then H.panel_fill(x + sep * 0.5, y + 4, 1, 14, H.panel_alpha(skin.text, 0.024 * sep * fade), 0) end
	x = x + sep
	if right > 0 and rw > 1 then
		local opacity = math.min(fade, rw / right, a.rune.goal == 0 and (rw / right) ^ 2 or 1)
		local clip = rw + 0.5 < right
		if clip then Render.PushClip(Vec2(x, y), Vec2(x + rw, y + height), false) end
		if image then
			H.hud_art(a, "rune_art", image, x, y + 2, 17, 17, opacity, time)
			x = x + 20
		end
		H.clone_hud_text(rune_text, fs, x, y, right - (image and 20 or 0), height, H.panel_alpha(skin.text, opacity))
		if clip then Render.PopClip() end
	else
		a.rune_art, a.previous = nil, nil
	end
end


function H.hud_contains(r, x, y)
	return r and x >= r.x and x <= r.x + r.w and y >= r.y and y <= r.y + r.h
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
	if not H.rune_click_allowed() then return true end
	local hits = R.rune_spot_hits or {}
	if #hits == 0 then return true end
	local mx, my = Input.GetCursorPos()
	local hud = state.hud
	if H.hud_contains(hud.cpanel_rect, mx, my) or H.hud_contains(hud.route_shield or hud.cpanel_fd_rect, mx, my)
		or H.hud_contains(hud.cpanel_fd_tog_rect, mx, my) or H.hud_contains(hud.kb_rect, mx, my) then return true end
	for i = #hits, 1, -1 do
		local h = hits[i]
		if mx >= h.x and mx <= h.x + h.w and my >= h.y and my <= h.y + h.h then
			local me = Heroes.GetLocal()
			local w_ab = me and NPC.GetAbility(me, "arc_warden_magnetic_field") or nil
			local now_rk = GameRules.GetGameTime()
			if me and Entity.IsAlive(me) and H.rune_click_valid(h, me, w_ab, now_rk) and H.is_ability_ready(me, w_ab, now_rk) then
				local cpos = h.pos and H.ground_pos(h.pos.x, h.pos.y) or nil
				if cpos and H.cast_pos(me, w_ab, cpos, now_rk, "rune_click", nil) then
					H.record_rune_pull(h.pos.x, h.pos.y, now_rk, false)
					state.util.rune_spot_captured = true
					return false
				end
			end
			return true
		end
	end
	return true
end

function H.clone_status_label(mode_str, now, theme, skin)
	local th = theme or H.panel_theme()
	if mode_str == "COMBO" then return L("arc_hud_st_combo"), Color(245, 96, 96, 255) end
	if mode_str == "DOUBLE FIELD" then return L("arc_hud_st_dfield"), th.primary end
	if mode_str == "AUTO FARM" then return L("arc_hud_st_farm"), th.indication_active end
	if mode_str == "SPLIT" then return L("arc_hud_panel_split"), th.indication_active end
	if mode_str == "PUSH" then return L("arc_hud_st_push"), Color(255, 198, 72, 255) end
	if mode_str == "MANUAL" then
		local mrem = math.max(0, (state.clone_manual_until or 0) - (now or 0))
		local lbl = mrem > 0.1 and (L("arc_hud_st_manual") .. " " .. string.format(L("arc_hud_sec_int_fmt"), math.ceil(mrem))) or L("arc_hud_st_manual")
		return lbl, Color(255, 188, 92, 255), L("arc_hud_st_manual") .. " " .. string.format(L("arc_hud_sec_int_fmt"), 88)
	end
	if mode_str == "RETREAT" then return L("arc_hud_st_retreat"), Color(255, 138, 86, 255) end
	if mode_str == "LAST STAND" then return L("arc_hud_st_laststand"), Color(255, 92, 68, 255) end
	if mode_str == "SAVE" then return L("arc_hud_st_save"), th.indication_active end
	if mode_str == "BLOCK" then return L("arc_hud_st_block"), Color(255, 102, 140, 255) end
	if mode_str == "RUNE" then return L("arc_hud_st_rune"), Color(255, 224, 96, 255) end
	if mode_str == "IDLE" then
		local m = ui.idle_mode:Get()
		if ui.farm_key:IsToggled() then return L("arc_hud_wait_farm"), skin and skin.farm or th.indication_active end
		if m == 0 then return L("arc_im_manual"), skin and skin.muted or th.primary_widgets_text end
		if m == 1 then return L("arc_hud_mode_escort"), skin and skin.muted or th.primary_widgets_text end
		if state.hud.farm_paused_auto then return L("arc_hud_mode_farm_paused"), skin and skin.warn or Color(255, 188, 92, 255) end
		local left = ui.idle_delay:Get() - math.max(0, now - (state.farm.idle_since or now))
		if left > 0 then
			return string.format(L("arc_farm_in"), math.ceil(left * 10) / 10), skin and skin.muted or th.primary_widgets_text, string.format(L("arc_farm_in"), 88.8)
		end
		return L("arc_hud_wait_farm"), skin and skin.farm or th.indication_active
	end
	return L("arc_hud_st_dead"), th.section_group_text
end

function H.selected_hud_unit(me, clone)
	if not me then return nil end
	local pl = Players.GetLocal()
	if not pl then return nil end
	local sel = Player.GetSelectedUnits(pl)
	if type(sel) ~= "table" or #sel == 0 then return nil end
	local u = sel[1]
	if u ~= me and (not clone or u ~= clone) then return nil end
	if R.lower_hud_panel then
		local clk = os.clock()
		if R.lower_hud_vis == nil or not R.lower_hud_vis_at or clk < R.lower_hud_vis_at or (clk - R.lower_hud_vis_at) >= 0.10 then
			R.lower_hud_vis_at = clk
			R.lower_hud_vis = (not R.lower_hud_panel:IsValid()) or R.lower_hud_panel:IsVisible()
		end
		if not R.lower_hud_vis then
			return nil
		end
	end
	return u
end

function H.refresh_inv_rects(scr, now)
	local hom = _G and _G["HudOverlayManager"]
	local has_hom_val = type(hom) == "table" and type(hom.is_inventory_slot_panel_valid) == "function"
	local cached_n = 0
	if R.inv_panels then
		for slot = 0, 5 do
			if R.inv_panels[slot] then cached_n = cached_n + 1 end
		end
	end
	local full_cache = cached_n == 6
	local same_res = (R.inv_rects_w == scr.x and R.inv_rects_h == scr.y)
	if same_res then
		local ttl = full_cache and 2.5 or 1.5
		if (now >= (R.inv_rects_at or 0)) and (now - (R.inv_rects_at or 0) < ttl) then return end
		if full_cache then
			local all_ok = (not R.lower_hud_panel) or R.lower_hud_panel:IsValid()
			if all_ok then
				for slot = 0, 5 do
					local cp = R.inv_panels[slot]
					if not cp or not cp:IsValid() or (has_hom_val and not hom:is_inventory_slot_panel_valid(slot)) then
						all_ok = false
						break
					end
					if cp:IsVisible() then
						local b = cp:GetBounds()
						if b and b.w and b.w > 12 and b.h > 12 and b.x >= 0 and b.x < scr.x and b.y >= 0 and b.y < scr.y then
							local rec = R.inv_rects[slot]
							if rec then
								rec.x, rec.y, rec.w, rec.h = b.x, b.y, b.w, b.h
							else
								R.inv_rects[slot] = { x = b.x, y = b.y, w = b.w, h = b.h }
							end
						else
							all_ok = false
							break
						end
					else
						all_ok = false
						break
					end
				end
			end
			if all_ok then
				R.inv_rects_at = now
				return
			end
		end
	end
	R.inv_rects_at = now
	R.inv_rects_w = scr.x
	R.inv_rects_h = scr.y
	R.inv_rects = {}
	R.inv_panels = {}
	R.inv_badge_cache_at = -999
	local has_hom = type(hom) == "table" and type(hom.GetInventorySlotPanel) == "function"
	local hud = (has_hom and type(hom.lower_hud_panel) == "function" and hom:lower_hud_panel())
		or ((Panorama and type(Panorama.GetPanelByPath) == "function")
			and Panorama.GetPanelByPath({ "DotaHud", "Hud", "HUDElements", "lower_hud" }) or nil)
	R.lower_hud_panel = hud
	for slot = 0, 5 do
		local name = "inventory_slot_" .. slot
		local p = (has_hom and hom:GetInventorySlotPanel(slot)) or nil
		if not (p and p:IsValid()) then
			p = (hud and hud:FindChildTraverse(name)) or (Panorama and Panorama.GetPanelByName and Panorama.GetPanelByName(name, false)) or nil
		end
		if p and p:IsValid() and p:IsVisible() then
			local b = p:GetBounds()
			if b and b.w and b.w > 12 and b.h > 12 and b.x >= 0 and b.x < scr.x and b.y >= 0 and b.y < scr.y then
				R.inv_rects[slot] = { x = b.x, y = b.y, w = b.w, h = b.h }
				R.inv_panels[slot] = p
			end
		end
	end
end

function H.inv_badge_state(info, rules, is_clone)
	if not info or not rules then return false, false end
	if info.blink then
		local m = rules[info.w] and rules[info.w]:Get() or 0
		local listed = rules.use_items and rules.use_items:Get("item_blink") == true
		local on = listed and (m ~= 3)
		return on, on and (not is_clone) and (m == 2)
	elseif info.item then
		return ((rules[info.w] or ui[info.w]):Get(info.item) == true), false
	end
	return ((rules[info.w] or ui[info.w]):Get() == true), false
end

function H.draw_inventory_badges(me, clone, scr, now, passive)
	local hits = R.inv_hits
	if not hits then
		hits = {}
		R.inv_hits = hits
	else
		for i = #hits, 1, -1 do hits[i] = nil end
	end
	if not (ui.inv_badges and ui.inv_badges:Get()) then return end
	local hud_u = H.selected_hud_unit(me, clone)
	if not hud_u then return end
	local rules = H.combat_ui(hud_u)
	local is_clone_hud = (clone ~= nil and hud_u == clone) or (state.clone_ref ~= nil and hud_u == state.clone_ref)
	H.ensure_render()
	H.refresh_inv_rects(scr, now)
	local need_cache = (R.inv_badge_unit ~= hud_u)
		or R.inv_badge_rules ~= rules
		or (not R.inv_badge_cache_at)
		or (now - R.inv_badge_cache_at) >= 0.10
		or now < R.inv_badge_cache_at
	if need_cache then
		R.inv_badge_unit = hud_u
		R.inv_badge_rules = rules
		R.inv_badge_cache_at = now
		local nc = {}
		for slot = 0, 5 do
			local it = NPC.GetItemByIndex(hud_u, slot)
			if it then
				local inm = Ability.GetName(it) or ""
				local info = K.HUD_INV_ITEMS[inm]
				if info and (rules[info.w] or ui[info.w]) then
					local is_on, clone_only = H.inv_badge_state(info, rules, is_clone_hud)
					local sp = R.inv_panels and R.inv_panels[slot]
					local sp_vis = (sp ~= nil) and sp:IsValid() and sp:IsVisible()
					nc[slot] = { info = info, on = is_on, clone_only = clone_only, item_nm = inm, vis = sp_vis }
				end
			end
		end
		R.inv_badge_cache = nc
	end
	if not R.inv_badge_cache or next(R.inv_badge_cache) == nil then return end
	local th = H.panel_theme()
	local accent = th.primary
	local fsz = math.max(9, math.floor(scr.y / 102))
	local cur_lang = (localization and type(localization.GetLanguage) == "function") and localization.GetLanguage() or "en"
	local lc = R.inv_lbl_cache
	if not lc or lc.fsz ~= fsz or lc.lang ~= cur_lang then
		local on_l = L("arc_badge_on")
		local off_l = L("arc_badge_off")
		local cl_l = L("arc_badge_clone")
		local on_t = H.text_size(R.font_b, fsz, on_l)
		local off_t = H.text_size(R.font_b, fsz, off_l)
		local cl_t = H.text_size(R.font_b, fsz, cl_l)
		lc = {
			fsz = fsz,
			lang = cur_lang,
			on_lbl = on_l,
			off_lbl = off_l,
			cl_lbl = cl_l,
			on_tsz = on_t,
			off_tsz = off_t,
			cl_tsz = cl_t,
			bw_fixed = math.max(30, math.floor(math.max(on_t.x, off_t.x) + 10)),
		}
		R.inv_lbl_cache = lc
	end
	local on_lbl, off_lbl, bw_fixed = lc.on_lbl, lc.off_lbl, lc.bw_fixed
	local ctrl_req = ui.inv_ctrl and ui.inv_ctrl:Get()
	local ctrl_down = ctrl_req and H.ctrl_held()
	local lalt, ralt = Enum.ButtonCode.KEY_LALT, Enum.ButtonCode.KEY_RALT
	local alt_down = Input.IsKeyDown and ((lalt and Input.IsKeyDown(lalt, true)) or (ralt and Input.IsKeyDown(ralt, true))) or false
	local mx, my = Input.GetCursorPos()
	if R.inv_swallow_up and (os.clock() - math.max(R.inv_last_at or 0, R.inv_press and R.inv_press.at or 0)) > 1.0 and not Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
		R.inv_swallow_up = false
		R.inv_press = nil
	end
	for slot = 0, 5 do
		local b = R.inv_rects[slot]
		local entry = R.inv_badge_cache[slot]
		if b and entry and entry.vis ~= false then
			local info = entry.info
			local is_on = entry.on
			local cl_only = entry.clone_only == true
			local lbl = cl_only and lc.cl_lbl or (is_on and on_lbl or off_lbl)
			local tsz = cl_only and lc.cl_tsz or (is_on and lc.on_tsz or lc.off_tsz)
			local bw = cl_only and math.min(math.max(12, math.floor(b.w - 2)), math.max(bw_fixed, math.floor(tsz.x + 8))) or bw_fixed
			local draw_lbl, draw_tsz = lbl, tsz
			if cl_only and tsz.x > bw - 2 then
				draw_lbl = H.fit_text(R.font_b, fsz, lbl, math.max(8, bw - 2))
				draw_tsz = H.text_size(R.font_b, fsz, draw_lbl)
			end
			local bh = math.max(16, math.floor(tsz.y + 5))
			local bx = math.floor(b.x + b.w - bw - 1)
			local by = math.floor(b.y + 1)
			local bx_hit = math.max(b.x, bx - 2)
			local by_hit = math.max(b.y, by - 2)
			local bw_hit = math.min(b.x + b.w - bx_hit, bw + 4)
			local bh_hit = math.min(b.y + b.h - by_hit, bh + 4)
			local full_slot = ctrl_req
			local hx, hy, hw, hh
			if full_slot then
				hx, hy, hw, hh = b.x, b.y, b.w, b.h
			else
				hx, hy, hw, hh = bx_hit, by_hit, bw_hit, bh_hit
			end
			local hov = not passive and not alt_down and (not ctrl_req or ctrl_down) and (mx >= hx and mx <= hx + hw and my >= hy and my <= hy + hh)
			H.panel_fill(bx, by, bw, bh, H.panel_alpha(th.main_background, 0.92), 3)
			if cl_only then
				H.panel_fill(bx, by, bw, bh, H.panel_alpha(accent, 0.08), 3)
			elseif is_on then
				H.panel_fill(bx, by, bw, bh, H.panel_alpha(accent, 0.16), 3)
			end
			Render.Rect(Vec2(bx, by), Vec2(bx + bw, by + bh), hov and accent or (cl_only and H.panel_alpha(accent, 0.36) or (is_on and H.panel_alpha(accent, 0.58) or th.outline)), 3, Enum.DrawFlags.RoundCornersAll, 1.0)
			local txt_col = cl_only and H.panel_lerp_col(accent, th.primary_widgets_text, 0.45) or (is_on and accent or th.primary_widgets_text)
			Render.Text(R.font_b, fsz, draw_lbl, Vec2(bx + math.floor((bw - draw_tsz.x) * 0.5), by + math.floor((bh - draw_tsz.y) * 0.5)), txt_col)
			if not passive and (not ctrl_req or ctrl_down) then
				hits[#hits + 1] = { x = hx, y = hy, w = hw, h = hh, slot = slot, info = info, unit = hud_u, rules = rules, item_nm = entry.item_nm, clone_only = cl_only }
			end
		end
	end
end

function H.toggle_blink_badge(mode, rules)

	local items, id = (rules or ui).use_items, "item_blink"
	local listed = items:Get(id) == true
	local legacy_off = mode:Get() == 3
	local want = legacy_off or not listed
	if listed ~= want then
		items:Set(id, want)
		if (items:Get(id) == true) ~= want and type(items.List) == "function" then

			local enabled, found = {}, false
			for _, name in ipairs(items:List() or {}) do
				if name == id then
					found = true
					if want then enabled[#enabled + 1] = id end
				elseif items:Get(name) == true then
					enabled[#enabled + 1] = name
				end
			end
			if found then items:Set(enabled) end
		end
	end

	if legacy_off and items:Get(id) == true and mode:Get() == 3 then mode:Set(0) end
	return items:Get(id) == true and mode:Get() ~= 3
end

function H.inv_badges_on_key(data, in_menu)
	if not state.is_hero_active or not data then return true end
	if not (ui.inv_badges and ui.inv_badges:Get()) then
		R.inv_press = nil
		R.inv_swallow_up = false
		return true
	end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	local lalt, ralt = Enum.ButtonCode.KEY_LALT, Enum.ButtonCode.KEY_RALT
	local alt_now = Input.IsKeyDown and ((lalt and Input.IsKeyDown(lalt, true)) or (ralt and Input.IsKeyDown(ralt, true))) or false
	local popup = Input.IsPopupOpen and Input.IsPopupOpen()
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		if R.inv_press then
			if (os.clock() - (R.inv_press.at or 0)) <= 1.0 and (not Input.IsKeyDown or Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true)) then
				return false
			end
			R.inv_press = nil
			R.inv_swallow_up = false
		end
		if alt_now or Input.IsInputCaptured() or popup then return true end
		if not in_menu and Menu and type(Menu.Opened) == "function" and Menu.Opened() then return true end
		if ui.inv_ctrl and ui.inv_ctrl:Get() and not H.ctrl_held() then return true end
		local hits = R.inv_hits or {}
		if #hits == 0 then return true end
		local mx, my = Input.GetCursorPos()
		for i = 1, #hits do
			local h = hits[i]
			local hx, hy, hw, hh = h.x, h.y, h.w, h.h
			if mx >= hx and mx <= hx + hw and my >= hy and my <= hy + hh then
				local me = Heroes.GetLocal()
				local cl = (state.clone_ref and Entity.IsNPC(state.clone_ref) and Entity.IsAlive(state.clone_ref)) and state.clone_ref or nil
				local cur_u = H.selected_hud_unit(me, cl)
				local cur_it = (cur_u and h.slot ~= nil) and NPC.GetItemByIndex(cur_u, h.slot) or nil
				local cur_nm = cur_it and (Ability.GetName(cur_it) or "") or ""
				local rules = H.combat_ui(cur_u)
				if cur_u ~= nil and cur_u == h.unit and cur_nm == h.item_nm then
					R.inv_swallow_up = true
					if h.rules and rules ~= h.rules then
						R.inv_press = nil
						R.inv_badge_cache_at = -999
						return false
					end
					R.inv_press = { slot = h.slot, unit = h.unit, item_nm = h.item_nm, rules = h.rules, info = h.info, at = os.clock() }
					return false
				end
			end
		end
		return true
	end
	if data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_UP then return true end
	if not R.inv_press and not R.inv_swallow_up then
		R.inv_badge_cache_at = -999
		return true
	end
	local press = R.inv_press
	R.inv_press = nil
	R.inv_swallow_up = false
	if not press then return false end
	if alt_now or Input.IsInputCaptured() or popup then return false end
	if not in_menu and Menu and type(Menu.Opened) == "function" and Menu.Opened() then return false end
	if ui.inv_ctrl and ui.inv_ctrl:Get() and not H.ctrl_held() then return false end
	local hits = R.inv_hits or {}
	local mx, my = Input.GetCursorPos()
	for i = 1, #hits do
		local h = hits[i]
		local hx, hy, hw, hh = h.x, h.y, h.w, h.h
		if h.slot == press.slot and h.unit == press.unit and h.item_nm == press.item_nm and h.rules == press.rules
			and mx >= hx and mx <= hx + hw and my >= hy and my <= hy + hh then
			local me = Heroes.GetLocal()
			local cl = (state.clone_ref and Entity.IsNPC(state.clone_ref) and Entity.IsAlive(state.clone_ref)) and state.clone_ref or nil
			local cur_u = H.selected_hud_unit(me, cl)
			local cur_it = (cur_u and h.slot ~= nil) and NPC.GetItemByIndex(cur_u, h.slot) or nil
			local cur_nm = cur_it and (Ability.GetName(cur_it) or "") or ""
			local rules = H.combat_ui(cur_u)
			if cur_u ~= nil and cur_u == press.unit and cur_nm == press.item_nm and (not press.rules or rules == press.rules) then
				local clk = os.clock()
				local wkey = h.info.item or h.info.w
				local same_w = (R.inv_last_w == wkey and R.inv_last_rules == rules)
				if (clk - (R.inv_last_at or 0)) >= (same_w and 0.16 or 0.06) then
					local w = rules[h.info.w] or ui[h.info.w]
					if w then
						local new_on
						if h.info.blink then
							new_on = H.toggle_blink_badge(w, rules)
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
							R.inv_badge_cache[h.slot].clone_only = (h.info.blink and new_on and (cur_u ~= cl) and ((w:Get() or 0) == 2)) == true
						end
						R.inv_badge_cache_at = -999
						R.inv_last_at = clk
						R.inv_last_w = wkey
						R.inv_last_rules = rules
						H.log_dbg("INV BADGE " .. tostring(wkey) .. " -> " .. tostring(new_on))
						return false
					end
				end
			end
			R.inv_badge_cache_at = -999
			break
		end
	end
	return false
end

function H.hud_editing()
	return ui.hud_edit:Get() and not ui.hide_under_menu:Get() and Menu and Menu.Opened and Menu.Opened()
end

function H.kb_default_pos(cp, scr, w, h)
	local x = math.floor(scr.x * 0.02)
	local y = math.min(math.floor(scr.y * 0.56), scr.y - h - 6)
	if cp and x < cp.x + cp.w and x + w > cp.x and y < cp.y + (cp.full_h or cp.h) + 8 and y + h > cp.y then
		local below = cp.y + (cp.full_h or cp.h) + 8
		if below + h <= scr.y - 6 then
			y = below
		elseif cp.x + cp.w + w + 14 <= scr.x then
			x = cp.x + cp.w + 8
		elseif cp.y >= h + 14 then
			y = cp.y - h - 8
		end
	end
	return x, y
end

function H.flush_hud_axes(force)
	local pending = R.pending_axes
	if not pending or (not force and Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true)) then return end
	for key, coord in pairs(pending) do H.upd_kv_set(key, tostring(coord)) end
	R.pending_axes = nil
end

function H.hud_place_axis(name, widget, key, span)
	local hud = state.hud
	local cache = name .. "_percent"
	local p = widget:Get()
	span = math.max(1, span - 12)
	if hud[cache] == nil or (hud[cache .. "_span"] ~= span and hud[cache] == p) then
		local value = H.clamp(math.floor((hud[name] - 6) * 100 / span + 0.5), 0, 100)
		if p ~= value then widget:Set(value) end
		hud[cache] = value
		hud[cache .. "_span"] = span
	elseif hud[cache] ~= p then
		hud[cache] = p
		hud[name] = 6 + math.floor(span * p / 100 + 0.5)
		hud[cache .. "_span"] = span
		if name == "kb_x" or name == "kb_y" then hud.kb_auto_place = false end
		R.pending_axes = R.pending_axes or {}
		R.pending_axes[key] = hud[name]
	end
end

function H.hud_menu_area(mx, my)
	if Input.IsInputCaptured() or (Input.IsPopupOpen and Input.IsPopupOpen()) then return false end
	if not Menu.Pos or not Menu.Size then return false end
	local pos, size = Menu.Pos(), Menu.Size()
	if not pos or not size or size.x <= 0 or size.y <= 0 then return false end
	return mx < pos.x or mx > pos.x + size.x or my < pos.y or my > pos.y + size.y
end

function H.hud_menu_drag(data)
	local mx, my = Input.GetCursorPos()
	local allowed = not ui.hide_under_menu:Get() and H.hud_menu_area(mx, my)
	local edit = H.hud_editing()
	if data.key == Enum.ButtonCode.KEY_MOUSE1 and data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP and R.inv_press then
		if allowed and not edit then
			return H.inv_badges_on_key(data, true)
		end
		R.inv_press = nil
		R.inv_swallow_up = false
		return false
	end
	if not allowed or data.event ~= Enum.EKeyEvent.EKeyEvent_KEY_DOWN then return true end
	if data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if not edit and H.inv_badges_on_key(data, true) == false then return false end
	local hud = state.hud
	local kb = hud.kb_rect
	if H.hud_contains(kb, mx, my) then
		hud.kb_drag = { ox = mx - kb.x, oy = my - kb.y, editing = edit, menu = true }
		return false
	end
	if not edit then return H.clone_panel_on_key(data, true) end
	local r = hud.cpanel_rect
	if H.hud_contains(r, mx, my) then
		hud.cpanel_drag = { ox = mx - r.x, oy = my - r.y, editing = true, menu = true }
		return false
	end
	return true
end

function H.poll_panel_input(open)
	local hud = state.hud
	if not open then
		hud.menu_lmb = nil
		if not Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
			local had_menu_press = hud.menu_press ~= nil
			if had_menu_press then hud.menu_press, hud.cpanel_btn_down = nil, false end
			if (R.inv_swallow_up or R.inv_press)
				and (had_menu_press or (os.clock() - math.max(R.inv_last_at or 0, R.inv_press and R.inv_press.at or 0)) > 1.0) then
				R.inv_swallow_up, R.inv_press = false, nil
			end
		end
		return
	end
	local down = Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true)
	if down and hud.menu_lmb == false and not hud.menu_press then
		local data = { key = Enum.ButtonCode.KEY_MOUSE1, event = Enum.EKeyEvent.EKeyEvent_KEY_DOWN }
		hud.menu_press = H.hud_menu_drag(data) == false
	elseif not down and hud.menu_lmb then
		if hud.menu_press then
			H.hud_menu_drag({ key = Enum.ButtonCode.KEY_MOUSE1, event = Enum.EKeyEvent.EKeyEvent_KEY_UP })
		end
		hud.menu_press, hud.cpanel_btn_down, R.inv_swallow_up, R.inv_press = nil, false, false, nil
	end
	hud.menu_lmb = down
end

function H.clone_slot_bounds(s, bar_w, gap)
	local pitch = (bar_w + gap) / 6
	local left = math.floor((s - 1) * pitch + 0.5)
	return left, math.floor(s * pitch + 0.5) - gap - left
end

function H.clone_item_slots(clone, now)
	if not clone then R.clone_items = nil return nil, false end
	local cache = R.clone_items
	if not cache or cache.unit ~= clone then
		cache = { unit = clone, slots = {}, at = -999 }
		R.clone_items = cache
	end
	if now < cache.at or now - cache.at >= 0.10 then
		cache.at, cache.any = now, false
		for slot = 1, 6 do
			local it = NPC.GetItemByIndex(clone, slot - 1)
			local nm = it and Ability.GetName(it)
			if nm and nm ~= "" then
				local rec = cache.slots[slot] or {}
				if rec.nm ~= nm or not rec.tex then
					rec.nm = nm
					rec.short = nm:gsub("^item_", ""):sub(1, 2):upper()
					rec.tex = H.img("panorama/images/items/" .. nm:gsub("^item_", "") .. "_png.vtex_c")
					rec.max_charges = nm == "item_hand_of_midas" and 2 or (Item and Item.GetInitialCharges and Item.GetInitialCharges(it)) or 0
				end
				rec.ready = now + (Ability.GetCooldown(it) or 0)
				rec.ch = (Item and Item.GetCurrentCharges and Item.GetCurrentCharges(it)) or 0
				if nm == "item_hand_of_midas" then rec.ch = math.max(rec.ch, (Ability.GetCurrentCharges and Ability.GetCurrentCharges(it)) or 0) end
				cache.slots[slot], cache.any = rec, true
			else
				cache.slots[slot] = nil
			end
		end
	end
	return cache.slots, cache.any
end

function H.clone_readiness(me, clone, now, skin)
	if clone then
		local rem = H.double_remaining(clone, now)
		return string.format(L("arc_hud_sec_fmt"), rem), rem <= 3 and skin.warn or skin.text
	end
	local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
	if not ult or Ability.GetLevel(ult) <= 0 then return end
	local cd = Ability.GetCooldown(ult)
	if cd > 0 then return string.format(L("arc_hud_sec_int_fmt"), math.ceil(cd)), skin.muted end
	if Entity.IsAlive(me) then
		local mana = NPC.GetMana(me)
		if mana < Ability.GetManaCost(ult) then return L("arc_hud_no_mana"), skin.warn end
		if Ability.IsCastable(ult, mana) then return end
	end
	return L("arc_hud_blocked"), skin.muted
end

function H.draw_clone_items(a, items, now, time, x, y, w, sc, shown, skin)
	local pad, gap, slot_h = math.floor(5 * sc + 0.5), math.floor(3 * sc + 0.5), math.floor(25 * sc + 0.5)
	local bar_w = w - pad * 2
	local iy = y + math.floor(2 * sc + 0.5)
	local opacity = math.min(1, shown * 1.15)
	for slot = 1, 6 do
		local offset, sw = H.clone_slot_bounds(slot, bar_w, gap)
		local ix = x + pad + offset
		local item = items and items[slot]
		local m = a[slot] or {}
		a[slot] = m
		H.panel_fill(ix, iy, sw, slot_h, H.panel_alpha(skin.slot, opacity), 3 * sc)
		local visible = H.hud_tween(m, "presence", item and 1 or 0, time, 0.13)
		local alpha = opacity * visible
		if item then
			local cd = math.max(0, math.ceil(item.ready - now))
			local dim = cd > 0 and item.ch <= 0
			local tint = H.hud_tween(m, "dim", dim and 0.39 or 1, time, 0.14)
			if item.tex then
				H.hud_art(m, "tex", item.tex, ix, iy, sw, slot_h, tint * alpha, time, 3 * sc)
			else m.tex, m.previous = nil, nil end
			local count = item.max_charges or 0
			local pips = count >= 2 and count <= 4
			local caption = cd > 0 and tostring(cd) or (not item.tex and item.short)
			local dots_h = math.floor(8 * sc + 0.5)
			local charge_h = math.floor(slot_h * 0.48)
			if caption then
				local upper = slot_h - (pips and dots_h or item.ch > 0 and charge_h or 0)
				if skin.light_slot or (item.tex and item.ch > 0) then H.panel_fill(ix, iy, sw, upper, Color(0,0,0,math.floor(162*alpha)), 2 * sc) end
				H.clone_hud_text(caption, 12 * sc, ix, iy, sw, upper, Color(255,255,255,math.floor(255 * alpha)), "center", true)
			end
			if pips then
				local step = math.min(8 * sc, (sw - 4 * sc) / count)
				local dx = ix + (sw - count * step) * 0.5
				local dy = iy + slot_h - dots_h
				H.panel_fill(dx - sc, dy, count * step + 2 * sc, 7 * sc, Color(9,10,14,math.floor(245 * alpha)), 4 * sc)
				for i=1,count do
					local ink = i <= item.ch and (item.nm == "item_hand_of_midas" and Color(79, 235, 131, 255) or Color(255, 207, 85, 255)) or Color(80, 84, 94, 255)
					Render.FilledCircle(Vec2(dx + (i - 0.5) * step, dy + 3.5 * sc), 2.5 * sc, H.panel_alpha(ink, alpha))
				end
			elseif item.ch > 0 then
				local count_text = tostring(item.ch)
				local charge_y = iy + slot_h - charge_h
				local strip = math.min(sw, math.ceil(H.text_size(R.clone_hud_font, math.floor(9 * sc + 0.5), count_text).x + 4 * sc))
				H.panel_fill(ix + sw - strip, charge_y, strip, charge_h, Color(8,10,14,math.floor(202*alpha)), 2 * sc)
				H.clone_hud_text(count_text, 9 * sc, ix + sw - strip, charge_y, strip, charge_h, Color(255,207,85,math.floor(255 * alpha)), "center", true)
			end
		elseif m.tex and visible > 0 then
			H.hud_art(m, "tex", m.tex, ix, iy, sw, slot_h, alpha * (m.dim and m.dim.value or 1), time, 3 * sc)
		else m.tex, m.previous, m.dim = nil, nil, nil end
	end
end

function H.draw_clone_route(a, time, x, y, w, sc, height, reveal, interactive, mx, my, skin)
	local hud = state.hud
	local route_h = math.floor(20 * sc + 0.5)
	local pad = math.floor(6 * sc + 0.5)
	local open = hud.farm_drawer_open
	local toggle = hud.cpanel_fd_tog_rect or {}
	toggle.x, toggle.y, toggle.w, toggle.h = x, y, w, route_h
	hud.cpanel_fd_tog_rect = toggle
	local hover = interactive and H.hud_contains(toggle, mx, my)
	local lit = H.hud_tween(a, "route_hover", (hover or open) and 1 or 0, time, 0.12)
	local bg = H.panel_lerp_col(skin.route,skin.hot,lit)
	Render.FilledRect(Vec2(x,y), Vec2(x+w,y+route_h), bg, 6 * sc * (1 - reveal), Enum.DrawFlags.RoundCornersBottom or Enum.DrawFlags.RoundCornersAll)
	local auto, top, mid, bot, jungle = ui.farm_tp_auto:Get(), ui.farm_tp_top:Get(), ui.farm_tp_mid:Get(), ui.farm_tp_bot:Get(), ui.farm_jungle:Get()
	local rlang = (localization and type(localization.GetLanguage) == "function") and localization.GetLanguage() or "en"
	local rkey = (auto and 1 or 0) + (top and 2 or 0) + (mid and 4 or 0) + (bot and 8 or 0) + (jungle and 16 or 0)
	local summary = a.summary_text
	if (not summary) or a.summary_mask ~= rkey or a.summary_lang ~= rlang then
		local parts = {}
		if auto then parts[1] = L("arc_hud_fd_auto")
		elseif top and mid and bot then parts[1] = L("arc_hud_fd_lanes")
		else
			if top then parts[#parts+1] = L("arc_hud_fd_top") end
			if mid then parts[#parts+1] = L("arc_hud_fd_mid") end
			if bot then parts[#parts+1] = L("arc_hud_fd_bot") end
		end
		if jungle then parts[#parts+1] = L("arc_hud_fd_jgl") end
		summary = #parts > 0 and table.concat(parts, #parts > 2 and "/" or " + ") or L("arc_hud_fd_off")
		a.summary_text, a.summary_mask, a.summary_lang = summary, rkey, rlang
	end
	local accent, muted = skin.link, skin.summary
	local title = L("arc_hud_fd_route")
	local title_w = math.min(60 * sc, math.ceil(H.text_size(R.clone_hud_font, math.floor(11 * sc + 0.5), title).x) + sc)
	H.clone_hud_glyph("\u{f4d7}", x + pad, y, 11 * sc, route_h, accent, 10 * sc, true)
	H.clone_hud_text(title, 11 * sc, x + pad + 14 * sc, y, title_w, route_h, accent)
	local sx = x + pad + 18 * sc + title_w
	local right = x + w - pad
	local blend = H.hud_swap(a.summary, summary, time, 0.19)
	H.clone_hud_text(summary, 11 * sc, sx, y, right - sx - 12 * sc, route_h, H.panel_lerp_col(accent, muted, blend), "right")
	local cx, cy = right - 4 * sc, math.floor(y + route_h * 0.5)
	local angle = math.pi * reveal
	local cs, sn = math.cos(angle) * sc, math.sin(angle) * sc
	local apex = Vec2(cx - 1.7 * sn, cy + 1.7 * cs)
	for sign=-1,1,2 do
		Render.Line(Vec2(cx + sign * 3.5 * cs + 1.7 * sn, cy + sign * 3.5 * sn - 1.7 * cs), apex, accent, 1.5 * sc)
	end
	hud.cpanel_fd_rect, hud.cpanel_fd_btns, hud.route_shield = nil, nil, nil
	if height <= 0 then return end
	local dy = y + route_h
	local drawer = a.drawer
	drawer.x, drawer.y, drawer.w, drawer.h = x, dy, w, height
	hud.route_shield = drawer
	local btns = a.buttons
	if not btns then
		btns = {
			{ id = "auto", key = "arc_hud_fd_auto", mark = "\u{f0d0}" },
			{ id = "top", key = "arc_hud_fd_top", mark = "\u{f062}" },
			{ id = "mid", key = "arc_hud_fd_mid", mark = "\u{f061}" },
			{ id = "bot", key = "arc_hud_fd_bot", mark = "\u{f063}" },
			{ id = "jgl", key = "arc_hud_fd_jgl", mark = "\u{f724}" },
		}
		a.buttons = btns
	end
	local ready = open and reveal >= 0.98
	if ready then hud.cpanel_fd_rect, hud.cpanel_fd_btns = drawer, btns end
	if reveal < 1 then Render.PushClip(Vec2(x,dy),Vec2(x+w,dy+height),true) end
	local bh = math.floor(38 * sc + 0.5)
	local pitch = (w - pad * 2 - 5 * sc) / 5
	local by = dy + math.floor((4 - 4 * (1 - reveal)) * sc + 0.5)
	for i, b in ipairs(btns) do
		local bx = x + pad + math.floor((i - 1) * pitch + (i == 5 and 5 * sc or 0) + 0.5)
		local bw = math.floor(pitch + 0.5) - math.max(1, math.floor(2 * sc))
		b.x, b.y, b.w, b.h = bx, by, bw, bh
		b.act = (i == 1 and auto) or (i == 5 and jungle) or (not auto and ((i == 2 and top) or (i == 3 and mid) or (i == 4 and bot)))
		b.soft = auto and i > 1 and i < 5
		local over = ready and interactive and H.hud_contains(b, mx, my)
		local hot = H.hud_tween(b, "hover", over and 1 or 0, time, 0.11)
		local active = H.hud_tween(b, "on", b.act and 1 or 0, time, 0.15)
		local alpha = H.clamp((reveal - (i - 1) * 0.05) / 0.8, 0, 1)
		local selected = i == 5 and skin.forest or skin.selected
		local ink = H.panel_lerp_col(H.panel_lerp_col(skin.muted,skin.text,hot),selected,active,alpha)
		if active > 0 then
			H.panel_fill(bx,by,bw,bh,H.panel_alpha(i == 5 and skin.jungle or skin.active, active * alpha),5 * sc)
			Render.Rect(Vec2(bx,by),Vec2(bx+bw,by+bh),H.panel_alpha(selected,0.34 * active * alpha),5 * sc,Enum.DrawFlags.RoundCornersAll,1)
		end
		if hot > 0 then H.panel_fill(bx,by,bw,bh,H.panel_alpha(skin.text,hot * 0.08 * (1 - active) * alpha),5 * sc) end
		if i == 5 then H.panel_fill(bx - 4 * sc,by + 6 * sc,1,26 * sc,H.panel_alpha(skin.text,0.13 * alpha),0) end
		H.clone_hud_glyph(b.mark,bx,by + (3 - hot) * sc,bw,18 * sc,ink,14 * sc)
		H.clone_hud_text(L(b.key),10 * sc,bx,by + 21 * sc,bw,14 * sc,ink,"center")
	end
	if reveal < 1 then Render.PopClip() end
end

function H.clear_clone_hits(hud)
	hud.cpanel_drag, hud.cpanel_rect, hud.cpanel_farm_rect = nil, nil, nil
	hud.cpanel_fd_tog_rect, hud.cpanel_fd_rect, hud.cpanel_fd_btns = nil, nil, nil
	hud.cpanel_x_percent, hud.cpanel_y_percent, hud.route_shield = nil, nil, nil
end

function H.draw_clone_panel(me, clone, scr, now)
	local hud = state.hud
	local enabled = ui.clone_panel and ui.clone_panel:Get()
	if not enabled and not R.clone_motion then H.clear_clone_hits(hud) return end
	local time = os.clock()
	local a = R.clone_motion or { drawer = {}, summary = {}, mode = {} }
	R.clone_motion = a
	local presence = H.hud_tween(a,"presence",enabled and 1 or 0,time,enabled and 0.18 or 0.14,0)
	if not enabled or presence < 1 then H.clear_clone_hits(hud) end
	if presence <= 0 then
		if not enabled then R.clone_items, R.clone_motion, R.clone_layout = nil, nil, nil end
		return
	end
	H.ensure_clone_hud()
	if clone and not (Entity.IsNPC(clone) and Entity.IsAlive(clone)) then clone = nil end
	local theme = H.panel_theme()
	local sc = H.clamp(ui.clone_panel_scale:Get() * 0.01, 0.75, 1.5)
	local vitals = clone and ui.cp_vitals:Get()
	local w, header, pad = math.floor(224 * sc + 0.5), math.ceil((vitals and 40 or 26) * sc), math.floor(7 * sc + 0.5)
	local show_route = ui.hud_farm_ctrl:Get()
	if show_route and hud.farm_drawer_open == nil then hud.farm_drawer_open = H.upd_kv_get("hud_fdraw","0") == "1" end
	local items, has_items = H.clone_item_slots(ui.cp_items:Get() and (clone or me) or nil, now)
	local show_items = H.hud_tween(a,"items",has_items and 1 or 0,time,0.17)
	local open = show_route and hud.farm_drawer_open
	local reveal = H.hud_tween(a,"route",open and 1 or 0,time,open and 0.21 or 0.16)
	local bar = H.hud_tween(a,"bar",show_route and 1 or 0,time,0.16)
	local drawer_h = math.floor(46 * sc * reveal + 0.5)
	local h = header + math.floor(31 * sc * show_items + 0.5)
	local bar_h = math.floor(20 * sc + 0.5)
	local extra_h = math.floor((bar_h + drawer_h) * bar + 0.5)
	local full_h = h + extra_h
	if hud.cpanel_btn_down and time - (hud.cpanel_click_at or 0) > 1 and not Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
		hud.cpanel_btn_down = false
	end
	if state.hud.cpanel_x == nil then
		local sx = tonumber(H.upd_kv_get("hud_cp_x", ""))
		local sy = tonumber(H.upd_kv_get("hud_cp_y", ""))
		state.hud.cpanel_x = sx or math.floor(scr.x * 0.02)
		state.hud.cpanel_y = sy or math.floor(scr.y * 0.42)
	end
	if H.hud_editing() and not state.hud.cpanel_drag then
		H.hud_place_axis("cpanel_x", ui.hud_px, "hud_cp_x", scr.x - w)
		H.hud_place_axis("cpanel_y", ui.hud_py, "hud_cp_y", scr.y - h - extra_h)
	else
		state.hud.cpanel_x_percent, state.hud.cpanel_y_percent = nil, nil
	end
	if state.hud.cpanel_drag then
		if (not state.hud.cpanel_drag.editing or H.hud_editing()) and (not state.hud.cpanel_drag.menu or Menu.Opened()) and Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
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
	local frame = R.clone_layout or hud.cpanel_rect or {}
	frame.x, frame.y, frame.w, frame.h, frame.full_h = px, py, w, h, full_h
	hud.cpanel_rect = frame
	local mx, my = Input.GetCursorPos()
	local interactive = presence == 1 and not hud.cpanel_drag and not Input.IsInputCaptured() and not (Input.IsPopupOpen and Input.IsPopupOpen())
		and (not Menu.Opened() or H.hud_menu_area(mx,my))
	local white = Color(255,255,255,255)
	local skin = H.clone_palette(theme)
	local visible_h = math.max(1, math.floor(full_h * presence + 0.5))
	H.panel_frame(px, py, w, visible_h, theme, skin.bg, math.min(6 * sc, visible_h / 2), presence, false, presence < 1, true)
	if presence < 1 then Render.PushClip(Vec2(px,py),Vec2(px+w,py+visible_h),false) end
	local label, glyph, ink, art = H.clone_hud_mode(me, clone, now, theme, skin)
	local clock, clock_col = H.clone_readiness(me, clone, now, skin)
	local fs = math.floor(14 * sc + 0.5)
	local row = math.ceil(18 * sc)
	local top = py + math.floor(4 * sc)
	local right = px + w - pad
	local max_clock = math.floor(w * 0.51)
	local clock_w = clock and math.min(max_clock, math.ceil(H.text_size(R.clone_hud_font, fs, clock).x) + 1) or 0
	local button = hud.cpanel_farm_rect or {}
	button.x, button.y, button.w, button.h = px + pad, top, w - pad * 2 - math.max(math.floor(42 * sc),clock_w) - math.ceil(4 * sc), row
	hud.cpanel_farm_rect = button
	local hover = interactive and not H.hud_editing() and H.hud_contains(button,mx,my)
	local hot = H.hud_tween(a,"hover",hover and 1 or 0,time,0.12)
	local absent_k = (ui.td_policy:Get() == 2 and not (ui.farm_key and ui.farm_key:IsToggled())) and "absent_man"
		or (H.is_clone_farm_active() and "absent_farm"
			or (ui.idle_mode and ui.idle_mode:Get() == 2 and state.hud and state.hud.farm_paused_auto and "absent_off" or "absent"))
	local change = H.hud_swap(a.mode, art or (clone and state.clone_mode_str or absent_k),time,0.16)
	local icon = math.floor(15 * sc + 0.5)
	local start = button.x + icon + math.floor(4 * sc)
	if hot > 0 then H.panel_fill(button.x-2,top,button.w+2,row,H.panel_alpha(skin.route,hot),3*sc) end
	H.clone_hud_mark(glyph,art,button.x,top + (row-icon)*0.5,icon,ink,0.58+0.42*change,true)
	H.clone_hud_text(label,fs,start,top,right-clock_w-start-5*sc,row,H.panel_alpha(ink,0.58+0.42*change))
	H.clone_hud_text(clock,fs,right-clock_w,top,clock_w,row,clock_col,"right")
	if a.unit ~= clone then a.hp, a.mp, a.unit = nil, nil, clone end
	if vitals then
		local by = py + math.ceil(25 * sc)
		local bh = header - math.ceil(25 * sc) - math.ceil(3 * sc)
		local cell = math.floor((w - pad * 2 - 4 * sc) / 2)
		for i=1,2 do
			local hp = i == 1
			local value = hp and Entity.GetHealth(clone) or NPC.GetMana(clone)
			local total = hp and Entity.GetMaxHealth(clone) or NPC.GetMaxMana(clone)
			local pct = H.clamp(value / math.max(1,total),0,1)
			local key = hp and "hp" or "mp"
			local prev = a[key]
			local fill = prev and (prev + (pct-prev) * (1-math.exp(-22 * (R.panel_dt or 0.016)))) or pct
			a[key] = fill
			local bx = hp and px + pad or right - cell
			local tone = hp and (pct <= 0.23 and theme.healthbar_enemy or theme.healthbar_ally) or theme.manabar
			H.panel_fill(bx,by,cell,bh,theme.slider_background,bh*0.5)
			if fill * cell >= 0.5 then H.panel_fill(bx,by,cell*fill,bh,tone,math.min(bh,cell*fill)*0.5) end
			local int_v = math.floor(value)
			local ik = hp and "hp_int" or "mp_int"
			local sk = hp and "hp_str" or "mp_str"
			local number = a[sk]
			if a[ik] ~= int_v or not number then
				a[ik] = int_v
				number = tostring(int_v)
				a[sk] = number
			end
			H.clone_hud_text(number,11*sc,bx,by+1,cell,bh,Color(0,0,0,185),"center")
			H.clone_hud_text(number,11*sc,bx,by,cell,bh,white,"center")
		end
	end
	if has_items then a.last_items = items end
	if h > header then
		if show_items < 1 then Render.PushClip(Vec2(px,py+header),Vec2(px+w,py+h),true) end
		H.draw_clone_items(a, a.last_items, now, time, px, py+header, w, sc, show_items, skin)
		if show_items < 1 then Render.PopClip() end
	else a.last_items = nil end
	if extra_h > 0 then
		if bar < 1 then Render.PushClip(Vec2(px,py+h),Vec2(px+w,py+full_h),true) end
		H.draw_clone_route(a,time,px,py+h,w,sc,drawer_h,reveal,interactive and bar == 1,mx,my,skin)
		if bar < 1 then Render.PopClip() end
	end
	if not show_route or bar < 1 then
		hud.cpanel_fd_tog_rect,hud.cpanel_fd_rect,hud.cpanel_fd_btns = nil,nil,nil
		hud.route_shield = nil
	end
	if presence < 1 then Render.PopClip() end
	if not enabled or presence < 1 then H.clear_clone_hits(hud) end
	R.clone_layout = frame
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
			for i = 0, 9 do
				local kv = bc["KEY_PAD_" .. i]
				if type(kv) == "number" and kv > 0 then map[kv] = "NUM" .. i end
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
				{ bc.KEY_UP, "UP" }, { bc.KEY_DOWN, "DOWN" }, { bc.KEY_LEFT, "LEFT" }, { bc.KEY_RIGHT, "RIGHT" },
				{ bc.KEY_HOME, "HOME" }, { bc.KEY_END, "END" }, { bc.KEY_PAGEUP, "PGUP" }, { bc.KEY_PAGEDOWN, "PGDN" },
				{ bc.KEY_INSERT, "INS" }, { bc.KEY_DELETE, "DEL" }, { bc.KEY_BACKSPACE, "BACK" }, { bc.KEY_ENTER, "ENTER" },
				{ bc.KEY_PAD_PLUS, "NUM+" }, { bc.KEY_PAD_MINUS, "NUM-" }, { bc.KEY_PAD_DIVIDE, "NUM/" }, { bc.KEY_PAD_MULTIPLY, "NUM*" },
				{ bc.KEY_PAD_DECIMAL, "NUM." }, { bc.KEY_PAD_ENTER, "NUMENT" }, { bc.KEY_NUMLOCK, "NUM" }, { bc.KEY_ESCAPE, "ESC" },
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
	local m_open = (Menu and Menu.Opened and Menu.Opened()) == true
	local ttl = m_open and 0.65 or 6.0
	if R.kb_umb_cache and (now - (R.kb_umb_probed_at or -999)) < ttl and now >= (R.kb_umb_probed_at or 0) then
		return R.kb_umb_cache
	end
	R.kb_umb_probed_at = now
	if not Menu or type(Menu.Find) ~= "function" then
		R.kb_umb_cache = {}
		return R.kb_umb_cache
	end
	if R.kb_umb_find_fn ~= Menu.Find then
		R.kb_umb_find_fn = Menu.Find
		R.kb_umb_refs = {}
	elseif not R.kb_umb_refs then
		R.kb_umb_refs = {}
	end
	if not R.kb_umb_defs then
		R.kb_umb_defs = {
			{ lk = "arc_kb_u_aggro", mode = "hold", p = { "Creeps", "Main", "Aggro Deaggro", "Main", "Settings", "Aggro Key" }, en = { "Creeps", "Main", "Aggro Deaggro", "Main", "Settings", "Enable" } },
			{ lk = "arc_kb_u_deaggro", mode = "hold", p = { "Creeps", "Main", "Aggro Deaggro", "Main", "Settings", "Deaggro Key" }, en = { "Creeps", "Main", "Aggro Deaggro", "Main", "Settings", "Enable" } },
			{ lk = "arc_kb_u_block", mode = "hold", p = { "Creeps", "Main", "Creep Blocker", "Main", "General", "Key" }, en = { "Creeps", "Main", "Creep Blocker", "Main", "General", "Enable" } },
			{ lk = "arc_kb_u_lasthit" },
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
	local function f_sw(p)
		if not p then return nil end
		return Menu.Find(p[1], p[2], p[3], p[4], p[5], p[6])
	end
	local out = {}
	for i = 1, #R.kb_umb_defs do
		local sp = R.kb_umb_defs[i]
		local w, m, lh = nil, sp.mode, nil
		if sp.lk == "arc_kb_u_lasthit" then
			local c = H.last_hit_bind(now)
			if c and not (c.en and type(c.en.Get) == "function" and c.en:Get() == false) then
				w, m, lh = c.w, H.last_hit_toggle(c) and "toggle" or "hold", c
			end
		else
			local ref = R.kb_umb_refs[i]
			if m_open or (not ref) or ((not ref.w and not ref.fb) and ((now - (ref.at or -999)) >= 30.0 or now < (ref.at or 0))) then
				ref = {
					en = f_sw(sp.en),
					w = f_bind(sp.p),
					fb = sp.fb and f_bind(sp.fb) or nil,
					at = now,
				}
				R.kb_umb_refs[i] = ref
			end
			local enabled = not (ref.en and type(ref.en.Get) == "function" and ref.en:Get() == false)
			if enabled then
				w = ref.w
				if ref.fb and (not w or not H.format_bind_keys(w)) then
					if not w or H.format_bind_keys(ref.fb) then w = ref.fb end
				end
			end
		end
		if w then out[#out + 1] = { id = "u_" .. i, label_key = sp.lk, w = w, mode = m, lh = lh } end
	end
	R.kb_umb_cache = out
	return out
end

function H.refresh_kb_entries(now)
	local lang = localization.GetLanguage()
	local icons = ui.kb_icons:Get()
	local hero_mode, clone_mode = ui.combo_key_mode:Get(), ui.clone_key_mode:Get()
	local spells = ui.kb_spells and ui.kb_spells:Get()
	local hero = spells and Heroes and Heroes.GetLocal and Heroes.GetLocal()
	if R.kb_entries and R.kb_spells == spells and R.kb_spell_hero == hero and R.kb_lang == lang and R.kb_hero_mode == hero_mode and R.kb_clone_mode == clone_mode and R.kb_icons == icons and R.kb_ext == ui.kb_umbrella:Get() and (now - (R.kb_entries_at or -999)) < 0.25 and now >= (R.kb_entries_at or 0) then
		return R.kb_entries
	end
	R.kb_entries_at = now
	R.kb_spells, R.kb_spell_hero = spells, hero
	R.kb_lang, R.kb_icons = lang, icons
	R.kb_hero_mode, R.kb_clone_mode = hero_mode, clone_mode
	R.kb_ext = ui.kb_umbrella:Get()
	local list = {}
	local function add(id, lbl, w, sec, mode, path, lh)
		local keys = H.format_bind_keys(w)
		if keys then
			list[#list + 1] = { id = id, label = lbl, icon = icons and path and H.img(path) or nil, keys = keys, w = w, sec = sec, lh = lh, mode = mode or "hold", hint = (sec == "arc" or lh) and L(mode == "toggle" and "arc_kb_m_toggle" or (mode == "capture" and "arc_kb_m_lock" or "arc_kb_m_hold")) or nil }
		end
	end
	add("combo", L("arc_k_combo"), ui.combo_key, "arc", hero_mode == 1 and "capture" or "hold", "panorama/images/heroes/icons/npc_dota_hero_arc_warden_png.vtex_c")
	add("cl_combo", L("arc_k_clone"), ui.clone_combo_key, "arc", clone_mode == 2 and "capture" or clone_mode == 1 and "toggle" or "hold", "panorama/images/spellicons/arc_warden_tempest_double_png.vtex_c")
	add("dfield", L("arc_k_field"), ui.dfield_key, "arc", "hold", "panorama/images/spellicons/arc_warden_magnetic_field_png.vtex_c")
	add("farm", L("arc_k_farm"), ui.farm_key, "arc", "toggle", "panorama/images/items/quelling_blade_png.vtex_c")
	add("save", L("arc_k_save"), ui.save_me_key, "arc", "hold", "panorama/images/items/sphere_png.vtex_c")
	add("epush", L("arc_k_retreat"), ui.escape_push_key, "arc", "hold", "panorama/images/items/hurricane_pike_png.vtex_c")
	if hero then
		local function spell(id, name)
			local keys = H.spell_key(id, hero)
			if not keys then return end
			local icon = icons and H.img("panorama/images/spellicons/" .. id .. "_png.vtex_c") or nil
			list[#list + 1] = { id = id, label = name, icon = icon, keys = keys, sec = "spell", mode = "spell" }
		end
		spell("arc_warden_flux", "Flux")
		spell("arc_warden_magnetic_field", "Magnetic Field")
		spell("arc_warden_spark_wraith", "Spark Wraith")
		spell("arc_warden_tempest_double", "Tempest Double")
	end
	if ui.kb_umbrella and ui.kb_umbrella:Get() then
		local umb = H.probe_umbrella_binds(now)
		for i = 1, #umb do
			add(umb[i].id, L(umb[i].label_key), umb[i].w, "umb", umb[i].mode, nil, umb[i].lh)
		end
	end
	R.kb_entries = list
	return list
end

function H.draw_keybinds_panel(scr, now)
	local enabled = ui.kb_panel and ui.kb_panel:Get()
	if not enabled then
		state.hud.kb_drag = nil
		state.hud.kb_x_percent, state.hud.kb_y_percent = nil, nil
		state.hud.kb_rect = nil
		R.kb_drawn = 0
		if not R.kb_motion then return end
	end
	local clock = os.clock()
	local motion = R.kb_motion or {}
	R.kb_motion = motion
	local presence = H.hud_tween(motion,"presence",enabled and 1 or 0,clock,enabled and 0.18 or 0.14,0)
	if presence < 1 then state.hud.kb_rect, R.kb_drawn = nil, 0 end
	if presence <= 0 then
		if not enabled then R.kb_motion = nil end
		return
	end
	H.ensure_render()
	local entries = H.refresh_kb_entries(clock)
	local only_active = not H.hud_editing() and ui.kb_only_active and ui.kb_only_active:Get()
	if not R.kb_anim then R.kb_anim = {} end
	local captured = Input.IsInputCaptured()
	local dt_r = (R.panel_dt or 0.016) / 0.14
	local rows, active_cnt, row_n = R.kb_visible or {}, 0, 0
	R.kb_visible = rows
	for i = 1, #entries do
		local e = entries[i]
		local is_tog = (e.mode == "toggle")
		local is_cap = (e.mode == "capture")
		local active
		if e.lh then
			active, is_tog = H.is_umbrella_lh_busy(now, e.lh, captured)
			local mode = is_tog and "toggle" or "hold"
			if e.mode ~= mode then
				e.mode = mode
				e.hint = L(is_tog and "arc_kb_m_toggle" or "arc_kb_m_hold")
				e.scale = nil
			end
		elseif is_cap then
			active = (e.id == "cl_combo" and state.clone_switch ~= nil) or (e.id ~= "cl_combo" and state.capture ~= nil)
		elseif is_tog then
			active = e.w and type(e.w.IsToggled) == "function" and e.w:IsToggled() == true
		else
			active = e.w and not captured and type(e.w.IsDown) == "function" and e.w:IsDown() == true
		end
		if active then active_cnt = active_cnt + 1 end
		local a = H.clamp((R.kb_anim[e.id] or 0) + (active and dt_r or -dt_r), 0, 1)
		if e.lh and not active then a = 0 end
		R.kb_anim[e.id] = a
		if (not only_active) or active or a > 0.03 then
			e.anim, e.is_hold = a * a * (3 - 2 * a), (not is_tog and not is_cap)
			row_n = row_n + 1
			rows[row_n] = e
		end
	end
	for i = #rows, row_n + 1, -1 do rows[i] = nil end
	if only_active and #rows == 0 and not state.hud.kb_drag then
		state.hud.kb_rect = nil
		R.kb_drawn = 0
		return
	end
	local sc = H.clamp((ui.kb_scale and ui.kb_scale:Get() or 100) * 0.01, 0.75, 1.5)
	local pad = math.max(5, math.floor(7 * sc))
	local hdr_h = math.max(20, math.floor(24 * sc))
	local row_h = math.max(18, math.floor(21 * sc))
	local row_gap = math.max(2, math.floor(3 * sc))
	local sec_h = math.max(14, math.floor(16 * sc))
	local f_ttl = math.max(10, math.floor(12 * sc + 0.5))
	local f_row = math.max(10, math.floor(11 * sc + 0.5))
	local f_sm = math.max(8, math.floor(10 * sc + 0.5))
	local show_secs = #rows > 0 and (rows[1].sec == "spell" or rows[1].sec ~= rows[#rows].sec)
	local icon_size = math.max(12, math.floor(14 * sc + 0.5))
	local gutter = ui.kb_icons:Get() and (icon_size + math.floor(5 * sc)) or 0
	local max_w = math.min(math.floor(325 * sc + 0.5), math.max(80, scr.x - 12))
	local req_w = math.floor(215 * sc + 0.5)
	local show_mode = ui.kb_modes and ui.kb_modes:Get()
	local f_mode = math.max(9, math.floor(10 * sc + 0.5))
	local hint_pad = math.floor(6 * sc + 0.5)
	for i = 1, #rows do
		local r = rows[i]
		if r.scale ~= sc or r.max_w ~= max_w then
			r.scale, r.max_w = sc, max_w
			r.kw = math.min(math.floor(max_w * 0.48), math.max(math.floor(22 * sc), math.ceil(H.text_size(R.font_b, f_sm, r.keys).x) + math.floor(12 * sc)))
			r.label_width = H.text_size(R.font_n, f_row, r.label).x
			r.mode_size = r.hint and H.text_size(R.font_n, f_mode, r.hint) or nil
			r.key_text = H.fit_text(R.font_b, f_sm, r.keys, r.kw - 4)
			r.key_size = H.text_size(R.font_b, f_sm, r.key_text)
		end
		local need = pad * 2 + 17 + (r.sec ~= "umb" and gutter or 0) + r.label_width + r.kw
		local extra = show_mode and r.mode_size and r.mode_size.x + hint_pad * 2 or 0
		r.hint_width = need + extra <= max_w and extra or 0
		req_w = math.max(req_w, need + r.hint_width)
	end
	local w = math.ceil(math.min(req_w, max_w))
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
			if used_h + add_h + (i < #rows and row_gap + row_h or 0) > max_body_h then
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

	local cp = R.clone_layout or state.hud.cpanel_rect
	if state.hud.kb_x == nil then
		local sx = tonumber(H.upd_kv_get("hud_kb_x", ""))
		local sy = tonumber(H.upd_kv_get("hud_kb_y", ""))
		state.hud.kb_x = sx or math.floor(scr.x * 0.02)
		state.hud.kb_y = sy or math.floor(scr.y * 0.56)
		state.hud.kb_auto_place = (not sx and not sy)
	end
	if state.hud.kb_auto_place and not state.hud.kb_drag and not H.hud_editing() then
		state.hud.kb_x, state.hud.kb_y = H.kb_default_pos(cp, scr, w, h)
	end
	if H.hud_editing() and not state.hud.kb_drag then
		H.hud_place_axis("kb_x", ui.hud_bx, "hud_kb_x", scr.x - w)
		H.hud_place_axis("kb_y", ui.hud_by, "hud_kb_y", scr.y - h)
	else
		state.hud.kb_x_percent, state.hud.kb_y_percent = nil, nil
	end
	if state.hud.kb_drag then
		state.hud.kb_auto_place = false
		if (not state.hud.kb_drag.editing or H.hud_editing()) and (not state.hud.kb_drag.menu or Menu.Opened()) and Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE1, true) then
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
	if enabled and presence == 1 then
		local kr = state.hud.kb_rect
		if not kr then
			kr = {}
			state.hud.kb_rect = kr
		end
		kr.x, kr.y, kr.w, kr.h = px, py, w, h
		R.kb_drawn = visible_n
	end

	local function centered(y, h, height)
		return math.floor(y + (h - height) * 0.5 + 0.5)
	end
	local theme = H.panel_theme()
	local visible_h = math.max(1, math.floor(h * presence + 0.5))
	H.panel_frame(px, py, w, visible_h, theme, theme.main_background, math.min(7, visible_h / 2), 0.94 * presence, false, presence < 1)
	if presence < 1 then Render.PushClip(Vec2(px,py),Vec2(px+w,py+visible_h),false) end
	H.panel_fill(px, py, w, hdr_h, theme.left_tabs_background, 7)
	local hts = H.text_size(R.font_b, f_ttl, L("arc_kb_hdr"))
	Render.Text(R.font_b, f_ttl, L("arc_kb_hdr"), Vec2(px + pad, centered(py,hdr_h,hts.y)), theme.active_widgets_text)
	if active_cnt > 0 then
		local ct = tostring(active_cnt)
		local cts = H.text_size(R.font_b, f_sm, ct)
		local cw = math.max(math.floor(16 * sc), cts.x + 8)
		local ch = math.max(math.floor(13 * sc), cts.y + 2)
		local cx = px + w - pad - cw
		local cy0 = math.floor(py + (hdr_h - ch) * 0.5)
		H.panel_fill(cx, cy0, cw, ch, H.panel_alpha(theme.primary, 0.24), 4)
		Render.Text(R.font_b, f_sm, ct, Vec2(centered(cx,cw,cts.x), centered(cy0,ch,cts.y)), theme.primary)
	end

	local cy = py + hdr_h + pad
	if #rows == 0 then
		local empty = H.fit_text(R.font_n, f_row, L("arc_kb_empty"), w - pad * 2)
		local ets = H.text_size(R.font_n, f_row, empty)
		Render.Text(R.font_n, f_row, empty, Vec2(centered(px,w,ets.x), centered(cy,row_h,ets.y)), theme.primary_widgets_text)
		if presence < 1 then Render.PopClip() end
		return
	end
	local kbc = R.kb_colors
	if not kbc or kbc.theme ~= theme then
		kbc = {
			theme = theme,
			bg_off = H.panel_alpha(theme.input_text_bg, 0.62),
			ind_off = H.panel_alpha(theme.outline, 0.75),
			kbdr_off = H.panel_alpha(theme.outline, 0.88),
			bg_hold = H.panel_alpha(theme.primary, 0.22),
			bg_tog = H.panel_alpha(theme.indication_active, 0.22),
			key_hold = H.panel_alpha(theme.primary, 0.34),
			key_tog = H.panel_alpha(theme.indication_active, 0.34),
		}
		R.kb_colors = kbc
	end
	local prev_s = nil
	for i = 1, visible_n do
		local r = rows[i]
		if show_secs and r.sec ~= prev_s then
			if i > 1 then cy = cy + row_gap end
			local sl = r.sec == "spell" and L("arc_kb_sec_spells") or r.sec == "umb" and L("arc_kb_sec_umb") or L("arc_kb_sec_arc")
			Render.Text(R.font_b, f_sm, sl, Vec2(px + pad, centered(cy,sec_h,H.text_size(R.font_b, f_sm, sl).y)), theme.section_group_text)
			cy = cy + sec_h + row_gap
			prev_s = r.sec
		elseif i > 1 then
			cy = cy + row_gap
		end
		local rx, rw = px + pad, w - pad * 2
		r.y, r.h = cy, row_h
		local an = r.anim
		local ac_col = r.is_hold and theme.primary or theme.indication_active
		local bg, ind_col, kbg, kbdr, txt_col
		if an <= 0.001 then
			bg, ind_col, kbg, kbdr, txt_col = kbc.bg_off, kbc.ind_off, theme.button_background, kbc.kbdr_off, theme.primary_widgets_text
		elseif an >= 0.999 then
			bg = r.is_hold and kbc.bg_hold or kbc.bg_tog
			ind_col = ac_col
			kbg = r.is_hold and kbc.key_hold or kbc.key_tog
			kbdr = ac_col
			txt_col = theme.active_widgets_text
		else
			bg = H.panel_lerp_col(kbc.bg_off, r.is_hold and kbc.bg_hold or kbc.bg_tog, an, 1)
			ind_col = H.panel_lerp_col(kbc.ind_off, ac_col, an, 1)
			kbg = H.panel_lerp_col(theme.button_background, r.is_hold and kbc.key_hold or kbc.key_tog, an, 1)
			kbdr = H.panel_lerp_col(kbc.kbdr_off, ac_col, an, 1)
			txt_col = H.panel_lerp_col(theme.primary_widgets_text, theme.active_widgets_text, an, 1)
		end
		H.panel_fill(rx, cy, rw, row_h, bg, 4)
		H.panel_fill(rx + 2, cy + 3, 3, row_h - 6, ind_col, 1)
		local kx = rx + rw - r.kw - 2
		local ky = cy + 2
		local kh = row_h - 4
		H.panel_fill(kx, ky, r.kw, kh, kbg, 4)
		Render.Rect(Vec2(kx, ky), Vec2(kx + r.kw, ky + kh), kbdr, 4, Enum.DrawFlags.RoundCornersAll, 1)
		local key, kts = r.key_text, r.key_size
		Render.Text(R.font_b, f_sm, key, Vec2(centered(kx,r.kw,kts.x), centered(ky,kh,kts.y)), txt_col)
		local lx = rx + 9
		if r.sec ~= "umb" and gutter > 0 then
			if r.icon then
				H.hud_image(r.icon, Vec2(lx, centered(cy,row_h,icon_size)), Vec2(icon_size, icon_size), Color(255, 255, 255, math.floor(195 + 60 * an)), 3)
			end
			lx = lx + gutter
		end
		if r.hint_width > 0 then
			local hs = r.mode_size
			Render.Text(R.font_n, f_mode, r.hint, Vec2(kx - math.ceil(hs.x) - hint_pad, centered(cy,row_h,hs.y)), theme.section_group_text)
		end
		local available = kx - lx - 5 - r.hint_width
		if r.available ~= available then
			r.available = available
			r.shown = H.fit_text(R.font_n, f_row, r.label, available)
			r.size = H.text_size(R.font_n, f_row, r.shown)
		end
		local label, lts = r.shown, r.size
		Render.Text(R.font_n, f_row, label, Vec2(lx, centered(cy,row_h,lts.y)), txt_col)
		cy = cy + row_h
	end
	if hidden_cnt > 0 then
		if visible_n > 0 then cy = cy + row_gap end
		local mt = string.format(L("arc_kb_more"), hidden_cnt)
		local mts = H.text_size(R.font_n, f_sm, mt)
		Render.Text(R.font_n, f_sm, mt, Vec2(centered(px,w,mts.x), centered(cy,row_h,mts.y)), theme.section_group_text)
	end
	if presence < 1 then Render.PopClip() end
end

function H.kb_panel_on_key(data)
	local r = state.hud.kb_rect
	if not r or not data or data.key ~= Enum.ButtonCode.KEY_MOUSE1 then return true end
	if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
		local mx, my = Input.GetCursorPos()
		if not Input.IsInputCaptured() and not (Input.IsPopupOpen and Input.IsPopupOpen()) and mx >= r.x and mx <= r.x + r.w and my >= r.y and my <= r.y + r.h and H.can_drag_hud() then
			state.hud.kb_drag = { ox = mx - r.x, oy = my - r.y }
			return false
		end
	end
	return true
end

function H.clone_panel_on_key(data, in_menu)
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
	if not (ui.clone_panel and ui.clone_panel:Get()) or Input.IsInputCaptured() or (Input.IsPopupOpen and Input.IsPopupOpen())
		or (not in_menu and Menu and type(Menu.Opened) == "function" and Menu.Opened()) then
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
		if not state.hud.farm_drawer_open then state.hud.cpanel_fd_rect, state.hud.cpanel_fd_btns = nil, nil end
		H.upd_kv_set("hud_fdraw", state.hud.farm_drawer_open and "1" or "0")
		state.hud.cpanel_click_at = clk
		return false
	end
	local fbtns = state.hud.cpanel_fd_btns
	if fbtns and #fbtns > 0 then
		for i = 1, #fbtns do
			local b = fbtns[i]
			if b and mx >= b.x and mx < b.x + b.w and my >= b.y and my < b.y + b.h then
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
	local fdr = state.hud.route_shield or state.hud.cpanel_fd_rect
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
			local want_on = not H.is_clone_farm_active()
			H.apply_farm_toggle_state(Heroes.GetLocal(), GameRules and GameRules.GetGameTime and GameRules.GetGameTime() or 0, want_on)
			state.hud.cpanel_click_at = clk
			return false
		end
		if in_menu or H.can_drag_hud() then
			state.hud.cpanel_drag = { ox = mx - r.x, oy = my - r.y, menu = in_menu }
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

function H.perf_spike(tag, t0, now)
	if not t0 then return end
	local ms = (os.clock() - t0) * 1000
	if ms < 30.0 then return end
	local last = state.perf_last_at or -99
	if now >= last and (now - last) < 0.50 then return end
	state.perf_last_at = now
	local msg = string.format("[Arc Pro][PERF] t=%.2f cb=%s ms=%.1f", now, tag, ms)
	if H.dbg_push then H.dbg_push(msg) end
	if Log and type(Log.Write) == "function" then
		Log.Write(msg)
	elseif print then
		print(msg)
	end
end

function script.OnUpdate()
	local me = Heroes.GetLocal()
	if not me then
		state.local_hero_ref = nil
		state.local_hero_is_arc = false
		if state.is_hero_active then H.reset_match_state() end
		H.sync_hero_binds(nil, false)
		return
	end
	local is_arc
	if me == state.local_hero_ref then
		is_arc = state.local_hero_is_arc == true
	else
		is_arc = (NPC.GetUnitName(me) == K.HERO_NAME)
		state.local_hero_ref = me
		state.local_hero_is_arc = is_arc
	end
	if not is_arc then
		if state.is_hero_active then H.reset_match_state() end
		H.sync_hero_binds(me, false)
		return
	end
	state.is_hero_active = true
	H.sync_hero_binds(me, true)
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
		state.local_hero_ref = me
		state.local_hero_is_arc = true
		H.sync_hero_binds(me, true)
	end
	state.last_game_time = now

	local tick = (GlobalVars and GlobalVars.GetServerTick) and GlobalVars.GetServerTick() or nil
	local captured = Input.IsInputCaptured()
	local switching = ui.clone_key_mode and ui.clone_key_mode:Get() == 2
	state.clone_switch_press = nil
	local k_combo = (ui.combo_key and ui.combo_key:IsDown()) == true
	local k_clone_raw = (ui.clone_combo_key and ui.clone_combo_key:IsDown()) == true
	local k_clone = (switching and k_clone_raw) or (not switching and H.is_clone_combo_active(false))
	local k_dfield = (ui.dfield_key and ui.dfield_key:IsDown()) == true
	local k_epush = (ui.escape_push_key and ui.escape_push_key:IsDown()) == true
	local k_save = (ui.save_me_key and ui.save_me_key:IsDown()) == true
	local k_farm_tog = (ui.farm_key and ui.farm_key:IsToggled()) == true
	local any_held_raw = k_combo or k_clone_raw or k_dfield or k_epush or k_save
	local prev = state.was_key_states
	if not prev then
		prev = {}
		state.was_key_states = prev
	end
	if captured then
		state.capture_wait_up = true
		state.td_window = nil
		prev.combo, prev.clone, prev.dfield, prev.epush, prev.save = k_combo, k_clone, k_dfield, k_epush, k_save
	elseif state.capture_wait_up then
		if not any_held_raw then
			state.capture_wait_up = false
		end
		prev.combo, prev.clone, prev.dfield, prev.epush, prev.save = k_combo, k_clone, k_dfield, k_epush, k_save
	end
	local cap_mode = (ui.combo_key_mode and ui.combo_key_mode:Get() == 1) == true
	local just_pressed = false
	local clear_locks = false
	local any_key_now = false
	local cur_idle_m = ui.idle_mode and ui.idle_mode:Get() or 1
	if state.was_idle_mode ~= nil and cur_idle_m ~= state.was_idle_mode then
		state.was_idle_mode = cur_idle_m
		state.was_farm_toggled = k_farm_tog
		if cur_idle_m == 2 and state.hud then
			state.hud.farm_paused_auto = false
		end
	else
		state.was_idle_mode = cur_idle_m
		if state.was_farm_toggled == nil then
			state.was_farm_toggled = k_farm_tog
		elseif k_farm_tog ~= state.was_farm_toggled then
			if (not captured) and (not state.capture_wait_up) then
				H.on_farm_key_toggled(me, now, k_farm_tog)
				just_pressed = true
			else
				state.was_farm_toggled = k_farm_tog
			end
		end
	end
	if (not captured) and (not state.capture_wait_up) then
		if k_combo then
			any_key_now = true
			if not prev.combo then
				just_pressed = true
				state.combo_press_edge = true
				if not cap_mode then clear_locks = true end
			end
		end
		if k_clone then
			any_key_now = true
			if not prev.clone then
				just_pressed = true
				if switching then
					state.clone_switch_press = true
				else
					H.open_td_window(me, now)
					clear_locks = true
				end
			end
		end
		if k_dfield then
			any_key_now = true
			if not prev.dfield then just_pressed = true clear_locks = true end
		end
		if k_epush then
			any_key_now = true
			if not prev.epush then just_pressed = true clear_locks = true end
		end
		if k_save then
			any_key_now = true
			if not prev.save then just_pressed = true clear_locks = true end
		end
		if not switching and not k_clone then state.td_window = nil end
		prev.combo, prev.clone, prev.dfield, prev.epush, prev.save = k_combo, k_clone, k_dfield, k_epush, k_save
	end
	state.was_any_key_down = any_key_now
	if clear_locks then
		state.clone_manual_until = 0
		state.combat.invis_hold_until[Entity.GetIndex(me)] = 0
	end
	if (not just_pressed) and tick and state.last_sim_tick == tick then
		return
	end
	local prof_t0 = (ui.trace and ui.trace:Get() and os and type(os.clock) == "function") and os.clock() or nil
	state.last_sim_tick = tick
	state.last_sim_now = now
	if tick == nil then state.clone_handled_tick = nil end
	H.update_rune_alert(now)
	H.update_rune_memory(me, now)

	local last_r, inherit_target = state.td_last, false
	if last_r and not last_r.seen and last_r.tag == "ult" and last_r.detail == "hold"
		and last_r.target and not last_r.cancelled and last_r.at and now >= last_r.at and now - last_r.at <= 1.5
	then
		if captured or state.capture_wait_up or cap_mode or k_clone or k_dfield or k_save or k_epush
			or (state.last_user_main_at or -99) >= last_r.at or not Entity.IsAlive(me)
			or (state.combat.target and state.combat.target ~= last_r.target)
			or (k_combo and last_r.released_at) then
			last_r.cancelled = true
		elseif not k_combo and not last_r.released_at then
			last_r.released_at = now
		end
	end
	local clone = H.find_double(me)
	local prev_clone = state.clone_born_ref
	if not clone and prev_clone and Entity.IsNPC(prev_clone) and Entity.IsAlive(prev_clone)
		and (not state.clone_expires_at or now < state.clone_expires_at) then
		state.clone_missing_at = state.clone_missing_at or now
		state.clone_missing_steps = (state.clone_missing_steps or 0) + 1
		if state.clone_missing_steps > 2 or now < state.clone_missing_at or now - state.clone_missing_at >= 0.12 then
			state.clone_missing_at, state.clone_missing_steps = nil, nil
		end
	else
		state.clone_missing_at, state.clone_missing_steps = nil, nil
	end
	if not clone and not state.clone_missing_at then state.clone_manual_until = 0 end
	state.clone_ref, state.clone_hud_target = clone, nil
	if clone then
		state.last_double_ref = clone
		local cidx = Entity.GetIndex(clone)
		if state.clone_born_idx ~= cidx or state.clone_born_ref ~= clone then
			state.clone_manual_until = 0
			state.td_window, state.td_pending_until = nil, nil
			H.clear_clone_target()
			if last_r and not last_r.seen and last_r.at and now >= last_r.at and now - last_r.at <= 1.5 then
				last_r.seen = now
				H.log_dbg("Clone observed after R " .. last_r.tag)
				inherit_target = last_r.tag == "ult" and last_r.detail == "hold" and last_r.released_at and not last_r.cancelled
				if ui.trace and ui.trace:Get() then
					H.trace_decision(clone, "spawn", last_r.target, "SEEN", string.format("%s r=%.3f delay=%.3f", last_r.tag, last_r.at, now-last_r.at), now)
				end
				if state.td_last.tag == "blk_ult" and (ui.trace and ui.trace:Get()) then
					H.trace_decision(me, "block_clone", me, "SEEN", string.format("%s delay=%.3f order=%.2f", state.td_last.detail or "", now - state.td_last.at, state.td_last.at), now)
				end
			end
			state.clone_born_idx = cidx
			state.clone_born_ref = clone
			state.clone_prev_idx = cidx
			state.clone_born_at = now
			state.clone_expires_at = nil
			H.farm_reset_ephemeral(true)
			state.farm.idle_since = now
			state.orders[cidx] = nil
			state.atk[cidx] = nil
			local ult = NPC.GetAbility(me, "arc_warden_tempest_double")
			state.clone_dur = H.ability_sv(ult, "duration", 18)
		end
	elseif not state.clone_missing_at then
		if state.clone_prev_idx and state.clone_prev_idx ~= 0 then
			state.clone_switch = nil
			H.clear_clone_target()
			state.orders[state.clone_prev_idx] = nil
			state.atk[state.clone_prev_idx] = nil
			state.clone_prev_idx = 0
			if ui.farm_reset_on_death and ui.farm_reset_on_death:Get() then
				if ui.farm_key and ui.farm_key:IsToggled() and type(ui.farm_key.SetToggled) == "function" then
					ui.farm_key:SetToggled(false)
				end
				state.was_farm_toggled = false
				if ui.idle_mode and ui.idle_mode:Get() == 2 and state.hud then
					state.hud.farm_paused_auto = true
				end
			end
		end
		state.clone_born_idx = 0
		state.clone_born_ref = nil
		state.clone_expires_at = nil
	end
	H.update_enemies(me, now)
	if inherit_target then
		local keep = ui.clone_after_combo and ui.clone_after_combo:Get() or 0
		local until_at = last_r.released_at + keep
		local target = last_r.target
		local e = target and Entity.IsNPC(target) and Entity.IsAlive(target) and not Entity.IsDormant(target)
			and state.enemies[Entity.GetIndex(target)]
		local cp = H.get_pos(clone)
		if now < until_at and e and e.ent == target and e.visible and not e.dormant and not e.invuln
			and cp and H.dist2d_xy(cp.x, cp.y, e.x, e.y) <= 2200 then
			state.combat.after_target, state.combat.after_until = target, until_at
		end
	end
	H.prune_thinkers(now)
	if not Entity.IsAlive(me) and not clone then
		state.visual_target, state.combat.target, state.capture = nil, nil, nil
		if not state.clone_missing_at then state.clone_switch = nil end
		state.was_in_combo, state.td_window = false, nil
		state.clone_mode_str = "DEAD"
		state.bg_mode = true
		H.tick_idle_manta_illusions(me, nil, now, false)
		state.bg_mode = false
		return
	end

	local in_combo = H.tick_combo(me, clone, now)
	if clone then
		local input = not captured and not state.capture_wait_up
		H.farm_combat_priority(me, clone, now, tick, in_combo, input and not cap_mode and k_combo,
			input and not switching and k_clone and k_clone_raw)
	end
	H.tick_background(me, clone, in_combo, now)
	if clone and last_r and last_r.seen and last_r.seen == state.clone_born_at and not last_r.first_cast
		and not last_r.reported_wait and now - last_r.seen >= 0.25 and now - last_r.seen <= 3
		and ui.trace and ui.trace:Get() then
		last_r.reported_wait = true
		local slot = state.orders[state.clone_born_idx]
		local pending = slot and slot.pending
		local action = pending and "pending" or slot and (slot.last_atk_at or -1) >= last_r.seen and "attack"
			or slot and (slot.last_move_at or -1) >= last_r.seen and "move" or "none"
		H.trace_decision(clone, "spawn", state.clone_hud_target, "WAIT",
			string.format("r=%.3f elapsed=%.3f mode=%s action=%s queue=%d", last_r.at, now - last_r.seen,
				state.clone_mode_str or "?", action, H.queue_len()), now)
	end
	if prof_t0 then H.perf_spike("OnUpdate", prof_t0, now) end
end

function H.draw_hud_hint(scr, clk, clone)
	local hud = state.hud
	if not ui.hud_hints:Get() or hud.kb_drag or hud.cpanel_drag or (Menu and Menu.Opened and Menu.Opened())
		or Input.IsInputCaptured() or (Input.IsPopupOpen and Input.IsPopupOpen()) then
		R.hover_id, R.hint_motion = nil, nil
		return
	end
	local mx, my = Input.GetCursorPos()
	local id, line, note
	if H.hud_contains(hud.kb_rect, mx, my) then
		id = ui.hud_ctrl_drag:Get() and "arc_hint_ctrl" or "arc_hint_drag"
		for i = 1, R.kb_drawn or 0 do
			local row = R.kb_visible[i]
			if row and my >= row.y and my < row.y + row.h then
				id, line = row.id, row.label .. "  ·  " .. row.keys
				note = row.mode == "spell" and L("arc_hint_spell") or row.mode == "toggle" and L("arc_hint_toggle") or (row.mode == "capture" and L("arc_hint_capture") or L("arc_hint_hold"))
				break
			end
		end
	elseif H.hud_contains(hud.cpanel_fd_tog_rect, mx, my) then
		id = hud.farm_drawer_open and "arc_hint_route_hide" or "arc_hint_route_show"
	elseif hud.cpanel_fd_btns and H.hud_contains(hud.cpanel_fd_rect, mx, my) then
		for i = 1, #hud.cpanel_fd_btns do
			local b = hud.cpanel_fd_btns[i]
			if mx >= b.x and mx < b.x + b.w and my >= b.y and my < b.y + b.h then
				id = b.key
				if b.id == "auto" then
					line = L(b.act and "arc_hint_auto_off" or "arc_hint_auto_on")
				elseif b.id == "jgl" then
					line = L(b.act and "arc_hint_forest_off" or "arc_hint_forest_on")
				elseif b.soft then
					line, note = L("arc_hint_lane_solo"), L("arc_hint_lane_manual")
				else
					line = L(b.act and "arc_hint_lane_drop" or "arc_hint_lane_add")
				end
				break
			end
		end
	elseif H.hud_contains(hud.cpanel_farm_rect, mx, my) then
		id = H.is_clone_farm_active() and "arc_hint_off" or "arc_hint_on"
	elseif H.hud_contains(hud.cpanel_rect, mx, my) then
		id = ui.hud_ctrl_drag:Get() and "arc_hint_ctrl" or "arc_hint_drag"
		if clone and ui.hud_ctrl_drag:Get() and not H.ctrl_held() then note = L("arc_hint_focus") end
	elseif R.inv_hits and #R.inv_hits > 0 then
		local lalt, ralt = Enum.ButtonCode.KEY_LALT, Enum.ButtonCode.KEY_RALT
		local alt_now = Input.IsKeyDown and ((lalt and Input.IsKeyDown(lalt, true)) or (ralt and Input.IsKeyDown(ralt, true))) or false
		if not alt_now then
			for i = 1, #R.inv_hits do
				local h = R.inv_hits[i]
				if h.clone_only and mx >= h.x and mx <= h.x + h.w and my >= h.y and my <= h.y + h.h then
					id, line, note = "arc_hint_blink_clone", L("arc_hint_blink_clone"), L("arc_hint_blink_clone_note")
					break
				end
			end
		end
	end
	if R.hover_id ~= id or (id and (not R.hover_at or clk < R.hover_at)) then R.hover_id, R.hover_at = id, clk end
	local visible = id and clk - R.hover_at >= 0.45
	if not visible and not R.hint_motion then return end
	local a = R.hint_motion or { opacity = { from = 0, value = 0, goal = 1, start = R.hover_at + 0.45 } }
	R.hint_motion = a
	local fade = H.hud_tween(a, "opacity", visible and 1 or 0, clk, visible and 0.11 or 0.085, 0)
	if visible then
		a.text, a.note, a.mx, a.my = line or L(id), note, mx, my
	elseif fade <= 0 then
		R.hint_motion = nil
		return
	end
	line, note, mx, my = a.text, a.note, a.mx, a.my
	local theme = H.panel_theme()
	line = H.fit_text(R.font_b, 11, line, scr.x - 36)
	if note then note = H.fit_text(R.font_n, 10, note, scr.x - 36) end
	local w = math.ceil(math.max(H.text_size(R.font_b, 11, line).x, note and H.text_size(R.font_n, 10, note).x or 0)) + 20
	local h = note and 40 or 25
	local x = H.clamp(mx + 14, 6, scr.x - w - 6)
	local y = my + h + 22 < scr.y and my + 16 or math.max(6, my - h - 10)
	if R.hud_cursor then
		if R.hud_cursor.flip_y then y = my - h - 65
		elseif my > h + 22 then y = my - h - 15
		else y = my + 62 end
	end
	y = math.floor(H.clamp(y + (1 - fade) * 3, 5, scr.y - h - 5))
	local surface = theme.main_background
	local ink = H.timer_ink(surface)
	H.panel_fill(x, y, w, h, Color(surface.r, surface.g, surface.b, math.floor(250 * fade)), 5)
	H.panel_fill(x + 2, y + 5, 2, h - 10, H.panel_alpha(theme.primary, fade), 1)
	Render.Text(R.font_b, 11, line, Vec2(x + 10, y + 5), H.panel_alpha(ink, fade))
	if note then Render.Text(R.font_n, 10, note, Vec2(x + 10, y + 21), H.panel_alpha(ink, 0.9 * fade)) end
end

function script.OnDraw()
	if R.pending_axes then H.flush_hud_axes(not H.hud_editing()) end
	if not state.is_hero_active or not ui.enable:Get() then
		R.clone_motion = nil
		R.kb_motion, R.hint_motion, R.clone_layout = nil, nil, nil
		R.inv_press, R.inv_swallow_up = nil, false
		return
	end
	local me = Heroes.GetLocal()
	if not me then return end
	local prof_t0 = (ui.trace and ui.trace:Get() and os and type(os.clock) == "function") and os.clock() or nil
	local scr = Render.ScreenSize()
	R.scr_w = scr.x
	R.scr_h = scr.y
	local now = GameRules.GetGameTime()
	local now_clk = os.clock()
	R.panel_dt = H.clamp(now_clk - (R.panel_time or now_clk), 0.001, 0.08)
	R.panel_time = now_clk
	local cl = (state.clone_ref and Entity.IsNPC(state.clone_ref) and Entity.IsAlive(state.clone_ref)) and state.clone_ref or nil
	local menu_open = Menu and Menu.Opened and Menu.Opened()
	local hide_hud = menu_open and ui.hide_under_menu:Get()
	H.draw_world_visuals(me, cl, now, hide_hud)
	H.poll_panel_input(menu_open)
	if menu_open then R.hover_id, R.hint_motion = nil, nil end
	if hide_hud then
		R.inv_swallow_up, R.inv_press = false, nil
		local hud = state.hud
		if hud.cpanel_drag and hud.cpanel_x and hud.cpanel_y then
			H.upd_kv_set("hud_cp_x", tostring(math.floor(hud.cpanel_x)))
			H.upd_kv_set("hud_cp_y", tostring(math.floor(hud.cpanel_y)))
		end
		if hud.kb_drag and hud.kb_x and hud.kb_y then
			H.upd_kv_set("hud_kb_x", tostring(math.floor(hud.kb_x)))
			H.upd_kv_set("hud_kb_y", tostring(math.floor(hud.kb_y)))
		end
		hud.cpanel_drag, hud.kb_drag, hud.cpanel_btn_down = nil, nil, false
		R.kb_drawn = 0
		hud.cpanel_x_percent, hud.cpanel_y_percent = nil, nil
		hud.kb_x_percent, hud.kb_y_percent = nil, nil
		hud.kb_rect = nil
		hud.cpanel_rect = nil
		hud.cpanel_farm_rect = nil
		hud.cpanel_fd_tog_rect = nil
		hud.cpanel_fd_rect = nil
		hud.cpanel_fd_btns = nil
		hud.route_shield, R.clone_motion = nil, nil
		R.kb_motion, R.hint_motion, R.clone_layout = nil, nil, nil
		if R.inv_hits then
			for i = #R.inv_hits, 1, -1 do R.inv_hits[i] = nil end
		end
		return
	end
	H.draw_clone_panel(me, cl, scr, now)
	H.draw_keybinds_panel(scr, now)
	local passive = menu_open and (H.hud_editing() or not H.hud_menu_area(Input.GetCursorPos()))
	H.draw_inventory_badges(me, cl, scr, now, passive)
	H.draw_hud_hint(scr, now_clk, cl)
	if prof_t0 then H.perf_spike("OnDraw", prof_t0, now) end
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
		if data and data.key == Enum.ButtonCode.KEY_MOUSE1 and data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP
			and state.hud.menu_press then
			if Menu and Menu.Opened and Menu.Opened() then
				H.hud_menu_drag(data)
			end
			state.hud.menu_lmb, state.hud.menu_press, state.hud.cpanel_btn_down, R.inv_swallow_up, R.inv_press = false, nil, false, false, nil
			return false
		end
		if Menu and Menu.Opened and Menu.Opened() then
			if data and data.key == Enum.ButtonCode.KEY_MOUSE1 then
				if data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
					state.hud.menu_lmb = true
					if state.hud.menu_press then return false end
					state.hud.menu_press = H.hud_menu_drag(data) == false
					return not state.hud.menu_press
				end
				if data.event == Enum.EKeyEvent.EKeyEvent_KEY_UP then
					state.hud.menu_lmb = false
					state.hud.cpanel_btn_down, R.inv_swallow_up, R.inv_press, state.util.rune_spot_captured = false, false, nil, false
					if state.hud.cpanel_drag or state.hud.kb_drag then return false end
				end
			end
			return true
		end
		if H.inv_badges_on_key(data) == false then return false end
		if H.kb_panel_on_key(data) == false then return false end
		if data and data.key == Enum.ButtonCode.KEY_MOUSE1 and data.event == Enum.EKeyEvent.EKeyEvent_KEY_DOWN then
			local mx, my = Input.GetCursorPos()
			if H.hud_contains(state.hud.kb_rect, mx, my) then return true end
		end
		if H.clone_panel_on_key(data) == false then return false end
		if H.rune_markers_on_key(data) == false then return false end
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
	if not state.is_hero_active or not entity or not mod then return end
	local nm = Modifier.GetName(mod)
	if not nm then return end
	local is_field = K.FIELD_THINKER_MODS[nm]
	if not is_field and nm ~= "modifier_arc_warden_spark_wraith_thinker" and nm ~= "modifier_item_hurricane_pike_range" and nm ~= "modifier_juggernaut_omnislash" and nm ~= "modifier_juggernaut_swift_slash" then return end
	if not ui.enable:Get() then return end
	local me = state.local_hero_ref or Heroes.GetLocal()
	if not me or not Entity.IsEntity(me) then return end
	local now = GameRules.GetGameTime()
	local my_team = Entity.GetTeamNum(me)

	if is_field then
		local caster = Modifier.GetCaster(mod)
		if (caster and Entity.GetTeamNum(caster) == my_team) or Entity.GetTeamNum(entity) == my_team then
			local x, y, z = Entity.GetAbsOriginXYZ(entity)
			local ab = caster and Entity.IsNPC(caster) and NPC.GetAbility(caster, "arc_warden_magnetic_field") or nil
			local r = H.ability_sv(ab, "radius", 300) + (caster and H.unit_aoe_bonus(caster) or 0)
			local idx = Entity.GetIndex(entity)
			state.fields[idx] = {
				ent = entity,
				created_at = now,
				x = x, y = y, z = z,
				r = r,
				die_time = Modifier.GetDieTime(mod) or (now + H.ability_sv(ab, "duration", 5.0)),
				caster_idx = caster and Entity.GetIndex(caster) or 0,
			}
		end
	elseif nm == "modifier_arc_warden_spark_wraith_thinker" then
		local caster = Modifier.GetCaster(mod)
		if (caster and Entity.GetTeamNum(caster) == my_team) or Entity.GetTeamNum(entity) == my_team then
			local x, y, z = Entity.GetAbsOriginXYZ(entity)
			local ab = caster and Entity.IsNPC(caster) and NPC.GetAbility(caster, "arc_warden_spark_wraith") or nil
			local r = H.ability_sv(ab, "radius", 375) + (caster and H.unit_aoe_bonus(caster) or 0)
			local act = H.ability_sv(ab, "base_activation_delay", 1.5)
			local idx = Entity.GetIndex(entity)
			local checks = state.trace and state.trace.spark_checks
			if checks and caster then
				for i = #checks, 1, -1 do
					local shot = checks[i]
					if not shot.r and shot.caster == caster and now - shot.order <= 1.2
						and H.dist2d_xy(shot.x, shot.y, x, y) <= 64 then
						shot.x, shot.y, shot.r, shot.due = x, y, r, now + act
						break
					end
				end
			end
			state.sparks[idx] = {
				ent = entity,
				x = x, y = y, z = z,
				r = r,
				activate_at = now + act,
				die_time = Modifier.GetDieTime(mod) or (now + H.ability_sv(ab, "duration", 16.0)),
			}
		end
	elseif nm == "modifier_item_hurricane_pike_range" then
		local idx = Entity.GetIndex(entity)
		if entity == me or entity == state.clone_ref then
			state.combat.pike_volley_until[idx] = now + 0.65
		end
	elseif nm == "modifier_juggernaut_omnislash" or nm == "modifier_juggernaut_swift_slash" then
		if Entity.GetTeamNum(entity) ~= my_team then
			local expiry = Modifier.GetDieTime(mod)
			state.slash_present = true
			state.omni[Entity.GetIndex(entity)] = {
				jugg = entity,
				expire = (expiry and expiry > now) and expiry or (now + 4.5),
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
		if me and Entity.GetTeamNum(entity) ~= Entity.GetTeamNum(me) then
			state.combat.bt_relay_target = entity
			state.combat.bt_relay_until = GameRules.GetGameTime() + 1.5
			local rec = state.enemies and state.enemies[Entity.GetIndex(entity)]
			if rec and rec.ent == entity then rec.bt_pause_until = state.combat.bt_relay_until end
		end
	elseif nm == "modifier_juggernaut_omnislash" or nm == "modifier_juggernaut_swift_slash" then
		state.omni[idx] = nil
	end
end

function script.OnUnitAnimation(data)
	if not state.is_hero_active or not data or not data.unit then return end
	local u = data.unit
	local me = state.local_hero_ref or Heroes.GetLocal()
	if u ~= me and u ~= state.clone_ref then return end
	if not ui.enable:Get() then return end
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
	if not state.is_hero_active or not data or not data.unit then return end
	local u = data.unit
	local me = state.local_hero_ref or Heroes.GetLocal()
	if u ~= me and u ~= state.clone_ref then return end
	if not ui.enable:Get() then return end
	local idx = Entity.GetIndex(u)
	local a = state.atk[idx]
	if a and not a.released then
		state.atk[idx] = nil
	end
end

function script.OnProjectile(data)
	if not state.is_hero_active or not data or not data.isAttack or not data.source then return end
	local u = data.source
	local me = state.local_hero_ref or Heroes.GetLocal()
	if not me then return end
	local cl = state.clone_ref
	if u ~= me and u ~= cl then
		if not cl or not H.is_clone_farm_active() then return end
	end
	if not ui.enable:Get() then return end
	if u == me or u == cl then
		local a = state.atk[Entity.GetIndex(u)]
		if a then a.released = true end
	end
	if not (cl and Entity.IsNPC(cl) and Entity.IsAlive(cl)) then return end
	if not H.is_clone_farm_active() then return end
	local tgt = data.target
	if tgt and Entity.IsAlive(tgt) and NPC.IsLaneCreep(tgt) and Entity.IsEntity(me)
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
	if not (ui.anti_init and ui.anti_init:Get()) then return end
	local src = data.source
	local me = Heroes.GetLocal()
	if not me or not src or (not Entity.IsEntity(src)) or (not Entity.IsNPC(src)) or Entity.GetTeamNum(src) == Entity.GetTeamNum(me) then return end
	local sname = NPC.GetUnitName(src) or ""
	local kind = K.blocker_kind[sname]
	if not kind or not H.blocker_enabled(kind) or not data.origin or not data.velocity then return end
	local vlen = data.velocity:Length2D()
	if vlen < 200 then return end
	if not state.blocker.has_any then state.blocker.roster_at = -999 end
	local now = GameRules.GetGameTime()
	local max_d = data.distance and data.distance > 0 and data.distance or 1600
	local spd = math.max(600, vlen, data.maxSpeed or 0)
	local sidx = Entity.GetIndex(src)
	local cast = state.blocker.shots["ph_" .. tostring(sidx)]
	state.blocker.shots["ph_" .. tostring(sidx)] = nil
	local key = "lp_" .. tostring(data.handle or 0)
	state.blocker.shots[key] = {
		kind = kind,
		src_idx = sidx,
		named = (data.handle ~= nil and H.blocker_named(kind, data)) or (cast and cast.kind == kind and cast.named) or false,
		ox = data.origin.x, oy = data.origin.y,
		dx = data.velocity.x / vlen, dy = data.velocity.y / vlen,
		speed = spd, limit = data.maxSpeed, max_dist = max_d,
		born = now, expire = now + (max_d / spd) + 0.35,
	}
end

function script.OnLinearProjectileDestroy(data)
	if not state.is_hero_active or not data or not data.handle then return end
	state.blocker.shots["lp_" .. tostring(data.handle)] = nil
end

function script.OnParticleCreate(data)
	if not state.is_hero_active or not data or data.index == nil then return end
	local raw = (type(data.name) == "string" and data.name ~= "") and data.name or data.fullName
	if type(raw) ~= "string" then return end
	if not raw:find("teleport_end", 1, true) and not raw:find("Teleport_End", 1, true) then return end
	if not ui.enable:Get() or not (ui.farm_tp_spark and ui.farm_tp_spark:Get()) then return end
	local me = state.local_hero_ref or Heroes.GetLocal()
	local ent = data.entity or data.entityForModifiers
	if me and Entity.IsEntity(me) and ent and Entity.IsEntity(ent) and Entity.GetTeamNum(ent) ~= Entity.GetTeamNum(me) then
		local now = GameRules.GetGameTime()
		state.enemy_tps[data.index] = {
			pos = H.get_pos(ent),
			born = now,
			expire = now + 3.1,
			sparked = false,
		}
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
	local hard_hold = not state.capture_wait_up and not Input.IsInputCaptured() and ((ui.dfield_key and ui.dfield_key:IsDown())
		or (ui.escape_push_key and ui.escape_push_key:IsDown())
		or (ui.save_me_key and ui.save_me_key:IsDown()))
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
	local selected
	if data.orderIssuer ~= Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY then
		local pl = data.player or Players.GetLocal()
		selected = pl and Player.GetSelectedUnits(pl) or nil
		if selected then
			for i = 1, #selected do
				if me and selected[i] == me then hit_me = true end
				if cl and Entity.IsNPC(cl) and Entity.IsAlive(cl) and selected[i] == cl then hit_clone = true end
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
	if hit_clone and state.farm and state.farm.own_tp and not data.queue then
		state.farm.own_tp = nil
	end
	if type(data.identifier) == "string" and data.identifier ~= "" then
		if data.npc and data.npc ~= me and data.npc ~= cl and data.orderIssuer == Enum.PlayerOrderIssuer.DOTA_ORDER_ISSUER_PASSED_UNIT_ONLY then
			H.pause_illusion(data.npc, me, cl, now, true)
		end
		if hit_clone and data.npc == cl and not data.queue and data.ability
			and (o == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_TARGET or o == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_POSITION
				or o == Enum.UnitOrder.DOTA_UNIT_ORDER_CAST_NO_TARGET)
		then
			state.ks_cast_owner = cl
			state.ks_cast_until = now + H.clamp(H.ping_out() + 0.06, 0.08, 0.20)
		end
		return true
	end
	local rmb_held = (not Input.IsInputCaptured())
		and (not (Menu and Menu.Opened and Menu.Opened()))
		and Input.IsKeyDown(Enum.ButtonCode.KEY_MOUSE2, true)
	local real_input = ((now - (state.last_user_input_at or -99)) <= 0.32) or rmb_held
	if not real_input then return true end
	if data.npc and data.npc ~= me and data.npc ~= cl then H.pause_illusion(data.npc, me, cl, now, false) end
	if selected then
		for i = 1, #selected do
			if selected[i] ~= data.npc then H.pause_illusion(selected[i], me, cl, now, false) end
		end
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

function script.OnEntityDestroy(entity)
	if not state.is_hero_active or not entity then return end
	H.on_rune_entity_destroy(entity)
	for idx, info in pairs(state.illu_owner) do
		if info.ref == entity then
			state.illu_owner[idx], state.illu_atk[idx] = nil, nil
			break
		end
	end
end

function script.OnChatEvent(data)
	if not state.is_hero_active or not data then return end
	H.on_rune_chat_event(data)
end

function script.OnGameEnd()
	H.reset_match_state()
end

function H.migrate_threats()
	local old = ui.legacy_threats
	if not old then return end
	ui.legacy_threats = nil
	if not old.hook:Get() then ui.ai_spells:Set(K.blocker_ids[1], false) end
	if not old.shots:Get() then
		for i = 3, #K.blocker_ids do ui.ai_spells:Set(K.blocker_ids[i], false) end
	end
	local dir = old.roll:Get()
	if dir == 0 then ui.ai_spells:Set(K.blocker_ids[2], false)
	elseif dir > 1 and dir <= 3 and ui.ai_roll:Get() == 0 then ui.ai_roll:Set(dir - 1) end
	H.upd_kv_set("mig_threats_v2", "1")
end

function H.migrate_layout()
	local old = ui.prior_layout
	if ui.prior_farm_spells then
		local prior = ui.prior_farm_spells
		for _, id in ipairs(prior:List() or {}) do
			if prior:Get(id) == false then ui.farm_usage:Set(id, false) end
		end
		ui.prior_farm_spells = nil
		H.upd_kv_set("mig_farm_row", "1")
	end
	if not old then return end
	local function move(name, def)
		local from, to = old[name], ui[name]
		if not from or not to or to:Get() ~= def then return end
		local prior = from:Get()
		if type(prior) == type(def) and prior ~= def then to:Set(prior) end
	end
	for _, sc in ipairs(H.cfg_schema()) do
		if sc.k ~= "aif" then move(sc.w, sc.k == "air" and 0 or sc.def) end
	end
	move("upd_mode", 0)
	if old.cursor and not old.cursor:Get() then ui.vis_rune_remind:Set(false) end
	for _, id in ipairs(K.blocker_ids) do
		if old.ai_spells:Get(id) == false then ui.ai_spells:Set(id, false) end
	end
	local fu, sv, found = {}, {}, {}
	for _, control in ipairs({old.farm_usage, old.farm_spells, old.save_items}) do
		local rows = control == old.save_items and sv or fu
		for _, id in ipairs(control:List() or {}) do
			local on = control:Get(id) == true
			if rows == fu and found[id] then
				found[id].on = found[id].on and on
			else
				local row = { id = id, on = on }
				rows[#rows + 1] = row
				if rows == fu then found[id] = row end
			end
		end
	end
	H.cfg_apply_lists({fu = fu, sv = sv})
	local none = Enum.ButtonCode.KEY_NONE
	for _, name in ipairs({"farm_key", "save_me_key"}) do
		local a, b = old[name]:Buttons()
		local x, y = ui[name]:Buttons()
		if a and a ~= none and (not x or x == none) and (not y or y == none) then
			ui[name]:Set(a, b or none)
			if type(ui[name].SetToggled) == "function" then ui[name]:SetToggled(false) end
		end
	end
	ui.prior_layout = nil
	H.upd_kv_set("mig_layout_v3", "1")
	H.upd_kv_set("mig_farm_row", "1")
end

function H.migrate_controls()
	local function restore(group)
		for name, pair in pairs(group) do
			local previous, target = pair[1]:Get(), ui[name]
			if type(previous) == type(pair[2]) and previous ~= pair[2] and target:Get() == pair[2] then
				target:Set(previous)
			end
		end
	end
	if ui.legacy_spark then
		restore(ui.legacy_spark)
		ui.legacy_spark = nil
		H.upd_kv_set("mig_spark_menu", "1")
	end
	if not ui.legacy_controls then return end
	restore(ui.legacy_controls)
	ui.legacy_controls = nil
	H.upd_kv_set("mig_controls_v2", "1")
	refresh_disabled()
end

function H.migrate_clone_key()
	local old = ui.old_clone_keys
	if not old or ui.clone_keys_moved:Get() then return end
	local from, to = old.clone_combo_key, ui.clone_combo_key
	local none = Enum.ButtonCode.KEY_NONE
	local a, b = from:Buttons()
	local x, y = to:Buttons()
	if (not x or x == none) and (not y or y == none) and a and a ~= none then
		to:Set(a, b or none)
		x, y = to:Buttons()
		if x ~= a or (y or none) ~= (b or none) then return end
	end
	local defaults = { clone_key_mode = 0, clone_spawn_for_combo = true, td_repeat = false,
		clone_after_combo = 3.0, clone_move_cursor = true, clone_auto_fight = true, clone_auto_radius = 1050 }
	for name, def in pairs(defaults) do
		local prior, current = old[name]:Get(), ui[name]
		if type(prior) == type(def) and prior ~= def and current:Get() == def then
			current:Set(prior)
			if current:Get() ~= prior then return end
		end
	end
	to:Properties(L("arc_bind_clone_combo_name"), nil, ui.clone_key_mode:Get() == 1)
	if type(to.SetToggled) == "function" then to:SetToggled(false) end
	ui.clone_keys_moved:Set(true)
	ui.old_clone_keys = nil
end

function script.OnScriptsLoaded()
	H.upd_dedup_on_load()
	H.migrate_layout()
	H.migrate_controls()
	H.migrate_threats()
	H.migrate_clone_key()
	H.migrate_visual_styles()
	H.cfg_init()
	H.sync_combat_layout()
	if H.upd_kv_get("mig_bttf_101", "") ~= "1" then
		if ui.bt_teamfight and ui.bt_teamfight:Get() == 1 then
			ui.bt_teamfight:Set(0)
		end
		H.upd_kv_set("mig_bttf_101", "1")
	end
	H.seed_double()
	H.cfg_first_backup()
	refresh_disabled()
	H.upd_refresh_ui()
end

H.wire_ui_buttons()
H.cfg_init()
H.sync_combat_layout()
if ui.dfield_overlap:Get() < 2 then ui.dfield_overlap:Set(2) end
H.upd_refresh_ui()

return script
