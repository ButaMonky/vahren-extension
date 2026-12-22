# 「スクリプト制御」の頭書きが右パネルの欄になる所の試験（#2673 段階5c）。
# 帯に付けた効果と単独の効果帯の欄、値の保存と下見・取り消し、文の打ち替え、施錠、既定に戻す、区切り、右クリックを調べる。
extends SceneTree

# 編集画面を最初に読む（ほかを先に読むと、終了時に資源が残った知らせが出る）。
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Motion := preload("res://scripts/strategy/cutscene_object_motion_effects.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

const TITLE := "スクリプト制御"
const SOURCE := """--information:これは説明
--track@vx:指定::X移動,-100,100,1,1,止まる
--track@size:大きさ,0,10,0.5
--check@on:有効,0
--check@flag:旗,true
--select@dir:向き=1,右=1,左=-1
--color@col:色A,0xff0000
--color@back:背景色,nil
--color@glass:透ける色,0x80112233,alpha
--color:0x00ff00
--check0:旧チェック,0
--track0:旧つまみ,0,100,3
obj.ox = vx * dir + obj.track0 + (on == 1 and 1000 or 0) + (col == 255 and 10000 or 0) + (back == nil and 0 or 100000)"""
const BLOCKS := """@一
--track@t:一のつまみ,0,100,1
obj.ox = t
@二
--track@t:二のつまみ,0,100,2
--check@c:二のチェック,0
obj.ox = t * 10"""

var passed := 0
var failed := 0
var host: Board


func _initialize() -> void:
	_run.call_deferred()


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
	await _settle()
	await _fields(true)
	await _fields(false)
	await _values(true)
	await _values(false)
	await _drag_history()
	await _retype()
	await _no_header_and_lock()
	await _reset_and_blocks()
	await _limits()
	await _attached_frame()
	host.free()
	print("結果: 成功 %d / 失敗 %d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)


func _settle() -> void:
	for i in 4:
		await process_frame


func _effect(source: String, saved: Variant = null) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = source
	if saved != null:
		item["script_values"] = saved
	return item


# 帯に付けた効果（attached）か、単独の効果帯を持つ作品を開いて選ぶ。
func _open(source: String, attached: bool, saved: Variant = null) -> void:
	var word := {"id": "word", "kind": "text", "layer": 1, "start": 0.0, "end": 4.0,
		"properties": {"x": 960.0, "y": 540.0, "text": "霧"}}
	var tracks := [word]
	if attached:
		word["attached_effects"] = [_effect(source, saved)]
	else:
		var band := _effect(source, saved)
		band.merge({"id": "band", "start": 0.0, "end": 4.0, "layer": 2}, true)
		tracks.append(band)
	host.edit_shot({"duration": 4.0, "layer_order": "free", "tracks": tracks})
	host.select_track(0 if attached else 1)
	host.seek(1.0)
	await _settle()


func _item(attached: bool) -> Dictionary:
	return host.shot.tracks[0].attached_effects[0] if attached else host.shot.tracks[1]


func _group(attached: bool) -> String:
	return "attached_0" if attached else "object"


func _find(name: String) -> Node:
	return host._fields.find_child(name, true, false)


func _part(attached: bool, name: String) -> Control:
	return _find("StoryScript_%s_%s" % [_group(attached), name]) as Control


func _box(attached: bool) -> Control:
	return _find("StoryScriptSettings_" + _group(attached)) as Control


func _body(attached: bool) -> TextEdit:
	return _find("StoryFilter_%sスクリプト" % ("attached_0_" if attached else "")) as TextEdit


func _reset_button(attached: bool) -> Button:
	return _find("StoryScriptReset_" + _group(attached)) as Button


# 行の名前の欄の文字。
func _caption(attached: bool, name: String) -> String:
	var node: Node = _part(attached, name)
	while node != null and not (node is HBoxContainer and node.get_child_count() == 4 and node.get_child(1) is Button):
		node = node.get_parent()
	return "" if node == null else (node.get_child(1) as Button).text


# 下見で使う姿勢の x（効果を順に掛けた結果）。
func _x(attached: bool) -> float:
	var shot: Dictionary = host.shot
	var pose := {"x": 960.0, "y": 540.0}
	var found := Cuts._band_effects(shot, 1.0, 4.0, {}, [])
	Motion.apply("text", shot.tracks[0], pose, 1.0, 4.0, found.get("word", []), shot)
	return pose.x - 960.0


func _fields(attached: bool) -> void:
	var tag := "付けた効果" if attached else "効果帯"
	await _open(SOURCE, attached)
	var before := host.shot.duplicate(true)
	_check(_box(attached) != null and _box(attached).is_visible_in_tree(), tag + " 欄の入れ物")
	for name: String in ["vx", "size", "on", "flag", "dir", "col", "back", "glass", "color", "check0", "track0"]:
		_check(_part(attached, name) != null and _part(attached, name).is_visible_in_tree(), tag + " 欄 " + name)
	for pair: Array in [["vx", "X移動"], ["size", "大きさ"], ["dir", "向き"], ["col", "色A"], ["back", "背景色"],
			["color", "色"], ["track0", "旧つまみ"]]:
		_check(_caption(attached, pair[0]) == pair[1], "%s 項目名 %s: %s" % [tag, pair[0], _caption(attached, pair[0])])
	_check((_part(attached, "on") as CheckBox).text == "有効", tag + " チェックの名前")
	_check(not (_part(attached, "on") as CheckBox).button_pressed and (_part(attached, "flag") as CheckBox).button_pressed,
		tag + " チェックの既定")
	var size := _part(attached, "size") as SpinBox
	_check(size.min_value == 0.0 and size.max_value == 10.0 and size.value == 0.5 and is_equal_approx(size.step, 0.1),
		tag + " つまみの範囲と刻み")
	var picker := _part(attached, "dir") as OptionButton
	_check(picker.item_count == 2 and picker.selected == 0 and picker.get_item_text(1) == "左", tag + " 選択欄")
	_check(_part(attached, "col").get("code") == "#ff0000", tag + " 色の既定")
	_check(_part(attached, "back").get("code") == "" and (_part(attached, "back_unset") as CheckBox).button_pressed,
		tag + " 未指定の色")
	_check(_part(attached, "col_unset") == null, tag + " 未指定が無い色にはチェックを出さない")
	_check((_part(attached, "glass_alpha") as SpinBox).value == 128.0 and _part(attached, "glass").get("code") == "#112233",
		tag + " 不透明度の欄")
	_check(_box(attached).get_child(0) is Label and (_box(attached).get_child(0) as Label).text == "これは説明", tag + " 説明の行")
	_check(_reset_button(attached) != null and not _reset_button(attached).visible, tag + " 保存が無いと戻すボタンは出ない")
	_check(host.shot == before and not host.can_undo_edit(), tag + " 欄を作るだけでは作品が変わらない")


# 欄を変えると保存され、下見の姿勢が変わり、元に戻す・やり直すで値と欄が戻る。
func _values(attached: bool) -> void:
	var tag := "付けた効果" if attached else "効果帯"
	await _open(SOURCE, attached)
	var original := host.shot.duplicate(true)
	_check(_x(attached) == 1.0 + 3.0, tag + " 既定の姿勢 %s" % _x(attached))
	(_part(attached, "vx") as SpinBox).value = 5.0
	await _settle()
	_check(_item(attached).get("script_values") == {"vx": 5.0} and _x(attached) == 8.0, tag + " つまみ")
	_check(_reset_button(attached).visible, tag + " 戻すボタンが出る")
	(_part(attached, "on") as CheckBox).button_pressed = true
	await _settle()
	_check(_item(attached).script_values.get("on") == true and _x(attached) == 1008.0, tag + " チェック")
	(_part(attached, "dir") as OptionButton).item_selected.emit(1)
	await _settle()
	_check(_item(attached).script_values.get("dir") == -1 and _x(attached) == -5.0 + 3.0 + 1000.0, tag + " 選択")
	var row := _part(attached, "col")
	var source := row.find_children("*", "ColorPickerButton", true, false)[0] as ColorPickerButton
	source.color_changed.emit(Color.BLUE)
	await _settle()
	_check(_item(attached).script_values.get("col") == 255 and _part(attached, "col").get("code") == "#0000ff"
		and _x(attached) == 11000.0 - 2.0, tag + " 色 %s" % _x(attached))
	(_part(attached, "back_unset") as CheckBox).button_pressed = false
	await _settle()
	_check(_item(attached).script_values.get("back") == 16777215 and _part(attached, "back").get("code") == "#ffffff",
		tag + " 未指定を外すと色が入る")
	(_part(attached, "back_unset") as CheckBox).button_pressed = true
	await _settle()
	_check(_item(attached).script_values.has("back") and _item(attached).script_values.back == null
		and _part(attached, "back").get("code") == "", tag + " 未指定は null")
	var back_source := _part(attached, "back").find_children("*", "ColorPickerButton", true, false)[0] as ColorPickerButton
	_check(back_source.color != Color.WHITE, tag + " 未指定の時に白を選んでも変わったと分かる")
	(_part(attached, "glass_alpha") as SpinBox).value = 255.0
	await _settle()
	_check(_item(attached).script_values.get("glass") == 0xff112233, tag + " 不透明度")
	(_part(attached, "track0") as SpinBox).value = 7.0
	(_part(attached, "check0") as CheckBox).button_pressed = true
	await _settle()
	_check(_item(attached).script_values.get("track0") == 7.0 and _item(attached).script_values.get("check0") == true,
		tag + " 旧形式")
	_check(Cuts.validate(host.shot).is_empty(), tag + " 作品の検査")
	var changed := host.shot.duplicate(true)
	var count: int = host.get_edit_history().position
	_check(count == 9, tag + " 変更1回で履歴1件 %d" % count)
	for i in count:
		host.undo_edit()
	await _settle()
	_check(host.shot == original and not _item(attached).has("script_values"), tag + " 全部取り消す")
	_check((_part(attached, "vx") as SpinBox).value == 1.0 and not (_part(attached, "on") as CheckBox).button_pressed
		and (_part(attached, "dir") as OptionButton).selected == 0 and _part(attached, "col").get("code") == "#ff0000"
		and not _reset_button(attached).visible, tag + " 欄も戻る")
	for i in count:
		host.redo_edit()
	await _settle()
	_check(host.shot == changed and (_part(attached, "vx") as SpinBox).value == 5.0
		and (_part(attached, "dir") as OptionButton).selected == 1 and (_part(attached, "on") as CheckBox).button_pressed
		and (_part(attached, "back_unset") as CheckBox).button_pressed, tag + " やり直すと値と欄が戻る")


func _mouse(point: Vector2, down: bool) -> void:
	var input := InputEventMouseButton.new()
	input.button_index = MOUSE_BUTTON_LEFT
	input.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	input.position = point
	input.global_position = point
	input.pressed = down
	root.push_input(input, true)
	await process_frame


func _drag_history() -> void:
	await _open(SOURCE, true)
	var slider := _part(true, "vx") as SpinBox
	host._inspector.contents.ensure_control_visible(slider)
	await _settle()
	var bar: Control = slider.get("bar")
	var start := bar.get_global_rect().position + Vector2(8, bar.size.y * 0.5)
	await _mouse(start, true)
	for i in 4:
		var move := InputEventMouseMotion.new()
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		move.position = start + Vector2(8 * (i + 1), 0)
		move.global_position = move.position
		root.push_input(move, true)
		await process_frame
	await _mouse(start + Vector2(32, 0), false)
	await _settle()
	_check(slider.value != 1.0 and host.get_edit_history().position == 1, "つまみのドラッグは履歴1件 %s %d" % [
		slider.value, host.get_edit_history().position])
	host.undo_edit()
	await _settle()
	_check(not _item(true).has("script_values"), "ドラッグを取り消す")


func _retype() -> void:
	await _open(SOURCE, true, {"vx": 5.0})
	var body := _body(true)
	var first := _part(true, "vx")
	body.grab_focus()
	body.set_caret_line(body.get_line_count() - 1)
	body.set_caret_column(body.get_line(body.get_line_count() - 1).length())
	body.insert_text_at_caret(" -- 本体だけ")
	await _settle()
	_check(_part(true, "vx") == first, "頭書きが同じなら欄を作り直さない")
	body.set_caret_line(1)
	body.set_caret_column(body.get_line(1).length())
	body.insert_text_at_caret("\n--track@neu:追加,0,5,4")
	await _settle()
	_check(_body(true) == body and body.has_focus() and body.get_caret_line() == 2
		and body.get_caret_column() == "--track@neu:追加,0,5,4".length(), "入力欄は同じ部品で焦点とカーソルが残る")
	_check(_part(true, "neu") != null and (_part(true, "vx") as SpinBox).value == 5.0, "欄が増え、同じ名前の値は残る")
	_check(_box(true).get_parent().get_child_count() == 2, "作り直しで部品が増え続けない")
	body.select(1, 0, 2, 0)
	body.delete_selection()
	await _settle()
	_check(_part(true, "vx") == null and _item(true).script_values == {"vx": 5.0}, "消えた名前の値も残す")


func _no_header_and_lock() -> void:
	await _open("obj.ox = 1", true)
	_check(_box(true) != null and _box(true).get_child_count() == 0 and not _box(true).visible, "頭書きの無い文は何も出ない")
	await _open(SOURCE, false, {"vx": 2.0})
	var shot := host.shot.duplicate(true)
	var slider := _part(false, "vx") as SpinBox
	var toggle := _part(false, "on") as CheckBox
	var picker := _part(false, "dir") as OptionButton
	var source := _part(false, "col").find_children("*", "ColorPickerButton", true, false)[0] as ColorPickerButton
	var reset := _reset_button(false)
	host.shot.tracks[1].locked = true
	slider.value = 9.0
	toggle.button_pressed = true
	picker.select(1)
	picker.item_selected.emit(1)
	source.color_changed.emit(Color.BLUE)
	reset.pressed.emit()
	await _settle()
	shot.tracks[1].locked = true
	_check(host.shot == shot and not host.can_undo_edit(), "施錠した帯では変わらない")
	_check(slider.value == 2.0 and not toggle.button_pressed and picker.selected == 0
		and _part(false, "col").get("code") == "#ff0000", "施錠で拒まれた欄は元の表示")


func _reset_and_blocks() -> void:
	await _open(SOURCE, true, {"vx": 5.0, "on": true})
	_reset_button(true).pressed.emit()
	await _settle()
	_check(not _item(true).has("script_values") and (_part(true, "vx") as SpinBox).value == 1.0
		and not _reset_button(true).visible, "全部を既定に戻すで鍵が消える")
	host.undo_edit()
	await _settle()
	_check(_item(true).script_values == {"vx": 5.0, "on": true}, "戻したのを取り消す")
	await _open(BLOCKS, true)
	var picker := _find("StoryScriptBlockPicker_attached_0") as OptionButton
	_check(picker != null and picker.item_count == 2 and picker.selected == 0 and _caption(true, "t") == "一のつまみ",
		"区切りの選択欄")
	(_part(true, "t") as SpinBox).value = 30.0
	await _settle()
	(_find("StoryScriptBlockPicker_attached_0") as OptionButton).item_selected.emit(1)
	await _settle()
	_check(_item(true).script_values == {"@": "二", "@一": {"t": 30.0}}, "区切りを選ぶ %s" % _item(true).script_values)
	_check(_caption(true, "t") == "二のつまみ" and (_part(true, "t") as SpinBox).value == 2.0 and _part(true, "c") != null
		and not _reset_button(true).visible, "選んだ区切りの欄")
	(_part(true, "t") as SpinBox).value = 7.0
	await _settle()
	_check(_x(true) == 70.0, "区切りの値が効く %s" % _x(true))
	_reset_button(true).pressed.emit()
	await _settle()
	_check(_item(true).script_values == {"@": "二", "@一": {"t": 30.0}}, "選んでいる区切りだけ消える")
	(_find("StoryScriptBlockPicker_attached_0") as OptionButton).item_selected.emit(0)
	await _settle()
	_check((_part(true, "t") as SpinBox).value == 30.0 and _x(true) == 30.0, "元の区切りの値が戻る")
	host.undo_edit()
	await _settle()
	_check((_find("StoryScriptBlockPicker_attached_0") as OptionButton).selected == 1 and _caption(true, "t") == "二のつまみ", "区切りの選択を取り消す")


func _limits() -> void:
	var many := {}
	for i in 256:
		many["k%d" % i] = 1
	await _open(SOURCE, true, many.duplicate())
	(_part(true, "vx") as SpinBox).value = 9.0
	await _settle()
	_check(_item(true).script_values == many and (_part(true, "vx") as SpinBox).value == 1.0 and not host.can_undo_edit(),
		"256 個を超える書き込みは断る")
	await _open(SOURCE, true, {"big": "a".repeat(65537)})
	(_part(true, "dir") as OptionButton).item_selected.emit(1)
	await _settle()
	_check(_item(true).script_values.get("dir") == -1, "文字が増えない書き込みは通る")
	await _open("--select@s:S,A=a,B=bb\nobj.ox = 0", true, {"big": "a".repeat(65535)})
	(_part(true, "s") as OptionButton).item_selected.emit(1)
	await _settle()
	_check(not _item(true).script_values.has("s") and (_part(true, "s") as OptionButton).selected == 0,
		"64 KiB を超える書き込みは断る")


func _attached_frame() -> void:
	await _open(SOURCE, true)
	var panel := host._inspector
	var effect := _item(true)
	var stack := _find("StoryAttachedEffects")
	var block := _find("StoryScriptBlock_attached_0") as Control
	_check(block != null and block.get_parent() == stack and is_same(block.get_meta(&"attached_effect"), effect),
		"印は入れ物に付く")
	_check(block.is_ancestor_of(_body(true)) and block.is_ancestor_of(_box(true)), "文の欄と設定の欄が同じ入れ物")
	for name: String in ["vx", "on", "dir", "col"]:
		_check(is_same(panel._attached_at(_part(true, name)), effect), "右クリックの対象 " + name)
	var marked_end := 0.0
	for child: Control in stack.get_children():
		if child.has_meta(&"attached_effect"):
			marked_end = maxf(marked_end, child.get_global_rect().end.y)
	_check(marked_end >= _box(true).get_global_rect().end.y - 0.5, "効果の枠が欄の下端まで届く")
	panel.groups.attached_0.button.pressed.emit()
	_check(not _box(true).is_visible_in_tree() and not _body(true).is_visible_in_tree(), "折りたたむと欄も隠れる")
	panel.groups.attached_0.button.pressed.emit()
	_check(_box(true).is_visible_in_tree(), "開くと欄が戻る")
