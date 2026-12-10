# VPD（MMD のポーズのファイル）を読む。文字は Shift_JIS（UTF-8 のファイルも読める）。
#   Vocaloid Pose Data file
#   モデル名.osm;
#   2;                     // 骨の数
#   Bone0{センター
#     0.000,1.000,0.000;   // 移動（MMD の単位）
#     0.000,0.000,0.000,1.000;  // 回転（四元数 x,y,z,w）
#   }
#   Morph0{あ
#     0.500;
#   }
# 結果：{"model": 名前, "bones": {名前: [移動 Vector3, 回転 Quaternion]}, "morphs": {名前: 重み}}（座標は MMD のまま）。
extends RefCounted

const Reader := preload("res://scripts/strategy/mmd/mmd_reader.gd")


static func load_file(path: String) -> Dictionary:
	var bytes := FileAccess.get_file_as_bytes(path)
	if bytes.is_empty():
		return {"problem": "ファイルを開けません：%s" % path}
	return parse(bytes)


static func _is_utf8(bytes: PackedByteArray) -> bool:
	var i := 0
	while i < bytes.size():
		var c := bytes[i]
		var extra := 0
		if c < 0x80:
			extra = 0
		elif c >= 0xC2 and c <= 0xDF:
			extra = 1
		elif c >= 0xE0 and c <= 0xEF:
			extra = 2
		elif c >= 0xF0 and c <= 0xF4:
			extra = 3
		else:
			return false
		for k in extra:
			i += 1
			if i >= bytes.size() or bytes[i] & 0xC0 != 0x80:
				return false
		i += 1
	return true


static func parse(bytes: PackedByteArray) -> Dictionary:
	# ふつうは Shift_JIS。正しい UTF-8 のときだけ UTF-8 として読む（確かめずに読むと文字化けと警告が出る）。
	var text := bytes.get_string_from_utf8() if _is_utf8(bytes) else Reader.decode_sjis(bytes)
	if not text.strip_edges().begins_with("Vocaloid Pose Data file"):
		return {"problem": "VPD ではないファイルです。"}
	# 「//」から行の終わりまでは書き込み（説明）なので消す。
	var lines := PackedStringArray()
	for line in text.replace("\r", "").split("\n"):
		var at := line.find("//")
		lines.append((line.substr(0, at) if at >= 0 else line).strip_edges())
	var body := " ".join(lines)
	var result := {"model": "", "bones": {}, "morphs": {}}
	var first := body.find(";")
	if first > 0:
		result.model = body.substr(0, first).replace("Vocaloid Pose Data file", "").strip_edges().trim_suffix(".osm")
	var at := 0
	while true:
		var open := body.find("{", at)
		if open < 0:
			break
		var close := body.find("}", open)
		if close < 0:
			return {"problem": "VPD の { } が閉じていません。"}
		var head := body.substr(0, open)
		var label_start := maxi(head.rfind("Bone"), head.rfind("Morph"))
		var kind := "Morph" if head.rfind("Morph") > head.rfind("Bone") else "Bone"
		var inner := body.substr(open + 1, close - open - 1).strip_edges()
		var parts := inner.split(";", false)
		var name_and_first := parts[0].strip_edges() if parts.size() > 0 else ""
		# 名前と最初の値は空白で区切られている（1 行目が名前）。
		var name_end := name_and_first.find(" ")
		var label := name_and_first if name_end < 0 else name_and_first.substr(0, name_end)
		var values := PackedStringArray()
		if name_end >= 0:
			values.append(name_and_first.substr(name_end + 1).strip_edges())
		for k in range(1, parts.size()):
			if parts[k].strip_edges() != "":
				values.append(parts[k].strip_edges())
		if kind == "Bone" and values.size() >= 2:
			var t := values[0].split(",")
			var q := values[1].split(",")
			if t.size() >= 3 and q.size() >= 4:
				result.bones[label] = [Vector3(t[0].to_float(), t[1].to_float(), t[2].to_float()),
					Quaternion(q[0].to_float(), q[1].to_float(), q[2].to_float(), q[3].to_float())]
		elif kind == "Morph" and values.size() >= 1:
			result.morphs[label] = values[0].to_float()
		at = close + 1
		if label_start < 0:
			continue
	return result
