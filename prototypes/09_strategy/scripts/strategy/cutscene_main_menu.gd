# AviUtl2 2.1.21a のメニュー順。履歴やPC固有の項目はコピーしない。
extends HBoxContainer

const SceneHeading := preload("cutscene_scene_heading.gd")
const RangeCut := preload("cutscene_range_cut.gd")
const Alignment := preload("cutscene_band_alignment.gd")
const PresetMenu := preload("cutscene_object_preset_menu.gd")
const LengthDialog := preload("cutscene_length_dialog.gd")

# 実機のメニュー領域。1920px基準での幅。代替書体で足りない場合は自然に広げる。
const WIDTHS := {"ファイル": 73, "編集": 58, "表示": 58, "設定": 58, "その他": 68}
const LOCK_LAYER := "現在のレイヤーをロック"
const SHOW_LAYER := "現在のレイヤーを表示/非表示"
const SHOW_OTHERS := "現在以外のレイヤーを表示/非表示"
const INSERT_LAYER := "現在のレイヤーの上に挿入"
const DUPLICATE_LAYER := "現在のレイヤーを複製"
const DELETE_LAYER := "現在のレイヤーを削除"
const BandPoints := preload("cutscene_band_points.gd")
const BlankMenu := preload("cutscene_blank_menu.gd")
const MenuOrder := preload("cutscene_menu_order.gd")
const AUX_BARS := "補助操作バーを表示"
# ログ表示の右クリック「オプション」と同じ設定画面を開く。台本が無くても使える。
const LOG_SETTINGS := "ログの設定"
const MENU := "res://scripts/strategy/cutscene_main_menu.json"
const ANCHOR_LOCK := "オブジェクトのアンカー操作をロック"
const ObjectSelection := preload("cutscene_object_selection.gd")
const MediaMenu := preload("cutscene_media_menu.gd")
const AppMenu := preload("cutscene_app_menu.gd")
const FileMenu := preload("cutscene_file_menu.gd")
const ExportMenu := preload("cutscene_export_menu.gd")
const ScenePackage := preload("cutscene_scene_package.gd")
const LayoutPresets := preload("cutscene_layout_presets.gd")
const Shortcuts := preload("cutscene_shortcuts.gd")
const PopupStyle := preload("cutscene_popup_style.gd")
const LEVEL_METER := "音量レベルメーターの表示"
const HEIGHT_STEP := {"レイヤーの縦幅を大きく": 1, "レイヤーの縦幅を小さく": -1}
const REFERENCED_SCENE := "オブジェクトが参照しているシーンに移動"
const NEXT_VISIT := "次のシーンに進む(表示履歴)"
const PREVIOUS_VISIT := "前のシーンに戻る(表示履歴)"
const SET_START := "現在のフレームを選択開始フレームにする"
const SET_END := "現在のフレームを選択終了フレームにする"
const JUMP_START := "選択開始フレームに移動"
const JUMP_END := "選択終了フレームに移動"
const CLEAR_RANGE := "フレーム範囲選択を解除"
const SWITCHES := {
	"上のオブジェクトでクリッピングの有効・無効": "upper",
	"カメラ制御の対象オブジェクトの有効・無効": "camera",
	"クリッピングオブジェクトの有効・無効": "light",
}
var board: Variant
var actions := {}
const PREVIEW_SIZES := {"WindowSize": 0, "25%": 25, "50%": 50, "100%": 100, "200%": 200, "300%": 300, "400%": 400, "800%": 800}


# 表示＞カメラ制御の格子・編集視点・クリッピングの視覚化（プレビューの右クリックと同じ切り替え）。
const CAMERA_GUIDES := {"グリッド(カメラ制御)の表示": "grid", "編集視点(カメラ制御)表示": "view",
	"クリッピングオブジェクトの視覚化": "clipping"}


# 実機の項目番号は起動状態で異なるため表示名で操作を対応付ける。
func setup(editor: Control) -> void:
	board = editor
	name = &"StoryMainMenu"
	add_theme_constant_override("separation", 0)
	# #1563 共通操作の設定（中ボタン・Alt+左を右ボタンとして扱う）。メニューの並びに数えない内部の子にする。
	add_child(preload("cutscene_common_ops.gd").create(board), false, Node.INTERNAL_MODE_BACK)
	actions = {
		AUX_BARS: _toggle_aux_bars,
		"グリッド(XY軸)の表示": func(): board._preview_stage.grid.toggle(board),
		"回転アンカーの表示": func(): board._object_guide.toggle_rotation(),
		"グリッド(カメラ制御)の表示": _toggle_camera_guide.bind("grid"),
		"編集視点(カメラ制御)表示": _toggle_camera_guide.bind("view"),
		"クリッピングオブジェクトの視覚化": _toggle_camera_guide.bind("clipping"),
		"グリッド(BPM)の表示": _toggle_tempo,
		"現在のシーンのグリッド(BPM)を設定": _tempo_settings,
		"現在のフレームに" + BlankMenu.MEDIA: _add_current.bind(BlankMenu.MEDIA),
		"現在のフレームに" + BlankMenu.FILTER: _add_current.bind(BlankMenu.FILTER),
		SET_START: _range_command.bind(SET_START), SET_END: _range_command.bind(SET_END),
		JUMP_START: _range_command.bind(JUMP_START), JUMP_END: _range_command.bind(JUMP_END),
		CLEAR_RANGE: _range_command.bind(CLEAR_RANGE),
		"時間制御メニューの設定": _curve_settings,
		"シーンを新規作成": SceneHeading.from_main.bind(board,0),
		"現在のシーンを削除": SceneHeading.from_main.bind(board,1),
		"現在のシーンを複製": SceneHeading.from_main.bind(board,2),
		"現在のシーン名を変更": SceneHeading.from_main.bind(board,5),
		"現在のシーンを設定": SceneHeading.from_main.bind(board,6),
		REFERENCED_SCENE: _enter_referenced_scene,
		NEXT_VISIT: func(): board._navigation.step_visit(board, 1),
		PREVIOUS_VISIT: func(): board._navigation.step_visit(board, -1),
		LOG_SETTINGS: func(): board._edit_log.open_settings(),
		"ショートカットキーの設定": preload("cutscene_shortcuts.gd").open_dialog.bind(board),
		"共通操作の設定": preload("cutscene_common_ops.gd").open_dialog.bind(board),
		"オブジェクトを左側に詰める": Alignment.ripple.bind(board, false),
		"オブジェクトを切り取りして詰める": Alignment.ripple.bind(board, true),
		RangeCut.EXTRACT: RangeCut.extract.bind(board),
		"オブジェクトの長さを変更": LengthDialog.show_for.bind(board, self),
		ANCHOR_LOCK: _lock_anchors,
		"オブジェクトを切り取り": board._remove_bands.bind(true), "オブジェクトをコピー": board._copy_bands,
		"オブジェクトを貼り付け": board._paste_bands, "オブジェクトを削除": board._remove_bands.bind(false),
		"オブジェクトを複製": board._duplicate_bands, "オブジェクトを分割": board._split_current_track,
		LOCK_LAYER: _toggle_layer_lock,
		SHOW_LAYER: _layer_preview.bind(false), SHOW_OTHERS: _layer_preview.bind(true),
		INSERT_LAYER: _layer_edit.bind(4), DUPLICATE_LAYER: _duplicate_layer, DELETE_LAYER: _layer_edit.bind(5),
		"現在のレイヤー名を変更": _rename_current_layer,
		"オブジェクト名を変更": _rename, "オブジェクトの表示・非表示": _visibility,
		"オブジェクトのグループ化": board._group_bands.bind(false), "オブジェクトのグループ解除": board._group_bands.bind(true),
		PresetMenu.COMMAND: _presets,
		"オブジェクトにフィルタ効果を追加": _effects, "元に戻す": board.undo_edit, "やり直し": board.redo_edit,
		"次のフレームに移動": board._step_timeline_frame.bind(1), "前のフレームに移動": board._step_timeline_frame.bind(-1),
		"先頭のフレームに移動": _first_frame, "最後のフレームに移動": _last_frame,
		"次のマークに移動": board._jump_marker.bind(1), "前のマークに移動": board._jump_marker.bind(-1),
		"現在のフレームをマーク": board._mark_current_frame, "指定時間に移動": board._focus_seek,
		"ズームイン": _preview_step.bind(11), "ズームアウト": _preview_step.bind(9),
		"ズームイン(レイヤー)": _zoom.bind(1.5), "ズームアウト(レイヤー)": _zoom.bind(1.0 / 1.5),
		"音声波形の表示": _waveform, "プレビュー再生・停止": board._play_stop, "プレビュー再生・一時停止": board._toggle,
		# Ex は先読みの再生バッファを持たないので、ふつうの再生・停止と同じ動きにする。
		"再生バッファの最大まで取得して再生": board._play_stop,
		"キャッシュを破棄": _drop_cache,
		"シーン再生・停止": _scene_play.bind(true), "シーン再生・一時停止": _scene_play.bind(false),
		"再生バッファの最大まで取得してシーン再生": _scene_play.bind(true),
	}
	for key: String in MenuOrder.MENUS:
		actions[MenuOrder.MENUS[key]] = MenuOrder.open.bind(board, key)
	for slot in ["A", "B", "C", "D"]:
		actions["カスタムフレーム次移動" + slot] = _custom_jump.bind(slot, 1)
		actions["カスタムフレーム前移動" + slot] = _custom_jump.bind(slot, -1)
	for label: String in BandPoints.COMMANDS:
		actions[label] = BandPoints.activate.bind(board, label)
	for label: String in RangeCut.COMMANDS:
		actions[label] = RangeCut.apply.bind(board, label)
	for label: String in Alignment.COMMANDS:
		actions[label] = Alignment.apply.bind(board, label)
	for label: String in ObjectSelection.COMMANDS:
		actions[label] = ObjectSelection.apply.bind(board, ObjectSelection.COMMANDS[label])
	for label: String in MediaMenu.COMMANDS:
		actions[label] = MediaMenu.apply.bind(board, label)
	for label: String in AppMenu.commands():
		actions[label] = AppMenu.apply.bind(board, label)
	for label: String in FileMenu.labels():
		actions[label] = FileMenu.apply.bind(board, label)
	for label: String in ExportMenu.labels():
		actions[label] = ExportMenu.apply.bind(board, label)
	for label: String in ScenePackage.COMMANDS:
		actions[label] = ScenePackage.open.bind(board, label)
	actions[LayoutPresets.CREATE] = func(): LayoutPresets.ask_name(board, actions)
	for label: String in HEIGHT_STEP:
		actions[label] = _height.bind(HEIGHT_STEP[label])
	for label: String in SWITCHES:
		actions[label] = _switch_target.bind(SWITCHES[label])
	for label: String in PREVIEW_SIZES:
		actions[label] = board._set_preview_percent.bind(PREVIEW_SIZES[label])
	var menus: Array = JSON.parse_string(FileAccess.get_file_as_string(MENU))
	for data: Array in menus:
		var button := MenuButton.new()
		button.text = data[0]
		button.switch_on_hover = true
		button.custom_minimum_size = Vector2(WIDTHS.get(button.text, 0), 29)
		button.add_theme_font_override("font", preload("cutscene_ui_font.gd").regular())
		button.add_theme_font_size_override("font_size", 18)
		button.add_theme_color_override("font_color", Color.BLACK)
		button.add_theme_color_override("font_hover_color", Color.BLACK)
		button.add_theme_color_override("font_pressed_color", Color.BLACK)
		button.add_theme_color_override("font_hover_pressed_color", Color.BLACK)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var box := StyleBoxFlat.new()
			box.bg_color = Color.WHITE if state == "normal" else Color("cce8ff")
			box.set_content_margin_all(0)
			box.content_margin_left = 2
			box.content_margin_right = 2
			box.border_width_bottom = 1
			box.border_color = Color("f2f2f2")
			button.add_theme_stylebox_override(state, box)
		add_child(button)
		var menu := button.get_popup()
		if data[0] == "表示":
			button.name = &"StoryPanelView"
			board._panel_layout.install_view_menu(menu, board._status.meter)
		_fill(menu, data[2], data[0] == "表示")
		if data[0] == "その他":
			menu.add_separator()
			menu.add_check_item(AUX_BARS)
		preload("cutscene_popup_style.gd").apply(menu)
		if data[0] == "表示":
			preload("cutscene_popup_style.gd").space_view(menu)


