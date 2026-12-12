# 様子の合図（#1578 段階 H2、docs/codex/tasks/BATTLE-HOOKS.md §1 の H2・§2.4・§3.1 の 5-1(e)・§3.3・§9 H2）を、画面なしで確かめる。
#   体力が○％を切った・状態が付いた／外れた・区域に入った／出た・触れた（相手の指定 to・origin・same_origin・side）、
#   条件の欄の検査、Lua の watch の条件の欄、巻き戻し・途中保存の直後に誤って出ないこと。
#   見張られる人の位置・体力は、決まった値を入れて合図の係を1刻みずつ呼ぶ（_tick）。本物の戦闘を進める確認も1つずつ入れる。
# 使い方：godot --headless --path . --script res://tests/check_battle_hooks_state.gd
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
# 合図の Lua の記録：exp_earned_by(0, "H|...") の文字を戦闘側で拾う。
const RECORD := "exp_earned_by(0, \"H|\" .. hook_on() .. \"|\" .. hook_unit() .. \"|\" .. tostring(hook_other()) .. \"|\"" \
	+ " .. hook_amount() .. \"|\" .. tostring(hook_detail()) .. \"|\" .. hit_attacker() .. \"|\" .. hit_target()" \
	+ " .. \"|\" .. hook_name())\n"


class RecordingSim extends "res://scripts/battle_sim.gd":
	var notes: Array = []

	func _hit_lua_read(what: Variant, unit_value: Variant, extra: Variant) -> Variant:
		if String(what) == "exp_earned" and extra is String and String(extra).begins_with("H|"):
			notes.append([native_tick, String(extra)])
			return 0.0
		return super(what, unit_value, extra)


var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "capture_checkpoint") and ClassDB.class_exists("LuaAPI")
			and ClassDB.class_has_method("BattleNative", "adjust_unit_hp"), "戦闘コアに途中保存・体力の変更と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_params_and_valid()
		_hp_below()
		_hp_real_steps()
		_hp_watch_baseline()
		_status()
		_area()
		_touch_gap()
		_touch_targets()
		_touch_limit()
		_lua_watch()
		_rewind_and_load()
		_origin_of()
	print("様子の合図　成功 %d、失敗 %d" % [passed, failed])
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
	units["hk_hp"] = data.units.soldier.merged({"name": "百の的", "hp": 100, "atk": 0, "speed": 0.0}, true)
	units["hk_archer"] = data.units.archer.merged({"name": "合図の弓", "hp": 1000, "speed": 0.0, "atk": 30,
		"homing_shot": {"speed": 3.0, "distance": 8.0}}, true)
	units.merge(extra, true)
	return units


