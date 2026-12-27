# パーティクル出力（AviUtl2 の物）を確かめる。
# 粒は毎コマ今の時刻から決まる（出る時刻・年齢・寿命・出力終了調整・透過と縮みの遅らせ）、乱数は AviUtl2 と同じしくみ、
# 図形の絵を粒の場所に並べて描き、元の図形そのものは描かない。再生用と編集下見の Canvas の両方の画素を見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Output := preload("res://scripts/strategy/cutscene_particle_output.gd")
const Draw := preload("res://scripts/strategy/cutscene_particle_output_draw.gd")

const RED := Color(1.0, 0.0, 0.0)
const TOLERANCE := 6

var passed := 0
var failed := 0
var canvas: Control


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_random()
	_timing()
	_shapes()
	_camera()
	_sampled()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		await _pixels(label)
		canvas.queue_free()
		await process_frame
	_finish()


# 乱数は AviUtl2 と同じ 64 ビットの混ぜ合わせ（期待値は同じ手順を Python で計算した値）。
func _random() -> void:
	var cases := [[0, 0, 0, 0.14401069283485413, 0.5676467418670654], [7, 30, 1, 0.08267471194267273, 0.6164072155952454],
		[0xBEEF, 5, 123, 0.17131850123405457, 0.7717670202255249], [1234, 0, 9999, 0.4722652733325958, 0.21960650384426117]]
	var rounder := PackedFloat32Array([0.0])
	for c: Array in cases:
		var h := Draw._next(Draw._seed(Draw.object_seed(c[0], c[1]), c[2]))
		var a := Draw._unit(h, rounder)
		h = Draw._next(h)
		var b := Draw._unit(h, rounder)
		_check(a == float(c[3]) and b == float(c[4]), "乱数 %s：%s %s（期待 %s %s）" % [c.slice(0, 3), a, b, c[3], c[4]])


func _item(values: Dictionary, age: float, length := 4.0, camera := false) -> Dictionary:
	var output := Output.create(camera)
	output.values.merge(values, true)
	return Draw.placement(output, age, length, 60.0, 0, 0)


# 1秒に2つ・下へ 100px/秒・拡散なし。粒 i は i/2 秒に出て、年齢 × 100 だけ下にある。
func _timing() -> void:
	var plain := {"出力頻度": 2.0, "出力速度": 100.0, "拡散角度": 0.0}
	var spots := Draw.particles(_item(plain, 1.25))
	_check(spots.size() == 3, "1.25秒の粒の数：%d" % spots.size())
	if spots.size() == 3:
		# 新しい粒から並ぶ（古い粒が上に重なる）。
		_about(spots[0].at.y, 25.0, "一番新しい粒の位置")
		_about(spots[2].at.y, 125.0, "一番古い粒の位置")
		_about(spots[1].at.x, 0.0, "出力方向0は真下")
	# 出力方向 90 は左（AviUtl2 と同じく角度を増やすと時計回り）。
	var left := Draw.particles(_item(plain.merged({"出力方向": 90.0}, true), 0.5))
	_check(left.size() == 2 and absf(left[1].at.x + 50.0) < 0.01 and absf(left[1].at.y) < 0.01, "出力方向90は左")
	# 生存時間 1 秒：1秒より古い粒は無い。
	_check(Draw.particles(_item(plain.merged({"生存時間": 1.0}, true), 3.2)).size() == 2, "生存時間で消える")
	# 出力終了調整 1 秒（長さ 2 秒）：1秒より後に出る粒は作らないが、出た粒は動き続ける。
	var ended := Draw.particles(_item(plain.merged({"出力終了調整": 1.0}, true), 1.9, 2.0))
	_check(ended.size() == 3 and absf(ended[0].at.y - 90.0) < 0.01, "出力終了調整：%d 個" % ended.size())
	# 重力：0.5 × 重力 × 年齢² だけ下がる。
	var fallen := Draw.particles(_item({"出力頻度": 1.0, "出力速度": 0.0, "拡散角度": 0.0, "重力": 200.0}, 1.0))
	_check(fallen.size() == 2 and absf(fallen[1].at.y - 100.0) < 0.01, "重力")
	# 出力頻度 0 なら何も出さない。
	_check(Draw.particles(_item({"出力頻度": 0.0}, 1.0)).is_empty(), "出力頻度0")
	# 透過速度：生存時間があると消え始めを遅らせ、寿命の終わりでちょうど透明になる。
	var fade := {"出力頻度": 1.0, "出力速度": 0.0, "生存時間": 2.0, "透過速度": 100.0}
	var early := Draw.particles(_item(fade, 0.5))
	_check(early.size() == 1 and is_equal_approx(float(early[0].alpha), 1.0), "消え始める前は不透明")
	var late := Draw.particles(_item(fade, 1.5))
	_check(late.size() == 2 and absf(float(late[1].alpha) - 0.5) < 0.01, "寿命の半秒前は半分")
	# 拡大速度：生存時間があると縮み始めを遅らせる。
	var shrink := Draw.particles(_item({"出力頻度": 1.0, "出力速度": 0.0, "生存時間": 2.0, "拡大速度": -100.0}, 1.5))
	_check(shrink.size() == 2 and absf((shrink[1].x as Vector2).length() - 0.5) < 0.01, "縮み始めを遅らせる")
	# 10000 個より多い古い番号は見ない。
	var many := Draw.particles(_item({"出力頻度": 5000.0, "出力速度": 0.0}, 3.0))
	_check(many.size() == Draw.MAX_SCAN, "見る粒は10000個まで：%d" % many.size())


