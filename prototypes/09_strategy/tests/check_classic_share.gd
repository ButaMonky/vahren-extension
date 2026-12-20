# #2126 原作式のリーダースキル・アシストスキル：部隊ごとに隊長と部下の技を分け合う（scripts/classic_share.gd）。
#   自作の数値だけを使う。
# 使い方：godot --headless --path . --script res://tests/check_classic_share.gd
extends SceneTree

const Share := preload("res://scripts/classic_share.gd")
const Combat := preload("res://scripts/combat_skill.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Map := preload("res://scripts/battle_map.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	var skills := {
		"main_l": _skill("main_l", 3), "ls_a": _skill("ls_a", 5), "ls_hi": _skill("ls_hi", 6), "ls_front": _skill("ls_front", 9),
		"own_t": _skill("own_t", 1), "as_t": _skill("as_t", 0), "as_hi": _skill("as_hi", 2), "ls_a__mute": _skill("ls_a", 5),
	}
	var defs := {
		"cap": {"name": "隊長", "classic_skills": ["main_l", "ls_a", "ls_hi", "ls_front"], "classic_level": 10,
			"classic_leader_marks": {"ls_a": 1, "ls_hi": 3, "ls_front": -1}},
		"man": {"name": "兵", "classic_skills": ["own_t", "as_t", "as_hi"], "classic_level": 1,
			"classic_assist_marks": {"as_t": 5, "as_hi": 20}},
		"plain": {"name": "技の無い兵"},
	}
	var squads := [{"leader": "cap", "troops": [{"type": "man", "count": 3}], "team": 0}]
	var out := Share.share(squads, defs, skills)
	var troop: Dictionary = out.squads[0].troops[0]
	var troop_def: Dictionary = out.unit_defs.get(troop.type, {})
	_check(String(troop.type) == "man@cap" and int(troop.count) == 3, "部下は技を足した兵種の写しに替わる（%s）" % troop.type)
	# 足すのは部下のレベル（1）以上の印の技だけ（ls_hi は 3 なので足さない）。N < 0 は前に差し込み、最後に sortkey の順。
	_check(troop_def.get("classic_skills") == ["as_t", "own_t", "as_hi", "ls_a__mute", "ls_front"],
		"部下の技：隊長のリーダースキルをレベルの条件で足し、sortkey の順に並べる（%s）" % [troop_def.get("classic_skills")])
	_check(defs.man.classic_skills == ["own_t", "as_t", "as_hi"] and squads[0].troops[0].type == "man", "作品のデータは変えない")
	# アシスト：隊長のレベル（10）以上の印の技（as_t は 5、as_hi は 20）。
	var cap: Dictionary = out.squads[0]
	var more: Array = cap.get("leader_classic_more", [])
	var ids: Array = [cap.get("leader_skill_id")] + more.map(func(e: Dictionary) -> String: return e.id)
	_check(ids == ["as_t", "main_l", "ls_a", "ls_hi", "ls_front"], "隊長の技：部下のアシストスキルを足して並べ直す（%s）" % [ids])
	_check(Combat.valid(cap.leader_skill) and more.all(func(e: Dictionary) -> bool: return Combat.valid(e.skill)),
			"共有後の先頭と後続は全て個人技として登録できる")
	_check(skills.as_t.sortkey == 0 and skills.main_l.sortkey == 3 and skills.ls_front.sortkey == 9,
			"再共有に使う元の技表には並べ替えの値を残す")
	_check(Share._id_of({"skill": more[0].skill}, skills) == "main_l",
			"ID のない旧編成も並べ替え専用の欄を除いて照合する")
	# 部隊の leader_level が兵種のレベルより強い（1 なら as_t の 5 に届かない）。
	var low := Share.share([{"leader": "cap", "leader_level": 1, "troops": [{"type": "man", "count": 1}]}], defs, skills)
	_check(not low.squads[0].has("leader_classic_more"), "部隊の leader_level が低いとアシストスキルは付かない")
	# 印が無ければ、受け取った物をそのまま返す。
	var none := Share.share([{"leader": "plain", "troops": [{"type": "plain", "count": 2}]}], defs, skills)
	_check(is_same(none.squads[0], {}) == false and none.squads[0].troops[0].type == "plain", "印が無い部隊は変えない")
	_check(Share.base_id("ls_a__mute") == "ls_a" and Share.base_id("ls_a") == "ls_a", "台詞違いの写しは同じ技とみなす")
	# 情報パネルの「付いた技」。
	var troop_lines := Share.given_lines(squads[0], defs, skills, 0)
	_check(troop_lines == [["隊長から付く技：", ["ls_a", "ls_front"]]], "部下のパネル：隊長から付く技（%s）" % [troop_lines])
	var leader_lines := Share.given_lines(squads[0], defs, skills, -1)
	_check(leader_lines == [["部下から付く技：", ["as_t"]]], "隊長のパネル：部下から付く技（%s）" % [leader_lines])
	_check(Share.given_lines({"leader": "plain", "troops": []}, defs, skills, -1).is_empty(), "付く技が無ければ出さない")
	# 戦闘：部下の型に隊長の技が付き、戦闘中のパネルにも出せる。
	var data := Loader.load_all()
	var units: Dictionary = data.units.duplicate(true)
	for id: String in defs:
		units[id] = data.units.soldier.merged(defs[id], true)
	# 補正後の型に技の名前だけが残る退行を防ぐ。ほかの技は届かない距離に置く。
	units.man.classic_status = [{"type": 1, "attr": "attack", "direct": true, "time": 3}]
	for id: String in defs:
		units[id].speed = 80
		units[id].move = 0
	units.plain.hp = 1000
	units.plain.attack = 0
	skills.ls_a__mute.parts.p.range = 999
	skills.ls_a__mute.parts.p.check = 999
	var map := Map.new()
	map.setup(Map.blank_dict(30, 20), data.terrains, data.rules, data.objects)
	var stage := {"_owners": ["a", "b"], "_attack_team": 0, "_battle_transform_skills": skills, "combat": "vt",
		"squads": [{"team": 0, "leader": "cap", "x": 4, "y": 10, "facing": [1, 0], "troops": [{"type": "man", "count": 2}]},
			{"team": 1, "leader": "plain", "x": 24, "y": 10, "facing": [-1, 0], "troops": []}]}
	stage.vt = {"army_retreat": false}
	stage._disable_unit_retreat = true
	var rules: Dictionary = data.rules.duplicate(true)
	rules["combat"] = "vt"
	var sim := Sim.new()
	sim.setup(map, stage, units, rules, 5, [], EffectData.effects_v2(data.effects), data.move_types)
	_check("man@cap" in sim.type_ids, "戦闘で部下の型が技を足した写しになる（%s）" % [sim.type_ids])
	var troop_unit := -1
	for i in sim.utype.size():
		if sim.type_ids[sim.utype[i]] == "man@cap":
			troop_unit = i
	_check(troop_unit >= 0 and sim.given_skill_lines(troop_unit) == troop_lines, "戦闘中のパネルにも隊長から付く技を出せる")
	_check(stage.squads[0].troops[0].type == "man", "戦闘の設定（作品のデータ）は変えない")
	sim.set_auto(0, true)
	var fired := false
	for frame in 600:
		sim.step()
		var shots: PackedFloat32Array = sim.native.get_classic_shots()
		for i in range(0, shots.size(), 8):
			if int(shots[i + 7]) == troop_unit:
				fired = true
		if fired: break
	_check(fired, "補正のある部下も共有された技を戦闘で使える")
	# 隊長の持つ技は届かない。部下から借りた長射程の技が登録された場合だけ撃てる。
	skills.as_t.parts.p.check = 999
	skills.as_t.parts.p.range = 999
	skills.as_t.parts.p.w = 19
	var assisted := Sim.new()
	assisted.setup(map, stage, units, rules, 5, [], EffectData.effects_v2(data.effects), data.move_types)
	assisted.set_auto(0, true)
	var captain: int = assisted.squad_leader[assisted.stage_squad_ids[0]]
	var borrowed := false
	for frame in 300:
		assisted.step()
		var shots: PackedFloat32Array = assisted.native.get_classic_shots()
		for i in range(0, shots.size(), 8):
			if int(shots[i + 7]) == captain and shots[i + 5] == 19:
				borrowed = true
		if borrowed: break
	_check(borrowed, "隊長が sortkey 付きの共有表から受けたアシスト技を使える")
	# テスト編成で不要な技の一覧を削った時など、台詞なしの写しが残らない場合。
	# 入口と後続で別の声を持つ技を隊長・補正ありの部下の両方に使わせる。
	var shared := _skill("合図", 1)
	shared.parts.p.merge({"sound": "ui_decide", "msg": "合図@leader", "pair_next": ["child"],
		"range": 999, "check": 999}, true)
	shared.parts["child"] = {"func": "missile", "time": 2, "damage": -3, "msg": "応援@later", "sound": "ui_back"}
	units.cap.classic_skills = ["signal"]
	units.cap.classic_leader_marks = {"signal": 1}
	units.man.classic_skills = []
	stage._battle_transform_skills = {"signal": shared}
	var audio := Sim.new()
	audio.play_classic_sounds = true
	audio.setup(map, stage, units, rules, 5, [], EffectData.effects_v2(data.effects), data.move_types)
	audio.set_auto(0, true)
	audio.set_auto(1, false)
	var leader: int = audio.squad_leader[audio.stage_squad_ids[0]]
	var voices := {}
	var sounds := {}
	for frame in 600:
		audio.step()
		for e: Dictionary in audio.view_events:
			if e.get("type") == "sound":
				sounds[[e.unit, e.name]] = true
			if e.get("type") == "line" and not e.get("voice", "").is_empty():
				voices[[e.unit, e.voice]] = true
		audio.view_events.clear()
	_check(voices.size() == 2 and voices.has([leader, "leader"]) and voices.has([leader, "later"]), "入口と後続の声は隊長だけ（%s）" % [voices])
	_check(sounds.has([leader, "ui_decide"]) and sounds.has([troop_unit, "ui_decide"]) and sounds.has([troop_unit, "ui_back"]), "隊長・部下の効果音は維持（%s）" % [sounds])
	_check(shared.parts.p.msg == "合図@leader" and shared.parts.child.msg == "応援@later", "元の技の発話を書き換えない")
	print("check_classic_share: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("  失敗：", label)
	return ok


static func _skill(name: String, sortkey: int) -> Dictionary:
	return {"name": name, "kind": "classic", "entry": "p", "sortkey": sortkey,
		"parts": {"p": {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": 300, "range": 300, "speed": 6, "w": 8, "h": 8}}}
