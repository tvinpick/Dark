extends Node3D
## A demon that runs out of a cave, chases the hero and fights.

signal died
signal summon(at: Vector3)
signal raise(at: Vector3)   # the summoner calls imps out of the floor

# Variants of the two demons: same model and animations, new colour and behaviour.
# id: name, skin tint, glow, base kind
const VARIANTS := {
	"ice": ["Ледяной колдун", Color(0.55, 0.78, 1.0), Color(0.1, 0.4, 0.9), "caster"],
	"blink": ["Колдун-перевёртыш", Color(0.42, 0.28, 0.55), Color(0.65, 0.1, 0.95), "caster"],
	"summoner": ["Колдун-призыватель", Color(0.55, 0.85, 0.45), Color(0.15, 0.75, 0.2), "caster"],
	"ash": ["Пепельная гончая", Color(0.42, 0.4, 0.38), Color(1.0, 0.35, 0.05), "fiend"],
	"armor": ["Бронированная гончая", Color(0.32, 0.31, 0.35), Color(0.0, 0.0, 0.0), "fiend"],
	"toxic": ["Ядовитая гончая", Color(0.5, 0.85, 0.32), Color(0.25, 0.85, 0.1), "fiend"],
	"pack": ["Бесёнок стаи", Color(1.0, 0.5, 0.4), Color(0.55, 0.08, 0.0), "fiend"],
}
const ORB_COLORS := {"ice": Color(0.55, 0.85, 1.0), "blink": Color(0.9, 0.3, 1.0), "summoner": Color(0.45, 1.0, 0.35)}
const Puddle := preload("res://puddle.gd")

const FIEND := preload("res://assets/fiend.glb")
const CASTER := preload("res://assets/caster.glb")
const Fireball := preload("res://fireball.gd")
const Loot := preload("res://loot.gd")
const CASTER_SPEEDS := {"walk": 1.67, "back": 1.21, "left": 1.32, "right": 1.38}   # m/s of each clip
const CASTER_RELEASE := {"cast": 0.78, "cast2": 0.47, "spell1": 0.58, "spell2": 0.68}
const CASTER_SECOND := {"spell2": 0.95}   # the two-hand volley throws a second orb
var second_done := false
const FIEND_RUN_NATURAL := 2.04   # the crawl clip covers 2.04 m/s at speed 1
const FIEND_STRIKES := {"swipe": 0.42, "pounce": 1.30}
const POUNCE_LEAP := Vector2(0.15, 1.30)   # seconds of the pounce clip spent in the air
const DemonUtil := preload("res://demon_util.gd")
const RUN_NATURAL := 4.14     # metres per second the run clip covers at speed 1
const ARENA_RADIUS := 13.4
const ATTACK_RANGE := 1.55
const HIT_RANGE := 2.0
const ATTACKS := {"attack1": 0.40, "attack2": 0.57, "kick": 0.37}   # clip -> strike time (s)

enum { ENTER, CHASE, ATTACK, RECOVER, HIT, CHEER, DEAD }

var state := ENTER
var state_time := 0.0
var hp := 40.0
var max_hp := 40.0
var damage := 7.0
var speed := 3.2
var player: Node3D
var path: Array[Vector3] = []
var model: Node3D
var body: MeshInstance3D
var animator: AnimationPlayer
var clips := {}
var playing: StringName = &""
var yaw := 0.0
var attack_clip := ""
var attack_len := 1.0
var struck := false
var recover_time := 0.6
var flash := 0.0
var flash_mat: StandardMaterial3D
var bar: MeshInstance3D
var bar_back: MeshInstance3D
var blood: CPUParticles3D
var inside := false
var loot_mult := 1.0
var wave_n := 1
# bosses: big, never staggered, summon helpers, casters throw three orbs
var is_boss := false
var boss_name := ""
var summon_t := 6.0
var frozen := 0.0
var marked := 0.0          # «Последний довод» mark: next heavy blow deals double
var poise := 0.0           # bosses: heavy blows fill it; full = stunned and open for a combo
var bleed_dps := 0.0
var bleed_t := 0.0
var stun_mat: StandardMaterial3D
var mark_icon: Label3D
var ice_mat: StandardMaterial3D
var kind := "imp"
var pounce_cooldown := 1.5
var leap_dir := Vector3.ZERO
var leap_speed := 0.0
var cast_cooldown := 2.0
var strafe_dir := 1.0
var strafe_time := 0.0
var orb: Node3D
var orb_hidden := 0.0
var skeleton: Skeleton3D
var variant := ""
var blink_cd := 2.0
var raise_t := 5.0
var raises_left := 3
var puddle_t := 1.0
var fuse := -1.0
var fuse_ring: MeshInstance3D
var fuse_mat: StandardMaterial3D


