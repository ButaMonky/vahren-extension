# TASK-055。メニューを選び、地図・ファイル・窓に起きた変化を確認する。
extends SceneTree

# 戦闘だけは別プロセスを起動する直前で受け取る。旧ボタンと同じ呼び先か比べる。
class BattleProbe extends "res://scripts/editor/editor_main.gd":
	var battles := 0
	func _test_battle() -> void:
		battles += 1

var ed: BattleProbe
var temp_dir: String
var ok := 0
var ng := 0

func check(label: String, good: bool) -> void:
	if good: ok += 1
	else: ng += 1
	print("OK " if good else "NG ", label)

func settle() -> void:
	for _frame in 3: await process_frame

# 保存ダイアログの実シグナルを使い、OS のファイル選択窓だけ埋め込みにする。
func intercept_dialog(node: Node) -> void:
	if node is FileDialog: node.use_native_dialog = false

func start_editor() -> void:
	ed = BattleProbe.new()
	ed.files.recent_path = temp_dir.path_join("recent.json")
	ed.files.backup_dir = temp_dir.path_join("backups")
	ed._height_ui.settings.storage_path = temp_dir.path_join("settings.json")
	ed._height_ui._paint.step_limit = 0.0  # 一筆の量の制限（#809）を外し、描画の高さちょうどで比べる
	root.add_child(ed)
	ed.set_mode("height")
	await settle()

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	root.warp_mouse(Vector2(940, 480))
	temp_dir = OS.get_temp_dir().path_join("vahren-055-%s" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	await test_files(false)
	await test_edit(false)
	await test_view(false)
	await test_windows()
	await test_files(true)
	await test_edit(true)
	await test_view(true)
	await test_layout_and_settings()
	ed.queue_free()
	await settle()
	for file in DirAccess.get_files_at(temp_dir):
		DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("高さメニュー統合の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)

# 表示された帯のラベルから順に選ぶ。番号は実装から借りず、サブメニューも自分でたどる。
func get_popup(category: String) -> PopupMenu:
	for button: MenuButton in ed._height_ui.menu_bar.find_children("*", "MenuButton", false, false):
		if button.text == category and button.is_visible_in_tree():
			button.show_popup()
			return button.get_popup()
	check("メニューを開く：" + category, false)
	return null

func index_of(popup: PopupMenu, caption: String) -> int:
	if popup:
		for i in popup.item_count:
			if popup.get_item_text(i) == caption: return i
	check("メニューに「%s」がある" % caption, false)
	return -1

func submenu(category: String, caption: String) -> PopupMenu:
	var popup := get_popup(category)
	var i := index_of(popup, caption)
	if i < 0: return null
	var sub := popup.get_item_submenu_node(i)
	check(category + " → " + caption + "の一覧", sub != null)
	popup.hide()
	return sub

func press_item(popup: PopupMenu, index: int) -> void:
	if not popup.visible: popup.popup()
	await settle()
	popup.set_focused_item(index)
	for down in [true, false]:
		var press := InputEventKey.new()
		press.keycode = KEY_ENTER
		press.physical_keycode = KEY_ENTER
		press.pressed = down
		root.push_input(press, true)
	popup.hide()
	await settle()

func choose(category: String, caption: String) -> void:
	var popup := get_popup(category)
	var i := index_of(popup, caption)
	if i < 0:
		if popup: popup.hide()
		return
	await press_item(popup, i)
	popup.hide()
	await settle()

# キー試験はメニューを一切経ず、通常の画面に押して離す。
func key(code: Key, ctrl := false, shift := false) -> void:
	root.gui_release_focus()
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.pressed = down
		event.ctrl_pressed = ctrl
		event.shift_pressed = shift
		root.push_input(event, true)
	await settle()

func run_command(keyboard: bool, category: String, caption: String, code: Key, ctrl := false, shift := false) -> void:
	if keyboard: await key(code, ctrl, shift)
	else: await choose(category, caption)

func dialog(title: String) -> AcceptDialog:
	for win: AcceptDialog in ed.find_children("*", "AcceptDialog", true, false):
		if not win.is_queued_for_deletion() and win.title == title and win.visible:
			check("画面に窓が開く：" + title, true)
			return win
	check("画面に窓が開く：" + title, false)
	return null

func close_dialog(win: AcceptDialog) -> void:
	if win:
		win.hide()
		win.canceled.emit()
	await settle()

# 新規、保存、閉じる、通常の開く、最近の一覧を実際の一時ファイルで区別する。
func test_files(kb: bool) -> void:
	var route := "キー" if kb else "メニュー"
	var count := ed.docs.size()
	await run_command(kb, "ファイル", "新規作成", KEY_N, true)
	var fresh := dialog("新しい地図")
	if not fresh: return
	var sizes := fresh.find_children("*", "SpinBox", true, false)
	sizes[0].value = 13
	sizes[1].value = 11
	fresh.confirmed.emit()
	await settle()
	check(route + "の新規で13×11のタブが増える", ed.docs.size() == count + 1 and ed.map.width == 13 and ed.map.height == 11)
	await run_command(kb, "ファイル", "名前を付けて保存", KEY_S, true, true)
	var save_as := dialog("地図を保存") as FileDialog
	if not save_as: return
	var file := temp_dir.path_join(route + ".work.json")
	save_as.file_selected.emit(file)
	await settle()
	check(route + "の名前を付けて保存で新しいファイルを作る", FileAccess.file_exists(file) and ed.current_path == file)
	var initial := FileAccess.get_file_as_string(file)
	ed.map.name = "保存を確かめる" + route
	await run_command(kb, "ファイル", "保存", KEY_S, true)
	var saved := FileAccess.get_file_as_string(file)
	check(route + "の保存で同じファイルに新しい地図名が入る", saved != initial and saved.contains(ed.map.name))
	await run_command(kb, "ファイル", "閉じる", KEY_W, true)
	check(route + "の閉じるはこのタブだけ取り除く", ed.docs.size() == count and ed.current_path != file)
	await run_command(kb, "ファイル", "開く", KEY_O, true)
	var open := dialog("地図を開く") as FileDialog
	if not open: return
	open.file_selected.emit(file)
	await settle()
	check(route + "の開くで保存した名前と寸法が戻る", ed.current_path == file and ed.map.name == "保存を確かめる" + route and ed.map.width == 13)
	await run_command(kb, "ファイル", "閉じる", KEY_W, true)
	var recent_paths: Array[String] = []
	for n in 9:
		var path := temp_dir.path_join("recent_%d.work.json" % n)
		var write := FileAccess.open(path, FileAccess.WRITE)
		write.store_string(saved)
		write.close()
		ed.files.remember(path)
		recent_paths.push_front(path)
	# どの履歴を選んでも先頭に移るので、9→1 は開く前の並びを毎回写す。
	for n in range(8, -1, -1):
		var expected := recent_paths[n]
		if kb:
			await key(KEY_1 + n, true)
		else:
			var recent := submenu("ファイル", "最近開いたファイル")
			if not recent: return
			if recent.item_count <= n:
				check("最近の地図が9件ある", false)
				return
			await press_item(recent, n)
			await settle()
		check(route + "の最近の地図%dは該当パスを開く" % (n + 1), ed.current_path == expected)
		recent_paths.erase(expected)
		recent_paths.push_front(expected)
	await run_command(kb, "ファイル", "すべて閉じる", KEY_W, true, true)
	check(route + "のすべて閉じるで保存済みのタブがすべて閉じる", ed.docs.is_empty() and ed.map == null and ed.current_path.is_empty())

# 一件の編集を戻して進める。コピー・切り取りは中身、貼り付けは地図上の高さで判定する。
func test_edit(kb: bool) -> void:
	ed.new_tab(64,48)
	await settle()
	var route := "キー" if kb else "メニュー"
	var p := Vector2i(2, 2)
	var initial := ed.map.h_at(p)
	ed.begin_edit()
	ed.set_cell(p, "", 42, -1)
	ed.end_edit("高さの編集")
	await run_command(kb, "編集", "元に戻す", KEY_Z, true)
	check(route + "の元に戻すで元の高さに戻る", ed.map.h_at(p) == initial)
	await run_command(kb, "編集", "やり直し", KEY_Y, true)
	check(route + "のやり直しで高さ42に戻る", ed.map.h_at(p) == 42)
	var selection = ed.selection_tool()
	selection.rect = Rect2i(p, Vector2i.ONE)
	await run_command(kb, "編集", "コピー", KEY_C, true)
	check(route + "のコピーは選んだ高さを保持する", ed.layer_ops.clip.size == Vector2i.ONE and ed.layer_ops.clip.heights[0] == 42)
	selection.flat_height = 7
	await run_command(kb, "編集", "切り取り", KEY_X, true)
	check(route + "の切り取りは元を埋め、コピー元の高さを保持する", ed.map.h_at(p) == 0 and ed.layer_ops.clip.heights[0] == 42)
	await run_command(kb, "編集", "貼り付け", KEY_V, true)
	check(route + "の貼り付けで移動に切り替わる", ed._height_ui.selected_id=="move")
	var pasted: Dictionary = ed.layer_stack.layers.back()
	check(route + "の貼り付け先の高さが42", pasted.name=="貼り付け" and ed.map.h_at(pasted.offset)==42)
	ed.dirty = false
	ed.docs[ed.doc_i].sync_title(ed)


# 地図を画面に合わせた後、四隅の投影が編集領域の内側に収まるか調べる。
func framed(center_only: bool) -> bool:
	var space := ed._map_space.get_global_rect()
	# 地図の足元と実在する地面の投影を囲む。最高点が地図の四隅にあるとは限らない。
	var canvas := ed.get_canvas_transform()
	var corners := Rect2(canvas * ed.to_screen(0,0,0),Vector2.ZERO)
	for x in [0, ed.map.width]:
		for y in [0, ed.map.height]:
			corners = corners.expand(canvas * ed.to_screen(x,y,0))
	if ed.view_mode == "iso":
		for y in ed.map.height:
			for x in ed.map.width:
				var height: int = ed.map.h_at(Vector2i(x,y))
				corners = corners.expand(canvas * ed.to_screen(x,y,height))
	if center_only: return corners.get_center().distance_to(space.get_center()) < 2
	return space.grow(2).encloses(corners) and corners.get_center().distance_to(space.get_center()) < 2

func test_view(kb: bool) -> void:
	var route := "キー" if kb else "メニュー"
	if not kb:
		var was := ed.view.show_grid as bool
		await choose("表示", "マス目")
		check("マス目の表示を反転", ed.view.show_grid != was)
		for spec in [["白黒","gray"], ["段彩","bands"], ["陰影","shade"], ["傾き","slope"], ["地形の色","terrain"]]:
			await choose("表示", spec[0])
			check("真上の表示を選ぶ：" + spec[0], ed.view_mode == "top" and ed.height_display_mode == spec[1])
		var i := 0
		for title in ["高さの色分け", "通れない所", "崖", "守った所", "等高線"]:
			var before: int = ed.display.flags
			await choose("表示", title)
			check("ほかの重ね表示を保ち「%s」だけ切り替える" % title, ed.display.flags == (before ^ (1 << i)))
			i += 1
		for step in [2, 4, 6, 10, 20]:
			var sub := submenu("表示", "等高線の間隔")
			if sub:
				var row := index_of(sub, "高さ %d ごと" % step)
				if row >= 0: await press_item(sub, row)
			check("等高線の間隔を%dに変更" % step, ed.display.contour_step == step)
	var view := ed.view_mode
	await run_command(kb, "表示", "真上/斜め", KEY_F2)
	check(route + "で真上と斜めが切り替わる", ed.view_mode != view)
	ed.zoom_i = 1
	ed._apply_zoom()
	var before_zoom := ed.camera.zoom.x
	await run_command(kb, "表示", "拡大", KEY_PLUS)
	check(route + "の拡大で倍率が上がる", ed.camera.zoom.x > before_zoom)
	await run_command(kb, "表示", "縮小", KEY_MINUS)
	check(route + "の縮小で元の倍率になる", is_equal_approx(before_zoom, ed.camera.zoom.x))
	await run_command(kb, "表示", "1:1", KEY_1)
	check(route + "の1:1で等倍になり、高さモードのまま", ed.camera.zoom == Vector2.ONE and ed.mode == "height")
	ed.camera.position += Vector2(7000, 5000)
	await run_command(kb, "表示", "中央に", KEY_J, false, true)
	check(route + "の中央に、は倍率を保ち地図を中央に置く", framed(true) and ed.camera.zoom == Vector2.ONE)
	ed.camera.zoom = Vector2(12, 12)
	await run_command(kb, "表示", "画面に合わせる", KEY_J, true, true)
	check(route + "の画面に合わせる、で地図全体が編集領域に収まる", framed(false) and ed.camera.zoom.x < 12)
	await run_command(kb, "ヘルプ", "キー操作の一覧", KEY_F1)
	await close_dialog(dialog("操作の一覧"))
	var previous_panels:=[ed._height_ui.grid.is_visible_in_tree(), ed._inspector.is_visible_in_tree(), ed._height_ui.panels.rail("right").is_visible_in_tree()]
	await run_command(kb, "ウィンドウ", "左右のパネルを隠す", KEY_TAB)
	check(route + "で左右両方を隠す", not ed._height_ui.grid.is_visible_in_tree() and not ed._inspector.is_visible_in_tree() and not ed._height_ui.panels.rail("right").is_visible_in_tree())
	await run_command(kb, "ウィンドウ", "左右のパネルを隠す", KEY_TAB)
	check(route + "で左右両方が戻る", [ed._height_ui.grid.is_visible_in_tree(), ed._inspector.is_visible_in_tree(), ed._height_ui.panels.rail("right").is_visible_in_tree()] == previous_panels)

func buttons(parent: Node, caption: String) -> Array[Button]:
	var found: Array[Button] = []
	for b: Button in parent.find_children("*", "Button", true, false):
		if b.text == caption and b.is_visible_in_tree(): found.append(b)
	return found

# 各窓の内容、従来の上の帯、試験戦闘の呼び先も確認する。
func test_windows() -> void:
	await choose("編集", "履歴")
	check("履歴を選ぶと操作一覧を開く",ed._height_ui.dock_tabs.current_tab==3 and ed._height_ui.history_panel.list.item_count>0)
	await choose("編集", "キー操作の一覧")
	await close_dialog(dialog("操作の一覧"))
	await choose("ヘルプ", "使い方ガイド")
	var guide := dialog("使い方ガイド")
	if guide:
		var docs := guide.find_children("*", "TextEdit", true, false)
		var source := FileAccess.get_file_as_string(ProjectSettings.globalize_path("res://").path_join("../../docs/editor-guide.md").simplify_path())
		check("開いたガイドに実際の説明が入る", docs.size() == 1 and not source.is_empty() and docs[0].text.strip_edges() == source.replace("\r\n", "\n").strip_edges())
	await close_dialog(guide)
	await choose("地図", "キャンバスサイズの変更")
	await close_dialog(dialog("地図の大きさ"))
	for pair in [["地図", "地図の設定", "この地図"], ["ウィンドウ", "地形の種類", "地形の種類"], ["ウィンドウ", "効果", "効果"], ["地図", "地図の検査", "この地図"]]:
		await choose(pair[0], pair[1])
		var data := dialog("データ")
		if not data: continue
		var tabs := data.get_node("Tabs") as TabContainer
		check(pair[1] + "は該当のデータタブを表示", tabs.get_tab_title(tabs.current_tab) == pair[2])
		if pair[1] == "地図の設定":
			check("高さでは地図の設定に二つ目の寸法変更ボタンが無い", buttons(tabs.get_current_tab_control(), "大きさを変える").is_empty())
		if pair[1] == "地図の検査":
			var warnings := 0
			for b: Button in tabs.get_current_tab_control().find_children("*", "Button", true, false):
				if b.text.begins_with("⚠ ") or b.text.begins_with("✖ "): warnings += 1
			check("配置のない試験地図では検査の指摘を表示", warnings > 0)
		data.hide()
	await choose("地図", "対称に描く")
	var symmetry := dialog("対称に描く")
	if symmetry:
		var choices := symmetry.find_children("*", "OptionButton", true, false)
		if not choices.is_empty(): await press_item(choices[0].get_popup(), 1)
		check("窓の設定で対称に描く方式が変わる", ed.symmetry_mode != "none")
	await close_dialog(symmetry)
	var was := ed._section.is_visible_in_tree()
	await choose("ウィンドウ", "断面の窓")
	check("断面の窓の開閉", ed._section.is_visible_in_tree() != was)
	await choose("ウィンドウ", "断面の窓")
	was = ed.minimap.is_visible_in_tree()
	await choose("ウィンドウ", "ミニマップ")
	check("ミニマップの開閉", ed.minimap.is_visible_in_tree() != was)
	await choose("ウィンドウ", "ミニマップ")
	var trial := buttons(ed._ui, "試験戦闘")
	check("高さモードに試験戦闘のボタンが一つ", trial.size() == 1)
	if trial.size() == 1:
		var help:=ed._height_ui.menu_bar.get_child(ed._height_ui.Catalog.MENUS.keys().find("ヘルプ"))
		check("試験戦闘はヘルプのすぐ右、旧上帯は高さを取らない",trial[0].get_parent()==ed._height_ui.menu_bar and trial[0].get_index()==help.get_index()+1 and not ed._top_bar.get_parent().is_visible_in_tree())
		trial[0].pressed.emit()
	check("試験戦闘ボタンが起動につながる", ed.battles == 1)
	await choose("地図", "試験戦闘")
	check("地図メニューの試験戦闘も同じ起動につながる", ed.battles == 2)
	var bar := ed.undo_button.get_parent()
	# 区域・配置もメニューの画面になった（#755）。旧上帯はどのモードでも出ない。
	for mode in ["region", "object", "terrain", "height"]:
		ed.set_mode(mode)
		await settle()
		for label in ["新規", "開く", "保存", "名前を付けて保存", "元に戻す", "やり直し", "データ", "マス目", "大きさ"]:
			check(mode + "での旧上帯の「" + label + "」の数", buttons(bar,label).size() == 0)
	await choose("ファイル", "作業ファイルとして保存")
	await close_dialog(dialog("地図を保存"))
	await choose("ファイル", "ゲーム用の地図を書き出す")
	await close_dialog(dialog("ゲーム用の地図を書き出す"))

# 格子の全道具を独立に数え、設定を作り直したエディターに引き継ぐ。
func grid_names() -> Array[String]:
	var titles: Array[String] = []
	for b: Button in ed._height_ui.grid.get_children():
		for popup: PopupMenu in b.find_children("*", "PopupMenu", false, false):
			for i in popup.item_count: titles.append(popup.get_item_text(i))
	return titles

func test_layout_and_settings() -> void:
	var names := grid_names()
	check("格子に古い守り・範囲を選ぶボタンが無く、矩形選択は残る", not "守り" in names and not "範囲を選ぶ" in names and "矩形選択" in names)
	for spec in [["スポイト", KEY_O, false, "pick"], ["定規", KEY_M, true, "ruler"]]:
		await key(spec[1], false, spec[2])
		check(spec[0] + "をその他の格子とキーから選べる", spec[0] in names and ed._height_ui.selected_id == spec[3])
	var tabs := ed.find_child("HeightDockTabs", true, false) as TabContainer
	var grouped_count := ed._height_ui.grid.get_child_count() as int
	var groups := []
	for b: Button in ed._height_ui.grid.get_children():
		var popup: PopupMenu = b.find_children("*", "PopupMenu", false, false)[0]
		if popup.item_count > 1: groups.append(popup.get_item_text(0))
	check("選択と描画の道具が初めから別々、ほかにまとまりがある", groups.has("スポイト") and not groups.has("矩形選択") and not groups.has("ブラシ"))
	var fg := ed.find_child("ForegroundHeight", true, false) as Control
	var bg := ed.find_child("BackgroundHeight", true, false) as Control
	check("格子の下、描画設定の上に高さの四角が二つ", fg != null and bg != null and fg.is_visible_in_tree() and bg.is_visible_in_tree() and fg.global_position.y >= ed._height_ui.grid.global_position.y + ed._height_ui.grid.size.y and bg.global_position.y < ed._height_ui.options.global_position.y)
	var tab_names := []
	if tabs:
		for i in tabs.get_tab_count(): tab_names.append(tabs.get_tab_title(i))
	check("右側のタブ四つが指定順", tab_names == ["レイヤー", "チャンネル", "パス", "履歴"])
	await choose("ツール", "ブラシ")
	var picker := ed._height_ui.options.find_child("BrushShapeChoice", true, false) as Button
	check("描く道具を選ぶと左にブラシの選択", picker != null and picker.is_visible_in_tree())
	if picker:
		picker.pressed.emit()
		await settle()
		var brush_grid := ed._height_ui.options.find_child("HeightBrushes", true, false) as Control
		check("左のボタンで六つの形を開く", brush_grid != null and brush_grid.is_visible_in_tree() and brush_grid.get_child_count() == 6)
		check("右からブラシの一覧が消えている", ed._inspector.find_child("HeightBrushes", true, false) == null)
	await choose("編集", "エディターの設定")
	var win := dialog("エディターの設定")
	if not win: return
	var choice := win.find_child("ToolIconDisplay", true, false) as OptionButton
	if not choice:
		check("道具の表示を選べる", false)
		return
	check("初期値はグループごと", choice.get_item_text(choice.selected) == "グループごと")
	await press_item(choice.get_popup(), 1)
	await settle()
	var all_count := ed._height_ui.grid.get_child_count() as int
	check("全部表示では各道具に一つずつボタンがあり数が増える", all_count > grouped_count and all_count == names.size() and grid_names() == names)
	check("設定を一時ファイルに保存", FileAccess.file_exists(ed._height_ui.settings.storage_path))
	ed.queue_free()
	await settle()
	await start_editor()
	check("新しく起動すると全部表示を読み戻す", ed._height_ui.grid.get_child_count() == all_count)
	var initial_tabs := ed.find_child("HeightDockTabs", true, false) as TabContainer
	check("起動直後はレイヤー", initial_tabs != null and initial_tabs.current_tab == 0)
	await choose("編集", "エディターの設定")
	win = dialog("エディターの設定")
	if not win: return
	choice = win.find_child("ToolIconDisplay", true, false) as OptionButton
	check("新しい設定窓にも全部表示を復元", choice.selected == 1)
	await press_item(choice.get_popup(), 0)
	await settle()
	check("グループごとに戻せる", ed._height_ui.grid.get_child_count() == grouped_count)
	await close_dialog(win)

