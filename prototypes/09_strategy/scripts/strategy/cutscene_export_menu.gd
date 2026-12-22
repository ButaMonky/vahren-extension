# 上のメニューの書き出し（#1563、作者決定「ゲーム用に読み替えて全部押せる」）。
#   ファイル＞ファイル出力：AVI（映像だけの Motion JPEG）・PNG・JPEG（今のコマ）・連番（PNG を1コマずつ）
#   ファイル＞バッチ出力：Root と一覧のシーンを、それぞれ AVI に書き出す
#   設定＞ファイル出力の設定：JPEG の画質と、PNG・連番の背景透過（user://cutscene_export.cfg に保存）
#   設定＞出力プラグインの設定・コーデックの設定：Ex で書き出せる形式の説明
#   編集＞クリップボードにイメージをコピー（背景透過も）：今のコマを OS のクリップボードへ（Windows だけ）
# 範囲は、フレーム範囲選択があればその範囲、無ければシーン全体。音は書き出さない。
extends RefCounted

const Render := preload("cutscene_frame_render.gd")
const AviWriter := preload("cutscene_avi_writer.gd")
const AppMenu := preload("cutscene_app_menu.gd")
const SceneValues := preload("cutscene_scene_values.gd")
const SETTINGS_PATH := "user://cutscene_export.cfg"
const AVI := "AVIファイル出力"
const PNG := "PNGファイル出力"
const JPEG := "JPEGファイル出力"
const SEQUENCE := "連番ファイル出力"
const BATCH := "バッチ出力"
const SETTINGS := "ファイル出力の設定"
const CLIPBOARD := "クリップボードにイメージをコピー"
const CLIPBOARD_CLEAR := "クリップボードにイメージをコピー(背景透過)"
const NOTES := {
	"出力プラグインの設定": "Ex は次の形式で書き出せます（設定する項目はありません）。\n\n・AVI：映像だけの Motion JPEG（各コマが JPEG）。音は入りません\n・PNG・JPEG：今のコマを1枚\n・連番：範囲のコマを PNG で1枚ずつ\n\n範囲は、フレーム範囲選択があればその範囲、無ければシーン全体です。\nJPEG の画質と背景透過は「ファイル出力の設定」で変えられます。",
	"コーデックの設定": "Ex の AVI 書き出しは Motion JPEG だけです（コーデックを選ぶ項目はありません）。\n画質は「ファイル出力の設定」の JPEG の画質を使います。音は入りません。",
}
# 試験用：空でなければファイル窓を出さずにこの場所へ書き出す。
static var test_path := ""
# 試験用：クリップボードへ渡す代わりに、作った PNG の場所をここに残す。
static var clipboard_written := ""
static var _busy := false


static func labels() -> Array[String]:
	var result: Array[String] = [AVI, PNG, JPEG, SEQUENCE, BATCH, SETTINGS, CLIPBOARD, CLIPBOARD_CLEAR]
	for label: String in NOTES:
		result.append(label)
	return result


static func available(board: Control, label: String) -> bool:
	if NOTES.has(label) or label == SETTINGS:
		return true
	return not _busy and not board.shot.is_empty()


static func apply(board: Control, label: String) -> void:
	if NOTES.has(label):
		AppMenu.show_info(board, label, String(NOTES[label]))
		return
	if label == SETTINGS:
		open_settings(board)
		return
	if not available(board, label):
		return
	board.pause()
	match label:
		PNG:
			_choose(board, "PNGファイル出力", ["*.png ; PNG"], false, _write_still.bind(board, "png"))
		JPEG:
			_choose(board, "JPEGファイル出力", ["*.jpg, *.jpeg ; JPEG"], false, _write_still.bind(board, "jpg"))
		AVI:
			_choose(board, "AVIファイル出力", ["*.avi ; AVI"], false, _write_avi_file.bind(board))
		SEQUENCE:
			_choose(board, "連番ファイル出力（書き出すフォルダ）", [], true, _write_sequence.bind(board))
		BATCH:
			_choose(board, "バッチ出力（書き出すフォルダ）", [], true, _write_batch.bind(board))
		CLIPBOARD:
			copy_to_clipboard(board, false)
		CLIPBOARD_CLEAR:
			copy_to_clipboard(board, true)


# ---- 設定 ----

