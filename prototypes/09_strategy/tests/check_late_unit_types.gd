# 戦闘の途中で型を足す（BATTLE-SUMMON-SKILLS §8・§12 S1、段階 S1）を、画面なしで確かめる。
#   form_type（同じ鍵は同じ番号・作れないときは -1・129件目は -1 と警告1回）・足した型への transform_unit・
#   足した型の命中時の Lua と合図・途中保存の late_types（保存→読み込みで同じ番号・同じ結果、無い戦闘は欄が無い）・
#   足す前の保存へ戻す・巻き戻しの前後の姿・モーションの絵を読み足す。
# 使い方：godot --headless --path . --script res://tests/check_late_unit_types.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const RigView := preload("res://scripts/rig_battle_view.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const HIT_NOTE := "exp_earned_by(0, \"L|hit\")\n"
const HOOK_NOTE := "exp_earned_by(0, \"L|hook|\" .. hook_unit())\n"


class RecordingSim extends "res://scripts/battle_sim.gd":
	var notes: Array = []
	var added: Array = []

	func _init() -> void:
		types_added.connect(func(first: int, count: int) -> void: added.append([first, count]))

	func _hit_lua_read(what: Variant, unit_value: Variant, extra: Variant) -> Variant:
		if String(what) == "exp_earned" and extra is String and String(extra).begins_with("L|"):
			notes.append([native_tick, String(extra)])
			return 0.0
		return super(what, unit_value, extra)

	func count(prefix: String) -> int:
		return notes.filter(func(note: Array) -> bool: return String(note[1]).begins_with(prefix)).size()


var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "capture_checkpoint") and ClassDB.class_exists("LuaAPI"),
			"戦闘コアに途中保存と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_check_form()
		_check_lua()
		_check_limit()
		_check_checkpoint()
		_check_earlier_save()
		_check_rewind()
	print("戦闘の途中で足す型　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", message)
	return ok


func _shot(name: String, lua := "") -> Dictionary:
	var skill := {"name": name, "kind": "homing_shot", "reach": 7, "speed": 14, "distance": 12}
	if not lua.is_empty():
		skill["on_hit_lua"] = lua
	return skill


func _skills(extra := 0) -> Dictionary:
	var skills := {"lt_shot": _shot("足す弾", HIT_NOTE),
		"lt_guard": {"name": "足す合図", "kind": "passive", "hooks": [{"on": "攻撃を受けた", "lua": HOOK_NOTE}]},
		"lt_plain": _shot("ただの弾")}
	for i in extra:
		skills["lt_many_%d" % i] = _shot("弾%d" % i)
	return skills


func _units() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["lt_dummy"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "speed": 0.0}, true)
	units["lt_archer"] = data.units.archer.merged({"name": "足す弓", "hp": 1000, "speed": 0.0, "atk": 30,
		"homing_shot": {"speed": 3.0, "distance": 8.0}}, true)
	units["lt_weak"] = data.units.soldier.merged({"name": "弱い見張り", "hp": 5, "atk": 0, "speed": 0.0}, true)
	return units


# 弓（0）が的（1）を撃つ戦場。2・3 は勝敗が決まらないための遠くの見張り、4 は巻き戻しの使い手。
func _battle(extra_skills := 0) -> RecordingSim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var rows := [["lt_archer", 0, 5.5, 5.5], ["lt_dummy", 1, 8.5, 5.5], ["lt_dummy", 0, 2.5, 20.5],
		["lt_dummy", 1, 24.5, 20.5], ["lt_weak", 0, 14.5, 12.5]]
	var squads: Array = []
	var owners: Array = []
	for i in rows.size():
		var row: Array = rows[i]
		squads.append({"team": row[1], "leader": row[0], "x": row[2], "y": row[3], "facing": [1, 0], "hold": true, "troops": []})
		owners.append("lt_person_%d" % i)
	var stage := {"_owners": owners, "_attack_team": 0, "squads": squads, "_growth_on": true,
		"_growth_rules": Growth.rules_with(NO_LEVEL), "_battle_transform_skills": _skills(extra_skills)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := RecordingSim.new()
	sim.setup(map, stage, _units(), rules, 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


# 戦闘側の変身と同じ順（C++ → 受け取り直し）。S5 で戦闘の関数になる。
func _transform(sim: Sim, unit: int, kind: int) -> bool:
	if kind < 0 or not sim.native.transform_unit(unit, kind):
		return false
	sim._sync_unit_info(unit, sim.n)
	sim._pull()
	return true


func _steps(sim: Sim, count: int) -> void:
	for i in count:
		sim.step()


# 1. 同じ鍵は同じ番号、作れない組は -1、兵種のままなら足さない。
func _check_form() -> void:
	var sim := _battle()
	var archer := _leader(sim, 0)
	var start := sim.types.size()
	var shot := sim.form_type("lt_archer", "lt_shot", "")
	_check(shot == start and sim.types.size() == start + 1 and sim.type_ids[shot] == "lt_archer",
		"兵種＋技の組を足すと末尾の番号（%d → %d）" % [start, shot])
	_check(sim.added == [[start, 1]] and sim.late_type_numbers() == [shot] and sim._late_types == [["lt_archer", "lt_shot", "", shot]],
		"足したことを1回知らせ、[兵種, 技, 人材, 番号] を記録する（%s %s）" % [sim.added, sim._late_types])
	_check(sim.form_type("lt_archer", "lt_shot", "") == shot and sim.types.size() == start + 1 and sim.added.size() == 1,
		"同じ鍵は同じ番号で、足し直さない")
	_check(sim.form_type("lt_archer", "", "") == sim.utype[archer] and sim.types.size() == start + 1,
		"技なし・補正なしは兵種のままの型（足さない）")
	_check(sim.form_type("lt_archer", "lt_shot", "lt_person_0") == shot, "本人の補正の無い人材は人材ごとに分けない")
	_check(sim.form_type("無い兵種", "", "") == -1 and sim.form_type("lt_archer", "無い技", "") == -1
		and sim.types.size() == start + 1, "知らない兵種・技は -1 で足さない")
	_check(sim.motion_rigs.size() == 0 or not sim.motion_rigs.has(shot), "絵の無い兵種の型にはモーションを付けない")
	_check(_transform(sim, archer, shot) and sim.utype[archer] == shot and sim.types[sim.utype[archer]].has("homing_shot"),
		"足した型へ transform_unit できる")


# 1. 足した型の命中時の Lua・合図が動く。
func _check_lua() -> void:
	var sim := _battle()
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	_steps(sim, 120)
	_check(sim.count("L|") == 0, "足す前は Lua の記録が無い")
	var shot := sim.form_type("lt_archer", "lt_shot", "")
	var guard := sim.form_type("lt_dummy", "lt_guard", "")
	_check(shot >= 0 and guard == shot + 1, "命中時の Lua の型と合図の型を足す（%d, %d）" % [shot, guard])
	_check(_transform(sim, archer, shot) and _transform(sim, dummy, guard), "弓と的を足した型へ変える")
	var limit := 0
	while (sim.count("L|hit") == 0 or sim.count("L|hook") == 0) and limit < 400:
		sim.step()
		limit += 1
	_check(sim.count("L|hit") >= 1, "足した型の命中時の Lua が動く（%s）" % [sim.notes])
	_check(sim.count("L|hook|%d" % dummy) >= 1, "足した型の合図「攻撃を受けた」が動く（%s）" % [sim.notes])


# 1. 1戦闘 128 件まで。129件目は -1 と警告1回。
func _check_limit() -> void:
	var sim := _battle(Sim.LATE_TYPE_LIMIT + 2)
	var start := sim.types.size()
	var made: Array[int] = []
	for i in Sim.LATE_TYPE_LIMIT:
		made.append(sim.form_type("lt_dummy", "lt_many_%d" % i, ""))
	_check(made.min() >= start and sim.types.size() == start + Sim.LATE_TYPE_LIMIT and not sim._late_warned,
		"128 件まで足せる")
	var over := sim.form_type("lt_dummy", "lt_many_%d" % Sim.LATE_TYPE_LIMIT, "")
	_check(over == -1 and sim._late_warned and sim.types.size() == start + Sim.LATE_TYPE_LIMIT, "129 件目は -1 で警告する")
	sim._late_warned = false
	sim.form_type("lt_dummy", "lt_many_%d" % (Sim.LATE_TYPE_LIMIT + 1), "")
	_check(sim._late_warned, "（警告の印が立つのは超えたときだけ）")
	_check(sim.form_type("lt_dummy", "lt_many_0", "") == made[0], "上限の後も足した鍵は同じ番号を返す")


func _payload(bytes: PackedByteArray) -> Dictionary:
	var state: Variant = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	return state if state is Dictionary else {}


func _resign(sim: Sim, payload: Dictionary) -> PackedByteArray:
	var bytes := var_to_bytes(payload)
	bytes.append_array(sim._checkpoint_hash(bytes))
	return bytes


# 2. 途中保存：同じ型の番号・同じ結果で続く。足していない戦闘は欄が無い。
func _check_checkpoint() -> void:
	var plain := _battle()
	plain.prepare_checkpoint()
	_steps(plain, 10)
	var plain_bytes := plain.capture_checkpoint()
	_check(not plain_bytes.is_empty() and not _payload(plain_bytes).has("late_types"), "足していない戦闘の保存には late_types が無い")
	var sim := _battle()
	_check(sim.prepare_checkpoint(), "途中保存を準備する " + sim.checkpoint_problem)
	_steps(sim, 20)
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	var shot := sim.form_type("lt_archer", "lt_shot", "")
	var guard := sim.form_type("lt_dummy", "lt_guard", "")
	_transform(sim, archer, shot)
	_transform(sim, dummy, guard)
	_steps(sim, 15)
	var bytes := sim.capture_checkpoint()
	var payload := _payload(bytes)
	_check(payload.get("late_types") == [["lt_archer", "lt_shot", "", shot], ["lt_dummy", "lt_guard", "", guard]]
		and int(payload.get("version", 0)) == int(_payload(plain_bytes).get("version", -1)),
		"保存に late_types が入り、版は上げない（%s）" % [payload.get("late_types")])
	var loaded := _battle()
	_check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes), "新しい戦闘へ読み込む " + loaded.checkpoint_problem)
	_check(loaded.types.size() == sim.types.size() and loaded.type_ids == sim.type_ids and loaded._late_types == sim._late_types
		and loaded.utype[archer] == shot and loaded.utype[dummy] == guard, "読み込むと同じ番号で型が足し直される")
	_check(loaded.added == [[shot, 1], [guard, 1]], "読み込みで足した型も知らせる（%s）" % [loaded.added])
	var before_hits := sim.count("L|")
	_steps(sim, 90)
	_steps(loaded, 90)
	_check(loaded.native.get_hp() == sim.native.get_hp() and loaded.native.get_positions() == sim.native.get_positions(),
		"読み込んだ戦闘は同じ結果で続く")
	_check(loaded.count("L|") == sim.count("L|") - before_hits and loaded.count("L|") > 0,
		"読み込んだ戦闘でも足した型の Lua が同じ回数動く（%d と %d）" % [loaded.count("L|"), sim.count("L|") - before_hits])
	# 壊れた記録・食い違う記録は読まない。
	var broken := payload.duplicate(true)
	broken.late_types = [["lt_archer", "lt_shot", "", 9999]]
	var bad := _battle()
	_check(bad.prepare_checkpoint() and not bad.restore_checkpoint(_resign(bad, broken)) and bad.types.size() == plain.types.size(),
		"番号の飛んだ記録は読まない（%s）" % bad.checkpoint_problem)
	var shaped := payload.duplicate(true)
	shaped.late_types = [["lt_archer", "lt_shot"]]
	var bad2 := _battle()
	_check(bad2.prepare_checkpoint() and not bad2.restore_checkpoint(_resign(bad2, shaped)), "形の違う記録は読まない")
	var other := _battle()
	other.prepare_checkpoint()
	other.form_type("lt_dummy", "lt_plain", "")
	_check(not other.restore_checkpoint(bytes) and other.checkpoint_problem.contains("足した兵種"),
		"今の戦闘で別の型を先に足していたら読まない（%s）" % other.checkpoint_problem)
	var unknown := payload.duplicate(true)
	unknown.late_types = [["lt_archer", "無い技", "", shot]]
	var bad3 := _battle()
	_check(bad3.prepare_checkpoint() and not bad3.restore_checkpoint(_resign(bad3, unknown)), "知らない技の記録は読まない")


