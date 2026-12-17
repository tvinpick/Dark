extends Node3D
## Loot imp: follows the hero, runs to every drop and sends it straight to the inventory.
## Never fights and is ignored by demons.

const PET := preload("res://assets/pet.glb")
const DemonUtil := preload("res://demon_util.gd")
const SCALE := 0.56              # about waist high to the hero
const RUN_NATURAL := 4.15 * SCALE  # metres per second the run clip covers at speed 1
const LOOT_SPEED := 5.6
const FOLLOW_SPEED := 5.0
const PICK_RADIUS := 0.45
const ARENA_RADIUS := 13.6

var player: Node3D
var model: Node3D
var animator: AnimationPlayer
var clips := {}
var playing: StringName = &""
var yaw := 0.0
var target: Node3D


func _ready() -> void:
	model = PET.instantiate() as Node3D
	add_child(model)
	model.scale = Vector3.ONE * SCALE
	animator = DemonUtil.find_animator(model)
	if animator != null:
		clips = DemonUtil.anim_map(animator)
	_play("idle", 0.0)


func _play(label: String, blend: float = 0.15) -> void:
	var full: StringName = clips.get(label, &"")
	if animator == null or full == &"":
		return
	if playing != full:
		animator.play(full, blend)
		playing = full


func _nearest_loot() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for l in get_tree().get_nodes_in_group("loot"):
		var n := l as Node3D
		if n.is_queued_for_deletion():
			continue
		var d := n.global_position.distance_squared_to(global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


func _physics_process(delta: float) -> void:
	if player == null:
		return
	if global_position.distance_to(player.global_position) > 20.0:
		global_position = player.global_position + Vector3(0.8, 0, -0.8)
	if target == null or not is_instance_valid(target) or target.is_queued_for_deletion():
		target = _nearest_loot()
	var goal: Vector3
	var speed := 0.0
	if target != null:
		goal = target.global_position
		speed = LOOT_SPEED
	else:
		# stand slightly behind and to the side of the hero
		var vis := player.get_node_or_null("Visual") as Node3D
		var hy := vis.global_rotation.y if vis != null else 0.0
		var back := Vector3(sin(hy), 0, cos(hy)) * -1.1
		var side := Vector3(cos(hy), 0, -sin(hy)) * 0.9
		goal = player.global_position + back + side
	var c: Vector3 = player.get("area_center")
	var r: float = float(player.get("area_radius")) + 0.2
	var gflat := Vector2(goal.x - c.x, goal.z - c.z)
	if gflat.length() > r:
		gflat = gflat.normalized() * r
		goal = Vector3(c.x + gflat.x, goal.y, c.z + gflat.y)
	var to := goal - global_position
	to.y = 0.0
	var dist := to.length()
	if target != null and dist < PICK_RADIUS:
		target.call("collect", player)
		target = _nearest_loot()
		return
	if target == null:
		speed = 0.0 if dist < 0.35 else clampf(dist * 3.0, 1.2, FOLLOW_SPEED)
	if speed > 0.0:
		var dir := to / maxf(dist, 0.001)
		yaw = lerp_angle(yaw, atan2(dir.x, dir.z), 1.0 - exp(-14.0 * delta))
		global_position += dir * minf(speed * delta, dist)
		_play("run", 0.12)
		if animator != null:
			animator.speed_scale = clampf(speed / RUN_NATURAL, 0.7, 2.6)
	else:
		var vis2 := player.get_node_or_null("Visual") as Node3D
		if vis2 != null:
			yaw = lerp_angle(yaw, vis2.global_rotation.y, 1.0 - exp(-4.0 * delta))
		_play("idle", 0.25)
		if animator != null:
			animator.speed_scale = 1.0
	var pc: Vector3 = player.get("area_center")
	var pr: float = float(player.get("area_radius")) + 0.2
	var flat := Vector2(global_position.x - pc.x, global_position.z - pc.z)
	if flat.length() > pr:
		flat = flat.normalized() * pr
		global_position.x = pc.x + flat.x
		global_position.z = pc.z + flat.y
	model.rotation.y = yaw
