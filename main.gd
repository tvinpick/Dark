extends Node3D
## Hell arena: environment, waves of demons from three caves, camera and HUD glue.

const ArenaScript := preload("res://arena.gd")
const MobScript := preload("res://mob.gd")
const TitleScreen := preload("res://title.gd")
const PetScript := preload("res://pet.gd")
const ProgressScript := preload("res://progress.gd")
const MenusScript := preload("res://menus.gd")
const CampScript := preload("res://camp.gd")
const Items := preload("res://items.gd")
const ARENA_START := Vector3(0, 0.1, 3.0)
const CHOICE_WAIT := 20.0
const INTRO_FIRST := 4.5
const INTRO_NEXT := 2.6
const SPAWN_GAP := 1.1
const MAX_ALIVE := 35   # most demons on the arena at once while the limit is on

@onready var player: CharacterBody3D = $Player
@onready var camera: Camera3D = $Camera3D
@onready var hud: Control = $HUDLayer/HUD

var arena: Node3D
var mobs_root: Node3D
var wave := 0
var to_spawn := 0
var spawn_timer := 0.0
var cave_turn := 0
var intro := 0.0
var cleared_timer := -1.0
var killed := 0
var progress: Node
var menus: CanvasLayer
var camp: Node3D
var pet: Node3D
var in_camp := true
# story waves (boss every 10th) or the endless Abyss (levels of 20 demons + a boss)
var mode := "story"
var power_wave := 1        # what enemies and drops scale with
var boss_pending := false
var boss: Node3D
const BOSS_NAMES := ["Привратник Бездны", "Пламенный Колдун", "Пожиратель Душ", "Архимаг Пустоты", "Малгарот"]
const ABYSS_UNLOCK := 10
const MALGAROT_TIER := 4
const MalgarotScript := preload("res://malgarot.gd")
const TreasureScript := preload("res://treasure.gd")
var deal := {}               # the Council bargain in play
var had_boss := false
var champion_pending := false
var nopot_run := false
var saved_potions := 5
var vault: Node3D
var pending_run_prompt := false
var ask_queue: Array = []    # [title, text, labels, callback]
var ask_cb := Callable()
var boss_tier := 0
var wave_time := 0.0
var mob_limit := true
var game_speed := 1.25
var _camera_target := Vector3.ZERO
var _camera_ready := false
# Orbit set by dragging one finger on free screen space (double tap resets).
var cam_yaw := 0.0
var cam_pitch := deg_to_rad(45.0)
const CAM_DIST := 13.2


func _ready() -> void:
	var env := Environment.new()
	# a smouldering hell sky instead of a flat colour behind the walls
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.03, 0.008, 0.008)
	sky_mat.sky_horizon_color = Color(0.32, 0.07, 0.025)
	sky_mat.sky_curve = 0.12
	sky_mat.ground_horizon_color = Color(0.28, 0.06, 0.02)
	sky_mat.ground_bottom_color = Color(0.04, 0.012, 0.01)
	sky_mat.sun_angle_max = 0.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.background_color = Color(0.025, 0.012, 0.012)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.50, 0.38, 0.36)
	env.ambient_light_energy = 0.42
	env.fog_enabled = true
	env.fog_light_color = Color(0.07, 0.03, 0.025)
	env.fog_density = 0.012
	env.glow_enabled = false
	var world := WorldEnvironment.new()
	world.environment = env
	add_child(world)
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.light_color = Color(0.95, 0.72, 0.60)
		sun.light_energy = 0.9
		sun.directional_shadow_max_distance = 16.0
	var floor_mesh := get_node_or_null("Floor/Mesh") as Node3D
	if floor_mesh != null:
		floor_mesh.visible = false
	arena = ArenaScript.new()
	arena.name = "HellArena"
	add_child(arena)
	mobs_root = Node3D.new()
	mobs_root.name = "Mobs"
	add_child(mobs_root)
	progress = ProgressScript.new()
	progress.name = "Progress"
	add_child(progress)
	camp = CampScript.new()
	camp.name = "Camp"
	add_child(camp)
	camp.set("player", player)
	call_deferred("_set_world", in_camp)
	menus = MenusScript.new()
	menus.set("progress", progress)
	menus.connect("boss_requested", Callable(self, "_on_boss_requested"))
	menus.connect("choice_made", Callable(self, "_on_choice"))
	menus.connect("nopot_requested", Callable(self, "_on_nopot_requested"))
	menus.connect("vault_requested", Callable(self, "_on_vault_requested"))
	menus.connect("closed", Callable(self, "_next_ask"))
	menus.connect("closed", func(): hud.call("reset_input"))
	add_child(menus)
	pet = PetScript.new()
	pet.name = "Pet"
	pet.set("player", player)
	add_child(pet)
	pet.global_position = player.global_position + Vector3(0.9, 0, -1.0)
	hud.connect("attack_requested", Callable(player, "attack"))
	hud.connect("heavy_requested", Callable(player, "heavy_attack"))
	hud.connect("block_requested", Callable(player, "block"))
	hud.connect("potion_requested", Callable(player, "drink"))
	hud.connect("gear_requested", Callable(player, "toggle_death"))
	hud.connect("zoom_requested", Callable(self, "_toggle_zoom"))
	hud.connect("camera_drag", Callable(self, "_on_camera_drag"))
	hud.connect("tap_ground", Callable(self, "_on_tap_ground"))
	var tc := bool(progress.get("tap_control"))
	hud.set("tap_mode", tc)
	player.set("tap_mode", tc)
	hud.connect("camera_reset", Callable(self, "_on_camera_reset"))
	hud.connect("pixel_requested", Callable(self, "_toggle_pixel"))
	hud.connect("setting_changed", Callable(self, "_on_setting"))
	hud.connect("spawn_requested", Callable(self, "_spawn_extra"))
	hud.connect("dash_requested", Callable(player, "dash"))
	hud.connect("skill_requested", Callable(player, "use_skill"))
	progress.connect("learned", Callable(self, "_on_learned"))
	hud.connect("bag_requested", Callable(self, "_open_menu").bind("char"))
	hud.connect("interact_requested", Callable(self, "_interact"))
	hud.connect("next_wave_requested", Callable(self, "_next_wave"))
	hud.connect("camp_requested", Callable(self, "go_to_camp"))
	hud.connect("later_requested", Callable(self, "_later"))
	progress.connect("goal_done", Callable(self, "_on_goal_done"))
	player.connect("loot_picked", Callable(self, "_on_loot"))
	progress.connect("changed", Callable(self, "_on_progress_changed"))
	progress.connect("codex_up", Callable(self, "_on_codex_up"))
	progress.connect("leveled", Callable(self, "_on_leveled"))
	_on_progress_changed()
	player.call("heal_full")
	Engine.time_scale = game_speed
	player.connect("died", Callable(self, "_on_player_died"))
	player.connect("revived", Callable(self, "_on_player_revived"))
	# Camera is updated once per rendered frame, independently of physics.
	camera.set_physics_interpolation_mode(Node.PHYSICS_INTERPOLATION_MODE_OFF)
	camera.global_rotation = Vector3(-cam_pitch, cam_yaw, 0.0)
	camera.far = 200.0
	player.reset_physics_interpolation()
	go_to_camp(true)
	pending_run_prompt = not (progress.get("run") as Dictionary).is_empty()
	add_child(TitleScreen.new())


