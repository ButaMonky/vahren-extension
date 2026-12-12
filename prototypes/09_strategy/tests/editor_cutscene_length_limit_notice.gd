# #1192：演出の長さを、帯の終わりや目印より短くできないとき、長さの欄の近くに最短値と原因を出す。
# 帯・クリック待ち・再生を止めない目印を分けて書き、同じ時刻に複数あれば全部示す。非表示・鍵付きの帯も原因に含める。
# 案内のボタンで原因の位置へ移れる（表示設定や鍵は変えない）。入力だけで帯や目印を消したり短くしたりしない。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var subtitle := {"id": "sub", "name": "字幕", "kind": "text", "source": "", "start": 1.0, "end": 7.0, "properties": {"text": "扉"}}
	var late := {"id": "late", "name": "遅い字幕", "kind": "text", "source": "", "start": 2.0, "end": 8.0, "properties": {"text": "残り"}}
	var wait := {"name": "離れた待ち", "time": 8.0, "kind": "stop"}
	# 帯だけが8秒まで。
	await case_of("帯だけ", {"duration": 10.0, "tracks": [subtitle.duplicate(true), late.duplicate(true)]},
		["帯「遅い字幕」が8.00秒まで", "8.00秒より短くできません"], ["クリック待ち"])
	# クリック待ちだけが8秒。
	await case_of("待ちだけ", {"duration": 10.0, "tracks": [subtitle.duplicate(true)], "markers": [wait.duplicate(true)]},
		["クリック待ち『離れた待ち』が8.00秒に", "8.00秒より短くできません"], ["帯「"])
	# 両方が8秒。
	await case_of("両方", {"duration": 10.0, "tracks": [subtitle.duplicate(true), late.duplicate(true)], "markers": [wait.duplicate(true)]},
		["帯「遅い字幕」が8.00秒まで", "クリック待ち『離れた待ち』が8.00秒に"], [])
	# 待ちの後ろの9秒に、再生を止めない目印。
	await case_of("止めない目印", {"duration": 10.0, "tracks": [subtitle.duplicate(true)],
		"markers": [wait.duplicate(true), {"name": "通過点", "time": 9.0}]},
		["再生を止めない目印『通過点』が9.00秒に", "9.00秒より短くできません"], ["クリック待ち『"], 9.0)
	# 非表示・鍵付きの帯が8秒まで。原因に含め、案内で移っても鍵や表示は変えない。
	var locked := late.duplicate(true)
	locked.locked = true
	var board := await open({"duration": 10.0, "tracks": [subtitle.duplicate(true), locked], "markers": [{"name": "早い待ち", "time": 6.0, "kind": "stop"}]})
	board._preview_hidden_ids["late"] = true
	var length := board.find_child("StoryShotLength", true, false) as SpinBox
	var notice := board.find_child("StoryShotLengthNotice", true, false) as Label
	length.value = 4.0
	check(notice != null and notice.visible and notice.text.contains("帯「遅い字幕」が8.00秒まで"),
		"非表示で鍵付きの帯も原因に出る：%s" % (notice.text if notice != null else ""))
	var reveal := board.find_child("StoryShotLengthReveal", true, false) as Button
	check(reveal != null and reveal.visible, "原因の位置へ移るボタンがある")
	if reveal != null:
		board.seek(1.0)
		reveal.pressed.emit()
		check(is_equal_approx(board.time, 8.0), "ボタンで原因の8秒へ再生位置が移る（いま %.2f 秒）" % board.time)
		check(board.shot.tracks[1].get("locked", false) and board._preview_hidden_ids.has("late"), "鍵と非表示はそのまま")
	board.free()
	# 有効な長さはそのまま受け付け、案内は出さない（出ていれば消す）。
	board = await open({"duration": 10.0, "tracks": [subtitle.duplicate(true)], "markers": [wait.duplicate(true)]})
	length = board.find_child("StoryShotLength", true, false) as SpinBox
	notice = board.find_child("StoryShotLengthNotice", true, false) as Label
	length.value = 4.0
	length.value = 9.0
	check(is_equal_approx(float(board.shot.duration), 9.0) and notice != null and not notice.visible, "9秒は受け付け、古い案内は消える")
	board.free()
	print("演出の長さを短くできない理由を出す　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

# 長さの欄に4秒を入れ、最短値に戻ることと、案内の文（含む・含まない）を確かめる。
func case_of(title: String, data: Dictionary, has: Array, lacks: Array, required := 8.0) -> void:
	var board := await open(data)
	var length := board.find_child("StoryShotLength", true, false) as SpinBox
	var notice := board.find_child("StoryShotLengthNotice", true, false) as Label
	var tracks: Array = board.shot.tracks.duplicate(true)
	var markers: Array = board.shot.get("markers", []).duplicate(true)
	length.value = 4.0
	check(is_equal_approx(float(board.shot.duration), required) and is_equal_approx(length.value, required),
		"%s：長さは%.0f秒に戻る（いま %.2f 秒）" % [title, required, float(board.shot.duration)])
	check(board.shot.tracks == tracks and board.shot.get("markers", []) == markers, "%s：帯と目印は消さず、短くしない" % title)
	var text := notice.text if notice != null else ""
	var ok := notice != null and notice.visible
	for part: String in has:
		ok = ok and text.contains(part)
	for part: String in lacks:
		ok = ok and not text.contains(part)
	check(ok, "%s：長さの欄の近くに理由：%s" % [title, text])
	board.free()

func open(data: Dictionary) -> Control:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(data)
	await process_frame
	# 何も選ばずに［設定］を開くと、演出全体の長さの欄が出る。
	board._settings_open = true
	board._rebuild()
	await process_frame
	return board

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
