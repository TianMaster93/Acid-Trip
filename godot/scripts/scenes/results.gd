extends Control


func _ready() -> void:
	_build_ui()


func _build_ui() -> void:
	var bg := TextureRect.new()
	bg.texture = load("res://assets/sprites/menu/menu_background_clean.png")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 16)
	margin.add_theme_constant_override("margin_right", 16)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "RESULTADOS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 26)
	title.add_theme_color_override("font_color", Color(0.84, 1.0, 0.2))
	vbox.add_child(title)

	var winner_lbl := Label.new()
	if not GameState.last_rankings.is_empty():
		var first: Dictionary = GameState.last_rankings[0]
		winner_lbl.text = "GANADOR: %s (%s)" % [
			str(first.get("name", "Jugador")),
			GameState.format_time_ms(first.get("finishTimeMs", null)),
		]
	else:
		winner_lbl.text = "CARRERA FINALIZADA"
	winner_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	winner_lbl.add_theme_font_size_override("font_size", 14)
	winner_lbl.add_theme_color_override("font_color", Color(1.0, 0.9, 0.35))
	vbox.add_child(winner_lbl)

	var list_panel := PanelContainer.new()
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(list_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_panel.add_child(scroll)

	var list_vbox := VBoxContainer.new()
	list_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_vbox.add_theme_constant_override("separation", 8)
	scroll.add_child(list_vbox)

	var local_id := "local" if GameState.is_offline_mode else GameState.client_id
	for entry in GameState.last_rankings:
		if typeof(entry) != TYPE_DICTIONARY:
			continue
		var rank := int(entry.get("rank", 0))
		var p_id := str(entry.get("id", ""))
		var p_name := str(entry.get("name", "Jugador"))
		var p_char := str(entry.get("character", "lemon_1"))
		var p_pos := int(entry.get("position", 0))
		var p_finished := bool(entry.get("finished", false))
		var p_time: Variant = entry.get("finishTimeMs", null)

		var card := PanelContainer.new()
		list_vbox.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		card.add_child(row)

		var rank_lbl := Label.new()
		rank_lbl.text = "#%d" % rank
		rank_lbl.custom_minimum_size = Vector2(30, 0)
		rank_lbl.add_theme_font_size_override("font_size", 16)
		match rank:
			1:
				rank_lbl.add_theme_color_override("font_color", Color(1.0, 0.86, 0.2))
			2:
				rank_lbl.add_theme_color_override("font_color", Color(0.84, 0.88, 0.94))
			3:
				rank_lbl.add_theme_color_override("font_color", Color(0.92, 0.58, 0.3))
		row.add_child(rank_lbl)

		var icon := TextureRect.new()
		icon.texture = GameState.get_portrait_texture(p_char)
		icon.custom_minimum_size = Vector2(38, 38)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(icon)

		var name_lbl := Label.new()
		name_lbl.text = "%s%s" % [p_name, " (Vos)" if p_id == local_id else ""]
		name_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		name_lbl.add_theme_font_size_override("font_size", 13)
		if p_id == local_id:
			name_lbl.add_theme_color_override("font_color", Color(0.84, 1.0, 0.25))
		row.add_child(name_lbl)

		var time_lbl := Label.new()
		if p_finished:
			time_lbl.text = GameState.format_time_ms(p_time)
		else:
			time_lbl.text = "DNF (%d/%d)" % [p_pos, GameState.race_distance]
		time_lbl.add_theme_font_size_override("font_size", 12)
		row.add_child(time_lbl)

	if GameState.is_offline_mode:
		var rematch_btn := Button.new()
		rematch_btn.text = "REVANCHA"
		rematch_btn.custom_minimum_size = Vector2(0, 46)
		rematch_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/city_stage.tscn"))
		vbox.add_child(rematch_btn)

		var cfg_btn := Button.new()
		cfg_btn.text = "CAMBIAR BOTS / DISTANCIA"
		cfg_btn.custom_minimum_size = Vector2(0, 40)
		cfg_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/practice_setup.tscn"))
		vbox.add_child(cfg_btn)
	else:
		var lobby_btn := Button.new()
		lobby_btn.text = "VOLVER AL LOBBY"
		lobby_btn.custom_minimum_size = Vector2(0, 46)
		lobby_btn.pressed.connect(_on_return_lobby)
		vbox.add_child(lobby_btn)

	var menu_btn := Button.new()
	menu_btn.text = "MENU PRINCIPAL"
	menu_btn.custom_minimum_size = Vector2(0, 42)
	menu_btn.pressed.connect(_on_main_menu)
	vbox.add_child(menu_btn)


func _on_return_lobby() -> void:
	if NetworkClient.is_ws_connected() and not GameState.current_room.is_empty():
		NetworkClient.return_to_lobby()
		get_tree().change_scene_to_file("res://scenes/lobby.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/server_list.tscn")


func _on_main_menu() -> void:
	if not GameState.is_offline_mode and NetworkClient.is_ws_connected():
		NetworkClient.leave_room()
		NetworkClient.disconnect_from_server()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
