# 粒子帯の合成指定が、保存・分割・時刻評価で同じ形を保つことを確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
var _good := 0
var _bad := 0


func _initialize() -> void:
	var root_shot := {"duration": 2.0, "tracks": [_emitter("smoke"), _emitter("spark"), _emitter("ash")]}
	var old := Cuts.sample(root_shot, 0.5)
	_check(Cuts.validate(root_shot).is_empty() and old.particles.all(
		func(frame: Dictionary) -> bool: return frame.get("blend", "normal") == "normal"), "従来の帯は通常合成")
	_check(not root_shot.tracks[0].has("blend") and not root_shot.tracks[1].has("blend"), "下見は通常指定を台本に書き足さない")
	root_shot.tracks[1].blend = "add"
	var reopened: Dictionary = JSON.parse_string(JSON.stringify(root_shot))
	var current := Cuts.sample(reopened, 0.5)
	_check(Cuts.validate(reopened).is_empty() and current.particles.map(
		func(frame: Dictionary) -> String: return frame.get("blend", "normal")) == ["normal", "add", "normal"],
		"再読込後も指定した発生器だけ加算になり、前後の帯順も保つ")
	_check(Cuts.particle_points(old.particles[1]) == Cuts.particle_points(current.particles[1]),
		"合成方法を変えても粒の発生と移動は同じ")
	var split := Cuts.split_track(reopened, 1, 1.0, "spark_end")
	if _check(String(split.get("problem", "")).is_empty(), "加算の帯を分割"):
		var end := Cuts.sample(split.shot, 1.25)
		_check(end.particles[1].id == "spark_end" and end.particles[1].get("blend") == "add",
			"後半にも元帯の合成方法を引き継ぐ")
	for unsupported: Variant in ["screen", "multiply", true]:
		reopened.tracks[1].blend = unsupported
		_check(not Cuts.validate(reopened).is_empty(), "粒子に対応しない合成を拒否 " + str(unsupported))
	print("粒子の合成の計算　成功 %d、失敗 %d" % [_good, _bad])
	quit(int(_bad > 0))


func _emitter(id: String) -> Dictionary:
	return {"id": id, "kind": "particle", "start": 0.0, "end": 2.0,
		"emitter": {"rate": 3.0, "lifetime": 2.0, "angle": 15.0, "spread": 20.0, "speed": 5.0,
			"gravity": 1.0, "seed": 3}}


func _check(ok: bool, title: String) -> bool:
	if ok:
		_good += 1
	else:
		_bad += 1
		print("NG " + title)
	return ok
