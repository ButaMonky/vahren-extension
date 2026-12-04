# 民家・ビルの原画を町の同じ場所に仮置きし、足元の2:1の格子に合うかを調べる。
# 画像は地図と同梱する既存の方式で一時コピーだけに渡す。
extends "res://tests/check_deciduous_tree_candidate.gd"

const Fixtures := "res://tests/fixtures/town_building_candidates"
const Objects := preload("res://scripts/object_loop_assets.gd")
const PICTURES := {
	"town_house_red": {"id": "town_house_candidate_preview", "file": "house.png", "foot": [37, 59], "size": Vector2i(73, 76)},
	"town_building": {"id": "town_building_candidate_preview", "file": "building.png", "foot": [33, 94], "size": Vector2i(66, 110)},
}
const GRID_INSET := 16.0
const EDGE_TOLERANCE := 2.0


class GroundGuide extends Node2D:
	var outlines: Array[PackedVector2Array] = []

	# 足元の2×2マスの手前2辺。
	func _draw() -> void:
		for points in outlines:
			draw_polyline(points, Color(1.0, 0.71, 0.3, 0.92), 1.0, false)


# 素材を確認して検査用の地図を作る。
func _run() -> void:
	if not _check(FileAccess.file_exists(Fixtures.path_join("house.png"))
		and FileAccess.file_exists(Fixtures.path_join("building.png")), "各候補の透過PNGを読む"):
		_finish()
		return
	var loaded := Loader.load_all({"map": TOWN, "squads": []})
	var original: Dictionary = loaded.map
	var folder := OS.get_temp_dir().path_join("vahren-684-building-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(folder)
	var candidate := _candidate_map(loaded.objects, original, folder)
	var model := Map.new()
	model.setup(original, loaded.terrains, loaded.rules, loaded.objects)
	var preview := Map.new()
	preview.setup(candidate, loaded.terrains, loaded.rules, loaded.objects)
	_check(model.blocked == preview.blocked and model.obj_walk == preview.obj_walk and model.objects.size() == preview.objects.size(),
		"同じ建物位置・歩行判定・配置数を維持")
	var compared := 0
	for i in model.objects.size():
		var base: Dictionary = model.objects[i]
		if not PICTURES.has(base.id):
			continue
		var item: Dictionary = preview.objects[i]
		compared += int(item.id == PICTURES[base.id].id and item.base == base.base and item.h == base.h and item.dir == base.dir
			and model.object_cells(base) == preview.object_cells(item) and model.object_plane_anchor(base) == preview.object_plane_anchor(item))
	_check(compared == 5, "民家2軒とビル3棟の設置マス、向き、高さ、置く位置が一致")
	_check(not loaded.objects.has(PICTURES.town_house_red.id) and not loaded.objects.has(PICTURES.town_building.id)
		and Loader.load_json(TOWN) == original, "見本の絵は試験地図だけにあり、従来の台帳と地図を保つ")
	if DisplayServer.get_name() != "headless":
		root.size = Vector2i(1920, 1080)
		var args := OS.get_cmdline_user_args()
		var out := args[0] if not args.is_empty() else ""
		await _capture_editor(original, candidate, out)
		await _capture_battle(original, candidate, folder, out)
	for name in ["house.png", "building.png", "preview.json"]:
		var path := folder.path_join(name)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(path)
	DirAccess.remove_absolute(folder)
	_finish()


# 既存の地図に同梱する仕組みを使い、画像だけ違う定義を複製に加える。
func _candidate_map(defs: Dictionary, original: Dictionary, folder: String) -> Dictionary:
	var candidate := original.duplicate(true)
	var manifest := {}
	for id: String in PICTURES:
		var row: Dictionary = PICTURES[id]
		var definition: Dictionary = defs[id].duplicate(true)
		definition.erase("block")
		definition.erase("adjustable")
		definition["foot"] = row.foot
		var path: String = Fixtures.path_join(row.file)
		DirAccess.copy_absolute(path, folder.path_join(row.file))
		var image := Tileset.load_png(path)
		_check(image.get_size() == row.size and image.get_pixel(0, 0).a == 0 and image.detect_alpha() == Image.ALPHA_BIT,
			"%s は指定の寸法と透過" % row.file)
		var drift := _front_edge_error(image, Vector2i(row.foot[0], row.foot[1]))
		print("%s 支点を微調整しても残る土台とのずれ %.1fドット" % [row.file, drift])
		_check(drift > EDGE_TOLERANCE, "%s は土台の2:1投影に合わず、見本として隔離" % row.file)
		manifest[row.id] = {"definition": definition, "image": "./" + row.file}
	for ob: Dictionary in candidate.objects:
		if PICTURES.has(ob.id):
			ob.id = PICTURES[ob.id].id
	candidate.object_loop_assets = {"version": 1, "objects": manifest, "clips": {}}
	Objects.attach_origin(candidate, folder.path_join("preview.json"))
	var resolved := Objects.read_map(candidate)
	_check(resolved.issues.is_empty() and resolved.definitions.size() == 2
		and resolved.definitions.values().all(func(def): return def.has("foot") and def.has("_img")),
		"画像と支点を一時地図の同梱経路から読み込む")
	return candidate


# 手前のひし形は、支点から16ドット下が頂点で、左右に行くと1:2で上がる。
func _front_edge_error(image: Image, foot: Vector2i) -> float:
	var best := INF
	for shift_x in range(-2, 3):
		var deltas: Array[float] = []
		for dx: int in [-30, -28, -24, -16, 0, 16, 24, 28, 30]:
			var x := foot.x + shift_x + dx
			var y := image.get_height() - 1
			while y > 0 and image.get_pixel(x, y).a < 0.5:
				y -= 1
			deltas.append(y - (foot.y + GRID_INSET - absf(dx) * 0.5))
		# 上下にずらして両端の誤差を均しても、誤差の幅の半分は残る。
		best = minf(best, 0.5 * (float(deltas.max()) - float(deltas.min())))
	return best


# 編集画面の1倍で同じ土台の線を重ね、左右の見え方を比べる。
func _capture_editor(original: Dictionary, candidate: Dictionary, out: String) -> void:
	var editor := Editor.new()
	root.add_child(editor)
	await process_frame
	editor.split_view.set_enabled(false)
	editor.set_mode("object")
	var poses: Array[Array] = []
	var images: Array[Image] = []
	var tops: Array[Image] = []
	for current in [original, candidate]:
		editor.replace_map(current, false)
		editor.dirty = false
		editor.minimap.hide()
		editor._overlay.hide()
		editor.set_view_mode("iso")
		editor.set_zoom_scale(1.0)
		editor.look_at_cell(CAMERA_CELL)
		poses.append([editor.camera.position, editor.camera.zoom])
		var guide := _guides(editor.map, editor.view)
		editor.add_child(guide)
		images.append(await _crop_after_draw())
		guide.hide()
		guide.queue_free()
		editor.set_view_mode("top")
		editor.set_zoom_scale(1.0)
		editor.look_at_cell(CAMERA_CELL)
		tops.append(await _crop_after_draw())
	_check(poses[0] == poses[1] and poses[0][1] == Vector2.ONE and images[0].get_data() != images[1].get_data(),
		"斜めの編集画面でカメラと1倍の倍率が一致し、比較の絵が描かれる")
	_check(tops[0].get_data() == tops[1].get_data(), "真上表示では配置の外周が同じ")
	if not out.is_empty():
		_save_pair(images, out.path_join("town-building-candidates-editor.png"))
	editor.queue_free()
	await process_frame


# 戦闘画面の本来の入口で同梱した候補を読み、既定の2倍で同じ位置を撮る。
func _capture_battle(original: Dictionary, candidate: Dictionary, folder: String, out: String) -> void:
	var bridge := root.get_node("Bridge")
	var poses: Array[Array] = []
	var images: Array[Image] = []
	var filename := folder.path_join("preview.json")
	for current in [original, candidate]:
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
		battle.camera.position = battle.view.world(CAMERA_CELL.x, CAMERA_CELL.y,
			battle.view.renderer.ground_at(CAMERA_CELL.x, CAMERA_CELL.y)) - Vector2(42, 36)
		poses.append([battle.camera.position, battle.camera.zoom])
		var guide := _guides(battle.sim.map, battle.view)
		battle.add_child(guide)
		images.append(await _crop_after_draw())
		if current == candidate:
			_check(battle.view.batch_has_all_objects() and battle.sim.map.object_defs.has(PICTURES.town_house_red.id)
				and battle.sim.map.object_defs.has(PICTURES.town_building.id), "通常戦闘で両候補を同梱画像から登録")
		battle.queue_free()
		await process_frame
	bridge.battle_request = {}
	_check(poses[0] == poses[1] and poses[0][1] == Vector2(2, 2) and images[0].get_data() != images[1].get_data(),
		"通常戦闘の2倍で同じ位置の比較を描く")
	if not out.is_empty():
		_save_pair(images, out.path_join("town-building-candidates-battle.png"))


# ゲームが使う地面座標で、対象の土台の手前2辺を描く。
func _guides(map, view) -> GroundGuide:
	var guide := GroundGuide.new()
	guide.z_index = 20
	for ob: Dictionary in map.objects:
		if not PICTURES.has(ob.id) and not String(ob.id).ends_with("_candidate_preview"):
			continue
		var x := float(ob.x)
		var y := float(ob.y)
		var anchor: Vector2 = view._object_render_anchor(ob)
		var h: float = view.renderer.ground_at(anchor.x, anchor.y) + float(ob.base) + float(map.object_lift(ob))
		guide.outlines.append(PackedVector2Array([
			view.world(x, y + 2.0, h),
			view.world(x + 2.0, y + 2.0, h),
			view.world(x + 2.0, y, h),
		]))
	return guide


# 失敗の有無をプロセスの終了値に返す。
func _finish() -> void:
	print("民家とビルの見本　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))
