extends RefCounted

const MAX_MANA = 10
const MAX_FIELD = 5
const MAX_HAND_VISUAL_SLOTS = 10
const HAND_SLOT_PREFERENCE = [1, 3, 5, 7, 9, 0, 2, 4, 6, 8]
const Experience = preload("res://src/services/run_experience.gd")
const START_HAND = 5
const STARTING_MAX_MANA = 1
const TURN_TIME_SECONDS = 0.0
const ActionPreview = preload("res://src/battle/battle_action_preview.gd")
const SnapshotCodec = preload("res://src/battle/battle_snapshot_codec.gd")
const LayoutPolicy = preload("res://src/ui/layout_policy.gd")
const UiTokens = preload("res://src/ui/styles/ui_tokens.gd")
const EnemyPolicy = preload("res://src/battle/battle_enemy_policy.gd")
const LANDSCAPE_VIEW = preload("res://src/ui/components/landscape_battle_view.gd")
const UNDO_RUN_KEYS := ["first_play_actions", "lesson_actions", "intro_cards_played",
	"intro_gale_success", "intro_payoff", "run_finishers", "tutorial_power_used"]
var hero_impact_expected_hp := {}
var undo_position: Dictionary = {}
var undo_used := false

var landscape_view: Control
var presentation
var attack_executor
var leaving_battle := false
var inflight_actions := 0
var auto_end_pending := false
var floating_text_until := 0
var pending_action: Dictionary = {}
var reference_health_bars: Dictionary = {}
var reference_mana_label: Label
const BATTLE_MAX_CONTENT_WIDTH = 1440.0
const BATTLE_ACTION_DOCK_WIDTH = 420.0
const FIELD_OCCUPIED_SCALE = 1.06
const GUIDANCE_MODE_AUTO = "auto"
const GUIDANCE_MODE_GUIDED = "guided"
const GUIDANCE_MODE_HINT = "hint"
const PRESENTATION = preload("res://src/ui/components/battle_presentation.gd")
var detail_overlay: Control
const BATTLE_STYLES = preload("res://src/ui/styles/battle_styles.gd")
const BATTLE_FX_LAYER = preload("res://src/ui/effects/battle_fx_layer.gd")
const BATTLE_OBJECTIVE_SERVICE = preload("res://src/battle/battle_objective_service.gd")
const BATTLE_COMBO_FINISHER = preload("res://src/battle/battle_combo_finisher.gd")
const BATTLE_MOMENTUM_SERVICE = preload("res://src/battle/battle_momentum_service.gd")

var main
var root_box: VBoxContainer
var status_label: Label
var battle_guidance_label: Label
var battle_objective_label: Label
var ally_cancel_button: Button
var enemy_intent_label: Label
var battle_focus_label: Label
var battle_focus_panel: PanelContainer
var opponent_info: Label
var opponent_gauge_info: Label
var opponent_field_box: HBoxContainer
var hero_attack_button: Button
var race_power_button: Button
var recommended_action_button: Button
var battle_action_caption_label: Label
var detail_toggle_button: Button
var detail_panel: PanelContainer
var tutorial_panel: PanelContainer
var opponent_hero_target: Control
var player_hero_target: Control
var opponent_hero_target_badge: PanelContainer
var opponent_hero_target_badge_label: Label
var opponent_hero_target_hp_label: Label
var player_hero_target_hp_label: Label
var player_field_box: HBoxContainer
var player_info: Label
var player_gauge_info: Label
var hand_box: Control
var hand_scroll: ScrollContainer
var deck_count_label: Label
var turn_overlay: Panel
var turn_timer: Timer
var turn_timer_label: Label
var deck_list_label: RichTextLabel
var log_label: RichTextLabel
var end_turn_button: Button
var enemy_hero_name_label: Label
var enemy_hero_hp_label: Label
var enemy_hero_sub_label: Label
var player_hero_name_label: Label
var player_hero_hp_label: Label
var player_hero_sub_label: Label
var enemy_hand_count_label: Label
var enemy_deck_count_label: Label
var build_chip_box: BoxContainer
var mana_status_label: Label
var player_deck_status_label: Label
var player_field_status_label: Label
var opponent_field_slots: Array[Control] = []
var player_field_slots: Array[Control] = []
var card_preview_nodes: Array[Node] = []
var player = {}
var opponent = {}
var hover_popup: PanelContainer = null
var last_player_mana: int = 0
var last_player_deck_count: int = 0
var last_player_discard_count: int = 0
var battle_detail_visible = false
var hand_render_signature: String = ""
var last_hand_layout_width: float = 0.0
var player_field_signature: String = ""
var opponent_field_signature: String = ""
var interaction_hint := ""
var interaction_hint_until := 0
var deck_render_signature: String = ""
var battle_fx_layer: Control
var battle_objectives = BATTLE_OBJECTIVE_SERVICE.new()
var combo_finisher = BATTLE_COMBO_FINISHER.new()
var battle_momentum = BATTLE_MOMENTUM_SERVICE.new()
var selected_hand_slot: int = -1
var is_dragging_hand_card: bool = false
var drag_candidate_index: int = -1
var drag_start_mouse_pos: Vector2 = Vector2.ZERO
var drag_preview_card: Control = null


