# 広葉樹の見本を、従来の配置木と同じ町・同じカメラで検査する。
# -- 出力フォルダを付けた画面ありの実行では、斜めの編集画面と戦闘の比較画像も書き出す。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Tileset := preload("res://scripts/tileset.gd")
const Map := preload("res://scripts/battle_map.gd")
const Editor := preload("res://scripts/editor/editor_main.gd")
const LEGACY := "tree_round"
const NEW_TREE := "deciduous_tree_candidate"
const TOWN := "res://data/maps/town_workshop.json"
const CAMERA_CELL := Vector2(16, 11)
const CROP := Rect2i(620, 255, 680, 485)

var _passed := 0
var _failed := 0


# オートロードを読み込んでから素材と画面を使う。
func _initialize() -> void:
	call_deferred("_run")


# 実行中の複製だけ木を変え、元の地図との差を確かめる。
func _run() -> void:
	var data := Loader.load_all({"map": TOWN, "squads": []})
	var defs: Dictionary = data.objects
	if not _check(defs.has(NEW_TREE), "独立した見本を通常の素材ライブラリから読み込む"):
		_finish()
		return
	var before: Dictionary = defs[LEGACY]
	var after: Dictionary = defs[NEW_TREE]
	var sprite := Tileset.load_png(after.image)
	var legacy: Image = before._img
	_check(sprite.get_size() == Vector2i(32, 40) and sprite.get_size() == legacy.get_size(),
		"従来の配置木と同じ32×40ドット")
	var foot := Vector2i(int(after.foot[0]), int(after.foot[1]))
	_check(foot == Vector2i(int(before.foot[0]), int(before.foot[1])) and foot == Vector2i(16, 37)
		and sprite.get_pixelv(foot).a == 1.0,
		"幹の根元が従来の足元16・37と一致")
	_check(after.cells == before.cells and after.passable == before.passable and not after.has("block")
		and not after.has("hp"), "通行できる1マスの固定画像として読み込む")
	var partial := false
	for y in sprite.get_height():
		for x in sprite.get_width():
			partial = partial or sprite.get_pixel(x, y).a not in [0.0, 1.0]
	_check(not partial and sprite.get_pixel(0, 0).a == 0.0 and sprite.get_data() != legacy.get_data(),
		"背景は透過し、従来の絵と異なる")
	var original: Dictionary = data.map
	var candidate := original.duplicate(true)
	var count := 0
	for ob: Dictionary in candidate.objects:
		if ob.id == LEGACY:
			ob.id = NEW_TREE
			count += 1
	var a := Map.new()
	a.setup(original, data.terrains, data.rules, defs)
	var b := Map.new()
	b.setup(candidate, data.terrains, data.rules, defs)
	var matched := 0
	for i in a.objects.size():
		if a.objects[i].id == LEGACY:
			matched += int(b.objects[i].id == NEW_TREE and a.object_cells(a.objects[i]) == b.object_cells(b.objects[i])
				and a.objects[i].base == b.objects[i].base)
	_check(count > 0 and matched == count and a.objects.size() == b.objects.size()
		and a.blocked == b.blocked and a.obj_walk == b.obj_walk, "同じ町で高さ・全配置・歩行判定が一致")
	_check(Loader.load_json(TOWN) == original, "同梱地図の内容を保つ")
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1920, 1080)
		var args := OS.get_cmdline_user_args()
		await _editor_preview(original, candidate, args[0] if not args.is_empty() else "")
		await _battle_preview(original, candidate, args[0] if not args.is_empty() else "")
	_finish()


