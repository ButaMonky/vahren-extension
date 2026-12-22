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
const Cuts := preload("cutscene_sample.gd")
const Composition := preload("cutscene_composition.gd")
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


static func labels() -> Array[String]:
	var result: Array[String] = [AVI, PNG, JPEG, SEQUENCE, BATCH, SETTINGS, CLIPBOARD, CLIPBOARD_CLEAR]
	for label: String in NOTES:
		result.append(label)
	return result


static func available(board: Control, label: String) -> bool:
	if NOTES.has(label) or label == SETTINGS:
		return true
	return not _busy(board) and not board.shot.is_empty()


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
	# ファイル窓が閉じ終わってから始める（書き出し中の窓と、閉じる前の窓が重ならないように）。
	dialog.file_selected.connect(func(path: String) -> void: done.call_deferred(path))
	dialog.dir_selected.connect(func(path: String) -> void: done.call_deferred(path))
	dialog.file_selected.connect(func(_path: String) -> void: dialog.queue_free())
	dialog.dir_selected.connect(func(_path: String) -> void: dialog.queue_free())
	dialog.canceled.connect(dialog.queue_free)
	board.add_child(dialog)
	dialog.popup_centered_ratio(0.6)


# ---- 範囲 ----

# 書き出す時刻の並び（シーンのフレームレートで1コマずつ）。
# 今のシーンは、フレーム範囲選択があればその中だけ。document（バッチ出力の各シーン）を渡せば全体。
static func frame_times(board: Control, document: Dictionary = {}) -> Array[float]:
	var shot: Dictionary = board.shot if document.is_empty() else document
	var start := 0.0
	var finish := float(shot.get("duration", 0.0))
	if document.is_empty():
		var line: Control = board._timeline
		var selection: RefCounted = line.frame_range
		if selection.anchor >= 0:
			start = selection.endpoint(line, true) / float(line.FPS)
			finish = (selection.endpoint(line, false) + 1) / float(line.FPS)
	var rate := SceneValues.rate(shot)
	var times: Array[float] = []
	var count := maxi(1, ceili((finish - start) * rate - 0.0001))
	for i in count:
		times.append(start + i / rate)
	return times


# ---- 書き出し中 ----
# 書き出しの間は「書き出し中」の窓を出して、編集・シーンの切り替えをさせない（窓の「中止」で止められる）。
# 途中で窓が閉じられた・作品が閉じられた・board が消えたら、そこで止める。

static func _busy(board: Control) -> bool:
	return is_instance_valid(board) and board.has_meta(&"story_exporting")


static func _begin(board: Control, caption: String) -> AcceptDialog:
	board.pause()
	board._finish_current_gesture()
	var dialog := AcceptDialog.new()
	dialog.name = &"StoryExportBusy"
	dialog.title = caption
	dialog.dialog_text = "書き出し中…"
	dialog.ok_button_text = "中止"
	dialog.exclusive = true
	dialog.set_meta(&"shot", board.shot)
	dialog.confirmed.connect(dialog.set_meta.bind(&"cancel", true))
	dialog.canceled.connect(dialog.set_meta.bind(&"cancel", true))
	board.set_meta(&"story_exporting", true)
	board.add_child(dialog)
	dialog.popup_centered()
	return dialog


# まだ続けてよいか。
static func _alive(board: Variant, dialog: AcceptDialog) -> bool:
	return is_instance_valid(board) and is_instance_valid(dialog) and not dialog.has_meta(&"cancel") \
		and is_same(board.shot, dialog.get_meta(&"shot"))


static func _progress(dialog: AcceptDialog, done: int, total: int) -> void:
	if is_instance_valid(dialog):
		dialog.dialog_text = "書き出し中… %d / %d コマ" % [done, total]


