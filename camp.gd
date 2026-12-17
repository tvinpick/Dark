extends Node3D
## The camp between fights: a walled hollow away from the arena with the blacksmith's anvil,
## the enchantress's altar and the portal back to the Judgement of Demons.

const CENTER := Vector3(90, 0, 0)
const RADIUS := 10.5
const T := "res://assets/tex/"
const BRAZIER := preload("res://assets/brazier.glb")
const ARCH := preload("res://assets/arch.glb")
const STATUE := preload("res://assets/statue.glb")
const SKULLS := preload("res://assets/skulls.glb")
const PILLAR := preload("res://assets/pillar.glb")
const BARREL := preload("res://assets/barrel.glb")
const STALL := preload("res://assets/stall.glb")
const HELL_ANVIL := preload("res://assets/hell_anvil.glb")
const WITCH_COUNTER := preload("res://assets/witch_counter.glb")
const SMITH := preload("res://assets/smith.glb")
const ENCHANTRESS := preload("res://assets/enchantress.glb")
const DemonUtil := preload("res://demon_util.gd")
const FireFX := preload("res://fire_fx.gd")
const LAVA_SHADER := preload("res://lava.gdshader")

var smith_anim: AnimationPlayer
var ench_anim: AnimationPlayer
var ench_clips := {}
var player: Node3D          # set by main: she frowns at a hero swinging a blade at her counter
var angry_cd := 0.0
var ench_timer := 5.0

# kind, offset from CENTER, button label
var stations := [
	["smith", Vector3(-5.5, 0, -2.5), "КУЗНИЦА"],
	["ench", Vector3(5.5, 0, -2.5), "ЗАЧАРОВАНИЕ"],
	["portal", Vector3(0, 0, -8.2), "НА АРЕНУ"],
	["abyss", Vector3(-6.6, 0, -6.4), "БЕЗДНА"],
	["kit", Vector3(-4.2, 0, 5.6), "АРСЕНАЛ"],
	["bosses", Vector3(4.2, 0, 5.6), "ВЫЗОВ БОССА"],
	["hall", Vector3(0, 0, 8.0), "ЗАЛ ТРОФЕЕВ"],
	["stash", Vector3(7.4, 0, 4.4), "СУНДУК"],
]


