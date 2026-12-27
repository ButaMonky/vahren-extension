# 「物を作る」：格子のシートを分けてコマ送りの素材にする（台帳に書き、読むと横一列のコマになる）。
extends "res://tests/editor_split_overlays.gd"

const Manage := preload("res://scripts/editor/object_maker_library.gd")
const Library := preload("res://scripts/library.gd")
const MapAnimClip := preload("res://scripts/map_anim_clip.gd")


func _initialize() -> void:
	await launch()
	# 3×2 の升に色を塗ったシート（升は 8×6）。5 コマだけ使う
	var sheet := Image.create_empty(24, 12, false, Image.FORMAT_RGBA8)
	var colors := [Color.RED, Color.GREEN, Color.BLUE, Color.YELLOW, Color.CYAN, Color.MAGENTA]
	for i in 6: sheet.fill_rect(Rect2i((i % 3) * 8, (i / 3) * 6, 8, 6), colors[i])
	var strip := Library.split_grid(sheet, 3, 2, 5)
	check("格子を横一列に並べ直す", strip != null and strip.get_size() == Vector2i(40, 6))
	check("左上から読む順（2段目の1番目が4コマ目）", strip != null and strip.get_pixel(3 * 8 + 1, 1).is_equal_approx(Color.YELLOW) and strip.get_pixel(4 * 8 + 1, 1).is_equal_approx(Color.CYAN))
	check("段の数を書かなくてもコマの数から決める", Library.split_grid(sheet, 3, 0, 5).get_size() == Vector2i(40, 6))
	var lib := temp_dir.path_join("objlib_sheet")
	Manage.CFG = temp_dir.path_join("object_maker.cfg")
	Manage.BACKUPS = temp_dir.path_join("backups")
	Manage.RECOVERY = temp_dir.path_join("recovery.json")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	var src := temp_dir.path_join("grid.png")
	sheet.save_png(src)
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.select_object("tent_red")
	check("壊れる動きの横に分けるボタン", maker.find_child("ObjectMakerSheetSplit", true, false) != null)
	maker.sheet_tools.open()
	await settle()
	check("素材の ID は開いている物から", (maker.sheet_tools.fields.id as LineEdit).text == "tent_red_anim")
	maker.sheet_tools.choose(src)
	check("選ぶと分けた下見が出る", maker.sheet_tools.preview.texture != null)
	maker.sheet_tools.dialog.hide()
	check("ID がおかしいと作らない", maker.sheet_tools.register(src, "変な id", 3, 2, 5, 10) != "")
	check("シートを素材にする", maker.sheet_tools.register(src, "test_grid_anim", 3, 2, 5, 10) == "")
	var rec: Dictionary = Library.load_world("共通", lib).get("anims", {}).get("test_grid_anim", {})
	check("台帳に升の数とコマの数を書く", rec.get("columns") == 3 and rec.get("rows") == 2 and int(rec.get("frames", 0)) == 5 and is_equal_approx(float(rec.get("fps", 0)), 10.0))
	var art := Library._read_anim(rec, "共通", lib)
	check("読むと横一列の5コマ", not art.is_empty() and int(art.frames) == 5 and (art._img as Image).get_size() == Vector2i(40, 6))
	var clip := MapAnimClip.from_art(art)
	check("コマ送りとして使える（コマの大きさ 8×6）", (clip.frames as Array).size() == 5 and (clip.frames[0] as AtlasTexture).region.size == Vector2(8, 6))
	check("前の台帳を控える", Manage.backups(lib, "共通").size() >= 1)
	finish("シートを分ける")
