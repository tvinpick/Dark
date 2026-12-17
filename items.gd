extends RefCounted
## Diablo-style gear: 10 slots, 4 rarities, random affixes, upgrades (+1..+5), enchanting and salvage.
## An item is a plain Dictionary so it saves straight to JSON:
## {id, slot, rarity, ilvl, base, up, affixes: [{k, v}], ench (locked affix index or -1), ench_n, name}

# order matches the hero screen: left column top to bottom, then the right column
const SLOTS := ["helm", "chest", "gloves", "ring", "weapon", "amulet", "shoulders", "belt", "boots", "shield"]
const SLOT_NAMES := {"weapon": "Оружие", "shield": "Щит", "helm": "Шлем", "chest": "Доспех",
		"gloves": "Перчатки", "belt": "Пояс", "shoulders": "Наплечники", "boots": "Сапоги",
		"ring": "Кольцо", "amulet": "Амулет"}
const JEWELRY := ["ring", "amulet"]
# picture index ranges per rarity in assets/ui/gear2 (0 = plainest, 9 = most ornate)
const GEAR2_TIERS := [[0, 1, 2], [2, 3, 4, 5], [4, 5, 6, 7], [7, 8, 9]]
const GEAR2_WEAPON := [[0, 1, 2, 4, 10, 12], [3, 5, 7, 11, 13, 14], [6, 8, 15, 16, 17], [9, 18, 19, 17]]
const RARITY_NAMES := ["Обычный", "Магический", "Редкий", "Легендарный", "Комплект", "Реликвия"]
const RARITY_COLORS := [Color(0.82, 0.82, 0.82), Color(0.42, 0.62, 1.0), Color(1.0, 0.86, 0.25), Color(1.0, 0.52, 0.12), Color(0.35, 1.0, 0.4), Color(1.0, 0.27, 0.22)]
const AFFIX_COUNT := [1, 2, 3, 4, 3, 4]
const SET_RARITY := 4
const RELIC_RARITY := 5
# Armour sets: 9 pieces (no weapon). Icon index per slot in assets/ui/gear/<slot>_NN.png.
# Bonuses switch on at 3, 6 and 9 of the 10 pieces worn.
const SET_SLOTS := ["helm", "chest", "gloves", "shoulders", "belt", "boots", "shield", "ring", "amulet", "weapon"]
const SETS := {
	"lion": {"name": "Львиное Сердце", "bonus": [{"hp_pct": 10.0}, {"armor_pct": 25.0}, {"hp_pct": 25.0, "regen": 5.0}]},
	"flame": {"name": "Пламя Бездны", "mech": "trail_burst",
		"mech_text": "«Огненная волна» подрывает огненный след рывка", "bonus": [{"dmg": 15.0}, {"critdmg": 40.0}, {"dmg": 40.0, "crit": 10.0}]},
	"void": {"name": "Шёпот Пустоты", "bonus": [{"magres": 15.0}, {"crit": 8.0}, {"critdmg": 80.0, "crit": 10.0}]},
	"grove": {"name": "Проклятая Роща", "bonus": [{"regen": 3.0}, {"hp_pct": 15.0}, {"regen": 12.0, "leech": 8.0}]},
	"frost": {"name": "Вечный Лёд", "mech": "shatter",
		"mech_text": "Раскол: тяжёлый удар по замороженному демону — двойной урон и осколки вокруг", "bonus": [{"armor_pct": 15.0}, {"dodge": 8.0}, {"dodge": 12.0, "magres": 25.0}]},
	"council": {"name": "Регалии Совета", "bonus": [{"leech": 3.0}, {"dmg": 20.0}, {"leech": 10.0, "dmg": 35.0}]},
	"beast": {"name": "Шкура Зверя", "bonus": [{"crit": 5.0}, {"leech": 5.0}, {"dmg": 25.0, "crit": 10.0, "critdmg": 30.0}]},
	"ruby": {"name": "Кровавый Рубин", "bonus": [{"gold": 30.0}, {"critdmg": 30.0}, {"gold": 100.0, "dmg": 25.0}]},
	"sunlion": {"name": "Ярость Солнечного Льва", "bonus": [{"dmg": 12.0, "hp_pct": 8.0}, {"crit": 8.0, "armor_pct": 20.0}, {"dmg": 35.0, "hp_pct": 20.0, "regen": 6.0}]},
	# rare and mighty: 10 pieces including the sword, drops only from wave 5 on
	"fallen": {"name": "Доспех Падшего Владыки", "relic": true, "tiers": [3, 6, 10],
		"slots": ["helm", "chest", "gloves", "shoulders", "belt", "boots", "shield", "ring", "amulet", "weapon"],
		"bonus": [{"dmg": 25.0, "crit": 8.0}, {"critdmg": 60.0, "leech": 10.0, "armor_pct": 30.0},
				{"dmg": 75.0, "hp_pct": 35.0, "regen": 15.0, "crit": 12.0}]},
}
const SET_TIERS := [3, 6, 9]
const BONUS_NAMES := {"hp_pct": "% здоровья", "armor_pct": "% брони", "regen": " восст. здоровья/с", "dmg": "% урона",
		"crit": "% шанс крит. удара", "critdmg": "% крит. урона", "magres": "% сопр. магии", "leech": " лечения за удар",
		"dodge": "% уклонения", "gold": "% золота"}
