#extends Node2D
#
#
#@onready var music: AudioStreamPlayer = $Music
#
#
## Called when the node enters the scene tree for the first time.
#func _ready() -> void:
	#ScoreManager.reset_score()
	#SignalManager.on_player_died.connect(on_player_died)
#
#
## Called every frame. 'delta' is the elapsed time since the previous frame.
#func _process(delta: float) -> void:
	#if Input.is_key_pressed(KEY_ESCAPE) == true:
		#GameManager.load_main_scene()
	#if Input.is_action_just_pressed("maker"):
		##SignalManager.on_create_bullet.emit(
				##Vector2(100,100),
				##Vector2.DOWN,
				##50,
				##BaseBullet.BulletType.ENEMY)
#
		#SignalManager.on_create_powerup.emit(
			#Vector2(315,100),
			#PowerUp.PowerUpType.HEALTH
		#)
	#
	#if Input.is_action_just_pressed("explode"):
		#SignalManager.on_create_explosion.emit(Vector2(
			#randf_range(50,500),
			#randf_range(50,200)
		#), 
		#Explosion.ExplosionType.EXPLOSION)
		#
#
#func on_player_died() ->  void:
	#music.stop()
	#for n in get_tree().get_nodes_in_group(GameManager.GROUP_MOVEABLES):
		#if is_instance_valid(n):
			#n.queue_free()
	#
	#var player: Player = get_tree().get_first_node_in_group(GameManager.GROUP_PLAYER)
	#if player:
		#player.queue_free()

extends Node2D

@onready var music: AudioStreamPlayer = $Music

var ai_enemy_commander: AIEnemyCommander = null
var debug_label: Label = null
var _ai_mode: bool = false

func _ready() -> void:
	ScoreManager.reset_score()
	SignalManager.on_player_died.connect(on_player_died)
	
	if has_node("AIEnemyCommander"):
		ai_enemy_commander = $AIEnemyCommander
	else:
		var ai_commander = AIEnemyCommander.new()
		ai_commander.name = "AIEnemyCommander"
		add_child(ai_commander)
		ai_enemy_commander = ai_commander
	
	if has_node("DebugLabel"):
		debug_label = $DebugLabel
	else:
		var label = Label.new()
		label.name = "DebugLabel"
		label.position = Vector2(10, 10)
		label.add_theme_font_size_override("font_size", 16)
		add_child(label)
		debug_label = label
	
	update_debug_info()

func _process(delta: float) -> void:
	if Input.is_key_pressed(KEY_ESCAPE):
		GameManager.load_main_scene()
	
	if Input.is_key_pressed(KEY_A):
		toggle_ai_mode()
	
	if Input.is_action_just_pressed("maker"):
		SignalManager.on_create_powerup.emit(
			Vector2(315, 100),
			PowerUp.PowerUpType.HEALTH
		)
	
	if Input.is_action_just_pressed("explode"):
		SignalManager.on_create_explosion.emit(
			Vector2(randf_range(50, 500), randf_range(50, 200)), 
			Explosion.ExplosionType.EXPLOSION
		)
	
	update_debug_info()

func toggle_ai_mode() -> void:
	_ai_mode = !_ai_mode
	
	var player = get_tree().get_first_node_in_group(GameManager.GROUP_PLAYER)
	if player and player.has_method("toggle_ai"):
		player.toggle_ai()
	
	if _ai_mode and ai_enemy_commander:
		ai_enemy_commander.enable_ai()
	elif ai_enemy_commander:
		ai_enemy_commander.disable_ai()
	
	print("AI Mode: ", "ENABLED" if _ai_mode else "DISABLED")

func update_debug_info() -> void:
	if not debug_label:
		return
	
	var player = get_tree().get_first_node_in_group(GameManager.GROUP_PLAYER)
	var enemy_count = get_tree().get_nodes_in_group("enemies").size()
	var bullet_count = get_tree().get_nodes_in_group("enemy_bullets").size()
	
	var mode_text = "AI vs AI" if _ai_mode else "MANUAL"
	var player_text = "Player: AI" if (_ai_mode and player) else "Player: HUMAN"
	
	debug_label.text = """[%s]
%s
Enemies: %d
Bullets: %d
Score: %d
Press 'A' to toggle AI""" % [mode_text, player_text, enemy_count, bullet_count, ScoreManager.get_score()]

func on_player_died() -> void:
	music.stop()
	for n in get_tree().get_nodes_in_group(GameManager.GROUP_MOVEABLES):
		if is_instance_valid(n):
			n.queue_free()
	
	var player: Player = get_tree().get_first_node_in_group(GameManager.GROUP_PLAYER)
	if player:
		player.queue_free()
