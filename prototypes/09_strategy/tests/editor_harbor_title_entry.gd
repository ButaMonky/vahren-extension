# 自作の野戦と攻城の作品に、通常タイトルから入れることを確かめる。
extends SceneTree

const ENTRY := "「潮を越えて、石の砦へ」を遊ぶ"
const PLAYERS := {"汐杭の舟組":"west_field_chapter", "岬守の烽火隊":"east_field_chapter"}

var _ok := 0
var _ng := 0


func _initialize() -> void:
	_run.call_deferred()


# 標準へ戻る操作と、実際に開始する双方の勢力を通す。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var bridge := root.get_node("Bridge")
	bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	var entry := _button(game.dialog, ENTRY)
	if _check(entry != null and entry.is_visible_in_tree(), "通常タイトルに新作の入口が出る"):
		entry.pressed.emit()
		await process_frame
		await process_frame
		_check(game._workshop_scenario.name == "潮を越えて、石の砦へ" and game._workshop_portable_work.is_empty(),
			"同梱の新作が開き、先に開いた作品の移設情報を混ぜない")
		_check(_button(game.dialog, "汐杭の舟組", true) != null and _button(game.dialog, "岬守の烽火隊", true) != null
			and _button(game.dialog, "入り江の占拠隊", true) == null, "遊べる二勢力だけが選択欄に出る")
		var located: Rect2 = game.dialog.get_global_rect()
		_check(located.position.y >= 0.0 and located.end.y <= 1080.0, "入口を追加したタイトル欄が画面内に収まる")
		_check(_button(game.dialog, "戦略地図を作る") != null and _button(game.dialog, "続きから（ロード）") != null
			and _button(game.dialog, "木橋の戦いの見本を遊ぶ") != null, "既存の見本・作者の入口とロードが残る")
		var capture := OS.get_environment("VAHREN_HARBOR_TITLE_CAPTURE")
		if not capture.is_empty() and DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			_check(root.get_texture().get_image().save_png(capture) == OK, "新作の勢力選択を撮影する")
		_button(game.dialog, "標準のシナリオへ").pressed.emit()
		_check(game._workshop_scenario.is_empty(), "標準のシナリオへ戻れる")
		for label: String in PLAYERS:
			bridge.core = null
			change_scene_to_file("res://scenes/strategy.tscn")
			await scene_changed
			game = current_scene
			_button(game.dialog, ENTRY).pressed.emit()
			_button(game.dialog, label, true).pressed.emit()
			await process_frame
			_check(game.core.scenario.name == "潮を越えて、石の砦へ" and game.core.story.get("event") == PLAYERS[label]
				and is_instance_valid(game._story_view), label + "の序章を通常タイトルから始められる")
	bridge.core = null
	await process_frame
	print("港の新作の入口　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


# 日本語の表示そのものを探し、ボタンの押された信号を使う。
func _button(parent: Node, label: String, partial := false) -> Button:
	for button: Button in parent.find_children("*", "Button", true, false):
		if button.text == label or (partial and button.text.begins_with(label + "　")):
			return button
	return null


func _check(ok: bool, label: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG: " + label)
	return ok
