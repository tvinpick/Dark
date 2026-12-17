extends CanvasLayer
## Full-screen menus in the style of the inventory mock-up: bronze demon frame, icon cells.
## Hero (stats + 10 gear slots + bag), blacksmith (upgrade + salvage) and enchantress.
## The game is paused while a menu is open.

signal closed
signal boss_requested(tier: int)
signal nopot_requested(tier: int)
signal vault_requested
signal choice_made(index: int)
var choice_title := ""
var choice_text := ""
var choice_labels: Array = []

const Items := preload("res://items.gd")
const ProgressScript := preload("res://progress.gd")
const UI := "res://assets/ui/"
const CELL := 64.0
const BRONZE := Color(0.78, 0.55, 0.32)
const INK := Color(0.93, 0.87, 0.78)
const DIM := Color(0.66, 0.6, 0.53)

var progress: Node
var mode := ""
var tab := 0
var bag_tab := 0
var selected = null            # selected item Dictionary or null
var ench_index := -1
var ench_options: Array = []
var root: Control
var header: Label
var res_label: Label
var res_box: HBoxContainer
var tabs_box: HBoxContainer
var body: HBoxContainer
var popup: Control
var toast: Label
var toast_t := 0.0
var _scroll_keep := {}
var _tex_cache := {}
var classic: Array = []        # frame pieces of the hero screen, hidden for the painted panels
var panel_root: Control
var page := 0
var asp_page := 0
var sort_mode := 1          # 0 newest, 1 power, 2 slot
const SORT_NAMES := ["новые", "по мощности", "по типу"]
var asp_sel := ""
const PW := 1672.0
const PH := 941.0
# hit areas in panel image pixels (assets/ui/panel_*.png)
const L := {
	"smith": {"tab0": [150, 140, 370, 246], "tab1": [384, 140, 604, 246], "grid": [140, 288, 906, 736, 8, 4],
		"big": [1140, 168, 1316, 348], "lines": [990, 360, 1488, 520, 4], "res0": [1058, 566, 1116, 608],
		"res1": [1250, 566, 1310, 608], "res2": [1450, 566, 1508, 608], "go": [950, 652, 1320, 766],
		"alt": [1336, 662, 1516, 752], "close": [1486, 72, 1574, 156], "pager": [140, 742, 906, 790], "info": [730, 150, 900, 236], "gems": [614, 162, 722, 226]},
	"ench": {"tab0": [132, 150, 404, 260], "tab1": [420, 150, 694, 260], "grid": [92, 308, 858, 800, 7, 4],
		"big": [1182, 180, 1300, 300], "bars": [1024, 352, 1482, 548, 4], "card0": [1027, 572, 1141, 688],
		"card1": [1362, 572, 1476, 688], "res0": [990, 733, 1086, 775], "res1": [1475, 733, 1574, 775],
		"go": [1102, 735, 1394, 826], "close": [1542, 64, 1620, 146], "gems": [706, 168, 820, 242], "pager": [92, 806, 858, 850]},
}
var _k := 1.0
var _off := Vector2.ZERO


func _ready() -> void:
	layer = 40
	process_mode = Node.PROCESS_MODE_ALWAYS
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.theme = _theme()
	root.visible = false
	add_child(root)
	var bg := ColorRect.new()
	bg.color = Color(0.045, 0.028, 0.028, 1.0)
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_child(bg)
	var frame := Panel.new()
	frame.set_anchors_preset(Control.PRESET_FULL_RECT)
	frame.offset_left = 4
	frame.offset_top = 4
	frame.offset_right = -4
	frame.offset_bottom = -4
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fs := StyleBoxFlat.new()
	fs.bg_color = Color(0, 0, 0, 0)
	fs.border_color = BRONZE.darkened(0.25)
	fs.set_border_width_all(3)
	fs.set_corner_radius_all(10)
	frame.add_theme_stylebox_override("panel", fs)
	root.add_child(frame)
	classic.append(frame)
	var v := VBoxContainer.new()
	v.set_anchors_preset(Control.PRESET_FULL_RECT)
	v.offset_left = 30
	v.offset_right = -30
	v.offset_top = 14
	v.offset_bottom = -14
	v.add_theme_constant_override("separation", 6)
	root.add_child(v)
	classic.append(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	header = Label.new()
	header.add_theme_font_size_override("font_size", 20)
	header.add_theme_color_override("font_color", Color(1.0, 0.62, 0.3))
	header.custom_minimum_size = Vector2(300, 0)
	top.add_child(header)
	res_label = Label.new()
	res_label.visible = false
	top.add_child(res_label)
	# resources with their pictures: gold, iron, demon steel, soul ash
	res_box = HBoxContainer.new()
	res_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	res_box.alignment = BoxContainer.ALIGNMENT_END
	res_box.add_theme_constant_override("separation", 4)
	top.add_child(res_box)
	for k in ["gold", "iron", "steel", "ash"]:
		var ic := TextureRect.new()
		ic.texture = _tex("res_" + k)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(26, 26)
		res_box.add_child(ic)
		var l := Label.new()
		l.name = "res_" + k
		l.add_theme_font_size_override("font_size", 14)
		l.custom_minimum_size = Vector2(0, 26)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		res_box.add_child(l)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(8, 0)
		res_box.add_child(gap)
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(52, 0)
	top.add_child(spacer)
	tabs_box = HBoxContainer.new()
	tabs_box.add_theme_constant_override("separation", 6)
	v.add_child(tabs_box)
	body = HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 8)
	v.add_child(body)
	# frame ornaments from the mock-up
	_deco("corner_tl", Vector2(0, 0), Vector2(50, 50), Control.PRESET_TOP_LEFT)
	_deco("corner_tr", Vector2(-50, 0), Vector2(50, 50), Control.PRESET_TOP_RIGHT)
	_deco("corner_bl", Vector2(0, -50), Vector2(50, 50), Control.PRESET_BOTTOM_LEFT)
	_deco("corner_br", Vector2(-50, -50), Vector2(50, 50), Control.PRESET_BOTTOM_RIGHT)
	_deco("demon_top", Vector2(-62, -14), Vector2(124, 64), Control.PRESET_CENTER_TOP)
	var close := TextureButton.new()
	close.texture_normal = _tex("close")
	close.ignore_texture_size = true
	close.stretch_mode = TextureButton.STRETCH_SCALE
	close.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	close.offset_left = -52
	close.offset_top = 10
	close.offset_right = -14
	close.offset_bottom = 48
	close.pressed.connect(close_menu)
	root.add_child(close)
	classic.append(close)
	panel_root = Control.new()
	panel_root.set_anchors_preset(Control.PRESET_FULL_RECT)
	panel_root.visible = false
	root.add_child(panel_root)
	popup = Control.new()
	popup.set_anchors_preset(Control.PRESET_FULL_RECT)
	popup.visible = false
	root.add_child(popup)
	toast = Label.new()
	toast.add_theme_font_size_override("font_size", 17)
	toast.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	toast.add_theme_color_override("font_outline_color", Color(0, 0, 0))
	toast.add_theme_constant_override("outline_size", 5)
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	toast.offset_top = -46
	toast.offset_bottom = -20
	toast.offset_left = -300
	toast.offset_right = 300
	toast.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(toast)


func _deco(name: String, pos: Vector2, size: Vector2, preset: int) -> void:
	var t := TextureRect.new()
	t.texture = _tex(name)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.set_anchors_preset(preset)
	t.offset_left = pos.x
	t.offset_top = pos.y
	t.offset_right = pos.x + size.x
	t.offset_bottom = pos.y + size.y
	root.add_child(t)
	classic.append(t)


func _tex(name: String) -> Texture2D:
	if not _tex_cache.has(name):
		_tex_cache[name] = load(UI + name + ".png")
	return _tex_cache[name]


func _process(delta: float) -> void:
	if toast_t > 0.0:
		toast_t -= delta
		toast.modulate.a = clampf(toast_t, 0.0, 1.0)
	if ann_t > 0.0 and ann != null:
		ann_t -= delta
		ann.modulate.a = clampf(ann_t / 0.6, 0.0, 1.0)
		if ann_t <= 0.0:
			ann.visible = false


# ---------- big centre notice: a new or stronger aspect in the codex ----------
var ann: Control
var ann_t := 0.0
var ann_queue := []


func _codex_announce(a: String, old_v: float, new_v: float) -> void:
	if not root.visible or not Items.ASPECTS.has(a):
		return   # outside menus the game shows it on the HUD
	var nm := String(Items.ASPECTS[a][0])
	var title := ("НОВЫЙ АСПЕКТ В КОДЕКСЕ" if old_v < 0.0 else "АСПЕКТ УСИЛЕН")
	var line := ("«%s» — %s из %s" % [nm, Items.aspect_num(a, new_v), Items.aspect_num(a, Items.aspect_max(a))]) if old_v < 0.0 else ("«%s»: %s → %s (максимум %s)" % [nm, Items.aspect_num(a, old_v), Items.aspect_num(a, new_v), Items.aspect_num(a, Items.aspect_max(a))])
	if ann != null and ann.visible and ann_t > 0.6:
		ann_queue.append([a, title, line])
		return
	_show_ann(a, title, line)


func _show_ann(a: String, title: String, line: String) -> void:
	if ann != null:
		ann.queue_free()
	var p := PanelContainer.new()
	var st := _box(Color(0.1, 0.05, 0.02, 0.97), Items.ASPECT_COLOR, 3)
	st.set_content_margin_all(16)
	p.add_theme_stylebox_override("panel", st)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	p.custom_minimum_size = Vector2(520, 0)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	if ResourceLoader.exists(UI + "asp_" + a + ".png"):
		var ic := TextureRect.new()
		ic.texture = _tex("asp_" + a)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.custom_minimum_size = Vector2(84, 84)
		h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	v.add_child(_text(title, 22, Color(1.0, 0.75, 0.3)))
	_wrap(v, line, 16, PARCH)
	_wrap(v, Items.aspect_text(a, float((progress.get("codex") as Dictionary)[a])), 13, DIM)
	root.add_child(p)
	ann = p
	ann_t = 3.0
	get_tree().create_timer(3.0, true, false, true).timeout.connect(_next_ann)


func _next_ann() -> void:
	if not ann_queue.is_empty():
		var n: Array = ann_queue.pop_front()
		_show_ann(String(n[0]), String(n[1]), String(n[2]))


func is_open() -> bool:
	return root.visible


func open(which: String) -> void:
	mode = which
	tab = 0
	page = 0
	bag_tab = 0
	selected = null
	ench_index = -1
	ench_options = []
	asp_sel = ""
	gem_sock = -1
	bulk_confirm = -1
	if help_layer != null:
		help_layer.visible = false
	_sheet_close()
	root.visible = true
	get_tree().paused = true
	get_viewport().disable_3d = true   # the world is hidden behind the menu: don't draw it
	if not progress.is_connected("changed", Callable(self, "_refresh")):
		progress.connect("changed", Callable(self, "_refresh"))
	if not progress.is_connected("codex_up", Callable(self, "_codex_announce")):
		progress.connect("codex_up", Callable(self, "_codex_announce"))
	_refresh()


func close_menu() -> void:
	popup.visible = false
	if help_layer != null:
		help_layer.visible = false
	_sheet_close()
	root.visible = false
	get_viewport().disable_3d = false
	get_tree().paused = false
	closed.emit()


func close() -> void:
	close_menu()


func _say(text: String) -> void:
	toast.text = text
	toast_t = 2.2
	toast.modulate.a = 1.0


# ---------- layout ----------

func _refresh() -> void:
	if not root.visible:
		return
	var painted := false   # v0.50: the masters use the readable workshop screens
	header.remove_theme_color_override("font_color")
	for n in classic:
		(n as CanvasItem).visible = not painted
	panel_root.visible = painted
	if painted:
		_build_panel()
		_update_popup()
		return
	for c in body.get_children():
		for sc in c.find_children("*", "ScrollContainer", true, false):
			_scroll_keep[String(sc.name)] = (sc as ScrollContainer).scroll_vertical
		body.remove_child(c)
		c.queue_free()
	for c in tabs_box.get_children():
		tabs_box.remove_child(c)
		c.queue_free()
	var m: Dictionary = progress.get("mats")
	res_label.text = "Золото %d  ·  Железо %d  ·  Сталь %d  ·  Пепел %d" % [int(progress.get("gold")), int(m["iron"]), int(m["steel"]), int(m["ash"])]
	(res_box.get_node("res_gold") as Label).text = str(int(progress.get("gold")))
	for k in ["iron", "steel", "ash"]:
		(res_box.get_node("res_" + k) as Label).text = str(int(m[k]))
	tabs_box.visible = mode in ["smith", "ench"]
	if mode == "stash":
		selected = null
	match mode:
		"char":
			header.text = "ГЕРОЙ  ·  уровень %d" % int(progress.get("level"))
			_hero_screen()
		"smith":
			header.text = "КУЗНИЦА — что улучшить или разобрать?"
			_work_screen()
		"ench":
			header.text = "ЗАЧАРОВАТЕЛЬНИЦА — как изменить вещь?"
			_work_screen()
		"bosses":
			header.text = "ВЫЗОВ БОССА"
			_bosses_screen()
		"arsenal":
			header.text = "АРСЕНАЛ"
			_arsenal_screen()
		"choice":
			header.text = choice_title
			_choice_screen()
		"hall":
			header.text = "ЗАЛ ТРОФЕЕВ"
			_hall_screen()
		"stash":
			header.text = "СУНДУК"
			_stash_screen()
	_update_popup()


const BOSSES := ["Привратник Бездны", "Пламенный Колдун", "Пожиратель Душ", "Архимаг Пустоты", "Малгарот"]


func _scroll_list(key: String) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.name = key
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(sc)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 6)
	sc.add_child(v)
	if _scroll_keep.has(key):
		sc.set_deferred("scroll_vertical", int(_scroll_keep[key]))
	return v


func _nopot(t: int) -> void:
	nopot_requested.emit(t)


func _goal_nopot(t: int) -> void:
	progress.call("set_goal", {"kind": "nopot", "tier": t})
	_say("Цель отмечена")


func _goal_unique(uid: String) -> void:
	progress.call("set_goal", {"kind": "unique", "uid": uid})
	_say("Цель отмечена")


func _bosses_screen() -> void:
	var v := _scroll_list("bosses")
	var keys := int(progress.get("vault_keys"))
	var vb := _button("СОКРОВИЩНИЦА ТРИКСТЕРА · ключей: %d" % keys, Callable(self, "_vault"))
	vb.disabled = keys <= 0
	v.add_child(vb)
	v.add_child(_text("Ключи изредка падают с обычных демонов (с 3-й волны). Внутри три сундука и три беса-ключника — лови их за 60 секунд.", 12, DIM))
	var best := int(progress.get("best_wave"))
	var tro: Dictionary = progress.get("trophies")
	for t in range(BOSSES.size()):
		var beaten := best >= 10 * (t + 1)
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _box(Color(0.09, 0.05, 0.05, 0.92), BRONZE.darkened(0.3)))
		v.add_child(p)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		p.add_child(row)
		if ResourceLoader.exists(UI + "boss_%d.png" % t):
			var pic := TextureRect.new()
			pic.texture = _tex("boss_%d" % t)
			pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			pic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			pic.custom_minimum_size = Vector2(96, 96)
			if not beaten:
				pic.modulate = Color(0.45, 0.4, 0.4)
			row.add_child(pic)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		var n := int(tro.get(str(t), 0))
		info.add_child(_text("%s  ·  волна %d  ·  %s" % [BOSSES[t], 10 * (t + 1), "побеждён" if beaten else "ещё не побеждён"], 16, Color(1.0, 0.7, 0.4) if beaten else DIM))
		var names := []
		for uid in Items.uniques_of(t):
			names.append(String(Items.UNIQUES[uid][0]))
		info.add_child(_text("Повышенный шанс: " + ", ".join(PackedStringArray(names)), 13, Items.UNIQUE_COLOR))
		var rn := []
		for r in Items.RUNES:
			if int(Items.RUNES[r][3]) == t:
				rn.append(String(Items.RUNES[r][0]) + (" ✔" if (progress.get("runes") as Dictionary).has(r) else ""))
		if not rn.is_empty():
			info.add_child(_text("Руны: " + ", ".join(PackedStringArray(rn)), 13, Items.RUNE_COLOR))
		info.add_child(_text("Трофеи: %d  ·  %d трофеев = вещь на выбор" % [n, Items.TROPHY_PRICE], 12, INK))
		var btns := GridContainer.new()
		btns.columns = 2
		btns.add_theme_constant_override("h_separation", 6)
		btns.add_theme_constant_override("v_separation", 6)
		row.add_child(btns)
		var go := _button("Вызвать", Callable(self, "_call_boss").bind(t))
		go.custom_minimum_size = Vector2(200, 40)
		go.disabled = not beaten and t != 4
		if t == 4 and not beaten:
			go.text = "Пробный вызов"   # Malgarot can be tried early; he is matched to your wave
		btns.add_child(go)
		var np: Dictionary = (progress.get("nopot") as Dictionary).get(str(t), {})
		var nps := "Без зелий" + (" ✔" if bool(np.get("done", false)) else (" (рекорд %d%%)" % int(round(float(np["best"]) * 100.0)) if np.has("best") else ""))
		var nb := _button(nps, Callable(self, "_nopot").bind(t))
		nb.add_theme_font_size_override("font_size", 12)
		nb.disabled = not beaten
		btns.add_child(nb)
		var gb := _button("Цель: без зелий", Callable(self, "_goal_nopot").bind(t))
		gb.add_theme_font_size_override("font_size", 12)
		btns.add_child(gb)
		for uid in Items.uniques_of(t):
			if t < 4:
				var ub := _button("Цель: " + String(Items.UNIQUES[uid][0]), Callable(self, "_goal_unique").bind(String(uid)))
				ub.add_theme_font_size_override("font_size", 12)
				btns.add_child(ub)
		if n >= Items.TROPHY_PRICE:
			for uid in Items.uniques_of(t):
				var tb := _button("Обменять: " + String(Items.UNIQUES[uid][0]), Callable(self, "_trade").bind(t, String(uid)))
				tb.add_theme_font_size_override("font_size", 12)
				btns.add_child(tb)


func open_choice(title: String, text: String, labels: Array) -> void:
	choice_title = title
	choice_text = text
	choice_labels = labels
	open("choice")