# メニューの背面は右端まで白くつなぐ。
func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color.WHITE)
	draw_rect(Rect2(0, size.y - 1, size.x, 1), Color("f2f2f2"))


# 実機にある未接続項目も並べ、実行できないものは明示する。
func _fill(menu: PopupMenu, entries: Array, view := false) -> void:
	for entry: Array in entries:
		var label: String = entry[0]
		var command := int(entry[1])
		var children: Array = entry[2]
		if label.is_empty():
			if menu.item_count and not menu.is_item_separator(menu.item_count - 1):
				menu.add_separator()
		elif view and board._panel_layout.append_view_item(menu, label):
			continue
		elif not children.is_empty():
			var child := PopupMenu.new()
			_fill(child, children)
			# 表示＞レイアウト：保存した名前と削除を、開くたびに足す。
			if children.any(func(item: Array) -> bool: return item[0] == LayoutPresets.CREATE):
				child.name = &"StoryLayoutMenu"
				LayoutPresets.install(child, board, actions)
			menu.add_submenu_node_item(label, child)
		elif PREVIEW_SIZES.has(label):
			menu.add_radio_check_item(label, command)
		elif label in ["グリッド(XY軸)の表示", "回転アンカーの表示", "音声波形の表示", "グリッド(BPM)の表示", ANCHOR_LOCK] \
				or CAMERA_GUIDES.has(label) or SWITCHES.has(label):
			menu.add_check_item(label, command)
		else:
			menu.add_item(label, command)
			menu.set_item_disabled(menu.item_count - 1, not actions.has(label))
	menu.about_to_popup.connect(_refresh.bind(menu))
	menu.index_pressed.connect(_activate.bind(menu))