# 拡散は乱数で散らし、回転は回転角＋回転速度×360×年齢（度）。
func _shapes() -> void:
	var spread := Draw.particles(_item({"出力頻度": 20.0, "出力速度": 100.0, "拡散角度": 360.0}, 1.0))
	var angles := {}
	for spot: Dictionary in spread:
		angles[snappedf(atan2(spot.at.y, spot.at.x), 0.1)] = true
	_check(angles.size() > 10, "拡散で向きが散る：%d" % angles.size())
	var again := Draw.particles(_item({"出力頻度": 20.0, "出力速度": 100.0, "拡散角度": 360.0}, 1.0))
	_check(again.size() == spread.size() and again[5].at == spread[5].at, "同じ時刻なら同じ並び")
	var turn := Draw.particles(_item({"出力頻度": 1.0, "出力速度": 0.0, "回転角": 30.0, "回転速度": 0.25}, 1.0))
	_check(turn.size() == 2 and absf(rad_to_deg((turn[1].x as Vector2).angle()) - 120.0) < 0.01, "回転")
	var heading := Draw.particles(_item({"出力頻度": 1.0, "出力速度": 10.0, "拡散角度": 0.0, "出力方向": 90.0,
		"回転角の基準を出力方向にする": true}, 1.0))
	_check(heading.size() == 2 and absf(rad_to_deg((heading[1].x as Vector2).angle()) - 90.0) < 0.01, "回転角の基準を出力方向にする")
	var random := Draw.particles(_item({"出力頻度": 10.0, "出力速度": 0.0, "回転速度": 1.0, "3Dランダム回転": true}, 1.0))
	var looks := {}
	for spot: Dictionary in random:
		looks[snappedf((spot.x as Vector2).x, 0.01)] = true
	_check(looks.size() > 3, "3Dランダム回転で向きが散る")


# カメラ制御：出力方向は (X, Y, Z) の向き、拡散は円すいの中。
func _camera() -> void:
	var straight := Draw.particles(_item({"出力頻度": 1.0, "出力速度": 100.0, "拡散角度": 0.0,
		"出力方向X": 1000.0, "出力方向Y": 0.0, "出力方向Z": 0.0}, 1.0, 4.0, true))
	_check(straight.size() == 2 and (straight[1].at as Vector3).distance_to(Vector3(100.0, 0.0, 0.0)) < 0.01, "カメラ制御の出力方向")
	var cone := Draw.particles(_item({"出力頻度": 20.0, "出力速度": 100.0, "拡散角度": 60.0,
		"出力方向X": 0.0, "出力方向Y": 1000.0, "出力方向Z": 0.0}, 1.0, 4.0, true))
	var inside := true
	for spot: Dictionary in cone:
		var at: Vector3 = spot.at
		if at.length() > 0.01 and rad_to_deg(at.angle_to(Vector3.DOWN.abs())) > 30.01:
			inside = false
	_check(cone.size() == 21 and inside, "拡散は円すいの中")


func _track(values := {}, camera := false) -> Dictionary:
	var output := Output.create(camera)
	output.values.merge({"出力頻度": 2.0, "出力速度": 100.0, "拡散角度": 0.0, "サイズ": 20.0, "図形の種類": "四角形"}, true)
	output.values.merge(values, true)
	return {"id": "spray", "kind": "frame_clip", "layer": 1, "start": 0.0, "end": 4.0,
		"properties": {"x": 960.0, "y": 540.0, "scale": 1.0, "color": "#ff0000ff"}, "particle_output": output}


func _shot(track: Dictionary) -> Dictionary:
	return {"duration": 4.0, "layer_order": "free", "tracks": [track]}


# 採時は図形と配置の段を物に付ける。
func _sampled() -> void:
	var shot := _shot(_track({"合成モード": "加算"}))
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	var frames: Array = Cuts.sample(shot, 1.25, false).portraits
	_check(frames.size() == 1, "物が1つ")
	if frames.size() == 1:
		var frame: Dictionary = frames[0]
		_check(frame.get("figure", {}).get("type") == "四角形", "図形の種類")
		_check(frame.get("blend") == "add", "合成モードを物に掛ける")
		var effects: Array = frame.pose.get("object_effects", [])
		_check(not effects.is_empty() and effects[0].filter_name == Draw.TITLE, "配置の段が先頭")
		_about(frame.pose.get("figure_size"), 20.0, "図形のサイズ")


func _pixels(label: String) -> void:
	_show(_shot(_track()), 1.25)
	var seen := await _read([Vector2(960, 565), Vector2(960, 615), Vector2(960, 665), Vector2(960, 540), Vector2(960, 590)])
	_check(_near(seen[0], RED), "%s：新しい粒 %s" % [label, seen[0]])
	_check(_near(seen[1], RED), "%s：2つ目の粒 %s" % [label, seen[1]])
	_check(_near(seen[2], RED), "%s：古い粒 %s" % [label, seen[2]])
	_check(not _near(seen[3], RED), "%s：元の図形は描かない %s" % [label, seen[3]])
	_check(not _near(seen[4], RED), "%s：粒の間は空く %s" % [label, seen[4]])
	# 時刻を戻しても同じ絵。
	_show(_shot(_track()), 0.25)
	var back := await _read([Vector2(960, 565), Vector2(960, 615)])
	_check(_near(back[0], RED) and not _near(back[1], RED), "%s：戻しても今の時刻の粒だけ" % label)


func _show(shot: Dictionary, at: float) -> void:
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


func _near(got: Color, expected: Color, tolerance := TOLERANCE) -> bool:
	return absi(got.r8 - expected.r8) <= tolerance and absi(got.g8 - expected.g8) <= tolerance \
		and absi(got.b8 - expected.b8) <= tolerance


func _about(got: Variant, expected: float, label: String, tolerance := 0.01) -> void:
	_check((got is float or got is int) and absf(float(got) - expected) <= tolerance, "%s：%s（期待 %s）" % [label, got, expected])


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
