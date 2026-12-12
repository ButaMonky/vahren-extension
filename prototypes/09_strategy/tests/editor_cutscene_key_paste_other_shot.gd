# #1228：別の場面でキーを Ctrl+V しても、同じ内部IDの別の帯へ黙って入れない。
# 同じ場面では従来どおり元の帯へ、別の場面では選んでいる項目へ貼るか、貼らずに案内する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	root.size = Vector2i(1920, 1080)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var east := {"duration": 6.0, "tracks": [
		{"id": "t1", "kind": "text", "title": "東門の文字", "source": "", "start": 0.0, "end": 6.0,
			"properties": {"text": "東門"}, "keys": {"x": [[0.0, 100.0], [1.0, 300.0]]}}]}
	var west := {"duration": 6.0, "tracks": [
		{"id": "t1", "kind": "text", "title": "西門の文字", "source": "", "start": 0.0, "end": 6.0,
			"properties": {"text": "西門"}},
		{"id": "t2", "kind": "text", "title": "貼りたい文字", "source": "", "start": 0.0, "end": 6.0,
			"properties": {"text": "貼る先"}}]}
	board.edit_shot(east, {}, "east_event", "gate")
	await process_frame
	# 同じ場面：従来どおり元の帯へ貼る。
	board._key_selection = {["t1", "x", 1.0]: true}
	board._copy_keys()
	board.seek(3.0)
	board._paste_keys(false)
	check(_times(board.shot.tracks[0], "x") == [0.0, 1.0, 3.0], "同じ場面では元の帯へ貼る")
	# 別の場面（別のイベント）：選んでいる帯の同じ項目へ入れ、同じIDの別の帯には入れない。
	board.edit_shot(west, {}, "west_event", "gate")
	await process_frame
	board.select_track(1)
	board.channel = "x"
	board.seek(2.0)
	var history_before: int = board.get_edit_history().labels.size()
	board._paste_keys(false)
	check(not board.shot.tracks[0].has("keys") or board.shot.tracks[0].keys.get("x", []).is_empty(),
		"同じIDの「西門の文字」には入らない")
	check(_times(board.shot.tracks[1], "x") == [2.0], "選んでいる「貼りたい文字」の位置に入る")
	check(board.get_edit_history().labels.size() == history_before + 1, "取り消せる操作として残る")
	check(board.undo_edit() and _times(board.shot.tracks[1], "x").is_empty(), "取り消すと元に戻る")
	# 選んでいる項目がなければ、貼らずに案内する。
	board.channel = ""
	history_before = board.get_edit_history().labels.size()
	board._paste_keys(false)
	check(_times(board.shot.tracks[1], "x").is_empty() and not board.shot.tracks[0].has("keys"),
		"項目を選んでいないときは貼らない")
	check(board.get_edit_history().labels.size() == history_before, "履歴も増えない")
	# 二つの項目からコピーしたキーは、別の場面では貼らない。
	board.edit_shot(east, {}, "east_event", "gate")
	await process_frame
	east.tracks[0].keys["y"] = [[0.0, 50.0]]
	board._key_selection = {["t1", "x", 1.0]: true, ["t1", "y", 0.0]: true}
	board._copy_keys()
	board.edit_shot(west, {}, "west_event", "gate")
	await process_frame
	board.select_track(1)
	board.channel = "x"
	board._paste_keys(false)
	check(not board.shot.tracks[0].has("keys") and _times(board.shot.tracks[1], "x").is_empty(),
		"二つの項目のキーは別の場面に貼らない")
	# 場所の情報がない場面同士でも、別の辞書なら別の場面と見なす。
	var plain_a := {"duration": 4.0, "tracks": [{"id": "t1", "kind": "text", "source": "", "start": 0.0, "end": 4.0,
		"properties": {"text": "A"}, "keys": {"x": [[0.5, 10.0]]}}]}
	var plain_b := {"duration": 4.0, "tracks": [{"id": "t1", "kind": "text", "source": "", "start": 0.0, "end": 4.0,
		"properties": {"text": "B"}}]}
	board.edit_shot(plain_a)
	await process_frame
	board._key_selection = {["t1", "x", 0.5]: true}
	board._copy_keys()
	board.edit_shot(plain_b)
	await process_frame
	board.select_track(-1)
	board.channel = ""
	board.seek(1.0)
	board._paste_keys(false)
	check(not board.shot.tracks[0].has("keys"), "場所のない別の場面でも同じIDの帯に黙って入れない")
	board.free()
	print("別の場面へのキーの貼り付け　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed != 0))

func _times(track: Dictionary, prop: String) -> Array:
	var out := []
	for key: Array in track.get("keys", {}).get(prop, []):
		out.append(snappedf(float(key[0]), 0.001))
	return out

func check(ok: bool, title: String) -> void:
	if ok: passed += 1
	else:
		failed += 1
		print("NG: " + title)
