# #1383 成長⑤d：Lua の select_units{...}・unit_*・status_apply/remove と「Luaで選ぶ」（pick: "lua"）を確かめる。
#   select_units が C++ と同じ並びを返す、pick="lua" は誤り、発動条件の Lua に無い、unit_* の値、
#   状態の要求の順と上限、旧名 apply_status が今と同じ、Luaで選ぶの候補の表・上限・誤りの扱い、作者向けの一覧。
# 使い方：godot --headless --path . --script res://tests/check_target_select_lua.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const CastLua := preload("res://scripts/skill_cast_lua.gd")
const PickLua := preload("res://scripts/target_pick_lua.gd")
const Reference := preload("res://scripts/strategy/lua_author_reference.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}
const OWNERS := ["captain", "a", "b", "c", "far", "enemy"]
# 使う人(0)、近い味方 a(1.5)・b(3.0)、円の外の c(7.0)、遠い味方 far、敵。
const SPOTS := [Vector2(5.5, 5.5), Vector2(7.0, 5.5), Vector2(8.5, 5.5), Vector2(12.5, 5.5),
	Vector2(25.5, 20.5), Vector2(5.5, 8.5)]
const TEST_EFFECTS := {
	"t_song": {"name": "歌", "color": "#ff99cc", "stack": "refresh", "max_stacks": 1, "duration_sec": 30, "def_add": 1},
	"t_mark": {"name": "印", "color": "#cccccc", "stack": "add", "max_stacks": 4, "duration_sec": 30, "def_add": 0.5},
}

var passed := 0
var failed := 0
var data := {}
var effects := {}


func _initialize() -> void:
	if _check(ClassDB.class_has_method("BattleNative", "select_units") and ClassDB.class_exists("LuaAPI"),
			"戦闘コアに select_units と Lua がある"):
		data = Loader.load_all()
		effects = EffectData.effects_v2(data.effects)
		effects.merge(TEST_EFFECTS.duplicate(true), true)
		_select_order()
		_select_errors()
		_cast_has_no_select()
		_unit_values()
		_status_requests()
		_buff_battle()
		_attack_battle_registers()
		_checkpoint()
		_pick_lua()
		_pick_runner()
		_reference()
	print("Lua の対象選び　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _units() -> Dictionary:
	var units: Dictionary = data.units.duplicate(true)
	units["buff_dummy"] = data.units.soldier.merged({"name": "的", "hp": 5000, "atk": 0}, true)
	return units


# 6部隊（隊長だけ）を置き、0番の隊長に技を持たせる。自動の作戦は止める。
func _fixture(skill: Dictionary) -> Sim:
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	map.areas["camp"] = Rect2i(4, 4, 5, 3)
	map.points["gate"] = Vector2(12.5, 5.5)
	var squads: Array = []
	for i in SPOTS.size():
		var squad := {"team": int(i == SPOTS.size() - 1), "leader": "buff_dummy", "x": SPOTS[i].x, "y": SPOTS[i].y,
			"facing": [1, 0], "hold": true, "troops": []}
		if i == 0:
			squad["leader_skill"] = skill
		squads.append(squad)
	var stage := {"_owners": OWNERS, "_attack_team": 0, "squads": squads, "_growth_rules": Growth.rules_with(NO_LEVEL)}
	var sim := Sim.new()
	sim.setup(map, stage, _units(), data.rules, 43, [], effects, data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


# 刻みを進めて補助の技の通知 [刻み, 使った人, かかった人] を集める。
func _run(sim: Sim, ticks: int) -> Array:
	var rows := []
	for i in ticks:
		sim.step()
		var raw: PackedFloat32Array = sim.native.get_buff_events()
		for row in range(0, raw.size(), 4):
			rows.append([sim.tick, int(raw[row]), int(raw[row + 1])])
	return rows


func _unit(sim: Sim, slot: int) -> int:
	return sim.squad_leader[sim.stage_squad_ids[slot]]


func _slots(sim: Sim, slots: Array) -> Array:
	var result := []
	for slot: int in slots:
		result.append(_unit(sim, slot))
	return result


func _stacks(sim: Sim, unit: int, status: String) -> int:
	var effect: int = sim.effect_ids.find(status)
	var list: PackedInt32Array = sim.native.get_unit_effects(unit)
	for row in range(0, list.size(), 3):
		if list[row] == effect:
			return list[row + 1]
	return 0


# 何もしない（遠くでかからない）補助の技。本文に select_units があるので人材の番号と目印を登録する。
func _quiet_buff(lua := "-- select_units") -> Dictionary:
	return {"name": "静か", "kind": "ally_buff", "reach": 1, "cooldown": 600, "first_delay": 600, "status": "t_song",
		"target": {"shape": "circle", "persons": ["nobody_here"]}, "on_hit_lua": lua}


# 命中時の Lua を、戦闘の読み取りの係をつないで1回動かす。
func _evaluate(sim: Sim, source: String, attacker: int, target: int) -> Dictionary:
	var hit := HitLua.new()
	var problem := hit.compile("t", source)
	if not problem.is_empty():
		return {"effect": "", "problem": problem}
	return hit.evaluate("t", 0.0, sim.tick, Skill.on_hit_effect_ids(sim.effect_defs), attacker, target, sim._hit_lua_read)


# 状態の要求の順にユニット番号を並べる（select_units の結果を status_apply で書き出させる）。
func _selected(sim: Sim, spec_lua: String, attacker: int) -> Variant:
	var result := _evaluate(sim, "for _, u in ipairs(select_units%s) do status_apply(u, \"t_mark\") end" % spec_lua,
		attacker, attacker)
	if not String(result.problem).is_empty():
		return result.problem
	var units := []
	for row: Array in result.get("status", []):
		units.append(row[1])
	return units


func _select_order() -> void:
	var sim := _fixture(_quiet_buff())
	var caster := _unit(sim, 0)
	_check(sim._target_by_script, "本文に select_units があると、補助の技とは別に登録の印が立つ")
	var cases := [
		['{shape = "circle", radius = 4}', {"shape": "circle", "radius": 4.0}],
		['{shape = "circle", radius = 8, pick = "nearest", count = 2, include_self = false}',
			{"shape": "circle", "radius": 8.0, "pick": "nearest", "count": 2, "include_self": false}],
		['{shape = "all", persons = {"far", "b"}}', {"shape": "all", "persons": ["far", "b"]}],
		['{shape = "all", side = "enemy"}', {"shape": "all", "side": "enemy"}],
		['{shape = "all", side = "both", pick = "hp_low", count = 3}', {"shape": "all", "side": "both", "pick": "hp_low", "count": 3}],
		['{shape = "area", area = "camp"}', {"shape": "area", "area": "camp"}],
		['{base = "mark", base_mark = "gate", radius = 1}', {"base": "mark", "base_mark": "gate", "radius": 1.0}],
		['{base = "person", base_person = "far", shape = "circle", radius = 2}',
			{"base": "person", "base_person": "far", "shape": "circle", "radius": 2.0}],
	]
	var same := true
	var details := []
	for row: Array in cases:
		var got: Variant = _selected(sim, row[0], caster)
		var want := Array(sim.native.select_units(caster, sim._native_target(row[1], "試験")))
		if not got is Array or got != want or want.is_empty():
			same = false
			details.append([row[0], got, want])
	_check(same, "select_units が C++ と同じ並びを返す（円・近い順・名指し・敵・体力の割合・区域・地点・人材） %s" % [details])
	_check(_selected(sim, '{shape = "circle", radius = 4}', caster) == _slots(sim, [0, 1, 2]),
		"円の中の味方を番号の順に返す")
	_check(_selected(sim, '{shape = "all", persons = {"b"}}', caster) == _slots(sim, [2]), "人材IDで名指しした1人だけ")
	_check(_selected(sim, '{shape = "circle", radius = 8, pick = "nearest", count = 2, include_self = false}', caster)
		== _slots(sim, [1, 2]), "近い順に count 人（自分を除く）")


func _select_errors() -> void:
	var sim := _fixture(_quiet_buff())
	var caster := _unit(sim, 0)
	var errors := {
		'{pick = "lua"}': "pick",
		'{shape = "circle", radious = 3}': "radious",
		'{radius = 100}': "半径",
		'{shape = 3}': "shape",
		'{persons = "b"}': "persons",
	}
	var wrong := []
	for spec: String in errors:
		var got: Variant = _selected(sim, spec, caster)
		if not got is String or not String(got).contains(errors[spec]):
			wrong.append([spec, got])
	var plain: Variant = _selected(sim, '("circle")', caster)
	if not plain is String:
		wrong.append(["文字", plain])
	_check(wrong.is_empty(), "pick=\"lua\"・知らない欄・範囲外・種類違い・表でない は誤り %s" % [wrong])
	var cycle := _evaluate(sim, "local t = {shape = \"all\"}\nt.roles = t\nselect_units(t)", caster, caster)
	_check(not String(cycle.problem).is_empty(), "自分を指す表を渡しても落ちずに誤りになる")


func _cast_has_no_select() -> void:
	var cast := CastLua.new()
	var problem := cast.compile("c", "return select_units == nil and unit_hp == nil and status_apply == nil")
	var result := cast.evaluate("c", 0, 10.0, 10.0, null, null)
	_check(problem.is_empty() and result.allowed == true, "発動条件の Lua には select_units・unit_*・status_apply が無い")


# 条件が真なら 0 番に印を要求する本文で、Lua から見た値を確かめる。
func _lua_true(sim: Sim, condition: String, attacker: int) -> bool:
	var result := _evaluate(sim, "if %s then status_apply(0, \"t_mark\") end" % condition, attacker, attacker)
	return String(result.problem).is_empty() and not result.get("status", []).is_empty()


func _unit_values() -> void:
	var sim := _fixture(_quiet_buff())
	var caster := _unit(sim, 0)
	var a := _unit(sim, 1)
	var enemy := _unit(sim, 5)
	var near := "(function(v, w) return v ~= nil and v - w < 0.001 and w - v < 0.001 end)"
	var conditions := {
		"体力": "%s(unit_hp(%d), %f)" % [near, a, sim.hp[a]],
		"最大体力": "%s(unit_max_hp(%d), %f)" % [near, a, sim.max_hp[a]],
		"生きている": "unit_alive(%d) == true" % a,
		"陣営": "unit_side(%d) == 0 and unit_side(%d) == 1" % [a, enemy],
		"隊長": "unit_is_leader(%d) == true and unit_is_building(%d) == false" % [a, a],
		"人材": "unit_person(%d) == \"a\" and unit_person(%d) == \"captain\"" % [a, caster],
		"兵種": "unit_type(%d) == \"buff_dummy\"" % a,
		"位置": "(function() local x, y = unit_pos(%d) return %s(x, %f) and %s(y, %f) end)()" % [a, near, sim.pos[a].x, near, sim.pos[a].y],
		"距離": "%s(unit_distance(%d, %d), 1.5)" % [near, caster, a],
		"状態なし": "unit_has_status(%d, \"t_mark\") == false" % a,
		"範囲外": "unit_hp(999) == nil and unit_alive(999) == false and unit_is_leader(999) == false and unit_pos(999) == nil and unit_person(999) == nil and unit_distance(0, 999) == nil",
	}
	var wrong := []
	for caption: String in conditions:
		if not _lua_true(sim, conditions[caption], caster):
			wrong.append(caption)
	sim.native.apply_effect(a, sim.effect_ids.find("t_mark"), 1)
	if not _lua_true(sim, "unit_has_status(%d, \"t_mark\")" % a, caster):
		wrong.append("状態あり")
	var b := _unit(sim, 2)
	sim.alive[b] = 0
	if not _lua_true(sim, "unit_hp(%d) == nil and unit_alive(%d) == false and unit_side(%d) == nil" % [b, b, b], caster):
		wrong.append("倒れた人")
	sim.alive[b] = 1
	_check(wrong.is_empty(), "unit_* の値（範囲外・倒れた人は nil・false） %s" % [wrong])
	var bad := _evaluate(sim, "unit_hp(-1)", caster, caster)
	_check(not String(bad.problem).is_empty(), "負の番号は誤り（今の exp_* と同じ）")


func _status_requests() -> void:
	var sim := _fixture(_quiet_buff())
	var caster := _unit(sim, 0)
	var a := _unit(sim, 1)
	var b := _unit(sim, 2)
	sim.native.apply_effect(b, sim.effect_ids.find("t_song"), 1)
	var result := _evaluate(sim, "status_apply(%d, \"t_mark\", 2)\nstatus_remove(%d, \"t_song\")\nstatus_apply(999, \"t_mark\")\napply_status(\"t_song\")" % [a, b],
		caster, a)
	_check(String(result.problem).is_empty() and result.get("status") == [["apply", a, "t_mark", 2], ["remove", b, "t_song", 0],
		["apply", 999, "t_mark", 1]] and result.effect == "t_song", "状態の要求が書いた順に返り、旧名 apply_status も今と同じに返る")
	sim._apply_status_requests(result.status)
	_check(_stacks(sim, a, "t_mark") == 2 and _stacks(sim, b, "t_song") == 0, "要求の順にかける・外す（範囲外の番号は何もしない）")
	var old := _evaluate(sim, "apply_status(\"t_mark\")", caster, a)
	_check(old == {"effect": "t_mark", "problem": ""}, "apply_status だけの結果の形は今と同じ %s" % [old])
	var removed := _evaluate(sim, "remove_status(\"t_mark\")", caster, a)
	_check(removed == {"effect": "", "remove": "t_mark", "problem": ""}, "remove_status だけの結果の形は今と同じ %s" % [removed])
	var errors := {
		"重ね数 17": "status_apply(0, \"t_mark\", 17)",
		"重ね数 1.5": "status_apply(0, \"t_mark\", 1.5)",
		"作品に無い状態": "status_apply(0, \"nothing\")",
		"空のID": "status_remove(0, \"\")",
		"65件": "for i = 1, 65 do status_apply(0, \"t_mark\") end",
	}
	var wrong := []
	for caption: String in errors:
		var got := _evaluate(sim, errors[caption], caster, a)
		if String(got.problem).is_empty() or got.has("status"):
			wrong.append(caption)
	var sixty_four := _evaluate(sim, "for i = 1, 64 do status_apply(0, \"t_mark\") end", caster, a)
	_check(wrong.is_empty() and sixty_four.get("status", []).size() == 64, "重ね数・作品に無い状態・空のID・65件目は誤り（64件までは通る） %s" % [wrong])


# 補助の技のかけたときの Lua で select_units を使い、選んだ人に状態をかける。
func _buff_battle() -> void:
	var skill := {"name": "合図", "kind": "ally_buff", "reach": 4, "cooldown": 600, "status": "t_song",
		"target": {"shape": "all", "persons": ["a"]},
		"on_hit_lua": "for _, u in ipairs(select_units{shape = \"all\", persons = {\"far\", \"c\"}}) do status_apply(u, \"t_mark\", 3) end"}
	var sim := _fixture(skill)
	var rows := _run(sim, 10)
	var marked := []
	for slot in SPOTS.size():
		if _stacks(sim, _unit(sim, slot), "t_mark") > 0:
			marked.append(slot)
	_check(rows.size() == 1 and marked == [3, 4] and _stacks(sim, _unit(sim, 4), "t_mark") == 3,
		"かけたときの Lua の select_units で名指しした2人に、重ね数どおりかかる %s %s" % [rows, marked])


# 補助の技の無い戦闘でも、命中時の Lua に select_units があれば人材の番号と目印を登録する。
func _attack_battle_registers() -> void:
	var shot := Skill.homing_shot("試験")
	shot["on_hit_lua"] = "local list = select_units{shape = \"all\", persons = {\"b\"}}"
	var sim := _fixture(shot)
	var caster := _unit(sim, 0)
	_check(sim._ally_buff_types.is_empty() and sim._target_by_script and sim._target_areas.has("camp"),
		"攻撃の技の命中時の Lua に select_units があると、目印を登録する")
	_check(Array(sim.native.select_units(caster, sim._native_target({"shape": "all", "persons": ["b"]}, "試験"))) == _slots(sim, [2]),
		"人材の番号も付くので名指しで選べる")
	var plain := Skill.homing_shot("試験")
	plain["on_hit_lua"] = "apply_status(\"t_mark\")"
	var other := _fixture(plain)
	_check(not other._target_by_script and other._target_areas.is_empty()
		and Array(other.native.select_units(_unit(other, 0), {"shape": 4, "persons": PackedInt32Array([0])})).is_empty(),
		"select_units も補助の技も無い戦闘は人材の番号を付けない（途中保存の版を変えない）")


func _checkpoint() -> void:
	var skill := _quiet_buff()
	var saving := _fixture(skill)
	var restored := _fixture(skill)
	if not _check(saving.prepare_checkpoint() and restored.prepare_checkpoint(), "途中保存を準備"):
		return
	_run(saving, 10)
	var bytes := saving.capture_checkpoint()
	_run(restored, 3)
	_check(restored.restore_checkpoint(bytes) and restored.tick == 10, "select_units のある戦闘を途中保存から戻せる")
	var caster := _unit(restored, 0)
	_check(_selected(restored, '{shape = "all", persons = {"b"}}', caster) == _slots(restored, [2])
		and _selected(restored, '{shape = "area", area = "camp"}', caster) == _selected(saving, '{shape = "area", area = "camp"}', _unit(saving, 0)),
		"復元の後も名指しと区域で同じ人を選ぶ")


# Luaで選ぶ：本文ごとに戦闘を作って動かす。
func _pick_fixture(body: String, count := 1) -> Sim:
	return _fixture({"name": "選ぶ歌", "kind": "ally_buff", "reach": 4, "cooldown": 1, "status": "t_song",
		"target": {"shape": "circle", "pick": "lua", "count": count, "pick_lua": body}})


func _pick_lua() -> void:
	var probe := _pick_fixture("return {}")
	var caster := _unit(probe, 0)
	var fields := ("if select_caster() ~= %d then return {} end\n" % caster
		+ "local list = select_candidates()\n"
		+ "if #list ~= 3 then return {} end\n"
		+ "for _, c in ipairs(list) do\n"
		+ "  if c.type ~= \"buff_dummy\" or c.leader ~= true or not (c.max_hp > 0) or not (c.hp > 0) or c.dist < 0 then return {} end\n"
		+ "end\n"
		+ "if list[1].u >= list[2].u or list[2].u >= list[3].u then return {} end\n"
		+ "for _, c in ipairs(list) do if c.person == \"b\" then return {c.u} end end\nreturn {}")
	var sim := _pick_fixture(fields)
	var rows := _run(sim, 60)
	var b := _unit(sim, 2)
	_check(not rows.is_empty() and rows.all(func(row: Array) -> bool: return row[2] == b),
		"候補の表（番号順・使う人・体力・距離・隊長・人材ID・兵種ID）を読み、返した人にかける %s" % [rows.slice(0, 3)])
	var own := _pick_fixture("return unit_hp == nil and select_units == nil and status_apply == nil and {select_caster()} or {}")
	rows = _run(own, 30)
	_check(not rows.is_empty() and rows[0][2] == _unit(own, 0), "Luaで選ぶ本文には unit_*・select_units・status_apply が無い")
	var two := _pick_fixture("local t = {} for _, c in ipairs(select_candidates()) do if c.u ~= select_caster() then t[#t + 1] = c.u end end return t", 2)
	rows = _run(two, 3)
	_check(rows.size() == 2 and [rows[0][2], rows[1][2]] == _slots(two, [1, 2]), "count 人までなら返した順にかける %s" % [rows])
	var bodies := {
		"count を越える": "local t = {} for _, c in ipairs(select_candidates()) do t[#t + 1] = c.u end return t",
		"表以外": "return 5",
		"整数でない": "return {1.5}",
		"命令数の上限": "while true do end",
		"実行の誤り": "return nothing.here",
		"候補に無い番号": "return {999}",
		"空": "return {}",
	}
	var wrong := []
	for caption: String in bodies:
		var trial := _pick_fixture(bodies[caption])
		var got := _run(trial, 40)
		var warned := trial._target_pick_problems.size()
		var expect_warn := 0 if caption in ["候補に無い番号", "空"] else 1
		if not got.is_empty() or warned != expect_warn:
			wrong.append([caption, got.size(), warned])
	_check(wrong.is_empty(), "誤り・上限越え・表以外・候補に無い番号・空ではその回は誰も選ばず、警告は本文ごとに1回 %s" % [wrong])
	var broken := _pick_fixture("return {")
	var got_broken := _run(broken, 20)
	_check(got_broken.is_empty() and broken.target_warnings.any(func(text: String) -> bool: return text.contains("Luaで選ぶ")),
		"組み立てられない本文は誰も選ばず、戦闘の警告に出る")


func _pick_runner() -> void:
	var runner := PickLua.new()
	_check(runner.compile("n", "return {#select_candidates()}").is_empty(), "Luaで選ぶ本文を組み立てる")
	var many := []
	for i in 300:
		many.append({"u": i, "hp": 1.0, "max_hp": 1.0, "dist": 0.0, "leader": false, "person": "", "type": "x"})
	var result := runner.evaluate("n", 0, 1, many)
	_check(result.problem == "" and result.chosen == PackedInt32Array([PickLua.CANDIDATE_LIMIT]), "候補は256件まで渡す %s" % [result])
	_check(runner.compile("io", "return io == nil and os == nil and require == nil and pcall == nil and load == nil and {1} or {}").is_empty()
		and runner.evaluate("io", 0, 1, []).chosen == PackedInt32Array([1]), "ファイル・OS・pcall・load は置かない")
	var hit := HitLua.new()
	_check(hit.compile("io", "if io ~= nil or os ~= nil or require ~= nil or pcall ~= nil or load ~= nil then apply_status(\"x\") end").is_empty()
		and hit.evaluate("io", 0.0, 0, ["x"]).effect == "", "命中時の Lua にもファイル・OS・pcall・load は無い")


func _reference() -> void:
	var names := ["select_units", "unit_hp", "unit_max_hp", "unit_alive", "unit_side", "unit_is_leader", "unit_is_building",
		"unit_person", "unit_type", "unit_pos", "unit_distance", "unit_has_status", "status_apply", "status_remove",
		"select_candidates", "select_caster"]
	var missing := []
	for name: String in names:
		var found := false
		for entry: Array in Reference.EXAMPLES:
			if (String(entry[1]).contains(name) or String(entry[2]).contains(name)) \
					and (Reference.entry_contexts(entry).has("hit") or Reference.entry_contexts(entry).has("pick")):
				found = true
		if not found:
			missing.append(name)
	_check(missing.is_empty(), "作者向けの一覧に新しい関数の説明が載る %s" % [missing])
	var bad := []
	var hit := HitLua.new()
	var pick := PickLua.new()
	for entry: Array in Reference.EXAMPLES:
		if entry[0] == "hit" and not hit.compile(entry[1], entry[3]).is_empty():
			bad.append(entry[1])
		elif entry[0] == "pick" and not pick.compile(entry[1], entry[3]).is_empty():
			bad.append(entry[1])
	_check(bad.is_empty() and Reference.CONTEXTS.has("pick"), "一覧の命中時と Luaで選ぶ の例がそのまま組み立てられる %s" % [bad])
	var sim := _fixture(_quiet_buff())
	var example := ""
	for entry: Array in Reference.EXAMPLES:
		if entry[1] == "select_units{...}":
			example = String(entry[3]).replace("morale_up", "t_mark")
	var ran := _evaluate(sim, example, _unit(sim, 0), _unit(sim, 1))
	_check(String(ran.problem).is_empty() and ran.get("status", []).size() == 3, "select_units の例が実際に動く %s" % [ran])


func _check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + message)
	return ok
