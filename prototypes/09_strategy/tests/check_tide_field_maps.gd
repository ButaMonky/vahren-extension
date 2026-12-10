# 返し潮の灯台の野戦地図を、検査・保存し直し・通常戦闘に通す。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const MapCheck := preload("res://scripts/map_check.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")

var _passes := 0
var _failures := 0
var _roster: Dictionary


func _initialize() -> void:
	_roster = Loader.load_json("res://data/strategy/fixtures/returning_tide_roster.json")
	_test_map("field_reeds_w", "west", "shallow", ["saya", "w_line", "fumi", "w_patrol"])
	_test_map("field_flat_e", "east", "rock", ["toma", "e_line", "sui", "e_patrol"])
	print("野戦地図　成功 %d、失敗 %d" % [_passes, _failures])
	quit(int(_failures > 0))


# 両方の陣営を、地図で指定された場所から自動配置して戦わせる。
func _test_map(id: String, direction: String, landmark: String, people: Array[String]) -> void:
	var stage := {
		"map": "maps/%s.json" % id,
		"sides": {"0": {"role": "attack", "dir": direction}, "1": {"role": "defend"}},
		"unit_defs": _roster.unit_defs,
		"squads": [_squad(people[0], 0), _squad(people[1], 0), _squad(people[3], 1)],
	}
	var data := Loader.load_all(stage)
	var map := Map.new()
	map.setup(data.map, data.terrains, data.rules, data.objects)
	print("%s / %s" % [id, map.name])
	_check(map.width == 72 and map.height == 46 and landmark in map.terrain, "寸法と地形を読む")
	_check(map.deploy.size() == 2 and map.deploy[0].dir == direction, "攻め口と守備の区域を読む")
	var notices := MapCheck.run(map)
	for notice: Dictionary in notices:
		print("地図検査 ", notice.get("kind"), " ", notice.get("message"))
	_check(notices.is_empty(), "作成画面と同じ地図検査")
	var reopened := Map.new()
	reopened.setup(JSON.parse_string(JSON.stringify(map.to_dict())), data.terrains, data.rules, data.objects)
	_check(reopened.terrain == map.terrain and reopened.heights == map.heights and reopened.deploy == map.deploy,
		"保存と読み直しで地形・高さ・配置区域が一致")
	var sim := BattleSim.new()
	sim.setup(reopened, data.stage, data.units, data.rules, 643, data.gimmicks, data.effects, data.move_types)
	_check(sim.stage_squad_ids.size() == 3 and sim.alive_count(0) == 16 and sim.alive_count(1) == 8,
		"戦闘で隊長を含む24体が出現")
	var placed := true
	for slot in sim.stage_squad_ids.size():
		var squad: int = sim.stage_squad_ids[slot]
		var team: int = sim.squad_team[squad]
		var leader: int = sim.squad_leader[squad]
		placed = placed and reopened.deploy[team].rect.has_point(Vector2i(sim.pos[leader]))
	_check(placed, "両陣営の隊長が地図で決めた配置区域に入る")
	while sim.winner == -1 and sim.tick < 9000:
		sim.step()
	print("決着 %d刻み・勝敗 %d・生存 %d 対 %d" % [sim.tick, sim.winner, sim.alive_count(0), sim.alive_count(1)])
	_check(sim.winner == 0 and sim.tick < 9000, "2部隊の出撃で攻め側が勝つ")
	stage.squads = [_squad(people[2], 0), _squad(people[3], 1)]
	data = Loader.load_all(stage)
	var single := BattleSim.new()
	single.setup(reopened, data.stage, data.units, data.rules, 643, data.gimmicks, data.effects, data.move_types)
	while single.winner == -1 and single.tick < 9000:
		single.step()
	print("伝令のみ %d刻み・勝敗 %d・生存 %d 対 %d" % [single.tick, single.winner, single.alive_count(0), single.alive_count(1)])
	_check(single.winner == 1 and single.tick < 9000, "伝令1人の出撃で敗北を再現できる")



# 作品の人材に割り当てた兵種と技を戦闘の部隊に渡す。
func _squad(id: String, team: int) -> Dictionary:
	for person: Dictionary in _roster.persons:
		if person.id == id:
			var troops := [] if person.troops == 0 else [{"type": person.troop, "count": person.troops}]
			return {"team": team, "leader": person.leader, "troops": troops,
				"leader_skill": _roster.battle_skills[person.battle_skill]}
	assert(false, "作品に人材が見つかりません " + id)
	return {}

# 合否は試験の終了コードにも反映する。
func _check(condition: bool, label: String) -> void:
	if condition:
		_passes += 1
	else:
		_failures += 1
		print("NG ", label)
