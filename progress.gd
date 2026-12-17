extends Node
## Hero progression: level, experience, attribute points, gold, materials, bag and equipped gear.
## Saved to user://save.json after every change that matters.

signal changed
signal leveled(level: int)
signal learned(aspect: String)
signal codex_up(aspect: String, old_value: float, new_value: float)   # old < 0 = new aspect
signal goal_done(text: String)

const Items := preload("res://items.gd")
const SAVE_PATH := "user://save.json"
const BAG_SIZE := 40
const POINTS_PER_LEVEL := 5
const MAX_LEVEL := 60

var level := 1
var xp := 0
var points := 0
var attrs := {"str": 10, "dex": 10, "vit": 10, "int": 10}
var gold := 0
var mats := {"iron": 0, "steel": 0, "ash": 0}
var bag: Array = []
var equipped := {}
var next_id := 1
var wave := 1          # next wave the portal sends you to
var best_wave := 0
var codex := {}        # learned legendary aspects: id -> best strength found
var skill := "whirl"
var abyss_depth := 1
var abyss_best := 0
var story_done := false
# test kits in the camp armoury: ready builds to switch between with one tap
var kit := ""              # "", "ice", "ash"
var trophies := {}         # boss tier -> count, traded at the boss altar
var loadouts := {}         # "clear"/"boss" -> {"gear": {slot: item id}, "skill": id}
var abyss_times := {}      # depth -> best seconds
var vault_keys := 0        # Trickster vault keys
var goal := {}             # personal hunt: {"kind": "unique", "uid"} or {"kind": "nopot", "tier"}
var nopot := {}            # tier -> {"best": boss health left (0..1), "done": bool}
var hall := {}             # tier -> {"skill", "sets", "time", "purple"}
var run := {}              # a run paused between fights
var stash: Array = []      # the chest in the camp
var gems := {}             # "ruby:0" -> count (0 cracked, 1 clean, 2 flawless)
var runes := {"guard": true, "verdict": true}
var rune_c := "guard"      # condition rune
var rune_e := "verdict"    # effect rune
const STASH_SIZE := 100
var own_gear := {}         # what you wore before putting on a kit
var own_skill := "whirl"
const KIT_ORDER := ["", "ice", "ash"]
const KIT_NAMES := {"": "СВОИ ВЕЩИ", "ice": "ЛЕДЯНОЙ СТРАЖ", "ash": "ПЕПЕЛЬНЫЙ НАЛЁТЧИК"}


# Saving: gameplay changes (xp, gold, drops) only mark the progress dirty; it is written after a
# short delay, and at once when the app goes to the background or is closed.
const SAVE_DELAY := 2.0
var dirty := false
var save_timer := 0.0


func mark_dirty() -> void:
	if not dirty:
		dirty = true
		save_timer = SAVE_DELAY


func flush() -> void:
	if dirty:
		save_game()


func _process(delta: float) -> void:
	if dirty:
		save_timer -= delta
		if save_timer <= 0.0:
			save_game()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_APPLICATION_FOCUS_OUT \
			or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		flush()


var bow_gift := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS   # keep the save timer running while menus pause the game
	if not load_game():
		_new_game()
	if not bow_gift:
		# v0.72: one plain bow in the bag so the new weapon can be tried right away
		bow_gift = true
		var bow := Items.make_item("weapon", 1, maxi(1, level), _id())
		Items.make_bow(bow)
		bag.append(bow)
		mark_dirty()


func _new_game() -> void:
	for s in Items.SLOTS:
		equipped[s] = null
	var sword := Items.make_item("weapon", 0, 1, _id())
	sword["name"] = "Ржавый Меч"
	sword["affixes"] = [{"k": "str", "v": 3.0}]
	var shield := Items.make_item("shield", 0, 1, _id())
	shield["name"] = "Деревянный Щит"
	shield["affixes"] = [{"k": "vit", "v": 3.0}]
	equipped["weapon"] = sword
	equipped["shield"] = shield
	save_game()


func _id() -> int:
	next_id += 1
	return next_id - 1


# ---------- experience ----------

static func xp_needed(l: int) -> int:
	return int(50.0 * pow(1.2, float(l - 1)))


func add_xp(n: int) -> void:
	if level >= MAX_LEVEL:
		return
	xp += n
	var up := false
	while level < MAX_LEVEL and xp >= xp_needed(level):
		xp -= xp_needed(level)
		level += 1
		points += POINTS_PER_LEVEL
		up = true
	mark_dirty()
	if up:
		leveled.emit(level)
	changed.emit()


func spend_point(attr: String) -> void:
	if points <= 0 or not attrs.has(attr):
		return
	points -= 1
	attrs[attr] = int(attrs[attr]) + 1
	save_game()
	changed.emit()


