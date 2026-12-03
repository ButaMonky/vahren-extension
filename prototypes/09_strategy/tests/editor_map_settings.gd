# 「地図の設定と検査」（TASK-013）の合格の試験。Claude が書いたもの。Codex は変えないこと。
# 実行（画面あり）：<console.exe> --path prototypes/09_strategy --script res://tests/editor_map_settings.gd
# 全部通れば最後に「地図の設定と検査の試験：成功 N、失敗 0」と出て、終了コード 0。
extends SceneTree

const OldWater := preload("res://tests/support/legacy_water.gd")

const MapCheck := preload("res://scripts/map_check.gd")
const MapPanel := preload("res://scripts/editor/panel_map.gd")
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


func kinds(list: Array) -> Array:
	var out: Array = []
	for r in list:
		out.append(String(r["kind"]))
	out.sort()
	return out


func _initialize() -> void:
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	for k in 3:
		await process_frame
	ed.replace_map(ed.BattleMap.blank_dict(20, 12), false)
	OldWater.block_on_map(ed.map)
	var m = ed.map

	# ---- つながり ----
	var reg := MapCheck.regions(m)
	check("平らな地図は 1 つにつながる", [reg[0], reg[reg.size() - 1]], [0, 0])
	for y in 12:
		ed.set_cell(Vector2i(10, y), "water", 4, -1)
	reg = MapCheck.regions(m)
	check("水で 2 つに分かれる", [reg[0], reg[m.idx(Vector2i(10, 0))], reg[m.idx(Vector2i(19, 0))]], [0, -1, 1])
	check("配置区域が無い", kinds(MapCheck.run(m)), ["no_deploy"])

	# ---- 配置区域 ----
	m.deploy = [
		{"name": "攻め", "role": "attack", "dir": "west", "team": -1, "rect": Rect2i(0, 0, 3, 12)},
		{"name": "守り", "role": "defend", "team": -1, "rect": Rect2i(17, 0, 3, 12)},
	]
	check("攻めと守りが歩いてつながらない", kinds(MapCheck.run(m)), ["sides_apart"])
	for y in 12:
		ed.set_cell(Vector2i(10, y), "grass", 4, -1)
	check("つながれば問題なし", MapCheck.run(m), [])
	# 高台（段差 36 は登れない）
	for y in range(4, 7):
		for x in range(6, 9):
			ed.set_cell(Vector2i(x, y), "", 40, -1)
	var r1 := MapCheck.run(m)
	check("登れない高台", kinds(r1), ["island"])
	check("高台の知らせ", [r1[0]["level"], (r1[0]["cells"] as Array).size(), String(r1[0]["message"]).contains("9 マス")], ["warn", 9, true])
	# 小さすぎる高台は知らせない
	for y in range(4, 7):
		for x in range(6, 9):
			ed.set_cell(Vector2i(x, y), "", 4, -1)
	ed.set_cell(Vector2i(6, 4), "", 40, -1)
	check("1 マスの柱は知らせない", MapCheck.run(m), [])
	check("小さい場所の決まり", MapCheck.MIN_ISLAND, 4)
	# 配置区域が全部水
	for y in 12:
		for x in 3:
			ed.set_cell(Vector2i(x, y), "water", 4, -1)
	var r2 := MapCheck.run(m)
	check("歩けない配置区域", kinds(r2).has("deploy_blocked"), true)
	check("歩けない配置区域はエラー", r2.filter(func(r): return r["kind"] == "deploy_blocked")[0]["level"], "error")
	for y in 12:
		for x in 3:
			ed.set_cell(Vector2i(x, y), "grass", 4, -1)
	check("今の城の地図も調べられる", MapCheck.run(load_map("res://data/maps/castle.json")).size() >= 0, true)

	# ---- 設定 ----
	var p = MapPanel.new()
	p.editor = ed
	check("タブの名前", p.title, "この地図")
	check("天気の一覧", p.weathers().has("rain"), true)
	check("名前", [p.set_setting("name", " 試験の野 "), m.name], ["", "試験の野"])
	check("名前が空はだめ", p.set_setting("name", "  ") != "", true)
	check("世界", [p.set_setting("world", "共通"), m.world], ["", "共通"])
	check("無い世界はだめ", p.set_setting("world", "存在しない世界") != "", true)
	check("天気", [p.set_setting("weather", "rain"), m.weather], ["", "rain"])
	check("無い天気はだめ", p.set_setting("weather", "meteor") != "", true)
	check("曲の合図", [p.set_setting("bgm", "battle_boss"), m.bgm], ["", "battle_boss"])
	check("曲の合図の形がだめ", p.set_setting("bgm", "Boss Theme") != "", true)
	check("知らない項目はだめ", p.set_setting("size", "1") != "", true)
	check("記録の名前", ed.history.undo_label(), "地図の設定（bgm）")
	ed.undo()
	check("元に戻す", m.bgm, "")
	ed.redo()
	check("やり直す", m.bgm, "battle_boss")
	var d: Dictionary = m.to_dict()
	check("保存に入る", [d.get("world"), d.get("weather"), d.get("bgm")], ["共通", "rain", "battle_boss"])
	var text: String = ed.BattleMap.dict_to_text(d)
	check("文字の順（名前の次）", text.find('"world"') > text.find('"name"') and text.find('"world"') < text.find('"size"'), true)
	ed.replace_map(JSON.parse_string(text), false)
	check("読み直しても同じ", [ed.map.world, ed.map.weather, ed.map.bgm, ed.map.name], ["共通", "rain", "battle_boss", "試験の野"])
	p.set_setting("weather", "")
	check("空なら保存に書かない", ed.map.to_dict().has("weather"), false)
	check("今の地図は変わらない（書いていない）", load_map("res://data/maps/valley.json").to_dict().has("world"), false)

	# ---- 天気の台本 ----
	check("天気の台本の一覧", DataLoader.weather_gimmicks("rain"), ["gimmicks/weather_rain.json"])
	check("無い天気は空", DataLoader.weather_gimmicks("none"), [])
	var tmp := "maps/_test_weather_%d.json" % Time.get_ticks_usec()
	var md: Dictionary = ed.BattleMap.blank_dict(16, 12)
	md["weather"] = "rain"
	var f := FileAccess.open("res://data/" + tmp, FileAccess.WRITE)
	f.store_string(JSON.stringify(md))
	f.close()
	var base_stage := {"map": tmp, "sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}}, "squads": []}
	var g1: Array = DataLoader.load_all(base_stage)["gimmicks"]
	var st2 := base_stage.duplicate(true)
	st2["weather"] = "clear"
	var g2: Array = DataLoader.load_all(st2)["gimmicks"]
	DirAccess.remove_absolute(ProjectSettings.globalize_path("res://data/" + tmp))
	check("地図の天気の台本が入る", g1.size(), 1)
	check("戦闘の設定に天気があれば地図の天気は使わない", g2.size(), 0)

	# ---- 検査と保存 ----
	var res: Array = p.run_check()
	check("検査の結果を覚える", p.results.size(), res.size())
	var path := "user://map_settings_%d.json" % Time.get_ticks_usec()
	ed.map.deploy = []
	ed._save(path)
	check("保存したときに注意を知らせる", String(ed._notice).contains("注意が"), true)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	# ---- 画面 ----
	ed.open_data_window()
	await process_frame
	var tabs: TabContainer = ed.data_window.find_child("Tabs", true, false)
	check("データの窓の最初のタブ", tabs.get_tab_title(0), "この地図")
	var box := VBoxContainer.new()
	ed._ui.add_child(box)
	var p2 = MapPanel.new()
	p2.editor = ed
	p2.build(box)
	p2.run_check()
	await process_frame
	check("画面を作っても落ちない", is_instance_valid(box), true)
	print("地図の設定と検査の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


func load_map(path: String):
	var EffectData := preload("res://scripts/effect_data.gd")
	var m = preload("res://scripts/battle_map.gd").new()
	m.setup(DataLoader.load_json(path), EffectData.terrains_v2(DataLoader.load_json("res://data/terrains.json")), DataLoader.load_json("res://data/rules.json"), preload("res://scripts/library.gd").load_objects())
	return m
