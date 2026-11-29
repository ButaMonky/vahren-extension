# 高さモードの試作を実画面で操作する。仕様の項目・描画した画素・地図の変化を独立に比べる。
extends SceneTree

const MENUS := ["ファイル", "編集", "選択", "表示", "地図", "レイヤー", "色", "ツール", "フィルター", "ウィンドウ", "ヘルプ"]
const SELECTION_MENU := ["すべて選択", "選択の解除", "選択範囲の反転", "選択範囲のフロート化", "色域の選択", "パスを選択範囲に", "選択範囲エディター", "境界をぼかす", "境界の明確化", "選択範囲の縮小", "選択範囲の拡大", "縁取り選択", "穴の削除", "角を丸める", "選択範囲を歪める", "クイックマスク", "チャンネルに保存", "選択範囲をパスに", "選択の表示の切り替え", "空白にする", "地図にする", "坂/崖"]
# 章ごとの見出しだけ残して項目を落とす回帰も検出する。
const CONTENTS := {
	"編集": ["元に戻す", "やり直し", "履歴", "切り取り", "コピー", "貼り付け", "新しいレイヤーとして貼る", "消去", "選択範囲を塗りつぶす", "境界線を描く", "パスをなぞる", "道具の設定のプリセット"],
	"表示": ["白黒", "段彩", "陰影", "傾き", "地形の色", "等高線", "マス目", "選択範囲", "陰影を重ねる", "基準の高さの線"],
	"地図": ["新規作成", "キャンバスサイズの変更", "選択範囲で切り抜き", "内容で切り抜き", "ガイド", "グリッドの設定", "地図の設定"],
	"レイヤー": ["新しいレイヤーの追加", "レイヤーの複製", "影響度を選択範囲に", "下のレイヤーと統合", "画像の統合"],
	"色": ["トーンカーブ", "レベル", "しきい値", "段差（ポスタリゼーション）", "反転"],
	"フィルター": ["ぼかし各種", "シャープ", "エッジ強調", "ノイズで描く", "模様"],
}
const REQUIRED_ITEMS := {
	"フィルター": ["ノイズで描く","パスに沿って彫る","ぼかし各種","シャープ","エッジ強調","ノイズ","地形"],
	"色": ["トーンカーブ", "レベル", "しきい値", "段差（ポスタリゼーション）", "反転"],
	"レイヤー": preload("res://scripts/editor/layer_ops.gd").MENU,
	"選択": ["クイックマスク","選択範囲のフロート化","チャンネルに保存","選択範囲エディター","選択範囲を歪める","パスを選択範囲に","選択範囲をパスに","すべて選択", "選択の解除", "選択範囲の反転", "色域の選択", "境界をぼかす", "境界の明確化", "選択範囲の縮小", "選択範囲の拡大", "縁取り選択", "穴の削除", "角を丸める", "選択の表示の切り替え", "空白にする", "地図にする"],
	"ファイル": ["レイヤーとして開く","高さを画像に書き出す","新規作成", "開く", "最近開いたファイル", "保存", "名前を付けて保存", "閉じる", "すべて閉じる"],
	"編集": ["元に戻す", "やり直し", "履歴", "切り取り", "コピー", "貼り付け", "エディターの設定", "キー操作の一覧"],
	"表示": ["白黒", "段彩", "陰影", "傾き", "地形の色", "マス目", "定規", "ガイドの表示", "ガイドに吸着", "真上/斜め", "1 画面", "2 画面（左に真上・右に斜め）", "見ている所を合わせる", "高さの色分け", "通れない所", "崖", "守った所", "等高線", "坂/崖の指定", "等高線の間隔", "拡大", "縮小", "1:1", "画面に合わせる", "中央に"],
	"地図": ["ガイド", "新規作成", "キャンバスサイズの変更", "地図の設定", "地図の検査", "対称に描く", "試験戦闘"],
	"ウィンドウ": ["選択範囲エディター","履歴", "地形の種類", "効果", "断面の窓", "ミニマップ", "左右のパネルを隠す", "左のパネル", "右のパネル"],
	"ヘルプ": ["キー操作の一覧", "使い方ガイド"],
}
const TOOL_IDS := ["rect", "ellipse", "free", "scissors", "fuzzy", "by_color", "pencil", "brush", "airbrush", "ink", "eraser", "fill", "gradient", "stamp", "heal", "blur", "smudge", "dodge", "move", "crop", "unified", "rotate", "scale", "shear", "flip", "perspective", "transform3d", "handles", "path", "path_height", "pick", "ruler", "zoom", "ramp", "terrace", "fix", "shape", "footprint", "edge_slope"]
const BLENDS := ["標準", "比較（明）", "比較（暗）", "加算", "減算", "乗算"]
var ed
var grid: GridContainer
var options: Control
var display: OptionButton
var handles := {}
var activated := -1
var ok := 0
var ng := 0


