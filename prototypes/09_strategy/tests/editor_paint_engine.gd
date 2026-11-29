# TASK-061。画面の設定とマウス入力で実際に変わった全マス、履歴、描画完了までの時間を比べる。
extends "res://tests/editor_gimp_keys.gd"

const PROBE := Vector2i(15,12)
const MODES := ["標準","比較（明）","比較（暗）","加算","減算","乗算"]

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920,1080)
	var pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-061-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	await fresh_map()
	await key(KEY_P)
	await panel_and_tools()
	await detailed_settings()
	await gestures_and_history()
	await benchmark()
	ed.queue_free()
	await settle()
	root.warp_mouse(pointer)
	for filename in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(filename))
	DirAccess.remove_absolute(temp_dir)
	print("高さの筆の画面の試験：成功 %d、失敗 %d" % [ok,ng])
	quit(0 if ng == 0 else 1)

func panel_control(id: String) -> Control:
	return ed._height_ui.options.find_child(id,true,false) as Control

func shown(id: String) -> bool:
	var c := panel_control(id)
	return c != null and c.is_visible_in_tree()

func accessible(c: Control) -> void:
	var parent := c.get_parent_control()
	while parent and not parent is ScrollContainer: parent = parent.get_parent_control()
	if parent:
		(parent as ScrollContainer).ensure_control_visible(c)
		await settle()

func click_control(id: String) -> void:
	var c := panel_control(id)
	if not c:
		check("画面から押せる設定：" + id,false)
		return
	await accessible(c)
	await tap(c.get_global_rect().get_center())

func number(id: String,v: float) -> void:
	if id=="PaintHardness":
		var opened:=not shown("PaintBlur")
		if opened:await click_control("BrushShapeChoice")
		await number("PaintBlur",100-v)
		if opened:await click_control("BrushShapeChoice")
		return
	var knob := panel_control(id) as Range
	if not knob or not knob.is_visible_in_tree():
		check("使える数値欄："+id,false)
		return
	knob.value = v
	await settle()

func switched(id: String,want: bool) -> void:
	var b := panel_control(id) as BaseButton
	if not b:
		check("設定の切り替え："+id,false)
		return
	if b.button_pressed != want: await click_control(id)

func details(want: bool) -> void:
	await switched("PaintDetails",want)

func mode(index: int) -> void:
	var choices := panel_control("PaintMode") as OptionButton
	if not choices:
		check("Modeの選択欄",false)
		return
	await press_item(choices.get_popup(),index)

func shape(title: String) -> void:
	await click_control("BrushShapeChoice")
	var choices := panel_control("HeightBrushes")
	if choices:
		for b: Button in choices.find_children("*","Button",true,false):
			if b.tooltip_text == title and b.is_visible_in_tree():
				await accessible(b)
				await tap(b.get_global_rect().get_center())
				return
	check(title+"の筆先を選べる",false)

func at(values: PackedInt32Array, p: Vector2i) -> int:
	return values[ed.map.idx(p)]

# 入力を受ける通常のビューポートへドラッグを送る。ハードウェアからの移動と同じ座標・押下状態。
func drag_event(from: Vector2, to: Vector2) -> void:
	var event := InputEventMouseMotion.new()
	event.position = to
	event.global_position = to
	event.relative = to-from
	event.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(event,true)

func sample(path: Array, during := false) -> PackedInt32Array:
	var p := pos_at(path[0])
	var history := ed.history.undo_count()
	await motion(p,root.get_mouse_position())
	mouse(p,true)
	for i in range(1,path.size()):
		var next := pos_at(path[i])
		drag_event(p,next)
		p = next
	var while_drawing := ed.map.heights.duplicate()
	mouse(p,false)
	await settle()
	var result := ed.map.heights.duplicate()
	if ed.history.undo_count() > history: ed.undo()
	await settle()
	return while_drawing if during else result

