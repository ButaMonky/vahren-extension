# 自作の場面切替「スクリプト(シーンチェンジ)」（#2673 段階6f）。文の中の obj は前の場面の絵、framebuffer は後の場面の絵。
# 実際の画素を Canvas と PreviewCanvas の両方で見る。右の欄の頭書きと保存・読込も確かめる。
extends SceneTree

# 編集画面を最初に読む（ほかを先に読むと、終了時に資源が残った知らせが出る）。
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Files := preload("res://scripts/strategy/cutscene_scene_file.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Effects := preload("res://scripts/strategy/cutscene_script_effects.gd")

const TITLE := "スクリプト(シーンチェンジ)"
const RED := Color(0.8, 0.2, 0.2)
const BLUE := Color(0.2, 0.2, 0.8)
const HALF := Color(0.5, 0.2, 0.5)
const LEFT := Vector2(300, 540)
const MIDDLE := Vector2(960, 540)
const RIGHT := Vector2(1620, 540)
const CORNER := Vector2(60, 60)
const TOLERANCE := 4
const FADE := "obj.draw(0, 0, 0, 1, 1 - obj.getvalue('scenechange'))"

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
	folder = "user://script-scene-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	for pair: Array in [["old.png", RED], ["new.png", BLUE]]:
		var image := Image.create_empty(1920, 1080, false, Image.FORMAT_RGBA8)
		image.fill(pair[1])
		image.save_png(folder.path_join(pair[0]))
	_menu_and_save()
	_samples()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _pixels(label)
		canvas.queue_free()
		await process_frame
	await _panel()
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _picture(id: String, file: String, start: float, end: float, layer: int) -> Dictionary:
	return {"id": id, "kind": "portrait", "layer": layer, "start": start, "end": end,
		"source": folder.path_join(file), "properties": {"x": 960.0, "y": 540.0, "scale": 1.0}}


func _change(source: String, saved: Variant = null) -> Dictionary:
	var band := {"id": "scene", "kind": Filters.TRANSITION, "layer": 3, "start": 1.0, "end": 1.5}
	Filters.initialize(band, TITLE)
	band.filter_options["スクリプト"] = source
	if saved != null:
		band["script_values"] = saved
	return band


func _shot(change: Dictionary, extra: Array = []) -> Dictionary:
	var tracks: Array = [_picture("old", "old.png", 0.0, 1.0, 1), _picture("new", "new.png", 1.0, 2.0, 2), change]
	tracks.append_array(extra)
	return {"duration": 2.0, "layer_order": "free", "tracks": tracks}


func _menu_and_save() -> void:
	_check(Filters.kind_for(TITLE) == Filters.TRANSITION and Filters.kind_for(TITLE, true).is_empty(), "帯の種類はシーンチェンジだけ")
	_check(Effects.NONE.has(TITLE), "obj.effect からは呼べない")
	var catalog := FileAccess.get_file_as_string("res://scripts/strategy/cutscene_object_catalog.json")
	var blank := FileAccess.get_file_as_string("res://scripts/strategy/cutscene_blank_menu.json")
	_check(catalog.contains(TITLE), "追加の一覧にある")
	# 空白の右クリックでは「シーンチェンジ」の仲間の最後に並ぶ。
	var in_group := false
	for top: Variant in JSON.parse_string(blank):
		if not top is Array or top[0] != "フィルタオブジェクトを追加":
			continue
		for entry: Variant in top[1]:
			if entry is Array and entry[0] == "シーンチェンジ":
				in_group = entry[1].back() == TITLE
	_check(in_group, "シーンチェンジの仲間にある")
	var shot := _shot(_change(FADE, {"track0": 30.0}))
	_check(Cuts.validate(shot).is_empty(), "作品の検証 " + Cuts.validate(shot))
	var path := folder.path_join("scene.json")
	_check(Files.write_scene(path, Files.snapshot(shot, "場面")), "保存")
	var loaded := Files.read_scene(path)
	var bands: Array = loaded.get("tracks", []).filter(func(t: Dictionary) -> bool: return t.kind == Filters.TRANSITION)
	_check(bands.size() == 1 and bands[0].filter_name == TITLE and bands[0].filter_options["スクリプト"] == FADE
		and float(bands[0].script_values.track0) == 30.0 and Filters.valid(bands[0]), "読み込みで帯が残る %s" % [bands])


func _samples() -> void:
	var result := Cuts.sample(_shot(_change(FADE)), 1.25, false)
	_check(result.compositions.size() == 2 and result.compositions[0].get("hidden", false), "前の場面と後の場面の子画面")
	if result.compositions.size() == 2:
		var item: Dictionary = result.compositions[1].filters[0]
		var places: Array = item.script_draw.places
		_check(places.size() == 1 and absf(float(places[0].alpha) - 0.5) < 0.01, "scenechange は真ん中で 0.5 %s" % [places])
	for pair: Array in [[1.0, 1.0], [1.4999, 0.0]]:
		var made := Cuts.sample(_shot(_change(FADE)), pair[0], false)
		_check(absf(float(made.compositions[1].filters[0].script_draw.places[0].alpha) - pair[1]) < 0.01, "scenechange %s 秒" % pair[0])
	result = Cuts.sample(_shot(_change("これは文ではない(")), 1.25, false)
	_check(result.compositions.size() == 1 and result.compositions[0].filters.is_empty(), "誤りの文は切り替えない")
	_check(ScriptControl._scene_problems.size() >= 1, "誤りはログに出す")
	# 普通の物のスクリプトでは 0 のまま。
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.0, 1.0, 1, {})
	var got := ScriptControl.run("obj.ox = obj.getvalue('scenechange') + 1", values)
	_check(float(got.get("ox", 0.0)) == 1.0, "普通の物の scenechange は 0")


