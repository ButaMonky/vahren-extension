# 独立した帯を増やさず、既存の図形・音声・カメラ制御に効果を積む。
# 帯の右クリック、設定の＋と設定右クリックを通し、履歴と対象の取り違えを調べる。
extends "res://tests/editor_issue_1645_band_menu.gd"

const FILTER := "オブジェクトにフィルタ効果を追加"
var host: Board


# どちらの解像度でも同じ順番で設定を操作する。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	host = Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for extent in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		host.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [
			{"id":"circle","kind":Board.Cuts.FRAME_CLIP,"layer":1,"start":0.0,"end":4.0,
				"figure":{"type":"円","rounded":false},"properties":{"x":960.0,"y":540.0,"scale":1.0,"figure_size":100.0}},
			{"id":"sound","kind":"audio","layer":2,"start":0.0,"end":4.0,"source":"","properties":{}},
			{"id":"camera","kind":"camera_control","layer":3,"start":0.0,"end":4.0,"properties":{}}]})
		host.select_track(0)
		host.seek(1.0)
		await _settle()
		await _stack(extent.y)
		await _operations()
		await _other_targets()
		await _locked()
		await _image_dialog_titles()
		await _locked_attached_color()
		await _locked_unset_attached_color()
		await _locked_attached_saturation()
	host.free()
	print("既存帯のフィルタ効果 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


# 効果以外のデータを比較し、既存の帯の位置・尺・設定も不変であることを確認する。
func _base_shot() -> Dictionary:
	var copy := host.shot.duplicate(true)
	for track: Dictionary in copy.tracks:
		track.erase("attached_effects")
	return copy


# 効果の名前・順序と設定グループが一対一で対応するか。
func _stack_matches(names: Array) -> bool:
	var effects: Array = host._current().get("attached_effects", [])
	if effects.size() != names.size():
		return false
	for i in names.size():
		var group: Dictionary = host._inspector.groups.get("attached_%d" % i, {})
		if effects[i].filter_name != names[i] or not effects[i].enabled or group.is_empty():
			return false
		if group.button.text != names[i] or group.items.is_empty():
			return false
	return true


# 同じ名前の効果を二回使い、後から追加した方のみを変更する。
func _stack(height: int) -> void:
	var base := _base_shot()
	var original := host.shot.duplicate(true)
	var panel := host._inspector
	var popup := await _open(host, 0)
	_choose(_sub(_sub(popup, FILTER), "色調整"), "色調補正")
	popup.hide()
	await _settle()
	_check(_stack_matches(["色調補正"]), "帯の右クリックで色調補正")
	var first := host.shot.duplicate(true)
	_check(not panel.effects.disabled, "設定の＋が有効")
	var plus := panel._effects_menu()
	_choose(_sub(plus, "切り替え効果"), "ワイプ")
	plus.free()
	await _settle()
	_check(_stack_matches(["色調補正", "ワイプ"]), "設定の＋でワイプ")
	var second := host.shot.duplicate(true)
	var context := panel._menu(panel.menus.title)
	_choose(_sub(_sub(context, "フィルタ効果を追加"), "色調整"), "色調補正")
	context.free()
	await _settle()
	var names := ["色調補正", "ワイプ", "色調補正"]
	_check(_stack_matches(names), "設定の右クリックで同じ効果を追加")
	_check(_base_shot() == base and Board.Cuts.validate(host.shot).is_empty(), "追加後の帯数と時刻を維持")
	if not _stack_matches(names):
		return
	var all := host.shot.duplicate(true)
	var groups: Dictionary = panel.groups
	var bounds: Rect2 = panel.contents.get_global_rect()
	print("表示領域 ", bounds, " 見出し ",groups.attached_2.button.get_global_rect(), " scroll ",panel.contents.scroll_vertical)
	_check(bounds.intersects(groups.attached_2.button.get_global_rect()), "追加した見出しが表示範囲内")
	var first_row: Control = groups.attached_0.items[0]
	var last_row: Control = groups.attached_2.items[0]
	groups.attached_0.button.pressed.emit()
	_check(not first_row.is_visible_in_tree() and last_row.is_visible_in_tree(), "同名の先頭だけ折りたたむ")
	groups.attached_0.button.pressed.emit()
	_check(first_row.is_visible_in_tree() and host.shot == all, "再展開で作品を変えない")
	var path := OS.get_environment("TEMP").path_join("attached1645-%d.png" % height)
	host._inspector.contents.scroll_vertical = 99999
	await _settle()
	var sliders: Array[Node] = []
	for row: Control in groups.attached_2.items:
		sliders.append_array(row.find_children("*", "SpinBox", true, false))
	_check(not sliders.is_empty(), "色調補正の明るさ欄")
	if not sliders.is_empty():
		var number := sliders[0] as SpinBox
		number.value = 75.0
		await _settle()
		_check(root.get_texture().get_image().save_png(path) == OK, "実機と同じ明るさで設定欄を撮影")
		var effects: Array = host._current().attached_effects
		_check(effects[0].properties.filter_00_01 == 100.0 and effects[2].properties.filter_00_01 == 75.0, "後の明るさだけを編集")
		_check(host.undo_edit() and host.shot == all, "明るさを取り消す")
	for state: Dictionary in [second, first, original]:
		_check(host.undo_edit() and host.shot == state, "効果を一つずつ取り消す")
	for state: Dictionary in [first, second, all]:
		_check(host.redo_edit() and host.shot == state, "効果を順に復元")
	_check(_stack_matches(names), "復元後の各設定欄")


# 選択中の図形から音声の右クリックへ移り、カメラには専用の候補を使う。
func _other_targets() -> void:
	host.select_track(0)
	await _settle()
	var before := host.shot.duplicate(true)
	var popup := await _open(host, 1)
	var effects := _sub(popup, FILTER)
	_check(host.selected == 0 and effects.item_count == 1 and effects.get_item_text(0) == "音声効果", "開いただけでは音声を選択しない")
	_choose(_sub(effects, "音声効果"), "音量調整")
	popup.hide()
	await _settle()
	_check(host.selected == 1 and _stack_matches(["音量調整"]), "決定時に音声だけを選択")
	_check(host.shot.tracks[0] == before.tracks[0] and host.shot.tracks[2] == before.tracks[2], "ほかの帯に効果を付けない")
	_check(host.undo_edit() and host.shot == before, "音声の追加取消")
	host.select_track(2)
	await _settle()
	var menu := host._inspector._effects_menu()
	_check(_index(menu, "カメラ効果") >= 0 and _index(menu, "色調整") == -1, "カメラ専用の候補")
	_choose(_sub(menu, "カメラ効果"), "手ぶれ")
	menu.free()
	await _settle()
	_check(host.selected == 2 and _stack_matches(["手ぶれ"]), "カメラ制御に手ぶれを追加")
	_check(host.undo_edit() and host.shot == before, "カメラの追加取消")


# 鍵付きの帯の追加操作は、別の帯に振り替えない。
func _locked() -> void:
	var shot := host.shot.duplicate(true)
	shot.tracks[0].locked = true
	host.edit_shot(shot)
	host.select_track(1)
	await _settle()
	var before := host.shot.duplicate(true)
	var popup := await _open(host, 0)
	_check(popup.is_item_disabled(_index(popup, FILTER)), "ロックした帯の効果追加は無効")
	popup.hide()
	await _settle()
	_check(host.shot == before and host.selected == 1 and not host.can_undo_edit(), "鍵付きの帯と選択・履歴を維持")

# 同じ名前の後方項目を無効化し、折りたたんだ先頭を移動・削除・復元する。
func _operations() -> void:
	var panel := host._inspector
	var original := host.shot.duplicate(true)
	var picker := host._fields.find_child("StoryFilter_attached_2_色空間", true, false) as OptionButton
	var check := host._fields.find_child("StoryFilter_attached_2_飽和する", true, false) as BaseButton
	_check(picker != null and check != null and picker.get_parent() == check.get_parent(), "飽和と色空間を横に並べる")
	if picker and check:
		picker.item_selected.emit(1)
		check.button_pressed = false
		var effects: Array = host._current().attached_effects
		_check(effects[0].filter_options["色空間"] == "YUV" and effects[0].filter_options["飽和する"], "先頭の設定は変えない")
		_check(effects[2].filter_options["色空間"] == "OKLAB" and not effects[2].filter_options["飽和する"], "後方の設定変更")
		_check(host.undo_edit() and host.undo_edit() and host.shot == original, "2操作を取り消す")
	var header := panel.groups.attached_2.button.get_parent() as Control
	var toggle := header.get_node("StoryHeadingVisible") as Button
	toggle.pressed.emit()
	var items: Array = host._current().attached_effects
	_check(items[0].enabled and not items[2].enabled, "後の効果だけ無効")
	_check(host.undo_edit() and host.shot == original, "有効状態を戻す")
	panel.groups.attached_0.button.pressed.emit()
	items = host._current().attached_effects
	var rows := preload("res://scripts/strategy/cutscene_attached_effect_rows.gd")
	rows._drop(Vector2.ZERO, {"attached_effect": items[0]}, host, items[1])
	_check(host._current().attached_effects[0].filter_name == "ワイプ" and panel.folded.get("attached_1", false), "見出し移動と折りたたみ")
	_check(host.undo_edit() and host.shot == original, "並べ替え取消")
	_check(panel.folded.get("attached_0", false) and not panel.folded.get("attached_1", false), "先頭の折りたたみ復元")
	var old: Dictionary = host._current().attached_effects[0]
	await _settle()
	panel.contents.ensure_control_visible(panel.groups.attached_0.button)
	await _settle()
	panel._popup("title", panel.groups.attached_0.button)
	await _settle()
	var menu := host.find_child("StoryInspectorMenu", true, false) as PopupMenu
	_check(menu != null and not _disabled(menu, "フィルタ効果を削除"), "見出しの削除項目が有効")
	if menu != null:
		_choose(menu, "フィルタ効果を削除")
		menu.hide()
		await _settle()
	_check(host._current().attached_effects.size() == 2 and host._current().attached_effects[0].filter_name == "ワイプ", "指定した効果を削除")
	var reduced := host.shot.duplicate(true)
	rows.Attached.change(65.0, host, old, "filter_00_01")
	_check(host.shot == reduced, "削除済み効果への遅延入力を無視")
	_check(host.undo_edit() and host.shot == original and panel.folded.get("attached_0", false), "削除取消と開閉")
	var stale := panel._effects_menu()
	host.select_track(1)
	_choose(_sub(stale, "色調整"), "単色化")
	stale.free()
	_check(host.shot == original and host.selected == 1, "他の帯を選んだ後の設定メニューは無効")


# ファイル選択の押し先は実際の設定ボタンを使う。
func _filter_image_picker(track_index: int, control_name: String) -> FileDialog:
	host.select_track(track_index)
	await _settle()
	var field := host._fields.find_child(control_name, true, false) as Button
	var available := field != null and field.is_visible_in_tree() and not field.disabled
	_check(available, "画像設定ボタン " + control_name)
	if not available:
		return null
	host._inspector.contents.ensure_control_visible(field)
	await _settle()
	field.pressed.emit()
	await _settle()
	for child: Node in host.get_children():
		if child is FileDialog and child.visible:
			return child
	_check(false, "画像選択窓が開く " + control_name)
	return null


# 選択していない帯にも同種の効果を置き、誤変更を作品全体で検出する。
func _filter_image_track(track_id: String, kind: String, layer: int) -> Dictionary:
	return {"id":track_id, "kind":kind, "layer":layer, "start":0.0, "end":4.0,
		"figure":{"type":"円", "rounded":false}, "properties":{"x":960.0, "y":540.0,"figure_size":100.0}}


# 画像とパターン画像、変更しない帯、選択・解除・取消とUndoを同じ素材で比べる。
func _image_dialog_titles() -> void:
	var filters := Board.Cuts.FilterObjects
	var other_fx := {"kind":filters.EFFECT,"enabled":true}
	filters.initialize(other_fx, "画像合成")
	var target_fx := other_fx.duplicate(true)
	var patterns: Array[Dictionary] = []
	for title in ["グラデーションマップ", "グラデーション", "縁取り", "枠線"]:
		var pattern := {"kind":filters.EFFECT,"enabled":false}
		filters.initialize(pattern, title)
		patterns.append(pattern)
	var other := _filter_image_track("other", Board.Cuts.FRAME_CLIP, 1)
	other.attached_effects = [other_fx]
	var target := _filter_image_track("target", Board.Cuts.FRAME_CLIP, 2)
	target.attached_effects = [target_fx] + patterns
	var object := _filter_image_track("object", filters.IMAGE, 3)
	object.erase("figure")
	filters.initialize(object, "画像合成")
	var effect := _filter_image_track("effect", filters.EFFECT, 4)
	effect.erase("figure")
	filters.initialize(effect, "画像合成")
	host.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[other, target, object, effect]})
	host.seek(1.0)
	var original := host.shot.duplicate(true)
	var old_history := host.get_edit_history()
	var legacy := FileDialog.new()
	legacy.title = "画像"
	legacy.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	var default_title := legacy.title
	legacy.free()
	var controls := [[1,"StoryFilter_attached_0_画像","画像"],[1,"StoryFilter_attached_1_パターン画像","パターン画像"],
		[1,"StoryFilter_attached_2_パターン画像","パターン画像"],[1,"StoryFilter_attached_3_パターン画像","パターン画像"],
		[1,"StoryFilter_attached_4_パターン画像","パターン画像"],[2,"StoryFilter_画像","画像"],[3,"StoryFilter_画像",default_title]]
	for entry: Array in controls:
		var picker := await _filter_image_picker(entry[0], entry[1])
		if picker == null:
			continue
		_check(picker.title == entry[2], "選択窓の見出し " + str(entry[1]) + " / 実測: " + picker.title)
		_check(picker.file_mode == FileDialog.FILE_MODE_OPEN_FILE and picker.access == FileDialog.ACCESS_FILESYSTEM
			and picker.filters == PackedStringArray(["*.png,*.jpg,*.jpeg,*.bmp,*.webp ; 画像ファイル", "*.* ; すべてのファイル"]),
			"単一選択と既存の画像絞り込み")
		picker.canceled.emit()
		await _settle()
		_check(host.shot == original and host.get_edit_history() == old_history
			and host.selected == entry[0] and is_equal_approx(host.time, 1.0), "取消で作品・選択・時刻・履歴を維持")

	var path := "user://cutscene-attached-picker-%d-%d.png" % [OS.get_process_id(), Time.get_ticks_usec()]
	var image := Image.create_empty(1, 1, false, Image.FORMAT_RGBA8)
	image.fill(Color.LIGHT_GREEN)
	var created := image.save_png(path) == OK
	_check(created, "隔離用の自作画像を作る")
	if not created:
		return
	var choose := await _filter_image_picker(1, "StoryFilter_attached_0_画像")
	if choose != null:
		choose.file_selected.emit(ProjectSettings.globalize_path(path))
		await _settle()
		var selected := original.duplicate(true)
		selected.tracks[1].attached_effects[0].filter_options["画像"] = ProjectSettings.globalize_path(path)
		_check(host.shot == selected and host.get_edit_history().position == old_history.position + 1, "選んだ付加効果にだけ画像を保存")
		var clear := await _filter_image_picker(1, "StoryFilter_attached_0_画像")
		if clear != null:
			clear.custom_action.emit(&"clear")
			await _settle()
			_check(host.shot == original and host.get_edit_history().position == old_history.position + 2, "解除は選んだ付加効果だけ")
			_check(host.undo_edit() and host.shot == selected, "一度のUndoで画像を戻す")
			_check(host.undo_edit() and host.shot == original, "次のUndoで元の作品に戻す")
	_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "隔離用画像を削除")


