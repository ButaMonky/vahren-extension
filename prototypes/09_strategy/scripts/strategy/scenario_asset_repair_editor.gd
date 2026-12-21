# 欠けた演出素材の使用箇所と元の参照を表示する。
# ファイル選びとエラー表示を受け持ち、作品の変更は呼び出し元に任せる。
extends AcceptDialog

const Assets := preload("scenario_assets.gd")
const Canvas := preload("cutscene_canvas.gd")
const CONTENT_WIDTH := 560.0
const FILTERS := {
	"image": ["*.png ; PNG画像"],
	"frame_png": ["*.png ; PNG画像"],
	Assets.EMBEDDED_PARTICLE_PNG: ["*.png ; PNG画像"],
	"gpu_font": ["*.ttf, *.otf, *.ttc ; 書体"],
	"video": ["*.ogv, *.mp4, *.webm, *.mov, *.mkv, *.avi, *.wmv, *.m4v, *.mpg, *.mpeg, *.ts ; 動画"],
	"rig": ["*.json ; 動きの定義"],
}

var issue: Dictionary = {}
# (path: String, replace_all: bool) -> String。成功時は空文字。
var apply_replacement: Callable

var _replace_all: CheckButton
var _error: Label


# 使用箇所の表示を先に作り、差し替えできる種類だけに選択ボタンを出す。
func _ready() -> void:
	title = "演出素材の修復"
	ok_button_text = "閉じる"
	confirmed.connect(queue_free)
	canceled.connect(queue_free)
	var layout := VBoxContainer.new()
	layout.custom_minimum_size.x = CONTENT_WIDTH
	layout.add_theme_constant_override("separation", 8)
	add_child(layout)
	_add_text(layout, "使用箇所　" + String(issue.get("label", "")))
	_add_text(layout, "保存されていた参照　" + String(issue.get("original_path", issue.get("path", ""))))
	if issue.get("route") == "repair_embedded":
		var map_path := String(issue.get("map_path", ""))
		if not map_path.is_empty():
			_add_text(layout, "戦場ファイル　" + map_path)
		if not issue.has("map_revision"):
			_add_text(layout, "この演出は戦場に埋め込まれています。マップエディターで該当の戦場を開き、上記のギミックと帯を確認してください。")
			return
		_add_text(layout, "修復した戦場を別に作り、選んだ拠点で使います。")
	var kind := String(issue.get("kind", ""))
	if kind == Assets.EMBEDDED_PARTICLE_PNG and issue.get("track_locked", false):
		_add_text(layout, "鍵がかかっている帯の画像は差し替えられません。")
		return
	if (kind != "audio" and not FILTERS.has(kind)) or not apply_replacement.is_valid():
		_add_text(layout, "元の設定画面で使用箇所を確認してください。")
		return
	_replace_all = CheckButton.new()
	_replace_all.name = "RepairAssetAll"
	_replace_all.text = "同じ戦場への指定をまとめて修復版へ切り替える" if issue.has("map_revision") \
		else "同じ参照をまとめて置き換える"
	layout.add_child(_replace_all)
	var replace := Button.new()
	replace.name = "RepairAssetReplace"
	replace.text = "素材を選び直す…"
	replace.pressed.connect(_choose_replacement.bind(kind))
	layout.add_child(replace)
	_error = _add_text(layout, "")
	_error.name = "RepairAssetError"


# 長い使用箇所やパスを、窓の幅に沿って折り返す。
func _add_text(layout: VBoxContainer, message: String) -> Label:
	var label := Label.new()
	label.custom_minimum_size.x = CONTENT_WIDTH
	label.size.x = CONTENT_WIDTH
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.text = message
	layout.add_child(label)
	return label


# 元の素材のフォルダーを開ける場合は、そこから同種の代替を探せる。
func _choose_replacement(kind: String) -> void:
	var dialog := FileDialog.new()
	dialog.title = "差し替える素材を選ぶ"
	dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	dialog.access = FileDialog.ACCESS_FILESYSTEM
	if kind == "audio":
		dialog.filters = PackedStringArray([Canvas.audio_file_filter()])
	elif Assets.supports_cutscene_images(issue):
		var patterns := PackedStringArray()
		for extension in Canvas.IMAGE_EXTENSIONS:
			patterns.append("*." + extension)
		dialog.add_filter(",".join(patterns), "画像")
	else:
		dialog.filters = PackedStringArray(FILTERS[kind])
	var folder := ProjectSettings.globalize_path(String(issue.get("path", "")).get_base_dir())
	if DirAccess.dir_exists_absolute(folder):
		dialog.current_dir = folder
	dialog.file_selected.connect(_replace.bind(dialog))
	dialog.canceled.connect(dialog.queue_free)
	add_child(dialog)
	dialog.popup_centered_ratio(0.65)


# 選択窓を先に閉じ、失敗時は修復画面を残して理由を表示する。
func _replace(path: String, dialog: FileDialog) -> void:
	dialog.hide()
	dialog.queue_free()
	var problem: String = apply_replacement.call(path, _replace_all.button_pressed)
	if not problem.is_empty():
		_error.text = problem
		return
	hide()
	queue_free()
