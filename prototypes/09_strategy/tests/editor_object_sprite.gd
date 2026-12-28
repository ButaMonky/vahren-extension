# 「物を作る」の絵の道具：拡大・背景・兵の目安・状態を並べる・余白を切る・向きごとの絵（戦闘の地図と絵も）。
extends "res://tests/editor_split_overlays.gd"

const BattleMap := preload("res://scripts/battle_map.gd")
const ObjectStates := preload("res://scripts/object_states.gd")


func _initialize() -> void:
	await launch()
	var lib := temp_dir.path_join("objlib_sprite")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("street_lamp")
	await settle()
	# 拡大
	(maker.find_child("ObjectMakerZoomIn", true, false) as Button).pressed.emit()
	check("拡大すると下見が広がる", maker._preview.Z == 4.0)
	for i in 10: maker.sprite_tools.set_zoom(maker.sprite_tools.zoom + 1.0)
	check("拡大は 8 倍まで", maker._preview.Z == 8.0)
	maker.sprite_tools.set_zoom(3.0)
	var bg: OptionButton = maker.find_child("ObjectMakerBackground", true, false)
	bg.select(3)
	bg.item_selected.emit(3)
	check("背景を市松にする", maker.sprite_tools.background == "checker")
	(maker.find_child("ObjectMakerSoldier", true, false) as CheckBox).button_pressed = true
	(maker.find_child("ObjectMakerStrip", true, false) as CheckBox).button_pressed = true
	await settle()
	check("兵の目安と状態の帯を出しても描ける", maker.sprite_tools.show_soldier and maker.sprite_tools.show_strip)
	# 余白を切る（周りに透明な余白をつけた絵を取り込む）
	var src := Image.create_empty(40, 50, false, Image.FORMAT_RGBA8)
	src.fill_rect(Rect2i(10, 8, 16, 30), Color.ORANGE)
	var png := temp_dir.path_join("padded.png")
	src.save_png(png)
	check("絵を取り込む", maker.import_image(png))
	var foot0: Array = maker.draft.foot.duplicate()
	var cut: int = maker.sprite_tools.trim_margins()
	var trimmed := Image.load_from_file(maker.draft.image)
	check("余白を切る（%d 画素）" % cut, cut > 0 and trimmed.get_size() == Vector2i(16, 30))
	check("足元の点も合わせて動く", int(maker.draft.foot[0]) == int(foot0[0]) - 10 and int(maker.draft.foot[1]) == int(foot0[1]) - 8)
	check("切る余白が無ければ何もしない", maker.sprite_tools.trim_margins() == 0)
	# 向きごとの絵
	(maker.find_child("ObjectMakerDirectional", true, false) as CheckBox).button_pressed = true
	await settle()
	check("向きがある物には向きの欄が出る", maker.find_child("ObjectMakerDir_1", true, false) != null)
	maker.draft.cells = [[0, 0], [1, 0], [2, 0]]
	var side := Image.create_empty(20, 44, false, Image.FORMAT_RGBA8)
	side.fill(Color.PURPLE)
	var side_png := temp_dir.path_join("side.png")
	side.save_png(side_png)
	check("向き 1 の絵を取り込む", maker.sprite_tools.import_dir_image(1, side_png) and maker.draft.dirs["1"].image == "objects/street_lamp_D1.png")
	var turn: CheckBox = (maker.find_child("ObjectMakerDir_1", true, false) as Control).find_child("Transpose", true, false)
	turn.button_pressed = true
	check("占めるマスを縦横入れ替える", maker.draft.dirs["1"].cells == [[0, 0], [0, 1], [0, 2]])
	var pick: OptionButton = maker.find_child("ObjectMakerViewDir", true, false)
	pick.select(1)
	pick.item_selected.emit(1)
	var v: Dictionary = maker.state_view("normal")
	check("下見は向き 1 の絵とマス", v.texture != null and v.texture.get_width() == 20 and (v.def.cells as Array)[2] == [0, 2])
	# 季節・時間・天気の絵
	var snow := Image.create_empty(18, 40, false, Image.FORMAT_RGBA8)
	snow.fill(Color.WHITE)
	var snow_png := temp_dir.path_join("snow.png")
	snow.save_png(snow_png)
	check("冬の絵を取り込む", maker.sprite_tools.import_look_image("winter", snow_png) and maker.draft.looks.winter.image == "objects/street_lamp_winter.png")
	pick.select(0)
	pick.item_selected.emit(0)
	var lk: OptionButton = maker.find_child("ObjectMakerViewLook", true, false)
	for i in lk.item_count:
		if lk.get_item_metadata(i) == "winter":
			lk.select(i)
			lk.item_selected.emit(i)
	var lv: Dictionary = maker.state_view("normal")
	check("見え方を冬にすると冬の絵", lv.texture != null and lv.texture.get_width() == 18)
	maker.sprite_tools.look = "night"
	check("夜の絵が無ければふだんの絵", maker.state_view("normal").texture.get_width() != 18)
	var fallen := Image.create_empty(30, 10, false, Image.FORMAT_RGBA8)
	fallen.fill(Color.BROWN)
	var fallen_png := temp_dir.path_join("fallen.png")
	fallen.save_png(fallen_png)
	maker.draft["hp"] = 20   # 壊れる物にする
	maker.sprite_tools.look = "winter"
	check("冬の壊れた絵を取り込む（冬の絵は残る）", maker.sprite_tools.import_look_image("winter", fallen_png, true) and maker.draft.looks.winter.broken.image == "objects/street_lamp_winter_broken.png" and maker.draft.looks.winter.image == "objects/street_lamp_winter.png")
	check("冬の下見で壊れると冬の壊れた絵", maker.state_view("broken").texture != null and maker.state_view("broken").texture.get_width() == 30)
	maker.sprite_tools.look = ""
	check("ふだんの下見で壊れても冬の壊れた絵は使わない", maker.state_view("broken").texture == null or maker.state_view("broken").texture.get_width() != 30)
	# 表示の検査を重ねる・検査の一覧に出る
	var rc: CheckBox = maker.find_child("ObjectMakerRenderCheck", true, false)
	check("表示の検査を重ねる切り替えがある", rc != null)
	if rc != null:
		rc.button_pressed = true
		maker._preview.queue_redraw()
		await settle()
		check("表示の検査を重ねても描ける", maker.sprite_tools.show_render and not maker._preview._used_rects.is_empty())
		rc.button_pressed = false
	var keep_cells: Array = maker.draft.get("cells", [[0, 0]]).duplicate(true)
	var wide_cells: Array = []
	for yy in 4:
		for xx in 4: wide_cells.append([xx, yy])
	maker.draft["cells"] = wide_cells
	var had_passable = maker.draft.get("passable")
	maker.draft["passable"] = false
	check("大きな物は検査の一覧に遮蔽の余裕が出る", maker.current_problems().any(func(p: Dictionary) -> bool: return String(p.text).contains("遮蔽の余裕")))
	maker.draft["cells"] = keep_cells
	if had_passable == null: maker.draft.erase("passable")
	else: maker.draft["passable"] = had_passable
	# 直し方の「直す」：足元の点を絵の下の端に合わせ、一度の元に戻すで戻る
	var foot_before: Variant = (maker.draft.get("foot", [0, 0]) as Array).duplicate()
	var fix := {"level": "warn", "text": "試し", "how": "足元の点を下げる", "patch": {"foot": [int(foot_before[0]), int(foot_before[1]) + 5]}}
	maker._refresh_checks()
	maker.apply_fix(fix)
	check("直すと足元の点が変わる", maker.draft.foot == [int(foot_before[0]), int(foot_before[1]) + 5])
	maker.undo()
	check("元に戻すで戻る", maker.draft.foot == foot_before)
	maker.draft["light"] = {"radius": 3, "height": 900}
	maker._refresh_checks()
	check("直せる知らせに「直す」ボタンと直し方が出る", maker._checks.find_child("ObjectMakerFix", true, false) != null)
	maker.draft.erase("light")
	maker._refresh_checks()
	check("保存できる", maker.save_current())
	# 戦闘の地図：向きの占めるマスと絵
	var def: Dictionary = maker.draft.duplicate(true)
	ObjectStates.load_images(def, lib.path_join("共通"), func(p: String) -> Image: return Image.load_from_file(p))
	check("向きの絵を読み込む", ObjectStates.dir_art(def, 1).size() == 2 and ObjectStates.dir_art(def, 0).is_empty())
	check("冬の壊れた絵を読み込む", ObjectStates.look_state_art(def, "winter", "broken").size() == 2 and (ObjectStates.look_state_art(def, "winter", "burnt")[0] as Image).get_width() == 30 and ObjectStates.look_state_art(def, "", "broken").is_empty())
	var raw := BattleMap.blank_dict(10, 10)
	raw.objects = [{"id": "lamp_test", "x": 2, "y": 2, "dir": 1}, {"id": "lamp_test", "x": 6, "y": 2}]
	var defs: Dictionary = ed.map.object_defs.duplicate()
	def["passable"] = false
	defs["lamp_test"] = def
	var map := BattleMap.new()
	map.setup(raw, ed.map.common_terrain_defs, ed.map.rules, defs)
	check("向き 1 は縦に 3 マス", map.object_cells(map.objects[0]) == [Vector2i(2, 2), Vector2i(2, 3), Vector2i(2, 4)] and map.blocked[map.idx(Vector2i(2, 4))] == 1)
	check("向き 0 は横に 3 マス", map.object_cells(map.objects[1]) == [Vector2i(6, 2), Vector2i(7, 2), Vector2i(8, 2)])
	await finish("物の絵の道具")
