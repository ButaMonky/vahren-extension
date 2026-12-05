# 発光と多数の粒を重ねた同じ台本で、骨・戦場に固定した粒の衝突と巻き戻しを比べる。
extends "res://tests/editor_particle_glow_load.gd"

const MapPreview := preload("res://tests/particle_lit_anchor_map_preview.gd")
const FLOOR := 600.0
const WORLD_SITE := Vector2(12.5, 9.5)
const TORCH_AT := Vector2(346, 494)
const BONE_TIMES := [ON, 0.75, DEAD, ON]

var _folder := ""
var _rig_path := ""
var _bone_reference := PackedVector3Array()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_dense = OS.get_environment("VAHREN_PARTICLE_LOAD") == "dense"
	_folder = ProjectSettings.globalize_path("user://particle-anchors-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(_folder)
	_rig_path = _folder.path_join("lantern.json")
	if not _check(_write_lantern(), "自作の灯火と揺れる発生元の骨を保存"):
		_finish_glow()
		return
	await MapPreview.verify(self, _particle_glow_shot(), _check)
	await super._run()


func _write_lantern() -> bool:
	var sprite := Image.create_empty(25, 10, false, Image.FORMAT_RGBA8)
	sprite.fill_rect(Rect2i(0, 3, 24, 4), Color("#ab754d"))
	sprite.fill_rect(Rect2i(19, 1, 5, 8), Color("#ffe8ac"))
	var rig := {"format": "vahren-motion", "version": 1, "name": "渡し場の灯火",
		"bones": [{"id": "arm"}, {"id": "wick", "parent": "arm", "x": 26.0}],
		"parts": [{"id": "lantern", "bone": "arm", "image": "lantern.png", "pivot": [0, 5]}],
		"clips": {"wave": {"duration": 1.6, "loop": false,
			"tracks": {"arm": {"rotation": [[0.0, 8.0], [0.3, 24.0], [1.6, -20.0]]}}}}}
	return sprite.save_png(_folder.path_join("lantern.png")) == OK and Rig.save_file(_rig_path, rig) == OK


func _particle_glow_shot() -> Dictionary:
	var shot := super._particle_glow_shot()
	shot.tracks.append({"id": "lantern", "kind": "portrait", "source": _rig_path, "start": 0.0, "end": 1.6,
		"properties": {"x": TORCH_AT.x, "y": TORCH_AT.y, "scale": 3.0, "clip": "wave"}})
	var bone := _particle("bone_sparks", Vector2.ZERO, Color("#79eeff"))
	bone.end = 1.6
	bone.properties = {"size": 30.0}
	bone.bone_emitter = {"portrait": "lantern", "bone": "wick", "offset": [0, 0]}
	bone.emitter.merge({"bursts": [[0, 1], [9, 1]], "speed": 210.0, "angle": 180.0, "spread": 0.0,
		"gravity": 0.0, "lifetime": 0.95, "colliders": [_floor(300.0, 600.0, FLOOR)]}, true)
	shot.tracks.append(bone)
	var origin := Vector2(Cuts.CHANNELS.particle.x, Cuts.CHANNELS.particle.y)
	var world := _particle("world_smoke", origin, Color("#ff75e2"))
	world.end = 1.6
	world.space = "battle"
	world.anchor = {"point": "river"}
	world.emitter.merge({"speed": 120.0, "angle": 180.0, "spread": 0.0, "gravity": 0.0, "lifetime": 1.05,
		"colliders": [_floor(origin.x - 50.0, origin.x + 50.0, origin.y + 72.0)]}, true)
	shot.tracks.append(world)
	shot.tracks.append({"kind": Cuts.REGION_GLOW, "id": "anchored_glow", "start": 0.0, "end": 1.6,
		"region": {"x": 290, "y": 400, "width": 845, "height": 355},
		"properties": {"strength": 180.0, "threshold": 38.0, "radius": 50.0, "feather": 0.0}})
	return shot


func _floor(left: float, right: float, y: float) -> Dictionary:
	return {"shape": "segment", "a": [left, y], "b": [right, y], "response": "remove", "restitution": 0.0}


func _rewind_glow(canvas: Control, seek: Callable, label: String) -> Color:
	var sizes: Array[int] = []
	var world_sizes: Array[int] = []
	var glimpses: Array[Color] = []
	var birth_points := PackedVector3Array()
	var projection := false
	for at in BONE_TIMES:
		seek.call(at)
		var spots := _points(canvas, "bone_sparks")
		sizes.append(spots.size())
		world_sizes.append(_points(canvas, "world_smoke").size())
		if sizes.size() == 1:
			birth_points = spots
			projection = not canvas._particle_map_views.get("world_smoke", []).is_empty()
			if _bone_reference.is_empty():
				_bone_reference = spots
			_check(_living(canvas) == CLUSTERS * (192 if _dense else 8), label + "：負荷用の粒と発光を同じ台本で再生")
		if _headed():
			var image := await _pixels()
			if not birth_points.is_empty():
				var leading := Vector2(birth_points[0].x, birth_points[0].y)
				glimpses.append(_at(image, _stage_at(canvas, leading + Vector2(24, 0))))
	_check(sizes == [2, 0, 0, 2], label + "：親骨から二度発生し、寿命前の床への衝突で消える")
	_check(birth_points.size() == 2 and birth_points == _points(canvas, "bone_sparks")
		and birth_points == _bone_reference, label + "：逆方向に戻した骨の粒と三画面の出生位置が一致")
	var has_map := label == "通常戦闘の演出"
	_check(world_sizes == ([1, 0, 0, 1] if has_map else [0, 0, 0, 0]) and projection == has_map,
		label + "：河原の粒は戦場でだけ見えて、衝突で消える")
	_check(_born_at_wick(birth_points), label + "：粒は揺れる灯火の出生時点の骨から出る")
	if _headed():
		_check(glimpses.size() == 4 and glimpses[0].b > glimpses[2].b + 0.04
			and absf(glimpses[0].b - glimpses[3].b) < 0.03, label + "：元の位置の光が消えて巻き戻しで同じ画素に戻る")
		await _measure_load(seek, label)
	return await _halo_pixel(canvas)


func _born_at_wick(points: PackedVector3Array) -> bool:
	if points.size() != 2:
		return false
	var rig := Rig.load_file(_rig_path)
	for index in points.size():
		var birth := float(index) * 0.3
		var wick: Transform2D = Rig.sample(rig, "wave", birth).bones.wick
		var expected := TORCH_AT + wick.origin * 3.0 + Vector2.DOWN * (210.0 * (ON - birth))
		if Vector2(points[index].x, points[index].y).distance_to(expected) > 0.08:
			return false
	return true


func _points(canvas: Control, id: String) -> PackedVector3Array:
	for frame: Dictionary in canvas._pose.get("particles", []):
		if frame.id == id:
			return Cuts.particle_points(frame)
	return PackedVector3Array()


func _battle_glow(shot: Dictionary) -> void:
	var path := _folder.path_join("lights.json")
	var model := MapModel.blank_dict(24, 18)
	model.points = {"river": [WORLD_SITE.x, WORLD_SITE.y]}
	model.gimmicks = ["lantern"]
	model.gimmick_scripts = {"lantern": {"name": "灯火", "start": {"type": "time", "t": 0.0},
		"tracks": [{"type": "cutscene", "at": 0.0, "shot": shot}]}}
	var file := FileAccess.open(path, FileAccess.WRITE)
	if not _check(file != null, "通常戦闘の地図を保存"):
		return
	file.store_string(MapModel.dict_to_text(model))
	file.close()
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 664,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 2, "y": 4, "facing": [1, 0], "troops": []},
			{"team": 1, "leader": "soldier", "x": 20, "y": 14, "facing": [-1, 0], "troops": []}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	var battle := current_scene
	battle.set_process(false)
	battle.paused = false
	_tick_to(battle, ON)
	battle._process(0.0)
	var canvas: Control = battle.gimmick_view._cutscene
	if _check(canvas != null and battle.sim.map.points.get("river") == WORLD_SITE, "通常戦闘の時刻と地図に合わせて再生"):
		await _rewind_glow(canvas, canvas.seek, "通常戦闘の演出")
		await _verify_pan(battle, canvas)
	bridge.battle_request = {}
	unload_current_scene()
	await process_frame


