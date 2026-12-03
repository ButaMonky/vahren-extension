# 通常戦闘の色面と深度面を、カメラの位置と実際の画素で照合する。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const LARGE := "user://render-surface-512.json"
const SMALL := "user://render-surface-96.json"
const SITES := [Vector2i(10, 10), Vector2i(110, 127), Vector2i(503, 503)]
const SPOTS := [Vector2(0.2, 2.15), Vector2(2.4, -0.3), Vector2(-5.0, -5.0)]

var _passed := 0
var _failed := 0
var _battle
var _view
var _stats := {}


class ResolutionSample extends Node2D:
	var view
	var area: Rect2
	func _draw() -> void:
		view.renderer.draw_rect(self, area, view.off, false)


func _initialize() -> void:
	call_deferred("_run")


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok


func _run() -> void:
	if not _check(DisplayServer.get_name() != "headless", "実画面を使用する"):
		quit(1)
		return
	var large := Map.blank_dict(512, 512)
	large.name = "描画確認・大"
	large.terrain_palette.d = "dirt"
	for y in range(442, 458):
		large.terrain[y] = "g".repeat(448) + "gd".repeat(8) + "g".repeat(48)
	var squads: Array = []
	for base: Vector2i in SITES:
		large.objects.append({"id": "town_row", "x": base.x, "y": base.y})
		for offset: Vector2 in SPOTS:
			var p := Vector2(base) + offset
			squads.append({"team": 0, "leader": "knight", "x": p.x, "y": p.y, "troops": [], "facing": [1, 0], "hold": true})
	squads.append({"team": 1, "leader": "soldier", "x": 4, "y": 90, "troops": [], "facing": [-1, 0], "hold": true})
	var small := Map.blank_dict(96, 96)
	small.name = "描画確認・小"
	small.terrain_palette = {"g": "dirt"}
	_write(LARGE, large)
	_write(SMALL, small)
	var large_path := ProjectSettings.globalize_path(LARGE)
	var small_path := ProjectSettings.globalize_path(SMALL)
	var repeats := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("switch-repeats="):
			repeats = clampi(int(arg.get_slice("=", 1)), 1, 5)
	var events := []
	for i in repeats:
		events.append({"when": {"type": "time", "t": float(i * 2 + 1)},
			"do": [{"type": "switch_map", "map": small_path, "mode": "keep"}]})
		events.append({"when": {"type": "time", "t": float(i * 2 + 2)},
			"do": [{"type": "switch_map", "map": large_path, "mode": "keep"}]})
	var stage := {"id": "surface", "map": large_path, "_seed": 458, "_attack_team": 0, "squads": squads, "events": events}
	root.get_node("Bridge").battle_request = {"stage": stage}
	var started := Time.get_ticks_usec()
	_battle = load("res://scenes/main.tscn").instantiate()
	root.add_child(_battle)
	_battle.paused = true
	_view = _battle.view
	await _frame()
	var first_frame_ms := (Time.get_ticks_usec() - started) / 1000.0
	print("SURFACE_INITIAL ", _view._bg_vp.size, " ", _view._depth_vp.size)
	if _check(_view._bg_vp.size.x <= 4096 and _view._bg_vp.size.y <= 4096
		and _view._bg_vp.size == _view._depth_vp.size, "512の色面と深度面が同じ有界寸法になる"):
		_stats["first_chunk_textures"] = _view.renderer._chunk_tex.size()
		_check(_stats.first_chunk_textures <= 110 and not _view.renderer._shore_images_needed,
			"乾いた平地では画面に届く地面だけを準備する")
		var start_at: Vector2 = _view.map_center()
		if _check(_solid_pixel(start_at), "中央から始めた通常戦闘で色と深度が描かれる"):
			_stats["start_ms"] = first_frame_ms
		await _probe_large()
		await _compare_resolution()
		await _probe_seam()
		for i in repeats:
			await _probe_switches(large.name, small.name)
	for path in [LARGE, SMALL]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("SURFACE_TIMES ", JSON.stringify(_stats))
	print("大地図の戦場描画　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _write(path: String, contents: Dictionary) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(contents))


func _frame() -> void:
	await process_frame
	await RenderingServer.frame_post_draw


func _origin() -> Vector2:
	for child in _view.get_children():
		if child is Sprite2D and child.texture == _view._bg_vp.get_texture():
			return child.position
	return Vector2(INF, INF)


func _world(p: Vector2) -> Vector2:
	return _view.world(p.x, p.y, _view.renderer.ground_at(p.x, p.y))


func _focus(p: Vector2, zoom: int) -> void:
	_battle.camera.position = _world(p)
	_battle.zoom_i = zoom
	_battle._apply_zoom()
	await _frame()


func _pixel(image: Image, world: Vector2) -> Color:
	if image == null or image.is_empty():
		return Color.TRANSPARENT
	var at := Vector2i((world - _origin()).floor())
	return image.get_pixelv(at) if Rect2i(Vector2i.ZERO, image.get_size()).has_point(at) else Color.TRANSPARENT


func _solid_pixel(world: Vector2) -> bool:
	var color := _pixel(_view._bg_vp.get_texture().get_image(), world)
	var depth := _pixel(_view.depth_tex.get_image(), world)
	return color.a > 0.99 and depth.b > 0.5


func _read_depth(pixel: Color) -> float:
	return roundf((1.0 - pixel.b) * 255.0) * 256.0 + roundf(pixel.r * 255.0) + pixel.g


func _blue_count(img: Image, at: Vector2) -> int:
	var count := 0
	var start := Vector2i(at) - Vector2i(40, 90)
	var area := Rect2i(start, Vector2i(80, 100)).intersection(Rect2i(Vector2i.ZERO, img.get_size()))
	for y in range(area.position.y, area.end.y):
		for x in range(area.position.x, area.end.x):
			var c := img.get_pixel(x, y)
			if c.b > 0.6 and c.r < 0.35 and c.g < 0.55 and c.b > c.g + 0.25:
				count += 1
	return count


func _probe_large() -> void:
	for tile: Vector2i in SITES:
		await _focus(Vector2(tile) + Vector2(2, 2), 1)
		var image := root.get_texture().get_image()
		var transform: Transform2D = root.get_final_transform() * root.get_canvas_transform()
		var counts := SPOTS.map(func(offset): return _blue_count(image, transform * _world(Vector2(tile) + offset)))
		print("SURFACE_OCCLUSION ", tile, " ", counts)
		_check(counts[2] > 40 and counts[0] >= counts[2] * 0.8 and counts[1] < counts[2] * 0.3,
			"長屋の手前・奥の青い画素が正しい %s" % tile)
		var shot := OS.get_environment("VAHREN_458_CAPTURE")
		if not shot.is_empty() and tile == SITES.back():
			image.save_png(shot)
	await _focus(Vector2(112, 126), 0)
	var depth: Image = _view.depth_tex.get_image()
	for p in [Vector2(107.5, 129.5), Vector2(108.5, 130.5), Vector2(109.5, 130.5), Vector2(111.5, 130.5)]:
		var world := _world(p)
		var pixel := _pixel(depth, world)
		_check(pixel.b > 0.5 and absf(_read_depth(pixel) - (p.x + p.y + 16.0)) < 0.13,
			"255の境界で整数部と小数部を復元する %s" % p)
	await _probe_reveal()
	await _measure_pan()
	await _probe_pan_frames()
	for p in [Vector2(1.5, 1.5), Vector2(510.5, 1.5), Vector2(1.5, 510.5), Vector2(510.5, 510.5)]:
		await _focus(p, 3)
		_check(_solid_pixel(_world(p)), "最大拡大でも大地図の端が映る %s" % p)
	var local := Vector2i(508, 507)
	var remote := Vector2i(2, 2)
	await _focus(Vector2(local), 1)
	var old: Vector2 = _world(Vector2(local) + Vector2(0.5, 0.5))
	_patch_height(local, 74)
	var start := Time.get_ticks_usec()
	await _frame()
	_stats["patch_ms"] = (Time.get_ticks_usec() - start) / 1000.0
	_stats["patch_prepare_ms"] = _view.patch_ms
	_stats["patch_draw_ms"] = _view.patch_draw_ms
	var shifted: Vector2 = _world(Vector2(local) + Vector2(0.5, 0.5))
	_check(shifted.y < old.y - 48.0 and _solid_pixel(shifted), "画面内の高い変更で色と深度が同時に動く")
	await _probe_first_liquid(local)
	_patch_height(remote, 170, "dirt")
	await _frame()
	await _focus(Vector2(remote), 0)
	var updated := Vector2(remote) + Vector2(0.5, 0.5)
	var new_color := _pixel(_view._bg_vp.get_texture().get_image(), _world(updated))
	_check(_view.renderer.ground_at(updated.x, updated.y) > 150 and _world(updated).y < 0.0
		and _solid_pixel(_world(updated)) and new_color.r > new_color.g and _atlas_matches_tiles(remote),
		"画面外で土に変えて初期の画像より高くした地面を、移動後に色と奥行きへ反映する")


func _measure_pan() -> void:
	var reuse_ms := []
	var redraw_ms := []
	var color_gpu_ms := []
	var depth_gpu_ms := []
	var runs := []
	var repeats := 1
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("pan-repeats="):
			repeats = clampi(int(arg.get_slice("=", 1)), 1, 5)
	var bg_rid: RID = _view._bg_vp.get_viewport_rid()
	var depth_rid: RID = _view._depth_vp.get_viewport_rid()
	for rid in [bg_rid, depth_rid]:
		RenderingServer.viewport_set_measure_render_time(rid, true)
	for i in repeats:
		await _focus(Vector2(112, 126), 0)
		var reuse := []
		var moved := []
		for j in 24:
			var start := Time.get_ticks_usec()
			var before := _origin()
			_battle.camera.position += Vector2(74, 30)
			await _frame()
			var ms := (Time.get_ticks_usec() - start) / 1000.0
			if before == _origin():
				reuse.append(ms)
			else:
				moved.append(ms)
				color_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(bg_rid))
				depth_gpu_ms.append(RenderingServer.viewport_get_measured_render_time_gpu(depth_rid))
		reuse_ms.append_array(reuse)
		redraw_ms.append_array(moved)
		runs.append([_percentiles(reuse), _percentiles(moved)])
	_stats["pan_reuse_ms"] = _percentiles(reuse_ms)
	_stats["pan_redraw_ms"] = _percentiles(redraw_ms)
	_stats["pan_color_gpu_ms"] = _percentiles(color_gpu_ms)
	_stats["pan_depth_gpu_ms"] = _percentiles(depth_gpu_ms)
	_stats["pan_runs_ms"] = runs


