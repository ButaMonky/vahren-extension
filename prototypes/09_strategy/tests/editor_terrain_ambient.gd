# 見本地図をエディター・試験戦闘の本来の描画経路で開き、
# 毒沼の同じ区間だけが画面上で動くことを確かめる。
extends "res://tests/editor_split_overlays.gd"

const SAMPLE := "res://data/maps/animation_samples.json"
const POND := Vector2i(8,12)
const BANK := Vector2i(11,6)
const Ambient := preload("res://scripts/terrain_ambient.gd")

# 連続する描画から、水面の周辺と比較用の雪面をそれぞれ切り出す。
func moving_patch(pond: Vector2, bank: Vector2, label: String) -> void:
	var pond_area := Rect2i(Vector2i(pond)-Vector2i(76,50),Vector2i(152,96))
	var bank_area := Rect2i(Vector2i(bank)-Vector2i(6,6),Vector2i(12,12))
	await RenderingServer.frame_post_draw
	var first := root.get_texture().get_image()
	var water := first.get_region(pond_area).get_data()
	var snow := first.get_region(bank_area).get_data()
	var changed := false
	var still := true
	for attempt in 20:
		await create_timer(.12).timeout
		await RenderingServer.frame_post_draw
		var next := root.get_texture().get_image()
		changed = changed or next.get_region(pond_area).get_data() != water
		still = still and next.get_region(bank_area).get_data() == snow
		if changed: break
	check(label+"・毒沼の画素が時間とともに変わる",changed)
	check(label+"・雪面は動かない",still)

# 同じマスのGPUに渡す開始コマを、左右それぞれの実体から取り出す。
func instance_phase(layer: Node2D, cell: Vector2i) -> float:
	var entry: Dictionary = layer._groups.get(cell/16,{})
	if entry.is_empty(): return -1
	var i: int = entry.data.get("poison_bubbles",[]).find(cell)
	if i<0 or entry.nodes.is_empty(): return -1
	return entry.nodes[0].multimesh.get_instance_custom_data(i).r

# 小さな毒沼に、泡が描かれる間と完全に静かな間が実際にあるかを画像で確かめる。
func lone_bubble(layer: Node2D) -> void:
	var cell := Vector2i(5,6)
	ed.begin_edit()
	ed.set_cell(cell,"poison",-1,-1)
	ed.end_edit()
	await settle()
	var area := Rect2i(Vector2i(pixel(cell,"top"))-Vector2i(20,27),Vector2i(40,46))
	var entry: Dictionary = layer._groups[cell/16]
	var batch: Node2D = entry.nodes[0]
	batch.hide()
	await RenderingServer.frame_post_draw
	var quiet := root.get_texture().get_image().get_region(area).get_data()
	batch.show()
	var saw_bubble := false
	var saw_rest := false
	for attempt in 35:
		await create_timer(.11).timeout
		await RenderingServer.frame_post_draw
		var frame := root.get_texture().get_image().get_region(area).get_data()
		if frame!=quiet: saw_bubble=true
		else: saw_rest=true
		if saw_bubble and saw_rest: break
	check("ひとマスの沼でも泡が現れる",saw_bubble)
	check("泡が弾けた後は地形だけが透けて見える",saw_rest)
	ed.undo()
	await settle()

func _initialize() -> void:
	await launch()
	ed._open_path(SAMPLE)
	ed.set_mode("object")
	var tool = ed.tools[ed.tool_i]
	tool.mode = tool.Mode.REMOVE
	ed._select_tool(ed.tool_i)
	ed.minimap.hide()
	root.warp_mouse(Vector2(25,25))
	var before: Dictionary = ed.map.to_dict().duplicate(true)
	var history: int = ed.history.undo_count()
	for side: String in ["single-top","single-iso","top","iso"]:
		if side.begins_with("single"):
			ed.set_view_mode(side.trim_prefix("single-"))
		else:
			ed.split_view.set_enabled(true)
			ed.split_view.activate_kind(side)
		ed.set_zoom_scale(2.0)
		await settle()
		ed.look_at_cell(Vector2(12,10))
		await settle()
		var kind := "single" if side.begins_with("single-") else side
		await moving_patch(pixel(POND,kind),pixel(BANK,kind),side)
	var top_layer = ed.split_view.pane("top")._auto_layer._ambient
	var iso_layer = ed.split_view.pane("iso")._auto_layer._ambient
	var phase := instance_phase(top_layer,POND)
	check("両画面に共通のマス・開始コマ",phase>=0 and is_equal_approx(phase,instance_phase(iso_layer,POND)))
	check("隣のマスは別のコマから始まる",not is_equal_approx(phase,instance_phase(top_layer,POND+Vector2i.RIGHT)))
	var shot := OS.get_environment("VAHREN_AMBIENT_PNG")
	if not shot.is_empty(): root.get_texture().get_image().save_png(shot)
	check("再生中に保存内容も履歴も変わらない",before==ed.map.to_dict() and history==ed.history.undo_count())
	ed.begin_edit()
	ed.set_cell(POND,"snow",-1,-1)
	ed.end_edit()
	await settle()
	check("塗り替えたマスでは両画面ですぐ止まる",instance_phase(top_layer,POND)<0 and instance_phase(iso_layer,POND)<0)
	ed.undo()
	await settle()
	check("元に戻すと同じ位置・コマで復帰する",is_equal_approx(phase,instance_phase(iso_layer,POND)))
	await lone_bubble(top_layer)
	# 通常の戦闘シーンを部隊入りで開き、一時停止でユニットを止めて水面の動きだけを測る。
	ed.hide()
	ed._ui.hide()
	ed.set_process(false)
	var bridge = root.get_node("Bridge")
	bridge.battle_request={"stage":{"map":"maps/animation_samples.json","_seed":1234,"_attack_team":0,
		"squads":[{"team":0,"leader":"soldier","x":2,"y":5,"facing":[1,0],"troops":[]},
			{"team":1,"leader":"soldier","x":26,"y":12,"facing":[-1,0],"troops":[]}]}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main.paused = true
	main.camera.make_current()
	main.camera.zoom = Vector2.ONE*2
	main.camera.position = main.view.world(11,9,4)
	main.camera.force_update_scroll()
	await settle()
	var transform: Transform2D = main.view.get_global_transform_with_canvas()
	await moving_patch(transform*main.view.world(POND.x+.5,POND.y+.5,4),transform*main.view.world(BANK.x+.5,BANK.y+.5,4),"試験戦闘")
	main.queue_free()
	bridge.battle_request={}
	await finish("毒沼の泡")
