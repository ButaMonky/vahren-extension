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
const RepairDocument := preload("res://scripts/strategy/scenario_authoring.gd")
const RepairEventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const RepairRig := preload("res://scripts/motion_rig.gd")


func _run() -> void:
	root.size = Vector2i(1920, 1080)
	node_added.connect(_use_inner_file_dialog)
	_bridge = root.get_node("Bridge")
	_folder = ProjectSettings.globalize_path("user://scenario-asset-repair-check-%d" % Time.get_ticks_usec())
	if "--image-formats" in OS.get_cmdline_user_args():
		await _run_image_repair()
		_finish("作品の検査からJPEG背景とWebP立ち絵を修復")
		return
	if "--media" in OS.get_cmdline_user_args():
		await _run_media_repair()
		_finish("欠落した演出素材の画面修復と下見")
		return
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
func _finish(label := "欠落戦場の画面修復と通常戦闘") -> void:
	_bridge.core = null
	_bridge.battle_request.clear()
	_bridge.battle_result.clear()
	_remove_tree(_folder)
	print("%s　成功 %d、失敗 %d" % [label, _passed, _failed])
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
	if not _check(_start_strategy_test_work(editor) and _menu_item(editor, "ファイル", "作品の設定…"),
			"修復前の作品の設定を開く"):
		return false
	var settings := _last_dialog(editor)
	var title_field := settings.find_child("StrategyProjectName", true, false) as LineEdit
	_set_text(title_field, PRIOR_TITLE)
	settings.get_ok_button().pressed.emit()
	await process_frame
	if not _check(editor.doc.data.name == PRIOR_TITLE and editor._dirty, "修復前の作品に未保存の編集を残す"):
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

# 演出用の試験では、持ち運び版の素材を欠けた状態から実際の編集窓で直す。
func _run_image_repair() -> void:
	var replacement := _folder.path_join("replacement")
	for dir in [replacement, _folder.path_join("work"), _folder.path_join("out")]:
		DirAccess.make_dir_recursive_absolute(dir)
	var original := _folder.path_join(SCENARIO_FILE)
	var jpeg := replacement.path_join("背景.jpg")
	var webp := replacement.path_join("立ち絵.webp")
	var png := replacement.path_join("マスク.png")
	var bitmap := Image.create_empty(8, 8, false, Image.FORMAT_RGB8)
	bitmap.fill(Color.RED)
	var jpeg_result := bitmap.save_jpg(jpeg)
	bitmap.fill(Color.BLUE)
	if not _check(jpeg_result == OK and bitmap.save_webp(webp) == OK and _media_png(png, Color.WHITE)
			and _image_repair_project(original), "マスク・コマと共有する欠落画像および実形式の代替画像を用意する"):
		return
	var before := FileAccess.get_sha256(original)
	var hashes := [FileAccess.get_sha256(jpeg), FileAccess.get_sha256(webp), FileAccess.get_sha256(png)]
	var game := await _title()
	var editor := _show_strategy_editor(game)
	if editor == null or not await _open_project(editor, original):
		return
	for attempt: Dictionary in [
		{"track": 0, "field": "source", "path": jpeg, "filter": "jpg", "all": true, "accept": false},
		{"track": 0, "field": "source", "path": jpeg, "filter": "jpg", "all": false, "accept": true},
		{"track": 1, "field": "source", "path": webp, "filter": "webp", "all": true, "accept": false},
		{"track": 1, "field": "source", "path": webp, "filter": "webp", "all": false, "accept": true},
		{"track": 1, "field": "mask", "path": webp, "filter": "png", "all": false, "accept": false},
		{"track": 1, "field": "mask", "path": png, "filter": "png", "all": false, "accept": true},
		{"track": 2, "field": "frame/0", "path": png, "filter": "png", "all": false, "accept": true},
	]:
		if not await _repair_image_from_inspector(editor, attempt):
			return
	if not _check(editor.doc.asset_issues().is_empty() and FileAccess.get_sha256(original) == before,
			"四箇所を直して作品の検査から欠落が消え、元の作品は変わらない"):
		return
	var moved := await _save_and_move_media(editor, replacement)
	if moved.is_empty():
		return
	var reopened := RepairDocument.new()
	if not _check(reopened.open(moved) == OK, "代替画像を外した移設先で修復済み作品を開ける"):
		return
	var tracks: Array = reopened.data.events[0].nodes[0].shot.tracks
	var paths: Array[String] = [tracks[0].source, tracks[1].source, tracks[1].mask.source, tracks[2].frame_clip.images[0].source]
	var extensions := ["jpg", "webp", "png", "png"]
	hashes.append(hashes[2])
	for i in paths.size():
		var asset := ProjectSettings.globalize_path(paths[i]).simplify_path()
		_check(asset.begins_with(moved.get_base_dir().path_join("assets") + "/")
			and asset.get_extension() == extensions[i] and FileAccess.get_sha256(asset) == hashes[i],
			"移設した同梱画像 %s が拡張子とバイト列を保つ" % extensions[i])


