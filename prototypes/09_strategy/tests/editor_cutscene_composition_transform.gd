# 使い回す演出の位置・大きさ・傾きと二種類のマスクを、制作から実戦まで比較する。
extends "res://tests/editor_cutscene_masks.gd"

const WINDOW_START := 0.25
const WINDOW_END := 0.75
const CENTER := Vector2(1100, 430)
const SIZE := 0.5
const TURN := 90.0
const WINDOW_FIELDS := {"x": ["窓の中心 X（px）", CENTER.x],
	"y": ["窓の中心 Y（px）", CENTER.y], "scale": ["窓の拡大率", SIZE],
	"rotation": ["窓の回転（°）", TURN]}

var _transform_authored := false
var _received_path := ""


func _author(source: String) -> bool:
	if not await super._author(source):
		return false
	var original := Editor.Document.new()
	if not _check(original.open(source.path_join(SOURCE)) == OK, "従来の入れ子とマスクを開き直す"):
		return false
	var editor := Editor.new()
	editor.initial_data = original.data
	root.add_child(editor)
	_press(editor, "イベントを作る")
	var events: Control = editor.get_child(editor.get_child_count() - 1)
	var work = events._shot
	work.select_track(1)
	if not _check(work._current_channels().has("rotation"), "参照の帯で小窓の回転のキーを選べる"):
		editor.queue_free()
		return false
	await process_frame
	work.seek(WINDOW_END)
	if not _check(await super._picture(work._canvas, true), "未指定の旧作品は元の全画面の画素とマスクを使う"):
		editor.queue_free()
		return false
	var stored: Dictionary = work._current()
	for prop: String in WINDOW_FIELDS:
		var field: Array = WINDOW_FIELDS[prop]
		var menu := _properties(work._fields)
		if not _check(_select_label(menu, field[0]), "編集する項目を選ぶ " + String(field[0])):
			editor.queue_free()
			return false
		work.seek(WINDOW_START)
		_press(work._fields, "再生位置にキーを足す")
		work.seek(WINDOW_END)
		var ok := _press(work._fields, "再生位置にキーを足す") \
			and _number(work, "StoryCompositionKey_" + prop, field[1])
		if not _check(ok and stored.keys[prop].size() == 2, "小窓の位置・拡大・回転のキーを記録"):
			editor.queue_free()
			return false
	_transform_authored = true

	# PNGの切り抜き枠も、小窓の回転と同じ座標で表示・操作する。
	work.seek(WINDOW_END)
	if not _enable_mask(work):
		editor.queue_free()
		return false
	var outline := work.find_child("StoryMaskShowBounds", true, false) as BaseButton
	if not _check(outline != null, "小窓のマスクの調整枠を表示できる"):
		editor.queue_free()
		return false
	outline.button_pressed = true
	var overlay: Control = work._mask_overlay
	var transform: Transform2D = work._canvas._stage_view()
	_check(overlay.visible and (overlay.view * FOCUS).is_equal_approx(transform * _placed(FOCUS, WINDOW_END)),
		"親のマスクの調整枠が小窓と同じ位置・倍率・回転になる")
	_move_mask(overlay, Vector2(10.0, 0.0))
	_check(is_equal_approx(float(stored.mask.x), 10.0) and is_equal_approx(float(stored.mask.y), 0.0),
		"傾いた枠をドラッグしても、移動量をマスクの元の座標で記録する")
	_number(work, "StoryMaskX", 0.0)
	outline.button_pressed = false
	_scrub(work._timeline, WINDOW_START, WINDOW_END)
	var forward := await _samples(work._canvas)
	_check(_window_matches(forward, true), "回転後も子の立ち絵マスクと親のPNGマスクが絵に追随")
	_scrub(work._timeline, WINDOW_END, 0.5)
	var midway: Vector2 = _placed(FOCUS, 0.5)
	_check(_near(await _pixel(work._canvas, midway), GOLD), "二つのキーの間で小窓を補間する")
	_scrub(work._timeline, 0.5, WINDOW_END)
	_check(await _samples(work._canvas) == forward, "逆方向から再訪しても同じ画素になる")
	var capture := OS.get_environment("VAHREN_COMPOSITION_TRANSFORM_CAPTURE")
	if not capture.is_empty():
		_check(root.get_texture().get_image().save_png(capture) == OK, "小窓と編集画面の記録を保存")
	for faction: CheckBox in events._fields.find_children("*", "CheckBox", false, false):
		if faction.text.begins_with("渡し場の評議会 "):
			faction.button_pressed = true
	var authored: Dictionary = editor.doc.data
	# 出撃の操作を毎回確認できるよう、行動順のばらつき（最大20）より大きい差を付ける。
	for faction: Dictionary in authored.factions:
		if faction.id == "blue":
			faction.initiative = 90
	_check(authored.intro_events.get("blue") == "chapter", "試遊で開く勢力の開始演出を設定")
	await _static_child(source.path_join("gold.png"))
	var saved := editor.doc.save(source.path_join(SOURCE)) == OK
	var damaged := authored.duplicate(true)
	damaged.events[0].nodes[0].shot.tracks[1].keys.scale[1][1] = 0.0
	_check(not Compositions.resolve(damaged.events[0].nodes[0].shot, damaged, ROOT_SHOT).problem.is_empty(),
		"逆行列を作れない拡大率を検査で拒否する")
	editor.queue_free()
	await process_frame
	return _check(saved, "小窓のキーとマスクを作品に保存する")


