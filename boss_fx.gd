extends RefCounted
## Malgarot's one-shot effects: magma eruptions, shock waves, glowing cracks.
## Every node frees itself, nothing has to be cleaned up by the caller.

static var glow: Texture2D
static var ring: Texture2D
static var flame: Texture2D
static var smoke: Texture2D


static func _load() -> void:
	if glow == null:
		glow = load("res://assets/tex/glow.png") as Texture2D
		ring = load("res://assets/tex/ring.png") as Texture2D
		flame = load("res://assets/tex/flame_sheet.png") as Texture2D
		smoke = load("res://assets/tex/smoke.png") as Texture2D


static func _add_mat(tex: Texture2D, col: Color, billboard := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = tex
	m.albedo_color = col
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
	return m


static func _free_later(n: Node, t: float) -> void:
	n.get_tree().create_timer(t, false).timeout.connect(n.queue_free)


static func burst(parent: Node, pos: Vector3, size := 1.0, col := Color(1.0, 0.45, 0.1)) -> void:
	## a column of magma and fire shooting out of the floor
	_load()
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = int(26 * size)
	p.lifetime = 0.9
	p.direction = Vector3.UP
	p.spread = 14.0
	p.initial_velocity_min = 5.0 * size
	p.initial_velocity_max = 9.0 * size
	p.gravity = Vector3(0, -9.0, 0)
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.35 * size
	p.scale_amount_min = 0.45 * size
	p.scale_amount_max = 1.0 * size
	var q := QuadMesh.new()
	q.size = Vector2(0.7, 0.7)
	q.material = _add_mat(glow, Color.WHITE, true)
	p.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.62, 0.2, 1.0))
	g.add_point(0.3, Color(col.r, col.g, col.b, 0.9))
	g.set_color(1, Color(0.3, 0.05, 0.0, 0.0))
	p.color_ramp = g
	root.add_child(p)
	p.emitting = true
	# rocks
	var r := CPUParticles3D.new()
	r.one_shot = true
	r.explosiveness = 1.0
	r.amount = int(10 * size)
	r.lifetime = 1.1
	r.direction = Vector3.UP
	r.spread = 40.0
	r.initial_velocity_min = 3.0
	r.initial_velocity_max = 6.0 * size
	r.gravity = Vector3(0, -14.0, 0)
	r.scale_amount_min = 0.5
	r.scale_amount_max = 1.2
	var bm := BoxMesh.new()
	bm.size = Vector3(0.12, 0.1, 0.12) * size
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.12, 0.07, 0.05)
	rm.emission_enabled = true
	rm.emission = Color(0.9, 0.25, 0.0)
	rm.emission_energy_multiplier = 0.6
	bm.material = rm
	r.mesh = bm
	root.add_child(r)
	r.emitting = true
	# a flash on the floor
	var f := MeshInstance3D.new()
	var fp := PlaneMesh.new()
	fp.size = Vector2(3.0, 3.0) * size
	f.mesh = fp
	var fm := _add_mat(glow, Color(col.r, col.g * 0.8, col.b, 0.9))
	f.material_override = fm
	f.position.y = 0.07
	f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(f)
	var tw := root.create_tween()
	tw.tween_property(fm, "albedo_color:a", 0.0, 1.2)
	_free_later(root, 1.6)


static func wave(parent: Node, pos: Vector3, radius: float, col := Color(1.0, 0.5, 0.15), time := 0.45) -> void:
	## a ring of fire racing outwards along the floor
	_load()
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(2.0, 2.0)
	mi.mesh = pm
	var m := _add_mat(ring, Color(col.r, col.g, col.b, 1.0))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos + Vector3(0, 0.08, 0)
	mi.scale = Vector3(0.3, 1, 0.3)
	var tw := mi.create_tween().set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 1, radius), time).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	tw.tween_property(m, "albedo_color:a", 0.0, time + 0.25)
	_free_later(mi, time + 0.3)
	# dust kicked up along the edge
	var d := CPUParticles3D.new()
	d.one_shot = true
	d.explosiveness = 1.0
	d.amount = 24
	d.lifetime = 0.8
	d.emission_shape = CPUParticles3D.EMISSION_SHAPE_RING
	d.emission_ring_axis = Vector3.UP
	d.emission_ring_radius = radius * 0.5
	d.emission_ring_inner_radius = radius * 0.3
	d.emission_ring_height = 0.1
	d.direction = Vector3.UP
	d.spread = 60.0
	d.initial_velocity_min = 1.0
	d.initial_velocity_max = 2.5
	d.gravity = Vector3(0, -1.0, 0)
	d.scale_amount_min = 1.0
	d.scale_amount_max = 2.0
	var q := QuadMesh.new()
	q.size = Vector2(0.9, 0.9)
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = smoke
	q.material = sm
	d.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(0.35, 0.25, 0.2, 0.55))
	g.set_color(1, Color(0.2, 0.15, 0.12, 0.0))
	d.color_ramp = g
	parent.add_child(d)
	d.global_position = pos + Vector3(0, 0.2, 0)
	d.emitting = true
	_free_later(d, 1.0)


static func crack(parent: Node, from: Vector3, to: Vector3, life := 2.5, width := 0.5) -> void:
	## a glowing seam torn in the floor
	_load()
	var d := to - from
	d.y = 0.0
	var l := d.length()
	if l < 0.05:
		return
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(width, l)
	mi.mesh = pm
	var m := _add_mat(glow, Color(1.0, 0.4, 0.05, 1.0))
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = (from + to) * 0.5 + Vector3(0, 0.06, 0)
	mi.rotation.y = atan2(d.x, d.z)
	var tw := mi.create_tween()
	tw.tween_interval(life * 0.5)
	tw.tween_property(m, "albedo_color:a", 0.0, life * 0.5)
	_free_later(mi, life + 0.1)


static func radial_cracks(parent: Node, at: Vector3, radius: float, n := 7) -> void:
	for i in range(n):
		var a := TAU * float(i) / n + randf_range(-0.25, 0.25)
		var r := radius * randf_range(0.6, 1.0)
		crack(parent, at, at + Vector3(sin(a), 0, cos(a)) * r, 2.2, 0.35)
