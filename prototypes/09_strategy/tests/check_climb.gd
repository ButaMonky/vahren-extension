# 区域番号と「届かない敵へ回り込む」の合格の試験（TASK-006）。Claude が書いたもの。Codex は変えないこと。
# 実行：<godot> --headless --path prototypes/09_strategy --script res://tests/check_climb.gd
# 全部通れば最後に「回り込みの試験：成功 N、失敗 0」と出て、終了コード 0。
#
# 試験の地図（32×16、高さは 0 が地面）：
#   x 22〜27・y 3〜12 は高さ 48 の台（城壁の上のつもり）。
#   「階段あり」では y 7〜8 の x 14〜21 が高さ 6,12,…,48 の階段になり、地面から台へ登れる。
#   「階段なし」では階段の所も地面（高さ 0）のままで、台は崖に囲まれて登れない。
extends SceneTree

const W := 32
const H := 16
const SOLDIER := {"hp": 60, "atk": 14, "def": 4, "range": 0.3, "ranged": false, "cooldown": 1.0, "speed": 2.0, "radius": 0.5, "move": "foot"}
const ARCHER := {"hp": 40, "atk": 12, "def": 2, "range": 6.0, "ranged": true, "cooldown": 1.4, "speed": 1.8, "radius": 0.45, "move": "foot"}
const RULES := {"tick_rate": 30, "max_step": 6, "uphill_cost": 2, "uphill_speed": 0.7, "downhill_speed": 1.1,
	"melee_max_height_diff": 16, "high_ground_damage_per_step": 0.012, "high_ground_damage_max_steps": 25,
	"ranged_range_per_step": 0.06, "damage_random": 0.1, "retarget_interval_ticks": 10, "time_limit_sec": 300, "engage_radius": 5.0}

var ok := 0
var ng := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


func heights_for(stairs: bool) -> PackedInt32Array:
	var hs := PackedInt32Array()
	hs.resize(W * H)
	for y in H:
		for x in W:
			var h := 0
			if x >= 22 and x <= 27 and y >= 3 and y <= 12:
				h = 48
			elif stairs and x >= 14 and x <= 21 and (y == 7 or y == 8):
				h = 6 * (x - 13)
			hs[y * W + x] = h
	return hs


func make_battle(stairs: bool) -> Object:
	var b: Object = ClassDB.instantiate("BattleNative")
	var walk := PackedByteArray()
	walk.resize(W * H)
	walk.fill(1)
	var cost := PackedInt32Array()
	cost.resize(W * H)
	cost.fill(10)
	var fx := PackedInt32Array()
	fx.resize(W * H)
	b.set_map(W, H, heights_for(stairs), walk, cost, fx)
	b.set_rules(RULES)
	b.add_unit_type(SOLDIER)   # 0
	b.add_unit_type(ARCHER)    # 1
	return b


func region_at(b: Object, x: int, y: int) -> int:
	var r: PackedInt32Array = b.get_regions()
	return r[y * W + x]


func max_height_reached(b: Object, team: int, hs: PackedInt32Array, best: int) -> int:
	var pos: PackedVector2Array = b.get_positions()
	var info: PackedInt32Array = b.get_unit_info()
	var alive: PackedByteArray = b.get_alive()
	for i in pos.size():
		if info[i * 3] != team or alive[i] == 0:
			continue
		var cx := clampi(int(pos[i].x), 0, W - 1)
		var cy := clampi(int(pos[i].y), 0, H - 1)
		best = maxi(best, hs[cy * W + cx])
	return best


func troops(kind: int, n: int) -> PackedInt32Array:
	var t := PackedInt32Array()
	for k in n:
		t.append(kind)
	return t


