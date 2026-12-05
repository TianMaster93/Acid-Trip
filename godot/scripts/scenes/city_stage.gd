extends Control

const RunnerScript := preload("res://scripts/game/runner.gd")

const MAX_SPEED := 34.0
const DECEL := 24.0
const SWIPE_GAIN := 46.0
const KEY_IMPULSE := 11.5
const ONLINE_SEND_INTERVAL := 0.055
const OFFLINE_GRACE_SECONDS := 3.5

var _city_mat: ShaderMaterial
var _road_mat: ShaderMaterial
var _city_scroll_x: float = 0.0
var _road_scroll_y: float = 0.0

var _stage_container: Control
var _track_bar: TextureRect
var _runners_layer: Node2D
var _swipe_pad: Control
var _swipe_hint: Label

var _dist_label: Label
var _time_label: Label
var _speed_label: Label
var _countdown_overlay: ColorRect
var _countdown_label: Label

var _runners: Dictionary = {} # player_id -> RunnerScript
var _trackers: Dictionary = {} # player_id -> TextureRect
var _local_runner: Node2D

var _race_active: bool = false
var _race_finished_flag: bool = false
var _race_elapsed_sec: float = 0.0
var _local_speed: float = 0.0
var _pending_step_accum: float = 0.0
var _send_accum_sec: float = 0.0

# Input tracking (multi-touch + mouse)
var _active_touches: Dictionary = {} # touch_index -> last_y
var _mouse_dragging: bool = false
var _mouse_last_y: float = 0.0

# Offline countdown & finish grace
var _offline_countdown: float = 3.0
var _offline_last_shown_sec: int = -1
var _offline_grace_started: bool = false
var _offline_grace_elapsed: float = 0.0
var _go_banner_timer: float = 0.0


func _ready() -> void:
	_build_ui()
	_spawn_racers()

	if GameState.is_offline_mode:
		_offline_countdown = 3.0
		_show_countdown_text("3")
	else:
		_connect_network()
		var initial_sec := maxi(1, GameState.initial_countdown_seconds)
		if str(GameState.current_room.get("status", "")) == "racing":
			_begin_race_now()
		else:
			_show_countdown_text(str(initial_sec))


func _exit_tree() -> void:
	_disconnect_network()


func _connect_network() -> void:
	NetworkClient.countdown_tick.connect(_on_countdown_tick)
	NetworkClient.race_started.connect(_on_race_started)
	NetworkClient.race_state_updated.connect(_on_race_state_updated)
	NetworkClient.race_finished.connect(_on_race_finished)
	NetworkClient.disconnected.connect(_on_disconnected)


func _disconnect_network() -> void:
	if NetworkClient.countdown_tick.is_connected(_on_countdown_tick):
		NetworkClient.countdown_tick.disconnect(_on_countdown_tick)
	if NetworkClient.race_started.is_connected(_on_race_started):
		NetworkClient.race_started.disconnect(_on_race_started)
	if NetworkClient.race_state_updated.is_connected(_on_race_state_updated):
		NetworkClient.race_state_updated.disconnect(_on_race_state_updated)
	if NetworkClient.race_finished.is_connected(_on_race_finished):
		NetworkClient.race_finished.disconnect(_on_race_finished)
	if NetworkClient.disconnected.is_connected(_on_disconnected):
		NetworkClient.disconnected.disconnect(_on_disconnected)


