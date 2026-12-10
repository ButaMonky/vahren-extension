# 返し潮の灯台の攻城戦。二つの攻め口から実際に門を破壊して中庭へ入る。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const MapCheck := preload("res://scripts/map_check.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
const COURT := Rect2(Vector2(23, 14), Vector2(23, 19))

var _passed := 0
var _failed := 0
var _roster: Dictionary


func _initialize() -> void:
	_roster = Loader.load_json("res://data/strategy/fixtures/returning_tide_roster.json")
	_siege("west", ["saya", "w_line", "nagi", "w_reserve"])
	_siege("east", ["toma", "e_line", "ino", "e_reserve"])
	print("灯台城の攻城　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


# 勝者、門が壊れた刻み、歩兵が入った刻みを両側で確かめる。
func _siege(direction: String, attackers: Array[String]) -> void:
	var squads: Array = []
	for id in attackers:
		squads.append(_squad(id, 0))
	for id in ["razu", "muro"]:
		squads.append(_squad(id, 1))
	var stage := {"map": "maps/siege_tide_keep.json", "sides": {
		"0": {"role": "attack", "dir": direction}, "1": {"role": "defend"}},
		"unit_defs": _roster.unit_defs, "squads": squads}
	var data := Loader.load_all(stage)
	var map := BattleMap.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	var notices := MapCheck.run(map)
	for notice: Dictionary in notices:
		print("地図検査 %s %s" % [notice.kind, notice.message])
	_check(notices.is_empty(), "地図検査に問題がない")
	_check(not map.can_step(Vector2i(16, 21), Vector2i(16, 20), "foot") and
		not map.can_step(Vector2i(53, 21), Vector2i(53, 20), "foot"),
		"歩兵は石桟橋から沖へ降りられない")
	var saved := map.to_dict()
	var reopened := BattleMap.new()
	reopened.setup(JSON.parse_string(JSON.stringify(saved)), data.terrains, data.rules, data.objects)
	_check(reopened.heights == map.heights and reopened.terrain == map.terrain and reopened.deploy == map.deploy,
		"保存で地形・高さ・配置区域が同じ")
	var sim := BattleSim.new()
	sim.setup(reopened, data.stage, data.units, data.rules, 643, data.gimmicks, data.effects, data.move_types)
	_check(sim.stage_squad_ids.size() == 6 and sim.alive_count(0) == 32,
		"作品の主力・予備隊の32体が出現")
	var entry: int = 0 if direction == "west" else 1
	var attack_ids: Array[int] = []
	for slot in range(4):
		var unit: int = sim.squad_leader[sim.stage_squad_ids[slot]]
		attack_ids.append(unit)
	_check(attack_ids.all(func(unit: int) -> bool: return reopened.deploy[entry].rect.has_point(Vector2i(sim.pos[unit]))),
		"指定した側の桟橋から出撃")
	var gates: Array = sim.structures.list.filter(func(item: Dictionary) -> bool: return item.ob.id == "gate_wood")
	_check(gates.size() == 2 and gates.all(func(gate: Dictionary) -> bool:
		return sim.team[gate.unit] == 1 and sim.max_hp[gate.unit] == 700.0),
		"守る側の二つの門は元の耐久力を持つ")
	var expected_x := 22 if direction == "west" else 46
	var selected := gates.filter(func(gate: Dictionary) -> bool: return floori(sim.pos[gate.unit].x) == expected_x)
	_check(selected.size() == 1, "この側の門がある")
	if selected.size() != 1:
		return
	var gate: Dictionary = selected[0]
	var broken_at := -1
	var entered_at := -1
	while sim.winner == -1 and sim.tick < 9000:
		sim.step()
		if broken_at < 0 and gate.state == "broken":
			broken_at = sim.tick
		if entered_at < 0 and attack_ids.any(func(unit: int) -> bool:
				return sim.alive[unit] == 1 and COURT.has_point(sim.pos[unit])):
			entered_at = sim.tick
	print("%s：門の破損 %d、入城 %d、決着 %d 勝敗 %d" % [direction, broken_at, entered_at, sim.tick, sim.winner])
	_check(sim.siege.log.any(func(order: Array) -> bool: return order[2] == "break_gate" and order[3] == gate.squad),
		"攻城AIが出撃元側の本物の門を選ぶ")
	_check(broken_at > 0 and entered_at >= broken_at, "門が壊れた後に中庭へ入る")
	_check(sim.winner == 0, "攻城戦の勝利経路が成立する")


# 既存の戦闘入口に、作品の人材の兵種・兵数・技を渡す。
func _squad(id: String, team: int) -> Dictionary:
	for person: Dictionary in _roster.persons:
		if person.id == id:
			return {"team": team, "leader": person.leader,
				"troops": [{"type": person.troop, "count": person.troops}],
				"leader_skill": _roster.battle_skills[person.battle_skill]}
	assert(false, "人材が見つかりません " + id)
	return {}


# 合否は試験の終了コードにも反映する。
func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
