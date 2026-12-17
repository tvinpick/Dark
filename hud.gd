extends Control

signal attack_requested
signal gear_requested
signal block_requested
signal pixel_requested
signal heavy_requested
signal potion_requested
signal zoom_requested
signal setting_changed(key: String, value: Variant)
signal spawn_requested(count: int)
signal camera_drag(rel: Vector2)
signal camera_reset
signal bag_requested
signal dash_requested
signal skill_requested
var skill_pos := Vector2.ZERO
var skill_cd := 0.0
var skill_name := ""
var skill_id := ""
var boss_name := ""
var boss_frac := 1.0
var choice_text := ""
var dash_pos := Vector2.ZERO
var dash_cd := 0.0
signal interact_requested
signal next_wave_requested
signal camp_requested
signal later_requested
var goal_text := ""
var boss_poise := 0.0
var boss_heat := -1.0   # Malgarot's inner heat 0..1 (-1: this boss has none)
var rune_frac := 0.0
var rune_fx := ""
var barrier_frac := 0.0
var cam_finger := -99
var cam_last := Vector2.ZERO
var cam_tap_time := -10.0
var move_vector := Vector2.ZERO
var finger := -1
var mouse_held := false
var pixel_on := false
var gear_mode := 0
var base := Vector2.ZERO
var attack_pos := Vector2.ZERO
var gear_pos := Vector2.ZERO
var pixel_pos := Vector2.ZERO
var heavy_pos := Vector2.ZERO
var potion_pos := Vector2.ZERO
var zoom_pos := Vector2.ZERO
var dead := false
var block_pos := Vector2.ZERO
var wave_line := ""
var banner_title := ""
var banner_sub := ""
var banner_time := 0.0
var banner_total := 1.0
var movement_speed := 0.0
var hp := 100.0
var max_hp := 100.0
var level := 1
var xp_frac := 0.0
var points := 0
var interact_label := ""
var wave_choice := false
var next_wave := 2
var notices: Array = []
var potions := 5
var gold := 0
var items := [0, 0, 0, 0]
var action_label := ""
var zoomed := false
var radius := 88.0
var elapsed := 0.0
var fps := 0
var settings_pos := Vector2.ZERO
var settings_open := false
var immortal := false
var auto_fight := false
var auto_move := false
var tap_mode := false        # control: false = joystick, true = tap where to go / whom to hit
signal tap_ground(pos: Vector2)
var tap_finger := -99
var mob_limit := true
var speed_index := 1
const SPEEDS := [1.0, 1.25, 1.5]
const QUALITY := [0.65, 0.85, 1.0]
const QUALITY_NAMES := ["Низкое", "Среднее", "Высокое"]
var quality_index := 1
const CROWD_NAMES := ["Выкл", "Мало", "Средне", "Много"]
var crowd_index := 2
const ROW_H := 46.0
const UI := "res://assets/ui/"
var tex := {}


func _t(n: String) -> Texture2D:
	if not tex.has(n):
		tex[n] = load(UI + n + ".png")
	return tex[n]
const PANEL_W := 440.0

func _ready() -> void:
	resized.connect(_layout)
	_layout()

func _layout() -> void:
	base = Vector2(118,size.y-118)
	attack_pos = Vector2(size.x-90,size.y-90)
	heavy_pos = Vector2(size.x-90,size.y-205)
	block_pos = Vector2(size.x-205,size.y-75)
	dash_pos = Vector2(size.x-200,size.y-190)
	skill_pos = Vector2(size.x-310,size.y-110)
	settings_pos = Vector2(size.x-42,40)
	gear_pos = Vector2(-9999,-9999)
	potion_pos = Vector2(-9999,-9999)
	zoom_pos = Vector2(-9999,-9999)
	pixel_pos = Vector2(-9999,-9999)
	queue_redraw()

func announce(title: String, sub: String, seconds: float) -> void:
	banner_title = title
	banner_sub = sub
	banner_time = seconds
	banner_total = seconds
	queue_redraw()


