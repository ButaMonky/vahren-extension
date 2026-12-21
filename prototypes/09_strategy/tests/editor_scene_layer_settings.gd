# 編集画面で、レイヤー設定の欄とシーンの設定の値が作品に入り、下見とタイムラインに効くかを確かめる。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Dialog := preload("res://scripts/strategy/cutscene_scene_dialog.gd")
var failed := 0
var passed := 0


func _initialize() -> void:
	_run.call_deferred()


func _settle() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗 ", label)


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	await _settle()
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var picture := {"id": "p", "kind": "portrait", "layer": 2, "start": 0.0, "end": 4.0, "source": "missing.png",
		"properties": {"x": 960.0, "y": 900.0, "scale": 1.0}}
	board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": [picture]})
	board._panel_layout._set_open("layer", true)
	await _settle()
	var layer = board._layer_panel
	layer.show_layer(2)
	await _settle()
	layer._fields.X.value = 150
	layer._fields["音量"].value = 40
	await _settle()
	_check(board.shot.get("layer_settings", {}).get("2", {}).get("x") == 150.0, "X を作品に書く")
	_check(board.shot.layer_settings["2"].volume == 40.0, "音量を作品に書く")
	board.seek(1.0)
	await _settle()
	var drawn: Dictionary = board._canvas._pose.portraits[0].pose if not board._canvas._pose.is_empty() and not board._canvas._pose.portraits.is_empty() else {}
	_check(not drawn.is_empty() and is_equal_approx(float(drawn.x), 1110.0), "下見の立ち絵が段の X だけ動く")
	_check(board.undo_edit() and board.shot.layer_settings["2"].volume == 100.0, "取り消しで音量が戻る")
	await _settle()
	_check(is_equal_approx(layer._fields["音量"].value, 100.0), "取り消すと欄も戻る")
	_check(board.undo_edit() and not board.shot.has("layer_settings"), "全部戻すと作品から消える")
	_check(board.redo_edit() and board.shot.layer_settings["2"].x == 150.0, "やり直し")
	board.shot.scene_settings = {"width": "1280", "height": "720", "rate": "30", "background": "#204060"}
	board._changed("シーンの設定")
	await _settle()
	_check(board._timeline.FPS == 30.0 and board.MARKER_FPS == 30.0, "フレームレートがタイムラインの刻みになる")
	var output: Rect2 = board._canvas.output_rect()
	_check(is_equal_approx(output.size.x / output.size.y, 1280.0 / 720.0), "下見の作品面は解像度の比")
	_check(board._preview_stage._clip.size.is_equal_approx(output.intersection(Rect2(Vector2.ZERO, board._canvas.size)).size), "下見の切り抜きもシーンの枠")
	board.seek(1.5)
	board.seek_display(1.5)
	await _settle()
	_check(board._status.left.contains("46 /"), "コマ番号は 30fps で数える")
	board.shot.scene_settings.rate = "24"
	board._changed("シーンの設定")
	_check(board._timeline.FPS == 24.0, "フレームレートを変えると目盛りも変わる")
	board.free()
	print("シーンとレイヤーの設定 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))
