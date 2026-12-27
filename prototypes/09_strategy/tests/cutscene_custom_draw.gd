# カスタムオブジェクト（AviUtl2 の 集中線・星・雪・雨・扇型・多角形・雲・水面・レンズフレア・フレア・カウンター・
# ランダム小物配置・ライン(移動軌跡)）を確かめる。
# 置き場所の並び（instances）と、再生用と編集下見の Canvas で実際に描いた画素を見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Custom := preload("res://scripts/strategy/cutscene_custom_objects.gd")
const CustomDraw := preload("res://scripts/strategy/cutscene_custom_draw.gd")
const Wave := preload("res://scripts/strategy/cutscene_custom_wave.gd")

var passed := 0
var failed := 0
var canvas: Control
var background := Color.BLACK
var tone := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	tone = _tone_file()
	_layouts()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show({"duration": 2.0, "tracks": []})
		background = (await _read([Vector2(960, 540)]))[0]
		await _pixels(label)
		canvas.queue_free()
		await process_frame
	_finish()


# 1 秒の 440 Hz の音（振幅 0.8、16 ビット・1ch・44100 Hz の WAV）。
func _tone_file() -> String:
	var folder := "user://custom-wave-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var rate := 44100
	var pcm := PackedByteArray()
	pcm.resize(rate * 2)
	for i in rate:
		pcm.encode_s16(i * 2, int(sin(TAU * 440.0 * i / rate) * 0.8 * 32767.0))
	var file := FileAccess.open(folder.path_join("tone.wav"), FileAccess.WRITE)
	file.store_buffer("RIFF".to_ascii_buffer())
	file.store_32(36 + pcm.size())
	file.store_buffer("WAVEfmt ".to_ascii_buffer())
	file.store_32(16)
	file.store_16(1)
	file.store_16(1)
	file.store_32(rate)
	file.store_32(rate * 2)
	file.store_16(2)
	file.store_16(16)
	file.store_buffer("data".to_ascii_buffer())
	file.store_32(pcm.size())
	file.store_buffer(pcm)
	file.close()
	return folder.path_join("tone.wav")


func _track(type: String, properties := {}, options := {}) -> Dictionary:
	var track := {"id": type, "kind": Cuts.FRAME_CLIP, "layer": 1, "start": 0.0, "end": 2.0, "frame_source": {"type": type}}
	Custom.initialize(track)
	track.properties.merge(properties, true)
	track.frame_source.options.merge(options, true)
	return track


func _item(track: Dictionary, at := 0.5) -> Dictionary:
	var shot := {"duration": 2.0, "tracks": [track]}
	_check(Cuts.validate(shot).is_empty(), "作品の検証 %s" % Cuts.validate(shot))
	var frames: Array = Cuts.sample(shot, at, false).portraits
	if frames.is_empty():
		return {}
	for item: Dictionary in frames[0].pose.get("object_effects", []):
		if item.get("filter_name") == CustomDraw.TITLE:
			return item
	return {}