func _collect_leftover_loot() -> void:
	# Pick up whatever is still lying on the floor. Must run before `wave`/`power_wave` change:
	# the item level of a picked-up drop comes from the current wave.
	for l in get_tree().get_nodes_in_group("loot"):
		l.remove_from_group("loot")
		l.call("collect", player)


func _start_wave(n: int) -> void:
	_collect_leftover_loot()
	wave = n
	wave_time = 0.0
	if mode == "story":
		power_wave = n
	elif mode == "abyss":
		power_wave = ABYSS_UNLOCK + 2 * n
	else:
		# boss rematch: at least its own wave, never far below where you are now
		power_wave = maxi(10 * (n + 1), int(progress.get("best_wave")) - 5)
		if n == MALGAROT_TIER and int(progress.get("best_wave")) < 10 * (n + 1):
			# a trial against Malgarot before wave 50: he is matched to where you are
			power_wave = maxi(5, int(progress.get("best_wave")))
	hud.set("wave_choice", false)
	hud.set("boss_name", "")
	hud.set("boss_poise", 0.0)
	hud.set("boss_heat", -1.0)
	player.set("armor_scale", 80.0 * pow(1.13, float(power_wave - 1)))
	for m in mobs_root.get_children():
		m.queue_free()
	if mode == "story":
		to_spawn = mini(4 + 2 * (n - 1), 30)
	elif mode == "abyss":
		to_spawn = 20
	else:
		to_spawn = 0 if n % BOSS_NAMES.size() == MALGAROT_TIER else 6
	boss_pending = mode != "story" or n % 10 == 0
	had_boss = boss_pending
	player.set("block_count", 0)
	champion_pending = deal.get("type", "") == "beast"
	boss = null
	spawn_timer = 0.3
	cleared_timer = -1.0
	intro = INTRO_FIRST if n == 1 else INTRO_NEXT
	if mode == "boss":
		hud.call("announce", "ВЫЗОВ: " + BOSS_NAMES[n % BOSS_NAMES.size()].to_upper(), "Охота за его добычей", intro + 0.6)
	elif mode == "abyss":
		hud.call("announce", "БЕЗДНА · УРОВЕНЬ %d" % n, "Рекорд: %d" % int(progress.get("abyss_best")), intro + 0.6)
	elif n % 10 == 0:
		hud.call("announce", "ВОЛНА %d · СУД" % n, "Тебя ждёт %s" % BOSS_NAMES[(n / 10 - 1) % BOSS_NAMES.size()], intro + 0.6)
	else:
		hud.call("announce", "ВОЛНА %d" % n, "Суд демонов начинается" if n == 1 else "Совет требует крови", intro + 0.6)
	arena.call("overlord_cast")


# New demon variants unlock with the waves; each one is introduced on its first appearance.
const VARIANT_UNLOCK := {"pack": 3, "ash": 5, "ice": 8, "armor": 11, "blink": 14, "toxic": 17, "summoner": 20}
const VARIANT_HINT := {
	"pack": "Быстрая стая. Против неё хороши «Вихрь» и цепная молния.",
	"ash": "После смерти взрывается. Отбеги — или заведи её в толпу демонов.",
	"ice": "Ледяные шары замедляют. Точный блок замораживает самого колдуна.",
	"armor": "Обычные удары спереди отскакивают. Бей сбоку, сзади или тяжёлым ударом.",
	"blink": "Исчезает, когда подходишь. Лови рывком или умением.",
	"toxic": "Оставляет ядовитые лужи. Не стой в зелёном.",
	"summoner": "Поднимает бесят из пола. Убей его первым.",
}
const VARIANT_STATS := {   # hp, damage, speed bonus
	"pack": [0.35, 0.5, 1.2], "ash": [0.8, 1.0, 0.3], "ice": [1.0, 0.9, 0.0], "armor": [1.8, 1.1, -0.9],
	"blink": [0.8, 1.0, 0.0], "toxic": [1.0, 0.9, 0.0], "summoner": [1.3, 0.8, 0.0],
}


const MAX_RANGED := 5


func _ranged_alive() -> int:
	var n := 0
	for m in get_tree().get_nodes_in_group("mobs"):
		if String(m.get("kind")) == "caster" and not bool(m.get("is_boss")):
			n += 1
	return n


func _pick_variant(kind: String) -> String:
	var pool := []
	for v in VARIANT_UNLOCK:
		if power_wave >= int(VARIANT_UNLOCK[v]) and String(MobScript.VARIANTS[v][3]) == kind:
			pool.append(v)
	if pool.is_empty() or randf() > 0.35:
		return ""
	return String(pool[randi() % pool.size()])


