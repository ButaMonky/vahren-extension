# #1754 原作式の技：当たって倒れなかったときに出す部品（afterhit）。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_classic_afterhit.gd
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
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_shot_looks"), "戦闘ライブラリが原作式の技に対応している"):
		data = Loader.load_all()
		_battle()
		_scan(true)
		_scan(false)
		_initial_contact()
	print("check_classic_afterhit: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _shape() -> void:
	var skill := dash()
	var resolved := Classic.resolve(skill, "cd_shot", {"cd_shot": skill})
	_check(not resolved.is_empty() and resolved.next.has([0, 8, [1]]), "afterhit は部品を指す一覧（番号 8）として渡す")
	_check(Classic.field("afterhit")[2] == "refs" and Classic.field("afterhit")[3] <= Classic.WORKING_STAGE,
		"afterhit は部品を指す欄で、戦闘で効く")
	_check(Classic.part_problem(skill.parts.cut).is_empty(), "afterhit つきの部品は形が正しい")
	_check(Classic.lua_text(skill, "cd_shot").contains("afterhit（当たったときの部品）は Lua ではまだ書けません"),
		"Lua で書くと：afterhit はまだ書けないと断る")


static func dash() -> Dictionary:
	return {"name": "試しの当て撃ち", "kind": "classic", "entry": "cut",
		"parts": {"cut": {"func": "missile", "str": {"type": "attack", "pct": 100}, "check": 256, "range": 320, "speed": 10,
			"w": 8, "h": 8, "afterhit": ["ghost"]},
			"ghost": {"func": "sword", "speed": 2, "time": 30, "damage": -2, "w": 20, "h": 20, "rush": 3}}}


func _make_sim(custom := {}) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["cd_runner"] = data.units.archer.merged({"name": "原作式の当て撃ち", "hp": 1000, "atk": 60, "speed": 0.0}, true)
	units["cd_foe"] = data.units.soldier.merged({"name": "固い的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var skill := dash() if custom.is_empty() else custom
	var squads := [
		{"team": 0, "leader": "cd_runner", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "cd_shot", {"cd_shot": skill})},
		{"team": 1, "leader": "cd_foe", "x": 10, "y": 8, "facing": [-1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "cd_foe", "x": 20, "y": 20, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["cd_a", "cd_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 47, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 回転中の検出器は横を向くときにだけ4マス先の敵に触れる。外れ部品と同時には出ない。
func _scan(reaches: bool) -> void:
	var scan := {"func": "missile", "w": 10, "h": 320 if reaches else 40, "speed": 0, "range": 256,
			"check": 256, "time": 6, "rotate": 90, "hard": 1, "d360": true, "onehit": true,
			"str": {"type": "fix", "pct": 1}, "afterhit": ["tracked"], "next_last": true, "next4": ["empty"]}
	var skill := {"name": "回転検出", "kind": "classic", "entry": "scan", "parts": {
			"scan": scan,
			"tracked": {"func": "missile", "w": 27, "h": 27, "damage": -3, "speed": 75, "range": 1600, "homing": true},
			"empty": {"func": "missile", "w": 25, "h": 25, "damage": -3, "time": 10}}}
	var sim := _make_sim(skill)
	var hit := false
	var miss := false
	var on_target := 0
	var foe: int = sim.squad_leader[sim.stage_squad_ids[1]]
	for tick in 120:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		for k in range(0, shots.size(), 8):
			if shots[k + 5] == 25:
				miss = true
			if shots[k + 5] == 27:
				hit = true
				var pos := Vector2(shots[k + 1], shots[k + 2])
				if pos.distance_to(sim.pos[foe]) < 0.01:
					on_target += 1
	_check(hit == reaches and miss != reaches, "検出失敗時だけ next4、成功時だけ afterhit（%s）" % reaches)
	if reaches:
		_check(on_target >= 2, "追尾弾は残り距離より速くても対象を往復しない")


# 発生位置でだけ重なり、最初の移動で離れる誘導弾。威力は後続にだけ付ける。
func _initial_contact() -> void:
	var skill := {"name": "初期接触", "kind": "classic", "entry": "carrier", "parts": {
			"carrier": {"func": "missile", "vt_chain": true, "w": 256, "h": 24, "speed": 48,
				"start_degree": 180, "homing": 1.0, "range": 160, "check": 256,
				"next_last": true, "next3": ["burst", "mark"]},
			"burst": {"func": "missile", "w": 32, "h": 32, "time": 4, "str": {"type": "fix", "pct": 50}},
			# 爆発本体は接触直後に消えるため、同時に出る印の番号で発生回数を数える。
			"mark": {"func": "missile", "w": 33, "h": 33, "damage": -3, "time": 6}}}
	var sim := _make_sim(skill)
	var foe: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var before: float = sim.native.get_hp()[foe]
	var seen := {}
	var first := -1
	for tick in 120:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		var ids: PackedInt32Array = sim.native.get_classic_shot_ids()
		for j in ids.size():
			if shots[j * 8 + 5] == 33:
				seen[ids[j]] = true
				if first < 0:
					first = tick
		if first >= 0 and tick - first > 10:
			break
	_check(sim.native.get_hp()[foe] < before, "誘導弾が発生位置で触れた敵へ移動前に連鎖する")
	_check(seen.size() == 1, "time 省略でも接触と射程終了の二重発火がない")


func _ghosts(sim: Sim) -> int:
	var shots: PackedFloat32Array = sim.native.get_classic_shots()
	var count := 0
	for i in range(0, shots.size(), 8):
		if is_equal_approx(shots[i + 5], 20.0):
			count += 1
	return count


func _battle() -> void:
	var sim := _make_sim()
	_check(sim.classic_enabled and sim.prepare_checkpoint(), "afterhit つきの技を登録し、途中保存の準備ができる（%s）" % sim.checkpoint_problem)
	var foe: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var most := 0
	var saved := PackedByteArray()
	var hp_before: float = sim.native.get_hp()[foe]
	for i in 120:
		sim.step()
		var ghosts := _ghosts(sim)
		most = maxi(most, ghosts)
		if saved.is_empty() and ghosts > 0:
			saved = sim.capture_checkpoint()
	_check(sim.native.get_alive()[foe] == 1 and sim.native.get_hp()[foe] < hp_before, "固い的に当たって、倒れない")
	_check(most == 1, "当たったとき afterhit の部品が1発だけ出る（rush 3 を見ない、剣でも飛ぶ。最大 %d 発）" % most)
	var core: PackedByteArray = sim.native.capture_checkpoint()
	_check(core.size() > 8 and core[4] == 35, "原作式の技のある途中保存は版35（#1495 以降の原作式の技の欄）")
	var reload := _make_sim()
	reload.prepare_checkpoint()
	_check(not saved.is_empty() and reload.restore_checkpoint(saved), "版35を読み戻せる（%s）" % reload.checkpoint_problem)
	_check(_ghosts(reload) == 1, "読み戻した後も afterhit の弾が残っている")
