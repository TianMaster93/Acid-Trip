extends Control

const MAX_AUTO_RETRIES: int = 12
const RETRY_DELAY_SEC: float = 4.5

var _status_label: Label
var _error_label: Label
var _name_input: LineEdit
var _char_portrait: TextureRect
var _char_label: Label
var _rooms_vbox: VBoxContainer
var _selected_char_idx: int = 0
var _retry_attempt: int = 0
var _retry_timer: float = 0.0
var _waiting_retry: bool = false
var _connect_elapsed: float = 0.0
var _ever_connected: bool = false

# Create room modal
var _create_modal: ColorRect
var _room_name_input: LineEdit
var _room_dist_option: OptionButton
var _room_max_option: OptionButton
var _room_pass_input: LineEdit

# Password prompt modal
var _pass_modal: ColorRect
var _join_pass_input: LineEdit
var _pending_room_id: String = ""


func _ready() -> void:
	GameState.is_offline_mode = false
	_selected_char_idx = max(0, GameState.get_character_index(GameState.character_id))
	_build_ui()
	_refresh_character_preview()
	_connect_signals()

	if NetworkClient.is_ws_connected():
		_ever_connected = true
		_set_status("Conectado: %s" % GameState.server_url, Color(0.55, 1.0, 0.45))
		NetworkClient.send_hello(GameState.player_name, GameState.character_id)
		NetworkClient.request_rooms()
	else:
		_begin_connection(false)


func _process(delta: float) -> void:
	if NetworkClient.is_ws_connecting():
		_connect_elapsed += delta
		if _connect_elapsed >= 4.0 and _retry_attempt == 0 and _is_remote_server():
			_set_status("Despertando servidor... puede tardar ~40s", Color(1.0, 0.85, 0.3))
	elif _waiting_retry:
		_retry_timer -= delta
		if _retry_timer <= 0.0:
			_waiting_retry = false
			_connect_elapsed = 0.0
			GameState.prewarm_server(true)
			NetworkClient.connect_to_server(GameState.server_url)


func _is_remote_server() -> bool:
	return GameState.server_url.begins_with("wss://") or OS.has_feature("web")


func _begin_connection(reset_retries: bool) -> void:
	if reset_retries:
		_retry_attempt = 0
	_waiting_retry = false
	_connect_elapsed = 0.0
	_set_status("Conectando...", Color(1.0, 0.9, 0.35))
	if _is_remote_server():
		_render_empty_rooms("Conectando al servidor...\nSi estuvo inactivo, puede tardar ~30-50s en despertar.")
		GameState.prewarm_server(reset_retries)
	NetworkClient.connect_to_server(GameState.server_url)


func _exit_tree() -> void:
	_disconnect_signals()


func _connect_signals() -> void:
	NetworkClient.connected.connect(_on_ws_connected)
	NetworkClient.disconnected.connect(_on_ws_disconnected)
	NetworkClient.rooms_updated.connect(_on_rooms_updated)
	NetworkClient.room_joined.connect(_on_room_joined)
	NetworkClient.server_error.connect(_on_server_error)


