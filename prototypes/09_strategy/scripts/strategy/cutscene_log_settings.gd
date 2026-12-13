# ログの設定画面と、その保存・読み込み。
# AviUtl2 のログの設定と同じ5項目を持つ。保存先は user:// の設定ファイル（ConfigFile）。
# ログ表示の窓に効くのは「表示するレベル」と「行数の上限」の2つ。
# 「デバッガーに送るレベル」は Godot の出力（print）に流す行の絞り込みに使う。
# 「ファイルに残すレベル」と「ファイルの数の上限」は Godot の標準ログに任せるため、値を保存するだけにする。
extends ConfirmationDialog

# レベルの並び。左ほど細かい。NONE は「何も出さない」。
const LEVELS := ["NONE", "VERBOSE", "INFO", "WARN", "ERROR"]
const SECTION := "Logger"
# 項目名 → 既定値。範囲は下の LIMITS。
const DEFAULTS := {
	"ViewLogLevel": "INFO",
	"FileLogLevel": "ERROR",
	"DebuggerLogLevel": "NONE",
	"MaxViewLine": 200,
	"MaxFileNum": 5,
}
const LIMITS := {"MaxViewLine": Vector2i(1, 10000), "MaxFileNum": Vector2i(1, 100)}
# 画面に出す欄の名前（自分の言葉で書いた説明）。
const CAPTIONS := {
	"ViewLogLevel": "ログ表示に出すレベル",
	"FileLogLevel": "ファイルに残すレベル",
	"DebuggerLogLevel": "デバッガーに送るレベル",
	"MaxViewLine": "ログ表示の行数の上限",
	"MaxFileNum": "ログファイルの数の上限",
}
# 試験で一時的な場所へ切り替えられるよう、保存先を変数にする。
static var path := "user://cutscene_log.cfg"

signal saved(values: Dictionary)

var fields := {}


# 保存済みの値を読む。壊れた値や範囲外の値は既定値か範囲内に直す。
static func load_values() -> Dictionary:
	var values := DEFAULTS.duplicate()
	var config := ConfigFile.new()
	if not FileAccess.file_exists(path) or config.load(path) != OK:
		return values
	for key: String in DEFAULTS:
		var value: Variant = config.get_value(SECTION, key, DEFAULTS[key])
		values[key] = _clean(key, value)
	return values


# 値を整えてから保存する。
static func save_values(values: Dictionary) -> Error:
	var config := ConfigFile.new()
	for key: String in DEFAULTS:
		config.set_value(SECTION, key, _clean(key, values.get(key, DEFAULTS[key])))
	return config.save(path)


static func _clean(key: String, value: Variant) -> Variant:
	if LIMITS.has(key):
		var limit: Vector2i = LIMITS[key]
		if not (value is int or value is float):
			return DEFAULTS[key]
		return clampi(int(value), limit.x, limit.y)
	return value if value is String and LEVELS.has(value) else DEFAULTS[key]


# 窓に出してよいレベルか。種類（6色）をレベル（5段）に当てはめて比べる。
# スクリプト・プラグインの行は INFO と同じ扱いにする（実機は未確認）。
static func passes(kind: String, threshold: String) -> bool:
	if threshold == "NONE" or not LEVELS.has(threshold):
		return false
	var rank: int = {"verbose": 1, "info": 2, "script": 2, "plugin": 2, "warn": 3, "error": 4}.get(kind, 2)
	return rank >= LEVELS.find(threshold)


func _init() -> void:
	name = &"StoryLogSettings"
	title = "ログの設定"
	ok_button_text = "決定"
	cancel_button_text = "キャンセル"
	confirmed.connect(_save)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	add_child(grid)
	for key: String in DEFAULTS:
		var caption := Label.new()
		caption.text = CAPTIONS[key]
		grid.add_child(caption)
		var field: Control
		if LIMITS.has(key):
			var number := SpinBox.new()
			number.min_value = LIMITS[key].x
			number.max_value = LIMITS[key].y
			number.step = 1
			number.rounded = true
			field = number
		else:
			var choice := OptionButton.new()
			for level: String in LEVELS:
				choice.add_item(level)
			field = choice
		field.custom_minimum_size.x = 140
		field.accessibility_name = CAPTIONS[key]
		grid.add_child(field)
		fields[key] = field
	var note := Label.new()
	note.text = "ファイルへの記録は Godot の標準ログが受け持ちます。\nファイルの2項目は値を残すだけで、今は使いません。"
	note.add_theme_font_size_override("font_size", 13)
	note.add_theme_color_override("font_color", Color("b0b0b0"))
	grid.add_child(Control.new())
	grid.add_child(note)


# 保存済みの値を欄に入れて開く。
func edit() -> void:
	show_values(load_values())
	popup_centered(Vector2i(420, 0))


func show_values(values: Dictionary) -> void:
	for key: String in fields:
		var field: Control = fields[key]
		if field is SpinBox:
			(field as SpinBox).set_value_no_signal(values[key])
		else:
			(field as OptionButton).select(LEVELS.find(values[key]))


# 欄の今の値。
func current_values() -> Dictionary:
	var values := {}
	for key: String in fields:
		var field: Control = fields[key]
		if field is SpinBox:
			values[key] = int((field as SpinBox).value)
		else:
			values[key] = LEVELS[maxi(0, (field as OptionButton).selected)]
	return values


func _save() -> void:
	var values := current_values()
	save_values(values)
	saved.emit(load_values())