func _ready() -> void:
	# ground with collision
	var body := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(30, 0.4, 30)
	shape.shape = box
	body.add_child(shape)
	add_child(body)
	body.global_position = CENTER + Vector3(0, -0.2, 0)
	_build_ground()
	_build_paths()
	_build_wall()
	_build_surroundings()
	call_deferred("_solid_props")
	# campfire in the middle
	_campfire(CENTER + Vector3(0, 0, 1.5))
	# blacksmith: anvil + forge brazier
	var s: Vector3 = CENTER + (stations[0][1] as Vector3)
	# the smith's covered stall behind him, the hellforge anvil on a stump in front
	_prop(STALL, s + Vector3(0, 0, -2.1), 2.7, 0.0)
	_box(s + Vector3(0, 0.27, 0), Vector3(0.95, 0.54, 0.55), Color(0.2, 0.13, 0.09))
	_prop(HELL_ANVIL, s + Vector3(0, 0.54, 0), 0.4, 0.0)
	_prop(BRAZIER, s + Vector3(-1.6, 0, -0.6), 1.3, 0.0)
	_fire(s + Vector3(-1.6, 1.2, -0.6), Color(1.0, 0.5, 0.12))
	# the demon blacksmith hammers away behind his anvil
	var smith := _npc(SMITH, s + Vector3(-0.15, 0, -0.95), 1.15)
	smith_anim = DemonUtil.find_animator(smith)
	if smith_anim != null:
		var sc := DemonUtil.anim_map(smith_anim)
		if sc.has("work"):
			smith_anim.get_animation(sc["work"]).loop_mode = Animation.LOOP_LINEAR
			smith_anim.play(sc["work"])
	_particles(s + Vector3(0, 1.0, 0), Color(1.0, 0.6, 0.2), 10, 0.12, -6.0, 0.08)
	# enchantress
	var e: Vector3 = CENTER + (stations[1][1] as Vector3)
	# her shop counter with shelves and an arch; she stands behind it
	_prop(WITCH_COUNTER, e + Vector3(0, 0, -0.6), 2.2, 0.0)
	var ench := _npc(ENCHANTRESS, e + Vector3(0, 0, -1.1), 1.0)
	ench_anim = DemonUtil.find_animator(ench)
	if ench_anim != null:
		ench_clips = DemonUtil.anim_map(ench_anim)
		if ench_clips.has("counter_idle"):
			ench_anim.get_animation(ench_clips["counter_idle"]).loop_mode = Animation.LOOP_LINEAR
		ench_anim.play(_ench_rest())
	# portal: infernal arch with a glowing gate inside
	var p: Vector3 = CENTER + (stations[2][1] as Vector3)
	_prop(ARCH, p, 5.0, 0.0, 0.5)
	_portal_glow(p + Vector3(0, 1.75, 0.0))
	# the Abyss: a second arch, violet and dark
	var ab: Vector3 = CENTER + (stations[3][1] as Vector3)
	_prop(ARCH, ab, 4.2, 0.75, 0.5)
	_portal_glow(ab + Vector3(0, 1.45, 0.0), Color(0.45, 0.1, 0.8, 0.75), 0.75)
	# decoration
	for a in [0.6, 2.5, 3.55, 5.6]:
		var d := Vector3(cos(a), 0, sin(a)) * (RADIUS - 0.4)
		_prop(BRAZIER, CENTER + d, 1.2, 0.0)
		_fire(CENTER + d + Vector3(0, 1.12, 0), Color(1.0, 0.45, 0.1))
	# armoury: rack with an ice shield and a fire shield
	var kp: Vector3 = CENTER + (stations[4][1] as Vector3)
	_box(kp + Vector3(0, 0.9, -0.3), Vector3(1.8, 0.08, 0.08), Color(0.25, 0.15, 0.08))
	_box(kp + Vector3(-0.85, 0.5, -0.3), Vector3(0.08, 1.0, 0.08), Color(0.25, 0.15, 0.08))
	_box(kp + Vector3(0.85, 0.5, -0.3), Vector3(0.08, 1.0, 0.08), Color(0.25, 0.15, 0.08))
	_box(kp + Vector3(-0.45, 0.75, -0.24), Vector3(0.55, 0.7, 0.06), Color(0.45, 0.7, 1.0))
	_box(kp + Vector3(0.45, 0.75, -0.24), Vector3(0.55, 0.7, 0.06), Color(1.0, 0.4, 0.1))
	# boss altar: the winged demon statue looking at the camp, a dark red flame at its feet
	var bp: Vector3 = CENTER + (stations[5][1] as Vector3)
	var sp0 := bp + Vector3(0.5, 0, 0.9)
	_prop(STATUE, sp0, 2.4, atan2(CENTER.x - sp0.x, CENTER.z - sp0.z))
	_prop(BRAZIER, bp + Vector3(-0.7, 0, 0.0), 0.85, 0.0)
	_fire(bp + Vector3(-0.7, 0.85, 0.0), Color(0.9, 0.12, 0.05))
	# the stash chest
	var sp: Vector3 = CENTER + (stations[7][1] as Vector3)
	_box(sp + Vector3(0, 0.32, 0), Vector3(1.3, 0.64, 0.8), Color(0.32, 0.17, 0.08))
	_box(sp + Vector3(0, 0.7, 0), Vector3(1.34, 0.16, 0.84), Color(0.75, 0.55, 0.2))
	_box(sp + Vector3(0, 0.5, 0.42), Vector3(0.16, 0.2, 0.04), Color(0.85, 0.7, 0.3))
	# barrels by the forge
	_prop(BARREL, s + Vector3(-2.6, 0, 1.2), 0.95, 1.2)
	_prop(BARREL, s + Vector3(-3.0, 0, 2.4), 0.9, 1.6)
	_prop(BARREL, CENTER + Vector3(7.6, 0, 1.8), 0.95, -1.4)
	_prop(SKULLS, CENTER + Vector3(-8.0, 0, 4.5), 1.6, 0.8)
	_prop(SKULLS, CENTER + Vector3(8.2, 0, 4.0), 1.5, -0.6)
	_prop(PILLAR, CENTER + Vector3(-3.2, 0, -9.6), 3.6, 0.0)
	_prop(PILLAR, CENTER + Vector3(3.2, 0, -9.6), 3.6, 0.0)


var hall_fires: Array = []


