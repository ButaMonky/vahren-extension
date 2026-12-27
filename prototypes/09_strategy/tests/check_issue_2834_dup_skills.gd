# #2834 系統D：兵種の技（classic_skills）と人材のほかの技（#1112、leader_extra_skills）に同じ技 ID があるとき、
#   二重に登録しないことを画面なしで確かめる。今までは同じ技を2回登録したので、
#   ① 枠（主1＋ほか31）を同じ技が食い、後ろの別の技が落ちた。② 必殺技（special）を登録ごとに数え、1回のはずが2回使えた。
#   名前が違う技・別の変種（#2295）はまとめない。技 ID が同じ物だけ。
#   戦場と技の作りは tests/check_issue_2672_learn_skills.gd を使う（技は弾の幅で区別する）。
# 使い方：godot --headless --audio-driver Dummy --path . --script res://tests/check_issue_2834_dup_skills.gd
extends "res://tests/check_issue_2672_learn_skills.gd"

const FULL := 31   # 兵種の技の数（主1＋ほか30。残りの枠は1つ）
const BONUS := 41  # 枠の最後に入るはずの別の技の幅
const SPECIAL := 43


func _initialize() -> void:
	data = Loader.load_all()
	for combat: String in ["vt", "ex"]:
		_check_slot(combat)
	# 必殺技を使う判断（special_allowed）は新方式の戦闘（vt）の攻撃AIだけが使うので、vt だけで見る。
	_check_special("vt")
	print("同じ技の二重登録（#2834 D）　成功 %d、失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


# 届かない技（幅 11）を兵種の技の数だけと、届く技 bonus と、必殺技 sp（1回の戦闘で1回）。
func _skills() -> Dictionary:
	var out := super._skills()
	for i in FULL:
		var near := _graph(11)
		near.parts.bolt.check = 30
		near.parts.bolt.range = 30
		out["s%d" % i] = near
	out["bonus"] = _graph(BONUS)
	var sp := _graph(SPECIAL)
	sp.parts.bolt["special"] = 1
	out["sp"] = sp
	return out


func _extra(id: String) -> Dictionary:
	var skills := _skills()
	return {"id": id, "skill": skills[id], "classic": Classic.resolve(skills[id], id, skills)}


# 弾ごとの幅を、撃った回数として数える（同じ弾は最初の刻みだけ数える）。
func _volleys(sim: Sim, unit: int, width: int, ticks: int) -> int:
	var count := 0
	var before := false
	for tick in ticks:
		sim.step()
		var now := false
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		for i in range(0, shots.size(), 8):
			now = now or (int(shots[i + 7]) == unit and int(shots[i + 5]) == width)
		if now and not before:
			count += 1
		before = now
	return count


# ①：兵種の技 31 個（枠の残り1）、人材のほかの技は先頭が兵種と同じ s0、次が bonus。bonus が残り1枠に入る。
func _check_slot(combat: String) -> void:
	var own: Array = []
	for i in FULL:
		own.append("s%d" % i)
	var row := {"leader_extra_skills": [_extra("s0"), _extra("bonus")]}
	var sim := _make(combat, {"classic_skills": own}, row)
	var fired := _fired(sim, 0, 600)
	_check(fired.has(BONUS), "%s 同じ技 s0 は二重に登録せず、残りの枠に bonus が入って撃つ %s" % [combat, fired])
	# 対照：重なりが無ければ、今までどおり bonus は入る。
	var plain := _make(combat, {"classic_skills": own}, {"leader_extra_skills": [_extra("bonus")]})
	_check(_fired(plain, 0, 600).has(BONUS), "%s 対照：重なりが無ければ bonus を撃つ" % combat)
	# 人材の1つ目の技 s0 と leader_classic_more（s1〜s30）の道。s0〜s30 は中身が同じなので、ID で見分けないと取り違える。
	var skills := _skills()
	var more: Array = []
	for i in range(1, FULL):
		more.append(_extra("s%d" % i))
	var person := {"leader_skill_id": "s0", "leader_skill": skills.s0, "leader_classic": Classic.resolve(skills.s0, "s0", skills),
		"leader_classic_more": more, "leader_extra_skills": [_extra("s1"), _extra("bonus")]}
	var own_more := _make(combat, {"classic_skills": []}, person)
	var got := _fired(own_more, 0, 600)
	_check(got.has(BONUS), "%s leader_classic_more と同じ技 s1 も重ねず、bonus を撃つ %s" % [combat, got])


# ②：兵種の技 sp（必殺技、1回）を人材のほかの技にも持つ。戦闘中に撃つのは1回だけ。
#   必殺技を使う判断は攻撃AI「自動」で、動かない的でも試せる印 test_special_target を的に付ける（tests/check_attack_ai.gd と同じ）。
func _check_special(combat: String) -> void:
	var ai := {"vt": {"army_retreat": false, "frames_per_sec": 30, "attack_ai": ["auto", "cautious"]}}
	var sim := _make(combat, {"classic_skills": ["sp"]}, {"leader_extra_skills": [_extra("sp")]}, ai)
	var count := _volleys(sim, 0, SPECIAL, 1500)
	_check(count == 1, "%s 同じ必殺技を二重に持っても1回だけ撃つ（%d 回）" % [combat, count])
	var one := _make(combat, {"classic_skills": ["sp"]}, {}, ai)
	var single := _volleys(one, 0, SPECIAL, 1500)
	_check(single == 1, "%s 対照：1つだけ持つなら1回（%d 回）" % [combat, single])


# 的に test_special_target を付けるほかは、元の _make と同じ。
func _make(combat: String, hero: Dictionary, row := {}, extra_stage := {}, troop := {}) -> Sim:
	var saved: Dictionary = data.units.soldier
	data.units.soldier = saved.merged({"test_special_target": true}, true)
	var sim := super._make(combat, hero, row, extra_stage, troop)
	data.units.soldier = saved
	return sim
