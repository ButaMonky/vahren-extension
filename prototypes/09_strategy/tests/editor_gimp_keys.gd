# TASK-056。地図へ届けた実際のキー・クリックと、変更されたマスを照合する。
extends "res://tests/editor_menu_merge.gd"

const TOOL_KEYS := [
	[KEY_R, false, "rect"], [KEY_E, false, "ellipse"], [KEY_F, false, "free"],
	[KEY_U, false, "fuzzy"], [KEY_O, true, "by_color"], [KEY_I, false, "scissors"],
	[KEY_B, true, "fill"], [KEY_G, false, "gradient"], [KEY_N, false, "pencil"],
	[KEY_P, false, "brush"], [KEY_E, true, "eraser"], [KEY_A, false, "airbrush"],
	[KEY_K, false, "ink"], [KEY_C, false, "stamp"], [KEY_H, false, "heal"],
	[KEY_U, true, "blur"], [KEY_S, false, "smudge"], [KEY_D, true, "dodge"],
	[KEY_M, false, "move"], [KEY_C, true, "crop"], [KEY_R, true, "rotate"],
	[KEY_S, true, "scale"], [KEY_H, true, "shear"], [KEY_F, true, "flip"],
	[KEY_B, false, "path"], [KEY_O, false, "pick"], [KEY_M, true, "ruler"],
	[KEY_Z, false, "zoom"],
]

func _initialize() -> void:
	await settle()
	root.mode = Window.MODE_WINDOWED
	root.borderless = true
	root.size = Vector2i(1920, 1080)
	var old_pointer := root.get_mouse_position()
	temp_dir = OS.get_temp_dir().path_join("vahren-056-%d-%d" % [OS.get_process_id(),Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(temp_dir)
	node_added.connect(intercept_dialog)
	await start_editor()
	await fresh_map()
	await swatches()
	await tool_keys()
	await straight_lines()
	await selection_mouse()
	await editing_keys()
	await navigation()
	await command_search_and_help()
	root.warp_mouse(old_pointer)
	ed.queue_free()
	await settle()
	for file in DirAccess.get_files_at(temp_dir): DirAccess.remove_absolute(temp_dir.path_join(file))
	DirAccess.remove_absolute(temp_dir)
	print("GIMP 式のキー操作の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)

func fresh_map() -> void:
	ed.replace_map(ed.BattleMap.blank_dict(32, 24), false)
	ed.set_mode("height")
	ed.set_view_mode("top")
	ed.camera.zoom = Vector2.ONE
	ed.look_at_cell(Vector2(16, 12))
	ed.camera.force_update_scroll()
	ed._set_brush(0)
	await settle()

func pos_at(cell: Vector2i) -> Vector2:
	return ed.get_canvas_transform() * ed.to_screen(cell.x + 0.5, cell.y + 0.5, ed.map.h_at(cell))

# 押下中のマウスボタンと修飾キーをモーションにも伝える。
func motion(pos: Vector2, previous: Vector2, held := false, ctrl := false, shift := false, alt := false) -> void:
	root.warp_mouse(pos)
	await settle()
	var event := InputEventMouseMotion.new()
	event.position = pos
	event.global_position = pos
	event.relative = pos - previous
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.alt_pressed = alt
	root.push_input(event, true)
	await settle()

func mouse(pos: Vector2, down: bool, ctrl := false, shift := false, alt := false, which := MOUSE_BUTTON_LEFT) -> void:
	var event := InputEventMouseButton.new()
	event.position = pos
	event.global_position = pos
	event.button_index = which
	event.button_mask = MOUSE_BUTTON_MASK_LEFT if down and which == MOUSE_BUTTON_LEFT else 0
	event.pressed = down
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	event.alt_pressed = alt
	root.push_input(event, true)

func tap(pos: Vector2, ctrl := false, shift := false) -> void:
	await motion(pos, root.get_mouse_position(), false, ctrl, shift)
	mouse(pos, true, ctrl, shift)
	mouse(pos, false, ctrl, shift)
	await settle()

func key_state(code: Key, down: bool, ctrl := false, shift := false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	event.ctrl_pressed = ctrl
	event.shift_pressed = shift
	Input.parse_input_event(event)
	await settle()

# 四角から本物の窓を開き、実際の数値入力欄で確定する。
func change_swatch(back: bool, delta: int) -> void:
	var control := ed.find_child("BackgroundHeight" if back else "ForegroundHeight", true, false) as Button
	if not control:
		check("高さの四角を押せる", false)
		return
	await tap(control.get_global_rect().get_center())
	var win := dialog("背景の高さ" if back else "描画の高さ")
	if not win: return
	var spin := win.find_child("RelativeHeight", true, false) as SpinBox
	if spin:
		spin.get_line_edit().text = str(delta)
		spin.apply()
		win.confirmed.emit()
		win.hide()
	else: check("高さを打ち込む数値欄", false)
	await settle()

func swatches() -> void:
	var ui = ed._height_ui
	var sea: int = ui.sea_level()
	var fg := ed.find_child("ForegroundHeight", true, false) as Button
	var bg := ed.find_child("BackgroundHeight", true, false) as Button
	check("初期は基準+16と基準", ui.foreground_height == sea + 16 and ui.background_height == sea)
	check("四角の普段の数字は海面との差", fg != null and bg != null and fg.text.contains("+16") and bg.text.contains("0"))
	if fg and bg:
		check("マウスを乗せると相対値と絶対値を併記", fg.tooltip_text.contains("+16〔%d〕" % (sea + 16)) and bg.tooltip_text.contains("0〔%d〕" % sea))
		var lighter := fg.get_theme_stylebox("normal") as StyleBoxFlat
		var darker := bg.get_theme_stylebox("normal") as StyleBoxFlat
		check("四角は無彩色で高い方が明るい", lighter != null and darker != null and lighter.bg_color.s < 0.01 and darker.bg_color.s < 0.01 and lighter.bg_color.v > darker.bg_color.v)
	await change_swatch(false, 23)
	await change_swatch(true, -6)
	check("異なる符号の数値を入力できる", ui.foreground_height == sea + 23 and ui.background_height == sea - 6)
	await key(KEY_X)
	check("X は前景・背景を交換", ui.foreground_height == sea - 6 and ui.background_height == sea + 23)
	await key(KEY_D)
	check("D は双方を初期値に戻す", ui.foreground_height == sea + 16 and ui.background_height == sea)
	await change_swatch(false, 21)
	for pair in [[KEY_A,false], [KEY_B,true], [KEY_G,false]]:
		await key(pair[0],false,pair[1])
		var cell := Vector2i(15,12)
		ed.set_cell(cell,"",4,-1)
		if ui.selected_id == "airbrush":
			var flow := ui._preview.find_child("AirFlow",true,false) as SpinBox
			flow.value = 100
		if ui.selected_id == "gradient":
			var start := pos_at(cell)
			var end := pos_at(cell + Vector2i(3,0))
			await motion(start,root.get_mouse_position())
			mouse(start,true)
			await motion(end,start,true)
			mouse(end,false)
			await settle()
		else:
			await tap(pos_at(cell))
		check("描く道具は描画の高さを使う：" + ui.selected_id, ed.map.h_at(cell) == sea + 21)
	ed.set_cell(Vector2i(15,12),"",4,-1)
	await key(KEY_P)
	var h = ed.tools[ed._tool_numbers.tool_height]
	h.mode = 2
	h.strength = 1.0
	await tap(pos_at(Vector2i(15, 12)))
	check("ブラシのそろえる高さが描画の高さにつながる", ed.map.h_at(Vector2i(15,12)) == sea + 21)
	ed.set_mode("terrain")
	await settle()
	for back in [false, true]:
		var square := ed.find_child("BackgroundHeight" if back else "ForegroundHeight", true, false) as Button
		check("地形を塗る道具でも四角を表示", square != null and square.is_visible_in_tree())
		if not square: continue
		await tap(square.get_global_rect().get_center())
		var win := dialog("背景の地形" if back else "描画の地形")
		if not win: continue
		var picker := win.find_child("TerrainChoice", true, false) as OptionButton
		if picker and picker.item_count >= 2:
			var idx := (picker.selected + 1) % picker.item_count
			var chosen: String = picker.get_item_metadata(idx)
			picker.select(idx)
			picker.item_selected.emit(idx)
			win.confirmed.emit()
			win.hide()
			await settle()
			if not back:
				check("描画の地形が既存の選択に反映", ed.tools[ed._tool_numbers.tool_terrain].current == chosen)
			else:
				await tap(square.get_global_rect().get_center())
				win = dialog("背景の地形")
				if win:
					picker = win.find_child("TerrainChoice", true, false) as OptionButton
					check("背景の地形を再び開くと選択を保持", picker.get_item_metadata(picker.selected) == chosen)
					await close_dialog(win)
		else: check("地形から二種以上選べる", false)
	ed.set_mode("height")
	await settle()

func tool_keys() -> void:
	for spec in TOOL_KEYS:
		await key(spec[0], false, spec[1])
		check("道具キー %s%s → %s" % ["Shift+" if spec[1] else "", OS.get_keycode_string(spec[0]), spec[2]], ed.mode == "height" and ed._height_ui.selected_id == spec[2])

# 下見で地図を書き換えず、クリック時に線を確定し、確定後の始点から次の線をつなぐ。
func straight_lines() -> void:
	await fresh_map()
	await key(KEY_N)
	var a := Vector2i(8,10)
	var b := Vector2i(14,10)
	var c := Vector2i(14,14)
	var ui = ed._height_ui
	var height: int = ui.foreground_height
	await tap(pos_at(a))
	check("普通の鉛筆で描画の高さになる", ed.map.h_at(a) == height)
	var before := ed.map.heights.duplicate()
	await key_state(KEY_SHIFT, true, false, true)
	await motion(pos_at(b), pos_at(a), false, false, true)
	check("直線の下見は地図を変えず長さと角度を表示", ed.map.heights == before and ed._status.text.contains("長さ") and ed._status.text.contains("6") and ed._status.text.contains("角度") and ed._status.text.contains("0°"))
	await tap(pos_at(b), false, true)
	var all := true
	for x in range(a.x, b.x+1): all = all and ed.map.h_at(Vector2i(x,a.y)) == height
	check("Shiftで横の二点間の全マスが描ける", all)
	await tap(pos_at(c), false, true)
	all = true
	for y in range(b.y,c.y+1): all = all and ed.map.h_at(Vector2i(c.x,y)) == height
	check("続くShiftで直前の終点から全マスがつながる", all)
	# (10,5)は26.565度。15度刻みで30度なら(10,6)付近に達し、未補正の点には達しない。
	var raw := c + Vector2i(10,5)
	await key_state(KEY_CTRL, true, true, true)
	await motion(pos_at(raw), pos_at(c), false, true, true)
	check("Ctrl+Shiftの下見は30度", ed._status.text.contains("30°"))
	await tap(pos_at(raw), true, true)
	await key_state(KEY_CTRL, false, false, true)
	await key_state(KEY_SHIFT, false)
	var snapped := c + Vector2i(10,6)
	check("Ctrl+Shiftで30度の終点に描き、補正前の終点は平地", ed.map.h_at(snapped) == height and ed.map.h_at(raw) == 4)
	var sample := Vector2i(12,9)
	ed.set_cell(sample,"",37,-1)
	ed.flush()
	await tap(pos_at(sample), true)
	check("Ctrl+クリックでその高さを前景に吸い取る", ui.foreground_height == 37 and ed.map.h_at(sample) == 37)
	await key(KEY_E,false,true)
	ed.set_cell(sample,"",51,-1)
	ed.flush()
	await tap(pos_at(sample), true)
	check("消しゴムのスポイトは背景だけを更新", ui.background_height == 51 and ui.foreground_height == 37 and ed.map.h_at(sample) == 51)
	await tap(pos_at(sample))
	check("消しゴムは高さ0にする", ed.map.h_at(sample) == 0)
	await key(KEY_P)
	ed._set_brush(2)
	await key(KEY_BRACKETLEFT)
	check("[ は半径をひとつ減らす", ed.brush == 1)
	await key(KEY_BRACKETRIGHT)
	check("] は半径をひとつ増やす", ed.brush == 2)


# 始める前の修飾は演算を選び、押し始めたあとの修飾は形を変える。
func selection_mouse() -> void:
	await fresh_map()
	await key(KEY_R)
	var start := pos_at(Vector2i(13,10))
	var finish := pos_at(Vector2i(16,12))
	for spec in [[false,false,"replace"],[false,true,"add"],[true,false,"subtract"],[true,true,"intersect"]]:
		await motion(start,root.get_mouse_position())
		mouse(start, true, spec[0], spec[1])
		check("選択を始める前の修飾：" + spec[2], ed.paint_input.selection_modifiers.get("mode") == spec[2])
		mouse(start, false, spec[0], spec[1])
		await settle()
	for spec in [[false,true,"constrain"],[true,false,"center"]]:
		await motion(start,root.get_mouse_position())
		mouse(start,true)
		var mod_key: Key = KEY_CTRL if spec[0] else KEY_SHIFT
		await key_state(mod_key,true,spec[0],spec[1])
		await motion(finish,start,true,spec[0],spec[1])
		check("選択を始めた後の修飾：" + spec[2], ed.paint_input.selection_modifiers.get(spec[2],false))
		mouse(finish,false,spec[0],spec[1])
		await key_state(mod_key,false)
		await settle()
	await motion(start,finish)
	mouse(start,true,false,false,true)
	await motion(finish,start,true,false,false,true)
	check("Altドラッグは選択の形を動かす入力", ed.paint_input.selection_modifiers.get("move",false))
	mouse(finish,false,false,false,true)
	await settle()
	var cam := ed.camera.position
	await key_state(KEY_SPACE,true)
	await motion(start,finish)
	mouse(start,true)
	await motion(finish,start,true)
	mouse(finish,false)
	await key_state(KEY_SPACE,false)
	check("Spaceを押しながらドラッグすると画面が動く", ed.camera.position.distance_to(cam) > 0.1)

# 範囲内・直外を比べ、選択の演算と編集の効いた場所を区別する。
func editing_keys() -> void:
	await fresh_map()
	var selection = ed.selection_tool()
	var p := Vector2i(13,10)
	var q := p + Vector2i.RIGHT
	var outside := p + Vector2i.DOWN
	await key(KEY_A,true)
	check("Ctrl+Aで地図の全マスを選択", selection.rect == Rect2i(0,0,ed.map.width,ed.map.height))
	await key(KEY_I,true)
	check("全選択をCtrl+Iで反転すると空", not selection.rect.has_area())
	await key(KEY_A,true)
	await key(KEY_A,true,true)
	check("Ctrl+Shift+Aで全解除", not selection.rect.has_area())
	var heights := ed.map.heights.duplicate()
	await key(KEY_DELETE)
	check("選択のないDeleteは何もしない", heights == ed.map.heights)
	selection.rect = Rect2i(p,Vector2i(2,1))
	await key(KEY_I,true)
	await key(KEY_COMMA,true)
	check("一部を反転して塗ると矩形の外だけ描画の高さ", ed.map.h_at(p) == 4 and ed.map.h_at(outside) == ed._height_ui.foreground_height)
	await key(KEY_I,true)
	await key(KEY_PERIOD,true)
	check("Ctrl+. は範囲内だけ背景の高さで塗る", ed.map.h_at(p) == ed._height_ui.background_height and ed.map.h_at(q) == ed._height_ui.background_height and ed.map.h_at(outside) == ed._height_ui.foreground_height)
	await key(KEY_COMMA,true)
	check("Ctrl+, は範囲内の両マスを描画の高さで塗る", ed.map.h_at(p) == ed._height_ui.foreground_height and ed.map.h_at(q) == ed._height_ui.foreground_height)
	await key(KEY_C,true)
	await key(KEY_DELETE)
	check("Deleteは選択の中だけ高さ0", ed.map.h_at(p) == 0 and ed.map.h_at(q) == 0 and ed.map.h_at(outside) != 0)
	await motion(pos_at(outside),root.get_mouse_position())
	for down in [true,false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_V
		ev.physical_keycode = KEY_V
		ev.ctrl_pressed = true
		ev.alt_pressed = true
		ev.pressed = down
		root.push_input(ev,true)
	await settle()
	check("Ctrl+Alt+Vはマウス位置と異なる元の位置に貼る", ed.map.h_at(p) == ed._height_ui.foreground_height and ed.map.h_at(q) == ed._height_ui.foreground_height and not selection.pasting)
	var visible: bool = selection.selection_visible
	await key(KEY_T,true)
	check("Ctrl+Tは選択を保って表示を切り替える", selection.selection_visible != visible and selection.rect == Rect2i(p,Vector2i(2,1)))
	await key(KEY_Q,false,true)
	check("Shift+Qでクイックマスクの項目に届く", ed._notice.contains("クイックマスク"))

func navigation() -> void:
	await fresh_map()
	var start := ed.camera.position
	for pair in [[KEY_LEFT,Vector2.LEFT], [KEY_RIGHT,Vector2.RIGHT], [KEY_UP,Vector2.UP], [KEY_DOWN,Vector2.DOWN]]:
		ed.camera.position = start
		await key(pair[0])
		var step := ed.camera.position - start
		check("矢印が示す方向に画面が動く：" + OS.get_keycode_string(pair[0]), step.length() > 0 and step.normalized().dot(pair[1]) > 0.99)
		ed.camera.position = start
		await key(pair[0],false,true)
		check("Shiftで同方向の移動が速くなる：" + OS.get_keycode_string(pair[0]), (ed.camera.position-start).dot(pair[1]) > step.length())
	var mid := ed._map_space.get_global_rect().get_center()
	await motion(mid,root.get_mouse_position())
	for which in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var sign_x := -1 if which == MOUSE_BUTTON_WHEEL_UP else 1
		var before := ed.camera.position
		var zoom := ed.camera.zoom
		mouse(mid,true,false,false,false,which)
		mouse(mid,false,false,false,false,which)
		await settle()
		var delta := ed.camera.position-before
		check("ホイールで縦に移動", delta.y*sign_x > 0 and delta.x == 0 and zoom == ed.camera.zoom)
		before = ed.camera.position
		mouse(mid,true,false,true,false,which)
		mouse(mid,false,false,true,false,which)
		await settle()
		delta = ed.camera.position-before
		check("Shift+ホイールで横に移動", delta.x*sign_x > 0 and delta.y == 0 and zoom == ed.camera.zoom)
	ed.camera.zoom = Vector2.ONE
	ed.zoom_i = 0
	mouse(mid,true,true,false,false,MOUSE_BUTTON_WHEEL_UP)
	mouse(mid,false,true,false,false,MOUSE_BUTTON_WHEEL_UP)
	await settle()
	var enlarged := ed.camera.zoom
	check("Ctrl+ホイール上で拡大", enlarged.x > 1)
	mouse(mid,true,true,false,false,MOUSE_BUTTON_WHEEL_DOWN)
	mouse(mid,false,true,false,false,MOUSE_BUTTON_WHEEL_DOWN)
	await settle()
	check("Ctrl+ホイール下で縮小", ed.camera.zoom == Vector2.ONE)
	await key(KEY_QUOTELEFT)
	check("バッククォートで直前の倍率に戻る", ed.camera.zoom == enlarged)
	var old_mode := root.mode
	await key(KEY_F11)
	check("F11で全画面", root.mode in [Window.MODE_FULLSCREEN,Window.MODE_EXCLUSIVE_FULLSCREEN])
	await key(KEY_F11)
	check("F11でもとの窓に戻る", root.mode == old_mode)

# 仮ファイルに保存し、検索の結果を選んだ効果をファイルの中身で確認する。
func command_search_and_help() -> void:
	var path := temp_dir.path_join("command.json")
	ed._save(path)
	ed.map.name = "検索して保存を実行"
	await key(KEY_SLASH)
	var win := dialog("コマンドの検索")
	if win:
		var query := win.find_child("CommandQuery",true,false) as LineEdit
		var results := win.find_child("CommandResults",true,false) as ItemList
		if query and results:
			query.text = "保存"
			query.text_changed.emit("保存")
			query.grab_focus()
			await settle()
			check("コマンド名で候補を絞る", results.item_count > 0 and results.get_item_text(0).contains("保存"))
			for down in [true,false]:
				var enter := InputEventKey.new()
				enter.keycode = KEY_ENTER
				enter.physical_keycode = KEY_ENTER
				enter.pressed = down
				root.push_input(enter,true)
			await settle()
			check("検索結果をEnterで選ぶと一時ファイルを実際に保存", FileAccess.get_file_as_string(path).contains(ed.map.name))
		else: check("検索に入力欄と候補欄がある",false)
		if is_instance_valid(win) and win.visible: await close_dialog(win)
	await key(KEY_F1)
	win = dialog("操作の一覧")
	if win:
		var captions := ""
		for label: Label in win.find_children("*","Label",true,false): captions += label.text + "\n"
		captions = captions.replace("＋","+").replace(" ","").to_upper()
		for expected in ["ALT+1","ALT+G","ALT+I","ALT+SHIFT+I","ALT+U","ALT+DELETE","WASD→矢印","ホイール→CTRL+ホイール",
				"ALT+O","ALT+E","ALT+H","ALT+C","ALT+P","ALT+R","ALT+Z","ALT+B","ALT+K","ALT+M"]:
			check("操作の一覧に移したキー：" + expected, captions.contains(expected))
		await close_dialog(win)

