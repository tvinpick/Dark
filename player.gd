extends CharacterBody3D

const Items := preload("res://items.gd")

signal died
signal revived
signal damaged
signal loot_picked(kind: String, amount: int, rarity: int)

const HERO := preload("res://assets/hero.glb")
const ClothSim := preload("res://cloth_sim.gd")
const ACCELERATION := 7.0
const BRAKING := 9.0
const TURN_RATE := 7.0
const WALK_SPEED := 1.35
const RUN_SPEED := 3.6
# Ground speed each source clip covers at speed_scale 1.0 (measured from the clips).
const WALK_NATURAL := 1.36
const RUN_NATURAL := 3.75
const SWORD_DROP_TIME := 2.45
const LABELS := ["idle", "walk", "run", "slash1", "slash2", "slash3", "slash4", "slash5", "heavy", "heavy2", "heavy3",
		"drink", "death", "block", "slash1_walk", "slash1_run", "slash2_walk", "slash2_run", "slash3_walk", "slash3_run",
		"slash4_walk", "slash4_run", "hit", "roll", "hit_chest", "hit_head", "hit_shoulder_l", "hit_shoulder_r",
		"hit_stomach", "death2", "celebrate", "bow_shot", "bow_heavy"]
# Attacks while moving end a little early and hand the legs straight back to walk/run.
const MOVING_ATTACK_END := 0.8
const ARENA_RADIUS := 13.4
# Strike moment (seconds into the clip), reach, half-angle cosine and damage of each attack.
const STRIKES := {
	"slash1": [0.57, 2.1, 0.25, 15.0],
	"slash2": [0.80, 2.1, 0.25, 15.0],
	"slash3": [0.40, 2.1, 0.25, 18.0],
	"slash4": [0.62, 2.4, 0.0, 16.0],     # low wide sweep
	"slash5": [0.50, 1.8, 0.4, 12.0],     # kick
	"heavy": [0.75, 2.7, -0.15, 34.0],    # lunge
	"heavy2": [1.30, 2.8, -0.1, 38.0],    # jumping overhead chop
	"heavy3": [1.35, 2.9, -0.3, 42.0],    # long leap onto the target
}
var heavy_index := 0
# Bow: release moment (seconds into the clip), arrow speed and range of the search for a target.
const BOW_RELEASE := {"bow_shot": 0.39, "bow_heavy": 0.83}
const ARROW_SPEED := 24.0
const BOW_RANGE := 12.0
const ARROW := preload("res://arrow.gd")
var bow_on := false
var bow_glow := Color(0, 0, 0, 0)
var bow_node: Node3D
var bow_string: Array = []    # two string halves
var bow_nocked: MeshInstance3D
var bone_lh := -1
var bone_lh2 := -1
var bone_rh := -1
const DASH_TIME := 0.34       # the roll: a dive and a tumble
const ROLL_SPEED := 2.4        # the roll clip played fast enough to fit the dash
const DASH_SPEED := 12.3      # ~4 m dash (same distance as before, now as a roll)
const DASH_COOLDOWN := 3.0
var dash_t := 0.0
var dash_cd := 0.0
var dash_dir := Vector2.ZERO
var dash_fx: CPUParticles3D

var locomotion := "idle"
var movement_speed := 0.0
var touch_move := Vector2.ZERO
var model: Node3D
var animator: AnimationPlayer
var skeleton: Skeleton3D
var cloth: Node
var sword: Node3D
var potion: Node3D
var shield: Node3D
var sword_rest := Transform3D.IDENTITY
var sword_dropped := false
var sword_from := Transform3D.IDENTITY
var sword_to := Transform3D.IDENTITY
var sword_fall := 1.0
var steering_speed := 0.0
var clips := {}
var playing: StringName = &""
var action := ""
var action_elapsed := 0.0
var action_duration := 0.0
var queued_attack := false
var combo_index := 0
var combo_timeout := 0.0
var potion_used := false
var hp := 100.0
var max_hp := 100.0
# Stats from gear and attributes (progress.gd), pushed in by main.gd.
var stats := {"weapon": 15.0, "dmg_mult": 1.0, "crit": 5.0, "critdmg": 50.0, "max_hp": 100.0, "armor": 0.0,
		"dodge": 0.0, "regen": 0.0, "leech": 0.0, "magres": 0.0}
var armor_scale := 60.0   # grows with the wave so armour keeps its worth
# Walkable circle: the arena, or the camp.
var area_center := Vector3.ZERO
var area_radius := ARENA_RADIUS
var potions := 5
var dead := false
var struck := false
var immortal := false
var gold := 0
var items := [0, 0, 0, 0]   # bag contents by rarity: common, magic, rare, legendary
var auto_fight := false
var auto_move := false
var auto_think := 0.0
@onready var visual: Node3D = $Visual


func _ready() -> void:
	model = HERO.instantiate() as Node3D
	visual.add_child(model)
	animator = _find_animator(model)
	skeleton = _find_skeleton(model)
	sword = model.find_child("Sword", true, false) as Node3D
	potion = model.find_child("Potion", true, false) as Node3D
	shield = model.find_child("Shield", true, false) as Node3D
	if shield == null:
		push_warning("Hero: shield node not found.")
	if sword != null:
		sword_rest = sword.transform
	else:
		push_warning("Hero: sword node not found.")
	if potion != null:
		potion.visible = false
	if animator != null:
		animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_PHYSICS
		for label in LABELS:
			var clip_name := _find_animation(label)
			if clip_name != &"":
				clips[label] = clip_name
				var clip := animator.get_animation(clip_name)
				clip.loop_mode = Animation.LOOP_LINEAR if label in ["idle", "walk", "run"] else Animation.LOOP_NONE
		_setup_root_motion()
		_play("idle", 0.0)
	else:
		push_warning("Hero has no AnimationPlayer.")
	cloth = ClothSim.new()
	cloth.name = "Cloth"
	add_child(cloth)
	cloth.call("setup", skeleton)
	cloth.set("shield", shield)


func _process(delta: float) -> void:
	# Cloth runs every rendered frame, after the physics step moved the body.
	if cloth != null:
		cloth.call("tick", delta)
	_update_bow()


func cloth_status() -> String:
	return String(cloth.get("status")) if cloth != null else "плащ: нет"


func _setup_root_motion() -> void:
	# The "Root" bone carries the forward lunge of the heavy attack only.
	if not clips.has("heavy"):
		return
	var clip := animator.get_animation(clips["heavy"])
	for i in range(clip.get_track_count()):
		var path := clip.track_get_path(i)
		if path.get_subname_count() > 0 and String(path.get_subname(path.get_subname_count() - 1)) == "Root":
			animator.root_motion_track = path
			return
	push_warning("Hero: Root track not found, heavy attack stays in place.")


