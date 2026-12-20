# スクリプト制御のほかの段の絵：load("layer")・load("before")（#2673 段階2i）を画素で確かめる。
# 段1に青い窓（中心 800,400・400×200）、段2に中心 960,540 のメッセージ窓（スクリプトの物）を置く。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScriptControl := preload("res://scripts/strategy/cutscene_script_control.gd")
const Assets := preload("res://scripts/strategy/cutscene_script_assets.gd")

const TOLERANCE := 3
const MINE := {"x": 760.0, "y": 440.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
const BLUE := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
	"color": "#0000ffff", "border_color": "#0000ffff", "opacity": 1.0}

var passed := 0
var failed := 0
var canvas: Control
var background := Color.BLACK


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_pure()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show([])
		background = (await _read([Vector2(1800, 60)]))[0]
		await _cases(label)
		canvas.queue_free()
		await process_frame
	_finish()


func _lua(source: String, own := 2, live: Array = [1, 3], key := "") -> Dictionary:
	var options := {"layer_self": own, "layers_live": live, "frame_key": key}
	var values := ScriptControl.values_of({"x": 960.0, "y": 540.0}, 0.5, 2.0, 1, {"options": options})
	return ScriptControl.run(source, values)


# 画面なしで確かめる Lua 側の決まり（3・5 の true/false）。
func _pure() -> void:
	var r := _lua("obj.ox = obj.load('layer', 1) and obj.w or -1; obj.oy = obj.h")
	_check(r.ox == 1920.0 and r.oy == 1080.0, "layer は舞台の大きさ %s" % [r])
	r = _lua("obj.ox = obj.load('layer', 1, true) and 1 or 2")
	_check(r.ox == 1.0, "効果ありで読める")
	r = _lua("obj.ox = obj.load(3) and 1 or 2")
	_check(r.ox == 1.0, "数だけでも layer")
	r = _lua("obj.ox = obj.load('layer', 2) and 1 or 2")
	_check(r.ox == 2.0, "自分の段は false")
	r = _lua("obj.ox = obj.load('layer', 5) and 1 or 2")
	_check(r.ox == 2.0, "物の無い段は false")
	r = _lua("obj.ox = obj.load('layer', 0) and 1 or 2; obj.oy = obj.load('layer', -1) and 1 or 2; obj.oz = obj.load('layer', 1e9) and 1 or 2")
	_check(r.ox == 2.0 and r.oy == 2.0 and r.oz == 2.0, "範囲外の段は false")
	r = _lua("obj.ox = obj.load('layer', 'x') and 1 or 2")
	_check(r.ox == 2.0, "段が数でなければ false")
	r = _lua("obj.ox = obj.load('before') and 1 or 2", 2, [1])
	_check(r.ox == 1.0, "before は段 - 1 を読む")
	r = _lua("obj.ox = obj.load('before') and 1 or 2", 2, [3])
	_check(r.ox == 2.0, "段 - 1 に物が無ければ before は false")
	r = _lua("obj.ox = obj.load('before') and 1 or 2", 1, [1, 2])
	_check(r.ox == 2.0, "1 段目の before は false")
	r = _lua("obj.ox = obj.load('layer', 1) and 1 or 2", 2, [])
	_check(r.ox == 2.0, "物が全く無ければ false")
	# 多数の段を読んでも、1コマに読める種類は上限まで（超えた分は false）。
	Assets.clear()
	var many: Array = []
	for i in 12:
		many.append(i + 1)
	var ok := 0
	for i in 12:
		r = _lua("obj.ox = obj.load('layer', %d) and 1 or 0" % (i + 1), 20, many, "654|o0")
		ok += int(r.ox)
	_check(ok == Assets.LAYER_PICTURE_LIMIT, "多数の段は上限まで読める %d" % ok)
	r = _lua("obj.ox = obj.load('layer', 1) and 1 or 0", 20, many, "654|o1")
	_check(r.ox == 1.0, "読めている段を別の物が読むのは枠を増やさない")
	# 下の絵と同じ枠（1コマ 4 個）を使う。
	Assets.clear()
	ok = 0
	for i in 6:
		r = _lua("obj.ox = obj.load('layer', 1) and 1 or 0", 2, [1], "321|o%d" % i)
		ok += int(r.ox)
	_check(ok == 4, "ほかの段を読む物は4個まで %d" % ok)
	Assets.clear()