func _show(shot: Dictionary, at: float) -> void:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(at)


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


func _expect(label: String, source: String, at: float, checks: Array) -> void:
	_show(_shot(_change(source)), at)
	await _compare(label, checks)


func _compare(label: String, checks: Array) -> void:
	var points := []
	for check: Array in checks:
		points.append(check[0])
	var got: Array = await _read(points)
	for i in got.size():
		var want: Color = checks[i][1]
		_check(absi(got[i].r8 - want.r8) <= TOLERANCE and absi(got[i].g8 - want.g8) <= TOLERANCE
			and absi(got[i].b8 - want.b8) <= TOLERANCE, "%s %s の色 %s（期待 %s）" % [label, checks[i][0], got[i], want])


func _all(color: Color) -> Array:
	return [[MIDDLE, color], [CORNER, color], [RIGHT, color]]


func _pixels(label: String) -> void:
	await _expect(label + " クロスフェード 始め", FADE, 1.0, _all(RED))
	await _expect(label + " クロスフェード 真ん中", FADE, 1.25, _all(HALF))
	await _expect(label + " クロスフェード 終わり", FADE, 1.4999, _all(BLUE))
	await _expect(label + " 空の文は前の場面", "", 1.25, _all(RED))
	await _expect(label + " 何もしない文は前の場面", "local a = 1", 1.25, _all(RED))
	await _expect(label + " 実行の誤りは後の場面", "error('x')", 1.25, _all(BLUE))
	await _expect(label + " 書き方の誤りは後の場面", "obj.draw(", 1.25, _all(BLUE))
	await _expect(label + " 終わらない文は止めて後の場面", "while true do end", 1.25, _all(BLUE))
	await _expect(label + " draw なしの obj.alpha", "obj.alpha = 0.5", 1.25, _all(HALF))
	await _expect(label + " draw なしの obj.ox", "obj.ox = 960", 1.25, [[LEFT, BLUE], [RIGHT, RED]])
	await _expect(label + " draw の位置", "obj.draw(960)", 1.25, [[LEFT, BLUE], [RIGHT, RED]])
	await _expect(label + " draw の前の obj.ox", "obj.ox = 960\nobj.draw()", 1.25, [[LEFT, BLUE], [RIGHT, RED]])
	await _expect(label + " load(framebuffer) は後の場面",
		"obj.draw()\nobj.load('framebuffer')\nobj.draw(0, 0, 0, 0.5)", 1.25,
		[[MIDDLE, BLUE], [LEFT, RED], [CORNER, RED]])
	await _expect(label + " copybuffer(tmp, frm) は後の場面",
		"obj.draw()\nobj.copybuffer('tmp', 'frm')\nobj.load('tempbuffer')\nobj.draw(0, 0, 0, 0.5)", 1.25,
		[[MIDDLE, BLUE], [LEFT, RED]])
	await _expect(label + " obj.effect は前の場面に掛かる", "obj.effect('単色化', '強さ', 100, '色', 0x00ff00)\nobj.draw()", 1.25,
		[[MIDDLE, await _mono()]])


# 赤を緑の単色にした色（普通の物に付けた効果と同じになること）。
func _mono() -> Color:
	var picture := _picture("old", "old.png", 0.0, 2.0, 1)
	var effect := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(effect, "単色化")
	effect.filter_options["色"] = "00ff00"
	picture["attached_effects"] = [effect]
	_show({"duration": 2.0, "layer_order": "free", "tracks": [picture]}, 0.5)
	var got: Array = await _read([MIDDLE])
	_check(got[0].g > got[0].r + 0.1, "比べる単色化の色 %s" % got[0])
	return got[0]


func _panel() -> void:
	var host := Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for i in 4:
		await process_frame
	var source := "--track@level:残り,0,100,100\n--track@move:ずらし,-960,960,0\nobj.draw(move, 0, 0, 1, level / 100)"
	host.edit_shot(_shot(_change(source)))
	host.select_track(2)
	host.seek(1.25)
	for i in 4:
		await process_frame
	var level := host._fields.find_child("StoryScript_object_level", true, false) as SpinBox
	var move := host._fields.find_child("StoryScript_object_move", true, false) as SpinBox
	if not _check(level != null and level.is_visible_in_tree() and move != null, "頭書きのつまみが欄に出る"):
		host.free()
		return
	level.value = 50.0
	move.value = 960.0
	for i in 4:
		await process_frame
	var band: Dictionary = host.shot.tracks[2]
	_check(band.get("script_values") == {"level": 50.0, "move": 960.0}, "値が保存される %s" % [band.get("script_values")])
	var saved: Dictionary = host.shot.duplicate(true)
	_check(host.undo_edit() and host.redo_edit() and host.shot == saved, "取り消し・やり直し")
	var path := folder.path_join("panel.json")
	_check(Files.write_scene(path, Files.snapshot(saved, "場面")), "値のある帯を保存")
	var loaded := Files.read_scene(path)
	host.free()
	canvas = Canvas.new()
	root.add_child(canvas)
	canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_show(loaded, 1.25)
	await _compare("読み込んだ値が効く", [[LEFT, BLUE], [RIGHT, HALF]])
	canvas.queue_free()
	await process_frame


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok
