# 自作の勝敗演出を移した作品で開き、通常戦闘の結果を読み直して次章まで通す。
extends "res://tests/editor_blank_project_campaign.gd"

const SCRIPT := "res://tests/editor_campaign_result_cinematics.gd"
const Film := {
	"win": {"title": "朝焼けの出迎え", "color": Color("#344f92"), "before": "峠を越えた",
		"after": "新しい道がひらく", "chapter": "朝の使者", "line": "朝の使者が新しい道を知らせた。"},
	"lose": {"title": "夕暮れの帰路", "color": Color("#9b4b30"), "before": "境の森を引く",
		"after": "山門に火をともす", "chapter": "夕の使者", "line": "夕の使者が帰路の灯を知らせた。"},
}
const CHANGE_AT := 0.75

var _seen := {"win": 0, "lose": 0}
var _following := {}
var _receipt_path := ""
var _journeys: Array[Dictionary] = []
var _failed_labels: Array[String] = []


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_bridge.settings["auto_battle_default"] = false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("play="):
			await _play_moved(Marshalls.base64_to_utf8(arg.trim_prefix("play=")))
			_finish_cinematics()
			return
	# 短い一時パスに置くと、Windowsでも子のシェーダーキャッシュの深さに届く。
	_folder = OS.get_temp_dir().path_join("v380-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	for part: String in ["source", "out", "play-profile"]:
		DirAccess.make_dir_recursive_absolute(_folder.path_join(part))
	if await _new_map(_folder.path_join("source/grassland.json")):
		var received := await _author_and_move(_folder.path_join("source/grassland.json"))
		if not received.is_empty() and _check(not FileAccess.file_exists(_picture_path("win"))
				and not FileAccess.file_exists(_picture_path("lose")), "二枚の元画像が元の場所にない"):
			await _run_separate_profile(received)
	if _failed == 0:
		_remove_tree(_folder)
	_finish_cinematics()


func _finish_cinematics() -> void:
	if not _receipt_path.is_empty():
		var receipt := FileAccess.open(_receipt_path, FileAccess.WRITE)
		if receipt != null:
			receipt.store_string(JSON.stringify({"passed": _passed, "failed": _failed,
				"routes": _journeys, "failed_labels": _failed_labels}))
			receipt.close()
	print("戦闘結果から演出と次章まで　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 二つの色を、その作品だけの演出素材として生成する。
func _picture_path(outcome: String) -> String:
	return _folder.path_join("source/%s.png" % outcome)


func _author_events(editor: Control) -> bool:
	if not await super._author_events(editor) or not _press(editor, "イベントを作る"):
		return false
	var events: Control = editor.get_child(editor.get_child_count() - 1)
	for outcome: String in Film:
		var film: Dictionary = Film[outcome]
		var image := Image.create_empty(12, 12, false, Image.FORMAT_RGBA8)
		image.fill(film.color)
		if not _check(image.save_png(_picture_path(outcome)) == OK
				and _press(events, "イベントを足す"), "固有色の背景と次章「%s」を用意" % film.chapter):
			return false
		_edit_line(events._fields, "イベント名", film.chapter)
		_edit_area(events._fields, "会話", film.line)
		_following[outcome] = events._event().id
	for side in FACTIONS.size():
		var entry: String = "%sの道" % FACTIONS[side]
		if not _check(_pick_text(events._events, entry), "勢力の章「%s」に戻る" % entry):
			return false
		if not _author_opening_rules(events, side):
			return false
		for outcome: String in Film:
			if not await _add_result_film(events, outcome, entry):
				return false
		_selected_row(events._nodes, "戦闘", "草原への出撃")
		var fields: Container = events._fields
		if not _check(_pick_text(_field(fields, "勝った後"), "演出　" + Film.win.title)
				and _pick_text(_field(fields, "負けた後"), "演出　" + Film.lose.title),
				"両方の戦闘結果を、制作した演出につなぐ"):
			return false
	_press(events, "地図に戻る")
	await process_frame
	return true


# 戦果を指定せず、章のLuaで初期の戦力差と出撃順を作る。
func _author_opening_rules(events: Control, side: int) -> bool:
	_selected_row(events._nodes, "会話", "opening")
	if not _check(_pick_id(events._new_kind, "lua_effect") and _press(events, "場面を足す"),
			"開始会話に編成の補正と片方向の停戦を差し込む"):
		return false
	var code := events._fields.find_child("ScenarioEffectLua", true, false) as CodeEdit
	if not _check(code != null, "戦闘前のLua欄を開く"):
		return false
	code.text = "\n".join([
		"set_person_battle_bonus('%s','hp',2000)" % _people[0],
		"set_person_battle_bonus('%s','atk',120)" % _people[0],
		"set_timed_truce('%s','%s',6,true)" % [_factions[1 - side], _factions[side]],
	])
	code.text_changed.emit()
	return _check(_pick_text(_field(events._fields, "変更した後"), "戦闘　草原への出撃"),
		"編成の補正と停戦の後は通常の出撃へ進む")


func _add_result_film(events: Control, outcome: String, entry: String) -> bool:
	var film: Dictionary = Film[outcome]
	var end_title := "勝利の結末" if outcome == "win" else "敗北の結末"
	_selected_row(events._nodes, "結末", end_title)
	if not _check(_pick_text(_field(events._fields, "この結末の次章"), film.chapter)
			and _pick_id(events._new_kind, "shot") and _press(events, "場面を足す"),
			"%sで「%s」と次章を設定" % [entry, film.title]):
		return false
	_edit_line(events._fields, "場面名", film.title)
	if not _check(_pick_text(_field(events._fields, "次の場面"), "結末　" + end_title),
			"「%s」の演出の次に結末を指定" % film.title):
		return false
	var work: Control = events._shot
	if not _check(_open_aux_bars(work) and _pick_id(work._kinds, "background") and _press(work, "トラックを足す")
			and _press(work._fields, "素材を選ぶ…"), "演出の実際の素材選択を開く"):
		return false
	var picker := _last_file(work)
	picker.file_selected.emit(_picture_path(outcome))
	await process_frame
	var expected: Array[String] = [film.before, film.after]
	for i in expected.size():
		var time := 0.0 if i == 0 else CHANGE_AT
		var ruler: Control = work._timeline
		_click(ruler, Vector2(ruler.pixel(time), 10.0))
		if not is_equal_approx(work.time, time):
			return _check(false, "字幕の時刻と内容を画面で編集する")
		_pick_id(work._kinds, "text")
		_press(work, "トラックを足す")
		await process_frame
		var body := work.find_child("TextBody", true, false) as TextEdit
		if not _check(body != null, "テキストの本文欄を選ぶ"):
			return false
		body.text = expected[i]
		body.text_changed.emit()
		# 新しいテキストは AviUtl2 と同じ左寄せ[上]なので、作者と同じ欄で中央の下揃えを選ぶ。
		if not _check(_pick_text(work.find_child("StoryText_anchor", true, false) as OptionButton, "中央揃え[下]"),
				"字幕の揃えを画面で選ぶ"):
			return false
		var track: Dictionary = work._current()
		track.start = time
		if i == 0:
			track.end = CHANGE_AT
		track.properties.y = 510.0
	var shot: Dictionary = events._node().shot
	return _check(shot.tracks.size() == 3 and shot.tracks[0].source == _picture_path(outcome)
		and shot.tracks[1].properties.text == film.before and shot.tracks[2].properties.text == film.after,
		"背景と二時刻のテキストを「%s」に記録" % film.title)


# 別プロセスの作者設定とセーブ枠を空の場所へ切り替える。
func _run_separate_profile(received: String) -> void:
	var request := _folder.path_join("play.json")
	var file := FileAccess.open(request, FileAccess.WRITE)
	file.store_string(JSON.stringify({"path": received, "factions": _factions, "bases": _bases,
		"people": _people, "chapters": _chapters, "following": _following}))
	file.close()
	var profile := _folder.path_join("play-profile")
	var previous := {}
	for key: String in ["APPDATA", "XDG_DATA_HOME", "VAHREN_RESULT_PROFILE"]:
		previous[key] = OS.get_environment(key)
		OS.set_environment(key, profile)
	current_scene.queue_free()
	await process_frame
	var output := []
	var code := OS.execute(OS.get_executable_path(), ["--path", ProjectSettings.globalize_path("res://"),
		"--resolution", "1920x1080", "--fixed-fps", "60", "--rendering-method", "gl_compatibility",
		"--audio-driver", "Dummy", "--script", SCRIPT, "--", "play=" + Marshalls.utf8_to_base64(request)], output, true)
	for key: String in previous:
		if String(previous[key]).is_empty():
			OS.unset_environment(key)
		else:
			OS.set_environment(key, previous[key])
	var log := "".join(output)
	var received_result: Variant = Loader.load_json(_folder.path_join("checked.json"))
	if not _check(code == 0 and log.contains("result-cinematics-profiles=pass")
			and not log.contains("SCRIPT ERROR") and not log.contains("\nERROR:")
			and received_result is Dictionary and received_result.failed == 0,
			"空のユーザープロファイルを持つ画面付き別プロセスで確認"):
		if received_result is Dictionary:
			for label: String in received_result.failed_labels:
				print("別プロファイルの失敗　" + label)
		print(log)
		return
	_passed += int(received_result.passed)
	for route: Dictionary in received_result.routes:
		print("%s　%s　%d刻み　勝った側の元隊長：%s、経験値 %d" % [
			route.faction, "勝利" if route.outcome == "win" else "敗北", route.ticks,
			"生還" if route.winner_survived else "戦闘不能・撤退", route.winner_exp])


func _play_moved(request: String) -> void:
	var job: Dictionary = Loader.load_json(request)
	_receipt_path = request.get_base_dir().path_join("checked.json")
	_factions.assign(job.factions)
	_bases.assign(job.bases)
	_people.assign(job.people)
	_chapters.assign(job.chapters)
	_following = job.following
	_slot = 5
	var profile := OS.get_environment("VAHREN_RESULT_PROFILE").replace("\\", "/").to_lower()
	if not _check(DisplayServer.get_name() != "headless" and not profile.is_empty()
			and OS.get_user_data_dir().replace("\\", "/").to_lower().begins_with(profile + "/")
			and not FileAccess.file_exists(_bridge.save_path(0)) and not FileAccess.file_exists(_bridge.save_path(_slot)),
			"画面表示と空のプロファイル、空の保存枠を確認"):
		return
	for side in FACTIONS.size():
		await _play(job.path, side)
	print("result-cinematics win=%d lose=%d" % [_seen.win, _seen.lose])
	_check(_played == FACTIONS.size() and _seen.win == 1 and _seen.lose == 1,
		"両勢力で通常の勝利・敗北の両経路と保存再開を確認")
	_check(_journeys.any(func(route: Dictionary) -> bool:
		return route.winner_survived and int(route.winner_exp) > 0),
		"勝った側の元隊長が生還し経験値を得る経路を通した")
	if _failed == 0:
		print("result-cinematics-profiles=pass")


func _play(path: String, side: int) -> void:
	var game := await _title()
	var faction: String = FACTIONS[side]
	_press(game.dialog, "戦略地図を作る")
	var editor := game.get_child(game.get_child_count() - 1)
	_press(editor, "開く…")
	_last_file(editor).file_selected.emit(path)
	await process_frame
	if not _check(_press(editor, "試遊") and _press(game.dialog, faction + "　（", true)
			and game.core.story.event == _chapters[side], faction + "：移動先の試遊で開始会話を開く"):
		return
	var source := _bases[side]
	var target := _bases[1 - side]
	if not _check(_press(game._story_view._footer, "次へ") and _press(game._story_view._footer, "戦略地図へ")
			and game.core.story.base == target, faction + "：作った会話から出撃指定へ進む"):
		return
	var wait_until := Time.get_ticks_msec() + 7000
	while not game.core.is_player_turn() and game.dialog == null and Time.get_ticks_msec() < wait_until:
		await process_frame
	if not _check(game.core.is_player_turn() and game.dialog == null, faction + "：自分の番になる"):
		return
	_click(game.overlay, game.base_pos(source))
	await process_frame
	if not _check(_click_item(game.person_list, _people[side]) and _press(game, "出撃"),
			faction + "：隊長を選んで出撃"):
		return
	if not _check(game.core.persons[_people[0]].get("battle_bonuses", {}).get("hp") == 2000
			and game.core.can_target_faction(_factions[side], _factions[1 - side])
			and not game.core.can_target_faction(_factions[1 - side], _factions[side]),
			"書き出した章のLuaで戦闘前の補正と片方向の停戦が入る"):
		return
	var before := _state(game, target)
	var exp_per_win := int(game.core.rules.get("exp_per_win", 1))
	var exp_per_level := int(game.core.rules.get("exp_per_level", 3))
	_click(game.overlay, game.base_pos(target))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), faction + "：通常の戦闘を開く"):
		return
	await scene_changed
	var battle := current_scene
	var sim = battle.sim
	if not sim.auto_teams[0]:
		_key(KEY_C)
	_key(KEY_3)
	var limit := Time.get_ticks_msec() + 45000
	while sim.winner == -1 and Time.get_ticks_msec() < limit:
		await process_frame
	await process_frame
	if not _check(sim.winner in [0, 1, 2] and battle.end_label.visible,
			faction + "：通常の戦闘が実際に決着"):
		return
	var won: bool = sim.winner == int(_bridge.battle_request.stage._attack_team)
	var outcome := "win" if won else "lose"
	var ticks: int = sim.tick
	var winning_person: String = _people[side if won else 1 - side]
	var winner_state: String = sim.battle_person_state(winning_person)
	if not _check(winner_state in ["alive", "defeated", "withdrawn"], "戦場で勝者の元隊長を特定"):
		return
	var winner_survived := winner_state == "alive"
	_key(KEY_ENTER)
	await scene_changed
	game = current_scene
	var result := _state(game, target)
	if not _check(game.dialog != null and game.core.story.get("battle_won") == won
			and result.owner == _factions[side if won else 1 - side],
			"戦闘結果に実際の勝敗と領地が反映"):
		return
	for id: String in _people:
		var expected_level: int = before[id][2]
		var expected_exp: int = before[id][3]
		if id == winning_person and winner_survived:
			expected_exp += exp_per_win
			if expected_exp >= exp_per_level:
				expected_level += 1
				expected_exp = 0
		if not _check(result[id][2] == expected_level and result[id][3] == expected_exp,
				"隊長の戦場での生還と勝敗に応じて経験値を反映（%s）" % id):
			return
	_key(KEY_F5)
	var saved: Variant = Loader.load_json(_bridge.save_path(0))
	if not _check(saved is Dictionary and saved.get("story", {}).get("battle_won") == won
			and saved.story.get("event") == _chapters[side], "戦略に戻った結果画面でF5保存"):
		return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"タイトルを作り直し、通常のロード画面で続きから開く"):
		return
	var story: Control = game._story_view
	var film: Dictionary = Film[outcome]
	if not _check(story != null and story._shot_active and story.flow.current().title == film.title
			and story.flow.context.battle == outcome and not game.core.story.has("battle_won"),
			"保存した勝敗の演出へ一度だけ入り、勝敗の受け渡しを消費する"):
		return
	if not _check(_same_campaign(game, target, result), "再開した時の領地と両隊長の経験値が一致"):
		return
	if not await _film_pixels(story, outcome, false) or not await _film_pixels(story, outcome, true):
		return
	var deadline := Time.get_ticks_msec() + 12000
	while story._shot_active and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(story.flow.current().kind == "end" and story.flow.current().text == ENDINGS[side][0 if won else 1],
			"演出は自然に終わり、同じ結果の結末に一回だけ進む"):
		return
	if not _check(_press(story._footer, "閉じる") and game._story_view != null
			and game.core.story.event == _following[outcome]
			and game._story_view.flow.current().text == film.line
			and game._story_view.flow.context.battle == outcome, "結末の次章リンクから同じ勝敗の会話へ進む"):
		return
	story = game._story_view
	if not _check(_press(story._footer, "次へ") and _press(story._footer, "閉じる")
			and game._story_view == null and game.core.story.is_empty(), "次章の後は戦闘演出が再発せず戦略へ戻る"):
		return
	if game.dialog != null:
		_press(game.dialog, "閉じる [Esc]")
	if not _check(_same_campaign(game, target, result)
			and _press(game, "システム（セーブ・設定・ヘルプ）") and _press(game.dialog, "セーブ")
			and _press(game.dialog, "スロット %d：" % _slot, true), "演出後も領地・人材を保って通常セーブする"):
		return
	game = await _title()
	if _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "スロット %d：" % _slot, true)
			and _same_campaign(game, target, result) and game.core.story.is_empty()
			and game._story_view == null, "章を終えた保存を開いても結果演出を再生しない"):
		_seen[outcome] += 1
		_played += 1
		_journeys.append({"faction": faction, "outcome": outcome, "ticks": ticks,
			"winner_survived": winner_survived, "winner_exp": result[winning_person][3]})
	DirAccess.remove_absolute(_bridge.save_path(_slot))


