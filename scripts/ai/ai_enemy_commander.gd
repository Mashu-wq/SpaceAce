extends Node
class_name AIEnemyCommander

# Minimax with Alpha-Beta pruning for enemy AI
@export var think_interval: float = 0.5
@export var max_depth: int = 2
@export var enabled: bool = false

var _think_timer: float = 0.0
var _player: Player
var _enemies: Array = []

enum Action {
	SHOOT_DIRECT,
	SHOOT_SPREAD,
	SHOOT_AIMED,
	DEPLOY_MISSILE,
	HOLD_FIRE,
	FOCUS_FIRE
}

class GameState:
	var player_health: float
	var player_position: Vector2
	var enemy_positions: Array[Vector2]
	var bullet_count: int
	var score: float
	
	func _init(ph: float, pp: Vector2, ep: Array[Vector2], bc: int):
		player_health = ph
		player_position = pp
		enemy_positions = ep
		bullet_count = bc

func _ready() -> void:
	set_process(false)

func enable_ai() -> void:
	enabled = true
	set_process(true)

func disable_ai() -> void:
	enabled = false
	set_process(false)

func _process(delta: float) -> void:
	if not enabled:
		return
	
	_think_timer -= delta
	
	if _think_timer <= 0:
		_think_timer = think_interval
		_player = get_tree().get_first_node_in_group(GameManager.GROUP_PLAYER)
		
		if _player and is_instance_valid(_player):
			update_enemy_list()
			make_decision()

func update_enemy_list() -> void:
	_enemies.clear()
	var all_enemies = get_tree().get_nodes_in_group("enemies")
	for enemy in all_enemies:
		if enemy and is_instance_valid(enemy) and enemy.has_method("shoot"):
			_enemies.append(enemy)

func make_decision() -> void:
	if _enemies.size() == 0:
		return
	
	var current_state = capture_game_state()
	var best_action = minimax_decision(current_state)
	execute_action(best_action)

func capture_game_state() -> GameState:
	var enemy_positions: Array[Vector2] = []
	for enemy in _enemies:
		if is_instance_valid(enemy):
			enemy_positions.append(enemy.global_position)
	
	var bullet_count = get_tree().get_nodes_in_group("enemy_bullets").size()
	
	return GameState.new(
		get_player_health(),
		_player.global_position,
		enemy_positions,
		bullet_count
	)

func get_player_health() -> float:
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.has_node("ColorRect/MC/HealthBar"):
		var health_bar = hud.get_node("ColorRect/MC/HealthBar")
		return health_bar.value
	return 100.0

func minimax_decision(state: GameState) -> Action:
	var best_value = -INF
	var best_action = Action.HOLD_FIRE
	
	for action in Action.values():
		var value = minimax(state, max_depth - 1, -INF, INF, false, action)
		if value > best_value:
			best_value = value
			best_action = action
	
	return best_action

func minimax(state: GameState, depth: int, alpha: float, beta: float, maximizing: bool, last_action: Action) -> float:
	if depth == 0:
		return evaluate_state(state, last_action)
	
	if maximizing:
		# Enemy's turn (maximize damage to player)
		var max_eval = -INF
		for action in Action.values():
			var new_state = simulate_action(state, action, true)
			var eval_score = minimax(new_state, depth - 1, alpha, beta, false, action)
			max_eval = max(max_eval, eval_score)
			alpha = max(alpha, eval_score)
			if beta <= alpha:
				break  # Beta cutoff
		return max_eval
	else:
		# Player's turn (minimize damage, maximize survival)
		var min_eval = INF
		# Simulate player dodging
		var player_actions = [Vector2.LEFT, Vector2.RIGHT, Vector2.ZERO]
		for dodge_dir in player_actions:
			var new_state = simulate_player_action(state, dodge_dir)
			var eval_score = minimax(new_state, depth - 1, alpha, beta, true, last_action)
			min_eval = min(min_eval, eval_score)
			beta = min(beta, eval_score)
			if beta <= alpha:
				break  # Alpha cutoff
		return min_eval

func simulate_action(state: GameState, action: Action, is_enemy: bool) -> GameState:
	var new_state = GameState.new(
		state.player_health,
		state.player_position,
		state.enemy_positions.duplicate(),
		state.bullet_count
	)
	
	match action:
		Action.SHOOT_DIRECT:
			new_state.bullet_count += _enemies.size()
		Action.SHOOT_SPREAD:
			new_state.bullet_count += _enemies.size() * 2
		Action.SHOOT_AIMED:
			new_state.bullet_count += _enemies.size()
			# Aimed shots have higher hit probability
		Action.DEPLOY_MISSILE:
			pass  # Missile threat
		Action.FOCUS_FIRE:
			new_state.bullet_count += min(3, _enemies.size()) * 2
	
	return new_state

func simulate_player_action(state: GameState, dodge_direction: Vector2) -> GameState:
	var new_pos = state.player_position + dodge_direction * 50.0
	var viewport = _player.get_viewport_rect() if _player else Rect2(0, 0, 640, 360)
	new_pos = new_pos.clamp(Vector2(16, 16), viewport.size - Vector2(16, 16))
	
	return GameState.new(
		state.player_health,
		new_pos,
		state.enemy_positions.duplicate(),
		state.bullet_count
	)

func evaluate_state(state: GameState, action: Action) -> float:
	var score = 0.0
	
	# Lower player health is good for enemies
	score += (100.0 - state.player_health) * 2.0
	
	# More bullets on screen increases pressure
	score += state.bullet_count * 1.5
	
	# Action bonuses
	match action:
		Action.SHOOT_AIMED:
			# Check if player is in line of fire
			for enemy_pos in state.enemy_positions:
				if abs(enemy_pos.x - state.player_position.x) < 40.0:
					score += 30.0
		Action.FOCUS_FIRE:
			score += 25.0  # Coordinated attacks are valuable
		Action.DEPLOY_MISSILE:
			score += 20.0  # Missiles are threatening
		Action.SHOOT_SPREAD:
			score += 15.0  # Coverage
	
	# Penalize if player is far from threats (harder to hit)
	var min_distance = INF
	for enemy_pos in state.enemy_positions:
		min_distance = min(min_distance, enemy_pos.distance_to(state.player_position))
	score -= min_distance * 0.1
	
	return score

func execute_action(action: Action) -> void:
	match action:
		Action.SHOOT_DIRECT:
			command_all_shoot(false)
		Action.SHOOT_AIMED:
			command_all_shoot(true)
		Action.SHOOT_SPREAD:
			command_spread_fire()
		Action.FOCUS_FIRE:
			command_focus_fire()
		Action.DEPLOY_MISSILE:
			# Already handled by saucer
			pass
		Action.HOLD_FIRE:
			pass  # Do nothing

func command_all_shoot(aimed: bool) -> void:
	for enemy in _enemies:
		if is_instance_valid(enemy):
			if aimed:
				enemy.aims_at_player = true
			enemy.shoot()

func command_spread_fire() -> void:
	var index = 0
	for enemy in _enemies:
		if is_instance_valid(enemy):
			# Alternate firing patterns
			if index % 2 == 0:
				enemy.bullet_direction = Vector2.DOWN
			else:
				enemy.bullet_direction = Vector2.DOWN.rotated(randf_range(-0.3, 0.3))
			enemy.shoot()
			index += 1

func command_focus_fire() -> void:
	var shooters = _enemies.slice(0, min(3, _enemies.size()))
	for enemy in shooters:
		if is_instance_valid(enemy):
			enemy.aims_at_player = true
			enemy.shoot()
