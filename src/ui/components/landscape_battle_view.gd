extends Control
const CardView = preload("res://src/ui/components/card_view.gd")
const ButtonMetrics = preload("res://src/ui/styles/button_metrics.gd")
const SharedStyles = preload("res://src/ui/styles/ui_styles.gd")
const Tokens = preload("res://src/ui/styles/ui_tokens.gd")
const DetailDialog = preload("res://src/ui/components/detail_dialog.gd")
## Shared landscape board presentation. Input policy and combat remain in BattleScreen.
var battle
var session
var card_dialog: Control
var confirm_button: Button
var detail_slot := -1
var detail_target_id := -1
var confirm_in_progress := false
var hand_pointer := -2 # -1 is the mouse, nonnegative values are touch indices.
var hand_press_index := -1
var hand_press_origin := Vector2.ZERO
var unit_width := 80.0
var hand_size := Vector2(80, 112)
var hand_viewport_height := Tokens.HAND_PEEK_HEIGHT
var hero_width: float = 80.0
var rail_width: float = 120.0
var compact_board: bool = true
var field_height := 72.0
var cancel_button: Button
var undo_button: Button
var hero_bars: Array[ProgressBar] = []
var enemy_hero_hint: Label
var phase_badge: Label
var center_guidance: Label
var boss_telegraph: Label
var intent_detail: Label
var hud_hp_label: Label
var hud_gold_label: Label
var power_description: Label
# Overrides follow the existing art identity; other portraits use the default focus.
const PORTRAIT_FOCUS := {
	"trainee_swordsman": Vector2(0.5, 0.2),
	"shield_guard": Vector2(0.5, 0.2),
	"flame_swordsman": Vector2(0.5, 0.2),
	"mercenary": Vector2(0.5, 0.2),
	"bone_soldier": Vector2(0.5, 0.2),
}
var board_scroll: ScrollContainer
var lanes: VBoxContainer
var focus_pending: bool:
	get: return session.focus_pending

func setup(owner_battle, old_root: Control, action_panel: Control) -> void:
	battle = owner_battle
	session = battle.presentation
	session.attach(self)
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_PASS
	var viewport: Vector2 = battle.main._layout_viewport_size()
	compact_board = battle._is_landscape_phone()
	hero_width = 80.0 if compact_board else 112.0
	rail_width = 148.0 if compact_board else 176.0
	hand_size = Tokens.HAND_MIN_SIZE if compact_board else Vector2(132, 198)
	refresh_board_layout()
	old_root.hide()
	action_panel.hide()
	battle.main.mobile_bottom_inset = 0
	battle.main._apply_root_layout()
	var background := ColorRect.new()
	background.color = Color(Tokens.SURFACE, 0.12)
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 6)
	add_child(margin)
	var page := VBoxContainer.new()
	page.add_theme_constant_override("separation", 4)
	margin.add_child(page)
	var header_panel := PanelContainer.new()
	var header_style := StyleBoxFlat.new()
	header_style.bg_color = Color(Tokens.SURFACE, 0.3)
	header_style.content_margin_top = 0
	header_style.content_margin_bottom = 0
	header_style.content_margin_left = 8
	header_style.content_margin_right = 4
	header_panel.add_theme_stylebox_override("panel", header_style)
	page.add_child(header_panel)
	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 36
	header.add_theme_constant_override("separation", 8)
	header_panel.add_child(header)
	var heading: BoxContainer = HBoxContainer.new() if compact_board else VBoxContainer.new()
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_theme_constant_override("separation", 12 if compact_board else 0)
	header.add_child(heading)
	var title := label("전투 · " + String(battle.opponent.name), 18 if viewport.x < 800 else Tokens.FONT_TITLE)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.add_child(title)
	center_guidance = label("", Tokens.FONT_CAPTION)
	center_guidance.clip_text = true
	center_guidance.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if compact_board:
		center_guidance.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		center_guidance.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.add_child(center_guidance)
	phase_badge = label("", 14)
	phase_badge.custom_minimum_size.x = 64
	phase_badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	phase_badge.visible = not compact_board
	header.add_child(phase_badge)
	battle.reference_mana_label = label("", 18)
	battle.reference_mana_label.clip_text = true
	var run_hud := HBoxContainer.new()
	run_hud.name = "RunHud"
	run_hud.add_theme_constant_override("separation", 4)
	run_hud.size_flags_horizontal = Control.SIZE_SHRINK_END
	if not compact_board:
		hud_hp_label = hud_chip("HP %d/%d" % [int(battle.player.get("health", 0)), int(battle.player.get("max_health", 0))], Tokens.ACCENT_DANGER)
		hud_gold_label = hud_chip("골드 %d" % int(battle.main.current_run.get("gold", 0)), Tokens.ACCENT_GOLD)
		run_hud.add_child(hud_hp_label)
		run_hud.add_child(hud_gold_label)
	if not compact_board:
		header.add_child(run_hud)
	else:
		run_hud.free()
	battle.detail_toggle_button.reparent(header)
	battle.detail_toggle_button.visible = battle._uses_tutorial_guidance()
	ButtonMetrics.apply(battle.detail_toggle_button, "compact", 60)
	SharedStyles.apply_role_button(battle.detail_toggle_button, "secondary", Tokens.BORDER, Color.TRANSPARENT, 14)
	if compact_board:
		ButtonMetrics.apply(battle.detail_toggle_button, "compact", 60)
	var menu_button := action("메뉴", func():
		cancel_focus()
		battle.main._show_main_menu(), "compact")
	if compact_board:
		ButtonMetrics.apply(menu_button, "compact", 60)
	header.add_child(menu_button)
	battle.battle_guidance_label.hide()
	if battle.main.Experience.is_v2(battle.main.current_run) and battle.battle_tier == "boss":
		boss_telegraph = label("", 12 if compact_board else 14)
		boss_telegraph.name = "BossTelegraph"
		boss_telegraph.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		boss_telegraph.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		page.add_child(boss_telegraph)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(body)
	var board := VBoxContainer.new()
	board.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	board.add_theme_constant_override("separation", 4)
	body.add_child(board)
	board_scroll = ScrollContainer.new()
	board_scroll.name = "BattlefieldScroll"
	board_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	board_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	board_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	board_scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	board.add_child(board_scroll)
	lanes = VBoxContainer.new()
	lanes.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	lanes.size_flags_vertical = Control.SIZE_EXPAND_FILL
	lanes.alignment = BoxContainer.ALIGNMENT_CENTER
	lanes.add_theme_constant_override("separation", 2 if compact_board else 6)
	board_scroll.add_child(lanes)
	lane(lanes, battle.opponent_field_box, true)
	lane(lanes, battle.player_field_box, false)
	battle.main.touch_scroll_router.gesture_started.connect(_gesture_started)
	battle.main.touch_scroll_router.gesture_ended.connect(_gesture_ended)
	call_deferred("_initial_focus")
	var fx_clip := Control.new()
	fx_clip.name = "BattlefieldEffectsClip"
	fx_clip.clip_contents = true
	fx_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(fx_clip)
	battle.battle_fx_layer.reparent(fx_clip)
	board_scroll.resized.connect(func():
		fx_clip.position = board_scroll.global_position - global_position
		fx_clip.size = board_scroll.size
	)
	board_scroll.item_rect_changed.connect(func():
		fx_clip.position = board_scroll.global_position - global_position
		fx_clip.size = board_scroll.size
	)
	intent_detail = label("", 16)
	intent_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	battle.deck_list_label.get_parent().add_child(intent_detail)
	battle.hand_scroll.reparent(board)
	battle.hand_scroll.set_meta("cancel_tap_on_motion", true)
	battle.hand_scroll.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	battle.hand_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	battle.hand_scroll.clip_contents = true
	battle.hand_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	battle.hand_scroll.custom_minimum_size = Vector2(0, hand_viewport_height)
	battle.hand_scroll.size_flags_vertical = Control.SIZE_SHRINK_END
	var rail_panel := PanelContainer.new()
	rail_panel.name = "BattleActionPanel"
	rail_panel.custom_minimum_size.x = rail_width
	rail_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail_panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	body.add_child(rail_panel)
	var rail := VBoxContainer.new()
	rail.name = "BattleActionRail"
	rail.custom_minimum_size.x = rail_width - 16
	# Preserve touch target sizes when safe-area insets leave little vertical room.
	rail.add_theme_constant_override("separation", 2 if compact_board and viewport.y < 370 else 6)
	rail_panel.add_child(rail)
	var rail_space := Control.new()
	rail_space.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(rail_space)
	battle.reference_mana_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rail.add_child(battle.reference_mana_label)
	battle.recommended_action_button.reparent(header)
	ButtonMetrics.apply(battle.recommended_action_button, "compact", 84 if compact_board else 100)
	battle.recommended_action_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	for button in [battle.race_power_button]:
		button.reparent(rail)
		ButtonMetrics.apply(button, "multiline", rail_width)
	power_description = label("", 13 if compact_board else 14)
	power_description.name = "RacePowerDescription"
	power_description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	power_description.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	power_description.add_theme_color_override("font_color", Tokens.TEXT_SECONDARY)
	rail.add_child(power_description)
	var hand_actions := HBoxContainer.new()
	hand_actions.add_theme_constant_override("separation", 4)
	rail.add_child(hand_actions)
	var sort_hand_button := action("정리", Callable(battle, "_sort_hand_cards"), "compact")
	sort_hand_button.name = "SortHandButton"
	sort_hand_button.tooltip_text = "같은 카드를 묶고 비용순으로 손패를 정렬합니다."
	ButtonMetrics.apply(sort_hand_button, "compact", 54)
	sort_hand_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_actions.add_child(sort_hand_button)
	undo_button = action("되돌리기", func(): battle._undo_last_action.call_deferred(), "compact")
	undo_button.name = "UndoBattleAction"
	undo_button.tooltip_text = "턴마다 한 번 마지막 행동을 되돌립니다."
	ButtonMetrics.apply(undo_button, "compact", 74)
	undo_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hand_actions.add_child(undo_button)
	battle.end_turn_button.reparent(rail)
	ButtonMetrics.apply(battle.end_turn_button, "action", rail_width)
	battle.end_turn_button.custom_minimum_size.y = Tokens.BUTTON_HEIGHT_SM + Tokens.SPACE_XS
	cancel_button = action("선택 취소", _cancel_selection, "compact")
	rail.add_child(cancel_button)
	rail.move_child(cancel_button, rail.get_child_count() - 2)
	cancel_button.custom_minimum_size.x = 104 if compact_board else 120
	if compact_board:
		ButtonMetrics.apply(cancel_button, "compact", 104)

