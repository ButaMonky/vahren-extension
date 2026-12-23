# カメラ制御の帯に付けたスクリプト制御（#2673 段階6g）。obj.getoption("camera_param") で本当のカメラの値を読み、
# obj.setoption で書き戻すとカメラが動く。行列・実際の画素・追加の一覧・保存と読込を確かめる。
extends SceneTree

# 編集画面を最初に読む（ほかを先に読むと、終了時に資源が残った知らせが出る）。
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Lens := preload("res://scripts/strategy/cutscene_camera_control.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Files := preload("res://scripts/strategy/cutscene_scene_file.gd")
const EffectMenu := preload("res://scripts/strategy/cutscene_effect_menu.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")

const TITLE := "スクリプト制御"
const RED := Color(0.8, 0.2, 0.2)
# 値を読んで書く形の文。
const HEAD := "local cam = obj.getoption('camera_param')\n"
const TAIL := "\nobj.setoption('camera_param', cam)"

var passed := 0
var failed := 0
var folder := ""
var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	folder = "user://script-camera-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(80, 80, false, Image.FORMAT_RGBA8)
	image.fill(RED)
	image.save_png(folder.path_join("red.png"))
	_unwritten()
	_values()
	_order_and_errors()
	_nothing_drawn()
	_audio()
	for script: Script in [Canvas, PreviewCanvas]:
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _pixels("再生" if script == Canvas else "下見")
		canvas.queue_free()
		await process_frame
	await _panel()
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _script(source: String, saved: Variant = null) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, TITLE)
	item.filter_options["スクリプト"] = source
	if saved != null:
		item["script_values"] = saved
	return item


func _shake() -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, "手ぶれ")
	item.properties.effect_96_01 = 50.0
	item.properties.effect_96_02 = 10.0
	return item


func _shot(effects: Array, extra := {}) -> Dictionary:
	var camera := {"id": "camera", "kind": "camera_control", "layer": 1, "start": 0.0, "end": 2.0, "properties": {}}
	if not effects.is_empty():
		camera["attached_effects"] = effects
	var picture := {"id": "red", "kind": "portrait", "layer": 2, "start": 0.0, "end": 2.0,
		"source": folder.path_join("red.png"), "properties": {"x": 1260.0, "y": 540.0, "scale": 1.0}}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [camera, picture]}
	shot.merge(extra)
	return shot


func _state(effects: Array, extra := {}, at := 0.5) -> Dictionary:
	return Cuts._active_cameras(_shot(effects, extra), at, 2.0, {})[0].state


func _same(a: Dictionary, b: Dictionary) -> bool:
	for key: String in ["eye", "target", "forward", "right", "down", "focal"]:
		if a[key] != b[key]:
			return false
	return true


func _near3(a: Vector3, b: Vector3) -> bool:
	return a.distance_to(b) < 0.001


func _unwritten() -> void:
	var plain := _state([])
	for pair: Array in [["空の文", ""], ["何もしない", "local a = 1"], ["読むだけ", HEAD + "cam.x = 500 cam.rz = 90"],
			["そのまま書き戻す", HEAD + TAIL], ["obj の値だけ", "obj.ox = 100 obj.rz = 90 obj.zoom = 3"]]:
		_check(_same(_state([_script(pair[1])]), plain), "%s：カメラは変わらない" % pair[0])
	var moved := {"x": 30.0, "y": -40.0, "z": -700.0, "target_x": 12.5, "tilt": 33.3, "fov": 47.0}
	var shot := _shot([])
	shot.tracks[0].properties = moved
	var base: Dictionary = Cuts._active_cameras(shot, 0.5, 2.0, {})[0].state
	shot.tracks[0]["attached_effects"] = [_script(HEAD + TAIL)]
	_check(_same(Cuts._active_cameras(shot, 0.5, 2.0, {})[0].state, base), "動かしたカメラでも、そのまま書き戻せば同じ")
	# 読める値は本当のカメラの値。上の向きは 0,1,0。
	var read := _state([_script(HEAD + "cam.tx = cam.x + cam.y * 10 + cam.z * 100\ncam.ty = cam.ux * 100 + cam.uy * 10 + cam.uz\n"
		+ "cam.tz = cam.rz + cam.d * 10 + cam.rx + cam.ry" + TAIL)])
	_check(_near3(read.target, Vector3(-102400, 10, 10240)), "読める値 %s" % read.target)
	# 普通の物のスクリプトは今までどおり固定の値。
	var got := ScriptControl.run(HEAD + "obj.ox = cam.z + cam.d / 1000", ScriptControl.values_of({}, 0.0, 1.0, 1, {}))
	_check(float(got.get("ox", 0.0)) == -999.0, "普通の物の camera_param は固定の値 %s" % [got.get("ox")])


