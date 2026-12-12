# 合図の係と出来事の合図（#1539 段階 H1、docs/codex/tasks/BATTLE-HOOKS.md §1 の H1・§2.1〜2.3・§3・§6・§9 H1）を、画面なしで確かめる。
#   技の欄 hooks（常に効く合図）と passive、Lua の watch・unwatch、合図の Lua の hook_*、
#   倒れた・敵を倒した・攻撃を受けた・攻撃を当てた・召喚した・レベルが上がった、順番と上限、巻き戻し、途中保存（版9）。
# 使い方：godot --headless --path . --script res://tests/check_battle_hooks.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const Hooks := preload("res://scripts/battle_hooks.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
# 合図の Lua の記録：exp_earned_by(0, "H|...") の文字を戦闘側で拾う（Lua の中に記録の関数は置かないため）。
const RECORD := "exp_earned_by(0, \"H|\" .. hook_on() .. \"|\" .. hook_unit() .. \"|\" .. tostring(hook_other()) .. \"|\"" \
	+ " .. hook_amount() .. \"|\" .. tostring(hook_detail()) .. \"|\" .. hit_attacker() .. \"|\" .. hit_target()" \
	+ " .. \"|\" .. hook_name())\n"


# 合図の Lua（H|）と watch の戻り値（W|）が exp_earned_by で残した文字を、その時の C++ の刻みと一緒に記録する差し替え。
#   「落ちた」命中の出来事（C++ の EV_HIT）も合図の処理の前に控える。
class RecordingSim extends "res://scripts/battle_sim.gd":
	var notes: Array = []
	var hits: Array = []

	func _hit_lua_read(what: Variant, unit_value: Variant, extra: Variant) -> Variant:
		if String(what) == "exp_earned" and extra is String and (String(extra).begins_with("H|") or String(extra).begins_with("W|")):
			notes.append([native_tick, String(extra)])
			return 0.0
		return super(what, unit_value, extra)

	func _fire_hooks(ev: PackedFloat32Array, units_before: int) -> void:
		for k in range(0, ev.size(), 5):
			if int(ev[k]) == 0:
				hits.append([native_tick, int(ev[k + 1]), int(ev[k + 2]), ev[k + 4]])
		super(ev, units_before)


var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "capture_checkpoint") and ClassDB.class_exists("LuaAPI")
			and ClassDB.class_has_method("BattleNative", "adjust_unit_hp"), "戦闘コアに途中保存・体力の変更と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_skill_data()
		_own_guard()
		_watch_flow()
		_kinds()
		_order_and_limit()
		_late_events()
		_watch_api()
		_alive_rules()
		_rewind()
		_checkpoint()
		_no_hooks()
		_same_tick_and_direct()
	print("合図　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", message)
	return ok


func _types(extra := {}) -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["hk_dummy"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "speed": 0.0}, true)
	units["hk_weak"] = data.units.soldier.merged({"name": "弱い的", "hp": 70, "atk": 0, "speed": 0.0}, true)
	units["hk_archer"] = data.units.archer.merged({"name": "合図の弓", "hp": 1000, "speed": 0.0, "atk": 30,
		"homing_shot": {"speed": 3.0, "distance": 8.0}}, true)
	units.merge(extra, true)
	return units