func _probe_first_liquid(local: Vector2i) -> void:
	_patch_height(local, 72, "water")
	await _frame()
	var sample := _world(Vector2(local) + Vector2(0.5, 0.5))
	var color := _pixel(_view._bg_vp.get_texture().get_image(), sample)
	var keys: Array = _view.renderer._chunk_tex.keys()
	_check(_view.renderer._shore_images_needed and keys.any(func(key): return key.x == 1)
		and keys.any(func(key): return key.x == 2) and _solid_pixel(sample) and color.b > color.g,
		"乾いた地図で初めて水が出たコマから岸の色と奥行きを揃える")


func _probe_reveal() -> void:
	var marker := Vector2(SITES.back()) + SPOTS[2]
	_view.set_reveal_enabled(true)
	await _focus(marker, 1)
	var image: Image = _view._rv_dist_v.get_texture().get_image()
	var material: ShaderMaterial = _view._sprites.material
	var origin: Vector2 = material.get_shader_parameter("reveal_origin")
	var scale: float = material.get_shader_parameter("reveal_scale")
	var foot := Vector2i(((_world(marker) - origin) / scale).floor())
	var region := Rect2i(foot - Vector2i(12, 28), Vector2i(24, 31)).intersection(Rect2i(Vector2i.ZERO, image.get_size()))
	var found := false
	for y in range(region.position.y, region.end.y):
		for x in range(region.position.x, region.end.x):
			var pixel := image.get_pixel(x, y)
			if pixel.a > 0.5:
				var depth := _read_depth(Color(pixel.r, pixel.g, pixel.a))
				found = found or absf(depth - (marker.x + marker.y + 16.0)) < 0.04
	_view.set_reveal_enabled(false)
	_check(found, "遠端の木抜き用の距離面にも部隊の深度を正確に渡す")