func _spawn_mob(as_boss := false, at := Vector3.INF, force_variant := "") -> Node3D:
	var caves: Array = arena.get("caves")
	var gates: Array = arena.get("gates")
	if caves.is_empty():
		return null
	var k := cave_turn % caves.size()
	cave_turn += 1
	var m: Node3D
	# every third demon is a crawling Riftfiend: faster, more fragile, pounces
	var kind := "caster" if randf() < 0.35 else "fiend"
	# no more than MAX_RANGED shooting demons on the arena at once
	var ranged_full := not as_boss and _ranged_alive() >= MAX_RANGED
	if ranged_full:
		kind = "fiend"
	var tier := maxi(0, power_wave / 10 - 1) if mode == "story" else wave
	if as_boss:
		kind = "fiend" if tier % 2 == 0 else "caster"
	# the fifth boss is Malgarot, a fight of his own; everyone else is a demon of the waves
	m = MalgarotScript.new() if as_boss and tier % BOSS_NAMES.size() == MALGAROT_TIER else MobScript.new()
	var variant := force_variant
	if variant == "" and not as_boss and at == Vector3.INF:
		variant = _pick_variant(kind)
	if ranged_full and variant != "" and String(MobScript.VARIANTS[variant][3]) == "caster":
		variant = ""
	if variant != "":
		kind = String(MobScript.VARIANTS[variant][3])
	var fiend := kind == "fiend"
	# enemies grow 15% health and 13% damage per wave (gear grows 12% per item level)
	var base_hp := {"imp": 50.0, "fiend": 45.0, "caster": 40.0}
	var base_dmg := {"imp": 7.0, "fiend": 9.0, "caster": 10.0}
	var hp := float(base_hp[kind]) * pow(1.15, float(power_wave - 1))
	var dmg := float(base_dmg[kind]) * pow(1.13, float(power_wave - 1))
	if as_boss:
		hp *= 22.0
		dmg *= 2.2
		if tier % BOSS_NAMES.size() == MALGAROT_TIER:
			hp *= 1.5    # a long fight with windows of exhaustion
			pass
	var spd := minf((4.3 if fiend else 3.4) + 0.06 * float(wave), 5.0)
	if kind == "caster":
		spd = 1.9
	if variant != "":
		var vs: Array = VARIANT_STATS[variant]
		hp *= float(vs[0])
		dmg *= float(vs[1])
		spd = minf(spd + float(vs[2]), 6.5)
	var jitter := Vector3(randf_range(-0.8, 0.8), 0, randf_range(-0.8, 0.8))
	if as_boss:
		k = 2   # bosses come out of the north cave, under the council
	m.call("setup", player, caves[k % caves.size()] + jitter * 0.5, gates[k % caves.size()] + jitter, hp, dmg, spd, kind)
	m.connect("died", Callable(self, "_on_mob_died").bind(kind, as_boss))
	m.set("loot_mult", pow(1.12, float(power_wave - 1)) * (0.4 if variant == "pack" else (1.3 if variant != "" else 1.0)))
	m.set("variant", variant)
	if variant == "summoner":
		m.connect("raise", Callable(self, "_on_raise"))
	if variant != "" and force_variant == "":
		_introduce(variant)
	m.set("wave_n", power_wave)
	if as_boss:
		boss_tier = tier % BOSS_NAMES.size()
		var bname: String = BOSS_NAMES[tier % BOSS_NAMES.size()]
		if mode == "abyss":
			bname = "Владыка Бездны %d" % wave
		elif mode == "story" and tier >= BOSS_NAMES.size():
			bname = "Древний " + bname
		m.set("is_boss", true)
		m.set("boss_name", bname)
		m.connect("summon", Callable(self, "_on_summon"))
		boss = m
		hud.set("boss_name", bname)
	if at != Vector3.INF:
		m.call("setup", player, at, at, hp, dmg, spd, kind)
		m.set("inside", true)
	if deal.get("type", "") == "queen":
		# the Queen's bargain: every potion drunk during it makes the demons hit harder
		var drunk := maxi(0, int(deal.get("potions", 5)) - int(player.get("potions")))
		m.set("damage", float(m.get("damage")) * (1.0 + 0.2 * float(drunk)))
	mobs_root.add_child(m)
	if variant == "pack" and force_variant == "" and at == Vector3.INF:
		# the pack runs out together
		for i in range(3):
			if mob_limit and get_tree().get_nodes_in_group("mobs").size() >= MAX_ALIVE:
				break
			cave_turn -= 1   # same cave as the leader
			var pm := _spawn_mob(false, Vector3.INF, "pack")
			if pm != null:
				pm.position += Vector3(randf_range(-1.0, 1.0), 0, randf_range(-1.0, 1.0))
	return m


func _introduce(variant: String) -> void:
	var seen: Dictionary = progress.get("seen_mobs")
	if seen.has(variant):
		return
	seen[variant] = true
	progress.call("mark_dirty")
	hud.call("announce", "НОВЫЙ ВРАГ: " + String(MobScript.VARIANTS[variant][0]).to_upper(), String(VARIANT_HINT[variant]), 3.5)


func _on_raise(at: Vector3) -> void:
	# the summoner calls two imps of the pack out of the floor
	for i in range(2):
		if get_tree().get_nodes_in_group("mobs").size() >= MAX_ALIVE:
			return
		var p := at + Vector3(randf_range(-1.2, 1.2), 0, randf_range(-1.2, 1.2))
		var flat := Vector2(p.x, p.z).limit_length(12.5)
		_spawn_mob(false, Vector3(flat.x, 0, flat.y), "pack")


func _on_setting(key: String, value: Variant) -> void:
	match key:
		"immortal":
			player.set("immortal", value)
		"auto_fight":
			player.set("auto_fight", value)
		"auto_move":
			player.set("auto_move", value)
		"tap_mode":
			player.set("tap_mode", value)
			player.call("tap_go", Vector3.INF, null)
			progress.set("tap_control", bool(value))
			progress.call("save_game")
		"limit":
			mob_limit = bool(value)
		"speed":
			game_speed = float(value)
			Engine.time_scale = game_speed
		"crowd":
			arena.call("set_crowd", int(value))
		"quality":
			get_viewport().scaling_3d_scale = float(value)


func _spawn_extra(count: int) -> void:
	if in_camp:
		return
	# Stress test: extra demons straight away, all three caves.
	for i in range(count):
		if mob_limit and get_tree().get_nodes_in_group("mobs").size() + i >= MAX_ALIVE:
			break
		_spawn_mob()


