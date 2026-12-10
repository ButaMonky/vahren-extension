extends RefCounted
# 同梱の見本・既定データ（プロジェクトの res:// 以下）かどうかを、パスの書き方に関係なく判定する（#1180）。
# res:// 表記、globalize_path した絶対パス、バックスラッシュ、大文字小文字、「..」を同じに扱う。
# user:// やユーザーが選んだ別フォルダーは同梱ではない。


# 区切りを / にそろえ、「.」「..」を畳む。ケース無視のときは小文字にする。
static func normalize(path: String, ignore_case: bool) -> String:
	var text := path.strip_edges().replace("\\", "/")
	var prefix := ""
	if text.begins_with("res://") or text.begins_with("user://"):
		prefix = text.substr(0, text.find("//") + 2)
		text = text.substr(prefix.length())
	elif text.length() >= 2 and text[1] == ":":
		prefix = text.substr(0, 2) + "/"
		text = text.substr(2)
	elif text.begins_with("//"):
		prefix = "//"
	elif text.begins_with("/"):
		prefix = "/"
	var parts: Array[String] = []
	for part in text.split("/", false):
		if part == ".":
			continue
		if part == "..":
			if not parts.is_empty():
				parts.pop_back()
			continue
		parts.append(part)
	var result := prefix + "/".join(parts)
	return result.to_lower() if ignore_case else result


# root は同梱フォルダーの絶対パス。path がその中（root 自身を含む）なら true。
static func is_inside(path: String, root: String, ignore_case: bool) -> bool:
	if path.is_empty() or root.is_empty():
		return false
	var p := normalize(path, ignore_case)
	var r := normalize(root, ignore_case).trim_suffix("/")
	return p == r or p.begins_with(r + "/")


# exported=true（書き出し版）では globalize_path("res://") が exe のフォルダー等を返しうるので、
# res:// 表記だけを同梱とみなし、絶対パスの判定はしない。
# 限界：シンボリックリンク経由の別名は判定しない（対象外）。
static func is_bundled(path: String, exported: bool = not OS.has_feature("editor")) -> bool:
	if path.is_empty() or path.strip_edges().begins_with("user://"):
		return false
	var text := path.strip_edges().replace("\\", "/")
	if exported:
		return text.begins_with("res://")
	var ignore_case := OS.get_name() == "Windows" or OS.get_name() == "macOS"
	var absolute := path.strip_edges()
	if text.begins_with("res://"):
		absolute = ProjectSettings.globalize_path(text)
	return is_inside(absolute, ProjectSettings.globalize_path("res://"), ignore_case)