# 書き出しを終える。2枚目の描画面がスクリプトの共用の表を空にしたので、下見も出し直して揃える。
static func _end(board: Variant, dialog: AcceptDialog) -> bool:
	var canceled := not _alive(board, dialog)
	if is_instance_valid(dialog):
		dialog.queue_free()
	if is_instance_valid(board):
		board.remove_meta(&"story_exporting")
		_restore_preview(board)
	return canceled


# 書き出し用の描画面がスクリプトの共用の表を空にしたので、下見を出し直して今の時刻へ戻す。
static func _restore_preview(board: Control) -> void:
	board._canvas.present(board._canvas.shot)
	board._render_time()


# 下見と同じように、場面参照（合成）の帯を解いた作品にする。問題があれば、その帯を外して描く。
static func resolved(board: Control, shot: Dictionary) -> Dictionary:
	if not shot.get("tracks", []).any(func(track: Dictionary) -> bool: return track.get("kind") == Cuts.COMPOSITION):
		return shot
	var compiled: Dictionary = Composition.resolve(shot, board._project, board._origin)
	if String(compiled.get("problem", "")).is_empty():
		return Cuts.upgrade_layer_order(compiled.shot)
	var preview := shot.duplicate()
	preview.tracks = shot.tracks.filter(func(track: Dictionary) -> bool: return track.get("kind") != Cuts.COMPOSITION)
	return preview


# ---- 書き出しの本体 ----

static func _write_still(path: String, board: Control, format: String) -> void:
	var values := settings()
	var image: Image = await Render.render(board, board.time, format == "png" and values.transparent)
	if not is_instance_valid(board):
		return
	_restore_preview(board)
	var result: Error = FAILED
	if image != null:
		result = image.save_png(path) if format == "png" else image.save_jpg(path, values.jpeg_quality / 100.0)
	_report(board, result == OK, path)


static func _write_avi_file(path: String, board: Control) -> void:
	var dialog := _begin(board, AVI)
	var frames := await write_avi(board, path, dialog)
	if _end(board, dialog):
		return _stopped(board)
	_report(board, frames > 0, path, "%d コマ" % frames)


# AVI に書き出し、書いたコマ数を返す（失敗・中止なら 0）。document を渡せばそのシーンの全体。
static func write_avi(board: Control, path: String, dialog: AcceptDialog, document: Dictionary = {}) -> int:
	var shot: Dictionary = board.shot if document.is_empty() else document
	var times := frame_times(board, document)
	var size := Vector2i(Cuts.scene_size(shot).round())
	var writer := AviWriter.new()
	if not writer.open(path, size.x, size.y, SceneValues.rate(shot)):
		return 0
	var quality: float = settings().jpeg_quality / 100.0
	var renderer := Render.new()
	renderer.open(board, false, document)
	var ok := true
	for i in times.size():
		var image: Image = await renderer.frame(times[i])
		if not _alive(board, dialog) or not writer.add_image(image, quality):
			ok = false
			break
		if i % 10 == 0:
			_progress(dialog, i + 1, times.size())
	renderer.close()
	var frames := writer.close()
	return frames if ok else 0


static func _write_sequence(folder: String, board: Control) -> void:
	var dialog := _begin(board, SEQUENCE)
	DirAccess.make_dir_recursive_absolute(folder)
	var times := frame_times(board)
	var renderer := Render.new()
	renderer.open(board, settings().transparent)
	var base := _safe_name(board._scene_title())
	var ok := true
	for i in times.size():
		var image: Image = await renderer.frame(times[i])
		if not _alive(board, dialog) or image == null \
				or image.save_png(folder.path_join("%s_%05d.png" % [base, i])) != OK:
			ok = false
			break
		if i % 10 == 0:
			_progress(dialog, i + 1, times.size())
	renderer.close()
	if _end(board, dialog):
		return _stopped(board)
	_report(board, ok, folder, "%d 枚" % times.size())