# 実際のマップエディターを同じ地点・1倍で描画し、真上の配置表示も比べる。
func _editor_preview(original: Dictionary, candidate: Dictionary, out: String) -> void:
	var editor := Editor.new()
	root.add_child(editor)
	await process_frame
	editor.split_view.set_enabled(false)
	editor.set_mode("object")
	var iso: Array[Image] = []
	var top: Array[Image] = []
	var poses: Array[Array] = []
	for current in [original, candidate]:
		editor.replace_map(current, false)
		editor.dirty = false
		editor.minimap.hide()
		editor._overlay.hide()
		for kind in ["iso", "top"]:
			editor.set_view_mode(kind)
			editor.set_zoom_scale(1.0)
			editor.look_at_cell(CAMERA_CELL)
			editor._hover = Vector2i(-1, -1)
			if kind == "iso":
				poses.append([editor.camera.position, editor.camera.zoom])
				iso.append(await _crop_after_draw())
			else:
				top.append(await _crop_after_draw())
	_check(poses[0] == poses[1] and poses[0][1] == Vector2.ONE and iso[0].get_data() != iso[1].get_data(),
		"斜めの編集画面でカメラと倍率が一致し、候補が描かれる")
	_check(top[0].get_data() == top[1].get_data(), "真上では絵の代わりに同じ配置の外周が出る")
	if not out.is_empty():
		_save_pair(iso, out.path_join("deciduous-tree-editor.png"))
	var site := Vector2i(6, 4)
	var placed := editor.place_object(NEW_TREE, site, 12, 1)
	if _check(placed, "候補を物の通常の手順で配置できる"):
		var ob: Dictionary = editor.map.objects.back()
		var art: Array = editor.view._ob_art(ob)
		_check(editor.map.object_cells(ob) == [site] and art[0].get_size() == Vector2i(32, 40)
			and art[1] == Vector2(16, 37), "高さ・向きを指定しても1マスの固定画像として表示する")
	editor.queue_free()
	await process_frame


# 戦闘の本来の入口から同じ地図を開き、絵がアトラスに入っていることを確かめる。
func _battle_preview(original: Dictionary, candidate: Dictionary, out: String) -> void:
	var bridge := root.get_node("Bridge")
	var captures: Array[Image] = []
	var poses: Array[Array] = []
	for current in [original, candidate]:
		var filename := OS.get_temp_dir().path_join("vahren-tree-fixture-%d.json" % OS.get_process_id())
		var file := FileAccess.open(filename, FileAccess.WRITE)
		file.store_string(JSON.stringify(current))
		file.close()
		var squads := [
			{"team": 0, "leader": "soldier", "x": 6, "y": 10, "troops": [], "hold": true, "facing": [1, 0]},
			{"team": 1, "leader": "archer", "x": 30, "y": 13, "troops": [], "hold": true, "facing": [-1, 0]}]
		bridge.battle_request = {"stage": {"map": filename, "weather": "clear", "squads": squads, "_seed": 684}}
		var battle: Node = load("res://scenes/main.tscn").instantiate()
		root.add_child(battle)
		battle.paused = true
		battle.zoom_i = 1
		battle._apply_zoom()
		battle.camera.position = battle.view.world(CAMERA_CELL.x, CAMERA_CELL.y, battle.view.renderer.ground_at(CAMERA_CELL.x, CAMERA_CELL.y))
		poses.append([battle.camera.position, battle.camera.zoom])
		captures.append(await _crop_after_draw())
		if current == candidate:
			var trees: Array = battle.sim.map.objects.filter(func(ob): return ob.id == NEW_TREE)
			var key: String = battle.view.ob_key(trees[0]) if not trees.is_empty() else ""
			_check(not trees.is_empty() and battle.view.batch_has_all_objects() and battle.view._obj_slot.has(key)
				and battle.view.batcher_foot(key, trees[0].def) == Vector2(16, 37),
				"通常戦闘のアトラスに足元の合う候補が登録される")
		battle.queue_free()
		await process_frame
		DirAccess.remove_absolute(filename)
	bridge.battle_request = {}
	_check(poses[0] == poses[1] and poses[0][1] == Vector2(2, 2) and captures[0].get_data() != captures[1].get_data(),
		"通常戦闘でも同じ位置・既定の2倍で候補を描く")
	if not out.is_empty():
		_save_pair(captures, out.path_join("deciduous-tree-battle.png"))


# 描画済みの中央を、拡大縮小せず同じ範囲で切り出す。
func _crop_after_draw() -> Image:
	for frame in 10:
		await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image().get_region(CROP)


# 左に従来、右に見本の描画を並べる。
func _save_pair(pair: Array[Image], path: String) -> void:
	var width := CROP.size.x
	var height := CROP.size.y
	var plate := Image.create_empty(width * 2 + 4, height, false, pair[0].get_format())
	plate.fill(Color(0.12, 0.12, 0.13))
	for i in 2:
		plate.blit_rect(pair[i], Rect2i(Vector2i.ZERO, CROP.size), Vector2i(i * (width + 4), 0))
	_check(plate.save_png(path) == OK, "実機の比較画像を書き出す")


# 失敗した項目だけを示す。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok


# 結果を数えて終了する。
func _finish() -> void:
	print("広葉樹の見本　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
