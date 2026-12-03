# どの再生順や曲線編集でも、出生の再利用が従来の座標と透明度を変えないことを調べる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")

var _passed := 0
var _failed := 0


func _initialize() -> void:
	var moving := _fixture(true)
	var still := _fixture(false)
	_check("発生位置の固定と曲線の両方が保存できる", Cuts.validate(moving).is_empty() and Cuts.validate(still).is_empty())
	_check("固定位置の始点・境界・順再生・巻き戻し", _matches_seeks(still, [0.0, 0.1, 0.10001, 1.0, 4.1, 9.2, 4.1, 0.1]))
	_check("早い出生、同じ時刻、寿命境界、長距離の逆シークで曲線位置が完全一致",
		_matches_seeks(moving, [0.1, 0.1 + 1.0 / 60.0, 0.136, 0.77, 0.77, 3.171, 4.1 - 1e-10,
			4.1, 4.1 + 1e-10, 17.8, 39.57, 10.25, 0.77, 39.57]))
	_check_reuse(moving)
	_check_edited_bases(still)
	_check_edited_keys(moving)
	_check_edited_emitter(moving)
	_check_split(moving)
	_check_collisions()
	var quiet := _fixture(false)
	quiet.tracks[0].emitter.rate = 1
	quiet.tracks[0].emitter.lifetime = 0.1
	var quiet_at := _frame(quiet, 0.6)
	_check("新しい粒がまだなく以前の粒も消えたコマは空",
		Cuts.particle_points(quiet_at, Cuts.ParticleBirths.new()).is_empty() and Cuts.particle_points(quiet_at).is_empty())
	print("カットシーンの粒子出生キャッシュ：成功%d 失敗%d" % [_passed, _failed])
	quit(int(_failed > 0))


func _fixture(moving: bool) -> Dictionary:
	var emitter := Cuts.EMITTER_DEFAULT.duplicate()
	emitter.merge({"rate": 60, "lifetime": 4.0, "angle": 191.23, "spread": 119.11,
		"speed": 391.29, "gravity": -193.12, "seed": 49221}, true)
	var keys := {}
	if moving:
		keys = {"x": [[0.002, 111.29, "curve", [0.65, 0.1, 0.28, 0.89]], [0.91, 902.4, "step"],
			[1.82, 179.25, "in"], [3.17, 1201.0], [14.4, 400.7, "out"], [24.5, 3.1]],
			"y": [[0.1, 205.71, "linear"], [0.66, 437.22, "curve", [0.31, 0.88, 0.91, 0.99]],
				[1.17, 42.8, "inout"], [11.0, 633.21]]}
	return {"duration": 42.0, "tracks": [{"id": "dust", "kind": Cuts.PARTICLE,
		"start": 0.1, "end": 42.0, "properties": {"x": 713.21, "y": 409.13, "opacity": 0.63},
		"keys": keys, "emitter": emitter}]}


func _frame(shot: Dictionary, at: float) -> Dictionary:
	return Cuts.sample(shot, at).particles[0]


func _matches_seeks(shot: Dictionary, times: Array) -> bool:
	var cache := Cuts.ParticleBirths.new()
	for at: float in times:
		if at < float(shot.tracks[0].start):
			if not Cuts.sample(shot, at).particles.is_empty():
				return false
			continue
		var frame := _frame(shot, at)
		var expected := Cuts.particle_points(frame)
		if expected.is_empty() or Cuts.particle_points(frame, cache).to_byte_array() != expected.to_byte_array():
			return false
	return true


func _check_reuse(shot: Dictionary) -> void:
	var cache := Cuts.ParticleBirths.new()
	var track: Dictionary = shot.tracks[0]
	var initial := cache.update_track(track)
	var frame := _frame(shot, 4.1)
	var first := Cuts.particle_points(frame, cache)
	var unchanged := not cache.update_track(track)
	var previous := cache._ordinals.duplicate()
	var next := _frame(shot, 4.1 + 1.0 / 60.0)
	var match_next := Cuts.particle_points(next, cache).to_byte_array() == Cuts.particle_points(next).to_byte_array()
	var retained := 0
	for i in previous.size():
		if previous[i] >= 0 and previous[i] == cache._ordinals[i]:
			retained += 1
	_check("再生を一コマ進めても既存の出生を引き継ぐ",
		initial and unchanged and retained >= first.size() - 1 and match_next)
	var jump := _frame(shot, 38.1)
	Cuts.particle_points(jump, cache)
	_check("遠くへ移動しても出生数を無制限に保存しない",
		cache._ordinals.size() <= 242 and cache._ordinals[0] > 240)


func _check_edited_bases(shot: Dictionary) -> void:
	var cache := Cuts.ParticleBirths.new()
	var before := Cuts.particle_points(_frame(shot, 1.17), cache).to_byte_array()
	var track: Dictionary = shot.tracks[0]
	track.properties.x += 37.25
	var changed := cache.update_track(track)
	var after := _frame(shot, 1.17)
	_check("同じコマで固定の出生位置を書き換えると入れ替わる",
		changed and before != Cuts.particle_points(after).to_byte_array()
		and Cuts.particle_points(after, cache).to_byte_array() == Cuts.particle_points(after).to_byte_array())


