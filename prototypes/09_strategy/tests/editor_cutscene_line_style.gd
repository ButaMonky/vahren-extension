# #1108：台詞1行だけメッセージ窓の見た目（色・画像・名前の表示）を変える。ほかの行・帯の窓は変わらない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func message(board) -> Dictionary:
	for t: Dictionary in board.shot.tracks:
		if t.kind == "message": return t
	return {}

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 10.0, "tracks": [{"id": "talk", "kind": "message", "start": 0.0, "end": 10.0,
		"properties": {"reveal_speed": 0.0}, "lines": [
			{"id": "a", "at": 0.0, "speaker": "幕番", "text": "ふつうの窓です。"},
			{"id": "b", "at": 4.0, "speaker": "声", "text": "この行だけ赤い窓。"}]}]})
	await process_frame
	board.select_track(0)
	await process_frame
	var track := message(board)
	board._message_line_dialog(track, 1)
	await process_frame
	var dialog := board.find_child("MessageLineDialog", true, false) as AcceptDialog
	var own := dialog.find_child("MessageLineOwnStyle", true, false) as CheckBox
	check(own != null and not own.button_pressed, "台詞の編集に「この台詞だけ窓の見た目を変える」がある（最初は切）")
	own.button_pressed = true
	(dialog.find_child("MessageLineStyle_color", true, false) as LineEdit).text = "#802020e0"
	(dialog.find_child("MessageLineStyle_show_name", true, false) as OptionButton).select(2)
	dialog.confirmed.emit()
	await process_frame
	var row: Dictionary = message(board).lines[1]
	check(row.get("style", {}) == {"color": "#802020e0", "show_name": false}, "変えた項目だけを行に保存：%s" % str(row.get("style")))
	check(not message(board).lines[0].has("style") and message(board).get("properties", {}).get("color", "") == "", "ほかの行と帯の窓は変えない")
	var first: Dictionary = Cuts.sample(board.shot, 1.0).captions[0]
	var second: Dictionary = Cuts.sample(board.shot, 5.0).captions[0]
	check(first.message.color == Cuts.Message.DEFAULTS.color and first.pose.speaker == "幕番", "1行目はふつうの窓と名前")
	check(second.message.color == "#802020e0" and second.pose.speaker == "", "2行目だけ赤い窓・名前を隠す")
	var list := board.find_child("MessageLineList", true, false) as ItemList
	check(list != null and list.get_item_text(1).contains("◇窓") and not list.get_item_text(0).contains("◇窓"), "一覧で行ごとの窓に印")
	check(board.undo_edit() and not message(board).lines[1].has("style"), "取り消し1回で戻る")
	var bad := board.shot.duplicate(true)
	bad.tracks[0].lines[0].style = {"color": "赤"}
	check(not Cuts.validate(bad).is_empty(), "読めない色は検査で止める")
	bad.tracks[0].lines[0].style = {"width": 300.0}
	check(not Cuts.validate(bad).is_empty(), "大きさなど行ごとに変えない項目は止める")
	board.free()
	print("台詞ごとの窓の見た目　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
