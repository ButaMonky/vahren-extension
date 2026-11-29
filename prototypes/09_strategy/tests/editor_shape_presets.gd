# TASK-041。組み込みの見本・自分の形の保存と、地図エディターからの選択を確かめる。
# 保存先はエディターの生成前に試験専用に切り替え、実際の地図で棚田の高さを測る。
extends SceneTree

const PresetsPath := "res://scripts/editor/shape_presets.gd"
const BuiltinsPath := "res://data/editor/shape_presets.json"
const DefaultPath := "user://shape_presets.json"
const CurveModel := preload("res://scripts/editor/shape_curve.gd")
const CurveEdit := preload("res://scripts/editor/curve_edit.gd")
const EXAMPLES := {
	"なだらかな丘": ["revolve", 12, 24, "max", 1, "hill"],
	"とがった山": ["revolve", 10, 40, "max", 1, "peak"],
	"台地": ["revolve", 14, 20, "max", 1, "plateau"],
	"すり鉢": ["revolve", 10, -16, "min", 1, "hill"],
	"土手": ["sweep", 3, 10, "max", 1, "bank"],
	"棚田": ["revolve", 16, 30, "max", 6, "steps"],
	"画面端からの丘": ["edge", 1, 40, "max", 1, "hill"],
}
const UI_NAME := "QA041"

var ed
var tool
var presets
var ok := 0
var ng := 0


# 比べた内容と、失敗したときの実測値を記録する。
func check(label: String, got, expected) -> void:
	if got == expected:
		ok += 1
		print("OK ", label)
	else:
		ng += 1
		print("NG ", label, "　結果=", got, "　期待=", expected)


# 部品の作り直し・表示位置の更新を待つ。
func settle() -> void:
	for i in 3:
		await process_frame


# 通常の保存ファイルの有無と内容・更新時刻を読み取り専用で控える。
func default_file_state() -> Array:
	if not FileAccess.file_exists(DefaultPath):
		return [false]
	return [true, FileAccess.get_sha256(DefaultPath), FileAccess.get_modified_time(DefaultPath)]


