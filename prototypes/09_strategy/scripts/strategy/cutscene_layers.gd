# 演出の「段（レイヤー）」の決まり。AviUtl（拡張編集）と同じく、1つの段に物を時間をずらして何個でも置ける。
# 帯の配列は段の番号順に並べ、配列の後ろ（＝下の段）ほど手前に描く。
extends RefCounted

const LAYER_MIN := 1
# 32ビット浮動小数点で1px単位を保てる範囲。目盛り33pxと最大行高48pxを含める。
const LAYER_HARD_MAX := 349524  # floor((2^24 - 33) / 48)
const SPARE_ROWS := 3  # タイムラインで、使っている段の下に空けて見せる段の数
const MIN_ROWS := SPARE_ROWS  # 表示面を埋める空き行はパネル側で補う。
# レイヤー設定（AviUtl2 のレイヤー設定ウィンドウ）。段のメディアオブジェクト全部に掛ける座標・音量・左右。
# 作品には既定と違う段だけを shot.layer_settings に {"段番号": {"x","y","volume","pan"}} で持つ。
const SETTING_DEFAULTS := {"x": 0.0, "y": 0.0, "volume": 100.0, "pan": 0.0}
const SETTING_LIMITS := {"x": Vector2(-100000.0, 100000.0), "y": Vector2(-100000.0, 100000.0),
	"volume": Vector2(0.0, 500.0), "pan": Vector2(-100.0, 100.0)}


static func layer_of(track: Dictionary) -> int:
	return int(track.get("layer", 0))


# 段を持たない古い演出は、開いただけでは書き換えない。そのあいだは「1本ずつ別の段」とみなす。
static func layered(shot: Dictionary) -> bool:
	return shot.get("tracks", []).any(func(t: Variant) -> bool: return t is Dictionary and t.has("layer"))


# 段の値が 1〜LAYER_HARD_MAX の整数か（JSON は数値を小数で返すので 2.0 も許す）。
static func valid_value(value: Variant, upper := LAYER_HARD_MAX) -> bool:
	return (value is int or (value is float and value == roundf(value))) \
			and int(value) >= LAYER_MIN and int(value) <= upper


static func of(shot: Dictionary, track: Dictionary) -> int:
	if track.has("layer"):
		return int(track.layer)
	if layered(shot):
		return 0
	return shot.get("tracks", []).find(track) + 1


# 段を持たない古い帯は、1本ずつ別の段に置く（今までの並び＝重なり順を保つ）。
# そのあと段の番号順に並べ替える。並びが変わったら true。
static func normalize(shot: Dictionary) -> bool:
	if not shot.get("tracks") is Array:
		return false
	var tracks: Array = shot.tracks
	var changed := false
	# 段が無い帯と、段の値が不正な帯（手書き JSON の 0・負・文字・上限超え）は、段を振り直す。
	var upper := LAYER_HARD_MAX
	var missing := tracks.any(func(t: Variant) -> bool: return t is Dictionary and not valid_value(t.get("layer"), upper))
	if missing and not layered(shot):
		for index in tracks.size():
			tracks[index].layer = index + 1
		changed = true
	elif missing:
		# 段のある演出に、段の無い帯が混じったとき（手で書いた JSON など）は、一番下の段へ1本ずつ足す。
		var next := 0
		for track: Dictionary in tracks:
			if valid_value(track.get("layer"), upper):
				next = maxi(next, layer_of(track))
		for track: Dictionary in tracks:
			if not valid_value(track.get("layer"), upper):
				next = mini(next + 1, upper)
				track.layer = next
		changed = true
	return sort(shot) or changed


# 段の番号で安定に並べ替える（同じ段の中は今の順を保つ）。
static func sort(shot: Dictionary) -> bool:
	var tracks: Array = shot.get("tracks", [])
	var keyed := []
	for index in tracks.size():
		keyed.append([layer_of(tracks[index]), index, tracks[index]])
	keyed.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0] if a[0] != b[0] else a[1] < b[1])
	var changed := false
	for index in keyed.size():
		if keyed[index][1] != index:
			changed = true
		tracks[index] = keyed[index][2]
	return changed


static func max_layer(shot: Dictionary) -> int:
	var result := 0
	for track: Dictionary in shot.get("tracks", []):
		result = maxi(result, of(shot, track))
	return result


# 表示行を作るときは、段のない旧形式かどうかを先に一度だけ確かめる。
static func layers_in_track_order(shot: Dictionary) -> Array[int]:
	var tracks: Array = shot.get("tracks", [])
	var explicit := layered(shot)
	var layers: Array[int] = []
	for track: Dictionary in tracks:
		layers.append(layer_of(track) if explicit else tracks.find(track) + 1)
	return layers