func refresh_board_layout() -> void:
	var viewport: Vector2 = battle.main._layout_viewport_size()
	var targeting: bool = battle.selected_attacker >= 0 or not battle.pending_action.is_empty()
	var next_hand_height: float = Tokens.HAND_TARGETING_HEIGHT if targeting else Tokens.HAND_PEEK_HEIGHT
	if not compact_board: next_hand_height = hand_size.y + 24
	if compact_board:
		var scrollbar_height: float = battle.hand_scroll.get_h_scroll_bar().get_combined_minimum_size().y
		hand_size.y = minf(Tokens.HAND_MIN_SIZE.y, next_hand_height - scrollbar_height - 2.0 * Tokens.SPACE_XS)
	var next_height := clampf(floorf((viewport.y - next_hand_height - 92) / 2.0), 44, Tokens.PHONE_FIELD_MAX_SIZE.y) if compact_board else clampf(floorf((viewport.y - hand_size.y - 160) / 2.0), 128, 230)
	var next_width := minf(Tokens.PHONE_FIELD_MAX_SIZE.x, floorf((viewport.x - rail_width - hero_width - 46) / 5.0)) if compact_board else minf(156, floorf((viewport.x - rail_width - 48 - hero_width - 32) / 5.0))
	if is_equal_approx(next_hand_height, hand_viewport_height) and is_equal_approx(next_height, field_height) and is_equal_approx(next_width, unit_width): return
	hand_viewport_height = next_hand_height
	field_height = next_height
	unit_width = next_width
	if is_instance_valid(battle.hand_scroll): battle.hand_scroll.custom_minimum_size.y = hand_viewport_height
	if is_instance_valid(lanes):
		for enemy in [true, false]:
			var panel: Control = lanes.get_node("EnemyLane" if enemy else "AllyLane")
			var row: HBoxContainer = panel.get_child(0)
			var height := field_height + (22 if compact_board else 42) if enemy else field_height
			row.custom_minimum_size.y = height
			row.get_node("HeroAnchor").custom_minimum_size.y = field_height
			(battle.opponent_field_box if enemy else battle.player_field_box).custom_minimum_size.y = height
	# Geometry is presentation-only; existing renderers recreate the five slots.
	battle.opponent_field_signature = ""
	battle.player_field_signature = ""
	battle.hand_render_signature = ""

func surface_style(accent: Color) -> StyleBox:
	return SharedStyles.make_textured_panel_style(Tokens.SURFACE_RAISED, accent, 0, accent == Tokens.ACCENT_GOLD)

func label(value: String, font_size: int = 16) -> Label:
	var result := Label.new()
	result.text = value
	result.add_theme_font_size_override("font_size", font_size)
	result.add_theme_color_override("font_color", Tokens.TEXT_PRIMARY)
	result.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return result

func hud_chip(value: String, accent: Color) -> Label:
	var chip := label(value, 12)
	chip.custom_minimum_size = Vector2(72, 28)
	chip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chip.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	chip.add_theme_color_override("font_color", Tokens.TEXT_PRIMARY)
	chip.add_theme_color_override("font_outline_color", Color(Tokens.SURFACE, 0.9))
	chip.add_theme_constant_override("outline_size", 3)
	return chip