func _verify_pan(battle: Node, canvas: Control) -> void:
	var position: Vector2 = battle.view.world(WORLD_SITE.x, WORLD_SITE.y, battle.view.renderer.ground_at(WORLD_SITE.x, WORLD_SITE.y))
	battle.camera.position = position
	battle.camera.force_update_scroll()
	canvas.seek(ON)
	await _pixels()
	var original: Vector2 = canvas._particle_map_views.world_smoke[0].at
	var offset := Vector2(65, -25)
	battle.camera.position += offset
	battle.camera.force_update_scroll()
	canvas.seek(DEAD)
	canvas.seek(ON)
	var image := await _pixels()
	var projected: Vector2 = canvas._particle_map_views.world_smoke[0].at
	var expected: Vector2 = battle.view.get_global_transform_with_canvas() * position
	_check(original.distance_to(projected) > 30.0 and projected.is_equal_approx(expected),
		"実戦カメラを動かして巻き戻すと、同じ地点を新しい画面座標に投影する")
	var path := OS.get_environment("VAHREN_ANCHOR_CAPTURE")
	if _headed() and not path.is_empty():
		_check(image.save_png(path) == OK, "粒子と発光の通常戦闘を1920×1080で記録")


func _finish_glow() -> void:
	_remove(_folder)
	print("固定した粒子・衝突・発光の巻き戻し　成功 %d、失敗 %d" % [_passes, _fails])
	quit(int(_fails > 0))
