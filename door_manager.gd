extends Node
var heavy_ready := false
var light_ready := false
var heavy_body: CharacterBody2D
var light_body: CharacterBody2D
var heavy_goal: Door
var light_goal: Door
var transitioning := false
var last_heavy_door: Door
var last_light_door: Door
var saved_tiles: Dictionary = {}

func _ready() -> void:
	_snapshot_breakable_tiles()
	
func _input(event: InputEvent) -> void:
	if event.is_action_pressed("reset_level") and not transitioning:
		reset_room()
		
func reset_room() -> void:
	var heavy: CharacterBody2D = get_tree().current_scene.get_node_or_null("Heavy")
	var light: CharacterBody2D = get_tree().current_scene.get_node_or_null("Light")
	if last_heavy_door == null or last_light_door == null:
		get_tree().reload_current_scene()
		return
	if heavy:
		if "carrying_light" in heavy and heavy.carrying_light:
			heavy.stop_carrying()
		teleport_character(heavy, last_heavy_door)
	if light:
		teleport_character(light, last_light_door)
	var breakable: TileMapLayer = get_tree().current_scene.get_node_or_null("BreakableTiles")
	if breakable:
		breakable.clear()
		for cell: Vector2i in saved_tiles:
			var data: Array = saved_tiles[cell]
			breakable.set_cell(cell, data[0], data[1], data[2])
		breakable.collision_enabled = true
		breakable.modulate.a = 1.0

func _snapshot_breakable_tiles() -> void:
	saved_tiles.clear()
	var breakable: TileMapLayer = get_tree().current_scene.get_node_or_null("BreakableTiles")
	if breakable:
		for cell in breakable.get_used_cells():
			saved_tiles[cell] = [
				breakable.get_cell_source_id(cell),
				breakable.get_cell_atlas_coords(cell),
				breakable.get_cell_alternative_tile(cell)
			]
	
func _enter_tree() -> void:
	add_to_group("door_manager")
	
func register_door(door: Door) -> void:
	door.body_entered.connect(_on_body_entered.bind(door))
	door.body_exited.connect(_on_body_exited.bind(door))
	
	if door.is_goal_door and door.door_type == Door.DoorType.ENTRY:
		heavy_goal = door
	elif door.allowed_character == Door.CharacterType.LIGHT:
		light_goal = door
		
func _on_body_entered(body: Node2D, door: Door) -> void:
	if transitioning:
		return
	if door.door_type != Door.DoorType.ENTRY:
		return
	if not door.accepts_character(body):
		return
	if door.door_type == Door.DoorType.EXIT:
		return
	if door.is_goal_door:
		if body.name == "Heavy":
			heavy_ready = true
			heavy_body = body
		elif body.name == "Light":
			light_ready = true
			light_body = body
		check_goal()
	else:
		door.set_active(true)
		door.entered_body = body
		if door.partner_door == null:
			return
		if not door.partner_door.is_active:
			return
		complete_door_transition(door)
	
func _on_body_exited(body: Node2D, door: Door):
	if transitioning:
		return
	if door.is_goal_door:
		if body == heavy_body:
			heavy_ready = false
			heavy_body = null
		elif body == light_body:
			light_ready = false
			light_body = null
	else:
		if body == door.entered_body:
			door.set_active(false)
			door.entered_body = null
		
func check_goal() -> void:
	if not heavy_ready or not light_ready:
		return
	if heavy_goal == null or light_goal == null:
		push_warning("forgor door")
		return
	transitioning = true
	teleport_character(heavy_body, heavy_goal.linked_door)
	teleport_character(light_body, light_goal.linked_door)
	
func teleport_character(body: CharacterBody2D, destination: Door) -> void:
	if body == null or destination == null:
		return
	body.global_position = destination.arrival_point.global_position + Vector2(0, -2)
	body.velocity = Vector2.ZERO

func complete_door_transition(door: Door) -> void:
	var first_body = door.entered_body
	var second_body = door.partner_door.entered_body
	if first_body == null or second_body == null:
		return
	transitioning = true
	await get_tree().create_timer(0.5).timeout
	if first_body == null or second_body == null:
		transitioning = false
		return
	first_body.global_position = door.arrival_point.global_position
	second_body.global_position = door.partner_door.arrival_point.global_position
	first_body.velocity = Vector2.ZERO
	second_body.velocity = Vector2.ZERO
	first_body.is_active = false
	second_body.is_active = false
	door.play_close()
	door.partner_door.play_close()
	await get_tree().create_timer(2.0).timeout
	teleport_character(door.entered_body, door.linked_door)
	teleport_character(
		door.partner_door.entered_body,
		door.partner_door.linked_door
	)
	
	for d in [door.linked_door, door.partner_door.linked_door]:
		if d:
			if d.allowed_character == Door.CharacterType.HEAVY:
				last_heavy_door = d
			elif d.allowed_character == Door.CharacterType.LIGHT:
				last_light_door = d
	_snapshot_breakable_tiles()
	
	if door.linked_door and (door.linked_door.name == "Door40" or door.linked_door.name == "Door41"):
		var main_scene := get_tree().current_scene
		if main_scene and main_scene.has_method("finish_timer"):
			main_scene.finish_timer()
	door.is_closing = false
	door.partner_door.is_closing = false
	door.set_active(false)
	door.entered_body = null
	door.partner_door.set_active(false)
	door.partner_door.entered_body = null
	if door.linked_door:
		door.linked_door.play_open()
	if door.partner_door.linked_door:
		await door.partner_door.linked_door.play_open()
	transitioning = false
	first_body.is_active = true
