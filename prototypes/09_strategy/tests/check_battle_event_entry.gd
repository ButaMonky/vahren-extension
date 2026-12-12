# 戦闘のイベントの入口（#1603 段階 H4、docs/codex/tasks/BATTLE-HOOKS.md §4・§6・§9 H4 の 1〜3）を、画面なしで確かめる。
#   合図の Lua の battle_event("名前")・battle_event_requested・battle_event_waiting・finish_battle_event・auto_finish_battle_events・
#   合図「イベントが終わった」（event_done）・待っている間は step が進まない・勝敗が決まった刻みの要求は捨てる・
#   巻き戻しで要求は消えない・途中保存（版9の battle_events）。
# 使い方：godot --headless --path . --script res://tests/check_battle_event_entry.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const Hooks := preload("res://scripts/battle_hooks.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
# 合図の Lua の記録：exp_earned_by(0, "H|...") の文字を戦闘側で拾う（Lua の中に記録の関数は置かないため）。
const RECORD := "exp_earned_by(0, \"H|\" .. hook_on() .. \"|\" .. hook_unit() .. \"|\" .. tostring(hook_detail()) .. \"|\" .. hook_name())\n"
const REQUEST := "battle_event(\"真の姿\")\n"


class RecordingSim extends "res://scripts/battle_sim.gd":
	var notes: Array = []
	var requested: Array = []
	var rewind_trigger := -1       # この C++ の刻みの合図の処理の後に、要求を足して使い手を倒す（巻き戻しの試験用）
	var rewind_caster := -1

	func _init() -> void:
		battle_event_requested.connect(_on_requested)

	func _on_requested(request: Dictionary) -> void:
		requested.append(request)

	func _hit_lua_read(what: Variant, unit_value: Variant, extra: Variant) -> Variant:
		if String(what) == "exp_earned" and extra is String and String(extra).begins_with("H|"):
			notes.append([native_tick, String(extra)])
			return 0.0
		return super(what, unit_value, extra)

	func _fire_hooks(ev: PackedFloat32Array, units_before: int) -> void:
		super(ev, units_before)
		if rewind_trigger >= 0 and native_tick == rewind_trigger:
			rewind_trigger = -1
			_battle_event_new.append({"name": "戻る前", "unit": rewind_caster, "watcher": rewind_caster,
				"skill": type_ids[utype[rewind_caster]], "origin": "", "tick": tick})
			_commit_battle_events()
			native.adjust_unit_hp(rewind_caster, -1e7)
			alive[rewind_caster] = 0   # この刻みの最後の巻き戻しの判定は、読み込み済みの生死を見る
			hp[rewind_caster] = 0.0


var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "capture_checkpoint") and ClassDB.class_exists("LuaAPI"),
			"戦闘コアに途中保存と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		_request_and_wait()
		_auto_finish()
		_lua_errors()
		_event_filter()
		_limits_and_winner()
		_rewind()
		_checkpoint()
		_checkpoint_other_route()
		_params()
	print("戦闘のイベントの入口　成功 %d、失敗 %d" % [passed, failed])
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
	units["hk_archer"] = data.units.archer.merged({"name": "合図の弓", "hp": 1000, "speed": 0.0, "atk": 30,
		"homing_shot": {"speed": 3.0, "distance": 8.0}}, true)
	units.merge(extra, true)
	return units


