# AviUtl2 の合成モードのうち、オーバーレイ・比較(明)・比較(暗)・輝度・色差・陰影・明暗・差分の8種を確かめる。
# 窓・背景（描き手に材質を付ける描き方）と立ち絵（物の出力の描き方）で、実際に描いた画素が式どおりになるか、
# 保存して読み直しても残るか、スクリプトの合成モードの名前と番号がそろっているかを見る。
# 画素の試験は xvfb-run で動かす（headless では描画されないので、計算だけ確かめる）。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Render := preload("res://scripts/strategy/cutscene_script_render.gd")
const STAGE := Vector2i(1920, 1080)
# 下の色は 0.5 の両側の値を持たせ、オーバーレイの両方の式を通す。上の色は色味の違う色にする。
const BACK := Color(0.3, 0.7, 0.45)
const FRONT := Color(0.8, 0.4, 0.2)
const NEW_MODES := ["overlay", "lighten", "darken", "luminance", "chroma", "shadow", "light_dark", "difference"]

var passed := 0
var failed := 0
var _viewport: SubViewport
var _canvas: Canvas
var _drawn := false


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _run() -> void:
	_drawn = DisplayServer.get_name() != "headless"
	_names()
	_round_trip()
	_viewport = SubViewport.new()
	_viewport.size = STAGE
	_viewport.disable_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_canvas = Canvas.new()
	_canvas.size = STAGE
	_viewport.add_child(_canvas)
	await _pixels()
	print("合成モード8種　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


# 13種が AviUtl2 と同じ順に並び、スクリプトの名前（none・add … diff）が同じ番号の鍵に直る。
func _names() -> void:
	var keys := Cuts.LAYER_BLENDS.keys()
	_check(keys.size() == 13 and Cuts.LAYER_BLENDS.values() == ["通常", "加算", "減算", "乗算", "スクリーン", "オーバーレイ",
		"比較(明)", "比較(暗)", "輝度", "色差", "陰影", "明暗", "差分"], "合成モードは13種で AviUtl2 と同じ並び")
	for index in Render.BLEND_ORDER.size():
		var name: String = Render.BLEND_ORDER[index]
		_check(Render.blend_key(name) == keys[index], "スクリプトの %s は %s（%s）" % [name, keys[index], Render.blend_key(name)])
	_check(Render.blend_key("alpha_add") == "normal", "仮想バッファ専用の合成は物の出力では通常")


# 8種とも、立ち絵・背景・窓・テキスト・子画面に付けられ、保存して読み直しても残る。
func _round_trip() -> void:
	for mode: String in NEW_MODES:
		var shot := {"duration": 2.0, "tracks": [
			{"id": "p", "kind": "portrait", "start": 0.0, "end": 2.0, "blend": mode},
			{"id": "b", "kind": "background", "start": 0.0, "end": 2.0, "source": "a.png", "blend": mode},
			{"id": "n", "kind": "composition", "start": 0.0, "end": 2.0, "blend": mode, "shot": {"duration": 2.0, "tracks": []}}]}
		var copy: Dictionary = JSON.parse_string(JSON.stringify(shot))
		var pose := Cuts.sample(copy, 1.0)
		_check(Cuts.validate(copy).is_empty() and pose.portraits[0].get("blend") == mode
			and pose.compositions[0].get("blend") == mode, "読み直した合成 %s（%s）" % [mode, Cuts.validate(copy)])


# 試験の答え。AviUtl の合成の式（下＝d、上＝s、0〜1、YCbCr は BT.601）をそのまま書く。
static func expected(mode: String, d: Color, s: Color) -> Color:
	var result := Color.BLACK
	for channel in 3:
		var a: float = d[channel]
		var b: float = s[channel]
		var value := 0.0
		match mode:
			"overlay":
				value = 2.0 * a * b if a < 0.5 else 1.0 - 2.0 * (1.0 - a) * (1.0 - b)
			"lighten":
				value = maxf(a, b)
			"darken":
				value = minf(a, b)
			"shadow":
				value = a + b - 1.0
			"light_dark":
				value = a + 2.0 * b - 1.0
			"difference":
				value = absf(a - b)
		result[channel] = clampf(value, 0.0, 1.0)
	if mode in ["luminance", "chroma"]:
		var under := _ycc(d)
		var over := _ycc(s)
		var mixed := Vector3(over.x, under.y, under.z) if mode == "luminance" else Vector3(under.x, over.y, over.z)
		result = Color(clampf(mixed.x + 1.402 * mixed.z, 0.0, 1.0), clampf(mixed.x - 0.344 * mixed.y - 0.714 * mixed.z, 0.0, 1.0),
			clampf(mixed.x + 1.772 * mixed.y, 0.0, 1.0))
	return result


static func _ycc(c: Color) -> Vector3:
	var y := 0.299 * c.r + 0.587 * c.g + 0.114 * c.b
	return Vector3(y, (c.b - y) * 0.564, (c.r - y) * 0.713)


func _pixels() -> void:
	var textures := {"back.png": _square(64, 64, BACK), "front.png": _square(100, 100, FRONT)}
	var base := {"id": "floor", "kind": "background", "layer": 1, "source": "back.png", "start": 0.0, "end": 2.0,
		"properties": {"x": 0.0, "y": 0.0, "scale": 1.0}}
	for mode: String in NEW_MODES:
		var want := expected(mode, BACK, FRONT)
		var shot := {"duration": 2.0, "layer_order": "free", "tracks": [base,
			{"id": "box", "kind": "message_window", "layer": 2, "start": 0.0, "end": 2.0, "blend": mode,
				"properties": {"x": 760.0, "y": 490.0, "width": 400.0, "height": 100.0, "radius": 0.0,
					"color": "#" + FRONT.to_html(true), "border_color": "#" + FRONT.to_html(true)}},
			{"id": "a", "kind": "portrait", "layer": 3, "source": "front.png", "start": 0.0, "end": 2.0, "blend": mode,
				"properties": {"x": 400.0, "y": 300.0, "scale": 1.0}},
			{"id": "over", "kind": "background", "layer": 4, "source": "front.png", "start": 0.0, "end": 2.0, "blend": mode,
				"properties": {"x": 1500.0, "y": 100.0, "scale": 0.05}}]}
		_check(Cuts.validate(shot).is_empty(), "作品は正しい（%s）" % Cuts.validate(shot))
		_canvas.present(shot)
		for name: String in textures:
			_canvas._textures[name] = textures[name]
		_canvas.seek(0.5)
		if not _drawn:
			continue
		await process_frame
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var image := _viewport.get_texture().get_image()
		for spot: Array in [["窓", Vector2i(960, 540)], ["立ち絵", Vector2i(400, 250)], ["背景", Vector2i(1540, 120)]]:
			var pixel := image.get_pixelv(spot[1])
			_check(_near(pixel, want), "%sの%s（%s、答え %s）" % [spot[0], mode, pixel, want])
		_check(_near(image.get_pixel(300, 800), BACK), "%sの外は下の色のまま" % mode)


func _square(width: int, height: int, color: Color) -> Texture2D:
	var image := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _near(pixel: Color, color: Color, tolerance := 0.03) -> bool:
	return absf(pixel.r - color.r) <= tolerance and absf(pixel.g - color.g) <= tolerance and absf(pixel.b - color.b) <= tolerance
