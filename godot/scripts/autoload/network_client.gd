extends Node

signal connected()
signal disconnected(reason: String)
signal welcome_received(data: Dictionary)
signal rooms_updated(rooms: Array)
signal room_joined(room: Dictionary)
signal room_updated(room: Dictionary)
signal room_left(reason: String)
signal countdown_tick(seconds: int)
signal race_started(data: Dictionary)
signal race_state_updated(players: Array)
signal race_finished(rankings: Array, duration_ms: int)
signal server_error(code: String, message: String)

var _peer: WebSocketPeer = WebSocketPeer.new()
var _is_connected: bool = false
var _is_connecting: bool = false
var _last_url: String = ""


func is_ws_connected() -> bool:
	return _is_connected


func is_ws_connecting() -> bool:
	return _is_connecting


func connect_to_server(url: String = "") -> int:
	var target_url := url.strip_edges()
	if target_url.is_empty():
		target_url = GameState.server_url

	# On Windows, localhost often resolves to IPv6 ::1 while Node/LAN servers bind IPv4.
	if target_url.begins_with("ws://localhost:"):
		target_url = target_url.replace("ws://localhost:", "ws://127.0.0.1:")
	elif target_url == "ws://localhost":
		target_url = "ws://127.0.0.1"

	# Browsers serving the game over HTTPS block insecure ws:// to remote hosts (Mixed Content).
	if OS.has_feature("web") and target_url.begins_with("ws://") and not target_url.begins_with("ws://127.0.0.1"):
		var is_https: Variant = JavaScriptBridge.eval("window.location && window.location.protocol === 'https:'")
		if typeof(is_https) == TYPE_BOOL and bool(is_https):
			target_url = "wss://" + target_url.substr(5)

	disconnect_from_server()
	_peer = WebSocketPeer.new()
	_last_url = target_url

	var err := _peer.connect_to_url(target_url)
	if err != OK:
		_is_connecting = false
		_is_connected = false
		server_error.emit("CONNECT_FAILED", "No se pudo iniciar la conexion a %s" % target_url)
		return err

	_is_connecting = true
	return OK


func disconnect_from_server() -> void:
	if _is_connected or _is_connecting:
		_peer.close(1000, "Client disconnect")
	_is_connected = false
	_is_connecting = false


func _process(_delta: float) -> void:
	if not _is_connected and not _is_connecting:
		return

	_peer.poll()
	var state := _peer.get_ready_state()

	match state:
		WebSocketPeer.STATE_OPEN:
			if not _is_connected:
				_is_connected = true
				_is_connecting = false
				connected.emit()
				send_hello(GameState.player_name, GameState.character_id)

			while _peer.get_available_packet_count() > 0:
				var raw := _peer.get_packet().get_string_from_utf8()
				_handle_raw_message(raw)

		WebSocketPeer.STATE_CLOSED:
			var was_active := _is_connected or _is_connecting
			var close_reason := _peer.get_close_reason()
			_is_connected = false
			_is_connecting = false
			if was_active:
				disconnected.emit(close_reason if not close_reason.is_empty() else "Conexión cerrada")


func send_message(msg_type: String, payload: Dictionary = {}) -> void:
	if not _is_connected:
		return
	var envelope := {"type": msg_type, "payload": payload}
	_peer.send_text(JSON.stringify(envelope))


func send_hello(player_name: String, character_id: String) -> void:
	send_message("hello", {"name": player_name, "character": character_id})


func request_rooms() -> void:
	send_message("list_rooms", {})


func create_room(room_name: String, distance: int, password: String = "", max_players: int = 6) -> void:
	send_message("create_room", {
		"name": room_name,
		"distance": distance,
		"password": password,
		"maxPlayers": max_players,
	})


func join_room(room_id: String, password: String = "") -> void:
	send_message("join_room", {
		"roomId": room_id,
		"password": password,
	})


func leave_room() -> void:
	send_message("leave_room", {})


func set_ready(ready: bool) -> void:
	send_message("set_ready", {"ready": ready})


func start_race() -> void:
	send_message("start_race", {})


func return_to_lobby() -> void:
	send_message("return_to_lobby", {})


func send_step(amount: int = 1) -> void:
	send_message("step", {"amount": amount})


func _handle_raw_message(raw: String) -> void:
	var parsed: Variant = JSON.parse_string(raw)
	if typeof(parsed) != TYPE_DICTIONARY:
		return

	var msg: Dictionary = parsed
	var msg_type: String = str(msg.get("type", ""))
	var payload: Dictionary = msg.get("payload", {}) if typeof(msg.get("payload")) == TYPE_DICTIONARY else {}

	match msg_type:
		"welcome":
			GameState.client_id = str(payload.get("clientId", ""))
			welcome_received.emit(payload)
		"rooms_list":
			var rooms: Array = payload.get("rooms", [])
			rooms_updated.emit(rooms)
		"room_joined":
			var room: Dictionary = payload.get("room", {})
			GameState.current_room = room
			GameState.race_distance = int(room.get("distance", 500))
			room_joined.emit(room)
		"room_updated":
			var room: Dictionary = payload.get("room", {})
			GameState.current_room = room
			GameState.race_distance = int(room.get("distance", 500))
			room_updated.emit(room)
		"room_left":
			GameState.current_room = {}
			room_left.emit(str(payload.get("reason", "")))
		"countdown":
			var sec := int(payload.get("seconds", 0))
			GameState.initial_countdown_seconds = sec
			countdown_tick.emit(sec)
		"race_started":
			GameState.race_distance = int(payload.get("distance", GameState.race_distance))
			race_started.emit(payload)
		"race_state":
			var players: Array = payload.get("players", [])
			race_state_updated.emit(players)
		"race_finished":
			var rankings: Array = payload.get("rankings", [])
			var duration_ms: int = int(payload.get("durationMs", 0))
			GameState.last_rankings = rankings
			GameState.last_duration_ms = duration_ms
			race_finished.emit(rankings, duration_ms)
		"error":
			server_error.emit(str(payload.get("code", "ERROR")), str(payload.get("message", "Error del servidor")))