func _show_hover_popup(node: Control, title_text: String, description_text: String, accent_color: Color) -> void:
	if _uses_touch_hand_selection():
		return
	if _should_skip_timed_battle_fx():
		return
	_hide_hover_popup()

	hover_popup = PanelContainer.new()
	var popup_width: float = 320.0 if not _is_tight_battle_layout() else 280.0
	hover_popup.custom_minimum_size = Vector2(popup_width, 0)
	hover_popup.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var style: StyleBoxFlat = _make_modern_style(Color(0.055, 0.065, 0.08, 0.98).lerp(accent_color, 0.08), accent_color.darkened(0.08), 1, 8, 12)
	style.content_margin_left = 14
	style.content_margin_top = 12
	style.content_margin_right = 14
	style.content_margin_bottom = 12
	hover_popup.add_theme_stylebox_override("panel", style)

	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover_popup.add_child(box)

	var title_label: Label = main._make_label(title_text, 16, accent_color.lightened(0.24))
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	title_label.add_theme_constant_override("outline_size", 5)
	title_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	box.add_child(title_label)

	var sep: HSeparator = HSeparator.new()
	sep.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(sep)

	var desc_label = RichTextLabel.new()
	desc_label.bbcode_enabled = true
	desc_label.text = description_text
	desc_label.add_theme_font_size_override("normal_font_size", 13)
	desc_label.add_theme_color_override("default_color", Color(0.92, 0.94, 0.98, 1.0))
	desc_label.add_theme_constant_override("outline_size", 3)
	desc_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	desc_label.fit_content = true
	desc_label.scroll_active = false
	desc_label.custom_minimum_size = Vector2(popup_width - 28.0, 0)
	desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(desc_label)

	main.modal_layer.add_child(hover_popup)

	var global_pos: Vector2 = node.global_position
	var size_y: float = hover_popup.size.y if hover_popup.size.y > 0 else 82.0
	var viewport_size: Vector2 = main.get_viewport_rect().size

	var target_pos = Vector2(
		clamp(global_pos.x + (node.size.x - popup_width) / 2.0, 10.0, viewport_size.x - popup_width - 10.0),
		clamp(global_pos.y - size_y - 12.0, 10.0, viewport_size.y - size_y - 10.0)
	)

	hover_popup.position = target_pos + Vector2(0, 10.0)
	hover_popup.scale = Vector2(0.82, 0.82)
	hover_popup.pivot_offset = Vector2(popup_width / 2.0, size_y)
	hover_popup.modulate.a = 0.0

	var tween: Tween = main.create_tween()
	tween.set_parallel(true)
	tween.tween_property(hover_popup, "modulate:a", 1.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(hover_popup, "position", target_pos, 0.16).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.tween_property(hover_popup, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _hide_hover_popup() -> void:
	if hover_popup != null and is_instance_valid(hover_popup):
		hover_popup.queue_free()
	hover_popup = null

var current_player = "player"
var selected_attacker = -1
var game_over = false
var battle_finished = false
var input_locked = false
var battle_state = {}
var battle_tier = "normal"

const ENEMY_HERO_ART = 11
const PLAYER_HERO_ART = 8

func _init(main_ref) -> void:
	main = main_ref
	presentation = preload("res://src/ui/components/battle_presentation_session.gd").new(self)
	attack_executor = preload("res://src/battle/battle_attack_executor.gd").new(self)
	root_box = main.root_box

func _on_turn_timeout() -> void:
	pass # Deliberate, untimed turns.

func _save_run() -> void:
	main._save_run()

func _serialize_side(side: Dictionary) -> Dictionary:
	return SnapshotCodec.side(side)

func _restore_side(snapshot: Dictionary, fallback_name: String) -> Dictionary:
	return SnapshotCodec.side(snapshot, fallback_name)

func _store_battle_snapshot() -> void:
	_ensure_battle_unit_ids()
	if main.active_screen != "battle" or battle_finished or main.current_run.is_empty():
		return
	var snapshot := _battle_position()
	snapshot["undo_position"] = undo_position
	snapshot["undo_used"] = undo_used
	main.current_run["battle_snapshot"] = snapshot
	_save_run()

func _battle_position() -> Dictionary:
	return {
		"battle_tier": battle_tier,
		"current_player": current_player,
		"selected_attacker": selected_attacker,
		"input_locked": input_locked,
		"player": _serialize_side(player),
		"opponent": _serialize_side(opponent),
		"log_text": "" if log_label == null else log_label.text,
		"turn_timer_left": 0.0 if turn_timer == null or turn_timer.is_stopped() else turn_timer.time_left,
		"strategy_metrics": Dictionary(battle_state.get("strategy_metrics", {})).duplicate(true),
		"battle_objective": Dictionary(battle_state.get("battle_objective", {})).duplicate(true),
		"battle_state_flags": SnapshotCodec.flags(battle_state),
	}

func _capture_undo_position() -> void:
	if undo_used or current_player != "player":
		return
	_ensure_battle_unit_ids()
	undo_position = _battle_position()
	var run_progress := {}
	for key in UNDO_RUN_KEYS:
		if main.current_run.has(key):
			run_progress[key] = main.current_run[key]
	undo_position["run_progress"] = run_progress.duplicate(true)

func _can_undo() -> bool:
	return not undo_used and not undo_position.is_empty() and not leaving_battle \
		and not _is_player_input_locked() and main.active_screen == "battle" \
		and pending_action.is_empty() and inflight_actions == 0 and not attack_executor.busy

func _undo_last_action() -> void:
	if not _can_undo():
		return
	var position := undo_position
	var run_progress: Dictionary = position.get("run_progress", {})
	for key in UNDO_RUN_KEYS:
		if run_progress.has(key):
			main.current_run[key] = run_progress[key]
		else:
			main.current_run.erase(key)
	position["undo_used"] = true
	position["selected_attacker"] = -1
	hero_impact_expected_hp.clear()
	main._clear_screen()
	_restore_battle_snapshot(position)
	_add_log("마지막 행동을 되돌렸습니다.")
	_store_battle_snapshot()

func _refresh_undo_button() -> void:
	if is_instance_valid(landscape_view) and landscape_view is LANDSCAPE_VIEW and is_instance_valid(landscape_view.undo_button):
		landscape_view.undo_button.disabled = not _can_undo()

func _restore_battle_snapshot(snapshot: Dictionary) -> void:
	leaving_battle = false
	battle_tier = String(snapshot.get("battle_tier", battle_tier))
	player = _restore_side(Dictionary(snapshot.get("player", {})), "플레이어")
	opponent = _restore_side(Dictionary(snapshot.get("opponent", {})), "적")
	_reset_battle_state()
	undo_position = Dictionary(snapshot.get("undo_position", {})).duplicate(true)
	undo_used = bool(snapshot.get("undo_used", false))
	current_player = String(snapshot.get("current_player", "player"))
	selected_attacker = int(snapshot.get("selected_attacker", -1))
	var flags: Dictionary = snapshot.get("battle_state_flags", {})
	pending_action.clear()
	input_locked = current_player == "opponent"
	battle_state.merge(SnapshotCodec.flags(flags), true)
	_ensure_battle_unit_ids()
	battle_state["strategy_metrics"] = Dictionary(snapshot.get("strategy_metrics", {})).duplicate(true)
	var restored_objective: Dictionary = snapshot.get("battle_objective", {})
	if not restored_objective.is_empty():
		battle_state["battle_objective"] = restored_objective.duplicate(true)
	_build_battle_ui()
	if log_label != null:
		log_label.text = String(snapshot.get("log_text", ""))
	if turn_timer != null:
		turn_timer.stop()
	_init_status_trackers()
	_refresh_ui()
	if current_player == "opponent" and not game_over:
		call_deferred("_resume_opponent_turn_from_snapshot")

func _resume_opponent_turn_from_snapshot() -> void:
	if game_over or main.active_screen != "battle" or current_player != "opponent":
		return
	input_locked = true
	_refresh_ui()
	await _run_ai_turn()

func _show_message(message: String, callback_method: String) -> void:
	main._show_message(message, callback_method)

func _profile_upgrades() -> Dictionary:
	return main._profile_upgrades()

func _finish_run(is_win: bool) -> void:
	main._finish_run(is_win)

func _show_card_reward() -> void:
	main._show_card_reward()

func _roll_high_cost_cards(count: int) -> Array[String]:
	return main._roll_high_cost_cards(count)

func _roll_card_choices(count: int) -> Array[String]:
	return main._roll_card_choices(count)

func _node_type_name(node_type: String) -> String:
	return main._node_type_name(node_type)

func _can_play_card(side: Dictionary, card: Dictionary, owner_key: String) -> bool:
	if (_base_card_id(String(card.get("id", ""))) == "corpse_explosion" or card.get("target", "") == "ally") and side.field.is_empty():
		return false
	var cost: int = main.relic_service.modify_card_cost(main.current_run, battle_state, card, owner_key)
	if cost > int(side.mana):
		return false
	if String(card.get("type", "")) == "unit" and side.field.size() >= MAX_FIELD:
		return false
	if String(card.get("type", "")) == "equipment" and side.field.is_empty():
		return false
	return true

func _is_battle_cutscene_enabled() -> bool:
	if _should_skip_timed_battle_fx():
		return false
	return PRESENTATION.effect_mode(main.player_profile.get("settings", {})) == "rich"

func _minimal_battle_fx() -> bool:
	return PRESENTATION.effect_mode(main.player_profile.get("settings", {})) == "minimal"

func _is_player_input_locked() -> bool:
	return input_locked or game_over or current_player != "player"

func _format_side_status(side: Dictionary, fallback_name: String, is_enemy_hero: bool = false) -> String:
	if is_enemy_hero:
		return "적 영웅 HP %d/%d" % [int(side.get("health", 0)), int(side.get("max_health", 0))]
	return "%s  HP %d/%d" % [String(side.get("name", fallback_name)), int(side.get("health", 0)), int(side.get("max_health", 0))]

func _format_side_resources(side: Dictionary) -> String:
	return "마나 %d/%d | 손패 %d | 덱 %d" % [int(side.get("mana", 0)), int(side.get("max_mana", 0)), (side.get("hand", []) as Array).size(), (side.get("deck", []) as Array).size()]

func _format_opponent_victory_gauge() -> String:
	return "적 자원: %s" % _format_side_resources(opponent)

func _format_player_victory_gauge() -> String:
	if main._lesson_stage() < 2:
		return _format_side_resources(player)
	var parts: Array[String] = [main._battle_build_hint_text()]
	var combo_text := _combo_status_text()
	if not combo_text.is_empty():
		parts.append(combo_text)
	parts.append("돌파 준비" if not bool(battle_state.get("breakthrough_mana_claimed", false)) else "돌파 지속")
	parts.append(_format_side_resources(player))
	return " | ".join(parts)


func _attack_payoff_text(attacker: Dictionary, target_index: int) -> String:
	return ActionPreview.attack_payoff_text(attacker, target_index, _action_preview_context())

func _recommended_action_state() -> Dictionary:
	if not pending_action.is_empty():
		return {"kind": "select_target", "text": "아군을 선택하세요", "guidance": "밝게 표시된 아군을 선택 · 취소 버튼으로 돌아가기"}
	if _is_player_input_locked():
		return {
			"kind": "wait",
			"text": "상대 턴 진행 중",
			"guidance": "상대 턴 | %s" % _next_enemy_action_text(),
		}
	if selected_attacker != -1:
		var selected = _selected_player_attacker()
		if selected.is_empty():
			return {
				"kind": "end_turn",
				"text": "턴 넘기기",
				"guidance": "더 할 행동이 없습니다. '여기 눌러 턴 넘기기' 버튼을 누르세요.",
			}
		var selected_target = _recommended_attack_target_index(selected)
		if not _enemy_vanguard_blocks_hero() and int(opponent.get("health", 0)) <= _predict_hero_attack_damage(selected, player, false):
			return {
				"kind": "hero_attack_selected",
				"text": "%s 영웅 공격" % String(selected.get("name", "유닛")),
				"guidance": "'여기 눌러 승리하기' 버튼을 누르세요. %s가 적 영웅을 쓰러뜨립니다." % String(selected.get("name", "유닛")),
				"outcome": "victory",
			}
		if selected_target != -1:
			var target: Dictionary = opponent.field[selected_target]
			return {
				"kind": "unit_attack_selected",
				"text": "%s -> %s" % [String(selected.get("name", "유닛")), String(target.get("name", "적 유닛"))],
				"guidance": "적 유닛을 누르면 %s · %s" % [String(target.get("name", "적 유닛")), _attack_payoff_text(selected, selected_target)],
				"target_index": selected_target,
			}
		var selected_damage := _predict_hero_attack_damage(selected, player, false)
		return {
			"kind": "hero_attack_selected",
			"text": "%s -> 적 영웅 · 피해 %d" % [String(selected.get("name", "유닛")), selected_damage],
			"guidance": "적 영웅 영역을 누르면 %s가 %d 피해를 줍니다." % [String(selected.get("name", "유닛")), selected_damage],
		}

	var intro_state := _intro_action_state()
	if not intro_state.is_empty():
		return intro_state

	var race_power_state := _recommended_race_power_state()
	if not race_power_state.is_empty():
		return race_power_state

	var ready_attacker_index = _recommended_ready_attacker_index()
	if ready_attacker_index != -1 and ready_attacker_index < player.field.size():
		var ready_attacker: Dictionary = player.field[ready_attacker_index]
		var ready_target = _recommended_attack_target_index(ready_attacker)
		if not _enemy_vanguard_blocks_hero() and int(opponent.get("health", 0)) <= _predict_hero_attack_damage(ready_attacker, player, false):
			return {
				"kind": "hero_attack_direct",
				"text": "%s 영웅 공격" % String(ready_attacker.get("name", "유닛")),
				"guidance": "'여기 눌러 승리하기' 버튼을 누르세요. 공격자와 대상은 자동으로 선택됩니다.",
				"attacker_index": ready_attacker_index,
				"outcome": "victory",
			}
		if ready_target != -1:
			var ready_enemy: Dictionary = opponent.field[ready_target]
			return {
				"kind": "unit_attack_direct",
				"text": "%s -> %s" % [String(ready_attacker.get("name", "유닛")), String(ready_enemy.get("name", "적 유닛"))],
				"guidance": "금색 주 행동 버튼을 누르면 추천 공격을 바로 실행합니다 · %s" % _attack_payoff_text(ready_attacker, ready_target),
				"attacker_index": ready_attacker_index,
				"target_index": ready_target,
			}
		var ready_damage := _predict_hero_attack_damage(ready_attacker, player, false)
		return {
			"kind": "hero_attack_direct",
			"text": "%s -> 적 영웅 · 피해 %d" % [String(ready_attacker.get("name", "유닛")), ready_damage],
			"guidance": "금색 주 행동 버튼을 누르면 공격자와 적 영웅이 자동 선택됩니다.",
			"attacker_index": ready_attacker_index,
		}

	var recommended_index = _recommended_hand_index()
	if recommended_index != -1 and recommended_index < player.hand.size():
		var recommended_card: Dictionary = player.hand[recommended_index]
		var card_type = String(recommended_card.get("type", ""))
		var card_id = _base_card_id(String(recommended_card.get("id", "")))
		var result_preview := _card_result_preview(recommended_card)
		var guidance = "금색 주 행동 버튼을 누르면 %s 카드를 사용합니다 · %s" % [String(recommended_card.get("name", "카드")), result_preview]
		if card_type == "unit":
			guidance = "금색 주 행동 버튼을 눌러 %s을 소환하세요 · %s" % [String(recommended_card.get("name", "유닛")), result_preview]
		elif _direct_damage_preview(recommended_card) > 0 and not opponent.field.is_empty():
			guidance = "금색 피해 카드를 눌러 사용하세요 · %s" % result_preview
		elif card_id in ["first_aid", "healing_potion", "moonwell", "vampiric_strike"]:
			guidance = "금색 주 행동 버튼으로 회복 카드를 바로 사용하세요 · %s" % result_preview
		return {
			"kind": "play_card",
			"text": "%s 사용" % String(recommended_card.get("name", "카드")),
			"guidance": guidance,
			"card_index": recommended_index,
		}

	return {
		"kind": "end_turn",
		"text": "턴 넘기기",
		"guidance": "이번 턴 행동이 끝났습니다. '여기 눌러 턴 넘기기' 버튼을 누르세요.",
	}

func _enemy_strategy_text() -> String:
	var enemy_data: Dictionary = main.current_run.get("active_enemy", {})
	var tags: Array = enemy_data.get("ai_tags", [])
	if tags.has("swarm"):
		return "유닛을 많이 깔아 전장을 압박"
	if tags.has("direct_damage") or tags.has("aggressive"):
		return "영웅 체력을 직접 노림"
	if tags.has("defense") or tags.has("field_test"):
		return "큰 유닛으로 전장을 버팀"
	if tags.has("death") or tags.has("revive"):
		return "사망 효과로 추가 피해를 노림"
	if tags.has("self_harm") or tags.has("low_hp"):
		return "체력을 깎고 강한 효과를 사용"
	return "카드 사용과 공격을 준비"

func _boss_pattern_text() -> String:
	var enemy_data: Dictionary = main.current_run.get("active_enemy", {})
	if String(enemy_data.get("tier", "")) != "boss":
		return ""
	if Experience.is_v2(main.current_run):
		return "보스 패턴: " + Experience.boss_summary(String(enemy_data.get("id", "")))
	match String(enemy_data.get("id", "")):
		"border_guardian":
			return "보스 패턴: 매 적 턴 선봉 공격 +1"
		"undead_king":
			return "보스 패턴: 3턴마다 해골 지원"
		"necro_lord":
			return "보스 패턴: 매 적 턴 저주 +1"
	return "보스 패턴: %s" % _enemy_strategy_text()

func _apply_boss_pattern_on_turn_start() -> void:
	var enemy_data: Dictionary = main.current_run.get("active_enemy", {})
	if String(enemy_data.get("tier", "")) != "boss":
		return
	var pattern := _next_boss_pattern()
	battle_state["boss_turn_count"] = int(battle_state.get("boss_turn_count", 0)) + 1
	match String(pattern.get("kind", "")):
		"buff":
			var target_index := _boss_target_index() if Experience.is_v2(main.current_run) else 0
			if target_index >= 0 and target_index < opponent.field.size():
				var amount := int(pattern.get("amount", 1))
				opponent.field[target_index]["attack"] = int(opponent.field[target_index].get("attack", 0)) + amount
				_add_log("보스 패턴: 예고한 선봉 공격력 +%d" % amount)
				_record_build_trigger("boss", "선봉 강화", _field_slot_for(opponent, target_index), Color(1.0, 0.58, 0.24, 1.0), false)
		"cancelled":
			_add_log("예고한 선봉이 사라져 보스 강화 취소")
		"summon":
			for i in range(int(pattern.get("count", 1))):
				if opponent.field.size() >= MAX_FIELD: break
				opponent.field.append({"id": "bone_soldier", "name": "왕의 해골", "race": "언데드", "attr": "암흑",
					"attack": 1, "health": 1, "max_health": 1, "art": 2, "art_id": "bone_soldier",
					"can_attack": false, "attack_wait_reason": "summoned"})
				_add_log("보스 패턴: 언데드 왕이 해골 지원 소환")
				_record_build_trigger("boss", "해골 소환", _field_slot_for(opponent, opponent.field.size() - 1), Color(0.76, 0.5, 1.0, 1.0), false)
		"curse":
			player["curses"] = int(player.get("curses", 0)) + int(pattern.get("amount", 1))
			_add_log("보스 패턴: 강령술사 군주가 저주 +1")
			_record_build_trigger("boss", "저주 +1", _hero_target_for_player(true), Color(0.76, 0.5, 1.0, 1.0), false)

func _boss_target_index() -> int:
	var id := int(battle_state.get("boss_target_id", -1))
	for i in range(opponent.field.size()):
		if int(opponent.field[i].get("battle_unit_id", -2)) == id and int(opponent.field[i].get("health", 0)) > 0:
			return i
	return -1

func _next_boss_pattern() -> Dictionary:
	var enemy: Dictionary = main.current_run.get("active_enemy", {})
	var pattern := EnemyPolicy.boss_pattern(enemy, int(battle_state.get("boss_turn_count", 0)) + 1, opponent.field.size())
	if Experience.is_v2(main.current_run) and String(enemy.get("id", "")) == "border_guardian" and String(pattern.get("kind", "")) in ["buff", "cancelled"] and _boss_target_index() < 0:
		return {"kind": "cancelled", "text": "예고한 선봉 처치 · 강화 취소" if int(battle_state.get("boss_target_id", -1)) >= 0 else "선봉 없음 · 강화 취소"}
	return pattern

func _enemy_threats() -> Array[Dictionary]:
	var threats: Array[Dictionary] = []
	var enemy: Dictionary = main.current_run.get("active_enemy", {})
	var pattern: Dictionary = _next_boss_pattern()
	for i in range(opponent.field.size()):
		var unit: Dictionary = opponent.field[i]
		if current_player == "opponent" and not bool(unit.get("can_attack", false)):
			continue
		var damage := _calculate_damage(unit, false, opponent, int(unit.get("attack", 0)))
		if current_player == "player" and i == (_boss_target_index() if Experience.is_v2(main.current_run) else 0) and String(pattern.get("kind", "")) == "buff":
			damage += int(pattern.get("amount", 1))
		var target_index := EnemyPolicy.attack_target(unit, player.field, damage)
		if target_index < 0:
			var preview_unit := unit.duplicate(true)
			if current_player == "player" and i == (_boss_target_index() if Experience.is_v2(main.current_run) else 0) and String(pattern.get("kind", "")) == "buff":
				preview_unit["attack"] = int(preview_unit.get("attack", 0)) + int(pattern.get("amount", 1))
			damage = _predict_hero_attack_damage(preview_unit, opponent, true)
		var target_name := "영웅" if target_index < 0 else String(player.field[target_index].get("name", "아군"))
		threats.append({"source_index": i, "source_id": int(unit.get("battle_unit_id", -1)), "source_name": String(unit.get("name", "적")), "target_index": target_index, "target_name": target_name, "damage": damage})
	return threats

func _predicted_curse_damage(pattern: Dictionary) -> int:
	return int(player.get("curses", 0)) + (int(pattern.get("amount", 1)) if current_player == "player" and String(pattern.get("kind", "")) == "curse" else 0)

func _next_enemy_action_text(compact: bool = false) -> String:
	var groups: Dictionary = {}
	for threat in _enemy_threats():
		var key := int(threat.target_index)
		if not groups.has(key):
			groups[key] = {"name": String(threat.target_name), "attacks": []}
		groups[key].attacks.append("%s %d" % [threat.source_name, threat.damage])
	var parts: Array[String] = []
	for key in groups:
		parts.append("%s ← %s" % [groups[key].name, " / ".join(groups[key].attacks)])
	if compact and parts.size() > 1:
		parts = [parts[0], "외 %d개 대상" % (parts.size() - 1)]
	var enemy: Dictionary = main.current_run.get("active_enemy", {})
	var pattern: Dictionary = _next_boss_pattern()
	if not pattern.is_empty():
		parts.append("보스: " + String(pattern.get("text", "")))
	if Experience.is_v2(main.current_run):
		var curse_damage := _predicted_curse_damage(pattern)
		if curse_damage > 0:
			parts.append("다음 내 턴 저주 피해 %d" % curse_damage)
	return "현재 전장 기준: %s · 추가 효과 미확정" % ((" · " if compact else "\n").join(parts) if not parts.is_empty() else "공격 없음")

func _battle_choice_detail_text() -> String:
	var parts: Array[String] = ["적 공격 예고", _next_enemy_action_text()]
	var attacker := _selected_player_attacker()
	if not attacker.is_empty() and bool(attacker.get("can_attack", false)):
		parts.append("\n%s 공격 결과 비교" % String(attacker.get("name", "선택한 아군")))
		for i in range(opponent.field.size()):
			var unit: Dictionary = opponent.field[i]
			var prediction := _predict_unit_attack(attacker, unit, player, opponent)
			parts.append("\n%s\n%s" % [unit.get("name", "적"), _unit_attack_preview_text(unit, prediction)])
			if bool(prediction.get("lethal", false)):
				for threat in _enemy_threats():
					if int(threat.source_index) == i:
						parts.append("[위협 제거] %s → %s 피해 %d" % [threat.source_name, threat.target_name, threat.damage])
		if not _enemy_vanguard_blocks_hero():
			var damage := _predict_hero_attack_damage(attacker, player, false)
			parts.append("\n적 영웅\n적 체력 %d→%d / 내 체력 %d→%d · 피해 %d · 반격 없음%s" % [opponent.health, maxi(0, int(opponent.health) - damage), attacker.health, attacker.health, damage, " · 승리" if damage >= int(opponent.health) else ""])
	parts.append("\n현재 전장 기준의 개별 공격 예측입니다. 적의 추가 카드, 사망 효과, 장비·연계 등 후속 부가효과와 그에 따른 대상 변경은 미확정입니다. 다른 적의 공격을 다음 턴 확정 피해로 합산하지 않습니다.")
	return "\n".join(parts)

func _uses_tutorial_guidance() -> bool:
	return main.Onboarding.first_battle(main.current_run) or main.Onboarding.stage(main.current_run) < 5

func _battle_choice_data() -> Dictionary:
	var targets: Array[Dictionary] = []
	var threats := _enemy_threats()
	var attacker := _selected_player_attacker()
	if not attacker.is_empty() and bool(attacker.get("can_attack", false)):
		for unit in opponent.field:
			var prediction := _predict_unit_attack(attacker, unit, player, opponent)
			var removed: Array[String] = []
			if bool(prediction.lethal):
				for threat in threats:
					if int(threat.source_id) == int(unit.get("battle_unit_id", -1)):
						removed.append("%s → %s · 피해 %d" % [threat.source_name, threat.target_name, threat.damage])
			targets.append({"name": String(unit.get("name", "적")), "before_hp": int(unit.health), "removed_threats": removed,
				"after_hp": int(prediction.defender_health), "ally_before_hp": int(attacker.health),
				"ally_after_hp": int(prediction.attacker_health), "outcome": _attack_prediction_text(prediction),
				"counter": int(prediction.counter), "lethal": bool(prediction.lethal),
				"hero_after_hp": maxi(0, int(opponent.health) - int(prediction.overflow)),
				"overflow": int(prediction.overflow)})
		if not _enemy_vanguard_blocks_hero():
			var damage := _predict_hero_attack_damage(attacker, player, false)
			targets.append({"name": "적 영웅", "before_hp": int(opponent.health),
				"after_hp": maxi(0, int(opponent.health) - damage), "ally_before_hp": int(attacker.health),
				"ally_after_hp": int(attacker.health), "outcome": "피해 %d%s" % [damage, " · 승리" if damage >= int(opponent.health) else ""],
				"counter": 0, "lethal": false, "overflow": 0, "removed_threats": []})
	var enemy: Dictionary = main.current_run.get("active_enemy", {})
	var pattern := _next_boss_pattern()
	return {"threats": threats, "boss": String(pattern.get("text", "")),
		"attacker": String(attacker.get("name", "")), "targets": targets}

func _combo_status_text() -> String:
	if main._lesson_stage() < 2:
		return ""
	var tag := String(battle_state.get("combo_tag", ""))
	var streak := int(battle_state.get("combo_streak", 0))
	var finisher_used := bool(battle_state.get("combo_finisher_used", false))
	if tag.is_empty() or streak <= 0:
		if finisher_used:
			var finisher_tag := String(battle_state.get("combo_finisher_tag", ""))
			var finisher_meta: Dictionary = main._build_tag_meta().get(finisher_tag, {})
			return "%s 피니시 완료" % String(finisher_meta.get("name", finisher_tag))
		var active_tags: Array = battle_state.get("active_build_tags", []) as Array
		if active_tags.is_empty():
			return ""
		var active_tag := String(active_tags[0])
		var active_meta: Dictionary = main._build_tag_meta().get(active_tag, {})
		return "%s 연계 준비" % String(active_meta.get("name", active_tag))
	var meta: Dictionary = main._build_tag_meta().get(tag, {})
	if main._lesson_stage() < 4:
		return "%s %d연계 · 같은 표시의 카드를 이어 사용하세요" % [String(meta.get("name", tag)), streak]
	var next_text := "피니시 완료" if finisher_used else ("다음 같은 태그면 발동" if streak == 1 else ("다음 카드면 피니시" if streak == 2 else "연계 발동 중"))
	return "%s %d연계 · %s" % [String(meta.get("name", tag)), streak, next_text]

func _strongest_active_build_text() -> String:
	var scores: Dictionary = main._current_build_scores()
	var active: Array[String] = main._active_build_tags(scores)
	if active.is_empty():
		return main._active_build_text(scores)
	var tag := String(active[0])
	return main._build_activation_effect_text(tag)

func _battle_progression_stage() -> int:
	var node_index := int(main.current_run.get("current_node_index", 0))
	if node_index <= 0:
		return 0
	if node_index <= 2:
		return 1
	return 2

func _battle_guidance_mode() -> String:
	if not _uses_tutorial_guidance():
		return GUIDANCE_MODE_HINT
	if bool(main.player_profile.get("battle_tutorial_seen", false)):
		return GUIDANCE_MODE_HINT
	match _battle_progression_stage():
		0:
			return GUIDANCE_MODE_AUTO
		1:
			return GUIDANCE_MODE_GUIDED
		_:
			return GUIDANCE_MODE_HINT

func _battle_guidance_mode_title() -> String:
	if not _uses_tutorial_guidance():
		return "전투 정보"
	match _battle_guidance_mode():
		GUIDANCE_MODE_AUTO:
			return "지금 할 일"
		GUIDANCE_MODE_GUIDED:
			return "지금 누를 곳"
		_:
			return "추천 위치"

func _manual_battle_guidance_text(state: Dictionary) -> String:
	var kind := String(state.get("kind", "end_turn"))
	var hint_only := _battle_guidance_mode() == GUIDANCE_MODE_HINT
	var prefix := "힌트: " if hint_only else ""
	match kind:
		"hero_attack_direct":
			var hero_attacker_index := int(state.get("attacker_index", -1))
			var hero_attacker_name := "아군 유닛"
			if hero_attacker_index >= 0 and hero_attacker_index < player.field.size():
				hero_attacker_name = String(Dictionary(player.field[hero_attacker_index]).get("name", hero_attacker_name))
			return "%s빛나는 %s 선택 -> 붉은 적 영웅 클릭" % [prefix, hero_attacker_name]
		"unit_attack_direct":
			var attacker_index := int(state.get("attacker_index", -1))
			var target_index := int(state.get("target_index", -1))
			var attacker_name := "아군 유닛"
			var target_name := "적 유닛"
			if attacker_index >= 0 and attacker_index < player.field.size():
				attacker_name = String(Dictionary(player.field[attacker_index]).get("name", attacker_name))
			if target_index >= 0 and target_index < opponent.field.size():
				target_name = String(Dictionary(opponent.field[target_index]).get("name", target_name))
			return "%s%s 선택 -> %s 클릭 · %s" % [prefix, attacker_name, target_name, _attack_payoff_text(Dictionary(player.field[attacker_index]), target_index) if attacker_index >= 0 and attacker_index < player.field.size() else "전장 정리"]
		"hero_attack_selected":
			return "%s공격자는 선택됐습니다. 붉은 적 영웅을 직접 클릭하세요." % prefix
		"unit_attack_selected":
			var selected_target_index := int(state.get("target_index", -1))
			var selected_target_name := "붉은 적 유닛"
			if selected_target_index >= 0 and selected_target_index < opponent.field.size():
				selected_target_name = String(Dictionary(opponent.field[selected_target_index]).get("name", selected_target_name))
			return "%s공격자는 선택됐습니다. %s 카드의 붉은 영역을 직접 클릭하세요." % [prefix, selected_target_name]
		"play_card":
			var card_index := int(state.get("card_index", -1))
			var card_name := "추천 카드"
			var preview := "효과 확인"
			if card_index >= 0 and card_index < player.hand.size():
				var card: Dictionary = player.hand[card_index]
				card_name = String(card.get("name", card_name))
				preview = _card_result_preview(card)
			var touch_instruction := "눌러 확인하고 한 번 더 눌러 사용" if _uses_touch_hand_selection() else "직접 클릭해 사용"
			return "%s금색 %s 카드 %s · %s" % [prefix, card_name, touch_instruction, preview]
		"race_power":
			return "%s빛나는 세력 필살기 버튼을 직접 누르세요 · 전투당 1회" % prefix
		"wait":
			return "상대 행동을 처리하고 있습니다. 잠시 기다리세요."
		_:
			return "이번 턴 행동이 끝났습니다. 턴 넘기기를 누르세요."

func _current_battle_guidance_text() -> String:
	if not pending_action.is_empty():
		return "아군을 눌러 대상을 확정하세요 · 취소 가능"
	if game_over:
		return "전투 종료"
	if Time.get_ticks_msec() < interaction_hint_until and not _is_player_input_locked():
		return interaction_hint
	if selected_attacker >= 0 and not _is_player_input_locked():
		return "선택한 아군으로 붉은 대상을 누르면 공격합니다 · 같은 아군을 누르면 취소"
	if not _uses_tutorial_guidance():
		return _next_enemy_action_text(true)
	if main.Onboarding.first_battle(main.current_run):
		return _first_play_guidance()
	var lesson_hint := _equipment_lesson_guidance()
	if not lesson_hint.is_empty() and not _is_player_input_locked():
		return lesson_hint
	var state := _recommended_action_state()
	return _manual_battle_guidance_text(state)

func _current_battle_focus_text() -> String:
	if not _uses_tutorial_guidance():
		return _next_enemy_action_text(true)
	var boss_pattern := _boss_pattern_text()
	if _is_player_input_locked():
		return boss_pattern if not boss_pattern.is_empty() else "상대 행동을 처리하고 있습니다. 잠시 기다리세요."
	var state := _recommended_action_state()
	var kind := String(state.get("kind", ""))
	if kind in ["hero_attack_direct", "unit_attack_direct"]:
		var attacker_index := int(state.get("attacker_index", -1))
		var attacker_name := "추천 아군"
		if attacker_index >= 0 and attacker_index < player.field.size():
			attacker_name = String(Dictionary(player.field[attacker_index]).get("name", attacker_name))
		var target_name := "적 영웅"
		if kind == "unit_attack_direct":
			var target_index := int(state.get("target_index", -1))
			if target_index >= 0 and target_index < opponent.field.size():
				target_name = String(Dictionary(opponent.field[target_index]).get("name", "적 유닛"))
		return "1. %s 선택  ->  2. %s 클릭" % [attacker_name, target_name]
	if kind in ["hero_attack_selected", "unit_attack_selected"] and selected_attacker >= 0 and selected_attacker < player.field.size():
		var selected_name := String(Dictionary(player.field[selected_attacker]).get("name", "아군 유닛"))
		var selected_target_name := "적 영웅"
		if kind == "unit_attack_selected":
			var selected_target_index := int(state.get("target_index", -1))
			if selected_target_index >= 0 and selected_target_index < opponent.field.size():
				selected_target_name = String(Dictionary(opponent.field[selected_target_index]).get("name", "적 유닛"))
		return "1. %s 선택됨  ->  2. %s 직접 클릭" % [selected_name, selected_target_name]
	return boss_pattern

func _should_show_battle_focus() -> bool:
	if not _uses_tutorial_guidance():
		return false
	if _is_player_input_locked():
		return not _boss_pattern_text().is_empty()
	if _battle_guidance_mode() == GUIDANCE_MODE_AUTO:
		return false
	return String(_recommended_action_state().get("kind", "")) in [
		"hero_attack_direct",
		"unit_attack_direct",
		"hero_attack_selected",
		"unit_attack_selected",
	]

func _unplayable_card_hint(card: Dictionary, cost: int) -> String:
	if _is_player_input_locked():
		return "대기"
	if cost > int(player.mana):
		return "마나 부족"
	if String(card.get("type", "")) == "unit" and player.field.size() >= MAX_FIELD:
		return "필드 가득"
	if String(card.get("type", "")) == "equipment" and player.field.is_empty():
		return "대상 없음"
	return "사용 불가"

func _compact_card_hover_text(card: Dictionary, cost: int, playable: bool) -> String:
	var parts: Array[String] = []
	parts.append("비용 %d  |  %s" % [cost, "사용 가능" if playable else _unplayable_card_hint(card, cost)])
	parts.append(_card_result_preview(card))
	parts.append(_combo_card_preview(card))
	var tags: Array = main._card_build_tags(card)
	if not tags.is_empty():
		parts.append("빌드: %s" % main._build_progress_text_for_tags(tags))
	return "\n".join(parts)

func _compact_unit_hover_text(unit: Dictionary, card_def: Dictionary, is_player_field: bool) -> String:
	var status_text := "아군" if is_player_field else "적군"
	if is_player_field:
		status_text = "공격 가능" if bool(unit.get("can_attack", false)) else "행동 완료"
	var parts: Array[String] = [
		"공격 %d  |  체력 %d/%d  |  %s" % [
			int(unit.get("attack", 0)),
			int(unit.get("health", 0)),
			int(unit.get("max_health", unit.get("health", 0))),
			status_text
		]
	]
	var text := String(card_def.get("text", "")).strip_edges()
	if not text.is_empty():
		parts.append(text)
	var equipment_names: Array = unit.get("equipment_names", [])
	if not equipment_names.is_empty():
		parts.append("장비: %s" % ", ".join(equipment_names))
	return "\n".join(parts)

func _make_battle_guidance_panel(compact: bool) -> PanelContainer:
	var panel = _make_battle_surface(Color(0.035, 0.045, 0.065, 0.5), Color(0.22, 0.3, 0.39, 0.4), 0, 8, 2)
	var tight = _is_tight_battle_layout()
	var wide_tight = _is_wide_tight_battle_layout()
	var mobile = _is_mobile_battle_layout()
	panel.custom_minimum_size = Vector2(0, 30 if mobile else (24 if wide_tight else (34 if tight else (44 if compact else 46))))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row: BoxContainer = VBoxContainer.new() if mobile else HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_BEGIN
	row.add_theme_constant_override("separation", 2 if mobile else 10)
	panel.add_child(row)
	var title: Label = main._make_label("직접 해보기" if main.Onboarding.first_battle(main.current_run) else "다음 행동", 11 if mobile else (12 if tight else (14 if compact else 16)), Color(0.48, 0.72, 1.0, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.custom_minimum_size = Vector2(0 if mobile else (80 if tight else (96 if compact else 125)), 0)
	title.visible = false
	row.add_child(title)
	ally_cancel_button = null # Cancel is always available in the bottom action bar.
	battle_guidance_label = main._make_label("", 14 if mobile else (13 if tight else (16 if compact else 18)), Color(1.0, 0.98, 0.94, 1.0))
	battle_guidance_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	battle_guidance_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battle_guidance_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if mobile else TextServer.AUTOWRAP_OFF
	row.add_child(battle_guidance_label)
	battle_objective_label = main._make_label("", 10 if tight else (11 if compact else 12), Color(1.0, 0.84, 0.42, 1.0))
	battle_objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT if not mobile else HORIZONTAL_ALIGNMENT_LEFT
	battle_objective_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	battle_objective_label.clip_text = true
	battle_objective_label.custom_minimum_size = Vector2(0 if mobile else (190 if tight else 230), 0)
	battle_objective_label.visible = false
	row.add_child(battle_objective_label)
	return panel

func _should_show_battle_tutorial() -> bool:
	if not _uses_tutorial_guidance():
		return false
	if main._lesson_stage() < 5:
		return false
	return _effective_battle_tutorial_stage() < 3 and not bool(main.player_profile.get("battle_tutorial_seen", false))

func _battle_tutorial_stage() -> int:
	return clampi(int(main.player_profile.get("battle_tutorial_stage", 0)), 0, 3)

func _effective_battle_tutorial_stage() -> int:
	return maxi(_battle_tutorial_stage(), _battle_progression_stage())

func _battle_tutorial_content() -> Dictionary:
	if not _uses_tutorial_guidance():
		return {"title": "전투 정보", "compact": "현재 전장 · 공격 결과 비교", "lines": [_battle_choice_detail_text()], "detail": _battle_choice_detail_text()}
	if _is_landscape_phone():
		return {"compact": "카드 즉시 사용 · 아군 선택 후 적 공격", "title": "직접 조작하기", "lines": ["손패를 누르면 바로 사용합니다. 길게 누르면 효과를 확인합니다.", "아군을 고르면 적 아래에 공격 후 체력이 표시됩니다. 적을 누르면 공격합니다.", "도움 보기는 설명만 표시합니다. 대상 선택은 취소할 수 있습니다."], "detail": "손패를 누르면 바로 사용합니다. 아군을 고른 뒤 적을 누르면 공격합니다. 도움 보기는 설명만 표시합니다."}
	var stage := _effective_battle_tutorial_stage()
	match stage:
		0:
			return {
				"title": "카드와 공격 대상을 직접 선택하세요",
				"compact": "도움은 누를 위치만 강조합니다.",
				"lines": [
					"도움 보기로 위치를 확인한 뒤 카드를 직접 사용하세요.",
					"내 유닛을 누른 뒤 붉게 표시된 적을 누르면 공격합니다.",
					"도움을 눌러도 카드 사용, 공격, 턴 종료는 실행되지 않습니다.",
				],
			}
		1:
			return {
				"title": "두 번째 전투부터 마지막 대상은 직접 고릅니다",
				"compact": "도움은 위치만 비춥니다. 공격자와 대상은 직접 고릅니다.",
				"lines": [
					"도움 보기로 위치를 확인한 뒤 공격자와 대상을 직접 클릭하세요.",
					"영웅을 바로 치기보다 앞 적을 정리하면 다음 턴 피해를 줄일 수 있습니다.",
					"카드는 금색 추천 배지를 따라 직접 사용합니다. 모바일에서는 한 번 확인하고 한 번 더 누릅니다.",
				],
			}
		2:
			return {
				"title": "보스전부터 추천은 위치만 보여줍니다",
				"compact": "힌트가 카드·공격자·대상을 비추지만 행동은 직접 결정합니다.",
				"lines": [
					"힌트 버튼은 추천 위치만 다시 비춥니다. 카드를 쓰거나 공격을 실행하지 않습니다.",
					"같은 빌드 태그 카드를 이어 쓰면 연계가 강해집니다. 예: 화염 카드 -> 또 화염 카드",
					"이 전투를 지나면 설명 패널은 사라지고 짧은 힌트와 하이라이트만 남습니다.",
				],
			}
		_:
			return {
				"title": "",
				"compact": "",
				"lines": [],
			}

func _dismiss_battle_tutorial() -> void:
	var next_stage: int = min(_effective_battle_tutorial_stage() + 1, 3)
	main.player_profile["battle_tutorial_stage"] = next_stage
	main.player_profile["battle_tutorial_seen"] = next_stage >= 3
	main._save_profile()
	if tutorial_panel != null and is_instance_valid(tutorial_panel):
		tutorial_panel.visible = false

func _make_battle_tutorial_panel(compact: bool) -> PanelContainer:
	var tight = _is_tight_battle_layout()
	var wide_tight = _is_wide_tight_battle_layout()
	var mobile = _is_mobile_battle_layout()
	var tutorial_content := _battle_tutorial_content()
	var panel = _make_battle_surface(Color(0.055, 0.072, 0.098, 0.98), Color(0.42, 0.62, 0.88, 0.82), 1, 8, 5 if tight else 7)
	panel.visible = false # Full tutorial text lives in the detail overlay.
	panel.custom_minimum_size = Vector2(0, 42 if mobile else (32 if tight else 40))
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 6 if tight else 9)
	panel.add_child(row)
	var title: Label = main._make_label("가이드 %d/3" % min(_effective_battle_tutorial_stage() + 1, 3), 10 if tight else 11, Color(0.7, 0.84, 1.0, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.custom_minimum_size = Vector2(68 if tight else 78, 0)
	row.add_child(title)
	var hint: Label = main._make_label(String(tutorial_content.get("compact", "밝은 카드와 추천 행동만 따라가세요.")), 10 if tight else (11 if compact else 12), Color(0.9, 0.94, 0.98, 1.0))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.clip_text = false
	hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(hint)
	var dismiss = main.ui.make_button("")
	dismiss.text = "확인"
	dismiss.focus_mode = Control.FOCUS_NONE
	dismiss.custom_minimum_size = Vector2(76 if mobile else (64 if tight else 76), 48 if mobile else (26 if tight else 30))
	_style_battle_button(dismiss, Color(0.08, 0.12, 0.18, 0.96), Color(0.34, 0.52, 0.76, 1.0), false)
	dismiss.add_theme_font_size_override("font_size", 16 if mobile else (10 if tight else 11))
	dismiss.pressed.connect(Callable(self, "_dismiss_battle_tutorial"))
	row.add_child(dismiss)
	return panel

func _is_fast_ai_enabled() -> bool:
	return bool(main.player_profile["settings"]["fast_ai"])

func _should_skip_timed_battle_fx() -> bool:
	if leaving_battle or (presentation != null and presentation.disposed): return true
	return DisplayServer.get_name() == "headless" or bool(main.get_meta("disable_timed_battle_fx", false))

func _is_compact_layout() -> bool:
	return main._is_compact_layout_for(1080.0)

func _is_tight_battle_layout() -> bool:
	var viewport_size: Vector2 = main._layout_viewport_size()
	var desktop_fit := viewport_size.x >= 1180.0 and viewport_size.y <= 900.0
	return viewport_size.x <= 1024.0 or viewport_size.y <= 760.0 or desktop_fit

func _is_landscape_phone() -> bool:
	return LayoutPolicy.is_mobile_landscape(main._layout_viewport_size())

func _uses_board_battle_layout() -> bool:
	var viewport: Vector2 = main._layout_viewport_size()
	return viewport.x >= viewport.y

func _is_mobile_battle_layout() -> bool:
	var viewport_size: Vector2 = main._layout_viewport_size()
	return LayoutPolicy.is_mobile_landscape(viewport_size)

func _uses_touch_hand_selection() -> bool:
	return bool(main.touch_input_active)

func _is_wide_tight_battle_layout() -> bool:
	var viewport_size: Vector2 = main._layout_viewport_size()
	return viewport_size.x >= 1000.0 and viewport_size.y <= 900.0

func _is_roomy_wide_battle_layout() -> bool:
	return _is_wide_tight_battle_layout() and main._layout_viewport_size().x >= 1450.0

func _battle_field_card_size() -> Vector2:
	if _is_mobile_battle_layout():
		return PRESENTATION.field_size(true, false, false)
	if _is_wide_tight_battle_layout() and main._layout_viewport_size().x < 1100.0:
		return Vector2(120, 126)
	if _is_wide_tight_battle_layout():
		return PRESENTATION.field_size(false, true, _is_roomy_wide_battle_layout())
	if _is_tight_battle_layout():
		return Vector2(132, 154)
	return Vector2(156, 182) if not _is_compact_layout() else Vector2(132, 154)

func _battle_hand_card_size() -> Vector2:
	if _is_mobile_battle_layout():
		return PRESENTATION.hand_size(true, false, false)
	if _is_wide_tight_battle_layout():
		return PRESENTATION.hand_size(false, true, _is_roomy_wide_battle_layout())
	if _is_tight_battle_layout():
		return Vector2(140, 178)
	return Vector2(190, 220) if not _is_compact_layout() else Vector2(162, 194)

func _make_battle_content_root(tight: bool) -> VBoxContainer:
	var viewport_size: Vector2 = main._layout_viewport_size()
	var mobile := _is_mobile_battle_layout()
	var content_width: float = min(BATTLE_MAX_CONTENT_WIDTH, max(300.0, viewport_size.x - (8.0 if mobile else 20.0)))
	var box = VBoxContainer.new()
	box.custom_minimum_size = Vector2(content_width, 0)
	box.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_PASS
	box.add_theme_constant_override("separation", 6 if tight else 10)
	root_box.add_child(box)
	return box

func _add_field_lane(parent: VBoxContainer, lane: HBoxContainer, lane_height: int, mobile: bool) -> void:
	if not mobile:
		parent.add_child(lane)
		return
	var lane_scroll := ScrollContainer.new()
	lane_scroll.set_meta("allow_horizontal_scroll", true)
	lane_scroll.custom_minimum_size = Vector2(0, lane_height)
	lane_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lane_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	lane_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	lane_scroll.follow_focus = true
	lane_scroll.mouse_filter = Control.MOUSE_FILTER_PASS
	lane_scroll.add_child(lane)
	parent.add_child(lane_scroll)

func _battle_reward_choices() -> Array[String]:
	if Experience.first_battle(main.current_run):
		var ids: Array[String] = []
		ids.assign(Experience.encounter(main._current_race_id()).get("first_rewards", []))
		return ids
	if main.Onboarding.first_battle(main.current_run):
		return []
	if battle_tier == "boss":
		var boss_id := String(Dictionary(main.current_run.get("active_enemy", {})).get("id", ""))
		if boss_id.is_empty() or main.card_db.get_card(boss_id).is_empty():
			boss_id = "border_guardian"
		return main._roll_boss_card_reward_choices(boss_id, 3)
	return main._roll_card_reward_choices(3, false)

func _apply_battle_victory_rewards() -> Dictionary:
	var bonus_relic = {}
	var relic_choices: Array[Dictionary] = []
	var gold_reward = randi_range(15, 25)
	var objective: Dictionary = battle_state.get("battle_objective", {})
	var objective_bonus := 0
	if battle_tier in ["elite", "boss"]:
		relic_choices = main._roll_relic_reward_choices(2)
		gold_reward = randi_range(30, 50) if battle_tier == "elite" else 50
	if battle_objectives.resolve_victory(objective) and not bool(objective.get("reward_claimed", false)):
		objective_bonus = int(objective.get("reward_gold", 0))
		objective["reward_claimed"] = true
		gold_reward += objective_bonus
		_add_log("전투 도전 보상: %s +%dG" % [String(objective.get("title", "도전")), objective_bonus])
	if battle_tier == "boss":
		main.current_run["max_hp"] = int(main.current_run.get("max_hp", 0)) + 5
		main.current_run["hp"] = min(int(main.current_run.get("max_hp", 0)), int(player.health) + 5)
	else:
		main.current_run["hp"] = int(player.health)
	gold_reward += main.relic_service.victory_gold_bonus(main.current_run)
	main.current_run["gold"] = int(main.current_run.get("gold", 0)) + gold_reward
	main.current_run["gold_earned"] = int(main.current_run.get("gold_earned", 0)) + gold_reward
	main.current_run["enemies_defeated"] = int(main.current_run.get("enemies_defeated", 0)) + 1
	var reward := {
		"choices": _battle_reward_choices(),
		"bonus_relic": bonus_relic,
		"relic_choices": relic_choices,
		"selected_relic_id": "",
		"battle_tier": battle_tier,
		"gold_reward": gold_reward,
		"objective_bonus": objective_bonus,
		"objective_title": String(objective.get("title", "")),
	}
	Experience.prepare_reward(main.current_run, reward)
	return reward

func _finish_player_defeat() -> void:
	game_over = true
	battle_finished = true
	_stop_battle_music()
	main.current_run["hp"] = 0
	main.current_run["result"] = "loss"
	_finish_run(false)

func _finish_player_victory(victory_type: String) -> void:
	game_over = true
	battle_finished = true
	_stop_battle_music()
	main.current_run["hp"] = int(player.health)
	main.current_run["battle_victory_type"] = victory_type

func _reset_battle_state() -> void:
	undo_position = {}
	undo_used = false
	pending_action.clear()
	current_player = "player"
	selected_attacker = -1
	selected_hand_slot = -1
	game_over = false
	battle_finished = false
	input_locked = false
	battle_state = {
		"draw_cards": Callable(self, "_draw_cards"),
		"log": Callable(self, "_add_log"),
		"cleanup_dead_units": Callable(self, "_cleanup_dead_units"),
		"calculate_damage": Callable(self, "_calculate_damage"),
		"frontier_impact": Callable(self, "_frontier_impact"),
		"relic_trigger": Callable(self, "_on_relic_trigger"),
		"relic_service": main.relic_service,
		"run_data": main.current_run,
		"max_health": int(main.current_run.get("max_hp", 50)),
		"player_state": player,
		"first_card_discount_available": false,
		"mana_crystal_bonus": false,
		"cards_played_this_turn": 0,
		"combo_tag": "",
		"combo_streak": 0,
		"combo_finisher_used": false,
		"combo_finisher_tag": "",
		"build_trigger_count": 0,
		"necromancer_ring_used": false,
		"second_chance_used": false,
		"active_build_tags": (["summon", "buff"] if main._lesson_stage() == 2 else main._active_build_tags(main._current_build_scores())),
		"summon_build_started": false,
		"boss_turn_count": 0,
		"race_power_used": false,
		"breakthrough_mana_claimed": false,
		"breakthrough_count": 0,
		"breakthrough_damage": 0,
		"battle_objective": _create_battle_objective(),
		"strategy_metrics": {"equipment": 0, "sacrifices": 0, "draws": player.get("hand", []).size()},
	}

func _create_battle_objective() -> Dictionary:
	if main._lesson_stage() < 5 or Experience.first_battle(main.current_run):
		return {}
	var node_index := int(main.current_run.get("current_node_index", 0))
	var seed_value := int(main.current_run.get("seed", 0)) + node_index * 31
	var enemy: Dictionary = main.current_run.get("active_enemy", {})
	seed_value += String(enemy.get("id", enemy.get("name", "enemy"))).hash()
	var first_battle := int(main.current_run.get("act", 1)) == 1 and node_index == 0
	return battle_objectives.create_objective(seed_value, battle_tier, first_battle)

func _record_objective_event(event_name: String, amount: int = 1) -> void:
	var objective: Dictionary = battle_state.get("battle_objective", {})
	if objective.is_empty():
		return
	var newly_completed := battle_objectives.record_event(objective, event_name, amount)
	battle_state["battle_objective"] = objective
	if not newly_completed:
		return
	var reward_gold := int(objective.get("reward_gold", 0))
	_add_log("전투 도전 달성: %s (+%dG 예약)" % [String(objective.get("title", "도전")), reward_gold])
	if not _should_skip_timed_battle_fx():
		_spawn_center_banner("도전 달성 · +%dG" % reward_gold, Color(0.42, 1.0, 0.62, 1.0), 32, 0.72)

func _record_player_hero_damage(old_health: int) -> void:
	var damage_taken := maxi(0, old_health - int(player.get("health", old_health)))
	if damage_taken > 0:
		_record_objective_event("hero_damage", damage_taken)

func _prepare_battle(tier: String) -> void:
	var enemy: Dictionary
	if Experience.is_v2(main.current_run) and tier == "boss":
		enemy = Experience.boss_for_run(main.current_run, main.enemy_service)
	else:
		enemy = main.enemy_service.pick_enemy(int(main.current_run.get("act", 1)), tier)
	if tier == "normal" and int(main.current_run.get("act", 1)) == 1 and int(main.current_run.get("current_node_index", 0)) == 0:
		var intro_enemy: Dictionary = main.enemy_service.enemy_by_id("goblin_raider")
		if not intro_enemy.is_empty():
			enemy = intro_enemy
	if Experience.first_battle(main.current_run):
		enemy["base_hp"] = int(Experience.encounter(main._current_race_id()).get("enemy_hp", 12))
	if enemy.is_empty():
		_show_message("적 데이터를 준비하지 못했습니다. 런을 다시 시작해주세요.", "_show_main_menu")
		return
	main.current_run["battle_snapshot"] = {}
	main.current_run["active_enemy"] = enemy
	_save_run()
	start_battle()


func _new_side(display_name: String, deck: Array, hp: int, max_hp: int) -> Dictionary:
	deck.shuffle()
	return {
		"name": display_name,
		"health": hp,
		"max_health": max_hp,
		"mana": STARTING_MAX_MANA,
		"max_mana": STARTING_MAX_MANA,
		"deck": deck,
		"discard_pile": [],
		"hand": [],
		"field": [],
		"corpse_explosion_stacks": 0,
		"curses": 0,
		"ritual_stacks": 0,
	}


func _deploy_enemy_vanguard(enemy: Dictionary) -> Dictionary:
	var deck_ids: Array = enemy.get("deck_ids", [])
	return battle_momentum.deploy_vanguard(opponent, deck_ids, Callable(main.card_db, "get_card"))


func _enemy_vanguard_blocks_hero() -> bool:
	for unit_variant in opponent.get("field", []):
		var unit: Dictionary = unit_variant
		if bool(unit.get("is_vanguard", false)) and int(unit.get("health", 0)) > 0:
			return true
	return false


func _is_build_active(tag: String) -> bool:
	if main._lesson_stage() < 2:
		return false
	return (battle_state.get("active_build_tags", []) as Array).has(tag)

func _add_build_log(message: String) -> void:
	_add_log("빌드 효과: %s" % message)

func _on_relic_trigger(relic_id: String, text: String) -> void:
	battle_state["relic_trigger_count"] = int(battle_state.get("relic_trigger_count", 0)) + 1
	var relic: Dictionary = main.relic_service.get_relic(relic_id)
	var tags: Array[String] = main._relic_build_tags(relic)
	var tag := String(tags[0]) if not tags.is_empty() else ""
	var meta: Dictionary = main._build_tag_meta().get(tag, {})
	var color: Color = meta.get("color", Color(0.82, 0.72, 1.0, 1.0))
	var label := "%s: %s" % [String(relic.get("name", relic_id)), text]
	_add_log("유물 발동: %s" % label)
	var target := _hero_target_for_player(true)
	if tag in ["fire", "death"]:
		target = _hero_target_for_player(false)
	elif tag in ["buff", "summon"] and not player.field.is_empty():
		target = _field_slot_for(player, 0)
	_record_build_trigger(tag if not tag.is_empty() else "relic", label, target, color, false)

func _record_build_trigger(tag: String, text: String, target: Control, color: Color, strong: bool = false) -> void:
	battle_state["build_trigger_count"] = int(battle_state.get("build_trigger_count", 0)) + 1
	var tag_key := "build_trigger_%s" % tag
	battle_state[tag_key] = int(battle_state.get(tag_key, 0)) + 1
	if _should_skip_timed_battle_fx():
		return
	_play_effect_hit_feedback(target, text, color)
	if strong:
		_trigger_hype_moment(target, text, color, "finisher", 14.0, 44, true)

func _spawn_build_token() -> void:
	if not _is_build_active("summon") or bool(battle_state.get("summon_build_started", false)):
		return
	if player.field.size() >= MAX_FIELD:
		return
	var token: Dictionary = {
		"id": "build_token",
		"name": "전열 토큰",
		"race": "중립",
		"attr": "대지",
		"attack": 1,
		"health": 1,
		"max_health": 1,
		"art": 0,
		"can_attack": false,
		"attack_wait_reason": "summoned",
	}
	player.field.append(token)
	_apply_build_on_unit_summoned(player, token)
	battle_state["summon_build_started"] = true
	_add_build_log("소환 빌드 활성, 전투 시작 시 1/1 토큰 소환")
	_record_build_trigger("summon", "전열 토큰", _hero_target_for_player(true), Color(0.4, 1.0, 0.62, 1.0), false)

func _apply_build_on_turn_start() -> void:
	if _is_build_active("draw"):
		_draw_cards(player, 1)
		_add_build_log("드로우 빌드 활성, 카드 1장 추가 드로우")
		_record_build_trigger("draw", "추가 드로우", _hero_target_for_player(true), Color(0.42, 0.76, 1.0, 1.0), false)

func _apply_build_on_unit_summoned(owner_state: Dictionary, unit: Dictionary) -> void:
	if owner_state == player and _is_build_active("buff"):
		unit["health"] = int(unit.get("health", 0)) + 1
		unit["max_health"] = int(unit.get("max_health", 0)) + 1
		_add_build_log("버프 빌드 활성, %s 체력 +1" % String(unit.get("name", "유닛")))
		_record_build_trigger("buff", "전열 성장", _hero_target_for_player(true), Color(1.0, 0.82, 0.34, 1.0), false)

func _apply_build_on_ally_died(enemy_state: Dictionary) -> void:
	if _is_build_active("death"):
		enemy_state["health"] = int(enemy_state.get("health", 0)) - 1
		_add_build_log("사망 빌드 활성, 적 영웅 피해 1")
		_record_build_trigger("death", "희생 피해", _hero_target_for_player(false), Color(0.76, 0.5, 1.0, 1.0), false)

func _race_power_button_text() -> String:
	var meta: Dictionary = main._current_race_meta()
	if bool(battle_state.get("race_power_used", false)):
		return "필살기\n사용 완료" if _is_mobile_battle_layout() else "필살기 사용 완료"
	if _is_mobile_battle_layout():
		return "필살기\n%s" % String(meta.get("power_name", ""))
	return "필살기 · %s\n%s" % [String(meta.get("power_name", "")), String(meta.get("power_short", "전투당 1회"))]

func _can_use_race_power() -> bool:
	if main._lesson_stage() < 4:
		return false
	if _is_player_input_locked() or bool(battle_state.get("race_power_used", false)):
		return false
	if main._current_race_id() == "undead" and player.field.is_empty():
		return false
	return true

func _recommended_race_power_state() -> Dictionary:
	if not _can_use_race_power():
		return {}
	var race_id: String = main._current_race_id()
	var should_recommend := false
	match race_id:
		"human":
			should_recommend = player.field.size() >= 2 or (_recommended_hand_index() == -1 and player.field.size() < MAX_FIELD)
		"elf":
			should_recommend = player.hand.size() <= 3 or _recommended_hand_index() == -1
		"undead":
			should_recommend = int(opponent.get("health", 0)) <= 3
			if not should_recommend:
				for unit_variant in player.field:
					if int(Dictionary(unit_variant).get("health", 0)) <= 1:
						should_recommend = true
						break
	if not should_recommend:
		return {}
	var meta: Dictionary = main._current_race_meta()
	return {
		"kind": "race_power",
		"text": "%s 사용" % String(meta.get("power_name", "필살기")),
		"guidance": "빛나는 필살기 버튼을 눌러 %s을 사용하세요 · 전투당 1회" % String(meta.get("power_name", "필살기")),
	}

func _work_on_race_power_pressed(target_unit_id: int = -1) -> void:
	if not _can_use_race_power():
		return
	if main._current_race_id() == "undead":
		if target_unit_id < 0:
			_begin_ally_selection({"kind": "power"})
			return
		if _ally_index_by_id(target_unit_id) < 0:
			return
	_capture_undo_position()
	pending_action.clear()
	input_locked = true
	selected_attacker = -1
	var gesture: int = presentation.interaction_generation
	_refresh_ui()
	if main._current_race_id() != "elf":
		await _focus_battle_targets([{"player": true, "unit_id": target_unit_id}] if target_unit_id >= 0 else [{"player": true, "hero": true}])
	if main._current_race_id() == "undead":
		# The chosen sacrifice is already visible; reveal the impact before damage.
		await _focus_battle_targets([{"player": false, "hero": true}])
	battle_state["race_power_used"] = true
	if Experience.teaching_core_rules(main.current_run):
		main.current_run["tutorial_power_used"] = true
	var old_player_hp := int(player.get("health", 0))
	var old_opponent_hp := int(opponent.get("health", 0))
	match main._current_race_id():
		"elf":
			_resolve_elf_race_power()
		"undead":
			_resolve_undead_race_power(target_unit_id)
		_:
			_resolve_human_race_power()
	input_locked = false
	_record_objective_event("race_power")
	_update_intro_payoff()
	_apply_damage_juice(old_player_hp, old_opponent_hp)
	_refresh_ui()
	_play_race_power_feedback()
	_store_battle_snapshot()
	_check_game_over()
	_check_no_actions_loss()
	if main._current_race_id() == "undead":
		presentation.return_to_allies(gesture)

func _resolve_human_race_power() -> void:
	if player.field.size() < MAX_FIELD:
		_summon_race_token({
			"id": "kingdom_guard_token",
			"name": "왕국 근위대",
			"race": "인간",
			"attr": "대지",
			"attack": 1,
			"health": 2,
			"max_health": 2,
			"art": 7,
			"art_id": "knight_spearman",
			"can_attack": true,
		})
	for unit_variant in player.field:
		var unit: Dictionary = unit_variant
		unit["attack"] = int(unit.get("attack", 0)) + 1
	_add_log("세력 필살기: 왕국의 집결 - 근위대 소환 / 모든 아군 공격력 +1")

func _resolve_elf_race_power() -> void:
	_draw_cards(player, 2)
	player["mana"] = int(player.get("mana", 0)) + 2
	_add_log("세력 필살기: 바람의 순환 - 카드 2장 드로우 / 마나 +2")

func _resolve_undead_race_power(target_unit_id: int = -1) -> void:
	var sacrifice_index := _ally_index_by_id(target_unit_id)
	if sacrifice_index < 0:
		return
	_record_strategy_metric("sacrifices")
	var sacrifice_name := String(player.field[sacrifice_index].get("name", "아군"))
	player.field[sacrifice_index]["health"] = 0
	_cleanup_dead_units(player, opponent)
	opponent["health"] = int(opponent.get("health", 0)) - 3
	if player.field.size() < MAX_FIELD:
		_summon_race_token({
			"id": "grave_skeleton_token",
			"name": "계약의 해골",
			"race": "언데드",
			"attr": "암흑",
			"attack": 1,
			"health": 1,
			"max_health": 1,
			"art": 2,
			"art_id": "bone_soldier",
			"can_attack": true,
		})
	_add_log("세력 필살기: 죽음의 계약 - %s 희생 / 적 영웅 피해 3" % sacrifice_name)

func _summon_race_token(token: Dictionary) -> void:
	if player.field.size() >= MAX_FIELD:
		return
	main.relic_service.on_unit_summoned(main.current_run, token, _battle_effect_context())
	player.field.append(token)
	_apply_build_on_unit_summoned(player, token)

func _play_race_power_feedback() -> void:
	var meta: Dictionary = main._current_race_meta()
	var color: Color = meta.get("color", Color(0.42, 0.68, 1.0, 1.0))
	_play_sfx(String(meta.get("power_sfx", "combo")))
	if _should_skip_timed_battle_fx():
		return
	var target := _hero_target_for_player(true)
	if main._current_race_id() == "undead":
		target = _hero_target_for_player(false)
	elif main._current_race_id() == "human" and not player.field.is_empty():
		target = _field_slot_for(player, player.field.size() - 1)
	if is_instance_valid(battle_fx_layer):
		battle_fx_layer.play_ultimate(target, color)
	if _is_battle_cutscene_enabled():
		_trigger_hype_moment(target, String(meta.get("power_name", "필살기")), color, "", 14.0, 48, true)
	else:
		_play_effect_hit_feedback(target, String(meta.get("power_name", "필살기")), color)

func _combo_candidate_tags(card: Dictionary) -> Array[String]:
	if main._lesson_stage() < 2:
		return []
	var active_tags: Array[String] = []
	for tag in main._card_build_tags(card):
		if _is_build_active(tag):
			active_tags.append(String(tag))
	# Unit-led chains begin with summon; an existing matching chain still wins.
	if String(card.get("type", "")) == "unit" and active_tags.has("summon"):
		active_tags.erase("summon")
		active_tags.push_front("summon")
	var strategy_tag := String(main.current_run.get("strategy_primary_tag", ""))
	if not String(main.current_run.get("strategy_id", "")).is_empty() and active_tags.has(strategy_tag):
		active_tags.erase(strategy_tag)
		active_tags.push_front(strategy_tag)
	return active_tags

func _resolve_card_combo(card: Dictionary) -> void:
	var combo_tags: Array[String] = _combo_candidate_tags(card)
	if combo_tags.is_empty():
		battle_state["combo_tag"] = ""
		battle_state["combo_streak"] = 0
		return
	var current_tag = String(battle_state.get("combo_tag", ""))
	var next_tag = String(combo_tags[0])
	var next_streak = 1
	if not current_tag.is_empty() and combo_tags.has(current_tag):
		next_tag = current_tag
		next_streak = int(battle_state.get("combo_streak", 0)) + 1
	battle_state["combo_tag"] = next_tag
	battle_state["combo_streak"] = next_streak
	_record_objective_event("combo", next_streak)
	if next_streak < 2:
		return
	_record_lesson_action("combo")
	_trigger_combo_bonus(next_tag, next_streak)
	if main._lesson_stage() < 4:
		return
	var finisher_result: Dictionary = combo_finisher.try_resolve(next_tag, next_streak, battle_state, player, opponent, _battle_effect_context())
	if not finisher_result.is_empty():
		_play_combo_finisher_feedback(finisher_result)

func _play_combo_finisher_feedback(result: Dictionary) -> void:
	var tag := String(result.get("tag", ""))
	if Experience.is_v2(main.current_run):
		var finishers: Array = main.current_run.get("run_finishers", [])
		finishers.append(String(result.get("headline", "연계 피니시")))
		main.current_run["run_finishers"] = finishers
	var headline := String(result.get("headline", "연계 피니시"))
	var detail := String(result.get("detail", ""))
	var meta: Dictionary = main._build_tag_meta().get(tag, {})
	var color: Color = meta.get("color", Color(1.0, 0.82, 0.28, 1.0)).lightened(0.18)
	var target := _hero_target_for_player(true)
	if String(result.get("target", "player")) == "enemy":
		target = _hero_target_for_player(false)
	elif String(result.get("target", "player")) == "field" and not player.field.is_empty():
		target = _field_slot_for(player, 0)
	_add_log("3연계 피니시: %s · %s" % [headline, detail])
	_record_build_trigger(tag, "%s!" % headline, target, color, true)

func _trigger_combo_bonus(tag: String, streak: int) -> void:
	var meta: Dictionary = main._build_tag_meta().get(tag, {})
	var combo_name = "%s %s 연계 %d" % [String(meta.get("icon", "")), String(meta.get("name", "")), streak]
	var combo_color := Color(1.0, 0.86, 0.34, 1.0)
	match tag:
		"fire":
			var burst_damage: int = 2 + int(streak / 3)
			if opponent.field.is_empty():
				opponent["health"] = int(opponent.get("health", 0)) - burst_damage
				_play_effect_hit_feedback(_hero_target_for_player(false), "폭발 %d" % burst_damage, Color(1.0, 0.46, 0.24, 1.0))
				combo_color = Color(1.0, 0.46, 0.24, 1.0)
			else:
				opponent.field[0]["health"] = int(opponent.field[0].get("health", 0)) - burst_damage
				_play_effect_hit_feedback(_field_slot_for(opponent, 0), "폭발 %d" % burst_damage, Color(1.0, 0.46, 0.24, 1.0))
				combo_color = Color(1.0, 0.46, 0.24, 1.0)
				_cleanup_dead_units(player, opponent)
			_add_log("연계 발동: 화염 카드 연속 사용으로 폭발 피해 %d" % burst_damage)
		"draw":
			_draw_cards(player, 1)
			if streak >= 3 and not bool(battle_state.get("draw_combo_mana_claimed", false)):
				player["mana"] = int(player.get("mana", 0)) + 1
				battle_state["draw_combo_mana_claimed"] = true
			_add_log("연계 발동: 드로우 카드 연속 사용으로 카드 1장 추가%s" % (" / 마나 +1" if streak >= 3 else ""))
			_play_effect_hit_feedback(_hero_target_for_player(true), combo_name, Color(0.42, 0.76, 1.0, 1.0))
			combo_color = Color(0.42, 0.76, 1.0, 1.0)
		"buff":
			if not player.field.is_empty():
				player.field[0]["attack"] = int(player.field[0].get("attack", 0)) + 1
				player.field[0]["health"] = int(player.field[0].get("health", 0)) + (1 if streak >= 3 else 0)
				player.field[0]["max_health"] = int(player.field[0].get("max_health", 0)) + (1 if streak >= 3 else 0)
				_add_log("연계 발동: 버프 카드 연속 사용으로 선봉 성장")
				_play_slot_pop_feedback(_field_slot_for(player, 0), "성장", Color(1.0, 0.82, 0.34, 1.0))
				combo_color = Color(1.0, 0.82, 0.34, 1.0)
		"death":
			var death_damage: int = 1 + (1 if streak >= 3 else 0)
			opponent["health"] = int(opponent.get("health", 0)) - death_damage
			_add_log("연계 발동: 사망 카드 연속 사용으로 적 영웅 피해 %d" % death_damage)
			_play_effect_hit_feedback(_hero_target_for_player(false), "영혼 피해 %d" % death_damage, Color(0.76, 0.5, 1.0, 1.0))
			combo_color = Color(0.76, 0.5, 1.0, 1.0)
		"summon":
			if not player.field.is_empty():
				var last_index: int = player.field.size() - 1
				player.field[last_index]["can_attack"] = true
				_add_log("연계 발동: 소환 카드 연속 사용으로 마지막 소환 유닛 즉시 공격")
				_play_slot_pop_feedback(_field_slot_for(player, last_index), "즉시 공격", Color(0.4, 1.0, 0.62, 1.0))
				combo_color = Color(0.4, 1.0, 0.62, 1.0)
		"low_hp":
			var recover: int = 1 + (1 if int(player.get("health", 0)) <= int(player.get("max_health", 0)) / 2 else 0)
			player["health"] = min(int(player.get("max_health", 0)), int(player.get("health", 0)) + recover)
			_add_log("연계 발동: 저체력 카드 연속 사용으로 영웅 체력 %d 회복" % recover)
			_play_effect_hit_feedback(_hero_target_for_player(true), "위험 반격", Color(0.42, 1.0, 0.62, 1.0))
			combo_color = Color(0.42, 1.0, 0.62, 1.0)
	var focus_target := _hero_target_for_player(true)
	if tag in ["fire", "death"]:
		focus_target = _hero_target_for_player(false)
	elif tag == "buff" and not player.field.is_empty():
		focus_target = _field_slot_for(player, 0)
	elif tag == "summon" and not player.field.is_empty():
		focus_target = _field_slot_for(player, player.field.size() - 1)
	_record_build_trigger(tag, combo_name, focus_target, combo_color, false)
	_trigger_hype_moment(focus_target, combo_name, combo_color, "combo", 10.0 + float(streak - 2) * 2.0, 34 + min(10, streak * 2), streak >= 3)

func _build_damage_bonus(source: Dictionary, is_spell: bool, owner_state: Dictionary) -> int:
	var bonus = 0
	if owner_state == player and _is_build_active("fire") and String(source.get("attr", "")) == "화염":
		bonus += 2
	if _is_build_active("low_hp") and not is_spell and owner_state == player and int(player.get("health", 0)) <= int(player.get("max_health", 0)) / 2:
		bonus += 1
	return bonus

func _top_resource_text() -> String:
	return "💧 %d/%d%s" % [
		int(player.get("mana", 0)),
		int(player.get("max_mana", 0)),
		("   ⏱ %d" % int(ceili(turn_timer.time_left))) if current_player == "player" and turn_timer != null and not turn_timer.is_stopped() else "",
	]

func _make_top_status_bar(compact: bool) -> PanelContainer:
	var panel = _make_battle_surface(Color(0.018, 0.026, 0.036, 0.92), Color(0.12, 0.22, 0.34, 0.8), 1, 10, 9)
	var tight = _is_tight_battle_layout()
	var mobile = _is_mobile_battle_layout()
	panel.custom_minimum_size = Vector2(0, 44 if mobile else (32 if tight else (42 if compact else 44)))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8 if tight else 12)
	panel.add_child(row)

	status_label = main._make_label("", 12 if tight else (14 if compact else 16), Color(0.9, 0.94, 1.0, 1.0))
	status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	status_label.clip_text = mobile
	row.add_child(status_label)

	turn_timer_label = main._make_label("", 11 if tight else (12 if compact else 13), Color(0.86, 0.92, 0.98, 1.0))
	turn_timer_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	turn_timer_label.custom_minimum_size = Vector2(46 if mobile else (118 if tight else (132 if compact else 170)), 0)
	row.add_child(turn_timer_label)

	var actions = HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 6 if tight else 8)
	row.add_child(actions)
	detail_toggle_button = main.ui.make_button("")
	detail_toggle_button.text = "정보"
	detail_toggle_button.focus_mode = Control.FOCUS_NONE
	detail_toggle_button.custom_minimum_size = Vector2(60 if mobile else (44 if tight else 54), 48 if mobile else (24 if tight else 28))
	detail_toggle_button.set_meta("header_toggle", true)
	_style_detail_action_button(detail_toggle_button, true)
	detail_toggle_button.add_theme_font_size_override("font_size", 16 if mobile else (10 if tight else 11))
	detail_toggle_button.pressed.connect(Callable(self, "_toggle_battle_details"))
	actions.add_child(detail_toggle_button)
	actions.add_child(_make_exit_button("메뉴", "_show_main_menu", Color(0.08, 0.12, 0.18, 0.96), tight, compact, mobile))
	if not mobile:
		actions.add_child(_make_exit_button("포기", "_abandon_run", Color(0.28, 0.1, 0.1, 0.96), tight, compact))
		if not OS.has_feature("web"):
			actions.add_child(_make_exit_button("종료", "_quit_game", Color(0.14, 0.14, 0.14, 0.96), tight, compact))
	return panel

func _make_exit_button(text: String, callback_method: String, color: Color, tight: bool, compact: bool, mobile: bool = false) -> Button:
	var button = main.ui.make_button("")
	button.text = text
	button.focus_mode = Control.FOCUS_NONE
	button.custom_minimum_size = Vector2(60 if mobile else (44 if tight else (54 if compact else 62)), 48 if mobile else (24 if tight else 28))
	var role := "danger" if callback_method == "_abandon_run" else "action"
	var accent := Color(0.9, 0.28, 0.26, 1.0) if role == "danger" else Color(0.34, 0.42, 0.52, 0.9)
	_style_battle_button(button, color, accent, false, role)
	button.add_theme_font_size_override("font_size", 16 if mobile else (10 if tight else 11))
	button.pressed.connect(Callable(main, callback_method))
	return button

func _make_battle_hero_art(hero_art: int, size: Vector2, enemy_side: bool) -> TextureRect:
	if enemy_side:
		var enemy: Dictionary = main.current_run.get("active_enemy", {})
		if String(enemy.get("id", "")) == "goblin_raider":
			return main._make_card_art_rect({"art_id": "goblin_raider"}, size)
		return main._make_art_rect(hero_art, size)
	var race_meta: Dictionary = main._current_race_meta()
	var representative_card: Dictionary = main.card_db.get_card(String(race_meta.get("representative_card_id", "")))
	return main._make_card_art_rect(representative_card, size)

func _make_side_info_card(title_text: String, side: Dictionary, hero_art: int, compact: bool, enemy_side: bool) -> PanelContainer:
	var tight = _is_tight_battle_layout()
	var panel = _make_battle_surface(Color(0.035, 0.048, 0.062, 0.86), Color(0.24, 0.38, 0.52, 0.7), 1, 10, 10)
	panel.custom_minimum_size = Vector2(0, 92 if tight else (112 if compact else 124))
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 5 if tight else 7)
	panel.add_child(box)

	var title: Label = main._make_label(title_text, 12 if tight else (13 if compact else 14), Color(0.74, 0.86, 1.0, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(title)

	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	box.add_child(row)
	row.add_child(_make_battle_hero_art(hero_art, Vector2(48, 48) if tight else (Vector2(54, 54) if compact else Vector2(62, 62)), enemy_side))

	var info_box = VBoxContainer.new()
	info_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info_box.add_theme_constant_override("separation", 4)
	row.add_child(info_box)

	var hero_name: Label = main._make_label(String(side.get("name", "")), 14 if tight else (15 if compact else 16), Color(0.96, 0.98, 0.93, 1.0))
	hero_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info_box.add_child(hero_name)

	var hp_text = "HP %d / %d" % [int(side.get("health", 0)), int(side.get("max_health", 0))]
	var hp_label: Label = main._make_label(hp_text, 13 if tight else (14 if compact else 15), Color(1.0, 0.76, 0.76, 1.0))
	hp_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info_box.add_child(hp_label)

	var sub_text = "공격 %d  |  손패 %d" % [
		_total_field_attack(side),
		(side.get("hand", []) as Array).size(),
	]
	if enemy_side:
		sub_text = "공격 %d  |  덱 %d" % [_total_field_attack(side), (side.get("deck", []) as Array).size()]
	var sub_label: Label = main._make_label(sub_text, 11 if tight else (12 if compact else 13), Color(0.84, 0.88, 0.94, 1.0))
	sub_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info_box.add_child(sub_label)
	var priority_chip: PanelContainer = _make_battle_badge("우선 목표" if enemy_side else "현재 상태", Color(0.07, 0.09, 0.12, 0.94), Color(0.7, 0.26, 0.22, 1.0) if enemy_side else Color(0.24, 0.5, 0.8, 1.0), 10 if tight else 11)
	box.add_child(priority_chip)

	if tight:
		var chip_row = HBoxContainer.new()
		chip_row.add_theme_constant_override("separation", 6)
		box.add_child(chip_row)
		var hp_chip_data: Dictionary = _make_tight_info_chip("HP %d" % int(side.get("health", 0)), Color(0.24, 0.12, 0.14, 1.0), 58)
		chip_row.add_child(hp_chip_data["panel"])
		var secondary_text = "덱 %d" % (side.get("deck", []) as Array).size() if enemy_side else "손패 %d" % (side.get("hand", []) as Array).size()
		var secondary_chip_data: Dictionary = _make_tight_info_chip(secondary_text, Color(0.12, 0.14, 0.22, 1.0), 62)
		chip_row.add_child(secondary_chip_data["panel"])

	if enemy_side:
		enemy_hero_name_label = hero_name
		enemy_hero_hp_label = hp_label
		enemy_hero_sub_label = sub_label
	else:
		player_hero_name_label = hero_name
		player_hero_hp_label = hp_label
		player_hero_sub_label = sub_label

	return panel

func _make_hero_target(side: Dictionary, hero_art: int, enemy_target: bool, compact: bool) -> Control:
	if _is_wide_tight_battle_layout():
		return _make_reference_hero(side, hero_art, enemy_target)
	var tight = _is_tight_battle_layout()
	var wide_tight = _is_wide_tight_battle_layout()
	var mobile = _is_mobile_battle_layout()
	var bg = Color(0.04, 0.052, 0.072, 0.94)
	var accent = Color(0.72, 0.18, 0.16, 1.0) if enemy_target else Color(0.18, 0.42, 0.72, 1.0)
	var node: Control
	var content_parent: Control
	if enemy_target:
		var button = main.ui.make_button("")
		button.text = ""
		button.focus_mode = Control.FOCUS_NONE
		button.custom_minimum_size = Vector2(0, 42 if mobile else (38 if wide_tight else (46 if tight else (72 if compact else 64))))
		button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		button.pressed.connect(Callable(self, "_attack_opponent_hero"))
		_style_battle_button(button, bg, accent, selected_attacker != -1 and not _is_player_input_locked())
		node = button
		content_parent = button
		hero_attack_button = button
	else:
		var panel = _make_battle_surface(bg, accent, 1, 8, 5 if tight else 8)
		panel.custom_minimum_size = Vector2(0, 40 if mobile else (32 if wide_tight else (40 if tight else (62 if compact else 54))))
		panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		node = panel
		content_parent = panel

	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8 if tight else 12)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content_parent.add_child(row)
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.offset_left = 8 if tight else 12
	row.offset_top = 4
	row.offset_right = -8 if tight else -12
	row.offset_bottom = -4

	var art: TextureRect = _make_battle_hero_art(hero_art, Vector2(28, 28) if mobile else (Vector2(24, 24) if wide_tight else (Vector2(30, 30) if tight else (Vector2(50, 50) if compact else Vector2(42, 42)))), enemy_target)
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(art)

	var name: Label
	var hp: Label
	if tight:
		name = main._make_label(String(side.get("name", "")), 13, Color(0.95, 0.98, 1.0, 1.0))
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name.autowrap_mode = TextServer.AUTOWRAP_OFF
		name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(name)
		hp = main._make_label("HP %d / %d" % [int(side.get("health", 0)), int(side.get("max_health", 0))], 12, Color(1.0, 0.62, 0.62, 1.0) if enemy_target else Color(0.72, 0.88, 1.0, 1.0))
		hp.autowrap_mode = TextServer.AUTOWRAP_OFF
		hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(hp)
	else:
		var info = VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_theme_constant_override("separation", 3)
		info.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(info)
		var eyebrow_text = "TARGET" if enemy_target else "PLAYER"
		var eyebrow: Label = main._make_label(eyebrow_text, 10, Color(0.58, 0.72, 0.88, 1.0))
		eyebrow.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		eyebrow.autowrap_mode = TextServer.AUTOWRAP_OFF
		eyebrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(eyebrow)
		name = main._make_label(String(side.get("name", "")), 17 if compact else 16, Color(0.95, 0.98, 1.0, 1.0))
		name.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		name.autowrap_mode = TextServer.AUTOWRAP_OFF
		name.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(name)
		hp = main._make_label("HP %d / %d" % [int(side.get("health", 0)), int(side.get("max_health", 0))], 14 if compact else 13, Color(1.0, 0.62, 0.62, 1.0) if enemy_target else Color(0.72, 0.88, 1.0, 1.0))
		hp.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		hp.autowrap_mode = TextServer.AUTOWRAP_OFF
		hp.mouse_filter = Control.MOUSE_FILTER_IGNORE
		info.add_child(hp)
	if enemy_target:
		opponent_hero_target = node
		opponent_hero_target_hp_label = hp
	else:
		player_hero_target = node
		player_hero_target_hp_label = hp

	var badge_text = _hero_attack_target_badge_text() if enemy_target else "내 영웅"
	var badge_accent = accent
	if enemy_target and selected_attacker != -1 and not _is_player_input_locked():
		badge_accent = Color(1.0, 0.32, 0.26, 1.0)
	var badge = _make_battle_badge(badge_text, Color(0.08, 0.1, 0.13, 0.92), badge_accent, 9 if tight else 10)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(badge)
	if enemy_target:
		opponent_hero_target_badge = badge
		opponent_hero_target_badge_label = badge.get_meta("text_label") as Label
	return node

func _hero_attack_target_badge_text() -> String:
	if _enemy_vanguard_blocks_hero():
		return "선봉 먼저" if _is_tight_battle_layout() else "직접 공격 잠김 · 선봉 먼저"
	if selected_attacker != -1 and not _is_player_input_locked():
		var damage := _predict_hero_attack_damage(_selected_player_attacker(), player, false)
		if int(opponent.get("health", 0)) <= damage:
			return "클릭하면 승리"
		return "HP %d → %d" % [int(opponent.health), maxi(0, int(opponent.health) - damage)]
	return "공격할 아군 선택"

func _make_board_lane_header(title_text: String, subtitle_text: String, compact: bool, enemy_lane: bool) -> PanelContainer:
	var tight = _is_tight_battle_layout()
	var panel = _make_battle_surface(Color(0.025, 0.034, 0.045, 0.74), Color(0.58, 0.18, 0.16, 0.9) if enemy_lane else Color(0.18, 0.42, 0.7, 0.9), 1, 8, 8)
	panel.custom_minimum_size = Vector2(0, 22 if tight else (30 if compact else 28))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row = HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var icon_label: Label = main._make_label("▲" if enemy_lane else "▼", 9 if tight else 11, Color(0.62, 0.72, 0.86, 1.0))
	icon_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(icon_label)
	var title: Label = main._make_label(title_text, 12 if tight else (14 if compact else 15), Color(1.0, 0.94, 0.84, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(title)
	var subtitle: Label = main._make_label(subtitle_text, 10 if tight else (11 if compact else 12), Color(0.76, 0.82, 0.9, 1.0))
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	subtitle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	subtitle.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(subtitle)
	return panel

func _make_collision_line(compact: bool) -> PanelContainer:
	var tight = _is_tight_battle_layout()
	var panel = _make_battle_surface(Color(0.08, 0.045, 0.035, 0.9), Color(0.92, 0.36, 0.2, 0.95), 1, 8, 4 if tight else 5)
	panel.custom_minimum_size = Vector2(0, 14 if tight else (22 if compact else 24))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row = HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var left_line = ColorRect.new()
	left_line.color = Color(1.0, 0.46, 0.18, 0.72)
	left_line.custom_minimum_size = Vector2(0, 2)
	left_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(left_line)
	var label: Label = main._make_label("", 11 if tight else 12, Color(1.0, 0.72, 0.48))
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	label.size_flags_stretch_ratio = 30.0
	enemy_intent_label = label
	row.add_child(label)
	var right_line = ColorRect.new()
	right_line.color = Color(0.34, 0.72, 1.0, 0.62)
	right_line.custom_minimum_size = Vector2(0, 2)
	right_line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(right_line)
	return panel

func _make_meta_box(title_text: String, compact: bool) -> VBoxContainer:
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10 if compact else 12)
	var title: Label = main._make_label(title_text, 16 if compact else 18, Color(1.0, 0.88, 0.55, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(title)
	return box

func _make_section_panel(title_text: String, compact: bool, min_height: int = 0) -> Dictionary:
	var panel = _make_battle_surface(Color(0.035, 0.048, 0.062, 0.86), Color(0.18, 0.3, 0.42, 0.7), 1, 10, 12)
	if min_height > 0:
		panel.custom_minimum_size = Vector2(0, min_height)
	var tight = _is_tight_battle_layout()
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 6 if tight else (10 if compact else 12))
	var title: Label = main._make_label(title_text, 14 if tight else (16 if compact else 18), Color(0.72, 0.86, 1.0, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(title)
	panel.add_child(box)
	return {
		"panel": panel,
		"content": box,
	}

func _make_right_info_panel(title_text: String, compact: bool, min_height: int, accent_color: Color) -> Dictionary:
	var tight = _is_tight_battle_layout()
	var panel = _make_battle_surface(Color(0.03, 0.04, 0.052, 0.88), accent_color, 1, 10, 8)
	panel.custom_minimum_size = Vector2(0, min_height)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box = VBoxContainer.new()
	box.add_theme_constant_override("separation", 4 if tight else (6 if compact else 8))
	panel.add_child(box)

	var header = HBoxContainer.new()
	header.add_theme_constant_override("separation", 6)
	box.add_child(header)

	var marker = ColorRect.new()
	marker.color = accent_color
	marker.custom_minimum_size = Vector2(3, 14 if tight else 18)
	header.add_child(marker)

	var title: Label = main._make_label(title_text, 12 if tight else (13 if compact else 14), Color(0.78, 0.9, 1.0, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)

	var divider = ColorRect.new()
	divider.color = Color(accent_color.r, accent_color.g, accent_color.b, 0.42)
	divider.custom_minimum_size = Vector2(0, 1)
	box.add_child(divider)

	return {
		"panel": panel,
		"content": box,
	}

func _make_deck_preview_panel(compact: bool, min_height: int) -> Dictionary:
	var deck_panel: Dictionary = _make_right_info_panel("남은 덱", compact, min_height, Color(0.42, 0.33, 0.72, 1.0))
	var deck_box: VBoxContainer = deck_panel["content"]
	var tight = _is_tight_battle_layout()

	var count_row = HBoxContainer.new()
	count_row.add_theme_constant_override("separation", 6 if tight else 8)
	deck_box.add_child(count_row)

	var deck_icon: Label = main._make_label("덱", 12 if tight else (15 if compact else 17), Color(0.7, 0.62, 1.0, 1.0))
	deck_icon.autowrap_mode = TextServer.AUTOWRAP_OFF
	deck_icon.visible = false
	count_row.add_child(deck_icon)

	deck_count_label = main._make_label("", 13 if tight else (15 if compact else 16), Color(0.98, 0.96, 0.82, 1.0))
	deck_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	deck_count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	count_row.add_child(deck_count_label)

	if not tight:
		var hint: Label = main._make_label("다음 드로우 후보", 10 if compact else 11, Color(0.58, 0.64, 0.72, 1.0))
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		deck_box.add_child(hint)
	else:
		var hint_chip_data: Dictionary = _make_tight_info_chip("다음 드로우", Color(0.1, 0.12, 0.2, 1.0), 76)
		deck_box.add_child(hint_chip_data["panel"])

	var deck_scroll = ScrollContainer.new()
	deck_scroll.custom_minimum_size = Vector2(0, max(26 if tight else 38, min_height - (52 if tight else 64)))
	deck_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	deck_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	deck_box.add_child(deck_scroll)

	deck_list_label = RichTextLabel.new()
	deck_list_label.fit_content = true
	deck_list_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	deck_list_label.scroll_active = false
	deck_list_label.bbcode_enabled = true
	deck_list_label.custom_minimum_size = Vector2(0, max(22 if tight else 34, min_height - (58 if tight else 72)))
	deck_list_label.add_theme_color_override("default_color", Color(0.82, 0.87, 0.92, 1.0))
	deck_list_label.add_theme_font_size_override("normal_font_size", 14)
	deck_scroll.add_child(deck_list_label)

	return deck_panel

func _make_battle_log_panel(compact: bool, min_height: int) -> Dictionary:
	var log_panel: Dictionary = _make_right_info_panel("전투 로그", compact, min_height, Color(0.62, 0.42, 0.18, 1.0))
	var log_box: VBoxContainer = log_panel["content"]
	var tight = _is_tight_battle_layout()
	if not tight:
		var sub: Label = main._make_label("최근 행동이 위에 표시됩니다.", 10 if compact else 11, Color(0.62, 0.66, 0.72, 1.0))
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		log_box.add_child(sub)
	var log_hint_chip: PanelContainer = main.ui.make_chip("사망 / 드로우 / 빌드 효과 확인", Color(0.16, 0.12, 0.08, 1.0), Color(0.96, 0.9, 0.76, 1.0), 10 if tight else 11)
	log_box.add_child(log_hint_chip)

	log_label = RichTextLabel.new()
	log_label.fit_content = false
	log_label.scroll_active = true
	log_label.bbcode_enabled = true
	log_label.custom_minimum_size = Vector2(0, max(58 if tight else 74, min_height - (44 if tight else 54)))
	log_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_label.add_theme_color_override("default_color", Color(0.86, 0.9, 0.94, 1.0))
	log_label.add_theme_font_size_override("normal_font_size", 10 if tight else (11 if compact else 12))
	log_box.add_child(log_label)

	return log_panel

func _make_battle_action_panel(compact: bool) -> PanelContainer:
	var tight = _is_tight_battle_layout()
	var wide_tight = _is_wide_tight_battle_layout()
	var mobile = _is_mobile_battle_layout()
	var vertical_stack = compact and not wide_tight
	var race_meta: Dictionary = main._current_race_meta()
	var race_color: Color = race_meta.get("color", Color(0.42, 0.68, 1.0, 1.0))
	var guidance_mode := _battle_guidance_mode()
	var action_accent := Color(1.0, 0.74, 0.24, 1.0) if guidance_mode != GUIDANCE_MODE_HINT else Color(0.42, 0.68, 1.0, 1.0)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override('panel', BATTLE_STYLES.make_action_dock_style(action_accent, 8 if wide_tight else 12))
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var landscape_phone: bool = mobile
	var box: BoxContainer = HBoxContainer.new() if mobile or wide_tight else VBoxContainer.new()
	box.add_theme_constant_override('separation', 8 if tight else 10)
	panel.add_child(box)
	battle_action_caption_label = main._make_label("현재 전장 · 적 공격 예고", 12 if mobile else (12 if tight else (14 if compact else 15)), Color(1.0, 0.88, 0.52, 1.0))
	battle_action_caption_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	battle_action_caption_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if mobile else TextServer.AUTOWRAP_OFF
	battle_action_caption_label.clip_text = not mobile
	battle_action_caption_label.custom_minimum_size = Vector2(0 if not wide_tight else 168, 0)
	battle_action_caption_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL if not wide_tight else Control.SIZE_SHRINK_CENTER
	battle_action_caption_label.add_theme_constant_override("outline_size", 3)
	battle_action_caption_label.add_theme_color_override("font_outline_color", Color(0.0, 0.0, 0.0, 0.72))
	box.add_child(battle_action_caption_label)
	battle_action_caption_label.visible = not landscape_phone
	if tight and (not wide_tight) and (not landscape_phone):
		var mode_description := "도움은 위치만 비춥니다. 행동은 직접 선택합니다." if _uses_tutorial_guidance() else "현재 전장 기준 · 부가효과 미확정"
		var sub: Label = main._make_label(mode_description, 10, Color(0.66, 0.72, 0.8, 1.0))
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		box.add_child(sub)

	recommended_action_button = main.ui.make_button("")
	recommended_action_button.text = "다음 행동"
	var primary_height := 56 if mobile else 56 if wide_tight else 64 if tight else 70 if compact else 78
	if guidance_mode == GUIDANCE_MODE_HINT:
		primary_height = mini(primary_height, 58)
	recommended_action_button.custom_minimum_size = Vector2(0 if mobile else (320 if vertical_stack else 0), primary_height)
	recommended_action_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if vertical_stack and not landscape_phone:
		recommended_action_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_style_recommended_action_button(recommended_action_button, "play_card", "", guidance_mode)
	recommended_action_button.add_theme_font_size_override('font_size', 18 if mobile else 16 if tight else 20)
	recommended_action_button.pressed.connect(Callable(self, "_on_recommended_action_pressed"))
	box.add_child(recommended_action_button)

	var secondary_parent: BoxContainer = box

	race_power_button = main.ui.make_button("")
	race_power_button.text = _race_power_button_text()
	race_power_button.tooltip_text = "전투당 1회 · %s" % String(race_meta.get("power_text", ""))
	race_power_button.custom_minimum_size = Vector2(0, 56 if mobile else 44 if wide_tight else 46 if tight else 50 if compact else 54)
	race_power_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_race_power_action_button(race_power_button, race_color, false, true)
	race_power_button.add_theme_font_size_override("font_size", 16 if mobile else (10 if tight else 12))
	race_power_button.pressed.connect(Callable(self, "_on_race_power_pressed"))
	secondary_parent.add_child(race_power_button)

	end_turn_button = main.ui.make_button("")
	end_turn_button.text = "턴 넘기기"
	end_turn_button.custom_minimum_size = Vector2(0, 56 if mobile else 40 if wide_tight else 44 if tight else 46 if compact else 50)
	end_turn_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_style_end_turn_action_button(end_turn_button, false)
	end_turn_button.add_theme_font_size_override("font_size", 18 if mobile else (11 if tight else 13))
	end_turn_button.pressed.connect(Callable(self, "_on_end_turn_pressed"))
	secondary_parent.add_child(end_turn_button)

	return panel

func _make_detail_toggle_row(compact: bool) -> HBoxContainer:
	var tight = _is_tight_battle_layout()
	var row = HBoxContainer.new()
	row.add_theme_constant_override('separation', 8)
	var title: Label = main._make_label("상세 보기", 11 if tight else (12 if compact else 13), Color(0.76, 0.82, 0.9, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(title)
	detail_toggle_button = main.ui.make_button("")
	detail_toggle_button.text = "상세 정보"
	detail_toggle_button.custom_minimum_size = Vector2(124 if tight else 144, 30 if tight else 34)
	_style_detail_action_button(detail_toggle_button, false)
	detail_toggle_button.add_theme_font_size_override('font_size', 10 if tight else 12)
	detail_toggle_button.pressed.connect(Callable(self, "_toggle_battle_details"))
	row.add_child(detail_toggle_button)
	return row

func _make_battle_detail_panel(compact: bool) -> PanelContainer:
	var tight = _is_tight_battle_layout()
	var panel = _make_battle_surface(Color(0.028, 0.038, 0.05, 0.96), Color(0.18, 0.32, 0.46, 0.7), 1, 10, 10)
	panel.visible = battle_detail_visible
	var outer = VBoxContainer.new()
	outer.add_theme_constant_override("separation", 8 if tight else 10)
	panel.add_child(outer)
	battle_objective_label.reparent(outer)
	battle_objective_label.visible = true
	battle_objective_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	battle_objective_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	battle_objective_label.clip_text = false
	if _should_show_battle_tutorial():
		var help: Dictionary = _battle_tutorial_content()
		outer.add_child(main._make_label("\n".join(help.get("lines", [])), 14, Color(0.86, 0.9, 0.96)))
		var understood: Button = main.ui.make_button("")
		understood.text = "안내 확인"
		understood.custom_minimum_size.y = 44
		understood.pressed.connect(func():
			_dismiss_battle_tutorial()
			understood.disabled = true
		)
		outer.add_child(understood)

	var top_row: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 8)
	outer.add_child(top_row)

	var meta_panel = _make_battle_surface(Color(0.045, 0.055, 0.07, 0.94), Color(0.22, 0.3, 0.4, 0.7), 1, 8, 8)
	meta_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(meta_panel)
	var meta_box = VBoxContainer.new()
	meta_box.add_theme_constant_override("separation", 6)
	meta_panel.add_child(meta_box)
	var meta_title: Label = main._make_label("전투 메모", 11 if tight else (12 if compact else 13), Color(1.0, 0.88, 0.55, 1.0))
	meta_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	meta_box.add_child(meta_title)
	enemy_hand_count_label = main._make_label("", 10 if tight else 12, Color(0.84, 0.88, 0.94, 1.0))
	enemy_hand_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	meta_box.add_child(enemy_hand_count_label)
	enemy_deck_count_label = main._make_label("", 10 if tight else 12, Color(0.84, 0.88, 0.94, 1.0))
	enemy_deck_count_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	meta_box.add_child(enemy_deck_count_label)
	var deck_chip_data: Dictionary = _make_tight_info_chip("덱 0 | 버림 0", Color(0.1, 0.12, 0.2, 1.0), 124) if tight else _make_status_chip("덱 0 | 버림 0", Color(0.1, 0.12, 0.2, 1.0), 12 if compact else 13)
	player_deck_status_label = deck_chip_data["label"]
	meta_box.add_child(deck_chip_data["panel"])

	var build_panel = _make_battle_surface(Color(0.045, 0.055, 0.07, 0.94), Color(0.22, 0.3, 0.4, 0.7), 1, 8, 8)
	build_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(build_panel)
	var build_box = VBoxContainer.new()
	build_box.add_theme_constant_override("separation", 6)
	build_panel.add_child(build_box)
	var build_title: Label = main._make_label("빌드 시너지", 11 if tight else (12 if compact else 13), Color(1.0, 0.88, 0.55, 1.0))
	build_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	build_box.add_child(build_title)
	var chips_wrap: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	chips_wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chips_wrap.add_theme_constant_override("separation", 4 if tight else 8)
	build_box.add_child(chips_wrap)
	build_chip_box = chips_wrap

	var bottom_row: BoxContainer = VBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 8 if tight else 10)
	outer.add_child(bottom_row)
	var deck_panel: Dictionary = _make_deck_preview_panel(compact, 110 if tight else 132)
	deck_panel["panel"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_row.add_child(deck_panel["panel"])
	var log_panel: Dictionary = _make_battle_log_panel(compact, 110 if tight else 132)
	log_panel["panel"].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_row.add_child(log_panel["panel"])
	return panel

func handle_back() -> void:
	if not leaving_battle and not dismiss_battle_overlay():
		_show_battle_choice_details()

func dismiss_battle_overlay() -> bool:
	if is_instance_valid(landscape_view):
		return landscape_view.handle_back()
	var choice_dialog: Control = main.modal_layer.get_node_or_null("BattleChoiceDialog")
	if is_instance_valid(choice_dialog) and choice_dialog.visible:
		choice_dialog.request_close()
		return true
	if battle_detail_visible:
		_toggle_battle_details()
		return true
	if not pending_action.is_empty():
		_cancel_ally_selection()
		return true
	return false

func _toggle_battle_details() -> void:
	if presentation != null: presentation.cancel_focus()
	battle_detail_visible = not battle_detail_visible
	if is_instance_valid(detail_overlay):
		detail_overlay.visible = battle_detail_visible
	if detail_panel != null and is_instance_valid(detail_panel):
		detail_panel.visible = battle_detail_visible
	if detail_toggle_button != null and is_instance_valid(detail_toggle_button):
		detail_toggle_button.text = "상세 닫기" if battle_detail_visible else "상세 정보"
	if not battle_detail_visible: _check_no_actions_loss()

func _on_surrender_pressed() -> void:
	if _is_player_input_locked():
		return
	_add_log("전투에서 도망쳤습니다. (패배)")
	_finish_player_defeat()

func _recommended_ready_attacker_index() -> int:
	var best_index = -1
	var best_attack = -1
	for i in range(player.field.size()):
		var unit: Dictionary = player.field[i]
		if not bool(unit.get("can_attack", false)):
			continue
		var attack = int(unit.get("attack", 0))
		if attack > best_attack:
			best_attack = attack
			best_index = i
	return best_index

func _recommended_attack_target_index(attacker: Dictionary) -> int:
	for i in range(opponent.field.size()):
		if bool(Dictionary(opponent.field[i]).get("is_vanguard", false)):
			return i
	var best_lethal_index = -1
	var best_lethal_attack = -1
	for i in range(opponent.field.size()):
		var enemy_unit: Dictionary = opponent.field[i]
		var prediction = _predict_unit_attack(attacker, enemy_unit, player, opponent)
		if bool(prediction.get("lethal", false)):
			var threat = int(enemy_unit.get("attack", 0))
			if threat > best_lethal_attack:
				best_lethal_attack = threat
				best_lethal_index = i
	if best_lethal_index != -1:
		return best_lethal_index
	# With the vanguard gone, pressure the hero instead of throwing away units.
	return -1

func _recommended_action_text() -> String:
	return "도움 보기" if _uses_tutorial_guidance() else "전투 정보"

func _battle_action_caption_text(state: Dictionary) -> String:
	if not _uses_tutorial_guidance():
		return "현재 전장 · 공격 결과 비교" if selected_attacker >= 0 else "현재 전장 · 적 공격 예고"
	return "상대 행동 중" if String(state.get("kind", "")) == "wait" else "도움은 누를 위치만 알려줍니다"

func _show_recommendation_route_feedback(source: Control, target: Control, source_text: String, target_text: String) -> void:
	if source != null and is_instance_valid(source):
		_show_slot_overlay_text(source, source_text, Color(1.0, 0.82, 0.3, 1.0))
		_spawn_target_glow(source, Color(1.0, 0.72, 0.22, 1.0), 0.72)
	if target != null and is_instance_valid(target):
		_show_slot_overlay_text(target, target_text, Color(1.0, 0.34, 0.26, 1.0))
		_spawn_target_glow(target, Color(1.0, 0.3, 0.22, 1.0), 0.72)

func _focus_recommended_hand_card(card_index: int, prepare_touch_selection: bool) -> void:
	if card_index < 0 or card_index >= player.hand.size():
		return
	var card: Dictionary = player.hand[card_index]
	var hand_slot := int(card.get("_hand_slot", card_index))
	if prepare_touch_selection and _uses_touch_hand_selection():
		selected_hand_slot = hand_slot
		_render_hand()
		hand_render_signature = _hand_signature()
	var card_control := _hand_card_control(hand_slot)
	if card_control != null:
		_show_slot_overlay_text(card_control, "직접 클릭", Color(1.0, 0.82, 0.3, 1.0))
		_spawn_target_glow(card_control, Color(1.0, 0.72, 0.22, 1.0), 0.72)
		if hand_scroll != null and is_instance_valid(hand_scroll):
			var desired := int(round(card_control.position.x + card_control.custom_minimum_size.x * 0.5 - hand_scroll.size.x * 0.5))
			var max_scroll := maxi(0, int(ceil(hand_box.custom_minimum_size.x - hand_scroll.size.x)))
			hand_scroll.scroll_horizontal = clampi(desired, 0, max_scroll)
	_show_card_board_preview(card, true)
	_play_sfx("hover")

func _focus_recommended_action(state: Dictionary, prepare_selection: bool) -> void:
	var kind := String(state.get("kind", ""))
	match kind:
		"hero_attack_direct", "unit_attack_direct":
			var attacker_index := int(state.get("attacker_index", -1))
			if attacker_index < 0 or attacker_index >= player.field.size():
				return
			if prepare_selection:
				_on_player_unit_pressed(attacker_index)
				return
			var target: Control = opponent_hero_target
			var target_text := "2. 적 영웅"
			if kind == "unit_attack_direct":
				target = _field_slot_for(opponent, int(state.get("target_index", -1)))
				target_text = "2. 추천 대상"
			_show_recommendation_route_feedback(_field_slot_for(player, attacker_index), target, "1. 추천 공격자", target_text)
		"hero_attack_selected":
			_show_recommendation_route_feedback(_field_slot_for(player, selected_attacker), opponent_hero_target, "1. 선택됨", "2. 직접 클릭")
		"unit_attack_selected":
			_show_recommendation_route_feedback(_field_slot_for(player, selected_attacker), _field_slot_for(opponent, int(state.get("target_index", -1))), "1. 선택됨", "2. 직접 클릭")
		"play_card":
			_focus_recommended_hand_card(int(state.get("card_index", -1)), prepare_selection)
		"race_power":
			if race_power_button != null and is_instance_valid(race_power_button):
				_show_slot_overlay_text(race_power_button, "직접 클릭", main._current_race_meta().get("color", Color(0.42, 0.68, 1.0, 1.0)))
				_spawn_target_glow(race_power_button, main._current_race_meta().get("color", Color(0.42, 0.68, 1.0, 1.0)), 0.72)
				_play_sfx("hover")

func _on_recommended_action_pressed() -> void:
	if _is_player_input_locked():
		return
	if _uses_tutorial_guidance():
		var state := _recommended_action_state()
		if main.Onboarding.first_battle(main.current_run) or String(state.get("kind", "")) == "end_turn":
			_show_first_play_help(state)
		else:
			_focus_recommended_action(state, false)
		if is_instance_valid(landscape_view) and not main.Onboarding.first_battle(main.current_run):
			landscape_view.show_help()
		return
	_show_battle_choice_details()

func _show_battle_choice_details() -> void:
	if main.modal_layer.has_node("BattleChoiceDialog"):
		return
	if is_instance_valid(landscape_view):
		landscape_view.cancel_focus()
		landscape_view.close_detail()
	var dialog: Control = preload("res://src/ui/components/battle_choice_view.gd").show_dialog(main, _battle_choice_data())
	if is_instance_valid(landscape_view):
		landscape_view.card_dialog = dialog

func _execute_recommended_action(state: Dictionary) -> void:
	match String(state.get("kind", "")):
		"hero_attack_selected":
			await _execute_player_hero_attack(selected_attacker)
			selected_attacker = -1
			_check_game_over()
			_refresh_ui()
			_store_battle_snapshot()
			_check_no_actions_loss()
		"unit_attack_selected":
			await _execute_player_unit_attack(selected_attacker, int(state.get("target_index", -1)))
			selected_attacker = -1
			_check_game_over()
			_refresh_ui()
			_store_battle_snapshot()
			_check_no_actions_loss()
		"hero_attack_direct":
			await _execute_player_hero_attack(int(state.get("attacker_index", -1)))
			_check_game_over()
			_refresh_ui()
			_store_battle_snapshot()
			_check_no_actions_loss()
		"unit_attack_direct":
			await _execute_player_unit_attack(int(state.get("attacker_index", -1)), int(state.get("target_index", -1)))
			_check_game_over()
			_refresh_ui()
			_store_battle_snapshot()
			_check_no_actions_loss()
		"play_card":
			_on_hand_card_pressed(int(state.get("card_index", -1)))
		"race_power":
			_on_race_power_pressed()
		_:
			_on_end_turn_pressed()

func _initialize_battle_runtime_ui() -> void:
	turn_overlay = Panel.new()
	turn_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	turn_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style = StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_width_left = 60
	style.border_width_right = 60
	style.border_width_top = 60
	style.border_width_bottom = 60
	style.border_color = Color(0, 0, 0, 0)
	style.border_blend = true
	turn_overlay.add_theme_stylebox_override("panel", style)
	main.modal_layer.add_child(turn_overlay)

	if turn_timer != null and is_instance_valid(turn_timer):
		turn_timer.queue_free()
	turn_timer = Timer.new()
	turn_timer.one_shot = true
	turn_timer.timeout.connect(Callable(self, "_on_turn_timeout"))
	main.root_box.add_child(turn_timer)

func _escape_rich_text(value: String) -> String:
	return value.replace("[", "[lb]")

func _total_field_attack(side: Dictionary) -> int:
	var total = 0
	for unit in side.get("field", []):
		total += int(Dictionary(unit).get("attack", 0))
	return total

func _build_stat_chip_texts() -> Array[String]:
	var scores: Dictionary = main._current_build_scores()
	return [
		"화염 %d" % int(scores.get("fire", 0)),
		"드로우 %d" % int(scores.get("draw", 0)),
		"사망 %d" % int(scores.get("death", 0)),
		"버프 %d" % int(scores.get("buff", 0)),
		"저체력 %d" % int(scores.get("low_hp", 0)),
		"소환 %d" % int(scores.get("summon", 0)),
	]

func _build_stat_chip_color(index: int) -> Color:
	var colors = [
		Color(0.42, 0.22, 0.12, 1.0),
		Color(0.14, 0.22, 0.38, 1.0),
		Color(0.24, 0.16, 0.34, 1.0),
		Color(0.36, 0.3, 0.12, 1.0),
		Color(0.34, 0.14, 0.16, 1.0),
		Color(0.12, 0.26, 0.2, 1.0),
	]
	return colors[index % colors.size()]

func _build_stat_chip_tags() -> Array[Dictionary]:
	var scores: Dictionary = main._current_build_scores()
	return [
		{"tag": "fire", "label": "화염", "value": int(scores.get("fire", 0))},
		{"tag": "draw", "label": "드로우", "value": int(scores.get("draw", 0))},
		{"tag": "death", "label": "사망", "value": int(scores.get("death", 0))},
		{"tag": "buff", "label": "버프", "value": int(scores.get("buff", 0))},
		{"tag": "low_hp", "label": "저체력", "value": int(scores.get("low_hp", 0))},
		{"tag": "summon", "label": "소환", "value": int(scores.get("summon", 0))},
	]

func _card_accent_color(card: Dictionary) -> Color:
	return main.ui.card_race_color(card)

func _make_modern_style(bg_color: Color, border_color: Color, border_width: int = 1, radius: int = 8, margin: int = 10) -> StyleBoxFlat:
	return BATTLE_STYLES.make_modern_style(bg_color, border_color, border_width, radius, margin)

func _make_battle_surface(bg_color: Color, accent_color: Color, border_width: int = 1, radius: int = 8, margin: int = 10) -> PanelContainer:
	var panel := BATTLE_STYLES.make_battle_surface(bg_color, accent_color, border_width, radius, margin)
	panel.mouse_filter = Control.MOUSE_FILTER_PASS
	return panel

func _style_battle_button(button: Button, bg_color: Color, accent_color: Color, active: bool = false, role: String = "action") -> void:
	BATTLE_STYLES.apply_battle_button(button, bg_color, accent_color, active, role)

func _style_recommended_action_button(button: Button, kind: String, outcome: String, guidance_mode: String) -> void:
	if kind == "wait":
		BATTLE_STYLES.apply_custom_button_style(button, Color(0.075, 0.085, 0.1, 0.92), Color(0.22, 0.26, 0.32, 0.86), Color(0.74, 0.78, 0.84, 1.0), 1, 8, 18, 13, 2, 1)
		return
	if outcome == "victory":
		BATTLE_STYLES.apply_custom_button_style(button, Color(0.48, 0.095, 0.045, 1.0), Color(1.0, 0.78, 0.24, 1.0), Color(1.0, 0.98, 0.88, 1.0), 3, 8, 22, 15, 11, 4)
		return
	if guidance_mode == GUIDANCE_MODE_HINT and kind != "end_turn":
		BATTLE_STYLES.apply_custom_button_style(button, Color(0.045, 0.075, 0.105, 0.98), Color(0.38, 0.68, 1.0, 0.95), Color(0.88, 0.95, 1.0, 1.0), 2, 8, 20, 13, 6, 2)
		return
	if kind == "end_turn":
		BATTLE_STYLES.apply_custom_button_style(button, Color(0.055, 0.22, 0.34, 1.0), Color(0.38, 0.78, 1.0, 1.0), Color(0.9, 0.98, 1.0, 1.0), 3, 8, 22, 15, 10, 3)
		return
	BATTLE_STYLES.apply_custom_button_style(button, Color(0.42, 0.25, 0.055, 1.0), Color(1.0, 0.78, 0.26, 1.0), Color(1.0, 0.98, 0.86, 1.0), 3, 8, 22, 15, 12, 4)

func _style_race_power_action_button(button: Button, race_color: Color, recommended: bool, enabled: bool) -> void:
	if not enabled:
		BATTLE_STYLES.apply_custom_button_style(button, Color(0.05, 0.055, 0.065, 0.82), Color(0.16, 0.18, 0.22, 0.8), Color(0.58, 0.6, 0.64, 1.0), 1, 7, 13, 8, 1, 1)
		return
	var bg := Color(0.1, 0.055, 0.16, 0.96).lerp(race_color.darkened(0.48), 0.42)
	var border := race_color.lightened(0.16) if recommended else race_color.darkened(0.08)
	BATTLE_STYLES.apply_custom_button_style(button, bg, border, Color(0.96, 0.92, 1.0, 1.0), 2 if recommended else 1, 7, 14, 9, 7 if recommended else 3, 2)

func _style_end_turn_action_button(button: Button, recommended: bool) -> void:
	if not _is_landscape_phone() and not _is_player_input_locked() and pending_action.is_empty() and not recommended:
		BATTLE_STYLES.apply_custom_button_style(button, Color(0.19, 0.13, 0.035), Color(0.92, 0.72, 0.28), Color(1.0, 0.94, 0.76), 2, 7, 14, 8, 4, 1)
		return
	if recommended:
		BATTLE_STYLES.apply_custom_button_style(button, Color(0.035, 0.22, 0.12, 0.98), Color(0.3, 1.0, 0.58, 1.0), Color(0.9, 0.98, 1.0, 1.0), 2, 7, 15, 9, 7, 2)
	else:
		BATTLE_STYLES.apply_custom_button_style(button, Color(0.055, 0.065, 0.078, 0.92), Color(0.2, 0.25, 0.31, 0.86), Color(0.7, 0.74, 0.8, 1.0), 1, 7, 14, 8, 2, 1)

func _style_detail_action_button(button: Button, compact: bool = false) -> void:
	BATTLE_STYLES.apply_custom_button_style(button, Color(0.035, 0.043, 0.052, 0.9), Color(0.18, 0.24, 0.31, 0.84), Color(0.76, 0.82, 0.9, 1.0), 1, 6, 10 if compact else 12, 5 if compact else 7, 1, 1)

func _make_battle_badge(text: String, bg_color: Color, accent_color: Color, font_size: int = 11) -> PanelContainer:
	var panel = _make_battle_surface(bg_color, accent_color, 1, 6, 5)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var label: Label = main._make_label(text, font_size, Color(0.9, 0.94, 1.0, 1.0))
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	panel.add_child(label)
	panel.set_meta("text_label", label)
	return panel

func _make_field_slot_style(bg_color: Color, border_color: Color, border_width: int = 2) -> StyleBoxFlat:
	return BATTLE_STYLES.make_field_slot_style(bg_color, border_color, border_width)

func _make_status_chip(text: String, bg_color: Color, font_size: int) -> Dictionary:
	var panel: PanelContainer = main.ui.make_surface_panel(bg_color, bg_color.lightened(0.16), 1, 8, 10)
	panel.custom_minimum_size = Vector2(0, 48)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var label: Label = main._make_label(text, font_size, Color(0.96, 0.97, 0.94, 1.0))
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	panel.add_child(label)
	return {
		"panel": panel,
		"label": label,
	}

func _make_tight_info_chip(text: String, bg_color: Color, width: int = 72) -> Dictionary:
	var panel: PanelContainer = main.ui.make_surface_panel(bg_color, bg_color.lightened(0.18), 1, 8, 6)
	panel.custom_minimum_size = Vector2(width, 24)
	panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	var label: Label = main._make_label(text, 11, Color(0.96, 0.97, 0.94, 1.0))
	label.autowrap_mode = TextServer.AUTOWRAP_OFF
	panel.add_child(label)
	return {
		"panel": panel,
		"label": label,
	}

func _has_playable_hand_card() -> bool:
	for card in player.hand:
		if _can_play_card(player, card, "player"):
			return true
	return false

func _has_ready_attacker() -> bool:
	for unit in player.field:
		if bool(unit.get("can_attack", false)):
			return true
	return false

func _only_end_turn_remains() -> bool:
	return not _is_player_input_locked() and not _has_playable_hand_card() and not _has_ready_attacker()

func _render_build_chips() -> void:
	if build_chip_box == null or not is_instance_valid(build_chip_box):
		return
	_clear_container(build_chip_box)
	build_chip_box.visible = main._lesson_stage() >= 5
	if main._lesson_stage() < 5:
		return
	var compact = _is_compact_layout()
	var tight = _is_tight_battle_layout()
	var active_tags: Array = battle_state.get("active_build_tags", []) as Array
	var chip_data: Array[Dictionary] = _build_stat_chip_tags()
	for i in range(chip_data.size()):
		var item: Dictionary = chip_data[i]
		var tag = String(item.get("tag", ""))
		var val = int(item.get("value", 0))
		var active: bool = active_tags.has(tag)
		var combo_active := String(battle_state.get("combo_tag", "")) == tag and int(battle_state.get("combo_streak", 0)) > 0
		var base_color: Color = _build_stat_chip_color(i)
		var border_color := Color(1.0, 0.78, 0.34, 1.0) if active else base_color.lightened(0.16)
		if combo_active:
			border_color = Color(1.0, 0.96, 0.62, 1.0)
		var panel: PanelContainer = main.ui.make_surface_panel(base_color.lightened(0.2) if combo_active else (base_color.lightened(0.14) if active else base_color), border_color, 3 if combo_active else (2 if active else 1), 8, 6)
		panel.custom_minimum_size = Vector2(48 if tight else (54 if compact else 62), 38 if tight else (44 if compact else 48))
		var label_text := "%s\n%d" % [String(item.get("label", "")), val]
		if combo_active:
			label_text = "%s\n%d연계" % [String(item.get("label", "")), int(battle_state.get("combo_streak", 0))]
		var label: Label = main._make_label(label_text, 9 if tight else (10 if compact else 11), Color(1.0, 0.96, 0.82, 1.0) if active or combo_active else Color(0.92, 0.94, 0.92, 1.0))
		label.autowrap_mode = TextServer.AUTOWRAP_OFF
		panel.add_child(label)
		build_chip_box.add_child(panel)

		# Synergy tag tooltip hover integration
		var meta: Dictionary = main._build_tag_meta().get(tag, {})
		panel.mouse_filter = Control.MOUSE_FILTER_PASS
		panel.mouse_entered.connect(func():
			if panel == null or not is_instance_valid(panel):
				return
			var title_text = "%s %s 시너지 (%d/%d)" % [meta.get("icon", ""), meta.get("name", ""), val, main._build_threshold()]
			var status_str = ""
			if active:
				status_str = "[color=#5CD65C][b]활성화됨[/b][/color] (효과 적용 중)"
			else:
				status_str = "[color=#A0A5B0]○ 비활성화됨[/color] (활성화까지 %d장 부족)" % (main._build_threshold() - val)
			if combo_active:
				status_str += "\n[color=#FFE76A][b]연계 %d[/b][/color] - 같은 태그 카드를 이어 쓰면 추가 효과" % int(battle_state.get("combo_streak", 0))
			var desc_text = "%s\n\n[color=#F2C96B][b]효과:[/b][/color] %s" % [status_str, meta.get("bonus", "")]
			_show_hover_popup(panel, title_text, desc_text, base_color)
		)
		panel.mouse_exited.connect(func():
			_hide_hover_popup()
		)

func _refresh_side_info_cards() -> void:
	if enemy_hero_name_label != null and is_instance_valid(enemy_hero_name_label):
		enemy_hero_name_label.text = String(opponent.get("name", "적 영웅"))
	if enemy_hero_hp_label != null and is_instance_valid(enemy_hero_hp_label):
		enemy_hero_hp_label.text = "HP %d / %d" % [int(opponent.get("health", 0)), int(opponent.get("max_health", 0))]
	if enemy_hero_sub_label != null and is_instance_valid(enemy_hero_sub_label):
		enemy_hero_sub_label.text = "공격 %d  |  덱 %d / 버림 %d" % [_total_field_attack(opponent), (opponent.get("deck", []) as Array).size(), (opponent.get("discard_pile", []) as Array).size()]
	if player_hero_name_label != null and is_instance_valid(player_hero_name_label):
		player_hero_name_label.text = String(player.get("name", "플레이어"))
	if player_hero_hp_label != null and is_instance_valid(player_hero_hp_label):
		player_hero_hp_label.text = "HP %d / %d" % [int(player.get("health", 0)), int(player.get("max_health", 0))]
	if player_hero_sub_label != null and is_instance_valid(player_hero_sub_label):
		player_hero_sub_label.text = "공격 %d  |  손패 %d" % [_total_field_attack(player), (player.get("hand", []) as Array).size()]
	if enemy_hand_count_label != null and is_instance_valid(enemy_hand_count_label):
		if enemy_deck_count_label == null:
			enemy_hand_count_label.text = "손패 %d | 덱 %d" % [(opponent.get("hand", []) as Array).size(), (opponent.get("deck", []) as Array).size()]
		else:
			enemy_hand_count_label.text = "손패 %d" % (opponent.get("hand", []) as Array).size()
	if enemy_deck_count_label != null and is_instance_valid(enemy_deck_count_label):
		enemy_deck_count_label.text = "덱 %d | 버림 %d" % [(opponent.get("deck", []) as Array).size(), (opponent.get("discard_pile", []) as Array).size()]
	if opponent_hero_target_hp_label != null and is_instance_valid(opponent_hero_target_hp_label):
		opponent_hero_target_hp_label.text = "HP %d / %d" % [int(opponent.get("health", 0)), int(opponent.get("max_health", 0))]
	if player_hero_target_hp_label != null and is_instance_valid(player_hero_target_hp_label):
		player_hero_target_hp_label.text = "HP %d / %d" % [int(player.get("health", 0)), int(player.get("max_health", 0))]

func _refresh_status_chips() -> void:
	for key in reference_health_bars:
		var bar: ProgressBar = reference_health_bars[key]
		var side: Dictionary = opponent if key == "enemy" else player
		if is_instance_valid(bar):
			bar.max_value = int(side.get("max_health", 1))
			bar.value = int(side.get("health", 0))
	if is_instance_valid(reference_mana_label):
		reference_mana_label.text = "◆ %d/%d" % [int(player.mana), int(player.max_mana)] if is_instance_valid(landscape_view) else "마나 %d / %d  %s" % [int(player.mana), int(player.max_mana), "♦".repeat(mini(10, int(player.mana)))]
	if mana_status_label != null and is_instance_valid(mana_status_label):
		var current_mana = int(player.get("mana", 0))
		var max_mana = int(player.get("max_mana", 0))
		mana_status_label.text = "마나 %d / %d" % [current_mana, max_mana]
		if current_mana != last_player_mana:
			var delta = current_mana - last_player_mana
			_flash_label(mana_status_label, delta, Color(1.0, 0.98, 0.86, 1.0))
			last_player_mana = current_mana

	if player_deck_status_label != null and is_instance_valid(player_deck_status_label):
		var deck_size = (player.get("deck", []) as Array).size()
		var discard_size = (player.get("discard_pile", []) as Array).size()
		player_deck_status_label.text = "덱 %d | 버림 %d" % [deck_size, discard_size]
		if deck_size != last_player_deck_count or discard_size != last_player_discard_count:
			var delta = (deck_size + discard_size) - (last_player_deck_count + last_player_discard_count)
			_flash_label(player_deck_status_label, delta, Color(0.9, 0.92, 0.94, 1.0))
			last_player_deck_count = deck_size
			last_player_discard_count = discard_size

	if player_field_status_label != null and is_instance_valid(player_field_status_label):
		player_field_status_label.text = "필드 %d / %d" % [player.field.size(), MAX_FIELD]

func _init_status_trackers() -> void:
	last_player_mana = int(player.get("mana", 0))
	last_player_deck_count = (player.get("deck", []) as Array).size()
	last_player_discard_count = (player.get("discard_pile", []) as Array).size()

func _refresh_battle_dashboard() -> void:
	_refresh_side_info_cards()
	_refresh_status_chips()
	_render_build_chips()

func _player_has_available_action() -> bool:
	if _is_player_input_locked():
		return false
	if _can_use_race_power():
		return true
	for card in player.hand:
		if _can_play_card(player, card, "player"):
			return true
	for unit in player.field:
		if bool(Dictionary(unit).get("can_attack", false)):
			return true
	return false

func _build_battle_ui() -> void:
	if presentation != null: presentation.dispose()
	is_dragging_hand_card = false
	drag_candidate_index = -1
	drag_preview_card = null
	presentation = preload("res://src/ui/components/battle_presentation_session.gd").new(self)
	landscape_view = null
	reference_health_bars.clear()
	reference_mana_label = null
	var compact = _is_compact_layout()
	var tight = _is_tight_battle_layout()
	var wide_tight = _is_wide_tight_battle_layout()
	var mobile = _is_mobile_battle_layout()
	var touch_hand = _uses_touch_hand_selection()
	battle_fx_layer = BATTLE_FX_LAYER.new()
	battle_fx_layer.set_meta("compact_landscape", _is_landscape_phone())
	battle_fx_layer.set_meta("reduced_effects", _minimal_battle_fx())
	main.modal_layer.add_child(battle_fx_layer)
	root_box.add_theme_constant_override("separation", 5 if tight else 8)
	battle_detail_visible = false
	player_info = null
	player_gauge_info = null
	battle_focus_label = null
	battle_focus_panel = null
	battle_objective_label = null
	hero_attack_button = null
	race_power_button = null
	recommended_action_button = null
	battle_action_caption_label = null
	detail_toggle_button = null
	detail_panel = null
	opponent_hero_target = null
	player_hero_target = null
	opponent_hero_target_badge = null
	opponent_hero_target_badge_label = null
	opponent_hero_target_hp_label = null
	player_hero_target_hp_label = null
	enemy_hero_name_label = null
	enemy_hero_hp_label = null
	enemy_hero_sub_label = null
	player_hero_name_label = null
	player_hero_hp_label = null
	player_hero_sub_label = null
	enemy_hand_count_label = null
	enemy_deck_count_label = null
	build_chip_box = null
	mana_status_label = null
	player_deck_status_label = null
	player_field_status_label = null
	hand_render_signature = ""
	last_hand_layout_width = 0.0
	player_field_signature = ""
	opponent_field_signature = ""
	deck_render_signature = ""
	deck_count_label = null
	deck_list_label = null
	log_label = null
	hand_scroll = null
	var field_card_size := _battle_field_card_size()
	var hand_card_size := _battle_hand_card_size()
	var field_height := int(field_card_size.y + (12 if mobile else 4))
	var hand_height := int(hand_card_size.y + (18 if mobile else (26 if touch_hand else (18 if wide_tight else 42))))
	var battle_root = _make_battle_content_root(tight)

	battle_root.add_child(_make_top_status_bar(compact))
	battle_root.add_child(_make_battle_guidance_panel(compact))
	tutorial_panel = _make_battle_tutorial_panel(compact)
	battle_root.add_child(tutorial_panel)

	var top_action_panel = _make_battle_action_panel(compact)
	top_action_panel.custom_minimum_size = Vector2(0, 0)
	top_action_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_action_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	if mobile and not _is_landscape_phone():
		top_action_panel.set_meta("screen_action_dock", true)
		main.modal_layer.add_child(top_action_panel)
		top_action_panel.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
		top_action_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
		top_action_panel.offset_left = 6
		top_action_panel.offset_right = -6
		var dock_minimum := 88.0
		top_action_panel.offset_top = -dock_minimum + 4
		top_action_panel.offset_bottom = -12
		main.mobile_bottom_inset = dock_minimum
		main._apply_root_layout()
		top_action_panel.resized.connect(func():
			if is_instance_valid(top_action_panel) and top_action_panel.is_inside_tree():
				main.mobile_bottom_inset = maxf(dock_minimum, top_action_panel.size.y + 16.0)
				main._apply_root_layout()
		)
	else:
		battle_root.add_child(top_action_panel)

	var center_column = VBoxContainer.new()
	center_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center_column.mouse_filter = Control.MOUSE_FILTER_PASS
	center_column.add_theme_constant_override("separation", 5 if tight else 6)
	battle_root.add_child(center_column)

	var board_panel = _make_battle_surface(Color(0.025, 0.034, 0.045, 0.38), Color(0.16, 0.28, 0.38, 0.5), 1, 12, 6 if tight else 8)
	board_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board_panel.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	PRESENTATION.open_surface(board_panel, 2)
	center_column.add_child(board_panel)
	var board_box = VBoxContainer.new()
	board_box.add_theme_constant_override("separation", 2 if tight else 4)
	board_box.mouse_filter = Control.MOUSE_FILTER_PASS
	board_panel.add_child(board_box)

	opponent_gauge_info = main._make_label("", 12 if tight else (12 if not compact else 12), Color(0.78, 0.82, 0.9, 1.0))
	opponent_gauge_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	opponent_gauge_info.visible = false
	board_box.add_child(opponent_gauge_info)
	battle_focus_panel = _make_battle_surface(Color(0.035, 0.05, 0.07, 0.9), Color(0.28, 0.48, 0.7, 0.86), 1, 8, 4 if tight else 6)
	battle_focus_panel.custom_minimum_size = Vector2(0, 18 if wide_tight else (24 if tight else 30))
	battle_focus_panel.visible = false
	board_box.add_child(battle_focus_panel)
	battle_focus_label = main._make_label("", 11 if tight else (12 if compact else 13), Color(0.86, 0.94, 1.0, 1.0))
	battle_focus_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	battle_focus_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	battle_focus_panel.add_child(battle_focus_label)
	var enemy_row: HBoxContainer
	if wide_tight:
		enemy_row = HBoxContainer.new()
		enemy_row.add_theme_constant_override("separation", 20)
		board_box.add_child(enemy_row)
		var enemy_hero = _make_hero_target(opponent, ENEMY_HERO_ART, true, compact)
		enemy_row.add_child(enemy_hero)
	else:
		board_box.add_child(_make_hero_target(opponent, ENEMY_HERO_ART, true, compact))
	opponent_info = opponent_hero_target_hp_label
	if not tight:
		board_box.add_child(_make_board_lane_header("적 전장", "유닛 5칸", compact, true))

	opponent_field_box = HBoxContainer.new()
	opponent_field_box.alignment = BoxContainer.ALIGNMENT_CENTER
	opponent_field_box.custom_minimum_size = Vector2(0, field_height)
	opponent_field_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if mobile else Control.SIZE_EXPAND_FILL
	opponent_field_box.add_theme_constant_override("separation", 8 if tight else 10)
	if wide_tight:
		enemy_row.add_child(opponent_field_box)
	else:
		_add_field_lane(board_box, opponent_field_box, field_height, mobile)

	board_box.add_child(_make_collision_line(compact))
	if not tight:
		board_box.add_child(_make_board_lane_header("내 전장", "필드 장악과 영웅 압박", compact, false))

	player_field_box = HBoxContainer.new()
	player_field_box.alignment = BoxContainer.ALIGNMENT_CENTER
	player_field_box.custom_minimum_size = Vector2(0, field_height)
	player_field_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN if mobile else Control.SIZE_EXPAND_FILL
	player_field_box.add_theme_constant_override("separation", 8 if tight else 10)
	if wide_tight:
		var player_row := HBoxContainer.new()
		player_row.add_theme_constant_override("separation", 20)
		board_box.add_child(player_row)
		player_row.add_child(_make_hero_target(player, PLAYER_HERO_ART, false, compact))
		player_row.add_child(player_field_box)
	else:
		_add_field_lane(board_box, player_field_box, field_height, mobile)
		board_box.add_child(_make_hero_target(player, PLAYER_HERO_ART, false, compact))
	player_info = player_hero_target_hp_label

	var player_strip: BoxContainer = VBoxContainer.new() if compact else HBoxContainer.new()
	player_strip.add_theme_constant_override("separation", 4 if tight else 8)
	board_box.add_child(player_strip)
	player_strip.visible = false

	if not tight and not compact:
		var player_status_panel = _make_battle_surface(Color(0.035, 0.048, 0.062, 0.86), Color(0.18, 0.42, 0.7, 0.82), 1, 8, 6)
		player_status_panel.custom_minimum_size = Vector2(160, 40)
		player_strip.add_child(player_status_panel)
		player_info = main._make_label("HP %d/%d" % [int(player.get("health", 0)), int(player.get("max_health", 0))], 14, Color(0.78, 0.9, 1.0, 1.0))
		player_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		player_status_panel.add_child(player_info)
	elif not tight:
		var player_status_panel = _make_side_info_card("플레이어", player, PLAYER_HERO_ART, compact, false)
		player_status_panel.custom_minimum_size = Vector2(0, 92)
		player_strip.add_child(player_status_panel)

	var turn_actions: BoxContainer = HBoxContainer.new() if wide_tight else (VBoxContainer.new() if compact else HBoxContainer.new())
	turn_actions.add_theme_constant_override("separation", 4 if tight else 8)
	player_strip.add_child(turn_actions)

	var mana_chip_data: Dictionary = _make_tight_info_chip("마나 0/0", Color(0.08, 0.18, 0.32, 1.0), 82) if tight else _make_status_chip("마나 0 / 0", Color(0.08, 0.18, 0.32, 1.0), 15 if compact else 16)
	mana_status_label = mana_chip_data["label"]
	var mana_panel: PanelContainer = mana_chip_data["panel"]
	mana_panel.custom_minimum_size = Vector2(82 if tight else (94 if compact else 108), 30 if tight else (48 if compact else 56))
	turn_actions.add_child(mana_chip_data["panel"])

	var bottom_row: BoxContainer = VBoxContainer.new()
	bottom_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bottom_row.mouse_filter = Control.MOUSE_FILTER_PASS
	bottom_row.add_theme_constant_override("separation", 8 if tight else 10)
	center_column.add_child(bottom_row)

	var hand_panel: PanelContainer = main.ui.make_surface_panel(Color(0.045, 0.055, 0.072, 1.0), Color(0.18, 0.26, 0.36, 1.0), 1, 8, 8)
	hand_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	PRESENTATION.open_surface(hand_panel, 2)
	bottom_row.add_child(hand_panel)
	var hand_box_wrap: BoxContainer = VBoxContainer.new()
	hand_box_wrap.add_theme_constant_override("separation", 4 if tight else 6)
	hand_box_wrap.mouse_filter = Control.MOUSE_FILTER_PASS
	hand_panel.add_child(hand_box_wrap)
	var hand_header: BoxContainer = VBoxContainer.new() if wide_tight else HBoxContainer.new()
	if wide_tight:
		hand_header.visible = false
		hand_header.custom_minimum_size.x = 0
		hand_header.alignment = BoxContainer.ALIGNMENT_CENTER
	hand_header.add_theme_constant_override("separation", 8)
	hand_header.mouse_filter = Control.MOUSE_FILTER_PASS
	hand_box_wrap.add_child(hand_header)
	var hand_title: Label = main._make_label("내 손패", 14, Color(0.92, 0.95, 1.0, 1.0))
	hand_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	hand_title.autowrap_mode = TextServer.AUTOWRAP_OFF
	hand_header.add_child(hand_title)
	var hand_hint_text := "좌우로 밀기 · 눌러 확인 · 다시 눌러 사용" if touch_hand else "금색 카드를 누르세요"
	var hand_hint: Label = main._make_label(hand_hint_text, 10 if tight else (11 if compact else 12), Color(0.76, 0.82, 0.9, 1.0))
	hand_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if wide_tight else HORIZONTAL_ALIGNMENT_RIGHT
	hand_hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_header.add_child(hand_hint)
	hand_box = Control.new()
	hand_box.custom_minimum_size = Vector2(0, hand_height)
	hand_box.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	hand_box.mouse_filter = Control.MOUSE_FILTER_PASS
	hand_box.resized.connect(Callable(self, "_layout_hand_cards"))
	hand_scroll = ScrollContainer.new()
	hand_scroll.set_meta("allow_horizontal_scroll", true)
	hand_scroll.custom_minimum_size = Vector2(0, hand_height)
	hand_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hand_scroll.follow_focus = true
	hand_scroll.resized.connect(Callable(self, "_layout_hand_cards"))
	hand_scroll.add_child(hand_box)
	hand_box_wrap.add_child(hand_scroll)
	var dock_space := Control.new()
	dock_space.custom_minimum_size.y = 4 if mobile else 72
	battle_root.add_child(dock_space)

	if compact and not mobile:
		battle_root.add_child(_make_detail_toggle_row(compact))
	detail_panel = _make_battle_detail_panel(compact)
	battle_root.add_child(detail_panel)
	detail_overlay = PRESENTATION.make_detail_overlay(main.modal_layer, detail_panel, Callable(self, "_toggle_battle_details"))

	if _uses_board_battle_layout():
		landscape_view = LANDSCAPE_VIEW.new()
		main.modal_layer.add_child(landscape_view)
		landscape_view.setup(self, battle_root, top_action_panel)
		main.modal_layer.move_child(detail_overlay, -1)
	_initialize_battle_runtime_ui()

func _start_turn(side: Dictionary, is_player_turn: bool) -> void:
	if not is_player_turn:
		await _focus_battle_targets([{"player": false, "hero": true}])
	turn_timer.stop()
	side.max_mana = min(MAX_MANA, int(side.max_mana) + 1)
	side.mana = side.max_mana
	if is_player_turn and bool(battle_state.get("mana_crystal_bonus", false)):
		side.mana += 1
		side.max_mana += 1
		battle_state["mana_crystal_bonus"] = false
	for unit in side.field:
		unit.can_attack = true
		unit.erase("attack_wait_reason")
	_draw_cards(side, max(0, START_HAND - (side.get("hand", []) as Array).size()))
	if is_player_turn:
		undo_position = {}
		undo_used = false
		battle_momentum.reset_player_turn(battle_state)
		battle_state["draw_combo_mana_claimed"] = false
		battle_state["player_turn_count"] = int(battle_state.get("player_turn_count", 0)) + 1
		battle_state["cards_played_this_turn"] = 0
		battle_state["combo_tag"] = ""
		battle_state["combo_streak"] = 0
		main.relic_service.on_turn_start(main.current_run, battle_state, player)
		_apply_build_on_turn_start()
	else:
		_apply_boss_pattern_on_turn_start()
	_apply_delayed_status(side)
	_check_game_over()
	if game_over:
		return
	_add_log("%s 턴 시작: 마나 %d/%d" % [side.name, side.mana, side.max_mana])
	if is_player_turn:
		input_locked = false
		if Experience.is_v2(main.current_run):
			_ensure_battle_unit_ids()
			battle_state["boss_target_id"] = int(opponent.field[0].get("battle_unit_id", -1)) if not opponent.field.is_empty() else -1
	else:
		battle_state["ai_phase"] = "cards"
	_refresh_ui()
	_store_battle_snapshot()
	if is_player_turn:
		await _focus_battle_targets([{"player": true, "hero": true}])
	await _show_turn_banner("내 턴!" if is_player_turn else "적 턴!", is_player_turn)


func _apply_delayed_status(side: Dictionary) -> void:
	var old_player_health := int(player.get("health", 0))
	var curses = int(side.get("curses", 0))
	if curses > 0:
		side["health"] = int(side.get("health", 0)) - curses
		side["curses"] = 0
		_add_log("%s 저주 발동: 영웅 피해 %d" % [String(side.get("name", "대상")), curses])
	var ritual_stacks = int(side.get("ritual_stacks", 0))
	if ritual_stacks > 0:
		side["health"] = min(int(side.get("max_health", side.get("health", 0))), int(side.get("health", 0)) + ritual_stacks)
		side["ritual_stacks"] = 0
		_add_log("%s 의식 발동: 영웅 체력 %d 회복" % [String(side.get("name", "대상")), ritual_stacks])
	if side == player:
		_record_player_hero_damage(old_player_health)


func _show_turn_banner(text: String, is_player: bool) -> void:
	if _should_skip_timed_battle_fx():
		return
	if turn_overlay and is_instance_valid(turn_overlay):
		var target_color = Color(0.2, 0.5, 1.0, 0.25) if is_player else Color(0.9, 0.2, 0.2, 0.25)
		var style: StyleBoxFlat = turn_overlay.get_theme_stylebox("panel")
		var bg_tween = main.create_tween()
		bg_tween.tween_property(style, "border_color", target_color, 0.6)

	var banner = PanelContainer.new()
	var wide_tight := _is_wide_tight_battle_layout()
	banner.custom_minimum_size = Vector2(190 if wide_tight else 260, 34 if wide_tight else 54)
	var banner_style = StyleBoxFlat.new()
	banner_style.bg_color = Color(0.04, 0.06, 0.08, 0.92)
	banner_style.border_color = Color(0.52, 0.68, 0.9, 0.95) if is_player else Color(0.9, 0.36, 0.3, 0.95)
	banner_style.border_width_left = 2
	banner_style.border_width_top = 2
	banner_style.border_width_right = 2
	banner_style.border_width_bottom = 2
	banner_style.corner_radius_top_left = 10
	banner_style.corner_radius_top_right = 10
	banner_style.corner_radius_bottom_left = 10
	banner_style.corner_radius_bottom_right = 10
	banner_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	banner_style.shadow_size = 8
	banner.add_theme_stylebox_override("panel", banner_style)
	var label = Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 15 if wide_tight else 22)
	var color = Color(0.6, 0.8, 1.0) if is_player else Color(1.0, 0.5, 0.5)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0.1, 0.1, 0.1))
	label.add_theme_constant_override("outline_size", 4)
	banner.add_child(label)

	main.add_child(banner)

	var viewport_size: Vector2 = main._layout_viewport_size()
	var banner_size: Vector2 = banner.custom_minimum_size
	banner.position = Vector2((viewport_size.x - banner_size.x) / 2.0, 72.0 if wide_tight else 126.0)
	banner.pivot_offset = banner_size / 2.0
	banner.scale = Vector2(0.88, 0.88)
	banner.modulate.a = 0.0

	var session = presentation
	var tween = session._tween(banner)
	tween.tween_property(banner, "scale", Vector2(1.0, 1.0), 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(banner, "modulate:a", 1.0, 0.12)
	tween.tween_interval(1.15)
	tween.tween_property(banner, "modulate:a", 0.0, 0.16)
	tween.tween_callback(Callable(self, "_queue_free_if_valid").bind(banner))
	await session._wait(tween)
	_queue_free_if_valid(banner)


func _discard_hand(side: Dictionary) -> void:
	if side.hand.size() > 0:
		for card in side.hand:
			side.discard_pile.append(card)
		side.hand.clear()
		_add_log("%s 패 버림" % side.name)


func _first_unused_hand_slot(used_slots: Dictionary, fallback_slot: int = 0) -> int:
	for preferred_slot in HAND_SLOT_PREFERENCE:
		var slot: int = int(preferred_slot)
		if not used_slots.has(slot):
			return slot
	for slot in range(MAX_HAND_VISUAL_SLOTS):
		if not used_slots.has(slot):
			return slot
	return clampi(fallback_slot, 0, MAX_HAND_VISUAL_SLOTS - 1)


func _next_free_hand_slot(hand: Array) -> int:
	var used_slots: Dictionary = {}
	for entry in hand:
		var card: Dictionary = entry
		var slot: int = int(card.get("_hand_slot", -1))
		if slot >= 0 and slot < MAX_HAND_VISUAL_SLOTS and not used_slots.has(slot):
			used_slots[slot] = true
	return _first_unused_hand_slot(used_slots, hand.size())


func _ensure_hand_visual_slots() -> void:
	if player.is_empty() or not player.has("hand"):
		return
	var used_slots: Dictionary = {}
	var pending_indices: Array[int] = []
	for i in range(player.hand.size()):
		var card: Dictionary = player.hand[i]
		var slot: int = int(card.get("_hand_slot", -1))
		if slot < 0 or slot >= MAX_HAND_VISUAL_SLOTS or used_slots.has(slot):
			pending_indices.append(i)
			continue
		used_slots[slot] = true

	for index in pending_indices:
		var card: Dictionary = player.hand[index]
		var slot: int = _first_unused_hand_slot(used_slots, index)
		card["_hand_slot"] = slot
		player.hand[index] = card
		used_slots[slot] = true


func _draw_cards(side: Dictionary, count: int) -> void:
	for i in range(count):
		if side.deck.is_empty():
			if not side.discard_pile.is_empty():
				side.deck = side.discard_pile.duplicate()
				side.discard_pile.clear()
				side.deck.shuffle()
				_add_log("%s 덱 재정렬" % side.name)
			else:
				side.health -= 1
				_add_log("%s 덱 고갈: 피해 1" % side.name)
				continue

		if side.hand.size() < 10:
			var drawn = side.deck.pop_back()
			if side == player:
				_record_strategy_metric("draws")
				drawn["_is_new"] = true
				drawn["_hand_slot"] = _next_free_hand_slot(side.hand)
			side.hand.append(drawn)
		else:
			var burned_card = side.deck.pop_back()
			side.discard_pile.append(burned_card)
			_add_log("패가 가득 차서 카드가 버려짐: %s" % burned_card.get("name", ""))
	if side == player:
		_sort_hand_cards(false)


func _on_hand_card_gui_input(event: InputEvent, card_index: int) -> void:
	# Mobile swipes belong to scrolling; taps retain preview / confirm behavior.
	if _uses_touch_hand_selection():
		return
	if input_locked or game_over or current_player != "player":
		return
	if card_index < 0 or card_index >= player.hand.size():
		return
	
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				drag_candidate_index = card_index
				drag_start_mouse_pos = mb.global_position
			else:
				if is_dragging_hand_card:
					_finish_hand_card_drag(mb.global_position, card_index)
				drag_candidate_index = -1
	elif event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			drag_candidate_index = card_index
			drag_start_mouse_pos = st.position
		else:
			if is_dragging_hand_card:
				_finish_hand_card_drag(st.position, card_index)
			drag_candidate_index = -1
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if drag_candidate_index == card_index and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) != 0:
			var dist := drag_start_mouse_pos.distance_to(mm.global_position)
			if not is_dragging_hand_card and dist > 14.0:
				_start_hand_card_drag(card_index, mm.global_position)
			elif is_dragging_hand_card:
				_update_hand_card_drag(mm.global_position, card_index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		if drag_candidate_index == card_index:
			var dist := drag_start_mouse_pos.distance_to(sd.position)
			if not is_dragging_hand_card and dist > 14.0:
				_start_hand_card_drag(card_index, sd.position)
			elif is_dragging_hand_card:
				_update_hand_card_drag(sd.position, card_index)

func _start_hand_card_drag(card_index: int, current_pos: Vector2) -> void:
	if is_dragging_hand_card:
		return
	is_dragging_hand_card = true
	_hide_hover_popup()
	var card: Dictionary = player.hand[card_index]
	var hand_slot := int(card.get("_hand_slot", card_index))
	var source_control := _hand_card_control(hand_slot)
	
	if source_control != null and is_instance_valid(source_control):
		source_control.modulate.a = 0.3
	
	if drag_preview_card != null and is_instance_valid(drag_preview_card):
		drag_preview_card.queue_free()
		drag_preview_card = null
		
	var cost: int = main.relic_service.modify_card_cost(main.current_run, battle_state, card, "player")
	var visual_size := _battle_hand_card_size() * 0.85
	drag_preview_card = _make_card_action_visual(card, cost, visual_size)
	drag_preview_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drag_preview_card.z_index = 300
	if battle_fx_layer != null and is_instance_valid(battle_fx_layer):
		battle_fx_layer.add_child(drag_preview_card)
	
	_play_sfx("hover")
	_update_hand_card_drag(current_pos, card_index)

func _update_hand_card_drag(current_pos: Vector2, card_index: int) -> void:
	if not is_dragging_hand_card or card_index < 0 or card_index >= player.hand.size():
		return
	var card: Dictionary = player.hand[card_index]
	var hand_slot := int(card.get("_hand_slot", card_index))
	var source_control := _hand_card_control(hand_slot)
	var start_pos := current_pos
	if source_control != null and is_instance_valid(source_control):
		start_pos = source_control.get_global_transform_with_canvas() * (source_control.size * 0.5)
	
	var visual_size := _battle_hand_card_size() * 0.85
	if drag_preview_card != null and is_instance_valid(drag_preview_card):
		drag_preview_card.position = battle_fx_layer.get_global_transform_with_canvas().affine_inverse() * current_pos - visual_size * 0.5
	
	var target_node := _card_action_target(card, true)
	var target_pos := current_pos
	if target_node != null and is_instance_valid(target_node):
		target_pos = target_node.get_global_transform_with_canvas() * (target_node.size * 0.5)
	
	if _requires_ally_target(card):
		# Do not point at an arbitrary ally while the pointer is between targets.
		target_pos = current_pos
		for i in range(player.field.size()):
			var ally_slot := _field_slot_for(player, i)
			if ally_slot != null and ally_slot.get_global_rect().has_point(current_pos):
				target_pos = ally_slot.get_global_rect().get_center()
				break
	var is_valid_drop := _can_drop_hand_card(current_pos, card)
	var accent := _card_accent_color(card)
	
	if battle_fx_layer != null and is_instance_valid(battle_fx_layer):
		if battle_fx_layer.has_method("show_drag_target_line"):
			var to_layer := battle_fx_layer.get_global_transform_with_canvas().affine_inverse()
			battle_fx_layer.show_drag_target_line(to_layer * start_pos, to_layer * (target_pos if is_valid_drop else current_pos), accent, is_valid_drop)

func _finish_hand_card_drag(release_pos: Vector2, card_index: int) -> void:
	if not is_dragging_hand_card or card_index < 0 or card_index >= player.hand.size():
		return
	is_dragging_hand_card = false
	drag_candidate_index = -1
	
	var card: Dictionary = player.hand[card_index]
	var hand_slot := int(card.get("_hand_slot", card_index))
	var source_control := _hand_card_control(hand_slot)
	if source_control != null and is_instance_valid(source_control):
		source_control.modulate.a = 1.0
		
	if drag_preview_card != null and is_instance_valid(drag_preview_card):
		drag_preview_card.queue_free()
		drag_preview_card = null
		
	if battle_fx_layer != null and is_instance_valid(battle_fx_layer):
		if battle_fx_layer.has_method("clear_drag_target_line"):
			battle_fx_layer.clear_drag_target_line()
			
	if not _can_drop_hand_card(release_pos, card):
		return
	var target_id := -1
	if _requires_ally_target(card):
		_ensure_battle_unit_ids()
		for i in range(player.field.size()):
			var slot := _field_slot_for(player, i)
			if is_instance_valid(slot) and slot.get_global_rect().has_point(release_pos):
				target_id = int(player.field[i].battle_unit_id)
				break
	landscape_view.show_card(card_index, target_id)

func _can_drop_hand_card(point: Vector2, card: Dictionary) -> bool:
	return is_instance_valid(landscape_view) and is_instance_valid(landscape_view.board_scroll) \
		and landscape_view.board_scroll.get_global_rect().has_point(point) \
		and not _is_player_input_locked() and _can_play_card(player, card, "player")

func _work_on_hand_card_pressed(index: int, target_unit_id: int = -1, confirmed: bool = false) -> void:
	is_dragging_hand_card = false
	drag_candidate_index = -1
	if drag_preview_card != null and is_instance_valid(drag_preview_card):
		drag_preview_card.queue_free()
		drag_preview_card = null
	if battle_fx_layer != null and is_instance_valid(battle_fx_layer):
		if battle_fx_layer.has_method("clear_drag_target_line"):
			battle_fx_layer.clear_drag_target_line()
	if input_locked or game_over or current_player != "player":
		return
	if index < 0 or index >= player.hand.size():
		return
	var card: Dictionary = player.hand[index]
	var hand_slot := int(card.get("_hand_slot", index))
	if target_unit_id < 0 and not confirmed and not _is_landscape_phone() and _uses_touch_hand_selection() and selected_hand_slot != hand_slot:
		selected_hand_slot = hand_slot
		_render_hand()
		hand_render_signature = _hand_signature()
		_play_sfx("hover")
		return
	var cost: int = main.relic_service.modify_card_cost(main.current_run, battle_state, card, "player")
	if not _can_play_card(player, card, "player"):
		if cost > int(player.mana):
			_add_log("마나가 부족합니다.")
		elif String(card.get("type", "")) == "unit":
			_add_log("필드가 가득 찼습니다.")
		else:
			_add_log("장착할 아군 유닛이 없습니다.")
		return
	if _requires_ally_target(card):
		if target_unit_id < 0:
			_begin_ally_selection({"kind": "card", "hand_slot": hand_slot, "card_id": String(card.id)})
			return
		if _ally_index_by_id(target_unit_id) < 0:
			return
	_capture_undo_position()
	pending_action.clear()
	player_field_signature = ""
	selected_hand_slot = -1
	_clear_card_board_preview()
	_hide_hover_popup()
	var card_type := String(card.get("type", ""))
	var old_field_size: int = player.field.size()
	var source := _hand_card_control(hand_slot)
	var target := _field_slot_for(player, _ally_index_by_id(target_unit_id)) if target_unit_id >= 0 else _card_action_target(card, true)
	var accent := _card_accent_color(card)
	var flying_card: Control = null
	var sacrifice_impact := target_unit_id >= 0 and _card_has_impact_feedback(card)
	var gesture: int = presentation.interaction_generation
	input_locked = true
	_refresh_ui()
	await _focus_card_action(card, true, target_unit_id)
	source = _hand_card_control(hand_slot)
	target = _field_slot_for(player, _ally_index_by_id(target_unit_id)) if target_unit_id >= 0 else _card_action_target(card, true)
	if not _minimal_battle_fx() and not _should_skip_timed_battle_fx() and battle_fx_layer != null and is_instance_valid(battle_fx_layer) and source != null and target != null:
		var flight_visual := _make_card_action_visual(card, cost, source.size)
		source.modulate = Color(source.modulate.r, source.modulate.g, source.modulate.b, 0.14)
		_play_sfx("play")
		flying_card = await battle_fx_layer.fly_card(
			flight_visual,
			source,
			target,
			card_type,
			accent,
			not _is_battle_cutscene_enabled()
		)
	if sacrifice_impact:
		# Finish the visual at the sacrifice, then show the enemy hit in its lane.
		if is_instance_valid(flying_card) and is_instance_valid(battle_fx_layer):
			await battle_fx_layer.finish_card(flying_card, card_type, accent, not _is_battle_cutscene_enabled())
			flying_card = null
		await _focus_battle_targets([_focus_unit(opponent, 0)])
	player.mana -= cost
	player.hand.remove_at(index)
	var own_impact: bool = _card_has_impact_feedback(card)
	if not own_impact:
		_play_sfx(_card_play_sfx(card))
	_add_log("%s 사용" % String(card.get("name", "카드")))
	if card_type != "unit" and not _card_exhausts_after_play(card):
		player.discard_pile.append(card)
	main.relic_service.consume_card_discount(battle_state)
	battle_state["cards_played_this_turn"] = int(battle_state.get("cards_played_this_turn", 0)) + 1
	var old_p_hp = int(player.health)
	var old_o_hp = int(opponent.health)
	var had_vanguard := _enemy_vanguard_blocks_hero()
	main.battle_effects.play_card(player, opponent, card, _battle_effect_context("player", target_unit_id))
	if Experience.first_battle(main.current_run):
		var intro_cards: Array = main.current_run.get("intro_cards_played", [])
		intro_cards.append(_base_card_id(String(card.get("id", ""))))
		main.current_run["intro_cards_played"] = intro_cards
		if _base_card_id(String(card.get("id", ""))) == "gale_shot" and int(battle_state.get("cards_played_this_turn", 0)) >= 3:
			main.current_run["intro_gale_success"] = true
	if had_vanguard and not _enemy_vanguard_blocks_hero():
		_record_first_play_action("vanguard_defeated")
	main.relic_service.on_card_played(main.current_run, battle_state, player)
	if card_type == "equipment":
		_record_strategy_metric("equipment")
		_record_lesson_action("equipped")
	if _base_card_id(String(card.get("id", ""))) == "corpse_explosion" or (card.get("effects", []) as Array).any(func(effect): return effect.op == "sacrifice"):
		_record_strategy_metric("sacrifices")
	_resolve_card_combo(card)
	var summoned_index = -1
	if card_type == "unit" and player.field.size() > old_field_size:
		summoned_index = player.field.size() - 1
		_record_first_play_action("summoned")
	_update_intro_payoff()
	var growth: Dictionary = main._build_delta_summary(card)
	if bool(growth.get("will_activate", false)):
		_add_log("핵심 시너지 점화: %s" % String(growth.get("headline", "")))
	_refresh_ui()
	if hand_box != null and is_instance_valid(hand_box) and not bool(main.get_meta("disable_battle_ui_rerender", false)):
		_render_hand()
		hand_render_signature = _hand_signature()
	if not _should_skip_timed_battle_fx():
		await main.get_tree().process_frame
	_play_card_resolution_feedback(card, card_type, summoned_index, old_p_hp, old_o_hp, target_unit_id)
	if flying_card != null and is_instance_valid(flying_card) and battle_fx_layer != null and is_instance_valid(battle_fx_layer):
		await battle_fx_layer.finish_card(flying_card, card_type, accent, not _is_battle_cutscene_enabled())
	_apply_damage_juice(old_p_hp, old_o_hp)
	input_locked = false
	_check_game_over()
	_refresh_ui()
	_store_battle_snapshot()
	_check_no_actions_loss()
	if sacrifice_impact:
		presentation.return_to_allies(gesture)


func _hand_card_control(hand_slot: int) -> Control:
	if hand_box == null or not is_instance_valid(hand_box):
		return null
	for child in hand_box.get_children():
		var control := child as Control
		if control != null and int(control.get_meta("hand_slot", -1)) == hand_slot:
			return control
	return null


func _card_action_target(card: Dictionary, player_card: bool) -> Control:
	var owner_side: Dictionary = player if player_card else opponent
	var owner_hero := _hero_target_for_player(player_card)
	var enemy_hero := _hero_target_for_player(not player_card)
	var card_type := String(card.get("type", ""))
	if card_type == "unit":
		var summon_slot := _card_action_field_slot(player_card, owner_side.field.size())
		return summon_slot if summon_slot != null else owner_hero
	if card_type == "equipment":
		var equipment_target := _card_action_field_slot(player_card, 0)
		return equipment_target if equipment_target != null else owner_hero

	for effect in card.get("effects", []):
		var op := String(effect.get("op", ""))
		if op in ["front_damage", "all_damage", "combo_damage", "low_damage", "weaken"]:
			var enemy_target := _card_action_field_slot(not player_card, 0)
			return enemy_target if enemy_target != null else enemy_hero
		if op in ["hero_damage", "curse"]: return enemy_hero
		if op in ["front_buff", "all_buff", "target_buff"]:
			var ally_target := _card_action_field_slot(player_card, 0)
			return ally_target if ally_target != null else owner_hero
		if op == "tokens":
			var token_slot := _card_action_field_slot(player_card, owner_side.field.size())
			return token_slot if token_slot != null else owner_hero

	var card_id := _base_card_id(String(card.get("id", "")))
	if card_id == "call_of_dead":
		var token_slot := _card_action_field_slot(player_card, owner_side.field.size())
		return token_slot if token_slot != null else owner_hero
	if card_id in ["battlecry", "captain_order", "royal_support", "nature_blessing"]:
		var ally_target := _card_action_field_slot(player_card, 0)
		return ally_target if ally_target != null else owner_hero
	if card_id in ["small_flame", "fireball", "gale_shot", "vampiric_strike", "funeral_fog", "corpse_explosion", "plague_spread"]:
		var enemy_target := _card_action_field_slot(not player_card, 0)
		return enemy_target if enemy_target != null else enemy_hero
	if card_id in ["death_mark", "soul_shackle"]:
		return enemy_hero
	return owner_hero


func _card_action_field_slot(player_side: bool, index: int) -> Control:
	var slots: Array[Control] = player_field_slots if player_side else opponent_field_slots
	if index < 0 or index >= slots.size():
		return null
	var slot: Control = slots[index]
	return slot if slot != null and is_instance_valid(slot) else null


func _make_card_action_visual(card: Dictionary, cost: int, requested_size: Vector2) -> PanelContainer:
	var frame_size := requested_size
	if frame_size.x < 80.0 or frame_size.y < 100.0:
		frame_size = _battle_hand_card_size()
	var visual := PanelContainer.new()
	visual.custom_minimum_size = frame_size
	visual.size = frame_size
	visual.clip_contents = true
	visual.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.add_theme_stylebox_override("panel", main.ui.make_race_card_style(card, Color(0.045, 0.055, 0.07, 1.0), 4, 6, 0.24))
	main.ui.decorate_card_frame(visual, card)

	var box := VBoxContainer.new()
	box.custom_minimum_size = frame_size - Vector2(12, 12)
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	visual.add_child(box)
	box.add_child(main.ui.make_card_header(main, card, "hand", true, true, cost))
	var art_height := maxf(54.0, frame_size.y - 78.0)
	box.add_child(main.ui.make_card_art(main, card, Vector2(maxf(64.0, frame_size.x - 16.0), art_height)))
	var result_label: Label = main._make_label(_card_result_preview(card), 11 if frame_size.x < 170.0 else 12, Color(1.0, 0.94, 0.76, 1.0))
	result_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	result_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	result_label.clip_text = true
	result_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	result_label.add_theme_color_override("font_outline_color", Color(0.01, 0.01, 0.015, 1.0))
	result_label.add_theme_constant_override("outline_size", 3)
	box.add_child(result_label)
	visual.size = frame_size
	return visual


func _battle_effect_context(owner_key: String = "player", target_unit_id: int = -1) -> Dictionary:
	var context := {
		"owner_key": owner_key,
		"draw_cards": Callable(self, "_draw_cards"),
		"log": Callable(self, "_add_log"),
		"cleanup_dead_units": Callable(self, "_cleanup_dead_units"),
		"calculate_damage": Callable(self, "_calculate_damage"),
		"frontier_impact": Callable(self, "_frontier_impact"),
		"resolve_breakthrough": Callable(self, "_resolve_breakthrough_damage"),
		"on_unit_summoned": Callable(self, "_apply_build_on_unit_summoned"),
		"relic_trigger": Callable(self, "_on_relic_trigger"),
		"relic_service": main.relic_service,
		"run_data": main.current_run if owner_key == "player" else {},
		"max_health": int(player.get("max_health", 50)) if owner_key == "player" else int(opponent.get("max_health", 20)),
		"cards_played_this_turn": int(battle_state.get("cards_played_this_turn", 0)),
	}

	if target_unit_id >= 0:
		context["target_unit_id"] = target_unit_id
	return context

func _sfx_race_key(card_or_unit: Dictionary) -> String:
	match String(card_or_unit.get("race", "")).to_lower():
		"인간", "human":
			return "human"
		"엘프", "elf":
			return "elf"
		"언데드", "undead":
			return "undead"
	return "common"


func _primary_build_sfx_tag(card: Dictionary) -> String:
	var tags: Array = main._card_build_tags(card)
	for tag in ["fire", "draw", "death", "buff", "summon", "low_hp"]:
		if tags.has(tag):
			return tag
	return "common"


func _card_has_impact_feedback(card: Dictionary) -> bool:
	if String(card.get("type", "")) != "spell": return false
	if String(card.get("id", "")).trim_suffix("_plus") in ["small_flame", "fireball", "gale_shot", "vampiric_strike", "funeral_fog", "plague_spread", "corpse_explosion"]: return true
	return (card.get("effects", []) as Array).any(func(effect): return effect.op in ["front_damage", "all_damage", "hero_damage", "combo_damage", "low_damage"])

func _card_play_sfx(card: Dictionary) -> String:
	var card_type := String(card.get("type", ""))
	var race_key := _sfx_race_key(card)
	match card_type:
		"unit":
			return "summon_%s" % race_key
		"equipment":
			return "equipment_%s" % race_key
	return "spell_%s" % _primary_build_sfx_tag(card)


func _card_exhausts_after_play(card: Dictionary) -> bool:
	if String(card.get("type", "")) != "spell":
		return false
	var preview := _card_result_preview(card)
	var is_pure_self_setup := preview.contains("의식") and not preview.contains("드로우") and not preview.contains("피해") and not preview.contains("회복") and not preview.contains("소환") and not preview.contains("강화")
	return is_pure_self_setup


func _calculate_damage(card_or_unit: Dictionary, is_spell: bool, owner_state: Dictionary, base_damage: int, cards_played_count: int = -1) -> int:
	var resolved_count: int = int(battle_state.get("cards_played_this_turn", 0)) if cards_played_count < 0 else cards_played_count
	var damage: int = base_damage + (main.relic_service.damage_bonus(main.current_run, card_or_unit, is_spell, owner_state) if owner_state == player else 0) + _build_damage_bonus(card_or_unit, is_spell, owner_state)
	if owner_state == player and is_spell and String(card_or_unit.get("attr", "")) == "화염":
		var relic_ids: Array = main.current_run.get("relic_ids", [])
		if relic_ids.has("burning_heart") and resolved_count >= 2:
			damage += 1
	return damage


func _resolve_breakthrough_damage(
	owner_state: Dictionary,
	enemy_state: Dictionary,
	damage: int,
	target_health: int,
	target_index: int = 0
) -> Dictionary:
	var result: Dictionary = battle_momentum.resolve(
		owner_state,
		enemy_state,
		damage,
		target_health,
		battle_state,
		owner_state == player
	)
	if not bool(result.get("lethal", false)):
		return result

	var overflow := int(result.get("overflow", 0))
	var mana_gain := int(result.get("mana_gain", 0))
	if overflow > 0:
		_add_log("돌파: 적 유닛 처치 후 영웅 피해 %d" % overflow)
		_show_damage_number(_hero_target_for_player(false), overflow)
		_play_attack_impact_fx(_field_slot_for(opponent, target_index), _hero_target_for_player(false), overflow, false)
		_play_effect_hit_feedback(_hero_target_for_player(false), "돌파 %d!" % overflow, Color(1.0, 0.48, 0.18, 1.0))
	if mana_gain > 0:
		_add_log("기세: 이번 턴 첫 처치로 마나 +1")
		_play_effect_hit_feedback(_hero_target_for_player(true), "기세 · 마나 +1", Color(0.38, 0.86, 1.0, 1.0))
	if overflow > 0 or mana_gain > 0:
		_play_sfx("impact_heavy" if overflow >= 2 else "combo")
		if overflow >= 2:
			_shake_screen(10.0, 0.2)
	return result


func _play_card_resolution_feedback(card: Dictionary, card_type: String, summoned_index: int, old_player_hp: int, old_opponent_hp: int, target_unit_id: int = -1) -> void:
	if _should_skip_timed_battle_fx():
		return
	var growth: Dictionary = main._build_delta_summary(card)
	if card_type == "unit" and summoned_index >= 0:
		_play_slot_pop_feedback(_field_slot_for(player, summoned_index), "소환", Color(0.34, 0.82, 1.0, 1.0))
		if bool(growth.get("will_activate", false)):
			_play_effect_hit_feedback(_field_slot_for(player, summoned_index), "빌드 활성", Color(0.42, 1.0, 0.62, 1.0))
		return
	if card_type == "equipment":
		var target_index := _ally_index_by_id(target_unit_id) if target_unit_id >= 0 else 0
		var equipped_target := _field_slot_for(player, target_index)
		_play_slot_pop_feedback(equipped_target, "강화", Color(1.0, 0.78, 0.24, 1.0))
		if bool(growth.get("will_activate", false)):
			_play_effect_hit_feedback(equipped_target, "시너지 점화", Color(0.42, 1.0, 0.62, 1.0))
		return
	var opponent_hp_loss = old_opponent_hp - int(opponent.get("health", old_opponent_hp))
	var player_hp_gain = int(player.get("health", old_player_hp)) - old_player_hp
	if opponent_hp_loss > 0:
		var hit_text = "강타 %d" % opponent_hp_loss if opponent_hp_loss >= 4 else "피해 %d" % opponent_hp_loss
		_play_effect_hit_feedback(_hero_target_for_player(false), hit_text, Color(1.0, 0.32, 0.24, 1.0))
		if bool(growth.get("will_activate", false)):
			_play_effect_hit_feedback(_hero_target_for_player(false), "빌드 활성", Color(0.42, 1.0, 0.62, 1.0))
	elif player_hp_gain > 0:
		# _apply_damage_juice displays the actual heal amount once.
		return
	elif _is_build_active("low_hp") and int(player.get("health", 0)) <= int(player.get("max_health", 0)) / 2:
		_play_effect_hit_feedback(_hero_target_for_player(true), "위험 반격 활성", Color(1.0, 0.36, 0.38, 1.0))
	elif not opponent.field.is_empty():
		_play_effect_hit_feedback(_field_slot_for(opponent, 0), _card_result_preview(card), Color(0.78, 0.9, 1.0, 1.0))
	else:
		_play_effect_hit_feedback(_hero_target_for_player(false), _card_result_preview(card), Color(0.78, 0.9, 1.0, 1.0))

func _play_slot_pop_feedback(target: Control, text: String, color: Color) -> void:
	if target == null or not is_instance_valid(target):
		return
	target.pivot_offset = target.size * 0.5
	var original_scale = target.scale
	var original_modulate = target.modulate
	target.scale = original_scale * 0.72
	target.modulate = Color(color.r, color.g, color.b, 0.88)
	_show_slot_overlay_text(target, text, color)
	_spawn_target_glow(target, color, 0.48)
	var tween = target.create_tween()
	tween.tween_property(target, "scale", original_scale * 1.08 if _is_landscape_phone() else original_scale * 1.2, 0.08 if _is_landscape_phone() else 0.11).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(target, "modulate", original_modulate, 0.08 if _is_landscape_phone() else 0.22)
	tween.tween_property(target, "scale", original_scale, 0.1 if _is_landscape_phone() else 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	_shake_target(target, 7.0)

func _play_effect_hit_feedback(target: Control, text: String, color: Color) -> void:
	if target == null or not is_instance_valid(target):
		return
	_show_outcome_text(target, text, color)
	_spawn_target_glow(target, color, 0.28)
	_flash_target(target, color, 0.24)

func _apply_equipment_attack_triggers(attacker: Dictionary, attacker_side: Dictionary, defender_side: Dictionary) -> void:
	var result: Dictionary = main.battle_effects.on_unit_attacked(attacker, attacker_side, defender_side, _battle_effect_context("player" if attacker_side == player else "opponent"))
	var hero_damage := int(result.get("hero_damage", 0))
	var draw_amount := int(result.get("draw", 0))
	var heal_amount := int(result.get("heal", 0))
	if hero_damage <= 0 and draw_amount <= 0 and heal_amount <= 0:
		return
	_play_sfx("combo")
	if hero_damage > 0:
		_play_effect_hit_feedback(_hero_target_for_player(defender_side == player), "잿불 %d" % hero_damage, Color(1.0, 0.42, 0.2, 1.0))
	if draw_amount > 0:
		_play_effect_hit_feedback(_hero_target_for_player(attacker_side == player), "드로우 +%d" % draw_amount, Color(0.42, 0.76, 1.0, 1.0))
	if heal_amount > 0:
		_play_effect_hit_feedback(_hero_target_for_player(attacker_side == player), "흡혈 +%d" % heal_amount, Color(0.42, 1.0, 0.62, 1.0))

func _base_card_id(card_id: String) -> String:
	return card_id.trim_suffix("_plus") if card_id.ends_with("_plus") else card_id

func _selected_player_attacker() -> Dictionary:
	if selected_attacker < 0 or selected_attacker >= player.field.size():
		return {}
	return player.field[selected_attacker]

func _show_target_connection(target: Control, ally: bool) -> void:
	if _is_player_input_locked() or battle_fx_layer == null or not is_instance_valid(battle_fx_layer):
		return
	var source: Control = null
	if ally and not pending_action.is_empty():
		source = _hand_card_control(int(pending_action.get("hand_slot", -1)))
		if source == null:
			source = player_hero_target
	elif not ally and selected_attacker != -1 and pending_action.is_empty():
		source = _field_slot_for(player, selected_attacker)
	if source == null or not is_instance_valid(source):
		return
	battle_fx_layer.show_drag_target_line(source.get_global_rect().get_center(), target.get_global_rect().get_center(), Color(0.3, 1.0, 0.65) if ally else Color(1.0, 0.45, 0.3), true)

func _action_preview_context() -> Dictionary:
	# Rebuild for every forecast so restored/replaced sides cannot become stale.
	return {
		"player": player,
		"opponent": opponent,
		"battle_state": battle_state,
		"run_data": main.current_run,
		"momentum": battle_momentum,
		"relic_service": main.relic_service,
		"calculate_damage": Callable(self, "_calculate_damage"),
		"card_effect_summary": Callable(main, "_card_effect_summary"),
	}

func _predict_unit_attack(attacker: Dictionary, defender: Dictionary, attacker_side: Dictionary, defender_side: Dictionary) -> Dictionary:
	return ActionPreview.predict_unit_attack(attacker, defender, attacker_side, defender_side, _action_preview_context())

func _predict_hero_attack_damage(attacker: Dictionary, attacker_side: Dictionary, target_is_player: bool) -> int:
	return ActionPreview.predict_hero_attack_damage(attacker, attacker_side, target_is_player, _action_preview_context())

func _attack_prediction_text(prediction: Dictionary) -> String:
	return ActionPreview.attack_prediction_text(prediction)

func _frontline_damage_prediction_text(damage: int) -> String:
	return ActionPreview.frontline_damage_prediction_text(damage, _action_preview_context())

func _card_heal_preview(card: Dictionary) -> int:
	return ActionPreview.card_heal_preview(card)

func _direct_damage_preview(card: Dictionary) -> int:
	return ActionPreview.direct_damage_preview(card, _action_preview_context())

func _card_result_preview(card: Dictionary) -> String:
	return ActionPreview.card_result_preview(card, _action_preview_context())

func _recommended_hand_index() -> int:
	if _is_player_input_locked():
		return -1
	var best_index = -1
	var best_score = -1
	var needs_heal = int(player.get("health", 0)) <= int(ceil(float(player.get("max_health", 1)) * 0.45))
	var front_enemy_health = 0
	if not opponent.field.is_empty():
		front_enemy_health = int(Dictionary(opponent.field[0]).get("health", 0))
	var build_scores: Dictionary = main._current_build_scores()
	for i in range(player.hand.size()):
		var card: Dictionary = player.hand[i]
		if not _can_play_card(player, card, "player"):
			continue
		var score = 10
		var card_type = String(card.get("type", ""))
		var heal = _card_heal_preview(card)
		var damage = _direct_damage_preview(card)
		if needs_heal and heal > 0:
			score = 130
		elif front_enemy_health > 0 and damage >= front_enemy_health:
			score = 120
		elif card_type == "unit":
			score = 100
		elif damage > 0:
			score = 80
		elif heal > 0:
			score = 60
		elif card_type == "equipment":
			score = 55
		for tag in main._card_build_tags(card):
			var current_score := int(build_scores.get(tag, 0))
			if current_score >= main._build_threshold():
				score += 28
			elif current_score + 1 >= main._build_threshold():
				score += 42
			elif current_score >= main._build_threshold() - 2:
				score += 18
		var combo_tag := String(battle_state.get("combo_tag", ""))
		if not combo_tag.is_empty() and main._card_build_tags(card).has(combo_tag):
			score += 34
		if score > best_score:
			best_score = score
			best_index = i
	return best_index

func _recommended_hand_card() -> Dictionary:
	var index = _recommended_hand_index()
	if index < 0 or index >= player.hand.size():
		return {}
	return player.hand[index]


func _unit_attack_status(unit: Dictionary, index: int = -1) -> Dictionary:
	if current_player != "player":
		return {"label":"상대 턴", "reason":"상대 턴입니다"}
	if bool(unit.get("can_attack", false)):
		return {"label":"선택됨" if index >= 0 and selected_attacker == index else "공격 가능", "reason":"아군 선택 후 상대를 누르면 공격합니다"}
	match String(unit.get("attack_wait_reason", "")):
		"summoned": return {"label":"소환 대기", "reason":"소환한 유닛은 다음 턴에 공격합니다"}
		"spent": return {"label":"공격 완료", "reason":"이번 턴 공격을 마쳤습니다"}
	return {"label":"공격 불가", "reason":"이번 턴 공격 불가"}

func _unit_attack_preview_text(unit: Dictionary, prediction: Dictionary) -> String:
	var result := "적 체력 %d→%d / 내 체력 %d→%d" % [int(unit.health), int(prediction.defender_health), int(_selected_player_attacker().get("health", 0)), int(prediction.attacker_health)]
	if int(prediction.attacker_health) <= 0: result += " · 내 유닛 사망"
	if int(prediction.defender_health) <= 0: result += " · 적 처치 · 위협 제거"
	result += "\n" + _attack_prediction_text(prediction)
	if int(prediction.get("counter", 0)) == 0: result += " · 반격 없음"
	if int(prediction.get("overflow", 0)) > 0:
		result += " · 적 영웅 체력 %d→%d" % [opponent.health, maxi(0, int(opponent.health) - int(prediction.overflow))]
	return result

func _show_interaction_hint(message: String, target: Control = null) -> void:
	interaction_hint = message
	interaction_hint_until = Time.get_ticks_msec() + 2600
	_add_log(message)
	if is_instance_valid(target):
		_play_effect_hit_feedback(target, message, Color(1.0, 0.65, 0.3))
	_refresh_ui()
	var ticket := interaction_hint_until
	var battle_reference: WeakRef = weakref(self)
	main.get_tree().create_timer(2.6).timeout.connect(func():
		var battle = battle_reference.get_ref()
		if battle != null:
			battle._expire_interaction_hint(ticket)
	)

func _expire_interaction_hint(ticket: int) -> void:
	if is_instance_valid(main) and main.active_screen == "battle" and not leaving_battle and interaction_hint_until == ticket:
		interaction_hint_until = 0
		_refresh_ui()

func _request_attacker_selection() -> void:
	_show_interaction_hint("공격할 아군을 먼저 선택하세요" if not _ready_player_attacker_indexes().is_empty() else "공격 가능한 아군이 없습니다 · 카드 사용 또는 턴 종료")
	for index in _ready_player_attacker_indexes():
		_spawn_target_glow(_field_slot_for(player, index), Color(0.3, 1.0, 0.65), 0.7)
	await _focus_battle_targets([{"player":true, "hero":true}])

func _on_player_unit_pressed(index: int) -> void:
	if not pending_action.is_empty():
		if index >= 0 and index < player.field.size():
			await _confirm_ally_target(int(player.field[index].get("battle_unit_id", -1)))
		return
	if input_locked or game_over or current_player != "player":
		return
	if index < 0 or index >= player.field.size():
		return
	if not bool(player.field[index].can_attack):
		_show_interaction_hint(_unit_attack_status(player.field[index], index).reason, _field_slot_for(player, index))
		return
	interaction_hint_until = 0
	if selected_attacker == index:
		selected_attacker = -1
		_refresh_ui()
		_store_battle_snapshot()
		return
	selected_hand_slot = -1
	_clear_card_board_preview()
	selected_attacker = index
	_add_log("%s 선택: 적 카드 또는 적 영웅을 클릭하세요." % player.field[index].name)
	_refresh_ui()
	_show_direct_attack_target_hint()
	_store_battle_snapshot()
	# Only reveal the legal destination; selecting does not execute an attack.
	var target := _focus_unit(opponent, 0) if _enemy_vanguard_blocks_hero() else {"player": false, "hero": true}
	await _focus_battle_targets([target])


func _ready_player_attacker_indexes() -> Array[int]:
	var ready: Array[int] = []
	for i in range(player.field.size()):
		if bool(Dictionary(player.field[i]).get("can_attack", false)):
			ready.append(i)
	return ready


func _show_direct_attack_target_hint() -> void:
	if main.Onboarding.first_battle(main.current_run):
		_show_first_play_help(_recommended_action_state())
		return
	if opponent_hero_target == null or not is_instance_valid(opponent_hero_target):
		return
	if _enemy_vanguard_blocks_hero():
		var vanguard_target := _field_slot_for(opponent, 0)
		_spawn_target_glow(vanguard_target, Color(1.0, 0.52, 0.22, 1.0), 0.9)
		return
	_spawn_target_glow(opponent_hero_target, Color(1.0, 0.34, 0.26, 1.0), 0.9)


func _can_click_enemy_hero_area() -> bool:
	return current_player == "player" and not _is_player_input_locked() and not game_over and not battle_finished


func _configure_enemy_field_attack(button: Button) -> void:
	# Use release activation so the shared touch router can consume a scroll first.
	button.focus_mode = Control.FOCUS_NONE
	button.action_mode = BaseButton.ACTION_MODE_BUTTON_RELEASE
	button.disabled = not _can_click_enemy_hero_area() or not pending_action.is_empty()
	button.tooltip_text = "아군 선택 후 빈 상대 필드를 눌러 영웅 공격 · 선봉 먼저 처치"
	button.pressed.connect(Callable(self, "_attack_opponent_hero"))


func _on_opponent_unit_pressed(index: int) -> void:
	if not pending_action.is_empty():
		return
	if input_locked or game_over or current_player != "player":
		return
	if index < 0 or index >= opponent.field.size():
		return
	if selected_attacker == -1:
		await _request_attacker_selection()
		return
	await _execute_player_unit_attack(selected_attacker, index)
	selected_attacker = -1
	_check_game_over()
	_refresh_ui()
	_store_battle_snapshot()
	_check_no_actions_loss()


func _attack_opponent_hero() -> void:
	if not pending_action.is_empty():
		return
	if input_locked or game_over or current_player != "player":
		return
	if selected_attacker == -1:
		await _request_attacker_selection()
		return
	if _enemy_vanguard_blocks_hero():
		_show_interaction_hint("선봉부터 처치하세요", _field_slot_for(opponent, 0))
		return
	await _execute_player_hero_attack(selected_attacker)
	selected_attacker = -1
	_check_game_over()
	_refresh_ui()
	_store_battle_snapshot()
	_check_no_actions_loss()

func _resolve_player_hero_attack(attacker_index: int) -> void:
	if attacker_index < 0 or attacker_index >= player.field.size():
		return
	if _enemy_vanguard_blocks_hero():
		_add_log("적 선봉이 영웅 공격을 막았습니다.")
		return
	var attacker: Dictionary = player.field[attacker_index]
	var damage = _calculate_damage(attacker, false, player, int(attacker.attack))
	damage = main.relic_service.mitigate_hero_damage(main.current_run, battle_state, damage, false)
	input_locked = true
	_refresh_ui()
	await _focus_battle_targets([_focus_unit(player, attacker_index), {"player": false, "hero": true}])
	if _is_battle_cutscene_enabled():
		await _play_hero_cutscene(attacker, opponent.name, damage, player, attacker_index, false)
	else:
		_play_hero_attack_feedback(player, attacker_index, false, damage)
	opponent.health -= damage
	_record_first_play_action("hero_attacked")
	attacker.can_attack = false
	attacker["attack_wait_reason"] = "spent"
	_apply_equipment_attack_triggers(attacker, player, opponent)
	if damage >= 3:
		_shake_screen(15.0, 0.3)
	if int(opponent.health) <= 0:
		_show_outcome_text(_hero_target_for_player(false), "승리", Color(1.0, 0.82, 0.24, 1.0))
	if damage >= 5:
		_play_effect_hit_feedback(_hero_target_for_player(false), "결정타", Color(1.0, 0.86, 0.34, 1.0))
	_add_log("%s -> 적 영웅: %d 피해" % [attacker.name, damage])
	input_locked = false

func _resolve_player_unit_attack(attacker_index: int, defender_index: int) -> void:
	if attacker_index < 0 or attacker_index >= player.field.size():
		return
	if defender_index < 0 or defender_index >= opponent.field.size():
		return
	var was_vanguard := bool(opponent.field[defender_index].get("is_vanguard", false))
	await _resolve_unit_combat(player, opponent, attacker_index, defender_index)
	_record_first_play_action("unit_attacked")
	if was_vanguard and not _enemy_vanguard_blocks_hero():
		_record_first_play_action("vanguard_defeated")
	_store_battle_snapshot()


func _resolve_unit_combat(attacker_side: Dictionary, defender_side: Dictionary, attacker_index: int, defender_index: int) -> void:
	var attacker: Dictionary = attacker_side.field[attacker_index]
	var defender: Dictionary = defender_side.field[defender_index]
	var attacker_target := _field_slot_for(attacker_side, attacker_index)
	var defender_target := _field_slot_for(defender_side, defender_index)
	var attack_damage = _calculate_damage(attacker, false, attacker_side, int(attacker.attack))
	var defense_damage = _calculate_damage(defender, false, defender_side, int(defender.attack))
	var defender_health_before := int(defender.health)
	var defender_lethal = defender_health_before - attack_damage <= 0

	if defender_lethal:
		defense_damage = 0
	var attacker_lethal = defense_damage > 0 and int(attacker.health) - defense_damage <= 0

	input_locked = true
	_refresh_ui()
	await _focus_battle_targets([_focus_unit(attacker_side, attacker_index), _focus_unit(defender_side, defender_index)])
	attacker_target = _field_slot_for(attacker_side, attacker_index)
	defender_target = _field_slot_for(defender_side, defender_index)

	if _is_battle_cutscene_enabled():
		await _play_unit_battle_feedback(attacker_side, defender_side, attacker_index, defender_index, attack_damage, defense_damage)
	else:
		_play_unit_battle_feedback(attacker_side, defender_side, attacker_index, defender_index, attack_damage, defense_damage)

	defender.health -= attack_damage
	attacker.health -= defense_damage
	var breakthrough_result: Dictionary = {}
	if defender_lethal:
		breakthrough_result = _resolve_breakthrough_damage(attacker_side, defender_side, attack_damage, defender_health_before, defender_index)
	if attack_damage >= 3 or defense_damage >= 3:
		_shake_screen(10.0, 0.2)
	attacker.can_attack = false
	attacker["attack_wait_reason"] = "spent"
	_apply_equipment_attack_triggers(attacker, attacker_side, defender_side)
	if defender_lethal:
		_play_defeat_feedback(defender_target, Color(1.0, 0.82, 0.24, 1.0))
	if attacker_lethal:
		_play_defeat_feedback(attacker_target, Color(1.0, 0.42, 0.34, 1.0))
	_cleanup_dead_units(attacker_side, defender_side)
	if defense_damage > 0:
		_add_log("%s 반격: %d 피해" % [defender.name, defense_damage])
	var summary = "%s -> %s: %d 피해" % [attacker.name, defender.name, attack_damage]
	if defender_lethal:
		summary += " / 처치"
		var overflow := int(breakthrough_result.get("overflow", 0))
		var mana_gain := int(breakthrough_result.get("mana_gain", 0))
		if overflow > 0:
			summary += " / 돌파 %d" % overflow
		if mana_gain > 0:
			summary += " / 마나 +1"
	elif attack_damage >= 4:
		_trigger_hype_moment(defender_target, "강타 %d" % attack_damage, Color(1.0, 0.58, 0.24, 1.0), "", 8.0, 34, false)
	_add_log(summary)
	input_locked = false
	_store_battle_snapshot()


func _check_no_actions_loss() -> void:
	if auto_end_pending or not _can_auto_end_turn(): return
	auto_end_pending = true
	call_deferred("_finish_exhausted_turn", battle_state, int(battle_state.get("player_turn_count", 0)))

func _can_auto_end_turn() -> bool:
	if not is_instance_valid(main) or not main.is_inside_tree() or main.is_queued_for_deletion(): return false
	if leaving_battle or main.Onboarding.first_battle(main.current_run): return false
	if current_player != "player" or input_locked or game_over or main.active_screen != "battle": return false
	if is_dragging_hand_card: return false
	if not pending_action.is_empty() or selected_attacker >= 0 or battle_detail_visible: return false
	# The player needs time to undo the action that exhausted the turn.
	if not undo_position.is_empty() and not undo_used: return false
	if is_instance_valid(landscape_view) and is_instance_valid(landscape_view.card_dialog): return false
	if main.modal_layer.has_node("BattleChoiceDialog"): return false
	return bool(_turn_action_state().exhausted)

func _finish_exhausted_turn(state: Dictionary, turn: int) -> void:
	if not is_instance_valid(main) or not main.is_inside_tree():
		auto_end_pending = false
		return
	var tree: SceneTree = main.get_tree()
	while not leaving_battle and (inflight_actions > 0 or Time.get_ticks_msec() < floating_text_until):
		await tree.process_frame
		if not is_instance_valid(main) or not main.is_inside_tree() or main.is_queued_for_deletion():
			auto_end_pending = false
			return
	if is_same(state, battle_state) and int(battle_state.get("player_turn_count", 0)) == turn and _can_auto_end_turn():
		if is_instance_valid(landscape_view):
			landscape_view.center_guidance.text = "행동 완료 · 상대 턴"
		await tree.create_timer(0.6).timeout
		if is_same(state, battle_state) and int(battle_state.get("player_turn_count", 0)) == turn and _can_auto_end_turn():
			_add_log("더 이상 할 수 있는 행동이 없어 턴을 종료합니다.")
			await _on_end_turn_pressed()
	auto_end_pending = false




func _play_hero_cutscene(attacker: Dictionary, defender_name: String, damage: int, attacker_side: Dictionary, attacker_index: int, defender_is_player: bool) -> void:
	await _play_hero_attack_feedback(attacker_side, attacker_index, defender_is_player, damage)

func _field_slot_for(side: Dictionary, index: int) -> Control:
	var slots = player_field_slots if side == player else opponent_field_slots
	if index < 0 or index >= slots.size():
		return null
	var slot = slots[index]
	if slot == null or not is_instance_valid(slot):
		return null
	return slot as Control

func _hero_target_for_player(is_player_target: bool) -> Control:
	var target = player_hero_target if is_player_target else opponent_hero_target
	if target == null or not is_instance_valid(target):
		return null
	return target

func _play_unit_battle_feedback(attacker_side: Dictionary, defender_side: Dictionary, attacker_index: int, defender_index: int, attack_damage: int, defense_damage: int) -> void:
	var session = attack_executor.active_presentation if attack_executor.busy else presentation
	await session.play_attack({
		"attacker": _focus_unit(attacker_side, attacker_index),
		"defender": _focus_unit(defender_side, defender_index),
		"damage": attack_damage, "counter_damage": defense_damage,
		"attack_sfx": _attack_impact_sfx(attacker_side.field[attacker_index], attack_damage, false),
		"counter_sfx": _attack_impact_sfx(defender_side.field[defender_index], defense_damage, true),
	})

func _play_hero_attack_feedback(attacker_side: Dictionary, attacker_index: int, defender_is_player: bool, damage: int) -> void:
	var session = attack_executor.active_presentation if attack_executor.busy else presentation
	await session.play_attack({
		"attacker": _focus_unit(attacker_side, attacker_index),
		"defender": {"player": defender_is_player, "hero": true},
		"damage": damage, "counter_damage": 0,
		"attack_sfx": _hero_attack_sfx(attacker_side.field[attacker_index], damage),
	})

func _attack_impact_sfx(attacker: Dictionary, damage: int, counter: bool) -> String:
	var authored := preload("res://src/battle/card_impact_profiles.gd").key(attacker)
	if not authored.is_empty(): return authored
	if counter:
		return "counter"
	if damage >= 4:
		return "impact_heavy"
	return "hit_%s" % _sfx_race_key(attacker)

func _hero_attack_sfx(attacker: Dictionary, damage: int) -> String:
	var authored := preload("res://src/battle/card_impact_profiles.gd").key(attacker)
	if not authored.is_empty(): return authored
	if damage >= 5:
		return "impact_heavy"
	var race_key := _sfx_race_key(attacker)
	if race_key in ["elf", "undead"]:
		return "hit_%s" % race_key
	if damage >= 2:
		return "direct_attack"
	return "hit_%s" % _sfx_race_key(attacker)

func _play_attack_impact_fx(attacker: Control, defender: Control, damage: int, counter: bool, style: String = "hit_human") -> void:
	if _minimal_battle_fx(): return
	if damage <= 0 or _should_skip_timed_battle_fx():
		return
	if battle_fx_layer != null and is_instance_valid(battle_fx_layer):
		battle_fx_layer.play_attack(attacker, defender, damage, counter, style)
	_pulse_impact_target(defender, damage >= 4)

func _pulse_impact_target(target: Control, strong: bool) -> void:
	if target == null or not is_instance_valid(target):
		return
	target.pivot_offset = target.size * 0.5
	var original_scale := target.scale
	var squash := Vector2(original_scale.x * (1.12 if strong else 1.07), original_scale.y * (0.9 if strong else 0.94))
	var tween := target.create_tween()
	tween.tween_property(target, "scale", squash, 0.045).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_property(target, "scale", original_scale, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _show_damage_number(target: Control, damage: int, counter: bool = false) -> void:
	if damage <= 0 or target == null or not is_instance_valid(target):
		return
	var color = Color(1.0, 0.72, 0.24, 1.0) if counter else Color(1.0, 0.26, 0.24, 1.0)
	var font_size := 48 if counter else (72 if damage >= 4 else 58)
	var lifetime := 1.15 if damage >= 4 else 1.0
	_spawn_floating_text(target, "-%d" % damage, color, font_size, lifetime, Vector2.ZERO)
	if damage >= 4 and not counter:
		_shake_screen(12.0, 0.2)
	elif not counter:
		_shake_screen(3.5 + float(damage), 0.09)

func _show_outcome_text(target: Control, text: String, color: Color) -> void:
	if target == null or not is_instance_valid(target):
		return
	_spawn_floating_text(target, text, color, 38, 0.95, Vector2(0, -32))

func _show_slot_overlay_text(target: Control, text: String, color: Color) -> void:
	if target == null or not is_instance_valid(target) or text.is_empty():
		return
	if is_instance_valid(landscape_view):
		_spawn_floating_text(target, text, color, 16)
		return
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.custom_minimum_size = Vector2(max(92.0, target.size.x), 36)
	lbl.add_theme_font_size_override("font_size", 26 if not _is_tight_battle_layout() else 20)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.01, 0.01, 0.01, 1.0))
	lbl.add_theme_constant_override("outline_size", 7)
	lbl.z_index = 160
	target.add_child(lbl)
	lbl.position = Vector2((target.size.x - lbl.custom_minimum_size.x) * 0.5, target.size.y * 0.42 - 18.0)
	lbl.scale = Vector2(0.72, 0.72)
	lbl.modulate.a = 0.0
	var tween := lbl.create_tween()
	tween.tween_property(lbl, "scale", Vector2.ONE, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(lbl, "modulate:a", 1.0, 0.08)
	tween.tween_interval(0.34)
	tween.tween_property(lbl, "position:y", lbl.position.y - 22.0, 0.22).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, 0.22).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tween.tween_callback(Callable(self, "_queue_free_if_valid").bind(lbl))

func _clear_card_board_preview() -> void:
	for node in card_preview_nodes:
		_queue_free_if_valid(node)
	card_preview_nodes.clear()

func _add_card_preview_marker(target: Control, text: String, color: Color, offset: Vector2 = Vector2.ZERO) -> void:
	if target == null or not is_instance_valid(target) or text.is_empty():
		return
	var glow := ColorRect.new()
	glow.color = Color(color.r, color.g, color.b, 0.16)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.z_index = 180
	target.add_child(glow)
	card_preview_nodes.append(glow)

	var marker := _make_battle_badge(text, Color(0.025, 0.035, 0.048, 0.96), color, 11 if not _is_tight_battle_layout() else 9)
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	marker.z_index = 190
	target.add_child(marker)
	var width: float = max(88.0, min(target.size.x + 22.0, 164.0))
	marker.custom_minimum_size = Vector2(width, 30)
	marker.position = Vector2((target.size.x - width) * 0.5, max(4.0, target.size.y * 0.28 - 16.0)) + offset
	marker.scale = Vector2(0.92, 0.92)
	marker.modulate.a = 0.0
	card_preview_nodes.append(marker)
	var tween := marker.create_tween()
	tween.tween_property(marker, "scale", Vector2.ONE, 0.1).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(marker, "modulate:a", 1.0, 0.08)

func _front_opponent_target() -> Control:
	if not opponent.field.is_empty():
		return _field_slot_for(opponent, 0)
	return _hero_target_for_player(false)

func _show_card_board_preview(card: Dictionary, playable: bool) -> void:
	_clear_card_board_preview()
	if not pending_action.is_empty():
		return # Target-selection borders and its single badge already identify the action.
	if is_instance_valid(battle_guidance_label) and pending_action.is_empty():
		battle_guidance_label.text = _combo_card_preview(card)
	if playable and _requires_ally_target(card):
		for i in range(player.field.size()):
			_add_card_preview_marker(_field_slot_for(player, i), "아군 선택", Color(0.4, 1.0, 0.7))
		return
	if not playable or _is_player_input_locked():
		return
	var card_type := String(card.get("type", ""))
	var card_id := _base_card_id(String(card.get("id", "")))
	var accent := _card_accent_color(card)
	if card_type == "unit":
		var summon_index: int = player.field.size()
		if summon_index < player_field_slots.size():
			_add_card_preview_marker(player_field_slots[summon_index], "소환 %d/%d" % [int(card.get("attack", 0)), int(card.get("health", 0))], Color(0.34, 0.82, 1.0, 1.0))
		if card_id == "militia" and not opponent.field.is_empty():
			var target := _field_slot_for(opponent, 0)
			var damage := 1
			_add_card_preview_marker(target, _frontline_damage_prediction_text(damage), Color(1.0, 0.34, 0.24, 1.0), Vector2(0, 24))
		elif card_id == "stone_golem":
			_add_card_preview_marker(_hero_target_for_player(true), "회복 2", Color(0.34, 1.0, 0.68, 1.0))
		elif card_id == "forest_archer":
			_add_card_preview_marker(_hero_target_for_player(true), "드로우 +1", Color(0.42, 0.72, 1.0, 1.0))
		return
	if card_type == "equipment":
		if player.field.is_empty():
			return
		var equipment_text := "공격 +2"
		match card_id:
			"ember_blade":
				equipment_text = "공격 +1 · 추가 피해"
			"wind_quiver":
				equipment_text = "공격 +1 · 드로우"
			"bone_armor":
				equipment_text = "체력 +3 · 죽음 피해"
			"royal_standard":
				equipment_text = "+1/+1"
				for i in range(player.field.size()):
					_add_card_preview_marker(_field_slot_for(player, i), equipment_text, accent.lightened(0.2))
				return
			"blood_blade":
				equipment_text = "공격 +2 · 영웅 피해 2"
			"war_horn":
				equipment_text = "공격 +1"
				if player.field.size() < player_field_slots.size():
					_add_card_preview_marker(player_field_slots[player.field.size()], "즉시 공격 1/1", Color(0.34, 0.82, 1.0, 1.0))
		_add_card_preview_marker(_field_slot_for(player, 0), equipment_text, accent.lightened(0.2))
		return
	var damage := _direct_damage_preview(card)
	if damage > 0:
		if card_id == "plague_spread":
			for i in range(opponent.field.size()):
				var unit: Dictionary = opponent.field[i]
				_add_card_preview_marker(_field_slot_for(opponent, i), "처치 가능" if damage >= int(unit.get("health", 0)) else "피해 %d" % damage, Color(1.0, 0.34, 0.24, 1.0))
			_add_card_preview_marker(_hero_target_for_player(false), "영웅 피해 %d" % damage, Color(1.0, 0.34, 0.24, 1.0))
		elif card_id == "corpse_explosion":
			for i in range(opponent.field.size()):
				var unit: Dictionary = opponent.field[i]
				_add_card_preview_marker(_field_slot_for(opponent, i), "처치 가능" if damage >= int(unit.get("health", 0)) else "피해 %d" % damage, Color(1.0, 0.34, 0.24, 1.0))
			if not player.field.is_empty():
				_add_card_preview_marker(_field_slot_for(player, 0), "희생", Color(0.76, 0.5, 1.0, 1.0))
		else:
			var target := _front_opponent_target()
			var text := _frontline_damage_prediction_text(damage)
			_add_card_preview_marker(target, text, Color(1.0, 0.34, 0.24, 1.0))
	var heal := _card_heal_preview(card)
	if heal > 0:
		_add_card_preview_marker(_hero_target_for_player(true), "회복 %d" % heal, Color(0.34, 1.0, 0.68, 1.0))
	if card_id == "first_aid" and not player.field.is_empty():
		_add_card_preview_marker(_field_slot_for(player, 0), "체력 +1", Color(0.34, 1.0, 0.68, 1.0), Vector2(0, 24))
	if card_id in ["battlecry", "captain_order", "nature_blessing"] and not player.field.is_empty():
		_add_card_preview_marker(_field_slot_for(player, 0), "강화", accent.lightened(0.2))
	if card_id in ["elven_insight", "dark_bargain", "royal_support", "soul_shackle", "nature_communion", "ancient_oath"]:
		_add_card_preview_marker(_hero_target_for_player(true), _card_result_preview(card), Color(0.42, 0.72, 1.0, 1.0))

func _play_defeat_feedback(target: Control, color: Color) -> void:
	if target == null or not is_instance_valid(target):
		return
	_show_outcome_text(target, "처치", color)
	_spawn_target_glow(target, color, 0.36)
	# The slot is reused by the next unit; death particles live in the FX layer.

func _flash_target(target: Control, color: Color, duration: float = 0.2) -> void:
	if _minimal_battle_fx(): return
	if target == null or not is_instance_valid(target):
		return
	var original_modulate = target.modulate
	target.modulate = Color(color.r, color.g, color.b, 0.92)
	var tween = target.create_tween()
	tween.tween_property(target, "modulate", original_modulate, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

func _spawn_target_glow(target: Control, color: Color, duration: float = 0.28) -> void:
	if target == null or not is_instance_valid(target):
		return
	var glow = ColorRect.new()
	glow.color = Color(color.r, color.g, color.b, 0.18)
	glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	glow.z_index = 90
	target.add_child(glow)
	var tween = glow.create_tween()
	tween.tween_property(glow, "color:a", 0.0, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.tween_callback(Callable(self, "_queue_free_if_valid").bind(glow))

func _shake_target(target: Control, intensity: float) -> void:
	if _minimal_battle_fx(): return
	if target == null or not is_instance_valid(target):
		return
	var origin = target.position
	var tween = target.create_tween()
	for i in range(4):
		tween.tween_property(target, "position", origin + Vector2(randf_range(-intensity, intensity), randf_range(-intensity, intensity)), 0.035)
	tween.tween_property(target, "position", origin, 0.05)
	# Fire-and-forget: freeing a refreshed slot kills its tween without emitting finished.

func _spawn_impact_slash(target: Control, counter: bool = false) -> void:
	if _minimal_battle_fx(): return
	if target == null or not is_instance_valid(target):
		return
	var slash = Line2D.new()
	slash.width = 10.0
	slash.default_color = Color(1.0, 0.72, 0.24, 0.95) if counter else Color(0.72, 0.9, 1.0, 0.98)
	slash.begin_cap_mode = Line2D.LINE_CAP_ROUND
	slash.end_cap_mode = Line2D.LINE_CAP_ROUND
	var cx: float = max(24.0, target.size.x * 0.5)
	var cy: float = max(24.0, target.size.y * 0.5)
	slash.add_point(Vector2(cx - 44.0, cy - 32.0))
	slash.add_point(Vector2(cx + 44.0, cy + 32.0))
	target.add_child(slash)
	var slash_two = Line2D.new()
	slash_two.width = 5.0
	slash_two.default_color = Color(1.0, 0.34, 0.24, 0.72) if counter else Color(1.0, 1.0, 1.0, 0.72)
	slash_two.begin_cap_mode = Line2D.LINE_CAP_ROUND
	slash_two.end_cap_mode = Line2D.LINE_CAP_ROUND
	slash_two.add_point(Vector2(cx + 34.0, cy - 30.0))
	slash_two.add_point(Vector2(cx - 34.0, cy + 30.0))
	target.add_child(slash_two)
	var tween = slash.create_tween()
	tween.tween_property(slash, "width", 0.0, 0.24).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(slash, "modulate:a", 0.0, 0.24)
	tween.tween_callback(Callable(self, "_queue_free_if_valid").bind(slash))
	var tween_two = slash_two.create_tween()
	tween_two.tween_property(slash_two, "width", 0.0, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tween_two.parallel().tween_property(slash_two, "modulate:a", 0.0, 0.18)
	tween_two.tween_callback(Callable(self, "_queue_free_if_valid").bind(slash_two))


func _cleanup_dead_units(side_a: Dictionary, side_b: Dictionary) -> void:
	_cleanup_side_dead(side_a, side_b)
	_cleanup_side_dead(side_b, side_a)


func _cleanup_side_dead(owner: Dictionary, enemy: Dictionary) -> void:
	for i in range(owner.field.size() - 1, -1, -1):
		if int(owner.field[i].health) <= 0:
			var dead_unit: Dictionary = owner.field[i]
			_play_sfx("unit_death")
			if not _should_skip_timed_battle_fx() and is_instance_valid(battle_fx_layer):
				battle_fx_layer.play_death(_field_slot_for(owner, i))
			owner.field.remove_at(i)
			if dead_unit.has("id") and String(dead_unit.get("id", "")) != "build_token":
				var original_card = main.card_db.get_card(String(dead_unit.get("id", "")))
				if not original_card.is_empty():
					owner.discard_pile.append(original_card)
			main.battle_effects.on_unit_died(dead_unit, owner, enemy, _battle_effect_context("player" if owner == player else "opponent"))
			if owner == player:
				main.relic_service.on_ally_unit_died(main.current_run, battle_state, dead_unit)
				_apply_build_on_ally_died(enemy)
			_add_log("%s 사망" % String(dead_unit.get("name", "")))


func _work_on_end_turn_pressed() -> void:
	if not pending_action.is_empty():
		_cancel_ally_selection()
		return
	if input_locked or game_over or current_player != "player":
		return
	if selected_attacker >= 0:
		selected_attacker = -1
		interaction_hint_until = 0
		_refresh_ui()
		_store_battle_snapshot()
		return
	_play_sfx("click")
	undo_position = {}
	input_locked = true
	selected_hand_slot = -1
	_clear_card_board_preview()
	_discard_hand(player)
	current_player = "opponent"
	battle_state["ai_phase"] = "start"
	selected_attacker = -1
	await _start_turn(opponent, false)
	if leaving_battle: return
	_refresh_ui()
	_store_battle_snapshot()
	var ai_wait = 0.5
	if _is_fast_ai_enabled():
		ai_wait = 0.08
	await main.get_tree().create_timer(ai_wait).timeout
	await _run_ai_turn()


func _work_run_ai_turn() -> void:
	_check_game_over()
	if game_over or leaving_battle:
		return
	var phase := String(battle_state.get("ai_phase", "cards"))
	if phase == "start":
		await _start_turn(opponent, false)
		phase = "cards"
	if phase == "cards":
		await _run_ai_play_cards()
		if game_over or leaving_battle:
			return
		battle_state["ai_phase"] = "attacks"
		_store_battle_snapshot()
	if String(battle_state.get("ai_phase", "")) == "attacks":
		await _run_ai_attack_sequence()
		if game_over or leaving_battle:
			return
		battle_state["ai_phase"] = "end"
		_store_battle_snapshot()
	if not game_over:
		_discard_hand(opponent)
		current_player = "player"
		await _start_turn(player, true)
		input_locked = false
	_refresh_ui()
	_store_battle_snapshot()

func _show_opponent_played_card_fx(card: Dictionary):
	if _should_skip_timed_battle_fx():
		return null
	if battle_fx_layer == null or not is_instance_valid(battle_fx_layer):
		return null
	var source := _hero_target_for_player(false)
	var target := _card_action_target(card, false)
	if source == null or target == null:
		return null
	var cost: int = main.relic_service.modify_card_cost(main.current_run, battle_state, card, "opponent")
	var frame_size := _battle_hand_card_size() * 0.9
	var visual := _make_card_action_visual(card, cost, frame_size)
	_play_sfx("play")
	return await battle_fx_layer.fly_card(
		visual,
		source,
		target,
		String(card.get("type", "")),
		_card_accent_color(card),
		_is_fast_ai_enabled() or not _is_battle_cutscene_enabled()
	)

func _next_ai_card_index() -> int:
	var tags: Array = Dictionary(main.current_run.get("active_enemy", {})).get("ai_tags", [])
	var best := -1
	var best_priority := -1
	var best_cost := 999
	for i in range(opponent.hand.size()):
		var card: Dictionary = opponent.hand[i]
		if not _can_play_card(opponent, card, "opponent"):
			continue
		var priority := EnemyPolicy.card_priority(card, tags, not opponent.field.is_empty())
		var cost := int(card.get("cost", 0))
		if priority > best_priority or (priority == best_priority and cost < best_cost):
			best = i
			best_priority = priority
			best_cost = cost
	return best

func _run_ai_play_cards() -> void:
	if main.Onboarding.first_battle(main.current_run):
		return
	while not game_over and not leaving_battle:
		var index := _next_ai_card_index()
		if index < 0:
			return
		var card: Dictionary = opponent.hand[index]
		await _focus_card_action(card, false)
		opponent.mana -= int(card.get("cost", 0))
		opponent.hand.remove_at(index)
		if String(card.get("type", "")) != "unit" and not _card_exhausts_after_play(card):
			opponent.discard_pile.append(card)
		var old_player_health := int(player.get("health", 0))
		if not _card_has_impact_feedback(card): _play_sfx(_card_play_sfx(card))
		main.battle_effects.play_card(opponent, player, card, _battle_effect_context("opponent"))
		_record_player_hero_damage(old_player_health)
		_store_battle_snapshot()
		_refresh_ui()
		_check_game_over()
		if game_over:
			return
		var flying_card: Control = await _show_opponent_played_card_fx(card)
		if flying_card != null and is_instance_valid(flying_card) and is_instance_valid(battle_fx_layer):
			await battle_fx_layer.finish_card(flying_card, String(card.get("type", "")), _card_accent_color(card), _is_fast_ai_enabled())

func _run_ai_attack_sequence() -> void:
	var i = 0
	while i < opponent.field.size() and not leaving_battle:
		if not bool(opponent.field[i].can_attack):
			i += 1
			continue
		if not player.field.is_empty():
			var target_index := EnemyPolicy.attack_target(opponent.field[i], player.field, _calculate_damage(opponent.field[i], false, opponent, int(opponent.field[i].attack)))
			await _combat(opponent, player, i, target_index)
		else:
			await _run_ai_hero_attack(i)
		_check_game_over()
		if game_over:
			break
		if i < opponent.field.size() and not bool(opponent.field[i].can_attack):
			i += 1

func _resolve_ai_hero_attack(index: int) -> void:
	if index >= opponent.field.size():
		return
	var unit: Dictionary = opponent.field[index]
	var damage = _calculate_damage(unit, false, opponent, int(unit.attack))
	input_locked = true
	_refresh_ui()
	await _focus_battle_targets([_focus_unit(opponent, index), {"player": true, "hero": true}])
	if _is_battle_cutscene_enabled():
		await _play_hero_cutscene(unit, player.name, damage, opponent, index, true)
	else:
		_play_hero_attack_feedback(opponent, index, true, damage)
	damage = main.relic_service.mitigate_hero_damage(main.current_run, battle_state, damage, true)
	var old_player_health := int(player.get("health", 0))
	player.health -= damage
	_record_player_hero_damage(old_player_health)
	if damage > 0:
		main.relic_service.on_hero_hp_lost(main.current_run, battle_state, player, damage)
	unit.can_attack = false
	_apply_equipment_attack_triggers(unit, opponent, player)
	if int(player.health) <= 0:
		_show_outcome_text(_hero_target_for_player(true), "패배", Color(1.0, 0.34, 0.28, 1.0))
	_add_log("플레이어 영웅 %d 피해" % damage)
	input_locked = false
	_store_battle_snapshot()


func _check_game_over() -> void:
	if battle_finished:
		return
	if int(player.health) <= 0:
		var upgrades = _profile_upgrades()
		if int(upgrades.get("second_chance", 0)) > 0 and not bool(battle_state.get("second_chance_used", false)):
			battle_state["second_chance_used"] = true
			player.health = 1
			_add_log("두 번째 기회 발동: 체력 1로 버팁니다.")
			_refresh_ui()
			return
		_finish_player_defeat()
	elif int(opponent.health) <= 0:
		_add_log("적 영웅을 쓰러뜨려 승리했습니다.")
		_finish_player_victory("health")
		await _finish_battle_victory()

func _finish_battle_victory() -> void:
	var reward: Dictionary = _apply_battle_victory_rewards()
	main.current_run["active_enemy"] = {}
	main.current_run["battle_snapshot"] = {}
	if battle_tier == "boss":
		main.set_meta("suppress_next_result_victory_audio", true)
	if not Experience.is_v2(main.current_run) and main.Onboarding.first_battle(main.current_run):
		main.run_flow.advance_from_current_node()
		return
	main.current_run["pending_card_reward"] = reward
	_save_run()
	await _play_battle_victory_sequence(reward)
	_show_card_reward()

func _play_battle_victory_sequence(reward: Dictionary) -> void:
	var race_meta: Dictionary = main._current_race_meta()
	var accent: Color = race_meta.get("color", Color(1.0, 0.82, 0.28, 1.0))
	var target := _hero_target_for_player(false)
	var title := "보스 격파!" if battle_tier == "boss" else "전투 승리!"
	_play_sfx("victory_burst")
	if _should_skip_timed_battle_fx():
		return
	if battle_fx_layer != null and is_instance_valid(battle_fx_layer):
		battle_fx_layer.play_victory(accent, _is_battle_cutscene_enabled() or battle_tier == "boss")
	if target != null and is_instance_valid(target):
		_spawn_target_glow(target, Color(1.0, 0.82, 0.28, 1.0), 0.92)
		_spawn_floating_text(target, title, Color(1.0, 0.88, 0.38, 1.0), 62, 1.25, Vector2(0, -8))
		if int(reward.get("objective_bonus", 0)) > 0:
			_spawn_floating_text(target, "도전 +%dG" % int(reward.get("objective_bonus", 0)), Color(0.42, 1.0, 0.62, 1.0), 30, 0.9, Vector2(0, 46))
	_spawn_center_banner(title, Color(1.0, 0.9, 0.48, 1.0), 56, 1.18)
	_shake_screen(22.0 if battle_tier == "boss" else 17.0, 0.38)
	var full_sequence := _is_battle_cutscene_enabled() or battle_tier == "boss"
	await main.get_tree().create_timer(0.58 if full_sequence else 0.22).timeout
	_spawn_center_banner("보상 +%dG" % int(reward.get("gold_reward", 0)), accent.lightened(0.36), 36, 0.72)
	_play_sfx("reward")
	await main.get_tree().create_timer(0.48 if full_sequence else 0.12).timeout

func _spawn_floating_text(target: Control, text: String, color: Color, font_size: int = 42, duration: float = 0.85, center_offset: Vector2 = Vector2.ZERO) -> void:
	if text.is_empty() or target == null or not is_instance_valid(target):
		return
	if is_instance_valid(landscape_view) and is_instance_valid(battle_fx_layer):
		_spawn_compact_floating_text(target, text, color, duration, center_offset)
		return
	var lbl = Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.custom_minimum_size = Vector2(160, 48)
	lbl.pivot_offset = Vector2(80, 24)
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 7)
	lbl.z_index = 100
	lbl.rotation_degrees = randf_range(-12, 12)

	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if is_instance_valid(landscape_view) and is_instance_valid(battle_fx_layer):
		battle_fx_layer.add_child(lbl)
		lbl.add_theme_font_size_override("font_size", mini(font_size, 32))
	else:
		main.modal_layer.add_child(lbl)
	lbl.global_position = target.global_position + target.size / 2.0 - Vector2(80, 24) + center_offset

	var tween: Tween = lbl.create_tween()
	tween.tween_property(lbl, "scale", Vector2(1.22, 1.22), 0.08).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(lbl, "position:y", lbl.position.y - 76, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, duration).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tween.tween_callback(Callable(self, "_queue_free_if_valid").bind(lbl))

func _spawn_compact_floating_text(target: Control, text: String, color: Color, duration: float, offset: Vector2) -> void:
	var layer: Control = battle_fx_layer
	var bounds: Rect2 = landscape_view.board_scroll.get_global_rect().grow(-4)
	var numeric := text.trim_prefix("-").trim_prefix("+").is_valid_int()
	var lbl := Label.new()
	lbl.text = text
	lbl.add_theme_font_size_override("font_size", 22 if numeric else 16)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color.BLACK)
	lbl.add_theme_constant_override("outline_size", 3)
	lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_constant_override("line_spacing", 0)
	lbl.max_lines_visible = 2
	lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	lbl.size = Vector2(minf(200, bounds.size.x), 52)
	var at := target.global_position + target.size / 2 - lbl.size / 2 + offset
	at.x = clampf(at.x, bounds.position.x, bounds.end.x - lbl.size.x)
	at.y = clampf(at.y, bounds.position.y + 12, bounds.end.y - lbl.size.y)
	var now := Time.get_ticks_msec()
	var delay := maxf(0, (floating_text_until - now) / 1000.0)
	var lifetime := minf(duration, 0.5)
	floating_text_until = now + int((delay + lifetime) * 1000)
	layer.add_child(lbl)
	lbl.global_position = at
	lbl.modulate.a = 0
	var tween := lbl.create_tween()
	tween.tween_interval(delay)
	tween.tween_property(lbl, "modulate:a", 1.0, 0.05)
	tween.tween_property(lbl, "position:y", lbl.position.y - 12, lifetime - 0.05)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, lifetime - 0.05)
	tween.tween_callback(lbl.queue_free)

func _spawn_center_banner(text: String, color: Color, font_size: int = 42, duration: float = 0.9) -> void:
	if text.is_empty() or main.modal_layer == null or not is_instance_valid(main.modal_layer):
		return
	if is_instance_valid(landscape_view) and not game_over and not battle_finished:
		_spawn_floating_text(player_hero_target, text, color, 16, duration)
		return
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	lbl.custom_minimum_size = Vector2(420, 72)
	lbl.pivot_offset = lbl.custom_minimum_size / 2.0
	lbl.add_theme_font_size_override("font_size", font_size)
	lbl.add_theme_color_override("font_color", color)
	lbl.add_theme_color_override("font_outline_color", Color(0.02, 0.02, 0.02, 1.0))
	lbl.add_theme_constant_override("outline_size", 8)
	lbl.z_index = 120
	main.modal_layer.add_child(lbl)
	var viewport: Vector2 = main.get_viewport_rect().size
	lbl.global_position = viewport * 0.5 - lbl.custom_minimum_size / 2.0 + Vector2(0, -80)
	lbl.scale = Vector2(0.76, 0.76)
	lbl.modulate.a = 0.0
	var tween: Tween = lbl.create_tween()
	tween.tween_property(lbl, "scale", Vector2(1.0, 1.0), 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(lbl, "modulate:a", 1.0, 0.12)
	tween.tween_interval(max(0.22, duration - 0.28))
	tween.tween_property(lbl, "position:y", lbl.position.y - 36, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tween.parallel().tween_property(lbl, "modulate:a", 0.0, 0.18).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	tween.tween_callback(Callable(self, "_queue_free_if_valid").bind(lbl))

func _trigger_hype_moment(target: Control, text: String, color: Color, sfx_name: String, shake: float = 8.0, font_size: int = 42, center_banner: bool = false) -> void:
	if not sfx_name.is_empty():
		_play_sfx(sfx_name)
	if sfx_name == "finisher" and not _should_skip_timed_battle_fx() and is_instance_valid(battle_fx_layer):
		battle_fx_layer.play_ultimate(target, color)
	if shake > 0.0:
		_shake_screen(shake, 0.18 if shake < 12.0 else 0.24)
	if target != null and is_instance_valid(target):
		_spawn_target_glow(target, color, 0.42)
		_spawn_floating_text(target, text, color, font_size, 0.95, Vector2.ZERO)
	if center_banner and not is_instance_valid(landscape_view):
		_spawn_center_banner(text, color, max(28, font_size - 6), 1.0)


func _flash_label(label: Label, delta: int, original_color: Color) -> void:
	if label == null or not is_instance_valid(label):
		return
	var color = Color(1.0, 0.25, 0.25) if delta < 0 else Color(0.25, 1.0, 0.25)
	label.add_theme_color_override("font_color", color)
	label.pivot_offset = label.size / 2.0
	var tween: Tween = main.create_tween()
	tween.tween_property(label, "scale", Vector2(1.18, 1.18), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tween.tween_property(label, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tween.tween_callback(Callable(self, "_restore_label_color_if_valid").bind(label, original_color))

func _clear_container(container: Control) -> void:
	for child in container.get_children():
		container.remove_child(child)
		child.queue_free()

func _queue_free_if_valid(node) -> void:
	if node != null and is_instance_valid(node):
		node.queue_free()

func _restore_label_color_if_valid(label, original_color: Color) -> void:
	if label != null and is_instance_valid(label) and label is Label:
		(label as Label).add_theme_color_override("font_color", original_color)

func _configure_field_button(button: Button, unit: Dictionary, index: int, is_player_field: bool) -> void:
	if is_player_field:
		button.disabled = _is_player_input_locked() or (not bool(unit.can_attack) and pending_action.is_empty())
		button.pressed.connect(Callable(self, "_on_player_unit_pressed").bind(index))
		if index == selected_attacker:
			button.text = "선택"
			_style_battle_button(button, Color(0.06, 0.13, 0.18, 0.96), Color(0.34, 0.72, 1.0, 1.0), true)
		elif not button.disabled:
			button.text = "공격"
			_style_battle_button(button, Color(0.04, 0.13, 0.09, 0.96), Color(0.2, 0.82, 0.56, 1.0), true)
		else:
			button.text = "대기"
	else:
		button.disabled = _is_player_input_locked() or selected_attacker == -1
		button.pressed.connect(Callable(self, "_on_opponent_unit_pressed").bind(index))
		if not button.disabled:
			button.text = "대상"
			_style_battle_button(button, Color(0.13, 0.04, 0.045, 0.96), Color(1.0, 0.32, 0.26, 1.0), true)
		else:
			button.text = "적"

func _make_empty_field_slot(compact: bool, is_next_summon_slot: bool = false, is_player_field: bool = true) -> Control:
	var tight = _is_tight_battle_layout()
	var mobile = _is_mobile_battle_layout()
	var slot_alpha := 0.22 if is_next_summon_slot else 0.04
	var border_alpha := 0.38 if is_next_summon_slot else 0.08
	var placeholder: Control
	if not is_player_field:
		var button: Button = main.ui.make_button("")
		button.text = ""
		_configure_enemy_field_attack(button)
		var enemy_border := Color(0.4, 0.5, 0.6, 0.08)
		button.add_theme_stylebox_override("normal", _make_field_slot_style(Color(0.02, 0.025, 0.03, 0.04), enemy_border, 1))
		button.add_theme_stylebox_override("hover", _make_field_slot_style(Color(0.09, 0.025, 0.028, 0.42), Color(1.0, 0.34, 0.26, 0.92), 2))
		button.add_theme_stylebox_override("pressed", _make_field_slot_style(Color(0.12, 0.03, 0.032, 0.5), Color(1.0, 0.42, 0.32, 1.0), 2))
		button.add_theme_stylebox_override("disabled", _make_field_slot_style(Color(0.018, 0.025, 0.035, slot_alpha), Color(0.18, 0.3, 0.42, border_alpha), 1))
		placeholder = button
	else:
		var panel := PanelContainer.new()
		panel.add_theme_stylebox_override("panel", _make_field_slot_style(Color(0.018, 0.025, 0.035, slot_alpha), Color(0.18, 0.3, 0.42, border_alpha), 1))
		placeholder = panel
	placeholder.custom_minimum_size = _battle_field_card_size()
	var box = VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 3)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	placeholder.add_child(box)
	if placeholder is Button:
		box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var enemy_clickable: bool = not is_player_field and _can_click_enemy_hero_area() and pending_action.is_empty() and not _enemy_vanguard_blocks_hero()
	var emblem_text := "+" if is_next_summon_slot else ("⌖" if enemy_clickable else "·")
	var emblem_color := Color(1.0, 0.34, 0.26, 0.64) if enemy_clickable else Color(0.46, 0.64, 0.82, 0.58 if is_next_summon_slot else 0.18)
	var emblem: Label = main._make_label(emblem_text, 26 if mobile else 24 if tight else 26 if compact else 30, emblem_color)
	emblem.autowrap_mode = TextServer.AUTOWRAP_OFF
	emblem.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	emblem.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(emblem)
	if is_next_summon_slot:
		var text: Label = main._make_label('다음 소환', 10 if tight else 10 if compact else 11, Color(0.64, 0.76, 0.9, 0.74))
		text.autowrap_mode = TextServer.AUTOWRAP_OFF
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(text)
	elif enemy_clickable:
		var text: Label = main._make_label('영웅 공격' if selected_attacker >= 0 else '아군 먼저 선택', 10 if tight else 10 if compact else 11, Color(1.0, 0.58, 0.5, 0.78))
		text.autowrap_mode = TextServer.AUTOWRAP_OFF
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		box.add_child(text)
	return placeholder

func _build_field_slot(side: Dictionary, index: int, is_player_field: bool) -> Control:
	if is_instance_valid(landscape_view):
		return landscape_view.field_slot(side, index, is_player_field)
	var compact = _is_compact_layout()
	var tight = _is_tight_battle_layout()
	var wide_tight = _is_wide_tight_battle_layout()
	var mobile = _is_mobile_battle_layout()
	if index >= side.field.size():
		return _make_empty_field_slot(compact, is_player_field and index == side.field.size(), is_player_field)

	var frame_size := _battle_field_card_size()
	var visual_size := frame_size * FIELD_OCCUPIED_SCALE
	var content_size = Vector2(visual_size.x - 12.0, visual_size.y - 10.0)
	var art_size = Vector2(content_size.x, content_size.y - (20 if wide_tight else (24 if tight else 30)))

	# Keep the lane geometry stable while the occupied card visually claims more space.
	var slot_root := Control.new()
	slot_root.custom_minimum_size = frame_size
	slot_root.mouse_filter = Control.MOUSE_FILTER_PASS
	slot_root.z_index = 1
	var frame = main.ui.make_button("")
	frame.custom_minimum_size = visual_size
	frame.size = visual_size
	frame.position = (frame_size - visual_size) * 0.5
	slot_root.add_child(frame)

	# Determine interaction states
	var is_disabled = false
	var unit: Dictionary = side.field[index]
	var recommended_state := _recommended_action_state()
	var recommended_kind := String(recommended_state.get("kind", ""))
	var is_recommended_source := _uses_tutorial_guidance() and is_player_field and selected_attacker == -1 and recommended_kind in ["hero_attack_direct", "unit_attack_direct"] and int(recommended_state.get("attacker_index", -1)) == index
	var is_recommended_target := _uses_tutorial_guidance() and not is_player_field and selected_attacker >= 0 and recommended_kind in ["unit_attack_direct", "unit_attack_selected"] and int(recommended_state.get("target_index", -1)) == index
	if main.Onboarding.first_battle(main.current_run):
		is_recommended_target = is_recommended_target and selected_attacker != -1
	if is_player_field:
		is_disabled = _is_player_input_locked() or (not bool(unit.get("can_attack", false)) and pending_action.is_empty())
		frame.pressed.connect(func(): _on_player_unit_pressed(index))
	else:
		is_disabled = _is_player_input_locked() or selected_attacker == -1
		frame.pressed.connect(func(): _on_opponent_unit_pressed(index))
	frame.disabled = _is_player_input_locked()

	# Card border highlights exactly matching the glowing states in screenshots
	var race_border = _card_accent_color(unit)
	frame.mouse_entered.connect(func():
		if frame == null or not is_instance_valid(frame):
			return
		var card_def: Dictionary = main.card_db.get_card(String(unit.get("id", "")))
		if not _uses_touch_hand_selection():
			_show_target_connection(frame, is_player_field)
		var description := _compact_unit_hover_text(unit, card_def, is_player_field)
		_show_hover_popup(frame, String(unit.get("name", "유닛")), description, race_border)
	)
	frame.mouse_exited.connect(func():
		if frame == null or not is_instance_valid(frame):
			return
		_hide_hover_popup()
		if battle_fx_layer != null and is_instance_valid(battle_fx_layer):
			battle_fx_layer.clear_drag_target_line()
	)
	var card_state := "default"

	if is_player_field and not pending_action.is_empty():
		card_state = "target"
	elif is_player_field and index == selected_attacker:
		card_state = "selected"
	elif is_recommended_source:
		card_state = "recommended"
	elif is_recommended_target:
		card_state = "target"
	elif is_player_field and bool(unit.get("can_attack", false)) and not _is_player_input_locked():
		card_state = "playable"
	elif not is_player_field and selected_attacker != -1 and not _is_player_input_locked():
		card_state = "target"
	elif is_player_field and is_disabled:
		card_state = "disabled"
	var slot_border: Color = Color(0.3, 1.0, 0.65) if is_player_field and not pending_action.is_empty() else main.ui.card_state_accent(unit, card_state)

	var normal_style = main.ui.make_race_card_style(unit, Color.TRANSPARENT, 3, 5)
	var hover_style = main.ui.make_race_card_style(unit, Color.TRANSPARENT, 3, 5, 0.15)
	var pressed_style = normal_style.duplicate()
	var disabled_style = normal_style.duplicate()

	frame.add_theme_stylebox_override("normal", normal_style)
	frame.add_theme_stylebox_override("hover", hover_style)
	frame.add_theme_stylebox_override("pressed", pressed_style)
	frame.add_theme_stylebox_override("disabled", disabled_style)
	main.ui.decorate_card_frame(frame, unit)
	if not is_disabled and card_state in ["target", "selected", "playable", "recommended"]:
		BATTLE_STYLES.add_active_outline(frame, slot_border)

	var slot = VBoxContainer.new()
	slot.custom_minimum_size = content_size
	slot.add_theme_constant_override("separation", 2)
	frame.add_child(slot)

	# 1. Name band at the top of the card
	slot.add_child(main.ui.make_card_name_band(main, unit, 'field', compact, tight))

	# 2. Art container that holds the card illustration, overlaying stat badges at bottom corners
	var art_container = Control.new()
	art_container.custom_minimum_size = art_size
	art_container.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slot.add_child(art_container)

	var art: TextureRect = main._make_card_art_rect(unit, art_size)
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art_container.add_child(art)
	var is_vanguard := bool(unit.get("is_vanguard", false))
	if is_vanguard:
		var vanguard_badge: PanelContainer = _make_battle_badge("선봉", Color(0.2, 0.065, 0.04, 0.96), Color(1.0, 0.52, 0.22, 1.0), 8)
		vanguard_badge.position = Vector2(4, 4)
		vanguard_badge.tooltip_text = "영웅 공격을 막습니다. 처치하면 첫 1회 마나 +1, 넘친 피해는 영웅에게 전달됩니다."
		art_container.add_child(vanguard_badge)
	var equipment_names: Array = unit.get("equipment_names", [])
	if not equipment_names.is_empty():
		var equipment_text := "장비" if equipment_names.size() == 1 else "장비 %d" % equipment_names.size()
		var equipment_badge: PanelContainer = _make_battle_badge(equipment_text, Color(0.14, 0.1, 0.035, 0.96), Color(1.0, 0.76, 0.28, 1.0), 8)
		equipment_badge.position = Vector2(4, 30 if is_vanguard else 4)
		equipment_badge.tooltip_text = ", ".join(equipment_names)
		art_container.add_child(equipment_badge)

	# Overlay Attack badge (bottom-left) and Health badge (bottom-right)
	var attack_badge: PanelContainer = main.ui.make_stat_badge("%d" % int(unit.get("attack", 0)), Color(0.46, 0.16, 0.12, 1.0), true)
	attack_badge.position = Vector2(4, art_size.y - attack_badge.custom_minimum_size.y - 4)
	art_container.add_child(attack_badge)

	var health_badge: PanelContainer = main.ui.make_stat_badge("%d" % int(unit.get("health", 0)), Color(0.1, 0.24, 0.46, 1.0), true)
	health_badge.position = Vector2(art_size.x - health_badge.custom_minimum_size.x - 4, art_size.y - health_badge.custom_minimum_size.y - 4)
	art_container.add_child(health_badge)

	# One short state label; selection borders carry the same meaning on every viewport.
	var state_text := ""
	if is_player_field and not pending_action.is_empty():
		state_text = "대상 선택"
	elif is_player_field:
		state_text = _unit_attack_status(unit, index).label
	elif not is_player_field and selected_attacker != -1 and not _is_player_input_locked():
		var prediction := _predict_unit_attack(_selected_player_attacker(), unit, player, opponent)
		state_text = _unit_attack_preview_text(unit, prediction).replace(" / ", "\n").replace(" · ", "\n")
		frame.tooltip_text = _attack_prediction_text(prediction) + " · 타격 직후 기준, 후속 사망·장비 효과 별도"
	if not state_text.is_empty():
		var badge := _make_battle_badge(state_text, Color(0.03, 0.07, 0.12, 0.96), slot_border, 9)
		badge.position = Vector2(4, 25 if is_vanguard or not equipment_names.is_empty() else 4)
		art_container.add_child(badge)

	if not pending_action.is_empty() and not is_player_field:
		slot_root.modulate = Color(0.48, 0.48, 0.52)
	_ignore_field_decoration_input(slot)
	return slot_root

func _ignore_field_decoration_input(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_field_decoration_input(child)

func _render_field(container: HBoxContainer, side: Dictionary, is_player_field: bool) -> void:
	_clear_container(container)
	if is_player_field:
		player_field_slots.clear()
	else:
		opponent_field_slots.clear()
	var visible_slots: int = maxi(3, (side.get("field", []) as Array).size()) if _is_mobile_battle_layout() and not _is_landscape_phone() else MAX_FIELD
	for i in range(min(MAX_FIELD, visible_slots)):
		var slot = _build_field_slot(side, i, is_player_field)
		container.add_child(slot)
		if is_player_field:
			player_field_slots.append(slot)
		else:
			opponent_field_slots.append(slot)


func _render_hand() -> void:
	_clear_card_board_preview()
	var compact = _is_compact_layout()
	var tight = _is_tight_battle_layout()
	var mobile = _is_mobile_battle_layout()
	_ensure_hand_visual_slots()
	var recommended_index = _recommended_hand_index() if _uses_tutorial_guidance() else -1
	_clear_container(hand_box)
	if is_instance_valid(landscape_view):
		landscape_view.render_hand()
		return
	for i in range(player.hand.size()):
		var card: Dictionary = player.hand[i]
		var hand_slot: int = int(card.get("_hand_slot", i))
		var accent = _card_accent_color(card)
		var cost: int = main.relic_service.modify_card_cost(main.current_run, battle_state, card, "player")
		var playable: bool = not _is_player_input_locked() and _can_play_card(player, card, "player")
		var is_recommended = i == recommended_index and (not main.Onboarding.first_battle(main.current_run) or _recommended_action_state().get("kind") == "play_card")
		var is_touch_selected := _uses_touch_hand_selection() and hand_slot == selected_hand_slot
		var frame = main.ui.make_button("")
		frame.text = ""
		frame.focus_mode = Control.FOCUS_NONE
		var wide_tight := _is_wide_tight_battle_layout()
		var frame_size := _battle_hand_card_size()
		var content_size = Vector2(frame_size.x - 12.0, frame_size.y - 12.0)
		frame.custom_minimum_size = frame_size
		var card_state := "disabled" if not playable else ("selected" if is_touch_selected else ("recommended" if is_recommended else "playable"))
		var hand_border: Color = main.ui.card_state_accent(card, card_state)
		frame.add_theme_stylebox_override("normal", main.ui.make_race_card_style(card, Color.TRANSPARENT, 3, 7))
		frame.add_theme_stylebox_override("hover", main.ui.make_race_card_style(card, Color.TRANSPARENT, 3, 7, 0.15))
		frame.add_theme_stylebox_override("pressed", main.ui.make_race_card_style(card, Color.TRANSPARENT, 3, 7, 0.08))
		main.ui.decorate_card_frame(frame, card)
		frame.add_theme_color_override("font_color", Color(1, 1, 1, 0))
		frame.pressed.connect(Callable(self, "_on_hand_card_pressed").bind(i))
		frame.gui_input.connect(Callable(self, "_on_hand_card_gui_input").bind(i))
		frame.set_meta("hand_slot", hand_slot)
		if not playable:
			frame.modulate = Color(0.43, 0.45, 0.49, 1.0)
		elif recommended_index != -1 and not is_recommended:
			frame.modulate = Color.WHITE
		if playable:
			BATTLE_STYLES.add_active_outline(frame, hand_border)
		frame.set_meta("base_modulate", frame.modulate)
		var card_box = VBoxContainer.new()
		card_box.custom_minimum_size = content_size
		card_box.add_theme_constant_override("separation", 3 if tight else 5)
		card_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(card_box)
		card_box.add_child(main.ui.make_card_header(main, card, "hand", compact, tight, cost))
		if not tight:
			card_box.add_child(main.ui.make_card_identity_label(main, card, "hand", compact, tight, true, false))
		var art_size := Vector2(content_size.x, 96 if mobile or wide_tight else 88)
		var hand_art: TextureRect = main.ui.make_card_art(main, card, art_size)
		hand_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		hand_art.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var art_wrap := Control.new()
		art_wrap.custom_minimum_size = art_size
		art_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card_box.add_child(art_wrap)
		hand_art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art_wrap.add_child(hand_art)
		var preview_text = _card_result_preview(card)
		var rules_text := String(card.get("text", "")).strip_edges()
		var visible_rules := "" if tight else rules_text
		card_box.add_child(main.ui.make_card_rules_block(main, card, preview_text, visible_rules, "hand", compact, tight, 22.0 if tight else 24.0))
		if String(card.get("type", "")) == "unit":
			var attack_badge: PanelContainer = main.ui.make_stat_badge(str(int(card.get("attack", 0))), Color(0.46, 0.16, 0.12), true)
			attack_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			attack_badge.position = Vector2(3, art_size.y - 34)
			art_wrap.add_child(attack_badge)
			var health_badge: PanelContainer = main.ui.make_stat_badge(str(int(card.get("health", 0))), Color(0.1, 0.24, 0.46), true)
			health_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
			health_badge.position = Vector2(art_size.x - 33, art_size.y - 34)
			art_wrap.add_child(health_badge)
		var action_panel: PanelContainer = main.ui.make_surface_panel(
			Color(0.08, 0.24, 0.16, 0.96) if playable else Color(0.08, 0.1, 0.13, 0.82),
			Color(0.3, 0.9, 0.62, 1.0) if playable else Color(0.3, 0.36, 0.44, 0.8),
			2 if playable else 1,
			5,
			3 if tight else 4
		)
		action_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
		action_panel.visible = not mobile or not playable or (main.Onboarding.first_battle(main.current_run) and is_touch_selected)
		card_box.add_child(action_panel)
		var action_text = ("다시 눌러 사용" if is_touch_selected else "지금 사용 가능") if playable else _unplayable_card_hint(card, cost)
		var action_label: Label = main._make_label(action_text, 12 if mobile else 10 if tight else 11 if not compact else 9, Color(0.86, 1.0, 0.92, 1.0) if playable else Color(0.58, 0.62, 0.68, 1.0))
		action_label.autowrap_mode = TextServer.AUTOWRAP_OFF
		action_label.clip_text = true
		action_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		action_label.add_theme_color_override("font_outline_color", Color(0.02, 0.025, 0.03, 1.0))
		action_label.add_theme_constant_override("outline_size", 2)
		action_panel.add_child(action_label)
		hand_box.add_child(frame)

		frame.pivot_offset = Vector2(frame_size.x / 2.0, frame_size.y)
		frame.mouse_entered.connect(func():
			if _uses_touch_hand_selection():
				return
			if frame == null or not is_instance_valid(frame):
				return
			var base_pos: Vector2 = frame.get_meta("base_position", Vector2.ZERO)
			var base_scale: Vector2 = frame.get_meta("base_scale", Vector2.ONE)
			var hover_scale := 1.02
			var hover_lift := -4.0
			if tight:
				hover_scale = 1.1
				hover_lift = -18.0
			var h_tween: Tween = frame.create_tween()
			h_tween.tween_property(frame, "position", base_pos + Vector2(0, hover_lift), 0.14).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			h_tween.parallel().tween_property(frame, "scale", base_scale * hover_scale, 0.14).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			h_tween.parallel().tween_property(frame, "rotation_degrees", 0.0, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			h_tween.parallel().tween_property(frame, "modulate", Color(1.08, 1.1, 1.12, 1.0), 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			frame.z_index = 100 + hand_slot
			var current_cost: int = main.relic_service.modify_card_cost(main.current_run, battle_state, card, "player")
			var description := _compact_card_hover_text(card, current_cost, playable)
			_show_card_board_preview(card, playable)
			_show_hover_popup(frame, String(card.get("name", "카드")), description, accent)
		)
		frame.mouse_exited.connect(func():
			if _uses_touch_hand_selection():
				return
			if frame == null or not is_instance_valid(frame):
				return
			var base_pos: Vector2 = frame.get_meta("base_position", Vector2.ZERO)
			var base_rotation: float = float(frame.get_meta("base_rotation", 0.0))
			var base_scale: Vector2 = frame.get_meta("base_scale", Vector2.ONE)
			var base_z: int = int(frame.get_meta("base_z_index", i))
			var base_modulate: Color = frame.get_meta("base_modulate", Color(1, 1, 1, 1))
			var h_tween: Tween = frame.create_tween()
			h_tween.tween_property(frame, "position", base_pos, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			h_tween.parallel().tween_property(frame, "scale", base_scale, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			h_tween.parallel().tween_property(frame, "rotation_degrees", base_rotation, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			h_tween.parallel().tween_property(frame, "modulate", base_modulate, 0.12).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
			frame.z_index = base_z
			_clear_card_board_preview()
			_hide_hover_popup()
		)

		var is_new = bool(card.get("_is_new", false))
		if is_new:
			card.erase("_is_new")
			player.hand[i] = card
			frame.scale = Vector2(0.2, 0.2)
			frame.modulate.a = 0.0
			var draw_tween: Tween = frame.create_tween()
			draw_tween.tween_interval(i * 0.08)
			draw_tween.tween_callback(Callable(self, "_play_sfx").bind("draw"))
			draw_tween.tween_property(frame, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			draw_tween.parallel().tween_property(frame, "modulate:a", 1.0, 0.2)
	_layout_hand_cards()
	if _uses_touch_hand_selection() and selected_hand_slot >= 0:
		call_deferred("_restore_touch_hand_selection")

func _hand_signature() -> String:
	_ensure_hand_visual_slots()
	var parts: Array[String] = []
	var recommended_index := _recommended_hand_index() if _uses_tutorial_guidance() else -1
	for i in range(player.hand.size()):
		var card: Dictionary = player.hand[i]
		var cost: int = main.relic_service.modify_card_cost(main.current_run, battle_state, card, "player")
		var playable: bool = not _is_player_input_locked() and _can_play_card(player, card, "player")
		parts.append("%s:%d:%d:%s:%s" % [
			String(card.get("id", "")),
			int(card.get("_hand_slot", i)),
			cost,
			"1" if playable else "0",
			"1" if i == recommended_index else "0",
		])
	parts.append("pending:%s" % str(not pending_action.is_empty()))
	parts.append("sel:%d" % selected_attacker)
	parts.append("hand_sel:%d" % selected_hand_slot)
	if main.Onboarding.first_battle(main.current_run):
		parts.append("lesson_rec:%s" % _recommended_action_state().get("kind", ""))
	parts.append("turn:%s" % current_player)
	parts.append("lock:%s" % ("1" if _is_player_input_locked() else "0"))
	parts.append("breakthrough:%s" % ("1" if bool(battle_state.get("breakthrough_mana_claimed", false)) else "0"))
	return "|".join(parts)

func _field_signature(side: Dictionary, is_player_field: bool) -> String:
	var parts: Array[String] = []
	for unit_data in side.get("field", []):
		var unit: Dictionary = unit_data
		parts.append("%s:%d:%d:%s:%s" % [
			String(unit.get("id", "")),
			int(unit.get("attack", 0)),
			int(unit.get("health", 0)),
			("1" if bool(unit.get("can_attack", false)) else "0") + ":" + ",".join(unit.get("equipment_names", [])),
			"1" if bool(unit.get("is_vanguard", false)) else "0",
		])
	for unit in side.get("field", []):
		parts.append(String(unit.get("attack_wait_reason", "")))
	parts.append("pending:%s" % str(not pending_action.is_empty()))
	parts.append("sel:%d" % selected_attacker)
	var recommendation := _recommended_action_state()
	parts.append("rec:%s:%d:%d" % [
		String(recommendation.get("kind", "")),
		int(recommendation.get("attacker_index", -1)),
		int(recommendation.get("target_index", -1)),
	])
	parts.append("lock:%s" % ("1" if _is_player_input_locked() else "0"))
	parts.append("pf:%s" % ("1" if is_player_field else "0"))
	return "|".join(parts)

func _deck_signature() -> String:
	return "%d|%d|%s" % [player.deck.size(), player.discard_pile.size(), _compact_deck_summary(player.deck, 5)]

func _layout_hand_cards() -> void:
	if not is_instance_valid(hand_box):
		return
	if hand_box.get_child_count() == 0:
		if is_instance_valid(landscape_view):
			hand_box.custom_minimum_size = Vector2(0, landscape_view.hand_viewport_height)
		return
	var count := hand_box.get_child_count()
	var card_size: Vector2 = hand_box.get_child(0).custom_minimum_size
	var board_layout: bool = is_instance_valid(landscape_view)
	var available := hand_scroll.size.x if is_instance_valid(hand_scroll) else hand_box.size.x
	if not board_layout:
		available = minf(available, main._layout_viewport_size().x - 52.0)
	var gap := float(UiTokens.SPACE_SM) if board_layout else 10.0
	var cards_width := count * card_size.x + (count - 1) * gap
	var track_width := cards_width + gap * 2.0
	var start_x := maxf(gap, (available - cards_width) * 0.5)
	for i in range(count):
		var card: Control = hand_box.get_child(i)
		var selected := _uses_touch_hand_selection() and int(card.get_meta("hand_slot", -1)) == selected_hand_slot
		var position := Vector2(start_x + i * (card_size.x + gap), 4.0 if board_layout or selected else 10.0)
		card.position = position
		if board_layout:
			card.size = card_size
		card.rotation_degrees = 0.0
		card.scale = Vector2.ONE
		card.z_index = i
		card.set_meta("base_position", position)
		card.set_meta("base_rotation", 0.0)
		card.set_meta("base_scale", Vector2.ONE)
		card.set_meta("base_z_index", i)
	hand_box.custom_minimum_size = Vector2(track_width, card_size.y + (2.0 * UiTokens.SPACE_XS if board_layout else 24.0))
	last_hand_layout_width = maxf(track_width, available) if board_layout else track_width
	if board_layout and selected_hand_slot >= 0:
		var selected_card := _hand_card_control(selected_hand_slot)
		if is_instance_valid(selected_card): hand_scroll.call_deferred("ensure_control_visible", selected_card)

func _hand_sort_key(card: Dictionary) -> String:
	var cost: int = main.relic_service.modify_card_cost(main.current_run, battle_state, card, "player")
	var base_id := String(card.get("id", "")).trim_suffix("_plus")
	var card_type := String(card.get("type", "unit"))
	var name := String(card.get("name", ""))
	return "%02d|%s|%s|%s|%s" % [cost, base_id, card_type, name, String(card.get("id", ""))]

func _hand_cards_precedes(left: Dictionary, right: Dictionary) -> bool:
	return _hand_sort_key(left) < _hand_sort_key(right)

func _sort_hand_cards(show_feedback: bool = true) -> void:
	if _is_player_input_locked() or selected_attacker >= 0 or not pending_action.is_empty():
		return
	if player.hand.size() < 2:
		return
	var before := _hand_signature()
	player.hand.sort_custom(Callable(self, "_hand_cards_precedes"))
	var after := _hand_signature()
	if before == after:
		return
	selected_hand_slot = -1
	if not is_instance_valid(hand_box):
		return
	if show_feedback and main.audio_manager != null:
		main.audio_manager.play_sound("click")
	_refresh_ui()
	_store_battle_snapshot()


func _restore_touch_hand_selection() -> void:
	# A queued hand refresh may arrive after leaving the battle or freeing Main.
	if not is_instance_valid(main) or main.is_queued_for_deletion() or not main.is_inside_tree():
		return
	if not is_instance_valid(hand_box) or hand_box.is_queued_for_deletion() or not hand_box.is_inside_tree():
		return
	if selected_hand_slot < 0 or not _uses_touch_hand_selection():
		return
	var selected_card: Dictionary = {}
	for card_data in player.hand:
		var card: Dictionary = card_data
		if int(card.get("_hand_slot", -1)) == selected_hand_slot:
			selected_card = card
			break
	if selected_card.is_empty():
		selected_hand_slot = -1
		_clear_card_board_preview()
		return
	var playable := not _is_player_input_locked() and _can_play_card(player, selected_card, "player")
	_show_card_board_preview(selected_card, playable)
	_center_selected_hand_card()


func _center_selected_hand_card() -> void:
	if hand_scroll == null or not is_instance_valid(hand_scroll) or hand_scroll.size.x <= 1.0:
		return
	for child in hand_box.get_children():
		var card := child as Control
		if card == null or int(card.get_meta("hand_slot", -1)) != selected_hand_slot:
			continue
		var desired := int(round(card.position.x + card.custom_minimum_size.x * 0.5 - hand_scroll.size.x * 0.5))
		var max_scroll := maxi(0, int(ceil(hand_box.custom_minimum_size.x - hand_scroll.size.x)))
		var target_scroll := clampi(desired, 0, max_scroll)
		var tween := hand_scroll.create_tween()
		tween.tween_property(hand_scroll, "scroll_horizontal", target_scroll, 0.18).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		return


func _render_battle_deck() -> void:
	if deck_count_label == null or not is_instance_valid(deck_count_label) or deck_list_label == null or not is_instance_valid(deck_list_label):
		return
	deck_count_label.text = "덱 %d장" % player.deck.size()
	deck_list_label.text = _compact_deck_summary(player.deck, 5)

func _compact_deck_summary(deck: Array, max_lines: int) -> String:
	var summary = String(main.deck_service.deck_summary_from_cards(deck)).strip_edges()
	if summary.is_empty():
		return "[color=#7D8490]덱이 비었습니다.[/color]"
	var lines = summary.split("\n", false)
	var output: Array[String] = []
	var limit: int = min(lines.size(), max_lines)
	for i in range(limit):
		output.append("[color=#C9D4EA]• %s[/color]" % _escape_rich_text(String(lines[i])))
	if lines.size() > max_lines:
		output.append("[color=#8D96A6]외 %d종[/color]" % (lines.size() - max_lines))
	return "\n".join(output)

func _refresh_timer_label() -> void:
	if turn_timer_label == null or not is_instance_valid(turn_timer_label):
		return
	turn_timer_label.text = _top_resource_text()

func _refresh_status_labels() -> void:
	if is_instance_valid(hand_scroll):
		hand_scroll.modulate = Color(0.48, 0.48, 0.52) if not pending_action.is_empty() else Color.WHITE
	if is_instance_valid(ally_cancel_button):
		ally_cancel_button.visible = not pending_action.is_empty()
	if is_instance_valid(race_power_button):
		race_power_button.visible = main._lesson_stage() >= 4
	if is_instance_valid(enemy_intent_label):
		enemy_intent_label.visible = not _uses_tutorial_guidance() or main._lesson_stage() >= 4
		enemy_intent_label.text = _next_enemy_action_text(true)
		enemy_intent_label.tooltip_text = _next_enemy_action_text()
	if status_label != null and is_instance_valid(status_label):
		var boss_pattern := _boss_pattern_text()
		if _is_mobile_battle_layout():
			status_label.text = boss_pattern if not boss_pattern.is_empty() else "전투 · %s" % String(opponent.get("name", "적"))
		else:
			status_label.text = boss_pattern if not boss_pattern.is_empty() else "전투 · %s  |  적 영웅을 쓰러뜨리세요" % String(opponent.get("name", "적"))
	if opponent_info != null and is_instance_valid(opponent_info):
		opponent_info.text = "적 영웅 HP %d/%d" % [int(opponent.get("health", 0)), int(opponent.get("max_health", 0))]
	if opponent_gauge_info != null and is_instance_valid(opponent_gauge_info):
		opponent_gauge_info.text = _format_opponent_victory_gauge()
	if player_info != null and is_instance_valid(player_info):
		player_info.text = "HP %d/%d" % [int(player.get("health", 0)), int(player.get("max_health", 0))]
	if player_gauge_info != null and is_instance_valid(player_gauge_info):
		player_gauge_info.text = _format_player_victory_gauge()
	if battle_guidance_label != null and is_instance_valid(battle_guidance_label):
		var new_guidance = _current_battle_guidance_text()
		if _is_mobile_battle_layout():
			new_guidance = new_guidance.replace(" | ", "\n")
		if battle_guidance_label.text != new_guidance:
			battle_guidance_label.text = new_guidance
			var parent_panel = battle_guidance_label.get_parent().get_parent() as PanelContainer
			if parent_panel != null:
				var flash_tween: Tween = main.create_tween()
				flash_tween.tween_property(parent_panel, "modulate", Color(2.0, 2.0, 2.0, 1.0), 0.12)
				flash_tween.tween_property(parent_panel, "modulate", Color(1.0, 1.0, 1.0, 1.0), 0.22)
	if battle_objective_label != null and is_instance_valid(battle_objective_label):
		var objective: Dictionary = battle_state.get("battle_objective", {})
		battle_objective_label.text = battle_objectives.status_text(objective)
		var objective_color := Color(1.0, 0.84, 0.42, 1.0)
		if bool(objective.get("completed", false)):
			objective_color = Color(0.42, 1.0, 0.62, 1.0)
		elif bool(objective.get("failed", false)):
			objective_color = Color(0.58, 0.62, 0.68, 1.0)
		battle_objective_label.add_theme_color_override("font_color", objective_color)
	if battle_focus_label != null and is_instance_valid(battle_focus_label):
		battle_focus_label.text = _current_battle_focus_text()
	if battle_focus_panel != null and is_instance_valid(battle_focus_panel):
		battle_focus_panel.visible = _should_show_battle_focus() and not main.Onboarding.first_battle(main.current_run)

func _refresh_action_buttons() -> void:
	var recommended_state := _recommended_action_state()
	var recommended_kind := String(recommended_state.get("kind", "end_turn"))
	if detail_toggle_button != null and is_instance_valid(detail_toggle_button):
		if bool(detail_toggle_button.get_meta("header_toggle", false)):
			detail_toggle_button.visible = _uses_tutorial_guidance()
			detail_toggle_button.text = "닫기" if battle_detail_visible else "정보"
		else:
			detail_toggle_button.text = "상세 닫기" if battle_detail_visible else "상세 정보"
	if battle_action_caption_label != null and is_instance_valid(battle_action_caption_label):
		battle_action_caption_label.text = _battle_action_caption_text(recommended_state)
		var caption_color := Color(1.0, 0.88, 0.52, 1.0)
		if recommended_kind == "wait":
			caption_color = Color(0.68, 0.74, 0.82, 1.0)
		elif _battle_guidance_mode() == GUIDANCE_MODE_HINT:
			caption_color = Color(0.72, 0.86, 1.0, 1.0)
		elif recommended_kind == "end_turn":
			caption_color = Color(0.72, 0.9, 1.0, 1.0)
		battle_action_caption_label.add_theme_color_override("font_color", caption_color)
	if race_power_button != null and is_instance_valid(race_power_button):
		var race_meta: Dictionary = main._current_race_meta()
		var race_color: Color = race_meta.get("color", Color(0.42, 0.68, 1.0, 1.0))
		var power_used := bool(battle_state.get("race_power_used", false))
		var can_use_power := _can_use_race_power()
		var power_recommended := _uses_tutorial_guidance() and recommended_kind == "race_power"
		race_power_button.disabled = not can_use_power
		race_power_button.text = "여기 누르기 · %s" % _race_power_button_text() if power_recommended and not _is_mobile_battle_layout() else _race_power_button_text()
		if power_used:
			race_power_button.tooltip_text = "이번 전투에서 이미 사용했습니다."
		elif main._current_race_id() == "undead" and player.field.is_empty():
			race_power_button.tooltip_text = "희생할 아군 유닛을 먼저 소환하세요."
		else:
			race_power_button.tooltip_text = "전투당 1회 · %s" % String(race_meta.get("power_text", ""))
		_style_race_power_action_button(race_power_button, race_color, power_recommended, can_use_power)
		race_power_button.modulate = Color.WHITE if power_recommended else (Color(0.78, 0.8, 0.84, 0.92) if can_use_power else Color(0.58, 0.6, 0.64, 0.76))
	if recommended_action_button != null:
		recommended_action_button.disabled = _is_player_input_locked()
		recommended_action_button.text = _recommended_action_text()
		recommended_action_button.tooltip_text = "누를 위치만 강조합니다" if _uses_tutorial_guidance() else "현재 전장의 위협과 선택한 공격 결과"
		recommended_action_button.modulate = Color.WHITE
		_style_battle_button(recommended_action_button, Color(0.045, 0.06, 0.078, 0.92), Color(0.52, 0.6, 0.68), false)
	if hero_attack_button != null:
		var vanguard_blocking := _enemy_vanguard_blocks_hero()
		var can_attack_hero: bool = not _is_player_input_locked() and selected_attacker != -1 and not vanguard_blocking
		var can_click_hero_area := _can_click_enemy_hero_area()
		var recommended_hero_target: bool = false
		hero_attack_button.disabled = not can_click_hero_area
		hero_attack_button.text = ""
		if vanguard_blocking:
			hero_attack_button.tooltip_text = "클릭하면 선봉 처치 안내를 표시합니다."
		else:
			hero_attack_button.tooltip_text = "아군을 선택한 뒤 적 영웅 또는 빈 상대 필드를 누르면 공격합니다." if can_click_hero_area else "플레이어 턴에 직접 공격할 수 있습니다."
		if can_attack_hero:
			_style_battle_button(hero_attack_button, Color(0.13, 0.04, 0.045, 0.98), Color(1.0, 0.32, 0.26, 1.0), true)
		else:
			_style_battle_button(hero_attack_button, Color(0.045, 0.06, 0.078, 0.92), Color(0.72, 0.18, 0.16, 1.0), false)
		if opponent_hero_target_badge_label != null and is_instance_valid(opponent_hero_target_badge_label):
			opponent_hero_target_badge_label.text = _hero_attack_target_badge_text()
		if opponent_hero_target_badge != null and is_instance_valid(opponent_hero_target_badge):
			var badge_accent = Color(1.0, 0.52, 0.22, 1.0) if vanguard_blocking else (Color(1.0, 0.32, 0.26, 1.0) if can_attack_hero or recommended_hero_target else Color(0.72, 0.18, 0.16, 1.0))
			opponent_hero_target_badge.add_theme_stylebox_override("panel", _make_modern_style(Color(0.13, 0.045, 0.05, 0.96) if can_attack_hero or recommended_hero_target else Color(0.08, 0.1, 0.13, 0.92), badge_accent, 2 if can_attack_hero or recommended_hero_target else 1, 6, 5))
	if end_turn_button != null:
		var phase := _turn_action_state()
		end_turn_button.disabled = bool(phase.disabled)
		end_turn_button.text = String(phase.text)
		end_turn_button.tooltip_text = String(phase.hint)
		_style_end_turn_action_button(end_turn_button, bool(phase.exhausted))
		end_turn_button.modulate = Color.WHITE

func _battle_phase_state() -> Dictionary:
	return PRESENTATION.phase_state(game_over, current_player == "player", input_locked)

func _turn_action_state() -> Dictionary:
	var phase := _battle_phase_state()
	if phase.disabled:
		return phase
	if not pending_action.is_empty():
		return {"text": "선택 취소", "hint": "카드와 마나를 소비하지 않고 돌아갑니다", "disabled": false, "exhausted": false}
	if selected_attacker >= 0:
		return {"text":"선택 취소", "hint":"공격하지 않고 아군 선택을 취소합니다", "disabled":false, "exhausted":false}
	var available := not _ready_player_attacker_indexes().is_empty() or _can_use_race_power()
	for card in player.hand:
		available = available or _can_play_card(player, card, "player")
	return {"text": "내 턴 · 턴 종료" if available and not _is_mobile_battle_layout() else "턴 종료", "hint": "카드 사용과 공격을 자유롭게 섞을 수 있습니다" if available else "사용 가능한 카드·공격·필살기가 없습니다", "disabled": false, "exhausted": not available}

func _refresh_ui() -> void:
	if is_instance_valid(battle_fx_layer):
		battle_fx_layer.set_meta("reduced_effects", _minimal_battle_fx())
	if battle_fx_layer != null and is_instance_valid(battle_fx_layer) and not is_dragging_hand_card:
		battle_fx_layer.clear_drag_target_line()
	_ensure_battle_unit_ids()
	_hide_hover_popup()
	_refresh_timer_label()
	_refresh_status_labels()
	_refresh_battle_dashboard()
	_refresh_action_buttons()
	if is_instance_valid(landscape_view):
		landscape_view.refresh_labels()
	_update_adaptive_battle_music()
	if bool(main.get_meta("disable_battle_ui_rerender", false)):
		return
	if opponent_field_box != null:
		var next_opponent_signature: String = _field_signature(opponent, false)
		if next_opponent_signature != opponent_field_signature:
			_render_field(opponent_field_box, opponent, false)
			opponent_field_signature = next_opponent_signature
	if player_field_box != null:
		var next_player_signature: String = _field_signature(player, true)
		if next_player_signature != player_field_signature:
			_render_field(player_field_box, player, true)
			player_field_signature = next_player_signature
	if hand_box != null:
		var next_signature: String = _hand_signature()
		var layout_width: float = hand_box.size.x
		if next_signature != hand_render_signature:
			_render_hand()
			hand_render_signature = next_signature
		elif absf(layout_width - last_hand_layout_width) > 2.0:
			_layout_hand_cards()
	var next_deck_signature: String = _deck_signature()
	if next_deck_signature != deck_render_signature:
		_render_battle_deck()
		deck_render_signature = next_deck_signature

func rebuild_layout() -> void:
	if is_instance_valid(landscape_view):
		landscape_view.cancel_focus()
		landscape_view.close_detail()
	var timer_was_running: bool = turn_timer != null and is_instance_valid(turn_timer) and not turn_timer.is_stopped()
	var timer_left: float = float(turn_timer.time_left) if timer_was_running else 0.0
	var saved_log: String = "" if log_label == null or not is_instance_valid(log_label) else log_label.text
	var show_details: bool = bool(battle_detail_visible)
	main._clear_screen()
	_build_battle_ui()
	battle_detail_visible = show_details
	if detail_panel != null and is_instance_valid(detail_panel):
		detail_panel.visible = show_details
	if log_label != null and is_instance_valid(log_label):
		log_label.text = saved_log
	turn_timer.stop()
	_init_status_trackers()
	_refresh_ui()

func start_battle() -> void:
	leaving_battle = false
	main.active_screen = "battle"
	main._clear_screen()
	var enemy: Dictionary = main.current_run.get("active_enemy", {})
	if enemy.is_empty():
		main._show_map()
		return
	var snapshot: Dictionary = main.current_run.get("battle_snapshot", {})
	if not snapshot.is_empty():
		_restore_battle_snapshot(snapshot)
		return
	battle_tier = String(enemy.get("tier", "normal"))
	player = _new_side(main._current_race_hero_name(), main.card_db.build_deck_from_ids(main.current_run.get("deck_ids", [])), int(main.current_run.get("hp", 50)), int(main.current_run.get("max_hp", 50)))
	opponent = _new_side(String(enemy.get("name", "적")), main.card_db.build_deck_from_ids(enemy.get("deck_ids", [])), int(enemy.get("base_hp", 20)), int(enemy.get("base_hp", 20)))
	var enemy_vanguard := _deploy_enemy_vanguard(enemy)
	if main.Onboarding.first_battle(main.current_run) and not opponent.field.is_empty():
		opponent.field[0]["attack"] = 1
		opponent.field[0]["health"] = 1
		opponent.field[0]["max_health"] = 1
	if main._lesson_stage() == 2:
		var chosen_equipment := String(main.current_run.get("lesson_equipment_id", ""))
		for i in range(player.deck.size()):
			if String(player.deck[i].get("type", "")) == "equipment" and (chosen_equipment.is_empty() or String(player.deck[i].get("id", "")) == chosen_equipment):
				var equipment: Dictionary = player.deck.pop_at(i)
				player.deck.append(equipment)
				break
	if Experience.is_v2(main.current_run):
		Experience.arrange_opening(player.deck, main.current_run)
	_draw_cards(player, START_HAND)
	_draw_cards(opponent, mini(START_HAND, opponent.deck.size()))
	_reset_battle_state()
	_build_battle_ui()
	main.relic_service.on_battle_start(main.current_run, player, battle_state)
	_spawn_build_token()
	player.health = int(main.current_run.get("hp", player.health))
	_add_log("%s 전투 시작. 적 영웅 체력을 0으로 만드세요." % _node_type_name(String(main.run_store.current_node(main.current_run).get("type", "battle"))))
	if not enemy_vanguard.is_empty():
		_add_log("적 선봉 %s 등장: 첫 처치 마나 +1, 남은 피해는 영웅에게 돌파" % String(enemy_vanguard.get("name", "유닛")))
	_init_status_trackers()
	_refresh_ui()
	if not enemy_vanguard.is_empty() and not _should_skip_timed_battle_fx():
		_play_slot_pop_feedback(_field_slot_for(opponent, 0), "선봉 등장", Color(1.0, 0.42, 0.28, 1.0))
	await _start_turn(player, true)


func _add_log(message: String) -> void:
	if log_label == null:
		return
	var current_lines = log_label.text.split("\n", false)
	var output: Array[String] = ["[color=#F2C96B][b]•[/b][/color] %s" % _escape_rich_text(message)]
	var max_lines = 18
	var limit: int = min(current_lines.size(), max_lines - 1)
	for i in range(limit):
		output.append(String(current_lines[i]))
	log_label.text = "\n".join(output)

func _shake_screen(intensity: float, duration: float) -> void:
	if _minimal_battle_fx(): return
	if _is_landscape_phone(): return
	if main.root_scroll == null or not is_instance_valid(main.root_scroll):
		return
	var root_offsets := Vector4(
		main.root_scroll.offset_left,
		main.root_scroll.offset_top,
		main.root_scroll.offset_right,
		main.root_scroll.offset_bottom
	)
	var modal_offsets := Vector4(
		main.modal_layer.offset_left,
		main.modal_layer.offset_top,
		main.modal_layer.offset_right,
		main.modal_layer.offset_bottom
	)
	var apply_offset := Callable(self, "_apply_screen_shake_offset").bind(root_offsets, modal_offsets)
	var tween = main.create_tween()
	var current_offset := Vector2.ZERO
	# Moving both anchored edges keeps impact shake from resizing the viewport.
	for i in range(maxi(1, int(duration * 20.0))):
		var next_offset := Vector2(randf_range(-intensity, intensity), randf_range(-intensity, intensity))
		tween.tween_method(apply_offset, current_offset, next_offset, 0.05)
		current_offset = next_offset
	tween.tween_method(apply_offset, current_offset, Vector2.ZERO, 0.05)


func _apply_screen_shake_offset(offset: Vector2, root_offsets: Vector4, modal_offsets: Vector4) -> void:
	if main.root_scroll != null and is_instance_valid(main.root_scroll):
		main.root_scroll.offset_left = root_offsets.x + offset.x
		main.root_scroll.offset_top = root_offsets.y + offset.y
		main.root_scroll.offset_right = root_offsets.z + offset.x
		main.root_scroll.offset_bottom = root_offsets.w + offset.y
	if main.modal_layer != null and is_instance_valid(main.modal_layer):
		main.modal_layer.offset_left = modal_offsets.x + offset.x
		main.modal_layer.offset_top = modal_offsets.y + offset.y
		main.modal_layer.offset_right = modal_offsets.z + offset.x
		main.modal_layer.offset_bottom = modal_offsets.w + offset.y


func _play_sfx(sfx_name: String) -> void:
	var root = Engine.get_main_loop().current_scene
	if root and root.get("audio_manager") != null:
		root.audio_manager.play_sound(sfx_name)

func _update_adaptive_battle_music() -> void:
	if game_over or battle_finished or main.active_screen != "battle":
		return
	var root = Engine.get_main_loop().current_scene
	if root and root.get("audio_manager") != null and root.audio_manager.has_method("set_battle_music_state"):
		root.audio_manager.set_battle_music_state(_battle_music_state())

func _stop_battle_music() -> void:
	var root = Engine.get_main_loop().current_scene
	if root and root.get("audio_manager") != null and root.audio_manager.has_method("stop_battle_music"):
		root.audio_manager.stop_battle_music()

func _battle_music_state() -> Dictionary:
	if game_over or battle_finished:
		return {"mode": "base"}
	var player_health := int(player.get("health", 0))
	var player_max_health: int = maxi(1, int(player.get("max_health", player_health)))
	var opponent_health := int(opponent.get("health", 0))
	var opponent_max_health: int = maxi(1, int(opponent.get("max_health", opponent_health)))
	var player_low_hp := player_health <= maxi(5, int(ceil(float(player_max_health) * 0.3)))
	var enemy_low_hp := opponent_health <= maxi(3, int(ceil(float(opponent_max_health) * 0.25)))
	var can_win_now := _has_immediate_hero_lethal()
	var incoming_damage := _incoming_enemy_attack_damage()
	var pressure := current_player == "opponent" or incoming_damage >= maxi(3, int(ceil(float(player_health) * 0.45))) or battle_tier == "boss"
	var mode := "base"
	if player_low_hp:
		mode = "low_hp"
	elif can_win_now or enemy_low_hp:
		mode = "lethal"
	elif pressure:
		mode = "tension"
	return {
		"mode": mode,
		"player_low_hp": player_low_hp,
		"enemy_low_hp": enemy_low_hp,
		"lethal": can_win_now,
		"incoming_damage": incoming_damage,
		"boss": battle_tier == "boss",
	}

func _has_immediate_hero_lethal() -> bool:
	if _enemy_vanguard_blocks_hero():
		return false
	if String(_recommended_action_state().get("outcome", "")) == "victory":
		return true
	for unit in player.get("field", []):
		if not bool(Dictionary(unit).get("can_attack", false)):
			continue
		if int(opponent.get("health", 0)) <= _predict_hero_attack_damage(Dictionary(unit), player, false):
			return true
	for card in player.get("hand", []):
		var card_dict: Dictionary = card
		if not _can_play_card(player, card_dict, "player"):
			continue
		if _direct_damage_preview(card_dict) >= int(opponent.get("health", 0)):
			return true
	return false

func _incoming_enemy_attack_damage() -> int:
	var total := 0
	for unit in opponent.get("field", []):
		var unit_dict: Dictionary = unit
		if bool(unit_dict.get("can_attack", false)) or current_player == "opponent":
			total += maxi(0, int(unit_dict.get("attack", 0)))
	return total

func _apply_damage_juice(old_p_hp: int, old_o_hp: int) -> void:
	if int(player.health) < old_p_hp:
		_flash_and_shake(player_info, Color(1.0, 0.2, 0.2, 1.0))
		_flash_and_shake(player_hero_hp_label, Color(1.0, 0.2, 0.2, 1.0))
		if int(hero_impact_expected_hp.get("player", old_p_hp)) != int(player.health): _play_sfx("hit")
	elif int(player.health) > old_p_hp:
		_flash_and_shake(player_info, Color(0.2, 1.0, 0.2, 1.0))
		_flash_and_shake(player_hero_hp_label, Color(0.2, 1.0, 0.2, 1.0))
		_play_sfx("heal")
		_play_heal_fx(true, int(player.health) - old_p_hp)

	if int(opponent.health) < old_o_hp:
		_flash_and_shake(opponent_info, Color(1.0, 0.2, 0.2, 1.0))
		_flash_and_shake(enemy_hero_hp_label, Color(1.0, 0.2, 0.2, 1.0))
		if int(hero_impact_expected_hp.get("opponent", old_o_hp)) != int(opponent.health): _play_sfx("hit")
	elif int(opponent.health) > old_o_hp:
		_flash_and_shake(opponent_info, Color(0.2, 1.0, 0.2, 1.0))
		_flash_and_shake(enemy_hero_hp_label, Color(0.2, 1.0, 0.2, 1.0))
		_play_sfx("heal")
		_play_heal_fx(false, int(opponent.health) - old_o_hp)
	hero_impact_expected_hp.clear()

func _play_heal_fx(is_player_target: bool, amount: int) -> void:
	if _should_skip_timed_battle_fx() or not is_instance_valid(battle_fx_layer):
		return
	var target := _hero_target_for_player(is_player_target)
	battle_fx_layer.play_heal(target)
	_spawn_floating_text(target, "+%d" % amount, Color(0.35, 1.0, 0.66), 42, 0.9, Vector2.ZERO)

func _flash_and_shake(node, color: Color) -> void:
	if node == null or not is_instance_valid(node) or not (node is Control):
		return
	var control := node as Control
	var tween = control.create_tween()
	var orig_pos = control.position
	var orig_modulate = control.modulate
	control.modulate = color
	tween.tween_property(control, "modulate", orig_modulate, 0.3)
	for i in range(4):
		tween.parallel().tween_property(control, "position", orig_pos + Vector2(randf_range(-8, 8), randf_range(-8, 8)), 0.05)
	tween.tween_property(control, "position", orig_pos, 0.05)

func _ensure_battle_unit_ids() -> void:
	var next_id := int(battle_state.get("next_battle_unit_id", 1))
	var used := {}
	for side in [player, opponent]:
		for unit in side.get("field", []):
			next_id = maxi(next_id, int(unit.get("battle_unit_id", 0)) + 1)
	for side in [player, opponent]:
		for unit in side.get("field", []):
			var id := int(unit.get("battle_unit_id", 0))
			if id <= 0 or used.has(id):
				id = next_id
				next_id += 1
				unit["battle_unit_id"] = id
			used[id] = true
	battle_state["next_battle_unit_id"] = next_id

func _ally_index_by_id(id: int) -> int:
	if id < 0:
		return -1
	for i in range(player.field.size()):
		if int(player.field[i].get("battle_unit_id", -2)) == id and int(player.field[i].get("health", 0)) > 0:
			return i
	return -1

func _requires_ally_target(card: Dictionary) -> bool:
	if card.get("target", "") == "ally": return true
	var id := _base_card_id(String(card.get("id", "")))
	return (String(card.get("type", "")) == "equipment" and id != "royal_standard") or id == "corpse_explosion"

func _begin_ally_selection(action: Dictionary) -> void:
	_ensure_battle_unit_ids()
	pending_action = action.duplicate(true)
	selected_attacker = -1
	player_field_signature = ""
	_refresh_ui()
	for i in range(player.field.size()):
		_spawn_target_glow(_field_slot_for(player, i), Color(0.4, 1.0, 0.7), 0.42)
	await _focus_battle_targets([_focus_unit(player, 0)])

func _cancel_ally_selection() -> void:
	pending_action.clear()
	selected_hand_slot = -1
	player_field_signature = ""
	_clear_card_board_preview()
	_refresh_ui()

func _confirm_ally_target(id: int) -> void:
	if pending_action.is_empty() or _ally_index_by_id(id) < 0 or _is_player_input_locked():
		return
	var action := pending_action.duplicate(true)
	if String(action.get("kind", "")) == "power":
		_on_race_power_pressed(id)
		return
	for i in range(player.hand.size()):
		var card: Dictionary = player.hand[i]
		if int(card.get("_hand_slot", i)) == int(action.get("hand_slot", -1)) and String(card.get("id", "")) == String(action.get("card_id", "")):
			await _on_hand_card_pressed(i, id)
			return
	_cancel_ally_selection()

func _combo_card_preview(card: Dictionary) -> String:
	if main._lesson_stage() < 2:
		return "마나를 사용해 아군을 소환하세요. 소환한 다음 턴부터 공격할 수 있습니다."
	var tags := _combo_candidate_tags(card)
	var current := String(battle_state.get("combo_tag", ""))
	var streak := int(battle_state.get("combo_streak", 0))
	if tags.is_empty():
		return "연계 중단" if streak > 0 else "활성 연계 태그 없음"
	var keeps := not current.is_empty() and tags.has(current)
	var next_tag := current if keeps else String(tags[0])
	var next_streak := streak + 1 if keeps else 1
	var names := {"fire": "추가 화염 피해", "draw": "드로우 +1", "death": "적 영웅 피해", "buff": "선봉 성장", "low_hp": "영웅 회복", "summon": "마지막 유닛 즉시 공격"}
	var result := "%s · %d연계" % ["연계 유지" if keeps else ("연계 전환" if streak > 0 else "연계 시작"), next_streak]
	if next_streak >= 2:
		result += " · " + String(names.get(next_tag, ""))
	if main._lesson_stage() >= 4 and next_streak >= 3 and not bool(battle_state.get("combo_finisher_used", false)):
		result += " · 피니시!"
	return result

func _record_lesson_action(action: String) -> void:
	if not bool(main.current_run.get("guided_run", false)) or int(main.current_run.get("act", 1)) != 1 or int(main.current_run.get("current_node_index", 0)) != 2:
		return
	var actions: Dictionary = main.current_run.get("lesson_actions", {})
	actions[action] = true
	main.current_run["lesson_actions"] = actions

func _equipment_lesson_guidance() -> String:
	if not bool(main.current_run.get("guided_run", false)) or int(main.current_run.get("act", 1)) != 1 or int(main.current_run.get("current_node_index", 0)) != 2 or int(main.current_run.get("lesson_resume_stage", 0)) >= 3:
		return ""
	var actions: Dictionary = main.current_run.get("lesson_actions", {})
	if not bool(actions.get("equipped", false)):
		if player.field.is_empty():
			return "먼저 유닛 한 명을 소환하세요. 장비는 전장에 있는 아군에게 사용합니다."
		for card in player.hand:
			if String(card.get("type", "")) == "equipment":
				if main.relic_service.modify_card_cost(main.current_run, battle_state, card, "player") > int(player.mana):
					return "장비를 쓸 마나가 부족합니다. 공격을 마치고 턴을 넘기면 마나가 채워집니다."
				return "%s을 누른 뒤 강화할 아군을 고르세요. 대상을 고르기 전에는 취소할 수 있어요." % String(card.get("name", "장비"))
		return "장비는 손패에 들어왔을 때 사용할 수 있습니다. 지금은 소환과 공격을 이어가세요."
	if not bool(actions.get("combo", false)):
		if player.field.size() >= MAX_FIELD:
			return "장비 장착 완료! 전장이 가득 찼습니다. 공격으로 자리를 만든 뒤 유닛 두 장을 이어 쓰면 2연계가 됩니다."
		return "장비 장착 완료! 한 턴에 유닛 두 장을 이어 쓰면 소환 2연계가 됩니다. 중간에 다른 카드를 쓰면 끊길 수 있어요."
	return "장비와 2연계를 모두 사용했습니다! 배운 방법으로 적 영웅을 쓰러뜨리세요."

func _record_strategy_metric(key: String) -> void:
	var metrics: Dictionary = battle_state.get("strategy_metrics", {})
	metrics[key] = int(metrics.get(key, 0)) + 1
	battle_state["strategy_metrics"] = metrics

func _make_reference_hero(side: Dictionary, hero_art: int, enemy_target: bool) -> Control:
	var hero: Button = main.ui.make_button("")
	hero.custom_minimum_size = Vector2(248, 136)
	hero.focus_mode = Control.FOCUS_NONE
	var accent := Color(0.88, 0.22, 0.29) if enemy_target else Color(0.18, 0.63, 0.92)
	var surface := _make_modern_style(Color(0.02, 0.028, 0.045, 0.32), Color(accent, 0.25), 0, 6, 0)
	hero.add_theme_stylebox_override("normal", surface)
	hero.add_theme_stylebox_override("hover", surface)
	hero.add_theme_stylebox_override("pressed", surface)
	if enemy_target:
		hero.pressed.connect(Callable(self, "_attack_opponent_hero"))
		hero_attack_button = hero
		opponent_hero_target = hero
	else:
		player_hero_target = hero
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	row.add_theme_constant_override("separation", 10)
	hero.add_child(row)
	var art := _make_battle_hero_art(hero_art, Vector2(88, 136), enemy_target)
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	row.add_child(art)
	var info := VBoxContainer.new()
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 7)
	row.add_child(info)
	var name_label: Label = main._make_label(String(side.get("name", "")), 16, Color(0.97, 0.95, 0.89))
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info.add_child(name_label)
	var hp: Label = main._make_label("HP %d / %d" % [side.health, side.max_health], 15, accent.lightened(0.4))
	hp.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info.add_child(hp)
	var bar := ProgressBar.new()
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 10)
	bar.max_value = int(side.max_health)
	bar.value = int(side.health)
	bar.add_theme_stylebox_override("background", _make_modern_style(Color(0.02, 0.025, 0.04), Color(0.15, 0.19, 0.25), 1, 4, 0))
	var fill := _make_modern_style(accent, accent.lightened(0.2), 1, 4, 0)
	fill.shadow_color = Color(accent, 0.3)
	fill.shadow_size = 5
	bar.add_theme_stylebox_override("fill", fill)
	info.add_child(bar)
	reference_health_bars["enemy" if enemy_target else "player"] = bar
	if enemy_target:
		opponent_hero_target_hp_label = hp
		var badge := _make_battle_badge(_hero_attack_target_badge_text(), Color(0.08, 0.035, 0.04, 0.7), accent, 11)
		info.add_child(badge)
		opponent_hero_target_badge = badge
		opponent_hero_target_badge_label = badge.get_meta("text_label") as Label
	else:
		player_hero_target_hp_label = hp
		reference_mana_label = main._make_label("", 13, Color(0.3, 0.76, 1.0))
		reference_mana_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		info.add_child(reference_mana_label)
	_ignore_field_decoration_input(row)
	return hero

# Optional run data: old saves derive their next prompt from the live board.
func _record_first_play_action(action: String) -> void:
	if not main.Onboarding.first_battle(main.current_run):
		return
	var actions: Dictionary = main.current_run.get("first_play_actions", {})
	actions[action] = true
	main.current_run["first_play_actions"] = actions

func _first_play_guidance() -> String:
	if _is_player_input_locked():
		return "상대 행동이 끝나면 직접 조작할 수 있습니다."
	var state: Dictionary = _recommended_action_state()
	if Experience.first_battle(main.current_run):
		var payoff := String(main.current_run.get("intro_payoff", ""))
		if state.has("intro_guidance"):
			return String(state.intro_guidance)
		if not payoff.is_empty() and String(state.get("kind", "")).contains("attack"):
			return payoff + " · 공격 가능한 아군으로 마무리하세요"
	match String(state.get("kind", "wait")):
		"play_card":
			var index: int = int(state.get("card_index", -1))
			var card: Dictionary = player.hand[index] if index >= 0 and index < player.hand.size() else {}
			var action: String = "소환" if card.get("type", "") == "unit" else "사용"
			var name: String = String(card.get("name", "카드"))
			if _uses_touch_hand_selection() and not _is_landscape_phone():
				return "손패의 %s 카드를 눌러 확인한 뒤 다시 눌러 %s하세요." % [name, action]
			return "손패의 %s 카드를 눌러 %s하세요." % [name, action]
		"hero_attack_direct":
			return "선봉을 처치했습니다: 공격 가능한 아군을 선택해 영웅을 노리세요." if main.current_run.get("first_play_actions", {}).get("vanguard_defeated", false) else "공격 가능한 아군을 눌러 선택하세요."
		"unit_attack_direct":
			return "공격 가능한 아군을 눌러 선택하세요."
		"unit_attack_selected":
			var target_index: int = int(state.get("target_index", -1))
			var target_name: String = String(opponent.field[target_index].get("name", "적 유닛")) if target_index >= 0 and target_index < opponent.field.size() else "적 유닛"
			return "%s 카드를 누르세요: 살아남은 적만 반격합니다." % target_name
		"hero_attack_selected":
			return "적 영웅을 눌러 직접 피해를 주세요."
		"select_target":
			return "강조된 아군을 누르세요: 취소 버튼으로 선택을 되돌릴 수 있습니다."
		"end_turn":
			for unit: Dictionary in player.field:
				if String(unit.get("attack_wait_reason", "")) == "summoned":
					return "소환한 유닛은 다음 턴부터 공격합니다: 턴 종료를 누르세요."
			return "아군이 공격을 마쳤습니다: 턴 종료를 누르세요." if not player.field.is_empty() else "지금 가능한 행동이 없습니다: 턴 종료를 누르세요."
	return "상대 행동이 끝날 때까지 기다리세요."

func _show_first_play_help(state: Dictionary) -> void:
	var target: Control = null
	var focus_target: Dictionary = {}
	match String(state.get("kind", "wait")):
		"race_power":
			target = race_power_button
		"play_card":
			var index := int(state.get("card_index", -1))
			if index >= 0 and index < player.hand.size():
				target = _hand_card_control(int(player.hand[index].get("_hand_slot", index)))
				if target != null and hand_scroll != null:
					hand_scroll.ensure_control_visible(target)
		"hero_attack_direct", "unit_attack_direct":
			target = _field_slot_for(player, int(state.get("attacker_index", -1)))
			focus_target = _focus_unit(player, int(state.get("attacker_index", -1)))
		"unit_attack_selected":
			target = _field_slot_for(opponent, int(state.get("target_index", -1)))
			focus_target = _focus_unit(opponent, int(state.get("target_index", -1)))
		"hero_attack_selected":
			target = opponent_hero_target
			focus_target = {"player": false, "hero": true}
		"end_turn":
			target = end_turn_button
	if not focus_target.is_empty() and is_instance_valid(landscape_view):
		# Help is an explicit request to reveal a control, even with auto-focus off.
		await _focus_battle_targets([focus_target], true)
		if leaving_battle or not is_instance_valid(landscape_view):
			return
		target = landscape_view.resolve_focus(focus_target)
	if target != null and is_instance_valid(target):
		_spawn_target_glow(target, Color(1.0, 0.82, 0.3), 0.72)

func _intro_action_state() -> Dictionary:
	if not Experience.first_battle(main.current_run) or not String(main.current_run.get("intro_payoff", "")).is_empty():
		return {}
	var played: Array = main.current_run.get("intro_cards_played", [])
	var desired := ""
	var use_power := false
	var hint := ""
	match main._current_race_id():
		"human":
			desired = "militia" if played.count("militia") < 2 else ""
			use_power = desired.is_empty()
			hint = "민병대를 이어 소환하세요 · 두 번째 소환은 바로 공격합니다"
		"elf":
			use_power = not bool(battle_state.get("race_power_used", false))
			if not played.has("forest_archer"): desired = "forest_archer"
			elif not played.has("elven_insight"): desired = "elven_insight"
			else: desired = "gale_shot"
			hint = "숲의 궁수 → 엘프의 통찰 → 질풍 사격 · 세 번째 카드의 사격 강화"
		"undead":
			desired = "bone_soldier" if not played.has("bone_soldier") else ""
			use_power = desired.is_empty()
			hint = "해골 병사를 소환하세요 · 희생하면 사망 피해와 부활이 생깁니다"
	if use_power and _can_use_race_power():
		return {"kind": "race_power", "intro_guidance": "필살기를 직접 누르세요 · " + String(main._current_race_meta().get("power_text", ""))}
	for i in range(player.hand.size()):
		var card: Dictionary = player.hand[i]
		if String(card.get("id", "")) == desired and _can_play_card(player, card, "player"):
			return {"kind": "play_card", "card_index": i, "intro_guidance": hint}
	return {}

func _update_intro_payoff() -> void:
	if not Experience.first_battle(main.current_run) or not String(main.current_run.get("intro_payoff", "")).is_empty():
		return
	var played: Array = main.current_run.get("intro_cards_played", [])
	var text := ""
	match main._current_race_id():
		"human":
			if played.count("militia") >= 2 and bool(battle_state.get("race_power_used", false)):
				text = "소환 연계로 즉시 공격 · 왕국의 집결로 군단 강화!"
		"elf":
			if bool(main.current_run.get("intro_gale_success", false)):
				text = "세 번째 카드로 질풍 사격 강화 · 드로우 연계 성공!"
		"undead":
			if played.has("bone_soldier") and bool(battle_state.get("race_power_used", false)) and bool(battle_state.get("necromancer_ring_used", false)):
				text = "희생으로 영웅 피해 · 사령술사의 반지로 즉시 부활!"
	if not text.is_empty():
		main.current_run["intro_payoff"] = text
		_add_log(text)
		_show_interaction_hint(text)

func _focus_battle_targets(targets: Array, manual: bool = false) -> void:
	var session = presentation
	if session.disposed or not is_instance_valid(landscape_view): return
	# The native-release wait belongs to phone input, not the shared board layout.
	# Finish Android's native release before deciding whether a finger is held.
	if _is_landscape_phone():
		await main.get_tree().process_frame
	await session.focus(targets, false, manual)

func _focus_unit(side: Dictionary, index: int) -> Dictionary:
	if index < 0 or index >= side.field.size():
		return {"player": side == player, "hero": true}
	return {"player": side == player, "unit_id": int(side.field[index].get("battle_unit_id", -1))}

func _focus_card_action(card: Dictionary, ally: bool, target_id: int = -1) -> void:
	if not is_instance_valid(landscape_view): return
	var id := _base_card_id(String(card.get("id", "")))
	if id in ["elven_insight", "nature_communion", "dark_bargain", "mana_surge", "ancient_oath"]: return
	if target_id >= 0:
		await _focus_battle_targets([{"player": ally, "unit_id": target_id}])
		return
	if id == "royal_support":
		var owner: Dictionary = player if ally else opponent
		for i in range(owner.field.size()):
			if String(owner.field[i].get("race", "")) == "인간":
				await _focus_battle_targets([_focus_unit(owner, i)])
				return
		return
	var target := _card_action_target(card, ally)
	var descriptor := {"player": ally, "hero": true}
	for is_ally in [true, false]:
		if target == _hero_target_for_player(is_ally):
			descriptor = {"player": is_ally, "hero": true}
		for i in range(5):
			if target == _card_action_field_slot(is_ally, i):
				var side: Dictionary = player if is_ally else opponent
				descriptor = _focus_unit(side, i) if i < side.field.size() else {"player": is_ally, "slot": i}
	await _focus_battle_targets([descriptor])

func _execute_player_hero_attack(index: int) -> void:
	interaction_hint_until = 0
	var gesture: int = presentation.interaction_generation
	if await attack_executor.execute("player", _unit_id_at(player, index), {"kind": "hero"}):
		presentation.return_to_allies(gesture)

func _execute_player_unit_attack(attacker_index: int, target_index: int) -> void:
	interaction_hint_until = 0
	var gesture: int = presentation.interaction_generation
	if await attack_executor.execute("player", _unit_id_at(player, attacker_index), {"kind": "unit", "id": _unit_id_at(opponent, target_index)}):
		presentation.return_to_allies(gesture)

func _combat(attacker_side: Dictionary, defender_side: Dictionary, attacker_index: int, defender_index: int) -> void:
	await attack_executor.execute("player" if attacker_side == player else "opponent", _unit_id_at(attacker_side, attacker_index), {"kind": "unit", "id": _unit_id_at(defender_side, defender_index)})

func _run_ai_hero_attack(index: int) -> void:
	await attack_executor.execute("opponent", _unit_id_at(opponent, index), {"kind": "hero"})

func _unit_id_at(side: Dictionary, index: int) -> int:
	_ensure_battle_unit_ids()
	return int(side.field[index].get("battle_unit_id", -1)) if index >= 0 and index < side.field.size() else -1

func _on_hand_card_pressed(index: int, target_unit_id: int = -1, confirmed: bool = false) -> void:
	if leaving_battle: return
	inflight_actions += 1
	await _work_on_hand_card_pressed(index, target_unit_id, confirmed)
	inflight_actions -= 1
	_refresh_undo_button()

func _on_race_power_pressed(target_unit_id: int = -1) -> void:
	if leaving_battle: return
	inflight_actions += 1
	await _work_on_race_power_pressed(target_unit_id)
	inflight_actions -= 1
	_refresh_undo_button()

func _on_end_turn_pressed() -> void:
	if leaving_battle: return
	inflight_actions += 1
	await _work_on_end_turn_pressed()
	inflight_actions -= 1

func _run_ai_turn() -> void:
	if leaving_battle: return
	inflight_actions += 1
	await _work_run_ai_turn()
	inflight_actions -= 1

func prepare_to_leave() -> void:
	leaving_battle = true
	presentation.dispose()
	while attack_executor.busy or inflight_actions > 0:
		await main.get_tree().process_frame
	input_locked = current_player != "player"
	_store_battle_snapshot()

func _frontier_impact(owner: Dictionary, enemy: Dictionary, card: Dictionary, amount: int, area: bool = false, hero: bool = false) -> void:
	if _should_skip_timed_battle_fx() or amount <= 0: return
	var ally: bool = owner == player
	var source := _hero_target_for_player(ally)
	var style := preload("res://src/battle/card_impact_profiles.gd").key(card)
	if style.is_empty(): return
	_play_sfx(style)
	if hero or enemy.field.is_empty():
		hero_impact_expected_hp["opponent" if ally else "player"] = int(enemy.health) - amount
		_play_attack_impact_fx(source, _hero_target_for_player(not ally), amount, false, style)
	else:
		for i in range(enemy.field.size() if area else 1):
			_play_attack_impact_fx(source, _field_slot_for(enemy, i), amount, false, style)
