# #1496 原作式の技 段階5：Lua の関数（docs/codex/tasks/CLASSIC-SKILL.md §4）。自作の数値だけを使う。
#   shot{...}・部品:next{...}・skill_part("技ID#部品名")・fire(部品, {at, target}) の要求の形と誤り、
#   「Lua で書くと」の文字がそのまま動いて保存の技と同じ部品の組になる、戦闘へ渡す形（登録した部品・保存の技の部品）、
#   戦闘で Lua の部品が飛んで当たる、同じ組は2回足さない、途中保存（版34）に残る。
# 使い方：godot --headless --path . --script res://tests/check_classic_lua.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const Sample := preload("res://tests/check_classic_skill.gd")
const Missile := preload("res://tests/check_classic_missile.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

const ARROW_LUA := """
local a = shot{ func = "missile", str = {type = "attack", pct = 100}, speed = 10, range = 320, w = 8, h = 8 }
fire(a)
"""

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	if _check(ClassDB.class_exists("LuaAPI"), "Lua がある"):
		_requests()
		_problems()
		_lua_text_runs()
		_reference_examples()
	_fire_graph()
	if _check(ClassDB.class_has_method("BattleNative", "fire_classic_part"), "戦闘ライブラリが Lua の fire に対応している"):
		data = Loader.load_all()
		_battle()
	print("check_classic_lua: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


func _run(source: String, attacker := 0, target := 1, context := {}) -> Dictionary:
	var hit := HitLua.new()
	var problem := hit.compile("t", source)
	if not problem.is_empty():
		return {"problem": problem}
	return hit.evaluate("t", 0.0, 0, [], attacker, target, Callable(), context)


func _requests() -> void:
	var out := _run("""
local a = shot{ func = "missile", str = {type = "attack", pct = 100}, speed = 10, range = 320 }
local b = shot{ speed = 0, time = 5, bom = true }
a:next{ b, skill_part("kit#cut") }
b.speed = 3
""")
	_check(String(out.get("problem", "")) != "", "部品に欄を足すことはできない（shot の中で書く）")
	out = _run("""
local a = shot{ func = "missile", str = {type = "attack", pct = 100}, speed = 10, range = 320 }
local b = shot{ speed = 0, time = 5, bom = true }
a:next{ b, skill_part("kit#cut") }
a:next2{ a }
fire(a)
fire(skill_part("kit#cut"), {at = 2})
fire(b, {target = 3})
""")
	_check(String(out.problem).is_empty(), "shot・next・skill_part・fire が動く（%s）" % out.problem)
	var fires: Array = out.get("fires", [])
	_check(fires.size() == 3, "fire は書いた順の要求になる（%d 件）" % fires.size())
	if fires.size() != 3:
		return
	var graph: Dictionary = fires[0][1]
	_check(fires[0][0] == "fire" and fires[0][2] == -1 and fires[0][3] == 1, "fire(部品) は持ち主から hit_target を狙う")
	_check((graph.parts as Array).size() == 2 and graph.parts[0].get("speed") == 10 and graph.parts[1].get("bom") == true,
		"部品は入口から辿った順（%s）" % [graph.parts])
	_check(graph.parts[0].get("str") == {"type": "attack", "pct": 100}, "威力の元の表もそのまま渡る")
	_check(graph.links == [[0, 0, 1, "kit#cut"], [0, 1, 0]], "つなぎは [部品, 一覧, 行き先…]（輪も通る）：%s" % [graph.links])
	_check(fires[1] == ["fire", "kit#cut", 2, 1], "skill_part をそのまま撃つ・at で出す所を変える：%s" % [fires[1]])
	_check((fires[2][1].parts as Array).size() == 1 and fires[2][3] == 3, "target で狙う相手を変える")
	_check(not _run("local a = shot{ speed = 1 }").has("fires"), "fire しなければ要求は無い")


func _problems() -> void:
	var cases := [
		["shot{ next = {} }", "つなぎを shot の欄に書く"],
		["fire(42)", "部品でないものを撃つ"],
		["fire({})", "ただの表を撃つ"],
		["skill_part(5)", "skill_part に文字でないもの"],
		["fire(shot{}, {where = 1})", "fire の知らない欄"],
		["fire(shot{}, {at = -1})", "at が番号でない"],
		["skill_part(\"a#b\"):next{ shot{} }", "保存された部品につなぎを足す"],
		["shot{}:next{ 3 }", "つなぎの行き先が部品でない"],
		["shot{ speed = 1 / 0 }", "数が無限"],
		["shot{ str = {type = \"attack\", pct = 1, other = 2} }", "str の知らない欄"],
		["shot{ image = {} }", "欄に表"],
		["for i = 1, 65 do shot{} end", "部品を作りすぎる"],
		["for i = 1, 17 do fire(shot{}) end", "fire の要求が多すぎる"],
	]
	for row: Array in cases:
		var out := _run(row[0])
		_check(not String(out.get("problem", "")).is_empty() and not out.has("fires"), "誤り：%s" % row[1])
	var no_owner := _run("fire(shot{})", -1, 1)
	_check(not String(no_owner.problem).is_empty(), "撃つ人がいない Lua では fire できない")
	var rewind := _run("fire(shot{})", 0, 1, {"place": "rewind", "now": 5})
	_check(not String(rewind.problem).is_empty(), "戻る直前の Lua では fire できない")
	var big := "local p = shot{}\nlocal first = p\nfor i = 1, 63 do local q = shot{} p:next{ q } p = q end\nfire(first)"
	_check(String(_run(big).problem).is_empty(), "64 個の部品の組は撃てる")


# エディターの「Lua で書くと」の文字がそのまま動き、保存の技と同じ部品の組になる。
func _lua_text_runs() -> void:
	var skills := {"bolt": Sample.bolt(), "slash_kit": Sample.slash_kit()}
	var text := Classic.lua_text(skills.bolt, "bolt")
	var out := _run(text)
	_check(String(out.problem).is_empty() and (out.get("fires", []) as Array).size() == 1, "「Lua で書くと」の文字が動く（%s）" % out.problem)
	if (out.get("fires", []) as Array).size() != 1:
		return
	var graph: Dictionary = out.fires[0][1]
	var resolved := Classic.resolve(skills.bolt, "bolt", skills)
	_check((graph.parts as Array).size() == 2 and graph.links == [[0, 0, 1], [1, 0, "slash_kit#cut"]],
		"同じ部品とつなぎになる：%s" % [graph.links])
	var a := Classic.fire_graph(graph, skills, {}, {"thunder": 3})
	var b: Array = []
	for part: Dictionary in resolved.parts:
		b.append(Classic.native_part(part, {"thunder": 3}))
	_check(a.get("parts") == b, "戦闘へ渡す部品も保存の技と同じ")
	_check((a.get("unknown", ["x"]) as Array).is_empty(), "表にある欄は知らない欄にしない：%s" % [a.get("unknown")])
	var odd := Classic.fire_graph({"parts": [{"speed": 1, "zzz": 2}], "links": []}, skills, {}, {})
	_check(odd.get("unknown") == ["zzz"] and not odd.has("problem"), "表に無い欄は知らせて、撃つのはやめない")


# Lua関数一覧（lua_author_reference.gd）の原作式の技の用例が、そのまま動く。
func _reference_examples() -> void:
	var found := 0
	for row: Array in preload("res://scripts/strategy/lua_author_reference.gd").EXAMPLES:
		if row[0] == "hit" and (String(row[1]).begins_with("shot") or String(row[1]).begins_with("fire")
				or String(row[1]).begins_with("skill_part") or String(row[1]).begins_with("部品:next")):
			found += 1
			var out := _run(String(row[3]))
			_check(String(out.problem).is_empty() and (out.get("fires", []) as Array).size() == 1,
				"用例「%s」が動く（%s）" % [row[1], out.problem])
	_check(found == 4, "原作式の技の用例は4つ（%d）" % found)


func _fire_graph() -> void:
	var skills := {"bolt": Sample.bolt(), "slash_kit": Sample.slash_kit()}
	var graph := {"parts": [{"func": "missile", "speed": 10}], "links": [[0, 0, "slash_kit#cut"]]}
	var registered := {"slash_kit#cut": 7}
	var made := Classic.fire_graph(graph, skills, registered, {})
	_check(made.get("links") == [[0, 0, PackedInt32Array([-8])]], "登録した部品は負の番号で指す：%s" % [made.get("links")])
	made = Classic.fire_graph(graph, skills, {}, {})
	_check((made.parts as Array).size() == 2 and made.links == [[0, 0, PackedInt32Array([1])]], "登録していない保存の部品は組に足す")
	_check(Classic.fire_graph("slash_kit#cut", skills, registered, {}) == {"fixed": 7}, "登録した部品はそのまま撃つ")
	made = Classic.fire_graph("bolt#spark", skills, {}, {})
	_check((made.get("parts", []) as Array).size() == 2 and made.links == [[0, 0, PackedInt32Array([1])]],
		"保存の技の途中の部品から辿れる")
	_check(Classic.fire_graph("bolt#nothing", skills, {}, {}).has("problem"), "無い部品は誤り")
	_check(Classic.fire_graph("bolt", skills, {}, {}).has("problem"), "「技ID#部品名」でなければ誤り")
	_check(Classic.fire_graph({"parts": [{"func": "nope"}], "links": []}, skills, {}, {}).has("problem"), "欄の値の誤り")
	_check(Classic.fire_graph({"parts": [{"speed": 1}], "links": [[0, 0, 5]]}, skills, {}, {}).has("problem"), "行き先の番号の誤り")
	var one := Classic.fire_graph({"parts": [{"speed": 1}], "links": []}, skills, {}, {})
	var again := Classic.fire_graph({"parts": [{"speed": 1}], "links": []}, skills, {}, {})
	var other := Classic.fire_graph({"parts": [{"speed": 2}], "links": []}, skills, {}, {})
	_check(one.key == again.key and one.key != other.key, "同じ組は同じ鍵になる")


func _make_sim() -> Sim:
	var skill := Missile.arrow()
	var skills := {"cm_arrow": skill, "slash_kit": Sample.slash_kit()}
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var archer := {"team": 0, "leader": "cm_archer", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": [],
		"leader_skill": skill, "leader_classic": Classic.resolve(skill, "cm_arrow", skills)}
	# 的は弓の届く距離（256px＝8マス）の外、Lua の矢の届く距離（320px）の中。弓が自分の技で撃たないようにする。
	var dummy := {"team": 1, "leader": "cm_dummy", "x": 15, "y": 8, "facing": [-1, 0], "hold": true, "troops": []}
	var stage := {"_owners": ["cl_a", "cl_b"], "_attack_team": 0, "squads": [archer, dummy],
		"_growth_rules": Growth.rules_with(NO_LEVEL), "_battle_transform_skills": skills}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var units: Dictionary = data.units.duplicate(true)
	units["cm_dummy"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	units["cm_archer"] = data.units.archer.merged({"name": "原作式の弓", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 43, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	_check(sim.prepare_checkpoint(), "途中保存の準備（%s）" % sim.checkpoint_problem)
	return sim


func _battle() -> void:
	var sim := _make_sim()
	var shooter: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var foe: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var fixed: int = sim.native.get_classic_part_count()
	_check(sim._classic_ref_index.get("cm_arrow#shot") == 0, "登録した部品の名前と番号を覚える")
	_lua(sim, ARROW_LUA, shooter, foe)
	_check(sim.native.get_classic_part_count() == fixed + 1, "Lua の部品を部品の表に足す")
	_check(sim.native.get_classic_shots().size() == 8, "Lua の部品の弾が出る")
	_lua(sim, ARROW_LUA, shooter, foe)
	_check(sim.native.get_classic_part_count() == fixed + 1 and sim.native.get_classic_shots().size() == 16,
		"同じ組は2回足さずに撃つ")
	_lua(sim, "fire(skill_part(\"cm_arrow#shot\"))", shooter, foe)
	_check(sim.native.get_classic_part_count() == fixed + 1, "登録した部品はそのまま撃つ")
	_lua(sim, "fire(skill_part(\"slash_kit#cut\"), {at = %d})" % foe, shooter, foe)
	_check(sim.native.get_classic_part_count() == fixed + 2, "登録していない保存の部品は足して撃つ")
	var core: PackedByteArray = sim.native.capture_checkpoint()
	_check(core.size() > 8 and core[4] == 38, "Lua の部品のある途中保存は版38（#1495・#1690・#1587 で欄を足した・#1583）")
	var saved: PackedByteArray = sim.capture_checkpoint()
	var shots_at_save: int = sim.native.get_classic_shots().size()
	var hits := 0
	for i in 40:
		sim.step()
		var ev: PackedFloat32Array = sim.native.get_events()
		for k in range(0, ev.size(), 5):
			if int(ev[k]) == 0 and int(ev[k + 1]) == shooter:
				hits += 1
	_check(hits >= 3, "Lua で撃った矢が当たる（%d 回）" % hits)
	var reload := _make_sim()
	_check(reload.restore_checkpoint(saved), "版38を読み戻せる（%s）" % reload.checkpoint_problem)
	_check(reload.native.get_classic_part_count() == fixed + 2 and reload.native.get_classic_shots().size() == shots_at_save,
		"読み戻すと Lua の部品と弾が戻る")
	_lua(reload, ARROW_LUA, shooter, foe)
	_check(reload.native.get_classic_part_count() == fixed + 2, "読み戻した後も同じ組は足さない")
	var after := 0
	for i in 40:
		reload.step()
		var ev: PackedFloat32Array = reload.native.get_events()
		for k in range(0, ev.size(), 5):
			if int(ev[k]) == 0 and int(ev[k + 1]) == shooter:
				after += 1
	_check(after >= 3, "読み戻した後も Lua の矢が当たる（%d 回）" % after)
	var problem := _lua(reload, "fire(skill_part(\"cm_arrow#nope\"))", shooter, foe)
	_check(problem.is_empty() and reload.native.get_classic_part_count() == fixed + 2, "無い部品の fire は警告して捨てる")


func _lua(sim: Sim, source: String, attacker: int, target: int) -> String:
	var hit := HitLua.new()
	hit.compile("run", source)
	var result := hit.evaluate("run", 0.0, sim.tick, sim._skill_hit_effects, attacker, target, sim._hit_lua_read,
		sim._lua_context("hit"))
	if String(result.problem).is_empty():
		sim._apply_lua_result(result, attacker, target, sim.utype[attacker], [])
	return String(result.problem)
