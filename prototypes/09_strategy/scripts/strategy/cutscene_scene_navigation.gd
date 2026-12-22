# 同じパネルのままシーンを切り替える。作品は共有し、選択と履歴は親ごとに退避する。
extends RefCounted

var parents: Array[Dictionary] = []
# 同じIDが別の親にも存在するため、直下の子だけをIDで引く。
var child_ranges := {}
var scene_clipboard := {}
# 表示履歴（AviUtl2 の「前のシーンに戻る／次のシーンに進む」）。各要素は Root から開いた帯IDの並び（Root は空）。
# 戻ってから別のシーンを開くと、進む側の履歴は消える。保存はしない（作品を閉じると空に戻る）。
var visits: Array = [[]]
var visit_at := 0
var _replaying := false
var _visit_pending := false


func _capture(line: Control) -> Dictionary:
	var frames: RefCounted = line.frame_range
	return {"ends": Vector2i(frames.anchor, frames.current), "children": child_ranges}


func _restore(line: Control, state: Dictionary) -> void:
	child_ranges = state.get("children", {})
	line.reset_view()
	var ends: Vector2i = state.get("ends", Vector2i(-1, -1))
	if ends.x >= 0:
		var frames: RefCounted = line.frame_range
		var last: int = frames._frame(line, line.workbench.shot.duration)
		frames.anchor = mini(ends.x, last)
		frames.current = mini(ends.y, last)
		line.queue_redraw()


# 再生位置は再入場で空になる。範囲の破棄は作品内に残る帯だけを基準にする。
func prune_ranges(model: Dictionary, ranges: Dictionary = child_ranges) -> void:
	if ranges.is_empty():
		return
	var present := {}
	for track: Dictionary in model.get("tracks", []) + model.get("editor_scenes", []):
		if track.get("shot") is Dictionary and ranges.has(track.id):
			present[track.id] = true
			prune_ranges(track.shot, ranges[track.id].children)
	for id in ranges.keys():
		if not present.has(id):
			ranges.erase(id)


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
		"scroll":line.get_parent().scroll_vertical, "ranges":_capture(line),
	})
	var at: float = board._child_positions.get(track.id, 0.0)
	board._default_scene_title = board.track_title(track) if track.has("kind") else track.shot.scene_name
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
	_restore(line, child_ranges.get(track.id, {}))
	line.get_parent().scroll_vertical = 0
	board._canvas.present(board._resolved_preview())
	board._update_kind_choice()
	board.select_track(-1)
	board.seek(at)
	board._refresh_markers()
	board._refresh_track_preview()
	board.history_changed.emit()
	_queue_visit()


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
		parent.ranges.children[parent.id] = _capture(line)
		_restore(line, parent.ranges)
		line._scale_level = parent.scale
		line._zoom = parent.zoom
		line._view_start = parent.start
		board._restore_scene_view(parent.view)
		line.get_parent().scroll_vertical = parent.scroll
		board._refresh_track_preview()
		board._record_edit("子シーンの変更を反映", parent.view)
	board.history_changed.emit()
	_queue_visit()


# 今開いているシーンを Root からの帯IDの並びで返す。
func current_path() -> Array:
	var path := []
	for parent: Dictionary in parents:
		path.append(parent.id)
	return path


# 「Rootへ戻ってから開く」のような続けての切替を、表示履歴では1回にまとめる。
func _queue_visit() -> void:
	if _replaying or _visit_pending:
		return
	_visit_pending = true
	_note_visit.call_deferred()


func _note_visit() -> void:
	_visit_pending = false
	if _replaying:
		return
	var path := current_path()
	if visit_at < visits.size() and visits[visit_at] == path:
		return
	visits.resize(visit_at + 1)
	visits.append(path)
	visit_at = visits.size() - 1


# 作品を閉じたときに表示履歴を空にする。
func reset_visits() -> void:
	visits = [[]]
	visit_at = 0
	_visit_pending = false


func can_step_visit(direction: int) -> bool:
	var target := visit_at + direction
	return target >= 0 and target < visits.size()


# 表示履歴を1つ戻る／進む。消えたシーンは履歴から外して、その先を探す。
# 素材の取り込み中など切り替えられないときは、履歴を変えずに何もしない。
func step_visit(board: Control, direction: int) -> bool:
	if not _ready_to_switch(board):
		return false
	while can_step_visit(direction):
		var target := visit_at + direction
		# 途中が消えて今と同じシーンが隣に来たら、開き直して空振りしないよう飛ばす。
		if visits[target] == current_path():
			visits.remove_at(target)
			if direction < 0:
				visit_at -= 1
			continue
		if not _resolve_visit(document(board.shot), visits[target]).is_empty() or visits[target].is_empty():
			if not _open_path(board, visits[target]):
				return false
			visit_at = target
			_drop_repeats()
			return true
		visits.remove_at(target)
		if direction < 0:
			visit_at -= 1
	return false


