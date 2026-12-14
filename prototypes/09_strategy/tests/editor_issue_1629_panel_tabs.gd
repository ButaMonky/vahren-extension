# 編集パネルのタブ作成、切り替え、解除を二つの解像度で描画して調べる。
# 配置を変えても字幕の選択、台本、取り消し履歴を維持する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")

const ADD_GROUP := "ウィンドウのグループに追加"

var _passed := 0
var _failed := 0
var _preview: Control
var _timeline: Control
var _inspector: Control


# ルートの準備後に実際の編集画面を開く。
func _initialize() -> void:
	_run.call_deferred()


# 一つの字幕を追加して、空の履歴では検出できない初期化も調べる。
func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	for resolution: Vector2i in [Vector2i(1920, 1080), Vector2i(1366, 768)]:
		root.size = resolution
		await _settle()
		print("タブ確認 %s" % resolution)
		_check(root.size == resolution, "指定した解像度で表示する")
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board.add_short_text()
		await _settle()
		await _exercise(board)
		await _tab_tooltips(board)
		board.free()
		await process_frame
	print("ウィンドウのタブ化　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 容器の組み替え後に子の位置と画面描画が揃うまで待つ。
func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


# 配置メニューから作成したグループに同じエリアのパネルだけを追加する。
func _exercise(board: Board) -> void:
	_preview = board.find_child("StoryPanelPreview", true, false) as Control
	_timeline = board.find_child("StoryPanelTimeline", true, false) as Control
	_inspector = board.find_child("StoryPanelInspector", true, false) as Control
	if not _check(_preview != null and _timeline != null and _inspector != null, "三つのパネルがある"):
		return
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history()
	_check(board.selected == 0 and original.tracks.size() == 1 and history.position == 1,
		"追加した字幕一つが選択され、履歴に残る")
	var placement := _open(board, "preview")
	_choose(placement, "ウィンドウのグループを作成")
	await _settle()
	_check(_tab(board, "preview") != null and _shown(_preview), "下見一枚でもタブが出る")
	placement = _open(board, "inspector")
	if placement:
		var index := _index(placement, ADD_GROUP)
		var unavailable := index < 0 or placement.is_item_disabled(index)
		if not unavailable:
			var choices := placement.get_item_submenu_node(index)
			unavailable = choices == null or choices.item_count == 0
		_check(unavailable, "右側エリアから上側のグループには追加できない")
		placement.get_parent().hide()
	await _settle()
	board._panel_layout.move_panel("inspector", 2)
	await _settle()
	await _join(board, "inspector", true)
	_check(_shown(_inspector) and not _preview.is_visible_in_tree() and _shown(_timeline),
		"追加した設定が選択され、下見だけが隠れる")
	var capture := OS.get_environment("VAHREN_BAND_CAPTURE")
	if not capture.is_empty() and root.size == Vector2i(1920, 1080):
		_check(root.get_texture().get_image().save_png(capture) == OK, "設定を選んだ二枚のタブを保存する")
	await _click(board, "preview", MOUSE_BUTTON_RIGHT)
	var inactive := board.find_child("StoryWindowPlacement", true, false) as PopupMenu
	_check(inactive != null and inactive.visible and _shown(_inspector) and not _preview.is_visible_in_tree(),
		"非選択のタブを右クリックしても表示内容を切り替えない")
	if inactive:
		inactive.hide()
	await _settle()
	await _click(board, "preview", MOUSE_BUTTON_LEFT)
	_check(_shown(_preview) and not _inspector.is_visible_in_tree(), "左クリックで下見に切り替わる")
	await _click(board, "inspector", MOUSE_BUTTON_LEFT)
	_check(_shown(_inspector) and not _preview.is_visible_in_tree(), "左クリックで設定に戻る")
	await _click(board, "inspector", MOUSE_BUTTON_RIGHT)
	placement = board.find_child("StoryWindowPlacement", true, false) as PopupMenu
	if not _check(placement != null and placement.visible and board.find_child("StoryPanelMenu", true, false) == null,
			"タブ右クリックで配置を直接開く"):
		return
	_choose(placement, "ウィンドウのグループから外す")
	await _settle()
	_check(_shown(_preview) and _shown(_inspector) and _preview.get_global_rect().end.x <= _inspector.get_global_rect().position.x
		and _tab(board, "preview") != null and _tab(board, "inspector") == null,
		"設定が下見の右に戻り、下見の単独タブは残る")
	_check(board.selected == 0 and board.shot == original and board.get_edit_history() == history,
		"タブの切替と解除で字幕の選択、台本、履歴が変わらない")
	await _join(board, "inspector", true)
	board._panel_layout.move_panel("timeline", 2)
	await _settle()
	await _join(board, "timeline", false)
	_check(_shown(_timeline) and not _preview.is_visible_in_tree() and not _inspector.is_visible_in_tree()
		and _tab(board, "timeline") != null, "三枚をまとめると最後に追加した時間軸だけが見える")
	board._panel_layout.move_panel("timeline", 3)
	await _settle()
	_check(_shown(_timeline) and _tab(board, "timeline") == null and _tab(board, "preview") != null
		and _tab(board, "inspector") != null and (_shown(_preview) != _shown(_inspector)),
		"時間軸を下側に移しても二枚のタブが残り、一枚が見える")
	_check(board.selected == 0 and board.shot == original and board.get_edit_history() == history,
		"三枚の再配置でも字幕の選択、台本、履歴が変わらない")
	await _reverse_order(board)
	_check(board.undo_edit() and board.shot.tracks.is_empty(), "一度の取り消しで字幕が消える")
	_check(board.redo_edit() and board.shot == original, "一度のやり直しで台本を復元できる")


# 非表示や画面外のパネルを表示済みとみなさない。
func _shown(panel: Control) -> bool:
	return panel.is_visible_in_tree() and panel.get_global_rect().has_area() \
		and root.get_visible_rect().grow(1.0).encloses(panel.get_global_rect())


# 配置の組み替えごとに表示中のタブを探し直す。
func _tab(board: Board, id: String) -> Button:
	var tab := board.find_child("StoryTab_" + id, true, false) as Button
	return tab if tab and _shown(tab) else null


# ラベルで項目を特定し、追加順や内部番号に依存しないようにする。
func _index(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	return -1


# パネル用の親メニューに実際に接続された配置メニューを返す。
func _open(board: Board, id: String) -> PopupMenu:
	board._panel_layout.open_menu(id)
	var menu := board.find_child("StoryPanelMenu", true, false) as PopupMenu
	if not _check(menu != null and menu.visible, id + " のメニューを開く"):
		return null
	var index := _index(menu, "ウィンドウ配置")
	var placement := menu.get_item_submenu_node(index) if index >= 0 else null
	if not _check(placement != null and placement.name == &"StoryWindowPlacement", "配置の子メニューがある"):
		menu.hide()
		return null
	return placement


# 通常の子メニューとタブから直通したメニューの両方を扱う。
func _choose(placement: PopupMenu, label: String) -> void:
	if not placement:
		return
	var index := _index(placement, label)
	if _check(index >= 0 and not placement.is_item_disabled(index), label + " を選べる"):
		placement.id_pressed.emit(placement.get_item_id(index))
	if placement.get_parent() is PopupMenu:
		placement.get_parent().hide()
	else:
		placement.hide()


# 同じエリアの唯一の候補を選び、再配置を待つ。
func _join(board: Board, id: String, single: bool) -> void:
	var placement := _open(board, id)
	if not placement:
		return
	var index := _index(placement, ADD_GROUP)
	if _check(index >= 0 and not placement.is_item_disabled(index), "グループに追加できる"):
		var choices := placement.get_item_submenu_node(index)
		if _check(choices != null and choices.item_count == 1 and not choices.is_item_disabled(0),
				"同じエリアのグループ一つだけを選べる"):
			if single:
				_check(choices.get_item_text(0) == "[プレビュー編集]", "下見のグループ名を表示する")
			choices.id_pressed.emit(choices.get_item_id(0))
	placement.get_parent().hide()
	await _settle()


# 画面上のタブ中央へマウスを移し、実際の入力経路で押して離す。
func _click(board: Board, id: String, button: MouseButton) -> void:
	var tab := _tab(board, id)
	if not _check(tab != null, id + " のタブが見える"):
		return
	var point := tab.get_global_transform_with_canvas() * (tab.size * 0.5)
	var hover := InputEventMouseMotion.new()
	hover.position = point
	hover.global_position = point
	root.push_input(hover, true)
	_button(point, button, true)
	_button(point, button, false)
	await _settle()


# 個々の部品に直接渡さず画面全体にボタン入力を送る。
func _button(point: Vector2, button: MouseButton, pressed: bool) -> void:
	var event := InputEventMouseButton.new()
	event.button_index = button
	event.position = point
	event.global_position = point
	event.pressed = pressed
	root.push_input(event, true)


# 失敗した条件を示し、残りの検査も続ける。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		printerr("失敗　" + label)
	return ok

# 離れた枠から最後の枠へ追加しても、間にある設定の位置を奪わない。
func _reverse_order(board: Board) -> void:
	for id: String in ["preview", "inspector"]:
		_choose(_open(board, id), "ウィンドウのグループから外す")
		await _settle()
	board._panel_layout.move_panel("timeline", 2)
	await _settle()
	_choose(_open(board, "timeline"), "ウィンドウのグループを作成")
	await _settle()
	await _join(board, "preview", false)
	_check(_shown(_inspector) and _shown(_preview) and _inspector.get_global_rect().end.x <= _preview.get_global_rect().position.x,
		"先頭から末尾へ追加したタブは末尾の枠に入る")
	board._panel_layout.reorder_panel("preview", 0)
	await _settle()
	_choose(_open(board, "preview"), "ウィンドウのグループから外す")
	await _settle()
	_check(_shown(_preview) and _shown(_timeline) and _shown(_inspector)
		and _preview.get_global_rect().end.x <= _timeline.get_global_rect().position.x
		and _timeline.get_global_rect().end.x <= _inspector.get_global_rect().position.x,
		"グループを先頭に移し解除したときは元の下見、時間軸の順に並ぶ")
	await _restore_after_roundtrip(board)


# 「ウィンドウの移動」の接続を使い、タブを選択しないまま単独の設定枠を動かす。
func _move_inspector(board: Board, label: String) -> void:
	var placement := _open(board, "inspector")
	if not placement:
		return
	var item := _index(placement, "ウィンドウの移動")
	var order := placement.get_item_submenu_node(item) if item >= 0 else null
	var action := _index(order, label) if order else -1
	if _check(action >= 0 and not order.is_item_disabled(action), "設定だけを" + label):
		order.id_pressed.emit(order.get_item_id(action))
	placement.get_parent().hide()
	await _settle()


# 下見と時間軸をまとめ、間の設定だけを往復しても下見が先頭に戻ることを確認する。
func _restore_after_roundtrip(board: Board) -> void:
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history()
	_choose(_open(board, "timeline"), "ウィンドウのグループから外す")
	await _settle()
	await _move_inspector(board, "上に移動")
	_check(_preview.get_global_rect().end.x <= _inspector.get_global_rect().position.x
		and _inspector.get_global_rect().end.x <= _timeline.get_global_rect().position.x,
		"往復前は下見、設定、時間軸の順に並ぶ")
	_choose(_open(board, "timeline"), "ウィンドウのグループを作成")
	await _settle()
	await _join(board, "preview", false)
	await _move_inspector(board, "下に移動")
	_check(_shown(_preview) and _shown(_inspector) and not _timeline.is_visible_in_tree()
		and _preview.get_global_rect().end.x <= _inspector.get_global_rect().position.x,
		"単独の設定をタブの後へ移す")
	await _move_inspector(board, "上に移動")
	_check(_shown(_preview) and _shown(_inspector) and not _timeline.is_visible_in_tree()
		and _inspector.get_global_rect().end.x <= _preview.get_global_rect().position.x,
		"設定だけを戻しても下見のタブが選択されたまま")
	await _click(board, "preview", MOUSE_BUTTON_RIGHT)
	_choose(board.find_child("StoryWindowPlacement", true, false) as PopupMenu, "ウィンドウのグループから外す")
	await _settle()
	_check(_shown(_preview) and _shown(_inspector) and _shown(_timeline)
		and _preview.get_global_rect().end.x <= _inspector.get_global_rect().position.x
		and _inspector.get_global_rect().end.x <= _timeline.get_global_rect().position.x,
		"設定の往復後に外した下見が元の先頭に戻る")
	_check(_tab(board, "preview") == null and _tab(board, "timeline") != null,
		"往復後も時間軸の単独タブを残す")
	_check(board.selected == 0 and board.shot == original and board.get_edit_history() == history,
		"設定の往復と解除で字幕の選択、台本、履歴が変わらない")
	await _move_past_adjacent_tabs(board)


# 単独の設定が隣り合う二枚をまたぐ時に、二枚の復帰順を逆にしない。
func _move_past_adjacent_tabs(board: Board) -> void:
	_choose(_open(board, "timeline"), "ウィンドウのグループから外す")
	await _settle()
	board._panel_layout.reorder_panel("inspector", 2)
	await _settle()
	_check(_preview.get_global_rect().end.x <= _timeline.get_global_rect().position.x
		and _timeline.get_global_rect().end.x <= _inspector.get_global_rect().position.x,
		"下見と時間軸を隣り合わせに置く")
	_choose(_open(board, "preview"), "ウィンドウのグループを作成")
	await _settle()
	await _join(board, "timeline", true)
	await _move_inspector(board, "上に移動")
	_choose(_open(board, "timeline"), "ウィンドウのグループから外す")
	await _settle()
	_check(_shown(_preview) and _shown(_inspector) and _shown(_timeline)
		and _inspector.get_global_rect().end.x <= _preview.get_global_rect().position.x
		and _preview.get_global_rect().end.x <= _timeline.get_global_rect().position.x,
		"設定を先頭に移した後も、下見、時間軸の順で外せる")


# 実際の2種類のタブで、名前が読める幅と省略する幅の案内を比べる。
func _tab_tooltips(board: Board) -> void:
	var layout := board._panel_layout
	var original := board.shot.duplicate(true)
	var history := board.get_edit_history()
	layout.move_panel("inspector", 2)
	layout._join("preview", {})
	layout._join("inspector", layout._group_of("preview"))
	await _settle()
	var left := _tab(board, "preview")
	var right := _tab(board, "inspector")
	if _check(left != null and right != null and not left.button_pressed and right.button_pressed,
			"未選択と選択済みの通常タブを使う"):
		_tab_tooltip_widths(left, "プレビュー編集", false)
		_tab_tooltip_widths(right, "オブジェクト設定", false)
	var path := "user://タブ案内試験/素材/背景"
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path))
	layout._set_open("media1", true)
	layout._panels.media1.navigate(path)
	layout._join("media1", {})
	await _settle()
	var media := _tab(board, "media1")
	if _check(media != null and media.text == "背景", "フォルダー名が表示される素材タブ"):
		_tab_tooltip_widths(media, path, true)
	_check(board.shot == original and board.get_edit_history() == history, "タブ幅と案内で作品と履歴を変えない")


