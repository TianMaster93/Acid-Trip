extends Node

const SETTINGS_PATH := "user://settings.cfg"
const DEFAULT_SERVER_URL := "ws://127.0.0.1:8080"
const DISTANCE_PRESETS := [250, 500, 1000]

const CHARACTERS := [
	{
		"id": "lemon_1",
		"name": "Limón Clásico",
		"sheet": "res://assets/sprites/characters/lemon_1.png",
		"tracker": "res://assets/sprites/characters/lemon_1_tracker.png",
		"frames": 6,
	},
	{
		"id": "lemon_2",
		"name": "Limón Lima",
		"sheet": "res://assets/sprites/characters/lemon_2.png",
		"tracker": "res://assets/sprites/characters/lemon_2_tracker.png",
		"frames": 6,
	},
	{
		"id": "lemon_3",
		"name": "Limón Azul",
		"sheet": "res://assets/sprites/characters/lemon_3.png",
		"tracker": "res://assets/sprites/characters/lemon_3_tracker.png",
		"frames": 6,
	},
	{
		"id": "lemon_4",
		"name": "Limón Rosa",
		"sheet": "res://assets/sprites/characters/lemon_4.png",
		"tracker": "res://assets/sprites/characters/lemon_4_tracker.png",
		"frames": 6,
	},
	{
		"id": "lemon_5",
		"name": "Limón Oscuro",
		"sheet": "res://assets/sprites/characters/lemon_5.png",
		"tracker": "res://assets/sprites/characters/lemon_5_tracker.png",
		"frames": 6,
	},
	{
		"id": "grape",
		"name": "Uva",
		"sheet": "res://assets/sprites/characters/grape.png",
		"tracker": "res://assets/sprites/characters/grape_tracker.png",
		"frames": 6,
	},
	{
		"id": "orange",
		"name": "Naranja",
		"sheet": "res://assets/sprites/characters/orange.png",
		"tracker": "res://assets/sprites/characters/orange_tracker.png",
		"frames": 6,
	},
	{
		"id": "pummel",
		"name": "Pomelo",
		"sheet": "res://assets/sprites/characters/pummel.png",
		"tracker": "res://assets/sprites/characters/pummel_tracker.png",
		"frames": 6,
	},
]

# Persisted player preferences
var player_name: String = "Jugador"
var character_id: String = "lemon_1"
var server_url: String = DEFAULT_SERVER_URL
var music_volume: float = 0.6

# Active session state
var is_offline_mode: bool = false
var offline_distance: int = 500
var offline_bot_count: int = 3
var offline_difficulty: String = "normal" # easy | normal | hard

var client_id: String = ""
var current_room: Dictionary = {}
var race_distance: int = 500
var initial_countdown_seconds: int = 3
var last_rankings: Array = []
var last_duration_ms: int = 0

var _music_player: AudioStreamPlayer
var _sprite_frames_cache: Dictionary = {}
var _portrait_cache: Dictionary = {}


func _ready() -> void:
	server_url = get_default_server_url()
	load_settings()
	_setup_music()
	prewarm_server(false)


func _exit_tree() -> void:
	if _music_player != null:
		_music_player.stop()
		_music_player.stream = null
	_sprite_frames_cache.clear()
	_portrait_cache.clear()


func _setup_music() -> void:
	_music_player = AudioStreamPlayer.new()
	add_child(_music_player)
	var stream := load("res://assets/audio/city_loop.ogg")
	if stream != null:
		if stream is AudioStreamOggVorbis:
			stream.loop = true
		_music_player.stream = stream
		apply_music_volume()
		_music_player.play()


func apply_music_volume() -> void:
	if _music_player == null:
		return
	if music_volume <= 0.001:
		_music_player.volume_db = -80.0
	else:
		_music_player.volume_db = linear_to_db(clampf(music_volume, 0.0, 1.0))


func get_default_server_url() -> String:
	if OS.has_feature("web"):
		var cfg_url: Variant = JavaScriptBridge.eval(
			"(window.ACID_TRIP_CONFIG && typeof window.ACID_TRIP_CONFIG.serverUrl === 'string') ? window.ACID_TRIP_CONFIG.serverUrl : ''"
		)
		if typeof(cfg_url) == TYPE_STRING:
			var clean_cfg: String = str(cfg_url).strip_edges()
			if clean_cfg.begins_with("ws://") or clean_cfg.begins_with("wss://"):
				return clean_cfg
		var is_https: Variant = JavaScriptBridge.eval("window.location && window.location.protocol === 'https:'")
		if typeof(is_https) == TYPE_BOOL and bool(is_https):
			var host_val: Variant = JavaScriptBridge.eval("window.location ? window.location.host : ''")
			if typeof(host_val) == TYPE_STRING and not str(host_val).is_empty():
				return "wss://%s" % str(host_val)
	return DEFAULT_SERVER_URL


