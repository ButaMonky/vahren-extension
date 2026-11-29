# パスの高さ・道幅・縁のぼかしを、下部の編集面から個別に変える試験。
# 実際に押した場所と、左右の地図に描かれた結果・確定したパスを照合する。
extends "res://tests/editor_path_height_tool.gd"

const IDS := ["height", "width", "soft"]
const MINIMUM := [14.0, 2.0, 0.0]
const MAXIMUM := [70.0, 10.0, 6.0]
const KNOTS := [Vector2(.5, .70), Vector2(.38, .90), Vector2(.68, .13)]
var form

# 空の地図の中央に、長さ24マスの直線を用意する。
func _initialize() -> void:
	await launch()
	root.gui_embed_subwindows = true
	var pointer := root.get_mouse_position()
	ed.set_mode("height")
	ed._height_ui.select_tool("path")
	var tool = ed.path_tool
	tool.command("新規")
	var model = tool.Model
	var line := {"closed":false, "nodes":[model.node(Vector2(4.5,12.5)), model.node(Vector2(28.5,12.5))]}
	tool.active().lines = [line]
	tool.line_index = 0
	ed.split_view.set_enabled(true)
	ed.split_view.look_at(Vector2(16.5, 12.5))
	await settle()
	var original_lines: Array = tool.active().lines.duplicate(true)
	var original_heights: PackedInt32Array = ed.map.heights.duplicate()
	var original_layers: int = ed.layer_stack.layers.size()
	var history_before: int = ed.history.undo_count()
	if await open_tracks():
		check("初めは高さのタブ、幅6マス・ぼかし1マスで一定", form.tracks_panel.active_id == "height" and not form.tracks_panel.compare.button_pressed and form.track_range("height") == Vector2(0,255) and form.track_range("width") == Vector2(6,6) and form.track_range("soft") == Vector2(1,1))
		await place_knot("height", KNOTS[0])
		await check_wave_presets()
		check("取消前の下見に編集が反映される", ed.map.heights != original_heights)
		await press_form_button(form, form.get_cancel_button())
		check("取消でパス・全マス・レイヤー数・履歴が戻る", tool.active().lines == original_lines and ed.map.heights == original_heights and ed.layer_stack.layers.size() == original_layers and ed.history.undo_count() == history_before)
	if await open_tracks():
		await exercise_tracks()
	root.warp_mouse(pointer)
	await finish("パスの高さ・道幅・縁の3曲線")

# 各タブの波形メニューを使い、幅・ぼかしを変えた結果まで実際の地図で調べる。
func check_wave_presets() -> void:
	var presets := ["直線","ベジェ","サイン波","コサイン波","三角波"]
	for id: String in IDS:
		await select_track(id)
		if id != "height": await drag_limit("TrackMaximum", 12 if id == "width" else 6)
		var chart = editor_for(id)
		var choices: OptionButton
		for button: OptionButton in chart.find_children("*","OptionButton",true,false):
			if button.is_visible_in_tree() and button.get_item_text(0) == "直線":
				choices = button
				break
		if not choices:
			check("縦断の波形メニューを開ける " + id,false)
			continue
		var names := {}
		for i in choices.item_count: names[choices.get_item_text(i)] = i
		check("直線・ベジェ・サイン・コサイン・三角波を選べる " + id, names.has_all(presets))
		var wave := "三角波" if id == "soft" else "サイン波"
		if not names.has(wave): continue
		var before: PackedInt32Array = ed.map.heights.duplicate()
		await accessible(choices)
		await press_form_button(form,choices)
		await press_item(choices.get_popup(), names[wave])
		var curve = chart.curve
		var wave_ok: bool = curve.sample(.25) > curve.sample(0)+.01 and curve.sample(.75) < curve.sample(.5)-.01
		if id == "soft": wave_ok = wave_ok and is_equal_approx(curve.sample(.125), (curve.sample(0)+curve.sample(.25))*.5)
		check(wave + "の山・谷と下見の高さを反映 " + id, wave_ok and ed.map.heights != before)
	# 同じ正規化曲線にそろえ、上にある一本だけで他の色が隠れていないか調べる。
	for id: String in IDS:
		await select_track(id)
		check("一致するS字を指定 " + id, pick_option(editor_for(id),"S字"))
	await select_track("height")
	await accessible(form.longitudinal.canvas)
	await view_picture()
	var image: Image = form.get_texture().get_image()
	for id: String in IDS:
		check("タブ表示でも完全に重なった3曲線の色を区別 " + id, overlap_ink(id,image))