func _same_campaign(game: Node, target: String, expected: Dictionary) -> bool:
	if game.core == null:
		return false
	var state := _state(game, target)
	for key: String in ["owner"] + Array(_people):
		if state[key] != expected[key]:
			return false
	return true


# 時刻を直接設定せず、通常の演出が進むのを待って背景と字幕を描いた画素を読む。
func _film_pixels(story: Control, outcome: String, later: bool) -> bool:
	var target := 1.05 if later else 0.15
	while story._shot_active and story._clock < target:
		await process_frame
	await RenderingServer.frame_post_draw
	var film: Dictionary = Film[outcome]
	var canvas: Control = story._canvas
	var pose: Dictionary = canvas._pose
	var caption: String = film.after if later else film.before
	if not _check(story._shot_active and absf(story._clock - target) < 0.20 and pose.texts.size() == 1
			and pose.texts[0].pose.text == caption, "実際の時計で「%s」の字幕へ切り替わる" % caption):
		return false
	var image := root.get_texture().get_image()
	var stage: Transform2D = canvas.get_global_transform_with_canvas() * canvas._stage_view()
	var actual := image.get_pixelv(Vector2i(stage * Vector2(420, 220)))
	var position: Vector2 = stage * Vector2(float(pose.texts[0].pose.x), float(pose.texts[0].pose.y))
	var glyphs := 0
	for y in range(int(position.y) - 45, int(position.y) + 3):
		for x in range(int(position.x) - 240, int(position.x) + 240):
			var color := image.get_pixel(x, y)
			if minf(color.r, minf(color.g, color.b)) > 0.85:
				glyphs += 1
	var wanted: Color = film.color
	var matches := absf(actual.r - wanted.r) < 0.02 and absf(actual.g - wanted.g) < 0.02 \
		and absf(actual.b - wanted.b) < 0.02 and glyphs > 20
	var capture := OS.get_environment("VAHREN_RESULT_CINEMA_CAPTURE")
	if matches and later and not capture.is_empty():
		_check(image.save_png(capture + "-" + outcome + ".png") == OK, "勝敗を分けた演出の画面を記録")
	return _check(matches, "運んだ背景と「%s」の字形を画面で確認" % caption)


# 別プロセスの失敗理由をWindowsで文字化けせず親側から読めるよう、結果と一緒に残す。
func _check(ok: bool, label: String) -> bool:
	if not ok:
		_failed_labels.append(label)
	return super._check(ok, label)