# 部隊の並び [兵種, 陣営, x, y, 隊長の技（省略可）]。全員その場に留まる。owners は部隊ごとの人材 ID（省略可）、areas は地図の区域。
func _battle(rows: Array, units: Dictionary, areas := {}, owners := []) -> RecordingSim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	for area_name: String in areas:
		map.areas[area_name] = areas[area_name]
	var squads: Array = []
	var people: Array = []
	for i in rows.size():
		var row: Array = rows[i]
		var squad := {"team": row[1], "leader": row[0], "x": row[2], "y": row[3], "facing": [1, 0], "hold": true, "troops": []}
		if row.size() > 4 and not (row[4] as Dictionary).is_empty():
			squad["leader_skill"] = (row[4] as Dictionary).duplicate(true)
		squads.append(squad)
		people.append(owners[i] if i < owners.size() else "hk_person_%d" % i)
	var stage := {"_owners": people, "_attack_team": 0, "squads": squads, "_growth_on": true,
		"_growth_rules": Growth.rules_with(NO_LEVEL)}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := RecordingSim.new()
	sim.setup(map, stage, units, rules, 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


# 1刻み進めたことにして合図の係を呼ぶ（位置・体力は呼ぶ前に入れた値を読む）。
func _tick(sim: RecordingSim) -> void:
	sim.native_tick += 1
	sim._fire_hooks(PackedFloat32Array(), sim.n)


func _rows(sim: RecordingSim, on: String) -> Array:
	var out: Array = []
	for note: Array in sim.notes:
		var parts := String(note[1]).split("|")
		if parts[1] == on:
			out.append([int(note[0])] + Array(parts.slice(1)))
	return out    # [刻み, 合図, 誰に, 誰から, どれだけ, 詳細, 見張る人, 見張られる人, 名前]


func _passive(hooks: Array) -> Dictionary:
	return {"name": "様子の技", "kind": "passive", "hooks": hooks}


# 的の隊長（own の合図を持つ passive）と、遠くの敵・味方の的。勝敗が決まらないための見張りを含む。
func _stand(hooks: Array, areas := {}, owners := [], extra_rows := []) -> RecordingSim:
	var rows := [["hk_hp", 0, 5.5, 5.5, _passive(hooks)], ["hk_dummy", 1, 24.5, 20.5], ["hk_dummy", 0, 2.5, 20.5]]
	rows.append_array(extra_rows)
	return _battle(rows, _types(), areas, owners)


func _pct(sim: Sim, unit: int, percent: float) -> void:
	sim.hp[unit] = sim.max_hp[unit] * percent / 100.0


# 条件の欄の検査と、型への写し。
func _params_and_valid() -> void:
	_check(Hooks.normalize_params("hp_below", {"percent": 30}) == {"percent": 30}, "hp_below の percent")
	_check(Hooks.normalize_params("hp_below", {}) == null and Hooks.normalize_params("hp_below", {"percent": 0}) == null
		and Hooks.normalize_params("hp_below", {"percent": 100}) == null and Hooks.normalize_params("hp_below", {"percent": 30.5}) == null
		and Hooks.normalize_params("hp_below", {"percent": 30, "status": "x"}) == null, "percent は 1〜99 の整数で必須。ほかの欄は誤り")
	_check(Hooks.normalize_params("status_added", {}) == {} and Hooks.normalize_params("status_removed", {"status": "blind"}) == {"status": "blind"}
		and Hooks.normalize_params("status_added", {"status": ""}) == null, "status は省略できる")
	_check(Hooks.normalize_params("area_enter", {"area": "a"}) == {"area": "a"} and Hooks.normalize_params("area_exit", {}) == null,
		"area は必須")
	_check(Hooks.normalize_params("touch", {}) == {"distance": 0.5, "side": "enemy"}, "touch の既定は distance 0.5・side enemy")
	_check(Hooks.normalize_params("touch", {"distance": 0, "side": "both"}) == {"distance": 0.0, "side": "both"}
		and Hooks.normalize_params("touch", {"distance": 20}) != null and Hooks.normalize_params("touch", {"distance": 20.5}) == null
		and Hooks.normalize_params("touch", {"distance": -1}) == null, "distance は 0〜20")
	_check(Hooks.normalize_params("touch", {"to": 3}) == {"distance": 0.5, "to": 3}
		and Hooks.normalize_params("touch", {"to": 3, "side": "ally"}) == null
		and Hooks.normalize_params("touch", {"to": 3, "origin": "x"}) == null
		and Hooks.normalize_params("touch", {"origin": "x", "same_origin": true}) == null
		and Hooks.normalize_params("touch", {"origin": "x", "side": "ally"}) == {"distance": 0.5, "origin": "x", "side": "ally"}
		and Hooks.normalize_params("touch", {"same_origin": true}) == {"distance": 0.5, "same_origin": true}
		and Hooks.normalize_params("touch", {"same_origin": false}) == {"distance": 0.5, "side": "enemy"}
		and Hooks.normalize_params("touch", {"side": "x"}) == null, "触れた相手の指定は1つだけ（side は to 以外と組める）")
	_check(Hooks.normalize_params("fallen", {"percent": 30}) == null and Hooks.normalize_params("fallen", {}) == {}, "H1 の合図は欄を持てない")
	var base := {"name": "様子", "kind": "passive", "hooks": [{"on": "体力が○％を切った", "percent": 30, "lua": "local x = 1"}]}
	_check(Skill.valid(base, effects), "条件の欄つきの hooks は正しい")
	_check(Skill.valid(base.merged({"hooks": [{"on": "hp_below", "percent": 30, "lua": "x", "times": 1}]}, true), effects), "ID でも書ける")
	var bad_cases := {
		"percent が無い": {"on": "hp_below", "lua": "x"},
		"percent が範囲外": {"on": "hp_below", "percent": 100, "lua": "x"},
		"合図に合わない欄": {"on": "hp_below", "percent": 30, "status": "blind", "lua": "x"},
		"倒れたに percent": {"on": "fallen", "percent": 30, "lua": "x"},
		"area が無い": {"on": "area_enter", "lua": "x"},
		"touch の指定が2つ": {"on": "touch", "to": 1, "origin": "a", "lua": "x"},
		"touch の to と side": {"on": "touch", "to": 1, "side": "ally", "lua": "x"},
		"distance が範囲外": {"on": "touch", "distance": 21, "lua": "x"},
		"same_origin が真偽でない": {"on": "touch", "same_origin": 1, "lua": "x"},
		"on の無い行の条件": {"name": "n", "percent": 30, "lua": "x"},
		"H3 の skill 欄": {"on": "touch", "skill": "x", "lua": "x"},
		"H4 の event 欄": {"on": "area_enter", "area": "a", "event": "x", "lua": "x"},
	}
	for label: String in bad_cases:
		_check(not Skill.valid(base.merged({"hooks": [bad_cases[label]]}, true), effects), "誤り：%s" % label)
	var shot := Skill.homing_shot("条件つきの弾").merged({"hooks": [{"on": "区域に入った", "area": "門", "lua": "local x = 1"}]}, true)
	_check(Skill.valid(shot, effects) and Skill.apply({"range": 1.0}, shot).get("hooks") == shot.hooks, "攻撃の技にも書け、型へ写る")


# §9 H2-1：体力が30％を切った刻みに1回。
func _hp_below() -> void:
	var sim := _stand([{"on": "体力が○％を切った", "percent": 30, "lua": RECORD}])
	var leader := _leader(sim, 0)
	if not _check(sim._hook_own_state.size() == 1 and sim._hook_prev.has(leader) and absf(float(sim._hook_prev[leader].pct) - 100.0) < 0.001,
			"戦闘の始めに前の刻みの記録が取られる（%s）" % [sim._hook_prev.get(leader)]):
		return
	var steps := [[31.0, 0], [29.0, 1], [20.0, 0], [50.0, 0], [30.0, 0], [25.0, 1], [10.0, 0]]
	var got: Array = []
	for step: Array in steps:
		_pct(sim, leader, step[0])
		var before := _rows(sim, "hp_below").size()
		_tick(sim)
		got.append(_rows(sim, "hp_below").size() - before)
	var expect := steps.map(func(step: Array) -> int: return step[1])
	_check(got == expect, "31→29 で1回、29→20 は出ない、30％ちょうどは切っていない、回復して再び切ると出る（%s）" % [got])
	var rows := _rows(sim, "hp_below")
	_check(rows.size() == 2 and rows[0][2] == str(leader) and rows[0][3] == "nil" and absf(float(rows[0][4]) - 29.0) < 0.01
		and rows[0][5] == "nil" and rows[0][6] == str(leader) and rows[0][7] == str(leader),
		"amount は今の体力の％、other・detail は nil、見張る人は本人（%s）" % [rows.slice(0, 1)])
	# 倒れた人には出さない
	var dead := _stand([{"on": "hp_below", "percent": 30, "lua": RECORD}])
	var victim := _leader(dead, 0)
	_pct(dead, victim, 10.0)
	dead.alive[victim] = 0
	_tick(dead)
	_check(_rows(dead, "hp_below").is_empty() and not dead._hook_prev.has(victim), "倒れた人には出さず、記録も取らない")
	# 同じ刻みに複数の percent は、それぞれの登録だけが動く
	var many := _stand([{"on": "hp_below", "percent": 50, "name": "a", "lua": RECORD}, {"on": "hp_below", "percent": 20, "name": "b", "lua": RECORD}])
	var holder := _leader(many, 0)
	_pct(many, holder, 40.0)
	_tick(many)
	_pct(many, holder, 10.0)
	_tick(many)
	var names := _rows(many, "hp_below").map(func(row: Array) -> String: return "%s@%d" % [row[8], row[0]])
	_check(names == ["a@1", "b@2"], "登録ごとの percent で動く（%s）" % [names])


# 本物の戦闘を進める確認：体力を減らして step() すると1回出る。
func _hp_real_steps() -> void:
	var sim := _stand([{"on": "hp_below", "percent": 30, "lua": RECORD}])
	var leader := _leader(sim, 0)
	var max_hp := float(sim.max_hp[leader])
	for i in 3:
		sim.step()
	sim.native.adjust_unit_hp(leader, -max_hp * 0.8)
	sim.step()
	var rows := _rows(sim, "hp_below")
	_check(rows.size() == 1 and rows[0][0] == sim.native_tick and absf(float(rows[0][4]) - 20.0) < 0.5,
		"step() でも切った刻みに1回（%s）" % [rows])
	sim.step()
	sim.step()
	_check(_rows(sim, "hp_below").size() == 1, "切ったままでは続けて出ない")


# 見張りを付けた時にもう切っていれば、その時は出ない。付けた刻みの変化は出ない。
func _hp_watch_baseline() -> void:
	var hooks: Array = [{"name": "w", "lua": RECORD}]
	var rows := [["hk_hp", 0, 5.5, 5.5, _passive(hooks)], ["hk_dummy", 1, 24.5, 20.5], ["hk_dummy", 0, 2.5, 20.5]]
	var sim := _battle(rows, _types())
	var leader := _leader(sim, 0)
	var type_number: int = sim.utype[leader]
	_pct(sim, leader, 20.0)
	_tick(sim)    # 合図の無い戦闘では係を通らない刻み（呼ぶだけ）
	sim._apply_watch_requests([["watch", leader, "hp_below", "w", 0, 0.0, {"percent": 30}]], leader, type_number)
	_tick(sim)
	_check(_rows(sim, "hp_below").is_empty(), "付けた時にもう切っていれば、その時は出ない")
	_pct(sim, leader, 40.0)
	_tick(sim)
	_pct(sim, leader, 25.0)
	_tick(sim)
	var fired := _rows(sim, "hp_below")
	_check(fired.size() == 1 and fired[0][8] == "w" and fired[0][6] == str(leader), "戻って、また切ると出る（%s）" % [fired])
	# 付けた刻みの変化は間に合わない（§2.2）。
	var late := _battle(rows, _types())
	var holder := _leader(late, 0)
	_pct(late, holder, 40.0)
	_tick(late)
	late._apply_watch_requests([["watch", holder, "hp_below", "w", 0, 0.0, {"percent": 30}]], holder, type_number)
	_pct(late, holder, 20.0)
	_tick(late)
	_check(_rows(late, "hp_below").is_empty(), "付けた刻みの出来事には間に合わない")
	_tick(late)
	_check(_rows(late, "hp_below").is_empty(), "（その後は切ったまま）")
	# 合図の係を通らない刻みが挟まっても、古い記録で誤って出ない。
	var gap := _battle(rows, _types())
	var target := _leader(gap, 0)
	gap._apply_watch_requests([["watch", target, "hp_below", "w", 0, 0.0, {"percent": 30}]], target, type_number)
	_pct(gap, target, 90.0)
	_tick(gap)
	gap._hooks.remove(target, gap.type_ids[type_number], "w")
	_pct(gap, target, 90.0)
	for i in 5:
		gap.native_tick += 1    # 係を通らない刻み
	_pct(gap, target, 20.0)
	gap._apply_watch_requests([["watch", target, "hp_below", "w", 0, 0.0, {"percent": 30}]], target, type_number)
	_tick(gap)
	_check(_rows(gap, "hp_below").is_empty(), "間が空いた後に付けた見張りは、付けた時の状態から比べる")


# §9 H2-2：状態が付いた・外れた。指定の状態だけ・省略でどれでも。重ね数の変化では出ない。倒れたときは外れたを出さない。
func _status() -> void:
	var sim := _stand([{"on": "状態が付いた", "name": "any_add", "lua": RECORD}, {"on": "状態が外れた", "name": "any_remove", "lua": RECORD},
		{"on": "status_added", "status": "slow", "name": "slow_add", "lua": RECORD},
		{"on": "status_removed", "status": "blind", "name": "blind_remove", "lua": RECORD}])
	var leader := _leader(sim, 0)
	var blind: int = sim.effect_ids.find("blind")
	var slow: int = sim.effect_ids.find("slow")
	var chill: int = sim.effect_ids.find("chill")
	_check(blind >= 0 and slow >= 0 and chill >= 0, "試験に使う状態がある")
	_tick(sim)
	_check(sim.notes.is_empty(), "何も無ければ出ない")
	sim.native.apply_effect(leader, blind, 1)
	_tick(sim)
	var added := _rows(sim, "status_added")
	_check(added.size() == 1 and added[0][8] == "any_add" and added[0][5] == "blind" and float(added[0][4]) == 1.0 and added[0][3] == "nil",
		"付いた：省略はどれでも、amount は重ね数、detail は状態 ID（%s）" % [added])
	sim.native.apply_effect(leader, blind, 3)
	_tick(sim)
	_check(_rows(sim, "status_added").size() == 1 and _rows(sim, "status_removed").is_empty(), "重ね数の変化では出ない")
	sim.native.apply_effect(leader, slow, 2)
	_tick(sim)
	added = _rows(sim, "status_added")
	var by_name := added.map(func(row: Array) -> String: return "%s:%s" % [row[8], row[5]])
	_check(by_name == ["any_add:blind", "any_add:slow", "slow_add:slow"], "指定の状態だけの登録は、その状態のときだけ（%s）" % [by_name])
	sim.native.apply_effect(leader, chill, 1)
	sim.native.apply_effect(leader, slow, 1)    # 同じ刻みに2つ付く：状態 ID の順（chill → …）
	_tick(sim)
	added = _rows(sim, "status_added")
	_check(added.size() == 4 and added[3][8] == "any_add" and added[3][5] == "chill", "（確認）別の状態も付く（%s）" % [added.slice(-1)])
	sim.native.remove_effect(leader, slow)
	sim.native.remove_effect(leader, blind)
	_tick(sim)
	var removed := _rows(sim, "status_removed")
	var removed_names := removed.map(func(row: Array) -> String: return "%s:%s:%s" % [row[8], row[5], row[4]])
	_check(removed_names == ["any_remove:blind:0", "blind_remove:blind:0", "any_remove:slow:0"],
		"外れた：状態 ID の順に、その状態の登録だけ。amount は 0（%s）" % [removed_names])
	# 倒れたときは外れたを出さない
	sim.native.remove_effect(leader, chill)
	sim.alive[leader] = 0
	_tick(sim)
	_check(_rows(sim, "status_removed").size() == removed.size(), "倒れたときは外れたを出さない")
	# 新しい戦闘で、付いたまま始まっても出ない
	var started := _stand([{"on": "status_added", "lua": RECORD}])
	started.native.apply_effect(_leader(started, 0), blind, 1)
	started._hook_rebaseline()
	_tick(started)
	_check(started.notes.is_empty(), "取り直した時に付いていた状態は出ない")


# §9 H2-3：区域に入った・出た。端のマス（両端を含む）。倒れたときは出ない。無い区域名は警告1回で動かない。
func _area() -> void:
	var areas := {"zone": Rect2i(Vector2i(10, 10), Vector2i(3, 3))}    # マス 10〜12 の両端を含む
	var sim := _stand([{"on": "区域に入った", "area": "zone", "name": "in", "lua": RECORD}, {"on": "区域を出た", "area": "zone", "name": "out", "lua": RECORD},
		{"on": "area_enter", "area": "nowhere", "name": "ghost", "lua": RECORD}], areas)
	var leader := _leader(sim, 0)
	var path := [Vector2(9.99, 11.5), Vector2(10.0, 11.5), Vector2(12.99, 11.5), Vector2(13.0, 11.5), Vector2(10.5, 9.99),
		Vector2(10.5, 10.0), Vector2(12.5, 12.99), Vector2(12.5, 13.0)]
	var expect := ["", "in", "", "out", "", "in", "", "out"]
	var seen: Array = []
	for point: Vector2 in path:
		sim.pos[leader] = point
		var before := sim.notes.size()
		_tick(sim)
		seen.append(String(sim.notes[before][1]).split("|")[8] if sim.notes.size() > before else "")
	_check(seen == expect, "区域の端のマス（10 と 12）は中、9.99 と 13.0 は外（%s）" % [seen])
	var entered := _rows(sim, "area_enter")
	_check(entered.size() == 2 and entered[0][5] == "zone" and float(entered[0][4]) == 0.0 and entered[0][3] == "nil",
		"detail は区域名、amount は 0（%s）" % [entered.slice(0, 1)])
	_check(_rows(sim, "area_enter").filter(func(row: Array) -> bool: return row[8] == "ghost").is_empty() and sim._hook_warned_areas.size() == 1,
		"無い区域名は動かず、警告は1回（%d）" % sim._hook_warned_areas.size())
	# 倒れたときは出ない
	sim.pos[leader] = Vector2(11.5, 11.5)
	_tick(sim)
	var count := sim.notes.size()
	sim.alive[leader] = 0
	sim.pos[leader] = Vector2(20.5, 11.5)
	_tick(sim)
	_check(sim.notes.size() == count, "倒れたときは出ない")
	# 本物の戦闘：動いて入る
	var mover := _types({"hk_walker": _types().hk_hp.merged({"speed": 3.0, "hp": 1000}, true)})
	var real := _battle([["hk_walker", 0, 5.5, 11.5, _passive([{"on": "area_enter", "area": "zone", "lua": RECORD}])],
		["hk_dummy", 1, 24.5, 20.5], ["hk_dummy", 0, 2.5, 20.5]], mover, areas)
	var walker := _leader(real, 0)
	real.order_move(real.stage_squad_ids[0], Vector2(11.5, 11.5))
	var entered_at := -1
	var truth := -1
	for i in 400:
		real.step()
		if truth < 0 and (areas.zone as Rect2i).has_point(Vector2i(real.pos[walker].floor())):
			truth = real.native_tick
		if not _rows(real, "area_enter").is_empty():
			entered_at = _rows(real, "area_enter")[0][0]
			break
	_check(truth > 0 and entered_at == truth, "本物の戦闘：マスに入った刻みに出る（出た %d、入った %d）" % [entered_at, truth])


# 触れた用の戦場。a（隊長、own の合図つき）と b（敵）・c（味方）。位置は呼ぶ側が入れる。
func _touch_battle(hooks: Array, owners := []) -> RecordingSim:
	var sim := _battle([["hk_hp", 0, 5.5, 5.5, _passive(hooks)], ["hk_dummy", 1, 24.5, 20.5], ["hk_dummy", 0, 2.5, 20.5],
		["hk_dummy", 1, 20.5, 6.5], ["hk_dummy", 0, 20.5, 2.5]], _types(), {}, owners)
	return sim


func _set_gap(sim: RecordingSim, a: int, b: int, gap: float) -> void:
	sim.pos[a] = Vector2(10.0, 10.0)
	sim.pos[b] = Vector2(10.0 + sim.radius[a] + sim.radius[b] + gap, 10.0)


# §9 H2-4：隙間がちょうど distance で出る。離れてまた近づくと再び出る。
func _touch_gap() -> void:
	var sim := _touch_battle([{"on": "触れた", "lua": RECORD}])
	var a := _leader(sim, 0)
	var b := _leader(sim, 1)
	var steps := [[3.0, 0], [0.5, 1], [0.3, 0], [0.0, 0], [0.52, 0], [0.5, 1], [0.0, 0], [2.0, 0], [0.4, 1]]
	var got: Array = []
	for step: Array in steps:
		_set_gap(sim, a, b, step[0])
		var before := _rows(sim, "touch").size()
		_tick(sim)
		got.append(_rows(sim, "touch").size() - before)
	_check(got == steps.map(func(step: Array) -> int: return step[1]),
		"隙間 0.5（既定の distance）ちょうどで出る。触れている間は出ず、離れて（0.52）また近づくと出る（%s）" % [got])
	var rows := _rows(sim, "touch")
	_check(rows[0][2] == str(a) and rows[0][3] == str(b) and absf(float(rows[0][4]) - 0.5) < 0.001 and rows[0][5] == "nil",
		"hook_unit は近づいた人、hook_other は触れた相手、amount は隙間、detail は nil（%s）" % [rows.slice(0, 1)])
	_check(_rows(sim, "touch").all(func(row: Array) -> bool: return row[3] == str(b)), "味方（c）は既定では対象外")
	# distance を変える
	var wide := _touch_battle([{"on": "touch", "distance": 2.0, "lua": RECORD}])
	_set_gap(wide, _leader(wide, 0), _leader(wide, 1), 5.0)
	_tick(wide)
	_set_gap(wide, _leader(wide, 0), _leader(wide, 1), 2.0)
	_tick(wide)
	_check(_rows(wide, "touch").size() == 1, "distance = 2 なら隙間 2 で出る")


# §2.4：相手の指定 to・origin・same_origin・side。
func _touch_targets() -> void:
	var sim := _touch_battle([
		{"on": "touch", "name": "enemy", "lua": RECORD},
		{"on": "touch", "side": "ally", "name": "ally", "lua": RECORD},
		{"on": "touch", "side": "both", "name": "both", "lua": RECORD},
		{"on": "touch", "origin": "twin_b", "name": "origin", "lua": RECORD},
		{"on": "touch", "same_origin": true, "name": "same", "lua": RECORD},
		{"on": "touch", "origin": "twin_b", "side": "ally", "name": "origin_ally", "lua": RECORD},
	], ["twin_a", "other", "twin_a", "twin_b", "twin_b"])
	var a := _leader(sim, 0)
	var foe := _leader(sim, 1)
	var friend := _leader(sim, 2)
	var twin := _leader(sim, 4)    # 人材 twin_b・味方（陣営 0）
	var same_person := _leader(sim, 2)    # 人材 twin_a（a と同じ人物）・味方
	var far := Vector2(26.0, 2.0)
	var near := func(unit: int) -> void:
		_tick(sim)    # 基準を取る（全員遠く）
		sim.pos[unit] = Vector2(10.0 + sim.radius[a] + sim.radius[unit] + 0.2, 10.0)
		_tick(sim)
		sim.pos[unit] = far + Vector2(float(unit), 0.0)
		_tick(sim)
	sim.pos[a] = Vector2(10.0, 10.0)
	for unit in sim.n:
		if unit != a:
			sim.pos[unit] = far + Vector2(float(unit), 0.0)
	sim._hook_rebaseline()
	_check(friend == same_person and sim.origin_of(a) == "twin_a" and sim.origin_of(same_person) == "twin_a" and sim.origin_of(twin) == "twin_b"
		and sim.origin_of(foe) == "other", "origin_of は隊長の人材 ID（%s／%s／%s／%s）" % [sim.origin_of(a), sim.origin_of(same_person), sim.origin_of(twin), sim.origin_of(foe)])
	var names_after := func(unit: int) -> Array:
		var before := sim.notes.size()
		near.call(unit)
		var out: Array = []
		for k in range(before, sim.notes.size()):
			out.append(String(sim.notes[k][1]).split("|")[8])
		return out
	# 敵（other）：side の既定 enemy と both。
	_check(names_after.call(foe) == ["enemy", "both"], "敵に触れると enemy と both の登録が動く")
	# 同じ人物の味方（twin_a）：ally・both・same_origin。
	_check(names_after.call(same_person) == ["ally", "both", "same"], "同じ人物の味方に触れると ally・both・same_origin が動く")
	# twin_b の味方：ally・both・origin・origin_ally。
	_check(names_after.call(twin) == ["ally", "both", "origin", "origin_ally"], "origin の人材に触れると origin（side なし）と origin_ally が動く")
	# to
	var hooks: Array = [{"name": "only", "lua": RECORD}]
	var named := _battle([["hk_hp", 0, 5.5, 5.5, _passive(hooks)], ["hk_dummy", 1, 24.5, 20.5], ["hk_dummy", 1, 20.5, 6.5],
		["hk_dummy", 0, 2.5, 20.5]], _types())
	var watcher := _leader(named, 0)
	var first_enemy := _leader(named, 1)
	var second_enemy := _leader(named, 2)
	for unit in named.n:
		named.pos[unit] = Vector2(26.0 + float(unit), 2.0)
	named.pos[watcher] = Vector2(10.0, 10.0)
	named._apply_watch_requests([["watch", watcher, "touch", "only", 0, 0.0, {"to": second_enemy}]], watcher, named.utype[watcher])
	_tick(named)
	named.pos[first_enemy] = Vector2(10.0 + named.radius[watcher] + named.radius[first_enemy] + 0.2, 10.0)
	_tick(named)
	_check(named.notes.is_empty(), "to で指定していない敵に触れても出ない")
	named.pos[second_enemy] = Vector2(10.0 - named.radius[watcher] - named.radius[second_enemy] - 0.2, 10.0)
	_tick(named)
	var fired := _rows(named, "touch")
	_check(fired.size() == 1 and fired[0][3] == str(second_enemy) and fired[0][8] == "only", "to で指定した相手に触れると出る（%s）" % [fired])


# §2.4・§9 H2-4：比べる組は4096まで。番号の小さい順に打ち切り、警告は1回。
func _touch_limit() -> void:
	var hooks: Array = []
	for i in 16:
		hooks.append({"name": "n%d" % i, "lua": "local x = 1"})
	var rows: Array = [["hk_dummy", 0, 2.5, 2.5, _passive(hooks)]]
	for i in 70:
		rows.append(["hk_dummy", 1, 5.5 + float(i % 20), 6.5 + float(i / 20)])
	for i in 20:
		rows.append(["hk_dummy", 0, 5.5 + float(i), 20.5])
	var squads := rows.size()
	var sim := _battle(rows.map(func(row: Array) -> Array: return row), _types())
	var skill: String = sim.type_ids[sim.utype[_leader(sim, 0)]]
	# 敵 70 を相手に 8人×16 = 128 件の登録（128 × 70 = 8960 組 > 4096）を直接入れる。
	var watchers: Array[int] = []
	for slot in 8:
		watchers.append(_leader(sim, 71 + slot))
	for unit: int in watchers:
		for i in 16:
			sim._hooks.put(unit, "touch", "n%d" % i, skill, unit, 0, 0, Hooks.normalize_params("touch", {"distance": 20.0}))
	sim._hook_rebaseline()
	var first_watcher := watchers[0]
	var last_watcher := watchers[7]
	var recorded_first: Dictionary = sim._hook_prev.get(first_watcher, {}).get("touch", {})
	var recorded_last: Dictionary = sim._hook_prev.get(last_watcher, {}).get("touch", {})
	_check(sim._hook_warned_touch and sim._hook_touch_budget == 0, "4096組で打ち切って警告（残り %d）" % sim._hook_touch_budget)
	_check(recorded_first.size() == 16 and recorded_last.is_empty(), "番号の小さい人から比べ、打ち切られた登録は記録しない（先頭 %d、末尾 %d）" % [recorded_first.size(), recorded_last.size()])
	_check(squads == 91, "（確認）部隊数")


# Lua の watch の条件の欄（§2.2）。
func _lua_watch() -> void:
	var hooks: Array = [{"name": "w", "lua": RECORD}]
	var sim := _battle([["hk_hp", 0, 5.5, 5.5, _passive(hooks)], ["hk_dummy", 1, 24.5, 20.5], ["hk_dummy", 0, 2.5, 20.5]], _types())
	var leader := _leader(sim, 0)
	var foe := _leader(sim, 1)
	var type_number: int = sim.utype[leader]
	var skill: String = sim.type_ids[type_number]
	var lua := HitLua.new()
	var run := func(id: String, body: String) -> Dictionary:
		var problem := lua.compile(id, body)
		if not problem.is_empty():
			return {"problem": problem}
		return lua.evaluate(id, 0.0, sim.tick, [], leader, foe, sim._hit_lua_read, sim._lua_context("hit", {}, type_number))
	var result: Dictionary = run.call("a1", "watch(%d, \"体力が○％を切った\", \"w\", {percent = 30, times = 2})" % leader)
	var first_row: Array = result.get("watches", [[]])[0]
	_check(first_row.size() == 7 and first_row[2] == "hp_below" and first_row[6].size() == 1 and int(first_row[6].percent) == 30, "percent を要求に入れる（%s／%s）" % [result.get("watches"), result.get("problem")])
	sim._apply_watch_requests(result.watches, leader, type_number)
	var row: Dictionary = sim._hooks.list[sim._hooks.find(leader, skill, "w")]
	_check(row.on == "hp_below" and row.params == {"percent": 30} and row.times_left == 2, "登録に params が入る（%s）" % [row])
	result = run.call("a2", "watch(%d, \"touch\", \"w\", {distance = 1.5, side = \"both\"})\nwatch(%d, \"area_enter\", \"w\", {area = \"門\"})" % [leader, foe])
	_check(result.get("watches") == [["watch", leader, "touch", "w", 1, 0.0, {"distance": 1.5, "side": "both"}],
		["watch", foe, "area_enter", "w", 1, 0.0, {"area": "門"}]], "touch・area の条件（%s／%s）" % [result.get("watches"), result.get("problem")])
	result = run.call("a3", "watch(%d, \"fallen\", \"w\")" % leader)
	_check(result.get("watches") == [["watch", leader, "fallen", "w", 1, 0.0]], "条件の無い合図は今までと同じ6つ組")
	var cases := [
		["watch(%d, \"hp_below\", \"w\")" % leader, "percent"],
		["watch(%d, \"hp_below\", \"w\", {percent = 100})" % leader, "percent"],
		["watch(%d, \"hp_below\", \"w\", {percent = 30, status = \"x\"})" % leader, "知らない欄"],
		["watch(%d, \"fallen\", \"w\", {percent = 30})" % leader, "知らない欄"],
		["watch(%d, \"area_enter\", \"w\")" % leader, "area"],
		["watch(%d, \"touch\", \"w\", {distance = 21})" % leader, "distance"],
		["watch(%d, \"touch\", \"w\", {to = 1, origin = \"a\"})" % leader, "1つまで"],
		["watch(%d, \"touch\", \"w\", {to = 1, side = \"ally\"})" % leader, "side"],
		["watch(%d, \"touch\", \"w\", {side = \"x\"})" % leader, "side"],
		["watch(%d, \"status_added\", \"w\", {status = \"\"})" % leader, "status"],
	]
	for i in cases.size():
		var bad: Dictionary = run.call("b%d" % i, cases[i][0])
		_check(String(bad.get("problem", "")).contains(cases[i][1]) and not bad.has("watches"), "エラー（%s）：%s" % [cases[i][1], bad.get("problem")])
	# 本物の Lua から付けた見張りが、次の刻みから様子を見る
	var live := _battle([["hk_archer", 0, 5.5, 5.5, _passive([{"name": "w", "lua": RECORD}])], ["hk_dummy", 1, 8.5, 5.5], ["hk_dummy", 0, 2.5, 20.5],
		["hk_dummy", 1, 24.5, 20.5]], _types({"hk_archer": _types().hk_archer.merged({"on_hit_lua": "watch(hit_target(), \"status_added\", \"w\", {status = \"blind\", times = 0})",
		"hooks": [{"name": "w", "lua": RECORD}]}, true)}))
	for i in 120:
		live.step()
	var armed: Array = live._hooks.list.filter(func(r: Dictionary) -> bool: return r.on == "status_added")
	_check(armed.size() == 1 and armed[0].params == {"status": "blind"}, "命中時の Lua の watch が条件の欄つきで付く（%s）" % [armed])
	var target := _leader(live, 1)
	live.native.apply_effect(target, live.effect_ids.find("blind"), 1)
	live.step()
	var fired := _rows(live, "status_added")
	_check(fired.size() == 1 and fired[0][2] == str(target) and fired[0][5] == "blind" and fired[0][6] == str(_leader(live, 0)),
		"次の刻みから効く：見張る人は watch した弓（%s）" % [fired])


# §3.3・§9 H2-5：巻き戻し・途中保存の読み込みの直後に、もう満たしている様子の合図が誤って出ない。
func _rewind_and_load() -> void:
	# 巻き戻し：保存の時に体力20％だった人は、戻った後に「切った」を出さない。
	var hooks: Array = [{"on": "hp_below", "percent": 30, "lua": RECORD}]
	var keeper_skill := _passive(hooks)
	var units := _types({"hk_archer": _types().hk_archer.merged({"hp": 300, "on_hit_lua": "rewind_save()"}, true)})
	var rows := [["hk_archer", 0, 5.5, 5.5], ["hk_dummy", 1, 8.5, 5.5], ["hk_hp", 0, 2.5, 20.5, keeper_skill], ["hk_dummy", 1, 24.5, 20.5]]
	var sim := _battle(rows, units)
	var archer := _leader(sim, 0)
	var keeper := _leader(sim, 2)
	var max_hp := float(sim.max_hp[keeper])
	sim.native.adjust_unit_hp(keeper, -max_hp * 0.8)
	sim.step()
	var first := _rows(sim, "hp_below").size()
	var guard := 0
	while (sim._rewind == null or not sim._rewind.saves.has(archer)) and guard < 300:
		sim.step()
		guard += 1
	if not _check(first == 1 and sim._rewind != null and sim._rewind.saves.has(archer), "体力を減らして1回出て、巻き戻しの保存が付いた（%d 回）" % first):
		return
	var saved_tick := int(sim._rewind.saves[archer].native_tick)
	sim.native.adjust_unit_hp(keeper, max_hp * 0.8)
	for i in 5:
		sim.step()
	sim.native.adjust_unit_hp(archer, -1e7)
	sim.step()
	if not _check(sim.native_tick == saved_tick and sim.alive[archer] == 1, "弓が倒れて保存の時へ戻った（刻み %d／保存 %d）" % [sim.native_tick, saved_tick]):
		return
	for i in 5:
		sim.step()
	_check(_rows(sim, "hp_below").size() == 1 and float(sim.hp[keeper]) < max_hp * 0.3, "戻った後に、もう切っている体力で「切った」が誤って出ない（%d 回）" % _rows(sim, "hp_below").size())
	# 途中保存：読み込んだ直後に出ず、続けて遊んだときと同じ刻みに同じ順で動く。
	var plain := _stand([{"on": "hp_below", "percent": 30, "lua": RECORD}, {"on": "status_added", "lua": RECORD},
		{"on": "area_enter", "area": "zone", "lua": RECORD}], {"zone": Rect2i(Vector2i(10, 10), Vector2i(3, 3))})
	if not _check(plain.prepare_checkpoint(), "途中保存の準備"):
		return
	var leader := _leader(plain, 0)
	plain.native.adjust_unit_hp(leader, -float(plain.max_hp[leader]) * 0.8)
	plain.native.apply_effect(leader, plain.effect_ids.find("blind"), 1)
	plain.step()
	plain.step()
	var before := plain.notes.size()
	var bytes := plain.capture_checkpoint()
	var loaded := _stand([{"on": "hp_below", "percent": 30, "lua": RECORD}, {"on": "status_added", "lua": RECORD},
		{"on": "area_enter", "area": "zone", "lua": RECORD}], {"zone": Rect2i(Vector2i(10, 10), Vector2i(3, 3))})
	if not _check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes), "読み込めた（%s）" % loaded.checkpoint_problem):
		return
	loaded.notes.clear()
	plain.notes.clear()
	for i in 3:
		plain.step()
		loaded.step()
	_check(before > 0 and plain.notes.is_empty() and loaded.notes.is_empty(), "読み込んだ直後に、もう満たしている様子の合図は出ない（%d／%d）" % [plain.notes.size(), loaded.notes.size()])
	loaded.native.apply_effect(leader, loaded.effect_ids.find("slow"), 1)
	plain.native.apply_effect(leader, plain.effect_ids.find("slow"), 1)
	plain.step()
	loaded.step()
	_check(plain.notes.size() == 1 and loaded.notes == plain.notes, "その後に起きた変化は、続けた戦闘と同じ刻みに出る（%d／%d）" % [plain.notes.size(), loaded.notes.size()])
	# watch つきの保存：params が往復する。壊れた params は拒否。
	var watched := _stand([{"name": "w", "lua": RECORD}])
	var holder := _leader(watched, 0)
	var type_number: int = watched.utype[holder]
	watched.prepare_checkpoint()
	watched._apply_watch_requests([["watch", holder, "touch", "w", 3, 0.0, {"distance": 2.0, "side": "ally"}]], holder, type_number)
	var saved := watched.capture_checkpoint()
	var state: Dictionary = bytes_to_var(saved.slice(0, saved.size() - 32))
	_check(state.version == 9 and state.hooks[0].params == {"distance": 2.0, "side": "ally"}, "params が保存に入る（版 %d）" % state.version)
	var copy := _stand([{"name": "w", "lua": RECORD}])
	copy.prepare_checkpoint()
	_check(copy.restore_checkpoint(saved) and copy._hooks.list == watched._hooks.list, "params が往復する（%s）" % copy.checkpoint_problem)
	var bad_params := [{"distance": 99.0, "side": "ally"}, {"side": "x"}, {"distance": 2.0}, {"distance": 2.0, "side": "ally", "area": "a"},
		{"distance": 2.0, "to": 1, "side": "ally"}]
	for params: Dictionary in bad_params:
		var damaged: Dictionary = state.duplicate(true)
		damaged.hooks[0].params = params
		var raw := var_to_bytes(damaged)
		raw.append_array(Sim._checkpoint_hash(raw))
		var other := _stand([{"name": "w", "lua": RECORD}])
		other.prepare_checkpoint()
		_check(not other.restore_checkpoint(raw) and other._hooks.is_idle(), "壊れた条件の欄 %s は拒否" % [params])


func _origin_of() -> void:
	var sim := _battle([["hk_dummy", 0, 5.5, 5.5], ["hk_dummy", 1, 8.5, 5.5]], _types(), {}, ["alpha", "beta"])
	_check(sim.origin_of(0) == "alpha" and sim.origin_of(1) == "beta" and sim.origin_of(-1) == "" and sim.origin_of(9999) == "",
		"origin_of：隊長は人材 ID、範囲外は空")