# 2. 足す前に取った保存へ、足した後の戦闘から戻す（型は残り、ユニットは元の型）。
func _check_earlier_save() -> void:
	var sim := _battle()
	sim.prepare_checkpoint()
	var archer := _leader(sim, 0)
	var base := sim.utype[archer]
	_steps(sim, 5)
	var early := sim.capture_checkpoint()
	var shot := sim.form_type("lt_archer", "lt_shot", "")
	_transform(sim, archer, shot)
	_steps(sim, 10)
	var late := sim.capture_checkpoint()
	_check(sim.restore_checkpoint(early) and sim.utype[archer] == base and sim.types.size() == shot + 1 and sim._late_types.size() == 1,
		"足す前の保存へ戻せる（型は残る）" + sim.checkpoint_problem)
	_check(_transform(sim, archer, shot), "戻した後も足した型へ変えられる")
	_check(sim.restore_checkpoint(late) and sim.utype[archer] == shot, "足した後の保存へも戻せる " + sim.checkpoint_problem)


# 3. 巻き戻しの前後で、足した型を使うユニットの姿が正しい。モーションの絵を読み足す。
func _check_rewind() -> void:
	var sim := _battle()
	var weak := _leader(sim, 4)
	var watcher := _leader(sim, 2)
	var base := sim.utype[watcher]
	var rig := RigView.new()
	_check(rig.append_atlas_images(sim, []).is_empty(), "モーションのある兵種が出ていない戦闘は、モーションの絵を読まない")
	sim._start_rewind()
	_steps(sim, 5)
	_check(sim.request_rewind_save(weak), "巻き戻しの保存を頼む")
	sim.step()
	var spear := sim.form_type("workshop_spearman", "lt_plain", "")
	_check(spear >= 0 and sim.motion_rigs.has(spear) and sim.motion_rigs[spear].path == sim.motion_rigs.get(
		sim._late_source.type_index.workshop_spearman, {}).get("path", "?"), "モーションのある兵種の型を足すと同じモーションを持つ")
	_check(not rig.append_atlas_images(sim, []).is_empty(), "足した型のモーションの絵を読み足す")
	_check(_transform(sim, watcher, spear) and sim.utype[watcher] == spear and sim.motion_rigs.has(sim.utype[watcher]),
		"見張りを足した型（モーションあり）へ変える")
	sim.native.adjust_unit_hp(weak, -1e7)
	var guard := 0
	while sim._rewound_ticks == 0 and guard < 30:
		sim.step()
		guard += 1
	_check(sim._rewound_ticks > 0 and sim.alive[weak] == 1, "使い手が倒れて保存の時へ戻る")
	_check(sim.utype[watcher] == base and not sim.motion_rigs.has(sim.utype[watcher])
		and sim.types[sim.utype[watcher]].chip == sim.types[base].chip, "戻った後の見張りは足す前の姿（兵種の絵、モーション無し）")
	_check(sim.types.size() == spear + 1 and sim.motion_rigs.has(spear), "型は戻さない（足した型と絵は残る）")
	_check(_transform(sim, watcher, spear) and sim.utype[watcher] == spear, "戻った後も足した型へ変えられる")
	_steps(sim, 30)
	_check(sim.winner == -1 and sim.alive[watcher] == 1, "そのまま戦闘が続く")
