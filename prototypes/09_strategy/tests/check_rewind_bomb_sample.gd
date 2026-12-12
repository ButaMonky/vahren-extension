# 見本の技「時戻しの爆弾」（#1468 段階E1、docs/codex/tasks/BATTLE-REWIND-PARTS.md §6・§8 E1）を、
#   作者の技の流れのとおりに画面なしで1本通す。見本の作品の b04_rewind_bomb をそのまま使い、戦場は試験の中で作る（見本の人材は変えない）。
#   憑りつく（保存の持ち主＝味方、使い手＝隊長、隊長は封印）→ 味方が倒れる → 戻る直前の Lua で敵に印・封印を外す → 時が戻る
#   → 戻った直後に「爆弾の印」が見える → 前に倒れた時刻に 120 のダメージ → 1戦闘1回 → 途中保存から再開しても同じ → 作者向けの一覧。
# 使い方：godot --headless --path . --script res://tests/check_rewind_bomb_sample.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const Reference := preload("res://scripts/strategy/lua_author_reference.gd")
const SAMPLE := "res://data/strategy/b04_skill_sample/scenario.json"
const SKILL_ID := "b04_rewind_bomb"
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const EV_BUFF := 6
const BOMB := 120.0

var passed := 0
var failed := 0
var data := {}
var effects := {}
var scenario := {}
var skill := {}


func _initialize() -> void:
	scenario = Loader.load_json(SAMPLE)
	skill = scenario.get("battle_skills", {}).get(SKILL_ID, {})
	if _check(ClassDB.class_has_method("BattleNative", "set_unit_skill_sealed") and ClassDB.class_exists("LuaAPI")
			and ClassDB.class_has_method("BattleNative", "adjust_unit_hp"), "戦闘コアに封印・体力の変更（段階A）と Lua がある") \
			and _check(not skill.is_empty(), "見本の作品に %s がある" % SKILL_ID):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		effects.merge((scenario.get("effect_defs", {}) as Dictionary).duplicate(true), true)
		_sample_data()
		_flow()
		_reference()
	print("時戻しの爆弾　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗：", message)
	return ok


# 見本のデータ（§6）：技は補助の技として正しく、状態2つがあり、人材には付けていない。
func _sample_data() -> void:
	_check(Skill.valid(skill, effects) and skill.kind == "ally_buff" and skill.status == "b04_possessed",
		"時戻しの爆弾は正しい補助の技で、かけると憑りつきの状態")
	_check(effects.has("b04_possessed") and effects.has("b04_bomb_mark"), "見本に憑りつき・爆弾の印の状態がある")
	_check(skill.has("on_hit_lua") and skill.has("rewind_lua") and skill.has("timer_lua"), "かけたとき・戻る直前・印の Lua の3本がある")
	var used := false
	for person: Dictionary in scenario.get("persons", []):
		if String(person.get("battle_skill", "")) == SKILL_ID:
			used = true
	_check(not used, "見本の人材には付けていない（今の見本の編成のまま）")


func _types() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	var still := {"atk": 0, "speed": 0.0}
	units["rb_caster"] = data.units.soldier.merged(still.merged({"name": "使い手", "hp": 1000}), true)
	units["rb_ally"] = data.units.soldier.merged(still.merged({"name": "味方", "hp": 1000}), true)
	units["rb_foe"] = data.units.soldier.merged(still.merged({"name": "敵", "hp": 100}), true)
	units["rb_tough"] = data.units.soldier.merged(still.merged({"name": "硬い敵", "hp": 300}), true)
	units["rb_guard"] = data.units.soldier.merged(still.merged({"name": "遠くの見張り", "hp": 100000}), true)
	return units


