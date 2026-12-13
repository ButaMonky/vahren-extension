# ギミックの開始条件で人材・ユニット・時間を読む関数（#1762、LUA-QUERY-FUNCTIONS.md §7・段階 Q5）を確かめる。
#   配列の小関数（乱数なし）・find_persons・person_get・person_units・unit_hp・unit_max_hp・unit_alive・
#   unit_side・unit_distance・unit_distance_to・battle_time_left。乱数は誤り、命令数の上限は 10000 のまま。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Trigger := preload("res://scripts/gimmick_trigger.gd")

const PERSON := "local ids = find_persons{}\n" \
	+ "local us = person_units('hero')\n" \
	+ "return contains(ids, 'hero') and contains(ids, 'foe') and person_get('hero', 'id') == 'hero'\n" \
	+ "  and person_get('hero', 'state') == 'alive' and #us == 1 and unit_alive(us[1])"
const HP := "local us = person_units('foe')\n" \
	+ "return #us == 1 and unit_hp(us[1]) * 2 < unit_max_hp(us[1])"
const NEAR := "local a, b = person_units('hero')[1], person_units('foe')[1]\n" \
	+ "return a ~= nil and b ~= nil and unit_side(a) == 0 and unit_side(b) == 1\n" \
	+ "  and unit_distance(a, b) < 2 and unit_distance_to(a, 10.5, 10.5) < 1"
const LISTS := "local ids = sort_by(find_persons{}, function(id) return id end, 'desc')\n" \
	+ "local left = battle_time_left()\n" \
	+ "return left ~= nil and left > 0 and #ids == 2 and ids[1] == 'hero' and take(ids, 1)[1] == 'hero'\n" \
	+ "  and count(ids, function(id) return id == 'foe' end) == 1 and union({'a'}, {'b'})[2] == 'b'\n" \
	+ "  and except(ids, {'hero'})[1] == 'foe' and #filter(ids, function(id) return id ~= 'hero' end) == 1\n" \
	+ "  and #pick_random(ids, 5) == 2"

var passed := 0
var failed := 0


func check(label: String, condition: bool) -> bool:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return condition


func _initialize() -> void:
	await process_frame
	_check_alone()
	_check_battle()
	print("ギミックの開始条件の読み取り：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _evaluate(source: String) -> Array:
	var monitor := Trigger.new()
	monitor.prepare(source, "試験")
	var value := monitor.evaluate(Vector2i.ZERO, Vector2i.ZERO, false, 1, 30)
	return [value, monitor.problem]


# 戦闘につながっていない評価（読み取り係なし）と、乱数・命令数・書き込みの決まり。
func _check_alone() -> void:
	var empty := _evaluate("return #find_persons{} == 0 and person_get('hero', 'name') == nil and #person_units('hero') == 0\n"
		+ "  and unit_hp(0) == nil and unit_max_hp(0) == nil and unit_side(0) == nil and unit_alive(0) == false\n"
		+ "  and unit_distance(0, 1) == nil and unit_distance_to(0, 1, 1) == nil and battle_time_left() == nil")
	check("戦闘につながっていなければ空・nil・false：%s" % [empty], empty[0] == true and empty[1] == "")
	var lists := _evaluate("return #take({1, 2, 3}, 2) == 2 and contains({'a'}, 'a') and #pick_random({1, 2}, 2) == 2")
	check("配列の小関数が使える：%s" % [lists], lists[0] == true and lists[1] == "")
	var dice := _evaluate("return random_int(1, 3) >= 1")
	check("random_int は乱数の誤り：%s" % [dice], dice[0] == false and String(dice[1]).contains("ここでは乱数を使えません"))
	var pick := _evaluate("return #pick_random({1, 2, 3}, 1) == 1")
	check("pick_random で選ぶ呼び方は乱数の誤り：%s" % [pick], pick[0] == false and String(pick[1]).contains("ここでは乱数を使えません"))
	var unit := _evaluate("return unit_hp(-1) == nil")
	check("ユニット番号の誤り：%s" % [unit], unit[0] == false and String(unit[1]).contains("ユニット番号"))
	var point := _evaluate("return unit_distance_to(0, 'x', 1) == nil")
	check("地点の誤り：%s" % [point], point[0] == false and String(point[1]).contains("数で指定"))
	var write := _evaluate("find_persons = nil return true")
	check("関数を書き換えられない：%s" % [write], write[0] == false and String(write[1]).contains("変更できません"))
	var within := _evaluate("local n = 0 for i = 1, 2000 do n = n + 1 end return n == 2000")
	check("命令数の範囲内の繰り返しは動く：%s" % [within], within[0] == true)
	var over := _evaluate("local n = 0 for i = 1, 20000 do n = n + 1 end return true")
	check("命令数の上限は 10000 のまま：%s" % [over], over[0] == false and String(over[1]).contains("命令数"))
	var source := FileAccess.get_file_as_string("res://scripts/gimmick_trigger.gd")
	check("命令数の上限の値は 10000", source.contains("\"\", 10000)"))


func _fixture(data: Dictionary) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(24, 20), data.terrains, data.rules, data.objects)
	var stage := {"_owners": ["hero", "foe"], "squads": [
		{"team": 0, "leader": "soldier", "x": 3.5, "y": 3.5, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "soldier", "x": 20.5, "y": 16.5, "facing": [-1, 0], "hold": true, "troops": []}]}
	var programs := [
		{"name": "人材", "tracks": [{"type": "rain", "keys": [[0, 0.1]]}], "trigger": {"lua": PERSON}},
		{"name": "体力", "tracks": [{"type": "rain", "keys": [[0, 0.2]]}], "trigger": {"lua": HP}},
		{"name": "近い", "tracks": [{"type": "rain", "keys": [[0, 0.3]]}], "trigger": {"lua": NEAR}},
		{"name": "配列", "tracks": [{"type": "rain", "keys": [[0, 0.4]]}], "trigger": {"lua": LISTS}}]
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 77, programs, data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _started(sim: Sim) -> Array:
	var names: Array = sim.gimmicks.gimmicks.map(func(g: Dictionary) -> String: return String(g.data.name))
	names.sort()
	return names


