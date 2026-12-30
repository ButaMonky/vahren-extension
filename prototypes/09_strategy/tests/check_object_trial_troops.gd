# 物を作るの「試しの戦場」の兵・火・橋（object_trial.gd）：地図を作り、エディターの下見と同じ道（JSON を通し、
#   data_loader.gd の take_preview_objects・apply_trial_stage）で戦闘を組んで、本物の戦闘（battle_sim）を数秒回す。
# ・既定の選び（歩く兵・火なし）で下をくぐれない物なら、地図に _trial_stage は無く、物にも event_name は付かない（今までと同じ地図）。
# ・弓兵が物ごしに撃ち合う：弓兵が両側にいて撃つ。blocks_shots の壁は矢を止める（get_shots_blocked）。止めない壁では止まらない。
#   体力のある壁は止めた矢で体力が減る。瓦礫の体力（rubble_hp）のある壁は、壊れた後に削れきる（rubble_cleared）。
# ・弓兵が物を狙って撃つ：体力のある物の体力が減る。体力の無い物なら撃ち合いになる。
# ・火：物に火をつける → 始めから燃える。物と隣に → 隣の物（fire_spread の無い物は試しの間だけの写し）に火が移る。
#   燃えない物は火の選びを無視する。
# ・下をくぐれる橋：上を渡る部隊は橋の上（lv 1）、下をくぐる部隊は橋の下（lv 2）を通り、向こう側に着いて折り返す。
#   地面は橋の下に道（まわりが水なら浅瀬）、両わきに入れない川。
# ・形の違う _trial_stage は受け付けない（いつもの2部隊のまま）。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
const Trial := preload("res://scripts/editor/object_trial.gd")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")

var passed := 0
var failed := 0
var data: Dictionary


func _initialize() -> void:
	data = Data.load_all()
	_check_defaults()
	_check_shots()
	_check_shoot_at()
	_check_fire()
	_check_bridge()
	_check_bad_stage()
	print("試しの戦場の兵・火・橋：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 試験で使う物の定義（横に 3 マスの壁など）
static func wall(extra: Dictionary) -> Dictionary:
	var d := {"name": "試しの壁", "cells": [[0, 0], [1, 0], [2, 0]], "passable": false, "height": 12}
	d.merge(extra, true)
	return d


static func hut(extra: Dictionary) -> Dictionary:
	var d := {"name": "小屋", "cells": [[0, 0]], "passable": false, "height": 10, "hp": 100, "burnable": true}
	d.merge(extra, true)
	return d


# 高さ 20 の橋（長さ 8、両端の 3 マスは 5・10・15 の坂）。下をくぐれるのは真ん中の 2 マス
static func bridge() -> Dictionary:
	var cells: Array = []
	var footing := {}
	for k in 8: cells.append([k, 0])
	for k in 3:
		footing["%d,0" % k] = 5 * (k + 1)
		footing["%d,0" % (7 - k)] = 5 * (k + 1)
	return {"name": "高い橋", "cells": cells, "walkable": true, "height": 20, "footing": footing, "under": {"clearance": 16}}


func _map(def: Dictionary, options: Dictionary) -> Dictionary:
	return Trial.build("trial_test", def, options, data.objects, "res://library", "共通")


# エディターの下見と同じ道で戦闘を組む（地図は JSON を通す。部隊が無い・読めないときは下見のいつもの2部隊）
func _sim(m: Dictionary) -> Sim:
	var copy: Dictionary = JSON.parse_string(JSON.stringify(m))
	var preview := Data.take_preview_objects(copy)
	var trial: Variant = copy.get(Data.TRIAL_STAGE_KEY)
	copy.erase(Data.TRIAL_STAGE_KEY)
	var objects: Dictionary = data.objects.duplicate()
	objects.merge(preview, true)
	var map := BattleMap.new()
	map.setup(copy, data.terrains, data.rules, objects)
	var stage := {"map": "編集地図", "sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "troops": [{"type": "soldier", "count": 3}]},
			{"team": 1, "leader": "soldier", "troops": [{"type": "soldier", "count": 3}]}]}
	if trial != null: _check(Data.apply_trial_stage(stage, trial, data.units), "試しの戦場の部隊を戦闘に入れる")
	var gimmicks := Data.load_gimmicks(copy.get("gimmicks", []), copy.get("gimmick_scripts", {}))
	var sim := Sim.new()
	sim.setup(map, stage, data.units, data.rules, 5, gimmicks, data.effects, data.move_types)
	sim.want_events = true
	return sim


