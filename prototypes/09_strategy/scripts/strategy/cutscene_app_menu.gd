# 上のメニューの AviUtl2 専用の項目を、Ex 用に読み替えて押せるようにする（#1563、作者決定 2026-12-22「ゲーム用に読み替えて全部押せる」）。
# ここで扱うのは「その他」の18項目と、「設定」のうち作品の保存や書き出しに関わらない6項目。
# Ex に同じ仕組みが無いものは、Ex での扱いを説明する小さな窓を出す（何も変えない）。
# ファイル・書き出し・終了（作品の保存に関わるもの）は別の部品で扱う。
extends RefCounted

const Folders := preload("cutscene_app_folders.gd")
const ScriptAssets := preload("cutscene_script_assets.gd")
const Canvas := preload("cutscene_canvas.gd")
const MediaImport := preload("cutscene_media_import.gd")
const PsdImport := preload("cutscene_psd_import.gd")
const ScriptRoot := preload("cutscene_script_root.gd")
const WEBSITE := "AviUtlのお部屋"
const WEBSITE_URL := "https://spring-fragrance.mints.ne.jp/aviutl/"
const DIALOG_NAME := &"StoryAppInfo"
const FOLDERS: Array[String] = [
	"アプリケーションデータフォルダ", "スクリプトフォルダ", "プラグインフォルダ", "図形ファイルフォルダ",
	"遷移画像ファイルフォルダ", "フォントファイルフォルダ", "エイリアスファイルフォルダ", "オブジェクトプリセットフォルダ",
	"初期値・プリセットフォルダ", "バックアップファイルフォルダ", "ログファイルフォルダ", "言語ファイルフォルダ",
]
const INFOS: Array[String] = [
	"プラグイン情報", "スクリプト情報", "言語ファイル情報", "パッケージ情報", "バージョン情報",
	"入力プラグインの設定", "バックアップ履歴の設定", "キャッシュサイズの設定", "画面の設定", "言語の設定", "プラグイン設定",
]
# 試験と、OS のフォルダやブラウザーを開く代わりに使う。空でなければ shell_open を呼ばずにここへ記録する。
static var opened: Array[String] = []
static var record_only := false


static func commands() -> Array[String]:
	var result: Array[String] = []
	result.append_array(FOLDERS)
	result.append_array(INFOS)
	result.append(WEBSITE)
	return result


static func apply(board: Control, label: String) -> void:
	if FOLDERS.has(label):
		var found := Folders.folder_for(label)
		if String(found.path).is_empty():
			show_info(board, label.trim_suffix("フォルダ"), String(found.note))
		else:
			_open(String(found.path))
	elif label == WEBSITE:
		_open(WEBSITE_URL)
	elif INFOS.has(label):
		show_info(board, label, info_text(label))


# OS のファイル窓やブラウザーで開く。試験中は記録だけにする。
static func _open(target: String) -> void:
	opened.append(target)
	if not record_only:
		OS.shell_open(target)


# 説明や一覧を、選んでコピーできる文字の窓で出す。前の窓が開いていれば閉じてから出す。
static func show_info(board: Control, caption: String, body: String) -> AcceptDialog:
	var old := board.get_node_or_null(NodePath(DIALOG_NAME))
	if old != null:
		old.free()
	var dialog := AcceptDialog.new()
	dialog.name = DIALOG_NAME
	dialog.title = caption
	dialog.ok_button_text = "閉じる"
	var text := RichTextLabel.new()
	text.name = &"Body"
	text.text = body
	text.selection_enabled = true
	text.context_menu_enabled = true
	text.custom_minimum_size = Vector2(560, 300)
	text.fit_content = false
	dialog.add_child(text)
	board.add_child(dialog)
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	dialog.popup_centered()
	return dialog