# 0 隊長（時戻しの爆弾）、1・2 味方、3・4 敵（体力100）、5 硬い敵（体力300）は味方のまわり（半径4の中）、
#   6 は遠くの見張り（印が付かず、勝敗も決まらないため）。全員その場に留まり、攻撃は届かない。経験値は有効。
func _battle() -> Sim:
	var rows := [["rb_caster", 0, 5.5, 11.5, skill], ["rb_ally", 0, 9.5, 10.5], ["rb_ally", 0, 9.5, 12.5],
		["rb_foe", 1, 12.5, 10.5], ["rb_foe", 1, 12.5, 12.5], ["rb_tough", 1, 12.5, 11.5], ["rb_guard", 1, 25.5, 20.5]]
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var squads: Array = []
	var owners: Array = []
	for i in rows.size():
		var row: Array = rows[i]
		var squad := {"team": row[1], "leader": row[0], "x": row[2], "y": row[3], "facing": [1, 0], "hold": true, "troops": []}
		if row.size() > 4:
			squad["leader_skill"] = row[4]
		squads.append(squad)
		owners.append("rb_person_%d" % i)
	var stage := {"_owners": owners, "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL),
		"_growth_on": true}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var sim := Sim.new()
	sim.setup(map, stage, _types(), rules, 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


func _has_status(sim: Sim, unit: int, effect: String) -> bool:
	return sim._hit_lua_read("unit_has_status", unit, effect) == true


# 印の時刻（無ければ -1）。
func _timer_at(sim: Sim, unit: int, label: String) -> int:
	var index := sim._timers.find(unit, label)
	return int(sim._timers.list[index].at) if index >= 0 else -1


# 1刻み進め、その刻みに使い手が補助の技を出した回数を返す。
func _step_buffs(sim: Sim, caster: int) -> int:
	sim.step()
	var count := 0
	var ev: PackedFloat32Array = sim.native.get_events()
	for k in range(0, ev.size(), 5):
		if int(ev[k]) == EV_BUFF and int(ev[k + 1]) == caster:
			count += 1
	return count


func _kills(sim: Sim, unit: int) -> float:
	return float(sim.growth.units[unit].by.get("kill", 0.0))


# 作者の技の流れ（§8 E1 の 1〜6）。
func _flow() -> void:
	var sim := _battle()
	if not _check(sim.prepare_checkpoint() and sim._rewind != null, "見本の技があると保存の係を作り、途中保存の準備もできる"):
		return
	var caster := _leader(sim, 0)
	var allies := [_leader(sim, 1), _leader(sim, 2)]
	var near := [_leader(sim, 3), _leader(sim, 4), _leader(sim, 5)]
	var tough := _leader(sim, 5)
	var guard := _leader(sim, 6)
	# 1. 技を使うと味方の1人に憑りつき、持ち主はその味方・使い手は隊長、隊長は封じられる。
	while not sim._rewind.saves.has(caster) and sim.native_tick < 300 and sim.winner == -1:
		sim.step()
	if not _check(sim._rewind.saves.has(caster), "隊長が技を使い、保存ができる（刻み %d）" % sim.native_tick):
		return
	var saved: Dictionary = sim._rewind.saves[caster]
	var holder := int(saved.holder)
	var other: int = allies[1] if holder == allies[0] else allies[0]
	var saved_tick := int(saved.native_tick)
	_check(allies.has(holder) and int(saved.caster) == caster and sim.rewind_holder(caster) == holder,
		"保存の持ち主は味方の1人（%d）、使い手は隊長" % holder)
	_check(_has_status(sim, holder, "b04_possessed") and not _has_status(sim, other, "b04_possessed"),
		"選ばれた味方だけに憑りつきの状態がかかる")
	_check(sim.skill_sealed(caster) and sim._skill_seals.size() == 1, "隊長は封じられる")
	var sealed_buffs := 0
	for i in 120:
		sealed_buffs += _step_buffs(sim, caster)
	_check(sealed_buffs == 0 and sim.skill_sealed(caster), "封じられた隊長は、以後技を出さない")
	_check(sim._timers.is_empty(), "倒れる前は印は付いていない")
	# 2. 味方が刻み F に倒れる → 同じ刻みの最後に戻る直前の Lua → 保存の刻み S へ戻る。
	var fallen_tick := sim.native_tick + 1
	sim.native.adjust_unit_hp(holder, -10000000.0)
	sim.view_events.clear()
	sim.step()
	var rewinds := sim.view_events.filter(func(ev: Dictionary) -> bool: return ev.type == "rewind")
	if not _check(rewinds.size() == 1 and sim.native_tick == saved_tick and int(rewinds[0].holder) == holder,
			"味方が倒れた刻みの最後に、保存の刻み %d へ1回戻る（今 %d、%s）" % [saved_tick, sim.native_tick, rewinds]):
		return
	_check(sim.alive[holder] == 1 and not sim.skill_sealed(caster) and sim._skill_seals.is_empty(),
		"味方は生き返り、隊長の封印は外れている")
	var marked := true
	for foe: int in near:
		marked = marked and _timer_at(sim, foe, "show") == saved_tick + 1 and _timer_at(sim, foe, "boom") == fallen_tick
	_check(marked and sim._timers.size() == 6 and _timer_at(sim, guard, "boom") == -1,
		"まわり（半径4）の敵3人に印が2つずつ（戻った直後・倒れた刻み %d）、遠くの敵には付かない" % fallen_tick)
	# 3. S+1 の刻みに敵へ「爆弾の印」の状態がかかる。
	sim.step()
	var shown := true
	for foe: int in near:
		shown = shown and _has_status(sim, foe, "b04_bomb_mark") and _timer_at(sim, foe, "show") == -1
	_check(shown and not _has_status(sim, guard, "b04_bomb_mark") and sim._timers.size() == 3,
		"戻った次の刻みに、印の敵へ爆弾の印の状態が見える")
	_check(sim._hit_lua_read("timer_left", tough, "boom") == fallen_tick - sim.native_tick, "残りの刻みを timer_left で読める")
	# 6 の準備：F より前の途中保存。
	var bytes := sim.capture_checkpoint()
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32)) if bytes.size() > 32 else {}
	_check(int(state.get("version", 0)) == 8 and (state.get("timers", []) as Array).size() == 3,
		"F より前の途中保存は版8で、印3つが入る")
	var resumed_at := sim.native_tick
	# 5 前半：戻った後、隊長は技を使っても保存できず、封印もされない。
	var later_buffs := 0
	var ever_sealed := false
	while sim.native_tick < fallen_tick - 1:
		later_buffs += _step_buffs(sim, caster)
		ever_sealed = ever_sealed or sim.skill_sealed(caster)
	_check(later_buffs > 0 and not ever_sealed and not sim.rewind_saved(caster) and not sim.rewind_can_save(caster, holder),
		"戻った後、隊長は技を使う（%d回）が、保存はできず封印もされない（1戦闘1回）" % later_buffs)
	var before_hp := []
	for foe: int in near:
		before_hp.append(sim.hp[foe])
	_check(before_hp == [100.0, 100.0, 300.0] and _kills(sim, caster) == 0.0, "爆発の前の刻みでは敵は無傷（%s）" % [before_hp])
	# 4. C++ の刻みが F に来たとき、印の敵それぞれに 120 のダメージ。撃破の経験値は隊長へ。
	sim.step()
	_check(sim.native_tick == fallen_tick and sim.alive[near[0]] == 0 and sim.alive[near[1]] == 0
		and is_equal_approx(sim.hp[tough], 300.0 - BOMB) and is_equal_approx(sim.hp[guard], 100000.0),
		"前に倒れた刻み %d に、印の敵それぞれへ %d のダメージ（硬い敵の残り %s）" % [fallen_tick, int(BOMB), sim.hp[tough]])
	_check(not _has_status(sim, tough, "b04_bomb_mark") and sim._timers.is_empty(), "爆発すると状態は外れ、印は残っていない")
	_check(_kills(sim, caster) > 0.0, "倒した敵の撃破の経験値は隊長に入る（%s）" % [sim.growth.units[caster].by])
	for i in 30:
		sim.step()
	_check(is_equal_approx(sim.hp[tough], 300.0 - BOMB) and sim.winner == -1, "爆発は1回だけ")
	# 5 後半：味方がもう一度倒れても戻らない。
	sim.native.adjust_unit_hp(holder, -10000000.0)
	sim.view_events.clear()
	var before_tick := sim.native_tick
	sim.step()
	var again := sim.view_events.filter(func(ev: Dictionary) -> bool: return ev.type == "rewind")
	_check(again.is_empty() and sim.native_tick == before_tick + 1 and sim.alive[holder] == 0, "味方がもう一度倒れても戻らない")
	_resume(bytes, resumed_at, fallen_tick, near, tough, guard, caster)


