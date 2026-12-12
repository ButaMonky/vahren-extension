# #1257：本文が空・仮の本文のままのテキストの物を、作品の検査で「注意」として示し、その帯へ移れるようにする。
# 保存・配布は止めず、本文を入れたら注意が消える。見本の作品のテキストは注意にならない。
extends SceneTree

const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")
const WORKSHOP := "res://data/strategy/city_workshop.json"
const SAMPLES := "res://data/strategy"
const EVENT := "river_story"
const NODE := "opening"

var _passed := 0
var _failed := 0


func _initialize() -> void:
	var data: Dictionary = Loader.load_json(WORKSHOP)
	_check(_text_rows(Inspector.inspect(data)).is_empty(), "本文のある見本のテキストは注意にしない")
	# 制作画面の［＋テキスト］と同じ形：1秒から2秒の帯、本文は仮の「テキスト」。
	var shot: Dictionary = _shot(data)
	shot.tracks.append({"id": "text_new", "kind": "text", "start": 1.0, "end": 3.0, "source": "",
		"properties": {"text": "テキスト"}, "keys": {}})
	var index: int = shot.tracks.size() - 1
	var rows := _text_rows(Inspector.inspect(data))
	_check(rows.size() == 1 and "仮の「テキスト」のまま" in String(rows[0].message), "仮の本文のままの帯を1件示す")
	_check(rows.size() == 1 and Inspector.severity_of(rows[0]) == "warning" and rows[0].route == "event"
		and rows[0].id == EVENT and rows[0].node == NODE and rows[0].track == index and rows[0].track_id == "text_new"
		and is_equal_approx(float(rows[0].time), 1.0), "注意として、帯と置いた秒数へ移れる行にする")
	_check(Inspector.export_problem(data).is_empty(), "注意だけなので配布の書き出しは止めない")

	# 本文を消した帯・間（<w>）とクリック待ち（<p>）と空白だけの帯も「未入力」。
	for body: String in ["", "　 ", "<w0.5><p>"]:
		shot.tracks[index].properties.text = body
		rows = _text_rows(Inspector.inspect(data))
		_check(rows.size() == 1 and "本文が未入力" in String(rows[0].message), "本文が「%s」の帯を未入力として示す" % body.c_escape())

	# 保存と再読込を通り、本文は空のまま残る（勝手に書き換えない）。注意も同じく出る。
	var path := "user://issue-1257-%d.json" % Time.get_ticks_usec()
	var doc := Document.new()
	doc.data = data
	_check(doc.save(path) == OK, "本文が空の帯があっても保存できる：" + doc.problem)
	var reopened := Document.new()
	_check(reopened.open(path) == OK, "厳格な再読込も通る：" + reopened.problem)
	var kept: Dictionary = _shot(reopened.data).tracks[index]
	_check(kept.id == "text_new" and kept.properties.text == "<w0.5><p>", "空の本文を保存後もそのまま保つ")
	rows = _text_rows(Inspector.inspect(reopened.data))
	_check(rows.size() == 1 and rows[0].track_id == "text_new", "再読込した作品でも同じ帯を示す")

	# 本文を入れると注意が消える。
	_shot(reopened.data).tracks[index].properties.text = "門が開いた"
	_check(_text_rows(Inspector.inspect(reopened.data)).is_empty(), "本文を入れると注意が消える")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	# 同梱の見本はどれも、この注意を出さない。
	var clean := true
	for file: String in DirAccess.get_files_at(SAMPLES):
		var sample: Variant = Loader.load_json(SAMPLES.path_join(file)) if file.ends_with(".json") else null
		if sample is Dictionary and sample.has("events"):
			clean = clean and _text_rows(Inspector.inspect(sample)).is_empty()
	_check(clean, "同梱の見本は本文の注意が0件")
	print("本文がないテキストの注意（#1257）　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _shot(data: Dictionary) -> Dictionary:
	for event: Dictionary in data.events:
		if event.id == EVENT:
			for node: Dictionary in event.nodes:
				if node.id == NODE:
					return node.shot
	return {}


func _text_rows(found: Array[Dictionary]) -> Array[Dictionary]:
	var rows: Array[Dictionary] = []
	for issue: Dictionary in found:
		var message := String(issue.get("message", ""))
		if "本文が未入力" in message or "仮の「テキスト」のまま" in message:
			rows.append(issue)
	return rows


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("失敗：", label)
	return ok