const SET_PIECE_NAMES := {"helm": "Шлем", "chest": "Доспех", "gloves": "Перчатки", "shoulders": "Наплечники",
		"belt": "Пояс", "boots": "Сапоги", "shield": "Щит", "ring": "Кольцо", "amulet": "Амулет", "weapon": "Меч"}
const MAX_UP := 5

# key: [name, base, per item level, is percent]
const AFFIXES := {
	"str": ["Сила", 3.0, 0.6, false],
	"dex": ["Ловкость", 3.0, 0.6, false],
	"vit": ["Живучесть", 3.0, 0.6, false],
	"int": ["Интеллект", 3.0, 0.6, false],
	"dmg": ["Урон", 4.0, 0.4, true],
	"crit": ["Шанс крит. удара", 2.0, 0.1, true],
	"critdmg": ["Крит. урон", 10.0, 1.0, true],
	"hp": ["Здоровье", 10.0, 0.0, false],
	"armor": ["Броня", 6.0, 0.0, false],
	"regen": ["Восст. здоровья в сек.", 0.8, 0.0, false],
	"leech": ["Лечение за удар", 1.2, 0.0, false],
	"dodge": ["Уклонение", 1.5, 0.08, true],
	"gold": ["Больше золота", 8.0, 1.0, true],
	"magres": ["Сопротивление магии", 4.0, 0.3, true],
	"atkspd": ["Скорость обычных атак", 4.0, 0.2, true],
	"single": ["Урон по одиночной цели", 6.0, 0.4, true],
	"aoe": ["Радиус умений", 6.0, 0.3, true],
	"dashcd": ["Сокращение перезарядки рывка", 5.0, 0.25, true],
	"counterspd": ["Скорость контрудара после блока", 10.0, 0.5, true],
	"blockmove": ["Скорость движения при блоке", 15.0, 0.8, true],
	"finisher": ["Урон последнего удара серии", 15.0, 1.0, true],
	"freezedur": ["Длительность заморозки", 10.0, 0.5, true],
	"cdr_multi": ["Возврат перезарядки умения за цель", 4.0, 0.2, true],
	"stagger": ["Сила ошеломления", 15.0, 0.8, true],
	"bleed": ["Накопление кровотечения", 12.0, 0.6, true],
	"reach": ["Дальность ближней атаки", 8.0, 0.3, true],
	"sweep": ["Ширина взмаха", 10.0, 0.5, true],
	"blockwin": ["Окно точного блока", 15.0, 0.8, true],
	"interrupt": ["Сопротивление прерыванию", 15.0, 1.0, true],
	"barrier": ["Сила барьера", 6.0, 0.3, true],
}
# which affixes each slot can roll (weapons lean to offence, armour to defence)
const SLOT_AFFIXES := {
	"weapon": ["str", "dex", "int", "dmg", "crit", "critdmg", "leech", "gold", "atkspd", "single", "finisher", "stagger", "bleed", "reach", "sweep"],
	"shield": ["vit", "str", "hp", "armor", "regen", "magres", "dodge", "counterspd", "blockmove", "freezedur", "stagger", "blockwin"],
	"helm": ["int", "vit", "hp", "armor", "crit", "magres", "regen"],
	"chest": ["vit", "str", "hp", "armor", "regen", "magres", "dodge", "interrupt", "barrier"],
	"gloves": ["str", "dex", "crit", "critdmg", "dmg", "leech", "armor", "atkspd", "aoe", "counterspd", "finisher", "bleed", "blockwin"],
	"belt": ["vit", "str", "hp", "armor", "regen", "gold", "dashcd", "interrupt"],
	"shoulders": ["vit", "str", "hp", "armor", "dodge", "magres", "sweep"],
	"ring": ["str", "dex", "int", "crit", "critdmg", "dmg", "leech", "gold", "single", "cdr_multi"],
	"amulet": ["str", "dex", "vit", "int", "dmg", "crit", "critdmg", "hp", "magres", "aoe", "freezedur", "cdr_multi", "barrier"],
	"boots": ["dex", "vit", "dodge", "armor", "hp", "gold", "dashcd", "blockmove"],
}
const BASE_NAMES := {
	"weapon": ["Меч", "Клинок", "Палаш", "Тесак", "Рунный меч"],
	"shield": ["Щит", "Баклер", "Тарч", "Башенный щит"],
	"helm": ["Шлем", "Шлем с рогами", "Капюшон", "Корона"],
	"chest": ["Кольчуга", "Латы", "Кираса", "Бригантина"],
	"gloves": ["Перчатки", "Рукавицы", "Латные перчатки"],
	"belt": ["Пояс", "Ремень", "Кушак"],
	"shoulders": ["Наплечники", "Оплечья", "Латные наплечники"],
	"ring": ["Кольцо", "Перстень", "Печатка"],
	"amulet": ["Амулет", "Талисман", "Медальон"],
	"boots": ["Сапоги", "Ботинки", "Латные сапоги"],
}
const PREFIX := ["Ржавый", "Крепкий", "Багровый", "Пепельный", "Проклятый", "Адский", "Кровавый", "Чёрный", "Демонический"]
const LEGEND := ["Слеза Мефисто", "Клятва Падшего", "Длань Азмодана", "Пламя Бездны", "Печать Совета", "Венец Суда"]
# salvage materials
const MATS := ["iron", "steel", "ash"]
const MAT_NAMES := {"iron": "Железо", "steel": "Демоническая сталь", "ash": "Пепел души"}


