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
	var max_hp := PackedFloat32Array([100.0, 100.0])
	var utype := PackedInt32Array([0, 1])
	var types: Array = []
	var left := 300

	func rate() -> int:
		return 30

	func time_limit_ticks() -> int:
		return 300 * 30

	func remaining_seconds() -> int:
		return left


func _run(talk: Talk, sim: FakeSim, seconds: float) -> Array:
	var out := []
	for i in int(seconds / sim.dt):
		for said in talk.step(sim, 25.0):
			out.append(said)
	return out


func _unit_rules() -> void:
	_check(Talk.has_talk({"talk": TALK}) and not Talk.has_talk({"talk": {}}) and not Talk.has_talk({}), "talk の有る無しを見分ける")
	var sim := FakeSim.new()
	sim.types = [{"talk": TALK, "strength": 100}, {"strength": 100}]
	var talk := Talk.new()
	talk.setup(sim.types, {"talk_mood": {"opening": false}}, 1)
	_check(talk.active, "talk を持つ兵種があれば動く")
	var said := _run(talk, sim, 8.0)
	_check(not said.is_empty(), "始めのうちは advance の台詞を話す")
	_check(said.all(func(s): return s[0] == 0), "操作する軍（auto でない軍）の兵は話さない")
	_check(said.all(func(s): return s[1] in TALK.advance), "advance の台詞から選ぶ")
	# 戦力の比（敵÷自軍）で方針を決める。始めのうちの前進は外して確かめる。
	var ratio := Talk.new()
	ratio.setup(sim.types, {"talk_mood": {"opening": false, "early_checks": 0, "gap_min": 0, "gap_max": 1}}, 5)
	sim.types[0]["strength"] = 300
	_check(ratio._raw_mode(sim, 0) == 3, "敵÷自軍が小さい（0.33）と push の番号 3")
	said = _run(ratio, sim, 10.0)
	_check(said.any(func(s): return s[1] == "押している"), "push の台詞を話す")
	sim.types[0]["strength"] = 50
	_check(ratio._raw_mode(sim, 0) == 8, "敵÷自軍が大きい（2）と back の番号 8")
	said = _run(ratio, sim, 10.0)
	_check(said.any(func(s): return s[1] == "押されている"), "back の台詞を話す")
	sim.types[0]["strength"] = 100
	_check(ratio._raw_mode(sim, 0) == 1, "五分（1）は even の番号 1")
	_check(ratio._recode(sim, 0, 1) == 1, "残り時間が多ければ五分のまま")
	sim.left = 30
	_check(ratio._recode(sim, 0, 1) == 6, "残り時間が少ない（2割より下）と五分は前進に置き換える")
	sim.left = 300
	var early := Talk.new()
	early.setup(sim.types, {}, 6)
	early._checks[0] = 1
	_check(early._recode(sim, 0, 8) == 6, "見直しが始めのうち（10回まで）は前進に置き換える")
	sim.types[1].erase("strength")
	_check(Talk.strength(sim, 1) == 100.0, "strength が無い兵種は最大体力を戦力にする")
	sim.types[1]["strength"] = 100
	# 技の台詞の後は待つ：方針が変わってすぐ技の台詞を話すと、待ちの間は話さない。
	var held := Talk.new()
	held.setup(sim.types, {"talk_mood": {"opening": false, "skill_hold_frames": 100000}}, 2)
	held.step(sim, 25.0)
	held.on_skill_line(0, 25.0)
	_check(_run(held, sim, 20.0).is_empty(), "技の台詞の後は待ちの間、戦況の台詞を話さない")
	# 声の履歴：話した声は続けて選ばない。間隔の印があれば話さない。声の無い台詞は履歴に入れない。
	var voiced := {"talk": {"push": [["押せ@v1", "まだだ@v2"]]}, "strength": 100}
	var keep_types: Array = sim.types
	sim.types = [voiced, {"strength": 100}]
	var picker := Talk.new()
	picker.setup(sim.types, {"talk_mood": {"gap_min": 0, "gap_max": 1, "draws": 50}}, 3)
	var last := ""
	var repeats := 0
	for i in 20:
		var text := picker._pick(sim, 0, "push")
		if not text.is_empty() and text == last:
			repeats += 1
		if not text.is_empty():
			last = text
	_check(repeats == 0, "話した声は続けて選ばない")
	var gap := Talk.new()
	gap.setup(sim.types, {"talk_mood": {"gap_min": 3, "gap_max": 4, "draws": 50}}, 3)
	var first_text := gap._pick(sim, 0, "push")
	_check(not first_text.is_empty() and gap._heard[0].size() == 1 and not gap._heard[0].has(Talk.GAP),
		"履歴が空のときは選んで声を入れるだけ（間隔の印は付けない）")
	var second := gap._pick(sim, 0, "push")
	_check(not second.is_empty() and second != first_text and gap._pick(sim, 0, "push").is_empty(), "2回目からは話した後に間隔の印が付き、その間は話さない")
	_check(Talk.voice_of("台詞 @v1") == "v1" and Talk.voice_of("声なし") == "", "履歴は @ の後ろの声で覚える（声が無ければ覚えない）")
	sim.types = keep_types
	# 候補：talk_chance が 0 の兵種は戦況の台詞を話さない。書かなければ候補。
	var chance := Talk.new()
	chance.setup(sim.types, {}, 8)
	_check(chance._is_candidate(sim, 0), "talk_chance を書かなければ候補")
	sim.types[0]["talk_chance"] = 0
	var none := Talk.new()
	none.setup(sim.types, {"talk_mood": {"opening": false}}, 8)
	_check(_run(none, sim, 30.0).is_empty(), "talk_chance が 0 なら戦況の台詞を話さない")
	sim.types[0].erase("talk_chance")
	# 台詞の組：組のどれかから選ぶ。古い形（台詞の配列）も読める。
	sim.types[0]["talk"] = {"push": [["組1の台詞"], ["組2の台詞"]]}
	var sets := Talk.new()
	sets.setup(sim.types, {"talk_mood": {"gap_min": 0, "gap_max": 1}}, 9)
	var seen := {}
	for i in 40:
		sets._heard.clear()
		seen[sets._pick(sim, 0, "push")] = true
	_check(seen.has("組1の台詞") and seen.has("組2の台詞"), "台詞の組のどれかから選ぶ")
	# 始まりの台詞は声付きだけ
	var opening := Talk.new()
	sim.types[0]["talk"] = {"hold": ["声なし"], "advance": ["声なし"], "even": ["声なし"], "push": ["声なし"], "back": ["声なし"]}
	opening.setup(sim.types, {}, 4)
	_check(opening._opening(sim).is_empty(), "声の無い台詞は始まりに話さない")
	sim.types[0]["talk"] = {"hold": ["声あり@v"], "advance": ["声あり@v"], "even": ["声あり@v"], "push": ["声あり@v"], "back": ["声あり@v"]}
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
