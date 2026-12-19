# 背景・テキスト・メッセージ窓・単色にも、立ち絵と同じ物の出力（描画面＋フィルタ効果の並び）を通すことを確かめる（#2443）。
# 以前はテキストなどが画面へ直接描かれ、付けた「ぼかし」が何も変えなかった。
# 再生用と編集下見の Canvas の両方で、実際の画素（ぼかすと外へ広がる）と、出力の作り（描画面と効果の並び）を見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

const SOLID := Color(0.9, 0.6, 0.2)
const TOLERANCE := 3

var passed := 0
var failed := 0
var folder := ""
var canvas: Control
var background := Color.BLACK


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://unified-band-effects-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	image.fill(SOLID)
	image.save_png(folder.path_join("solid.png"))
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show({"duration": 2.0, "tracks": []})
		background = (await _read([Vector2(1800, 60)]))[0]
		await _cases(label)
		canvas.queue_free()
		await process_frame
	_finish()


func _blur(range_px := 30.0) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, "ぼかし")
	item.properties.merge({"filter_11_01": range_px}, true)
	return item


func _track(id: String, kind: String, properties: Dictionary, effects: Array, extra := {}) -> Dictionary:
	var track := {"id": id, "kind": kind, "start": 0.0, "end": 2.0, "properties": properties}
	track.merge(extra, true)
	if not effects.is_empty():
		track.attached_effects = effects
	return track


