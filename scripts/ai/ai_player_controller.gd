extends Node
class_name AIPlayerController

signal move_command(direction: Vector2)
signal shoot_command

@export var player: Player
@export var reaction_time: float = 0.05  # Even faster
@export var aggressive_mode: bool = true
@export var dodge_distance: float = 120.0
@export var prediction_time: float = 0.4

var _path: Array[Vector2] = []
var _current_path_index: int = 0
var _reaction_timer: float = 0.0
var _shoot_cooldown: float = 0.0
var _last_position: Vector2
var _dodge_cooldown: float = 0.0
var _stuck_timer: float = 0.0
var _last_move_pos: Vector2

enum State {
	IDLE,
	DODGING,
	ATTACKING,
	COLLECTING_POWERUP,
	EMERGENCY_DODGE,
	REPOSITIONING
}

var _current_state: State = State.IDLE
var _target_position: Vector2
var _enabled: bool = false
var _state_timer: float = 0.0

func _ready() -> void:
	if player:
		_last_position = player.global_position
		_last_move_pos = player.global_position

func enable_ai() -> void:
	_enabled = true
	set_process(true)
	print("AI Player: ENABLED")

func disable_ai() -> void:
	_enabled = false
	set_process(false)
	print("AI Player: DISABLED")

func _process(delta: float) -> void:
	if not _enabled or not player or not is_instance_valid(player):
		return
	
	_reaction_timer -= delta
	_shoot_cooldown -= delta
	_dodge_cooldown -= delta
	_state_timer += delta
	_stuck_timer += delta
	
	# Check if stuck
	if _stuck_timer > 0.5:
		if player.global_position.distance_to(_last_move_pos) < 10.0:
			# Player is stuck, force new path
			_path.clear()
			_target_position = get_unstuck_position()
		_last_move_pos = player.global_position
		_stuck_timer = 0.0
	
	if _reaction_timer > 0:
		return
	
	_reaction_timer = reaction_time
	
	# Analyze situation
	analyze_and_decide()
	
	# Execute movement
	execute_movement(delta)
	
	# Execute shooting
	execute_shooting()

func get_unstuck_position() -> Vector2:
	var viewport = player.get_viewport_rect()
	# Move to a completely different area
	return Vector2(
		randf_range(100, viewport.size.x - 100),
		randf_range(viewport.size.y * 0.5, viewport.size.y - 60)
	)

func analyze_and_decide() -> void:
	var threats = get_immediate_threats()
	var critical_threats = get_critical_threats(threats)
	var powerups = get_nearby_powerups()
	var player_health = get_player_health()
	
	# Priority 0: EMERGENCY - Critical threat incoming (must dodge NOW)
	if critical_threats.size() > 0:
		var closest_critical = get_closest_threat(critical_threats)
		if closest_critical:
			_current_state = State.EMERGENCY_DODGE
			_target_position = calculate_emergency_dodge(closest_critical, critical_threats)
			_state_timer = 0.0
			recalculate_path()
			return
	
	# Priority 1: Dodge dangerous threats
	if threats.size() > 0 and _dodge_cooldown <= 0:
		var closest_threat = get_closest_threat(threats)
		if closest_threat:
			var threat_distance = player.global_position.distance_to(closest_threat.global_position)
			
			# Dynamic dodge distance based on threat type
			var dodge_threshold = dodge_distance
			if closest_threat.is_in_group("enemy_bullets"):
				dodge_threshold = 100.0
			elif closest_threat.is_in_group("homing_missiles"):
				dodge_threshold = 140.0
			
			if threat_distance < dodge_threshold:
				_current_state = State.DODGING
				_target_position = calculate_dodge_position(closest_threat, threats)
				_dodge_cooldown = 0.3
				_state_timer = 0.0
				recalculate_path()
				return
	
	# Priority 2: Critical health - get health powerup IMMEDIATELY
	if player_health < 40:
		for pu in powerups:
			if pu and is_instance_valid(pu) and pu.get_power_up_type() == PowerUp.PowerUpType.HEALTH:
				_current_state = State.COLLECTING_POWERUP
				_target_position = pu.global_position
				_state_timer = 0.0
				recalculate_path()
				return
	
	# Priority 3: Collect nearby powerups (smart priority)
	if powerups.size() > 0:
		var should_collect = false
		var priority_powerup = null
		
		for pu in powerups:
			if not is_instance_valid(pu):
				continue
			
			var pu_dist = player.global_position.distance_to(pu.global_position)
			
			# Always get health if below 70
			if player_health < 70 and pu.get_power_up_type() == PowerUp.PowerUpType.HEALTH:
				should_collect = true
				priority_powerup = pu
				break
			
			# Get shield if close and no immediate threats
			if pu.get_power_up_type() == PowerUp.PowerUpType.SHIELD and pu_dist < 120 and threats.size() < 3:
				should_collect = true
				priority_powerup = pu
				break
			
			# Get any powerup if very close and safe
			if pu_dist < 80 and threats.size() == 0:
				should_collect = true
				priority_powerup = pu
				break
		
		if should_collect and priority_powerup:
			_current_state = State.COLLECTING_POWERUP
			_target_position = priority_powerup.global_position
			_state_timer = 0.0
			recalculate_path()
			return
	
	# Priority 4: Reposition if staying in one state too long
	if _state_timer > 3.0 and _current_state != State.ATTACKING:
		_current_state = State.REPOSITIONING
		_target_position = get_strategic_position(threats)
		_state_timer = 0.0
		recalculate_path()
		return
	
	# Priority 5: Attack mode when safe and healthy
	if aggressive_mode and player_health > 35 and threats.size() < 5:
		_current_state = State.ATTACKING
		_target_position = get_aggressive_position()
		
		if _last_position.distance_to(_target_position) > 60.0:
			recalculate_path()
			_last_position = _target_position
	else:
		# Safe mode - keep distance
		_current_state = State.IDLE
		_target_position = get_safe_position(threats)
		
		if _last_position.distance_to(_target_position) > 60.0:
			recalculate_path()
			_last_position = _target_position