func _on_mob_died(kind: String, was_boss: bool) -> void:
	killed += 1
	var base := 8.0 if kind == "caster" else 6.0
	if was_boss:
		base *= 25.0
		var got: Dictionary = progress.call("boss_reward", boss_tier, maxi(1, power_wave))
		player.call("celebrate")
		_record_hall()
		if nopot_run:
			var np: Dictionary = progress.get("nopot")
			var rec: Dictionary = np.get(str(boss_tier), {})
			rec["done"] = true
			rec["best"] = 0.0
			np[str(boss_tier)] = rec
			hud.call("announce", "БЕЗ ЗЕЛИЙ — ПОБЕДА!", BOSS_NAMES[boss_tier], 3.0)
			var g: Dictionary = progress.get("goal")
			if String(g.get("kind", "")) == "nopot" and int(g.get("tier", -1)) == boss_tier:
				progress.call("set_goal", {})
		hud.call("notify", "Трофей: %s (%d)" % [BOSS_NAMES[boss_tier], int((progress.get("trophies") as Dictionary).get(str(boss_tier), 0))], Color(1.0, 0.8, 0.4))
		if not got.is_empty():
			hud.call("notify", "УНИКАЛЬНЫЙ: " + String(got["name"]), Items.UNIQUE_COLOR)
		hud.set("boss_name", "")
		hud.call("announce", "%s ПОВЕРЖЕН" % String(boss.get("boss_name")).to_upper() if is_instance_valid(boss) else "БОСС ПОВЕРЖЕН", "Добыча ждёт", 2.5)
		if mode == "story" and wave >= 50 and not bool(progress.get("story_done")):
			progress.set("story_done", true)
			hud.call("announce", "СУД ПРОЙДЕН", "Совет повержен. Бездна ждёт тебя глубже", 4.0)
	progress.call("add_xp", int(round(base * pow(1.12, float(power_wave - 1)))))
	# rare find: a key to the Trickster's vault
	if not was_boss and mode != "boss" and power_wave >= 3 and randf() < 0.006:
		progress.set("vault_keys", int(progress.get("vault_keys")) + 1)
		progress.call("mark_dirty")
		hud.call("announce", "КЛЮЧ СОКРОВИЩНИЦЫ!", "Открой её у алтаря в лагере, когда захочешь", 2.6)
	# waves are the place for smith materials; boss hunts are for uniques
	if mode != "boss" and not was_boss:
		var r := randf()
		if r < 0.01:
			progress.call("add_mats_bonus", {"ash": 1})
		elif r < 0.06:
			progress.call("add_mats_bonus", {"steel": 1})
		elif r < 0.4:
			progress.call("add_mats_bonus", {"iron": 1})


func _on_nopot_requested(tier: int) -> void:
	menus.call("close_menu")
	start_boss_fight(tier, true)


func _on_vault_requested() -> void:
	menus.call("close_menu")
	start_vault()


func _on_boss_requested(tier: int) -> void:
	menus.call("close_menu")
	start_boss_fight(tier)


func start_boss_fight(tier: int, without_potions := false) -> void:
	mode = "boss"
	_leave_camp()
	if without_potions:
		nopot_run = true
		saved_potions = int(player.get("potions"))
	in_camp = false
	hud.set("interact_label", "")
	_teleport(ARENA_START, Vector3.ZERO, 13.4)
	player.call("heal_full")
	if nopot_run:
		player.set("potions", 0)
	_start_wave(tier)


func _continue() -> void:
	# the next fight after a cleared one: another wave, a deeper level, or the same boss again
	if mode == "treasure":
		go_to_camp()
		return
	_start_wave(wave if mode == "boss" else wave + 1)


# ---------- dialogs ----------

func _ask(title: String, text: String, labels: Array, cb: Callable) -> void:
	ask_queue.append([title, text, labels, cb])
	_next_ask()


func _next_ask() -> void:
	if ask_queue.is_empty() or menus.call("is_open"):
		return
	var q: Array = ask_queue.pop_front()
	ask_cb = q[3]
	hud.call("reset_input")
	menus.call("open_choice", q[0], q[1], q[2])


func _on_choice(i: int) -> void:
	var cb := ask_cb
	ask_cb = Callable()
	if cb.is_valid():
		cb.call(i)


# ---------- Council bargains ----------

func _offer_deal() -> void:
	var kinds := ["queen", "beast", "trick"]
	var k: String = kinds[randi() % kinds.size()]
	match k:
		"queen":
			_ask("СДЕЛКА: БАГРОВАЯ КОРОЛЕВА", "«Следующие две волны каждая выпитая склянка усилит моих демонов. Выживешь — выберешь одно из трёх колец».", ["Принять", "Отказаться"], _deal_queen)
		"beast":
			_ask("СДЕЛКА: ЗВЕРЬ", "«Я выпущу своего чемпиона вместе с обычной волной. Убей его — получишь трофей и материалы для кузнеца».", ["Принять", "Отказаться"], _deal_beast)
		"trick":
			var a: Dictionary = _preview_item()
			var b: Dictionary = _preview_item()
			deal = {"type": "trick_offer", "items": [a, b]}
			_ask("СДЕЛКА: ТРИКСТЕР", "«Забери этот сундук сейчас. Или я покажу два сундука следующей волны — после победы выберешь один:\n  · %s\n  · %s»" % [_item_title(a), _item_title(b)], ["Взять сундук сейчас", "Рискнуть: два сундука после волны"], _deal_trick)


func _preview_item() -> Dictionary:
	var r := 3 if randf() < 0.6 else 4
	if r == 4:
		var ids := []
		for sid in Items.SETS:
			if not bool(Items.SETS[sid].get("relic", false)):
				ids.append(sid)
		var sid2 := String(ids[randi() % ids.size()])
		var sl := Items.set_slots(sid2)
		return Items.make_set_item(sid2, String(sl[randi() % sl.size()]), maxi(1, power_wave), int(progress.call("new_id")))
	return Items.make_item(Items.random_slot(), 3, maxi(1, power_wave), int(progress.call("new_id")))


func _item_title(it: Dictionary) -> String:
	return "%s (%s, %s)" % [Items.display_name(it), Items.RARITY_NAMES[int(it["rarity"])], Items.SLOT_NAMES[String(it["slot"])]]


func _deal_queen(i: int) -> void:
	deal = {"type": "queen", "waves": 2, "potions": int(player.get("potions"))} if i == 0 else {}


func _deal_beast(i: int) -> void:
	deal = {"type": "beast"} if i == 0 else {}


func _deal_trick(i: int) -> void:
	var items: Array = deal.get("items", [])
	if i == 0:
		progress.call("add_item", items[0])
		hud.call("notify", "Сундук: " + Items.display_name(items[0]), Items.RARITY_COLORS[int(items[0]["rarity"])])
		deal = {}
	else:
		deal = {"type": "trick", "items": items}


