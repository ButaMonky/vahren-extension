# 時間制御のリスト。作品には選択した曲線の値だけが入る。
# 物全体の時間制御（制御点をいくつでも持つ曲線）を丸ごと置き換える。
#
# 作ったプリセットは AviUtl2 と同じく「プリセット1つ＝1ファイル」（「名前.params」）にして、
# エディタのデータフォルダ（user:// の下の時間制御プリセット用フォルダ）に置く。
# ファイルの中身は、制御点ごとの4つの数（時間位置・値位置・時間の速さ・値の速さ）をカンマで並べた1行。
# 既定のプリセット（下の BUILTIN）はファイルにせず、変更もできない。
extends MenuButton

const Settings := preload("cutscene_curve_menu_settings.gd")
const TimeCurve := preload("cutscene_time_curve.gd")
var settings: Settings

# プリセットのファイルを置くフォルダ（1プリセット1ファイル）。
const FOLDER := "user://cutscene_time_presets"
const EXTENSION := ".params"
# 前の形（全部のプリセットを1つの設定ファイルにまとめた保存）。フォルダがまだ無いときだけ写し、消さずに残す。
const OLD_FILE := "user://cutscene_curve_presets.cfg"
# 「時間制御メニューの設定」（並び・階層・表示）の保存先。前の形から変えず、今までの設定をそのまま使う。
const MENU_FILE := OLD_FILE + ".menu"
# 作成と上書きの確認の窓の題名（「操作 - ウィンドウ名」）。【未確認】ウィンドウ名は説明書の見出し「時間制御編集」からの推定。
const WINDOW_NAME := "時間制御編集"
# 点ごとに [時間, 値, 時間の速さ, 値の速さ]。速さは点から出る取っ手の向き（終点は入る取っ手の反対向き）。
const BUILTIN := {
	"等速移動": [[0.0, 0.0, 0.0, 0.0], [1.0, 1.0, 0.0, 0.0]],
	"加速移動": [[0.0, 0.0, 0.5, 0.0], [1.0, 1.0, 0.0, 0.0]],
	"減速移動": [[0.0, 0.0, 0.0, 0.0], [1.0, 1.0, 0.5, 0.0]],
	"加減速移動": [[0.0, 0.0, 0.5, 0.0], [1.0, 1.0, 0.5, 0.0]],
}

var panel: Variant
# 試験で一時的な場所へ切り替えられるよう、置き場所は変数にする（use_folder で切り替える）。
var folder := FOLDER
var old_file := OLD_FILE
var menu_file := MENU_FILE
# 作ったプリセット。名前 → {"points": 点の並び}。
var custom := {}
var dialog: ConfirmationDialog
var field: LineEdit
var warning: Label
# 同じ名前のプリセットがあるときの上書きの確認。
var ask: ConfirmationDialog
var _target := []
var _snapshot := {}


func _init() -> void:
	name = &"StoryCurvePresets"
	custom_minimum_size = Vector2(23, 23)
	flat = true
	accessibility_name = "時間制御のプリセット"
	tooltip_text = accessibility_name
	about_to_popup.connect(_list)
	get_popup().index_pressed.connect(_choose)


func _draw() -> void:
	var ink := Color("868686") if disabled else Color.WHITE
	var center := size * 0.5
	for i in [-5, 0, 5]:
		draw_circle(center + Vector2(-6, i), 1.6, ink, true, -1, true)
		draw_line(center + Vector2(-2, i), center + Vector2(8, i), ink, 1.5, true)


func bind_target() -> void:
	get_popup().hide()
	_target.clear()
	if is_instance_valid(dialog):
		dialog.hide()
	disabled = _identity().is_empty()
	queue_redraw()


# 物全体の時間制御か、以前からの区間の曲線（ベジェ移動・加速移動等）を編集しているときに使える。
func _identity() -> Array:
	var whole: Dictionary = panel._whole_track()
	if not whole.is_empty():
		return [] if whole.get("locked", false) else [panel.get_instance_id(), whole.id, panel.curve_channel]
	if not is_instance_valid(panel.source):
		return []
	var board: Variant = panel.board
	var track: Dictionary = board._current()
	if track.is_empty() or track.get("locked", false):
		return []
	var keys: Array = track.get("keys", {}).get(board.channel, [])
	var i: int = board.selected_key
	if i < 0 or i + 1 >= keys.size() or keys[i].size() < 3 or keys[i][2] not in ["curve", "in", "out", "inout"]:
		return []
	return [panel.source.get_instance_id(), track.id, board.channel, i, keys[i][0], keys[i + 1][0]]


