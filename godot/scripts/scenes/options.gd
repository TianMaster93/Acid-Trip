extends Control

var _name_input: LineEdit
var _url_input: LineEdit
var _volume_slider: HSlider
var _volume_label: Label
var _char_portrait: TextureRect
var _char_tracker: TextureRect
var _char_name_label: Label
var _status_label: Label
var _selected_char_idx: int = 0


func _ready() -> void:
	_selected_char_idx = max(0, GameState.get_character_index(GameState.character_id))
	_build_ui()
	_refresh_character_preview()


func _build_ui() -> void:
	var bg := TextureRect.new()
	bg.texture = load("res://assets/sprites/menu/multiplayer_lobby.png")
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 14)
	margin.add_theme_constant_override("margin_right", 14)
	margin.add_theme_constant_override("margin_top", 66)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var root_vbox := VBoxContainer.new()
	root_vbox.add_theme_constant_override("separation", 8)
	margin.add_child(root_vbox)

	var header := Label.new()
	header.text = "OPCIONES"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 16)
	header.add_theme_color_override("font_color", Color(0.84, 1.0, 0.2))
	root_vbox.add_child(header)

	# Player profile panel
	var profile_panel := PanelContainer.new()
	root_vbox.add_child(profile_panel)
	var profile_vbox := VBoxContainer.new()
	profile_vbox.add_theme_constant_override("separation", 6)
	profile_panel.add_child(profile_vbox)

	var name_title := Label.new()
	name_title.text = "NOMBRE"
	name_title.add_theme_font_size_override("font_size", 9)
	profile_vbox.add_child(name_title)

	_name_input = LineEdit.new()
	_name_input.text = GameState.player_name
	_name_input.max_length = 18
	_name_input.placeholder_text = "Tu nombre..."
	_name_input.add_theme_font_size_override("font_size", 10)
	profile_vbox.add_child(_name_input)

	var char_title := Label.new()
	char_title.text = "PERSONAJE (8)"
	char_title.add_theme_font_size_override("font_size", 9)
	profile_vbox.add_child(char_title)

	var char_row := HBoxContainer.new()
	char_row.alignment = BoxContainer.ALIGNMENT_CENTER
	char_row.add_theme_constant_override("separation", 8)
	profile_vbox.add_child(char_row)

	var prev_btn := Button.new()
	prev_btn.text = "<"
	prev_btn.custom_minimum_size = Vector2(36, 46)
	prev_btn.pressed.connect(func(): _cycle_character(-1))
	char_row.add_child(prev_btn)

	var preview_box := VBoxContainer.new()
	preview_box.alignment = BoxContainer.ALIGNMENT_CENTER
	preview_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	char_row.add_child(preview_box)

	var icons_row := HBoxContainer.new()
	icons_row.alignment = BoxContainer.ALIGNMENT_CENTER
	icons_row.add_theme_constant_override("separation", 8)
	preview_box.add_child(icons_row)

	_char_portrait = TextureRect.new()
	_char_portrait.custom_minimum_size = Vector2(54, 54)
	_char_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_char_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icons_row.add_child(_char_portrait)

	_char_tracker = TextureRect.new()
	_char_tracker.custom_minimum_size = Vector2(22, 22)
	_char_tracker.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_char_tracker.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icons_row.add_child(_char_tracker)

	_char_name_label = Label.new()
	_char_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_char_name_label.clip_text = true
	_char_name_label.add_theme_font_size_override("font_size", 9)
	preview_box.add_child(_char_name_label)

	var next_btn := Button.new()
	next_btn.text = ">"
	next_btn.custom_minimum_size = Vector2(36, 46)
	next_btn.pressed.connect(func(): _cycle_character(1))
	char_row.add_child(next_btn)

	# Network panel
	var net_panel := PanelContainer.new()
	root_vbox.add_child(net_panel)
	var net_vbox := VBoxContainer.new()
	net_vbox.add_theme_constant_override("separation", 6)
	net_panel.add_child(net_vbox)

	var url_title := Label.new()
	url_title.text = "SERVIDOR WS (ws:// o wss://)"
	url_title.add_theme_font_size_override("font_size", 9)
	net_vbox.add_child(url_title)

	_url_input = LineEdit.new()
	_url_input.text = GameState.server_url
	_url_input.placeholder_text = GameState.get_default_server_url()
	_url_input.add_theme_font_size_override("font_size", 9)
	net_vbox.add_child(_url_input)

	var reset_url_btn := Button.new()
	reset_url_btn.text = "USAR POR DEFECTO"
	reset_url_btn.clip_text = true
	reset_url_btn.add_theme_font_size_override("font_size", 9)
	reset_url_btn.pressed.connect(func(): _url_input.text = GameState.get_default_server_url())
	net_vbox.add_child(reset_url_btn)

	# Audio panel
	var audio_panel := PanelContainer.new()
	root_vbox.add_child(audio_panel)
	var audio_vbox := VBoxContainer.new()
	audio_vbox.add_theme_constant_override("separation", 4)
	audio_panel.add_child(audio_vbox)

	_volume_label = Label.new()
	_volume_label.text = "MUSICA: %d%%" % int(round(GameState.music_volume * 100.0))
	_volume_label.add_theme_font_size_override("font_size", 9)
	audio_vbox.add_child(_volume_label)

	_volume_slider = HSlider.new()
	_volume_slider.min_value = 0.0
	_volume_slider.max_value = 1.0
	_volume_slider.step = 0.05
	_volume_slider.value = GameState.music_volume
	_volume_slider.value_changed.connect(_on_volume_changed)
	audio_vbox.add_child(_volume_slider)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 9)
	_status_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.45))
	root_vbox.add_child(_status_label)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root_vbox.add_child(spacer)

	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 8)
	root_vbox.add_child(footer)

	var back_btn := Button.new()
	back_btn.text = "VOLVER"
	back_btn.clip_text = true
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_btn.custom_minimum_size = Vector2(0, 40)
	back_btn.add_theme_font_size_override("font_size", 11)
	back_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	footer.add_child(back_btn)

	var save_btn := Button.new()
	save_btn.text = "GUARDAR"
	save_btn.clip_text = true
	save_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	save_btn.custom_minimum_size = Vector2(0, 40)
	save_btn.add_theme_font_size_override("font_size", 11)
	save_btn.pressed.connect(_on_save_pressed)
	footer.add_child(save_btn)