func _choice_screen() -> void:
	var v := _scroll_list("choice")
	var l := _text(choice_text, 17, INK)
	v.add_child(l)
	for i in range(choice_labels.size()):
		var b := _button(String(choice_labels[i]), Callable(self, "_choose").bind(i))
		b.custom_minimum_size = Vector2(0, 52)
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		v.add_child(b)


func _choose(i: int) -> void:
	# report first: the answer may queue the next question, which opens once this one closes
	choice_made.emit(i)
	close_menu()


func _gems_screen() -> void:
	# pick an item on the left; on the right: its sockets, the stones you own, combining
	var left := VBoxContainer.new()
	body.add_child(left)
	left.add_child(_caption("Вещи — выбери, куда вставить камень"))
	left.add_child(_item_grid(_sorted(_all_items()), 6, "gm_items", 6 * (CELL + 4)))
	var right := _scroll_list("gm_right")
	var it = selected
	if it != null:
		right.add_child(_text(Items.display_name(it), 16, Items.RARITY_COLORS[int(it["rarity"])]))
		var n := int(it.get("sockets", 0))
		var mx := Items.max_sockets(String(it["slot"]))
		right.add_child(_text("Гнёзда: %d / %d" % [n, mx], 13, DIM))
		var gl: Array = it.get("gems", [])
		for i in range(n):
			if i < gl.size():
				var p := String(gl[i]).split(":")
				var gb := Items.gem_bonus(String(p[0]), int(p[1]), String(it["slot"]))
				var eb := _button("Извлечь целым: %s — %s" % [Items.gem_name(String(p[0]), int(p[1])), gb[2]], Callable(self, "_gem_out").bind(i))
				eb.add_theme_font_size_override("font_size", 12)
				eb.add_theme_color_override("font_color", Items.GEMS[String(p[0])][1])
				right.add_child(eb)
			else:
				right.add_child(_text("◇ пустое гнездо", 13, DIM))
		if n < mx:
			var c := Items.socket_cost(it)
			var sb := _button("Кузнец: добавить гнездо — %d золота, %d стали" % [int(c["gold"]), int(c["steel"])], Callable(self, "_gem_socket"))
			sb.add_theme_font_size_override("font_size", 12)
			sb.disabled = not bool(progress.call("can_pay", c))
			right.add_child(sb)
	else:
		right.add_child(_text("Выбери вещь слева. Камень даёт разный бонус в оружии, броне и украшениях.", 13, DIM))
	right.add_child(_caption("Твои камни"))
	var gems: Dictionary = progress.get("gems")
	if gems.is_empty():
		right.add_child(_text("Пока нет. Камни выпадают за пройденные волны, в Бездне и у боссов.", 12, DIM))
	var keys := gems.keys()
	keys.sort()
	for k in keys:
		var p := String(k).split(":")
		var g := String(p[0])
		var q := int(p[1])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var fx: Dictionary = Items.GEM_FX[g]
		var what := ""
		var can_put := false
		if it != null:
			what = String(Items.gem_bonus(g, q, String(it["slot"]))[2])
			can_put = (it.get("gems", []) as Array).size() < int(it.get("sockets", 0))
		else:
			what = "оружие: %s · броня: %s · украшения: %s" % [fx["weapon"][2], fx["armor"][2], fx["jewel"][2]]
		var ib := _button("%s ×%d\n%s" % [Items.gem_name(g, q), int(gems[k]), what], Callable(self, "_gem_in").bind(String(k)))
		ib.add_theme_font_size_override("font_size", 11)
		ib.add_theme_color_override("font_color", Items.GEMS[g][1])
		ib.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		ib.alignment = HORIZONTAL_ALIGNMENT_LEFT
		ib.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		ib.disabled = not can_put
		row.add_child(ib)
		if q < 2:
			var cb := _button("3 → 1\n%s" % Items.GEM_Q[q + 1].to_lower(), Callable(self, "_gem_merge").bind(String(k)))
			cb.add_theme_font_size_override("font_size", 11)
			cb.custom_minimum_size = Vector2(96, 40)
			cb.disabled = int(gems[k]) < 3
			row.add_child(cb)
		right.add_child(row)


func _gem_in(k: String) -> void:
	if selected != null and progress.call("gem_insert", selected, k):
		_say("Камень вставлен")


func _gem_out(i: int) -> void:
	if selected != null:
		progress.call("gem_extract", selected, i)
		_say("Камень извлечён")


func _gem_socket() -> void:
	if selected != null and progress.call("add_socket", selected):
		_say("Кузнец пробил гнездо")


func _gem_merge(k: String) -> void:
	if progress.call("gem_combine", k):
		_say("Камни объединены")
	_refresh()


func _gem_lines(box: VBoxContainer, it: Dictionary) -> void:
	var n := int(it.get("sockets", 0))
	if n <= 0:
		return
	var gl: Array = it.get("gems", [])
	for i in range(n):
		if i < gl.size():
			var p := String(gl[i]).split(":")
			var row := HBoxContainer.new()
			var ic := TextureRect.new()
			ic.texture = _tex("gem_%s_%s" % [p[0], p[1]])
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ic.custom_minimum_size = Vector2(24, 24)
			row.add_child(ic)
			_wrap(row, "%s: %s" % [Items.gem_name(String(p[0]), int(p[1])), Items.gem_bonus(String(p[0]), int(p[1]), String(it["slot"]))[2]], 12, Items.GEMS[String(p[0])][1])
			box.add_child(row)
		else:
			box.add_child(_text("◇ пустое гнездо", 12, DIM))


func _stash_screen() -> void:
	# tap an item to move it between the bag and the chest
	var left := VBoxContainer.new()
	body.add_child(left)
	var bag: Array = progress.get("bag")
	left.add_child(_caption("Сумка %d / %d — нажми, чтобы убрать в сундук" % [bag.size(), ProgressScript.BAG_SIZE]))
	left.add_child(_item_grid(_sorted(bag), 6, "st_bag", 6 * (CELL + 4)))
	var right := VBoxContainer.new()
	body.add_child(right)
	var st: Array = progress.get("stash")
	right.add_child(_caption("Сундук %d / %d — нажми, чтобы взять" % [st.size(), ProgressScript.STASH_SIZE]))
	right.add_child(_item_grid(_sorted(st), 6, "st_chest", 6 * (CELL + 4)))
	var sb := _button("Сортировка: " + SORT_NAMES[sort_mode], Callable(self, "_cycle_sort"))
	sb.add_theme_font_size_override("font_size", 12)
	right.add_child(sb)


func _hall_screen() -> void:
	var v := _scroll_list("hall")
	var h: Dictionary = progress.get("hall")
	v.add_child(_text("Каждая первая победа над сюжетным боссом зажигает его жаровню в лагере. Испытание: отрази щитом 3 атаки за бой и победи — пламя станет фиолетовым.", 13, DIM))
	for t in range(BOSSES.size()):
		var rec: Dictionary = h.get(str(t), {})
		var txt := "%s — ещё не побеждён" % BOSSES[t]
		var col := DIM
		if not rec.is_empty():
			txt = "%s%s\nПервая победа: умение «%s»%s\nЛучшее время: %d:%02d" % [BOSSES[t], "  ✦ испытание пройдено" if bool(rec.get("purple", false)) else "",
					String(rec.get("skill", "")), (", комплекты: " + String(rec["sets"])) if String(rec.get("sets", "")) != "" else "",
					int(rec.get("time", 0)) / 60, int(rec.get("time", 0)) % 60]
			col = Color(0.8, 0.6, 1.0) if bool(rec.get("purple", false)) else Color(1.0, 0.7, 0.4)
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _box(Color(0.09, 0.05, 0.05, 0.92), BRONZE.darkened(0.3)))
		p.add_child(_text(txt, 14, col))
		v.add_child(p)


func _call_boss(t: int) -> void:
	boss_requested.emit(t)


func _vault() -> void:
	vault_requested.emit()


func _trade(t: int, uid: String) -> void:
	var il := maxi(10 * (t + 1), int(progress.get("best_wave")) - 5)
	var it: Dictionary = progress.call("trade_trophies", t, uid, il)
	if not it.is_empty():
		_say("Получено: %s" % String(it["name"]))


func _arsenal_screen() -> void:
	var v := _scroll_list("arsenal")
	var kit := String(progress.get("kit"))
	var lo: Dictionary = progress.get("loadouts")
	v.add_child(_text("Сохрани текущее снаряжение и умение в ячейку, потом надевай одним нажатием. Вещи из ячеек не трогает массовая разборка.", 13, DIM))
	for key in ["clear", "boss"]:
		var p := PanelContainer.new()
		p.add_theme_stylebox_override("panel", _box(Color(0.09, 0.05, 0.05, 0.92), BRONZE.darkened(0.3)))
		v.add_child(p)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		p.add_child(row)
		var title := "ЗАЧИСТКА" if key == "clear" else "БОСС"
		var desc := "пусто"
		if lo.has(key):
			var sk := String(lo[key].get("skill", ""))
			desc = "%d вещей · умение: %s" % [(lo[key]["gear"] as Dictionary).size(), String(Items.SKILLS[sk][0]) if Items.SKILLS.has(sk) else "—"]
		var l := _text("%s\n%s" % [title, desc], 15, INK)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		var sv := _button("Сохранить текущее", Callable(progress, "save_loadout").bind(key))
		sv.disabled = kit != ""
		row.add_child(sv)
		var wr := _button("Надеть", Callable(self, "_wear").bind(key))
		wr.disabled = kit != "" or not lo.has(key)
		row.add_child(wr)
	v.add_child(_text("ГОТОВЫЕ ТЕСТОВЫЕ НАБОРЫ (вещи под твою лучшую волну, снимаются целиком):", 14, Color(1.0, 0.62, 0.3)))
	v.add_child(_text("Сейчас: " + String(ProgressScript.KIT_NAMES[kit]), 14, INK))
	var nk: String = progress.call("next_kit")
	v.add_child(_button("Надеть: " + String(ProgressScript.KIT_NAMES[nk]), Callable(self, "_kit")))


func _wear(key: String) -> void:
	if progress.call("wear_loadout", key):
		_say("Сборка надета")


func _kit() -> void:
	var k: String = progress.call("switch_kit")
	_say("Набор: " + String(ProgressScript.KIT_NAMES[k]))


func _tabs(names: Array) -> void:
	for i in range(names.size()):
		var b := _button(String(names[i]), Callable(self, "_set_tab").bind(i))
		b.custom_minimum_size = Vector2(190, 36)
		if i == tab:
			b.add_theme_color_override("font_color", Color(1.0, 0.72, 0.38))
			b.add_theme_stylebox_override("normal", _box(Color(0.36, 0.09, 0.05, 0.97), BRONZE))
		tabs_box.add_child(b)


func _set_tab(i: int) -> void:
	tab = i
	page = 0
	bulk_confirm = -1
	if mode != "smith" and mode != "ench":
		selected = null
		ench_index = -1
		ench_options = []
		_scroll_keep.clear()
	elif mode == "smith" and _op() == "salvage" and selected != null and progress.call("is_equipped", selected):
		pass   # stays chosen: the screen explains that worn items must be taken off first
	_refresh()


func _select(it) -> void:
	if mode == "stash" and it != null:
		# the chest: a tap moves the item across
		progress.call("stash_move", it)
		return
	if it != selected:
		ench_index = -1
		ench_options = []
		gem_sock = -1
		bulk_confirm = -1
	selected = it
	_refresh()


# ---------- hero screen: stats | gear | bag ----------

func _hero_screen() -> void:
	var area := Control.new()
	area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	area.mouse_filter = Control.MOUSE_FILTER_PASS
	body.add_child(area)
	_stats_panel(area)
	_gear_panel(area)
	_bag_panel(area)


func _place(parent: Control, c: Control, pos: Vector2, size: Vector2) -> Control:
	parent.add_child(c)
	c.position = pos
	c.size = size
	return c


func _stats_panel(area: Control) -> void:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", _box(Color(0.07, 0.05, 0.05, 0.9), BRONZE.darkened(0.4)))
	_place(area, p, Vector2(0, 0), Vector2(190, 470))
	var lvl := int(progress.get("level"))
	var need: int = progress.call("xp_needed", lvl)
	_place(p, _text("Уровень %d" % lvl, 19, Color(1.0, 0.75, 0.4)), Vector2(12, 8), Vector2(180, 24))
	var xb := ProgressBar.new()
	xb.max_value = need
	xb.value = int(progress.get("xp"))
	xb.show_percentage = false
	xb.add_theme_stylebox_override("background", _box(Color(0.12, 0.08, 0.05), BRONZE.darkened(0.5)))
	var fill := StyleBoxFlat.new()
	fill.bg_color = Color(0.92, 0.66, 0.18)
	xb.add_theme_stylebox_override("fill", fill)
	_place(p, xb, Vector2(12, 36), Vector2(166, 9))
	_place(p, _text("Опыт %d / %d" % [int(progress.get("xp")), need], 12, DIM), Vector2(12, 46), Vector2(180, 18))
	var s: Dictionary = progress.call("stats")
	var rows := [
		["st_attack", "Урон", "%d" % int(round(float(s["weapon"]) * float(s["dmg_mult"])))],
		["st_armor", "Броня", "%d" % int(s["armor"])],
		["st_hp", "Здоровье", "%d" % int(s["max_hp"])],
		["st_crit", "Крит", "%.1f%% / +%d%%" % [s["crit"], int(s["critdmg"])]],
		["st_speed", "Уклонение", "%.1f%%" % s["dodge"]],
	]
	var y := 70.0
	for r in rows:
		var ic := TextureRect.new()
		ic.texture = _tex(String(r[0]))
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		_place(p, ic, Vector2(8, y), Vector2(32, 32))
		_place(p, _text(String(r[1]), 12, DIM), Vector2(46, y - 1), Vector2(150, 16))
		_place(p, _text(String(r[2]), 15, INK), Vector2(46, y + 13), Vector2(150, 20))
		y += 38.0
	var div := TextureRect.new()
	div.texture = _tex("divider")
	div.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	div.stretch_mode = TextureRect.STRETCH_SCALE
	_place(p, div, Vector2(8, y), Vector2(174, 18))
	y += 22.0
	var pts := int(progress.get("points"))
	_place(p, _text("Очки: %d" % pts, 15, Color(1.0, 0.85, 0.3) if pts > 0 else DIM), Vector2(12, y), Vector2(180, 20))
	y += 24.0
	var attrs: Dictionary = progress.get("attrs")
	var names := {"str": "Сила", "dex": "Ловкость", "vit": "Живучесть", "int": "Интеллект"}
	for k in ["str", "dex", "vit", "int"]:
		_place(p, _text("%s  %d" % [names[k], int(attrs[k])], 15, INK), Vector2(12, y + 6), Vector2(130, 22))
		var b := _button("+", Callable(progress, "spend_point").bind(k))
		b.disabled = pts <= 0
		_place(p, b, Vector2(138, y), Vector2(44, 36))
		y += 40.0


func _gear_panel(area: Control) -> void:
	var bd := TextureRect.new()
	bd.texture = _tex("backdrop")
	bd.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bd.stretch_mode = TextureRect.STRETCH_SCALE
	_place(area, bd, Vector2(198, 0), Vector2(292, 470))
	var eq: Dictionary = progress.get("equipped")
	for i in range(Items.SLOTS.size()):
		var slot: String = Items.SLOTS[i]
		var col := 0 if i < 5 else 1
		var row := i % 5
		var pos := Vector2(206 + col * 204, 10 + row * 92)
		var it = eq.get(slot)
		var c: Button
		if it == null:
			c = _empty_slot(slot)
		else:
			c = _cell(it)
		_place(area, c, pos, Vector2(68, 68))
		var lab := _text(Items.SLOT_NAMES[slot], 10, DIM)
		lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(area, lab, pos + Vector2(-10, 69), Vector2(88, 14))
	var sc: Dictionary = progress.call("stats")
	var summ := _text("Сила %d\nЛовкость %d\nЖивучесть %d\nИнтеллект %d\n\nВосст. %.1f/с\nЛечение %.1f\nСопр. магии %d%%\nЗолото +%d%%" % [
			int(sc["str"]), int(sc["dex"]), int(sc["vit"]), int(sc["int"]), sc["regen"], sc["leech"], int(sc["magres"]), int(sc["gold"])], 12, Color(0.85, 0.72, 0.6))
	summ.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(area, summ, Vector2(282, 120), Vector2(124, 200))
	var sets_txt := ""
	for sid in Items.SETS:
		var n: int = progress.call("set_count", sid)
		if n > 0:
			sets_txt += "%s %d/%d\n" % [Items.SETS[sid]["name"], n, Items.set_slots(sid).size()]
	if sets_txt != "":
		var sl := _text(sets_txt, 11, Items.RARITY_COLORS[Items.SET_RARITY])
		sl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(area, sl, Vector2(278, 312), Vector2(132, 80))
	var all := _button("Все\nхарактеристики", Callable(self, "_show_sheet"))
	all.add_theme_font_size_override("font_size", 12)
	_place(area, all, Vector2(282, 398), Vector2(124, 50))


func _bag_panel(area: Control) -> void:
	var x0 := 496.0
	var t0 := TextureButton.new()
	t0.texture_normal = _tex("tab_items_on" if bag_tab == 0 else "tab_items_off")
	t0.ignore_texture_size = true
	t0.stretch_mode = TextureButton.STRETCH_SCALE
	t0.pressed.connect(_set_bag_tab.bind(0))
	_place(area, t0, Vector2(x0, 0), Vector2(140, 42))
	var t1 := TextureButton.new()
	t1.texture_normal = _tex("tab_mats_on" if bag_tab == 1 else "tab_mats_off")
	t1.ignore_texture_size = true
	t1.stretch_mode = TextureButton.STRETCH_SCALE
	t1.pressed.connect(_set_bag_tab.bind(1))
	_place(area, t1, Vector2(x0 + 146, 0), Vector2(140, 42))
	var bag: Array = progress.get("bag")
	var t2 := _button("Умения", _set_bag_tab.bind(2))
	if bag_tab == 2:
		t2.add_theme_stylebox_override("normal", _box(Color(0.36, 0.09, 0.05, 0.97), BRONZE))
	_place(area, t2, Vector2(x0 + 292, 2), Vector2(112, 38))
	if bag_tab == 0:
		_place(area, _text("%d / %d" % [bag.size(), ProgressScript.BAG_SIZE], 12, DIM), Vector2(x0 + 340, 452), Vector2(70, 18))
	if bag_tab == 1 or bag_tab == 2:
		# a scrolling column: rows take the height their text needs, nothing overlaps
		var sc := ScrollContainer.new()
		sc.name = "tab_scroll_%d" % bag_tab
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		_place(area, sc, Vector2(x0, 46), Vector2(410, 424))
		if _scroll_keep.has(sc.name):
			sc.set_deferred("scroll_vertical", int(_scroll_keep[sc.name]))
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 4)
		sc.add_child(col)
		if bag_tab == 1:
			_codex_column(col)
		else:
			_skills_column(col)
		return
	var grid := _item_grid(_sorted(bag), 6, "bag", 0.0, true)
	_place(area, grid, Vector2(x0, 50), Vector2(404, 396))
	var sb := _button("Сортировка: " + SORT_NAMES[sort_mode], Callable(self, "_cycle_sort"))
	sb.add_theme_font_size_override("font_size", 12)
	_place(area, sb, Vector2(x0, 450), Vector2(250, 30))


