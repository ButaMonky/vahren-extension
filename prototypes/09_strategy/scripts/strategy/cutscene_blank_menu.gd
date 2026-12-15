# レイヤー編集の空白メニュー。順序は AviUtl2 2.1.21a の実機記録。
extends RefCounted

const Insert := preload("cutscene_insert_frames.gd")
const RangeCut := preload("cutscene_range_cut.gd")
const Selection := preload("cutscene_object_selection.gd")
const MenuOrder := preload("cutscene_menu_order.gd")
const Alias := preload("cutscene_alias.gd")
const MENU := "res://scripts/strategy/cutscene_blank_menu.json"
const MEDIA := "メディアオブジェクトを追加"
const FILTER := "フィルタオブジェクトを追加"
const EFFECT := "フィルタ効果を追加"
const OPTIONS := "オプション"
const CLICK := "プレビュー再生をクリックで停止"
const SWITCHES := {
	"空のシーンへのドラッグ＆ドロップ時にシーン設定を合わせる": "adjust_scene_by_drop",
	"動画ファイルのドラッグ＆ドロップ時に音声を分離": "separate_video_audio",
	"対象レイヤー範囲を表示": "show_control_ranges",
	"レイヤーのロック時にオブジェクトのプレビュー編集もロック": "lock_preview_with_layer",
	"選択オブジェクトの追従": "follow_selection",
	"グリッド(BPM)の表示": "show_tempo",
	"シングルクリックでオブジェクトをフォーカス(レイヤー)": "focus_on_click",
	"オブジェクトのクリック時にレイヤーを選択": "select_layer_on_click",
	"スクロールバーを上側に表示": "scrollbar_above",
	"カーソルをフレーム範囲で表示": "frame_cursor_wide",
	"メディアオブジェクトの長さ補正時に開始位置を固定する": "fixed_media_start",
	"中間点追加・分割を現在のフレームで行う": "point_at_playhead",
	"オブジェクトの区間変更時に時間を表示": "show_edge_time",
	"開始終了点移動時に隣接オブジェクトを移動": "move_adjacent",
	"オブジェクトのスナップ(レイヤー)": "snap_objects",
	"カーソル移動のスナップ(レイヤー)": "snap_cursor",
	"クリック時にオブジェクトのグループを選択(レイヤー)": "select_group_on_click",
	"音声波形の表示": "show_waveform",
	"音声波形を絶対値で表示": "absolute_waveform",
	"音声波形表示時はオブジェクト名を非表示": "hide_waveform_name",
	"オブジェクト名を常に先頭から表示": "follow_band_name",
	"マウスホイールで縦スクロール(レイヤー)": "wheel_vertical",
	"マウスホイールの拡大縮小を現在のフレーム基準にする": "wheel_playhead",
}
const TRACKS := {
	"部分フィルタ": "partial_filter", "走査線": "scanlines", "周辺ボケ光量": "vignette",
	"フレームバッファ": "frame_buffer", "オーディオバッファ": "audio_buffer", "直前オブジェクト": "previous_object",
	"図形": "figure", "モデルファイル": "model_object",
	"動画ファイル": "video", "画像ファイル": "background", "音声ファイル": "audio", "テキスト": "text",
	"カメラ制御": "camera_control",
	"パーティクル出力": "particle_output", "パーティクル出力(カメラ制御)": "camera_particle_output", "シーン": "composition",
	"グループ制御": "group_control", "グループ制御(音声)": "audio_group_control",
	"時間制御(オブジェクト)": "time_control_object", "画像合成(オブジェクト)": "image_composite",
}


static func build(board: Control, layer: int, at: float, can_place: bool, ctrl_pressed := false) -> PopupMenu:
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string(MENU))
	var menu := PopupMenu.new()
	menu.name = &"StoryAddObjectMenu"
	_fill(menu, entries, "", board, layer, at, can_place, false, ctrl_pressed)
	board._panel_layout.append_menu(menu, "timeline")
	# 空白では「オプション」と「ウィンドウ配置」が同じ区画に並ぶ。
	if menu.item_count >= 2 and menu.is_item_separator(menu.item_count-2):
		menu.remove_item(menu.item_count-2)
	preload("cutscene_popup_style.gd").space_blank(menu)
	return menu


# 編集メニューからは余白メニューの該当する階層だけを開く。
static func open_current(board: Control, branch: String, layer: int) -> void:
	if board.shot.is_empty():
		return
	var line: Control = board._timeline
	var at: float = line.frame_range._frame(line, board.time) / float(line.FPS)
	var span: PackedFloat64Array = board.Layers.free_span(board.shot, layer, at, 3.0)
	var can_place: bool = not span.is_empty() and span[1] - span[0] >= board.TRACK_MIN_LENGTH
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string(MENU))
	for entry: Variant in entries:
		if entry is Array and entry[0] == branch:
			var menu := PopupMenu.new()
			menu.name = &"StoryCurrentAddMenu"
			_fill(menu, MenuOrder.object_tree(branch, Alias.extend_tree(branch, entry[1])), branch, board, layer, at, can_place)
			preload("cutscene_popup_style.gd").apply(menu)
			menu.popup_hide.connect(menu.queue_free)
			board._panel_layout.popup_at_panel(menu, "timeline")
			return


