# スクリプト制御の obj.drawpoly（#2673 段階2c）を、計算（画面なし）と実際の画素で確かめる。
# 色の分かれた絵：左半分赤・右半分青の 200×100 の PNG を立ち絵として置く。Canvas と PreviewCanvas の両方で見る。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const PreviewCanvas := preload("res://scripts/strategy/cutscene_preview_canvas.gd")
const Filters := preload("res://scripts/strategy/cutscene_filter_objects.gd")
const Render := preload("res://scripts/strategy/cutscene_script_render.gd")

const TOLERANCE := 4
const RED := Color(1.0, 0.0, 0.0)
const BLUE := Color(0.0, 0.0, 1.0)
const STAGE_CENTER := Vector2(960.0, 540.0)

var passed := 0
var failed := 0
var folder := ""
var canvas: Control
var background := Color.BLACK
# 立ち絵の中心（舞台の画素）。実際に塗られた所から測る。
var middle := Vector2.ZERO


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	folder = "user://script-poly-%s" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var image := Image.create_empty(200, 100, false, Image.FORMAT_RGBA8)
	image.fill_rect(Rect2i(0, 0, 100, 100), RED)
	image.fill_rect(Rect2i(100, 0, 100, 100), BLUE)
	image.save_png(folder.path_join("halves.png"))
	_pure()
	for script: Script in [Canvas, PreviewCanvas]:
		var label := "再生" if script == Canvas else "下見"
		canvas = script.new()
		root.add_child(canvas)
		canvas.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_show("")
		background = (await _read([Vector2(1800, 60)]))[0]
		await _measure()
		await _cases(label)
		canvas.queue_free()
		await process_frame
	DirAccess.remove_absolute(folder.path_join("halves.png"))
	_finish()


# ---- 画面なしの計算 ----
func _poly(data: Array, corners: int, extra := {}) -> Dictionary:
	var op := {"op": "poly", "to": "frm", "form": 1, "n": corners, "count": 1, "stride": 5, "color": false,
		"uv_unit": "unit", "data": PackedFloat64Array(data), "alpha": 1.0, "sampler": "clamp", "culling": false, "w": 0.0, "h": 0.0}
	op.merge(extra, true)
	return op


func _count(batches: Array) -> int:
	var total := 0
	for batch: Dictionary in batches:
		total += batch.points.size() / 3
	return total


