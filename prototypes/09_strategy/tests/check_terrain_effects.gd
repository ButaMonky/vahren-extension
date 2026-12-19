# 地形・効果範囲・兵種の耐性と印の効果が、実際の戦闘（BattleSim）で効くかの合格の試験（TASK-005c）。Claude が書いたもの。Codex は変えないこと。
# 実行：<godot> --headless --path prototypes/09_strategy --script res://tests/check_terrain_effects.gd
# 全部通れば最後に「地形の効果の試験：成功 N、失敗 0」と出て、終了コード 0。
#
# 地図（12×6）：x 0〜3 が毒沼（poison）、x 4〜7 が砂浜（この地図だけ印「神聖」を付ける）、x 8〜11 が草地。
# 草地の右下（x 8〜11、y 3〜5）に「守り」の効果範囲。
extends SceneTree

const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")

var ok := 0
var ng := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


func effects_of(sim, i: int) -> Array:
	var a: PackedInt32Array = sim.native.get_unit_effects(i)
	var out: Array = []
	for k in range(0, a.size(), 3):
		out.append(sim.effect_ids[a[k]])
	return out


func make_sim(data: Dictionary, with_effects: bool) -> BattleSim:
	var m: Dictionary = BattleMap.blank_dict(12, 6)
	m["terrain_palette"] = {"p": "poison", "s": "sand", "g": "grass"}
	var rows: Array = []
	for y in 6:
		rows.append("pppp" + "ssss" + "gggg")
	m["terrain"] = rows
	m["terrain_overrides"] = {"sand": {"tags": ["神聖"]}}
	m["zones"] = [{"name": "守りの陣", "effect": "guard", "shape": "rect", "rect": [[8, 3], [11, 5]]}]
	var map := BattleMap.new()
	map.setup(m, data["terrains"], data["rules"], data["objects"])
	var units: Dictionary = data["units"].duplicate(true)
	var saint: Dictionary = (units["soldier"] as Dictionary).duplicate(true)
	saint["name"] = "聖女"
	saint["resist"] = {"poison": 1.0}
	saint["on_tags"] = {"神聖": [{"id": "heal"}]}
	units["saint"] = saint
	var squads: Array = []
	for u in [["soldier", 0, Vector2(1.5, 1.5)], ["saint", 0, Vector2(2.5, 3.5)], ["saint", 0, Vector2(5.5, 2.5)],
			["soldier", 0, Vector2(9.5, 4.5)], ["griffin", 0, Vector2(1.5, 4.5)], ["soldier", 1, Vector2(10.5, 0.5)]]:
		squads.append({"team": u[1], "leader": u[0], "x": u[2].x, "y": u[2].y, "facing": [1, 0], "troops": [], "hold": true})
	var sim := BattleSim.new()
	sim.setup(map, {"squads": squads}, units, data["rules"], 7, [], data["effects"] if with_effects else {})
	for t in 2:
		sim.set_auto(t, false)
	return sim


func _init() -> void:
	var data := DataLoader.load_all()
	var sim := make_sim(data, true)
	check("効果の番号は名前の文字の順", sim.effect_ids, ["blind", "burn", "chill", "confusion", "fear", "guard", "heal", "illusion", "paralysis", "poison", "silence", "slow", "stone", "wet"])
	check("耐性の名前は文字の順", sim.resist_ids, ["cold", "fire", "poison"])
	check("印の名前に「神聖」がある", sim.tag_ids.has("神聖"), true)
	for k in 30:
		sim.step()
	check("毒沼の兵：毒と足止め", effects_of(sim, 0), ["poison", "slow"])
	check("毒沼の兵：1 秒で -2", sim.hp[0], sim.max_hp[0] - 2.0)
	check("毒の耐性 1.0 の聖女：足止めだけ", effects_of(sim, 1), ["slow"])
	check("聖域（神聖の印）の聖女：回復", effects_of(sim, 2), ["heal"])
	check("草地の守りの陣の兵：守り", effects_of(sim, 3), ["guard"])
	check("守りの陣：守り +5", sim.native.get_unit_mods(3)[3], 5.0)
	check("毒沼の上を飛ぶグリフォン：何もかからない", effects_of(sim, 4), [])
	check("陣の外の敵：何もかからない", effects_of(sim, 5), [])

	# 地形の変化（マップギミックの地形の変化と同じ道）：毒沼を草地に変えると、もう毒は増えない
	var cells := PackedInt32Array()
	for y in 6:
		for x in 4:
			cells.append(y * 12 + x)
			sim.map.terrain[y * 12 + x] = "grass"
	sim.update_cell_kinds(cells)
	for k in 31:   # 足止め（時間 0）は「次の間隔 ＋ 1 刻み」で消える
		sim.step()
	var e0: PackedInt32Array = sim.native.get_unit_effects(0)
	check("草地に変えると毒は増えない（1 重のまま）", [sim.effect_ids[e0[0]], e0[1]], ["poison", 1])
	check("足止めは消える", effects_of(sim, 0), ["poison"])

	# 効果を渡さないと、今までどおり何もしない
	var plain := make_sim(data, false)
	for k in 30:
		plain.step()
	check("効果なし：毒沼でも体力は減らない", plain.hp[0], plain.max_hp[0])
	check("効果なし：効果の番号は空", plain.effect_ids, [])

	# 同じ種なら同じ結果
	var hs: Array = []
	for run in 2:
		var s := make_sim(data, true)
		for k in 200:
			s.step()
		hs.append(s.checksum())
	check("同じ種なら同じ結果", hs[0], hs[1])
	print("地形の効果の照合値：", hs[0])

	print("地形の効果の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