# 読み込んだ画像・骨組み・文字の配置などの覚えを捨てて、今の時刻を描き直す。
# 作品の外で画像を描き替えたときに、開き直さずに反映するための操作。作品と再生位置は変えない。
func _drop_cache() -> void:
	if board._playing:
		board.pause()
	board._canvas.present(board._resolved_preview())
	board._refresh_track_preview()
	# シーン再生の窓は別の描画面なので、同じシーンでも出し直させる。
	board._scene_player._document = {}
	board._scene_player.sync_frame()
	board._show_track_status("キャッシュを破棄しました。素材を読み込み直して描き直します。")


# シーン再生の窓で再生する。閉じていれば開く。stop が真なら再生中は止めて頭へ戻す（停止）、偽なら一時停止。
func _scene_play(stop: bool) -> void:
	var layout: Variant = board._panel_layout
	if layout._closed.has("player"):
		layout._set_open("player", true)
	var player: Control = board._scene_player
	if stop and player.is_separate():
		player._stop()
	elif stop and board._playing:
		board._stop_preview()
	else:
		player._play()


# 選択中のシーンの物（Alt＋ダブルクリックで中に入れる帯）。無ければ空。
func _referenced_scene() -> Dictionary:
	var track: Dictionary = board._current()
	if track.get("kind", "") != board.Cuts.COMPOSITION or not track.get("shot") is Dictionary or track.get("locked", false):
		return {}
	return track


# レイヤー編集の Alt＋ダブルクリックと同じく、シーンの物の中を開く。
func _enter_referenced_scene() -> void:
	var track := _referenced_scene()
	if not track.is_empty():
		board._navigation.enter(board, track)


