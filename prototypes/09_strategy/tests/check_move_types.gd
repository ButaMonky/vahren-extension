# 動き方の種類（move_types.json）の合格の試験（TASK-005b）。Claude が書いたもの。Codex は変えないこと。
# 実行：<godot> --headless --path prototypes/09_strategy --script res://tests/check_move_types.gd
# 全部通れば最後に「動き方の試験：成功 N、失敗 0」と出て、終了コード 0。
#
# 地図（14×6、地面の高さ 4）：x 0〜3 草地、x 4〜7 水（印「水」）、x 8〜9 草地（(9,5) だけ湿地＝印「沼」）、
# x 10〜13 は高さ 9 の台（段差 5：歩きは登れる、騎馬（max_step 4）は登れない）。
extends SceneTree

const OldWater := preload("res://tests/support/legacy_water.gd")

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
const EffectData := preload("res://scripts/effect_data.gd")

var ok := 0
var ng := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


func make_sim(data: Dictionary) -> BattleSim:
	var m: Dictionary = BattleMap.blank_dict(14, 6)
	m["terrain_palette"] = {"g": "grass", "w": "water", "m": "marsh"}
	var t_rows: Array = []
	var h_rows: Array = []
	for y in 6:
		t_rows.append("gggg" + "wwww" + "g" + ("m" if y == 5 else "g") + "gggg")
		h_rows.append("04".repeat(10) + "09".repeat(4))
	m["terrain"] = t_rows
	m["height"] = h_rows
	var map := BattleMap.new()
	map.setup(m, data["terrains"], data["rules"], data["objects"])
	var units: Dictionary = data["units"].duplicate(true)
	var nixie: Dictionary = (units["soldier"] as Dictionary).duplicate(true)
	nixie["move"] = "aquatic"
	units["nixie"] = nixie
	var cavalry: Dictionary = (units["soldier"] as Dictionary).duplicate(true)
	cavalry["move"] = "horse"
	units["cavalry"] = cavalry
	var squads: Array = []
	for u in [["nixie", 0, Vector2(4.3, 2.5)], ["soldier", 0, Vector2(0.3, 0.5)], ["cavalry", 0, Vector2(8.5, 0.5)], ["soldier", 1, Vector2(13.5, 5.5)]]:
		squads.append({"team": u[1], "leader": u[0], "x": u[2].x, "y": u[2].y, "facing": [1, 0], "troops": []})
	var sim := BattleSim.new()
	sim.setup(map, {"squads": squads}, units, data["rules"], 11, [], data["effects"], data["move_types"])
	for t in 2:
		sim.set_auto(t, false)
	return sim


func region(sim: BattleSim, mt: int, x: int, y: int) -> int:
	var r: PackedInt32Array = sim.native.get_regions(mt)
	return r[y * 14 + x]


