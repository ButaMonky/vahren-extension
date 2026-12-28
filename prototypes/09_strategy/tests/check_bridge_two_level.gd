# 橋の上と下の足場（#49）：本物の戦闘（battle_sim）で確かめる。
# ・下の面のマスの値（object_under.gd）：clearance より低い所（橋の端の坂）・壊れた橋・under の無い橋には無い。
# ・高い橋（under あり）の上を東西に渡る部隊と、下を南北にくぐる部隊が同時に進み、上の兵は上のまま（lv 1）、
#   下の兵は下のまま（lv 2）通り抜ける。under の無い普通の橋では、下をくぐれず回り込む。
# ・橋の上の兵と、真下にいる敵の兵は近接で殴り合わない（同じ地面なら殴り合う）。
# ・下を通れる橋が壊れると、川の上にいた兵は落ちて倒れ、地面の上にいた兵は地面に降りる。
# ・弾の高さ：橋の下の弓は地面の高さから撃つ（地面の低い壁に止められる）。橋の上の敵へは橋の板が止める。
# ・近接の部隊が橋の上の敵を攻めると、兵は橋の下・橋の横で立ち止まらず、坂から橋の上へ上がって加わる。
# ・跳ね返りの弾も、橋の下から撃てば地面の高さで飛び、橋の板の上の兵には当たらず、橋の下の敵に当たる。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
const Sim := preload("res://scripts/battle_sim.gd")
const ObjectUnder := preload("res://scripts/object_under.gd")
const Skill := preload("res://scripts/combat_skill.gd")

const W := 28
const H := 16
const BRIDGE_Y := 7
const CROSS_X := 13   # 下をくぐる部隊の通る列

var passed := 0
var failed := 0
var data: Dictionary