func _resolve_deal_on_clear() -> void:
	match String(deal.get("type", "")):
		"queen":
			deal["waves"] = int(deal["waves"]) - 1
			if int(deal["waves"]) <= 0:
				var rings := []
				for k in range(3):
					rings.append(Items.make_item("ring", 3, maxi(1, power_wave), int(progress.call("new_id"))))
				deal = {"type": "queen_reward", "items": rings}
				var labels := []
				for r in rings:
					labels.append(Items.display_name(r) + ": " + "  ".join(PackedStringArray(_lines(r))))
				_ask("НАГРАДА КОРОЛЕВЫ", "Ты выжил. Выбери кольцо:", labels, _take_from_deal)
		"beast":
			deal = {}
		"trick":
			var items: Array = deal["items"]
			_ask("СУНДУКИ ТРИКСТЕРА", "Выбери один сундук:", [_item_title(items[0]), _item_title(items[1])], _take_from_deal)


func _lines(it: Dictionary) -> Array:
	var out := []
	for a in it["affixes"]:
		out.append(Items.affix_line(it, a))
	return out


func _take_from_deal(i: int) -> void:
	var items: Array = deal.get("items", [])
	if i < items.size():
		progress.call("add_item", items[i])
		hud.call("notify", "Получено: " + Items.display_name(items[i]), Items.RARITY_COLORS[int(items[i]["rarity"])])
	deal = {}


func _spawn_champion() -> void:
	var c := _spawn_mob()
	if c == null:
		return
	c.set("max_hp", float(c.get("max_hp")) * 6.0)
	c.set("hp", float(c.get("max_hp")))
	c.set("damage", float(c.get("damage")) * 1.5)
	var mdl = c.get("model")
	if mdl != null:
		(mdl as Node3D).scale *= 1.55
	c.connect("died", Callable(self, "_on_champion_died"))
	hud.call("announce", "ЧЕМПИОН ЗВЕРЯ", "Убей его ради трофея", 2.0)


func _on_champion_died() -> void:
	var tro: Dictionary = progress.get("trophies")
	tro[str(boss_tier)] = int(tro.get(str(boss_tier), 0)) + 1
	progress.call("add_mats_bonus", {"steel": 3, "ash": 1})
	hud.call("notify", "Чемпион повержен: трофей, 3 стали, 1 пепел", Color(1.0, 0.8, 0.4))


# ---------- vault, run saving ----------

func start_vault() -> void:
	if int(progress.get("vault_keys")) <= 0:
		return
	progress.set("vault_keys", int(progress.get("vault_keys")) - 1)
	progress.call("save_game")
	mode = "treasure"
	_leave_camp()
	in_camp = false
	hud.set("interact_label", "")
	_teleport(ARENA_START, Vector3.ZERO, 13.4)
	player.call("heal_full")
	power_wave = maxi(1, int(progress.get("best_wave")))
	to_spawn = 0
	boss_pending = false
	cleared_timer = -1.0
	intro = 0.0
	vault = TreasureScript.new()
	vault.call("setup", player, power_wave)
	vault.connect("finished", Callable(self, "_on_vault_done"))
	add_child(vault)
	hud.call("announce", "СОКРОВИЩНИЦА ТРИКСТЕРА", "Лови бесов-ключников! 60 секунд", 2.5)


func _on_vault_done(caught: int) -> void:
	hud.set("boss_name", "")
	hud.call("announce", "ПОЙМАНО %d / 3" % caught, "Собери добычу и возвращайся", 3.0)
	hud.set("choice_text", "В ЛАГЕРЬ")
	hud.set("wave_choice", true)


func _later() -> void:
	if mode != "treasure":
		var next := wave if mode == "boss" else wave + 1
		var d := deal.duplicate(true)
		progress.set("run", {"mode": mode, "wave": next, "deal": d})
		progress.call("save_game")
	go_to_camp()
	hud.call("notify", "Забег сохранён — продолжишь при следующем входе", Color(1.0, 0.8, 0.4))


func _run_text(r: Dictionary) -> String:
	var t := ""
	match String(r.get("mode", "")):
		"story":
			t = "Суд демонов, волна %d" % int(r["wave"])
		"abyss":
			t = "Бездна, уровень %d" % int(r["wave"])
		"boss":
			t = "Вызов: %s" % BOSS_NAMES[int(r["wave"]) % BOSS_NAMES.size()]
	var d: Dictionary = r.get("deal", {})
	match String(d.get("type", "")):
		"beast":
			t += ".\nВпереди чемпион Зверя. Награда — трофей кузнеца"
		"queen":
			t += ".\nДействует сделка Королевы: осталось волн %d" % int(d.get("waves", 0))
		"trick":
			t += ".\nТрикстер обещал два сундука после волны"
	return t


func _resume_run(i: int) -> void:
	var r: Dictionary = progress.get("run")
	if i != 0 or r.is_empty():
		return
	mode = String(r["mode"])
	var d: Dictionary = r.get("deal", {})
	progress.set("run", {})
	hud.set("goal_text", "")
	in_camp = false
	hud.set("interact_label", "")
	_teleport(ARENA_START, Vector3.ZERO, 13.4)
	player.call("heal_full")
	deal = d
	_start_wave(int(r["wave"]))


func _record_hall() -> void:
	if mode == "abyss":
		return
	var h: Dictionary = progress.get("hall")
	var key := str(boss_tier)
	var rec: Dictionary = h.get(key, {})
	if rec.is_empty():
		var sets := []
		for sid in Items.SETS:
			if int(progress.call("set_count", sid)) >= 3:
				sets.append(String(Items.SETS[sid]["name"]))
		rec = {"skill": String(Items.SKILLS[String(progress.get("skill"))][0]), "sets": ", ".join(PackedStringArray(sets)), "time": wave_time}
	else:
		rec["time"] = minf(float(rec.get("time", 1e9)), wave_time)
	if int(player.get("block_count")) >= 3 and not bool(rec.get("purple", false)):
		rec["purple"] = true
		hud.call("notify", "Зал трофеев: пламя «%s» стало фиолетовым" % BOSS_NAMES[boss_tier], Color(0.8, 0.55, 1.0))
	h[key] = rec
	progress.call("mark_dirty")


func _mmss(t: float) -> String:
	if t > 1e8:
		return "—"
	return "%d:%02d" % [int(t) / 60, int(t) % 60]


func _on_goal_done(text: String) -> void:
	hud.call("announce", "ЦЕЛЬ ДОСТИГНУТА", text, 3.0)


