extends RefCounted

const MAIN = preload("res://src/core/Main.tscn")
const Experience = preload("res://src/services/run_experience.gd")
const Storage = preload("res://src/services/game_storage.gd")
const Reward = preload("res://src/ui/screens/reward_screen.gd")
const Policy = preload("res://src/battle/battle_enemy_policy.gd")
var failures: Array[String] = []
var count := 0
var main

func check(ok: bool, message: String) -> void:
	count += 1
	if not ok: failures.append(message)

func run() -> Dictionary:
	main = MAIN.instantiate()
	main.set_meta("disable_window_mode_changes", true)
	main.set_meta("disable_timed_battle_fx", true)
	main.set_meta("disable_battle_ui_rerender", true)
	Engine.get_main_loop().root.add_child(main)
	var profile: Dictionary = main.player_profile.duplicate(true)
	for race in ["human", "elf", "undead"]:
		await _intro(race)
	await _reward_and_resume()
	await _bosses()
	_legacy_rules()
	await _detached_auto_turn()
	main.player_profile = profile
	main._save_profile()
	main._clear_run()
	main._clear_screen()
	main.queue_free()
	return {"count": count, "failures": failures}

func start_intro(race: String) -> void:
	main.player_profile["first_run_v2_started"] = false
	main.player_profile["first_intro_completed"] = false
	main.player_profile["learning_stage"] = 0
	main._start_new_run()
	main._init_run(race)
	main.run_flow.prepare_battle("normal")

func play(id: String, target_id: int = -1) -> bool:
	var battle = main.battle_screen
	for i in range(battle.player.hand.size()):
		if String(battle.player.hand[i].id) == id:
			check(battle._can_play_card(battle.player, battle.player.hand[i], "player"), "%s is affordable and has a valid board" % id)
			await battle._on_hand_card_pressed(i, target_id, true)
			return true
	check(false, "required card %s exists in the actual hand" % id)
	return false

func _intro(race: String) -> void:
	start_intro(race)
	var battle = main.battle_screen
	var config := Experience.encounter(race)
	check(main.current_run.rules_version == 2 and Experience.first_battle(main.current_run), "%s new intro is versioned" % race)
	check(main.current_run.deck_ids.size() == 10 and not main.current_run.has("lesson_reserve"), "intro uses ten real cards without duplicate lesson units")
	check(main.current_run.relic_ids == [config.relic_id], "%s starts with its working relic" % race)
	check(main._lesson_stage() == 5 and battle._can_use_race_power(), "full mechanics are open in the first battle")
	check(int(battle.opponent.health) == int(config.enemy_hp), "intro uses faction-specific enemy health")
	var deck_counts := {}
	for id in main.current_run.deck_ids: deck_counts[id] = int(deck_counts.get(id, 0)) + 1
	var actual_counts := {}
	for card in battle.player.hand + battle.player.deck: actual_counts[card.id] = int(actual_counts.get(card.id, 0)) + 1
	check(deck_counts == actual_counts, "curated hand neither adds nor loses cards")
	var before := JSON.stringify([battle.player, battle.opponent, main.current_run])
	await battle._on_recommended_action_pressed()
	check(before == JSON.stringify([battle.player, battle.opponent, main.current_run]), "intro help never executes the suggestion")
	match race:
		"human":
			await play("militia")
			await play("militia")
			check(bool(battle.player.field.back().can_attack), "second summon really becomes ready")
			var old_attack: int = battle.player.field[0].attack
			await battle._on_race_power_pressed()
			check(int(battle.player.field[0].attack) == old_attack + 1, "human ultimate really buffs the army")
		"elf":
			await battle._on_race_power_pressed()
			await play("forest_archer")
			await play("elven_insight")
			var hp: int = battle.opponent.health
			await play("gale_shot")
			check(bool(main.current_run.get("intro_gale_success", false)), "third-card shot is recognized only after playing it")
			check(int(battle.opponent.health) < hp or battle.opponent.field.is_empty(), "the shot damages the actual enemy")
			check(battle.battle_state.combo_finisher_used, "draw sequence triggers the real three-card finisher")
		"undead":
			await play("bone_soldier")
			battle._ensure_battle_unit_ids()
			var id := -1
			for unit in battle.player.field:
				if unit.id == "bone_soldier": id = int(unit.battle_unit_id)
			var old_hp: int = battle.opponent.health
			await battle._on_race_power_pressed()
			var unchanged := JSON.stringify([battle.player, battle.opponent])
			battle._cancel_ally_selection()
			check(unchanged == JSON.stringify([battle.player, battle.opponent]) and not battle.battle_state.race_power_used, "cancelled sacrifice spends no power or units")
			await battle._on_race_power_pressed(id)
			check(battle.battle_state.necromancer_ring_used and int(battle.opponent.health) <= old_hp - 5, "sacrifice produces death damage and a real resurrection")
	check(not String(main.current_run.get("intro_payoff", "")).is_empty(), "%s actual success is explained" % race)
	battle._store_battle_snapshot()
	var snapshot: Dictionary = main.current_run.battle_snapshot.duplicate(true)
	var saved_hand: Array = snapshot.player.hand.duplicate(true)
	battle._restore_battle_snapshot(snapshot)
	check(battle.player.hand == saved_hand and not String(main.current_run.get("intro_payoff", "")).is_empty(), "restore retains actual hand and intro progress")