# 背景とマスクで一つ、立ち絵とコマでもう一つの欠落画像を参照する。
func _image_repair_project(path: String) -> bool:
	var data: Dictionary = Loader.load_json("res://data/strategy/city_workshop.json")
	data.name = "演出画像の修復見本"
	var background := _media_track("opening_bg", "background", "")
	background.source = _folder.path_join("背景とマスク.png")
	var portrait := _media_track("figure", "portrait", "")
	portrait.source = _folder.path_join("立ち絵とコマ.png")
	portrait.mask = {"kind": "png_alpha", "source": background.source}
	var frames := {"id": "animation", "kind": "frame_clip", "start": 0.0, "end": 1.0,
		"frame_clip": {"world": "", "id": "frame-one", "name": "試験のコマ", "frames": 1, "fps": 1,
			"images": [{"source": portrait.source}]}}
	data.intro_events = {"blue": "media"}
	data.events = [{"id": "media", "name": "素材の試験", "start": "first", "nodes": [
		{"id": "first", "title": "最初の場面", "kind": "shot", "next": "end",
			"shot": {"duration": 1.0, "tracks": [background, portrait, frames]}},
		{"id": "end", "title": "終わり", "kind": "end", "text": "再生を終えた。"},
	]}]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(data))
	file.flush()
	return file.get_error() == OK


func _repair_image_from_inspector(editor: Control, attempt: Dictionary) -> bool:
	if not _check(_press(editor, "作品の検査…"), "通常の作品検査を開く"):
		return false
	await process_frame
	var inspector: Control = editor._project_issues
	if not _check(inspector.is_visible_in_tree(), "通常の作品検査の下欄を確認する"):
		return false
	var list := inspector.find_child("StrategyProjectIssues", true, false) as ItemList
	if not _check(list != null, "作品の検査で使用箇所の一覧を確認する"):
		return false
	var row := -1
	for i in list.item_count:
		var issue: Dictionary = list.get_item_metadata(i)
		if issue.get("node") == "first" and issue.get("track") == attempt.track and issue.get("field") == attempt.field:
			row = i
			break
	if not _check(row >= 0, "検査に修復対象の帯 %d の %s が載る" % [attempt.track, attempt.field]):
		return false
	list.select(row)
	list.item_selected.emit(row)
	if not _check(_press(inspector, "問題の場所へ"), "通常の検査結果から演出の修復を開く"):
		return false
	await process_frame
	var event_editor := _media_event_editor(editor)
	var dialog := _window(editor, "演出素材の修復")
	if not _check(event_editor != null and event_editor._shot.selected == attempt.track and dialog != null,
			"対象の帯と演出素材の修復画面に移動する"):
		return false
	var all := dialog.find_child("RepairAssetAll", true, false) as CheckButton
	if not _check(all != null and not all.button_pressed, "一括差し替えの初期値はオフ"):
		return false
	all.button_pressed = attempt.all
	var original: Array = editor.doc.data.events[0].nodes[0].shot.tracks.duplicate(true)
	if not _check(_press(dialog, "素材を選び直す…"), "既存の素材選択を開く"):
		return false
	await process_frame
	var chooser := _last_file(dialog)
	var pattern := "*." + String(attempt.filter)
	if not _check(chooser != null and pattern in ",".join(chooser.filters)
			and (attempt.filter != "png" or not "*.webp" in ",".join(chooser.filters)),
			"素材選択で %s を案内し、マスクとコマはPNGに限る" % pattern):
		return false
	chooser.file_selected.emit(attempt.path)
	await process_frame
	await process_frame
	var tracks: Array = editor.doc.data.events[0].nodes[0].shot.tracks
	if attempt.accept:
		if attempt.field == "mask":
			original[attempt.track].mask.source = attempt.path
		elif attempt.field == "frame/0":
			original[attempt.track].frame_clip.images[0].source = attempt.path
		else:
			original[attempt.track].source = attempt.path
		if not _check(_window(editor, "演出素材の修復") == null and tracks == original,
				"個別修復では対象の使用箇所だけを更新する"):
			return false
	else:
		var error := dialog.find_child("RepairAssetError", true, false) as Label
		if not _check(dialog.visible and error != null and not error.text.is_empty() and tracks == original,
				"PNG専用のマスクやコマに非PNGが及ぶ差し替えは、どの参照も変えずに拒否する"):
			return false
		dialog.get_ok_button().pressed.emit()
		await process_frame
	return _check(_press(event_editor, "地図に戻る"), "既存のイベント画面から戦略地図に戻る")