# 6. 同じ流れを F より前の途中保存から再開しても、F で同じ敵に1回だけ爆発する。
func _resume(bytes: PackedByteArray, resumed_at: int, fallen_tick: int, near: Array, tough: int, guard: int, caster: int) -> void:
	var loaded := _battle()
	if not _check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes) and loaded.native_tick == resumed_at
			and loaded._timers.size() == 3, "途中保存から再開すると印3つが戻る（%s）" % loaded.checkpoint_problem):
		return
	while loaded.native_tick < fallen_tick - 1:
		loaded.step()
	var whole := true
	for foe: int in near:
		whole = whole and loaded.alive[foe] == 1
	_check(whole and loaded._timers.size() == 3, "再開した後も F の前は爆発しない")
	loaded.step()
	_check(loaded.native_tick == fallen_tick and loaded.alive[near[0]] == 0 and loaded.alive[near[1]] == 0
		and is_equal_approx(loaded.hp[tough], 300.0 - BOMB) and is_equal_approx(loaded.hp[guard], 100000.0)
		and loaded._timers.is_empty(), "再開しても F で同じ敵に爆発する")
	_check(_kills(loaded, caster) > 0.0, "再開した戦闘でも撃破の経験値は隊長に入る")
	for i in 30:
		loaded.step()
	_check(is_equal_approx(loaded.hp[tough], 300.0 - BOMB), "再開した戦闘でも爆発は1回だけ")


