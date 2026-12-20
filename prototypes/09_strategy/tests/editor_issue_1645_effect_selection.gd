# 効果の見出しを押したまま操作し、帯全体へのショートカットと区別する。
# 実機2291と同じ図形と三つの効果を用意し、選択枠・複製・取消を確認する。
extends "res://tests/editor_issue_1645_attached_effects.gd"

const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
var original: Dictionary


# 既定値を使い、同名の最後の効果だけ明るさを変えて区別する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	host = Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var items := []
	for label: String in ["色調補正", "ワイプ", "色調補正"]:
		var item := {"kind": Filters.EFFECT, "enabled": true}
		Filters.initialize(item, label)
		items.append(item)
	items[2].properties.filter_00_01 = 75.0
	host.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
		{"id":"circle","kind":Board.Cuts.FRAME_CLIP,"layer":1,"start":0.0,"end":4.0,
			"figure":{"type":"円","rounded":false},"properties":{"x":960.0,"y":540.0,"scale":1.0,"figure_size":100.0},
			"attached_effects":items}]})
	host.select_track(0)
	host.seek(1.0)
	await _settle()
	original = host.shot.duplicate(true)
	_check(_stack_matches(["色調補正", "ワイプ", "色調補正"]), "図形に三つの効果")
	await _copy_one()
	if host.shot == original:
		await _remove_one()
	if host.shot == original:
		await _copy_tail()
	await _drag_heading()
	await _camera()
	host.free()
	print("効果の見出し選択 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


# 再構築後の見出しを表示範囲へ送り、実際のボタンの中央を指す。
func _point(index: int) -> Vector2:
	var panel := host._inspector
	var button: Button = panel.groups["attached_%d" % index].button
	panel.contents.ensure_control_visible(button)
	await _settle()
	var motion := InputEventMouseMotion.new()
	motion.position = button.get_global_transform_with_canvas() * (button.size * 0.5)
	motion.global_position = motion.position
	root.push_input(motion, true)
	_check(root.gui_get_hovered_control() == button, "見出し中央 " + str(index))
	return motion.position


# 解放時に見出しが作り直された場合も、押した画面位置は変えない。
func _mouse_at(point: Vector2, button: MouseButton, down: bool) -> void:
	var e := InputEventMouseButton.new()
	e.position = point
	e.global_position = point
	e.button_index = button
	e.pressed = down
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if down and button == MOUSE_BUTTON_LEFT else 0
	root.push_input(e, true)


# 使い終えた枠が非表示のまま残る場合も、画面上の枠だけ数える。
func _visible_frames() -> int:
	var count := 0
	for frame: Control in host.find_children("StoryEffectSelection", "Control", true, false):
		if frame.is_visible_in_tree():
			count += 1
	return count



# ワイプ枠全体がスクロール領域に入る位置で見出しを指す。
func _wipe_point() -> Vector2:
	var panel := host._inspector
	var button: Button = panel.groups.attached_1.button
	panel.contents.ensure_control_visible(button)
	await _settle()
	var scroll: ScrollContainer = panel.contents
	var header := button.get_parent() as Control
	var bottom := header.get_global_rect().end.y
	for row: Control in panel.groups.attached_1.items:
		if row.visible:
			bottom = maxf(bottom, row.get_global_rect().end.y)
	var overflow := ceili(bottom + 4.0 - scroll.get_global_rect().end.y)
	if overflow > 0:
		scroll.scroll_vertical += overflow
		await _settle()
	return await _point(1)


# 描画画像の四辺をそれぞれ測る。角とクリップ外の画素を判定に入れない。
func _wipe_outline(frame: Control) -> Rect2i:
	var canvas := frame.get_global_transform_with_canvas()
	var begin := Vector2i((canvas * Vector2.ZERO).round())
	var end := Vector2i((canvas * frame.size).round()) - Vector2i.ONE
	return Rect2i(Vector2i(begin.x, begin.y - 1), Vector2i(end.x - begin.x + 1, end.y - begin.y + 2))


# 点の色ではなく、角を除いた一辺の連続画素を確認する。
func _check_wipe_pixels(outline: Rect2i, pressed: bool) -> void:
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var image_rect := Rect2i(Vector2i.ZERO, image.get_size())
	var scroll := host._inspector.contents as ScrollContainer
	var rect := scroll.get_global_rect()
	var clip := Rect2i(Vector2i(rect.position.round()), Vector2i(rect.size.round()))
	var inside := outline.size.x > 2 and outline.size.y > 2 and image_rect.encloses(outline) and clip.encloses(outline)
	_check(inside, "ワイプの枠全体が試験画面の内側")
	if not inside:
		return
	var first := outline.position
	var last := outline.end - Vector2i.ONE
	var counts: Array[int] = [0, 0, 0, 0]
	var ink := Color("8080e0").to_rgba32()
	for y in range(first.y + 1, last.y):
		counts[0] += int(image.get_pixel(first.x, y).to_rgba32() == ink)
		counts[1] += int(image.get_pixel(last.x, y).to_rgba32() == ink)
	for x in range(first.x + 1, last.x):
		counts[2] += int(image.get_pixel(x, first.y).to_rgba32() == ink)
		counts[3] += int(image.get_pixel(x, last.y).to_rgba32() == ink)
	var expected: Array = [outline.size.y - 2, outline.size.y - 2, outline.size.x - 2, outline.size.x - 2] if pressed else [0, 0, 0, 0]
	for side in counts.size():
		_check(counts[side] == expected[side], "ワイプ枠 %dp %s %s %d/%d" % [image.get_width(), "押下" if pressed else "解放", ["左", "右", "上", "下"][side], counts[side], expected[side]])


# 狭いウィンドウで下まで見える位置に送り、編集せずに押下・解放する。
func _wipe_small_window() -> void:
	var history := host.get_edit_history().duplicate(true)
	var wide := root.size
	root.size = Vector2i(1366, 768)
	root.content_scale_size = root.size
	await _settle()
	var point := await _wipe_point()
	_mouse_at(point, MOUSE_BUTTON_LEFT, true)
	await _settle()
	var button: Button = host._inspector.groups.attached_1.button
	var frame := button.get_node_or_null("StoryEffectSelection") as Control
	_check(frame != null and frame.is_visible_in_tree(), "狭い画面でも押下でワイプ枠")
	var outline := Rect2i()
	if frame != null and frame.is_visible_in_tree():
		outline = _wipe_outline(frame)
		await _check_wipe_pixels(outline, true)
	_mouse_at(point, MOUSE_BUTTON_LEFT, false)
	await _settle()
	_check(_visible_frames() == 0, "狭い画面でも解放でワイプ枠なし")
	if outline.has_area():
		await _check_wipe_pixels(outline, false)
	_check(host.shot == original and host.get_edit_history() == history, "枠の押下と解放は作品と履歴を変えない")
	root.size = wide
	root.content_scale_size = wide
	await _settle()


# 先にマウスを押し、キーの押下・解放を経てからマウスを離す。
func _held(index: int, code: Key, capture := false) -> void:
	var point := await _point(index)
	_mouse_at(point, MOUSE_BUTTON_LEFT, true)
	await _settle()
	_check(_visible_frames() == 1, "押下中は選択枠が一つ " + OS.get_keycode_string(code))
	var button: Button = host._inspector.groups["attached_%d" % index].button
	var frame := button.get_node_or_null("StoryEffectSelection") as Control
	_check(frame != null and frame.is_visible_in_tree(), "押した見出しに選択枠")
	if capture and frame != null and frame.is_visible_in_tree():
		if DisplayServer.get_name() == "headless":
			print("描画なし：ワイプ枠の画素検査のみ省略")
		else:
			await _check_wipe_pixels(_wipe_outline(frame), true)
	var path := OS.get_environment("EFFECT_SELECTION_PNG")
	if capture and DisplayServer.get_name() != "headless" and not path.is_empty():
		_check(root.get_texture().get_image().save_png(path) == OK, "押下中を撮影")
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.ctrl_pressed = code != KEY_DELETE
		key.pressed = down
		root.push_input(key, true)
	_mouse_at(point, MOUSE_BUTTON_LEFT, false)
	await _settle()
	_check(_visible_frames() == 0, "解放後は選択枠なし")


# 右クリックで開いた効果用メニューから実行する。
func _context_action(index: int, label: String) -> void:
	var point := await _point(index)
	_mouse_at(point, MOUSE_BUTTON_RIGHT, true)
	_mouse_at(point, MOUSE_BUTTON_RIGHT, false)
	await _settle()
	var menu := host.find_child("StoryInspectorMenu", true, false) as PopupMenu
	_check(menu != null and menu.visible, "効果見出しの右クリック " + label)
	if menu != null:
		_choose(menu, label)
		menu.hide()
		await _settle()


# 効果の配列だけが期待どおりに変化し、図形や尺は元のままか比較する。
func _matches(order: Array) -> bool:
	var expected := original.duplicate(true)
	var items: Array = original.tracks[0].attached_effects
	expected.tracks[0].attached_effects = order.map(func(i): return items[i])
	return host.shot == expected


# 履歴を戻してから次の操作対象を探す。
func _restore() -> void:
	_check(host.undo_edit() and host.shot == original, "一度で元の三つへ戻す")
	await _settle()


# 末尾の色調補正を先頭の直前へ複製。数値も選択肢も共有しない。
func _copy_one() -> void:
	var history := host.get_edit_history().duplicate(true)
	host._key_clipboard.append({})
	await _held(2, KEY_C)
	_check(host._key_clipboard.is_empty() and host._key_paste.disabled, "効果のコピー後に古いキーを貼らない")
	_check(not host._inspector.folded.get("attached_2", false), "見出し名の解放では閉じない")
	_check(host.shot == original and host.get_edit_history() == history, "コピーは作品と履歴を維持")
	await _held(0, KEY_V)
	_check(_matches([2, 0, 1, 2]), "先頭の直前に明るさ75を複製")
	if _matches([2, 0, 1, 2]):
		var effects: Array = host._current().attached_effects
		_check(not is_same(effects[0].filter_options, effects[3].filter_options), "選択肢を共有しない")
		var field := host._fields.find_child("StoryPropertyValue_attached_0_filter_00_01", true, false) as Range
		_check(field != null and field.value == 75.0, "複製側の明るさ")
		if field != null:
			field.value = 55.0
			_check(effects[0].properties.filter_00_01 == 55.0 and effects[3].properties.filter_00_01 == 75.0, "変更は複製側のみ")
			_check(host.undo_edit() and _matches([2, 0, 1, 2]), "明るさだけ取り消す")
	await _restore()


# 切り取りと貼り付けの履歴を分け、Deleteが元の帯を削除しないことも確認する。
func _remove_one() -> void:
	if DisplayServer.get_name() != "headless":
		await _wipe_small_window()
	await _held(1, KEY_X, true)
	_check(_matches([0, 2]), "ワイプだけを切り取る")
	if _matches([0, 2]):
		await _held(0, KEY_V)
		_check(_matches([1, 0, 2]), "切り取ったワイプを貼り付ける")
		_check(host.undo_edit() and _matches([0, 2]), "貼り付けだけ取り消す")
	await _restore()
	await _held(2, KEY_DELETE)
	_check(_matches([0, 1]), "末尾の効果だけ削除")
	await _restore()


# 途中の見出しから最後までを一括で追加し、一度で取り消す。
func _copy_tail() -> void:
	var history := host.get_edit_history().duplicate(true)
	await _context_action(1, "以降をコピー")
	_check(host.shot == original and host.get_edit_history() == history, "以降をコピーしても作品を変更しない")
	await _context_action(0, "貼り付け")
	_check(_matches([1, 2, 0, 1, 2]), "ワイプと明るさ75を順番どおり挿入")
	await _restore()
	await _context_action(1, "以降を切り取り")
	_check(_matches([0]), "先頭の色調補正だけ残る")
	await _restore()


# 効果帯としての型が同じでも、カメラ専用と通常の画像効果を混ぜない。
func _camera() -> void:
	var data := original.duplicate(true)
	var shake := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(shake, "手ぶれ")
	data.tracks.append({"id":"camera","kind":"camera_control","layer":2,"start":0.0,
		"end":4.0,"properties":{},"attached_effects":[shake]})
	host.edit_shot(data)
	host.select_track(0)
	await _settle()
	var before := host.shot.duplicate(true)
	await _held(0, KEY_C)
	host.select_track(1)
	await _settle()
	await _held(0, KEY_V)
	_check(host.shot == before, "カメラに色調補正を貼らない")
	await _held(0, KEY_C)
	host.select_track(0)
	await _settle()
	await _held(1, KEY_V)
	_check(host.shot == before, "図形にカメラ専用の手ぶれを貼らない")


# ハンドラ直呼びではなく、三角の開閉と名前のドラッグを別々に通す。
func _drag_heading() -> void:
	var start := await _point(0)
	var button: Button = host._inspector.groups.attached_0.button
	var arrow := Vector2(button.global_position.x + 17, start.y)
	for closed in [true, false]:
		_mouse_at(arrow, MOUSE_BUTTON_LEFT, true)
		_mouse_at(arrow, MOUSE_BUTTON_LEFT, false)
		await _settle()
		_check(host._inspector.folded.get("attached_0", false) == closed, "三角だけで開閉")
	start = await _point(0)
	var next: Button = host._inspector.groups.attached_1.button
	var target := next.get_global_rect().get_center()
	_mouse_at(start, MOUSE_BUTTON_LEFT, true)
	var last := start
	for pos: Vector2 in [start + Vector2(0, 18), target]:
		var move := InputEventMouseMotion.new()
		move.position = pos
		move.global_position = pos
		move.relative = pos - last
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(move, true)
		last = pos
	_check(root.gui_is_dragging(), "見出しのドラッグ開始")
	_mouse_at(target, MOUSE_BUTTON_LEFT, false)
	await _settle()
	_check(_matches([1, 0, 2]), "見出しをドラッグしてワイプと入替")
	if _matches([1, 0, 2]):
		await _restore()