func get_immediate_threats() -> Array:
	var threats = []
	
	# Get bullets with better filtering
	var bullets = get_tree().get_nodes_in_group("enemy_bullets")
	for bullet in bullets:
		if bullet and is_instance_valid(bullet):
			var bullet_dist = bullet.global_position.distance_to(player.global_position)
			
			# Only consider bullets that are actually dangerous
			if bullet_dist < 300.0:
				# Check if bullet is moving towards player
				if bullet.global_position.y < player.global_position.y + 50:
					threats.append(bullet)
	
	# Get enemies
	var enemies = get_tree().get_nodes_in_group("enemies")
	for enemy in enemies:
		if enemy and is_instance_valid(enemy):
			if enemy.global_position.distance_to(player.global_position) < 200.0:
				threats.append(enemy)
	
	# Get homing missiles - ALWAYS HIGH PRIORITY
	var missiles = get_tree().get_nodes_in_group("homing_missiles")
	for missile in missiles:
		if missile and is_instance_valid(missile):
			threats.append(missile)
	
	return threats

func get_critical_threats(threats: Array) -> Array:
	var critical = []
	
	for threat in threats:
		if not is_instance_valid(threat):
			continue
			
		var distance = player.global_position.distance_to(threat.global_position)
		
		# Bullets very close - CRITICAL
		if threat.is_in_group("enemy_bullets") and distance < 90.0:
			critical.append(threat)
		
		# Homing missiles closer than 120 - CRITICAL
		if threat.is_in_group("homing_missiles") and distance < 120.0:
			critical.append(threat)
		
		# Enemies too close - CRITICAL
		if threat.is_in_group("enemies") and distance < 80.0:
			critical.append(threat)
	
	return critical

func get_closest_threat(threats: Array) -> Node2D:
	if threats.is_empty():
		return null
		
	var closest = null
	var min_distance = INF
	
	for threat in threats:
		if not is_instance_valid(threat):
			continue
		var dist = player.global_position.distance_to(threat.global_position)
		if dist < min_distance:
			min_distance = dist
			closest = threat
	 
	return closest

func calculate_emergency_dodge(threat: Node2D, all_critical: Array) -> Vector2:
	var viewport = player.get_viewport_rect()
	var threat_dir = (threat.global_position - player.global_position).normalized()
	
	# Calculate best escape direction considering ALL critical threats
	var best_escape_dir = Vector2.ZERO
	
	for critical_threat in all_critical:
		if not is_instance_valid(critical_threat):
			continue
		var away_dir = (player.global_position - critical_threat.global_position).normalized()
		best_escape_dir += away_dir
	
	best_escape_dir = best_escape_dir.normalized()
	
	# Emergency dodge distance
	var emergency_distance = dodge_distance * 1.8
	var dodge_pos = player.global_position + best_escape_dir * emergency_distance
	
	# Clamp to safe screen bounds
	dodge_pos.x = clamp(dodge_pos.x, 50, viewport.size.x - 50)
	dodge_pos.y = clamp(dodge_pos.y, 50, viewport.size.y - 50)
	
	return dodge_pos

