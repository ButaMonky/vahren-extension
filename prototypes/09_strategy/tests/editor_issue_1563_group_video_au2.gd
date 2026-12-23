# #1563 O2 の続き：グループ制御と動画ファイルの音を AviUtl2 に合わせる。
# - グループ制御の X軸回転・Y軸回転が、対象の物を画面の中央を支点に倒す（平行投影）。
# - グループ制御に付けたフィルタ効果が、対象の物それぞれに、物の効果の後で掛かる。
# - 音声付きの動画ファイルが、標準再生の音量・左右と、付けた音声フィルタ効果・レイヤーの音声フィルタ効果を持つ。
# 画素の試験は xvfb-run で動かす（headless では描画されないので、計算だけ確かめる）。
extends SceneTree

const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const ScriptInput := preload("res://scripts/strategy/cutscene_script_input.gd")
const STAGE := Vector2i(1920, 1080)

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
	_viewport = SubViewport.new()
	_viewport.size = STAGE
	_viewport.disable_3d = true
	_viewport.transparent_bg = false
	_viewport.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(_viewport)
	_canvas = Canvas.new()
	_canvas.size = STAGE
	_viewport.add_child(_canvas)
	_group_tilt()
	await _group_tilt_pixels()
	_group_effects()
	await _group_effect_pixels()
	_video_audio()
	_video_audio_off()
	_group_follow()
	_group_composite_effects()
	await _group_composite_pixels()
	print("グループ制御と動画の音　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _square(width: int, height: int, color: Color) -> Texture2D:
	var image := Image.create_empty(width, height, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return ImageTexture.create_from_image(image)


func _show(shot: Dictionary, at: float, textures: Dictionary) -> Image:
	_canvas.present(shot)
	for name: String in textures:
		_canvas._textures[name] = textures[name]
	_canvas.seek(at)
	if not _drawn:
		return null
	await process_frame
	await RenderingServer.frame_post_draw
	await RenderingServer.frame_post_draw
	return _viewport.get_texture().get_image()


func _pixel(image: Image, point: Vector2i, color: Color, tolerance := 0.08) -> bool:
	var pixel := image.get_pixelv(point)
	return absf(pixel.r - color.r) <= tolerance and absf(pixel.g - color.g) <= tolerance and absf(pixel.b - color.b) <= tolerance


func _group(layer: int, properties := {}) -> Dictionary:
	return {"id": "group%d" % layer, "kind": Cuts.GROUP_CONTROL, "layer": layer, "start": 0.0, "end": 2.0,
		"properties": properties}


func _portrait(id: String, layer: int, source: String, x: float, y: float) -> Dictionary:
	return {"id": id, "kind": "portrait", "layer": layer, "source": source, "start": 0.0, "end": 2.0,
		"properties": {"x": x, "y": y, "scale": 1.0}}


func _effect(title: String, values := {}) -> Dictionary:
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	item.properties.merge(values, true)
	return item


func _shown(pose: Dictionary) -> Vector2:
	return Cuts.draw_transform(pose) * Vector2(float(pose.x), float(pose.y))


# 1. X軸・Y軸回転：画面の中央を支点に、対象の位置と形を倒す。回転が無ければ今までどおり（行列は単位行列）。
func _group_tilt() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [_group(1), _portrait("a", 2, "red.png", 1160, 540)]}
	var plain: Dictionary = Cuts.sample(shot, 0.5).portraits[0].pose
	_check(Cuts.draw_transform(plain) == Transform2D.IDENTITY and float(plain.x) == 1160.0, "回転の無いグループ制御は今までどおり")
	shot.tracks[0].properties = {"rotation_y": 60.0}
	var turned: Dictionary = Cuts.sample(shot, 0.5).portraits[0].pose
	var matrix := Cuts.draw_transform(turned)
	_check(_shown(turned).distance_to(Vector2(1060, 540)) < 0.01, "Y軸回転60度で中央から200px右の物は100pxの所に見える %s" % _shown(turned))
	_check(is_equal_approx(matrix.x.length(), 0.5) and is_equal_approx(matrix.y.length(), 1.0), "Y軸回転60度で物の横幅が半分になる")
	shot.tracks[0].properties = {"rotation_x": 60.0}
	shot.tracks[1].properties.y = 740.0
	turned = Cuts.sample(shot, 0.5).portraits[0].pose
	_check(_shown(turned).distance_to(Vector2(1160, 640)) < 0.01, "X軸回転60度で中央から200px下の物は100pxの所に見える %s" % _shown(turned))
	# 位置・Z軸回転・拡大率と重ねても、AviUtl2 の順（拡大率→X/Y軸回転→Z軸回転→位置）で掛かる。
	shot.tracks[0].properties = {"rotation_y": 60.0, "rotation": 90.0, "x": 50.0, "scale": 2.0}
	shot.tracks[1].properties.y = 540.0
	turned = Cuts.sample(shot, 0.5).portraits[0].pose
	# (200, 0) → 拡大 (400, 0) → Y軸回転 (200, 0) → Z軸回転90度 (0, 200) → 位置 (50, 200)
	_check(_shown(turned).distance_to(Vector2(1010, 740)) < 0.01, "拡大率・Y軸回転・Z軸回転・位置の順に掛かる %s" % _shown(turned))
	# 入れ子：外側の X軸回転と内側の Y軸回転の両方が掛かる。
	shot.tracks = [_group(1, {"rotation_x": 60.0}), _group(2, {"rotation_y": 60.0}), _portrait("a", 3, "red.png", 1160, 740)]
	turned = Cuts.sample(shot, 0.5).portraits[0].pose
	_check(_shown(turned).distance_to(Vector2(1060, 640)) < 0.01, "入れ子のグループ制御は両方の回転が掛かる %s" % _shown(turned))
	# テキストなど行列で描く物にも同じ行列が掛かる。
	shot.tracks = [_group(1, {"rotation_y": 60.0}), {"id": "t", "kind": "text", "layer": 2, "start": 0.0, "end": 2.0,
		"properties": {"text": "あ", "x": 1160.0, "y": 540.0}}]
	var texts: Array = Cuts.sample(shot, 0.5).texts
	var group_matrix: Transform2D = texts[0].get("group_transform", Transform2D.IDENTITY) if not texts.is_empty() else Transform2D.IDENTITY
	_check(not texts.is_empty() and (group_matrix * Vector2(1160, 540)).distance_to(Vector2(1060, 540)) < 0.01,
		"テキストにも X軸・Y軸回転の行列が掛かる")


func _group_tilt_pixels() -> void:
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [_group(1, {"rotation_y": 60.0}),
		_portrait("a", 2, "red.png", 960, 540)]}
	var image := await _show(shot, 0.5, {"red.png": _square(200, 100, Color.RED)})
	if image:
		# 幅200の絵が Y軸回転60度で幅100に見える（中央から ±50）。
		_check(_pixel(image, Vector2i(960 + 40, 540), Color.RED) and not _pixel(image, Vector2i(960 + 70, 540), Color.RED),
			"Y軸回転で絵の横幅が実際に半分に見える")