func _physics_process(delta: float) -> void:
	var key := Vector2(float(Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)) - float(Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)), float(Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)) - float(Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)))
	var move := (touch_move + key).limit_length(1.0)
	if auto_move and move.length() < 0.1:
		move = _auto_move_vector()
	if tap_mode and move.length() < 0.1:
		move = _tap_vector()
	if move.length() > 0.1:
		_stop_celebrate()
	if auto_fight:
		_auto_fight(delta)
	if not dead and hp < max_hp and float(stats["regen"]) > 0.0:
		hp = minf(max_hp, hp + float(stats["regen"]) * delta)
	if dead:
		move = Vector2.ZERO
	if not is_on_floor():
		velocity.y -= 18.0 * delta
	else:
		velocity.y = -0.1
	var amount := move.length()
	var speed_target := 0.0
	if amount > 0.06:
		var strength := clampf((amount - 0.06) / 0.94, 0.0, 1.0)
		# Inner 70 % of the stick walks, the outer ring runs.
		speed_target = lerpf(0.7, WALK_SPEED, strength / 0.7) if strength <= 0.7 else lerpf(WALK_SPEED, RUN_SPEED, clampf((strength - 0.75) / 0.25, 0.0, 1.0))
	if action == "drink" and amount > 0.15:
		cancel_drink()
	var moving_attack := _is_moving_attack()
	if moving_attack and amount <= 0.06:
		# Stick released mid-swing: finish the same swing standing still.
		_to_standing_attack()
		moving_attack = false
	if moving_attack:
		# Legs keep their walk/run rhythm, so keep the matching ground speed.
		speed_target = RUN_NATURAL if action.ends_with("_run") else WALK_NATURAL
	elif not action.is_empty():
		speed_target = 0.0
	if (action.is_empty() or moving_attack) and amount > 0.06:
		var target_yaw := atan2(move.x, move.y)
		var error := wrapf(target_yaw - visual.rotation.y, -PI, PI)
		var yaw_step := clampf(error * (1.0 - exp(-9.0 * delta)), -TURN_RATE * delta, TURN_RATE * delta)
		visual.rotation.y += yaw_step
		var alignment := maxf(0.0, cos(error))
		if not moving_attack:
			speed_target *= lerpf(0.15, 1.0, alignment * alignment)
	var current := Vector2(velocity.x, velocity.z).length()
	var rate := ACCELERATION if speed_target > current else BRAKING
	if not action.is_empty() and not moving_attack:
		rate = 12.0
	steering_speed = move_toward(current, speed_target, rate * delta)
	if speed_target < 0.001 and steering_speed < 0.02:
		steering_speed = 0.0
	var forward := Vector2(sin(visual.rotation.y), cos(visual.rotation.y))
	velocity.x = forward.x * steering_speed
	velocity.z = forward.y * steering_speed
	if action == "block" and amount > 0.06 and float(stats.get("blockmove", 0.0)) > 0.0:
		# step while holding the shield up, still facing the enemy
		var bm := 2.6 * float(stats["blockmove"]) / 100.0
		velocity.x = move.normalized().x * bm
		velocity.z = move.normalized().y * bm
	dash_cd = maxf(0.0, dash_cd - delta)
	_skill_process(delta)
	if dash_t > 0.0:
		dash_t -= delta
		if aspects.has("fire_trail"):
			if trail_last == Vector3.INF or global_position.distance_to(trail_last) > 0.9:
				trail_last = global_position
				_trail_add(global_position)
			for o: Node3D in _area(global_position, 1.4):
				if not dash_burned.has(o.get_instance_id()):
					dash_burned[o.get_instance_id()] = true
					hit_mob(o, float(aspects["fire_trail"]) / 100.0)
		velocity.x = dash_dir.x * DASH_SPEED
		velocity.z = dash_dir.y * DASH_SPEED
		visual.rotation.y = atan2(dash_dir.x, dash_dir.y)
		if dash_t <= 0.0:
			steering_speed = RUN_SPEED if move.length() > 0.5 else 0.0
			velocity.x = sin(visual.rotation.y) * steering_speed
			velocity.z = cos(visual.rotation.y) * steering_speed
			if dash_fx != null:
				dash_fx.emitting = false
	elif action.begins_with("heavy") and animator != null and not animator.root_motion_track.is_empty():
		# Heavy attack: the lunge comes from the animation itself.
		var lunge := visual.global_transform.basis.orthonormalized() * animator.get_root_motion_position()
		velocity.x = lunge.x / maxf(delta, 0.001)
		velocity.z = lunge.z / maxf(delta, 0.001)
	if slow_t > 0.0:
		slow_t -= delta
		velocity.x *= 0.55
		velocity.z *= 0.55
	var before := global_position
	move_and_slide()
	if knock_v.length() > 0.05:
		# the shove moves the body directly; it must never leak into the running speed
		global_position += Vector3(knock_v.x, 0.0, knock_v.z) * delta
		knock_v = knock_v.move_toward(Vector3.ZERO, 30.0 * delta)
	var flat := Vector2(position.x - area_center.x, position.z - area_center.z)
	if flat.length() > area_radius:
		flat = flat.normalized() * area_radius
		position.x = area_center.x + flat.x
		position.z = area_center.z + flat.y
	if position.y < -3.0:
		position = Vector3(0, 0.2, 0)
		velocity = Vector3.ZERO
		steering_speed = 0.0
		before = global_position
		reset_physics_interpolation()
		if cloth != null:
			cloth.call("request_reset")
	var displacement := global_position - before
	var actual := Vector2(displacement.x, displacement.z).length() / maxf(delta, 0.001)
	if actual < 0.001 and steering_speed > 0.05:
		velocity.x = 0.0
		velocity.z = 0.0
	movement_speed = actual
	if cloth != null:
		cloth.set("speed", actual)
	_update_animation(delta, actual)
	_update_sword(delta)


func add_loot(kind: String, amount: int, rarity: int) -> void:
	if kind == "gold":
		gold += amount
	else:
		items[clampi(rarity, 0, 3)] += 1
	loot_picked.emit(kind, amount, rarity)


func _nearest_mob() -> Node3D:
	var best: Node3D = null
	var best_d := INF
	for m in get_tree().get_nodes_in_group("mobs"):
		var n := m as Node3D
		if not bool(n.get("inside")):
			continue   # demons still in a tunnel can't be reached; wait for them in the arena
		var d := n.global_position.distance_squared_to(global_position)
		if d < best_d:
			best_d = d
			best = n
	return best


func _enemy_near(reach: float) -> bool:
	for m in get_tree().get_nodes_in_group("mobs"):
		var n := m as Node3D
		if n.global_position.distance_to(global_position) < reach:
			return true
	return false


func _auto_move_vector() -> Vector2:
	# Auto-move: run to the nearest demon and stop in sword reach; drift to the centre when empty.
	if action == "drink":
		return Vector2.ZERO
	var target := _nearest_mob()
	if target == null:
		return Vector2.ZERO   # nobody to fight (camp, between waves): stand still
	var goal := target.global_position
	var to := goal - global_position
	to.y = 0.0
	var stop := 7.0 if bow_on else 1.5
	if to.length() < stop:
		return Vector2.ZERO
	var d := to.normalized()
	return Vector2(d.x, d.z) * (1.0 if to.length() > 4.0 else 0.6)


func _auto_fight(delta: float) -> void:
	auto_think -= delta
	if dead or auto_think > 0.0:
		return
	auto_think = 0.12
	var target := _nearest_mob()
	var d := INF if target == null else target.global_position.distance_to(global_position)
	if hp < max_hp * 0.35 and potions > 0 and action.is_empty() and d > 4.0:
		drink()
		return
	if d < (BOW_RANGE - 1.0 if bow_on else 2.2):
		if action.is_empty() and randf() < 0.18:
			heavy_attack()
		else:
			attack()


func dash() -> void:
	# Quick dodge in the stick direction (or straight ahead); no damage taken while dashing.
	if dead or dash_cd > 0.0 or dash_t > 0.0:
		return
	cancel_drink()
	if not action.is_empty():
		action = ""
		playing = &""
		queued_attack = false
		if potion != null:
			potion.visible = false
		if shield != null:
			shield.visible = true
	var d := touch_move
	if d.length() < 0.1:
		d = Vector2(sin(visual.rotation.y), cos(visual.rotation.y))
	dash_dir = d.normalized()
	dash_burned.clear()
	trail_last = Vector3.INF
	skill_kind = ""
	dash_t = DASH_TIME
	dash_cd_max = DASH_COOLDOWN * (1.0 - float(stats.get("dashcd", 0.0)) / 100.0)
	since_dash = -DASH_TIME
	wander_ok = true
	dash_cd = dash_cd_max
	if clips.has("roll"):
		visual.rotation.y = atan2(dash_dir.x, dash_dir.y)
		_start_action("roll")
		action_speed = ROLL_SPEED
		animator.speed_scale = ROLL_SPEED
		action_duration = 1.1   # stop on the knee as he comes up: control returns quickly
	else:
		_play("run", 0.05)
	if dash_fx == null:
		dash_fx = CPUParticles3D.new()
		dash_fx.amount = 30
		dash_fx.lifetime = 0.35
		dash_fx.local_coords = false
		dash_fx.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
		dash_fx.emission_sphere_radius = 0.3
		dash_fx.gravity = Vector3(0, 0.6, 0)
		dash_fx.initial_velocity_max = 0.3
		dash_fx.scale_amount_min = 0.6
		dash_fx.scale_amount_max = 1.2
		var g := Gradient.new()
		g.set_color(0, Color(0.9, 0.35, 0.15, 0.7))
		g.set_color(1, Color(0.2, 0.05, 0.05, 0.0))
		dash_fx.color_ramp = g
		var q := QuadMesh.new()
		q.size = Vector2(0.35, 0.35)
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		m.vertex_color_use_as_albedo = true
		q.material = m
		dash_fx.mesh = q
		dash_fx.position = Vector3(0, 0.9, 0)
		add_child(dash_fx)
	dash_fx.emitting = true


