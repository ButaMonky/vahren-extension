# 召喚する兵の出現位置、人数、識別番号と生き残りの扱いを確かめる。
extends SceneTree

const SIZE := Vector2i(20, 16)
const A := Vector2(5.5, 5.5)
const B := Vector2(5.5, 11.5)
const OPPOSING_A := Vector2(10.5, 5.5)
const OPPOSING_B := Vector2(10.5, 11.5)
const NORMAL := -1
const SEARCH_RADIUS := 3

var passed := 0
var failed := 0


func _initialize() -> void:
	_check_legacy()
	if ClassDB.class_has_method("BattleNative", "get_summon_sources"):
		_check_waves()
		_check_placement()
		_check_no_spawn("underfoot")
		_check_no_spawn("occupied")
	elif "--legacy-only" not in OS.get_cmdline_user_args():
		_check(false, "兵ごとに呼び出した人材の番号を読める")
	print("召喚の計算：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 使う兵種の番号を、呼び出す人材の定義の前に決める。
func _battle(summon: bool, layout := "normal", two_casters := false) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	heights.resize(SIZE.x * SIZE.y)
	walk.resize(heights.size())
	costs.resize(heights.size())
	walk.fill(1)
	costs.fill(10)
	if layout == "underfoot":
		for cell in _candidates(A):
			walk[cell.y * SIZE.x + cell.x] = 2 # 地面なし。飛ぶ兵もここには出られない
	elif layout == "skip":
		walk[4 * SIZE.x + 4] = 2
		walk[4 * SIZE.x + 5] = 0
	battle.set_map(SIZE.x, SIZE.y, heights, walk, costs, heights)
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0})
	var child: int = battle.add_unit_type({"hp": 80, "atk": 0, "range": 0, "radius": 0.25,
		"speed": 0, "ranged": true, "move": "fly" if layout == "underfoot" else "foot"})
	var passive: int = battle.add_unit_type({"hp": 100, "atk": 0, "range": 0, "radius": 0.25,
		"speed": 0, "ranged": true})
	var def := {"hp": 100, "atk": 20, "range": 5, "radius": 0.25, "speed": 0,
		"cooldown": 0, "ranged": true}
	if summon:
		var size := 3 if layout == "skip" else 2
		def["summon_wave"] = {"unit_type": child, "count": size, "alive_cap": 3, "windup": 0.10}
	var caster: int = battle.add_unit_type(def)
	battle.begin(175)
	battle.add_squad(0, caster, A, Vector2.RIGHT)
	if two_casters:
		battle.add_squad(0, caster, B, Vector2.RIGHT)
	battle.add_squad(1, passive, OPPOSING_A, Vector2.LEFT)
	if two_casters:
		battle.add_squad(1, passive, OPPOSING_B, Vector2.LEFT)
	if layout == "occupied":
		for cell in _candidates(A):
			battle.add_squad(0, passive, Vector2(cell) + Vector2(0.5, 0.5), Vector2.RIGHT)
	elif layout == "skip":
		# 同じマスにはいないが、隣のマスにいる体が候補の中心付近にかかる。
		var blocker: int = battle.add_unit_type({"hp": 100, "atk": 0, "range": 0, "radius": 0.49,
			"speed": 0, "ranged": true})
		battle.add_squad(0, blocker, Vector2(7.1, 4.5), Vector2.RIGHT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


# 詠唱は1刻み目に始まる。30Hzの0.10秒はそれから3刻み待つ。
func _check_waves() -> void:
	var battle := _battle(true, "normal", true)
	for i in 3:
		battle.step()
	_check(battle.unit_count() == 4, "溜めの途中は兵を出さない")
	battle.step()
	var origins: PackedInt32Array = battle.get_summon_sources()
	var positions: PackedVector2Array = battle.get_positions()
	var first := origins == PackedInt32Array([NORMAL, NORMAL, NORMAL, NORMAL, 0, 0, 1, 1])
	_check(first and battle.squad_count() == 6, "同時に発動した兵を人材番号の順で末尾に追加")
	if not first:
		return
	var info: PackedInt32Array = battle.get_unit_info()
	_check(info[4 * 3 + 1] == 0 and info[4 * 3 + 2] == 4 and info[6 * 3 + 2] == 5
		and battle.get_squad_members(0) == PackedInt32Array([0]) and battle.get_squad_members(1) == PackedInt32Array([1]),
		"選んだ兵種を戦闘専用の部隊に追加し、元の出撃部隊とは別にする")
	_check(positions[4].is_equal_approx(Vector2(4.5, 4.5)) and positions[5].is_equal_approx(Vector2(5.5, 4.5))
		and positions[6].is_equal_approx(Vector2(4.5, 10.5)) and positions[7].is_equal_approx(Vector2(5.5, 10.5)),
		"同じ距離なら行・列の順で空きマスを使う")
	var rerun := _battle(true, "normal", true)
	for i in 4:
		rerun.step()
	_check(rerun.get_summon_sources() == origins and rerun.get_positions() == positions,
		"同じ種で同じ兵の番号と位置を再現")
	for i in 24:
		battle.step()
	var capped: PackedInt32Array = battle.get_summon_sources()
	_check(capped == PackedInt32Array([NORMAL, NORMAL, NORMAL, NORMAL, 0, 0, 1, 1, 0, 1])
		and _living_from(battle, 0) == 3 and _living_from(battle, 1) == 3,
		"次の波は生存上限まで不足分だけ出し、人材ごとに上限を数える")
	if capped.size() != 10:
		return
	var current: PackedVector2Array = battle.get_positions()
	var until: int = battle.get_tick() + 1
	battle.add_hazard({"shape": "circle", "center": current[4], "radius": 0.10,
		"t0": until, "t1": until + 1, "dps": 9000.0})
	for i in 12:
		battle.step()
	var after: PackedInt32Array = battle.get_summon_sources()
	var life: PackedByteArray = battle.get_alive()
	_check(after.size() == 11 and after.slice(0, capped.size()) == capped and after[-1] == 0 and life[4] == 0
		and _living_from(battle, 0) == 3 and _living_from(battle, 1) == 3,
		"一人倒れるとその人材だけ再補充し、倒れた兵の番号は使い回さない")


# 先の候補が足場不足・通行不可・体の重なりなら、次の候補へ進む。
func _check_placement() -> void:
	var battle := _battle(true, "skip")
	for i in 4:
		battle.step()
	var pos: PackedVector2Array = battle.get_positions()
	_check(pos.size() == 6 and pos[3].is_equal_approx(Vector2(4.5, 5.5))
		and pos[4].is_equal_approx(Vector2(6.5, 5.5)) and pos[5].is_equal_approx(Vector2(4.5, 6.5)),
		"空白と通行不可、マスをまたぐ体を避けて次の候補へ出す")


# 置ける場所が一つもないときは、兵も空の部隊も増やさない。
func _check_no_spawn(layout: String) -> void:
	var battle := _battle(true, layout)
	var units_before: int = battle.unit_count()
	var squads_before: int = battle.squad_count()
	for i in 20:
		battle.step()
	var origins: PackedInt32Array = battle.get_summon_sources()
	_check(battle.unit_count() == units_before and battle.squad_count() == squads_before
		and origins.count(NORMAL) == units_before,
		"飛ぶ兵でも足場のない所には出さない" if layout == "underfoot" else "空きがないと兵と部隊を追加しない")


func _check_legacy() -> void:
	var battle := _battle(false)
	battle.step()
	var hp: PackedFloat32Array = battle.get_hp()
	_check(battle.unit_count() == 2 and battle.squad_count() == 2 and hp == PackedFloat32Array([100, 80]),
		"設定のない兵種は従来どおりすぐに相手を一体攻撃")


func _living_from(battle: Object, owner: int) -> int:
	var sources: PackedInt32Array = battle.get_summon_sources()
	var life: PackedByteArray = battle.get_alive()
	var count := 0
	for i in sources.size():
		if sources[i] == owner and life[i] == 1:
			count += 1
	return count


func _candidates(center: Vector2) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var origin := Vector2i(center)
	for d in range(1, SEARCH_RADIUS + 1):
		for y in range(-d, d + 1):
			for x in range(-d, d + 1):
				if maxi(absi(x), absi(y)) == d:
					cells.append(origin + Vector2i(x, y))
	return cells


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
