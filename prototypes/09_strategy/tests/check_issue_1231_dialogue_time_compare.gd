# #1231：20行会話の受入試験で、保存前後の比較が時刻の丸め誤差だけを許し、
# 意図した時刻・行順・ID・台詞・配役・声・待ちの変更は見逃さないことを確かめる。
extends SceneTree

const Author := preload("res://tests/acceptance/editor_twenty_line_dialogue_author.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	var before := _stage()
	_check(Author.stage_difference(before, _stage()).is_empty(), "同じ内容は一致する")
	var rounded := _stage()
	# 2.72 の隣の内部表現（約 4.44e-16 秒ずれ）は、保存し直しで起こる丸めとして同じとみなす。
	rounded[1].start = 2.7200000000000006
	rounded[1].end = 3.9999999999999996
	_check(rounded[1].start != before[1].start
		and Author.stage_difference(before, rounded).is_empty(), "時刻の隣接する内部表現だけの差は一致とみなす")
	var integer := _stage()
	integer[1].properties.x = 190
	_check(Author.stage_difference(before, integer).is_empty(), "保存で整数が小数に変わっても一致とみなす")
	_reject("start", 2.72 + 1.0 / 30.0, "1フレームの時刻変更")
	_reject("end", 4.0 - 1.0 / 60.0, "終わりの短い時刻変更")
	_reject("start", "2.72", "時刻の文字列化")
	_reject("start", NAN, "非有限の時刻")
	_reject("end", INF, "無限の時刻")
	_reject("id", "text_9", "IDの変更")
	_reject("speaker", "トキ", "話者の変更")
	_reject("voice", "/trial/author-input/09.wav", "声の変更")
	var missing := _stage()
	missing[1].erase("start")
	_check(not Author.stage_difference(before, missing).is_empty(), "時刻の欠落は不一致")
	var wait := _stage()
	wait[1].properties.text = "灯台の鐘が鳴らない。"
	_check(not Author.stage_difference(before, wait).is_empty(), "クリック待ちの削除は不一致")
	var body := _stage()
	body[1].properties.text = "灯台の鐘が鳴った。<p>"
	_check(not Author.stage_difference(before, body).is_empty(), "台詞の変更は不一致")
	var cast := _stage()
	cast[1].expressions = {"portrait_1": "安心"}
	_check(not Author.stage_difference(before, cast).is_empty(), "表情の配役の変更は不一致")
	var place := _stage()
	place[1].properties.x = 190.0000000000001
	_check(not Author.stage_difference(before, place).is_empty(), "時刻以外の数は許容差なしで比べる")
	var swapped := _stage()
	var first: Dictionary = swapped[1]
	swapped[1] = swapped[2]
	swapped[2] = first
	_check(not Author.stage_difference(before, swapped).is_empty(), "行順の入れ替えは不一致")
	var dropped := _stage()
	dropped.remove_at(2)
	_check(not Author.stage_difference(before, dropped).is_empty(), "行の欠落は不一致")
	print("20行会話の保存前後の比較　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 窓1枚と台詞2行の写し（受入試験の _stage_tracks と同じ形）。
func _stage() -> Array:
	return [
		{"id": "message_window_1", "kind": "message_window", "start": 0.0, "end": 10.0, "properties": {}, "keys": {}},
		{"id": "text_4", "kind": "text", "layer": 5, "start": 2.72, "end": 4.0, "source": "",
			"properties": {"x": 190.0, "y": 868.0, "text": "灯台の鐘が鳴らない。<p>"}, "keys": {},
			"speaker": "ミオ", "voice": "/trial/author-input/04.wav", "expressions": {"portrait_1": "警戒"}},
		{"id": "text_5", "kind": "text", "layer": 5, "start": 4.0, "end": 5.5, "source": "",
			"properties": {"x": 190.0, "y": 868.0, "text": "霧が下りる前に。<p>"}, "keys": {},
			"speaker": "トキ", "voice": "/trial/author-input/05.wav", "expressions": {"portrait_2": "困惑"}},
	]


# 台詞1行の欄を変えた写しが、不一致になることを確かめる。
func _reject(field: String, value: Variant, label: String) -> void:
	var changed := _stage()
	changed[1][field] = value
	_check(not Author.stage_difference(_stage(), changed).is_empty(), label + "は不一致")


func _check(condition: bool, label: String) -> bool:
	if condition:
		_passed += 1
		print("OK " + label)
	else:
		_failed += 1
		print("NG " + label)
	return condition