func action(value: String, callback: Callable, kind: String = "action") -> Button:
	var button: Button = battle.main.ui.make_button(value, callback)
	ButtonMetrics.apply(button, kind, 88 if kind == "compact" else 120)
	SharedStyles.apply_role_button(button, "secondary", Tokens.BORDER, Color.TRANSPARENT, 14 if kind == "compact" else 16)
	return button

func lane(parent: Control, cards: HBoxContainer, enemy: bool) -> void:
	var panel := PanelContainer.new()
	panel.name = "EnemyLane" if enemy else "AllyLane"
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var style := SharedStyles.make_style_box(Color(Tokens.SURFACE, 0.28), Color(Tokens.BORDER, 0.35), 1, 5)
	style.content_margin_left = 3
	style.content_margin_right = 3
	style.content_margin_top = 1 if compact_board else 2
	style.content_margin_bottom = 1 if compact_board else 2
	panel.add_theme_stylebox_override("panel", style)
	parent.add_child(panel)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 4)
	var lane_height := field_height + (22 if compact_board else 42) if enemy else field_height
	row.custom_minimum_size.y = lane_height
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_child(row)
	var hero_anchor := Control.new()
	hero_anchor.name = "HeroAnchor"
	hero_anchor.custom_minimum_size = Vector2(hero_width, field_height)
	hero_anchor.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	hero_anchor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hero_anchor)
	var medallion_size := minf(hero_width, field_height)
	var hero: Button = battle.main.ui.make_button("")
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		hero.add_theme_stylebox_override(state, StyleBoxEmpty.new())
	hero.custom_minimum_size = Vector2(hero_width, medallion_size)
	hero.set_anchors_preset(Control.PRESET_CENTER)
	hero.offset_left = -hero_width * 0.5
	hero.offset_right = hero_width * 0.5
	hero.offset_top = -medallion_size * 0.5
	hero.offset_bottom = medallion_size * 0.5
	hero.clip_text = true
	hero.add_theme_font_size_override("font_size", 16)
	hero_anchor.add_child(hero)
	hero.clip_contents = true
	var medallion := Panel.new()
	medallion.name = "HeroMedallion"
	medallion.set_anchors_preset(Control.PRESET_CENTER)
	medallion.offset_left = -medallion_size * 0.5
	medallion.offset_right = medallion_size * 0.5
	medallion.offset_top = -medallion_size * 0.5
	medallion.offset_bottom = medallion_size * 0.5
	medallion.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var medallion_style := SharedStyles.make_style_box(Tokens.SURFACE, Tokens.TEXT_SECONDARY, 3)
	medallion_style.set_corner_radius_all(999)
	medallion.add_theme_stylebox_override("panel", medallion_style)
	hero.add_child(medallion)
	var portrait: TextureRect = battle._make_battle_hero_art(int(battle.main.current_run.get("active_enemy", {}).get("art", 0)), Vector2.ZERO, enemy)
	var portrait_size := medallion_size - 10.0
	portrait.set_anchors_preset(Control.PRESET_CENTER)
	portrait.offset_left = -portrait_size * 0.5
	portrait.offset_top = -portrait_size * 0.5
	portrait.offset_right = portrait_size * 0.5
	portrait.offset_bottom = portrait_size * 0.5
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var portrait_material := ShaderMaterial.new()
	portrait_material.shader = load("res://assets/ui/shaders/circle_portrait.gdshader")
	portrait.material = portrait_material
	hero.add_child(portrait)
	var portrait_ring := Panel.new()
	portrait_ring.name = "HeroPortraitRing"
	portrait_ring.set_anchors_preset(Control.PRESET_CENTER)
	portrait_ring.offset_left = -portrait_size * 0.5
	portrait_ring.offset_top = -portrait_size * 0.5
	portrait_ring.offset_right = portrait_size * 0.5
	portrait_ring.offset_bottom = portrait_size * 0.5
	portrait_ring.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ring_style := StyleBoxFlat.new()
	ring_style.bg_color = Color.TRANSPARENT
	ring_style.border_color = Tokens.ACCENT_GOLD if not enemy else Tokens.ACCENT_DANGER
	ring_style.set_border_width_all(3)
	ring_style.set_corner_radius_all(999)
	portrait_ring.add_theme_stylebox_override("panel", ring_style)
	hero.add_child(portrait_ring)
	var title := label("적 영웅" if enemy else "내 영웅", 14)
	title.name = "HeroTitle"
	title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	title.offset_left = 4
	title.offset_right = -4
	title.offset_top = 5
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.clip_text = true
	title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	title.add_theme_color_override("font_outline_color", Color.BLACK)
	title.add_theme_color_override("font_color", Color.WHITE)
	title.add_theme_constant_override("outline_size", 6)
	hero.add_child(title)
	if enemy:
		enemy_hero_hint = title
	var bar := ProgressBar.new()
	bar.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
	bar.offset_top = -6
	bar.show_percentage = false
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero.add_child(bar)
	bar.hide()
	hero_bars.append(bar)
	var badge_size := 28.0 if compact_board else 36.0
	var health_plate := Panel.new()
	health_plate.name = "HeroHealthPlate"
	health_plate.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	health_plate.offset_left = -badge_size * 0.5
	health_plate.offset_right = badge_size * 0.5
	health_plate.offset_top = -badge_size - 1
	health_plate.offset_bottom = -1
	health_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var health_style := SharedStyles.make_style_box(Tokens.ACCENT_DANGER.darkened(0.55), Tokens.TEXT_SECONDARY, 2)
	health_style.set_corner_radius_all(999)
	health_plate.add_theme_stylebox_override("panel", health_style)
	hero.add_child(health_plate)
	var hp := label("", 18 if compact_board else 20)
	hp.name = "HeroHealth"
	hp.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hp.offset_left = -badge_size * 0.5
	hp.offset_right = badge_size * 0.5
	hp.offset_top = -badge_size - 1
	hp.offset_bottom = -1
	hp.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hp.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp.add_theme_color_override("font_outline_color", Color.BLACK)
	hp.add_theme_color_override("font_color", Color.WHITE)
	hp.add_theme_constant_override("outline_size", 2)
	hero.add_child(hp)
	if enemy:
		battle.opponent_hero_target = hero
		battle.hero_attack_button = hero
		battle.opponent_hero_target_hp_label = hp
		battle.enemy_hero_hp_label = hp
		battle.opponent_info = hp
		hero.pressed.connect(func(): battle._attack_opponent_hero())
		outline(hero, Color(1.0, 0.35, 0.3), 1, 3, "TargetBorder")
		var target_border: Control = hero.get_node("TargetBorder")
		(target_border.get_theme_stylebox("panel") as StyleBoxFlat).set_corner_radius_all(999)
		target_border.set_anchors_preset(Control.PRESET_CENTER)
		target_border.offset_left = -medallion_size * 0.5
		target_border.offset_right = medallion_size * 0.5
		target_border.offset_top = -medallion_size * 0.5
		target_border.offset_bottom = medallion_size * 0.5
	else:
		battle.player_hero_target = hero
		battle.player_hero_target_hp_label = hp
		battle.player_hero_hp_label = hp
		battle.player_info = hp
	cards.reparent(row)
	cards.custom_minimum_size = Vector2(0, lane_height)
	cards.add_theme_constant_override("separation", 4)
	cards.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cards.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	cards.alignment = BoxContainer.ALIGNMENT_CENTER

