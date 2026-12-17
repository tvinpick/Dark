extends Node3D
## A warning painted on the floor before a boss blow lands: a faint zone and a brighter fill
## that grows until the moment of impact. Shapes: "circle", "line" (along local -Z), "cone" (along local -Z).

var shape := "circle"
var radius := 2.0        # circle / cone radius, line length
var width := 1.2         # line width
var angle := 0.9         # cone half-angle, radians
var duration := 1.0      # seconds until it is full (the blow lands then)
var linger := 0.25       # stays this long after filling
var color := Color(1.0, 0.2, 0.05)
var t := 0.0
var outer: MeshInstance3D
var inner: MeshInstance3D
var outer_mat: StandardMaterial3D
var inner_mat: StandardMaterial3D

static var glow_tex: Texture2D


func _ready() -> void:
	if glow_tex == null:
		glow_tex = load("res://assets/tex/ring.png") as Texture2D
	outer_mat = _mat(0.22)
	inner_mat = _mat(0.4 if shape == "circle" else 0.22)
	outer = MeshInstance3D.new()
	outer.mesh = _mesh(1.0)
	outer.material_override = outer_mat
	outer.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(outer)
	inner = MeshInstance3D.new()
	inner.mesh = _mesh(1.0)
	inner.material_override = inner_mat
	inner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(inner)
	outer.position.y = 0.05
	inner.position.y = 0.06
	_fill(0.0)


func _mat(a: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.no_depth_test = false
	m.albedo_color = Color(color.r, color.g, color.b, a)
	if shape == "circle":
		m.albedo_texture = glow_tex
	return m


func _mesh(k: float) -> Mesh:
	if shape == "circle":
		var p := PlaneMesh.new()
		p.size = Vector2(radius * 2.0, radius * 2.0) * k
		return p
	if shape == "line":
		var b := PlaneMesh.new()
		b.size = Vector2(width, radius)
		b.center_offset = Vector3(0, 0, -radius * 0.5)
		return b
	# cone: a fan of triangles in front of the owner
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	for i in range(n):
		var a0 := -angle + 2.0 * angle * float(i) / n
		var a1 := -angle + 2.0 * angle * float(i + 1) / n
		st.add_vertex(Vector3.ZERO)
		st.add_vertex(Vector3(sin(a0), 0, -cos(a0)) * radius)
		st.add_vertex(Vector3(sin(a1), 0, -cos(a1)) * radius)
	return st.commit()


func _fill(k: float) -> void:
	k = clampf(k, 0.02, 1.0)
	if shape == "line":
		inner.scale = Vector3(1.0, 1.0, k)
	else:
		inner.scale = Vector3(k, 1.0, k)


func _process(delta: float) -> void:
	t += delta
	_fill(t / maxf(duration, 0.01))
	var pulse := 0.75 + 0.25 * sin(t * 14.0)
	outer_mat.albedo_color.a = 0.22 * pulse
	if t > duration:
		var f := clampf(1.0 - (t - duration) / maxf(linger, 0.01), 0.0, 1.0)
		inner_mat.albedo_color.a = (0.6 if shape == "circle" else 0.3) * f
		outer_mat.albedo_color.a = 0.22 * f
		if f <= 0.0:
			queue_free()