# 戦闘を ticks 刻み回し、弓兵の部隊の数・弓兵が当てた回数・止められた弾・物の体力の減り・瓦礫が削れきったかを返す
func _shoot(m: Dictionary, ticks: int) -> Dictionary:
	var sim := _sim(m)
	var archer_units := {}
	var archers := 0
	var squads: Array = m[Data.TRIAL_STAGE_KEY].squads
	for i in squads.size():
		if squads[i].leader != "archer": continue
		archers += 1
		for u: int in sim.squad_members[sim.stage_squad_ids[i]]: archer_units[u] = true
	var objects_hp := {}
	var hp0: PackedFloat32Array = sim.native.get_hp()
	for st: Dictionary in sim.structures.list: objects_hp[int(st.unit)] = hp0[int(st.unit)]
	var hits := 0
	for t in ticks:
		sim.step()
		for e: Dictionary in sim.events:
			if e.type == "hit" and archer_units.has(int(e.from)): hits += 1
	var hp1: PackedFloat32Array = sim.native.get_hp()
	var lost := 0.0
	for u: int in objects_hp: lost += maxf(0.0, float(objects_hp[u]) - hp1[u])
	var cleared := false
	for ob: Dictionary in sim.map.objects: cleared = cleared or bool(ob.get("rubble_cleared", false))
	return {"archers": archers, "hits": hits, "blocked": int(sim.native.get_shots_blocked()), "lost": lost, "cleared": cleared,
		"state": String(sim.map.objects[0].get("state", ""))}


func _check_defaults() -> void:
	var m := _map(hut({}), {})
	_check(not m.has(Data.TRIAL_STAGE_KEY) and not (m.objects[0] as Dictionary).has("event_name") and (m[Data.PREVIEW_OBJECTS_KEY] as Dictionary).size() == 1,
		"既定の選びでは部隊・台本・event_name を足さない")
	var sim := _sim(m)
	_check(sim.stage_squad_ids.size() == 2, "既定の選びでは下見のいつもの2部隊")
	var plain := _map(wall({}), {"troops": "walk", "fire": "object"})
	_check(not plain.has(Data.TRIAL_STAGE_KEY) and not (plain.objects[0] as Dictionary).has("event_name"), "燃えない物では火の選びを無視する")
	_check(Trial.can_burn(hut({})) and not Trial.can_burn(wall({})) and not Trial.can_burn(hut({"hp": 0})), "火をつけられるのは燃える・体力のある物")


func _check_shots() -> void:
	var stop := _map(wall({"blocks_shots": true}), {"troops": "shoot_across"})
	var squads: Array = stop[Data.TRIAL_STAGE_KEY].squads
	_check(squads.size() == 2 and squads.all(func(s: Dictionary) -> bool: return s.leader == "archer" and s.hold and s.move_style == "classic")
		and squads[0].team == 0 and squads[1].team == 1, "撃ち合い：青と赤の弓兵（原作の動き・その場で撃つ）")
	_check(float(squads[0].y) < 8.0 and float(squads[1].y) > 8.0 and absf(float(squads[1].y) - float(squads[0].y)) <= 6.0,
		"横に長い壁は北と南からはさみ、射程に入る（%.1f・%.1f）" % [squads[0].y, squads[1].y])
	var r := _shoot(stop, 240)
	_check(r.archers == 2 and r.blocked > 0, "blocks_shots の壁が矢を止める（止められた弾 %d）" % r.blocked)
	var open := _shoot(_map(wall({}), {"troops": "shoot_across"}), 240)
	_check(open.blocked == 0 and open.hits > 0, "止めない壁では矢は止まらず当たる（当たった %d・止められた弾 %d）" % [open.hits, open.blocked])
	var hp := _shoot(_map(wall({"blocks_shots": true, "hp": 400}), {"troops": "shoot_across"}), 240)
	_check(hp.blocked > 0 and hp.lost > 0.0, "体力のある壁は止めた矢で体力が減る（%.1f）" % hp.lost)
	var rubble := _shoot(_map(wall({"blocks_shots": true, "hp": 20, "broken": {"height": 6, "blocks_shots": true, "rubble_hp": 20}}),
		{"troops": "shoot_across"}), 900)
	_check(rubble.state == "broken" and rubble.cleared, "瓦礫の体力のある壁は壊れた後に削れきる（%s・%s）" % [rubble.state, rubble.cleared])
	var tall := _map(wall({"cells": [[0, 0], [0, 1], [0, 2]]}), {"troops": "shoot_across"})
	var t: Array = tall[Data.TRIAL_STAGE_KEY].squads
	_check(float(t[0].x) < 10.0 and float(t[1].x) > 10.0 and is_equal_approx(float(t[0].y), float(t[1].y)), "縦に長い物は西と東からはさむ")
	var water := _map(wall({"blocks_shots": true}), {"troops": "shoot_across", "ground": "water"})
	var w: Array = water[Data.TRIAL_STAGE_KEY].squads
	var land := w.all(func(s: Dictionary) -> bool: return String(water.terrain[int(s.y)]).substr(int(s.x), 1) != "w")
	_check(land, "まわりが水でも弓兵は陸に立つ")