func panel_and_tools() -> void:
	for id in ["PaintMode","PaintOpacity","BrushShapeChoice","HeightBrushSize","PaintBlur","PaintAspect","PaintAngle","PaintSpacing","PaintIncremental","PaintDetails"]:
		check("いつも見える筆の設定：" + id,shown(id))
	check("初期は詳しくを閉じ、手ぶれ補正と強さを隠す",not shown("PaintDetailsBody") and not shown("PaintSmoothing") and not shown("PaintSmoothStrength"))
	var texts: Array[String] = []
	for c in ed._height_ui.options.find_children("*","Control",true,false):
		if (c is Button or c is Label) and c.is_visible_in_tree(): texts.append(c.text)
	for unused in ["振動","フェード","動的特性","上げる","下げる","そろえる","ならす"]:
		check("使われない設定と古い筆は表示しない："+unused,not unused in texts)
	var choices := panel_control("PaintMode") as OptionButton
	if not choices:
		check("6つのモードを選べる",false)
		return
	var names := []
	for i in choices.item_count: names.append(choices.get_item_text(i))
	check("高さの描画モード6種の順序",names == MODES)
	var grid_names: Array[String] = []
	for b: Button in ed._height_ui.grid.get_children():
		for menu: PopupMenu in b.find_children("*","PopupMenu",false,false):
			for i in menu.item_count: grid_names.append(menu.get_item_text(i))
	check("高さの格子から古いやり方の道具を外す", "ブラシ" in grid_names and not "上げる" in grid_names and not "下げる" in grid_names and not "そろえる" in grid_names and not "ならす" in grid_names)
	ed._height_ui.set_paint_height(84)
	await number("HeightBrushSize",7)
	await number("PaintHardness",100)
	await number("PaintOpacity",50)
	var standard := await sample([PROBE])
	check("UI不透明度50%で元4から44へ",at(standard,PROBE) == 44)
	await mode(3)
	var add := await sample([PROBE])
	check("UIの加算は海面64からの差を使い高さ14",at(add,PROBE) == 14)
	await mode(5)
	check("乗算で倍率だけを表示",shown("PaintFactor"))
	await number("PaintFactor",0.5)
	var half := await sample([PROBE])
	await number("PaintFactor",2)
	var twice := await sample([PROBE])
	check("倍率0.5と2で谷の高さが式どおり19と0",at(half,PROBE) == 19 and at(twice,PROBE) == 0)
	await mode(0)
	check("標準に戻すと倍率を閉じる",not shown("PaintFactor"))
	await number("PaintOpacity",100)
	await shape("丸")
	await number("HeightBrushSize",7)
	var round_tip := await sample([PROBE])
	await shape("四角")
	var square := await sample([PROBE])
	var corner := PROBE+Vector2i(3,3)
	check("丸と四角で同じ直径の角の塗りが変わる",at(round_tip,corner) == 4 and at(square,corner) == 84)
	await shape("ひし形")
	var diamond := await sample([PROBE])
	check("ひし形は中央を塗り対角寄りのマスを外す",at(diamond,PROBE) == 84 and at(diamond,PROBE+Vector2i(2,2)) == 4)
	await shape("輪")
	var ring := await sample([PROBE])
	check("輪は中心を残して周囲を塗る",at(ring,PROBE) == 4 and ring.count(84) > 0)
	await shape("丸")
	await number("HeightBrushSize",3)
	var small := await sample([PROBE])
	check("サイズを小さくすると塗ったマスの数が減る",small.count(84) < round_tip.count(84))
	await number("HeightBrushSize",9)
	await number("PaintHardness",0)
	var soft := await sample([PROBE])
	await number("PaintHardness",100)
	var hard := await sample([PROBE])
	var edge := PROBE+Vector2i(3,0)
	check("硬さ0と100で縁が部分塗りから全塗りになる",at(soft,edge) > 4 and at(soft,edge) < at(hard,edge) and at(hard,edge) == 84)
	for tool in [[KEY_N,"pencil"],[KEY_K,"ink"]]:
		await key(tool[0])
		check(tool[1]+"では硬さを表示しない",not shown("PaintHardness"))
		var painted := await sample([PROBE])
		check(tool[1]+"は硬い縁で中間値なし",painted.count(4)+painted.count(84) == painted.size() and painted.count(84)>0)
	await key(KEY_E,false,true)
	check("消しゴムはモードを出さず硬さ・不透明度がある",not shown("PaintMode") and panel_control("PaintBlur")!=null and shown("PaintOpacity"))
	await number("PaintOpacity",100)
	var erased := await sample([PROBE])
	check("高さの消しゴムが0にする",at(erased,PROBE) == 0)
	ed.set_mode("terrain")
	await settle()
	var erase_control := ed.find_child("TerrainEraser",true,false) as CheckButton
	if erase_control:
		await accessible(erase_control)
		await tap(erase_control.get_global_rect().get_center())
	var terrain = ed.tools[ed._tool_numbers.tool_terrain]
	await tap(pos_at(PROBE))
	check("地形の消しゴムは高さを保ち背景の未設定へ",terrain.erasing and ed.map.terrain[ed.map.idx(PROBE)] == "unset" and ed.map.h_at(PROBE) == 4)
	ed.undo()
	ed.set_mode("height")
	await key(KEY_P)


