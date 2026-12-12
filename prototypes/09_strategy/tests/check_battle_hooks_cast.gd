# 合図 H3（#1539 段階 H3、docs/codex/tasks/BATTLE-HOOKS.md §1 の H3・§2.1 の statuses・§5・§9 H3）を、画面なしで確かめる。
#   合図「技を使った」（cast、条件の欄 skill）と「踏みとどまった」（endured）、常に効く技の statuses（時間で切れない状態）、
#   状態の欄 endure の検査、途中保存を読み込んだ後も踏みとどまれること。
# 使い方：godot --headless --path . --script res://tests/check_battle_hooks_cast.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const Hooks := preload("res://scripts/battle_hooks.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const ENDURE := "hk_endure"
const RECORD := "exp_earned_by(0, \"H|\" .. hook_on() .. \"|\" .. hook_unit() .. \"|\" .. tostring(hook_other()) .. \"|\"" \
	+ " .. hook_amount() .. \"|\" .. tostring(hook_detail()) .. \"|\" .. hook_name())\n"


# 合図の Lua が exp_earned_by で残した文字と、C++ の出来事（命中・技を使った）を刻みと一緒に記録する差し替え。
class RecordingSim extends "res://scripts/battle_sim.gd":
	var notes: Array = []
	var hits: Array = []
	var casts: Array = []

	func _hit_lua_read(what: Variant, unit_value: Variant, extra: Variant) -> Variant:
		if String(what) == "exp_earned" and extra is String and String(extra).begins_with("H|"):
			notes.append([native_tick, String(extra)])
			return 0.0
		return super(what, unit_value, extra)

	func _fire_hooks(ev: PackedFloat32Array, units_before: int) -> void:
		for k in range(0, ev.size(), 5):
			if int(ev[k]) == 0:
				hits.append([native_tick, int(ev[k + 1]), int(ev[k + 2])])
			elif int(ev[k]) == 7:
				casts.append([native_tick, int(ev[k + 1]), int(ev[k + 2])])
		super(ev, units_before)


var passed := 0
var failed := 0
var data := {}
var effects := {}
var buff_status := ""


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "set_unit_type_notify_cast")
			and ClassDB.class_has_method("BattleNative", "set_effect_def_endure") and ClassDB.class_exists("LuaAPI"),
			"戦闘コアに技を使った・踏みとどまる（合図 HA）と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		effects.merge(EffectData.effects_v2({ENDURE: {"name": "踏みとどまる", "duration_sec": 10.0, "stack": "add",
			"max_stacks": 4, "endure": true}}), true)
		var timed := Skill.on_hit_effect_ids(effects)
		timed.erase(ENDURE)
		buff_status = timed[0] if not timed.is_empty() else ""
		_data_checks()
		_cast_attack()
		_cast_filter()
		_cast_buff()
		_statuses_and_endure()
		_late_arrival()
		_checkpoint()
	print("合図 H3　成功 %d、失敗 %d" % [passed, failed])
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
	units["hk_plain"] = units.hk_archer.duplicate(true)
	units["hk_singer"] = data.units.soldier.merged({"name": "歌い手", "hp": 1000, "atk": 0, "speed": 0.0}, true)
	units.merge(extra, true)
	return units