func stamp(parent: Control, node_name: String, value: String, at: Vector2, extent: Vector2, color: Color, font_size: int = 16) -> Label:
	return CardView.make_stamp(battle.main, parent, node_name, value, at, extent, color, font_size)

static func card_kind(card: Dictionary) -> String:
	return CardView.card_kind(card)

static func kind_color(kind: String) -> Color:
	return {"unit": Color("7299bb"), "damage": Color("d35b52"), "support": Color("57aa7b"), "equipment": Color("d8ae54")}[kind]

func outline(parent: Control, color: Color, inset: float, width: int, node_name: String) -> void:
	CardView.add_outline(parent, color, inset, width, node_name)

func portrait_texture(card: Dictionary, target_size: Vector2) -> Texture2D:
	var source: Texture2D = battle.main.ui.card_art_texture(card)
	if source == null: return null
	var texture: Texture2D = source
	var region := Rect2(Vector2.ZERO, source.get_size())
	if source is AtlasTexture:
		texture = source.atlas
		region = source.region
	var art_id := String(card.get("art_id", card.get("id", ""))).trim_suffix("_plus")
	if art_id == "thief": art_id = "mercenary"
	var focus: Vector2 = PORTRAIT_FOCUS.get(art_id, Vector2(0.5, 0.3))
	var crop_size := region.size
	var ratio := target_size.x / target_size.y
	if crop_size.x / crop_size.y > ratio:
		crop_size.x = crop_size.y * ratio
	else:
		crop_size.y = crop_size.x / ratio
	var offset := region.size * focus - crop_size * 0.5
	offset.x = clampf(offset.x, 0, region.size.x - crop_size.x)
	offset.y = clampf(offset.y, 0, region.size.y - crop_size.y)
	var result := AtlasTexture.new()
	result.atlas = texture
	result.region = Rect2(region.position + offset, crop_size)
	return result

func field_card(unit: Dictionary, status: String, accent: Color) -> Button:
	return tile(unit, status, unit_width, accent, field_height, true)

func tile(card: Dictionary, bottom: String, width: float, accent: Color, height: float = 72, field: bool = false) -> Button:
	var button: Button = battle.main.ui.make_button("")
	button.custom_minimum_size = Vector2(width, height)
	button.size = button.custom_minimum_size
	button.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	button.clip_contents = true
	button.add_theme_stylebox_override("normal", battle.BATTLE_STYLES.make_card_frame(accent, 2))
	if card.is_empty():
		button.add_theme_stylebox_override("disabled", SharedStyles.make_style_box(Color(Tokens.SURFACE, 0.12), Color(Tokens.BORDER, 0.35), 1, 4))
		return button
	var kind := card_kind(card)
	if not field:
		var face := CardView.make_compact_offer(battle.main, card, int(width), int(height))
		if compact_board:
			var title: Label = face.get_node("EconomyOfferName")
			var folded := hand_viewport_height == Tokens.HAND_TARGETING_HEIGHT
			title.position.y = height - title.size.y - (4 if folded else 31)
			var band: Control = face.get_node("EconomyOfferNameBand")
			band.position.y = title.position.y
			face.get_node("EconomyOfferArt").size.y = title.position.y - 6
			face.get_node("EconomyOfferRules").hide()
			if folded:
				for badge_name in ["Attack", "AttackBand", "Health", "HealthBand", "RaceEmblem"]:
					var badge := face.get_node_or_null(badge_name) as Control
					if badge != null:
						badge.hide()
		face.get_node("EconomyOfferArt").name = "Illustration"
		face.get_node("EconomyOfferName").name = "CardName"
		face.get_node("CardPlate").name = "TypeBorder"
		face.get_node("EconomyOfferEffect").hide()
		face.get_node("TypeIcon").texture = load("res://assets/ui/fantasy/type_%s.svg" % kind)
		for child in face.get_children(): child.reparent(button)
		face.free()
		button.set_meta("card_kind", kind)
		button.tooltip_text = String(card.get("name", "")) + "\n" + battle.main._card_effect_summary(card)
		return button
	var compact_field := field and compact_board
	button.set_meta("card_kind", kind)
	for state in ["normal", "hover", "pressed", "disabled"]:
		var frame: StyleBoxFlat = battle.main.ui.make_race_card_style(card, Color.TRANSPARENT, 3, 2, 0.12 if state == "hover" else 0.0)
		if compact_field:
			frame.set_border_width_all(2)
			frame.shadow_size = 0
		button.add_theme_stylebox_override(state, frame)
	var race_band: Color = battle.main.ui.make_race_band_style(card).bg_color
	var art: TextureRect = CardView.make_art_rect(battle.main, card, Vector2.ZERO)
	art.name = "Illustration"
	art.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	art.offset_left = 7
	art.offset_right = -7
	art.offset_top = 6
	art.offset_bottom = -6
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if compact_field:
		art.offset_left = 3
		art.offset_right = -3
		art.offset_top = 3
		art.offset_bottom = -3
		art.texture = portrait_texture(card, Vector2(width - 6, height - 6))
	elif field:
		art.texture = portrait_texture(card, Vector2(width - 6, height - 24))
		art.anchor_bottom = 0
		art.offset_bottom = height - 24
	button.add_child(art)
	battle.main.ui.decorate_card_frame(button, card)
	if compact_field:
		stamp(button, "CardName", String(card.get("name", "")), Vector2(3, 3), Vector2(width - 27, 16), Color(race_band.darkened(0.45), 0.84), 12)
	else:
		stamp(button, "CardName", String(card.get("name", "")), Vector2(7, height - 43), Vector2(width - 14, 20), race_band, 12 if compact_board else 14)
	if card.has("attack"):
		stamp(button, "Attack", str(int(card.attack)), Vector2(3, height - 30), Vector2(32, 28), Color(0.48, 0.12, 0.09), 20)
		stamp(button, "Health", str(int(card.get("health", 0))), Vector2(width - 35, height - 30), Vector2(32, 28), Color(0.08, 0.25, 0.48), 20)
	if not bottom.is_empty():
		if compact_field:
			stamp(button, "Status", bottom, Vector2(width - 23, 3), Vector2(20, 16), Color(Tokens.SURFACE, 0.9), 12)
		else:
			stamp(button, "Status", bottom, Vector2(3, 3), Vector2(width - 6, 19), Color(Tokens.SURFACE, 0.9), 12)
	var type_border := Panel.new()
	type_border.name = "TypeBorder"
	type_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	type_border.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	type_border.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	button.add_child(type_border)
	var icon := TextureRect.new()
	icon.name = "TypeIcon"
	icon.texture = load("res://assets/ui/fantasy/type_%s.svg" % kind)
	icon.position = Vector2(width - 24, 4)
	icon.size = Vector2(19, 19)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(icon)
	if field: icon.hide()
	var emblem: TextureRect = battle.main.ui.make_race_emblem(card, 20)
	emblem.position = Vector2((width - 20) * 0.5, height - 24 if field else 28)
	emblem.visible = not (field and compact_board)
	button.add_child(emblem)
	button.tooltip_text = {"unit":"유닛", "damage":"피해·저주 주문", "support":"회복·지원 주문", "equipment":"장비"}[kind]
	return button

