# 停止中に枠の幅だけを変え、マスクあり／なしの画素が即時に入れ替わることを確かめる。
extends "res://tests/editor_portrait_frame.gd"

const PAUSED_AT := 0.4


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	folder = "user://portrait-frame-size-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var portrait := folder.path_join("portrait.png")
	var rig := folder.path_join("portrait.json")
	_check(_write_material(portrait, rig), "静止した下見に使う立ち絵を作る")
	var editor := MapEditor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	var shot := _shot(portrait)
	shot.tracks[0].frame = BOX.merged({"mode": "inside"}, true)
	editor.initial_data.events[0].nodes[0].shot = shot
	root.add_child(editor)
	await process_frame
	var panel := editor._open_events()
	var workbench = panel._shot
	var canvas: Control = workbench._canvas
	workbench.seek(PAUSED_AT)
	await process_frame

	for child in workbench._fields.get_children():
		if child is Button and child.text.contains("素材と時間"):
			child.pressed.emit()
			break
	var width := workbench.find_child("PortraitFrameWidth", true, false) as SpinBox
	if width == null:
		_check(false, "枠の幅を変更する入力欄がある")
		editor.free()
		_finish()
		return

	await _check_width(workbench, canvas, width, "マスクなし")
	workbench.shot.tracks[0].mask = {"kind": "rectangle", "x": 0, "y": 0, "width": 1920, "height": 1080}
	workbench.seek(PAUSED_AT)
	await _check_width(workbench, canvas, width, "マスクあり")

	editor.free()
	_finish()


# 上辺や下見時刻を動かさず、右辺を横切る胴体だけが消えて復元する。
func _check_width(workbench, canvas: Control, width: SpinBox, label: String) -> void:
	var full := _pixels(await _frame(), canvas)
	_check(_probe(full, BODY), label + "：初めは胴体と隣の立ち絵が見える")
	width.value = 60
	var narrow := _pixels(await _frame(), canvas)
	var frame: Dictionary = workbench.shot.tracks[0].frame
	_check(is_equal_approx(workbench.time, PAUSED_AT) and frame.width == 60 and _probe(narrow, BACK),
		label + "：固定時刻で幅だけを変えると胴体が消える")
	width.value = BOX.width
	var restored := _pixels(await _frame(), canvas)
	_check(is_equal_approx(workbench.time, PAUSED_AT) and _probe(restored, BODY),
		label + "：幅を戻すと同じコマで胴体が戻る")


# 枠の右辺をまたぐ胴体と、枠の影響を受けない次の立ち絵を読む。
func _probe(colors: PackedColorArray, body: Color) -> bool:
	return _colors(PackedColorArray([colors[1], colors[4]]), [body, FEET])
