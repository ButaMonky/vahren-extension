# 入力は0起点。下端と目盛りの表示番号だけが1起点。
extends "cutscene_time_dialog.gd"

var _frame := 0
var _target_before_zero := false
var _player: Control
var _player_shot: Dictionary


static func open(editor: Control, player: Control = null, origin_panel: Control = null) -> void:
	if editor.shot.is_empty() or _player_source_closed(editor, player):
		return
	editor.pause()
	var dialog := new()
	dialog.name = &"StorySeekDialog"
	dialog.title = "指定時間に移動"
	dialog.board = editor
	dialog._player = player
	if player:
		dialog._player_shot = editor.shot
		editor._panel_layout.player_closed.connect(dialog._close_with_player)
	var owner_panel: Control = player if player else (origin_panel if origin_panel else editor._timeline)
	owner_panel.get_window().add_child(dialog)
	dialog._frame = editor._timeline.frame_range._frame(editor._timeline, player.scrub.value if player else editor.time)
	dialog._show_time(dialog._frame / editor.MARKER_FPS, dialog._update_target, dialog._submit, Vector2i(407, 105))


# パネルの明示的な閉鎖だけを対象にする。他の枠の並べ直しによる一時的な非表示は通す。
static func _player_source_closed(editor: Control, player: Control) -> bool:
	return is_instance_valid(player) and editor._panel_layout._closed.has("player")


func _close_with_player(source: Control) -> void:
	if visible and is_same(source, _player):
		_dismiss()


func _update_target(text: String, by_frame: bool) -> void:
	var value := text.strip_edges()
	var valid := value.is_valid_float()
	var count: float = value.to_float() * (1.0 if by_frame else board.MARKER_FPS)
	ok.disabled = not valid or not is_finite(count) or absf(count) > 2147483647
	if not ok.disabled:
		# 整数化で0になっても、負の入力は先頭の指定と区別する。
		_target_before_zero = count < 0.0
		# 実機は秒指定の端数を切り捨て、負の整数秒でも微小な補正後に整数化する。
		_frame = int(count if by_frame else count + 0.000001)
	if by_frame:
		seconds.text = "" if ok.disabled else String.num(_frame / board.MARKER_FPS, 6).trim_suffix(".0")
	else:
		frames.text = "" if ok.disabled else str(_frame)


func _submit() -> void:
	if not visible or ok.disabled:
		return
	# 親で同名・同内容の別シーンに切り替えても、再生側の古い指定を渡さない。
	if _target_before_zero or _player_source_closed(board, _player) or (_player and not is_same(_player_shot, board.shot)):
		_dismiss()
		return
	var line: Control = board._timeline
	var target: int = line.frame_range._frame(line, _frame / board.MARKER_FPS)
	if _player:
		_player.seek_frame(target / board.MARKER_FPS)
		_dismiss()
		return
	board.seek_display(target / board.MARKER_FPS, true)
	line.reveal_time(board.time)
	line.queue_redraw()
	_dismiss()