func _on_codex_up(a: String, old_v: float, new_v: float) -> void:
	# outside the menus: a big banner in the middle of the screen
	if bool(menus.call("is_open")) or not Items.ASPECTS.has(a):
		return
	var nm := String(Items.ASPECTS[a][0])
	if old_v < 0.0:
		hud.call("announce", "НОВЫЙ АСПЕКТ: %s" % nm, "в Кодексе — %s из %s" % [Items.aspect_num(a, new_v), Items.aspect_num(a, Items.aspect_max(a))], 3.0)
	else:
		hud.call("announce", "АСПЕКТ УСИЛЕН: %s" % nm, "%s → %s" % [Items.aspect_num(a, old_v), Items.aspect_num(a, new_v)], 3.0)


func _on_learned(aspect: String) -> void:
	var v := float((progress.get("codex") as Dictionary)[aspect])
	hud.call("notify", "Кодекс: «%s» — %s из %s" % [Items.ASPECTS[aspect][0], Items.aspect_num(aspect, v), Items.aspect_num(aspect, Items.aspect_max(aspect))], Items.ASPECT_COLOR)


func _on_summon(at: Vector3) -> void:
	# a boss calls two helpers out of the floor beside it
	if get_tree().get_nodes_in_group("mobs").size() >= MAX_ALIVE:
		return
	for i in range(2):
		var off := Vector3(randf_range(-2.5, 2.5), 0, randf_range(-2.5, 2.5))
		var p := at + off
		var flat := Vector2(p.x, p.z).limit_length(12.5)
		_spawn_mob(false, Vector3(flat.x, 0, flat.y))


# ---------- camp / arena flow ----------

func _set_world(camp_on: bool) -> void:
	# Only the place the hero is in runs and draws: the camp sleeps during fights
	# (NPC animations, fires, the enchantress's spell timer), the arena sleeps in the camp.
	camp.visible = camp_on
	camp.process_mode = Node.PROCESS_MODE_INHERIT if camp_on else Node.PROCESS_MODE_DISABLED
	arena.visible = not camp_on
	arena.process_mode = Node.PROCESS_MODE_DISABLED if camp_on else Node.PROCESS_MODE_INHERIT


func _teleport(pos: Vector3, center: Vector3, radius: float) -> void:
	_set_world(center.distance_to(CampScript.CENTER) < 1.0)
	player.set("area_center", center)
	player.set("area_radius", radius)
	player.global_position = pos
	player.velocity = Vector3.ZERO
	player.reset_physics_interpolation()
	var cloth = player.get("cloth")
	if cloth != null:
		cloth.call("request_reset", 0.2)
	pet.global_position = pos + Vector3(0.9, 0, 0.8)
	pet.reset_physics_interpolation()
	_camera_ready = false


func go_to_camp(first := false) -> void:
	_collect_leftover_loot()
	for m in mobs_root.get_children():
		m.queue_free()
	if is_instance_valid(vault):
		vault.queue_free()
	if nopot_run:
		nopot_run = false
		player.set("potions", saved_potions)
	deal = {}
	champion_pending = false
	camp.call("refresh_hall", progress.get("hall"))
	hud.set("goal_text", String(progress.call("goal_text")))
	to_spawn = 0
	boss_pending = false
	hud.set("boss_name", "")
	intro = 0.0
	cleared_timer = -1.0
	in_camp = true
	hud.set("wave_choice", false)
	_teleport(CampScript.CENTER + Vector3(0, 0.1, 4.0), CampScript.CENTER, CampScript.RADIUS)
	player.call("heal_full")
	if not first:
		hud.call("announce", "ЛАГЕРЬ", "Кузница, зачарование и портал на арену", 2.5)


func enter_abyss() -> void:
	if int(progress.get("best_wave")) < ABYSS_UNLOCK:
		hud.call("notify", "Бездна откроется после победы над боссом %d-й волны" % ABYSS_UNLOCK, Color(1.0, 0.5, 0.3))
		return
	mode = "abyss"
	_leave_camp()
	in_camp = false
	hud.set("interact_label", "")
	_teleport(ARENA_START, Vector3.ZERO, 13.4)
	player.call("heal_full")
	_start_wave(int(progress.get("abyss_depth")))


func _leave_camp() -> void:
	progress.set("run", {})
	hud.set("goal_text", "")


func enter_arena() -> void:
	mode = "story"
	_leave_camp()
	in_camp = false
	hud.set("interact_label", "")
	_teleport(ARENA_START, Vector3.ZERO, 13.4)
	player.call("heal_full")
	_start_wave(int(progress.get("wave")))


func _next_wave() -> void:
	if not in_camp and hud.get("wave_choice"):
		_continue()


func _interact() -> void:
	if not in_camp:
		return
	var st: Array = camp.call("station_at", player.global_position)
	if st.is_empty():
		return
	match String(st[0]):
		"smith":
			_open_menu("smith")
		"ench":
			camp.call("greet", "ench")
			_open_menu("ench")
		"portal":
			enter_arena()
		"abyss":
			enter_abyss()
		"kit":
			_open_menu("arsenal")
		"bosses":
			_open_menu("bosses")
		"hall":
			_open_menu("hall")
		"stash":
			_open_menu("stash")


func _open_menu(which: String) -> void:
	if bool(player.get("dead")) or menus.call("is_open"):
		return
	if which != "char" and not in_camp:
		return
	hud.call("reset_input")
	player.set("touch_move", Vector2.ZERO)
	menus.call("open", which)


func _on_loot(kind: String, amount: int, rarity: int) -> void:
	if kind == "gold":
		progress.call("add_gold", amount)
		return
	var bag_full: bool = (progress.get("bag") as Array).size() >= ProgressScript.BAG_SIZE
	var it: Dictionary = progress.call("new_item", rarity, maxi(1, power_wave))
	var txt := "%s: %s" % [Items.RARITY_NAMES[rarity], Items.display_name(it)]
	if bag_full:
		txt += " (сумка полна — разобрано)"
	hud.call("notify", txt, Items.RARITY_COLORS[rarity])


var _weapon_key := ""


func _on_progress_changed() -> void:
	player.call("apply_stats", progress.call("stats"))
	player.set("aspects", progress.call("aspects"))
	player.set("rune_c", progress.get("rune_c"))
	player.set("rune_e", progress.get("rune_e"))
	player.set("uniques", progress.call("uniques"))
	player.set("skill_id", String(progress.get("skill")))
	hud.set("skill_name", String(Items.SKILLS[String(progress.get("skill"))][0]))
	hud.set("skill_id", String(progress.get("skill")))
	var look: Dictionary = Items.weapon_look((progress.get("equipped") as Dictionary).get("weapon"))
	var wkey := "%s|%s" % [look["kind"], look["glow"]]
	if wkey != _weapon_key:
		# rebuild the weapon model only when it really changes (not on every coin)
		_weapon_key = wkey
		player.call("set_weapon", String(look["kind"]), look["glow"])
	var lvl := int(progress.get("level"))
	hud.set("level", lvl)
	hud.set("points", int(progress.get("points")))
	hud.set("xp_frac", float(progress.get("xp")) / float(ProgressScript.xp_needed(lvl)))
	hud.queue_redraw()


