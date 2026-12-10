# 章で変更した城の耐久が、守備側の攻城対象だけに効くことを確かめる。
extends "res://tests/check_chapter_economy.gd"

const Battle := preload("res://scripts/strategy/strategy_battle.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const WORK := "res://data/strategy/rebuilt_pass.json"


func _run() -> void:
	var doc: Dictionary = Loader.load_json(WORK)
	var core = Strategy.make_core(doc)
	core.new_game(949)
	var attack: Dictionary = core.make_attack(["mio"], "pass")
	var stage := Battle.build_stage(core, attack, "attack")
	_check(not stage.has("_defender_fortification_percent"), "旧拠点の100%では戦闘への追加指定がない")
	_check(_event(core, 'set_base_fortification("pass", 160)'), "章から拠点の耐久を設定できる")
	stage = Battle.build_stage(core, attack, "attack")
	_check(stage.get("_defender_fortification_percent") == 160, "次の攻城戦へ160%を渡す")
	var resumed = Strategy.make_core(doc)
	_check(resumed.from_dict(JSON.parse_string(JSON.stringify(core.to_dict()))).is_empty()
		and resumed.bases.pass.get("fortification_percent") == 160, "変更した耐久が戦略の保存に残る")
	_check(not _event(core, 'set_base_fortification("pass", 110)\nset_base_fortification("tower", 0)')
		and core.bases.pass.get("fortification_percent") == 160, "無効な値を含めると同じ場面の変更を取り消す")
	for side in ["attack", "defend"]:
		var sim := _fixture(Battle.build_stage(core, attack, side))
		_check(_healths(sim) == [160.0, 100.0, 100.0, 320.0, 200.0], "%s 側で守りの門と城カテゴリの壁だけを増強する" % side)
	var predicate: Variant = Flow.evaluate_condition('return base_fortification("pass") == 160 and base_fortification("tower") == 100', {"world": Flow.world_facts(core.bases.values(), [], {})})
	_check(predicate is bool and predicate, "章の条件から新しい耐久と既定値を読める")
	_check_switched_fortification(Battle.build_stage(core, attack, "attack"))
	_check(_event(core, 'set_base_fortification("pass", 100)')
		and not Battle.build_stage(core, attack, "attack").has("_defender_fortification_percent")
		and not core.bases.pass.has("fortification_percent"),
		"100%に戻すと標準の保存と戦闘設定に戻る")
	print("章の城壁の耐久 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _fixture(stage: Dictionary, initial_structures := true) -> Sim:
	var data := Loader.load_all()
	var map := Map.new()
	var board := Map.blank_dict(24, 16)
	board.objects = [
		{"id": "audit_gate", "x": 12, "y": 5, "team": 1},
		{"id": "audit_gate", "x": 3, "y": 5, "team": 0},
		{"id": "audit_house", "x": 14, "y": 8, "team": 1},
		{"id": "audit_wall", "x": 14, "y": 10, "team": 1},
		{"id": "audit_wall", "x": 12, "y": 10, "team": 2},
	]
	if not initial_structures:
		board.objects.clear()
	var objects: Dictionary = data.objects.duplicate()
	objects.audit_gate = {"name": "検査の門", "hp": 100, "gate": "closed", "siege_target": true}
	objects.audit_house = {"name": "検査の家", "hp": 100, "category": "小物", "siege_target": true}
	objects.audit_wall = {"name": "検査の城壁", "hp": 200, "category": "城"}
	map.setup(board, data.terrains, data.rules, objects)
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 949, [], data.effects, data.move_types)
	return sim


func _healths(sim: Sim) -> Array:
	return sim.structures.list.map(func(item): return float(sim.hp[item.unit]))

# 初期地図に門がなくても、切替先で守備の門を補修した値を使う。
func _check_switched_fortification(stage: Dictionary) -> void:
	stage.events = [{"when": {"type": "time", "t": 0.1}, "do": [
		{"type": "switch_map", "map": "maps/st_castle.json", "mode": "keep", "resolve_map_assets": true},
	]}]
	var sim := _fixture(stage, false)
	var restored := _fixture(stage, false)
	var prepared := sim.prepare_checkpoint() and restored.prepare_checkpoint()
	_check(prepared, "門のない初期地図から切替つきの保存を準備する")
	if not prepared:
		return
	while sim.tick < 9 and sim.winner == -1:
		sim.step()
	var gate: Dictionary = {}
	for structure: Dictionary in sim.structures.list:
		if structure.ob.id == "gate_wood":
			gate = structure
			break
	var correct := sim.map_switches == 1 and not gate.is_empty() and is_equal_approx(sim.hp[gate.unit], 1120.0)
	_check(correct, "切替先で新しく置かれた守備の門も1120の耐久になる")
	if not correct:
		return
	var snapshot := sim.capture_checkpoint()
	_check(restored.restore_checkpoint(snapshot) and restored.capture_checkpoint() == snapshot,
		"地図切替後の補修済みの戦場を同じ記録へ復元する")
	var other := _fixture(stage.merged({"_defender_fortification_percent": 150}, true), false)
	_check(other.prepare_checkpoint() and not other.restore_checkpoint(snapshot), "耐久設定が食い違う戦場への再開は拒否する")