func _properties(fields: Container) -> OptionButton:
	var children := fields.get_children()
	for i in range(children.size() - 1):
		if children[i] is Label and children[i].text == "項目":
			return children[i + 1] as OptionButton
	return null


func _select_label(menu: OptionButton, title: String) -> bool:
	if menu != null:
		for i in menu.item_count:
			if menu.get_item_text(i) == title:
				menu.select(i)
				menu.item_selected.emit(i)
				return true
	return false


# 見本の開始・終了キーだけから、画面に現れる位置を独立に計算する。
func _placed(point: Vector2, time: float) -> Vector2:
	var start := Vector2(960, 540)
	var f := clampf((time - WINDOW_START) / (WINDOW_END - WINDOW_START), 0.0, 1.0)
	return start.lerp(CENTER, f) + (point - start).rotated(deg_to_rad(TURN) * f) * lerpf(1.0, SIZE, f)


func _samples(canvas: Control) -> PackedColorArray:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var view: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var colors := PackedColorArray()
	for point: Vector2 in [FOCUS, SECOND, SOFT, CUT_TOP, CUT_SIDE]:
		colors.append(image.get_pixelv(Vector2i(view * _placed(point, canvas.seconds))))
	colors.append(image.get_pixelv(Vector2i(view * OUTSIDE)))
	return colors


func _window_matches(colors: PackedColorArray, grandchild: bool) -> bool:
	return _near(colors[0], GOLD) and _near(colors[1], GREEN if grandchild else BACK) \
		and _near(colors[2], BACK.lerp(GOLD, 0.5)) and _near(colors[3], BACK) \
		and _near(colors[4], BACK) and _near(colors[5], BACK)


# 既存の真上・斜めの下見と戦闘試験でも、同じ小窓の範囲と画素を使う。
func _picture(canvas: Control, grandchild: bool, child := true) -> bool:
	if not _transform_authored or not child:
		return await super._picture(canvas, grandchild, child)
	return _window_matches(await _samples(canvas), grandchild)


# 同じ静止画を使う小窓なら、親で位置を変えても奥の面は再描画しない。
func _static_child(source: String) -> void:
	var canvas := Player.Canvas.new()
	canvas.size = Vector2(640, 360)
	root.add_child(canvas)
	var shot := {"duration": 2.0, "tracks": [{"id": "window", "kind": "composition", "start": 0.0, "end": 2.0,
		"shot": {"duration": 2.0, "tracks": [_track("static", "background", 2.0, source)]},
		"keys": {"x": [[0.0, 960.0], [1.0, 1140.0]]}}]}
	canvas.present(shot)
	canvas.seek(0.0)
	await process_frame
	await RenderingServer.frame_post_draw
	var surface: SubViewport = canvas._compositions.window
	var output: TextureRect = canvas._composition_outputs.window
	var first := output.position
	var resolution := surface.size
	surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
	canvas.seek(0.5)
	_check(surface == canvas._compositions.window and resolution == surface.size and output.position.x > first.x
		and surface.render_target_update_mode == SubViewport.UPDATE_DISABLED,
		"子が静止しているときは、同じ描画面を再描画せず小窓の位置だけを更新")
	canvas.queue_free()
	await process_frame


