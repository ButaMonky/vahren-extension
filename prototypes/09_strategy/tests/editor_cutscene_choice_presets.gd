# 演出エディターの選択画面（choice）段階D：右パネルのプリセット選択と「この形に並べ直す」。
# 選ぶだけでは並ばない／並べ直すと式どおり／1つ動かして元に戻す2回で元の配置／保存の検査が通る。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 6.0, "tracks": [], "markers": []})
	await process_frame
	board.add_track("choice")
	await process_frame
	var picker := board._fields.find_child("ChoicePreset", true, false) as OptionButton
	var arrange := board._fields.find_child("ChoiceArrange", true, false) as Button
	check(picker != null and picker.item_count == 8 and arrange != null, "プリセットの選択と並べ直しのボタンがある")
	var band: Dictionary = board.shot.tracks.back()
	# 項目を増やして3つにする
	while board.shot.tracks.back().items.size() < 3:
		(board._fields.find_child("ChoiceItemAdd", true, false) as Button).pressed.emit()
		await process_frame
	band = board.shot.tracks.back()
	check(band.items.size() == 3, "項目が3つ")
	var before_arrange: Dictionary = band.duplicate(true)
	# 選ぶだけでは並べ直さない
	picker = board._fields.find_child("ChoicePreset", true, false) as OptionButton
	var index := Choice_index("horizontal_row")
	picker.select(index)
	picker.item_selected.emit(index)
	await process_frame
	band = board.shot.tracks.back()
	check(band.properties.preset == "horizontal_row" and is_equal_approx(band.items[0].looks.normal.y, before_arrange.items[0].looks.normal.y), "選んだだけでは並べ直さない")
	# 並べ直す
	(board._fields.find_child("ChoiceArrange", true, false) as Button).pressed.emit()
	await process_frame
	band = board.shot.tracks.back()
	check(is_equal_approx(band.items[0].looks.normal.x, 600.0) and is_equal_approx(band.items[2].looks.normal.x, 1320.0)
		and is_equal_approx(band.items[1].looks.normal.y, 640.0), "横並びに並べ直された")
	check(Cuts.validate(board.shot).is_empty(), "検査が通る：%s" % Cuts.validate(board.shot))
	var arranged: Dictionary = band.duplicate(true)
	# 1つ動かす
	var spin := board._fields.find_child("ChoiceLookX", true, false) as SpinBox
	spin.value = 123.0
	await process_frame
	band = board.shot.tracks.back()
	check(is_equal_approx(band.items[board._choice_item].looks.normal.x, 123.0), "1つ動かせた")
	# 元に戻す2回（動かした分→並べ直し）
	board.undo_edit()
	await process_frame
	check(board.shot.tracks.back() == arranged, "1回戻すと並べ直した直後")
	board.undo_edit()
	await process_frame
	var back: Dictionary = board.shot.tracks.back()
	check(back.items == before_arrange.items and back.properties.title_x == before_arrange.properties.title_x
		and back.properties.get("detail") == before_arrange.properties.get("detail"), "もう1回戻すと元の配置")
	board.redo_edit()
	await process_frame
	check(board.shot.tracks.back() == arranged, "やり直せる")
	print("演出の選択画面のプリセットの編集　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


func Choice_index(name: String) -> int:
	return ["vertical_list", "horizontal_row", "grid", "character_select", "window_list", "yes_no", "cards", "ring"].find(name)


func check(ok: bool, description: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + description)
