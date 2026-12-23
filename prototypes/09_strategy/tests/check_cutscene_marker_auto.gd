# #1196：目印の「自動で進んでよい」の計算と検査。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Clock := preload("res://scripts/strategy/cutscene_clock.gd")
const Auto := preload("res://scripts/strategy/cutscene_marker_auto.gd")
const Playback := preload("res://scripts/strategy/cutscene_scene_playback.gd")
var _passed := 0
var _failed := 0


func _initialize() -> void:
	var plain := {"time": 2.0, "name": "止まる", "kind": "stop"}
	var auto := {"time": 2.0, "name": "自動", "kind": "stop", "auto": true}
	_check(not Auto.passes(plain, 10.0, -1.0), "auto の無い目印は10秒たっても進まない")
	_check(not Auto.passes(auto, 2.9, -1.0) and Auto.passes(auto, 3.0, -1.0), "auto は初め3秒。2.9秒は待ち3.0秒で進む")
	_check(not Auto.passes(auto, 4.9, 5.0) and Auto.passes(auto, 5.0, 5.0), "台詞5秒と目印3秒は長い方")
	_check(Auto.passes(plain, 2.0, 2.0) and not Auto.passes(auto, 2.5, 2.0), "台詞だけは従来、目印が長ければ目印")
	var choice := auto.duplicate()
	choice.choice = "pick"
	_check(not Auto.passes(choice, 100.0, 1.0), "選択画面は自動で通り過ぎない")
	_check(Auto.list_suffix(auto) == "　自動 3秒" and Auto.list_suffix(plain) == "", "一覧に添える文字")

	_check(_problem(auto) == "", "正しい設定は通る")
	var bad := auto.duplicate()
	bad.auto = 1
	_check("自動で進む" in _problem(bad), "auto の型違いは理由")
	for value: Variant in [-1.0, 60.1, "3", true]:
		bad = auto.duplicate()
		bad.auto_wait = value
		_check("0〜60秒" in _problem(bad), "auto_wait %s は理由" % value)
	for value: float in [0.0, 60.0]:
		bad = auto.duplicate()
		bad.auto_wait = value
		_check(_problem(bad) == "", "auto_wait %s は通る" % value)

	var generated := {"time": 2.0, "kind": "stop", "text": "a", "index": 0}
	_check(Clock.merge_stop(generated, auto).get("auto", false), "台詞とまとめても auto が残る")
	var other := Clock.merge_stop(plain, auto)
	_check(other.get("auto", false) and other.auto_wait == 3.0, "印どうしをまとめても auto が残る")

	var child := {"duration": 4.0, "tracks": [], "markers": [auto]}
	var parent := {"duration": 6.0, "tracks": [
		{"id": "scene", "kind": "composition", "start": 0.0, "end": 6.0, "shot": child}]}
	var found: Dictionary = Playback.new(parent).next_stop(0.0)
	_check(not found.is_empty() and not found.has("auto"), "子の目印の auto は使わない")
	parent.markers = [auto.duplicate()]
	found = Playback.new(parent).next_stop(0.0)
	_check(found.get("auto", false), "同じ時刻の親の目印の auto は残る")
	_check(Auto.has_auto(parent) and not Auto.has_auto({"markers": [plain]}), "オートのボタンを出す判定")

	print("目印の自動（計算）　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _problem(marker: Dictionary) -> String:
	return Cuts._marker_problem([marker], 4.0)


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("失敗: " + label)