func _layouts() -> void:
	# 雪：個数だけ置き、奥の粒ほど小さい。同じ時刻は同じ並び、時刻が進むと下へ動く。
	var snow := _item(_track("custom_snow", {"custom_snow_count": 50.0}))
	_check(not snow.is_empty(), "雪の配置の段がある")
	var spots := CustomDraw.instances(snow, Rect2(-10, -10, 20, 20))
	_check(spots.size() == 50, "雪は個数だけ置く %d" % spots.size())
	_check(float(spots[0].zoom) > float(spots[49].zoom), "奥の粒ほど小さい")
	var later := CustomDraw.instances(_item(_track("custom_snow", {"custom_snow_count": 50.0}), 0.6), Rect2(-10, -10, 20, 20))
	var again := CustomDraw.instances(_item(_track("custom_snow", {"custom_snow_count": 50.0})), Rect2(-10, -10, 20, 20))
	_check(again[3].at == spots[3].at, "同じ時刻は同じ並び")
	_check(later[3].at.y > spots[3].at.y or later[3].at.y < spots[3].at.y - 500.0, "時刻が進むと下へ動く（下まで行けば上から出直す）")
	# 雨：方向を付けると斜めに傾く。
	var rain := CustomDraw.instances(_item(_track("custom_rain", {"custom_rain_count": 20.0, "custom_rain_spread": 0.0})),
		Rect2(-1, -50, 2, 100))
	_check(rain.size() == 20 and float(rain[0].angle) != 0.0, "雨は斜めに傾く %s" % rain[0].angle)
	var straight := CustomDraw.instances(_item(_track("custom_rain", {"custom_rain_count": 20.0, "custom_rain_spread": 0.0,
		"custom_rain_direction": 0.0})), Rect2(-1, -50, 2, 100))
	_check(absf(absf(float(straight[0].angle)) - 180.0) < 0.01, "方向 0 の雨はまっすぐ落ちる %s" % straight[0].angle)
	# 星：奥から手前へ。フェードインの間は薄い。
	var stars := CustomDraw.instances(_item(_track("custom_stars", {"custom_stars_count": 100.0})), Rect2(-15, -15, 30, 30))
	_check(stars.size() == 100, "星は個数だけ置く")
	_check(stars.any(func(s: Dictionary) -> bool: return float(s.alpha) < 1.0), "出始めと消え際の星は薄い")
	_check(stars.all(func(s: Dictionary) -> bool: return float(s.at.z) >= -512.0 and float(s.at.z) <= 20 * 1024.0), "星は奥行きの範囲内")
	# カウンター：表示形式ごとの文字。
	_check(CustomDraw.counter_text(5.4, 0.0, 0) == "5", "標準 %s" % CustomDraw.counter_text(5.4, 0.0, 0))
	_check(CustomDraw.counter_text(7.0, 0.0, 2) == "007", "桁揃え(3桁)")
	_check(CustomDraw.counter_text(-2.0, 0.0, 2) == "-01", "負の数の桁揃え（C と同じく符号も桁に数える）")
	_check(CustomDraw.counter_text(125.5, 0.0, 4) == "02:05", "時間(分秒) %s" % CustomDraw.counter_text(125.5, 0.0, 4))
	_check(CustomDraw.counter_text(125.25, 0.0, 5) == "02:05.25", "時間(分秒ミリ) %s" % CustomDraw.counter_text(125.25, 0.0, 5))
	_check(CustomDraw.counter_text(3725.0, 0.0, 6) == "01:02:05", "時間(時分秒) %s" % CustomDraw.counter_text(3725.0, 0.0, 6))
	# カウンターは文字の物として、その時刻の数を描く。
	var counter := _track("custom_counter", {"custom_counter_start": 10.0, "custom_counter_speed": 2.0})
	var texts: Array = Cuts.sample({"duration": 2.0, "tracks": [counter]}, 1.5, false).texts
	_check(texts.size() == 1 and texts[0].pose.text == "13", "カウンターは文字で描く %s" % (texts[0].pose.text if not texts.is_empty() else ""))
	# ランダム小物配置：数だけ置く。立方体は面で、裏の面は描かない。
	var debris := CustomDraw.instances(_item(_track("custom_debris", {"custom_debris_count": 30.0})), Rect2(-10, -10, 20, 20))
	_check(debris.size() == 31, "ランダム小物配置は数（＋1）だけ置く %d" % debris.size())
	var cubes := CustomDraw.instances(_item(_track("custom_debris", {"custom_debris_count": 3.0}, {"形状": "立方体"})), Rect2(-0.5, -0.5, 1, 1))
	_check(cubes.size() == 4 and (cubes[0].faces as Array).size() == 6 and bool(cubes[0].cull), "立方体は6面で裏を描かない")
	# 音声波形表示：波形は列ごとの一番大きな振れ。スペクトラムは 440 Hz の所が一番大きい。読めない音は空。
	var wave := Wave.levels(tone, 0.5, 16, false)
	_check(wave.size() == 16 and Array(wave).all(func(v: float) -> bool: return absf(v - 0.8) < 0.02), "波形の振れは 0.8 %s" % wave)
	var bands := Wave.levels(tone, 0.5, 32, true)
	var loudest := 0
	for i in bands.size():
		if bands[i] > bands[loudest]:
			loudest = i
	var low := 40.0 * pow(16000.0 / 40.0, float(loudest) / 32.0)
	var high := 40.0 * pow(16000.0 / 40.0, float(loudest + 1) / 32.0)
	_check(low <= 470.0 and high >= 410.0, "スペクトラムは 440 Hz が一番大きい %d %.0f〜%.0f" % [loudest, low, high])
	_check(Wave.levels("user://無い.wav", 0.5, 8, false).is_empty(), "読めない音は空")
	_check(Array(Wave.levels(tone, 0.0, 8, false)).all(func(v: float) -> bool: return v == 0.0), "始まる前は音が無い")
	# 集中線：画面の角まで届くよう広げる。
	var rays := CustomDraw.instances(_item(_track("custom_rays")), Rect2(-540, -540, 1080, 1080))
	_check(rays.size() == 1 and float(rays[0].zoom) > 1.0, "集中線は画面の角まで広げる %s" % rays[0].zoom)


