extends SceneTree
const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var good := 0
var bad := 0
var fold_fail := 0

# Godot 4.7.2 InputEvent C++ のデバイスラベル。OS通知そのものは合成しない。
const DEVICE_EMULATION := -1
const DEVICE_INTERNAL := -2

func _initialize() -> void:
	_run.call_deferred()

func wait_ui() -> void:
	for i in 5: await process_frame

func check(ok: bool, name: String) -> void:
	if ok: good += 1
	else:
		bad += 1
		print("CONTROL_FAIL ", name)

func click(control: Control, xy: Vector2, leave := false, after_down := Callable(),
		down_device := 0, up_device := 0) -> void:
	var point := control.get_global_transform_with_canvas() * xy
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion, true)
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.device = down_device if down else up_device
		var dest := point + Vector2(0, 96) if leave and not down else point
		if leave and not down:
			var travel := InputEventMouseMotion.new()
			travel.position = dest
			travel.global_position = dest
			travel.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(travel, true)
		ev.position = dest
		ev.global_position = dest
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(ev, true)
		if down and after_down.is_valid(): after_down.call()
		await process_frame
	await wait_ui()

func key(k: Key) -> void:
	for down in [true, false]:
		var e := InputEventKey.new()
		e.keycode = k
		e.pressed = down
		root.push_input(e, true)
	await wait_ui()

func run_case(b: Board, extent: Vector2i, mode: String) -> void:
	var p := "%s %s" % [extent, mode]
	var track_id := mode + str(extent.x)
	b.edit_shot({"duration":8.0,"layer_order":"free","tracks":[
		{"id":track_id,"kind":"text","start":0.0,"end":3.0,"layer":1,"properties":{"text":"ALPHA","y":522.0},
			"keys":{"x":[[0.0,100.0,"linear"],[1.0,240.0,"linear"],[2.0,500.0,"linear"]]}},
		{"id":"b","kind":"text","start":0.0,"end":3.0,"layer":2,"properties":{"text":"OTHER","y":640.0}}]})
	b.select_track(0)
	b.seek(0.4)
	await wait_ui()
	var base := b.shot.duplicate(true)
	var wants_change := mode in ["formula_fold", "start_formula_fold", "enter_fold", "leave_fold", "other_heading", "emulated_cancel", "internal_cancel", "emulated_fold"]
	var typed_formula := wants_change or mode in ["select_away", "seek_away", "escape_fold"]
	var side := 0 if mode == "start_formula_fold" else 1
	var wanted_value := 175.25 if side == 0 else 318.75
	var order: Array[String] = []
	var target: Button = b._inspector.groups.get("object",{}).get("button")
	check(is_instance_valid(target) and target.is_visible_in_tree() and not b._inspector.folded.get("object",false),p+" visible open heading")
	if not is_instance_valid(target):
		return
	if mode != "plain_fold":
		var n: SpinBox = b._property_rows.x.input.pair.get_child(side)
		await click(n.bar,n.bar.size * 0.5)
		check(n.get_line_edit().has_focus(),p+" endpoint focus")
		n.get_line_edit().focus_exited.connect(func(): order.append("field-exit"))
		n.get_line_edit().text = ("150+25.25" if side == 0 else "300+18.75") if typed_formula else ("240" if mode=="same_fold" else "1/0")
		if mode == "enter_fold" or mode == "escape_fold":
			await key(KEY_ENTER if mode=="enter_fold" else KEY_ESCAPE)
			target = b._inspector.groups.get("object",{}).get("button")
	if mode == "other_heading": target = b._inspector.master
	var old_head := target.get_instance_id()
	target.button_down.connect(func(): order.append("button-down"))
	target.button_up.connect(func(): order.append("button-up"))
	target.pressed.connect(func(): order.append("pressed"))
	target.tree_exiting.connect(func(): order.append("tree-exit"))
	var after_down := Callable()
	if mode == "select_away": after_down = b.select_track.bind(1)
	if mode == "seek_away": after_down = b.seek.bind(1.4)
	var start_device := DEVICE_EMULATION if mode == "emulated_fold" else 0
	var end_device := DEVICE_INTERNAL if mode == "internal_cancel" else (DEVICE_EMULATION if mode in ["emulated_cancel", "emulated_fold"] else 0)
	await click(target,target.size * 0.5,mode=="leave_fold",after_down,start_device,end_device)
	var closed_first: bool = b._inspector.folded.get("object",false)
	if mode in ["formula_fold", "start_formula_fold", "emulated_fold"]:
		if not closed_first:
			fold_fail += 1
			print("NG_FOLD_FIRST ",p)
		else:
			good += 1
	elif mode in ["leave_fold","other_heading","select_away","emulated_cancel","internal_cancel"]:
		check(not closed_first,p+" canceled/unrelated leaves fold untouched")
		if mode=="other_heading": check(not b._inspector.folded.get("all",false),p+" master behavior unchanged")
	else:
		check(closed_first,p+" heading changed on first click")
	check(b.get_edit_history().position == int(wants_change),p+" history count")
	var expected := base.duplicate(true)
	if wants_change: expected.tracks[0].keys.x[side][1] = wanted_value
	check(b.shot == expected and b._current().id==("b" if mode=="select_away" else track_id) and is_equal_approx(b.time,1.4 if mode=="seek_away" else 0.4),p+" single key and context")
	var now_head: Button = b._inspector.master if mode=="other_heading" else b._inspector.groups.get("object",{}).get("button")
	print("OBS ",p," closed=",closed_first," heading_replaced=",now_head.get_instance_id()!=old_head," raw=",b.shot.tracks[0].keys.x[side][1]," history=",b.get_edit_history().position," order=",order)
	if wants_change:
		check(b.undo_edit() and b.shot==base and b.get_edit_history().position==0,p+" one Undo")
		await wait_ui()
		check(b.redo_edit() and b.shot==expected and b.get_edit_history().position==1,p+" one Redo")
	await wait_ui()

func _run() -> void:
	for extent: Vector2i in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		await wait_ui()
		var b := Board.new()
		root.add_child(b)
		b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		var modes := ["plain_fold","same_fold","invalid_fold","enter_fold","formula_fold","start_formula_fold","leave_fold","other_heading","select_away","seek_away","escape_fold",
			"emulated_cancel","internal_cancel","emulated_fold"]
		if OS.get_cmdline_user_args().has("--release-boundary-only"):
			modes = ["formula_fold", "leave_fold", "emulated_cancel", "internal_cancel", "emulated_fold"]
		for mode in modes:
			await run_case(b,extent,mode)
		b.free()
		await wait_ui()
	print("テキスト見出しの入力確定 成功 %d 件、失敗 %d 件" % [good,bad+fold_fail])
	print("FOLD_CLOSEOUT controls_bad=",bad," fold_first_bad=",fold_fail)
	quit(int(bad+fold_fail>0))
