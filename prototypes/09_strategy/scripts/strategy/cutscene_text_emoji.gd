# テキストの制御文字 <&絵文字名> の絵（AviUtl2 の「絵文字の表示」）。
# AviUtl2 はアプリケーションデータのフォントフォルダ（と一つ下のフォルダ）の svg・png・bmp を、ファイル名の拡張子を除いた部分で登録する。
# Ex ではゲームと一緒に配る作品のフォルダの fonts（書体ファイルを置く所と同じ）と一つ下のフォルダを見る（作者に代わり決定 2026-12-27、#1563）。
# 作品のフォルダに無い名前は、同梱のデータの fonts を見る。同じ名前が複数あるときは、作品→同梱、浅いフォルダ→深いフォルダ、名前順で最初の一つ。
# 絵は文字の大きさを高さにして、縦横の比を保って描く。文字と同じく字間・横スケールが掛かる。
extends RefCounted

const ASSETS_PATH := "res://scripts/strategy/cutscene_script_assets.gd"
const FOLDER := "fonts"
const EXTENSIONS := ["svg", "png", "bmp"]
# 制作中に絵を足しても読み直すよう、名前の表は少し経ったら作り直す（毎フレームは調べない）。
const RESCAN_MSEC := 1000

static var _names := {}
static var _scanned_root := ""
static var _scanned_at := -RESCAN_MSEC


# 作品のフォルダを知る部品は、絵文字の印を使うときだけ読む（テキストを描くだけで重い部品と、その中の覚えた物を抱えないように）。
static func _assets() -> Script:
	return load(ASSETS_PATH)


# 絵文字名から絵のファイルの場所。無ければ空。
static func path_of(name: String) -> String:
	if name.is_empty():
		return ""
	var now := Time.get_ticks_msec()
	var root: String = _assets().root
	if _scanned_root != root or now - _scanned_at >= RESCAN_MSEC:
		_scan(root)
		_scanned_root = root
		_scanned_at = now
	return String(_names.get(name, ""))


# 絵の縦横の比（横÷縦）。読めなければ 0。
static func aspect(path: String) -> float:
	if path.is_empty():
		return 0.0
	var size: Vector2i = _assets().image_size(path)
	return float(size.x) / float(size.y) if size.x > 0 and size.y > 0 else 0.0


# 登録されている絵文字名の一覧（入力補助などに使う）。
static func names() -> Array:
	path_of("_")
	var result := _names.keys()
	result.sort()
	return result


static func _scan(root: String) -> void:
	_names.clear()
	var bundled: String = _assets().BUNDLED_ROOT
	var roots: Array[String] = [root]
	if root != bundled:
		roots.append(bundled)
	for place: String in roots:
		var folder := place.path_join(FOLDER)
		if not DirAccess.dir_exists_absolute(folder):
			continue
		_add(folder)
		var inner := Array(DirAccess.get_directories_at(folder))
		inner.sort()
		for child: String in inner:
			_add(folder.path_join(child))


static func _add(folder: String) -> void:
	var files := Array(DirAccess.get_files_at(folder))
	files.sort()
	for file: String in files:
		# 書き出したゲームでは取り込み済みの絵が .import・.remap の名前で並ぶ。
		var name := file.trim_suffix(".import").trim_suffix(".remap")
		if name.get_extension().to_lower() not in EXTENSIONS:
			continue
		var base := name.get_basename()
		if not base.is_empty() and not _names.has(base):
			_names[base] = folder.path_join(name)
