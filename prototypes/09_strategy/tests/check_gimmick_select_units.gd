# #1792（#1357 の ⑥ の②）：ギミックの開始条件の select_units{...} と unit_*（技の Lua と同じ読み取り）を確かめる。
#   「地点の周りに敵が3人以上」の条件が、実際に3人目が入った次の判定で始まること、誤りの文、
#   途中保存（始まる少し前）から再開しても同じ刻みで始まること、乱数を引かないこと。
# 使い方：godot --headless --audio-driver Dummy --path . --script res://tests/check_gimmick_select_units.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Trigger := preload("res://scripts/gimmick_trigger.gd")

const OWNERS := ["hero", "r1", "r2", "r3", "r4"]
const MARK := Vector2(14.5, 10.5)
const RADIUS := 3.0
# 地点「橋」の半径3に、青（0）から見た敵が3人以上
const NEAR_BRIDGE := "return #select_units{base = 'mark', base_mark = '橋', radius = 3, side = 'enemy', team = 0} >= 3"
const LIMIT := 900

var passed := 0
var failed := 0
var data := {}


func check(label: String, condition: bool) -> bool:
	if condition:
		passed += 1
	else:
		failed += 1
		print("NG ", label)
	return condition


func _initialize() -> void:
	await process_frame
	if check("戦闘コアに select_units と Lua がある",
			ClassDB.class_has_method("BattleNative", "select_units") and ClassDB.class_exists("LuaAPI")):
		data = Loader.load_all()
		_check_alone()
		_check_reads()
		_check_errors()
		_check_firing()
	print("ギミックの select_units　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 青の本人1人（左）と、赤の4人（右から橋へ歩かせる）。program は開始条件の台本。
func _fixture(programs: Array) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 22), data.terrains, data.rules, data.objects)
	map.points["橋"] = MARK
	map.areas["砦"] = Rect2i(12, 8, 5, 5)
	var squads: Array = [{"team": 0, "leader": "soldier", "x": 3.5, "y": 10.5, "facing": [1, 0], "hold": true, "troops": []}]
	for y: float in [6.5, 9.5, 12.5, 16.5]:
		squads.append({"team": 1, "leader": "soldier", "x": 24.5, "y": y, "facing": [-1, 0], "hold": true, "troops": []})
	var stage := {"_owners": OWNERS, "squads": squads}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 61, programs, data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _program(source: String, name := "橋に敵") -> Dictionary:
	return {"name": name, "tracks": [{"type": "rain", "keys": [[0, 0.2]]}], "trigger": {"lua": source}}


func _march(sim: Sim) -> void:
	for slot in range(1, OWNERS.size()):
		sim.order_move(sim.stage_squad_ids[slot], MARK)


func _evaluate(source: String, sim: Sim = null) -> Array:
	var monitor := Trigger.new()
	monitor.prepare(source, "試験")
	var lookup := Callable(sim, "battle_query_read") if sim != null else Callable()
	var value := monitor.evaluate(Vector2i.ZERO, Vector2i.ZERO, false, 1, 30, Vector2i.ZERO,
		Callable(), Callable(), Callable(), Callable(), Callable(), lookup)
	return [value, monitor.problem]


# 戦闘につながっていなければ空・nil・false。乱数の選び方は戦闘の外でも誤り。
func _check_alone() -> void:
	var empty := _evaluate("return #select_units{base = 'mark', base_mark = '橋', radius = 3, side = 'both'} == 0\n"
		+ "  and unit_is_leader(0) == false and unit_is_building(0) == false and unit_is_copy(0) == false\n"
		+ "  and unit_person(0) == nil and unit_origin(0) == nil and unit_type(0) == nil and unit_pos(0) == nil\n"
		+ "  and unit_has_status(0, 'poison') == false and unit_stat(0, 'attack') == nil")
	check("戦闘の外では空・nil・false：%s" % [empty], empty[0] == true and empty[1] == "")
	var dice := _evaluate("return #select_units{base = 'mark', base_mark = '橋', radius = 3, side = 'both', pick = 'random'} > 0")
	check("戦闘の外でも pick = random は乱数の誤り：%s" % [dice], dice[0] == false and String(dice[1]).contains("ここでは乱数を使えません"))
	var unknown := _evaluate("return #select_units{base = 'mark', base_mark = '橋', radius = 3, color = 'red'} > 0")
	check("知らない欄は誤り：%s" % [unknown], String(unknown[1]).contains("知らない欄 color"))