# Root（model）から帯IDをたどった先の帯を順に返す。途中で見つからなければ空。
func _resolve_visit(model: Dictionary, path: Array) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var level := model
	for id: Variant in path:
		var hit := {}
		for track: Dictionary in level.get("tracks", []) + level.get("editor_scenes", []):
			if track.get("id") == id and track.get("shot") is Dictionary and not track.get("locked", false):
				hit = track
				break
		if hit.is_empty():
			return []
		found.append(hit)
		level = hit.shot
	return found


# Root へ戻ってから、帯IDで引き直した帯を順に開く（戻る途中で作品の辞書が作り直されても新しい方を開く）。
func _open_path(board: Control, path: Array) -> bool:
	_replaying = true
	if not parents.is_empty():
		back_to(board, 0)
	if parents.is_empty():
		for track: Dictionary in _resolve_visit(board.shot, path):
			enter(board, track)
	_replaying = false
	return current_path() == path


# 途中を消して同じシーンが隣り合ったら1つにまとめ、「戻る」が空振りしないようにする。
func _drop_repeats() -> void:
	var i := visits.size() - 1
	while i > 0:
		if visits[i] == visits[i - 1]:
			visits.remove_at(i)
			if visit_at >= i:
				visit_at -= 1
		i -= 1

# 一覧の独立シーンはRootの帯に含めず、一覧の順に並べる。
func next_title(root: Dictionary) -> String:
	var names := {}
	for item: Dictionary in root.get("editor_scenes", []):
		names[item.shot.scene_name] = true
	var i := 1
	while names.has("Scene%d" % i):
		i += 1
	return "Scene%d" % i


# 親・子を問わず一覧から作るシーンの所有者はRoot。
func create_scene(board: Control, caption: String, settings: Dictionary) -> void:
	if board.shot.is_empty() or not _ready_to_switch(board):
		return
	if not parents.is_empty():
		back_to(board, 0)
		if not parents.is_empty():
			return
	var before: Dictionary = board._edit_view()
	var entries: Array = board.shot.get("editor_scenes", [])
	var id: String = board._id("editor_scene", {"tracks": board.shot.tracks + entries})
	var model := {"scene_name": caption, "duration": board.shot.duration, "layer_order": "free",
		"tracks": [], "scene_settings": settings}
	var entry := {"id": id, "shot": model}
	entries.append(entry)
	board.shot.editor_scenes = entries
	board._changed("シーンを新規作成", before)
	enter(board, entry)


# 一覧は参照コピー。名前や帯は貼り付け時に元の面から取得する。
func copy_scene(entry: Dictionary, root_row := false) -> void:
	var path: Array = parents.map(func(parent): return parent.id)
	if root_row or (not entry.is_empty() and not entry.has("kind")):
		path.clear()
	if not entry.is_empty():
		path.append(entry.id)
	scene_clipboard = {"path":path}


func _resolve_path(model: Dictionary, path: Array) -> Dictionary:
	var item := {}
	for id in path:
		item = {}
		for candidate: Dictionary in model.get("editor_scenes",[]) + model.get("tracks",[]):
			if candidate.id == id and candidate.get("shot") is Dictionary:
				item = candidate
				break
		if item.is_empty():
			return {}
		model = item.shot
	return {"shot":model,"item":item}


# 履歴移動では辞書が再生成される。経路が消えた時点で解除し、ID再利用と区別する。
func prune_clipboard(model: Dictionary) -> void:
	if scene_clipboard.is_empty() or scene_clipboard.path.size() <= parents.size():
		return
	var path: Array = scene_clipboard.path
	for i in parents.size():
		if parents[i].id != path[i]:
			return
	if _resolve_path(model,path.slice(parents.size())).is_empty():
		scene_clipboard = {}


func copied_scene(board: Control) -> Dictionary:
	if scene_clipboard.is_empty():
		return {}
	var found := _resolve_path(document(board.shot),scene_clipboard.path)
	if found.is_empty():
		return {}
	var source: Dictionary = found.shot
	var item: Dictionary = found.item
	var fallback: String = board._default_scene_title if parents.is_empty() else parents.front().fallback
	var caption: String = source.get("scene_name",fallback) if item.is_empty() else board._scene_title(item)
	return {"shot":source,"caption":caption}


func paste_scene(board: Control, destination: Dictionary) -> void:
	var source := copied_scene(board)
	if source.is_empty():
		return
	var root := document(board.shot)
	var entries: Array = root.get("editor_scenes",[])
	var slot := 0 if is_same(destination,root) else entries.size()
	for i in entries.size():
		if is_same(entries[i].shot,destination):
			slot = i
			break
	var at: float = board.time if is_same(board.shot,source.shot) else 0.0
	if is_same(source.shot,root) and not parents.is_empty():
		at = parents.front().view.time
	elif scene_clipboard.path.size() == 1 and not is_same(board.shot,source.shot):
		var positions: Dictionary = board._child_positions if parents.is_empty() else parents.front().positions
		at = positions.get(scene_clipboard.path[0],0.0)
	_insert_scene(board,source.shot,source.caption,at,slot,"シーンを貼り付け")


