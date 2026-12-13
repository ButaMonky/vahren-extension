# #1792 ①：範囲の技（area_burst）・回復の技（ally_heal）に書いた対象の指定（target）が、
#   戦闘で「当てる相手」「回復する相手」を決めることを確かめる。
#   - 範囲の技：基準 impact（着弾した地点）の近い1人だけに当たる。目印の物（名前の付いた地図の物）の周りにも当てられる。
#   - target の無い技は今までと同じ。既定だけの target は今までの当たりと同じ人に当たる。
#   - 回復の技：target を書けば、書いたとおりに選んだ人（傷のある人）を回復する。
#   - 途中保存（F5）から読み直して続けても同じ結果。
# 使い方：godot --headless --audio-driver Dummy --path . --script res://tests/check_issue_1792_area_heal_target.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Skill := preload("res://scripts/combat_skill.gd")

const EV_HEAL := 5
const OWNERS := ["caster", "a", "b", "c", "far", "mate"]
# 0 撃つ人（青）、1 いちばん近い敵（ここに撃つ）、2・3 その周りの敵、4 遠くの敵（物「石碑」の上）、5 周りにいる味方
const SPOTS := [Vector2(4.5, 12.5), Vector2(14.5, 12.5), Vector2(15.4, 13.2), Vector2(15.1, 11.5), Vector2(22.5, 5.5),
	Vector2(15.6, 11.9)]
const TEAMS := [0, 1, 1, 1, 1, 0]
const FULL := 5000.0

var passed := 0
var failed := 0
var data := {}
var effects := {}


func check(label: String, condition: bool) -> bool:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return condition


