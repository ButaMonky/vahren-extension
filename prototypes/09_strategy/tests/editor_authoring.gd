# 地形の台本・物・高さ・アニメーションを編集画面から確定し、同じ地図を戦闘でも検証する。
extends SceneTree
const Program := preload("res://scripts/terrain_program.gd")
const Playback := preload("res://scripts/gimmick_view.gd")
var ed
var passed := 0
var failed := 0


func _initialize() -> void:
	run.call_deferred()


func check(label: String, valid: bool) -> void:
	if valid:
		passed += 1
		print("OK ", label)
	else:
		failed += 1
		push_error(label)


func tool(key: Key):
	for i in ed.tools.size():
		if ed.tools[i].key == key:
			ed._select_tool(i)
			return ed.tools[i]
	return null


func stroke(a: Vector2i, b: Vector2i) -> void:
	ed._hover = a
	ed._begin_stroke()
	ed._hover = b
	ed._end_stroke()


func undo() -> void:
	ed._undo_redo(ed._undo, ed._redo, true)


func redo() -> void:
	ed._undo_redo(ed._redo, ed._undo, false)


func run() -> void:
	ed = load("res://scenes/editor.tscn").instantiate()
	ed.files.recent_path = "user://authoring_recent_%d.json" % Time.get_ticks_usec()
	root.add_child(ed)
	await process_frame
	ed._open_dict(ed.BattleMap.blank_dict(24, 24))
	var high = tool(KEY_H)
	var c := Vector2i(8, 8)
	high.pick(c)
	high._flat_spin.value = 255
	high.shape = 1
	stroke(c, c + Vector2i.ONE)
	check("数値欄から高さ255を四角に適用", ed.map.h_at(c) == 255 and ed.map.h_at(c + Vector2i.ONE) == 255)
	for test in [c, c + Vector2i.ONE, Vector2i(22, 22)]:
		var pos := Vector2(test) + Vector2(0.5, 0.5)
		var point: Vector2 = ed.view.world(pos.x, pos.y, ed.view.renderer.ground_at(pos.x, pos.y))
		check("描画した天面からマスを取得 " + str(test), ed.ground_cell_at(point) == test)
	high.pick(c)
	check("採取した高さを入力欄に反映", high._flat_spin.value == 255)
	high._flat_spin.value = 0
	stroke(c, c)
	check("高さ0を入力", ed.map.h_at(c) == 0)
	undo()
	check("高さの取消", ed.map.h_at(c) == 255)
	var obj = tool(KEY_O)
	obj.current = "tree_round"
	obj.mode = obj.Mode.LINE
	obj.spacing = 2
	stroke(Vector2i(2, 2), Vector2i(8, 8))
	check("斜めの並木と間隔", ed.map.objects.size() == 4 and ed._object_at(Vector2i(4, 4)) >= 0 and ed._object_at(Vector2i(3, 3)) < 0)
	undo()
	check("並木を一度で取り消す", ed.map.objects.is_empty())
	redo()
	stroke(Vector2i(2, 2), Vector2i(8, 8))
	check("重複配置しない", ed.map.objects.size() == 4)
	obj.mode = obj.Mode.MOVE
	stroke(Vector2i(4, 4), Vector2i(8, 8))
	check("衝突時は元の位置を保つ", ed._object_at(Vector2i(4, 4)) >= 0)
	stroke(Vector2i(4, 4), Vector2i(3, 10))
	check("物を移動", ed._object_at(Vector2i(3, 10)) >= 0 and ed._object_at(Vector2i(4, 4)) < 0)
	undo()
	check("物の移動を戻す", ed._object_at(Vector2i(4, 4)) >= 0)
	var terrain = tool(KEY_T)
	terrain.current = "magma"
	terrain._edit_script()
	var dialog = ed._ui.get_child(-1)
	var code: CodeEdit = dialog.find_children("*", "CodeEdit", true, false)[0]
	code.text = "毎 0 秒 火ダメージ 8"
	dialog.confirmed.emit()
	check("不正な間隔は保存せず欄に残す", dialog.visible and ed.map.terrain_scripts.is_empty())
	code.text = Program.FIRE_EXAMPLE
	dialog.confirmed.emit()
	check("火の台本と通行指定を地図に適用", ed.map.terrain_scripts.has("magma") and ed.map.terrain_defs.magma.passable and not ed.data.terrains.magma.passable)
	undo()
	check("台本の取消で元の通行属性", ed.map.terrain_scripts.is_empty() and not ed.map.terrain_defs.magma.passable)
	redo()
	check("実戦の計算で5秒間の試運転", terrain._try_script("magma", Program.FIRE_EXAMPLE).contains("60 → 20"))
	check("毒の試運転で上限到達", terrain._try_script("poison", Program.POISON_EXAMPLE).contains("毒 10"))
	var gimmick = tool(KEY_M)
	gimmick.seek(1.0)
	check("台本なしで時間を送る", not gimmick._preview)
	ed.new_gimmick_doc()
	var tr: Dictionary = gimmick.Schema.make("sprite", 1, ed.map)
	gimmick.tracks().append(tr)
	gimmick.select(0)
	gimmick._open_animation(tr)
	var anim = ed._ui.get_child(-1)
	anim._move_frame(1)
	anim._select_point(1)
	anim.coord_x.value = 17.25
	anim._select_point(0)
	anim._change_ease(1)
	anim.draft.appearance.bounce = 0
	anim.draft.appearance.shadow = false
	anim.draft.playback = "pingpong"
	anim.confirmed.emit()
	anim.hide()
	check("絵の順番・再生方式・経路の座標を適用", tr.frames[0] == 1 and tr.playback == "pingpong" and tr.paths[0][1][1] == 17.25)
	undo()
	check("経路と絵の設定も取消", not gimmick.tracks()[0].appearance.has("shadow") and gimmick.tracks()[0].paths[0][0].size() == 3)
	check("アニメーション変更を一度で取消", not gimmick.tracks()[0].has("frames"))
	redo()
	tr = gimmick.tracks()[0]
	gimmick._open_animation(tr)
	anim = ed._ui.get_child(-1)
	anim._move_frame(1)
	anim.hide()
	check("編集窓を取り消す", tr.frames[0] == 1)
	check("往復と一回再生、1コマ", Playback.frame_at({"frames":[4,1,7],"fps":1,"playback":"pingpong"}, 3, 8) == 1 and Playback.frame_at({"frames":[4,1],"fps":1,"playback":"once"}, 9, 8) == 1 and Playback.frame_at({"frames":[3],"playback":"pingpong"}, 4, 8) == 3)
	tr.paths.append([])
	gimmick.doc().start.t = 5
	gimmick.seek(1.0)
	var sprite = gimmick._gv._items.back().sprites[0].node
	check("プレビューは開始時の指定コマ・空の道筋を無視", sprite.visible and sprite.frame == 1 and gimmick._gv._items.back().sprites.size() == 1)
	check("影・加速を反映", not gimmick._gv._items.back().sprites[0].shadow.visible and tr.paths[0][0][3] == "in")
	gimmick._step_frame(1)
	check("1コマ送り", is_equal_approx(gimmick.time, 1.0 + 1.0 / 14.0) and sprite.frame == tr.frames[1])
	gimmick._step_frame(-1)
	check("1コマ戻し", is_equal_approx(gimmick.time, 1.0) and gimmick._gv._items.back().sprites[0].node.frame == tr.frames[0])
	gimmick.loop_span = true
	gimmick.seek(2.95)
	gimmick.playing = true
	gimmick.process(0.15)
	gimmick.playing = false
	check("選択区間をループ", is_equal_approx(gimmick.time, 1.1))
	var file := "user://authoring_%d.json" % Time.get_ticks_usec()
	ed._save(file)
	ed._save(file)
	ed._open_path(file)
	check("台本とコマを保存し再読込", ed.gimmick_docs.size() == 1 and ed.gimmick_docs[0].data.tracks[0].frames[0] == 1 and ed.map.terrain_scripts.magma == Program.FIRE_EXAMPLE)
	var from_disk = ed.DataLoader.load_json(file)
	check("戦闘側も地図内のアニメーションを読む", ed.DataLoader.load_gimmicks(from_disk.gimmicks, from_disk.gimmick_scripts)[0].tracks[0].playback == "pingpong")
	run_battle()
	await process_frame
	DirAccess.remove_absolute(file)
	DirAccess.remove_absolute(ed.files.recent_path)
	print("編集と戦闘の確認：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func run_battle() -> void:
	var data: Dictionary = ed.BattleMap.blank_dict(16, 16)
	data.terrain_palette.g = "magma"
	data.terrain_scripts = {"magma": Program.FIRE_EXAMPLE + "\n" + Program.POISON_EXAMPLE}
	data.objects = [{"id":"bridge_wood","x":5,"y":5}]
	var map = ed.BattleMap.new()
	map.setup(data, ed.data.terrains, ed.data.rules, ed.data.objects)
	var squads := []
	for unit in [["soldier",2],["griffin",3],["soldier",5],["soldier",14]]:
		squads.append({"team": int(unit[1] == 14), "leader": unit[0], "x": unit[1] + 0.5, "y": unit[1] + 0.5, "facing":[1,0], "troops":[], "hold":true})
	var sim = ed.BattleSim.new()
	sim.setup(map, {"squads":squads}, ed.data.units, ed.data.rules, 1)
	for side in 2: sim.set_auto(side, false)
	for tick in sim.rate() - 1: sim.step()
	check("周期が来る前のHPと毒", sim.hp[0] == 60 and sim.terrain_program.poison[0] == 0)
	sim.step()
	check("周期到達で火8と毒2", sim.hp[0] == 52 and sim.terrain_program.poison[0] == 2)
	check("飛行と橋の上を除外", sim.hp[1] == sim.max_hp[1] and sim.hp[2] == sim.max_hp[2] and sim.terrain_program.poison[1] == 0 and sim.terrain_program.poison[2] == 0)
	var clean: Dictionary = ed.BattleMap.blank_dict(16, 16)
	sim.switch_map(clean, [], "keep")
	for tick in sim.rate(): sim.step()
	check("地図切替で古い火は消え、蓄積した毒は残る", sim.hp[0] == 52 and sim.terrain_program.poison[0] == 2 and not sim.map.terrain_defs.magma.passable)
	var lethal: Dictionary = data.duplicate(true)
	lethal.terrain_scripts = {"magma": "通行 可\n毎 1 秒 火ダメージ 100"}
	sim.switch_map(lethal, [], "keep")
	for tick in sim.rate(): sim.step()
	check("火でHPが尽きると戦闘本体で死亡・勝敗を決定", sim.alive[0] == 0 and sim.winner == 0)
