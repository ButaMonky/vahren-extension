# 効果の土台（C++）の合格の試験（TASK-005a）。Claude が書いたもの。Codex は変えないこと。
# 実行：<godot> --headless --path prototypes/09_strategy --script res://tests/check_effects.gd
# 全部通れば最後に「効果の試験：成功 N、失敗 0」と出て、終了コード 0。
#
# 地図は 16×8 の平地。x 4〜7 は「毒沼」（毒 1 重・足止め、印 0 番「水」）、x 10〜11 は「聖域」（印 1 番「神聖」）。
# 部隊を動かさないため、両陣営とも CPU の命令は切る。敵は遠くに1体だけ置く（決着させないため）。
extends SceneTree

const W := 16
const H := 8
const RULES := {"tick_rate": 30, "max_step": 6, "time_limit_sec": 300, "engage_radius": 5.0}

var ok := 0
var ng := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


func unit_type(hp: float, move := "foot") -> Dictionary:
	return {"hp": hp, "atk": 1, "def": 0, "range": 0.3, "ranged": false, "cooldown": 1.0, "speed": 2.0, "radius": 0.3, "move": move}


# 効果のついた戦闘を作る。戻り値は {"b": BattleNative, "id": 名前 → ユニット番号, "fx": 名前 → 効果の番号}
func make() -> Dictionary:
	var b: Object = ClassDB.instantiate("BattleNative")
	var hs := PackedInt32Array()
	hs.resize(W * H)
	var walk := PackedByteArray()
	walk.resize(W * H)
	walk.fill(1)
	var cost := PackedInt32Array()
	cost.resize(W * H)
	cost.fill(10)
	var tfx := PackedInt32Array()
	tfx.resize(W * H)
	b.set_map(W, H, hs, walk, cost, tfx)
	b.set_rules(RULES)
	var fx := {}
	fx["poison"] = b.add_effect_def({"stack": "add", "max_stacks": 10, "duration_sec": 5.0, "period_sec": 1.0, "hp_per_period": -2.0, "resist": 0, "fly_immune": true})
	fx["slow"] = b.add_effect_def({"stack": "refresh", "speed_mul": 0.5, "fly_immune": true})
	fx["burn"] = b.add_effect_def({"stack": "max", "max_stacks": 3, "duration_sec": 3.0, "period_sec": 0.5, "hp_per_period": -4.0, "resist": 1})
	fx["guard"] = b.add_effect_def({"stack": "refresh", "duration_sec": 2.0, "def_add": 5.0})
	fx["haste"] = b.add_effect_def({"stack": "refresh", "cooldown_mul": 0.5})
	var plain: int = b.add_terrain_kind([], 0)
	var swamp: int = b.add_terrain_kind([{"def": fx["poison"], "stacks": 1}, {"def": fx["slow"]}], 1 << 0)
	var holy: int = b.add_terrain_kind([], 1 << 1)
	var kinds := PackedInt32Array()
	kinds.resize(W * H)
	for y in H:
		for x in W:
			var k := plain
			if x >= 4 and x <= 7:
				k = swamp
			elif x >= 10 and x <= 11:
				k = holy
			kinds[y * W + x] = k
	b.set_cell_kinds(kinds)
	var t_soldier: int = b.add_unit_type(unit_type(1000))
	var t_flyer: int = b.add_unit_type(unit_type(1000, "fly"))
	var t_resist: int = b.add_unit_type(unit_type(1000))
	var t_weak: int = b.add_unit_type(unit_type(1000))
	var t_saint: int = b.add_unit_type(unit_type(1000))
	var t_frail: int = b.add_unit_type(unit_type(5))
	b.set_unit_type_resist(t_resist, PackedFloat32Array([1.0, 0.0]))
	b.set_unit_type_resist(t_weak, PackedFloat32Array([-0.5, 0.0]))
	b.add_unit_type_tag_effect(t_saint, 1, fx["haste"], 1)
	b.begin(4242)
	b.set_auto_team(0, false)
	b.set_auto_team(1, false)
	var id := {}
	var place := [["A", t_soldier, Vector2(5.5, 3.5)], ["B", t_flyer, Vector2(6.5, 1.5)], ["C", t_resist, Vector2(5.5, 5.5)],
		["D", t_weak, Vector2(6.5, 6.5)], ["E", t_saint, Vector2(10.5, 3.5)], ["G", t_frail, Vector2(4.5, 0.5)]]
	for p in place:
		var s: int = b.add_squad(0, p[1], p[2], Vector2(1, 0))
		id[p[0]] = b.get_squad_members(s)[0]
	var sf: int = b.add_squad(1, t_soldier, Vector2(15.5, 7.5), Vector2(-1, 0))
	id["F"] = b.get_squad_members(sf)[0]
	b.finish_setup()
	return {"b": b, "id": id, "fx": fx}


func step_to(b: Object, t: int) -> void:
	while b.get_tick() < t:
		b.step()


func hp_of(b: Object, i: int) -> float:
	var hp: PackedFloat32Array = b.get_hp()
	return hp[i]


func effects_of(b: Object, i: int) -> Array:
	# [[効果の番号, 重なり], ...]（残り刻みは除く）
	var a: PackedInt32Array = b.get_unit_effects(i)
	var out: Array = []
	for k in range(0, a.size(), 3):
		out.append([a[k], a[k + 1]])
	return out


func _init() -> void:
	var w := make()
	var b: Object = w["b"]
	var id: Dictionary = w["id"]
	var fx: Dictionary = w["fx"]

	# 技などから1回だけかける（max の重なり方）
	b.apply_effect(id["E"], fx["burn"], 2)
	check("max：2 重", effects_of(b, id["E"]), [[fx["burn"], 2]])
	b.apply_effect(id["E"], fx["burn"], 1)
	check("max：弱い方では変わらない", effects_of(b, id["E"]), [[fx["burn"], 2]])
	b.apply_effect(id["A"], fx["guard"], 3)
	check("refresh：何重かけても 1 重", effects_of(b, id["A"]), [[fx["guard"], 1]])

	# 15 刻み（0.5 秒）：やけどの体力の増減（-4 × 2 重）
	step_to(b, 15)
	check("やけど：0.5 秒で -8", hp_of(b, id["E"]), 992.0)
	b.apply_effect(id["E"], fx["burn"], 5)
	var e_eff: Array = effects_of(b, id["E"])
	check("max：上限 3 重", e_eff[0], [fx["burn"], 3])
	check("守りの数値（守り +5）", Array(b.get_unit_mods(id["A"])), [1.0, 1.0, 1.0, 5.0, 0.0])

	# 30 刻み（1 秒）：毒沼から毒 1 重と足止め
	step_to(b, 30)
	check("毒沼：毒と足止めがかかる（守りは効果の番号の順で後ろ）", effects_of(b, id["A"]), [[fx["poison"], 1], [fx["slow"], 1], [fx["guard"], 1]])
	check("毒沼：毒で -2", hp_of(b, id["A"]), 998.0)
	check("足止め：速さ 0.5", b.get_unit_mods(id["A"])[0], 0.5)
	check("飛んでいると地形からかからない", effects_of(b, id["B"]), [])
	check("耐性 1.0 の毒はかからない（足止めはかかる）", effects_of(b, id["C"]), [[fx["slow"], 1]])
	check("弱点 -0.5 は 1.5 倍（-3）", hp_of(b, id["D"]), 997.0)
	check("印の効果：聖域で技の間隔 0.5", b.get_unit_mods(id["E"])[2], 0.5)

	# 60 刻み：体力 5 のユニットは毒で倒れる（-2、-4）
	step_to(b, 60)
	var alive: PackedByteArray = b.get_alive()
	check("毒で倒れる", alive[id["G"]], 0)

	# 300 刻み（10 秒）：毒は 10 重で止まる。体力は -2-4-…-20 = -110
	step_to(b, 300)
	check("add：上限 10 重", effects_of(b, id["A"])[0], [fx["poison"], 10])
	check("10 秒で -110", hp_of(b, id["A"]), 890.0)
	check("守り（2 秒）は消えている", effects_of(b, id["A"]).size(), 2)

	# 毒沼を平地に変える（地形の変化）→ 毒はもうかからず、5 秒後に消える。足止め（時間 0）はすぐ消える
	var cells := PackedInt32Array()
	var ks := PackedInt32Array()
	for y in H:
		for x in range(4, 8):
			cells.append(y * W + x)
			ks.append(0)
	b.set_cell_kinds_at(cells, ks)
	step_to(b, 335)
	check("足止めは次の間隔で消える", effects_of(b, id["A"]), [[fx["poison"], 10]])
	check("足止めが消えると速さ 1", b.get_unit_mods(id["A"])[0], 1.0)
	step_to(b, 460)
	check("毒は最後にかかってから 5 秒で消える", effects_of(b, id["A"]), [])
	check("消えるまでの体力（-20 × 4 回）", hp_of(b, id["A"]), 810.0)

	# 同じ種なら同じ結果
	var r1: Array = []
	for run in 2:
		var w2 := make()
		var b2: Object = w2["b"]
		b2.apply_effect(w2["id"]["E"], w2["fx"]["burn"], 2)
		step_to(b2, 400)
		r1.append([String(b2.checksum()), Array(b2.get_hp())])
	check("同じ種なら同じ結果", r1[0], r1[1])
	print("効果ありの照合値：", r1[0][0])

	print("効果の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
