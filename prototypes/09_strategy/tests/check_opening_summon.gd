# 通常戦闘。先にある召喚で枠を消費する前に、開幕動員を使えるかを試す。
# 動員（弾から出た召喚）は個人の召喚の上限に数えない（#2243）。
extends SceneTree

const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const Effects := preload("res://scripts/effect_data.gd")
const Status := preload("res://scripts/classic_status.gd")

var failures := 0


func _initialize() -> void:
	var data := Loader.load_all()
	_run(data, false)
	_run(data, true)
	_run(data, true, 0, 0)
	_run(data, true, 0, 2)
	_run(data, true, 0, 2, -2)
	_run(data, true, 2, 0, -2)
	print("check_opening_summon: 失敗 ", failures)
	quit(1 if failures else 0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		failures += 1
		print("失敗 ", label)


func _run(data: Dictionary, opening: bool, limit := 2, minimum := -1, modifier := 0) -> void:
	var first := {"func": "summon", "add": "other", "check": 500, "range": 32}
	var entry := {"func": "missile", "check": 500, "speed": 0, "time": 0, "damage": -3,
		"opening_summon": opening, "next_last": true, "next3": ["call"], "gun_delay": "start*10000"}
	var skills := {
		"one": {"kind": "classic", "name": "先頭", "entry": "start", "parts": {"start": first}},
		"two": {"kind": "classic", "name": "動員", "entry": "start", "parts": {"start": entry,
			"call": {"func": "summon", "add": "helper", "summon_level": 80}}},
	}
	var units: Dictionary = data.units.duplicate(true)
	var base: Dictionary = data.units.soldier.merged({"hp": 10000, "atk": 0, "magic": 200, "mprec": 4, "speed": 100, "move": 0.0}, true)
	units.caller = base.merged({"summon_max": limit, "classic_skills": ["one", "two"]}, true)
	if modifier != 0:
		units.caller.classic_status = [{"type":1,"attr":"summon_max","time":modifier}]
	units.other = base
	units.helper = base.merged({"classic_personal_base": true, "classic_status": [
		{"type": 1, "add2": "hp,magic", "time": -10},
		{"type": 1, "add2": "magic,mprec", "direct": true, "yorozu": "magic*30,mprec*2"},
		{"type": 0, "attr": "magic", "time": 5}]})
	var prepared := Status.personal_bases(units)
	_check(prepared.helper.magic == 210 and prepared.helper.classic_status.size() == 1, "個人だけを先に適用")
	_check(Status.leader_parts(prepared.helper.classic_status, []).is_empty(), "直接編成で二重に加算しない")
	_check(units.helper.magic == 200 and units.helper.classic_status.size() == 3, "元の兵種は不変")
	var stage := {"combat": "vt", "vt": {"army_retreat": false}, "_battle_transform_skills": skills,
		"_owners": ["a", "b"], "_attack_team": 0, "squads": [
			{"team": 0, "leader": "caller", "x": 6, "y": 8, "facing": [1, 0], "hold": true, "troops": []},
			{"team": 1, "leader": "soldier", "x": 14, "y": 8, "facing": [-1, 0], "hold": true, "troops": []}]}
	if minimum >= 0:
		stage.vt.unit_summon_min = minimum
	var board := Map.new()
	board.setup(Map.blank_dict(28, 24), data.terrains, data.rules, data.objects)
	var sim := Sim.new()
	sim.setup(board, stage, units, data.rules.duplicate(true), 43, [], Effects.effects_v2(data.effects), data.move_types)
	for side in 2:
		sim.set_auto(side, false)
	for tick in 900:
		sim.step()
	# 初期値の置換は補正より先。上限0でも弾発の動員1人を残し、直接召喚だけ止める。
	var adjusted := (minimum if limit == 0 else limit) + modifier
	if adjusted == 0:
		_check(sim.n == 3 and sim.type_ids[sim.utype[2]] == "helper",
			"個人上限0で動員だけ通る（初期%d 代替%d 補正%d、実測%d体）" % [limit, minimum, modifier, sim.n - 2])
		return
	# 弾から出た動員（原作 0x54DF0D）は個人の上限に数えない（#2243）。直接の召喚が上限まで＋動員1人。
	# 作者の実機の確認：動かない大図書館（summon_max 2）1体で、自分の賢者の石2体＋動員兵の石1体＝計3体。
	_check(sim.n == 3 + adjusted, "開幕動員 %s で直接の召喚%d体＋動員1人（実測%d体）" % [opening, adjusted, sim.n - 2])
	if sim.n < 4:
		return
	_check(sim.type_ids[sim.utype[2]] == ("helper" if opening else "other"), "最初の召喚先")
	_check(sim.type_ids[sim.utype[3]] == "other", "動員後は通常の順番")
	if opening:
		var child: Dictionary = sim.types[sim.utype[2]]
		_check(child.magic == 210 and child.mprec == 6 and sim.max_hp[2] == 9000, "出現した個体に能力補正")
