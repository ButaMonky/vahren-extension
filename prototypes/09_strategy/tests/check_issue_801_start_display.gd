# 空の台本と時刻のある台本で、開始欄と目盛りを確かめる。
extends SceneTree

const EditorScene := preload("res://scenes/editor.tscn")
const Map := preload("res://scripts/battle_map.gd")
const Ruler := preload("res://scripts/editor/timeline_ruler.gd")
var _editor
var _tool
var _timeline
var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


# 通常の作者画面で、新規、条件の適用・解除、保存と再読込を通す。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var name := "gimmick-start-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var save_path := "user://" + name + ".work.json"
	var recent_path := "user://" + name + "-recent.json"
	_editor = EditorScene.instantiate()
	root.add_child(_editor)
	_editor.files.recent_path = recent_path
	await process_frame
	_editor._open_dict(_map())
	_editor.set_mode("gimmick")
	_tool = _editor.tools[_editor._tool_numbers.tool_gimmick]
	_timeline = _tool._timeline
	var new_event := _editor.find_child("GimmickEventNew", true, false) as Button
	if _check(new_event != null and new_event.is_visible_in_tree(), "作者の新規ボタンでイベントを作る"):
		new_event.pressed.emit()
		await process_frame
		await process_frame
		_check(_caption("戦闘開始から") and _start_slider().value == 0.0, "時刻指定の欄に開始の名前が出る")
		_check(_has_default_ruler(), "時刻のない新規台本は0〜30秒で開く")
		await _check_thunder()
		await _check_captions(save_path)
		await _check_short_timed_event()
	_editor.queue_free()
	await process_frame
	for path: String in [save_path, recent_path]:
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	print("地図イベントの開始表示　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 時間を持たない最初の帯を足し、手動で拡大してから全体へ戻す。
func _check_thunder() -> void:
	var menu: PopupMenu = _tool._add_track.get_popup()
	for index in menu.item_count:
		if menu.get_item_text(index).begins_with("雷鳴　"):
			menu.id_pressed.emit(menu.get_item_id(index))
			break
	await process_frame
	_check(_tool.tracks().size() == 1 and _tool.tracks()[0].type == "sound_each_lightning",
		"トラックの追加メニューから時間のない雷鳴を足す")
	_check(_has_default_ruler(), "雷鳴を1本入れても0〜30秒で表示する")
	var before: float = _timeline.px_per_sec
	_zoom_in()
	_check(_timeline.px_per_sec > before, "タイムラインをCtrl＋ホイールで拡大できる")
	var manual_zoom: float = _timeline.px_per_sec
	var original_size: Vector2 = _timeline.size
	_timeline.size = original_size + Vector2(120.0, 0.0)
	_check(not is_equal_approx(_timeline.size.x, original_size.x) and is_equal_approx(_timeline.px_per_sec, manual_zoom),
		"表示幅が変わっても手動で選んだ拡大率は維持する")
	_timeline.size = original_size
	_check(_fit() and _has_default_ruler(), "全体を表示すると時刻のない台本は0〜30秒へ戻る")


# 条件付きの台本は同じ待ち時間を保ったまま名前が変わる。
func _check_captions(save_path: String) -> void:
	var start := _start_slider()
	if not _check(start != null, "開始秒の数値欄を使う"):
		return
	start.value = 1.5
	_apply_condition("return unit_count() >= 1")
	await process_frame
	_check(_caption("条件成立から") and _start_slider().value == 1.5,
		"条件を適用すると発生条件からの待ち時間として表示する")
	var event_list := _editor.find_child("GimmickEventList", true, false) as ItemList
	event_list.select(0)
	event_list.item_selected.emit(0)
	await process_frame
	_check(_caption("戦闘開始から"), "条件がない別の台本に切り替えると戦闘開始の名前へ戻る")
	event_list.select(1)
	event_list.item_selected.emit(1)
	await process_frame
	_check(_caption("条件成立から"), "条件付きの台本を選び直しても名前が出る")
	if _check(_editor._save(save_path) and _editor._read_tab(save_path, false) >= 0, "作業地図を保存して開き直す"):
		_tool.select_event(1)
		await process_frame
		_check(_caption("条件成立から") and _start_slider().value == 1.5, "条件と開始秒を開き直して同じ名前で表示する")
		_apply_condition("")
		await process_frame
		_check(_caption("戦闘開始から") and _start_slider().value == 1.5, "条件を解除すると開始秒を保って名前が戻る")


# 短い時間付きの既存台本に切り替えると内容に合わせて表示する。
func _check_short_timed_event() -> void:
	var event_list := _editor.find_child("GimmickEventList", true, false) as ItemList
	event_list.select(0)
	event_list.item_selected.emit(0)
	await process_frame
	var extent: float = _timeline.x_to_t(_timeline.size.x - 18.0)
	_check(_fit() and is_equal_approx(extent, 2.0 * 1.05 + 0.1)
		and is_equal_approx(_timeline.x_to_t(_timeline.size.x - 18.0), extent),
		"終点のある短い台本の全体表示は内容に合わせる")


# 地図の検査を通る配置で、正の時刻を持つ既存台本を1本用意する。
func _map() -> Dictionary:
	var data := Map.blank_dict(24, 18)
	data.deploy = [
		{"name":"西の出撃","role":"attack","dir":"west","rect":[[1,3],[3,5]]},
		{"name":"東の守備","role":"defend","rect":[[19,13],[21,15]]},
	]
	data.gimmicks = ["short"]
	data.gimmick_scripts = {"short": {"name":"短い演出", "start":{"type":"time","t":0.0},
		"tracks":[{"type":"rain","keys":[[0.0,0.0],[2.0,0.5]]}]}}
	return data


# 開始ラベルが数値欄の接頭辞として描画領域を持つことを確認する。
func _caption(text: String) -> bool:
	var slider := _start_slider()
	if slider == null or not slider.is_visible_in_tree():
		return false
	var scale = slider.get("bar")
	var font_width := slider.get_theme_default_font().get_string_size(
		text, HORIZONTAL_ALIGNMENT_LEFT, -1, slider.get_theme_default_font_size()).x
	return slider.prefix == text and scale != null and scale.is_visible_in_tree() \
		and is_equal_approx(slider._label_bounds(slider._number_bounds()).size.x, font_width)


# イベント詳細の先頭の数値欄が開始秒を編集する。
func _start_slider() -> SpinBox:
	var title: Node = _editor.find_child("GimmickEventName", true, false)
	if title == null:
		return null
	var fields: Array[Node] = title.get_parent().find_children("*", "SpinBox", true, false)
	return fields[0] as SpinBox if not fields.is_empty() else null


# 適用ボタンを通し、編集中の台本の条件と表示を更新する。
func _apply_condition(lua: String) -> void:
	var field := _editor.find_child("GimmickTriggerLua", true, false) as CodeEdit
	field.text = lua
	var apply := _editor.find_child("GimmickTriggerApply", true, false) as Button
	apply.pressed.emit()


# 描画と同じ目盛りを調べ、初期範囲に秒の見出しが並ぶことを確かめる。
func _has_default_ruler() -> bool:
	var seconds: float = _timeline.x_to_t(_timeline.size.x - 18.0)
	var marks := Ruler.marks(0.0, seconds, _timeline.px_per_sec, _tool.battle_tick_rate())
	return seconds >= 30.0 and seconds < 32.0 and is_zero_approx(_timeline.scroll) \
		and marks.size() >= 3 and marks[0].text == "0秒" \
		and marks.any(func(mark: Dictionary) -> bool: return mark.text.ends_with("秒") and mark.at > 0.0)


# 表示中の「全体を表示」ボタンを使う。
func _fit() -> bool:
	for button: Button in _editor.find_children("*", "Button", true, false):
		if button.text == "全体を表示" and button.is_visible_in_tree():
			button.pressed.emit()
			return true
	return false


# 時間軸の直接入力へ1回の拡大操作を送る。
func _zoom_in() -> void:
	var wheel := InputEventMouseButton.new()
	wheel.position = Vector2(_timeline.size.x * 0.5, 10.0)
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	wheel.pressed = true
	wheel.ctrl_pressed = true
	_timeline._gui_input(wheel)


func _check(ok: bool, description: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		push_error(description)
	return ok