static func settings() -> Dictionary:
	var file := ConfigFile.new()
	file.load(SETTINGS_PATH)
	return {
		"jpeg_quality": clampi(int(file.get_value("export", "jpeg_quality", 90)), 1, 100),
		"transparent": bool(file.get_value("export", "transparent", false)),
	}


static func save_settings(values: Dictionary) -> void:
	var file := ConfigFile.new()
	file.set_value("export", "jpeg_quality", clampi(int(values.get("jpeg_quality", 90)), 1, 100))
	file.set_value("export", "transparent", bool(values.get("transparent", false)))
	file.save(SETTINGS_PATH)


static func open_settings(board: Control) -> ConfirmationDialog:
	var old := board.get_node_or_null(^"StoryExportSettings")
	if old != null:
		old.free()
	var values := settings()
	var dialog := ConfirmationDialog.new()
	dialog.name = &"StoryExportSettings"
	dialog.title = SETTINGS
	dialog.ok_button_text = "OK"
	dialog.cancel_button_text = "キャンセル"
	var grid := GridContainer.new()
	grid.columns = 2
	var quality_label := Label.new()
	quality_label.text = "JPEG の画質（1〜100）"
	grid.add_child(quality_label)
	var quality := SpinBox.new()
	quality.name = &"Quality"
	quality.min_value = 1
	quality.max_value = 100
	quality.value = values.jpeg_quality
	grid.add_child(quality)
	var clear_label := Label.new()
	clear_label.text = "PNG・連番の背景を透過する"
	grid.add_child(clear_label)
	var clear := CheckBox.new()
	clear.name = &"Transparent"
	clear.button_pressed = values.transparent
	grid.add_child(clear)
	dialog.add_child(grid)
	dialog.confirmed.connect(_settings_confirmed.bind(quality, clear))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	board.add_child(dialog)
	dialog.popup_centered()
	return dialog


static func _settings_confirmed(quality: SpinBox, clear: CheckBox) -> void:
	save_settings({"jpeg_quality": int(quality.value), "transparent": clear.button_pressed})


# ---- 書き出し先を選ぶ ----