func _build_ui() -> void:
	var scroll_shader := load("res://assets/shaders/uv_scroll.gdshader") as Shader

	var root_vbox := VBoxContainer.new()
	root_vbox.set_anchors_preset(Control.PRESET_FULL_RECT)
	root_vbox.add_theme_constant_override("separation", 0)
	add_child(root_vbox)

	# 1. Top visual racing stage
	_stage_container = Control.new()
	_stage_container.custom_minimum_size = Vector2(0, 212)
	_stage_container.clip_contents = true
	root_vbox.add_child(_stage_container)

	var sky := TextureRect.new()
	sky.texture = load("res://assets/sprites/map/city_sky.png")
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sky.stretch_mode = TextureRect.STRETCH_SCALE
	_stage_container.add_child(sky)

	var city := TextureRect.new()
	city.texture = load("res://assets/sprites/map/city_background.png")
	city.set_anchors_preset(Control.PRESET_FULL_RECT)
	city.offset_top = 20.0
	city.offset_bottom = -8.0
	city.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	city.stretch_mode = TextureRect.STRETCH_SCALE
	_city_mat = ShaderMaterial.new()
	_city_mat.shader = scroll_shader
	city.material = _city_mat
	_stage_container.add_child(city)

	var street := TextureRect.new()
	street.texture = load("res://assets/sprites/map/street.png")
	street.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	street.offset_top = -12.0
	street.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	street.stretch_mode = TextureRect.STRETCH_SCALE
	_stage_container.add_child(street)

	_runners_layer = Node2D.new()
	_stage_container.add_child(_runners_layer)

	# Top progress bar with tracker icons
	_track_bar = TextureRect.new()
	_track_bar.texture = load("res://assets/sprites/ui/track.png")
	_track_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_track_bar.offset_top = 6.0
	_track_bar.offset_bottom = 40.0
	_track_bar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_track_bar.stretch_mode = TextureRect.STRETCH_SCALE
	_stage_container.add_child(_track_bar)

	# 2. Middle HUD strip
	var hud_panel := PanelContainer.new()
	hud_panel.custom_minimum_size = Vector2(0, 38)
	root_vbox.add_child(hud_panel)

	var hud_hbox := HBoxContainer.new()
	hud_hbox.add_theme_constant_override("separation", 8)
	hud_panel.add_child(hud_hbox)

	_dist_label = Label.new()
	_dist_label.text = "0/%d" % GameState.race_distance
	_dist_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_dist_label.add_theme_font_size_override("font_size", 10)
	hud_hbox.add_child(_dist_label)

	_time_label = Label.new()
	_time_label.text = "0.00s"
	_time_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_time_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_time_label.add_theme_font_size_override("font_size", 10)
	_time_label.add_theme_color_override("font_color", Color(0.84, 1.0, 0.2))
	hud_hbox.add_child(_time_label)

	_speed_label = Label.new()
	_speed_label.text = "0 p/s"
	_speed_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_speed_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_speed_label.add_theme_font_size_override("font_size", 10)
	hud_hbox.add_child(_speed_label)

	var quit_btn := Button.new()
	quit_btn.text = "X"
	quit_btn.custom_minimum_size = Vector2(28, 24)
	quit_btn.add_theme_font_size_override("font_size", 10)
	quit_btn.pressed.connect(_on_quit_pressed)
	hud_hbox.add_child(quit_btn)

	# 3. Bottom interactive swipe pad (street upview)
	_swipe_pad = Control.new()
	_swipe_pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_swipe_pad.clip_contents = true
	_swipe_pad.mouse_filter = Control.MOUSE_FILTER_STOP
	_swipe_pad.gui_input.connect(_on_swipe_pad_input)
	root_vbox.add_child(_swipe_pad)

	var road := TextureRect.new()
	road.texture = load("res://assets/sprites/map/street_upview.png")
	road.set_anchors_preset(Control.PRESET_FULL_RECT)
	road.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	road.stretch_mode = TextureRect.STRETCH_SCALE
	road.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_road_mat = ShaderMaterial.new()
	_road_mat.shader = scroll_shader
	road.material = _road_mat
	_swipe_pad.add_child(road)

	_swipe_hint = Label.new()
	_swipe_hint.text = "DESLIZA ABAJO PARA CORRER\n(Multi-touch / Espacio en PC)"
	_swipe_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_swipe_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_swipe_hint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_swipe_hint.offset_left = 12.0
	_swipe_hint.offset_right = -12.0
	_swipe_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_swipe_hint.add_theme_font_size_override("font_size", 11)
	_swipe_hint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_swipe_pad.add_child(_swipe_hint)

	# 4. Countdown overlay
	_countdown_overlay = ColorRect.new()
	_countdown_overlay.color = Color(0, 0, 0, 0.45)
	_countdown_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_countdown_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_countdown_overlay)

	_countdown_label = Label.new()
	_countdown_label.set_anchors_preset(Control.PRESET_FULL_RECT)
	_countdown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_countdown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_countdown_label.add_theme_font_size_override("font_size", 48)
	_countdown_label.add_theme_color_override("font_color", Color(0.92, 1.0, 0.2))
	_countdown_overlay.add_child(_countdown_label)


