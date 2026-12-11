# 戦場内の背景を元データを変えずに直し、直した地図を作品と一緒に持ち運ぶ。
extends SceneTree

const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Loader := preload("res://scripts/data_loader.gd")
const Cuts := preload("res://scripts/battle_cutscene.gd")
const Menu := preload("res://tests/strategy_menu_test_input.gd")

var _ok := 0
var _ng := 0
var _folder := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_folder = ProjectSettings.globalize_path("user://map-repair-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(_folder)
	var path := _folder.path_join("./field.json")
	var valid := _folder.path_join("good.png")
	var replacement := _folder.path_join("chosen.png")
	var image := Image.create_empty(8, 8, false, Image.FORMAT_RGBA8)
	image.fill(Color.BLUE)
	image.save_png(valid)
	image.fill(Color.GREEN)
	image.save_png(replacement)
	var voice := AudioStreamWAV.new()
	voice.mix_rate = 8000
	voice.data = PackedByteArray([0, 0, 0, 0, 0, 0, 0, 0])
	var audio := _folder.path_join("voice.wav")
	_check(voice.save_to_wav(audio) == OK, "同じ戦場に残る台詞の音を用意する")
	var map: Dictionary = Loader.load_json("res://data/maps/town_workshop_bridge.json")
	map.gimmick_scripts = {"canal_warning": {"tracks": [{"type": "cutscene", "shot": {"duration": 1.0,
		"tracks": [_track("signal_board", "./missing.png"), _track("other_image", "./good.png"),
			{"id": "dialogue_box", "kind": "message_window", "start": 0.0, "end": 1.0, "properties": {"image": "./good.png"}},
			{"id": "spoken_line", "kind": "text", "start": 0.0, "end": 1.0, "voice": "./voice.wav"}]}}]}}
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(JSON.stringify(map))
	file.close()
	var before := FileAccess.get_sha256(path)
	var editor := Editor.new()
	editor.initial_data = Loader.load_json("res://data/strategy/city_workshop.json")
	root.add_child(editor)
	await process_frame
	var east: Dictionary = editor.doc.data.bases[0]
	var west: Dictionary = editor.doc.data.bases[1]
	east.name = "同名の門"
	west.name = east.name
	east.maps.default = path
	west.maps.default = path
	_check(Menu.press_item(editor, "作品の検査…"), "通常の作品検査を開く")
	var list := editor.find_child("StrategyProjectIssues", true, false) as ItemList
	var rows := _map_rows(list)
	if _check(rows.size() == 2 and list.get_item_metadata(rows[0]).id != list.get_item_metadata(rows[1]).id,
			"同じ戦場の欠落が両方の同名拠点に出る"):
		var old_issue: Dictionary = list.get_item_metadata(rows[0])
		_check(list.get_item_text(rows[0]) != list.get_item_text(rows[1]), "一覧の文字で同名拠点を見分けられる")
		var old_maps: Dictionary = east.maps
		east.maps = old_maps.duplicate(true)
		_check(not editor.doc.repair_embedded_map_asset(old_issue, replacement, false),
			"同じIDと戦場の新しい指定欄へ古い指摘から書き込まない")
		east.maps = old_maps
		var map_text := FileAccess.get_file_as_string(path)
		_write(path, map_text + "\n")
		_check(not editor.doc.repair_embedded_map_asset(old_issue, replacement, true)
			and east.maps.default == path and west.maps.default == path,
			"検査後に地図が書き換わったら古い行から更新しない")
		_write(path, map_text)
		await _replace(editor, list, rows[0], replacement, false)
		var single: String = east.maps.default
		_check(single != path and west.maps.default == path, "単独修復では選択拠点だけを差し替える")
		_check(FileAccess.get_sha256(path) == before, "元の地図を上書きしない")
		# 同じ元ファイルを使う配置に戻して、一括修復の選択と対照する。
		east.maps.default = path
		Menu.press_item(editor, "作品の検査…")
		rows = _map_rows(list)
		if rows.size() == 2:
			await _replace(editor, list, rows[1], replacement, true)
		_check(east.maps.default == west.maps.default and west.maps.default != path,
			"まとめて直すと同じ戦場を使う拠点が同じ修復コピーを参照する")
		_check(_map_rows(list).is_empty(), "再検査で戦場の素材切れが消える")
		_verify_package(editor.doc, valid, replacement, audio)
	editor.free()
	print("戦場の埋め込み素材の修復　成功 %d、失敗 %d" % [_ok, _ng])
	quit(int(_ng != 0))


func _track(id: String, path: String) -> Dictionary:
	return {"id": id, "kind": "background", "source": path, "start": 0.0, "end": 1.0}


func _map_rows(list: ItemList) -> Array[int]:
	var found: Array[int] = []
	for i in list.item_count:
		var issue: Dictionary = list.get_item_metadata(i)
		if issue.route == "repair_embedded" and "signal_board" in String(issue.message):
			found.append(i)
	return found


# 普段の検査を選び、既存の素材選択窓に試験PNGを渡す。
func _replace(editor: Control, list: ItemList, index: int, replacement: String, all: bool) -> void:
	var issue: Dictionary = list.get_item_metadata(index)
	list.select(index)
	for button: Button in list.get_window().find_children("*", "Button", true, false):
		if button.text == "問題の場所へ":
			button.pressed.emit()
			break
	await process_frame
	await process_frame
	_check(editor.selected == issue.id, "同名でも選んだ拠点へ案内する")
	var button := editor.find_child("RepairAssetReplace", true, false) as Button
	if not _check(button != null, "既存の素材選択から修復する"):
		return
	var window := button.get_window()
	var shared := window.find_child("RepairAssetAll", true, false) as CheckButton
	shared.button_pressed = all
	button.pressed.emit()
	for chooser: FileDialog in window.find_children("*", "FileDialog", true, false):
		chooser.file_selected.emit(replacement)
		break
	await process_frame
	await process_frame
	if is_instance_valid(window):
		var problem := window.find_child("RepairAssetError", true, false) as Label
		if problem != null and not problem.text.is_empty():
			print("修復のエラー：" + problem.text)


func _verify_package(doc, valid: String, replacement: String, audio: String) -> void:
	var path := _folder.path_join("fixed.json")
	var normal := Document.new()
	_check(doc.save(path) == OK and normal.open(path) == OK, "修復した通常作品を厳格に読み直す")
	var out := _folder.path_join("package")
	if not _check(normal.export_portable(out) == OK, "修復版を素材付きで書き出す"):
		print(normal.problem)
		return
	var moved := _folder.path_join("moved")
	DirAccess.rename_absolute(out, moved)
	DirAccess.rename_absolute(valid, valid + ".offline")
	DirAccess.rename_absolute(replacement, replacement + ".offline")
	DirAccess.rename_absolute(audio, audio + ".offline")
	var portable := Document.new()
	if not _check(portable.open(moved.path_join("シナリオ.json")) == OK, "元の画像を読めなくしても移設後の作品を開く"):
		print(portable.problem)
		return
	var map_path: String = portable.data.bases[0].maps.default
	var map: Dictionary = Loader.load_json(map_path)
	var resolved := Cuts.resolve_map(map, map_path)
	var tracks: Array = map.gimmick_scripts.canal_warning.tracks[0].shot.tracks
	_check(resolved.problem.is_empty() and FileAccess.get_sha256(tracks[0].source) == FileAccess.get_sha256(replacement + ".offline")
		and FileAccess.get_sha256(tracks[1].source) == FileAccess.get_sha256(valid + ".offline"),
		"修復した画像と以前からある画像の両方を移設先から読み出す")
	_check(FileAccess.get_sha256(tracks[2].properties.image) == FileAccess.get_sha256(valid + ".offline")
		and FileAccess.get_sha256(tracks[3].voice) == FileAccess.get_sha256(audio + ".offline"),
		"同じ戦場のメッセージ窓の画像と台詞の音も移設する")


func _write(path: String, content: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(content)
	file.close()


func _check(ok: bool, label: String) -> bool:
	if ok:
		_ok += 1
	else:
		_ng += 1
		print("NG " + label)
	return ok