# 空き段にも名前が付く。JSON のキーは文字列なので読み直しても同じ番号を使う。
static func title(shot: Dictionary, layer: int) -> String:
	return shot.get("layer_names", {}).get(str(layer), "Layer%d" % layer)


static func rename(shot: Dictionary, layer: int, value: String) -> void:
	var names: Dictionary = shot.get_or_add("layer_names", {})
	var key := str(layer)
	# 自動番号と同じ文字列でも、入力した名前は段の移動に付いていく。
	if value.is_empty():
		names.erase(key)
	else:
		names[key] = value
	if names.is_empty():
		shot.erase("layer_names")


static func reserved(shot: Dictionary, layer: int) -> bool:
	return shot.has("layer_locks") and shot.layer_locks.has(str(layer))


static func last_named(shot: Dictionary) -> int:
	var last := 0
	for key: String in shot.get("layer_names", {}).keys() + shot.get("layer_locks", {}).keys() + shot.get("layer_settings", {}).keys():
		last = maxi(last, int(key))
	return last


# 段のレイヤー設定。無い項目は既定値で読む。
static func settings(shot: Dictionary, layer: int) -> Dictionary:
	var result := SETTING_DEFAULTS.duplicate()
	var stored: Variant = shot.get("layer_settings", {}).get(str(layer))
	if stored is Dictionary:
		for key: String in SETTING_DEFAULTS:
			var value: Variant = stored.get(key)
			if value is float or value is int:
				result[key] = float(value)
	return result


# 1項目を書き換える。全部が既定に戻った段は作品から消す。
static func set_setting(shot: Dictionary, layer: int, key: String, value: float) -> void:
	var limits: Vector2 = SETTING_LIMITS[key]
	var current := settings(shot, layer)
	current[key] = clampf(value, limits.x, limits.y)
	var stored: Dictionary = shot.get_or_add("layer_settings", {})
	if current == SETTING_DEFAULTS:
		stored.erase(str(layer))
	else:
		stored[str(layer)] = current
	if stored.is_empty():
		shot.erase("layer_settings")


# 段の座標のずれ（px）。カメラ制御の対象には掛けない（AviUtl2 の説明書どおり）。
static func offset(shot: Dictionary, layer: int) -> Vector2:
	if not shot.has("layer_settings"):
		return Vector2.ZERO
	var current := settings(shot, layer)
	return Vector2(current.x, current.y)


# 並べ替え、挿入、削除を帯と同じ番号変換で処理する。0 は削除。
static func remap_names(shot: Dictionary, target: Callable) -> void:
	for field in ["layer_names", "layer_locks", "layer_settings"]:
		if not shot.has(field):
			continue
		var result := {}
		for key: String in shot[field]:
			var number: int = target.call(int(key))
			if number > 0:
				result[str(number)] = shot[field][key]
		if result.is_empty():
			shot.erase(field)
		else:
			shot[field] = result


static func rows_for_last_layer(layer: int) -> int:
	return clampi(maxi(MIN_ROWS, layer + SPARE_ROWS), 1, LAYER_HARD_MAX)


static func row_count(shot: Dictionary) -> int:
	return rows_for_last_layer(maxi(max_layer(shot), last_named(shot)))


# 指定の段・時間に、ほかの帯（exclude の id を除く）が重なるか。
static func overlaps(shot: Dictionary, layer: int, start: float, end: float, exclude := []) -> bool:
	for track: Dictionary in shot.get("tracks", []):
		if of(shot, track) != layer or String(track.get("id", "")) in exclude:
			continue
		if float(track.start) < end - 0.000001 and start < float(track.end) - 0.000001:
			return true
	return false


# その時刻を含む帯の番号。無ければ -1。
static func track_at(shot: Dictionary, layer: int, at: float) -> int:
	var tracks: Array = shot.get("tracks", [])
	for index in tracks.size():
		var track: Dictionary = tracks[index]
		if of(shot, track) == layer and at >= float(track.start) and at <= float(track.end):
			return index
	return -1


# その時刻から置ける区間（次の帯の始まりまで）を返す。置けなければ空。
static func free_span(shot: Dictionary, layer: int, at: float, length: float) -> PackedFloat64Array:
	var limit := float(shot.get("duration", 0.0))
	if reserved(shot, layer) or at >= limit:
		return PackedFloat64Array()
	var end := minf(limit, at + length)
	for track: Dictionary in shot.get("tracks", []):
		if of(shot, track) != layer:
			continue
		var start := float(track.start)
		# 帯の終端は空き区間の開始として使える。
		if start <= at and at < float(track.end):
			return PackedFloat64Array()
		if start > at:
			end = minf(end, start)
	return PackedFloat64Array([at, end]) if end - at > 0.0 else PackedFloat64Array()