# unit_* の値と、select_units の基準ごとの結果。
func _check_reads() -> void:
	var sim := _fixture([_program(NEAR_BRIDGE)])
	check("開始条件に select_units があれば目印と人材の番号を登録する", sim._target_by_script and sim._target_points.has("橋"))
	var plain := _fixture([_program("return battle_tick() > 5")])
	check("select_units が無い戦闘では登録しない（途中保存の版を変えない）", not plain._target_by_script)
	var hero: int = sim._person_unit("hero")
	var reds: Array = []
	for slot in range(1, OWNERS.size()):
		reds.append(sim._person_unit(OWNERS[slot]))
	var values := _evaluate(("local u = %d\nlocal x, y = unit_pos(u)\n" % hero)
		+ "return unit_is_leader(u) and not unit_is_building(u) and not unit_is_copy(u) and unit_person(u) == 'hero'\n"
		+ "  and unit_origin(u) == 'hero' and unit_type(u) == 'soldier' and x > 3.49 and x < 3.51 and y > 10.49 and y < 10.51\n"
		+ "  and unit_has_status(u, 'poison') == false and unit_stat(u, 'attack') ~= nil and unit_stat(u, 'nothing') == nil\n"
		+ "  and unit_is_leader(999) == false and unit_pos(999) == nil", sim)
	check("unit_* を技の Lua と同じ値で読む：%s" % [values], values[0] == true and values[1] == "")
	var all: Variant = sim.battle_query_read("select_units", 0, {"base": "mark", "base_mark": "橋", "shape": "all", "side": "both"})
	check("side = both は team なしで全員：%s" % [all], all == [hero] + reds)
	var foes: Variant = sim.battle_query_read("select_units", 0, {"base": "mark", "base_mark": "橋", "shape": "all", "side": "enemy", "team": 0})
	var mates: Variant = sim.battle_query_read("select_units", 0, {"base": "mark", "base_mark": "橋", "shape": "all", "side": "ally", "team": 1})
	check("青から見た敵＝赤から見た味方：%s %s" % [foes, mates], foes == reds and mates == reds)
	var own: Variant = sim.battle_query_read("select_units", 0, {"base": "mark", "base_mark": "橋", "shape": "all", "side": "ally", "team": 0})
	check("青から見た味方は青の本人だけ：%s" % [own], own == [hero])
	var nearest: Variant = sim.battle_query_read("select_units", 0, {"base": "person", "base_person": "hero", "shape": "all",
		"side": "enemy", "team": 0, "pick": "nearest", "count": 2})
	check("人材を基準に近い順：%s" % [nearest], nearest == [reds[1], reds[2]])
	var by_unit: Variant = sim.battle_query_read("select_units", 0, {"base": "unit", "base_unit": reds[0], "radius": 3.5, "side": "ally"})
	check("base = unit はその人から見た味方（team なし）：%s" % [by_unit], by_unit == [reds[0], reds[1]])
	var area := _evaluate("local list = select_units{base = 'mark', base_mark = '砦', shape = 'area', area = '砦', side = 'both'}\n"
		+ "return #list == 0", sim)
	check("区域の形も使える：%s" % [area], area[0] == true and area[1] == "")


func _expect_error(sim: Sim, label: String, spec: String, words: String) -> void:
	var result := _evaluate("return #select_units%s >= 0" % spec, sim)
	check("%s：%s" % [label, result[1]], result[0] == false and String(result[1]).contains(words))