func get_health_url() -> String:
	if OS.has_feature("web"):
		var cfg_health: Variant = JavaScriptBridge.eval(
			"(window.ACID_TRIP_CONFIG && typeof window.ACID_TRIP_CONFIG.healthUrl === 'string') ? window.ACID_TRIP_CONFIG.healthUrl : ''"
		)
		if typeof(cfg_health) == TYPE_STRING and not str(cfg_health).strip_edges().is_empty():
			return str(cfg_health).strip_edges()

	var base_url: String = server_url.strip_edges()
	if base_url.begins_with("wss://"):
		base_url = "https://" + base_url.substr(6)
	elif base_url.begins_with("ws://"):
		base_url = "http://" + base_url.substr(5)
	else:
		return ""

	while base_url.ends_with("/"):
		base_url = base_url.substr(0, base_url.length() - 1)
	return base_url + "/health"


func prewarm_server(force: bool = false) -> void:
	if not OS.has_feature("web"):
		return
	var health_url: String = get_health_url()
	if health_url.is_empty():
		return
	var escaped_url: String = health_url.replace("\\", "\\\\").replace("'", "\\'")
	var force_js: String = "true" if force else "false"
	JavaScriptBridge.eval(
		"(function(){ if(!%s && window.__acidTripPrewarmed) return; window.__acidTripPrewarmed = true; try { fetch('%s', { mode: 'cors', cache: 'no-store' }).catch(function(){}); } catch(e) {} })();" % [force_js, escaped_url]
	)


func load_settings() -> void:
	var default_url: String = get_default_server_url()
	server_url = default_url

	var cfg := ConfigFile.new()
	if cfg.load(SETTINGS_PATH) != OK:
		return
	player_name = str(cfg.get_value("player", "name", player_name)).strip_edges()
	if player_name.is_empty():
		player_name = "Jugador"
	var saved_char := str(cfg.get_value("player", "character", character_id))
	if get_character_index(saved_char) != -1:
		character_id = saved_char
	var saved_url: String = str(cfg.get_value("network", "server_url", default_url)).strip_edges()
	if saved_url.is_empty():
		server_url = default_url
	elif OS.has_feature("web") and default_url.begins_with("wss://") and (saved_url == DEFAULT_SERVER_URL or saved_url == "ws://localhost:8080"):
		server_url = default_url
	else:
		server_url = saved_url
	music_volume = clampf(float(cfg.get_value("audio", "music_volume", 0.6)), 0.0, 1.0)


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", player_name)
	cfg.set_value("player", "character", character_id)
	cfg.set_value("network", "server_url", server_url)
	cfg.set_value("audio", "music_volume", music_volume)
	cfg.save(SETTINGS_PATH)
	apply_music_volume()


func get_character_index(char_id: String) -> int:
	for i in range(CHARACTERS.size()):
		if CHARACTERS[i]["id"] == char_id:
			return i
	return -1


func get_character_info(char_id: String) -> Dictionary:
	var idx := get_character_index(char_id)
	if idx == -1:
		return CHARACTERS[0]
	return CHARACTERS[idx]


func get_tracker_texture(char_id: String) -> Texture2D:
	var info := get_character_info(char_id)
	return load(info["tracker"]) as Texture2D


func get_portrait_texture(char_id: String) -> Texture2D:
	if _portrait_cache.has(char_id):
		return _portrait_cache[char_id]
	var info := get_character_info(char_id)
	var sheet := load(info["sheet"]) as Texture2D
	if sheet == null:
		return null
	var frame_count: int = int(info["frames"])
	var frame_w: float = float(sheet.get_width()) / float(frame_count)
	var atlas := AtlasTexture.new()
	atlas.atlas = sheet
	atlas.region = Rect2(0.0, 0.0, frame_w, float(sheet.get_height()))
	_portrait_cache[char_id] = atlas
	return atlas


func get_sprite_frames(char_id: String) -> SpriteFrames:
	if _sprite_frames_cache.has(char_id):
		return _sprite_frames_cache[char_id]

	var info := get_character_info(char_id)
	var sheet := load(info["sheet"]) as Texture2D
	var frames := SpriteFrames.new()
	frames.add_animation("idle")
	frames.set_animation_loop("idle", true)
	frames.set_animation_speed("idle", 4.0)

	frames.add_animation("run")
	frames.set_animation_loop("run", true)
	frames.set_animation_speed("run", 12.0)

	if sheet != null:
		var frame_count: int = int(info["frames"])
		var frame_w: float = float(sheet.get_width()) / float(frame_count)
		var frame_h: float = float(sheet.get_height())
		for i in range(frame_count):
			var atlas := AtlasTexture.new()
			atlas.atlas = sheet
			atlas.region = Rect2(i * frame_w, 0.0, frame_w, frame_h)
			if i == 0:
				frames.add_frame("idle", atlas)
			frames.add_frame("run", atlas)

	_sprite_frames_cache[char_id] = frames
	return frames


func format_time_ms(ms: Variant) -> String:
	if ms == null:
		return "DNF"
	var total_ms: int = int(ms)
	var seconds: float = float(total_ms) / 1000.0
	return "%.2fs" % seconds