func _codex_column(col: VBoxContainer) -> void:
	var m: Dictionary = progress.get("mats")
	_wrap(col, "Золото %d · Железо %d · Сталь %d · Пепел %d" % [int(progress.get("gold")), int(m["iron"]), int(m["steel"]), int(m["ash"])], 13, INK)
	var gems: Dictionary = progress.get("gems")
	if not gems.is_empty():
		var parts := []
		for k in gems:
			var p := String(k).split(":")
			parts.append("%s ×%d" % [Items.gem_name(String(p[0]), int(p[1])), int(gems[k])])
		_wrap(col, "Камни: " + ", ".join(PackedStringArray(parts)), 12, Color(0.75, 0.88, 1.0))
	var head := HBoxContainer.new()
	_wrap(head, "КОДЕКС АСПЕКТОВ — хранит лучшую силу. Нажми на аспект, чтобы охотиться за ним.", 12, Color(1.0, 0.75, 0.45))
	head.add_child(_help_btn("aspect_rule"))
	col.add_child(head)
	var codex: Dictionary = progress.get("codex")
	var goal: Dictionary = progress.get("goal")
	var hunt := String(goal.get("id", "")) if String(goal.get("kind", "")) == "aspect" else ""
	for a in Items.ASPECTS:
		var known := codex.has(a)
		var nm := String(Items.ASPECTS[a][0])
		var line := ""
		if known:
			var v := float(codex[a])
			var done := v >= Items.aspect_max(a)
			line = "◆ %s  %s из %s%s\n%s" % [nm, Items.aspect_num(a, v), Items.aspect_num(a, Items.aspect_max(a)), "  ✓ максимум" if done else "", Items.aspect_text(a, v)]
		else:
			line = "◇ %s  (%s) — не изучен\n%s · чаще: %s" % [nm, Items.aspect_range(a), Items.aspect_text(a, Items.aspect_mid(a)), Items.SLOT_NAMES[String(Items.ASPECTS[a][4])]]
		if a == hunt:
			line = "[ОХОТА] " + line
		var b := _button(line, Callable(self, "_hunt").bind(String(a)))
		var ai := _icon(b, "asp_" + String(a), 44)
		if ai != null and not known:
			ai.modulate = Color(0.45, 0.42, 0.4)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 11)
		b.custom_minimum_size = Vector2(0, 40)
		var c: Color = Items.ASPECT_COLOR if known else Color(0.62, 0.58, 0.52)
		if a == hunt:
			c = Color(1.0, 0.9, 0.5)
			b.add_theme_stylebox_override("normal", _box(Color(0.36, 0.12, 0.04, 0.8), BRONZE))
		else:
			b.add_theme_stylebox_override("normal", _box(Color(0.07, 0.05, 0.045, 0.9), BRONZE.darkened(0.6)))
		for k in ["font_color", "font_hover_color", "font_pressed_color"]:
			b.add_theme_color_override(k, c)
		col.add_child(b)


func _skills_column(col: VBoxContainer) -> void:
	var lvl := int(progress.get("level"))
	var cur := String(progress.get("skill"))
	col.add_child(_text("УМЕНИЕ", 13, Color(1.0, 0.75, 0.45)))
	for id in Items.SKILLS:
		var info: Array = Items.SKILLS[id]
		var ok := lvl >= int(info[3])
		var b := _button("%s%s — перезарядка %d с\n%s" % ["◆ " if id == cur else "", info[0], int(info[2]), info[1] if ok else "Откроется на уровне %d" % int(info[3])], Callable(progress, "set_skill").bind(id))
		_icon(b, "skill_" + String(id), 48)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.add_theme_font_size_override("font_size", 11)
		b.custom_minimum_size = Vector2(0, 40)
		b.disabled = not ok
		if id == cur:
			b.add_theme_stylebox_override("normal", _box(Color(0.36, 0.09, 0.05, 0.97), BRONZE, 2))
		col.add_child(b)
	# runes: the sentence first, then the two halves side by side
	var head := HBoxContainer.new()
	_wrap(head, "РУНЫ", 13, Color(1.0, 0.75, 0.45))
	head.add_child(_help_btn("runes"))
	col.add_child(head)
	_wrap(col, _rune_phrase(), 12, Items.RUNE_COLOR)
	var owned: Dictionary = progress.get("runes")
	var cols := HBoxContainer.new()
	cols.add_theme_constant_override("separation", 6)
	col.add_child(cols)
	var kinds := ["cond", "fx"]
	var titles := ["1. Как набрать заряд", "2. Что произойдёт"]
	for c in range(2):
		var v := VBoxContainer.new()
		v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		v.add_theme_constant_override("separation", 4)
		cols.add_child(v)
		v.add_child(_text(titles[c], 12, Color(1.0, 0.75, 0.45)))
		for r in Items.runes_of(kinds[c]):
			var have: bool = owned.has(r)
			var on: bool = String(progress.get("rune_c" if c == 0 else "rune_e")) == String(r)
			var info: Array = Items.RUNES[r]
			var t := ("%s%s\n%s" % ["◆ " if on else "", info[0], info[2]]) if have else "✖ %s\nнайди у: %s" % [info[0], Items.BOSS_NAMES[int(info[3])]]
			var rb := _button(t, Callable(progress, "set_rune").bind(String(r)))
			_icon(rb, "rune_" + String(r), 40)
			rb.add_theme_font_size_override("font_size", 10)
			rb.alignment = HORIZONTAL_ALIGNMENT_LEFT
			rb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			rb.custom_minimum_size = Vector2(0, 40)
			rb.disabled = not have
			if on:
				rb.add_theme_stylebox_override("normal", _box(Color(0.05, 0.18, 0.3, 0.97), Items.RUNE_COLOR, 2))
			v.add_child(rb)


func _icon(b: Button, nm: String, px: int) -> TextureRect:
	# A fixed-size picture on the left of a button. It is a child, not the button's own
	# icon, so it never shrinks when the text changes (◆ on the chosen row) or on press.
	if not ResourceLoader.exists(UI + nm + ".png"):
		return null
	var tr := TextureRect.new()
	tr.texture = _tex(nm)
	tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tr.anchor_top = 0.5
	tr.anchor_bottom = 0.5
	tr.offset_left = 6
	tr.offset_right = 6 + px
	tr.offset_top = -px / 2.0
	tr.offset_bottom = px / 2.0
	b.add_child(tr)
	b.custom_minimum_size.y = maxf(b.custom_minimum_size.y, float(px) + 8.0)
	b.ready.connect(_pad_icon.bind(b, px), CONNECT_ONE_SHOT)
	return tr


func _pad_icon(b: Button, px: int) -> void:
	# make room for the picture in every state, keeping whatever style the button already has
	for k in ["normal", "hover", "pressed", "disabled"]:
		var sb := b.get_theme_stylebox(k)
		if sb == null:
			continue
		var d := sb.duplicate() as StyleBox
		d.content_margin_left = float(px) + 14.0
		b.add_theme_stylebox_override(k, d)


func _cycle_sort() -> void:
	sort_mode = (sort_mode + 1) % SORT_NAMES.size()
	_refresh()


static func _by_power(a, b) -> bool:
	return Items.power_score(a) > Items.power_score(b)


static func _by_slot(a, b) -> bool:
	var sa := Items.SLOTS.find(String(a["slot"]))
	var sb := Items.SLOTS.find(String(b["slot"]))
	if sa != sb:
		return sa < sb
	return Items.power_score(a) > Items.power_score(b)


func _sorted(list: Array) -> Array:
	var out := list.duplicate()
	if sort_mode == 0:
		out.reverse()
	elif sort_mode == 1:
		out.sort_custom(_by_power)
	else:
		out.sort_custom(_by_slot)
	return out


func _set_bag_tab(i: int) -> void:
	bag_tab = i
	selected = null
	_refresh()


# ---------- item popup (hero screen) ----------

func _update_popup() -> void:
	for c in popup.get_children():
		popup.remove_child(c)
		c.queue_free()
	popup.visible = mode == "char" and selected != null
	if not popup.visible:
		return
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.55)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(_shade_input)
	popup.add_child(shade)
	# compare-first item window: left the item, right what changes, bottom the decision
	var p := PanelContainer.new()
	var pst := _box(Color(0.07, 0.05, 0.045, 0.985), BRONZE, 2)
	pst.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", pst)
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 28
	p.offset_right = -28
	p.offset_top = 18
	p.offset_bottom = -18
	popup.add_child(p)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 14)
	p.add_child(h)
	var lsc := ScrollContainer.new()
	lsc.custom_minimum_size = Vector2(340, 0)
	lsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	h.add_child(lsc)
	var left := VBoxContainer.new()
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	left.add_theme_constant_override("separation", 4)
	lsc.add_child(left)
	_item_card(left, selected)
	_item_lines(left, selected, true)
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 6)
	h.add_child(right)
	var eq: Dictionary = progress.get("equipped")
	var worn: bool = progress.call("is_equipped", selected)
	var cur = eq.get(String(selected["slot"]))
	var now: Dictionary = progress.call("snapshot")
	var after: Dictionary
	if worn:
		right.add_child(_text("Надето. Если снять:", 16, Color(1.0, 0.7, 0.4)))
		after = progress.call("preview_remove", String(selected["slot"]))
	else:
		var head := "Если надеть вместо «%s»:" % Items.display_name(cur) if cur != null else "Если надеть (слот сейчас пуст):"
		var hl := _text(head, 16, Color(1.0, 0.7, 0.4))
		hl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right.add_child(hl)
		after = progress.call("preview", selected, {})
	var d := _diff(now, after)
	var rsc := ScrollContainer.new()
	rsc.name = "popup_diff"
	rsc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	rsc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	right.add_child(rsc)
	var dv := VBoxContainer.new()
	dv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dv.add_theme_constant_override("separation", 3)
	rsc.add_child(dv)
	if not worn and cur != null:
		# properties gained and lost against the worn item
		var ka := {}
		for a in cur["affixes"]:
			ka[String(a["k"])] = a
		var kb := {}
		for a in selected["affixes"]:
			kb[String(a["k"])] = a
		for k in kb:
			if not ka.has(k):
				dv.add_child(_text("+ Получишь свойство: " + Items.affix_line(selected, kb[k]), 12, GOOD))
		for k in ka:
			if not kb.has(k):
				dv.add_child(_text("− Потеряешь свойство: " + Items.affix_line(cur, ka[k]), 12, BAD))
	_show_diff(dv, d, after)
	# the decision: the main consequences stand right next to the button
	var line := ColorRect.new()
	line.color = BRONZE.darkened(0.4)
	line.custom_minimum_size = Vector2(0, 2)
	right.add_child(line)
	var warn: Array = d["warn"]
	for i in range(mini(3, warn.size())):
		var wl := _text(String(warn[i][0]), 13, BAD)
		wl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right.add_child(wl)
	if warn.size() > 3:
		right.add_child(_text("…и ещё %d потерь (выше в списке)" % (warn.size() - 3), 12, BAD))
	var btns := HBoxContainer.new()
	btns.add_theme_constant_override("separation", 10)
	right.add_child(btns)
	var kit_on := String(progress.get("kit")) != ""
	var main: Button
	if worn:
		main = _button("СНЯТЬ", Callable(self, "_unequip"))
	else:
		main = _button("НАДЕТЬ" if warn.is_empty() else "НАДЕТЬ ВСЁ РАВНО", Callable(self, "_equip"))
	main.custom_minimum_size = Vector2(220, 50)
	main.add_theme_font_size_override("font_size", 16)
	main.add_theme_stylebox_override("normal", _box(Color(0.3, 0.12, 0.05, 0.98), Color(1.0, 0.6, 0.25), 2))
	main.disabled = kit_on
	btns.add_child(main)
	_lock_btn(btns, selected)
	var cl := _button("Закрыть", Callable(self, "_select").bind(null))
	cl.custom_minimum_size = Vector2(140, 50)
	btns.add_child(cl)
	if kit_on:
		var kl := _text("Сейчас надет набор-образец. Вернись к своему снаряжению в Арсенале.", 12, BAD)
		kl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		right.add_child(kl)


func _affix_list(it: Dictionary) -> Array:
	var out := []
	for a in it["affixes"]:
		out.append(Items.affix_line(it, a))
	return out


func _shade_input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		_select(null)


func _equip() -> void:
	var it = selected
	selected = null
	progress.call("equip", it)


func _unequip() -> void:
	if (progress.get("bag") as Array).size() >= ProgressScript.BAG_SIZE:
		_say("Сумка полна")
		return
	var slot := String(selected["slot"])
	selected = null
	progress.call("unequip", slot)


# ---------- blacksmith ----------

func _all_items() -> Array:
	var out := []
	var eq: Dictionary = progress.get("equipped")
	for s in Items.SLOTS:
		if eq.get(s) != null:
			out.append(eq[s])
	out.append_array(_sorted(progress.get("bag")))
	return out


func _upgrade_tab() -> void:
	var mid := VBoxContainer.new()
	body.add_child(mid)
	mid.add_child(_caption("Выбери предмет (сначала надетые)"))
	mid.add_child(_item_grid(_all_items(), 8, "up", 8 * (CELL + 4)))
	var right := _detail_column()
	body.add_child(right)
	if selected == null:
		right.add_child(_text("Заточка усиливает основную характеристику на 10% и свойства на 5% за уровень. Максимум +5.", 14, DIM))
		return
	_details(right, selected)
	if int(selected["up"]) >= Items.MAX_UP:
		right.add_child(_text("Заточено до максимума", 15, Color(1.0, 0.8, 0.35)))
		return
	var c := Items.upgrade_cost(selected)
	right.add_child(_text("Цена заточки до +%d:" % (int(selected["up"]) + 1), 14, Color(0.8, 0.75, 0.68)))
	right.add_child(_text(_cost_text(c), 14, Color(1.0, 0.85, 0.45) if progress.call("can_pay", c) else Color(0.9, 0.35, 0.3)))
	var b := _button("Заточить", Callable(self, "_upgrade"))
	b.disabled = not progress.call("can_pay", c)
	right.add_child(b)


func _upgrade() -> void:
	if progress.call("upgrade", selected):
		_say("Заточено: " + Items.display_name(selected))


func _salvage_tab() -> void:
	var mid := VBoxContainer.new()
	body.add_child(mid)
	mid.add_child(_caption("Сумка (надетое не разбирается)"))
	mid.add_child(_item_grid(progress.get("bag"), 8, "salv", 8 * (CELL + 4)))
	var right := _detail_column()
	body.add_child(right)
	right.add_child(_button("Разобрать все обычные", Callable(self, "_salvage_all").bind(0)))
	right.add_child(_button("…и магические", Callable(self, "_salvage_all").bind(1)))
	right.add_child(_button("…и редкие", Callable(self, "_salvage_all").bind(2)))
	if selected == null:
		right.add_child(_text("Разбор даёт материалы для заточки: обычные и магические — Железо, редкие — ещё Дем. сталь, легендарные — Пепел души.", 13, DIM))
		return
	_details(right, selected)
	right.add_child(_text("Получишь: " + _cost_text(Items.salvage_yield(selected)), 14, Color(0.85, 0.8, 0.7)))
	right.add_child(_button("Разобрать", Callable(self, "_salvage_one")))


func _lock_btn(box: Container, it: Dictionary) -> void:
	var on := bool(it.get("locked", false))
	var b := _button("Снять замок" if on else "Заблокировать", Callable(self, "_toggle_lock").bind(it))
	b.custom_minimum_size = Vector2(170, 50)
	b.add_theme_font_size_override("font_size", 14)
	_icon(b, "lock", 28)
	if on:
		b.add_theme_stylebox_override("normal", _box(Color(0.3, 0.22, 0.06, 0.97), Color(1.0, 0.8, 0.35), 2))
	box.add_child(b)


func _toggle_lock(it: Dictionary) -> void:
	progress.call("toggle_lock", it)
	_say("Вещь заблокирована: её нельзя разобрать" if bool(it.get("locked", false)) else "Замок снят")


func _salvage_one() -> void:
	var y: Dictionary = progress.call("salvage", selected)
	selected = null
	_say("Получено: " + _cost_text(y))
	_refresh()


func _salvage_all(_unused: int) -> void:
	var n: int = progress.call("salvage_set", progress.get("salvage_pick"))
	bulk_confirm = -1
	if selected != null and not (progress.get("bag") as Array).has(selected) and not progress.call("is_equipped", selected):
		selected = null
	_say("Разобрано предметов: %d" % n)
	_refresh()


# ---------- enchantress ----------

