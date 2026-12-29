extends RefCounted
class_name ShopScreen

const ButtonMetrics = preload("res://src/ui/styles/button_metrics.gd")
const Fantasy = preload("res://src/ui/fantasy_components.gd")
const EconomyDetail = preload("res://src/ui/components/economy_detail_view.gd")
var selected_card_id := ""
var offer_cards: Dictionary = {}
var preview_box: VBoxContainer
var preview_content: VBoxContainer
var preview_buy: Button
var reference_inspect: Button
var detail_overlay: Control
var main: Node
var screen_action_dock: PanelContainer = null

func _init(_main: Node) -> void:
	main = _main

func _is_tight_shop_layout() -> bool:
	return not _is_shop_compact_layout() and main._layout_viewport_size().y <= 760.0

func _is_shop_compact_layout() -> bool:
	return main._layout_viewport_size().x < 1000.0

func build(body: VBoxContainer) -> void:
	_build_reference_shop(body)

func _mount_shop_action_dock(body: VBoxContainer, shop_state: Dictionary) -> void:
	var dock: Dictionary = main.ui.mount_screen_action_dock(
		main,
		body,
		"상품을 눌러 구매",
		"정비 서비스는 상품 아래에 있습니다.",
		Color(0.78, 0.55, 0.2, 1.0),
		126
	)
	screen_action_dock = dock.get("panel") as PanelContainer
	var actions: BoxContainer = dock.get("actions") as BoxContainer
	var recommended_card := _recommended_shop_card(shop_state)
	if not recommended_card.is_empty():
		var buy_button: Button = main.ui.make_dock_action_button("추천 카드 구매 ▶", "%s · 골드 %d" % [String(recommended_card.get("name", "카드")), main.shop_run_service.SHOP_CARD_COST], Color(0.48, 0.32, 0.1, 1.0), true, 224)
		buy_button.disabled = int(main.current_run.get("gold", 0)) < main.shop_run_service.SHOP_CARD_COST
		buy_button.pressed.connect(Callable(self, "_buy_shop_card").bind(String(recommended_card.get("id", ""))))
		actions.add_child(buy_button)
	var leave_button: Button = main.ui.make_dock_action_button("상점 나가기 ▶", "다음 노드로 이동", Color(0.18, 0.42, 0.66, 1.0), true, 188)
	leave_button.pressed.connect(Callable(self, "_leave_shop"))
	actions.add_child(leave_button)

	var heal_button: Button = main.ui.make_dock_action_button("체력 회복", "골드 %d · 체력 +20" % main.shop_run_service.SHOP_HEAL_COST, Color(0.18, 0.42, 0.24, 1.0), false, 180)
	heal_button.disabled = int(main.current_run.get("gold", 0)) < main.shop_run_service.SHOP_HEAL_COST or int(main.current_run.get("hp", 0)) >= int(main.current_run.get("max_hp", 50))
	heal_button.pressed.connect(Callable(self, "_buy_shop_heal"))
	actions.add_child(heal_button)

	var remove_cost := _shop_remove_cost()
	var remove_button: Button = main.ui.make_dock_action_button("카드 제거", "골드 %d · 덱 압축" % remove_cost, Color(0.42, 0.2, 0.18, 1.0), false, 180)
	remove_button.disabled = int(main.current_run.get("gold", 0)) < remove_cost or not main.run_store.can_remove_card(main.current_run)
	remove_button.pressed.connect(Callable(self, "_begin_shop_remove"))
	actions.add_child(remove_button)

	var deck_button: Button = main.ui.make_dock_action_button("덱 확인", "카드와 빌드 보기", Color(0.16, 0.28, 0.44, 1.0), false, 166)
	deck_button.pressed.connect(Callable(main, "_show_collection"))
	actions.add_child(deck_button)