func _patch_height(tile: Vector2i, height: int, terrain := "") -> void:
	var cells := []
	for y in range(tile.y - 1, tile.y + 2):
		for x in range(tile.x - 1, tile.x + 2):
			var index: int = y * _battle.sim.map.width + x
			_battle.sim.map.heights[index] = height
			if not terrain.is_empty():
				_battle.sim.map.terrain[index] = terrain
			cells.append(Vector2i(x, y))
	_view.terrain_changed(cells)


# 画像の読み出しはパンの時間計測と分離する。移動中も同じ世界ピクセルを色と深度から読む。
func _probe_pan_frames() -> void:
	await _focus(Vector2(142, 168), 0)
	var reference := SubViewport.new()
	reference.size = Vector2i(16, 16)
	reference.transparent_bg = true
	reference.disable_3d = true
	reference.render_target_update_mode = SubViewport.UPDATE_DISABLED
	var canvas := ResolutionSample.new()
	canvas.view = _view
	canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	reference.add_child(canvas)
	root.add_child(reference)
	var blank := 0
	var stale_depth := 0
	var stale_color := 0
	var shifted := 0
	for frame in 24:
		var before := _origin()
		_battle.camera.position += Vector2(74, 30)
		await _frame()
		shifted += int(before != _origin())
		var world: Vector2 = _battle.camera.position.floor() + Vector2(0.5, 0.5)
		var color := _pixel(_view._bg_vp.get_texture().get_image(), world)
		var depth := _pixel(_view.depth_tex.get_image(), world)
		if color.a < 0.99 or depth.b <= 0.5:
			blank += 1
		else:
			var actual: float = (world.y - _view.off.y + 4.0 * _view.step) / (_view.ts.tile_h / 2.0) + 16.0
			stale_depth += int(absf(_read_depth(depth) - actual) > 0.13)
		canvas.area = Rect2(world.floor() - Vector2(8, 8), Vector2(16, 16))
		canvas.position = -canvas.area.position
		canvas.queue_redraw()
		reference.render_target_update_mode = SubViewport.UPDATE_ONCE
		await _frame()
		var expected := reference.get_texture().get_image().get_pixel(8, 8)
		stale_color += int(color != expected or expected.a < 0.99)
	reference.queue_free()
	_stats["pan_frames"] = {"empty": blank, "stale_depth": stale_depth, "stale_color": stale_color, "shifted": shifted}
	_check(shifted > 0 and blank == 0 and stale_depth == 0 and stale_color == 0,
		"連続パンの24コマで色・深度が同じ世界座標を描き、空白がない")