func _check_shoot_at() -> void:
	var m := _map(hut({"height": 10}), {"troops": "shoot_at"})
	var squads: Array = m[Data.TRIAL_STAGE_KEY].squads
	_check(squads.size() == 3 and squads[0].team == 0 and squads[1].team == 0 and squads[2].team == 1 and squads[2].troops.is_empty(),
		"物を狙う：青の弓兵を両側に、赤は隅に1人")
	_check(bool(m[Data.PREVIEW_OBJECTS_KEY].trial_test.siege_target), "試しの間だけ狙う物にする")
	var r := _shoot(m, 240)
	_check(r.lost > 0.0, "弓兵が物を撃って体力が減る（%.1f）" % r.lost)
	var none := _map(wall({}), {"troops": "shoot_at"})
	_check((none[Data.TRIAL_STAGE_KEY].squads as Array).size() == 2 and none[Data.TRIAL_STAGE_KEY].squads[1].team == 1
		and not (none[Data.PREVIEW_OBJECTS_KEY].trial_test as Dictionary).has("siege_target"), "体力の無い物は撃ち合いになる")


# 物の状態が burning になった刻み（ならなければ -1）
func _burn(m: Dictionary, seconds: int) -> Dictionary:
	var sim := _sim(m)
	var r := {"first": -1, "next": -1}
	var ticks := seconds * int(data.rules.get("tick_rate", 30))
	for t in ticks:
		sim.step()
		if r.first < 0 and String(sim.map.objects[0].get("state", "")) == "burning": r.first = t
		if sim.map.objects.size() > 1 and r.next < 0 and String(sim.map.objects[1].get("state", "")) == "burning": r.next = t
		if r.first >= 0 and (r.next >= 0 or sim.map.objects.size() < 2): break
	return r


func _check_fire() -> void:
	var one := _map(hut({}), {"fire": "object"})
	_check((one.objects[0] as Dictionary).get("event_name") == Trial.EVENT_NAME and one.objects.size() == 1
		and String(one[Data.TRIAL_STAGE_KEY].ai_scripts["0"].source).contains("set_object_state"), "物に火をつける：名前を付け、台本で燃やす")
	var r := _burn(one, 2)
	_check(r.first >= 0 and r.first < 10, "始めから燃える（刻み %d）" % r.first)
	var spread := _map(hut({"fire_spread": 100}), {"fire": "spread"})
	_check(spread.objects.size() == 2 and spread.objects[1].id == "trial_test" and not (spread.objects[1] as Dictionary).has("event_name"),
		"隣に同じ物をもう一つ置く")
	var s := _burn(spread, 5)
	_check(s.first >= 0 and s.next > s.first, "隣の物に火が移る（刻み %d → %d）" % [s.first, s.next])
	var copy := _map(hut({}), {"fire": "spread"})
	_check(copy.objects.size() == 2 and copy.objects[1].id == "trial_test" + Trial.FIRE_COPY_SUFFIX
		and int(copy[Data.PREVIEW_OBJECTS_KEY][copy.objects[1].id].fire_spread) == 100, "燃え移りの見込みが無い物は 100 の写しを隣に置く")
	var c := _burn(copy, 5)
	_check(c.first >= 0 and c.next > c.first, "写しにも火が移る（刻み %d → %d）" % [c.first, c.next])
	var archers := _map(hut({}), {"fire": "spread", "troops": "shoot_across"})
	_check(archers.objects.size() == 2 and (archers[Data.TRIAL_STAGE_KEY].squads as Array).size() == 2, "弓兵と火を一緒に選べる")