# 空白・時間目盛・横倍率の末尾は同じ実機記録を持つ。
static func append_view(menu: PopupMenu, board: Control) -> void:
	var entries: Array = JSON.parse_string(FileAccess.get_file_as_string(MENU))
	_fill(menu, entries.slice(entries.find("グリッド(BPM)の表示")), "", board, 0, 0.0, false)
	board._panel_layout.append_menu(menu, "timeline")


static func _fill(menu: PopupMenu, entries: Array, parent: String, board: Control, layer: int, at: float, can_place: bool, in_options := false, ctrl_pressed := false) -> void:
	for entry: Variant in entries:
		var label: String = entry[0] if entry is Array else entry
		if menu.item_count > 0 and parent.is_empty() and label in ["フィルタ効果を追加", "貼り付け", "選択範囲を切り取り", "オブジェクト選択", "グリッド(BPM)の表示", OPTIONS]:
			menu.add_separator()
		var index := menu.item_count
		if entry is Array:
			var child := PopupMenu.new()
			var branch := label if parent.is_empty() else parent
			# 追加メニューで同じ階層名を使っても、本来のオプション直下だけで再生設定を扱う。
			var preview_option := in_options and label == CLICK
			if preview_option:
				for mode in entry[1].size():
					child.add_radio_check_item(entry[1][mode])
					child.set_item_checked(mode, mode == board._timeline.preview_click)
				child.index_pressed.connect(_preview_click.bind(board._timeline))
			else:
				var items: Array = MenuOrder.object_tree(label, Alias.extend_tree(label, entry[1])) if parent.is_empty() else entry[1]
				_fill(child, items, branch, board, layer, at, can_place, parent.is_empty() and label == OPTIONS)
			menu.add_submenu_node_item(label, child)
			if preview_option:
				menu.set_item_as_checkable(index, true)
				menu.set_item_checked(index, board._timeline.preview_click != board._timeline.PreviewClick.OFF)
			# 空白を右クリックしてメニューを開いた瞬間のCtrlだけで親の状態を決める。
			if parent.is_empty() and label == "オブジェクト選択":
				menu.set_item_disabled(index, not ctrl_pressed)
			continue
		var action := Callable()
		if SWITCHES.has(label):
			menu.add_check_item(label)
			menu.set_item_checked(index, board._timeline.get(SWITCHES[label]))
			action = _toggle.bind(board._timeline, SWITCHES[label])
		else:
			menu.add_item(label)
			if label == "グリッド(BPM)の設定":
				action = board._timeline.tempo.settings.bind(board)
			elif parent in [FILTER, EFFECT] and can_place:
				var as_effect := parent == EFFECT
				if not board.Cuts.FilterObjects.kind_for(label, as_effect).is_empty():
					action = board._add_at_layer.bind(label, layer, at, as_effect)
			elif parent == MEDIA and TRACKS.has(label) and can_place:
				if label != "シーン" or not board._available_compositions().is_empty():
					action = board._add_at_layer.bind(TRACKS[label], layer, at)
			elif parent == MEDIA and can_place and board.Cuts.Custom.Fields.NAMES.values().has(label):
				action = board._add_at_layer.bind(board.Cuts.Custom.Fields.NAMES.find_key(label), layer, at)
			elif parent == MEDIA and not Alias.menu_path(label).is_empty():
				action = Alias.add.bind(board, Alias.menu_path(label), layer, at)
			elif parent == "オブジェクト選択" and Selection.COMMANDS.has(label):
				var mode: int = Selection.COMMANDS[label]
				action = Selection.apply.bind(board, mode)
			elif parent.is_empty() and label == Insert.COMMAND and board._display == 0:
				action = Insert.open.bind(board, at)
			elif parent.is_empty() and RangeCut.COMMANDS.has(label) and RangeCut.available(board):
				action = RangeCut.apply.bind(board, label)
			elif parent.is_empty() and label == "貼り付け" and board._last_copy_was_bands and not board._band_clipboard.is_empty():
				action = board._paste_at_layer.bind(layer, at)
		menu.set_item_disabled(index, not action.is_valid())
		if action.is_valid():
			menu.set_item_metadata(index, action)
	menu.index_pressed.connect(_activate.bind(menu))


static func _preview_click(index: int, line: Control) -> void:
	line.preview_click = line.PreviewClick.OFF if line.preview_click == index else index


static func _activate(index: int, menu: PopupMenu) -> void:
	if menu.is_item_disabled(index):
		return
	var action: Variant = menu.get_item_metadata(index)
	if action is Callable and action.is_valid():
		action.call()


static func _toggle(line: Control, property: String) -> void:
	if property == "lock_preview_with_layer":
		line.workbench._toggle_layer_preview_lock()
		return
	line.set(property, not line.get(property))
	if property == "show_tempo":
		line.tempo.dragging = -1
		line.clamp_view()
	line.queue_redraw()
