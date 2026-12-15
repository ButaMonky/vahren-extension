# レイヤー編集で制御帯が指定する時間と段数を、下段の背景に重ねる。
extends RefCounted

const Cuts := preload("cutscene_sample.gd")
const KINDS := [Cuts.GROUP_CONTROL, Cuts.AUDIO_GROUP_CONTROL, Cuts.TIME_CONTROL_OBJECT, Cuts.CAMERA_CONTROL, Cuts.IMAGE_COMPOSITE]
const FILL := Color("70707038")
const EDGE := Color("707070c8")


# 画面の上に隠れた帯も含める。空段の数に比例する表は作らない。
static func collect(line: Control, tracks: Array, visible: Vector2i, slots: Array[int] = []) -> Array[Rect2]:
	var spans: Array[Rect2] = []
	if slots.is_empty():
		slots = line._band_slots
	for i in slots.size():
		var track: Dictionary = tracks[i]
		if slots[i] < 0 or track.kind not in KINDS or line.workbench._preview_hidden_ids.has(track.id):
			continue
		var first: int = slots[i] + 1
		var count := Cuts.ObjectControl.layer_count(track)
		var last := mini(visible.y, first + count) if count > 0 else visible.y
		if first >= last or last <= visible.x:
			continue
		var band: Rect2 = line._band_rect(line._display_band(i, track), 0.0)
		if band.end.x <= line.LABELS or band.position.x >= line.size.x:
			continue
		spans.append(Rect2(roundf(band.position.x), first, maxf(2.0, roundf(band.end.x) - roundf(band.position.x)), last - first))
	return spans


# 横は画素、縦は段の番号。縦線は元の端にのみ置き、見切れた端には描かない。
static func draw_row(line: Control, spans: Array[Rect2], slot: int, top: float) -> void:
	for span in spans:
		if slot < span.position.y or slot >= span.end.y:
			continue
		var left := maxf(line.LABELS, span.position.x)
		var right := minf(line.size.x, span.end.x)
		var height: float = line.row_height - 1
		line.draw_rect(Rect2(left, top, right - left, height), FILL)
		var start_end := minf(right, span.position.x + 2)
		if start_end > left:
			line.draw_rect(Rect2(left, top, start_end - left, height), EDGE)
		var end_start := maxf(maxf(left, start_end), span.end.x - 2)
		if right > end_start:
			line.draw_rect(Rect2(end_start, top, right - end_start, height), EDGE)