func _check_edited_keys(shot: Dictionary) -> void:
	var cache := Cuts.ParticleBirths.new()
	var frame := _frame(shot, 1.17)
	var before := Cuts.particle_points(frame, cache).to_byte_array()
	var track: Dictionary = shot.tracks[0]
	track.keys.x[0][3][1] = 0.71
	var again := _frame(shot, 1.17)
	var changed := cache.update_track(track)
	_check("同じコマで現在位置を変えず過去の出生曲線だけを編集できる",
		again.pose.x == frame.pose.x and changed and before != Cuts.particle_points(again).to_byte_array()
		and Cuts.particle_points(again, cache).to_byte_array() == Cuts.particle_points(again).to_byte_array())


func _check_edited_emitter(shot: Dictionary) -> void:
	var cache := Cuts.ParticleBirths.new()
	var track: Dictionary = shot.tracks[0]
	cache.update_track(track)
	var old: PackedByteArray = Cuts.particle_points(_frame(shot, 2.42), cache).to_byte_array()
	track.emitter.seed += 1
	track.emitter.angle += 0.23
	track.emitter.spread -= 9.21
	track.emitter.rate = 31
	track.emitter.lifetime = 2.25
	var changed := cache.update_track(track)
	var frame := _frame(shot, 2.42)
	var updated := Cuts.particle_points(frame, cache).to_byte_array()
	_check("発生数・寿命・向き・種を書き換えても従来の計算と完全一致",
		changed and old != updated and updated == Cuts.particle_points(frame).to_byte_array())
	track.emitter.speed -= 2.3
	track.emitter.gravity += 1.24
	changed = cache.update_track(track)
	frame = _frame(shot, 2.42)
	var revised := Cuts.particle_points(frame, cache).to_byte_array()
	_check("速さと重力だけを調整しても描き直しを知らせる",
		changed and updated != revised and revised == Cuts.particle_points(frame).to_byte_array())


func _check_split(shot: Dictionary) -> void:
	var parts := Cuts.split_track(shot, 0, 22.0 / 60.0, "dust_continues")
	if not parts.problem.is_empty():
		_check("分割とJSON再読込で出生の時計を保つ", false)
		return
	var restored: Dictionary = JSON.parse_string(JSON.stringify(parts.shot))
	var cache := Cuts.ParticleBirths.new()
	for at: float in [0.32, 22.0 / 60.0, 0.38, 7.91, 0.32, 40.3]:
		var expected := Cuts.particle_points(_frame(shot, at)).to_byte_array()
		if Cuts.particle_points(_frame(restored, at), cache).to_byte_array() != expected:
			_check("分割とJSON再読込で出生の時計を保つ", false)
			return
	_check("分割とJSON再読込で出生の時計を保つ", true)


func _check_collisions() -> void:
	var shot := _fixture(false)
	var track: Dictionary = shot.tracks[0]
	track.emitter.merge({"angle": 180.0, "spread": 0.0, "speed": 720.0,
		"gravity": 0.0, "rate": 4, "lifetime": 2.0}, true)
	var cache := Cuts.ParticleBirths.new()
	var at := 1.35
	var frame := _frame(shot, at)
	var free := Cuts.particle_points(frame, cache)
	var wall := {"shape": "segment", "response": "bounce",
		"a": [0.0, 600.0], "b": [1920.0, 600.0], "restitution": 0.7}
	track.emitter.colliders = [wall]
	var compared := true
	var removed := 0
	for response: String in ["bounce", "stop", "remove"]:
		wall.response = response
		frame = _frame(shot, at)
		var changed := cache.update_track(track)
		var expected := Cuts.particle_points(frame)
		var current := Cuts.particle_points(frame, cache)
		var edges := cache._segments
		var reverse := _frame(shot, 0.32)
		var same_after_reverse := Cuts.particle_points(reverse, cache).to_byte_array() == Cuts.particle_points(reverse).to_byte_array()
		compared = compared and changed and is_same(cache._segments, edges) and same_after_reverse \
			and current.to_byte_array() == expected.to_byte_array() and current.to_byte_array() != free.to_byte_array()
		removed = current.size()
	_check("反射・停止・消滅と巻き戻しで座標、順序、残る粒が一致",
		compared and removed > 0 and removed < free.size())
	wall.a[1] = 800.0
	wall.b[1] = 800.0
	var changed := cache.update_track(track)
	frame = _frame(shot, at)
	var later := Cuts.particle_points(frame, cache)
	_check("同じコマで壁の座標を直接編集すると残る粒が入れ替わる",
		changed and later.size() > removed
		and later.to_byte_array() == Cuts.particle_points(frame).to_byte_array())


func _check(title: String, ok: bool) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("失敗　", title)
