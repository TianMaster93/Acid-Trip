extends Control

var _room_title: Label
var _room_meta: Label
var _players_vbox: VBoxContainer
var _error_label: Label
var _action_btn: Button
var _is_local_ready: bool = false
var _is_local_host: bool = false


func _ready() -> void:
	_build_ui()
	_connect_signals()
	_refresh_room(GameState.current_room)


func _exit_tree() -> void:
	_disconnect_signals()


func _connect_signals() -> void:
	NetworkClient.room_updated.connect(_on_room_updated)
	NetworkClient.room_left.connect(_on_room_left)
	NetworkClient.disconnected.connect(_on_disconnected)
	NetworkClient.countdown_tick.connect(_on_countdown_or_start)
	NetworkClient.race_started.connect(_on_race_started)
	NetworkClient.server_error.connect(_on_server_error)


func _disconnect_signals() -> void:
	if NetworkClient.room_updated.is_connected(_on_room_updated):
		NetworkClient.room_updated.disconnect(_on_room_updated)
	if NetworkClient.room_left.is_connected(_on_room_left):
		NetworkClient.room_left.disconnect(_on_room_left)
	if NetworkClient.disconnected.is_connected(_on_disconnected):
		NetworkClient.disconnected.disconnect(_on_disconnected)
	if NetworkClient.countdown_tick.is_connected(_on_countdown_or_start):
		NetworkClient.countdown_tick.disconnect(_on_countdown_or_start)
	if NetworkClient.race_started.is_connected(_on_race_started):
		NetworkClient.race_started.disconnect(_on_race_started)
	if NetworkClient.server_error.is_connected(_on_server_error):
		NetworkClient.server_error.disconnect(_on_server_error)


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
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_bottom", 14)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	margin.add_child(vbox)

	_room_title = Label.new()
	_room_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_title.clip_text = true
	_room_title.add_theme_font_size_override("font_size", 16)
	_room_title.add_theme_color_override("font_color", Color(0.84, 1.0, 0.2))
	vbox.add_child(_room_title)

	_room_meta = Label.new()
	_room_meta.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_room_meta.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_room_meta.add_theme_font_size_override("font_size", 9)
	vbox.add_child(_room_meta)

	_error_label = Label.new()
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_label.add_theme_font_size_override("font_size", 9)
	_error_label.add_theme_color_override("font_color", Color(1.0, 0.45, 0.4))
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_error_label)

	var list_panel := PanelContainer.new()
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(list_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_panel.add_child(scroll)

	_players_vbox = VBoxContainer.new()
	_players_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_players_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_players_vbox)

	_action_btn = Button.new()
	_action_btn.clip_text = true
	_action_btn.custom_minimum_size = Vector2(0, 44)
	_action_btn.add_theme_font_size_override("font_size", 12)
	_action_btn.pressed.connect(_on_action_pressed)
	vbox.add_child(_action_btn)

	var leave_btn := Button.new()
	leave_btn.text = "SALIR DE SALA"
	leave_btn.clip_text = true
	leave_btn.custom_minimum_size = Vector2(0, 38)
	leave_btn.add_theme_font_size_override("font_size", 10)
	leave_btn.pressed.connect(_on_leave_pressed)
	vbox.add_child(leave_btn)


func _refresh_room(room: Dictionary) -> void:
	if room.is_empty():
		return

	var lock_txt := " | Priv" if bool(room.get("hasPassword", false)) else " | Pub"
	_room_title.text = str(room.get("name", "Sala"))
	var players: Array = room.get("players", [])
	_room_meta.text = "%dp | %d/%d jug%s" % [
		int(room.get("distance", 500)),
		players.size(),
		int(room.get("maxPlayers", 6)),
		lock_txt,
	]

	for child in _players_vbox.get_children():
		child.queue_free()

	_is_local_host = str(room.get("hostId", "")) == GameState.client_id
	_is_local_ready = false
	var all_guests_ready := true

	for p in players:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var p_id := str(p.get("id", ""))
		var p_name := str(p.get("name", "Jugador"))
		var p_char := str(p.get("character", "lemon_1"))
		var p_host := bool(p.get("isHost", false))
		var p_ready := bool(p.get("ready", false))

		if p_id == GameState.client_id:
			_is_local_ready = p_ready
		if not p_host and not p_ready:
			all_guests_ready = false

		var card := PanelContainer.new()
		_players_vbox.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		card.add_child(row)

		var portrait := TextureRect.new()
		portrait.texture = GameState.get_portrait_texture(p_char)
		portrait.custom_minimum_size = Vector2(36, 36)
		portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		row.add_child(portrait)

		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_child(info)

		var you_tag := " (Vos)" if p_id == GameState.client_id else ""
		var name_lbl := Label.new()
		name_lbl.text = "%s%s" % [p_name, you_tag]
		name_lbl.clip_text = true
		name_lbl.add_theme_font_size_override("font_size", 10)
		info.add_child(name_lbl)

		var char_lbl := Label.new()
		char_lbl.text = str(GameState.get_character_info(p_char)["name"])
		char_lbl.clip_text = true
		char_lbl.add_theme_font_size_override("font_size", 8)
		char_lbl.modulate = Color(0.85, 0.9, 0.85, 0.85)
		info.add_child(char_lbl)

		var badge := Label.new()
		badge.text = "HOST" if p_host else ("LISTO" if p_ready else "ESPERA")
		badge.add_theme_font_size_override("font_size", 9)
		if p_host:
			badge.add_theme_color_override("font_color", Color(1.0, 0.88, 0.25))
		elif p_ready:
			badge.add_theme_color_override("font_color", Color(0.45, 1.0, 0.45))
		else:
			badge.add_theme_color_override("font_color", Color(0.85, 0.65, 0.45))
		row.add_child(badge)

	if _is_local_host:
		_action_btn.text = "INICIAR CARRERA"
		_action_btn.disabled = not all_guests_ready
	else:
		_action_btn.disabled = false
		_action_btn.text = "NO LISTO" if _is_local_ready else "ESTOY LISTO"


func _on_action_pressed() -> void:
	_error_label.text = ""
	if _is_local_host:
		NetworkClient.start_race()
	else:
		NetworkClient.set_ready(not _is_local_ready)


func _on_leave_pressed() -> void:
	NetworkClient.leave_room()
	get_tree().change_scene_to_file("res://scenes/server_list.tscn")


func _on_room_updated(room: Dictionary) -> void:
	_refresh_room(room)


func _on_room_left(_reason: String) -> void:
	get_tree().change_scene_to_file("res://scenes/server_list.tscn")


func _on_disconnected(_reason: String) -> void:
	get_tree().change_scene_to_file("res://scenes/server_list.tscn")


func _on_countdown_or_start(_seconds: int) -> void:
	get_tree().change_scene_to_file("res://scenes/city_stage.tscn")


func _on_race_started(_data: Dictionary) -> void:
	get_tree().change_scene_to_file("res://scenes/city_stage.tscn")


func _on_server_error(_code: String, message: String) -> void:
	_error_label.text = message