func add_gold(n: int) -> void:
	gold += int(round(float(n) * (1.0 + float(stats()["gold"]) / 100.0)))
	mark_dirty()
	changed.emit()


# ---------- items ----------

func new_item(rarity: int, ilvl: int) -> Dictionary:
	var it: Dictionary
	if rarity == Items.SET_RARITY or rarity == Items.RELIC_RARITY:
		var ids := []
		for sid in Items.SETS:
			if bool(Items.SETS[sid].get("relic", false)) == (rarity == Items.RELIC_RARITY):
				ids.append(sid)
		var pick := String(ids[randi() % ids.size()])
		var slots := Items.set_slots(pick)
		it = Items.make_set_item(pick, String(slots[randi() % slots.size()]), ilvl, _id())
	else:
		it = Items.make_item(Items.random_slot(), rarity, ilvl, _id())
	if bag.size() >= BAG_SIZE:
		# bag full: the drop is broken down straight away (same rules as manual salvage)
		_break_down(it)
	else:
		bag.append(it)
	mark_dirty()
	changed.emit()
	return it


func equip(it: Dictionary) -> void:
	var i := bag.find(it)
	if i < 0 or kit != "":
		return
	var slot := String(it["slot"])
	var old = equipped.get(slot)
	bag.remove_at(i)
	equipped[slot] = it
	if old != null:
		bag.insert(i, old)
	save_game()
	changed.emit()


func unequip(slot: String) -> void:
	var it = equipped.get(slot)
	if it == null or bag.size() >= BAG_SIZE or kit != "":
		return
	equipped[slot] = null
	bag.append(it)
	save_game()
	changed.emit()


func is_equipped(it: Dictionary) -> bool:
	for s in equipped:
		if equipped[s] == it:
			return true
	return false


func toggle_lock(it: Dictionary) -> void:
	# a locked item is never salvaged: not by hand, not by bulk salvage
	it["locked"] = not bool(it.get("locked", false))
	save_game()
	changed.emit()


func salvage(it: Dictionary) -> Dictionary:
	var i := bag.find(it)
	if i < 0 or bool(it.get("locked", false)):
		return {}
	bag.remove_at(i)
	var y := _break_down(it)
	save_game()
	changed.emit()
	return y


func _break_down(it: Dictionary) -> Dictionary:
	# the one salvage rule for manual, bulk and full-bag salvage: materials + learn the aspect
	var y := Items.salvage_yield(it)
	_add_mats(y)
	_learn(it)
	for g in it.get("gems", []):   # stones come back out whole
		gems[String(g)] = int(gems.get(String(g), 0)) + 1
	return y


func _learn(it: Dictionary) -> void:
	var a := String(it.get("aspect", ""))
	if a == "" or not Items.ASPECTS.has(a) or bool(it.get("kit", false)):
		return
	var v := float(it.get("av", Items.aspect_mid(a)))
	if codex.has(a) and float(codex[a]) >= v:
		return
	var old := float(codex[a]) if codex.has(a) else -1.0
	codex[a] = v
	learned.emit(a)
	codex_up.emit(a, old, v)
	if String(goal.get("kind", "")) == "aspect" and String(goal.get("id", "")) == a and v >= Items.aspect_max(a):
		goal = {}
		Items.hunt = ""
		goal_done.emit("Охота завершена: «%s» на максимуме" % Items.ASPECTS[a][0])


func codex_gain(it: Dictionary) -> int:
	# 2 = a new aspect for the codex, 1 = stronger than the codex, 0 = nothing new
	var a := String(it.get("aspect", ""))
	if a == "" or not Items.ASPECTS.has(a) or bool(it.get("kit", false)):
		return 0
	if not codex.has(a):
		return 2
	return 1 if float(it.get("av", 0.0)) > float(codex[a]) else 0


func aspect_note(it: Dictionary) -> String:
	var a := String(it.get("aspect", ""))
	if a == "" or not Items.ASPECTS.has(a):
		return ""
	var v := float(it.get("av", Items.aspect_mid(a)))
	var lines := []
	match codex_gain(it):
		2:
			lines.append("Новый аспект для Кодекса — разбери у кузнеца")
		1:
			lines.append("Улучшит Кодекс: %s → %s" % [Items.aspect_num(a, float(codex[a])), Items.aspect_num(a, v)])
		_:
			if not bool(it.get("kit", false)):
				lines.append("В Кодексе уже есть %s" % Items.aspect_num(a, float(codex[a])))
	# the same aspect twice: only the strongest copy works
	var win = _aspect_winner(a)
	if win != null and win != it and equipped.values().has(it):
		lines.append("Дубликат: не действует, сильнее на «%s»" % Items.display_name(win))
	return "\n".join(lines)


