extends Node3D
## Burning ground left by Malgarot's fire: hurts the hero standing in it, then dies down.

var radius := 1.0
var dps := 6.0
var life := 4.0
var player: Node3D
var mat: StandardMaterial3D
var t := 0.0
var fire: CPUParticles3D


func _ready() -> void:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(radius * 2.3, radius * 2.3)
	mi.mesh = q
	mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = load("res://assets/tex/glow.png") as Texture2D
	mat.albedo_color = Color(1.0, 0.35, 0.05, 0.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position.y = 0.05
	# low flames licking up from the patch
	fire = CPUParticles3D.new()
	fire.amount = int(6 + radius * 6)
	fire.lifetime = 0.7
	fire.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	fire.emission_sphere_radius = radius * 0.75
	fire.direction = Vector3.UP
	fire.spread = 8.0
	fire.gravity = Vector3(0, 1.5, 0)
	fire.initial_velocity_min = 0.4
	fire.initial_velocity_max = 1.0
	fire.scale_amount_min = 0.5
	fire.scale_amount_max = 1.0
	var fq := QuadMesh.new()
	fq.size = Vector2(0.45, 0.6)
	var fm := StandardMaterial3D.new()
	fm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	fm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	fm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	fm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	fm.vertex_color_use_as_albedo = true
	fm.albedo_texture = load("res://assets/tex/glow.png") as Texture2D
	fq.material = fm
	fire.mesh = fq
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.75, 0.3, 0.9))
	g.set_color(1, Color(0.8, 0.15, 0.0, 0.0))
	fire.color_ramp = g
	fire.position.y = 0.1
	add_child(fire)


func _physics_process(delta: float) -> void:
	t += delta
	var a := clampf(t / 0.3, 0.0, 1.0) * clampf((life - t) / 0.8, 0.0, 1.0)
	mat.albedo_color.a = 0.65 * a
	if t > life - 0.8:
		fire.emitting = false
	if t >= life:
		queue_free()
		return
	if player == null or not is_instance_valid(player) or bool(player.get("dead")):
		return
	var d := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z)
	if d.length() < radius and a > 0.5:
		player.call("take_dot", dps * delta)
