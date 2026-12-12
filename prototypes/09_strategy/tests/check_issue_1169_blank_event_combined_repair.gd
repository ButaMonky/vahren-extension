# 立ち絵、声、出撃先が壊れた代表作品を制作画面から直して通常登録する。
extends "res://tests/check_issue_1169_blank_event_voiced_wait.gd"

const RepairDocument := preload("res://scripts/strategy/scenario_authoring.gd")
const RepairEditor := preload("res://scripts/strategy/strategy_map_editor.gd")
const RepairEventEditor := preload("res://scripts/strategy/scenario_event_editor.gd")
const RepairMenu := preload("res://tests/strategy_menu_test_input.gd")

var _choice_id := ""
var _correct_target := ""
var _other_target := ""
var _portrait_replacement := ""
var _portrait_played := false


# 確認済みの作品を複製し、複製だけに三種類の問題を作る。
func _author_and_move(map_path: String) -> String:
	var original := await super._author_and_move(map_path)
	if original.is_empty():
		return ""
	var original_hash := FileAccess.get_sha256(original)
	var broken_home := _folder.path_join("修復用の複製")
	if not _check(_copy_package(original.get_base_dir(), broken_home), "同じ代表作品を一時フォルダーに複製する"):
		return ""
	var damaged := broken_home.path_join(original.get_file())
	var contents: Dictionary = Loader.load_json(damaged)
	var scene: Dictionary = _node_of_kind(contents.events[0], "shot")
	var choice := _node_of_kind(contents.events[0], "choice")
	var stored_voice: String = scene.shot.tracks[0].voice
	if not _check(stored_voice.begins_with("./assets/") and choice.options[0].label == "出撃する",
		"同梱音声と出撃を選ぶ行を特定する"):
		return ""
	var original_voice := original.get_base_dir().path_join(stored_voice.trim_prefix("./"))
	var damaged_voice := broken_home.path_join(stored_voice.trim_prefix("./"))
	var replacement := _folder.path_join("修復用の声.wav")
	if not _check(DirAccess.copy_absolute(original_voice, replacement) == OK, "正常な交換音声を用意する"):
		return ""
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLUE)
	var before_rename := broken_home.path_join("assets/opening-portrait.png")
	var original_png := image.save_png(before_rename)
	image.fill(Color.MAGENTA)
	_portrait_replacement = _folder.path_join("replacement-portrait.png")
	if not _check(original_png == OK and image.save_png(_portrait_replacement) == OK
		and DirAccess.rename_absolute(before_rename, before_rename + ".renamed") == OK,
		"配布版の複製に立ち絵を置き、元の参照だけを切る"):
		return ""
	scene.shot.tracks.append({"id": "repair_portrait", "kind": "portrait", "layer": 2,
		"start": 0.0, "end": scene.shot.duration, "source": "./assets/opening-portrait.png"})
	_choice_id = choice.id
	_correct_target = choice.options[0].next
	_other_target = choice.options[1].next
	choice.options[0].next = "removed_sortie_target"
	if not _check(_write_fixture(damaged, JSON.stringify(contents)) and _write_fixture(damaged_voice, "broken WAV"),
		"複製だけで同梱音声と出撃の行き先を壊す"):
		return ""
	var broken_hash := FileAccess.get_sha256(damaged)
	var broken_voice_hash := FileAccess.get_sha256(damaged_voice)
	_check(RepairDocument.new().open(damaged) != OK, "三種類の参照切れがある作品は厳格読込で止まる")
	var fixed := await _repair_from_editor(damaged, replacement)
	_check(FileAccess.get_sha256(original) == original_hash and FileAccess.get_sha256(original_voice) == _voice_sha
		and FileAccess.get_sha256(damaged) == broken_hash and FileAccess.get_sha256(damaged_voice) == broken_voice_hash,
		"元の代表作品と修復前の複製を上書きしない")
	return fixed


# 素材修復の入口から通常の検査へ戻り、選択肢の欠落を直す。
func _repair_from_editor(path: String, replacement: String) -> String:
	var editor := RepairEditor.new()
	root.add_child(editor)
	await process_frame
	var result := ""
	if await _choose_repair_file(editor, "開く…", path) and _check(editor._path == path and editor.doc.repairing_assets,
		"通常の開く操作から修復対象を含む配布版を開く"):
		var rejected := _folder.path_join("失敗時の配布先")
		_check(editor.doc.export_portable(rejected) != OK and not DirAccess.dir_exists_absolute(rejected),
			"未修復の作品は書き出せない")
		if not await _replace_portrait(editor):
			editor.free()
			await process_frame
			return ""
		if await _replace_shared_voice(editor, replacement):
			_check(editor.doc.asset_issues().is_empty(), "音声の使用箇所すべてを修復した")
			var still_broken := _folder.path_join("行き先の未修復")
			_check(editor.doc.export_portable(still_broken) != OK and not DirAccess.dir_exists_absolute(still_broken)
				and _choice_id in editor.doc.problem and "つながる場面" in editor.doc.problem,
				"素材を直した後も、出撃先の欠落を理由に配布を止める")
			if await _restore_choice(editor):
				result = await _save_and_move_repaired(editor, replacement)
	editor.free()
	await process_frame
	return result