# 組内の施錠で色変更が拒否された場合に、効果の色欄も元のままかを確かめる。
func _locked_attached_color() -> void:
	if not _color_lock_need(await _color_lock_open_case(true), "正規のメニューで単色化"):
		return
	var row := _color_lock_row()
	var p0: int = host._history_position
	if not _color_lock_need(await _color_lock_recolor(row, "#406080"), "未ロック実入力でテキスト欄が確定"):
		return
	if not _color_lock_need(_color_lock_saved() == "406080" and row.get("code") == "#406080" and host._history_position == p0 + 1, "未ロックの色と履歴1件"):
		return
	if not _color_lock_need(host.undo_edit(), "未ロック操作を取り消す"):
		return
	await _settle()
	row = _color_lock_row()
	if not _color_lock_need(row != null and _color_lock_saved() == "ffffff", "Undoで元の白"):
		return
	var pre_lock_display := _color_lock_display(row)
	if not _color_lock_need(await _color_lock_peer(true) and is_same(row, _color_lock_row()) and not host._can_edit_target(host._current()), "一覧のBだけ施錠しAの元色欄と選択を保持"):
		return
	var old_shot := host.shot.duplicate(true)
	var old_history := [host._history_position, host._history.size(), host.can_redo_edit()]
	var old_time: float = host.time
	if not _color_lock_need(await _color_lock_recolor(row, "#406080"), "施錠後も色コード入力が確定経路まで届く"):
		return
	if not _color_lock_need(host.shot == old_shot and [host._history_position, host._history.size(), host.can_redo_edit()] == old_history and host.time == old_time, "拒否後も保存値・履歴・時刻不変"):
		return
	var unchanged: bool = _color_lock_display(row) == pre_lock_display
	print("LOCK_DISPLAY_BEFORE ", pre_lock_display, " LOCK_DISPLAY_AFTER ", _color_lock_display(row))
	_check(unchanged, "拒否後の付加効果色欄の見本・コード・案内不変")
	if not _color_lock_need(await _color_lock_peer(false) and host._can_edit_target(host._current()), "一覧でBを解錠"):
		return
	row = _color_lock_row()
	# REDでも同値を再入力して誤って教示を止めないよう、解除後は別色で対照にする。
	p0 = host._history_position
	if not _color_lock_need(await _color_lock_recolor(row, "#927440") and _color_lock_saved() == "927440" and host._history_position == p0 + 1, "解錠後に別の色が保存される"):
		return
	if not _color_lock_need(host.undo_edit(), "解錠後の色変更もUndo"):
		return
	await _settle()
	_check(_color_lock_row() != null and _color_lock_row().get("code") == "#ffffff", "解錠後のUndoで表示と保存を復元")
	if not _color_lock_need(await _color_lock_open_case(false) and await _color_lock_peer(true) and host._can_edit_target(host._current()), "別組Bの施錠はAを妨げない"):
		return
	row = _color_lock_row()
	p0 = host._history_position
	_check(await _color_lock_recolor(row, "#406080") and _color_lock_saved() == "406080" and row.get("code") == "#406080" and host._history_position == p0 + 1, "別組の施錠対照で通常の色と履歴1件")