# 選択と履歴の状態を、開く直前と実行前に確認する。
func _available(command: String) -> bool:
	if command == AUX_BARS or command == LOG_SETTINGS or AppMenu.commands().has(command) \
			or ScenePackage.COMMANDS.has(command):
		return true
	if FileMenu.labels().has(command):
		return FileMenu.available(board, command)
	if ExportMenu.labels().has(command):
		return ExportMenu.available(board, command)
	if board.shot.is_empty() or not actions.has(command):
		return false
	if command == REFERENCED_SCENE:
		return not _referenced_scene().is_empty()
	if command == NEXT_VISIT or command == PREVIOUS_VISIT:
		return board._navigation.can_step_visit(1 if command == NEXT_VISIT else -1)
	if command == "現在のシーンを削除":
		return not board._navigation.current_scene(board).is_empty()
	if command == ANCHOR_LOCK:
		return not _anchor_target().is_empty()
	if SWITCHES.has(command):
		return board._has_preview_anchor(board._command_track().get("kind", ""))
	if BandPoints.COMMANDS.has(command):
		return BandPoints.available(board, command)
	if command == RangeCut.EXTRACT:
		return RangeCut.available(board) and not board._command_band_ids(false).is_empty()
	if RangeCut.COMMANDS.has(command):
		return RangeCut.available(board)
	if Alignment.COMMANDS.has(command):
		return board._command_band_ids(false).size() > 1
	if ObjectSelection.COMMANDS.has(command):
		return ObjectSelection.available(board, ObjectSelection.COMMANDS[command])
	if MediaMenu.COMMANDS.has(command):
		return MediaMenu.available(board, command)
	if HEIGHT_STEP.has(command):
		return board._display == 0 and board._timeline._view_drag.can_step_height(board._timeline, HEIGHT_STEP[command])
	match command:
		SET_START, SET_END, JUMP_START, JUMP_END, CLEAR_RANGE:
			var selection: RefCounted = board._timeline.frame_range
			return board._display == 0 and not selection.extending and (command != CLEAR_RANGE or selection.anchor >= 0)
		LOCK_LAYER, DUPLICATE_LAYER:
			return board._layer_cursor > 0 or board._layer_lock_target() >= 0
		SHOW_LAYER, SHOW_OTHERS, INSERT_LAYER:
			return _current_layer() > 0
		DELETE_LAYER, "現在のレイヤー名を変更":
			return _current_layer() > 0 and not board._layer_is_locked(_current_layer())
		"元に戻す": return board.can_undo_edit()
		"やり直し": return board.can_redo_edit()
		"オブジェクトを貼り付け": return not board._band_clipboard.is_empty()
		"オブジェクトを左側に詰める", "オブジェクトを切り取りして詰める", "オブジェクトの長さを変更": return not board._command_band_ids(false).is_empty()
		"オブジェクトを分割": return not board._track_split.disabled
		"オブジェクトのグループ化":
			return board._command_band_ids(false).size() > 1
		"オブジェクトのグループ解除":
			var ids: Dictionary = board._command_band_ids(false)
			return board.shot.tracks.any(func(t: Dictionary): return ids.has(t.id) and not board.BandGroups.group_of(t).is_empty())
		"オブジェクトを切り取り", "オブジェクトをコピー", "オブジェクトを削除", "オブジェクトを複製":
			return not board._command_band_ids(false).is_empty()
		"オブジェクト名を変更", "オブジェクトの表示・非表示":
			return not board._command_track().is_empty()
		PresetMenu.COMMAND:
			return PresetMenu.available(board, board._command_band_ids(false))
		"オブジェクトにフィルタ効果を追加":
			return board.EffectMenu.can_open(board)
		"次のフレームに移動": return not board._frame_next.disabled
		"前のフレームに移動": return not board._frame_previous.disabled
		"次のマークに移動": return board._adjacent_marker(1) >= 0
		"前のマークに移動": return board._adjacent_marker(-1) >= 0
	return true


# 編集している場面に合わせて各操作を有効化する。
# AviUtl2 と同じく、キーを割り当てた操作は項目の右にそのキーを出す（設定で変えたキーも開くたびに反映）。
func _refresh(menu: PopupMenu) -> void:
	for i in menu.item_count:
		var command := menu.get_item_text(i)
		if menu.get_item_submenu(i).is_empty() and not menu.is_item_separator(i) and menu.name != &"StoryLayoutMenu":
			PopupStyle.shortcut_hint(menu, i, command)
		if actions.has(command):
			menu.set_item_disabled(i, not _available(command))
		if PREVIEW_SIZES.has(command):
			menu.set_item_checked(i, board._canvas.editor_percent == PREVIEW_SIZES[command])
		if SWITCHES.has(command):
			menu.set_item_checked(i, _available(command) and board._inspector.heading_active(SWITCHES[command], board._command_track()))
		if command == ANCHOR_LOCK:
			menu.set_item_checked(i, _available(command) and board._anchor_locks.has(_anchor_target().id))
		if command == AUX_BARS:
			menu.set_item_checked(i, board._transport_bar.visible)
		if command == "グリッド(BPM)の表示":
			menu.set_item_checked(i, board._timeline.show_tempo)
		if command == "グリッド(XY軸)の表示":
			menu.set_item_checked(i, board._preview_stage.grid.visible)
		if command == "回転アンカーの表示":
			menu.set_item_checked(i, board._object_guide.show_rotation)
		if CAMERA_GUIDES.has(command):
			menu.set_item_checked(i, camera_guide_shown(board, command))
		if command == "音声波形の表示":
			menu.set_item_checked(i, board._timeline.show_waveform)


