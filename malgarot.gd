extends "res://mob.gd"
## Malgarot, Lord of the Shattered Inferno: the fifth boss.
## Three phases by health, an inner heat gauge (0-100%), twelve abilities with floor warnings,
## an AI that reads where the hero stands, and windows of exhaustion when he is open to blows.

const MODEL := preload("res://assets/malgarot.glb")
const FX := preload("res://boss_fx.gd")
const HazardScript := preload("res://hazard.gd")
const TelegraphScript := preload("res://telegraph.gd")
const SCALE := 2.0
const EDGE := 12.4          # how far from the centre his body may go
const WALK_NATURAL := 2.8   # metres per second of the walk clip at speed 1 (scaled model)
const RUN_NATURAL_M := 7.0

# ability: clip, playback rate, heat gained, cooldown (s), first phase it appears in
const ABIL := {
	"swipe": ["swipe_r", 1.0, 4.0, 1.2, 1],
	"combo": ["combo", 1.25, 8.0, 6.0, 1],
	"stomp": ["stomp", 0.7, 10.0, 7.0, 1],
	"charge": ["cidle", 1.0, 8.0, 9.0, 1],
	"leap": ["jump", 1.0, 10.0, 11.0, 1],
	"whirl": ["whirl", 1.25, 8.0, 6.0, 1],
	"roar": ["roar", 1.0, 12.0, 20.0, 1],
	"breath": ["breath", 0.85, 18.0, 14.0, 2],
	"rift": ["rift", 1.75, 15.0, 9.0, 2],
	"geysers": ["geyser", 0.75, 15.0, 13.0, 2],
	"orbs": ["orbs", 1.4, 10.0, 6.0, 2],
}
const POWERFUL := ["combo", "stomp", "charge", "leap", "roar", "breath", "rift", "geysers"]
# moments inside each clip (clip seconds) when something happens
const EVENTS := {
	"swipe_r": [[0.6, "claw"]],
	"swipe_l": [[0.83, "claw"]],
	"combo": [[0.7, "claw"], [1.45, "claw"], [2.67, "combo_end"]],
	"stomp": [[0.25, "stomp_mark"], [0.75, "stomp"]],
	"whirl": [[0.3, "whirl_mark"], [0.95, "whirl"]],
	"rift": [[2.2, "rift_mark"], [3.45, "rift"]],
	"breath": [[0.3, "inhale"], [1.0, "breath_on"], [2.75, "breath_off"]],
	"geyser": [[0.3, "geyser_mark"], [1.4, "geyser_go"]],
	"orbs": [[0.3, "orb_form"], [0.8, "orbs"]],
	"roar": [[0.95, "roar"]],
	"jump": [[0.0, "leap_mark"], [0.55, "leap_up"], [1.4, "leap_land"]],
}

var phase := 1
var heat := 0.0
var ai := "rise"            # rise, chase, act, kneel, stagger, block, to_center, dead
var ai_t := 0.0
var think_t := 2.0
var cds := {}
var last_abil := ""
var segs: Array = []        # queue of {clip, rate, from, to, events, tag}
var seg: Dictionary = {}
var seg_t := 0.0            # clip time inside the current segment
var fired := {}
var act := ""               # ability being performed
var atk_buff_t := 0.0       # after a roar: faster blows
var vuln_t := 0.0           # takes +30% damage
var kneel_left := 0.0
var kneel_state := ""
var block_t := 0.0
var dmg_log: Array = []     # [time, amount]
var clock := 0.0
var near_t := 0.0
var still_t := 0.0
var last_ppos := Vector3.ZERO
var far_prev := 0.0
var flee_t := 0.0
var hurt_cd := 0.0
var spin_extra := 0.0
var leap_from := Vector3.ZERO
var leap_to := Vector3.ZERO
var charge_dir := Vector3.ZERO
var charge_go := 0.0
var charge_hit := false
var breath_on := false
var breath_tick := 0.0
var breath_drop := 0.0
var lock_dir := Vector3.ZERO
var safe_zones: Array = []
var pending_heat_release := false
var dead_t := 0.0
var glow_mat: StandardMaterial3D
var embers: CPUParticles3D
var aura: MeshInstance3D
var aura_mat: StandardMaterial3D
var breath_fx: CPUParticles3D
var hand_orb: MeshInstance3D
var transition_done := {}


func setup(p: Node3D, cave: Vector3, gate: Vector3, wave_hp: float, wave_damage: float, wave_speed: float, mob_kind: String = "imp") -> void:
	super.setup(p, cave, gate, wave_hp, wave_damage, wave_speed, mob_kind)
	speed = 2.3   # slow and sure; the phases speed him up
	path.clear()
	# he does not walk out of a cave: he climbs out of the floor in front of the council
	position = Vector3(0, -3.6, -5.0)


func _ready() -> void:
	add_to_group("mobs")
	is_boss = true
	kind = "fiend"
	model = MODEL.instantiate() as Node3D
	add_child(model)
	model.scale = Vector3.ONE * SCALE
	body = model.find_child("BossBody", true, false) as MeshInstance3D
	skeleton = _find_skeleton(model)
	animator = DemonUtil.find_animator(model)
	if animator != null:
		clips = DemonUtil.anim_map(animator)
		for c in ["cidle", "tired", "block"]:
			if clips.has(c):
				animator.get_animation(clips[c]).loop_mode = Animation.LOOP_LINEAR
	flash_mat = StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.albedo_color = Color(1.0, 0.95, 0.8, 0.0)
	_make_bar()
	_make_blood()
	blood.position = Vector3(0, 2.4, 0)
	_make_glow()
	yaw = 0.0
	inside = false
	_play("cidle", 0.0)