# 7. 作者向けの一覧に §6 の関数と組み合わせの例が載り、例の本文が組み立てられる。組み合わせの例は見本の本文と同じ。
func _reference() -> void:
	_check(Reference.CONTEXTS.get("rewind") == "戻る直前" and Reference.CONTEXTS.get("timer") == "時限の印",
		"一覧の場所に「戻る直前」「時限の印」がある")
	var wanted := {
		"hit": ["rewind_save(", "rewind_saved(", "timer_set(", "timer_set_after(", "timer_clear(", "timer_left(", "timer_now(",
			"skill_seal(", "skill_unseal(", "skill_sealed(", "unit_damage(", "unit_heal("],
		"rewind": ["rewind_holder(", "rewind_caster(", "rewind_fallen_tick(", "rewind_to_tick(", "select_units{base = \"unit\""],
		"timer": ["timer_unit(", "timer_source(", "timer_name("],
	}
	var hit := HitLua.new()
	var missing := []
	for place: String in wanted:
		for head: String in wanted[place]:
			var found := false
			for entry: Array in Reference.EXAMPLES:
				if entry[0] == place and String(entry[1]).begins_with(head):
					found = hit.compile(head, entry[3]).is_empty()
			if not found:
				missing.append("%s:%s" % [place, head])
	_check(missing.is_empty(), "一覧に §6 の関数が載り、例を組み立てられる %s" % [missing])
	var bad := []
	for entry: Array in Reference.EXAMPLES:
		if entry[0] in ["hit", "rewind", "timer"] and not hit.compile(entry[1], entry[3]).is_empty():
			bad.append(entry[1])
	_check(bad.is_empty(), "命中時・戻る直前・時限の印の例はどれも組み立てられる %s" % [bad])
	var combos := {"hit": "on_hit_lua", "rewind": "rewind_lua", "timer": "timer_lua"}
	for place: String in combos:
		var same := false
		for entry: Array in Reference.EXAMPLES:
			if entry[0] == place and String(entry[1]).begins_with("時戻しの爆弾"):
				same = entry[3] == skill.get(combos[place])
		_check(same, "組み合わせの例（%s）は見本の %s と同じ本文" % [place, combos[place]])
	var notes := {"rewind_holder(": "使われません", "skill_seal(": "通常の近接攻撃"}
	for head: String in notes:
		var noted := false
		for entry: Array in Reference.EXAMPLES:
			if String(entry[1]).begins_with(head) and String(entry[2]).contains(notes[head]):
				noted = true
		_check(noted, "%s) の説明に「%s」がある" % [head, notes[head]])
