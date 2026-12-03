# 配布作品を画面で編集・書き出し・移動し、戦略と通常出撃で同じ絵が出るか確かめる。
# 引数は「シナリオ.json」の絶対パス。試験で変更するのは一時フォルダーの作品だけ。
extends "res://tests/editor_blank_project_campaign.gd"

const SceneChecks := preload("scene_checks.gd")
const Assets := preload("res://scripts/strategy/scenario_assets.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const IDS := ["monster_loop", "breakout", "silhouette", "surveyor"]
const TIMES := [[0.4, 1.6, 2.0], [0.4, 1.4, 2.6], [0.4, 2.1, 4.3], [0.8, 2.6, 4.8]]
const DURATION := [4.0, 4.5, 5.6, 6.0]
const JOURNAL := "岬の観測手帳"
# 戦略だけに表示される画面下の操作欄を除き、中央の絵と字幕を比較する。
const ART := Rect2i(160, 100, 1600, 710)

var _frames: Array = []
var _previous_auto: Variant
var _identical_with_text := 0


func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if not _check(args.size() == 1 and FileAccess.file_exists(args[0]) and DisplayServer.get_name() != "headless",
			"画面つきで作品ファイルを指定"):
		_finish()
		return
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_previous_auto = _bridge.settings.get("auto_battle_default", false)
	_bridge.settings["auto_battle_default"] = false
	_folder = ProjectSettings.globalize_path("user://journal-%d" % Time.get_ticks_usec())
	if not _check(DirAccess.make_dir_recursive_absolute(_folder) == OK, "点検用の一時フォルダーを作る"):
		_finish()
		return
	var relocated := await _edit_and_export(args[0].replace("\\", "/"))
	if not relocated.is_empty():
		await _play_journal(relocated)
	_finish()


# タイトルから配布作品を開く。素材不足を修復する画面に入っていないことも確認する。
func _open_editor(game: Node, path: String) -> Control:
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルで戦略地図を作る"):
		return null
	var editor: Control = game.get_child(game.get_child_count() - 1)
	if not _check(_press(editor, "開く…"), "作品を選ぶ"):
		return null
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(editor.doc.data.name == JOURNAL and Assets.issues(editor.doc.data, path.get_base_dir()).is_empty(),
			"作品を開き、地図・立ち絵・動きの部品がそろう"):
		print("作品を開いた結果 ", editor._status.text)
		return null
	return editor


# 4本の帯を個別に編集して書き出し、書き出し先そのものを改名して元の場所をなくす。
func _edit_and_export(path: String) -> String:
	var game := await _title()
	var editor := await _open_editor(game, path)
	if editor == null or not _check(_press(editor, "イベントを作る"), "作品のイベント編集を開く"):
		return ""
	var events := editor.get_child(editor.get_child_count() - 1)
	for i in IDS.size():
		events.select_node(i)
		var desk: Control = events._shot
		desk.select_track(0)
		if not desk._settings_open:
			_press(desk, "▸ 素材と時間")
		desk.seek(TIMES[i][1])
		if IDS[i] == "surveyor" and not _shift_cut(desk):
			return ""
		var value := "再読込を確認・%s" % IDS[i]
		if not _check(events._node().id == IDS[i] and Cuts.validate(desk.shot).is_empty()
				and _edit_line(desk._fields, "トラック名", value) and desk.shot.tracks[0].title == value,
				"%sの時間を移動し、帯の名前を編集" % IDS[i]):
			return ""
	if not _check(_press(events, "地図に戻る"), "4場面の編集を地図に戻す"):
		return ""
	await process_frame
	if not _check(_press(editor, "作品を書き出す…"), "作品を書き出す画面を開く"):
		return ""
	_last_file(editor).dir_selected.emit(_folder)
	await process_frame
	var exported := _folder.path_join("作品-" + JOURNAL)
	var moved := _folder.path_join("移動した手帳")
	if not _check(FileAccess.file_exists(exported.path_join(SCENARIO_FILE))
			and DirAccess.rename_absolute(exported, moved) == OK, "書き出した作品を別名のフォルダーへ移動"):
		print("書き出した結果 ", editor._status.text)
		return ""
	return moved.path_join(SCENARIO_FILE)


# 最後の寄りの開始を遅らせ、4秒の下見から立ち絵が消えることを確かめて元に戻す。
func _shift_cut(desk: Control) -> bool:
	var index: int = desk.shot.tracks.find_custom(func(row: Dictionary): return row.id == "ミナの寄り")
	if not _check(index >= 0, "人物紹介の最後のカットを選ぶ"):
		return false
	desk.select_track(index)
	desk.seek(4.0)
	var start_field := desk.find_child("StoryTrackStart", true, false) as SpinBox
	if not _check(start_field != null and desk._canvas._pose.portraits.size() == 1, "4秒の下見にミナがいる"):
		return false
	var original := start_field.value
	start_field.value = 4.2
	var absent: bool = desk._canvas._pose.portraits.is_empty()
	start_field.value = original
	var restored: bool = desk._canvas._pose.portraits.size() == 1
	desk.select_track(0)
	return _check(absent and restored, "カットの開始を4.20秒に動かし、3.80秒に戻すと下見も戻る")


# 移動先のファイルを再読込して、実際の勢力選択と通常の出撃を使う。
func _play_journal(path: String) -> void:
	var game := await _title()
	var editor := await _open_editor(game, path)
	if editor == null:
		return
	for i in IDS.size():
		var scene: Dictionary = editor.doc.data.events[0].nodes[i]
		var local := true
		for track: Dictionary in scene.shot.tracks:
			if track.has("source"):
				local = local and String(track.source).begins_with(path.get_base_dir() + "/assets/")
		if not _check(local and scene.shot.tracks[0].title == "再読込を確認・%s" % IDS[i],
				"%sの編集と移動先の素材を再読込" % IDS[i]):
			return
	if not _check(_press(editor, "試遊") and _press(game.dialog, "岬の記録隊　（", true)
			and game._story_view != null, "記録隊の開始イベントを再生"):
		return
	var story: Control = game._story_view
	for i in IDS.size():
		story.set_process(false)
		if not _check(story.flow.current().id == IDS[i] and story._shot_active, "戦略で %s を再生" % IDS[i]):
			return
		var samples := []
		var images := []
		for at: float in TIMES[i]:
			story._canvas.seek(at)
			var frame := await _rendered_image()
			images.append(frame)
			samples.append(await _sample_picture(story._canvas, frame))
		_frames.append(samples)
		var reason: String = SceneChecks.stage_samples(i, images)
		_check(reason.is_empty(), "%sの場面固有の描画 %s" % [IDS[i], reason])
		if not _check(_press(story._footer, "次へ"), "戦略で次の場面に進む"):
			return
	if not _check(_press(story._footer, "戦略地図へ"), "四つの記録から東の映写台への出撃を受け取る"):
		return
	var limit := Time.get_ticks_msec() + 8000
	while not game.core.is_player_turn() and game.dialog == null and Time.get_ticks_msec() < limit:
		await process_frame
	if not _check(game.core.is_player_turn() and game.dialog == null, "記録隊の手番になる"):
		return
	_click(game.overlay, game.base_pos("base_1"))
	await process_frame
	if not _check(_click_item(game.person_list, "person_1") and _press(game, "出撃"), "測量士を選んで出撃"):
		return
	_click(game.overlay, game.base_pos("base_2"))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "東の映写台で通常戦闘を開始"):
		return
	await scene_changed
	await _check_battle(current_scene)


