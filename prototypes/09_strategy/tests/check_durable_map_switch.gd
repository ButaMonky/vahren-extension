# 台本で地図を切り替えた後の固定建物と途中保存を調べる。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const StrategyData := preload("res://scripts/strategy/strategy_data.gd")
const StrategyBattle := preload("res://scripts/strategy/strategy_battle.gd")
const A_GATE := Vector2i(5, 4)
const B_GATE := Vector2i(7, 4)
const B_CLOSED := Vector2i(9, 5)
const B_HOUSE := Vector2i(10, 7)
const DEST := "maps/st_field.json"
const THIRD := "maps/town_workshop.json"
var _data := {}
var _ok := 0
var _ng := 0

func _initialize() -> void:
	_data = Loader.load_all()
	for mode in ["keep", "arrive"]:
		_check_transition(mode)
	_check_strategy_author_switch()
	_check_win_with_buildings()
	_check_own_gate()
	_check_after_summon()
	_check_legacy_switch()
	_check_troop_random_stream()
	_check_native_attack()
	print("耐久建物の地図切替　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


func _structure(id: String, cell: Vector2i, label: String, owner: int) -> Dictionary:
	return {"id": id, "x": cell.x, "y": cell.y, "event_name": label, "team": owner}

func _board(initial: bool) -> Dictionary:
	var m := Map.blank_dict(13, 9)
	m.name = "source" if initial else "destination"
	m.terrain_palette = {"g": "dirt", "r": "rock"}
	m.terrain_overrides = {"rock": {"passable": false}}
	var wall := A_GATE.x if initial else B_GATE.x
	for y in 9:
		if y != 4:
			m.terrain[y] = "g".repeat(wall) + "r" + "g".repeat(12 - wall)
	if initial:
		m.objects = [_structure("audit_own", A_GATE, "A_gate", 1),
			_structure("audit_house", Vector2i(3, 7), "A_house", 2)]
	else:
		m.objects = [_structure("audit_own", B_GATE, "B_gate", 1),
			_structure("audit_closed", B_CLOSED, "B_closed", 1),
			_structure("audit_house", B_HOUSE, "B_house", 1)]
		m.deploy = [{"name": "blue_arrive", "role": "arrive", "team": 0, "rect": [[2, 6], [3, 7]]},
			{"name": "red_arrive", "role": "arrive", "team": 1, "rect": [[9, 1], [11, 2]]}]
	return m

func _fixture(mode: String, scheduled := true, initial := true, source_objects := true, summon := false, author_events: Array = []) -> Sim:
	var defs: Dictionary = _data.objects.duplicate()
	defs.audit_own = {"hp": 100, "armor": 0, "passable": true, "gate": "own", "burnable": true, "siege_target": true,
		"transitions": {"broken":"audit_rubble"}}
	defs.audit_closed = {"hp": 120, "armor": 0, "passable": true, "gate": "closed", "siege_target": true}
	defs.audit_house = {"hp": 180, "passable": false}
	defs.audit_rubble = {"passable": true}
	var m := Map.new()
	var raw := _board(initial)
	if initial and not source_objects:
		raw.objects = []
	m.setup(raw, _data.terrains, _data.rules, defs)
	var unit := {"hp": 1000, "atk": 0, "move": "foot", "range": 0.0, "ranged": true, "speed": 3.0, "radius": 0.25}
	var stage := {"squads": [
		{"team": 0, "leader": "walker", "x": 2.5, "y": 4.5, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "walker", "x": 10.5, "y": 4.5, "facing": [-1, 0], "troops": [], "hold": true},
	], "events": []}
	if scheduled:
		stage.events = [
			{"when": {"type": "time", "t": 0.1}, "do": [{"type": "switch_map",
				"map": DEST, "delay": 0.2, "mode": mode, "register_destination_structures": true}]},
			{"when": {"type": "time", "t": 0.2}, "do": [{"type": "switch_map",
				"map": THIRD, "delay": 8.0, "mode": mode, "register_destination_structures": true}]},
		]
	if not author_events.is_empty():
		stage.events = author_events
	var units := {"walker": unit}
	if summon:
		units.caller = unit.merged({"range": 6.0, "speed": 0.0, "cooldown": 0.0,
			"summon_wave": {"unit_type": 0, "count": 2, "alive_cap": 2, "windup": 0.10}}, true)
		stage.squads[0].leader = "caller"
	var sim := Sim.new()
	sim.setup(m, stage, units, _data.rules, 462, [], _data.effects, _data.move_types)
	if scheduled:
		var back := _board(true)
		back.name = "revisit"
		sim.stage_events.maps = {DEST: _board(false), THIRD: back}
		sim.stage_events.gimmick_files = {DEST: [], THIRD: []}
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim

func _hazard(sim: Sim, pos: Vector2, begin: int, ticks: int, dps: float) -> void:
	sim.native.add_hazard({"shape": "circle", "center": pos, "radius": 0.17, "t0": begin, "t1": begin + ticks, "dps": dps})

func _advance(sim: Sim, tick: int) -> void:
	while sim.tick < tick and sim.winner == -1:
		sim.step()

func _check_transition(mode: String) -> void:
	var sim := _fixture(mode)
	var other := _fixture(mode)
	var source: Map = sim.map
	if not _check(sim.prepare_checkpoint() and other.prepare_checkpoint(), "%s 初期の戦場を準備" % mode):
		return
	var old_id: int = sim.structures.list[0].unit
	var old_squad: int = sim.structures.list[0].squad
	_hazard(sim, sim.pos[old_id], 1, 3, 800.0)
	_advance(sim, 8)
	var first := sim.capture_checkpoint()
	_check(not first.is_empty() and sim.structures.list[0].state == "burning", "%s 旧門が燃焼中" % mode)
	_advance(sim, 9)
	var gate_index := sim.map.idx(B_CLOSED)
	if not _check(sim.map.gates_closed and sim.map.blocked[gate_index] == 1 and sim.structures.list.size() == 3
			and sim.alive[old_id] == 0 and source.object_by_event_name("A_gate").id == "audit_own",
			"%s 旧門を退役し、新地図の三つの固定建物を登録" % mode):
		return
	var old_notices := sim.view_events.filter(func(event: Dictionary) -> bool: return event.type == "object_state")
	_check(not old_notices.is_empty() and old_notices.all(
		func(event: Dictionary) -> bool: return event.get("map") == source),
		"%s 旧地図の燃焼通知は新しい門に渡らない" % mode)
	var gate: Dictionary = sim.structures.list[0]
	var unit: int = gate.unit
	_check(unit > old_id and sim.pos[unit] == Vector2(B_GATE) + Vector2(0.5, 0.5) and sim.hp[unit] == 100.0,
		"%s 新門は盤面の位置と自分の全HPから始まる" % mode)
	_hazard(sim, sim.pos[unit], 10, 1, 6000.0)
	_advance(sim, 10)
	_check(gate.state == "broken" and sim.map.object_by_event_name("B_gate").id == "audit_rubble"
		and source.object_by_event_name("A_gate").id == "audit_own",
		"%s 傷と破壊は新しい地図に作用" % mode)
	var record := sim.capture_checkpoint()
	if not _check(not record.is_empty() and other.restore_checkpoint(record)
			and other.capture_checkpoint() == record and other.view_events.is_empty(),
			"%s 新しい固定建物の状態を別戦闘へ復元" % mode):
		print(other.checkpoint_problem)
		return
	var retired: Dictionary = bytes_to_var(record.slice(0, record.size() - 32))
	retired.structures[0][0] = old_squad
	retired.structures[0][1] = old_id
	_check(not other.restore_checkpoint(_pack(retired)) and other.capture_checkpoint() == record,
		"%s 同じ形・陣営でも旧地図で退役した建物の番号は拒否" % mode)
	_advance(sim, 247)
	_advance(other, 247)
	_check(sim.map.name == "revisit" and sim.structures.list.size() == 2 and sim.structures.list[0].unit > unit
		and sim.hp[sim.structures.list[0].unit] == 100.0 and sim.capture_checkpoint() == other.capture_checkpoint(),
		"%s 同じ物IDの地図への再切替と予約が一致" % mode)
	_check(other.restore_checkpoint(first) and other.map.name == "source" and other.capture_checkpoint() == first,
		"%s 最初の燃焼中の盤面へも戻る" % mode)


func _check_strategy_author_switch() -> void:
	var scenario: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	var core = StrategyData.make_core(scenario)
	core.new_game(462)
	core.bases.workshop_city.battle_map_switch = {"map": DEST, "after_sec": 0.3}
	var sortie := {"from": "workshop_west", "to": "workshop_city", "seed": 462,
		"attackers": ["pilot"], "defenders": ["keeper"]}
	var stage := StrategyBattle.build_stage(core, sortie, "attack")
	var sim := _fixture("keep", true, true, true, false, stage.events)
	_advance(sim, 9)
	_check(sim.map_switches == 1 and sim.map.gates_closed and sim.structures.list.size() == 3,
		"制作画面の拠点設定から作る台本は切替先の門と建物を登録する")
	var legacy: Array = stage.events.duplicate(true)
	legacy[0].do[0].erase("resolve_map_assets")
	var direct := _fixture("keep", true, true, true, false, legacy)
	_advance(direct, 9)
	_check(direct.map_switches == 1 and not direct.map.gates_closed and direct.structures.list.size() == 2
		and direct.structures.list[0].ob.event_name == "A_gate",
		"従来の直書き台本は以前の建物と開門状態を保持する")
	legacy[0].do[0].resolve_map_assets = true
	legacy[0].do[0].register_destination_structures = false
	var opted_out := _fixture("keep", true, true, true, false, legacy)
	_advance(opted_out, 9)
	_check(opted_out.map_switches == 1 and not opted_out.map.gates_closed and opted_out.structures.list.size() == 2,
		"明示した旧方式が出力済み地図の既定に優先する")

func _check_win_with_buildings() -> void:
	var sim := _fixture("arrive")
	_advance(sim, 9)
	var red: int = sim.squad_leader[1]
	var gate_id: int = sim.structures.list[0].unit
	_hazard(sim, sim.pos[red], 10, 1, 36000.0)
	_advance(sim, 10)
	_check(sim.winner == 0 and sim.alive[gate_id] == 1 and sim.native.alive_count(1) == 0, "新しい敵門を勝敗に数えない")


func _check_own_gate() -> void:
	var sim := _fixture("keep", false)
	sim.switch_map(_board(false), [], "keep", "", true)
	sim.order_move(0, Vector2(8.5, 4.5))
	_advance(sim, 240)
	_check(sim.pos[0].x < 7.5, "敵は切替先の味方限定門を通れない")
	var id: int = sim.structures.list[0].unit
	_hazard(sim, sim.pos[id], sim.tick + 1, 1, 6000.0)
	_advance(sim, 241)
	sim.order_move(0, Vector2(8.5, 4.5))
	_advance(sim, 480)
	_check(sim.pos[0].x > 8.0, "門が壊れた後だけ敵が通る")


func _check_after_summon() -> void:
	var sim := _fixture("keep", true, true, true, true)
	var reopened := _fixture("keep", true, true, true, true)
	if not _check(sim.prepare_checkpoint() and reopened.prepare_checkpoint(), "召喚ありの戦場を準備"):
		return
	_advance(sim, 8)
	if not _check(sim.n > 4 and sim.summon_sources.has(0), "切替前に召喚の番号を先に割り当てる"):
		return
	_advance(sim, 9)
	var gate: int = sim.structures.list[0].unit
	var bytes := sim.capture_checkpoint()
	if not _check(gate > 4 and reopened.restore_checkpoint(bytes) and reopened.structures.list[0].unit == gate
			and reopened.capture_checkpoint() == bytes, "仮の番号でなく召喚後の新門の番号で復元する"):
		print(reopened.checkpoint_problem)
		return
	var changed: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	changed.structures[0][1] = 4
	_check(not reopened.restore_checkpoint(_pack(changed)) and reopened.capture_checkpoint() == bytes,
		"召喚兵を門に結ぶ記録を拒否し、現在の戦場を保持")


func _check_legacy_switch() -> void:
	var legacy := _fixture("keep", true, true, false)
	var reopened := _fixture("keep", true, true, false)
	if not _check(legacy.prepare_checkpoint() and reopened.prepare_checkpoint(), "旧版の背景を準備"):
		return
	_advance(legacy, 8)
	var action: Dictionary = legacy.stage_events._scheduled.pop_front()[1]
	var path: String = action.map
	legacy.switch_map(legacy.stage_events.maps[path], legacy.stage_events.gimmick_files[path], "keep", path, false)
	_advance(legacy, 9)
	var bytes := legacy.capture_checkpoint()
	var previous: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	previous.version = 4
	if not _check(reopened.restore_checkpoint(_pack(previous)) and not reopened.map.gates_closed
			and reopened.structures.list.is_empty() and reopened.tick == 9,
			"旧版4の切替済みの地図を当時の状態で復元する"):
		return
	_advance(reopened, 247)
	_check(reopened.map.name == "revisit" and reopened.structures.list.size() == 2,
		"旧版から続けた次の切替では新しい地図の建物を登録する")


func _check_troop_random_stream() -> void:
	var control := _ranged_duel()
	var changed := _ranged_duel()
	if not _check(control.retire_fixed_structures(PackedInt32Array([2]))
			and changed.retire_fixed_structures(PackedInt32Array([2]))
			and changed.add_fixed_structure(1, 0, Vector2(12.5, 8.5), false) == 3,
			"戦闘の乱数を比較するため、片方だけに遠い固定物を追加"):
		return
	var same := true
	for i in 42:
		control.step()
		changed.step()
		same = same and control.get_hp().slice(0, 2) == changed.get_hp().slice(0, 2)
	_check(same and control.get_hp()[0] < 1000.0, "固定物の追加で部隊の乱数と連続する被弾が変わらない")


func _check_native_attack() -> void:
	var native := _ranged_duel(Vector2(10.5, 2.5))
	if not _check(native.retire_fixed_structures(PackedInt32Array([2]))
			and native.add_fixed_structure(1, 0, Vector2(4.5, 3.5), true) == 3,
			"射程に入る新しい門を通常の攻撃対象として登録"):
		return
	native.order_attack(0, 3)
	var hit := false
	for i in 42:
		native.step()
		var events: PackedFloat32Array = native.get_events()
		for offset in range(0, events.size(), 5):
			if events[offset] == 0.0 and events[offset + 1] == 0.0 and events[offset + 2] == 3.0:
				hit = true
	_check(hit and native.get_hp()[3] < 1000.0 and native.get_hp()[2] == 0.0,
		"通常の部隊の攻撃が新しい門に当たり、旧門は再び標的にならない")

func _ranged_duel(enemy_position := Vector2(4.5, 2.5)) -> Object:
	var native = ClassDB.instantiate("BattleNative")
	var height := PackedInt32Array()
	height.resize(13 * 9)
	var cost := height.duplicate()
	cost.fill(10)
	var walk := PackedByteArray()
	walk.resize(height.size())
	walk.fill(1)
	native.set_map(13, 9, height, walk, cost, height)
	native.set_rules({"tick_rate": 30, "damage_random": 0.25})
	native.add_unit_type({"hp": 1000, "atk": 24, "range": 3.0, "speed": 0.0, "cooldown": 0.1, "ranged": true})
	native.begin(462)
	native.add_squad(0, 0, Vector2(2.5, 2.5), Vector2.RIGHT)
	native.add_squad(1, 0, enemy_position, Vector2.LEFT)
	native.add_squad(1, 0, Vector2(12.5, 8.5), Vector2.LEFT)
	native.set_unit_flags(2, true, false)
	native.finish_setup()
	return native


func _pack(state: Dictionary) -> PackedByteArray:
	var bytes := var_to_bytes(state)
	bytes.append_array(Sim._checkpoint_hash(bytes))
	return bytes


func _check(condition: bool, description: String) -> bool:
	if condition:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + description)
	return condition