func _check_battle() -> void:
	var data := Loader.load_all()
	var sim := _fixture(data)
	var restored := _fixture(data)
	if not check("再開の準備", sim.prepare_checkpoint() and restored.prepare_checkpoint()):
		return
	var hero := sim._person_unit("hero")
	var foe := sim._person_unit("foe")
	if not check("本人の隊長のユニットがある：%d %d" % [hero, foe], hero >= 0 and foe >= 0):
		return
	check("読み取り係は陣営の番号をそのまま返す", sim.battle_query_read("unit_side", foe, "") == 1
		and sim.battle_query_read("unit_alive", 999, "") == false and sim.battle_query_read("unit_hp", -1, "") == null
		and sim.battle_query_read("rand_index", 0, 3) == null and sim.battle_query_read("summon_unit", hero, {}) == null)
	check("残り秒は戦闘の残り時間", sim.battle_query_read("battle_time_left", 0, "") == sim.remaining_seconds())
	sim.team[foe] = 2
	check("中立（2）もそのまま返す", sim.battle_query_read("unit_side", foe, "") == 2)
	sim.team[foe] = 1
	sim.gimmicks.step(1)
	check("人材と配列の条件が最初の判定で始まる：%s" % [_started(sim)], _started(sim) == ["人材", "配列"])
	check("体力と距離の条件は待つ", sim.gimmicks._pending.size() == 2)
	var saved := sim.capture_checkpoint()
	sim.hp[foe] = 1.0
	sim.gimmicks.step(2)
	check("相手の体力が半分を切ると始まる：%s" % [_started(sim)], _started(sim) == ["人材", "体力", "配列"])
	sim.pos[hero] = Vector2(10.5, 10.5)
	sim.pos[foe] = Vector2(11.5, 10.5)
	sim.gimmicks.step(3)
	check("近づくと始まる：%s" % [_started(sim)], _started(sim) == ["人材", "体力", "近い", "配列"])
	check("待つ台本は残らない", sim.gimmicks._pending.is_empty())
	sim.gimmicks.step(4)
	check("条件を満たし続けても二重に始まらない", sim.gimmicks.gimmicks.size() == 4)
	var loaded := not saved.is_empty() and restored.restore_checkpoint(saved)
	if not check("待ちの台本を保存から読み直す：%s" % restored.checkpoint_problem, loaded):
		return
	check("読み直した後も2つ待つ", restored.gimmicks._pending.size() == 2)
	restored.hp[restored._person_unit("foe")] = 1.0
	restored.gimmicks.step(2)
	check("読み直した条件も人材と体力を読む：%s" % [_started(restored)], _started(restored).has("体力"))
