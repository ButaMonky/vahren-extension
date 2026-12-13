# 縦スクロールの位置に合わせ、描画される帯・項目・音声の行を有限に保つ。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")

var _passed := 0
var _failed := 0


# 履歴や選択には触れず、実際に描画処理へ渡った行を記録する。
class DrawProbe extends Board.Timeline:
	var bands: Array[int] = []
	var channels: Array[int] = []
	var audio: Array[String] = []
	var redraws := 0

	func _draw() -> void:
		bands.clear()
		channels.clear()
		audio.clear()
		redraws += 1
		super._draw()

	func _draw_header_box(box: Rect2, fill: Color) -> void:
		if box.position.y >= HEADER - 1:
			bands.append(roundi((box.position.y + 1 - HEADER) / ROW))
		super._draw_header_box(box, fill)

	func _draw_channel_row(font: Font, track: Dictionary, prop: String, top: float, active: bool) -> void:
		channels.append(roundi((top - HEADER) / ROW))
		super._draw_channel_row(font, track, prop, top, active)

	func _draw_audio_band(font: Font, track: Dictionary, band: Rect2, ink: Color) -> void:
		audio.append(track.id)
		super._draw_audio_band(font, track, band, ink)


func _initialize() -> void:
	_run.call_deferred()


# 先頭・中段・末尾を同じ作品でスクロールし、処理量と見える行を照合する。
func _run() -> void:
	root.size = Vector2i(1600, 1000)
	var work := Board.new()
	root.add_child(work)
	work.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var scroll: ScrollContainer = work._timeline_scroll
	var original: Control = work._timeline
	var probe := DrawProbe.new()
	probe.workbench = work
	probe.clip_contents = true
	probe.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.remove_child(original)
	original.free()
	work._timeline = probe
	scroll.add_child(probe)
	var scale_bar := work.find_child("StoryTimelineScale", true, false)
	scale_bar.line = probe
	probe.draw.connect(scale_bar.queue_redraw)
	work.find_child("StoryLayerScrollBar", true, false).line = probe
	var path := ProjectSettings.globalize_path("user://timeline-1159-%d-%d.wav" % [OS.get_process_id(), Time.get_ticks_usec()])
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = 8000
	var pcm := PackedByteArray()
	pcm.resize(16000)
	for sample in range(0, pcm.size(), 2):
		pcm.encode_s16(sample, 16384)
	stream.data = pcm
	_check(stream.save_to_wav(path) == OK, "試験用の1秒のWAVを作る")
	var tracks: Array[Dictionary] = []
	for index in range(1, 100):
		tracks.append({"id": "text_%d" % index, "kind": "text", "layer": index,
			"start": 1.0, "end": 12.0, "properties": {"text": "試験 %d" % index},
			"keys": {"opacity": [[0.5, 0.5], [1.5, 1.0]]}})
	tracks.append({"id": "wave", "kind": "audio", "layer": 100, "start": 4.0, "end": 7.0, "source": path})
	work.edit_shot({"duration": 90.0, "tracks": tracks})
	work._sync_timeline()
	for frame in range(4):
		await process_frame
	_check(probe.rows.size() > 100 and not probe.bands.is_empty(), "末尾に空き段を含む長いタイムラインを描く")
	_check(_drawn_visible(probe, scroll), "先頭では見える帯とその隣だけを描く")
	print("TIMELINE_DRAW top ", probe.bands.size(), "/", probe.rows.size())
	var wave_deadline := Time.get_ticks_msec() + 3000
	while probe.is_processing() and Time.get_ticks_msec() < wave_deadline:
		await process_frame
	_check(not probe.is_processing() and probe._waveforms[path].done and not probe.audio.has("wave"),
		"画面外の波形も解析を完了し、描画は行わない")
	var previous := probe.redraws
	scroll.scroll_vertical = roundi(probe.HEADER + (probe.layer_slot(48) - 1) * probe.ROW + 3.0)
	await process_frame
	await process_frame
	_check(probe.redraws > previous and probe.bands.has(47) and probe.channels.is_empty() and _drawn_visible(probe, scroll),
		"停止中の縦スクロールで48段目の帯を描き、項目行を描かない")
	print("TIMELINE_DRAW middle ", probe.bands.size(), "/", probe.rows.size())
	work.select_track(47)
	await process_frame
	await process_frame
	_check(probe.layer_slot(49) == 48 and probe.bands.has(48) and probe.channels.is_empty()
		and _drawn_visible(probe, scroll), "キーのある帯を選択しても次の段がずれない")
	previous = probe.redraws
	scroll.scroll_vertical = int(scroll.get_v_scroll_bar().max_value)
	await process_frame
	await process_frame
	_check(probe.redraws > previous and probe.audio.has("wave") and not probe._wave_lines.wave.lines.is_empty()
		and _drawn_visible(probe, scroll),
		"最下段へ移るとキャッシュ済みの波形を描く")
	print("TIMELINE_DRAW bottom ", probe.bands.size(), "/", probe.rows.size())
	probe._zoom = 3.0
	probe._view_start = 1.0
	probe.queue_redraw()
	await process_frame
	await process_frame
	_check(probe.audio.has("wave") and is_equal_approx(probe.time_at(probe.pixel(5.0)), 5.0)
		and _drawn_visible(probe, scroll), "横拡大しても正しい時刻と表示行の波形を使う")
	scroll.scroll_vertical = roundi(probe.HEADER + probe.layer_slot(48) * probe.ROW)
	await process_frame
	await process_frame
	var old_height := scroll.size.y
	var old_count := probe.bands.size()
	previous = probe.redraws
	scroll.custom_minimum_size.y = old_height + 96.0
	for frame in range(4):
		await process_frame
	_check(scroll.size.y > old_height and probe.redraws > previous
			and probe.bands.size() > old_count and _drawn_visible(probe, scroll),
		"表示領域を広げるとスクロールなしで新しく見える行を描く")
	work.select_track(47)
	# 標準描画（#1563 O8）で項目が増えたので、全項目が収まる高さにしてから切り替える。
	scroll.custom_minimum_size.y = maxf(scroll.custom_minimum_size.y,
		probe.HEADER + (work._current_channels().size() + 1) * probe.ROW)
	var display := work.find_child("StoryTimelineDisplay", true, false) as OptionButton
	display.select(1)
	display.item_selected.emit(1)
	for frame in range(4):
		await process_frame
	_check(scroll.scroll_vertical == 0 and probe.bands.is_empty()
			and probe.channels.size() == work._current_channels().size() and not probe.channels.is_empty(),
		"短い項目表示に切り替えたらスクロールを戻して全項目を描く")
	work.free()
	DirAccess.remove_absolute(path)
	print("演出の可視行の描画　成功 %d、失敗 %d" % [_passed, _failed])
	quit(int(_failed != 0))


# 一番上や下で部分的に見える行を含め、最多でも隣の一行までに限る。
func _drawn_visible(probe: DrawProbe, scroll: ScrollContainer) -> bool:
	var drawn := probe.bands + probe.channels
	if drawn.is_empty():
		return false
	var top := float(scroll.scroll_vertical) + probe.HEADER
	var bottom := float(scroll.scroll_vertical) + scroll.size.y
	for slot in probe.rows.size():
		var item: Dictionary = probe.rows.at(slot)
		if item.members.is_empty():
			continue
		var row_top := probe.HEADER + slot * probe.ROW
		var row_bottom := row_top + probe.ROW
		if row_top < bottom and row_bottom > top and not drawn.has(slot):
			return false
	for slot in drawn:
		var row_top := probe.HEADER + slot * probe.ROW
		if row_top >= bottom + probe.ROW or row_top + probe.ROW <= top - probe.ROW:
			return false
	return true


func _check(ok: bool, label: String) -> void:
	if ok:
		_passed += 1
	else:
		_failed += 1
		print("NG " + label)