func _init() -> void:
	# ---------- 1) 区域番号 ----------
	var b := make_battle(true)
	b.begin(1)
	b.finish_setup()
	var regions: PackedInt32Array = b.get_regions()
	check("区域番号の数はマスの数", regions.size(), W * H)
	check("階段あり：地面と台は同じ区域", region_at(b, 2, 2) == region_at(b, 24, 8), true)
	check("区域番号は 0 以上", region_at(b, 2, 2) >= 0, true)

	var b2 := make_battle(false)
	b2.begin(1)
	b2.finish_setup()
	check("階段なし：地面と台は別の区域", region_at(b2, 2, 2) != region_at(b2, 24, 8), true)
	check("階段なし：地面どうしは同じ区域", region_at(b2, 2, 2) == region_at(b2, 30, 15), true)
	check("区域番号は小さいマス番号から 0,1,2…", [region_at(b2, 0, 0), region_at(b2, 22, 3)], [0, 1])

	# 歩けないマスは -1
	var b3 := make_battle(true)
	var walk3 := PackedByteArray()
	walk3.resize(W * H)
	walk3.fill(1)
	walk3[5 * W + 5] = 0
	var cost3 := PackedInt32Array()
	cost3.resize(W * H)
	cost3.fill(10)
	var fx3 := PackedInt32Array()
	fx3.resize(W * H)
	b3.set_map(W, H, heights_for(true), walk3, cost3, fx3)
	b3.begin(1)
	b3.finish_setup()
	check("歩けないマスは -1", region_at(b3, 5, 5), -1)

	# 途中で階段を壊す（set_cells）→ 別の区域。直す → 同じ区域
	var cells := PackedInt32Array([7 * W + 17, 8 * W + 17])
	var hs2 := PackedInt32Array([24, 24])
	var cst := PackedInt32Array([10, 10])
	var fxx := PackedInt32Array([0, 0])
	b.set_cells(cells, hs2, PackedByteArray([0, 0]), cst, fxx)
	check("階段を壊すと別の区域", region_at(b, 2, 2) != region_at(b, 24, 8), true)
	b.set_cells(cells, hs2, PackedByteArray([1, 1]), cst, fxx)
	check("階段を直すと同じ区域", region_at(b, 2, 2) == region_at(b, 24, 8), true)

	# 地図の差し替え（switch_map）でも作り直す
	var walk4 := PackedByteArray()
	walk4.resize(W * H)
	walk4.fill(1)
	var cost4 := PackedInt32Array()
	cost4.resize(W * H)
	cost4.fill(10)
	var fx4 := PackedInt32Array()
	fx4.resize(W * H)
	b.switch_map(W, H, heights_for(false), walk4, cost4, fx4, PackedVector2Array())
	check("地図を差し替えると作り直す", region_at(b, 2, 2) != region_at(b, 24, 8), true)

	# ---------- 2) 階段あり：崖の下にいる近接の部隊が、階段へ回り込んで登り、台の上の弓兵を倒す（3000 刻み以内） ----------
	var hs_on := heights_for(true)
	var results: Array = []
	for run in 2:
		var bb := make_battle(true)
		bb.begin(777)
		# 青は台のすぐ下（崖の前）に置く。弓兵は近いが、真上へは登れない。階段は離れた所にある
		var s0: int = bb.add_squad(0, 0, Vector2(20.5, 3.5), Vector2(1, 0))
		bb.add_troops(s0, troops(0, 8))
		var s1: int = bb.add_squad(0, 0, Vector2(20.5, 12.5), Vector2(1, 0))
		bb.add_troops(s1, troops(0, 8))
		var s2: int = bb.add_squad(1, 1, Vector2(24.5, 6.5), Vector2(-1, 0))
		bb.add_troops(s2, troops(1, 5))
		bb.set_squad_hold(s2, true)
		bb.finish_setup()
		var top := 0
		while bb.get_winner() == -1 and bb.get_tick() < 3000:
			bb.step()
			if bb.get_tick() % 15 == 0:
				top = max_height_reached(bb, 0, hs_on, top)
		results.append([bb.get_winner(), bb.get_tick(), String(bb.checksum()), top])
	print("階段あり：", results[0])
	check("階段あり：青（近接）の勝ち", results[0][0], 0)
	check("階段あり：青が台の上（高さ 42 以上）まで登った", results[0][3] >= 42, true)
	check("階段あり：同じ種なら同じ結果", results[0][2], results[1][2])

	# ---------- 3) 階段なし：登れない台の弓兵は狙わず、地面の敵へ向かう ----------
	var bc := make_battle(false)
	bc.begin(778)
	var t0: int = bc.add_squad(0, 0, Vector2(14.5, 6.5), Vector2(1, 0))
	bc.add_troops(t0, troops(0, 8))
	var t1: int = bc.add_squad(0, 0, Vector2(14.5, 10.5), Vector2(1, 0))
	bc.add_troops(t1, troops(0, 8))
	var t2: int = bc.add_squad(1, 1, Vector2(25.5, 8.5), Vector2(-1, 0))   # 台の上の弓兵（登れない）
	bc.add_troops(t2, troops(1, 5))
	bc.set_squad_hold(t2, true)
	var t3: int = bc.add_squad(1, 0, Vector2(2.5, 14.5), Vector2(1, 0))    # 地面の敵
	bc.add_troops(t3, troops(0, 4))
	bc.finish_setup()
	var info: PackedInt32Array = bc.get_unit_info()
	var archer_ids := {}
	for i in bc.unit_count():
		if info[i * 3 + 2] == t2:
			archer_ids[i] = true
	var bad := 0
	var ground_before: int = bc.get_squad_members(t3).size()
	while bc.get_winner() == -1 and bc.get_tick() < 900:
		bc.step()
		var tg: PackedInt32Array = bc.get_targets()
		var alive: PackedByteArray = bc.get_alive()
		for i in bc.unit_count():
			if info[i * 3] == 0 and alive[i] != 0 and archer_ids.has(tg[i]):
				bad += 1
	check("階段なし：近接が登れない弓兵を狙った回数", bad, 0)
	var alive_ground := 0
	var alive_now: PackedByteArray = bc.get_alive()
	for i in bc.unit_count():
		if info[i * 3 + 2] == t3 and alive_now[i] != 0:
			alive_ground += 1
	check("階段なし：地面の敵と戦って減らした", alive_ground < ground_before, true)

	print("回り込みの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