# ---------- balance ----------
# Everything that is a flat number (weapon damage, armour, health, regen, leech) grows 12% per item
# level; enemies grow a bit faster (main.gd), so gear, upgrades and sets keep mattering.
# Attributes grow slowly and linearly; percentage affixes grow slowly and stop at a cap.
const GROWTH := 1.12
const FLAT_SCALED := ["hp", "armor", "regen", "leech"]
const PCT_CAP := {"dmg": 25.0, "crit": 8.0, "critdmg": 50.0, "dodge": 6.0, "gold": 40.0, "magres": 20.0,
		"atkspd": 20.0, "single": 30.0, "aoe": 25.0, "dashcd": 25.0, "counterspd": 40.0, "blockmove": 60.0,
		"finisher": 60.0, "freezedur": 40.0, "cdr_multi": 15.0, "stagger": 60.0, "bleed": 50.0, "reach": 25.0,
		"sweep": 40.0, "blockwin": 60.0, "interrupt": 60.0, "barrier": 25.0}
# weapon character: [damage per hit, attack speed] relative to a sword (equal damage per second)
const WEAPON_PACE := {"dagger": [0.6, 1.67], "sword": [1.0, 1.0], "cleaver": [1.1, 0.92], "axe": [1.2, 0.84],
		"scythe": [1.25, 0.8], "mace": [1.3, 0.77], "hammer": [1.5, 0.67], "bow": [0.85, 1.0]}
const BOW_CHANCE := 0.2   # share of dropped weapons that are bows
const BASE_SLASH := 0.8   # seconds per normal swing with a sword


static func growth(ilvl: int) -> float:
	return pow(GROWTH, float(maxi(ilvl, 1) - 1))


static func affix_range(key: String, ilvl: int, rarity: int) -> Array:
	# the lowest and highest roll this property can have on such an item
	var a: Array = AFFIXES[key]
	var v := 0.0
	if key in FLAT_SCALED:
		v = float(a[1]) * growth(ilvl)
	elif PCT_CAP.has(key):
		v = minf(float(PCT_CAP[key]), float(a[1]) + float(a[2]) * float(ilvl))
	else:
		v = float(a[1]) + 0.5 * float(ilvl)
	if rarity == 3 or rarity == 5:
		v *= 1.25
	var step := 0.1 if float(a[1]) < 3.0 else 1.0
	return [snappedf(v * 0.75, step), snappedf(v, step)]


# Russian adjectives agree with the noun: «Демоническая Печатка», «Ржавое Кольцо», «Крепкие Сапоги»
const NOUN_GENDER := {"Кольчуга": "f", "Кираса": "f", "Бригантина": "f", "Корона": "f", "Печатка": "f",
	"Кольцо": "n", "Латы": "p", "Перчатки": "p", "Рукавицы": "p", "Латные перчатки": "p", "Наплечники": "p",
	"Оплечья": "p", "Латные наплечники": "p", "Сапоги": "p", "Ботинки": "p", "Латные сапоги": "p"}


static func agree(nm: String) -> String:
	var sp := nm.find(" ")
	if sp < 0:
		return nm
	var adj := nm.substr(0, sp)
	var noun := nm.substr(sp + 1)
	if not (adj in PREFIX) or not NOUN_GENDER.has(noun):
		return nm
	var g := String(NOUN_GENDER[noun])
	var stem := adj.substr(0, adj.length() - 2)
	var soft := adj.ends_with("ий")
	var ends := {"f": "ая", "n": "ое", "p": "ие" if soft else "ые"}
	return stem + String(ends[g]) + " " + noun


static func affix_value(key: String, ilvl: int, rarity: int) -> float:
	var a: Array = AFFIXES[key]
	var v := 0.0
	if key in FLAT_SCALED:
		v = float(a[1]) * growth(ilvl)
	elif PCT_CAP.has(key):
		v = minf(float(PCT_CAP[key]), float(a[1]) + float(a[2]) * float(ilvl))
	else:
		v = float(a[1]) + 0.5 * float(ilvl)
	v *= randf_range(0.75, 1.0)
	if rarity == 3 or rarity == 5:
		v *= 1.25
	return snappedf(v, 0.1 if float(a[1]) < 3.0 else 1.0)


static func make_item(slot: String, rarity: int, ilvl: int, id: int) -> Dictionary:
	var base := 0.0
	if slot == "weapon":
		base = 14.0 * growth(ilvl)
	elif slot == "shield":
		base = 8.0 * growth(ilvl)
	elif slot in JEWELRY:
		base = 0.0   # rings and amulets carry one extra affix instead of armour
	else:
		base = 5.0 * growth(ilvl)
	base *= [1.0, 1.1, 1.2, 1.35, 1.3, 1.6][rarity] * randf_range(0.9, 1.1)
	var pool: Array = (SLOT_AFFIXES[slot] as Array).duplicate()
	pool.shuffle()
	var affixes := []
	var count: int = AFFIX_COUNT[rarity] + (1 if slot in JEWELRY else 0)
	for i in range(mini(count, pool.size())):
		affixes.append({"k": pool[i], "v": affix_value(pool[i], ilvl, rarity)})
	var names: Array = BASE_NAMES[slot]
	var nm := agree("%s %s" % [PREFIX[randi() % PREFIX.size()], names[randi() % names.size()]])
	if rarity == 3:
		nm = LEGEND[randi() % LEGEND.size()]
	var asp := ""
	if rarity == 3 or rarity == 5:
		asp = roll_aspect_id(slot)
	var it := {"id": id, "slot": slot, "rarity": rarity, "ilvl": ilvl, "base": snappedf(base, 1.0), "up": 0,
			"affixes": affixes, "ench": -1, "ench_n": 0, "name": nm, "set": "", "aspect": asp}
	if asp != "":
		it["av"] = roll_aspect_value(asp)
	if rarity >= 2 and randf() < 0.2:
		it["sockets"] = 1
	if slot == "weapon" and randf() < BOW_CHANCE:
		make_bow(it)
	return it