func _process(delta: float) -> void:
	if banner_time > 0.0:
		banner_time -= delta
		queue_redraw()
	if not notices.is_empty():
		for n in notices:
			n[2] = float(n[2]) - delta
		while not notices.is_empty() and float(notices[0][2]) <= 0.0:
			notices.pop_front()
		queue_redraw()
	elapsed += delta
	if elapsed > 0.25:
		elapsed = 0.0
		fps = Engine.get_frames_per_second()
		queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_press(event.position,event.index)
		elif tap_finger == event.index:
			tap_finger = -99
		elif finger == event.index:
			_release()
		elif cam_finger == event.index:
			cam_finger = -99
	elif event is InputEventScreenDrag:
		if tap_finger == event.index:
			tap_ground.emit(event.position)
		elif finger == event.index:
			_move(event.position)
		elif cam_finger == event.index:
			camera_drag.emit(event.position - cam_last)
			cam_last = event.position
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		if event.pressed:
			mouse_held = true
			_press(event.position,-2)
		else:
			mouse_held = false
			if tap_finger == -2:
				tap_finger = -99
			if finger == -2:
				_release()
			if cam_finger == -2:
				cam_finger = -99
	elif event is InputEventMouseMotion and event.device == InputEvent.DEVICE_ID_EMULATION:
		pass
	elif event is InputEventMouseMotion and mouse_held and tap_finger == -2:
		tap_ground.emit(event.position)
	elif event is InputEventMouseMotion and mouse_held and finger == -2:
		_move(event.position)
	elif event is InputEventMouseMotion and mouse_held and cam_finger == -2:
		camera_drag.emit(event.position - cam_last)
		cam_last = event.position
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.physical_keycode == KEY_SPACE:
			attack_requested.emit()
		elif event.physical_keycode == KEY_B:
			block_requested.emit()
		elif event.physical_keycode == KEY_H:
			heavy_requested.emit()
		elif event.physical_keycode == KEY_E:
			skill_requested.emit()
		elif event.physical_keycode == KEY_SHIFT:
			dash_requested.emit()
		elif event.physical_keycode == KEY_Q:
			potion_requested.emit()
		elif event.physical_keycode == KEY_Z:
			_zoom()
		elif event.physical_keycode == KEY_E:
			_swap()
		elif event.physical_keycode == KEY_P:
			_pixel()

func _panel_rect() -> Rect2:
	var h := ROW_H * 10.0 + 60.0
	return Rect2(size.x / 2.0 - PANEL_W / 2.0, size.y / 2.0 - h / 2.0, PANEL_W, h)


func _rows() -> Array:
	return [
		["Управление", "КАСАНИЕ" if tap_mode else "ДЖОЙСТИК"],
		["Бессмертие", "ВКЛ" if immortal else "ВЫКЛ"],
		["Автобой", "ВКЛ" if auto_fight else "ВЫКЛ"],
		["Автодвижение", "ВКЛ" if auto_move else "ВЫКЛ"],
		["Лимит 35 демонов на арене", "ВКЛ" if mob_limit else "ВЫКЛ"],
		["Скорость игры", "x%.2f" % float(SPEEDS[speed_index])],
		["Чёткость картинки", QUALITY_NAMES[quality_index]],
		["Зрители на трибунах", CROWD_NAMES[crowd_index]],
		["Добавить 10 демонов", "+10"],
		["Закрыть", ""],
	]