func refresh_hall(hall: Dictionary) -> void:
	# five pedestals along the near wall; a beaten boss lights its brazier, the challenge turns it violet
	if hall_fires.is_empty():
		for t in range(5):
			var p := CENTER + Vector3(-4.0 + 2.0 * float(t), 0, 8.6)
			_box(p + Vector3(0, 0.4, 0), Vector3(0.6, 0.8, 0.6), Color(0.14, 0.11, 0.11))
			_box(p + Vector3(0, 0.84, 0), Vector3(0.75, 0.08, 0.75), Color(0.35, 0.25, 0.15))
			var f := _particles(p + Vector3(0, 1.05, 0), Color(1.0, 0.5, 0.15), 18, 0.18, 2.0, 0.28)
			hall_fires.append(f)
	for t in range(5):
		var rec: Dictionary = hall.get(str(t), {})
		var f := hall_fires[t] as CPUParticles3D
		f.emitting = not rec.is_empty()
		var col := Color(0.75, 0.35, 1.0) if bool(rec.get("purple", false)) else Color(1.0, 0.5, 0.15)
		var g := Gradient.new()
		g.set_color(0, col)
		g.set_color(1, Color(col.r * 0.4, col.g * 0.2, col.b * 0.4, 0.0))
		f.color_ramp = g


func _process(delta: float) -> void:
	# the enchantress weaves a spell now and then, then settles back into her idle
	if ench_anim == null:
		return
	angry_cd -= delta
	if player != null and angry_cd <= 0.0:
		var act := String(player.get("action"))
		var e: Vector3 = CENTER + (stations[1][1] as Vector3)
		if (act.begins_with("slash") or act.begins_with("heavy")) and player.global_position.distance_to(e) < 3.2:
			angry_cd = 8.0
			ench_angry()
	ench_timer -= delta
	if ench_timer <= 0.0:
		# a shopkeeper's life: mostly she shows her wares across the counter,
		# now and then she works a little magic
		ench_timer = randf_range(6.0, 10.0)
		var r := randf()
		var c := "counter_show" if r < 0.55 else ("cast" if r < 0.85 else "cast2")
		_ench_play(c)


func _ench_rest() -> StringName:
	if ench_clips.has("counter_idle"):
		return ench_clips["counter_idle"]
	return ench_clips.get("idle", &"")


func _ench_play(c: String) -> void:
	if not ench_clips.has(c):
		return
	ench_anim.play(ench_clips[c], 0.3)
	ench_anim.queue(_ench_rest())


func greet(kind: String) -> void:
	# the hero comes to the counter: she hands something across
	if kind == "ench" and ench_anim != null:
		_ench_play("counter_give" if ench_clips.has("counter_give") else "cast2")
		ench_timer = 8.0


func ench_angry() -> void:
	# not enough to pay for her work
	if ench_anim != null and ench_clips.has("counter_angry"):
		_ench_play("counter_angry")
		ench_timer = 6.0


func _npc(scene: PackedScene, pos: Vector3, size: float) -> Node3D:
	var n := scene.instantiate() as Node3D
	add_child(n)
	n.global_position = pos
	n.scale = Vector3.ONE * size
	_no_shadows(n)
	return n


func station_at(pos: Vector3, reach: float = 2.4) -> Array:
	for st in stations:
		var sp: Vector3 = CENTER + (st[1] as Vector3)
		if Vector2(pos.x - sp.x, pos.z - sp.z).length() < reach + (0.8 if st[0] == "portal" else 0.0):
			return st
	return []


# ---------- builders ----------

