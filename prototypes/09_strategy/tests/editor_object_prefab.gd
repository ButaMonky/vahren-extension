# 組み物（プレハブ）：選んだ物を名前つきで保存し、別の場所へ置く・回す・地面ごと写す・消すを確かめる。
extends "res://tests/editor_split_overlays.gd"

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.replace_map(ed.BattleMap.blank_dict(40, 32), false)
	ed.set_mode("object")
	await settle()
	var wb = ed._height_ui
	var tool = ed.tools[ed._tool_numbers.tool_object]
	# 見張り台：石の城壁3つ（東西）＋上に旗、ひとつ北に階段（北向き）
	ed.begin_edit()
	ed.place_object_line("wall_stone", [Vector2i(5, 5), Vector2i(6, 5), Vector2i(7, 5)] as Array[Vector2i], 12, 0)
	ed.place_object_line("flag_blue", [Vector2i(6, 5)] as Array[Vector2i], -1, 0)
	ed.place_object_line("stairs_stone", [Vector2i(5, 6)] as Array[Vector2i], 6, 3)
	ed.place_object_line("tree_round", [Vector2i(20, 20)] as Array[Vector2i], -1, 0)
	ed.set_cell(Vector2i(7, 6), "", 10, -1)
	ed.end_edit("下ごしらえ")
	await settle()
	var before := ed.map.objects.size()
	wb.select_tool("object_select")
	await settle()
	check("物を選ぶに組み物の欄", ed.find_child("PrefabMake", true, false) != null)
	tool.object_selection.sync(ed)
	for k in ed.map.objects.size():
		if ed.map.objects[k].id != "tree_round": tool.object_selection.selected.append(k)
	check("名前が無いと作らない", tool.make_prefab("", false) == "")
	var id: String = tool.make_prefab("見張り台", true)
	check("組み物を作れる（%s）" % id, id != "")
	var saved = JSON.parse_string(FileAccess.get_file_as_string(temp_dir.path_join("library/共通/prefabs.json")))
	var rec: Dictionary = saved.prefabs[id]
	check("保存：名前・物5個・大きさ3×2", rec.name == "見張り台" and rec.objects.size() == 5 and int(rec.size[0]) == 3 and int(rec.size[1]) == 2)
	check("保存：選ばなかった木は入らない", rec.objects.all(func(o): return o.id != "tree_round"))
	check("保存：地面を含める", rec.has("tiles") and rec.tiles.size() == 6)
	# 置く道具
	wb.select_tool("object_prefab")
	await settle()
	check("組み物を置く道具になる", tool.mode == tool.Mode.PREFAB and wb.selected_id == "object_prefab")
	var list: ItemList = ed.find_child("PrefabList", true, false)
	check("一覧に出る", list != null and list.item_count == 1 and list.get_item_text(0).begins_with("見張り台"))
	check("置く組み物が選ばれている", tool.prefab.current == id)
	var n: int = tool.place_prefab(Vector2i(20, 10))
	check("置ける（%d 個）" % n, n == 5 and ed.map.objects.size() == before + 5)
	var placed_group := String(ed.map.objects[before].get("group", ""))
	check("置いた組み物は一組になる（%s）" % placed_group, placed_group.begins_with(id) and ed.map.objects.slice(before).all(func(o): return o.get("group", "") == placed_group))
	var flag_ok := false
	var stairs_dir := -1
	for ob in ed.map.objects:
		if ob.id == "flag_blue" and int(ob.x) == 21 and int(ob.y) == 10 and int(ob.base) == 12: flag_ok = true
		if ob.id == "stairs_stone" and int(ob.x) == 20 and int(ob.y) == 11: stairs_dir = int(ob.dir)
	check("旗は城壁の上に載る", flag_ok)
	check("階段の向きも同じ（北）", stairs_dir == 3)
	ed.undo()
	check("元に戻すは1回", ed.map.objects.size() == before)
	# 右に回す：3×2 → 2×3。階段の向きも回る
	tool.prefab.rotate()
	n = tool.place_prefab(Vector2i(30, 20))
	var rotated_cells := []
	var rot_stairs := -1
	for ob in ed.map.objects.slice(before):
		rotated_cells.append(Vector2i(int(ob.x), int(ob.y)))
		if ob.id == "stairs_stone": rot_stairs = int(ob.dir)
	check("回して置ける（%d 個）" % n, n == 5)
	check("回すと縦に並ぶ", rotated_cells.has(Vector2i(31, 20)) and rotated_cells.has(Vector2i(31, 22)))
	check("階段の向きも回る（北→東）", rot_stairs == 0)
	ed.undo()
	tool.prefab.choose(id)
	# 重なる所は飛ばす
	var r: Array = tool.prefab.place(ed, Vector2i(5, 5))
	check("同じ場所には重ねない（置けた %d・見送り %d）" % [r[0], r[1]], r[0] == 0 and r[1] == 5)
	ed.undo()
	# 地面ごと写す：高さ10の所は、基準のマスの高さ＋差
	tool.prefab.with_ground = true
	ed.begin_edit()
	ed.set_cell(Vector2i(10, 20), "", 4, -1)
	ed.end_edit("土台")
	var diff: int = tool.prefab.clip.tiles[Vector2i(2, 1)][1]
	var base_h: int = ed.map.heights[ed.map.idx(Vector2i(10, 20))]
	tool.place_prefab(Vector2i(10, 20))
	var got: int = ed.map.heights[ed.map.idx(Vector2i(12, 21))]
	check("地面の高さも写す（基準 %d＋差 %d → %d）" % [base_h, diff, got], diff > 0 and got == base_h + diff)
	tool.prefab.with_ground = false
	# 名前を変える・消す
	check("名前を変えられる", tool.prefab.rename(id, "物見やぐら") and tool.prefab.prefabs[id].name == "物見やぐら")
	# 一覧：小さな絵・分類・絞り込み
	check("分類が無ければ「分類なし」", tool.prefab.category_of(id) == tool.prefab.NO_CATEGORY)
	check("分類を付けられる", tool.prefab.set_category(id, "見張り") and tool.prefab.category_of(id) == "見張り" and tool.prefab.categories() == ["見張り"])
	var thumb: Texture2D = tool.prefab.thumbnail(id, func(i: String) -> Image: return ed.object_image(i), func(i: String) -> Vector2: return ed.object_foot(i))
	check("小さな絵を作る（%s）" % (str(thumb.get_size()) if thumb else "なし"), thumb != null and thumb.get_width() <= 64 and thumb.get_height() <= 48)
	check("分類で絞る", tool.prefab.filtered("見張り", "") == [id] and tool.prefab.filtered("露店", "").is_empty())
	check("言葉で絞る（名前・中の物の ID）", tool.prefab.filtered("", "物見") == [id] and tool.prefab.filtered("", "stairs") == [id] and tool.prefab.filtered("", "存在しない").is_empty())
	tool._choose_mode(tool.Mode.PREFAB)
	await process_frame
	var plist: ItemList = ed.find_child("PrefabList", true, false)
	check("一覧に小さな絵と分類が出る", plist != null and plist.item_count == 1 and plist.get_item_icon(0) != null and plist.get_item_text(0).contains("見張り"))
	var search: LineEdit = ed.find_child("PrefabSearch", true, false)
	search.text_changed.emit("ない名前")
	check("探す言葉で一覧が絞られる", plist.item_count == 0)
	search.text_changed.emit("")
	tool.prefab.reload()
	check("読み直しても残る", tool.prefab.prefabs.has(id) and tool.prefab.prefabs[id].name == "物見やぐら")
	check("消せる", tool.prefab.remove(id) and tool.prefab.prefabs.is_empty())
	if OS.get_environment("SHOT") != "":
		ed.set_view_mode("iso")
		for i in 10: await process_frame
		root.get_viewport().get_texture().get_image().save_png("/tmp/shot_prefab.png")
	finish("組み物")
