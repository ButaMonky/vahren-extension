extends "res://tests/editor_issue_1645_multi_split.gd"

const ADD := "オブジェクトの中間点を追加"
const REMOVE := "オブジェクトの中間点を削除"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _settle()
	var bar := board.find_child("StoryMainMenu", true, false)
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	var all := _sub(edit, "オブジェクト複数選択")
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	for focus: int in [0, 1, -1]:
		board.edit_shot(_scene(false))
		board.seek(22.0 / 60.0)
		board.select_track(focus)
		await _settle()
		if focus == -1:
			_ctrl_click(board._timeline, 1, 12)
			_ctrl_click(board._timeline, 4, 27)
		else:
			_choose(all, "全てのオブジェクトを選択")
		await _settle()
		var before := board.shot.duplicate(true)
		var history: int = board.get_edit_history().position
		_check(not _disabled(edit, ADD) and _disabled(edit, REMOVE), "追加のみ有効")
		_choose(edit, ADD)
		await _settle()
		var after := board.shot.duplicate(true)
		for i in 4:
			var item: Dictionary = after.tracks[i]
			if i == 1 or (focus == -1 and i == 2):
				_check(item == before.tracks[i], "対象外を維持")
			else:
				var points: Array = item.get("midpoints", [])
				_check(points.size() == 1 and is_equal_approx(item.start + points[0], 22.0 / 60), "各帯の22コマ目")
		_check(board.selected == focus and board.get_edit_history().position == history + 1, "焦点維持と履歴")
		_check(_disabled(edit, ADD) and not _disabled(edit, REMOVE), "削除のみ有効")
		if path and focus == 0:
			board.seek(28.0 / 60.0)
			await _settle()
			root.get_texture().get_image().save_png(path)
			board.seek(22.0 / 60.0)
		_choose(edit, REMOVE)
		await _settle()
		_check(board.shot == before, "再選択せず一括削除")
		_check(board.undo_edit() and board.shot == after, "削除取消")
		_check(board.undo_edit() and board.shot == before, "追加取消")
		_check(board.redo_edit() and board.shot == after, "追加やり直し")
	var mixed := _scene(false)
	mixed.tracks[0].midpoints = [22.0 / 60.0]
	mixed.tracks[2].midpoints = [11.0 / 60.0]
	board.edit_shot(mixed)
	board.select_track(0)
	board.seek(22.0 / 60.0)
	_choose(all, "全てのオブジェクトを選択")
	await _settle()
	_check(not _disabled(edit, ADD) and not _disabled(edit, REMOVE), "中間点の有無が混在")
	_choose(edit, ADD)
	_check(board.shot.tracks[0].midpoints.size() == 1 and board.shot.tracks[2].midpoints.size() == 2, "同じコマには重ねない")
	_choose(edit, REMOVE)
	_check(board.shot.tracks[2].get("midpoints", []) == [11.0 / 60.0], "隣のコマを保持")
	var edge := _scene(false)
	edge.tracks[0].start = 22.0 / 60.0 - 0.0000005
	board.edit_shot(edge)
	board.select_track(0)
	board.seek(22.0 / 60.0)
	await _settle()
	_check(_disabled(edit, ADD), "開始点と区別できない位置には追加しない")
	board.free()
	print("複数中間点 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