func _spawn_racers() -> void:
	var roster: Array = []

	if GameState.is_offline_mode:
		roster.append({
			"id": "local",
			"name": GameState.player_name,
			"character": GameState.character_id,
			"is_local": true,
			"is_bot": false,
		})

		var available_chars: Array = []
		for info in GameState.CHARACTERS:
			if info["id"] != GameState.character_id:
				available_chars.append(info)
		available_chars.shuffle()

		var bot_names := ["CitrusBot", "TurboLima", "UvaFlash", "Naranjin", "PomeloMax"]
		var speed_range := _get_bot_speed_range(GameState.offline_difficulty)
		for i in range(GameState.offline_bot_count):
			var c_info: Dictionary = available_chars[i % available_chars.size()]
			roster.append({
				"id": "bot_%d" % i,
				"name": bot_names[i % bot_names.size()],
				"character": str(c_info["id"]),
				"is_local": false,
				"is_bot": true,
				"bot_speed": randf_range(speed_range.x, speed_range.y),
			})
	else:
		var players: Array = GameState.current_room.get("players", [])
		for p in players:
			if typeof(p) != TYPE_DICTIONARY:
				continue
			var pid := str(p.get("id", ""))
			roster.append({
				"id": pid,
				"name": str(p.get("name", "Jugador")),
				"character": str(p.get("character", "lemon_1")),
				"is_local": pid == GameState.client_id,
				"is_bot": false,
			})

	var idx := 0
	for entry in roster:
		var runner := RunnerScript.new()
		runner.setup(
			str(entry["id"]),
			str(entry["name"]),
			str(entry["character"]),
			bool(entry["is_local"]),
			bool(entry["is_bot"])
		)
		if bool(entry["is_bot"]):
			runner.bot_base_speed = float(entry.get("bot_speed", 16.0))
			runner.bot_phase = randf() * TAU
			runner.bot_burst_freq = randf_range(1.1, 2.4)

		# Slight lane stagger so runners stay visible when close together
		var lane_offset := (idx - (roster.size() - 1) * 0.5) * 4.5
		runner.position = Vector2(110.0, 198.0 + lane_offset)
		runner.z_index = 10 if runner.is_local else idx
		_runners_layer.add_child(runner)
		_runners[runner.player_id] = runner
		if runner.is_local:
			_local_runner = runner

		# Tracker icon inside top progress bar
		var tracker := TextureRect.new()
		tracker.texture = GameState.get_tracker_texture(runner.character_id)
		tracker.size = Vector2(18, 22)
		tracker.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tracker.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		tracker.position = Vector2(10.0, 6.0)
		tracker.z_index = 10 if runner.is_local else idx
		_track_bar.add_child(tracker)
		_trackers[runner.player_id] = tracker
		idx += 1


func _get_bot_speed_range(diff: String) -> Vector2:
	match diff:
		"easy":
			return Vector2(10.5, 14.5)
		"hard":
			return Vector2(21.0, 26.5)
		_:
			return Vector2(15.5, 20.5)


func _unhandled_input(event: InputEvent) -> void:
	if not _race_active or _race_finished_flag:
		return
	if _local_runner == null or _local_runner.finished:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_SPACE or event.keycode == KEY_DOWN:
			_apply_impulse(KEY_IMPULSE)


func _on_swipe_pad_input(event: InputEvent) -> void:
	if not _race_active or _race_finished_flag:
		return
	if _local_runner == null or _local_runner.finished:
		return

	var pad_h := maxf(_swipe_pad.size.y, 200.0)

	if event is InputEventScreenTouch:
		if event.pressed:
			_active_touches[event.index] = event.position.y
		else:
			_active_touches.erase(event.index)
	elif event is InputEventScreenDrag:
		var prev_y: float = float(_active_touches.get(event.index, event.position.y))
		var dy: float = event.position.y - prev_y
		_active_touches[event.index] = event.position.y
		if dy > 1.0:
			var normalized := dy / pad_h
			_apply_impulse(normalized * SWIPE_GAIN)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_mouse_dragging = event.pressed
		_mouse_last_y = event.position.y
	elif event is InputEventMouseMotion and _mouse_dragging:
		var dy: float = event.position.y - _mouse_last_y
		_mouse_last_y = event.position.y
		if dy > 1.0:
			var normalized := dy / pad_h
			_apply_impulse(normalized * SWIPE_GAIN)


