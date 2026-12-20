extends SceneTree
const ProfilePanel := preload("res://scripts/unit_profile_panel.gd")
const Pixels := "res://tests/fixture_2302_pixels.tres"
var viewport := SubViewport.new()

func _initialize() -> void:
	call_deferred("_run")

func _press(control: Control, button := MOUSE_BUTTON_LEFT) -> void:
	var center := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = center
	motion.global_position = center
	viewport.push_input(motion, true)
	for pressed in [true,false]:
		var click := InputEventMouseButton.new()
		click.button_index = button
		click.pressed = pressed
		click.position = center
		click.global_position = center
		viewport.push_input(click, true)
	await process_frame
	await process_frame

func _run() -> void:
	var is_candidate := not OS.get_cmdline_user_args().has("baseline")
	var results: Array[bool] = []
	viewport.size = Vector2i(1000, 800)
	root.add_child(viewport)
	var rows: Array = ["原作移植", "独自制作"]
	for first in [0,1]:
		var panel := ProfilePanel.new()
		viewport.add_child(panel)
		panel.position = Vector2(8,8)
		panel.size = Vector2(640,500)
		var orig := {"path":Pixels,"original_black_key":true}
		var authors := {"path":Pixels}
		panel.show_unit({"name":"試験", "profile":{
			"skills": [rows[first],rows[1-first]],
			"skill_icons": [[orig if first==0 else authors],[authors if first==0 else orig]],
			"skill_details":[{"id":str(first), "help":"一番目", "mp":"21","range":"33"},{"id":str(1-first), "help":"二番目", "mp":"42","range":"66"}],
		}},{},{})
		await process_frame
		await process_frame
		var column: VBoxContainer = panel._body.get_child(1).get_child(1)
		var grid: GridContainer = column.get_child(0)
		var detail = column.get_child(1)
		var c0: Control = grid.get_child(0)
		var c1: Control = grid.get_child(1)
		var p0: TextureRect = c0.get_child(0)
		var p1: TextureRect = c1.get_child(0)
		var original := p0 if first==0 else p1
		var author := p1 if first==0 else p0
		var old := author.texture.get_image().get_pixel(0,0)
		results.append(not detail.visible)
		await _press(c0,MOUSE_BUTTON_RIGHT)
		results.append(not detail.visible)
		await _press(c0)
		results.append(detail.visible and detail._selected==c0 and detail._title.text==rows[first] and detail._cost.text.begins_with("消費MP 21") and detail._description.text=="一番目" and c0.get_child_count()==2)
		await _press(c1)
		results.append(detail.visible and detail._selected==c1 and detail._title.text==rows[1-first] and detail._cost.text.begins_with("消費MP 42") and detail._description.text=="二番目" and c0.get_child_count()==1 and c1.get_child_count()==2)
		await _press(c1)
		results.append(not detail.visible and c1.get_child_count()==1)
		await _press(c0)
		var dismiss: Control = detail.find_child("Dismiss",true,false)
		await _press(dismiss)
		results.append(not detail.visible and c0.get_child_count()==1)
		var a := author.texture.get_image().get_pixel(0,0)
		var b := original.texture.get_image().get_pixel(0,0)
		results.append(a == old and a == Color.BLACK and b.a == (0.0 if is_candidate else 1.0))
		results.append((author.texture != original.texture) == is_candidate and c0.size==Vector2(32,32) and c1.size==Vector2(32,32))
		print("2302 viewport click first=",first," raw=",a," original=",b," details=",results.slice(first*8,(first+1)*8))
		panel.queue_free()
		await process_frame
	print("2302 viewport checks=",results.count(true),"/",results.size())
	quit(0 if not results.has(false) else 1)
