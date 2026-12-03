# 画面を持つ同じ試験を変更前・変更後で実行し、入れ子の描画と描画先の寿命を比較する。
# 計時から画素読み戻しと面積の集計を外す。--verify-only で画素と寿命だけ調べられる。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const SIZE := Vector2i(1920, 1080)
const CHECK_TIMES := [0.375, 1.375, 2.375, 3.375, 4.125]
var _canvas: Canvas
var _surfaces := {}
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


# 右往左往しても同じ位置に戻る粒を、左右二つの三段の演出に置く。末尾は空にする。
func _document() -> Dictionary:
	var tracks := []
	var colors := ["#ff9944", "#55ffaa", "#77aaff", "#ff88cc"]
	for section in 4:
		for lane in 2:
			var tag := "%d_%d" % [section, lane]
			var leaf := {"duration":1.0, "tracks":[{"id":"spark_" + tag, "kind":"particle",
				"start":0.0, "end":1.0, "emitter":{"rate":4, "lifetime":1.0, "angle":90.0,
					"spread":0.0, "speed":90.0, "gravity":70.0, "seed":11},
				"properties":{"x":270.0 + lane * 990.0, "y":230.0 + section * 160.0,
					"size":86.0, "color":colors[(section + lane) % colors.size()]}}]}
			var child := leaf
			for level in 2:
				child = {"duration":1.0, "tracks":[{"id":"inner_%d_%s" % [level, tag],
					"kind":"composition", "start":0.0, "end":1.0, "shot":child}]}
			tracks.append({"id":"part_" + tag, "kind":"composition", "start":float(section),
				"end":float(section + 1), "shot":child})
	return {"duration":4.25, "tracks":tracks}


# 各区間内を四回描き、空の区間を経て同じ時刻を逆順に描く。
func _sequence() -> Array[float]:
	var times: Array[float] = []
	for i in 17:
		times.append(0.125 + 0.25 * i)
	var reverse := times.duplicate()
	reverse.reverse()
	times.append_array(reverse)
	return times


# ツリーから一度外されても、生きている同一の描画先は再確保と数えない。
func _added(node: Node) -> void:
	if node is SubViewport and _canvas.is_ancestor_of(node):
		_surfaces[node.get_instance_id()] = weakref(node)


# 出力に使う面をたどり、画素面積と、次の描画でクリアを要求した面数を数える。
func _active(canvas: Canvas) -> Vector3i:
	var counts := Vector3i.ZERO
	for surface: SubViewport in canvas._compositions.values():
		counts.x += 1
		counts.y += surface.size.x * surface.size.y
		# ノード側には前回の設定が残るため、描画サーバーで未消化の更新要求を数える。
		var update_mode := RenderingServer.viewport_get_update_mode(surface.get_viewport_rid())
		if update_mode == RenderingServer.VIEWPORT_UPDATE_ONCE and surface.render_target_clear_mode != SubViewport.CLEAR_MODE_NEVER:
			counts.z += 1
		counts += _active(surface.get_child(0))
	return counts


# 解放待ちやツリーの外に置かれた描画先も含め、まだ生きている面を測る。
func _resident() -> Vector2i:
	var total := Vector2i.ZERO
	for reference: WeakRef in _surfaces.values():
		var surface := reference.get_ref() as SubViewport
		if surface != null:
			total += Vector2i(1, surface.size.x * surface.size.y)
	return total


# 描画直後の全画素のSHA-256を、外から比較できる形で出力する。
func _digest() -> String:
	var digest := HashingContext.new()
	digest.start(HashingContext.HASH_SHA256)
	digest.update(root.get_texture().get_image().get_data())
	return digest.finish().hex_encode()


func _run() -> void:
	if DisplayServer.get_name() == "headless":
		printerr("実際の画面を表示して実行してください")
		quit(1)
		return
	root.size = SIZE
	_canvas = Canvas.new()
	_canvas.size = SIZE
	root.add_child(_canvas)
	var document := _document()
	var problem := Cuts.validate(document)
	if not problem.is_empty():
		printerr(problem)
		quit(1)
		return
	await RenderingServer.frame_post_draw
	if not _check(Vector2i(root.get_texture().get_size()) == SIZE, "実描画のサイズが1920×1080"):
		quit(1)
		return
	var times := _sequence()
	node_added.connect(_added)
	_canvas.present(document)
	await _resources(times)
	await _pixels()
	_canvas.present({"duration":1.0, "tracks":[]})
	await process_frame
	await process_frame
	_check(_resident() == Vector2i.ZERO, "空の演出に切り替えると全描画先を解放")
	node_added.disconnect(_added)
	if _failures == 0 and "--verify-only" not in OS.get_cmdline_user_args():
		_canvas.present(document)
		await _time_render(times)
	node_added.connect(_added)
	_canvas.present(document)
	await RenderingServer.frame_post_draw
	_check(_active(_canvas).x == 6 and _resident().x >= 6, "終了直前に使用中の六面を観測")
	_canvas.queue_free()
	await process_frame
	await process_frame
	_check(_resident() == Vector2i.ZERO, "描画画面を閉じた後に描画先が残らない")
	print("入れ子の描画先の比較　失敗 %d" % _failures)
	quit(int(_failures != 0))


