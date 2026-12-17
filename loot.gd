extends Node3D
## A drop on the arena floor: a pile of gold or a bag whose colour shows its rarity.

const RARITY_COLORS := [Color(0.75, 0.75, 0.75), Color(0.35, 0.55, 1.0), Color(1.0, 0.85, 0.2), Color(1.0, 0.45, 0.05), Color(0.3, 1.0, 0.35), Color(1.0, 0.2, 0.15)]

var kind := "gold"      # "gold" or "item"
var amount := 1
var rarity := 0         # 0 common, 1 magic, 2 rare, 3 legendary, 4 set
var t := 0.0
var hop := 0.0
var visual: Node3D


func _ready() -> void:
	add_to_group("loot")
	visual = Node3D.new()
	add_child(visual)
	if kind == "gold":
		_gold()
	else:
		_bag()
	hop = 0.35
	rotation.y = randf() * TAU


# Shared resources: every pile and bag reuses the same meshes, materials and glow texture
# instead of building new ones per drop.
static var pile_small: Mesh
static var pile_big: Mesh
static var glow_tex: Texture2D
static var mats := {}


static func _mat(key: String, c: Color, add := false) -> StandardMaterial3D:
	if mats.has(key):
		return mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = c
	if add:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_texture = _glow_tex()
	mats[key] = m
	return m


static func _glow_tex() -> Texture2D:
	if glow_tex == null:
		glow_tex = load("res://assets/tex/glow.png") as Texture2D
	return glow_tex


static func _pile(coins: int) -> Mesh:
	# several coins merged into one mesh: one draw per pile
	var coin := CylinderMesh.new()
	coin.top_radius = 0.07
	coin.bottom_radius = 0.07
	coin.height = 0.018
	coin.radial_segments = 10
	var st := SurfaceTool.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = coins
	for i in range(coins):
		var tf := Transform3D(Basis.from_euler(Vector3(rng.randf_range(-0.3, 0.3), rng.randf() * TAU, rng.randf_range(-0.3, 0.3))),
				Vector3(rng.randf_range(-0.09, 0.09), 0.01 + 0.018 * float(i % 3), rng.randf_range(-0.09, 0.09)))
		st.append_from(coin, 0, tf)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(1.0, 0.78, 0.2)
	m.metallic = 0.9
	m.roughness = 0.3
	m.emission_enabled = true
	m.emission = Color(0.6, 0.4, 0.05)
	st.set_material(m)
	return st.commit()


func _gold() -> void:
	if pile_small == null:
		pile_small = _pile(3)
		pile_big = _pile(6)
	var c := MeshInstance3D.new()
	c.mesh = pile_big if amount >= 12 else pile_small
	c.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.add_child(c)
	_glow(Color(1.0, 0.75, 0.2, 0.45), 0.45, "g")


func _bag() -> void:
	var col: Color = RARITY_COLORS[rarity]
	var body := MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.14
	s.height = 0.24
	s.radial_segments = 10
	s.rings = 5
	var key := "bag%d" % rarity
	var m: StandardMaterial3D = mats.get(key)
	if m == null:
		m = StandardMaterial3D.new()
		m.albedo_color = col.darkened(0.35)
		m.emission_enabled = true
		m.emission = col * 0.35
		mats[key] = m
	s.material = m
	body.mesh = s
	body.position.y = 0.12
	body.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visual.add_child(body)
	# a tall light beam only for valuable drops: legendary, set and relic stand out of the gold
	if rarity >= 3:
		var beam := MeshInstance3D.new()
		var b := CylinderMesh.new()
		b.top_radius = 0.02
		b.bottom_radius = 0.1
		b.height = 2.6 + 0.4 * float(rarity - 3)
		b.radial_segments = 8
		b.cap_top = false
		b.cap_bottom = false
		var bm := StandardMaterial3D.new()
		bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		bm.albedo_color = Color(col.r, col.g, col.b, 0.45)
		b.material = bm
		beam.mesh = b
		beam.position.y = b.height / 2.0
		beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(beam)
	var gsize := 0.5 if rarity < 2 else (0.8 if rarity == 2 else 1.1)
	_glow(Color(col.r, col.g, col.b, 0.6), gsize, key)


func _glow(c: Color, size: float, key: String) -> void:
	var g := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.orientation = PlaneMesh.FACE_Y
	q.material = _mat("glow_" + key, c, true)
	g.mesh = q
	g.position.y = 0.015
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)


func _process(delta: float) -> void:
	t += delta
	if hop > 0.0:
		hop -= delta
		visual.position.y = sin((0.35 - hop) / 0.35 * PI) * 0.45
	else:
		visual.position.y = 0.04 + 0.03 * sin(t * 3.0)
	visual.rotation.y += delta * 1.2


func collect(player: Node) -> void:
	if is_queued_for_deletion():
		return
	player.call("add_loot", kind, amount, rarity)
	queue_free()
