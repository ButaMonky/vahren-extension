# 読めない演出PNGを共用する二つの帯を、作品検査から個別に修復する。
extends SceneTree

const Data := preload("res://scripts/data_loader.gd")
const Document := preload("res://scripts/strategy/scenario_authoring.gd")
const Inspector := preload("res://scripts/strategy/scenario_project_inspector.gd")
const Editor := preload("res://scripts/strategy/strategy_map_editor.gd")
const Menu := preload("res://tests/strategy_menu_test_input.gd")
const Rig := preload("res://scripts/motion_rig.gd")

var folder := ""
var passed := 0
var failed := 0


# オートロードと画面が初期化された後に実行する。
func _initialize() -> void:
	_run.call_deferred()


# 作業作品から二つの帯を直し、配布先で使える画像に戻ることを確認する。
func _run() -> void:
	root.size = Vector2i(1920, 1080)
	folder = ProjectSettings.globalize_path("user://corrupt-shot-%d-%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	DirAccess.make_dir_recursive_absolute(folder)
	var bad := folder.path_join("共用する.png")
	var missing := folder.path_join("なくなった.png")
	var green := folder.path_join("背景.png")
	var red := folder.path_join("立ち絵.png")
	if _check(_png(bad, Color.WHITE) and _png(green, Color.GREEN) and _png(red, Color.RED),
		"共用のPNGと正常な交換画像を用意する"):
		await _exercise(bad, missing, green, red)
	print("演出画像の破損と修復　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))


# 入力位置と検査の行、正常な素材を同じ作品で照合する。
func _exercise(bad: String, missing: String, green: String, red: String) -> void:
	var data: Dictionary = Data.load_json("res://data/strategy/city_workshop.json")
	var tracks := _tracks(data)
	tracks[0].source = bad
	tracks[1].source = bad
	var clean: Dictionary = data.duplicate(true)
	_tracks(clean)[0].source = green
	_tracks(clean)[1].source = red
	_check(_image_rows(clean).is_empty(), "読み取れるPNGは指摘しない")
	var absent: Dictionary = clean.duplicate(true)
	_tracks(absent)[0].source = missing
	var absent_rows := _image_rows(absent)
	_check(absent_rows.size() == 1 and "見つかりません" in absent_rows[0].message, "欠落と破損を区別する")
	_check(_image_rows(data).is_empty() and _write_broken(bad), "正常だった共用のPNGを同じ場所で破損させる")
	var rows := _image_rows(data)
	_check(rows.size() == 2 and rows.all(func(row: Dictionary) -> bool: return "開けません" in row.message),
		"存在する壊れたPNGの使用箇所を、読めない画像として二つとも表示する")

	var doc := Document.new()
	doc.data = data
	var draft := folder.path_join("下書き.json")
	_check(doc.save(draft) == OK, "壊れた参照のある下書きは保存する")
	var opened := Document.new()
	_check(opened.open_for_editing(draft) == OK and _image_rows(opened.data).size() == 2,
		"下書きを開き直すと両方の破損箇所を検査できる")
	var out := folder.path_join("破損した配布")
	_check(doc.export_portable(out) != OK and not DirAccess.dir_exists_absolute(out)
		and "画像を開けません" in doc.problem, "破損した配布を作らず画像の理由を示す")
	if rows.size() != 2:
		return

	var editor := Editor.new()
	editor.initial_data = opened.data
	root.add_child(editor)
	await process_frame
	var original := FileAccess.get_sha256(bad)
	if await _repair(editor, "world", green):
		var live: Array = _tracks(editor.doc.data)
		_check(live[0].source == green and live[1].source == bad and _image_rows(editor.doc.data).size() == 1,
			"背景を直しても、同じ画像を使う立ち絵の参照は残る")
		if await _repair(editor, "captain", red):
			_check(_image_rows(editor.doc.data).is_empty() and FileAccess.get_sha256(bad) == original,
				"二つを修復すると指摘が消え、元の壊れたファイルを上書きしない")
			_verify_package(editor.doc)
	editor.queue_free()
	await process_frame


# 作品検査の該当行から既存の修復窓へ進み、交換画像を選ぶ。
func _repair(editor: Control, track_id: String, path: String) -> bool:
	if not _check(Menu.press_item(editor, "作品の検査…"), "通常の作品検査を開く"):
		return false
	var list := editor.find_child("StrategyProjectIssues", true, false) as ItemList
	var found := false
	for i in list.item_count:
		var issue: Dictionary = list.get_item_metadata(i)
		if issue.route == "repair_event" and issue.get("track_path") == [track_id] and "開けません" in list.get_item_text(i):
			list.select(i)
			found = true
			break
	if not _check(found, "対象の帯の破損を通常の一覧で選ぶ " + track_id):
		return false
	for b: Button in editor._project_issues.find_children("*", "Button", true, false):
		if b.text == "問題の場所へ":
			b.pressed.emit()
			break
	await process_frame
	await process_frame
	var replace := editor.find_child("RepairAssetReplace", true, false) as Button
	if not _check(replace != null, "対象の帯から既存の修復窓を開く " + track_id):
		return false
	var window := replace.get_window()
	replace.pressed.emit()
	for chooser: FileDialog in window.find_children("*", "FileDialog", true, false):
		chooser.file_selected.emit(path)
		await process_frame
		await process_frame
		return _check(not is_instance_valid(window) or not window.visible, "正常なPNGで差し替える " + track_id)
	return _check(false, "素材選択窓が開く")


# 配布先の画像が読めることと、その画像が後で破損した場合の修復を確認する。
func _verify_package(doc) -> void:
	var package := folder.path_join("配布元")
	var moved := folder.path_join("移設先")
	if not _check(doc.export_portable(package) == OK and DirAccess.rename_absolute(package, moved) == OK,
		"両方の修復後に配布して移す " + doc.problem):
		return
	var packed := moved.path_join("シナリオ.json")
	var later := Document.new()
	if not _check(later.open(packed) == OK, "移設した配布物を厳格に開く " + later.problem):
		return
	var images := _tracks(later.data)
	var background: String = images[0].source
	var portrait: String = images[1].source
	_check(background.begins_with(moved) and portrait.begins_with(moved)
		and _color(background) == Color.GREEN and _color(portrait) == Color.RED,
		"背景と立ち絵の同梱画像を、演出と同じ読込経路で読む")
	var absent := background + ".offline"
	if not _check(DirAccess.rename_absolute(background, absent) == OK, "配布先の背景を一時的に外す"):
		return
	_check(later.open(packed) != OK and "素材が見つかりません" in later.problem,
		"同梱画像がない場合の案内を維持する")
	if not _check(DirAccess.rename_absolute(absent, background) == OK and _write_broken(background),
		"移設した背景を同じ場所に戻し、中身だけを壊す"):
		return
	_check(later.open(packed) != OK and "画像を開けません" in later.problem,
		"配布先で壊れた背景も厳格読込で止まる")
	var editing := Document.new()
	_check(editing.open_for_editing(packed) == OK and editing.repairing_assets and _image_rows(editing.data).size() == 1,
		"同梱画像が壊れた作品は編集用に開いて修復できる")
	var unresolved := _image_rows(editing.data)
	if not unresolved.is_empty():
		_check(editing.repair_asset(unresolved[0], portrait) and _image_rows(editing.data).is_empty(),
			"配布後に壊れた背景を同梱済みの正常なPNGへ割り当て直す")


# 見本の冒頭に置かれた背景と立ち絵の並びを取得する。
func _tracks(data: Dictionary) -> Array:
	return data.events[0].nodes[0].shot.tracks


# 対象の冒頭場面にある通常画像の行だけを取り出す。
func _image_rows(data: Dictionary) -> Array[Dictionary]:
	return Inspector.inspect(data).filter(func(issue: Dictionary) -> bool:
		return issue.get("node") == "opening" and issue.get("kind") == "image" and issue.get("field") == "source")


# 試験用のPNGと、PNG名だが読めないデータを作る。
func _png(path: String, color: Color) -> bool:
	var image := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	image.fill(color)
	return image.save_png(path) == OK


func _write_broken(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string("not a PNG")
	file.close()
	return true


# 演出の読み方で画像をロードし、塗った色を取得する。
func _color(path: String) -> Color:
	var image := Rig.read_image(path, path)
	return image.get_image().get_pixel(0, 0) if image != null else Color.TRANSPARENT


# 項目ごとの結果を集計する。
func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
	print(("OK " if ok else "NG ") + label)
	return ok
