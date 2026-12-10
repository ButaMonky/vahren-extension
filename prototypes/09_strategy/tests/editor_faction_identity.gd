# 作者が付けた旗・紋章・説明と関係を、作品を移した後のゲーム開始で確かめる。
extends SceneTree

const Editor := preload("res://scripts/strategy/scenario_faction_editor.gd")
const Author := preload("res://scripts/strategy/scenario_authoring.gd")
const Loader := preload("res://scripts/data_loader.gd")
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	var work := Author.new()
	work.data = Loader.load_json("res://data/strategy/city_workshop.json")
	work.data.roads.append(["workshop_west", "workshop_east"])
	var editor := Editor.new()
	editor.document = work
	root.add_child(editor)
	editor.popup_centered()
	await process_frame
	var text_field := editor.find_child("StrategyFactionDescription", true, false) as TextEdit
	if not _check(text_field != null, "勢力の説明を入力できる"):
		editor.free()
		_finish()
		return
	var folder := "user://faction-id-check-%d" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(folder)
	var flag := folder.path_join("wave.png")
	var crest := folder.path_join("star.png")
	_art(flag, Color("#16a69b"), Color("#ffdb78"))
	_art(crest, Color("#163d71"), Color("#aff8f3"))
	text_field.text = "潮を読む船団\n灯台を守る。"
	text_field.text_changed.emit()
	await _pick_art(editor, "StrategyFactionFlagPick", flag)
	await _pick_art(editor, "StrategyFactionCrestPick", crest)
	var first: String = work.data.factions[0].id
	var foe: String = work.data.factions[1].id
	text_field.text = "波".repeat(1002)
	text_field.text_changed.emit()
	_check(work.data.factions[0].description.length() == 1000 and text_field.text.length() == 1000,
		"貼り付けた長文を1000文字に収める")
	text_field.text = "潮を読む船団\n灯台を守る。"
	text_field.text_changed.emit()
	var other := editor.find_child("StrategyFactionRelationTarget", true, false) as OptionButton
	var relation := editor.find_child("StrategyFactionRelation", true, false) as OptionButton
	_option(other, foe)
	_option(relation, "truce")
	_check(work.data.faction_relations[0][2] == "truce", "停戦を設定できる")
	_option(relation, "hostile")
	_check(not work.data.has("faction_relations"), "敵対を選ぶと省略時の関係に戻る")
	_option(relation, "allied")
	var list := editor.find_child("StrategyFactionList", true, false) as OptionButton
	list.select(1)
	list.item_selected.emit(1)
	_option(other, first)
	_check(relation.get_selected_metadata() == "allied", "相手の勢力を選んでも同じ同盟が見える")
	list.select(0)
	list.item_selected.emit(0)
	_option(other, foe)
	_check(work.data.get("faction_relations", []).size() == 1, "二勢力の最初の関係を設定できる")
	var png := OS.get_environment("VAHREN_FACTION_ID_SCREENSHOT")
	if not png.is_empty():
		await RenderingServer.frame_post_draw
		editor.get_texture().get_image().save_png(png)
	editor.free()

	var save_path := folder.path_join("work.json")
	var pack := folder.path_join("pack")
	var moved := folder.path_join("moved")
	if _check(work.save(save_path) == OK and work.open(save_path) == OK, "勢力設定を保存できる " + work.problem):
		if _check(work.export_portable(pack) == OK, "旗と紋章を作品に同梱できる " + work.problem):
			DirAccess.remove_absolute(flag)
			DirAccess.remove_absolute(crest)
			if _check(DirAccess.rename_absolute(pack, moved) == OK, "別のフォルダーへ移す"):
				var relocated := Author.new()
				var document := moved.path_join(Author.Assets.FILE_NAME)
				if _check(relocated.open(document) == OK, "元の画像なしで移動した作品を開く " + relocated.problem):
					var faction: Dictionary = relocated.data.factions[0]
					_check(FileAccess.file_exists(faction.flag) and FileAccess.file_exists(faction.crest)
						and faction.description.contains("\n"), "移動先でも二枚の絵と複数行の説明が残る")
					await _start_game(relocated.data, first, foe)
					DirAccess.remove_absolute(faction.flag)
					var repair := Author.new()
					var opened := repair.open(document, true, true)
					var found: Dictionary = {}
					if opened == OK:
						for issue: Dictionary in repair.asset_issues():
							if issue.get("route") == "repair_faction" and issue.get("slot") == "flag":
								found = issue
					if _check(not found.is_empty() and found.get("id") == first,
							"欠けた旗から使っている勢力と欄が分かる"):
						_check(repair.repair_asset(found, faction.crest, false)
							and repair.asset_issues().is_empty(), "欠けた旗の参照を修復できる")
	_clean(folder)
	_finish()