# グラフの中央部分で曲線に沿って走査し、各色を見分けられる長さにわたって検出する。
func overlap_ink(id: String, image: Image) -> bool:
	var chart = editor_for(id)
	var lane: Rect2 = form.tracks_panel.lane_rect(id)
	var ink: Color = form.tracks_panel.COLORS[id]
	var origin: Vector2 = form.longitudinal.canvas.global_position + lane.position
	var scale: Vector2 = Vector2(image.get_size()) / form.get_visible_rect().size
	var hits := 0
	for i in range(40,216):
		var t := i/256.0
		var p := Vector2i((origin + lane.size * Vector2(t,1-chart.curve.sample(t))) * scale)
		for dy in range(-2,3):
			var c := image.get_pixel(p.x,p.y+dy)
			if Vector3(c.r-ink.r,c.g-ink.g,c.b-ink.b).length() < .14:
				hits += 1
				break
	return hits >= 5

# 地図上の既存のパスを、道具の設定欄から開く。
func open_tracks() -> bool:
	var opener := find_button(ed._height_ui._preview, "高さを決める")
	check("高さの編集を開くボタンが表示される", opener != null)
	if not opener: return false
	await accessible(opener)
	await tap(opener.get_global_rect().get_center())
	form = ed.path_tool.profile_window
	var ready: bool = is_instance_valid(form) and form.visible and form.get("tracks_panel") != null
	check("道具から3曲線の編集面が開く", ready)
	return ready

# 編集中の曲線と値の上下限を、比較できるように控える。
func editor_for(id: String):
	match id:
		"height": return form.longitudinal
		"width": return form.width_editor
	return form.soft_editor

func settings_for(id: String) -> Array:
	return [editor_for(id).curve.to_dict().duplicate(true), form.track_range(id)]

# 子窓の表示倍率を含めて、操作位置を親窓の座標に直す。
func form_point(p: Vector2) -> Vector2:
	return Vector2(form.position) + form.get_final_transform() * p

# 選択中のタブは色に加え、押されている状態でも確認できる。
func select_track(id: String) -> void:
	var button := form.find_child("Track_" + id, true, false) as Button
	check("タブを押せる " + id, button != null and button.is_visible_in_tree())
	if button:
		await press_form_button(form, button)
		check("編集対象が切り替わる " + id, form.tracks_panel.active_id == id and button.button_pressed)

# 横棒上の実際の押下・移動・解放で、値と表示中の曲線への反映を確かめる。
func drag_limit(control_name: String, target_value: float) -> void:
	var knob = form.find_child(control_name, true, false)
	check("操作できる数値の横棒 " + control_name, is_instance_valid(knob) and knob.get("bar") != null)
	if not is_instance_valid(knob) or knob.get("bar") == null: return
	var bar: Control = knob.bar
	await accessible(bar)
	var high: float = minf(knob.scale_limit, knob.max_value)
	var f: float = inverse_lerp(knob.min_value, high, target_value)
	if knob.curved: f = sqrt(f)
	var x := clampf(f * (bar.size.x-1), 0.5, bar.size.x-1)
	var end_local := Vector2(x, bar.size.y*.5)
	var from_local := end_local + Vector2(5 if x < bar.size.x*.5 else -5, 0)
	var begin := form_point(bar.global_position + from_local)
	var end := form_point(bar.global_position + end_local)
	await motion(begin, root.get_mouse_position())
	mouse(begin, true)
	await motion(end, begin, true)
	mouse(end, false)
	await settle()
	var tolerance: float = (high - knob.min_value) / maxf(1,bar.size.x-1) + knob.step
	var limits: Vector2 = form.track_range(form.tracks_panel.active_id)
	var recorded := limits.x if control_name == "TrackMinimum" else limits.y
	check("横棒のドラッグを曲線の上下限に反映 " + control_name, absf(knob.value-target_value) <= tolerance and is_equal_approx(recorded, knob.value))

