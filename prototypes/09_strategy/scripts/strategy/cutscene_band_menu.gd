# AviUtl2 2.1.21a の「レイヤー円」から取得した帯メニュー。
extends RefCounted

const Style := preload("cutscene_popup_style.gd")
const RangeCut := preload("cutscene_range_cut.gd")
const Alignment := preload("cutscene_band_alignment.gd")
const PresetMenu := preload("cutscene_object_preset_menu.gd")
const LengthDialog := preload("cutscene_length_dialog.gd")

const Split := preload("cutscene_band_split.gd")
const Points := preload("cutscene_band_points.gd")
const Groups := preload("cutscene_band_groups.gd")
const Keys := preload("cutscene_key_tools.gd")
const Effects := preload("cutscene_effect_menu.gd")
const SWITCHES := {
	"上のオブジェクトでクリッピング": "upper",
	"クリッピングオブジェクト": "light",
	"カメラ制御の対象": "camera",
}
const FILTER := Effects.FILTER


static func build(board: Control, index: int, clicked := -1.0, explicit_selection := false, pointed := {}) -> PopupMenu:
	var popup := PopupMenu.new()
	popup.name = &"StoryBandMenu"
	if explicit_selection:
		popup.window_input.connect(_cancel_selection.bind(popup, board))
	var track: Dictionary = board.shot.tracks[index]
	var clicked_outside: bool = not board._band_selection.has(track.id)
	# 選択外をつかむときに合流する Ctrl 選択は、右クリックの対象には含めない。
	var ids: Dictionary = board._band_targets(track, clicked_outside, false)
	var members: Array = board.shot.tracks.filter(func(t: Dictionary) -> bool: return ids.has(t.id))
	var editable := not members.any(func(t: Dictionary) -> bool: return t.get("locked", false))
	# 中間点・名前・チェック項目は右クリックした帯だけを編集するので、その帯と同じ組の鍵だけを見る。
	var target_editable: bool = board._can_edit_target(track)
	var single_editable := target_editable and not explicit_selection
	var group := Groups.group_of(track)
	var together := not group.is_empty() and members.all(func(t: Dictionary) -> bool: return Groups.group_of(t) == group)
	var line: Control = board._timeline
	var cursor: float = board.time if clicked < 0.0 else clicked
	var at: float = board.time if clicked < 0.0 or line.point_at_playhead else roundf(cursor * line.FPS) / line.FPS
	var add_at := Points.menu_add_time(track, board.time if clicked < 0.0 or line.point_at_playhead else Points.menu_cursor_time(line, cursor), line.FPS)
	var remove_at := Points.menu_remove_time(line, track, cursor)
	var enabled := {
		PresetMenu.COMMAND: PresetMenu.available(board, ids),
		"整列": editable and ids.size() > 1,
		"左側に詰める": editable, "切り取りして詰める": editable,
		"切り出し": editable and RangeCut.available(board),
		"長さを変更": editable,
		"中間点を追加": single_editable and add_at >= 0.0,
		"中間点を削除": single_editable and remove_at >= 0.0,
		"切り取り": editable, "コピー": editable, "削除": editable, "複製": editable,
		"貼り付け": board._last_copy_was_bands and not board._band_clipboard.is_empty(),
		"分割": editable \
			and members.any(func(t: Dictionary) -> bool: return Split.crosses(t, at, board.TRACK_MIN_LENGTH)),
		"オブジェクト名を変更": single_editable,
		"グループ化": editable and ids.size() > 1 and not together,
		"グループ解除": editable and members.any(func(t: Dictionary) -> bool: return t.has("band_group")),
		"エイリアスをファイルに保存": editable,
		"エイリアスを作成": editable,
	}
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string(Effects.BAND_MENU))
	# Ctrl選択での複製・整列と違い、チェック項目はマウス直下の帯にだけ作用する。
	var switch_track: Dictionary = pointed if explicit_selection else track
	var show_switches: bool = not switch_track.is_empty() and switch_track.kind != "audio"
	_fill(popup, entries, enabled, track, board, ids.duplicate(), show_switches)
	for i in popup.item_count:
		var label := popup.get_item_text(i)
		if label == "分割":
			Style.shortcut_hint(popup, i, "オブジェクトを分割")
		if track.get("locked", false) and not SWITCHES.has(label):
			popup.set_item_disabled(i, true)
			continue
		if SWITCHES.has(label):
			var available: bool = board._has_preview_anchor(switch_track.kind)
			if explicit_selection:
				popup.set_item_metadata(i, switch_track.id)
			popup.set_item_as_checkable(i, true)
			popup.set_item_disabled(i, not board._can_edit_target(switch_track) or not available)
			popup.set_item_checked(i, available and board._inspector.heading_active(SWITCHES[label], switch_track))
		if label == "整列":
			var child := popup.get_node(popup.get_item_submenu(i)) as PopupMenu
			child.index_pressed.connect(_activate.bind(child, board, String(track.id), at, ids.duplicate()))
	popup.index_pressed.connect(_activate.bind(popup, board, String(track.id), at, ids.duplicate(), add_at, remove_at))
	# 帯の末尾はエイリアス作成。ウィンドウ配置はパネル側から開く。
	Style.apply(popup)
	var audio: bool = track.kind == "audio"
	Style._space_column(popup, 22 if audio else 38, audio)
	for i in popup.item_count:
		var child := popup.get_item_submenu_node(i)
		if child == null:
			continue
		child.visibility_changed.connect(Style._overlap_right.bind(popup, child, 6))
		if popup.get_item_text(i) == FILTER:
			Effects._space(child)
			if audio and child.item_count == 1 and child.get_item_text(0) == "音声効果":
				child.add_theme_constant_override("item_end_padding", child.get_theme_constant("item_end_padding") - 1)
		elif popup.get_item_text(i) == "整列":
			Style._space_column(child, 36, true)
	return popup


