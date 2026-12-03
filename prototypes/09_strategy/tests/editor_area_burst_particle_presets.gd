# 範囲技の発動と術者を、命中のない場合も実際の戦闘通知で確かめる。
extends SceneTree

const PULSE_METHOD := &"get_area_burst_pulses"
const RATE := 30
const SIZE := Vector2i(16, 14)
const CENTER := Vector2(8.5, 6.5)
const FIRST := Vector2(5.5, 6.5)
const SECOND := Vector2(6.5, 5.5)
const RADIUS := 1.25
const POWER := 8.0

var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	if not _check(ClassDB.class_exists("BattleNative"), "Windowsの戦闘ライブラリを読み込む"):
		_finish()
		return
	_check_native_events()
	_finish()


# ID 0・1 は1刻み目に構え、ID 6 の地面の技は6刻み目に設置する。
func _native_fixture() -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var heights := PackedInt32Array()
	var walk := PackedByteArray()
	var costs := PackedInt32Array()
	heights.resize(SIZE.x * SIZE.y)
	walk.resize(heights.size())
	walk.fill(1)
	costs.resize(heights.size())
	costs.fill(10)
	battle.set_map(SIZE.x, SIZE.y, heights, walk, costs, heights)
	battle.set_rules({"tick_rate": RATE, "damage_random": 0.0})
	var unit := {"hp": 100.0, "atk": POWER, "radius": 0.25, "cooldown": 0.0, "speed": 0.0, "range": 4.0, "ranged": true}
	var area := unit.duplicate()
	area.area_burst = {"radius": RADIUS, "windup": 5.0 / RATE}
	var repeating: int = battle.add_unit_type(area)
	var single: int = battle.add_unit_type(area)
	battle.set_area_burst_repeat(repeating, 2, 0.10)
	var field := unit.duplicate()
	field.ground_field = {"radius": RADIUS, "duration": 1.0, "interval": 0.5, "atk_factor": 1.0}
	var ground: int = battle.add_unit_type(field)
	var neutral := unit.duplicate()
	neutral.range = 0.0
	var idle: int = battle.add_unit_type(neutral)
	battle.begin(376)
	battle.add_squad(0, repeating, FIRST, Vector2.RIGHT)
	battle.add_squad(0, single, SECOND, Vector2.RIGHT)
	for point in [Vector2(1.5, 1.5), Vector2(1.5, 11.5), Vector2(13.5, 1.5), Vector2(13.5, 11.5)]:
		battle.add_squad(0, idle, point, Vector2.RIGHT)
	battle.add_squad(0, ground, Vector2(6.5, 7.5), Vector2.RIGHT)
	battle.add_squad(1, idle, CENTER, Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


func _check_native_events() -> void:
	var battle := _native_fixture()
	var introduced: bool = battle.has_method(PULSE_METHOD)
	_check(introduced, "術者つき範囲発動通知を利用できる")
	battle.step()
	var pending: PackedFloat32Array = battle.get_area_bursts()
	_check(pending == PackedFloat32Array([0, CENTER.x, CENTER.y, RADIUS, 0, 1, CENTER.x, CENTER.y, RADIUS, 0]),
		"同じ中心を狙う2人が1刻み目に構える")
	_check(battle.get_area_impacts().is_empty(), "構え中は確定済みの円がない")
	var ready_empty := true
	# 既存地図効果が範囲技の発動より先に対象を押し、別種の被弾通知も残す。
	battle.add_hazard({"shape": "circle", "center": CENTER, "radius": 0.2,
		"t0": 6, "t1": 7, "push": Vector2(0, 180), "dps": 30.0})
	for tick in range(2, 6):
		battle.step()
		if introduced:
			ready_empty = ready_empty and battle.call(PULSE_METHOD).is_empty()
	battle.step()
	var scene_row := PackedFloat32Array([CENTER.x, CENTER.y, RADIUS, POWER])
	var previous: PackedFloat32Array = battle.get_area_impacts()
	var events: PackedFloat32Array = battle.get_events()
	_check(previous == scene_row + scene_row + scene_row and battle.get_ground_fields().size() == 7,
		"同じ円が景観用に3件あり、そのうち1件は地面の技")
	_check(events == PackedFloat32Array([3, -1, 7, 0, 6]) and battle.get_hp()[7] == 99.0,
		"範囲の命中は0件で、地図効果だけが対象を押して傷つける")
	if introduced:
		_check(ready_empty and battle.call(PULSE_METHOD) == PackedFloat32Array([0, CENTER.x, CENTER.y, RADIUS, 1, CENTER.x, CENTER.y, RADIUS]),
			"同じ刻み・同じ中心でも、範囲の術者2人だけを順番に区別する")
	battle.step()
	if introduced:
		_check(battle.call(PULSE_METHOD).is_empty(), "次の刻みに前の発動を持ち越さない")
	battle.step()
	battle.step()
	_check(battle.get_area_bursts().is_empty() and battle.get_area_impacts() == scene_row,
		"最後の繰り返しは待機状態が消えても確定する")
	if introduced:
		_check(battle.call(PULSE_METHOD) == PackedFloat32Array([0, CENTER.x, CENTER.y, RADIUS]),
			"最後の実発動も術者と中心を保持する")
		_check_cancelled(false)
		_check_cancelled(true)


func _check_cancelled(switch_map: bool) -> void:
	var battle := _native_fixture()
	battle.step()
	if switch_map:
		var heights := PackedInt32Array()
		var walk := PackedByteArray()
		var costs := PackedInt32Array()
		heights.resize(SIZE.x * SIZE.y)
		walk.resize(heights.size())
		walk.fill(1)
		costs.resize(heights.size())
		costs.fill(10)
		battle.switch_map(SIZE.x, SIZE.y, heights, walk, costs, heights, battle.get_positions())
	else:
		for caster in [FIRST, SECOND]:
			battle.add_hazard({"shape": "circle", "center": caster, "radius": 0.2, "t0": 2, "t1": 3, "dps": 10000.0})
	var clean := true
	for tick in range(2, 7):
		battle.step()
		clean = clean and battle.call(PULSE_METHOD).is_empty()
	_check(clean and battle.get_area_bursts().is_empty(),
		"地図切替で中断した範囲技は通知しない" if switch_map else "術者が倒れたら発動を通知しない")


func _check(ok: bool, title: String) -> bool:
	print(("OK " if ok else "NG ") + title)
	if ok:
		passed += 1
	else:
		failed += 1
	return ok


func _finish() -> void:
	print("area_burst_particle_presets: 成功 ", passed, "、失敗 ", failed)
	quit(int(failed > 0))
