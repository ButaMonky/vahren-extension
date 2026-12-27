# #1563: テキストの制御文字 <&絵文字名>（AviUtl2 の「絵文字の表示」）。
# 作品のフォルダの fonts（と一つ下のフォルダ）の svg・png・bmp を、拡張子を除いた名前で引き、文字の大きさを高さにして描く。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")
const Markup := preload("res://scripts/strategy/cutscene_text_markup.gd")
const Emoji := preload("res://scripts/strategy/cutscene_text_emoji.gd")
const ScriptAssets := preload("res://scripts/strategy/cutscene_script_assets.gd")

var passed := 0
var failed := 0
var folder := ""
var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var saved_root := ScriptAssets.root
	folder = "user://text-emoji-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder.path_join("fonts/sub"))
	_save(folder.path_join("fonts/like.png"), Vector2i(40, 20), Color.RED)
	_save(folder.path_join("fonts/sub/heart.png"), Vector2i(20, 20), Color.GREEN)
	_save(folder.path_join("fonts/dup.png"), Vector2i(10, 10), Color.BLUE)
	_save(folder.path_join("fonts/sub/dup.png"), Vector2i(30, 10), Color.BLUE)
	_save(folder.path_join("fonts/note.jpg"), Vector2i(10, 10), Color.BLUE, true)
	ScriptAssets.root = folder
	_lookup()
	_layout()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _pixels(label)
		canvas.queue_free()
		await process_frame
	ScriptAssets.root = saved_root
	_finish()


func _save(path: String, size: Vector2i, color: Color, jpeg := false) -> void:
	var image := Image.create_empty(size.x, size.y, false, Image.FORMAT_RGBA8)
	image.fill(color)
	if jpeg:
		image.save_jpg(path)
	else:
		image.save_png(path)


func _lookup() -> void:
	_check(Emoji.path_of("like") == folder.path_join("fonts/like.png"), "fonts の絵を名前で引く：%s" % Emoji.path_of("like"))
	_check(Emoji.path_of("heart") == folder.path_join("fonts/sub/heart.png"), "一つ下のフォルダの絵も引く：%s" % Emoji.path_of("heart"))
	_check(Emoji.path_of("dup") == folder.path_join("fonts/dup.png"), "同じ名前は浅いフォルダの一つだけ：%s" % Emoji.path_of("dup"))
	_check(Emoji.path_of("note").is_empty(), "svg・png・bmp 以外は絵文字にしない")
	_check(Emoji.path_of("none").is_empty() and Emoji.path_of("").is_empty(), "無い名前は空")
	_check(Emoji.names() == ["dup", "heart", "like"], "登録されている名前：%s" % [Emoji.names()])
	_check(is_equal_approx(Emoji.aspect(Emoji.path_of("like")), 2.0), "縦横の比")


