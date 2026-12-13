# 参照式（#1563）：数値の項目に式を付け、毎コマその答えを項目の値にする。
# 帯の "ref_expr" に {項目のID: 式} の形で持つ。例 {"x": "above.X + 100"}。
# 編集画面の下見とゲームの再生は、どちらも cutscene_sample.gd の sample() からここを通るので同じ値になる。
#
# 式で使える名前（AviUtl2 の参照式に合わせる）
#   X・拡大率 など          同じ物の別の項目（項目名か項目のID）
#   $                       自分の項目（式を付ける前の値）
#   above / under           今の時刻に出ている、いちばん近い上の段／下の段の物（above2・under2 … は2つ目以降）
#   layer3                  3段目の物。段に名前を付けていれば、その名前でも書ける
#   above.X・layer3.$       別の物の項目。$ は自分と同じ項目
#   @max(X, 0) など         関数は先頭に @（cutscene_calc.gd の FUNCTIONS）
# 【未確認】参照先が無い・循環しているときの AviUtl2 の扱いは実機で未確認。
#   ここでは、答えが出ないときは式を付ける前の値のままにし、循環した先は式を付ける前の値を使う。
# 【未確認】AviUtl2 の「エフェクト名.項目名」のエフェクト名。このゲームの物は効果の段を持たないので、
#   別の物を指す「layer3.エフェクト名.項目名」では最後の部分だけを項目名として読み、間は読み飛ばす。
#   同じ物の項目は名前だけで書く（「エフェクト名.項目名」は無効な項目）。
extends RefCounted

const Calc := preload("cutscene_calc.gd")
const Cuts := preload("cutscene_sample.gd")
const Layers := preload("cutscene_layers.gd")
const Motion := preload("cutscene_motion.gd")

const FIELD := "ref_expr"
# 設定欄の項目名（cutscene_editor.gd の _row_title と同じ名前）。
const NAMES := {"X": "x", "Y": "y", "Z": "z", "拡大率": "scale", "Z軸回転": "rotation", "不透明度": "opacity"}
# 循環しない参照でも、たどる物の数には上限を置く。
const MAX_DEPTH := 16


# 帯の式を、その時刻の姿（pose）に書き込む。at は場面の先頭からの時刻。
static func apply(shot: Dictionary, track: Dictionary, pose: Dictionary, at: float, clock := {}) -> void:
	var formulas: Variant = track.get(FIELD)
	if not formulas is Dictionary or formulas.is_empty():
		return
	var context := {"shot": shot, "at": at, "clock": clock, "visiting": {}, "poses": {}, "present": null}
	_apply(track, pose, context)


static func _apply(track: Dictionary, pose: Dictionary, context: Dictionary) -> void:
	context.visiting[track.id] = true
	var keyed := pose.duplicate()
	var done := {}
	for prop: Variant in track[FIELD]:
		_own_value(track, pose, keyed, String(prop), context, done, {})
	context.visiting.erase(track.id)


# 同じ物の項目の値。式があれば先に計算する（同じ物の中で循環したら式を付ける前の値）。
static func _own_value(track: Dictionary, pose: Dictionary, keyed: Dictionary, prop: String,
		context: Dictionary, done: Dictionary, stack: Dictionary) -> Variant:
	if done.has(prop):
		return pose.get(prop)
	var formulas: Dictionary = track[FIELD]
	if not formulas.has(prop) or stack.has(prop) or not _numeric(keyed.get(prop)):
		return keyed.get(prop)
	stack[prop] = true
	var resolver := func(name: String) -> Variant:
		return _resolve(track, pose, keyed, prop, name, context, done, stack)
	var result := Calc.evaluate(String(formulas[prop]), resolver)
	if result.ok:
		pose[prop] = result.value
	done[prop] = true
	stack.erase(prop)
	return pose.get(prop)


# 式の中の名前を数にする。わからない名前は null（Calc が「無効な項目」にする）。
static func _resolve(track: Dictionary, pose: Dictionary, keyed: Dictionary, prop: String, name: String,
		context: Dictionary, done: Dictionary, stack: Dictionary) -> Variant:
	if name == "$":
		return keyed.get(prop)
	var parts := name.split(".")
	var target := _target(track, parts[0], context)
	if target.is_empty():
		var own := channel_of(track, name) if parts.size() == 1 else ""
		if own.is_empty():
			return null
		if own == prop:
			return keyed.get(own)
		var value: Variant = _own_value(track, pose, keyed, own, context, done, stack)
		return value if _numeric(value) else null
	if parts.size() < 2:
		return null
	var other: Dictionary = target.track
	var item := parts[parts.size() - 1]
	var channel := prop if item == "$" else channel_of(other, item)
	var values := _pose_of(other, context)
	var found: Variant = values.get(channel)
	return found if not channel.is_empty() and _numeric(found) else null


