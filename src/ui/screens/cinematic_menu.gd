extends RefCounted
const Tokens = preload("res://src/ui/styles/ui_tokens.gd")
const Layout = preload("res://src/ui/screens/screen_layout.gd")
var main: Node

func _init(value: Node) -> void:
	main = value

func build(body: VBoxContainer) -> void:
	var viewport: Vector2 = main._layout_viewport_size()
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	body.add_child(header)
	var title: Label = main.ui.make_label("Card Draft", 24, Tokens.TEXT_PRIMARY)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title.autowrap_mode = TextServer.AUTOWRAP_OFF
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	var currency: Label = Layout.label(main, "영혼석 %s" % main._format_large_number(int(main.player_profile.get("soul_stones", 0))))
	currency.autowrap_mode = TextServer.AUTOWRAP_OFF
	header.add_child(currency)
	for entry in [["도감", "_show_compendium"], ["성장", "_show_meta_upgrade"], ["설정", "_show_settings"]]:
		var button: Button = main.ui.make_dock_action_button(entry[0], "", Tokens.ACCENT_TEAL, false, 72)
		button.custom_minimum_size = Vector2(72, 44)
		button.size_flags_horizontal = Control.SIZE_FILL
		button.focus_mode = Control.FOCUS_ALL
		button.pressed.connect(Callable(main, entry[1]))
		header.add_child(button)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 24)
	# Keep the artwork and the expedition panel in the visible scroll region.
	row.custom_minimum_size.y = maxf(150, viewport.y - main.mobile_bottom_inset - 16.0 - header.get_combined_minimum_size().y - body.get_theme_constant("separation") * 2.0 - 4.0)
	body.add_child(row)
	var hero := TextureRect.new()
	hero.texture = load("res://assets/backgrounds/king_commander_v1.png")
	hero.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hero.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hero.custom_minimum_size = Vector2(0, 150)
	hero.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(hero)
	var column := CenterContainer.new()
	column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(column)
	var panel: PanelContainer = main.ui.make_surface_panel(Tokens.SURFACE, Tokens.BORDER, 1, 8, 22)
	panel.custom_minimum_size.x = minf(430, viewport.x * 0.42)
	column.add_child(panel)
	var info := VBoxContainer.new()
	info.add_theme_constant_override("separation", 12)
	panel.add_child(info)
	var has_run: bool = not main.current_run.is_empty()
	var heading: Label = main.ui.make_label("Act %d · %s" % [main.current_run.get("act", 1), main._current_race_meta().get("name", "")] if has_run else "새로운 원정", 32, Tokens.TEXT_PRIMARY)
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	info.add_child(heading)
	info.add_child(Layout.label(main, main._main_menu_next_action_text()))
	if has_run:
		info.add_child(Layout.label(main, "체력 %d/%d · 골드 %d · 덱 %d장" % [main.current_run.hp, main.current_run.max_hp, main.current_run.gold, main.current_run.deck_ids.size()], true))
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	info.add_child(actions)
	if has_run:
		var resume: Button = main.ui.make_dock_action_button("이어하기", "", Tokens.ACCENT_GOLD, true, 140)
		resume.focus_mode = Control.FOCUS_ALL
		resume.pressed.connect(Callable(main, "_continue_run"))
		actions.add_child(resume)
	var start: Button = main.ui.make_dock_action_button("새 런 시작", "", Tokens.ACCENT_GOLD, not has_run, 140)
	start.focus_mode = Control.FOCUS_ALL
	start.pressed.connect(Callable(main, "_start_new_run"))
	actions.add_child(start)
	var recent_count: int = main._recent_runs().size()
	if recent_count > 0:
		info.add_child(Layout.label(main, "최근 원정 %d회" % recent_count, true))
