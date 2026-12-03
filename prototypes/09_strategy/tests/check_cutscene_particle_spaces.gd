# 粒子の座標と地点が、保存と時刻評価から落ちないことを調べる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Battlefield := preload("res://scripts/battle_cutscene.gd")
const Map := preload("res://scripts/battle_map.gd")
var _good := 0
var _bad := 0


func _initialize() -> void:
	var legacy := _particle("legacy")
	var screen := _particle("snow")
	screen.space = "screen"
	var anchored := _particle("smoke")
	anchored.space = "battle"
	anchored.anchor = {"point": "river"}
	var shot := {"duration": 2.0, "tracks": [legacy, screen, anchored]}
	var copied: Dictionary = JSON.parse_string(JSON.stringify(shot))
	var frame := Cuts.sample(copied, 0.5)
	_check(Cuts.validate(copied).is_empty() and frame.particles[0].get("space", "camera") == "camera",
		"指定のない作品は演出カメラのまま")
	_check(frame.particles[1].get("space") == "screen", "保存後も画面固定を選ぶ")
	_check(frame.particles[2].get("space") == "battle"
		and frame.particles[2].get("anchor") == {"point": "river"}, "戦場の名前付き地点を保存して使う")
	_check(Cuts.particle_points(frame.particles[0]) == Cuts.particle_points(frame.particles[1])
		and Cuts.particle_points(frame.particles[1]) == Cuts.particle_points(frame.particles[2]),
		"三つの座標でも発生・粒の移動の計算を共用")
	var split := Cuts.split_track(copied, 2, 1.0, "next")
	_check(split.problem.is_empty() and Cuts.sample(split.shot, 1.2).particles[2].get("anchor") == {"point": "river"},
		"帯を分けても地点を維持")
	for bad_anchor: Variant in [{}, {"cell": [1, 1.5]}, {"point": " "}, {"cell": [0, -1]},
			{"cell": [0, 0], "point": "river"}]:
		anchored.anchor = bad_anchor
		_check(not Cuts.validate(shot).is_empty(), "まちがった地点形式は拒否")
	anchored.anchor = {"cell": [0, 0]}
	_check(Cuts.validate(shot).is_empty(), "端のゼロ番マスは有効")
	anchored.space = "screen"
	_check(not Cuts.validate(shot).is_empty(), "画面固定に戦場の地点は付かない")
	anchored.erase("anchor")
	anchored.space = "wrong"
	_check(not Cuts.validate(shot).is_empty(), "未知の座標は拒否")
	var map := Map.new()
	map.width = 16
	map.height = 16
	map.points = {"river": Vector2(3.5, 5.75)}
	_check(Battlefield.particle_anchor_cell({"point": "river"}, map) == Vector2(3.5, 5.75), "名前付き地点は地図の座標を使う")
	_check(Battlefield.particle_anchor_cell({"cell": [0, 0]}, map) == Vector2(0.5, 0.5)
		and Battlefield.particle_anchor_cell({"cell": [16, 16]}, map) == null, "ゼロ番と外側を判定する")
	map.points.clear()
	var parent := {"tracks": [{"id": "included", "kind": "composition", "shot": copied}]}
	var warnings := Battlefield.particle_anchor_issues(parent, map)
	_check(warnings.size() == 1 and warnings[0].contains("included / smoke") and warnings[0].contains("river"),
		"移設先に地点が欠けた場合、入れ子の使用箇所と名前を知らせる")
	print("粒子の座標　成功 %d、失敗 %d" % [_good, _bad])
	quit(int(_bad > 0))


func _particle(id: String) -> Dictionary:
	return {"id": id, "kind": "particle", "start": 0.0, "end": 2.0,
		"emitter": Cuts.EMITTER_DEFAULT.duplicate()}


func _check(ok: bool, label: String) -> void:
	if ok:
		_good += 1
	else:
		_bad += 1
		print("NG " + label)