func changed_box(values: PackedInt32Array,base := 4) -> Rect2i:
	var box := Rect2i()
	for i in values.size():
		if values[i] == base: continue
		var xy := Vector2i(i%ed.map.width,floori(float(i)/ed.map.width))
		box = box.merge(Rect2i(xy,Vector2i.ONE)) if box.has_area() else Rect2i(xy,Vector2i.ONE)
	return box

func detailed_settings() -> void:
	await details(true)
	check("詳しくで手ぶれ補正を開く",shown("PaintDetailsBody") and shown("PaintSmoothing"))
	check("初めの間隔10%、初めの重ね塗りなし",panel_control("PaintSpacing") is Range and (panel_control("PaintSpacing") as Range).value == 10 and not (panel_control("PaintIncremental") as BaseButton).button_pressed)
	await shape("丸")
	await number("HeightBrushSize",11)
	await number("PaintHardness",100)
	await number("PaintOpacity",100)
	await number("PaintAspect",1)
	await number("PaintAngle",0)
	ed._height_ui.set_paint_height(164)
	var circular := changed_box(await sample([PROBE]))
	await number("PaintAspect",3)
	var wide := changed_box(await sample([PROBE]))
	await number("PaintAngle",90)
	var tall := changed_box(await sample([PROBE]))
	check("縦横比で円が横長になり90度で縦長に入れ替わる",circular.size.x == circular.size.y and wide.size.x > wide.size.y and tall.size.x == wide.size.y and tall.size.y == wide.size.x)
	await number("PaintAspect",1)
	await number("PaintAngle",0)
	await number("PaintHardness",0)
	await number("HeightBrushSize",7)
	await number("PaintSpacing",10)
	var left := Vector2i(7,12)
	var right := Vector2i(24,12)
	var dense := await sample([left,right])
	await number("PaintSpacing",100)
	var spaced := await sample([left,right])
	check("筆の間隔で速い直線の途中の濃さが変わる",at(dense,left+Vector2i(3,0)) > at(spaced,left+Vector2i(3,0)))
	await number("PaintSpacing",10)
	await switched("PaintIncremental",false)
	var path := [left,right,left,right]
	var normal := await sample(path)
	await switched("PaintIncremental",true)
	var layered := await sample(path)
	var side := PROBE+Vector2i(0,2)
	check("重ね塗りを入れると同じ一筆の縁がさらに濃くなる",at(layered,side) > at(normal,side))
	await switched("PaintIncremental",false)
	await number("HeightBrushSize",3)
	await number("PaintHardness",100)
	await switched("PaintSmoothing",false)
	check("手ぶれ補正を切ると効かない強さの欄を隠す",not shown("PaintSmoothStrength"))
	var direct := changed_box(await sample([left,right],true))
	await switched("PaintSmoothing",true)
	check("手ぶれ補正を入れると強さの欄を表示",shown("PaintSmoothStrength"))
	await number("PaintSmoothStrength",20)
	var weak := changed_box(await sample([left,right],true))
	await number("PaintSmoothStrength",90)
	var strong := changed_box(await sample([left,right],true))
	check("補正を入れ、強くするほど最初のマウス移動で筆先が遅れる",direct.end.x > weak.end.x and weak.end.x > strong.end.x)
	await switched("PaintSmoothing",false)
	var file: String = ed._height_ui.settings.storage_path
	check("詳しくを開いた状態を一時設定ファイルに保存",FileAccess.file_exists(file) and JSON.parse_string(FileAccess.get_file_as_string(file)).get("paint_details",false))
	ed.queue_free()
	await settle()
	await start_editor()
	await fresh_map()
	await key(KEY_P)
	check("再び起動すると詳しくが開いた状態に戻る",shown("PaintDetailsBody") and shown("PaintSmoothing"))
	await details(false)
	check("閉じた状態も更新される",not shown("PaintDetailsBody") and not shown("PaintSmoothing") and shown("PaintAspect") and shown("PaintSpacing") and not JSON.parse_string(FileAccess.get_file_as_string(file)).get("paint_details",true))

func gestures_and_history() -> void:
	await key(KEY_P)
	await mode(0)
	await number("HeightBrushSize",1)
	await number("PaintOpacity",50)
	await number("PaintHardness",100)
	ed._height_ui.set_paint_height(84)
	var p := pos_at(PROBE)
	await motion(p,root.get_mouse_position())
	check("下の帯の予測は元4・標準不透明度50%・目標84で44",ed._status.text.contains("4 → 44"))
	await tap(p)
	check("表示した44は実際に書かれた高さと一致",ed.map.h_at(PROBE) == 44)
	await tap(pos_at(PROBE),true)
	check("Ctrlスポイトで実際の高さ44が描画の高さになる",ed._height_ui.foreground_height == 44)
	await key(KEY_BRACKETRIGHT)
	check("]で筆を大きくできる",ed.brush_diameter == 2)
	await key(KEY_BRACKETLEFT)
	check("[で筆の直径1に戻る",ed.brush_diameter == 1)
	await fresh_map()
	await key(KEY_N)
	await number("HeightBrushSize",1)
	await number("PaintOpacity",100)
	ed._height_ui.set_paint_height(84)
	var start := Vector2i(6,8)
	var finish := Vector2i(13,8)
	await tap(pos_at(start))
	await tap(pos_at(finish),false,true)
	var line_ok := true
	for x in range(start.x,finish.x+1): line_ok = line_ok and ed.map.h_at(Vector2i(x,8)) == 84
	check("Shiftの直線も途切れず描画の高さ",line_ok)
	await tap(pos_at(finish+Vector2i(10,5)),true,true)
	check("Ctrl+Shiftは30度に近い線を15度刻みにする",ed.map.h_at(finish+Vector2i(10,6)) == 84 and ed.map.h_at(finish+Vector2i(10,5)) == 4)
	await fresh_map()
	await key(KEY_P)
	await mode(0)
	await number("HeightBrushSize",7)
	await number("PaintOpacity",100)
	await number("PaintHardness",50)
	ed._height_ui.set_paint_height(184)
	ed.symmetry_mode = "left_right"
	var a := Vector2i(7,8)
	var b := Vector2i(8,12)
	var c := Vector2i(10,15)
	var snapshot := ed.map.heights.duplicate()
	var count := ed.history.undo_count()
	await motion(pos_at(a),root.get_mouse_position())
	mouse(pos_at(a),true)
	drag_event(pos_at(a),pos_at(b))
	drag_event(pos_at(b),pos_at(c))
	check("押してなぞっている途中の変化はまだ履歴を増やさない",ed.history.undo_count() == count and ed.map.heights != snapshot)
	mouse(pos_at(c),false)
	await settle()
	var after := ed.map.heights.duplicate()
	check("対称に描く一筆で左右のマスが同じ高さに変わる",ed.map.h_at(a) == 184 and ed.map.h_at(Vector2i(ed.map.width-1-a.x,a.y)) == 184)
	check("離した時点で履歴は一つだけ",ed.history.undo_count() == count+1)
	await key(KEY_Z,true)
	check("Ctrl+Zで筆の前の全マスが完全に戻る",snapshot == ed.map.heights)
	await key(KEY_Y,true)
	check("Ctrl+Yで筆の後の全マスが完全に戻る",after == ed.map.heights)
	ed.symmetry_mode = "none"

