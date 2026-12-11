# 台詞1行だけ窓の見た目（色・名前の表示）を変える。窓は別の物なので、時間で分けた窓の色を替える（旧 #1108 の text 版）。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func box(board, id: String) -> Dictionary:
	for t: Dictionary in board.shot.tracks:
		if t.id == id: return t
	return {}

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 10.0, "tracks": [
		{"id": "w1", "layer": 1, "kind": "message_window", "start": 0.0, "end": 4.0, "properties": {}},
		{"id": "w2", "layer": 1, "kind": "message_window", "start": 4.0, "end": 10.0, "properties": {}},
		{"id": "a", "layer": 2, "kind": "text", "start": 0.0, "end": 4.0, "speaker": "幕番",
			"properties": {"text": "ふつうの窓です。<p>", "align": "left", "reveal_speed": 0.0}},
		{"id": "b", "layer": 2, "kind": "text", "start": 4.0, "end": 10.0, "speaker": "声",
			"properties": {"text": "この行だけ赤い窓。<p>", "align": "left", "reveal_speed": 0.0}}]})
	await process_frame
	board.select_track(1)
	await process_frame
	var window := box(board, "w2")
	var field := board.find_child("WindowColor", true, false)
	check(field != null, "窓の設定に色の欄がある")
	board._edit_window_value("#802020e0", window, "color")
	check(box(board, "w2").properties.get("color") == "#802020e0", "変えた項目だけを窓に保存")
	check(not box(board, "w1").properties.has("color") and not box(board, "a").has("style"), "ほかの窓と台詞は変えない")
	var first := Cuts.sample(board.shot, 1.0)
	var second := Cuts.sample(board.shot, 5.0)
	check(first.message_windows[0].pose.color == Color.html(Cuts.CHANNELS.message_window.color) and first.texts[0].speaker == "幕番", "1行目はふつうの窓と名前")
	check(second.message_windows[0].pose.color == Color.html("#802020e0") and second.texts[0].speaker == "声", "2行目だけ赤い窓")
	var hidden := board.shot.duplicate(true)
	hidden.tracks[3].erase("speaker")
	check(Cuts.sample(hidden, 5.0).texts[0].speaker == "", "名前を空にすると名前を出さない")
	check(board.undo_edit() and not box(board, "w2").properties.has("color"), "取り消し1回で戻る")
	var bad := board.shot.duplicate(true)
	bad.tracks[0].properties.color = "赤"
	check(not Cuts.validate(bad).is_empty(), "読めない色は検査で止める")
	bad = board.shot.duplicate(true)
	bad.tracks[0].properties.speed = 1.0
	check(not Cuts.validate(bad).is_empty(), "窓にない項目は止める")
	board.free()
	print("台詞ごとの窓の見た目　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