func cancel_drink() -> void:
	# Moving or attacking interrupts the potion at once; it is only used up after the swallow.
	if action != "drink":
		return
	action = ""
	playing = &""
	if potion != null:
		potion.visible = false
	if shield != null:
		shield.visible = true


func attack() -> void:
	if dead:
		return
	cancel_drink()
	_stop_celebrate()
	if not action.is_empty():
		# Only a tap in the second half of a swing chains the next one, so button mashing
		# does not stack up a long string of swings.
		if (action.begins_with("slash") or action == "bow_shot") and action_elapsed / maxf(action_duration, 0.01) > 0.45:
			queued_attack = true
		return
	if bow_on:
		_aim_bow()
		_start_action("bow_shot")
		return
	if combo_timeout <= 0.0:
		combo_index = 0
	_aim_at_nearest(3.2)
	# Five-hit combo standing; the kick is skipped on the move (its legs can't follow a walk).
	var moving_now := movement_speed > 0.3
	var attacks := ["slash1", "slash2", "slash3", "slash4"] if moving_now else ["slash1", "slash2", "slash3", "slash4", "slash5"]
	combo_index = combo_index % attacks.size()
	var next_attack: String = attacks[combo_index]
	combo_index = (combo_index + 1) % attacks.size()
	finisher_swing = combo_index == 0   # the last blow of the series
	# Pick the version that matches what the legs are doing right now.
	if movement_speed > 2.0 and clips.has(next_attack + "_run"):
		next_attack += "_run"
	elif movement_speed > 0.3 and clips.has(next_attack + "_walk"):
		next_attack += "_walk"
	_start_action(next_attack)


func block() -> void:
	cancel_drink()
	if (action.is_empty() or action.begins_with("hit") or action == "celebrate") and not dead:
		combo_index = 0
		_aim_at_nearest(5.0)
		_start_action("block")
		action_duration += 0.55   # hold the guard a moment after the clip


func _aim_at_nearest(reach: float) -> void:
	# Soft aim: turn toward the closest demon in reach so taps on a phone land.
	var best: Node3D = null
	var best_d := reach
	for m in get_tree().get_nodes_in_group("mobs"):
		var n := m as Node3D
		var d := n.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = n
	if best != null:
		var to := best.global_position - global_position
		visual.rotation.y = atan2(to.x, to.z)


func apply_stats(s: Dictionary) -> void:
	var old_max := max_hp
	stats = s
	bow_on = String(s.get("wkind", "")) == "bow"
	max_hp = float(s["max_hp"])
	if not dead:
		hp = clampf(hp + maxf(0.0, max_hp - old_max), 1.0, max_hp)


func heal_full() -> void:
	if not dead:
		hp = max_hp


var last_block := ""   # how the last blow was met: "perfect", "block", "dodge", "hit"
var slow_t := 0.0      # ice: movement slowed
var knock_v := Vector3.ZERO   # a shove from a boss blow, fades out


func knock(from: Vector3, force: float) -> void:
	if dead or dash_t > 0.0:
		return
	var away := global_position - from
	away.y = 0.0
	if away.length() < 0.01:
		away = -visual.global_transform.basis.z
	knock_v = away.normalized() * minf(force, 11.0)   # at most ~2 m of slide


func slow(seconds: float) -> void:
	slow_t = maxf(slow_t, seconds)


func take_dot(amount: float) -> void:
	# poison on the floor: no block, no dodge, armour does not help
	if dead or immortal:
		return
	hp = maxf(0.0, hp - amount)
	damaged.emit()
	if hp <= 0.0:
		die()


func take_damage(amount: float, from: Vector3, magic := false) -> void:
	last_block = "dodge"
	if dead or dash_t > 0.0:
		return
	if randf() * 100.0 < float(stats["dodge"]):
		return   # dodged
	if magic:
		amount *= 1.0 - float(stats["magres"]) / 100.0
	else:
		amount *= armor_scale / (armor_scale + float(stats["armor"]))
	var to := from - global_position
	to.y = 0.0
	var fwd := visual.global_transform.basis.z
	fwd.y = 0.0
	var attacker: Node3D = null
	if not magic and to.length() < 3.5:
		for m in get_tree().get_nodes_in_group("mobs"):
			var o := m as Node3D
			if o.global_position.distance_to(from) < 0.6:
				attacker = o
				break
	var blocked := action == "block" and to.length() > 0.01 and fwd.normalized().dot(to.normalized()) > 0.2
	# a perfect block: the hit lands right as the shield comes up
	var perfect := blocked and action_elapsed <= 0.45 * (1.0 + float(stats.get("blockwin", 0.0)) / 100.0)
	last_block = "perfect" if perfect else ("block" if blocked else "hit")
	if blocked:
		amount *= 0.15
		_rune_gain("guard", 50.0 if perfect else 25.0)
	if perfect:
		_perfect_fx()
		if float(stats.get("barrier", 0.0)) > 0.0:
			barrier = max_hp * float(stats["barrier"]) / 100.0
			barrier_t = 4.0
		if aspects.has("void_mirror") and magic:
			var src := _nearest_caster()
			if src != null:
				_beam(global_position + Vector3(0, 1.2, 0), src.global_position + Vector3(0, 1.2, 0), Color(0.7, 0.3, 1.0))
				hit_mob(src, float(aspects["void_mirror"]) / 100.0)
		if aspects.has("frost_block") and attacker != null:
			attacker.call("freeze", float(aspects["frost_block"]) * (1.0 + float(stats.get("freezedur", 0.0)) / 100.0))
		counter_t = 2.0
		block_count += 1
		if uniques.has("last_word"):
			var target := attacker
			if target == null:
				target = _nearest_caster()   # a blocked orb marks the boss that threw it (or the nearest caster)
			if target != null:
				target.set("marked", float(uniques["last_word"]))
	if aspects.has("thorns") and attacker != null:
		var tr := power(float(aspects["thorns"]) / 100.0)
		attacker.call("take_damage", float(tr[0]), global_position)
	if barrier > 0.0:
		var soak := minf(barrier, amount)
		barrier -= soak
		amount -= soak
	if not immortal:
		hp = maxf(0.0, hp - amount)
	damaged.emit()
	if hp <= 0.0:
		die()
		return
	# A heavy wind-up can be broken: always by a boss, by others if the hit is big enough
	if action.begins_with("heavy") and skill_kind.is_empty() and not blocked:
		var from_boss := attacker != null and bool(attacker.get("is_boss"))
		if from_boss or (amount > max_hp * 0.08 and randf() * 100.0 >= float(stats.get("interrupt", 0.0))):
			playing = &""
			_start_action(_hit_clip(from))
			action_duration = minf(action_duration, 0.55)
			return
	# Flinch only while standing still; a moving or attacking hero is never stopped by a hit.
	if action.is_empty() and movement_speed < 0.15 and touch_move.length() < 0.1:
		playing = &""
		_start_action(_hit_clip(from))
		action_duration = minf(action_duration, 0.55)


var barrier := 0.0
var barrier_t := 0.0


func _nearest_caster() -> Node3D:
	var target: Node3D = null
	var best := 1e9
	for m in get_tree().get_nodes_in_group("mobs"):
		var o := m as Node3D
		var dd := o.global_position.distance_to(global_position) - (100.0 if bool(o.get("is_boss")) else 0.0)
		if String(o.get("kind")) == "caster" and dd < best:
			best = dd
			target = o
	return target


func _perfect_fx() -> void:
	_ring_fx(global_position, 1.4, Color(1.0, 0.95, 0.7))


