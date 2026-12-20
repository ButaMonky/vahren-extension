# #1894 原作式の技が当たったときの状態異常（add・add2・add_all・add_per）と、その効き目。
#   add があれば add だけ、無ければ add2 の全部（add_all on）か1つ。差が 10 を超えたら掛かる。耐性 10 は掛からない。
#   吸血は撃ち手の体力を max(10, ダメージ) 戻す。行動の回ごとの戻り、幻覚（技が出ない）、恐怖（狙わない）、
#   混乱（弾が味方に当たる）、途中保存。自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_issue_1894_classic_status.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const POISON := 0
const PARALYSIS := 1
const CONFUSION := 3
const ILLUSION := 4
const FEAR := 6
const COUNT := 7
const PICK_MARK := "vt_status_single_pick"

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	_values()
	_afflict()
	_singleton_add2()
	_suck()
	_recover()
	_effects()
	_checkpoint()
	_stage_vt()
	_poison()
	print("check_issue_1894_classic_status: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func shot(extra := {}) -> Dictionary:
	var part := {"func": "missile", "str": {"type": "attack", "pct": 1}, "check": 600, "speed": 8, "w": 8, "h": 8, "range": 600}
	part.merge(extra, true)
	return {"name": "s", "kind": "classic", "entry": "p", "parts": {"p": part}}


func _part(skill: Dictionary) -> Dictionary:
	var r := Classic.resolve(skill, "x", {"x": skill})
	return Classic.native_part(r.parts[0], {}) if r.has("parts") else {}


func _values() -> void:
	var p := _part(shot({"add": "para"}))
	_check(p.get("add_kind") == PackedInt32Array([PARALYSIS]) and p.get("add_pick") == 0 and p.get("add_per") == 100,
		"add は1つを必ず候補にする（%s）" % p)
	p = _part(shot({"add2": "poi,conf", "add_per": 30}))
	_check(p.get("add_kind") == PackedInt32Array([POISON, CONFUSION]) and p.get("add_pick") == 1 and p.get("add_per") == 30,
		"add2 は乱数で1つ（%s）" % p)
	p = _part(shot({"add2": "poi,conf", "add_all": "on"}))
	_check(p.get("add_pick") == 0, "add_all on なら add2 の全部")
	p = _part(shot({"add": "para", "add2": "poi"}))
	_check(p.get("add_kind") == PackedInt32Array([PARALYSIS]), "add があれば add2 は使わない")
	_check(_part(shot({"add": "para", "add_per": 0})).get("add_per") == 100, "add_per 0 は 100")
	_check(not _part(shot({"add": "hp"})).has("add_kind"), "状態でない名前（強化）は渡さない")


# 並び：0＝撃ち手、1＝味方、2＝的。
func _make(skill: Dictionary, foe_extra := {}, caster_extra := {}, vt_extra := {}, stage_vt := {}) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["st_caster"] = data.units.soldier.merged({"name": "撃ち手", "hp": 1000, "atk": 30, "speed": 50.0, "move": 0.0,
		"dext": 30}, true)
	units["st_caster"].merge(caster_extra, true)
	units["st_ally"] = data.units.soldier.merged({"name": "味方", "hp": 100000, "atk": 0, "speed": 0.0}, true)
	units["st_foe"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0, "dext": 0,
		"consti": {"poison": 0, "paralysis": 0, "confusion": 0, "illusion": 0, "fear": 0, "drain_hp": 0}}, true)
	units["st_foe"].merge(foe_extra, true)
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "st_caster", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
			"leader_skill": skill, "leader_classic": Classic.resolve(skill, "st_s", {"st_s": skill})},
		{"team": 0, "leader": "st_ally", "x": 6, "y": 15, "facing": [1, 0], "hold": true, "troops": []},
		{"team": 1, "leader": "st_foe", "x": 14, "y": 12, "facing": [-1, 0], "hold": true, "troops": []},
	]
	var stage := {"_owners": ["st_a", "st_b"], "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL),
		"combat": "vt", "vt": stage_vt}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	rules["combat"] = "vt"
	var vt := {"damage_min": 1.0, "damage_max": 1.0, "damage_min2": 1.0, "damage_max2": 1.0, "status_guard_min": 0.5,
		"status_guard_max": 0.5, "status_recover": 0.0}
	vt.merge(vt_extra, true)
	rules["vt"] = vt
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 17, [], EffectData.effects_v2(data.effects), data.move_types)
	for team in 2:
		sim.set_auto(team, false)
	return sim


func _run(sim: Sim, ticks: int) -> void:
	for i in ticks:
		sim.step()