func _layout() -> void:
	var words := Message.reveal_text("A<&like>B", 0.0)
	_check(words.text == "AB", "印は本文から外す：%s" % words.text)
	_check(Markup.needs_glyphs(words.marks), "登録された絵文字があれば文字ごとに描く")
	_check(not Markup.needs_glyphs(Message.reveal_text("A<&none>B", 0.0).marks), "無い絵文字だけなら今までどおり")
	var font := ThemeDB.fallback_font
	var base := {"size": 60.0, "family": "", "bold": false, "italic": false, "decoration": 0, "outline": 0.0, "gw": 0.0,
		"step": 72.0, "anchor": 4, "align": "center", "width": 0.0, "ink": Color.WHITE, "edge": Color.BLACK}
	var placed := Markup.layout(words.text, words.marks, [], base,
		func(_family: String, _bold: bool, _italic: bool) -> Font: return font)
	var glyphs: Array = placed.glyphs
	_check(glyphs.size() == 3, "A・絵文字・B の3つを置く：%d" % glyphs.size())
	if glyphs.size() == 3:
		_check(glyphs[1].get("emoji") == Emoji.path_of("like") and String(glyphs[1].text).is_empty(), "真ん中が絵文字")
		_check(is_equal_approx(float(glyphs[1].advance), 120.0), "絵文字の幅は文字の大きさ×縦横の比：%s" % glyphs[1].advance)
		_check(is_equal_approx(float(glyphs[2].x) - float(glyphs[1].x), 120.0)
			and is_equal_approx(float(glyphs[1].x) - float(glyphs[0].x), float(glyphs[0].advance)), "絵文字の後の文字は幅だけ右")
		_check(int(glyphs[1].order) == 1 and int(glyphs[2].order) == 1, "絵文字は文字として数えない（次の文字と一緒に動く）")
		_check(int(glyphs[1].index) == int(glyphs[2].index), "絵文字は次の文字と一緒に出る")
	# 本文の終わりの絵文字と、<s> で大きさを変えた後の絵文字。
	words = Message.reveal_text("A<s30><&heart>", 0.0)
	placed = Markup.layout(words.text, words.marks, [], base,
		func(_family: String, _bold: bool, _italic: bool) -> Font: return font)
	_check(placed.glyphs.size() == 2 and placed.glyphs[1].has("emoji") and is_equal_approx(float(placed.glyphs[1].advance), 30.0),
		"本文の終わりの絵文字も置き、大きさの印に合わせる")


func _pixels(label: String) -> void:
	_show({"duration": 5.0, "layer_order": "free", "tracks": [_text("<&like>")]})
	var box := await _box(Color.RED)
	_check(box.size.x >= 116 and box.size.x <= 124 and box.size.y >= 56 and box.size.y <= 64,
		"%s：絵文字を文字の大きさの高さで描く %s" % [label, box])
	_check(box.get_center().distance_to(Vector2(960, 540)) < 40.0, "%s：物の位置に描く %s" % [label, box.get_center()])
	# 文字の間に置いた絵文字は、色の印に染まらない（絵の色のまま）。
	_show({"duration": 5.0, "layer_order": "free", "tracks": [_text("<#0000ff>II<&heart>II")]})
	box = await _box(Color.GREEN)
	_check(box.size.x >= 56 and box.size.y >= 56, "%s：文字の間の絵文字は絵の色のまま %s" % [label, box])


func _text(body: String) -> Dictionary:
	return {"id": "words", "kind": "text", "layer": 1, "start": 0.0, "end": 5.0,
		"properties": {"text": body, "x": 960.0, "y": 540.0, "text_size": 60.0, "reveal_speed": 0.0, "color": "#ffffffff"},
		"text_style": {"anchor": 4, "decoration": 0}}


func _show(shot: Dictionary) -> void:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(1.0)


# 画面の中央付近で、その色の点を囲む四角（舞台の座標）。
func _box(color: Color) -> Rect2:
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var to_stage: Transform2D = (canvas.get_global_transform_with_canvas() * canvas._stage_view()).affine_inverse()
	var low := Vector2(INF, INF)
	var high := Vector2(-INF, -INF)
	for y in range(400, 680):
		for x in range(760, 1160):
			var got := image.get_pixel(x, y)
			if absf(got.r - color.r) + absf(got.g - color.g) + absf(got.b - color.b) < 0.1:
				var at := to_stage * Vector2(x, y)
				low = low.min(at)
				high = high.max(at + Vector2.ONE)
	return Rect2(low, high - low) if low.x != INF else Rect2()


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		printerr("FAIL: ", label)


func _finish() -> void:
	for sub in ["fonts/sub", "fonts"]:
		for name in DirAccess.get_files_at(folder.path_join(sub)):
			DirAccess.remove_absolute(folder.path_join(sub).path_join(name))
		DirAccess.remove_absolute(folder.path_join(sub))
	DirAccess.remove_absolute(folder)
	print("text emoji: ", passed, " passed, ", failed, " failed")
	quit(int(failed > 0))
