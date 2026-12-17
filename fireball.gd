extends Node3D
## Purple demon fireball: flies straight, hurts the hero on contact, fizzles on the arena wall.

var velocity := Vector3.ZERO
var damage := 10.0
var target: Node3D
var variant := ""          # "ice": slows the hero; a perfect block freezes the caster
var owner_mob: Node3D
const LOOK := {"ice": [Color(0.6, 0.88, 1.0), Color(0.2, 0.55, 1.0, 0.9), Color(0.7, 0.9, 1.0), Color(0.1, 0.3, 0.8)],
	"blink": [Color(1.0, 0.45, 1.0), Color(0.8, 0.1, 0.9, 0.9), Color(1.0, 0.6, 1.0), Color(0.5, 0.0, 0.6)],
	"magma": [Color(1.0, 0.6, 0.15), Color(1.0, 0.3, 0.0, 0.9), Color(1.0, 0.75, 0.3), Color(0.5, 0.08, 0.0)],
	"summoner": [Color(0.55, 1.0, 0.45), Color(0.2, 0.9, 0.15, 0.9), Color(0.7, 1.0, 0.6), Color(0.05, 0.5, 0.0)]}
var life := 3.2
var origin := Vector3.ZERO
var mesh: MeshInstance3D
var trail: CPUParticles3D
var dying := 0.0


func _ready() -> void:
	origin = global_position
	mesh = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.22
	s.height = 0.44
	s.radial_segments = 12
	s.rings = 6
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = LOOK[variant][0] if LOOK.has(variant) else Color(0.85, 0.45, 1.0)
	s.material = m
	mesh.mesh = s
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)
	var halo := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1.1, 1.1)
	var hm := StandardMaterial3D.new()
	hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	hm.albedo_color = LOOK[variant][1] if LOOK.has(variant) else Color(0.6, 0.15, 1.0, 0.9)
	hm.albedo_texture = _radial()
	q.material = hm
	halo.mesh = q
	halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(halo)
	trail = CPUParticles3D.new()
	trail.amount = 24
	trail.lifetime = 0.45
	trail.local_coords = false
	trail.gravity = Vector3.ZERO
	trail.initial_velocity_min = 0.1
	trail.initial_velocity_max = 0.4
	trail.spread = 180.0
	trail.scale_amount_min = 0.5
	trail.scale_amount_max = 0.9
	var grad := Gradient.new()
	var c0: Color = LOOK[variant][2] if LOOK.has(variant) else Color(0.9, 0.6, 1.0)
	var c1: Color = LOOK[variant][3] if LOOK.has(variant) else Color(0.3, 0.0, 0.6)
	grad.set_color(0, Color(c0.r, c0.g, c0.b, 1.0))
	grad.set_color(1, Color(c1.r, c1.g, c1.b, 0.0))
	trail.color_ramp = grad
	var tq := QuadMesh.new()
	tq.size = Vector2(0.35, 0.35)
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	tm.vertex_color_use_as_albedo = true
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.albedo_texture = _radial()
	tq.material = tm
	trail.mesh = tq
	add_child(trail)


func _radial() -> GradientTexture2D:
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(0.5, 0.0)
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	tex.gradient = g
	return tex


func _physics_process(delta: float) -> void:
	if dying > 0.0:
		dying -= delta
		mesh.scale = Vector3.ONE * maxf(dying / 0.25, 0.01) * 2.0
		if dying <= 0.0:
			queue_free()
		return
	life -= delta
	global_position += velocity * delta
	if variant == "magma" and global_position.y < 0.25:
		_burst()   # magma splashes on the floor
		return
	var flat := Vector2(global_position.x, global_position.z)
	if life <= 0.0 or flat.length() > 14.3:
		_burst()
		return
	if target != null and not bool(target.get("dead")):
		var hit_point := target.global_position + Vector3(0, 1.0, 0)
		if global_position.distance_to(hit_point) < 0.65:
			target.call("take_damage", damage, global_position - velocity.normalized() * 2.0, true)
			if variant == "ice":
				var how := String(target.get("last_block"))
				if how == "perfect" and owner_mob != null and is_instance_valid(owner_mob):
					owner_mob.call("freeze", 2.0)   # the cold goes back to its master
				elif how == "hit":
					target.call("slow", 2.0)
			_burst()


func _burst() -> void:
	if dying > 0.0:
		return
	dying = 0.25
	trail.emitting = false
	if variant == "magma":
		# Malgarot's magma clots leave a small burning patch where they splash
		var h := Node3D.new()
		h.set_script(load("res://hazard.gd"))
		h.set("radius", 0.9)
		h.set("life", 3.0)
		h.set("dps", damage * 0.25)
		h.set("player", target)
		get_parent().add_child(h)
		h.global_position = Vector3(global_position.x, 0.0, global_position.z)
