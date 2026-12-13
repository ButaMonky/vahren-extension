# #818 鉄砲水：当たり判定の「流され方」（sweep）を確かめる。
#   none（欄が無いときも）＝今まで通り、押されながら自分の場所へ歩いて戻る。
#   carry＝中にいる間は自分で歩かない（押す力だけで動く）。weaken＝歩きが walk_scale 倍に弱まる。
#   途中保存（F5）の後も流され方が残ること、エディターの欄に出ることも確かめる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Schema := preload("res://scripts/editor/gimmick_schema.gd")

var _data := {}
var _success := 0
var _failure := 0


func _initialize() -> void:
	_data = Loader.load_all()
	_run()
	print("鉄砲水の流され方（#818）　成功 %d、失敗 %d" % [_success, _failure])
	quit(int(_failure != 0))


# 兵（隊長の後ろ、2行目）だけが入る横長の当たり判定を2つ：1〜2秒は右へ 6 マス/秒で押し、2〜4秒は押さない（まだ水の中）。
func _gimmicks(extra: Dictionary) -> Array:
	var push := {"type": "hazard", "t0": 1.0, "t1": 2.0, "shape": "rect", "rect": [[0, 2], [39, 2]], "dps": 0,
		"push": [6, 0]}
	var still := {"type": "hazard", "t0": 2.0, "t1": 4.0, "shape": "rect", "rect": [[0, 2], [39, 2]], "dps": 0,
		"push": [0, 0]}
	push.merge(extra, true)
	still.merge(extra, true)
	return [{"name": "鉄砲水", "tracks": [push, still]}]


func _fixture(extra: Dictionary) -> Sim:
	var raw := Map.blank_dict(40, 14)
	raw.terrain_palette = {"g": "grass"}
	var board := Map.new()
	board.setup(raw, _data.terrains, _data.rules, _data.objects)
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 8.5, "y": 3.5, "facing": [0, 1],
			"troops": [{"type": "soldier", "count": 1}], "hold": true},
		{"team": 1, "leader": "soldier", "x": 38.5, "y": 12.5, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var sim := Sim.new()
	sim.setup(board, stage, _data.units, _data.rules, 818, _gimmicks(extra), _data.effects, _data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _step_to(sim: Sim, tick: int) -> void:
	while sim.tick < tick:
		sim.step()


# 押された距離（30〜59 刻み）と、押さない水の中で戻った距離（60〜119 刻み）。兵の番号は 1。
func _measure(extra: Dictionary) -> Dictionary:
	var sim := _fixture(extra)
	_step_to(sim, 29)
	var x29 := sim.pos[1].x
	_step_to(sim, 59)
	var x59 := sim.pos[1].x
	_step_to(sim, 119)
	var x119 := sim.pos[1].x
	print("  %s 押された %.3f マス、戻った %.3f マス" % [str(extra), x59 - x29, x59 - x119])
	return {"pushed": x59 - x29, "returned": x59 - x119, "pos": sim.pos}


func _run() -> void:
	var probe := _fixture({})
	_check(probe.squad_of[1] == 0 and int(floor(probe.pos[1].y)) == 2 and int(floor(probe.pos[0].y)) == 3,
		"準備：兵だけが当たり判定の行にいて、隊長は外")
	var missing := _measure({})
	var none := _measure({"sweep": "none"})
	var carry := _measure({"sweep": "carry"})
	var weak := _measure({"sweep": "weaken"})
	var weak_half := _measure({"sweep": "weaken", "walk_scale": 0.6})
	var unknown := _measure({"sweep": "そのほか"})
	_check(missing.pos == none.pos and missing.pushed == none.pushed and missing.returned == none.returned,
		"欄が無いときは none と同じ（今まで通り）")
	_check(unknown.pos == none.pos, "知らない値は none として扱う")
	_check(none.pushed > 2.0 and none.pushed < 5.5 and none.returned > 3.0,
		"none：押されながら逆向きに歩き、押す力が消えると歩いて戻る")
	_check(absf(carry.pushed - 6.0) < 0.05, "carry：自分で歩かず、押す力のとおり 6 マス流される")
	_check(absf(carry.returned) < 0.000001, "carry：当たり判定の中にいる間は歩いて戻らない")
	_check(weak.pushed > none.pushed and weak.pushed < carry.pushed, "weaken：押される距離は none と carry の間")
	_check(weak.returned > 0.1 and weak.returned < none.returned * 0.5, "weaken（既定 0.3 倍）：戻る歩きが遅い")
	_check(weak_half.returned > weak.returned and weak_half.returned < none.returned,
		"weaken の walk_scale を上げると戻りが速くなる")
	_check_checkpoint()
	_check_schema()


# 途中保存（F5）：水の中で止まっている所で保存し、別の計算へ戻しても続きが同じで、歩き出さない。
func _check_checkpoint() -> void:
	var a := _fixture({"sweep": "carry"})
	var b := _fixture({"sweep": "carry"})
	if not _check(a.prepare_checkpoint() and b.prepare_checkpoint(), "途中保存の準備"):
		return
	_step_to(a, 90)
	var x90 := a.pos[1].x
	var saved := a.capture_checkpoint()
	if not _check(not saved.is_empty() and b.restore_checkpoint(saved), "水の中（carry）で保存して別の計算へ戻す"):
		return
	_check(b.tick == a.tick and b.pos == a.pos, "戻した直後の位置と刻みが同じ")
	for i in 20:
		a.step()
		b.step()
	_check(b.pos == a.pos and a.pos[1].x == x90, "戻した後も中にいる間は歩かない（保存元と同じ）")
	# C++ の途中保存の中身にも流され方が入る（欄の無い当たり判定の計算へ戻しても carry のまま）。
	var c := _fixture({})
	var d := _fixture({"sweep": "carry"})
	_step_to(d, 70)
	var bytes: PackedByteArray = d.native.capture_checkpoint()
	var restored: bool = c.native.restore_checkpoint(bytes)
	var cx: float = c.native.get_positions()[1].x
	for i in 20:
		c.native.step()
	_check(restored and c.native.get_positions()[1].x == cx, "C++ の途中保存に流され方が入る（戻した計算でも歩かない）")


func _check_schema() -> void:
	var keys: Array = Schema.fields("hazard").map(func(f: Dictionary) -> String: return String(f.key))
	_check(keys.has("sweep") and keys.has("walk_scale"), "エディターの当たり判定の欄に流され方と倍率がある")
	var modes: Array = Schema.choices("sweep_modes", null).map(func(c: Array) -> String: return String(c[0]))
	_check(modes == ["none", "weaken", "carry"], "流され方の選択肢は none・weaken・carry（none が先頭）")


func _check(condition: bool, label: String) -> bool:
	if condition:
		_success += 1
	else:
		_failure += 1
		push_error("失敗：" + label)
	print(("ok " if condition else "NG ") + label)
	return condition