func _track(id: String, properties: Dictionary, source: String, effects: Array = []) -> Dictionary:
	var list := effects.duplicate()
	if not source.is_empty():
		var script := {"kind": Filters.EFFECT, "enabled": true}
		Filters.initialize(script, "スクリプト制御")
		script.filter_options["スクリプト"] = source
		list.append(script)
	return {"id": id, "kind": "message_window", "start": 0.0, "end": 2.0, "properties": properties, "attached_effects": list}


func _dark() -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, "色調補正")
	item.properties.merge({"filter_00_01": 0.0}, true)
	return item


func _scene(source: String, effects: Array = []) -> void:
	_show([_track("blue", BLUE, "", effects), _track("s0", MINE, source)])


func _cases(label: String) -> void:
	var got: Array = []
	var blue := Color.BLUE
	# 1：段1の青い窓の写しが 300 下 (800,700) に見える。元の青い窓は (800,400) にそのまま見える。
	# 段2の物の窓（960,540）は obj.draw で描いた写しに差し替わるので、そこには何も無い。
	_scene("obj.load('layer',1); obj.draw(0,300)")
	got = await _read([Vector2(800, 700), Vector2(800, 400), Vector2(960, 540)])
	_check(_near(got[0], blue), "%s 段1の写しが300下に見える %s" % [label, got[0].to_html(false)])
	_check(_near(got[1], blue), "%s 元の青い窓が元の場所に見える %s" % [label, got[1].to_html(false)])
	_check(_empty(got[2]), "%s 物の窓は写しに差し替わる %s" % [label, got[2].to_html(false)])
	# 2：段1の窓に色調補正（明るさ0）。効果ありは補正後（黒っぽい）、なしは補正前（青）。
	_scene("obj.load('layer',1,true); obj.draw(0,300)", [_dark()])
	got = await _read([Vector2(800, 700)])
	_check(got[0].b8 < 40 and not _empty(got[0]), "%s 効果ありは補正後の色 %s" % [label, got[0].to_html(false)])
	_scene("obj.load('layer',1,false); obj.draw(0,300)", [_dark()])
	got = await _read([Vector2(800, 700)])
	_check(_near(got[0], blue), "%s 効果なしは補正前の色 %s" % [label, got[0].to_html(false)])
	_scene("obj.load('layer',1); obj.draw(0,300)", [_dark()])
	got = await _read([Vector2(800, 700)])
	_check(_near(got[0], blue), "%s 効果を省くと補正前 %s" % [label, got[0].to_html(false)])
	# 3：物の無い段・自分の段は false（false なら ox が 500 のまま、物の窓が右へずれる）。
	_scene("obj.ox = obj.load('layer',2) and 0 or 500; obj.draw()")
	got = await _read([Vector2(1460, 540)])
	_check(_near(got[0], Color("#e69933")), "%s 自分の段は false %s" % [label, got[0].to_html(false)])
	_scene("obj.ox = obj.load('layer',7) and 0 or 500; obj.draw()")
	got = await _read([Vector2(1460, 540)])
	_check(_near(got[0], Color("#e69933")), "%s 物の無い段は false %s" % [label, got[0].to_html(false)])
	# 5：before は段 - 1（ここでは段1）を効果ありで読む。
	_scene("obj.load('before'); obj.draw(0,300)")
	got = await _read([Vector2(800, 700)])
	_check(_near(got[0], blue), "%s before が段1を読む %s" % [label, got[0].to_html(false)])
	_scene("obj.load('before'); obj.draw(0,300)", [_dark()])
	got = await _read([Vector2(800, 700)])
	_check(got[0].b8 < 40 and not _empty(got[0]), "%s before は効果ありで読む %s" % [label, got[0].to_html(false)])
	# 4：段1と段2が互いに load("layer") しても、10 コマ進めて落ちない（段1の物は青い窓の位置に、段2の物を写す）。
	var mutual := [_track("a", BLUE, "obj.load('layer',2); obj.draw(0,0,0,1,0.5)"),
		_track("b", MINE, "obj.load('layer',1); obj.draw(0,300)")]
	_show(mutual)
	for i in 10:
		canvas.seek(0.5 + 0.05 * (i + 1))
		await process_frame
		await RenderingServer.frame_post_draw
	got = await _read([Vector2(10, 10)])
	_check(is_instance_valid(canvas) and _empty(got[0]), "%s 互いに読み合っても10コマ進められる" % label)
	# 子画面は読まれた分だけ。物を消すと戻る。
	_show([])
	await _read([Vector2(10, 10)])
	var base := _surfaces()
	_scene("obj.load('layer',1); obj.draw(0,300)")
	await _read([Vector2(10, 10)])
	var first := _surfaces()
	_check(first > base, "%s ほかの段の子画面が作られる %d/%d" % [label, first, base])
	for i in 10:
		canvas.seek(0.5 + 0.05 * (i + 1))
		await process_frame
	_check(_surfaces() == first, "%s 10コマ進めても増えない %d/%d" % [label, _surfaces(), first])
	_show([])
	await _read([Vector2(10, 10)])
	_check(_surfaces() == base, "%s 物を消すと戻る %d/%d" % [label, _surfaces(), base])
	await _more(label)


