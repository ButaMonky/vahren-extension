# #1368：選択画面のプリセットを当てた直後の標準位置で、どの項目の中心を押してもその項目が選ばれるか。
# 「窓の中」「円形」は項目が多いと間隔を詰めすぎて重なり、先頭の中心で4番目の値が決まっていた。
# 8種のプリセット×1〜24個で、保存の形（JSON）を通して読み戻した後に中心の当たりを確かめる。
# あわせて、窓の中・円形の当たり（余白込み）が重ならないこと、少ない個数の置き方が変わらないこと、
# 本編と同じ遊ぶ画面で24個の「窓の中」の先頭の中心をクリックすると先頭の値が決まることを確かめる。
extends SceneTree

const Choice := preload("res://scripts/strategy/cutscene_choice.gd")
const Presets := preload("res://scripts/strategy/cutscene_choice_presets.gd")
const Play := preload("res://scripts/strategy/cutscene_choice_play.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_centers()
	_no_overlap()
	_few_unchanged()
	_play_window_list()
	print("選択画面のプリセット直後の当たり（#1368）　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 「航路00」〜の n 個。値は v00〜（結果の対応を見分けるため、項目の id とは別にする）。
func _track(n: int) -> Dictionary:
	var items: Array = []
	for i in n:
		var item := Choice.default_item(i, n, "r%02d" % i, "航路%02d" % i)
		item.value = "v%02d" % i
		items.append(item)
	return {"id": "c1", "kind": "choice", "layer": 1, "start": 2.0, "end": 2.5,
		"properties": {"result_name": "route"}, "keys": {}, "items": items}


# プリセットを当て、保存と同じく JSON を通して読み戻した帯。
func _applied(name: String, n: int) -> Dictionary:
	var track := _track(n)
	_check(Presets.apply(track, name).is_empty(), "%s n=%d が当たる" % [name, n])
	var parsed: Variant = JSON.parse_string(JSON.stringify(track))
	return parsed if parsed is Dictionary else {}


# 1) 8種×1〜24個：ふつうの見た目の中心はその項目。カーソルが乗った時の見た目の中心もその項目。
func _centers() -> void:
	for name: String in Choice.PRESETS:
		var wrong := 0
		var hover_wrong := 0
		var invalid := 0
		for n in range(1, Choice.ITEM_MAX + 1):
			var track := _applied(name, n)
			var shot := {"duration": 4.0, "tracks": [track], "markers": []}
			if not Cuts.validate(shot).is_empty():
				invalid += 1
			for i in track.items.size():
				var item := Choice.filled_item(track.items[i])
				var normal: Dictionary = item.looks.normal
				if Play.item_at(track, {}, Vector2(float(normal.x), float(normal.y))) != i:
					wrong += 1
				# カーソルが i にある時の見た目（i だけ「カーソル」、ほかは「ふつう」）
				var shown: Array = []
				for k in track.items.size():
					shown.append(Choice.filled_item(track.items[k]).looks["hover" if k == i else "normal"])
				var hover: Dictionary = item.looks.hover
				if Play.item_at(track, {}, Vector2(float(hover.x), float(hover.y)), shown) != i:
					hover_wrong += 1
		_check(invalid == 0, "%s：1〜24個が検査を通る" % name)
		_check(wrong == 0, "%s：1〜24個で各項目の中心がその項目に当たる（ずれ %d 件）" % [name, wrong])
		_check(hover_wrong == 0, "%s：カーソルの見た目の中心もその項目に当たる（ずれ %d 件）" % [name, hover_wrong])


# 項目 index の当たりの矩形（余白 padding 込み・回転なし）。
func _hit_rect(track: Dictionary, index: int, padding: float) -> Rect2:
	var item := Choice.filled_item(track.items[index])
	var font := float(Choice.filled_properties(track.properties).font_size)
	var size := Vector2(float(item.plate.width), float(item.plate.height))
	if size.x <= 0.0 or size.y <= 0.0:
		size = Vector2(maxf(font * String(item.label).length(), font), font * 1.4)
	size = size * float(item.looks.normal.scale) + Vector2.ONE * padding * 2.0
	var center := Vector2(float(item.looks.normal.x), float(item.looks.normal.y))
	return Rect2(center - size * 0.5, size)


# 2) 窓の中・円形は24個まで、項目どうしが重ならず、画面の中に収まる。円形の板は当たりの余白ごと重ならない。
# 窓の中（板なしの文字だけ）は、少ない個数の元の式から行の間隔48が当たりの余白より狭いので、余白なしで見る。
func _no_overlap() -> void:
	var screen := Rect2(Vector2.ZERO, Vector2(1920.0, 1080.0))
	for name: String in ["window_list", "ring"]:
		var padding := Play.HIT_PADDING if name == "ring" else 0.0
		var overlaps := 0
		var outside := 0
		for n in range(1, Choice.ITEM_MAX + 1):
			var track := _applied(name, n)
			for i in n:
				var rect := _hit_rect(track, i, padding)
				if not screen.encloses(rect):
					outside += 1
				for j in range(i + 1, n):
					var other := _hit_rect(track, j, padding)
					# 余白どうしが接する程度は許す（1px未満）
					if rect.grow(-0.5).intersects(other.grow(-0.5)):
						overlaps += 1
		_check(overlaps == 0, "%s：1〜24個で当たりが重ならない（重なり %d 組）" % [name, overlaps])
		_check(outside == 0, "%s：1〜24個で当たりが画面内（はみ出し %d 件）" % [name, outside])
	var ring := _applied("ring", 24)
	var plate: Dictionary = Choice.filled_item(ring.items[0]).plate
	_check(float(plate.width) >= 120.0 and float(plate.height) >= 36.0, "円形24個：板を縮めすぎない（%s×%s）" % [plate.width, plate.height])


# 3) 少ない個数（窓の中は5個まで、円形は板が重ならない8個まで）は今までの式のまま。
func _few_unchanged() -> void:
	for n in range(1, 6):
		var track := _applied("window_list", n)
		var step := minf(48.0, 220.0 / maxf(1.0, float(n - 1)))
		var same := true
		for i in n:
			var normal: Dictionary = track.items[i].looks.normal
			same = same and _near(normal.x, 420.0) and _near(normal.y, 820.0 + i * step)
		_check(same, "窓の中 n=%d：1列・間隔48のまま" % n)
	for n in range(1, 9):
		var track := _applied("ring", n)
		var same := true
		for i in n:
			var angle := deg_to_rad(-90.0 + i * 360.0 / n)
			var normal: Dictionary = track.items[i].looks.normal
			same = same and _near(normal.x, 960.0 + cos(angle) * 300.0) and _near(normal.y, 540.0 + sin(angle) * 300.0) \
				and float(track.items[i].plate.width) == 200.0 and float(track.items[i].plate.height) == 56.0
		_check(same, "円形 n=%d：半径300・板200×56のまま" % n)
	var many := _applied("window_list", 24)
	var columns := {}
	for item: Dictionary in many.items:
		columns[snappedf(float(item.looks.normal.x), 1.0)] = true
		_check(float(item.looks.normal.y) <= 1040.0 + 0.01, "窓の中24個：%s が窓の高さに収まる" % item.label)
	_check(columns.size() == 5, "窓の中24個：5列に分かれる（%d 列）" % columns.size())


# 4) 本編と同じ遊ぶ画面：24個の窓の中・円形で、先頭・4番目・最後の中心をクリックするとその値が決まる。
func _play_window_list() -> void:
	for name: String in ["window_list", "ring"]:
		for pick: int in [0, 3, 23]:
			var track := _applied(name, 24)
			var doc := {"id": "choice_test", "name": "試遊", "start": "shot", "nodes": [
				{"id": "shot", "kind": "shot", "title": "航路", "next": "done",
					"shot": {"duration": 6.0, "tracks": [track], "markers": []}},
				{"id": "done", "kind": "end", "text": "おわり"}]}
			var player := Player.new()
			root.add_child(player)
			player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			_check(player.begin(doc, {}, {}), "試遊を開く")
			player.set_process(false)
			player._process(3.0)
			var normal: Dictionary = track.items[pick].looks.normal
			var target := _screen_point(player, Vector2(float(normal.x), float(normal.y)))
			var press := InputEventMouseButton.new()
			press.button_index = MOUSE_BUTTON_LEFT
			press.pressed = true
			press.position = target
			press.global_position = target
			player._input(press)
			var decided: bool = player._choice != null and player._choice.is_decided()
			_check(decided and player.flow.context.get("choice_results", {}).get("route") == "v%02d" % pick,
				"%s 24個：%d番目の中心のクリックで v%02d が決まる（%s）" % [name, pick + 1, pick,
					str(player.flow.context.get("choice_results", {}).get("route", "なし"))])
			player.free()


func _screen_point(player: Control, stage: Vector2) -> Vector2:
	var canvas: Control = player._canvas
	return canvas.get_global_transform_with_canvas() * (canvas._stage_view() * stage)


func _near(a: float, b: float) -> bool:
	return absf(a - b) < 0.02


func _check(ok: bool, description: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG: " + description)
