# #1883 原作式の弾の突き合わせを、C++ の弾の番号でする（弾が多いと位置で探すのが重いため）。自作の数値だけを使う。
#   番号が同じなら同じ弾、新しい番号は出た弾、無くなった番号は消えた弾。同じ所に重なった弾も取り違えない。
#   C++ の番号は get_classic_shots と同じ数・同じ順で、刻みが進んでも変わらない。
# 使い方：godot --headless --path . --script res://tests/check_issue_1883_classic_shot_ids.gd
extends SceneTree

const Looks := preload("res://scripts/classic_shot_looks.gd")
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
	data = Loader.load_all()
	_tracker()
	_native()
	print("check_issue_1883_classic_shot_ids: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func rows(list: Array) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for r: Array in list:   # [部品, x, y, 撃ち手]
		out.append_array(PackedFloat32Array([r[0], r[1], r[2], 1.0, 0.0, 8.0, 8.0, r[3]]))
	return out


func _tracker() -> void:
	var dt := 1.0 / 30.0
	var tr := Looks.Tracker.new()
	var c := tr.update(rows([[2, 1.0, 1.0, 0], [2, 1.0, 1.0, 0], [3, 5.0, 5.0, 1]]), 0.0, PackedInt32Array([10, 11, 12]))
	_check(c.spawned == [0, 1, 2] and c.vanished.is_empty(), "初めは全部出た弾（%s）" % [c])
	# 10 が消え、11 と 12 が動き、13 が出た。10 と 11 は同じ所に重なっていた。
	c = tr.update(rows([[2, 1.5, 1.0, 0], [3, 5.5, 5.0, 1], [2, 1.0, 1.0, 0]]), dt, PackedInt32Array([11, 12, 13]))
	_check(c.spawned == [2], "新しい番号だけが出た弾（%s）" % [c.spawned])
	_check(c.vanished.size() == 1 and c.vanished[0].index == 0 and c.vanished[0].pos == Vector2(1.0, 1.0), "無くなった番号が消えた弾（%s）" % [c.vanished])
	_check(is_equal_approx(tr.age_of(0), dt) and tr.heading_of(0).x > 0.0 and tr.age_of(2) == 0.0, "続く弾は年と向きを引き継ぐ")
	c = tr.update(PackedFloat32Array(), dt, PackedInt32Array())
	_check(c.spawned.is_empty() and c.vanished.size() == 3, "弾が無くなれば全部消えた弾（%d）" % c.vanished.size())
	var old := Looks.Tracker.new()
	old.update(rows([[2, 1.0, 1.0, 0]]), 0.0)
	c = old.update(rows([[2, 1.2, 1.0, 0]]), dt)
	_check(c.spawned.is_empty() and c.vanished.is_empty(), "番号が無ければ今までどおり位置で突き合わせる")


func _native() -> void:
	var skill := {"name": "s", "kind": "classic", "entry": "p", "parts": {"p": {"func": "missile", "str": {"type": "attack", "pct": 1},
		"check": 800, "speed": 2, "w": 8, "h": 8, "range": 800, "rush": 3, "rush_interval": 2}}}
	var units: Dictionary = data.units.duplicate(true)
	units["id_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 100000, "atk": 1}, true)
	units["id_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000000, "atk": 0, "def": 0, "speed": 0.0}, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "id_caster", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "id_s", {"id_s": skill})},
		{"team": 1, "leader": "id_foe", "x": 20, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["id_a", "id_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(1, false)
	if not _check(sim.native.has_method(&"get_classic_shot_ids"), "C++ が弾の番号を返せる"):
		return
	var same_size := true
	var stable := true
	var seen := 0
	var by_id := Looks.Tracker.new()
	var by_pos := Looks.Tracker.new()
	var spawned := [0, 0]
	var prev := {}
	for i in 600:
		sim.step()
		var raw: PackedFloat32Array = sim.native.get_classic_shots()
		var ids: PackedInt32Array = sim.native.get_classic_shot_ids()
		same_size = same_size and ids.size() * 8 == raw.size()
		var now := {}
		for n in ids.size():
			now[ids[n]] = int(raw[n * 8])
			if prev.has(ids[n]) and prev[ids[n]] != now[ids[n]]:
				stable = false
		seen = maxi(seen, ids.size())
		prev = now
		spawned[0] += by_id.update(raw, 1.0 / 30.0, ids).spawned.size()
		spawned[1] += by_pos.update(raw, 1.0 / 30.0).spawned.size()
	_check(seen >= 2, "弾が出る（同時に %d）" % seen)
	_check(same_size and stable, "番号は弾と同じ数で、同じ弾なら変わらない")
	_check(spawned[0] > 0 and spawned[0] == spawned[1], "番号でも位置でも出た弾の数は同じ（%s）" % [spawned])
