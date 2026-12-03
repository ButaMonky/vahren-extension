# 港の作品を移して三つのカットを開き、通常戦闘と各段階の保存・再開を確かめる。
extends "res://tests/editor_blank_project_campaign.gd"

const HarborEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const SOURCE := "res://data/strategy/harbor_lantern_intro.json"
const ART := "assets/harbor_lantern_keeper.png"
const HARBOR_TITLE := "灯が呼ぶ水門"
const INTRO := "harbor_intro"
const HOME := "workshop_west"
const GATE := "workshop_city"
const TIMES := [1.1, 3.45, 5.9]
const FACE := Vector2(1350, 335)
const OPEN_TOP := Vector2(1380, 312)
const BACKDROP := Vector2(280, 180)

var _opening_pixels: Array[Color] = []
var _results: Array[String] = []


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	var quick_save: String = _bridge.save_path(0)
	if not _check(not FileAccess.file_exists(quick_save), "最初に空のクイックセーブ枠を確認"):
		quit(1)
		return
	var previous_auto: Variant = _bridge.settings.get("auto_battle_default", false)
	_bridge.settings["auto_battle_default"] = false
	_folder = OS.get_temp_dir().path_join("v404-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	for part in ["source/assets", "out"]:
		DirAccess.make_dir_recursive_absolute(_folder.path_join(part))
	var portrait := _folder.path_join("source/" + ART)
	var path := _folder.path_join("source/intro.json")
	if _check(_copy(SOURCE, path) and _copy(SOURCE.get_base_dir().path_join(ART), portrait),
			"試験用の作品と相対参照の立ち絵を別フォルダーにコピー"):
		var received := await _make_portable(path, portrait)
		if not received.is_empty():
			await _play_harbor(received, [])
			await _play_harbor(received, ["pilot", "escort"])
			await _play_harbor(received, ["escort"])

	_bridge.settings["auto_battle_default"] = previous_auto
	if FileAccess.file_exists(quick_save):
		_check(DirAccess.remove_absolute(quick_save) == OK, "試験が作ったクイックセーブを片づける")
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	await process_frame
	if _failed == 0:
		_remove_tree(_folder)
	print("港の通常戦闘の観測結果 %s" % str(_results))
	print("灯が呼ぶ水門　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


func _copy(origin: String, destination: String) -> bool:
	return DirAccess.copy_absolute(ProjectSettings.globalize_path(origin), destination) == OK


func _make_portable(path: String, portrait: String) -> String:
	var editor := HarborEditor.new()
	root.add_child(editor)
	if not _check(_press(editor, "開く…") and _last_file(editor) != null, "作者画面の作品を開く"):
		editor.queue_free()
		return ""
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(editor.doc.data.name == HARBOR_TITLE and not editor.doc.repairing_assets
			and _press(editor, "イベントを作る"), "立ち絵を解決して作者の演出画面を開く"):
		print(editor.doc.problem)
		editor.queue_free()
		return ""
	var events: Control = editor.get_child(editor.get_child_count() - 1)
	var work = events._shot
	await process_frame
	if not _check(work.shot.markers.map(func(marker: Dictionary) -> float: return float(marker.time))
			== [0.0, 2.25, 4.85], "三つのカットの開始時刻を表示"):
		editor.queue_free()
		return ""
	await _verify_author_pixels(work)
	events.close_requested.emit()
	await process_frame
	if not _check(_press(editor, "作品を書き出す…") and _last_file(editor) != null, "作者画面で作品の書き出し"):
		editor.queue_free()
		return ""
	_last_file(editor).dir_selected.emit(_folder.path_join("out"))
	var exported := _folder.path_join("out/作品-" + HARBOR_TITLE)
	var moved := _folder.path_join("received")
	if not _check(DirAccess.rename_absolute(exported, moved) == OK, "作品を別のフォルダーへ移動"):
		print(editor.doc.problem)
		editor.queue_free()
		return ""
	editor.queue_free()
	await process_frame
	var source_hash := FileAccess.get_sha256(portrait)
	_remove_tree(_folder.path_join("source"))
	var receive_path := moved.path_join(SCENARIO_FILE)
	var raw: Dictionary = Loader.load_json(receive_path)
	var receiver := HarborEditor.Document.new()
	if not _check(receiver.open(receive_path) == OK and not FileAccess.file_exists(portrait),
			"元の試験コピーを外して移動先を開ける"):
		print(receiver.problem)
		return ""
	var portraits: Array = raw.events[0].nodes[0].shot.tracks.filter(func(track: Dictionary) -> bool:
		return track.kind == "portrait")
	if not _check(portraits.size() == 3 and portraits.all(func(track: Dictionary) -> bool:
		var relative := String(track.source)
		return relative.begins_with("./assets/") and FileAccess.get_sha256(moved.path_join(relative)) == source_hash),
			"三つのカットすべてが移動先に同梱された同じPNGを参照"):
		return ""
	return receive_path


func _verify_author_pixels(work: Control) -> void:
	var canvas: Control = work._canvas
	var timeline: Control = work._timeline
	_scrub(timeline, 0.25, TIMES[0])
	_opening_pixels = await _pixels(canvas)
	_check(absf(float(canvas.seconds) - TIMES[0]) < 0.04 and _is_shadow(_opening_pixels[0]),
		"定規のドラッグで、最初のカットは枠内の立ち絵が黒いシルエット")
	await _capture("01-影")
	_scrub(timeline, TIMES[0], TIMES[1])
	var second := await _pixels(canvas)
	_check(absf(float(canvas.seconds) - TIMES[1]) < 0.04 and _is_skin(second[0]) and _is_skin(second[1])
			and _colors_differ(_opening_pixels[1], second[1], 0.3),
		"色を取り戻した立ち絵が、枠の上辺より上にも実画素で見える")
	await _capture("02-明かり")
	_scrub(timeline, TIMES[1], TIMES[2])
	var third := await _pixels(canvas)
	_check(absf(float(canvas.seconds) - TIMES[2]) < 0.04 and _colors_differ(second[2], third[2], 0.25)
			and _is_skin(third[3]), "第三のカットで背景と立ち絵の構図が変わる")
	await _capture("03-水門")
	_scrub(timeline, TIMES[2], TIMES[1])
	var rewound := await _pixels(canvas)
	_check(_colors_differ(second[0], rewound[0], 0.04) == false
			and _colors_differ(second[1], rewound[1], 0.04) == false
			and _colors_differ(second[2], rewound[2], 0.04) == false,
		"定規を巻き戻すと同じカットの画素へ戻る")


func _scrub(timeline: Control, from: float, to: float) -> void:
	var transform := timeline.get_global_transform_with_canvas()
	var start: Vector2 = transform * Vector2(timeline.pixel(from), 10.0)
	var finish: Vector2 = transform * Vector2(timeline.pixel(to), 10.0)
	for down in [true, false]:
		if not down:
			var motion := InputEventMouseMotion.new()
			motion.position = finish
			motion.global_position = finish
			motion.relative = finish - start
			motion.button_mask = MOUSE_BUTTON_MASK_LEFT
			root.push_input(motion, true)
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = start if down else finish
		click.global_position = click.position
		click.pressed = down
		root.push_input(click, true)


func _pixels(canvas: Control) -> Array[Color]:
	await process_frame
	await RenderingServer.frame_post_draw
	var image := root.get_texture().get_image()
	var transform: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var camera: Transform2D = canvas._camera_pose()
	var samples: Array[Color] = []
	for position: Vector2 in [FACE, OPEN_TOP, BACKDROP, camera * Vector2(694, 398)]:
		samples.append(image.get_pixelv(Vector2i(transform * position)))
	return samples


func _is_shadow(color: Color) -> bool:
	return maxf(color.r, maxf(color.g, color.b)) < 0.17


func _is_skin(color: Color) -> bool:
	return color.r > 0.55 and color.r - color.b > 0.13


func _colors_differ(a: Color, b: Color, tolerance: float) -> bool:
	return absf(a.r - b.r) + absf(a.g - b.g) + absf(a.b - b.b) > tolerance


# 作者の作品を普通のタイトルで読み、プレイヤーの選択と戦闘だけで進める。
func _play_harbor(path: String, party_ids: Array) -> void:
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	var game := await _title()
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルから試遊する作品を選ぶ"):
		return
	var editor := game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…") and _last_file(editor) != null, "移した作品を開く画面が出る"):
		return
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(editor.doc.data.name == HARBOR_TITLE and _press(editor, "試遊"), "移動先の作品を試遊"):
		return
	if not _check(_press(game.dialog, "港の灯守隊　（", true) and game.core.story.event == INTRO
			and game._story_view != null and game._story_view._shot_active, "通常の勢力選択から人物紹介を再生"):
		return
	var story: Control = game._story_view
	var clock_limit := Time.get_ticks_msec() + 13000
	while story._shot_active and story._clock < TIMES[1] and Time.get_ticks_msec() < clock_limit:
		await process_frame
	if not _check(story._clock >= TIMES[1] and _is_skin((await _pixels(story._canvas))[1]),
			"移動後の通常再生でも立ち絵が枠の上を越える"):
		return
	while story._shot_active and Time.get_ticks_msec() < clock_limit:
		await process_frame
	if not _check(story.flow.current_id == "arrival" and _press(story._footer, "次へ") and story.flow.current_id == "choice",
			"三つのカットから船着場の会話、選択肢へ進む"):
		return
	if party_ids.is_empty():
		_check(_press(story._footer, "港で潮を待つ") and story.flow.current_id == "stay"
			and _press(story._footer, "閉じる") and game._story_view == null
			and game.core.bases[GATE].owner == "wild" and _bridge.battle_request.is_empty(),
			"港で潮を待つと出撃せず、専用の結末が閉じて戦略へ戻る")
		return
	if not _check(_press(story._footer, "今夜、水門へ向かう")
			and _press(story._footer, "戦略地図へ")
			and game.core.story.base == GATE and game.core.is_player_turn(),
			"今夜進む選択から、指定された拠点へ普通に出撃できる"):
		return
	game = await _harbor_reload(game, "出撃待ち")
	if not _check(game != null and game._story_view == null and game.core.is_player_turn()
			and game.core.story.get("event") == INTRO and game.core.story.get("base") == GATE
			and game.core.story.get("waiting", false) and _bridge.battle_request.is_empty(),
			"出撃待ちから読み直しても戦闘を重ねず、同じ目標へ出撃できる"):
		return
	_click(game.overlay, game.base_pos(HOME))
	await process_frame
	if not _check(_select_party(game.person_list, party_ids) and _press(game, "出撃"),
			"南の船着場で人材を選び、出撃を押す"):
		return
	_click(game.overlay, game.base_pos(GATE))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "水門を選んで通常戦闘を開く"):
		return
	await scene_changed
	var battle := current_scene
	var sim = battle.sim
	if not _check(String(_bridge.battle_request.stage.map).ends_with("/town_workshop.json")
			and sim.alive_count(0) > 0 and sim.alive_count(1) > 0, "目標の戦場に攻守を配置する"):
		return
	if not sim.auto_teams[0]:
		_key(KEY_C)
	_key(KEY_3)
	if not _check(sim.auto_teams[0] and battle.speed_i == 2, "通常のキーで味方AIと4倍速を使う"):
		return
	var battle_limit := Time.get_ticks_msec() + 50000
	while sim.winner == -1 and Time.get_ticks_msec() < battle_limit:
		await process_frame
	if not _check(sim.winner in [0, 1, 2] and battle.end_label.visible, "通常戦闘が実時間で決着する"):
		return
	var winner: int = sim.winner
	var won := winner == int(_bridge.battle_request.stage._attack_team)
	var outcome := "win" if won else "lose"
	var tick: int = sim.tick
	if winner in [0, 1]:
		_check(battle.end_label.text.begins_with("勝利" if won else "敗北"), "通常戦闘の結果表示が実際の勝敗と一致")
	await _capture("04-戦闘-%s" % outcome)
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	var owner: String = game.core.bases[GATE].owner
	if not _check(game.dialog != null and game.core.story.get("battle_won") == won
			and owner == ("blue" if won else "wild"), "実際の戦闘結果を領地と勝敗の分岐に渡す"):
		return
	var result := _harbor_state(game)
	game = await _harbor_reload(game, "戦闘結果")
	if game == null:
		return
	story = game._story_view
	if not _check(story != null and story.flow.current_id == ("won" if won else "lost")
			and story.flow.context.battle == outcome and not game.core.story.has("battle_won")
			and _press(story._footer, "閉じる"), "戦闘結果の保存から対応する水門の結末を一度だけ読む"):
		return
	story = game._story_view
	if not _check(story != null and game.core.story.event == ("harbor_open" if won else "harbor_return")
			and story.flow.current_id == "words" and _press(story._footer, "次へ")
			and story.flow.current_id == "ending" and _press(story._footer, "閉じる")
			and game._story_view == null and game.core.story.is_empty(),
			"対応する次章から最後の結末を閉じ、戦略へ戻る"):
		return
	if not _check(_harbor_state(game) == result, "次章を終えても領地と人材の経験値を重ねて変えない"):
		return
	var reopened := await _harbor_reload(game, "結末を閉じた後")
	if not _check(reopened != null and reopened._story_view == null and reopened.core.story.is_empty(),
			"結末を閉じた後の保存から始めても演出を繰り返さない"):
		return
	_results.append("%s %s %d刻み（勝者番号%d）" % [str(party_ids), outcome, tick, winner])


# 領地と残兵・経験値を写す。再開時に消費される物語の位置は、個別に確かめる。
func _harbor_state(game: Node) -> Dictionary:
	var core = game.core
	var snapshot := {"owner": core.bases[GATE].owner, "player": core.player_faction()}
	for id: String in ["pilot", "escort", "keeper"]:
		var person: Dictionary = core.persons.get(id, {})
		if not person.is_empty():
			snapshot[id] = [person.base, person.faction, int(person.level), int(person.exp), int(person.troops)]
	return snapshot


# 普段と同じF5、タイトル、ロードの入口だけで続きへ戻る。
func _harbor_reload(game: Node, label: String) -> Node:
	var snapshot := _harbor_state(game)
	var position: Dictionary = game.core.story.duplicate(true)
	_key(KEY_F5)
	var saved: Dictionary = Loader.load_json(_bridge.save_path(0))
	if not _check(saved.get("format") == "vahren-strategy-save" and saved.get("story", {}) == position, label + "の物語の位置をクイックセーブに記録"):
		return null
	var loaded := await _title()
	if not _check(_press(loaded.dialog, "続きから（ロード）") and _press(loaded.dialog, "すばやく 0", true)
			and loaded.core != null, label + "の保存をタイトルのロード画面から開く"):
		return null
	if not _check(_harbor_state(loaded) == snapshot, label + "から再開して領地・人材・経験値が一致"):
		return null
	return loaded


func _select_party(list: ItemList, ids: Array) -> bool:
	for id in ids:
		for row in list.item_count:
			if list.get_item_metadata(row) != id:
				continue
			var spot := list.get_global_transform_with_canvas() * list.get_item_rect(row).get_center()
			for down in [true, false]:
				var click := InputEventMouseButton.new()
				click.button_index = MOUSE_BUTTON_LEFT
				click.position = spot
				click.global_position = spot
				click.ctrl_pressed = id != ids[0]
				click.pressed = down
				root.push_input(click, true)
			if not list.is_selected(row):
				return false
			break
	return list.get_selected_items().size() == ids.size()


func _capture(label: String) -> void:
	var directory := OS.get_environment("VAHREN_HARBOR_CAPTURE")
	if directory.is_empty():
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(directory.path_join(label + ".png"))