func _panel_press(p: Vector2) -> void:
	var r := _panel_rect()
	if not r.has_point(p):
		settings_open = false
		queue_redraw()
		return
	var row := int((p.y - r.position.y - 50.0) / ROW_H)
	if row == 0:
		tap_mode = not tap_mode
		reset_input()
		setting_changed.emit("tap_mode", tap_mode)
		queue_redraw()
		return
	row -= 1
	match row:
		0:
			immortal = not immortal
			setting_changed.emit("immortal", immortal)
		1:
			auto_fight = not auto_fight
			setting_changed.emit("auto_fight", auto_fight)
		2:
			auto_move = not auto_move
			setting_changed.emit("auto_move", auto_move)
		3:
			mob_limit = not mob_limit
			setting_changed.emit("limit", mob_limit)
		4:
			speed_index = (speed_index + 1) % SPEEDS.size()
			setting_changed.emit("speed", SPEEDS[speed_index])
		5:
			quality_index = (quality_index + 1) % QUALITY.size()
			setting_changed.emit("quality", QUALITY[quality_index])
		6:
			crowd_index = (crowd_index + 1) % CROWD_NAMES.size()
			setting_changed.emit("crowd", crowd_index)
		7:
			spawn_requested.emit(10)
		8:
			settings_open = false
	queue_redraw()


func notify(text: String, col: Color) -> void:
	notices.append([text, col, 3.0])
	if notices.size() > 4:
		notices.pop_front()
	queue_redraw()


func _bag_rect() -> Rect2:
	return Rect2(12, 62, 60, 60)


func _interact_rect() -> Rect2:
	return Rect2(size.x / 2 - 135, size.y - 104, 270, 94)


func _choice_rect(i: int) -> Rect2:
	return Rect2(size.x / 2 - 345 + 230 * i, size.y * 0.34, 220, 76)


func _press(p: Vector2, index: int) -> void:
	if settings_open:
		_panel_press(p)
		return
	if p.distance_to(settings_pos) < 36.0:
		settings_open = true
		reset_input()
		queue_redraw()
		return
	if _bag_rect().has_point(p):
		bag_requested.emit()
		return
	if interact_label != "" and _interact_rect().has_point(p):
		interact_requested.emit()
		return
	if wave_choice:
		if _choice_rect(0).has_point(p):
			next_wave_requested.emit()
			return
		if _choice_rect(1).has_point(p):
			camp_requested.emit()
			return
		if _choice_rect(2).has_point(p):
			later_requested.emit()
			return
	# Generous touch areas; when two overlap, the nearest button wins.
	var best := ""
	var best_d := INF
	for b in [["attack", attack_pos, 78.0], ["heavy", heavy_pos, 64.0], ["block", block_pos, 62.0], ["dash", dash_pos, 58.0], ["skill", skill_pos, 58.0]]:
		var d: float = p.distance_to(b[1])
		if d < float(b[2]) and d < best_d:
			best_d = d
			best = String(b[0])
	match best:
		"attack":
			attack_requested.emit()
			return
		"heavy":
			heavy_requested.emit()
			return
		"block":
			block_requested.emit()
			return
		"dash":
			dash_requested.emit()
			return
		"skill":
			skill_requested.emit()
			return
	if tap_mode:
		# the top strip of the screen turns the camera (double tap there puts it back);
		# anywhere else the finger chooses where to go and keeps steering while held
		if p.y < _cam_strip_h() and cam_finger == -99:
			var now0 := Time.get_ticks_msec() / 1000.0
			if now0 - cam_tap_time < 0.3:
				camera_reset.emit()
			cam_tap_time = now0
			cam_finger = index
			cam_last = p
			return
		if tap_finger == -99:
			tap_finger = index
			tap_ground.emit(p)
			return
	elif p.distance_to(base) < radius+80.0 and finger == -1:
		finger = index
		_move(p)
		return
	if cam_finger == -99:
		# One finger on free screen space turns the camera; a double tap puts it back.
		var now := Time.get_ticks_msec() / 1000.0
		if now - cam_tap_time < 0.3:
			camera_reset.emit()
		cam_tap_time = now
		cam_finger = index
		cam_last = p

func _move(p: Vector2) -> void:
	move_vector = ((p-base)/radius).limit_length(1.0)
	if move_vector.length()<0.06:
		move_vector = Vector2.ZERO
	queue_redraw()

func _cam_strip_h() -> float:
	return size.y * 0.2