# 別の Canvas が present({}) しても、元の Canvas の load("layer") が動く（段の表を共有しない）。
# 多数の段を読んでも、子画面は上限以内。
func _more(label: String) -> void:
	var other: Control = Canvas.new()
	root.add_child(other)
	_scene("obj.load('layer',1); obj.draw(0,300)")
	other.present({})
	var got: Array = await _read([Vector2(800, 700)])
	_check(_near(got[0], Color.BLUE), "%s 別の Canvas が present({}) しても動く %s" % [label, got[0].to_html(false)])
	other.queue_free()
	var tracks := []
	for layer in 12:
		tracks.append(_track("w%d" % layer, BLUE, ""))
	for reader in 4:
		var source := ""
		for k in 3:
			source += "obj.load('layer',%d); obj.draw(0,0,0,1,0.1); " % (reader * 3 + k + 1)
		tracks.append(_track("r%d" % reader, MINE, source))
	_show(tracks)
	await _read([Vector2(10, 10)])
	var made: int = canvas._layer_pictures.size()
	_check(made > 0 and made <= Assets.LAYER_PICTURE_LIMIT, "%s 12段を読んでも子画面は上限以内 %d" % [label, made])
	_show([])
	await _read([Vector2(10, 10)])


func _surfaces() -> int:
	return canvas.find_children("*", "SubViewport", true, false).size()

func _show(tracks: Array) -> void:
	var shot := {"duration": 2.0, "tracks": tracks}
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


func _read(points: Array) -> Array:
	for i in 5:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var result := []
	for point: Vector2 in points:
		result.append(image.get_pixelv(Vector2i((transform * point).round())))
	return result


func _empty(c: Color) -> bool:
	return _near(c, background, 2)


func _near(got: Color, expected: Color, tolerance := TOLERANCE) -> bool:
	return absi(got.r8 - expected.r8) <= tolerance and absi(got.g8 - expected.g8) <= tolerance \
		and absi(got.b8 - expected.b8) <= tolerance


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok


func _finish() -> void:
	print("成功 %d 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)