func _percentiles(samples: Array) -> Array:
	samples.sort()
	if samples.is_empty():
		return []
	return [samples[ceili(samples.size() * 0.5) - 1], samples[ceili(samples.size() * 0.95) - 1], samples.back()]


func _compare_resolution() -> void:
	await _focus(Vector2(456.5, 450.5), 1)
	var origin := _world(Vector2(456, 450)).floor() - Vector2(192, 128)
	var area := Rect2(origin, Vector2(384, 256))
	var views: Array[SubViewport] = []
	for factor in [1.0, 0.5]:
		var surface := SubViewport.new()
		surface.size = Vector2i(area.size * factor)
		surface.disable_3d = true
		surface.transparent_bg = true
		surface.render_target_update_mode = SubViewport.UPDATE_ONCE
		var canvas := ResolutionSample.new()
		canvas.view = _view
		canvas.area = area
		canvas.position = -area.position * factor
		canvas.scale = Vector2.ONE * factor
		canvas.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		canvas.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
		surface.add_child(canvas)
		root.add_child(surface)
		views.append(surface)
	await _frame()
	var original := views[0].get_texture().get_image()
	var half := views[1].get_texture().get_image()
	half.resize(original.get_width(), original.get_height(), Image.INTERPOLATE_NEAREST)
	var change := 0
	var compared := 0
	for y in original.get_height():
		for x in original.get_width():
			var color := original.get_pixel(x, y)
			if color.a > 0.99:
				compared += 1
				var other := half.get_pixel(x, y)
				if maxf(absf(color.r - other.r), maxf(absf(color.g - other.g), absf(color.b - other.b))) > 2.0 / 255.0:
					change += 1
	_stats["half_scale"] = {"different": change, "compared": compared}
	_check(compared > 0 and change > 0, "縮小した背景の画素が等倍の背景と異なる")
	for surface in views:
		surface.queue_free()