# 合成したクリックとEnterをウィンドウに送り、通常のボタンと色欄で処理する。
func _color_lock_click(point: Vector2) -> void:
	for down: bool in [true, false]:
		var input := InputEventMouseButton.new()
		input.button_index = MOUSE_BUTTON_LEFT
		input.position = point
		input.global_position = point
		input.pressed = down
		root.push_input(input, true)
		await process_frame


func _color_lock_row(key := "色") -> Control:
	return host._fields.find_child("StoryFilter_attached_0_" + key, true, false) as Control


func _color_lock_recolor(row: Control, value: String) -> bool:
	var code := row.get_node_or_null("StoryColorCode") as Button
	if not is_instance_valid(code) or code.disabled or not code.is_visible_in_tree():
		return false
	host._inspector.contents.ensure_control_visible(row)
	await _settle()
	await _color_lock_click(code.get_global_rect().get_center())
	await _settle()
	var edit := row.get_node_or_null("StoryColorCodeInput") as LineEdit
	if edit == null or not edit.has_focus():
		return false
	edit.text = value
	for down: bool in [true, false]:
		var input := InputEventKey.new()
		input.keycode = KEY_ENTER
		input.pressed = down
		root.push_input(input, true)
		await process_frame
	await _settle()
	return row.get_node_or_null("StoryColorCodeInput") == null