func _initialize() -> void:
	await process_frame
	data = Loader.load_all()
	effects = data.effects
	_check_valid()
	if check("戦闘コアに対象選びがある", ClassDB.class_has_method("BattleNative", "set_unit_type_target")):
		_check_area()
		_check_object_mark()
		_check_heal()
		_check_checkpoint()
	print("範囲・回復の技の対象の指定（#1792）　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _burst(target: Variant = null) -> Dictionary:
	var skill := {"name": "火球", "kind": "area_burst", "reach": 12.0, "radius": 2.5, "windup": 0.3}
	if target != null:
		skill["target"] = target
	return skill


func _heal(target: Variant = null) -> Dictionary:
	var skill := {"name": "手当て", "kind": "ally_heal", "reach": 4.0, "amount": 10.0}
	if target != null:
		skill["target"] = target
	return skill


func _problem(skill: Dictionary) -> String:
	return Skill.target_problem(skill.get("target", {}), skill, effects)


# ---------- 技の欄の確かめ ----------
func _check_valid() -> void:
	var good := [_burst({}), _burst({"base": "impact", "pick": "nearest", "count": 1}),
		_burst({"base": "mark", "base_mark": "石碑", "radius": 1.0}), _burst({"base": "self", "shape": "fan", "angle": 90}),
		_burst({"pick": "random", "count": 2, "roles": ["leader"]}),
		_heal({}), _heal({"pick": "hurt", "count": 1}), _heal({"base": "person", "base_person": "king", "shape": "all"}),
		_heal({"include_self": false, "hp_below": 50})]
	var all_good := true
	for skill: Dictionary in good:
		all_good = all_good and Skill.valid(skill, effects)
	check("範囲の技・回復の技に書ける target は正しい", all_good)
	var bad := {
		"範囲：陣営 ally": [_burst({"side": "ally"}), "enemy だけ"],
		"範囲：陣営 both": [_burst({"side": "both"}), "enemy だけ"],
		"範囲：include_self": [_burst({"include_self": true}), "include_self"],
		"範囲：skip_affected": [_burst({"skip_affected": true}), "skip_affected"],
		"範囲：pick lua": [_burst({"pick": "lua", "pick_lua": "return {}"}), "lua"],
		"範囲：基準 target": [_burst({"base": "target"}), "予約"],
		"範囲：知らない基準": [_burst({"base": "sky"}), "impact・self・person・mark"],
		"回復：基準 impact": [_heal({"base": "impact"}), "範囲（area_burst）の技だけ"],
		"回復：陣営 enemy": [_heal({"side": "enemy"}), "ally だけ"],
		"回復：建物": [_heal({"roles": ["building"]}), "建物"],
		"回復：skip_affected": [_heal({"skip_affected": true}), "skip_affected"],
		"回復：pick lua": [_heal({"pick": "lua", "pick_lua": "return {}"}), "lua"],
	}
	var wrong: Array[String] = []
	for caption: String in bad:
		var row: Array = bad[caption]
		if Skill.valid(row[0], effects) or not _problem(row[0]).contains(row[1]):
			wrong.append("%s（%s）" % [caption, _problem(row[0])])
	check("範囲・回復の技で使えない欄は偽で、日本語の理由を返す %s" % [wrong], wrong.is_empty())
	var shot := {"name": "矢", "kind": "homing_shot", "reach": 6, "speed": 10, "distance": 10, "target": {}}
	var buff := {"name": "歌", "kind": "ally_buff", "reach": 4, "cooldown": 1, "status": "t_song", "target": {"base": "impact"}}
	check("ほかの攻撃の技の target と、補助の技の基準 impact は偽",
		not Skill.valid(shot, effects) and not Skill.valid(buff, effects) and _problem(buff).contains("area_burst"))
	var unit: Dictionary = data.units.soldier.duplicate(true)
	var made := Skill.apply(unit, _burst({"pick": "nearest", "count": 1}))
	check("範囲の技の型には既定を埋めた target が入る：%s" % [made.get("target")],
		made.get("target") == {"base": "impact", "side": "enemy", "roles": ["leader", "troop", "building"], "pick": "nearest", "count": 1})
	var healed := Skill.apply(unit, _heal({"pick": "hurt"}))
	var plain := Skill.apply(unit, _burst())
	check("回復の技の型にも target、書かない技には入らない",
		healed.get("target") == {"base": "self", "side": "ally", "pick": "hurt"} and not plain.has("target"))


# ---------- 戦闘 ----------
func _units() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["t_dummy"] = data.units.soldier.merged({"name": "的", "hp": FULL, "atk": 0, "speed": 0.0}, true)
	units["t_caster"] = data.units.soldier.merged({"name": "術者", "hp": FULL, "atk": 30, "speed": 0.0}, true)
	return units


func _fixture(skill: Dictionary, spots: Array = SPOTS, teams: Array = TEAMS) -> Sim:
	var doc := Map.blank_dict(28, 24)
	doc.objects = [{"id": "ob_stone", "x": 22, "y": 5, "event_name": "石碑"}]
	var definitions: Dictionary = data.objects.duplicate()
	definitions.ob_stone = {"passable": true}
	var map := Map.new()
	map.setup(doc, data.terrains, data.rules, definitions)
	var squads: Array = []
	for i in spots.size():
		var squad := {"team": teams[i], "leader": "t_caster" if i == 0 else "t_dummy", "x": spots[i].x, "y": spots[i].y,
			"facing": [1, 0], "hold": true, "troops": []}
		if i == 0:
			squad["leader_skill"] = skill
		squads.append(squad)
	var sim := Sim.new()
	sim.setup(map, {"_owners": OWNERS, "_attack_team": 0, "squads": squads}, _units(), data.rules, 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _unit(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


# 撃つ人の技が当たった枠（的どうしの小競り合いは数えない）。sim ごとに _run が集める。
var _hits := {}


func _hurt_slots(sim: Sim) -> Array:
	var units: Dictionary = _hits.get(sim, {})
	var result := []
	for slot in range(1, OWNERS.size()):
		if units.has(_unit(sim, slot)):
			result.append(slot)
	return result


func _run(sim: Sim, ticks: int) -> void:
	var caster := _unit(sim, 0)
	if not _hits.has(sim):
		_hits[sim] = {}
	for i in ticks:
		sim.step()
		var rows: PackedFloat32Array = sim.native.get_events()
		for row in range(0, rows.size(), 5):
			if int(rows[row]) == 0 and int(rows[row + 1]) == caster:
				_hits[sim][int(rows[row + 2])] = true


func _check_area() -> void:
	var plain := _fixture(_burst())
	check("target の無い範囲の技は対象選びを登録しない", plain._target_skill_types.is_empty() and not plain._target_by_script)
	_run(plain, 60)
	var plain_hurt := _hurt_slots(plain)
	check("target の無い範囲の技：着弾した地点の周りの敵3人に当たる（味方・遠くの敵は外れる）：%s" % [plain_hurt],
		plain_hurt == [1, 2, 3])
	var same := _fixture(_burst({}))
	check("target を書いた範囲の技は対象選びを登録する", same._target_skill_types.size() == 1 and same._target_points.has("石碑"))
	_run(same, 60)
	check("既定だけの target は今までの当たりと同じ人・同じ体力：%s" % [_hurt_slots(same)],
		_hurt_slots(same) == plain_hurt and same.native.get_hp() == plain.native.get_hp())
	var one := _fixture(_burst({"base": "impact", "pick": "nearest", "count": 1}))
	_run(one, 60)
	check("基準 impact ＋ 近い順1人：着弾した地点の敵1人だけ：%s" % [_hurt_slots(one)], _hurt_slots(one) == [1])
	var small := _fixture(_burst({"radius": 0.3}))
	_run(small, 60)
	check("半径を書けば範囲の半径の代わりに使う：%s" % [_hurt_slots(small)], _hurt_slots(small) == [1])


# 目印の物：名前の付いた地図の物を点の目印にして、その周りの敵に当てる（撃つ先は今までどおり近い敵）。
func _check_object_mark() -> void:
	var sim := _fixture(_burst({"base": "mark", "base_mark": "石碑", "radius": 1.0}))
	var mark: int = int(sim._target_points.get("石碑", -1))
	check("名前の付いた物を目印に登録する（地点・区域の後ろ）", mark >= 0)
	_run(sim, 60)
	check("基準 mark（物「石碑」）：物の上の敵だけに当たる：%s" % [_hurt_slots(sim)], _hurt_slots(sim) == [4])
	var lua: PackedInt32Array = sim.native.select_units(_unit(sim, 0), {"base": 4, "base_ref": mark, "shape": 0, "radius": 1.0, "side": 1})
	check("Lua の select_units からも物の目印を使える：%s" % [lua], Array(lua) == [_unit(sim, 4)])


# 回復：0 回復役、1 少し傷 a、2 大きな傷 b、3 傷の無い人（いちばん近い）、4 遠くの敵
const HEAL_SPOTS := [Vector2(4.5, 12.5), Vector2(6.5, 12.5), Vector2(4.5, 14.5), Vector2(5.5, 12.5), Vector2(25.5, 20.5),
	Vector2(1.5, 1.5)]
const HEAL_TEAMS := [0, 0, 0, 0, 1, 0]


# 最初に回復した刻みの [回復した人の枠, ...]
func _first_heals(sim: Sim) -> Array:
	var caster := _unit(sim, 0)
	for i in 90:
		sim.step()
		var rows: PackedFloat32Array = sim.native.get_events()
		var slots := []
		for row in range(0, rows.size(), 5):
			if int(rows[row]) == EV_HEAL and int(rows[row + 1]) == caster:
				for slot in OWNERS.size():
					if _unit(sim, slot) == int(rows[row + 2]):
						slots.append(slot)
		if not slots.is_empty():
			return slots
	return []


func _heal_fixture(target: Variant) -> Sim:
	var sim := _fixture(_heal(target), HEAL_SPOTS, HEAL_TEAMS)
	sim.native.adjust_unit_hp(_unit(sim, 1), -30.0)
	sim.native.adjust_unit_hp(_unit(sim, 2), -60.0)
	return sim


func _check_heal() -> void:
	check("target の無い回復：傷の一番大きい1人", _first_heals(_heal_fixture(null)) == [2])
	var both := _first_heals(_heal_fixture({"include_self": false}))
	check("target（円の中の味方全員）：傷のある2人を1回で回復し、傷の無い人には出さない：%s" % [both], both == [1, 2])
	var hurt := _first_heals(_heal_fixture({"pick": "hurt", "count": 1}))
	check("target（hurt 1人）：傷の一番大きい人：%s" % [hurt], hurt == [2])
	var nearest := _heal_fixture({"include_self": false, "pick": "nearest", "count": 1})
	check("target（近い順1人）：いちばん近い人に傷が無ければ使わない", _first_heals(nearest).is_empty())
	var light := _first_heals(_heal_fixture({"hp_below": 99.0}))
	check("target（体力の割合）：書いた割合より減った人だけ：%s" % [light], light == [2])


# 途中保存（F5）：撃つ前に保存し、別の戦闘で読み直して続けても同じ人に当たり、照合値も同じ。
func _check_checkpoint() -> void:
	var skill := _burst({"base": "impact", "pick": "nearest", "count": 2})
	var original := _fixture(skill)
	var saving := _fixture(skill)
	var restored := _fixture(skill)
	if not check("途中保存を準備", original.prepare_checkpoint() and saving.prepare_checkpoint() and restored.prepare_checkpoint()):
		return
	_run(original, 60)
	_run(saving, 3)
	var bytes := saving.capture_checkpoint()
	_run(restored, 1)
	if not check("途中保存から読み直す：%s" % restored.checkpoint_problem, restored.restore_checkpoint(bytes) and restored.tick == 3):
		return
	check("読み直した戦闘も target の型と物の目印を持つ",
		restored._target_skill_types.size() == 1 and restored._target_points.has("石碑"))
	_run(restored, 57)
	check("読み直して続けても同じ2人に当たる：%s と %s" % [_hurt_slots(original), _hurt_slots(restored)],
		_hurt_slots(original) == [1, 2] and _hurt_slots(restored) == _hurt_slots(original))
	check("体力と C++ の照合値も同じ", restored.native.get_hp() == original.native.get_hp()
		and restored.native.checksum() == original.native.checksum() and restored.tick == original.tick)