static func make_bow(it: Dictionary) -> void:
	it["bow"] = true
	var nm := String(BOW_LOOK[bow_index(it)][0])
	if int(it["rarity"]) == 3:
		# legendary bows keep their own name, the kind goes after it
		it["name"] = String(it["name"])
	elif int(it["rarity"]) <= 1 and randf() < 0.6:
		it["name"] = "%s %s" % [PREFIX[randi() % PREFIX.size()], nm.split(" ")[0].to_lower()] + " лук" if nm.ends_with(" лук") else nm
	else:
		it["name"] = nm


# ---------- legendary aspects ----------
# Every legendary (and relic) carries one aspect. Salvaging it teaches the aspect to the codex;
# the enchantress can then imprint a known aspect on any item that is not part of a set.
# Each aspect has ONE rolling number [min, max]; the codex keeps the best one ever salvaged.
# id: name, text with the number, [min, max], decimals, slot where it drops most often
const ASPECTS := {
	"chain": ["Цепная молния", "%s%% шанс при ударе: молния бьёт 3 ближайших демонов на 50%% урона", [10.0, 20.0], 0, "weapon"],
	"explode": ["Взрыв плоти", "Убитый демон взрывается: %s%% урона вокруг", [40.0, 80.0], 0, "amulet"],
	"vamp": ["Кровопийца", "Каждое убийство лечит %s%% здоровья", [1.5, 3.0], 1, "ring"],
	"rage": ["Ярость", "Убийство: +%s%% урона на 5 сек, до 10 раз", [3.0, 5.0], 1, "gloves"],
	"thorns": ["Шипы", "Демон, ударивший тебя вблизи, получает %s%% урона обратно", [40.0, 80.0], 0, "chest"],
	"fire_trail": ["Огненный след", "Рывок обжигает всех на пути на %s%% урона", [100.0, 200.0], 0, "boots"],
	"frost_block": ["Ледяной щит", "Точный блок замораживает нападающего на %s сек", [1.5, 2.5], 1, "shield"],
	"skill_power": ["Мастер умений", "Умение: +%s%% урона и −30%% перезарядки", [30.0, 60.0], 0, "amulet"],
	"void_mirror": ["Зеркало Пустоты", "Точный блок всегда возвращает огненный шар в колдуна: %s%% урона", [100.0, 200.0], 0, "shield"],
	"ash_grip": ["Хватка пепла", "Последний удар обычной серии стягивает демонов в радиусе %s м к цели", [3.0, 5.0], 1, "gloves"],
	"shatter": ["Раскол", "Тяжёлый удар по замороженному снимает лёд: двойной урон и осколки на %s%% вокруг", [40.0, 80.0], 0, "weapon"],
}
const ASPECT_COLOR := Color(1.0, 0.6, 0.2)


# ---------- runes: one condition (how the charge fills) + one effect (what a full charge does) ----------
# id: name, "cond"/"fx", text, boss tier it drops from most often
const RUNES := {
	"guard": ["Страж", "cond", "Блок даёт заряд, точный блок — вдвое больше", 0],
	"wanderer": ["Странник", "cond", "Попадание в первую секунду после рывка даёт заряд", 1],
	"harvest": ["Жатва", "cond", "Одна атака задела 3 разных врагов — заряд", 2],
	"verdict": ["Приговор", "fx", "Следующий тяжёлый удар: +150% урона по одной цели", 0],
	"echo": ["Эхо", "fx", "Следующее умение повторится на 50% силы", 1],
	"pull": ["Притяжение", "fx", "Следующий обычный удар стягивает демонов в 5 м к цели", 3],
}
const RUNE_COLOR := Color(0.55, 0.85, 1.0)
const BOSS_NAMES := ["Привратник Бездны", "Пламенный Колдун", "Пожиратель Душ", "Архимаг Пустоты", "Малгарот"]


static func runes_of(kind: String) -> Array:
	var out := []
	for r in RUNES:
		if String(RUNES[r][1]) == kind:
			out.append(r)
	return out


# ---------- gems: one stone, a different bonus by socket ----------
const GEMS := {
	"ruby": ["Рубин", Color(0.95, 0.2, 0.25)],
	"emerald": ["Изумруд", Color(0.3, 0.9, 0.45)],
	"sapphire": ["Сапфир", Color(0.35, 0.6, 1.0)],
	"amethyst": ["Аметист", Color(0.75, 0.4, 1.0)],
}
const GEM_Q := ["Треснувший", "Чистый", "Безупречный"]
# group -> [stat key, values by quality, text]
const GEM_FX := {
	"ruby": {"weapon": ["heavydmg", [8, 14, 20], "Урон тяжёлой атаки"], "armor": ["hp_pct", [5, 8, 12], "Максимум здоровья"], "jewel": ["potion", [10, 20, 30], "Сила лечения зелья"]},
	"emerald": {"weapon": ["atkspd", [4, 7, 10], "Скорость обычных атак"], "armor": ["blockmove", [10, 20, 30], "Скорость движения в блоке"], "jewel": ["dashcd", [5, 8, 12], "Перезарядка рывка −"]},
	"sapphire": {"weapon": ["frozendmg", [10, 20, 30], "Урон по замороженным"], "armor": ["blockwin", [10, 20, 30], "Окно точного блока"], "jewel": ["freezedur", [10, 20, 30], "Длительность заморозки"]},
	"amethyst": {"weapon": ["skilldmg", [10, 18, 25], "Урон умения"], "armor": ["magres", [4, 7, 10], "Сопротивление магии"], "jewel": ["aoe", [5, 8, 12], "Радиус умения"]},
}


