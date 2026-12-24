# #2722 戦闘中の地図切替で取り消された台本の移動（ai.move）を、着いた（on_arrive）扱いにしない。
#   ・旧地図の移動の途中で切り替えると、on_arrive も on_move_timeout も呼ばれず、見張りから外れて組み込みの作戦に戻る。
#   ・切替の後に改めて ai.move した移動は、着いたときに1回だけ on_arrive。
#   ・切替なしの自然な到着は今までどおり1回だけ on_arrive。
# 台本と地図はこの試験のための自作。
# 使い方：godot --headless --audio-driver Dummy --path . --script res://tests/check_issue_2722_switch_arrive.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const SEED := 2722
const RATE := 30

var passed := 0
var failed := 0
var data := {}

# 1.5 秒で部隊 A を遠い地点へ動かす。12 秒の時点で A が台本の移動をしておらず、まだ着いていなければ（切替で取り消された場合）、
#   改めて A の隊長の今いる所へ動かす（すぐ着く移動）。
const SOURCE := """
function on_start(ai)
    ai.memo.a = ai.squads()[1]
    ai.memo.timer = ai.every(1.5, function(ai)
        ai.log("move", tostring(ai.move(ai.memo.a, 14.5, 2.5, 0)))
        ai.cancel(ai.memo.timer)
    end)
    ai.memo.timer2 = ai.every(12, function(ai)
        if not ai.moving(ai.memo.a) and not ai.memo.arrived then
            ai.log("move2", tostring(ai.move_to_unit(ai.memo.a, ai.leader(ai.memo.a), 0)))
        end
        ai.cancel(ai.memo.timer2)
    end)
end
function on_arrive(ai, s)
    ai.memo.arrived = true
    ai.log("arrive", s, battle_tick())
end
function on_move_timeout(ai, s)
    ai.log("timeout", s, battle_tick())
end
"""


func _initialize() -> void:
	data = Loader.load_all()
	_check_switch()
	_check_plain()
	print("check_issue_2722_switch_arrive: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _types() -> Dictionary:
	var chip: Dictionary = data.units.soldier.chip
	return {
		"ai_captain": {"name": "隊長", "hp": 3000, "atk": 4, "def": 0, "speed": 1.2, "move": "foot", "range": 0.3,
			"ranged": false, "radius": 0.4, "cooldown": 1.0, "chip": chip},
		"ai_soldier": {"name": "兵", "hp": 2000, "atk": 4, "def": 0, "speed": 1.3, "move": "foot", "range": 0.3,
			"ranged": false, "radius": 0.35, "cooldown": 1.0, "chip": chip},
	}


func _fixture() -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "ai_captain", "x": 4, "y": 6, "facing": [1, 0], "troops": [{"type": "ai_soldier", "count": 3}]},
		{"team": 1, "leader": "ai_captain", "x": 34, "y": 20, "facing": [-1, 0], "troops": [{"type": "ai_soldier", "count": 3}]},
	]
	var stage := {"squads": squads, "move_style": "classic", "vt": {"army_tactics": true}, "_owners": ["ai_hero", ""],
		"ai_scripts": {"0": {"source": SOURCE}}}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 600
	var sim := Sim.new()
	sim.setup(map, stage, _types(), rules, SEED, [], EffectData.effects_v2(data.effects), data.move_types)
	return sim


func _logged(sim: Sim, text: String) -> Array[String]:
	var out: Array[String] = []
	for line: String in sim.ai_scripts.logs:
		var body := line.get_slice("] ", 1)
		if body.begins_with(text):
			out.append(body)
	return out


func _check_switch() -> void:
	var sim := _fixture()
	var a: int = sim.stage_squad_ids[0]
	for i in RATE * 2:
		sim.step()
	_check(_logged(sim, "move") == ["move true"] and sim.ai_scripts.moves.has(a), "旧地図で ai.move を受け付けた")
	sim.switch_map(Map.blank_dict(40, 24), [], "keep")
	for i in 5:
		sim.step()
	_check(_logged(sim, "arrive").is_empty() and _logged(sim, "timeout").is_empty(),
		"切替で取り消された移動は on_arrive・on_move_timeout を呼ばない（%s %s）" % [_logged(sim, "arrive"), _logged(sim, "timeout")])
	_check(not sim.ai_scripts.moves.has(a), "取り消された移動は見張りから外れる")
	# 組み込みの作戦（軍の作戦）に戻る：次の見直しで敵を狙う命令（攻撃）を受ける。
	var back := false
	while sim.tick < RATE * 12 - 2:
		sim.step()
		if sim.squad_order[a] == 2:
			back = true
			break
	_check(back, "取り消された後、軍の作戦の命令（敵を狙う）に戻る")
	var arrive_tick := -1
	for i in RATE * 20:
		sim.step()
		if not _logged(sim, "arrive").is_empty():
			arrive_tick = sim.tick
			break
	for i in RATE:
		sim.step()
	_check(_logged(sim, "move2") == ["move2 true"], "新しい地図で ai.move を受け付けた（%s）" % [_logged(sim, "move2")])
	_check(arrive_tick > 0 and _logged(sim, "arrive").size() == 1, "新しい地図の移動は着いたときに1回だけ on_arrive（%s）" % [_logged(sim, "arrive")])


func _check_plain() -> void:
	var sim := _fixture()
	var a: int = sim.stage_squad_ids[0]
	for i in RATE * 60:
		sim.step()
		if not _logged(sim, "arrive").is_empty():
			break
	for i in RATE:
		sim.step()
	_check(_logged(sim, "arrive").size() == 1 and _logged(sim, "arrive")[0].begins_with("arrive %d " % a),
		"切替なしの自然な到着は1回だけ on_arrive（%s）" % [_logged(sim, "arrive")])
	_check(_logged(sim, "move2").is_empty(), "切替なしでは2つ目の移動を出さない")