func _probe_seam() -> void:
	await _focus(Vector2(456.5, 450.5), 1)
	_check(_atlas_matches_tiles(Vector2i(435, 432)), "一種類の区画の画像は従来のマスごとの貼り合わせと一致する")
	_check(_atlas_matches_tiles(Vector2i(451, 449)), "混在した区画の画像は従来のマスごとの貼り合わせと一致する")
	var center := _world(Vector2(456.5, 450.5)).floor()
	var old_origin := _origin()
	var old_color: Image = _view._bg_vp.get_texture().get_image()
	var old_depth: Image = _view.depth_tex.get_image()
	var cells := Rect2(Vector2(449, 443), Vector2(13, 13))
	var old_decos: Array = _view.renderer.decos.filter(func(d): return cells.has_point(d.pos))
	_battle.camera.position += Vector2(384, 24)
	await _frame()
	var new_origin := _origin()
	var new_color: Image = _view._bg_vp.get_texture().get_image()
	var new_depth: Image = _view.depth_tex.get_image()
	var size := Vector2i(112, 80)
	var old_sample := Rect2i(Vector2i(center - old_origin) - size / 2, size)
	var new_sample := Rect2i(Vector2i(center - new_origin) - size / 2, size)
	_check(old_origin != new_origin and old_color.get_region(old_sample).get_data() == new_color.get_region(new_sample).get_data()
		and old_depth.get_region(old_sample).get_data() == new_depth.get_region(new_sample).get_data(),
		"窓が移っても重なる色面と深度面の画素が一致する")
	_check(not old_decos.is_empty() and old_decos == _view.renderer.decos.filter(func(d): return cells.has_point(d.pos)),
		"窓の境目を越えても重なった飾りの種類・位置・並びが変わらない")


func _atlas_matches_tiles(point: Vector2i) -> bool:
	var size: Vector2i = _view.renderer.native.chunk_size()
	var tile := Vector2i(_view.ts.tile_w, _view.ts.tile_h)
	var span := size / tile
	var cols := ceili(float(_view.sim.map.width) / span.x)
	var chunk := point / span
	var actual: Image = _view.renderer._blend_images.get(chunk.y * cols + chunk.x)
	if actual == null:
		return false
	var expected := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	var source := Rect2i(Vector2i.ZERO, tile)
	for y in span.y:
		for x in span.x:
			var local := Vector2i(x, y)
			var image: Image = _view.renderer.terrain_blend.tile_for(chunk * span + local, true)
			expected.blit_rect(image, source, local * tile)
	return actual.get_data() == expected.get_data()


func _probe_switches(large_name: String, small_name: String) -> void:
	for choice in [[small_name, 96], [large_name, 512]]:
		var start := Time.get_ticks_usec()
		var old_viewport: int = _view._depth_vp.get_instance_id()
		var previous: int = _battle.sim.map_switches
		for i in 60:
			_battle.sim.step()
			_battle._process(0.0)
			if _battle.sim.map_switches > previous:
				break
		await _focus(Vector2(30.5, 20.5), 0)
		var center := _world(Vector2(30.5, 20.5))
		var name_ok: bool = _battle.sim.map.name == choice[0] and _battle.sim.map.width == choice[1]
		var new_target: bool = _view._depth_vp.get_instance_id() != old_viewport
		var visible := _solid_pixel(center)
		print("SURFACE_SWITCH ", choice[0], " map=", name_ok, " target=", new_target, " pixels=", visible,
			" size=", _view._depth_vp.size, " origin=", _origin(), " center=", center)
		_check(name_ok and new_target and visible, "地図を切り替えると新しい地形の色と深度が揃う " + choice[0])
		var key := "switch_%s_ms" % choice[1]
		if not _stats.has(key): _stats[key] = []
		_stats[key].append((Time.get_ticks_usec() - start) / 1000.0)
