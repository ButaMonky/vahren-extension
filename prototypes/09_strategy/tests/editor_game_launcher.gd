# ゲーム選択から勢力ごとの作品を開き、保存と制作の入口を実画面で通す。
extends SceneTree

const SELECTOR := "res://scenes/game_launcher.tscn"
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var bridge := root.get_node("Bridge")
	for profile: String in ["standard", "examples"]:
		bridge.select_game_profile(profile)
		if not _check(not FileAccess.file_exists(bridge.save_path(0)), "空の試験用プロファイルを使う"):
			_finish()
			return
	bridge.select_game_profile("")
	await _check_paths(bridge)
	for profile: String in ["standard", "examples"]:
		bridge.select_game_profile(profile)
		var path: String = bridge.save_path(0)
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	bridge.select_game_profile("")
	bridge.core = null
	_finish()


func _check_paths(bridge: Node) -> void:
	var audio := root.get_node("Audio")
	if not _check(ProjectSettings.get_setting("application/run/main_scene") == SELECTOR, "通常起動でゲーム選択を開く"): return
	change_scene_to_file(SELECTOR)
	await scene_changed
	await process_frame
	if not _check(_button(current_scene, "GameSelect_standard") != null and _button(current_scene, "GameSelect_examples") != null,
			"標準ゲームと、見本をまとめたゲームを選べる"): return
	_check(audio.music.get("id") == "menu_four_lands" and audio.music.get("len", 0.0) > 9.0,
		"標準ゲームのメニュー曲を読み込み、ループ再生する")
	if not _check(_press(current_scene, "LaunchSelectedGame"), "標準ゲームを起動"): return
	await scene_changed
	if not _check(bridge.game_profile == "standard" and _press(current_scene, "GameMenuNew"), "標準ゲームのタイトルからはじめからを選ぶ"): return
	if not _check(_press(current_scene, "GameFaction_blue"), "標準の勢力を選ぶ"): return
	if not _check(bridge.core.player_faction() == "blue" and bridge.save_game(0), "標準ゲームで勢力を始め、旧来の枠に保存する"): return
	var standard: String = bridge.save_path(0)
	_check(not bridge.core.to_dict().has("scenario"), "標準ゲームのセーブ形式を保つ")
	current_scene._system_item("title")
	if not _check(_press(current_scene, "GameMenuSelect"), "プレイを終えてゲーム選択へ戻る"): return
	await scene_changed
	await process_frame
	var launcher := current_scene
	var previous: Texture2D = launcher._backdrop.texture
	if not _check(_press(launcher, "GameSelect_examples") and launcher._backdrop.texture != previous,
			"見本を選ぶと全画面の絵が切り替わる"): return
	_check(audio.music.get("id") == "menu_waterways" and audio.music.get("len", 0.0) > 11.0,
		"見本ゲームを選ぶと別のメニュー曲へ切り替わる")
	var capture := OS.get_environment("VAHREN_GAME_LAUNCHER_CAPTURE")
	if not capture.is_empty() and DisplayServer.get_name() != "headless":
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(capture) == OK, "ゲーム選択の画面写真を保存する")
	if not _check(_press(launcher, "LaunchSelectedGame"), "見本のゲームを起動"): return
	_check("読み込んでいます" in launcher._status.text, "画面が切り替わるまで読み込みを表示する")
	await scene_changed
	if not _check(bridge.game_profile == "examples" and bridge.save_path(0) != standard,
			"見本のタイトルは標準と別の保存枠を使う"): return
	var game := current_scene
	for page: String in ["設定", "ヘルプ"]:
		if not _check(_press_text(game.dialog, page) and _press_text(game.dialog, "戻る")
				and _button(game, "GameMenuNew") != null and bridge.game_profile == "examples",
				"見本の%sから同じゲームのタイトルへ戻る" % page): return
	await process_frame
	var new_button := _button(game, "GameMenuNew")
	_check(new_button != null and root.gui_get_focus_owner() == new_button and not new_button.focus_next.is_empty(),
		"キーボードでタイトルの最初の項目を選んでいる")
	if not _check(_press(game, "GameMenuNew") and _press(game, "GameFaction_ferry_council"), "勢力を先に選んで該当作品の一覧へ進む"): return
	_check(_button(game, "GameScenario_city") != null and _button(game, "GameScenario_bridge") != null
		and _button(game, "GameScenario_watergate") != null and _button(game, "GameScenario_harbor") == null,
		"評議会の3作品を並べ、同じローカルIDを使う別勢力の作品を混ぜない")
	var title_capture := OS.get_environment("VAHREN_GAME_SCENARIOS_CAPTURE")
	if not title_capture.is_empty() and DisplayServer.get_name() != "headless":
		await process_frame
		await RenderingServer.frame_post_draw
		_check(root.get_texture().get_image().save_png(title_capture) == OK, "勢力別シナリオ一覧の写真を保存する")
	if not _check(_press_text(game.dialog, "勢力選びへ戻る") and _press(game, "GameFaction_boat_union")
			and _button(game, "GameScenario_harbor") != null and _press(game, "GameScenario_returning"),
			"舟組を選び、IDの違う二つの見本から返し潮を始める"): return
	if not _check(bridge.core.player_faction() == "boat_union" and bridge.core.scenario.name == "返し潮の灯台"
			and bridge.save_game(0), "見本で選んだ勢力と作品が一致し、別枠に保存できる"): return
	game._close_story()
	game.core.game_over = "win"
	game._open_game_over()
	if not _check(_press_text(game.dialog, "タイトルへ") and _button(game, "GameMenuNew") != null
			and bridge.game_profile == "examples", "見本の結末からも見本のタイトルへ戻る"): return
	bridge.core = null
	change_scene_to_file(SELECTOR)
	await scene_changed
	await process_frame
	if not _check(_press(current_scene, "LaunchSelectedGame"), "選んでいた見本ゲームを開き直せる"): return
	await scene_changed
	game = current_scene
	if not _check(_press(game, "GameMenuContinue") and _press_text(game.dialog, "すばやく 0", true),
			"見本のタイトルから見本の保存枠を開く"): return
	_check(bridge.core != null and bridge.core.player_faction() == "boat_union" and bridge.core.scenario.name == "返し潮の灯台",
		"見本の続きは標準の同じ番号の枠を読まない")
	bridge.core = null
	change_scene_to_file(SELECTOR)
	await scene_changed
	await process_frame
	if not _check(_press_text(current_scene, "戦略地図を作る"), "ゲーム選択から戦略地図エディターに入る"): return
	await scene_changed
	await process_frame
	var editor := current_scene.find_child("StrategyFileMenu", true, false)
	_check(editor != null and bridge.game_profile.is_empty(), "制作ツールをプレイ用の保存枠から切り離す")
	change_scene_to_file(SELECTOR)
	await scene_changed
	if not _check(_press_text(current_scene, "マップエディター"), "ゲーム選択の制作欄からマップエディターを開く"): return
	await scene_changed
	_check(current_scene.scene_file_path == "res://scenes/editor.tscn", "従来のマップエディターが起動する")


func _button(parent: Node, id: String) -> Button:
	if parent == null:
		return null
	for button: Button in parent.find_children(id, "Button", true, false):
		if button.is_visible_in_tree():
			return button
	return null


func _press(parent: Node, id: String) -> bool:
	var button := _button(parent, id)
	if button == null or button.disabled:
		return false
	if id.begins_with("GameSelect_"):
		button.grab_focus()
	button.pressed.emit()
	return true


func _press_text(parent: Node, text: String, prefix := false) -> bool:
	if parent == null:
		return false
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.disabled and (button.text.begins_with(text) if prefix else button.text == text):
			button.pressed.emit()
			return true
	return false


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("ゲーム選択と専用のタイトル　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))