# 試験用：プリセットのフォルダ・前の形のファイル・メニューの設定を、まとめて一時的な場所に切り替える。
# 空文字を渡すと元の場所に戻す。
func use_folder(dir: String) -> void:
	folder = dir if not dir.is_empty() else FOLDER
	old_file = dir + "_old.cfg" if not dir.is_empty() else OLD_FILE
	menu_file = dir + ".menu" if not dir.is_empty() else MENU_FILE


# フォルダの *.params を全部読む。読めないファイルがあれば false（読めた分は使う）。
func _read() -> bool:
	custom.clear()
	var dir := ProjectSettings.globalize_path(folder)
	if not DirAccess.dir_exists_absolute(dir):
		_migrate()
	if not DirAccess.dir_exists_absolute(dir):
		return true
	var ok := true
	var names := []
	for entry in DirAccess.get_files_at(dir):
		if entry.ends_with(EXTENSION) and entry.length() > EXTENSION.length():
			names.append(entry.trim_suffix(EXTENSION))
	names.sort_custom(func(a: String, b: String) -> bool:
		var order := a.nocasecmp_to(b)
		return order < 0 if order != 0 else a < b)
	for label: String in names:
		if _builtin(label):
			continue
		var points: Variant = read_points(FileAccess.get_file_as_string(folder.path_join(label + EXTENSION)))
		if points == null:
			ok = false
			continue
		custom[label] = {"points": points}
	return ok


# 1つのファイルの中身を点の並びにする。読めなければ null。
# 「;」で始まる行は説明として飛ばす。数の行は「名前=数,…」の形でもよい（= の後ろだけ読む）。
# 数が4つだけのときは、始点と終点の速さだけの短い書き方（始点の時間の速さ・値の速さ、終点の時間の速さ・値の速さ）。
# 足りない・多すぎる数があるときは読まない。
static func read_points(text: String) -> Variant:
	for line: String in text.split("\n"):
		var row := line.strip_edges()
		if row.is_empty() or row.begins_with(";"):
			continue
		var at := row.find("=")
		if at >= 0:
			row = row.substr(at + 1)
		var numbers := []
		for part: String in row.split(","):
			var piece := part.strip_edges()
			if piece.is_empty() and row.strip_edges().is_empty():
				continue
			if not piece.is_valid_float():
				return null
			numbers.append(piece.to_float())
		var points := []
		if numbers.is_empty():
			points = [[0.0, 0.0, 0.0, 0.0], [1.0, 1.0, 0.0, 0.0]]
		elif numbers.size() == 4:
			points = [[0.0, 0.0, numbers[0], numbers[1]], [1.0, 1.0, numbers[2], numbers[3]]]
		elif numbers.size() % 4 == 0:
			for i in range(0, numbers.size(), 4):
				points.append(numbers.slice(i, i + 4))
		else:
			return null
		return points if TimeCurve.problem_points(points).is_empty() else null
	return null


# 点の並びをファイルの中身にする。改行は CRLF、文字は UTF-8。
static func write_text(points: Array) -> String:
	var numbers := PackedStringArray()
	for point: Array in points:
		for n: Variant in point:
			numbers.append(String.num(float(n), 10))
	return "; 時間制御のプリセット（制御点ごとに 時間位置,値位置,時間の速さ,値の速さ）\r\n" + ",".join(numbers) + "\r\n"


static func _builtin(label: String) -> bool:
	for name: String in BUILTIN:
		if name.nocasecmp_to(label) == 0:
			return true
	return false


