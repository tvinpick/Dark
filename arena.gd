extends Node3D
## Hell colosseum: static arena model, animated lava, fires, lights and the demon council.

const ARENA := preload("res://assets/arena.glb")
const CASTER := preload("res://assets/caster.glb")
const THRONE := preload("res://assets/throne.glb")
const HELLQUEEN := preload("res://assets/hellqueen.glb")
const BRAZIER := preload("res://assets/brazier.glb")
const ARCH := preload("res://assets/arch.glb")
const PILLAR := preload("res://assets/pillar.glb")
const SKULLS := preload("res://assets/skulls.glb")
const STATUE := preload("res://assets/statue.glb")
const IMP := preload("res://assets/imp.glb")
const CrowdData := preload("res://crowd_data.gd")
const CROWD_SHADER := preload("res://crowd.gdshader")
const CROWD_LEVELS := [0, 100, 200, 100000]   # выкл / мало / средне / много
var crowd: MultiMeshInstance3D
const BRAZIER_H := 1.25
const LAVA_SHADER := preload("res://lava.gdshader")
const FLOOR_SHADER := preload("res://floor.gdshader")
const T := "res://assets/tex/"
const DemonUtil := preload("res://demon_util.gd")
const FireFX := preload("res://fire_fx.gd")
const CAVES := ["West", "East", "North"]
const USE_LIGHTS := false

var caves: Array[Vector3] = []
var gates: Array[Vector3] = []
var council_focus := Vector3(0, 8.0, -20.0)
var overlord_animator: AnimationPlayer
var overlord_clips := {}
var council_animators: Array[AnimationPlayer] = []
var council_clips: Array[Dictionary] = []


func _ready() -> void:
	var model := ARENA.instantiate() as Node3D
	add_child(model)
	_no_shadows(model)
	_apply_materials(model)
	for cave_name in CAVES:
		var cave := model.find_child("M_Cave" + cave_name, true, false) as Node3D
		var gate := model.find_child("M_Gate" + cave_name, true, false) as Node3D
		if cave == null or gate == null:
			push_warning("Arena: missing cave marker " + cave_name)
			continue
		caves.append(cave.global_position)
		gates.append(gate.global_position)
		_light(cave.global_position.lerp(gate.global_position, 0.35) + Vector3(0, 2.2, 0), Color(1.0, 0.25, 0.05), 3.0, 9.0)
	var k := 0
	while true:
		var b := model.find_child("M_Brazier%d" % k, true, false) as Node3D
		if b == null:
			break
		_place_prop(BRAZIER, "M_Brazier%d" % k, BRAZIER_H, model)
		var top := b.global_position + Vector3(0, BRAZIER_H * 0.93, 0)
		_fire(top)
		if k % 3 == 0:
			_light(top + Vector3(0, 0.6, 0), Color(1.0, 0.5, 0.15), 1.6, 8.0)
		k += 1
	_make_council(model)
	for cave_name in CAVES:
		_place_prop(ARCH, "M_Arch" + cave_name, 7.0, model, 0.5)
	for i in range(12):
		_place_prop(PILLAR, "M_Pillar%d" % i, 4.2, model)
	for cave_name in CAVES:
		for s in range(2):
			_place_prop(SKULLS, "M_Skulls%s%d" % [cave_name, s], 2.0, model)
	for i in range(2):
		_place_prop(STATUE, "M_Statue%d" % i, 3.4, model)
	_make_crowd()
	_make_sigil()
	_make_surroundings()
	_make_ash()
	_make_tunnels(model)


# ---------- the judgement sigil, the lava world outside, falling ash ----------
var sigil_mat: StandardMaterial3D
var sigil_flare := 0.0


func _make_sigil() -> void:
	# a rune circle burnt into the floor; it flares when the Council calls a wave
	var mi := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(12.0, 12.0)
	mi.mesh = pm
	sigil_mat = StandardMaterial3D.new()
	sigil_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sigil_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sigil_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	sigil_mat.albedo_texture = _tex("sigil.png")
	sigil_mat.albedo_color = Color(1.0, 0.45, 0.15, 0.3)
	sigil_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	mi.material_override = sigil_mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = Vector3(0, 0.03, 0)