# 段の中身の確かめ。段は 1〜LAYER_HARD_MAX、同じ段の帯は時間が重ならず、配列は段の番号順。
static func problem(shot: Dictionary) -> String:
	var locks: Variant = shot.get("layer_locks", {})
	if not locks is Dictionary:
		return "レイヤーの鍵は段番号ごとに指定してください。"
	for key: Variant in locks:
		if not key is String or not key.is_valid_int() or not valid_value(int(key)) or str(int(key)) != key or not is_same(locks[key], true):
			return "レイヤーの鍵と段番号を確認してください。"
	var names: Variant = shot.get("layer_names", {})
	if not names is Dictionary:
		return "レイヤー名は段番号ごとに指定してください。"
	for key: Variant in names:
		if not key is String or not key.is_valid_int() or not valid_value(int(key)) or str(int(key)) != key or not names[key] is String:
			return "レイヤー名の段番号と名前を確認してください。"
	var settings_of: Variant = shot.get("layer_settings", {})
	if not settings_of is Dictionary:
		return "レイヤー設定は段番号ごとに指定してください。"
	for key: Variant in settings_of:
		if not key is String or not key.is_valid_int() or not valid_value(int(key)) or str(int(key)) != key or not settings_of[key] is Dictionary:
			return "レイヤー設定の段番号を確認してください。"
		for field: Variant in settings_of[key]:
			var value: Variant = settings_of[key][field]
			if not SETTING_LIMITS.has(field) or not (value is float or value is int) or not is_finite(float(value)) \
					or float(value) < SETTING_LIMITS[field].x or float(value) > SETTING_LIMITS[field].y:
				return "段%sのレイヤー設定の値を確認してください。" % key
	var tracks: Array = shot.get("tracks", [])
	if not tracks.any(func(t: Variant) -> bool: return t is Dictionary and t.has("layer")):
		return ""
	var previous := 0
	var spans := {}
	for track: Variant in tracks:
		if not track is Dictionary:
			continue
		if not track.has("layer"):
			continue  # 段の無い帯は配列の順のまま描く（エディターで開くと一番下の段に置き直す）
		var value: Variant = track.get("layer")
		if not valid_value(value):
			return "帯「%s」の段は %d〜%d の整数で指定してください。" % [track.get("id", ""), LAYER_MIN, LAYER_HARD_MAX]
		var layer := int(value)
		if reserved(shot, layer):
			return "鍵のかかった空き段に帯を置けません。"
		if layer < previous:
			return "帯は段の番号の順に並べてください。"
		previous = layer
		for span: Array in spans.get(layer, []):
			if float(track.get("start", 0.0)) < span[1] - 0.000001 and span[0] < float(track.get("end", 0.0)) - 0.000001:
				return "段%dで帯「%s」と「%s」の時間が重なっています。" % [layer, span[2], track.get("id", "")]
		var list: Array = spans.get(layer, [])
		list.append([float(track.get("start", 0.0)), float(track.get("end", 0.0)), track.get("id", "")])
		spans[layer] = list
	return ""


# 段 from 以降を1段ずつ後ろへずらしても、最後の段を超えないか。
static func can_shift_down(shot: Dictionary, from: int) -> bool:
	var last := last_named(shot)
	var upper := LAYER_HARD_MAX
	if last >= from and last >= upper:
		return false
	for track: Dictionary in shot.get("tracks", []):
		if of(shot, track) >= from and of(shot, track) >= upper:
			return false
	return true


# 重ならずに置ける、一番手前（番号の大きい）の空き段。無ければ 0。
static func free_layer(shot: Dictionary, start: float, end: float) -> int:
	# 次の段が予約済みなら直下の空きまで進み、実際の上限でのみ上へ探す。
	var last := max_layer(shot)
	for layer in range(last + 1, LAYER_HARD_MAX + 1):
		if not reserved(shot, layer):
			return layer
	for layer in range(last, LAYER_MIN - 1, -1):
		if not reserved(shot, layer) and not overlaps(shot, layer, start, end):
			return layer
	return 0


# 段 from 以降を amount だけずらす（段の挿入・削除用）。
static func shift_from(shot: Dictionary, from: int, amount: int) -> void:
	remap_names(shot, func(layer: int) -> int:
		if layer >= from:
			return layer + amount
		return 0 if layer >= from + amount else layer)
	var upper := LAYER_HARD_MAX
	for track: Dictionary in shot.get("tracks", []):
		if of(shot, track) >= from:
			track.layer = clampi(of(shot, track) + amount, LAYER_MIN, upper)


# 2つの段の中身を入れ替える。
static func swap(shot: Dictionary, a: int, b: int) -> void:
	remap_names(shot, func(layer: int) -> int: return b if layer == a else a if layer == b else layer)
	for track: Dictionary in shot.get("tracks", []):
		if of(shot, track) == a:
			track.layer = b
		elif of(shot, track) == b:
			track.layer = a
	sort(shot)