func _status(sim: Sim, unit: int, kind: int) -> float:
	return sim.native.get_vt_status()[unit * COUNT + kind]


func _afflict() -> void:
	var none := _make(shot())
	_run(none, 60)
	_check(_status(none, 2, PARALYSIS) > 0.0, "add の無い技では掛からない")
	var para := _make(shot({"add": "para"}))
	_run(para, 60)
	_check(_status(para, 2, PARALYSIS) < 0.0, "add para が当たると麻痺の値が負になる（%.1f）" % _status(para, 2, PARALYSIS))
	var guard := _make(shot({"add": "para"}), {"consti": {"paralysis": 10}})
	_run(guard, 60)
	_check(_status(guard, 2, PARALYSIS) > 0.0, "耐性 10 は掛からない")
	# 攻め側の dext が小さく、差が 10 以下なら掛からない（量 = 1 × 10 − 0 = 10）。
	var weak := _make(shot({"add": "para"}), {}, {"dext": 1})
	_run(weak, 60)
	_check(_status(weak, 2, PARALYSIS) > 0.0, "差が 10 以下なら掛からない")
	var both := _make(shot({"add2": "poi,conf", "add_all": "on"}))
	_run(both, 60)
	_check(_status(both, 2, POISON) < 0.0 and _status(both, 2, CONFUSION) < 0.0, "add_all on なら add2 の全部が掛かる")


func _suck() -> void:
	var sim := _make(shot({"add": "suck"}))
	sim.native.adjust_unit_hp(0, -500.0)
	var before: float = sim.native.get_hp()[0]
	_run(sim, 60)
	_check(sim.native.get_hp()[0] > before, "吸血で撃ち手の体力が戻る（%.1f → %.1f）" % [before, sim.native.get_hp()[0]])
	var none := _make(shot({"add": "suck"}), {}, {"heal_max": -1})
	none.native.adjust_unit_hp(0, -500.0)
	_run(none, 60)
	_check(is_equal_approx(none.native.get_hp()[0], 500.0), "heal_max が負なら戻らない（%.1f）" % none.native.get_hp()[0])


func _recover() -> void:
	# 1発だけ当て、行動の回ごとに 50 戻す。
	# 必殺技の1回（special 1、体力が半分を切ってから）で1発だけ当てる。
	var sim := _make(shot({"add": "fear", "special": 1}), {"speed": 50.0}, {}, {"status_recover_action": 50.0})
	sim.native.adjust_unit_hp(0, -600.0)
	var low := 1000.0
	for i in 600:
		sim.step()
		low = minf(low, _status(sim, 2, FEAR))
	_check(low < 0.0 and _status(sim, 2, FEAR) > low, "行動の回ごとに状態の値が戻る（%.1f → %.1f）" % [low, _status(sim, 2, FEAR)])


func _effects() -> void:
	# 撃ち手自身にも当たる大きな弾（attack_us 4）で、撃ち手に状態を掛ける。耐性 0 なら掛かる、10 なら掛からない。
	for kind: String in ["fear", "ill"]:
		var id := {"fear": "fear", "ill": "illusion"}[kind] as String
		var on := _make(_self_shot(kind), {}, {"consti": {id: 0}}, {"illusion_miss": 100})
		var off := _make(_self_shot(kind), {}, {"consti": {id: 10}}, {"illusion_miss": 100})
		var start: float = on.native.get_hp()[2]
		_run(on, 300)
		_run(off, 300)
		var lost_on: float = start - on.native.get_hp()[2]
		var lost_off: float = start - off.native.get_hp()[2]
		_check(lost_on > 0.0 and lost_on < lost_off,
			"%s が掛かった撃ち手は、そのあと技を使わない（的の減り %.1f < %.1f）" % [kind, lost_on, lost_off])
	# 混乱（100%）：掛かった撃ち手の弾は、狙う側が入れかわって味方に当たる。
	var conf := _make(_self_shot("conf"), {}, {"consti": {"confusion": 0}}, {"confusion_miss": 100})
	var calm := _make(_self_shot("conf"), {}, {"consti": {"confusion": 0}}, {"confusion_miss": 0})
	var ally: float = conf.native.get_hp()[1]
	_run(conf, 300)
	_run(calm, 300)
	_check(conf.native.get_hp()[1] < ally, "混乱した撃ち手の弾が味方に当たる")
	_check(is_equal_approx(calm.native.get_hp()[1], ally), "confusion_miss 0 なら味方に当たらない")


static func _self_shot(add: String) -> Dictionary:
	return shot({"add": add, "attack_us": 4, "speed": 0, "w": 2000, "h": 2000, "time": 3, "bom": true, "check": 9999})


