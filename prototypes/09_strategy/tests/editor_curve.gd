# TASK-039。カーブの保存形式と高さ、実ウィンドウでの編集と描画を検査する。
extends SceneTree

const MODEL := "res://scripts/editor/shape_curve.gd"
const WIDGET := "res://scripts/editor/curve_edit.gd"

var ok := 0
var ng := 0
var changes := 0


func check(label: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", label)
	else:
		ng += 1
		print("NG ", label, "　結果=", got, "　期待=", want)


func near(a: float, b: float) -> bool:
	return absf(a-b) < 0.00001


func positions(shape) -> Array[Vector2]:
	var result: Array[Vector2] = []
	for i in shape.curve.point_count:
		result.append(shape.curve.get_point_position(i))
	return result


func settle() -> void:
	for i in 3:
		await process_frame


func _initialize() -> void:
	await settle()
	check("カーブのデータがある", ResourceLoader.exists(MODEL), true)
	check("編集する窓がある", ResourceLoader.exists(WIDGET), true)
	if ResourceLoader.exists(MODEL) and ResourceLoader.exists(WIDGET):
		var model = load(MODEL)
		test_data(model)
		test_presets(model)
		test_coincident_points(model)
		await test_editor(model, load(WIDGET))
	print("カーブの試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)


func test_data(model) -> void:
	# 1：入力が0個でも1個でも、同じ2つの既定点に置き換わる。
	for points in [[], [[0.3, 0.7, 2.0, -1.0, "corner"]]]:
		var shape = model.from_points(points)
		check("点%d個の入力では両端が既定値" % points.size(), positions(shape), [Vector2(0,1), Vector2(1,0)])
		check("点%d個の入力から作った端の高さ" % points.size(), [shape.sample(0), shape.sample(1)], [1.0, 0.0])
		check("既定の縦の範囲", [shape.curve.min_value, shape.curve.max_value], [0.0, 1.0])

	# 3・5：入力の順序も範囲も正しくないデータ。傾きのある点も含む。
	var curve = model.from_points([[1.5, -2, 0, 0, "smooth"], [0.5, 0.25, 0, 0, "corner"],
			[-0.5, 2, 0, 0, "smooth"], [0.25, 0.75, 1.5, -0.75, "smooth"]])
	check("両軸を切り詰めて横の順に並べる", positions(curve), [Vector2(0,1), Vector2(0.25,0.75), Vector2(0.5,0.25), Vector2(1,0)])
	check("滑らかな点の左右の傾きを保つ", [curve.curve.get_point_left_tangent(1), curve.curve.get_point_right_tangent(1)], [1.5,-0.75])
	check("滑らかな点は左右とも自由", [curve.curve.get_point_left_mode(1), curve.curve.get_point_right_mode(1)], [Curve.TANGENT_FREE, Curve.TANGENT_FREE])
	check("角の点は左右とも直線", [curve.curve.get_point_left_mode(2), curve.curve.get_point_right_mode(2)], [Curve.TANGENT_LINEAR, Curve.TANGENT_LINEAR])
	check("保存形式にも滑らかな点の傾きを出す", curve.to_points()[1], [0.25,0.75,1.5,-0.75,"smooth"])
	check("保存形式の角の指定", curve.to_points()[2][4], "corner")

	# 4：0と1以外の端点値と、上下にはみ出す自由接線の補間。
	var bounded = model.from_points([[0,0.25,0,0,"smooth"], [1,0.75,0,0,"smooth"]])
	check("距離が範囲外なら端点の高さ", [bounded.sample(-4), bounded.sample(8)], [0.25,0.75])
	var overshoot = model.from_points([[0,0.5,0,16,"smooth"], [0.5,0.5,-16,-16,"smooth"], [1,0.5,16,0,"smooth"]])
	check("上にはみ出す補間を１に切り詰める", overshoot.sample(0.25), 1.0)
	check("下にはみ出す補間を０に切り詰める", overshoot.sample(0.75), 0.0)

	# 6：削除・移動・追加は実際の Curve の点と番号に反映される。
	curve.remove_point(0)
	curve.remove_point(3)
	check("両端は消えない", positions(curve), [Vector2(0,1), Vector2(0.25,0.75), Vector2(0.5,0.25), Vector2(1,0)])
	curve.move_point(0, 0.4, 0.125)
	curve.move_point(3, 0.6, 0.875)
	check("両端は横を固定して高さだけ動く", positions(curve), [Vector2(0,0.125), Vector2(0.25,0.75), Vector2(0.5,0.25), Vector2(1,0.875)])
	curve.remove_point(1)
	check("内側の点だけを削除", positions(curve), [Vector2(0,0.125), Vector2(0.5,0.25), Vector2(1,0.875)])
	var i: int = curve.add_point(0.375, 0.625)
	check("追加した点の番号と位置", [i, curve.curve.get_point_position(i)], [1, Vector2(0.375,0.625)])


func test_presets(model) -> void:
	# 2・7：保存の往復とは独立に、各プリセット固有の座標と形を検査。
	var expected := {
		"hill": [Vector2(0,1), Vector2(0.5,0.5), Vector2(1,0)],
		"peak": [Vector2(0,1), Vector2(0.35,0.3), Vector2(1,0)],
		"plateau": [Vector2(0,1), Vector2(0.6,1), Vector2(0.8,0), Vector2(1,0)],
		"bowl": [Vector2(0,0), Vector2(0.5,0.5), Vector2(1,1)],
		"bank": [Vector2(0,1), Vector2(0.3,1), Vector2(1,0)],
	}
	for name in expected:
		var shape = model.preset(name)
		check("プリセットの点：" + name, positions(shape), expected[name])
		if name in ["peak", "hill"]:
			var all_smooth := true
			for p in shape.to_points():
				all_smooth = all_smooth and p[4] == "smooth"
			check(name + "の点には角がない", all_smooth, true)
	var plateau = model.preset("plateau")
	check("台地は距離0.3でも平ら", plateau.sample(0.3), 1.0)
	check("台地の0.6と0.8は角", [plateau.to_points()[1][4], plateau.to_points()[2][4]], ["corner", "corner"])
	var hill = model.preset("hill")
	var bowl = model.preset("bowl")
	check("すり鉢の中心の高さ", bowl.sample(0), 0.0)
	var inverse := true
	for i in 21:
		var d := i * 0.05
		inverse = inverse and near(bowl.sample(d), 1.0 - hill.sample(d))
	check("すり鉢は丘の上下を反転した形", inverse, true)
	check("未知の名前は丘の点と接線になる", model.preset("未登録").to_points(), hill.to_points())

	var steps = model.preset("steps")
	var stages: Array[float] = []
	for i in 21:
		var y: float = steps.sample(i * 0.05)
		var represented := false
		for stage in stages:
			if absf(stage-y) <= 0.02:
				represented = true
				break
		if not represented:
			stages.append(y)
	check("棚田は距離0.05刻みで誤差0.02以内の四段", stages.size(), 4)
	var step_points: Array = steps.to_points()
	var corners := true
	for i in range(1, step_points.size()-1):
		var y: float = step_points[i][1]
		if not near(step_points[i-1][1], y) or not near(step_points[i+1][1], y):
			corners = corners and step_points[i][4] == "corner"
	check("棚田の段を切り替える内側の点は角", corners, true)

	for name in ["hill", "peak", "plateau", "bowl", "bank", "steps"]:
		var saved: Array = model.preset(name).to_points()
		var loaded = model.from_points(saved.duplicate(true))
		check(name + "の保存と読み直しで座標・傾き・角が一致", loaded.to_points(), saved)


func to_pixel(edit: Control, local: Vector2) -> Vector2:
	return edit.get_global_transform_with_canvas() * local


func mouse_button(pixel: Vector2, button: MouseButton, down: bool, twice := false, ctrl := false) -> void:
	var event := InputEventMouseButton.new()
	event.position = pixel
	event.global_position = pixel
	event.button_index = button
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down and button == MOUSE_BUTTON_LEFT else 0
	event.pressed = down
	event.double_click = twice and down
	event.ctrl_pressed = ctrl
	root.push_input(event, true)


func click(pixel: Vector2, button: MouseButton, twice := false, ctrl := false) -> void:
	mouse_button(pixel, button, true, twice, ctrl)
	mouse_button(pixel, button, false, false, ctrl)
	await settle()


func move_left(a: Vector2, b: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = b
	event.global_position = b
	event.relative = b-a
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event, true)


func nearest_index(shape, p: Vector2) -> int:
	for i in shape.curve.point_count:
		if shape.curve.get_point_position(i).distance_to(p) < 0.01:
			return i
	return -1


func test_editor(model, widget) -> void:
	# 8：ウィンドウの通常入力を使い、各操作に対応する通知を別々に数える。
	var edit = widget.new()
	edit.position = Vector2(60, 70)
	edit.size = Vector2(600, 340)
	edit.shape = model.preset("hill")
	root.add_child(edit)
	edit.changed.connect(func() -> void: changes += 1)
	await settle()
	for p in [Vector2.ZERO, Vector2(0.35,0.625), Vector2.ONE]:
		check("画面と値の座標を往復 %s" % p, p.is_equal_approx(edit.from_view(edit.to_view(p))), true)
	var center := to_pixel(edit, edit.to_view(Vector2(0.5,0.5)))
	await click(center + Vector2(9,0), MOUSE_BUTTON_RIGHT)
	check("９ピクセル離れると点を消さない", edit.shape.curve.point_count, 3)
	var previous := changes
	await click(center + Vector2(8,0), MOUSE_BUTTON_RIGHT)
	check("８ピクセルの位置を右クリックして内点だけ削除", positions(edit.shape), [Vector2(0,1), Vector2(1,0)])
	check("削除の後に変更を通知", changes > previous, true)
	previous = changes
	var added := Vector2(0.35, 0.75)
	var start := to_pixel(edit, edit.to_view(added))
	await click(start, MOUSE_BUTTON_LEFT, true)
	check("空いた所をダブルクリックして点を追加", edit.shape.curve.point_count == 3 and nearest_index(edit.shape, added) == 1, true)
	check("追加の後に変更を通知", changes > previous, true)
	previous = changes
	var moved := Vector2(0.625, 0.375)
	var finish := to_pixel(edit, edit.to_view(moved))
	mouse_button(start, MOUSE_BUTTON_LEFT, true)
	move_left(start, finish)
	mouse_button(finish, MOUSE_BUTTON_LEFT, false)
	await settle()
	check("左ドラッグで同じ点を移動", edit.shape.curve.point_count == 3 and nearest_index(edit.shape, moved) == 1, true)
	check("移動の後に変更を通知", changes > previous, true)
	if nearest_index(edit.shape, moved) == 1:
		var old_mode: String = edit.shape.to_points()[1][4]
		for expected in ["corner" if old_mode == "smooth" else "smooth", old_mode]:
			previous = changes
			await click(finish, MOUSE_BUTTON_LEFT, false, true)
			check("Ctrl＋クリックで接線を切り替え：" + expected, edit.shape.to_points()[1][4], expected)
			check("角の切り替えを通知：" + expected, changes > previous, true)

	await test_pixels(edit, model)
	edit.queue_free()
	await settle()
	check("試験で作ったカーブの窓を解放", not is_instance_valid(edit), true)


func frame_image() -> Image:
	await settle()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func pixel_at(edit: Control, point: Vector2) -> Vector2i:
	# ウィンドウの伸縮を含め、コントロール内座標をフレームの実画素に直す。
	return Vector2i((root.get_stretch_transform() * to_pixel(edit, edit.to_view(point))).round())


func feature_at(image: Image, pixel: Vector2i, normal: Vector2i) -> bool:
	var background := image.get_pixelv(pixel + 7 * normal)
	for offset in range(-2, 3):
		if image.get_pixelv(pixel + offset * normal) != background:
			return true
	return false


func test_pixels(edit, model) -> void:
	# 方眼と重ならない水平な線から、色やフォントの指定に依存せず実画素を調べる。
	edit.shape = model.from_points([[0,0.61,0,0,"smooth"], [1,0.61,0,0,"smooth"]])
	var background := await frame_image()
	for axis in [0.25, 0.5, 0.75]:
		check("縦の方眼 %.2f" % axis, feature_at(background, pixel_at(edit, Vector2(axis,0.33)), Vector2i.RIGHT), true)
		check("横の方眼 %.2f" % axis, feature_at(background, pixel_at(edit, Vector2(0.13,axis)), Vector2i.DOWN), true)
	check("方眼の間にもカーブの線を描く", feature_at(background, pixel_at(edit, Vector2(0.37,0.61)), Vector2i.DOWN), true)
	# 高さが一定なので、点を追加しても周囲のカーブは同じ位置にある。
	var p := Vector2(0.375, 0.61)
	var focus := pixel_at(edit, p)
	await click(to_pixel(edit, edit.to_view(p)), MOUSE_BUTTON_LEFT, true)
	var smooth := await frame_image()
	await click(to_pixel(edit, edit.to_view(p)), MOUSE_BUTTON_LEFT, false, true)
	var corner := await frame_image()
	var round_widths := marker_widths(smooth, background, focus)
	var square_widths := marker_widths(corner, background, focus)
	check("滑らかな点は上下が細くなる丸印", round_widths.size() >= 3 and round_widths.max()-round_widths.min() >= 2, true)
	check("角は上下まで同じ幅の四角", square_widths.size() >= 3 and square_widths.max()-square_widths.min() <= 1, true)


func marker_widths(marked: Image, background: Image, focus: Vector2i) -> Array[int]:
	var widths: Array[int] = []
	for y in range(-10, 11):
		var width := 0
		for x in range(-10, 11):
			var p := focus + Vector2i(x,y)
			var diff := marked.get_pixelv(p) - background.get_pixelv(p)
			if maxf(absf(diff.r), maxf(absf(diff.g), absf(diff.b))) > 0.04:
				width += 1
		if width > 0:
			widths.append(width)
	return widths


func test_coincident_points(model) -> void:
	# 3：切り詰めで同じ x になった角も、受け取った高さの順で保存する。
	var coincident = model.from_points([[2,0.25,0,0,"corner"], [-2,1,0,0,"corner"],
			[3,0,0,0,"corner"], [-1,0.75,0,0,"corner"]])
	var expected := [Vector2(0,1), Vector2(0,0.75), Vector2(1,0.25), Vector2(1,0)]
	check("同じ横座標に切り詰めた点の高さと順序", positions(coincident), expected)
	var saved: Array = coincident.to_points()
	var finite := true
	for point in saved:
		for i in 4:
			finite = finite and is_finite(point[i])
	check("重なる角の保存座標と左右の傾きは有限値", finite, true)
	var reloaded = model.from_points(saved.duplicate(true))
	check("重なる角を読み直しても元の順序が残る", positions(reloaded), expected)
	check("重なる角を再保存しても点と傾きが同じ", reloaded.to_points(), saved)
	var valid_samples := true
	for d in [-1.0, 0.0, 0.001, 0.5, 0.999, 1.0, 2.0]:
		var y: float = reloaded.sample(d)
		valid_samples = valid_samples and is_finite(y) and y >= 0 and y <= 1
	check("重なる角を読み直したカーブでも高さが有限の範囲内", valid_samples, true)

	# 3・5：同じ x の点から角を解除して離すと、自由接線として補間が再開する。
	var separated = model.from_points([[0,0,0,0,"corner"], [0.5,0.5,0,0,"corner"], [1,1,0,0,"corner"]])
	var duplicate: int = separated.add_point(0.5, 1.0)
	separated.set_corner(duplicate, true)
	separated.set_corner(duplicate, false)
	separated.move_point(duplicate, 0.45, 0.6)
	var moved_index := nearest_index(separated, Vector2(0.45, 0.6))
	var finite_between := true
	for n in 101:
		var value: float = separated.sample(float(n)/100.0)
		finite_between = finite_between and is_finite(value) and value >= 0 and value <= 1
	check("重なった角を滑らかにして離した後の補間値は有限", finite_between, true)
	check("離した滑らかな点の自由接線は左右とも有限", moved_index >= 0 and is_finite(separated.curve.get_point_left_tangent(moved_index)) and is_finite(separated.curve.get_point_right_tangent(moved_index)), true)

	# 6：端点と横座標が重なっても、高さの異なる元の両端の点は残る。
	for edge in [0.0, 1.0]:
		var shape = model.from_points([[0,0.875,0,0,"smooth"], [0.5,0.5,0,0,"smooth"], [1,0.125,0,0,"smooth"]])
		shape.move_point(1, edge, 0.375)
		check("中間点を端まで移動：x=%d" % int(edge), positions(shape), [Vector2(0,0.875), Vector2(edge,0.375), Vector2(1,0.125)])
		shape.remove_point(1)
		check("移動した中間点を消しても元の両端が残る：x=%d" % int(edge), positions(shape), [Vector2(0,0.875), Vector2(1,0.125)])