# 1つのプリセットをファイルに書く。途中で止まっても前のファイルが残るよう、別名に書いてから置き換える。
func _write(label: String, points: Array) -> Error:
	var dir := ProjectSettings.globalize_path(folder)
	if not DirAccess.dir_exists_absolute(dir) and DirAccess.make_dir_recursive_absolute(dir) != OK:
		return ERR_CANT_CREATE
	var target := dir.path_join(label + EXTENSION)
	var temp := target + ".tmp"
	var out := FileAccess.open(temp, FileAccess.WRITE)
	if out == null:
		return FileAccess.get_open_error()
	out.store_string(write_text(points))
	out.close()
	return DirAccess.rename_absolute(temp, target)


# 前の形（1つの設定ファイル）を、プリセットごとのファイルへ一度だけ写す。前のファイルは消さない。
func _migrate() -> void:
	var config := ConfigFile.new()
	if not FileAccess.file_exists(old_file) or config.load(old_file) != OK:
		return
	var saved: Variant = config.get_value("time", "presets", null)
	if not saved is Dictionary:
		return
	var taken := {}
	for label: Variant in saved:
		var preset: Variant = saved[label]
		if not label is String or not preset is Dictionary:
			continue
		var data: Variant = preset.get("points")
		# さらに前の形（取っ手2つ）も読めるようにする。
		var old: Variant = preset.get("handles")
		if data == null and preset.get("kind") == "curve" and old is Array and old.size() == 4:
			if old.all(func(n: Variant): return (n is float or n is int) and n >= 0 and n <= 1):
				data = TimeCurve.from_handles(old)
		var clean := _file_name(label)
		if clean.is_empty() or _builtin(clean) or taken.has(clean.to_lower()) or not TimeCurve.problem_points(data).is_empty():
			continue
		taken[clean.to_lower()] = true
		if _write(clean, data) != OK:
			push_warning("前の時間制御のプリセット「%s」を写せませんでした。" % clean)


# ファイル名に使えない文字を「_」に置き換える（前の形から写すときだけ使う）。
static func _file_name(text: String) -> String:
	var result := text.strip_edges()
	for mark in ["\\", "/", ":", "*", "?", "\"", "<", ">", "|", "%"]:
		result = result.replace(mark, "_")
	return result


func _list() -> void:
	var menu := get_popup()
	menu.clear(true)
	_target = _identity()
	if _target.is_empty():
		return
	_read()
	if panel.curve_channel.is_empty():
		_snapshot = {"points": TimeCurve.from_handles(panel.graph._handles)}
	else:
		_snapshot = {"points": panel._curve_model().get("points", []).duplicate(true)}
	var folders := {}
	var defaults := not FileAccess.file_exists(menu_file)
	var segment: bool = panel.curve_channel.is_empty()
	for item in Settings.entries(menu_file, BUILTIN.keys() + custom.keys()):
		if not item.shown:
			continue
		var label: String = item.name
		var parent := menu
		var path := ""
		for part in item.folder.split("\\", false):
			path += "\\" + part
			if not folders.has(path):
				var child := PopupMenu.new()
				parent.add_submenu_node_item(part, child)
				child.index_pressed.connect(_choose.bind(child))
				folders[path] = child
			parent = folders[path]
		if defaults and menu.item_count == BUILTIN.size():
			menu.add_separator()
		parent.add_item(label)
		var preset: Dictionary = {"points": BUILTIN[label]} if BUILTIN.has(label) else custom[label]
		parent.set_item_metadata(parent.item_count - 1, preset)
		# 区間の曲線（取っ手2つ）には、制御点が3つ以上のプリセットは当てはめられない。
		if segment and preset.points.size() != 2:
			parent.set_item_disabled(parent.item_count - 1, true)
			parent.set_item_tooltip(parent.item_count - 1, "制御点が3つ以上のプリセットは、物全体の時間制御でだけ使えます。")
	if menu.item_count:
		menu.add_separator()
	menu.add_item("プリセットを作成")


func open_settings() -> void:
	if not is_instance_valid(settings):
		settings = Settings.new()
		panel.board.add_child(settings)
	_read()
	settings.edit(menu_file, BUILTIN.keys() + custom.keys())


