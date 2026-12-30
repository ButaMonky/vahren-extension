# #1689 の残り：原作式の技の部品の番号 → 見た目の欄（battle_sim.classic_part_looks）。自作の数値だけを使う。
#   同じ技を2つ目の兵種（別の隊長）が持ったとき、2つ目の兵種の弾も部品の絵・色で描けること。
#   Lua の shot{...}・skill_part で足した部品も同じく引けること。画面の層（ClassicShotLayer）が表から引くこと。
# 使い方：godot --headless --path . --script res://tests/check_classic_part_looks.gd
extends SceneTree

const Classic := preload("res://scripts/classic_skill.gd")
const HitLua := preload("res://scripts/skill_hit_lua.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Growth := preload("res://scripts/growth.gd")
const EffectData := preload("res://scripts/effect_data.gd")
const BattleView := preload("res://scripts/battle_view.gd")
const ClassicLooks := preload("res://scripts/classic_shot_looks.gd")
const NO_LEVEL := {"exp": 100000000, "exp_mul": 1.0, "level_max": 7}

const RED_LUA := """
local a = shot{ func = "missile", str = {type = "attack", pct = 100}, speed = 10, range = 320, w = 8, h = 8, color = "#3366ff" }
fire(a)
"""

var passed := 0
var failed := 0
var data := {}


# 画面の層が読む「戦闘」の代わり（sim だけを持つ）。
class FakeView:
	extends RefCounted
	var sim


func _initialize() -> void:
	data = Loader.load_all()
	_two_holders()
	print("check_classic_part_looks: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 色の付いた矢（自作の数値）。
static func tinted_arrow() -> Dictionary:
	return {"name": "色の矢", "kind": "classic", "entry": "shot",
		"parts": {"shot": {"func": "missile", "str": {"type": "attack", "pct": 100}, "check": 256, "range": 320,
			"speed": 10, "w": 8, "h": 8, "color": "#ff3333", "bright": "on"}}}


func _make_sim() -> Sim:
	var skill := tinted_arrow()
	var skills := {"tint_arrow": skill}
	var map := Map.new()
	map.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var first := {"team": 0, "leader": "pl_archer_a", "x": 6, "y": 6, "facing": [1, 0], "hold": true, "troops": [],
		"leader_skill": skill, "leader_classic": Classic.resolve(skill, "tint_arrow", skills)}
	var second := {"team": 0, "leader": "pl_archer_b", "x": 6, "y": 12, "facing": [1, 0], "hold": true, "troops": [],
		"leader_skill": skill, "leader_classic": Classic.resolve(skill, "tint_arrow", skills)}
	var dummy := {"team": 1, "leader": "pl_dummy", "x": 22, "y": 9, "facing": [-1, 0], "hold": true, "troops": []}
	var stage := {"_owners": ["pl_a", "pl_b", "pl_c"], "_attack_team": 0, "squads": [first, second, dummy],
		"_growth_rules": Growth.rules_with(NO_LEVEL), "_battle_transform_skills": skills}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 300
	var units: Dictionary = data.units.duplicate(true)
	units["pl_dummy"] = data.units.soldier.merged({"name": "的", "hp": 100000, "atk": 0, "def": 0, "speed": 0.0}, true)
	units["pl_archer_a"] = data.units.archer.merged({"name": "弓A", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	units["pl_archer_b"] = data.units.archer.merged({"name": "弓B", "hp": 1000, "atk": 30, "speed": 0.0}, true)
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 47, [], EffectData.effects_v2(data.effects), data.move_types)
	sim.set_auto(0, false)
	sim.set_auto(1, false)
	return sim


func _two_holders() -> void:
	var sim := _make_sim()
	var count: int = sim.native.get_classic_part_count()
	_check(count >= 2, "同じ技を2つの兵種が持つと、部品は兵種ごとに足される（%d 個）" % count)
	var first: int = int(sim._classic_ref_index.get("tint_arrow#shot", -1))
	_check(first == 0, "名前の表は1つ目の番号だけを覚える（今まで通り）")
	var looks: Array = sim.classic_part_looks
	_check(looks.size() >= count, "部品の番号ごとに見た目の欄がある（%d / %d）" % [looks.size(), count])
	var with_color := 0
	for k in mini(looks.size(), count):
		if looks[k] is Dictionary and String(looks[k].get("color", "")) == "#ff3333":
			with_color += 1
	_check(with_color == count, "2つ目の兵種の部品にも絵・色の欄が入る（%d / %d）" % [with_color, count])

	# 画面の層：2つ目の番号でも、1つ目と同じ見た目（色・加算）になる（光の線にならない）。
	var fake := FakeView.new()
	fake.sim = sim
	var layer = BattleView.ClassicShotLayer.new()
	layer.view = fake
	var a: Dictionary = layer.style_of(0)
	var b: Dictionary = layer.style_of(count - 1)
	_check(a.get("bright") == true and b.get("bright") == true, "1つ目・2つ目とも加算（bright）で描く")
	_check(a.get("color") == b.get("color") and a.get("color") == ClassicLooks.color_of("#ff3333"),
		"2つ目の兵種の弾も部品の色で描く")
	_check(layer.style_of(count + 50).get("bright") == false, "知らない番号は今まで通り光の線（欄なし）")

	# Lua の shot{...} で足した部品も引ける。
	var shooter: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var foe: int = sim.squad_leader[sim.stage_squad_ids[2]]
	var problem := _lua(sim, RED_LUA, shooter, foe)
	_check(problem.is_empty(), "Lua の shot を撃てる（%s）" % problem)
	var lua_part: int = sim.native.get_classic_part_count() - 1
	_check(lua_part == count and sim.classic_part_looks.size() > lua_part \
		and String(sim.classic_part_looks[lua_part].get("color", "")) == "#3366ff",
		"Lua の部品の見た目の欄も入る")
	_check(layer.style_of(lua_part).get("color") == ClassicLooks.color_of("#3366ff"), "Lua の部品も部品の色で描く")
	var late = BattleView.ClassicShotLayer.new()
	var later := FakeView.new()
	later.sim = _make_sim()
	late.view = later
	late.refresh()
	var id := int(later.sim.classic_part_looks.size()) + 5
	_check(not late.style_of(id).bright, "未登録時は通常表示")
	later.sim._note_classic_look(id, {"bright":"on"})
	later.sim.step()
	late.refresh()
	_check(late.style_of(id).bright, "次の刻みで未登録の見た目を更新")
	later.sim._note_classic_look(65535, {"bright":"on"})
	later.sim._note_classic_look(65536, {"bright":"on"})
	later.sim._note_classic_look(135470, {"bright":"on","vt_native_anime_clock":true})
	_check(late.style_of(65535).bright and late.style_of(65536).bright and late.style_of(135470).bright, "直接表の境界と高い番号の加算表示")
	_check(later.sim.classic_part_looks.size()==65536 and later.sim.classic_extra_looks.size()==2,"飛び番は配列を広げず登録")
	_check(later.sim.classic_native_anime_parts.has(135470), "高い番号の連番も記録")
	late.free()
	# 先頭の参照に定義がない場合も同じ番号の次の参照を確認する。
	var test_view = FakeView.new()
	test_view.sim = {"classic_part_looks":[],"_classic_ref_index":{"missing#p":77777,"found#p":77777},"_classic_skills":{"found":{"parts":{"p":{"bright":1}}}}}
	layer.view = test_view
	_check(layer._part_fields(77777).get("bright")==1,"同番号の別参照から見た目を取得")
	_check(layer._part_fields(77778).is_empty(),"未登録の番号")
	test_view.sim._classic_ref_index["found#new"] = 77778
	test_view.sim._classic_skills.found.parts["new"] = {"bright":2}
	_check(layer._part_fields(77778).get("bright")==2,"追加した参照が次の照会に反映される")
	layer.free()

	# 見た目の欄は計算に入らない：欄の有無で弾の動きは同じ。
	var plain := _make_sim()
	plain.classic_part_looks = []
	var with_looks := _make_sim()
	for i in 120:
		plain.step()
		with_looks.step()
	_check(plain.native.checksum() == with_looks.native.checksum(), "見た目の欄は戦闘の計算を変えない")


func _lua(sim: Sim, source: String, attacker: int, target: int) -> String:
	var hit := HitLua.new()
	hit.compile("run", source)
	var result := hit.evaluate("run", 0.0, sim.tick, sim._skill_hit_effects, attacker, target, sim._hit_lua_read,
		sim._lua_context("hit"))
	if String(result.problem).is_empty():
		sim._apply_lua_result(result, attacker, target, sim.utype[attacker], [])
	return String(result.problem)