func _run_media_repair() -> void:
	var source := _folder.path_join("broken")
	var replacement := _folder.path_join("replacement")
	for dir in [source, replacement, _folder.path_join("work"), _folder.path_join("out")]:
		DirAccess.make_dir_recursive_absolute(dir)
	var original := source.path_join(SCENARIO_FILE)
	var red := replacement.path_join("背景.png")
	var figure := replacement.path_join("立ち絵.png")
	var mask := replacement.path_join("マスク.png")
	var voice := replacement.path_join("声.wav")
	var rig := replacement.path_join("動き.json")
	if not _check(_media_project(original) and _media_png(red, Color.RED) and _media_png(figure, Color.BLUE)
			and _media_png(mask, Color.WHITE) and _media_sound(voice)
			and RepairRig.save_file(rig, {"format": "vahren-motion", "version": 1, "name": "試験用の動き",
				"bones": [{"id": "root"}], "parts": [{"id": "picture", "bone": "root", "image": figure.get_file()}],
				"clips": {}}) == OK, "二つの場面と五種類の欠落に、別フォルダーの代替素材を用意する"):
		return
	var before := FileAccess.get_sha256(original)
	var game := await _title()
	var editor := _show_strategy_editor(game)
	if editor == null or not await _open_project(editor, original):
		return
	for repair: Dictionary in [
		{"node": "second", "track": 0, "field": "source", "leaf": "missing-bg.png", "path": red, "label": "入れ子の背景", "all": true},
		{"node": "first", "track": 1, "field": "source", "leaf": "missing-figure.png", "path": figure, "label": "立ち絵"},
		{"node": "first", "track": 1, "field": "mask", "leaf": "missing-mask.png", "path": mask, "label": "マスク"},
		{"node": "first", "track": 2, "field": "source", "leaf": "missing-voice.wav", "path": voice, "label": "音声"},
		{"node": "first", "track": 3, "field": "source", "leaf": "missing-rig.json", "path": rig, "label": "動き"},
	]:
		if not await _pick_media_replacement(editor, repair):
			return
	_check(editor.doc.asset_issues().is_empty() and FileAccess.get_sha256(original) == before,
		"全素材を修復しても元の作品を変えない")
	var moved := await _save_and_move_media(editor, replacement)
	if not moved.is_empty():
		await _preview_moved_media(moved)


