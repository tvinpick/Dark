extends Node3D
## A pool of demon poison on the floor: hurts the hero standing in it, then dries up.

var radius := 0.9
var dps := 4.0
var life := 5.0
var player: Node3D
var mat: StandardMaterial3D


func _ready() -> void:
	var mi := MeshInstance3D.new()
	var q := PlaneMesh.new()
	q.size = Vector2(radius * 2.4, radius * 2.4)
	mi.mesh = q
	mat = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_texture = load("res://assets/tex/glow.png") as Texture2D
	mat.albedo_color = Color(0.35, 1.0, 0.2, 0.0)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position.y = 0.04
	var b := CPUParticles3D.new()
	b.amount = int(4 + radius * 3)
	b.lifetime = 1.2
	b.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	b.emission_sphere_radius = radius * 0.8
	b.direction = Vector3.UP
	b.gravity = Vector3(0, 0.3, 0)
	b.initial_velocity_min = 0.2
	b.initial_velocity_max = 0.5
	var bq := QuadMesh.new()
	bq.size = Vector2(0.1, 0.1)
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.albedo_texture = mat.albedo_texture
	bm.albedo_color = Color(0.5, 1.0, 0.3, 0.8)
	bq.material = bm
	b.mesh = bq
	add_child(b)


func _physics_process(delta: float) -> void:
	life -= delta
	var a := clampf(minf(5.0 - life, life) / 0.4, 0.0, 1.0)
	mat.albedo_color.a = 0.55 * a
	if life <= 0.0:
		queue_free()
		return
	if player != null and is_instance_valid(player):
		var d := Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length()
		if d < radius:
			player.call("take_dot", dps * delta)