func _values() -> void:
	var plain := _state([])
	var moved := _state([_script(HEAD + "cam.tx = cam.tx + 200" + TAIL)])
	_check(_near3(moved.target, Vector3(200, 0, 0)) and moved.eye == plain.eye, "tx で目標点が動く %s" % moved.target)
	_check(_near3(_state([_script(HEAD + "cam.x, cam.y, cam.z = 1, 2, -3" + TAIL)]).eye, Vector3(1, 2, -3)), "x・y・z はカメラの座標")
	var turned := _state([_script(HEAD + "cam.rz = cam.rz + 90" + TAIL)])
	var seen := Lens.project(turned, Vector3(300, 0, 0))
	_check(seen.point.distance_to(Vector2(960, 240)) < 0.01, "rz 90 で右の点が真上 %s" % seen.point)
	var flipped := _state([_script(HEAD + "cam.uy = -1" + TAIL)])
	_check(Lens.project(flipped, Vector3(300, 0, 0)).point.distance_to(Vector2(660, 540)) < 0.01, "上の向きを逆にすると逆さ")
	var lens := _state([_script(HEAD + "cam.d = 2048" + TAIL)])
	_check(lens.focal == 2048.0 and Lens.project(lens, Vector3(300, 0, 0)).point.x == 1560.0, "d は焦点距離")
	var scene := {"scene_settings": {"rate": 30.0, "width": 1280.0, "height": 720.0}}
	var told := _state([_script(HEAD + "cam.tx, cam.ty, cam.tz = obj.framerate, obj.screen_w, obj.screen_h" + TAIL)], scene)
	_check(_near3(told.target, Vector3(30, 1280, 720)), "文の中の framerate・画面の大きさは場面の設定 %s" % told.target)
	var bare := _state([_script(HEAD + "cam.tx, cam.ty, cam.tz = obj.framerate, obj.screen_w, obj.frame" + TAIL)])
	_check(_near3(bare.target, Vector3(60, 1920, 30)), "場面の設定が無ければ 60 と 1920 %s" % bare.target)
	var timed := _state([_script(HEAD + "cam.tx, cam.ty, cam.tz = obj.time, obj.totaltime, obj.w + obj.h" + TAIL)])
	_check(_near3(timed.target, Vector3(0.5, 2, 0)), "time・totaltime はカメラの帯、w・h は 0 %s" % timed.target)
	var slider := "--track@push:寄り,-500,500,0\n" + HEAD + "cam.z = cam.z + push" + TAIL
	_check(_state([_script(slider, {"push": 100.0})]).eye.z == -924.0, "頭書きの保存した値が効く")
	var both := _state([_script(HEAD + "cam.x = cam.x + 10" + TAIL), _script(HEAD + "cam.x = cam.x * 3" + TAIL)])
	_check(both.eye.x == 30.0, "二つは上から順 %s" % both.eye.x)
	var copy := _state([_script(HEAD + "cam.x = 5" + TAIL + "\ncam.x = 99\nlocal now = obj.getoption('camera_param')\n"
		+ "now.tx = now.x\nobj.setoption('camera_param', now)")])
	_check(copy.eye.x == 5.0 and copy.target.x == 5.0, "書き戻した後に読むと書いた値 %s %s" % [copy.eye, copy.target])


