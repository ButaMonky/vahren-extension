# キー入力で選択中の図形に効果を追加し、追加位置と履歴を確認する。
# 利用者のキー設定には保存せず、この試験のメモリ内だけで再割り当てする。
extends "res://tests/editor_issue_1645_effect_menus.gd"

const Keys := preload("res://scripts/strategy/cutscene_shortcuts.gd")
const POPUP := ^"StoryEffectKeyMenu"
var host: Board
var pointer: Vector2i


# ワイプ付きの図形から始め、既存の効果を変えないことを確認する。
func _run() -> void:
	var loaded := Keys._loaded
	var bindings := Keys._bindings
	var prefix := Order.prefix
	Order.prefix = "user://effect_key_%d_" % Time.get_ticks_usec()
	Keys._bindings = Keys.defaults()
	Keys._loaded = true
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
	var wipe := {"kind":"effect_band", "enabled":true}
	Board.Cuts.FilterObjects.initialize(wipe, "ワイプ")
	host.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[
		{"id":"circle", "kind":Board.Cuts.FRAME_CLIP, "layer":1, "start":0.0, "end":4.0,
		"figure":{"type":"円","rounded":false}, "properties":{"x":960.0,"y":540.0,"scale":1.0,"figure_size":100.0},
		"attached_effects":[wipe]}]})
	host.select_track(0)
	await _settle()
	var area := Rect2i(0, 0, 1920, 1080)
	var extent := Vector2i(260, 531)
	_check(Board.EffectMenu._position(Vector2i(1119,435), extent, area) == Vector2i(1119,435), "実機で下に開く座標")
	_check(Board.EffectMenu._position(Vector2i(770,829), extent, area) == Vector2i(770,298), "実機で上に開く座標")
	await _guards()
	await _add_effect()
	host._inspector.groups.attached_0.button.grab_focus()
	var from_panel := await _key_at(root, Vector2(350,170), KEY_E)
	_check(from_panel != null and from_panel.visible, "設定欄の見出しからもEを受け取る")
	if from_panel != null:
		from_panel.hide()
		await _settle()
	await _remap()
	await _detached()
	await _gestures()
	await _unrelated_gesture_flags()
	await _unrelated_guide_marquee()
	host.free()
	Keys._bindings = bindings
	Keys._loaded = loaded
	Order.prefix = prefix
	print("効果追加キー 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


# OSのポインターに触れず、操作した窓へ移動とキーを送る。
func _key_at(window: Window, point: Vector2, code: Key, modifiers := 0) -> PopupMenu:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	window.push_input(motion, true)
	# 実機も疑似移動とは無関係に、キーを押した瞬間のOSの位置に開く。
	pointer = Vector2i(window.get_mouse_position()) if window.gui_embed_subwindows else DisplayServer.mouse_get_position()
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = code
		key.physical_keycode = code
		key.pressed = down
		key.shift_pressed = (modifiers & KEY_MASK_SHIFT) != 0
		key.ctrl_pressed = (modifiers & KEY_MASK_CTRL) != 0
		key.alt_pressed = (modifiers & KEY_MASK_ALT) != 0
		if code == KEY_E and modifiers == 0 and down:
			key.unicode = 101
		window.push_input(key, true)
	await _settle()
	return window.get_node_or_null(POPUP) as PopupMenu


# 修飾時などの無効な操作が後続の試験に影響しないよう、誤って開いた窓を閉じる。
func _blocked(label: String, modifiers := 0) -> void:
	var menu := await _key_at(root, Vector2(220,180), KEY_E, modifiers)
	_check(menu == null or not menu.visible, label)
	if menu != null:
		menu.hide()
		await _settle()


# 未選択と鍵付きでは編集メニュー側も有効にならない。文字欄は入力を優先。
func _guards() -> void:
	var bar := host.find_child("StoryMainMenu", true, false)
	var edit := (bar.get_child(1) as MenuButton).get_popup()
	host.select_track(-1)
	host._timeline.grab_focus()
	_check(_disabled(edit, FILTER), "選択なしの編集メニュー")
	await _blocked("未選択")
	host.select_track(0)
	host._timeline.grab_focus()
	var track := host._current()
	track.locked = true
	_check(_disabled(edit, FILTER), "鍵付きの編集メニュー")
	await _blocked("鍵付き")
	track.erase("locked")
	_check(not _disabled(edit, FILTER), "選択中の編集メニュー")
	_choose(edit, FILTER)
	await _settle()
	var top := root.get_node_or_null(POPUP) as PopupMenu
	_check(top != null and top.visible and top.item_count == 15, "上部の編集メニューからも同じ15分類")
	if top != null:
		top.hide()
		await _settle()
	host._timeline.grab_focus()
	var before := host.shot.duplicate(true)
	for mask: int in [KEY_MASK_SHIFT, KEY_MASK_CTRL, KEY_MASK_ALT]:
		await _blocked("修飾キー付き " + str(mask), mask)
	var field := LineEdit.new()
	host.add_child(field)
	field.grab_focus()
	await _blocked("文字入力中")
	_check(field.text == "e", "文字欄にeが入る")
	field.free()
	_check(host.shot == before and not host.can_undo_edit(), "キーを抑止したときは履歴を増やさない")


# キーを押す直前のポインター、または上側・端に寄せた位置に開く。
func _position(menu: PopupMenu, window: Window) -> void:
	var bounds := Rect2i(window.get_visible_rect()) if window.gui_embed_subwindows else DisplayServer.screen_get_usable_rect(window.current_screen)
	if not window.gui_embed_subwindows:
		var screen := DisplayServer.get_screen_from_rect(Rect2i(pointer, Vector2i.ONE))
		if screen >= 0:
			bounds = DisplayServer.screen_get_usable_rect(screen)
	var expected := pointer
	if pointer.y + menu.size.y > bounds.end.y and pointer.y - menu.size.y >= bounds.position.y:
		expected.y -= menu.size.y
	expected = expected.clamp(bounds.position, (bounds.end - menu.size).max(bounds.position))
	print("操作元 ", window.name, " ポインター ", pointer, " 開始 ", menu.position, " 寸法 ", menu.size, " 領域 ", bounds)
	_check(menu.get_parent() == window and menu.position.distance_to(expected) <= 2.0,
		"操作元と同じ窓のポインター位置 実測%s 期待%s" % [menu.position, expected])


# Eで開いた実メニューを展開し、色調整からグラデーションを選択する。
func _add_effect() -> void:
	var before := host.shot.duplicate(true)
	host._timeline.grab_focus()
	var point := Vector2(430, 225)
	var menu := await _key_at(root, point, KEY_E)
	_check(menu != null and menu.visible and menu.item_count == 15, "Eで図形用15分類")
	if menu == null:
		return
	_position(menu, root)
	var colors := await _expand(menu, "色調整")
	print("色調整 ", colors.position, " 寸法 ", colors.size)
	_check(menu.size == Vector2i(260,531) and colors.size == Vector2i(261,251), "実機と同寸の親と子")
	var path := OS.get_environment("EFFECT_KEY_PNG")
	if not path.is_empty():
		_check(root.get_texture().get_image().save_png(path) == OK, "色調整の階層を撮影")
	_choose(colors, "グラデーション")
	menu.hide()
	await _settle()
	var effects: Array = host._current().attached_effects
	_check(effects.size() == 2 and effects[0] == before.tracks[0].attached_effects[0] and effects[1].filter_name == "グラデーション", "ワイプの後ろに追加")
	_check(host.shot.tracks.size() == 1 and host.selected == 0 and Board.Cuts.validate(host.shot).is_empty(), "図形の帯を維持")
	_check(host.undo_edit() and host.shot == before, "一度で元のワイプに戻す")
	await _settle()


# 旧キーは止まり、新しいキーで同じ効果メニューが開く。
func _remap() -> void:
	_check(Keys.defaults().get(FILTER, []) == ["E", ""], "Eの標準割当")
	Keys._bindings[FILTER] = ["F8", ""]
	host._timeline.grab_focus()
	await _blocked("再割当後のE")
	var menu := await _key_at(root, Vector2(290,190), KEY_F8)
	_check(menu != null and menu.visible and menu.item_count == 15, "F8へ再割当")
	if menu != null:
		menu.hide()
		await _settle()
	Keys._bindings = Keys.defaults()


# レイヤー編集を独立させ、親窓に誤って出ないことも調べる。
func _detached() -> void:
	host._panel_layout._detach("timeline")
	await _settle()
	var window := host._timeline.get_window()
	_check(window != root, "レイヤー編集を分離")
	if window == root:
		return
	window.position = root.position + Vector2i(140,100)
	window.size = Vector2i(920, 560)
	await _settle()
	host._timeline.grab_focus()
	var point := Vector2(260, 90)
	var menu := await _key_at(window, point, KEY_E)
	_check(menu != null and menu.visible and root.get_node_or_null(POPUP) == null, "分離元には開かない")
	if menu != null:
		_position(menu, window)
		menu.hide()
		await _settle()
	window.gui_embed_subwindows = false
	host._timeline.grab_focus()
	menu = await _key_at(window, point, KEY_E)
	_check(menu != null and menu.visible and not menu.is_embedded(), "分離窓のネイティブ表示")
	if menu != null:
		_position(menu, window)
		menu.hide()
		await _settle()
	host._panel_layout._integrate("timeline")
	await _settle()


# 通常入力と同じ位置、ボタン、保持状態を送る。
func _gesture_mouse(at: Vector2, down: bool, motion: bool, ctrl := false) -> void:
	var event: InputEventMouse
	if motion:
		event = InputEventMouseMotion.new()
	else:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = down
		event = button
	event.position = at
	event.global_position = at
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	event.ctrl_pressed = ctrl
	root.push_input(event, true)


# 保持中のポインターは動かさず、キーの押下と解放だけを送る。
func _gesture_key(code: Key, modifiers := 0) -> void:
	for down: bool in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		event.ctrl_pressed = (modifiers & KEY_MASK_CTRL) != 0
		event.shift_pressed = (modifiers & KEY_MASK_SHIFT) != 0
		event.alt_pressed = (modifiers & KEY_MASK_ALT) != 0
		root.push_input(event, true)


# 既定と再割当で、操作中の押下を止め、解放後に同じキーを使えることを確認する。
func _gestures() -> void:
	var origin := host.shot.duplicate(true)
	for assigned: int in [KEY_E, KEY_F8, KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_F8, KEY_MASK_ALT | KEY_F8]:
		var code := (assigned & KEY_CODE_MASK) as Key
		var modifiers := assigned & (KEY_MASK_CTRL | KEY_MASK_SHIFT | KEY_MASK_ALT)
		Keys._bindings[FILTER] = [OS.get_keycode_string(assigned), ""]
		for on_line: bool in [true, false]:
			host.edit_shot(origin.duplicate(true))
			host.select_track(0)
			host.seek(1.0)
			await _settle()
			var line: Control = host._timeline
			var guide: Control = host._object_guide
			var part := "帯" if on_line else "プレビュー"
			var label := part + " " + OS.get_keycode_string(assigned)
			var initial := host.shot.duplicate(true)
			var initial_history: int = host.get_edit_history().position
			var target: Control = line if on_line else guide
			var local: Vector2 = line._band_rect(host._current(), line.HEADER).get_center()
			if not on_line:
				var item: Dictionary = guide._item("circle")
				_check(item.has("quad"), label + "の図形")
				if not item.has("quad"):
					continue
				var quad: PackedVector2Array = item.quad
				local = quad[0].lerp(quad[2], 0.38)
			var at := target.get_global_transform_with_canvas() * local
			_gesture_mouse(at, false, true)
			await _settle()
			_gesture_mouse(at, true, false)
			await _settle()
			var held: bool = not line._band_id.is_empty() if on_line else not guide._drag.is_empty()
			_check(held and root.gui_get_focus_owner() == target, label + "で実ドラッグ中")
			if not held:
				_gesture_mouse(at, false, false)
				continue
			var end := at + Vector2(20, 0)
			_gesture_mouse(end, true, true)
			await _settle()
			var pose := host.shot.duplicate(true)
			var history: Dictionary = host.get_edit_history().duplicate(true)
			_gesture_key(code, modifiers)
			await _settle()
			var menu := root.get_node_or_null(POPUP) as PopupMenu
			_check(menu == null or not menu.visible, label + "操作中にメニューを開かない")
			_check(host.shot == pose and host.get_edit_history() == history, label + "のキーで作品と履歴を変えない")
			if menu != null:
				menu.hide()
				await _settle()
			_gesture_mouse(end, false, false)
			await _settle()
			_check(line._band_id.is_empty() if on_line else guide._drag.is_empty(), label + "の解放で操作終了")
			_check(host.shot != initial and host.get_edit_history().position == initial_history + 1,
				label + "のドラッグを1回だけ履歴に記録")
			target.grab_focus()
			_gesture_key(code, modifiers)
			await _settle()
			menu = root.get_node_or_null(POPUP) as PopupMenu
			_check(menu != null and menu.visible, label + "解放後に開く")
			if menu != null:
				menu.hide()
				await _settle()
			_check(host.can_undo_edit() and host.undo_edit() and host.shot == initial, label + "を1回の取消で復元")
			await _settle()
	Keys._bindings = Keys.defaults()

# ほかの操作の内部状態は1種類ずつ立て、従来のキー経路を狭めないことだけを確認する。
# 合成した状態であり、各操作そのものを始動する試験ではない。
func _unrelated_gesture_flags() -> void:
	host.select_track(0)
	var line: Control = host._timeline
	line.grab_focus()
	var before := host.shot.duplicate(true)
	var history := host.get_edit_history().duplicate(true)
	var flags := {&"dragging": true, &"marker_drag": 0, &"_order_drag": true, &"_key_range_start": 0.0}
	for property: StringName in flags:
		var initial: Variant = line.get(property)
		line.set(property, flags[property])
		_gesture_key(KEY_E)
		await _settle()
		var menu := root.get_node_or_null(POPUP) as PopupMenu
		var opened := menu != null and menu.visible
		# 行の並び替えだけは既存のレイヤー欄がキーを先に受け取る。
		_check(opened == (property != &"_order_drag") and line.get(property) == flags[property],
			"従来の入力経路を維持 " + property)
		if menu != null:
			menu.hide()
			await _settle()
		var key := InputEventKey.new()
		key.keycode = KEY_E
		key.pressed = true
		var handled := Board.EffectMenu.shortcut(host, key, root)
		await _settle()
		menu = root.get_node_or_null(POPUP) as PopupMenu
		_check(handled and menu != null and menu.visible, "対象外を効果キーで止めない " + property)
		_check(host.shot == before and host.get_edit_history() == history, "作品と履歴を維持 " + property)
		line.set(property, initial)
		if menu != null:
			menu.hide()
			await _settle()


# An ordinary additive marquee still uses the pre-existing effect key route.
func _unrelated_guide_marquee() -> void:
	host.select_track(0)
	host.seek(1.0)
	await _settle()
	var guide: Control = host._object_guide
	var local := Vector2.INF
	for fraction: Vector2 in [Vector2(0.15,0.15), Vector2(0.85,0.15), Vector2(0.15,0.85), Vector2(0.85,0.85)]:
		var start: Vector2 = guide.size * fraction
		var end: Vector2 = start + Vector2(6,4)
		if Rect2(Vector2.ZERO, guide.size).has_point(end) and guide.hit_test(start).is_empty() \
				and guide._anchor_at(start).is_empty() and guide.hit_test(end).is_empty():
			local = start
			break
	var available: bool = local.is_finite() and guide.is_visible_in_tree() and host._current().get("id") == "circle"
	_check(available, "選択した図形とは別の空白を指定できる")
	if not available:
		return
	var before: Dictionary = host.shot.duplicate(true)
	var history: Dictionary = host.get_edit_history().duplicate(true)
	var selected_before: PackedStringArray = guide.selected.duplicate()
	var transform := guide.get_global_transform_with_canvas()
	var start_in_root := transform * local
	var end_local := local + Vector2(6,4)
	var end_in_root := transform * end_local
	_gesture_mouse(start_in_root, false, true, true)
	await _settle()
	_gesture_mouse(start_in_root, true, false, true)
	await _settle()
	_gesture_mouse(end_in_root, true, true, true)
	await _settle()
	var held: bool = guide._drag.get("mode") == "marquee" and guide._drag.get("add", false) \
		and guide._drag.get("cursor", Vector2.INF).is_equal_approx(end_local) \
		and not selected_before.is_empty() and guide.selected == selected_before and root.gui_get_focus_owner() == guide
	_check(held, "選択を保ったまま空白からCtrl囲みが実際に移動する")
	if held:
		_gesture_key(KEY_E)
		await _settle()
		var menu := root.get_node_or_null(POPUP) as PopupMenu
		_check(menu != null and menu.visible, "空白Ctrl囲みでは既存のEメニューを止めない")
		_check(guide.selected == selected_before and host._current().get("id") == "circle" \
			and host.shot == before and host.get_edit_history() == history, "Eを押しても選択・作品・履歴を変えない")
		if menu != null:
			menu.hide()
			await _settle()
	_gesture_mouse(end_in_root, false, false, true)
	await _settle()
	if not guide._drag.is_empty():
		# State cleanup is not counted as proof that original native capture released.
		guide.finish_gesture()
