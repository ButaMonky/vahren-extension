# 戦況の台詞（兵種の talk、scripts/battle_talk.gd）。自作の文字と数値だけを使う。
#   方針が変わったコンピュータの軍の兵が、その方針の台詞を話す・操作する軍は話さない・始まりの台詞は声付きだけ・
#   技の台詞の後は待つ・最近の台詞を避ける・戦闘の結果（照合値）を変えない。
# 使い方：godot --headless --path . --script res://tests/check_battle_talk.gd
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Talk := preload("res://scripts/battle_talk.gd")
const EffectData := preload("res://scripts/effect_data.gd")

const TALK := {
	"advance": ["前へ出るぞ", "進め"],
	"push": ["押している"],
	"even": ["五分だ"],
	"back": ["押されている"],
}

var passed := 0
var failed := 0
var data := {}


func _initialize() -> void:
	data = Loader.load_all()
	_unit_rules()
	_battle()
	print("check_battle_talk: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


# 台詞の係だけを、作り物の戦闘で動かす。
class FakeSim:
	var n := 2
	var dt := 1.0 / 30.0
	var winner := -1
	var auto_teams := [true, false]
	var alive := PackedByteArray([1, 1])
	var team := PackedInt32Array([0, 1])
	var hp := PackedFloat32Array([100.0, 100.0])
	var utype := PackedInt32Array([0, 0])
	var types: Array = []


func _run(talk: Talk, sim: FakeSim, seconds: float) -> Array:
	var out := []
	for i in int(seconds / sim.dt):
		for said in talk.step(sim, 25.0):
			out.append(said)
	return out


func _unit_rules() -> void:
	_check(Talk.has_talk({"talk": TALK}) and not Talk.has_talk({"talk": {}}) and not Talk.has_talk({}), "talk の有る無しを見分ける")
	var sim := FakeSim.new()
	sim.types = [{"talk": TALK}]
	var talk := Talk.new()
	talk.setup(sim.types, {"talk_mood": {"opening": false}}, 1)
	_check(talk.active, "talk を持つ兵種があれば動く")
	var said := _run(talk, sim, 8.0)
	_check(not said.is_empty(), "始めの方針（advance）の台詞を話す")
	_check(said.all(func(s): return s[0] == 0), "操作する軍（auto でない軍）の兵は話さない")
	_check(said.all(func(s): return s[1] in TALK.advance), "advance の台詞から選ぶ")
	# 体力の差で push・back
	sim.hp = PackedFloat32Array([300.0, 100.0])
	said = _run(talk, sim, 14.0)
	_check(said.any(func(s): return s[1] == "押している"), "自軍の体力が多いと push の台詞")
	sim.hp = PackedFloat32Array([50.0, 100.0])
	said = _run(talk, sim, 14.0)
	_check(said.any(func(s): return s[1] == "押されている"), "自軍の体力が少ないと back の台詞")
	# 技の台詞の後は待つ：方針が変わってすぐ技の台詞を話すと、待ちの間は話さない。
	var held := Talk.new()
	held.setup(sim.types, {"talk_mood": {"opening": false, "skill_hold_frames": 100000, "advance_frames": 0}}, 2)
	sim.hp = PackedFloat32Array([100.0, 100.0])
	held.step(sim, 25.0)
	held.on_skill_line(0, 25.0)
	_check(_run(held, sim, 20.0).is_empty(), "技の台詞の後は待ちの間、戦況の台詞を話さない")
	# 最近の台詞を避ける：台詞が2つなら、続けて同じ物を選ばない。
	var picker := Talk.new()
	picker.setup(sim.types, {"talk_mood": {"remember": 1, "retry": 50}}, 3)
	var last := ""
	var repeats := 0
	for i in 20:
		var text := picker._pick(sim, 0, "advance")
		if text == last:
			repeats += 1
		last = text
	_check(repeats == 0, "最近話した台詞は選び直す")
	# 始まりの台詞は声付きだけ
	var opening := Talk.new()
	sim.types = [{"talk": {"hold": ["声なし"], "advance": ["声なし"], "even": ["声なし"], "push": ["声なし"], "back": ["声なし"]}}]
	opening.setup(sim.types, {}, 4)
	_check(opening._opening(sim).is_empty(), "声の無い台詞は始まりに話さない")
	sim.types = [{"talk": {"hold": ["声あり@v"], "advance": ["声あり@v"], "even": ["声あり@v"], "push": ["声あり@v"], "back": ["声あり@v"]}}]
	opening.setup(sim.types, {}, 4)
	var first := opening._opening(sim)
	_check(first.size() == 2 and first[1] == "声あり@v", "声の付いた台詞を始まりに1つ話す")


func _make_sim(with_talk: bool, play: bool) -> Sim:
	var units: Dictionary = data.units.duplicate(true)
	units["tk_a"] = data.units.soldier.merged({"name": "話す兵", "hp": 500}, true)
	if with_talk:
		units["tk_a"]["talk"] = TALK
	var map := Map.new()
	map.setup(Map.blank_dict(40, 24), data.terrains, data.rules, data.objects)
	var squads := [
		{"team": 0, "leader": "tk_a", "x": 4, "y": 12, "facing": [1, 0], "troops": [{"type": "tk_a", "count": 2}]},
		{"team": 1, "leader": "soldier", "x": 30, "y": 12, "facing": [-1, 0], "troops": [{"type": "soldier", "count": 2}]},
	]
	var stage := {"_owners": ["tk_x", "tk_y"], "_attack_team": 0, "squads": squads}
	var rules: Dictionary = data.rules.duplicate(true)
	rules["time_limit_sec"] = 60
	var sim := Sim.new()
	sim.play_classic_sounds = play
	sim.setup(map, stage, units, rules, 11, [], EffectData.effects_v2(data.effects), data.move_types)
	return sim


func _battle() -> void:
	var lines := 0
	var talking := _make_sim(true, true)
	for i in 900:
		talking.step()
		for ev in talking.view_events:
			if ev.get("type") == "line":
				lines += 1
		talking.view_events.clear()
	_check(lines > 0, "戦闘の中で戦況の台詞が知らせに出る")
	var quiet := _make_sim(false, true)
	for i in 900:
		quiet.step()
	_check(talking.checksum() == quiet.checksum(), "台詞は戦闘の結果を変えない")