func _color_lock_open_case(grouped: bool, title := "単色化", branch := "色調整", color_key := "色") -> bool:
	var a := _filter_image_track("dot_color_a", Board.Cuts.FRAME_CLIP, 1)
	var b := _filter_image_track("dot_color_b", Board.Cuts.FRAME_CLIP, 2)
	a.band_group = "dot_color_group"
	b.band_group = "dot_color_group" if grouped else "other_dot_group"
	host.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [a, b]})
	host._panel_layout._set_open("objects", true)
	host.select_track(0)
	host.seek(1.0)
	await _settle()
	if host._current().get("id") != "dot_color_a" or not host._objects.is_visible_in_tree():
		return false
	var menu := host._inspector._effects_menu()
	var category := _sub(menu, branch)
	if category == null or _index(category, title) < 0:
		menu.free()
		return false
	_choose(category, title)
	menu.free()
	await _settle()
	return (color_key.is_empty() or is_instance_valid(_color_lock_row(color_key))) and _stack_matches([title])


func _color_lock_peer(expect: bool) -> bool:
	var object_list := host._objects
	var index: int = object_list.rows.find(1)
	if index < 0:
		return false
	var point := Vector2(object_list._width() - 36.0, object_list._row_top()
		+ (index + 0.5 - object_list._scroll.value) * object_list.LIST_ROW)
	var absolute: Vector2 = object_list.get_global_transform_with_canvas() * point
	await _color_lock_click(absolute)
	await _settle()
	return host.shot.tracks[1].get("locked", false) == expect and host._current().get("id") == "dot_color_a"


