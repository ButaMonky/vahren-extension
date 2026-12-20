# エイリアス（#1563）：物（帯）の設定をファイルに残し、オブジェクト追加メニューから同じ物を足す。
# 数値の項目の移動方法（.track）も同じ置き場所に残し、移動方法のメニューから使う。
# AviUtl2 と同じく「エイリアスを作成」で名前とラベルを付けて決まったフォルダへ書く。
# 違いは置き場所だけ：ProgramData ではなく、編集画面のデータフォルダ（user://）の中に置く。
# ファイルの中身はこのゲームの帯の JSON（AviUtl2 の .object とは互換を取らない）。
# ラベル（追加メニューでの階層。\ で区切ると多階層）はファイルに書かず、別の設定ファイルに名前ごとに残す。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const Clipboard := preload("cutscene_band_clipboard.gd")
const Layers := preload("cutscene_layers.gd")
const FieldDialog := preload("cutscene_field_dialog.gd")

const FORMAT := "vahren-cutscene-alias"
const VERSION := 1
# 種類ごとの拡張子（AviUtl2 と同じ名前）。
const OBJECT := "object"
const TRACK := "track"
# 【未確認】AviUtl2 の既定のラベルは物では「オブジェクト」と「全体」の2つ。レイヤー編集の右クリックから作るときの方を実機で確認する。
const DEFAULT_LABEL := "オブジェクト"
const TRACK_LABEL := "トラックバー移動"
# ファイル名に使えない文字。
const BAD_CHARS := ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]
const MEDIA := "メディアオブジェクトを追加"

# 試験で一時的な場所へ切り替えられるよう、置き場所は変数にする。
static var directory := "user://cutscene_aliases"
static var label_file := "user://cutscene_alias_labels.cfg"
# 追加メニューを組むときに読んだ一覧（名前 → ファイル）。メニューの項目ごとにフォルダを読み直さないため。
static var _menu_paths := {}


# エイリアスの一覧。置き場所と、その一つ下のフォルダまで読む（AviUtl2 と同じ）。
# 各項目は {"name": 名前, "path": ファイル, "folder": 一つ下のフォルダ名（無ければ空）, "label": ラベル}。
# 同じ名前が二つあるときは先に見つけた方だけを使う。
static func entries(extension := OBJECT) -> Array[Dictionary]:
	var found: Array[Dictionary] = []
	var names := {}
	var labels := _labels()
	_scan(directory, "", extension, found, names, labels)
	var folders := DirAccess.get_directories_at(directory) if DirAccess.dir_exists_absolute(directory) else PackedStringArray()
	for folder in folders:
		_scan(directory.path_join(folder), folder, extension, found, names, labels)
	return found


static func _scan(path: String, folder: String, extension: String, found: Array[Dictionary], names: Dictionary, labels: ConfigFile) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var files := Array(DirAccess.get_files_at(path))
	files.sort()
	for file: String in files:
		if file.get_extension() != extension:
			continue
		var name := file.get_basename()
		if names.has(name):
			continue
		names[name] = true
		var key := file if folder.is_empty() else folder + "/" + file
		found.append({"name": name, "path": path.path_join(file), "folder": folder,
			"label": String(labels.get_value("labels", key, folder))})


static func _labels() -> ConfigFile:
	var config := ConfigFile.new()
	if FileAccess.file_exists(label_file):
		config.load(label_file)
	return config


static func path_for(name: String, extension := OBJECT) -> String:
	return directory.path_join(name + "." + extension)


# 名前に使えるか。使えなければ理由を返す。reserved はメニューにもともとある項目の名前。
static func name_problem(name: String, reserved := {}) -> String:
	if name.is_empty():
		return "エイリアス名を入れてください。"
	if name.length() > 64:
		return "エイリアス名は64文字までです。"
	for character: String in BAD_CHARS:
		if name.contains(character):
			return "エイリアス名に %s は使えません。" % " ".join(BAD_CHARS)
	if name.begins_with(".") or name.ends_with(".") or name.ends_with(" "):
		return "エイリアス名の始めと終わりに . や空白は使えません。"
	if reserved.has(name):
		return "メニューにもとからある項目と同じ名前は使えません。"
	return ""


# 追加メニューにもともとある項目の名前（同じ名前だとメニューで見分けられないため使わない）。
static func builtin_names() -> Dictionary:
	var names := {}
	var tree: Variant = JSON.parse_string(FileAccess.get_file_as_string("res://scripts/strategy/cutscene_blank_menu.json"))
	_collect(tree if tree is Array else [], names)
	return names


static func _collect(tree: Array, names: Dictionary) -> void:
	for entry: Variant in tree:
		if entry is Array:
			names[entry[0]] = true
			_collect(entry[1], names)
		else:
			names[entry] = true


