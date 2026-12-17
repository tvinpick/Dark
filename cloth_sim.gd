extends Node
## Verlet cloth for the red cape and the two front flaps.
## The player calls setup(skeleton) once and tick(delta) every rendered frame.
## Reads the animated skeleton (never changes bones) and simulates in world space.
## Row 0 of every panel is pinned to a bone; the rest swings with inertia,
## gravity and air drag, and is pushed out of capsules around the body.

const STEP := 1.0 / 60.0
const MAX_STEPS := 3
const DRAG := 0.976           # air drag on world velocity (per 1/60 s step)
const REL_KEEP_CAPE := 0.94   # how much swing relative to the body survives per step
const REL_KEEP_FLAP := 0.85
const ITERATIONS := 5
const MARGIN := 0.022
const GRAVITY := Vector3(0.0, -9.8, 0.0)
const CAPSULES := [
	["Hips", "Spine", 0.155], ["Spine", "Spine2", 0.155], ["Spine2", "Neck", 0.145], ["Neck", "Head", 0.10],
	["LeftUpLeg", "LeftLeg", 0.15], ["LeftLeg", "LeftFoot", 0.085],
	["RightUpLeg", "RightLeg", 0.15], ["RightLeg", "RightFoot", 0.085],
	["LeftArm", "LeftForeArm", 0.105], ["LeftForeArm", "LeftHand", 0.06],
	["RightArm", "RightForeArm", 0.105], ["RightForeArm", "RightHand", 0.06],
]
# Pauldrons: first 40 % of the upper arm, always collide with the cape.
const PAULDRONS := [["LeftArm", "LeftForeArm", 0.12, 0.4], ["RightArm", "RightForeArm", 0.12, 0.4]]
const FRONT_FLAPS := false
# The round shield on the left forearm pushes the cape away (5 spheres across the disc).
const SHIELD_SPHERES := [Vector3(0, 0, 0), Vector3(0.16, 0, 0), Vector3(-0.16, 0, 0), Vector3(0, 0, 0.16), Vector3(0, 0, -0.16)]
const SHIELD_R := 0.13
const KIND_CAPE := 0
const KIND_FLAP := 1
const CAPE_TEXTURE := preload("res://assets/cape.png")


class ClothPanel:
	var kind := 0
	var last_mid := Vector3.ZERO   # centre pin position at the previous cloth step
	var cols := 0
	var rows := 0
	var rest := PackedVector3Array()
	var pos := PackedVector3Array()
	var prev := PackedVector3Array()
	var pin_bone := PackedInt32Array()
	var pin_local := PackedVector3Array()
	var ca := PackedInt32Array()
	var cb := PackedInt32Array()
	var crest := PackedFloat32Array()
	var ck := PackedFloat32Array()


var speed := 0.0
var panels: Array[ClothPanel] = []
var cap_a := PackedInt32Array()
var cap_b := PackedInt32Array()
var cap_r := PackedFloat32Array()
var cap_pa := PackedVector3Array()
var cap_pb := PackedVector3Array()
var cap_arm := PackedInt32Array()
var cap_frac := PackedFloat32Array()
var cap_ymin := PackedFloat32Array()
var cap_ymax := PackedFloat32Array()
var hips_idx := -1
var spine_idx := -1
var hips_fwd_l := Vector3.BACK
var hips_up_l := Vector3.UP
var spine_fwd_l := Vector3.BACK
var spine_up_l := Vector3.UP
var hips_pos := Vector3.ZERO
var fh := Vector3.BACK
var uh := Vector3.UP
var rh := Vector3.RIGHT
var fs := Vector3.BACK
var us := Vector3.UP
var rs := Vector3.RIGHT
var reset_timer := 0.0
var shield: Node3D
var shield_pts := PackedVector3Array()
var shield_on := false
var uvs := PackedVector2Array()
var indices := PackedInt32Array()
var mesh_instance: MeshInstance3D
var mesh := ArrayMesh.new()
var accumulator := 0.0
var clock := 0.0
var configured := false
var reset_pending := true
var skeleton: Skeleton3D
var status := "плащ: не запущен"
var frames := 0
var missing_note := ""