# ---------------------------------------------------------------- looks
func _make_glow() -> void:
	if body != null and body.mesh != null:
		var src := body.mesh.surface_get_material(0) as StandardMaterial3D
		if src != null:
			glow_mat = src.duplicate() as StandardMaterial3D
			glow_mat.emission_enabled = true
			body.set_surface_override_material(0, glow_mat)
	var glow := load("res://assets/tex/glow.png") as Texture2D
	embers = CPUParticles3D.new()
	embers.amount = 40
	embers.lifetime = 1.4
	embers.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	embers.emission_box_extents = Vector3(0.7, 1.4, 0.5)
	embers.direction = Vector3.UP
	embers.spread = 25.0
	embers.gravity = Vector3(0, 1.2, 0)
	embers.initial_velocity_min = 0.4
	embers.initial_velocity_max = 1.6
	embers.scale_amount_min = 0.2
	embers.scale_amount_max = 0.5
	var q := QuadMesh.new()
	q.size = Vector2(0.25, 0.25)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = glow
	q.material = m
	embers.mesh = q
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.85, 0.4, 1.0))
	g.set_color(1, Color(1.0, 0.2, 0.0, 0.0))
	embers.color_ramp = g
	embers.position = Vector3(0, 1.8, 0)
	embers.emitting = false
	add_child(embers)
	aura = MeshInstance3D.new()
	var aq := QuadMesh.new()
	aq.size = Vector2(5.0, 6.0)
	aura.mesh = aq
	aura_mat = StandardMaterial3D.new()
	aura_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	aura_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	aura_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	aura_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	aura_mat.albedo_texture = glow
	aura_mat.albedo_color = Color(1.0, 0.35, 0.05, 0.0)
	aura.material_override = aura_mat
	aura.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	aura.position = Vector3(0, 1.8, 0)
	add_child(aura)
	breath_fx = CPUParticles3D.new()
	breath_fx.amount = 70
	breath_fx.lifetime = 0.55
	breath_fx.local_coords = false
	breath_fx.spread = 13.0
	breath_fx.gravity = Vector3(0, 0.5, 0)
	breath_fx.initial_velocity_min = 11.0
	breath_fx.initial_velocity_max = 14.0
	breath_fx.scale_amount_min = 0.6
	breath_fx.scale_amount_max = 2.4
	var bq := QuadMesh.new()
	bq.size = Vector2(0.9, 0.9)
	bq.material = m
	breath_fx.mesh = bq
	var bg := Gradient.new()
	bg.set_color(0, Color(1.0, 0.95, 0.7, 1.0))
	bg.add_point(0.4, Color(1.0, 0.45, 0.05, 0.9))
	bg.set_color(1, Color(0.25, 0.05, 0.0, 0.0))
	breath_fx.color_ramp = bg
	breath_fx.emitting = false
	add_child(breath_fx)
	hand_orb = MeshInstance3D.new()
	var oq := QuadMesh.new()
	oq.size = Vector2(1.0, 1.0)
	hand_orb.mesh = oq
	var om := m.duplicate() as StandardMaterial3D
	om.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	om.vertex_color_use_as_albedo = false
	om.albedo_color = Color(1.0, 0.55, 0.15, 1.0)
	hand_orb.material_override = om
	hand_orb.visible = false
	hand_orb.top_level = true
	add_child(hand_orb)


func _update_look(delta: float) -> void:
	# cracks glow with the heat, and hotter still in the later phases
	var h := heat / 100.0
	# the texture's own cracks are what glows, so a little energy goes a long way
	var base := _pf(0.5, 0.9, 1.4)
	var e := base + h * 1.0 + (0.8 if ai == "act" and act == "doom" else 0.0)
	if ai == "kneel":
		e *= 0.5
	if ai == "dead":
		e *= clampf(1.0 - dead_t / 5.0, 0.0, 1.0) * (0.6 + 0.4 * sin(dead_t * 23.0))
	if glow_mat != null:
		glow_mat.emission_energy_multiplier = lerpf(glow_mat.emission_energy_multiplier, e, 1.0 - exp(-4.0 * delta))
		var hot := Color(0.35, 0.12, 0.04).lerp(Color(0.5, 0.24, 0.08), clampf((phase - 2) * 0.5 + maxf(h - 0.8, 0.0) * 2.0, 0.0, 1.0))
		glow_mat.emission = hot
	embers.emitting = ai != "dead" and ai != "rise" and (h >= 0.4 or phase >= 2)
	var aa := 0.0
	if h >= 0.8:
		aa = 0.22 + 0.08 * sin(clock * 9.0)
	if phase == 3:
		aa = maxf(aa, 0.12)
	aura_mat.albedo_color.a = lerpf(aura_mat.albedo_color.a, aa, 1.0 - exp(-5.0 * delta))


func _pf(a: float, b: float, c: float) -> float:
	## a value for each phase
	return a if phase <= 1 else (b if phase == 2 else c)


func _bone_pos(bn: String, fallback := Vector3(0, 2.6, 0)) -> Vector3:
	if skeleton != null:
		var i := skeleton.find_bone(bn)
		if i >= 0:
			return skeleton.global_transform * skeleton.get_bone_global_pose(i).origin
	return global_position + fallback


func _fwd() -> Vector3:
	return Vector3(sin(yaw), 0, cos(yaw))


func _shake(a: float) -> void:
	var sc := get_tree().current_scene
	if sc != null and sc.has_method("shake_cam"):
		sc.call("shake_cam", a)


func _later(t: float, c: Callable) -> void:
	get_tree().create_timer(t, false).timeout.connect(func() -> void:
		if is_instance_valid(self) and ai != "dead":
			c.call())


func _tele(shape: String, at: Vector3, dir: Vector3, r: float, dur: float, col := Color(1.0, 0.2, 0.05), w := 1.2, ang := 0.9) -> Node3D:
	var t := Node3D.new()
	t.set_script(TelegraphScript)
	t.set("shape", shape)
	t.set("radius", r)
	t.set("width", w)
	t.set("angle", ang)
	t.set("duration", dur)
	t.set("color", col)
	get_parent().add_child(t)
	t.global_position = Vector3(at.x, 0.0, at.z)
	if dir.length() > 0.01:
		t.rotation.y = atan2(-dir.x, -dir.z)   # the shapes point along local -Z
	return t


