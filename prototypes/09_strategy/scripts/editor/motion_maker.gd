# 骨と画像パーツを組み立て、動きの時間を動かしながら見た目を編集する。
extends VBoxContainer

signal scene_copy_saved(path: String)
signal scene_return_requested

const Rig := preload("res://scripts/motion_rig.gd")
const ImageDropPaths := preload("image_drop_paths.gd")
const Retarget := preload("res://scripts/editor/motion_clip_retarget.gd")
const MotionIk := preload("res://scripts/motion_ik.gd")
const Canvas := preload("res://scripts/editor/motion_rig_canvas.gd")
const Samples := "res://library/共通/motions/workshop_spearman/motion.json"
const INSPECTOR_PREFS := "user://motion-maker-inspector.cfg"
const CLIPS := {"idle": "待機", "walk": "歩き", "spear": "槍突き", "hit": "被弾", "defeat": "倒れる"}
const MESH_PIN_NAMES := {"0":"左上", "1":"上中央", "2":"右上", "3":"左中央", "4":"中央", "5":"右中央",
	"6":"左下", "7":"下中央", "8":"右下"}
const MESH_CORNERS := [0, 2, 8, 6]
const IMAGE_VARIANTS := {"expressions": "表情", "mouths": "口の形"}
const PROPS := {"x": "位置 X", "y": "位置 Y", "rotation": "回転", "scale_x": "拡大 X", "scale_y": "拡大 Y"}
const Timeline := preload("res://scripts/editor/motion_rig_timeline.gd")
const Keyframes := preload("res://scripts/keyframes.gd")
const KeySelection := preload("res://scripts/editor/motion_key_select.gd")
const KeyInsert := preload("res://scripts/editor/motion_key_insert.gd")
const Ease := preload("res://scripts/editor/motion_ease_editor.gd")
const AtlasDialog := preload("res://scripts/editor/motion_sprite_atlas_dialog.gd")

var draft: Dictionary
var document_path := ""
var facing := "near"
var moving := false
var clip_id := "idle"
var playhead := 0.0
var preview_start := 0.0
var preview_end := 1.0
var preview_loop := false
var _preview_duration := 1.0
var bone_id := "root"
var part_id := ""
var corner_index := 0
var mesh_index := 4
var _mesh_weight_dragging := false
var _angle_part := ""
var _angle_target := -1
var _angle_preview := true
var _angle_readout: Label
var _keep_rest_on_reparent := false
var property := "rotation"
var key_index := -1
var _selected_keys: Array[Dictionary] = []
var _batch_problem := ""
var _batch_buttons: Array[Button] = []
var _batch_status: Label
var _playing := false
var _reference := false
var _scene_copy := false
var _saved: Dictionary
var _undo: Array[Dictionary] = []
var _redo: Array[Dictionary] = []
var _before: Dictionary
var _last_dir := ""
var _toolbar: VBoxContainer
var _undo_button: Button
var _redo_button: Button
var _key_button: Button
var _tree: Tree
var _part_tabs: TabContainer
var _part_search: LineEdit
var _part_list: ItemList
var _part_status: Label
var _part_forward: Button
var _part_backward: Button
var _part_show_preview: Button
var _part_show_saved: Button
var _part_lock: Button
var _part_selection: Dictionary = {}
var _part_hidden: Dictionary = {}
var _part_locked: Dictionary = {}
var _updating_parts := false
var _canvas: Control
var _inspector: VBoxContainer
var _inspector_group: VBoxContainer
var _inspector_prefs := ConfigFile.new()
var _bottom: VBoxContainer
var _timeline: Control
var _clock: Label
var _play_button: Button
var _range_start_button: Button
var _range_end_button: Button
var _range_loop_button: Button
var _range_label: Label
var _status: Label
var _mirror_notice: Label
var _pose_notice: Label
var _saved_pose_selection := ""
var _phase: OptionButton
var _facing_picker: OptionButton
var _clip_picker: OptionButton
var _clip_origins := {}
var _expression_picker: OptionButton
var _mouth_picker: OptionButton
var expression_id := ""
var mouth_id := ""
var _ik_enabled := false
var _ik_bend := 1
var _ik_end := ""
var _ik_target := Vector2.ZERO
var _ik_has_target := false
var _ik_result := {}
var _ik_controls := {}
var _foot_lock_message := ""
var _onion_enabled := false
var _onion_counts := Vector2i.ONE
var _onion_opacity := 0.35

# 最初に見本を開き、すぐに骨や再生位置を試せるようにする。
func setup(editor: Node) -> void:
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	_toolbar = VBoxContainer.new()
	add_child(_toolbar)
	var file_actions := HBoxContainer.new()
	file_actions.name = "MotionFileActions"
	_toolbar.add_child(file_actions)
	if _scene_copy:
		_button(file_actions, "別名保存して戻る…", _choose_save).name = &"MotionSceneSaveCopy"
		_button(file_actions, "保存せず演出に戻る", request_scene_return)
	else:
		_button(file_actions, "新規", func(): _discard_then(_new_draft))
		_button(file_actions, "開く…", func(): _discard_then(_choose_open))
		_button(file_actions, "保存", save_current).tooltip_text = "この作品を保存（Ctrl+S）"
		_button(file_actions, "名前を付けて保存…", _choose_save)
		_button(file_actions, "見本を開く", func(): _discard_then(_load_draft.bind(Samples, true)))
		_button(file_actions, "シート書き出し…", _open_atlas).name = "MotionAtlasOpen"
	_toolbar_divider(file_actions, &"MotionToolbarFileDivider")
	_undo_button = _button(file_actions, "↶ 元に戻す", undo)
	_undo_button.name = "MotionToolbarUndo"
	_redo_button = _button(file_actions, "↷ やり直し", redo)
	_redo_button.name = "MotionToolbarRedo"
	if editor != null:
		_button(file_actions, "試験戦闘で確認", func(): editor._test_motion_battle({"data": draft, "path": document_path}))
	_status = Label.new()
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	file_actions.add_child(_status)

	var creation := HBoxContainer.new()
	creation.name = "MotionCreationActions"
	_toolbar.add_child(creation)
	_label(creation, "編集")
	_phase = _choices(creation, {"setup": "組み立て", "motion": "動き"}, "setup", _change_phase)
	_phase.name = "MotionEditPhase"
	_phase.tooltip_text = "骨と画像の組み立て、または時間軸で動きを編集します。"
	_label(creation, "向き")
	_facing_picker = _choices(creation, {"near": "手前", "far": "奥"}, "near", _change_facing)
	_facing_picker.name = "MotionFacingPicker"
	_facing_picker.tooltip_text = "手前向きと奥向きの下見を切り替えます。"
	_expression_picker = _add_variant_picker(creation, "expressions")
	_expression_picker.name = "MotionExpressionPicker"
	_mouth_picker = _add_variant_picker(creation, "mouths")
	_mouth_picker.name = "MotionMouthPicker"

	_toolbar_divider(creation, &"MotionToolbarToolDivider")
	_button(creation, "左右の骨を指定…", _open_mirror_pairs).name = "MotionMirrorPairs"
	for table: String in IMAGE_VARIANTS:
		_button(creation, "%sを追加…" % IMAGE_VARIANTS[table], _name_image_variant.bind(table))

	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(split)
	_part_tabs = TabContainer.new()
	_part_tabs.name = "MotionPartTabs"
	_part_tabs.custom_minimum_size.x = 254
	split.add_child(_part_tabs)
	var left := VBoxContainer.new()
	left.name = "骨と絵"
	_part_tabs.add_child(left)
	var actions := HBoxContainer.new()
	left.add_child(actions)
	_button(actions, "＋ 骨", add_bone)
	_button(actions, "＋ PNG", _choose_part).tooltip_text = "選んだ骨へ PNG を複数追加できます。"
	_button(actions, "削除", _remove_selected)
	_tree = Tree.new()
	_tree.hide_root = true
	_tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tree.item_selected.connect(_tree_selected)
	left.add_child(_tree)
	_make_part_layers()

	var artwork := HSplitContainer.new()
	artwork.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(artwork)
	_canvas = Canvas.new()
	_canvas.maker = self
	_canvas.custom_minimum_size = Vector2(360, 260)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	artwork.add_child(_canvas)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.x = 330
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	artwork.add_child(scroll)
	_inspector = VBoxContainer.new()
	_inspector.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_inspector)
	_inspector_prefs.load(INSPECTOR_PREFS)

	_bottom = VBoxContainer.new()
	add_child(_bottom)
	var primary := HFlowContainer.new()
	primary.name = "MotionTimelinePrimary"
	_bottom.add_child(primary)
	var transport := HBoxContainer.new()
	primary.add_child(transport)
	_button(transport, "|◀ 最初", func(): seek(0.0)).tooltip_text = "動きの先頭へ移動"
	_button(transport, "◀ 1コマ", func(): seek(playhead - 1.0 / 30.0)).tooltip_text = "一コマ前を下見"
	_play_button = _button(transport, "▶ 再生", _toggle_play)
	_play_button.name = "MotionToolbarPlay"
	_play_button.tooltip_text = "再生・一時停止（Space）"
	var next_frame := _button(transport, "1コマ ▶", func(): seek(playhead + 1.0 / 30.0))
	next_frame.name = "MotionToolbarNextFrame"
	next_frame.tooltip_text = "一コマ先を下見"
	_clip_picker = _choices(transport, CLIPS, clip_id, _select_clip)
	_clip_picker.name = "MotionClipChoice"
	_clip_picker.fit_to_longest_item = false
	_clip_picker.custom_minimum_size.x = 94
	_clip_picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_clock = _label(transport, "")
	_toolbar_divider(transport, &"MotionTimelineEditDivider")
	_key_button = _button(transport, "◆ キーを追加", _add_key)
	_key_button.name = "MotionToolbarAddKey"
	_make_key_batch_controls(primary)

	var view_options := HFlowContainer.new()
	view_options.name = "MotionTimelineViewControls"
	_bottom.add_child(view_options)
	_timeline = Timeline.new()
	_timeline.maker = self
	_make_preview_controls(view_options)
	_make_onion_controls(view_options)
	_bottom.add_child(_timeline)
	if not _scene_copy:
		_new_draft()
		if FileAccess.file_exists(Samples):
			_load_draft(Samples, true)
	var drop_window := get_window()
	drop_window.files_dropped.connect(_on_files_dropped.bind(drop_window))


# この制作画面が見えているときだけ、所属する窓の画像ドロップを取り込む。
func _on_files_dropped(paths: PackedStringArray, drop_window: Window) -> void:
	if not is_visible_in_tree() or not drop_window.visible or get_window() != drop_window:
		return
	var images := ImageDropPaths.collect(paths)
	if images.is_empty():
		_status.text = "取り込める PNG がありません"
		return
	_add_parts(images, bone_id)


# 演出の帯が表示する動きと現地時刻で開き、共有元は読み取りだけにする。
func open_scene_motion(path: String, pose: Dictionary, seconds: float) -> bool:
	var data := Rig.load_file(path)
	if data.is_empty():
		return false
	_scene_copy = true
	setup(null)
	_last_dir = ProjectSettings.globalize_path(path).get_base_dir()
	_set_document(data, path, true)
	facing = pose.facing
	_facing_picker.select(1 if facing == "far" else 0)
	expression_id = pose.expression
	mouth_id = pose.mouth
	moving = true
	_phase.select(1)
	_select_clip(pose.clip)
	seek(Rig._clip_time(current_clip(), seconds))
	return true


func request_scene_return() -> void:
	_discard_then(func(): scene_return_requested.emit())


# 骨のツリーを保ち、重ね順で絵を探すための一覧を隣に置く。
func _make_part_layers() -> void:
	var layers := VBoxContainer.new()
	layers.name = "画像の前後"
	_part_tabs.add_child(layers)
	_part_search = LineEdit.new()
	_part_search.name = "MotionPartSearch"
	_part_search.placeholder_text = "画像名・骨名で検索"
	_part_search.clear_button_enabled = true
	_part_search.text_changed.connect(func(_text: String): _rebuild_part_layers())
	layers.add_child(_part_search)
	_part_list = ItemList.new()
	_part_list.name = "MotionPartList"
	_part_list.select_mode = ItemList.SELECT_MULTI
	_part_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_part_list.multi_selected.connect(_part_row_selected)
	layers.add_child(_part_list)
	_button(layers, "＋ PNG を追加…", _choose_part).name = "MotionPartAddImages"
	var order_tools := HBoxContainer.new()
	layers.add_child(order_tools)
	_part_forward = _button(order_tools, "前へ", _move_part_layers.bind(1))
	_part_forward.name = "MotionPartForward"
	_part_backward = _button(order_tools, "奥へ", _move_part_layers.bind(-1))
	_part_backward.name = "MotionPartBackward"
	_part_lock = _button(order_tools, "固定", _toggle_part_lock)
	_part_lock.name = "MotionPartLock"
	_part_lock.tooltip_text = "作業中だけ画像の編集、削除、前後移動を固定します。"
	var visibility_tools := HBoxContainer.new()
	layers.add_child(visibility_tools)
	_part_show_preview = _button(visibility_tools, "一時非表示", _toggle_part_preview)
	_part_show_preview.name = "MotionPartTemporary"
	_part_show_preview.tooltip_text = "この編集画面の下見だけで画像を隠します。"
	_part_show_saved = _button(visibility_tools, "保存で隠す", _toggle_part_saved)
	_part_show_saved.name = "MotionPartVisible"
	_part_show_saved.tooltip_text = "現在の向きでの表示を作品に保存し、演出や戦闘にも反映します。"
	_part_status = _label(layers, "")
	_part_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_part_tabs.tab_changed.connect(func(_tab: int): _rebuild())


func part_preview_visible(id: String) -> bool:
	return not _part_hidden.has(id)


func part_editable(id: String) -> bool:
	return not _part_locked.has(id)


# 小さい順に描く。番号が同じ画像は作品内の順が決める。
func _parts_in_order() -> Array:
	var ordered: Array = draft.parts.duplicate()
	var indices := {}
	for i in ordered.size():
		indices[ordered[i].id] = i
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		var first := Rig.part_order(a, facing)
		var second := Rig.part_order(b, facing)
		return first < second if first != second else indices[a.id] < indices[b.id])
	return ordered


func _rebuild_part_layers() -> void:
	_updating_parts = true
	_part_list.clear()
	var query := _part_search.text.strip_edges().to_lower()
	var shown := {}
	var ordered := _parts_in_order()
	ordered.reverse()
	for part: Dictionary in ordered:
		var bone := _record(draft.bones, part.bone)
		var caption := "%s   ·   %s" % [part.name, bone.get("name", part.bone)]
		if not query.is_empty() and not (caption + " " + str(part.id) + " " + str(part.bone)).to_lower().contains(query):
			continue
		shown[part.id] = true
		var marks := PackedStringArray()
		if _part_locked.has(part.id):
			marks.append("固定")
		if _part_hidden.has(part.id):
			marks.append("一時非表示")
		if not Rig.part_visible(part, facing):
			marks.append("保存非表示")
		var row := _part_list.add_item(caption if marks.is_empty() else "%s  [%s]" % [caption, "・".join(marks)])
		_part_list.set_item_metadata(row, part.id)
		_part_list.set_item_tooltip(row, "%s\n%s" % [caption, "・".join(marks)] if not marks.is_empty() else caption)
		if _part_selection.has(part.id):
			_part_list.select(row, false)
	for id: String in _part_selection.keys():
		if not shown.has(id):
			_part_selection.erase(id)
	_updating_parts = false
	_sync_part_layer_tools()


func _part_row_selected(index: int, selected: bool) -> void:
	if _updating_parts:
		return
	_part_selection.clear()
	for row in _part_list.get_selected_items():
		_part_selection[_part_list.get_item_metadata(row)] = true
	if selected:
		part_id = _part_list.get_item_metadata(index)
	elif not _part_selection.has(part_id):
		part_id = str(_part_selection.keys()[0]) if not _part_selection.is_empty() else ""
	if not part_id.is_empty():
		bone_id = _record(draft.parts, part_id).bone
	_sync_primary_key()
	_rebuild_fields()
	_sync_part_layer_tools()
	_refresh()


func _sync_part_layer_tools() -> void:
	var editing := false
	var any_hidden := false
	var any_invisible := false
	var any_locked := false
	for id: String in _part_selection:
		editing = editing or part_editable(id)
		any_hidden = any_hidden or not part_preview_visible(id)
		any_locked = any_locked or not part_editable(id)
		any_invisible = any_invisible or not Rig.part_visible(_record(draft.parts, id), facing)
	_part_forward.disabled = not editing
	_part_backward.disabled = not editing
	var order_blocked := ""
	if _part_selection.is_empty():
		order_blocked = "画像を選ぶと重なり順を変更できます。"
	elif not editing:
		order_blocked = "選んだ画像の固定を解除すると重なり順を変更できます。"
	_part_forward.tooltip_text = "選んだ画像を一段前へ移動します。" if order_blocked.is_empty() else order_blocked
	_part_backward.tooltip_text = "選んだ画像を一段奥へ移動します。" if order_blocked.is_empty() else order_blocked
	for button: Button in [_part_show_preview, _part_show_saved, _part_lock]:
		button.disabled = _part_selection.is_empty()
	_part_show_preview.text = "一時表示" if any_hidden else "一時非表示"
	_part_show_saved.text = "保存で表示" if any_invisible else "保存で隠す"
	_part_lock.text = "固定解除" if any_locked else "固定"
	_part_status.text = "%s   %d件選択" % ["奥向き" if facing == "far" else "手前向き", _part_selection.size()]


func _toggle_part_lock() -> void:
	_toggle_part_editor_state(_part_locked)
	_rebuild_fields()


func _toggle_part_preview() -> void:
	_toggle_part_editor_state(_part_hidden)


func _toggle_part_editor_state(state: Dictionary) -> void:
	var clear := _part_selection.keys().any(func(id: String) -> bool: return state.has(id))
	for id: String in _part_selection:
		if clear:
			state.erase(id)
		else:
			state[id] = true
	_rebuild_part_layers()
	_canvas.queue_redraw()


func _toggle_part_saved() -> void:
	var visible := _part_selection.keys().any(func(id: String) -> bool:
		return not Rig.part_visible(_record(draft.parts, id), facing))
	var field := Rig.visibility_field(facing)
	begin_edit()
	for id: String in _part_selection:
		var part := _record(draft.parts, id)
		if visible:
			part.erase(field)
		else:
			part[field] = false
	end_edit()
	_rebuild_part_layers()


# 選んだまとまりを1段ずつ動かす。選んだ絵どうしの前後関係は保つ。
func _move_part_layers(direction: int) -> void:
	var ordered := _parts_in_order()
	var changed := false
	var start := ordered.size() - 2 if direction > 0 else 1
	var finish := -1 if direction > 0 else ordered.size()
	for i in range(start, finish, -direction):
		var id: String = ordered[i].id
		var next: String = ordered[i + direction].id
		if _part_selection.has(id) and part_editable(id) and not _part_selection.has(next):
			var part: Dictionary = ordered[i]
			ordered[i] = ordered[i + direction]
			ordered[i + direction] = part
			changed = true
	if not changed:
		return
	begin_edit()
	var field := "order_far" if facing == "far" else "order_near"
	for i in ordered.size():
		var part: Dictionary = ordered[i]
		if facing != "far" and not part.has("order_far"):
			part.order_far = Rig.part_order(part, "far")
		part[field] = i
	end_edit()
	_rebuild_part_layers()
	_rebuild_fields()