func _cases(label: String) -> void:
	# メッセージ窓：x 600〜1000、y 300〜500 の不透明な四角。ぼかすと四角の外へ広がり、中は変わらない。
	var window := {"x": 600.0, "y": 300.0, "width": 400.0, "height": 200.0, "radius": 0.0,
		"color": "#e69933ff", "border_color": "#e69933ff", "opacity": 1.0}
	var points := [Vector2(800, 400), Vector2(1010, 400), Vector2(1060, 400)]
	_show({"duration": 2.0, "tracks": [_track("w", "message_window", window, [])]})
	var plain: Array = await _read(points)
	_check(not _empty(plain[0]) and _empty(plain[1]), "%s 窓：効果なしは外へ広がらない" % label)
	_check(_entry("w").get("surface") == null, "%s 窓：効果なしは描画面を作らない（軽いまま）" % label)
	_show({"duration": 2.0, "tracks": [_track("w", "message_window", window, [_blur()])]})
	var blurred: Array = await _read(points)
	_check(_near(blurred[0], plain[0]) and not _empty(blurred[1]) and _empty(blurred[2]),
		"%s 窓：ぼかしが外へ広がる %s %s" % [label, blurred[1].to_html(false), blurred[2].to_html(false)])
	_check(_entry("w").get("surface") != null and _entry("w").has("filters"), "%s 窓：描画面と効果の並びを通る" % label)
	# 不透明度は効果の後に一回だけ掛ける（中の色が半分になる）。
	window.opacity = 0.5
	_show({"duration": 2.0, "tracks": [_track("w", "message_window", window, [_blur()])]})
	var half: Array = await _read(points)
	_check(absf(half[0].r - (plain[0].r + background.r) * 0.5) < 0.03, "%s 窓：不透明度は一回だけ %s" % [label, half[0].to_html(false)])
	window.opacity = 1.0

	# 背景：絵を x 200〜680、y 100〜370（舞台の 1/4）に置く。ぼかすと絵の外へ広がる。
	var back := {"x": 200.0, "y": 100.0, "scale": 0.25, "opacity": 1.0}
	var back_points := [Vector2(440, 235), Vector2(690, 235), Vector2(740, 235)]
	_show({"duration": 2.0, "tracks": [_track("b", "background", back, [], {"source": folder.path_join("solid.png")})]})
	plain = await _read(back_points)
	_check(_near(plain[0], SOLID) and _empty(plain[1]), "%s 背景：効果なし" % label)
	_show({"duration": 2.0, "tracks": [_track("b", "background", back, [_blur()], {"source": folder.path_join("solid.png")})]})
	blurred = await _read(back_points)
	_check(_near(blurred[0], SOLID) and not _empty(blurred[1]) and _empty(blurred[2]),
		"%s 背景：ぼかしが外へ広がる %s" % [label, blurred[1].to_html(false)])

	# テキスト：字の周りで「背景と違う画素」が増え、「字の色そのままの画素」が減る（ぼけて広がる）。
	var text := {"text": "■■", "x": 960.0, "y": 700.0, "text_size": 160.0, "outline_size": 0.0, "color": "#ffffffff"}
	_show({"duration": 2.0, "tracks": [_track("t", "text", text, [])]})
	var area := _text_area("t")
	var sharp := await _count(area)
	_show({"duration": 2.0, "tracks": [_track("t", "text", text, [_blur(20.0)])]})
	var soft := await _count(area)
	_check(sharp.ink > 100 and soft.touched > sharp.touched + 50 and soft.ink < sharp.ink,
		"%s テキスト：ぼかしが効く 色の付いた画素 %d→%d 字の色そのまま %d→%d" % [label, sharp.touched, soft.touched, sharp.ink, soft.ink])
	_check(_entry("t").get("surface") != null and _entry("t").has("filters"), "%s テキスト：描画面と効果の並びを通る" % label)
	# 効果を無効にすると元の描き方に戻る。
	var off := _blur(20.0)
	off.enabled = false
	_show({"duration": 2.0, "tracks": [_track("t", "text", text, [off])]})
	var back_to := await _count(area)
	_check(absi(back_to.touched - sharp.touched) <= 4 and _entry("t").get("surface") == null,
		"%s テキスト：無効にすると元どおり %d / %d" % [label, back_to.touched, sharp.touched])

	# 重なり順：下の窓にぼかし、上のテキストは効果なし。テキストは窓より手前に描かれたまま。
	var front := {"text": "■", "x": 800.0, "y": 450.0, "text_size": 120.0, "outline_size": 0.0, "color": "#2040ffff"}
	_show({"duration": 2.0, "tracks": [_track("w", "message_window", window, [_blur()]), _track("t", "text", front, [])]})
	var middle: Array = await _read([_text_area("t").get_center()])
	_check(middle[0].b > 0.8 and middle[0].r < 0.3, "%s 重なり順：効果のある窓の手前にテキスト %s" % [label, middle[0].to_html(false)])

	# 単色：舞台全体を覆うので画素では見えない。描画面と効果の並びを通ることだけ確かめる。
	_show({"duration": 2.0, "tracks": [_track("e", "effect", {"color": "#ff000040", "opacity": 1.0}, [_blur()])]})
	await _read([Vector2(10, 10)])
	_check(_entry("e").get("surface") != null and _entry("e").has("filters"), "%s 単色：描画面と効果の並びを通る" % label)

	# 粒子：効果があれば同じ物の出力へ移り、粒子の出力（加算をまとめる面）からは外れる。
	_show({"duration": 2.0, "tracks": [_track("p", "particle", {"x": 960.0, "y": 540.0, "size": 36.0, "opacity": 1.0}, [_blur()],
		{"emitter": {"rate": 30.0, "lifetime": 2.0, "angle": 15.0, "spread": 20.0, "speed": 5.0, "gravity": 1.0, "seed": 3}})]})
	await _read([Vector2(10, 10)])
	var shared: bool = canvas._particle_outputs.values().any(func(entry: Dictionary) -> bool:
		return entry.get("frames", []).any(func(frame: Dictionary) -> bool: return frame.id == "p"))
	_check(_entry("p").get("surface") != null and _entry("p").has("filters") and not shared, "%s 粒子：描画面と効果の並びを通る" % label)


# 帯の物の出力（全種類で同じ入れ物）。
func _entry(id: String) -> Dictionary:
	return canvas._portrait_outputs.get(id, {})


# テキストの範囲を少し広げた所（舞台の座標）。
func _text_area(id: String) -> Rect2:
	for frame: Dictionary in canvas._pose.texts:
		if frame.id == id:
			return canvas._text_rect(frame).grow(40.0)
	return Rect2()


# 範囲の中で、背景と違う画素の数と、字の色（白）そのままの画素の数。
func _count(area: Rect2) -> Dictionary:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var start := Vector2i((transform * area.position).round())
	var end := Vector2i((transform * area.end).round())
	var touched := 0
	var ink := 0
	for y in range(maxi(start.y, 0), mini(end.y, image.get_height()), 2):
		for x in range(maxi(start.x, 0), mini(end.x, image.get_width()), 2):
			var c := image.get_pixel(x, y)
			if not _empty(c):
				touched += 1
			if c.r8 >= 250 and c.g8 >= 250 and c.b8 >= 250:
				ink += 1
	return {"touched": touched, "ink": ink}


func _show(shot: Dictionary) -> void:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


func _read(points: Array) -> Array:
	for i in 3:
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