# Rootの一覧そのものは複製に含めない。元の直後に挿入して同じ再生位置を開く。
func duplicate_scene(board: Control, target: Dictionary, caption: String, at: float) -> void:
	var root := document(board.shot)
	var entries: Array = root.get("editor_scenes", [])
	var slot := 0 if is_same(target,root) else entries.size()
	for i in entries.size():
		if is_same(entries[i].shot,target):
			slot = i + 1
			break
	_insert_scene(board,target,caption,at,slot,"シーンを複製")


# 登録時の編集面を独立した面として一覧末尾で開く。
func add_preset(board: Control, model: Dictionary, action := "シーンをプリセットから追加") -> void:
	var entries: Array = document(board.shot).get("editor_scenes",[])
	_insert_scene(board,model,model.scene_name,0.0,entries.size(),action)


func _insert_scene(board: Control, target: Dictionary, caption: String, at: float, slot: int, action: String) -> void:
	if not _ready_to_switch(board):
		return
	var model := target.duplicate()
	model.erase("editor_scenes")
	model = model.duplicate(true)
	model.scene_name = caption
	var root := document(board.shot)
	var entries: Array = root.get("editor_scenes", [])
	if not parents.is_empty():
		back_to(board,0)
		if not parents.is_empty():
			return
	var before: Dictionary = board._edit_view()
	var id: String = board._id("editor_scene", {"tracks":root.tracks + entries})
	var entry := {"id":id,"shot":model}
	entries.insert(slot,entry)
	root.editor_scenes = entries
	board._changed(action,before)
	board._child_positions[id] = at
	enter(board,entry)
	board._scenes.reveal_scene()


# シーンの表示名が重複しても、同じ編集面だけを対象にする。
func current_scene(board: Control) -> Dictionary:
	if parents.size() == 1:
		for entry: Dictionary in parents[0].model.get("editor_scenes", []):
			if is_same(entry.shot, board.shot):
				return entry
	return {}


# 独立面はRootの再生用の帯ではない。埋め込みの経路は独立面から辿る。
func branch(current: Dictionary) -> Dictionary:
	if parents.is_empty():
		return current
	var first: Dictionary = current if parents.size() == 1 else parents[1].model
	for entry: Dictionary in parents[0].model.get("editor_scenes", []):
		if is_same(first, entry.shot):
			return first
	return parents[0].model


# 一覧から別のシーンを選んだ場合は、編集中の面を先にRootへ反映する。
func switch_scene(board: Control, entry: Dictionary) -> void:
	if not parents.is_empty():
		back_to(board, 0)
	if parents.is_empty() and board.shot.get("editor_scenes", []).any(func(item): return is_same(item, entry)):
		enter(board, entry)


# 取り消しはRootの履歴から行う。埋め込み帯とRootは削除対象にしない。
func delete_scene(board: Control, target: Dictionary = {}) -> void:
	var current := current_scene(board)
	var entry := current if target.is_empty() else target
	if entry.is_empty() or board._media_import_thread != null:
		return
	var root := document(board.shot)
	var entries: Array = root.get("editor_scenes", [])
	var slot := entries.find_custom(func(item): return is_same(item,entry))
	if slot < 0:
		return
	var active := is_same(board.shot,entry.shot)
	# 別の行のDeleteでは、開いている面の選択・再生位置・履歴を保つ。
	if not active and not parents.is_empty():
		entries.remove_at(slot)
		if entries.is_empty():
			root.erase("editor_scenes")
		parents.front().positions.erase(entry.id)
		if not scene_clipboard.is_empty() and not scene_clipboard.path.is_empty() and scene_clipboard.path[0]==entry.id:
			scene_clipboard = {}
		board._scenes.sync_rows()
		board._sync_history_controls()
		board.edited.emit()
		return
	if active:
		back_to(board,0)
		if not parents.is_empty():
			return
	var before: Dictionary = board._edit_view()
	entries.remove_at(slot)
	if entries.is_empty():
		root.erase("editor_scenes")
	board._changed("シーンを削除",before)
	if active and not target.is_empty() and not entries.is_empty():
		enter(board,entries[mini(slot,entries.size()-1)])
	board._scenes.reveal_scene()


# 一覧の順序だけを変更する。独立面を開いている間の変更は親に戻るときに記録する。
func reorder_scene(board: Control, entry: Dictionary, destination: int, indices: Array[int]) -> void:
	if not parents.is_empty() and current_scene(board).is_empty():
		return
	var entries: Array = document(board.shot).get("editor_scenes", [])
	if destination < 0 or destination >= indices.size() or indices[-1] >= entries.size() or board._media_import_thread != null:
		return
	for i in indices.size():
		if not is_same(entries[indices[i]], entry) or i == destination:
			continue
		board._finish_current_gesture()
		var before: Dictionary = board._edit_view()
		# 絞り込みで見えない行の位置は保ち、見えている枠だけを詰める。
		var step := 1 if destination > i else -1
		for j in range(i,destination,step):
			entries[indices[j]] = entries[indices[j + step]]
		entries[indices[destination]] = entry
		if parents.is_empty():
			board._changed("シーンの順序を変更", before)
		else:
			board._scenes.sync_rows()
			# 履歴に積むのは親に戻る時だが、未保存の印は今の並びに合わせる。
			board._sync_history_controls()
			board.edited.emit()
		return