func setup(s: Skeleton3D) -> void:
	skeleton = s
	if s == null:
		status = "плащ: нет скелета"
		return
	var missing := PackedStringArray()
	for c in CAPSULES:
		var a := s.find_bone(String(c[0]))
		var b := s.find_bone(String(c[1]))
		if a < 0 or b < 0:
			missing.append(String(c[0]) + "/" + String(c[1]))
			continue
		cap_a.append(a)
		cap_b.append(b)
		cap_r.append(float(c[2]) + MARGIN)
		cap_arm.append(1 if String(c[0]).contains("Arm") else 0)
		cap_frac.append(1.0)
	for c in PAULDRONS:
		var a := s.find_bone(String(c[0]))
		var b := s.find_bone(String(c[1]))
		if a < 0 or b < 0:
			continue
		cap_a.append(a)
		cap_b.append(b)
		cap_r.append(float(c[2]) + MARGIN)
		cap_arm.append(0)
		cap_frac.append(float(c[3]))
	cap_pa.resize(cap_a.size())
	cap_pb.resize(cap_a.size())
	cap_ymin.resize(cap_a.size())
	cap_ymax.resize(cap_a.size())
	# Body axes (model forward +Z, up +Y) expressed in the bones' own space.
	hips_idx = s.find_bone("Hips")
	spine_idx = s.find_bone("Spine2")
	if hips_idx < 0 or spine_idx < 0:
		missing.append("Hips/Spine2")
	else:
		var hb := s.get_bone_global_rest(hips_idx).basis.orthonormalized().inverse()
		hips_fwd_l = hb * Vector3(0, 0, 1)
		hips_up_l = hb * Vector3(0, 1, 0)
		var sb := s.get_bone_global_rest(spine_idx).basis.orthonormalized().inverse()
		spine_fwd_l = sb * Vector3(0, 0, 1)
		spine_up_l = sb * Vector3(0, 1, 0)
	# Cape: 9 x 12 grid hanging from the shoulders and the back of the neck.
	var pins := PackedVector3Array()
	var bones := PackedStringArray()
	for c in range(9):
		var u := -1.0 + 2.0 * float(c) / 8.0
		pins.append(Vector3(0.25 * u, 1.415 + 0.02 * u * u, -0.165 + 0.13 * u * u))
		if absf(u) < 0.5:
			bones.append("Spine2")
		elif u > 0.0:
			bones.append("LeftShoulder")
		else:
			bones.append("RightShoulder")
	_add_panel(s, KIND_CAPE, 9, 12, pins, bones, 1.02, 0.55, Vector3(0, 0, -1), 0.06, Rect2(0.0, 0.0, 1.0, 1.0))
	# Front flaps disabled: in the wide combat stance they cut through the thighs.
	for side in ([] if not FRONT_FLAPS else [-1.0, 1.0]):
		var fp := PackedVector3Array()
		var fb := PackedStringArray()
		for c in range(3):
			fp.append(Vector3(side * (0.06 + 0.045 * float(c)), 0.985, 0.155 - 0.01 * float(c)))
			fb.append("Hips")
		var region := Rect2(0.18, 0.0, 0.2, 1.0) if side < 0.0 else Rect2(0.62, 0.0, 0.2, 1.0)
		_add_panel(s, KIND_FLAP, 3, 7, fp, fb, 0.52, 0.15, Vector3(0, 0, 1), 0.02, region)
	var material := StandardMaterial3D.new()
	material.albedo_texture = CAPE_TEXTURE
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = 0.5
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.roughness = 0.92
	mesh_instance = MeshInstance3D.new()
	mesh_instance.name = "ClothMesh"
	mesh_instance.mesh = mesh
	mesh_instance.material_override = material
	mesh_instance.top_level = true
	mesh_instance.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(mesh_instance)
	mesh_instance.global_transform = Transform3D.IDENTITY
	configured = not panels.is_empty()
	if missing.is_empty():
		status = "плащ: готов"
	else:
		missing_note = " (нет костей: " + ", ".join(missing) + ")"
		status = "плащ: готов" + missing_note


func request_reset(delay: float = 0.0) -> void:
	# A delay lets the body finish a big pose change (getting up) before the cloth re-hangs.
	if delay <= 0.0:
		reset_pending = true
	else:
		reset_timer = delay