# 各項目の窓の中身。
static func info_text(label: String) -> String:
	match label:
		"プラグイン情報":
			var lines := PackedStringArray(["Ex に入っている拡張（GDExtension）："])
			var loaded := GDExtensionManager.get_loaded_extensions()
			if loaded.is_empty():
				lines.append("　（読み込まれている拡張はありません）")
			for path: String in loaded:
				lines.append("　" + path.trim_prefix("res://"))
			lines.append("")
			lines.append("AviUtl2 のプラグイン（.aui・.auo など）は使えません。足したい動きは Lua のスクリプトで作ります。")
			return "\n".join(lines)
		"スクリプト情報":
			ScriptRoot.sync()
			var lines := PackedStringArray()
			var own := ScriptAssets.root.path_join("scripts")
			for folder: String in _unique([own, ScriptAssets.BUNDLED_ROOT.path_join("scripts")]):
				lines.append(("同梱" if folder.begins_with(ScriptAssets.BUNDLED_ROOT) else "作品") + "のスクリプト（" + ProjectSettings.globalize_path(folder) + "）：")
				var names := _lua_files(folder)
				if names.is_empty():
					lines.append("　（ありません）")
				for file: String in names:
					lines.append("　" + file)
				lines.append("")
			lines.append("スクリプト制御の require で読めるのは、この .lua だけです。")
			return "\n".join(lines)
		"言語ファイル情報", "言語の設定":
			return "Ex の編集画面は日本語だけです。言語ファイルや言語の切り替えはありません。"
		"パッケージ情報":
			return "Ex には AviUtl2 のパッケージ（まとめて入れるプラグインやスクリプト）の仕組みはありません。\n作品で使うスクリプトや素材は、作品のフォルダに置きます。"
		"バージョン情報":
			var info := Engine.get_version_info()
			var app := String(ProjectSettings.get_setting("application/config/name", "Ex"))
			var version := String(ProjectSettings.get_setting("application/config/version", ""))
			return "%s%s\nカットエディター（AviUtl ExEdit2 2.1.21a の操作を手本にしています）\nGodot %s" % [
				app, ("　版 " + version) if not version.is_empty() else "", String(info.string)]
		"入力プラグインの設定":
			return "Ex は次の形式を読み込みます（設定する項目はありません）。\n\n画像：%s\nPhotoshop：%s\n音声：%s\n動画：%s\n\n動画は、そのまま再生できればそのまま使います。透過つきなど再生できない形は、読み込むときに再生できる形に変換します。" % [
				", ".join(ScriptAssets.IMAGE_EXTENSIONS), ", ".join(PsdImport.EXTENSIONS), ", ".join(Canvas.AUDIO_EXTENSIONS), ", ".join(MediaImport.INPUT_FORMATS.keys())]
		"バックアップ履歴の設定":
			return "Ex は自動のバックアップを作らないので、設定する項目はありません。\n作品のフォルダを丸ごと写しておくのが確実です。"
		"キャッシュサイズの設定":
			return "Ex は描いた絵や読み込んだ素材の覚え（キャッシュ）を自動で管理するので、大きさの設定はありません。\n素材を外で描き替えたときは「編集＞キャッシュを破棄」で読み込み直せます。"
		"画面の設定":
			return "編集画面の大きさは、窓の大きさに合わせて自動で決まります（設定する項目はありません）。\nキーの割り当ては「ショートカットキーの設定」、マウスの操作は「共通操作の設定」で変えられます。"
		"プラグイン設定":
			return "Ex には AviUtl2 のプラグインが無いので、設定する項目はありません。\n足したい動きは Lua のスクリプト（スクリプト制御）で作ります。"
	return ""


static func _unique(items: Array[String]) -> Array[String]:
	var result: Array[String] = []
	for item in items:
		if not result.has(item):
			result.append(item)
	return result


# フォルダの中の .lua を、下の階層も含めて名前順に返す（多すぎるときは途中まで）。
static func _lua_files(folder: String, prefix := "", found: Array[String] = []) -> Array[String]:
	var dir := DirAccess.open(folder)
	if dir == null or found.size() >= 200:
		return found
	var names := dir.get_files()
	names.sort()
	for file: String in names:
		if file.get_extension().to_lower() == "lua" and found.size() < 200:
			found.append(prefix + file)
	var subs := dir.get_directories()
	subs.sort()
	for sub: String in subs:
		_lua_files(folder.path_join(sub), prefix + sub + "/", found)
	return found
