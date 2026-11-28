# TASK-062。実際の道具と入力から作った結果を、独立した高さ・全マス・履歴で確かめる。
extends "res://tests/editor_paint_engine.gd"

const Mask062 := preload("res://scripts/editor/selection_mask.gd")
const START := Vector2i(12,12)
const FINISH := Vector2i(16,12)

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	var old_pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-062-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	await airbrush_cases()
	await fill_cases()
	await gradient_cases()
	await blur_cases()
	ed.queue_free()
	await settle()
	root.warp_mouse(old_pointer)
	for filename in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(filename))
	DirAccess.remove_absolute(temp_dir)
	print("高さの4つの道具の試験：成功 %d、失敗 %d" % [ok,ng])
	quit(0 if ng == 0 else 1)

func option(id: String, index: int) -> void:
	var menu := panel_control(id) as OptionButton
	if not menu:
		check("画面から選べる設定："+id,false)
		return
	await press_item(menu.get_popup(),index)

func defaults(keys: Key, shifted: bool, id: String) -> void:
	await fresh_map()
	await key(keys,false,shifted)
	check("キーで"+id+"に切り替わる",ed._height_ui.selected_id == id)
	check(id+"に描画モードと不透明度がある",shown("PaintMode") and shown("PaintOpacity"))
	await mode(0)
	await number("PaintOpacity",100)
	ed._height_ui.set_paint_height(104)
	ed._height_ui.set_paint_height(24,true)

func weights(values: Dictionary) -> void:
	var mask := Mask062.new(Vector2i(ed.map.width,ed.map.height))
	for cell: Vector2i in values: mask.set_value(cell,values[cell])
	ed.apply_selection(mask,"試験の選択")

# 1回の入力で1件だけ履歴が増え、全マスが取り消し前後と完全に一致する。
func history_roundtrip(label: String, before: PackedInt32Array, count: int) -> void:
	var after: PackedInt32Array = ed.map.heights.duplicate()
	check(label+"で変更があり履歴が1件",before != after and ed.history.undo_count() == count+1)
	await key(KEY_Z,true)
	check(label+"の取り消しで全マスが一致",ed.map.heights == before)
	await key(KEY_Y,true)
	check(label+"のやり直しで全マスが一致",ed.map.heights == after)
	await key(KEY_Z,true)

func control_value(id: String) -> float:
	var field := panel_control(id) as Range
	return field.value if field else -1.0

# 一つのフレーム内で通常のボタン押下→時計を進める→解放を行い、実時間の揺れを除く。
func spray(steps: int, report_history := false) -> int:
	var point := pos_at(START)
	await motion(point,root.get_mouse_position())
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var count := ed.history.undo_count()
	mouse(point,true)
	for i in steps: ed.paint_input.extra.advance(ed,1.0/steps)
	mouse(point,false)
	var result := ed.map.h_at(START)
	if report_history: await history_roundtrip("エアブラシ",before,count)
	elif ed.history.undo_count() > count: ed.undo()
	return result

func airbrush_cases() -> void:
	await defaults(KEY_A,false,"airbrush")
	check("速さは初期80%、流量は初期10%",control_value("AirRate") == 80 and control_value("AirFlow") == 10)
	await number("HeightBrushSize",1)
	var first := await spray(0)
	var slow_frames := await spray(15,true)
	var fast_frames := await spray(120)
	check("動かさず1秒吹くと初回より濃くなる",first > 4 and slow_frames > first and slow_frames <= 104)
	check("15 FPSと120 FPSで1秒後の値は同じ",slow_frames == fast_frames)
	var released: PackedInt32Array = ed.map.heights.duplicate()
	ed.paint_input.extra.advance(ed,1.0)
	check("ボタンを離した後は時間が進んでも吹き付けない",ed.map.heights == released)
	await number("AirRate",20)
	var slower := await spray(60)
	check("速さを下げると1秒の変化量が減る",slower > first and slower < slow_frames)
	await number("AirFlow",35)
	check("流量を上げると同じ速さ・時間でも濃くなる",await spray(60) > slower)
	await mode(3)
	await number("AirFlow",100)
	await number("PaintOpacity",50)
	weights({START:0.5})
	check("吹付けも加算・不透明度・選択の重みを使う",await spray(0) == 14)

