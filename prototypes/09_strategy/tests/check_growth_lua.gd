# #1362 成長④：経験値の Lua 関数・一時的な倍率・技の欄 exp_steal を確かめる。
#   読み取りの値、要求が Lua の後に書いた順で適用される、exp_take は動いた量だけ、倍率の時間切れ、
#   建物・召喚物の読み替え、exp_steal、成長が無効な戦闘では何もしない、途中保存の往復（倍率）、ギミックの読み取り。
# 使い方：godot --headless --path . --script res://tests/check_growth_lua.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const BattleGrowth := preload("res://scripts/battle_growth.gd")
const Growth := preload("res://scripts/growth.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const Trigger := preload("res://scripts/gimmick_trigger.gd")
# レベルが上がらないよう必要量をとても大きくし、上限を 7 にした決まり。
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "set_unit_growth") and ClassDB.class_exists("LuaAPI"),
			"戦闘コアと Lua が使える"):
		data = Loader.load_all()
		_hit_lua_requests()
		_script_changes()
		_rates()
		_owner_mapping()
		_checkpoint()
		_battle_lua()
		_battle_steal()
		_growth_off()
		_gimmick()
		_more_functions()
	print("経験値の Lua　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _units() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["growth_dummy"] = data.units.soldier.merged({"name": "的", "hp": 5000}, true)
	return units


# 青の隊長（兵 troop_count 人）と、動かない赤の的。
func _fixture(growth_on := true, troop_count := 0, blue_extra := {}, red_extra := {}) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var blue := {"team": 0, "leader": "soldier", "x": 5.5, "y": 5.5, "facing": [1, 0], "hold": true, "troops": []}
	if troop_count > 0:
		blue.troops = [{"type": "soldier", "count": troop_count}]
	blue.merge(blue_extra, true)
	var red := {"team": 1, "leader": "growth_dummy", "x": 7.0, "y": 5.5, "facing": [-1, 0], "hold": true, "troops": []}
	red.merge(red_extra, true)
	var stage := {"_owners": ["captain", "enemy"], "_attack_team": 0, "squads": [blue, red],
		"_growth_rules": Growth.rules_with(NO_LEVEL)}
	if growth_on:
		stage["_growth_on"] = true
	var sim := Sim.new()
	sim.setup(map, stage, _units(), data.rules, 41, [], data.effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _blue(sim: Sim) -> int:
	return sim.squad_leader[sim.stage_squad_ids[0]]


func _red(sim: Sim) -> int:
	return sim.squad_leader[sim.stage_squad_ids[1]]


# 命中時の Lua の読み取りと要求の並び（戦闘なしで、読み取りの係を差し込む）。
func _hit_lua_requests() -> void:
	var lua := HitLua.new()
	var source := """
		exp_add(hit_attacker(), level_max(hit_attacker()))
		exp_take(hit_target(), hit_attacker(), 3)
		exp_rate_set(hit_target(), "士気", 1.5, 30)
		exp_scale(hit_attacker(), 2)
		exp_rate_clear(hit_target(), "士気")
		if same_side(hit_attacker(), hit_target()) then exp_add(hit_attacker(), 999) end
		if exp_earned_by(hit_attacker(), "kill") == 4 then exp_add(hit_target(), -2) end
	"""
	_check(lua.compile("seq", source).is_empty(), "経験値の関数を使う命中時の Lua を組み立てられる")
	var reads: Array = []
	var read := func(what: String, unit: Variant, extra: Variant) -> Variant:
		reads.append([what, int(unit), extra])
		match what:
			"level_max": return 7
			"same_side": return false
			"exp_earned": return 4.0 if extra == "kill" else 0.0
		return null
	var result := lua.evaluate("seq", 5.0, 9, [], 2, 8, read)
	_check(String(result.problem).is_empty(), "Lua が正常に終わる（%s）" % result.problem)
	var expected := [["add", 2, 7], ["take", 8, 2, 3], ["rate_set", 8, "士気", 1.5, 30], ["scale", 2, 2],
		["rate_clear", 8, "士気"], ["add", 8, -2]]
	var got: Array = result.get("exp", [])
	var same := got.size() == expected.size()
	for i in mini(got.size(), expected.size()):
		same = same and got[i].size() == expected[i].size()
		for k in mini(got[i].size(), expected[i].size()):
			same = same and (got[i][k] == expected[i][k] if expected[i][k] is String else
				(Growth.is_number(got[i][k]) and is_equal_approx(float(got[i][k]), float(expected[i][k]))))
	_check(same, "要求は書いた順の一覧で返る（%s）" % str(got))
	_check(reads.size() == 3 and reads[0] == ["level_max", 2, ""], "読み取りは差し込んだ係を通る")
	var many := "for i = 1, 17 do exp_add(hit_attacker(), 1) end"
	lua.compile("many", many)
	var over := lua.evaluate("many", 1.0, 1, [], 0, 1, read)
	_check(not String(over.problem).is_empty() and over.get("exp", []).is_empty(), "1回の命中の要求は 16 まで（超えると何も適用しない）")
	lua.compile("nil", "exp_add(hit_attacker(), exp_get(hit_attacker()) == nil and 1 or 0)")
	var none := lua.evaluate("nil", 1.0, 1, [], 0, 1)
	_check(String(none.problem).is_empty() and none.exp.size() == 1 and int(none.exp[0][2]) == 1,
		"読み取りの係が無いと値は nil")
	lua.compile("bad", "exp_add(-1, 5)")
	_check(not String(lua.evaluate("bad", 1.0, 1, [], 0, 1).problem).is_empty(), "負のユニット番号は誤り")


# 増減・移す・倍・内訳 script・レベルは下がらない。
func _script_changes() -> void:
	var sim := _fixture(true, 0, {"leader_exp": 10})
	var blue := _blue(sim)
	var red := _red(sim)
	var g: BattleGrowth = sim.growth
	var raised: Array = []
	g.script_add(blue, 5.0, raised)
	_check(is_equal_approx(float(g.units[blue].exp), 15.0) and is_equal_approx(g.earned(blue, "script"), 5.0),
		"exp_add は教育補正・倍率なしで足し、内訳は script")
	g.script_add(blue, -100.0, raised)
	_check(float(g.units[blue].exp) == 0.0 and g.level_of(blue) == 1, "減らしても 0 未満にならず、レベルは下がらない")
	g.script_add(red, 6.0, raised)
	var moved := g.script_take(red, blue, 10.0, raised)
	_check(is_equal_approx(moved, 6.0) and float(g.units[red].exp) == 0.0 and is_equal_approx(float(g.units[blue].exp), 6.0),
		"exp_take は相手に残っている分（6）だけ移す")
	g.script_scale(blue, 0.5, raised)
	_check(is_equal_approx(float(g.units[blue].exp), 3.0), "exp_scale 0.5 で今のレベルの中の経験値が半分")
	g.script_scale(blue, 3.0, raised)
	_check(is_equal_approx(float(g.units[blue].exp), 9.0), "exp_scale 3 で 3 倍")
	_check(g.read_value(blue, "level_max") == 7 and g.read_value(blue, "level_get") == 1
		and g.read_value(blue, "level_start") == 1 and is_equal_approx(float(g.read_value(blue, "exp_get")), 9.0)
		and int(g.read_value(blue, "exp_need")) == 100000000
		and is_equal_approx(float(g.read_value(blue, "exp_next")), 100000000.0 - 9.0)
		and is_equal_approx(float(g.read_value(blue, "exp_total")), 9.0),
		"読み取り：level_max・level_get・level_start・exp_get・exp_need・exp_next・exp_total")
	# レベルが上がる量を足すと、通知と能力の入れ直しの対象になる。
	var small := _fixture(true)
	var lifted: Array = []
	var need := Growth.exp_need(1, small.growth.units[_blue(small)].def, small.growth.rules)
	small.growth.rules = Growth.rules_with({"exp": 10, "exp_mul": 1.0})
	small.growth.script_add(_blue(small), 25.0, lifted)
	_check(lifted == [_blue(small)] and small.growth.level_of(_blue(small)) == 3 and need > 0,
		"exp_add でも届けばその場でレベルが上がる")


# 一時的な倍率：かけ合わせ、上書き、時間切れ、秒 0 は終わりまで、_gain に効く。
func _rates() -> void:
	var sim := _fixture(true)
	var g: BattleGrowth = sim.growth
	var blue := _blue(sim)
	g.set_clock(0, 1.0 / 30.0)
	g.exp_rate_set(blue, "士気", 1.5, 1.0)
	g.exp_rate_set(blue, "祝福", 2.0, 0.0)
	_check(is_equal_approx(g.exp_rate_get(blue), 3.0), "二つの倍率はかけ合わせる（1.5×2）")
	g.exp_rate_set(blue, "士気", 1.25, 1.0)
	_check(is_equal_approx(g.exp_rate_get(blue), 2.5), "同じ名前は上書き")
	g.set_clock(29, 1.0 / 30.0)
	_check(is_equal_approx(g.exp_rate_get(blue), 2.5), "1秒（30刻み）の手前ではまだ効く")
	g.set_clock(30, 1.0 / 30.0)
	_check(is_equal_approx(g.exp_rate_get(blue), 2.0), "1秒で時間切れ、秒 0 は残る")
	g.exp_rate_clear(blue, "祝福")
	_check(is_equal_approx(g.exp_rate_get(blue), 1.0), "exp_rate_clear で外す")
	g.exp_rate_set(blue, "長い", 2.0, 1e300)
	g.set_clock(100000, 1.0 / 30.0)
	_check(is_equal_approx(g.exp_rate_get(blue), 2.0), "とても長い秒数は戦闘の終わりまで（あふれない）")
	g.exp_rate_clear(blue, "長い")
	# 実際の戦闘で倍率が命中の経験値に効く。刻みは戦闘の刻みで数える。
	var plain := _fixture(true)
	var doubled := _fixture(true)
	doubled.growth.exp_rate_set(_blue(doubled), "倍", 2.0, 0.0)
	for s: Sim in [plain, doubled]:
		s.order_attack(s.stage_squad_ids[0], s.stage_squad_ids[1])
		for i in 60:
			s.step()
	var a := plain.growth.earned(_blue(plain), "hit")
	var b := doubled.growth.earned(_blue(doubled), "hit")
	_check(a > 0.0 and is_equal_approx(b, a * 2.0), "倍率 2 で命中の経験値が 2 倍（%.2f と %.2f）" % [b, a])
	var timed := _fixture(true)
	timed.growth.exp_rate_set(_blue(timed), "短い", 3.0, 0.5)
	for i in 20:
		timed.step()
	_check(is_equal_approx(timed.growth.exp_rate_get(_blue(timed)), 1.0) and timed.tick >= 15,
		"戦闘の刻みが進むと時間切れになる")


# 建物・召喚物の読み替え（戦闘側の要求の適用）。
func _owner_mapping() -> void:
	var sim := _fixture(true, 2)
	var blue := _blue(sim)
	var members: PackedInt32Array = sim.native.get_squad_members(sim.stage_squad_ids[0])
	var summon := members[2]
	var building := _red(sim)
	# 兵1人を「隊長が呼んだ召喚物」、赤の隊長を「経験値を持たない建物」に見立てる。
	sim.growth.units.erase(summon)
	sim.growth.units.erase(building)
	sim.summon_sources[summon] = blue
	var raised: Array = []
	sim._apply_exp_requests([["add", summon, 5], ["add", building, 9], ["rate_set", summon, "呼び声", 2.0, 0]], raised)
	_check(is_equal_approx(sim.growth.earned(blue, "script"), 5.0) and is_equal_approx(sim.growth.exp_rate_get(blue), 2.0),
		"召喚物への要求は一番上の本人へ、建物への要求は何もしない")
	_check(int(sim._hit_lua_read("level_max", summon, "")) == 7 and sim._hit_lua_read("exp_get", building, "") == null
		and int(sim._hit_lua_read("summon_root", summon, "")) == blue and sim._hit_lua_read("is_alive", blue, "") == true
		and sim._hit_lua_read("same_side", blue, building) == false and sim._hit_lua_read("same_side", blue, members[1]) == true,
		"読み取り：召喚物は本人の値、建物は nil、summon_root・is_alive・same_side")
	_check(sim._hit_lua_read("exp_get", 9999, "") == null, "範囲外の番号は nil")
	sim._apply_exp_requests([["take", members[1], blue, 4]], raised)
	_check(is_equal_approx(sim.growth.earned(blue, "script"), 5.0), "相手に経験値が無ければ exp_take は何も動かさない")


# 途中保存の往復（倍率）と、成長②の古い欄（倍率なし・内訳6つ）。
func _checkpoint() -> void:
	var saving := _fixture(true)
	var restored := _fixture(true)
	if not _check(saving.prepare_checkpoint() and restored.prepare_checkpoint(), "途中保存を準備"):
		return
	saving.growth.exp_rate_set(_blue(saving), "士気", 1.5, 10.0)
	saving.growth.exp_rate_set(_blue(saving), "祝福", 2.0, 0.0)
	saving.order_attack(saving.stage_squad_ids[0], saving.stage_squad_ids[1])
	for i in 30:
		saving.step()
	var bytes := saving.capture_checkpoint()
	var saved: Dictionary = saving.growth.checkpoint_state()
	_check(restored.restore_checkpoint(bytes) and restored.growth.checkpoint_state() == saved
		and is_equal_approx(restored.growth.exp_rate_get(_blue(restored)), 3.0), "倍率は途中保存→復元で残る")
	for i in 40:
		saving.step()
		restored.step()
	_check(restored.growth.checkpoint_state() == saving.growth.checkpoint_state(), "復元後も同じように貯まる")
	var old: Dictionary = saved.duplicate(true)
	for row: Array in old.units:
		row.resize(6)
		(row[4] as Array).resize(6)
	_check(BattleGrowth.checkpoint_valid(old), "成長②の古い欄（6つ組・内訳6つ）も正しい形")
	var g: BattleGrowth = restored.growth
	_check(g.restore_checkpoint(old) and is_equal_approx(g.exp_rate_get(_blue(restored)), 1.0)
		and g.earned(_blue(restored), "script") == 0.0, "古い欄は倍率なし・script の内訳 0 で読む")
	var broken: Dictionary = saved.duplicate(true)
	broken.units[0][6] = [["", 1.0, -1]]
	_check(not BattleGrowth.checkpoint_valid(broken), "名前の無い倍率は不正な欄")


# 実際の命中時の Lua：要求が Lua の後に適用され、読み取りが値を返す。
func _battle_lua() -> void:
	var skill := Skill.homing_shot("経験値の検査")
	skill.on_hit_lua = 'exp_add(hit_attacker(), level_max(hit_attacker()))\nexp_take(hit_target(), hit_attacker(), 3)'
	var sim := _motion_battle(skill, true, 50)
	var hit := _wait_hit(sim)
	var source: int = sim.squad_leader[0]
	_check(not hit.is_empty() and sim.growth != null, "成長のある戦闘で Lua の弾が当たる")
	if hit.is_empty():
		return
	var target: int = hit.target
	# 当たった刻みの命中は1回。7 足して、相手の 50 から 3 奪う。
	_check(is_equal_approx(sim.growth.earned(source, "script"), 10.0),
		"exp_add(level_max=7)＋exp_take(3) が内訳 script に入る（%.2f）" % sim.growth.earned(source, "script"))
	_check(is_equal_approx(float(sim.growth.units[target].exp), 47.0 + sim.growth.earned(target, "taken")),
		"奪われた相手は 3 減る（被弾の分は別に入る）")


# 技の欄 exp_steal（Lua なし）。
func _battle_steal() -> void:
	var skill := Skill.homing_shot("奪う弾")
	skill.exp_steal = 4.0
	_check(Skill.valid(skill) and float(Skill.apply({"name": "弓"}, skill).get("exp_steal", 0)) == 4.0,
		"exp_steal は正しい技で、兵種へ渡る")
	var sim := _motion_battle(skill, true, 50)
	var hit := _wait_hit(sim)
	if not _check(not hit.is_empty(), "奪う弾が当たる"):
		return
	var source: int = sim.squad_leader[0]
	var target: int = hit.target
	_check(is_equal_approx(sim.growth.earned(source, "script"), 4.0)
		and is_equal_approx(float(sim.growth.units[target].exp), 46.0 + sim.growth.earned(target, "taken")),
		"当たるたびに相手から 4 を移す（%.2f）" % sim.growth.earned(source, "script"))


# 成長が無効な戦闘：関数は nil を返し、要求は何もしない（状態の要求は従来どおり）。
func _growth_off() -> void:
	var skill := Skill.homing_shot("無効の検査")
	skill.on_hit_lua = 'if exp_get(hit_attacker()) == nil then apply_status("ash_trace") end\nexp_add(hit_attacker(), 5)'
	skill.exp_steal = 4.0
	var sim := _motion_battle(skill, false, 0)
	var hit := _wait_hit(sim)
	var target := int(hit.get("target", -1))
	var values: PackedInt32Array = sim.native.get_unit_effects(target) if target >= 0 else PackedInt32Array()
	_check(sim.growth == null and target >= 0 and values.size() == 3 and values[0] == sim.effect_ids.find("ash_trace"),
		"成長が無効でも Lua は止まらず、exp_get は nil")
	_check(sim.battle_person_growth("captain", "level") == 0.0, "成長が無効ならギミックの読み取りは 0")


# ギミックの開始条件：battle_person_level・battle_person_exp_earned。
func _gimmick() -> void:
	var sim := _fixture(true, 0, {"leader_level": 3})
	sim.growth.script_add(_blue(sim), 12.0, [])
	var trigger := Trigger.new()
	trigger.prepare('return battle_person_level("captain") == 3 and battle_person_exp_earned("captain") == 12 and battle_person_level("nobody") == 0', "成長の条件")
	_check(trigger.problem.is_empty() and trigger.evaluate(Vector2i.ZERO, Vector2i.ZERO, false, 0, 30, Vector2i.ZERO,
		Callable(), Callable(), Callable(), Callable(sim, "battle_person_growth")), "ギミックで人材のレベルと得た経験値を読める")
	var plain := Trigger.new()
	plain.prepare('return battle_person_level("captain") == 0', "係なし")
	_check(plain.evaluate(Vector2i.ZERO, Vector2i.ZERO, false, 0, 30), "読み取りの係が無いときは 0")


# 段階④の残り（Claude Duet、2026-12-13）：exp_set・level_up・exp_start・can_change・summon_parent・summon_children。
func _more_functions() -> void:
	var lua := HitLua.new()
	var source := """
		exp_set(hit_attacker(), 12)
		level_up(hit_attacker())
		level_up(hit_target(), 3)
		if exp_start(hit_attacker()) == 10 and #can_change(hit_attacker()) == 1 and summon_parent(hit_target()) == 2
			and #summon_children(hit_attacker()) == 2 then exp_add(hit_attacker(), 1) end
	"""
	_check(lua.compile("more", source).is_empty(), "新しい関数を使う命中時の Lua を組み立てられる")
	var read := func(what: String, _unit: Variant, _extra: Variant) -> Variant:
		match what:
			"exp_start": return 10.0
			"can_change": return ["knight"]
			"summon_parent": return 2
			"summon_children": return [4, 6]
		return null
	var result := lua.evaluate("more", 1.0, 1, [], 2, 8, read)
	var got: Array = result.get("exp", [])
	_check(String(result.problem).is_empty() and got.size() == 4 and got[0] == ["set", 2.0, 12.0] and got[1] == ["level_up", 2.0, 1.0]
		and got[2] == ["level_up", 8.0, 3.0] and got[3] == ["add", 2.0, 1.0], "要求と読み取りが並ぶ（%s）" % str(got))
	for bad: String in ["exp_set(hit_attacker(), -1)", "level_up(hit_attacker(), 0)", "level_up(hit_attacker(), 1.5)",
			"level_up(hit_attacker(), 101)", "exp_set(hit_attacker(), 0/0)"]:
		lua.compile("bad", bad)
		_check(not String(lua.evaluate("bad", 1.0, 1, [], 0, 1).problem).is_empty(), "誤り：" + bad)
	# 戦闘側：exp_set は今のレベルの中を n にし、届けばレベルが上がる。level_up は段だけ上がり、得た量に数えない。
	var sim := _fixture(true, 2, {"leader_exp": 10})
	var blue := _blue(sim)
	var g: BattleGrowth = sim.growth
	g.rules = Growth.rules_with({"exp": 10, "exp_mul": 1.0, "level_max": 5})
	g.units[blue].def = (g.units[blue].def as Dictionary).merged({"change": [{"unit": "knight", "level": 3}]}, true)
	var raised: Array = []
	g.units[blue].exp = 4.0
	sim._apply_exp_requests([["set", blue, 2]], raised)
	_check(is_equal_approx(float(g.units[blue].exp), 2.0) and g.level_of(blue) == 1 and raised.is_empty(),
		"exp_set で減らすとレベルはそのまま")
	sim._apply_exp_requests([["set", blue, 25]], raised)
	_check(g.level_of(blue) == 3 and is_equal_approx(float(g.units[blue].exp), 5.0) and raised == [blue],
		"exp_set で必要量に届けばレベルが上がる（25 → レベル3・残り5）")
	_check(g.read_value(blue, "can_change") == ["knight"], "can_change は届いた転職先の一覧")
	var earned_before := g.earned(blue)
	g.level_ups.clear()
	sim._apply_exp_requests([["level_up", blue, 1]], raised)
	_check(g.level_of(blue) == 4 and is_equal_approx(float(g.units[blue].exp), 5.0) and g.earned(blue) == earned_before
		and g.level_ups == [[blue, 4]], "level_up は段だけ上がり、経験値は残り、得た量に数えない")
	sim._apply_exp_requests([["level_up", blue, 50]], raised)
	_check(g.level_of(blue) == 5, "level_up は上限で止まる")
	_check(float(g.read_value(blue, "exp_start")) == 10.0 and g.read_value(blue, "level_start") == 1,
		"exp_start・level_start は出撃したときの値")
	# 召喚の親子（兵2人を隊長が呼んだ召喚物に見立てる）。
	var members: PackedInt32Array = sim.native.get_squad_members(sim.stage_squad_ids[0])
	sim.summon_sources[members[1]] = blue
	sim.summon_sources[members[2]] = blue
	_check(sim._hit_lua_read("summon_parent", members[1], "") == blue and sim._hit_lua_read("summon_parent", blue, "") == null
		and sim._hit_lua_read("summon_children", blue, "") == [members[1], members[2]],
		"summon_parent は呼び手（元のユニットは nil）、summon_children は呼んだ生きている一覧")
	sim.alive[members[2]] = 0
	_check(sim._hit_lua_read("summon_children", blue, "") == [members[1]], "倒れた召喚物は summon_children に入らない")


func _motion_battle(skill: Dictionary, growth_on: bool, red_exp: int) -> Sim:
	var stage: Dictionary = Loader.load_json("res://data/stage_motion.json")
	stage._seed = 657
	stage.effect_defs = {"ash_trace": {"name": "灰の印", "duration_sec": 3.0}}
	stage.squads[0].leader = "archer"
	stage.squads[0].leader_skill = skill.duplicate(true)
	stage.squads[0].hold = true
	stage.squads[1].hold = true
	stage.squads[1].leader_exp = red_exp
	if growth_on:
		stage["_growth_on"] = true
		stage["_growth_rules"] = Growth.rules_with(NO_LEVEL)
	stage["_owners"] = ["captain", "enemy"]
	var loaded := Loader.load_all(stage)
	var map := Map.new()
	map.setup(loaded.map, loaded.terrains, loaded.rules, loaded.objects)
	var sim := Sim.new()
	var effects := {"format": "vahren-effects", "version": 2, "effects": loaded.effects}
	sim.setup(map, loaded.stage, loaded.units, loaded.rules, stage._seed, loaded.gimmicks, effects, loaded.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 隊長の弾が初めて当たった刻みまで進める。
func _wait_hit(sim: Sim) -> Dictionary:
	var source: int = sim.squad_leader[0]
	for step in 240:
		sim.step()
		var raw: PackedFloat32Array = sim.native.get_events()
		for row in range(0, raw.size(), 5):
			if int(raw[row]) == 0 and int(raw[row + 1]) == source and (int(raw[row + 3]) & 4) != 0:
				return {"target": int(raw[row + 2]), "damage": raw[row + 4]}
	return {}


func _check(ok: bool, title: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  NG: ", title)
	return ok