func _aspect_winner(a: String):
	var best = null
	for slot in Items.SLOTS:
		var it = equipped.get(slot)
		if it != null and String(it.get("aspect", "")) == a:
			if best == null or float(it.get("av", 0.0)) > float(best.get("av", 0.0)):
				best = it
	return best


func aspects() -> Dictionary:
	# id -> strength; the same aspect on two items gives only the strongest
	var out := {}
	for slot in equipped:
		var it = equipped[slot]
		if it != null and String(it.get("aspect", "")) != "":
			var a := String(it["aspect"])
			out[a] = maxf(float(out.get(a, 0.0)), float(it.get("av", Items.aspect_mid(a))))
	# set mechanics switch on with the first set bonus (3 pieces)
	for sid in Items.SETS:
		if Items.SETS[sid].has("mech") and set_count(sid) >= int(Items.set_tiers(sid)[0]):
			var m := String(Items.SETS[sid]["mech"])
			out[m] = maxf(float(out.get(m, 0.0)), 60.0 if m == "shatter" else 1.0)
	return out


func set_hunt(a: String) -> void:
	if String(goal.get("kind", "")) == "aspect" and String(goal.get("id", "")) == a:
		goal = {}
		Items.hunt = ""
	else:
		goal = {"kind": "aspect", "id": a}
		Items.hunt = a
	save_game()
	changed.emit()


func imprint(it: Dictionary, aspect: String) -> bool:
	if not codex.has(aspect) or String(it.get("set", "")) != "":
		return false
	var c := Items.aspect_cost(it)
	if not can_pay(c):
		return false
	_pay(c)
	it["aspect"] = aspect
	it["av"] = float(codex[aspect])
	save_game()
	changed.emit()
	return true


func next_kit() -> String:
	return KIT_ORDER[(KIT_ORDER.find(kit) + 1) % KIT_ORDER.size()]


func switch_kit() -> String:
	# own gear -> Ice Guardian -> Ash Raider -> own gear. Kit items are made fresh at your best
	# wave and are not kept: taking a kit off brings back exactly what you wore.
	var to := next_kit()
	if kit == "":
		own_gear = equipped.duplicate()
		own_skill = skill
	if to == "":
		equipped = own_gear.duplicate()
		skill = own_skill
		own_gear = {}
	else:
		var il := maxi(1, best_wave)
		var eq := {}
		for s in Items.SLOTS:
			eq[s] = null
		var sid := "frost" if to == "ice" else "flame"
		for s in ["helm", "chest", "shoulders", "boots", "shield"]:
			eq[s] = Items.make_set_item(sid, s, il, _id())
		var leg := Items.make_item("gloves", 3, il, _id())
		leg["aspect"] = "frost_block" if to == "ice" else "fire_trail"
		leg["av"] = Items.aspect_mid(String(leg["aspect"]))
		eq["gloves"] = leg
		var wpn := Items.make_item("weapon", 3, il, _id())
		wpn["aspect"] = "thorns" if to == "ice" else "skill_power"
		wpn["av"] = Items.aspect_mid(String(wpn["aspect"]))
		eq["weapon"] = wpn
		for s in ["belt", "ring", "amulet"]:
			eq[s] = Items.make_item(s, 2, il, _id())
		for s in eq:
			if eq[s] != null:
				eq[s]["kit"] = true
		equipped = eq
		skill = "frostnova" if to == "ice" else "firewave"
	kit = to
	save_game()
	changed.emit()
	return to


# ---------- uniques, trophies, loadouts ----------

func uniques() -> Dictionary:
	var out := {}
	for slot in equipped:
		var it = equipped[slot]
		if it != null and String(it.get("unique", "")) != "":
			out[String(it["unique"])] = float(it.get("uv", 1.0))
	return out


func new_id() -> int:
	return _id()


func add_item(it: Dictionary) -> void:
	if bag.size() >= BAG_SIZE:
		_break_down(it)
	else:
		bag.append(it)
	mark_dirty()
	changed.emit()


func add_unique(uid: String, ilvl: int) -> Dictionary:
	var it := Items.make_unique(uid, ilvl, _id())
	if String(goal.get("kind", "")) == "unique" and String(goal.get("uid", "")) == uid:
		goal = {}
		goal_done.emit("Цель достигнута: " + String(it["name"]))
	if bag.size() >= BAG_SIZE:
		_break_down(it)
	else:
		bag.append(it)
	mark_dirty()
	changed.emit()
	return it