func reset_input() -> void:
	# drop every active touch and stop the stick (menus opening, app losing focus)
	finger = -1
	cam_finger = -99
	tap_finger = -99
	mouse_held = false
	move_vector = Vector2.ZERO
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		reset_input()


func _release() -> void:
	finger = -1
	move_vector = Vector2.ZERO
	queue_redraw()

func _swap() -> void:
	gear_requested.emit()
	queue_redraw()

func _zoom() -> void:
	zoomed = not zoomed
	zoom_requested.emit()
	queue_redraw()

func _pixel() -> void:
	pixel_on = not pixel_on
	pixel_requested.emit()
	queue_redraw()

func _draw() -> void:
	# Minimal, see-through HUD: joystick, three combat buttons and the settings button.
	var ink := Color(0.93,0.87,0.78,0.75)
	var rim := Color(0.76,0.59,0.37,0.45)
	var bg := Color(0.05,0.045,0.06,0.28)
	draw_texture_rect(_t("r_settings"), Rect2(settings_pos - Vector2(30, 30), Vector2(60, 60)), false, Color(1, 1, 1, 0.8))
	_draw_status(ink, rim, bg)
	if settings_open:
		var prim := Color(0.76,0.59,0.37,0.85)
		var pink := Color(0.89,0.83,0.73)
		var r := _panel_rect()
		draw_rect(r,Color(0.04,0.03,0.04,0.94))
		draw_rect(r,prim,false,2.0)
		draw_string(ThemeDB.fallback_font,r.position+Vector2(20,34),"НАСТРОЙКИ   (FPS %d)" % fps,HORIZONTAL_ALIGNMENT_LEFT,-1,20,pink)
		var rows := _rows()
		for i in range(rows.size()):
			var y := r.position.y + 50.0 + ROW_H * float(i)
			draw_line(Vector2(r.position.x+12,y),Vector2(r.end.x-12,y),Color(prim.r,prim.g,prim.b,0.3),1.0)
			draw_string(ThemeDB.fallback_font,Vector2(r.position.x+20,y+30),String(rows[i][0]),HORIZONTAL_ALIGNMENT_LEFT,-1,17,pink)
			var v := String(rows[i][1])
			if v != "":
				var on := v == "ВКЛ" or v.begins_with("x") or v == "+10"
				var box := Rect2(r.end.x-120,y+7,100,32)
				draw_rect(box,Color(0.45,0.12,0.08,0.95) if on else Color(0.15,0.13,0.14,0.95))
				draw_rect(box,prim,false,1.0)
				var tw := ThemeDB.fallback_font.get_string_size(v,HORIZONTAL_ALIGNMENT_LEFT,-1,16).x
				draw_string(ThemeDB.fallback_font,Vector2(box.position.x+50-tw/2,y+29),v,HORIZONTAL_ALIGNMENT_LEFT,-1,16,Color(1,0.92,0.85))
	if banner_time > 0.0:
		var a := clampf(banner_time / 0.5, 0.0, 1.0) * clampf((banner_total - banner_time) / 0.3 + 0.2, 0.0, 1.0)
		var font := ThemeDB.fallback_font
		var tw := font.get_string_size(banner_title,HORIZONTAL_ALIGNMENT_LEFT,-1,40).x
		var sw := font.get_string_size(banner_sub,HORIZONTAL_ALIGNMENT_LEFT,-1,18).x
		draw_rect(Rect2(size.x/2-maxf(tw,sw)/2-30,size.y*0.22-48,maxf(tw,sw)+60,84),Color(0.04,0.0,0.0,0.55*a))
		draw_string(font,Vector2(size.x/2-tw/2,size.y*0.22),banner_title,HORIZONTAL_ALIGNMENT_LEFT,-1,40,Color(1.0,0.45,0.2,a))
		draw_string(font,Vector2(size.x/2-sw/2,size.y*0.22+26),banner_sub,HORIZONTAL_ALIGNMENT_LEFT,-1,18,Color(0.95,0.85,0.75,a))
	if tap_mode:
		# a faint hint where the camera strip is
		var hy := _cam_strip_h()
		var font := ThemeDB.fallback_font
		draw_line(Vector2(size.x * 0.3, hy), Vector2(size.x * 0.7, hy), Color(1.0, 0.85, 0.6, 0.12), 1.0)
		var ht := "◄   поворот камеры   ►"
		var hw := font.get_string_size(ht, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		draw_string(font, Vector2(size.x / 2 - hw / 2, hy - 6), ht, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.85, 0.6, 0.28 if cam_finger == -99 else 0.6))
	if not tap_mode:
		draw_circle(base,radius,Color(0.05,0.045,0.06,0.18))
		draw_arc(base,radius,0,TAU,48,rim,2.0,true)
		draw_arc(base,radius*0.72,0,TAU,48,Color(rim.r,rim.g,rim.b,0.2),1.5,true)
		draw_circle(base+move_vector*radius*0.68,26,Color(0.77,0.64,0.49,0.40))
	_round(attack_pos, 58.0, "r_attack")
	_round(heavy_pos, 48.0, "r_heavy")
	_round(block_pos, 46.0, "r_block")
	# rune charge: a thin ring around the button that spends it, glowing when ready
	if rune_frac > 0.0:
		var rp: Vector2 = heavy_pos if rune_fx == "verdict" else (attack_pos if rune_fx == "pull" else skill_pos)
		var rr := 54.0 if rune_fx == "verdict" else (64.0 if rune_fx == "pull" else 52.0)
		var rc := Color(0.55, 0.85, 1.0, 0.85)
		if rune_frac >= 1.0:
			var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() / 160.0)
			draw_arc(rp, rr + 3.0, 0, TAU, 48, Color(0.6, 0.9, 1.0, 0.35 * pulse), 8.0, true)
			rc.a = 1.0
		draw_arc(rp, rr, -PI / 2.0, -PI / 2.0 + TAU * clampf(rune_frac, 0.0, 1.0), 48, rc, 3.0, true)
	# dash: round frame, arrows, cooldown shade sweeping away
	_round(dash_pos, 42.0, "r_plus2")
	draw_circle(dash_pos, 27.0, Color(0.06, 0.03, 0.03, 0.85))
	var dfont := ThemeDB.fallback_font
	var dw := dfont.get_string_size("»", HORIZONTAL_ALIGNMENT_LEFT, -1, 40).x
	draw_string(dfont, dash_pos + Vector2(-dw / 2.0, 13), "»", HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(1.0, 0.65, 0.3, 0.8))
	if dash_cd > 0.0:
		draw_arc(dash_pos, 18.0, -PI / 2.0, -PI / 2.0 + TAU * dash_cd, 32, Color(0, 0, 0, 0.7), 20.0)
	# equipped skill
	_round(skill_pos, 46.0, "r_plus2")
	draw_circle(skill_pos, 30.0, Color(0.12, 0.03, 0.02, 0.88))
	# the skill picture; the name only if there is no picture
	var sic: Texture2D = null
	if skill_id != "" and ResourceLoader.exists(UI + "skill_" + skill_id + ".png"):
		sic = _t("skill_" + skill_id)
	var sw := dfont.get_string_size(skill_name, HORIZONTAL_ALIGNMENT_CENTER, -1, 11).x
	if sic != null:
		draw_texture_rect(sic, Rect2(skill_pos - Vector2(31, 31), Vector2(62, 62)), false)
	elif sw <= 58.0:
		draw_string(dfont, skill_pos + Vector2(-sw / 2.0, 4), skill_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1.0, 0.8, 0.5, 0.9))
	else:
		var parts := skill_name.split(" ", false, 1)
		for li in range(parts.size()):
			var w2 := dfont.get_string_size(parts[li], HORIZONTAL_ALIGNMENT_CENTER, -1, 10).x
			draw_string(dfont, skill_pos + Vector2(-w2 / 2.0, -2.0 + 12.0 * li), parts[li], HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1.0, 0.8, 0.5, 0.9))
	if skill_cd > 0.0:
		draw_arc(skill_pos, 15.0, -PI / 2.0, -PI / 2.0 + TAU * skill_cd, 32, Color(0, 0, 0, 0.72), 30.0)
	if goal_text != "" and boss_name == "":
		# between the health frame and the settings button, up to two lines
		var gx0 := 330.0
		var gw := maxf(200.0, size.x - 96.0 - gx0)
		var gp := Vector2(gx0, 24)
		draw_multiline_string_outline(dfont, gp, goal_text, HORIZONTAL_ALIGNMENT_CENTER, gw, 13, 2, 5, Color(0, 0, 0, 0.9))
		draw_multiline_string(dfont, gp, goal_text, HORIZONTAL_ALIGNMENT_CENTER, gw, 13, 2, Color(1.0, 0.8, 0.45))
	# boss health across the top
	if boss_name != "":
		var bw := minf(size.x * 0.5, 520.0)
		var br := Rect2(size.x / 2 - bw / 2, 20, bw, 16)
		draw_rect(br, Color(0.08, 0.01, 0.01, 0.8))
		draw_rect(Rect2(br.position, Vector2(bw * clampf(boss_frac, 0.0, 1.0), 16)), Color(0.75, 0.08, 0.05, 0.9))
		draw_rect(br, Color(0.85, 0.6, 0.3, 0.9), false, 1.5)
		if boss_poise > 0.0:
			draw_rect(Rect2(br.position + Vector2(0, 18), Vector2(bw * clampf(boss_poise, 0.0, 1.0), 4)), Color(1.0, 0.85, 0.3, 0.9))
		if boss_heat >= 0.0:
			# heat: orange, then white-hot near the top; the label tells what happens at 100%
			var hc := Color(1.0, 0.45, 0.1).lerp(Color(1.0, 0.95, 0.8), clampf((boss_heat - 0.8) / 0.2, 0.0, 1.0))
			var hr := Rect2(br.position + Vector2(0, 58), Vector2(bw, 6))
			draw_rect(hr, Color(0.1, 0.03, 0.0, 0.8))
			draw_rect(Rect2(hr.position, Vector2(bw * clampf(boss_heat, 0.0, 1.0), 6)), hc)
			draw_rect(hr, Color(0.85, 0.5, 0.2, 0.8), false, 1.0)
			draw_string_outline(dfont, hr.position + Vector2(0, 20), "Жар %d%%" % int(boss_heat * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, 4, Color(0, 0, 0, 0.9))
			draw_string(dfont, hr.position + Vector2(0, 20), "Жар %d%%" % int(boss_heat * 100.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, hc)
		var nw := dfont.get_string_size(boss_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15).x
		draw_string_outline(dfont, Vector2(size.x / 2 - nw / 2, 54), boss_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 5, Color(0, 0, 0, 0.9))
		draw_string(dfont, Vector2(size.x / 2 - nw / 2, 54), boss_name, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1.0, 0.75, 0.5))

func _draw_status(ink: Color, rim: Color, bg: Color) -> void:
	var font := ThemeDB.fallback_font
	var white := Color(1, 1, 1, 0.85)
	# health: frame from the UI sheet, the unfilled part of its channel is darkened
	var hr := Rect2(6, 2, 250, 55)
	draw_texture_rect(_t("bar_hp"), hr, false, white)
	var f := clampf(hp / maxf(max_hp, 1.0), 0.0, 1.0)
	var cx0 := hr.position.x + hr.size.x * 112.0 / 512.0
	var cx1 := hr.position.x + hr.size.x * 466.0 / 512.0
	var cy0 := hr.position.y + hr.size.y * 46.0 / 112.0
	var cy1 := hr.position.y + hr.size.y * 73.0 / 112.0
	var fx := lerpf(cx0, cx1, f)
	draw_rect(Rect2(fx, cy0, cx1 - fx, cy1 - cy0), Color(0.04, 0.02, 0.02, 0.88))
	if barrier_frac > 0.0:
		draw_rect(Rect2(cx0, cy0, (cx1 - cx0) * clampf(barrier_frac, 0.0, 1.0), (cy1 - cy0) * 0.45), Color(0.85, 0.95, 1.0, 0.75))
	draw_string(font, Vector2(cx0 + 6, cy1 - 3), "%d / %d" % [int(ceil(hp)), int(max_hp)], HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.95, 0.9, 0.95))
	# level next to the health frame
	draw_string_outline(font, Vector2(262, 35), "Ур. %d" % level, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, 4, Color(0, 0, 0, 0.85))
	draw_string(font, Vector2(262, 35), "Ур. %d" % level, HORIZONTAL_ALIGNMENT_LEFT, -1, 15, ink)
	# experience: a thin strip along the bottom edge of the screen
	var xh := 5.0
	draw_rect(Rect2(0, size.y - xh - 1, size.x, xh + 1), Color(0.02, 0.01, 0.02, 0.85))
	draw_rect(Rect2(0, size.y - xh, size.x * clampf(xp_frac, 0.0, 1.0), xh), Color(0.62, 0.36, 0.95, 0.95))
	for i in range(1, 10):
		draw_rect(Rect2(size.x * float(i) / 10.0, size.y - xh, 1, xh), Color(0, 0, 0, 0.6))
	# hero button
	var r := _bag_rect()
	draw_texture_rect(_t("r_hero"), r, false, Color(1, 1, 1, 0.8))
	if points > 0:
		draw_circle(r.end - Vector2(8, 8), 11.0, Color(0.85, 0.15, 0.05, 0.95))
		draw_string(font, r.end - Vector2(17, 3), "+%d" % points, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.95, 0.7))
	# loot notices
	var y := 140.0
	for n in notices:
		var a := clampf(float(n[2]), 0.0, 1.0)
		var c: Color = n[1]
		draw_string(font, Vector2(16, y), String(n[0]), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(c.r, c.g, c.b, a))
		y += 18.0
	# station / portal button in the camp
	if interact_label != "":
		var ir := _interact_rect()
		draw_texture_rect(_t("b_lava"), ir, false)
		var tw := font.get_string_size(interact_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		var ip := Vector2(ir.get_center().x - tw / 2, ir.get_center().y + 8)
		draw_string_outline(font, ip, interact_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, 6, Color(0, 0, 0, 0.9))
		draw_string(font, ip, interact_label, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.95, 0.85))
	# after a cleared wave: fight on or go to the camp
	if wave_choice:
		var labels := [choice_text if choice_text != "" else "ДАЛЬШЕ: ВОЛНА %d" % next_wave, "В ЛАГЕРЬ", "ПРОДОЛЖИТЬ ПОЗЖЕ"]
		for i in range(3):
			var cr := _choice_rect(i)
			draw_texture_rect(_t("b_lava" if i == 0 else ("b_iron" if i == 1 else "b_dark")), cr, false)
			var w := font.get_string_size(labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
			var cp := Vector2(cr.get_center().x - w / 2, cr.get_center().y + 8)
			draw_string_outline(font, cp, labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 6, Color(0, 0, 0, 0.9))
			draw_string(font, cp, labels[i], HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.95, 0.85))


func _round(p: Vector2, r: float, n: String) -> void:
	draw_texture_rect(_t(n), Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, 0.62))


func _button(p: Vector2, r: float, label: String, fill: Color, rim: Color) -> void:
	draw_circle(p,r,fill)
	draw_arc(p,r,0,TAU,48,rim,2.0,true)
	var font := ThemeDB.fallback_font
	var w := font.get_string_size(label,HORIZONTAL_ALIGNMENT_LEFT,-1,15).x
	draw_string(font,p+Vector2(-w/2,5),label,HORIZONTAL_ALIGNMENT_LEFT,-1,15,Color(0.93,0.87,0.78,0.75))