func _hazard(at: Vector3, r: float, life: float, dps_mult := 0.35) -> void:
	var h := Node3D.new()
	h.set_script(HazardScript)
	h.set("radius", r)
	h.set("life", life)
	h.set("dps", damage * dps_mult)
	h.set("player", player)
	get_parent().add_child(h)
	h.global_position = Vector3(at.x, 0.0, at.z)


# ---------------------------------------------------------------- damage to the hero
func _alive_target() -> bool:
	return player != null and is_instance_valid(player) and not bool(player.get("dead"))


func _deal(mult: float, from: Vector3, magic := false, knock := 0.0, slow := 0.0) -> void:
	if not _alive_target():
		return
	player.call("take_damage", damage * mult, from, magic)
	var how := String(player.get("last_block"))
	if knock > 0.0 and how != "dodge":
		player.call("knock", from, knock * (0.35 if how == "block" or how == "perfect" else 1.0))
	if slow > 0.0 and how == "hit":
		player.call("slow", slow)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _hit_circle(at: Vector3, r: float, mult: float, magic := false, knock := 0.0, slow := 0.0) -> bool:
	if _alive_target() and _flat(player.global_position, at) <= r:
		_deal(mult, at, magic, knock, slow)
		return true
	return false


func _hit_sector(r: float, min_cos: float, mult: float, knock := 0.0) -> void:
	if not _alive_target():
		return
	var to := player.global_position - global_position
	to.y = 0.0
	var d := to.length()
	if d <= r and (d < 0.8 or _fwd().dot(to / d) >= min_cos):
		_deal(mult, global_position, false, knock)


func _hit_line(from: Vector3, dir: Vector3, length: float, half_w: float, mult: float, magic := true) -> bool:
	if not _alive_target():
		return false
	var p := player.global_position - from
	p.y = 0.0
	var along := p.dot(dir)
	if along < 0.0 or along > length:
		return false
	if (p - dir * along).length() <= half_w:
		_deal(mult, from + dir * maxf(along - 1.0, 0.0), magic, 6.0)
		return true
	return false


# ---------------------------------------------------------------- damage to him
func take_damage(amount: float, from: Vector3) -> void:
	if ai == "dead" or ai == "rise":
		if has_meta("light_hit"):
			remove_meta("light_hit")
		return
	if has_meta("light_hit"):
		remove_meta("light_hit")
	var to := from - global_position
	to.y = 0.0
	if ai == "block" and to.length() > 0.01 and _fwd().dot(to.normalized()) > 0.1:
		amount *= 0.25
		_sparks()
	if vuln_t > 0.0 or ai == "kneel":
		amount *= 1.3
	hp -= amount
	flash = 0.12
	blood.restart()
	blood.emitting = true
	dmg_log.append([clock, amount])
	if hp <= 0.0:
		hp = 0.0
		_die()
		return
	# a heavy single blow makes him flinch when he is not busy
	if ai == "chase" and hurt_cd <= 0.0 and amount > max_hp * 0.03:
		hurt_cd = 2.5
		var side := _fwd().cross(Vector3.UP).dot(to.normalized()) if to.length() > 0.01 else 0.0
		var clip := "hit_heavy" if amount > max_hp * 0.06 else ("hit_r" if side > 0.3 else ("hit_l" if side < -0.3 else "hit"))
		_queue([{"clip": clip, "rate": 1.4, "to": 0.7}])
		_begin("flinch")
	_check_phase()


func add_poise(amount: float) -> void:
	if ai == "dead" or ai == "kneel" or ai == "rise" or (ai == "act" and act == "doom"):
		return
	poise += amount
	if poise >= 100.0:
		poise = 0.0
		stun(2.5)


func stun(seconds: float) -> void:
	# a broken guard: he staggers, drops to one knee and is open for a while
	if ai == "dead" or ai == "rise":
		return
	_stop_breath()
	_kneel(seconds + 1.5)


func freeze(seconds: float) -> void:
	if ai == "dead" or ai == "rise" or (ai == "act" and act == "doom"):
		return
	super.freeze(seconds)


func _die() -> void:
	ai = "dead"
	ai_t = 0.0
	dead_t = 0.0
	state = DEAD
	_stop_breath()
	hand_orb.visible = false
	remove_from_group("mobs")
	bar.visible = false
	bar_back.visible = false
	_drop_loot()
	segs.clear()
	_queue([{"clip": "hit_heavy", "rate": 0.55}, {"clip": "death", "rate": 0.8}])
	_next_seg()
	_shake(0.5)
	died.emit()


func _check_phase() -> void:
	var f := hp / max_hp
	var want := 1 if f > 0.65 else (2 if f > 0.25 else 3)
	if want <= phase:
		return
	phase = want
	if transition_done.has(phase):
		return
	transition_done[phase] = true
	if ai == "act" and act == "doom":
		return   # never on top of the ultimate; the new phase shows after it
	_stop_breath()
	hand_orb.visible = false
	if phase == 2:
		# grabs his chest, shakes, slams his fists together: a burst of fire
		_queue([{"clip": "hit_heavy", "rate": 0.5, "to": 1.0}, {"clip": "roar", "rate": 0.8, "events": [[0.95, "phase2_flash"]]}])
	else:
		_queue([{"clip": "kneel", "rate": 0.9, "to": 1.2}, {"clip": "roar", "rate": 0.9, "events": [[0.9, "phase3_blast"]]}])
	_begin("phase")


# ---------------------------------------------------------------- segments
func _queue(list: Array) -> void:
	segs.clear()
	for s in list:
		segs.append(s)
	seg = {}


func _begin(what: String) -> void:
	ai = "act"
	act = what
	ai_t = 0.0
	spin_extra = 0.0
	position.y = 0.0
	charge_go = 0.0
	_stop_breath()
	if hand_orb != null:
		hand_orb.visible = false
	_next_seg()


