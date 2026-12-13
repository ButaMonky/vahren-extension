# #1589 原作式の技 段階6：ray（射線の色）と force_ray。見た目だけ。自作の数値だけを使う。
#   原作の「α,R,G,B」を1つの数にする、弾ごとに射線の色と出た所を返す、途中保存で残る。
# 使い方：godot --headless --path . --script res://tests/check_classic_ray.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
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
	_shape()
	data = Loader.load_all()
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_shot_rays"), "戦闘ライブラリが射線に対応している"):
		_battle()
	print("check_classic_ray: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _shape() -> void:
	_check(Classic.ray_color("200, 10, 20, 30") == (200 << 24) | (10 << 16) | (20 << 8) | 30, "α,R,G,B を上から8ビットずつの数にする")
	_check(Classic.ray_color([128, 255, 0, 64]) == (128 << 24) | (255 << 16) | 64, "4つの数の配列も読む")
	_check(Classic.ray_color(null) == 0 and not Classic.native_part({}, {}).has("ray_color"), "書かなければ射線なし")
	var out := Classic.native_part({"ray": "255,0,255,0", "force_ray": "on"}, {})
	_check(out.ray_color == (255 << 24) | (255 << 8) and out.force_ray == true, "部品から C++ の欄にする")
	_check(int(Classic.field("ray")[3]) <= Classic.WORKING_STAGE and Classic.field("force_ray")[2] == "mixed", "エディターの欄")


static func skill_with(part: Dictionary) -> Dictionary:
	var base := {"func": "missile", "str": {"type": "attack", "pct": 0}, "check": 600, "speed": 3, "w": 8, "h": 8, "range": 600, "hard": 1}
	return {"name": "試しの射線", "kind": "classic", "entry": "p", "parts": {"p": base.merged(part, true)}}


func _make_sim(skill: Dictionary) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["cr_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["cr_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "cr_caster", "x": 4, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "cr", {"cr": skill})},
		{"team": 1, "leader": "cr_foe", "x": 22, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["cr_a", "cr_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 7, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _first_rays(skill: Dictionary) -> Array:
	var sim := _make_sim(skill)
	sim.prepare_checkpoint()
	for i in 120:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		if shots.size() >= 8:
			return [sim, shots, sim.native.get_classic_shot_rays()]
	return [sim, PackedFloat32Array(), PackedFloat32Array()]


func _battle() -> void:
	var got := _first_rays(skill_with({"ray": "200,255,128,0", "force_ray": "on"}))
	var shots: PackedFloat32Array = got[1]
	var rays: PackedFloat32Array = got[2]
	if not _check(shots.size() >= 8 and rays.size() == shots.size(), "弾ごとに8つの値（弾と同じ順）"):
		return
	_check(rays[0] == 1.0 and rays[3] == 200.0 and rays[4] == 255.0 and rays[5] == 128.0 and rays[6] == 0.0 and rays[7] == 1.0,
		"射線あり・α・R・G・B・force_ray を返す")
	var sim: Sim = got[0]
	var caster: int = sim.squad_leader[sim.stage_squad_ids[0]]
	_check(Vector2(rays[1], rays[2]).distance_to(sim.native.get_positions()[caster]) < 1.0, "線は撃ち手の所（出た所）から")
	var plain: PackedFloat32Array = _first_rays(skill_with({}))[2]
	_check(plain.size() >= 8 and plain[0] == 0.0, "ray が無ければ射線なし")
	var saved := sim.capture_checkpoint()
	_check(not saved.is_empty(), "途中保存できる（%s）" % sim.checkpoint_problem)
	var again := _make_sim(skill_with({"ray": "200,255,128,0", "force_ray": "on"}))
	again.prepare_checkpoint()
	_check(again.restore_checkpoint(saved) and again.native.get_classic_shot_rays() == rays, "途中保存から戻しても射線は同じ")