# above・under・layerN・段の名前なら、その物を返す。物の名前でなければ空。
# 指していても今の時刻に物が無ければ {"track": {}}（式は失敗する）。
static func _target(track: Dictionary, word: String, context: Dictionary) -> Dictionary:
	var shot: Dictionary = context.shot
	var layer := -1
	if word.begins_with("above") or word.begins_with("under"):
		var count_text := word.substr(5)
		if count_text.is_empty() or (count_text.is_valid_int() and int(count_text) >= 1):
			var count := 1 if count_text.is_empty() else int(count_text)
			return {"track": _neighbor(track, word.begins_with("above"), count, context)}
	if word.begins_with("layer") and word.substr(5).is_valid_int():
		layer = int(word.substr(5))
	else:
		for key: Variant in shot.get("layer_names", {}):
			if shot.layer_names[key] == word:
				layer = int(key)
				break
	if layer < 0:
		return {}
	return {"track": _present(context).get(layer, {})}


# 今の時刻に出ている物を段ごとに1つ（同じ段に重なっていれば先の物）。
static func _present(context: Dictionary) -> Dictionary:
	if context.present != null:
		return context.present
	var shot: Dictionary = context.shot
	var at: float = context.at
	var duration := float(shot.get("duration", 0.0))
	var found := {}
	for other: Dictionary in shot.get("tracks", []):
		var start := float(other.start)
		var end := float(other.end)
		if at >= start and (at < end or (at == end and end >= duration)):
			var layer := Layers.of(shot, other)
			if not found.has(layer):
				found[layer] = other
	context.present = found
	return found


static func _neighbor(track: Dictionary, upward: bool, count: int, context: Dictionary) -> Dictionary:
	var present := _present(context)
	var own := Layers.of(context.shot, track)
	var layers := present.keys()
	layers.sort()
	if upward:
		layers.reverse()
	var seen := 0
	for layer: int in layers:
		if (upward and layer >= own) or (not upward and layer <= own):
			continue
		seen += 1
		if seen == count:
			return present[layer]
	return {}


# 別の物のその時刻の姿。その物の式も計算する（循環したら式を付ける前の値）。
static func _pose_of(other: Dictionary, context: Dictionary) -> Dictionary:
	if other.is_empty():
		return {}
	if context.poses.has(other.id):
		return context.poses[other.id]
	var travel := Motion.key_time(other, float(context.at), context.clock)
	var pose: Dictionary = Cuts._track_pose(other, travel - Cuts.key_origin(other))
	if context.visiting.has(other.id) or context.visiting.size() >= MAX_DEPTH:
		return pose
	if other.get(FIELD) is Dictionary:
		_apply(other, pose, context)
	context.poses[other.id] = pose
	return pose


# 項目名（X・拡大率・テキストの「行幅」など）か項目のIDを、帯の項目のIDにする。無ければ空。
static func channel_of(track: Dictionary, name: String) -> String:
	var channels := Cuts.channels_for(track)
	if channels.has(name):
		return name
	if NAMES.has(name) and channels.has(NAMES[name]):
		return NAMES[name]
	for table: Dictionary in _field_tables(String(track.get("kind", ""))):
		for id: String in table:
			if table[id][0] == name and channels.has(id):
				return id
	return ""


static func _field_tables(kind: String) -> Array:
	match kind:
		"text": return [Cuts.TEXT_FIELDS]
		"message_window": return [Cuts.WINDOW_FIELDS]
		Cuts.COMPOSITION: return [Cuts.COMPOSITION_FIELDS]
		Cuts.REGION_DISTORTION: return [Cuts.DISTORTION_FIELDS]
		Cuts.REGION_GLOW: return [Cuts.GLOW_FIELDS]
	return []


static func _numeric(value: Variant) -> bool:
	return value is float or value is int


# 式を付けられる項目か（キーを打てる数値の項目だけ）。
static func can_use(track: Dictionary, prop: String) -> bool:
	return _numeric(Cuts.channels_for(track).get(prop)) and not Cuts.no_key_channels(track.get("kind")).has(prop)


# 保存する前の形の確認。問題が無ければ空文字。
static func problem(track: Dictionary) -> String:
	if not track.has(FIELD):
		return ""
	var formulas: Variant = track[FIELD]
	if not formulas is Dictionary:
		return "帯「%s」の参照式を確認してください。" % track.get("id", "")
	for prop: Variant in formulas:
		var text: Variant = formulas[prop]
		if not prop is String or not can_use(track, prop) or not text is String or not Calc.parse(text).ok:
			return "帯「%s」の参照式（%s）を確認してください。" % [track.get("id", ""), str(prop)]
	return ""


# 入力した式の確認（編集画面の入力窓で使う）。形が正しく、名前が読めるかを見る。
# 参照先の物がその時刻に無いだけなら問題にしない（再生中に出てくることがあるため）。
static func check(shot: Dictionary, track: Dictionary, text: String) -> String:
	var parsed := Calc.parse(text)
	if not parsed.ok:
		return parsed.error
	var context := {"shot": shot, "at": 0.0, "clock": {}, "visiting": {}, "poses": {}, "present": {}}
	for name: String in parsed.names:
		if name == "$":
			continue
		var parts := name.split(".")
		var target := _target(track, parts[0], context)
		if target.is_empty() and (parts.size() > 1 or channel_of(track, name).is_empty()):
			return "無効な項目「%s」です。" % name
		if not target.is_empty() and parts.size() < 2:
			return "「%s」の後ろに .項目名 を付けてください。" % name
	return ""