func _disconnect_signals() -> void:
	if NetworkClient.connected.is_connected(_on_ws_connected):
		NetworkClient.connected.disconnect(_on_ws_connected)
	if NetworkClient.disconnected.is_connected(_on_ws_disconnected):
		NetworkClient.disconnected.disconnect(_on_ws_disconnected)
	if NetworkClient.rooms_updated.is_connected(_on_rooms_updated):
		NetworkClient.rooms_updated.disconnect(_on_rooms_updated)
	if NetworkClient.room_joined.is_connected(_on_room_joined):
		NetworkClient.room_joined.disconnect(_on_room_joined)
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
	margin.add_theme_constant_override("margin_left", 12)
	margin.add_theme_constant_override("margin_right", 12)
	margin.add_theme_constant_override("margin_top", 64)
	margin.add_theme_constant_override("margin_bottom", 12)
	add_child(margin)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	margin.add_child(vbox)

	var header := Label.new()
	header.text = "SALAS ONLINE"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.add_theme_font_size_override("font_size", 16)
	header.add_theme_color_override("font_color", Color(0.84, 1.0, 0.2))
	vbox.add_child(header)

	_status_label = Label.new()
	_status_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status_label.add_theme_font_size_override("font_size", 8)
	vbox.add_child(_status_label)

	# Player quick bar
	var profile_panel := PanelContainer.new()
	vbox.add_child(profile_panel)
	var profile_hbox := HBoxContainer.new()
	profile_hbox.add_theme_constant_override("separation", 6)
	profile_panel.add_child(profile_hbox)

	var prev_btn := Button.new()
	prev_btn.text = "<"
	prev_btn.custom_minimum_size = Vector2(26, 40)
	prev_btn.pressed.connect(func(): _cycle_char(-1))
	profile_hbox.add_child(prev_btn)

	_char_portrait = TextureRect.new()
	_char_portrait.custom_minimum_size = Vector2(40, 40)
	_char_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_char_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	profile_hbox.add_child(_char_portrait)

	var next_btn := Button.new()
	next_btn.text = ">"
	next_btn.custom_minimum_size = Vector2(26, 40)
	next_btn.pressed.connect(func(): _cycle_char(1))
	profile_hbox.add_child(next_btn)

	var name_vbox := VBoxContainer.new()
	name_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	profile_hbox.add_child(name_vbox)

	_name_input = LineEdit.new()
	_name_input.text = GameState.player_name
	_name_input.max_length = 18
	_name_input.placeholder_text = "Nombre"
	_name_input.add_theme_font_size_override("font_size", 10)
	_name_input.text_changed.connect(_on_name_changed)
	name_vbox.add_child(_name_input)

	_char_label = Label.new()
	_char_label.clip_text = true
	_char_label.add_theme_font_size_override("font_size", 8)
	_char_label.add_theme_color_override("font_color", Color(0.76, 0.96, 0.35))
	name_vbox.add_child(_char_label)

	_error_label = Label.new()
	_error_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_error_label.add_theme_font_size_override("font_size", 9)
	_error_label.add_theme_color_override("font_color", Color(1.0, 0.42, 0.38))
	_error_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vbox.add_child(_error_label)

	# Rooms list panel
	var list_panel := PanelContainer.new()
	list_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	vbox.add_child(list_panel)

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list_panel.add_child(scroll)

	_rooms_vbox = VBoxContainer.new()
	_rooms_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_vbox.add_theme_constant_override("separation", 6)
	scroll.add_child(_rooms_vbox)

	_render_empty_rooms("Esperando lista de salas...")

	# Action buttons
	var top_actions := HBoxContainer.new()
	top_actions.add_theme_constant_override("separation", 6)
	vbox.add_child(top_actions)

	var create_btn := Button.new()
	create_btn.text = "CREAR SALA"
	create_btn.clip_text = true
	create_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	create_btn.custom_minimum_size = Vector2(0, 40)
	create_btn.add_theme_font_size_override("font_size", 10)
	create_btn.pressed.connect(func(): _create_modal.visible = true)
	top_actions.add_child(create_btn)

	var refresh_btn := Button.new()
	refresh_btn.text = "RECARGAR"
	refresh_btn.clip_text = true
	refresh_btn.custom_minimum_size = Vector2(105, 40)
	refresh_btn.add_theme_font_size_override("font_size", 10)
	refresh_btn.pressed.connect(_on_refresh_pressed)
	top_actions.add_child(refresh_btn)

	var bottom_actions := HBoxContainer.new()
	bottom_actions.add_theme_constant_override("separation", 6)
	vbox.add_child(bottom_actions)

	var back_btn := Button.new()
	back_btn.text = "MENU"
	back_btn.clip_text = true
	back_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	back_btn.custom_minimum_size = Vector2(0, 38)
	back_btn.add_theme_font_size_override("font_size", 10)
	back_btn.pressed.connect(_on_back_pressed)
	bottom_actions.add_child(back_btn)

	var opt_btn := Button.new()
	opt_btn.text = "OPCIONES"
	opt_btn.clip_text = true
	opt_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	opt_btn.custom_minimum_size = Vector2(0, 38)
	opt_btn.add_theme_font_size_override("font_size", 10)
	opt_btn.pressed.connect(func(): get_tree().change_scene_to_file("res://scenes/options.tscn"))
	bottom_actions.add_child(opt_btn)

	_build_create_modal()
	_build_password_modal()