func _enchant_tab() -> void:
	var mid := VBoxContainer.new()
	body.add_child(mid)
	mid.add_child(_caption("Выбери предмет"))
	mid.add_child(_item_grid(_all_items(), 7, "ench", 7 * (CELL + 4)))
	var right := _detail_column()
	body.add_child(right)
	if selected == null:
		right.add_child(_text("Зачарование меняет одно свойство предмета на одно из двух новых. Как в Diablo 4: после первого раза можно менять только это же свойство.", 14, DIM))
		return
	right.add_child(_text(Items.display_name(selected), 17, Items.RARITY_COLORS[int(selected["rarity"])]))
	right.add_child(_text(Items.base_line(selected), 14, Color(0.85, 0.8, 0.72)))
	if not ench_options.is_empty():
		right.add_child(_text("Выбери результат:", 15, Color(1.0, 0.8, 0.4)))
		var cur: Dictionary = selected["affixes"][ench_index]
		right.add_child(_button("Оставить: " + Items.affix_line(selected, cur), Callable(self, "_ench_pick").bind({})))
		for o in ench_options:
			right.add_child(_button(Items.affix_line(selected, o), Callable(self, "_ench_pick").bind(o)))
		return
	right.add_child(_text("Какое свойство менять:", 14, Color(0.8, 0.75, 0.68)))
	var lock := int(selected["ench"])
	var affs: Array = selected["affixes"]
	for i in range(affs.size()):
		var txt := Items.affix_line(selected, affs[i]) + ("  ✦" if i == lock else "")
		var b := _button(txt, Callable(self, "_ench_select").bind(i))
		b.disabled = lock >= 0 and lock != i
		if i == ench_index:
			b.add_theme_stylebox_override("normal", _box(Color(0.3, 0.12, 0.35, 0.95), BRONZE))
		right.add_child(b)
	if ench_index >= 0:
		var c := Items.enchant_cost(selected)
		right.add_child(_text("Цена: " + _cost_text(c), 14, Color(1.0, 0.85, 0.45) if progress.call("can_pay", c) else Color(0.9, 0.35, 0.3)))
		var go := _button("Зачаровать", Callable(self, "_ench_roll"))
		go.disabled = not progress.call("can_pay", c)
		right.add_child(go)


func _ench_select(i: int) -> void:
	ench_index = i
	_refresh()


func _ench_roll() -> void:
	ench_options = progress.call("enchant_roll", selected, ench_index)
	if ench_options.is_empty():
		_say("Нельзя зачаровать")
	_refresh()


func _ench_pick(choice: Dictionary) -> void:
	progress.call("enchant_apply", selected, ench_index, choice)
	ench_options = []
	_say("Свойство оставлено" if choice.is_empty() else "Новое свойство: " + Items.affix_line(selected, choice))
	_refresh()


# ---------- widgets ----------

func _details(box: VBoxContainer, it: Dictionary) -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 8)
	var c := _cell(it)
	c.custom_minimum_size = Vector2(56, 56)
	c.disabled = true
	top.add_child(c)
	var nv := VBoxContainer.new()
	nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nv.add_child(_text(Items.display_name(it), 16, Items.RARITY_COLORS[int(it["rarity"])]))
	nv.add_child(_text("%s · %s · ур. %d" % [Items.RARITY_NAMES[int(it["rarity"])], Items.SLOT_NAMES[String(it["slot"])], int(it["ilvl"])], 12, DIM))
	top.add_child(nv)
	box.add_child(top)
	box.add_child(_text(Items.base_line(it), 14, Color(1.0, 0.93, 0.82)))
	var affs: Array = it["affixes"]
	for i in range(affs.size()):
		var col := Color(0.55, 0.75, 1.0) if i != int(it["ench"]) else Color(0.85, 0.55, 1.0)
		box.add_child(_text(Items.affix_line(it, affs[i]) + ("  ✦" if i == int(it["ench"]) else ""), 13, col))
	if int(it["up"]) > 0:
		box.add_child(_text("Заточка: +%d / %d" % [int(it["up"]), Items.MAX_UP], 13, Color(1.0, 0.8, 0.4)))
	if String(it.get("aspect", "")) != "":
		var al := _text(Items.aspect_line(it), 12, Items.ASPECT_COLOR)
		al.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(al)
		var note := String(progress.call("aspect_note", it))
		if note != "":
			box.add_child(_text(note, 12, Color(1.0, 0.85, 0.45)))
	if String(it.get("unique", "")) != "":
		box.add_child(_text(Items.unique_line(it), 12, Items.UNIQUE_COLOR))
	_gem_lines(box, it)
	_set_info(box, it)
	box.add_child(_lore(it))


func _lore(it: Dictionary) -> Label:
	var l := _text("«%s»" % Items.lore(it), 11, Color(0.62, 0.56, 0.48))
	return l


func _compare(it: Dictionary) -> Array:
	# what changes if you put this on: the numbers you feel in a fight
	var a: Dictionary = progress.call("stats")
	var b: Dictionary = progress.call("stats_with", it)
	var out := []
	var hit_a := float(a["weapon"]) * float(a["dmg_mult"]) * float(a["wdmg"])
	var hit_b := float(b["weapon"]) * float(b["dmg_mult"]) * float(b["wdmg"])
	var spd_a := Items.BASE_SLASH / (float(a["wspeed"]) * (1.0 + float(a["atkspd"]) / 100.0))
	var spd_b := Items.BASE_SLASH / (float(b["wspeed"]) * (1.0 + float(b["atkspd"]) / 100.0))
	var rows := [
		["Урон удара", hit_a, hit_b, "%d", true],
		["Обычная атака", spd_a, spd_b, "%.2f с", false],
		["Здоровье", float(a["max_hp"]), float(b["max_hp"]), "%d", true],
		["Броня", float(a["armor"]), float(b["armor"]), "%d", true],
		["Рывок", 3.0 * (1.0 - float(a["dashcd"]) / 100.0), 3.0 * (1.0 - float(b["dashcd"]) / 100.0), "%.1f с", false],
		["Крит", float(a["crit"]), float(b["crit"]), "%.1f%%", true],
	]
	for r in rows:
		var va := float(r[1])
		var vb := float(r[2])
		if absf(va - vb) < 0.005 * maxf(absf(va), 1.0):
			continue
		var better := (vb > va) == bool(r[4])
		var fmt := String(r[3])
		out.append(["%s: %s → %s" % [r[0], fmt % va, fmt % vb], Color(0.45, 1.0, 0.45) if better else Color(1.0, 0.45, 0.4)])
	return out


func _set_info(box: Control, it: Dictionary) -> void:
	var sid := String(it.get("set", ""))
	if sid == "" or not Items.SETS.has(sid):
		return
	var n: int = progress.call("set_count", sid)
	var green: Color = Items.RARITY_COLORS[int(it["rarity"])]
	var tiers := Items.set_tiers(sid)
	box.add_child(_text("Комплект «%s»: надето %d / %d" % [Items.SETS[sid]["name"], n, Items.set_slots(sid).size()], 13, green))
	for t in range(tiers.size()):
		var need := int(tiers[t])
		var on := n >= need
		var btxt := Items.bonus_text(Items.SETS[sid]["bonus"][t])
		if t == 0 and Items.SETS[sid].has("mech_text"):
			btxt = String(Items.SETS[sid]["mech_text"]) + ", " + btxt
		box.add_child(_text("(%d) %s" % [need, btxt], 12, green if on else Color(0.45, 0.45, 0.42)))


func _detail_column() -> VBoxContainer:
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 5)
	return right


func _item_grid(list: Array, cols: int, key: String, width: float, fill_empty := false) -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.name = key
	sc.custom_minimum_size = Vector2(width, 0)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var g := GridContainer.new()
	g.columns = cols
	g.add_theme_constant_override("h_separation", 4)
	g.add_theme_constant_override("v_separation", 4)
	sc.add_child(g)
	for it in list:
		g.add_child(_cell(it))
	if fill_empty:
		# empty bag cells like the mock-up grid
		var total := maxi(ProgressScript.BAG_SIZE, list.size())
		for i in range(total - list.size()):
			var e := TextureRect.new()
			e.texture = _tex("cell")
			e.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			e.stretch_mode = TextureRect.STRETCH_SCALE
			e.custom_minimum_size = Vector2(CELL, CELL)
			e.modulate = Color(1, 1, 1, 0.75)
			g.add_child(e)
	elif list.is_empty():
		g.add_child(_text("пусто", 14, Color(0.5, 0.5, 0.5)))
	if _scroll_keep.has(key):
		sc.set_deferred("scroll_vertical", int(_scroll_keep[key]))
	return sc


func _cell(it: Dictionary) -> Button:
	# icon cell: bronze cell frame, item picture, rarity-coloured rim, +N upgrade mark
	var b := Button.new()
	b.custom_minimum_size = Vector2(CELL, CELL)
	b.focus_mode = Control.FOCUS_NONE
	b.icon = load(Items.icon_path(it)) as Texture2D
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	var col: Color = Items.RARITY_COLORS[int(it["rarity"])]
	var sel: bool = selected != null and it == selected
	var st := StyleBoxTexture.new()
	st.texture = _tex("cell")
	st.set_texture_margin_all(10)
	st.set_content_margin_all(7)
	st.modulate_color = Color(1.4, 0.8, 0.6) if sel else Color(1, 1, 1)
	for k in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(k, st)
	b.pressed.connect(_select.bind(it))
	var rim := Panel.new()
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rs := StyleBoxFlat.new()
	rs.bg_color = Color(col.r, col.g, col.b, 0.10 if int(it["rarity"]) > 0 else 0.0)
	rs.border_color = Color(col.r, col.g, col.b, 0.95 if sel else 0.7)
	rs.set_border_width_all(3 if sel else 2)
	rs.set_corner_radius_all(3)
	rim.add_theme_stylebox_override("panel", rs)
	rim.set_anchors_preset(Control.PRESET_FULL_RECT)
	rim.offset_left = 4
	rim.offset_top = 4
	rim.offset_right = -4
	rim.offset_bottom = -4
	b.add_child(rim)
	var gain := int(progress.call("codex_gain", it))
	if gain > 0:
		# the item would teach or improve the codex: an orange diamond in the corner
		var dm := _text("◆" if gain == 2 else "◆+", 13, Items.ASPECT_COLOR if gain == 2 else Color(0.6, 1.0, 0.45))
		dm.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		dm.add_theme_constant_override("outline_size", 4)
		dm.position = Vector2(7, 4)
		dm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(dm)
	if bool(it.get("locked", false)):
		var lk := TextureRect.new()
		lk.texture = _tex("lock")
		lk.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		lk.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lk.set_anchors_preset(Control.PRESET_TOP_RIGHT)
		lk.offset_left = -24
		lk.offset_right = -4
		lk.offset_top = 4
		lk.offset_bottom = 24
		b.add_child(lk)
	if int(it["up"]) > 0:
		var up := _text("+%d" % int(it["up"]), 12, Color(1.0, 0.85, 0.4))
		up.add_theme_color_override("font_outline_color", Color(0, 0, 0))
		up.add_theme_constant_override("outline_size", 4)
		up.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
		up.offset_left = -26
		up.offset_top = -20
		up.offset_right = -6
		up.offset_bottom = -4
		up.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(up)
	if progress.call("is_equipped", it) and mode != "char":
		var eqm := _text("E", 11, Color(1.0, 0.75, 0.35))
		eqm.position = Vector2(8, 5)
		eqm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(eqm)
	return b


func _empty_slot(slot: String) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	var st := StyleBoxTexture.new()
	st.texture = _tex("slot_" + slot)
	for k in ["normal", "hover", "pressed", "disabled"]:
		b.add_theme_stylebox_override(k, st)
	b.modulate = Color(0.75, 0.7, 0.68)
	return b


func _cost_text(c: Dictionary) -> String:
	var parts := []
	for k in c:
		parts.append("%d %s" % [int(c[k]), "золота" if k == "gold" else String(Items.MAT_NAMES[k])])
	return ", ".join(PackedStringArray(parts))


func _caption(t: String) -> Label:
	return _text(t, 15, Color(1.0, 0.62, 0.3))


func _text(t: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = t
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _button(t: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = t
	b.custom_minimum_size = Vector2(0, 40)
	b.focus_mode = Control.FOCUS_NONE
	if cb.is_valid():
		b.pressed.connect(cb)
	return b


func _box(bg: Color, border := Color(0.55, 0.4, 0.25, 0.8), width := 1) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(width)
	s.set_corner_radius_all(4)
	s.content_margin_left = 8
	s.content_margin_right = 8
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s


func _theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 16
	th.set_stylebox("normal", "Button", _box(Color(0.16, 0.09, 0.07, 0.97), BRONZE.darkened(0.2)))
	th.set_stylebox("hover", "Button", _box(Color(0.22, 0.11, 0.08, 0.97), BRONZE))
	th.set_stylebox("pressed", "Button", _box(Color(0.4, 0.12, 0.06, 0.98), BRONZE))
	th.set_stylebox("disabled", "Button", _box(Color(0.08, 0.06, 0.06, 0.85), Color(0.3, 0.24, 0.2, 0.6)))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", INK)
	th.set_color("font_hover_color", "Button", Color(1.0, 0.9, 0.75))
	th.set_color("font_disabled_color", "Button", Color(0.45, 0.42, 0.4))
	th.set_color("font_color", "Label", INK)
	return th


# ---------- painted panels: blacksmith and enchantress ----------

func _R(r: Array) -> Rect2:
	return Rect2(_off + Vector2(float(r[0]), float(r[1])) * _k, Vector2(float(r[2]) - float(r[0]), float(r[3]) - float(r[1])) * _k)


func _pl(t: String, r: Rect2, size: int, col: Color, center := false) -> Label:
	var l := Label.new()
	l.clip_text = true
	l.text = t
	l.position = r.position
	l.custom_minimum_size = Vector2.ZERO
	l.size = r.size
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER if center else HORIZONTAL_ALIGNMENT_LEFT
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.add_theme_constant_override("outline_size", 4)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_root.add_child(l)
	return l


func _hit(r: Rect2, cb: Callable) -> Button:
	var b := Button.new()
	b.flat = true
	b.focus_mode = Control.FOCUS_NONE
	var e := StyleBoxEmpty.new()
	for k in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, e)
	b.position = r.position
	b.size = r.size
	b.pressed.connect(cb)
	panel_root.add_child(b)
	return b


func _pill(r: Rect2) -> void:
	var p := Panel.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.03, 0.02, 0.02, 0.72)
	st.set_corner_radius_all(int(r.size.y / 2.0))
	p.add_theme_stylebox_override("panel", st)
	p.position = r.position
	p.size = r.size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_root.add_child(p)


func _btn_label(t: String, r: Rect2, size: int) -> void:
	# caption on a dark pill in the lower part of a painted button, readable over any art
	var h := float(size) + 8.0
	var w := minf(r.size.x * 0.86, float(t.length()) * float(size) * 0.62 + 24.0)
	var pr := Rect2(r.get_center().x - w / 2.0, r.end.y - h - r.size.y * 0.16, w, h)
	_pill(pr)
	_pl(t, pr, size, Color(1.0, 0.94, 0.86), true)


func _shade(r: Rect2, col: Color) -> void:
	var c := ColorRect.new()
	c.color = col
	c.position = r.position
	c.size = r.size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_root.add_child(c)


func _picon(it: Dictionary, r: Rect2, clickable := true) -> void:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.icon = load(Items.icon_path(it)) as Texture2D
	b.expand_icon = true
	b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	b.vertical_icon_alignment = VERTICAL_ALIGNMENT_CENTER
	var e := StyleBoxEmpty.new()
	e.set_content_margin_all(r.size.x * 0.12)
	for k in ["normal", "hover", "pressed", "disabled", "focus"]:
		b.add_theme_stylebox_override(k, e)
	b.position = r.position
	b.size = r.size
	if clickable:
		b.pressed.connect(_select.bind(it))
	panel_root.add_child(b)
	var col: Color = Items.RARITY_COLORS[int(it["rarity"])]
	var sel: bool = selected != null and it == selected
	var rim := Panel.new()
	rim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rs := StyleBoxFlat.new()
	rs.bg_color = Color(col.r, col.g, col.b, 0.16 if sel else (0.08 if int(it["rarity"]) > 0 else 0.0))
	rs.border_color = Color(col.r, col.g, col.b, 1.0 if sel else 0.75)
	rs.set_border_width_all(3 if sel else 2)
	rs.set_corner_radius_all(3)
	rim.add_theme_stylebox_override("panel", rs)
	rim.position = r.position + r.size * 0.07
	rim.size = r.size * 0.86
	panel_root.add_child(rim)
	if int(it["up"]) > 0:
		_pl("+%d" % int(it["up"]), Rect2(r.position + r.size * Vector2(0.5, 0.62), r.size * Vector2(0.42, 0.3)), 12, Color(1.0, 0.85, 0.4))
	if progress.call("is_equipped", it):
		_pl("E", Rect2(r.position + r.size * Vector2(0.12, 0.08), r.size * 0.3), 11, Color(1.0, 0.75, 0.35))


func _grid(list: Array, g: Array) -> void:
	var cols := int(g[4])
	var rows := int(g[5])
	var per := cols * rows
	var pages := maxi(1, int(ceil(float(list.size()) / float(per))))
	page = clampi(page, 0, pages - 1)
	var cw := (float(g[2]) - float(g[0])) / cols
	var ch := (float(g[3]) - float(g[1])) / rows
	for i in range(per):
		var idx := page * per + i
		if idx >= list.size():
			break
		var c := i % cols
		var rr := i / cols
		var x0 := float(g[0]) + cw * c
		var y0 := float(g[1]) + ch * rr
		_picon(list[idx], _R([x0, y0, x0 + cw, y0 + ch]))
	if pages > 1:
		var pr := _R(L[mode]["pager"])
		_pl("стр. %d / %d" % [page + 1, pages], pr, 14, INK, true)
		var lb := Rect2(pr.position, Vector2(pr.size.x * 0.25, pr.size.y))
		var rb := Rect2(pr.position + Vector2(pr.size.x * 0.75, 0), Vector2(pr.size.x * 0.25, pr.size.y))
		_pl("◀", lb, 20, Color(1.0, 0.75, 0.4), true)
		_pl("▶", rb, 20, Color(1.0, 0.75, 0.4), true)
		_hit(lb, _page.bind(-1))
		_hit(rb, _page.bind(1))


func _page(d: int) -> void:
	page += d
	_refresh()


func _build_panel() -> void:
	for c in panel_root.get_children():
		panel_root.remove_child(c)
		c.queue_free()
	var sz := root.size
	if sz.x < 10.0:
		sz = get_viewport().get_visible_rect().size
	_k = minf(sz.x / PW, sz.y / PH)
	_off = (sz - Vector2(PW, PH) * _k) / 2.0
	var bg := TextureRect.new()
	bg.texture = _tex("panel_smith" if mode == "smith" else "panel_ench")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.position = _off
	bg.size = Vector2(PW, PH) * _k
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel_root.add_child(bg)
	var lay: Dictionary = L[mode]
	_hit(_R(lay["close"]), close_menu)
	# tabs (the enchantress only has one)
	var tabs := 2
	for i in range(2):
		var tr := _R(lay["tab%d" % i])
		if i >= tabs or i != tab:
			_shade(tr.grow(-tr.size.x * 0.04), Color(0, 0, 0, 0.45 if i < tabs else 0.65))
		if i < tabs:
			_hit(tr, _set_tab.bind(i))
	# extra tab for stones and sockets (both NPCs)
	var gr := _R(lay["gems"])
	_shade(gr, Color(0.08, 0.03, 0.02, 0.85))
	_pl("◆ КАМНИ", gr, 13, Color(0.75, 0.9, 1.0), true)
	_hit(gr, Callable(self, "open").bind("gems"))
	if mode == "smith":
		_smith_panel(lay)
	elif tab == 1:
		_aspect_panel(lay)
	else:
		_ench_panel(lay)