# 選んだ帯をエイリアスとして書く。成功なら空文字、失敗なら理由。
# 帯の段と時刻はそのまま残し、足すときにカーソルの段・時刻へずらす。
static func save(name: String, label: String, bands: Array[Dictionary]) -> String:
	if bands.is_empty():
		return "エイリアスにする物を選んでください。"
	return _store(name, OBJECT, label, {"tracks": bands}, builtin_names())


# 移動方法（方法の名前と設定）をエイリアスとして書く。
static func save_track(name: String, label: String, method: String, settings: Variant, reserved := {}) -> String:
	var data := {"method": method}
	if settings != null:
		data.settings = settings
	return _store(name, TRACK, label, data, reserved)


static func _store(name: String, extension: String, label: String, content: Dictionary, reserved: Dictionary) -> String:
	var problem := name_problem(name, reserved)
	if not problem.is_empty():
		return problem
	DirAccess.make_dir_recursive_absolute(directory)
	var error := _write_file(path_for(name, extension), extension, content)
	if not error.is_empty():
		return error
	var config := _labels()
	var key := name + "." + extension
	if label.is_empty():
		if config.has_section_key("labels", key):
			config.erase_section_key("labels", key)
	else:
		config.set_value("labels", key, label)
	if config.save(label_file) != OK:
		return "エイリアスのファイルは保存しましたが、ラベルを保存できませんでした。"
	return ""


static func _write_file(path: String, extension: String, content: Dictionary) -> String:
	var data := {"format": FORMAT, "version": VERSION, "kind": extension}
	data.merge(content)
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return "エイリアスの保存に失敗しました。"
	var written := file.store_string(JSON.stringify(data, "\t"))
	file.flush()
	var ok := written and file.get_error() == OK
	file.close()
	return "" if ok else "エイリアスの保存に失敗しました。"


# 追加メニューへの登録とは別に、選択した帯を任意の場所に持ち出す。
static func export_selection(board: Control, ids: Dictionary) -> void:
	var bands := Clipboard.capture(board.shot, ids)
	if bands.is_empty() or bands.size() != ids.size():
		return
	var problem := Cuts.validate({"duration":board.shot.duration, "tracks":bands})
	if not problem.is_empty():
		board._show_track_status("参照先の帯も一緒に選択してください。" + problem)
		return
	var dialog := FileDialog.new()
	dialog.name = &"StoryAliasFile"
	dialog.title = "エイリアスをファイルに保存"
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	dialog.add_filter("*.object", "ObjectFile")
	dialog.use_native_dialog = true
	dialog.current_file = board.track_title(bands.front()).validate_filename().left(100) + ".object"
	dialog.canceled.connect(dialog.queue_free)
	dialog.file_selected.connect(func(path: String) -> void:
		dialog.queue_free()
		if not is_instance_valid(board):
			return
		if path.get_extension().to_lower() != OBJECT:
			board._show_track_status("拡張子を .object にしてください。")
			return
		var error := _write_file(path, OBJECT, {"tracks": bands})
		board._show_track_status(error if error else "エイリアス「%s」を保存しました。" % path.get_file()))
	board._timeline.get_window().add_child(dialog)
	dialog.popup_centered_ratio(0.7)