func _build_create_modal() -> void:
	_create_modal = ColorRect.new()
	_create_modal.color = Color(0, 0, 0, 0.78)
	_create_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_create_modal.visible = false
	add_child(_create_modal)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_create_modal.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(316, 0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 6)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "NUEVA SALA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 14)
	title.add_theme_color_override("font_color", Color(0.84, 1.0, 0.2))
	vbox.add_child(title)

	var name_lbl := Label.new()
	name_lbl.text = "Nombre"
	name_lbl.add_theme_font_size_override("font_size", 9)
	vbox.add_child(name_lbl)

	_room_name_input = LineEdit.new()
	_room_name_input.text = "Sala %s" % GameState.player_name.left(10)
	_room_name_input.max_length = 18
	vbox.add_child(_room_name_input)

	var dist_lbl := Label.new()
	dist_lbl.text = "Distancia"
	dist_lbl.add_theme_font_size_override("font_size", 9)
	vbox.add_child(dist_lbl)

	_room_dist_option = OptionButton.new()
	_room_dist_option.add_item("Corta (250)", 250)
	_room_dist_option.add_item("Media (500)", 500)
	_room_dist_option.add_item("Larga (1000)", 1000)
	_room_dist_option.selected = 1
	vbox.add_child(_room_dist_option)

	var max_lbl := Label.new()
	max_lbl.text = "Max jugadores"
	max_lbl.add_theme_font_size_override("font_size", 9)
	vbox.add_child(max_lbl)

	_room_max_option = OptionButton.new()
	for n in [2, 3, 4, 5, 6]:
		_room_max_option.add_item("%d jugadores" % n, n)
	_room_max_option.selected = 2
	vbox.add_child(_room_max_option)

	var pass_lbl := Label.new()
	pass_lbl.text = "Clave (opcional)"
	pass_lbl.add_theme_font_size_override("font_size", 9)
	vbox.add_child(pass_lbl)

	_room_pass_input = LineEdit.new()
	_room_pass_input.placeholder_text = "Vacio = publica"
	_room_pass_input.secret = true
	vbox.add_child(_room_pass_input)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 6)
	vbox.add_child(btns)

	var cancel := Button.new()
	cancel.text = "CANCELAR"
	cancel.clip_text = true
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(func(): _create_modal.visible = false)
	btns.add_child(cancel)

	var confirm := Button.new()
	confirm.text = "CREAR"
	confirm.clip_text = true
	confirm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	confirm.pressed.connect(_on_confirm_create_room)
	btns.add_child(confirm)


func _build_password_modal() -> void:
	_pass_modal = ColorRect.new()
	_pass_modal.color = Color(0, 0, 0, 0.78)
	_pass_modal.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pass_modal.visible = false
	add_child(_pass_modal)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	_pass_modal.add_child(center)

	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(300, 0)
	center.add_child(panel)

	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)

	var title := Label.new()
	title.text = "SALA PRIVADA"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 14)
	vbox.add_child(title)

	_join_pass_input = LineEdit.new()
	_join_pass_input.placeholder_text = "Contrasena"
	_join_pass_input.secret = true
	vbox.add_child(_join_pass_input)

	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 6)
	vbox.add_child(btns)

	var cancel := Button.new()
	cancel.text = "CANCELAR"
	cancel.clip_text = true
	cancel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cancel.pressed.connect(func(): _pass_modal.visible = false)
	btns.add_child(cancel)

	var join_btn := Button.new()
	join_btn.text = "ENTRAR"
	join_btn.clip_text = true
	join_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	join_btn.pressed.connect(_on_confirm_join_password)
	btns.add_child(join_btn)


func _cycle_char(delta: int) -> void:
	_selected_char_idx = (_selected_char_idx + delta + GameState.CHARACTERS.size()) % GameState.CHARACTERS.size()
	GameState.character_id = GameState.CHARACTERS[_selected_char_idx]["id"]
	GameState.save_settings()
	_refresh_character_preview()
	if NetworkClient.is_ws_connected():
		NetworkClient.send_hello(GameState.player_name, GameState.character_id)


func _refresh_character_preview() -> void:
	var info: Dictionary = GameState.CHARACTERS[_selected_char_idx]
	_char_portrait.texture = GameState.get_portrait_texture(info["id"])
	_char_label.text = str(info["name"])


func _on_name_changed(new_text: String) -> void:
	var clean := new_text.strip_edges()
	if not clean.is_empty():
		GameState.player_name = clean
		GameState.save_settings()
		if NetworkClient.is_ws_connected():
			NetworkClient.send_hello(GameState.player_name, GameState.character_id)


func _set_status(text: String, color: Color) -> void:
	_status_label.text = text
	_status_label.add_theme_color_override("font_color", color)


func _render_empty_rooms(text: String) -> void:
	for child in _rooms_vbox.get_children():
		child.queue_free()
	var lbl := Label.new()
	lbl.text = text
	lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	lbl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lbl.add_theme_font_size_override("font_size", 9)
	lbl.modulate = Color(0.85, 0.9, 0.85, 0.85)
	_rooms_vbox.add_child(lbl)


func _on_ws_connected() -> void:
	_retry_attempt = 0
	_waiting_retry = false
	_connect_elapsed = 0.0
	_ever_connected = true
	_error_label.text = ""
	_set_status("Conectado: %s" % GameState.server_url, Color(0.55, 1.0, 0.45))
	NetworkClient.request_rooms()