# 下をくぐれる橋：上の部隊と下の部隊が通るか
func _cross(m: Dictionary, ticks: int) -> Dictionary:
	var sim := _sim(m)
	var deck: int = sim.stage_squad_ids[0]
	var below: int = sim.stage_squad_ids[1]
	var r := {"deck_up": 0, "deck_wrong": 0, "under_down": 0, "under_wrong": 0, "deck_east": false, "deck_back": false,
		"under_south": false, "under_back": false}
	for t in ticks:
		sim.step()
		var lv: PackedByteArray = sim.native.get_unit_layers()
		for u: int in sim.squad_members[deck]:
			if _high(sim.pos[u]):
				if lv[u] == 1: r.deck_up += 1
				else: r.deck_wrong += 1
		for u: int in sim.squad_members[below]:
			if _high(sim.pos[u]):
				if lv[u] == 2: r.under_down += 1
				else: r.under_wrong += 1
		var a: Vector2 = sim.pos[sim.squad_leader[deck]]
		var b: Vector2 = sim.pos[sim.squad_leader[below]]
		if a.x > 18.0: r.deck_east = true
		if r.deck_east and a.x < 10.0: r.deck_back = true
		if b.y > 11.0: r.under_south = true
		if r.under_south and b.y < 6.0: r.under_back = true
		if r.deck_back and r.under_back: break
	return r


# 橋の高い所（下をくぐれる 2 マス：x 13・14、y 8）
static func _high(p: Vector2) -> bool:
	return int(p.y) == 8 and (int(p.x) == 13 or int(p.x) == 14)


func _check_bridge() -> void:
	_check(Trial.under_cells(bridge()) == [Vector2i(3, 0), Vector2i(4, 0)], "下をくぐれるマスは高さ 16 以上の 2 マス")
	var m := _map(bridge(), {})
	var squads: Array = m[Data.TRIAL_STAGE_KEY].squads
	_check(squads.size() == 3 and squads[0].team == 0 and squads[1].team == 0 and squads[2].team == 1 and not squads[0].hold,
		"下をくぐれる橋：上を渡る部隊・下をくぐる部隊・隅の赤")
	var archers: Array = _map(bridge(), {"troops": "shoot_across"})[Data.TRIAL_STAGE_KEY].squads
	_check(not archers.any(func(s: Dictionary) -> bool: return s.leader == "soldier" and s.team == 0), "弓兵を選べば橋の部隊は出さない")
	var r := _cross(m, 2400)
	_check(r.deck_up > 0 and r.deck_wrong == 0, "上の部隊は橋の上を通る（lv 1 が %d 回、ほか %d 回）" % [r.deck_up, r.deck_wrong])
	_check(r.under_down > 0 and r.under_wrong == 0, "下の部隊は橋の下をくぐる（lv 2 が %d 回、ほか %d 回）" % [r.under_down, r.under_wrong])
	_check(r.deck_east and r.under_south, "向こう側に着く（上 %s・下 %s）" % [r.deck_east, r.under_south])
	_check(r.deck_back and r.under_back, "着いたら折り返す（上 %s・下 %s）" % [r.deck_back, r.under_back])
	_check(m.terrain_palette.get("d") == "dirt" and m.terrain_palette.get("v") == "river_03" and String(m.terrain[0]).substr(10, 8) == "gvvddvvg",
		"橋の下に道、両わきに入れない川（%s）" % String(m.terrain[0]).substr(10, 8))
	var water := _map(bridge(), {"ground": "water"})
	_check(water.terrain_palette.get("d") == "shallow" and String(water.terrain[5]).substr(10, 8) == "gvvddvvg", "まわりが水なら橋の下は浅瀬")
	var w := _cross(water, 2400)
	_check(w.under_down > 0 and w.under_wrong == 0 and w.under_south and w.deck_up > 0 and w.deck_wrong == 0,
		"まわりが水（浅瀬）でも上と下を通る（下 %d・上 %d）" % [w.under_down, w.deck_up])


func _check_bad_stage() -> void:
	var stage := {"squads": [1]}
	var units: Dictionary = data.units
	var good := {"team": 0, "leader": "archer", "x": 1.5, "y": 1.5, "facing": [1, 0], "troops": [{"type": "archer", "count": 2}]}
	var red := good.duplicate(true)
	red.team = 1
	_check(not Data.apply_trial_stage(stage, {"squads": [good]}, units), "片方の陣営だけなら受け付けない")
	var unknown := red.duplicate(true)
	unknown.leader = "no_such_unit"
	_check(not Data.apply_trial_stage(stage, {"squads": [good, unknown]}, units), "知らない兵種は受け付けない")
	var many := red.duplicate(true)
	many.troops = [{"type": "archer", "count": 999}]
	_check(not Data.apply_trial_stage(stage, {"squads": [good, many]}, units), "兵が多すぎれば受け付けない")
	_check(not Data.apply_trial_stage(stage, {"ai_scripts": "x"}, units) and stage.squads == [1], "形が違えば何も変えない")
	_check(Data.apply_trial_stage(stage, {"squads": [good, red]}, units) and stage.squads.size() == 2, "正しい形なら入れる")


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok
