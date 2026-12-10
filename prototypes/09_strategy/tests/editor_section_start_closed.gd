# #813：高さモードの断面の窓は閉じて始め、開いたときは筆の下の列を見せる。開いたら道具を替えても開いたまま。
extends SceneTree

const Commands := preload("res://scripts/editor/height_commands.gd")
var ok := 0
var ng := 0


func check(label: String, passed: bool) -> void:
	if passed: ok += 1
	else: ng += 1
	print("OK " if passed else "NG ", label)


func settle() -> void:
	for i in 4: await process_frame


func _initialize() -> void:
	await process_frame
	root.size = Vector2i(1920, 1080)
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	await settle()
	ed.set_mode("height")
	await settle()
	var dock: Control = ed.find_child("BottomDock", true, false)
	check("高さモードは断面の窓を閉じて始める", not dock.is_visible_in_tree())
	ed._hover = Vector2i(10, 25)
	Commands.run(ed, "section")
	await settle()
	check("ウィンドウ→断面の窓で開く", ed._section.is_visible_in_tree())
	check("初めて開いたら筆の下の列（y=25）を見せる", ed._section._row == 25)
	ed._select_tool(ed._tool_numbers.tool_select)
	await settle()
	ed._select_tool(ed._tool_numbers.tool_height)
	await settle()
	check("道具を替えても開いたまま", ed._section.is_visible_in_tree())
	ed._hover = Vector2i(3, 4)
	Commands.run(ed, "section")
	await settle()
	check("もう一度選ぶと閉じる", not dock.is_visible_in_tree())
	Commands.run(ed, "section")
	await settle()
	check("二回目に開いたときは作者の決めた列のまま", ed._section._row == 25)
	ed.queue_free()
	await settle()
	print("断面の窓の始め方の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
