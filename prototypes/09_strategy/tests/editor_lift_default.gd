extends "res://tests/editor_split_overlays.gd"
# #814：物を置く時の「浮かせる」。浮かせない時は 0 と「地面に置く」を出し、別の地図を開いたら物の定義に戻す。

func _initialize() -> void:
	await launch()
	ed.terrain_library_root = temp_dir.path_join("library")
	ed.replace_map(ed.BattleMap.blank_dict(30, 30), false)
	ed.set_mode("object")
	await settle()
	var tool = ed.tools[ed.tool_i]
	tool.current = "town_house_red"
	ed._select_tool(ed.tool_i)
	await settle()
	var lift_on := ed.find_child("ObjectLiftOn", true, false) as CheckBox
	var lift := ed.find_child("ObjectLift", true, false) as SpinBox
	check("物を置く欄に「浮かせる」がある", lift_on != null and lift != null)
	if lift_on == null or lift == null:
		await finish("浮かせる高さの既定")
		return
	check("浮かせない家：0 と「地面に置く」を出し、触れない", not lift_on.button_pressed and lift.value == 0 and lift.suffix == "（地面に置く）" and not lift.editable)
	lift_on.button_pressed = true
	check("浮かせるを入れると 30（60px）から始まる", lift.value == 30 and lift.suffix == "（60 px）" and ed.place_lift == 30)
	lift.value = 12
	check("値を変えると置く高さに入る", ed.place_lift == 12 and lift.suffix == "（24 px）")
	lift_on.button_pressed = false
	check("切ると 0・地面に置く・置く高さ 0", lift.value == 0 and ed.place_lift == 0 and lift.suffix == "（地面に置く）")
	lift_on.button_pressed = true
	ed._open_dict(ed.BattleMap.blank_dict(20, 20))
	await settle()
	check("別の地図を開くと、置く高さは物の定義のまま（-1）に戻る", ed.place_lift == -1)
	tool.current = "ad_balloon"
	ed._select_tool(ed.tool_i)
	await settle()
	lift_on = ed.find_child("ObjectLiftOn", true, false) as CheckBox
	lift = ed.find_child("ObjectLift", true, false) as SpinBox
	check("定義で浮く物（アドバルーン）は、入った状態で定義の高さを出す", lift_on != null and lift_on.button_pressed and lift.value == 40)
	await finish("浮かせる高さの既定")
