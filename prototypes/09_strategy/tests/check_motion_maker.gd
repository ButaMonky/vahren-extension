# 骨と動きの編集画面を実際に開き、キャンバスとタイムラインの入力から保存まで確かめる。
extends SceneTree

const Maker := preload("res://scripts/editor/motion_maker.gd")
const Rig := preload("res://scripts/motion_rig.gd")
const Timeline := preload("res://scripts/editor/motion_rig_timeline.gd")
const Ease := preload("res://scripts/editor/motion_ease_editor.gd")

var ok := 0
var ng := 0

func _initialize() -> void:
	_run.call_deferred()

func _verify(caption: String, success: bool) -> void:
	if success:
		ok += 1
	else:
		ng += 1
		print("NG ", caption)

func _settle() -> void:
	for i in range(3):
		await process_frame

func _mouse(panel: Control, from: Vector2, to: Vector2) -> void:
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = from
	panel._gui_input(press)
	var drag := InputEventMouseMotion.new()
	drag.position = to
	drag.button_mask = MOUSE_BUTTON_MASK_LEFT
	panel._gui_input(drag)
	press = InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.position = to
	panel._gui_input(press)
	await _settle()

func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var editor: Node = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await _settle()
	var original: Dictionary = editor.map.to_dict()
	editor.set_mode("motion_maker")
	await _settle()
	var maker: Maker = editor.motion_maker
	var canvas: Control = maker._canvas
	var timeline: Timeline = maker._timeline
	_verify("見本を読み、組み立てを表示", maker.is_visible_in_tree() and not maker.moving and not maker.draft.parts.is_empty())
	_verify("起動直後は動きの時間軸を隠す", not timeline.is_visible_in_tree())
	_verify("試験戦闘へのボタン", not maker._toolbar.find_children("*", "Button", false, false).filter(func(b: Button): return b.text == "試験戦闘で確認").is_empty())
	_verify("1920×1080 に各部が収まる", Rect2(Vector2.ZERO, Vector2(root.size)).encloses(maker.get_global_rect()))

	var near: Array = maker.current_pose().parts
	maker._change_facing("far")
	var far: Array = maker.current_pose().parts
	_verify("手前・奥で絵または順序が変わる", near != far)
	maker._change_facing("near")
	maker._change_phase("motion")
	maker._select_clip("walk")
	await _settle()
	var rest: Dictionary = maker.current_pose().bones
	var start := Vector2(Timeline.LABEL_SPACE, 10)
	var stop := Vector2(timeline._x(maker.length_seconds() * 0.33), 10)
	await _mouse(timeline, start, stop)
	_verify("再生位置のドラッグで直ちに姿勢が変わる", maker.playhead > 0.1 and maker.current_pose().bones != rest)
	_verify("動きの画面では時間軸を表示", timeline.is_visible_in_tree())

	maker._select_clip("spear")
	maker.seek(0.32)
	await _settle()
	var initial: Vector2 = maker.current_pose().spear.target
	var position: Vector2 = canvas._view() * initial
	await _mouse(canvas, position, position + Vector2(24, -13))
	var moved: Vector2 = maker.current_pose().spear.target
	_verify("終点のハンドルをドラッグで動かす", moved.x > initial.x and moved.y < initial.y)
	maker.undo()
	_verify("終点のドラッグは一回の操作で戻る", maker.current_pose().spear.target == initial)
	maker.redo()
	_verify("終点をやり直す", maker.current_pose().spear.target == moved)
	maker.select_key("extension", 0)
	var eases := maker._inspector.get_children().filter(func(child: Node): return child is Ease)
	_verify("槍の伸びに区間のイージングを表示", eases.size() == 1)
	if not eases.is_empty():
		var ease: Ease = eases[0]
		ease.drag_to(0, Vector2(0.35, 0.60))
		ease.finish_drag()
		var key: Array = maker.lane_keys("extension")[0]
		_verify("イージングの編集がキーに保存される", key.size() == 4 and key[2] == "curve")

	maker._change_phase("setup")
	maker.add_bone()
	var new_bone: String = maker.bone_id
	var bones: Dictionary = maker.current_pose().bones
	_verify("親付きの骨を追加", bones.has(new_bone))
	var normal_image: String = maker.draft.parts[0].image
	var count: int = maker.draft.parts.size()
	maker.add_part(normal_image)
	_verify("選んだ骨に PNG を追加", maker.draft.parts.size() == count + 1 and maker.draft.parts.back().bone == new_bone)
	maker._write_component(3.0, maker.draft.parts.back().pivot, 0)
	_verify("PNG の軸を数値編集", maker.draft.parts.back().pivot[0] == 3.0)
	var base := "user://motion-maker-%s" % Time.get_ticks_usec()
	var path := base + ".json"
	maker._save_to(path)
	var saved := Rig.load_file(path)
	_verify("動きと全パーツを保存して読み直す", not saved.is_empty() and saved.parts.size() == count + 1)
	if not saved.is_empty():
		_verify("保存した画像は相対パスでも見つかる",
			not str(saved.parts.back().image).is_absolute_path() and FileAccess.file_exists(Rig.image_path(path, saved.parts.back().image)))
		for part: Dictionary in saved.parts:
			for key: String in ["image", "image_far"]:
				var image: String = part.get(key, "")
				if image.begins_with(base.get_file() + "_parts/"):
					DirAccess.remove_absolute(Rig.image_path(path, image))
		DirAccess.remove_absolute(base + "_parts")
	DirAccess.remove_absolute(path)
	editor.set_mode("height")
	await _settle()
	_verify("元の地図に変更を加えず戻る", editor.mode == "height" and not maker.is_visible_in_tree() and editor.map.to_dict() == original)
	editor.queue_free()
	await _settle()
	print("骨と動きの編集試験　成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
