# 削りきった瓦礫の絵（#3117 の続き、定義の broken の cleared_image・cleared_foot）：本物の戦闘の画面で確かめる。
# 置いた物（街灯）を壊れた姿にし、壊れた絵を赤紫の四角、削りきった絵を水色の四角にして、画面の画素を数える。
# ・壊れた瓦礫は赤紫が見える。
# ・削りきる（rubble_cleared）と、cleared_image が無ければ描かない（赤紫が消える）。
# ・cleared_image があれば水色の絵に変わる（赤紫は出ない）。
# ・削りきっていない物は、描く姿の名前（view_state）・鍵（ob_key）が今までと同じ。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
const ObjectStates := preload("res://scripts/object_states.gd")

const MAGENTA := Color(1, 0, 1)
const CYAN := Color(0, 1, 1)

var passed := 0
var failed := 0


func _initialize() -> void:
	var raw := BattleMap.blank_dict(16, 12)
	raw.objects = [{"id": "street_lamp", "x": 7, "y": 6}]
	var path := "res://data/maps/_test_rubble_cleared.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(raw))
	f.close()
	var squads := [
		{"team": 0, "leader": "soldier", "x": 1, "y": 10, "facing": [1, 0], "troops": [], "hold": true},
		{"team": 1, "leader": "soldier", "x": 14, "y": 10, "facing": [-1, 0], "troops": [], "hold": true},
	]
	root.get_node("Bridge").battle_request = {"stage": {"_seed": 1, "id": "t", "name": "t", "map": "maps/_test_rubble_cleared.json", "squads": squads}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	var view = main.view
	var ob: Dictionary = view.sim.map.objects[0]
	var def: Dictionary = ob.def.duplicate(true)
	def["states"] = {"broken": {"_img": _square(MAGENTA), "foot": [12, 22]}}
	ob.def = def
	ob.state = "broken"
	main.camera.position = view.world(7.5, 6.5, view.renderer.ground_at(7.5, 6.5))
	var key_broken: String = view.ob_key(ob)
	_check(ObjectStates.view_state(ob) == "broken" and not ObjectStates.rubble_gone(ob), "削りきっていない瓦礫は今までどおり壊れた姿（%s）" % ObjectStates.view_state(ob))
	view.on_object_state(ob, "broken")
	await _settle(view)
	var shown := _count(MAGENTA)
	_check(shown > 20, "壊れた瓦礫の絵が見える（赤紫 %d）" % shown)
	# 削りきった：絵が無ければ描かない
	ob["rubble_cleared"] = true
	_check(view.ob_key(ob) == key_broken and ObjectStates.rubble_gone(ob), "削りきった絵が無ければ、鍵は壊れた姿のままで描かない印")
	view.on_object_state(ob, "cleared")
	await _settle(view)
	var gone := _count(MAGENTA)
	_check(gone <= 2, "削りきった瓦礫は描かない（赤紫 %d → %d）" % [shown, gone])
	# 削りきった絵があればその絵（足元は cleared_foot）
	def["broken"] = {"passable": true, "height": 0, "_cleared_img": _square(CYAN), "cleared_foot": [12, 22]}
	_check(ObjectStates.view_state(ob) == "cleared" and not ObjectStates.rubble_gone(ob) and view.ob_key(ob) != key_broken,
		"削りきった絵があれば描く姿は cleared")
	view.on_object_state(ob, "cleared")
	await _settle(view)
	var cyan := _count(CYAN)
	var magenta := _count(MAGENTA)
	_check(cyan > 20 and magenta <= 2, "削りきった瓦礫の絵に変わる（水色 %d・赤紫 %d）" % [cyan, magenta])
	main.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	print("削りきった瓦礫の絵 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 24×24 の一色の四角
static func _square(c: Color) -> Image:
	var img := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(c)
	return img


func _settle(view) -> void:
	for k in 4:
		view.advance(0.0)
		await process_frame


# 画面の中で色 c に近い画素の数（2画素おき）
func _count(c: Color) -> int:
	var img := root.get_viewport().get_texture().get_image()
	var n := 0
	for y in range(0, img.get_height(), 2):
		for x in range(0, img.get_width(), 2):
			var p := img.get_pixel(x, y)
			if absf(p.r - c.r) < 0.15 and absf(p.g - c.g) < 0.15 and absf(p.b - c.b) < 0.15: n += 1
	return n


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
		print("ok ", label)
	else:
		failed += 1
		print("NG ", label)
	return ok