func _next_seg() -> bool:
	if segs.is_empty():
		seg = {}
		return false
	seg = segs.pop_front()
	var clip := String(seg["clip"])
	seg_t = float(seg.get("from", 0.0))
	fired = {}
	playing = &""
	_play(clip, 0.12)
	if animator != null and seg_t > 0.0:
		animator.seek(seg_t, true)
	return true


func _seg_len() -> float:
	if seg.has("to"):
		return float(seg["to"])
	if animator != null and clips.has(String(seg["clip"])):
		return animator.get_animation(clips[String(seg["clip"])]).length
	return 1.0


func _rate() -> float:
	var r := float(seg.get("rate", 1.0))
	if act in ABIL or act == "flinch":
		r *= _pf(1.0, 1.1, 1.2) * (1.2 if atk_buff_t > 0.0 else 1.0)
	return r


func _run_seg(delta: float) -> bool:
	## advances the current segment; false once the whole queue is done
	if seg.is_empty():
		return false
	var r := _rate()
	if animator != null:
		animator.speed_scale = r
	seg_t += delta * r
	var evs: Array = seg.get("events", EVENTS.get(String(seg["clip"]), []))
	for i in range(evs.size()):
		var ev: Array = evs[i]
		if not fired.has(i) and seg_t >= float(ev[0]):
			fired[i] = true
			_event(String(ev[1]))
			if ai != "act" and ai != "dead":
				return true   # the event switched him into another state
	if seg_t >= _seg_len():
		return _next_seg()
	return true


# ---------------------------------------------------------------- main loop
func _physics_process(delta: float) -> void:
	clock += delta
	ai_t += delta
	if bleed_t > 0.0 and ai != "dead":
		bleed_t -= delta
		hp -= bleed_dps * delta
		if hp <= 0.0:
			hp = 0.0
			_die()
	if flash > 0.0:
		flash -= delta
		flash_mat.albedo_color.a = clampf(flash / 0.12, 0.0, 1.0) * 0.45
		if body != null:
			body.material_overlay = flash_mat if flash > 0.0 else null
	_update_look(delta)
	if ai == "dead":
		_dead_tick(delta)
		model.rotation.y = yaw
		return
	if frozen > 0.0:
		frozen -= delta
		if animator != null:
			animator.speed_scale = 0.0 if frozen > 0.0 else 1.0
		if body != null and flash <= 0.0:
			body.material_overlay = ice_mat if frozen > 0.0 else null
		return
	if animator != null:
		animator.speed_scale = 1.0
	hurt_cd -= delta
	atk_buff_t -= delta
	vuln_t -= delta
	think_t -= delta
	for k in cds.keys():
		cds[k] = float(cds[k]) - delta
	_watch_player(delta)
	match ai:
		"rise":
			_rise(delta)
		"chase":
			_chase_m(delta)
		"act":
			_act_tick(delta)
		"kneel":
			_kneel_tick(delta)
		"block":
			block_t -= delta
			_face(delta, 1.5)
			if block_t <= 0.0:
				ai = "chase"
				think_t = 0.3
				if randf() < 0.5 and float(cds.get("roar", 0.0)) <= 0.0:
					_start("roar")
		"to_center":
			_to_center(delta)
	var flat := Vector2(position.x, position.z)
	if inside and flat.length() > EDGE:
		flat = flat.normalized() * EDGE
		position.x = flat.x
		position.z = flat.y
	model.rotation.y = yaw + spin_extra
	if breath_on:
		_breath_tick(delta)
	if hand_orb.visible:
		hand_orb.global_position = _bone_pos("RightHand")
		hand_orb.scale = Vector3.ONE * (0.8 + 0.25 * sin(clock * 20.0))


func _watch_player(delta: float) -> void:
	if not _alive_target():
		return
	var pp := player.global_position
	var d := _flat(pp, global_position)
	near_t = near_t + delta if d < 4.5 else maxf(0.0, near_t - delta * 2.0)
	if last_ppos.distance_to(pp) < 0.05 * 60.0 * delta + 0.002:
		still_t += delta
	else:
		still_t = maxf(0.0, still_t - delta * 3.0)
	last_ppos = pp
	if d > far_prev + 0.01 and d > 6.0:
		flee_t += delta
	else:
		flee_t = maxf(0.0, flee_t - delta)
	far_prev = d
	while not dmg_log.is_empty() and clock - float(dmg_log[0][0]) > 2.5:
		dmg_log.pop_front()


func _face(delta: float, rate: float) -> void:
	if not _alive_target():
		return
	var to := player.global_position - global_position
	if to.length() > 0.01:
		var want := atan2(to.x, to.z)
		var diff := wrapf(want - yaw, -PI, PI)
		yaw += clampf(diff, -rate * delta, rate * delta)


func _rise(delta: float) -> void:
	# claws out of the floor: cracks, fire, the ground shakes; then a roar
	if ai_t < 0.05:
		FX.radial_cracks(get_parent(), Vector3(position.x, 0, position.z), 5.0, 9)
		_shake(0.4)
	var k := clampf(ai_t / 3.0, 0.0, 1.0)
	position.y = lerpf(-3.6, 0.0, k * k * (3.0 - 2.0 * k))
	if int(ai_t * 4.0) != int((ai_t - delta) * 4.0) and ai_t < 3.0:
		FX.burst(get_parent(), Vector3(position.x + randf_range(-2.0, 2.0), 0, position.z + randf_range(-2.0, 2.0)), 0.7)
	_face(delta, 2.0)
	if ai_t >= 3.0:
		position.y = 0.0
		inside = true
		_queue([{"clip": "roar", "rate": 1.0, "events": [[0.95, "intro_roar"]]}])
		_begin("intro")