func _recommended_shop_card(shop_state: Dictionary) -> Dictionary:
	var purchased_cards: Array = shop_state.get("purchased_cards", [])
	for card_id_variant in shop_state.get("cards", []):
		var card_id := String(card_id_variant)
		if purchased_cards.has(card_id):
			continue
		var card: Dictionary = main.card_db.get_card(card_id)
		if not card.is_empty():
			return card
	return {}

func _make_shop_status_strip(compact: bool) -> PanelContainer:
	var panel: PanelContainer = main.ui.make_surface_panel(Color(0.07, 0.08, 0.1, 0.98), Color(0.22, 0.18, 0.12, 1.0), 1, 12, 12)
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var row := HFlowContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	row.add_child(main.ui.make_chip("현재 골드 %d" % int(main.current_run.get("gold", 0)), Color(0.34, 0.24, 0.08, 1.0), Color(1.0, 0.9, 0.62, 1.0), 13 if compact else 14))
	row.add_child(main.ui.make_chip("덱 %d장" % (main.current_run.get("deck_ids", []) as Array).size(), Color(0.12, 0.2, 0.32, 1.0), Color(0.88, 0.92, 1.0, 1.0), 13 if compact else 14))
	row.add_child(main.ui.make_chip("추천 %s" % _shop_guidance_text(), Color(0.16, 0.18, 0.1, 1.0), Color(0.96, 0.94, 0.82, 1.0), 13 if compact else 14))
	return panel

