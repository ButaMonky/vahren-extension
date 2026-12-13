# 同じパネルのままシーンを切り替える。作品は共有し、選択と履歴は親ごとに退避する。
extends RefCounted

var parents: Array[Dictionary] = []


func document(current: Dictionary) -> Dictionary:
	return current if parents.is_empty() else parents.front().model


func _ready_to_switch(board: Control) -> bool:
	if board._media_import_thread != null:
		board._show_track_status("素材の取り込みが終わってからシーンを切り替えてください。")
		return false
	board._finish_current_gesture()
	board.pause()
	return true


func enter(board: Control, track: Dictionary) -> void:
	if track.get("locked", false) or not track.get("shot") is Dictionary or not _ready_to_switch(board):
		return
	var line: Control = board._timeline
	parents.append({
		"model":board.shot, "id":track.id, "title":board._scene_title(), "fallback":board._default_scene_title,
		"view":board._edit_view(), "history":board._history, "position":board._history_position,
		"last":board._last_model, "positions":board._child_positions,
		"hidden":board._preview_hidden_ids, "muted":board._preview_muted_ids, "solo":board._preview_solo_id,
		"locks":board._anchor_locks, "flags":board._heading_flags, "groups":board._movement_groups,
		"scale":line._scale_level, "zoom":line._zoom, "start":line._view_start,
		"expanded":line._expanded.duplicate(), "scroll":line.get_parent().scroll_vertical,
	})
	var at: float = board._child_positions.get(track.id, 0.0)
	board._default_scene_title = board.track_title(track)
	board.shot = track.shot
	board._last_model = board.shot.duplicate(true)
	var history: Array[Dictionary] = []
	board._history = history
	board._history_position = 0
	board._child_positions = {}
	board._anchor_locks = {}
	board._heading_flags = {}
	board._movement_groups = {}
	board._empty_hidden = {}
	board._preview_hidden_ids = {}
	board._preview_muted_ids = {}
	board._preview_solo_id = ""
	board._marker_index = -1
	board._repair_track_path.clear()
	board._key_selection.clear()
	board._band_selection.clear()
	board._key_status.hide()
	line.reset_view()
	line.get_parent().scroll_vertical = 0
	board._canvas.present(board._resolved_preview())
	board._update_kind_choice()
	board.select_track(-1)
	board.seek(at)
	board._refresh_markers()
	board._refresh_track_preview()
	board.history_changed.emit()


# 親の履歴には、子での一連の操作を一つの変更として追加する。
func back_to(board: Control, depth: int) -> void:
	if depth < 0 or depth >= parents.size() or not _ready_to_switch(board):
		return
	while parents.size() > depth:
		var parent: Dictionary = parents.pop_back()
		var line: Control = board._timeline
		parent.positions[parent.id] = board.time
		board._child_positions = parent.positions
		board.shot = parent.model
		board._default_scene_title = parent.fallback
		board._history = parent.history
		board._history_position = parent.position
		board._last_model = parent.last
		board._anchor_locks = parent.locks
		board._heading_flags = parent.flags
		board._movement_groups = parent.groups
		board._empty_hidden = parent.view.empty_hidden
		board._preview_hidden_ids = parent.hidden
		board._preview_muted_ids = parent.muted
		board._preview_solo_id = parent.solo
		line.reset_view()
		line._scale_level = parent.scale
		line._zoom = parent.zoom
		line._view_start = parent.start
		line._expanded = parent.expanded
		board._restore_scene_view(parent.view)
		line.get_parent().scroll_vertical = parent.scroll
		board._refresh_track_preview()
		board._record_edit("子シーンの変更を反映", parent.view)
	board.history_changed.emit()