# 同じ背景を最初の場面と次の場面の入れ子に割り当てた、短い試験作品。
func _media_project(path: String) -> bool:
	var document := RepairDocument.new()
	document.begin_new()
	document.data.name = "演出素材の修復見本"
	document.data["portable_assets"] = 1
	var portrait := _media_track("figure", "portrait", "missing-figure.png")
	portrait["mask"] = {"kind": "png_alpha", "source": "./assets/missing-mask.png"}
	var first := [_media_track("opening_bg", "background", "missing-bg.png"), portrait,
		_media_track("voice", "audio", "missing-voice.wav"), _media_track("rig", "portrait", "missing-rig.json")]
	var nested := {"id": "nested", "kind": "composition", "start": 0.0, "end": 1.0,
		"shot": {"duration": 1.0, "tracks": [_media_track("inset_bg", "background", "missing-bg.png")]}}
	document.data.events = [{"id": "media", "name": "素材の試験", "start": "first", "nodes": [
		{"id": "first", "title": "最初の場面", "kind": "shot", "next": "second", "shot": {"duration": 1.0, "tracks": first}},
		{"id": "second", "title": "入れ子の場面", "kind": "shot", "next": "end",
			"shot": {"duration": 1.0, "tracks": [nested]}},
		{"id": "end", "title": "終わり", "kind": "end", "text": "再生を終えた。"},
	]}]
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(document.data))
	file.flush()
	return file.get_error() == OK


# 試験で欠落させる同梱ファイルを帯へ割り当てる。
func _media_track(id: String, kind: String, leaf: String) -> Dictionary:
	return {"id": id, "kind": kind, "source": "./assets/" + leaf, "start": 0.0, "end": 1.0}


# 画素色から下見で本当に使われた素材を判別する。
func _media_png(path: String, ink: Color) -> bool:
	var bitmap := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	bitmap.fill(ink)
	return bitmap.save_png(path) == OK


# 外部の音声を使わず、正しい形式の短い試験音を用意する。
func _media_sound(path: String) -> bool:
	var stream := AudioStreamWAV.new()
	stream.mix_rate = 8000
	stream.format = AudioStreamWAV.FORMAT_8_BITS
	var samples := PackedByteArray()
	samples.resize(800)
	for i in samples.size():
		samples[i] = int(sin(TAU * 220 * i / 8000.0) * 24.0) & 255
	stream.data = samples
	return stream.save_to_wav(path) == OK


# 欠落一覧から目的の場面と帯へ進み、画面の素材選択を通す。
func _pick_media_replacement(editor: Control, repair: Dictionary) -> bool:
	var list := await _repair_list(editor)
	if not _check(list != null, "%sを欠落一覧から探せる" % repair.label):
		return false
	var row := -1
	for i in list.item_count:
		var issue: Variant = list.get_item_metadata(i)
		if issue is Dictionary and issue.get("node") == repair.node and issue.get("track") == repair.track \
				and issue.get("field") == repair.field and String(issue.get("original_path", "")).get_file() == repair.leaf:
			row = i
			break
	if not _check(row >= 0, "%sの欠落に、使う場面と帯の行がある" % repair.label):
		return false
	list.select(row)
	list.item_selected.emit(row)
	if not _check(_press(_window(editor, "欠落素材を修復"), "問題の場所へ"), "選んだ帯の問題の場所へ進む"):
		return false
	await process_frame
	var event_editor := _media_event_editor(editor)
	var dialog := _window(editor, "演出素材の修復")
	if not _check(event_editor != null and event_editor._event().id == "media"
			and event_editor._node().id == repair.node and event_editor._shot.selected == repair.track
			and dialog != null, "%sを使う場面と編集できる帯に移動する" % repair.label):
		return false
	var all := dialog.find_child("RepairAssetAll", true, false) as CheckButton
	if not _check(all != null and not all.button_pressed, "同じ参照の一括置き換えは選んだときだけ使う"):
		return false
	all.button_pressed = bool(repair.get("all", false))
	if all.button_pressed:
		await _capture("media-repair-nested.png")
	if not _check(_press(dialog, "素材を選び直す…"), "%sの代替を選ぶ窓を開く" % repair.label):
		return false
	await process_frame
	var chooser := _last_file(dialog)
	if not _check(chooser != null, "ファイル選択窓が表示される"):
		return false
	chooser.file_selected.emit(repair.path)
	await process_frame
	if not _check(_window(editor, "演出素材の修復") == null and event_editor._shot.selected == repair.track,
			"修復後も該当の帯を選んだ編集画面が残る"):
		return false
	if bool(repair.get("all", false)):
		var data: Dictionary = editor.doc.data.events[0]
		var first: String = data.nodes[0].shot.tracks[0].source
		var nested: String = data.nodes[1].shot.tracks[0].shot.tracks[0].source
		_check(first == nested and FileAccess.file_exists(first), "二つの場面で共有する同じ参照を一度に修復する")
		await _check_red_preview(event_editor)
	return _check(_press(event_editor, "地図に戻る"), "既存のイベント画面から戦略地図に戻る")


