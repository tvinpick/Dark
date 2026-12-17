extends Node3D
## Hero's arrow: flies straight, hurts the first demon on its line (or every demon when piercing).

var velocity := Vector3.ZERO
var shooter: Node3D        # the hero; damage goes through its hit_mob so crits, leech and aspects work
var mult := 1.0
var pierce := false
var heavy := false
var glow := Color(0, 0, 0, 0)
var life := 0.75
var hit_ids := {}
var primary_done := false
var fading := 0.0

static var shaft_mesh: Mesh
static var head_mesh: Mesh
static var wood_mat: StandardMaterial3D
static var iron_mat: StandardMaterial3D
static var glow_tex: Texture2D


func _ready() -> void:
	if shaft_mesh == null:
		wood_mat = StandardMaterial3D.new()
		wood_mat.albedo_color = Color(0.42, 0.3, 0.18)
		wood_mat.roughness = 0.8
		iron_mat = StandardMaterial3D.new()
		iron_mat.albedo_color = Color(0.5, 0.5, 0.55)
		iron_mat.metallic = 0.8
		iron_mat.roughness = 0.35
		var c := CylinderMesh.new()
		c.top_radius = 0.012
		c.bottom_radius = 0.012
		c.height = 0.72
		c.radial_segments = 5
		c.rings = 1
		c.material = wood_mat
		shaft_mesh = c
		var h := CylinderMesh.new()
		h.top_radius = 0.0
		h.bottom_radius = 0.032
		h.height = 0.09
		h.radial_segments = 4
		h.rings = 1
		h.material = iron_mat
		head_mesh = h
		glow_tex = load("res://assets/tex/glow.png") as Texture2D
	# the arrow points along local -Z; cylinders stand on Y, so lay them down
	var shaft := MeshInstance3D.new()
	shaft.mesh = shaft_mesh
	shaft.rotation.x = -PI / 2.0
	shaft.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(shaft)
	var head := MeshInstance3D.new()
	head.mesh = head_mesh
	head.rotation.x = -PI / 2.0
	head.position = Vector3(0, 0, -0.4)
	head.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(head)
	# fletching: two crossed red-black vanes at the back
	for i in range(2):
		var f := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.06, 0.16)
		var fm := StandardMaterial3D.new()
		fm.albedo_color = Color(0.45, 0.06, 0.04)
		fm.cull_mode = BaseMaterial3D.CULL_DISABLED
		q.material = fm
		f.mesh = q
		f.rotation = Vector3(-PI / 2.0, 0, PI / 2.0 * i)
		f.position = Vector3(0, 0, 0.3)
		f.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(f)
	var col := glow if glow.a > 0.0 else Color(1.0, 0.75, 0.4)
	if heavy or glow.a > 0.0:
		# a light streak behind enchanted and charged arrows
		var t := CPUParticles3D.new()
		t.amount = 18
		t.lifetime = 0.22
		t.local_coords = false
		t.gravity = Vector3.ZERO
		t.initial_velocity_min = 0.0
		t.initial_velocity_max = 0.2
		t.scale_amount_min = 0.25 if not heavy else 0.4
		t.scale_amount_max = 0.4 if not heavy else 0.6
		var q2 := QuadMesh.new()
		q2.size = Vector2(0.5, 0.5)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.vertex_color_use_as_albedo = true
		m.albedo_texture = glow_tex
		q2.material = m
		t.mesh = q2
		var g := Gradient.new()
		g.set_color(0, Color(col.r, col.g, col.b, 0.9))
		g.set_color(1, Color(col.r, col.g, col.b, 0.0))
		t.color_ramp = g
		t.position = Vector3(0, 0, 0.1)
		add_child(t)


func _physics_process(delta: float) -> void:
	if fading > 0.0:
		fading -= delta
		if fading <= 0.0:
			queue_free()
		return
	life -= delta
	var from := global_position
	var to := from + velocity * delta
	global_position = to
	if life <= 0.0 or Vector2(to.x, to.z).length() > 14.5:
		queue_free()
		return
	# sweep the step so fast arrows don't skip past a demon
	var a := Vector2(from.x, from.z)
	var b := Vector2(to.x, to.z)
	var ab := b - a
	var len2 := maxf(ab.length_squared(), 0.0001)
	for m in get_tree().get_nodes_in_group("mobs"):
		var n := m as Node3D
		if not bool(n.get("inside")) or hit_ids.has(n.get_instance_id()):
			continue
		var p := Vector2(n.global_position.x, n.global_position.z)
		var t := clampf((p - a).dot(ab) / len2, 0.0, 1.0)
		var radius := 0.55 * maxf(1.0, n.scale.x)
		if (a + ab * t).distance_to(p) > radius:
			continue
		hit_ids[n.get_instance_id()] = true
		if is_instance_valid(shooter):
			n.set_meta("light_hit", not heavy)
			var dealt: float = shooter.call("hit_mob", n, mult, not primary_done)
			var bleed := float((shooter.get("stats") as Dictionary).get("bleed", 0.0))
			if bleed > 0.0 and is_instance_valid(n) and n.is_in_group("mobs"):
				n.call("add_bleed", dealt * bleed / 100.0 / 3.0, 3.0)
			if heavy and is_instance_valid(n) and n.is_in_group("mobs"):
				n.call("add_poise", 14.0)
		primary_done = true
		if not pierce:
			# stick in the target for a moment
			if is_instance_valid(n) and n.is_in_group("mobs"):
				reparent.call_deferred(n)
			fading = 0.6
			return
