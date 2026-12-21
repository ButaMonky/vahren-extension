# レイヤーの鍵とプレビュー操作枠の連動を、余白メニューから切り替える。
# 立ち絵を一枚だけ置き、段の保護・個別の鍵・非表示と移動履歴を区別する。
extends "res://tests/editor_cutscene_object_guide.gd"

const OPTION := "レイヤーのロック時にオブジェクトのプレビュー編集もロック"


# 実画面で描画とマウス入力の座標を合わせる。
func _run() -> void:
	if DisplayServer.get_name() == "headless":
		push_error("実描画の環境で試験してください。")
		quit(1)
		return
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.gui_embed_subwindows = true
	root.size = Vector2i(1920, 1080)
	var folder := ProjectSettings.globalize_path("user://preview-lock-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	var portrait := _portrait(folder, OTHER, Color.GOLD, Vector2(1230, 725))
	portrait.layer = 1
	_shot = {"duration": 8.0, "layer_order": "free", "tracks": [portrait]}
	_work = Workbench.new()
	root.add_child(_work)
	_work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_work.edit_shot(_shot)
	_work.select_track(0)
	_work.seek(PLAYHEAD)
	await _settle()
	_guide = _work.find_child("StoryObjectGuide", true, false) as Control
	if _check(_guide != null and _guide.visible and not _item(OTHER).is_empty(), "立ち絵に操作枠がある"):
		await _exercise_lock()
		await _mixed_selection(folder)
	await _finish()


# 操作枠だけで編集したとき、時間軸に選択や編集権限が移らないことを確かめる。
func _exercise_lock() -> void:
	# 絵の中央は回転のアンカーなので、そこから外した本体をつかむ。
	var at := _body(_item(OTHER))
	var distance := Vector2(75, -32)
	var line := _work._timeline
	var body := Vector2(line.pixel(2.0), line.HEADER + line.BAND_TOP + line.band_height * 0.5)
	_check(line._band_hit(body) != line.BandHit.OUTSIDE, "鍵をかける前は同じ位置で帯をつかめる")
	_work._layer_action(0, 3, 1)
	var before := _shot.duplicate(true)
	var count := _history()
	_check(_work._timeline.lock_preview_with_layer and _item(OTHER).is_empty(), "既定では段の鍵で操作枠が消える")
	_move_drag(at, at + _delta(distance))
	_check(_shot == before and _history() == count, "既定ではドラッグしても動かない")
	if not await _switch_option(true):
		return
	_check(_shot == before and _history() == count, "設定の変更は作品や履歴に残らない")
	if not _check(not _item(OTHER).is_empty(), "連動を切ると鍵付きの段にも操作枠が戻る"):
		return
	_check(line._band_hit(body) == line.BandHit.OUTSIDE and _work._layer_is_locked(1),
		"時間軸では帯の中央をつかめず段の鍵も残る")
	_work.select_track(0)
	_check(_work.selected == -1, "時間軸では鍵付きの帯を選べない")
	_click(_screen(at))
	_check(_guide.get("selected") == PackedStringArray([OTHER]) and _work.selected == -1
		and _work._band_selection.is_empty(), "プレビューだけで選択できる")
	var origin := _position(OTHER)
	_move_drag(at, at + _delta(distance))
	_check(_position(OTHER).distance_to(origin + distance) < 2.0 and _history() == count + 1
		and _work.selected == -1 and _work._layer_is_locked(1), "鍵を保って一回のドラッグで移動する")
	_check(_work.undo_edit() and _shot == before and _history() == count, "一回の取消で鍵付きの元の作品に戻る")
	_work._layer_action(0, 1, 1)
	_check(_item(OTHER).is_empty(), "非表示の立ち絵には操作枠が出ない")
	_work._layer_action(0, 1, 1)
	_work._layer_action(0, 3, 1)
	_work.select_track(0)
	_work._toggle_anchor_lock()
	_work._layer_action(0, 3, 1)
	_check(_work._anchor_locks.has(OTHER) and _item(OTHER).is_empty(), "連動を切っても個別のアンカーの鍵は有効")
	_work._layer_action(0, 3, 1)
	_work.select_track(0)
	_work._toggle_anchor_lock()
	_work._layer_action(0, 3, 1)
	_click(_screen(at))
	_check(_guide.get("selected") == PackedStringArray([OTHER]), "個別の鍵を外すと再選択できる")
	count = _history()
	if await _switch_option(false):
		_check(_item(OTHER).is_empty() and (_guide.get("selected") as PackedStringArray).is_empty(),
			"連動を戻すと選択中の操作枠も消える")
		_check(_shot == before and _history() == count, "再設定後も元の作品と履歴を維持する")


# 余白を右クリックして開いたメニューのチェック状態と選択処理を通す。
func _switch_option(expected: bool) -> bool:
	var line := _work._timeline
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = Vector2(line.pixel(2.0), line.HEADER + (_shot.tracks.size() + 0.5) * line.row_height)
		event.button_index = MOUSE_BUTTON_RIGHT
		event.pressed = down
		line._gui_input(event)
	await _settle()
	var menu := _work.find_child("StoryAddObjectMenu", true, false) as PopupMenu
	if not _check(menu != null and menu.visible, "レイヤー編集の余白メニューを開く"):
		return false
	var branch := _entry(menu, "オプション")
	if branch < 0:
		return false
	var options := menu.get_node(menu.get_item_submenu(branch)) as PopupMenu
	var slot := _entry(options, OPTION)
	if slot < 0 or not _check(options.is_item_checkable(slot) and not options.is_item_disabled(slot)
			and options.is_item_checked(slot) == expected, "連動のチェック表示と有効状態が合う"):
		return false
	menu.position = Vector2i(16, 480)
	menu.set_focused_item(branch)
	options.position = Vector2i(menu.position.x + menu.size.x, 160)
	options.popup()
	options.set_focused_item(slot)
	await _settle()
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not expected and not path.is_empty():
		var image := root.get_texture().get_image()
		_check(image.get_size() == Vector2i(1920, 1080) and image.save_png(path) == OK, "操作枠と設定を実画面で保存")
	options.index_pressed.emit(slot)
	options.hide()
	menu.hide()
	await _settle()
	return _check(line.lock_preview_with_layer != expected, "メニューから連動を切り替える")


# 項目の並びに依存せず表示名で選ぶ。
func _entry(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	_check(false, "項目が見つからない " + label)
	return -1


# メニューの開閉とプレビューの再描画を待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw

# 通常の帯より奥にあるロック帯を最後に加えた場合の主対象と解除を確認する。
func _mixed_selection(folder: String) -> void:
	_shot = _fixture(folder)
	_shot.tracks[1].locked = true
	_work.edit_shot(_shot)
	_work.seek(PLAYHEAD)
	await _settle()
	if not await _switch_option(true):
		return
	var both := PackedStringArray([OTHER,REAR])
	_work._select_preview_objects(both, REAR)
	_check(_guide._primary == REAR and _guide.selected.size()==2 and not _work._band_selection.has(REAR), "最後に選んだロック帯を操作の基準にする")
	var clear := _work.find_child("StoryClearMultiSelection", true, false) as Button
	clear.pressed.emit()
	_check(_guide.selected.is_empty() and _work._layer_lock_target() == -1, "複数選択を解除したロック帯は段操作の対象にも残らない")
	_work._select_preview_objects(both, REAR)
	_work._show_primary_key([FRONT,"x",0.0])
	_check(not _guide.selected.has(REAR) and _guide._primary == FRONT, "別の帯のキーを選ぶとロック帯が操作対象から外れる")