# 部隊の並び [兵種, 陣営, x, y, 隊長の技（省略可）]。自動の作戦は止め、全員その場に留まる。勝敗が決まらないよう、
#   両陣営の見張り（遠くの的）は呼び手が置く。
func _battle(rows: Array, units: Dictionary, sim: Sim = null) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var squads: Array = []
	var owners: Array = []
	# 兵種に直接書いた hooks は読まれない（§12-3）ので、書いた型の隊長には同じ hooks の passive の技を付ける（技の写しだけが効く）。
	units = units.duplicate(true)
	var direct_hooks := {}
	for id: String in units:
		if units[id] is Dictionary and (units[id] as Dictionary).has("hooks") and not (units[id] as Dictionary).has("_keep_hooks"):
			direct_hooks[id] = units[id].hooks
			(units[id] as Dictionary).erase("hooks")
	for i in rows.size():
		var row: Array = rows[i]
		if direct_hooks.has(row[0]) and (row.size() < 5 or (row[4] as Dictionary).is_empty()):
			row = row.duplicate()
			row.resize(4)
			row.append({"name": "合図の技", "kind": "passive", "hooks": direct_hooks[row[0]]})
		var squad := {"team": row[1], "leader": row[0], "x": row[2], "y": row[3], "facing": [1, 0], "hold": true, "troops": []}
		if row.size() > 4 and not (row[4] as Dictionary).is_empty():
			squad["leader_skill"] = (row[4] as Dictionary).duplicate(true)
		squads.append(squad)
		owners.append("hk_person_%d" % i)
	var stage := {"_owners": owners, "_attack_team": 0, "squads": squads, "_growth_on": true,
		"_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	if sim == null:
		sim = RecordingSim.new()
	sim.setup(map, stage, units, rules, 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 弓（0）が相手（1）を撃つ戦場。弓の型は archer_def で差し替える。2・3 は勝敗が決まらないための遠くの見張り。
func _duel(target_type: String, archer_def := {}, target_skill := {}, units_extra := {}) -> RecordingSim:
	var units := _types({"hk_archer": _types().hk_archer.merged(archer_def, true)})
	units.merge(units_extra, true)
	var rows := [["hk_archer", 0, 5.5, 5.5], [target_type, 1, 8.5, 5.5, target_skill], ["hk_dummy", 0, 2.5, 20.5],
		["hk_dummy", 1, 24.5, 20.5]]
	return _battle(rows, units) as RecordingSim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


func _steps(sim: Sim, count: int) -> void:
	for i in count:
		sim.step()


# 記録の文字を「|」で分ける（数は整数・小数のどちらでも読めるように、数らしいものは数へ直す）。
static func _fields(text: String) -> Array:
	var parts := text.split("|")
	var out: Array = [parts[0]]
	for i in range(1, parts.size()):
		out.append(float(parts[i]) if parts[i].is_valid_float() else parts[i])
	return out


func _of(sim: RecordingSim, kind: String) -> Array:
	var rows: Array = []
	for note: Array in sim.notes:
		var fields := _fields(String(note[1]))
		if fields[0] == kind:
			rows.append([int(note[0])] + fields.slice(1))
	return rows


# 合図の記録の「H|」だけを、合図の種類ごとに [刻み, 誰に, 誰から, どれだけ, 詳細, 見張る人, 見張られる人, 名前] で返す。
func _hook_rows(sim: RecordingSim, on: String) -> Array:
	return _of(sim, "H").filter(func(row: Array) -> bool: return row[1] == on)


# §2.1：passive と hooks の検査・型への写し。
func _skill_data() -> void:
	var guard := {"name": "盾の心得", "kind": "passive",
		"hooks": [{"on": "攻撃を受けた", "lua": "exp_add(hook_unit(), hook_amount() * 0.5)"}]}
	_check(Skill.valid(guard, effects), "passive は hooks だけで正しい")
	_check(not Skill.valid(guard.merged({"reach": 3}, true), effects), "passive に攻撃の欄（reach）があれば誤り")
	_check(not Skill.valid(guard.merged({"on_hit_lua": "local x = 1"}, true), effects), "passive は on_hit_lua を持てない")
	_check(not Skill.valid(guard.merged({"timer_lua": "local x = 1"}, true), effects), "passive は timer_lua を持てない")
	_check(not Skill.valid(guard.merged({"rewind_lua": "local x = 1"}, true), effects), "passive は rewind_lua を持てない")
	_check(not Skill.valid(guard.merged({"hooks": []}, true), effects), "空の hooks の passive は誤り")
	var no_hooks := guard.duplicate()
	no_hooks.erase("hooks")
	_check(not Skill.valid(no_hooks, effects), "hooks の無い passive は誤り")
	_check(not Skill.valid(guard.merged({"hooks": [{"on": "知らない合図", "lua": "local x = 1"}]}, true), effects), "知らない合図は誤り")
	_check(not Skill.valid(guard.merged({"hooks": [{"on": "倒れた", "lua": " \n"}]}, true), effects), "空白だけの Lua は誤り")
	_check(not Skill.valid(guard.merged({"hooks": [{"lua": "local x = 1"}]}, true), effects), "on も name も無い行は誤り")
	_check(not Skill.valid(guard.merged({"hooks": [{"name": "a", "lua": "x"}, {"name": "a", "lua": "y"}]}, true), effects),
		"名前が重なる行は誤り")
	_check(not Skill.valid(guard.merged({"hooks": [{"on": "倒れた", "lua": "x", "times": 10000}]}, true), effects), "times の範囲外は誤り")
	_check(not Skill.valid(guard.merged({"hooks": [{"on": "倒れた", "lua": "x", "seconds": 3601}]}, true), effects), "seconds の範囲外は誤り")
	_check(not Skill.valid(guard.merged({"hooks": [{"on": "倒れた", "lua": "x", "percent": 30}]}, true), effects),
		"この段階で使えない条件の欄は誤り")
	var many: Array = []
	for i in 17:
		many.append({"name": "n%d" % i, "lua": "local x = 1"})
	_check(not Skill.valid(guard.merged({"hooks": many}, true), effects), "17件の hooks は誤り")
	_check(Skill.valid(guard.merged({"hooks": many.slice(0, 16)}, true), effects), "16件の hooks は正しい")
	_check(Skill.valid(guard.merged({"hooks": [{"on": "fallen", "lua": "local x = 1"}, {"name": "later", "lua": "local x = 1"}]}, true),
		effects), "ID でも書け、on の無い行は name があれば正しい")
	var shot := Skill.homing_shot("合図つきの弾").merged({"hooks": [{"on": "攻撃を当てた", "lua": "local x = 1"}]}, true)
	_check(Skill.valid(shot, effects), "攻撃の技にも hooks を書ける")
	_check(not Skill.valid(shot.merged({"hooks": "x"}, true), effects), "配列でない hooks は誤り")
	_check(Skill.apply({"range": 1.0}, shot).get("hooks") == shot.hooks, "型への写しで hooks を写す")
	var plain := shot.duplicate()
	plain.erase("hooks")
	_check(not Skill.apply({"hooks": [{"name": "old", "lua": "x"}]}, plain).has("hooks"), "hooks の無い技は型の欄を消す")
	var passive_type := Skill.apply({"range": 1.0, "atk": 5}, guard)
	_check(passive_type.get("range") == 1.0 and passive_type.get("atk") == 5 and passive_type.get("hooks") == guard.hooks,
		"passive は攻撃の形（range）を変えず hooks だけを写す")


# §9 H1-1・H1-9：技の欄の合図。盾の心得の隊長が攻撃を受けるたびに合図の Lua が1回動き、値が §2.3 のとおり。passive の隊長は普通の攻撃で戦う。
func _own_guard() -> void:
	var skill := {"name": "盾の心得", "kind": "passive",
		"hooks": [{"on": "攻撃を受けた", "lua": RECORD + "exp_add(hook_unit(), 1000)"}]}
	var control := {"name": "盾の心得", "kind": "passive", "hooks": [{"on": "攻撃を受けた", "lua": RECORD}]}
	var sim := _duel("hk_dummy", {}, skill)
	var base := _duel("hk_dummy", {}, control)
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	_steps(sim, 200)
	_steps(base, 200)
	var rows := _hook_rows(sim, "attacked")
	if not _check(not rows.is_empty() and sim.hits.size() == rows.size() and base._hook_own_ons.has("attacked"),
			"攻撃を受けるたびに1回動く（合図 %d 回、命中 %d 回）" % [rows.size(), sim.hits.size()]):
		return
	var good := true
	for i in rows.size():
		var hit: Array = sim.hits[i]
		var row: Array = rows[i]
		# [刻み, 合図, 誰に, 誰から, どれだけ, 詳細, 見張る人, 見張られる人, 名前]
		good = good and row[0] == hit[0] and row[2] == dummy and row[3] == archer and absf(float(row[4]) - float(hit[3])) < 0.01 \
			and row[5] == "hk_archer" and row[6] == dummy and row[7] == dummy and row[8] == ""
	_check(good, "hook_unit・hook_other・hook_amount・hook_detail・hit_attacker・hit_target が §2.3 の値（%s）" % [rows.slice(0, 1)])
	var gained := float(sim._hit_lua_read("exp_total", dummy, "")) - float(base._hit_lua_read("exp_total", dummy, ""))
	_check(absf(gained - 1000.0 * rows.size()) < 0.5, "exp_add で経験値が増える（増えた %s、1回 1000 × %d）" % [gained, rows.size()])
	var plain := _duel("hk_dummy")
	_steps(plain, 200)
	_check(plain.native.get_hp() == base.native.get_hp(), "passive の隊長がいても戦闘の結果は同じ（兵種の普通の攻撃のまま）")
	_check(plain.types[plain.utype[_leader(plain, 1)]].get("range") == base.types[base.utype[_leader(base, 1)]].get("range"),
		"passive は攻撃の形（射程）を変えない")


# §9 H1-2・H1-5・H1-6：watch の流れ。倒れた刻みに1回だけ動く・日本語と ID・回数の日本語キー・倒れた人の見張りは外れる。
func _watch_flow() -> void:
	var hooks: Array = [{"name": "a", "lua": RECORD}, {"name": "b", "lua": RECORD}, {"name": "c", "lua": RECORD},
		{"name": "d", "lua": RECORD}]
	var on_hit := "local t = hit_target()\n" \
		+ "local n1 = watch(t, \"倒れた\", \"a\", {times = 1})\n" \
		+ "local n2 = watch({t}, \"fallen\", \"b\")\n" \
		+ "local n3 = watch(t, \"攻撃を受けた\", \"c\", {[\"回数\"] = 2})\n" \
		+ "local n4 = watch(t, \"攻撃を受けた\", \"d\", {[\"回数\"] = 5, [\"秒数\"] = 30})\n" \
		+ "exp_earned_by(0, \"W|\" .. n1 .. \"|\" .. n2 .. \"|\" .. n3 .. \"|\" .. n4)"
	var rows := [["hk_archer", 0, 5.5, 5.5], ["hk_weak", 1, 8.5, 5.5], ["hk_archer", 0, 5.5, 12.5],
		["hk_dummy", 1, 8.5, 12.5], ["hk_dummy", 0, 2.5, 20.5], ["hk_dummy", 1, 24.5, 20.5]]
	var units := _types({"hk_archer": _types().hk_archer.merged({"on_hit_lua": on_hit, "hooks": hooks}, true)})
	var sim := _battle(rows, units) as RecordingSim
	var weak := _leader(sim, 1)
	var hard := _leader(sim, 3)
	var archer := _leader(sim, 0)
	var first_fall := -1
	var guard := 0
	while sim.alive[weak] == 1 and sim.winner == -1 and guard < 600:
		sim.step()
		guard += 1
	var fallen := _hook_rows(sim, "fallen")
	if not _check(sim.alive[weak] == 0 and fallen.size() == 2, "倒れた刻みに「倒れた」の見張りが名前ごとに1回ずつ動く（%s）" % [fallen]):
		return
	first_fall = int(fallen[0][0])
	var reg_a: Array = fallen.filter(func(row: Array) -> bool: return row[8] == "a")
	var reg_b: Array = fallen.filter(func(row: Array) -> bool: return row[8] == "b")
	_check(reg_a.size() == 1 and reg_b.size() == 1 and fallen[0][0] == fallen[1][0],
		"日本語の名前と ID のどちらで付けても動く（a：%d 回、b：%d 回）" % [reg_a.size(), reg_b.size()])
	var row_a: Array = reg_a[0]
	# [刻み, 合図, 誰に, 誰から, どれだけ, 詳細, 見張る人, 見張られる人, 名前]
	_check(row_a[2] == weak and row_a[3] == archer and row_a[4] == 0.0 and row_a[5] == "nil" and row_a[6] == archer and row_a[7] == weak,
		"hook_other は最後に当てた人、amount 0、detail nil、見張る人は watch した弓（%s）" % [row_a])
	var returns := _of(sim, "W")
	_check(not returns.is_empty() and returns[0][1] == 1.0 and returns[0][2] == 1.0 and returns[0][3] == 1.0 and returns[0][4] == 1.0,
		"watch の戻り値は受け付けた数（%s）" % [returns.slice(0, 1)])
	_check(sim._hooks.list.filter(func(row: Dictionary) -> bool: return int(row.unit) == weak).is_empty(),
		"倒れた人を見張る登録は、倒れた後に外れる")
	_steps(sim, 60)
	_check(_hook_rows(sim, "fallen").size() == 2 and sim.native_tick > first_fall, "倒れた後は動かない")
	var c_rows: Array = sim._hooks.list.filter(func(row: Dictionary) -> bool: return int(row.unit) == hard and String(row.name) == "c")
	var d_rows: Array = sim._hooks.list.filter(func(row: Dictionary) -> bool: return int(row.unit) == hard and String(row.name) == "d")
	_check(c_rows.size() == 1 and d_rows.size() == 1 and int(c_rows[0].times_left) in [1, 2] and int(d_rows[0].times_left) in [4, 5]
		and int(d_rows[0].until) > sim.native_tick, "{[\"回数\"] = 2}・{[\"秒数\"] = 30} も読む（c %s、d %s）" % [c_rows, d_rows])


# §9 H1-3：敵を倒した・召喚した・レベルが上がった・Lua の unit_damage の命中。
func _kinds() -> void:
	var sim := _duel("hk_dummy")
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	var friend := _leader(sim, 2)
	var interest := {"fallen": true, "kill": true, "attacked": true, "hit": true}
	for unit in sim.n:
		sim._hook_units[unit] = true    # 出来事の集め方だけを見るので、全員を見張られている人にする
	# [種類, 当てた人, 受けた人, 印, 量]（C++ の出来事）：敵を倒した → 倒した側の kill。同じ陣営どうしなら kill は出ない。
	var enemy_ev := PackedFloat32Array([0, archer, dummy, 0, 5.0, 1, dummy, 0, 0, 0])
	var out: Array[Dictionary] = sim._collect_hook_events(enemy_ev, sim.n, interest)
	var order: Array = out.map(func(e: Dictionary) -> String: return "%s:%d:%d" % [e.on, e.unit, e.other])
	_check(order == ["attacked:%d:%d" % [dummy, archer], "hit:%d:%d" % [archer, dummy], "fallen:%d:%d" % [dummy, archer],
		"kill:%d:%d" % [archer, dummy]], "1つの命中は 受けた → 当てた、1つの倒れは 倒れた → 敵を倒した の順（%s）" % [order])
	var kill: Dictionary = out[3]
	_check(kill.amount == 1 and kill.detail == null, "敵を倒したの amount は 1、detail は nil")
	var ally_ev := PackedFloat32Array([0, archer, friend, 0, 5.0, 1, friend, 0, 0, 0])
	out = sim._collect_hook_events(ally_ev, sim.n, interest)
	_check(out.filter(func(e: Dictionary) -> bool: return e.on == "kill").is_empty()
		and out.filter(func(e: Dictionary) -> bool: return e.on == "fallen").size() == 1, "同じ陣営を倒しても「敵を倒した」は出ない")
	var nobody := PackedFloat32Array([1, dummy, 0, 0, 0])
	out = sim._collect_hook_events(nobody, sim.n, interest)
	_check(out.size() == 1 and out[0].on == "fallen" and out[0].other == -1, "当てた人のいない倒れは other が無い（毒など）")
	# 召喚した：出たユニットを呼び手ごとに。先頭は番号の小さい方、amount は数、detail は先頭の兵種 ID。
	sim.summon_sources.resize(sim.n)
	sim.summon_sources.fill(-1)
	sim.summon_sources[dummy] = archer
	sim.summon_sources[friend] = archer
	var summoned: Array[Dictionary] = []
	var first_new := mini(dummy, friend)
	sim._hook_summon_events(summoned, {"summoned": true}, first_new)
	_check(summoned.size() == 1 and summoned[0].on == "summoned" and summoned[0].unit == archer and summoned[0].other == first_new
		and summoned[0].amount == 2 and summoned[0].detail == "hk_dummy", "召喚した：呼んだ人・出た部隊の先頭・出た数・先頭の兵種（%s）" % [summoned])
	# レベルが上がった：本物の戦闘。盾役が攻撃を受けるたびに経験値を足し、レベルが上がる。
	var level_skill := {"name": "鍛錬", "kind": "passive", "hooks": [
		{"on": "攻撃を受けた", "times": 1, "lua": "exp_add(hook_unit(), 100000000)"},
		{"on": "レベルが上がった", "lua": RECORD}]}
	var lv := _duel("hk_dummy", {}, level_skill)
	var target := _leader(lv, 1)
	var before := int(lv._hit_lua_read("level_get", target, ""))
	_steps(lv, 120)
	var ups := _hook_rows(lv, "level_up")
	_check(not ups.is_empty() and ups[0][2] == target and ups[0][4] == float(before + 1) and ups[0][3] == "nil",
		"レベルが上がった：新しいレベルが amount（%s、元 %d）" % [ups.slice(0, 1), before])
	# Lua の unit_damage の命中も 攻撃を受けた・当てた になる（巻き戻しの部品 D）。
	var damage_skill := {"name": "撃たれ役", "kind": "passive", "hooks": [
		{"on": "攻撃を受けた", "lua": RECORD}, {"on": "攻撃を当てた", "lua": RECORD}]}
	var dm := _duel("hk_dummy", {"on_hit_lua": "unit_damage(hit_target(), 7)"}, damage_skill)
	_steps(dm, 200)
	var attacked := _hook_rows(dm, "attacked")
	var lua_hits := attacked.filter(func(row: Array) -> bool: return absf(float(row[4]) - 7.0) < 0.001)
	_check(not lua_hits.is_empty() and lua_hits[0][3] == _leader(dm, 0), "unit_damage の命中も「攻撃を受けた」になる（%s）" % [attacked.slice(0, 2)])


# §9 H1-4：順番と上限。64回を超えた分は次の刻みに持ち越し、順番が変わらない。1025件目の持ち越しは捨てて警告1回。
func _order_and_limit() -> void:
	var skill := {"name": "受け役", "kind": "passive", "hooks": [{"on": "攻撃を受けた", "lua": RECORD}]}
	var sim := _duel("hk_dummy", {}, skill)
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	for i in 100:
		sim._hooks_enqueue({"on": "attacked", "unit": dummy, "other": archer, "amount": i, "detail": "x"})
	_check(sim._hooks.queue.size() == 100, "合図を100件入れた")
	sim.step()
	var first := _hook_rows(sim, "attacked").filter(func(row: Array) -> bool: return row[4] != 0.0 or row[5] == "x")
	_check(first.size() == 64 and sim._hooks.queue.size() == 36, "1刻みに64回まで動き、残りは持ち越し（%d 回、残り %d）" % [first.size(), sim._hooks.queue.size()])
	sim.step()
	var all := _hook_rows(sim, "attacked").filter(func(row: Array) -> bool: return row[5] == "x")
	var amounts: Array = all.map(func(row: Array) -> int: return int(row[4]))
	var ordered: Array = range(100)
	_check(all.size() == 100 and amounts == ordered and sim._hooks.queue.is_empty(), "持ち越しても順番は入れた順のまま、100件が1回ずつ")
	var big := _duel("hk_dummy", {}, skill)
	for i in 1200:
		big._hooks_enqueue({"on": "attacked", "unit": _leader(big, 1), "other": _leader(big, 0), "amount": i, "detail": "x"})
	big.step()
	_check(big._hooks.queue.size() == Hooks.CARRY_LIMIT and big._hook_warned_carry, "持ち越しは1024件までで、超えた分は捨てて警告は1回（残り %d）" % big._hooks.queue.size())
	var kept: Array = big._hooks.queue.map(func(item: Dictionary) -> int: return int(item.amount))
	_check(kept == range(64, 64 + Hooks.CARRY_LIMIT), "捨てるのは後ろ側で、残りの順番は変わらない")


# §3.1 5-4：合図の Lua の中で起きた出来事（unit_damage・レベル上げ）の合図は次の刻みに回る。
func _late_events() -> void:
	var killer := {"name": "押し出し", "kind": "passive", "hooks": [
		{"on": "攻撃を受けた", "times": 1, "lua": "unit_damage(%d, 99999)"}]}
	var sim := _duel("hk_dummy")
	# 的（1）の合図の Lua が味方でない弱い的を倒す。倒される側（弱い的）にも「倒れた」「攻撃を受けた」の常に効く合図を付ける。
	var weak_skill := {"name": "見張り", "kind": "passive", "hooks": [
		{"on": "倒れた", "lua": RECORD}, {"on": "攻撃を受けた", "lua": RECORD}]}
	var rows := [["hk_archer", 0, 5.5, 5.5], ["hk_dummy", 1, 8.5, 5.5, {}], ["hk_weak", 1, 12.5, 5.5, weak_skill],
		["hk_dummy", 0, 2.5, 20.5], ["hk_dummy", 1, 24.5, 20.5]]
	sim = _battle(rows, _types()) as RecordingSim
	var weak := _leader(sim, 2)
	var dummy := _leader(sim, 1)
	# 的の「攻撃を受けた」の Lua で弱い的を倒す本文を、型の hooks に入れ直して作る。
	var skill := killer.duplicate(true)
	skill.hooks[0].lua = skill.hooks[0].lua % weak
	rows[1][4] = skill
	sim = _battle(rows, _types()) as RecordingSim
	weak = _leader(sim, 2)
	dummy = _leader(sim, 1)
	var guard := 0
	while sim.alive[weak] == 1 and guard < 400:
		sim.step()
		guard += 1
	var fall_tick := sim.native_tick
	var seen := _hook_rows(sim, "fallen")
	_check(sim.alive[weak] == 0 and seen.is_empty(), "合図の Lua の unit_damage で倒れた人の「倒れた」は同じ刻みには動かない（%s）" % [seen])
	sim.step()
	var next_rows := _hook_rows(sim, "fallen")
	_check(next_rows.size() == 1 and int(next_rows[0][0]) == fall_tick + 1 and next_rows[0][2] == weak and next_rows[0][3] == dummy,
		"次の刻みに「倒れた」が動き、当てた人は的（%s）" % [next_rows])


# §9 H1-5：times・seconds・上書き・unwatch・257件目・エラー。
func _watch_api() -> void:
	var hooks: Array = [{"name": "a", "lua": "local x = 1"}, {"name": "b", "lua": "local x = 1"}]
	var sim := _duel("hk_dummy", {"hooks": hooks})
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	var type_number: int = sim.utype[archer]
	var skill: String = sim.type_ids[type_number]
	var lua := HitLua.new()
	var run := func(id: String, body: String, place := "hit") -> Dictionary:
		var problem := lua.compile(id, body)
		if not problem.is_empty():
			return {"problem": problem}
		return lua.evaluate(id, 0.0, sim.tick, [], archer, dummy, sim._hit_lua_read, sim._lua_context(place, {}, type_number))
	var result: Dictionary = run.call("w1", "return_value = nil\nlocal n = watch(%d, \"倒れた\", \"a\", {times = 3, seconds = 2})" % dummy)
	_check(String(result.problem).contains("大域変数"), "大域変数は書けない（その確認）")
	result = run.call("w2", "watch(%d, \"倒れた\", \"a\", {times = 3, seconds = 2})\nunwatch(%d, \"b\")" % [dummy, dummy])
	_check(result.get("watches") == [["watch", dummy, "fallen", "a", 3, 2.0], ["unwatch", dummy, "b"]], "watch・unwatch は要求になる（%s）" % [result.get("watches")])
	sim.step()
	sim._apply_watch_requests(result.watches, archer, type_number)
	var row_index: int = sim._hooks.find(dummy, skill, "a")
	var row: Dictionary = sim._hooks.list[row_index]
	_check(row_index >= 0 and int(row.times_left) == 3 and int(row.until) == sim.native_tick + 2 * sim.rate() and int(row.source) == archer
		and row.on == "fallen", "times・seconds（C++ の刻み）が登録に入る（%s）" % [row])
	var first_seq := int(row.seq)
	sim._apply_watch_requests([["watch", dummy, "attacked", "a", 1, 0.0]], archer, type_number)
	row_index = sim._hooks.find(dummy, skill, "a")
	row = sim._hooks.list[row_index]
	_check(sim._hooks.list.size() == 1 and int(row.seq) > first_seq and int(row.times_left) == 1 and int(row.until) == 0 and row.on == "attacked",
		"同じ (相手, 技, 名前) は上書きし、回数・時間・通し番号も新しくなる")
	result = run.call("w3", "local n = unwatch(%d, \"a\")\nlocal m = unwatch(%d, \"b\")\nif n ~= 1 or m ~= 0 then error(\"戻り値 \" .. n .. \"/\" .. m) end\n" % [dummy, dummy]
		+ "unwatch(%d, \"a\")" % dummy)
	_check(String(result.problem).is_empty(), "unwatch の戻り値は外した数（%s）" % [result.get("problem")])
	sim._apply_watch_requests(result.watches, archer, type_number)
	_check(sim._hooks.list.is_empty(), "unwatch で外れる")
	# 257件目は捨てる
	var full := sim._hooks
	for i in 300:
		var other := dummy if i == 0 else 100 + i
		full.put(other, "fallen", "a", skill, archer, 1, 0)
	_check(full.list.size() == Hooks.LIMIT and full._warned_full, "257件目は捨てて警告は1回（%d 件）" % full.list.size())
	full.list.clear()
	# エラー：戦闘は止まらず、同じ本文の警告は1回
	var cases := [
		["watch(%d, \"倒れた\", \"nothing\")" % dummy, "合図の一覧に「nothing」がありません"],
		["watch(%d, \"知らない\", \"a\")" % dummy, "知らない合図"],
		["watch(%d, \"倒れた\", \"\")" % dummy, "合図の名前"],
		["watch(%d, \"倒れた\", \"a\", {times = -1})" % dummy, "回数"],
		["watch(%d, \"倒れた\", \"a\", {times = 10000})" % dummy, "回数"],
		["watch(%d, \"倒れた\", \"a\", {times = 1.5})" % dummy, "回数"],
		["watch(%d, \"倒れた\", \"a\", {seconds = 3601})" % dummy, "秒"],
		["watch(%d, \"倒れた\", \"a\", {seconds = -1})" % dummy, "秒"],
		["watch(%d, \"倒れた\", \"a\", {nothing = 1})" % dummy, "知らない欄"],
		["watch(-1, \"倒れた\", \"a\")", "ユニット番号"],
		["watch(\"x\", \"倒れた\", \"a\")", "相手"],
		["local t = {} for i = 1, 65 do t[i] = %d end watch(t, \"倒れた\", \"a\")" % dummy, "64件"],
		["for i = 1, 65 do watch(%d, \"倒れた\", \"a\") end" % dummy, "64件"],
	]
	for i in cases.size():
		var bad: Dictionary = run.call("bad%d" % i, cases[i][0])
		_check(String(bad.problem).contains(cases[i][1]) and not bad.has("watches"), "エラー（%s）：%s" % [cases[i][1], bad.get("problem")])
	# 本物の戦闘で、エラーの Lua は戦闘を止めず警告は1回
	var broken := _duel("hk_dummy", {"on_hit_lua": "watch(hit_target(), \"倒れた\", \"nothing\")", "hooks": hooks})
	_steps(broken, 200)
	var warned := 0
	for key: Variant in broken._skill_hit_problems:
		warned += 1
	_check(broken.native_tick == 200 and broken.winner == -1 and warned == 1, "エラーの Lua があっても戦闘は止まらず、警告は1回（%d）" % warned)
	# 場所の外では nil
	var outside: Dictionary = run.call("w4", "if hook_unit() ~= nil or hook_name() ~= nil or hook_on() ~= nil then error(\"外で値がある\") end")
	_check(String(outside.problem).is_empty(), "hook_* は合図の Lua の外では nil")
	# times：本物の戦闘の watch が回数で外れる（受けた回数ぶん動いて消える）
	var counted := _duel("hk_dummy", {"on_hit_lua": "watch(hit_target(), \"攻撃を受けた\", \"a\", {times = 2})\nwatch(hit_target(), \"攻撃を受けた\", \"b\", {times = 0})",
		"hooks": [{"name": "a", "lua": RECORD}, {"name": "b", "lua": RECORD}]})
	_steps(counted, 300)
	var a_rows := _hook_rows(counted, "attacked").filter(func(row: Array) -> bool: return row[8] == "a")
	var b_rows := _hook_rows(counted, "attacked").filter(func(row: Array) -> bool: return row[8] == "b")
	_check(a_rows.size() >= 2 and b_rows.size() >= a_rows.size(), "回数と無制限の見張りが動く（a %d、b %d）" % [a_rows.size(), b_rows.size()])


# §9 H1-6：見張る人が倒れても動く。勝敗が決まった刻みでは動かない。
func _alive_rules() -> void:
	var hooks: Array = [{"name": "a", "lua": RECORD}]
	var rows := [["hk_archer", 0, 5.5, 5.5], ["hk_dummy", 1, 8.5, 5.5], ["hk_dummy", 0, 2.5, 20.5], ["hk_dummy", 1, 24.5, 20.5],
		["hk_dummy", 0, 2.5, 3.5]]
	var units := _types({"hk_archer": _types().hk_archer.merged({"hooks": hooks}, true)})
	var sim := _battle(rows, units) as RecordingSim
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	var helper := _leader(sim, 4)
	var skill: String = sim.type_ids[sim.utype[archer]]
	# 見張る人（弓の隣の味方）を倒してから、弓が当てる。
	sim._hooks.put(dummy, "attacked", "a", skill, helper, 0, 0)
	sim.native.adjust_unit_hp(helper, -1e7)
	_steps(sim, 100)
	var fired := _hook_rows(sim, "attacked")
	_check(sim.alive[helper] == 0 and not fired.is_empty() and fired[0][6] == helper, "見張る人が倒れていても動く（見張る人 %s）" % [fired.slice(0, 1)])
	_check(not sim._hooks.list.is_empty(), "見張る人が倒れても登録は残る")
	# 勝敗が決まった刻みは動かない
	var over := _battle(rows, units) as RecordingSim
	var victim := _leader(over, 1)
	over._hooks.put(victim, "attacked", "a", skill, _leader(over, 0), 0, 0)
	over._hooks_enqueue({"on": "attacked", "unit": victim, "other": _leader(over, 0), "amount": 1, "detail": "x"})
	over._scripted_winner = 0
	over.step()
	_check(over.winner != -1 and _hook_rows(over, "attacked").is_empty() and over._hooks.queue.size() == 1,
		"勝敗が決まった刻みでは動かない（勝者 %d、記録 %d）" % [over.winner, _hook_rows(over, "attacked").size()])


# §9 H1-7：巻き戻し。見張りと回数は戻らない。戻る直前の Lua の watch は戻った後に効く。持ち越しは捨てられる。
func _rewind() -> void:
	var hooks: Array = [{"name": "a", "lua": RECORD}, {"on": "攻撃を受けた", "lua": "local x = 1"}]
	var rows := [["hk_archer", 0, 5.5, 5.5], ["hk_dummy", 1, 8.5, 5.5], ["hk_dummy", 0, 2.5, 20.5], ["hk_dummy", 1, 24.5, 20.5]]
	var units := _types({"hk_archer": _types().hk_archer.merged({"hooks": hooks, "hp": 300, "on_hit_lua": "rewind_save()",
		"rewind_lua": "watch(hit_attacker(), \"攻撃を受けた\", \"a\", {times = 7})"}, true)})
	var sim := _battle(rows, units) as RecordingSim
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	var skill: String = sim.type_ids[sim.utype[archer]]
	var guard := 0
	while (sim._rewind == null or not sim._rewind.saves.has(archer)) and guard < 300:
		sim.step()
		guard += 1
	if not _check(sim._rewind != null and sim._rewind.saves.has(archer), "巻き戻しの保存が付いた"):
		return
	var saved_tick := int(sim._rewind.saves[archer].native_tick)
	_steps(sim, 20)
	# 保存の後に付けた見張りと回数、持ち越し。
	sim._hooks.put(dummy, "fallen", "a", skill, archer, 4, 0)
	sim._hooks.used[[archer, skill, 0]] = 5
	# 64回を超える合図を入れ、持ち越しが残る刻みに戻らせる。
	for i in 100:
		sim._hooks_enqueue({"on": "attacked", "unit": archer, "other": dummy, "amount": i, "detail": null})
	var before := sim._hooks.list.duplicate(true)
	sim.native.adjust_unit_hp(archer, -1e7)
	sim.step()
	if not _check(sim.native_tick == saved_tick and sim.alive[archer] == 1, "弓の持ち主が倒れて保存の時へ戻った（刻み %d／保存 %d）" % [sim.native_tick, saved_tick]):
		return
	var kept: Array = sim._hooks.list.filter(func(row: Dictionary) -> bool: return String(row.name) == "a" and int(row.unit) == dummy)
	_check(kept.size() == 1 and int(kept[0].times_left) == 4 and kept[0].on == "fallen", "保存の後に付けた見張りと回数は戻らない（%s）" % [kept])
	_check(int(sim._hooks.used.get([archer, skill, 0], 0)) == 5, "使った回数も戻らない")
	_check(sim._hooks.queue.is_empty(), "持ち越しは捨てられる")
	var from_lua: Array = sim._hooks.list.filter(func(row: Dictionary) -> bool: return int(row.unit) == archer and String(row.name) == "a")
	_check(from_lua.size() == 1 and int(from_lua[0].times_left) == 7 and from_lua[0].on == "attacked" and int(from_lua[0].source) == archer,
		"戻る直前の Lua の中の watch が戻った後に効く（%s）" % [from_lua])
	_check(before.size() == 1, "（確認）戻る前の見張りは1件")


# §9 H1-8：途中保存。登録・回数・持ち越しがある戦闘は版9で、読み込むと同じ刻みに同じ順で動く。壊れた欄は拒否。
func _checkpoint() -> void:
	var skill := {"name": "受け役", "kind": "passive", "hooks": [{"on": "攻撃を受けた", "lua": RECORD}, {"name": "w", "lua": RECORD}]}
	var plain := _duel("hk_dummy")
	var sim := _duel("hk_dummy", {}, skill)
	if not _check(plain.prepare_checkpoint() and sim.prepare_checkpoint(), "途中保存の準備"):
		return
	var archer := _leader(sim, 0)
	var dummy := _leader(sim, 1)
	_steps(plain, 20)
	var plain_bytes := plain.capture_checkpoint()
	var plain_state: Dictionary = bytes_to_var(plain_bytes.slice(0, plain_bytes.size() - 32))
	_check(plain_state.version < 9 and not plain_state.has("hooks") and not plain_state.has("hook_seq"), "合図の無い戦闘は今の版のまま（版 %d）" % plain_state.version)
	var s: String = sim.type_ids[sim.utype[dummy]]
	_steps(sim, 3)
	sim._hooks.put(dummy, "fallen", "w", s, archer, 3, 0)
	sim._hooks.put(archer, "attacked", "w", s, dummy, 0, 400)
	for i in 100:
		sim._hooks_enqueue({"on": "attacked", "unit": dummy, "other": archer, "amount": i, "detail": "x"})
	sim.step()
	if not _check(sim._hooks.queue.size() > 0, "保存の時に持ち越しがある（%d 件）" % sim._hooks.queue.size()):
		return
	var bytes := sim.capture_checkpoint()
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	_check(state.version == 9 and state.hooks.size() == 2 and state.hook_seq == 2 and state.hook_queue.size() == sim._hooks.queue.size()
		and state.has("hook_used"), "合図のある戦闘は版9で、4つの欄を入れる")
	var loaded := _duel("hk_dummy", {}, skill)
	if not _check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes) and loaded.native_tick == sim.native_tick
			and loaded._hooks.list == sim._hooks.list and loaded._hooks.queue == sim._hooks.queue and loaded._hooks.seq == 2,
			"版9を読むと見張り・持ち越しが戻る（%s）" % loaded.checkpoint_problem):
		return
	sim.notes.clear()
	loaded.notes.clear()
	_steps(sim, 3)
	_steps(loaded, 3)
	_check(not sim.notes.is_empty() and loaded.notes == sim.notes, "読み込んだ戦闘でも同じ刻みに同じ順で動く（%d 件）" % sim.notes.size())
	var old: Dictionary = plain_state.duplicate(true)
	old.version = 8
	var old_bytes := var_to_bytes(old)
	old_bytes.append_array(Sim._checkpoint_hash(old_bytes))
	var reader := _duel("hk_dummy")
	_check(reader.prepare_checkpoint() and reader.restore_checkpoint(old_bytes) and reader._hooks.is_idle(), "版8の保存も読める（%s）" % reader.checkpoint_problem)
	var bad_cases := {
		"範囲外のユニット": func(st: Dictionary) -> void: st.hooks[0].unit = 999,
		"範囲外の見張る人": func(st: Dictionary) -> void: st.hooks[0].source = -1,
		"知らない合図": func(st: Dictionary) -> void: st.hooks[0].on = "unknown_on",
		"無い技": func(st: Dictionary) -> void: st.hooks[0].skill = "unknown_skill",
		"技の合図の一覧に無い名前": func(st: Dictionary) -> void: st.hooks[0].name = "none",
		"範囲外の条件": func(st: Dictionary) -> void: st.hooks[0].params = {"percent": 30},
		"回数の範囲外": func(st: Dictionary) -> void: st.hooks[0].times_left = -1,
		"通し番号の重なり": func(st: Dictionary) -> void: st.hooks[1].seq = st.hooks[0].seq,
		"通し番号が次の番号以上": func(st: Dictionary) -> void: st.hook_seq = 1,
		"同じ登録の重なり": func(st: Dictionary) -> void: st.hooks[1].unit = st.hooks[0].unit; st.hooks[1].name = st.hooks[0].name,
		"版9でないのに欄がある": func(st: Dictionary) -> void: st.version = 8,
		"欄の欠け": func(st: Dictionary) -> void: st.erase("hook_queue"),
		"持ち越しの知らない合図": func(st: Dictionary) -> void: st.hook_queue[0].on = "unknown_on",
		"持ち越しの範囲外": func(st: Dictionary) -> void: st.hook_queue[0].unit = 999,
		"持ち越しの登録の種類": func(st: Dictionary) -> void: st.hook_queue[0].reg = {"t": "other"},
		"持ち越しの上限超え": _too_many_queue,
		"使った回数の範囲外": func(st: Dictionary) -> void: st.hook_used = [[0, "hk_dummy", 99, 1]],
	}
	for label: String in bad_cases:
		var damaged: Dictionary = state.duplicate(true)
		(bad_cases[label] as Callable).call(damaged)
		var bad := var_to_bytes(damaged)
		bad.append_array(Sim._checkpoint_hash(bad))
		var other := _duel("hk_dummy", {}, skill)
		other.prepare_checkpoint()
		_check(not other.restore_checkpoint(bad) and other.native_tick == 0 and other._hooks.is_idle(),
			"壊れた合図の欄（%s）は拒否（%s）" % [label, other.checkpoint_problem])


