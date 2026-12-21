# 物に付けた色のフィルタ効果（AviUtl2）を、再生用と編集下見の Canvas の両方で実際の画素から確かめる。
# 単色化・拡張色設定・拡張色調補正・特定色域変換・クロマキー・カラーキー・ルミナンスキー・グラデーションマップ・グラデーション。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")

# 左半分が橙、右半分が青の 100×100 の絵。x=960, y=590（絵の中央）に置くので x 910〜1010、y 540〜640。
const LEFT_COLOR := Color(0.8, 0.4, 0.2)
const RIGHT_COLOR := Color(0.2, 0.4, 0.8)
const LEFT := Vector2(935, 590)
const RIGHT := Vector2(985, 590)
const FAR := Vector2(1300, 900)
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
	folder = "user://object-filters-color-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(100, 100, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(0, 0, 50, 100), LEFT_COLOR)
	image.fill_rect(Rect2i(50, 0, 50, 100), RIGHT_COLOR)
	image.save_png(folder.path_join("halves.png"))
	# グラデーションマップのパターン画像：左 7 画素が赤、残り 9 画素が青。
	var pattern := Image.create_empty(16, 1, false, Image.FORMAT_RGBA8)
	pattern.fill_rect(Rect2i(0, 0, 7, 1), Color.RED)
	pattern.fill_rect(Rect2i(7, 0, 9, 1), Color.BLUE)
	pattern.save_png(folder.path_join("pattern.png"))
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show(_shot([]))
		background = (await _read([FAR]))[0]
		await _cases(label)
		canvas.queue_free()
		await process_frame
	_finish()