func _on_leveled(lvl: int) -> void:
	player.call("heal_full")
	hud.call("announce", "УРОВЕНЬ %d" % lvl, "+%d очков характеристик — нажми ГЕРОЙ" % ProgressScript.POINTS_PER_LEVEL, 2.8)


func _on_player_died() -> void:
	if nopot_run and is_instance_valid(boss) and boss.is_in_group("mobs"):
		var np: Dictionary = progress.get("nopot")
		var rec: Dictionary = np.get(str(boss_tier), {})
		var left := float(boss.get("hp")) / maxf(float(boss.get("max_hp")), 1.0)
		rec["best"] = minf(float(rec.get("best", 1.0)), left)
		np[str(boss_tier)] = rec
		progress.call("save_game")
		hud.call("notify", "Без зелий: у босса осталось %d%%" % int(round(left * 100.0)), Color(1.0, 0.7, 0.4))
	hud.call("announce", "ТЫ ПАЛ", "Очнёшься в лагере. Волна %d ждёт" % wave, 3.0)
	arena.call("council_cheer")
	# no "get up" button: the hero wakes up in the camp after a short pause
	await get_tree().create_timer(3.5).timeout
	if bool(player.get("dead")):
		player.call("toggle_death")
	go_to_camp()


func _on_player_revived() -> void:
	pass


func _physics_process(delta: float) -> void:
	# Joystick is screen-relative, so turn it with the camera.
	var mv: Vector2 = hud.get("move_vector")
	player.set("touch_move", Vector2(mv.x * cos(cam_yaw) + mv.y * sin(cam_yaw), -mv.x * sin(cam_yaw) + mv.y * cos(cam_yaw)))
	if bool(player.get("dead")):
		return
	if in_camp:
		var st: Array = camp.call("station_at", player.global_position)
		var label := ""
		if not st.is_empty():
			label = String(st[2])
			if st[0] == "portal":
				label += " · ВОЛНА %d" % int(progress.get("wave"))

			elif st[0] == "abyss":
				label += (" · УР. %d" % int(progress.get("abyss_depth"))) if int(progress.get("best_wave")) >= ABYSS_UNLOCK else " · ЗАКРЫТО"
		if String(hud.get("interact_label")) != label:
			hud.set("interact_label", label)
			hud.queue_redraw()
		return
	if mode == "treasure":
		return
	if intro > 0.0:
		intro -= delta
		return
	wave_time += delta
	var alive := get_tree().get_nodes_in_group("mobs").size()
	if is_instance_valid(boss) and boss.is_in_group("mobs"):
		hud.set("boss_frac", float(boss.get("hp")) / maxf(float(boss.get("max_hp")), 1.0))
		hud.set("boss_poise", float(boss.get("poise")) / 100.0)
		var ht = boss.get("heat")
		hud.set("boss_heat", float(ht) / 100.0 if ht != null else -1.0)
	if to_spawn == 0 and boss_pending and alive <= 3:
		boss_pending = false
		_spawn_mob(true)
		hud.call("announce", String(boss.get("boss_name")).to_upper(), "Вышел на суд", 2.2)
		return
	if champion_pending and to_spawn > 0 and spawn_timer <= 0.05:
		champion_pending = false
		_spawn_champion()
	if to_spawn > 0:
		spawn_timer -= delta
		if spawn_timer <= 0.0 and (not mob_limit or alive < MAX_ALIVE):
			_spawn_mob()
			to_spawn -= 1
			spawn_timer = SPAWN_GAP if mob_limit else 0.35
	elif alive == 0 and not boss_pending:
		if cleared_timer < 0.0:
			cleared_timer = CHOICE_WAIT
			if mode == "boss":
				hud.call("announce", "БОСС ПОВЕРЖЕН", "Ещё раз или в лагерь?", 2.6)
				hud.set("choice_text", "ЕЩЁ РАЗ")
			elif mode == "abyss":
				progress.set("abyss_depth", wave + 1)
				progress.set("abyss_best", maxi(int(progress.get("abyss_best")), wave))
				var times: Dictionary = progress.get("abyss_times")
				var key := str(wave)
				var best_t := float(times.get(key, 1e9))
				if wave_time < best_t:
					times[key] = snappedf(wave_time, 0.1)
					best_t = wave_time
				hud.call("announce", "УРОВЕНЬ %d · %s" % [wave, _mmss(wave_time)], "Рекорд глубины %d · лучшее время %s" % [int(progress.get("abyss_best")), _mmss(best_t)], 3.0)
				hud.set("choice_text", "ГЛУБЖЕ: УРОВЕНЬ %d" % (wave + 1))
				progress.call("add_mats_bonus", {"iron": 6, "steel": 2, "ash": 1 if wave_time < 120.0 else 0})
				if randf() < 0.45:
					hud.call("notify", "Камень: " + String(progress.call("random_gem", 1 if randf() < 0.25 else 0)), Color(0.75, 0.9, 1.0))
			else:
				progress.set("wave", wave + 1)
				progress.set("best_wave", maxi(int(progress.get("best_wave")), wave))
				hud.call("announce", "ВОЛНА %d ПРОЙДЕНА" % wave, "Дальше или в лагерь?", 2.6)
				progress.call("add_mats_bonus", {"iron": 2 + wave / 3, "steel": 1 if wave % 5 == 0 else 0})
				if randf() < 0.25:
					hud.call("notify", "Камень: " + String(progress.call("random_gem", 0)), Color(0.75, 0.9, 1.0))
				hud.set("choice_text", "ДАЛЬШЕ: ВОЛНА %d" % (wave + 1))
			progress.call("save_game")
			hud.set("next_wave", wave + 1)
			_resolve_deal_on_clear()
			if had_boss and mode != "boss" and deal.is_empty():
				_offer_deal()
			hud.set("wave_choice", true)
			hud.queue_redraw()
			arena.call("council_cheer")
		else:
			cleared_timer -= delta
			if cleared_timer <= 0.0:
				_continue()