func field_slot(side: Dictionary, index: int, ally: bool) -> Control:
	if index >= side.field.size():
		var empty := field_card({}, "", Color(0.2, 0.27, 0.33))
		if not ally and not compact_board:
			battle._configure_enemy_field_attack(empty)
			for state: String in ["normal", "hover", "pressed"]:
				empty.add_theme_stylebox_override(state, SharedStyles.make_style_box(Color(0.055, 0.085, 0.12, 0.72), Tokens.ACCENT_GOLD if state != "normal" else Color(Tokens.BORDER, 0.65), 1, 4))
			return empty
		empty.disabled = true
		empty.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return empty
	var unit: Dictionary = side.field[index]
	var ready: bool = not battle._is_player_input_locked() and (bool(unit.get("can_attack", false)) or not battle.pending_action.is_empty()) if ally else not battle._is_player_input_locked() and battle.selected_attacker >= 0
	var accent := Color(0.3, 0.38, 0.48)
	if ready:
		accent = Color(0.3, 1.0, 0.65) if ally else Color(1.0, 0.35, 0.3)
	if ally and battle.selected_attacker == index:
		accent = Color(1.0, 0.8, 0.25)
	var status: String = ("대상 선택" if not battle.pending_action.is_empty() else battle._unit_attack_status(unit, index).label) if ally else ("선봉" if unit.get("is_vanguard", false) else "")
	if compact_board:
		status = ("◎" if not battle.pending_action.is_empty() else "↗" if ready else "·") if ally else ("◆" if unit.get("is_vanguard", false) else "")
	var prediction: Dictionary = {}
	if not ally and ready:
		var attacker: Dictionary = battle._selected_player_attacker()
		prediction = battle._predict_unit_attack(attacker, unit, battle.player, battle.opponent)
	var button := field_card(unit, status, accent)
	if ally and battle.selected_attacker == index:
		stamp(button, "SelectedMark", "✓", Vector2(unit_width - 23, 3), Vector2(20, 19), Tokens.SURFACE, 14)
		if button.has_node("Status"):
			button.get_node("Status").text = ""
			button.get_node("StatusBand").hide()
		outline(button, Tokens.STATE_SELECTED, 4, 2, "SelectionBorder")
	elif ready:
		outline(button, Color(0.3, 1.0, 0.65) if ally else Color(1.0, 0.35, 0.3), 4, 1, "TargetBorder")
	elif ally:
		button.get_node("Illustration").modulate = Color(0.65, 0.65, 0.65)
	var slot: Control = button
	if not prediction.is_empty():
		button.set_meta("attack_prediction", prediction)
		var column := VBoxContainer.new()
		column.name = "PredictedTarget"
		column.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		column.mouse_filter = Control.MOUSE_FILTER_PASS
		column.add_theme_constant_override("separation", 2)
		column.add_child(button)
		var preview_text := "적%d 내%d" % [int(prediction.defender_health), int(prediction.attacker_health)] if compact_board else "적 %d→%d\n내 %d→%d" % [int(unit.health), int(prediction.defender_health), int(battle._selected_player_attacker().get("health", 0)), int(prediction.attacker_health)]
		var preview := label(preview_text, 14)
		preview.name = "CombatPrediction"
		preview.custom_minimum_size = Vector2(unit_width, 20 if compact_board else 40)
		preview.clip_text = true
		preview.add_theme_constant_override("line_spacing", 0)
		preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		preview.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		preview.add_theme_color_override("font_color", Tokens.ACCENT_GOLD)
		column.add_child(preview)
		slot = column
		if prediction.defender_health <= 0:
			if compact_board:
				button.get_node("CardName").size.x = unit_width - 39
				button.get_node("CardNameBand").size.x = unit_width - 39
				if button.has_node("StatusBand"):
					button.get_node("StatusBand").hide()
					button.get_node("Status").hide()
				stamp(button, "Lethal", "처치", Vector2(unit_width - 34, 2), Vector2(32, 16), Color(0.45, 0.08, 0.05), 12)
			elif button.has_node("Status"):
				button.get_node("Status").text = status + " · 처치"
			else:
				stamp(button, "Lethal", "처치", Vector2(2, 2), Vector2(32, 18), Color(0.45, 0.08, 0.05), 12)
		button.tooltip_text = battle._unit_attack_preview_text(unit, prediction) + " (후속 사망·장비 효과 별도)"
		if int(prediction.attacker_health) <= 0:
			button.tooltip_text += " · 내 유닛 사망"
	button.pressed.connect(func():
		if button.get_meta("hold_consumed", false) or battle._is_player_input_locked(): return
		# Selection and attacks also refresh these field buttons.
		if ally: battle._on_player_unit_pressed.call_deferred(index)
		else: battle._on_opponent_unit_pressed.call_deferred(index)
	)
	_bind_hold(button, func(): show_unit(unit, ally))
	return slot

func _bind_hold(button: Button, inspect: Callable) -> void:
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = 0.4
	button.add_child(timer)
	battle.main.touch_scroll_router.swipe_started.connect(timer.stop)
	timer.timeout.connect(func():
		button.set_meta("hold_consumed", true)
		inspect.call()
	)
	button.gui_input.connect(func(event: InputEvent):
		if event is InputEventScreenTouch or (event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT):
			if event.pressed:
				button.set_meta("hold_consumed", false)
				button.set_meta("hold_origin", event.position)
				timer.start()
			else: timer.stop()
		elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if event.position.distance_to(button.get_meta("hold_origin", event.position)) >= battle.main.touch_scroll_router.SWIPE_THRESHOLD:
				timer.stop()
				button.set_meta("hold_consumed", true)
	)

func render_hand() -> void:
	for i in range(battle.player.hand.size()):
		var card: Dictionary = battle.player.hand[i]
		var cost: int = battle.main.relic_service.modify_card_cost(battle.main.current_run, battle.battle_state, card, "player")
		var playable: bool = not battle._is_player_input_locked() and battle._can_play_card(battle.player, card, "player")
		var button := tile(card, "", hand_size.x, Color(0.25, 0.7, 0.6) if playable else Color(0.3, 0.36, 0.42), hand_size.y)
		stamp(button, "Cost", str(cost), Vector2(3, 3), Vector2(26, 26), Color(0.06, 0.26, 0.55), 18)
		if int(card.get("_hand_slot", i)) == battle.selected_hand_slot:
			outline(button, Color(1.0, 0.8, 0.25), 4, 2, "SelectionBorder")
			var edge: Control = button.get_node("SelectionBorder")
			edge.modulate.a = 0.35
			edge.create_tween().tween_property(edge, "modulate:a", 1.0, Tokens.SELECTION_DURATION)
		elif playable:
			outline(button, Tokens.ACCENT_TEAL.lightened(0.3), 2, 2, "PlayableBorder")
		if playable and not compact_board:
			stamp(button, "Playable", "◆", Vector2(hand_size.x - 20, 27), Vector2(16, 16), Tokens.SURFACE, 12)
		button.set_meta("hand_slot", int(card.get("_hand_slot", i)))
		if not playable: button.get_node("Illustration").modulate = Color(0.42, 0.42, 0.42)
		button.pressed.connect(func():
			if button.get_meta("hold_consumed", false): return
			show_card.call_deferred(i)
		)
		_bind_hold(button, func(): show_card(i))
		if not battle._uses_touch_hand_selection():
			button.tooltip_text = battle._compact_card_hover_text(card, cost, playable)
			button.gui_input.connect(func(event: InputEvent):
				if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_RIGHT and event.pressed:
					show_card(i)
					button.accept_event()
			)
		battle.hand_box.add_child(button)
	battle._layout_hand_cards()

