# PR #225 の点検作品から戦場を外し、作者の画面操作で復旧して通常戦闘に入る。
# 点検作品は --fixture=<フォルダー> または報告書に同梱されたものを使う。
extends "res://tests/editor_blank_project_campaign.gd"

const FIXTURE := "res://../../docs/codex/reports/scenario-asset-repair/fixture"
const SCENARIO_TITLE := "風待ち峠の二つの道"
const PRIOR_TITLE := "保存していない前の作品"
const MISSING := "assets/0001.json"
const MAP_CHOOSER := "ゲーム用の地図を選ぶ…"
const CANCEL_REPAIR := "修復を取り消す…"
const BASE_IDS := ["base_1", "base_2"]
const BASE_LABELS := ["石畳の宿", "風見の砦"]


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_folder = ProjectSettings.globalize_path("user://scenario-asset-repair-check-%d" % Time.get_ticks_usec())
	var source := _fixture()
	var fixture_map := source.path_join(MISSING)
	if not _check(FileAccess.file_exists(source.path_join(SCENARIO_FILE)) and FileAccess.file_exists(fixture_map),
			"点検作品と元の戦場がある。--fixture=<PR #225 の作品フォルダー> で指定できる"):
		_finish()
		return
	for part in ["broken", "replacement", "work", "out"]:
		DirAccess.make_dir_recursive_absolute(_folder.path_join(part))
	var broken := _folder.path_join("broken").path_join(SCENARIO_FILE)
	var replacement := _folder.path_join("replacement/峠の代わりの戦場.json")
	var expected_map := FileAccess.get_sha256(fixture_map)
	if _check(DirAccess.copy_absolute(source.path_join(SCENARIO_FILE), broken) == OK
			and DirAccess.copy_absolute(fixture_map, replacement) == OK
			and not FileAccess.file_exists(_folder.path_join("broken").path_join(MISSING)),
			"PR #225 のシナリオだけをコピーし、欠落戦場の再現作品を用意する"):
		var original := FileAccess.get_sha256(broken)
		var moved := await _repair_map(broken, replacement, expected_map)
		_check(FileAccess.get_sha256(broken) == original
			and not FileAccess.file_exists(_folder.path_join("broken").path_join(MISSING)),
			"修復でも取り消しでも、元の欠落作品を上書きしない")
		if not moved.is_empty():
			await _start_repaired_battle(moved)
	_finish()


# 提出物と別のフォルダーにある同じ点検作品も指定できる。
func _fixture() -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--fixture="):
			return arg.trim_prefix("--fixture=").simplify_path()
	return ProjectSettings.globalize_path(FIXTURE).simplify_path()