# 2. グループ制御に付けたフィルタ効果は、対象の物それぞれに、物の効果の後で掛かる。
func _group_effects() -> void:
	var group := _group(1)
	group.attached_effects = [_effect("単色化")]
	var target := _portrait("a", 2, "white.png", 960, 540)
	target.attached_effects = [_effect("ぼかし")]
	var outside := _portrait("b", 3, "white.png", 300, 540)
	group.properties = {"layers": 1.0}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [group, target, outside]}
	var portraits: Array = Cuts.sample(shot, 0.5).portraits
	var names := func(frame: Dictionary) -> Array:
		return frame.pose.get("object_effects", frame.track.get("attached_effects", [])).map(func(item: Dictionary) -> String: return item.filter_name)
	_check(names.call(portraits[0]) == ["ぼかし", "単色化"], "グループ制御の効果は対象の物の効果の後に掛かる %s" % [names.call(portraits[0])])
	_check(names.call(portraits[1]) == [], "対象レイヤー数の外の物には掛からない")
	# 見出しで「上のオブジェクトと連動」を外した物には掛からない。
	target.heading = {"camera": true, "link": false, "light": false, "upper": false}
	portraits = Cuts.sample(shot, 0.5).portraits
	_check(names.call(portraits[0]) == ["ぼかし"], "連動を外した物には掛からない")
	target.erase("heading")
	# 無効にした効果は掛けない。
	group.attached_effects[0].enabled = false
	portraits = Cuts.sample(shot, 0.5).portraits
	_check(names.call(portraits[0]) == ["ぼかし"], "無効にしたグループ制御の効果は掛けない")