func handle_hand_drag(event: InputEvent) -> bool:
	if event.device == -1 or battle.battle_detail_visible or is_instance_valid(card_dialog) or not is_instance_valid(battle.hand_scroll):
		return false
	var pointer := -1
	var point := Vector2.ZERO
	var pressed := false
	var released := false
	if event is InputEventScreenTouch:
		pointer = event.index
		point = event.position
		pressed = event.pressed
		released = not pressed
	elif event is InputEventScreenDrag:
		pointer = event.index
		point = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		point = event.position
		pressed = event.pressed
		released = not pressed
	elif event is InputEventMouseMotion and event.button_mask & MOUSE_BUTTON_MASK_LEFT:
		point = event.position
	else:
		return false
	if battle.is_dragging_hand_card and pointer != hand_pointer:
		return true
	if pressed:
		if hand_press_index >= 0 or battle._is_player_input_locked() or not battle.hand_scroll.get_global_rect().has_point(point):
			return false
		for i in range(battle.player.hand.size() - 1, -1, -1):
			var button: Control = battle._hand_card_control(int(battle.player.hand[i].get("_hand_slot", i)))
			if is_instance_valid(button) and button.get_global_rect().has_point(point):
				hand_press_index = i
				hand_press_origin = point
				hand_pointer = pointer
				break
		return false
	if hand_press_index < 0 or pointer != hand_pointer:
		return false
	var router = battle.main.touch_scroll_router
	if released:
		var index := hand_press_index
		hand_press_index = -1
		if not battle.is_dragging_hand_card:
			return false
		router.handle(event, battle.main)
		if event is InputEventScreenTouch and event.canceled:
			point = Vector2(-1, -1)
		battle._finish_hand_card_drag(point, index)
		return true
	if battle.is_dragging_hand_card:
		battle._update_hand_card_drag(point, hand_press_index)
		return true
	var delta := point - hand_press_origin
	if delta.length() < router.SWIPE_THRESHOLD:
		return false
	if delta.y >= -absf(delta.x):
		hand_press_index = -1
		return false
	router.block_current_tap()
	router.swipe_started.emit()
	var source: Button = battle._hand_card_control(int(battle.player.hand[hand_press_index].get("_hand_slot", hand_press_index)))
	if is_instance_valid(source):
		source.set_meta("hold_consumed", true)
		source.set_pressed_no_signal(false)
	battle._start_hand_card_drag(hand_press_index, point)
	return true

func close_detail() -> void:
	if battle != null and is_instance_valid(battle.hand_box):
		for card in battle.hand_box.get_children():
			var edge: Node = card.get_node_or_null("SelectionBorder")
			if edge != null:
				card.remove_child(edge)
				edge.queue_free()
	if is_instance_valid(card_dialog):
		card_dialog.hide()
		card_dialog.queue_free()
	card_dialog = null
	confirm_button = null
	detail_slot = -1
	detail_target_id = -1
	if battle != null: battle.call_deferred("_check_no_actions_loss")

func dialog(title: String, text: String, card: Dictionary = {}, custom_content: Control = null, close_label: String = "닫기") -> HBoxContainer:
	cancel_focus()
	close_detail()
	var heading := label(title, 20)
	heading.clip_text = true
	heading.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var shell = DetailDialog.create(battle.main.modal_layer, DetailDialog.Profile.LANDSCAPE_CARD, heading, action(close_label, Callable()), close_detail, battle.main._layout_viewport_size(), battle.main.ui)
	card_dialog = shell
	if not card.is_empty():
		var viewer := preload("res://src/ui/components/card_inspection_view.gd").new()
		var available_height: float = battle.main._layout_viewport_size().y - 116.0
		var extent := Vector2(available_height * 2.0 / 3.0, available_height)
		var face := CardView.make_compact_offer(battle.main, card, int(extent.x), int(extent.y))
		viewer.setup(face, extent, extent)
		shell.media.add_child(viewer)
		shell.media.move_child(viewer, 0)
	if custom_content != null:
		shell.scroll.add_child(custom_content)
	else:
		var description := label(text, 18)
		description.add_theme_constant_override("line_spacing", 5)
		description.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		shell.scroll.add_child(description)
	return shell.actions

func show_card(index: int, target_id: int = -1) -> void:
	if index < 0 or index >= battle.player.hand.size(): return
	hand_press_index = -1
	var card: Dictionary = battle.player.hand[index]
	var cost: int = battle.main.relic_service.modify_card_cost(battle.main.current_run, battle.battle_state, card, "player")
	var playable: bool = not battle._is_player_input_locked() and battle._can_play_card(battle.player, card, "player")
	var info: String = "마나 %d/%d · 사용 %d\n\n" % [battle.player.mana, battle.player.max_mana, cost] + battle._card_result_preview(card) + "\n\n" + battle._combo_card_preview(card)
	var rules := String(card.get("text", "")).strip_edges()
	if not rules.is_empty() and not info.contains(rules):
		info += "\n\n" + rules
	if battle._requires_ally_target(card):
		var ally_index: int = battle._ally_index_by_id(target_id)
		if target_id >= 0:
			playable = playable and ally_index >= 0
		if ally_index >= 0:
			var ally_name := String(battle.player.field[ally_index].get("name", "아군"))
			info = "대상 · %s\n\n%s" % [ally_name, info.replace("앞 아군", ally_name)]
		else:
			info = info.replace("앞 아군", "선택할 아군")
	if not playable: info += "\n" + battle._unplayable_card_hint(card, cost)
	var display_card := card.duplicate(true)
	display_card["cost"] = cost
	var buttons := dialog("%s · 비용 %d" % [card.get("name", "카드"), cost], info, display_card, null, "취소")
	var source: Control = battle._hand_card_control(int(card.get("_hand_slot", index)))
	if is_instance_valid(source):
		battle.hand_scroll.ensure_control_visible(source)
		if not source.has_node("SelectionBorder"):
			outline(source, Color.WHITE, 4, 2, "SelectionBorder")
	card_dialog.modulate.a = 0.65
	card_dialog.create_tween().tween_property(card_dialog, "modulate:a", 1.0, Tokens.SELECTION_DURATION)
	detail_slot = int(card.get("_hand_slot", index))
	detail_target_id = target_id
	confirm_button = action("사용 · 마나 %d" % cost, confirm_card)
	confirm_button.disabled = not playable
	confirm_button.custom_minimum_size.x = 164
	confirm_button.size_flags_horizontal = Control.SIZE_SHRINK_END
	SharedStyles.apply_role_button(confirm_button, "primary", Tokens.ACCENT_GOLD, Color.TRANSPARENT, 16)
	buttons.add_child(confirm_button)

