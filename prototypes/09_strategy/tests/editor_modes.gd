# TASK-036。実際のエディターを開き、表示中の部品と入力経路を確かめる。
extends SceneTree

const IDS := ["terrain", "height", "object", "region", "gimmick", "assets", "terrain_maker", "object_maker", "motion_maker"]
const NAMES := ["地形", "高さ", "物", "区域・配置", "ギミック", "素材", "地形を作る", "物を作る", "ボーン・動き"]
const TOOLS := [
	["地形を塗る", "岸の形", "守り", "範囲を選ぶ"],
	["高さ", "形を作る", "守り", "範囲を選ぶ"],
	["物を置く", "砦を作る", "範囲を選ぶ"],
	["地点", "区域", "効果範囲", "配置区域", "範囲を選ぶ"],
	["マップギミック"],
	["素材"],
	["地形を作る"],
	["物を作る"],
	["ボーン・動き"],
]
# 高さモードでは左の各アイコンから、同じまとまりの全道具へ進める。
const HEIGHT_GROUPS := [
	["矩形選択"], ["楕円選択"], ["自由選択"], ["電脳はさみ"], ["ファジー選択"], ["色域の選択"],
	["ブラシ"], ["鉛筆"], ["エアブラシ"], ["インク"], ["消しゴム"], ["塗りつぶし"], ["グラデーション"],
	["スタンプ"], ["修復ブラシ"], ["ぼかし/シャープ"], ["にじみ"], ["覆い焼き/焼き込み"], ["移動", "地図の範囲の切り抜き"],
	["統合変形", "回転", "拡大縮小", "傾け", "反転", "遠近法", "3D変形", "ハンドル変形"], ["パス"], ["ベジェパスで高さを決める"], ["スポイト", "定規", "ズーム"],
	["坂", "段々", "段差をなおす"], ["形を作る"], ["地図の形"], ["坂/崖"],
]
# 地形モードで実際に押せるアイコンと、そのアイコンから選べる道具の順序。
const TERRAIN_GROUPS := [
	["矩形選択"], ["楕円選択"], ["自由選択"], ["電脳はさみ"], ["ファジー選択"], ["色域の選択"],
	["ブラシ"], ["鉛筆"], ["エアブラシ"], ["消しゴム"], ["塗りつぶし"], ["グラデーション"], ["スタンプ"],
	["移動"], ["地図の範囲の切り抜き"], ["統合変形", "回転", "拡大縮小", "傾け", "反転", "遠近法", "3D変形", "ハンドル変形"],
	["パス"], ["ベジェパスで地形を塗る"], ["スポイト", "定規", "ズーム"], ["地図の形"],
]
# 物のモードの道具箱（物を選ぶ・置く・散らす・消す・階段・砦と、見る道具）。
const OBJECT_GROUPS := [
	["物を選ぶ"], ["物を置く"], ["物を散らす"], ["物を消す"], ["階段を引く"], ["城壁を引く"], ["組み物を置く"], ["道に沿って並べる"], ["砦を作る"], ["スポイト", "定規", "ズーム"],
]
const TimelineView := preload("res://scripts/editor/timeline_view.gd")

var ed
var tabs: TabBar
var quick: HBoxContainer
var strip: VBoxContainer
var inspector: PanelContainer
var dock: PanelContainer
var ok := 0
var ng := 0