func _lines_rects(r: Array) -> Array:
	var out := []
	var n := int(r[4])
	var h := (float(r[3]) - float(r[1])) / n
	for i in range(n):
		out.append(_R([float(r[0]) + 30.0, float(r[1]) + h * i, float(r[2]) - 30.0, float(r[1]) + h * (i + 1)]))
	return out


func _smith_panel(lay: Dictionary) -> void:
	var list: Array = _all_items() if tab == 0 else (progress.get("bag") as Array)
	_grid(list, lay["grid"])
	var m: Dictionary = progress.get("mats")
	var gold := int(progress.get("gold"))
	var ln := _lines_rects(lay["lines"])
	var go := _R(lay["go"])
	var alt := _R(lay["alt"])
	var cost := {}
	var can := false
	if selected == null:
		_pl("Выбери предмет слева", ln[0], 15, DIM)
		_pl("Заточка: +10% основы и +5% свойств" if tab == 0 else "Разбор даёт материалы для заточки", ln[1], 12, DIM)
		_pl("за каждый уровень, максимум +5" if tab == 0 else "Надетые вещи не разбираются", ln[2], 12, DIM)
	else:
		_picon(selected, _R(lay["big"]), false)
		_pl(Items.display_name(selected), ln[0], 15, Items.RARITY_COLORS[int(selected["rarity"])])
		_pl(Items.base_line(selected) + ("   ·   заточка +%d/%d" % [int(selected["up"]), Items.MAX_UP]), ln[1], 13, Color(1.0, 0.93, 0.82))
		var affs := _affix_list(selected)
		_pl("  ".join(PackedStringArray(affs.slice(0, 2))), ln[2], 12, Color(0.6, 0.78, 1.0))
		_pl("  ".join(PackedStringArray(affs.slice(2))), ln[3], 12, Color(0.6, 0.78, 1.0))
		if tab == 0:
			if int(selected["up"]) < Items.MAX_UP:
				cost = Items.upgrade_cost(selected)
				can = progress.call("can_pay", cost)
		else:
			can = not progress.call("is_equipped", selected)
			cost = Items.salvage_yield(selected)
	# gold and materials: what you have, and next to it what this costs (or yields on salvage)
	var sg := "−" if tab == 0 else "+"
	var gtxt := "Золото: %d" % gold
	if tab == 0 and cost.has("gold"):
		gtxt += "   цена %d" % int(cost["gold"])
	_pl(gtxt, _R(lay["info"]), 15, Color(0.95, 0.35, 0.3) if tab == 0 and gold < int(cost.get("gold", 0)) else Color(1.0, 0.85, 0.4), true)
	var keys := ["iron", "steel", "ash"]
	for k in range(3):
		var have := int(m[keys[k]])
		var need := int(cost.get(keys[k], 0))
		var rr := _R(lay["res%d" % k])
		var t := str(have)
		var col := INK
		if need > 0:
			t = "%d %s%d" % [have, sg, need]
			col = Color(0.95, 0.35, 0.3) if tab == 0 and have < need else Color(1.0, 0.85, 0.45)
			rr = Rect2(rr.position - Vector2(rr.size.x * 0.35, 0), rr.size * Vector2(1.7, 1.0))
		_pl(t, rr, 13, col, true)
	if selected != null and tab == 0 and int(selected["up"]) >= Items.MAX_UP:
		_btn_label("МАКСИМУМ", go, 13)
	elif selected != null and tab == 1 and not can:
		_btn_label("СНАЧАЛА СНИМИ", go, 13)
	else:
		_btn_label("ЗАТОЧИТЬ" if tab == 0 else "РАЗОБРАТЬ", go, 14)
	if not can:
		_shade(go.grow(-go.size.y * 0.18), Color(0, 0, 0, 0.45))
	else:
		_hit(go, _upgrade if tab == 0 else _salvage_one)
	_btn_label("серые и синие", alt, 10)
	_hit(alt, _salvage_all.bind(1))


func _aspect_panel(lay: Dictionary) -> void:
	# imprint a learned legendary aspect onto any item that is not part of a set
	var list := []
	for it in _all_items():
		if String(it.get("set", "")) == "":
			list.append(it)
	_grid(list, lay["grid"])
	var bars := _lines_rects(lay["bars"])
	var known: Array = (progress.get("codex") as Dictionary).keys()
	var gold := int(progress.get("gold"))
	var ash := int((progress.get("mats") as Dictionary)["ash"])
	var cost := {}
	if selected != null:
		cost = Items.aspect_cost(selected)
		_picon(selected, _R(lay["big"]), false)
	_pl(str(gold), _R(lay["res0"]), 14, Color(0.95, 0.35, 0.3) if gold < int(cost.get("gold", 0)) else INK, true)
	_pl("пепел %d" % ash, _R(lay["res1"]), 12, Color(0.95, 0.35, 0.3) if ash < int(cost.get("ash", 0)) else INK, true)
	if known.is_empty():
		_pl("Кодекс пуст", bars[0], 14, DIM)
		_pl("Разбери легендарную вещь в кузнице,", bars[1], 12, DIM)
		_pl("чтобы изучить её аспект", bars[2], 12, DIM)
	else:
		var pages := int(ceil(float(known.size()) / 4.0))
		asp_page = clampi(asp_page, 0, pages - 1)
		for i in range(4):
			var idx := asp_page * 4 + i
			if idx >= known.size():
				break
			var a := String(known[idx])
			if a == asp_sel:
				_shade(bars[i], Color(0.9, 0.45, 0.1, 0.25))
			_pl("◆ %s  %s" % [String(Items.ASPECTS[a][0]), Items.aspect_num(a, float((progress.get("codex") as Dictionary)[a]))], bars[i], 13, Items.ASPECT_COLOR)
			_hit(bars[i], _asp_pick.bind(a))
		if pages > 1:
			var c0 := _R(lay["card0"])
			var c1 := _R(lay["card1"])
			_pl("◀", c0, 30, Color(1.0, 0.75, 0.4), true)
			_pl("▶", c1, 30, Color(1.0, 0.75, 0.4), true)
			_hit(c0, _asp_page.bind(-1))
			_hit(c1, _asp_page.bind(1))
	if asp_sel != "":
		var tip := _R([1024, 552, 1482, 700])
		var desc := Items.aspect_text(asp_sel, float((progress.get("codex") as Dictionary)[asp_sel]))
		if selected != null and String(selected.get("aspect", "")) != "":
			var cur := String(selected["aspect"])
			desc += "\nСейчас: %s %s" % [String(Items.ASPECTS[cur][0]), Items.aspect_num(cur, float(selected.get("av", Items.aspect_mid(cur))))]
		var l := _pl(desc, Rect2(tip.position + Vector2(tip.size.x * 0.27, 0), tip.size * Vector2(0.46, 1.0)), 11, INK, true)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var go := _R(lay["go"])
	var can: bool = selected != null and asp_sel != "" and progress.call("can_pay", cost)
	_btn_label("%d золота · 1 пепел" % int(cost["gold"]) if not cost.is_empty() else "НАНЕСТИ АСПЕКТ", go, 12)
	if can:
		_hit(go, _asp_apply)
	else:
		_shade(go.grow(-go.size.y * 0.2), Color(0, 0, 0, 0.5))


func _hunt(a: String) -> void:
	progress.call("set_hunt", a)
	var goal: Dictionary = progress.get("goal")
	_say("Охота: «%s» — выпадает чаще" % Items.ASPECTS[a][0] if String(goal.get("id", "")) == a else "Охота отменена")
	_refresh()


func _asp_pick(a: String) -> void:
	asp_sel = a
	_refresh()


func _asp_page(d: int) -> void:
	asp_page += d
	_refresh()


func _asp_apply() -> void:
	if progress.call("imprint", selected, asp_sel):
		_say("Нанесён аспект «%s»" % Items.ASPECTS[asp_sel][0])


func _ench_panel(lay: Dictionary) -> void:
	_grid(_all_items(), lay["grid"])
	var gold := int(progress.get("gold"))
	var iron := int((progress.get("mats") as Dictionary)["iron"])
	var bars := _lines_rects(lay["bars"])
	var go := _R(lay["go"])
	var can := false
	var cost := {}
	if selected != null:
		cost = Items.enchant_cost(selected)
	_pl(str(gold), _R(lay["res0"]), 14, Color(0.95, 0.35, 0.3) if gold < int(cost.get("gold", 0)) else INK, true)
	_pl(str(iron), _R(lay["res1"]), 14, Color(0.95, 0.35, 0.3) if iron < int(cost.get("iron", 0)) else INK, true)
	if selected == null:
		_pl("1. Выбери предмет слева", bars[0], 13, DIM)
		_pl("2. Выбери свойство", bars[1], 13, DIM)
		_pl("3. Нажми кристалл", bars[2], 13, DIM)
		_pl("Менять можно одно свойство", bars[3], 11, DIM)
	else:
		_picon(selected, _R(lay["big"]), false)
		_picon(selected, _R(lay["card0"]), false)
		if not ench_options.is_empty():
			var cur: Dictionary = selected["affixes"][ench_index]
			_pl("Оставить: " + Items.affix_line(selected, cur), bars[0], 12, INK)
			_hit(bars[0], _ench_pick.bind({}))
			for i in range(ench_options.size()):
				_shade(bars[i + 1], Color(0.55, 0.15, 0.75, 0.25))
				_pl("✦ " + Items.affix_line(selected, ench_options[i]), bars[i + 1], 13, Color(0.9, 0.7, 1.0))
				_hit(bars[i + 1], _ench_pick.bind(ench_options[i]))
			_pl("Выбери результат", bars[3], 12, Color(1.0, 0.8, 0.4))
			var cr := _R(lay["card1"])
			var ic := TextureRect.new()
			ic.texture = _tex("ic_crystal")
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.position = cr.position + cr.size * 0.12
			ic.size = cr.size * 0.76
			ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
			panel_root.add_child(ic)
		else:
			var lock := int(selected["ench"])
			var affs: Array = selected["affixes"]
			for i in range(mini(affs.size(), bars.size())):
				var allowed := lock < 0 or lock == i
				if i == ench_index:
					_shade(bars[i], Color(0.55, 0.15, 0.75, 0.3))
				var col := Color(0.85, 0.55, 1.0) if i == lock else (Color(0.6, 0.78, 1.0) if allowed else Color(0.4, 0.4, 0.42))
				_pl(Items.affix_line(selected, affs[i]) + ("  ✦" if i == lock else ""), bars[i], 13, col)
				if allowed:
					_hit(bars[i], _ench_select.bind(i))
			can = ench_index >= 0 and progress.call("can_pay", cost)
	if not can:
		_shade(go.grow(-go.size.y * 0.2), Color(0, 0, 0, 0.5))
	var label := "ЗАЧАРОВАТЬ"
	if not cost.is_empty() and ench_options.is_empty():
		label = "%d золота · %d железа" % [int(cost["gold"]), int(cost["iron"])]
	_btn_label(label, go, 12)
	if can:
		_hit(go, _ench_roll)


# =====================================================================
# Workshops: the blacksmith and the enchantress.
# Left: the items. Right: the chosen item and what the action will do.
# Bottom: the price and the one main button. The chosen item and the list
# position stay when you switch operations.
# =====================================================================

const SMITH_ACCENT := Color(1.0, 0.52, 0.18)
const ENCH_ACCENT := Color(0.7, 0.52, 0.88)
const GOOD := Color(0.52, 0.9, 0.45)
const BAD := Color(1.0, 0.42, 0.36)
const PARCH := Color(0.91, 0.85, 0.73)
const OPS := {
	"smith": [["Улучшить", "op_upgrade", "upgrade"], ["Разобрать", "op_salvage", "salvage"], ["Гнездо", "op_socket", "socket"]],
	"ench": [["Изменить свойство", "op_affix", "affix"], ["Нанести аспект", "op_aspect", "aspect"], ["Камни", "op_gems", "gems"]],
}
var show_all := false      # full numbers instead of only the changes
var other_sockets := false # gem: show what the stone does in the other socket kinds
var gem_sock := -1         # socket picked on the item
var gem_pick := ""         # stone picked from the pouch
var bulk_confirm := -1     # bulk salvage waiting for a yes (max rarity)
var help_layer: Control


func _accent() -> Color:
	return SMITH_ACCENT if mode == "smith" else ENCH_ACCENT


func _op() -> String:
	var ops: Array = OPS[mode]
	return String(ops[clampi(tab, 0, ops.size() - 1)][2])


func _work_screen() -> void:
	var acc := _accent()
	header.add_theme_color_override("font_color", acc)
	var ops: Array = OPS[mode]
	tab = clampi(tab, 0, ops.size() - 1)
	for i in range(ops.size()):
		var b := _button(String(ops[i][0]), _set_tab.bind(i))
		b.custom_minimum_size = Vector2(206, 52)
		_icon(b, String(ops[i][1]), 44)
		b.add_theme_font_size_override("font_size", 15)
		if i == tab:
			b.text = "◆ " + b.text
			b.add_theme_color_override("font_color", acc.lightened(0.35))
			b.add_theme_stylebox_override("normal", _box(acc.darkened(0.72), acc, 2))
			b.add_theme_stylebox_override("hover", _box(acc.darkened(0.65), acc, 2))
		tabs_box.add_child(b)
	tabs_box.add_child(_help_btn(_op()))
	var op := _op()
	# left: the items this operation works on
	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 4)
	body.add_child(left)
	var list := _work_list(op)
	var cap := {"upgrade": "Надетое и сумка", "salvage": "Сумка (надетое не разбирается)", "socket": "Надетое и сумка",
			"affix": "Надетое и сумка", "aspect": "Надетое и сумка", "gems": "Надетое и сумка"}
	left.add_child(_text(String(cap[op]), 13, DIM))
	var w := 5.0 * (CELL + 4.0) + 14.0
	left.add_child(_item_grid(list, 5, "work_list", w))
	var sb := _button("Сортировка: " + SORT_NAMES[sort_mode], Callable(self, "_cycle_sort"))
	sb.add_theme_font_size_override("font_size", 12)
	sb.custom_minimum_size = Vector2(w, 34)
	left.add_child(sb)
	# right: the item, the result, and at the bottom the price and the action
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var ps := _box(Color(0.055, 0.042, 0.042, 0.96), acc.darkened(0.45), 2)
	ps.set_content_margin_all(10)
	panel.add_theme_stylebox_override("panel", ps)
	body.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	panel.add_child(col)
	var sc := ScrollContainer.new()
	sc.name = "work_right_" + op
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(sc)
	if _scroll_keep.has(sc.name):
		sc.set_deferred("scroll_vertical", int(_scroll_keep[sc.name]))
	var info := VBoxContainer.new()
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.add_theme_constant_override("separation", 4)
	sc.add_child(info)
	var line := ColorRect.new()
	line.color = acc.darkened(0.5)
	line.custom_minimum_size = Vector2(0, 2)
	col.add_child(line)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 10)
	col.add_child(bar)
	var status := VBoxContainer.new()
	status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status.add_theme_constant_override("separation", 2)
	bar.add_child(status)
	match op:
		"upgrade":
			_op_upgrade(info, status, bar)
		"salvage":
			_op_salvage(info, status, bar)
		"socket":
			_op_socket(info, status, bar)
		"affix":
			_op_affix(info, status, bar)
		"aspect":
			_op_aspect(info, status, bar)
		"gems":
			_op_gems(info, status, bar)


func _work_list(op: String) -> Array:
	if op == "salvage":
		return _sorted(progress.get("bag"))
	return _all_items()


# ---------- shared pieces ----------

func _main_btn(bar: HBoxContainer, t: String, cb: Callable, ok: bool) -> Button:
	var acc := _accent()
	var b := _button(t, cb)
	b.custom_minimum_size = Vector2(210, 52)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_stylebox_override("normal", _box(acc.darkened(0.55), acc, 2))
	b.add_theme_stylebox_override("hover", _box(acc.darkened(0.45), acc.lightened(0.2), 2))
	b.add_theme_stylebox_override("pressed", _box(acc.darkened(0.3), acc.lightened(0.3), 2))
	b.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	b.disabled = not ok
	bar.add_child(b)
	return b


func _status(status: VBoxContainer, t: String, c: Color, size := 13) -> Label:
	var l := _text(t, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.add_child(l)
	return l


func _wrap(box: Control, t: String, size: int, c: Color) -> Label:
	var l := _text(t, size, c)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_child(l)
	return l


func _section(box: Control, t: String) -> void:
	var l := _text(t, 14, _accent().lightened(0.25))
	box.add_child(l)


const MAT_NAMES := {"gold": ["золота", "золото"], "iron": ["железа", "железо"], "steel": ["дем. стали", "дем. сталь"], "ash": ["пепла души", "пепел души"]}


func _cost_status(status: VBoxContainer, c: Dictionary) -> bool:
	# the price, what you have, and exactly what is missing
	var parts := []
	var short := []
	for k in ["gold", "iron", "steel", "ash"]:
		if not c.has(k):
			continue
		var need := int(c[k])
		var have := int(progress.get("gold")) if k == "gold" else int((progress.get("mats") as Dictionary).get(k, 0))
		parts.append("%d %s (есть %d)" % [need, MAT_NAMES[k][0], have])
		if have < need:
			short.append("%d %s" % [need - have, MAT_NAMES[k][0]])
	_status(status, "Цена: " + ", ".join(PackedStringArray(parts)), PARCH)
	if not short.is_empty():
		_status(status, "✖ Не хватает: " + ", ".join(PackedStringArray(short)), BAD, 14)
		return false
	return true


func _need_item(info: VBoxContainer, status: VBoxContainer, bar: HBoxContainer, t: String) -> bool:
	if selected != null:
		return true
	_wrap(info, "Выбери вещь слева.", 16, PARCH)
	_wrap(info, t, 13, DIM)
	_status(status, "Вещь не выбрана", DIM)
	_main_btn(bar, "—", Callable(self, "_noop"), false)
	return false


func _noop() -> void:
	pass


func _item_card(box: VBoxContainer, it: Dictionary) -> void:
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 10)
	var c := _cell(it)
	c.custom_minimum_size = Vector2(68, 68)
	c.disabled = true
	top.add_child(c)
	var nv := VBoxContainer.new()
	nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	nv.add_theme_constant_override("separation", 0)
	var nm := _text(Items.display_name(it), 18, Items.RARITY_COLORS[int(it["rarity"])])
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nv.add_child(nm)
	var where := "надето" if progress.call("is_equipped", it) else "в сумке"
	nv.add_child(_text("%s · %s · %s" % [Items.RARITY_NAMES[int(it["rarity"])], Items.SLOT_NAMES[String(it["slot"])], where], 12, DIM))
	nv.add_child(_text("Сила предмета: %d   (уровень %d%s)" % [Items.power_score(it), int(it["ilvl"]), ", заточка +%d" % int(it["up"]) if int(it["up"]) > 0 else ""], 12, Color(0.7, 0.75, 1.0)))
	nv.add_child(_text(Items.base_line(it), 15, PARCH))
	var tags := _style_tags(it)
	if tags != "":
		nv.add_child(_text("Подходит: " + tags, 12, Color(0.95, 0.78, 0.5)))
	top.add_child(nv)
	box.add_child(top)


