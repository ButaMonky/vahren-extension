# 名前付きの目印を検査し、保存と通常再生への影響を確認する。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	var original := {"duration": 4.0, "tracks": [
		{"id": "view", "kind": "camera", "start": 0.0, "end": 4.0,
			"keys": {"x": [[0.0, 10.0], [4.0, 70.0]]}},
		{"id": "voice", "kind": "audio", "start": 0.25, "end": 3.0,
			"source": "voice.wav", "source_in": 0.5},
	]}
	_check(Cuts.validate(original).is_empty(), "目印のない既存の演出を開ける")
	var marked := original.duplicate(true)
	marked.markers = []
	_check(Cuts.validate(marked).is_empty(), "空の目印一覧を開ける")
	marked.markers = [
		{"name": "切り替え", "time": 0.0},
		{"name": "切り替え", "time": 1.75},
		{"name": "重なり", "time": 1.75},
		{"name": "最後", "time": 4.0},
	]
	_check(Cuts.validate(marked).is_empty(), "境界時刻・同名・同時刻の目印を保存できる")
	var reopened: Dictionary = JSON.parse_string(JSON.stringify(marked))
	_check(Cuts.validate(reopened).is_empty() and reopened.markers == marked.markers,
		"保存した名前・時刻・順序を読み直せる")
	var playback_matches := true
	for at: float in [0.0, 1.75, 4.0, 2.75, 0.25, 1.75]:
		playback_matches = playback_matches and Cuts.sample(original, at) == Cuts.sample(reopened, at)
	_check(playback_matches, "正方向・逆方向ともカメラと音声を同じように評価する")
	_invalid_markers(original)
	_nested_markers()
	print("演出の目印 OK=%d NG=%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)


func _invalid_markers(original: Dictionary) -> void:
	var shot := original.duplicate(true)
	for entry: Array in [
		[null, "null の一覧"], [{}, "配列以外の一覧"], [[null], "辞書以外の要素"],
		[[{"name": " \t\n", "time": 1}], "空白のみの名前"],
		[[{"name": 10, "time": 1}], "文字列以外の名前"],
		[[{"time": 1}], "名前の省略"],
		[[{"name": "目印"}], "時刻の省略"],
		[[{"name": "目印", "time": "1"}], "文字列の時刻"],
		[[{"name": "目印", "time": -0.01}], "開始前の時刻"],
		[[{"name": "目印", "time": 4.01}], "終了後の時刻"],
		[[{"name": "目印", "time": INF}], "無限大の時刻"],
		[[{"name": "目印", "time": NAN}], "非数の時刻"],
	]:
		shot.markers = entry[0]
		_check(Cuts.validate(shot).contains("目印"), entry[1] + "を目印のエラーとして報告する")


func _nested_markers() -> void:
	var child := {"duration": 1.0, "tracks": [], "markers": [{"name": "子の終端", "time": 1.0}]}
	var parent := {"duration": 4.0, "tracks": [
		{"id": "child", "kind": "composition", "start": 0.0, "end": 4.0, "shot": child},
	]}
	_check(Cuts.validate(parent).is_empty(), "入れ子でも子の終了時刻に目印を置ける")
	child.markers[0].time = 1.25
	_check(Cuts.validate(parent).contains("目印"), "入れ子の目印は子自身の長さを超えられない")


func _check(condition: bool, label: String) -> void:
	if condition:
		_passed += 1
	else:
		_failed += 1
		printerr("NG: ", label)