static func gem_group(slot: String) -> String:
	if slot == "weapon":
		return "weapon"
	if slot in ["ring", "amulet"]:
		return "jewel"
	return "armor"


static func gem_name(g: String, q: int) -> String:
	return "%s %s" % [GEM_Q[q], String(GEMS[g][0]).to_lower()]


static func gem_bonus(g: String, q: int, slot: String) -> Array:
	var fx: Array = GEM_FX[g][gem_group(slot)]
	return [String(fx[0]), float(fx[1][q]), "%s +%d%%" % [fx[2], int(fx[1][q])]]


static func max_sockets(slot: String) -> int:
	return 2 if slot in ["weapon", "chest"] else 1


static func socket_cost(it: Dictionary) -> Dictionary:
	var n := int(it.get("sockets", 0))
	return {"gold": int(120.0 * growth(int(it["ilvl"]))) * (n + 1), "steel": 3 + 3 * n}
static var hunt := ""      # aspect the player is hunting: drops lean towards it


static func roll_aspect_id(slot: String) -> String:
	if hunt != "" and ASPECTS.has(hunt) and randf() < 0.35:
		return hunt
	var ids: Array = ASPECTS.keys()
	if randf() < 0.4:
		var home := []
		for a in ids:
			if String(ASPECTS[a][4]) == slot:
				home.append(a)
		if not home.is_empty():
			return String(home[randi() % home.size()])
	return String(ids[randi() % ids.size()])


static func roll_aspect_value(id: String) -> float:
	var r: Array = ASPECTS[id][2]
	var step := 1.0 if int(ASPECTS[id][3]) == 0 else 0.1
	return snappedf(randf_range(float(r[0]), float(r[1])), step)


static func aspect_mid(id: String) -> float:
	var r: Array = ASPECTS[id][2]
	return snappedf((float(r[0]) + float(r[1])) / 2.0, 1.0 if int(ASPECTS[id][3]) == 0 else 0.1)


static func aspect_num(id: String, v: float) -> String:
	if int(ASPECTS[id][3]) == 0:
		return str(int(round(v)))
	return ("%.1f" % v).replace(".", ",")


static func aspect_text(id: String, v: float) -> String:
	return String(ASPECTS[id][1]) % aspect_num(id, v)


static func aspect_range(id: String) -> String:
	var r: Array = ASPECTS[id][2]
	return "%s–%s" % [aspect_num(id, float(r[0])), aspect_num(id, float(r[1]))]


static func aspect_max(id: String) -> float:
	return float(ASPECTS[id][2][1])


static func aspect_line(it: Dictionary) -> String:
	var id := String(it.get("aspect", ""))
	if not ASPECTS.has(id):
		return ""
	var v := float(it.get("av", aspect_mid(id)))
	return "◆ %s (%s из %s): %s" % [ASPECTS[id][0], aspect_num(id, v), aspect_range(id), aspect_text(id, v)]


static func aspect_cost(it: Dictionary) -> Dictionary:
	return {"gold": int(80.0 * growth(int(it["ilvl"]))), "ash": 1}


# ---------- unique items: a fixed effect, the strength rolls; each has a home boss ----------
# id: name, slot, boss tier (0 Привратник, 1 Колдун, 2 Пожиратель, 3 Архимаг), [min, max], text
const UNIQUES := {
	"last_word": ["Последний довод", "shield", 0, [2.0, 3.5], "Точный блок помечает нападающего на %.1f с. Тяжёлый удар по метке раскалывает защиту: двойной урон, даже по боссу"],
	"embers": ["Угли скитальца", "boots", 1, [1.0, 1.6], "«Огненная волна» подрывает огненный след рывка: %d%% урона с каждого пятна"],
	"counter": ["Ответный клинок", "weapon", 2, [0.3, 0.6], "После точного блока тяжёлый удар на %d%% быстрее (2 сек)"],
	"grip": ["Хватка поджигателя", "gloves", 3, [1.0, 2.0], "Подрыв следа задел 3+ демонов: рывок перезаряжается на %.1f с быстрее"],
	"last_drop": ["Последняя капля", "ring", 4, [1.0, 1.5], "«Кровавая жатва» снимает кровотечение и сразу наносит его остаток ×%.2f"],
}
const UNIQUE_COLOR := Color(1.0, 0.42, 0.28)
const TROPHY_PRICE := 5


static func make_unique(uid: String, ilvl: int, id: int) -> Dictionary:
	var u: Array = UNIQUES[uid]
	var it := make_item(String(u[1]), 3, ilvl, id)
	it["name"] = String(u[0])
	it["unique"] = uid
	it["uv"] = snappedf(randf_range(float(u[3][0]), float(u[3][1])), 0.01)
	it["aspect"] = ""
	it.erase("av")
	return it