func _strike() -> void:
	if action.begins_with("bow"):
		if not struck and action_elapsed >= float(BOW_RELEASE.get(action, 0.4)):
			struck = true
			_bow_release(action == "bow_heavy")
		return
	var base := action.get_slice("_", 0)
	if not STRIKES.has(base) or struck:
		return
	var s: Array = STRIKES[base]
	if action_elapsed < float(s[0]):
		return
	struck = true
	var fwd := visual.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var targets := []
	for m in get_tree().get_nodes_in_group("mobs"):
		var n := m as Node3D
		var to := n.global_position - global_position
		to.y = 0.0
		var d := to.length()
		var reach := float(s[1]) * (1.0 + float(stats.get("reach", 0.0)) / 100.0)
		var cone := maxf(-0.9, float(s[2]) - float(stats.get("sweep", 0.0)) / 100.0 * 0.9)
		if d < reach and (d < 0.5 or fwd.dot(to / d) > cone):
			targets.append(n)
	if finisher_swing and base.begins_with("slash") and aspects.has("ash_grip") and not targets.is_empty():
		# «Хватка пепла»: the last blow drags nearby demons to the target
		_pull(targets[0], float(aspects["ash_grip"]), Color(0.6, 0.55, 0.5))
	if base.begins_with("slash") and not targets.is_empty() and _rune_use("pull"):
		_pull(targets[0], 5.0, Items.RUNE_COLOR)
	if targets.size() >= 3:
		_rune_gain("harvest", 34.0)
	var verdict := base.begins_with("heavy") and not targets.is_empty() and _rune_use("verdict")
	for n: Node3D in targets:
		if is_instance_valid(n):
			# armoured demons turn ordinary slashes aside with their front
			n.set_meta("light_hit", base.begins_with("slash"))
		if true:
			# attack power relative to a basic slash, times the weapon and gear
			var mult := float(s[3]) / 15.0
			if base.begins_with("heavy"):
				mult *= 1.0 + float(stats.get("heavydmg", 0.0)) / 100.0
			if verdict and n == targets[0]:
				mult *= 2.5
				_ring_fx(n.global_position, 1.8, Items.RUNE_COLOR)
			if targets.size() == 1:
				mult *= 1.0 + float(stats.get("single", 0.0)) / 100.0
			if finisher_swing and base.begins_with("slash"):
				mult *= 1.0 + float(stats.get("finisher", 0.0)) / 100.0
			if base.begins_with("heavy") and is_instance_valid(n) and float(n.get("marked")) > 0.0:
				# «Последний довод»: the mark breaks the guard
				n.set("marked", 0.0)
				_ring_fx(n.global_position, 1.6, Color(1.0, 0.85, 0.3))
				hit_mob(n, mult * 2.0, true)
			elif base.begins_with("heavy") and aspects.has("shatter") and is_instance_valid(n) and float(n.get("frozen")) > 0.0:
				_shatter(n, mult)
			else:
				var dealt := hit_mob(n, mult, true)
				if base.begins_with("slash") and float(stats.get("bleed", 0.0)) > 0.0 and is_instance_valid(n) and n.is_in_group("mobs"):
					n.call("add_bleed", dealt * float(stats["bleed"]) / 100.0 / 3.0, 3.0)
			if base.begins_with("heavy") and is_instance_valid(n) and n.is_in_group("mobs"):
				n.call("add_poise", 22.0 * (1.0 + float(stats.get("stagger", 0.0)) / 100.0) * (1.5 if counter_t > 0.0 else 1.0))


func _pull(target: Node3D, radius: float, col: Color) -> void:
	var c: Vector3 = target.global_position
	for o: Node3D in _area(c, radius):
		if o == target or bool(o.get("is_boss")):
			continue
		var off := o.global_position - c
		off.y = 0.0
		var to_pos := c + off.normalized() * 1.1
		var tw := o.create_tween()
		tw.tween_property(o, "global_position", Vector3(to_pos.x, o.global_position.y, to_pos.z), 0.25)
	_ring_fx(c, radius, col)


# ---------- runes: a condition fills the charge, the effect spends it ----------
var rune_c := ""
var rune_e := ""
var rune_charge := 0.0
var rune_serial := -1     # one action fills the charge only once
var action_serial := 0
var since_dash := 9.0
var wander_ok := false
var echo_wait := false
var skill_scale := 1.0


func _rune_gain(cond: String, amount: float) -> void:
	if rune_c != cond or rune_charge >= 100.0 or rune_serial == action_serial:
		return
	rune_serial = action_serial
	rune_charge = minf(100.0, rune_charge + amount)
	if rune_charge >= 100.0:
		_ring_fx(global_position, 1.2, Items.RUNE_COLOR)


func _rune_use(fx: String) -> bool:
	if rune_e != fx or rune_charge < 100.0:
		return false
	rune_charge = 0.0
	return true


# ---------- damage, aspects, skills ----------

var aspects := {}
var uniques := {}          # unique id -> rolled strength
var counter_t := 0.0
var block_count := 0     # perfect blocks this fight (trophy hall challenge)
var action_speed := 1.0
var finisher_swing := false
var dash_cd_max := 3.0
var rage_stacks := 0
var rage_t := 0.0
var skill_id := "whirl"
var skill_cd := 0.0
var skill_kind := ""      # running skill
var skill_t := 0.0
var skill_done := false
var whirl_tick := 0.0
var dash_burned := {}


func power(mult: float) -> Array:
	# [damage, crit] for an attack of `mult` x weapon damage
	var dmg := mult * float(stats["weapon"]) * float(stats["dmg_mult"]) * float(stats.get("wdmg", 1.0)) * (1.0 + float(aspects.get("rage", 4.0)) / 100.0 * float(rage_stacks))
	var crit := randf() * 100.0 < float(stats["crit"])
	if crit:
		dmg *= 1.0 + float(stats["critdmg"]) / 100.0
	return [dmg, crit]


func hit_mob(n: Node3D, mult: float, primary := false) -> float:
	if not is_instance_valid(n) or not n.is_in_group("mobs"):
		return 0.0
	if float(n.get("frozen")) > 0.0:
		mult *= 1.0 + float(stats.get("frozendmg", 0.0)) / 100.0
	var r := power(mult)
	var dmg: float = r[0]
	n.call("take_damage", dmg, global_position)
	if primary and wander_ok and since_dash < 1.0:
		wander_ok = false
		_rune_gain("wanderer", 34.0)
	_damage_number(n.global_position + Vector3(0, 2.0, 0), dmg, bool(r[1]))
	if float(stats["leech"]) > 0.0 and primary:
		hp = minf(max_hp, hp + float(stats["leech"]))
	if not n.is_in_group("mobs"):
		_on_kill(n.global_position)
	elif primary and aspects.has("chain") and randf() * 100.0 < float(aspects["chain"]):
		var from := n.global_position + Vector3(0, 1.0, 0)
		var hits := 0
		for m in get_tree().get_nodes_in_group("mobs"):
			var o := m as Node3D
			if o == n or o.global_position.distance_to(n.global_position) > 5.0:
				continue
			_beam(from, o.global_position + Vector3(0, 1.0, 0), Color(0.6, 0.8, 1.0))
			hit_mob(o, mult * 0.5)
			hits += 1
			if hits >= 3:
				break
	return dmg


func _shatter(n: Node3D, mult: float) -> void:
	# «Вечный Лёд»: a heavy blow breaks the ice — double damage and shards into the demons around
	var at := n.global_position
	n.set("frozen", 0.0)
	_ring_fx(at, 3.0, Color(0.55, 0.85, 1.0))
	hit_mob(n, mult * 2.0, true)
	var shard := float(aspects.get("shatter", 60.0)) / 100.0
	for o: Node3D in _area(at, 3.0):
		if o != n:
			hit_mob(o, mult * shard)


# «Огненный след» leaves burning ground; with «Пламя Бездны» the Fire Wave detonates it
var trail: Array = []          # [position, time left, marker]
var trail_last := Vector3.INF


func _trail_add(p: Vector3) -> void:
	var mi := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.55
	c.bottom_radius = 0.55
	c.height = 0.02
	c.radial_segments = 12
	mi.mesh = c
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = Color(1.0, 0.4, 0.08, 0.6)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(mi)
	mi.global_position = Vector3(p.x, 0.06, p.z)
	trail.append([Vector3(p.x, 0.0, p.z), 4.0, mi])


func _trail_process(delta: float) -> void:
	for i in range(trail.size() - 1, -1, -1):
		var t: Array = trail[i]
		t[1] = float(t[1]) - delta
		var mi := t[2] as MeshInstance3D
		if is_instance_valid(mi):
			(mi.material_override as StandardMaterial3D).albedo_color.a = clampf(float(t[1]) / 4.0, 0.0, 1.0) * 0.6
		if float(t[1]) <= 0.0:
			if is_instance_valid(mi):
				mi.queue_free()
			trail.remove_at(i)


func _trail_burst() -> void:
	var mult: float = float(uniques.get("embers", 1.2))
	var hit := {}
	for t in trail:
		var p: Vector3 = t[0]
		_ring_fx(p, 2.5, Color(1.0, 0.5, 0.1))
		for o: Node3D in _area(p, 2.5):
			hit[o.get_instance_id()] = true
			hit_mob(o, mult)
		if is_instance_valid(t[2]):
			(t[2] as Node).queue_free()
	trail.clear()
	if hit.size() >= 3 and uniques.has("grip"):
		dash_cd = maxf(0.0, dash_cd - float(uniques["grip"]))