func _package_composition(folder: String, source: String, path: String) -> String:
	var packaged := super._package_composition(folder, source, path)
	if not packaged.is_empty():
		_received_path = folder.path_join("received").path_join(SCENARIO)
	return packaged


# 普通のタイトルから、移した作品と開始演出を選ぶ。
func _play_story() -> void:
	var bridge := root.get_node("Bridge")
	bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	_press(game.dialog, "戦略地図を作る")
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	var chooser := _last_window(editor, "FileDialog") as FileDialog
	if not _check(chooser != null, "タイトルから試遊する作品を選ぶ"):
		return
	chooser.file_selected.emit(_received_path)
	await process_frame
	if not _check(_press(editor, "試遊"), "別フォルダーの作品を試遊"):
		return
	var selected := false
	for button: Button in game.dialog.find_children("*", "Button", true, false):
		if button.text.begins_with("渡し場の評議会　（"):
			button.pressed.emit()
			selected = true
			break
	var player: Control = game._story_view
	if not _check(selected and player != null and player._shot_active, "通常の勢力選択から開始演出を再生"):
		return
	var deadline := Time.get_ticks_msec() + 12000
	while player._shot_active and player._clock < WINDOW_END and Time.get_ticks_msec() < deadline:
		await process_frame
	player.set_process(false)
	var canvas: Control = player._canvas
	_check(player._clock >= WINDOW_END and await _picture(canvas, true) and canvas._playing.size() == 2,
		"移した戦略で小窓・マスクと子二段の音声")
	var live_players: Array = canvas._playing.values()
	canvas.seek(canvas.seconds + 0.03, true)
	_check(live_players.size() == 2 and canvas._playing.values() == live_players, "窓の変形で子の音声を作り直さない")
	canvas.seek(0.1)
	_check(await _picture(canvas, false, false) and canvas._playing.is_empty(), "巻き戻すと窓と音が消える")
	canvas.seek(WINDOW_END)
	_check(await _picture(canvas, true), "戦略の巻き戻し後も保存した画素を再現")
	_check(_press(player._footer, "次へ") and _press(player._footer, "閉じる"), "演出の結末から戦略地図に戻る")
	await process_frame


# 戦略地図の操作で攻め、取り込んだ地図の台本を通常戦闘の時計で再生する。
func _play_battle(path: String) -> void:
	var game := current_scene
	if not _check(game.core != null and game.core.is_player_turn() and game.dialog == null, "演出の後に戦略の手番が来る"):
		return
	_click_map(game.overlay, game.base_pos("workshop_west"))
	await process_frame
	var party: ItemList = game.person_list
	for i in party.item_count:
		if party.get_item_metadata(i) == "pilot":
			_click_map(party, party.get_item_rect(i).get_center())
			break
	if not _check(_press(game, "出撃"), "通常の人材選択から出撃する"):
		return
	_click_map(game.overlay, game.base_pos("workshop_city"))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "移した地図の拠点で通常戦闘を開く"):
		return
	await scene_changed
	var battle := current_scene
	var sim = battle.sim
	var bridge := root.get_node("Bridge")
	var map_path: String = bridge.battle_request.stage.map
	_check(map_path == path, "攻めた拠点に同梱した戦場を読み込む")
	var deadline := Time.get_ticks_msec() + 12000
	while sim.tick * sim.dt < WINDOW_END and Time.get_ticks_msec() < deadline:
		await process_frame
	var view = battle.gimmick_view
	if _check(_visible(view), "戦闘の時計で地図の台本が発動"):
		battle.set_process(false)
		_check(await _picture(view._cutscene, true) and view._cutscene._playing.size() == 2,
			"通常戦闘でも回転した窓の画素と子二段の音声が同じ")
		battle.set_process(true)
	while sim.tick * sim.dt < 3.2 and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(not _visible(view) and view._cutscene._playing.is_empty(), "終わると戦場に戻り、子の音声が止まる")
	battle.queue_free()
	await process_frame


func _click_map(control: Control, local: Vector2) -> void:
	var position := control.get_global_transform_with_canvas() * local
	for down in [true, false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = position
		event.global_position = position
		event.pressed = down
		root.push_input(event, true)