static func unique_line(it: Dictionary) -> String:
	var uid := String(it.get("unique", ""))
	if uid == "" or not UNIQUES.has(uid):
		return ""
	var u: Array = UNIQUES[uid]
	var v := float(it.get("uv", u[3][0]))
	var lo := float(u[3][0])
	var hi := float(u[3][1])
	var shown = v * 100.0 if uid in ["embers", "counter"] else v
	var txt := String(u[4]) % shown
	var q := int(round((v - lo) / maxf(hi - lo, 0.001) * 100.0))
	return "★ %s (качество %d%%)" % [txt, q]


static func uniques_of(tier: int) -> Array:
	var out := []
	for uid in UNIQUES:
		if int(UNIQUES[uid][2]) == tier or tier >= 4:
			out.append(uid)
	return out


# ---------- skills (one equipped, on its own button) ----------
# id: [name, description, cooldown s, unlock level, power x weapon damage]
const SKILLS := {
	"whirl": ["Вихрь", "Кружишься с мечом 1.2 сек, задевая всех вокруг", 7.0, 1, 0.6],
	"harvest": ["Кровавая жатва", "Широкий взмах: урон всем рядом, лечит 4% здоровья за каждого", 8.0, 3, 1.6],
	"firewave": ["Огненная волна", "Удар о землю: огненное кольцо бьёт всех в 5.5 м", 10.0, 6, 2.6],
	"frostnova": ["Ледяная нова", "Замораживает всех вокруг на 2.5 сек", 12.0, 10, 1.2],
	"leap": ["Прыжок палача", "Прыжок на врага и удар по площади", 9.0, 15, 3.2],
}


static func set_slots(sid: String) -> Array:
	return SETS[sid].get("slots", SET_SLOTS)


static func set_tiers(sid: String) -> Array:
	return SETS[sid].get("tiers", SET_TIERS)


static func make_set_item(set_id: String, slot: String, ilvl: int, id: int) -> Dictionary:
	var relic: bool = SETS[set_id].get("relic", false)
	var it := make_item(slot, RELIC_RARITY if relic else SET_RARITY, ilvl, id)
	it["set"] = set_id
	it["name"] = "%s: %s" % [SETS[set_id]["name"], SET_PIECE_NAMES[slot]]
	return it


static func bonus_text(b: Dictionary) -> String:
	var parts := []
	for k in b:
		var v := float(b[k])
		parts.append("+%s%s" % [str(int(v)) if v == round(v) else "%.1f" % v, BONUS_NAMES[k]])
	return ", ".join(PackedStringArray(parts))


static func random_slot() -> String:
	return SLOTS[randi() % SLOTS.size()]


static func base_value(it: Dictionary) -> float:
	return float(it["base"]) * (1.0 + 0.1 * float(it["up"]))


static func affix_effective(it: Dictionary, a: Dictionary) -> float:
	return float(a["v"]) * (1.0 + 0.05 * float(it["up"]))


static func display_name(it: Dictionary) -> String:
	var up := int(it["up"])
	return agree(String(it["name"])) + (" +%d" % up if up > 0 else "")


static func icon_path(it: Dictionary) -> String:
	var slot := String(it["slot"])
	var sid := String(it.get("set", ""))
	if sid != "" and SETS.has(sid):
		return "res://assets/ui/gear/%s_%s.png" % [slot, sid]
	if bool(it.get("bow", false)):
		return "res://assets/ui/gear2/bow_%02d.png" % bow_index(it)
	# regular gear: painted icon sheets (assets/ui/gear2), plainer pictures for lower rarities
	var r := clampi(int(it["rarity"]), 0, 3)
	var pool: Array = (GEAR2_WEAPON if slot == "weapon" else GEAR2_TIERS)[r]
	return "res://assets/ui/gear2/%s_%02d.png" % [slot, int(pool[int(it["id"]) % pool.size()])]


# what the weapon in each picture is, so the hero holds the same thing (gear2/weapon_NN)
const WEAPON_KIND := {0: "sword", 1: "axe", 2: "mace", 3: "dagger", 4: "cleaver", 5: "sword", 6: "sword", 7: "hammer",
		8: "sword", 9: "scythe", 10: "sword", 11: "axe", 12: "mace", 13: "dagger", 14: "cleaver", 15: "sword",
		16: "sword", 17: "axe", 18: "mace", 19: "sword"}
const WEAPON_GLOW := {8: Color(1.0, 0.45, 0.1), 9: Color(0.7, 0.3, 1.0), 15: Color(0.7, 0.3, 1.0),
		16: Color(0.45, 0.8, 1.0), 17: Color(1.0, 0.15, 0.1), 19: Color(1.0, 0.1, 0.08)}
const SET_GLOW := {"fallen": Color(1.0, 0.2, 0.08), "flame": Color(1.0, 0.45, 0.1), "void": Color(0.7, 0.3, 1.0),
		"grove": Color(0.4, 1.0, 0.2), "frost": Color(0.45, 0.8, 1.0), "ruby": Color(1.0, 0.1, 0.1), "sunlion": Color(1.0, 0.5, 0.15)}
const WEAPON_NAMES := {"sword": "Меч", "axe": "Топор", "mace": "Булава", "dagger": "Кинжал", "cleaver": "Тесак",
		"hammer": "Молот", "scythe": "Коса", "bow": "Лук"}
