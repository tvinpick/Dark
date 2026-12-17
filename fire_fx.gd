extends RefCounted
## Layered fire: animated flame tongues, a soft glow, rising embers and a thin smoke.
## One call builds it: FireFX.make(parent, world_pos, size, colour).

const SHEET_PATH := "res://assets/tex/flame_sheet.png"
const GLOW_PATH := "res://assets/tex/glow.png"
const SMOKE_PATH := "res://assets/tex/smoke.png"


static func make(parent: Node3D, pos: Vector3, size := 1.0, col := Color(1.0, 0.45, 0.1)) -> Node3D:
	var SHEET := load(SHEET_PATH) as Texture2D
	var GLOW := load(GLOW_PATH) as Texture2D
	var SMOKE := load(SMOKE_PATH) as Texture2D
	var root := Node3D.new()
	parent.add_child(root)
	root.global_position = pos
	# halo behind the flames
	var halo := MeshInstance3D.new()
	var hq := QuadMesh.new()
	hq.size = Vector2(2.0, 2.0) * size
	halo.mesh = hq
	var hm := _mat(GLOW, true)
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.albedo_color = Color(col.r, col.g * 0.8, col.b, 0.28)
	halo.material_override = hm
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root.add_child(halo)
	halo.position = Vector3(0, 0.35 * size, 0)
	# flame tongues: each particle plays the 16-frame flipbook once
	var f := CPUParticles3D.new()
	f.amount = 12
	f.lifetime = 0.85
	f.randomness = 0.3
	f.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	f.emission_sphere_radius = 0.16 * size
	f.direction = Vector3.UP
	f.spread = 8.0
	f.gravity = Vector3(0, 0.8 * size, 0)
	f.initial_velocity_min = 0.25 * size
	f.initial_velocity_max = 0.55 * size
	f.angle_min = -12.0
	f.angle_max = 12.0
	f.scale_amount_min = 0.75
	f.scale_amount_max = 1.15
	f.anim_speed_min = 1.0
	f.anim_speed_max = 1.0
	var sc := Curve.new()
	sc.add_point(Vector2(0.0, 0.55))
	sc.add_point(Vector2(0.35, 1.0))
	sc.add_point(Vector2(1.0, 0.7))
	f.scale_amount_curve = sc
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.95, 0.75, 1.0))
	g.set_color(1, Color(col.r * 0.5, col.g * 0.1, col.b * 0.1, 0.0))
	g.add_point(0.3, Color(1.0, lerpf(0.75, col.g, 0.5), lerpf(0.3, col.b, 0.6), 1.0))
	g.add_point(0.65, Color(col.r, col.g * 0.6, col.b * 0.8, 0.8))
	f.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.62, 0.95) * size
	q.center_offset = Vector3(0, 0.38 * size, 0)
	var fm := _mat(SHEET, true)
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.particles_anim_h_frames = 4
	fm.particles_anim_v_frames = 4
	fm.particles_anim_loop = false
	q.material = fm
	f.mesh = q
	root.add_child(f)
	# embers drifting up
	var e := CPUParticles3D.new()
	e.amount = 6
	e.lifetime = 1.6
	e.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	e.emission_sphere_radius = 0.2 * size
	e.direction = Vector3.UP
	e.spread = 35.0
	e.gravity = Vector3(0, 0.4, 0)
	e.initial_velocity_min = 0.9 * size
	e.initial_velocity_max = 1.8 * size
	e.scale_amount_min = 0.5
	e.scale_amount_max = 1.0
	var eg := Gradient.new()
	eg.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	eg.set_color(1, Color(col.r, col.g * 0.3, 0.0, 0.0))
	e.color_ramp = eg
	var eq := QuadMesh.new()
	eq.size = Vector2(0.06, 0.06) * size
	var em := _mat(GLOW, true)
	em.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	eq.material = em
	e.mesh = eq
	root.add_child(e)
	e.position = Vector3(0, 0.3 * size, 0)
	# a thin dark smoke above the tips
	var s := CPUParticles3D.new()
	s.amount = 5
	s.lifetime = 2.4
	s.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	s.emission_sphere_radius = 0.15 * size
	s.direction = Vector3.UP
	s.spread = 12.0
	s.gravity = Vector3(0.1, 0.25, 0)
	s.initial_velocity_min = 0.45 * size
	s.initial_velocity_max = 0.7 * size
	var ssc := Curve.new()
	ssc.add_point(Vector2(0.0, 0.5))
	ssc.add_point(Vector2(1.0, 1.6))
	s.scale_amount_curve = ssc
	var sg := Gradient.new()
	sg.set_color(0, Color(0.12, 0.08, 0.07, 0.0))
	sg.set_color(1, Color(0.1, 0.08, 0.08, 0.0))
	sg.add_point(0.25, Color(0.14, 0.1, 0.09, 0.35))
	s.color_ramp = sg
	var sq := QuadMesh.new()
	sq.size = Vector2(0.8, 0.8) * size
	var smm := _mat(SMOKE, false)
	smm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sq.material = smm
	s.mesh = sq
	root.add_child(s)
	s.position = Vector3(0, 0.75 * size, 0)
	return root


static func _mat(tex: Texture2D, additive: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_texture = tex
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.disable_receive_shadows = true
	return m
