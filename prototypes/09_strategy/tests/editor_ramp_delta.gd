# 坂の設定欄で高低差を変え、プレビューと地図に確定した各マスを照合する。
extends "res://tests/editor_number_slider.gd"


func _initialize() -> void:
	await launch()
	ed.set_mode("height")
	ed._height_ui.select_tool("ramp")
	ed.brush = 0
	var tool = ed.tools[ed.tool_i]
	var a := Vector2i(6, 8)
	var b := Vector2i(12, 8)
	var c := Vector2i(18, 8)
	ed.begin_edit()
	ed.set_cell(a, "", 19, -1)
	ed.end_edit()
	var delta: SpinBox = tool._end_spin
	check("坂の初期値は高低差＋20", delta.min_value == -255 and delta.value == 20)
	delta.value = 12
	draw_ramp(tool, a, b, 19, 31)
	draw_ramp(tool, b, c, 31, 43)
	delta.value = -9
	draw_ramp(tool, c, b, 43, 34)
	draw_ramp(tool, b, a, 34, 25)
	tool.snap_step = 6
	delta.value = 7
	draw_ramp(tool, a, b, 25, 32)
	delta.value = 255
	draw_ramp(tool, b, c, 32, 255)
	delta.value = -255
	draw_ramp(tool, c, b, 255, 0)
	delta.value = 0
	draw_ramp(tool, a, b, 25, 25)
	tool.snap_step = 1
	tool.end_h = 44
	draw_ramp(tool, b, c, 25, 44)
	if DisplayServer.get_name() != "headless":
		tool.ramp_relative=true
		tool.ramp_delta=8
		ed.split_view.set_enabled(true)
		ed.split_view.look_at(Vector2(15.5,16.5))
		await settle()
		var start:=Vector2i(8,16)
		var initial:int=ed.map.h_at(start)
		for kind:String in ["top","iso"]:
			var pane=ed.split_view.pane(kind)
			var end:=start+Vector2i(6,0)
			var a_px:Vector2=pane.global_position+pane.project_ground(Vector2(start)+Vector2.ONE*.5)
			var b_px:Vector2=pane.global_position+pane.project_ground(Vector2(end)+Vector2.ONE*.5)
			await motion(a_px,root.get_mouse_position())
			mouse(a_px,true)
			await settle()
			await motion(b_px,a_px,true)
			mouse(b_px,false)
			await settle()
			initial+=8
			check(kind+"の画面で前の高さから坂を8上げる",ed.map.h_at(end)==initial)
			start=end
	await finish("始点からの坂の高低差")


func draw_ramp(tool, a: Vector2i, b: Vector2i, start_height: int, end_height: int) -> void:
	ed._hover = a
	ed._begin_stroke()
	ed._hover = b
	var plan: Dictionary = tool.planned()
	var name_ := "%d → %d" % [start_height, end_height]
	if plan.get(a) != start_height or plan.get(b) != end_height:
		print("予告された高さ ", plan.get(a), " → ", plan.get(b), " 高低差 ", tool.ramp_delta)
	check(name_ + " の始点と終点を予告", plan.get(a) == start_height and plan.get(b) == end_height and tool.status_text().contains(name_))
	ed._end_stroke()
	check(name_ + " を地図に反映", ed.map.h_at(a) == start_height and ed.map.h_at(b) == end_height)
	check(name_ + " の全マスが予告と一致", plan.keys().all(func(cell): return ed.map.h_at(cell) == plan[cell]))