func _chase_m(delta: float) -> void:
	if not _alive_target():
		_play("idle", 0.4)
		return
	var to := player.global_position - global_position
	to.y = 0.0
	var d := to.length()
	var spd := speed * _pf(1.0, 1.15, 1.3)
	if think_t <= 0.0:
		var pick := _choose(d, to)
		if ai != "chase":
			return
		if pick != "":
			_start(pick)
			return
		think_t = 0.4
	_face(delta, 2.2 * _pf(1.0, 1.15, 1.3))
	if d > 3.2:
		var v := spd * (1.6 if d > 9.0 else 1.0)
		position += _fwd() * v * delta
		if v > 3.2:
			_play("run", 0.25)
			if animator != null:
				animator.speed_scale = v / RUN_NATURAL_M * 1.3
		else:
			_play("walk", 0.25)
			if animator != null:
				animator.speed_scale = v / WALK_NATURAL * 1.3
	else:
		_play("cidle", 0.3)


func _rel(to: Vector3) -> String:
	var d := to.length()
	if d < 0.01:
		return "front"
	var c := _fwd().dot(to / d)
	if c > 0.5:
		return "front"
	if c < -0.35:
		return "back"
	return "side"


func _ok(a: String) -> bool:
	if not ABIL.has(a):
		return false
	if int(ABIL[a][4]) > phase:
		return false
	if float(cds.get(a, 0.0)) > 0.0:
		return false
	if a == last_abil and a in POWERFUL:
		return false
	return true


func _choose(d: float, to: Vector3) -> String:
	var rel := _rel(to)
	var w := {}
	var burst := 0.0
	for e in dmg_log:
		burst += float(e[1])
	if burst > max_hp * 0.08 and randf() < 0.5:
		ai = "block"
		block_t = 1.6
		_play("block", 0.15)
		dmg_log.clear()
		return ""
	if d < 4.6:
		if rel == "front":
			w = {"swipe": 3.0, "combo": 2.0, "breath": 1.2, "stomp": 0.6}
		elif rel == "back":
			w = {"whirl": 3.0, "stomp": 1.5}
		else:
			w = {"swipe": 2.5, "whirl": 2.0}
		if near_t > 5.0:
			w["stomp"] = float(w.get("stomp", 0.0)) + 3.0
			w["whirl"] = float(w.get("whirl", 0.0)) + 2.0
			w["roar"] = 1.5
	elif d < 8.0:
		w = {"breath": 1.5, "rift": 1.2, "charge": 1.0, "orbs": 1.0}
	else:
		w = {"charge": 2.0, "leap": 2.0, "orbs": 2.0, "rift": 1.5, "geysers": 1.0}
	if flee_t > 1.2:
		for a in ["charge", "leap", "orbs"]:
			w[a] = float(w.get(a, 0.0)) + 2.5
	if still_t > 3.0:
		for a in ["geysers", "rift", "leap"]:
			w[a] = float(w.get(a, 0.0)) + 2.5
	if bool(player.get("bow_on")) and d > 6.0:
		for a in ["orbs", "rift", "geysers", "charge"]:
			w[a] = float(w.get(a, 0.0)) + 1.5
	var total := 0.0
	var pool := []
	for a in w:
		if _ok(String(a)):
			total += float(w[a])
			pool.append([String(a), float(w[a])])
	if pool.is_empty():
		return ""
	var r := randf() * total
	for p in pool:
		r -= float(p[1])
		if r <= 0.0:
			return String(p[0])
	return String(pool[0][0])


func _start(a: String) -> void:
	var info: Array = ABIL[a]
	cds[a] = float(info[3])
	last_abil = a
	heat = minf(100.0, heat + float(info[2]))
	var clip := String(info[0])
	if a == "swipe" and _alive_target():
		var to := player.global_position - global_position
		to.y = 0.0
		if to.length() > 0.01 and _fwd().cross(Vector3.UP).dot(to.normalized()) < -0.25:
			clip = "swipe_l"
	if a == "charge":
		# head down, knees bent: the first part of dropping to a knee is a good crouch
		_queue([{"clip": "kneel", "rate": 0.6, "to": 0.5, "events": [[0.0, "charge_mark"], [0.49, "charge_go"]]}])
	else:
		_queue([{"clip": clip, "rate": float(info[1])}])
	_begin(a)


func _act_tick(delta: float) -> void:
	if act == "charge" and charge_go > 0.0:
		_charge_run(delta)
		return
	if act == "leap" and seg.get("clip", "") == "jump":
		var ct := seg_t
		if ct >= 0.55 and ct <= 1.4:
			var u := clampf((ct - 0.55) / 0.85, 0.0, 1.0)
			var p := leap_from.lerp(leap_to, u * u * (3.0 - 2.0 * u))
			position = Vector3(p.x, sin(u * PI) * 2.2, p.z)
	if act == "whirl" and seg.get("clip", "") == "whirl":
		var u2 := clampf((seg_t - 0.45) / 0.9, 0.0, 1.0)
		spin_extra = TAU * u2 * u2 * (3.0 - 2.0 * u2)
	elif act in ["swipe", "combo", "orbs", "stomp", "flinch", "breath"]:
		# he follows the hero only while winding up, never once the blow is on its way
		if seg_t < 0.45 or (act == "breath" and breath_on):
			_face(delta, 2.5 if act != "breath" else 0.55)
	if not _run_seg(delta):
		_end_act()


func _end_act() -> void:
	spin_extra = 0.0
	position.y = 0.0
	_stop_breath()
	hand_orb.visible = false
	var done := act
	act = ""
	if done == "doom":
		heat = 0.0
		_kneel(randf_range(4.5, 5.5))
		return
	if heat >= 100.0 or pending_heat_release:
		pending_heat_release = false
		if phase >= 3:
			_start_doom()
		else:
			_heat_release()
		return
	ai = "chase"
	var gap: Array = [[1.2, 1.8], [0.7, 1.2], [0.4, 0.8]][phase - 1]
	think_t = randf_range(float(gap[0]), float(gap[1]))
	if done in ["combo", "leap", "rift", "geysers", "breath"]:
		think_t += 0.6   # a gap to strike back after a heavy attack


func _heat_release() -> void:
	# overheated before the last phase: a weaker blast of fire with the roar, then exhaustion
	_queue([{"clip": "roar", "rate": 1.0, "events": [[0.95, "heat_blast"]]}])
	_begin("heat")