# 場面の表示から一往復を通して観測する。常駐面積は離した直後の解放待ちも含む。
func _resources(times: Array[float]) -> void:
	var active_peak := Vector2i.ZERO
	var resident_peak := Vector2i.ZERO
	var clears := 0
	for at: float in times:
		_canvas.seek(at)
		var active := _active(_canvas)
		var resident := _resident()
		active_peak = active_peak.max(Vector2i(active.x, active.y))
		resident_peak = resident_peak.max(resident)
		clears += active.z
		await RenderingServer.frame_post_draw
	_check(active_peak.x == 6 and active_peak.y <= 4 * SIZE.x * SIZE.y,
		"左右各三段の六面を同時に使用し、合計は1080p四面分以内")
	print("RESOURCE frames=%d allocations=%d active_count=%d active_px=%d resident_count=%d resident_px=%d clear_requests=%d" %
		[times.size(), _surfaces.size(), active_peak.x, active_peak.y, resident_peak.x, resident_peak.y, clears])


# 往路で切り替えた最初の描画を記録し、復路でも古い絵が残らず同じ全画素になるか確かめる。
func _pixels() -> void:
	var hashes := []
	for at: float in CHECK_TIMES:
		_canvas.seek(at)
		await RenderingServer.frame_post_draw
		hashes.append(_digest())
	for i in range(CHECK_TIMES.size() - 1, -1, -1):
		_canvas.seek(CHECK_TIMES[i])
		await RenderingServer.frame_post_draw
		_check(_digest() == hashes[i], "%.3f秒の往復で画素が一致" % CHECK_TIMES[i])
	_check(hashes.all(func(value: String): return hashes.count(value) == 1), "四区間と空の区間を異なる画として確認")
	print("PIXELS ", JSON.stringify(hashes))


# 二往復で描画を温めた後、三往復の各フレームを実描画の通知まで計時する。
func _time_render(times: Array[float]) -> void:
	for warmup in 2:
		for at: float in times:
			_canvas.seek(at)
			await RenderingServer.frame_post_draw
	var elapsed := PackedFloat64Array()
	var switched := PackedFloat64Array()
	var stable := PackedFloat64Array()
	var gap := PackedFloat64Array()
	# ウォームアップの最後の画面を、最初の計測フレームの比較元にする。
	var previous := floori(times.back())
	for repetition in 3:
		for at: float in times:
			var start := Time.get_ticks_usec()
			_canvas.seek(at)
			await RenderingServer.frame_post_draw
			var ms := float(Time.get_ticks_usec() - start) / 1000.0
			elapsed.append(ms)
			var section := floori(at)
			if section == 4 or previous == 4:
				gap.append(ms)
			elif section != previous:
				switched.append(ms)
			else:
				stable.append(ms)
			previous = section
	_print_timing("TIMING", elapsed)
	_print_timing("TIMING_SWITCH", switched)
	_print_timing("TIMING_STABLE", stable)
	_print_timing("TIMING_GAP", gap)


# 偶数の中央値は中央二件の平均、95%点はその順位を切り上げた値を使う。
func _print_timing(label: String, samples: PackedFloat64Array) -> void:
	samples.sort()
	var middle := samples.size() >> 1
	var p50 := (samples[(samples.size() - 1) >> 1] + samples[middle]) * 0.5
	print("%s frames=%d p50_ms=%.3f p95_ms=%.3f" %
		[label, samples.size(), p50, samples[ceili(samples.size() * 0.95) - 1]])


# 失敗があれば計測値の採用を止め、終了値にも反映する。
func _check(ok: bool, what: String) -> bool:
	if not ok:
		_failures += 1
		printerr("NG: ", what)
	return ok