# 再生位置を使う区間指定と、タイムラインの表示範囲を変える操作を並べる。
func _make_preview_controls(transport: Container) -> void:
	var bounds := HBoxContainer.new()
	transport.add_child(bounds)
	_range_start_button = _button(bounds, "始点を置く", _set_preview_bound.bind(true))
	_range_start_button.name = "MotionRangeStart"
	_range_start_button.tooltip_text = "再生位置を始点にします。終点より前で指定できます。"
	_range_end_button = _button(bounds, "終点を置く", _set_preview_bound.bind(false))
	_range_end_button.name = "MotionRangeEnd"
	_range_end_button.tooltip_text = "再生位置を終点にします。始点より後で指定できます。"
	_range_loop_button = _button(bounds, "区間ループ", _toggle_preview_loop)
	_range_loop_button.name = "MotionRangeLoop"
	_range_loop_button.toggle_mode = true
	_range_loop_button.tooltip_text = "指定した区間だけをくり返して下見します。"
	_range_label = _label(bounds, "")
	_range_label.name = "MotionRangeLabel"

	var view := HBoxContainer.new()
	transport.add_child(view)
	_label(view, "時間軸")
	var zoom_out := _button(view, "縮小", _timeline.zoom_view.bind(0.5))
	zoom_out.name = "MotionTimelineZoomOut"
	var zoom_in := _button(view, "拡大", _timeline.zoom_view.bind(2.0))
	zoom_in.name = "MotionTimelineZoomIn"
	var left := _button(view, "←", _timeline.pan_view.bind(-0.5))
	left.name = "MotionTimelinePanLeft"
	left.tooltip_text = "表示範囲の半分だけ前へ移動します。"
	var right := _button(view, "→", _timeline.pan_view.bind(0.5))
	right.name = "MotionTimelinePanRight"
	right.tooltip_text = "表示範囲の半分だけ後へ移動します。"
	_button(view, "全体", _timeline.reset_view).name = "MotionTimelineFit"

# 前後コマは作業中の表示設定として扱い、作品や編集履歴に入れない。
func _make_onion_controls(transport: Container) -> void:
	var row := HBoxContainer.new()
	transport.add_child(row)
	var toggle := CheckButton.new()
	toggle.name = "MotionOnionEnabled"
	toggle.text = "前後コマ"
	toggle.tooltip_text = "再生位置から1コマずつ離れた姿勢を重ねます。前は青、後は桃色です。"
	row.add_child(toggle)
	var settings := HBoxContainer.new()
	settings.hide()
	row.add_child(settings)
	_onion_number(settings, "前", "MotionOnionBefore", 1, 4, func(value: float) -> void:
		_onion_counts.x = int(value)
		_canvas.queue_redraw(), Canvas.ONION_BEFORE)
	_onion_number(settings, "後", "MotionOnionAfter", 1, 4, func(value: float) -> void:
		_onion_counts.y = int(value)
		_canvas.queue_redraw(), Canvas.ONION_AFTER)
	_onion_number(settings, "濃さ（%）", "MotionOnionOpacity", 35, 100, func(value: float) -> void:
		_onion_opacity = value / 100.0
		_canvas.queue_redraw())
	toggle.toggled.connect(func(active: bool) -> void:
		_onion_enabled = active
		settings.visible = active
		_canvas.queue_redraw())


func _onion_number(row: Container, title: String, id: String, initial: int, maximum: int,
		change: Callable, color := Color.WHITE) -> void:
	var caption := _label(row, title)
	caption.add_theme_color_override("font_color", color)
	var field := SpinBox.new()
	field.name = id
	field.min_value = 0
	field.max_value = maximum
	field.step = 1
	field.value = initial
	field.custom_minimum_size.x = 54
	field.value_changed.connect(change)
	row.add_child(field)


# 一括操作をタイムラインのすぐ上に置き、現在の選択と移動量を確認できるようにする。
func _make_key_batch_controls(parent: Container) -> void:
	var row := HBoxContainer.new()
	parent.add_child(row)
	_label(row, "選択キー")
	var delta := SpinBox.new()
	delta.name = "MotionSelectedKeyDelta"
	delta.min_value = -60.0
	delta.max_value = 60.0
	delta.step = 0.001
	delta.suffix = "秒"
	delta.custom_minimum_size.x = 94.0
	delta.tooltip_text = "選んだキーを一緒に動かす時間。負の数で前へ移動します。"
	row.add_child(delta)
	var move := _button(row, "移動", func(): move_selected_keys(delta.value))
	move.name = "MotionMoveSelectedKeys"
	move.tooltip_text = "選んだキーを指定した秒数だけ移動"
	var copy := _button(row, "複製", duplicate_selected_keys)
	copy.name = "MotionDuplicateSelectedKeys"
	copy.tooltip_text = "選んだキーのうち最初の一つを再生位置に合わせて複製します。"
	var remove := _button(row, "削除", delete_selected_keys)
	remove.name = "MotionDeleteSelectedKeys"
	remove.tooltip_text = "選んだキーをまとめて削除"
	var clear := _button(row, "解除", _clear_selected_keys)
	clear.tooltip_text = "選んだキーの選択を解除"
	_batch_buttons.assign([move, copy, remove, clear])
	for button: Button in _batch_buttons:
		button.set_meta(&"action_hint", button.tooltip_text)
	_batch_status = _label(row, "")
	_batch_status.name = "MotionSelectedKeyStatus"
	_batch_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_batch_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


# 編集できる空の骨組みと、3種類の動きの欄を用意する。
func _new_draft() -> void:
	var clips := {}
	for id in ["idle", "walk", "spear"]:
		clips[id] = {"duration": 1.0, "loop": id != "spear", "tracks": {}}
	clips.spear.spear = {"bone": "root", "from": [0, 0], "to": [32, -12],
		"keys": [[0.0, 0.0, "in"], [0.3, 1.0, "out"], [1.0, 0.0]], "hit_start": 0.22, "hit_end": 0.44}
	_set_document({"format": "vahren-motion", "version": 1, "name": "新しい動き",
		"bones": [{"id": "root", "name": "足元", "parent": "", "x": 0, "y": 0,
			"rotation": 0, "scale_x": 1, "scale_y": 1}],
		"parts": [], "clips": clips}, "", false)

# 表示中の動きを止めて新しい文書へ切り替える。
func _set_document(data: Dictionary, path: String, reference: bool) -> void:
	pause()
	draft = data
	for bone: Dictionary in draft.bones:
		bone.merge({"name": bone.id, "parent": "", "x": 0, "y": 0})
	for part: Dictionary in draft.parts:
		part.merge({"name": part.id, "pivot": [0, 0], "order_near": 0,
			"order_far": part.get("order_near", 0)})
		for key: String in ["image", "image_far"]:
			if not str(part.get(key, "")).is_empty():
				part[key] = Rig.image_path(path, str(part[key]))
	for table: String in IMAGE_VARIANTS:
		for photos: Dictionary in draft.get(table, {}).values():
			for id: String in photos:
				photos[id] = Rig.image_path(path, photos[id])
	expression_id = ""
	mouth_id = ""
	_saved_pose_selection = ""
	_clip_origins.clear()
	_part_selection.clear()
	_part_hidden.clear()
	_part_locked.clear()
	_angle_part = ""
	_angle_target = -1
	_angle_preview = true
	_part_search.set_text("")
	for clip: Dictionary in draft.clips.values():
		clip.merge({"tracks": {}})
	document_path = path
	_reference = reference
	_saved = draft.duplicate(true)
	_ik_enabled = false
	_ik_bend = 1
	_ik_has_target = false
	_foot_lock_message = ""
	_undo.clear()
	_redo.clear()
	_before.clear()
	bone_id = "" if draft.bones.is_empty() else draft.bones[0].id
	part_id = ""
	corner_index = 0
	mesh_index = 4
	playhead = 0.0
	_reset_preview()
	key_index = -1
	_selected_keys.clear()
	_batch_problem = ""
	_canvas.reset_textures()
	_rebuild()

# 変更した文書の切り替え前に、保存忘れを確認する。
func _discard_then(action: Callable) -> void:
	if draft == _saved:
		action.call()
		return
	var confirm := ConfirmationDialog.new()
	if _scene_copy:
		confirm.name = &"MotionSceneDiscardConfirmation"
	confirm.title = "動きの編集"
	confirm.dialog_text = "保存していない変更を破棄して続けますか？"
	add_child(confirm)
	confirm.confirmed.connect(action)
	confirm.confirmed.connect(confirm.queue_free)
	confirm.canceled.connect(confirm.queue_free)
	confirm.popup_centered()

# ファイルから読み、無効な文書でも現在の編集を保持する。
func _load_draft(path: String, reference := false) -> void:
	var data := Rig.load_file(path)
	if data.is_empty():
		_status.text = "開けませんでした  " + path.get_file()
		return
	_set_document(data, path, reference)

# ボタンやメニューから OS 上のファイルを選ぶ。
func _file_dialog(title_text: String, mode: FileDialog.FileMode, filter: String, selected: Callable,
		id: StringName = &"") -> void:
	var dialog := FileDialog.new()
	if not id.is_empty():
		dialog.name = id
	dialog.title = title_text
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = mode
	dialog.filters = PackedStringArray([filter])
	if not _last_dir.is_empty():
		dialog.current_dir = _last_dir
	add_child(dialog)
	if mode == FileDialog.FILE_MODE_OPEN_FILES:
		dialog.files_selected.connect(_on_files_selected.bind(selected, dialog))
	else:
		dialog.file_selected.connect(_on_file_selected.bind(selected, dialog))
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered_ratio(0.65)

# 次の選択でも、開いていたフォルダーを使う。
func _on_file_selected(path: String, selected: Callable, dialog: FileDialog) -> void:
	_last_dir = path.get_base_dir()
	dialog.hide()
	selected.call(path)
	dialog.queue_free()

func _on_files_selected(paths: PackedStringArray, selected: Callable, dialog: FileDialog) -> void:
	dialog.hide()
	if not paths.is_empty():
		_last_dir = paths[0].get_base_dir()
		selected.call(paths)
	dialog.queue_free()


func _choose_open() -> void:
	_file_dialog("動きの文書を開く", FileDialog.FILE_MODE_OPEN_FILE, "*.json ; 動き", _load_draft)

func _choose_save() -> void:
	var title := "動きを新しい名前で保存して演出へ戻る" if _scene_copy else "動きの文書を保存"
	_file_dialog(title, FileDialog.FILE_MODE_SAVE_FILE, "*.json ; 動き", _save_to,
		&"MotionSceneSaveFile" if _scene_copy else &"")

func _choose_part() -> void:
	var bone := _record(draft.bones, bone_id)
	if bone.is_empty():
		_status.text = "先に取り付け先の骨を選んでください"
		return
	_file_dialog("%s に PNG を追加（複数可）" % bone.name, FileDialog.FILE_MODE_OPEN_FILES,
		"*.png ; 画像パーツ", _add_parts.bind(bone_id))

# 選んだ動き・向き・表情を、書き出し窓へひと組として渡す。
func _open_atlas() -> void:
	var dialog := AtlasDialog.new()
	dialog.name = "MotionAtlasDialog"
	dialog.document = draft.duplicate(true)
	dialog.document_path = document_path
	dialog.clip = clip_id
	dialog.clip_label = CLIPS.get(clip_id, clip_id)
	dialog.facing = facing
	dialog.expression = expression_id
	dialog.mouth = mouth_id
	add_child(dialog)
	dialog.popup_centered(Vector2i(520, 420))

# 見本は別名で保存する。
func save_current() -> void:
	if document_path.is_empty() or _reference:
		_choose_save()
	else:
		_save_to(document_path)

# 文書と同じ場所に画像を置き、別のPCでも相対パスで再現できるようにする。
func _save_to(path: String) -> void:
	if path.get_extension().to_lower() != "json":
		path += ".json"
	if _scene_copy and FileAccess.file_exists(path):
		_status.text = "この名前は使われています。新しいファイル名を指定してください"
		return
	if _reference and ProjectSettings.globalize_path(path).simplify_path() == ProjectSettings.globalize_path(document_path).simplify_path():
		_status.text = "見本と別の場所に保存してください"
		return
	var data := draft.duplicate(true)
	var error := Rig.validate(data)
	if not error.is_empty():
		_status.text = "保存できません  " + error
		return
	var folder := path.get_file().get_basename() + "_parts"
	for index in data.parts.size():
		var part: Dictionary = data.parts[index]
		for key: String in ["image", "image_far"]:
			var image := str(part.get(key, ""))
			if image.is_empty():
				continue
			var relative := _copy_image(path, folder, image, "%d_%s" % [index + 1, key])
			if relative.is_empty():
				_status.text = "画像を保存できません  " + str(part.name)
				return
			part[key] = relative
	for table: String in IMAGE_VARIANTS:
		var number := 0
		var stem := "expression" if table == "expressions" else "mouth"
		for photos: Dictionary in data.get(table, {}).values():
			number += 1
			for index in data.parts.size():
				var id: String = data.parts[index].id
				if not photos.has(id):
					continue
				var relative := _copy_image(path, folder, photos[id], "%s_%d_%d" % [stem, number, index + 1])
				if relative.is_empty():
					_status.text = "%sの画像を保存できません" % IMAGE_VARIANTS[table]
					return
				photos[id] = relative
	if Rig.save_file(path, data) != OK:
		_status.text = "保存できません  " + path.get_file()
		return
	document_path = path
	_reference = false
	_saved = draft.duplicate(true)
	_canvas.reset_textures()
	_refresh()
	if _scene_copy:
		scene_copy_saved.emit(path)

# 画像を上書きせず、文書からたどれる相対パスを返す。
func _copy_image(target: String, folder: String, image: String, stem: String) -> String:
	var source := ProjectSettings.globalize_path(_image_path(image)).simplify_path()
	var directory := ProjectSettings.globalize_path(target.get_base_dir()).simplify_path()
	if source.get_base_dir() == directory and FileAccess.file_exists(source):
		return source.get_file()
	var extension := source.get_extension()
	var relative := folder.path_join(stem + "." + extension)
	var absolute := directory.path_join(relative)
	var index := 2
	var bytes := FileAccess.get_file_as_bytes(source)
	if bytes.is_empty():
		return ""
	while FileAccess.file_exists(absolute):
		if absolute == source or FileAccess.get_file_as_bytes(absolute) == bytes:
			return relative
		relative = folder.path_join("%s_%d.%s" % [stem, index, extension])
		absolute = directory.path_join(relative)
		index += 1
	if DirAccess.make_dir_recursive_absolute(absolute.get_base_dir()) != OK:
		return ""
	return relative if DirAccess.copy_absolute(source, absolute) == OK else ""

# 画像の参照元を明示し、別名保存や履歴を通しても読み取れるようにする。
func _image_path(path: String) -> String:
	return Rig.image_path(document_path, path)

func part_texture(path: String) -> Texture2D:
	return Rig.read_image(document_path, path)

# ドラッグや曲線編集の一連の変更をひとつの履歴にする。
func begin_edit() -> void:
	if _before.is_empty():
		_before = draft.duplicate(true)

func end_edit() -> void:
	if not _before.is_empty() and draft != _before:
		_undo.append(_before)
		_redo.clear()
		if _undo.size() > 50:
			_undo.pop_front()
	_before = {}
	_prune_selected_keys()
	_refresh()

func undo() -> void:
	_restore(_undo, _redo)

func redo() -> void:
	_restore(_redo, _undo)

func _restore(source: Array[Dictionary], destination: Array[Dictionary]) -> void:
	_finish_mesh_weight_drag()
	if source.is_empty():
		return
	pause()
	destination.append(draft)
	draft = source.pop_back()
	_ik_has_target = false
	_foot_lock_message = ""
	key_index = -1
	_selected_keys.clear()
	_batch_problem = ""
	_rebuild()

func _record(collection: Array, id: String) -> Dictionary:
	for item: Dictionary in collection:
		if item.id == id:
			return item
	return {}

# 安定したIDを画面上の名前と分ける。
func _next_id(prefix: String, collection: Array) -> String:
	var index := 1
	while not _record(collection, prefix + str(index)).is_empty():
		index += 1
	return prefix + str(index)

func add_bone() -> void:
	begin_edit()
	var id := _next_id("bone", draft.bones)
	var parent := bone_id if not _record(draft.bones, bone_id).is_empty() else ""
	draft.bones.append({"id": id, "name": "骨 " + id.trim_prefix("bone"),
		"parent": parent, "x": 8 if not parent.is_empty() else 0, "y": -8 if not parent.is_empty() else 0,
		"rotation": 0, "scale_x": 1, "scale_y": 1})
	bone_id = id
	part_id = ""
	end_edit()
	_rebuild()

func add_part(path: String) -> void:
	_add_parts(PackedStringArray([path]), bone_id)


# 下見を開ける画像だけをまとめて取り込み、途中失敗で作品を半端に変えない。
func _add_parts(paths: PackedStringArray, owner: String) -> void:
	if paths.is_empty():
		return
	if _record(draft.bones, owner).is_empty():
		_status.text = "先に取り付け先の骨を選んでください"
		return
	var centers: Array[Vector2] = []
	for path: String in paths:
		var image := _read_part_png(path)
		if image == null:
			_status.text = "PNG を開けませんでした  " + path.get_file()
			return
		centers.append(Vector2(image.get_size()) / 2.0)
	var near_order := -1
	var far_order := -1
	for part: Dictionary in draft.parts:
		near_order = maxi(near_order, Rig.part_order(part, "near"))
		far_order = maxi(far_order, Rig.part_order(part, "far"))
	begin_edit()
	bone_id = owner
	_part_selection.clear()
	for i in paths.size():
		part_id = _next_id("part", draft.parts)
		draft.parts.append({"id": part_id, "name": paths[i].get_file().get_basename(), "image": _image_path(paths[i]),
			"bone": owner, "x": 0, "y": 0, "pivot": [centers[i].x, centers[i].y],
			"order_near": near_order + i + 1, "order_far": far_order + i + 1})
		_part_selection[part_id] = true
	end_edit()
	if paths.size() > 1:
		_part_search.set_text("")
		_part_tabs.current_tab = 1
	_rebuild()


func _read_part_png(path: String) -> Image:
	var absolute := _image_path(path)
	if path.get_extension().to_lower() != "png" or not FileAccess.file_exists(absolute):
		return null
	var image := Image.new()
	return image if image.load(absolute) == OK else null


# 使用中の骨を誤って消さない。孤立した骨のキーは同じ履歴で消す。
func _remove_selected() -> void:
	if not part_id.is_empty():
		if not part_editable(part_id):
			return
		begin_edit()
		draft.parts.erase(_record(draft.parts, part_id))
		for table: String in IMAGE_VARIANTS:
			for photos: Dictionary in draft.get(table, {}).values():
				photos.erase(part_id)
		for clip: Dictionary in draft.clips.values():
			var spear: Dictionary = clip.get("spear", {})
			if spear.get("part") == part_id:
				spear.erase("part")
		_part_hidden.erase(part_id)
		_part_selection.erase(part_id)
		part_id = ""
	elif not bone_id.is_empty():
		for item: Dictionary in draft.bones:
			if item.parent == bone_id:
				_status.text = "子の骨を先に付け替えてください"
				return
		for item: Dictionary in draft.parts:
			if item.bone == bone_id:
				_status.text = "画像パーツを先に付け替えてください"
				return
			if bone_id in item.get("corner_bones", []):
				_status.text = "四隅につないだ骨を先に付け替えてください"
				return
			if item.get("angle_correction", {}).get("bone") == bone_id:
				_status.text = "角度補正に使う骨を先に変更してください"
				return
			for pin: Dictionary in _angle_pins(item):
				if pin.get("angle_correction", {}).get("bone") == bone_id:
					_status.text = "頂点の角度補正に使う骨を先に変更してください"
					return
				if pin.get("bone", "") == bone_id or pin.get("blend", {}).get("bone", "") == bone_id:
					_status.text = "メッシュの頂点につないだ骨を先に付け替えてください"
					return
		for clip_data: Dictionary in draft.clips.values():
			if clip_data.get("spear", {}).get("bone", "") == bone_id:
				_status.text = "槍の取り付け先を変更してください"
				return
		begin_edit()
		for clip_data: Dictionary in draft.clips.values():
			clip_data.tracks.erase(bone_id)
		var pairs: Array = draft.get("mirror_pairs", [])
		_store_mirror_pairs(pairs.filter(func(pair: Array) -> bool: return not bone_id in pair))
		for pose: Dictionary in draft.get("saved_poses", {}).values():
			pose.erase(bone_id)
		draft.bones.erase(_record(draft.bones, bone_id))
		bone_id = "" if draft.bones.is_empty() else draft.bones[0].id
	end_edit()
	_rebuild()