func _start_doom() -> void:
	act = "doom"
	ai = "to_center"
	ai_t = 0.0


func _to_center(delta: float) -> void:
	var to := -position
	to.y = 0.0
	if to.length() < 0.8 or ai_t > 4.0:
		_queue([{"clip": "geyser", "rate": 0.5, "to": 1.45, "events": [[0.0, "doom_mark"]]},
			{"clip": "combo", "rate": 1.0, "from": 2.0, "to": 3.2, "events": [[2.67, "doom_hit"]]}])
		_begin("doom")
		return
	var want := atan2(to.x, to.z)
	yaw = lerp_angle(yaw, want, 1.0 - exp(-6.0 * delta))
	position += _fwd() * 6.0 * delta
	_play("run", 0.2)


func _kneel(seconds: float) -> void:
	_stop_breath()
	hand_orb.visible = false
	spin_extra = 0.0
	position.y = 0.0
	ai = "kneel"
	act = ""
	kneel_left = seconds
	kneel_state = "down"
	vuln_t = seconds
	playing = &""
	_play("kneel", 0.2)
	if animator != null:
		animator.speed_scale = 1.0


func _kneel_tick(delta: float) -> void:
	kneel_left -= delta
	if animator == null:
		if kneel_left <= 0.0:
			ai = "chase"
		return
	var pos := animator.current_animation_position
	if kneel_state == "down" and pos >= 1.3:
		kneel_state = "hold"
	if kneel_state == "hold":
		# heavy breathing on one knee: keep looping the kneeling part
		if pos >= 3.3:
			animator.seek(1.4, true)
		if kneel_left <= 1.8:
			kneel_state = "up"
			animator.seek(3.4, true)
	if kneel_state == "up" and (pos >= 5.1 or kneel_left <= -1.0):
		ai = "chase"
		think_t = 0.5


func _dead_tick(delta: float) -> void:
	dead_t += delta
	if not seg.is_empty():
		var r := float(seg.get("rate", 1.0))
		seg_t += delta * r
		if animator != null:
			animator.speed_scale = r
		if seg_t >= _seg_len():
			if not _next_seg() and animator != null:
				animator.speed_scale = 0.0
	if dead_t > 4.5 and dead_t - delta <= 4.5:
		# the obsidian body cracks apart into glowing shards
		FX.burst(get_parent(), global_position, 1.6, Color(1.0, 0.4, 0.05))
		FX.radial_cracks(get_parent(), Vector3(position.x, 0, position.z), 4.0, 8)
		_shake(0.4)
	if dead_t > 4.5:
		var k := clampf((dead_t - 4.5) / 2.5, 0.0, 1.0)
		model.scale = Vector3(SCALE, SCALE * (1.0 - 0.85 * k), SCALE)
		position.y = -0.6 * k
		if int(dead_t * 5.0) != int((dead_t - delta) * 5.0):
			FX.burst(get_parent(), global_position + Vector3(randf_range(-1.5, 1.5), 0, randf_range(-1.5, 1.5)), 0.45, Color(0.9, 0.3, 0.05))
	if dead_t > 8.0:
		queue_free()