func _too_many_queue(state: Dictionary) -> void:
	var rows: Array = []
	for i in Hooks.CARRY_LIMIT + 1:
		rows.append({"on": "attacked", "unit": 1, "other": 0, "amount": i, "detail": null, "reg": {"t": "drop"}})
	state.hook_queue = rows


# §9 H1-10：合図の無い戦闘は今と同じ道を通る。
func _no_hooks() -> void:
	var a := _duel("hk_dummy")
	var b := _duel("hk_dummy", {"hooks": [{"name": "unused", "lua": "local x = 1"}]})
	_steps(a, 200)
	_steps(b, 200)
	_check(not a._hooks_active() and not b._hooks_active() and a.checksum() == b.checksum()
		and a.native.get_hp() == b.native.get_hp(), "合図の無い戦闘（呼ぶだけの合図を持つ型も含む）は結果が同じで、合図の係は通らない")


# レビューの直し：(1) 同じ刻みで初めて watch を付けた合図は、その刻みの出来事には間に合わない（§2.2。次の刻みから効く）。
#   (2) 兵種に直接書いた hooks は読まない（§12-3）。(3) 使った回数だけが残る間は合図の係を通さない。
func _same_tick_and_direct() -> void:
	var hooks: Array = [{"name": "w", "lua": RECORD}]
	var on_hit := "if tostring(hit_target()) ~= \"\" then watch(hit_target(), \"攻撃を受けた\", \"w\") end"
	var sim := _duel("hk_dummy", {"on_hit_lua": on_hit, "hooks": hooks})
	var dummy := _leader(sim, 1)
	var guard := 0
	while sim._hooks.list.is_empty() and guard < 400:
		sim.step()
		guard += 1
	var first_tick := sim.native_tick if not sim._hooks.list.is_empty() else -1
	var found := false
	for i in 400:
		sim.step()
		if not _hook_rows(sim, "attacked").is_empty():
			found = true
			break
	var after: Array = _hook_rows(sim, "attacked")
	_check(found and int(after[0][0]) > first_tick and after[0][2] == dummy, "次の刻みの出来事からは出る（%s）" % [after.slice(0, 1)])
	# 直接書いた hooks は型に残らない。
	var direct := {"name": "直書き", "kind": "passive", "hooks": [{"on": "攻撃を受けた", "lua": RECORD}]}
	var units := _types({"hk_dummy": _types().hk_dummy.merged({"hooks": direct.hooks, "_keep_hooks": true}, true)})
	var checked := _battle([["hk_archer", 0, 5.5, 5.5], ["hk_dummy", 1, 8.5, 5.5], ["hk_dummy", 0, 2.5, 20.5],
		["hk_dummy", 1, 24.5, 20.5]], units) as RecordingSim
	_steps(checked, 200)
	_check(checked.native.get_hp().size() > 0 and not checked.types[checked.utype[_leader(checked, 1)]].has("hooks")
		and checked._hook_own_ons.is_empty() and _hook_rows(checked, "attacked").is_empty(),
		"兵種に直接書いた hooks は読まない（技の passive・hooks 経由だけ）")
	# used だけが残っても合図の係は通らない。
	var idle := _duel("hk_dummy")
	idle._hooks.used[[0, "x", 0]] = 1
	_check(not idle._hooks_active(), "使った回数だけが残る間は合図の係を通さない")
