# 技の封印（#1468 段階D、docs/codex/tasks/BATTLE-REWIND-PARTS.md §1.4・§2.2・§2.3・§3、§8 D の 1・2・6）を、画面なしで確かめる。
#   skill_seal・skill_unseal・skill_sealed、封じた人は攻撃・補助・回復を出さず外すと戻る、封印は巻き戻しで戻らない
#   （戻る直前の Lua で外せば外れたまま・体力の要求は捨てる）、途中保存の版8の skill_seals、要求の上限、古いライブラリ。
# 使い方：godot --headless --path . --script res://tests/check_battle_skill_seal.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const TEST_EFFECTS := {
	"sl_mark": {"name": "封印の試験の印", "color": "#99ccff", "stack": "refresh", "max_stacks": 1, "duration_sec": 1, "def_add": 0.5},
}

var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "set_unit_skill_sealed") and ClassDB.class_exists("LuaAPI")
			and ClassDB.class_has_method("BattleNative", "adjust_unit_hp"), "戦闘コアに封印・体力の変更（段階A）と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		effects.merge(TEST_EFFECTS.duplicate(true), true)
		_lua_requests()
		_sealed_skills()
		_rewind_keeps_seal()
		_rewind_lua_unseal()
		_file_save()
		_old_library()
	print("技の封印　成功 %d、失敗 %d" % [passed, failed])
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
	units["sl_dummy"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "speed": 0.0}, true)
	units["sl_fighter"] = data.units.soldier.merged({"name": "封印の剣", "hp": 100000, "atk": 5, "speed": 0.0}, true)
	units["sl_archer"] = data.units.archer.merged({"name": "封印の弓", "hp": 1000, "speed": 0.0,
		"homing_shot": {"speed": 3.0, "distance": 8.0}}, true)
	units.merge(extra, true)
	return units


# 部隊の並び [兵種, 陣営, x, y, 隊長の技（無ければ {}）]。自動の作戦は止め、全員その場に留まる。
func _battle(rows: Array, units: Dictionary) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var squads: Array = []
	var owners: Array = []
	for i in rows.size():
		var row: Array = rows[i]
		var squad := {"team": row[1], "leader": row[0], "x": row[2], "y": row[3], "facing": [1, 0], "hold": true, "troops": []}
		if row.size() > 4 and not (row[4] as Dictionary).is_empty():
			squad["leader_skill"] = row[4]
		squads.append(squad)
		owners.append("sl_person_%d" % i)
	var stage := {"_owners": owners, "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


# count 刻み進め、その間の出来事を [種類, 出した人] ごとに数える（0 命中・5 回復・6 補助）。
func _count_events(sim: Sim, count: int) -> Dictionary:
	var seen := {}
	for i in count:
		sim.step()
		var ev: PackedFloat32Array = sim.native.get_events()
		for k in range(0, ev.size(), 5):
			var key := Vector2i(int(ev[k]), int(ev[k + 1]))
			seen[key] = int(seen.get(key, 0)) + 1
	return seen


# 戦場の Lua を1回動かして、要求を戦闘側の順番（§2.2）で適用する。問題の文を返す（正常なら空）。
func _run_lua(sim: Sim, source: String, attacker: int, target: int, place := "hit") -> String:
	var hit := HitLua.new()
	hit.compile("run", source)
	var result := hit.evaluate("run", 0.0, sim.tick, sim._skill_hit_effects, attacker, target, sim._hit_lua_read,
		sim._lua_context(place))
	if String(result.problem).is_empty():
		sim._apply_lua_result(result, attacker, target, sim.utype[attacker], [])
	return String(result.problem)


# Lua の要求の形・上限・skill_sealed の読み取り（§1.4・§1.0）。
func _lua_requests() -> void:
	var hit := HitLua.new()
	hit.compile("rows", "skill_seal(3)\nskill_unseal(4)\nskill_seal(3)")
	var rows := hit.evaluate("rows", 0.0, 0, [], 0, 1)
	_check(String(rows.problem).is_empty() and rows.get("seals") == [["seal", 3], ["unseal", 4], ["seal", 3]],
		"skill_seal・skill_unseal は書いた順の要求になる（%s）" % [rows.get("seals")])
	hit.compile("none", "local x = 1")
	_check(not hit.evaluate("none", 0.0, 0, [], 0, 1).has("seals"), "封印の要求が無ければ欄は無い（今までと同じ形）")
	hit.compile("limit_ok", "for i = 1, 64 do skill_seal(1) end")
	_check(hit.evaluate("limit_ok", 0.0, 0, [], 0, 1).get("seals", []).size() == 64, "封印の要求は64件まで出せる")
	hit.compile("limit_ng", "for i = 1, 65 do skill_unseal(1) end")
	var over := hit.evaluate("limit_ng", 0.0, 0, [], 0, 1)
	_check(String(over.problem).contains("64件") and not over.has("seals"), "65件目の封印の要求はエラー（%s）" % over.problem)
	for source: String in ["skill_seal(-1)", "skill_unseal(0.5)", "skill_seal(\"a\")", "skill_sealed(nil)"]:
		hit.compile(source, source)
		_check(String(hit.evaluate(source, 0.0, 0, [], 0, 1).problem).contains("ユニット番号"), "誤りはエラー：%s" % source)
	hit.compile("read", "exp_add(0, skill_sealed(1) and 1 or 0)")
	var unread := hit.evaluate("read", 0.0, 0, [], 0, 1)
	_check(int(unread.exp[0][2]) == 0, "戦闘につながっていないとき skill_sealed は false")


# §8 D-1：skill_seal(u) の人は攻撃・補助・回復を出さず、skill_unseal で戻る。ほかの人は変わらない。skill_sealed の値。
func _sealed_skills() -> void:
	var buff := {"name": "封印の試験の歌", "kind": "ally_buff", "reach": 4, "cooldown": 1, "status": "sl_mark",
		"target": {"shape": "circle"}}
	var heal: Dictionary = Skill.ally_heal("封印の試験の回復").merged({"cooldown": 1, "amount": 5}, true)
	_check(Skill.valid(buff, effects) and Skill.valid(heal, effects), "試験の補助・回復の技が正しい")
	# 0 剣（封じる）と 1 的、2 剣（封じない）と 3 的、4 補助、5 回復、6 傷ついた味方。
	var sim := _battle([["sl_fighter", 0, 5.5, 5.5], ["sl_dummy", 1, 6.5, 5.5], ["sl_fighter", 0, 5.5, 15.5],
		["sl_dummy", 1, 6.5, 15.5], ["sl_dummy", 0, 15.5, 5.5, buff], ["sl_dummy", 0, 15.5, 8.5, heal],
		["sl_dummy", 0, 16.5, 7.5]], _types())
	var fighter := _leader(sim, 0)
	var other := _leader(sim, 2)
	var buffer := _leader(sim, 4)
	var healer := _leader(sim, 5)
	var hurt := _leader(sim, 6)
	sim.native.adjust_unit_hp(hurt, -50000.0)
	var before := _count_events(sim, 90)
	var hits := Vector2i(0, fighter)
	var other_hits := Vector2i(0, other)
	var buffs := Vector2i(6, buffer)
	var heals := Vector2i(5, healer)
	if not _check(before.get(hits, 0) > 0 and before.get(other_hits, 0) > 0 and before.get(buffs, 0) > 0 and before.get(heals, 0) > 0,
			"封じる前は攻撃・補助・回復を出す（%s）" % [before]):
		return
	var problem := _run_lua(sim, "skill_seal(%d)\nskill_seal(%d)\nskill_seal(%d)\nskill_seal(%d)" % [fighter, buffer, healer, fighter],
		fighter, fighter)
	_check(problem.is_empty() and sim.skill_sealed(fighter) and sim.skill_sealed(buffer) and sim.skill_sealed(healer)
		and not sim.skill_sealed(other) and sim._skill_seals.size() == 3, "skill_seal で封印の表に入る（%s）" % problem)
	var hit := HitLua.new()
	hit.compile("read", "exp_add(0, skill_sealed(%d) and 1 or 0)\nexp_add(0, skill_sealed(%d) and 1 or 0)\nexp_add(0, skill_sealed(%d) and 1 or 0)"
		% [fighter, other, 9999])
	var read := hit.evaluate("read", 0.0, sim.tick, [], fighter, fighter, sim._hit_lua_read, sim._lua_context("hit"))
	var values: Array = read.get("exp", []).map(func(row: Array) -> int: return int(row[2]))
	_check(values == [1, 0, 0], "skill_sealed は封じた人だけ true（範囲外は false）（%s）" % [values])
	sim.native.adjust_unit_hp(hurt, -50000.0)
	var sealed := _count_events(sim, 150)
	_check(sealed.get(hits, 0) == 0 and sealed.get(buffs, 0) == 0 and sealed.get(heals, 0) == 0,
		"封じた人は攻撃・補助・回復を出さない（%s）" % [sealed])
	_check(sealed.get(other_hits, 0) > 0, "封じていない人はそのまま攻撃する")
	problem = _run_lua(sim, "skill_unseal(%d)\nskill_unseal(%d)\nskill_unseal(%d)" % [fighter, buffer, healer], fighter, fighter)
	_check(problem.is_empty() and sim._skill_seals.is_empty(), "2回封じても1回の skill_unseal で外れる（回数を数えない）")
	var after := _count_events(sim, 90)
	_check(after.get(hits, 0) > 0 and after.get(buffs, 0) > 0 and after.get(heals, 0) > 0,
		"外すとまた攻撃・補助・回復を出す（%s）" % [after])
	sim._apply_seal_requests([["seal", -1], ["seal", sim.n], ["unseal", 9999]])
	_check(sim._skill_seals.is_empty(), "範囲外の封印の要求は捨てる")
	sim.native.adjust_unit_hp(other, -1000000.0)
	sim.step()
	sim._apply_seal_requests([["seal", other]])
	_check(sim.alive[other] == 0 and sim.skill_sealed(other), "倒れた人にも封印を付けられる")


# 弓（0）が的（1）を撃ち、当てたとき離れた味方（2、持ち主）に保存を結ぶ戦場。3 は陣営1 の見張り、4 は陣営0 の見張り。
func _rewind_battle(on_hit: String, rewind_lua: String) -> Sim:
	var rows := [["sl_archer", 0, 5.5, 5.5], ["sl_dummy", 1, 8.5, 5.5], ["sl_dummy", 0, 15.5, 12.5],
		["sl_dummy", 1, 25.5, 2.5], ["sl_dummy", 0, 2.5, 20.5]]
	var probe := _battle(rows, _types())
	var holder := _leader(probe, 2)
	var archer: Dictionary = _types().sl_archer.merged({"on_hit_lua": on_hit % holder}, true)
	if not rewind_lua.is_empty():
		archer["rewind_lua"] = rewind_lua
	return _battle(rows, _types({"sl_archer": archer}))


# 保存ができるまで進め、使い手の番号を返す（できなければ -1）。
func _until_saved(sim: Sim) -> int:
	var archer := _leader(sim, 0)
	while sim._rewind != null and not sim._rewind.saves.has(archer) and sim.native_tick < 600 and sim.winner == -1:
		sim.step()
	return archer if sim._rewind != null and sim._rewind.saves.has(archer) else -1


# 弓の命中の数（count 刻みの間）。
func _archer_hits(sim: Sim, archer: int, count: int) -> int:
	return int(_count_events(sim, count).get(Vector2i(0, archer), 0))


# §8 D-2 前半：保存の後に封じても、巻き戻った後も封じたまま（C++ にも入れ直す）。
func _rewind_keeps_seal() -> void:
	var sim := _rewind_battle("if not rewind_saved() then rewind_save(%d) end", "")
	var archer := _until_saved(sim)
	if not _check(archer >= 0, "巻き戻し：保存する"):
		return
	var saved_tick := int(sim._rewind.saves[archer].native_tick)
	_check(not sim.skill_sealed(archer), "保存の時は封じていない")
	_run_lua(sim, "skill_seal(hit_attacker())", archer, archer)
	sim.native.adjust_unit_hp(_leader(sim, 2), -10000000.0)
	sim.view_events.clear()
	sim.step()
	var rewinds := sim.view_events.filter(func(ev: Dictionary) -> bool: return ev.type == "rewind")
	if not _check(rewinds.size() == 1 and sim.native_tick == saved_tick, "持ち主が倒れて保存の時へ戻る（%s）" % [rewinds]):
		return
	_check(sim.skill_sealed(archer), "封印は巻き戻しで戻らない（戻った後も封じたまま）")
	# 撃ち出し済みの矢が届く分を待ってから数える。
	_count_events(sim, 60)
	_check(_archer_hits(sim, archer, 240) == 0, "戻った後も C++ で封じられていて、弓は撃たない")
	_run_lua(sim, "skill_unseal(hit_attacker())", archer, archer)
	_check(_archer_hits(sim, archer, 240) > 0, "外すとまた撃つ")


# §8 D-2 後半：命中時に封じ、戻る直前の Lua で外せば、戻った後も外れたまま。戻の中の体力の要求は捨てて警告。
func _rewind_lua_unseal() -> void:
	var on_hit := "if not rewind_saved() then\n    if rewind_save(%d) then skill_seal(hit_attacker()) end\nend"
	var sim := _rewind_battle(on_hit, "skill_unseal(rewind_caster())\nunit_damage(rewind_caster(), 10)")
	var archer := _until_saved(sim)
	if not _check(archer >= 0 and sim.skill_sealed(archer), "命中時の Lua で保存して、使い手を封じる"):
		return
	_count_events(sim, 60)
	_check(_archer_hits(sim, archer, 200) == 0, "封じた使い手は撃たない")
	var program: String = sim._skill_hit_programs.get(Vector2i(sim.utype[archer], Sim.REWIND_LUA_CHANNEL), "")
	var saved_hp := sim.hp[archer]
	var saved_tick := int(sim._rewind.saves[archer].native_tick)
	sim.native.adjust_unit_hp(_leader(sim, 2), -10000000.0)
	sim.step()
	_check(sim.native_tick == saved_tick and not sim.skill_sealed(archer) and sim._skill_seals.is_empty(),
		"戻る直前の Lua で外した封印は、戻った後も外れたまま")
	_check(sim._skill_hit_problems.has("rewind-drop:" + program) and is_equal_approx(sim.hp[archer], saved_hp),
		"戻の中の unit_damage は捨てて警告（体力 %s／保存 %s）" % [sim.hp[archer], saved_hp])
	_count_events(sim, 30)
	_check(_archer_hits(sim, archer, 240) > 0, "戻った後、使い手はまた撃つ")


# §8 D-2：途中保存に入り（版8）、読み込むと C++ にも入る。封印の無い戦闘は今の版。壊れた欄は拒否。
func _file_save() -> void:
	var rows := [["sl_fighter", 0, 5.5, 5.5], ["sl_dummy", 1, 6.5, 5.5], ["sl_fighter", 0, 5.5, 15.5], ["sl_dummy", 1, 6.5, 15.5]]
	var plain := _battle(rows, _types())
	var sim := _battle(rows, _types())
	if not _check(plain.prepare_checkpoint() and sim.prepare_checkpoint(), "途中保存の準備"):
		return
	_count_events(plain, 10)
	var plain_bytes := plain.capture_checkpoint()
	var plain_state: Dictionary = bytes_to_var(plain_bytes.slice(0, plain_bytes.size() - 32))
	_check(plain_state.version < 8 and not plain_state.has("skill_seals"), "封印の無い戦闘は今の版のまま（版 %d）" % plain_state.version)
	var fighter := _leader(sim, 0)
	var other := _leader(sim, 2)
	_count_events(sim, 10)
	sim._apply_seal_requests([["seal", other], ["seal", fighter]])
	var bytes := sim.capture_checkpoint()
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	_check(state.version == 8 and state.get("skill_seals") == PackedInt32Array([mini(fighter, other), maxi(fighter, other)])
		and not state.has("timers"), "封印のある戦闘は版8で、封じた人を小さい順に入れる（%s）" % [state.get("skill_seals")])
	var loaded := _battle(rows, _types())
	if not _check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes) and loaded.native_tick == 10
			and loaded.skill_sealed(fighter) and loaded.skill_sealed(other) and loaded._skill_seals.size() == 2,
			"版8を読むと封印の表が戻る（%s）" % loaded.checkpoint_problem):
		return
	var seen := _count_events(loaded, 120)
	_check(seen.get(Vector2i(0, fighter), 0) == 0 and seen.get(Vector2i(0, other), 0) == 0, "読み込んだ封印は C++ にも入る（撃たない）")
	var reread := _battle(rows, _types())
	reread.prepare_checkpoint()
	_count_events(reread, 5)
	reread._apply_seal_requests([["seal", fighter]])
	_check(reread.restore_checkpoint(plain_bytes) and reread._skill_seals.is_empty(), "封印の無い保存を読むと封印の表は空になる")
	var bad_cases := {
		"範囲外の番号": func(s: Dictionary) -> void: s.skill_seals = PackedInt32Array([0, 999]),
		"負の番号": func(s: Dictionary) -> void: s.skill_seals = PackedInt32Array([-1]),
		"番号の重なり": func(s: Dictionary) -> void: s.skill_seals = PackedInt32Array([fighter, fighter]),
		"版8でないのに封印": func(s: Dictionary) -> void: s.version = 7,
		"型が違う": func(s: Dictionary) -> void: s.skill_seals = [fighter],
	}
	for label: String in bad_cases:
		var damaged: Dictionary = state.duplicate(true)
		(bad_cases[label] as Callable).call(damaged)
		var bad := var_to_bytes(damaged)
		bad.append_array(Sim._checkpoint_hash(bad))
		var other_sim := _battle(rows, _types())
		other_sim.prepare_checkpoint()
		_check(not other_sim.restore_checkpoint(bad) and other_sim.native_tick == 0 and other_sim._skill_seals.is_empty(),
			"壊れた封印の欄（%s）は拒否（%s）" % [label, other_sim.checkpoint_problem])


# §8 D-6：段階A のライブラリが無いとき（試験では has_method の結果を false にして真似る）は要求を捨てて警告1回。
func _old_library() -> void:
	var sim := _battle([["sl_fighter", 0, 5.5, 5.5], ["sl_dummy", 1, 6.5, 5.5]], _types())
	var fighter := _leader(sim, 0)
	_check(sim._native_seal_hp, "今のライブラリは封印と体力の変更を持つ")
	sim._native_seal_hp = false
	_run_lua(sim, "skill_seal(%d)" % fighter, fighter, fighter)
	_check(sim._skill_seals.is_empty() and sim._seal_hp_warned, "古いライブラリでは封印の要求を捨てて警告")
	sim._apply_seal_requests([["seal", fighter]])
	sim._apply_hp_requests([["damage", fighter, 5.0]], fighter, [])
	_check(sim._skill_seals.is_empty() and is_equal_approx(sim.hp[fighter], sim.native.get_hp()[fighter])
		and sim.native.get_hp()[fighter] == float(sim.max_hp[fighter]), "2回目以降も捨てる（警告の印は1戦闘1回）")