# ショートカットキーの設定で操作に付けたキーを、メニューと同じ処理で行う。
# キーの処理が前からある操作（KEY_HANDLED）は扱わず false を返す（translate で既定のキーへ読み替えてそちらが動く）。
# どれかの操作に付いたキーなら、その時に押せなくても true を返し、ほかの処理へは回さない（AviUtl2 と同じく何もしない）。
# 1つのキーが2つ以上の操作に付いているときは、表で先の操作が優先（translate と同じ）。
func run_shortcut(event: InputEventKey) -> bool:
	if not event.pressed or event.echo:
		return false
	var owners := Shortcuts.commands_for(Shortcuts.event_text(event))
	if owners.is_empty() or Shortcuts.KEY_HANDLED.has(owners[0]):
		return false
	# L は AviUtl2 ではアンカーとレイヤーのロックが分け合う。レイヤー編集にいるときはレイヤー、ほかではアンカーだけを試す。
	if owners.has(LOCK_LAYER) and owners.has(ANCHOR_LOCK):
		owners.erase(ANCHOR_LOCK if board._timeline.has_focus() else LOCK_LAYER)
	# 帯・目印・キーの範囲・プレビューの物を動かしている途中は何もしない（テンキーのメディア操作と同じ扱い）。
	var line: Control = board._timeline
	if not line._band_id.is_empty() or line.dragging or line.marker_drag >= 0 or line._order_drag \
			or line._key_range_start >= 0.0 or not board._object_guide._drag.is_empty():
		return true
	for command: String in owners:
		if Shortcuts.KEY_HANDLED.has(command):
			continue
		if command == LEVEL_METER:
			board._panel_layout._toggle_view(board._panel_layout.LEVEL_METER)
			break
		if _available(command):
			actions[command].call()
			break
	return true


# 既存のコマンドを呼び、二重にショートカットを登録しない。
func _activate(index: int, menu: PopupMenu) -> void:
	var command := menu.get_item_text(index)
	if _available(command):
		actions[command].call()


func _rename() -> void:
	board._rename_object(board._command_track())


func _current_layer() -> int:
	if board._layer_cursor > 0:
		return board._layer_cursor
	return -1 if board._current().is_empty() else board.Layers.of(board.shot, board._current())


func _toggle_layer_lock() -> void:
	var index: int = board._layer_lock_target()
	board._layer_action(index, 3, _current_layer() if index < 0 else board.Layers.of(board.shot, board.shot.tracks[index]))


func _layer_preview(others: bool) -> void:
	board._toggle_layer_preview(_current_layer(), others)


func _layer_edit(action: int) -> void:
	board._layer_menu_action(action, _current_layer())


func _duplicate_layer() -> void:
	var layer := _current_layer()
	if layer < 1:
		var index: int = board._layer_lock_target()
		if index < 0:
			return
		layer = board.Layers.of(board.shot, board.shot.tracks[index])
	var result: Dictionary = board.BandClipboard.duplicate_layer(board.shot, layer)
	var problem: String = result.problem
	if problem.is_empty():
		problem = board.Composition.replacement_problem(result.shot, board._project, board._origin)
	if not problem.is_empty():
		board._show_track_status(problem)
		return
	var before: Dictionary = board._edit_view()
	var original: String = board._current().get("id", "")
	board.pause()
	board.shot.tracks = result.shot.tracks
	board._inherit_layer_preview(result.copied_ids)
	board._shift_empty_preview(layer + 1, 1, true)
	if result.shot.has("layer_locks"):
		board.shot.layer_locks = result.shot.layer_locks
	if result.shot.has("layer_names"):
		board.shot.layer_names = result.shot.layer_names
	if result.shot.has("layer_settings"):
		board.shot.layer_settings = result.shot.layer_settings
	if before.selected >= 0:
		board.selected = board.KeyTools.track_index(board.shot, original)
	board._update_kind_choice()
	board._rebuild()
	board._changed(DUPLICATE_LAYER, before, true)


func _rename_current_layer() -> void:
	board._rename_layer(_current_layer())


# 音声から選択を始めても、アンカーを持つ帯があればロックできる。
func _anchor_target() -> Dictionary:
	if board._ctrl_bands:
		var ids: Dictionary = board._command_band_ids(false)
		for track: Dictionary in board.shot.tracks:
			if ids.has(track.id) and board._has_preview_anchor(track.kind):
				return track
		return {}
	var current: Dictionary = board._current()
	return current if board._has_preview_anchor(current.get("kind", "")) else {}


func _switch_target(key: String) -> void:
	board._inspector.toggle_target(key, board._command_track())