func _make_tunnels(model: Node3D) -> void:
	# The demons come out of three caves. The flat orange card at the back is replaced by
	# a real tunnel: rough walls and roof, a lava seam, a torch, a red glow deep inside,
	# and a closed dark end so the outside never shows through.
	var card := model.find_child("CaveGlow", true, false) as Node3D
	if card != null:
		card.visible = false
	var rng := RandomNumberGenerator.new()
	rng.seed = 404
	var rock := _pbr("rock_c.jpg", "rock_n.jpg", "rock_r.jpg", Color(0.2, 0.15, 0.14), 1.0)
	rock.uv1_triplanar = true
	rock.uv1_world_triplanar = true
	rock.uv1_scale = Vector3(0.35, 0.35, 0.35)
	var walls := []
	var seams := []
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	for cpos in caves:
		var dir := Vector3(cpos.x, 0, cpos.z).normalized()
		var side := Vector3(-dir.z, 0, dir.x)
		var yaw := atan2(dir.x, dir.z)
		var r := 14.6
		while r < 24.5:
			for sgn in [-1.0, 1.0]:
				var thick := rng.randf_range(1.2, 1.8)
				var h := rng.randf_range(5.0, 6.5)
				var off := 2.35 + thick / 2.0 + rng.randf_range(-0.15, 0.2)
				var b := Basis(Vector3.UP, yaw + rng.randf_range(-0.12, 0.12)).rotated(dir, rng.randf_range(-0.06, 0.06))
				walls.append(Transform3D(b.scaled(Vector3(thick, h, 1.9)), dir * r + side * off * float(sgn) + Vector3(0, h / 2.0 - 0.3, 0)))
			# the roof: slabs sagging a little toward the middle
			var rh := rng.randf_range(4.6, 5.1)
			walls.append(Transform3D(Basis(Vector3.UP, yaw).rotated(dir, rng.randf_range(-0.08, 0.08)).scaled(Vector3(7.0, 1.4, 1.9)), dir * r + Vector3(0, rh + 0.7, 0)))
			r += 1.6
		# floor of the tunnel, a lava seam down its middle and a closed end
		walls.append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(5.0, 0.2, 10.5)), dir * 19.6 + Vector3(0, -0.08, 0)))
		seams.append(Transform3D(Basis(Vector3.UP, yaw + 0.05).scaled(Vector3(0.22, 0.03, 7.5)), dir * 20.0 + Vector3(0, 0.03, 0)))
		seams.append(Transform3D(Basis(Vector3.UP, yaw - 0.5).scaled(Vector3(0.1, 0.03, 1.8)), dir * 18.0 + side * 0.9 + Vector3(0, 0.03, 0)))
		var cap := MeshInstance3D.new()
		var eb := BoxMesh.new()
		eb.size = Vector3(7.5, 7.0, 0.8)
		cap.mesh = eb
		var em := StandardMaterial3D.new()
		em.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		em.albedo_color = Color(0.012, 0.005, 0.004)
		cap.material_override = em
		cap.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(cap)
		cap.position = dir * 24.8 + Vector3(0, 3.0, 0)
		cap.rotation.y = yaw
		# red glow rising from the depth
		var haze := MeshInstance3D.new()
		var hq := QuadMesh.new()
		hq.size = Vector2(5.5, 4.0)
		haze.mesh = hq
		var hm := StandardMaterial3D.new()
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		hm.albedo_texture = _tex("glow.png")
		hm.albedo_color = Color(1.0, 0.3, 0.06, 0.45)
		haze.material_override = hm
		haze.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(haze)
		haze.position = dir * 23.6 + Vector3(0, 1.2, 0)
		haze.rotation.y = yaw + PI
		# a torch on one wall
		FireFX.make(self, dir * 18.2 + side * 2.05 + Vector3(0, 2.1, 0), 0.55, Color(1.0, 0.45, 0.1))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	mm.instance_count = walls.size()
	for i in range(walls.size()):
		mm.set_instance_transform(i, walls[i])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = rock
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var lava := StandardMaterial3D.new()
	lava.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lava.albedo_color = Color(1.0, 0.38, 0.08)
	var sm := MultiMesh.new()
	sm.transform_format = MultiMesh.TRANSFORM_3D
	sm.mesh = bm
	sm.instance_count = seams.size()
	for i in range(seams.size()):
		sm.set_instance_transform(i, seams[i])
	var si := MultiMeshInstance3D.new()
	si.multimesh = sm
	si.material_override = lava
	si.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(si)


