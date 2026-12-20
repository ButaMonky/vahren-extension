# #2017 原作式の技：str も効果も無い演出の弾が、出た直後に当たって消える、の再発を防ぐ試験。自作の数値だけを使う。
#   ・見た目だけの部品（str・add・knock・attack_us・offset が無く、当たって次を出さない）は当たりを調べない。
#   ・str のある部品、当たって次を出す部品は今までどおり当たる。
#   ・戦闘で、見た目だけの大きな弾は敵に重なっても time まで残る。str のある弾は当たって消える。
#   ・resize_x_max などの別名の欄が表にある。
# 使い方：godot --headless --path . --script res://tests/check_issue_2017_visual_parts.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const RATE := 30

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	_rules()
	if _check(ClassDB.class_has_method("BattleNative", "get_classic_shot_ids"), "戦闘ライブラリが弾の番号を返す"):
		data = Loader.load_all()
		_battle()
	print("check_issue_2017_visual_parts: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _rules() -> void:
	var glow := {"func": "missile", "w": 64, "h": 64, "time": 30, "homing": true, "center": true, "bright": true}
	_check(Classic.visual_only(glow), "str も効果も無い弾は見た目だけ")
	_check(Classic.native_part(glow, {}).get("damage") == -2, "見た目だけの弾は damage −2（当たりを調べない）にして渡す")
	_check(not Classic.visual_only(glow.merged({"str": {"type": "fix", "pct": 0}})), "str（fix*0 でも）があれば当たる")
	_check(not Classic.visual_only(glow.merged({"add": "poison"})), "状態を付ける弾は当たる")
	_check(not Classic.visual_only(glow.merged({"knock": 32})), "吹き飛ばす弾は当たる")
	_check(not Classic.visual_only(glow.merged({"attack_us": 7})), "当たる相手を書いた弾は当たる")
	_check(not Classic.visual_only(glow.merged({"next": ["b"]})), "当たって次を出す弾は当たる")
	_check(Classic.visual_only(glow.merged({"next": ["b"], "next_last": true})), "終わるときに次を出す弾は見た目だけのまま")
	var tracker := glow.merged({"vt_chain": true, "speed": 3, "range": 400, "next_last": true, "next3": ["b"]})
	_check(Classic.native_part(tracker, {}).get("damage", 0) == 0, "誘導弾は威力が後続だけでも接触する")
	_check(Classic.native_part(tracker.merged({"damage": -3}), {}).damage == -3, "接触無効を明記した追尾弾は除外")
	_check(Classic.visual_only(tracker.merged({"next_interval": 2})), "追尾弾の周期演出は除外")
	_check(not Classic.native_part(glow.merged({"damage": 0}), {}).has("damage") or
			Classic.native_part(glow.merged({"damage": 0}), {}).damage == 0, "damage を書いた弾は書いた値を守る")
	_check(not Classic.visual_only({"func": "heal", "w": 8, "h": 8}), "回復の技は見た目だけにしない")
	var ok := true
	for key: String in ["resize_x_start", "resize_x_min", "resize_x_max", "resize_y_start", "resize_y_min", "resize_y_max"]:
		ok = ok and not Classic.field(key).is_empty()
	_check(ok, "resize_x_max などの別名の欄が表にある")
	_check(Classic.native_part({"resize_x_max": 300, "resize_w_max": 100}, {}).resize_w_max == 300, "resize_x_max が resize_w_max に勝つ")


func _skills() -> Dictionary:
	return {
		"t2017_glow": {"name": "光るだけ", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "check": 320, "w": 48, "h": 48, "time": 60, "speed": 8}}},
		"t2017_hit": {"name": "当たる", "kind": "classic", "entry": "a", "parts": {
			"a": {"func": "missile", "check": 320, "w": 48, "h": 48, "time": 60, "speed": 8,
				"str": {"type": "attack", "pct": 10}}}},
	}


func _battle() -> void:
	var map := Map.new()
	map.setup(Map.blank_dict(30, 20), data.terrains, data.rules, data.objects)
	var skills := _skills()
	var names := ["t2017_glow", "t2017_hit"]
	var chip: Dictionary = data.units.soldier.chip
	var types := {
		"t2017_shooter": {"name": "撃ち手", "hp": 100000, "attack": 20, "defense": 0, "speed": 100, "move": 0.0,
			"range": 0.4, "radius": 0.45, "cooldown": 0.6, "chip": chip},
		"t2017_foe": {"name": "的", "hp": 100000, "attack": 0, "defense": 0, "speed": 100, "move": 0.0,
			"range": 0.3, "radius": 0.45, "cooldown": 1.0, "chip": chip},
	}
	var squads := []
	for i in names.size():
		squads.append({"team": 0, "leader": "t2017_shooter", "x": 6, "y": 4 + i * 8, "facing": [1, 0], "hold": true,
			"troops": [], "leader_skill": skills[names[i]], "leader_classic": Classic.resolve(skills[names[i]], names[i], skills)})
	for i in names.size():
		squads.append({"team": 1, "leader": "t2017_foe", "x": 11, "y": 4 + i * 8, "facing": [-1, 0], "hold": true, "troops": []})
	var stage := {"_owners": ["t2017_a", "t2017_b"], "_attack_team": 0, "squads": squads, "combat": "vt",
		"_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, types, rules, 2017, [], {}, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	if not _check(sim.classic_enabled, "原作式の技を登録できる"):
		return
	var part_of := {}
	for key: String in sim._classic_ref_index:
		part_of[int(sim._classic_ref_index[key])] = key
	var first := {}
	var longest := {}
	for tick in 10 * RATE:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		var ids: PackedInt32Array = sim.native.get_classic_shot_ids()
		for j in ids.size():
			var key: String = part_of.get(int(shots[j * 8]), "?")
			if not first.has(ids[j]):
				first[ids[j]] = tick
			longest[key] = maxi(int(longest.get(key, 0)), tick - int(first[ids[j]]))
	# time 60 コマ＝約 18 刻み。
	var glow := int(longest.get("t2017_glow#a", -1))
	var hit := int(longest.get("t2017_hit#a", -1))
	_check(glow >= 15, "見た目だけの弾は敵に重なっても time まで残る（%d 刻み）" % glow)
	_check(hit >= 0 and hit <= 10, "str のある弾は当たって消える（%d 刻み）" % hit)