# ---------------------------------------------------------------- events
func _event(e: String) -> void:
	var here := Vector3(global_position.x, 0.0, global_position.z)
	var f := _fwd()
	match e:
		"claw":
			_hit_sector(4.4, 0.2, 1.0, 3.0)
			FX.burst(get_parent(), here + f * 2.4, 0.35)
			_shake(0.15)
		"combo_end":
			var c := here + f * 2.4
			_hit_circle(c, 3.0, 1.8, false, 9.0)
			FX.wave(get_parent(), c, 3.4)
			FX.radial_cracks(get_parent(), c, 3.0, 6)
			FX.burst(get_parent(), c, 0.8)
			_shake(0.5)
			if phase == 3:
				_hazard(c, 1.4, 4.0)
		"stomp_mark":
			_tele("circle", here, Vector3.ZERO, 4.8 + (0.8 if phase == 3 else 0.0), 0.5 / _rate())
		"stomp":
			var r := 4.8 + (0.8 if phase == 3 else 0.0)
			_hit_circle(here, r, 0.9, false, 8.0, 1.2)
			FX.wave(get_parent(), here, r + 0.4)
			FX.radial_cracks(get_parent(), here, r, 9)
			_shake(0.55)
		"whirl_mark":
			_tele("circle", here, Vector3.ZERO, 4.3, 0.65 / _rate(), Color(1.0, 0.3, 0.05))
		"whirl":
			_hit_circle(here, 4.3, 1.1, false, 6.0)
			FX.wave(get_parent(), here + Vector3(0, 1.0, 0), 4.6, Color(1.0, 0.55, 0.2), 0.3)
			_shake(0.25)
		"rift_mark":
			lock_dir = f
			if _alive_target():
				var to := player.global_position - global_position
				to.y = 0.0
				if to.length() > 0.5:
					lock_dir = to.normalized()
					yaw = atan2(lock_dir.x, lock_dir.z)
			_tele("line", here + lock_dir * 1.2, lock_dir, 13.0, (3.45 - 2.2) / _rate(), Color(1.0, 0.25, 0.05), 2.0 + (0.6 if phase == 3 else 0.0))
		"rift":
			_shake(0.6)
			var start := here + lock_dir * 1.2
			FX.crack(get_parent(), start, start + lock_dir * 13.0, 3.0, 0.7)
			var hw := 1.0 + (0.3 if phase == 3 else 0.0)
			for i in range(11):
				var at := start + lock_dir * (0.6 + i * 1.2)
				_later(0.07 * i, _rift_pop.bind(at, hw, i))
		"inhale":
			_shake(0.15)
		"breath_on":
			breath_on = true
			breath_fx.emitting = true
			breath_tick = 0.0
			breath_drop = 0.4
		"breath_off":
			_stop_breath()
		"geyser_mark":
			_geysers_mark()
		"geyser_go":
			_geysers_go()
		"orb_form":
			hand_orb.visible = true
		"orbs":
			hand_orb.visible = false
			_throw_orbs()
		"roar":
			_hit_circle(here, 5.5, 0.5, true, 11.0)
			FX.wave(get_parent(), here, 6.0, Color(1.0, 0.6, 0.25))
			FX.burst(get_parent(), here, 1.0)
			_shake(0.5)
			atk_buff_t = 8.0
		"intro_roar":
			if _alive_target() and _flat(player.global_position, here) < 5.0:
				player.call("knock", here, 9.0)
			FX.wave(get_parent(), here, 7.0, Color(1.0, 0.6, 0.25))
			_shake(0.6)
		"heat_blast":
			_hit_circle(here, 7.0, 1.3, true, 12.0)
			FX.wave(get_parent(), here, 7.5, Color(1.0, 0.45, 0.1), 0.6)
			for i in range(8):
				var a := TAU * i / 8.0
				FX.burst(get_parent(), here + Vector3(sin(a), 0, cos(a)) * 3.5, 0.7)
			_shake(0.7)
			heat = 0.0
			_queue([])
			_kneel(4.0)
		"phase2_flash":
			FX.wave(get_parent(), here, 6.0, Color(1.0, 0.55, 0.2))
			FX.burst(get_parent(), here + Vector3(0, 0.5, 0), 1.0)
			if _alive_target() and _flat(player.global_position, here) < 4.0:
				player.call("knock", here, 8.0)
			_shake(0.5)
		"phase3_blast":
			_hit_circle(here, 6.5, 1.0, true, 13.0)
			FX.wave(get_parent(), here, 8.0, Color(1.0, 0.85, 0.6), 0.6)
			for i in range(10):
				var a2 := TAU * i / 10.0
				FX.burst(get_parent(), here + Vector3(sin(a2), 0, cos(a2)) * 4.0, 0.9)
			_shake(0.9)
		"charge_mark":
			charge_dir = f
			if _alive_target():
				var to2 := player.global_position - global_position
				to2.y = 0.0
				if to2.length() > 0.5:
					charge_dir = to2.normalized()
			yaw = atan2(charge_dir.x, charge_dir.z)
			_tele("line", here, charge_dir, 13.0, 0.5 / _rate(), Color(1.0, 0.25, 0.05), 2.6)
		"charge_go":
			charge_go = 0.001
			charge_hit = false
			playing = &""
			_play("run", 0.1)
		"leap_mark":
			leap_from = Vector3(position.x, 0, position.z)
			leap_to = leap_from + f * 6.0
			if _alive_target():
				leap_to = Vector3(player.global_position.x, 0, player.global_position.z)
			var fl := Vector2(leap_to.x, leap_to.z)
			if fl.length() > EDGE - 0.5:
				fl = fl.normalized() * (EDGE - 0.5)
				leap_to = Vector3(fl.x, 0, fl.y)
			var to3 := leap_to - leap_from
			if to3.length() > 0.1:
				yaw = atan2(to3.x, to3.z)
			_tele("circle", leap_to, Vector3.ZERO, 3.3 + (0.7 if phase == 3 else 0.0), 1.4 / _rate())
		"leap_up":
			FX.burst(get_parent(), leap_from, 0.6)
			_shake(0.2)
		"leap_land":
			position = Vector3(leap_to.x, 0, leap_to.z)
			var r2 := 3.3 + (0.7 if phase == 3 else 0.0)
			_hit_circle(leap_to, r2, 1.8, false, 10.0)
			FX.wave(get_parent(), leap_to, r2 + 1.0)
			FX.radial_cracks(get_parent(), leap_to, r2 + 0.5, 10)
			FX.burst(get_parent(), leap_to, 1.3)
			_shake(0.85)
			vuln_t = 2.0
			if phase == 3:
				_hazard(leap_to, 1.6, 4.0)
		"doom_mark":
			_doom_mark()
		"doom_hit":
			_doom_hit()


func _rift_pop(at: Vector3, hw: float, i: int) -> void:
	FX.burst(get_parent(), at, 0.8)
	_hit_circle(at, hw + 0.2, 1.4, true, 5.0)
	if phase == 3 and i % 3 == 0:
		_hazard(at, 1.1, 4.0)


func _burst_at(at: Vector3, size: float) -> void:
	FX.burst(get_parent(), at, size)


func _stop_breath() -> void:
	breath_on = false
	if breath_fx != null:
		breath_fx.emitting = false


func _breath_tick(delta: float) -> void:
	var head := _bone_pos("Head")
	var f := _fwd()
	breath_fx.global_position = head + f * 0.6 - Vector3(0, 0.2, 0)
	breath_fx.direction = (f - Vector3(0, 0.35, 0)).normalized()
	breath_tick -= delta
	breath_drop -= delta
	var reach := 7.5
	if breath_tick <= 0.0:
		breath_tick = 0.25
		if _alive_target():
			var to := player.global_position - global_position
			to.y = 0.0
			var d := to.length()
			if d < reach and d > 0.01 and f.dot(to / d) > cos(0.5):
				_deal(0.22, global_position, true)
	if breath_drop <= 0.0 and phase >= 2:
		breath_drop = 0.6
		_hazard(Vector3(global_position.x, 0, global_position.z) + f * randf_range(3.5, 6.5), 1.0, 3.5)


func _throw_orbs() -> void:
	if not _alive_target():
		return
	var from := _bone_pos("RightHand")
	var to := player.global_position + Vector3(0, 1.0, 0) - from
	to.y = 0.0
	var dir := to.normalized() if to.length() > 0.1 else _fwd()
	for a: float in [-0.3, 0.0, 0.3]:
		var fb := Node3D.new()
		fb.set_script(Fireball)
		fb.set("variant", "magma")
		fb.set("damage", damage * 0.7)
		fb.set("target", player)
		fb.set("owner_mob", self)
		var v := dir.rotated(Vector3.UP, a) * 9.0
		var flight := maxf(Vector2(to.x, to.z).length() / 9.0, 0.3)
		v.y = (player.global_position.y + 1.0 - from.y) / flight   # dips to chest height at the hero
		fb.set("velocity", v)
		get_parent().add_child(fb)
		fb.global_position = from