func _add_panel(s: Skeleton3D, kind: int, cols: int, rows: int, pins: PackedVector3Array, bones: PackedStringArray,
		drop: float, spread: float, out_dir: Vector3, out_amount: float, uv_rect: Rect2) -> void:
	# Packed arrays are value types: fill locals, then store them on the panel.
	var n := cols * rows
	var rest := PackedVector3Array()
	rest.resize(n)
	for r in range(rows):
		var f := float(r) / float(rows - 1)
		for c in range(cols):
			var q: Vector3 = pins[c]
			if r > 0:
				q.y -= drop * f
				q.x *= 1.0 + spread * f
				q += out_dir * out_amount * minf(1.0, f * 3.0)
			rest[r * cols + c] = q
	var pin_bone := PackedInt32Array()
	var pin_local := PackedVector3Array()
	for c in range(cols):
		var bi := s.find_bone(bones[c])
		if bi < 0:
			push_warning("Cloth: missing pin bone " + bones[c])
			status = "плащ: нет кости " + bones[c]
		pin_bone.append(bi)
		var rest_xf := s.get_bone_global_rest(bi) if bi >= 0 else Transform3D.IDENTITY
		pin_local.append(rest_xf.affine_inverse() * pins[c])
	var links: Array = []
	for r in range(rows):
		for c in range(cols):
			var i := r * cols + c
			if c + 1 < cols:
				links.append([i, i + 1, 1.0])
			if r + 1 < rows:
				links.append([i, i + cols, 1.0])
			if r + 1 < rows and c + 1 < cols:
				links.append([i, i + cols + 1, 0.6])
				links.append([i + 1, i + cols, 0.6])
			if r + 2 < rows:
				links.append([i, i + 2 * cols, 0.22])
			if c + 2 < cols:
				links.append([i, i + 2, 0.08])
	var ca := PackedInt32Array()
	var cb := PackedInt32Array()
	var crest := PackedFloat32Array()
	var ck := PackedFloat32Array()
	for l in links:
		var a: int = l[0]
		var b: int = l[1]
		ca.append(a)
		cb.append(b)
		crest.append(rest[a].distance_to(rest[b]))
		ck.append(float(l[2]))
	var p := ClothPanel.new()
	p.kind = kind
	p.cols = cols
	p.rows = rows
	p.rest = rest
	p.pos = rest.duplicate()
	p.prev = rest.duplicate()
	p.pin_bone = pin_bone
	p.pin_local = pin_local
	p.ca = ca
	p.cb = cb
	p.crest = crest
	p.ck = ck
	# Static UVs and triangles for the shared cloth mesh.
	var base := uvs.size()
	for r in range(rows):
		for c in range(cols):
			uvs.append(Vector2(uv_rect.position.x + uv_rect.size.x * float(c) / float(cols - 1),
					uv_rect.position.y + uv_rect.size.y * float(r) / float(rows - 1)))
	for r in range(rows - 1):
		for c in range(cols - 1):
			var i := base + r * cols + c
			indices.append_array(PackedInt32Array([i, i + cols, i + 1, i + 1, i + cols, i + cols + 1]))
	panels.append(p)


