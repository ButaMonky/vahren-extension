# 帯と編集メニューの共通入口。対象の設定に使える既存のプリセットだけを並べる。
extends RefCounted

const Presets := preload("cutscene_particle_presets.gd")
const Cuts := preload("cutscene_sample.gd")
const COMMAND := "オブジェクトにプリセットを適用"


static func available(board: Control, ids: Dictionary) -> bool:
	if ids.is_empty() or board.shot.is_empty():
		return false
	var count := 0
	for track: Dictionary in board.shot.tracks:
		if ids.has(track.id):
			if track.kind != Cuts.PARTICLE or not board._can_edit_target(track):
				return false
			count += 1
	return count == ids.size()


static func open(board: Control, ids: Dictionary, panel: String) -> void:
	if available(board, ids):
		board._finish_current_gesture()
		_show.call_deferred(board, board.shot, ids.duplicate(), panel)


# 親が閉じてから同じ窓に出す。キャンセル時は右クリック前の選択を保つ。
static func _show(board: Control, shot: Dictionary, ids: Dictionary, panel: String) -> void:
	if not is_instance_valid(board) or not board.is_inside_tree() or not is_same(board.shot, shot) or not available(board, ids):
		return
	var menu := build(board, shot, ids)
	preload("cutscene_popup_style.gd").apply(menu)
	board._panel_layout._show_popup(menu, panel)


# 帯では子メニュー、上部の編集メニューでは独立したポップアップとして使う。
static func build(board: Control, shot: Dictionary, ids: Dictionary) -> PopupMenu:
	var menu := PopupMenu.new()
	menu.name = &"StoryObjectPresets"
	var entries := Presets.examples()
	var own: Array = Presets.library().presets
	for preset: Dictionary in entries:
		menu.add_item(preset.name)
		menu.set_item_metadata(menu.item_count - 1, preset)
	if not own.is_empty():
		menu.add_separator()
		for preset: Dictionary in own:
			menu.add_item(preset.name)
			menu.set_item_metadata(menu.item_count - 1, preset)
	menu.index_pressed.connect(_choose.bind(menu, board, shot, ids))
	return menu


# 全対象を組み立ててから一度だけ確定。途中の一件で失敗しても元の帯は変更しない。
static func _choose(index: int, menu: PopupMenu, board: Control, shot: Dictionary, ids: Dictionary) -> void:
	if menu.is_item_separator(index) or not is_same(board.shot, shot) or not available(board, ids):
		return
	board._finish_current_gesture()
	if not is_same(board.shot, shot) or not available(board, ids):
		return
	var preset: Dictionary = menu.get_item_metadata(index)
	var draft := shot.duplicate()
	draft.tracks = shot.tracks.duplicate()
	for i in draft.tracks.size():
		var track: Dictionary = draft.tracks[i]
		if not ids.has(track.id):
			continue
		var result := Presets.build_track(preset, track)
		if not result.problem.is_empty():
			board._show_track_status(result.problem)
			return
		draft.tracks[i] = result.track
	var problem := Cuts.validate(draft)
	if not problem.is_empty():
		board._show_track_status(problem)
		return
	if draft.tracks == shot.tracks:
		return
	board.pause()
	var before: Dictionary = board._edit_view()
	for i in shot.tracks.size():
		var target: Dictionary = shot.tracks[i]
		if ids.has(target.id):
			target.clear()
			target.merge(draft.tracks[i], true)
	board._rebuild()
	board._changed(COMMAND, before)