func _item_lines(box: VBoxContainer, it: Dictionary, lore := true) -> void:
	var affs: Array = it["affixes"]
	for i in range(affs.size()):
		var en := i == int(it["ench"])
		_affix_row(box, it, affs[i], ("  ✦ зачаровано" if en else ""), Color(0.85, 0.6, 1.0) if en else Color(0.6, 0.78, 1.0))
	if int(it["up"]) > 0:
		box.add_child(_text("Заточка +%d / %d" % [int(it["up"]), Items.MAX_UP], 13, Color(1.0, 0.8, 0.4)))
	if String(it.get("aspect", "")) != "":
		var row := HBoxContainer.new()
		var an := "asp_" + String(it["aspect"])
		if ResourceLoader.exists(UI + an + ".png"):
			var ai := TextureRect.new()
			ai.texture = _tex(an)
			ai.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ai.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			ai.custom_minimum_size = Vector2(40, 40)
			row.add_child(ai)
		_wrap(row, Items.aspect_line(it), 13, Items.ASPECT_COLOR)
		row.add_child(_help_btn("aspect_rule"))
		box.add_child(row)
		var note := String(progress.call("aspect_note", it))
		if note != "":
			_wrap(box, note, 12, Color(1.0, 0.85, 0.45))
	if String(it.get("unique", "")) != "":
		_wrap(box, Items.unique_line(it), 13, Items.UNIQUE_COLOR)
	_gem_lines(box, it)
	_set_info(box, it)
	if lore:
		var l := _lore(it)
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(l)


func _affix_row(box: VBoxContainer, it: Dictionary, a: Dictionary, extra: String, c: Color) -> void:
	# like Diablo: the value, then the range this property can roll on such an item
	var row := HBoxContainer.new()
	var rg := Items.affix_range(String(a["k"]), int(it["ilvl"]), int(it["rarity"]))
	var k := 1.0 + 0.05 * float(it["up"])
	var lo := float(rg[0]) * k
	var hi := float(rg[1]) * k
	var f := "%.1f" if hi < 10.0 else "%d"
	var rtxt := "  [%s – %s]" % [_num(f, lo), _num(f, hi)]
	_wrap(row, "• " + Items.affix_line(it, a) + rtxt + extra, 14, c)
	if HELP.has(String(a["k"])):
		row.add_child(_help_btn(String(a["k"])))
	box.add_child(row)


# ---------- what the item is good for ----------

const AFFIX_TAGS := {"blockwin": "блок", "barrier": "блок", "counterspd": "блок", "blockmove": "блок", "interrupt": "блок",
	"atkspd": "ближний бой", "finisher": "ближний бой", "bleed": "ближний бой", "reach": "ближний бой", "sweep": "зачистка",
	"str": "ближний бой", "dmg": "ближний бой", "crit": "ближний бой", "critdmg": "ближний бой",
	"single": "против боссов", "stagger": "против боссов", "aoe": "умения", "cdr_multi": "умения", "int": "умения",
	"dashcd": "рывок", "freezedur": "лёд", "hp": "живучесть", "vit": "живучесть", "armor": "живучесть", "regen": "живучесть",
	"leech": "живучесть", "magres": "против колдунов", "dodge": "уклонение", "dex": "уклонение", "gold": "добыча"}
const ASPECT_TAGS := {"chain": "зачистка", "explode": "зачистка", "rage": "зачистка", "vamp": "живучесть", "thorns": "блок",
	"fire_trail": "рывок", "frost_block": "блок", "skill_power": "умения", "void_mirror": "блок", "ash_grip": "зачистка", "shatter": "лёд"}


func _style_tags(it: Dictionary) -> String:
	var score := {}
	for a in it["affixes"]:
		var t := String(AFFIX_TAGS.get(String(a["k"]), ""))
		if t != "":
			score[t] = int(score.get(t, 0)) + 1
	var asp := String(it.get("aspect", ""))
	if ASPECT_TAGS.has(asp):
		score[ASPECT_TAGS[asp]] = int(score.get(ASPECT_TAGS[asp], 0)) + 3
	var keys := score.keys()
	keys.sort_custom(func(x, y): return int(score[x]) > int(score[y]))
	var out := []
	var sid := String(it.get("set", ""))
	if sid != "" and Items.SETS.has(sid):
		out.append("комплект «%s»" % Items.SETS[sid]["name"])
	for k in keys:
		if out.size() >= 3:
			break
		out.append(k)
	return " · ".join(PackedStringArray(out))


# ---------- comparison: what changes for the hero ----------

const STAT_ROWS := [
	["Урон удара", "hit", "%d", true, ""],
	["Время между ударами", "swing", "%.2f с", false, "atkspd"],
	["Здоровье", "max_hp", "%d", true, ""],
	["Броня", "armor", "%d", true, ""],
	["Шанс крита", "crit", "%.1f%%", true, ""],
	["Урон крита", "critdmg", "+%d%%", true, ""],
	["Уклонение", "dodge", "%.1f%%", true, "dodge"],
	["Сопротивление магии", "magres", "%d%%", true, "magres"],
	["Восстановление", "regen", "%.1f/с", true, "regen"],
	["Лечение за удар", "leech", "%.1f", true, "leech"],
	["Перезарядка рывка", "dash", "%.1f с", false, "dashcd"],
	["Окно точного блока", "blockwin_s", "%.2f с", true, "blockwin"],
	["Барьер от точного блока", "barrier_hp", "%d", true, "barrier"],
	["Урон по одной цели", "single", "+%d%%", true, "single"],
	["Последний удар серии", "finisher", "+%d%%", true, "finisher"],
	["Тяжёлый удар", "heavydmg", "+%d%%", true, ""],
	["Урон умения", "skilldmg", "+%d%%", true, ""],
	["Урон по замороженным", "frozendmg", "+%d%%", true, ""],
	["Радиус умений", "aoe", "+%d%%", true, "aoe"],
	["Возврат перезарядки за цель", "cdr_multi", "%d%%", true, "cdr_multi"],
	["Ошеломление", "stagger", "+%d%%", true, "stagger"],
	["Кровотечение", "bleed", "%d%% удара", true, "bleed"],
	["Дальность удара", "reach", "+%d%%", true, "reach"],
	["Ширина взмаха", "sweep", "+%d%%", true, "sweep"],
	["Сопротивление прерыванию", "interrupt", "%d%%", true, "interrupt"],
	["Скорость контрудара", "counterspd", "+%d%%", true, "counterspd"],
	["Шаг в блоке", "blockmove", "%d%% скорости", true, "blockmove"],
	["Длительность заморозки", "freezedur", "+%d%%", true, "freezedur"],
	["Лечение зелья", "potion", "+%d%%", true, ""],
	["Золото", "gold", "+%d%%", true, ""],
]


func _stat_val(st: Dictionary, key: String) -> float:
	match key:
		"hit":
			return float(st["weapon"]) * float(st["dmg_mult"]) * float(st["wdmg"])
		"swing":
			return Items.BASE_SLASH / (float(st["wspeed"]) * (1.0 + float(st["atkspd"]) / 100.0))
		"dash":
			return 3.0 * (1.0 - float(st["dashcd"]) / 100.0)
		"blockwin_s":
			return 0.45 * (1.0 + float(st["blockwin"]) / 100.0)
		"barrier_hp":
			return float(st["max_hp"]) * float(st["barrier"]) / 100.0
	return float(st.get(key, 0.0))


func _num(fmt: String, v: float) -> String:
	if fmt.begins_with("%d") or fmt.begins_with("+%d"):
		return (fmt % int(round(v))).replace(".", ",")
	return (fmt % v).replace(".", ",")


func _aspect_name(a: String) -> String:
	if Items.ASPECTS.has(a):
		return String(Items.ASPECTS[a][0])
	if a == "trail_burst":
		return "Подрыв следа (комплект)"
	return a


func _diff(a: Dictionary, b: Dictionary) -> Dictionary:
	# a = now, b = after. Returns {"warn": [...], "gain": [...], "stats": [...], "same": n}
	# each line: [text, colour, help key]
	var warn := []
	var gain := []
	# set pieces and the bonuses they switch
	var sa: Dictionary = a["sets"]
	var sb: Dictionary = b["sets"]
	var sids := sa.keys()
	for s in sb:
		if not sids.has(s):
			sids.append(s)
	for sid in sids:
		var n0 := int(sa.get(sid, 0))
		var n1 := int(sb.get(sid, 0))
		if n0 == n1:
			continue
		var tiers := Items.set_tiers(String(sid))
		var nm := String(Items.SETS[sid]["name"])
		for t in range(tiers.size()):
			var need := int(tiers[t])
			var btxt := Items.bonus_text(Items.SETS[sid]["bonus"][t])
			if t == 0 and Items.SETS[sid].has("mech_text"):
				btxt = String(Items.SETS[sid]["mech_text"]) + ", " + btxt
			if n0 >= need and n1 < need:
				warn.append(["▼ Отключится бонус «%s» (%d): %s" % [nm, need, btxt], BAD, "set"])
			elif n0 < need and n1 >= need:
				gain.append(["▲ Включится бонус «%s» (%d): %s" % [nm, need, btxt], GOOD, "set"])
		var l := ["Комплект «%s»: %d → %d частей" % [nm, n0, n1], GOOD if n1 > n0 else BAD, "set"]
		(gain if n1 > n0 else warn).append(l)
	# aspects (only the strongest copy works)
	var aa: Dictionary = a["aspects"]
	var ab: Dictionary = b["aspects"]
	var ids := aa.keys()
	for x in ab:
		if not ids.has(x):
			ids.append(x)
	for x in ids:
		var v0 := float(aa.get(x, -1.0))
		var v1 := float(ab.get(x, -1.0))
		var nm := _aspect_name(String(x))
		if v0 >= 0.0 and v1 < 0.0:
			warn.append(["▼ Пропадёт аспект «%s»" % nm, BAD, "aspect_rule"])
		elif v0 < 0.0 and v1 >= 0.0:
			var t := (": " + Items.aspect_text(String(x), v1)) if Items.ASPECTS.has(x) else ""
			gain.append(["▲ Появится аспект «%s»%s" % [nm, t], GOOD, "aspect_rule"])
		elif Items.ASPECTS.has(x) and absf(v1 - v0) > 0.001:
			var up := v1 > v0
			(gain if up else warn).append(["%s Аспект «%s»: %s → %s" % ["▲" if up else "▼", nm, Items.aspect_num(String(x), v0), Items.aspect_num(String(x), v1)], GOOD if up else BAD, "aspect_rule"])
	# uniques
	var ua: Dictionary = a["uniques"]
	var ub: Dictionary = b["uniques"]
	for x in ua:
		if not ub.has(x) and Items.UNIQUES.has(x):
			warn.append(["▼ Пропадёт эффект «%s»" % Items.UNIQUES[x][0], BAD, ""])
	for x in ub:
		if not ua.has(x) and Items.UNIQUES.has(x):
			gain.append(["▲ Появится эффект «%s»" % Items.UNIQUES[x][0], GOOD, ""])
	# numbers you feel in a fight
	var st0: Dictionary = a["stats"]
	var st1: Dictionary = b["stats"]
	var rows := []
	var same := 0
	if String(st0["wkind"]) != String(st1["wkind"]):
		rows.append(["Оружие: %s → %s" % [Items.WEAPON_NAMES.get(st0["wkind"], "?"), Items.WEAPON_NAMES.get(st1["wkind"], "?")], PARCH, ""])
	for r in STAT_ROWS:
		var v0 := _stat_val(st0, String(r[1]))
		var v1 := _stat_val(st1, String(r[1]))
		var fmt := String(r[2])
		if _num(fmt, v0) == _num(fmt, v1):
			same += 1
			continue
		var better := (v1 > v0) == bool(r[3])
		rows.append(["%s %s: %s → %s (%s)" % ["▲" if better else "▼", r[0], _num(fmt, v0), _num(fmt, v1), "лучше" if better else "хуже"], GOOD if better else BAD, String(r[4])])
	return {"warn": warn, "gain": gain, "stats": rows, "same": same}


func _show_diff(box: VBoxContainer, d: Dictionary, after: Dictionary) -> void:
	for l in d["warn"]:
		_diff_line(box, l)
	for l in d["gain"]:
		_diff_line(box, l)
	for l in d["stats"]:
		_diff_line(box, l)
	if (d["warn"] as Array).is_empty() and (d["gain"] as Array).is_empty() and (d["stats"] as Array).is_empty():
		_wrap(box, "Герою ничего не изменится.", 13, DIM)
	var t := _button(("▾ Скрыть полные характеристики" if show_all else "▸ Все характеристики") + "  (без изменений: %d)" % int(d["same"]), Callable(self, "_toggle_all"))
	t.add_theme_font_size_override("font_size", 12)
	t.custom_minimum_size = Vector2(0, 34)
	box.add_child(t)
	if show_all:
		var st: Dictionary = after["stats"]
		for r in STAT_ROWS:
			box.add_child(_text("%s: %s" % [r[0], _num(String(r[2]), _stat_val(st, String(r[1])))], 12, DIM))


func _diff_line(box: VBoxContainer, l: Array) -> void:
	var row := HBoxContainer.new()
	_wrap(row, String(l[0]), 13, l[1])
	if String(l[2]) != "" and HELP.has(String(l[2])):
		row.add_child(_help_btn(String(l[2])))
	box.add_child(row)


func _toggle_all() -> void:
	show_all = not show_all
	_refresh()


func _hero_effect(box: VBoxContainer, it: Dictionary, changes: Dictionary) -> void:
	# for an item you wear: the real change for the hero; otherwise say when it will count
	if progress.call("is_equipped", it):
		_section(box, "Что изменится у героя")
		var now: Dictionary = progress.call("snapshot")
		var after: Dictionary = progress.call("preview", it, changes)
		_show_diff(box, _diff(now, after), after)
	else:
		_wrap(box, "Вещь в сумке: герою это изменится, когда ты её наденешь.", 12, DIM)


# ---------- blacksmith: improve ----------

func _op_upgrade(info: VBoxContainer, status: VBoxContainer, bar: HBoxContainer) -> void:
	if not _need_item(info, status, bar, "Заточка: +10% к основе (урон оружия или броня) и +5% к каждому свойству за ступень, до +5."):
		return
	var it: Dictionary = selected
	_item_card(info, it)
	var up := int(it["up"])
	if up >= Items.MAX_UP:
		_section(info, "Заточка +%d — предел" % up)
		_item_lines(info, it, false)
		_status(status, "✔ Предел заточки +%d достигнут. Дальше эту вещь не улучшить." % Items.MAX_UP, Color(1.0, 0.8, 0.4), 14)
		return
	_section(info, "Ступень +%d → +%d" % [up, up + 1])
	var nx: Dictionary = it.duplicate(true)
	nx["up"] = up + 1
	_wrap(info, "%s → %s" % [Items.base_line(it), Items.base_line(nx)], 14, GOOD)
	var affs: Array = it["affixes"]
	for a in affs:
		var o := Items.affix_line(it, a)
		var n := Items.affix_line(nx, a)
		_wrap(info, ("%s → %s" % [o, n]) if o != n else o + "  (без изменений)", 13, GOOD if o != n else DIM)
	_hero_effect(info, it, {"up": up + 1})
	var c := Items.upgrade_cost(it)
	var ok := _cost_status(status, c)
	_main_btn(bar, "УЛУЧШИТЬ ДО +%d" % (up + 1), Callable(self, "_upgrade"), ok)


# ---------- blacksmith: salvage ----------