# 部隊の並び [兵種, 陣営, x, y, 隊長の技（省略可）]。自動の作戦は止め、全員その場に留まる。
func _battle(rows: Array, units: Dictionary) -> RecordingSim:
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
		owners.append("hk_person_%d" % i)
	var stage := {"_owners": owners, "_attack_team": 0, "squads": squads, "_growth_on": true,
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


func _steps(sim: Sim, count: int) -> void:
	for i in count:
		sim.step()


static func _fields(text: String) -> Array:
	var parts := text.split("|")
	var out: Array = [parts[0]]
	for i in range(1, parts.size()):
		out.append(float(parts[i]) if parts[i].is_valid_float() else parts[i])
	return out


# 合図の記録を [刻み, 合図, 誰に, 誰から, どれだけ, 詳細, 名前] で返す。
func _rows(sim: RecordingSim, on: String) -> Array:
	var rows: Array = []
	for note: Array in sim.notes:
		var fields := _fields(String(note[1]))
		if fields[0] == "H" and fields[1] == on:
			rows.append([int(note[0])] + fields.slice(1))
	return rows


func _stacks(sim: Sim, unit: int, id: String) -> int:
	var index := sim.effect_ids.find(id)
	var list: PackedInt32Array = sim.native.get_unit_effects(unit)
	for row in range(0, list.size(), 3):
		if list[row] == index:
			return list[row + 1]
	return 0


# §2.1・§1：名前・条件の欄・statuses・endure の検査。
func _data_checks() -> void:
	_check(Hooks.resolve("技を使った") == "cast" and Hooks.resolve("踏みとどまった") == "endured" and Hooks.resolve("cast") == "cast",
		"日本語の名前と ID の両方で書ける")
	_check(Hooks.normalize_params("cast", {"skill": "hk_archer"}) == {"skill": "hk_archer"}
		and Hooks.normalize_params("cast", {}) == {}, "技を使ったの条件の欄 skill（省略＝どれでも）")
	_check(Hooks.normalize_params("cast", {"skill": ""}) == null and Hooks.normalize_params("endured", {"skill": "x"}) == null
		and Hooks.normalize_params("hit", {"skill": "x"}) == null, "skill は空を許さず、技を使ったの合図だけに書ける")
	var form := {"name": "真の姿", "kind": "passive", "statuses": [{"id": ENDURE}]}
	_check(Skill.valid(form, effects), "statuses だけの passive は正しい")
	_check(Skill.valid(form.merged({"hooks": []}, true), effects), "statuses があれば hooks は空でもよい")
	_check(Skill.valid(form.merged({"hooks": [{"on": "踏みとどまった", "lua": "local x = 1"}]}, true), effects),
		"statuses と hooks を一緒に書ける")
	_check(not Skill.valid({"name": "空", "kind": "passive"}, effects), "hooks も statuses も無い passive は誤り")
	_check(not Skill.valid(form.merged({"statuses": []}, true), effects), "空の statuses は誤り")
	_check(not Skill.valid(form.merged({"statuses": [{"id": "no_such"}]}, true), effects), "知らない状態は誤り")
	_check(not Skill.valid(form, null), "状態の一覧が無いときは誤り（確かめられない）")
	_check(not Skill.valid(form.merged({"statuses": [{"id": ENDURE, "stacks": 17}]}, true), effects)
		and Skill.valid(form.merged({"statuses": [{"id": ENDURE, "stacks": 16}]}, true), effects), "重ね数は1〜16")
	_check(not Skill.valid(form.merged({"statuses": [{"id": ENDURE}, {"id": ENDURE}]}, true), effects), "同じ状態を2回書くのは誤り")
	_check(not Skill.valid(form.merged({"statuses": [{"id": ENDURE, "time": 3}]}, true), effects), "statuses の行に知らない欄は誤り")
	var nine: Array = []
	var timed := Skill.on_hit_effect_ids(effects)
	for i in mini(9, timed.size()):
		nine.append({"id": timed[i]})
	if nine.size() == 9:
		_check(not Skill.valid(form.merged({"statuses": nine}, true), effects)
			and Skill.valid(form.merged({"statuses": nine.slice(0, 8)}, true), effects), "statuses は8件まで")
	_check(not Skill.valid(Skill.homing_shot("弾").merged({"statuses": [{"id": ENDURE}]}, true), effects),
		"statuses は passive だけ")
	var typed := Skill.apply({"range": 1.0}, form)
	_check(typed.get("passive_statuses") == form.statuses and not typed.has("hooks") and typed.get("range") == 1.0,
		"型への写しで statuses を写し、攻撃の形は変えない")
	_check(not EffectData.private_effect_problem({"my_endure": {"name": "粘り", "endure": "yes"}}, {}).is_empty()
		and EffectData.private_effect_problem({"my_endure": {"name": "粘り", "endure": true}}, {}).is_empty(),
		"状態の endure は true か false")


# 技を使った：人材の攻撃の技。始めた刻みに1回、誰に・誰から・技の ID。普通の兵（技の無い隊長）では出ない。
func _cast_attack() -> void:
	var shot := Skill.homing_shot("合図の弾").merged({"reach": 6.0,
		"hooks": [{"on": "技を使った", "lua": RECORD}]}, true)
	var sim := _battle([["hk_archer", 0, 5.5, 5.5, shot], ["hk_dummy", 1, 8.5, 5.5], ["hk_plain", 0, 5.5, 12.5],
		["hk_dummy", 1, 8.5, 12.5]], _types())
	var archer := _leader(sim, 0)
	var target := _leader(sim, 1)
	var plain := _leader(sim, 2)
	_steps(sim, 200)
	var rows := _rows(sim, "cast")
	var archer_hits := sim.hits.filter(func(hit: Array) -> bool: return hit[1] == archer)
	if not _check(not rows.is_empty() and rows.size() == sim.casts.size(),
			"技を使ったが C++ の出来事と同じ回数動く（合図 %d、出来事 %d）" % [rows.size(), sim.casts.size()]):
		return
	var good := true
	for i in rows.size():
		var row: Array = rows[i]
		good = good and row[0] == sim.casts[i][0] and row[2] == archer and row[3] == target and row[4] == 0 \
			and row[5] == "hk_archer" and row[6] == ""
	_check(good, "hook_unit・hook_other・hook_amount・hook_detail が §1 の値（%s）" % [rows.slice(0, 1)])
	_check(not archer_hits.is_empty() and rows[0][0] < archer_hits[0][0] and absi(rows.size() - archer_hits.size()) <= 2,
		"技を始めた刻み（当たる前）に1回ずつ（使った %d、当てた %d）" % [rows.size(), archer_hits.size()])
	var plain_hits := sim.hits.filter(func(hit: Array) -> bool: return hit[1] == plain)
	_check(not plain_hits.is_empty() and sim.casts.all(func(cast: Array) -> bool: return cast[1] == archer),
		"技の無い隊長（普通の攻撃）では技を使ったは出ない")
	var quiet := _battle([["hk_archer", 0, 5.5, 5.5, Skill.homing_shot("合図の無い弾").merged({"reach": 6.0}, true)],
		["hk_dummy", 1, 8.5, 5.5]], _types())
	_steps(quiet, 120)
	_check(quiet.casts.is_empty() and not quiet._hook_cast_on, "技を使ったを誰も聞いていなければ C++ も出さない")


# 条件の欄 skill：技の ID が合うときだけ動く。watch でも技を使ったを見張れる。
func _cast_filter() -> void:
	var hooks := [{"on": "技を使った", "name": "合う", "skill": "hk_archer", "lua": RECORD},
		{"on": "cast", "name": "合わない", "skill": "hk_other", "lua": RECORD}]
	var shot := Skill.homing_shot("絞る弾").merged({"reach": 6.0, "hooks": hooks}, true)
	var sim := _battle([["hk_archer", 0, 5.5, 5.5, shot], ["hk_dummy", 1, 8.5, 5.5]], _types())
	_steps(sim, 150)
	var rows := _rows(sim, "cast")
	_check(not rows.is_empty() and rows.all(func(row: Array) -> bool: return row[6] == "合う"),
		"skill が合う行だけ動く（%d 回）" % rows.size())
	# watch：相手（的）を見張る弾。的が技を使わないので出ない。弓自身を見張ると出る。
	var watcher := Skill.homing_shot("見張りの弾").merged({"reach": 6.0, "hooks": [{"name": "w", "lua": RECORD}],
		"on_hit_lua": "watch(hit_attacker(), \"技を使った\", \"w\", {times = 2})"}, true)
	var watched := _battle([["hk_archer", 0, 5.5, 5.5, watcher], ["hk_dummy", 1, 8.5, 5.5]], _types())
	_steps(watched, 200)
	var watch_rows := _rows(watched, "cast")
	# 当てるたびに watch し直すので回数は数えない（回数の決まりは H1 の試験）。
	_check(not watch_rows.is_empty() and watch_rows.all(func(row: Array) -> bool: return row[6] == "w")
		and watched._hook_cast_on, "watch で技を使ったを見張れる（%d 回）" % watch_rows.size())


# 補助の技：かけたときに1回、相手はかけた味方。
func _cast_buff() -> void:
	if not _check(not buff_status.is_empty(), "補助の技の試験に使う時間つきの状態がある"):
		return
	var song := {"name": "合図の唄", "kind": "ally_buff", "reach": 7, "cooldown": 1, "status": buff_status,
		"target": {"shape": "circle", "include_self": false, "pick": "nearest", "count": 1}, "hooks": [{"on": "技を使った", "lua": RECORD}]}
	if not _check(Skill.valid(song, effects), "補助の技に技を使ったの合図を書ける"):
		return
	var sim := _battle([["hk_singer", 0, 5.5, 5.5, song], ["hk_dummy", 0, 6.5, 5.5], ["hk_dummy", 1, 24.5, 20.5]], _types())
	var singer := _leader(sim, 0)
	var friend := _leader(sim, 1)
	_steps(sim, 120)
	var rows := _rows(sim, "cast")
	var good := not rows.is_empty()
	for row: Array in rows:
		good = good and row[2] == singer and row[3] == friend and row[5] == "hk_singer"
	_check(good, "補助の技：かけた人・かけた味方・技の ID（%d 回、%s）" % [rows.size(), rows.slice(0, 1)])


# statuses：戦闘の始めにかかり、時間で切れない。踏みとどまるで体力1で残り、合図「踏みとどまった」が1回、1重減る。
func _statuses_and_endure() -> void:
	var form := {"name": "真の姿", "kind": "passive", "statuses": [{"id": ENDURE, "stacks": 2}],
		"hooks": [{"on": "踏みとどまった", "lua": RECORD}, {"on": "倒れた", "lua": RECORD}]}
	var calm := _battle([["hk_weak", 1, 8.5, 5.5, form], ["hk_dummy", 0, 2.5, 20.5], ["hk_dummy", 1, 24.5, 20.5]], _types())
	var alone := _leader(calm, 0)
	_check(_stacks(calm, alone, ENDURE) == 2, "戦闘の始めに常にかかる状態が2重かかる")
	_steps(calm, calm.rate() * 30)
	_check(_stacks(calm, alone, ENDURE) == 2, "状態の続く秒（10秒）を過ぎても切れない")
	var sim := _battle([["hk_archer", 0, 5.5, 5.5], ["hk_weak", 1, 8.5, 5.5, form], ["hk_dummy", 0, 2.5, 20.5],
		["hk_dummy", 1, 24.5, 20.5]], _types())
	var archer := _leader(sim, 0)
	var weak := _leader(sim, 1)
	var first_endure := -1
	for i in 600:
		sim.step()
		if first_endure < 0 and not _rows(sim, "endured").is_empty():
			first_endure = i
			_check(sim.alive[weak] != 0 and is_equal_approx(sim.hp[weak], 1.0) and _stacks(sim, weak, ENDURE) == 1,
				"倒れる攻撃で体力1で残り、状態が1重減る（体力 %s、%d 重）" % [sim.hp[weak], _stacks(sim, weak, ENDURE)])
		if sim.alive[weak] == 0:
			break
	var endured := _rows(sim, "endured")
	var fallen := _rows(sim, "fallen")
	var good := endured.size() == 2
	for row: Array in endured:
		good = good and row[2] == weak and row[3] == archer and row[4] == 0 and row[5] == ENDURE
	_check(good, "踏みとどまったが重ね数の2回、最後に当てた人・状態 ID つき（%s）" % [endured])
	_check(sim.alive[weak] == 0 and fallen.size() == 1 and fallen[0][0] > endured[1][0],
		"状態が尽きた次の倒れる攻撃では倒れ、倒れたは1回だけ")
	# Lua の unit_damage で倒れるときも踏みとどまり、合図が出る（C++ の出来事の後ろに足された分を拾う）。
	var lua_shot := Skill.homing_shot("止めの弾").merged({"reach": 6.0, "on_hit_lua": "unit_damage(hit_target(), 1000)"}, true)
	var one := form.merged({"statuses": [{"id": ENDURE, "stacks": 1}]}, true)
	var by_lua := _battle([["hk_archer", 0, 5.5, 5.5, lua_shot], ["hk_weak", 1, 8.5, 5.5, one], ["hk_dummy", 0, 2.5, 20.5],
		["hk_dummy", 1, 24.5, 20.5]], _types())
	var lua_target := _leader(by_lua, 1)
	for i in 600:
		by_lua.step()
		if by_lua.alive[lua_target] == 0:
			break
	var lua_rows := _rows(by_lua, "endured")
	_check(lua_rows.size() == 1 and lua_rows[0][3] == _leader(by_lua, 0) and lua_rows[0][5] == ENDURE
		and by_lua.alive[lua_target] == 0 and _rows(by_lua, "fallen").size() == 1,
		"Lua の unit_damage でも1回踏みとどまり、次で倒れる（%s）" % [lua_rows])
	# hooks の無い passive（statuses だけ）でも踏みとどまる。
	var bare := _battle([["hk_archer", 0, 5.5, 5.5], ["hk_weak", 1, 8.5, 5.5, {"name": "粘り", "kind": "passive",
		"statuses": [{"id": ENDURE}]}], ["hk_dummy", 0, 2.5, 20.5], ["hk_dummy", 1, 24.5, 20.5]], _types())
	var plain := _battle([["hk_archer", 0, 5.5, 5.5], ["hk_weak", 1, 8.5, 5.5], ["hk_dummy", 0, 2.5, 20.5],
		["hk_dummy", 1, 24.5, 20.5]], _types())
	var bare_fall := -1
	var plain_fall := -1
	for i in 600:
		bare.step()
		plain.step()
		if bare_fall < 0 and bare.alive[_leader(bare, 1)] == 0:
			bare_fall = i
		if plain_fall < 0 and plain.alive[_leader(plain, 1)] == 0:
			plain_fall = i
	_check(plain_fall >= 0 and bare_fall > plain_fall, "statuses だけの passive でも1回ぶん長く残る（%d → %d 刻み）" % [plain_fall, bare_fall])


# 遅れて着いた部隊にもかかる。
func _late_arrival() -> void:
	var form := {"name": "真の姿", "kind": "passive", "statuses": [{"id": ENDURE, "stacks": 3}]}
	var sim := _battle([["hk_weak", 1, 8.5, 5.5, form], ["hk_dummy", 0, 2.5, 20.5], ["hk_dummy", 1, 24.5, 20.5]], _types())
	var type_number: int = sim.utype[_leader(sim, 0)]
	if not sim.native.has_method("deploy_reserve"):
		_check(false, "戦闘中の部隊追加がある")
		return
	sim._reserves["hk_late"] = {"slot": 0, "team": 1, "leader": type_number, "troops": PackedInt32Array(),
		"facing": Vector2(-1, 0), "form": 0, "hold": true}
	var before := sim.n
	sim.deploy_reserve("hk_late", Vector2(14.5, 10.5))
	_check(sim.n > before and _stacks(sim, before, ENDURE) == 3, "遅れて着いた部隊の隊長にも常にかかる状態がかかる")


# 途中保存：状態は残り、読み込んだ後も踏みとどまる。
func _checkpoint() -> void:
	var form := {"name": "真の姿", "kind": "passive", "statuses": [{"id": ENDURE, "stacks": 1}],
		"hooks": [{"on": "踏みとどまった", "lua": RECORD}]}
	var rows := [["hk_archer", 0, 5.5, 5.5], ["hk_weak", 1, 8.5, 5.5, form], ["hk_dummy", 0, 2.5, 20.5],
		["hk_dummy", 1, 24.5, 20.5]]
	var sim := _battle(rows, _types())
	if not _check(sim.prepare_checkpoint(), "保存の準備"):
		return
	_steps(sim, 2)
	var saved := sim.capture_checkpoint()
	var other := _battle(rows, _types())
	if not _check(not saved.is_empty() and other.prepare_checkpoint() and other.restore_checkpoint(saved), "途中保存を読み込める"):
		return
	var weak := _leader(other, 1)
	_check(_stacks(other, weak, ENDURE) == 1, "読み込んだ後も常にかかる状態が残る")
	for i in 600:
		other.step()
		if other.alive[weak] == 0:
			break
	_check(_rows(other, "endured").size() == 1, "読み込んだ後も踏みとどまる（%d 回）" % _rows(other, "endured").size())