func fill_cases() -> void:
	await defaults(KEY_B,true,"fill")
	await option("FillScope",0)
	check("範囲全部を塗る時はしきい値・斜め・筆の大きさを出さない",not shown("FillThreshold") and not shown("FillDiagonal") and not shown("HeightBrushSize"))
	var remote := START+Vector2i(7,-2)
	weights({START:1.0,remote:0.5})
	await mode(3)
	await number("PaintOpacity",50)
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var count := ed.history.undo_count()
	var expected := before.duplicate()
	expected[ed.map.idx(START)] = 24
	expected[ed.map.idx(remote)] = 14
	await tap(pos_at(START))
	check("選択範囲の全部は離れた半選択も加算し、外は全マス不変",ed.map.heights == expected)
	await history_roundtrip("塗りつぶし",before,count)
	await defaults(KEY_B,true,"fill")
	await option("FillScope",1)
	await number("FillThreshold",4)
	await switched("FillDiagonal",false)
	var east := START+Vector2i.RIGHT
	var exceeds := east+Vector2i.RIGHT
	var diagonal := START+Vector2i(-1,-1)
	ed.map.heights.fill(100)
	for pair in [[START,40],[east,44],[exceeds,45],[diagonal,39],[remote,40]]:
		ed.map.heights[ed.map.idx(pair[0])] = pair[1]
	before = ed.map.heights.duplicate()
	for connect_diagonal in [false,true]:
		await switched("FillDiagonal",connect_diagonal)
		expected = before.duplicate()
		expected[ed.map.idx(START)] = 104
		expected[ed.map.idx(east)] = 104
		if connect_diagonal: expected[ed.map.idx(diagonal)] = 104
		await tap(pos_at(START))
		check("似た高さの範囲（差4のみ含む・孤立は除く・斜め%s）" % connect_diagonal,ed.map.heights == expected)
		await key(KEY_Z,true)
	await number("FillThreshold",5)
	await tap(pos_at(START))
	check("しきい値を5にすると差5のマスも塗れる",ed.map.h_at(exceeds) == 104 and ed.map.h_at(remote) == 40)


# 下見の線から3マス離れた場所を読むので、線や筆先だけが動いた場合は通らない。
func gradient_drag(preview := false, photo := false, finish := FINISH) -> void:
	var start := pos_at(START)
	var end := pos_at(finish)
	await motion(start,root.get_mouse_position())
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var count := ed.history.undo_count()
	var pixel := Vector2i.ZERO
	var old_color := Color.BLACK
	if preview:
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		pixel = Vector2i(pos_at(START+Vector2i(2,3))*Vector2(image.get_size())/root.get_visible_rect().size)
		old_color = image.get_pixelv(pixel)
	mouse(start,true)
	drag_event(start,end)
	if preview or photo:
		await settle()
		await RenderingServer.frame_post_draw
		var current := root.get_texture().get_image()
		if preview:
			check("ドラッグ中に線から離れた場所にも高さの下見が出て地図と履歴は未確定",current.get_pixelv(pixel) != old_color and ed.map.heights == before and ed.history.undo_count() == count)
		if photo:
			var path := "user://TASK-062/paint-tools.png"
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(path.get_base_dir()))
			check("設定とグラデーション下見の画面写真を保存",current.save_png(path) == OK)
			print("画面写真 "+ProjectSettings.globalize_path(path))
	mouse(end,false)
	await settle()