# 動きの描画と時間は、すべて同じ評価結果を使う。
func current_pose() -> Dictionary:
	return _pose(_ik_result.rotations if _ik_has_target and _ik_result.get("ok", false) else {})


# 回転を下見するときも、標準の動きと同じ方法でパーツまで評価する。
func _pose(rotations: Dictionary, at: float = -1.0) -> Dictionary:
	var seconds := playhead if at < 0.0 else at
	var document := draft
	var clip := current_clip()
	# ループでも時間軸の右端は最後のキーそのものを見せる。
	var at_end: bool = moving and clip.get("loop", false) and is_equal_approx(seconds, length_seconds())
	if at_end or not rotations.is_empty():
		clip = _ik_keyed_clip(clip, rotations) if not rotations.is_empty() else clip.duplicate()
		if at_end:
			clip.loop = false
		var clips: Dictionary = draft.clips.duplicate()
		clips[clip_id] = clip
		document = draft.duplicate()
		document.clips = clips
	return Rig.sample(document, clip_id if moving else "", seconds, facing, null, expression_id, mouth_id, _angle_preview)


# 遠いコマを先に薄く描く。クリップ端の外側は、くり返しの動きでも表示しない。
func onion_samples() -> Array[Dictionary]:
	var samples: Array[Dictionary] = []
	if not moving or not _onion_enabled or _onion_opacity == 0.0 or current_clip().is_empty():
		return samples
	var duration := length_seconds()
	for distance in range(maxi(_onion_counts.x, _onion_counts.y), 0, -1):
		for side: int in [-1, 1]:
			if distance > (_onion_counts.x if side < 0 else _onion_counts.y):
				continue
			var seconds := playhead + side * distance * Timeline.FRAME_SECONDS
			if seconds < -0.000001 or seconds > duration + 0.000001:
				continue
			seconds = clampf(seconds, 0.0, duration)
			samples.append({"seconds": seconds, "before": side < 0, "opacity": _onion_opacity / distance,
				"pose": _pose({}, seconds)})
	return samples


func current_clip() -> Dictionary:
	return draft.clips.get(clip_id, {})

func length_seconds() -> float:
	return float(current_clip().get("duration", 1.0))

func seek(value: float) -> void:
	var next := clampf(value, 0.0, length_seconds())
	if not is_equal_approx(next, playhead):
		_ik_has_target = false
	playhead = next
	_refresh()

func pause() -> void:
	_playing = false
	set_process(false)
	if _play_button != null:
		_play_button.text = "▶ 再生"

# 作品または動きの切り替えでは、新しい動き全体を表示して下見を始める。
func _reset_preview() -> void:
	_preview_duration = length_seconds()
	preview_start = 0.0
	preview_end = _preview_duration
	preview_loop = false
	_range_loop_button.set_pressed_no_signal(false)
	_timeline.reset_view()

# 区間の長さが正のときだけ、現在の再生位置を端点として採用する。
func _set_preview_bound(start: bool) -> void:
	if start and playhead < preview_end:
		preview_start = playhead
	elif not start and playhead > preview_start:
		preview_end = playhead
	_foot_lock_message = ""
	_refresh()

# 再生中に区間ループに切り替えたときは、その場で区間に入る。
func _toggle_preview_loop() -> void:
	preview_loop = _range_loop_button.button_pressed
	if _playing and preview_loop and (playhead < preview_start or playhead >= preview_end):
		seek(preview_start)
	else:
		_refresh()

func _toggle_play() -> void:
	if _playing:
		pause()
		return
	if preview_loop and (playhead < preview_start or playhead >= preview_end):
		seek(preview_start)
	elif not preview_loop and playhead >= length_seconds():
		seek(0.0)
	_playing = true
	_play_button.text = "Ⅱ 一時停止"
	set_process(true)

func _process(delta: float) -> void:
	var next := playhead + delta
	if preview_loop:
		var offset := 0.0 if playhead < preview_start or playhead >= preview_end else playhead - preview_start
		next = preview_start + fposmod(offset + delta, preview_end - preview_start)
	elif next >= length_seconds():
		if current_clip().get("loop", false):
			next = fposmod(next, length_seconds())
		else:
			pause()
	seek(next)

# 文字入力やボタン操作に使われなかった Space だけを再生に割り当てる。
func _unhandled_key_input(event: InputEvent) -> void:
	if moving and is_visible_in_tree() and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_SPACE and not event.ctrl_pressed and not event.shift_pressed and not event.alt_pressed and not event.meta_pressed:
		_toggle_play()
		get_viewport().set_input_as_handled()

func _change_phase(id: String) -> void:
	pause()
	moving = id == "motion"
	_ik_has_target = false
	_rebuild()

func _change_facing(id: String) -> void:
	facing = id
	_rebuild_part_layers()
	if not moving:
		_rebuild_fields()
	_refresh()

func _select_clip(id: String) -> void:
	pause()
	clip_id = id
	_ik_has_target = false
	_foot_lock_message = ""
	if property == "extension" and not current_clip().has("spear"):
		property = "rotation"
	playhead = 0.0
	_reset_preview()
	key_index = -1
	_selected_keys.clear()
	_batch_problem = ""
	_rebuild()

# ファイル操作、下見の選択欄、道具の境目を示す。
func _toolbar_divider(row: Control, node_id: StringName) -> void:
	var divider := VSeparator.new()
	divider.name = node_id
	divider.custom_minimum_size.x = 10
	row.add_child(divider)

func _label(container: Control, caption: String) -> Label:
	var label := Label.new()
	label.text = caption
	container.add_child(label)
	return label

func _button(container: Control, caption: String, action: Callable) -> Button:
	var button := Button.new()
	button.text = caption
	button.pressed.connect(action)
	container.add_child(button)
	return button

func _choices(container: Control, items: Dictionary, value: String, change: Callable) -> OptionButton:
	var button := OptionButton.new()
	for id: String in items:
		button.add_item(str(items[id]))
		button.set_item_metadata(button.item_count - 1, id)
		if id == value:
			button.select(button.item_count - 1)
	button.item_selected.connect(func(index: int): change.call(button.get_item_metadata(index)))
	container.add_child(button)
	return button

func _refresh() -> void:
	_refresh_preview_range()
	_update_ik()
	_update_angle_readout()
	_clock.text = "%.2f / %.2f 秒  ·  %d コマ" % [playhead, length_seconds(), roundi(playhead * 30.0)]
	_status.text = str(draft.name) + ("  ● 未保存" if draft != _saved else "")
	_status.tooltip_text = _status.text
	_clip_picker.tooltip_text = "編集中の動き：" + _clip_picker.text
	_undo_button.disabled = _undo.is_empty()
	_undo_button.tooltip_text = "変更の履歴ができると使えます（Ctrl+Z）" if _undo_button.disabled else "直前の編集を元に戻す（Ctrl+Z）"
	_redo_button.disabled = _redo.is_empty()
	_redo_button.tooltip_text = "元に戻した履歴があると使えます（Ctrl+Y）" if _redo_button.disabled else "元に戻した編集をやり直す（Ctrl+Y）"
	_key_button.disabled = bone_id.is_empty() and property != "extension"
	_key_button.tooltip_text = "骨を選ぶとキーを追加できます。" if _key_button.disabled else "再生位置に編集中の値のキーを追加"
	for button: Button in _batch_buttons:
		button.disabled = _selected_keys.is_empty()
		button.tooltip_text = "時間の目盛りの下でキーを選ぶと使えます。" if button.disabled else String(button.get_meta(&"action_hint"))
	if not _batch_problem.is_empty():
		_batch_status.text = _batch_problem
	elif _selected_keys.is_empty():
		_batch_status.text = "選択なし"
	else:
		_batch_status.text = "%d個を選択" % _selected_keys.size()
	_batch_status.tooltip_text = "Shift＋クリックで追加・解除、Shift＋ドラッグで枠選択" if _selected_keys.is_empty() and _batch_problem.is_empty() else _batch_status.text
	_canvas.queue_redraw()
	_timeline.queue_redraw()

# 長さの編集や履歴の復元に合わせて端点を有効な範囲に保つ。
func _refresh_preview_range() -> void:
	var duration := length_seconds()
	if duration != _preview_duration:
		preview_end = duration if preview_end == _preview_duration else minf(preview_end, duration)
		if preview_start >= preview_end:
			preview_start = 0.0
		if playhead > duration:
			playhead = duration
			_ik_has_target = false
		_preview_duration = duration
	_range_start_button.disabled = playhead >= preview_end
	_range_end_button.disabled = playhead <= preview_start
	_range_label.text = "%.3f ～ %.3f 秒" % [preview_start, preview_end]



# 骨は親子関係で表示し、画像は対応する骨の下で選べる。
func _rebuild() -> void:
	_sync_clip_picker()
	_sync_variant_picker(_expression_picker, "expressions")
	_sync_variant_picker(_mouth_picker, "mouths")
	if not part_id.is_empty():
		var part := _record(draft.parts, part_id)
		if part.is_empty():
			part_id = ""
		else:
			bone_id = part.bone
	if _record(draft.bones, bone_id).is_empty():
		bone_id = "" if draft.bones.is_empty() else draft.bones[0].id
	_bottom.visible = moving
	_tree.clear()
	var root := _tree.create_item()
	var items := {}
	for bone: Dictionary in draft.bones:
		_add_tree_bone(bone, root, items)
	for part: Dictionary in draft.parts:
		var item := _tree.create_item(items.get(part.bone, root))
		item.set_text(0, "▧  " + str(part.name))
		item.set_metadata(0, ["part", part.id])
		if part.id == part_id:
			item.select(0)
	_rebuild_part_layers()
	_rebuild_fields()
	_refresh()

func _add_tree_bone(bone: Dictionary, root: TreeItem, items: Dictionary) -> TreeItem:
	if items.has(bone.id):
		return items[bone.id]
	var parent := _record(draft.bones, str(bone.parent))
	var item := _tree.create_item(root if parent.is_empty() else _add_tree_bone(parent, root, items))
	item.set_text(0, "◇  " + str(bone.name))
	item.set_metadata(0, ["bone", bone.id])
	items[bone.id] = item
	if part_id.is_empty() and bone.id == bone_id:
		item.select(0)
	return item

func _tree_selected() -> void:
	if _tree.get_selected() == null:
		return
	var value: Array = _tree.get_selected().get_metadata(0)
	if value[0] == "part":
		part_id = value[1]
		bone_id = _record(draft.parts, part_id).bone
	else:
		part_id = ""
		bone_id = value[1]
	_sync_primary_key()
	_rebuild_fields()
	_refresh()