func _pure() -> void:
	var surface := Vector2(1920, 1080)
	var rect := Rect2(-100, -50, 200, 100)
	var flat := _poly([-50, -50, 0, 0, 0, 50, -50, 0, 1, 0, 50, 50, 0, 1, 1, -50, 50, 0, 0, 1], 4)
	_check(_count(Render.poly_batches([flat], Transform2D.IDENTITY, surface, rect, 0.0)) == 2, "奥行きが同じ四角は三角形2枚")
	var deep := _poly([-50, -50, 100, 0, 0, 50, -50, 100, 1, 0, 50, 50, 0, 1, 1, -50, 50, 0, 0, 1], 4)
	_check(_count(Render.poly_batches([deep], Transform2D.IDENTITY, surface, rect, 0.0)) == 128, "奥行きが違う四角は 8×8 に分ける")
	var tri := _poly([0, 0, 0, 0, 0, 100, 0, 0, 1, 0, 0, 100, 0, 0, 1], 3)
	_check(_count(Render.poly_batches([tri], Transform2D.IDENTITY, surface, rect, 0.0)) == 1, "奥行きが同じ三角は1枚")
	var tri_deep := _poly([0, 0, 0, 0, 0, 100, 0, 50, 1, 0, 0, 100, 0, 0, 1], 3)
	_check(_count(Render.poly_batches([tri_deep], Transform2D.IDENTITY, surface, rect, 0.0)) == 16, "奥行きが違う三角は 4 段に分ける")
	var behind := _poly([-50, -50, -2000, 0, 0, 50, -50, 0, 1, 0, 50, 50, 0, 1, 1, -50, 50, 0, 0, 1], 4)
	_check(Render.poly_batches([behind], Transform2D.IDENTITY, surface, rect, 0.0).is_empty(), "カメラの後ろの頂点を含む面は描かない")
	var back := _poly([-50, -50, 0, 0, 0, -50, 50, 0, 0, 1, 50, 50, 0, 1, 1, 50, -50, 0, 1, 0], 4, {"culling": true})
	_check(Render.poly_batches([back], Transform2D.IDENTITY, surface, rect, 0.0).is_empty(), "裏面は culling で描かない")
	back.culling = false
	_check(_count(Render.poly_batches([back], Transform2D.IDENTITY, surface, rect, 0.0)) == 2, "culling が偽なら裏面も描く")
	var solid := _poly([-50, -50, 0, 0.5, 0, 0, 0.5, 50, -50, 0, 0.5, 0, 0, 0.5, 50, 50, 0, 0.5, 0, 0, 0.5, -50, 50, 0, 0.5, 0, 0, 0.5],
		4, {"color": true, "stride": 7, "alpha": 1.0})
	var colored := Render.poly_batches([solid], Transform2D.IDENTITY, surface, rect, 0.0)
	_check(colored.size() == 1 and colored[0].solid and absf(colored[0].colors[0].r - 1.0) < 1e-6
		and absf(colored[0].colors[0].a - 0.5) < 1e-6, "色の形は透明度を掛けない色に直す")
	var many := []
	for i in 20000:
		many.append(flat)
	_check(_count(Render.poly_batches(many, Transform2D.IDENTITY, surface, rect, 0.0)) == 40000, "束の三角形の数（上限は Lua 側の四角 16384）")
	# 奥行きの違う四角形（1つで 128 三角形に分かれる）を 16384 個渡しても、分けた後の合計は上限内に収まる
	var tilted_quad := [-50, -50, 0, 0, 0, 50, -50, 100, 1, 0, 50, 50, 100, 1, 1, -50, 50, 0, 0, 1]
	var tilted_data := []
	for i in 16384:
		tilted_data.append_array(tilted_quad)
	var heavy := _poly(tilted_data, 4, {"count": 16384})
	var started := Time.get_ticks_msec()
	var heavy_count := _count(Render.poly_batches([heavy], Transform2D.IDENTITY, surface, rect, 0.0))
	_check(heavy_count > 0 and heavy_count <= Render.TRIANGLE_LIMIT,
		"分けた後の三角形は上限 %d 以内（%d 個、%d ms）" % [Render.TRIANGLE_LIMIT, heavy_count, Time.get_ticks_msec() - started])
	var scaled := Render.project(Vector3(50.0, -50.0, 1024.0), Transform2D(0.0, Vector2.ONE, 0.0, Vector2(100, 100)), Vector2(960, 540), 1024.0)
	_check(scaled.is_equal_approx(Vector2(960, 540) + (Vector2(150, 50) - Vector2(960, 540)) * 0.5), "遠近で舞台の中心へ寄る")


# ---- 画素 ----
func _track(source: String) -> Dictionary:
	var script := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(script, "スクリプト制御")
	script.filter_options["スクリプト"] = source
	return {"id": "p", "kind": "portrait", "start": 0.0, "end": 2.0, "source": folder.path_join("halves.png"),
		"properties": {"x": 760.0, "y": 640.0, "scale": 1.0}, "attached_effects": [script]}


func _show(source: String) -> void:
	var shot := {"duration": 2.0, "tracks": [_track(source)] if not source.is_empty() else []}
	var problem := Cuts.validate(shot)
	_check(problem.is_empty(), "作品の検証: " + problem)
	canvas.present(shot)
	canvas.seek(0.5)


# 立ち絵を obj.draw() で描いて、塗られた範囲の中心を測る。
func _measure() -> void:
	_show("obj.draw()")
	for i in 3:
		await process_frame
		await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var low := Vector2(1e9, 1e9)
	var high := Vector2(-1e9, -1e9)
	for y in range(300, 800, 2):
		for x in range(400, 1100, 2):
			var pixel := image.get_pixelv(Vector2i((transform * Vector2(x, y)).round()))
			if not _near(pixel, background, 2):
				low = low.min(Vector2(x, y))
				high = high.max(Vector2(x, y))
	middle = ((low + high) * 0.5).round()
	_check(absf(high.x - low.x - 198.0) <= 6.0 and absf(high.y - low.y - 98.0) <= 6.0, "立ち絵は 200×100 %s %s" % [low, high])


