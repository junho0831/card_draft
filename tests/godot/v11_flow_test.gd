extends SceneTree

const Storage = preload("res://src/services/game_storage.gd")
const PlayReview = preload("res://src/services/play_review.gd")
var failures: Array[String] = []
var main: Node

func _init() -> void:
	if not Storage.prepare_test_directory():
		quit(2)
		return
	run.call_deferred()

func check(ok: bool, message: String) -> void:
	if not ok:
		failures.append(message)

func settle() -> void:
	for i in range(6):
		await process_frame

func touch(point: Vector2, pressed: bool, canceled: bool = false) -> void:
	var event := InputEventScreenTouch.new()
	event.position = point
	event.pressed = pressed
	event.canceled = canceled
	root.push_input(event, true)

func first_hand_point(battle) -> Vector2:
	var card: Dictionary = battle.player.hand[0]
	var face: Control = battle._hand_card_control(int(card.get("_hand_slot", 0)))
	return face.get_global_rect().intersection(battle.hand_scroll.get_global_rect()).get_center()

func drop_first_card(battle, canceled: bool = false) -> void:
	var hand_point := first_hand_point(battle)
	var lane_point: Vector2 = battle.player_field_slots[0].get_global_rect().get_center()
	touch(hand_point, true)
	var drag := InputEventScreenDrag.new()
	drag.position = Vector2(hand_point.x, lane_point.y)
	drag.relative = drag.position - hand_point
	root.push_input(drag, true)
	check(battle.is_dragging_hand_card, "upward native touch starts a hand drag")
	touch(lane_point, false, canceled)
	await settle()