func _effect(title: String, properties := {}, options := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(properties, true)
	item.filter_options.merge(options, true)
	return item


func _shot(effects: Array, properties := {}) -> Dictionary:
	var props := {"x": 960.0, "y": 590.0, "scale": 1.0}
	props.merge(properties, true)
	var track := {"id": "picture", "kind": "portrait", "start": 0.0, "end": 2.0,
		"source": folder.path_join("halves.png"), "properties": props}
	if not effects.is_empty():
		track.attached_effects = effects
	return {"duration": 2.0, "tracks": [track]}


# 1つの効果をかけて左右を読み、期待の色と比べる。
func _pair(label: String, name: String, effect: Dictionary, left: Color, right: Color, tolerance := TOLERANCE) -> void:
	_show(_shot([effect]))
	var got: Array = await _read([LEFT, RIGHT])
	_check(_near(got[0], left, tolerance) and _near(got[1], right, tolerance),
		"%s %s 左=%s(期待%s) 右=%s(期待%s)" % [label, name, got[0].to_html(false), left.to_html(false),
			got[1].to_html(false), right.to_html(false)])


func _cases(label: String) -> void:
	# 単色化
	await _pair(label, "単色化", _effect("単色化", {}, {"色": "ff0000", "輝度を保持する": false}), Color.RED, Color.RED)
	await _pair(label, "単色化 強さ50", _effect("単色化", {"filter_03_01": 50.0}, {"色": "ff0000", "輝度を保持する": false}),
		LEFT_COLOR.lerp(Color.RED, 0.5), RIGHT_COLOR.lerp(Color.RED, 0.5))
	await _pair(label, "単色化 輝度を保持", _effect("単色化", {}, {"色": "ff0000"}),
		_keep_luma(LEFT_COLOR, Color.RED), _keep_luma(RIGHT_COLOR, Color.RED))
	# 拡張色設定
	await _pair(label, "拡張色設定", _effect("拡張色設定", {"filter_06_01": 0.0, "filter_06_02": 255.0, "filter_06_03": 0.0}),
		Color.GREEN, Color.GREEN)
	# 拡張色調補正
	await _pair(label, "拡張色調補正 赤ゲイン-50", _effect("拡張色調補正", {"filter_04_10": -50.0}),
		Color(0.4, 0.4, 0.2), Color(0.1, 0.4, 0.8))
	await _pair(label, "拡張色調補正 青オフセット20", _effect("拡張色調補正", {"filter_04_21": 20.0}),
		Color(0.8, 0.4, 0.4), Color(0.2, 0.4, 1.0))
	await _pair(label, "拡張色調補正 輝度ゲイン50", _effect("拡張色調補正", {"filter_04_01": 50.0}),
		_scale_luma(LEFT_COLOR, 1.5), _scale_luma(RIGHT_COLOR, 1.5))
	await _pair(label, "拡張色調補正 彩度ゲイン-100", _effect("拡張色調補正", {"filter_04_05": -100.0}),
		_gray(LEFT_COLOR), _gray(RIGHT_COLOR))
	await _pair(label, "拡張色調補正 何もしない", _effect("拡張色調補正"), LEFT_COLOR, RIGHT_COLOR)
	# 1つの値への掛け方は AviUtl2 と同じ「オフセット → ゲインとリフト → ガンマ」の順。
	# 赤 0.8：0.9 → 0.45＋(1−0.45)×0.2＝0.56 → 0.56^0.5。赤 0.2：0.3 → 0.15＋0.85×0.2＝0.32 → 0.32^0.5。
	await _pair(label, "拡張色調補正 赤の4つを順に", _effect("拡張色調補正",
			{"filter_04_10": -50.0, "filter_04_11": 100.0, "filter_04_12": 20.0, "filter_04_13": 10.0}),
		Color(sqrt(0.56), 0.4, 0.2), Color(sqrt(0.32), 0.4, 0.8))
	# 特定色域変換：橙だけを、橙から青緑への色相の差だけ回す。
	var target := Color("#33ccb3")
	var moved := Color.from_hsv(fposmod(LEFT_COLOR.h + target.h - LEFT_COLOR.h, 1.0), LEFT_COLOR.s, LEFT_COLOR.v)
	await _pair(label, "特定色域変換", _effect("特定色域変換", {}, {"変換前の色": "cc6633", "変換後の色": "33ccb3"}),
		moved, RIGHT_COLOR)
	await _pair(label, "特定色域変換 色彩補正", _effect("特定色域変換", {}, {"変換前の色": "cc6633", "変換後の色": "33ccb3", "色彩補正": true}),
		Color.from_hsv(target.h, LEFT_COLOR.s * target.s / LEFT_COLOR.s, LEFT_COLOR.v * target.v / LEFT_COLOR.v), RIGHT_COLOR)
	await _pair(label, "特定色域変換 変換前の色が空", _effect("特定色域変換", {}, {"変換後の色": "33ccb3"}), LEFT_COLOR, RIGHT_COLOR)
	# 抜く効果
	await _pair(label, "クロマキー", _effect("クロマキー", {}, {"基準色": "cc6633"}), background, RIGHT_COLOR)
	await _pair(label, "クロマキー 基準色が空", _effect("クロマキー"), LEFT_COLOR, RIGHT_COLOR)
	await _pair(label, "カラーキー", _effect("カラーキー", {}, {"基準色": "3366cc"}), LEFT_COLOR, background)
	await _pair(label, "ルミナンスキー 暗い部分", _effect("ルミナンスキー", {"effect_28_01": 1802.0, "effect_28_02": 0.0}),
		LEFT_COLOR, background)
	await _pair(label, "ルミナンスキー 明るい部分", _effect("ルミナンスキー", {"effect_28_01": 1802.0, "effect_28_02": 0.0},
		{"モード": "明るい部分を透過"}), background, RIGHT_COLOR)
	await _pair(label, "ルミナンスキー 明暗部分(補間無し)", _effect("ルミナンスキー", {"effect_28_01": 2035.0, "effect_28_02": 100.0},
		{"モード": "明暗部分を透過(補間無し)"}), LEFT_COLOR, background)
	# 補間ありは本体と同じく (輝度−基準)/範囲＋1 を残す割合にする（基準 0.5・範囲 0.25）。
	var dark_keep := func(c: Color) -> float: return clampf((_luma(c) - 0.5) / 0.25 + 1.0, 0.0, 1.0)
	await _pair(label, "ルミナンスキー 暗い部分（補間あり）", _effect("ルミナンスキー", {"effect_28_01": 2048.0, "effect_28_02": 1024.0}),
		background.lerp(LEFT_COLOR, dark_keep.call(LEFT_COLOR)), background.lerp(RIGHT_COLOR, dark_keep.call(RIGHT_COLOR)))
	# グラデーションマップ：黒から白なら輝度の灰色。
	await _pair(label, "グラデーションマップ", _effect("グラデーションマップ"), _gray(LEFT_COLOR), _gray(RIGHT_COLOR))
	await _pair(label, "グラデーションマップ パターン画像", _effect("グラデーションマップ", {}, {"パターン画像": folder.path_join("pattern.png")}),
		Color.BLUE, Color.RED)
	# グラデーション：角度 0 で上が開始色（赤）、下が終了色（青）。線形は幅＋1 の範囲で、端をなめらかに変える。
	var linear := _effect("グラデーション", {}, {"開始色": "ff0000", "終了色": "0000ff"})
	_show(_shot([linear]))
	var top_bottom: Array = await _read([Vector2(935, 545), Vector2(935, 635), Vector2(935, 590)])
	_check(_near(top_bottom[0], Color.RED.lerp(Color.BLUE, _linear_t(-44.5, 101.0)), 4)
		and _near(top_bottom[1], Color.RED.lerp(Color.BLUE, _linear_t(45.5, 101.0)), 4)
		and _near(top_bottom[2], Color.RED.lerp(Color.BLUE, 0.5), 4),
		"%s グラデーション 上から下 %s %s %s" % [label, top_bottom[0].to_html(false), top_bottom[1].to_html(false), top_bottom[2].to_html(false)])
	# 物を2倍にすると、グラデーションも物と一緒に伸びる（中心は y=540）。
	_show(_shot([linear], {"scale": 2.0, "y": 540.0}))
	var scaled: Array = await _read([Vector2(935, 450), Vector2(935, 630)])
	_check(_near(scaled[0], Color.RED.lerp(Color.BLUE, _linear_t(-44.75, 101.0)), 4)
		and _near(scaled[1], Color.RED.lerp(Color.BLUE, _linear_t(45.25, 101.0)), 4),
		"%s グラデーションは物と一緒に伸びる %s %s" % [label, scaled[0].to_html(false), scaled[1].to_html(false)])
	# 中心を下へ 50 ずらすと、物の下端が真ん中の色になる。
	var shifted := _effect("グラデーション", {"filter_01_03": 50.0}, {"開始色": "ff0000", "終了色": "0000ff"})
	_show(_shot([shifted]))
	var shift: Array = await _read([Vector2(935, 640 - 1)])
	_check(_near(shift[0], Color.RED.lerp(Color.BLUE, _linear_t(-0.5, 101.0)), 4), "%s グラデーションの中心Y %s" % [label, shift[0].to_html(false)])
	# 終了色が空なら、下へ行くほど元の色が見える。乗算なら色が暗くなる。
	await _pair(label, "グラデーション 円形・終了色なし", _effect("グラデーション", {"filter_01_06": 1000.0},
		{"形状": "円形", "開始色": "00ff00", "終了色": ""}), Color(0.0, 1.0, 0.0).lerp(LEFT_COLOR, _rise(0.025)),
		Color(0.0, 1.0, 0.0).lerp(RIGHT_COLOR, _rise(0.025)), 4)
	await _pair(label, "グラデーション 乗算", _effect("グラデーション", {}, {"合成モード": "乗算", "形状": "円形",
		"開始色": "808080", "終了色": "808080"}), LEFT_COLOR * Color(0.502, 0.502, 0.502), RIGHT_COLOR * Color(0.502, 0.502, 0.502))
	# 物の外には出ない。
	_show(_shot([_effect("グラデーション", {"filter_01_06": 2000.0}, {"開始色": "ff0000", "終了色": "ff0000"})]))
	var outside: Array = await _read([Vector2(1100, 590)])
	_check(_near(outside[0], background), "%s グラデーションは物の外に出ない" % label)
	# 複数の色の効果は上から順にかかる（単色化で赤にしてから拡張色調補正で赤を半分に）。
	_show(_shot([_effect("単色化", {}, {"色": "ff0000", "輝度を保持する": false}), _effect("拡張色調補正", {"filter_04_10": -50.0})]))
	var both: Array = await _read([LEFT, RIGHT])
	_check(_near(both[0], Color(0.5, 0.0, 0.0)) and _near(both[1], Color(0.5, 0.0, 0.0)), "%s 効果の順番 %s" % [label, both[0].to_html(false)])


func _keep_luma(c: Color, tint: Color) -> Color:
	var y := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	var ty := tint.r * 0.299 + tint.g * 0.587 + tint.b * 0.114
	return Color(clampf(tint.r - ty + y, 0, 1), clampf(tint.g - ty + y, 0, 1), clampf(tint.b - ty + y, 0, 1))


func _scale_luma(c: Color, k: float) -> Color:
	var y := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	var d := minf(y * k, 1.0) - y
	return Color(clampf(c.r + d, 0, 1), clampf(c.g + d, 0, 1), clampf(c.b + d, 0, 1))


func _gray(c: Color) -> Color:
	var y := c.r * 0.299 + c.g * 0.587 + c.b * 0.114
	return Color(y, y, y)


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


func _luma(c: Color) -> float:
	return c.r * 0.299 + c.g * 0.587 + c.b * 0.114


# 本体のグラデーションの変わり方（0〜1 を端でなめらかにする 3t²−2t³）。
func _rise(v: float) -> float:
	v = clampf(v, 0.0, 1.0)
	return v * v * (3.0 - 2.0 * v)


# 線形のグラデーションで、中心から下へ dy（物の画素）の所の終了色の割合。w は幅＋1。
func _linear_t(dy: float, w: float) -> float:
	return 1.0 - _rise((-dy + w * 0.5) / w)