func _on_ws_disconnected(reason: String) -> void:
	if _is_remote_server() and not _ever_connected and _retry_attempt < MAX_AUTO_RETRIES:
		_retry_attempt += 1
		_waiting_retry = true
		_retry_timer = RETRY_DELAY_SEC
		_set_status(
			"Despertando servidor... intento %d/%d" % [_retry_attempt, MAX_AUTO_RETRIES],
			Color(1.0, 0.85, 0.3)
		)
		_render_empty_rooms("El servidor gratuito tarda ~30-50s en encender tras inactividad.\nReintentando automaticamente...")
		GameState.prewarm_server(true)
		return

	_waiting_retry = false
	_set_status("Desconectado (%s)" % reason, Color(1.0, 0.45, 0.4))
	if _is_remote_server():
		_render_empty_rooms("Sin conexion con el servidor. Presiona RECARGAR para reintentar.")
	else:
		_render_empty_rooms("Sin conexion. Levanta el servidor Node.js y presiona RECARGAR.")


func _on_rooms_updated(rooms: Array) -> void:
	for child in _rooms_vbox.get_children():
		child.queue_free()

	if rooms.is_empty():
		_render_empty_rooms("No hay salas activas. Crea una nueva!")
		return

	for room in rooms:
		if typeof(room) != TYPE_DICTIONARY:
			continue
		var card := PanelContainer.new()
		_rooms_vbox.add_child(card)

		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		card.add_child(row)

		var info_vbox := VBoxContainer.new()
		info_vbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info_vbox)

		var lock_prefix := "[*] " if bool(room.get("hasPassword", false)) else ""
		var title := Label.new()
		title.text = "%s%s" % [lock_prefix, str(room.get("name", "Sala"))]
		title.clip_text = true
		title.add_theme_font_size_override("font_size", 10)
		info_vbox.add_child(title)

		var status_str := str(room.get("status", "waiting"))
		var status_es := "Libre" if status_str == "waiting" else ("En juego" if status_str == "racing" else status_str)
		var sub := Label.new()
		sub.text = "%dp | %d/%d | %s" % [
			int(room.get("distance", 500)),
			int(room.get("playerCount", 0)),
			int(room.get("maxPlayers", 6)),
			status_es,
		]
		sub.clip_text = true
		sub.add_theme_font_size_override("font_size", 8)
		sub.add_theme_color_override("font_color", Color(0.75, 0.92, 0.65))
		info_vbox.add_child(sub)

		var join_btn := Button.new()
		join_btn.text = "ENTRAR"
		join_btn.clip_text = true
		join_btn.custom_minimum_size = Vector2(72, 34)
		join_btn.add_theme_font_size_override("font_size", 9)
		var can_join := status_str == "waiting" and int(room.get("playerCount", 0)) < int(room.get("maxPlayers", 6))
		join_btn.disabled = not can_join
		var r_id := str(room.get("id", ""))
		var has_pw := bool(room.get("hasPassword", false))
		join_btn.pressed.connect(func(): _request_join_room(r_id, has_pw))
		row.add_child(join_btn)


func _request_join_room(room_id: String, has_password: bool) -> void:
	_error_label.text = ""
	if has_password:
		_pending_room_id = room_id
		_join_pass_input.text = ""
		_pass_modal.visible = true
	else:
		NetworkClient.join_room(room_id, "")


func _on_confirm_join_password() -> void:
	_pass_modal.visible = false
	NetworkClient.join_room(_pending_room_id, _join_pass_input.text)


func _on_confirm_create_room() -> void:
	_error_label.text = ""
	_create_modal.visible = false
	if not NetworkClient.is_ws_connected():
		_error_label.text = "No estas conectado al servidor."
		return
	var r_name := _room_name_input.text.strip_edges()
	var dist := _room_dist_option.get_selected_id()
	var max_p := _room_max_option.get_selected_id()
	var pw := _room_pass_input.text.strip_edges()
	NetworkClient.create_room(r_name, dist, pw, max_p)


func _on_refresh_pressed() -> void:
	_error_label.text = ""
	if NetworkClient.is_ws_connected():
		NetworkClient.request_rooms()
	else:
		_ever_connected = false
		_begin_connection(true)


func _on_back_pressed() -> void:
	_waiting_retry = false
	NetworkClient.disconnect_from_server()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


func _on_room_joined(_room: Dictionary) -> void:
	get_tree().change_scene_to_file("res://scenes/lobby.tscn")


func _on_server_error(_code: String, message: String) -> void:
	_error_label.text = message