func _color_lock_saved(key := "色") -> String:
	return str(host._current().attached_effects[0].filter_options[key])


func _color_lock_display(row: Control) -> Array:
	return [row.get("sample"), row.get("code"), row.tooltip_text, row.accessibility_name]


func _color_lock_need(ok: bool, where: String) -> bool:
	_check(ok, where)
	return ok


# 未指定の光色は見本色と入力元の既定が違う。色設定を開き直しても入力元を保持する。
func _locked_unset_attached_color() -> void:
	if not _color_lock_need(await _color_lock_open_case(true, "グロー", "光効果", "光色"), "合成図形の付加グロー"):
		return
	var row := _color_lock_row("光色")
	var source: ColorPickerButton
	for child: Node in row.get_children():
		if child is ColorPickerButton:
			source = child
	if not _color_lock_need(source != null and _color_lock_saved("光色").is_empty(), "光色未指定の既存欄と入力元"):
		return
	var old_color: Color = source.color
	var old_row := _color_lock_display(row)
	if not _color_lock_need(await _color_lock_peer(true) and is_same(row, _color_lock_row("光色")) and not host._can_edit_target(host._current()), "一覧で同組のみ施錠"):
		return
	var before := host.shot.duplicate(true)
	var history: int = host._history_position
	if not _color_lock_need(await _color_lock_recolor(row, "#406080") and host.shot == before and host._history_position == history and _color_lock_display(row) == old_row, "拒否後の記録・表示・履歴不変"):
		return
	_check(source.color == old_color, "拒否後に光色の隠し入力元を変更しない")
	host._inspector.contents.ensure_control_visible(row)
	await _settle()
	var area := row.get_global_rect()
	var point := Vector2(area.end.x - 6.0, area.get_center().y)
	await _color_lock_click(point)
	await _settle()
	if not _color_lock_need(host._color_panel.is_visible_in_tree() and host._color_panel.source == source, "光色欄から色設定を開き直す"):
		return
	_check(host._color_panel.picker.color == old_color, "再表示したピッカーの初期色を変更しない")
	host._color_panel.bind_source(null)
	host._panel_layout._set_open("color", false)
	await _settle()