func calculate_dodge_position(threat: Node2D, all_threats: Array) -> Vector2:
	var viewport = player.get_viewport_rect()
	var threat_dir = (threat.global_position - player.global_position).normalized()
	
	# More dodge options for better evasion
	var dodge_options = []
	
	# Perpendicular dodges
	dodge_options.append(threat_dir.rotated(PI / 2) * dodge_distance)
	dodge_options.append(threat_dir.rotated(-PI / 2) * dodge_distance)
	
	# Diagonal dodges
	dodge_options.append(threat_dir.rotated(PI * 0.65) * dodge_distance * 1.2)
	dodge_options.append(threat_dir.rotated(-PI * 0.65) * dodge_distance * 1.2)
	
	# Backward dodge
	dodge_options.append(-threat_dir * dodge_distance * 0.8)
	
	# Forward dodge (risky but sometimes necessary)
	dodge_options.append(threat_dir * dodge_distance * 0.5)
	
	var best_dodge = player.global_position
	var best_score = -INF
	
	for dodge_offset in dodge_options:
		var potential_pos = player.global_position + dodge_offset
		
		# Check bounds with margin
		if potential_pos.x < 40 or potential_pos.x > viewport.size.x - 40:
			continue
		if potential_pos.y < 40 or potential_pos.y > viewport.size.y - 40:
			continue
		
		# Score this position
		var score = 0.0
		var min_threat_dist = INF
		
		for t in all_threats:
			if t and is_instance_valid(t):
				var threat_dist = potential_pos.distance_to(t.global_position)
				min_threat_dist = min(min_threat_dist, threat_dist)
				
				# Weight threats by type
				if t.is_in_group("homing_missiles"):
					score += threat_dist * 2.0  # Missiles are dangerous
				elif t.is_in_group("enemy_bullets"):
					score += threat_dist * 1.5
				else:
					score += threat_dist
		
		# Heavily penalize positions with threats too close
		if min_threat_dist < 60.0:
			score -= 500.0
		
		# Bonus for staying in good vertical position
		var ideal_y = viewport.size.y * 0.7
		var y_diff = abs(potential_pos.y - ideal_y)
		score -= y_diff * 0.5
		
		# Bonus for center-ish horizontal position
		var center_x = viewport.size.x / 2
		var x_diff = abs(potential_pos.x - center_x)
		score -= x_diff * 0.3
		
		if score > best_score:
			best_score = score
			best_dodge = potential_pos
	
	return best_dodge

func get_strategic_position(threats: Array) -> Vector2:
	var viewport = player.get_viewport_rect()
	var enemies = get_tree().get_nodes_in_group("enemies")
	
	if enemies.size() > 0:
		# Find enemy cluster center
		var enemy_center = Vector2.ZERO
		var valid_enemies = 0
		
		for enemy in enemies:
			if is_instance_valid(enemy):
				enemy_center += enemy.global_position
				valid_enemies += 1
		
		if valid_enemies > 0:
			enemy_center /= valid_enemies
			
			# Position below enemy cluster but not too close
			var target_x = enemy_center.x
			target_x = clamp(target_x, 100, viewport.size.x - 100)
			
			var safe_y = viewport.size.y * 0.7
			return Vector2(target_x, safe_y)
	
	# Default: good central position
	return Vector2(viewport.size.x / 2, viewport.size.y * 0.7)

func get_nearby_powerups() -> Array:
	var powerups = []
	var all_powerups = get_tree().get_nodes_in_group("powerups")
	
	for pu in all_powerups:
		if pu and is_instance_valid(pu):
			var dist = pu.global_position.distance_to(player.global_position)
			if dist < 250.0:  # Increased detection range
				powerups.append(pu)
	
	# Smart sorting
	powerups.sort_custom(func(a, b): 
		var player_health = get_player_health()
		
		# Health powerups are priority when low
		if player_health < 70:
			var a_is_health = a.get_power_up_type() == PowerUp.PowerUpType.HEALTH
			var b_is_health = b.get_power_up_type() == PowerUp.PowerUpType.HEALTH
			
			if a_is_health and not b_is_health:
				return true
			if b_is_health and not a_is_health:
				return false
		
		# Otherwise sort by distance
		return a.global_position.distance_to(player.global_position) < b.global_position.distance_to(player.global_position)
	)
	
	return powerups

