extends SceneTree
## Rendered mouse/touch-path checks. Uses isolated saves, never the player's data.
const Storage = preload("res://src/services/game_storage.gd")
const Experience = preload("res://src/services/run_experience.gd")
var main
var input = preload("res://tests/godot/ui_input_test.gd").new()
var failures: Array[String] = []
var mobile := false

func _init() -> void:
	if not Storage.prepare_test_directory():
		quit(2)
		return
	mobile = OS.get_cmdline_user_args().has("--mobile")
	call_deferred("run")

func check(ok: bool, message: String) -> void:
	if not ok: failures.append(message)

func settle() -> void:
	for i in range(8): await process_frame
	await create_timer(0.25).timeout

func capture(name: String) -> void:
	await settle()
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(Storage.path_for(name + ".png"))

func click(control: Control) -> void:
	await input.click(control, self)
	await settle()

func play(id: String) -> bool:
	var battle = main.battle_screen
	for i in range(battle.player.hand.size()):
		var card: Dictionary = battle.player.hand[i]
		if String(card.id) != id: continue
		var face: Control = battle._hand_card_control(int(card.get("_hand_slot", i)))
		if not is_instance_valid(face):
			check(false, "card face exists: " + id)
			return false
		battle.hand_scroll.ensure_control_visible(face)
		await settle()
		var spot: Vector2 = face.get_global_rect().position + Vector2(12, 18)
		for pressed in [true, false]:
			var event := InputEventMouseButton.new()
			event.button_index = MOUSE_BUTTON_LEFT
			event.position = spot
			event.global_position = spot
			event.pressed = pressed
			root.push_input(event, true)
			await process_frame
		await settle()
		if is_instance_valid(battle.landscape_view.card_dialog):
			await click(battle.landscape_view.confirm_button)
		check(main.current_run.get("intro_cards_played", []).has(id), "real GUI input plays " + id)
		return true
	check(false, "card exists in hand: " + id)
	return false

func run() -> void:
	var viewport := Vector2i(844, 390) if mobile else Vector2i(1280, 720)
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(viewport)
	root.size = viewport
	main = preload("res://src/core/Main.tscn").instantiate()
	main.set_meta("disable_window_mode_changes", true)
	main.set_meta("layout_viewport_override", viewport)
	main.set_meta("disable_timed_battle_fx", true)
	root.add_child(main)
	main.touch_input_active = mobile
	main._apply_root_layout()
	await settle()
	for race in ["human", "elf", "undead"]:
		main.player_profile["learning_stage"] = 0
		main.player_profile["first_run_v2_started"] = false
		main.player_profile["first_intro_completed"] = false
		main._start_new_run()
		await settle()
		var selection = main.active_screen_controller
		await click(selection.race_buttons[race])
		if race == "human": await capture("01_faction_choice")
		await click(selection.start_button)
		check(main.current_run.get("race_id") == race and Experience.first_battle(main.current_run), "GUI starts " + race + " intro")
		if race == "human":
			await capture("02_map_boss_preview")
			var preview: Control = main.root_box.find_child("MapBossPreview", true, false)
			check(preview != null and main.root_scroll.get_global_rect().encloses(preview.get_global_rect()), "boss preview is visible on entry without scrolling")
		main._enter_current_node()
		await capture(race + "_entry")
		var battle = main.battle_screen
		var unchanged := JSON.stringify([battle.player, battle.opponent, main.current_run])
		await click(battle.recommended_action_button)
		check(unchanged == JSON.stringify([battle.player, battle.opponent, main.current_run]), "GUI help preserves combat")
		match race:
			"human":
				await play("militia")
				await play("militia")
				await click(battle.race_power_button)
			"elf":
				await click(battle.race_power_button)
				await play("forest_archer")
				await play("elven_insight")
				await play("gale_shot")
			"undead":
				await play("bone_soldier")
				await click(battle.race_power_button)
				var index := -1
				for i in range(battle.player.field.size()):
					if battle.player.field[i].id == "bone_soldier": index = i
				if index >= 0:
					await click(input.find_button(battle.player_field_slots[index], ""))
		check(not String(main.current_run.get("intro_payoff", "")).is_empty(), "GUI realizes " + race + " payoff")
		await capture(race + "_payoff")
		# Finish through the real combat input executor; no fabricated victory state.
		for step in range(40):
			if main.active_screen != "battle" or battle.game_over: break
			if not battle.pending_action.is_empty():
				await click(input.find_button(battle.player_field_slots[0], ""))
			elif is_instance_valid(battle.landscape_view.card_dialog):
				await click(battle.landscape_view.confirm_button)
			else:
				await battle._execute_recommended_action(battle._recommended_action_state())
			await settle()
		check(main.active_screen == "reward", race + " reaches actual first reward")
		if main.active_screen != "reward": continue
		await capture(race + "_reward")
		var reward_screen = main.active_screen_controller
		check(reward_screen.selected_card_id.is_empty() and reward_screen.reference_claim.disabled, "reward does not preselect a card")
		var id: String = main.current_run.pending_card_reward.choices[0]
		var face: Control = reward_screen.reference_cards[id]
		check(main.root_scroll.get_global_rect().encloses(face.get_global_rect()), "reward card is fully above the fixed footer")
		await click(face)
		if mobile:
			await capture(race + "_reward_detail")
			await click(reward_screen.detail_overlay.find_child("EconomyDetailAction", true, false))
		else:
			await click(reward_screen.reference_claim)
		check(main.active_screen == "map", "GUI claims reward and reaches ordinary map")
		check(main.current_run.get("opening_reward_card") == id, "GUI reward sets single-use opening card")
		# Skip the noncombat branch in this rendered scenario; its normal flow has regression coverage.
		main.current_run.current_node_index = 2
		main.run_flow.prepare_battle("normal")
		await capture(race + "_next_battle")
		check(battle.player.hand.any(func(c): return c.id == id), "next rendered battle has the selected card")
	for id in Experience.BOSS_HP:
		main.pending_guided_run = false
		main._init_run("human", "human_legion")
		main.current_run.act_bosses["1"] = id
		main.current_run.current_node_index = 4
		main.run_flow.prepare_battle("boss")
		var battle = main.battle_screen
		battle.battle_state.boss_turn_count = 1
		battle._ensure_battle_unit_ids()
		battle.battle_state["boss_target_id"] = int(battle.opponent.field[0].battle_unit_id)
		battle._refresh_ui()
		await capture("boss_" + id)
		check(battle._next_enemy_action_text().contains("보스:"), "rendered boss exposes next action")
		var telegraph: Control = battle.landscape_view.boss_telegraph
		check(is_instance_valid(telegraph) and battle.landscape_view.get_global_rect().encloses(telegraph.get_global_rect()), "boss telegraph is visible without hovering")
	# Isolated result-screen fixture; this is not evidence of a completed boss fight.
	main._finish_run(false)
	await capture("result")
	await click(input.find_button(main.modal_layer, "같은 세력 · 다른 전략"))
	check(main.active_screen == "race_selection" and main.pending_strategy_id == "human_elite", "result links to the alternate existing strategy")
	for failure in input.failures: failures.append(failure)
	var file := FileAccess.open(Storage.path_for("rendered_checks.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify({"viewport": [viewport.x, viewport.y], "failures": failures}, "\t"))
	main._clear_screen()
	main.queue_free()
	await process_frame
	await process_frame
	for failure in failures: printerr(failure)
	print("%s rendered run experience %s" % ["PASS" if failures.is_empty() else "FAIL", viewport])
	quit(0 if failures.is_empty() else 1)