func confirm_card() -> void:
	if confirm_in_progress: return
	for index in range(battle.player.hand.size()):
		var card: Dictionary = battle.player.hand[index]
		if int(card.get("_hand_slot", index)) != detail_slot: continue
		var target_id := detail_target_id
		if battle._is_player_input_locked() or not battle._can_play_card(battle.player, card, "player") \
				or (target_id >= 0 and battle._ally_index_by_id(target_id) < 0):
			show_card(index, target_id)
			return
		close_detail()
		confirm_in_progress = true
		await battle._on_hand_card_pressed(index, target_id, true)
		confirm_in_progress = false
		return
	close_detail()

func show_unit(unit: Dictionary, ally: bool) -> void:
	var definition: Dictionary = battle.main.card_db.get_card(String(unit.get("id", "")))
	var text: String = battle._compact_unit_hover_text(unit, definition, ally)
	var attacker: Dictionary = battle._selected_player_attacker()
	if not ally and not attacker.is_empty() and bool(attacker.get("can_attack", false)):
		text += "\n\n현재 전장 기준\n" + battle._unit_attack_preview_text(unit, battle._predict_unit_attack(attacker, unit, battle.player, battle.opponent))
		text += "\n사망 효과·장비 등 후속 부가효과는 미확정"
	dialog(String(unit.get("name", "유닛")), text, unit)

func handle_back() -> bool:
	if is_instance_valid(card_dialog):
		close_detail()
		return true
	if battle.is_dragging_hand_card and hand_press_index >= 0:
		battle._finish_hand_card_drag(Vector2(-1, -1), hand_press_index)
		hand_press_index = -1
		return true
	if not battle.pending_action.is_empty() or battle.selected_attacker >= 0:
		_cancel_selection()
		return true
	if battle.battle_detail_visible:
		battle._toggle_battle_details()
		return true
	return false

func _cancel_selection() -> void:
	cancel_focus()
	battle._cancel_ally_selection()
	battle.selected_attacker = -1
	battle._refresh_ui()
	battle._store_battle_snapshot()
	battle._focus_battle_targets([{"player": true, "hero": true}])

func refresh_labels() -> void:
	refresh_board_layout()
	battle._refresh_undo_button()
	battle.recommended_action_button.text = battle._recommended_action_text()
	phase_badge.text = battle._battle_phase_state().badge
	phase_badge.add_theme_color_override("font_color", Tokens.TEXT_SECONDARY if battle.current_player != "player" else Tokens.ACCENT_GOLD)
	if is_instance_valid(enemy_hero_hint):
		enemy_hero_hint.text = "선봉 보호" if battle._enemy_vanguard_blocks_hero() else "적 영웅"
		battle.opponent_hero_target.get_node("TargetBorder").visible = battle.selected_attacker >= 0 and not battle._is_player_input_locked() and battle.pending_action.is_empty() and not battle._enemy_vanguard_blocks_hero()
		battle.opponent_hero_target.tooltip_text = "%s · %d/%d\n%s" % [battle.opponent.name, battle.opponent.health, battle.opponent.max_health, battle._hero_attack_target_badge_text() if battle.selected_attacker >= 0 else "아군을 선택한 뒤 이 영웅을 누르면 공격합니다."]
	battle.opponent_info.text = str(battle.opponent.health)
	battle.player_info.text = str(battle.player.health)
	for i in range(hero_bars.size()):
		var side: Dictionary = battle.opponent if i == 0 else battle.player
		hero_bars[i].max_value = side.max_health
		hero_bars[i].value = side.health
	battle.reference_mana_label.add_theme_color_override("font_color", Tokens.ACCENT_TEAL)
	battle.reference_mana_label.text = "◆ %d/%d" % [battle.player.mana, battle.player.max_mana]
	if is_instance_valid(hud_hp_label):
		hud_hp_label.text = "HP %d/%d" % [battle.player.health, battle.player.max_health]
	if is_instance_valid(hud_gold_label):
		hud_gold_label.text = "골드 %d" % int(battle.main.current_run.get("gold", 0))
	cancel_button.disabled = battle.pending_action.is_empty() and battle.selected_attacker < 0
	if not cancel_button.disabled:
		battle.end_turn_button.text = "턴 종료"
		battle.end_turn_button.disabled = true
	center_guidance.text = battle._next_enemy_action_text(true)
	if not battle.pending_action.is_empty() or Time.get_ticks_msec() < battle.interaction_hint_until or battle.main.Onboarding.first_battle(battle.main.current_run):
		center_guidance.text = battle._current_battle_guidance_text()
	elif battle.current_player == "player" and not battle._is_player_input_locked() and battle._ready_player_attacker_indexes().is_empty():
		center_guidance.text = "할 수 있는 행동이 없습니다 · 턴 종료" if battle._turn_action_state().exhausted else "카드·필살기 사용 또는 턴 종료"
	if battle.selected_attacker >= 0 and battle.pending_action.is_empty() and Time.get_ticks_msec() >= battle.interaction_hint_until and not battle.main.Onboarding.first_battle(battle.main.current_run):
		center_guidance.text = String(battle._selected_player_attacker().get("name", "아군")) + " 선택 · 공격 후 체력 미리보기"
	center_guidance.text = center_guidance.text.replace("손패 카드를 눌러 확인한 뒤 다시 눌러 소환하세요.", "손패 선택 · 확인 후 사용")
	center_guidance.tooltip_text = center_guidance.text
	if compact_board and battle.main.Onboarding.first_battle(battle.main.current_run):
		center_guidance.text = _compact_first_play_guidance()
	var tutorial_hint := _core_tutorial_hint()
	if not tutorial_hint.is_empty():
		center_guidance.text = tutorial_hint
		center_guidance.tooltip_text = tutorial_hint
	if is_instance_valid(boss_telegraph):
		var pattern: Dictionary = battle._next_boss_pattern()
		boss_telegraph.text = "다음 적 턴" + " · " + String(pattern.get("text", ""))
		if String(pattern.get("kind", "")) == "curse":
			boss_telegraph.text += " · 다음 내 턴 저주 피해 %d" % battle._predicted_curse_damage(pattern)
	intent_detail.text = battle._battle_choice_detail_text()
	SharedStyles.apply_role_button(battle.recommended_action_button, "secondary", Tokens.BORDER, Color.TRANSPARENT, 14)
	ButtonMetrics.apply(battle.recommended_action_button, "compact")
	SharedStyles.apply_role_button(battle.race_power_button, "power", Tokens.ACCENT_TEAL, Color.TRANSPARENT, 16)
	battle.race_power_button.text = "필살기\n%s" % ("사용 완료" if battle.battle_state.get("race_power_used", false) else battle.main._current_race_meta().get("power_name", ""))
	power_description.text = _power_description()
	power_description.visible = battle.race_power_button.visible
	SharedStyles.apply_role_button(battle.end_turn_button, "primary", Tokens.ACCENT_GOLD, Color.TRANSPARENT, 16)
	var exhausted_edge := battle.end_turn_button.get_node_or_null("ExhaustedBorder") as Control
	if exhausted_edge == null:
		outline(battle.end_turn_button, Color(0.3, 1.0, 0.58), 2, 2, "ExhaustedBorder")
		exhausted_edge = battle.end_turn_button.get_node("ExhaustedBorder")
	exhausted_edge.visible = not battle.end_turn_button.disabled and bool(battle._turn_action_state().exhausted)