func _pbr(color: String, normal: String, tint: Color, uv: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(T + color) as Texture2D
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = load(T + normal) as Texture2D
	m.roughness = 0.95
	m.uv1_scale = Vector3(uv, uv, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _prop(scene: PackedScene, pos: Vector3, size: float, yaw: float, depth := 1.0) -> void:
	var n := scene.instantiate() as Node3D
	add_child(n)
	n.global_position = pos
	n.rotation.y = yaw
	n.scale = Vector3(size, size, size * depth)
	_no_shadows(n)


func _no_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_no_shadows(c)


func _unshaded(c: Color, additive := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if additive:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	return m


func _box(pos: Vector3, size: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = 0.7
	m.roughness = 0.45
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = pos


func _anvil(p: Vector3) -> void:
	var iron := Color(0.16, 0.15, 0.16)
	_box(p + Vector3(0, 0.3, 0), Vector3(0.55, 0.6, 0.45), Color(0.22, 0.15, 0.1))   # stump
	_box(p + Vector3(0, 0.68, 0), Vector3(0.4, 0.16, 0.3), iron)
	_box(p + Vector3(0, 0.84, 0), Vector3(0.95, 0.18, 0.36), iron)
	_box(p + Vector3(0.6, 0.86, 0), Vector3(0.28, 0.12, 0.2), iron)   # horn
	_box(p + Vector3(0.1, 0.98, 0.05), Vector3(0.5, 0.06, 0.08), Color(0.3, 0.28, 0.27))  # hammer


func _particles(pos: Vector3, col: Color, amount: int, radius: float, up: float, size: float) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = amount
	p.lifetime = 0.8
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = radius
	p.direction = Vector3.UP
	p.spread = 15.0
	p.gravity = Vector3(0, up, 0)
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 0.9
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.0
	var g := Gradient.new()
	g.set_color(0, Color(col.r, col.g, col.b, 1.0))
	g.set_color(1, Color(col.r * 0.4, col.g * 0.2, col.b * 0.4, 0.0))
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := _unshaded(Color(1, 1, 1), true)
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = load(T + "glow.png") as Texture2D
	q.material = m
	p.mesh = q
	p.position = pos
	add_child(p)
	return p


func _fire(pos: Vector3, col: Color) -> void:
	FireFX.make(self, pos - Vector3(0, 0.15, 0), 0.9, col)


func _campfire(p: Vector3) -> void:
	for i in range(4):
		var lg := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = 0.07
		c.bottom_radius = 0.08
		c.height = 0.9
		c.radial_segments = 6
		lg.mesh = c
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.18, 0.1, 0.06)
		lg.material_override = m
		add_child(lg)
		lg.global_position = p + Vector3(0, 0.12, 0)
		lg.rotation = Vector3(PI / 2.0 - 0.25, float(i) * PI / 4.0, 0)
	var ember := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.32
	sm.height = 0.2
	ember.mesh = sm
	ember.material_override = _unshaded(Color(1.0, 0.35, 0.08))
	add_child(ember)
	ember.global_position = p + Vector3(0, 0.05, 0)
	FireFX.make(self, p + Vector3(0, 0.08, 0), 1.35, Color(1.0, 0.5, 0.12))


func _orb(p: Vector3) -> void:
	var o := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	o.mesh = sm
	o.material_override = _unshaded(Color(0.75, 0.4, 1.0))
	add_child(o)
	o.global_position = p
	var tw := o.create_tween().set_loops()
	tw.tween_property(o, "position:y", o.position.y + 0.18, 1.2).set_trans(Tween.TRANS_SINE)
	tw.tween_property(o, "position:y", o.position.y, 1.2).set_trans(Tween.TRANS_SINE)
	_particles(p, Color(0.7, 0.35, 1.0), 18, 0.25, 0.6, 0.22)


func _portal_glow(p: Vector3, col := Color(0.9, 0.18, 0.05, 0.75), yaw := 0.0) -> void:
	var q := MeshInstance3D.new()
	var qm := QuadMesh.new()
	qm.size = Vector2(1.5, 3.4) * (0.84 if yaw != 0.0 else 1.0)
	q.mesh = qm
	q.rotation.y = yaw
	var m := _unshaded(col, true)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	q.material_override = m
	add_child(q)
	q.global_position = p
	_particles(p + Vector3(0, -1.2, 0.2), Color(1.0, 0.3, 0.1), 26, 0.6, 1.4, 0.3)



# ---------- the camp grounds: stone plaza, paved paths, a jagged wall, a lava chasm beyond ----------

func _tri(color: String, normal: String, tint: Color, scale: float) -> StandardMaterial3D:
	# world-space triplanar: stretched boxes keep an even texture size
	var m := _pbr(color, normal, tint, 1.0)
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_scale = Vector3(scale, scale, scale)
	return m


func _mm(mesh: Mesh, mat: Material, xforms: Array) -> void:
	# many copies of one mesh in a single draw call
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = xforms.size()
	for i in range(xforms.size()):
		mm.set_instance_transform(i, xforms[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func _build_ground() -> void:
	# a round island of dark rock: the lava chasm shows past its edge
	var g := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = RADIUS + 2.4
	cm.bottom_radius = RADIUS + 3.4
	cm.height = 3.0
	cm.radial_segments = 64
	g.mesh = cm
	g.material_override = _tri("rock_c.jpg", "rock_n.jpg", Color(0.3, 0.25, 0.24), 0.32)
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)
	g.global_position = CENTER + Vector3(0, -1.5, 0)


func _floor_mat(w: float, l: float) -> StandardMaterial3D:
	var m := _pbr("floor_c.jpg", "floor_n.png", Color(0.58, 0.5, 0.47), 1.0)
	m.roughness_texture = load(T + "floor_r.png") as Texture2D
	m.uv1_scale = Vector3(w / 1.8, l / 1.8, 1.0)
	return m


func _build_paths() -> void:
	# central plaza around the campfire
	var plaza := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 3.4
	pc.bottom_radius = 3.4
	pc.height = 0.06
	pc.radial_segments = 40
	plaza.mesh = pc
	var pm := _floor_mat(6.8, 6.8)
	pm.uv1_triplanar = true
	pm.uv1_world_triplanar = true
	pm.uv1_scale = Vector3(0.55, 0.55, 0.55)
	plaza.material_override = pm
	plaza.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(plaza)
	plaza.global_position = CENTER + Vector3(0, 0.02, 0.6)
	# a paved path from the plaza to every station
	var curb := []
	var hub := CENTER + Vector3(0, 0, 0.6)
	for st in stations:
		var to: Vector3 = CENTER + (st[1] as Vector3)
		var d := to - hub
		d.y = 0.0
		var dist := d.length()
		var dir := d / dist
		var a := hub + dir * 3.0
		var b := to - dir * 1.0
		var l := (b - a).length()
		if l < 0.6:
			continue
		var w := 1.7
		var p := MeshInstance3D.new()
		var plm := PlaneMesh.new()
		plm.size = Vector2(w, l)
		p.mesh = plm
		p.material_override = _floor_mat(w, l)
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		p.global_position = (a + b) / 2.0 + Vector3(0, 0.035, 0)
		p.rotation.y = atan2(dir.x, dir.z)
		# kerb stones along both edges
		var side := Vector3(dir.z, 0, -dir.x)
		var n := int(l / 0.62)
		for i in range(n + 1):
			var c := a + dir * (l * float(i) / float(maxi(n, 1)))
			for sgn in [-1.0, 1.0]:
				var q: Vector3 = c + side * (w * 0.5 + 0.1) * float(sgn)
				curb.append(Transform3D(Basis(Vector3.UP, randf() * 0.5 - 0.25 + p.rotation.y).scaled(Vector3(0.5, 0.16 + randf() * 0.06, 0.34)), q + Vector3(0, 0.07, 0)))
	# kerb ring round the plaza
	for i in range(44):
		var ang := TAU * float(i) / 44.0
		var q := hub + Vector3(cos(ang), 0, sin(ang)) * 3.5
		curb.append(Transform3D(Basis(Vector3.UP, -ang).scaled(Vector3(0.52, 0.18, 0.34)), q + Vector3(0, 0.08, 0)))
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	_mm(bm, _tri("wall_c.jpg", "wall_n.png", Color(0.42, 0.35, 0.32), 0.9), curb)
	# glowing cracks in the bare ground between the paths
	var crack := []
	var tries := 0
	while crack.size() < 26 and tries < 400:
		tries += 1
		var ang := randf() * TAU
		var r := randf_range(4.2, RADIUS - 1.2)
		var q := CENTER + Vector3(cos(ang), 0, sin(ang)) * r
		if _near_path(q, hub, 1.5):
			continue
		var ln := randf_range(0.7, 2.0)
		crack.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(0.07, 0.02, ln)), q + Vector3(0, 0.012, 0)))
	var lava := StandardMaterial3D.new()
	lava.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lava.albedo_color = Color(1.0, 0.38, 0.08)
	_mm(bm, lava, crack)
	# loose rubble
	var rub := []
	for i in range(60):
		var ang := randf() * TAU
		var q := CENTER + Vector3(cos(ang), 0, sin(ang)) * randf_range(3.8, RADIUS - 0.3)
		if _near_path(q, hub, 1.2):
			continue
		var sz := randf_range(0.12, 0.35)
		rub.append(Transform3D(Basis.from_euler(Vector3(randf(), randf() * TAU, randf())).scaled(Vector3(sz, sz * 0.6, sz * 0.8)), q + Vector3(0, sz * 0.2, 0)))
	_mm(bm, _tri("rock_c.jpg", "rock_n.jpg", Color(0.36, 0.3, 0.28), 1.2), rub)


func _near_path(q: Vector3, hub: Vector3, margin: float) -> bool:
	if Vector2(q.x - hub.x, q.z - hub.z).length() < 3.6 + margin * 0.5:
		return true
	for st in stations:
		var to: Vector3 = CENTER + (st[1] as Vector3)
		if Vector2(q.x - to.x, q.z - to.z).length() < 2.2:
			return true
		var ab := Vector2(to.x - hub.x, to.z - hub.z)
		var aq := Vector2(q.x - hub.x, q.z - hub.z)
		var t := clampf(aq.dot(ab) / ab.length_squared(), 0.0, 1.0)
		if (aq - ab * t).length() < 0.85 + margin * 0.5:
			return true
	return false


func _build_wall() -> void:
	# jagged ring wall: uneven blocks, merlons on top, buttresses with iron spikes
	var r := RADIUS + 1.3
	var n := 30
	var blocks := []
	var teeth := []
	var butt := []
	var spikes := []
	for i in range(n):
		var ang := TAU * (float(i) + 0.5) / float(n)
		var dir := Vector3(cos(ang), 0, sin(ang))
		var seg := TAU * r / float(n) * 1.06
		var h := randf_range(3.2, 4.4)
		var bs := Basis(Vector3.UP, -ang + PI / 2.0)
		blocks.append(Transform3D(bs.scaled(Vector3(seg, h, 1.3)), CENTER + dir * r + Vector3(0, h / 2.0, 0)))
		# merlons
		for k in [-0.3, 0.3]:
			var tp: Vector3 = CENTER + dir * (r - 0.25) + Vector3(-dir.z, 0, dir.x) * seg * float(k)
			teeth.append(Transform3D(bs.scaled(Vector3(seg * 0.3, 0.55, 0.6)), tp + Vector3(0, h + 0.27, 0)))
		if i % 3 == 0:
			var bh := h + randf_range(1.6, 2.6)
			butt.append(Transform3D(bs.scaled(Vector3(1.1, bh, 1.9)), CENTER + dir * (r - 0.5) + Vector3(0, bh / 2.0, 0)))
			spikes.append(Transform3D(Basis.IDENTITY.scaled(Vector3(0.5, 1.4, 0.5)), CENTER + dir * (r - 0.5) + Vector3(0, bh + 0.7, 0)))
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	var wm := _tri("wall_c.jpg", "wall_n.png", Color(0.36, 0.29, 0.27), 0.45)
	_mm(bm, wm, blocks)
	_mm(bm, wm, teeth)
	_mm(bm, _tri("wall_c.jpg", "wall_n.png", Color(0.27, 0.21, 0.2), 0.45), butt)
	var cone := CylinderMesh.new()
	cone.top_radius = 0.0
	cone.bottom_radius = 0.5
	cone.height = 1.0
	cone.radial_segments = 6
	var iron := StandardMaterial3D.new()
	iron.albedo_color = Color(0.17, 0.15, 0.15)
	iron.metallic = 0.8
	iron.roughness = 0.45
	_mm(cone, iron, spikes)


func _build_surroundings() -> void:
	# a lava sea round the island and broken cliffs rising out of it
	var lava := MeshInstance3D.new()
	var lp := PlaneMesh.new()
	lp.size = Vector2(110, 110)
	lava.mesh = lp
	var lm := ShaderMaterial.new()
	lm.shader = LAVA_SHADER
	lm.set_shader_parameter("lava_tex", load(T + "lava_c.jpg"))
	lm.set_shader_parameter("emit_tex", load(T + "lava_e.jpg"))
	lm.set_shader_parameter("normal_tex", load(T + "lava_n.jpg"))
	lm.set_shader_parameter("scale", 9.0)
	lava.material_override = lm
	lava.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lava)
	lava.global_position = CENTER + Vector3(0, -1.2, 0)
	var cliffs := []
	for i in range(46):
		var ang := TAU * float(i) / 46.0 + randf() * 0.1
		var r := randf_range(19.0, 27.0)
		var h := randf_range(5.0, 15.0)
		var w := randf_range(2.5, 5.5)
		var tilt := Basis.from_euler(Vector3(randf_range(-0.15, 0.15), randf() * TAU, randf_range(-0.15, 0.15)))
		cliffs.append(Transform3D(tilt.scaled(Vector3(w, h, w * randf_range(0.7, 1.3))), CENTER + Vector3(cos(ang), 0, sin(ang)) * r + Vector3(0, h / 2.0 - 1.5, 0)))
	for i in range(18):
		# a farther, taller row so nothing empty shows when the camera turns low
		var ang := TAU * float(i) / 18.0
		var h := randf_range(16.0, 26.0)
		cliffs.append(Transform3D(Basis(Vector3.UP, randf() * TAU).scaled(Vector3(9.0, h, 7.0)), CENTER + Vector3(cos(ang), 0, sin(ang)) * 36.0 + Vector3(0, h / 2.0 - 2.0, 0)))
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	_mm(bm, _tri("rock_c.jpg", "rock_n.jpg", Color(0.22, 0.17, 0.16), 0.18), cliffs)
	# (no light here: every omni light redraws the scene again in this renderer)