# 設定欄のボタンは開いている帯、編集メニューはCtrl選択全体が対象。
func _lock_anchors() -> void:
	if not board._ctrl_bands:
		board._toggle_anchor_lock()
		return
	var ids: Dictionary = board._command_band_ids(false)
	board._object_guide.finish_gesture()
	for track: Dictionary in board.shot.tracks:
		if ids.has(track.id) and board._has_preview_anchor(track.kind):
			if not board._anchor_locks.erase(track.id):
				board._anchor_locks[track.id] = true
	board._inspector.sync_time()
	board._sync_object_guide(board._current())


func _visibility() -> void:
	if not board._ctrl_bands:
		board._set_track_preview_mute(not board._preview_mute.button_pressed)
		return
	var ids: Dictionary = board._command_band_ids(false)
	for track: Dictionary in board.shot.tracks:
		if ids.has(track.id):
			var hidden: Dictionary = board._preview_muted_ids if track.kind == "audio" else board._preview_hidden_ids
			if not hidden.erase(track.id):
				hidden[track.id] = true
	board._refresh_track_preview()


func _add_current(branch: String) -> void:
	BlankMenu.open_current.call_deferred(board, branch, maxi(1, _current_layer()))


func _presets() -> void:
	PresetMenu.open(board, board._command_band_ids(false), "")


func _effects() -> void:
	board.EffectMenu.open(board, get_window())


# 既定のHomeと同じく一時停止してから先頭へ移動し、再生開始位置も残さない。
func _first_frame() -> void:
	board.pause()
	board.seek_display(0.0)


func _last_frame() -> void:
	board.pause()
	board.seek_display(maxf(0.0, (ceili(board.shot.duration * board.MARKER_FPS - 0.00001) - 1) / float(board.MARKER_FPS)))


func _toggle_aux_bars() -> void:
	board._show_aux_bars(not board._transport_bar.visible)


# 実機では毎回整数に丸め、固定倍率の候補の間でも止められる。
func _preview_step(tenths: int) -> void:
	var canvas: Variant = board._canvas
	var percent: int = canvas.editor_percent
	if percent == 0:
		var visible_scale: float = canvas.get_viewport().get_stretch_transform().x.length()
		percent = floori(canvas._stage_view().x.x * visible_scale * 100.0 + 0.00001)
	board._set_preview_percent(clampi(roundi(percent * tenths / 10.0), 10, 4000))


func _height(step: int) -> void:
	board._timeline._view_drag.step_height(board._timeline, step)


func _custom_jump(slot: String, direction: int) -> void:
	var line: Control = board._timeline
	line.frame_range.jump_custom(line, slot, direction)


func _range_command(command: String) -> void:
	var line: Control = board._timeline
	match command:
		SET_START, SET_END:
			line.frame_range.set_endpoint(line, command == SET_START)
		JUMP_START, JUMP_END:
			line.frame_range.jump(line, command == JUMP_START)
		CLEAR_RANGE:
			line.frame_range.clear()
			line.queue_redraw()


func _zoom(factor: float) -> void:
	var line: Variant = board._timeline
	if line._scale_level >= 0:
		line.set_scale_level(line.scale_level() + (1 if factor > 1 else -1))
		return
	var ratio := clampf((board.time - line._view_start) / line._visible_duration(), 0, 1)
	line._zoom = clampf(line._zoom * factor, 1.0, 32.0)
	line._view_start = board.time - ratio * line._visible_duration()
	line.clamp_view()
	line.queue_redraw()


func _toggle_tempo() -> void:
	BlankMenu._toggle(board._timeline, "show_tempo")


func _tempo_settings() -> void:
	board._timeline.tempo.settings(board)


func _waveform() -> void:
	board._timeline.show_waveform = not board._timeline.show_waveform
	board._timeline.queue_redraw()


func _curve_settings() -> void:
	board._curve_panel.curve_presets.open_settings()


# カメラ制御の格子などの表示を切り替える。
func _toggle_camera_guide(which: String) -> void:
	board._preview_stage.camera_guides.setup(board)
	board._preview_stage.camera_guides.toggle(which)


# 表示＞の項目のチェック（出しているか）。
static func camera_guide_shown(editor: Control, label: String) -> bool:
	var guides: Control = editor._preview_stage.camera_guides
	match String(CAMERA_GUIDES.get(label, "")):
		"grid":
			return guides.show_grid
		"view":
			return guides.show_view
		"clipping":
			return guides.show_clipping
	return false
