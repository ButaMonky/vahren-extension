# 物が弾を止める（blocks_shots、#3117）・物の後ろの兵を守る（cover、#3118）：本物の戦闘（battle_sim）で確かめる。
# 青と赤の弓兵（その場で止まる）を5マス離して向かい合わせ、間に物を置く。
# ・物が無い／blocks_shots の無い壁なら矢が当たる。blocks_shots の壁なら当たらない。
# ・壊れる壁は、壊れた後は止めない（定義の broken に書いていないので）。
# ・遮蔽 50% の土嚢の後ろの弓兵は、矢のダメージが半分になる（撃っている側は減らない）。
# ・マスの値を作る係（object_shots.gd）：高さ・歩ける物・壊れた物・浮かせた物。
# ・CPU の弓の狙い：一番近い敵が壁の向こうなら、線の通る敵を撃つ。線の通る敵がいなければ、攻めて行く弓は
#   壁の切れ目を回って進み、壁に撃ち続けない（止められた弾の数 get_shots_blocked で数える）。
# ・複数の技を持つ兵（近接＋弓）・原作式の技の兵も同じ（狙いを決めるとき、線を見る技をまとめて見る）。
#   狙いの試験では、壁の向こうの敵に当たった回数も数える。
# ・原作式の弾そのもの：原作の動き（move_style classic、線を見ずに一番近い敵を狙う）の原作式の矢の兵が、
#   blocks_shots の壁の向こうの敵を撃っても矢は壁で消える（当たらない・止められた弾に数える）。
#   原作式の山なりの弾（throw）は高さ 12 の壁を越えて当たり、高さ 25 の塔には止められる。
# ・止められた弾が物に当たる・爆発する（#3117 の続き）：原作の動き（線を見ずに狙う）の弓兵が、体力のある blocks_shots の壁の
#   向こうの赤を撃つと、矢は壁に当たり、壁の体力が壁を直に撃ったときと同じだけ減る。体力の無い壁・味方の壁は何も受けない。
#   Ex の山なりの範囲の弾は高い塔で止まった所で爆発し、手前の樽（体力のある物）と塔に当たる。
#   原作式の矢の next_last（爆発）は壁の所で出て、手前の樽に当たる。どちらも向こうの赤には当たらない。
# ・爆風は壁を越えない（#3117 の続き）：壁の手前で樽が壊れて爆発（break_blast）すると、手前の兵は傷つき、
#   壁の向こうの兵は無傷。壁が無ければ向こうの兵も傷つく。
# ・瓦礫の体力（broken の rubble_hp）：壊れた後も矢を止める瓦礫は、矢で削れて 0 になると矢を通す（その物に rubble_cleared、
#   マスの値も 0）。rubble_hp が無ければ止め続ける。途中保存から戻しても同じ刻みに削れきる。
# ・CPU（Ex の動き）の弓も瓦礫を削る（#3117 の続き）：壊れた後の瓦礫（rubble_hp）の向こうの敵を撃って削り、削れきったら当てる。
#   削れきると表示側へ object_state（state "cleared"）を知らせる。瓦礫の体力が無ければ今までどおり撃たない（止められた弾 0）。
# ・景観物（木）への物の爆発：壁の手前の樽が壊れて爆発すると、手前の木は傷つき、壁の向こうの木は無傷。壁が無ければ両方。
# ・削りきった瓦礫の絵（broken の cleared_image）：定義を読むときに絵を読み込み、足元が無ければ絵の下の真ん中。
#   燃え尽きた瓦礫は states.burnt の絵を先に見る。画面で描くか・消えるかは check_rubble_cleared_look.gd。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const ObjectShots := preload("res://scripts/object_shots.gd")
const SquadAuthoring := preload("res://scripts/strategy/squad_authoring.gd")
const Skill := preload("res://scripts/combat_skill.gd")
const ObjectStates := preload("res://scripts/object_states.gd")
const TilesetRes := preload("res://scripts/tileset.gd")

const BLUE := Vector2i(3, 6)
const RED := Vector2i(8, 6)

var passed := 0
var failed := 0
var data: Dictionary