func run() -> void:
	root.size = Vector2i(667, 375)
	main = preload("res://src/core/Main.tscn").instantiate()
	main.set_meta("disable_window_mode_changes", true)
	main.set_meta("disable_timed_battle_fx", true)
	main.set_meta("layout_viewport_override", root.size)
	main.set_meta("display_safe_area_override", Rect2(44, 0, root.size.x - 88, root.size.y - 21))
	root.add_child(main)
	main.pending_guided_run = true
	main._init_run("human")
	main.run_flow.prepare_battle("normal")
	var battle = main.battle_screen
	await settle()
	check(battle.landscape_view.center_guidance.text.contains("5칸"), "first battle teaches the five-slot lane")
	var safe: Rect2 = main.modal_layer.get_global_rect()
	check(safe.encloses(battle.landscape_view.undo_button.get_global_rect()) and safe.encloses(battle.end_turn_button.get_global_rect()), "guided battle controls fit inside the phone safe area")
	battle.player.hand = [main.card_db.get_card("militia")]
	battle.player.mana = 10
	battle._ensure_hand_visual_slots()
	battle._refresh_ui()
	await settle()
	var before: String = JSON.stringify(battle._battle_position())
	var starting_field_size: int = battle.player.field.size()
	var hand_point := first_hand_point(battle)
	touch(hand_point, true)
	await create_timer(0.48).timeout
	touch(hand_point, false)
	await settle()
	check(is_instance_valid(battle.landscape_view.card_dialog), "native long press opens the enlarged card")
	check(JSON.stringify(battle._battle_position()) == before, "long press and release do not play the card")
	battle.landscape_view.close_detail()
	await settle()
	await drop_first_card(battle, true)
	check(not is_instance_valid(battle.landscape_view.card_dialog), "cancelled touch never opens a confirmation")
	await drop_first_card(battle)
	check(is_instance_valid(battle.landscape_view.confirm_button), "dropping a card opens confirmation")
	check(JSON.stringify(battle._battle_position()) == before, "drop leaves both sides and mana intact")
	if is_instance_valid(battle.landscape_view.card_dialog):
		battle.landscape_view.card_dialog.close_button.pressed.emit()
	await settle()
	check(JSON.stringify(battle._battle_position()) == before, "cancel keeps the original combat state")
	await drop_first_card(battle)
	if is_instance_valid(battle.landscape_view.confirm_button):
		await battle.landscape_view.confirm_card()
	check(battle.player.hand.is_empty() and battle.player.field.size() > starting_field_size and int(battle.battle_state.cards_played_this_turn) == 1,
		"confirm plays the card once")
	check(battle._can_undo() and not battle.landscape_view.undo_button.disabled, "undo is available after resolution")
	main.current_run = main.run_store.load_or_empty(Storage.run_path())
	main.run_flow.continue_run()
	await settle()
	var previous: Dictionary = battle.undo_position.duplicate(true)
	battle.landscape_view.undo_button.pressed.emit()
	await settle()
	check(JSON.stringify(battle._serialize_side(battle.player)) == JSON.stringify(battle._restore_side(previous.get("player", {}), "")) \
		and JSON.stringify(battle._serialize_side(battle.opponent)) == JSON.stringify(battle._restore_side(previous.get("opponent", {}), "")),
		"undo after resume restores both sides")
	check(not main.current_run.get("first_play_actions", {}).get("summoned", false), "undo rolls back tutorial progress")
	check(not battle._can_undo() and battle.landscape_view.undo_button.disabled, "undo is consumed after one use")
	main.current_run = main.run_store.load_or_empty(Storage.run_path())
	main.run_flow.continue_run()
	check(battle.undo_used, "reloading cannot replenish undo")
	await battle._start_turn(battle.player, true)
	check(not battle.undo_used and not battle._can_undo(), "next turn resets undo but requires an action")
	await battle._on_race_power_pressed()
	check(battle._can_undo() and main.current_run.get("tutorial_power_used", false), "using the ultimate advances the tutorial")
	battle._undo_last_action()
	check(not battle.battle_state.race_power_used and not main.current_run.get("tutorial_power_used", false), "undo restores the ultimate and its lesson")
	battle.opponent.health = 0
	await battle._check_game_over()
	var reward: Dictionary = main.current_run.get("pending_card_reward", {})
	check(main.active_screen == "reward" and reward.get("choices", []).size() == 3, "first win opens a three-card draft")
	var deck_before: Array = main.current_run.deck_ids.duplicate()
	var skip := main.find_child("SkipDraft", true, false) as Button
	if is_instance_valid(skip):
		skip.pressed.emit()
	check(is_instance_valid(skip) and main.active_screen == "map" and main.current_run.deck_ids == deck_before, "skip adds no card and advances")

	for act in [1, 2]:
		main.current_run.act = act
		main.current_run.current_node_index = 2
		main.current_run.pending_card_reward = {"choices": ["militia", "forest_archer", "bone_soldier"], "battle_tier": "normal"}
		main._show_card_reward()
		await settle()
		var remove := main.find_child("FreeRewardCardRemoval", true, false) as Button
		check(is_instance_valid(remove), "a free removal is offered in act %d" % act)
		if not is_instance_valid(remove):
			continue
		check(main.root_scroll.get_global_rect().encloses(remove.get_global_rect()), "free removal is visible above the draft footer")
		remove.pressed.emit()
		main.current_run = main.run_store.load_or_empty(Storage.run_path())
		main.run_flow.continue_run()
		check(main.active_screen == "remove_card", "removal choice survives resume")
		var before_count: int = main.current_run.deck_ids.size()
		main._cancel_pending_subscreen()
		check(main.active_screen == "reward" and main.current_run.deck_ids.size() == before_count, "cancel returns to the draft without spending the removal")
		main._show_remove_card_screen("전투 보상", "reward")
		var gold: int = main.current_run.gold
		var id: String = main.current_run.deck_ids[0]
		main._remove_card_from_run(id)
		main._remove_card_from_run(id)
		check(main.current_run.deck_ids.size() == before_count - 1 and int(main.current_run.gold) == gold, "free removal consumes exactly one copy")
		check(not main.run_store.has_free_removal(main.current_run), "same reward cannot grant a second removal")
		await settle()
	check(not main.run_store.can_remove_card(main.current_run), "two removals exhaust the run allowance")

	var marker := Storage.path_for("review_attempt_test")
	check(not PlayReview.claim_attempt(marker, false) and not FileAccess.file_exists(marker), "loss never reserves a prompt")
	check(PlayReview.claim_attempt(marker, true), "fresh win reserves the one prompt")
	check(not PlayReview.claim_attempt(marker, true), "subsequent wins cannot prompt again")
	main.queue_free()
	await settle()
	for failure in failures:
		printerr(failure)
	print("PASS v1.1 battle, draft, removal and review gates" if failures.is_empty() else "FAIL v1.1 flow")
	quit(0 if failures.is_empty() else 1)
