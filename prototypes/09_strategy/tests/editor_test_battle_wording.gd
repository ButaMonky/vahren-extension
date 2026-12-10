# #839：画面に出る文字に「試戦」という略語（誤記）が残っていないかを確かめる。
# 正しい呼び方は「試験戦闘」。コメント（# の後ろ）は対象にしない。
extends SceneTree

var passed := 0
var failed := 0


func _initialize() -> void:
	var found: Array[String] = []
	_scan("res://scripts", found)
	_check(found.is_empty(), "画面に出る文字に「試戦」がない" + ("" if found.is_empty() else "：" + ", ".join(found)))
	var text := FileAccess.get_file_as_string("res://scripts/editor/test_battle_setup.gd")
	_check(text.contains("試験戦闘にだけ使う編成です（地図には保存されません）"), "編成の窓の説明が正しい呼び方で、保存されないことも書いてある")
	_check(text.contains("試験戦闘にだけ使う部隊を増やします"), "部隊を足すボタンの説明も正しい呼び方")
	print("passed %d failed %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _scan(dir_path: String, found: Array[String]) -> void:
	for sub in DirAccess.get_directories_at(dir_path):
		_scan(dir_path.path_join(sub), found)
	for file_name in DirAccess.get_files_at(dir_path):
		if not file_name.ends_with(".gd"):
			continue
		var path := dir_path.path_join(file_name)
		var lines := FileAccess.get_file_as_string(path).split("\n")
		for i in lines.size():
			var code := _without_comment(lines[i])
			if _quoted_parts(code).any(func(part: String) -> bool: return part.contains("試戦")):
				found.append("%s:%d" % [path.get_file(), i + 1])


# 文字列の外にある # から後ろを落とす。
func _without_comment(line: String) -> String:
	var quote := ""
	for i in line.length():
		var c := line[i]
		if quote.is_empty():
			if c == "#":
				return line.substr(0, i)
			if c == "\"" or c == "'":
				quote = c
		elif c == quote and (i == 0 or line[i - 1] != "\\"):
			quote = ""
	return line


func _quoted_parts(code: String) -> Array:
	var parts := []
	var quote := ""
	var start := 0
	for i in code.length():
		var c := code[i]
		if quote.is_empty():
			if c == "\"" or c == "'":
				quote = c
				start = i + 1
		elif c == quote and code[i - 1] != "\\":
			parts.append(code.substr(start, i - start))
			quote = ""
	return parts


func _check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
		print("  ok  ", label)
	else:
		failed += 1
		print("  NG  ", label)
	return ok
