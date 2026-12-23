extends SceneTree
# 「台詞をまとめて入力」の窓が初回から画面に収まることと、静止PNGの表情の案内を確かめる。

const Board := preload("res://scripts/strategy/cutscene_editor.gd")

var passed := 0
var failed := 0


func _init() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _settle() -> void:
	for _i in 6:
		await process_frame


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var words := {"id": "words", "kind": "text", "layer": 1, "start": 0.0, "end": 2.0, "properties": {"text": "灯り"}}
	var still := {"id": "still", "kind": "portrait", "layer": 2, "start": 0.0, "end": 2.0,
		"source": "res://data/strategy/assets/harbor_lantern_keeper.png", "properties": {}}
	board.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": [words, still]})
	await _settle()
	board.select_track(0)
	await _settle()
	check(board.find_child("TextStillPngExpressionHint", true, false) != null, "静止PNGがあると案内が出る")
	var button := board.find_child("TextLinesPaste", true, false) as Button
	check(button != null, "まとめて入力のボタン")
	button.pressed.emit()
	await _settle()
	var dialog := board.find_child("TextPasteDialog", true, false) as AcceptDialog
	var height := dialog.size.y
	check(dialog.visible and height < 900 and dialog.position.y >= 0 and dialog.position.y + height <= 1080,
		"初回から画面に収まる 高さ%d 位置%d" % [height, dialog.position.y])
	dialog.queue_free()
	board.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": [words.duplicate(true)]})
	await _settle()
	board.select_track(0)
	await _settle()
	check(board.find_child("TextStillPngExpressionHint", true, false) == null, "立ち絵が無いと案内は出ない")
	var rig := still.duplicate(true)
	rig.source = "res://library/共通/motions/workshop_spearman/motion.json"
	board.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": [words.duplicate(true), rig]})
	await _settle()
	board.select_track(0)
	await _settle()
	check(board.find_child("TextStillPngExpressionHint", true, false) == null, "動き素材の立ち絵だけなら案内は出ない")
	board.free()
	print("batch dialog: ", passed, " passed, ", failed, " failed")
	quit(int(failed > 0))
