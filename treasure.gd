extends Node3D
## The Trickster's vault: three locked chests and three key-bearing imps that run away.
## Catch an imp (touch it, or hit it while dashing past) and its chest springs open.

signal finished(caught: int)

const PET := preload("res://assets/pet.glb")
const DemonUtil := preload("res://demon_util.gd")
const Loot := preload("res://loot.gd")
const TIME := 60.0
const ARENA_R := 12.6
const IMP_SPEED := 3.1

var player: Node3D
var ilvl := 1
var time_left := TIME
var chests: Array = []     # [node, lid, opened]
var imps: Array = []       # [node, chest index, wander dir, animator]
var caught := 0
var done := false


func setup(p: Node3D, item_level: int) -> void:
	player = p
	ilvl = item_level


func _ready() -> void:
	for i in range(3):
		var a := TAU * float(i) / 3.0 + PI / 2.0
		var pos := Vector3(cos(a), 0, sin(a)) * 9.0
		chests.append(_chest(pos, a))
		var imp := PET.instantiate() as Node3D
		add_child(imp)
		imp.scale = Vector3.ONE * 0.62
		imp.position = Vector3(cos(a + 0.5), 0, sin(a + 0.5)) * 3.0
		var key := MeshInstance3D.new()
		var km := SphereMesh.new()
		km.radius = 0.12
		km.height = 0.24
		key.mesh = km
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1.0, 0.85, 0.2)
		key.material_override = mat
		key.position = Vector3(0, 2.2, 0)
		imp.add_child(key)
		var an := DemonUtil.find_animator(imp)
		if an != null:
			var c := DemonUtil.anim_map(an)
			if c.has("run"):
				an.get_animation(c["run"]).loop_mode = Animation.LOOP_LINEAR
				an.play(c["run"])
				an.speed_scale = 1.25
		imps.append([imp, i, Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized(), an])


func _chest(pos: Vector3, a: float) -> Array:
	var root := Node3D.new()
	add_child(root)
	root.position = pos
	root.rotation.y = -a - PI / 2.0
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.35, 0.18, 0.08)
	var gold := StandardMaterial3D.new()
	gold.albedo_color = Color(0.9, 0.65, 0.2)
	gold.metallic = 0.8
	gold.roughness = 0.35
	var box := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(1.2, 0.7, 0.8)
	box.mesh = bm
	box.material_override = wood
	box.position = Vector3(0, 0.35, 0)
	root.add_child(box)
	var band := MeshInstance3D.new()
	var bb := BoxMesh.new()
	bb.size = Vector3(1.24, 0.12, 0.84)
	band.mesh = bb
	band.material_override = gold
	band.position = Vector3(0, 0.55, 0)
	root.add_child(band)
	var pivot := Node3D.new()
	pivot.position = Vector3(0, 0.7, -0.4)
	root.add_child(pivot)
	var lid := MeshInstance3D.new()
	var lm := BoxMesh.new()
	lm.size = Vector3(1.22, 0.22, 0.82)
	lid.mesh = lm
	lid.material_override = gold
	lid.position = Vector3(0, 0.11, 0.4)
	pivot.add_child(lid)
	return [root, pivot, false]


func _physics_process(delta: float) -> void:
	if done or player == null:
		return
	time_left -= delta
	for i in range(imps.size() - 1, -1, -1):
		var e: Array = imps[i]
		var imp := e[0] as Node3D
		var to_me := imp.global_position - player.global_position
		to_me.y = 0.0
		var d := to_me.length()
		if d < 1.3:
			_catch(i)
			continue
		# run away from the hero, wander a little, turn along the wall instead of hugging it
		var dir: Vector3 = e[2]
		if d < 7.0:
			dir = dir.lerp(to_me.normalized(), clampf(delta * 3.0, 0.0, 1.0))
		else:
			dir = dir.rotated(Vector3.UP, randf_range(-1.5, 1.5) * delta)
		var flat := Vector2(imp.position.x, imp.position.z)
		if flat.length() > ARENA_R - 1.5:
			var tang := Vector3(-imp.position.z, 0, imp.position.x).normalized()
			if tang.dot(to_me) < 0.0:
				tang = -tang
			dir = dir.lerp(tang - Vector3(imp.position.x, 0, imp.position.z).normalized() * 0.5, clampf(delta * 5.0, 0.0, 1.0))
		dir.y = 0.0
		dir = dir.normalized()
		e[2] = dir
		var spd := IMP_SPEED * (1.0 if d < 7.0 else 0.6)
		imp.position += dir * spd * delta
		var f2 := Vector2(imp.position.x, imp.position.z).limit_length(ARENA_R)
		imp.position = Vector3(f2.x, 0, f2.y)
		imp.rotation.y = atan2(dir.x, dir.z)
	if imps.is_empty() or time_left <= 0.0:
		done = true
		for e in imps:
			var imp := e[0] as Node3D
			var tw := imp.create_tween()
			tw.tween_property(imp, "scale", Vector3.ONE * 0.01, 0.4)
		finished.emit(caught)


func _catch(i: int) -> void:
	var e: Array = imps[i]
	var imp := e[0] as Node3D
	imps.remove_at(i)
	caught += 1
	imp.queue_free()
	var c: Array = chests[int(e[1])]
	c[2] = true
	var pivot := c[1] as Node3D
	var tw := pivot.create_tween()
	tw.tween_property(pivot, "rotation:x", -1.9, 0.5).set_trans(Tween.TRANS_BACK)
	var at := (c[0] as Node3D).global_position
	# chest loot: a legendary or set piece, a rare, and a heap of gold
	var drops := [[3 if randf() < 0.5 else 4, "item"], [2, "item"], [0, "gold"]]
	for k in range(drops.size()):
		var l := Loot.new()
		l.kind = String(drops[k][1])
		l.rarity = int(drops[k][0])
		l.amount = int(60.0 * pow(1.12, float(ilvl - 1)))
		var p := at + Vector3(randf_range(-1.2, 1.2), 0, randf_range(0.6, 1.6))
		var f2 := Vector2(p.x, p.z).limit_length(ARENA_R - 0.6)
		l.position = Vector3(f2.x, 0, f2.y)
		get_parent().add_child(l)
		l.global_position = Vector3(f2.x, 0, f2.y)
