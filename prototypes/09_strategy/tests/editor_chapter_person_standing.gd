# 作者の下見と通常開始で、戦功・信用による章分岐と保存再開を確認する。
extends "res://tests/editor_chapter_person_rewards.gd"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	_bridge = root.get_node("Bridge")
	var source := Document.new()
	if _check(not FileAccess.file_exists(_bridge.save_path(0)), "未使用のクイックセーブ枠を使用") \
			and _check(source.open(SAMPLE) == OK, "渡し守の作品を読む"):
		source.data.intro_events = {"ferrymen": "ferry_report"}
		source.data.events = [{"id": "ferry_report", "name": "渡し場の報告", "start": "commend", "nodes": [
			{"id": "commend", "kind": "lua_effect", "lua": "add_person_merits('mio', 12)\nadd_person_trust('mio', 5)", "next": "report"},
			{"id": "report", "kind": "dialogue", "speaker": "ミオ", "text": "渡し場の守りを終えました。", "next": "judge"},
			{"id": "judge", "kind": "branch", "lua": "return person_merits('mio') >= 13 and person_trust('mio') >= 7",
				"yes": "command", "no": "wait"},
			{"id": "command", "kind": "end", "text": "渡し場の指揮を任された。"},
			{"id": "wait", "kind": "end", "text": "次の報告を待つ。"}]}]
		await _author_standing(source)
		await _preview_standing(source.data)
		await _play_standing(source.data)
		if FileAccess.file_exists(_bridge.save_path(0)):
			DirAccess.remove_absolute(_bridge.save_path(0))
	_bridge.core = null
	print("戦功・信用の下見と通常開始 成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0))


func _author_standing(doc: Document) -> void:
	var dialog := PersonDialog.new()
	dialog.document = doc
	root.add_child(dialog)
	dialog.popup_centered()
	await process_frame
	var merits := dialog.find_child("PersonMeritsSpin", true, false) as SpinBox
	var trust := dialog.find_child("PersonTrustSpin", true, false) as SpinBox
	if _check(merits != null and trust != null and merits.value == 0 and trust.value == 0,
			"人材編集で旧作品の初期値を両方0と表示"):
		merits.get_line_edit().text = "1"
		merits.apply()
		trust.get_line_edit().text = "2"
		trust.apply()
		# #846 から既存の人材は打ったその場で反映し、［適用］は隠れる。値が入ったことだけを確かめる。
		_check(doc.data.persons[0].get("merits") == 1
			and doc.data.persons[0].get("trust") == 2, "人材編集から戦功1・信用2を設定")
	dialog.queue_free()
	await process_frame


func _preview_standing(doc: Dictionary) -> void:
	var editor := EventEditor.new()
	editor.scenario = doc
	root.add_child(editor)
	await process_frame
	if _check(_press(editor, "冒頭から下見"), "作者画面から下見を開始"):
		var view = editor._preview
		if _check(view != null and view.flow.current_id == "report", "戦功と信用を加えたあと報告の会話を表示"):
			_check(_visible_text(view, "個人の戦功の下見　ミオ → 13")
				and _visible_text(view, "個人の信用の下見　ミオ → 7"), "下見に人材名と二つの値を別々に表示")
			if DisplayServer.get_name() != "headless":
				await RenderingServer.frame_post_draw
				_check(root.get_texture().get_image().save_png(ProjectSettings.globalize_path(
					"user://chapter-person-standing.png")) == OK, "戦功と信用の下見を撮影")
			_check(_press(view, "次へ") and view.flow.current_id == "command", "両方の条件を満たして指揮を任される分岐")
	_check(doc.persons[0].get("merits") == 1 and doc.persons[0].get("trust") == 2, "下見は作者の元データを変えない")
	editor.queue_free()
	await process_frame


func _play_standing(doc: Dictionary) -> void:
	var game := await _title()
	game._workshop_scenario = doc
	game._open_title()
	if not _check(_press(game.dialog, "渡し守　（", true), "通常タイトルで渡し守を選択"): return
	await process_frame
	if not _check(game._story_view.flow.current_id == "report" and game.core.persons.mio.get("merits") == 13,
			"通常の章で人材の戦功が加わる"): return
	_key(KEY_F5)
	if not _check(FileAccess.file_exists(_bridge.save_path(0)), "分岐前の報告の会話で保存"): return
	game = await _title()
	if not _check(_press(game.dialog, "続きから（ロード）") and _press(game.dialog, "すばやく 0", true),
			"通常タイトルから報告へ再開"): return
	await process_frame
	var story = game._story_view
	if not _check(story != null and story.flow.current_id == "report" and game.core.persons.mio.get("merits") == 13
			and game.core.persons.mio.get("trust") == 7, "再開で戦功・信用を二重に加えない"): return
	_check(_press(story, "次へ") and story.flow.current_id == "command"
		and _visible_text(story, "渡し場の指揮を任された。"), "再開後の通常プレイでも同じ決着へ進む")