static func _read(path: String, extension: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		return {}
	var data: Variant = parser.data
	if not data is Dictionary or data.get("format") != FORMAT or data.get("kind") != extension:
		return {}
	return data


# ファイルから帯を読む。読めなければ空。
static func load_bands(path: String) -> Array[Dictionary]:
	var bands: Array[Dictionary] = []
	var data := _read(path, OBJECT)
	if not data.get("tracks") is Array:
		return bands
	for track: Variant in data.tracks:
		if not track is Dictionary or not Layers.valid_value(track.get("layer")):
			return [] as Array[Dictionary]
		track.layer = int(track.layer)
		bands.append(track)
	return bands


# 移動方法のエイリアスを読む。{"method": 方法, "settings": 設定（無ければ null）}。読めなければ空。
static func load_track(path: String) -> Dictionary:
	var data := _read(path, TRACK)
	if not data.get("method") is String:
		return {}
	return {"method": data.method, "settings": data.get("settings")}


# 追加メニューの枝に、エイリアスを足した木を返す（メディアオブジェクトの枝だけ）。
# ラベルは追加メニューでの既定の階層になる。並べ替えはオブジェクト追加メニューの設定で変えられる。
static func extend_tree(branch: String, tree: Array) -> Array:
	if branch != MEDIA:
		return tree
	var list := entries()
	_menu_paths.clear()
	if list.is_empty():
		return tree
	var result := tree.duplicate(true)
	var builtin := builtin_names()
	for entry: Dictionary in list:
		if builtin.has(entry.name):
			continue
		var level: Array = result
		for part: String in String(entry.label).split("\\", false):
			level = _branch(level, part)
		level.append(entry.name)
		_menu_paths[entry.name] = entry.path
	return result


# 追加メニューの項目がエイリアスなら、そのファイル。違えば空。
static func menu_path(label: String) -> String:
	return _menu_paths.get(label, "")


# 同じ名前の階層があればその子の並び、無ければ新しく作った子の並びを返す。
static func _branch(level: Array, part: String) -> Array:
	for item: Variant in level:
		if item is Array and item[0] == part:
			return item[1]
	var child := []
	level.append([part, child])
	return child


# 帯の右クリックの「エイリアスを作成」。選んだ帯を書く。
static func open_create(board: Control, ids: Dictionary) -> Window:
	var bands := Clipboard.capture(board.shot, ids)
	if bands.is_empty():
		return null
	return open_dialog(board, OBJECT, builtin_names(), save.bind(bands), "", DEFAULT_LABEL)


# 「エイリアスを作成」の入力窓（エイリアス名とラベル）。OK で writer(名前, ラベル) を呼ぶ。
# 同じ名前のファイルがあれば上書きを確かめる。
static func open_dialog(board: Control, extension: String, reserved: Dictionary, writer: Callable, name: String, label: String) -> Window:
	var dialog := FieldDialog.new()
	dialog.name = &"StoryAliasDialog"
	dialog.open(board, "エイリアスを作成", [["エイリアス名", name], ["ラベル", label]],
		_submit.bind(board, extension, reserved, writer))
	return dialog


static func _submit(values: Array[String], board: Control, extension: String, reserved: Dictionary, writer: Callable) -> String:
	var problem := name_problem(values[0], reserved)
	if not problem.is_empty():
		return problem
	if FileAccess.file_exists(path_for(values[0], extension)):
		_confirm_overwrite.call_deferred(board, extension, reserved, writer, values[0], values[1])
		return ""
	return _write(board, writer, values[0], values[1])


# 「いいえ」なら名前の入力に戻る（AviUtl2 と同じ、静的解析からの推定）。
static func _confirm_overwrite(board: Control, extension: String, reserved: Dictionary, writer: Callable, name: String, label: String) -> void:
	var confirm := ConfirmationDialog.new()
	confirm.name = &"StoryAliasOverwrite"
	confirm.title = "エイリアスを作成"
	confirm.dialog_text = "「%s」は既にあります。上書きしますか？" % name
	confirm.ok_button_text = "はい"
	confirm.cancel_button_text = "いいえ"
	confirm.confirmed.connect(func() -> void: _write(board, writer, name, label))
	confirm.canceled.connect(func() -> void: open_dialog.call_deferred(board, extension, reserved, writer, name, label))
	confirm.visibility_changed.connect(func() -> void:
		if not confirm.visible:
			confirm.queue_free())
	board.add_child(confirm)
	confirm.popup_centered()


static func _write(board: Control, writer: Callable, name: String, label: String) -> String:
	var problem: String = writer.call(name, label)
	board._show_track_status(problem if not problem.is_empty() else "エイリアス「%s」を作成しました。" % name)
	return problem


# 追加メニューから選んだエイリアスを、右クリックした段・時刻に足す。
static func add(board: Control, path: String, layer: int, at: float) -> void:
	add_files(board, PackedStringArray([path]), layer, at)


# 複数ファイルは組ごとに下の段に並べ、最後に一度だけ履歴に記録する。
static func add_files(board: Control, paths: PackedStringArray, layer: int, at: float) -> void:
	var model: Dictionary = board.shot
	var selected := {}
	var result := {}
	for path in paths:
		var bands := load_bands(path)
		var duration := 0.0
		for band in bands:
			if band.get("end") is float or band.get("end") is int:
				duration = maxf(duration, band.end)
		if bands.is_empty() or not Cuts.validate({"duration":duration, "tracks":bands}).is_empty():
			board._show_track_status("このエディターで作成したエイリアスを読み込めませんでした。「%s」" % path.get_file())
			return
		var first := Layers.LAYER_HARD_MAX
		for band in bands:
			first = mini(first, band.layer)
		var offset := layer - first if layer > 0 else 0
		for band in bands:
			band.layer += offset
			if not Layers.valid_value(band.layer):
				board._show_track_status("ここにはエイリアスを置けません。")
				return
		result = Clipboard.paste(model, bands, at, false, layer > 0)
		if not result.problem.is_empty():
			board._show_track_status(result.problem)
			return
		selected.merge(result.ids)
		model = result.shot
		for placed: Dictionary in model.tracks:
			if result.ids.has(placed.id):
				layer = maxi(layer, int(placed.layer) + 1)
	if not result.is_empty():
		result.ids = selected
		board._insert_bands(result, "エイリアスを追加")