func setup(p: Node3D, cave: Vector3, gate: Vector3, wave_hp: float, wave_damage: float, wave_speed: float, mob_kind: String = "imp") -> void:
	kind = mob_kind
	player = p
	path.clear()
	path.append(gate)
	path.append(gate.lerp(Vector3.ZERO, 0.15))
	max_hp = wave_hp
	hp = wave_hp
	damage = wave_damage
	speed = wave_speed
	position = cave


func _ready() -> void:
	add_to_group("mobs")
	if kind == "caster":
		model = CASTER.instantiate() as Node3D
		add_child(model)
		model.scale = Vector3.ONE * randf_range(0.97, 1.05)
		body = model.find_child("CasterBody", true, false) as MeshInstance3D
		skeleton = _find_skeleton(model)
		_make_orb()
		cast_cooldown = randf_range(1.5, 3.0)
		strafe_dir = 1.0 if randf() < 0.5 else -1.0
	else:
		kind = "fiend"
		model = FIEND.instantiate() as Node3D
		add_child(model)
		model.scale = Vector3.ONE * randf_range(0.95, 1.08)
		body = model.find_child("FiendBody", true, false) as MeshInstance3D
	if is_boss:
		model.scale *= 2.1
	if variant != "":
		_apply_variant_look()
	animator = DemonUtil.find_animator(model)
	if animator != null:
		clips = DemonUtil.anim_map(animator)
	flash_mat = StandardMaterial3D.new()
	flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	flash_mat.albedo_color = Color(1.0, 0.95, 0.8, 0.0)

	_make_bar()
	_make_blood()
	_play("run", 0.0)


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for c in node.get_children():
		var f := _find_skeleton(c)
		if f != null:
			return f
	return null


