# #2129 原作式の戦闘：原作の 1 秒のコマの数（rules.vt.frames_per_sec）。
#   原作の戦闘は 1 コマに 1 回計算を進め、普段は 1 秒 25 コマ、高速で 100。今までの Ex は 100 で数えていた。
#   25 にすると、同じ速さの兵の技の回数がおよそ 1/4 になり、弾の進む距離も 1 秒あたり 1/4 になる。
#   既定（書かない）は 100 のまま。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_classic_frames_per_sec.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Looks := preload("res://scripts/classic_shot_looks.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	var seconds := 20
	# 技の回数：既定（100）と 25 を比べる。
	var fast := _make(null)
	var fast_count := _uses(fast, seconds * fast.rate()).size()
	_check(is_equal_approx(Looks.original_fps, 100.0), "既定は 1 秒 100 コマ（画面側 %.0f）" % Looks.original_fps)
	var slow := _make(25)
	var slow_count := _uses(slow, seconds * slow.rate()).size()
	_check(is_equal_approx(Looks.original_fps, 25.0), "決まりの 25 が画面側にも入る（%.0f）" % Looks.original_fps)
	var ratio := float(slow_count) / maxf(1.0, float(fast_count))
	_check(fast_count >= 8 and ratio > 0.15 and ratio < 0.35,
		"25 コマでは技の回数がおよそ 1/4（100：%d 回、25：%d 回、比 %.2f）" % [fast_count, slow_count, ratio])
	# 弾の速さ：同じ時間に進む距離が 1/4。
	var d_fast := _shot_travel(null)
	var d_slow := _shot_travel(25)
	_check(d_fast > 0.0 and absf(d_slow / d_fast - 0.25) < 0.05,
		"25 コマでは弾が 1 秒に進む距離が 1/4（100：%.2f マス、25：%.2f マス）" % [d_fast, d_slow])
	# 光の 1 枚の長さも今の速さで数える（4 コマ）。
	_check(is_equal_approx(Looks.flash_frame_seconds(), 4.0 / 25.0), "光の 1 枚は 4 コマ（%.3f 秒）" % Looks.flash_frame_seconds())
	Looks.set_original_fps({})
	print("check_classic_frames_per_sec: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 遠くまで届く、遅い弾の技（音の名前で使ったのを数える）。
static func shot(speed := 2.0) -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 1}, "check": 2000, "speed": speed, "w": 8, "h": 8,
		"range": 2000, "time": 100000, "sound": "fps_shot"}
	return {"name": "fps_shot", "kind": "classic", "entry": "p", "parts": {"p": part}}


func _make(fps: Variant) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["fps_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 100.0}, true)
	units["fps_foe"] = data.units.soldier.merged({"name": "的", "hp": 1000000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(60, 24), data.terrains, data.rules, data.objects)
	var main := shot()
	var squads := [
		{"team": 0, "leader": "fps_caster", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": main, "leader_classic": Classic.resolve(main, "fps_main", {"fps_main": main})},
		{"team": 1, "leader": "fps_foe", "x": 50, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["fps_a", "fps_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL),
		"move_style": "classic", "combat": "vt"}
	if fps != null:
		stage["vt"] = {"frames_per_sec": fps}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	rules["combat"] = "vt"
	rules["vt"] = {"damage_min": 1.0, "damage_max": 1.0}
	var sim := Sim.new()
	sim.play_classic_sounds = true
	sim.setup(map, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, true)
	sim.set_auto(1, false)
	return sim


# 使った技の音の並び。
func _uses(sim: Sim, ticks: int) -> Array:
	var out := []
	for i in ticks:
		sim.view_events.clear()
		sim.step()
		for ev: Dictionary in sim.view_events:
			if ev.get("type") == "sound" and ev.get("name") == "fps_shot":
				out.append(ev.name)
	return out


# 最初の弾が出てから 1 秒に進んだ距離（マス）。
func _shot_travel(fps: Variant) -> float:
	var sim := _make(fps)
	for i in 30 * sim.rate():
		sim.step()
		if sim.native.get_classic_shots().size() > 0:
			break
	var a: PackedFloat32Array = sim.native.get_classic_shots()
	if a.is_empty():
		return 0.0
	var from := Vector2(a[1], a[2])
	for i in sim.rate():
		sim.step()
	var b: PackedFloat32Array = sim.native.get_classic_shots()
	if b.is_empty():
		return 0.0
	return Vector2(b[1], b[2]).distance_to(from)