# 各枠の名前、単位と値を並べる。
func _row(caption: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	_inspector_group.add_child(row)
	var label := _label(row, caption)
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return row

func _text(caption: String, value: String, callback: Callable) -> LineEdit:
	var field := LineEdit.new()
	field.custom_minimum_size.x = 160
	field.text = value
	field.text_submitted.connect(func(new_value: String):
		callback.call(new_value)
		field.release_focus())
	field.focus_exited.connect(func(): callback.call(field.text))
	_row(caption).add_child(field)
	return field

func _number(caption: String, value: float, callback: Callable, low := -4096.0, high := 4096.0, step := 0.1) -> SpinBox:
	var field := SpinBox.new()
	field.custom_minimum_size.x = 112
	field.min_value = low
	field.max_value = maxf(high, low)
	field.step = step
	field.value = value
	field.value_changed.connect(callback)
	_row(caption).add_child(field)
	return field

func _toggle(caption: String, value: bool, callback: Callable) -> CheckButton:
	var check := CheckButton.new()
	check.button_pressed = value
	check.toggled.connect(callback)
	_row(caption).add_child(check)
	return check

# 開閉だけを個人用の表示設定に記録し、作品と取り消し履歴を保つ。
func _inspector_section(id: String, caption: String, default_open := false) -> void:
	var header := Button.new()
	header.name = "MotionInspectorHeader_" + id
	header.alignment = HORIZONTAL_ALIGNMENT_LEFT
	header.toggle_mode = true
	_inspector.add_child(header)
	var body := VBoxContainer.new()
	body.name = "MotionInspectorBody_" + id
	_inspector.add_child(body)
	_inspector_group = body
	var expanded: bool = _inspector_prefs.get_value("sections", id, default_open) == true
	header.set_pressed_no_signal(expanded)
	_show_inspector_section(expanded, header, body, caption)
	header.toggled.connect(_toggle_inspector_section.bind(id, header, body, caption))

func _show_inspector_section(expanded: bool, header: Button, body: VBoxContainer, caption: String) -> void:
	header.text = ("▾  " if expanded else "▸  ") + caption
	header.tooltip_text = "たたむ" if expanded else "開く"
	body.visible = expanded

func _toggle_inspector_section(expanded: bool, id: String, header: Button, body: VBoxContainer, caption: String) -> void:
	_show_inspector_section(expanded, header, body, caption)
	_inspector_prefs.set_value("sections", id, expanded)
	_inspector_prefs.save(INSPECTOR_PREFS)

# リストやキャンバスから選んだ項目に応じて、関係のあるまとまりを表示する。
func _rebuild_fields() -> void:
	_finish_mesh_weight_drag()
	_ik_controls.clear()
	_angle_readout = null
	for child in _inspector.get_children():
		_inspector.remove_child(child)
		child.queue_free()
	_inspector_section("works", "作品", true)
	_text("作品名", str(draft.name), _write.bind(draft, "name")).name = "MotionWorkName"
	var part := _record(draft.parts, part_id)
	if not part.is_empty() and not part_editable(part_id):
		_inspector_section("part", "選んだパーツ", true)
		_label(_inspector_group, "%s（画像を固定中）" % part.name)
	elif not part.is_empty():
		if moving:
			if part.has("mesh") or part.has("mesh_topology"):
				_inspector_section("deform", "変形（四隅・格子・ピン）")
				if part.has("mesh"):
					_mesh_binding_fields(part)
				else:
					_topology_button(part)
				_weight_brush_button(part)
		else:
			_rebuild_part_fields(part)
		_inspector_section("angle", "角度補正")
		_angle_controls(part)
	if moving:
		_inspector_group = _inspector
		_motion_fields()
	elif part.is_empty():
		var bone := _record(draft.bones, bone_id)
		if not bone.is_empty():
			_rebuild_bone_fields(bone)

# 絵を組み立てるときの設定を、変形・素材・重ね順で分ける。
func _rebuild_part_fields(part: Dictionary) -> void:
	_inspector_section("part", "選んだパーツ", true)
	_text("名前", str(part.name), _write_name.bind(part))
	_choices(_row("骨"), _bone_options(), str(part.bone), _assign_bone.bind(part))
	_inspector_section("deform", "変形（四隅・格子・ピン）")
	if not part.has("mesh_topology"):
		_corner_fields(part)
		_mesh_fields(part)
	_topology_button(part)
	if part.has("mesh") or part.has("mesh_topology"):
		_weight_brush_button(part)
	_inspector_section("art", "絵（画像・ずれ・軸）")
	_part_image_fields(part)
	_variant_image_fields(part)
	_number("ずれ X（px）", float(part.get("x", 0)), _write.bind(part, "x"))
	_number("ずれ Y（px）", float(part.get("y", 0)), _write.bind(part, "y"))
	var slot := Rig.part_image_slot(part, facing)
	var pivot: Array = part.get("pivot_" + slot, part.get("pivot", [0, 0]))
	var axis_min := minf(-4096, minf(pivot[0], pivot[1]))
	var axis_max := maxf(4096, maxf(pivot[0], pivot[1]))
	_number("軸 X（px）", float(pivot[0]), _write_part_anchor_component.bind(part, slot, 0), axis_min, axis_max, 0.01)
	_number("軸 Y（px）", float(pivot[1]), _write_part_anchor_component.bind(part, slot, 1), axis_min, axis_max, 0.01)
	_inspector_section("order", "描く順")
	_number("描く順・手前向き", int(part.order_near), _write_int.bind(part, "order_near"), -1000, 1000, 1)
	_number("描く順・奥向き", int(part.order_far), _write_int.bind(part, "order_far"), -1000, 1000, 1)
	_label(_inspector_group, "絵を重ねる順は、小さい番号から。")

# 骨を選んだときに、親子関係と基準姿勢を編集する。
func _rebuild_bone_fields(bone: Dictionary) -> void:
	_inspector_section("bone", "選んだ骨", true)
	_text("名前", str(bone.name), _write_name.bind(bone))
	var keep_rest := _toggle("基準の姿勢を保つ", _keep_rest_on_reparent, _toggle_keep_rest_on_reparent)
	keep_rest.name = &"MotionBoneKeepRest"
	keep_rest.tooltip_text = "親を変えるとき、基準の姿勢の位置と向きを保ちます。動きのキーはそのままです。"
	var parents := {"": "なし"}
	var bones := _bone_options()
	for id: String in bones:
		if id == bone_id:
			continue
		if _is_descendant(id, bone_id):
			if _keep_rest_on_reparent:
				parents[id] = "%s（子孫）" % bones[id]
		else:
			parents[id] = bones[id]
	_choices(_row("親の骨"), parents, str(bone.parent), _write_parent.bind(bone)).name = &"MotionBoneParent"
	for key: String in PROPS:
		var scale := key.begins_with("scale")
		var value := float(bone.get(key, 1 if scale else 0))
		_number(str(PROPS[key]), value, _write.bind(bone, key), minf(value, 0.01 if scale else -4096.0),
			maxf(value, 100.0 if scale else 4096.0), 0.01 if scale else 0.1)
	_joint_limit_fields(bone)
	_label(_inspector_group, "絵の十字をドラッグして骨の軸を移動。")

# 手足を目標へ動かすときの範囲を、回転キーと同じ親基準の角度で設定する。
func _joint_limit_fields(bone: Dictionary) -> void:
	var check := CheckButton.new()
	check.name = "JointLimitEnabled"
	check.button_pressed = bone.has("limit_min_deg")
	check.toggled.connect(_set_joint_limit_enabled.bind(bone))
	_row("関節角度を制限").add_child(check)
	if not check.button_pressed:
		return
	var lower: float = bone.limit_min_deg
	var upper: float = bone.limit_max_deg
	_label(_inspector_group, "手先・足先でポーズを作るときの\n親の骨を基準にした回転角です。")
	var min_field := _number("最小角（度）", lower, _write.bind(bone, "limit_min_deg"), minf(-4096.0, lower), upper)
	var max_field := _number("最大角（度）", upper, _write.bind(bone, "limit_max_deg"), lower, maxf(4096.0, upper))
	min_field.name = "JointLimitMin"
	max_field.name = "JointLimitMax"
	min_field.allow_lesser = true
	max_field.allow_greater = true
	min_field.value_changed.connect(max_field.set_min)
	max_field.value_changed.connect(min_field.set_max)

# 解除時は両端を消し、有効化・解除のどちらもひとつの履歴にまとめる。
func _set_joint_limit_enabled(enabled: bool, bone: Dictionary) -> void:
	begin_edit()
	if enabled:
		var rest: float = bone.get("rotation", 0.0)
		bone.limit_min_deg = rest - 180.0
		bone.limit_max_deg = rest + 180.0
	else:
		bone.erase("limit_min_deg")
		bone.erase("limit_max_deg")
	end_edit()
	_rebuild_fields()

# 手前と同じ骨や軸を使い、奥向きで表示する絵だけを差し替える。
# 選んだパーツだけ四隅の変形を使う。空欄の骨はパーツの軸に従う。
func _corner_fields(part: Dictionary) -> void:
	var enabled := has_corners(part.id)
	var toggle := CheckButton.new()
	toggle.name = "MotionWarpEnabled"
	toggle.button_pressed = enabled
	toggle.tooltip_text = ("格子から四隅に切り替えると、角の主骨を残します" if part.has("mesh")
		else "四隅をドラッグしたり、隅ごとに別の骨を指定したりできます")
	toggle.toggled.connect(set_corner_enabled.bind(part.id))
	_row("四隅を変形").add_child(toggle)
	if not enabled:
		return
	var corner_picker := _choices(_row("動かす隅"), {"0": "左上", "1": "右上", "2": "右下", "3": "左下"},
		str(corner_index), func(id: String): select_corner(int(id)))
	corner_picker.name = "MotionWarpCorner"
	var bones := {"": "画像パーツと一緒"}
	bones.merge(_bone_options())
	var links: Array = part.get("corner_bones", ["", "", "", ""])
	var linked := _choices(_row("隅をつなぐ骨"), bones, String(links[corner_index]),
		set_corner_bone.bind(part.id, corner_index))
	linked.name = "MotionWarpBone"
	var offsets: Array = part.get("corner_offsets", [[0, 0], [0, 0], [0, 0], [0, 0]])
	var cell: Array = offsets[corner_index]
	_number("ずれ X（画像幅の%）", float(cell[0]) * 100.0,
		_set_corner_component.bind(part.id, corner_index, 0), -400.0, 400.0, 0.01).name = "MotionWarpOffsetX"
	_number("ずれ Y（画像高の%）", float(cell[1]) * 100.0,
		_set_corner_component.bind(part.id, corner_index, 1), -400.0, 400.0, 0.01).name = "MotionWarpOffsetY"


# 既存のパーツには切り替えたときだけ変形の項目を書き込む。
func has_corners(id: String) -> bool:
	var part := _record(draft.parts, id)
	return part.has("corner_bones") or part.has("corner_offsets")


func set_corner_enabled(enabled: bool, id: String) -> void:
	var part := _record(draft.parts, id)
	if part.is_empty() or part.has("mesh_topology") or enabled == has_corners(id):
		return
	begin_edit()
	if enabled:
		_ensure_corners(part)
		if part.has("mesh"):
			for i in 4:
				var pin: Dictionary = part.mesh[MESH_CORNERS[i]]
				part.corner_bones[i] = pin.get("bone", "")
				part.corner_offsets[i] = pin.get("offset", [0, 0]).duplicate()
			part.erase("mesh")
	else:
		part.erase("corner_bones")
		part.erase("corner_offsets")
	end_edit()
	_rebuild_fields()


func _ensure_corners(part: Dictionary) -> void:
	part.merge({"corner_bones": ["", "", "", ""], "corner_offsets": [[0, 0], [0, 0], [0, 0], [0, 0]]})


func select_corner(index: int) -> void:
	corner_index = clampi(index, 0, 3)
	_rebuild_fields()
	_refresh()


func set_corner_bone(bone: String, id: String, index: int) -> void:
	var part := _record(draft.parts, id)
	if part.is_empty() or (not bone.is_empty() and _record(draft.bones, bone).is_empty()):
		return
	begin_edit()
	_ensure_corners(part)
	part.corner_bones[index] = bone
	end_edit()


func _set_corner_component(percent: float, id: String, index: int, component: int) -> void:
	var part := _record(draft.parts, id)
	begin_edit()
	_ensure_corners(part)
	part.corner_offsets[index][component] = percent / 100.0
	end_edit()


# 画像の格子と、選んだピンの接続・位置を編集する。
func _mesh_fields(part: Dictionary) -> void:
	var toggle := CheckButton.new()
	toggle.name = "MotionMeshEnabled"
	toggle.button_pressed = part.has("mesh")
	toggle.tooltip_text = "角の設定を引き継ぎ、辺と中央にピンを追加します"
	toggle.toggled.connect(set_mesh_enabled.bind(part.id))
	_row("格子で変形（3×3）").add_child(toggle)
	if not part.has("mesh"):
		return
	_mesh_binding_fields(part)
	var current: Dictionary = part.mesh[mesh_index]
	var offset: Array = current.get("offset", [0, 0])
	var column := _row("骨の設定を列に適用")
	for i in 3:
		var button := _button(column, ["左列", "中央列", "右列"][i], _apply_mesh_column.bind(part.id, i))
		button.tooltip_text = "選んだピンの骨と影響度をこの列の3点に適用します"
	_number("ずれ X（画像幅の%）", float(offset[0]) * 100.0,
		_set_mesh_component.bind(part.id, mesh_index, 0), -400.0, 400.0, 0.01).name = "MotionMeshOffsetX"
	_number("ずれ Y（画像高の%）", float(offset[1]) * 100.0,
		_set_mesh_component.bind(part.id, mesh_index, 1), -400.0, 400.0, 0.01).name = "MotionMeshOffsetY"


# ポーズを再生する画面でも、同じピンの影響度を見ながら調整できる。
func _mesh_binding_fields(part: Dictionary) -> void:
	var pin := _choices(_row("動かすピン"), MESH_PIN_NAMES, str(mesh_index), _select_mesh_pin)
	pin.name = "MotionMeshPin"
	var bones := {"": "画像パーツと一緒"}
	bones.merge(_bone_options())
	var current: Dictionary = part.mesh[mesh_index]
	var bone := _choices(_row("ピンをつなぐ骨"), bones, String(current.get("bone", "")),
		_set_mesh_bone.bind(part.id, mesh_index))
	bone.name = "MotionMeshBone"
	var toggle := CheckButton.new()
	toggle.name = "MotionMeshBlendEnabled"
	toggle.button_pressed = current.has("blend")
	toggle.toggled.connect(_mesh_blend_enabled.bind(part, mesh_index))
	_row("2本の骨を混ぜる").add_child(toggle)
	if current.has("blend"):
		var blend: Dictionary = current.blend
		var sub := _choices(_row("副骨"), bones, String(blend.bone), _write.bind(blend, "bone"))
		sub.name = "MotionMeshSecondaryBone"
		_mesh_weight_fields(blend)


func _mesh_blend_enabled(enabled: bool, part: Dictionary, index: int) -> void:
	var pin: Dictionary = part.mesh[index]
	begin_edit()
	if enabled:
		var primary: String = pin.get("bone", "")
		if primary.is_empty():
			primary = part.bone
		var secondary := ""
		for other: Dictionary in draft.bones:
			if other.id != primary:
				secondary = other.id
				break
		pin.blend = {"bone": secondary, "weight": 0.5}
	else:
		pin.erase("blend")
	end_edit()
	_rebuild_fields()


# 横棒をドラッグし続けた変更は、元に戻す一回で取り消せる。
func _mesh_weight_fields(blend: Dictionary) -> void:
	var controls := _row("副骨の影響度")
	var slider := HSlider.new()
	slider.name = "MotionMeshWeightSlider"
	slider.min_value = 0.0
	slider.max_value = 100.0
	slider.step = 0.1
	slider.value = float(blend.weight) * 100.0
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.tooltip_text = "0%で主骨、100%で副骨の位置に合わせます"
	controls.add_child(slider)
	var field := SpinBox.new()
	field.name = "MotionMeshWeight"
	field.suffix = "%"
	controls.add_child(field)
	slider.share(field)
	slider.drag_started.connect(_start_mesh_weight_drag)
	slider.drag_ended.connect(_finish_mesh_weight_drag)
	field.value_changed.connect(_set_mesh_weight.bind(blend))


func _start_mesh_weight_drag() -> void:
	begin_edit()
	_mesh_weight_dragging = true


func _finish_mesh_weight_drag(_changed := false) -> void:
	if _mesh_weight_dragging:
		_mesh_weight_dragging = false
		end_edit()


func _set_mesh_weight(percent: float, blend: Dictionary) -> void:
	if _mesh_weight_dragging:
		blend.weight = percent / 100.0
		_refresh()
	else:
		_write(percent / 100.0, blend, "weight")


func has_mesh(id: String) -> bool:
	return _record(draft.parts, id).has("mesh")


# 四隅を残し、増えたピンの基準位置は元の三角形の上に置く。
func set_mesh_enabled(enabled: bool, id: String) -> void:
	var part := _record(draft.parts, id)
	if part.is_empty() or part.has("mesh_topology") or enabled == part.has("mesh"):
		return
	begin_edit()
	if enabled:
		var source_bones: Array = part.get("corner_bones", ["", "", "", ""])
		var source: Array = part.get("corner_offsets", [[0, 0], [0, 0], [0, 0], [0, 0]])
		var corners: Array[Vector2] = []
		for value: Array in source:
			corners.append(Vector2(value[0], value[1]))
		var pins := []
		for i in Rig.MESH_UVS.size():
			var uv: Vector2 = Rig.MESH_UVS[i]
			var delta := corners[0] * (1.0 - maxf(uv.x, uv.y)) + corners[2] * minf(uv.x, uv.y)
			delta += corners[1] * maxf(0.0, uv.x - uv.y) + corners[3] * maxf(0.0, uv.y - uv.x)
			var previous := MESH_CORNERS.find(i)
			pins.append({"bone": source_bones[previous] if previous >= 0 else "", "offset": [delta.x, delta.y]})
		part.mesh = pins
		part.erase("corner_bones")
		part.erase("corner_offsets")
	else:
		part.erase("mesh")
	end_edit()
	_rebuild_fields()


# 九点や四隅は、作者が適用したときにだけ任意メッシュへ置き換える。
func _angle_pins(part: Dictionary) -> Array:
	return part.get("mesh_topology", {}).get("vertices", part.get("mesh", []))


func angle_preview_vertex(id: String) -> int:
	return _angle_target if _angle_part == id and _angle_readout != null else -1


func _angle_settings(part: Dictionary, target: int) -> Dictionary:
	if target < 0:
		return part
	var pins := _angle_pins(part)
	return pins[target] if target < pins.size() else {}


func _angle_controls(part: Dictionary) -> void:
	var pins := _angle_pins(part)
	if _angle_part != part.id or _angle_target >= pins.size():
		_angle_part = part.id
		_angle_target = -1
	var targets := {"-1":"画像全体"}
	for i in pins.size():
		targets[str(i)] = "頂点 %d" % (i + 1)
	var target := _choices(_row("角度補正の対象"), targets, str(_angle_target), _select_angle_target)
	target.name = "MotionAngleTarget"
	_button(_inspector_group, "角度補正の曲線…", _open_angle_correction).name = "MotionAngleEdit"
	_toggle("下見に角度補正を反映", _angle_preview, _set_angle_preview).name = "MotionAnglePreview"
	_angle_readout = _label(_inspector_group, "")
	_angle_readout.name = "MotionAngleReadout"
	_angle_readout.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _select_angle_target(id: String) -> void:
	_angle_target = int(id)
	_refresh()


func _set_angle_preview(enabled: bool) -> void:
	_angle_preview = enabled
	_refresh()


func _update_angle_readout() -> void:
	if _angle_readout == null:
		return
	var part := _record(draft.parts, part_id)
	var target := _angle_settings(part, _angle_target)
	var rule: Dictionary = target.get("angle_correction", {})
	if rule.is_empty():
		_angle_readout.text = "この対象の角度補正は未設定"
		return
	var bone := _record(draft.bones, rule.bone)
	var rest := float(bone.get("rotation", 0.0))
	var lanes: Dictionary = current_clip().get("tracks", {}).get(rule.bone, {}) if moving else {}
	var keys: Array = lanes.get("rotation", [])
	var angle := float(Keyframes.sample(keys, playhead)) if not keys.is_empty() else rest
	if moving and _ik_has_target and _ik_result.get("ok", false):
		angle = float(_ik_result.rotations.get(rule.bone, angle))
	_angle_readout.text = "%s  %.1f°  ·  範囲 %.1f〜%.1f°" % [
		bone.get("name", rule.bone), Rig.correction_angle(angle, rest), rule.keys[0][0], rule.keys[-1][0]]


func _open_angle_correction() -> void:
	var part := _record(draft.parts, part_id)
	var target := _angle_settings(part, _angle_target)
	if target.is_empty() or not part_editable(part_id):
		return
	pause()
	var dialog := AngleCorrectionDialog.new()
	add_child(dialog)
	dialog.setup(_bone_options(), part.bone, target.get("angle_correction", {}), _angle_target)
	var id := part_id
	var index := _angle_target
	dialog.confirmed.connect(func():
		if _store_angle_correction(id, index, dialog.result()):
			dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()


func _store_angle_correction(id: String, index: int, rule: Dictionary) -> bool:
	var target := _angle_settings(_record(draft.parts, id), index)
	if target.is_empty() or not part_editable(id):
		return false
	begin_edit()
	if rule.is_empty():
		target.erase("angle_correction")
	else:
		target.angle_correction = rule
	end_edit()
	return true


class AngleCorrectionDialog extends ConfirmationDialog:
	var _bones: Dictionary
	var _driver: OptionButton
	var _enabled: CheckButton
	var _rows: VBoxContainer
	var _add: Button
	var _message: Label
	var _keys: Array
	var _limit: float
	var _factor: float

	func setup(bones: Dictionary, owner: String, original: Dictionary, target: int) -> void:
		name = "MotionAngleCorrectionDialog"
		title = "角度補正 — %s" % ("画像全体" if target < 0 else "頂点 %d" % (target + 1))
		get_ok_button().text = "適用"
		get_cancel_button().text = "キャンセル"
		dialog_hide_on_ok = false
		_bones = bones
		_limit = Rig.PART_CORRECTION_RANGE if target < 0 else Rig.VERTEX_CORRECTION_RANGE
		_factor = 1.0 if target < 0 else 100.0
		_keys = original.get("keys", [[0.0, [0.0, 0.0], "linear"], [90.0, [0.0, 0.0], "linear"]]).duplicate(true)
		var body := VBoxContainer.new()
		body.custom_minimum_size = Vector2(650, 300)
		add_child(body)
		var settings := HBoxContainer.new()
		body.add_child(settings)
		_enabled = CheckButton.new()
		_enabled.name = "MotionAngleEnabled"
		_enabled.text = "補正を使う"
		_enabled.button_pressed = not original.is_empty()
		_enabled.toggled.connect(func(_state: bool): _validate())
		settings.add_child(_enabled)
		_label(settings, "角度を読む骨")
		_driver = _options(settings, "MotionAngleDriver", bones, original.get("bone", owner))
		_driver.item_selected.connect(func(_row: int): _validate())
		_label(body, "骨の基準姿勢からの角度を入力に使います。範囲の外では端の点の値を使います。")
		var head := HBoxContainer.new()
		body.add_child(head)
		var unit := "px" if target < 0 else "%"
		for caption: String in ["角度（°）", "横のずれ（%s）" % unit, "縦のずれ（%s）" % unit, "次の点まで"]:
			var label := _label(head, caption)
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var scroll := ScrollContainer.new()
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		body.add_child(scroll)
		_rows = VBoxContainer.new()
		_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(_rows)
		_add = Button.new()
		_add.name = "MotionAngleAddKey"
		_add.text = "＋ 点を足す"
		_add.pressed.connect(_add_key)
		body.add_child(_add)
		_message = _label(body, "")
		_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_rebuild()

	func _label(parent: Control, text: String) -> Label:
		var label := Label.new()
		label.text = text
		parent.add_child(label)
		return label

	func _options(parent: Control, id: String, options: Dictionary, selected: String) -> OptionButton:
		var option := OptionButton.new()
		option.name = id
		option.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		for key: String in options:
			option.add_item(str(options[key]))
			option.set_item_metadata(option.item_count - 1, key)
			if key == selected:
				option.select(option.item_count - 1)
		parent.add_child(option)
		return option

	func _number(parent: Control, id: String, lo: float, hi: float, initial: float) -> SpinBox:
		var number := SpinBox.new()
		number.name = id
		number.min_value = lo
		number.max_value = hi
		number.step = 0.01
		number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		number.value = initial
		parent.add_child(number)
		return number

	func _rebuild() -> void:
		for child in _rows.get_children():
			_rows.remove_child(child)
			child.queue_free()
		for i in _keys.size():
			var key: Array = _keys[i]
			var band := HBoxContainer.new()
			_rows.add_child(band)
			var angle := _number(band, "MotionAngleKey%d" % i, -180, 180, key[0])
			angle.value_changed.connect(_change_number.bind(key, -1))
			for axis in 2:
				var control := _number(band, "MotionAngleOffset%d_%d" % [i, axis],
					-_limit * _factor, _limit * _factor, key[1][axis] * _factor)
				control.value_changed.connect(_change_number.bind(key, axis))
			var ease := _options(band, "MotionAngleEase%d" % i, Rig.ANGLE_CORRECTION_EASINGS, key[2])
			ease.item_selected.connect(_change_ease.bind(key, ease))
			ease.disabled = i == _keys.size() - 1
			var remove := Button.new()
			remove.text = "削除"
			remove.disabled = _keys.size() <= 2
			remove.pressed.connect(_remove_key.bind(i))
			band.add_child(remove)
		_add.disabled = _keys.size() >= Rig.ANGLE_CORRECTION_LIMIT
		_validate()

	func _change_number(value: float, key: Array, component: int) -> void:
		if component < 0:
			key[0] = value
		else:
			key[1][component] = value / _factor
		_validate()

	func _change_ease(index: int, key: Array, picker: OptionButton) -> void:
		key[2] = picker.get_item_metadata(index)
		_validate()

	func _add_key() -> void:
		var largest := -INF
		var index := 1
		for i in range(1, _keys.size()):
			var gap := float(_keys[i][0]) - float(_keys[i - 1][0])
			if gap > largest:
				index = i
				largest = gap
		var left: Array = _keys[index - 1]
		var right: Array = _keys[index]
		var degree := snappedf((float(left[0]) + float(right[0])) * 0.5, 0.01)
		var offset := Vector2(left[1][0], left[1][1]).lerp(Vector2(right[1][0], right[1][1]), 0.5)
		_keys.insert(index, [degree, [offset.x, offset.y], left[2]])
		_rebuild()

	func _remove_key(index: int) -> void:
		_keys.remove_at(index)
		_rebuild()

	func result() -> Dictionary:
		if not _enabled.button_pressed:
			return {}
		return {"bone":_driver.get_item_metadata(_driver.selected), "keys":_keys.duplicate(true)}

	func _validate() -> void:
		var rule := result()
		var problem := "" if rule.is_empty() else Rig.angle_correction_problem(rule, _bones, _limit)
		_message.text = problem
		get_ok_button().disabled = not problem.is_empty()


func _topology_button(part: Dictionary) -> void:
	var label := "頂点と面を編集…" if part.has("mesh_topology") else "頂点と面を作る…"
	_button(_inspector_group, label, _open_topology.bind(part.id)).name = "MotionTopologyOpen"


func _open_topology(id: String) -> void:
	var part := _record(draft.parts, id)
	var image := str(part.get("image_far", "")) if facing == "far" else ""
	var texture := part_texture(image if not image.is_empty() else str(part.image))
	if texture == null:
		_status.text = "頂点と面を編集するには画像を読み込んでください。"
		return
	pause()
	var dialog := TopologyDialog.new()
	dialog.name = "MotionTopologyDialog"
	add_child(dialog)
	var options := {"": "画像パーツの骨"}
	options.merge(_bone_options())
	var initial: Dictionary = part.mesh_topology.duplicate(true) if part.has("mesh_topology") else Rig.topology_from_part(part)
	dialog.setup(initial, options, texture)
	dialog.confirmed.connect(func():
		if _store_topology(id, dialog.topology):
			dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(900, 610))


func _store_topology(id: String, topology: Dictionary) -> bool:
	var part := _record(draft.parts, id)
	var problem := Rig.topology_problem(topology, _bone_options())
	if part.is_empty() or not problem.is_empty():
		return false
	begin_edit()
	part.erase("mesh")
	part.erase("corner_bones")
	part.erase("corner_offsets")
	part.mesh_topology = topology.duplicate(true)
	end_edit()
	_rebuild_fields()
	return true


func _weight_brush_button(part: Dictionary) -> void:
	_button(_inspector_group, "骨の重みを塗る…", _open_weight_brush.bind(part.id)).name = "MotionWeightBrushOpen"


func _open_weight_brush(id: String) -> void:
	var part := _record(draft.parts, id)
	var image := str(part.get("image_far", "")) if facing == "far" else ""
	var texture := part_texture(image if not image.is_empty() else str(part.image))
	if texture == null:
		_status.text = "重みを塗るには画像を読み込んでください。"
		return
	var custom := part.has("mesh_topology")
	var guide: Dictionary = part.mesh_topology.duplicate(true) if custom else Rig.topology_from_part(part)
	var options := {"": "画像パーツに従う"}
	options.merge(_bone_options())
	pause()
	var dialog := WeightBrushDialog.new()
	dialog.name = "MotionWeightBrushDialog"
	add_child(dialog)
	dialog.setup(guide, options, draft.get("mirror_pairs", []), texture, part.bone)
	dialog.confirmed.connect(func():
		_store_pin_weights(id, dialog.topology, custom)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(900, 560))


# 九点を編集した作品は元どおり九点で保存する。
func _store_pin_weights(id: String, topology: Dictionary, custom: bool) -> void:
	var part := _record(draft.parts, id)
	if part.is_empty() or not Rig.topology_problem(topology, _bone_options()).is_empty():
		return
	begin_edit()
	if custom:
		part.mesh_topology.vertices = topology.vertices.duplicate(true)
	else:
		var vertices: Array = topology.vertices.duplicate(true)
		for vertex: Dictionary in vertices:
			vertex.erase("uv")
		part.mesh = vertices
	end_edit()
	_rebuild_fields()


# 一筆の履歴は窓の中で戻せる。適用時は作品の履歴を一度だけ作る。
class WeightBrushDialog extends ConfirmationDialog:
	var topology: Dictionary
	var picture: Control
	var vertex := 0
	var bone := ""
	var brush_mode := 0
	var symmetry: CheckButton
	var radius: SpinBox
	var target: SpinBox
	var value: SpinBox
	var vertex_picker: OptionButton
	var undo_button: Button
	var status: Label
	var bone_pairs := {}
	var options: Dictionary
	var mirrors: PackedInt32Array
	var neighbours: Array
	var _before: Array = []
	var _undo: Array[Array] = []

	func setup(shape: Dictionary, labels: Dictionary, pairs: Array, texture: Texture2D, selected_bone: String) -> void:
		topology = shape
		options = labels
		bone = selected_bone if topology.vertices.any(func(pin: Dictionary) -> bool:
			return Rig.pin_weight(pin, selected_bone) > 0.0) else ""
		mirrors = Rig.pin_mirrors(topology.vertices)
		neighbours = Rig.pin_neighbours(topology)
		for pair: Array in pairs:
			bone_pairs[pair[0]] = pair[1]
			bone_pairs[pair[1]] = pair[0]
		title = "骨の重みを塗る"
		get_ok_button().text = "適用"
		get_cancel_button().text = "キャンセル"
		var layout := HBoxContainer.new()
		layout.add_theme_constant_override("separation", 16)
		add_child(layout)
		picture = Canvas.WeightBrushPicture.new()
		picture.name = "MotionWeightBrushCanvas"
		picture.editor = self
		picture.image = texture
		picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		layout.add_child(picture)
		var fields := VBoxContainer.new()
		fields.custom_minimum_size.x = 320
		layout.add_child(fields)

		var bones := OptionButton.new()
		bones.name = "MotionWeightBrushBone"
		_row(fields, "ぬる骨", bones)
		for id: String in options:
			bones.add_item(options[id])
			bones.set_item_metadata(bones.item_count - 1, id)
			if id == bone:
				bones.select(bones.item_count - 1)
		bones.item_selected.connect(func(index: int):
			bone = bones.get_item_metadata(index)
			_refresh())

		var tools := OptionButton.new()
		tools.name = "MotionWeightBrushMode"
		_row(fields, "道具", tools)
		for caption in ["塗る", "均す", "頂点を選ぶ"]:
			tools.add_item(caption)
		tools.select(0)
		tools.item_selected.connect(func(index: int):
			brush_mode = index
			target.editable = brush_mode == 0
			radius.editable = brush_mode != 2
			picture.queue_redraw())
		radius = _number(fields, "半径（絵の短辺％）", "MotionWeightBrushRadius", 1.0, 100.0, 15.0)
		target = _number(fields, "目標の重み（％）", "MotionWeightBrushTarget", 0.0, 100.0, 100.0)
		radius.value_changed.connect(func(_number_value: float): picture.queue_redraw())
		symmetry = CheckButton.new()
		symmetry.name = "MotionWeightBrushSymmetry"
		symmetry.text = "左右対称"
		symmetry.tooltip_text = "画像の中央で対称に塗ります。左右の骨の組がある場合は、反対側で対の骨を使います。"
		symmetry.toggled.connect(func(_enabled: bool): picture.queue_redraw())
		fields.add_child(symmetry)

		fields.add_child(HSeparator.new())
		vertex_picker = OptionButton.new()
		vertex_picker.name = "MotionWeightBrushVertex"
		_row(fields, "頂点", vertex_picker)
		for i in topology.vertices.size():
			vertex_picker.add_item(str(i + 1))
		vertex_picker.select(0)
		vertex_picker.item_selected.connect(select_vertex)
		value = _number(fields, "この頂点の重み（％）", "MotionWeightBrushValue", 0.0, 100.0, 0.0)
		value.value_changed.connect(_set_vertex_weight)
		undo_button = Button.new()
		undo_button.name = "MotionWeightBrushUndo"
		undo_button.text = "元に戻す"
		var key := InputEventKey.new()
		key.keycode = KEY_Z
		key.ctrl_pressed = true
		undo_button.shortcut = Shortcut.new()
		undo_button.shortcut.events = [key]
		undo_button.pressed.connect(_undo_stroke)
		fields.add_child(undo_button)
		status = Label.new()
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fields.add_child(status)
		_refresh()

	func _row(parent: Control, caption: String, control: Control) -> void:
		var row := HBoxContainer.new()
		parent.add_child(row)
		var label := Label.new()
		label.text = caption
		label.custom_minimum_size.x = 152
		row.add_child(label)
		control.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(control)

	func _number(parent: Control, caption: String, id: String, low: float, high: float, initial: float) -> SpinBox:
		var field := SpinBox.new()
		field.name = id
		field.min_value = low
		field.max_value = high
		field.step = 0.1
		field.set_value_no_signal(initial)
		_row(parent, caption, field)
		return field

	func select_vertex(index: int) -> void:
		vertex = index
		vertex_picker.select(vertex)
		_refresh()

	func radius_px(rect: Rect2) -> float:
		return minf(rect.size.x, rect.size.y) * radius.value / 100.0

	func begin_stroke() -> void:
		if _before.is_empty():
			_before = topology.vertices.duplicate(true)

	func end_stroke() -> void:
		if not _before.is_empty() and _before != topology.vertices:
			_undo.append(_before)
			if _undo.size() > 50:
				_undo.pop_front()
		_before = []
		_refresh()

	func _undo_stroke() -> void:
		end_stroke()
		if not _undo.is_empty():
			topology.vertices = _undo.pop_back()
		_refresh()

	func _set_vertex_weight(percent: float) -> void:
		begin_stroke()
		_apply(vertex, percent / 100.0)
		end_stroke()

	# 同じ移動で左右の頂点に届く場合は筆に近い側から配分する。
	func paint(from: Vector2, to: Vector2, rect: Rect2, points: PackedVector2Array) -> void:
		var reach := radius_px(rect)
		if reach <= 0.0:
			return
		var hits := PackedFloat32Array()
		var weights := PackedFloat32Array()
		for i in points.size():
			var near := Geometry2D.get_closest_point_to_segment(points[i], from, to) if from != to else from
			var strength := clampf(1.0 - near.distance_to(points[i]) / reach, 0.0, 1.0)
			hits.append(strength)
			weights.append(Rig.pin_weight(topology.vertices[i], bone))
		for i in hits.size():
			if hits[i] <= 0.0:
				continue
			var mirror := mirrors[i] if symmetry.button_pressed else -1
			if mirror >= 0 and mirror != i and (hits[mirror] > hits[i] or (hits[mirror] == hits[i] and mirror < i)):
				continue
			var desired := target.value / 100.0
			var strength := hits[i]
			if brush_mode == 1:
				var adjacent: Dictionary = neighbours[i]
				if adjacent.is_empty():
					continue
				desired = 0.0
				for other: int in adjacent:
					desired += weights[other]
				desired /= adjacent.size()
				strength *= 0.5
			_apply(i, lerpf(weights[i], desired, strength))
		_refresh()

	func _apply(index: int, weight: float) -> void:
		Rig.set_pin_weight(topology.vertices[index], bone, weight, _fallback(bone))
		if symmetry.button_pressed and mirrors[index] >= 0 and mirrors[index] != index:
			var opposite: String = bone_pairs.get(bone, bone)
			Rig.set_pin_weight(topology.vertices[mirrors[index]], opposite, weight, _fallback(opposite))

	func _fallback(id: String) -> String:
		if not id.is_empty():
			return ""
		for option: String in options:
			if not option.is_empty():
				return option
		return id

	func _refresh() -> void:
		var weight := Rig.pin_weight(topology.vertices[vertex], bone)
		value.set_value_no_signal(weight * 100)
		undo_button.disabled = _undo.is_empty()
		status.text = "青 0％　●　黄 100％\n頂点 %d　選んだ骨 %.1f％" % [vertex + 1, weight * 100.0]
		picture.queue_redraw()


# この窓の作業は適用まで作品とは独立している。
class TopologyDialog extends ConfirmationDialog:
	var topology: Dictionary
	var bones: Dictionary
	var vertex := 0
	var face := -1
	var placing := false
	var picture: Control
	var vertices: OptionButton
	var triangles: OptionButton
	var face_picks: Array[OptionButton] = []
	var add_vertex: Button
	var delete_vertex: Button
	var add_face: Button
	var delete_face: Button
	var status: Label
	var coordinates: Array[SpinBox] = []
	var primary: OptionButton
	var secondary: OptionButton
	var blend: CheckButton
	var weight: SpinBox

	func setup(value: Dictionary, options: Dictionary, texture: Texture2D) -> void:
		topology = value
		bones = options
		title = "画像の頂点と面"
		get_ok_button().text = "適用"
		get_cancel_button().text = "キャンセル"
		var content := HBoxContainer.new()
		content.add_theme_constant_override("separation", 16)
		add_child(content)
		picture = Canvas.TopologyPicture.new()
		picture.name = "MotionTopologyPicture"
		picture.editor = self
		picture.image = texture
		picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		content.add_child(picture)
		var fields := VBoxContainer.new()
		fields.custom_minimum_size.x = 310
		content.add_child(fields)

		vertices = _picker(fields, "頂点", "MotionTopologyVertex")
		vertices.item_selected.connect(select_vertex)
		var vertex_tools := HBoxContainer.new()
		fields.add_child(vertex_tools)
		add_vertex = _button(vertex_tools, "頂点を置く", "MotionTopologyAddVertex", _place)
		delete_vertex = _button(vertex_tools, "頂点を削除", "MotionTopologyDeleteVertex", _remove_vertex)
		for axis in 2:
			var control := _number(fields, "横位置（％）" if axis == 0 else "縦位置（％）", 0, 100, 0.1)
			control.name = "MotionTopologyU" if axis == 0 else "MotionTopologyV"
			control.value_changed.connect(_change_coordinate.bind(axis))
			coordinates.append(control)
		primary = _picker(fields, "主ボーン", "MotionTopologyBone")
		primary.item_selected.connect(_change_bone.bind(false))
		blend = CheckButton.new()
		blend.text = "別の骨の影響を混ぜる"
		fields.add_child(blend)
		blend.toggled.connect(_set_blend)
		secondary = _picker(fields, "副ボーン", "MotionTopologySecondaryBone")
		secondary.item_selected.connect(_change_bone.bind(true))
		weight = _number(fields, "副ボーンの影響（％）", 0, 100, 1)
		weight.value_changed.connect(_change_weight)
		for picker in [primary, secondary]:
			for key: String in bones:
				picker.add_item(bones[key])
				picker.set_item_metadata(picker.item_count - 1, key)

		fields.add_child(HSeparator.new())
		triangles = _picker(fields, "三角形の面", "MotionTopologyFace")
		triangles.item_selected.connect(_select_face)
		for i in 3:
			face_picks.append(_picker(fields, "頂点 %s" % ["A", "B", "C"][i], "MotionTopologyFace" + str(i)))
		var face_tools := HBoxContainer.new()
		fields.add_child(face_tools)
		add_face = _button(face_tools, "面を張る", "MotionTopologyAddFace", _append_face)
		delete_face = _button(face_tools, "面を削除", "MotionTopologyDeleteFace", _remove_face)
		status = Label.new()
		status.name = "MotionTopologyStatus"
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		fields.add_child(status)
		_sync_lists()
		picture.grab_focus()

	func _row(parent: Control, caption: String) -> HBoxContainer:
		var row := HBoxContainer.new()
		parent.add_child(row)
		var label := Label.new()
		label.text = caption
		label.custom_minimum_size.x = 142
		row.add_child(label)
		return row

	func _picker(parent: Control, caption: String, id: String) -> OptionButton:
		var picker := OptionButton.new()
		picker.name = id
		picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_row(parent, caption).add_child(picker)
		return picker

	func _number(parent: Control, caption: String, minimum: float, maximum: float, step: float) -> SpinBox:
		var field := SpinBox.new()
		field.min_value = minimum
		field.max_value = maximum
		field.step = step
		field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_row(parent, caption).add_child(field)
		return field

	func _button(parent: Control, caption: String, id: String, action: Callable) -> Button:
		var button := Button.new()
		parent.add_child(button)
		button.name = id
		button.text = caption
		button.pressed.connect(action)
		return button

	func _sync_lists() -> void:
		var count: int = topology.vertices.size()
		for picker: OptionButton in [vertices] + face_picks:
			var previous := picker.selected
			picker.clear()
			for i in count:
				picker.add_item(str(i + 1))
			picker.select(clampi(previous, 0, count - 1) if count > 0 else -1)
			picker.disabled = count == 0
		triangles.clear()
		for i in topology.triangles.size():
			var points: Array = topology.triangles[i]
			triangles.add_item("%d   (%d, %d, %d)" % [i + 1, points[0] + 1, points[1] + 1, points[2] + 1])
		_select_face(face if face < topology.triangles.size() else -1)
		add_vertex.disabled = count >= Rig.TOPOLOGY_MAX_VERTICES
		add_face.disabled = count < 3 or topology.triangles.size() >= Rig.TOPOLOGY_MAX_TRIANGLES
		delete_vertex.disabled = count == 0
		select_vertex(clampi(vertex, 0, count - 1) if count > 0 else -1)

	func _select_face(index: int) -> void:
		face = index
		triangles.select(face)
		delete_face.disabled = face < 0
		if face >= 0:
			for i in 3:
				face_picks[i].select(int(topology.triangles[face][i]))
		picture.queue_redraw()

	func select_vertex(index: int) -> void:
		vertex = index
		vertices.select(vertex)
		for control in coordinates:
			control.editable = vertex >= 0
		primary.disabled = vertex < 0
		blend.disabled = vertex < 0
		var pin: Dictionary = topology.vertices[vertex] if vertex >= 0 else {}
		var extra: Dictionary = pin.get("blend", {})
		blend.set_pressed_no_signal(not extra.is_empty())
		_select_bone(primary, pin.get("bone", ""))
		_select_bone(secondary, extra.get("bone", ""))
		secondary.disabled = extra.is_empty()
		weight.editable = not extra.is_empty()
		weight.set_value_no_signal(float(extra.get("weight", 0.0)) * 100)
		_sync_uv()

	func _select_bone(picker: OptionButton, id: String) -> void:
		for i in picker.item_count:
			if picker.get_item_metadata(i) == id:
				picker.select(i)
				return

	func _sync_uv() -> void:
		var uv: Array = topology.vertices[vertex].uv if vertex >= 0 else [0, 0]
		for axis in 2:
			coordinates[axis].set_value_no_signal(float(uv[axis]) * 100)
		_validate()

	func _change_coordinate(value: float, axis: int) -> void:
		if vertex >= 0:
			topology.vertices[vertex].uv[axis] = value / 100.0
			_validate()

	func move_vertex(uv: Vector2) -> void:
		if vertex >= 0:
			topology.vertices[vertex].uv = [float(uv.x), float(uv.y)]
			_sync_uv()

	func _change_bone(index: int, second: bool) -> void:
		var pin: Dictionary = topology.vertices[vertex]
		var picker := secondary if second else primary
		var target: Dictionary = pin.blend if second else pin
		target.bone = picker.get_item_metadata(index)
		_validate()

	func _set_blend(enabled: bool) -> void:
		var pin: Dictionary = topology.vertices[vertex]
		if enabled:
			pin.blend = {"bone":"", "weight":0.5}
		else:
			pin.erase("blend")
		select_vertex(vertex)

	func _change_weight(value: float) -> void:
		topology.vertices[vertex].blend.weight = value / 100.0
		_validate()

	func _place() -> void:
		placing = not placing
		_validate()

	func append_vertex(uv: Vector2) -> void:
		placing = false
		if topology.vertices.size() >= Rig.TOPOLOGY_MAX_VERTICES:
			return
		topology.vertices.append({"uv":[float(uv.x), float(uv.y)], "bone":"", "offset":[0, 0]})
		vertex = topology.vertices.size() - 1
		_sync_lists()

	func _remove_vertex() -> void:
		if vertex < 0:
			return
		topology.vertices.remove_at(vertex)
		var remaining: Array = []
		for triangle: Array in topology.triangles:
			if triangle.has(vertex) or triangle.has(float(vertex)):
				continue
			for i in 3:
				if triangle[i] > vertex:
					triangle[i] -= 1
			remaining.append(triangle)
		topology.triangles = remaining
		face = -1
		_sync_lists()

	func _append_face() -> void:
		topology.triangles.append([face_picks[0].selected, face_picks[1].selected, face_picks[2].selected])
		face = topology.triangles.size() - 1
		_sync_lists()

	func _remove_face() -> void:
		if face < 0:
			return
		topology.triangles.remove_at(face)
		face = -1
		_sync_lists()

	func _validate() -> void:
		var problem := Rig.topology_problem(topology, bones)
		get_ok_button().disabled = not problem.is_empty()
		if not problem.is_empty():
			status.text = problem
		elif placing:
			status.text = "画像の上をクリックして頂点を置きます。"
		else:
			status.text = "%d 頂点・%d 面　画像上の頂点をドラッグできます。" % [
				topology.vertices.size(), topology.triangles.size()]
		picture.queue_redraw()


func _select_mesh_pin(id: String) -> void:
	mesh_index = clampi(int(id), 0, 8)
	_rebuild_fields()
	_refresh()


func _set_mesh_bone(bone: String, id: String, index: int) -> void:
	var part := _record(draft.parts, id)
	if not part.has("mesh") or (not bone.is_empty() and _record(draft.bones, bone).is_empty()):
		return
	begin_edit()
	part.mesh[index].bone = bone
	end_edit()


# 布の端をまとめて固定したり、同じ骨で列を曲げたりする。
func _apply_mesh_column(id: String, column: int) -> void:
	var part := _record(draft.parts, id)
	if not part.has("mesh"):
		return
	var source: Dictionary = part.mesh[mesh_index]
	begin_edit()
	for row in 3:
		var pin: Dictionary = part.mesh[row * 3 + column]
		pin.bone = source.get("bone", "")
		if source.has("blend"):
			pin.blend = source.blend.duplicate()
		else:
			pin.erase("blend")
	end_edit()
	_rebuild_fields()


func _set_mesh_component(percent: float, id: String, index: int, component: int) -> void:
	var part := _record(draft.parts, id)
	if not part.has("mesh"):
		return
	begin_edit()
	var pin: Dictionary = part.mesh[index]
	var offset: Array = pin.get("offset", [0, 0])
	offset[component] = percent / 100.0
	pin.offset = offset
	end_edit()


func _part_image_fields(part: Dictionary) -> void:
	var id: String = part.id
	var slot := Rig.part_image_slot(part, facing)
	var image_key := "image_far" if slot == "far" else "image"
	var preview := _button(_inspector_group, "画像を見ながら支点を合わせる…",
		_preview_part_anchor.bind(str(part.get(image_key, "")), id, slot))
	preview.name = "MotionPartAnchor"
	preview.disabled = str(part.get(image_key, "")).is_empty()
	var row := HBoxContainer.new()
	_inspector_group.add_child(row)
	_button(row, "手前の PNG…", _choose_part_image.bind(id, "near")).name = "MotionPartReplaceNear"
	_button(row, "奥の PNG…", _choose_part_image.bind(id, "far")).name = "MotionPartReplaceFar"
	if not str(part.get(image_key, "")).is_empty():
		var current := _label(_inspector_group, "%sの絵  %s" % ["奥" if slot == "far" else "手前", str(part[image_key]).get_file()])
		current.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS


func _choose_part_image(id: String, slot: String) -> void:
	var side := "奥向き" if slot == "far" else "手前向き"
	_file_dialog(side + "の画像パーツを差し替え", FileDialog.FILE_MODE_OPEN_FILE,
		"*.png ; 画像パーツ", _preview_part_anchor.bind(id, slot))


# 絵だけの支点を編集する。元の骨・配置・表情の共有支点は触らない。
func _preview_part_anchor(path: String, id: String, slot: String) -> void:
	var part := _record(draft.parts, id)
	if part.is_empty() or not part_editable(id):
		return
	var image := _read_part_png(path)
	if image == null:
		_status.text = "PNG を開けませんでした  " + path.get_file()
		return
	var previous_slot := Rig.part_image_slot(part, slot)
	var pair: Array = part.get("pivot_" + previous_slot, part.get("pivot", [0, 0]))
	var anchor := Vector2(pair[0], pair[1])
	var previous := str(part.get("image_far" if previous_slot == "far" else "image", ""))
	if _image_path(path) != _image_path(previous) and not previous.is_empty():
		var previous_texture: Texture2D = _canvas.texture_for_path(previous)
		if previous_texture != null:
			anchor *= Vector2(image.get_size()) / previous_texture.get_size()
	var dialog := ConfirmationDialog.new()
	dialog.name = "MotionPartAnchorDialog"
	dialog.title = "%sの支点 — %s" % ["奥向き" if slot == "far" else "手前向き", part.name]
	dialog.get_ok_button().text = "適用"
	dialog.get_cancel_button().text = "キャンセル"
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	var body := VBoxContainer.new()
	body.custom_minimum_size = Vector2(550, 360)
	dialog.add_child(body)
	_label(body, "%s   %d × %d px" % [path.get_file(), image.get_width(), image.get_height()])
	_label(body, "画像をクリックまたはドラッグして、骨に重ねる位置を選びます。")
	var picture := Canvas.PartAnchorPicture.new()
	picture.name = "MotionPartAnchorPicture"
	picture.image = ImageTexture.create_from_image(image)
	picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(picture)
	var coords := HBoxContainer.new()
	body.add_child(coords)
	var x := _anchor_number(coords, "X（px）", anchor.x, "MotionPartAnchorX")
	var y := _anchor_number(coords, "Y（px）", anchor.y, "MotionPartAnchorY")
	picture.show_anchor(Vector2(x.value, y.value))
	x.value_changed.connect(func(value: float): picture.show_anchor(Vector2(value, y.value)))
	y.value_changed.connect(func(value: float): picture.show_anchor(Vector2(x.value, value)))
	picture.anchor_picked.connect(func(value: Vector2):
		x.value = value.x
		y.value = value.y)
	dialog.confirmed.connect(func(): _apply_part_anchor(id, slot, path, picture.anchor))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.popup_centered()


func _anchor_number(parent: Control, label_text: String, value: float, control_name: String) -> SpinBox:
	_label(parent, label_text)
	var number := SpinBox.new()
	number.name = control_name
	number.min_value = minf(-65536, value)
	number.max_value = maxf(65536, value)
	number.step = 0.01
	number.value = value
	number.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(number)
	return number


func _apply_part_anchor(id: String, slot: String, path: String, anchor: Vector2) -> void:
	var part := _record(draft.parts, id)
	if part.is_empty() or not part_editable(id):
		return
	var image_key := "image_far" if slot == "far" else "image"
	var pivot_key := "pivot_" + slot
	var normalized := _image_path(path)
	var pair: Array = part.get(pivot_key, part.get("pivot", [0, 0]))
	if normalized == _image_path(str(part.get(image_key, ""))) and Vector2(pair[0], pair[1]).is_equal_approx(anchor):
		return
	begin_edit()
	part[image_key] = normalized
	part[pivot_key] = [anchor.x, anchor.y]
	end_edit()
	_canvas.reset_textures()
	_rebuild_fields()
	_refresh()


func _write_part_anchor_component(value: float, part: Dictionary, slot: String, component: int) -> void:
	begin_edit()
	var pivot_key := "pivot_" + slot
	var key := pivot_key if part.has(pivot_key) else "pivot"
	var pair: Array = part.get(key, [0, 0])
	pair[component] = value
	part[key] = pair
	end_edit()
	_refresh()


# 表情と口の形は別々の名前で、同じように選んで下見できる。
func _add_variant_picker(row: Control, table: String) -> OptionButton:
	var caption: String = IMAGE_VARIANTS[table]
	_label(row, caption)
	var picker := OptionButton.new()
	picker.custom_minimum_size.x = 78
	picker.fit_to_longest_item = false
	picker.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	picker.tooltip_text = "下見する" + caption
	picker.item_selected.connect(func(index: int):
		_select_image_variant(table, picker.get_item_metadata(index))
		_rebuild_fields()
		_refresh())
	row.add_child(picker)
	return picker


# 名前は台本から参照するため、そのまま差し替えの ID に使う。
func _name_image_variant(table: String) -> void:
	var dialog := ConfirmationDialog.new()
	dialog.title = IMAGE_VARIANTS[table] + "を追加"
	var field := LineEdit.new()
	field.placeholder_text = "例：驚き" if table == "expressions" else "例：開く"
	field.custom_minimum_size.x = 280
	dialog.add_child(field)
	add_child(dialog)
	dialog.confirmed.connect(func():
		_add_image_variant(field.text, table)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()
	field.grab_focus()


func _add_image_variant(title: String, table: String) -> void:
	var id := title.strip_edges()
	if id.is_empty() or draft.get(table, {}).has(id):
		_status.text = "空欄や同じ名前の%sは追加できません" % IMAGE_VARIANTS[table]
		return
	begin_edit()
	if not draft.has(table):
		draft[table] = {}
	draft[table][id] = {}
	_select_image_variant(table, id)
	end_edit()
	_rebuild()


func _selected_image_variant(table: String) -> String:
	return expression_id if table == "expressions" else mouth_id


func _select_image_variant(table: String, id: String) -> void:
	if table == "expressions":
		expression_id = id
	else:
		mouth_id = id


# 取り消し・再読込の後も有効な下見だけを選ぶ。
func _sync_variant_picker(picker: OptionButton, table: String) -> void:
	var options: Dictionary = draft.get(table, {})
	var id := _selected_image_variant(table)
	if not options.has(id):
		id = ""
		_select_image_variant(table, id)
	picker.clear()
	picker.add_item("基本")
	picker.set_item_metadata(0, "")
	for variant_id: String in options:
		var index := picker.item_count
		picker.add_item(variant_id)
		picker.set_item_metadata(index, variant_id)
		if variant_id == id:
			picker.select(index)


# パーツへの表情差分と口の差分は、それぞれ別のPNGを指定できる。
func _variant_image_fields(part: Dictionary) -> void:
	for table: String in IMAGE_VARIANTS:
		var id := _selected_image_variant(table)
		if id.is_empty():
			continue
		var photos: Dictionary = draft[table][id]
		var caption: String = IMAGE_VARIANTS[table]
		_label(_inspector_group, "%s「%s」  %s" % [caption, id, String(photos.get(part.id, "")).get_file()])
		_button(_inspector_group, caption + "の PNG を選ぶ…", _choose_variant_image.bind(table, id, part.id))
		if photos.has(part.id):
			var remove := "この差し替えを外す" if table == "expressions" else "口の差し替えを外す"
			_button(_inspector_group, remove, _clear_variant_image.bind(table, id, part.id))


func _choose_variant_image(table: String, id: String, part: String) -> void:
	_file_dialog(IMAGE_VARIANTS[table] + "の画像パーツ", FileDialog.FILE_MODE_OPEN_FILE, "*.png ; 画像パーツ",
		_set_variant_image.bind(table, id, part))


func _set_variant_image(path: String, table: String, id: String, part: String) -> void:
	if Rig.read_image(document_path, path) == null:
		_status.text = "PNG を開けませんでした"
		return
	_write(path, draft[table][id], part)
	_rebuild_fields()


func _clear_variant_image(table: String, id: String, part: String) -> void:
	begin_edit()
	draft[table][id].erase(part)
	end_edit()
	_rebuild_fields()


func _bone_options() -> Dictionary:
	var out := {}
	for bone: Dictionary in draft.bones:
		out[bone.id] = str(bone.name)
	return out

# 左右は作者が骨IDで指定する。名前や画面の向きからは推測しない。
func _open_mirror_pairs() -> void:
	var dialog := AcceptDialog.new()
	dialog.name = "MotionMirrorDialog"
	dialog.title = "左右の骨の組"
	dialog.ok_button_text = "閉じる"
	var body := VBoxContainer.new()
	body.custom_minimum_size.x = 430
	dialog.add_child(body)
	_label(body, "反対側へ写す腕・手・脚の骨を組にします。")
	var fields := HBoxContainer.new()
	body.add_child(fields)
	var options := {"": "骨を選ぶ"}
	options.merge(_bone_options())
	var ignore := func(_id: String) -> void: pass
	_label(fields, "左")
	var left := _choices(fields, options, "", ignore)
	left.name = "MotionMirrorLeftBone"
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_label(fields, "右")
	var right := _choices(fields, options, "", ignore)
	right.name = "MotionMirrorRightBone"
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var list := ItemList.new()
	list.name = "MotionMirrorPairList"
	list.custom_minimum_size.y = 120
	body.add_child(list)
	var buttons := HBoxContainer.new()
	body.add_child(buttons)
	var notice := _label(body, "")
	notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_button(buttons, "組にする", func():
		var pairs: Array = draft.get("mirror_pairs", []).duplicate()
		pairs.append([left.get_item_metadata(left.selected), right.get_item_metadata(right.selected)])
		var problem := Rig.mirror_pairs_problem(draft, pairs)
		if not problem.is_empty():
			notice.text = problem
			return
		_edit_mirror_pairs(pairs, list, notice)).name = "MotionMirrorAddPair"
	_button(buttons, "選んだ組を外す", func():
		var selected := list.get_selected_items()
		if selected.is_empty():
			return
		var pairs: Array = draft.get("mirror_pairs", []).duplicate()
		pairs.erase(list.get_item_metadata(selected[0]))
		_edit_mirror_pairs(pairs, list, notice)).name = "MotionMirrorRemovePair"
	_show_mirror_pairs(list)
	add_child(dialog)
	dialog.visibility_changed.connect(func():
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered()


func _show_mirror_pairs(list: ItemList) -> void:
	list.clear()
	var labels := _bone_options()
	for pair: Array in draft.get("mirror_pairs", []):
		var index := list.add_item("左 %s   ↔   右 %s" % [labels.get(pair[0], pair[0]), labels.get(pair[1], pair[1])])
		list.set_item_metadata(index, pair)


func _store_mirror_pairs(pairs: Array) -> void:
	if pairs.is_empty():
		draft.erase("mirror_pairs")
	else:
		draft.mirror_pairs = pairs


func _edit_mirror_pairs(pairs: Array, list: ItemList, notice: Label) -> void:
	begin_edit()
	_store_mirror_pairs(pairs)
	end_edit()
	_rebuild_fields()
	_show_mirror_pairs(list)
	notice.text = "登録した組：%d" % pairs.size()


func _is_descendant(id: String, ancestor: String) -> bool:
	var bone := _record(draft.bones, id)
	while not bone.is_empty():
		if bone.parent == ancestor:
			return true
		bone = _record(draft.bones, str(bone.parent))
	return false

func _write(value: Variant, target: Dictionary, key: String) -> void:
	if target.get(key) == value:
		return
	begin_edit()
	target[key] = value
	end_edit()

func _write_int(value: float, target: Dictionary, key: String) -> void:
	_write(roundi(value), target, key)

func _write_name(value: String, target: Dictionary) -> void:
	if value.strip_edges().is_empty() or value == target.name:
		return
	_write(value, target, "name")
	_rebuild.call_deferred()

# 保持を使う場合は、選ぶと循環する親にもその理由を示せる。
func _toggle_keep_rest_on_reparent(enabled: bool) -> void:
	_keep_rest_on_reparent = enabled
	_rebuild_fields()


# 成功した付け替え全体をひとつの履歴にする。
func _write_parent(id: String, target: Dictionary) -> void:
	if target.get("parent", "") == id:
		return
	if not _keep_rest_on_reparent:
		_write(id, target, "parent")
		_rebuild()
		return
	begin_edit()
	var problem := Rig.reparent_rest(draft, str(target.id), id)
	end_edit()
	if problem.is_empty():
		_rebuild()
	else:
		_rebuild_fields()
		_status.text = problem

func _assign_bone(id: String, target: Dictionary) -> void:
	_write(id, target, "bone")
	bone_id = id
	_rebuild()

func _write_component(value: float, target: Array, index: int) -> void:
	begin_edit()
	target[index] = value
	end_edit()

# 手先・足先から、その手前にある二本の骨を見つける。
func _ik_chain() -> PackedStringArray:
	var end := _record(draft.bones, bone_id)
	var lower := _record(draft.bones, str(end.get("parent", "")))
	var upper := _record(draft.bones, str(lower.get("parent", "")))
	return PackedStringArray([upper.id, lower.id]) if not upper.is_empty() else PackedStringArray()


func _ik_fields() -> void:
	var chain := _ik_chain()
	var check := CheckButton.new()
	check.name = "MotionIkEnabled"
	check.button_pressed = _ik_enabled and not chain.is_empty()
	check.disabled = chain.is_empty()
	check.tooltip_text = "手前に骨が2本つながった手先・足先を選んで使います"
	check.toggled.connect(_set_ik_enabled)
	_row("手先・足先でポーズ").add_child(check)
	if not check.button_pressed:
		return
	_ik_controls["x"] = _number("目標 X（足元から）", _ik_target.x, _set_ik_component.bind(0))
	_ik_controls.x.name = "MotionIkTargetX"
	_ik_controls["y"] = _number("目標 Y（足元から）", _ik_target.y, _set_ik_component.bind(1))
	_ik_controls.y.name = "MotionIkTargetY"
	var bend := _choices(_row("ひじ・ひざの曲がる側"), {"1": "時計回り側", "-1": "反時計回り側"},
		str(_ik_bend), _set_ik_bend)
	bend.name = "MotionIkBend"
	var note := _label(_inspector_group, "")
	note.name = "MotionIkNotice"
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ik_controls["note"] = note
	var apply := _button(_inspector_group, "姿勢を回転キーに記録", _apply_ik)
	apply.name = "MotionIkApply"
	apply.tooltip_text = "上腕と前腕など、手前にある二本の回転を今の時刻に記録します"
	_ik_controls["apply"] = apply
	var lock := _button(_inspector_group, "区間の足先を固定", _apply_foot_lock)
	lock.name = "MotionFootLockApply"
	lock.tooltip_text = "時間軸の始点にある足先の位置を終点まで保ち、二本の回転キーを記録します"
	var lock_note := _label(_inspector_group, "")
	lock_note.name = "MotionFootLockNotice"
	lock_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_ik_controls["foot_lock_notice"] = lock_note
	_update_ik()


func _set_ik_enabled(active: bool) -> void:
	_ik_enabled = active
	_ik_has_target = false
	_rebuild_fields()
	_refresh()


func _set_ik_bend(value: String) -> void:
	_ik_bend = int(value)
	set_ik_target(_ik_target)


func _set_ik_component(value: float, axis: int) -> void:
	var target := _ik_target
	target[axis] = value
	set_ik_target(target)


# キーへ記録するまでは、目標を動かしても文書と履歴を変えない。
func set_ik_target(point: Vector2) -> void:
	pause()
	_ik_target = point.clamp(Vector2(-4096, -4096), Vector2(4096, 4096)).snapped(Vector2(0.1, 0.1))
	_ik_has_target = true
	_refresh()


# 現在の姿勢から手先まで解く。回転した回数も維持できるよう、元の軸の角度を渡す。
func _update_ik() -> void:
	_ik_result = {}
	if _ik_end != bone_id:
		_ik_end = bone_id
		_ik_has_target = false
		_foot_lock_message = ""
	if not moving or _ik_controls.is_empty():
		return
	_ik_controls.foot_lock_notice.text = _foot_lock_message if not _foot_lock_message.is_empty() 		else "%.3f ～ %.3f 秒、始点の足先を固定します。" % [preview_start, preview_end]
	var pose := _pose({})
	if not pose.bones.has(_ik_end):
		return
	var end: Transform2D = pose.bones[_ik_end]
	if not _ik_has_target:
		_ik_target = end.origin
	pose.local_rotations = {}
	for id in _ik_chain():
		var bone := _record(draft.bones, id)
		var keys: Array = current_clip().get("tracks", {}).get(id, {}).get("rotation", [])
		pose.local_rotations[id] = float(bone.get("rotation", 0.0)) if keys.is_empty() else float(Ease.Keys.sample(keys, playhead))
	_ik_result = MotionIk.solve(draft, pose, _ik_end, _ik_target, _ik_bend)
	_ik_controls.x.set_value_no_signal(_ik_target.x)
	_ik_controls.y.set_value_no_signal(_ik_target.y)
	_ik_controls.apply.disabled = not _ik_has_target or not _ik_result.get("ok", false)
	if not _ik_result.get("ok", false):
		_ik_controls.note.text = _ik_result.get("reason", "この姿勢では計算できません。")
	elif _ik_has_target and not _ik_result.reachable:
		var tip: Vector2 = _ik_result.tip
		_ik_controls.note.text = "骨の長さ・関節角度の範囲では目標に届かないため、手先・足先は (%.1f, %.1f) まで動きます。" % [tip.x, tip.y]
	elif _ik_has_target:
		_ik_controls.note.text = "姿勢は下見中です。ほかの時刻へ移ると下見を戻します。"
	else:
		_ik_controls.note.text = "印をドラッグして位置を決め、今の時刻に記録します。"


# キャンバスに目標と実際に届いた位置を渡す。
func ik_marker() -> Dictionary:
	return {"target": _ik_target, "end": _ik_end, "reach": not _ik_has_target or _ik_result.reachable} \
		if moving and _ik_result.get("ok", false) else {}


# 元のキーのイージングを維持し、回転の値か新しいキーだけを二本分書き換える。
func _ik_keyed_clip(source: Dictionary, rotations: Dictionary) -> Dictionary:
	var clip := source.duplicate()
	var tracks: Dictionary = source.get("tracks", {}).duplicate()
	for id: String in rotations:
		var lanes: Dictionary = tracks.get(id, {}).duplicate()
		var keys: Array = lanes.get("rotation", []).duplicate(true)
		var index := 0
		while index < keys.size() and float(keys[index][0]) < playhead - 0.000001:
			index += 1
		if index < keys.size() and absf(float(keys[index][0]) - playhead) <= 0.000001:
			keys[index][1] = rotations[id]
		else:
			keys.insert(index, [playhead, rotations[id], "linear"])
		lanes.rotation = keys
		tracks[id] = lanes
	clip.tracks = tracks
	return clip


func _apply_ik() -> void:
	if not _ik_has_target or not _ik_result.get("ok", false):
		return
	begin_edit()
	draft.clips[clip_id] = _ik_keyed_clip(current_clip(), _ik_result.rotations)
	_ik_has_target = false
	end_edit()
	_rebuild_fields()


# 失敗なら履歴を含め何も変更せず、記録する場合だけ二本を一緒に確定する。
func _apply_foot_lock() -> void:
	pause()
	var bake := MotionIk.bake_foot_lock(draft, clip_id, bone_id, preview_start, preview_end, _ik_bend)
	if not bake.problem.is_empty():
		_foot_lock_message = bake.problem
		_refresh()
		return
	begin_edit()
	draft.clips[clip_id] = bake.clip
	_ik_has_target = false
	_selected_keys.clear()
	key_index = -1
	_foot_lock_message = "足先を固定しました。二本に各 %d 個の回転キーを記録。" % bake.count
	end_edit()
	_rebuild_fields()


# 動きのプロパティごとに独立したキーと、キーから次までの補間を編集する。
func _motion_fields() -> void:
	var clip := current_clip()
	_label(_inspector_group, str(CLIPS.get(clip_id, clip_id)))
	var reuse := HBoxContainer.new()
	_inspector_group.add_child(reuse)
	var duplicate := _button(reuse, "動きを複製…", _open_clip_copy)
	duplicate.name = "MotionClipCopy"
	duplicate.disabled = clip.is_empty()
	_button(reuse, "別の作品から移す…", _choose_clip_source).name = "MotionClipImport"
	if clip.is_empty():
		_button(_inspector_group, "動きを作る", _add_clip).name = &"MotionCreateClip"
		return
	_number("長さ（秒）", length_seconds(), _change_duration, _required_duration(), 60, 0.01).name = "MotionClipDuration"
	if clip_id == "hit":
		_label(_inspector_group, "実戦では被弾時に1回再生します。槍の動作中は槍が優先されます。")
	elif clip_id == "defeat":
		_label(_inspector_group, "実戦では倒れたときに1回再生し、終わると画面から消えます。")
	else:
		_toggle("くり返し", bool(clip.get("loop", false)), _write.bind(clip, "loop"))
	if clip_id in ["idle", "walk"]:
		var field := _number("%sへつなぐ時間（秒）" % CLIPS[clip_id], float(clip.get("blend_seconds", 0.0)),
			_write.bind(clip, "blend_seconds"), 0.0, 1.0, 0.01)
		field.name = "MotionBattleBlendSeconds"
		field.tooltip_text = "通常戦闘で前の姿勢からこの動きへ移る時間です。0秒で即座に切り替わります。"
	_mirror_fields()
	_saved_pose_fields()
	_ik_fields()
	var props := PROPS.duplicate()
	if clip.has("spear"):
		props["extension"] = "槍の伸び"
	_choices(_row("編集する値"), props, property, select_property)
	var keys := lane_keys(property)
	_button(_inspector_group, "再生位置にキーを追加", _add_key).disabled = bone_id.is_empty() and property != "extension"
	if key_index >= 0 and key_index < keys.size():
		var key: Array = keys[key_index]
		var low := 0.0 if key_index == 0 else float(keys[key_index - 1][0]) + 0.001
		var high := length_seconds() if key_index + 1 == keys.size() else float(keys[key_index + 1][0]) - 0.001
		_number("キーの位置（秒）", float(key[0]), _move_key.bind(key), low, high, 0.001)
		_number("値", float(key[1]), _write_component.bind(key, 1), 0.0 if property == "extension" else (-4096.0 if not property.begins_with("scale") else 0.01), 1.0 if property == "extension" else 4096.0, 0.01)
		_button(_inspector_group, "キーを削除", _remove_key).disabled = property == "extension" and keys.size() == 1
		if key_index + 1 < keys.size():
			var ease := Ease.new()
			ease.set_segment(str(key[2]) if key.size() > 2 else "linear", key[3] if key.size() > 3 else null)
			ease.progress_source = _segment_progress.bind(key, keys[key_index + 1])
			ease.edit_started.connect(begin_edit)
			ease.changed.connect(_change_ease.bind(key))
			ease.edit_finished.connect(end_edit)
			_inspector_group.add_child(ease)
	if not clip.has("spear"):
		return
	var spear: Dictionary = clip.spear
	_label(_inspector_group, "槍先の移動範囲")
	_choices(_row("取り付け先の骨"), _bone_options(), str(spear.bone), _write.bind(spear, "bone"))
	var art := {"": "なし"}
	for part: Dictionary in draft.parts:
		art[part.id] = str(part.name)
	_choices(_row("槍の絵"), art, str(spear.get("part", "")), _assign_spear_art.bind(spear))
	if spear.has("part"):
		_number("軸から穂先まで（px）", float(spear.get("tip_offset", 0)), _write.bind(spear, "tip_offset"), 0.0, 4096.0)
	_number("始点 X（骨から）", float(spear.from[0]), _write_component.bind(spear.from, 0))
	_number("始点 Y（骨から）", float(spear.from[1]), _write_component.bind(spear.from, 1))
	_number("終点 X（足元から）", float(spear.to[0]), _write_component.bind(spear.to, 0))
	_number("終点 Y（足元から）", float(spear.to[1]), _write_component.bind(spear.to, 1))
	_number("判定の始め（秒）", float(spear.hit_start), _set_hit_time.bind(spear, "hit_start"), 0.0, float(spear.hit_end), 0.01)
	_number("判定の終わり（秒）", float(spear.hit_end), _set_hit_time.bind(spear, "hit_end"), float(spear.hit_start), length_seconds(), 0.01)
	_label(_inspector_group, "青い始点と金色の終点は画面でも移動できます。")

# 動きの今の時刻にだけ位置・回転・拡縮のキーを置く。
func _mirror_fields() -> void:
	var row := HFlowContainer.new()
	_inspector_group.add_child(row)
	var available: bool = not draft.get("mirror_pairs", []).is_empty()
	var choices := [
		["左から右", "MotionMirrorLeftToRight", "left_to_right"],
		["右から左", "MotionMirrorRightToLeft", "right_to_left"],
		["左右を反転", "MotionMirrorSwap", "swap"],
	]
	for spec: Array in choices:
		var button := _button(row, spec[0], _apply_mirror_pose.bind(spec[2]))
		button.name = spec[1]
		button.disabled = not available
		button.tooltip_text = "対応する骨の姿勢を現在の時刻へ記録します。"
	_mirror_notice = _label(_inspector_group, "ルート骨を通る縦軸で姿勢を写します。" if available else "「左右の骨を指定…」で組を作れます。")
	_mirror_notice.name = "MotionMirrorNotice"
	_mirror_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _apply_mirror_pose(direction: String) -> void:
	pause()
	if _ik_has_target:
		_mirror_notice.text = "反転する前に、下見中の姿勢を回転キーに記録してください。"
		return
	var seconds := _pose_key_time()
	var result := Rig.mirror_pose(draft, clip_id, seconds, direction)
	if not result.problem.is_empty():
		_mirror_notice.text = result.problem
		return
	if result.values.is_empty():
		_mirror_notice.text = "反対側と同じ姿勢です。"
		return
	_record_pose_keys(result.values, seconds)
	_mirror_notice.text = "現在の時刻に左右の姿勢を記録しました。"


# 動きに書き込む姿勢を、選んだ時刻の一つの編集として記録する。
func _record_pose_keys(values: Dictionary, seconds: float) -> void:
	begin_edit()
	var tracks: Dictionary = current_clip().tracks
	for id: String in values:
		var lanes: Dictionary = tracks.get(id, {})
		for channel: String in values[id]:
			var keys: Array = lanes.get(channel, [])
			KeyInsert.record_pose_key(keys, seconds, float(values[id][channel]))
			lanes[channel] = keys
		tracks[id] = lanes
	_selected_keys.clear()
	key_index = -1
	_ik_has_target = false
	playhead = seconds
	end_edit()
	_rebuild_fields()


# 目盛りの座標の誤差だけを吸収する。意図的に近いキーは別々に残す。
func _pose_key_time() -> float:
	var nearest := playhead
	var error := 0.00001
	for lanes: Dictionary in current_clip().tracks.values():
		for keys: Array in lanes.values():
			for key: Array in keys:
				var seconds := float(key[0])
				var distance := absf(seconds - playhead)
				if distance == 0.0:
					return seconds
				if distance < error:
					nearest = seconds
					error = distance
	return nearest


# 登録した姿勢はどの動きからも選べる。別作品の姿勢は骨を対応させてから登録する。
func _saved_pose_fields() -> void:
	var library: Dictionary = draft.get("saved_poses", {})
	var titles: Array = library.keys()
	titles.sort()
	if not library.has(_saved_pose_selection):
		_saved_pose_selection = "" if titles.is_empty() else titles[0]
	var names := {}
	for title: String in titles:
		names[title] = title
	if names.is_empty():
		names[""] = "登録した姿勢なし"
	var row := _row("保存した姿勢")
	var picker := _choices(row, names, _saved_pose_selection, func(title: String) -> void: _saved_pose_selection = title)
	picker.name = "MotionPosePicker"
	picker.disabled = titles.is_empty()
	picker.fit_to_longest_item = false
	picker.clip_text = true
	picker.custom_minimum_size.x = 144
	picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL

	var actions := HFlowContainer.new()
	_inspector_group.add_child(actions)
	_button(actions, "今の姿勢を登録…", _name_saved_pose).name = "MotionPoseRegister"
	var import_button := _button(actions, "別作品から移す…", _choose_pose_source)
	import_button.name = "MotionPoseImport"
	import_button.tooltip_text = "別の骨組みで登録した姿勢を、この作品の姿勢一覧へ移します。"
	var remove := _button(actions, "登録を消す", _remove_saved_pose)
	remove.name = "MotionPoseRemove"
	remove.disabled = library.is_empty()
	var selected := _button(actions, "選んだ骨へ貼る", _apply_saved_pose.bind(true))
	selected.name = "MotionPoseApplySelected"
	selected.disabled = library.is_empty() or bone_id.is_empty()
	var whole := _button(actions, "全身へ貼る", _apply_saved_pose.bind(false))
	whole.name = "MotionPoseApplyAll"
	whole.disabled = library.is_empty()
	_pose_notice = _label(_inspector_group, "")
	_pose_notice.name = "MotionPoseNotice"
	_pose_notice.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART


func _name_saved_pose() -> void:
	pause()
	var dialog := ConfirmationDialog.new()
	dialog.name = "MotionPoseNameDialog"
	dialog.title = "今の姿勢を登録"
	dialog.ok_button_text = "登録"
	var field := LineEdit.new()
	field.name = "MotionPoseName"
	field.placeholder_text = "姿勢の名前"
	field.custom_minimum_size.x = 280
	dialog.add_child(field)
	add_child(dialog)
	dialog.confirmed.connect(func() -> void: _register_saved_pose(field.text))
	field.text_submitted.connect(func(_text: String) -> void: dialog.get_ok_button().pressed.emit())
	dialog.visibility_changed.connect(func() -> void:
		if not dialog.visible:
			dialog.queue_free())
	dialog.popup_centered()
	field.grab_focus()


func _register_saved_pose(label: String) -> void:
	var title := label.strip_edges()
	var existing: Dictionary = draft.get("saved_poses", {})
	if title.is_empty() or existing.has(title):
		_pose_notice.text = "姿勢の名前を入力してください。" if title.is_empty() else "同じ名前はすでに使われています。"
		return
	var values := Rig.local_pose(draft, clip_id, _pose_key_time())
	if values.is_empty():
		_pose_notice.text = "登録する骨を作ってください。"
		return
	if _ik_has_target and _ik_result.get("ok", false):
		for id: String in _ik_result.rotations:
			values[id].rotation = _ik_result.rotations[id]
	begin_edit()
	existing[title] = values
	draft.saved_poses = existing
	_saved_pose_selection = title
	end_edit()
	_rebuild_fields()
	_pose_notice.text = "「%s」を登録しました。" % title


# 別作品からは姿勢だけを取り出し、元のファイルと現在の動きのキーは変えない。
func _choose_pose_source() -> void:
	pause()
	_file_dialog("姿勢がある作品を開く", FileDialog.FILE_MODE_OPEN_FILE, "*.json ; 動き", _open_pose_import)


func _open_pose_import(path: String) -> void:
	var source := Rig.load_file(path)
	if source.is_empty() or source.get("saved_poses", {}).is_empty():
		_pose_notice.text = "開ける姿勢がありません。登録済みの姿勢がある作品を選んでください。"
		return
	var dialog := RetargetDialog.new()
	dialog.name = "MotionPoseImportDialog"
	add_child(dialog)
	dialog.setup(source, draft, path.get_file(), true)
	dialog.confirmed.connect(func():
		var result := dialog.request()
		if result.problem.is_empty():
			_store_imported_pose(result.target, result.pose)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(820, 370))


# 姿勢の登録を一回で取り消せるよう、既存の作品履歴を使う。
func _store_imported_pose(title: String, values: Dictionary) -> void:
	begin_edit()
	var library: Dictionary = draft.get("saved_poses", {})
	library[title] = values
	draft.saved_poses = library
	_saved_pose_selection = title
	end_edit()
	_rebuild_fields()
	_pose_notice.text = "「%s」を登録しました。" % title


func _remove_saved_pose() -> void:
	begin_edit()
	draft.saved_poses.erase(_saved_pose_selection)
	if draft.saved_poses.is_empty():
		draft.erase("saved_poses")
	end_edit()
	_rebuild_fields()


func _apply_saved_pose(selected_only: bool) -> void:
	pause()
	var pose: Dictionary = draft.saved_poses.get(_saved_pose_selection, {})
	var values := {}
	var missing := pose.size()
	for bone: Dictionary in draft.bones:
		var id: String = bone.id
		if not pose.has(id):
			continue
		missing -= 1
		if not selected_only or id == bone_id:
			values[id] = pose[id]
	if values.is_empty():
		_pose_notice.text = "貼り付けられる骨が保存した姿勢にありません。"
		return
	_record_pose_keys(values, _pose_key_time())
	_pose_notice.text = "現在の時刻に %d 本の骨の姿勢を貼りました。" % values.size()
	if missing > 0:
		_pose_notice.text += " この作品にもうない骨 %d 本は省きました。" % missing


# 戦闘で使う欄は先頭に残し、作者の名を付けた動きも選べるようにする。
func _sync_clip_picker() -> void:
	var labels := CLIPS.duplicate()
	for id: String in draft.clips:
		if not labels.has(id):
			labels[id] = id
	if not labels.has(clip_id):
		var original: String = _clip_origins.get(clip_id, "idle")
		clip_id = original if labels.has(original) else "idle"
		playhead = 0.0
		_reset_preview()
		if property == "extension" and not current_clip().has("spear"):
			property = "rotation"
	_clip_picker.clear()
	for id: String in labels:
		_clip_picker.add_item(labels[id])
		_clip_picker.set_item_metadata(_clip_picker.item_count - 1, id)
		if id == clip_id:
			_clip_picker.select(_clip_picker.item_count - 1)


func _open_clip_copy() -> void:
	if current_clip().is_empty():
		return
	pause()
	var source_id := clip_id
	var preferred := str(CLIPS.get(source_id, source_id)) + "のコピー"
	var id := preferred
	var count := 2
	while draft.clips.has(id):
		id = "%s %d" % [preferred, count]
		count += 1
	var dialog := ConfirmationDialog.new()
	dialog.name = "MotionClipCopyDialog"
	dialog.title = "動きを複製"
	dialog.get_ok_button().text = "複製"
	var fields := VBoxContainer.new()
	dialog.add_child(fields)
	var input := LineEdit.new()
	input.name = "MotionClipCopyName"
	input.placeholder_text = "新しい動きの名前"
	input.text = id
	fields.add_child(input)
	var note := _label(fields, "")
	var refresh := func(_text: String):
		var problem := _clip_name_problem(input.text.strip_edges())
		note.text = problem
		dialog.get_ok_button().disabled = not problem.is_empty()
	input.text_changed.connect(refresh)
	refresh.call(id)
	dialog.confirmed.connect(func():
		var key := input.text.strip_edges()
		if _clip_name_problem(key).is_empty() and draft.clips.has(source_id):
			_commit_clip(key, draft.clips[source_id].duplicate(true))
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered(Vector2i(460, 150))
	input.grab_focus()
	input.select_all()


func _clip_name_problem(id: String) -> String:
	if id.is_empty() or id.length() > 80:
		return "動きの名前を1〜80文字で入力してください。"
	if CLIPS.has(id) or id in CLIPS.values() or draft.clips.has(id):
		return "同じ名前の動きがあります。別の名前を入力してください。"
	return ""


func _choose_clip_source() -> void:
	pause()
	_file_dialog("移す動きがある作品を開く", FileDialog.FILE_MODE_OPEN_FILE, "*.json ; 動き", _open_clip_import)


func _open_clip_import(path: String) -> void:
	var source := Rig.load_file(path)
	if source.is_empty() or source.clips.is_empty():
		_status.text = "開ける動きがありません。作品のファイルを確認してください。"
		return
	var dialog := RetargetDialog.new()
	dialog.name = "MotionClipImportDialog"
	add_child(dialog)
	dialog.setup(source, draft, path.get_file())
	dialog.confirmed.connect(func():
		var result := dialog.request()
		if result.problem.is_empty():
			_commit_clip(result.target, result.clip)
		dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered(Vector2i(820, 370))


# 他の動きや骨には触れず、一覧で新しい動きをすぐに選ぶ。
func _commit_clip(id: String, clip: Dictionary) -> void:
	_clip_origins[id] = clip_id
	begin_edit()
	draft.clips[id] = clip
	end_edit()
	_select_clip(id)


class RetargetDialog extends ConfirmationDialog:
	var source: Dictionary
	var destination: Dictionary
	var from_bones: Dictionary
	var to_bones: Dictionary
	var clip_id := ""
	var mapping := {}
	var rows: VBoxContainer
	var slots: OptionButton
	var new_name: LineEdit
	var replace: CheckButton
	var status: Label
	var importing_pose := false
	var transfer_source: Dictionary
	var ignored_bones := 0

	func setup(original: Dictionary, target: Dictionary, filename: String, pose := false) -> void:
		source = original
		destination = target
		from_bones = Retarget.bones_by_id(source)
		to_bones = Retarget.bones_by_id(destination)
		importing_pose = pose
		title = "別の骨組みから姿勢を移す" if pose else "別の骨組みから動きを移す"
		get_ok_button().text = "適用"
		get_cancel_button().text = "キャンセル"

		var fields := VBoxContainer.new()
		fields.add_theme_constant_override("separation", 8)
		add_child(fields)
		var file := _label(fields, "%s  →  %s" % [filename, destination.name])
		file.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		var clips := _picker(fields, "元の姿勢" if pose else "元の動き", "MotionRetargetSource")
		var available: Array = source.saved_poses.keys() if pose else source.clips.keys()
		if pose:
			available.sort()
		for id: String in available:
			_item(clips, id if pose else str(CLIPS.get(id, id)), id)
			if not pose and id == "walk":
				clips.select(clips.item_count - 1)
		clip_id = clips.get_item_metadata(clips.selected)
		clips.item_selected.connect(func(index: int):
			clip_id = clips.get_item_metadata(index)
			mapping.clear()
			if importing_pose:
				new_name.text = clip_id + "の移し替え"
			_build_rows())

		if not pose:
			_add_clip_destination(fields)
		new_name = LineEdit.new()
		new_name.name = "MotionRetargetName"
		new_name.placeholder_text = "新しい姿勢の名前" if pose else "新しい動きの名前"
		new_name.text = (clip_id if pose else str(CLIPS.get(clip_id, clip_id))) + "の移し替え"
		fields.add_child(new_name)
		new_name.text_changed.connect(func(_text: String): _refresh())
		if not pose:
			replace = CheckButton.new()
			replace.name = "MotionRetargetReplace"
			replace.text = "選んだ動きだけを上書きする"
			replace.toggled.connect(func(_on: bool): _refresh())
			fields.add_child(replace)

		var headings := HBoxContainer.new()
		fields.add_child(headings)
		_label(headings, "元の骨").custom_minimum_size.x = 130
		_label(headings, "移し先の骨").size_flags_horizontal = Control.SIZE_EXPAND_FILL
		_label(headings, "基準姿勢の差").custom_minimum_size.x = 320
		var scroll := ScrollContainer.new()
		scroll.custom_minimum_size.y = 175
		scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		fields.add_child(scroll)
		rows = VBoxContainer.new()
		rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(rows)
		status = _label(fields, "")
		status.name = "MotionRetargetStatus"
		status.custom_minimum_size.x = 620
		status.max_lines_visible = 3
		status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_build_rows()

	func _label(parent: Control, text: String) -> Label:
		var label := Label.new()
		label.text = text
		parent.add_child(label)
		return label

	func _picker(parent: Control, caption: String, name_: String) -> OptionButton:
		var line := HBoxContainer.new()
		parent.add_child(line)
		_label(line, caption).custom_minimum_size.x = 124
		var choice := OptionButton.new()
		choice.name = name_
		choice.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(choice)
		return choice

	# 動きを移すときだけ、既存の動きへの明示的な上書きを選べる。
	func _add_clip_destination(fields: VBoxContainer) -> void:
		slots = _picker(fields, "書き込む動き", "MotionRetargetDestination")
		_item(slots, "新しい名前", "")
		var names := CLIPS.duplicate()
		for id: String in destination.clips:
			if not names.has(id):
				names[id] = id
		for id: String in names:
			_item(slots, names[id], id)
		slots.item_selected.connect(func(_index: int):
			replace.set_pressed_no_signal(false)
			_refresh())

	func _item(picker: OptionButton, title_: String, id: String) -> void:
		picker.add_item(title_)
		picker.set_item_metadata(picker.item_count - 1, id)

	func _build_rows() -> void:
		for child in rows.get_children():
			rows.remove_child(child)
			child.queue_free()
		transfer_source = Retarget.with_pose_clip(source, clip_id) if importing_pose else source
		if importing_pose:
			var tracks: Dictionary = transfer_source.clips.get(clip_id, {}).get("tracks", {})
			ignored_bones = source.saved_poses[clip_id].size() - tracks.size()
		for id in Retarget.required_bones(transfer_source, clip_id):
			var bone: Dictionary = from_bones[id]
			var row := HBoxContainer.new()
			rows.add_child(row)
			var title_ := _label(row, _bone_caption(bone))
			title_.custom_minimum_size.x = 130
			title_.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			var picker := OptionButton.new()
			picker.name = "MotionRetargetBone_" + id.validate_node_name()
			picker.custom_minimum_size.x = 160
			picker.fit_to_longest_item = false
			picker.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(picker)
			_item(picker, "未割当", "")
			for target: String in to_bones:
				_item(picker, _bone_caption(to_bones[target]), target)
			picker.select(0)
			var difference := _label(row, "")
			difference.custom_minimum_size.x = 320
			difference.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
			picker.item_selected.connect(func(index: int):
				var target: String = picker.get_item_metadata(index)
				mapping[id] = target
				difference.text = _rest_difference(bone, to_bones[target]) if not target.is_empty() else ""
				difference.tooltip_text = difference.text
				_refresh())
		_refresh()

	func _bone_caption(definition: Dictionary) -> String:
		var title_: String = definition.get("name", definition.id)
		return "%s（%s）" % [title_, definition.id] if title_ != definition.id else title_

	func _rest_difference(from: Dictionary, to: Dictionary) -> String:
		var rotation := float(to.get("rotation", 0.0)) - float(from.get("rotation", 0.0))
		var dx := float(to.get("x", 0.0)) - float(from.get("x", 0.0))
		var dy := float(to.get("y", 0.0)) - float(from.get("y", 0.0))
		if is_zero_approx(rotation) and is_zero_approx(dx) and is_zero_approx(dy) 				and from.get("scale_x", 1.0) == to.get("scale_x", 1.0) and from.get("scale_y", 1.0) == to.get("scale_y", 1.0):
			return "同じ基準姿勢"
		var former_x := float(from.get("scale_x", 1.0))
		var former_y := float(from.get("scale_y", 1.0))
		var next_x := float(to.get("scale_x", 1.0))
		var next_y := float(to.get("scale_y", 1.0))
		if minf(minf(former_x, former_y), minf(next_x, next_y)) <= 0.0:
			return "反転または倍率ゼロ"
		return "角度 %+.0f°  位置 %+.1f,%+.1f  倍率 %.2f,%.2f" % [
			rotation, dx, dy, next_x / former_x, next_y / former_y]


	func request() -> Dictionary:
		if importing_pose and transfer_source.clips.is_empty():
			return {"problem":"この姿勢には作品に残っている骨がありません。"}
		var result := Retarget.build(transfer_source, clip_id, destination, mapping)
		if not result.problem.is_empty():
			return result
		if importing_pose:
			return _pose_request(result.clip)
		var slot: String = slots.get_item_metadata(slots.selected)
		var target := new_name.text.strip_edges() if slot.is_empty() else slot
		if slot.is_empty() and (target.is_empty() or target.length() > 80 or destination.clips.has(target) or CLIPS.has(target) or target in CLIPS.values()):
			return {"problem":"重複しない動きの名前を1〜80文字で入力してください。"}
		if destination.clips.has(target) and not replace.button_pressed:
			return {"problem":"書き込み先の動きがあります。選んだ動きの上書きを明示してください。"}
		var candidate := destination.duplicate()
		candidate.clips = destination.clips.duplicate()
		candidate.clips[target] = result.clip
		var problem := Rig.validate(candidate)
		return {"problem":problem, "target":target, "clip":result.clip}

	# 変換したキーから、対応した骨の姿勢だけを取り出して登録する。
	func _pose_request(clip: Dictionary) -> Dictionary:
		var target := new_name.text.strip_edges()
		var library: Dictionary = destination.get("saved_poses", {})
		if target.is_empty() or target.length() > 80:
			return {"problem":"姿勢の名前を1〜80文字で入力してください。"}
		if library.has(target):
			return {"problem":"同じ名前の姿勢があります。別の名前を入力してください。"}
		var temporary := destination.duplicate()
		temporary.clips = {target: clip}
		var values := Rig.local_pose(temporary, target, 0.0)
		var pose := {}
		for id: String in clip.tracks:
			pose[id] = values[id]
		temporary.saved_poses = library.duplicate()
		temporary.saved_poses[target] = pose
		return {"problem":Rig.validate(temporary), "target":target, "pose":pose}

	func _refresh() -> void:
		if not importing_pose:
			var slot: String = slots.get_item_metadata(slots.selected)
			new_name.visible = slot.is_empty()
			replace.visible = not slot.is_empty() and destination.clips.has(slot)
		var result := request()
		get_ok_button().disabled = not result.problem.is_empty()
		if get_ok_button().disabled:
			status.text = result.problem
		elif importing_pose:
			status.text = "姿勢の一覧へ登録します。動きのキーはそのままです。"
			if ignored_bones > 0:
				status.text += " 元の作品にもうない骨 %d 本は省きます。" % ignored_bones
		else:
			status.text = "選んだ動きだけを書き換えます。"
		status.tooltip_text = status.text


# 槍の絵がある場合だけ、移動に合わせて絵も描き換える。
func _assign_spear_art(id: String, spear: Dictionary) -> void:
	begin_edit()
	if id.is_empty():
		spear.erase("part")
	else:
		spear.part = id
	end_edit()
	_rebuild_fields()

func _add_clip() -> void:
	begin_edit()
	draft.clips[clip_id] = {"duration": 1.0, "loop": clip_id not in ["spear", "hit", "defeat"], "tracks": {}}
	if clip_id == "spear" and not bone_id.is_empty():
		draft.clips[clip_id].spear = {"bone": bone_id, "from": [0, 0], "to": [32, -12],
			"keys": [[0.0, 0.0], [0.3, 1.0], [1.0, 0.0]], "hit_start": 0.22, "hit_end": 0.44}
	end_edit()
	_rebuild_fields()

func _required_duration() -> float:
	var required := 0.03
	var clip := current_clip()
	for track: Dictionary in clip.get("tracks", {}).values():
		for keys: Array in track.values():
			if not keys.is_empty():
				required = maxf(required, float(keys.back()[0]))
	var spear: Dictionary = clip.get("spear", {})
	if not spear.is_empty():
		required = maxf(required, float(spear.hit_end))
		if not spear.keys.is_empty():
			required = maxf(required, float(spear.keys.back()[0]))
	return required

func _change_duration(value: float) -> void:
	_write(value, current_clip(), "duration")
	seek(playhead)
	_rebuild_fields.call_deferred()

func _set_hit_time(value: float, spear: Dictionary, key: String) -> void:
	_write(value, spear, key)
	_rebuild_fields.call_deferred()

func lane_keys(lane: String) -> Array:
	return _lane_keys_for(bone_id, lane)

func select_property(lane: String) -> void:
	if lane == "extension" and not current_clip().has("spear"):
		return
	if property != lane:
		property = lane
		_sync_primary_key()
	_rebuild_fields()
	_refresh()

# 槍の伸びはクリップに一つ、骨のキーは選んだ骨と項目の組で調べる。
func _lane_keys_for(bone: String, lane: String) -> Array:
	var clip := current_clip()
	if lane == "extension":
		return clip.get("spear", {}).get("keys", [])
	return clip.get("tracks", {}).get(bone, {}).get(lane, [])


func key_is_selected(lane: String, index: int) -> bool:
	var keys := lane_keys(lane)
	return index >= 0 and index < keys.size() and _find_selected_key(keys[index]) >= 0


func has_selected_keys() -> bool:
	return not _selected_keys.is_empty()


func _find_selected_key(key: Array) -> int:
	return _selected_keys.find_custom(func(entry: Dictionary) -> bool: return is_same(entry.key, key))


# 参照を使うので、時刻を変えて配列を並べ替えても同じキーを選べる。
func _key_entry(lane: String, key: Array) -> Dictionary:
	return {"bone": "" if lane == "extension" else bone_id, "lane": lane, "key": key}


func _prune_selected_keys() -> void:
	_selected_keys.assign(_selected_keys.filter(func(entry: Dictionary) -> bool:
		return _lane_keys_for(entry.bone, entry.lane).any(func(key: Array) -> bool: return is_same(key, entry.key))))


func _sync_primary_key() -> void:
	var keys := lane_keys(property)
	key_index = -1
	for i in range(_selected_keys.size() - 1, -1, -1):
		var entry := _selected_keys[i]
		if entry.lane != property:
			continue
		var found := keys.find_custom(func(key: Array) -> bool: return is_same(key, entry.key))
		if found >= 0:
			key_index = found
			return


func select_key(lane: String, index: int, add := false) -> void:
	var keys := lane_keys(lane)
	if index < 0 or index >= keys.size():
		return
	pause()
	property = lane
	var key: Array = keys[index]
	var existing := _find_selected_key(key)
	if not add:
		_selected_keys.assign([_key_entry(lane, key)])
	elif existing < 0:
		_selected_keys.append(_key_entry(lane, key))
	else:
		_selected_keys.remove_at(existing)
	_batch_problem = ""
	_sync_primary_key()
	if not add or existing < 0:
		seek(float(key[0]))
	_rebuild_fields()
	_refresh()


# 枠は現在見えている骨の帯を選ぶ。追加選択ではほかの骨のキーを保つ。
func select_key_box(picks: Array, add := false) -> void:
	pause()
	if not add:
		_selected_keys.clear()
	for pick: Array in picks:
		var lane: String = pick[0]
		var index: int = pick[1]
		var keys := lane_keys(lane)
		if index >= 0 and index < keys.size() and _find_selected_key(keys[index]) < 0:
			_selected_keys.append(_key_entry(lane, keys[index]))
			property = lane
	_batch_problem = ""
	_sync_primary_key()
	_rebuild_fields()
	_refresh()


func _clear_selected_keys() -> void:
	_selected_keys.clear()
	_batch_problem = ""
	key_index = -1
	_rebuild_fields()
	_refresh()


# キーの元の帯を集め、骨や項目ごとに重複と範囲を先に検査する。
func _selected_key_groups() -> Array[Dictionary]:
	_prune_selected_keys()
	var by_lane := {}
	for entry: Dictionary in _selected_keys:
		var id := [entry.bone, entry.lane]
		if not by_lane.has(id):
			by_lane[id] = {"bone": entry.bone, "lane": entry.lane,
				"keys": _lane_keys_for(entry.bone, entry.lane), "selected": []}
		by_lane[id].selected.append(entry.key)
	var groups: Array[Dictionary] = []
	groups.assign(by_lane.values())
	return groups


func can_move_selected_keys(delta: float) -> bool:
	return not is_zero_approx(delta) and KeySelection.shift_problem(
		_selected_key_groups(), length_seconds(), delta, false).is_empty()


func move_selected_keys(delta: float) -> bool:
	if is_zero_approx(delta):
		return false
	return _shift_selected_keys(_selected_key_groups(), delta, false)


# 最も早いキーの複製先を再生位置にし、ほかのキーとの間隔を保つ。
func duplicate_selected_keys() -> bool:
	var groups := _selected_key_groups()
	var earliest := INF
	for entry: Dictionary in _selected_keys:
		earliest = minf(earliest, float(entry.key[0]))
	return not groups.is_empty() and _shift_selected_keys(groups, playhead - earliest, true)


func _shift_selected_keys(groups: Array[Dictionary], delta: float, duplicate: bool) -> bool:
	_batch_problem = KeySelection.shift_problem(groups, length_seconds(), delta, duplicate)
	if not _batch_problem.is_empty():
		_refresh()
		return false
	if groups.is_empty():
		return false
	pause()
	begin_edit()
	_selected_keys = KeySelection.apply_shift(groups, length_seconds(), delta, duplicate)
	_sync_primary_key()
	end_edit()
	_rebuild_fields()
	return true


func delete_selected_keys() -> bool:
	var groups := _selected_key_groups()
	_batch_problem = KeySelection.delete_problem(groups)
	if not _batch_problem.is_empty():
		_refresh()
		return false
	if groups.is_empty():
		return false
	pause()
	begin_edit()
	KeySelection.apply_delete(groups)
	_selected_keys.clear()
	key_index = -1
	end_edit()
	_rebuild_fields()
	return true

func _add_key() -> void:
	var clip := current_clip()
	var keys := lane_keys(property)
	var value := 0.0
	if property == "extension":
		value = float(current_pose().get("spear", {}).get("extension", 0.0))
	else:
		var bone := _record(draft.bones, bone_id)
		if bone.is_empty():
			return
		var fallback := float(bone.get(property, 1.0 if property.begins_with("scale") else 0.0))
		var evaluated: Variant = Ease.Keys.sample(keys, playhead)
		value = fallback if evaluated == null else float(evaluated)
	begin_edit()
	if property != "extension":
		if not clip.tracks.has(bone_id):
			clip.tracks[bone_id] = {}
		if not clip.tracks[bone_id].has(property):
			clip.tracks[bone_id][property] = keys
	var index := 0
	while index < keys.size() and float(keys[index][0]) < playhead - 0.0001:
		index += 1
	if index == keys.size() or not is_equal_approx(float(keys[index][0]), playhead):
		keys.insert(index, [playhead, value, "linear"])
	key_index = index
	_selected_keys.assign([_key_entry(property, keys[index])])
	_batch_problem = ""
	end_edit()
	_rebuild_fields()

func _remove_key() -> void:
	begin_edit()
	lane_keys(property).remove_at(key_index)
	key_index = -1
	end_edit()
	_rebuild_fields()

func _move_key(value: float, key: Array) -> void:
	_write_component(value, key, 0)
	seek(value)

func _segment_progress(left: Array, right: Array) -> float:
	var span := float(right[0]) - float(left[0])
	return -1.0 if span <= 0 or playhead < float(left[0]) or playhead > float(right[0]) else (playhead - float(left[0])) / span

func _change_ease(kind: String, handles: Array, key: Array) -> void:
	key.resize(4 if kind == "curve" else 3)
	key[2] = kind
	if kind == "curve":
		key[3] = handles.duplicate()
	_refresh()

# キャンバスの座標を、親の骨の座標へ変換してから軸や始点を動かす。
func drag_handle(kind: String, id: String, point: Vector2, corner := -1) -> void:
	if kind in ["part", "corner", "mesh"] and not part_editable(id):
		return
	var pose := current_pose()
	if kind == "corner":
		_drag_corner(id, corner, point, pose)
		_refresh()
		return
	if kind == "mesh":
		_drag_mesh(id, corner, point, pose)
		_refresh()
		return
	var bones: Dictionary = pose.get("bones", {})
	var target := _record(draft.bones, id)
	if kind == "bone" and not target.is_empty():
		var parent: Transform2D = bones.get(target.parent, Transform2D.IDENTITY)
		var local := parent.affine_inverse() * point
		target.x = snappedf(local.x, 0.1)
		target.y = snappedf(local.y, 0.1)
	elif kind == "part":
		target = _record(draft.parts, id)
		if target.is_empty():
			return
		var basis: Transform2D = bones.get(target.bone, Transform2D.IDENTITY)
		var local := basis.affine_inverse() * point
		target.x = snappedf(local.x, 0.1)
		target.y = snappedf(local.y, 0.1)
	elif kind in ["from", "to"]:
		var spear: Dictionary = current_clip().get("spear", {})
		if spear.is_empty():
			return
		if kind == "from":
			var basis: Transform2D = bones.get(spear.bone, Transform2D.IDENTITY)
			point = basis.affine_inverse() * point
		spear[kind] = [snappedf(point.x, 0.1), snappedf(point.y, 0.1)]
	_refresh()

# キャンバス上の位置を、隅が従う骨の座標と画像の寸法に合わせて逆変換する。
func _drag_corner(id: String, index: int, point: Vector2, pose: Dictionary) -> void:
	if not has_corners(id) or index < 0 or index >= Rig.CORNER_UVS.size():
		return
	var part := _record(draft.parts, id)
	for sampled: Dictionary in pose.get("parts", []):
		if sampled.id != id:
			continue
		var art: Texture2D = _canvas.texture_for_path(sampled.image)
		if art == null:
			return
		var transforms: Array = sampled.get("corner_transforms", [])
		var basis: Transform2D = transforms[index] if not transforms.is_empty() else sampled.transform
		if is_zero_approx(basis.determinant()):
			return
		var local := basis.affine_inverse() * point
		var offset: Vector2 = (local + Vector2(sampled.pivot)) / art.get_size() - Rig.CORNER_UVS[index]
		offset = offset.clamp(Vector2(-4, -4), Vector2(4, 4)).snapped(Vector2(0.0001, 0.0001))
		_ensure_corners(part)
		part.corner_offsets[index] = [offset.x, offset.y]
		return


# ドラッグを、選んだピンの骨と画像寸法を基準にしたずれへ戻す。
func _drag_mesh(id: String, index: int, point: Vector2, pose: Dictionary) -> void:
	if not has_mesh(id) or index < 0 or index >= Rig.MESH_UVS.size():
		return
	for sampled: Dictionary in pose.get("parts", []):
		if sampled.id != id:
			continue
		var art: Texture2D = _canvas.texture_for_path(sampled.image)
		var basis: Transform2D = sampled.mesh_transforms[index]
		if art == null or is_zero_approx(basis.determinant()):
			return
		var local := basis.affine_inverse() * point
		var uv: Vector2 = Rig.MESH_UVS[index]
		var offset: Vector2 = (local + Vector2(sampled.pivot)) / art.get_size() - uv
		offset = offset.clamp(Vector2(-4, -4), Vector2(4, 4)).snapped(Vector2(0.0001, 0.0001))
		_record(draft.parts, id).mesh[index].offset = [offset.x, offset.y]
		return


func select_handle(kind: String, id: String, corner := -1) -> void:
	if kind in ["part", "corner", "mesh"] and not part_editable(id):
		return
	if kind == "corner":
		part_id = id
		corner_index = clampi(corner, 0, 3)
	elif kind == "mesh":
		part_id = id
		mesh_index = clampi(corner, 0, 8)
	elif kind == "bone":
		bone_id = id
		part_id = ""
	elif kind == "part":
		bone_id = _record(draft.parts, id).bone
		part_id = id
	_rebuild()

func finish_drag() -> void:
	end_edit()
	_rebuild_fields()
