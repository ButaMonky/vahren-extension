# 選択画面の帯（choice）段階D：プリセット8種。式どおりの配置・文字や値や行き先が不変・検査が通る・
# 項目数1〜24で壊れない・位置が画面内に収まる・上限超えは何も変えない。
extends SceneTree

const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
const Presets := preload("res://scripts/strategy/cutscene_choice_presets.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_formulas()
	_all_sizes()
	_keeps()
	_limits()
	print("選択画面のプリセット　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))


func _track(n: int) -> Dictionary:
	var items: Array = []
	for i in n:
		var item := Choice.default_item(i, n, "i%d" % i, "項目%d" % i)
		item.goto = "m" if i % 2 == 0 else ""
		item.description = "説明%d" % i
		items.append(item)
	return {"id": "c1", "kind": "choice", "layer": 1, "start": 0.0, "end": 2.0, "properties": {}, "keys": {}, "items": items}


func _shot(track: Dictionary) -> Dictionary:
	return {"duration": 4.0, "tracks": [track], "markers": [{"time": 1.0, "kind": "label", "name": "m"}]}


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.02


func _formulas() -> void:
	for n: int in [1, 2, 5, 12]:
		var c := (float(n) - 1.0) * 0.5
		var t := _track(n)
		_check(Presets.apply(t, "vertical_list").is_empty(), "縦リスト n=%d が通る" % n)
		var ok := true
		for i in n:
			var normal: Dictionary = t.items[i].looks.normal
			var step := minf(72.0, 760.0 / maxf(1.0, float(n - 1)))
			ok = ok and _near(normal.x, 960.0) and _near(normal.y, 540.0 + (i - c) * step)
		_check(ok, "縦リスト n=%d 位置" % n)
		t = _track(n)
		Presets.apply(t, "horizontal_row")
		ok = true
		for i in n:
			var step := minf(360.0, 1600.0 / maxf(1.0, float(n - 1)))
			ok = ok and _near(t.items[i].looks.normal.x, 960.0 + (i - c) * step) and _near(t.items[i].looks.normal.y, 640.0)
		_check(ok and _near(t.properties.title_y, 480.0), "横並び n=%d 位置" % n)
		# 円形の半径300は板が重ならない8個まで。それより多い時は楕円へ広げる（#1368、check_issue_1368_choice_preset_centers）。
		if n > 8:
			continue
		t = _track(n)
		Presets.apply(t, "ring")
		ok = true
		for i in n:
			var angle := deg_to_rad(-90.0 + i * 360.0 / n)
			ok = ok and _near(t.items[i].looks.normal.x, 960.0 + cos(angle) * 300.0) and _near(t.items[i].looks.normal.y, 540.0 + sin(angle) * 300.0)
		_check(ok, "円形 n=%d 位置" % n)
	# 式どおりが成り立つ個数での特記事項
	var t := _track(5)
	Presets.apply(t, "grid")
	_check(_near(t.items[0].looks.normal.x, 960.0 - 420.0) and _near(t.items[0].looks.normal.y, 560.0 - 70.0)
		and _near(t.items[4].looks.normal.x, 960.0) and _near(t.items[4].looks.normal.y, 560.0 + 70.0), "格子 n=5（3列2行）")
	t = _track(12)
	Presets.apply(t, "grid")
	_check(_near(t.items[1].looks.normal.x, 960.0 - 210.0) and _near(t.items[4].looks.normal.y, 560.0) and _near(t.items[0].looks.normal.y, 420.0), "格子 n=12（4列3行）")
	t = _track(5)
	Presets.apply(t, "character_select")
	_check(_near(t.items[2].looks.normal.x, 960.0) and _near(t.items[2].looks.normal.y, 300.0) and t.items[2].text_dy == 100.0
		and _near(t.items[2].looks.hover.y, 288.0) and t.properties.detail.width == 1200.0 and t.items[2].plate.width == 160.0, "キャラ選択")
	t = _track(3)
	Presets.apply(t, "window_list")
	_check(_near(t.items[2].looks.normal.x, 420.0) and _near(t.items[2].looks.normal.y, 916.0) and t.items[2].plate.width == 0.0
		and _near(t.items[2].looks.hover.x, 436.0) and is_equal_approx(t.items[2].looks.hover.scale, 1.0), "窓の中")
	t = _track(2)
	Presets.apply(t, "yes_no")
	_check(_near(t.items[0].looks.normal.x, 760.0) and _near(t.items[1].looks.normal.x, 1160.0) and _near(t.items[1].looks.normal.y, 640.0)
		and t.items[0].plate.width == 280.0, "はい／いいえ n=2")
	t = _track(3)
	Presets.apply(t, "cards")
	_check(_near(t.items[0].looks.normal.x, 640.0) and t.items[0].plate.height == 400.0 and _near(t.items[0].looks.hover.y, 530.0)
		and is_equal_approx(t.items[0].looks.hover.scale, 1.08) and is_equal_approx(t.items[0].looks.selected.scale, 1.2), "カード")
	var look: Dictionary = t.items[0].looks.normal
	_check(look.opacity == 0.85 and look.easing == "out" and is_equal_approx(look.duration, 0.1)
		and is_equal_approx(t.items[0].looks.selected.duration, 0.25) and t.items[0].looks.hover.color == "#fff2c0ff", "既定の補間と時間")


func _all_sizes() -> void:
	for name: String in Choice.PRESETS:
		var bad := 0
		var outside := 0
		for n in range(1, Choice.ITEM_MAX + 1):
			var t := _track(n)
			if not Presets.apply(t, name).is_empty():
				bad += 1
				continue
			var shot := _shot(t)
			if not Cuts.validate(shot).is_empty():
				bad += 1
				print("  検査 %s n=%d: %s" % [name, n, Cuts.validate(shot)])
			for item: Dictionary in t.items:
				for look_name: String in Choice.LOOK_NAMES:
					var look: Dictionary = item.looks[look_name]
					if float(look.x) < 0.0 or float(look.x) > 1920.0 or float(look.y) < 0.0 or float(look.y) > 1080.0:
						outside += 1
			if float(t.properties.title_x) < 0.0 or float(t.properties.title_x) > 1920.0 or float(t.properties.title_y) < 0.0 or float(t.properties.title_y) > 1080.0:
				outside += 1
		_check(bad == 0, "%s：1〜24個が検査を通る" % name)
		_check(outside == 0, "%s：位置が画面内" % name)


func _keeps() -> void:
	for name: String in Choice.PRESETS:
		var t := _track(5)
		var before: Array = []
		for item: Dictionary in t.items:
			before.append([item.id, item.label, item.value, item.goto, item.image, item.description])
		Presets.apply(t, name)
		var same := true
		for i in 5:
			var item: Dictionary = t.items[i]
			same = same and before[i] == [item.id, item.label, item.value, item.goto, item.image, item.description]
		_check(same and t.items.size() == 5 and t.properties.preset == name, "%s：文字・値・行き先・絵・数は変わらない" % name)
	var t := _track(1)
	Presets.apply(t, "yes_no")
	_check(t.items.size() == 2 and t.items[1].label == "いいえ" and t.items[0].label == "項目0" and Cuts.validate(_shot(t)).is_empty(), "yes_no は2個に満たなければ足す")
	t = _track(3)
	t.properties = {"default_index": 2}
	Presets.apply(t, "ring")
	_check(t.properties.default_index == 2 and t.properties.preset == "ring", "既定のカーソルは範囲内のまま")
	var again := t.duplicate(true)
	Presets.apply(again, "ring")
	_check(again == t, "同じプリセットを2回当てても同じ（べき等）")


func _limits() -> void:
	var t := _track(Choice.ITEM_MAX + 1)
	var snapshot := t.duplicate(true)
	_check(not Presets.apply(t, "grid").is_empty() and t == snapshot, "25個は上限超えで何も変えない")
	t = _track(2)
	snapshot = t.duplicate(true)
	_check(not Presets.apply(t, "no_such").is_empty() and t == snapshot, "知らない名前は何も変えない")
	_check(Presets.problem({"items": []}, "grid") != "", "0個は問題")
	t = _track(Choice.ITEM_MAX)
	_check(Presets.problem(t, "yes_no").is_empty(), "24個の yes_no は通る")


func _check(ok: bool, description: String) -> void:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + description)