# グラフ上の空いている位置をクリックし、増えた点の位置を調べる。
func place_knot(id: String, uv: Vector2) -> void:
	var chart = editor_for(id)
	var count_before: int = chart.curve.nodes.size()
	var point := form_point(chart.canvas.global_position + chart._pos(uv))
	await tap(point)
	if form.tracks_panel.compare.button_pressed:
		# 比較ではダブルクリックと区別してから点を追加する。
		await create_timer(.6).timeout
	var near := false
	for v: Vector2 in chart.curve.nodes:
		if v.distance_to(uv) < .025: near = true
	check("クリック位置に曲線の点を追加 " + id, near and chart.curve.nodes.size() == count_before+1)

# 曲線にマウスを置き、両方の地図で同じ距離の印を表示する。
func hover_distance(id: String, distance: float) -> void:
	var chart = editor_for(id)
	var area: Rect2 = form.tracks_panel.lane_rect(id)
	var point := form_point(chart.canvas.global_position + area.position + area.size * Vector2(distance,.42))
	await motion(point,root.get_mouse_position())

# 直線の始点から測った位置に、編集中の曲線の色で円が描かれたことを確認する。
func marked_station(kind: String, frame: Image) -> bool:
	var t: float = form.tracks_panel.station
	if absf(t-.61) > .015: return false
	var pane = ed.split_view.pane(kind)
	var position: Vector2 = pane.global_position + pane.project_ground(Vector2(4.5 + 24*t,12.5))
	var scale := Vector2(frame.get_size()) / root.get_visible_rect().size
	var ink: Color = form.tracks_panel.COLORS.width
	var hits := 0
	for dy in range(-8,9):
		for dx in range(-8,9):
			var p := Vector2i((position + Vector2(dx,dy)) * scale)
			if not Rect2i(Vector2i.ZERO,frame.get_size()).has_point(p): continue
			var c := frame.get_pixelv(p)
			if Vector3(c.r-ink.r,c.g-ink.g,c.b-ink.b).length() < .18: hits += 1
	return hits >= 5

# 描画後の地図の中央を読み取る。端にある見出しや仕切りは除く。
func view_picture() -> Image:
	await settle()
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()

func changed_in_view(kind: String, before: Image, after: Image) -> int:
	var rect: Rect2 = ed.split_view.area(kind)
	var scale := Vector2(before.get_size()) / root.get_visible_rect().size
	var box := Rect2i((rect.position + rect.size * .12) * scale, rect.size * .76 * scale)
	var differences := 0
	for y in range(box.position.y, box.end.y, 4):
		for x in range(box.position.x, box.end.x, 4):
			if before.get_pixel(x,y) != after.get_pixel(x,y): differences += 1
	return differences

# 3本の線それぞれを、タブで指定して地図への反映を確かめる。
func exercise_tracks() -> void:
	for i in IDS.size():
		var id: String = IDS[i]
		await select_track(id)
		var unchanged := {}
		for other: String in IDS:
			if other != id: unchanged[other] = settings_for(other)
		await hover_distance(id, .56)
		var before := await view_picture()
		var heights: PackedInt32Array = ed.map.heights.duplicate()
		await drag_limit("TrackMaximum", MAXIMUM[i])
		await drag_limit("TrackMinimum", MINIMUM[i])
		await place_knot(id, KNOTS[i])
		await hover_distance(id, .56)
		var after := await view_picture()
		check("編集中に地形の高さが変わる " + id, ed.map.heights != heights)
		for kind: String in ["top","iso"]:
			check("編集中に地図の実画素が変わる " + id + "・" + kind, changed_in_view(kind, before, after) > 15)
		for other: String in unchanged:
			check("他の曲線と上下限を保持 " + id + " → " + other, settings_for(other) == unchanged[other])
	check("始点は狭く、同じ距離の終点側は路面になる", ed.map.h_at(Vector2i(4,16)) == 4 and ed.map.h_at(Vector2i(28,16)) > 4)
	await select_track("height")
	await check_layout_and_compare()
	var expected := {}
	for id: String in IDS: expected[id] = settings_for(id)
	var applied_heights: PackedInt32Array = ed.map.heights.duplicate()
	await press_form_button(form, form.get_ok_button())
	check("適用後も下見の全マスと一致する", not is_instance_valid(form) and ed.map.heights == applied_heights)
	if await open_tracks():
		for id: String in IDS:
			check("開き直しても曲線と上下限が一致 " + id, settings_for(id) == expected[id])
		await press_form_button(form, form.get_cancel_button())

