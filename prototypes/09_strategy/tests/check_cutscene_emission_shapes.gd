# 発生位置の形、巻き戻し、種、既存の点とプリセットの互換性を調べる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Presets := preload("res://scripts/strategy/cutscene_particle_presets.gd")
const CENTER := Vector2(600, 450)
const AT := 1.0
const HALF := Vector2(150, 55)
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var point := _shot({})
	var source: PackedVector3Array = _points(point, AT)
	_check(source.size() == 61 and _on_point(source, CENTER), "旧データは指定位置の一点から発生")
	var pulse := point.duplicate(true)
	pulse.tracks[0].emitter.merge({"continuous": false, "bursts": [[30, 24]]}, true)
	_check(_points(pulse, AT).size() == 24 and _on_point(_points(pulse, AT), CENTER), "旧データの一斉発生も一点")
	# 以前のコードが出す実数をログへ残し、同じ種と移動キーで差分を比較する。
	var legacy := point.duplicate(true)
	legacy.tracks[0].emitter.merge({"speed": 32.0, "spread": 65.0, "gravity": 80.0}, true)
	legacy.tracks[0].keys = {"x": [[0.0, 600.0], [1.2, 650.0]]}
	print("point_sha256=", _points(legacy, 1.21).to_byte_array().hex_encode().sha256_text())
	_test_shapes()
	_test_births()
	_test_input()
	print("check_cutscene_emission_shapes: 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _test_shapes() -> void:
	var line := _shot(_shape("line", false))
	var p: PackedVector3Array = _points(line, AT)
	var x_range := Vector2(INF, -INF)
	var on_line := true
	for point: Vector3 in p:
		var xy := _local(point)
		on_line = on_line and absf(xy.y) < 0.00001 and absf(xy.x) <= 1.00001
		x_range.x = minf(x_range.x, xy.x)
		x_range.y = maxf(x_range.y, xy.x)
	_check(on_line and x_range.x < -0.85 and x_range.y > 0.85, "回転した線の両端まで線上に分布する")
	for kind: String in ["ellipse", "rectangle"]:
		for fill: bool in [false, true]:
			var cloud: PackedVector3Array = _points(_shot(_shape(kind, fill)), AT)
			var within := true
			var interior := 0
			var near_edge := 0
			for point: Vector3 in cloud:
				var norm := _local(point)
				var distance := norm.length() if kind == "ellipse" else maxf(absf(norm.x), absf(norm.y))
				within = within and (distance <= 1.00001 if fill else absf(distance - 1.0) < 0.00001)
				if distance < 0.7:
					interior += 1
				if distance > 0.8:
					near_edge += 1
			_check(within and (interior > 14 and near_edge > 8 if fill else interior == 0),
				"%s は %s の範囲に分布する" % [kind, "面" if fill else "輪郭"])


func _test_births() -> void:
	var shaped := _shot(_shape("ellipse", true))
	var cache := Cuts.ParticleBirths.new()
	var first: PackedVector3Array = _points(shaped, AT, cache)
	_points(shaped, 1.6, cache)
	_points(shaped, 0.14, cache)
	_check(first == _points(shaped, AT, cache) and first == _points(shaped, AT),
		"巻き戻し後も同じ時刻に同じ絵を出し、出生キャッシュの有無は結果に影響しない")
	shaped.tracks[0].emitter.seed += 1
	_check(first != _points(shaped, AT, cache) and _points(shaped, AT, cache) == _points(shaped, AT), "種が変わると位置が変わる")
	shaped.tracks[0].emitter.emission.width *= 2
	_check(_points(shaped, AT, cache) == _points(shaped, AT) and first != _points(shaped, AT, cache),
		"同じ時刻で範囲を変えても前の出生位置を使わない")
	var fixed := _shot(_shape("line", false))
	var moving := fixed.duplicate(true)
	moving.tracks[0].keys = {"x": [[0.0, CENTER.x], [1.0, CENTER.x + 500.0]]}
	var fixed_points: PackedVector3Array = _points(fixed, AT)
	var moved: PackedVector3Array = _points(moving, AT)
	_check(is_equal_approx(moved[0].x, fixed_points[0].x) and absf(moved[-1].x - fixed_points[-1].x - 500.0) < 0.0001,
		"先に生まれた粒は元の場所、若い粒は動いた発生元に付く")
	var burst := _shot(_shape("rectangle", true))
	burst.tracks[0].emitter.merge({"continuous": false, "bursts": [[30, 24]]}, true)
	var event: PackedVector3Array = _points(burst, AT)
	_check(event.size() == 24 and event[0] != event[1] and event == _points(burst, AT, cache),
		"一斉発生も粒ごとに異なる位置を持ち、巻き戻して同じ位置に戻る")


func _test_input() -> void:
	var valid := _shot(_shape("rectangle", true))
	var png := Image.create_empty(2, 3, false, Image.FORMAT_RGBA8)
	png.fill(Color("#3cdd7f88"))
	valid.tracks[0].emitter.sprite = Cuts.ParticleSprites.pack_png(png.save_png_to_buffer()).sprite
	var preset := Presets.capture("四角い霧", valid.tracks[0])
	_check(preset.problem.is_empty() and preset.preset.emitter.has("emission") and preset.preset.emitter.has("sprite"),
		"画像つきの帯にも発生位置を含めてプリセットに保存できる")
	var decoded: Dictionary = JSON.parse_string(JSON.stringify(preset.preset))
	var copied := Presets.build_track(decoded, _shot({}).tracks[0])
	_check(copied.problem.is_empty() and copied.track.emitter.emission == decoded.emitter.emission
		and copied.track.emitter.sprite == decoded.emitter.sprite, "読み直したプリセットから画像と形を同時に戻す")
	for field: String in ["kind", "width", "height", "rotation", "fill"]:
		var broken := valid.duplicate(true)
		match field:
			"kind": broken.tracks[0].emitter.emission[field] = "cross"
			"width": broken.tracks[0].emitter.emission[field] = 0.0
			"height": broken.tracks[0].emitter.emission[field] = 100000.0
			"rotation": broken.tracks[0].emitter.emission[field] = INF
			"fill": broken.tracks[0].emitter.emission[field] = "true"
		_check(not Cuts.validate(broken).is_empty(), "範囲の不正な値を拒む " + field)


func _shot(emission: Dictionary) -> Dictionary:
	var emitter := Cuts.EMITTER_DEFAULT.duplicate(true)
	emitter.merge({"speed": 0.0, "gravity": 0.0, "rate": 60.0, "lifetime": 1.5}, true)
	if not emission.is_empty():
		emitter.emission = emission
	return {"duration": 2.0, "tracks": [{"id": "test", "kind": Cuts.PARTICLE, "start": 0.0, "end": 2.0,
		"emitter": emitter, "properties": {"x": CENTER.x, "y": CENTER.y}}]}


func _shape(kind: String, fill: bool) -> Dictionary:
	return {"kind": kind, "width": HALF.x * 2, "height": HALF.y * 2, "rotation": 33.0, "fill": fill}


func _local(point: Vector3) -> Vector2:
	return (Vector2(point.x, point.y) - CENTER).rotated(deg_to_rad(-33.0)) / HALF


func _on_point(points: PackedVector3Array, pos: Vector2) -> bool:
	for point: Vector3 in points:
		if Vector2(point.x, point.y) != pos:
			return false
	return true


func _points(shot: Dictionary, at: float, cache: Cuts.ParticleBirths = null) -> PackedVector3Array:
	return Cuts.particle_points(Cuts.sample(shot, at).particles[0], cache)


func _check(value: bool, label: String) -> void:
	if value:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