func _order_and_errors() -> void:
	var plain := _state([])
	var shaken := _state([_shake()])
	_check(not _same(shaken, plain), "手ぶれは効く")
	var fixed := HEAD + "cam.tx, cam.ty, cam.tz, cam.rz = 0, 0, 0, 0" + TAIL
	_check(_same(_state([_shake(), _script(fixed)]), plain), "手ぶれの後で固定すると揺れない")
	var after := _state([_script(HEAD + "cam.tx = 100" + TAIL), _shake()])
	_check(_near3(after.target, shaken.target + Vector3(100, 0, 0)), "先に文、後から手ぶれ %s" % after.target)
	var added := _state([_shake(), _script(HEAD + "cam.tx = cam.tx + 100" + TAIL)])
	_check(_near3(added.target, shaken.target + Vector3(100, 0, 0)), "文は手ぶれ後の値を読む %s" % added.target)
	var off := _script(HEAD + "cam.tx = 100" + TAIL)
	off.enabled = false
	_check(_same(_state([off]), plain), "切った文は効かない")
	for source: String in ["error('x')", "これは文ではない(", HEAD + "cam.tx = 100" + TAIL + "\nerror('後で失敗')",
			HEAD + "cam.tx = 100" + TAIL + "\nwhile true do end"]:
		_check(_same(_state([_script(source)]), plain), "誤りの文はカメラを変えない：" + source.right(20))
	_check(ScriptControl._camera_problems.keys().any(func(k: String) -> bool: return k.begins_with("カメラ制御のスクリプト")), "誤りはログに出す")
	var odd := _state([_script(HEAD + "cam.x = 1/0 cam.y = 0/0 cam.z = 'a' cam.tx = 7 cam.ty = -1/0 cam.tz = {} "
		+ "cam.d = 1/0 cam.rz = 0/0 cam.uy = nil" + TAIL)])
	_check(odd.eye == plain.eye and odd.target == Vector3(7, 0, 0) and odd.focal == plain.focal
		and odd.right.is_equal_approx(_state([_script(HEAD + "cam.tx = 7" + TAIL)]).right), "数でない・無限の項目だけ無視 %s %s" % [odd.eye, odd.target])
	var huge := _state([_script(HEAD + "cam.x = 1e300 cam.d = -5 cam.ux, cam.uy, cam.uz = 0, 0, 0" + TAIL)])
	_check(huge.eye.is_finite() and huge.focal == plain.focal and huge.right.is_finite(), "大きすぎる数・0 以下の d・長さ 0 の上")
	var fixed_view := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(fixed_view, "目標サイズ固定視野角")
	var tiny := _state([_script(HEAD + "cam.d = 1e-300" + TAIL), fixed_view])
	_check(tiny.focal >= 1.0 and tiny.eye.is_finite() and tiny.right.is_finite() and tiny.target.is_finite(),
		"ほぼ 0 の d の後に固定視野角でも有限 %s %s" % [tiny.focal, tiny.eye])
	_check(_same(_state([_script("obj.setoption('camera_param', 3)")]), plain), "表でない書き戻しは無視")
	ScriptControl._camera_problems.clear()
	_state([_script(HEAD + "cam.rx = 10" + TAIL)])
	_state([_script(HEAD + "cam.ry = 10" + TAIL)])
	_check(ScriptControl._camera_problems.size() == 1, "rx・ry のログは1回 %s" % [ScriptControl._camera_problems.keys()])


func _nothing_drawn() -> void:
	var source := "local ok = obj.load('figure', '円') local c = obj.copybuffer('tmp', 'obj') obj.draw() obj.effect('ぼかし') " \
		+ "obj.drawpoly(0,0,0, 1,0,0, 1,1,0, 0,1,0) obj.putpixel(0,0,1) obj.clearbuffer('obj') " \
		+ "local s = obj.pixelshader('a') local r = obj.getpixel(0,0)\n" + HEAD \
		+ "cam.tx = (ok and 1 or 0) + (c and 2 or 0) + (s and 4 or 0) + r + obj.w + obj.h + 100" + TAIL
	_check(_state([_script(source)]).target.x == 100.0, "描く・読み込む・画素・shader は何もしない")
	var frame := Cuts.sample(_shot([_script(source)]), 0.5, false)
	_check(frame.portraits.size() == 1, "帯は描かれる物を足さない")


func _audio() -> void:
	var file := FileAccess.open(folder.path_join("tone.wav"), FileAccess.WRITE)
	var count := 48000
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + count * 2)
	file.store_buffer("WAVEfmt ".to_ascii_buffer())
	for pair: Array in [[32, 16], [16, 1], [16, 1], [32, 48000], [32, 96000], [16, 2], [16, 16]]:
		if pair[0] == 32:
			file.store_32(pair[1])
		else:
			file.store_16(pair[1])
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(count * 2)
	for i in count:
		file.store_16(5000)
	file.close()
	var shot := _shot([_script("local n, rate, b = obj.getaudio(nil, 'audiobuffer', 'pcm', 4)\n" + HEAD + "cam.tx = b[1]" + TAIL)])
	shot.tracks.append({"id": "tone", "kind": "audio", "layer": 3, "start": 0.0, "end": 2.0,
		"source": folder.path_join("tone.wav"), "properties": {}})
	# getaudio は作品のフォルダの中の音だけを読む。
	var before := Assets.root
	Assets.root = ProjectSettings.globalize_path(folder)
	shot.tracks[2].source = Assets.root.path_join("tone.wav")
	shot.tracks[2].properties = {"volume": 1.0, "pan": 0.0}
	var state: Dictionary = Cuts._active_cameras(shot, 0.5, 2.0, {})[0].state
	Assets.root = before
	_check(state.target.x > 1000.0, "audiobuffer で曲に合わせて動かせる %s" % state.target.x)