# Root と一覧の独立したシーンを、それぞれ「シーン名.avi」に書き出す。
# シーンを切り替えずに、各シーンの作品を書き出し用の描画面へ直接出す（編集の履歴・表示履歴を変えない）。
# Root を開いているときだけ（子のシーンの中では、Root の中身がまだ子の変更を含まないため）。
static func _write_batch(folder: String, board: Control) -> void:
	if not board._navigation.parents.is_empty():
		board._show_track_status("バッチ出力は Root を開いているときに使えます。Root へ戻ってから選んでください。")
		return
	var dialog := _begin(board, BATCH)
	DirAccess.make_dir_recursive_absolute(folder)
	var targets: Array = [{"title": board._scene_title(), "shot": board.shot}]
	for entry: Dictionary in board.shot.get("editor_scenes", []):
		if entry.get("shot") is Dictionary:
			targets.append({"title": board._scene_title(entry), "shot": entry.shot})
	var written := 0
	var used := {}
	for target: Dictionary in targets:
		if not _alive(board, dialog):
			break
		var name := _safe_name(String(target.title))
		# Windows はファイル名の大小文字を区別しないので、小文字で重なりを見る。
		while used.has(name.to_lower()):
			name += "_"
		used[name.to_lower()] = true
		# Root も全体を書く（フレーム範囲選択は使わない）。Root は下見で解いた作品、ほかは同じ解き方を通す。
		var document: Dictionary = board._canvas.shot if is_same(target.shot, board.shot) else resolved(board, target.shot)
		if await write_avi(board, folder.path_join(name + ".avi"), dialog, document) > 0:
			written += 1
	if _end(board, dialog):
		return _stopped(board)
	_report(board, written == targets.size(), folder, "%d / %d シーン" % [written, targets.size()])


static func _stopped(board: Variant) -> void:
	if is_instance_valid(board):
		board._show_track_status("書き出しを中止しました（途中までのファイルは使えないことがあります）。")


static func _safe_name(text: String) -> String:
	var name := text.strip_edges()
	for bad: String in ["/", "\\", ":", "*", "?", "\"", "<", ">", "|"]:
		name = name.replace(bad, "_")
	return name if not name.is_empty() else "scene"


static func _report(board: Variant, ok: bool, path: String, detail := "") -> void:
	if not is_instance_valid(board):
		return
	if ok:
		board._show_track_status("書き出しました%s：%s" % [("（" + detail + "）") if not detail.is_empty() else "", path])
	else:
		board._show_track_status("書き出せませんでした：" + path)


# ---- クリップボード ----

# 今のコマを PNG にして OS のクリップボードへ置く。Godot だけでは画像を置けないので、Windows は PowerShell に頼む。
static func copy_to_clipboard(board: Control, transparent: bool) -> void:
	var image: Image = await Render.render(board, board.time, transparent)
	if not is_instance_valid(board):
		return
	_restore_preview(board)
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
	# PNG（透過を保つ）と普通の画像の両方を置く。パスは文に埋めず、環境変数で渡す（引用符の崩れを避ける）。
	OS.set_environment("VAHREN_EX_CLIPBOARD_PNG", path)
	var script := "Add-Type -AssemblyName System.Windows.Forms,System.Drawing;" \
		+ "$p=$env:VAHREN_EX_CLIPBOARD_PNG;$i=[System.Drawing.Image]::FromFile($p);$m=New-Object IO.MemoryStream;" \
		+ "$i.Save($m,[System.Drawing.Imaging.ImageFormat]::Png);$d=New-Object Windows.Forms.DataObject;" \
		+ "$d.SetData('PNG',$m);$d.SetImage($i);[Windows.Forms.Clipboard]::SetDataObject($d,$true);$i.Dispose()"
	var pid := OS.create_process("powershell.exe", ["-NoProfile", "-STA", "-WindowStyle", "Hidden", "-Command", script])
	if pid < 0:
		board._show_track_status("クリップボードへ置けませんでした（PowerShell を起動できません）。画像は次に保存しました：" + path)
	else:
		board._show_track_status("今のコマをクリップボードへ送りました（反映まで少しかかります）。")