func _reward_and_resume() -> void:
	start_intro("human")
	var battle = main.battle_screen
	var reward: Dictionary = battle._apply_battle_victory_rewards()
	check(reward.choices.size() == 3 and reward.choices.has("corpse_explosion"), "first reward is the authored three-direction offer")
	var roles: Dictionary = reward.choice_roles.duplicate(true)
	var order: Array = reward.choices.duplicate()
	Experience.prepare_reward(main.current_run, reward)
	check(reward.choices == order and reward.choice_roles == roles, "rebuilding an offer never reshuffles roles")
	main.current_run["active_enemy"] = {}
	main.current_run["battle_snapshot"] = {}
	main.current_run["pending_card_reward"] = reward
	main._save_run()
	var restored: Dictionary = main.run_store.load_or_empty(Storage.run_path())
	check(restored.pending_card_reward.choices == order and restored.pending_card_reward.choice_roles == roles, "offer order and role identity survive disk reload")
	main.current_run = restored
	main._show_card_reward()
	var screen = main.active_screen_controller
	check(screen.selected_card_id.is_empty() and screen.reference_claim.disabled, "v2 offers require an explicit choice")
	screen._select_reference_reward("corpse_explosion")
	check(not screen.reference_claim.disabled, "choosing a card enables claim")
	screen._claim_reference_reward()
	check(main.current_run.get("opening_reward_card") == "corpse_explosion", "chosen battle reward is guaranteed once")
	check(main.current_run.current_node_index == 1 and main.player_profile.first_intro_completed, "first reward ends intro and opens normal route")
	var amount: int = main.current_run.deck_ids.count("corpse_explosion")
	screen._claim_card_reward("corpse_explosion")
	check(main.current_run.deck_ids.count("corpse_explosion") == amount, "stale reward cannot claim twice")
	main.current_run.current_node_index = 2
	main.run_flow.prepare_battle("normal")
	check(battle.player.hand.any(func(c): return c.id == "corpse_explosion"), "next battle contains selected reward in its actual opening hand")
	check(not main.current_run.has("opening_reward_card"), "guarantee is consumed by fresh battle creation")
	var original_hand := JSON.stringify(battle.player.hand)
	main.run_flow.continue_run()
	check(JSON.stringify(battle.player.hand) == original_hand, "continue neither redraws nor duplicates the reward")
	var first: Dictionary = {"choices": ["militia"], "battle_tier": "normal"}
	Experience.claim_reward(main.current_run, first, "militia")
	Experience.claim_reward(main.current_run, first, "knight_spearman")
	check(main.current_run.opening_reward_card == "knight_spearman", "last acquired battle reward replaces previous guarantee")
	main.current_run.deck_ids.erase("knight_spearman")
	var deck: Array = main.card_db.build_deck_from_ids(main.current_run.deck_ids)
	var n := deck.size()
	main.current_run.opening_reward_card = "missing"
	Experience.arrange_opening(deck, main.current_run)
	check(deck.size() == n and not main.current_run.has("opening_reward_card"), "removed or missing guaranteed card never creates a copy")
	main.current_run["active_enemy"] = {}
	main.current_run["battle_snapshot"] = {}
	main.current_run["opening_reward_card"] = "militia"
	main.current_run["pending_subscreen"] = {"source": "rest_upgrade"}
	main._upgrade_card_in_run("militia")
	check(main.current_run.get("opening_reward_card") == "militia_plus", "upgrading the selected card updates the guaranteed copy")
	main.current_run["pending_subscreen"] = {"source": "event_complete"}
	main._remove_card_from_run("militia_plus")
	check(not main.current_run.has("opening_reward_card"), "removing the selected copy clears its guarantee immediately")
	main.current_run["opening_reward_card"] = "militia"
	main.current_run["pending_subscreen"] = {"source": "event_complete"}
	main._remove_card_from_run("militia")
	check(not main.current_run.has("opening_reward_card") and main.current_run.deck_ids.has("militia"), "removal cancels the guarantee even when other copies remain")
	Experience.end_assistance(main.current_run, main.player_profile)
	Experience.claim_reward(main.current_run, first, "militia")
	check(not main.current_run.has("opening_reward_card"), "ended assistance grants no further guarantees")
	main._start_new_run()
	check(not main.pending_guided_run, "next run defaults to ordinary strategy selection")