func _read(points: Array) -> Array:
	for i in 8:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := []
	for point: Vector2 in points:
		result.append(image.get_pixelv(Vector2i((transform * point).round())))
	return result


func _red_at(label: String, shot: Dictionary, there: Vector2, empty: Array) -> void:
	_check(Cuts.validate(shot).is_empty(), "作品の検証 " + Cuts.validate(shot))
	canvas.present(shot)
	canvas.seek(0.5)
	var got: Array = await _read([there] + empty)
	_check(absf(got[0].r - RED.r) < 0.03 and absf(got[0].g - RED.g) < 0.03, "%s：%s が赤 %s" % [label, there, got[0]])
	for i in empty.size():
		_check(absf(got[i + 1].r - RED.r) > 0.1, "%s：%s は赤でない %s" % [label, empty[i], got[i + 1]])


func _pixels(label: String) -> void:
	var right := Vector2(1260, 540)
	var top := Vector2(960, 240)
	var left := Vector2(660, 540)
	var bottom := Vector2(960, 840)
	await _red_at(label + " 文なし", _shot([]), right, [top, left, bottom])
	await _red_at(label + " rz 90（反時計回り）", _shot([_script(HEAD + "cam.rz = cam.rz + 90" + TAIL)]), top, [right, left, bottom])
	await _red_at(label + " tx・x を 300", _shot([_script(HEAD + "cam.x, cam.tx = 300, 300" + TAIL)]), Vector2(960, 540),
		[right, top, left])
	await _red_at(label + " d を2倍", _shot([_script(HEAD + "cam.d = cam.d * 2" + TAIL)]), Vector2(1560, 540), [right, top])
	await _red_at(label + " 誤りの文", _shot([_script("error('x')")]), right, [top, left, bottom])


func _panel() -> void:
	var host := Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 4:
		await process_frame
	host.edit_shot(_shot([]))
	host.select_track(0)
	host.seek(0.5)
	for i in 4:
		await process_frame
	var menu := EffectMenu.build(host, host._current())
	root.add_child(menu)
	var found: Array = []
	_find(menu, TITLE, found)
	if not _check(found.size() == 1 and not found[0][0].is_item_disabled(found[0][1]), "カメラ制御の帯の一覧にある"):
		menu.free()
		host.free()
		return
	found[0][0].index_pressed.emit(found[0][1])
	for i in 4:
		await process_frame
	menu.free()
	var items: Array = host.shot.tracks[0].get("attached_effects", [])
	_check(items.size() == 1 and items[0].filter_name == TITLE, "帯に追加される %s" % [items])
	var input := host._fields.find_child("*スクリプト*", true, false)
	_check(input != null, "右の欄に文の入力欄")
	items[0].filter_options["スクリプト"] = "--track@turn:回す,-180,180,0\n" + HEAD + "cam.rz = cam.rz + turn" + TAIL
	host._rebuild()
	for i in 4:
		await process_frame
	var turn := host._fields.find_child("StoryScript_*turn", true, false) as SpinBox
	if _check(turn != null and turn.is_visible_in_tree(), "頭書きのつまみが欄に出る"):
		turn.value = 90.0
		for i in 4:
			await process_frame
	var saved: Dictionary = host.shot.duplicate(true)
	var path := folder.path_join("panel.json")
	_check(Cuts.validate(saved).is_empty() and Files.write_scene(path, Files.snapshot(saved, "場面")), "保存")
	var loaded := Files.read_scene(path)
	host.free()
	var bands: Array = loaded.get("tracks", []).filter(func(t: Dictionary) -> bool: return t.kind == "camera_control")
	_check(bands.size() == 1 and bands[0].get("attached_effects", []).size() == 1
		and bands[0].attached_effects[0].get("script_values") == {"turn": 90.0}, "読み込みで残る %s" % [bands])
	canvas = Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	await _red_at("読み込んだ値が効く", loaded, Vector2(960, 240), [Vector2(1260, 540)])
	canvas.queue_free()
	await process_frame


func _find(menu: PopupMenu, label: String, found: Array) -> void:
	for i in menu.item_count:
		var child := menu.get_item_submenu_node(i)
		if child != null:
			_find(child, label, found)
		elif menu.get_item_text(i) == label:
			found.append([menu, i])


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok
