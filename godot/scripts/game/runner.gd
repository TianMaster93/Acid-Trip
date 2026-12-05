class_name Runner
extends Node2D

var player_id: String = ""
var display_name: String = ""
var character_id: String = "lemon_1"
var is_local: bool = false
var is_bot: bool = false

var race_position: float = 0.0
var target_position: float = 0.0
var finished: bool = false
var finish_time_ms: Variant = null

# Bot AI parameters (used only in offline mode)
var bot_base_speed: float = 14.0
var bot_phase: float = 0.0
var bot_burst_freq: float = 1.6

var _sprite: AnimatedSprite2D
var _name_label: Label


func setup(p_id: String, p_name: String, p_char: String, local: bool, bot: bool = false) -> void:
	player_id = p_id
	display_name = p_name
	character_id = p_char
	is_local = local
	is_bot = bot

	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = GameState.get_sprite_frames(p_char)
	_sprite.centered = true
	_sprite.offset = Vector2(0, -30)
	_sprite.play("idle")
	add_child(_sprite)

	_name_label = Label.new()
	_name_label.text = p_name
	_name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_name_label.position = Vector2(-50, -76)
	_name_label.size = Vector2(100, 18)
	_name_label.add_theme_font_size_override("font_size", 10)
	if is_local:
		_name_label.add_theme_color_override("font_color", Color(0.88, 1.0, 0.25))
	else:
		_name_label.add_theme_color_override("font_color", Color(0.95, 0.95, 0.98))
	add_child(_name_label)


func update_animation(speed_steps_per_sec: float) -> void:
	if _sprite == null:
		return
	if speed_steps_per_sec > 0.6 and not finished:
		if _sprite.animation != "run":
			_sprite.play("run")
		_sprite.speed_scale = clampf(speed_steps_per_sec / 10.0, 0.6, 2.6)
	else:
		if _sprite.animation != "idle":
			_sprite.play("idle")
		_sprite.speed_scale = 1.0
