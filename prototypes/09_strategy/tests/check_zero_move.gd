# 移動0の隊長・部下が、移動指示・隊列追従・接触で運ばれないことを確認する。
# godot --headless --path . --script res://tests/check_zero_move.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")

var data: Dictionary
var passed := 0
var failed := 0


# 失敗した組み合わせを特定できるようにする。
func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", label)


# 5人の部下を横切る方向へ指示する。相手の攻撃や退却は起こさない。
func _battle(leader_move: float, troop_move: float, action_speed: float, boost := false) -> Sim:
	var defs: Dictionary = data.units.duplicate(true)
	var base: Dictionary = data.units.soldier.merged({"hp": 10000, "attack": 0,
		"radius": 0.625, "radius_press": 0.2, "speed": action_speed}, true)
	defs["front"] = base.merged({"move": leader_move}, true)
	defs["rear"] = base.merged({"move": troop_move}, true)
	if boost:
		defs.front.classic_status = [{"attr": "speed", "direct": true, "time": 12, "type": 2},
			{"attr": "move", "direct": true, "time": 20, "type": 2}]
		defs.rear.classic_move_scale = 0.015
		defs.rear.profile = {"stats": {"speed": 0, "move": 0}}
	var board := Map.new()
	board.setup(Map.blank_dict(48, 32), data.terrains, data.rules, data.objects)
	var stage := {"_owners": ["first", "second"], "_attack_team": 0, "combat": "vt",
		"move_style": "classic", "vt": {"army_retreat": false}, "squads": [
			{"team": 0, "leader": "front", "x": 24, "y": 16, "facing": [1, 0],
				"troops": [{"type": "rear", "count": 5}]},
			{"team": 1, "leader": "rear", "x": 44, "y": 16, "facing": [-1, 0],
				"troops": [], "hold": true}]}
	var rules: Dictionary = data.rules.duplicate(true)
	rules.combat = "vt"
	var sim := Sim.new()
	sim.setup(board, stage, defs, rules, 53, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	sim.order_move(sim.stage_squad_ids[0], Vector2(10, 16))
	return sim


# 素早さだけが0の兵は歩ける。移動力は行動ゲージと別に判定する。
func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	data = Loader.load_all()
	for speed: int in [0, 60]:
		var sim := _battle(2.0, 0.0, speed)
		var start := sim.pos.duplicate()
		var drift := 0.0
		for tick in 240:
			sim.step()
			for i in range(1, 6):
				drift = maxf(drift, sim.pos[i].distance_to(start[i]))
		_check(drift == 0.0, "部下の移動0、素早さ%d、最大変位%f" % [speed, drift])
		_check(sim.pos[0].x < start[0].x - 3.0, "移動可能な隊長が通過、素早さ%d" % speed)
		var fixed := _battle(0.0, 2.0, speed)
		var origin := fixed.pos[0]
		for tick in 120:
			fixed.step()
		_check(fixed.pos[0] == origin, "移動0の隊長、素早さ%d" % speed)
	# 付与後の型が兵種表にない場合も、0を分母にせず実効値を作品単位で表示する。
	var boosted := _battle(2.0, 0.0, 0.0, true)
	var main: Script = load("res://scripts/main.gd")
	var live: Dictionary = main.profile_live_stats(boosted, {}, 1)
	_check(roundi(live.get("speed", -1)) == 12 and roundi(live.get("move", -1)) == 20, "隊長の固定補正と表示")
	var initial: Vector2 = boosted.pos[1]
	for tick in 180:
		boosted.step()
	_check(boosted.pos[1].distance_to(initial) > 0.1, "補正後に移動できる")
	print("check_zero_move: %d passed, %d failed" % [passed, failed])
	quit(1 if failed else 0)