func benchmark() -> void:
	ed.replace_map(ed.BattleMap.blank_dict(256,256),false)
	ed.set_mode("height")
	ed.set_view_mode("top")
	await key(KEY_P)
	await mode(0)
	await number("HeightBrushSize",128)
	await number("PaintOpacity",100)
	await number("PaintHardness",50)
	await details(true)
	await switched("PaintSmoothing",false)
	await switched("PaintIncremental",false)
	await number("PaintSpacing",10)
	await number("PaintAspect",1)
	await number("PaintAngle",0)
	await details(false)
	await shape("丸")
	ed._height_ui.set_paint_height(196)
	await key(KEY_J,true,true)
	await key(KEY_MINUS)
	await settle()
	var last := pos_at(Vector2i(90,128))
	await motion(last,root.get_mouse_position())
	mouse(last,true)
	await RenderingServer.frame_post_draw
	var initial := root.get_texture().get_image()
	var count := ed.history.undo_count()
	var cpu_times := PackedFloat64Array()
	var display_times := PackedFloat64Array()
	var full_updates := true
	for x in [106,122,138,154,170]:
		var next := pos_at(Vector2i(x,128))
		var prior: int = ed.overview.update_count
		await RenderingServer.frame_post_draw
		var t := Time.get_ticks_usec()
		drag_event(last,next)
		var returned := Time.get_ticks_usec()
		await RenderingServer.frame_post_draw
		# 遅延更新の場合も、古い絵が出ただけのフレームを計測の終わりにしない。
		for frame in 3:
			if ed.overview.update_count > prior: break
			await RenderingServer.frame_post_draw
		cpu_times.append((returned-t)/1000.0)
		display_times.append((Time.get_ticks_usec()-t)/1000.0)
		full_updates = full_updates and ed.overview.update_count > prior and ed.overview.last_update_cells > 0 and ed.overview.last_update_cells < 65536
		last = next
	var painted := root.get_texture().get_image()
	mouse(last,false)
	await settle()
	var scale := Vector2(painted.get_size())/root.get_visible_rect().size
	var pixel := Vector2i(pos_at(Vector2i(192,128))*scale)
	check("速度測定では実画素が変わり5回それぞれで地図の変更部分を更新",full_updates and initial.get_pixelv(pixel) != painted.get_pixelv(pixel))
	check("直径128・硬さ50%の5回の移動もひとつの筆として記録",ed.history.undo_count() == count+1)
	print("256×256・直径128・硬さ50%のマウス移動（ms）。入力処理 ",cpu_times," ／ その入力から描画完了 ",display_times)
	var peak_cpu := 0.0
	var peak_frame := 0.0
	for ms in cpu_times: peak_cpu = maxf(peak_cpu,ms)
	for ms in display_times: peak_frame = maxf(peak_frame,ms)
	check("マウス移動1回の計算と地図更新は16 ms以内",peak_cpu <= 16)
	check("入力から描画完了までは33 ms以内",peak_frame <= 33)
	await key(KEY_J,true,true)
	await settle()
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("user://TASK-061"))
	await RenderingServer.frame_post_draw
	var path := "user://TASK-061/paint-engine.png"
	check("新しい筆の設定と描いた地図の画面写真を保存",root.get_texture().get_image().save_png(path) == OK)
	print("画面写真 "+ProjectSettings.globalize_path(path))
