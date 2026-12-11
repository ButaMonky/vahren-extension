# 演出の選択画面（帯 choice）のプリセット＝「見本の置き方」。選ぶと項目の位置・板・見た目の既定を
# 一括で並べ直すだけで、保存の形は変えない（帯のデータのまま）。数・文字・値・行き先・絵は変えない。
# 例外は yes_no だけで、項目が2個に満たなければ「いいえ」を足す。
# 画面は 1920×1080。項目が多くて式どおりだと画面から出る時は、間隔を詰めて収める。
extends RefCounted

const Choice := preload("cutscene_choice.gd")
const SCREEN := Vector2(1920.0, 1080.0)
const MARGIN := 80.0
const TITLES := {
	"vertical_list": "縦のリスト", "horizontal_row": "横に並べる", "grid": "格子", "character_select": "キャラ選択",
	"window_list": "窓の中", "yes_no": "はい／いいえ", "cards": "カード", "ring": "円形",
}


# 置き方の1項目分。{"x","y","w","h","hover":Vector2(dx,dy),"hover_scale","selected_scale","text_dy"}
static func _slot(x: float, y: float, w: float, h: float) -> Dictionary:
	return {"x": x, "y": y, "w": w, "h": h, "hover": Vector2.ZERO, "hover_scale": 1.05, "selected_scale": 1.12, "text_dy": 0.0}


# 間隔 step（式の値）を、n 個が長さ span に収まるよう必要なら詰める。
static func _fit(step: float, n: int, span: float) -> float:
	if n <= 1:
		return step
	return minf(step, span / float(n - 1))


static func layout(name: String, n: int) -> Dictionary:
	var slots: Array[Dictionary] = []
	var c := (float(n) - 1.0) * 0.5
	var title := Vector2(960.0, 300.0)
	var detail := Choice.DETAIL_DEFAULT.duplicate()
	match name:
		"vertical_list":
			var step := _fit(72.0, n, 760.0)
			for i in n:
				slots.append(_slot(960.0, 540.0 + (float(i) - c) * step, 560.0, minf(56.0, step - 4.0)))
			title = Vector2(960.0, maxf(40.0, 440.0 - c * step))
		"horizontal_row":
			var step := _fit(360.0, n, 1920.0 - MARGIN * 2.0 - 160.0)
			for i in n:
				slots.append(_slot(960.0 + (float(i) - c) * step, 640.0, minf(320.0, step - 8.0), 64.0))
			title = Vector2(960.0, 480.0)
		"grid":
			var m := 3 if n <= 9 else 4
			var r := (n + m - 1) / m
			var step_y := _fit(140.0, r, 700.0)
			for i in n:
				var j := i % m
				var k := i / m
				slots.append(_slot(960.0 + (float(j) - (float(m) - 1.0) * 0.5) * 420.0,
					560.0 + (float(k) - (float(r) - 1.0) * 0.5) * step_y, 400.0, minf(120.0, step_y - 8.0)))
			title = Vector2(960.0, maxf(40.0, 560.0 - (float(r) - 1.0) * 0.5 * step_y - 100.0))
		"character_select":
			var step := _fit(190.0, n, 1920.0 - MARGIN * 2.0 - 160.0)
			for i in n:
				var slot := _slot(960.0 + (float(i) - c) * step, 300.0, minf(160.0, step - 6.0), 160.0)
				slot.hover = Vector2(0.0, -12.0)
				slot.text_dy = 100.0
				slots.append(slot)
			title = Vector2(960.0, 140.0)
			detail = {"x": 360.0, "y": 560.0, "width": 1200.0, "height": 360.0, "color": Choice.DETAIL_DEFAULT.color}
		"window_list":
			var step := _fit(48.0, n, 1040.0 - 820.0)
			for i in n:
				var slot := _slot(420.0, 820.0 + float(i) * step, 0.0, 0.0)
				slot.hover = Vector2(16.0, 0.0)
				slot.hover_scale = 1.0
				slots.append(slot)
			title = Vector2(420.0, 780.0)
		"yes_no":
			var step := _fit(400.0, n, 1920.0 - MARGIN * 2.0 - 280.0)
			for i in n:
				slots.append(_slot(960.0 + (float(i) - c) * step, 640.0, minf(280.0, step - 8.0), 64.0))
			title = Vector2(960.0, 500.0)
		"cards":
			var step := _fit(320.0, n, 1920.0 - MARGIN * 2.0 - 300.0)
			for i in n:
				var slot := _slot(960.0 + (float(i) - c) * step, 560.0, minf(280.0, step - 6.0), 400.0)
				slot.hover = Vector2(0.0, -30.0)
				slot.hover_scale = 1.08
				slot.selected_scale = 1.2
				slots.append(slot)
			title = Vector2(960.0, 260.0)
		"ring":
			for i in n:
				var angle := deg_to_rad(-90.0 + float(i) * 360.0 / float(n))
				slots.append(_slot(960.0 + cos(angle) * 300.0, 540.0 + sin(angle) * 300.0, 200.0, 56.0))
			title = Vector2(960.0, 540.0)
	return {"slots": slots, "title": title, "detail": detail}