func _at(dx: float, dy: float) -> Vector2:
	return middle + Vector2(dx, dy)


func _cases(label: String) -> void:
	var got: Array = []
	# 1：既定の UV（画像全体）。左半分が赤、右半分が青の 100×100。
	_show("obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0)")
	got = await _read([_at(-30, 0), _at(30, 0), _at(-70, 0), _at(70, 0), _at(0, -70), _at(0, 70)])
	_check(_near(got[0], RED) and _near(got[1], BLUE) and _empty(got[2]) and _empty(got[3]) and _empty(got[4]) and _empty(got[5]),
		"%s 引数で1枚、中心に 100×100" % label)
	# 2：UV で左半分だけ。
	_show("obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, 0,0, 100,0, 100,100, 0,100)")
	got = await _read([_at(-40, -40), _at(40, 40), _at(40, -40), _at(-40, 40)])
	_check(_near(got[0], RED) and _near(got[1], RED) and _near(got[2], RED) and _near(got[3], RED), "%s UV で左半分だけ" % label)
	# 3：色の形。絵の色を使わない。
	_show("obj.drawpoly({{-50,-50,0,1,0,0,1},{50,-50,0,1,0,0,1},{50,50,0,1,0,0,1},{-50,50,0,1,0,0,1}}, 4)")
	got = await _read([_at(-30, 0), _at(30, 0), _at(70, 0)])
	_check(_near(got[0], RED) and _near(got[1], RED) and _empty(got[2]), "%s 色の形は赤い四角" % label)
	# 3b：頂点ごとの色（左が赤、右が青）が混ざる。
	_show("obj.drawpoly({{-50,-50,0,1,0,0,1},{50,-50,0,0,0,1,1},{50,50,0,0,0,1,1},{-50,50,0,1,0,0,1}}, 4)")
	got = await _read([_at(-45, 0), _at(45, 0), _at(0, 0)])
	_check(got[0].r > 0.8 and got[0].b < 0.2 and got[1].b > 0.8 and got[1].r < 0.2 and got[2].r > 0.3 and got[2].b > 0.3,
		"%s 頂点ごとの色が混ざる" % label)
	# 4：三角形。
	_show("obj.drawpoly({{-50,-50,0,0,0},{50,-50,0,1,0},{-50,50,0,0,1}}, 3)")
	got = await _read([_at(-30, -30), _at(30, 30), _at(-30, 30), _at(30, -30)])
	_check(not _empty(got[0]) and _empty(got[1]) and not _empty(got[2]) and not _empty(got[3]),
		"%s 三角形の内側は塗られ、斜めの辺の外は空" % label)
	# 5：4点とも z=1024：半分の大きさで、舞台の中心へ寄る。
	_show("obj.drawpoly(-50,-50,1024, 50,-50,1024, 50,50,1024, -50,50,1024)")
	var half := STAGE_CENTER + (middle - STAGE_CENTER) * 0.5
	got = await _read([half + Vector2(-15, 0), half + Vector2(15, 0), half + Vector2(-35, 0), half + Vector2(0, 35), middle + Vector2(-30, 0)])
	_check(_near(got[0], RED) and _near(got[1], BLUE) and _empty(got[2]) and _empty(got[3]) and _empty(got[4]), "%s z=1024 で半分になり中心へ寄る" % label)
	# 6：左が手前（z=0）、右が奥（z=1024）の台形。UV の中心（左右の境）は、遠近を含んだ位置に来る。
	_show("obj.drawpoly(-50,-50,0, 50,-50,1024, 50,50,1024, -50,50,0)")
	var seam := STAGE_CENTER.x + (middle.x - STAGE_CENTER.x) * 2.0 / 3.0
	var row := STAGE_CENTER.y + (middle.y - STAGE_CENTER.y) * 2.0 / 3.0
	got = await _read([Vector2(seam - 8, row), Vector2(seam + 8, row), _at(-45, 0), _at(-45, 45), Vector2(STAGE_CENTER.x + (middle.x + 45 - STAGE_CENTER.x) * 0.5, row + 60)])
	_check(_near(got[0], RED) and _near(got[1], BLUE), "%s 格子で分けて UV の境が遠近の位置 %s %s" % [label, got[0].to_html(false), got[1].to_html(false)])
	_check(not _empty(got[2]) and not _empty(got[3]), "%s 手前の辺は端まで塗られる" % label)
	_check(_empty(got[4]), "%s 奥の辺の外は空" % label)
	# 7：裏面。時計回り（画面で 左上→右上→右下）は表、反時計回りは裏。
	_show("obj.setoption('culling',1); obj.drawpoly(-50,-50,0, -50,50,0, 50,50,0, 50,-50,0)")
	got = await _read([_at(0, 0)])
	_check(_empty(got[0]), "%s culling で反時計回りは描かれない" % label)
	_show("obj.setoption('culling',1); obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0)")
	got = await _read([_at(-30, 0)])
	_check(_near(got[0], RED), "%s culling でも時計回りは描かれる" % label)
	_show("obj.drawpoly(-50,-50,0, -50,50,0, 50,50,0, 50,-50,0)")
	got = await _read([_at(-30, 0)])
	_check(not _empty(got[0]), "%s culling が無ければ反時計回りも描かれる" % label)
	# 8：サンプラー。UV を 0〜400（画像の幅の2倍）にする。
	var uv := "0,0, 400,0, 400,100, 0,100"
	_show("obj.setoption('sampler','loop'); obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, %s)" % uv)
	got = await _read([_at(-40, 0), _at(-15, 0), _at(10, 0), _at(35, 0)])
	_check(_near(got[0], RED) and _near(got[1], BLUE) and _near(got[2], RED) and _near(got[3], BLUE), "%s loop は右半分にもくり返す" % label)
	_show("obj.setoption('sampler','clamp'); obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, %s)" % uv)
	got = await _read([_at(-40, 0), _at(-15, 0), _at(10, 0), _at(35, 0)])
	_check(_near(got[0], RED) and _near(got[1], BLUE) and _near(got[2], BLUE) and _near(got[3], BLUE), "%s clamp は外側が端の色" % label)
	_show("obj.setoption('sampler','clip'); obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, %s)" % uv)
	got = await _read([_at(-40, 0), _at(-15, 0), _at(10, 0), _at(35, 0)])
	_check(_near(got[0], RED) and _near(got[1], BLUE) and _empty(got[2]) and _empty(got[3]), "%s clip は外側が透明" % label)
	_show("obj.setoption('sampler','mirror'); obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, %s)" % uv)
	got = await _read([_at(-40, 0), _at(-15, 0), _at(10, 0), _at(35, 0)])
	_check(_near(got[0], RED) and _near(got[1], BLUE) and _near(got[2], BLUE) and _near(got[3], RED), "%s mirror は折り返す" % label)
	_show("obj.setoption('sampler','dot'); obj.drawpoly(-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, %s)" % uv)
	got = await _read([_at(-40, 0), _at(10, 0)])
	_check(_near(got[0], RED) and _empty(got[1]), "%s dot は外側が透明" % label)
	# 9：四角形 20000 個。落ちずに描く。四角形の表の1行は「位置×4 → UV×4」の並び（AviUtl2 の説明書）。
	_show("local q = {}\nlocal r = {-50,-50,0, 50,-50,0, 50,50,0, -50,50,0, 0,0, 100,0, 100,100, 0,100}\nfor i = 1, 20000 do q[i] = r end\nobj.drawpoly(q)")
	got = await _read([_at(-30, 0), _at(30, 0)])
	_check(_near(got[0], RED) and not _empty(got[1]), "%s 四角形 20000 個でも落ちない" % label)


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