func _op_salvage(info: VBoxContainer, status: VBoxContainer, bar: HBoxContainer) -> void:
	var picks: Array = progress.get("salvage_pick")
	if bulk_confirm >= 0:
		var pv: Dictionary = progress.call("salvage_preview", picks)
		var nm := []
		for r in picks:
			nm.append(Items.RARITY_NAMES[int(r)])
		_section(info, "Разобрать отмеченное: " + ", ".join(PackedStringArray(nm)) + "?")
		_wrap(info, "Будет уничтожено вещей: %d" % int(pv["count"]), 16, BAD if int(pv["count"]) > 0 else DIM)
		if int(pv["kept"]) > 0:
			_wrap(info, "Не тронем %d вещ.: заблокированные и из сохранённых сборок." % int(pv["kept"]), 13, DIM)
		_wrap(info, "Получишь: " + (_cost_text(pv["yield"]) if not (pv["yield"] as Dictionary).is_empty() else "ничего"), 14, GOOD)
		if int(pv["codex"]) > 0:
			_wrap(info, "◆ Кодекс пополнится или усилится: %d аспект(а)" % int(pv["codex"]), 14, Items.ASPECT_COLOR)
		_wrap(info, "Разбирается только сумка: надетые вещи и сундук не трогаются.", 12, DIM)
		var cb := _button("Отмена", Callable(self, "_bulk").bind(-1))
		cb.custom_minimum_size = Vector2(120, 52)
		bar.add_child(cb)
		_status(status, "Это действие нельзя отменить.", BAD)
		_main_btn(bar, "РАЗОБРАТЬ %d" % int(pv["count"]), Callable(self, "_salvage_all").bind(0), int(pv["count"]) > 0)
		return
	# tick the qualities that should go in one tap
	_section(info, "Массовый разбор: отметь качество")
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 6)
	grid.add_theme_constant_override("v_separation", 4)
	info.add_child(grid)
	var counts := {}
	for it in progress.get("bag"):
		counts[int(it["rarity"])] = int(counts.get(int(it["rarity"]), 0)) + 1
	for r in range(Items.RARITY_NAMES.size()):
		var on := picks.has(r)
		var tb := _button("%s %s  (%d)" % ["✔" if on else "  ", Items.RARITY_NAMES[r], int(counts.get(r, 0))], Callable(progress, "toggle_salvage_pick").bind(r))
		tb.add_theme_font_size_override("font_size", 13)
		tb.alignment = HORIZONTAL_ALIGNMENT_LEFT
		tb.custom_minimum_size = Vector2(0, 40)
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var rc: Color = Items.RARITY_COLORS[r]
		tb.add_theme_color_override("font_color", rc if on else rc.darkened(0.45))
		tb.add_theme_stylebox_override("normal", _box(Color(rc.r, rc.g, rc.b, 0.18) if on else Color(0.07, 0.05, 0.045, 0.9), rc if on else Color(0.3, 0.24, 0.2), 2 if on else 1))
		grid.add_child(tb)
	var pv0: Dictionary = progress.call("salvage_preview", picks)
	var go := _button("Разобрать отмеченное (%d)…" % int(pv0["count"]), Callable(self, "_bulk").bind(1))
	go.add_theme_font_size_override("font_size", 13)
	go.custom_minimum_size = Vector2(0, 40)
	go.disabled = int(pv0["count"]) <= 0
	info.add_child(go)
	if not _need_item(info, status, bar, "Разбор уничтожает вещь и даёт материалы. Аспект легендарки записывается в Кодекс, камни возвращаются целыми."):
		return
	var it: Dictionary = selected
	_item_card(info, it)
	var worn: bool = progress.call("is_equipped", it)
	_section(info, "Что получишь")
	_wrap(info, _cost_text(Items.salvage_yield(it)), 15, GOOD)
	var a := String(it.get("aspect", ""))
	if a != "" and Items.ASPECTS.has(a):
		var codex: Dictionary = progress.get("codex")
		var v := float(it.get("av", Items.aspect_mid(a)))
		match int(progress.call("codex_gain", it)):
			2:
				_wrap(info, "◆ Кодекс: новый аспект «%s» — %s из %s" % [Items.ASPECTS[a][0], Items.aspect_num(a, v), Items.aspect_num(a, Items.aspect_max(a))], 15, Items.ASPECT_COLOR)
			1:
				_wrap(info, "◆ Кодекс: «%s» %s → %s" % [Items.ASPECTS[a][0], Items.aspect_num(a, float(codex[a])), Items.aspect_num(a, v)], 15, Items.ASPECT_COLOR)
			_:
				_wrap(info, "Кодекс не изменится: «%s» там уже %s" % [Items.ASPECTS[a][0], Items.aspect_num(a, float(codex.get(a, v)))], 13, DIM)
	for g in it.get("gems", []):
		var p := String(g).split(":")
		_wrap(info, "Камень вернётся целым: " + Items.gem_name(String(p[0]), int(p[1])), 13, Items.GEMS[String(p[0])][1])
	_section(info, "Что потеряешь")
	_item_lines(info, it, false)
	var lo := String(progress.call("in_loadout", it))
	if lo != "":
		_wrap(info, "Эта вещь входит в сохранённую сборку «%s»." % lo, 13, BAD)
	_lock_btn(bar, it)
	if worn:
		_status(status, "✖ Вещь надета. Сначала сними её у героя.", BAD, 14)
		_main_btn(bar, "РАЗОБРАТЬ", Callable(self, "_noop"), false)
		return
	if bool(it.get("locked", false)):
		_status(status, "Вещь заблокирована — разобрать её нельзя. Сними замок, если она больше не нужна.", Color(1.0, 0.8, 0.4), 14)
		_main_btn(bar, "РАЗОБРАТЬ", Callable(self, "_noop"), false)
		return
	_status(status, "Вещь исчезнет навсегда.", BAD)
	_main_btn(bar, "РАЗОБРАТЬ", Callable(self, "_salvage_one"), true)


func _bulk(r: int) -> void:
	bulk_confirm = r
	_refresh()


# ---------- blacksmith: socket ----------

func _op_socket(info: VBoxContainer, status: VBoxContainer, bar: HBoxContainer) -> void:
	if not _need_item(info, status, bar, "Кузнец пробивает гнездо для камня: в оружии и доспехе до двух, в остальных вещах одно."):
		return
	var it: Dictionary = selected
	_item_card(info, it)
	var n := int(it.get("sockets", 0))
	var mx := Items.max_sockets(String(it["slot"]))
	_section(info, "Гнёзда: %d из %d" % [n, mx])
	_gem_lines(info, it)
	if n >= mx:
		_status(status, "✔ Больше гнёзд в эту вещь не пробить.", Color(1.0, 0.8, 0.4), 14)
		return
	_wrap(info, "Будет: %d из %d. Камни вставляет зачаровательница («Камни»)." % [n + 1, mx], 14, GOOD)
	var ok := _cost_status(status, Items.socket_cost(it))
	_main_btn(bar, "ПРОБИТЬ ГНЕЗДО", Callable(self, "_gem_socket"), ok)


# ---------- enchantress: change a property ----------

func _op_affix(info: VBoxContainer, status: VBoxContainer, bar: HBoxContainer) -> void:
	if not _need_item(info, status, bar, "Зачарование заменяет одну строку свойства. Ты платишь за два случайных варианта и выбираешь: один из них или старое."):
		return
	var it: Dictionary = selected
	_item_card(info, it)
	if not ench_options.is_empty():
		var cur: Dictionary = it["affixes"][ench_index]
		_section(info, "Выбери, что оставить")
		_wrap(info, "Оплачено. Старое свойство можно оставить — тогда ничего не изменится.", 12, DIM)
		_choice_card(info, it, "Оставить старое: " + Items.affix_line(it, cur), {}, true)
		for o in ench_options:
			_choice_card(info, it, "Взять новое: " + Items.affix_line(it, o), o, false)
		_status(status, "Если закрыть окно или выбрать другую вещь, останется старое свойство.", Color(1.0, 0.8, 0.45))
		return
	var lock := int(it["ench"])
	_section(info, "Какую строку менять")
	var affs: Array = it["affixes"]
	for i in range(affs.size()):
		var allowed := lock < 0 or lock == i
		var t := Items.affix_line(it, affs[i])
		if i == lock:
			t += "  ✦ можно менять снова"
		elif not allowed:
			t += "  ✖ закрыто"
		if i == ench_index:
			t = "◆ " + t
		var b := _button(t, _ench_select.bind(i))
		b.add_theme_font_size_override("font_size", 13)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.custom_minimum_size = Vector2(0, 40)
		b.disabled = not allowed
		if i == ench_index:
			b.add_theme_stylebox_override("normal", _box(ENCH_ACCENT.darkened(0.7), ENCH_ACCENT, 2))
		info.add_child(b)
	if lock >= 0:
		_wrap(info, "На этой вещи уже зачарована строка ✦ — менять можно только её.", 12, DIM)
	if ench_index < 0:
		_status(status, "Выбери строку, которую хочешь заменить.", DIM)
		_main_btn(bar, "ПОЛУЧИТЬ ВАРИАНТЫ", Callable(self, "_noop"), false)
		return
	_wrap(info, "Ты платишь за 2 случайных новых свойства для этой строки (не повторяют другие свойства вещи). После оплаты выберешь: новое или старое.", 13, PARCH)
	var c := Items.enchant_cost(it)
	var ok := _cost_status(status, c)
	if int(it["ench_n"]) > 0:
		_status(status, "Попытка №%d: каждая следующая дороже." % (int(it["ench_n"]) + 1), DIM, 12)
	_main_btn(bar, "ПОЛУЧИТЬ ВАРИАНТЫ", Callable(self, "_ench_roll"), ok)


func _choice_card(box: VBoxContainer, it: Dictionary, title: String, choice: Dictionary, keep: bool) -> void:
	var p := PanelContainer.new()
	var st := _box(Color(0.1, 0.06, 0.12, 0.95) if not keep else Color(0.08, 0.07, 0.06, 0.95), ENCH_ACCENT.darkened(0.3 if not keep else 0.6), 2)
	st.set_content_margin_all(8)
	p.add_theme_stylebox_override("panel", st)
	var v := VBoxContainer.new()
	p.add_child(v)
	_wrap(v, title, 14, Color(0.9, 0.75, 1.0) if not keep else PARCH)
	if not keep and progress.call("is_equipped", it):
		var list: Array = (it["affixes"] as Array).duplicate(true)
		list[ench_index] = choice
		var now: Dictionary = progress.call("snapshot")
		var after: Dictionary = progress.call("preview", it, {"affixes": list})
		var d := _diff(now, after)
		for l in (d["warn"] + d["gain"] + d["stats"]).slice(0, 4):
			_wrap(v, String(l[0]), 12, l[1])
	var b := _button("ОСТАВИТЬ СТАРОЕ" if keep else "ВЫБРАТЬ ЭТО", _ench_pick.bind(choice))
	b.custom_minimum_size = Vector2(0, 38)
	v.add_child(b)
	box.add_child(p)


# ---------- enchantress: imprint an aspect ----------

func _op_aspect(info: VBoxContainer, status: VBoxContainer, bar: HBoxContainer) -> void:
	if not _need_item(info, status, bar, "Аспект из Кодекса наносится с лучшей найденной силой. Старый аспект вещи пропадёт (в Кодексе останется)."):
		return
	var it: Dictionary = selected
	_item_card(info, it)
	if String(it.get("set", "")) != "":
		_wrap(info, "✖ Это часть комплекта «%s». На комплектные вещи аспект нанести нельзя — их сила в бонусе комплекта." % Items.SETS[String(it["set"])]["name"], 15, BAD)
		_status(status, "Выбери вещь не из комплекта.", DIM)
		_main_btn(bar, "НАНЕСТИ", Callable(self, "_noop"), false)
		return
	var codex: Dictionary = progress.get("codex")
	var cur := String(it.get("aspect", ""))
	_section(info, "Сейчас")
	if cur != "" and Items.ASPECTS.has(cur):
		_wrap(info, Items.aspect_line(it), 13, Items.ASPECT_COLOR)
	elif String(it.get("unique", "")) != "":
		_wrap(info, Items.unique_line(it) + " — останется, аспект добавится рядом", 13, Items.UNIQUE_COLOR)
	else:
		_wrap(info, "Аспекта нет.", 13, DIM)
	if codex.is_empty():
		_wrap(info, "Кодекс пуст. Разбери легендарную вещь у кузнеца, чтобы изучить её аспект.", 14, DIM)
		_status(status, "Нечего наносить.", DIM)
		_main_btn(bar, "НАНЕСТИ", Callable(self, "_noop"), false)
		return
	_section(info, "Кодекс — выбери аспект")
	var ids := codex.keys()
	for a in ids:
		var t := "%s%s  %s из %s" % ["◆ " if a == asp_sel else "", Items.ASPECTS[a][0], Items.aspect_num(a, float(codex[a])), Items.aspect_num(a, Items.aspect_max(a))]
		if a == cur and absf(float(codex[a]) - float(it.get("av", 0.0))) < 0.001:
			t += "  (уже на вещи)"
		var b := _button(t, _asp_pick.bind(String(a)))
		_icon(b, "asp_" + String(a), 34)
		b.add_theme_font_size_override("font_size", 13)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 38)
		b.add_theme_color_override("font_color", Items.ASPECT_COLOR)
		if a == asp_sel:
			b.add_theme_stylebox_override("normal", _box(ENCH_ACCENT.darkened(0.7), ENCH_ACCENT, 2))
		info.add_child(b)
	if asp_sel == "" or not codex.has(asp_sel):
		_status(status, "Выбери аспект из Кодекса.", DIM)
		_main_btn(bar, "НАНЕСТИ", Callable(self, "_noop"), false)
		return
	var nv := float(codex[asp_sel])
	_section(info, "Будет")
	_wrap(info, "◆ %s (%s): %s" % [Items.ASPECTS[asp_sel][0], Items.aspect_num(asp_sel, nv), Items.aspect_text(asp_sel, nv)], 14, GOOD)
	if cur != "" and cur != asp_sel and Items.ASPECTS.has(cur):
		_wrap(info, "▼ С вещи пропадёт «%s» %s (в Кодексе он останется: %s)" % [Items.ASPECTS[cur][0], Items.aspect_num(cur, float(it.get("av", 0.0))), Items.aspect_num(cur, float(codex.get(cur, 0.0))) if codex.has(cur) else "не изучен"], 13, BAD)
	# the real gain: the same aspect on another worn item works only once
	var other = null
	var eq: Dictionary = progress.get("equipped")
	for s in eq:
		var o = eq[s]
		if o != null and o != it and String(o.get("aspect", "")) == asp_sel:
			other = o
	if other != null:
		var ov := float(other.get("av", 0.0))
		if ov >= nv:
			_wrap(info, "Дубль: «%s» уже действует с «%s» (%s). Новый не добавит силы — работает только сильнейший." % [Items.ASPECTS[asp_sel][0], Items.display_name(other), Items.aspect_num(asp_sel, ov)], 13, BAD)
		else:
			_wrap(info, "«%s» уже есть на «%s» (%s). Работать будет этот, более сильный." % [Items.ASPECTS[asp_sel][0], Items.display_name(other), Items.aspect_num(asp_sel, ov)], 13, Color(1.0, 0.85, 0.45))
	_hero_effect(info, it, {"aspect": asp_sel, "av": nv})
	var ok := _cost_status(status, Items.aspect_cost(it))
	_main_btn(bar, "НАНЕСТИ АСПЕКТ", Callable(self, "_asp_apply"), ok)


# ---------- enchantress: stones ----------

func _op_gems(info: VBoxContainer, status: VBoxContainer, bar: HBoxContainer) -> void:
	if not _need_item(info, status, bar, "Камень даёт разный бонус в оружии, броне и украшениях. Извлечение бесплатное, камень остаётся целым."):
		return
	var it: Dictionary = selected
	_item_card(info, it)
	var n := int(it.get("sockets", 0))
	var gl: Array = it.get("gems", [])
	var group := Items.gem_group(String(it["slot"]))
	var gname := {"weapon": "оружие", "armor": "броня", "jewel": "украшение"}
	if n <= 0:
		_wrap(info, "В этой вещи нет гнёзд. Гнездо пробивает кузнец («Гнездо»).", 14, DIM)
		_status(status, "Нет гнёзд.", DIM)
		_main_btn(bar, "ВСТАВИТЬ", Callable(self, "_noop"), false)
		return
	_section(info, "Гнёзда (%s) — выбери гнездо" % gname[group])
	if gem_sock >= n:
		gem_sock = -1
	if gem_sock < 0:
		gem_sock = gl.size() if gl.size() < n else 0
	for i in range(n):
		var t := ""
		if i < gl.size():
			var p := String(gl[i]).split(":")
			t = "%s: %s" % [Items.gem_name(String(p[0]), int(p[1])), Items.gem_bonus(String(p[0]), int(p[1]), String(it["slot"]))[2]]
		else:
			t = "◇ пустое гнездо"
		var b := _button(("◆ " if i == gem_sock else "") + t, _gem_sock_pick.bind(i))
		if i < gl.size():
			var gp := String(gl[i]).split(":")
			_icon(b, "gem_%s_%s" % [gp[0], gp[1]], 32)
		b.add_theme_font_size_override("font_size", 13)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 38)
		if i == gem_sock:
			b.add_theme_stylebox_override("normal", _box(ENCH_ACCENT.darkened(0.7), ENCH_ACCENT, 2))
		info.add_child(b)
	var occupied := gem_sock < gl.size()
	if occupied:
		var x := _button("Извлечь этот камень (бесплатно, целым)", _gem_out.bind(gem_sock))
		x.add_theme_font_size_override("font_size", 12)
		x.custom_minimum_size = Vector2(0, 34)
		info.add_child(x)
	_section(info, "Твои камни")
	var gems: Dictionary = progress.get("gems")
	if gems.is_empty():
		_wrap(info, "Камней пока нет: они выпадают за волны, в Бездне и у боссов.", 13, DIM)
	var keys := gems.keys()
	keys.sort()
	for k in keys:
		var p := String(k).split(":")
		var g := String(p[0])
		var q := int(p[1])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		var here: String = Items.gem_bonus(g, q, String(it["slot"]))[2]
		var b := _button("%s%s ×%d\nсюда: %s" % ["◆ " if k == gem_pick else "", Items.gem_name(g, q), int(gems[k]), here], _gem_pick_set.bind(String(k)))
		_icon(b, "gem_%s_%d" % [g, q], 40)
		b.add_theme_font_size_override("font_size", 12)
		b.add_theme_color_override("font_color", Items.GEMS[g][1])
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.custom_minimum_size = Vector2(0, 46)
		if k == gem_pick:
			b.add_theme_stylebox_override("normal", _box(ENCH_ACCENT.darkened(0.7), ENCH_ACCENT, 2))
		row.add_child(b)
		if q < 2:
			var cb := _button("3 → 1\n%s" % Items.GEM_Q[q + 1].to_lower(), _gem_merge.bind(String(k)))
			cb.add_theme_font_size_override("font_size", 11)
			cb.custom_minimum_size = Vector2(104, 46)
			cb.disabled = int(gems[k]) < 3
			row.add_child(cb)
		info.add_child(row)
	if gem_pick == "" or not gems.has(gem_pick):
		gem_pick = ""
		_status(status, "Выбери камень из списка.", DIM)
		_main_btn(bar, "ВСТАВИТЬ", Callable(self, "_noop"), false)
		return
	var pp := gem_pick.split(":")
	var g2 := String(pp[0])
	var q2 := int(pp[1])
	_section(info, "Камень «%s»" % Items.gem_name(g2, q2))
	_wrap(info, "В этом гнезде (%s): %s" % [gname[group], Items.gem_bonus(g2, q2, String(it["slot"]))[2]], 15, GOOD)
	var ob := _button(("▾ " if other_sockets else "▸ ") + "Другие гнёзда", Callable(self, "_toggle_other"))
	ob.add_theme_font_size_override("font_size", 12)
	ob.custom_minimum_size = Vector2(0, 32)
	info.add_child(ob)
	if other_sockets:
		var fx: Dictionary = Items.GEM_FX[g2]
		for grp in ["weapon", "armor", "jewel"]:
			if grp != group:
				_wrap(info, "%s: %s +%d%%" % [gname[grp], fx[grp][2], int(fx[grp][1][q2])], 12, DIM)
	if occupied:
		var op := String(gl[gem_sock]).split(":")
		_wrap(info, "▼ Пропадёт: %s (%s). Старый камень вернётся к тебе целым." % [Items.gem_bonus(String(op[0]), int(op[1]), String(it["slot"]))[2], Items.gem_name(String(op[0]), int(op[1]))], 13, BAD)
	var gl2: Array = gl.duplicate()
	if occupied:
		gl2[gem_sock] = gem_pick
	else:
		gl2.append(gem_pick)
	_hero_effect(info, it, {"gems": gl2})
	_status(status, "Бесплатно. Камень можно вынуть в любой момент.", PARCH)
	_main_btn(bar, "ЗАМЕНИТЬ КАМЕНЬ" if occupied else "ВСТАВИТЬ", _gem_put, true)