func _on_kill(at: Vector3) -> void:
	if aspects.has("vamp"):
		hp = minf(max_hp, hp + max_hp * float(aspects["vamp"]) / 100.0)
	if aspects.has("rage"):
		rage_stacks = mini(10, rage_stacks + 1)
		rage_t = 5.0
	if aspects.has("explode"):
		_ring_fx(at, 3.0, Color(1.0, 0.35, 0.1))
		for m in get_tree().get_nodes_in_group("mobs"):
			var o := m as Node3D
			if o.global_position.distance_to(at) < 3.0:
				hit_mob(o, float(aspects["explode"]) / 100.0)


func _area(center: Vector3, radius: float) -> Array:
	var out := []
	for m in get_tree().get_nodes_in_group("mobs"):
		var o := m as Node3D
		var d := o.global_position - center
		d.y = 0.0
		if d.length() < radius:
			out.append(o)
	return out


func use_skill(echo := false) -> void:
	if dead or (skill_cd > 0.0 and not echo) or not skill_kind.is_empty() or not Items.SKILLS.has(skill_id):
		return
	cancel_drink()
	var info: Array = Items.SKILLS[skill_id]
	skill_scale = 0.5 if echo else 1.0
	if not echo:
		skill_cd = float(info[2]) * (0.7 if aspects.has("skill_power") else 1.0)
		if _rune_use("echo"):
			echo_wait = true
	skill_kind = skill_id
	skill_t = 0.0
	skill_done = false
	action = ""
	playing = &""
	_aim_at_nearest(6.0)
	match skill_id:
		"whirl":
			_start_action("slash4")
			action_duration = 1.2
		"harvest":
			_start_action("slash4")
		"firewave":
			_start_action("heavy2")
		"frostnova":
			_start_action("heavy")
		"leap":
			_start_action("heavy3")
	struck = true   # the skill deals its own damage


func _aoe() -> float:
	return 1.0 + float(stats.get("aoe", 0.0)) / 100.0


func _cdr(hits: int) -> void:
	# part of the cooldown comes back for every demon caught beyond the first
	if hits >= 3:
		_rune_gain("harvest", 34.0)
	var p := float(stats.get("cdr_multi", 0.0)) / 100.0
	if p > 0.0 and hits > 1:
		skill_cd = maxf(0.0, skill_cd * (1.0 - minf(0.5, p * float(hits - 1))))


func _skill_mult() -> float:
	return float(Items.SKILLS[skill_kind][4]) * (1.0 + float(aspects.get("skill_power", 0.0)) / 100.0) * skill_scale * (1.0 + float(stats.get("skilldmg", 0.0)) / 100.0)


func _skill_process(delta: float) -> void:
	skill_cd = maxf(0.0, skill_cd - delta)
	since_dash += delta
	if echo_wait and skill_kind.is_empty() and action.is_empty() and not dead:
		echo_wait = false
		use_skill(true)
	_trail_process(delta)
	counter_t = maxf(0.0, counter_t - delta)
	if barrier_t > 0.0:
		barrier_t -= delta
		if barrier_t <= 0.0:
			barrier = 0.0
	if rage_t > 0.0:
		rage_t -= delta
		if rage_t <= 0.0:
			rage_stacks = 0
	if skill_kind.is_empty():
		return
	if dead:
		skill_kind = ""
		return
	skill_t += delta
	match skill_kind:
		"whirl":
			visual.rotation.y += 16.0 * delta
			whirl_tick -= delta
			if whirl_tick <= 0.0:
				whirl_tick = 0.25
				for o: Node3D in _area(global_position, 2.8 * _aoe()):
					hit_mob(o, _skill_mult(), true)
			if skill_t >= 1.2:
				skill_kind = ""
				action_elapsed = action_duration
		"harvest":
			if not skill_done and skill_t >= 0.55:
				skill_done = true
				var targets := _area(global_position, 3.6 * _aoe())
				if uniques.has("last_drop"):
					# «Последняя капля»: the harvest drinks the bleeding at once
					for o: Node3D in targets:
						var left := float(o.call("consume_bleed"))
						if left > 0.0:
							o.call("take_damage", left * float(uniques["last_drop"]), global_position)
							_damage_number(o.global_position + Vector3(0, 2.4, 0), left * float(uniques["last_drop"]), true)
				_ring_fx(global_position, 3.6 * _aoe(), Color(0.8, 0.05, 0.05))
				for o: Node3D in targets:
					hit_mob(o, _skill_mult())
				_cdr(targets.size())
				hp = minf(max_hp, hp + max_hp * 0.04 * float(targets.size()))
		"firewave":
			if not skill_done and skill_t >= 1.25:
				skill_done = true
				_ring_fx(global_position, 5.5 * _aoe(), Color(1.0, 0.4, 0.05))
				var fw := _area(global_position, 5.5 * _aoe())
				for o: Node3D in fw:
					hit_mob(o, _skill_mult())
				_cdr(fw.size())
				if (aspects.has("trail_burst") or uniques.has("embers")) and not trail.is_empty():
					_trail_burst()
		"frostnova":
			if not skill_done and skill_t >= 0.7:
				skill_done = true
				_ring_fx(global_position, 5.0 * _aoe(), Color(0.5, 0.85, 1.0))
				var fn := _area(global_position, 5.0 * _aoe())
				_cdr(fn.size())
				for o: Node3D in fn:
					hit_mob(o, _skill_mult())
					if is_instance_valid(o) and o.has_method("freeze"):
						o.call("freeze", 2.5 * (1.0 + float(stats.get("freezedur", 0.0)) / 100.0))
		"leap":
			if not skill_done and skill_t >= 1.3:
				skill_done = true
				_ring_fx(global_position, 3.2 * _aoe(), Color(1.0, 0.75, 0.3))
				var lp := _area(global_position, 3.2 * _aoe())
				for o: Node3D in lp:
					hit_mob(o, _skill_mult())
				_cdr(lp.size())
	if skill_kind != "whirl" and (skill_done and action.is_empty() or skill_t > 3.0):
		skill_kind = ""


