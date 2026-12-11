# 選択画面の帯（choice）段階A：保存形・検査・サンプリングを確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Choice := preload("res://scripts/strategy/cutscene_choice.gd")

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_valid_cases()
	_invalid_cases()
	_sampling()
	print("選択画面の帯の検査　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng > 0))


func _item(id: String, extra := {}) -> Dictionary:
	var item := Choice.default_item(0, 2, id, id + "ラベル")
	item.merge(extra, true)
	return item


func _band(id := "c1", start := 2.0, end := 2.5, items: Variant = null, props := {}) -> Dictionary:
	var list: Array = items if items != null else [_item("north"), _item("south")]
	return {"id": id, "kind": "choice", "layer": 1, "start": start, "end": end,
		"properties": props, "keys": {}, "items": list}


func _shot(tracks: Array) -> Dictionary:
	return {"duration": 6.0, "tracks": tracks, "markers": [{"name": "北ルート", "time": 3.0, "kind": "label"}]}


func _valid_cases() -> void:
	_check(Cuts.validate(_shot([_band()])).is_empty(), "正しい例が通る：%s" % Cuts.validate(_shot([_band()])))
	var full := _band("c1", 2.0, 2.5, null, Choice.default_properties())
	full.items[0].goto = "北ルート"
	full.keys = {"opacity": [[0.0, 0.0, "out"], [0.5, 1.0, "linear"]], "x": [[0.0, 0.0], [0.5, 10.0]]}
	_check(Cuts.validate(_shot([full])).is_empty(), "全項目・目印・キーつきも通る：%s" % Cuts.validate(_shot([full])))
	_check(Cuts.validate(_shot([_band("a", 0.0, 1.0), _band("b", 1.0, 2.0)])).is_empty(), "接する2本は重ならない")
	var round_trip: Variant = JSON.parse_string(JSON.stringify(_shot([full])))
	_check(Cuts.validate(round_trip).is_empty(), "保存して読み直しても通る")
	var many: Array = []
	for i in 24:
		many.append(_item("i%d" % i))
	_check(Cuts.validate(_shot([_band("c1", 2.0, 2.5, many)])).is_empty(), "24個まで通る")


func _fails(shot: Dictionary, label: String, needle := "") -> void:
	var problem := Cuts.validate(shot)
	_check(not problem.is_empty() and (needle.is_empty() or problem.contains(needle)), "%s（%s）" % [label, problem])


func _invalid_cases() -> void:
	var goto := _band()
	goto.items[0].goto = "無い目印"
	_fails(_shot([goto]), "目印が無いと失敗", "「c1」の項目「north」")
	var dup := _band("c1", 2.0, 2.5, [_item("a", {"value": "x"}), _item("b", {"value": "x"})])
	_fails(_shot([dup]), "value 重複で失敗", "重複")
	var same_id := _band("c1", 2.0, 2.5, [_item("a"), _item("a", {"value": "z"})])
	_fails(_shot([same_id]), "id 重複で失敗")
	_fails(_shot([_band("c1", 2.0, 2.5, [_item("a", {"value": ""})])]), "value 空で失敗")
	_fails(_shot([_band("c1", 2.0, 2.5, [])]), "0個で失敗")
	var many: Array = []
	for i in 25:
		many.append(_item("i%d" % i))
	_fails(_shot([_band("c1", 2.0, 2.5, many)]), "25個で失敗")
	_fails(_shot([_band("a", 0.0, 1.0), _band("b", 0.5, 1.5)]), "重なりで失敗")
	var ease := _band()
	ease.items[0].looks.hover.easing = "bounce"
	_fails(_shot([ease]), "補間名の誤りで失敗", "補間")
	var scale := _band()
	scale.items[0].looks.normal.scale = 9.0
	_fails(_shot([scale]), "大きさの範囲外で失敗")
	var color := _band()
	color.items[0].looks.normal.color = "#fff"
	_fails(_shot([color]), "色の形式の誤りで失敗")
	var index := _band("c1", 2.0, 2.5, null, {"default_index": 2})
	_fails(_shot([index]), "index が範囲外で失敗")
	_fails(_shot([_band("c1", 2.0, 2.0 + 1.0 / 120.0)]), "1/60秒未満で失敗")
	var key := _band()
	key.keys = {"title_size": [[0.0, 10.0]]}
	_fails(_shot([key]), "キーを打てない項目で失敗")
	var duration := _band()
	duration.items[0].looks.selected.duration = 6.0
	_fails(_shot([duration]), "時間の範囲外で失敗")


func _sampling() -> void:
	var shot := _shot([_band("c1", 2.0, 2.5, null, {"title": "どちらへ？"})])
	_check(Cuts.sample(shot, 1.0).choices.is_empty(), "帯の前は出ない")
	var frames: Array = Cuts.sample(shot, 2.2).choices
	_check(frames.size() == 1 and frames[0].pose.title == "どちらへ？" and frames[0].track.items.size() == 2, "帯の間は出る")


func _check(ok: bool, label: String) -> void:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + label)