func _gem_sock_pick(i: int) -> void:
	gem_sock = i
	_refresh()


func _gem_pick_set(k: String) -> void:
	gem_pick = k
	_refresh()


func _toggle_other() -> void:
	other_sockets = not other_sockets
	_refresh()


func _gem_put() -> void:
	if selected == null:
		return
	var gl: Array = selected.get("gems", [])
	var idx := gem_sock if gem_sock < gl.size() else -1
	if progress.call("gem_insert", selected, gem_pick, idx):
		_say("Камень вставлен")


# ---------- help cards ("?") ----------
# key: [title, what it does, when it is useful]
const HELP := {
	"upgrade": ["Заточка", "Каждая ступень: +10% к основе вещи (урон оружия или броня) и +5% ко всем её свойствам. Предел +5. Цена растёт с каждой ступенью; с +2 нужна демоническая сталь, с +4 — пепел души.", "На вещах, которые ты будешь носить долго: легендарках с нужным аспектом и частях комплекта."],
	"salvage": ["Разбор", "Вещь уничтожается. Обычная даёт 2 железа, магическая 3, редкая 2 железа и 1 сталь, легендарная и комплектная 2 стали и 1 пепел, реликвия 4 стали и 3 пепла. Аспект легендарки записывается в Кодекс, если он новый или сильнее. Камни возвращаются целыми.", "Чтобы получить материалы для заточки и пополнить Кодекс. Вещи из сохранённых сборок массовый разбор не трогает."],
	"socket": ["Гнездо", "Кузнец пробивает в вещи гнездо для камня. Оружие и доспех — до двух гнёзд, остальные вещи — одно. Второе гнездо дороже.", "Когда вещь хороша, но ей не хватает одного бонуса: камень можно переставлять бесплатно."],
	"affix": ["Изменить свойство", "Выбираешь строку свойства и платишь. Выпадают 2 случайных свойства, подходящих этой вещи и не повторяющих её остальные строки. Выбираешь одно из них или оставляешь старое. После первого раза на этой вещи можно менять только эту же строку (✦). Каждая попытка дороже.", "Когда у вещи одна бесполезная для твоего билда строка."],
	"aspect": ["Нанести аспект", "Аспект из Кодекса наносится с лучшей силой, которую ты находил. Прежний аспект вещи пропадает, но в Кодексе остаётся. На комплектные вещи аспект нанести нельзя.", "Чтобы собрать нужный эффект на вещи с хорошими свойствами."],
	"aspect_rule": ["Аспект", "Особый эффект легендарной вещи. У каждого аспекта одно число с разбросом. Если один и тот же аспект надет на двух вещах, работает только самый сильный.", "Аспекты определяют билд: блок, рывок, зачистку, умения."],
	"gems": ["Камни", "Камень даёт разный бонус в оружии, броне (и щите) и украшениях. Вставка и извлечение бесплатны, камень остаётся целым. Три одинаковых камня объединяются в один следующего качества: треснувший → чистый → безупречный.", "Чтобы подстроить вещь под бой: перед боссом, для зачистки или для щита."],
	"set": ["Бонус комплекта", "Бонусы включаются, когда надето нужное число частей одного комплекта. Если снять часть и опуститься ниже порога, бонус сразу отключается.", "Комплект силён целиком: проверяй порог перед заменой вещи."],
	"runes": ["Руны", "Две руны работают вместе. Первая решает, за что копится заряд, вторая — что произойдёт, когда заряд полон. Одно действие даёт заряд только один раз. Полный заряд видно по светящемуся кольцу вокруг кнопки.", "Меняй одну половину под бой: условие под свой стиль, эффект под противника."],
	"leech": ["Лечение за удар", "После попадания лечит на это число здоровья. Засчитываются: обычные и тяжёлые удары (за каждого задетого демона), удары «Вихря», раскол льда и удар по метке. Не засчитываются: цепная молния, взрывы, огненный след, шипы, осколки и остальные умения.", "Когда бьёшь часто и по многим врагам."],
	"regen": ["Восстановление", "Каждую секунду возвращает это число здоровья. Работает всегда, даже в блоке и во время рывка.", "Для долгих боёв и Бездны."],
	"atkspd": ["Скорость обычных атак", "Ускоряет взмах обычной атаки. Строка «Время между ударами» показывает итог с учётом вида оружия.", "С быстрым оружием и аспектами, срабатывающими при ударе."],
	"single": ["Урон по одиночной цели", "Бонус к удару, если взмах задел ровно одного демона.", "Против боссов и сильных одиночек."],
	"finisher": ["Последний удар серии", "Бонус к урону последнего удара в серии обычных атак.", "Если доводишь серию до конца."],
	"aoe": ["Радиус умений", "Увеличивает область всех умений: «Вихря», «Кровавой жатвы», «Огненной волны», «Ледяной новы», «Прыжка».", "Для зачистки толпы умениями."],
	"cdr_multi": ["Возврат перезарядки за цель", "Если умение задело несколько демонов, за каждого сверх первого возвращается часть перезарядки (не больше половины).", "Против толп: умение готово снова быстрее."],
	"dashcd": ["Перезарядка рывка", "Сокращает время до следующего рывка (обычно 3 с).", "С «Огненным следом» и руной «Странник»."],
	"counterspd": ["Скорость контрудара", "После точного блока тяжёлый удар 2 секунды выполняется быстрее.", "Для игры от щита."],
	"blockmove": ["Шаг в блоке", "Позволяет двигаться, держа щит. Значение — доля обычной скорости.", "Чтобы подходить к колдунам под защитой."],
	"freezedur": ["Длительность заморозки", "Удлиняет любую твою заморозку: «Ледяную нову», «Ледяной щит».", "С комплектом «Вечный Лёд» и «Расколом»."],
	"stagger": ["Ошеломление", "Тяжёлые удары заполняют жёлтую полосу под здоровьем босса (после точного блока — в 1,5 раза сильнее). Полная полоса — босс оглушён на 2,5 с.", "Против боссов."],
	"bleed": ["Кровотечение", "Обычные удары накладывают кровотечение: этот процент урона удара наносится ещё раз за 3 секунды. Новые удары добавляются к остатку.", "С быстрым оружием и кольцом «Последняя капля»."],
	"reach": ["Дальность удара", "Увеличивает расстояние, на котором достаёт обычный и тяжёлый удар.", "Чтобы бить, не подходя вплотную."],
	"sweep": ["Ширина взмаха", "Расширяет сектор удара: задеваешь больше демонов сбоку.", "Для зачистки."],
	"blockwin": ["Окно точного блока", "Точный блок — удар пришёл вскоре после того, как ты поднял щит (обычно 0,45 с). Только точный блок даёт контрудар, метки, заморозку, барьер и отражение.", "Для щитовых билдов."],
	"interrupt": ["Сопротивление прерыванию", "Сильный удар (больше 8% здоровья) сбивает замах тяжёлой атаки. Это шанс устоять. Удар босса сбивает всегда.", "Если любишь тяжёлые удары в толпе."],
	"barrier": ["Барьер", "Точный блок даёт щит из этой доли здоровья на 4 секунды. Он поглощает урон первым.", "Против боссов и колдунов."],
	"magres": ["Сопротивление магии", "Уменьшает урон огненных шаров и другой магии.", "Против колдунов и боссов."],
	"dodge": ["Уклонение", "Шанс полностью избежать удара.", "Всегда полезно, но до 30%."],
}


func _help_btn(key: String) -> Button:
	var b := Button.new()
	b.text = "?"
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(32, 30)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("normal", _box(Color(0.12, 0.09, 0.07, 0.95), BRONZE, 1))
	b.add_theme_color_override("font_color", Color(1.0, 0.82, 0.5))
	b.pressed.connect(_show_help.bind(key))
	if not HELP.has(key):
		b.visible = false
	return b


func _show_help(key: String) -> void:
	# a card on top; closing it leaves the screen exactly as it was
	if help_layer == null:
		help_layer = Control.new()
		help_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(help_layer)
	for c in help_layer.get_children():
		help_layer.remove_child(c)
		c.queue_free()
	root.move_child(help_layer, root.get_child_count() - 1)
	help_layer.visible = true
	var shade := ColorRect.new()
	shade.color = Color(0, 0, 0, 0.6)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	shade.gui_input.connect(_help_shade)
	help_layer.add_child(shade)
	var p := PanelContainer.new()
	var st := _box(Color(0.08, 0.06, 0.05, 0.99), BRONZE, 2)
	st.set_content_margin_all(14)
	p.add_theme_stylebox_override("panel", st)
	# the card is as tall as its text, centred
	p.custom_minimum_size = Vector2(580, 0)
	p.set_anchors_preset(Control.PRESET_CENTER)
	p.grow_horizontal = Control.GROW_DIRECTION_BOTH
	p.grow_vertical = Control.GROW_DIRECTION_BOTH
	help_layer.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var h: Array = HELP[key]
	v.add_child(_text(String(h[0]), 19, Color(1.0, 0.7, 0.4)))
	var tv := VBoxContainer.new()
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_theme_constant_override("separation", 4)
	v.add_child(tv)
	tv.add_child(_text("Что делает", 13, DIM))
	_wrap(tv, String(h[1]), 14, PARCH)
	tv.add_child(_text("Когда полезно", 13, DIM))
	_wrap(tv, String(h[2]), 14, PARCH)
	var mine := _help_hero(key)
	if mine != "":
		tv.add_child(_text("У твоего героя", 13, DIM))
		_wrap(tv, mine, 14, GOOD)
	var ok := _button("Понятно", Callable(self, "_help_close"))
	ok.custom_minimum_size = Vector2(0, 44)
	v.add_child(ok)


func _help_shade(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and (ev as InputEventMouseButton).pressed:
		_help_close()


func _help_close() -> void:
	help_layer.visible = false


func _help_hero(key: String) -> String:
	var st: Dictionary = progress.call("stats")
	match key:
		"leech":
			return "Сейчас: %s здоровья за каждое засчитанное попадание." % _num("%.1f", float(st["leech"]))
		"regen":
			return "Сейчас: %s здоровья в секунду." % _num("%.1f", float(st["regen"]))
		"atkspd":
			return "Время между ударами сейчас: %s (%s)." % [_num("%.2f с", _stat_val(st, "swing")), Items.WEAPON_NAMES.get(st["wkind"], "")]
		"dashcd":
			return "Рывок сейчас перезаряжается %s." % _num("%.1f с", _stat_val(st, "dash"))
		"blockwin":
			return "Окно точного блока сейчас: %s." % _num("%.2f с", _stat_val(st, "blockwin_s"))
		"barrier":
			return "Барьер сейчас: %d здоровья на 4 с." % int(round(_stat_val(st, "barrier_hp")))
		"set":
			var parts := []
			var snap: Dictionary = progress.call("snapshot")
			for sid in snap["sets"]:
				parts.append("«%s»: %d из %d" % [Items.SETS[sid]["name"], int(snap["sets"][sid]), Items.set_slots(String(sid)).size()])
			return "Надето: " + ", ".join(PackedStringArray(parts)) if not parts.is_empty() else ""
		"runes":
			return _rune_phrase()
	if STAT_KEYS_PCT.has(key):
		return "Сейчас: %s%%." % _num("%d", float(st.get(key, 0.0)))
	return ""


const STAT_KEYS_PCT := ["single", "finisher", "aoe", "cdr_multi", "counterspd", "blockmove", "freezedur", "stagger", "bleed", "reach", "sweep", "interrupt", "magres", "dodge"]


# ---------- runes: two halves, one sentence ----------
const RUNE_PHRASE := {
	"guard": "Блокируй удары (точный блок — вдвое быстрее)",
	"wanderer": "Попадай по врагу в первую секунду после рывка",
	"harvest": "Задевай одной атакой трёх разных врагов",
	"verdict": "чтобы зарядить следующий тяжёлый удар: +150% урона по одной цели",
	"echo": "чтобы следующее умение повторилось на 50% силы",
	"pull": "чтобы следующий обычный удар стянул демонов в 5 м к цели",
}


func _rune_phrase() -> String:
	var c := String(progress.get("rune_c"))
	var e := String(progress.get("rune_e"))
	return "%s, %s." % [RUNE_PHRASE.get(c, "?"), RUNE_PHRASE.get(e, "?")]


# ---------- full character sheet (like Diablo: every number, by section) ----------
const SHEET := [
	["АТАКА", ["hit", "swing", "crit", "critdmg", "single", "finisher", "heavydmg", "frozendmg", "bleed", "reach", "sweep", "stagger"]],
	["ЗАЩИТА", ["max_hp", "armor", "dodge", "magres", "blockwin_s", "barrier_hp", "interrupt", "counterspd", "blockmove"]],
	["ПОДДЕРЖКА", ["regen", "leech", "potion", "dash", "skilldmg", "aoe", "cdr_multi", "freezedur", "gold"]],
]
var sheet_layer: Control


func _sheet_close() -> void:
	if sheet_layer != null:
		sheet_layer.visible = false


func _show_sheet() -> void:
	if sheet_layer == null:
		sheet_layer = Control.new()
		sheet_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
		root.add_child(sheet_layer)
	for c in sheet_layer.get_children():
		sheet_layer.remove_child(c)
		c.queue_free()
	root.move_child(sheet_layer, root.get_child_count() - 1)
	sheet_layer.visible = true
	var p := PanelContainer.new()
	var st := _box(Color(0.06, 0.045, 0.04, 0.99), BRONZE, 2)
	st.set_content_margin_all(12)
	p.add_theme_stylebox_override("panel", st)
	p.set_anchors_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 40
	p.offset_right = -40
	p.offset_top = 14
	p.offset_bottom = -14
	sheet_layer.add_child(p)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	p.add_child(v)
	var top := HBoxContainer.new()
	v.add_child(top)
	var st0: Dictionary = progress.call("stats")
	var attrs := "Сила %d · Ловкость %d · Живучесть %d · Интеллект %d" % [int(st0["str"]), int(st0["dex"]), int(st0["vit"]), int(st0["int"])]
	_wrap(top, "ХАРАКТЕРИСТИКИ ГЕРОЯ · уровень %d\n%s" % [int(progress.get("level")), attrs], 16, Color(1.0, 0.72, 0.4))
	var cl := _button("Закрыть", Callable(self, "_sheet_close"))
	cl.custom_minimum_size = Vector2(130, 44)
	top.add_child(cl)
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var cols := HBoxContainer.new()
	cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_theme_constant_override("separation", 12)
	sc.add_child(cols)
	var rows := {}
	for r in STAT_ROWS:
		rows[String(r[1])] = r
	for sec in SHEET:
		var col := VBoxContainer.new()
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.add_theme_constant_override("separation", 2)
		cols.add_child(col)
		col.add_child(_text(String(sec[0]), 15, Color(1.0, 0.75, 0.45)))
		var i := 0
		for key in sec[1]:
			if not rows.has(key):
				continue
			var r: Array = rows[key]
			var row := PanelContainer.new()
			var rs := _box(Color(0.12, 0.1, 0.09, 0.95) if i % 2 == 0 else Color(0.09, 0.075, 0.07, 0.95), Color(0.2, 0.16, 0.13), 1)
			rs.set_content_margin_all(4)
			row.add_theme_stylebox_override("panel", rs)
			var h := HBoxContainer.new()
			row.add_child(h)
			var val := _stat_val(st0, String(key))
			var zero := absf(val) < 0.001 and not String(r[2]).ends_with(" с")
			_wrap(h, String(r[0]), 13, DIM if zero else PARCH)
			var vl := _text(_num(String(r[2]), val), 14, DIM if zero else Color(1.0, 0.85, 0.5))
			vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			h.add_child(vl)
			if String(r[4]) != "" and HELP.has(String(r[4])):
				h.add_child(_help_btn(String(r[4])))
			col.add_child(row)
			i += 1
	# what is switched on right now: aspects, unique effects, set bonuses, runes
	var fx := VBoxContainer.new()
	fx.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	fx.add_theme_constant_override("separation", 3)
	cols.add_child(fx)
	fx.add_child(_text("ДЕЙСТВУЮТ", 15, Color(1.0, 0.75, 0.45)))
	var snap: Dictionary = progress.call("snapshot")
	var asp: Dictionary = snap["aspects"]
	for a in asp:
		if Items.ASPECTS.has(a):
			_wrap(fx, "◆ %s: %s" % [Items.ASPECTS[a][0], Items.aspect_text(String(a), float(asp[a]))], 12, Items.ASPECT_COLOR)
		else:
			_wrap(fx, "◆ " + _aspect_name(String(a)), 12, Items.ASPECT_COLOR)
	var un: Dictionary = snap["uniques"]
	for u in un:
		if Items.UNIQUES.has(u):
			_wrap(fx, "★ " + String(Items.UNIQUES[u][0]), 12, Items.UNIQUE_COLOR)
	var sets: Dictionary = snap["sets"]
	for sid in sets:
		var tiers := Items.set_tiers(String(sid))
		for t in range(tiers.size()):
			var on := int(sets[sid]) >= int(tiers[t])
			_wrap(fx, "%s «%s» (%d): %s" % ["✔" if on else "✖", Items.SETS[sid]["name"], int(tiers[t]), Items.bonus_text(Items.SETS[sid]["bonus"][t])], 12, GOOD if on else DIM)
	_wrap(fx, "Руны: " + _rune_phrase(), 12, Items.RUNE_COLOR)
	if asp.is_empty() and un.is_empty() and sets.is_empty():
		_wrap(fx, "Особых эффектов пока нет.", 12, DIM)
