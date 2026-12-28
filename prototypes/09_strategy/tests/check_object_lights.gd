# 物の明かり（定義の light）：暗い戦場で物のまわりが明るくなり、壊れると消え、昼は何も描かないことを確かめる（画面あり）。
extends SceneTree

const BattleMap := preload("res://scripts/battle_map.gd")
const Lights := preload("res://scripts/object_lights.gd")

var passed := 0
var failed := 0


func _check(ok: bool, label: String) -> bool:
	if ok: passed += 1
	else:
		failed += 1
		print("NG ", label)
	return ok


func _initialize() -> void:
	_pure()
	await _battle()
	print("物の明かりの試験：成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _pure() -> void:
	_check(Lights.light_of({}).is_empty(), "light の無い物は明かりなし")
	var l := Lights.light_of({"light": {"radius": 99, "strength": 3, "color": "#ff0000"}})
	_check(is_equal_approx(l.radius, 32.0) and is_equal_approx(l.strength, 1.0) and l.color == Color("#ff0000") and is_equal_approx(l.height, 16.0),
		"欄は範囲に収め、無い欄は既定")
	_check(Lights.intensity(l, 0.0) == 0.0 and is_equal_approx(Lights.intensity(l, 0.6), 1.0) and Lights.intensity(l, 0.3) < Lights.intensity(l, 0.6),
		"昼は0、暗いほど強い")
	var f := Lights.light_of({"light": {"flicker": 0.5}})
	_check(Lights.intensity(f, 1.0, 1.0) < Lights.intensity(f, 1.0, 0.0), "ゆらぎで弱まる")


func _brightness(img: Image, at: Vector2) -> float:
	var sum := 0.0
	for y in range(int(at.y) - 6, int(at.y) + 7):
		for x in range(int(at.x) - 6, int(at.x) + 7):
			var c := img.get_pixel(clampi(x, 0, img.get_width() - 1), clampi(y, 0, img.get_height() - 1))
			sum += c.r + c.g + c.b
	return sum


func _battle() -> void:
	var m := BattleMap.blank_dict(30, 30)
	m["objects"] = [{"id": "torch", "x": 12, "y": 12}, {"id": "tent_blue", "x": 16, "y": 12}]
	m["gimmicks"] = ["night"]
	m["gimmick_scripts"] = {"night": {"name": "夜", "start": {"type": "time", "t": 0}, "tracks": [{"type": "screen", "darken": [[0.0, 0.8], [999.0, 0.8]]}]}}
	var path := "res://data/maps/_test_object_lights.json"
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(JSON.stringify(m))
	f.close()
	var squads := [{"team": 0, "leader": "soldier", "troops": [], "x": 2, "y": 2, "facing": [1, 0], "hold": true},
		{"team": 1, "leader": "soldier", "troops": [], "x": 28, "y": 28, "facing": [-1, 0], "hold": true}]
	root.get_node("Bridge").battle_request = {"stage": {"_seed": 1, "id": "t", "name": "t", "map": "maps/_test_object_lights.json", "squads": squads}}
	var main = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	main.paused = true
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var view = main.view
	var tent: Dictionary = main.sim.map.objects[1]
	tent.def = tent.def.duplicate()
	tent.def["light"] = {"radius": 2, "color": "#80c0ff", "strength": 1.0, "height": 12}
	view.rebuild_batch()
	_check(view.object_lights != null and view.object_lights._rows.size() == 2, "明かりのある物（松明と、明かりを足した天幕）を数える")
	main.camera.position = view.world(14, 12, view.renderer.ground_at(14, 12))
	main.camera.zoom = Vector2(2, 2)
	var xf: Transform2D = root.get_final_transform() * root.get_canvas_transform()
	var torch_at: Vector2 = xf * (view.world(12.5, 12.5, view.renderer.ground_at(12.5, 12.5)) - Vector2(0, 32))
	for k in 6:
		view.advance(0.0)
		await process_frame
	_check(view.darkness > 0.7 and view.object_lights.visible, "夜のマップギミックで暗くなり、明かりが点く（暗さ %.2f）" % view.darkness)
	var night := root.get_viewport().get_texture().get_image()
	view.object_lights._layer.visible = false
	await process_frame
	await RenderingServer.frame_post_draw
	var unlit := root.get_viewport().get_texture().get_image()
	view.object_lights._layer.visible = true
	_check(_brightness(night, torch_at) > _brightness(unlit, torch_at) * 1.15, "松明のまわりが明るくなる（%.0f → %.0f）" % [_brightness(unlit, torch_at), _brightness(night, torch_at)])
	view.object_lights.update_lights(0.0, 0.0)
	_check(not view.object_lights.visible, "昼（暗さ0）は明かりを描かない")
	view.object_lights.update_lights(0.8, 0.0)
	var rows: Array = view.object_lights._rows
	_check((rows[1][1] as Sprite2D).visible, "天幕の明かりが点く")
	tent.state = "broken"
	view.object_lights.update_lights(0.8, 0.0)
	_check(not (rows[1][1] as Sprite2D).visible and (rows[0][1] as Sprite2D).visible, "壊れた天幕の明かりは消え、松明は点いたまま")
	# 「止めている物では消す」明かり：置いた物の stopped で消える
	var torch: Dictionary = rows[0][0]
	var torch_def: Dictionary = (torch.def as Dictionary).duplicate(true)
	torch_def.light = (torch_def.get("light", {}) as Dictionary).duplicate()
	torch_def.light["off_when_stopped"] = true
	torch.def = torch_def
	torch["stopped"] = true
	view.object_lights.update_lights(0.8, 0.0)
	_check(not (rows[0][1] as Sprite2D).visible, "止めている松明の明かりは消える")
	torch.erase("stopped")
	view.object_lights.update_lights(0.8, 0.0)
	_check((rows[0][1] as Sprite2D).visible, "止めるのをやめると点く")
	# 見た目の場面の光の絵（加算のレイヤー）：昼でも「いつも」なら描き、「暗いときだけ」なら昼は消す。壊れると消える
	var glow_img := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	glow_img.fill(Color(1, 0.9, 0.6, 1))
	torch.def["_glow_img"] = glow_img
	torch.def["look"] = {"scene": "x_look.json", "glow": "x_glow.png", "glow_when": "always"}
	view.object_lights.rebuild()
	view.object_lights.update_lights(0.0, 0.0)
	var glows: Array = view.object_lights._glows
	_check(glows.size() == 1 and view.object_lights.visible and (glows[0][1] as Sprite2D).visible, "光の絵は昼でも描く（いつも）")
	torch.def.look["glow_when"] = "dark"
	view.object_lights.update_lights(0.0, 0.0)
	_check(not (glows[0][1] as Sprite2D).visible, "「暗いときだけ」なら昼は消す")
	view.object_lights.update_lights(0.8, 0.0)
	_check((glows[0][1] as Sprite2D).visible, "暗いと光る")
	torch.state = "broken"
	view.object_lights.update_lights(0.8, 0.0)
	_check(not (glows[0][1] as Sprite2D).visible, "壊れると光の絵も消える")
	torch.erase("state")
	# 動きのある場面の光：look.fps で光の絵のコマを替える
	var f2 := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	f2.fill(Color(0.2, 0.4, 1, 1))
	torch.def["_glow_frames"] = [glow_img, f2]
	torch.def.look["glow_when"] = "always"
	torch.def.look["fps"] = 2.0
	view.object_lights.rebuild()
	glows = view.object_lights._glows
	view.object_lights.update_lights(0.0, 0.1)
	var first: Texture2D = (glows[0][1] as Sprite2D).texture
	view.object_lights.update_lights(0.0, 0.6)
	_check((glows[0][1] as Sprite2D).texture != first, "光の絵のコマが時間で替わる")
	# 状態ごとの場面の光：壊れた姿にも光の絵があれば、壊れてもその光を描く
	var bimg := Image.create_empty(6, 6, false, Image.FORMAT_RGBA8)
	bimg.fill(Color(1, 0.3, 0.1, 1))
	torch.def["look_variants"] = {"state:broken": {"scene": "b_look.json", "glow": "b_glow.png", "glow_when": "always"}}
	torch.def["_glow_variants"] = {"state:broken": bimg}
	view.object_lights.rebuild()
	glows = view.object_lights._glows
	torch.state = "broken"
	view.object_lights.update_lights(0.0, 0.0)
	var gs: Sprite2D = glows[0][1]
	_check(gs.visible and gs.texture.get_size() == Vector2(6, 6), "壊れた姿の場面の光の絵に替わる")
	torch.erase("state")
	view.object_lights.update_lights(0.0, 0.0)
	_check(gs.visible and gs.texture.get_size() == Vector2(8, 8), "直るとふだんの光の絵に戻る")
	main.queue_free()
	await process_frame