# 戦略地図が開いた既存のイベント編集画面を調べる。
func _media_event_editor(editor: Control) -> Control:
	for child: Node in editor.get_children():
		if child is RepairEventEditor and child.is_visible_in_tree() and not child.is_queued_for_deletion():
			return child
	return null


# 下見で入れ子内の修復済み背景が実際に描画される。
func _check_red_preview(event_editor: Control) -> void:
	await RenderingServer.frame_post_draw
	var canvas: Control = event_editor._shot._canvas
	var frame := root.get_texture().get_image()
	var sample := Vector2i(canvas.get_global_rect().get_center())
	if not _check(not frame.is_empty() and Rect2i(Vector2i.ZERO, frame.get_size()).has_point(sample), "下見の画素を取得する"):
		return
	var ink := frame.get_pixelv(sample)
	_check(ink.r > 0.8 and ink.g < 0.2 and ink.b < 0.2, "下見に入れ子の修復済み背景が描画される")


# 保存と持ち運びの書き出しの後に差し替え元を外し、別フォルダーへ移す。
func _save_and_move_media(editor: Control, replacement: String) -> String:
	var work := _folder.path_join("work/修復済み.json")
	if not _check(_press(editor, "名前を付けて保存…"), "修復済みの演出を別名で保存する"):
		return ""
	await process_frame
	var chooser := _last_file(editor)
	if not _check(chooser != null, "修復済みの演出の保存先を指定できる"):
		return ""
	chooser.file_selected.emit(work)
	await process_frame
	if not _check(FileAccess.file_exists(work) and _press(editor, "作品を書き出す…"), "修復した作品を持ち運べる形で出力する"):
		return ""
	await process_frame
	chooser = _last_file(editor)
	if not _check(chooser != null, "作品を書き出すフォルダーを選べる"):
		return ""
	var output := _folder.path_join("out")
	chooser.dir_selected.emit(output)
	await process_frame
	var folders := DirAccess.get_directories_at(output)
	var moved := _folder.path_join("受け取った演出")
	if not _check(folders.size() == 1 and DirAccess.rename_absolute(output.path_join(folders[0]), moved) == OK
			and DirAccess.rename_absolute(replacement, _folder.path_join("退避した素材")) == OK
			and not DirAccess.dir_exists_absolute(replacement),
			"書き出した作品を移動し、差し替えに使った元の素材を外す (%s)" % editor._status.text):
		return ""
	return moved.path_join(SCENARIO_FILE)


# 別フォルダーの作品を通常どおり開き、編集画面で同じ背景を下見する。
func _preview_moved_media(path: String) -> void:
	var game := await _title()
	var editor := _show_strategy_editor(game)
	if editor == null or not await _open_project(editor, path):
		return
	if not _check(editor.doc.data.name == "演出素材の修復見本" and editor.doc.asset_issues().is_empty()
			and _press(editor, "イベントを作る"), "移動先で演出素材の欠落なく作品を開き直す"):
		return
	await process_frame
	var event_editor := _media_event_editor(editor)
	if not _check(event_editor != null and event_editor._nodes.item_count >= 2, "移動先で既存の演出編集画面を開く"):
		return
	var list: ItemList = event_editor._nodes
	list.select(1)
	list.item_selected.emit(1)
	await process_frame
	await _check_red_preview(event_editor)
	await _capture("media-repair-moved-preview.png")