# bow pictures (assets/ui/gear2/bow_NN.png): name, model glow; which pictures each rarity uses
const BOW_LOOK := [["Охотничий лук", Color(0, 0, 0, 0)], ["Грубый лук", Color(0, 0, 0, 0)],
		["Боевой лук", Color(0, 0, 0, 0)], ["Костяной лук", Color(0, 0, 0, 0)],
		["Ледяной лук", Color(0.45, 0.8, 1.0)], ["Рогатый лук", Color(0.75, 0.35, 1.0)],
		["Огненный лук", Color(1.0, 0.45, 0.1)], ["Лук дракона", Color(1.0, 0.55, 0.15)],
		["Кровавый лук", Color(0, 0, 0, 0)], ["Лук рощи", Color(0.45, 0.9, 0.3)],
		["Крылатый лук", Color(1.0, 0.82, 0.4)], ["Лук Бездны", Color(0.75, 0.35, 1.0)],
		["Лук черепа", Color(0, 0, 0, 0)], ["Морозный лук", Color(0.45, 0.8, 1.0)],
		["Лук Ока", Color(1.0, 0.25, 0.15)], ["Золотой лук", Color(1.0, 0.3, 0.2)]]
const BOW_POOL := [[0, 1], [2, 3, 8, 9], [4, 5, 12, 13], [6, 7, 10, 11, 14, 15]]


static func bow_index(it: Dictionary) -> int:
	var pool: Array = BOW_POOL[clampi(int(it["rarity"]), 0, 3)]
	return int(pool[int(it["id"]) % pool.size()])


static func weapon_look(it) -> Dictionary:
	# {kind, glow} for the model in the hero's hand
	if it == null:
		return {"kind": "sword", "glow": Color(0, 0, 0, 0)}
	if bool(it.get("bow", false)):
		return {"kind": "bow", "glow": BOW_LOOK[bow_index(it)][1]}
	var sid := String(it.get("set", ""))
	if sid != "":
		return {"kind": "sword", "glow": SET_GLOW.get(sid, Color(0, 0, 0, 0))}
	var r := clampi(int(it["rarity"]), 0, 3)
	var pool: Array = GEAR2_WEAPON[r]
	var idx := int(pool[int(it["id"]) % pool.size()])
	return {"kind": String(WEAPON_KIND[idx]), "glow": WEAPON_GLOW.get(idx, Color(0, 0, 0, 0))}


static func base_line(it: Dictionary) -> String:
	if String(it["slot"]) in JEWELRY:
		return "Украшение"
	if String(it["slot"]) == "weapon":
		return "%s · урон %d" % [WEAPON_NAMES[weapon_look(it)["kind"]], int(round(base_value(it)))]
	return "Броня: %d" % int(round(base_value(it)))


static func affix_line(it: Dictionary, a: Dictionary) -> String:
	var info: Array = AFFIXES[String(a["k"])]
	var v := affix_effective(it, a)
	var num := ("%.1f" % v) if v < 10.0 and absf(v - round(v)) > 0.05 else str(int(round(v)))
	return "+%s%s %s" % [num, "%" if bool(info[3]) else "", info[0]]


# ---------- smith ----------

static func upgrade_cost(it: Dictionary) -> Dictionary:
	var n := int(it["up"])
	var c := {"gold": int(20.0 * float(n + 1) * growth(int(it["ilvl"]))), "iron": 2 * (n + 1)}
	if n >= 2:
		c["steel"] = n - 1
	if n >= 4:
		c["ash"] = 1
	return c


static func salvage_yield(it: Dictionary) -> Dictionary:
	match int(it["rarity"]):
		0:
			return {"iron": 2}
		1:
			return {"iron": 3}
		2:
			return {"iron": 2, "steel": 1}
		4:
			return {"steel": 2, "ash": 1}
		5:
			return {"steel": 4, "ash": 3}
		_:
			return {"steel": 2, "ash": 1}


# ---------- enchantress ----------

static func enchant_cost(it: Dictionary) -> Dictionary:
	var n := int(it["ench_n"])
	return {"gold": int(35.0 * float(n + 1) * growth(int(it["ilvl"]))), "iron": 2}


static func enchant_options(it: Dictionary, index: int) -> Array:
	# Two fresh affixes the item does not already have (the current one stays as a third choice).
	var have := {}
	for i in range((it["affixes"] as Array).size()):
		if i != index:
			have[String(it["affixes"][i]["k"])] = true
	var pool := []
	for k in SLOT_AFFIXES[String(it["slot"])]:
		if not have.has(k):
			pool.append(k)
	pool.shuffle()
	var out := []
	for i in range(mini(2, pool.size())):
		out.append({"k": pool[i], "v": affix_value(pool[i], int(it["ilvl"]), int(it["rarity"]))})
	return out


# ---------- power and lore ----------

static func power_score(it: Dictionary) -> int:
	# one number to sort and compare by: item level, upgrades and rarity, plus a bonus for special effects
	var mult: float = [1.0, 1.15, 1.3, 1.5, 1.45, 1.8][clampi(int(it["rarity"]), 0, 5)]
	var p := (float(it["ilvl"]) + 1.5 * float(it["up"])) * mult * 10.0
	if String(it.get("aspect", "")) != "" or String(it.get("unique", "")) != "":
		p += 15.0
	return int(round(p))


