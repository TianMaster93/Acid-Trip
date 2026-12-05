extends Control

var _char_portrait: TextureRect
var _char_name_label: Label
var _distance_option: OptionButton
var _bots_option: OptionButton
var _diff_option: OptionButton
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

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 10)
	margin.add_child(vbox)

	var title := Label.new()
	title.text = "PRACTICA VS BOTS"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(0.84, 1.0, 0.2))
	vbox.add_child(title)

	# Character picker
	var char_panel := PanelContainer.new()
	vbox.add_child(char_panel)
	var char_vbox := VBoxContainer.new()
	char_vbox.add_theme_constant_override("separation", 6)
	char_panel.add_child(char_vbox)

	var char_lbl := Label.new()
	char_lbl.text = "TU PERSONAJE"
	char_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	char_lbl.add_theme_font_size_override("font_size", 9)
	char_vbox.add_child(char_lbl)

	var char_row := HBoxContainer.new()
	char_row.alignment = BoxContainer.ALIGNMENT_CENTER
	char_row.add_theme_constant_override("separation", 8)
	char_vbox.add_child(char_row)

	var prev_btn := Button.new()
	prev_btn.text = "<"
	prev_btn.custom_minimum_size = Vector2(38, 48)
	prev_btn.pressed.connect(func(): _cycle_char(-1))
	char_row.add_child(prev_btn)

	var mid := VBoxContainer.new()
	mid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mid.alignment = BoxContainer.ALIGNMENT_CENTER
	char_row.add_child(mid)

	_char_portrait = TextureRect.new()
	_char_portrait.custom_minimum_size = Vector2(58, 58)
	_char_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_char_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	mid.add_child(_char_portrait)

	_char_name_label = Label.new()
	_char_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_char_name_label.clip_text = true
	_char_name_label.add_theme_font_size_override("font_size", 10)
	mid.add_child(_char_name_label)

	var next_btn := Button.new()
	next_btn.text = ">"
	next_btn.custom_minimum_size = Vector2(38, 48)
	next_btn.pressed.connect(func(): _cycle_char(1))
	char_row.add_child(next_btn)

	# Race settings panel
	var cfg_panel := PanelContainer.new()
	vbox.add_child(cfg_panel)
	var cfg_vbox := VBoxContainer.new()
	cfg_vbox.add_theme_constant_override("separation", 8)
	cfg_panel.add_child(cfg_vbox)

	var dist_lbl := Label.new()
	dist_lbl.text = "DISTANCIA"
	dist_lbl.add_theme_font_size_override("font_size", 9)
	cfg_vbox.add_child(dist_lbl)

	_distance_option = OptionButton.new()
	_distance_option.add_item("Corta (250)", 250)
	_distance_option.add_item("Media (500)", 500)
	_distance_option.add_item("Larga (1000)", 1000)
	_distance_option.selected = 1
	cfg_vbox.add_child(_distance_option)

	var bots_lbl := Label.new()
	bots_lbl.text = "BOTS RIVALES"
	bots_lbl.add_theme_font_size_override("font_size", 9)
	cfg_vbox.add_child(bots_lbl)

	_bots_option = OptionButton.new()
	for count in [1, 2, 3, 4, 5]:
		_bots_option.add_item("%d bot%s" % [count, "" if count == 1 else "s"], count)
	_bots_option.selected = 2
	cfg_vbox.add_child(_bots_option)

	var diff_lbl := Label.new()
	diff_lbl.text = "DIFICULTAD"
	diff_lbl.add_theme_font_size_override("font_size", 9)
	cfg_vbox.add_child(diff_lbl)

	_diff_option = OptionButton.new()
	_diff_option.add_item("Facil", 0)
	_diff_option.add_item("Normal", 1)
	_diff_option.add_item("Dificil", 2)
	_diff_option.selected = 1
	cfg_vbox.add_child(_diff_option)

	var tip := Label.new()
	tip.text = "Desliza abajo en la pista (multi-touch) o usa Espacio / Flecha Abajo en PC."
	tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip.add_theme_font_size_override("font_size", 9)
	vbox.add_child(tip)

	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(spacer)

	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	vbox.add_child(actions)

	var back_btn := Button.new()
	back_btn.text = "VOLVER"
	back_btn.clip_text = true
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_btn.custom_minimum_size = Vector2(0, 42)
	back_btn.add_theme_font_size_override("font_size", 11)
	back_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/main_menu.tscn"))
	actions.add_child(back_btn)

	var start_btn := Button.new()
	start_btn.text = "CORRER!"
	start_btn.clip_text = true
	start_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	start_btn.custom_minimum_size = Vector2(0, 42)
	start_btn.add_theme_font_size_override("font_size", 11)
	start_btn.pressed.connect(_on_start_pressed)
	actions.add_child(start_btn)


func _cycle_char(delta: int) -> void:
	_selected_char_idx = (_selected_char_idx + delta + GameState.CHARACTERS.size()) % GameState.CHARACTERS.size()
	_refresh_character_preview()


func _refresh_character_preview() -> void:
	var info: Dictionary = GameState.CHARACTERS[_selected_char_idx]
	_char_portrait.texture = GameState.get_portrait_texture(info["id"])
	_char_name_label.text = str(info["name"])


func _on_start_pressed() -> void:
	GameState.character_id = GameState.CHARACTERS[_selected_char_idx]["id"]
	GameState.save_settings()
	GameState.is_offline_mode = true
	GameState.offline_distance = _distance_option.get_selected_id()
	GameState.race_distance = GameState.offline_distance
	GameState.offline_bot_count = _bots_option.get_selected_id()
	var diffs := ["easy", "normal", "hard"]
	GameState.offline_difficulty = diffs[_diff_option.selected]
	GameState.initial_countdown_seconds = 3
	get_tree().change_scene_to_file("res://scenes/city_stage.tscn")