# 画面が出たあとで操作し、終了時には地図の部品もすべて解放する。
func _initialize() -> void:
	await process_frame
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	await settle()
	ed.set_mode("height")
	ed._height_ui.panels.set_state("right","normal",false)
	await settle()
	var bar := control("HeightMenuBar")
	grid = control("HeightToolGrid") as GridContainer
	options = control("HeightOptions")
	display = control("HeightDisplay") as OptionButton
	var resources := control("HeightResources")
	var choose_brush := control("BrushShapeChoice") as Button
	if choose_brush: await click_control(choose_brush)
	var brushes := control("HeightBrushes")
	var layers := control("HeightLayers")
	if bar and grid and options and display and resources and brushes and layers:
		check("道具の下の設定にブラシ、右にレイヤー", grid.global_position.y < options.global_position.y and options.is_ancestor_of(brushes) and brushes.global_position.x < layers.global_position.x)
		check("ブラシ見本を6種表示", brushes.find_children("*", "BaseButton", true, false).size() == 6)
		var layer_text := labels(layers)
		for label in ["高さ", "モード", "不透明度"]:
			check("レイヤーに「%s」を表示" % label, label in layer_text)
		if choose_brush: await click_control(choose_brush)
		await test_menus(bar)
		await test_grid()
		await test_settings()
		await test_displays()
		await test_existing_tools()
		ed.set_mode("terrain")
		await settle()
		check("地形モードでもメニュー・道具箱・右パネルを表示", bar.is_visible_in_tree() and grid.is_visible_in_tree() and resources.is_visible_in_tree())
		check("地形モードでは高さ専用の表示切り替えを隠す", not display.is_visible_in_tree())
	ed.queue_free()
	await settle()
	check("エディターを解放", not is_instance_valid(ed))
	print("高さモード試作の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


# 画面上の期待結果ごとに成否を残す。
func check(title: String, passed: bool) -> void:
	if passed: ok += 1
	else: ng += 1
	print("OK " if passed else "NG ", title)


# 描画とコンテナ配置の更新を待つ。
func settle() -> void:
	for frame in 3:
		await process_frame


# 実際に表示された部品を取得する。
func control(node_name: String) -> Control:
	var node: Control = ed.find_child(node_name, true, false)
	check(node_name + "を表示", node != null and node.is_visible_in_tree())
	return node


# ポップアップの表示項目を順番に読む。
func item_names(popup: PopupMenu) -> Array[String]:
	var texts: Array[String] = []
	for i in popup.item_count:
		if not popup.is_item_separator(i):
			texts.append(popup.get_item_text(i))
	return texts


# ラベル・ボタン・選択肢から、利用者に表示される文字だけを取り出す。
func labels(parent: Node) -> Array[String]:
	var texts: Array[String] = []
	for node in parent.find_children("*", "Control", true, false):
		if not node.is_visible_in_tree(): continue
		if node is Label or node is Button:
			texts.append(node.text)
		if node is SpinBox and not node.prefix.is_empty(): texts.append(node.prefix)
		if node is OptionButton:
			for i in node.item_count:
				texts.append(node.get_item_text(i))
	return texts


# スクロール内の設定を実際に見える位置へ出してから押す。
func click_control(target: Control) -> void:
	var parent := target.get_parent_control()
	while parent and not parent is ScrollContainer: parent = parent.get_parent_control()
	if parent:
		(parent as ScrollContainer).ensure_control_visible(target)
		await settle()
	await click(target.get_global_rect().get_center())


# エディターの画面へ押下と解放の両方を送る。
func click(point: Vector2, which := MOUSE_BUTTON_LEFT) -> void:
	root.warp_mouse(point)
	await process_frame
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = which
		event.position = point
		event.global_position = point
		event.pressed = down
		root.push_input(event, true)
	await process_frame


# ポップアップ自身に Enter を送って選ぶ。シグナルを直接呼ばず、選ばれた番号を記録する。
func on_item(id: int) -> void:
	activated = id


# Enter による決定が実際に項目の押下へ届いたか確かめる。
func choose_item(popup: PopupMenu, i: int, title: String) -> void:
	if not popup.id_pressed.is_connected(on_item): popup.id_pressed.connect(on_item)
	activated = -1
	popup.set_focused_item(i)
	for down in [true, false]:
		var key := InputEventKey.new()
		key.keycode = KEY_ENTER
		key.physical_keycode = KEY_ENTER
		key.pressed = down
		root.push_input(key, true)
	await process_frame
	check(title, activated == popup.get_item_id(i))
	popup.hide()


# 仕様の11メニューを開き、区切り線以外の項目をすべて押す。
func test_menus(bar: Control) -> void:
	var actual: Array[String] = []
	var original: Dictionary = ed.map.to_dict().duplicate(true)
	for menu: MenuButton in bar.find_children("*", "MenuButton", true, false):
		actual.append(menu.text)
		var popup := menu.get_popup()
		var names := item_names(popup)
		check(menu.text + "に項目がある", not names.is_empty())
		for required: String in CONTENTS.get(menu.text, []) + REQUIRED_ITEMS.get(menu.text, []):
			check("%sに「%s」がある" % [menu.text, required], required in names)
		if menu.text == "選択":
			var clean: Array[String] = []
			for name_text in names:
				clean.append(name_text.split("　")[0])
			check("選択の項目と並び", clean == SELECTION_MENU)
		# メニュー入力が発する項目番号を検査する間だけ本体の処理を外す。
		# 復元窓や地図の変更など、各項目の効果は専用の画面試験が確認する。
		var handler := Callable(ed._height_ui, "_menu_choice").bind(menu.text)
		check(menu.text + "に本体の処理がつながっている", popup.id_pressed.is_connected(handler))
		if not popup.id_pressed.is_connected(handler): continue
		popup.id_pressed.disconnect(handler)
		for i in popup.item_count:
			if popup.is_item_separator(i): continue
			await click(menu.get_global_rect().get_center())
			check("%sの一覧を開く" % menu.text, popup.visible)
			var caption := popup.get_item_text(i)
			var title := "%s → %s" % [menu.text, caption]
			var background_size: bool = menu.text == "レイヤー" and caption in preload("res://scripts/editor/layer_size.gd").MENU and ed.layer_stack.selected == 0
			check(title + " の有効状態", popup.is_item_disabled(i) == background_size)
			if popup.is_item_disabled(i):
				popup.hide()
			elif popup.get_item_submenu_node(i) != null:
				var submenu := popup.get_item_submenu_node(i)
				popup.set_focused_item(i)
				for down in [true, false]:
					var arrow := InputEventKey.new()
					arrow.keycode = KEY_RIGHT
					arrow.pressed = down
					root.push_input(arrow, true)
				await settle()
				check(title + "の子メニューを開く", submenu.visible)
				submenu.hide()
				popup.hide()
			else:
				await choose_item(popup, i, title)
		popup.id_pressed.connect(handler)
	check("メニュー入力の検査中に地図が変わらない", ed.map.to_dict() == original)
	check("11メニューの名前と並び", actual == MENUS)


# アイコンを右クリックし、グループ内の全種類を本当のポップアップから順に選ぶ。
func test_grid() -> void:
	var seen: Array[String] = []
	for button: Button in grid.get_children():
		check("格子のボタンに案Aの画像", button.icon != null and str(button.icon.resource_path).contains("proposals/"))
		var popup: PopupMenu
		for child in button.get_children():
			if child is PopupMenu: popup = child
		check("まとまりの選択肢がある", popup != null)
		if popup == null: continue
		for i in popup.item_count:
			if popup.is_item_separator(i): continue
			if popup.item_count > 1:
				await click(button.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
				check("道具を右クリックして一覧が開く", popup.visible)
				await choose_item(popup, i, "格子から「%s」を選ぶ" % popup.get_item_text(i))
			else:
				await click(button.get_global_rect().get_center())
			var id: String = ed._height_ui.selected_id
			handles[id] = [button, popup, i]
			seen.append(id)
	seen.sort()
	var want := TOOL_IDS.duplicate()
	want.sort()
	check("高さの道具を重複なく選べる", seen == want)


# 初回と同じグループの右クリックから指定の道具を選び直す。
func tool(id: String) -> bool:
	if not handles.has(id):
		check("格子にある道具：" + id, false)
		return false
	var b: Button = handles[id][0]
	var popup: PopupMenu = handles[id][1]
	if popup.item_count > 1:
		await click(b.get_global_rect().get_center(), MOUSE_BUTTON_RIGHT)
		await choose_item(popup, handles[id][2], "道具を選択：" + id)
	else:
		await click(b.get_global_rect().get_center())
	check("道具が有効：" + id, ed._height_ui.selected_id == id)
	await settle()
	return true


# 選択、曖昧選択、描画それぞれの設定を仕様書の順番と照合する。
func test_settings() -> void:
	if await tool("fuzzy"):
		var names := labels(options)
		for word in ["モード", "アンチエイリアス", "境界をぼかす", "ぼかす半径", "しきい値", "何で比べるか", "高さ", "地形", "両方", "置き換え", "加算", "減算", "交差", "斜めもつながりとみなす", "全部の層を見る"]:
			check("ファジー選択の設定：" + word, word in names)
	if await tool("pencil"):
		var names := labels(options)
		var last := -1
		for word in ["モード", "不透明度", "ブラシ", "サイズ"]:
			var i := names.find(word)
			check("描く設定の順番：" + word, i > last)
			last = i
		for unavailable in ["硬さ", "動的特性", "フェード", "散布", "ストローク中の重ね塗り"]:
			check("鉛筆で効かない設定を表示しない：" + unavailable, unavailable not in names)
		var matches := 0
		for button: OptionButton in options.find_children("*", "OptionButton", true, false):
			if item_names(button.get_popup()) == BLENDS: matches += 1
		check("描画モード6種類を選ぶ欄が一つある", matches == 1)
		var cell := Vector2i(18, 12)
		ed.set_view_mode("top")
		ed.look_at_cell(Vector2(cell) + Vector2(0.5, 0.5))
		ed.camera.force_update_scroll()
		await settle()
		var point := cell_pixel(cell)
		root.warp_mouse(point)
		var motion := InputEventMouseMotion.new()
		motion.position = point
		motion.global_position = point
		root.push_input(motion, true)
		await settle()
		check("鉛筆で試す座標はパネルに隠れていない", root.get_visible_rect().has_point(point) and root.gui_get_hovered_control() == null)
		var before: Dictionary = ed.map.to_dict().duplicate(true)
		await click(point)
		check("鉛筆を押すと描画の高さになる", ed.map.h_at(cell) == ed._height_ui.foreground_height)
		ed.undo()
		check("鉛筆の一筆を戻すと地図全体が元どおり", ed.map.to_dict() == before)


# マスの中心をエディターの画面座標に変換する。
func cell_pixel(c: Vector2i) -> Vector2:
	return ed.get_canvas_transform() * ed.to_screen(c.x + 0.5, c.y + 0.5, ed.map.h_at(c))


# 画面倍率を含めた実画素座標を求める。
func sample_pixel(image: Image, c: Vector2i) -> Color:
	var px := Vector2i(cell_pixel(c) * Vector2(image.get_size()) / root.get_visible_rect().size)
	return image.get_pixelv(px)


# 濃さの異なる平地と斜面を用意し、白黒・段彩・陰影が実際に異なる画素を返すことを確認する。
func test_displays() -> void:
	var ids := ["gray", "bands", "shade", "slope", "terrain"]
	var names := ["白黒", "段彩", "陰影", "傾き", "地形の色"]
	check("表示切り替えは5種類", display.item_count == 5)
	if display.item_count != 5: return
	ed.replace_map(ed.BattleMap.blank_dict(48, 40), false)
	var low := Vector2i(21, 18)
	var high := Vector2i(27, 18)
	for y in range(14, 23):
		for x in range(24, 32):
			ed.set_cell(Vector2i(x, y), "", 200, -1)
	ed.flush()
	ed.look_at_cell(Vector2(24, 18))
	var samples := {}
	for i in ids.size():
		check("表示：" + names[i], display.get_item_text(i).begins_with(names[i]))
		await click(display.get_global_rect().get_center())
		await choose_item(display.get_popup(), i, "画面表示を切り替える：" + names[i])
		ed.look_at_cell(Vector2(24, 18))
		ed.camera.force_update_scroll()
		await settle()
		await RenderingServer.frame_post_draw
		check("切り替え先は真上の" + names[i], ed.view_mode == "top" and ed.height_display_mode == ids[i])
		var picture := root.get_texture().get_image()
		samples[ids[i]] = [sample_pixel(picture, low), sample_pixel(picture, high)]
	var dark: Color = samples.gray[0]
	var light: Color = samples.gray[1]
	check("白黒の実画素は無彩色で高い台地ほど明るい", absf(dark.r-dark.g) < 0.015 and absf(light.r-light.b) < 0.015 and light.r > dark.r + 0.1)
	check("段彩の平地と台地は違う色になる", samples.bands[0] != samples.bands[1] and samples.bands != samples.gray)
	check("陰影は白黒表示とも段彩表示とも異なる", samples.shade != samples.gray and samples.shade != samples.bands)


# 実際の地図の道具経路でマスを押し、必要なら終点までドラッグして離す。
func stroke(a: Vector2i, b: Vector2i) -> void:
	ed._hover = a
	ed._begin_stroke()
	ed._hover = b
	ed._end_stroke()


# 格子から既存道具を呼び出し、実地図の高さ・守りが従来どおり更新されることを調べる。
func test_existing_tools() -> void:
	var start := Vector2i(12, 10)
	var end := Vector2i(20, 10)
	ed.brush = 0
	if await tool("brush"):
		var before: int = ed.map.h_at(start)
		stroke(start, start)
		check("ブラシで高さが上がる", ed.map.h_at(start) > before)
	if await tool("ramp"):
		var h = ed.tools[ed.tool_i]
		h.end_h = 28
		stroke(start, end)
		check("坂の終点を指定した高さにする", ed.map.h_at(end) == 28)
	if await tool("terrace"):
		var h = ed.tools[ed.tool_i]
		h.end_h = 44
		h.steps = 2
		stroke(start, end)
		check("段々の途中は平らで終点が上がる", ed.map.h_at(start) == ed.map.h_at(start + Vector2i.RIGHT) and ed.map.h_at(end) == 44)
	if await tool("fix"):
		ed.brush = 2
		ed.set_cell(start, "", 60, -1)
		stroke(start, start)
		check("段差をなおすと単独の高いマスが下がる", ed.map.h_at(start) < 60)
	if await tool("shape"):
		var before: int = ed.map.h_at(start)
		stroke(start, start)
		check("形を作る道具で丘ができる", ed.map.h_at(start) > before)
	ed.set_mode("terrain")
	ed._select_tool(ed._tool_numbers.tool_mask)
	stroke(start, start)
	check("地形の守りを塗るとそのマスが守られる", ed.is_masked(start))