func gradient_cases() -> void:
	await defaults(KEY_G,false,"gradient")
	ed.set_height_display_mode("gray")
	check("グラデーションは筆のサイズや硬さを出さない",not shown("HeightBrushSize") and not shown("PaintHardness"))
	var before: PackedInt32Array = ed.map.heights.duplicate()
	for kind in 4:
		await option("GradientShape",kind)
		var count := ed.history.undo_count()
		await gradient_drag(kind == 0)
		check("形%dの始点104・中間64・終点24" % kind,ed.map.h_at(START) == 104 and ed.map.h_at(START+Vector2i(2,0)) == 64 and ed.map.h_at(FINISH) == 24)
		var behind := ed.map.h_at(START+Vector2i(-2,0))
		var across := ed.map.h_at(START+Vector2i(0,2))
		var corner := ed.map.h_at(START+Vector2i(2,2))
		var expected: Array = [[104,104,64],[64,104,64],[64,64,47],[64,64,64]][kind]
		check("形%dを後ろ・直角方向・斜めの高さで区別" % kind,[behind,across,corner] == expected)
		if kind == 0: await history_roundtrip("グラデーション",before,count)
		else: await key(KEY_Z,true)
	await option("GradientShape",0)
	if not shown("GradientRepeat"): await click_control("PaintDetails")
	await switched("GradientReverse",true)
	await gradient_drag()
	check("反転すると描画と背景の両端を交換する",ed.map.h_at(START) == 24 and ed.map.h_at(FINISH) == 104)
	await key(KEY_Z,true)
	await switched("GradientReverse",false)
	for repeat in 3:
		await option("GradientRepeat",repeat)
		await gradient_drag()
		# 始点から線長の1.25、1.75、2.25倍。のこぎりと三角の往路・復路を区別する。
		var values := [ed.map.h_at(START+Vector2i(5,0)),ed.map.h_at(START+Vector2i(7,0)),ed.map.h_at(START+Vector2i(9,0))]
		check("繰り返し%dは線の先でも正しく変化する" % repeat,values == [[24,24,24],[84,44,84],[44,84,84]][repeat])
		await key(KEY_Z,true)
	await option("GradientRepeat",0)
	weights({START:1.0, START+Vector2i(2,0):0.5})
	await mode(3)
	await number("PaintOpacity",50)
	ed._height_ui.set_paint_height(144)
	ed._height_ui.set_paint_height(64,true)
	before = ed.map.heights.duplicate()
	var expected_map := before.duplicate()
	expected_map[ed.map.idx(START)] = 44
	expected_map[ed.map.idx(START+Vector2i(2,0))] = 14
	await gradient_drag()
	check("加算グラデーションは選択の内側・ぼかした端にだけ不透明度を掛ける",ed.map.heights == expected_map)
	await defaults(KEY_G,false,"gradient")
	await option("GradientShape",2)
	ed._height_ui.set_paint_height(235)
	ed._height_ui.set_paint_height(18,true)
	await gradient_drag(false,true,START+Vector2i(10,-4))

func variation(values: PackedInt32Array) -> int:
	var total := 0
	for y in ed.map.height:
		for x in ed.map.width:
			var i := ed.map.idx(Vector2i(x,y))
			if x: total += absi(values[i]-values[i-1])
			if y: total += absi(values[i]-values[i-ed.map.width])
	return total

func blur_stroke(ctrl: bool) -> void:
	var start := pos_at(START)
	var end := pos_at(START+Vector2i.RIGHT)
	await motion(start,root.get_mouse_position(),false,ctrl)
	mouse(start,true,ctrl)
	var movement := InputEventMouseMotion.new()
	movement.position = end
	movement.global_position = end
	movement.relative = end-start
	movement.button_mask = MOUSE_BUTTON_MASK_LEFT
	movement.ctrl_pressed = ctrl
	root.push_input(movement,true)
	mouse(end,false,ctrl)
	await settle()

func blur_cases() -> void:
	await defaults(KEY_U,true,"blur")
	check("ぼかす強さの初期値は50%",control_value("BlurStrength") == 50)
	await number("HeightBrushSize",5)
	ed.map.heights.fill(64)
	ed.map.heights[ed.map.idx(START)] = 134
	ed.map.heights[ed.map.idx(START+Vector2i.RIGHT)] = 34
	var before: PackedInt32Array = ed.map.heights.duplicate()
	var total := variation(before)
	var count := ed.history.undo_count()
	await blur_stroke(false)
	var blurred := ed.map.h_at(START)
	check("なぞった範囲の凸凹と高低差の合計が減少",blurred < 134 and variation(ed.map.heights) < total)
	await history_roundtrip("ぼかし",before,count)
	await number("BlurStrength",15)
	await blur_stroke(false)
	check("強さ15%では水平に近づく量が50%より少ない",ed.map.h_at(START) > blurred and ed.map.h_at(START) < 134)
	await key(KEY_Z,true)
	await number("BlurStrength",50)
	await blur_stroke(true)
	check("Ctrlを押してなぞると高い場所が高くなり高低差の合計が増加",ed.map.h_at(START) > 134 and variation(ed.map.heights) > total)
	await key(KEY_Z,true)
	await mode(1)
	await blur_stroke(false)
	check("比較（明）のぼかしは山を下げず谷だけを上げる",ed.map.h_at(START) == 134 and ed.map.h_at(START+Vector2i.RIGHT) > 34)
	await key(KEY_Z,true)
	await mode(0)
	weights({START:0.5})
	await number("PaintOpacity",50)
	await blur_stroke(false)
	var reduced := ed.map.h_at(START)
	check("ぼかしにも不透明度と部分選択が効き、範囲外は不変",reduced > blurred and reduced < 134 and ed.map.h_at(START+Vector2i.RIGHT) == 34)