func flare() -> void:
	sigil_flare = 1.0


func _process(delta: float) -> void:
	if sigil_mat == null:
		return
	sigil_flare = maxf(0.0, sigil_flare - delta * 0.35)
	var pulse := 0.24 + 0.06 * sin(Time.get_ticks_msec() / 900.0)
	sigil_mat.albedo_color.a = pulse + 0.6 * sigil_flare


func _make_surroundings() -> void:
	# beyond the stands: a lava sea, broken spires and a far ring of cliffs
	var lava := MeshInstance3D.new()
	var lp := PlaneMesh.new()
	lp.size = Vector2(170, 170)
	lava.mesh = lp
	var lm := ShaderMaterial.new()
	lm.shader = LAVA_SHADER
	lm.set_shader_parameter("lava_tex", _tex("lava_c.jpg"))
	lm.set_shader_parameter("emit_tex", _tex("lava_e.jpg"))
	lm.set_shader_parameter("normal_tex", _tex("lava_n.jpg"))
	lm.set_shader_parameter("scale", 14.0)
	lava.material_override = lm
	lava.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(lava)
	lava.position = Vector3(0, -1.6, 0)
	var rock := _pbr("rock_c.jpg", "rock_n.jpg", "rock_r.jpg", Color(0.22, 0.17, 0.16), 1.0)
	rock.uv1_triplanar = true
	rock.uv1_world_triplanar = true
	rock.uv1_scale = Vector3(0.15, 0.15, 0.15)
	var xf := []
	var rng := RandomNumberGenerator.new()
	rng.seed = 1666
	for i in range(40):
		# spires: tall, thin, leaning a little
		var ang := TAU * float(i) / 40.0 + rng.randf() * 0.08
		var r := rng.randf_range(31.0, 40.0)
		var h := rng.randf_range(10.0, 26.0)
		var w := rng.randf_range(2.5, 5.0)
		var b := Basis.from_euler(Vector3(rng.randf_range(-0.12, 0.12), rng.randf() * TAU, rng.randf_range(-0.12, 0.12)))
		xf.append(Transform3D(b.scaled(Vector3(w, h, w * rng.randf_range(0.7, 1.3))), Vector3(cos(ang) * r, h / 2.0 - 2.0, sin(ang) * r)))
	for i in range(20):
		var ang := TAU * float(i) / 20.0
		var h := rng.randf_range(24.0, 40.0)
		xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(14.0, h, 10.0)), Vector3(cos(ang) * 56.0, h / 2.0 - 3.0, sin(ang) * 56.0)))
	var bm := BoxMesh.new()
	bm.size = Vector3.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = bm
	mm.instance_count = xf.size()
	for i in range(xf.size()):
		mm.set_instance_transform(i, xf[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = rock
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


func _make_ash() -> void:
	# grey ash and a few embers drifting down over the pit
	for k in range(2):
		var p := CPUParticles3D.new()
		p.amount = 70 if k == 0 else 26
		p.lifetime = 9.0
		p.preprocess = 9.0
		p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		p.emission_box_extents = Vector3(22, 0.5, 22)
		p.direction = Vector3(0.25, -1, 0.1)
		p.spread = 20.0
		p.gravity = Vector3(0, -0.25, 0)
		p.initial_velocity_min = 0.5
		p.initial_velocity_max = 1.1
		p.scale_amount_min = 0.5
		p.scale_amount_max = 1.0
		var q := QuadMesh.new()
		q.size = Vector2(0.06, 0.06) if k == 0 else Vector2(0.05, 0.05)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		if k == 0:
			m.albedo_color = Color(0.55, 0.5, 0.48, 0.55)
		else:
			m.albedo_color = Color(1.0, 0.5, 0.15, 0.9)
			m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		q.material = m
		p.mesh = q
		add_child(p)
		p.position = Vector3(0, 12.0, 0)


func _light(pos: Vector3, color: Color, energy: float, light_range: float) -> void:
	# Disabled for performance: in the GL Compatibility renderer every omni light draws each lit
	# mesh again. The arena glows through its emissive materials instead.
	if not USE_LIGHTS:
		return
	var l := OmniLight3D.new()
	l.light_color = color
	l.light_energy = energy
	l.omni_range = light_range
	l.shadow_enabled = false
	add_child(l)
	l.global_position = pos


func _tex(file: String) -> Texture2D:
	return load(T + file) as Texture2D


func _pbr(color: String, normal: String, rough: String, tint: Color, uv_scale: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _tex(color)
	m.albedo_color = tint
	m.normal_enabled = true
	m.normal_texture = _tex(normal)
	m.normal_scale = 1.2
	if rough != "":
		m.roughness_texture = _tex(rough)
		m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.roughness = 1.0
	m.uv1_scale = Vector3(uv_scale, uv_scale, 1.0)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	return m


func _apply_materials(model: Node3D) -> void:
	# Real photo-scanned textures (Poly Haven / ambientCG, CC0) replace the generated ones.
	var floor_mat := ShaderMaterial.new()
	floor_mat.shader = FLOOR_SHADER
	floor_mat.set_shader_parameter("albedo_tex", _tex("floor_c.jpg"))
	floor_mat.set_shader_parameter("normal_tex", _tex("floor_n.png"))
	floor_mat.set_shader_parameter("rough_tex", _tex("floor_r.png"))
	floor_mat.set_shader_parameter("emit_tex", _tex("floor_emit.jpg"))
	var lava_mat := ShaderMaterial.new()
	lava_mat.shader = LAVA_SHADER
	lava_mat.set_shader_parameter("lava_tex", _tex("lava_c.jpg"))
	lava_mat.set_shader_parameter("emit_tex", _tex("lava_e.jpg"))
	lava_mat.set_shader_parameter("normal_tex", _tex("lava_n.jpg"))
	var wall := _pbr("wall_c.jpg", "wall_n.png", "wall_r.jpg", Color(0.40, 0.33, 0.31), 1.0)
	var rock := _pbr("rock_c.jpg", "rock_n.jpg", "rock_r.jpg", Color(0.38, 0.33, 0.32), 1.0)
	var by_name := {"Floor": floor_mat, "Lava": lava_mat, "Stone": wall, "StoneDark": rock}
	for mesh_name in by_name.keys():
		var mi := model.find_child(String(mesh_name), true, false) as MeshInstance3D
		if mi == null:
			push_warning("Arena: mesh not found: " + String(mesh_name))
			continue
		mi.material_override = by_name[mesh_name]


func _no_shadows(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for c in node.get_children():
		_no_shadows(c)


func _fire(pos: Vector3) -> void:
	FireFX.make(self, pos, 1.0, Color(1.0, 0.45, 0.1))


func _place_prop(scene: PackedScene, marker_name: String, size: float, model: Node3D, depth := 1.0) -> bool:
	var mk := model.find_child(marker_name, true, false) as Node3D
	if mk == null:
		return false
	var p := scene.instantiate() as Node3D
	add_child(p)
	p.global_transform = mk.global_transform
	p.scale = Vector3(size, size, size * depth)
	_no_shadows(p)
	return true


func _make_crowd() -> void:
	# Hundreds of Meshy imps on the tiers, one draw call; motion lives in crowd.gdshader.
	var src := IMP.instantiate() as Node3D
	var mi := _first_mesh(src)
	if mi == null:
		push_warning("Arena: imp mesh not found")
		src.queue_free()
		return
	var tex: Texture2D = null
	var m0 := mi.mesh.surface_get_material(0) as BaseMaterial3D
	if m0 != null:
		tex = m0.albedo_texture
	var mat := ShaderMaterial.new()
	mat.shader = CROWD_SHADER
	mat.set_shader_parameter("albedo_tex", tex)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = mi.mesh
	var d: PackedFloat32Array = CrowdData.get_data()
	var n := d.size() / 7
	mm.instance_count = n
	var tints := [Color(0.85, 0.55, 0.5), Color(0.55, 0.4, 0.4), Color(0.95, 0.7, 0.55)]
	for i in range(n):
		var k := i * 7
		var b := Basis(Vector3.UP, d[k + 3]).scaled(Vector3.ONE * 1.25 * d[k + 4])
		mm.set_instance_transform(i, Transform3D(b, Vector3(d[k], d[k + 1], d[k + 2])))
		mm.set_instance_color(i, tints[int(d[k + 5]) % 3])
		mm.set_instance_custom_data(i, Color(d[k + 6], 0, 0, 0))
	crowd = MultiMeshInstance3D.new()
	crowd.multimesh = mm
	crowd.material_override = mat
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(crowd)
	src.queue_free()
	set_crowd(2)


func set_crowd(level: int) -> void:
	if crowd == null:
		return
	var n: int = mini(int(CROWD_LEVELS[clampi(level, 0, 3)]), crowd.multimesh.instance_count)
	crowd.multimesh.visible_instance_count = n
	crowd.visible = n > 0


func _first_mesh(n: Node) -> MeshInstance3D:
	if n is MeshInstance3D:
		return n as MeshInstance3D
	for c in n.get_children():
		var r := _first_mesh(c)
		if r != null:
			return r
	return null


func _make_council(model: Node3D) -> void:
	for i in range(3):
		_place_prop(THRONE, "M_Throne%d" % i, 4.0, model)
	_place_prop(THRONE, "M_ThroneBig", 7.0, model)
	var sum := Vector3.ZERO
	for i in range(3):
		var mk := model.find_child("M_Council%d" % i, true, false) as Node3D
		if mk == null:
			push_warning("Arena: council marker missing")
			continue
		# the Crimson Hellqueen takes the middle seat of the council
		var d := _demon(mk, 2.3, Color(1, 1, 1), HELLQUEEN) if i == 1 else _demon(mk, 2.2, Color(1, 1, 1))
		var anim := DemonUtil.find_animator(d)
		if anim != null:
			var clips := DemonUtil.anim_map(anim)
			council_animators.append(anim)
			council_clips.append(clips)
			if clips.has("idle"):
				anim.play(clips["idle"])
				anim.seek(0.6 * float(i), true)
		sum += mk.global_position
	var om := model.find_child("M_Overlord", true, false) as Node3D
	if om != null:
		var o := _demon(om, 3.3, Color(1.5, 0.45, 0.35))
		overlord_animator = DemonUtil.find_animator(o)
		if overlord_animator != null:
			overlord_clips = DemonUtil.anim_map(overlord_animator)
			if overlord_clips.has("idle"):
				overlord_animator.play(overlord_clips["idle"])
		_light(om.global_position + Vector3(0, 4.0, 3.0), Color(1.0, 0.3, 0.1), 3.0, 12.0)
		council_focus = (sum / 3.0).lerp(om.global_position, 0.45) + Vector3(0, 1.5, 0)
	_light(sum / 3.0 + Vector3(0, 3.5, 2.5), Color(1.0, 0.35, 0.12), 2.5, 10.0)


func _demon(marker: Node3D, scale_by: float, tint: Color, scene: PackedScene = null) -> Node3D:
	var d := (scene if scene != null else CASTER).instantiate() as Node3D
	add_child(d)
	d.global_transform = marker.global_transform
	d.scale = Vector3.ONE * scale_by
	var body := d.find_child("CasterBody", true, false) as MeshInstance3D
	if body != null and body.mesh != null and tint != Color(1, 1, 1):
		var src := body.mesh.surface_get_material(0) as BaseMaterial3D
		if src != null:
			var m := src.duplicate() as BaseMaterial3D
			m.albedo_color = tint
			body.set_surface_override_material(0, m)
	_no_shadows(d)
	return d


func overlord_cast() -> void:
	flare()
	# The overlord raises his hands to open the gates; the council roars.
	if overlord_animator != null and overlord_clips.has("cast"):
		overlord_animator.play(overlord_clips["cast"], 0.25)
		if overlord_clips.has("idle"):
			overlord_animator.queue(overlord_clips["idle"])
	for i in range(council_animators.size()):
		var a := council_animators[i]
		var clips: Dictionary = council_clips[i]
		if clips.has("cast2"):
			a.play(clips["cast2"], 0.3)
			if clips.has("idle"):
				a.queue(clips["idle"])


func council_cheer() -> void:
	flare()
	for i in range(council_animators.size()):
		var clips: Dictionary = council_clips[i]
		if clips.has("cast2"):
			council_animators[i].play(clips["cast2"], 0.3)
			if clips.has("idle"):
				council_animators[i].queue(clips["idle"])