func _battle(rows: Array, units: Dictionary, sim: Sim = null, stage_extra := {}) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var squads: Array = []
	var owners: Array = []
	for i in rows.size():
		var row: Array = rows[i]
		var squad := {"team": row[1], "leader": row[0], "x": row[2], "y": row[3], "facing": [1, 0], "hold": true, "troops": []}
		if row.size() > 4 and not (row[4] as Dictionary).is_empty():
			squad["leader_skill"] = (row[4] as Dictionary).duplicate(true)
		squads.append(squad)
		owners.append("ev_person_%d" % i)
	var stage := {"_owners": owners, "_attack_team": 0, "squads": squads, "_growth_on": true,
		"_growth_rules": Growth.rules_with(NO_LEVEL)}
	stage.merge(stage_extra, true)
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	if sim == null:
		sim = RecordingSim.new()
	sim.setup(map, stage, units, rules, 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 弓（0）が的（1）を撃つ戦場。的は target_skill（常に効く技）を持つ。2・3 は勝敗が決まらないための遠くの見張り。
func _duel(target_skill: Dictionary, auto_finish := false) -> RecordingSim:
	var rows := [["hk_archer", 0, 5.5, 5.5], ["hk_dummy", 1, 8.5, 5.5, target_skill], ["hk_dummy", 0, 2.5, 20.5],
		["hk_dummy", 1, 24.5, 20.5]]
	var sim := _battle(rows, _types()) as RecordingSim
	sim.auto_finish_battle_events = auto_finish
	return sim


func _passive(hooks: Array) -> Dictionary:
	return {"name": "真の姿の合図", "kind": "passive", "hooks": hooks}


func _leader(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


func _steps(sim: Sim, count: int) -> void:
	for i in count:
		sim.step()


# 要求が出るまで進める。出たら true。
func _until_waiting(sim: Sim, limit := 400) -> bool:
	var guard := 0
	while sim.battle_event_waiting().is_empty() and guard < limit and sim.winner == -1:
		sim.step()
		guard += 1
	return not sim.battle_event_waiting().is_empty()


func _notes(sim: RecordingSim, on: String) -> Array:
	var rows: Array = []
	for note: Array in sim.notes:
		var fields := String(note[1]).split("|")
		if fields[1] == on:
			rows.append([int(note[0]), fields[2], fields[3], fields[4]])
	return rows


# 攻撃を受けたら1回だけ battle_event を要求し、終わったら記録する技。
func _skill() -> Dictionary:
	return _passive([{"on": "攻撃を受けた", "times": 1, "lua": REQUEST}, {"on": "イベントが終わった", "lua": RECORD}])


# §9 H4-1・H4-2：要求が出て止まる・待っている間は進まない・終わると次の刻みに「イベントが終わった」。
func _request_and_wait() -> void:
	var sim := _duel(_skill())
	var dummy := _leader(sim, 1)
	if not _check(_until_waiting(sim), "攻撃を受けると要求が出る"):
		return
	var waiting := sim.battle_event_waiting()
	_check(sim.requested.size() == 1 and sim.requested[0] == waiting and waiting.name == "真の姿" and waiting.unit == dummy
		and waiting.watcher == dummy and waiting.seq == 0 and String(waiting.skill) == sim.type_ids[sim.utype[dummy]]
		and waiting.has("origin") and waiting.has("tick"), "要求は1回知らされ、名前・誰に・見張る人・技・通し番号が入る（%s）" % [waiting])
	var held := sim.native_tick
	var story := sim.tick
	_steps(sim, 10)
	_check(sim.native_tick == held and sim.tick == story, "待っている間の step() は刻みを進めない")
	_check(sim.requested.size() == 1, "待っている間に知らせ直さない")
	_check(_notes(sim, "event_done").is_empty(), "終わるまで「イベントが終わった」は出ない")
	_check(not sim.finish_battle_event(99), "無い番号を終えると false")
	_check(sim.finish_battle_event(0) and sim.battle_event_waiting().is_empty(), "finish_battle_event で終わる")
	_check(not sim.finish_battle_event(0), "同じ要求は2回終えられない")
	var before := sim.native_tick
	sim.step()
	var done := _notes(sim, "event_done")
	_check(sim.native_tick == before + 1 and done.size() == 1 and done[0][0] == sim.native_tick and int(done[0][1]) == dummy
		and done[0][2] == "真の姿", "終わった次の刻みに「イベントが終わった」が要求した人に1回（%s）" % [done])
	_steps(sim, 60)
	_check(_notes(sim, "event_done").size() == 1 and sim.requested.size() == 1, "回数1の合図なので、その後は要求も合図も出ない")


# §9 H4-1：auto_finish_battle_events が真なら止まらずに進み、次の刻みに合図が出る。
func _auto_finish() -> void:
	var sim := _duel(_skill(), true)
	var dummy := _leader(sim, 1)
	var guard := 0
	while sim.requested.is_empty() and guard < 400:
		sim.step()
		guard += 1
	var at := sim.native_tick
	_check(sim.requested.size() == 1 and sim.battle_event_waiting().is_empty(), "自動で終える設定では要求を知らせた後すぐ終える")
	sim.step()
	var done := _notes(sim, "event_done")
	_check(sim.native_tick == at + 1 and done.size() == 1 and done[0][0] == at + 1 and int(done[0][1]) == dummy,
		"自動の戦闘でも止まらず、次の刻みに「イベントが終わった」（%s）" % [done])
	_steps(sim, 100)
	_check(sim.native_tick == at + 101, "自動の戦闘はそのまま進み続ける")
	var plain := RecordingSim.new()
	_check(plain.auto_finish_battle_events, "既定は自動で終える（画面の無い戦闘・おまかせ・戦略の自動戦闘を止めない）")


# battle_event の誤り：合図の Lua の外・2回・名前の長さ。誤りのときは要求を作らず戦闘は止まらない。
func _lua_errors() -> void:
	var cases := {
		"2回": _passive([{"on": "攻撃を受けた", "lua": "battle_event(\"a\")\nbattle_event(\"b\")\n"}]),
		"空の名前": _passive([{"on": "攻撃を受けた", "lua": "battle_event(\"\")\n"}]),
		"65バイトの名前": _passive([{"on": "攻撃を受けた", "lua": "battle_event(\"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa\")\n"}]),
		"文字でない名前": _passive([{"on": "攻撃を受けた", "lua": "battle_event(5)\n"}]),
	}
	for label: String in cases:
		var sim := _duel(cases[label])
		_steps(sim, 120)
		_check(sim.battle_event_waiting().is_empty() and sim.requested.is_empty() and sim.native_tick == 120,
			"battle_event の誤り（%s）は要求を作らず戦闘も止まらない" % label)
	# 合図の Lua の外（命中時の Lua）には置かない。
	var units := _types({"hk_archer": _types().hk_archer.merged({"on_hit_lua": "battle_event(\"x\")",
		"hooks": [{"name": "keep", "lua": "local x = 1"}]}, true)})
	var rows := [["hk_archer", 0, 5.5, 5.5], ["hk_dummy", 1, 8.5, 5.5], ["hk_dummy", 0, 2.5, 20.5], ["hk_dummy", 1, 24.5, 20.5]]
	var outside := _battle(rows, units) as RecordingSim
	outside.auto_finish_battle_events = false
	_steps(outside, 120)
	_check(outside.requested.is_empty() and outside.native_tick == 120, "命中時の Lua の battle_event は使えず、戦闘は止まらない")


# 合図「イベントが終わった」の条件の欄 event：watch でも技の欄でも、名前が合うものだけ動く。
func _event_filter() -> void:
	var hooks: Array = [
		{"on": "攻撃を受けた", "times": 1, "lua": REQUEST + "watch(hook_unit(), \"イベントが終わった\", \"hit\", {event = \"真の姿\"})\n"
			+ "watch(hook_unit(), \"event_done\", \"miss\", {event = \"別のイベント\"})\n"
			+ "watch(hook_unit(), \"イベントが終わった\", \"any\")\n"},
		{"name": "hit", "lua": RECORD}, {"name": "miss", "lua": RECORD}, {"name": "any", "lua": RECORD},
		{"on": "イベントが終わった", "event": "真の姿", "lua": RECORD}, {"on": "イベントが終わった", "event": "別のイベント", "lua": RECORD}]
	var sim := _duel(_passive(hooks))
	if not _check(_until_waiting(sim), "（条件の欄の試験）要求が出る"):
		return
	_check(sim.finish_battle_event(0), "（条件の欄の試験）終える")
	_steps(sim, 3)
	var names: Array = []
	for row: Array in _notes(sim, "event_done"):
		names.append(row[3])
	var fired := {}
	for note: Array in sim.notes:
		var fields := String(note[1]).split("|")
		fired[fields[1] + "|" + fields[4]] = int(fired.get(fields[1] + "|" + fields[4], 0)) + 1
	# 技の欄の2行は名前が空なので、動いた数で数える（event 条件が合う行だけ）。
	var own_runs := _notes(sim, "event_done").filter(func(row: Array) -> bool: return row[3] == "")
	_check(own_runs.size() == 1, "技の欄の event 条件：名前が合う行だけが動く（%d 回）" % own_runs.size())
	_check(fired.get("event_done|hit", 0) == 1 and fired.get("event_done|any", 0) == 1 and not fired.has("event_done|miss"),
		"watch の event 条件：合う登録と条件なしの登録だけが動く（%s）" % [fired])


# 要求の列は最大16件・勝敗が決まった刻みの要求は捨てる（§12-7）。
func _limits_and_winner() -> void:
	var sim := _duel(_skill())
	var archer := _leader(sim, 0)
	for i in 17:
		sim._battle_event_new.append({"name": "e%d" % i, "unit": archer, "watcher": archer, "skill": sim.type_ids[sim.utype[archer]],
			"origin": "", "tick": 0})
	sim._commit_battle_events()
	var seqs: Array = sim._battle_events.map(func(row: Dictionary) -> int: return int(row.seq))
	_check(sim._battle_events.size() == Hooks.EVENT_LIMIT and seqs == range(16) and sim._battle_event_seq == 16
		and sim.requested.is_empty(), "列は16件まで（超えた分は捨てる）。通し番号は0から順")
	sim._announce_battle_events()
	_check(sim.requested.size() == 16, "知らせるのは step() の最後の _announce で16件")
	var over := _duel(_skill())
	over._battle_event_new.append({"name": "遅れた", "unit": 0, "watcher": 0, "skill": over.type_ids[0], "origin": "", "tick": 0})
	over.winner = 0
	over._commit_battle_events()
	_check(over._battle_events.is_empty() and over._battle_event_new.is_empty(), "勝敗が決まった刻みの要求は捨てられる")
	# 本物の戦闘：待っている間に勝敗は進まない（step が戻る）。
	var waiting := _duel(_skill())
	_until_waiting(waiting)
	var winner_before := waiting.winner
	_steps(waiting, 5)
	_check(waiting.winner == winner_before and waiting.battle_event_waiting().name == "真の姿", "待っている間は勝敗も進まない")


# 巻き戻しで要求は消えない（物語の出来事）。要求を作った刻みの最後に使い手が倒れて戻る。
func _rewind() -> void:
	var hooks: Array = [{"on": "攻撃を受けた", "lua": "local x = 1"}]
	var rows := [["hk_archer", 0, 5.5, 5.5, _passive(hooks)], ["hk_dummy", 1, 8.5, 5.5], ["hk_dummy", 0, 2.5, 20.5], ["hk_dummy", 1, 24.5, 20.5]]
	var units := _types({"hk_archer": _types().hk_archer.merged({"hp": 300, "on_hit_lua": "rewind_save()"}, true)})
	var sim := RecordingSim.new()
	sim.auto_finish_battle_events = false
	_battle(rows, units, sim)
	var archer := _leader(sim, 0)
	var guard := 0
	while (sim._rewind == null or not sim._rewind.saves.has(archer)) and guard < 300:
		sim.step()
		guard += 1
	if not _check(sim._rewind != null and sim._rewind.saves.has(archer), "（巻き戻しの試験）保存が付いた"):
		return
	var saved_tick := int(sim._rewind.saves[archer].native_tick)
	_steps(sim, 20)
	sim.rewind_caster = archer
	sim.rewind_trigger = sim.native_tick + 1
	sim.step()
	_check(sim.native_tick == saved_tick and sim.alive[archer] == 1, "使い手が倒れて保存の時へ戻った（刻み %d／保存 %d）" % [sim.native_tick, saved_tick])
	var waiting := sim.battle_event_waiting()
	_check(waiting.get("name") == "戻る前" and sim.requested.size() == 1, "巻き戻しでも要求は消えない（%s）" % [waiting])
	_check(sim._battle_event_seq == 1 and sim.finish_battle_event(int(waiting.seq)), "戻った後に終えられる")


# §9 H4-3・§6：待っている間に保存→読み込むと同じ要求をもう一度知らせ、終えると同じに進む。壊れた欄は拒否。
func _checkpoint() -> void:
	var skill := _skill()
	var plain := _duel(skill)
	var sim := _duel(skill)
	if not _check(plain.prepare_checkpoint() and sim.prepare_checkpoint(), "途中保存の準備"):
		return
	_steps(plain, 30)
	var plain_bytes := plain.capture_checkpoint()
	var plain_state: Dictionary = bytes_to_var(plain_bytes.slice(0, plain_bytes.size() - 32))
	_check(not plain_state.has("battle_events") and not plain_state.has("battle_event_seq"), "要求が無い戦闘は battle_events を入れない（版 %d）" % plain_state.version)
	if not _check(_until_waiting(sim), "（保存の試験）要求が出る"):
		return
	var bytes := sim.capture_checkpoint()
	var state: Dictionary = bytes_to_var(bytes.slice(0, bytes.size() - 32))
	_check(state.version == 9 and state.battle_events.size() == 1 and state.battle_event_seq == 1
		and state.battle_events[0] == sim.battle_event_waiting(), "待っている要求は版9の battle_events・battle_event_seq に入る")
	var loaded := _duel(skill)
	if not _check(loaded.prepare_checkpoint() and loaded.restore_checkpoint(bytes) and loaded.native_tick == sim.native_tick,
			"待っている間の保存を読める（%s）" % loaded.checkpoint_problem):
		return
	_check(loaded.requested.size() == 1 and loaded.requested[0] == sim.battle_event_waiting() and loaded.battle_event_waiting() == sim.battle_event_waiting(),
		"読み込むと同じ要求をもう一度知らせる")
	var held := loaded.native_tick
	_steps(loaded, 5)
	_check(loaded.native_tick == held, "読み込んだ後も、終えるまで進まない")
	loaded.notes.clear()
	sim.notes.clear()
	_check(loaded.finish_battle_event(0) and sim.finish_battle_event(0), "終える")
	_steps(loaded, 60)
	_steps(sim, 60)
	_check(not sim.notes.is_empty() and loaded.notes == sim.notes and loaded.native_tick == sim.native_tick
		and loaded.checksum() == sim.checksum(), "終えた後は元の戦闘と同じ刻みに同じ順で進む（記録 %d 件）" % sim.notes.size())
	# 自動で終える戦闘に読み込むと、最初の step() で終える。
	var auto := _duel(skill, true)
	if _check(auto.prepare_checkpoint() and auto.restore_checkpoint(bytes) and auto.requested.is_empty(), "（自動）読み込みでは知らせない"):
		auto.step()
		_check(auto.requested.size() == 1 and auto.battle_event_waiting().is_empty(), "（自動）待たずに終えた")
	var bad_cases := {
		"範囲外のユニット": func(st: Dictionary) -> void: st.battle_events[0].unit = 999,
		"範囲外の見張る人": func(st: Dictionary) -> void: st.battle_events[0].watcher = -1,
		"無い技": func(st: Dictionary) -> void: st.battle_events[0].skill = "unknown_skill",
		"空の名前": func(st: Dictionary) -> void: st.battle_events[0].name = "",
		"長すぎる名前": func(st: Dictionary) -> void: st.battle_events[0].name = "あ".repeat(30),
		"通し番号が次の番号以上": func(st: Dictionary) -> void: st.battle_event_seq = 0,
		"通し番号の重なり": func(st: Dictionary) -> void: st.battle_events.append(st.battle_events[0].duplicate()); st.battle_event_seq = 5,
		"欄の欠け": func(st: Dictionary) -> void: st.erase("battle_event_seq"),
		"版9でないのに欄がある": func(st: Dictionary) -> void: st.version = 8,
		"件数の上限超え": _too_many_events,
		"欄の型違い": func(st: Dictionary) -> void: st.battle_events = "x",
		"知らない欄": func(st: Dictionary) -> void: st.battle_events[0].extra = 1,
	}
	for label: String in bad_cases:
		var damaged: Dictionary = state.duplicate(true)
		(bad_cases[label] as Callable).call(damaged)
		var bad := var_to_bytes(damaged)
		bad.append_array(Sim._checkpoint_hash(bad))
		var other := _duel(skill)
		other.prepare_checkpoint()
		_check(not other.restore_checkpoint(bad) and other.native_tick == 0 and other.battle_event_waiting().is_empty(),
			"壊れた戦闘のイベントの欄（%s）は拒否（%s）" % [label, other.checkpoint_problem])


const SWITCH_MAP := "maps/st_field.json"


# 地図切替の記録が今の戦闘と違う保存を読む（候補の sim で復元して中身を移す道）。
func _routed_duel(auto_finish: bool) -> RecordingSim:
	var rows := [["hk_archer", 0, 5.5, 5.5], ["hk_dummy", 1, 8.5, 5.5, _skill()], ["hk_dummy", 0, 2.5, 20.5],
		["hk_dummy", 1, 24.5, 20.5]]
	var extra := {"events": [{"when": {"type": "time", "t": 0.1}, "do": [{"type": "switch_map", "map": SWITCH_MAP, "delay": 0.1}]}]}
	var sim := _battle(rows, _types(), null, extra) as RecordingSim
	var other := Map.blank_dict(28, 24)
	other.name = "切替先"
	sim.stage_events.maps = {SWITCH_MAP: other}
	sim.stage_events.gimmick_files = {SWITCH_MAP: []}
	sim.auto_finish_battle_events = auto_finish
	return sim


func _checkpoint_other_route() -> void:
	var source := _routed_duel(false)
	var plain := _routed_duel(false)
	if not _check(source.prepare_checkpoint() and plain.prepare_checkpoint(), "（別の地図切替）途中保存の準備"):
		return
	# 切替の前（経路が空・要求なし）の保存と、切替の後に要求を待っている保存を取る。
	var before := plain.capture_checkpoint()
	if not _check(_until_waiting(source) and not source._checkpoint_route.is_empty(), "（別の地図切替）切替の後で要求が出る"):
		return
	var waiting_bytes := source.capture_checkpoint()
	# 1. 切替後に要求を待っている戦闘が、経路の違う（要求の無い）保存を読む：古い要求は消え、通し番号は戻らない。
	var holder := _routed_duel(false)
	holder.prepare_checkpoint()
	if not _check(_until_waiting(holder) and not holder._checkpoint_route.is_empty(), "（別の地図切替）読む側が切替の後に要求を待つ"):
		return
	var seq_before := holder._battle_event_seq
	var announced := holder.requested.size()
	if _check(holder.restore_checkpoint(before), "（別の地図切替）別の経路の保存を読める（%s）" % holder.checkpoint_problem):
		_check(holder.battle_event_waiting().is_empty() and holder._battle_events.is_empty() and holder._battle_event_fresh.is_empty()
			and holder._battle_event_new.is_empty() and holder.requested.size() == announced, "（別の地図切替）前の要求が消えて知らせ直さない")
		_check(holder._battle_event_seq >= seq_before, "（別の地図切替）通し番号は戻らない（%d→%d）" % [seq_before, holder._battle_event_seq])
	# 2. 待っている要求を持つ保存を読む：画面側の sim が知らせ直し、終えるまで進まない。
	var reader := _routed_duel(false)
	reader.prepare_checkpoint()
	if _check(reader.restore_checkpoint(waiting_bytes) and not reader._checkpoint_route.is_empty(), "（別の地図切替）待っている間の保存を読める（%s）" % reader.checkpoint_problem):
		_check(reader.requested.size() == 1 and reader.requested[0] == source.battle_event_waiting()
			and reader.battle_event_waiting() == source.battle_event_waiting() and reader._battle_event_seq == source._battle_event_seq,
			"（別の地図切替）同じ要求をこちらの sim から知らせ直す")
		var held := reader.native_tick
		_steps(reader, 5)
		_check(reader.native_tick == held, "（別の地図切替）読んだ後も終えるまで進まない")
		_check(reader.finish_battle_event(0), "（別の地図切替）終えられる")
	# 3. 自動で終える戦闘：読み込みでは知らせず、最初の step() でその場で知らせて終える。
	var auto := _routed_duel(true)
	auto.prepare_checkpoint()
	if _check(auto.restore_checkpoint(waiting_bytes) and auto.requested.is_empty(), "（別の地図切替・自動）読み込みでは知らせない"):
		auto.step()
		_check(auto.requested.size() == 1 and auto.battle_event_waiting().is_empty(), "（別の地図切替・自動）その場で知らせて終えた")
	# 4. 欄の無い保存を読んでも通し番号を下げない（同じ経路の読み直し）。
	var again := _routed_duel(false)
	again.prepare_checkpoint()
	_until_waiting(again)
	var seq_now := again._battle_event_seq
	var same_route := _routed_duel(false)
	same_route.prepare_checkpoint()
	_until_waiting(same_route)
	var plain_bytes := same_route.capture_checkpoint()
	same_route._battle_event_seq = 7
	var empty_state: Dictionary = bytes_to_var(plain_bytes.slice(0, plain_bytes.size() - 32))
	empty_state.erase("battle_events")
	empty_state.erase("battle_event_seq")
	var empty_bytes := var_to_bytes(empty_state)
	empty_bytes.append_array(Sim._checkpoint_hash(empty_bytes))
	if _check(same_route.restore_checkpoint(empty_bytes), "（欄の無い保存）読める（%s）" % same_route.checkpoint_problem):
		_check(same_route._battle_event_seq >= 7 and same_route.battle_event_waiting().is_empty(), "（欄の無い保存）通し番号は下がらず、要求は消える")
	_check(seq_now >= 1, "（欄の無い保存）参考：要求の通し番号 %d" % seq_now)


func _too_many_events(state: Dictionary) -> void:
	var rows: Array = []
	for i in Hooks.EVENT_LIMIT + 1:
		var row: Dictionary = (state.battle_events[0] as Dictionary).duplicate()
		row.seq = i
		rows.append(row)
	state.battle_events = rows
	state.battle_event_seq = 100


# 条件の欄 event の検査と日本語の名前。
func _params() -> void:
	_check(Hooks.resolve("イベントが終わった") == "event_done" and Hooks.resolve("event_done") == "event_done", "合図の名前（日本語と ID）")
	_check(Hooks.normalize_params("event_done", {}) == {} and Hooks.normalize_params("event_done", {"event": "真の姿"}) == {"event": "真の姿"},
		"event は省略できる")
	_check(Hooks.normalize_params("event_done", {"event": ""}) == null and Hooks.normalize_params("event_done", {"event": 5}) == null
		and Hooks.normalize_params("event_done", {"percent": 3}) == null and Hooks.normalize_params("fallen", {"event": "x"}) == null,
		"空・型違い・ほかの合図の欄・ほかの合図に event は誤り")
	_check(Hooks.valid_entries([{"on": "イベントが終わった", "event": "x", "lua": "local a = 1"}], false, 65536)
		and not Hooks.valid_entries([{"on": "倒れた", "event": "x", "lua": "local a = 1"}], false, 65536), "技の欄の event は event_done の行だけ")