# 各段の違う位置に描かれた3色の線を、子窓の実画素から見つける。
func visible_curve(id: String, frame: Image) -> bool:
	var canvas: Control = editor_for(form.tracks_panel.active_id).canvas
	var lane: Rect2 = form.tracks_panel.lane_rect(id)
	var ink: Color = form.tracks_panel.COLORS[id]
	var scale: Vector2 = Vector2(frame.get_size()) / form.get_visible_rect().size
	var hits := 0
	for t: float in [.19,.28,.43,.56,.74,.83]:
		var y: float = editor_for(id).curve.sample(t)
		var p := Vector2i((canvas.global_position + lane.position + lane.size * Vector2(t,1-y)) * scale)
		var found := false
		for dy in range(-4,5):
			for dx in range(-2,3):
				var q := p + Vector2i(dx,dy)
				if not Rect2i(Vector2i.ZERO,frame.get_size()).has_point(q): continue
				var color := frame.get_pixelv(q)
				if Vector3(color.r-ink.r,color.g-ink.g,color.b-ink.b).length() < .28: found = true
		if found: hits += 1
	return hits >= 3

# 二つの画面寸法で、段を切り替えても編集面と左右の地図が重ならないことを確かめる。
func check_layout_and_compare() -> void:
	await hover_distance("height", .46)
	var tabs := await view_picture()
	check("タブと二つの地図を撮影", tabs.save_png("user://path-easing-tabs.png") == OK)
	var toggle := form.find_child("CompareTracks", true, false) as Button
	check("3曲線を比べるスイッチがある", toggle != null)
	if not toggle: return
	var hovered_station: float = form.tracks_panel.station
	await press_form_button(form, toggle)
	check("比較へ切り替えても最後に指した測点を保持", absf(hovered_station-.46) < .015 and is_equal_approx(form.tracks_panel.station,hovered_station))
	await select_track("width")
	check("タブを替えても最後に指した測点を保持", is_equal_approx(form.tracks_panel.station,hovered_station))
	await hover_distance("width", .61)
	var compare := await view_picture()
	check("3段比較と二つの地図を撮影", compare.save_png("user://path-easing-compare.png") == OK)
	for kind: String in ["top","iso"]:
		check("曲線の測点に対応する地図の印 " + kind, marked_station(kind,compare))
	var graph: Image = form.get_texture().get_image()
	var canvas: Control = form.width_editor.canvas
	var prev := Rect2()
	for id: String in IDS:
		var lane: Rect2 = form.tracks_panel.lane_rect(id)
		check("比較の各段が重ならず横の目盛りがそろう " + id, lane.has_area() and (not prev.has_area() or (prev.end.y <= lane.position.y+1 and is_equal_approx(prev.position.x,lane.position.x) and is_equal_approx(prev.size.x,lane.size.x))))
		check("比較の各段で対応する色の曲線が見える " + id, visible_curve(id,graph))
		prev = lane
	var stored := {}
	for id: String in IDS: stored[id] = settings_for(id)
	for inactive: String in ["height","soft"]:
		var lane: Rect2 = form.tracks_panel.lane_rect(inactive)
		var point := form_point(canvas.global_position + lane.position + lane.size * Vector2(.46,.36))
		await tap(point)
	for id: String in IDS:
		check("他段への入力では曲線も上下限も変わらない " + id, settings_for(id) == stored[id])
	await place_knot("width", Vector2(.59,.22))
	check("比較中も選択した段だけが変わる", settings_for("width") != stored.width and settings_for("height") == stored.height and settings_for("soft") == stored.soft)
	for dimensions: Vector2i in [Vector2i(1920,1080), Vector2i(1366,768)]:
		root.size = dimensions
		await settle()
		check_dock(form, str(dimensions))
		for id: String in IDS:
			var button := form.find_child("Track_" + id,true,false) as Button
			check("タブが窓内に収まる " + id + str(dimensions), button != null and form.get_visible_rect().encloses(button.get_global_rect()))
		check("3段のグラフが窓内に収まる " + str(dimensions), form.get_visible_rect().encloses(canvas.get_global_rect()))
	root.size = Vector2i(1920,1080)
	await settle()