func _ring_fx(at: Vector3, radius: float, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.82
	tm.outer_radius = 1.0
	tm.rings = 24
	tm.ring_segments = 6
	mi.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	get_parent().add_child(mi)
	mi.global_position = Vector3(at.x, 0.15, at.z)
	mi.scale = Vector3(0.3, 0.6, 0.3)
	var tw := mi.create_tween()
	tw.set_parallel(true)
	tw.tween_property(mi, "scale", Vector3(radius, 1.0, radius), 0.3)
	tw.tween_property(m, "albedo_color:a", 0.0, 0.45)
	tw.chain().tween_callback(mi.queue_free)


func _beam(a: Vector3, b: Vector3, col: Color) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	var blen := a.distance_to(b)
	bm.size = Vector3(0.06, 0.06, blen)
	mi.mesh = bm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	mi.material_override = m
	get_parent().add_child(mi)
	mi.global_position = (a + b) / 2.0
	if blen > 0.01:
		mi.look_at(b, Vector3.UP if absf((b - a).normalized().y) < 0.99 else Vector3.RIGHT)
	var tw := mi.create_tween()
	tw.tween_property(m, "albedo_color:a", 0.0, 0.25)
	tw.tween_callback(mi.queue_free)


func _damage_number(pos: Vector3, dmg: float, crit: bool) -> void:
	var l := Label3D.new()
	l.text = str(int(round(dmg))) + ("!" if crit else "")
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.font_size = 64 if crit else 44
	l.outline_size = 10
	l.modulate = Color(1.0, 0.82, 0.2) if crit else Color(1, 1, 1)
	l.pixel_size = 0.006
	get_parent().add_child(l)
	l.global_position = pos + Vector3(randf_range(-0.3, 0.3), 0, 0)
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position", l.global_position + Vector3(0, 0.9, 0), 0.7)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.25)
	tw.chain().tween_callback(l.queue_free)


func _to_standing_attack() -> void:
	var base := action.get_slice("_", 0)
	if not clips.has(base):
		return
	var t := action_elapsed
	action = base
	action_duration = animator.get_animation(clips[base]).length
	animator.play(clips[base], 0.15)
	animator.seek(t, false)
	playing = clips[base]


func _is_moving_attack() -> bool:
	return action.begins_with("slash") and (action.ends_with("_walk") or action.ends_with("_run"))


func heavy_attack() -> void:
	cancel_drink()
	_stop_celebrate()
	if action.is_empty() and not dead and bow_on:
		_aim_bow()
		_start_action("bow_heavy")
		return
	if action.is_empty() and not dead:
		combo_index = 0
		# Far target: the long leap closes the gap; otherwise alternate lunge and jumping chop.
		var target := _nearest_mob()
		var dist := INF if target == null else target.global_position.distance_to(global_position)
		var pick := "heavy"
		if dist > 2.6 and dist < 4.6 and clips.has("heavy3"):
			pick = "heavy3"
		else:
			heavy_index = (heavy_index + 1) % 2
			pick = "heavy" if heavy_index == 0 or not clips.has("heavy2") else "heavy2"
		_aim_at_nearest(5.0)
		_start_action(pick)


func drink() -> void:
	if action.is_empty() and potions > 0 and not dead:
		potion_used = false
		combo_index = 0
		_start_action("drink")


func toggle_death() -> void:
	if dead:
		revive()
	else:
		die()


# ---------- tap control: go where the finger points, fight what it points at ----------
var tap_mode := false
var tap_pos := Vector3.INF
var tap_mob: Node3D


func tap_go(pos: Vector3, mob: Node3D) -> void:
	tap_mob = mob
	tap_pos = Vector3.INF if mob != null else pos
	_stop_celebrate()


func _tap_vector() -> Vector2:
	if dead:
		return Vector2.ZERO
	if tap_mob != null and (not is_instance_valid(tap_mob) or not tap_mob.is_in_group("mobs")):
		tap_mob = null
	# standing with no order: a demon that comes close is taken on by itself
	if tap_mob == null and tap_pos == Vector3.INF and action.is_empty():
		var near := _nearest_mob()
		if near != null and near.global_position.distance_to(global_position) < (BOW_RANGE - 3.0 if bow_on else 2.2):
			tap_mob = near
	if tap_mob != null:
		var to := tap_mob.global_position - global_position
		to.y = 0.0
		if to.length() > (BOW_RANGE - 1.5 if bow_on else 1.7):
			return Vector2(to.x, to.z).normalized()
		# in reach: turn to it and keep swinging (attack() chains the combo by itself)
		visual.rotation.y = lerp_angle(visual.rotation.y, atan2(to.x, to.z), 0.4)
		attack()
		return Vector2.ZERO
	if tap_pos != Vector3.INF:
		var to2 := tap_pos - global_position
		to2.y = 0.0
		if to2.length() < 0.35:
			tap_pos = Vector3.INF
			return Vector2.ZERO
		return Vector2(to2.x, to2.z).normalized()
	return Vector2.ZERO


func _stop_celebrate() -> void:
	if action == "celebrate":
		action = ""
		playing = &""


func _hit_clip(from: Vector3) -> String:
	# where the blow came from decides how the hero reels: a shoulder from the side,
	# chest, head or stomach from the front
	var to := from - global_position
	to.y = 0.0
	var pool := ["hit_chest", "hit_head", "hit_stomach"]
	if to.length() > 0.01:
		var fwd := Vector3(sin(visual.rotation.y), 0, cos(visual.rotation.y))
		var right := Vector3(fwd.z, 0, -fwd.x)
		var side := right.dot(to.normalized())
		if side > 0.5:
			pool = ["hit_shoulder_r"]
		elif side < -0.5:
			pool = ["hit_shoulder_l"]
	var ok := []
	for c in pool:
		if clips.has(c):
			ok.append(c)
	return String(ok[randi() % ok.size()]) if not ok.is_empty() else "hit"


func celebrate() -> void:
	# after a boss falls: arms up, fists shaken; any input cuts it short
	if dead or not action.is_empty() or not clips.has("celebrate"):
		return
	_start_action("celebrate")


func die() -> void:
	if dead or not clips.has("death"):
		return
	dead = true
	hp = 0.0
	died.emit()
	queued_attack = false
	if potion != null:
		potion.visible = false
	if shield != null:
		shield.visible = true
	_start_action("death2" if clips.has("death2") and randf() < 0.5 else "death")
	action = "death"   # the rest of the code knows one death state


func revive() -> void:
	if not dead:
		return
	dead = false
	hp = max_hp
	potions = 5
	action = ""
	playing = &""
	locomotion = "idle"
	_restore_sword()
	_play("idle", 0.25)
	if cloth != null:
		cloth.call("request_reset", 0.35)
	revived.emit()


func _start_action(label: String) -> void:
	if animator == null or not clips.has(label):
		return
	action_serial += 1
	action = label
	action_elapsed = 0.0
	struck = false
	action_duration = animator.get_animation(clips[label]).length
	queued_attack = false
	animator.speed_scale = 1.0
	action_speed = 1.0
	if label.begins_with("slash") or label == "bow_shot":
		# weapon character (dagger fast, hammer slow) and attack speed from gear
		action_speed = float(stats.get("wspeed", 1.0)) * (1.0 + float(stats.get("atkspd", 0.0)) / 100.0)
	elif label.begins_with("heavy") or label == "bow_heavy":
		action_speed = sqrt(float(stats.get("wspeed", 1.0)))
		if counter_t > 0.0:
			# «Ответный клинок» and counter speed: the blow right after a perfect block comes out faster
			action_speed *= 1.0 + float(uniques.get("counter", 0.0)) + float(stats.get("counterspd", 0.0)) / 100.0
	animator.speed_scale = action_speed
	playing = &""
	_play(label, 0.12 if label != "death" else 0.18)


func _update_sword(delta: float) -> void:
	if sword == null or not sword_dropped or sword_fall >= 1.0:
		return
	sword_fall = minf(1.0, sword_fall + delta / 0.35)
	var t := sword_fall * sword_fall
	var q := sword_from.basis.get_rotation_quaternion().slerp(sword_to.basis.get_rotation_quaternion(), t)
	sword.global_transform = Transform3D(Basis(q), sword_from.origin.lerp(sword_to.origin, t))


func _drop_sword() -> void:
	if sword == null or sword_dropped:
		return
	sword_dropped = true
	sword_from = sword.global_transform.orthonormalized()
	sword.top_level = true
	sword.global_transform = sword_from
	sword.reset_physics_interpolation()
	# Lay the blade flat on the floor, keeping the direction it was pointing.
	var blade := sword_from.basis.y
	var flat := Vector3(blade.x, 0.0, blade.z)
	if flat.length() < 0.05:
		flat = visual.global_transform.basis.z
	flat = flat.normalized()
	var z_axis := Vector3.UP
	var x_axis := flat.cross(z_axis).normalized()
	sword_to = Transform3D(Basis(x_axis, flat, z_axis), Vector3(sword_from.origin.x, global_position.y + 0.028, sword_from.origin.z))
	sword_fall = 0.0


var weapon_kind := ""
var weapon_parts: Node3D
var sword_mesh: Mesh


func set_weapon(kind: String, glow: Color) -> void:
	# Swap the model in the right hand to match the equipped weapon's picture.
	# Parts hang under the Sword node, so drops and swings move them the same way.
	if sword == null or not (sword is MeshInstance3D):
		return
	var key := kind + str(glow)
	if key == weapon_kind:
		return
	weapon_kind = key
	var mi := sword as MeshInstance3D
	if sword_mesh == null:
		sword_mesh = mi.mesh
	if weapon_parts != null:
		weapon_parts.queue_free()
	weapon_parts = Node3D.new()
	sword.add_child(weapon_parts)
	mi.mesh = sword_mesh if kind == "sword" else null
	if bow_node != null:
		bow_node.queue_free()
		bow_node = null
		bow_string = []
		bow_nocked = null
	if shield != null:
		shield.visible = kind != "bow"
	if kind == "bow":
		bow_glow = glow
		_build_bow(glow)
		return
	var steel := _wmat(Color(0.62, 0.62, 0.66), 0.85, 0.35)
	var dark := _wmat(Color(0.3, 0.29, 0.31), 0.8, 0.45)
	var grip := _wmat(Color(0.3, 0.17, 0.1), 0.0, 0.85)
	var edge := steel
	if glow.a > 0.0:
		edge = _wmat(glow * 0.6, 0.3, 0.4)
		edge.emission_enabled = true
		edge.emission = glow
		edge.emission_energy_multiplier = 1.6
		if kind == "sword":
			mi.material_override = edge
	elif kind == "sword":
		mi.material_override = null
	match kind:
		"axe":
			_wcyl(Vector3(0, 0.25, 0), 0.025, 0.025, 0.74, grip)
			_wbox(Vector3(0.11, 0.52, 0), Vector3(0.2, 0.2, 0.018), edge)
			_wbox(Vector3(0.21, 0.52, 0), Vector3(0.03, 0.27, 0.014), edge)
			_wbox(Vector3(-0.05, 0.52, 0), Vector3(0.08, 0.05, 0.03), dark)
		"mace":
			_wcyl(Vector3(0, 0.2, 0), 0.025, 0.028, 0.64, grip)
			_wsphere(Vector3(0, 0.56, 0), 0.085, dark)
			for i in range(8):
				var a := TAU * float(i) / 8.0
				var d := Vector3(cos(a), 0.25 * float(i % 2 * 2 - 1), sin(a)).normalized()
				_wcone(Vector3(0, 0.56, 0) + d * 0.1, d, 0.025, 0.07, edge)
			_wcone(Vector3(0, 0.66, 0), Vector3.UP, 0.025, 0.07, edge)
		"dagger":
			_wcyl(Vector3(0, 0.0, 0), 0.022, 0.022, 0.18, grip)
			_wbox(Vector3(0, 0.1, 0), Vector3(0.12, 0.025, 0.035), dark)
			_wcone(Vector3(0, 0.27, 0), Vector3.UP, 0.035, 0.34, edge, 4, Vector3(1, 1, 0.25))
		"cleaver":
			_wcyl(Vector3(0, 0.02, 0), 0.025, 0.025, 0.26, grip)
			_wbox(Vector3(0.05, 0.33, 0), Vector3(0.17, 0.36, 0.016), edge)
		"hammer":
			_wcyl(Vector3(0, 0.22, 0), 0.026, 0.026, 0.68, grip)
			_wbox(Vector3(0, 0.58, 0), Vector3(0.26, 0.13, 0.13), dark)
			_wbox(Vector3(0.14, 0.58, 0), Vector3(0.03, 0.15, 0.15), edge)
		"scythe":
			# long haft, a collar, and a wide blade that curves down from the top
			_wcyl(Vector3(0, 0.38, 0), 0.026, 0.022, 1.3, grip)
			_wcyl(Vector3(0, 1.0, 0), 0.04, 0.04, 0.07, dark)
			_wbox(Vector3(0.05, 1.02, 0), Vector3(0.12, 0.05, 0.05), dark)
			var p := Vector3(0.02, 1.02, 0)
			var dir := Vector3(-1, 0.12, 0).normalized()
			for i in range(8):
				var seg := 0.085
				var c := p + dir * seg * 0.5
				var b := _wbox(c, Vector3(seg + 0.01, 0.11 - 0.011 * i, 0.03), edge)
				b.rotation.z = atan2(dir.y, dir.x)
				p += dir * seg
				dir = dir.rotated(Vector3.BACK, 0.2)
			_wcone(p, dir, 0.03, 0.12, edge, 4, Vector3(1, 1, 0.35))


func _wmat(c: Color, metal: float, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m


func _wpart(mesh: Mesh, pos: Vector3, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.position = pos
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	weapon_parts.add_child(n)
	return n


func _wbox(pos: Vector3, size: Vector3, mat: Material) -> MeshInstance3D:
	var b := BoxMesh.new()
	b.size = size
	return _wpart(b, pos, mat)


func _wcyl(pos: Vector3, r0: float, r1: float, h: float, mat: Material) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r0
	c.height = h
	c.radial_segments = 8
	c.rings = 1
	return _wpart(c, pos, mat)


func _wsphere(pos: Vector3, r: float, mat: Material) -> MeshInstance3D:
	var s := SphereMesh.new()
	s.radius = r
	s.height = r * 2.0
	s.radial_segments = 10
	s.rings = 6
	return _wpart(s, pos, mat)


func _wcone(pos: Vector3, dir: Vector3, r: float, h: float, mat: Material, seg := 6, sc := Vector3.ONE) -> MeshInstance3D:
	var c := CylinderMesh.new()
	c.top_radius = 0.0
	c.bottom_radius = r
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	var n := _wpart(c, pos, mat)
	var up := Vector3.UP
	var d := dir.normalized()
	if absf(d.dot(up)) < 0.999:
		var axis := up.cross(d).normalized()
		n.basis = Basis(axis, up.angle_to(d)).scaled(sc)
	else:
		n.basis = Basis.IDENTITY.scaled(sc)
	return n


func _restore_sword() -> void:
	if sword == null:
		return
	sword_dropped = false
	sword_fall = 1.0
	sword.top_level = false
	sword.transform = sword_rest
	sword.reset_physics_interpolation()


func _find_animator(node: Node) -> AnimationPlayer:
	if node is AnimationPlayer:
		return node as AnimationPlayer
	for child in node.get_children():
		var result := _find_animator(child)
		if result != null:
			return result
	return null


func _find_skeleton(node: Node) -> Skeleton3D:
	if node is Skeleton3D:
		return node as Skeleton3D
	for child in node.get_children():
		var result := _find_skeleton(child)
		if result != null:
			return result
	return null


func _find_animation(wanted: String) -> StringName:
	for anim_name in animator.get_animation_list():
		var text := String(anim_name)
		if text.get_slice("/", text.get_slice_count("/") - 1).to_lower() == wanted:
			return StringName(anim_name)
	push_warning("Hero animation not found: " + wanted)
	return &""


func _play(label: String, blend: float = 0.16) -> void:
	var clip_name: StringName = clips.get(label, &"")
	if animator != null and clip_name != &"" and playing != clip_name:
		animator.play(clip_name, blend)
		playing = clip_name


func _update_animation(delta: float, speed: float) -> void:
	if animator == null:
		return
	if action == "death":
		action_elapsed += delta
		animator.speed_scale = 1.0
		if action_elapsed >= SWORD_DROP_TIME:
			_drop_sword()
		return
	if not action.is_empty():
		action_elapsed += delta * action_speed
		_strike()
		var phase := action_elapsed / maxf(action_duration, 0.01)
		if action == "drink" and potion != null:
			potion.visible = phase >= 0.02 and phase <= 0.97
			# The shield would hit the face while the arm is raised.
			if shield != null:
				shield.visible = not potion.visible
			if phase >= 0.55 and not potion_used:
				potions -= 1
				hp = minf(max_hp, hp + max_hp * 0.35 * (1.0 + float(stats.get("potion", 0.0)) / 100.0))
				potion_used = true
		var moving := _is_moving_attack()
		if phase < (MOVING_ATTACK_END if moving else 1.0):
			return
		if queued_attack and not _enemy_near(BOW_RANGE if bow_on else 3.4):
			queued_attack = false   # target already dead: don't swing at air
		if moving and not queued_attack:
			# Hand back to walk/run at the same step phase the attack's legs were in.
			var loco := "run" if action.ends_with("_run") else "walk"
			var loco_clip: StringName = clips.get(loco, &"")
			action = ""
			queued_attack = false
			combo_timeout = 0.85
			if loco_clip != &"":
				animator.play(loco_clip, 0.2)
				animator.seek(fposmod(action_elapsed, animator.get_animation(loco_clip).length), false)
				playing = loco_clip
				locomotion = loco
			return
		var follow := queued_attack and (action.begins_with("slash") or action == "bow_shot") and _enemy_near(BOW_RANGE if bow_on else 3.4)
		action = ""
		playing = &""
		queued_attack = false
		if potion != null:
			potion.visible = false
		if shield != null:
			shield.visible = true
		combo_timeout = 0.85
		if follow:
			attack()
			return
	combo_timeout = maxf(0.0, combo_timeout - delta)
	var desired := locomotion
	if speed < 0.12:
		desired = "idle"
	elif locomotion == "run":
		desired = "walk" if speed < 2.0 else "run"
	else:
		desired = "run" if speed > 2.4 else "walk"
	if desired != locomotion or playing != clips.get(desired, &""):
		# Keep the left/right step phase when switching between walk and run.
		var old_clip: StringName = clips.get(locomotion, &"")
		var phase := 0.0
		if old_clip != &"" and playing == old_clip and locomotion != "idle" and desired != "idle":
			phase = fposmod(animator.current_animation_position / maxf(animator.get_animation(old_clip).length, 0.001), 1.0)
		var next_clip: StringName = clips.get(desired, &"")
		if next_clip != &"":
			animator.play(next_clip, 0.15)
			playing = next_clip
			if locomotion != "idle" and desired != "idle":
				animator.seek(phase * animator.get_animation(next_clip).length, false)
		locomotion = desired
	# Match the stride to the real ground speed so the feet do not slide.
	if locomotion == "run":
		animator.speed_scale = clampf(speed / RUN_NATURAL, 0.6, 1.3)
	elif locomotion == "walk":
		animator.speed_scale = clampf(speed / WALK_NATURAL, 0.45, 1.7)
	else:
		animator.speed_scale = 1.0


# ---------- bow ----------
func _aim_bow() -> void:
	# turn to the demon that was tapped, or else the closest one in bow range
	var best: Node3D = null
	if tap_mob != null and is_instance_valid(tap_mob) and tap_mob.is_in_group("mobs"):
		best = tap_mob
	else:
		var best_d := BOW_RANGE + 2.0
		for m in get_tree().get_nodes_in_group("mobs"):
			var n := m as Node3D
			if not bool(n.get("inside")):
				continue
			var d := n.global_position.distance_to(global_position)
			if d < best_d:
				best_d = d
				best = n
	if best != null:
		var to := best.global_position - global_position
		visual.rotation.y = atan2(to.x, to.z)


func _bow_release(heavy: bool) -> void:
	var fwd := visual.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	# snap onto a demon roughly in front so arrows don't miss by a hair
	var best_cos := 0.82
	for m in get_tree().get_nodes_in_group("mobs"):
		var n := m as Node3D
		if not bool(n.get("inside")):
			continue
		var to := n.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d < 0.3 or d > BOW_RANGE + 2.0:
			continue
		var c := fwd.dot(to / d)
		if c > best_cos:
			best_cos = c
			fwd = to / d
	var start := global_position + Vector3(0, 1.2 * visual.scale.y, 0) + fwd * 0.5
	if heavy:
		# charged shot: one piercing arrow through the whole line, two plain ones to the sides
		var hm := (34.0 / 15.0) * (1.0 + float(stats.get("heavydmg", 0.0)) / 100.0)
		_spawn_arrow(start, fwd, hm, true, true)
		for a: float in [-0.21, 0.21]:
			_spawn_arrow(start, fwd.rotated(Vector3.UP, a), 0.8, false, false)
		_ring_fx(start - Vector3(0, 1.1, 0) + fwd * 0.3, 0.9, bow_glow if bow_glow.a > 0.0 else Color(1.0, 0.75, 0.4))
	else:
		_spawn_arrow(start, fwd, 1.0 * (1.0 + float(stats.get("single", 0.0)) / 200.0), false, false)


func _spawn_arrow(at: Vector3, dir: Vector3, mult: float, pierce: bool, heavy: bool) -> void:
	var a := Node3D.new()
	a.set_script(ARROW)
	a.set("shooter", self)
	a.set("mult", mult)
	a.set("pierce", pierce)
	a.set("heavy", heavy)
	a.set("glow", bow_glow)
	a.set("velocity", dir * ARROW_SPEED * (1.2 if heavy else 1.0))
	get_parent().add_child(a)
	a.global_position = at
	a.look_at(at + dir, Vector3.UP)


func _build_bow(glow: Color) -> void:
	if skeleton != null:
		bone_lh = skeleton.find_bone("LeftHand")
		bone_lh2 = skeleton.find_bone("LeftHandMiddle1")
		bone_rh = skeleton.find_bone("RightHandMiddle1")
		if bone_rh < 0:
			bone_rh = skeleton.find_bone("RightHand")
	bow_node = Node3D.new()
	bow_node.top_level = true
	add_child(bow_node)
	var wood := _wmat(Color(0.24, 0.13, 0.08), 0.0, 0.7)
	var horn := _wmat(Color(0.14, 0.12, 0.11), 0.3, 0.45)
	var limb := wood
	if glow.a > 0.0:
		limb = _wmat(glow * 0.35, 0.2, 0.5)
		limb.emission_enabled = true
		limb.emission = glow
		limb.emission_energy_multiplier = 1.2
	var grip := _wmat(Color(0.3, 0.17, 0.1), 0.0, 0.85)
	# grip in the middle, then each limb bends back toward the archer (local -Z) and flicks forward at the tip
	var g := MeshInstance3D.new()
	var gc := CylinderMesh.new()
	gc.top_radius = 0.03
	gc.bottom_radius = 0.03
	gc.height = 0.14
	gc.radial_segments = 6
	gc.rings = 1
	gc.material = grip
	g.mesh = gc
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bow_node.add_child(g)
	for side: float in [1.0, -1.0]:
		var p := Vector3(0, 0.06 * side, 0)
		var ang := 0.0
		for i in range(7):
			var seg := 0.066
			ang += (0.14 if i < 5 else -0.35)
			var dir := Vector3(0, cos(ang) * side, -sin(ang))
			var b := MeshInstance3D.new()
			var bm := BoxMesh.new()
			bm.size = Vector3(0.035 - 0.003 * i, seg + 0.012, 0.022)
			bm.material = limb if i < 6 else horn
			b.mesh = bm
			b.position = p + dir * seg * 0.5
			b.rotation.x = -ang * side
			b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			bow_node.add_child(b)
			p += dir * seg
		bow_node.set_meta("tip%d" % int(side), p)
	var string_mat := _wmat(Color(0.85, 0.82, 0.72), 0.0, 0.6)
	if glow.a > 0.0:
		string_mat = _wmat(glow, 0.0, 0.5)
		string_mat.emission_enabled = true
		string_mat.emission = glow
		string_mat.emission_energy_multiplier = 2.0
	var sc := CylinderMesh.new()
	sc.top_radius = 0.004
	sc.bottom_radius = 0.004
	sc.height = 1.0
	sc.radial_segments = 4
	sc.rings = 1
	sc.material = string_mat
	for i in range(2):
		var st := MeshInstance3D.new()
		st.mesh = sc
		st.top_level = true
		st.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bow_node.add_child(st)
		bow_string.append(st)
	bow_nocked = MeshInstance3D.new()
	var ac := CylinderMesh.new()
	ac.top_radius = 0.01
	ac.bottom_radius = 0.01
	ac.height = 1.0
	ac.radial_segments = 5
	ac.rings = 1
	ac.material = _wmat(Color(0.42, 0.3, 0.18), 0.0, 0.8)
	bow_nocked.mesh = ac
	bow_nocked.top_level = true
	bow_nocked.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	bow_node.add_child(bow_nocked)


func _bone_world(idx: int) -> Vector3:
	return skeleton.global_transform * skeleton.get_bone_global_pose(idx).origin


func _segment(mi: MeshInstance3D, a: Vector3, b: Vector3) -> void:
	# stretch a unit-height cylinder between two points
	var d := b - a
	var l := d.length()
	if l < 0.001:
		mi.visible = false
		return
	mi.visible = true
	var y := d / l
	var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
	var z := x.cross(y)
	mi.global_transform = Transform3D(Basis(x, y * l, z), (a + b) * 0.5)


func _update_bow() -> void:
	if bow_node == null or skeleton == null or bone_lh < 0:
		return
	if shield != null and shield.visible:
		shield.visible = false
	var vis := not sword_dropped and action != "drink"
	bow_node.visible = vis
	if not vis:
		return
	var grip := _bone_world(bone_lh)
	if bone_lh2 >= 0:
		grip = grip.lerp(_bone_world(bone_lh2), 0.8)
	var fwd := visual.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var k := skeleton.global_transform.basis.get_scale().y
	var y := Vector3.UP.rotated(fwd, -0.12)
	var x := y.cross(fwd).normalized()
	bow_node.global_transform = Transform3D(Basis(x * k, y * k, fwd * k), grip)
	var t0: Vector3 = bow_node.global_transform * (bow_node.get_meta("tip1") as Vector3)
	var t1: Vector3 = bow_node.global_transform * (bow_node.get_meta("tip-1") as Vector3)
	var rest := (t0 + t1) * 0.5
	var drawing := action.begins_with("bow") and not struck and bone_rh >= 0
	var nock := rest
	if drawing:
		var hand := _bone_world(bone_rh)
		# follow the hand only once it is behind the bow, so the string never bends forward
		var back := (rest - hand).dot(fwd)
		nock = hand if back > 0.0 else rest
	_segment(bow_string[0] as MeshInstance3D, t0, nock)
	_segment(bow_string[1] as MeshInstance3D, t1, nock)
	bow_nocked.visible = drawing and nock != rest
	if bow_nocked.visible:
		_segment(bow_nocked, nock, grip + fwd * 0.18 * k)