func _group_effect_pixels() -> void:
	var group := _group(1)
	group.attached_effects = [_effect("単色化")]
	group.attached_effects[0].filter_options = {"色": "ff0000", "輝度を保持する": false}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [group, _portrait("a", 2, "white.png", 960, 540),
		_portrait("b", 3, "white.png", 300, 540)]}
	shot.tracks[0].properties = {"layers": 1.0}
	var image := await _show(shot, 0.5, {"white.png": _square(80, 80, Color.WHITE)})
	if image:
		var tinted := image.get_pixel(960, 540)
		var plain := image.get_pixel(300, 540)
		_check(plain.is_equal_approx(Color.WHITE) and tinted.r > 0.9 and tinted.g < 0.1 and tinted.b < 0.1,
			"グループ制御の単色化が対象の物だけに実際に掛かる %s %s" % [tinted, plain])


# 3. 音声付きの動画ファイルの音：標準再生の音量・左右、付けた音声フィルタ効果、レイヤーの音声フィルタ効果。
func _video_audio() -> void:
	var video := {"id": "v", "kind": Cuts.FRAME_CLIP, "layer": 1, "start": 0.0, "end": 2.0,
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0},
		"video": {"file": "a.mp4", "stream": "res://a.mp4", "width": 64, "height": 64, "fps": 30.0, "alpha": false,
			"position": 0.0, "speed": 100.0, "loop": false, "audio": true, "sound": "res://a.wav", "duration": 2.0}}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [video]}
	_check(Cuts.channels_for(video).has("volume") and Cuts.channels_for(video).has("pan"), "音声付きの動画は音量と左右を持つ")
	var sound: Dictionary = Cuts.sample(shot, 0.5).audio[0]
	_check(is_equal_approx(float(sound.pose.volume), 1.0) and is_zero_approx(float(sound.pose.pan)), "既定は音量100％・左右0")
	video.properties.volume = 0.5
	video.properties.pan = -30.0
	video.attached_effects = [_effect("音量調整", {"filter_47_01": 50.0, "filter_47_02": 10.0})]
	video.attached_effects[0].kind = Filters.AUDIO_EFFECT
	sound = Cuts.sample(shot, 0.5).audio[0]
	_check(is_equal_approx(float(sound.pose.volume), 0.25) and is_equal_approx(float(sound.pose.pan), -20.0),
		"動画の音量・左右と、付けた音声フィルタ効果が掛かる %s" % [sound.pose])
	var band := {"id": "fx", "kind": Filters.AUDIO_EFFECT, "layer": 2, "start": 0.0, "end": 2.0}
	Filters.initialize(band, "音量調整")
	band.properties.filter_47_01 = 50.0
	shot.tracks.append(band)
	sound = Cuts.sample(shot, 0.5).audio[0]
	_check(is_equal_approx(float(sound.pose.volume), 0.125), "下の段の音声フィルタ効果が直前の動画の音に掛かる %s" % [sound.pose])
	video.video.audio = false
	_check(not Cuts.channels_for(video).has("volume") and Cuts.sample(shot, 0.5).audio.is_empty(), "音声付きを外すと音の項目も音も無い")