# 欠落素材の一覧から実際の声の欄を選び、同じ素材を使う二か所を置き換える。
func _replace_shared_voice(editor: Control, replacement: String) -> bool:
	var rows: ItemList
	for list: ItemList in editor.find_children("StrategyProjectIssues", "ItemList", true, false):
		if list.is_visible_in_tree() and list.item_count == 2:
			rows = list
			break
	if not _check(rows != null and rows.get_item_metadata(0).get("field") == "voice"
		and rows.get_item_metadata(1).get("field") == "voice", "破損した声を使う二つの台詞の帯が出る"):
		return false
	var origin: Dictionary = rows.get_item_metadata(0)
	rows.select(0)
	var inspector := rows.get_window()
	if not _check(_press(inspector, "問題の場所へ"), "声の使用箇所から修復窓を開く"):
		return false
	await process_frame
	await process_frame
	var replace := editor.find_child("RepairAssetReplace", true, false) as Button
	if not _check(replace != null, "既存の素材修復窓が開く"):
		return false
	var window := replace.get_window()
	var events := _event_window(editor)
	if not _check(events != null and events._node().id == origin.node
		and events._shot._repair_track_path == origin.track_path, "作品検査が実際の演出帯を選ぶ"):
		return false
	window.find_child("RepairAssetAll", true, false).button_pressed = true
	replace.pressed.emit()
	var file := _last_file(window)
	if not _check(file != null, "声の差し替え窓を開く"):
		return false
	file.file_selected.emit(replacement)
	await process_frame
	await process_frame
	if is_instance_valid(inspector) and inspector.visible:
		inspector.hide()
	_press(events, "地図に戻る")
	await process_frame
	return _check(not is_instance_valid(window) or not window.visible, "共用音声を差し替えて修復窓が閉じる")


# 作品検査の行から該当する選択肢だけを戻す。
func _restore_choice(editor: Control) -> bool:
	if not _check(RepairMenu.press_item(editor, "作品の検査…"), "素材修復後に通常の作品検査を開く"):
		return false
	var rows := editor._project_issues.find_child("StrategyProjectIssues", true, false) as ItemList
	var row := -1
	for index: int in rows.item_count:
		var issue: Dictionary = rows.get_item_metadata(index)
		if issue.get("node") == _choice_id and issue.get("choice_index", -1) == 0:
			row = index
			break
	if not _check(row >= 0, "残った行き先の欠落を選択肢の行として指摘する"):
		return false
	rows.select(row)
	if not _check(_press(editor._project_issues, "問題の場所へ"), "指摘から選択肢編集へ移る"):
		return false
	await process_frame
	await process_frame
	var events := _event_window(editor)
	if not _check(events != null and events._node().id == _choice_id, "欠落のあった場面を選ぶ"):
		return false
	var picker := events.find_child("EventChoiceDestination1", true, false) as OptionButton
	if not _check(picker != null and picker.has_focus()
		and _pick_text(picker, "戦闘　草原への出撃"), "その行の行き先を作者の元の出撃先に戻す"):
		return false
	var options: Array = events._node().options
	var repaired := _check(options[0].next == _correct_target and options[1].next == _other_target,
		"直した行以外の行き先は同じ")
	_press(events, "地図に戻る")
	await process_frame
	if not repaired or not _check(RepairMenu.press_item(editor, "作品の検査…"), "すべて修復した後に作品検査をやり直す"):
		return false
	for index: int in rows.item_count:
		var issue: Dictionary = rows.get_item_metadata(index)
		if issue.get("field") == "voice" or (issue.get("node") == _choice_id and issue.has("choice_index")):
			return _check(false, "修復した音声と行き先の指摘が残らない")
	return _check(true, "修復した音声と行き先の指摘が残らない")