func boss_reward(tier: int, ilvl: int) -> Dictionary:
	# every win: a trophy of this boss; 35%: one of its unique items straight away
	var key := str(tier)
	trophies[key] = int(trophies.get(key, 0)) + 1
	random_gem(1 if tier < 3 else 2)
	if randf() < 0.5:
		var r := add_rune_for(tier)
		if r != "":
			goal_done.emit("Новая руна: «%s» — поставь её во вкладке «Умения»" % Items.RUNES[r][0])
	var got := {}
	if randf() < 0.35:
		var pool := Items.uniques_of(tier)
		got = add_unique(String(pool[randi() % pool.size()]), ilvl)
	mark_dirty()
	changed.emit()
	return got


func trade_trophies(tier: int, uid: String, ilvl: int) -> Dictionary:
	var key := str(tier)
	if int(trophies.get(key, 0)) < Items.TROPHY_PRICE:
		return {}
	trophies[key] = int(trophies[key]) - Items.TROPHY_PRICE
	var it := add_unique(uid, ilvl)
	save_game()
	return it


func stash_move(it: Dictionary) -> void:
	var i := bag.find(it)
	if i >= 0:
		if stash.size() >= STASH_SIZE:
			return
		bag.remove_at(i)
		stash.append(it)
	else:
		var j := stash.find(it)
		if j < 0 or bag.size() >= BAG_SIZE:
			return
		stash.remove_at(j)
		bag.append(it)
	save_game()
	changed.emit()


# ---------- runes ----------

func set_rune(id: String) -> void:
	if not runes.has(id):
		return
	if String(Items.RUNES[id][1]) == "cond":
		rune_c = id
	else:
		rune_e = id
	save_game()
	changed.emit()


func add_rune_for(tier: int) -> String:
	# a boss drops one of its own runes first, then any rune still missing
	var mine := []
	var rest := []
	for r in Items.RUNES:
		if runes.has(r):
			continue
		if int(Items.RUNES[r][3]) == tier:
			mine.append(r)
		else:
			rest.append(r)
	var pool := mine if not mine.is_empty() else rest
	if pool.is_empty():
		return ""
	var r := String(pool[randi() % pool.size()])
	runes[r] = true
	mark_dirty()
	changed.emit()
	return r


# ---------- gems ----------

func add_gem(g: String, q: int, n := 1) -> void:
	var k := "%s:%d" % [g, q]
	gems[k] = int(gems.get(k, 0)) + n
	mark_dirty()
	changed.emit()


func random_gem(q: int) -> String:
	var ids: Array = Items.GEMS.keys()
	var g := String(ids[randi() % ids.size()])
	add_gem(g, q)
	return Items.gem_name(g, q)


func add_socket(it: Dictionary) -> bool:
	if int(it.get("sockets", 0)) >= Items.max_sockets(String(it["slot"])):
		return false
	var c := Items.socket_cost(it)
	if not can_pay(c):
		return false
	_pay(c)
	it["sockets"] = int(it.get("sockets", 0)) + 1
	save_game()
	changed.emit()
	return true


func gem_insert(it: Dictionary, key: String, idx := -1) -> bool:
	# into an empty socket, or (idx given) in place of a stone, which comes back whole
	var gl: Array = it.get("gems", [])
	if int(gems.get(key, 0)) <= 0:
		return false
	var replace := idx >= 0 and idx < gl.size()
	if not replace and gl.size() >= int(it.get("sockets", 0)):
		return false
	gems[key] = int(gems[key]) - 1
	if int(gems[key]) <= 0:
		gems.erase(key)
	if replace:
		var back := String(gl[idx])
		gems[back] = int(gems.get(back, 0)) + 1
		gl[idx] = key
	else:
		gl.append(key)
	it["gems"] = gl
	save_game()
	changed.emit()
	return true


func gem_extract(it: Dictionary, idx: int) -> void:
	# the enchantress takes stones out whole
	var gl: Array = it.get("gems", [])
	if idx < 0 or idx >= gl.size():
		return
	var key := String(gl[idx])
	gl.remove_at(idx)
	gems[key] = int(gems.get(key, 0)) + 1
	save_game()
	changed.emit()


func gem_combine(key: String) -> bool:
	# three equal stones -> one of the next quality
	var p := key.split(":")
	var q := int(p[1])
	if q >= 2 or int(gems.get(key, 0)) < 3:
		return false
	gems[key] = int(gems[key]) - 3
	if int(gems[key]) <= 0:
		gems.erase(key)
	add_gem(String(p[0]), q + 1)
	save_game()
	return true


func set_goal(g: Dictionary) -> void:
	goal = g
	Items.hunt = String(g.get("id", "")) if String(g.get("kind", "")) == "aspect" else ""
	save_game()
	changed.emit()


