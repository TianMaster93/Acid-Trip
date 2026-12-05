extends Control

var _planet: TextureRect


func _ready() -> void:
	GameState.is_offline_mode = false
	_build_ui()


func _process(delta: float) -> void:
	if _planet != null:
		_planet.rotation += delta * 0.12


func _build_ui() -> void:
	var bg := TextureRect.new()
	bg.texture = load("res://assets/sprites/menu/menu_background_clean.png")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(bg)

	_planet = TextureRect.new()
	_planet.texture = load("res://assets/sprites/menu/planet.png")
	_planet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_planet.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_planet.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	_planet.offset_left = -150.0
	_planet.offset_right = 150.0
	_planet.offset_top = -140.0
	_planet.offset_bottom = 160.0
	_planet.pivot_offset = Vector2(150, 150)
	_planet.modulate = Color(1, 1, 1, 0.85)
	add_child(_planet)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 28)
	margin.add_theme_constant_override("margin_bottom", 28)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "ACID TRIP"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 36)
	title.add_theme_color_override("font_color", Color(0.84, 1.0, 0.2))
	vbox.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "CARRERAS CITRICAS ONLINE"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 12)
	vbox.add_child(subtitle)

	# Selected character preview badge
	var preview_panel := PanelContainer.new()
	preview_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	vbox.add_child(preview_panel)

	var preview_hbox := HBoxContainer.new()
	preview_hbox.add_theme_constant_override("separation", 12)
	preview_panel.add_child(preview_hbox)

	var portrait := TextureRect.new()
	portrait.texture = GameState.get_portrait_texture(GameState.character_id)
	portrait.custom_minimum_size = Vector2(48, 52)
	portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	preview_hbox.add_child(portrait)

	var info_vbox := VBoxContainer.new()
	info_vbox.alignment = BoxContainer.ALIGNMENT_CENTER
	preview_hbox.add_child(info_vbox)

	var name_lbl := Label.new()
	name_lbl.text = GameState.player_name
	name_lbl.add_theme_font_size_override("font_size", 16)
	info_vbox.add_child(name_lbl)

	var char_lbl := Label.new()
	char_lbl.text = str(GameState.get_character_info(GameState.character_id)["name"])
	char_lbl.add_theme_font_size_override("font_size", 11)
	char_lbl.add_theme_color_override("font_color", Color(0.75, 0.96, 0.35))
	info_vbox.add_child(char_lbl)

	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, 12)
	vbox.add_child(spacer)

	var btn_online := Button.new()
	btn_online.text = "MULTIJUGADOR ONLINE"
	btn_online.custom_minimum_size = Vector2(0, 48)
	btn_online.add_theme_font_size_override("font_size", 16)
	btn_online.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/server_list.tscn"))
	vbox.add_child(btn_online)

	var btn_practice := Button.new()
	btn_practice.text = "PRACTICA VS BOTS"
	btn_practice.custom_minimum_size = Vector2(0, 46)
	btn_practice.add_theme_font_size_override("font_size", 15)
	btn_practice.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/practice_setup.tscn"))
	vbox.add_child(btn_practice)

	var btn_options := Button.new()
	btn_options.text = "OPCIONES Y PERSONAJE"
	btn_options.custom_minimum_size = Vector2(0, 44)
	btn_options.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/options.tscn"))
	vbox.add_child(btn_options)

	var btn_exit := Button.new()
	btn_exit.text = "SALIR"
	btn_exit.custom_minimum_size = Vector2(0, 40)
	btn_exit.pressed.connect(func(): get_tree().quit())
	vbox.add_child(btn_exit)

	var version_lbl := Label.new()
	version_lbl.text = "v2.0 Godot + WS | %s" % GameState.server_url
	version_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	version_lbl.add_theme_font_size_override("font_size", 10)
	version_lbl.modulate = Color(0.85, 0.9, 0.85, 0.8)
	vbox.add_child(version_lbl)