# 失敗時もシーンと試験用フォルダーだけを後片付けする。
func _finish() -> void:
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	_remove_tree(_folder)
	print("欠落戦場の画面修復と通常戦闘　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 通常のタイトル、開くボタンとファイル窓の通知を経由する。
func _show_strategy_editor(game: Node) -> Control:
	if not _check(_press(game.dialog, "戦略地図を作る"), "タイトルから戦略地図の制作を開く"):
		return null
	return game.get_child(game.get_child_count() - 1) as Control


# 作者と同じファイル選択の入口から開く。
func _open_project(editor: Control, path: String) -> bool:
	if not _check(_press(editor, "開く…"), "作品を開く操作がある"):
		return false
	await process_frame
	for confirm: ConfirmationDialog in editor.find_children("*", "ConfirmationDialog", true, false):
		if confirm.visible:
			confirm.get_ok_button().pressed.emit()
			await process_frame
			break
	var chooser := _last_file(editor)
	if not _check(chooser != null, "作品を開くファイル窓が表示される"):
		return false
	chooser.file_selected.emit(path)
	await process_frame
	return true


# アイテムの見出しでは、欠けた作品、保存されていたパス、二つの拠点を区別する。
func _repair_list(editor: Control) -> ItemList:
	var repair := _window(editor, "欠落素材を修復")
	if repair == null:
		_press(editor, "作品の検査…")
		await process_frame
		repair = _window(editor, "欠落素材を修復")
	if repair == null:
		return null
	return repair.find_child("StrategyProjectIssues", true, false) as ItemList


# 最初に両方の行を照合し、取り消しても前の編集を失わないことを確かめる。
func _check_cancel(editor: Control, broken: String) -> bool:
	if not _check(_press(editor, "新規") and _edit_line(editor._inspector, "シナリオ名", PRIOR_TITLE),
			"修復前の作品に未保存の編集を残す"):
		return false
	var before: Dictionary = editor.doc.data.duplicate(true)
	if not await _open_project(editor, broken):
		return false
	var list := await _repair_list(editor)
	if not _check(list != null and editor.doc.data.name == SCENARIO_TITLE, "開けない作品の修復一覧を表示する"):
		return false
	var labels := ""
	for row in list.item_count:
		labels += list.get_item_text(row) + "\n"
	var dialog := _window(editor, "欠落素材を修復") as AcceptDialog
	await _capture("missing-map-repair.png")
	var title := dialog.title + labels
	for node: Label in dialog.find_children("*", "Label", true, false):
		title += node.text
	_check(title.contains(SCENARIO_TITLE) and labels.contains(MISSING)
		and labels.contains(BASE_LABELS[0]) and labels.contains(BASE_LABELS[1]),
		"一覧に作品名、欠落パス、石畳の宿と風見の砦が表示される")
	_close_window(dialog)
	await process_frame
	var played := _press(editor, "試遊")
	await process_frame
	if not _check(not played or (is_instance_valid(editor) and editor.is_visible_in_tree()
			and _bridge.core == null), "欠落中は試遊に切り替わらない"):
		return false
	if not _check(_press(editor, CANCEL_REPAIR), "作者が修復を取り消せる"):
		return false
	await process_frame
	var confirm: ConfirmationDialog
	for window: ConfirmationDialog in editor.find_children("*", "ConfirmationDialog", true, false):
		if window.visible:
			confirm = window
			break
	if confirm != null:
		confirm.get_ok_button().pressed.emit()
		await process_frame
	return _check(editor.doc.data == before and editor._dirty, "取り消すと開く前の未保存の作品へ戻る")


# 欠落一覧から既存の拠点設定に移り、二つの戦場を一件ずつ直す。
func _repair_map(broken: String, replacement: String, expected_map: String) -> String:
	var game := await _title()
	var editor := _show_strategy_editor(game)
	if editor == null or not await _check_cancel(editor, broken) or not await _open_project(editor, broken):
		return ""
	for step in BASE_IDS.size():
		var list := await _repair_list(editor)
		if not _check(list != null, "%sの欠落を一覧から探せる" % BASE_LABELS[step]):
			return ""
		var entry := -1
		for row in list.item_count:
			var issue: Variant = list.get_item_metadata(row)
			if issue is Dictionary and issue.get("id") == BASE_IDS[step] and list.get_item_text(row).contains(MISSING):
				entry = row
				break
		if not _check(entry >= 0, "%sの欠落した戦場の行がある" % BASE_LABELS[step]):
			return ""
		list.select(entry)
		list.item_selected.emit(entry)
		var dialog := _window(editor, "欠落素材を修復")
		if not _check(_press(dialog, "問題の場所へ"), "%sの問題の場所へ移動する" % BASE_LABELS[step]):
			return ""
		await process_frame
		if not _check(editor.selected == BASE_IDS[step] and _press(editor, MAP_CHOOSER),
				"%sの戦場設定から地図を選ぶ" % BASE_LABELS[step]):
			return ""
		await process_frame
		var chooser := _last_file(editor)
		if not _check(chooser != null, "ゲーム用の戦場を選び直す窓を表示する"):
			return ""
		chooser.file_selected.emit(replacement)
		await process_frame
		var chosen: String = editor.doc.get_base(BASE_IDS[step]).maps.default
		if not _check(FileAccess.get_sha256(chosen) == expected_map,
				"%sに指定した戦場が入る" % BASE_LABELS[step]):
			return ""
		if step == 0:
			_check(not FileAccess.file_exists(editor.doc.get_base(BASE_IDS[1]).maps.default),
				"石畳の宿だけ直しても、風見の砦は別に修復が必要")
	return await _save_and_move(editor, replacement, expected_map)


# 元ファイルを使えない場所にしてからも、別フォルダーに移した同梱戦場を読める。
func _save_and_move(editor: Control, replacement: String, expected_map: String) -> String:
	var work := _folder.path_join("work/repaired.json")
	if not _check(_press(editor, "名前を付けて保存…"), "修復版を別ファイルへ保存できる"):
		return ""
	await process_frame
	var chooser := _last_file(editor)
	if chooser == null:
		_check(false, "修復版の保存先を選ぶ窓が表示される")
		return ""
	chooser.file_selected.emit(work)
	await process_frame
	var saved: Variant = Loader.load_json(work)
	if not _check(saved is Dictionary and saved.get("name") == SCENARIO_TITLE
			and saved.get("bases", []).size() == 2 and _press(editor, "作品を書き出す…"),
			"修復版の保存後に持ち運び用の作品を書き出せる"):
		return ""
	await process_frame
	chooser = _last_file(editor)
	if chooser == null:
		_check(false, "持ち運び用の出力先を選ぶ窓が表示される")
		return ""
	var output := _folder.path_join("out")
	chooser.dir_selected.emit(output)
	await process_frame
	var folders := DirAccess.get_directories_at(output)
	var moved := _folder.path_join("受け取った作品")
	if not _check(folders.size() == 1 and DirAccess.rename_absolute(output.path_join(folders[0]), moved) == OK
			and DirAccess.rename_absolute(replacement, _folder.path_join("work/退避した戦場.json")) == OK
			and not FileAccess.file_exists(replacement), "書き出したフォルダーは移動し、差し替え元は外す"):
		return ""
	var path := moved.path_join(SCENARIO_FILE)
	var bundle: Variant = Loader.load_json(path)
	if not _check(bundle is Dictionary and bundle.get("portable_assets") == 1 and bundle.bases.size() == 2,
			"別フォルダーの作品に二つの拠点が保存される"):
		return ""
	for base: Dictionary in bundle.bases:
		var relative: String = base.maps.default
		if not _check(relative.begins_with("./assets/")
				and FileAccess.get_sha256(moved.path_join(relative.trim_prefix("./"))) == expected_map,
				"%sの地図は移動先に同梱されている" % base.name):
			return ""
	return path


# 受け取った作品をタイトルから開き直し、隊長の通常出撃で本物の戦闘シーンへ移る。
func _start_repaired_battle(path: String) -> void:
	var game := await _title()
	var editor := _show_strategy_editor(game)
	if editor == null or not await _open_project(editor, path):
		return
	if not _check(editor.doc.data.name == SCENARIO_TITLE and _press(editor, "試遊"),
			"移動先の作品を読み直して試遊する"):
		return
	if not _check(_press(game.dialog, "西の道守隊　（", true) and game._story_view != null,
			"西の道守隊を選ぶと元の開始イベントが開く"):
		return
	if not _check(_press(game._story_view._footer, "次へ") and _press(game._story_view._footer, "戦略地図へ"),
			"作者がつないだ通常の出撃へ進む"):
		return
	var deadline := Time.get_ticks_msec() + 6000
	while not game.core.is_player_turn() and game.dialog == null and Time.get_ticks_msec() < deadline:
		await process_frame
	if not _check(game.core.is_player_turn() and game.dialog == null, "戦略地図で自分の番になる"):
		return
	_click(game.overlay, game.base_pos(BASE_IDS[0]))
	await process_frame
	if not _check(_click_item(game.person_list, "person_1") and _press(game, "出撃"), "西の案内役で出撃する"):
		return
	_click(game.overlay, game.base_pos(BASE_IDS[1]))
	await process_frame
	if not _check(_press(game.dialog, "戦う（戦闘画面へ）"), "風見の砦を選び、通常戦闘を始める"):
		return
	await scene_changed
	var battle := current_scene
	var sim = battle.sim
	_check(sim.map.width == 32 and sim.map.height == 24 and sim.alive_count(0) == 9 and sim.alive_count(1) == 9,
		"修復して同梱した戦場で、両軍を配置した通常戦闘が開く")
	await _capture("repaired-map-battle.png")


# 必要な試験実行だけで、表示を確認できる画像を出力する。
func _capture(filename: String) -> void:
	for arg: String in OS.get_cmdline_user_args():
		if not arg.begins_with("--evidence="):
			continue
		await create_timer(0.25).timeout
		await RenderingServer.frame_post_draw
		var image := root.get_texture().get_image()
		if not image.is_empty():
			image.save_png(arg.trim_prefix("--evidence=").path_join(filename))
		return