func _choose(index: int, submenu: PopupMenu = null) -> void:
	var menu := submenu if submenu else get_popup()
	if _target.is_empty() or _target != _identity() or index < 0 or index >= menu.item_count or menu.is_item_separator(index):
		return
	if not submenu and index == menu.item_count - 1:
		_create()
		return
	if menu.get_item_metadata(index) == null:
		return
	var preset: Dictionary = menu.get_item_metadata(index)
	if not panel.curve_channel.is_empty():
		panel.apply_whole_points(preset.points.duplicate(true), "時間制御のプリセットを適用")
		return
	# 区間の曲線は取っ手2つなので、始点と終点だけのプリセットを当てはめる。
	var points: Array = preset.points
	if points.size() != 2:
		return
	var handles := [float(points[0][2]), float(points[0][3]), 1.0 - float(points[1][2]), 1.0 - float(points[1][3])]
	var graph: Control = panel.graph
	if graph._kind == "curve" and graph._handles == handles:
		return
	graph.set_segment("curve", handles)
	graph.edit_started.emit()
	graph.changed.emit("curve", handles.duplicate())
	graph.edit_finished.emit()


func _create() -> void:
	if not is_instance_valid(dialog):
		dialog = ConfirmationDialog.new()
		dialog.name = &"StoryCurvePresetForm"
		dialog.title = "プリセットを作成 - " + WINDOW_NAME
		dialog.dialog_hide_on_ok = false
		dialog.ok_button_text = "作成"
		dialog.cancel_button_text = "キャンセル"
		add_child(dialog)
		var column := VBoxContainer.new()
		dialog.add_child(column)
		var heading := Label.new()
		heading.text = "プリセット名"
		column.add_child(heading)
		field = LineEdit.new()
		field.placeholder_text = "プリセット名"
		column.add_child(field)
		warning = Label.new()
		warning.add_theme_color_override("font_color", Color("ffad91"))
		column.add_child(warning)
		field.text_submitted.connect(func(_value: String): _save())
		dialog.confirmed.connect(_save)
	field.clear()
	warning.text = ""
	dialog.popup_centered(Vector2i(340, 146))
	field.grab_focus()


# 作成。既定のプリセット名は使えない。作ったプリセットと同じ名前のときは上書きしてよいか聞く
# （「はい」で上書き、「いいえ」で入力の窓に戻る。パレットの作成と同じ流れ）。
func _save(overwrite := false) -> void:
	if not dialog.visible or _target.is_empty() or _target != _identity():
		return
	var label := field.text.strip_edges()
	if not _read():
		warning.text = "既存のプリセットを読み込めません。"
		return
	if label.is_empty() or _builtin(label):
		warning.text = "未使用のプリセット名を入力してください。"
		return
	# プリセット名はそのままファイル名になるので、ファイル名に使えない文字は断る。
	if not label.is_valid_filename():
		warning.text = "プリセット名に \\ / : * ? \" < > | % は使えません。"
		return
	var taken := ""
	for name: String in custom:
		# 同じ名前かどうかは大文字と小文字を区別しない（Windows ではファイル名が同じになるため）。
		if name.nocasecmp_to(label) == 0:
			taken = name
	if not taken.is_empty() and not overwrite:
		_ask_overwrite(label)
		return
	# 大文字と小文字だけ違う名前で上書きするときは、先に前のファイルを消して新しい名前で書く。
	if not taken.is_empty() and taken != label:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(folder.path_join(taken + EXTENSION)))
	if _write(label, _snapshot.points) != OK:
		warning.text = "保存できませんでした。"
		return
	custom.erase(taken)
	custom[label] = _snapshot.duplicate(true)
	dialog.hide()


func _ask_overwrite(label: String) -> void:
	if is_instance_valid(ask):
		ask.queue_free()
	ask = ConfirmationDialog.new()
	ask.name = &"StoryCurvePresetOverwrite"
	ask.title = dialog.title
	ask.dialog_text = "「%s」という名前のプリセットがあります。\n上書きしますか？" % label
	ask.ok_button_text = "はい"
	ask.cancel_button_text = "いいえ"
	ask.confirmed.connect(_save.bind(true))
	ask.canceled.connect(func():
		if is_instance_valid(dialog) and dialog.visible:
			field.grab_focus()
			field.select_all())
	dialog.add_child(ask)
	ask.popup_centered()