func _process(delta: float) -> void:
	if tap_ring != null and tap_ring_t > 0.0:
		tap_ring_t -= delta
		var k := clampf(tap_ring_t / 0.5, 0.0, 1.0)
		tap_ring.scale = Vector3.ONE * (0.6 + 0.8 * (1.0 - k))
		tap_mat.albedo_color.a = 0.8 * k
		if tap_ring_t <= 0.0:
			tap_ring.visible = false
	if pending_run_prompt and not get_tree().paused and not bool(menus.call("is_open")):
		pending_run_prompt = false
		_ask("ПРОДОЛЖИТЬ ЗАБЕГ?", _run_text(progress.get("run")), ["Продолжить", "Позже (останусь в лагере)"], _resume_run)
	if mode == "treasure" and is_instance_valid(vault) and not bool(vault.get("done")):
		hud.set("boss_name", "Сокровищница · пойманы %d / 3" % int(vault.get("caught")))
		hud.set("boss_frac", float(vault.get("time_left")) / 60.0)
	var target: Vector3 = player.get_global_transform_interpolated().origin
	var size := 3.8 if bool(hud.get("zoomed")) else 9.5
	if intro > 0.0 and not bool(player.get("dead")):
		# Wave intro: show the demon council above the north gate.
		target = arena.get("council_focus")
		size = 19.0
	_camera_target = _camera_target.lerp(target, 1.0 - exp(-(4.0 if intro > 0.0 else 30.0) * delta)) if _camera_ready else target
	_camera_ready = true
	_position_camera(_camera_target)
	camera.size = lerpf(camera.size, size, 1.0 - exp(-5.0 * delta))
	hud.set("hp", player.get("hp"))
	hud.set("max_hp", player.get("max_hp"))
	hud.set("barrier_frac", float(player.get("barrier")) / maxf(float(player.get("max_hp")), 1.0))
	hud.set("dash_cd", float(player.get("dash_cd")) / maxf(float(player.get("dash_cd_max")), 0.1))
	hud.set("rune_frac", float(player.get("rune_charge")) / 100.0)
	hud.set("rune_fx", String(player.get("rune_e")))
	var sk := String(player.get("skill_id"))
	var skmax: float = float(Items.SKILLS[sk][2]) * (0.7 if (player.get("aspects") as Dictionary).has("skill_power") else 1.0)
	hud.set("skill_cd", float(player.get("skill_cd")) / skmax)
	hud.queue_redraw()
	hud.set("potions", player.get("potions"))
	hud.set("gold", player.get("gold"))
	hud.set("items", player.get("items"))
	hud.set("movement_speed", player.get("movement_speed"))
	hud.set("wave_line", "Волна %d  |  Демонов: %d  |  Убито: %d" % [wave, get_tree().get_nodes_in_group("mobs").size() + to_spawn, killed])
	if bool(hud.get("dead")) != bool(player.get("dead")):
		hud.set("dead", player.get("dead"))
		hud.queue_redraw()
	var names := {"idle": "Ожидание", "walk": "Ходьба", "run": "Бег"}
	var actions := {"slash1": "Удар 1", "slash2": "Удар 2", "slash3": "Удар 3", "heavy": "Тяжёлый удар", "drink": "Питьё зелья", "death": "Смерть", "block": "Блок щитом", "hit": "Получил удар"}
	var act: String = String(player.get("action"))
	var label: String = actions.get(act.get_slice("_", 0) if act.begins_with("slash") else act, names.get(player.get("locomotion"), "Ожидание"))
	if act.ends_with("_run") or act.ends_with("_walk"):
		label += " на ходу"
	hud.set("action_label", label)



func _toggle_zoom() -> void:
	pass # HUD owns toggle state; _process smoothly follows it.


var shake := 0.0


func shake_cam(amount: float) -> void:
	shake = maxf(shake, amount)


func _position_camera(target: Vector3) -> void:
	# Orbit around whatever the camera looks at (default: 45° from the south).
	var back := Vector3(sin(cam_yaw) * cos(cam_pitch), sin(cam_pitch), cos(cam_yaw) * cos(cam_pitch))
	if shake > 0.0:
		shake = maxf(0.0, shake - get_process_delta_time() * 1.6)
		target += Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * shake * 0.35
	camera.global_position = target + Vector3(0, 0.65, 0) + back * CAM_DIST
	camera.global_rotation = Vector3(-cam_pitch, cam_yaw, 0.0)


func _on_tap_ground(screen: Vector2) -> void:
	# a ray from the camera through the finger onto the floor; a demon under the finger is a target
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var o := cam.project_ray_origin(screen)
	var d := cam.project_ray_normal(screen)
	if absf(d.y) < 0.001:
		return
	var t := -o.y / d.y
	if t < 0.0:
		return
	var at := o + d * t
	var best: Node3D = null
	var best_px := 70.0
	for m in get_tree().get_nodes_in_group("mobs"):
		var n := m as Node3D
		if cam.is_position_behind(n.global_position):
			continue
		var sp := cam.unproject_position(n.global_position + Vector3(0, 0.9, 0))
		var px := sp.distance_to(screen)
		if px < best_px:
			best_px = px
			best = n
	player.call("tap_go", at, best)
	_tap_marker(best.global_position if best != null else at, best != null)


var tap_ring: MeshInstance3D
var tap_ring_t := 0.0
var tap_mat: StandardMaterial3D


func _tap_marker(at: Vector3, enemy: bool) -> void:
	if tap_ring == null:
		tap_ring = MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(1.0, 1.0)
		tap_ring.mesh = q
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		m.albedo_texture = load("res://assets/tex/glow.png") as Texture2D
		tap_ring.material_override = m
		tap_mat = m
		tap_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(tap_ring)
	tap_mat.albedo_color = Color(1.0, 0.25, 0.1, 0.9) if enemy else Color(1.0, 0.8, 0.4, 0.7)
	tap_ring.global_position = Vector3(at.x, 0.05, at.z)
	tap_ring.visible = true
	tap_ring_t = 0.5


func _on_camera_drag(rel: Vector2) -> void:
	cam_yaw = wrapf(cam_yaw - rel.x * 0.006, -PI, PI)
	cam_pitch = clampf(cam_pitch + rel.y * 0.004, deg_to_rad(20.0), deg_to_rad(80.0))


func _on_camera_reset() -> void:
	cam_yaw = 0.0
	cam_pitch = deg_to_rad(45.0)


func _toggle_pixel() -> void:
	$PixelLayer/PixelRect.visible = not $PixelLayer/PixelRect.visible
