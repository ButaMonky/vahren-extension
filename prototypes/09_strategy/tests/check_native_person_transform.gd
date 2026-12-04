extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	if check(ClassDB.class_has_method("BattleNative", "transform_unit"), "戦闘コアが変身に対応"):
		data = Loader.load_all()
		_verify()
	print("battle unit transform: %d passed, %d failed" % [passed, failed])
	quit(int(failed > 0))


func _fixture() -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var stage := {"_owners": ["captain", "enemy"], "squads": [
		{"team": 0, "leader": "soldier", "x": 5.5, "y": 5.5, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "soldier", "x": 11.5, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": []}]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 37, [], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _verify() -> void:
	var sim := _fixture()
	var restored := _fixture()
	if not check(sim.prepare_checkpoint() and restored.prepare_checkpoint(), "変身前から戦闘の保存を準備"):
		return
	var squad: int = sim.stage_squad_ids[0]
	var captain: int = sim.squad_leader[squad]
	var enemy: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var awakened := sim.type_ids.find("archer")
	sim.native.add_hazard({"shape": "circle", "center": sim.pos[captain], "radius": 0.1, "t0": 1, "t1": 2, "dps": 900.0})
	sim.step()
	var ratio: float = sim.hp[captain] / sim.max_hp[captain]
	var at: Vector2 = sim.pos[captain]
	var facing: Vector2 = sim.facing[captain]
	check(ratio > 0.0 and ratio < 1.0, "変身前の隊長は負傷している")
	check(not sim.native.call("transform_unit", captain, -1), "存在しない型は拒否")
	check(sim.native.call("transform_unit", captain, awakened), "同じ戦闘中のユニットを変身")
	sim._sync_unit_info(captain, sim.n)
	sim._pull()
	check(sim.utype[captain] == awakened and sim.pos[captain] == at and sim.facing[captain] == facing
		and sim.squad_leader[squad] == captain and sim.team[captain] == 0 and sim.n == 2
		and sim.battle_person_state("captain") == "alive", "人材・部隊・陣営・位置と向きを維持する")
	check(is_equal_approx(sim.hp[captain] / sim.max_hp[captain], ratio), "変身後も体力の割合を維持")
	var saved := sim.capture_checkpoint()
	if not check(not saved.is_empty() and restored.restore_checkpoint(saved)
		and restored.utype[captain] == awakened and restored.squad_leader[squad] == captain,
		"保存から変身後の型と部隊を復元"):
		return
	var enemy_hp: float = restored.hp[enemy]
	restored.order_attack(squad, sim.stage_squad_ids[1])
	for step in 60:
		restored.step()
	check(restored.hp[enemy] < enemy_hp, "再開後に変身後の弓兵として敵に攻撃できる")


func check(ok: bool, title: String) -> bool:
	print(("PASS " if ok else "NG ") + title)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok
