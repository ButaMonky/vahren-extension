# 効果・地形のデータを v2 にそろえる道具（effect_data.gd）と、地図の上書きの合格の試験（TASK-005c）。Claude が書いたもの。Codex は変えないこと。
# 実行：<godot> --headless --path prototypes/09_strategy --script res://tests/check_effect_data.gd
# 全部通れば最後に「データの試験：成功 N、失敗 0」と出て、終了コード 0。
extends SceneTree

const EffectData := preload("res://scripts/effect_data.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const DataLoader := preload("res://scripts/data_loader.gd")

var ok := 0
var ng := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


func _init() -> void:
	# ---- 効果（v1 → v2） ----
	var e1 := EffectData.effects_v2({"comment": "説明", "burn": {"name": "やけど", "color": "#ff0000"}})
	check("v1：説明の行は無視", e1.keys(), ["burn"])
	check("v1：足りない項目は初期値", [e1["burn"]["stack"], e1["burn"]["max_stacks"], e1["burn"]["duration_sec"], e1["burn"]["period_sec"], e1["burn"]["speed_mul"], e1["burn"]["resist"], e1["burn"]["fly_immune"]],
		["refresh", 1, 0.0, 1.0, 1.0, "", false])
	check("v1：名前と色はそのまま", [e1["burn"]["name"], e1["burn"]["color"]], ["やけど", "#ff0000"])
	var e2 := EffectData.effects_v2({"format": "vahren-effects", "version": 2, "effects": {"x": {"stack": "add", "max_stacks": 4}}})
	check("v2：名前が無ければ id", e2["x"]["name"], "x")
	check("v2：書いた項目", [e2["x"]["stack"], e2["x"]["max_stacks"]], ["add", 4])
	var real := EffectData.effects_v2(DataLoader.load_json("res://data/effects.json"))
	var real_ids: Array = real.keys()
	real_ids.sort()
	check("data/effects.json は v2 の 14 個（状態異常の見た目の6個を足した）", real_ids, ["blind", "burn", "chill", "confusion", "fear", "guard", "heal", "illusion", "paralysis", "poison", "silence", "slow", "stone", "wet"])
	check("毒は足していく・上限 10・1 秒で -2・飛行は除外", [real["poison"]["stack"], int(real["poison"]["max_stacks"]), float(real["poison"]["hp_per_period"]), real["poison"]["fly_immune"]], ["add", 10, -2.0, true])
	check("読み込み（load_all）でも v2", DataLoader.load_all()["effects"].has("poison") and not DataLoader.load_all()["effects"].has("comment"), true)

	# ---- 地形（v1 → v2） ----
	var t1 := EffectData.terrains_v2({"comment": "説明", "water": {"name": "水", "passable": false, "move_cost": 10},
		"poison": {"name": "毒沼", "passable": true, "move_cost": 22, "effects": ["poison", "slow"]}})
	check("v1：説明の行は無視", t1.size(), 2)
	check("v1：通れない地形は cost が null", [t1["water"]["cost"], t1["water"]["passable"], t1["water"]["move_cost"]], [null, false, 10])
	check("v1：通れる地形の cost は move_cost", [t1["poison"]["cost"], t1["poison"]["passable"], t1["poison"]["move_cost"]], [22, true, 22])
	check("v1：効果の名前は {id, stacks} に", t1["poison"]["effects"], [{"id": "poison", "stacks": 1}, {"id": "slow", "stacks": 1}])
	check("v1：印は空", t1["poison"]["tags"], [])
	var t2 := EffectData.terrains_v2({"format": "vahren-terrains", "version": 2, "terrains": {
		"lake": {"name": "湖", "cost": null, "tags": ["水"]},
		"holy": {"name": "聖域", "cost": 12, "tags": ["神聖"], "effects": [{"id": "heal", "stacks": 2}]}}})
	check("v2：cost null は通れない", [t2["lake"]["passable"], t2["lake"]["move_cost"], t2["lake"]["tags"]], [false, 10, ["水"]])
	check("v2：cost と効果", [t2["holy"]["passable"], t2["holy"]["move_cost"], t2["holy"]["effects"]], [true, 12, [{"id": "heal", "stacks": 2}]])
	check("v1 を 2 回そろえても同じ", EffectData.terrains_v2(t1), t1)
	check("v2 を 2 回そろえても同じ", EffectData.terrains_v2(t2), t2)
	check("読み込み（load_all）の地形も cost つき", DataLoader.load_all()["terrains"]["magma"]["cost"], null)

	# ---- 上書き ----
	var o := EffectData.apply_overrides(t1, {"water": {"cost": 14}, "poison": {"effects": [{"id": "poison", "stacks": 3}]}, "nothing": {"cost": 1}})
	check("上書き：通れるようになる", [o["water"]["cost"], o["water"]["passable"], o["water"]["move_cost"]], [14, true, 14])
	check("上書き：効果は丸ごと入れ替え", o["poison"]["effects"], [{"id": "poison", "stacks": 3}])
	check("上書き：無い地形は無視", o.has("nothing"), false)
	check("上書き：元は変わらない", [t1["water"]["cost"], t1["poison"]["effects"].size()], [null, 2])
	check("古い小さな言語：通行だけ移す", EffectData.overrides_from_scripts({"magma": "通行 可\n毎 1 秒 火ダメージ 8", "rock": "通行 不可"}),
		{"magma": {"cost": 10}, "rock": {"cost": null}})

	# ---- 地図ファイル ----
	var data := DataLoader.load_all()
	var m: Dictionary = BattleMap.blank_dict(4, 4)
	m["terrain_overrides"] = {"grass": {"cost": 30, "tags": ["平地"]}}
	m["zones"] = [{"name": "毒の霧", "effect": "poison", "shape": "rect", "rect": [[0, 0], [1, 1]], "stacks": 3}]
	var bm := BattleMap.new()
	bm.setup(m, data["terrains"], data["rules"], data["objects"])
	check("地図の上書きが効く", [bm.terrain_defs["grass"]["move_cost"], bm.terrain_defs["grass"]["tags"]], [30, ["平地"]])
	check("元の地形の定義は変わらない", data["terrains"]["grass"]["move_cost"], 10)
	var saved: Dictionary = bm.to_dict()
	check("上書きを保存する", saved.get("terrain_overrides"), {"grass": {"cost": 30, "tags": ["平地"]}})
	check("効果範囲の重なりを保存する", saved["zones"][0].get("stacks"), 3)
	check("文字にしても上書きが残る", BattleMap.dict_to_text(saved).contains("terrain_overrides"), true)
	var old: Dictionary = BattleMap.blank_dict(4, 4)
	old["terrain_scripts"] = {"grass": "通行 不可"}
	var bm2 := BattleMap.new()
	bm2.setup(old, data["terrains"], data["rules"], data["objects"])
	check("古い terrain_scripts は上書きに直す", [bm2.terrain_overrides, bm2.terrain_defs["grass"]["passable"]], [{"grass": {"cost": null}}, false])
	check("古い terrain_scripts は保存しない", bm2.to_dict().has("terrain_scripts"), false)
	check("terrain_program.gd は消した", FileAccess.file_exists("res://scripts/terrain_program.gd"), false)

	print("データの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