func _core_tutorial_hint() -> String:
	var run: Dictionary = battle.main.current_run
	if not battle.main.Experience.teaching_core_rules(run) or battle._is_player_input_locked() \
			or not battle.pending_action.is_empty() or battle.selected_attacker >= 0:
		return ""
	if battle.main.Experience.first_battle(run):
		var actions: Dictionary = run.get("first_play_actions", {})
		if not bool(actions.get("summoned", false)) and battle._recommended_action_state().get("kind", "") == "play_card":
			return "전열 5칸 · 손패를 눌러 소환"
		if battle._intro_action_state().get("kind", "") == "race_power":
			return "필살기를 눌러 연계 · 전투당 1회"
		return ""
	if not bool(run.get("tutorial_power_used", false)) and battle._can_use_race_power():
		return "필살기를 사용해 보세요 · 전투당 1회"
	return ""

func _compact_first_play_guidance() -> String:
	if battle.main.Experience.first_battle(battle.main.current_run):
		if not battle.pending_action.is_empty(): return "아군을 선택 · 취소 가능"
		if battle.selected_attacker >= 0:
			return "선봉을 처치하면 영웅 공격 가능" if battle._enemy_vanguard_blocks_hero() else "강조된 적을 눌러 공격"
		if battle._is_player_input_locked(): return "상대 행동을 기다리세요"
		if not String(battle.main.current_run.get("intro_payoff", "")).is_empty() and Time.get_ticks_msec() < battle.interaction_hint_until:
			return {"human": "소환 연계 → 군단 강화 성공!", "elf": "드로우 연계 → 사격 강화 성공!", "undead": "희생 → 피해와 부활 성공!"}.get(battle.main._current_race_id(), "세력 연계 성공!")
		var state: Dictionary = battle._intro_action_state()
		if String(state.get("kind", "")) == "race_power":
			return {"human": "왕국의 집결 · 군단 강화", "elf": "바람의 순환 · 마나 +2", "undead": "죽음의 계약 · 해골 희생"}.get(battle.main._current_race_id(), "필살기를 사용하세요")
		if String(state.get("kind", "")) == "play_card":
			var card: Dictionary = battle.player.hand[int(state.card_index)]
			return {"militia": "민병대 2장 → 즉시 공격", "forest_archer": "숲의 궁수로 드로우 시작", "elven_insight": "통찰로 카드 이어 받기", "gale_shot": "질풍 사격 · 세 번째 카드 강화", "bone_soldier": "해골 소환 → 희생 준비"}.get(String(card.id), "카드를 사용하세요")
	if battle.game_over:
		return "전투 종료"
	var state: Dictionary = battle._recommended_action_state()
	match String(state.get("kind", "wait")):
		"play_card":
			var index: int = int(state.get("card_index", -1))
			var unit_card: bool = index >= 0 and index < battle.player.hand.size() and battle.player.hand[index].get("type", "") == "unit"
			return "손패 카드를 소환하세요" if unit_card else "손패 카드를 사용하세요"
		"hero_attack_direct", "unit_attack_direct": return "공격할 아군을 선택하세요"
		"unit_attack_selected": return "붉은 적을 눌러 공격하세요"
		"hero_attack_selected": return "적 영웅을 눌러 공격하세요"
		"select_target": return "효과를 받을 아군을 선택하세요"
		"race_power": return "필살기를 눌러 사용하세요"
		"end_turn": return "턴 종료를 누르세요"
		_: return "상대 행동을 기다리세요"

func _power_description() -> String:
	if battle.battle_state.get("race_power_used", false):
		return "이번 전투 사용 완료"
	match battle.main._current_race_id():
		"human":
			return "필드 가득 참\n아군 공격 +1" if battle.player.field.size() >= battle.MAX_FIELD else "근위대 소환\n아군 공격 +1"
		"elf": return "카드 2장 뽑기\n마나 +2"
		"undead": return "아군 희생·해골 소환\n적 영웅 피해 3"
	return "전투당 1회"

func _exit_tree() -> void:
	session.dispose()

func show_help() -> void:
	if not battle._uses_tutorial_guidance():
		battle._show_battle_choice_details()
		return
	dialog("전투 도움", center_guidance.tooltip_text + "\n\n" + battle._next_enemy_action_text() + "\n\n전열마다 유닛을 최대 5기 놓을 수 있습니다. 아군을 누른 뒤 강조된 적을 누르면 공격합니다. 선봉을 처치하면 적 영웅을 공격할 수 있습니다.\n카드를 누르거나 전장으로 끌어 확인 후 사용하세요. 길게 누르면 카드를 확대합니다.\n필살기는 전투당 한 번, 되돌리기는 내 턴마다 한 번 사용할 수 있습니다.")

# Camera movement is presentation only; cancelling it never cancels combat.
func cancel_focus() -> void:
	session.cancel_focus()

func _gesture_started(point: Vector2) -> void:
	session.gesture_started(point)

func _gesture_ended() -> void:
	session.gesture_ended()

func _initial_focus() -> void:
	if not is_inside_tree() or is_queued_for_deletion():
		return
	await get_tree().process_frame
	if is_inside_tree() and not is_queued_for_deletion():
		var ally: bool = battle.current_player == "player" and (battle.selected_attacker < 0 or not battle.pending_action.is_empty())
		await focus_targets([{"player": ally, "hero": true}], true)

func resolve_focus(target: Dictionary) -> Control:
	var ally := bool(target.get("player", true))
	var side: Dictionary = battle.player if ally else battle.opponent
	if target.has("unit_id"):
		for i in range(side.field.size()):
			if int(side.field[i].get("battle_unit_id", -1)) == int(target.unit_id):
				return battle._card_action_field_slot(ally, i)
	if target.has("slot"):
		return battle._card_action_field_slot(ally, int(target.slot))
	return battle._hero_target_for_player(ally)

func scroll_for_rect(rect: Rect2) -> int:
	return session.scroll_for_rect(rect)

func focus_targets(targets: Array, immediate: bool = false, manual: bool = false) -> void:
	await session.focus(targets, immediate, manual)
