# 物を作る：フォルダからの一括取り込みと、全部の物の一括検査（逆引き・参照切れ・重なり・見切れ）を確かめる。
extends "res://tests/editor_split_overlays.gd"

const BulkImport := preload("res://scripts/editor/object_bulk_import.gd")
const Audit := preload("res://scripts/editor/object_library_audit.gd")


func _png(path: String, size: Vector2i, body: Rect2i, color := Color("#a06040")) -> void:
	var img := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	img.fill_rect(body, color)
	img.save_png(path)


func _initialize() -> void:
	var work := OS.get_temp_dir().path_join("object-bulk-%d" % OS.get_process_id())
	var src := work.path_join("src")
	DirAccess.make_dir_recursive_absolute(src.path_join("植物"))
	_png(src.path_join("hut.png"), Vector2i(80, 90), Rect2i(8, 10, 64, 70))
	_png(src.path_join("植物/桜の木.png"), Vector2i(40, 60), Rect2i(10, 5, 20, 50), Color("#e8a0c0"))
	_png(src.path_join("lamp.png"), Vector2i(20, 40), Rect2i(8, 0, 4, 40), Color("#303030"))
	var side := FileAccess.open(src.path_join("lamp.json"), FileAccess.WRITE)
	side.store_string(JSON.stringify({"id": "street_lamp_x", "name": "試しの街灯", "foot": [10, 38], "cells": [[0, 0]], "passable": true,
		"light": {"radius": 3}, "footprint_change_index": 3}))
	side.close()
	_png(src.path_join("empty.png"), Vector2i(16, 16), Rect2i(0, 0, 0, 0))
	# 計画（画面なし）
	var entries := BulkImport.scan(src)
	check("PNG を下のフォルダまで探す（4枚）", entries.size() == 4)
	var planned := BulkImport.plan(entries, {})
	var by := {}
	for p in planned: by[p.id] = p
	check("ID：ファイル名・.json の id・日本語名は位置から", by.has("hut") and by.has("street_lamp_x") and by.keys().any(func(k): return String(k).begins_with("obj_")))
	var hut: Dictionary = by.hut.def
	check("余白を切り、足元は下の真ん中", (by.hut.image as Image).get_size() == Vector2i(64, 70) and hut.foot == [32, 69])
	check("幅 64px は 2×2・通れない・置き位置は真ん中", hut.cells.size() == 4 and hut.passable == false and hut.anchor == [1.0, 1.0] and int(hut.height) > 0)
	var tree_id: String = by.keys().filter(func(k): return String(k).begins_with("obj_"))[0]
	check("下のフォルダの名前を分類に、ファイル名を名前に", by[tree_id].def.category == "植物" and by[tree_id].def.name == "桜の木")
	var lamp: Dictionary = by.street_lamp_x.def
	check(".json の欄を重ね、知らない欄（footprint_change_index）も残す", lamp.name == "試しの街灯" and int(lamp.foot[0]) == 10 and int(lamp.foot[1]) == 38 and int(lamp.footprint_change_index) == 3 and lamp.has("light"))
	check(".json に foot があれば余白を切らない", (by.street_lamp_x.image as Image).get_size() == Vector2i(20, 40))
	check("全部透明な絵は取り込まない", planned.any(func(p): return p.action == "skip" and String(p.reason).contains("透明")))
	# 画面から取り込む
	await launch()
	var lib := temp_dir.path_join("objlib")
	DirAccess.make_dir_recursive_absolute(lib.path_join("共通"))
	DirAccess.copy_absolute(ProjectSettings.globalize_path("res://library/共通/library.json"), lib.path_join("共通/library.json"))
	ed.object_library_root = lib
	ed.set_mode("object_maker")
	await settle()
	var maker = ed.object_maker
	maker.plan_bulk_import(src)
	check("取り込みの確かめの窓に件数が出る", maker._bulk_confirm.visible and maker._bulk_confirm.dialog_text.contains("新しく 3"))
	var result: Dictionary = maker.apply_bulk_import()
	await settle()
	check("3つ取り込む", result.added == 3 and result.skipped == 1)
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	check("台帳に入り、絵は世界のフォルダからの相対パス", saved.objects.has("hut") and saved.objects.hut.image == "objects/hut.png"
		and FileAccess.file_exists(lib.path_join("共通/objects/hut.png")))
	check("もとの物も残る", saved.objects.has("house") and saved.objects.has("snowman"))
	# 手で直した欄は取り込み直しても残る
	saved.objects.hut["hp"] = 321
	var f := FileAccess.open(lib.path_join("共通/library.json"), FileAccess.WRITE)
	f.store_string(JSON.stringify(saved))
	f.close()
	maker._load_world("共通")
	maker.plan_bulk_import(src)
	result = maker.apply_bulk_import()
	saved = JSON.parse_string(FileAccess.get_file_as_string(lib.path_join("共通/library.json")))
	check("取り込み直すと更新になり、手で直した体力は残る", result.updated == 3 and int(saved.objects.hut.hp) == 321)
	maker.select_object("hut")
	await settle()
	check("使っている地図の欄（取り込んだ物はなし）", (maker.find_child("ObjectMakerUsage", true, false) as Label).text.contains("なし"))
	maker.select_object("house")
	await settle()
	check("家は使っている地図が出る", not (maker.find_child("ObjectMakerUsage", true, false) as Label).text.contains("なし"))
	# 一括検査
	var audit: Dictionary = maker.run_audit()
	await settle()
	check("検査の窓が出る", maker._audit_window.visible and maker._audit_tree.get_root().get_child_count() == audit.problems.size())
	check("使っていない物を知らせる", audit.problems.any(func(p): return p.id == "hut" and p.level == "info"))
	maker._audit_window.hide()
	# 画面なしの検査：重なり・絵が無い・無い物を置いた地図
	DirAccess.make_dir_recursive_absolute(lib.path_join("zz_other"))
	var other := FileAccess.open(lib.path_join("zz_other/library.json"), FileAccess.WRITE)
	other.store_string(JSON.stringify({"objects": {"hut": {"name": "別の小屋", "cells": [[0, 0]], "image": "objects/none.png"}}}))
	other.close()
	var maps := temp_dir.path_join("maps")
	DirAccess.make_dir_recursive_absolute(maps)
	var mf := FileAccess.open(maps.path_join("t.json"), FileAccess.WRITE)
	mf.store_string(JSON.stringify({"objects": [{"id": "hut", "x": 1, "y": 1}, {"id": "no_such_thing", "x": 2, "y": 2}]}))
	mf.close()
	var r: Dictionary = Audit.run(lib, [maps])
	var has := func(level: String, id: String, text: String) -> bool: return r.problems.any(func(p): return p.level == level and p.id == id and String(p.text).contains(text))
	check("世界をまたいだ ID の重なり", has.call("warn", "hut", "重なって"))
	check("絵のファイルが無い", has.call("error", "hut", "絵のファイルがありません"))
	check("無い物を置いた地図（参照切れ）", has.call("error", "no_such_thing", "無い物"))
	check("逆引き", (r.usage.get("hut", []) as Array).size() == 1)
	check("報告を Markdown にできる", Audit.markdown(r).contains("| 直す | no_such_thing"))
	_remove_tree(work)
	_remove_tree(lib)
	_remove_tree(maps)
	await finish("一括取り込みと一括検査")


func _remove_tree(path: String) -> void:
	var d := DirAccess.open(path)
	if d == null: return
	for f in d.get_files(): DirAccess.remove_absolute(path.path_join(f))
	for sd in d.get_directories(): _remove_tree(path.path_join(sd))
	DirAccess.remove_absolute(path)