# 別名保存から再配布し、元の交換素材を外して通常登録へ渡す。
func _save_and_move_repaired(editor: Control, replacement: String) -> String:
	var saved := _folder.path_join("修復済み.json")
	if not await _choose_repair_file(editor, "名前を付けて保存…", saved):
		return ""
	var reopened := RepairDocument.new()
	if not _check(reopened.open(saved) == OK and reopened.asset_issues().is_empty(), "修復版を別名で保存して厳格に開く"):
		return ""
	var parent := _folder.path_join("書き出し先")
	if not _check(DirAccess.make_dir_recursive_absolute(parent) == OK, "空の書き出し先を作る"):
		return ""
	if not await _choose_repair_file(editor, "作品を書き出す…", parent):
		return ""
	var package := parent.path_join("作品-" + TITLE)
	var moved := _folder.path_join("再配布した移設先")
	if not _check(FileAccess.file_exists(package.path_join(SCENARIO_FILE))
		and DirAccess.rename_absolute(package, moved) == OK
		and DirAccess.rename_absolute(replacement, replacement + ".offline") == OK,
		"素材を同梱して再配布し、元の交換音声を外す"):
		return ""
	var manifest := moved.path_join(SCENARIO_FILE)
	var contents: Dictionary = Loader.load_json(manifest)
	var scene := _node_of_kind(contents.events[0], "shot")
	var relative: String = scene.shot.tracks[1].source
	var image := Image.load_from_file(moved.path_join(relative.trim_prefix("./")))
	if not _check(relative.begins_with("./assets/") and image != null and not image.is_empty()
		and image.get_pixel(4, 4).is_equal_approx(Color.MAGENTA)
		and DirAccess.rename_absolute(_portrait_replacement, _portrait_replacement + ".offline") == OK,
		"再配布先に修復した立ち絵を同梱し交換元を外す"):
		return ""
	return manifest if _check(RepairDocument.new().open(manifest) == OK, "再配布先の作品を厳格に開ける") else ""


# この試験の破損用複製と修復版は一時フォルダー内で扱う。
func _keep_packages() -> void:
	_check(_portrait_played, "通常の演出で修復した立ち絵の読み込みを確認した")


func _event_window(editor: Control) -> Control:
	for child: Node in editor.get_children():
		if child is RepairEventEditor and child.is_visible_in_tree():
			return child
	return null


func _choose_repair_file(editor: Control, command: String, path: String) -> bool:
	if not _check(RepairMenu.press_item(editor, command), "ファイルメニューの操作 " + command):
		return false
	await process_frame
	var file := _last_file(editor)
	if not _check(file != null, "操作に対応するファイル選択窓を開く"):
		return false
	if file.file_mode == FileDialog.FILE_MODE_OPEN_DIR:
		file.dir_selected.emit(path)
	else:
		file.file_selected.emit(path)
	await process_frame
	await process_frame
	return true


func _node_of_kind(event: Dictionary, kind: String) -> Dictionary:
	for node: Dictionary in event.nodes:
		if node.kind == kind:
			return node
	return {}


func _write_fixture(path: String, contents: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(contents)
	file.close()
	return true

func _replace_portrait(editor: Control) -> bool:
	var list: ItemList
	var row := -1
	for candidate: ItemList in editor.find_children("StrategyProjectIssues", "ItemList", true, false):
		if not candidate.is_visible_in_tree():
			continue
		for index in candidate.item_count:
			var issue: Dictionary = candidate.get_item_metadata(index)
			if issue.get("track", -1) == 1 and str(issue.get("original_path", "")).get_file() == "opening-portrait.png" and issue.get("field") == "source":
				list = candidate
				row = index
				break
		if row >= 0:
			break
	if not _check(list != null and editor.doc.asset_issues().size() == 3, "改名した立ち絵と共用音声の二か所を検出する"):
		return false
	list.select(row)
	var inspector := list.get_window()
	if not _check(_press(inspector, "問題の場所へ"), "作品検査の立ち絵の指摘から該当箇所へ移る"):
		return false
	await process_frame
	await process_frame
	var replace := editor.find_child("RepairAssetReplace", true, false) as Button
	var events := _event_window(editor)
	if not _check(replace != null and events != null and events._shot.selected == 1 and events._shot._repair_track_path == ["repair_portrait"],
		"修復対象の立ち絵の帯を選ぶ"):
		return false
	var window := replace.get_window()
	replace.pressed.emit()
	var file := _last_file(window)
	if not _check(file != null, "交換する立ち絵のファイル選択窓を開く"):
		return false
	file.file_selected.emit(_portrait_replacement)
	await process_frame
	await process_frame
	if is_instance_valid(inspector) and inspector.visible:
		inspector.hide()
	_press(events, "地図に戻る")
	await process_frame
	return _check(editor.doc.asset_issues().size() == 2 and RepairMenu.press_item(editor, "作品の検査…"),
		"立ち絵を修復して残りの音声を検査する")

func _reach_voiced_wait(view: Control) -> bool:
	if not await super._reach_voiced_wait(view):
		return false
	var tracks: Array = view.flow.current().shot.tracks
	if not tracks.any(func(track: Dictionary) -> bool: return track.id == "repair_portrait"):
		return true
	var frames: Array = view._canvas._pose.get("portraits", [])
	for frame: Dictionary in frames:
		if frame.id != "repair_portrait":
			continue
		if not _check(frame.source.begins_with(_folder.path_join("登録の移設先") + "/"),
			"登録先にある立ち絵を通常の演出が参照する"):
			return false
		var texture: Texture2D = view._canvas._texture(frame.source)
		var image := texture.get_image() if texture != null else null
		var resolved := _check(image != null and image.get_pixel(4, 4).is_equal_approx(Color.MAGENTA),
			"通常の演出で修復した立ち絵の画素を取得する")
		_portrait_played = _portrait_played or resolved
		return resolved
	return _check(false, "修復した立ち絵を通常の演出に渡す")