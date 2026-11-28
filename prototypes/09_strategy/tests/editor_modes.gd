# TASK-036。実際のエディターを開き、表示中の部品と入力経路を確かめる。
extends SceneTree

const IDS := ["terrain", "height", "object", "region", "gimmick", "assets"]
const NAMES := ["地形", "高さ", "物", "区域・配置", "ギミック", "素材"]
const TOOLS := [
	["地形を塗る", "岸の形", "守り", "範囲を選ぶ"],
	["高さ", "形を作る", "守り", "範囲を選ぶ"],
	["物を置く", "砦を作る", "範囲を選ぶ"],
	["地点", "区域", "効果範囲", "配置区域", "範囲を選ぶ"],
	["マップギミック"],
	["素材"],
]
# 高さモードでは左の各アイコンから、同じまとまりの全道具へ進める。
const HEIGHT_GROUPS := [
	["矩形選択"], ["楕円選択"], ["自由選択"], ["電脳はさみ"], ["ファジー選択"], ["色域の選択"],
	["ブラシ"], ["鉛筆"], ["エアブラシ"], ["インク"], ["消しゴム"], ["塗りつぶし"], ["グラデーション"],
	["スタンプ"], ["修復ブラシ"], ["ぼかし/シャープ"], ["にじみ"], ["覆い焼き/焼き込み"], ["移動", "地図の範囲の切り抜き"],
	["回転", "拡大縮小", "傾け", "反転"], ["パス"], ["スポイト", "定規", "ズーム"],
	["坂", "段々", "段差をなおす"], ["形を作る"],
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


func button_titles() -> Array:
	var result := []
	if ed.mode == "height":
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


# 高さモードだけ、既存の詳細設定が左の道具設定に移る。
func detail_parent() -> Control:
	return ed.find_child("HeightOptions", true, false) if ed.mode == "height" else inspector


func section_titles() -> Array:
	var result := []
	for section: FoldableContainer in detail_parent().find_children("*", "FoldableContainer", true, false):
		if section.is_visible_in_tree():
			result.append(section.title)
	return result


func method_section() -> FoldableContainer:
	for section: FoldableContainer in detail_parent().find_children("*", "FoldableContainer", true, false):
		if section.title == "やり方" and section.is_visible_in_tree():
			return section
	return null


func visible_timeline(parent: Node) -> bool:
	for item in parent.find_children("*", "Control", true, false):
		if item is TimelineView and item.is_visible_in_tree():
			return true
	return false


func brush_slider() -> HSlider:
	# ブラシの半径は従来どおり 0～8。強さの横棒と取り違えない。
	for slider: HSlider in quick.find_children("*", "HSlider", true, false):
		if slider.min_value == 0 and slider.max_value == 8:
			return slider
	return null


func smooth_index(button: OptionButton) -> int:
	for i in button.item_count:
		if button.get_item_text(i) == "なめらか":
			return i
	return -1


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
	root.add_child(ed)
	await settle()
	check("モードを切り替える関数がある", ed.has_method("set_mode"), true)
	if ed.has_method("set_mode"):
		await test_modes()
	ed.queue_free()
	await settle()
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
	check("タブの数", tabs.tab_count, 6)
	var tab_names := []
	for i in tabs.tab_count:
		tab_names.append(tabs.get_tab_title(i))
	check("タブの表示名と順序", tab_names, NAMES)

	# 5～8：実際に見える道具、道具の記憶、自動切替、下の窓。
	for i in IDS.size():
		await switch_to(IDS[i])
		check(NAMES[i] + "の初回には先頭の道具を選ぶ", selected_title(), TOOLS[i][0])
		check(NAMES[i] + "の表示中の道具（順序・数）", button_titles(), HEIGHT_GROUPS if IDS[i] == "height" else TOOLS[i])
		check(NAMES[i] + "のタブを選択", tabs.current_tab, i)
		if IDS[i] in ["terrain", "object", "region", "assets"]:
			check(NAMES[i] + "では下の窓を隠す", dock.is_visible_in_tree(), false)
		elif IDS[i] == "height":
			check("高さで下の窓を表示", dock.is_visible_in_tree(), true)
			var found := false
			for label: Label in dock.find_children("*", "Label", true, false):
				if label.is_visible_in_tree() and label.text.contains("断面の窓"):
					found = true
			check("高さの下の窓に断面の見出しを表示", found, true)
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
		check(tool_title + "：帯の中にブラシの横棒がある", is_instance_valid(brush), true)
		if brush != null:
			check(tool_title + "：ブラシの表示", brush.is_visible_in_tree(), tool_title in ["地形を塗る", "高さ", "守り"])
			if tool_title == "地形を塗る":
				check("横棒はブラシの見出しの直後で帯の左端にある", [quick.get_child(0) is Label, quick.get_child(1) == brush], [true, true])
				var track := brush.get_global_rect()
				await click_at(track.position + track.size * Vector2(0.375, 0.5))
				check("横棒でブラシの半径を変更", ed.brush, 3)

	# 10～11：高さの各欄と、操作した値が道具に届くこと。
	await choose("高さ")
	var tool = ed.tools[ed.tool_i]
	var falloff: OptionButton
	for button: OptionButton in quick.find_children("*", "OptionButton", true, false):
		if button.is_visible_in_tree() and smooth_index(button) >= 0:
			falloff = button
	var strength: HSlider
	for slider: HSlider in quick.find_children("*", "HSlider", true, false):
		if slider.is_visible_in_tree() and slider != brush_slider():
			strength = slider
	var snap: SpinBox
	for spin: SpinBox in quick.find_children("*", "SpinBox", true, false):
		if spin.is_visible_in_tree():
			snap = spin
	check("高さの帯に効き方の選択", is_instance_valid(falloff), true)
	check("高さの帯に強さの横棒", is_instance_valid(strength), true)
	check("高さの帯に刻みの入力", is_instance_valid(snap), true)
	check("高さの折りたたみ区画の順序と数", section_titles(), ["形", "やり方", "数値", "説明"])
	var duplicates := 0
	for button: OptionButton in detail_parent().find_children("*", "OptionButton", true, false):
		if smooth_index(button) >= 0:
			duplicates += 1
	check("詳しい設定には効き方を重ねて置かない", duplicates, 0)
	if strength != null:
		var track := strength.get_global_rect()
		await click_at(track.position + track.size * Vector2(0.475, 0.5))
		check("横棒を動かすと強さが半分になる", is_equal_approx(tool.strength, 0.5), true)
	if snap != null:
		await click_at(snap.get_line_edit().get_global_rect().get_center())
		check("刻みの数値欄をクリックして入力できる", snap.get_line_edit().has_focus(), true)
		await send_key(KEY_A, 0, true)
		await send_key(KEY_6, 54)
		await send_key(KEY_ENTER, 0)
		check("入力で高さの刻みを六に変更", tool.snap_step, 6)
	if falloff != null:
		var index := smooth_index(falloff)
		await click_at(falloff.get_global_rect().get_center())
		var popup := falloff.get_popup()
		check("効き方の一覧が実際に開く", popup.visible, true)
		if popup.visible:
			var row_center := Vector2(popup.size.x * 0.5, popup.size.y * (index + 0.5) / popup.item_count)
			await click_at(Vector2(popup.position) + row_center)
		check("効き方の選択欄に「なめらか」が表示される", falloff.selected, index)
		check("なめらかを選んで効き方を変更", tool.falloff, "smooth")

	# 12～13：折りたたみ状態と、道具固有・既定の区画。
	var section := method_section()
	if section != null:
		var scroll: Node = section.get_parent()
		while scroll != null and not (scroll is ScrollContainer):
			scroll = scroll.get_parent()
		if scroll is ScrollContainer:
			scroll.ensure_control_visible(section)
			await settle()
		await click_at(section.get_global_rect().position + Vector2(24, 12))
		check("やり方を折りたたんだ", section.folded, true)
	await choose("地形を塗る")
	check("地形を塗る道具の区画", section_titles(), ["形", "地形", "説明"])
	await switch_to("height")
	section = method_section()
	check("高さに戻ってもやり方が折りたたまれている", section != null and section.folded, true)
	await choose("地点")
	check("地点は既定の一区画", section_titles(), ["設定"])


func test_input() -> void:
	# 14～15：ビューポートにキーを送り、文字入力中と道具の近道も試す。
	await switch_to("terrain")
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


# OS のカーソルを動かさず、この試験の画面に左クリックを送る。
func click_at(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var press := InputEventMouseButton.new()
		press.position = point
		press.global_position = point
		press.button_index = MOUSE_BUTTON_LEFT
		press.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		press.pressed = down
		root.push_input(press, true)
	await settle()


# 指定の寸法、入力を受け取るタブと道具、ボタンが作り直されないことを確かめる。
func test_clicks_and_layout() -> void:
	var buttons_before := strip.find_children("*", "Button", false, false)
	for i in IDS.size():
		await click_at(tabs.get_global_transform_with_canvas() * tabs.get_tab_rect(i).get_center())
		check(NAMES[i] + "のタブ中央をクリック", [ed.mode, tabs.current_tab], [IDS[i], i])
		if IDS[i] == "height":
			var grid: Control = ed.find_child("HeightToolGrid", true, false)
			check("高さの帯と左右の作業欄を表示", [tabs.size.y, quick.size.y, grid.is_visible_in_tree(), inspector.is_visible_in_tree()], [36.0, 44.0, true, true])
		else:
			check(NAMES[i] + "の帯と左右の幅", [tabs.size.y, quick.size.y, strip.size.x, inspector.size.x], [36.0, 44.0, 150.0, 380.0])
		var fits := Rect2(Vector2.ZERO, Vector2(root.size)).encloses(inspector.get_global_rect())
		check(NAMES[i] + "の詳細欄は画面内、ミニマップと重ならない", fits and not inspector.get_global_rect().intersects(ed.minimap.get_global_rect()), true)
		if IDS[i] in ["height", "gimmick"]:
			check(NAMES[i] + "の下の窓の高さ", dock.size.y, 300.0)
		var clicked := []
		var all_reachable := true
		var area: Control = ed.find_child("HeightToolGrid", true, false) if IDS[i] == "height" else strip as Control
		for button: Button in area.find_children("*", "Button", false, false):
			if button.is_visible_in_tree():
				var displayed_id := ""
				if IDS[i] == "height" and button.icon != null:
					displayed_id = button.icon.resource_path.get_file().trim_suffix("_a_32.png")
				await click_at(button.get_global_rect().get_center())
				all_reachable = all_reachable and root.gui_get_hovered_control() == button
				if IDS[i] == "height":
					var names := []
					for popup: PopupMenu in button.find_children("*", "PopupMenu", false, false):
						for row in popup.item_count: names.append(popup.get_item_text(row))
					clicked.append(names if button.button_pressed and ed._height_ui.selected_id == displayed_id else [])
				else:
					clicked.append(selected_title())
		check(NAMES[i] + "のボタンの中央に別の部品が重ならない", all_reachable, true)
		check(NAMES[i] + "の各ボタンで道具を選べる", clicked, HEIGHT_GROUPS if IDS[i] == "height" else TOOLS[i])
	var same_buttons := strip.find_children("*", "Button", false, false).size() == buttons_before.size()
	for old in buttons_before:
		same_buttons = same_buttons and is_instance_valid(old) and old.get_parent() == strip
	check("すべての道具ボタンをそのまま再利用", same_buttons, true)
	ed.set_mode("存在しないモード")
	check("未知のモードでは現在の選択を保つ", [ed.mode, selected_title()], ["assets", "素材"])

	# 全数字の対応を、定義のキーを参照せずに実入力で調べる。
	for i in IDS.size():
		await send_key(KEY_1 + i, 49 + i)
		check(NAMES[i] + "の数字キーを押す", [ed.mode, tabs.current_tab], [IDS[i], i])
