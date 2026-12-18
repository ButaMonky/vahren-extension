# 情報パネルで技の絵・画像なしの札にマウス入力を送り、詳細表示の切り替えを調べる。
extends SceneTree
const ProfilePanel := preload("res://scripts/unit_profile_panel.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


func _click(cell: Control, button := MOUSE_BUTTON_LEFT) -> void:
	var point := cell.get_global_transform_with_canvas() * (cell.size * 0.5)
	for pressed in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = button
		event.position = point
		event.global_position = point
		event.pressed = pressed
		root.push_input(event, true)
	await process_frame
	await process_frame


func _run() -> void:
	root.size = Vector2i(1000, 850)
	var path := "user://check_detail.png"
	var image := Image.create_empty(24, 24, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLUE)
	image.save_png(path)
	var panel := ProfilePanel.new()
	root.add_child(panel)
	var data := {"name": "試験", "profile": {"skills": ["同名", "同名", "旧形式"],
		"skill_icons": [[path, {"path": path, "alpha": 80}], [], []],
		"skill_details": [{"func": "heal", "mp": "-100", "help": "$一番$[回復]"},
			{"func": "missile", "mp": "800", "range": "200", "help": "二番"}]}}
	panel.show_unit(data, {}, {})
	await process_frame
	await process_frame
	var detail = panel.find_child("SkillDetail", true, false)
	var grid: GridContainer = detail.get_parent().get_child(0)
	_check(not detail.visible, "選択前は閉じている")
	await _click(grid.get_child(0), MOUSE_BUTTON_RIGHT)
	_check(not detail.visible, "右クリックで誤って開かない")
	await _click(grid.get_child(0))
	_check(detail.visible and detail._title.text == "同名", "技の絵を押して開く")
	_check(detail._description.text == "一番\n[回復]" and detail._cost.text == "MP回復 100", "改行と負の消費")
	await _click(grid.get_child(1))
	_check(detail.visible and detail._description.text == "二番" and detail._cost.text == "消費MP 800　射程 200", "同名の札へ切り替える")
	await _click(grid.get_child(1))
	_check(not detail.visible, "選択中の技を再度押すと閉じる")
	await _click(grid.get_child(2))
	_check(detail.visible and detail._title.text == "旧形式" and not detail._cost.visible, "前の技の数値を残さない")
	await _click(detail.find_child("Dismiss", true, false))
	_check(not detail.visible, "閉じるボタン")
	await _click(grid.get_child(0))
	panel.show_unit({"name": "別の兵"}, {}, {})
	await process_frame
	_check(not panel.find_child("SkillDetail", true, false).visible, "兵を選び直すと解除")
	panel.queue_free()
	print("check_skill_detail: %d passed, %d failed" % [passed, failed])
	quit(1 if failed > 0 else 0)
