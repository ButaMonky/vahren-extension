# 範囲技が部隊に触れなくても、同じ刻みに景観物が傷つくことを戦闘の入口から確認する。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const CENTER := Vector2(9.5, 5.5)
const DODGED := CENTER + Vector2(0, 3)
const ATTACK := 24.0

var passed := 0
var failed := 0
var _same_units := true


func _initialize() -> void:
	if not ClassDB.class_has_method("BattleNative", "get_area_impacts"):
		_check(false, "発動した円を通常戦闘から読める")
	else:
		_run()
	print("範囲技と景観物：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 同じ種・部隊・命令の戦いを用意し、違いを景観物の有無だけにする。
func _fixture(data: Dictionary, with_scenery: bool) -> Sim:
	var raw := Map.blank_dict(25, 15)
	raw.terrain_palette = {"g": "dirt"}
	for y in raw.terrain.size():
		raw.terrain[y] = "g".repeat(25)
	raw.variation_seed = 42007
	if with_scenery:
		raw.objects = [
			{"id": "area_wood", "x": 9, "y": 5},
			{"id": "area_fuel", "x": 10, "y": 5},
			{"id": "area_stable", "x": 9, "y": 6},
			{"id": "area_stable", "x": 11, "y": 5}]
	var objects: Dictionary = data.objects.duplicate()
	objects.area_wood = {"hp": 24, "scenery": true, "passable": true,
		"transitions": {"broken": "area_stump"}}
	objects.area_stump = {"hp": 1, "scenery": true, "passable": true}
	objects.area_fuel = {"hp": 30, "scenery": true, "burnable": true, "passable": true}
	objects.area_stable = {"hp": 100, "scenery": true, "passable": true}
	var rules: Dictionary = data.rules.duplicate()
	rules.damage_random = 0.2
	var units: Dictionary = data.units.duplicate()
	var caster: Dictionary = data.units.archer.duplicate()
	caster.merge({"hp": 100, "atk": ATTACK, "speed": 0, "radius": 0.2, "cooldown": 0.8}, true)
	var target: Dictionary = data.units.archer.duplicate()
	target.merge({"hp": 100, "atk": 0, "speed": 0, "radius": 0.2, "range": 0}, true)
	units.area_caster = caster
	units.area_target = target
	var m := Map.new()
	m.setup(raw, data.terrains, rules, objects)
	var stage := {"squads": [
		{"team": 0, "leader": "area_caster", "x": 3.5, "y": 5.5, "facing": [1, 0],
			"troops": [], "hold": true,
			"leader_skill": {"name": "試験の範囲技", "kind": "area_burst",
				"reach": 7.0, "radius": 1.0, "windup": 0.2}},
		{"team": 1, "leader": "area_target", "x": CENTER.x, "y": CENTER.y, "facing": [-1, 0],
			"troops": [], "hold": true}]}
	var sim := Sim.new()
	sim.setup(m, stage, units, rules, 9127, [], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _run() -> void:
	var data := Loader.load_all()
	var wooded := _fixture(data, true)
	var bare := _fixture(data, false)
	_check(wooded.scenery.list.size() == 4 and wooded.n == 2 and bare.n == 2,
		"木を戦闘ユニットに登録しない")
	var started := false
	for i in 90:
		_step_both(wooded, bare)
		if not wooded.native.get_area_bursts().is_empty():
			started = true
			break
	_check(started, "地図に固定した円の溜めが始まる")
	if not started:
		return
	for s in [wooded, bare]:
		_push_once(s, CENTER, DODGED - CENTER)
	var props := wooded.scenery.list
	var impact: PackedFloat32Array = []
	var before := true
	for i in 15:
		_step_both(wooded, bare)
		impact = wooded.native.get_area_impacts()
		if not impact.is_empty():
			break
		before = before and props[0].hp == 24
	_check(before and wooded.hp[1] == 100 and wooded.pos[1].is_equal_approx(DODGED),
		"溜め中は木が無傷で、最初の対象は発動前に円から出られる")
	_check(impact.size() == 4 and Vector2(impact[0], impact[1]).is_equal_approx(CENTER)
		and is_equal_approx(impact[2], 1.0) and is_equal_approx(impact[3], ATTACK),
		"命中する部隊がいなくても固定した地面に一度だけ威力を出す")
	_check(props[0].hp == 0 and props[0].get("life_state") == "broken" and props[0].ob.id == "area_stump",
		"円内の木が威力のぶんだけ傷つき、既存の設定で切り株に置き換わる")
	_check(props[1].hp == 6 and props[1].get("life_state") == "burning"
		and props[2].hp == 76 and props[3].hp == 100,
		"円の縁は含め、範囲外は無傷。燃える物の設定も従来どおり")
	var order: Array[int] = []
	for ev: Dictionary in wooded.view_events:
		if ev.type == "scenery_state":
			order.append(int(ev.ob.x))
	_check(order == [9, 10] and not wooded.want_events and wooded.events.is_empty(),
		"景観物の番号順で更新し、戦闘表示用の出来事を有効にする必要がない")

	_step_both(wooded, bare)
	_check(wooded.native.get_area_impacts().is_empty() and props[2].hp == 76 and props[1].hp < 6,
		"発動した円は次の刻みに持ち越さず、燃焼だけ続く")
	for s in [wooded, bare]:
		_push_once(s, DODGED, CENTER - DODGED)
	var soldier_hit := false
	for i in 90:
		_step_both(wooded, bare)
		if wooded.hp[1] < 100:
			soldier_hit = true
			break
	_check(soldier_hit and _same_units and wooded.hp == bare.hp,
		"次の攻撃の乱数による体力変化まで、木がある場合とない場合で一致")


# 地図ギミックと同じ当たり判定で、攻撃対象を一刻みだけ横へ動かす。
func _push_once(sim: Sim, point: Vector2, offset: Vector2) -> void:
	sim.native.add_hazard({"shape": "circle", "center": point, "radius": 0.2,
		"t0": sim.tick + 1, "t1": sim.tick + 2, "push": offset / sim.dt})


func _step_both(a: Sim, b: Sim) -> void:
	a.step()
	b.step()
	_same_units = _same_units and a.checksum() == b.checksum() and a.hp == b.hp


func _check(ok: bool, what: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + what)
