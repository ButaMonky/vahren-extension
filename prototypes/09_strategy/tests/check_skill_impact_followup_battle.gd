# 追尾弾の命中・発動・戦闘保存を実際の刻みで照合する。
extends SceneTree

const ORIGIN := Vector2(3.5, 5.5)
const TARGET := Vector2(7.5, 5.5)
const DELAY_TICKS := 12
var passed := 0
var failed := 0


func _initialize() -> void:
	if not ClassDB.class_has_method("BattleNative", "set_unit_type_impact_field_effect"):
		_check(false, "着弾後の設置技に対応する戦闘ライブラリ")
	else:
		_resume_pending()
		_zero_delay()
		_moving_target()
		_no_followup("射程外")
		_no_followup("飛距離切れ")
		_no_followup("標的消失")
		_no_followup("戦闘終了")
		_no_followup("戦場切替")
		_no_followup("省略")
	print("着弾後の戦闘処理　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _floor() -> Array:
	var h := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	h.resize(144)
	walk.resize(144)
	cost.resize(144)
	walk.fill(1)
	cost.fill(10)
	return [h, walk, cost]


func _fixture(trial := "", delay := 0.4, limit := 120) -> Object:
	var battle: Object = ClassDB.instantiate("BattleNative")
	var ground := _floor()
	battle.set_map(12, 12, ground[0], ground[1], ground[2], ground[0])
	battle.set_rules({"tick_rate": 30, "damage_random": 0.0, "time_limit_sec": float(limit) / 30.0})
	var source := {"hp": 100, "atk": 20, "range": 1.0 if trial == "射程外" else 8.0, "radius": 0.35,
		"speed": 0.0, "ranged": true, "cooldown": 2.0,
		"homing_shot": {"speed": 30.0, "distance": 1.0 if trial == "飛距離切れ" else 8.0}}
	if trial != "省略":
		source.impact_field = {"radius": 1.25, "duration": 0.4, "interval": 0.2, "atk_factor": 0.5}
		source.impact_field_delay = delay
	battle.add_unit_type(source)
	battle.add_unit_type({"hp": 100, "atk": 0, "range": 0.0, "radius": 0.35,
		"speed": 0.0, "ranged": true})
	var parent: int = battle.add_effect_def({"duration_sec": 3.0})
	var child: int = battle.add_effect_def({"duration_sec": 3.0})
	battle.set_unit_type_on_hit_effect(0, parent)
	if trial != "省略":
		battle.set_unit_type_impact_field_effect(0, child)
	battle.begin(83)
	battle.add_squad(0, 0, ORIGIN, Vector2.RIGHT)
	battle.add_squad(1, 1, TARGET, Vector2.LEFT)
	battle.add_squad(1, 1, TARGET + Vector2(0.0, 1.0), Vector2.LEFT)
	battle.add_squad(0, 1, TARGET + Vector2(0.0, -1.0), Vector2.RIGHT)
	battle.add_squad(1, 1, TARGET + Vector2(0.0, 3.0), Vector2.LEFT)
	battle.finish_setup()
	battle.set_auto_team(0, false)
	battle.set_auto_team(1, false)
	return battle


func _wait_for_shot(battle: Object) -> int:
	for step in 75:
		battle.step()
		if not battle.get_homing_shots().is_empty():
			return battle.get_tick()
	return -1


func _wait_for_landing(battle: Object) -> int:
	for step in 75:
		battle.step()
		if float(battle.get_hp()[1]) < 100.0:
			return battle.get_tick()
	return -1


func _resume_pending() -> void:
	var battle := _fixture()
	var fired := _wait_for_shot(battle)
	_check(fired > 0 and battle.get_ground_fields().is_empty(), "発射しただけでは設置されない")
	battle.add_hazard({"shape": "circle", "center": ORIGIN, "radius": 0.4,
		"t0": fired + 1, "t1": fired + 2, "dps": 6000.0})
	# 味方の部隊を一つ残したまま術者だけを倒す。
	var landed := _wait_for_landing(battle)
	_check(landed == fired + 4 and battle.get_hp()[0] <= 0.0,
		"術者が倒れても発射済みの弾が相手に当たる")
	_check(battle.get_area_impacts().is_empty() and battle.get_ground_fields().is_empty(),
		"命中の刻みでは遅延した円を出さない")
	_check(_effect_ids(battle, 1) == [0] and _effect_ids(battle, 2).is_empty(),
		"直撃の効果が周囲や次の効果と混ざらない")
	var snapshot: PackedByteArray = battle.capture_checkpoint()
	var restored: Object = ClassDB.instantiate("BattleNative")
	var loaded: bool = not snapshot.is_empty() and snapshot.decode_u32(4) == 2 and restored.restore_checkpoint(snapshot)
	_check(loaded and restored.get_ground_fields().is_empty() and restored.checksum() == battle.checksum(),
		"着弾直後の予約を新しい戦闘に読み戻せる")
	if not loaded:
		return
	var pulse_ticks := PackedInt32Array()
	var same := true
	var visible_once := false
	for offset in range(1, 31):
		battle.step()
		restored.step()
		var live: PackedFloat32Array = restored.get_ground_fields()
		same = same and live == battle.get_ground_fields() and restored.checksum() == battle.checksum() \
			and restored.get_events() == battle.get_events()
		if offset == DELAY_TICKS:
			visible_once = live.size() == 7 and Vector2(live[1], live[2]).distance_to(TARGET) < 0.01
		if not restored.get_area_impacts().is_empty():
			pulse_ticks.append(restored.get_tick())
	_check(same and visible_once and pulse_ticks == PackedInt32Array([landed + 12, landed + 18]),
		"再開後も同じ着弾位置・同じ刻みで1件だけが2回当たり、再発動しない")
	var hp: PackedFloat32Array = restored.get_hp()
	_check(hp[1] == 60 and hp[2] == 80 and hp[3] == 100 and hp[4] == 100,
		"親と子の威力を区別し、円内の敵だけに当たる")
	_check(_effect_ids(restored, 1) == [0, 1] and _effect_ids(restored, 2) == [1]
		and _effect_ids(restored, 3).is_empty(), "再開後も設置技で選んだ効果だけが周囲の敵にかかる")
	_check(restored.get_ground_fields().is_empty(), "設定した時間が終わると円は消える")


func _zero_delay() -> void:
	var battle := _fixture("", 0.0)
	var landed := _wait_for_landing(battle)
	_check(landed > 0 and battle.get_area_impacts().size() == 4 and battle.get_ground_fields().size() == 7,
		"遅れ0秒では命中の刻みに発動する")


func _moving_target() -> void:
	var battle := _fixture()
	var fired := _wait_for_shot(battle)
	battle.add_hazard({"shape": "circle", "center": TARGET, "radius": 0.4,
		"t0": fired + 1, "t1": fired + 2, "push": Vector2(0, -60)})
	var landed := _wait_for_landing(battle)
	var point: Vector2 = battle.get_positions()[1]
	for offset in DELAY_TICKS:
		battle.step()
	var field: PackedFloat32Array = battle.get_ground_fields()
	_check(landed > fired and point.distance_to(TARGET) > 1.0 and field.size() == 7
		and Vector2(field[1], field[2]).distance_to(point) < 0.01,
		"動いた相手に当たり、最初に狙った位置でなく着弾した位置に残る")


func _no_followup(trial: String) -> void:
	var end_tick := 120
	if trial == "戦闘終了":
		var before_end := _fixture()
		end_tick = _wait_for_landing(before_end) + 3
	var battle := _fixture(trial, 0.4, end_tick)
	var fired := _wait_for_shot(battle)
	if trial == "射程外":
		_check(fired < 0, "発射できる射程を超えた相手には追尾弾を出さない")
	else:
		_check(fired > 0, trial + "の比較で追尾弾を発射する")
	if trial == "標的消失":
		battle.add_hazard({"shape": "circle", "center": TARGET, "radius": 0.4,
			"t0": fired + 1, "t1": fired + 2, "dps": 6000.0})
	if trial == "戦場切替":
		var landed := _wait_for_landing(battle)
		var ground := _floor()
		battle.switch_map(12, 12, ground[0], ground[1], ground[2], ground[0], battle.get_positions())
		_check(landed > 0 and battle.get_ground_fields().is_empty(), "予約を残したまま戦場を移る")
	var empty := true
	for step in 40:
		battle.step()
		empty = empty and battle.get_ground_fields().is_empty() and battle.get_area_impacts().is_empty()
	_check(empty, trial + "では設置技を発動しない")
	if trial == "省略":
		var snapshot: PackedByteArray = battle.capture_checkpoint()
		var restored: Object = ClassDB.instantiate("BattleNative")
		_check(snapshot.decode_u32(4) == 1 and restored.restore_checkpoint(snapshot)
			and battle.checksum() == restored.checksum(), "新しい効果がない戦闘の保存は従来の版のまま")


func _effect_ids(battle: Object, unit: int) -> Array[int]:
	var effects: PackedInt32Array = battle.get_unit_effects(unit)
	var ids: Array[int] = []
	for row in range(0, effects.size(), 3):
		ids.append(effects[row])
	return ids


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		push_error(label)
		failed += 1