func check(label: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", label)
	else:
		ng += 1
		print("NG ", label, "　結果=", got, "　期待=", want)


func settle() -> void:
	for frame in 2:
		await process_frame


func choose(title: String) -> void:
	for i in ed.tools.size():
		if ed.tools[i].title == title:
			ed._select_tool(i)
			await settle()
			return
	check("道具がある：" + title, false, true)


func switch_to(id: String) -> void:
	ed.set_mode(id)
	await settle()


func selected_title() -> String:
	return ed.tools[ed.tool_i].title


# 表示とクリック結果を、設定ファイルから独立した同じ期待値と比べる。
func expected_tools(index: int) -> Array:
	match IDS[index]:
		"height": return HEIGHT_GROUPS
		"terrain": return TERRAIN_GROUPS
		"object": return OBJECT_GROUPS
	return TOOLS[index]


func button_titles() -> Array:
	var result := []
	if ed.mode in ["height", "terrain", "object"]:
		for b: Button in ed.find_child("HeightToolGrid", true, false).get_children():
			var names := []
			for popup: PopupMenu in b.find_children("*", "PopupMenu", false, false):
				for i in popup.item_count:
					names.append(popup.get_item_text(i))
			result.append(names)
		return result
	for button: Button in strip.find_children("*", "Button", false, false):
		if button.is_visible_in_tree():
			result.append(button.text)
	return result


# 高さと地形では、既存の詳細設定も左の道具設定に入る。
func detail_parent() -> Control:
	return ed.find_child("HeightOptions", true, false) if ed.mode in ["height", "terrain", "object"] else inspector


func section_titles() -> Array:
	var result := []
	for section: FoldableContainer in detail_parent().find_children("*", "FoldableContainer", true, false):
		if section.is_visible_in_tree():
			result.append(section.title)
	return result


func visible_timeline(parent: Node) -> bool:
	for item in parent.find_children("*", "Control", true, false):
		if item is TimelineView and item.is_visible_in_tree():
			return true
	return false


func brush_slider() -> SpinBox:
	# 地図の大きさで上限が変わるので、ブラシの帯にある名前で見分ける。
	if ed.mode == "terrain": return ed._height_ui.options.find_child("BrushDiameter",true,false) as SpinBox
	return quick.find_child("BrushSlider", true, false) as SpinBox


func send_key(code: Key, character: int, ctrl := false) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = character
		event.ctrl_pressed = ctrl
		event.pressed = down
		root.push_input(event, true)
	await settle()


func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	await settle()
	root.size = Vector2i(1920, 1080)
	ed = load("res://scenes/editor.tscn").instantiate()
	var prefs := OS.get_temp_dir().path_join("editor-modes-%d-%d.json" % [OS.get_process_id(), Time.get_ticks_usec()])
	ed._height_ui.settings.storage_path = prefs
	root.add_child(ed)
	await settle()
	check("モードを切り替える関数がある", ed.has_method("set_mode"), true)
	if ed.has_method("set_mode"):
		await test_modes()
	ed.queue_free()
	await settle()
	if FileAccess.file_exists(prefs): DirAccess.remove_absolute(prefs)
	print("モードの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


func test_modes() -> void:
	# 1～4：定義と、起動直後に見える画面。
	var modes = load("res://scripts/editor/editor_modes.gd")
	var ids := []
	var names := []
	for entry in modes.MODES:
		ids.append(entry.id)
		names.append(entry.name)
	check("モードの番号順", ids, IDS)
	check("モードの名前順", names, NAMES)
	for pair in [["tool_height", "height"], ["tool_mask", "terrain"], ["tool_select", "terrain"], ["none", ""]]:
		check("道具を最初に含むモード：" + pair[0], modes.mode_of_tool(pair[0]), pair[1])
	check("ギミックの番号", modes.index_of("gimmick"), 4)
	check("未知のモードの番号", modes.index_of("x"), -1)
	check("起動時のモードと道具", [ed.mode, selected_title()], ["terrain", "地形を塗る"])
	tabs = ed.find_child("ModeTabs") as TabBar
	quick = ed.find_child("QuickBar") as HBoxContainer
	strip = ed.find_child("ToolStrip") as VBoxContainer
	inspector = ed.find_child("Inspector") as PanelContainer
	dock = ed.find_child("BottomDock") as PanelContainer
	for pair in [["モードのタブ", tabs], ["よく使う設定の帯", quick], ["道具の列", strip], ["詳しい設定", inspector], ["下の窓", dock]]:
		check(pair[0] + "の部品を取得", is_instance_valid(pair[1]), true)
	if tabs == null or quick == null or strip == null or inspector == null or dock == null:
		return
	check("タブの数", tabs.tab_count, 9)
	var tab_names := []
	for i in tabs.tab_count:
		tab_names.append(tabs.get_tab_title(i))
	check("タブの表示名と順序", tab_names, NAMES)

	# 5～8：実際に見える道具、道具の記憶、自動切替、下の窓。
	for i in IDS.size():
		await switch_to(IDS[i])
		check(NAMES[i] + "の初回には先頭の道具を選ぶ", selected_title(), TOOLS[i][0])
		if IDS[i] == "terrain_maker":
			check("定義の編集領域を表示",ed.terrain_maker.is_visible_in_tree(),true)
		elif IDS[i] == "object_maker":
			check("物の定義の編集領域を表示",ed.object_maker.is_visible_in_tree() and not ed.terrain_maker.is_visible_in_tree(),true)
		elif IDS[i] == "motion_maker":
			check("骨と動きの編集画面を表示", ed.motion_maker.is_visible_in_tree() and not ed.object_maker.is_visible_in_tree(), true)
		else:
			check(NAMES[i] + "の表示中の道具（順序・数）", button_titles(), expected_tools(i))
		check(NAMES[i] + "のタブを選択", tabs.current_tab, i)
		if IDS[i] in ["terrain", "object", "region", "assets"]:
			check(NAMES[i] + "では下の窓を隠す", dock.is_visible_in_tree(), false)
		elif IDS[i] == "height":
			check("高さでは断面の窓を閉じて始める（#813）", dock.is_visible_in_tree(), false)
			ed.section_open = true
			ed._select_tool(ed.tool_i)
			await settle()
			check("断面の窓を開くと高さで下の窓を表示", dock.is_visible_in_tree(), true)
			var found := false
			for button: Button in dock.find_children("*", "Button", true, false):
				if button.is_visible_in_tree() and button.text == "幅・ぼかし・高さ":
					found = true
			check("高さの下の窓に断面の設定ボタンを表示", found, true)
		elif IDS[i] == "gimmick":
			check("ギミックで下の窓を表示", dock.is_visible_in_tree(), true)
			check("下の窓にタイムラインを表示", visible_timeline(dock), true)
			await switch_to("terrain")
			check("ギミックを離れると下の窓を隠す", dock.is_visible_in_tree(), false)
			check("ギミックを離れるとタイムラインを隠す", visible_timeline(ed), false)
	await switch_to("height")
	check("高さの初期道具", selected_title(), "高さ")
	await choose("守り")
	await switch_to("terrain")
	await switch_to("height")
	check("高さで最後に使った守りを覚える", selected_title(), "守り")
	await switch_to("terrain")
	await choose("高さ")
	check("高さの選択で自動切替", ed.mode, "height")
	await choose("素材")
	check("素材の選択で自動切替", ed.mode, "assets")
	await test_options()
	await test_input()
	await test_map()
	await test_clicks_and_layout()


func test_options() -> void:
	# 9：ブラシの横棒そのものを動かし、道具ごとに表示を調べる。
	for tool_title in ["地形を塗る", "高さ", "守り", "地点", "素材"]:
		await choose(tool_title)
		var brush := brush_slider()
		check(tool_title + "：ブラシの大きさの欄がある", is_instance_valid(brush), true)
		if brush != null:
			check(tool_title + "：ブラシの表示", brush.is_visible_in_tree(), tool_title in ["地形を塗る", "守り"])
			if tool_title == "地形を塗る":
				check("地形の筆の直径は左の設定だけに表示", [ed._height_ui.options.is_ancestor_of(brush),quick.is_visible_in_tree(),brush.suffix], [true,false,"マス"])
				var brush_bar: Control = brush.get("bar")
				var track := brush_bar.get_global_rect()
				await click_at(Vector2(track.end.x - 1, track.get_center().y))
				check("横棒の端でブラシの直径を地図の長辺に変更", ed.brush_diameter, maxi(ed.map.width, ed.map.height))

	# 10～11：高さモードでは旧来の帯を置き換え、左の実際の筆に設定を集める。
	await choose("高さ")
	var detail := detail_parent()
	var shape := detail.find_child("BrushShapeChoice", true, false) as Button
	var opacity := detail.find_child("PaintOpacity", true, false) as SpinBox
	var hardness := detail.find_child("PaintBlur", true, false) as SpinBox
	var scale_box := detail.find_child("HeightBrushSize", true, false) as SpinBox
	var mode_picker := detail.find_child("PaintMode", true, false) as OptionButton
	var more := detail.find_child("PaintDetails", true, false) as Button
	check("高さの左に形の選択", shape != null and shape.is_visible_in_tree(), true)
	check("高さの左にいつも見えるぼかしの入力", hardness != null and hardness.is_visible_in_tree(), true)
	check("高さの左に不透明度の入力", opacity != null and opacity.is_visible_in_tree(), true)
	check("高さの左にサイズの入力", scale_box != null and scale_box.is_visible_in_tree(), true)
	check("高さの左にモード選択", mode_picker != null and mode_picker.is_visible_in_tree(), true)
	if not shape or not hardness or not opacity or not scale_box or not mode_picker or not more: return
	check("旧ブラシの折りたたみ区画は表示しない", section_titles(), [])
	check("詳しい設定には筆先の選択を重ねて置かない", detail.find_children("BrushShapeChoice", "Button", true, false).size(), 1)
	var opacity_bar: Control = opacity.get("bar")
	var opacity_rect := opacity_bar.get_global_rect()
	await click_at(Vector2(opacity_rect.end.x - 7, opacity_rect.get_center().y))
	check("不透明度の欄をクリックして入力できる", opacity.get_line_edit().has_focus(), true)
	await send_key(KEY_A, 0, true)
	await send_key(KEY_5, 53)
	await send_key(KEY_0, 48)
	await send_key(KEY_ENTER, 0)
	check("入力で不透明度を半分に変更", ed._height_ui.paint_options().opacity, 0.5)
	await click_at(mode_picker.get_global_rect().get_center())
	var popup := mode_picker.get_popup()
	check("モードの一覧が実際に開く", popup.visible, true)
	if popup.visible:
		var index := 3  # 加算
		var row_center := Vector2(popup.size.x * 0.5, popup.size.y * (index + 0.5) / popup.item_count)
		await click_at(Vector2(popup.position) + row_center)
		check("モードの欄に加算が表示される", mode_picker.selected, index)
		check("加算を選んで実際の描画モードを変更", ed._height_ui.paint_options().mode, "add")

	# 12～13：詳しくの開け閉めを、他のモードへ移動しても保つ。
	var scroll := detail.get_parent() as ScrollContainer
	scroll.ensure_control_visible(more)
	await settle()
	await click_at(more.get_global_rect().get_center())
	check("高さの『詳しく』を開いた", more.button_pressed and detail.find_child("PaintSmoothing", true, false).is_visible_in_tree(), true)
	await choose("地形を塗る")
	check("地形を塗る道具の区画", section_titles(), ["形", "地形", "説明"])
	await switch_to("height")
	check("高さに戻っても『詳しく』の展開を保つ", detail_parent().find_child("PaintSmoothing", true, false).is_visible_in_tree(), true)
	await choose("地点")
	check("地点は既定の一区画", section_titles(), ["設定"])


func test_input() -> void:
	# 14～15：ビューポートにキーを送り、文字入力中と道具の近道も試す。
	# 地形モードでは数字キーがパレットの選択になった（TASK-105）ので、区域・配置から試す。
	await switch_to("region")
	await send_key(KEY_2, 50)
	check("数字の２で高さに切替", ed.mode, "height")
	await send_key(KEY_5, 53)
	check("数字の５でギミックに切替", ed.mode, "gimmick")
	var field := LineEdit.new()
	root.add_child(field)
	field.grab_focus()
	check("文字入力欄がフォーカスを持つ", root.gui_get_focus_owner(), field)
	await send_key(KEY_2, 50)
	check("文字入力中はモードを維持", ed.mode, "gimmick")
	check("数字は文字入力欄に入る", field.text, "2")
	field.release_focus()
	field.queue_free()
	await switch_to("terrain")
	await send_key(KEY_H, 104)
	check("Ｈで高さのモードと道具を選ぶ", [ed.mode, selected_title()], ["height", "高さ"])


func test_map() -> void:
	# 16～17：中身のある履歴と地図を保持したまま、指定の画面で一巡する。
	ed.replace_map(ed.BattleMap.blank_dict(20, 20))
	var original = ed.map
	var data: Dictionary = original.to_dict().duplicate(true)
	var history_size: int = ed.history.undo_count()
	check("地図の入れ替えを一件記録", history_size, 1)
	check("試験画面の大きさ", root.size, Vector2i(1920, 1080))
	for i in IDS.size():
		await switch_to(IDS[i])
		check(NAMES[i] + "を表示できる", ed.is_inside_tree() and ed.mode == IDS[i], true)
		check(NAMES[i] + "で地図を保持", ed.map == original and ed.map.to_dict() == data, true)
		check(NAMES[i] + "で元に戻す記録を保持", ed.history.undo_count(), history_size)


# クリック直前に中央を受け取る部品を返す。選択後は設定欄の配置が変わる。
func click_at(point: Vector2) -> Control:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	var hit := root.gui_get_hovered_control()
	for down in [true, false]:
		var press := InputEventMouseButton.new()
		press.position = point
		press.global_position = point
		press.button_index = MOUSE_BUTTON_LEFT
		press.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		press.pressed = down
		root.push_input(press, true)
	await settle()
	return hit if is_instance_valid(hit) else null


# 指定の寸法、入力を受け取るタブと道具、ボタンが作り直されないことを確かめる。
func test_clicks_and_layout() -> void:
	var buttons_before := strip.find_children("*", "Button", false, false)
	for i in IDS.size():
		await click_at(tabs.get_global_transform_with_canvas() * tabs.get_tab_rect(i).get_center())
		check(NAMES[i] + "のタブ中央をクリック", [ed.mode, tabs.current_tab], [IDS[i], i])
		if IDS[i] == "terrain_maker":
			check("定義編集画面が地図の代わりに画面内に収まる", Rect2(Vector2.ZERO,Vector2(root.size)).encloses(ed.terrain_maker.get_global_rect()) and ed.terrain_maker.is_visible_in_tree(),true)
			continue
		if IDS[i] == "object_maker":
			check("物の定義編集画面が地図の代わりに画面内に収まる", Rect2(Vector2.ZERO,Vector2(root.size)).encloses(ed.object_maker.get_global_rect()) and ed.object_maker.is_visible_in_tree(),true)
			continue
		if IDS[i] == "motion_maker":
			check("骨と動きの編集画面が地図の代わりに画面内に収まる", Rect2(Vector2.ZERO, Vector2(root.size)).encloses(ed.motion_maker.get_global_rect()) and ed.motion_maker.is_visible_in_tree(), true)
			continue
		var right: Control = inspector
		var workbench: bool = IDS[i] in ["height", "terrain", "object"]
		if workbench:
			var grid: Control = ed.find_child("HeightToolGrid", true, false)
			check(NAMES[i] + "のタブと左右の作業欄を表示", [tabs.size.y, grid.is_visible_in_tree(), right.is_visible_in_tree()], [36.0, true, true])
			if IDS[i]=="terrain": check("地形の操作欄は地図の上に帯を追加しない",quick.is_visible_in_tree(),false)
		else:
			check(NAMES[i] + "の帯と左右の幅", [tabs.size.y, quick.size.y, strip.size.x, inspector.size.x], [36.0, 44.0, 150.0, 380.0])
		var fits := Rect2(Vector2.ZERO, Vector2(root.size)).encloses(right.get_global_rect())
		check(NAMES[i] + "の詳細欄は画面内、ミニマップと重ならない", fits and not right.get_global_rect().intersects(ed.minimap.get_global_rect()), true)
		if IDS[i] in ["height", "gimmick"]:
			check(NAMES[i] + "の下の窓の高さ", dock.size.y, 300.0)
		var clicked := []
		var all_reachable := true
		var area: Control = ed.find_child("HeightToolGrid", true, false) if workbench else strip as Control
		for button: Button in area.find_children("*", "Button", false, false):
			if button.is_visible_in_tree():
				var displayed_id := ""
				if workbench and button.icon != null:
					displayed_id = button.icon.resource_path.get_file().trim_suffix("_a_32.png")
					# 「ベジェパスで地形を塗る」は高さの絵を借りている。
					if IDS[i] == "terrain" and displayed_id == "path_height": displayed_id = "path_terrain"
				var center := button.get_global_rect().get_center()
				var hit := await click_at(center)
				if hit != button:
					all_reachable = false
					print("受け取り先の違い ", button.text, " 中央 ", center, " 部品 ", hit.get_path() if hit else "<なし>")
				if workbench:
					var names := []
					for popup: PopupMenu in button.find_children("*", "PopupMenu", false, false):
						for row in popup.item_count: names.append(popup.get_item_text(row))
					clicked.append(names if button.button_pressed and ed._height_ui.selected_id == displayed_id else [])
				else:
					clicked.append(selected_title())
		check(NAMES[i] + "のボタンの中央に別の部品が重ならない", all_reachable, true)
		check(NAMES[i] + "の各ボタンで道具を選べる", clicked, expected_tools(i))
	var same_buttons := strip.find_children("*", "Button", false, false).size() == buttons_before.size()
	for old in buttons_before:
		same_buttons = same_buttons and is_instance_valid(old) and old.get_parent() == strip
	check("すべての道具ボタンをそのまま再利用", same_buttons, true)
	ed.set_mode("存在しないモード")
	check("未知のモードでは現在の選択を保つ", [ed.mode, selected_title()], ["motion_maker", "ボーン・動き"])

	# 全数字の対応を、定義のキーを参照せずに実入力で調べる。
	for i in IDS.size():
		ed.set_mode("region")
		await send_key(KEY_1 + i, 49 + i)
		check(NAMES[i] + "の数字キーを押す", [ed.mode, tabs.current_tab], [IDS[i], i])