static func problem(track: Dictionary, name: String) -> String:
	if name not in Choice.PRESETS:
		return "プリセット名「%s」は使えません。" % name
	var items: Variant = track.get("items")
	if not items is Array or items.is_empty():
		return "項目がありません。"
	var count: int = items.size()
	if name == "yes_no" and count < 2:
		count = 2
	if count > Choice.ITEM_MAX:
		return "項目は%d個までです。" % Choice.ITEM_MAX
	return ""


static func _unused_name(items: Array, base: String) -> String:
	var used := {}
	for entry: Dictionary in items:
		used[String(entry.get("id", ""))] = true
		used[String(entry.get("value", ""))] = true
	var candidate := base
	var n := 2
	while used.has(candidate):
		candidate = "%s_%d" % [base, n]
		n += 1
	return candidate


# 帯をプリセットの置き方に並べ直す（帯そのものを書き換える）。問題があれば何も変えず、その文を返す。
static func apply(track: Dictionary, name: String) -> String:
	var bad := problem(track, name)
	if not bad.is_empty():
		return bad
	var items: Array = track.items
	if name == "yes_no" and items.size() < 2:
		var id := _unused_name(items, "no")
		items.append(Choice.default_item(1, 2, id, "いいえ"))
		if String(items[0].get("label", "")).is_empty():
			items[0].label = "はい"
	var n := items.size()
	var made := layout(name, n)
	var slots: Array = made.slots
	for i in n:
		var slot: Dictionary = slots[i]
		var item: Dictionary = items[i]
		var plate: Dictionary = Choice.PLATE_DEFAULT.merged(item.get("plate", {}), true)
		plate.width = snappedf(float(slot.w), 0.01)
		plate.height = snappedf(float(slot.h), 0.01)
		item.plate = plate
		item.text_dx = 0.0
		item.text_dy = float(slot.text_dy)
		var looks := {}
		for look_name: String in Choice.LOOK_NAMES:
			var look: Dictionary = Choice.LOOK_DEFAULTS[look_name].duplicate()
			var x := snappedf(float(slot.x), 0.01)
			var y := snappedf(float(slot.y), 0.01)
			if look_name == "hover":
				x += float(slot.hover.x)
				y += float(slot.hover.y)
				look.scale = float(slot.hover_scale)
			elif look_name == "selected":
				look.scale = float(slot.selected_scale)
			look.x = x
			look.y = y
			looks[look_name] = look
		item.looks = looks
	var properties: Dictionary = track.get_or_add("properties", {})
	properties.title_x = snappedf(float(made.title.x), 0.01)
	properties.title_y = snappedf(float(made.title.y), 0.01)
	properties.detail = made.detail
	properties.preset = name
	for key: String in ["default_index", "preview_pick"]:
		if properties.has(key):
			properties[key] = clampi(int(properties[key]), 0, n - 1)
	return ""