static func _choose(board: Control, caption: String, filters: Array, folder: bool, done: Callable) -> void:
	if not test_path.is_empty():
		done.call(test_path)
		return
	var dialog := FileDialog.new()
	dialog.title = caption
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_DIR if folder else FileDialog.FILE_MODE_SAVE_FILE
	dialog.filters = PackedStringArray(filters)
	dialog.use_native_dialog = true
	dialog.file_selected.connect(func(path: String) -> void: done.call(path))
	dialog.dir_selected.connect(func(path: String) -> void: done.call(path))
	dialog.file_selected.connect(func(_path: String) -> void: dialog.queue_free())
	dialog.dir_selected.connect(func(_path: String) -> void: dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	board.add_child(dialog)
	dialog.popup_centered_ratio(0.6)


# ---- 範囲 ----

# 書き出す時刻の並び（シーンのフレームレートで1コマずつ）。フレーム範囲選択があればその中だけ。
static func frame_times(board: Control) -> Array[float]:
	var line: Control = board._timeline
	var selection: RefCounted = line.frame_range
	var start := 0.0
	var finish := float(board.shot.duration)
	if selection.anchor >= 0:
		start = selection.endpoint(line, true) / float(line.FPS)
		finish = (selection.endpoint(line, false) + 1) / float(line.FPS)
	var rate := SceneValues.rate(board.shot)
	var times: Array[float] = []
	var count := maxi(1, ceili((finish - start) * rate - 0.0001))
	for i in count:
		times.append(start + i / rate)
	return times


# ---- 書き出しの本体 ----

static func _write_still(path: String, board: Control, format: String) -> void:
	var values := settings()
	var image: Image = await Render.render(board, board.time, format == "png" and values.transparent)
	var result: Error = image.save_png(path) if format == "png" else image.save_jpg(path, values.jpeg_quality / 100.0)
	_report(board, result == OK, path)


static func _write_avi_file(path: String, board: Control) -> void:
	_busy = true
	var frames := await write_avi(board, path)
	_busy = false
	_report(board, frames > 0, path, "%d コマ" % frames)


# AVI に書き出し、書いたコマ数を返す（失敗なら 0）。
static func write_avi(board: Control, path: String) -> int:
	var times := frame_times(board)
	var size := Vector2i(board.Cuts.scene_size(board.shot).round())
	var writer := AviWriter.new()
	if not writer.open(path, size.x, size.y, SceneValues.rate(board.shot)):
		return 0
	var quality: float = settings().jpeg_quality / 100.0
	var renderer := Render.new()
	renderer.open(board, false)
	for i in times.size():
		var image: Image = await renderer.frame(times[i])
		writer.add_image(image, quality)
		if i % 30 == 0:
			board._show_track_status("書き出し中… %d / %d コマ" % [i + 1, times.size()])
	renderer.close()
	return writer.close()


static func _write_sequence(folder: String, board: Control) -> void:
	_busy = true
	DirAccess.make_dir_recursive_absolute(folder)
	var times := frame_times(board)
	var renderer := Render.new()
	renderer.open(board, settings().transparent)
	var base := _safe_name(board._scene_title())
	var ok := true
	for i in times.size():
		var image: Image = await renderer.frame(times[i])
		ok = ok and image.save_png(folder.path_join("%s_%05d.png" % [base, i])) == OK
		if i % 30 == 0:
			board._show_track_status("書き出し中… %d / %d コマ" % [i + 1, times.size()])
	renderer.close()
	_busy = false
	_report(board, ok, folder, "%d 枚" % times.size())


# Root と一覧の独立したシーンを、それぞれ「シーン名.avi」に書き出す。終わったら元のシーンへ戻す。
static func _write_batch(folder: String, board: Control) -> void:
	_busy = true
	DirAccess.make_dir_recursive_absolute(folder)
	var navigation: Variant = board._navigation
	var back: Array = navigation.current_path()
	var model: Dictionary = navigation.document(board.shot)
	var targets: Array = [{}]
	targets.append_array(model.get("editor_scenes", []))
	var written := 0
	var used := {}
	for entry: Dictionary in targets:
		if entry.is_empty():
			navigation.back_to(board, 0)
		else:
			navigation.switch_scene(board, entry)
		await board.get_tree().process_frame
		var name := _safe_name(board._scene_title())
		while used.has(name):
			name += "_"
		used[name] = true
		if await write_avi(board, folder.path_join(name + ".avi")) > 0:
			written += 1
	navigation._open_path(board, back)
	_busy = false
	_report(board, written == targets.size(), folder, "%d / %d シーン" % [written, targets.size()])


static func _safe_name(text: String) -> String:
	var name := text.strip_edges()
	for bad: String in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		name = name.replace(bad, "_")
	return name if not name.is_empty() else "scene"


static func _report(board: Control, ok: bool, path: String, detail := "") -> void:
	if ok:
		board._show_track_status("書き出しました%s：%s" % [("（" + detail + "）") if not detail.is_empty() else "", path])
	else:
		board._show_track_status("書き出せませんでした：" + path)


# ---- クリップボード ----

# 今のコマを PNG にして OS のクリップボードへ置く。Godot だけでは画像を置けないので、Windows は PowerShell に頼む。
static func copy_to_clipboard(board: Control, transparent: bool) -> void:
	var image: Image = await Render.render(board, board.time, transparent)
	var path := ProjectSettings.globalize_path("user://cutscene_clipboard.png")
	if image == null or image.save_png(path) != OK:
		board._show_track_status("画像を作れませんでした。")
		return
	clipboard_written = path
	if not test_path.is_empty():
		return
	if OS.get_name() != "Windows":
		board._show_track_status("この OS では画像をクリップボードへ置けません。画像は次に保存しました：" + path)
		return
	# PNG（透過を保つ）と普通の画像の両方を置く。パスは自分で作った固定の場所だけを渡す。
	var script := "Add-Type -AssemblyName System.Windows.Forms,System.Drawing;" \
		+ "$p='%s';$i=[System.Drawing.Image]::FromFile($p);$m=New-Object IO.MemoryStream;" % path.replace("'", "''") \
		+ "$i.Save($m,[System.Drawing.Imaging.ImageFormat]::Png);$d=New-Object Windows.Forms.DataObject;" \
		+ "$d.SetData('PNG',$m);$d.SetImage($i);[Windows.Forms.Clipboard]::SetDataObject($d,$true);$i.Dispose()"
	OS.create_process("powershell.exe", ["-NoProfile", "-STA", "-WindowStyle", "Hidden", "-Command", script])
	board._show_track_status("今のコマをクリップボードにコピーしました。")
