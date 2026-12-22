# スクリプト制御の require（#2673 段階6a）：部品の名前を確かめて、文字を読んで返す。Lua はファイルに触らず、この関数に聞く。
# 読めるのは作品のフォルダの scripts/（無ければ同梱の res://data/strategy/scripts/）の .lua だけ。
# 翻訳して動かすのは cutscene_script_control.gd の Lua 側（数・大きさ・深さ・循環の確かめもそちら）。
extends RefCounted

const Assets := preload("cutscene_script_assets.gd")

# 1つの部品の大きさの上限（バイト）と、名前の長さの上限（文字）。
const FILE_LIMIT := 64 * 1024
const NAME_LIMIT := 128

# obj.module のログは物ごとに1回。
static var _module_logged := {}


# 返す形：{source, key（場所と中身のハッシュ。翻訳の記憶の鍵）, size（バイト）} か {problem}。
# Lua に渡すので鍵は文字（String）で書く。
static func read(name: String) -> Dictionary:
	var path := path_of(name)
	if path.is_empty():
		return {"problem": "require の名前が使えません：" + name.left(NAME_LIMIT)}
	var resolved := Assets.resolve(path, ["lua"])
	if resolved.is_empty():
		return {"problem": "require の名前が使えません：" + name}
	var file := FileAccess.open(resolved, FileAccess.READ) if FileAccess.file_exists(resolved) else null
	if file == null:
		return {"problem": "require の部品がありません：" + path}
	if file.get_length() > FILE_LIMIT:
		file.close()
		return {"problem": "require の部品が大きすぎます（64 KiB まで）：" + path}
	var bytes := file.get_buffer(file.get_length())
	file.close()
	# 文字のソースだけを読む（バイトコードは先頭が 0x1b、中に 0 がある）。
	if bytes.find(0) >= 0 or (not bytes.is_empty() and bytes[0] == 27):
		return {"problem": "require はバイトコードを読みません：" + path}
	var size := bytes.size()
	# UTF-8 の先頭の印（BOM）は外す。
	if size >= 3 and bytes[0] == 0xEF and bytes[1] == 0xBB and bytes[2] == 0xBF:
		bytes = bytes.slice(3)
	var source := bytes.get_string_from_utf8()
	return {"source": source, "key": "%s|%s" % [resolved, source.md5_text()], "size": size}


# 部品の名前 → 作品のフォルダからの相対の場所。使えない名前は空。
static func path_of(name: String) -> String:
	if name.is_empty() or name.length() > NAME_LIMIT:
		return ""
	for i in name.length():
		var code := name.unicode_at(i)
		if code < 32 or code == 127:
			return ""
	if name.contains("/") or name.contains("\\") or name.contains(":"):
		return ""
	var parts := name.split(".")
	for part: String in parts:
		if part.is_empty():
			return ""
	return "scripts/%s.lua" % "/".join(parts)


# obj.module（DLL の部品）は作らない。呼んだことを物ごとに1回だけログに出す。
static func module_missing(key: String, name: String) -> void:
	var at := key if not key.is_empty() else name
	if _module_logged.has(at) or _module_logged.size() >= 256:
		return
	_module_logged[at] = true
	print("[スクリプト制御] obj.module は使えません（nil を返します）：", name.left(NAME_LIMIT))