func _effect_numeric_row() -> SpinBox:
	return host._fields.find_child("StoryPropertyValue_attached_0_filter_00_06", true, false) as SpinBox


func _locked_attached_saturation() -> void:
	if not _color_lock_need(await _color_lock_open_case(true, "色調補正", "色調整", ""), "add native attached correction"):
		return
	var row := _effect_numeric_row() as SpinBox
	var old := row.value
	if not _color_lock_need(await _color_lock_peer(true) and row == _effect_numeric_row() and not host._can_edit_target(host._current()), "lock B and retain A input"):
		return
	var data := host.shot.duplicate(true)
	var at := host.time
	var idx := host._history_position
	var edits: Array[float] = []
	row.value_changed.connect(func(v: float): edits.append(v))
	if not _color_lock_need(await _submit_effect_number(row, "74"), "reject via actual key submit"):
		return
	_check(edits == [74.0], "input signal 74.0 delivered")
	_check(host.shot == data and at == host.time and idx == host._history_position, "document history playhead unchanged")
	_check(row.value == old, "rejected number restored")
	if not _color_lock_need(await _color_lock_peer(false), "unlock grouped B"):
		return
	row = _effect_numeric_row() as SpinBox
	idx = host._history_position
	_check(await _submit_effect_number(row, "77") and host._current().attached_effects[0].properties["filter_00_06"] == 77.0 and host._history_position == idx+1, "unlocked setting normally changes once")
	_check(host.undo_edit(), "unlocked numeric edit undo")
	await _settle()
	_check((_effect_numeric_row() as SpinBox).value == old, "undo restores numeric field")
	if not _color_lock_need(await _color_lock_open_case(false, "色調補正", "色調整", "") and await _color_lock_peer(true), "unrelated group lock"):
		return
	idx = host._history_position
	row = _effect_numeric_row() as SpinBox
	_check(await _submit_effect_number(row, "71") and host._current().attached_effects[0].properties["filter_00_06"] == 71.0 and host._history_position == idx+1, "unrelated lock allows numeric edit")

func _submit_effect_number(row: SpinBox, value: String) -> bool:
	host._inspector.contents.ensure_control_visible(row.get_parent())
	await _settle()
	var widget = row.bar
	await _color_lock_click(widget.get_global_transform_with_canvas() * row._number_bounds().get_center())
	var edit := row.get_line_edit()
	if not edit.has_focus():
		return false
	edit.text = value
	for down: bool in [true,false]:
		var e := InputEventKey.new()
		e.keycode = KEY_ENTER
		e.pressed = down
		root.push_input(e, true)
		await process_frame
	await _settle()
	return not edit.has_focus()