func _bosses() -> void:
	main.pending_guided_run = false
	main._init_run("human", "human_legion")
	var bosses: Dictionary = main.current_run.act_bosses.duplicate(true)
	main._save_run()
	main.run_flow.show_map()
	check(main.current_run.act_bosses == bosses, "opening the map cannot reroll bosses")
	for boss_id in Experience.BOSS_HP:
		main.current_run.act_bosses["1"] = boss_id
		main.current_run.current_node_index = 4
		main.current_run.battle_snapshot = {}
		main.run_flow.prepare_battle("boss")
		var battle = main.battle_screen
		check(int(battle.opponent.health) == int(Experience.BOSS_HP[boss_id]), "%s uses versioned health" % boss_id)
		check(main.current_run.active_enemy.id == boss_id, "battle uses the boss shown on the map")
		battle.battle_state.boss_turn_count = 1
		battle._ensure_battle_unit_ids()
		battle.battle_state["boss_target_id"] = int(battle.opponent.field[0].battle_unit_id)
		match boss_id:
			"border_guardian":
				var old: int = battle.opponent.field[0].attack
				check(battle._next_boss_pattern().amount == 2, "guardian predicts its exact buff")
				battle._apply_boss_pattern_on_turn_start()
				check(int(battle.opponent.field[0].attack) == old + 2, "guardian applies the predicted amount")
				battle.battle_state.boss_turn_count = 1
				battle.opponent.field.clear()
				var replacement := {"id": "militia", "name": "후속", "attack": 1, "health": 1, "max_health": 1, "can_attack": false}
				battle.opponent.field.append(replacement)
				battle._ensure_battle_unit_ids()
				check(battle._next_boss_pattern().kind == "cancelled", "killing the named target cancels rather than transferring the buff")
				battle._store_battle_snapshot()
				battle._restore_battle_snapshot(main.current_run.battle_snapshot)
				battle._apply_boss_pattern_on_turn_start()
				check(int(battle.opponent.field[0].attack) == 1, "cancelled target remains cancelled after restore")
			"undead_king":
				var before: int = battle.opponent.field.size()
				check(battle._next_boss_pattern().count == 2, "king previews two reinforcements")
				battle._apply_boss_pattern_on_turn_start()
				check(battle.opponent.field.size() == before + 2, "king summons exactly two skeletons")
				check(not battle.opponent.field.back().can_attack, "reinforcements cannot attack on their arrival turn")
				while battle.opponent.field.size() < 5: battle.opponent.field.append(battle.opponent.field.back().duplicate())
				battle.battle_state.boss_turn_count = 1
				check(battle._next_boss_pattern().count == 0, "full field blocks new skeletons")
			"necro_lord":
				battle.player.curses = 2
				check(battle._next_enemy_action_text().contains("저주 피해 3"), "curse preview includes pending and newly added curses")
				battle._apply_boss_pattern_on_turn_start()
				battle.current_player = "opponent"
				check(battle._predicted_curse_damage(battle._next_boss_pattern()) == 3, "enemy-turn preview does not add the next cycle twice")
				var hp: int = battle.player.health
				battle._apply_delayed_status(battle.player)
				check(int(battle.player.health) == hp - 3 and battle.player.curses == 0, "actual delayed curse equals preview")

func _legacy_rules() -> void:
	check(not Experience.is_v2({}) and not Experience.assisted({}), "unversioned saves stay on legacy rules")
	var old := {"choices": ["militia", "fireball"], "battle_tier": "normal"}
	var before := JSON.stringify(old)
	seed(1234)
	var rng := randi()
	seed(1234)
	Experience.prepare_reward({}, old)
	check(JSON.stringify(old) == before and randi() == rng, "legacy offers and RNG consumption remain unchanged")
	check(Policy.boss_pattern({"id": "border_guardian", "tier": "boss"}, 1, 1).kind == "buff", "legacy guardian retains every-turn buff")
	check(Policy.boss_pattern({"id": "undead_king", "tier": "boss"}, 3, 1).kind == "summon", "legacy king retains third-turn support")

func _detached_auto_turn() -> void:
	main.pending_guided_run = false
	main._init_run("human", "human_legion")
	main.run_flow.prepare_battle("normal")
	var battle = main.battle_screen
	var tree: SceneTree = main.get_tree()
	battle.inflight_actions = 1
	battle.auto_end_pending = true
	battle.call_deferred("_finish_exhausted_turn", battle.battle_state, int(battle.battle_state.get("player_turn_count", 0)))
	await tree.process_frame
	tree.root.remove_child(main)
	await tree.process_frame
	await tree.process_frame
	check(not battle.auto_end_pending, "deferred automatic turn safely stops when its scene detaches")
	battle.inflight_actions = 0
	tree.root.add_child(main)