# 6・9：自分の保存先を切り離してからエディターを開き、終了時に後片付けする。
func _initialize() -> void:
	check("形の保存を読み込める", ResourceLoader.exists(PresetsPath), true)
	if ResourceLoader.exists(PresetsPath):
		presets = load(PresetsPath)
		var previous: String = presets.user_path
		check("通常の保存先", previous, DefaultPath)
		var initial := default_file_state()
		var path := "user://test_shape_presets_%d_%d.json" % [OS.get_process_id(), Time.get_ticks_usec()]
		check("一時保存先は未使用", FileAccess.file_exists(path), false)
		presets.user_path = path
		await settle()
		root.mode = Window.MODE_WINDOWED
		root.borderless = true
		await settle()
		root.size = Vector2i(1920, 1080)
		var mouse_before := root.get_mouse_position()
		ed = load("res://scenes/editor.tscn").instantiate()
		root.add_child(ed)
		await settle()
		for item in ed.tools:
			if item.title == "形を作る":
				tool = item
		check("形を作る道具を読み込める", tool != null, true)
		if tool != null:
			test_data()
			await test_screen()
		root.warp_mouse(mouse_before)
		ed.queue_free()
		await settle()
		check("地図と画面部品を解放する", is_instance_valid(ed), false)
		if FileAccess.file_exists(path):
			check("自分の一時ファイルを消す", DirAccess.remove_absolute(ProjectSettings.globalize_path(path)), OK)
		check("一時ファイルが残らない", FileAccess.file_exists(path), false)
		presets.user_path = previous
		check("通常の保存ファイルの状態を保つ", default_file_state(), initial)
	print("形の保存の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


# JSON ファイルを直接読み、実際に保存された形式を確認できるようにする。
func read_document(path: String) -> Dictionary:
	if FileAccess.file_exists(path):
		var decoded = JSON.parse_string(FileAccess.get_file_as_string(path))
		if decoded is Dictionary:
			return decoded
	return {}


# 刻みは実際に地図へ書き込む高さの道具から読む。
func settings() -> Array:
	return [tool.kind, tool.radius, tool.height, tool.mode, ed.tools[1].snap_step]


# JSON の数値には整数型の区別がないため、読み戻した項目ごとに値を判定する。
func same_preset(actual: Variant, expected: Dictionary) -> bool:
	if not actual is Dictionary or not actual.has_all(expected.keys()):
		return false
	for field in expected:
		if actual[field] != expected[field]:
			return false
	return true


# 1～5：見本の仕様値と、独自の設定・制御点を保存してから戻した値を照合する。
func test_data() -> void:
	var names := EXAMPLES.keys()
	names.sort()
	var builtins := read_document(BuiltinsPath)
	check("組み込みファイルの形式と版", [builtins.get("format"), builtins.get("version")], ["vahren-shape-presets", 1.0])
	var builtin_names: Array = builtins.get("presets", {}).keys()
	builtin_names.sort()
	check("組み込みファイルの七つの名前", builtin_names, names)
	var all: Dictionary = presets.load_all()
	check("七つの見本を文字順で返す", all.keys(), names)
	for title: String in names:
		check(title + "は組み込み", presets.is_builtin(title), true)
		if not all.has(title):
			continue
		var values: Array = EXAMPLES[title]
		presets.apply(tool, all[title])
		check(title + "の種類・半径・高さ・混ぜ方・刻み", settings(), values.slice(0, 5))
		check(title + "の制御点と左右の傾き", tool.shape.to_points(), CurveModel.preset(values[5]).to_points())
	var points := [[0, 0.75, 0, -0.5, "smooth"], [0.25, 0.5, -0.75, -0.25, "smooth"], [1, 0, 0, 0, "corner"]]
	tool.shape = CurveModel.from_points(points)
	var custom_points: Array = tool.shape.to_points()
	tool.kind = "sweep"
	tool.radius = 19
	tool.height = -13
	tool.mode = "add"
	ed.tools[1].snap_step = 3
	var custom := ["sweep", 19, -13, "add", 3]
	var saved: Dictionary = presets.from_tool(tool)
	check("道具から得た五つの値", [saved.get("kind"), saved.get("radius"), saved.get("height"), saved.get("mode"), saved.get("snap_step")], custom)
	check("道具から得た点と接線", saved.get("curve"), custom_points)
	var own := "試験の土手"
	check("自分の名前は組み込みの対象外", presets.is_builtin(own), false)
	check("空の名前には理由を返す", String(presets.save_user("", saved)).is_empty(), false)
	check("空の名前は一覧に入らない", presets.load_all().has(""), false)
	check("自分の形の保存が成功する", presets.save_user(own, saved), "")
	check("一時ファイルを使って保存した", FileAccess.file_exists(presets.user_path), true)
	var disk := read_document(presets.user_path)
	check("一時ファイルの形式と版", [disk.get("format"), disk.get("version")], ["vahren-shape-presets", 1.0])
	check("一時ファイルに書いた自分の形", same_preset(disk.get("presets", {}).get(own), saved), true)
	var merged: Dictionary = presets.load_all()
	var combined := names.duplicate()
	combined.append(own)
	combined.sort()
	check("組み込みと自分の形を合わせても文字順", merged.keys(), combined)
	if merged.has(own) and all.has("棚田"):
		presets.apply(tool, all["棚田"])
		presets.apply(tool, merged[own])
		check("保存して読み戻した五つの値", settings(), custom)
		check("保存して読み戻した制御点と接線", tool.shape.to_points(), custom_points)
	check("自分の形は削除できる", presets.remove_user(own), "")
	check("削除した自分の形は一覧から消える", presets.load_all().has(own), false)
	var hill := "なだらかな丘"
	check("見本と同じ名前でも自分用に保存", presets.save_user(hill, saved), "")
	check("同じ名前は自分の形を優先", same_preset(presets.load_all().get(hill), saved), true)
	check("同名の自分の形を削除できる", presets.remove_user(hill), "")
	check("同名の自分の形を消すと見本が戻る", presets.load_all().get(hill), all.get(hill))
	check("見本だけの削除は理由を返す", String(presets.remove_user(hill)).is_empty(), false)
	check("見本だけの削除後も七つすべてが残る", presets.load_all(), all)


# 左ボタン操作をエディターのウィンドウへ渡す。
func click(pixel: Vector2) -> void:
	root.warp_mouse(pixel)
	var move := InputEventMouseMotion.new()
	move.position = pixel
	move.global_position = pixel
	root.push_input(move, true)
	await settle()
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.position = pixel
		event.global_position = pixel
		event.button_index = MOUSE_BUTTON_LEFT
		event.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		event.pressed = down
		root.push_input(event, true)
	await settle()


# 入力欄への文字と道具のキーを、通常のキーの押下・解放として送る。
func keypress(code: Key, character := 0) -> void:
	for down in [true, false]:
		var event := InputEventKey.new()
		event.keycode = code
		event.physical_keycode = code
		event.unicode = character if down else 0
		event.pressed = down
		root.push_input(event, true)


# 上の帯に表示された選択肢を表示順で返す。
func options(select: OptionButton) -> Array:
	var titles := []
	for i in select.item_count:
		titles.append(select.get_item_text(i))
	return titles


# 見本の選択で部品が作り直されるため、現在の帯から毎回見つける。
func shape_selector() -> OptionButton:
	var bar: Control = ed.find_child("QuickBar", true, false)
	for item: OptionButton in bar.find_children("*", "OptionButton", true, false):
		if item.is_visible_in_tree() and options(item).has("棚田"):
			return item
	return null


# 実際にボタンを開き、表示中のメニュー上で指定した項目を決定する。
func choose(title: String) -> bool:
	var select := shape_selector()
	if select == null:
		return false
	var index := options(select).find(title)
	if index < 0:
		return false
	var popup := select.get_popup()
	await click(select.get_global_rect().get_center())
	if not popup.visible:
		return false
	var row_center := Vector2(popup.size.x * 0.5, popup.size.y * (index + 0.5) / popup.item_count)
	await click(Vector2(popup.position) + row_center)
	return select.selected == index and not popup.visible


# 表示中の下の窓からカーブを取り出す。
func curve_panel() -> Control:
	var dock: Control = ed.find_child("BottomDock", true, false)
	for child: Control in dock.find_children("*", "Control", true, false):
		if child.get_script() == CurveEdit and child.is_visible_in_tree():
			return child
	return null


# 表示中のカーブの実画素を控え、設定後に再描画されたことを確かめる。
func curve_pixels(panel: Control) -> PackedByteArray:
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_region(Rect2i(panel.get_global_rect())).get_data()


# 詳細欄の「形の保存」を現在の画面から探す。
func save_section() -> FoldableContainer:
	var inspector: Control = ed.find_child("HeightOptions", true, false)
	for fold: FoldableContainer in inspector.find_children("*", "FoldableContainer", true, false):
		if fold.is_visible_in_tree() and fold.title == "形の保存":
			return fold
	return null


# 実際のボタンを文字から特定する。
func named_button(section: Control, title: String) -> Button:
	for child: Button in section.find_children("*", "Button", true, false):
		if child.is_visible_in_tree() and child.text == title:
			return child
	return null


# 7：帯の左端に名前順の見本が並び、選んだ見本で編集窓の描画まで変わる。
func test_screen() -> void:
	var data: Dictionary = ed.BattleMap.blank_dict(40, 40)
	for y in 40:
		data.height[y] = "00".repeat(40)
	ed._open_dict(data)
	ed.look_at_cell(Vector2(20.5, 20.5))
	ed.camera.force_update_scroll()
	keypress(KEY_J)
	await settle()
	var select := shape_selector()
	check("形の道具を画面から選択", ed.tools[ed.tool_i], tool)
	check("帯に見本の選択がある", select != null, true)
	if select == null:
		return
	var controls := []
	for child in select.get_parent().get_children():
		if child is Control and child.is_visible_in_tree():
			controls.append(child)
	var leftmost: bool = controls.size() >= 2 and controls[0] is Label and controls[0].text == "形" and controls[1] == select
	check("左端は形の見出しと選択", leftmost, true)
	var names := EXAMPLES.keys()
	names.sort()
	var menu := options(select)
	var available := []
	for title in menu:
		if title in names:
			available.append(title)
	check("見本の選択に七つ以上", menu.size() >= 7, true)
	check("選択には七つの名前が文字順に並ぶ", available, names)
	check("表示した一覧からとがった山を選べる", await choose("とがった山"), true)
	check("とがった山の五つの設定を反映", settings(), EXAMPLES["とがった山"].slice(0, 5))
	var curve = curve_panel()
	check("下の窓にカーブを表示", curve != null, true)
	if curve == null:
		return
	check("下の窓に山の制御点と接線を反映", curve.shape.to_points(), CurveModel.preset("peak").to_points())
	var before := await curve_pixels(curve)
	check("表示した一覧から棚田を選べる", await choose("棚田"), true)
	check("棚田の五つの設定を反映", settings(), EXAMPLES["棚田"].slice(0, 5))
	curve = curve_panel()
	check("棚田でもカーブの窓を表示", curve != null, true)
	if curve == null:
		return
	check("下の窓に棚田の制御点と接線を反映", curve.shape.to_points(), CurveModel.preset("steps").to_points())
	var after := await curve_pixels(curve)
	check("山から棚田への変更でカーブの実画素が変わる", after != before, true)
	await test_terraces()
	await test_save_buttons()


# 8：棚田を平地の中央に描き、実際に書き込まれた各段と地図全体の刻みを測る。
func test_terraces() -> void:
	var center := Vector2i(20, 20)
	var pixel: Vector2 = ed.get_canvas_transform() * ed.to_screen(20.5, 20.5, ed.view.renderer.ground_at(20.5, 20.5))
	await click(pixel)
	var levels := {}
	var multiples := true
	for h in ed.map.heights:
		levels[h] = true
		multiples = multiples and h % 6 == 0
	var samples := []
	for x in [0, 5, 9, 13, 17]:
		samples.append(ed.map.h_at(center + Vector2i(x, 0)))
	check("棚田を描くと中心から外へ段を下り、円外は平地", samples, [30, 18, 12, 0, 0])
	check("全マスの高さが六の倍数", multiples, true)
	check("棚田には四種類以上の高さ", levels.size() >= 4, true)


func reveal(control: Control) -> void:
	var parent := control.get_parent_control()
	while parent and not parent is ScrollContainer:
		parent = parent.get_parent_control()
	if parent:
		(parent as ScrollContainer).ensure_control_visible(control)
		await settle()


# 名前を入力して保存し、自作の形を選び直してから削除する。
func test_save_buttons() -> void:
	var fold := save_section()
	check("高さの左の詳細欄に形の保存を表示", fold != null, true)
	if fold == null:
		return
	if fold.folded:
		await reveal(fold)
		await click(fold.get_global_rect().position + Vector2(20, 12))
	var entries := fold.find_children("*", "LineEdit", true, false)
	var save := named_button(fold, "今の設定を保存")
	check("名前の入力と保存ボタンを表示", not entries.is_empty() and save != null, true)
	if entries.is_empty() or save == null:
		return
	var entry: LineEdit = entries[0]
	await reveal(entry)
	await click(entry.get_global_rect().get_center())
	check("スクロール後の名前欄に入力フォーカスがある", entry.has_focus(), true)
	if not entry.has_focus(): return
	entry.select_all()
	for i in UI_NAME.length():
		keypress(UI_NAME.unicode_at(i) as Key, UI_NAME.unicode_at(i))
	await settle()
	check("名前を入力欄に入力できる", entry.text, UI_NAME)
	await reveal(save)
	await click(save.get_global_rect().get_center())
	var book: Dictionary = read_document(presets.user_path).get("presets", {})
	check("保存ボタンから書き込んだ設定とカーブ", same_preset(book.get(UI_NAME), presets.from_tool(tool)), true)
	check("ほかの見本に切り替えられる", await choose("とがった山"), true)
	check("保存した形を帯で選び直せる", await choose(UI_NAME), true)
	check("帯で選び直した棚田の設定", settings(), EXAMPLES["棚田"].slice(0, 5))
	check("帯で選び直した棚田のカーブ", tool.shape.to_points(), CurveModel.preset("steps").to_points())
	fold = save_section()
	var remove := named_button(fold, "消す（自分の形だけ）") if fold != null else null
	check("自分の形の削除ボタンを表示", remove != null, true)
	if remove == null:
		return
	# 高さの四角が広がった後も、スクロールして利用者が見える位置で押す。
	await reveal(remove)
	await click(remove.get_global_rect().get_center())
	check("削除ボタンで一時ファイルから消える", read_document(presets.user_path).get("presets", {}).has(UI_NAME), false)
	var select := shape_selector()
	check("削除ボタンで帯から消える", select != null and not options(select).has(UI_NAME), true)
	check("削除しても組み込みの棚田が残る", select != null and options(select).has("棚田"), true)
