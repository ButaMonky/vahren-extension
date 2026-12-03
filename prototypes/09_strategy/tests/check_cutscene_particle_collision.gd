# 演出専用の粒子が線・四角に当たる時刻と、台本を読み直した描画用の値を確認する。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const SOLVER_PATH := "res://scripts/strategy/cutscene_particle_collision.gd"

var _solver: Script
var _ok := 0
var _ng := 0


func _initialize() -> void:
	# 評価器を追加する前でも、既存の演出の経路を通して不足を確認する。
	if ResourceLoader.exists(SOLVER_PATH):
		_solver = load(SOLVER_PATH)
	if _check(_solver != null, "線と四角を時刻から評価する"):
		_check_colliders()
		_check_trajectory()
		_check_ties_and_limits()
	_check_shot()
	print("演出粒子の衝突　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


# 境界値と不正な線・四角を検査し、個数の上限は作者が置く形で数える。
func _check_colliders() -> void:
	var segment := _collider("segment", Vector2(-1920, -1080), Vector2(3840, 2160))
	var rect := _collider("rect", Vector2(20, 30), Vector2(40, 50), "stop", 0.0)
	_check(_solver.valid([]) and _solver.valid([segment, rect]), "空・線・四角、座標と反発の境界を受け付ける")
	_check(not _solver.valid(null) and not _solver.valid(segment) and not _solver.valid([0]),
		"配列と衝突の辞書の型を検査する")
	var full: Array = []
	full.resize(8)
	full.fill(rect)
	_check(_solver.valid(full), "8個の四角を使える")
	full.append(segment)
	_check(not _solver.valid(full), "作者が置く形は9個以上にしない")
	_check(not _solver.valid([_collider("segment", Vector2.ONE, Vector2.ONE)])
		and not _solver.valid([_collider("rect", Vector2.ZERO, Vector2(0, 16))])
		and not _solver.valid([_collider("rect", Vector2.ZERO, Vector2(16, 0))]),
		"一点の線と幅や高さのない四角を拒む")
	for invalid: Array in [["a", [3840.1, 0]], ["b", [0, 2160.1]], ["a", [-1920.1, 0]],
			["b", [0, -1080.1]], ["b", [INF, 0]], ["a", [0, NAN]], ["b", [true, 0]],
			["a", [0, 1, 2]], ["a", "0,1"], ["shape", "ellipse"], ["response", "damage"],
			["restitution", -0.1], ["restitution", 1.1], ["restitution", "1"]]:
		var malformed := segment.duplicate()
		malformed[invalid[0]] = invalid[1]
		_check(not _solver.valid([malformed]), "%s の無効な値 %s を拒む" % invalid)


# 飛んでいる途中、加速する面への接触、各反応、範囲外の通過を調べる。
func _check_trajectory() -> void:
	var floor := _collider("segment", Vector2(-200, 100), Vector2(200, 100), "bounce", 0.5)
	var origin := Vector2(10, 0)
	var velocity := Vector2(20, 0)
	var gravity := Vector2(0, 200)
	var segments: Array = _solver.prepare([floor])
	_expect_position(_solver.position(origin, velocity, gravity, 0.5, segments),
		Vector2(20, 25), "接触前の加速運動")
	_expect_position(_solver.position(origin, velocity, gravity, 1.0, segments),
		Vector2(30, 100), "加速で床へちょうど到達する")
	_expect_position(_solver.position(origin, velocity, gravity, 1.25, segments),
		Vector2(35, 81.25), "反発が法線速度にだけ効き、残り時間も加速する")
	floor.response = "stop"
	segments = _solver.prepare([floor])
	_expect_position(_solver.position(origin, velocity, gravity, 2.0, segments),
		Vector2(30, 100), "止まる粒は接触位置に留まる")
	floor.response = "remove"
	segments = _solver.prepare([floor])
	_check(_solver.position(origin, velocity, gravity, 0.99, segments) is Vector2
		and _solver.position(origin, velocity, gravity, 1.0, segments) == null
		and _solver.position(origin, velocity, gravity, 3.0, segments) == null,
		"消える粒は接触した瞬間から表示しない")
	var short_floor := _collider("segment", Vector2(-5, 30), Vector2(5, 30), "remove")
	_expect_position(_solver.position(origin, velocity, gravity, 1.0, _solver.prepare([short_floor])),
		Vector2(30, 100), "有限な線分の延長では衝突しない")
	var diagonal := _collider("segment", Vector2.ZERO, Vector2(100, 100))
	_expect_position(_solver.position(Vector2(30, 0), Vector2(0, 60), Vector2.ZERO, 0.75, _solver.prepare([diagonal])),
		Vector2(45, 30), "斜めの線分の入射を斜めの法線で反射する")
	# y − x = 30(t − 1)^2。線分を横切らず、1秒の一点だけで触れる。
	var tangent := _collider("segment", Vector2.ZERO, Vector2(400, 400), "remove")
	_check(_solver.position(Vector2(155, 185), Vector2(50, -10), Vector2(0, 60), 1.5,
		_solver.prepare([tangent])) == null, "加速して斜めの線分に一度だけ触れる粒も消える")
	var rectangle := _collider("rect", Vector2(50, 10), Vector2(70, 30), "remove")
	segments = _solver.prepare([rectangle])
	_check(_solver.position(Vector2(0, 20), Vector2(100, 0), Vector2.ZERO, 0.5, segments) == null,
		"四角の外から入る粒が一番近い辺で消える")
	_expect_position(_solver.position(Vector2(0, 31), Vector2(100, 0), Vector2.ZERO, 1.0, segments),
		Vector2(100, 31), "四角の隣を通る粒は消えない")


# 同時接触や短い区間での反射を試し、粒が面の外へ抜けないことを確かめる。
func _check_ties_and_limits() -> void:
	var corner := _collider("rect", Vector2.ZERO, Vector2(50, 50))
	var segments: Array = _solver.prepare([corner])
	_expect_position(_solver.position(Vector2(25, 25), Vector2(100, 100), Vector2.ZERO, 0.3, segments),
		Vector2(45, 45), "四角の角に同時接触した粒は二本の法線で反射する")
	var stop := _collider("segment", Vector2(0, 50), Vector2(100, 50), "stop")
	var remove := _collider("segment", Vector2(50, 0), Vector2(50, 100), "remove")
	segments = _solver.prepare([stop, remove])
	var tie_pos: Variant = _solver.position(Vector2(25, 25), Vector2(100, 100), Vector2.ZERO, 0.5, segments)
	_solver.position(Vector2(25, 25), Vector2(100, 100), Vector2.ZERO, 1.0, segments)
	_check((tie_pos == null or _near(tie_pos, Vector2(50, 50)))
		and _solver.position(Vector2(25, 25), Vector2(100, 100), Vector2.ZERO, 0.5, segments) == tie_pos,
		"違う反応の同時接触も同じ設定に戻れば同じ結果")
	var resting := _collider("segment", Vector2(-200, 100), Vector2(200, 100), "bounce", 0.0)
	segments = _solver.prepare([resting])
	var rest: Variant = _solver.position(Vector2.ZERO, Vector2(20, 0), Vector2(0, 200), 2.0, segments)
	_check(rest is Vector2 and is_equal_approx(rest.y, 100.0)
		and _solver.position(Vector2.ZERO, Vector2(20, 0), Vector2(0, 200), 2.0, segments) == rest,
		"反発ゼロで重力が続いても床を抜けず、見直しても同じ")
	var left := _collider("segment", Vector2(-1, -10), Vector2(-1, 10))
	var right := _collider("segment", Vector2(1, -10), Vector2(1, 10))
	var repeated: Variant = _solver.position(Vector2.ZERO, Vector2(1200, 0), Vector2.ZERO, 4.0,
		_solver.prepare([left, right]))
	_check(repeated is Vector2 and repeated.is_finite() and absf(repeated.x) <= 1.001,
		"狭い区間で反射を重ねても、両端の外へ飛ばず有限な位置で止まる")


# 実際の演出の帯にも、衝突がある場合と無い場合の値が届く。
func _check_shot() -> void:
	var emitter := {"rate": 1, "lifetime": 4.0, "angle": 180, "spread": 0,
		"speed": 40, "gravity": 80, "seed": 81}
	var track := {"id": "sparks", "kind": "particle", "start": 1.0, "end": 5.0,
		"emitter": emitter, "properties": {"x": 100.0, "y": 100.0}}
	var shot := {"duration": 5.0, "tracks": [track]}
	_check(Cuts.validate(shot).is_empty(), "従来の台本をそのまま読める")
	var old := _points(shot, 2.25)
	_check(old.size() == 2 and _has_point(old, Vector3(100, 212.5, 0.6875))
		and _has_point(old, Vector3(100, 112.5, 0.9375)), "衝突設定がない従来の座標と透明度")
	emitter.colliders = []
	_check(Cuts.validate(shot).is_empty() and _points(shot, 2.25) == old,
		"空の衝突設定は従来の発生や計算を変えない")
	var floor := _collider("segment", Vector2(0, 180), Vector2(1920, 180), "bounce", 0.5)
	emitter.colliders.append(floor)
	_check(Cuts.validate(shot).is_empty(), "火花の演出で床の設定を保存できる")
	var before := _points(shot, 1.5)
	_check(before.size() == 1 and _has_point(before, Vector3(100, 130, 0.875)), "床に届く前の火花は加速運動")
	var bounced := _points(shot, 2.25)
	_check(bounced.size() == 2 and _has_point(bounced, Vector3(100, 167.5, 0.6875))
		and _has_point(bounced, Vector3(100, 112.5, 0.9375)), "二粒のうち床に着いた火花だけが反射する")
	_points(shot, 4.0)
	_check(_points(shot, 1.5) == before and _points(shot, 2.25) == bounced,
		"時間を前後に動かしても、入射前と反射後の値は再現される")
	var restored: Dictionary = JSON.parse_string(JSON.stringify(shot))
	_check(Cuts.validate(restored).is_empty() and _points(restored, 2.25) == bounced,
		"台本をJSONに保存して読み直しても反射後の値が一致")
	floor.response = "stop"
	var stopped := _points(shot, 2.25)
	_check(stopped.size() == 2 and _has_point(stopped, Vector3(100, 180, 0.6875)),
		"止まる火花は床の位置で透明度だけ進む")
	floor.response = "remove"
	var removed := _points(shot, 2.25)
	_check(removed.size() == 1 and _has_point(removed, Vector3(100, 112.5, 0.9375)),
		"消えた火花は描画用の点の配列に残らない")
	floor.response = "damage"
	_check(not Cuts.validate(shot).is_empty(), "演出の反応に戦闘のダメージなどの値を指定できない")


# 台本の形式で、反応を付けた線または四角を作る。
func _collider(shape: String, a: Vector2, b: Vector2, response := "bounce", restitution := 1.0) -> Dictionary:
	return {"shape": shape, "a": [a.x, a.y], "b": [b.x, b.y], "response": response, "restitution": restitution}


# 通常の場面と同じ処理で描画する点を求める。
func _points(shot: Dictionary, at: float) -> PackedVector3Array:
	var particles: Array = Cuts.sample(shot, at).particles
	return Cuts.particle_points(particles[0]) if not particles.is_empty() else PackedVector3Array()


# 順序には頼らず、粒の位置と透明度がそろうことを調べる。
func _has_point(points: PackedVector3Array, expected: Vector3) -> bool:
	for point: Vector3 in points:
		if point.is_equal_approx(expected):
			return true
	return false


# 消えていない値を指定座標と比べる。
func _near(actual: Variant, expected: Vector2) -> bool:
	return actual is Vector2 and actual.is_equal_approx(expected)


# 一致しなければ座標を確認できるようにする。
func _expect_position(actual: Variant, expected: Vector2, label: String) -> void:
	_check(_near(actual, expected), "%s（実際 %s、期待 %s）" % [label, actual, expected])


# 失敗した条件だけを表示する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + label)
	return ok
