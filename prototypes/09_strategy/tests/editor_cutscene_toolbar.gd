# 演出の操作帯を開き、再生・キーと追加の操作を同じ窓で確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/cutscene_editor.gd")
const Loader := preload("res://scripts/data_loader.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var narrow := "--narrow" in OS.get_cmdline_user_args()
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1366, 768) if narrow else Vector2i(1920, 1080)
	var work := Editor.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var project: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	work.edit_shot(project.events[0].nodes[0].shot, project, "intro", "opening")
	await _settle()
	var menu := work.find_child("StoryMainMenu", true, false)
	menu.actions["補助操作バーを表示"].call()
	await _settle()
	var previous := work.find_child("StoryFramePrevious", true, false) as Button
	var next := work.find_child("StoryFrameNext", true, false) as Button
	var add := work.find_child("StoryToolbarAddKey", true, false) as Button
	var key_toggle := work.find_child("StoryKeyOptions", true, false) as Button
	var marker_toggle := work.find_child("StoryMarkerOptions", true, false) as Button
	_check(previous != null and next != null and add != null and key_toggle != null and marker_toggle != null,
		"コマ送り・キー追加・キーと目印の追加操作は名前から見つかる")
	if _failed == 0:
		await _exercise(work, previous, next, add, key_toggle, marker_toggle)
	if _failed == 0:
		await _aviutl_shortcuts(work)
	work.queue_free()
	await process_frame
	print("演出の操作帯　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 通常表示と小窓の実際の位置を使い、入力して作品の値を確かめる。
func _exercise(work, previous: Button, next: Button, add: Button, key_toggle: Button, marker_toggle: Button) -> void:
	var key_panel := work.find_child("StoryKeyOptionsPopup", true, false) as PopupPanel
	var marker_panel := work.find_child("StoryMarkerOptionsPopup", true, false) as PopupPanel
	_check(key_panel != null and marker_panel != null and not key_panel.visible and not marker_panel.visible,
		"通常の操作帯に目印の編集項目とキーの伸縮欄を広げない")
	var view_width := root.get_visible_rect().size.x
	var timeline_bar := marker_toggle.get_parent() as Control
	_check(timeline_bar.get_global_rect().end.x <= view_width, "操作帯全体が画面の幅内にある")
	work.seek(0.0)
	_check(previous.disabled and previous.tooltip_text.contains("先頭"), "先頭で前に進めない理由が見える")
	_click(next)
	await _settle()
	_check(is_equal_approx(work.time, 1.0 / 60.0), "ボタンで1コマだけ先へ")
	_click(previous)
	await _settle()
	_check(is_zero_approx(work.time), "ボタンで1コマだけ戻る")
	work._timeline.grab_focus()
	_key(KEY_PAGEDOWN)
	await _settle()
	_check(is_equal_approx(work.time, 5.0 / 60.0), "タイムラインのPage Downで5コマ進む")
	_key(KEY_PAGEUP)
	await _settle()
	_check(is_zero_approx(work.time), "タイムラインのPage Upで5コマ戻る")
	# タイムラインを選んだまま Space で再生・停止。
	_key(KEY_SPACE)
	await _settle()
	_check(work._playing, "タイムラインのSpaceで再生を始める")
	_check(work._play.tooltip_text.contains("Space"), "再生ボタンの説明にSpaceの案内がある")
	_key(KEY_SPACE)
	await _settle()
	_check(not work._playing, "もう一度Spaceで停止する")
	work.seek(0.0)
	work._select_display(1)
	await _settle()
	_check(timeline_bar.get_global_rect().end.x <= view_width, "項目のキー表示でも操作帯全体が画面内にある")
	work._select_display(0)
	work.select_track(1)
	work.seek(0.35)
	await _settle()
	_check(not add.disabled, "帯の中でキーを追加できる")
	var before: int = work.get_edit_history().position
	_click(add)
	await _settle()
	_check(work.get_edit_history().position == before + 1 and work.selected_key >= 0, "操作帯から選んだ項目にキーを打てる")
	var undo := work.find_child("StoryHistoryUndo", true, false) as Button
	_click(undo)
	await _settle()
	_check(work.get_edit_history().position == before, "再生の隣にある履歴でキー追加を一回戻せる")
	var copy := work.find_child("StoryKeyCopy", true, false) as Button
	var paste := work.find_child("StoryKeyPaste", true, false) as Button
	_check(copy.disabled and copy.tooltip_text.contains("選"), "キーを選ぶ前はコピーの理由を読める")
	_check(paste.disabled and paste.tooltip_text.contains("コピー"), "コピー前は貼り付けできない理由を読める")
	_click(add)
	await _settle()
	var track: Dictionary = work.shot.tracks[work.selected]
	var channel: String = work.channel
	var key: Array = track.keys[channel][work.selected_key]
	work._select_key_ref([track.id, channel, float(key[0])], false)
	await _settle()
	_click(copy)
	await _settle()
	var count: int = track.keys[channel].size()
	work.seek(0.49)
	_click(paste)
	await _settle()
	_check(work.shot.tracks[work.selected].keys[channel].size() == count + 1,
		"コピーと貼るを同じ操作帯で見つけ、元と同じ項目にキーを貼れる")
	_click(key_toggle)
	await _settle()
	_check(key_panel.visible, "追加のキー操作はボタンから開く")
	var stretch := work.find_child("StoryKeyStretch", true, false) as Button
	_check(stretch.is_visible_in_tree() and stretch.disabled and stretch.tooltip_text.contains("2"),
		"伸縮を開くと必要なキーの個数が分かる")
	key_panel.hide()
	await _settle()
	_click(marker_toggle)
	await _settle()
	_check(marker_panel.visible, "目印の操作はボタンから開く")
	var marker_add := work.find_child("TimelineMarkerAdd", true, false) as Button
	var marker_count: int = work.shot.get("markers", []).size()
	_click(marker_add)
	await _settle()
	_check(work.shot.get("markers", []).size() == marker_count + 1, "開いた目印の欄から再生位置に追加できる")
	marker_panel.hide()
	await _settle()
	var capture := OS.get_environment("VAHREN_CUTSCENE_TOOLBAR_SHOT")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		_check(root.get_texture().get_image().save_png(capture) == OK, "操作帯の実画面を記録する")


# キーを実際の窓へ送り、タイムラインにフォーカスがある間だけ編集する。
func _aviutl_shortcuts(work: Control) -> void:
	work.pause()
	work._timeline.grab_focus()
	_key(KEY_END)
	_check(is_equal_approx(work.time, float(work.shot.duration)), "Endで演出の末尾へ")
	_key(KEY_HOME)
	_check(is_zero_approx(work.time), "Homeで演出の先頭へ")
	_key(KEY_RIGHT)
	_check(is_equal_approx(work.time, 1.0 / 60.0), "右で1コマ進む")
	_key(KEY_LEFT)
	_check(is_zero_approx(work.time), "左で1コマ戻る")
	_key(KEY_SPACE, true)
	_check(work._playing, "Ctrl+Spaceで下見を始める")
	_key(KEY_SPACE, true)
	_check(not work._playing, "Ctrl+Spaceで下見を一時停止する")
	work.select_track(1)
	work.seek(0.61)
	var unchanged: Dictionary = work.shot.duplicate(true)
	var original_keys: Dictionary = work._current().get("keys", {}).duplicate(true)
	_key(KEY_P)
	var after: Dictionary = work.shot.duplicate(true)
	var points: Array = work._current().get("midpoints", [])
	var origin := float(work._current().get("key_start", work._current().start))
	_check(points.size()==1 and is_equal_approx(origin+float(points[0]),0.6), "Pで表示中のコマに中間点を追加")
	_check(work._current().get("keys", {}) == original_keys, "位置などのキーはそのまま")
	_key(KEY_P)
	_check(work.shot == after, "同じコマへの重複追加を防ぐ")
	_key(KEY_P, false, true)
	_check(work.shot == unchanged, "Shift+Pで現在の中間点を消す")
	_key(KEY_Z, true)
	_check(work.shot == after, "Ctrl+Zで中間点を復元")
	_key(KEY_Z, true, true)
	_check(work.shot == unchanged, "Ctrl+Shift+Zで中間点削除をやり直せる")
	var input := LineEdit.new()
	work.add_child(input)
	input.grab_focus()
	_key(KEY_S, false, false, false, 115)
	_key(KEY_P, false, false, false, 112)
	_key(KEY_P, false, true, false, 80)
	_check(work.shot == unchanged and input.text == "spP", "文字入力を通し、帯やキーは編集しない")
	input.free()
	work._timeline.grab_focus()
	_key(KEY_P)
	work.selected_key = -1
	_key(KEY_P, false, true)
	_check(work.shot == unchanged, "項目の選択とは独立に中間点を消す")
	work._current().locked = true
	var locked: Dictionary = work.shot.duplicate(true)
	_key(KEY_P)
	_key(KEY_P, false, true)
	_key(KEY_S)
	_check(work.shot == locked, "鍵をかけた帯は中間点編集と分割を受け付けない")
	work._current().erase("locked")
	work._timeline._band_id = String(work._current().id)
	_key(KEY_P)
	_key(KEY_S)
	work._timeline._band_id = ""
	_check(work.shot == unchanged, "帯のドラッグ中にはショートカットで中間点追加や分割をしない")
	work._select_display(1)
	work._timeline.grab_focus()
	_key(KEY_P)
	_check(work.shot != unchanged and not work._current().has("midpoints"), "別のキー表示では既存の項目キーを追加")
	_key(KEY_P, false, true)
	_check(work.shot == unchanged, "別表示のShift+Pは選択キーだけを削除")
	work._select_display(0)
	work._timeline.grab_focus()
	_check_fractional_key(work)
	var bands: int = work.shot.tracks.size()
	_key(KEY_S, false, false, true)
	_check(work.shot.tracks.size() == bands, "キーリピートで帯を分割しない")
	_key(KEY_S)
	_check(work.shot.tracks.size() == bands + 1, "Sで選んだ帯を再生位置で分割する")
	await _settle()


# ファイルから読んだミリ秒未満のキーでも、隣のキーと取り違えない。
func _check_fractional_key(work: Control) -> void:
	var track: Dictionary = work._current()
	var keys: Array = track.keys[work.channel]
	var origin := float(track.get("key_start", track.start))
	var first := [0.6125 - origin, 1.0, "linear"]
	var neighbor := [0.613 - origin, 1.0, "linear"]
	keys.append_array([first, neighbor])
	keys.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	work.seek(0.6125)
	work.selected_key = -1
	_key(KEY_P, false, true)
	_check(keys.has(first) and keys.has(neighbor), "中間点のない位置でShift+Pを押しても小数時刻のキーを消さない")
	keys.erase(first)
	keys.erase(neighbor)
	work.seek(0.61)


# 画面の座標をルート窓または小窓へ届け、通常のクリックと同じ入力経路を通す。
func _click(button: Control) -> void:
	var window := button.get_window()
	var point := button.get_global_transform_with_canvas() * (button.size * 0.5)
	if window != root and window.is_embedded():
		point += Vector2(window.position)
		window = root
	var motion := InputEventMouseMotion.new()
	motion.position = point
	window.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = point
		event.global_position = point
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		window.push_input(event, true)


# タイムラインへ届いたキーだけで移動する。
func _key(code: Key, ctrl := false, shift := false, repeat := false, character := 0) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.unicode = character
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.echo = repeat
	event.pressed = true
	root.push_input(event, true)


func _settle() -> void:
	for i in 4:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