func _make_shop_summary_panel(compact: bool) -> PanelContainer:
	var panel: PanelContainer = main.ui.make_surface_panel(Color(0.08, 0.09, 0.11, 0.96), Color(0.16, 0.18, 0.23, 1.0), 1, 12, 14)
	panel.custom_minimum_size = Vector2(0 if compact else 185, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var title: Label = main._make_label("보유 자원", 17 if compact else 18, Color(1.0, 0.88, 0.55, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(title)
	box.add_child(_make_resource_card("골드", "%d" % int(main.current_run.get("gold", 0)), "골드", Color(0.42, 0.3, 0.08, 1.0), compact))
	box.add_child(_make_resource_card("체력", "%d / %d" % [int(main.current_run.get("hp", 0)), int(main.current_run.get("max_hp", 50))], "HP", Color(0.34, 0.14, 0.14, 1.0), compact))
	box.add_child(_make_resource_card("덱", "%d장" % (main.current_run.get("deck_ids", []) as Array).size(), "덱", Color(0.12, 0.22, 0.34, 1.0), compact))
	box.add_child(HSeparator.new())
	box.add_child(main.ui.make_chip("우선순위: 핵심 카드 확보 -> 제거 -> 회복", Color(0.16, 0.16, 0.1, 1.0), Color(0.96, 0.94, 0.82, 1.0), 12 if compact else 13))
	var hint: Label = main._make_label("강화할지, 골드를 아낄지 선택하세요.", 12 if compact else 13, Color(0.82, 0.86, 0.92, 1.0))
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(hint)
	return panel

func _make_shop_service_panel(shop_state: Dictionary, compact: bool) -> PanelContainer:
	var panel: PanelContainer = main.ui.make_surface_panel(Color(0.08, 0.09, 0.11, 0.96), Color(0.22, 0.19, 0.11, 1.0), 1, 12, 14)
	panel.custom_minimum_size = Vector2(0 if compact else 210, 0)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)
	var title: Label = main._make_label("정비", 17 if compact else 18, Color(1.0, 0.88, 0.55, 1.0))
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(title)
	box.add_child(main.ui.make_chip("덱 압축과 생존 정비", Color(0.16, 0.16, 0.1, 1.0), Color(0.96, 0.94, 0.82, 1.0), 12 if compact else 13))

	var remove_cost := _shop_remove_cost()
	var remove_button: Button = _make_service_button("카드 제거", "골드 %d\n덱에서 카드 1장 제거" % remove_cost, Color(0.34, 0.18, 0.16, 1.0), compact)
	remove_button.disabled = int(main.current_run.get("gold", 0)) < remove_cost or not main.run_store.can_remove_card(main.current_run)
	remove_button.pressed.connect(Callable(self, "_begin_shop_remove"))
	box.add_child(remove_button)

	var heal_button: Button = _make_service_button("체력 회복", "골드 %d\n체력 20 회복" % main.shop_run_service.SHOP_HEAL_COST, Color(0.18, 0.4, 0.24, 1.0), compact)
	heal_button.disabled = int(main.current_run.get("gold", 0)) < main.shop_run_service.SHOP_HEAL_COST or int(main.current_run.get("hp", 0)) >= int(main.current_run.get("max_hp", 50))
	heal_button.pressed.connect(Callable(self, "_buy_shop_heal"))
	box.add_child(heal_button)

	var deck_button: Button = _make_service_button("덱 확인", "현재 덱 구성과 빌드 태그 확인", Color(0.16, 0.22, 0.32, 1.0), compact)
	deck_button.pressed.connect(Callable(main, "_show_collection"))
	box.add_child(deck_button)

	var leave_button: Button = _make_service_button("나가기 ▶", "상점을 마치고 다음 노드로 이동", Color(0.18, 0.34, 0.48, 1.0), compact)
	main.ui.style_primary_button(leave_button, Color(0.18, 0.34, 0.48, 1.0))
	leave_button.pressed.connect(Callable(self, "_leave_shop"))
	box.add_child(leave_button)
	return panel

func _make_resource_card(title: String, value: String, icon: String, color: Color, compact: bool) -> PanelContainer:
	var panel: PanelContainer = main.ui.make_surface_panel(color, color.lightened(0.18), 1, 8, 8)
	panel.custom_minimum_size = Vector2(0, 50 if compact else 56)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	panel.add_child(row)
	var icon_label: Label = main._make_label(icon, 15 if compact else 17, Color(1.0, 0.9, 0.58, 1.0))
	icon_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	row.add_child(icon_label)
	var text_box := VBoxContainer.new()
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.add_theme_constant_override("separation", 0)
	row.add_child(text_box)
	var title_label: Label = main._make_label(title, 11 if compact else 12, Color(0.78, 0.82, 0.88, 1.0))
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	text_box.add_child(title_label)
	var value_label: Label = main._make_label(value, 15 if compact else 17, Color(1.0, 0.92, 0.62, 1.0))
	value_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	value_label.autowrap_mode = TextServer.AUTOWRAP_OFF
	text_box.add_child(value_label)
	return panel

func _make_service_button(title: String, detail: String, color: Color, compact: bool) -> Button:
	var icon := "상품"
	if title.begins_with("카드"):
		icon = "⌫"
	elif title.begins_with("체력"):
		icon = "회복"
	elif title.begins_with("덱"):
		icon = "덱"
	elif title.begins_with("나가기"):
		icon = "➜"
	var button: Button = main.ui.make_large_action_button(title, detail, icon, color, compact)
	button.custom_minimum_size = Vector2(0, 62 if compact else 70)
	return button

func _make_shop_card_product(card: Dictionary, shop_state: Dictionary, compact: bool) -> Control:
	var tight: bool = _is_tight_shop_layout()
	var frame: PanelContainer = main.ui.make_race_card_panel(card, 10, 2, 0.08)
	frame.custom_minimum_size = Vector2(160 if tight else (154 if compact else 182), 0)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var inner := VBoxContainer.new()
	inner.add_theme_constant_override("separation", 4 if tight else 5)
	frame.add_child(inner)
	inner.add_child(main.ui.make_card_face(main, card, "shop", {
		"compact": compact,
		"tight": tight,
		"art_size": Vector2(142, 150) if tight else (Vector2(132, 120) if compact else Vector2(154, 170)),
		"include_stats": true,
		"summary_text": main._card_effect_summary(card),
		"show_detail": false,
		"rules_min_height": 30.0,
	}))
	frame.tooltip_text = main._card_economy_comparison_text(card)
	var inspect := Fantasy.action(main, "덱 변화 보기", _show_card_comparison.bind(String(card.get("id", ""))), false)
	inspect.name = "EconomyInspect_" + String(card.get("id", ""))
	ButtonMetrics.apply(inspect)
	inner.add_child(inspect)
	inner.add_child(main.ui.make_chip("골드 %d" % main.shop_run_service.SHOP_CARD_COST, Color(0.38, 0.26, 0.08, 1.0), Color(1.0, 0.86, 0.46, 1.0), 12))
	var tag_text: String = main._format_card_tag_text(card)
	if not tag_text.is_empty():
		var tag_label: Label = main._make_label(tag_text, 10 if tight else 11, Color(1.0, 0.82, 0.56, 1.0))
		tag_label.clip_text = true
		inner.add_child(tag_label)
	var button: Button = main.ui.make_button("")
	button.text = "구매 ▶"
	button.custom_minimum_size.x = 120
	main.ui.style_role_button(button, "primary", Color(0.96, 0.74, 0.3, 1.0), Color(0.24, 0.18, 0.07, 1.0), 14)
	button.disabled = int(main.current_run.get("gold", 0)) < main.shop_run_service.SHOP_CARD_COST or (shop_state.get("purchased_cards", []) as Array).has(String(card.get("id", "")))
	button.pressed.connect(Callable(self, "_buy_shop_card").bind(String(card.get("id", ""))))
	inner.add_child(button)
	if button.disabled:
		frame.modulate = Color(0.58, 0.6, 0.64, 0.78)
	return frame

func _shop_guidance_text() -> String:
	var scores: Dictionary = main._current_build_scores()
	var primary: String = main._primary_build_tag(scores)
	if primary.is_empty():
		return "기본 전력 확보"
	var meta: Dictionary = main._build_tag_meta().get(primary, {})
	return "%s %s 시너지 우선" % [String(meta.get("icon", "")), String(meta.get("name", ""))]

func _make_shop_relic_product(relic: Dictionary, shop_state: Dictionary, compact: bool) -> Control:
	var tight: bool = _is_tight_shop_layout()
	var relic_meta: Dictionary = main.ui.relic_visual_meta(relic)
	var accent: Color = relic_meta["accent"]
	var frame: PanelContainer = main.ui.make_surface_panel(Color(0.12, 0.1, 0.14, 1.0), accent, 2, 8, 10)
	frame.custom_minimum_size = Vector2(160 if tight else (154 if compact else 182), 0)
	frame.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 5)
	frame.add_child(box)
	box.add_child(main.ui.make_relic_badge(relic, compact))
	box.add_child(main.ui.make_chip("골드 %d" % main.shop_run_service.SHOP_RELIC_COST, Color(0.34, 0.23, 0.08, 1.0), Color(1.0, 0.86, 0.46, 1.0), 12))
	var relic_text: Label = main._make_label(String(relic.get("text", "")), 11 if tight else (12 if compact else 13), Color(0.9, 0.86, 0.98, 1.0))
	relic_text.custom_minimum_size = Vector2(0, 58 if tight else 64)
	relic_text.clip_text = true
	box.add_child(relic_text)
	var relic_tags: Array[String] = main._relic_build_tags(relic)
	if not relic_tags.is_empty():
		var tag_names: Array[String] = []
		for tag in relic_tags:
			var meta: Dictionary = main._build_tag_meta().get(tag, {})
			tag_names.append("%s %s" % [String(meta.get("icon", "")), String(meta.get("name", ""))])
		var relic_tag_label: Label = main._make_label(" / ".join(tag_names), 10 if tight else 11, Color(1.0, 0.82, 0.56, 1.0))
		relic_tag_label.clip_text = true
		box.add_child(relic_tag_label)
		var promise: PanelContainer = main.ui.make_chip(main._choice_playstyle_text(relic), Color(0.12, 0.18, 0.24, 1.0), Color(0.84, 0.94, 1.0, 1.0), 10 if tight else 11)
		box.add_child(promise)
	var button: Button = main.ui.make_button("")
	button.text = "유물 구매 ▶"
	button.custom_minimum_size.x = 120
	main.ui.style_button(button, Color(0.38, 0.3, 0.14, 1.0))
	button.disabled = int(main.current_run.get("gold", 0)) < main.shop_run_service.SHOP_RELIC_COST or bool(shop_state.get("relic_bought", false))
	button.pressed.connect(Callable(self, "_buy_shop_relic"))
	box.add_child(button)
	if button.disabled:
		frame.modulate = Color(0.58, 0.6, 0.64, 0.78)
	return frame

func _shop_remove_cost() -> int:
	return main.shop_run_service.remove_cost(main.current_run.get("pending_shop", {}))

func _buy_shop_card(card_id: String) -> void:
	if main.audio_manager != null:
		main.audio_manager.play_sound("click")
	var result: Dictionary = main.shop_run_service.buy_card(main.current_run, card_id)
	if not bool(result.get("ok", false)):
		return
	main._save_run()
	main._show_shop()

func _buy_shop_relic() -> void:
	if main.audio_manager != null:
		main.audio_manager.play_sound("click")
	var result: Dictionary = main.shop_run_service.buy_relic(main.current_run, Callable(main.relic_service, "apply_on_acquire"))
	if not bool(result.get("ok", false)):
		return
	main._save_run()
	main._show_shop()

func _begin_shop_remove() -> void:
	if not main.run_store.can_remove_card(main.current_run):
		return
	if main.audio_manager != null:
		main.audio_manager.play_sound("click")
	var result: Dictionary = main.shop_run_service.begin_remove(main.current_run)
	if not bool(result.get("ok", false)):
		return
	main._save_run()
	main._show_remove_card_screen(String(result.get("reason", "상점")), String(result.get("source", "shop")))

func _buy_shop_heal() -> void:
	if main.audio_manager != null:
		main.audio_manager.play_sound("click")
	var result: Dictionary = main.shop_run_service.buy_heal(main.current_run)
	if not bool(result.get("ok", false)):
		return
	main._save_run()
	main._show_shop()

func _leave_shop() -> void:
	if main.audio_manager != null:
		main.audio_manager.play_sound("click")
	main.run_flow.leave_shop()

func _build_reference_shop(body: VBoxContainer) -> void:
	var state: Dictionary = main.current_run.get("pending_shop", {})
	var desktop: bool = main._layout_viewport_size().x >= 1100
	body.add_theme_constant_override("separation", 8 if desktop else 2)
	var title := EconomyDetail.comparison_label(main, ("상점   ·   골드 %d" if desktop else "골드 %d") % int(main.current_run.gold), EconomyDetail.TEXT, 20 if desktop else 14)
	if not desktop:
		title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	body.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 20)
	body.add_child(row)
	var stock := VBoxContainer.new()
	stock.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	stock.add_theme_constant_override("separation", 8)
	row.add_child(stock)
	var cards := HBoxContainer.new()
	cards.name = "EconomyOffers"
	cards.alignment = BoxContainer.ALIGNMENT_CENTER
	cards.add_theme_constant_override("separation", 12)
	stock.add_child(cards)
	for id in state.get("cards", []):
		var card: Dictionary = main.card_db.get_card(String(id))
		if card.is_empty():
			continue
		var stack := VBoxContainer.new()
		stack.add_theme_constant_override("separation", 6)
		cards.add_child(stack)
		var card_height := 330 if desktop else int(clampf(main._layout_viewport_size().y - 204, 160, 246))
		var face := EconomyDetail.offer_face(main, card, int(card_height * 2.0 / 3.0), card_height, not desktop, _shop_offer_text(String(id)))
		face.name = "EconomyOffer_" + String(id)
		stack.add_child(face)
		offer_cards[String(id)] = face
		var inspect := _select_shop_card.bind(String(id)) if desktop else _show_card_comparison.bind(String(id))
		Fantasy.clickable_card(face, inspect)
	preview_box = EconomyDetail.section(main, "덱 변화", 290 if desktop else 0)
	preview_box.visible = desktop
	row.add_child(preview_box)
	preview_content = EconomyDetail.add_scroll(preview_box, 260 if desktop else 0)
	preview_buy = EconomyDetail.action_button(main, "%d 골드 · 구매" % main.shop_run_service.SHOP_CARD_COST, func(): _buy_shop_card(selected_card_id), true)
	preview_buy.name = "EconomyPreviewBuy"
	preview_buy.size_flags_horizontal = Control.SIZE_SHRINK_END
	var buy_labels: Array[String] = []
	var inspect_labels: Array[String] = []
	for id in offer_cards:
		var card: Dictionary = main.card_db.get_card(String(id))
		buy_labels.append(_shop_buy_text(card))
		inspect_labels.append("%s · 확인" % String(card.get("name", "카드")))
	EconomyDetail.size_action_labels(preview_buy, buy_labels, 230)
	preview_box.add_child(preview_buy)
	var recommended := _recommended_shop_card(state)
	_select_shop_card(String(recommended.get("id", "")))
	var services := HFlowContainer.new()
	services.add_theme_constant_override("h_separation", 8)
	services.add_theme_constant_override("v_separation", 8)
	if desktop:
		stock.add_child(services)
	else:
		var service_column := VBoxContainer.new()
		service_column.name = "ShopServices"
		service_column.custom_minimum_size.x = 156
		service_column.add_theme_constant_override("separation", 8)
		row.add_child(service_column)
		service_column.add_child(services)
		services.custom_minimum_size.x = 156
		services.size_flags_horizontal = Control.SIZE_FILL
	var remove := EconomyDetail.action_button(main, "카드 제거 · %d" % _shop_remove_cost(), _begin_shop_remove)
	remove.disabled = int(main.current_run.gold) < _shop_remove_cost() or not main.run_store.can_remove_card(main.current_run)
	services.add_child(remove)
	var heal_amount := mini(main.shop_run_service.SHOP_HEAL_AMOUNT, maxi(0, int(main.current_run.max_hp) - int(main.current_run.hp)))
	var heal := EconomyDetail.action_button(main, "체력 +%d · %d 골드" % [heal_amount, main.shop_run_service.SHOP_HEAL_COST], _buy_shop_heal)
	heal.disabled = int(main.current_run.gold) < main.shop_run_service.SHOP_HEAL_COST or int(main.current_run.hp) >= int(main.current_run.max_hp)
	services.add_child(heal)
	var relic: Dictionary = state.get("relic", {})
	if not relic.is_empty():
		if desktop:
			stock.add_child(EconomyDetail.comparison_label(main, "%s · %s" % [String(relic.get("name", "유물")), String(relic.get("text", ""))], EconomyDetail.MUTED, 14))
		var buy_relic := EconomyDetail.action_button(main, "%s · %d 골드" % [String(relic.get("name", "유물")), main.shop_run_service.SHOP_RELIC_COST], _buy_shop_relic if desktop else _show_relic_comparison)
		buy_relic.tooltip_text = String(relic.get("text", ""))
		buy_relic.disabled = int(main.current_run.gold) < main.shop_run_service.SHOP_RELIC_COST or bool(state.get("relic_bought", false))
		services.add_child(buy_relic)
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	body.add_child(footer)
	footer.add_child(EconomyDetail.comparison_label(main, "덱 %d장 · 유물 %d개" % [main.current_run.deck_ids.size(), main.current_run.relic_ids.size()], EconomyDetail.MUTED, 14))
	footer.add_child(EconomyDetail.action_button(main, "덱 보기", Callable(main, "_show_collection")))
	footer.add_child(EconomyDetail.action_button(main, "나가기", _leave_shop))
	if not desktop:
		footer.get_child(0).hide()
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		footer.add_child(spacer)
		reference_inspect = EconomyDetail.action_button(main, "선택 카드 확인", func(): _show_card_comparison(selected_card_id), true)
		reference_inspect.name = "EconomyPreviewInspect"
		EconomyDetail.size_action_labels(reference_inspect, inspect_labels, 230)
		_update_shop_inspect()
		footer.add_child(reference_inspect)
		screen_action_dock = EconomyDetail.pin_mobile_footer(main, body, footer)

