extends Node
class_name AIUtils

# A* Node for pathfinding
class AStarNode:
	var position: Vector2
	var g_cost: float = INF  # Cost from start
	var h_cost: float = 0.0  # Heuristic cost to goal
	var f_cost: float = INF  # Total cost
	var parent: AStarNode = null
	
	func _init(pos: Vector2):
		position = pos
	
	func calculate_f_cost() -> void:
		f_cost = g_cost + h_cost

# Grid-based A* pathfinding
static func astar_pathfind(start: Vector2, goal: Vector2, obstacles: Array, grid_size: float = 20.0, viewport_size: Vector2 = Vector2(640, 360)) -> Array[Vector2]:
	var open_set: Array[AStarNode] = []
	var closed_set: Array[AStarNode] = []
	
	var start_node = AStarNode.new(snap_to_grid(start, grid_size))
	start_node.g_cost = 0
	start_node.h_cost = heuristic(start_node.position, goal)
	start_node.calculate_f_cost()
	
	open_set.append(start_node)
	
	var max_iterations = 200
	var iterations = 0
	
	while open_set.size() > 0 and iterations < max_iterations:
		iterations += 1
		
		# Get node with lowest f_cost
		var current = get_lowest_f_cost_node(open_set)
		
		# Check if we reached goal
		if current.position.distance_to(goal) < grid_size * 2:
			return reconstruct_path(current)
		
		open_set.erase(current)
		closed_set.append(current)
		
		# Check neighbors
		for neighbor_pos in get_neighbors(current.position, grid_size, viewport_size):
			if is_in_closed_set(neighbor_pos, closed_set):
				continue
			
			if is_position_blocked(neighbor_pos, obstacles, grid_size):
				continue
			
			var neighbor = AStarNode.new(neighbor_pos)
			var tentative_g_cost = current.g_cost + current.position.distance_to(neighbor_pos)
			
			var existing_neighbor = find_in_open_set(neighbor_pos, open_set)
			if existing_neighbor == null:
				neighbor.g_cost = tentative_g_cost
				neighbor.h_cost = heuristic(neighbor_pos, goal)
				neighbor.calculate_f_cost()
				neighbor.parent = current
				open_set.append(neighbor)
			elif tentative_g_cost < existing_neighbor.g_cost:
				existing_neighbor.g_cost = tentative_g_cost
				existing_neighbor.calculate_f_cost()
				existing_neighbor.parent = current
	
	# No path found, return direct path
	return [start, goal]

static func snap_to_grid(pos: Vector2, grid_size: float) -> Vector2:
	return Vector2(
		round(pos.x / grid_size) * grid_size,
		round(pos.y / grid_size) * grid_size
	)

static func heuristic(from: Vector2, to: Vector2) -> float:
	return from.distance_to(to)

static func get_lowest_f_cost_node(nodes: Array[AStarNode]) -> AStarNode:
	var lowest = nodes[0]
	for node in nodes:
		if node.f_cost < lowest.f_cost:
			lowest = node
	return lowest

static func reconstruct_path(node: AStarNode) -> Array[Vector2]:
	var path: Array[Vector2] = []
	var current = node
	while current != null:
		path.insert(0, current.position)
		current = current.parent
	return path

static func get_neighbors(pos: Vector2, grid_size: float, viewport_size: Vector2) -> Array[Vector2]:
	var neighbors: Array[Vector2] = []
	var directions = [
		Vector2(grid_size, 0), Vector2(-grid_size, 0),
		Vector2(0, grid_size), Vector2(0, -grid_size),
		Vector2(grid_size, grid_size), Vector2(-grid_size, -grid_size),
		Vector2(grid_size, -grid_size), Vector2(-grid_size, grid_size)
	]
	
	for dir in directions:
		var neighbor_pos = pos + dir
		if neighbor_pos.x >= 0 and neighbor_pos.x <= viewport_size.x and \
		   neighbor_pos.y >= 0 and neighbor_pos.y <= viewport_size.y:
			neighbors.append(neighbor_pos)
	
	return neighbors

static func is_in_closed_set(pos: Vector2, closed_set: Array[AStarNode]) -> bool:
	for node in closed_set:
		if node.position.distance_to(pos) < 1.0:
			return true
	return false

static func find_in_open_set(pos: Vector2, open_set: Array[AStarNode]) -> AStarNode:
	for node in open_set:
		if node.position.distance_to(pos) < 1.0:
			return node
	return null

static func is_position_blocked(pos: Vector2, obstacles: Array, safe_distance: float) -> bool:
	for obstacle in obstacles:
		if obstacle and is_instance_valid(obstacle):
			if obstacle.global_position.distance_to(pos) < safe_distance * 1.5:
				return true
	return false

# Game state evaluation for adversarial algorithm
static func evaluate_game_state(player_health: float, enemy_count: int, player_pos: Vector2, threats: Array) -> float:
	var score = 0.0
	
	# Player health is critical
	score += player_health * 10.0
	
	# Fewer enemies is better
	score -= enemy_count * 5.0
	
	# Distance to nearest threat
	var min_threat_distance = 1000.0
	for threat in threats:
		if threat and is_instance_valid(threat):
			var dist = player_pos.distance_to(threat.global_position)
			min_threat_distance = min(min_threat_distance, dist)
	
	# Bonus for keeping distance from threats
	score += min_threat_distance * 0.5
	
	return score