const LORE_SLOT := {
	"weapon": ["Им рубили бесов ещё до того, как Совет назначил первый суд.",
		"На рукояти зарубки. Кто-то считал. Потом перестал.",
		"Кузнец клялся, что этот металл кричит, когда его точат.",
		"Брошен у ворот арены. Хозяин, видимо, торопился умереть.",
		"Пахнет серой и чужой удачей.",
		"Демоны узнают этот клинок по звуку и начинают нервничать."],
	"shield": ["В нём застрял зуб. Владелец зуба об этом жалеет.",
		"Выдержал три огненных шара и одну очень злую тёщу.",
		"Краску давно съела кислота, но вмятины ещё помнят каждый удар.",
		"Щиты не побеждают. Они дают дожить до победы."],
	"helm": ["Внутри нацарапано: «Если читаешь это — беги».",
		"Слишком тесный, чтобы думать о плохом. Удобно.",
		"Предыдущий владелец не носил его один раз. Последний раз.",
		"Сквозь прорези ад выглядит почти уютно."],
	"chest": ["Пробит в двух местах. Оба раза — не насмерть.",
		"Сшит из кожи того, кто считал себя неуязвимым.",
		"Пятна не отстирываются. Кузнец сказал не пытаться.",
		"Тяжёлый, как совесть палача."],
	"gloves": ["Хватка в них такая, что меч сам просит пощады.",
		"Пальцы стёрты до блеска о рукоять.",
		"Одна перчатка теплее другой. Никто не знает почему."],
	"shoulders": ["Демоны сначала бьют в плечо. Этот наплечник об этом знает.",
		"Шипы приделаны позже. Видимо, был повод.",
		"Сидит криво, зато держит удар."],
	"belt": ["На поясе висела фляга. Теперь висит только надежда.",
		"Пряжку выковали из подковы адской лошади.",
		"Затянут на последнюю дырку. Ад не кормит."],
	"boots": ["Исходили все три пещеры и ни разу не повернули назад.",
		"Подошвы прожжены лавой. Владелец научился прыгать.",
		"В них удобно убегать. И, что важнее, возвращаться."],
	"ring": ["Внутри гравировка: «Моему палачу — с любовью».",
		"Камень мутнеет, когда рядом лжёт демон.",
		"Сняли с пальца, который больше не понадобился."],
	"amulet": ["Тёплый. Иногда слишком.",
		"Говорят, внутри заперт голос, который подсказывает, куда бить.",
		"Совет запретил такие амулеты. Значит, работает."],
}
const LORE_LEGEND := {
	"Слеза Мефисто": "Говорят, Владыка Ненависти плакал лишь однажды — от смеха. Эта слеза застыла в металле.",
	"Клятва Падшего": "Рыцарь поклялся не отступать. Он сдержал слово — его так и нашли, на том же месте.",
	"Длань Азмодана": "Владыка Греха продал эту вещь за обещание. Обещание оказалось дороже.",
	"Пламя Бездны": "Огонь, который не гаснет даже в воде. Особенно в воде.",
	"Печать Совета": "Ею скрепляли приговоры. Теперь приговоры пишешь ты.",
	"Венец Суда": "Носивший его судил демонов. Демоны подали апелляцию.",
}
const LORE_SET := {
	"lion": "Последний орден паладинов спустился в ад со знаменем льва. Вернулось только знамя.",
	"flame": "Выкован в самом сердце лавового озера кузнецом, который не умел остывать.",
	"void": "Руны на металле шепчут. Если прислушаться, они считают до нуля.",
	"grove": "Роща росла на костях. Деревья помнят каждую.",
	"frost": "Принесён из ледяной темницы, где демоны боятся спать.",
	"council": "Регалии, снятые с советников, которые проиграли собственный суд.",
	"beast": "Шкура зверя, который охотился на демонов задолго до тебя.",
	"ruby": "Каждый рубин — капля крови владыки. Владыка до сих пор ищет недостающие.",
	"sunlion": "Солнце не светит в аду. Этот лев принёс его с собой.",
	"fallen": "Доспех Владыки, павшего от собственного суда. Он всё ещё тёплый изнутри.",
}
const LORE_UNIQUE := {
	"last_word": "Привратник держал этот щит против тысячи грешников. Тысяча первый оказался упрямее.",
	"embers": "Скиталец шёл сквозь пламя так долго, что пламя стало идти за ним.",
	"counter": "Пожиратель Душ проглотил хозяина клинка, но клинок так и не смог переварить.",
	"grip": "Архимаг поджигал города одним касанием. Теперь эти перчатки касаются демонов.",
	"void_mirror": "Пустота не любит, когда в неё что-то бросают. Она бросает обратно.",
	"ash_grip": "Пепел помнит, где горел огонь, и тянет к нему всё живое.",
	"last_drop": "Кто-то должен допить. Это кольцо всегда допивает.",
}


static func lore(it: Dictionary) -> String:
	var uid := String(it.get("unique", ""))
	if uid != "" and LORE_UNIQUE.has(uid):
		return LORE_UNIQUE[uid]
	var sid := String(it.get("set", ""))
	if sid != "" and LORE_SET.has(sid):
		return LORE_SET[sid]
	if LORE_LEGEND.has(String(it["name"])):
		return LORE_LEGEND[String(it["name"])]
	var pool: Array = LORE_SLOT.get(String(it["slot"]), [])
	if pool.is_empty():
		return ""
	return String(pool[int(it["id"]) % pool.size()])