func _check_errors() -> void:
	var sim := _fixture([_program(NEAR_BRIDGE)])
	var before: String = sim.native.checksum()
	for base: String in ["self", "target", "impact"]:
		_expect_error(sim, "base = %s は誤り" % base, "{base = '%s', radius = 3, side = 'both'}" % base,
			"base = \"%s\" は使えません" % base)
	_expect_error(sim, "base が無いのは誤り", "{radius = 3, side = 'both'}", "base（")
	_expect_error(sim, "円に radius が無いのは誤り", "{base = 'mark', base_mark = '橋', side = 'both'}", "radius（半径）が要ります")
	_expect_error(sim, "扇に radius が無いのは誤り", "{base = 'unit', base_unit = 0, shape = 'fan', angle = 90, side = 'both'}",
		"shape = \"fan\" には radius")
	_expect_error(sim, "skip_affected は誤り", "{base = 'mark', base_mark = '橋', radius = 3, side = 'both', skip_affected = true}",
		"skip_affected")
	_expect_error(sim, "pick = random は乱数の誤り", "{base = 'mark', base_mark = '橋', shape = 'all', side = 'both', pick = 'random', count = 1}",
		"ここでは乱数を使えません")
	_expect_error(sim, "候補が足りても pick = random は誤り", "{base = 'mark', base_mark = '橋', shape = 'all', side = 'both', pick = 'random', count = 9}",
		"ここでは乱数を使えません")
	_expect_error(sim, "pick = lua は誤り", "{base = 'mark', base_mark = '橋', radius = 3, side = 'both', pick = 'lua'}",
		"pick = \"lua\" は使えません")
	_expect_error(sim, "敵を選ぶのに team が無いのは誤り", "{base = 'mark', base_mark = '橋', radius = 3, side = 'enemy'}",
		"team = 0 か 1 で書いてください")
	_expect_error(sim, "side を省く（味方）のに team が無いのは誤り", "{base = 'person', base_person = 'hero', radius = 3}",
		"side = \"ally\" のときは")
	_expect_error(sim, "team は 0 か 1", "{base = 'mark', base_mark = '橋', radius = 3, side = 'enemy', team = 2}",
		"team は 0 か 1")
	_expect_error(sim, "base = unit に team は書けない", "{base = 'unit', base_unit = 0, radius = 3, side = 'enemy', team = 0}",
		"team を書けません")
	_expect_error(sim, "地点を基準に扇は誤り", "{base = 'mark', base_mark = '橋', shape = 'fan', radius = 3, side = 'both'}",
		"向きが決まらない")
	_expect_error(sim, "地点を基準に線は誤り", "{base = 'mark', base_mark = '橋', shape = 'line', length = 3, width = 1, side = 'both'}",
		"向きが決まらない")
	_expect_error(sim, "地点を基準に include_self は誤り", "{base = 'mark', base_mark = '橋', radius = 3, side = 'both', include_self = false}",
		"include_self")
	_expect_error(sim, "欄の値の誤りは技と同じ文", "{base = 'mark', base_mark = '橋', radius = 99, side = 'both'}",
		"半径は 0.05〜64")
	var fan := _evaluate("return #select_units{base = 'unit', base_unit = 0, shape = 'fan', angle = 90, radius = 30, side = 'enemy'} == 4", sim)
	check("base = unit なら扇を使える（その人の向き）：%s" % [fan], fan[0] == true and fan[1] == "")
	check("選んでも誤りでも戦闘の状態（乱数を含む照合値）は変わらない", sim.native.checksum() == before)


# 地点の周りに敵が3人以上になったら始まる。途中保存から再開しても同じ刻み。
func _check_firing() -> void:
	var original := _fixture([_program(NEAR_BRIDGE)])
	var restored := _fixture([_program(NEAR_BRIDGE)])
	var saving := _fixture([_program(NEAR_BRIDGE)])
	if not check("途中保存の準備", original.prepare_checkpoint() and restored.prepare_checkpoint() and saving.prepare_checkpoint()):
		return
	_march(original)
	var reached := -1
	var started := -1
	var counts: Array = []
	for i in LIMIT:
		original.step()
		var inside: Array = original.battle_query_read("select_units", 0,
			{"base": "mark", "base_mark": "橋", "radius": RADIUS, "side": "enemy", "team": 0})
		counts.append(inside.size())
		if reached < 0 and inside.size() >= 3:
			reached = original.tick
		if not original.gimmicks.gimmicks.is_empty():
			started = int(original.gimmicks.gimmicks[0].start)
			break
	print("3人目が入った刻み %d、始まり %d" % [reached, started])
	check("赤が橋に集まる：3人目が入った刻み %d" % reached, reached > 10)
	check("3人目が入った次の判定で始まる：入った %d・始まり %d" % [reached, started], started == reached + 1)
	check("始まる前の判定は3人未満：%s" % [counts.slice(maxi(0, counts.size() - 4))],
		counts.size() >= 2 and counts[counts.size() - 3] < 3)
	if started < 0:
		return
	var checksum: String = original.native.checksum()
	# 始まる5刻み前で保存し、別の戦闘で読み直して続ける。
	_march(saving)
	for i in started - 6:
		saving.step()
	var bytes := saving.capture_checkpoint()
	check("始まる前の保存では待ちのまま", saving.gimmicks.gimmicks.is_empty() and not bytes.is_empty())
	if not check("途中保存から読み直す：%s" % restored.checkpoint_problem, restored.restore_checkpoint(bytes)):
		return
	check("読み直した戦闘も目印を持つ", restored._target_by_script and restored._target_points.has("橋"))
	var again := -1
	for i in 30:
		restored.step()
		if not restored.gimmicks.gimmicks.is_empty():
			again = int(restored.gimmicks.gimmicks[0].start)
			break
	check("再開しても同じ刻みで始まる：%d と %d" % [started, again], again == started)
	var same_place := original.pos == restored.pos and original.hp == restored.hp
	check("始まった刻みの戦場が同じ（乱数を余分に引いていない）", restored.tick == original.tick and same_place)
	check("C++ の照合値も同じ", restored.native.checksum() == checksum)