func _shop_offer_text(card_id: String) -> String:
	var price := "%d 골드" % main.shop_run_service.SHOP_CARD_COST
	if main.current_run.pending_shop.get("purchased_cards", []).has(card_id):
		return price + " · 품절"
	if int(main.current_run.gold) < main.shop_run_service.SHOP_CARD_COST:
		return price + " · 골드 부족"
	return price

func _shop_buy_text(card: Dictionary) -> String:
	return "%s · %s · 구매" % [String(card.get("name", "카드")), _shop_offer_text(String(card.get("id", "")))]

func _update_shop_inspect() -> void:
	if not is_instance_valid(reference_inspect):
		return
	var card: Dictionary = main.card_db.get_card(selected_card_id)
	reference_inspect.disabled = card.is_empty()
	EconomyDetail.set_action_label(reference_inspect, "%s · 확인" % String(card.get("name", "선택 카드")))

func _select_shop_card(card_id: String) -> void:
	selected_card_id = card_id
	for id in offer_cards:
		EconomyDetail.select_offer(offer_cards[id], id == card_id)
	_update_shop_inspect()
	for child in preview_content.get_children():
		preview_content.remove_child(child)
		child.queue_free()
	(preview_content.get_parent() as ScrollContainer).scroll_vertical = 0
	var card: Dictionary = main.card_db.get_card(card_id)
	if card.is_empty():
		preview_content.add_child(Fantasy.heading(main, "카드를 모두 구매했습니다", 17))
		EconomyDetail.set_action_label(preview_buy, "카드를 모두 구매했습니다")
		preview_buy.disabled = true
		return
	preview_content.add_child(EconomyDetail.comparison_label(main, String(card.get("name", "")), EconomyDetail.TEXT, 18))
	preview_content.add_child(EconomyDetail.comparison_label(main, main._card_effect_summary(card), EconomyDetail.MUTED, 14))
	preview_content.add_child(EconomyDetail.make_comparison(main, card, true))
	EconomyDetail.set_action_label(preview_buy, _shop_buy_text(card))
	preview_buy.disabled = int(main.current_run.gold) < main.shop_run_service.SHOP_CARD_COST or main.current_run.pending_shop.get("purchased_cards", []).has(card_id)