# 同じ実タブの幅を短くしてすぐ戻す。タブの親やテーマは交換しない。
func _tab_tooltip_widths(tab: Button, caption: String, media: bool) -> void:
	var original := tab.size
	var name_text := tab.text
	var access_name := tab.accessibility_name
	var font := tab.get_theme_font("font")
	var font_size := tab.get_theme_font_size("font_size")
	var text_width := font.get_string_size(tab.atr(name_text), HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	var inner_padding := tab.get_minimum_size().x
	var label := "%s %s" % [tab.name, root.size]
	_check(text_width > 0.0 and original.x - inner_padding > text_width and tab.clip_text,
		"全文を表示できる初期幅 " + label)
	_check(tab.get_tooltip(tab.size * 0.5) == (caption if media else ""), "広いタブの案内 " + label)
	tab.size.x = inner_padding + floorf(text_width * 0.5)
	_check(tab.size.x > inner_padding and tab.size.x - inner_padding < text_width, "文字が省略される幅 " + label)
	_check(tab.get_tooltip(tab.size * 0.5) == caption, "狭いタブの案内 " + label)
	tab.size = original
	_check(tab.get_tooltip(tab.size * 0.5) == (caption if media else ""), "再び広いタブの案内 " + label)
	_check(tab.text == name_text and tab.tooltip_text == caption and tab.accessibility_name == access_name,
		"タブ名と元の案内・読み上げの属性を維持 " + label)
