# 横風と抵抗を指定した発生器を、旧作品と同じ演出再生の入口から調べる。
# 時刻ごとの座標、衝突後の軌跡、出生キャッシュを使った巻き戻しを照合する。
extends "res://tests/check_cutscene_particle_collision.gd"


# 物理量・保存形式・シークと衝突を、それぞれ独立した台本で確認する。
func _initialize() -> void:
	_check_air_motion()
	_check_wind_validation()
	_check_wind_seek()
	_check_wind_collision()
	print("演出粒子の風と抵抗　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


# 散りのない一粒を (100,100) から真上に飛ばす、風が未設定の旧形式。
func _wind_shot() -> Dictionary:
	return {"duration":6.0, "tracks":[{"id":"sparks", "kind":"particle", "start":0.0, "end":6.0,
		"properties":{"x":100.0, "y":100.0}, "emitter":{"rate":1, "lifetime":4.0, "angle":0.0,
		"spread":0.0, "speed":100.0, "gravity":80.0, "seed":91}}]}


# 初速、重力、風と抵抗の解析解で 0.5 秒後の最初の粒を照合する。
func _check_air_motion() -> void:
	var shot := _wind_shot()
	var emitter: Dictionary = shot.tracks[0].emitter
	var legacy := _points(shot, 0.5)
	_check(Cuts.validate(shot).is_empty() and _has_point(legacy, Vector3(100, 60, 0.875)),
		"風の記録がない旧作品は従来の重力軌道と透明度で再生する")
	emitter.merge({"wind_angle":90.0, "wind_strength":0.0, "drag":0.0})
	_check(_points(shot, 0.5) == legacy, "無風・抵抗ゼロの明示は旧作品と完全に一致")
	emitter.wind_strength = 120.0
	_check(_has_point(_points(shot, 0.5), Vector3(115, 60, 0.875)), "右向きの風で横位置だけが15pxずれる")
	emitter.wind_angle = 0.0
	_check(_has_point(_points(shot, 0.5), Vector3(100, 45, 0.875)), "真上の風は重力と逆向きに働く")
	emitter.wind_angle = 90.0
	emitter.drag = 2.0
	_check(_has_point(_points(shot, 0.5), Vector3(111.03638, 75.75156, 0.875)),
		"初速・横風・重力を含む線形抵抗の解析値に一致")
	emitter.drag = 0.00000001
	_check(_has_point(_points(shot, 0.5), Vector3(115, 60, 0.875)), "微小な抵抗では分母の桁落ちで軌道が飛ばない")


# 三つの任意項目を個別に保存でき、型・有限値・境界の検査が適用される。
func _check_wind_validation() -> void:
	for spec: Array in [["wind_angle", 360.0], ["wind_strength", 1200.0], ["drag", 10.0]]:
		var shot := _wind_shot()
		var emitter: Dictionary = shot.tracks[0].emitter
		var field: String = spec[0]
		for valid: float in [0.0, float(spec[1])]:
			emitter[field] = valid
			_check(Cuts.validate(shot).is_empty(), "%s を単独指定した境界値 %s を受け付ける" % [field, valid])
		for invalid: Variant in [-0.01, float(spec[1]) + 0.01, INF, NAN, "1", true, null]:
			emitter[field] = invalid
			_check(not Cuts.validate(shot).is_empty(), "%s の無効な値 %s を拒む" % [field, invalid])


# 順再生・逆方向・同一時刻の反復、設定変更とJSONの再読込を同じ粒の配列で比較する。
func _check_wind_seek() -> void:
	var shot := _wind_shot()
	var track: Dictionary = shot.tracks[0]
	track.emitter.merge({"wind_angle":248.0, "wind_strength":71.0, "drag":0.8})
	track.emitter.rate = 8
	track.emitter.spread = 42.0
	track.keys = {"x":[[0.0, 100.0], [3.0, 200.0]]}
	var cache := Cuts.ParticleBirths.new()
	var expected := _points(shot, 1.25)
	for at: float in [1.25, 1.25, 3.8, 5.9, 0.2, 1.25]:
		var frame: Dictionary = Cuts.sample(shot, at).particles[0]
		_check(Cuts.particle_points(frame, cache) == _points(shot, at), "シーク %.2f 秒の出生キャッシュと直接計算が一致" % at)
	var frame: Dictionary = Cuts.sample(shot, 1.25).particles[0]
	track.emitter.wind_angle = 112.0
	var changed := Cuts.particle_points(frame, cache)
	_check(changed != expected and changed == _points(shot, 1.25), "同じ時刻で風向きを編集しても古い軌道を表示しない")
	var restored: Dictionary = JSON.parse_string(JSON.stringify(shot))
	_check(Cuts.validate(restored).is_empty() and _points(restored, 1.25) == changed,
		"風と抵抗を持つ作品を保存し直しても同じ粒を再現")


# 右へ進む粒に対し、空気抵抗で変わる接触時刻と反射後の速度減衰を別々に測る。
func _check_wind_collision() -> void:
	var shot := _wind_shot()
	var emitter: Dictionary = shot.tracks[0].emitter
	emitter.angle = 90.0
	emitter.gravity = 0.0
	emitter.drag = 1.0
	emitter.colliders = [_collider("segment", Vector2(140, 0), Vector2(140, 200), "remove")]
	_check(_has_point(_points(shot, 0.5), Vector3(139.34694, 100, 0.875)) and _points(shot, 0.6).is_empty(),
		"抵抗で減速した粒は0.5秒には壁の手前にあり0.6秒には消える")
	emitter.wind_angle = 90.0
	emitter.wind_strength = 100.0
	emitter.colliders = [_collider("segment", Vector2(125, 0), Vector2(125, 200))]
	var points := _points(shot, 0.5)
	_check(points.size() == 1 and Vector2(points[0].x, points[0].y).distance_to(Vector2(105.76016, 100)) < 0.03,
		"風と抵抗がつり合う速度で壁に当たり、反射後も同じ風と抵抗を受ける")
	# 向かい風で折り返す。往路は線分の外を通り、復路だけが短い壁に当たる。
	var wall := _collider("segment", Vector2(40, 36), Vector2(40, 72), "stop", 0.0)
	var stopped: Variant = Cuts.ParticleCollision.position(Vector2.ZERO, Vector2(240, 60),
		Vector2(-400, 60), 1.2, Cuts.ParticleCollision.prepare([wall]), 1.0)
	_check(stopped is Vector2 and stopped.distance_to(Vector2(40, 43.5215)) < 0.01,
		"線分の延長を二度横切るときも二度目の有効な接触を見つける")