func _make_orb() -> void:
	# A purple flame held in the raised right hand; it leaves the hand as a fireball.
	if skeleton == null:
		return
	var att := BoneAttachment3D.new()
	skeleton.add_child(att)
	att.bone_name = "RightHand"
	orb = MeshInstance3D.new()
	var s := SphereMesh.new()
	s.radius = 0.12
	s.height = 0.24
	s.radial_segments = 10
	s.rings = 5
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = ORB_COLORS.get(variant, Color(0.8, 0.4, 1.0))
	s.material = m
	(orb as MeshInstance3D).mesh = s
	(orb as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	att.add_child(orb)
	orb.position = Vector3(0, 0.12, 0.04)


func _make_bar() -> void:
	bar_back = _quad(Vector2(0.9, 0.11), Color(0.05, 0.0, 0.0, 0.85))
	bar = _quad(Vector2(0.86, 0.07), Color(0.95, 0.15, 0.1, 1.0))
	var h := 1.55 if kind == "fiend" else (2.35 if kind == "caster" else 2.25)
	bar_back.position = Vector3(0, h, 0)
	bar.position = Vector3(0, h, 0.001)
	bar_back.visible = false
	bar.visible = false


func _quad(size: Vector2, color: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.no_depth_test = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = color
	m.render_priority = 2
	q.material = m
	mi.mesh = q
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mi


func _make_blood() -> void:
	blood = CPUParticles3D.new()
	blood.emitting = false
	blood.one_shot = true
	blood.amount = 18
	blood.lifetime = 0.55
	blood.explosiveness = 1.0
	blood.direction = Vector3.UP
	blood.spread = 70.0
	blood.initial_velocity_min = 1.5
	blood.initial_velocity_max = 3.2
	blood.gravity = Vector3(0, -9.0, 0)
	blood.scale_amount_min = 0.5
	blood.scale_amount_max = 1.0
	var box := BoxMesh.new()
	box.size = Vector3(0.06, 0.06, 0.06)
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.35, 0.0, 0.02)
	m.emission_enabled = true
	m.emission = Color(0.25, 0.0, 0.0)
	box.material = m
	blood.mesh = box
	add_child(blood)
	blood.position = Vector3(0, 0.8 if kind == "fiend" else (1.3 if kind == "caster" else 1.25), 0)


func _play(label: String, blend: float = 0.15) -> void:
	var full: StringName = clips.get(label, &"")
	if animator == null or full == &"":
		return
	if playing != full:
		animator.play(full, blend)
		playing = full


func _set_state(s: int) -> void:
	state = s
	state_time = 0.0


func is_dead() -> bool:
	return state == DEAD


func take_damage(amount: float, from: Vector3) -> void:
	if state == DEAD:
		return
	if has_meta("light_hit"):
		var light := bool(get_meta("light_hit"))
		remove_meta("light_hit")
		if variant == "armor" and light:
			# ordinary slashes glance off the armoured front
			var to := from - global_position
			to.y = 0.0
			var fwd := Vector3(sin(yaw), 0, cos(yaw))
			if to.length() > 0.01 and fwd.dot(to.normalized()) > 0.35:
				amount *= 0.2
				_sparks()
	hp -= amount
	flash = 0.12
	blood.restart()
	blood.emitting = true
	bar.visible = true
	bar_back.visible = true
	var away := global_position - from
	away.y = 0.0
	if away.length() > 0.01 and inside:
		position += away.normalized() * (0.35 if amount < 25.0 else 0.8)
	if hp <= 0.0:
		_die()
		return
	if is_boss:
		return   # bosses shrug off hits
	if not inside:
		return   # still in the tunnel: keep walking in, a hit must not stop it outside the arena
	if kind == "fiend" and state == ATTACK and attack_clip == "pounce" and state_time < POUNCE_LEAP.y:
		return   # a leaping fiend is not knocked out of the air
	_set_state(HIT)
	playing = &""
	_play("hit", 0.08)


func _die() -> void:
	_set_state(DEAD)
	_drop_loot()
	if variant == "ash":
		_arm_fuse()
	elif variant == "toxic":
		_drop_puddle(1.6, 6.0)
	if orb != null:
		orb.visible = false
	remove_from_group("mobs")
	bar.visible = false
	bar_back.visible = false
	playing = &""
	_play("death", 0.1)
	died.emit()


func _drop_loot() -> void:
	var g := Loot.new()
	g.kind = "gold"
	g.amount = int(round(randf_range(4.0, 8.0) * loot_mult * (1.3 if kind == "caster" else 1.0)))
	var gp := _in_arena(Vector3(global_position.x + randf_range(-0.3, 0.3), 0.0, global_position.z + randf_range(-0.3, 0.3)))
	g.position = gp
	get_parent().add_child(g)
	g.global_position = gp
	if is_boss:
		g.amount *= 8
		for k in range(3):
			var bi := Loot.new()
			bi.kind = "item"
			bi.rarity = [3 if randf() < 0.5 else 4, 2, 2][k]
			if k == 0 and wave_n >= 8 and randf() < 0.05:
				bi.rarity = 5
			var bp := _in_arena(Vector3(global_position.x + randf_range(-1.2, 1.2), 0.0, global_position.z + randf_range(-1.2, 1.2)))
			bi.position = bp
			get_parent().add_child(bi)
			bi.global_position = bp
		return
	if randf() < 0.25:
		var r := randf()
		var item := Loot.new()
		item.kind = "item"
		# better drops on later waves: relic from wave 8, legendary/set/rare chances creep up
		var w := float(wave_n)
		var p_relic := 0.004 if wave_n >= 8 else 0.0
		var p_leg := p_relic + minf(0.05, 0.012 + 0.001 * w)
		var p_set := p_leg + minf(0.07, 0.025 + 0.0015 * w)
		var p_rare := p_set + minf(0.22, 0.09 + 0.004 * w)
		var p_magic := p_rare + 0.28
		item.rarity = 5 if r < p_relic else (3 if r < p_leg else (4 if r < p_set else (2 if r < p_rare else (1 if r < p_magic else 0))))
		var ip := _in_arena(Vector3(global_position.x + randf_range(-0.5, 0.5), 0.0, global_position.z + randf_range(-0.5, 0.5)))
		item.position = ip
		get_parent().add_child(item)
		item.global_position = ip


func _in_arena(p: Vector3) -> Vector3:
	# loot always lands on the arena floor, where the hero and the imp can reach it
	var flat := Vector2(p.x, p.z)
	if flat.length() > ARENA_RADIUS - 0.6:
		flat = flat.normalized() * (ARENA_RADIUS - 0.6)
	return Vector3(flat.x, p.y, flat.y)


func add_poise(amount: float) -> void:
	if not is_boss or state == DEAD or frozen > 0.0:
		return
	poise += amount
	if poise >= 100.0:
		poise = 0.0
		stun(2.5)


func stun(seconds: float) -> void:
	frozen = seconds
	if stun_mat == null:
		stun_mat = StandardMaterial3D.new()
		stun_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		stun_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		stun_mat.albedo_color = Color(1.0, 0.85, 0.3, 0.35)
	ice_mat = stun_mat


func add_bleed(dps: float, seconds: float) -> void:
	# stacks: the remaining bleed is kept and the new one adds on top
	if state == DEAD:
		return
	bleed_dps = bleed_dps * clampf(bleed_t / seconds, 0.0, 1.0) + dps
	bleed_t = seconds


func consume_bleed() -> float:
	var left := bleed_dps * bleed_t
	bleed_dps = 0.0
	bleed_t = 0.0
	return left


func freeze(seconds: float) -> void:
	if state == DEAD:
		return
	frozen = maxf(frozen, seconds * (0.4 if is_boss else 1.0))
	if ice_mat == null or ice_mat == stun_mat:
		ice_mat = StandardMaterial3D.new()
		ice_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		ice_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		ice_mat.albedo_color = Color(0.5, 0.8, 1.0, 0.45)


func _physics_process(delta: float) -> void:
	if bleed_t > 0.0 and state != DEAD:
		bleed_t -= delta
		hp -= bleed_dps * delta
		if bar != null and hp > 0.0:
			bar.visible = true
			bar_back.visible = true
		if hp <= 0.0:
			_die()
			return
	if marked > 0.0 or (mark_icon != null and mark_icon.visible):
		marked = maxf(0.0, marked - delta)
		if mark_icon == null:
			mark_icon = Label3D.new()
			mark_icon.text = "◎"
			mark_icon.font_size = 96
			mark_icon.modulate = Color(1.0, 0.8, 0.25)
			mark_icon.outline_size = 12
			mark_icon.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			mark_icon.no_depth_test = true
			mark_icon.pixel_size = 0.006 * (2.0 if is_boss else 1.0)
			mark_icon.position = Vector3(0, 2.6 * (2.0 if is_boss else 1.0), 0)
			add_child(mark_icon)
		mark_icon.visible = marked > 0.0 and state != DEAD
	if frozen > 0.0 and state != DEAD:
		frozen -= delta
		if animator != null:
			animator.speed_scale = 0.0 if frozen > 0.0 else 1.0
		if body != null:
			body.material_overlay = ice_mat if frozen > 0.0 else null
		return
	if state != DEAD and inside:
		_variant_tick(delta)
	if is_boss and state != DEAD and inside:
		summon_t -= delta
		if summon_t <= 0.0:
			summon_t = randf_range(8.0, 11.0)
			summon.emit(global_position)
	state_time += delta
	pounce_cooldown -= delta
	cast_cooldown -= delta
	if orb_hidden > 0.0:
		orb_hidden -= delta
		if orb != null:
			orb.visible = orb_hidden <= 0.0
	if flash > 0.0:
		flash -= delta
		flash_mat.albedo_color.a = clampf(flash / 0.12, 0.0, 1.0) * 0.55
		if body != null:
			body.material_overlay = flash_mat if flash > 0.0 else null
	if bar.visible:
		var f := clampf(hp / max_hp, 0.0, 1.0)
		bar.scale = Vector3(maxf(f, 0.001), 1, 1)
	if animator != null:
		animator.speed_scale = 1.0
	match state:
		DEAD:
			if fuse > 0.0:
				fuse -= delta
				if fuse_ring != null:
					var k := 1.0 - fuse / 0.9
					fuse_mat.albedo_color.a = 0.25 + 0.6 * k * (0.6 + 0.4 * sin(state_time * 30.0))
				if fuse <= 0.0:
					_explode()
			if state_time > 3.0:
				position.y -= delta * 0.6
			if state_time > 5.0:
				queue_free()
			return
		ENTER:
			_enter(delta)
		CHASE:
			if kind == "caster":
				_caster_think(delta)
			else:
				_chase(delta)
		ATTACK:
			_attack(delta)
		RECOVER:
			_face_player(delta, 6.0)
			_play("idle")
			if state_time > recover_time:
				_set_state(CHASE)
		HIT:
			if state_time > 0.45:
				_set_state(CHASE)
		CHEER:
			if kind == "fiend" or kind == "caster":
				_play("idle", 0.3)
			else:
				_play("roar" if int(state_time / 2.4) % 2 == 0 else "idle2", 0.3)
			if player != null and not bool(player.get("dead")):
				_set_state(CHASE)
	_separate()
	if inside:
		var flat := Vector2(position.x, position.z)
		if flat.length() > ARENA_RADIUS:
			flat = flat.normalized() * ARENA_RADIUS
			position.x = flat.x
			position.z = flat.y
	model.rotation.y = yaw


func _enter(delta: float) -> void:
	if path.is_empty():
		inside = true
		_set_state(CHASE)
		return
	var target: Vector3 = path[0]
	var to := target - position
	to.y = 0.0
	if to.length() < 0.4:
		path.pop_front()
		return
	_move_towards(to, delta, speed)


func _chase(delta: float) -> void:
	if player == null:
		return
	if bool(player.get("dead")):
		_set_state(CHEER)
		return
	var to := player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	if kind == "fiend":
		if dist < 1.5:
			_start_fiend_attack("swipe", to)
			return
		if dist > 2.4 and dist < 4.2 and pounce_cooldown <= 0.0:
			_start_fiend_attack("pounce", to)
			return
	elif dist < ATTACK_RANGE:
		_start_attack()
		return
	_move_towards(to, delta, speed if dist > 3.0 else speed * 0.6)


func _move_towards(to: Vector3, delta: float, v: float) -> void:
	var dir := to.normalized()
	var want := atan2(dir.x, dir.z)
	yaw = lerp_angle(yaw, want, 1.0 - exp(-10.0 * delta))
	var fwd := Vector3(sin(yaw), 0, cos(yaw))
	position += fwd * v * delta
	if kind == "caster":
		_play("walk")
		if animator != null:
			animator.speed_scale = v / float(CASTER_SPEEDS["walk"])
		return
	if kind == "fiend":
		_play("run")
		if animator != null:
			animator.speed_scale = maxf(v, 1.0) / FIEND_RUN_NATURAL
		return
	if v > 2.2:
		_play("run")
		if animator != null:
			animator.speed_scale = maxf(v / RUN_NATURAL, 0.9)
	else:
		_play("walk")
		if animator != null:
			animator.speed_scale = v / 1.5


func _face_player(delta: float, rate: float) -> void:
	if player == null:
		return
	var to := player.global_position - global_position
	if to.length() > 0.01:
		yaw = lerp_angle(yaw, atan2(to.x, to.z), 1.0 - exp(-rate * delta))


func _start_attack() -> void:
	var keys := ATTACKS.keys()
	attack_clip = String(keys[randi() % keys.size()])
	var full: StringName = clips.get(attack_clip, &"")
	attack_len = animator.get_animation(full).length if (animator != null and full != &"") else 1.0
	struck = false
	_set_state(ATTACK)
	playing = &""
	_play(attack_clip, 0.12)


func _start_fiend_attack(clip: String, to: Vector3) -> void:
	attack_clip = clip
	var full: StringName = clips.get(clip, &"")
	attack_len = animator.get_animation(full).length if (animator != null and full != &"") else 1.0
	struck = false
	if clip == "pounce":
		pounce_cooldown = randf_range(3.0, 4.5)
		leap_dir = to.normalized()
		yaw = atan2(leap_dir.x, leap_dir.z)
		# land about a metre short of the target
		leap_speed = maxf(0.0, to.length() - 1.0) / (POUNCE_LEAP.y - POUNCE_LEAP.x)
	_set_state(ATTACK)
	playing = &""
	_play(clip, 0.12)


func _fiend_attack(delta: float) -> void:
	var strike_t := float(FIEND_STRIKES[attack_clip])
	if attack_clip == "pounce":
		if state_time > POUNCE_LEAP.x and state_time < POUNCE_LEAP.y:
			position += leap_dir * leap_speed * delta
	elif state_time < strike_t - 0.1:
		_face_player(delta, 8.0)
	if not struck and state_time >= strike_t:
		struck = true
		if player != null and not bool(player.get("dead")):
			var to := player.global_position - global_position
			to.y = 0.0
			var fwd := Vector3(sin(yaw), 0, cos(yaw))
			var reach := 1.9 if attack_clip == "pounce" else 1.8
			if to.length() < reach and (to.length() < 0.6 or fwd.dot(to.normalized()) > 0.2):
				player.call("take_damage", damage * (1.6 if attack_clip == "pounce" else 1.0), global_position)
	if state_time >= attack_len * 0.95:
		recover_time = randf_range(0.25, 0.6)
		_set_state(RECOVER)


func _caster_think(delta: float) -> void:
	# Keep 5-9 m away: step back when the hero closes in, strafe, throw fire when ready.
	if player == null:
		return
	if bool(player.get("dead")):
		_set_state(CHEER)
		return
	var to := player.global_position - global_position
	to.y = 0.0
	var dist := to.length()
	var dir := to / maxf(dist, 0.001)
	if variant == "blink" and dist < 3.5 and blink_cd <= 0.0:
		_blink()
		return
	yaw = lerp_angle(yaw, atan2(dir.x, dir.z), 1.0 - exp(-8.0 * delta))
	if cast_cooldown <= 0.0 and dist < 11.0 and dist > 2.0:
		_start_cast()
		return
	var left_v := Vector3(dir.z, 0, -dir.x)   # the caster's own left while it faces the hero
	var clip := "idle"
	var move := Vector3.ZERO
	if dist > 9.0:
		clip = "walk"
		move = dir
	elif dist < 5.0:
		clip = "back"
		move = -dir
	else:
		strafe_time -= delta
		if strafe_time <= 0.0:
			strafe_time = randf_range(1.2, 2.6)
			strafe_dir = -strafe_dir
		clip = "left" if strafe_dir > 0.0 else "right"
		move = left_v if clip == "left" else -left_v
	if clip == "idle":
		_play("idle")
		return
	var v := float(CASTER_SPEEDS[clip]) * 1.15
	position += move * v * delta
	_play(clip, 0.2)
	if animator != null:
		animator.speed_scale = 1.15


func _start_cast() -> void:
	# four spells: the two old throws and the aimed shot / two-hand volley from the library
	var pick := ["cast", "cast", "cast2"]
	if clips.has("spell1"):
		pick += ["spell1", "spell1"]
	if clips.has("spell2"):
		pick.append("spell2")
	attack_clip = String(pick[randi() % pick.size()])
	second_done = false
	var full: StringName = clips.get(attack_clip, &"")
	attack_len = animator.get_animation(full).length if (animator != null and full != &"") else 1.5
	struck = false
	cast_cooldown = randf_range(2.8, 4.2)
	_set_state(ATTACK)
	playing = &""
	_play(attack_clip, 0.15)


func _caster_attack(delta: float) -> void:
	var release := float(CASTER_RELEASE[attack_clip])
	if state_time < release:
		_face_player(delta, 6.0)
	if not struck and state_time >= release:
		struck = true
		_throw()
	if CASTER_SECOND.has(attack_clip) and not second_done and state_time >= float(CASTER_SECOND[attack_clip]):
		second_done = true
		orb_hidden = 0.0
		_throw()
	if state_time >= minf(attack_len, release + 0.9 + (0.35 if CASTER_SECOND.has(attack_clip) else 0.0)):
		recover_time = randf_range(0.2, 0.5)
		_set_state(RECOVER)


func _throw() -> void:
	if player == null or bool(player.get("dead")):
		return
	var from := global_position + Vector3(0, 1.4, 0)
	if orb != null and orb.is_inside_tree():
		from = orb.global_position
		orb.visible = false
		orb_hidden = 1.0
	var aim := player.global_position + Vector3(0, 1.0, 0)
	var dir := (aim - from).normalized()
	var spread := [0.0, -0.32, 0.32] if is_boss else [0.0]
	for ang in spread:
		var f2 := Fireball.new()
		f2.velocity = dir.rotated(Vector3.UP, float(ang)) * 7.5
		f2.damage = damage
		f2.target = player
		f2.variant = variant
		f2.owner_mob = self
		# Position before entering the tree: _ready() starts the world-space trail and records
		# the origin, so adding it at (0,0,0) first flashed a purple puff in the arena centre.
		var parent := get_parent() as Node3D
		f2.position = parent.to_local(from) if parent != null else from
		get_parent().add_child(f2)
		f2.global_position = from


func _attack(delta: float) -> void:
	if kind == "caster":
		_caster_attack(delta)
		return
	if kind == "fiend":
		_fiend_attack(delta)
		return
	if state_time < float(ATTACKS[attack_clip]) - 0.1:
		_face_player(delta, 8.0)
	if not struck and state_time >= float(ATTACKS[attack_clip]):
		struck = true
		if player != null and not bool(player.get("dead")):
			var to := player.global_position - global_position
			to.y = 0.0
			var fwd := Vector3(sin(yaw), 0, cos(yaw))
			if to.length() < HIT_RANGE and fwd.dot(to.normalized()) > 0.3:
				player.call("take_damage", damage, global_position)
	if state_time >= attack_len * 0.92:
		recover_time = randf_range(0.35, 0.9)
		_set_state(RECOVER)


# Crowd spacing on a grid: the floor is cut into 1 m cells, rebuilt once per physics frame.
# Each demon only looks at its own cell and the eight around it instead of every other demon.
const CELL := 1.0
static var grid := {}
static var grid_frame := -1


static func _cell_of(p: Vector3) -> Vector2i:
	return Vector2i(floori(p.x / CELL), floori(p.z / CELL))


func _build_grid() -> void:
	grid.clear()
	grid_frame = Engine.get_physics_frames()
	for m in get_tree().get_nodes_in_group("mobs"):
		var n := m as Node3D
		var c := _cell_of(n.position)
		if grid.has(c):
			(grid[c] as Array).append(n)
		else:
			grid[c] = [n]


func _separate() -> void:
	# Keep demons from stacking on each other.
	if grid_frame != Engine.get_physics_frames():
		_build_grid()
	var c := _cell_of(position)
	for dx in range(-1, 2):
		for dz in range(-1, 2):
			var bucket = grid.get(Vector2i(c.x + dx, c.y + dz))
			if bucket == null:
				continue
			for other in bucket:
				if other == self or not is_instance_valid(other):
					continue
				var o := other as Node3D
				var d := position - o.position
				d.y = 0.0
				var l := d.length()
				if l < 0.85 and l > 0.001:
					position += d / l * (0.85 - l) * 0.5



# ---------- variants ----------

func _apply_variant_look() -> void:
	var v: Array = VARIANTS[variant]
	match variant:
		"armor":
			model.scale *= 1.15
		"pack":
			model.scale *= 0.62
		"summoner":
			model.scale *= 1.05
	_tint_tree(model, v[1], v[2])


func _tint_tree(n: Node, skin: Color, glow: Color) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		if mi.mesh != null:
			for i in range(mi.mesh.get_surface_count()):
				var src := mi.get_active_material(i) as BaseMaterial3D
				if src == null:
					continue
				var m := src.duplicate() as BaseMaterial3D
				m.albedo_color = Color(src.albedo_color.r * skin.r, src.albedo_color.g * skin.g, src.albedo_color.b * skin.b, src.albedo_color.a)
				if variant == "armor":
					m.metallic = 0.85
					m.roughness = 0.35
				elif glow != Color(0, 0, 0):
					m.emission_enabled = true
					m.emission = glow
					m.emission_energy_multiplier = 0.45
				mi.set_surface_override_material(i, m)
	for c in n.get_children():
		_tint_tree(c, skin, glow)


func _variant_tick(delta: float) -> void:
	blink_cd -= delta
	match variant:
		"toxic":
			puddle_t -= delta
			if puddle_t <= 0.0 and state == CHASE:
				puddle_t = 1.3
				_drop_puddle(0.85, 4.5)
		"summoner":
			raise_t -= delta
			if raise_t <= 0.0 and raises_left > 0 and state == CHASE:
				raise_t = 9.0
				raises_left -= 1
				_puff(global_position + Vector3(sin(yaw), 0, cos(yaw)) * 1.5, Color(0.4, 1.0, 0.3), 1.6)
				raise.emit(global_position + Vector3(sin(yaw), 0, cos(yaw)) * 1.5)


func _blink() -> void:
	# vanish in a violet puff and step out 7-9 m away from the hero
	blink_cd = 5.0
	_puff(global_position + Vector3(0, 1.0, 0), Color(0.75, 0.25, 1.0), 1.2)
	var best := position
	for i in range(8):
		var ang := randf() * TAU
		var p := player.global_position + Vector3(cos(ang), 0, sin(ang)) * randf_range(7.0, 9.0)
		var flat := Vector2(p.x, p.z)
		if flat.length() < ARENA_RADIUS - 1.0:
			best = Vector3(p.x, position.y, p.z)
			break
	position = best
	_puff(global_position + Vector3(0, 1.0, 0), Color(0.75, 0.25, 1.0), 1.2)
	cast_cooldown = minf(cast_cooldown, 0.6)


func _drop_puddle(r: float, life: float) -> void:
	var p := Puddle.new()
	p.radius = r
	p.life = life
	p.dps = damage * 0.6
	p.player = player
	var parent := get_parent() as Node3D
	var at := Vector3(global_position.x, 0.0, global_position.z)
	p.position = parent.to_local(at) if parent != null else at
	get_parent().add_child(p)


func _arm_fuse() -> void:
	# a red circle on the floor, then the body bursts
	fuse = 0.9
	fuse_ring = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(5.4, 5.4)
	fuse_ring.mesh = pm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = load("res://assets/tex/glow.png") as Texture2D
	m.albedo_color = Color(1.0, 0.2, 0.05, 0.3)
	fuse_ring.material_override = m
	fuse_mat = m
	fuse_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(fuse_ring)
	fuse_ring.position = Vector3(0, 0.05, 0)


func _explode() -> void:
	fuse = -1.0
	if fuse_ring != null:
		fuse_ring.queue_free()
		fuse_ring = null
	model.visible = false
	_puff(global_position + Vector3(0, 0.6, 0), Color(1.0, 0.45, 0.1), 2.6)
	var r := 2.6
	if player != null and not bool(player.get("dead")):
		if Vector2(player.global_position.x - global_position.x, player.global_position.z - global_position.z).length() < r:
			player.call("take_damage", damage * 1.8, global_position)
	# the blast hurts the other demons too: lead it into the crowd
	for o in get_tree().get_nodes_in_group("mobs"):
		var n := o as Node3D
		if n == self or n == null:
			continue
		if n.global_position.distance_to(global_position) < r:
			n.call("take_damage", max_hp * 0.9, global_position)


func _sparks() -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = 10
	p.lifetime = 0.35
	p.explosiveness = 1.0
	p.spread = 60.0
	p.direction = Vector3(sin(yaw), 0.6, cos(yaw))
	p.initial_velocity_min = 2.5
	p.initial_velocity_max = 4.5
	p.gravity = Vector3(0, -9.0, 0)
	var q := QuadMesh.new()
	q.size = Vector2(0.06, 0.06)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_color = Color(1.0, 0.85, 0.4)
	q.material = m
	p.mesh = q
	add_child(p)
	p.position = Vector3(sin(yaw) * 0.5, 0.9, cos(yaw) * 0.5)
	get_tree().create_timer(0.8).timeout.connect(p.queue_free)


func _puff(at: Vector3, col: Color, size: float) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.emitting = true
	p.amount = 22
	p.lifetime = 0.6
	p.explosiveness = 0.95
	p.spread = 180.0
	p.initial_velocity_min = 1.0 * size
	p.initial_velocity_max = 2.2 * size
	p.gravity = Vector3(0, 1.0, 0)
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.2
	var g := Gradient.new()
	g.set_color(0, Color(col.r, col.g, col.b, 0.9))
	g.set_color(1, Color(col.r * 0.4, col.g * 0.4, col.b * 0.4, 0.0))
	p.color_ramp = g
	var q := QuadMesh.new()
	q.size = Vector2(0.35, 0.35) * size
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = load("res://assets/tex/glow.png") as Texture2D
	q.material = m
	p.mesh = q
	var parent := get_parent()
	parent.add_child(p)
	p.global_position = at
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)
