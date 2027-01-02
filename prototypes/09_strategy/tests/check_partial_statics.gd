# 連番と破壊絵の差し替えを、全登録時の画面と同じ時刻で比較する。
# 連番ごとに色と足元を変える。全登録だけで通らないように成功回数も調べる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Tiles := preload("res://scripts/tileset.gd")
const Clip := preload("res://scripts/map_anim_clip.gd")

class Probe extends "res://scripts/battle_view.gd":
	var hits := 0
	var missing := 0

	func rebuild_batch() -> void:
		if not _frame_slots.is_empty(): missing += 1
		super.rebuild_batch()

	# 実際の部分更新が通った回数を数える。
	func _patch_frames() -> bool:
		var updated := super._patch_frames()
		if updated: hits += 1
		return updated


# 描画可能になってから実行する。
func _initialize() -> void:
	run.call_deferred()


# 全画面が空でも一致してしまうため、画面中央の破壊絵が赤、緑、青の順で実際に出たことを調べる。
func visible_frame(image: Image, frame: int) -> bool:
	var seen := 0
	var center := image.get_size() / 2
	for y in range(center.y-70, center.y+40):
		for x in range(center.x-50, center.x+50):
			var c := image.get_pixel(x, y)
			if c[frame] > 0.55 and c[frame] > maxf(c[(frame+1)%3],c[(frame+2)%3]) + 0.4:
				seen += 1
	return seen >= 100


# 連番と破壊を同じ画面で進め、最後にカメラを戻す。
func run() -> void:
	var data = Loader.load_all()
	var map = Map.new()
	var model = Map.blank_dict(320, 320, "天候検証")
	var sheet := Image.create_empty(96, 32, false, Image.FORMAT_RGBA8)
	for i in 4:
		sheet.fill_rect(Rect2i(i*24, 0, 24, 32), [Color.RED, Color.GREEN, Color.BLUE, Color.YELLOW][i])
	var art := {"_img":sheet, "frames":4, "fps":10, "foot":[12,32], "offsets":[[0,0],[4,1],[-3,5],[2,-4]]}
	var defs: Dictionary = data.objects.duplicate()
	defs.partial_tree = {"name":"静物","cells":[[0,0]],"passable":true,"height":0,"_img":sheet.get_region(Rect2i(0,0,24,32)),"foot":[12,32]}
	defs.partial_loop = defs.partial_tree.duplicate()
	defs.partial_loop.anim = "partial_loop"
	defs.partial_sign = defs.partial_tree.duplicate()
	defs.partial_sign.sign = {"text":"宿屋","offset":[0,-32]}
	defs.partial_sign.children = [{"id":"partial_loop","offset":[28,-12]}]
	defs.partial_break = defs.partial_tree.duplicate()
	defs.partial_break.break_anim = "partial_break"
	Clip._clips["partial_break"] = Clip.from_art(art)
	model.objects = [{"id":"partial_break","x":141,"y":140}]
	model.objects.append({"id":"partial_sign","x":147,"y":134})
	for j in 24:
		for k in 32:
			model.objects.append({"id":"partial_loop" if k%5==0 else "partial_tree", "x":80+k*4,"y":82+j*4})
	map.setup(model, data.terrains, data.rules, defs)
	map.object_loop_clips["partial_loop"] = art
	var sim = Sim.new()
	var squads := [{"team":0,"leader":"soldier","x":135,"y":138,"troops":[],"facing":[1,0]},
		{"team":1,"leader":"soldier","x":149,"y":138,"troops":[],"facing":[-1,0]}]
	sim.setup(map, {"squads":squads}, data.units, data.rules, 930, [], data.effects, data.move_types)
	root.size = Vector2i(1280,720)
	root.content_scale_size = Vector2i.ZERO
	await process_frame
	var ts = Tiles.new()
	ts.setup(data.tileset)
	var view := Probe.new()
	view.restrict_object_atlas = true
	view.windowed_terrain = true
	root.add_child(view)
	var cam := Camera2D.new()
	root.add_child(cam)
	cam.make_current()
	view.setup(sim, ts)
	if view._weather_art != null:
		view._weather_art.hide()
		view._weather_art = null
	var home := view.world(141,140,0)
	var ob: Dictionary = map.objects[0]
	ob._initial_id = ob.id
	view._break_plays.append({"ob":ob,"clip":view._break_clips.partial_break,"clip_id":"partial_break","frame":0,"elapsed":0.0})
	view._scenery_state_dirty = true
	var failures := 0
	if map.child_objects.size() != 1 or not view.batch_has_all_objects(): failures += 1
	# 看板の絵が未登録ならコマ更新で済ませず、再構築を要求する。
	var sign_ob: Dictionary = map.objects[1]
	sign_ob.sign_text = "未登録の看板"
	if view.batch_has_all_objects(): failures += 1
	sign_ob.erase("sign_text")
	for i in 10:
		cam.position = home + Vector2(2300 if i==6 else 0,0)
		view.cull_rect = Rect2(cam.position-Vector2(704,424),Vector2(1408,848))
		view.anim_time = i*0.1
		var old_hits := view.hits
		view.advance(0.1 if i>0 and i<4 else 0.0)
		await RenderingServer.frame_post_draw
		var screen := root.get_texture().get_image()
		if i < 3 and not visible_frame(screen, i):
			print("missing frame ",i)
			failures += 1
		var actual := screen.get_data()
		var used := view.hits - old_hits
		if not view._frame_slots.is_empty(): failures += 1
		# advance の末尾で進んだ連番の時計だけを戻す。破壊コマは進行後の値を維持する。
		view.anim_time = i*0.1
		view._scenery_state_dirty = true
		view.advance(0.0)
		await RenderingServer.frame_post_draw
		if actual != root.get_texture().get_image().get_data(): failures += 1
		print("PARTIAL ", i, " ", used, " ", failures)
		if used != int(i in [1,2,4,5,8,9]) or view.hits != old_hits+used: failures += 1
	# 次の連番更新で看板の不足を検出し、一時表を残さず全登録に戻す。
	sign_ob.sign_text = "未登録の看板"
	view._loop_sig.clear()
	view.advance(0.0)
	await RenderingServer.frame_post_draw
	if view.missing != 1 or not view._frame_slots.is_empty() or not view.batch_has_all_objects():
		print("missing sign fallback ", view.missing)
		failures += 1
	# 試験で作った親と子の相互参照を外す。
	sign_ob.erase("_children")
	print("CHECK_PARTIAL ", view.hits, " ", failures)
	quit(int(failures != 0))