func _show_card_comparison(card_id: String) -> void:
	_close_card_comparison()
	_select_shop_card(card_id)
	var card: Dictionary = main.card_db.get_card(card_id)
	var disabled: bool = int(main.current_run.gold) < main.shop_run_service.SHOP_CARD_COST or main.current_run.pending_shop.get("purchased_cards", []).has(card_id)
	detail_overlay = EconomyDetail.show_card(main, card, _shop_offer_text(card_id) + " · 구매", _buy_shop_card.bind(card_id), disabled, _close_card_comparison)

func _show_relic_comparison() -> void:
	_close_card_comparison()
	var state: Dictionary = main.current_run.pending_shop
	var relic: Dictionary = state.get("relic", {})
	if relic.is_empty(): return
	var details := EconomyDetail.section(main, String(relic.get("text", "")))
	details.add_child(EconomyDetail.comparison_label(main, main._choice_impact_text(relic), EconomyDetail.MUTED, 16))
	var disabled: bool = int(main.current_run.gold) < main.shop_run_service.SHOP_RELIC_COST or bool(state.get("relic_bought", false))
	detail_overlay = EconomyDetail.show_detail(main, String(relic.get("name", "유물")), details, "%d 골드 · 구매" % main.shop_run_service.SHOP_RELIC_COST, _buy_shop_relic, disabled, _close_card_comparison)

func _close_card_comparison() -> void:
	if is_instance_valid(detail_overlay):
		detail_overlay.hide()
		detail_overlay.queue_free()
	detail_overlay = null