func tick(delta: float) -> void:
	if not configured:
		return
	var s := skeleton
	if s == null or not is_instance_valid(s):
		return
	if reset_timer > 0.0:
		reset_timer -= delta
		if reset_timer <= 0.0:
			reset_pending = true
	var xf := s.get_global_transform_interpolated()
	var ground := xf.origin.y + 0.02
	for k in range(cap_a.size()):
		var a := xf * s.get_bone_global_pose(cap_a[k]).origin
		var b := xf * s.get_bone_global_pose(cap_b[k]).origin
		b = a + (b - a) * cap_frac[k]
		cap_pa[k] = a
		cap_pb[k] = b
		cap_ymin[k] = minf(a.y, b.y) - cap_r[k]
		cap_ymax[k] = maxf(a.y, b.y) + cap_r[k]
	shield_on = shield != null and is_instance_valid(shield) and shield.is_visible_in_tree()
	if shield_on:
		var sx := shield.global_transform
		shield_pts.resize(SHIELD_SPHERES.size())
		for k in range(SHIELD_SPHERES.size()):
			shield_pts[k] = sx * SHIELD_SPHERES[k]
	if hips_idx >= 0 and spine_idx >= 0:
		var hp := s.get_bone_global_pose(hips_idx)
		hips_pos = xf * hp.origin
		var hb := (xf.basis * hp.basis).orthonormalized()
		uh = (hb * hips_up_l).normalized()
		fh = hb * hips_fwd_l
		fh = (fh - uh * fh.dot(uh)).normalized()
		rh = uh.cross(fh)
		var sb := (xf.basis * s.get_bone_global_pose(spine_idx).basis).orthonormalized()
		us = (sb * spine_up_l).normalized()
		fs = sb * spine_fwd_l
		fs = (fs - us * fs.dot(us)).normalized()
		rs = us.cross(fs)
	if not reset_pending:
		# Teleport guard: a huge jump of the first pin means respawn, not motion.
		var first := panels[0]
		var bi := first.pin_bone[0]
		var pin0 := xf * (s.get_bone_global_pose(bi) * first.pin_local[0]) if bi >= 0 else xf * first.pin_local[0]
		if pin0.distance_to(first.pos[0]) > 1.5:
			reset_pending = true
	if reset_pending:
		for p in panels:
			var pos := PackedVector3Array()
			pos.resize(p.rest.size())
			for i in range(p.rest.size()):
				pos[i] = xf * p.rest[i]
			p.pos = pos
			p.prev = pos.duplicate()
			p.last_mid = pos[p.cols / 2]
		reset_pending = false
		accumulator = 0.0
	accumulator = minf(accumulator + delta, STEP * MAX_STEPS)
	while accumulator >= STEP:
		accumulator -= STEP
		clock += STEP
		_substep(STEP, xf, s, ground)
	# Pinned rows follow the body every rendered frame, even between cloth steps.
	for p in panels:
		p.pos = _place_pins(p, p.pos, xf, s)
	_update_mesh()
	frames += 1
	if frames % 30 == 1:
		var top := panels[0].pos[4]
		var bottom := panels[0].pos[panels[0].pos.size() - 5]
		status = "плащ: %d точек, верх y=%.2f, низ y=%.2f" % [uvs.size(), top.y, bottom.y] + missing_note


func _place_pins(p: ClothPanel, pos: PackedVector3Array, xf: Transform3D, s: Skeleton3D) -> PackedVector3Array:
	for c in range(p.cols):
		var bi := p.pin_bone[c]
		if bi >= 0:
			pos[c] = xf * (s.get_bone_global_pose(bi) * p.pin_local[c])
		else:
			pos[c] = xf * p.pin_local[c]
	return pos


func _substep(h: float, xf: Transform3D, s: Skeleton3D, ground: float) -> void:
	var sf := clampf(speed / 3.5, 0.0, 1.0)
	for p in panels:
		var pos := p.pos
		var prev := p.prev
		var cols := p.cols
		var n := pos.size()
		var mid := cols / 2
		var mid_bone := p.pin_bone[mid]
		var mid_new := xf * (s.get_bone_global_pose(mid_bone) * p.pin_local[mid]) if mid_bone >= 0 else xf * p.pin_local[mid]
		var body_vel := mid_new - p.last_mid
		p.last_mid = mid_new
		var keep := REL_KEEP_CAPE if p.kind == KIND_CAPE else REL_KEEP_FLAP
		for c in range(cols):
			var bi := p.pin_bone[c]
			prev[c] = pos[c]
			if bi >= 0:
				pos[c] = xf * (s.get_bone_global_pose(bi) * p.pin_local[c])
			else:
				pos[c] = xf * p.pin_local[c]
		for i in range(cols, n):
			var c := i % cols
			var r := int(i / cols)
			var vel := (pos[i] - prev[i]) * DRAG
			vel = body_vel + (vel - body_vel) * keep
			prev[i] = pos[i]
			var flutter := sin(clock * 7.3 + float(c) * 1.7 + float(r) * 0.9) * (0.4 + 1.6 * sf)
			var force := GRAVITY + Vector3(flutter, 0.25 * flutter, 0.0)
			pos[i] = pos[i] + vel + force * h * h
		var ca := p.ca
		var cb := p.cb
		var crest := p.crest
		var ck := p.ck
		var m := ca.size()
		for it in range(ITERATIONS):
			for k in range(m):
				var a := ca[k]
				var b := cb[k]
				var wa := 0.0 if a < cols else 1.0
				var wb := 0.0 if b < cols else 1.0
				var wsum := wa + wb
				if wsum == 0.0:
					continue
				var d := pos[b] - pos[a]
				var ln := d.length()
				if ln < 0.000001:
					continue
				var corr := d * ((ln - crest[k]) / ln * ck[k] / wsum)
				if wa > 0.0:
					pos[a] = pos[a] + corr
				if wb > 0.0:
					pos[b] = pos[b] - corr
			pos = _limits(pos, p)
			pos = _collide(pos, cols, ground, p.kind)
		p.pos = pos
		p.prev = prev