func _geysers_mark() -> void:
	safe_zones.clear()
	var n := int(_pf(5.0, 5.0, 7.0))
	var r := 1.8 if phase < 3 else 2.2
	var pts := []
	if _alive_target():
		var pp := Vector3(player.global_position.x, 0, player.global_position.z)
		pts.append(pp)
		var vel: Vector3 = player.get("velocity")
		vel.y = 0.0
		if vel.length() > 0.5:
			pts.append(pp + vel.normalized() * 3.0)
	var tries := 0
	while pts.size() < n and tries < 60:
		tries += 1
		var a := randf() * TAU
		var d := randf_range(2.0, EDGE - 1.0)
		var p := Vector3(sin(a) * d, 0, cos(a) * d)
		var ok := true
		for q in pts:
			if (q as Vector3).distance_to(p) < r * 2.2:
				ok = false
				break
		if ok:
			pts.append(p)
	var dur := (1.4 - 0.3) / _rate()
	for p in pts:
		_tele("circle", p as Vector3, Vector3.ZERO, r, dur)
	set_meta("geysers", pts)


func _geysers_go() -> void:
	var pts: Array = get_meta("geysers", [])
	var r := 1.8 if phase < 3 else 2.2
	for p in pts:
		var at := p as Vector3
		FX.burst(get_parent(), at, 1.1)
		_hit_circle(at, r, 1.5, true, 7.0)
		if phase == 3:
			_hazard(at, r * 0.8, 3.5)
	_shake(0.5)


func _doom_mark() -> void:
	# safe islands are shown first; everything else will burn
	safe_zones.clear()
	var pp := Vector3.ZERO
	if _alive_target():
		pp = Vector3(player.global_position.x, 0, player.global_position.z)
	# one island always within reach of the hero, two more elsewhere
	var a0 := atan2(pp.x, pp.z) + randf_range(-0.6, 0.6)
	var d0 := clampf(Vector2(pp.x, pp.z).length() + randf_range(-2.0, 2.0), 5.0, 10.5)
	safe_zones.append(Vector3(sin(a0) * d0, 0, cos(a0) * d0))
	for k in range(2):
		var a := a0 + TAU * (k + 1) / 3.0 + randf_range(-0.4, 0.4)
		var d := randf_range(6.0, 10.5)
		safe_zones.append(Vector3(sin(a) * d, 0, cos(a) * d))
	var dur := 1.45 / 0.5 + (2.67 - 2.0)
	_tele("circle", Vector3.ZERO, Vector3.ZERO, 13.4, dur, Color(1.0, 0.15, 0.02))
	for s in safe_zones:
		var t := _tele("circle", s as Vector3, Vector3.ZERO, 2.3, dur, Color(0.3, 0.75, 1.0))
		t.set("linger", 1.0)
	_shake(0.3)


func _doom_hit() -> void:
	var here := Vector3(global_position.x, 0.0, global_position.z)
	_shake(1.2)
	FX.wave(get_parent(), here, 14.0, Color(1.0, 0.5, 0.15), 0.9)
	FX.radial_cracks(get_parent(), here, 12.0, 14)
	FX.burst(get_parent(), here, 1.8)
	var safe := false
	if _alive_target():
		for s in safe_zones:
			if _flat(player.global_position, s as Vector3) <= 2.4:
				safe = true
	if not safe:
		_deal(4.0, here, true, 6.0)
	# columns of magma everywhere except the islands
	for i in range(26):
		var a := randf() * TAU
		var d := sqrt(randf()) * (EDGE + 0.5)
		var p := Vector3(sin(a) * d, 0, cos(a) * d)
		var clear := true
		for s in safe_zones:
			if p.distance_to(s as Vector3) < 2.6:
				clear = false
		if clear:
			_later(randf_range(0.0, 0.6), _burst_at.bind(p, randf_range(0.8, 1.4)))
	for i in range(6):
		var a2 := randf() * TAU
		var p2 := Vector3(sin(a2), 0, cos(a2)) * randf_range(3.0, 11.0)
		var clear2 := true
		for s in safe_zones:
			if p2.distance_to(s as Vector3) < 3.4:
				clear2 = false
		if clear2:
			_hazard(p2, 1.4, 5.0)


func _charge_run(delta: float) -> void:
	charge_go += delta
	var v := 12.0 * _pf(1.0, 1.1, 1.2)
	position += charge_dir * v * delta
	yaw = atan2(charge_dir.x, charge_dir.z)
	if animator != null:
		animator.speed_scale = v / RUN_NATURAL_M * 1.2
	if int(charge_go * 10.0) != int((charge_go - delta) * 10.0):
		FX.burst(get_parent(), Vector3(position.x, 0, position.z) - charge_dir * 1.0, 0.35)
		if phase == 3 and int(charge_go * 10.0) % 3 == 0:
			_hazard(Vector3(position.x, 0, position.z) - charge_dir * 1.5, 0.9, 3.0, 0.3)
	if not charge_hit and _hit_circle(global_position + charge_dir * 0.8, 1.9, 1.6, false, 13.0):
		charge_hit = true
		_shake(0.5)
	var flat := Vector2(position.x, position.z)
	if flat.length() >= EDGE - 0.1:
		# slammed into the arena wall: he reels for a moment
		charge_go = 0.0
		FX.burst(get_parent(), Vector3(position.x, 0, position.z) + charge_dir, 1.0)
		_shake(0.7)
		_queue([{"clip": "tired", "rate": 1.0, "to": 1.6}])
		_next_seg()
		act = "charge_wall"
		vuln_t = 1.6
		return
	if charge_go * v > 14.0:
		charge_go = 0.0
		_queue([{"clip": "hit_heavy", "rate": 1.3, "to": 0.8}])
		_next_seg()
		act = "charge_stop"