func _initialize() -> void:
	data = Data.load_all()
	_check_grid_values()
	_check_crossing()
	_check_melee()
	_check_break()
	_check_shot_layers()
	_check_ricochet_under()
	_check_melee_climb()
	print("橋の上と下の足場：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 試験で使う物の定義。高さ 20 の橋（両端は 5・10・15 の坂）。under を変えた物も作る
static func bridge_def(length: int, under: Variant, hp := 0) -> Dictionary:
	var cells: Array = []
	var footing := {}
	for k in length:
		cells.append([k, 0])
	for k in 3:
		footing["%d,0" % k] = 5 * (k + 1)
		footing["%d,0" % (length - 1 - k)] = 5 * (k + 1)
	var def := {"name": "高い橋", "cells": cells, "walkable": true, "height": 20, "footing": footing}
	if under != null: def["under"] = under
	if hp > 0: def["hp"] = hp
	return def


func _defs() -> Dictionary:
	var defs: Dictionary = data.objects.duplicate()
	defs.test_high_bridge = bridge_def(24, {"clearance": 16})
	defs.test_plain_bridge = bridge_def(24, null)
	defs.test_low_clearance = bridge_def(24, {"clearance": 25})
	defs.test_true_bridge = bridge_def(24, true)
	defs.test_river_bridge = bridge_def(10, {"clearance": 16}, 50)
	defs.test_low_wall = {"name": "低い壁", "cells": [[0, 0]], "passable": false, "height": 6, "blocks_shots": true}
	return defs


# 試験用の兵種：動かず殴らない的（体力 2000）
func _units() -> Dictionary:
	var units: Dictionary = data.units.duplicate()
	var post: Dictionary = (data.units.soldier as Dictionary).duplicate()
	post.speed = 0.0
	post.atk = 0
	post.hp = 2000
	units.test_post = post
	units.test_ricochet = Skill.apply((data.units.archer as Dictionary).duplicate(), Skill.ricochet_shot("跳ね返り"))
	return units


func _map(raw: Dictionary) -> BattleMap:
	var map := BattleMap.new()
	map.setup(raw, data.terrains, data.rules, _defs())
	return map


func _bridge_map(id: String) -> BattleMap:
	var raw := BattleMap.blank_dict(W, H)
	raw.objects = [{"id": id, "x": 2, "y": BRIDGE_Y}]
	return _map(raw)


# 下の面のマス：坂（物の上の面が 15 以下）は除き、高さ 20 の 18 マスだけ
func _check_grid_values() -> void:
	var high := ObjectUnder.under_cells(_bridge_map("test_high_bridge"))
	var expect := PackedInt32Array()
	for x in range(5, 23): expect.append(BRIDGE_Y * W + x)
	_check(high == expect, "下の面は高さが clearance 以上のマスだけ（%d マス）" % high.size())
	_check(ObjectUnder.under_cells(_bridge_map("test_true_bridge")).size() == 18, "under: true は既定の clearance 16")
	_check(ObjectUnder.under_cells(_bridge_map("test_low_clearance")).is_empty(), "橋が clearance より低ければ下の面は無い")
	_check(ObjectUnder.under_cells(_bridge_map("test_plain_bridge")).is_empty(), "under の無い橋には下の面が無い（今までと同じ）")
	var broken := _bridge_map("test_high_bridge")
	broken.objects[0]["state"] = "broken"
	broken.rebuild_objects()
	_check(ObjectUnder.under_cells(broken).is_empty(), "壊れた橋（足場でなくなる）には下の面が無い")


# 戦闘を作る。squads は戦闘設定の部隊の並び
func _sim(map: BattleMap, squads: Array, units: Dictionary = {}) -> Sim:
	var sim := Sim.new()
	sim.setup(map, {"squads": squads}, data.units if units.is_empty() else units, data.rules, 7, [], data.effects, data.move_types)
	sim.want_events = true
	return sim


static func squad(team: int, at: Vector2i, n := 0, leader := "soldier") -> Dictionary:
	var s := {"team": team, "leader": leader, "x": at.x, "y": at.y, "facing": [1, 0], "hold": true, "troops": []}
	if n > 0: s.troops = [{"type": "soldier", "count": n}]
	return s


# 上を渡る部隊と下をくぐる部隊を同時に動かす
func _check_crossing() -> void:
	var r := _cross("test_high_bridge")
	_check(r.under_count > 0, "C++ に下の面が届く（%d マス）" % r.under_count)
	_check(r.deck_arrived and r.under_arrived, "上の部隊は東へ、下の部隊は南へ着く（上 %s・下 %s）" % [r.deck_arrived, r.under_arrived])
	_check(r.deck_on > 0 and r.deck_wrong == 0, "上の部隊は橋のマスでいつも橋の上（lv 1 が %d 回、下 %d 回）" % [r.deck_on, r.deck_wrong])
	_check(r.under_on > 0 and r.under_wrong == 0, "下の部隊は橋のマスでいつも橋の下（lv 2 が %d 回、上 %d 回）" % [r.under_on, r.under_wrong])
	_check(r.both > 0, "上と下に同時に兵がいる刻みがある（%d 刻み）" % r.both)
	_check(r.under_straight, "下の部隊は回り込まずにまっすぐくぐる")
	var plain := _cross("test_plain_bridge")
	_check(plain.under_count == 0 and plain.under_on == 0, "under の無い橋では誰も下に入らない")
	_check(not plain.under_straight, "under の無い橋では下の部隊は回り込む")


func _cross(id: String) -> Dictionary:
	var map := _bridge_map(id)
	var sim := _sim(map, [
		squad(0, Vector2i(0, BRIDGE_Y), 4),          # 西の端から橋の上を東へ
		squad(0, Vector2i(CROSS_X, 2), 4),           # 北から橋の下を南へ
		squad(1, Vector2i(W - 1, H - 1)),            # 遠くの敵（戦闘を続けるため）
	])
	var deck_sq: int = sim.stage_squad_ids[0]
	var under_sq: int = sim.stage_squad_ids[1]
	sim.order_move(deck_sq, Vector2(W - 0.5, BRIDGE_Y + 0.5))
	sim.order_move(under_sq, Vector2(CROSS_X + 0.5, H - 1.5))
	var r := {"under_count": int(sim.native.get_under_count()), "deck_on": 0, "deck_wrong": 0, "under_on": 0, "under_wrong": 0,
		"both": 0, "under_straight": true, "deck_arrived": false, "under_arrived": false}
	for t in 900:
		sim.step()
		var lv: PackedByteArray = sim.native.get_unit_layers()
		var on_deck := 0
		var below := 0
		for u: int in sim.squad_members[deck_sq]:
			if _in_bridge(sim.pos[u]):
				if lv[u] == 1: on_deck += 1
				else: r.deck_wrong += 1
		for u: int in sim.squad_members[under_sq]:
			if _in_bridge(sim.pos[u]):
				if lv[u] == 2: below += 1
				else: r.under_wrong += 1
		r.deck_on += on_deck
		r.under_on += below
		if on_deck > 0 and below > 0: r.both += 1
		var lead: Vector2 = sim.pos[sim.squad_leader[under_sq]]
		if absf(lead.x - (CROSS_X + 0.5)) > 4.0: r.under_straight = false
		r.deck_arrived = sim.pos[sim.squad_leader[deck_sq]].x >= W - 2
		r.under_arrived = lead.y >= H - 3
		if r.deck_arrived and r.under_arrived: break
	if not r.under_arrived: r.under_straight = false
	return r


# 高い所（物の上の面が 20）の橋のマスか
func _in_bridge(p: Vector2) -> bool:
	return int(p.y) == BRIDGE_Y and int(p.x) >= 5 and int(p.x) <= 22


# 橋の上の青と、真下へ歩いて来た赤は近接で殴り合わない。橋が無ければ殴り合う
func _check_melee() -> void:
	var on_bridge := _melee("test_high_bridge")
	_check(on_bridge.red_lv == 2, "赤は橋の下まで来た（lv %d）" % on_bridge.red_lv)
	_check(on_bridge.hits == 0, "橋の上と下では近接で殴り合わない（%d 回）" % on_bridge.hits)
	var flat := _melee("")
	_check(flat.hits > 0, "橋が無ければ同じ所で殴り合う（%d 回）" % flat.hits)


func _melee(id: String) -> Dictionary:
	var raw := BattleMap.blank_dict(W, H)
	if id != "": raw.objects = [{"id": id, "x": 2, "y": BRIDGE_Y}]
	var sim := _sim(_map(raw), [squad(0, Vector2i(CROSS_X, BRIDGE_Y)), squad(1, Vector2i(CROSS_X, 3))])
	var red_sq: int = sim.stage_squad_ids[1]
	sim.order_move(red_sq, Vector2(CROSS_X + 0.5, BRIDGE_Y + 0.5))
	var r := {"hits": 0, "red_lv": -1}
	for t in 300:
		sim.step()
		for e: Dictionary in sim.events:
			if e.type == "hit": r.hits += 1
	r.red_lv = int(sim.native.get_unit_layers()[sim.squad_leader[red_sq]])
	return r


# 川（入れない）をまたぐ下を通れる橋を壊す。川の上の兵は倒れ、地面の上の兵は降りる
func _check_break() -> void:
	var raw := BattleMap.blank_dict(20, 12)
	raw.terrain_palette = {"g": "grass", "r": "river_03"}
	for y in 12:
		raw.terrain[y] = "g".repeat(9) + "rr" + "g".repeat(9)
	raw.objects = [{"id": "test_river_bridge", "x": 5, "y": 6}]
	var map := _map(raw)
	var sim := _sim(map, [squad(0, Vector2i(9, 6)), squad(0, Vector2i(8, 6)), squad(1, Vector2i(19, 0))])
	var over_river: int = sim.squad_leader[sim.stage_squad_ids[0]]
	var over_grass: int = sim.squad_leader[sim.stage_squad_ids[1]]
	for t in 10: sim.step()
	var lv: PackedByteArray = sim.native.get_unit_layers()
	_check(lv[over_river] == 1 and lv[over_grass] == 1, "壊れる前は2人とも橋の上（lv %d・%d）" % [lv[over_river], lv[over_grass]])
	_check(sim.alive[over_river] and sim.alive[over_grass], "壊れる前は2人とも生きている")
	for s: Dictionary in sim.structures.list:
		sim.native.adjust_unit_hp(s.unit, -10000.0)
	for t in 10: sim.step()
	lv = sim.native.get_unit_layers()
	_check(int(sim.native.get_under_count()) == 0, "壊れた橋の下の面は無くなる")
	_check(not sim.alive[over_river], "川の上にいた兵は落ちて倒れる")
	_check(sim.alive[over_grass] and lv[over_grass] == 0, "地面の上にいた兵は降りて生きている（lv %d）" % lv[over_grass])


# 弾の高さ：青の弓を北から橋の下（CROSS_X, BRIDGE_Y）へ歩かせ、着いてから赤の弓を射程に入れて、150 刻みの間に当てた回数を数える。
func _check_shot_layers() -> void:
	var deck := _under_archer(Vector2i(22, BRIDGE_Y), Vector2(16.5, BRIDGE_Y + 0.5), [])   # 赤は橋の上（高い所の東の端）から橋の上を歩く
	_check(deck.lv == 2 and deck.red_lv == 1 and deck.hits == 0 and deck.blocked == 0,
		"橋の下の弓と橋の上の弓は、橋の板があるので撃ち合わない（青 %d 回・赤 %d 回・止められた弾 %d）" % [deck.hits, deck.red_hits, deck.blocked])
	var bank := _under_archer(Vector2i(CROSS_X, H - 1), Vector2(CROSS_X + 0.5, 12.5), [])
	_check(bank.lv == 2 and bank.hits > 0, "橋の下の弓は、岸の地面の敵には当てる（%d 回）" % bank.hits)
	var low := _under_archer(Vector2i(CROSS_X, H - 1), Vector2(CROSS_X + 0.5, 12.5), [{"id": "test_low_wall", "x": CROSS_X, "y": 10}])
	_check(low.lv == 2 and low.hits == 0 and low.blocked == 0,
		"橋の下の弓は地面の高さから撃つので、低い壁（高さ 6）の向こうは撃たない（当てた %d・止められた弾 %d）" % [low.hits, low.blocked])


func _under_archer(red_from: Vector2i, red_to: Vector2, objects: Array) -> Dictionary:
	var raw := BattleMap.blank_dict(W, H)
	raw.objects = [{"id": "test_high_bridge", "x": 2, "y": BRIDGE_Y}]
	raw.objects.append_array(objects)
	var sim := _sim(_map(raw), [squad(0, Vector2i(CROSS_X, 2), 0, "archer"), squad(1, red_from, 0, "archer")])
	var blue_sq: int = sim.stage_squad_ids[0]
	var red_sq: int = sim.stage_squad_ids[1]
	var me: int = sim.squad_leader[blue_sq]
	var red: int = sim.squad_leader[red_sq]
	var spot := Vector2(CROSS_X + 0.5, BRIDGE_Y + 0.5)
	sim.order_move(blue_sq, spot)
	var r := {"lv": -1, "red_lv": -1, "hits": 0, "red_hits": 0, "blocked": 0}
	var arrived := -1
	var blocked_at := 0
	var counts: bool = sim.native.has_method("get_shots_blocked")
	for t in 600:
		sim.step()
		if arrived < 0 and int(sim.native.get_unit_layers()[me]) == 2 and sim.pos[me].distance_to(spot) < 0.4:
			arrived = t
			blocked_at = int(sim.native.get_shots_blocked()) if counts else 0
			sim.order_move(red_sq, red_to)
		if arrived < 0: continue
		for e: Dictionary in sim.events:
			if e.type != "hit": continue
			if e.from == me: r.hits += 1
			elif e.from == red: r.red_hits += 1
		if t - arrived >= 150: break
	r.lv = int(sim.native.get_unit_layers()[me]) if arrived >= 0 else -1
	r.red_lv = int(sim.native.get_unit_layers()[red])
	r.blocked = (int(sim.native.get_shots_blocked()) - blocked_at) if counts else -1
	return r


# 跳ね返りの弾（#3142 の続き）：青の跳ね返りの兵が橋の下 (CROSS_X, BRIDGE_Y) に着いたら、赤の兵2人を呼ぶ。
#   1人は南の岸から橋の下の CROSS_X+6 へ、もう1人は橋の上の東の端から橋の上の CROSS_X+3 へ（青と橋の下の赤の間の真上）。
#   青は板の向こうの橋の上の赤を狙わず橋の下の赤を狙い、弾は地面の高さで板の下を通るので、橋の上の赤には当たらず
#   橋の下の赤に当たる。
func _check_ricochet_under() -> void:
	var raw := BattleMap.blank_dict(W, H)
	raw.objects = [{"id": "test_high_bridge", "x": 2, "y": BRIDGE_Y}]
	var sim := _sim(_map(raw), [squad(0, Vector2i(CROSS_X, 2), 0, "test_ricochet"), squad(1, Vector2i(CROSS_X + 6, H - 1)),
		squad(1, Vector2i(22, BRIDGE_Y))], _units())
	var ids: Array = sim.stage_squad_ids
	var me: int = sim.squad_leader[ids[0]]
	var red: int = sim.squad_leader[ids[1]]
	var deck: int = sim.squad_leader[ids[2]]
	var spot := Vector2(CROSS_X + 0.5, BRIDGE_Y + 0.5)
	var red_spot := Vector2(CROSS_X + 6.5, BRIDGE_Y + 0.5)
	var deck_spot := Vector2(CROSS_X + 3.5, BRIDGE_Y + 0.5)
	sim.order_move(ids[0], spot)
	var hits := {"red": 0, "deck": 0}
	var called := false
	var ready := -1
	for t in 1200:
		sim.step()
		var layers: PackedByteArray = sim.native.get_unit_layers()
		if not called and layers[me] == 2 and sim.pos[me].distance_to(spot) < 0.4:
			called = true
			sim.order_move(ids[1], red_spot)
			sim.order_move(ids[2], deck_spot)
		if called and ready < 0 and layers[red] == 2 and sim.pos[red].distance_to(red_spot) < 0.4 and sim.pos[deck].distance_to(deck_spot) < 0.4:
			ready = t
		if ready < 0: continue
		for e: Dictionary in sim.events:
			if e.type != "hit" or e.from != me: continue
			if e.to == red: hits.red += 1
			elif e.to == deck: hits.deck += 1
		if t - ready >= 150: break
	var layers: PackedByteArray = sim.native.get_unit_layers()
	_check(ready >= 0 and layers[me] == 2 and layers[deck] == 1 and hits.deck == 0 and hits.red > 0,
		"橋の下の跳ね返りの弾は、橋の上の赤に当たらず（%d 回）橋の下の赤に当たる（%d 回、着いた刻み %d）" % [hits.deck, hits.red, ready])


# 近接の部隊（隊長＋兵4）が、橋の上で動かない的を攻める。兵は坂から橋の上へ上がって殴る（橋の下・橋の横で立ち止まらない）
func _check_melee_climb() -> void:
	var raw := BattleMap.blank_dict(W, H)
	raw.objects = [{"id": "test_high_bridge", "x": 2, "y": BRIDGE_Y}]
	var blue := squad(0, Vector2i(CROSS_X, BRIDGE_Y + 3), 4)
	blue.hold = false
	var sim := _sim(_map(raw), [blue, squad(1, Vector2i(CROSS_X, BRIDGE_Y), 0, "test_post")], _units())
	var post: int = sim.squad_leader[sim.stage_squad_ids[1]]
	var members: Array = sim.squad_members[sim.stage_squad_ids[0]]
	var hitters := {}
	var below_ticks := 0
	for t in 1500:
		sim.step()
		for e: Dictionary in sim.events:
			if e.type == "hit" and e.to == post: hitters[e.from] = true
		var lv: PackedByteArray = sim.native.get_unit_layers()
		for u: int in members:
			if sim.alive[u] and lv[u] == 2: below_ticks += 1
	var lv_end: PackedByteArray = sim.native.get_unit_layers()
	var on_deck := 0
	for u: int in members:
		if sim.alive[u] and lv_end[u] == 1: on_deck += 1
	# 橋は幅1マスなので、的の隣に立てるのは数人（今までは2人が殴り、3人は橋の下・横で立ち止まっていた）
	_check(hitters.size() >= 3 and on_deck == members.size() and below_ticks < 500,
		"近接の部隊の5人のうち %d 人が的を殴り、%d 人が橋の上にいる（橋の下にいた延べ %d 刻み）" % [hitters.size(), on_deck, below_ticks])


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
		print("OK ", label)
	else:
		failed += 1
		print("NG ", label)