func goal_text() -> String:
	if goal.is_empty():
		return ""
	if String(goal.get("kind", "")) == "aspect":
		var a := String(goal["id"])
		var have := "ещё не изучен" if not codex.has(a) else "в Кодексе %s из %s" % [Items.aspect_num(a, float(codex[a])), Items.aspect_num(a, Items.aspect_max(a))]
		return "Охота: «%s» — %s · чаще на: %s" % [Items.ASPECTS[a][0], have, Items.SLOT_NAMES[String(Items.ASPECTS[a][4])]]
	if String(goal.get("kind", "")) == "unique":
		var uid := String(goal["uid"])
		var u: Array = Items.UNIQUES[uid]
		return "Цель: %s — чаще у босса «%s» (алтарь в лагере)" % [u[0], ["Привратник Бездны", "Пламенный Колдун", "Пожиратель Душ", "Архимаг Пустоты"][int(u[2])]]
	var t := int(goal["tier"])
	var rec: Dictionary = nopot.get(str(t), {})
	var bosses := ["Привратник Бездны", "Пламенный Колдун", "Пожиратель Душ", "Архимаг Пустоты", "Малгарот"]
	var best := "" if not rec.has("best") else " · лучшая попытка: у босса осталось %d%%" % int(round(float(rec["best"]) * 100.0))
	return "Цель: победить «%s» без зелий%s" % [bosses[t], best]


func add_mats_bonus(y: Dictionary) -> void:
	_add_mats(y)
	mark_dirty()
	changed.emit()


func _protected_ids() -> Dictionary:
	var ids := {}
	for k in loadouts:
		for s in loadouts[k].get("gear", {}):
			ids[int(loadouts[k]["gear"][s])] = true
	return ids


func save_loadout(name: String) -> void:
	if kit != "":
		return
	var g := {}
	for s in equipped:
		if equipped[s] != null:
			g[s] = int(equipped[s]["id"])
	loadouts[name] = {"gear": g, "skill": skill}
	save_game()
	changed.emit()


func wear_loadout(name: String) -> bool:
	if kit != "" or not loadouts.has(name):
		return false
	var all := bag.duplicate()
	for s in equipped:
		if equipped[s] != null:
			all.append(equipped[s])
	var by_id := {}
	for it in all:
		by_id[int(it["id"])] = it
	var g: Dictionary = loadouts[name]["gear"]
	for s in g:
		var it = by_id.get(int(g[s]))
		if it != null:
			equipped[s] = it
	var worn := {}
	for s in equipped:
		if equipped[s] != null:
			worn[int(equipped[s]["id"])] = true
	bag = []
	for it in all:
		if not worn.has(int(it["id"])):
			bag.append(it)
	var sk := String(loadouts[name].get("skill", skill))
	if Items.SKILLS.has(sk) and level >= int(Items.SKILLS[sk][3]):
		skill = sk
	save_game()
	changed.emit()
	return true


func set_skill(id: String) -> void:
	if Items.SKILLS.has(id) and level >= int(Items.SKILLS[id][3]):
		skill = id
		save_game()
		changed.emit()


var salvage_pick := [0, 1]   # rarities ticked for bulk salvage
var seen_mobs := {}           # demon variants already introduced
var tap_control := false      # control mode: tap to move instead of the joystick


func toggle_salvage_pick(r: int) -> void:
	if salvage_pick.has(r):
		salvage_pick.erase(r)
	else:
		salvage_pick.append(r)
	mark_dirty()
	changed.emit()


func salvage_up_to(max_rarity: int) -> int:
	var all := []
	for r in range(max_rarity + 1):
		all.append(r)
	return salvage_set(all)


func salvage_set(rarities: Array) -> int:
	var n := 0
	var keep := _protected_ids()
	for it in bag.duplicate():
		if int(it["rarity"]) in rarities and not keep.has(int(it["id"])) and not bool(it.get("locked", false)):
			bag.erase(it)
			_break_down(it)
			n += 1
	save_game()
	changed.emit()
	return n


func _add_mats(y: Dictionary) -> void:
	for k in y:
		mats[k] = int(mats.get(k, 0)) + int(y[k])


func can_pay(cost: Dictionary) -> bool:
	for k in cost:
		var have := gold if k == "gold" else int(mats.get(k, 0))
		if have < int(cost[k]):
			return false
	return true


func _pay(cost: Dictionary) -> void:
	for k in cost:
		if k == "gold":
			gold -= int(cost[k])
		else:
			mats[k] = int(mats[k]) - int(cost[k])


func upgrade(it: Dictionary) -> bool:
	if int(it["up"]) >= Items.MAX_UP:
		return false
	var c := Items.upgrade_cost(it)
	if not can_pay(c):
		return false
	_pay(c)
	it["up"] = int(it["up"]) + 1
	save_game()
	changed.emit()
	return true


func enchant_roll(it: Dictionary, index: int) -> Array:
	# Pays and returns two new affixes to choose from. Like Diablo 4, once an affix has been
	# enchanted only that one can be enchanted again on this item.
	if int(it["ench"]) >= 0 and int(it["ench"]) != index:
		return []
	var c := Items.enchant_cost(it)
	if not can_pay(c):
		return []
	_pay(c)
	it["ench"] = index
	it["ench_n"] = int(it["ench_n"]) + 1
	save_game()
	changed.emit()
	return Items.enchant_options(it, index)


func enchant_apply(it: Dictionary, index: int, choice: Dictionary) -> void:
	if not choice.is_empty():
		it["affixes"][index] = choice
	save_game()
	changed.emit()


# ---------- sets ----------

func set_count(sid: String) -> int:
	var n := 0
	for slot in equipped:
		var it = equipped[slot]
		if it != null and String(it.get("set", "")) == sid:
			n += 1
	return n


# ---------- derived stats ----------

func snapshot() -> Dictionary:
	# what the hero has right now: numbers, active aspects, uniques and set pieces
	var sets := {}
	for sid in Items.SETS:
		var n := set_count(sid)
		if n > 0:
			sets[sid] = n
	return {"stats": stats(), "aspects": aspects(), "uniques": uniques(), "sets": sets}


func preview(it: Dictionary, changes := {}) -> Dictionary:
	# the same snapshot as if `it` (with `changes` applied) were worn in its slot
	var copy: Dictionary = it.duplicate(true)
	for k in changes:
		copy[k] = changes[k]
	var slot := String(it["slot"])
	var old = equipped.get(slot)
	equipped[slot] = copy
	var out := snapshot()
	equipped[slot] = old
	return out


func preview_remove(slot: String) -> Dictionary:
	var old = equipped.get(slot)
	equipped[slot] = null
	var out := snapshot()
	equipped[slot] = old
	return out


func salvage_preview(rarities: Array) -> Dictionary:
	# what bulk salvage would take: count, materials, protected items left alone, new codex entries
	var n := 0
	var y := {}
	var kept := 0
	var codex_n := 0
	var keep := _protected_ids()
	for it in bag:
		if int(it["rarity"]) in rarities:
			if codex_gain(it) > 0 and not keep.has(int(it["id"])) and not bool(it.get("locked", false)):
				codex_n += 1
			if keep.has(int(it["id"])) or bool(it.get("locked", false)):
				kept += 1
				continue
			n += 1
			var s := Items.salvage_yield(it)
			for k in s:
				y[k] = int(y.get(k, 0)) + int(s[k])
	return {"count": n, "yield": y, "kept": kept, "codex": codex_n}


func in_loadout(it: Dictionary) -> String:
	for k in loadouts:
		for s in loadouts[k].get("gear", {}):
			if int(loadouts[k]["gear"][s]) == int(it["id"]):
				return String(k)
	return ""


func stats_with(it: Dictionary) -> Dictionary:
	# stats as if `it` were worn in its slot (for comparing in the bag)
	var slot := String(it["slot"])
	var old = equipped.get(slot)
	equipped[slot] = it
	var st := stats()
	equipped[slot] = old
	return st


func stats() -> Dictionary:
	var s := {"str": float(attrs["str"]), "dex": float(attrs["dex"]), "vit": float(attrs["vit"]), "int": float(attrs["int"]),
			"dmg": 0.0, "crit": 0.0, "critdmg": 0.0, "hp": 0.0, "armor": 0.0, "regen": 0.0, "leech": 0.0,
			"dodge": 0.0, "gold": 0.0, "magres": 0.0}
	for k in ["atkspd", "single", "aoe", "dashcd", "counterspd", "blockmove", "finisher", "freezedur", "cdr_multi",
			"stagger", "bleed", "reach", "sweep", "blockwin", "interrupt", "barrier",
			"heavydmg", "potion", "frozendmg", "skilldmg", "gem_hp"]:
		s[k] = 0.0
	var weapon := 5.0
	var armor_pct := 0.0
	var hp_pct := 0.0
	for sid in Items.SETS:
		var n := set_count(sid)
		var tiers := Items.set_tiers(sid)
		for t in range(tiers.size()):
			if n >= int(tiers[t]):
				var b: Dictionary = Items.SETS[sid]["bonus"][t]
				for k in b:
					if k == "armor_pct":
						armor_pct += float(b[k])
					elif k == "hp_pct":
						hp_pct += float(b[k])
					elif k == "regen" or k == "leech":
						s[k] += float(b[k]) * pow(Items.GROWTH, float(level - 1))   # keep set healing useful later
					else:
						s[k] += float(b[k])
	for slot in equipped:
		var it = equipped[slot]
		if it == null:
			continue
		if slot == "weapon":
			weapon = Items.base_value(it)
		else:
			s["armor"] += Items.base_value(it)
		for a in it["affixes"]:
			s[String(a["k"])] += Items.affix_effective(it, a)
		for gk in it.get("gems", []):
			var p := String(gk).split(":")
			var gb := Items.gem_bonus(String(p[0]), int(p[1]), String(slot))
			s["gem_hp" if gb[0] == "hp_pct" else String(gb[0])] += float(gb[1])
	var wkind := String(Items.weapon_look(equipped.get("weapon"))["kind"])
	var pace: Array = Items.WEAPON_PACE.get(wkind, [1.0, 1.0])
	# base health grows 9% per hero level; Vitality adds to the base, gear health on top
	var max_hp: float = ((60.0 + s["vit"] * 3.0) * pow(1.09, float(level - 1)) + s["hp"]) * (1.0 + (hp_pct + s["gem_hp"]) / 100.0)
	return {
		"str": s["str"], "dex": s["dex"], "vit": s["vit"], "int": s["int"],
		"weapon": weapon,
		"dmg_mult": (1.0 + s["str"] * 0.005) * (1.0 + s["dmg"] / 100.0),
		"crit": minf(60.0, 5.0 + s["dex"] * 0.1 + s["crit"]),
		"critdmg": 50.0 + s["critdmg"],
		"max_hp": max_hp,
		"armor": s["armor"] * (1.0 + armor_pct / 100.0),
		"dodge": minf(30.0, s["dex"] * 0.05 + s["dodge"]),
		"regen": max_hp * s["int"] * 0.0004 + s["regen"],
		"leech": s["leech"],
		"magres": minf(60.0, s["int"] * 0.2 + s["magres"]),
		"gold": s["gold"],
		"wdmg": float(pace[0]), "wspeed": float(pace[1]), "wkind": wkind,
		"atkspd": minf(40.0, s["atkspd"]), "single": s["single"], "aoe": minf(60.0, s["aoe"]),
		"dashcd": minf(50.0, s["dashcd"]), "counterspd": s["counterspd"], "blockmove": minf(100.0, s["blockmove"]),
		"finisher": s["finisher"], "freezedur": s["freezedur"], "cdr_multi": minf(30.0, s["cdr_multi"]),
		"stagger": s["stagger"], "bleed": minf(100.0, s["bleed"]), "reach": minf(40.0, s["reach"]), "sweep": minf(60.0, s["sweep"]),
		"blockwin": minf(100.0, s["blockwin"]), "interrupt": minf(80.0, s["interrupt"]), "barrier": minf(40.0, s["barrier"]),
		"heavydmg": s["heavydmg"], "potion": s["potion"], "frozendmg": s["frozendmg"], "skilldmg": s["skilldmg"],
	}


# ---------- save / load ----------

func save_game() -> void:
	var eq := {}
	for k in equipped:
		eq[k] = equipped[k]
	var data := {"v": 1, "level": level, "xp": xp, "points": points, "attrs": attrs, "gold": gold, "mats": mats,
			"bag": bag, "equipped": eq, "next_id": next_id, "wave": wave, "best_wave": best_wave,
			"kit": kit, "own_gear": own_gear, "own_skill": own_skill,
			"trophies": trophies, "loadouts": loadouts, "abyss_times": abyss_times,
			"vault_keys": vault_keys, "stash": stash, "salvage_pick": salvage_pick, "seen_mobs": seen_mobs, "tap_control": tap_control, "gems": gems, "runes": runes.keys(), "rune_c": rune_c, "rune_e": rune_e, "goal": goal, "nopot": nopot, "hall": hall, "run": run,
			"codex": codex, "skill": skill, "abyss_depth": abyss_depth, "abyss_best": abyss_best, "story_done": story_done, "bow_gift": true}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		dirty = false


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var data = JSON.parse_string(f.get_as_text())
	if typeof(data) != TYPE_DICTIONARY:
		return false
	level = int(data.get("level", 1))
	xp = int(data.get("xp", 0))
	points = int(data.get("points", 0))
	for k in attrs:
		attrs[k] = int(data.get("attrs", {}).get(k, 10))
	gold = int(data.get("gold", 0))
	for k in mats:
		mats[k] = int(data.get("mats", {}).get(k, 0))
	bag = []
	for it in data.get("bag", []):
		bag.append(_fix(it))
	bow_gift = bool(data.get("bow_gift", false))
	for s in Items.SLOTS:
		var it = data.get("equipped", {}).get(s)
		equipped[s] = _fix(it) if it != null else null
	var old_pants = data.get("equipped", {}).get("pants")
	if old_pants != null:
		if equipped["shoulders"] == null:
			equipped["shoulders"] = _fix(old_pants)
		else:
			bag.append(_fix(old_pants))
	next_id = int(data.get("next_id", 1))
	wave = maxi(1, int(data.get("wave", 1)))
	best_wave = int(data.get("best_wave", 0))
	codex = {}
	var cd = data.get("codex", [])
	if cd is Array:
		for a in cd:   # old saves: learned without a number → the middle of the range
			if Items.ASPECTS.has(String(a)):
				codex[String(a)] = Items.aspect_mid(String(a))
	elif cd is Dictionary:
		for a in cd:
			if Items.ASPECTS.has(String(a)):
				codex[String(a)] = float(cd[a])
	skill = String(data.get("skill", "whirl"))
	abyss_depth = maxi(1, int(data.get("abyss_depth", 1)))
	abyss_best = int(data.get("abyss_best", 0))
	story_done = bool(data.get("story_done", false))
	kit = String(data.get("kit", ""))
	trophies = data.get("trophies", {}) if typeof(data.get("trophies", {})) == TYPE_DICTIONARY else {}
	loadouts = data.get("loadouts", {}) if typeof(data.get("loadouts", {})) == TYPE_DICTIONARY else {}
	abyss_times = data.get("abyss_times", {}) if typeof(data.get("abyss_times", {})) == TYPE_DICTIONARY else {}
	vault_keys = int(data.get("vault_keys", 0))
	tap_control = bool(data.get("tap_control", false))
	seen_mobs = {}
	var sm = data.get("seen_mobs", {})
	if sm is Dictionary:
		for k in sm:
			seen_mobs[String(k)] = true
	salvage_pick = []
	for r in data.get("salvage_pick", [0, 1]):
		salvage_pick.append(int(r))
	gems = {}
	var gd = data.get("gems", {})
	if gd is Dictionary:
		for k in gd:
			if int(gd[k]) > 0:
				gems[String(k)] = int(gd[k])
	runes = {"guard": true, "verdict": true}
	for r in data.get("runes", []):
		if Items.RUNES.has(String(r)):
			runes[String(r)] = true
	rune_c = String(data.get("rune_c", "guard"))
	rune_e = String(data.get("rune_e", "verdict"))
	if not runes.has(rune_c):
		rune_c = "guard"
	if not runes.has(rune_e):
		rune_e = "verdict"
	stash = []
	for it in data.get("stash", []):
		stash.append(_fix(it))
	for k in ["goal", "nopot", "hall", "run"]:
		var v = data.get(k, {})
		set(k, v if typeof(v) == TYPE_DICTIONARY else {})
	if String(goal.get("kind", "")) == "unique" and not Items.UNIQUES.has(String(goal.get("uid", ""))):
		goal = {}
	if String(goal.get("kind", "")) == "aspect" and not Items.ASPECTS.has(String(goal.get("id", ""))):
		goal = {}
	Items.hunt = String(goal.get("id", "")) if String(goal.get("kind", "")) == "aspect" else ""
	own_skill = String(data.get("own_skill", "whirl"))
	own_gear = {}
	var og = data.get("own_gear", {})
	if typeof(og) == TYPE_DICTIONARY:
		for s in og:
			own_gear[s] = _fix(og[s]) if og[s] != null else null
	return true


func _fix(it: Dictionary) -> Dictionary:
	# v0.31 saves had trousers; they become shoulder guards
	if String(it.get("slot", "")) == "pants":
		it["slot"] = "shoulders"
	if not it.has("set"):
		it["set"] = ""
	if not it.has("aspect"):
		it["aspect"] = ""
	# v0.48 uniques that became aspects in v0.49
	var u := String(it.get("unique", ""))
	if u in ["void_mirror", "ash_grip"]:
		it["unique"] = ""
		it.erase("uv")
		it["aspect"] = u
		it["av"] = Items.aspect_max(u)
	if String(it.get("unique", "")) == "" and String(it["aspect"]) == "" and int(it.get("rarity", 0)) in [3, 5]:
		var ids: Array = Items.ASPECTS.keys()
		it["aspect"] = String(ids[int(it.get("id", 0)) % ids.size()])
	if String(it["aspect"]) != "":
		if not Items.ASPECTS.has(String(it["aspect"])):
			it["aspect"] = ""
			it.erase("av")
		elif not it.has("av"):
			it["av"] = Items.aspect_mid(String(it["aspect"]))
	if it.has("sockets"):
		it["sockets"] = int(it["sockets"])
	if it.has("gems"):
		var gl := []
		for g in it["gems"]:
			gl.append(String(g))
		it["gems"] = gl
	# JSON turns every number into a float; put the integer fields back.
	for k in ["id", "rarity", "ilvl", "up", "ench", "ench_n"]:
		it[k] = int(it.get(k, 0 if k != "ench" else -1))
	return it
