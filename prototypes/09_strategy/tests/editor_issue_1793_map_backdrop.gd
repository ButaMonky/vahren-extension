# #1793 地図の遠景を実際に描いて確かめる（画面あり）。
#   通常戦闘：遠景は地形の奥に出て、パン・ズーム・窓の大きさの変更でも画面を覆ったまま動かない。遠景の無い旧地図は従来どおり。
#   マップエディター：斜め表示では地形の奥に出し、真上表示では出さない。
# 実行：xvfb-run -a -s "-screen 0 1920x1080x24" godot --audio-driver Dummy --path . --script res://tests/editor_issue_1793_map_backdrop.gd
# 画像を保存するときは環境変数 VAHREN_1793_CAPTURE に保存先のフォルダーを指定する。
extends SceneTree

const Backdrop := preload("res://scripts/map_backdrop.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const Sheets := preload("res://scripts/gimmick_sprite_assets.gd")
const MARK := Color(1.0, 0.0, 1.0)

var _passed := 0
var _failed := 0
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	_folder = ProjectSettings.globalize_path("user://issue-1793-draw-%d" % OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(_folder)
	var picked := _folder.path_join("sky.png")
	var image := Image.create_empty(640, 360, false, Image.FORMAT_RGBA8)
	image.fill(MARK)
	image.save_png(picked)
	var with_backdrop := _folder.path_join("遠景あり.json")
	var plain := _folder.path_join("遠景なし.json")
	var model := BattleMap.blank_dict(24, 20, "遠景の描画試験")
	_write(plain, BattleMap.dict_to_text(model))
	model[Backdrop.FIELD] = {"image": "./x.png"}
	model[Backdrop.SOURCE] = picked
	var plan := Backdrop.plan_map(model)
	_check(Sheets.write_sheets(plan.sheets, with_backdrop).is_empty(), "遠景の画像を地図の隣に置く")
	_write(with_backdrop, BattleMap.dict_to_text(model))
	await _battle(with_backdrop, true)
	await _battle(plain, false)
	await _editor(with_backdrop)
	print("issue_1793_map_backdrop_draw: RESULT ok=%d ng=%d" % [_passed, _failed])
	quit(int(_failed != 0))


func _battle(path: String, expect: bool) -> void:
	var bridge := root.get_node("Bridge")
	bridge.battle_request = {"stage": {"map": path, "_attack_team": 0, "_seed": 711,
		"sides": {"0": {"role": "attack", "dir": "west"}, "1": {"role": "defend"}},
		"squads": [{"team": 0, "leader": "soldier", "x": 3, "y": 3, "facing": [1, 0], "troops": [], "hold": true},
			{"team": 1, "leader": "soldier", "x": 20, "y": 16, "facing": [-1, 0], "troops": [], "hold": true}]}}
	change_scene_to_file("res://scenes/main.tscn")
	await scene_changed
	bridge.battle_request = {}
	var game := current_scene
	game.paused = true
	game.camera.position = game.view.map_center()
	await _draw()
	var shot := _shot("battle_" + ("backdrop" if expect else "plain"))
	var size := shot.get_size()
	# 地図の外周の暗い縁より外にある画面の隅
	var corners := [Vector2i(4, 150), Vector2i(4, size.y - 5), Vector2i(size.x - 5, size.y - 5)]
	if not expect:
		_check(not game.backdrop.visible and not _all_mark(shot, corners), "遠景の無い旧地図は画面の外側が従来の色のまま")
		_check(not _is_mark(shot.get_pixel(size.x / 2, size.y / 2)), "旧地図の中央は地形")
		await _leave(game)
		return
	_check(game.backdrop.visible and _all_mark(shot, corners), "地形の無い所に遠景が見える")
	_check(not _is_mark(shot.get_pixel(size.x / 2, size.y / 2)), "地形は遠景より手前に描く（画面中央は地形）")
	var placed := [game.backdrop.sprite.position, game.backdrop.sprite.scale]
	_check(_covers(game), "遠景が画面全体を覆う（1920×1080）")
	# パンとズーム：遠景は画面に固定したまま。
	for step in [[Vector2(5000, -3000), 0], [Vector2(-6000, 4000), 3], [Vector2(3000, 3000), 2]]:
		game.camera.position = game.view.map_center() + step[0]
		game.zoom_i = step[1]
		game._apply_zoom()
		await _draw()
		var panned := _shot("battle_pan_zoom%d" % step[1])
		_check([game.backdrop.sprite.position, game.backdrop.sprite.scale] == placed and _all_mark(panned, corners),
			"パン・ズームしても遠景の位置と大きさは変わらない（拡大 %d）" % game.camera.zoom.x)
	# 窓の大きさを変えても余白が出ない。
	for window: Vector2i in [Vector2i(1280, 1024), Vector2i(1600, 700), Vector2i(1920, 1080)]:
		root.size = window
		await _draw()
		await _draw()
		var resized := _shot("battle_resize_%dx%d" % [window.x, window.y])
		var s := resized.get_size()
		_check(_covers(game) and _all_mark(resized, [Vector2i(2, s.y - 3), Vector2i(s.x - 3, s.y - 3), Vector2i(2, s.y / 2)]),
			"窓 %d×%d でも遠景が画面を覆う" % [window.x, window.y])
	await _leave(game)


# マップエディターの斜め表示では出し、真上表示では出さない。
func _editor(path: String) -> void:
	var editor := preload("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	await process_frame
	if not _check(editor._read_tab(path, false) >= 0, "マップエディターで遠景つきの地図を開く"):
		editor.queue_free()
		return
	# 地図から離れた所を映して、画面中央に地形が来ないようにする。
	editor.camera.position += Vector2(6000, 6000)
	await _draw()
	var iso := _shot("editor_iso")
	var center := iso.get_size() / 2
	_check(editor.backdrop.visible and _is_mark(iso.get_pixel(center.x, center.y)), "斜め表示では遠景を描く")
	editor.set_view_mode("top")
	editor.camera.position += Vector2(6000, 6000)
	await _draw()
	var top := _shot("editor_top")
	_check(not editor.backdrop.visible and not _is_mark(top.get_pixel(center.x, center.y)), "真上表示では遠景を描かない")
	editor.set_view_mode("iso")
	await _draw()
	_check(editor.backdrop.visible, "斜め表示に戻すと遠景を描く")
	editor.queue_free()
	await process_frame


func _covers(game: Node) -> bool:
	var view: Vector2 = game.get_viewport().get_visible_rect().size
	var sprite: Sprite2D = game.backdrop.sprite
	var rect := Rect2(sprite.position, Vector2(sprite.texture.get_size()) * sprite.scale)
	return rect.position.x <= 0.01 and rect.position.y <= 0.01 and rect.end.x >= view.x - 0.01 and rect.end.y >= view.y - 0.01


func _leave(game: Node) -> void:
	game.set_process(false)
	for player: AudioStreamPlayer in game.find_children("*", "AudioStreamPlayer", true, false):
		player.stop()
		player.stream = null
	unload_current_scene()
	await process_frame
	await process_frame


func _draw() -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw


func _shot(name: String) -> Image:
	var image := root.get_texture().get_image()
	var folder := OS.get_environment("VAHREN_1793_CAPTURE")
	if not folder.is_empty() and not name.is_empty():
		image.save_png(folder.path_join("issue1793_%s.png" % name))
	return image


func _is_mark(color: Color) -> bool:
	return absf(color.r - MARK.r) < 0.05 and absf(color.g - MARK.g) < 0.05 and absf(color.b - MARK.b) < 0.05


func _all_mark(image: Image, points: Array) -> bool:
	for p: Vector2i in points:
		if not _is_mark(image.get_pixel(p.x, p.y)):
			return false
	return true


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
