# 編集操作を実際の記録・入力経路で試し、失敗時は異常終了する。
extends SceneTree
const Shapes := preload("res://scripts/editor/shapes.gd")
const Resize := preload("res://scripts/editor/resize_map.gd")
var ed
var ok := 0
var ng := 0

# 結果と比較値を出す。
func check(label: String,actual,expected) -> void:
	if actual == expected:
		ok += 1
		print("OK："+label)
	else:
		ng += 1
		print("NG：%s（期待 %s 実際 %s）" % [label,expected,actual])

# キーをエディターに送る。
func press(k: Key,ctrl := false,alt := false) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = k
	event.ctrl_pressed = ctrl
	event.alt_pressed = alt
	ed._unhandled_input(event)

# 指定マスの間をドラッグする。
func stroke(a: Vector2i,b: Vector2i) -> void:
	ed._hover = a
	ed._begin_stroke()
	ed._hover = b
	# 地形の範囲選択は、画面のドラッグで投影し直した終点を受け取る。
	if ed.mode == "terrain" and ed.selection_tool().dragging: ed.selection_tool().drag_to(b)
	ed._end_stroke()

# 地図を比較できる文字列にする。
func snapshot() -> String:
	return ed.BattleMap.dict_to_text(ed.map.to_dict())

# 初期化後、独立した地図で一通りの操作を試す。
func _initialize() -> void:
	ed = load("res://scenes/editor.tscn").instantiate()
	ed.files.recent_path = "user://task001_recent_%d.json" % Time.get_ticks_usec()
	root.add_child(ed)
	await process_frame
	await process_frame
	ed._open_dict(ed.BattleMap.blank_dict(96,64))
	var m = ed.map
	ed.begin_edit()
	ed.set_cell(Vector2i.ZERO,"sand",17,1)
	ed.place_object("house",Vector2i(1,1))
	ed.map.points["地点"] = Vector2(1,1)
	ed.end_edit()
	# 高さと地形を一緒に写す。Alt+C は従来の矩形範囲を選ぶ。
	ed.set_mode("height")
	press(KEY_C,false,true)
	stroke(Vector2i.ZERO,Vector2i(4,3))
	var before := snapshot()
	press(KEY_C,true)
	var clip: Dictionary = ed.layer_ops.clip
	check("コピーの寸法",clip.size,Vector2i(5,4))
	check("コピーの角",[clip.heights[0],clip.terrain[0]],[17.0,"sand"])
	press(KEY_V,true)
	var stack = ed.layer_stack
	var pasted: Dictionary = stack.layers[stack.selected]
	check("新しいレイヤーを選ぶ",[stack.selected,pasted.name],[1,"貼り付け"])
	check("貼った全マス",pasted.heights==clip.heights and pasted.terrain==clip.terrain and pasted.influence==clip.influence,true)
	check("物と地点は地図に一つ",[m.objects.size(),m.points["地点"]],[1,Vector2(1,1)])
	var after := snapshot()
	press(KEY_Z,true)
	check("貼る前へ戻る",snapshot()==before and stack.layers.size()==1,true)
	press(KEY_Y,true)
	check("貼った後へ進む",snapshot()==after and stack.layers.size()==2,true)
	press(KEY_Z,true)
	ed.selection_tool().rect=Rect2i(0,0,5,4)
	press(KEY_X,true)
	check("切り取りで背景の高さと地形に戻す",[m.objects.size(),m.terrain[0],m.heights[0]],[1,ed._height_ui.background_terrain,0])
	press(KEY_Z,true)
	check("切り取りを戻す",snapshot()==before,true)
	ed.set_mode("terrain")
	press(KEY_C,false,true)
	stroke(Vector2i.ZERO,Vector2i(4,3))
	press(KEY_DELETE,false,true)
	check("削除で物を消す",m.objects.size(),0)
	press(KEY_Z,true)
	# 次の図形は、直前に物を選んだ5×4マスの外に描く。
	ed.apply_selection(EditorSelectionMask.new(Vector2i(m.width,m.height)),"選択を解除")
	press(KEY_T)
	var terrain = ed.tools[ed.tool_i]
	terrain.current = "sand"
	terrain.shape = 1
	before = snapshot()
	stroke(Vector2i(20,20),Vector2i(22,22))
	var rectangle := true
	for y in range(19,24):
		for x in range(19,24):
			rectangle = rectangle and ((m.terrain[m.idx(Vector2i(x,y))] == "sand") == Rect2i(20,20,3,3).has_point(Vector2i(x,y)))
	check("四角の内外",rectangle,true)
	terrain.shape = 3
	terrain.current = "water"
	stroke(Vector2i(20,20),Vector2i(20,20))
	check("連結部分だけ塗る",[m.terrain[m.idx(Vector2i(22,22))],m.terrain[0]],["water","sand"])
	press(KEY_Z,true)
	press(KEY_Z,true)
	check("四角を一度で戻す",snapshot()==before,true)
	terrain.shape = 2
	ed.brush = 0
	for shift in [false,true]:
		var a := Vector2i(20,20)
		var b := Vector2i(30,22)
		var ev := InputEventKey.new()
		ev.keycode = KEY_SHIFT
		ev.pressed = shift
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
		stroke(a,b)
		check("直線の両端（Shift %s）" % shift,[m.terrain[m.idx(a)],m.terrain[m.idx(Shapes.snapped(a,b) if shift else b)]],["water","water"])
		press(KEY_Z,true)
		ev = ev.duplicate()
		ev.pressed = false
		Input.parse_input_event(ev)
		Input.flush_buffered_events()
	before = snapshot()
	Resize.resize(ed,Vector2i(120,80),Vector2i(2,2),"grass",4,false)
	m = ed.map
	check("右下基準でマス・物・地点を移す",[m.h_at(Vector2i(24,16)),m.objects[0].x,m.objects[0].y,m.points["地点"]],[17,25,17,Vector2(25,17)])
	press(KEY_Z,true)
	check("寸法と中身を戻す",snapshot()==before,true)
	Resize.resize(ed,Vector2i(8,8),Vector2i(2,2),"grass",4,false)
	check("縮小で物・地点を削除",[ed.map.objects.size(),ed.map.points.size()],[0,0])
	var file := "user://task001_check_%d.json" % Time.get_ticks_usec()
	ed._save(file)
	check("保存ファイルを作成",FileAccess.file_exists(file),true)
	check("最近の先頭",ed.files.paths.front(),file)
	ed.dirty = true
	ed._ask_new()
	var prompt = ed._ui.get_child(-1)
	check("未保存でも現在の地図を保って新規の寸法を選べる",prompt is ConfirmationDialog and prompt.title == "新しい地図" and ed.dirty,true)
	prompt.hide()
	prompt.canceled.emit()
	press(KEY_F1)
	var help = ed._ui.get_child(-1)
	check("F1の操作一覧",help is AcceptDialog and help.title == "操作の一覧",true)
	help.hide()
	help.confirmed.emit()
	Resize.ask(ed)
	var dialog = ed._ui.get_child(-1)
	check("寸法の設定画面",dialog is ConfirmationDialog and dialog.title == "地図の大きさ",true)
	dialog.hide()
	after = snapshot()
	ed._open_dict(ed.DataLoader.load_json(file))
	check("保存・再読込",snapshot()==after,true)
	ed.dirty = true
	ed.files.backup_dir = "user://task001_backups_%d" % Time.get_ticks_usec()
	for i in 21: ed.files.backup()
	check("バックアップを20件に保つ",DirAccess.get_files_at(ed.files.backup_dir).size(),20)
	check("バックアップ後も未保存",ed.dirty,true)
	var backup_path: String = ed.files.backup_dir.path_join(DirAccess.get_files_at(ed.files.backup_dir)[0])
	ed._open_path(backup_path,true)
	check("復元後は名前を付けて保存",ed.current_path,"")
	for f in DirAccess.get_files_at(ed.files.backup_dir): DirAccess.remove_absolute(ed.files.backup_dir.path_join(f))
	DirAccess.remove_absolute(ed.files.backup_dir)
	DirAccess.remove_absolute(file)
	ed._open_dict(ed.BattleMap.blank_dict(142,142))
	terrain.shape = 3
	stroke(Vector2i.ZERO,Vector2i.ZERO)
	check("20000マス超は変更なし",[ed.history.undo_count(),ed.map.terrain.count("grass")],[0,142*142])
	for path in DirAccess.get_files_at("res://data/maps"):
		if not path.ends_with(".json"): continue
		var source = ed.DataLoader.load_json("res://data/maps/"+path)
		var original_map = ed.BattleMap.new()
		original_map.setup(source,ed.data.terrains,ed.data.rules,ed.data.objects)
		var saved: String = ed.BattleMap.dict_to_text(original_map.to_dict())
		var reread = ed.BattleMap.new()
		reread.setup(JSON.parse_string(saved),ed.data.terrains,ed.data.rules,ed.data.objects)
		check("既存地図の往復 "+path,ed.BattleMap.dict_to_text(reread.to_dict())==saved,true)
	ed._open_path("res://data/maps/valley.json")
	print("計測地図：%d×%d" % [ed.map.width,ed.map.height])
	ed.zoom_i = 0
	ed._apply_zoom()
	ed.display.flags = 7
	var samples := []
	for i in 60:
		await process_frame
		samples.append(ed.display.elapsed_us)
	print("重ね描き（マイクロ秒）：",samples)
	print("結果：OK %d 件、NG %d 件" % [ok,ng])
	DirAccess.remove_absolute(ed.files.recent_path)
	quit(int(ng>0))
