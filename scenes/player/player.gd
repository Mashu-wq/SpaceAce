extends Area2D
class_name Player

@export var speed: float = 250.0
@export var bullet_speed: float = 250.0
@export var bullet_direction: Vector2 = Vector2.UP
@export var health_boost: int = 20
@export var ai_controlled: bool = false

@onready var sprite_2d: Sprite2D = $Sprite2D
@onready var animation_player: AnimationPlayer = $AnimationPlayer
@onready var shield: Shield = $Shield

const MARGIN: float = 16.0
var _upper_left: Vector2
var _lower_right: Vector2
var _ai_move_direction: Vector2 = Vector2.ZERO
var ai_controller: AIPlayerController = null

func _ready() -> void:
	set_limits()
	add_to_group(GameManager.GROUP_PLAYER)
	
	if has_node("AIPlayerController"):
		ai_controller = $AIPlayerController
		ai_controller.player = self
		ai_controller.move_command.connect(_on_ai_move_command)
		ai_controller.shoot_command.connect(_on_ai_shoot_command)
		
		if ai_controlled:
			enable_ai()
		else:
			disable_ai()

func enable_ai() -> void:
	ai_controlled = true
	if ai_controller:
		ai_controller.enable_ai()

func disable_ai() -> void:
	ai_controlled = false
	if ai_controller:
		ai_controller.disable_ai()

func toggle_ai() -> void:
	if ai_controlled:
		disable_ai()
	else:
		enable_ai()

func _process(delta: float) -> void:
	var input = Vector2.ZERO
	
	if ai_controlled:
		input = _ai_move_direction
	else:
		input = get_input()
		if Input.is_action_just_pressed("shoot"):
			shoot()
	
	global_position += input * delta * speed
	global_position = global_position.clamp(_upper_left, _lower_right)
	
	if input.x != 0:
		animation_player.play("turn")
		sprite_2d.flip_h = true if input.x > 0 else false
	else:
		animation_player.play("fly")

func shoot() -> void:
	SignalManager.on_create_bullet.emit(
		global_position, 
		bullet_direction, 
		bullet_speed, 
		BaseBullet.BulletType.PLAYER)

func get_input() -> Vector2:	
	var v = Vector2(
		Input.get_axis("left", "right"),
		Input.get_axis("up", "down")
	)
	return v.normalized()

func set_limits() -> void:
	var vp: Rect2 = get_viewport_rect()
	_lower_right = Vector2(vp.size.x - MARGIN, vp.size.y - MARGIN)
	_upper_left = Vector2(MARGIN, MARGIN)

func _on_ai_move_command(direction: Vector2) -> void:
	_ai_move_direction = direction

func _on_ai_shoot_command() -> void:
	shoot()

func _on_area_entered(area: Area2D) -> void:
	if area is PowerUp:
		match area.get_power_up_type():
			PowerUp.PowerUpType.HEALTH:
				SignalManager.on_player_health_bonus.emit(health_boost)
			PowerUp.PowerUpType.SHIELD:
				shield.enable_shield()
	elif area is HitBox:
		SignalManager.on_player_hit.emit(area.get_damage())
