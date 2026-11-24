# 「タイルの簡易作成（模様の画像＋型紙）」（TASK-010）の合格の試験。Claude が書いたもの。Codex は変えないこと。
# 実行（画面あり）：<console.exe> --path prototypes/09_strategy --script res://tests/editor_tile_make.gd
# 全部通れば最後に「タイル作成の試験：成功 N、失敗 0」と出て、終了コード 0。
# 試験用の世界（library/試験_…）を作り、最後に消す。
extends SceneTree

const TileSheet := preload("res://scripts/tile_sheet.gd")
const TileLibrary := preload("res://scripts/editor/tile_library.gd")

var ok := 0
var ng := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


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


# 決まった模様（市松に近い 2 色。乱数は使わない）
func pattern(w: int, h: int) -> Image:
	var img := Image.create_empty(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		for x in w:
			img.set_pixel(x, y, Color("#4a9a3a") if (x / 2 + y) % 3 else Color("#7cc75a"))
	return img


func count_color(img: Image, c: Color) -> int:
	var n := 0
	for y in img.get_height():
		for x in img.get_width():
			if img.get_pixel(x, y).is_equal_approx(c):
				n += 1
	return n


func _initialize() -> void:
	var world := "試験_%d" % Time.get_ticks_usec()
	var pat := pattern(12, 7)

	# ---- 型紙 ----
	check("型紙は 4 種類", TileSheet.STENCILS, ["smooth", "rough", "straight", "wavy"])
	check("型紙の名前", TileSheet.STENCIL_NAMES, ["なめらか", "ギザギザ", "まっすぐ", "波"])
	for st in TileSheet.STENCILS:
		check("0 番はどの型紙でも空（%s）" % st, TileSheet.stencil_on(st, 0, 16, 8), false)
		check("15 番はどの型紙でも全部（%s）" % st, TileSheet.stencil_on(st, 15, 16, 8), true)
	check("まっすぐ：左上の角だけなら上の点は入る", TileSheet.stencil_on("straight", 1, 16, 1), true)
	check("まっすぐ：左上の角だけなら下の点は入らない", TileSheet.stencil_on("straight", 1, 16, 14), false)
	check("なめらか：角に近い点", [TileSheet.stencil_on("smooth", 1, 16, 1), TileSheet.stencil_on("smooth", 1, 16, 8)], [true, false])
	check("小さなハッシュは決まった値", [TileSheet.hash01(3, 4, 5) == TileSheet.hash01(3, 4, 5), TileSheet.hash01(3, 4, 5) >= 0.0, TileSheet.hash01(3, 4, 5) <= 1.0], [true, true, true])

	# ---- 作る ----
	var sheets := {}
	for st in TileSheet.STENCILS:
		var s := TileSheet.make(pat, st)
		sheets[st] = s
		check("作った絵は検査に通る（%s）" % st, TileSheet.check(s), [])
		check("大きさ（%s）" % st, s.get_size(), Vector2i(128, 64))
	check("毎回同じ絵", TileSheet.make(pat, "rough").get_data() == sheets["rough"].get_data(), true)
	check("型紙で形が変わる（なめらか と まっすぐ）", sheets["smooth"].get_data() != sheets["straight"].get_data(), true)
	check("型紙で形が変わる（なめらか と ギザギザ）", sheets["smooth"].get_data() != sheets["rough"].get_data(), true)
	check("型紙で形が変わる（なめらか と 波）", sheets["smooth"].get_data() != sheets["wavy"].get_data(), true)
	var full := TileSheet.split(sheets["smooth"])[15]
	check("15 番は模様をくり返す", full.get_pixel(16, 8).is_equal_approx(pat.get_pixel(16 % 12, 8 % 7)), true)
	check("透けない（色は不透明）", full.get_pixel(16, 8).a, 1.0)
	var rim := Color("#203010")
	var r1 := TileSheet.make(pat, "smooth", rim, 1)
	var r2 := TileSheet.make(pat, "smooth", rim, 2)
	var r0 := TileSheet.make(pat, "smooth", Color(0, 0, 0, 0), 2)
	check("縁の色が付く", count_color(TileSheet.split(r1)[5], rim) > 0, true)
	check("縁は太いほど多い", count_color(r2, rim) > count_color(r1, rim), true)
	check("15 番には縁が無い", count_color(TileSheet.split(r2)[15], rim), 0)
	check("透明な縁の色なら縁なし", count_color(r0, rim), 0)
	check("縁があっても検査に通る", TileSheet.check(r2), [])

	# ---- エディター ----
	var path := "user://tile_pattern_%d.png" % Time.get_ticks_usec()
	pat.save_png(ProjectSettings.globalize_path(path))
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	var tool = null
	for t in ed.tools:
		if t.title == "素材":
			tool = t
	tool.world = world
	tool.tab = 3
	check("初期の設定", [tool.make_stencil, tool.make_rim.a, tool.make_rim_w], ["smooth", 0.0, 1])
	tool.make_stencil = "wavy"
	tool.make_rim = rim
	tool.make_rim_w = 1
	check("模様から作る", tool.make_tile(path, "t_made"), "")
	check("作ったら選ぶ", tool.selected, "t_made")
	var saved := Image.load_from_file(ProjectSettings.globalize_path("%s/tiles/t_made.png" % TileLibrary.dir_of(world)))
	saved.convert(Image.FORMAT_RGBA8)
	check("保存した絵は設定どおり", saved.get_data() == TileSheet.make(pat, "wavy", rim, 1).get_data(), true)
	check("すぐ描ける", ed.tileset.layer_ids.has("t_made"), true)
	check("名前を付けないとファイル名から", tool.make_tile(path) == "" and TileLibrary.tiles_of(world).has(tool.tile_id_from(path)), true)
	check("読めない画像", tool.make_tile("user://none.png", "t_none") != "", true)
	check("名前の形がだめ", tool.make_tile(path, "Bad") != "", true)
	ed._select_tool(ed.tools.find(tool))
	for k in 3:
		await process_frame
	check("画面を作っても落ちない", is_instance_valid(ed), true)

	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	remove_tree(TileLibrary.dir_of(world))
	ed.reload_tileset()
	check("試験の世界を片づけた", DirAccess.dir_exists_absolute(ProjectSettings.globalize_path(TileLibrary.dir_of(world))), false)
	print("タイル作成の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