func _init() -> void:
	var data := DataLoader.load_all()
	OldWater.block_in_catalog(data.terrains)
	# ---- データ ----
	var mv: Dictionary = data["move_types"]
	var ids: Array = mv.keys()
	ids.sort()
	check("move_types.json の 4 個", ids, ["aquatic", "fly", "foot", "horse"])
	check("水上歩行：水に入れて速さ 2 倍", [mv["aquatic"]["tags"]["水"]["enter"], mv["aquatic"]["tags"]["水"]["speed_mul"]], [true, 2.0])
	check("騎馬：登れる段差 4・沼に入れない", [mv["horse"]["max_step"], mv["horse"]["tags"]["沼"]["enter"]], [4, false])
	check("省略した段差は -1", mv["foot"]["max_step"], -1)
	check("地形の印：水", data["terrains"]["water"]["tags"], ["水"])
	check("変な入力でも落ちない", EffectData.move_types({"x": 1, "y": {"tags": {"水": 3}}}).keys(), ["y"])

	var sim := make_sim(data)
	check("追加した動き方は名前の文字の順（2 = aquatic、3 = horse）", sim.move_ids, ["aquatic", "horse"])
	# ---- 区域番号（動き方ごと） ----
	check("歩き：水の向こうへは行けない", region(sim, 0, 1, 1) != region(sim, 0, 9, 1), true)
	check("歩き：段差 5 の台へは登れる", region(sim, 0, 9, 1) == region(sim, 0, 12, 1), true)
	check("歩き：湿地に入れる", region(sim, 0, 9, 5) >= 0, true)
	check("水上歩行：水を渡って向こうへ行ける", region(sim, 2, 1, 1) == region(sim, 2, 12, 1), true)
	check("騎馬：段差 5 の台へは登れない", region(sim, 3, 9, 1) != region(sim, 3, 12, 1), true)
	check("騎馬：湿地には入れない（-1）", region(sim, 3, 9, 5), -1)
	check("飛行の区域番号は全部 -1", region(sim, 1, 5, 2), -1)

	# ---- 動き：水上歩行は水の上を 4 倍の速さで進む（重さ 0.5 倍・速さ 2 倍）。歩きは草地を普通に進む ----
	var x0_nixie: float = sim.pos[0].x
	var x0_foot: float = sim.pos[1].x
	sim.order_move(0, Vector2(7.7, 2.5))
	sim.order_move(1, Vector2(3.7, 0.5))
	for k in 15:
		sim.step()
	var dn: float = sim.pos[0].x - x0_nixie
	var df: float = sim.pos[1].x - x0_foot
	print("0.5 秒で進んだ距離：水上歩行 %.2f マス、歩き %.2f マス" % [dn, df])
	check("水上歩行は水の上を速く進む（3 マス以上）", dn >= 3.0, true)
	check("歩きは普通の速さ（1.5 マス未満）", df < 1.5, true)

	# ---- 地形の変化：水を草地に変えると、歩きでも渡れる ----
	var cells := PackedInt32Array()
	var hs := PackedInt32Array()
	var walk := PackedByteArray()
	var cost := PackedInt32Array()
	var fx := PackedInt32Array()
	for y in 6:
		for x in range(4, 8):
			var i := y * 14 + x
			sim.map.terrain[i] = "grass"
			var pr: Array = sim.cell_props(i)
			cells.append(i)
			hs.append(sim.map.surface_at(i))
			walk.append(pr[0])
			cost.append(pr[1])
			fx.append(pr[2])
	sim.native.set_cells(cells, hs, walk, cost, fx)
	sim.update_cell_kinds(cells)
	check("水を草地に変えると歩きでも渡れる", region(sim, 0, 1, 1) == region(sim, 0, 9, 1), true)
	check("水上歩行も渡れるまま", region(sim, 2, 1, 1) == region(sim, 2, 12, 1), true)

	# ---- 動き方を渡さないと、今までどおり ----
	var plain := BattleSim.new()
	var m2: Dictionary = BattleMap.blank_dict(6, 6)
	var map2 := BattleMap.new()
	map2.setup(m2, data["terrains"], data["rules"], data["objects"])
	plain.setup(map2, {"squads": [{"team": 0, "leader": "soldier", "x": 1.5, "y": 1.5, "facing": [1, 0], "troops": []},
		{"team": 1, "leader": "soldier", "x": 4.5, "y": 4.5, "facing": [1, 0], "troops": []}]}, data["units"], data["rules"], 1)
	check("動き方なし：追加した動き方は空", plain.move_ids, [])

	# ---- 同じ種なら同じ結果 ----
	var hs2: Array = []
	for run in 2:
		var s := make_sim(data)
		s.order_move(0, Vector2(12.5, 2.5))
		s.order_move(2, Vector2(12.5, 0.5))
		for k in 300:
			s.step()
		hs2.append(s.checksum())
	check("同じ種なら同じ結果", hs2[0], hs2[1])
	print("動き方の照合値：", hs2[0])

	print("動き方の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