func _checkpoint() -> void:
	var skill := shot({"add": "suck"})
	var a := _make(skill)
	a.prepare_checkpoint()
	a.native.adjust_unit_hp(0, -500.0)
	_run(a, 40)
	var saved := a.capture_checkpoint()
	var b := _make(skill)
	b.prepare_checkpoint()
	_check(not saved.is_empty() and b.restore_checkpoint(saved), "途中保存から読み戻せる（%s）" % b.checkpoint_problem)
	_run(a, 60)
	_run(b, 60)
	_check(a.native.get_hp() == b.native.get_hp(), "読み戻した後も同じに吸血する")


# 舞台の "vt" は rules.vt をその戦闘だけ上書きする。
func _stage_vt() -> void:
	var sim := _make(shot(), {}, {}, {}, {"confusion_miss": 7})
	_check(sim.rules.vt.get("confusion_miss") == 7 and sim.rules.vt.get("damage_min") == 1.0, "舞台の vt で rules.vt を上書きする（%s）" % sim.rules.vt)


# 毒（poison_per）：毒の間、行動の回ごとに最大体力の poison_per% が減る。poison_per 0 なら減らない（Ex の毒の効果は外す）。
func _poison() -> void:
	var skill := shot({"add": "poi", "special": 1, "str": {"type": "attack", "pct": 0}})
	var on := _make(skill, {"speed": 50.0}, {}, {"poison_per": 10, "status_effects": {"poison": ""}})
	var off := _make(skill, {"speed": 50.0}, {}, {"status_effects": {"poison": ""}})
	for sim: Sim in [on, off]:
		sim.native.adjust_unit_hp(0, -600.0)
		_run(sim, 300)
	_check(_status(on, 2, POISON) < 0.0, "毒が掛かる")
	_check(on.native.get_hp()[2] < 100000.0 - 9999.0, "毒の間は行動の回ごとに最大体力の 10%% が減る（%.0f）" % on.native.get_hp()[2])
	_check(is_equal_approx(off.native.get_hp()[2], 100000.0), "poison_per 0 なら減らない（%.0f）" % off.native.get_hp()[2])


