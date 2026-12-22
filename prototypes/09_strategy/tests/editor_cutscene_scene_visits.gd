# 上のメニュー「編集＞シーン操作」の参照シーンへ移動と、表示履歴（前のシーンに戻る／次のシーンに進む）を確かめる。
# 実機の動き：Root→1→3→2 と開き、戻る2回で1、進むで3。そこで別のシーンを開くと進む側は消える。
extends "res://tests/editor_issue_1641_main_menu.gd"

const BACK := "前のシーンに戻る(表示履歴)"
const NEXT := "次のシーンに進む(表示履歴)"
const REFER := "オブジェクトが参照しているシーンに移動"


func _sub(parent: PopupMenu, label: String) -> PopupMenu:
	return parent.get_node(parent.get_item_submenu(_index(parent, label))) as PopupMenu


func _scene(id: String) -> Dictionary:
	return {"id": id, "shot": {"scene_name": id, "duration": 4.0, "tracks": []}}


func _open(board: Control, id: String) -> void:
	for entry: Dictionary in board._navigation.document(board.shot).editor_scenes:
		if entry.id == id:
			board._navigation.switch_scene(board, entry)
	await _settle()


func _where(board: Control) -> Array:
	return board._navigation.current_path()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var child := {"duration": 2.0, "tracks": []}
	board.edit_shot({"duration": 8.0, "layer_order": "free",
		"tracks": [{"id": "comp", "kind": "composition", "layer": 1, "start": 0.0, "end": 2.0, "shot": child}],
		"editor_scenes": [_scene("s1"), _scene("s2"), _scene("s3"), _scene("s4")]})
	board.select_track(-1)
	await _settle()
	var bar := board.find_child("StoryMainMenu", true, false) as HBoxContainer
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var scenes := _sub(edit, "シーン操作")
	scenes.about_to_popup.emit()
	_check(scenes.is_item_disabled(_index(scenes, BACK)) and scenes.is_item_disabled(_index(scenes, NEXT)), "履歴が無いと押せない")
	_check(scenes.is_item_disabled(_index(scenes, REFER)), "シーンの物を選んでいないと押せない")
	board.select_track(0)
	await _settle()
	_choose(scenes, REFER)
	await _settle()
	_check(board.shot.duration == 2.0 and _where(board) == ["comp"], "シーンの物の中を開く")
	_choose(scenes, BACK)
	await _settle()
	_check(_where(board) == [], "戻るで Root")
	_choose(scenes, NEXT)
	await _settle()
	_check(_where(board) == ["comp"], "進むでシーンの物の中")
	board._navigation.back_to(board, 0)
	await _settle()
	await _open(board, "s1")
	await _open(board, "s3")
	await _open(board, "s2")
	_check(_where(board) == ["s2"], "s2 を開いた")
	_choose(scenes, BACK)
	await _settle()
	_check(_where(board) == ["s3"], "戻る1回で s3 %s" % [_where(board)])
	_choose(scenes, BACK)
	await _settle()
	_check(_where(board) == ["s1"], "戻る2回で s1 %s" % [_where(board)])
	_choose(scenes, NEXT)
	await _settle()
	_check(_where(board) == ["s3"], "進むで s3 %s" % [_where(board)])
	await _open(board, "s4")
	scenes.about_to_popup.emit()
	_check(scenes.is_item_disabled(_index(scenes, NEXT)), "別のシーンを開くと進む側が消える")
	for i in 2:
		_choose(scenes, BACK)
		await _settle()
	_check(_where(board) == ["s1"], "s4→s3→s1 %s" % [_where(board)])
	# 素材の取り込み中は切り替えられないので、履歴を消さずに何もしない。
	var count: int = board._navigation.visits.size()
	board._media_import_thread = Thread.new()
	_choose(scenes, BACK)
	await _settle()
	_check(_where(board) == ["s1"] and board._navigation.visits.size() == count, "取り込み中は履歴を変えない")
	board._media_import_thread = null
	# 履歴にあるシーンを消したら、飛ばしてその先へ戻る。
	var model: Dictionary = board._navigation.document(board.shot)
	await _open(board, "s2")
	await _open(board, "s3")
	await _open(board, "s4")
	model.editor_scenes = model.editor_scenes.filter(func(entry: Dictionary) -> bool: return entry.id != "s3")
	_choose(scenes, BACK)
	await _settle()
	_check(_where(board) == ["s2"], "消えた s3 を飛ばす %s" % [_where(board)])
	# 途中が消えて今と同じシーンが隣に来ても、「戻る」1回でその前へ戻る（s4→s2→s4 で s2 を消す）。
	await _open(board, "s4")
	await _open(board, "s2")
	await _open(board, "s4")
	model.editor_scenes = model.editor_scenes.filter(func(entry: Dictionary) -> bool: return entry.id != "s2")
	_choose(scenes, BACK)
	await _settle()
	_check(_where(board) != ["s4"], "同じシーンを開き直して空振りしない %s" % [_where(board)])
	board.end_edit_session()
	_check(board._navigation.visits == [[]] and board._navigation.visit_at == 0, "作品を閉じると履歴は空")
	print("シーン表示履歴 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
