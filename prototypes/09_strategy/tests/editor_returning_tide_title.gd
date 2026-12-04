# 通常のタイトルから同梱作品を選び、両勢力の序章に入れることを確かめる。
extends SceneTree

const ENTRY := "「返し潮の灯台」を遊ぶ"
const HARBOR := "「潮を越えて、石の砦へ」を遊ぶ"
const PLAYERS := {
	"汐杭の舟組": ["boat_union", "w_field", "west_reed"],
	"岬守の烽火隊": ["beacon_watch", "e_field", "east_flat"],
}

var _passed := 0
var _failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var bridge := root.get_node("Bridge")
	var capture := OS.get_environment("VAHREN_TIDE_TITLE_CAPTURE")
	var take_capture := not capture.is_empty() and DisplayServer.get_name() != "headless"
	for label: String in PLAYERS:
		bridge.core = null
		change_scene_to_file("res://scenes/strategy.tscn")
		await scene_changed
		var game := current_scene
		await process_frame
		await process_frame
		_check(_fits(game.dialog), "通常のタイトルが画面内に収まる")
		var entry := _button(game.dialog, ENTRY)
		if not _check(entry != null and _fits(entry), "通常のタイトルから『返し潮の灯台』を開ける"):
			continue
		# 直前の持ち運び作品の保存先を同梱作品に引き継がない。
		game._workshop_portable_work = {"path": "previous-work"}
		entry.pressed.emit()
		await process_frame
		await process_frame
		_check(game._workshop_scenario.get("name") == "返し潮の灯台" and game._workshop_portable_work.is_empty(),
			"同梱の作品を開き、直前の作品の移設情報を取り除く")
		_check(_fits(game.dialog), "新作の勢力選択が画面内に収まる")
		_check(_button(game.dialog, HARBOR) != null and _button(game.dialog, "続きから（ロード）") != null
			and _button(game.dialog, "戦略地図を作る") != null, "既存の見本・ロード・制作の入口を使える")
		var actual_players: Array[String] = []
		for child: Button in game.dialog.find_children("*", "Button", true, false):
			if "行動順の値" in child.text:
				actual_players.append(child.text.get_slice("　", 0))
		_check(actual_players == ["汐杭の舟組", "岬守の烽火隊"], "遊べる二勢力だけが並ぶ")
		if take_capture and label == "汐杭の舟組":
			await RenderingServer.frame_post_draw
			var screenshot := root.get_texture().get_image()
			_check(screenshot.get_size() == Vector2i(1920, 1080) and screenshot.save_png(capture) == OK,
				"勢力選択の画面を1920×1080で保存する")
		var standard := _button(game.dialog, "標準のシナリオへ")
		if not _check(standard != null, "標準のシナリオに戻る操作が出る"):
			continue
		standard.pressed.emit()
		_check(game._workshop_scenario.is_empty(), "標準のシナリオへ戻れる")
		var reopened := _button(game.dialog, ENTRY)
		if not _check(reopened != null, "標準へ戻った後も同梱作品を開ける"):
			continue
		reopened.pressed.emit()
		var player := _button(game.dialog, label + "　", true)
		if not _check(player != null, label + "を選べる"):
			continue
		player.pressed.emit()
		var expected: Array = PLAYERS[label]
		var story = game._story_view
		if not _check(game.core != null and game.core.player_faction() == expected[0]
				and game.core.story.get("event") == expected[1] and is_instance_valid(story),
				label + "の序章が始まる"):
			continue
		var next := _button(story, "次へ")
		if not _check(next != null, label + "の序章を進められる"):
			continue
		next.pressed.emit()
		var leave := _button(story, "戦略地図へ")
		if not _check(leave != null, label + "の野戦の案内を表示する"):
			continue
		leave.pressed.emit()
		_check(game.core.story.get("base") == expected[2] and not game.core.is_base_visible("tide_keep"),
			label + "の正しい野戦を待ち、未公開の灯台城を隠している")
	bridge.core = null
	await process_frame
	print("返し潮の灯台のタイトル　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed > 0 or _passed != 28 + int(take_capture)))


func _fits(control: Control) -> bool:
	return control.is_visible_in_tree() and Rect2(Vector2.ZERO, Vector2(1920, 1080)).encloses(control.get_global_rect())


func _button(parent: Node, label: String, prefix := false) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label or (prefix and button.text.begins_with(label)):
			return button
	return null


func _check(ok: bool, label: String) -> bool:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG ", label)
	return ok
