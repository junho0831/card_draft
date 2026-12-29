extends RefCounted
## Versioned run rules. Missing versions always retain the original rules.

static var _encounters: Dictionary = {}
const BOSS_HP := {"border_guardian": 28, "undead_king": 32, "necro_lord": 30}
const FIRST_ROLES := ["기존 장점 강화", "다른 연계 연결", "상황 대응"]

static func is_v2(run: Dictionary) -> bool:
	return int(run.get("rules_version", 1)) >= 2

static func assisted(run: Dictionary) -> bool:
	return is_v2(run) and bool(run.get("first_run_assist", false)) and String(run.get("result", "")).is_empty()

static func first_battle(run: Dictionary) -> bool:
	return assisted(run) and int(run.get("act", 1)) == 1 and int(run.get("current_node_index", 0)) == 0

static func teaching_core_rules(run: Dictionary) -> bool:
	return assisted(run) and int(run.get("enemies_defeated", 0)) < 3

static func encounter(race: String) -> Dictionary:
	if _encounters.is_empty():
		var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://data/first_encounters.json"))
		if parsed is Dictionary:
			_encounters = parsed
	return Dictionary(_encounters.get(race, {})).duplicate(true)

static func intro_available(profile: Dictionary) -> bool:
	return not bool(profile.get("first_run_v2_started", false)) and not bool(profile.get("first_intro_completed", false)) and int(profile.get("learning_stage", 0)) < 5

static func configure(run: Dictionary, guided: bool, enemy_service) -> void:
	run["rules_version"] = 2
	run["first_run_assist"] = guided
	run["first_intro_completed"] = false
	run["run_finishers"] = []
	run["chosen_reward_cards"] = []
	var bosses := {}
	for act_index in range(run.get("map_nodes", []).size()):
		var boss: Dictionary = enemy_service.pick_enemy(act_index + 1, "boss")
		bosses[str(act_index + 1)] = String(boss.get("id", ""))
	run["act_bosses"] = bosses

static func boss_for_run(run: Dictionary, enemy_service) -> Dictionary:
	var id := String(Dictionary(run.get("act_bosses", {})).get(str(int(run.get("act", 1))), ""))
	var boss: Dictionary = enemy_service.enemy_by_id(id)
	if not boss.is_empty() and is_v2(run):
		boss["base_hp"] = int(BOSS_HP.get(id, boss.get("base_hp", 20)))
		boss["rules_version"] = 2
	return boss

static func boss_summary(id: String) -> String:
	match id:
		"border_guardian": return "짝수 적 턴: 예고한 선봉 공격 +2 · 먼저 처치하면 취소"
		"undead_king": return "짝수 적 턴: 해골 2기 증원 · 그 턴 공격 불가"
		"necro_lord": return "매 적 턴: 저주 +1 · 다음 내 턴에 피해"
	return ""

static func prepare_reward(run: Dictionary, reward: Dictionary) -> void:
	if not is_v2(run) or bool(reward.get("presentation_ready", false)):
		return
	var ids: Array = reward.get("choices", [])
	var roles := {}
	var reasons := {}
	if first_battle(run):
		var config := encounter(String(run.get("race_id", "human")))
		ids = config.get("first_rewards", []).duplicate()
		for i in range(ids.size()):
			roles[ids[i]] = FIRST_ROLES[i]
			reasons[ids[i]] = config.reward_reasons[i]
	else:
		var labels := ["보스 영입", "주력 강화", "보조 연계"] if String(reward.get("battle_tier", "")) == "boss" else ["주력 강화", "보조 연계", "새로운 방향"]
		for i in range(ids.size()):
			roles[ids[i]] = labels[mini(i, 2)]
	ids.shuffle()
	reward["choices"] = ids
	reward["choice_roles"] = roles
	reward["choice_reasons"] = reasons
	reward["presentation_ready"] = true

static func claim_reward(run: Dictionary, reward: Dictionary, card_id: String) -> void:
	if not is_v2(run):
		return
	var chosen: Array = run.get("chosen_reward_cards", [])
	chosen.append(card_id)
	run["chosen_reward_cards"] = chosen
	if assisted(run) and String(reward.get("battle_tier", "")) in ["normal", "elite", "boss"]:
		run["opening_reward_card"] = card_id

static func arrange_opening(deck: Array, run: Dictionary) -> void:
	var wanted: Array = encounter(String(run.get("race_id", "human"))).get("opening_hand", []) if first_battle(run) else []
	var guaranteed := String(run.get("opening_reward_card", ""))
	if assisted(run) and not guaranteed.is_empty() and not first_battle(run):
		wanted = [guaranteed]
	var selected: Array = []
	for id in wanted:
		for i in range(deck.size()):
			if String(deck[i].get("id", "")) == String(id):
				selected.append(deck.pop_at(i))
				break
	selected.reverse()
	deck.append_array(selected)
	# The caller commits the first battle snapshot in the same run save.
	run.erase("opening_reward_card")

static func end_assistance(run: Dictionary, profile: Dictionary) -> void:
	if not is_v2(run):
		return
	if bool(run.get("first_run_assist", false)):
		profile["first_run_v2_started"] = true
	run["first_run_assist"] = false
	run.erase("opening_reward_card")