func _cycle_character(delta: int) -> void:
	_selected_char_idx = (_selected_char_idx + delta + GameState.CHARACTERS.size()) % GameState.CHARACTERS.size()
	_refresh_character_preview()


func _refresh_character_preview() -> void:
	var info: Dictionary = GameState.CHARACTERS[_selected_char_idx]
	var char_id: String = info["id"]
	_char_portrait.texture = GameState.get_portrait_texture(char_id)
	_char_tracker.texture = GameState.get_tracker_texture(char_id)
	_char_name_label.text = "%s (%d/%d)" % [info["name"], _selected_char_idx + 1, GameState.CHARACTERS.size()]


func _on_volume_changed(val: float) -> void:
	GameState.music_volume = val
	GameState.apply_music_volume()
	_volume_label.text = "MUSICA: %d%%" % int(round(val * 100.0))


func _on_save_pressed() -> void:
	var clean_name := _name_input.text.strip_edges()
	if not clean_name.is_empty():
		GameState.player_name = clean_name
	var clean_url := _url_input.text.strip_edges()
	if clean_url.begins_with("ws://") or clean_url.begins_with("wss://"):
		GameState.server_url = clean_url
	else:
		_status_label.text = "URL invalida (usa ws:// o wss://)"
		_status_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
		return

	GameState.character_id = GameState.CHARACTERS[_selected_char_idx]["id"]
	GameState.save_settings()
	if NetworkClient.is_ws_connected():
		NetworkClient.send_hello(GameState.player_name, GameState.character_id)

	_status_label.text = "Guardado!"
	_status_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.45))