# 戦闘の時計を進め、地図の台本で自動表示された画面を戦略の同一時刻と比べる。
func _check_battle(battle: Node) -> void:
	battle.set_process(false)
	var sim = battle.sim
	var start := 1.0
	for i in IDS.size():
		for j in TIMES[i].size():
			var at: float = TIMES[i][j]
			var target := roundi((start + at) / sim.dt)
			while sim.tick < target and sim.winner == -1:
				sim.step()
			battle.paused = false
			battle._process(0.0)
			var canvas: Control = battle.gimmick_view._cutscene
			if not _check(canvas != null and canvas.visible and is_equal_approx(canvas.seconds, at),
					"通常戦闘の %s が %.2f 秒を表示" % [IDS[i], at]):
				print("戦場の時刻 ", sim.tick * sim.dt, " 演出 ", canvas.seconds if canvas != null else -1)
				return
			var frame := await _rendered_image()
			var actual := await _sample_picture(canvas, frame)
			var expected: Dictionary = _frames[i][j]
			if actual.full == expected.full:
				_identical_with_text += 1
			_check(actual.art == expected.art and actual.captions == expected.captions,
				"%s %.2f 秒の絵と字幕の内容・位置・濃さが戦略と一致" % [IDS[i], at])
			var cap := OS.get_environment("VAHREN_JOURNAL_CAPTURES")
			if not cap.is_empty() and j == (2 if i == 3 else 1):
				_check(frame.save_png(cap.path_join(IDS[i] + ".png")) == OK, "戦場の表示を記録")
		start += DURATION[i]
	var end_tick := ceili((start + 0.2) / sim.dt)
	while sim.tick < end_tick and sim.winner == -1:
		sim.step()
	battle._process(0.0)
	_check(not battle.gimmick_view._cutscene.visible, "上映終了後に戦場が再び見える")
	_check(_identical_with_text == 12, "戦略と通常戦闘で字幕の字形を含む12時刻の画素が一致")


# 字幕込みの画素と、字幕を隠した絵および字幕の内容を別々に記録する。
func _sample_picture(canvas: Control, frame: Image) -> Dictionary:
	var full := _digest(frame)
	var captions := []
	for entry: Dictionary in canvas._pose.captions:
		var pose: Dictionary = entry.pose
		if float(pose.opacity) > 0.001:
			captions.append([pose.text, snappedf(pose.x, 0.01), snappedf(pose.y, 0.01), snappedf(pose.opacity, 0.001)])
	var art := full
	if not captions.is_empty():
		canvas._captions.hide()
		art = _digest(await _rendered_image())
		canvas._captions.show()
		_check(art != full, "字幕の描画によって実画面に文字が現れる")
	return {"full": full, "art": art, "captions": captions}


func _rendered_image() -> Image:
	await process_frame
	await RenderingServer.frame_post_draw
	return root.get_texture().get_image()


func _digest(frame: Image) -> String:
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(frame.get_region(ART).get_data())
	return hash.finish().hex_encode()


func _finish() -> void:
	if _bridge != null:
		_bridge.settings["auto_battle_default"] = _previous_auto
		_bridge.core = null
		_bridge.battle_request.clear()
	if not _folder.is_empty():
		_remove_tree(_folder)
	print("字幕の字形を含めた画素一致 %d／12" % _identical_with_text)
	print("岬の観測手帳　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))
