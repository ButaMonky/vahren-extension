# #1198：描画と同じ書体・行幅で折り返した台詞が、画面や重なる窓の枠に収まらないとき、作品の検査で「注意」を出す。
# 収まる長文には出さない。短くする・行幅を変える・窓を広げると消える。保存した本文は削らない。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Timing := preload("res://scripts/strategy/cutscene_timeline_diagnostics.gd")
const Loader := preload("res://scripts/data_loader.gd")
const WORKSHOP := "res://data/strategy/city_workshop.json"
const EVENT := "river_story"
const NODE := "opening"
const EIGHT := "一行目\n二行目\n三行目\n四行目\n五行目\n六行目\n七行目\n末尾は甲"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	var data: Dictionary = Loader.load_json(WORKSHOP)
	var shot: Dictionary = _shot(data)
	var caption: Dictionary = {}
	var index := -1
	for i in shot.tracks.size():
		if shot.tracks[i].kind == "text":
			caption = shot.tracks[i]
			index = i
	_check(_fit_rows(Inspector.inspect(data)).is_empty(), "見本の1行の台詞には注意を出さない")

	# 1. 既定の位置（下寄り）に8行の台詞：画面の下に出る行を示し、その帯へ移れる。
	caption.properties.erase("y")
	caption.properties.text = EIGHT
	var rows := _fit_rows(Inspector.inspect(data))
	_check(rows.size() == 1 and "画面に収まらず" in String(rows[0].message) and "8行" in String(rows[0].message)
		and "8行目" in String(rows[0].message), "8行の台詞が画面の下で見切れることを示す")
	_check(rows.size() == 1 and Inspector.severity_of(rows[0]) == "warning" and rows[0].route == "event"
		and rows[0].id == EVENT and rows[0].node == NODE and rows[0].track == index and rows[0].track_id == caption.id,
		"注意として、その台詞の帯を開ける行にする")
	_check(Inspector.export_problem(data).is_empty(), "注意だけなので配布の書き出しは止めない")

	# 2. 改行のない長文も、実際の行幅で折り返した結果で数える（行幅0の1行は画面の左右に出る）。
	var long := "あ".repeat(840) + "末尾は甲"
	caption.properties.text = long
	rows = _fit_rows(Inspector.inspect(data))
	_check(rows.size() == 1 and "画面に収まらず" in String(rows[0].message), "改行のない長文の1行が左右で見切れることを示す")
	caption.properties.line_width = 1500.0
	rows = _fit_rows(Inspector.inspect(data))
	_check(rows.size() == 1 and "画面に収まらず" in String(rows[0].message) and not "（1行）" in String(rows[0].message),
		"行幅で折り返しても、下に出る行を示す")
	caption.properties.erase("line_width")

	# 3. 短くすると注意が消える（2行は既定の位置で収まる）。
	caption.properties.text = "一行目\n末尾は甲"
	_check(_fit_rows(Inspector.inspect(data)).is_empty(), "収まる長さにすると注意が消える")

	# 4. 台詞をまとめて入力したときの見た目（窓と左揃えの台詞）。3行は窓に収まり、4行は窓の下からはみ出す。
	var window: Dictionary = {"id": "window", "kind": "message_window", "start": 0.0, "end": shot.duration, "source": "",
		"properties": Message.WINDOW_DEFAULTS.duplicate(), "keys": {}}
	shot.tracks.insert(index, window)
	index += 1
	var line := Message.LINE_DEFAULTS.duplicate()
	line.erase("reveal_speed")
	caption.properties.merge(line, true)
	caption.properties.text = "一行目\n二行目\n末尾は甲"
	_check(_fit_rows(Inspector.inspect(data)).is_empty(), "窓に収まる3行には注意を出さない")
	caption.properties.text = "一行目\n二行目\n三行目\n末尾は甲"
	rows = _fit_rows(Inspector.inspect(data))
	_check(rows.size() == 1 and "窓「window」の枠に収まらず" in String(rows[0].message) and "4行目" in String(rows[0].message)
		and rows[0].track == index, "窓の枠からはみ出す4行目を示す")

	# 5. 既存の窓の設定で広げると注意が消える。保存・再読込しても本文はそのまま。
	window.properties.y = 560.0
	window.properties.height = 500.0
	_check(_fit_rows(Inspector.inspect(data)).is_empty(), "窓を上へ広げると注意が消える")
	window.properties.y = 768.0
	window.properties.height = 240.0
	_check(_fit_rows(Inspector.inspect(data)).size() == 1, "窓を戻すと注意が戻る")
	var path := "user://issue-1198-%d.json" % Time.get_ticks_usec()
	var doc := Document.new()
	doc.data = data
	_check(doc.save(path) == OK, "見切れる台詞があっても保存できる：" + doc.problem)
	var reopened := Document.new()
	_check(reopened.open(path) == OK, "厳格な再読込も通る：" + reopened.problem)
	var kept: Dictionary = _shot(reopened.data).tracks[index]
	_check(kept.properties.text == "一行目\n二行目\n三行目\n末尾は甲", "保存した本文を削らない")
	_check(_fit_rows(Inspector.inspect(reopened.data)).size() == 1, "再読込した作品でも同じ注意を出す")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	# 移動キーの終点で見切れる本文にも、同じ注意を出す。
	caption.properties = {"text": "警報。左の扉から避難してください。", "x": 280.0,
		"y": 400.0, "align": "left", "text_size": 60.0}
	caption.keys = {"x": [[0.0, 280.0], [1.25, 1870.0]]}
	var fit_time := float(caption.start) + 1.25
	var keyed_rows := _fit_rows(Inspector.inspect(data))
	_check(keyed_rows.size() == 1 and is_equal_approx(float(keyed_rows[0].time), fit_time)
		and keyed_rows[0].track == index and keyed_rows[0].track_id == caption.id
		and Inspector.severity_of(keyed_rows[0]) == "warning" and Inspector.export_problem(data).is_empty(),
		"右へ動くテキスト：帯の開始時ではなく、見切れるキーまで案内")
	caption.keys = {"y": [[0.0, 400.0], [0.75, 1120.0]]}
	keyed_rows = _fit_rows(Inspector.inspect(data))
	_check(keyed_rows.size() == 1 and is_equal_approx(float(keyed_rows[0].time), float(caption.start) + 0.75),
		"縦位置のキーで画面外へ進む例にも注意を出す")
	caption.keys = {"x": [[0.0, 280.0], [1.25, 480.0]], "y": [[0.0, 400.0], [1.25, 500.0]]}
	_check(_fit_rows(Inspector.inspect(data)).is_empty(), "表示範囲の中で動く本文には注意を出さない")
	caption.keys = {"x": [[0.0, 280.0], [1.25, 1870.0]]}
	caption.properties.opacity = 0.0
	_check(_fit_rows(Inspector.inspect(data)).is_empty(), "透明な対象に新しい位置キーの注意を出さない")
	caption.properties.erase("opacity")
	caption.keys = {"x": [[0.0, 1870.0], [1.25, 1860.0]]}
	keyed_rows = _fit_rows(Inspector.inspect(data))
	_check(keyed_rows.size() == 1 and is_equal_approx(float(keyed_rows[0].time), float(caption.start)),
		"最初から見切れるテキストの既存注意は1件、時刻も開始のまま")

	# 端の候補だけを測る。小さく往復する数百キーで注意も作品変更も増やさない。
	var stress_shot := {"duration": 10.0, "layer_order": "free", "tracks": []}
	var copies: Array[Dictionary] = []
	for track_index in 12:
		var moving := caption.duplicate(true)
		moving.id = "moving_%d" % track_index
		moving.start = 0.0
		moving.end = 9.0
		moving.layer = track_index + 1
		var xs: Array = []
		for n in 400:
			xs.append([float(n) / 60.0, 280.0 + float(n % 31)])
		moving.keys = {"x": xs}
		copies.append(moving)
	stress_shot.tracks = copies
	var snapshot := stress_shot.duplicate(true)
	var start_usec := Time.get_ticks_usec()
	var found := Timing.inspect(stress_shot,{})
	var elapsed := Time.get_ticks_usec() - start_usec
	_check(Cuts.validate(stress_shot).is_empty() and found.is_empty() and stress_shot == snapshot,
		"通常範囲内・400キー×12帯・作品状態不変")
	print("FIT1198_MANY_USEC ", elapsed)

	print("枠に収まらない台詞の注意（#1198）　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _shot(data: Dictionary) -> Dictionary:
	for event: Dictionary in data.events:
		if event.id == EVENT:
			for node: Dictionary in event.nodes:
				if node.id == NODE:
					return node.shot
	return {}


func _fit_rows(found: Array[Dictionary]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for issue: Dictionary in found:
		var message := String(issue.get("message", ""))
		if "画面に収まらず" in message or "の枠に収まらず" in message:
			rows.append(issue)
	return rows


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("失敗：", label)
	return ok