# 親をEscで閉じるときだけ、Ctrlを離していれば元の設定対象に戻る。
# 子メニューの取消・項目の実行・フォーカス移動による非表示とは区別する。
static func _cancel_selection(event: InputEvent, popup: PopupMenu, board: Control) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.keycode != KEY_ESCAPE:
		return
	for child in popup.get_children():
		if child is PopupMenu and child.visible:
			return
	if event.ctrl_pressed:
		popup.set_input_as_handled()
		popup.hide()
	elif event.is_action_pressed(&"ui_cancel", false, true) and board._ctrl_bands:
		board._timeline._set_box_selection({})


static func _fill(menu: PopupMenu, entries: Array, enabled := {}, track := {}, board: Control = null, ids := {}, show_switches := true) -> void:
	for item: Variant in entries:
		var label: String = item[0] if item is Array else item
		if not show_switches and SWITCHES.has(label):
			continue
		if not enabled.is_empty() and label in ["左側に詰める", "整列", "オブジェクト名を変更", "中間点を追加", "グループ化", "上のオブジェクトでクリッピング", "エイリアスをファイルに保存"]:
			menu.add_separator()
		if enabled.is_empty() and label in ["オブジェクトを詰めて開始位置を揃える", "オブジェクトを均等配置"]:
			menu.add_separator()
		var i := menu.item_count
		if label == PresetMenu.COMMAND:
			var presets := PresetMenu.build(board, board.shot, ids) if enabled[label] else PopupMenu.new()
			menu.add_submenu_node_item(label, presets)
			menu.set_item_disabled(i, presets.item_count == 0)
		elif item is Array and label == FILTER:
			var effects := Effects.build(board, track, item[1])
			menu.add_submenu_node_item(label, effects)
			menu.set_item_disabled(i, effects.item_count == 0 or not board._can_edit_target(track))
		elif item is Array:
			var child := PopupMenu.new()
			_fill(child, item[1])
			menu.add_submenu_node_item(label, child)
			if label == "整列":
				menu.set_item_disabled(i, not enabled.get(label, false))
				for j in child.item_count:
					child.set_item_disabled(j, menu.is_item_disabled(i) or not Alignment.COMMANDS.has(child.get_item_text(j)))
		else:
			menu.add_item(label)
			menu.set_item_disabled(i, not enabled.get(label, false))


static func _activate(i: int, menu: PopupMenu, board: Control, id: String, at: float, menu_ids := {}, add_at := -1.0, remove_at := -1.0) -> void:
	if menu.is_item_disabled(i) or menu.is_item_separator(i) or not menu.get_item_submenu(i).is_empty():
		return
	var action := menu.get_item_text(i)
	if SWITCHES.has(action) and menu.get_item_metadata(i) != null:
		var pointed := Keys.track_index(board.shot, String(menu.get_item_metadata(i)))
		if pointed >= 0 and board._can_edit_target(board.shot.tracks[pointed]):
			board._inspector.toggle_target(SWITCHES[action], board.shot.tracks[pointed])
		return
	var index := Keys.track_index(board.shot, id)
	if index < 0 or board.shot.tracks[index].get("locked", false):
		return
	if action == "貼り付け":
		board._paste_bands()
		return
	if not board._can_edit_target(board.shot.tracks[index]):
		return
	# 右クリックで主選択を切り替える前に、メニューを開いた位置と選択を使う。
	if action == "エイリアスをファイルに保存":
		preload("cutscene_alias.gd").export_selection(board, menu_ids)
		return
	if action == "分割" and (menu_ids.size() > 1 or board._ctrl_bands):
		var focus: int = board.selected if board._band_selection.has(id) else index
		board._split_selected_bands(at, menu_ids, focus)
		return
	if not board._band_selection.has(id):
		board._select_band(index, false, not board._timeline.select_group_on_click)
	if Alignment.COMMANDS.has(action):
		Alignment.apply(board, action, id, menu_ids)
		return
	if board.selected != index and not (board._ctrl_bands and action == "コピー"):
		board.select_track(index, board._individual_bands, board._ctrl_bands)
	if SWITCHES.has(action):
		board._inspector.toggle_heading(SWITCHES[action])
		return
	match action:
		"左側に詰める": Alignment.ripple(board, false)
		"切り取りして詰める": Alignment.ripple(board, true)
		"切り取り": board._remove_bands(true)
		"コピー": board._copy_bands()
		"削除": board._remove_bands(false)
		"複製": board._duplicate_bands()
		"分割": board._split_current_track(at)
		"切り出し": RangeCut.extract(board)
		"長さを変更": LengthDialog.show_for(board, board._timeline)
		"中間点を追加": Points.edit(board, board.shot.tracks[index], add_at, false)
		"中間点を削除": Points.edit(board, board.shot.tracks[index], remove_at, true)
		"オブジェクト名を変更": board._rename_object(board.shot.tracks[index])
		"グループ化", "グループ解除": board._group_bands(action == "グループ解除")
		"エイリアスを作成": preload("cutscene_alias.gd").open_create(board, board._command_band_ids())