func _singleton_add2() -> void:
	var eligible := {"add2":"para","add_per":35.0}
	var marked := _mark(eligible)
	var stock_native := _native(eligible)
	_check(stock_native.get("add_pick") == 0 and stock_native.get("add_per") == 35
		and stock_native.get("add_kind") == PackedInt32Array([PARALYSIS])
		and not stock_native.has(PICK_MARK), "unmarked single uses legacy0")
	var fixed := _native(marked)
	_check(is_same(fixed.get(PICK_MARK), true) and fixed.get("add_pick") == 0 and fixed.get("add_per") == 35
		and fixed.get("add_kind") == stock_native.get("add_kind"), "true preserves wire0 and forwards separate marker")
	_map_unchanged(eligible, "false", false)
	_map_unchanged(eligible, "string true", "true")
	_map_unchanged(eligible, "integer 1", 1)
	_map_unchanged({"add":"para", "add2":"poi"}, "explicit direct add wins")
	_map_unchanged({"add2":"para", "add_all":"on"}, "add_all one")
	_map_unchanged({"add2":"para,poi"}, "multiple known")
	_map_unchanged({"add2":"para,unrecognized_rank90_status"}, "unknown plus known not new single")
	_map_unchanged({"add2":"@,para"}, "empty slot plus known not new single")
	_map_unchanged({"add2":"para,"}, "trailing raw empty slot cannot opt in")
	_map_unchanged({"add2":",para"}, "leading raw empty slot cannot opt in")
	_map_unchanged({"add2":"para,  "}, "whitespace-only raw slot cannot opt in")
	_map_unchanged({"add2":["para", ""]}, "empty array slot cannot opt in")
	_check(is_same(_native(_mark({"add2":[" para "]})).get(PICK_MARK), true),
		"valid singleton array still opts in after trimming")
	_map_unchanged({"add2":"unrecognized_rank90_status"}, "unknown only")
	_map_unchanged({"add2":"para", "func":"heal"}, "heal")
	_map_unchanged({"add2":"para", "func":"status"}, "stat modifiers")
	_map_unchanged({"add2":"para", "func":"summon"}, "summon")
	_map_unchanged({"add2":"para", "func":"charge"}, "charge not yet proven")

	var full := {"add2":"para","add_per":100.0}
	var duplicate := {"add2":"para,para","add_per":100.0}
	var direct := {"add":"para","add_per":100.0}
	var all := {"add2":"para","add_per":100.0,"add_all":"on"}
	var before := _trace(full)
	var extra_draw := _trace(duplicate)
	var after := _trace(_mark(full))
	_check(before.hits > 1 and before.status_min < 0.0 and extra_draw.hits > 1, "same known status is applied in regular engine")
	_check(before != extra_draw and before.shown == extra_draw.shown and not before.shown.is_empty(),
		"extra candidate RNG changes battle results without changing the initial trajectory")
	_check(before == _trace(direct) and before == _trace(all), "legacy single, direct, all remain equal")
	_check(after == extra_draw, "marked singleton reproduces extra RNG with identical regular shot/hit/HP/status")
	_check(_trace(_mark(direct)) == _trace(direct) and _trace(_mark(all)) == _trace(all),
		"direct add and add_all runtime controls unchanged")
	_check(_trace(_mark({"add2":"para,poi"})) == _trace({"add2":"para,poi"}), "multiple runtime unchanged")
	_check(_trace(_mark({"add2":"para,unrecognized_rank90_status"})) == _trace(full), "unknown mixture runtime unchanged")
	_check(_trace(_mark({"add2":"para,"})) == _trace(full)
		and _trace(_mark({"add2":["", "para"]})) == _trace({"add2":["", "para"]}),
		"empty raw slot cannot consume the compatibility RNG in battle")
	var miss := {"add2":"para","add_per":1.0}
	var miss_stock := _trace(miss, 2)
	var miss_extra := _trace({"add2":"para,para","add_per":1.0}, 2)
	_check(miss_stock.hits == 2 and miss_stock.status_min >= 99.5 and miss_stock == miss_extra,
		"first two damage entries have no status under 1 percent; following damage RNG agrees")
	_check(_trace(_mark(miss), 2) == miss_stock, "marked skill must not consume candidate RNG if chance rejects")
	var wire := _trace(full, 0, {"add_pick":0})
	_check(wire.hits > 1 and wire == _trace(full, 0, {"add_pick":1}) and wire == _trace(full, 0, {"add_pick":2}),
		"Native legacy singleton remains unchanged for 0, 1 and out-of-range 2")
	_check(wire == _trace(full, 0, {PICK_MARK:"true"}) and wire == _trace(full, 0, {PICK_MARK:1}),
		"Native does not treat string or integer markers as true")
	_check(wire == _trace(full, 0, {PICK_MARK:true, "add_kind":PackedInt32Array([PARALYSIS, 999])}),
		"Native must not infer a singleton after discarding an invalid candidate")
	var wire_marked := _trace(full, 0, {PICK_MARK:true})
	var wire_duplicate := _trace(duplicate, 0, {"add_pick":1})
	_check(wire_marked == wire_duplicate and wire_marked != wire,
		"Native true opts in with one existing candidate and does not expand legacy selection values")


func _native(extra: Dictionary) -> Dictionary:
	var graph := shot(extra)
	return Classic.native_part(graph.parts.p, {})


func _mark(extra: Dictionary, value: Variant = true) -> Dictionary:
	return extra.merged({PICK_MARK:value}, true)


func _map_unchanged(extra: Dictionary, label: String, value: Variant = true) -> void:
	_check(_native(extra) == _native(_mark(extra, value)), "%s not opted in" % label)


func _trace(extra: Dictionary, hit_limit := 0, override := {}) -> Dictionary:
	var adjusted := extra.merged({"str":{"type":"attack","pct":95}}, true)
	var sim := _make(shot(adjusted), {}, {}, {"status_recover":0.0, "damage_min":0.55, "damage_max":1.45, "damage_min2":0.12, "damage_max2":1.9})
	if not override.is_empty():
		var part: int = sim.native.add_classic_part(_native(adjusted).merged(override, true))
		var skill: int = sim.native.add_classic_skill(part)
		sim.native.set_unit_type_classic_skill(sim.utype[0], skill, 0.0, 600.0)
	var last_hp: float = sim.native.get_hp()[2]
	var hits := 0
	var best: float = _status(sim, 2, PARALYSIS)
	var frames := []
	var shown := []
	for tick in 320:
		sim.step()
		if shown.size() < 6:
			var shots: PackedFloat32Array = sim.native.get_classic_shots()
			if not shots.is_empty():
				shown.append([tick+1,shots[1],shots[2]])
		var hp: float = sim.native.get_hp()[2]
		var status: float = _status(sim, 2, PARALYSIS)
		best = minf(best, status)
		if hp != last_hp:
			hits += 1
			last_hp = hp
			frames.append([tick+1,hp,status])
			if hit_limit > 0 and hits >= hit_limit:
				break
	return {"hits":hits, "status_min":best, "frames":frames,"shown":shown}