# ---------- the hero walks round things, not through them ----------

func _block(pos: Vector3, radius: float, height := 2.0) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var cy := CylinderShape3D.new()
	cy.radius = radius
	cy.height = height
	cs.shape = cy
	body.add_child(cs)
	add_child(body)
	body.global_position = pos + Vector3(0, height / 2.0, 0)


func _block_box(pos: Vector3, size: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bx := BoxShape3D.new()
	bx.size = size
	cs.shape = bx
	body.add_child(cs)
	add_child(body)
	body.global_position = pos + Vector3(0, size.y / 2.0, 0)


func _solid_props() -> void:
	var s: Vector3 = CENTER + (stations[0][1] as Vector3)
	var e: Vector3 = CENTER + (stations[1][1] as Vector3)
	_block_box(s, Vector3(1.4, 0.9, 0.6))            # anvil
	_block(s + Vector3(-1.6, 0, -0.6), 0.55)         # forge brazier
	_block(s + Vector3(-0.15, 0, -0.95), 0.45)       # the smith
	_block_box(e + Vector3(0, 0, -0.6), Vector3(2.6, 1.2, 2.0))    # the counter (she is behind it)
	_block_box(s + Vector3(0, 0, -2.1), Vector3(2.1, 2.0, 1.25))   # the smith's stall
	_block(s + Vector3(-2.6, 0, 1.2), 0.45)          # barrels
	_block(s + Vector3(-3.0, 0, 2.4), 0.45)
	_block(CENTER + Vector3(7.6, 0, 1.8), 0.45)
	_block(CENTER + Vector3(-8.0, 0, 4.5), 1.0)      # skull heaps
	_block(CENTER + Vector3(8.2, 0, 4.0), 1.0)
	_block(CENTER + Vector3(-3.2, 0, -9.6), 0.8)     # pillars
	_block(CENTER + Vector3(3.2, 0, -9.6), 0.8)
	_block(CENTER + Vector3(0, 0, 1.5), 0.7, 1.0)    # campfire
	for a in [0.6, 2.5, 3.55, 5.6]:
		_block(CENTER + Vector3(cos(a), 0, sin(a)) * (RADIUS - 0.4), 0.45)
	var bp: Vector3 = CENTER + (stations[5][1] as Vector3)
	_block(bp + Vector3(0.5, 0, 0.9), 0.85)          # boss statue
	_block(bp + Vector3(-0.7, 0, 0.0), 0.4)
	var kp: Vector3 = CENTER + (stations[4][1] as Vector3)
	_block_box(kp + Vector3(0, 0, -0.3), Vector3(1.9, 1.2, 0.35))   # shield rack
	var sp: Vector3 = CENTER + (stations[7][1] as Vector3)
	_block_box(sp, Vector3(1.35, 0.8, 0.85))         # stash chest
	for t in range(5):
		_block(CENTER + Vector3(-4.0 + 2.0 * float(t), 0, 8.6), 0.4)   # trophy pedestals
	# the legs of both arches (the gate between them stays open)
	for st in [[stations[2][1], 5.0, 0.0], [stations[3][1], 4.2, 0.75]]:
		var c: Vector3 = CENTER + (st[0] as Vector3)
		var half := 0.43 * float(st[1])
		var side := Vector3(cos(float(st[2])), 0, -sin(float(st[2])))
		_block(c + side * half, 0.55, 3.0)
		_block(c - side * half, 0.55, 3.0)