func _apply_impulse(boost: float) -> void:
	_local_speed = minf(MAX_SPEED, _local_speed + boost)
	if _swipe_hint.modulate.a > 0.0:
		_swipe_hint.modulate.a = maxf(0.0, _swipe_hint.modulate.a - 0.15)


func _process(delta: float) -> void:
	if _go_banner_timer > 0.0:
		_go_banner_timer -= delta
		if _go_banner_timer <= 0.0:
			_countdown_overlay.visible = false

	if GameState.is_offline_mode and not _race_active and not _race_finished_flag:
		_offline_countdown -= delta
		var sec := int(ceil(_offline_countdown))
		if sec > 0 and sec != _offline_last_shown_sec:
			_offline_last_shown_sec = sec
			_show_countdown_text(str(sec))
		elif _offline_countdown <= 0.0:
			_begin_race_now()
		return

	if not _race_active or _race_finished_flag:
		return

	_race_elapsed_sec += delta

	# Local player physics & deceleration
	if _local_runner != null:
		if not _local_runner.finished:
			_local_speed = maxf(0.0, _local_speed - DECEL * delta)
			var delta_steps := _local_speed * delta
			if GameState.is_offline_mode:
				_local_runner.race_position = minf(
					float(GameState.race_distance),
					_local_runner.race_position + delta_steps
				)
				_local_runner.target_position = _local_runner.race_position
				if _local_runner.race_position >= float(GameState.race_distance):
					_local_runner.finished = true
					_local_runner.finish_time_ms = int(round(_race_elapsed_sec * 1000.0))
			else:
				# Predict smoothly locally and send batched integer steps to server
				_local_runner.race_position = minf(
					float(GameState.race_distance),
					_local_runner.race_position + delta_steps
				)
				_pending_step_accum += delta_steps
				_send_accum_sec += delta
				if _send_accum_sec >= ONLINE_SEND_INTERVAL and _pending_step_accum >= 1.0:
					var to_send := mini(5, int(floor(_pending_step_accum)))
					_pending_step_accum -= float(to_send)
					_send_accum_sec = 0.0
					NetworkClient.send_step(to_send)
		else:
			_local_speed = maxf(0.0, _local_speed - DECEL * 1.8 * delta)

		_local_runner.update_animation(_local_speed)

	# Scroll city horizontally and road vertically
	_city_scroll_x = fmod(_city_scroll_x + _local_speed * delta * 0.018, 1.0)
	_road_scroll_y = fmod(_road_scroll_y - _local_speed * delta * 0.055, 1.0)
	_city_mat.set_shader_parameter("scroll_offset", Vector2(_city_scroll_x, 0.0))
	_road_mat.set_shader_parameter("scroll_offset", Vector2(0.0, _road_scroll_y))

	# Update bots or online rivals
	if GameState.is_offline_mode:
		_update_offline_bots(delta)
	else:
		_update_online_runners(delta)

	_update_visual_positions_and_hud()


func _update_offline_bots(delta: float) -> void:
	var any_finished := false
	var all_finished := true

	for runner in _runners.values():
		var r = runner
		if r.is_bot and not r.finished:
			var burst := sin(_race_elapsed_sec * r.bot_burst_freq + r.bot_phase) * 3.2
			var spd := maxf(4.0, r.bot_base_speed + burst)
			r.race_position = minf(float(GameState.race_distance), r.race_position + spd * delta)
			r.target_position = r.race_position
			r.update_animation(spd)
			if r.race_position >= float(GameState.race_distance):
				r.finished = true
				r.finish_time_ms = int(round(_race_elapsed_sec * 1000.0))
		elif r.is_bot and r.finished:
			r.update_animation(0.0)

		if r.finished:
			any_finished = true
		else:
			all_finished = false

	if all_finished:
		_finish_offline_race()
		return

	if any_finished:
		if not _offline_grace_started:
			_offline_grace_started = true
			_offline_grace_elapsed = 0.0
		_offline_grace_elapsed += delta
		# Wait until grace expires AND local player either finished or grace doubled
		var local_done: bool = _local_runner != null and bool(_local_runner.finished)
		if (local_done and _offline_grace_elapsed >= 1.2) or _offline_grace_elapsed >= OFFLINE_GRACE_SECONDS:
			_finish_offline_race()