func _limits(pos: PackedVector3Array, p: ClothPanel) -> PackedVector3Array:
	# Keep the cape behind the back and the flaps in front of the legs, with a
	# limited swing angle, so fast spins cannot push cloth through the body.
	if hips_idx < 0 or spine_idx < 0:
		return pos
	var cols := p.cols
	var n := pos.size()
	if p.kind == KIND_CAPE:
		var o := pos[cols / 2]
		var plane := -0.02 - (o - hips_pos).dot(fs)
		for i in range(cols, n):
			var rel := pos[i] - o
			var x := rel.dot(rs)
			var y := rel.dot(us)
			var z := rel.dot(fs)
			var drop := maxf(0.0, -y)
			y = minf(y, -0.02)
			var u := -1.0 + 2.0 * float(i % cols) / float(cols - 1)
			z = minf(z, minf(plane, 0.02 + 0.13 * u * u * maxf(0.0, 1.0 - drop / 0.3)))
			z = maxf(z, -(0.18 + 0.85 * drop))
			var lim := 0.30 + 0.55 * drop
			x = clampf(x, -lim, lim)
			pos[i] = o + rs * x + us * y + fs * z
	else:
		for i in range(cols, n):
			var c := i % cols
			var row := int(i / cols)
			var pin := pos[c]
			var rel := pos[i] - hips_pos
			var x := rel.dot(rh)
			var y := rel.dot(uh)
			var z := rel.dot(fh)
			var px := (pin - hips_pos).dot(rh)
			var py := (pin - hips_pos).dot(uh)
			var pz := (pin - hips_pos).dot(fh)
			var hang := float(row) * 0.52 / float(p.rows - 1)
			z = maxf(z, 0.10)
			y = minf(y, py - 0.86 * hang)
			var side := 0.04 + 0.35 * hang
			x = clampf(x, px - side, px + side)
			z = minf(z, pz + 0.05 + 0.7 * hang)
			pos[i] = hips_pos + rh * x + uh * y + fh * z
	return pos


func _collide(pos: PackedVector3Array, cols: int, ground: float, kind: int) -> PackedVector3Array:
	var nc := cap_pa.size()
	for i in range(cols, pos.size()):
		var p := pos[i]
		var row := int(i / cols)
		for k in range(nc):
			if p.y < cap_ymin[k] or p.y > cap_ymax[k]:
				continue
			if cap_arm[k] == 1 and (kind != KIND_CAPE or row < 3):
				continue
			var a := cap_pa[k]
			var ab := cap_pb[k] - a
			var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.000001), 0.0, 1.0)
			var q := a + ab * t
			var d := p - q
			var r := cap_r[k]
			var l2 := d.length_squared()
			if l2 < r * r and l2 > 0.00000001:
				p = q + d * (r / sqrt(l2))
		if shield_on and kind == KIND_CAPE and row >= 2:
			var rr := SHIELD_R + MARGIN
			for q in shield_pts:
				var d := p - q
				var l2 := d.length_squared()
				if l2 < rr * rr and l2 > 0.00000001:
					p = q + d * (rr / sqrt(l2))
		if p.y < ground:
			p.y = ground
		pos[i] = p
	return pos


func _update_mesh() -> void:
	var verts := PackedVector3Array()
	var normals := PackedVector3Array()
	for p in panels:
		var pos := p.pos
		var cols := p.cols
		var rows := p.rows
		for r in range(rows):
			for c in range(cols):
				var right := pos[r * cols + mini(c + 1, cols - 1)] - pos[r * cols + maxi(c - 1, 0)]
				var down := pos[mini(r + 1, rows - 1) * cols + c] - pos[maxi(r - 1, 0) * cols + c]
				var nn := right.cross(down)
				verts.append(pos[r * cols + c])
				normals.append(nn.normalized() if nn.length_squared() > 0.0000000001 else Vector3.UP)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = uvs
	arrays[Mesh.ARRAY_INDEX] = indices
	mesh.clear_surfaces()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
