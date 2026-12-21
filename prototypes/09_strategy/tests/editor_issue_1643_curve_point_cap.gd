# #1643：非リンク時間制御を256点まで編集し、上限で制御点や履歴を失わないことを確認する。
# 実画面のグラフに合成入力を送り、右クリック項目と厳格なシーンファイル入出力も確認する。
extends SceneTree

const Editor := preload("res://scripts/strategy/cutscene_editor.gd")
const TimeCurve := preload("res://scripts/strategy/cutscene_time_curve.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const SceneFile := preload("res://scripts/strategy/cutscene_scene_file.gd")
const Heading := preload("res://scripts/strategy/cutscene_scene_heading.gd")
const DetailPanel := preload("res://scripts/strategy/cutscene_detail_panel.gd")
const INSERT_AT := 0.74
const REFUSE_AT := 0.91
var _board: Editor
var _passed := 0
var _failed := 0


# 画面構築と配置更新後に試験する。
func _initialize() -> void:
	_run.call_deferred()


# 端点と取っ手を持つ、上限の一つ手前の曲線を作る。
func _fixture() -> Dictionary:
	var track := {"id": "limit", "kind": "text", "layer": 1, "start": 0.0, "end": 10.0,
		"text": "時間制御", "properties": {"x": 100.0, "y": 50.0},
		"keys": {"x": [[0.0, 100.0, "linear_curve"], [10.0, 180.0, "linear"]],
			"y": [[0.0, 50.0, "linear_curve"], [10.0, 80.0, "linear"]]}, "midpoints": [2.0, 3.1]}
	var points := [[0.0, 0.0, 0.08, 0.12]]
	for j in range(1, 254):
		var at := j * 0.00235
		points.append([at, at * at, 0.001 + j * 0.000001, -0.002 + j * 0.000003])
	points.append([1.0, 1.0, 0.07, 0.11])
	TimeCurve.store(track, "x", points, false)
	TimeCurve.store(track, "y", [[0.0, 0.0, 0.06, 0.12], [0.33, 0.42, 0.03, -0.05], [1.0, 1.0, 0.08, 0.1]], false)
	var sibling := {"id": "other", "kind": "text", "layer": 2, "start": 0.0, "end": 3.0,
		"text": "別の帯", "properties": {"x": 15.0}}
	return {"duration": 10.0, "layer_order": "free", "tracks": [track, sibling]}


# 実グラフの座標にクリックを送る。double は押下側だけに付ける。
func _click(ratio: Vector2, button: MouseButton, double := false) -> void:
	var graph: Control = _board._curve_panel.graph._graph
	var position: Vector2 = graph.get_global_transform_with_canvas() * graph.plot_position(ratio)
	for pressed: bool in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.pressed = pressed
		event.double_click = pressed and double
		event.position = position
		event.global_position = position
		root.push_input(event, true)


# 右クリックのメニューの「制御点を追加」（リンク中は「中間点を追加」）を押す。
# AviUtl2 の時間制御編集はダブルクリックで点を足さないので、足す操作はこのメニューから。
# 上限で項目が使えないときも押した扱いにして、製品の側の止め方を確かめる。
func _add_at(ratio: Vector2) -> void:
	_click(ratio, MOUSE_BUTTON_RIGHT)
	await process_frame
	var menu := _visible_curve_menu()
	if menu != null:
		menu.id_pressed.emit(DetailPanel.CurveMenu.ADD)
		menu.hide()
	await process_frame


# 右クリックで表示される制御点のメニューだけを見つける。
func _visible_curve_menu() -> PopupMenu:
	for node: Node in _board._panel_layout.get_children():
		if node is PopupMenu and node.visible and node.item_count > 4 and node.get_item_text(0) in ["制御点を追加", "中間点を追加"]:
			return node
	return null


# 古くなったメニューは画面に開き続けず、製品のコールバックだけを保持する。
func _capture_menu(ratio: Vector2) -> PopupMenu:
	var graph: Control = _board._curve_panel.graph._graph
	var menu := PopupMenu.new()
	var ids := [DetailPanel.CurveMenu.ADD, DetailPanel.CurveMenu.REMOVE, DetailPanel.CurveMenu.COPY, DetailPanel.CurveMenu.PASTE, DetailPanel.CurveMenu.LINK]
	var labels := ["制御点を追加", "制御点を削除", "コピー", "貼り付け", "中間点と制御点をリンク"]
	for i in labels.size():
		menu.add_item(labels[i], ids[i])
	graph._start = graph.plot_position(ratio)
	_board._curve_panel._whole_curve_menu(menu)
	return menu


# テスト値の確認は後続の検査も実行できるようにまとめる。
func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
		print("PASS ", label)
	else:
		_failed += 1
		print("FAIL ", label)


# 点、選択、別軸と帯、履歴・保存基準を同時に比べる。
func _state() -> Dictionary:
	return {"shot": _board.shot.duplicate(true), "view": _board._edit_view(),
		"history": _board.get_edit_history(), "undo": _board.can_undo_edit(), "redo": _board.can_redo_edit(),
		"dirty": _board.is_edit_dirty()}


# 編集中の有無だけでなく、保留中の確定内容も比べる。
func _pending() -> Dictionary:
	return {"before": _board._group_view.duplicate(true), "label": _board._group_label,
		"pointer": _board._pointer_owner, "gesture": _board._pointer_gesture}


# 現在の帯のX曲線を比較用に読む。
func _points() -> Array:
	return TimeCurve.resolve(_board.shot.tracks[0], "x")


# 実ファイル保存メニューと内部ファイル選択を通す。OS のダイアログは使わない。
func _export(path: String) -> Dictionary:
	Heading.open(_board)
	await process_frame
	var menu: PopupMenu = root.find_child("StorySceneHeadingMenu", true, false)
	if menu == null or not menu.visible:
		return {}
	menu.id_pressed.emit(10)
	menu.hide()
	await process_frame
	var dialog: FileDialog = root.find_child("StorySceneFile", true, false)
	if dialog == null:
		return {}
	dialog.file_selected.emit(path)
	await process_frame
	return SceneFile.read_scene(path)


# 上限到達、追加拒否、削除後の再追加、保存形式を順に確認する。
func _run() -> void:
	root.size = Vector2i(1600, 1000)
	root.gui_embed_subwindows = true
	_board = Editor.new()
	root.add_child(_board)
	_board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_board.edit_shot(_fixture())
	_board.selected = 0
	_board.channel = "x"
	_board.selected_key = 0
	_board.seek(1.25)
	_board._panel_layout._set_open("curve", true)
	_board._curve_panel.bind_curve("x", "X")
	for j in 4:
		await process_frame
	var graph: Control = _board._curve_panel.graph._graph
	var points255 := _points()
	var problem := Cuts.validate(_board.shot)
	var start_same := points255.size() == 255 and problem.is_empty() and graph.is_visible_in_tree()
	_check(start_same, "非リンク255点・他軸/帯・選択つきの厳格有効な起点: " + problem)
	if not start_same:
		quit(1)
		return

	var first := Vector2(INSERT_AT, 0.20)
	var next := Vector2(REFUSE_AT, 0.20)
	# 有効時に作られた右クリック項目を保持し、後の古いコールバックを直接対照する。
	var stale := _capture_menu(next)
	_check(not stale.is_item_disabled(0), "上限前には右クリック追加が有効なコールバックを持つ")
	stale.free()
	var before_add := _state()
	await _add_at(first)
	var points256 := _points()
	var reduced := points256.duplicate(true)
	if reduced.size() == 256:
		reduced.remove_at(254)
	var unchanged_else: Dictionary = _board.shot.duplicate(true)
	unchanged_else.tracks[0].time_curves.x.points = points255
	_check(points256.size() == 256 and absf(float(points256[254][0]) - INSERT_AT) < 0.003 and reduced == points255
		and unchanged_else == before_add.shot and _board._edit_view() == before_add.view
		and _board.get_edit_history() == {"labels": ["制御点を追加"], "position": 1} and _board.is_edit_dirty(),
		"右クリックの追加で255→256・元の点と取っ手・別軸/帯・選択を維持・履歴1件")

	var path := ProjectSettings.globalize_path("user://issue-1643-%d.vscene" % Time.get_ticks_usec())
	var saved := await _export(path)
	_check(not saved.is_empty() and saved.tracks == _board.shot.tracks
		and saved.tracks[0].time_curves.x.points.size() == 256, "実保存メニューから256点を保存・厳格再読込で全点一致")

	# 削除を取り消して、満杯かつやり直し可能で未保存でない状態を用意する。
	_board.mark_edit_saved()
	_board._curve_panel._remove_curve_point(254)
	_check(_points() == points255 and _board.undo_edit() and _points() == points256
		and _board.can_undo_edit() and _board.can_redo_edit() and not _board.is_edit_dirty(),
		"削除とUndoで満杯に戻りUndo/Redo両方を保持・保存時と同じ")
	_board._curve_panel.bind_curve("x", "X")
	await process_frame

	var full := _state()
	_click(next, MOUSE_BUTTON_RIGHT)
	await process_frame
	var current := _visible_curve_menu()
	print("OBSERVED current_menu found=", current != null, " add_disabled=",
		current != null and current.is_item_disabled(0))
	_check(current != null and current.is_item_disabled(0), "実右クリックの現在メニューは上限で追加無効")
	if current != null:
		current.hide()
		await process_frame

	# 編集の確定を先に走らせると履歴と保留内容が壊れるため、確定前の状態も検査する。
	_board._begin_edit_group()
	_board._pointer_owner = graph
	_board._group_label = "別の編集を保留中"
	var pending := _pending()
	await _add_at(next)
	print("OBSERVED add_at_cap count=", _points().size(), " history=", _board.get_edit_history(),
		" dirty=", _board.is_edit_dirty(), " pending_preserved=", _pending() == pending)
	_check(_state() == full and _pending() == pending, "満杯で右クリックの追加を押しても全状態と保留中の操作が不変")

	# REDでデータが失われても、実Undoで同じ満杯状態から次の経路を確認する。
	_board._pointer_owner = null
	_board._group_view = {}
	_board._group_label = ""
	if _points().size() != 256:
		_board.undo_edit()
		_board._curve_panel.bind_curve("x", "X")
		await process_frame

	# 削除後の右メニューから通常の追加。同じ帯を捕まえた古いコールバックは別に保持する。
	_board._curve_panel._remove_curve_point(254)
	await process_frame
	stale = _capture_menu(next)
	_check(_points() == points255 and not stale.is_item_disabled(0),
		"同じ帯の古い追加コールバックを上限未満から作成")
	_click(first, MOUSE_BUTTON_RIGHT)
	await process_frame
	current = _visible_curve_menu()
	var can_readd := current != null and not current.is_item_disabled(0)
	if can_readd:
		current.id_pressed.emit(DetailPanel.CurveMenu.ADD)
		current.hide()
		await process_frame
	_check(can_readd and _points() == points256, "削除後は実右クリック項目から同じ256点へ戻せる")
	full = _state()
	stale.id_pressed.emit(DetailPanel.CurveMenu.ADD)
	print("OBSERVED stale_callback count=", _points().size(), " history=", _board.get_edit_history(),
		" dirty=", _board.is_edit_dirty())
	_check(_state() == full, "満杯になった後の古い右クリック追加でも全状態が不変")
	stale.free()

	# 壊れた外部入力は製品の厳格読込で拒否する。直接 writer は試験用のファイル生成だけ。
	var invalid := saved.duplicate(true)
	if not invalid.is_empty():
		invalid.tracks[0].time_curves.x.points.insert(255, TimeCurve.point_on(points256, REFUSE_AT))
	var malformed_path := path.get_basename() + "-invalid.vscene"
	_check(not invalid.is_empty() and Cuts.validate(invalid).contains("時間制御の点の数が正しくありません")
		and SceneFile.write_scene(malformed_path, invalid) and SceneFile.read_scene(malformed_path).is_empty(),
		"257点の外部ファイルは正規化で通さず、従来通り厳格拒否")
	# 別の小さなシーンで、リンク中の通常追加が中間点を作ることを確認する。
	var linked := _fixture()
	TimeCurve.store(linked.tracks[0], "x", TimeCurve.DEFAULT_POINTS, false)
	TimeCurve.set_link(linked.tracks[0], "x", true)
	_board.edit_shot(linked)
	_board.selected = 0
	_board.channel = "x"
	_board.selected_key = 0
	_board._curve_panel.bind_curve("x", "X")
	await process_frame
	await _add_at(first)
	_check(TimeCurve.linked(_board.shot.tracks[0], "x") and _board.shot.tracks[0].midpoints.size() == 3
		and _points().size() == 5 and Cuts.validate(_board.shot).is_empty()
		and _board.get_edit_history().position == 1, "リンク中の通常追加は従来通り中間点を追加")
	DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(malformed_path)
	print("RESULT %d/%d" % [_passed, _failed])
	quit(0 if _failed == 0 else 1)