func _update_online_runners(delta: float) -> void:
	for runner in _runners.values():
		var r = runner
		if r.is_local:
			# Gently reconcile local prediction with authoritative server position
			if absf(float(r.target_position) - float(r.race_position)) > 8.0 or bool(r.finished):
				r.race_position = lerpf(float(r.race_position), float(r.target_position), clampf(delta * 10.0, 0.0, 1.0))
		else:
			var prev: float = float(r.race_position)
			r.race_position = lerpf(prev, float(r.target_position), clampf(delta * 10.0, 0.0, 1.0))
			var est_speed: float = (float(r.race_position) - prev) / maxf(delta, 0.001)
			r.update_animation(est_speed)


func _update_visual_positions_and_hud() -> void:
	if _local_runner == null:
		return

	var stage_w := maxf(_stage_container.size.x, 360.0)
	var anchor_x := stage_w * 0.34
	var track_w := maxf(_track_bar.size.x - 30.0, 100.0)
	var total_dist := maxf(float(GameState.race_distance), 1.0)

	for pid in _runners.keys():
		var r = _runners[pid]
		var rel_steps: float = float(r.race_position) - float(_local_runner.race_position)
		r.position.x = anchor_x + rel_steps * 6.5

		if _trackers.has(pid):
			var tr: TextureRect = _trackers[pid]
			var ratio := clampf(float(r.race_position) / total_dist, 0.0, 1.0)
			tr.position.x = 6.0 + ratio * track_w

	_dist_label.text = "%d/%d" % [int(round(_local_runner.race_position)), GameState.race_distance]
	_time_label.text = "%.2fs" % _race_elapsed_sec
	_speed_label.text = "%.0f p/s" % _local_speed


func _finish_offline_race() -> void:
	if _race_finished_flag:
		return
	_race_finished_flag = true
	_race_active = false

	var entries: Array = []
	for runner in _runners.values():
		var r = runner
		entries.append({
			"id": r.player_id,
			"name": r.display_name,
			"character": r.character_id,
			"position": int(round(r.race_position)),
			"finished": r.finished,
			"finishTimeMs": r.finish_time_ms,
		})

	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if bool(a["finished"]) and bool(b["finished"]):
			return int(a["finishTimeMs"]) < int(b["finishTimeMs"])
		if bool(a["finished"]) != bool(b["finished"]):
			return bool(a["finished"])
		return int(a["position"]) > int(b["position"])
	)

	var rankings: Array = []
	for i in range(entries.size()):
		var item: Dictionary = entries[i]
		item["rank"] = i + 1
		rankings.append(item)

	GameState.last_rankings = rankings
	GameState.last_duration_ms = int(round(_race_elapsed_sec * 1000.0))
	get_tree().change_scene_to_file("res://scenes/results.tscn")


func _show_countdown_text(text: String) -> void:
	_countdown_overlay.visible = true
	_countdown_label.text = text


func _begin_race_now() -> void:
	_race_active = true
	_race_elapsed_sec = 0.0
	_show_countdown_text("YA!")
	_go_banner_timer = 0.7


func _on_countdown_tick(seconds: int) -> void:
	_show_countdown_text(str(seconds))


func _on_race_started(_data: Dictionary) -> void:
	_begin_race_now()


func _on_race_state_updated(players: Array) -> void:
	for p in players:
		if typeof(p) != TYPE_DICTIONARY:
			continue
		var pid := str(p.get("id", ""))
		if not _runners.has(pid):
			continue
		var r = _runners[pid]
		r.target_position = float(p.get("position", r.target_position))
		r.finished = bool(p.get("finished", false))
		r.finish_time_ms = p.get("finishTimeMs", null)


func _on_race_finished(_rankings: Array, _duration_ms: int) -> void:
	_race_finished_flag = true
	_race_active = false
	get_tree().change_scene_to_file("res://scenes/results.tscn")


func _on_disconnected(_reason: String) -> void:
	get_tree().change_scene_to_file("res://scenes/server_list.tscn")


func _on_quit_pressed() -> void:
	if not GameState.is_offline_mode:
		NetworkClient.leave_room()
		get_tree().change_scene_to_file("res://scenes/server_list.tscn")
	else:
		get_tree().change_scene_to_file("res://scenes/main_menu.tscn")
