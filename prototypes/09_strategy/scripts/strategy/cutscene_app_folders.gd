# AviUtl2 の「アプリケーションデータ」の12のフォルダを、Ex の置き場所に読み替える（#1563、作者決定 2026-12-22「ゲーム用に読み替えて全部押せる」）。
# 上のメニュー「その他＞アプリケーションデータ」と、メディアエクスプローラーの右クリックが同じ表を使う。
# Ex に同じ仕組みが無いフォルダは path を空にして、代わりに説明（note）を返す。
extends RefCounted

const ScriptAssets := preload("cutscene_script_assets.gd")
const ScriptRoot := preload("cutscene_script_root.gd")
const Alias := preload("cutscene_alias.gd")
const ParticlePresets := preload("cutscene_particle_presets.gd")


# 名前（「〜フォルダ」は付けても付けなくてもよい）から {path, note} を返す。path は OS の実際の場所。
static func folder_for(label: String) -> Dictionary:
	var name := label.trim_suffix("フォルダ")
	match name:
		"アプリケーションデータ", "初期値・プリセット":
			# 編集画面の設定・初期値の .cfg は、データフォルダ（user://）の直下に置いている。
			return _real("user://")
		"スクリプト":
			# require などが読む、いま開いている作品の scripts フォルダ。制作中は作品の切り替えに合わせて読み直す。
			ScriptRoot.sync()
			return _real(ScriptAssets.root.path_join("scripts"))
		"プラグイン":
			return _real("res://addons", "Ex の拡張（GDExtension）は、ゲーム本体と一緒に入っています。改造用の部品は Lua のスクリプトで足します。")
		"フォントファイル":
			# 文字の物は OS に入っている書体を使う。
			var fonts := ""
			if OS.get_name() == "Windows":
				fonts = OS.get_environment("WINDIR").path_join("Fonts")
			elif OS.get_name() == "macOS":
				fonts = "/Library/Fonts"
			else:
				fonts = "/usr/share/fonts"
			return {"path": fonts, "note": ""}
		"エイリアスファイル":
			return _real(Alias.directory)
		"オブジェクトプリセット":
			return _real(ParticlePresets.DIRECTORY)
		"ログファイル":
			# Godot が書くログ（user://logs/godot.log）の場所。
			return _real("user://logs")
		"図形ファイル":
			return {"path": "", "note": "Ex の図形は組み込みです。図形の画像ファイルを足す仕組みはありません。\n好きな形を使うときは、画像ファイルの物を置いてください。"}
		"遷移画像ファイル":
			return {"path": "", "note": "Ex には遷移画像ファイルのフォルダはありません。\n場面の切り替えに使う画像は、作品のフォルダに置いて指定してください。"}
		"バックアップファイル":
			return {"path": "", "note": "Ex は自動のバックアップを作りません。\n作品はファイルとして保存されるので、作品のフォルダを丸ごと写しておくのが確実です。"}
		"言語ファイル":
			return {"path": "", "note": "Ex の編集画面は日本語だけです。言語ファイルはありません。"}
	return {"path": "", "note": "このフォルダは Ex にはありません。"}


# res:// や user:// を OS の場所に直す。user:// の中なら無いときに作る。
static func _real(path: String, missing_note := "") -> Dictionary:
	if path.begins_with("user://"):
		DirAccess.make_dir_recursive_absolute(path)
	var real := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(real):
		return {"path": "", "note": missing_note if not missing_note.is_empty() else "フォルダがまだありません：" + real}
	return {"path": real, "note": ""}