func _initialize() -> void:
	data = Data.load_all()
	_check_grid_values()
	_check_owner_grid()
	var open := _run([], 120)
	_check(open.blue_hits > 0 and open.red_hits > 0, "物が無ければ両方の矢が当たる（青 %d・赤 %d 回）" % [open.blue_hits, open.red_hits])
	var plain := _run(_wall("test_plain_wall"), 120)
	_check(plain.blue_hits > 0 and plain.red_hits > 0, "blocks_shots の無い壁は矢を止めない")
	var wall := _run(_wall("test_shot_wall"), 120)
	_check(wall.blue_hits == 0 and wall.red_hits == 0 and wall.blue_hp == open.max_hp and wall.red_hp == open.max_hp,
		"blocks_shots の壁は両方の矢を止める（青 %d・赤 %d 回）" % [wall.blue_hits, wall.red_hits])
	var broken := _run(_wall("test_shot_wall_hp"), 240, 60)
	_check(broken.hits_before_break == 0 and broken.blue_hits + broken.red_hits > 0,
		"壊れる壁は壊れるまで止め、壊れた後は止めない（壊れる前 %d・後 %d 回）" % [broken.hits_before_break, broken.blue_hits + broken.red_hits])
	var cover := _run([{"id": "test_sandbag", "x": RED.x - 1, "y": RED.y}], 120)
	_check(open.red_first > 0.0 and absf(cover.red_first - open.red_first * 0.5) < 0.01,
		"土嚢（遮蔽 50%%）の後ろの弓兵は矢のダメージが半分（%.2f → %.2f）" % [open.red_first, cover.red_first])
	_check(cover.blue_first > 0.0 and is_equal_approx(cover.blue_first, open.blue_first),
		"土嚢の前で撃っている側（青）は減らない（%.2f）" % cover.blue_first)
	_check_aim()
	_check_aim_skills()
	_check_classic_bullets()
	_check_stopped_hits()
	_check_stopped_blasts()
	_check_blast_walls()
	_check_rubble()
	_check_ex_rubble()
	_check_scenery_blast()
	_check_cleared_art()
	print("物が弾を止める・守る：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 試験で使う物の定義
func _defs() -> Dictionary:
	var defs: Dictionary = data.objects.duplicate()
	defs.test_plain_wall = {"name": "壁", "cells": [[0, 0]], "passable": false, "height": 12}
	defs.test_shot_wall = {"name": "矢を止める壁", "cells": [[0, 0]], "passable": false, "height": 12, "blocks_shots": true}
	defs.test_shot_wall_hp = {"name": "壊れる壁", "cells": [[0, 0]], "passable": false, "height": 12, "blocks_shots": true, "hp": 50}
	defs.test_sandbag = {"name": "土嚢", "cells": [[0, 0]], "passable": true, "cover": 50}
	defs.test_shot_tower = {"name": "矢を止める塔", "cells": [[0, 0]], "passable": false, "height": 25, "blocks_shots": true}
	defs.test_hp_wall = {"name": "丈夫な壁", "cells": [[0, 0]], "passable": false, "height": 12, "blocks_shots": true, "hp": 400}
	defs.test_hp_target = {"name": "狙える丈夫な壁", "cells": [[0, 0]], "passable": false, "height": 12, "hp": 400, "siege_target": true}
	defs.test_hp_tower = {"name": "丈夫な塔", "cells": [[0, 0]], "passable": false, "height": 25, "blocks_shots": true, "hp": 400}
	defs.test_barrel = {"name": "樽", "cells": [[0, 0]], "passable": false, "height": 4, "hp": 100}
	defs.test_bomb = {"name": "火薬樽", "cells": [[0, 0]], "passable": false, "height": 4, "hp": 10, "break_blast": {"radius": 3, "damage": 300}}
	defs.test_rubble_wall = {"name": "削れる瓦礫の壁", "cells": [[0, 0]], "passable": false, "height": 12, "blocks_shots": true, "hp": 50,
		"broken": {"height": 6, "blocks_shots": true, "rubble_hp": 30}}
	defs.test_rubble_keeps = {"name": "削れない瓦礫の壁", "cells": [[0, 0]], "passable": false, "height": 12, "blocks_shots": true, "hp": 50,
		"broken": {"height": 6, "blocks_shots": true}}
	defs.test_tree = {"name": "木", "cells": [[0, 0]], "passable": true, "hp": 50, "scenery": true}
	return defs


# x=5 の縦一列に壁を並べる
func _wall(id: String) -> Array:
	var out: Array = []
	for y in 12:
		out.append({"id": id, "x": 5, "y": y})
	return out


# 戦闘を ticks 刻み回し、矢の当たった回数・最初のダメージ・残りの体力を返す。break_at 刻みで壁をすべて壊す。
func _run(objects: Array, ticks: int, break_at := -1, style := "") -> Dictionary:
	var raw := BattleMap.blank_dict(16, 12)
	raw.objects = objects
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, _defs())
	var stage := {"squads": [
		{"team": 0, "leader": "archer", "x": BLUE.x, "y": BLUE.y, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "archer", "x": RED.x, "y": RED.y, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	if style != "":
		for sq: Dictionary in stage.squads: sq["move_style"] = style
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 7, [], data.effects, data.move_types)
	sim.want_events = true
	var r := {"blue_hits": 0, "red_hits": 0, "blue_first": 0.0, "red_first": 0.0, "hits_before_break": 0}
	for t in ticks:
		if t == break_at:
			r.hits_before_break = r.blue_hits + r.red_hits
			r.blue_hits = 0
			r.red_hits = 0
			for s: Dictionary in sim.structures.list:
				sim.native.adjust_unit_hp(s.unit, -10000.0)
		sim.step()
		for e: Dictionary in sim.events:
			if e.type != "hit": continue
			if e.from == 0 and e.to == 1:
				r.red_hits += 1   # 赤が撃たれた
				if r.red_first == 0.0: r.red_first = float(e.dmg)
			elif e.from == 1 and e.to == 0:
				r.blue_hits += 1
				if r.blue_first == 0.0: r.blue_first = float(e.dmg)
	var hp: PackedFloat32Array = sim.native.get_hp()
	r.blue_hp = hp[0]
	r.red_hp = hp[1]
	r.max_hp = float(data.units.archer.hp)
	r.sim = sim
	return r


# CPU の弓の狙い。x=5 の y=0〜7 に blocks_shots の壁（y=8〜11 は切れ目）
func _check_aim() -> void:
	var gap_wall: Array = []
	for y in 8:
		gap_wall.append({"id": "test_shot_wall", "x": 5, "y": y})
	# 青（その場で止まる）から見て、近い赤は壁の向こう、遠い赤は線が通る
	var pick := _run_aim(gap_wall, [
		{"team": 0, "leader": "archer", "x": 3, "y": 3, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "archer", "x": 7, "y": 3, "facing": [-1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "archer", "x": 3, "y": 9, "facing": [0, -1], "troops": [], "hold": true},
	], 150)
	_check(pick.hits_on[1] == 0 and pick.hits_on[2] > 0 and pick.blocked == 0,
		"弓は壁の向こうの近い敵ではなく、線の通る遠い敵を撃つ（近 %d・遠 %d 回・止められた弾 %d）" % [pick.hits_on[1], pick.hits_on[2], pick.blocked])
	# 攻めて行く青（CPU）と、壁の向こうで止まっている赤：青は切れ目を回って進み、線が通ってから撃つ
	var walk := _run_aim(gap_wall, [
		{"team": 0, "leader": "archer", "x": 2, "y": 3, "facing": [1, 0], "troops": [], "hold": false},
		{"team": 1, "leader": "archer", "x": 8, "y": 3, "facing": [-1, 0], "troops": [], "hold": true},
	], 900)
	_check(walk.hits_on[1] > 0 and walk.blocked <= 2,
		"攻めて行く弓は壁を回って進み、線が通ってから撃つ（当てた %d 回・止められた弾 %d）" % [walk.hits_on[1], walk.blocked])


# 複数の技を持つ兵（近接＋弓）と原作式の矢の兵の狙い。x=5 の y=0〜7 に blocks_shots の壁（_check_aim と同じ）
func _check_aim_skills() -> void:
	var gap_wall: Array = []
	for y in 8:
		gap_wall.append({"id": "test_shot_wall", "x": 5, "y": y})
	var stab := Skill.spear("短い突き")
	stab.reach = 1.0
	var part := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": 600, "speed": 6, "w": 8, "h": 8, "range": 600}
	var skills := {"px_stab": stab, "px_arrow": Skill.homing_shot("遠矢"),
		"px_classic": {"name": "原作式の矢", "kind": "classic", "entry": "p", "parts": {"p": part}}}
	var cases := [
		["近接＋弓の兵", {"battle_skill": "px_stab", "battle_extra_skills": ["px_arrow"]}],
		["原作式の矢の兵", {"battle_skill": "px_classic"}],
	]
	for c: Array in cases:
		var person: Dictionary = c[1]
		var shooter := {"team": 0, "leader": "archer", "x": 3, "y": 3, "facing": [1, 0], "troops": [], "hold": true}
		SquadAuthoring.apply_person(shooter, person, skills, {}, {})
		var pick := _run_aim(gap_wall, [shooter,
			{"team": 1, "leader": "archer", "x": 7, "y": 3, "facing": [-1, 0], "troops": [], "hold": true},
			{"team": 1, "leader": "archer", "x": 3, "y": 9, "facing": [0, -1], "troops": [], "hold": true},
		], 150)
		_check(pick.hits_on[1] == 0 and pick.hits_on[2] > 0 and pick.blocked == 0,
			"%s は壁の向こうの近い敵ではなく、線の通る遠い敵を撃つ（近 %d・遠 %d 回・止められた弾 %d）" % [c[0], pick.hits_on[1], pick.hits_on[2], pick.blocked])
		var walker := shooter.duplicate(true)
		walker.x = 2
		walker.hold = false
		var walk := _run_aim(gap_wall, [walker,
			{"team": 1, "leader": "archer", "x": 8, "y": 3, "facing": [-1, 0], "troops": [], "hold": true},
		], 900)
		_check(walk.hits_on[1] > 0 and walk.blocked <= 2 and walk.through_wall == 0,
			"攻めて行く%s は壁を回って進み、線が通ってから撃つ（当てた %d 回・止められた弾 %d・壁越しに当たった %d）" % [c[0], walk.hits_on[1], walk.blocked, walk.through_wall])


# 原作式の弾そのものが物に止められる。青は原作の動き（線を見ずに一番近い敵を狙う）の原作式の技の兵、赤は x=5 の壁の向こうの弓兵
#   （今の動きなので線の止まる青は狙わない）。青の弾が赤に当たった回数と、止められた弾の数で確かめる。
func _check_classic_bullets() -> void:
	var straight := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": 600, "speed": 6, "w": 8, "h": 8, "range": 600}
	var thrown := straight.duplicate()
	thrown.movetype = "throw"
	var skills := {"px_classic": {"name": "原作式の矢", "kind": "classic", "entry": "p", "parts": {"p": straight}},
		"px_throw": {"name": "原作式の投げ石", "kind": "classic", "entry": "p", "parts": {"p": thrown}}}
	var cases := [
		# [名前, 技, 物, 当たるはずか]
		["原作式の矢・物なし", "px_classic", [], true],
		["原作式の矢・blocks_shots の壁", "px_classic", _wall("test_shot_wall"), false],
		["原作式の山なりの弾・高さ 12 の壁", "px_throw", _wall("test_shot_wall"), true],
		["原作式の山なりの弾・高さ 25 の塔", "px_throw", _wall("test_shot_tower"), false],
	]
	for c: Array in cases:
		var shooter := {"team": 0, "leader": "archer", "x": BLUE.x, "y": BLUE.y, "facing": [1, 0], "troops": [], "hold": true,
			"move_style": "classic"}
		SquadAuthoring.apply_person(shooter, {"battle_skill": c[1]}, skills, {}, {})
		var r := _run_aim(c[2], [shooter,
			{"team": 1, "leader": "archer", "x": RED.x, "y": RED.y, "facing": [-1, 0], "troops": [], "hold": true},
		], 150)
		if c[3]:
			_check(r.hits_on[1] > 0 and r.blocked == 0, "%s：当たる（%d 回・止められた弾 %d）" % [c[0], r.hits_on[1], r.blocked])
		else:
			_check(r.hits_on[1] == 0 and r.blocked > 0, "%s：弾は物で消えて当たらない（%d 回・止められた弾 %d）" % [c[0], r.hits_on[1], r.blocked])


# 止められた矢が体力のある壁に当たる。青は原作の動きの弓兵（線を見ずに一番近い敵＝壁の向こうの赤を狙う）。
func _check_stopped_hits() -> void:
	var archer := {"team": 0, "leader": "archer", "x": BLUE.x, "y": BLUE.y, "facing": [1, 0], "troops": [], "hold": true,
		"move_style": "classic"}
	var red := {"team": 1, "leader": "archer", "x": RED.x, "y": RED.y, "facing": [-1, 0], "troops": [], "hold": true}
	# ダメージの揺れ（damage_random）を切って、1回の量をそのまま比べる
	var kept_rules: Dictionary = data.rules
	data.rules = kept_rules.duplicate(true)
	data.rules.damage_random = 0.0
	# 比べる量：止めない・狙える壁（siege_target）を直に撃ったときの1回のダメージ
	var ref := _run_aim(_wall("test_hp_target"), [archer, red], 120)
	var hit := _run_aim(_wall("test_hp_wall"), [archer, red], 120)
	var bare := _run_aim(_wall("test_shot_wall"), [archer, red], 120)
	var own_wall := _wall("test_hp_wall")
	for ob: Dictionary in own_wall: ob.team = 0
	var own := _run_aim(own_wall, [archer, red], 120)
	data.rules = kept_rules
	_check(ref.object_hits > 0 and ref.object_first > 0.0, "壁を直に撃つと1回 %.2f（%d 回）" % [ref.object_first, ref.object_hits])
	_check(hit.hits_on[1] == 0 and hit.object_hits > 0 and hit.blocked == hit.object_hits and is_equal_approx(hit.object_first, ref.object_first)
			and is_equal_approx(hit.object_lost, hit.object_first * hit.object_hits),
		"体力のある壁に止められた矢は壁に当たり、直に撃ったときと同じだけ減る（%d 回・1回 %.2f・減った体力 %.2f・赤 %d 回）"
			% [hit.object_hits, hit.object_first, hit.object_lost, hit.hits_on[1]])
	_check(bare.hits_on[1] == 0 and bare.object_hits == 0 and bare.blocked > 0,
		"体力の無い壁に止められた矢は何にも当たらない（止められた弾 %d）" % bare.blocked)
	_check(own.hits_on[1] == 0 and own.object_hits == 0 and own.object_lost == 0.0 and own.blocked > 0,
		"味方（青）の壁に止められた矢は壁に当たらない（%d 回・止められた弾 %d）" % [own.object_hits, own.blocked])


# 止められた弾が止まった所で爆発する。青は原作の動きで、壁の向こうの赤を狙う。手前の樽（4, 7）は爆発だけが届く所。
func _check_stopped_blasts() -> void:
	var red := {"team": 1, "leader": "archer", "x": RED.x, "y": RED.y, "facing": [-1, 0], "troops": [], "hold": true}
	var barrel := {"id": "test_barrel", "x": 4, "y": 7}
	# Ex の山なりの範囲の弾：高さ 25 の塔で止まった所で爆発する
	var lob := {"name": "山なりの火の玉", "kind": "area_burst", "reach": 7.0, "radius": 1.5, "windup": 0.5, "arc_height": 4.0}
	# 原作式の矢：終わるとき（next_last）に大きな爆発（bom）を出す
	var arrow := {"func": "missile", "str": {"type": "attack", "pct": 50}, "check": 600, "speed": 6, "w": 8, "h": 8, "range": 600,
		"next": ["b"], "next_last": true}
	var blast := {"func": "missile", "str": {"type": "attack", "pct": 50}, "speed": 0, "w": 96, "h": 96, "bom": true, "time": 20}
	var skills := {"px_lob": lob, "px_blast": {"name": "原作式の火矢", "kind": "classic", "entry": "p", "parts": {"p": arrow, "b": blast}}}
	var cases := [
		["Ex の山なりの範囲の弾・体力のある塔", "px_lob", "test_hp_tower"],
		["Ex の山なりの範囲の弾・体力の無い塔", "px_lob", "test_shot_tower"],
		["原作式の爆発する矢・体力のある壁", "px_blast", "test_hp_wall"],
	]
	for c: Array in cases:
		var shooter := {"team": 0, "leader": "archer", "x": BLUE.x, "y": BLUE.y, "facing": [1, 0], "troops": [], "hold": true,
			"move_style": "classic"}
		SquadAuthoring.apply_person(shooter, {"battle_skill": c[1]}, skills, {}, {})
		var objects := _wall(c[2])
		objects.append(barrel)
		var r := _run_aim(objects, [shooter, red], 150)
		var barrel_hits: int = r.object_hits_at.get(Vector2i(4, 7), 0)
		var wall_hits: int = r.object_hits_at.get(Vector2i(5, RED.y), 0)
		var holds_hp: bool = (_defs()[c[2]] as Dictionary).has("hp")
		_check(r.hits_on[1] == 0 and r.blocked > 0 and barrel_hits > 0 and (wall_hits > 0) == holds_hp,
			"%s：止まった所で爆発し、手前の樽に当たる（樽 %d・壁 %d・赤 %d 回・止められた弾 %d）"
				% [c[0], barrel_hits, wall_hits, r.hits_on[1], r.blocked])


# 爆風は壁を越えない：火薬樽（4, 6）が壊れて半径 3 の爆発。手前の兵（3, 6）・壁の向こうの兵（6, 6）。青の兵は離れた所（14, 1）。
#   兵はみな近接でその場に止まる（爆発のほかには傷つかない）。
func _blast_run(with_wall: bool) -> Array:
	var objects: Array = _wall("test_shot_wall") if with_wall else []
	objects.append({"id": "test_bomb", "x": 4, "y": 6})
	var raw := BattleMap.blank_dict(16, 12)
	raw.objects = objects
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, _defs())
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 14, "y": 1, "facing": [-1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 3, "y": 6, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 6, "y": 6, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 7, [], data.effects, data.move_types)
	for t in 5: sim.step()
	for st: Dictionary in sim.structures.list:
		if String(st.ob.id) == "test_bomb": sim.native.adjust_unit_hp(st.unit, -1000.0)
	for t in 20: sim.step()
	var hp: PackedFloat32Array = sim.native.get_hp()
	var full := float(data.units.soldier.hp)
	return [full - hp[1], full - hp[2]]


func _check_blast_walls() -> void:
	var open := _blast_run(false)
	var walled := _blast_run(true)
	_check(open[0] > 0.0 and open[1] > 0.0, "壁が無ければ樽の爆発は手前（%.1f）と向こう（%.1f）の兵を傷つける" % [open[0], open[1]])
	_check(walled[0] > 0.0 and walled[1] == 0.0, "壁の手前の樽の爆発は手前（%.1f）だけ傷つけ、壁の向こう（%.1f）は無傷" % [walled[0], walled[1]])


# 瓦礫の体力：x=5 の列の壁を 30 刻みで壊す。壊れた後、青と赤の矢は (5, 6) の瓦礫に止められて削り、削れきったら当たる。
#   弓兵は原作の動き（線を見ずに一番近い敵を狙う。Ex の動きは線の止まる敵を撃たない）。
func _check_rubble() -> void:
	var worn := _run(_wall("test_rubble_wall"), 400, 30, "classic")
	var sim: Sim = worn.sim
	var at := sim.map.idx(Vector2i(5, RED.y))
	var cleared: Array = []
	for ob: Dictionary in sim.map.objects:
		if bool(ob.get("rubble_cleared", false)): cleared.append(Vector2i(int(ob.x), int(ob.y)))
	var block: PackedByteArray = ObjectShots.grids(sim.map)[0]
	_check(worn.hits_before_break == 0 and worn.blue_hits + worn.red_hits > 0 and cleared == [Vector2i(5, RED.y)] and block[at] == 0
		and block[sim.map.idx(Vector2i(5, 0))] > 0,
		"瓦礫の体力 30：矢で削れきって矢が通る（壊れる前 %d・後 %d 回・削れた瓦礫 %s・ほかの瓦礫は止めたまま）"
			% [worn.hits_before_break, worn.blue_hits + worn.red_hits, str(cleared)])
	var keep := _run(_wall("test_rubble_keeps"), 400, 30, "classic")
	_check(keep.hits_before_break == 0 and keep.blue_hits + keep.red_hits == 0,
		"瓦礫の体力が無ければ、壊れた後もずっと止める（後 %d 回）" % [keep.blue_hits + keep.red_hits])
	_check_rubble_checkpoint()


# CPU（Ex の動き。線を見て狙う）の弓兵どうしで、x=5 の列の壁を 30 刻みで壊す。壊れた後の瓦礫（体力 30）の向こうの敵を撃って
#   削り、削れきったら当てる。瓦礫の体力が無ければ撃たない（壁に撃ち続けない）。
func _check_ex_rubble() -> void:
	var worn := _run(_wall("test_rubble_wall"), 400, 30)
	var sim: Sim = worn.sim
	var cleared: Array = []
	for ob: Dictionary in sim.map.objects:
		if bool(ob.get("rubble_cleared", false)): cleared.append(Vector2i(int(ob.x), int(ob.y)))
	var told := sim.view_events.filter(func(e: Dictionary) -> bool: return String(e.get("type", "")) == "object_state" and String(e.get("state", "")) == "cleared")
	_check(worn.hits_before_break == 0 and worn.blue_hits > 0 and worn.red_hits > 0 and cleared == [Vector2i(5, RED.y)],
		"CPU の弓は瓦礫の向こうの敵を撃って瓦礫を削り、削れきったら当てる（壊れる前 %d・後 青へ %d・赤へ %d 回・削れた瓦礫 %s）"
			% [worn.hits_before_break, worn.blue_hits, worn.red_hits, str(cleared)])
	_check(told.size() == 1 and int(told[0].index) >= 0 and is_same(sim.structures.list[int(told[0].index)].ob, sim.map.objects[RED.y]),
		"削れきったら表示側へ知らせる（object_state の cleared、%d 件）" % told.size())
	var keep := _run(_wall("test_rubble_keeps"), 400, 30)
	var keep_sim: Sim = keep.sim
	var blocked := int(keep_sim.native.get_shots_blocked())
	_check(keep.blue_hits + keep.red_hits == 0 and blocked == 0,
		"瓦礫の体力が無ければ、CPU の弓は今までどおり撃たない（後 %d 回・止められた弾 %d）" % [keep.blue_hits + keep.red_hits, blocked])


# 景観物（木）への物の爆発：火薬樽（4, 6）が壊れて半径 3 の爆発。手前の木（3, 7）・壁の向こうの木（6, 6）。
func _scenery_blast_run(with_wall: bool) -> Array:
	var objects: Array = _wall("test_shot_wall") if with_wall else []
	objects.append({"id": "test_bomb", "x": 4, "y": 6})
	objects.append({"id": "test_tree", "x": 3, "y": 7})
	objects.append({"id": "test_tree", "x": 6, "y": 6})
	var raw := BattleMap.blank_dict(16, 12)
	raw.objects = objects
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, _defs())
	var stage := {"squads": [
		{"team": 0, "leader": "soldier", "x": 14, "y": 1, "facing": [-1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 14, "y": 10, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 7, [], data.effects, data.move_types)
	for t in 5: sim.step()
	for st: Dictionary in sim.structures.list:
		if String(st.ob.id) == "test_bomb": sim.native.adjust_unit_hp(st.unit, -1000.0)
	for t in 20: sim.step()
	var lost := [0.0, 0.0]
	for item: Dictionary in sim.scenery.list:
		var k := 0 if int(item.ob.x) == 3 else 1
		lost[k] = float(item.max_hp) - float(item.hp)
	return lost


func _check_scenery_blast() -> void:
	var open := _scenery_blast_run(false)
	var walled := _scenery_blast_run(true)
	_check(open[0] > 0.0 and open[1] > 0.0, "壁が無ければ樽の爆発は手前（%.1f）と向こう（%.1f）の木を傷つける" % [open[0], open[1]])
	_check(walled[0] > 0.0 and walled[1] == 0.0, "壁の手前の樽の爆発は手前の木（%.1f）だけ傷つけ、壁の向こうの木（%.1f）は無傷" % [walled[0], walled[1]])


# 削りきった瓦礫の絵の読み込みと選び方（ObjectStates.cleared_art・view_state・rubble_gone）
func _check_cleared_art() -> void:
	var def := {"foot": [1, 1], "broken": {"blocks_shots": true, "rubble_hp": 30, "cleared_image": "objects/street_lamp.png"}}
	ObjectStates.load_images(def, "res://library/共通", TilesetRes.load_png)
	var art := ObjectStates.cleared_art(def, false)
	_check(art.size() == 2 and art[0] is Image and art[1] == Vector2((art[0] as Image).get_width() * 0.5, (art[0] as Image).get_height() - 2),
		"削りきった絵を読み込み、足元が無ければ絵の下の真ん中")
	def.broken["cleared_foot"] = [5, 7]
	_check(ObjectStates.cleared_art(def, false)[1] == Vector2(5, 7), "足元（cleared_foot）を使う")
	var ob := {"def": def, "state": "broken"}
	_check(ObjectStates.view_state(ob) == "broken" and not ObjectStates.rubble_gone(ob), "削りきる前は壊れた姿")
	ob["rubble_cleared"] = true
	_check(ObjectStates.view_state(ob) == "cleared" and not ObjectStates.rubble_gone(ob) and ObjectStates.art_state(ob) == "broken",
		"削りきると描く姿は cleared（性質の姿 art_state は broken のまま）")
	var bare := {"def": {"broken": {"blocks_shots": true, "rubble_hp": 30}}, "state": "broken", "rubble_cleared": true}
	_check(ObjectStates.rubble_gone(bare) and ObjectStates.view_state(bare) == "broken", "削りきった絵が無ければ描かない印")
	var burnt_img := Image.create_empty(4, 4, false, Image.FORMAT_RGBA8)
	var both := {"broken": {"_cleared_img": art[0]}, "states": {"burnt": {"_cleared_img": burnt_img}}}
	_check(ObjectStates.cleared_art(both, true)[0] == burnt_img and ObjectStates.cleared_art(both, false)[0] == art[0],
		"燃え尽きた瓦礫は states.burnt の絵を先に見る")


# 途中保存：瓦礫が削れる途中で保存し、別の戦闘へ戻す。両方を同じだけ進めると、同じ刻みに削れきって矢が通る。
func _rubble_sim() -> Sim:
	var raw := BattleMap.blank_dict(16, 12)
	raw.objects = _wall("test_rubble_wall")
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, _defs())
	var stage := {"squads": [
		{"team": 0, "leader": "archer", "x": BLUE.x, "y": BLUE.y, "facing": [1, 0], "troops": [], "hold": true, "move_style": "classic"},
		{"team": 1, "leader": "archer", "x": RED.x, "y": RED.y, "facing": [-1, 0], "troops": [], "hold": true, "move_style": "classic"},
	]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 7, [], data.effects, data.move_types)
	return sim


func _rubble_left(sim: Sim) -> float:
	for st: Dictionary in sim.structures.list:
		if int(st.ob.x) == 5 and int(st.ob.y) == RED.y: return float(sim.native.rubble_left(int(st.unit)))
	return -2.0


func _check_rubble_checkpoint() -> void:
	var a := _rubble_sim()
	var b := _rubble_sim()
	if not _check(a.prepare_checkpoint() and b.prepare_checkpoint(), "瓦礫の地図を途中保存の対象にする"):
		return
	for t in 30: a.step()
	for st: Dictionary in a.structures.list: a.native.adjust_unit_hp(st.unit, -10000.0)
	var guard := 0
	while not (_rubble_left(a) > 0.0 and _rubble_left(a) < 30.0) and guard < 300:
		a.step()
		guard += 1
	var bytes := a.capture_checkpoint()
	if not _check(_rubble_left(a) > 0.0 and _rubble_left(a) < 30.0 and not bytes.is_empty() and b.restore_checkpoint(bytes),
			"瓦礫が削れる途中（残り %.1f）で保存して別の戦闘へ戻す" % _rubble_left(a)):
		return
	_check(_rubble_left(b) == _rubble_left(a) and b.structures._rubble == a.structures._rubble and a.structures._rubble > 0,
		"戻した戦闘も同じ残りの体力と削れる途中の印（%.1f・%d）" % [_rubble_left(b), b.structures._rubble])
	var same := true
	var cleared_a := -1
	var cleared_b := -1
	for t in 300:
		a.step()
		b.step()
		same = same and _rubble_left(a) == _rubble_left(b)
		if cleared_a < 0 and _rubble_left(a) == 0.0: cleared_a = t
		if cleared_b < 0 and _rubble_left(b) == 0.0: cleared_b = t
	_check(same and cleared_a >= 0 and cleared_a == cleared_b, "両方が同じ刻みに削れきる（%d・%d 刻み目）" % [cleared_a, cleared_b])
	var after := a.capture_checkpoint()
	var c := _rubble_sim()
	if _check(c.prepare_checkpoint() and c.restore_checkpoint(after), "削れきった後の保存も戻せる"):
		var ob: Dictionary = {}
		for o: Dictionary in c.map.objects:
			if int(o.x) == 5 and int(o.y) == RED.y: ob = o
		_check(bool(ob.get("rubble_cleared", false)) and ObjectShots.grids(c.map)[0][c.map.idx(Vector2i(5, RED.y))] == 0,
			"削れきった印（rubble_cleared）も保存から戻る")


# 戦闘を ticks 刻み回し、ユニットごとの当てられた回数と、止められた弾の数を返す。
#   through_wall：撃った人と当たった相手の間の線が x=5 の壁（y=0〜7）を通る当たり（原作式の弾は物に止められないので数える）
func _run_aim(objects: Array, squads: Array, ticks: int) -> Dictionary:
	var raw := BattleMap.blank_dict(16, 12)
	raw.objects = objects
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, _defs())
	var sim := Sim.new()
	sim.setup(map, {"squads": squads}, data.units, data.rules, 7, [], data.effects, data.move_types)
	sim.want_events = true
	var hits_on := {}
	var through_wall := 0
	for k in squads.size(): hits_on[k] = 0
	# 体力のある物（耐久物）のユニットの番号 → 置いたマス
	var objects_at := {}
	for st: Dictionary in sim.structures.list:
		objects_at[int(st.unit)] = Vector2i(int(st.ob.x), int(st.ob.y))
	var hp_before: PackedFloat32Array = sim.native.get_hp()
	var r := {"object_hits": 0, "object_first": 0.0, "object_lost": 0.0, "object_hits_at": {}}
	for t in ticks:
		sim.step()
		for e: Dictionary in sim.events:
			if e.type != "hit": continue
			if objects_at.has(e.to) and e.from == 0:   # 青が物に当てた
				r.object_hits += 1
				if r.object_first == 0.0: r.object_first = float(e.dmg)
				var at: Vector2i = objects_at[e.to]
				r.object_hits_at[at] = int(r.object_hits_at.get(at, 0)) + 1
			if not hits_on.has(e.to): continue
			hits_on[e.to] += 1
			if e.from == 0 and _crosses_wall(sim.pos[0], sim.pos[e.to]): through_wall += 1
	var hp_after: PackedFloat32Array = sim.native.get_hp()
	for u: int in objects_at:
		r.object_lost += maxf(0.0, hp_before[u] - hp_after[u])
	var counts: bool = sim.native.has_method("get_shots_blocked")
	r.merge({"hits_on": hits_on, "blocked": int(sim.native.get_shots_blocked()) if counts else -1, "through_wall": through_wall})
	return r


# a から b への線が x=5 の列（y=0〜7 の壁）を横切るか
static func _crosses_wall(a: Vector2, b: Vector2) -> bool:
	if (a.x < 5.5) == (b.x < 5.5): return false
	return a.y + (b.y - a.y) * (5.5 - a.x) / (b.x - a.x) < 8.0


# マスの値：高さ（低い物は 3）・歩ける物は 1・壊れた物は止めない・浮かせた物は数えない・遮蔽の割合
func _check_grid_values() -> void:
	var defs := _defs()
	defs.test_low_fence = {"name": "低い柵", "cells": [[0, 0]], "passable": false, "height": 1, "blocks_shots": true}
	defs.test_walk_wall = {"name": "上を歩ける城壁", "cells": [[0, 0]], "walkable": true, "passable": false, "height": 18, "blocks_shots": true, "cover": 30}
	defs.test_broken_keeps = {"name": "壊れても止める壁", "cells": [[0, 0]], "passable": false, "height": 12, "blocks_shots": true, "hp": 10,
		"broken": {"height": 4, "blocks_shots": true}}
	var raw := BattleMap.blank_dict(8, 4)
	raw.objects = [
		{"id": "test_shot_wall", "x": 0, "y": 0},
		{"id": "test_low_fence", "x": 1, "y": 0},
		{"id": "test_walk_wall", "x": 2, "y": 0},
		{"id": "test_shot_wall_hp", "x": 3, "y": 0},
		{"id": "test_broken_keeps", "x": 4, "y": 0},
		{"id": "test_shot_wall", "x": 5, "y": 0, "lift": 6},
		{"id": "test_sandbag", "x": 6, "y": 0},
	]
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, defs)
	for k in [3, 4]:   # 壊れた状態にする（戦闘で壊れたときと同じ印）
		map.objects[k]["state"] = "broken"
	map.rebuild_objects()
	var g := ObjectShots.grids(map)
	var block: PackedByteArray = g[0]
	var cover: PackedByteArray = g[1]
	_check(block.size() == 32 and block[0] == 12 and block[1] == 3 and block[2] == 1,
		"止める高さ：物の高さ・低い物は 3・歩ける物は 1（%s）" % str(Array(block.slice(0, 8))))
	_check(block[3] == 0 and block[4] == 4 and block[5] == 0 and block[6] == 0,
		"壊れた物は broken に書いた時だけ止める・浮かせた物と遮蔽だけの物は止めない")
	_check(cover[2] == 30 and cover[6] == 50 and cover[0] == 0, "遮蔽の割合（%s）" % str(Array(cover.slice(0, 8))))
	var empty := BattleMap.new()
	var raw_empty := BattleMap.blank_dict(8, 4)
	raw_empty.objects = [{"id": "test_plain_wall", "x": 0, "y": 0}]
	empty.setup(raw_empty, data.terrains, data.rules, defs)
	var none := ObjectShots.grids(empty)
	_check((none[0] as PackedByteArray).is_empty() and (none[1] as PackedByteArray).is_empty(), "止める・守る物が無ければ空（C++ は今までと同じ道）")


# 止められた弾が当たる物のマス（object_shots.gd の owners）：体力のある止める物・体力のある下を通れる橋（板）だけ。
#   体力の無い止める物・止めない体力のある物（樽）は −1。物が無ければ空。
func _check_owner_grid() -> void:
	var defs := _defs()
	var deck_cells: Array = []
	for k in 4: deck_cells.append([k, 0])
	defs.test_hp_bridge = {"name": "高い橋", "cells": deck_cells, "walkable": true, "height": 20, "under": {"clearance": 16}, "hp": 50}
	var raw := BattleMap.blank_dict(12, 6)
	raw.objects = [
		{"id": "test_hp_wall", "x": 2, "y": 0},
		{"id": "test_shot_wall", "x": 3, "y": 0},
		{"id": "test_barrel", "x": 4, "y": 0},
		{"id": "test_hp_bridge", "x": 6, "y": 2},
	]
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, defs)
	var stage := {"squads": [
		{"team": 0, "leader": "archer", "x": 1, "y": 5, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "archer", "x": 10, "y": 5, "facing": [-1, 0], "troops": [], "hold": true},
	]}
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 7, [], data.effects, data.move_types)
	var unit_at := {}
	for st: Dictionary in sim.structures.list:
		unit_at[Vector2i(int(st.ob.x), int(st.ob.y))] = int(st.unit)
	var owners := ObjectShots.owners(sim)
	var deck_ok := true
	for k in 4:
		deck_ok = deck_ok and owners[map.idx(Vector2i(6 + k, 2))] == unit_at[Vector2i(6, 2)]
	_check(owners.size() == 72 and owners[map.idx(Vector2i(2, 0))] == unit_at[Vector2i(2, 0)] and deck_ok,
		"止められた弾が当たる物：体力のある壁と、体力のある下を通れる橋の板のマス")
	_check(owners[map.idx(Vector2i(3, 0))] == -1 and owners[map.idx(Vector2i(4, 0))] == -1 and owners[map.idx(Vector2i(0, 0))] == -1,
		"体力の無い壁・弾を止めない樽・何も無いマスは −1")
	var plain := BattleMap.new()
	var plain_raw := BattleMap.blank_dict(12, 6)
	plain_raw.objects = [{"id": "test_barrel", "x": 4, "y": 0}, {"id": "test_shot_wall", "x": 3, "y": 0}]
	plain.setup(plain_raw, data.terrains, data.rules, defs)
	var none_sim := Sim.new()
	none_sim.setup(plain, stage, data.units, data.rules, 7, [], data.effects, data.move_types)
	_check(ObjectShots.owners(none_sim).is_empty(), "弾を止める体力のある物が無ければ空（止められた弾は何にも当たらない）")


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
		print("OK ", label)
	else:
		failed += 1
		print("NG ", label)
	return ok