func get_aggressive_position() -> Vector2:
	var enemies = get_tree().get_nodes_in_group("enemies")
	var viewport = player.get_viewport_rect()
	
	if enemies.size() > 0:
		# Find best target enemy
		var best_target = null
		var best_score = -INF
		
		for enemy in enemies:
			if not is_instance_valid(enemy):
				continue
			
			var dist = player.global_position.distance_to(enemy.global_position)
			var score = 0.0
			
			# Prefer enemies that are not too far
			if dist < 250:
				score += (250 - dist)
			
			# Prefer enemies in our horizontal range
			var x_diff = abs(enemy.global_position.x - player.global_position.x)
			score -= x_diff * 0.5
			
			if score > best_score:
				best_score = score
				best_target = enemy
		
		if best_target:
			# Position to shoot the target
			var target_x = best_target.global_position.x
			# Add some leading for moving enemies
			target_x = clamp(target_x, 80, viewport.size.x - 80)
			
			var target_y = clamp(viewport.size.y * 0.68, viewport.size.y * 0.6, viewport.size.y - 60)
			return Vector2(target_x, target_y)
	
	# No enemies, patrol center area
	return Vector2(
		viewport.size.x / 2 + randf_range(-100, 100),
		viewport.size.y * 0.7
	)

func get_safe_position(threats: Array) -> Vector2:
	var viewport = player.get_viewport_rect()
	
	# Calculate safe zone away from threats
	if threats.size() > 0:
		var threat_center = Vector2.ZERO
		var threat_count = 0
		
		for threat in threats:
			if is_instance_valid(threat):
				threat_center += threat.global_position
				threat_count += 1
		
		if threat_count > 0:
			threat_center /= threat_count
			
			# Move away from threat center
			var away_dir = (player.global_position - threat_center).normalized()
			var safe_pos = player.global_position + away_dir * 150.0
			
			safe_pos.x = clamp(safe_pos.x, 80, viewport.size.x - 80)
			safe_pos.y = clamp(safe_pos.y, viewport.size.y * 0.5, viewport.size.y - 60)
			return safe_pos
	
	# Default safe patrol
	return Vector2(
		clamp(player.global_position.x + randf_range(-80, 80), 100, viewport.size.x - 100),
		viewport.size.y * 0.7
	)

func get_player_health() -> float:
	var hud = get_tree().get_first_node_in_group("hud")
	if hud and hud.has_node("ColorRect/MC/HealthBar"):
		var health_bar = hud.get_node("ColorRect/MC/HealthBar")
		return health_bar.value
	return 100.0

func recalculate_path() -> void:
	if not is_instance_valid(player):
		return
	
	var obstacles = get_immediate_threats()
	var viewport = player.get_viewport_rect()
	
	# Faster pathfinding with appropriate grid size
	_path = AIUtils.astar_pathfind(
		player.global_position,
		_target_position,
		obstacles,
		30.0,  # Balanced grid size
		viewport.size
	)
	_current_path_index = 0

func execute_movement(delta: float) -> void:
	if _path.size() == 0:
		# No path, move directly towards target
		var direct_dir = (player.global_position.direction_to(_target_position))
		if player.global_position.distance_to(_target_position) > 25.0:
			move_command.emit(direct_dir)
		return
	
	if _current_path_index >= _path.size():
		_path.clear()
		return
	
	var target = _path[_current_path_index]
	var direction = (target - player.global_position).normalized()
	
	# Check if reached current waypoint
	if player.global_position.distance_to(target) < 25.0:
		_current_path_index += 1
		if _current_path_index >= _path.size():
			_path.clear()
			return
	
	move_command.emit(direction)

func execute_shooting() -> void:
	if _shoot_cooldown > 0:
		return
	
	var enemies = get_tree().get_nodes_in_group("enemies")
	var should_shoot = false
	var best_target = null
	var best_alignment = 0.0
	
	# Find best aligned enemy
	for enemy in enemies:
		if enemy and is_instance_valid(enemy):
			var horizontal_dist = abs(enemy.global_position.x - player.global_position.x)
			var vertical_dist = player.global_position.y - enemy.global_position.y
			
			# Only shoot at enemies above us
			if vertical_dist > 0:
				# Calculate alignment score (lower horizontal distance = better)
				var alignment = 1.0 / (horizontal_dist + 1.0)
				
				if horizontal_dist < 60.0:  # Increased from 50
					should_shoot = true
					if alignment > best_alignment:
						best_alignment = alignment
						best_target = enemy
	
	# Aggressive shooting behavior
	if not should_shoot and _current_state == State.ATTACKING:
		if enemies.size() > 0:
			should_shoot = randf() < 0.6  # 60% chance to shoot
	
	# Suppressing fire
	if not should_shoot and enemies.size() > 0:
		should_shoot = randf() < 0.3  # 30% random fire
	
	if should_shoot:
		shoot_command.emit()
		_shoot_cooldown = 0.2  # Fast shooting