func _art(path: String, base: Color, mark: Color) -> void:
	var image := Image.create(36, 24, false, Image.FORMAT_RGBA8)
	image.fill(base)
	image.fill_rect(Rect2i(4, 9, 28, 6), mark)
	image.fill_rect(Rect2i(14, 4, 8, 16), mark)
	image.save_png(path)


func _pick_art(editor: Window, control: String, path: String) -> void:
	var choose := editor.find_child(control, true, false) as Button
	if not _check(choose != null, control + "のPNGを選べる"):
		return
	choose.pressed.emit()
	await process_frame
	var dialog := editor.find_child("StrategyFactionArtFile", true, false) as FileDialog
	if _check(dialog != null, "素材を選ぶ窓を開く"):
		dialog.hide()
		dialog.file_selected.emit(path)
	await process_frame


func _option(menu: OptionButton, id: String) -> void:
	if menu == null:
		_check(false, "選ぶ欄がある")
		return
	for i in menu.item_count:
		if menu.get_item_metadata(i) == id:
			menu.select(i)
			menu.item_selected.emit(i)
			return
	_check(false, "選択項目がある " + id)


func _start_game(data: Dictionary, first: String, foe: String) -> void:
	var bridge := root.get_node("Bridge")
	bridge.core = null
	change_scene_to_file("res://scenes/strategy.tscn")
	await scene_changed
	var game := current_scene
	game._workshop_scenario = data
	game._open_title()
	await process_frame
	var start := game.find_child("FactionStart_" + first, true, false) as Button
	var description := game.find_child("FactionDescription_" + first, true, false) as Label
	_check(start != null and start.icon != null and description != null and description.text.contains("灯台"),
		"勢力選択に紋章と説明が出る")
	var capture := OS.get_environment("VAHREN_FACTION_TITLE_SCREENSHOT")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
	var many := data.duplicate(true)
	for i in 12:
		many.factions.append({"id": "extra%d" % i, "name": "追加の勢力%d" % i, "color": "#555555",
			"money": 0, "initiative": 50, "description": "勢力の説明"})
	game._workshop_scenario = many
	game._open_title()
	await process_frame
	await process_frame
	var scroll := game.find_child("FactionStartScroll", true, false) as ScrollContainer
	_check(scroll != null and scroll.get_v_scroll_bar().max_value > scroll.get_v_scroll_bar().page
		and game.dialog.position.y >= 0.0, "勢力が増えても一覧だけがスクロールし下のボタンが画面に残る")
	game._workshop_scenario = data
	game._open_title()
	await process_frame
	start = game.find_child("FactionStart_" + first, true, false) as Button
	if start != null:
		start.pressed.emit()
		await process_frame
		_check(game.core.player_faction() == first and game.core.faction_relation(first, foe) == "allied",
			"通常のゲーム開始から、選んだ勢力と最初の同盟を使う")
		_check(game.core.can_attack(["pilot"], "workshop_east").contains("同盟・停戦"),
			"道でつながっていても同盟の拠点に出撃できない")
		var texture: Texture2D = game._faction_flag(first)
		_check(texture != null and texture.get_image().get_pixel(0, 0).is_equal_approx(Color("#16a69b"))
			and game._faction_flag(foe) == null, "戦略地図では持ち主の旗を読み、未設定の勢力には旗を出さない")
	game.queue_free()
	await process_frame
	bridge.core = null


func _clean(folder: String) -> void:
	for name in DirAccess.get_directories_at(folder):
		_clean(folder.path_join(name))
	for name in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(name))
	DirAccess.remove_absolute(folder)


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + label)
	return ok


func _finish() -> void:
	print("勢力の旗・紋章・初期関係　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))
