# 「地形の種類」パネル（TASK-008）の合格の試験。Claude が書いたもの。Codex は変えないこと。
# 実行（画面あり）：<console.exe> --path prototypes/09_strategy --script res://tests/editor_terrain_panel.gd
# 全部通れば最後に「地形の種類パネルの試験：成功 N、失敗 0」と出て、終了コード 0。
extends SceneTree

const OldWater := preload("res://tests/support/legacy_water.gd")

const EffectData := preload("res://scripts/effect_data.gd")
const TerrainPanel := preload("res://scripts/editor/panel_terrain_types.gd")

var ok := 0
var ng := 0


func check(name: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", name)
	else:
		ng += 1
		print("NG ", name, "　結果=", got, "　期待=", want)


func _initialize() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	OldWater.block_in_catalog(ed.common_terrain_defs)
	ed.refresh_world_terrains()
	var p = TerrainPanel.new()
	p.editor = ed
	check("タブの名前", p.title, "地形の種類")

	# ---- 全体（data/terrains.json） ----
	p.select("forest")
	check("重さを変える", p.set_cost(true, 25), "")
	check("全体の定義が変わる", [ed.data.terrains.forest.cost, ed.data.terrains.forest.move_cost, ed.data.terrains.forest.passable], [25, 25, true])
	check("地図の定義も変わる", ed.map.terrain_defs.forest.move_cost, 25)
	check("記録の名前", ed.history.undo_label(), "地形の進む重さ")
	ed.undo()
	check("元に戻す", [ed.data.terrains.forest.cost, ed.map.terrain_defs.forest.move_cost], [18, 18])
	ed.redo()
	check("やり直す", ed.data.terrains.forest.cost, 25)
	check("入れなくする", [p.set_cost(false, 10), ed.data.terrains.forest.cost, ed.data.terrains.forest.passable], ["", null, false])
	check("重さ 0 はだめ", p.set_cost(true, 0) != "", true)
	check("だめなときは変わらない", ed.data.terrains.forest.cost, null)
	check("印：空白と重なりを取り除く", [p.set_tags(["林", " 林 ", "森", ""]), ed.data.terrains.forest.tags], ["", ["林", "森"]])
	check("効果を変える", [p.set_effects([{"id": "slow", "stacks": 2}]), ed.data.terrains.forest.effects], ["", [{"id": "slow", "stacks": 2}]])
	check("無い効果はだめ", p.set_effects([{"id": "nothing"}]) != "", true)
	check("重なり 0 はだめ", p.set_effects([{"id": "slow", "stacks": 0}]) != "", true)
	check("名前が空はだめ", p.set_name("  ") != "", true)
	check("名前を変える", [p.set_name("深い林"), ed.data.terrains.forest.name], ["", "深い林"])
	check("色を変える", [p.set_color(Color(1, 0, 0)), ed.data.terrains.forest.color], ["", "#ff0000"])
	check("保存していない印", p.unsaved, true)

	# ---- この地図だけ（上書き） ----
	p.set_mode(p.MODE_MAP)
	p.select("grass")
	check("上書きで重さを変える", p.set_cost(true, 30), "")
	check("地図の上書きに入る", ed.map.terrain_overrides.get("grass"), {"cost": 30})
	check("全体の定義は変わらない", ed.data.terrains.grass.cost, 10)
	check("地図の定義は上書きされる", ed.map.terrain_defs.grass.move_cost, 30)
	check("上書きでは名前を変えられない", p.set_name("x") != "", true)
	check("上書きに効果を足す", [p.set_effects([{"id": "heal"}]), ed.map.terrain_overrides.grass.effects], ["", [{"id": "heal", "stacks": 1}]])
	check("地図を保存すると上書きが入る", ed.map.to_dict().get("terrain_overrides", {}).has("grass"), true)
	check("上書きを消す", [p.clear_override(), ed.map.terrain_overrides.has("grass"), ed.map.terrain_defs.grass.move_cost], ["", false, 10])
	ed.undo()
	check("上書きを消したのを元に戻す", ed.map.terrain_overrides.get("grass", {}).get("cost"), 30)
	p.select("sand")
	check("上書きの無い地形を消そうとするとだめ", p.clear_override() != "", true)
	p.set_mode(p.MODE_ALL)

	# ---- 地形を足す ----
	check("名前の形がだめ", p.add_terrain("Bad-Name") != "", true)
	check("同じ名前はだめ", p.add_terrain("grass") != "", true)
	check("足す", p.add_terrain("lava2"), "")
	check("足した地形", [ed.data.terrains.has("lava2"), ed.terrain_ids().has("lava2"), ed.data.terrains.lava2.cost, p.selected], [true, true, 10, "lava2"])
	ed.undo()
	check("足したのを元に戻す", ed.data.terrains.has("lava2"), false)

	# ---- 保存 ----
	var fd: Dictionary = p.to_file_dict()
	check("保存の形は v2", [fd["format"], fd["version"]], ["vahren-terrains", 2])
	var extra := 0
	for id in fd["terrains"]:
		if fd["terrains"][id].has("passable") or fd["terrains"][id].has("move_cost"):
			extra += 1
	check("passable / move_cost は書かない", extra, 0)
	var path := "user://terrain_panel_%d.json" % Time.get_ticks_usec()
	check("保存できる", p.save_to(path), true)
	check("保存すると印が消える", p.unsaved, false)
	var back := EffectData.terrains_v2(JSON.parse_string(FileAccess.get_file_as_string(path)))
	check("読み直すと地形の数が同じ", back.size(), ed.data.terrains.size())
	check("読み直すと変えた所が残る", [back.forest.name, back.forest.color, back.forest.cost, back.forest.tags, back.forest.effects.size()], ["深い林", "#ff0000", null, ["林", "森"], 1])
	check("読み直しても普通の地形は同じ", [back.grass.move_cost, back.grass.passable, back.water.passable], [10, true, false])
	DirAccess.remove_absolute(path)

	# ---- 画面 ----
	ed.open_data_window()
	await process_frame
	var tabs: TabContainer = ed.data_window.find_child("Tabs", true, false)
	var names: Array[String] = []
	for k in tabs.get_tab_count():
		names.append(tabs.get_tab_title(k))
	check("データの窓に「地形の種類」", names.has("地形の種類"), true)
	var box := VBoxContainer.new()
	ed._ui.add_child(box)
	var p2 = TerrainPanel.new()
	p2.editor = ed
	p2.build(box)
	p2.select("water")
	p2.set_mode(p2.MODE_MAP)
	await process_frame
	check("画面を作っても落ちない", is_instance_valid(box), true)

	print("地形の種類パネルの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
