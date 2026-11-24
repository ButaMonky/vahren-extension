# 「地形タイルの取り込みと確認」（TASK-009）の合格の試験。Claude が書いたもの。Codex は変えないこと。
# 実行（画面あり）：<console.exe> --path prototypes/09_strategy --script res://tests/editor_tile_import.gd
# 全部通れば最後に「タイル取り込みの試験：成功 N、失敗 0」と出て、終了コード 0。
# 試験用の世界（library/試験_…）を作り、最後に消す。
extends SceneTree

const TileSheet := preload("res://scripts/tile_sheet.gd")
const TileLibrary := preload("res://scripts/editor/tile_library.gd")
const Library := preload("res://scripts/library.gd")
const TilesetRes := preload("res://scripts/tileset.gd")

var ok := 0
var ng := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


func png(path: String) -> Image:
	return Image.load_from_file(ProjectSettings.globalize_path(path))


func remove_tree(path: String) -> void:
	var real := ProjectSettings.globalize_path(path)
	var d := DirAccess.open(real)
	if d == null:
		return
	for f in d.get_files():
		DirAccess.remove_absolute(real + "/" + f)
	for sub in d.get_directories():
		remove_tree(path + "/" + sub)
	DirAccess.remove_absolute(real)


func _initialize() -> void:
	var world := "試験_%d" % Time.get_ticks_usec()
	var grass := png("res://assets/tiles_iso/grass.png")
	var dirt := png("res://assets/tiles_iso/dirt.png")

	# ---- 絵の検査 ----
	check("ひし形の中か（中心）", TileSheet.inside(16, 8), true)
	check("ひし形の中か（左上の隅）", TileSheet.inside(0, 0), false)
	check("今の草地は問題なし", TileSheet.check(grass), [])
	check("今の水は問題なし", TileSheet.check(png("res://assets/tiles_iso/water.png")), [])
	var small := Image.create_empty(64, 32, false, Image.FORMAT_RGBA8)
	var p1 := TileSheet.check(small)
	check("大きさが違う", [p1.size(), p1[0].begins_with("大きさが違います")], [1, true])
	var outside := grass.duplicate() as Image
	outside.set_pixel(0, 0, Color.RED)
	outside.set_pixel(127, 63, Color.RED)
	check("ひし形の外の色", TileSheet.check(outside).any(func(s): return s.begins_with("ひし形の外に色があります（2 点）")), true)
	var hole := grass.duplicate() as Image
	hole.set_pixel(96 + 16, 48 + 8, Color(0, 0, 0, 0))
	check("15 番の穴", TileSheet.check(hole).any(func(s): return s.begins_with("15 番（全部の角）に透明な穴があります（1 点）")), true)
	var zero := grass.duplicate() as Image
	zero.set_pixel(16, 8, Color.RED)
	check("0 番に色", TileSheet.check(zero).any(func(s): return s.begins_with("0 番")), true)
	var emp := grass.duplicate() as Image
	emp.fill_rect(Rect2i(32 * 2, 0, 32, 16), Color(0, 0, 0, 0))
	check("空の番号", TileSheet.check(emp).any(func(s): return s == "空の番号があります：2"), true)
	check("切り分けは 16 枚", TileSheet.split(grass).size(), 16)
	check("角の番号", TileSheet.corner_bits(func(x, y): return x == 0 and y == 0, 1, 1), 1)
	check("角の番号（右下）", TileSheet.corner_bits(func(x, y): return x == 1 and y == 1, 1, 1), 8)

	# ---- 境目の見本 ----
	var pv := TileSheet.preview(grass, dirt)
	check("見本の大きさ", pv.get_size(), Vector2i(7 * 32, 7 * 16))
	check("見本の真ん中は草", pv.get_pixel(7 * 16, 7 * 8).is_equal_approx(TileSheet.split(grass)[15].get_pixel(16, 8)) or pv.get_pixel(7 * 16, 7 * 8).a > 0.9, true)
	check("見本の外は透明", pv.get_pixel(0, 0).a, 0.0)
	var pv2 := TileSheet.preview(grass, dirt)
	check("見本は毎回同じ", pv.get_data() == pv2.get_data(), true)
	var fc := TileSheet.fall_colors(grass)
	check("落ちる色は 2 つ", [fc.size(), String(fc[0]).begins_with("#")], [2, true])

	# ---- 素材ライブラリ ----
	check("名前の形がだめ", TileLibrary.add_image(world, "Bad-Name", grass) != "", true)
	check("絵がだめなら取り込まない", TileLibrary.add_image(world, "bad", small) != "", true)
	check("足す", TileLibrary.add_image(world, "t_grass", grass, {"name": "試験の草"}), "")
	check("絵のファイルができる", FileAccess.file_exists("%s/tiles/t_grass.png" % TileLibrary.dir_of(world)), true)
	var t: Dictionary = TileLibrary.tiles_of(world).get("t_grass", {})
	check("性質", [t.get("name"), t.get("image"), t.get("liquid"), (t.get("fall", []) as Array).size()], ["試験の草", "tiles/t_grass.png", false, 2])
	check("名前を変える", [TileLibrary.set_field(world, "t_grass", "name", " 草２ "), TileLibrary.tiles_of(world)["t_grass"]["name"]], ["", "草２"])
	check("液体にする", [TileLibrary.set_field(world, "t_grass", "liquid", true), TileLibrary.tiles_of(world)["t_grass"]["liquid"]], ["", true])
	check("重なり順", [TileLibrary.set_field(world, "t_grass", "above", "dirt"), TileLibrary.tiles_of(world)["t_grass"]["above"]], ["", "dirt"])
	check("自分の上はだめ", TileLibrary.set_field(world, "t_grass", "above", "t_grass") != "", true)
	check("描く地形（並べ替え・重なりを除く）", [TileLibrary.set_field(world, "t_grass", "terrains", [" zz ", "aa", "zz", ""]), TileLibrary.tiles_of(world)["t_grass"]["terrains"]], ["", ["aa", "zz"]])
	check("知らない項目はだめ", TileLibrary.set_field(world, "t_grass", "power", 1) != "", true)
	check("無いタイルはだめ", TileLibrary.set_field(world, "none", "name", "x") != "", true)
	check("ファイルを取り込む", TileLibrary.import_png(world, "t_dirt", "res://assets/tiles_iso/dirt.png"), "")
	check("読めないファイル", TileLibrary.import_png(world, "t_x", "res://nothing.png") != "", true)
	var lib_text := FileAccess.get_file_as_string("%s/library.json" % TileLibrary.dir_of(world))
	check("library.json は読める", JSON.parse_string(lib_text) is Dictionary, true)
	check("tiles は名前の順", (JSON.parse_string(lib_text)["tiles"] as Dictionary).keys(), ["t_dirt", "t_grass"])

	# ---- tileset に足す ----
	var loaded := Library.load_tiles().filter(func(e): return e["world"] == world)
	check("読み込み", loaded.map(func(e): return e["id"]), ["t_dirt", "t_grass"])
	var def: Dictionary = DataLoader_json("res://data/tileset.json")
	var merged := Library.tileset_with_tiles(def, loaded)
	var ids: Array = merged["layers"].map(func(l): return l["id"])
	check("元の tileset は変えない", def["layers"].size() + 2, merged["layers"].size())
	check("above の層のすぐ上", ids.find("t_grass"), ids.find("dirt") + 1)
	check("above なしはいちばん上", ids[-1], "t_dirt")
	check("描く地形の割り当て", [merged["terrain_layer"]["aa"], merged["terrain_layer"]["zz"]], ["t_grass", "t_grass"])
	var same := Library.tileset_with_tiles(def, [{"id": "grass", "name": "x", "image": "res://assets/tiles_iso/dirt.png", "liquid": false, "fall": ["#000000", "#000000"], "above": "", "terrains": []}])
	check("同じ id は絵を置き換え、順はそのまま", [same["layers"].size(), same["layers"][def["layers"].map(func(l): return l["id"]).find("grass")]["image"]], [def["layers"].size(), "res://assets/tiles_iso/dirt.png"])
	var ts := TilesetRes.new()
	ts.setup(merged)
	check("同じ名前の地形はその層で描く", ts.layer_of("t_dirt"), ids.find("t_dirt"))
	check("terrains の地形もその層で描く", ts.layer_of("zz"), ids.find("t_grass"))
	check("今の地形は今まで通り", ts.layer_of("grass"), ids.find("grass"))
	check("知らない地形は 0", ts.layer_of("no_such"), 0)

	# ---- エディター ----
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	var tool = null
	for t2 in ed.tools:
		if t2.title == "素材":
			tool = t2
	tool.world = world
	tool.tab = 3
	check("ファイル名から名前", [tool.tile_id_from("C:/x/Deep Water.png"), tool.tile_id_from("/a/1st.png")], ["deep_water", "tile_1st"])
	check("エディターで取り込む", tool.import_tile(ProjectSettings.globalize_path("res://assets/tiles_iso/snow.png"), "t_snow"), "")
	check("取り込んだら選ぶ", tool.selected, "t_snow")
	check("取り込んだらすぐ描ける（tileset を読み直す）", ed.tileset.layer_ids.has("t_snow"), true)
	check("見本の絵", tool.preview_image("t_snow").get_size(), Vector2i(224, 112))
	check("エディターで項目を変える", tool.set_tile("t_snow", "above", "rock"), "")
	check("変えたら順が変わる", ed.tileset.layer_ids.find("t_snow"), ed.tileset.layer_ids.find("rock") + 1)
	ed._select_tool(ed.tools.find(tool))
	for k in 3:
		await process_frame
	check("画面を作っても落ちない", is_instance_valid(ed), true)
	check("消す", tool.remove_tile("t_snow"), "")
	check("消したら描けない", ed.tileset.layer_ids.has("t_snow"), false)
	check("絵のファイルも消える", FileAccess.file_exists("%s/tiles/t_snow.png" % TileLibrary.dir_of(world)), false)
	check("無いものは消せない", tool.remove_tile("t_snow") != "", true)

	remove_tree(TileLibrary.dir_of(world))
	check("試験の世界を片づけた", DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(TileLibrary.dir_of(world))), false)
	print("タイル取り込みの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


func DataLoader_json(path: String) -> Dictionary:
	return JSON.parse_string(FileAccess.get_file_as_string(path))