# 音量・左右（値とキー）を付けた後で音声付きを切っても、検査に通り、採時できる。
func _video_audio_off() -> void:
	var video := {"id": "v", "kind": Cuts.FRAME_CLIP, "layer": 1, "start": 0.0, "end": 2.0,
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0, "volume": 0.5, "pan": -30.0},
		"keys": {"volume": [[0.0, 0.5], [1.0, 1.0]], "pan": [[0.0, -30.0], [1.0, 0.0]]},
		"video": {"file": "a.mp4", "stream": "res://a.mp4", "width": 64, "height": 64, "fps": 30.0, "alpha": false,
			"position": 0.0, "speed": 100.0, "loop": false, "audio": true, "sound": "res://a.wav", "duration": 2.0}}
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [video]}
	var with_audio := Cuts.validate(shot)
	video.video.audio = false
	video.video.sound = ""
	_check(Cuts.validate(shot) == with_audio and with_audio.is_empty(), "音声付きを切っても検査に通る %s / %s" % [with_audio, Cuts.validate(shot)])
	var frame: Dictionary = Cuts.sample(shot, 0.5)
	_check(frame.audio.is_empty() and not frame.portraits[0].pose.has("volume") and not frame.portraits[0].pose.has("pan"),
		"切った間は音量と左右を使わない")
	video.properties.erase("volume")
	video.properties.erase("pan")
	_check(Cuts.sample(shot, 0.5).audio.is_empty(), "キーだけ残っていても採時できる")
	_check(video.keys.volume.size() == 2 and video.keys.pan.size() == 2, "値は作品に残る")


# グループ制御の「マウスに合わせて動く」の遅れは、対象の物ごとに覚える。
func _group_follow() -> void:
	var follow := _effect("マウスに合わせて動く")
	follow.properties.own_follow_02 = 1.0
	var group := _group(1)
	group.attached_effects = [follow]
	var shot := {"duration": 2.0, "layer_order": "free", "tracks": [group, _portrait("a", 2, "red.png", 660, 540),
		_portrait("b", 3, "red.png", 1260, 540)]}
	var store := {}
	var positions := []
	for clock: float in [10.0, 11.0]:
		var collector := ScriptInput.Collector.new()
		collector.move(Vector2.ZERO, true)
		collector.tick(clock)
		for entry: Dictionary in store.values():
			entry.used = false
		ScriptInput.use(collector.peek(), store)
		positions = Cuts.sample(shot, 0.5).portraits.map(func(frame: Dictionary) -> float: return float(frame.pose.x))
		ScriptInput.use({})
	_check(store.size() == 2, "覚えは物ごと %s" % [store.keys()])
	# マウスは画面の中央。左右の物はそれぞれ自分のずれ（+300 と -300）の 95% だけ中央へ寄る。
	_check(positions.size() == 2 and absf(positions[0] - 945.0) < 2.0 and absf(positions[1] - 975.0) < 2.0,
		"2つ目の物も自分のずれで追う %s" % [positions])


func _composite_shot() -> Dictionary:
	var group := _group(1)
	group.attached_effects = [_effect("単色化")]
	group.attached_effects[0].filter_options = {"色": "ff0000", "輝度を保持する": false}
	var composite := {"id": "c", "kind": "image_composite", "layer": 2, "start": 0.0, "end": 2.0,
		"properties": {"x": 0.0, "y": 0.0, "layers": 0.0}}
	return {"duration": 2.0, "layer_order": "free", "tracks": [group, composite, _portrait("a", 3, "white.png", 960, 540)]}


func _group_composite_effects() -> void:
	var shot := _composite_shot()
	var names := func() -> Array:
		return Cuts.sample(shot, 0.5).compositions[0].filters.map(func(item: Dictionary) -> String: return item.filter_name)
	_check(names.call() == ["単色化"], "画像合成の物にもグループ制御の効果が掛かる %s" % [names.call()])
	shot.tracks[1].attached_effects = [_effect("ぼかし")]
	_check(names.call() == ["単色化"], "画像合成に付けた効果の扱いは変えない %s" % [names.call()])
	shot.tracks[0].attached_effects[0].enabled = false
	_check(names.call() == [], "無効にした効果は掛けない")


func _group_composite_pixels() -> void:
	var image := await _show(_composite_shot(), 0.5, {"white.png": _square(80, 80, Color.WHITE)})
	if image:
		_check(_pixel(image, Vector2i(960, 540), Color.RED), "画像合成の絵が実際に単色になる %s" % image.get_pixel(960, 540))