func _pixels(label: String) -> void:
	# 雪：画面のあちこちに白い粒が出る。
	_show({"duration": 2.0, "tracks": [_track("custom_snow", {"custom_snow_size": 30.0})]})
	var grid := []
	for gy in 54:
		for gx in 96:
			grid.append(Vector2(10 + gx * 20, 10 + gy * 20))
	var got: Array = await _read(grid)
	var lit := got.filter(func(c: Color) -> bool: return c.r > background.r + 0.15).size()
	_check(lit > 40, "%s：雪の粒が画面に出る %d" % [label, lit])
	# 雨も画面に出る。
	_show({"duration": 2.0, "tracks": [_track("custom_rain")]})
	got = await _read(grid)
	var drops := got.filter(func(c: Color) -> bool: return c.r > background.r + 0.04).size()
	_check(drops > 20, "%s：雨が画面に出る %d" % [label, drops])
	# 星も出る（色は青白い）。
	_show({"duration": 2.0, "tracks": [_track("custom_stars")]})
	got = await _read(grid)
	var stars := got.filter(func(c: Color) -> bool: return c.b > background.b + 0.1).size()
	_check(stars > 10, "%s：星が画面に出る %d" % [label, stars])
	# 集中線：中心の円（中心幅）の内側は描かず、外側に線がある。
	_show({"duration": 2.0, "tracks": [_track("custom_rays", {"custom_rays_density": 100.0})]})
	var ring := []
	for k in 36:
		var a := TAU * k / 36.0
		ring.append(Vector2(960, 540) + Vector2(cos(a) * 900.0, sin(a) * 500.0))
	got = await _read([Vector2(960, 540)] + ring)
	_check(absf(got[0].r - background.r) < 0.05, "%s：集中線の中心は空いている %s" % [label, got[0]])
	var lines: int = got.slice(1).filter(func(c: Color) -> bool: return c.r > background.r + 0.2).size()
	_check(lines > 3, "%s：集中線の外側に線がある %d" % [label, lines])
	# 扇型：中心角 270 は上の 90 度が欠ける。360 なら丸ごと、0 なら何も描かない。
	_show({"duration": 2.0, "tracks": [_track("custom_sector", {"custom_sector_size": 400.0})]})
	got = await _read([Vector2(960, 420), Vector2(960, 660), Vector2(840, 540), Vector2(1080, 540)])
	_check(absf(got[0].r - background.r) < 0.05, "%s：扇型の欠けた所は描かない %s" % [label, got[0]])
	_check(got.slice(1).all(func(c: Color) -> bool: return c.r > 0.9), "%s：扇型の残りは描く %s" % [label, got.slice(1)])
	_show({"duration": 2.0, "tracks": [_track("custom_sector", {"custom_sector_size": 400.0, "custom_sector_angle": 360.0})]})
	got = await _read([Vector2(960, 420)])
	_check(got[0].r > 0.9, "%s：中心角 360 は丸ごと %s" % [label, got[0]])
	_show({"duration": 2.0, "tracks": [_track("custom_sector", {"custom_sector_size": 400.0, "custom_sector_angle": 0.0})]})
	got = await _read([Vector2(960, 660)])
	_check(absf(got[0].r - background.r) < 0.05, "%s：中心角 0 は描かない %s" % [label, got[0]])
	# 多角形：座標の点が頂点数より少なければ、点のいちばん遠い距離の正多角形になる（頂点数が効く）。
	var six := CustomDraw.polygon_points({"custom_polygon_count": 6.0, "custom_polygon_size": 0.0}, {"座標": "0,-150,130,75,-130,75"})
	_check(six.size() == 6 and absf(six[0].length() - 150.0) < 0.5, "%s：多角形の頂点数 %s" % [label, six])
	var three := CustomDraw.polygon_points({"custom_polygon_count": 3.0, "custom_polygon_size": 0.0}, {"座標": "0,-150,130,75,-130,75"})
	_check(three == PackedVector2Array([Vector2(0, -150), Vector2(130, 75), Vector2(-130, 75)]), "%s：多角形は座標の点をそのまま使う" % label)
	# 多角形：固定サイズ 400 の三角形は線だけ。簡易塗り潰しで中も塗る。繰り返し 2 なら逆さの三角形も重なる。
	var triangle := {"custom_polygon_size": 400.0}
	_show({"duration": 2.0, "tracks": [_track("custom_polygon", triangle)]})
	got = await _read([Vector2(960, 346), Vector2(960, 560), Vector2(960, 740)])
	_check(got[0].r > 0.9, "%s：三角形の上の頂点 %s" % [label, got[0]])
	_check(absf(got[1].r - background.r) < 0.05 and absf(got[2].r - background.r) < 0.05, "%s：三角形の中と下は空き %s" % [label, got])
	_show({"duration": 2.0, "tracks": [_track("custom_polygon", triangle, {"簡易塗り潰し": true})]})
	got = await _read([Vector2(960, 560)])
	_check(got[0].r > 0.9, "%s：簡易塗り潰しで中も塗る %s" % [label, got[0]])
	var twice := triangle.duplicate()
	twice.custom_polygon_repeat = 2.0
	_show({"duration": 2.0, "tracks": [_track("custom_polygon", twice)]})
	got = await _read([Vector2(960, 734)])
	_check(got[0].r > 0.9, "%s：繰り返しで逆さの三角形が重なる %s" % [label, got[0]])
	# 雲は画面の上（空）に、水面は画面の下（地面）に出る。
	var top := []
	var low := []
	for gx in 24:
		for gy in 5:
			top.append(Vector2(40 + gx * 80, 20 + gy * 40))
			low.append(Vector2(40 + gx * 80, 860 + gy * 40))
	_show({"duration": 2.0, "tracks": [_track("custom_cloud")]})
	got = await _read(top + low)
	var sky := got.slice(0, top.size()).filter(func(c: Color) -> bool: return c.r > background.r + 0.1).size()
	var ground := got.slice(top.size()).filter(func(c: Color) -> bool: return c.r > background.r + 0.1).size()
	_check(sky > 10 and ground == 0, "%s：雲は空に出る %d %d" % [label, sky, ground])
	_show({"duration": 2.0, "tracks": [_track("custom_water")]})
	got = await _read(top + low)
	sky = got.slice(0, top.size()).filter(func(c: Color) -> bool: return c.b > background.b + 0.1).size()
	ground = got.slice(top.size()).filter(func(c: Color) -> bool: return c.b > background.b + 0.1).size()
	_check(ground > 30 and sky == 0, "%s：水面は地面に出る %d %d" % [label, ground, sky])
	# レンズフレア：中心が明るく、方向（右下）に沿って光輪が並ぶ。逆の向き（左上の遠く）には何も無い。
	_show({"duration": 2.0, "tracks": [_track("custom_lens")]})
	var along := []
	for k in 12:
		along.append(Vector2(960, 540) + Vector2(350, 300) * (0.3 + k * 0.15))
	got = await _read([Vector2(960, 540), Vector2(960, 540) - Vector2(350, 300) * 1.4] + along)
	_check(got[0].r > 0.9, "%s：レンズフレアの中心は明るい %s" % [label, got[0]])
	_check(absf(got[1].r - background.r) < 0.08, "%s：方向の逆の遠くは暗い %s" % [label, got[1]])
	var halos: int = got.slice(2).filter(func(c: Color) -> bool: return c.r > background.r + 0.05).size()
	_check(halos >= 3, "%s：方向に沿って光輪が並ぶ %d" % [label, halos])
	# フレア：中心が明るく、横に長い水平光芒が出る。縦には伸びない。
	_show({"duration": 2.0, "tracks": [_track("custom_flare")]})
	got = await _read([Vector2(960, 540), Vector2(1500, 540), Vector2(420, 540), Vector2(960, 900)])
	_check(got[0].b > 0.9, "%s：フレアの中心は明るい %s" % [label, got[0]])
	_check(got[1].b > background.b + 0.05 and got[2].b > background.b + 0.05, "%s：水平光芒が横に伸びる %s" % [label, got])
	# 中心の丸い光は縦にも少し届く（透過を1回だけ掛けて重ねるので、薄い所も消えない）。縦の明るさは横の光芒より十分弱い。
	_check(got[3].b - background.b < (got[1].b - background.b) * 0.5, "%s：縦には伸びない %s" % [label, got[3]])
	_show({"duration": 2.0, "tracks": [_track("custom_flare", {"custom_flare_horizontal": 0.0})]})
	got = await _read([Vector2(1500, 540)])
	_check(absf(got[0].b - background.b) < 0.05, "%s：水平光芒 0 なら横に伸びない %s" % [label, got[0]])
	# ランダム小物配置：画面のあちこちに小物が出る。
	_show({"duration": 2.0, "tracks": [_track("custom_debris", {"custom_debris_size": 60.0})]})
	got = await _read(grid)
	var bits := got.filter(func(c: Color) -> bool: return c.r > background.r + 0.15).size()
	_check(bits > 20, "%s：ランダム小物配置の小物が出る %d" % [label, bits])
	_show({"duration": 2.0, "tracks": [_track("custom_debris", {"custom_debris_size": 60.0}, {"形状": "立方体"})]})
	got = await _read(grid)
	bits = got.filter(func(c: Color) -> bool: return c.r > background.r + 0.15).size()
	_check(bits > 20, "%s：立方体の小物が出る %d" % [label, bits])
	# ライン(移動軌跡)：通った道に線が残り、まだ通っていない所には無い。今の位置に先端の形がある。
	var path := _track("custom_trail")
	path.keys = {"x": [[0.0, 300.0], [2.0, 1700.0]], "y": [[0.0, 540.0], [2.0, 540.0]]}
	_show({"duration": 2.0, "tracks": [path]}, 1.0)
	got = await _read([Vector2(500, 540), Vector2(800, 540), Vector2(1400, 540), Vector2(1015, 540)])
	_check(got[0].r > 0.8 and got[1].r > 0.8, "%s：通った道に線がある %s" % [label, got.slice(0, 2)])
	_check(absf(got[2].r - background.r) < 0.05, "%s：まだ通っていない所には無い %s" % [label, got[2]])
	_check(got[3].r > 0.8, "%s：先端の形が進む向きの先にある %s" % [label, got[3]])
	# 音声波形表示：800×400 の真ん中から上下へ、振れ 0.8 の高さ（上下 160）の棒を 16 本描く。
	_show({"duration": 2.0, "tracks": [_track("custom_wave", {"custom_wave_res_x": 16.0}, {"ファイル": tone})]})
	got = await _read([Vector2(960, 540), Vector2(700, 400), Vector2(960, 360), Vector2(1400, 540)])
	_check(got[0].r > 0.9 and got[1].r > 0.9, "%s：音声波形の棒 %s" % [label, got.slice(0, 2)])
	_check(absf(got[2].r - background.r) < 0.05 and absf(got[3].r - background.r) < 0.05, "%s：棒の外は描かない %s" % [label, got.slice(2)])
	_show({"duration": 2.0, "tracks": [_track("custom_wave")]})
	got = await _read([Vector2(960, 540)])
	_check(absf(got[0].r - background.r) < 0.05, "%s：ファイルが無ければ何も描かない %s" % [label, got[0]])
	# 個数を減らすと粒が減る。
	_show({"duration": 2.0, "tracks": [_track("custom_snow", {"custom_snow_size": 30.0, "custom_snow_count": 1.0})]})
	got = await _read(grid)
	var few := got.filter(func(c: Color) -> bool: return c.r > background.r + 0.15).size()
	_check(few < lit and few <= 6, "%s：1粒の雪は少ない %d" % [label, few])


func _show(shot: Dictionary, at := 0.5) -> void:
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(at)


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
