# Ctrlドラッグで連動する選択と、帯の右クリックで実際に操作する対象を分ける。
extends "res://tests/editor_issue_1645_band_menu.gd"

const ALIGN := "オブジェクトの開始点を揃える"
const PROTECTED := ["オブジェクト名を変更", "上のオブジェクトでクリッピング", "クリッピングオブジェクト", "カメラ制御の対象"]


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot({"duration": 10.0, "layer_order": "free", "tracks": [
		{"id":"a","kind":"text","layer":1,"start":0.0,"end":5.0,"band_group":"first","properties":{"text":"朝霧"}},
		{"id":"b","kind":"text","layer":2,"start":0.5,"end":6.0,"band_group":"first","properties":{"text":"渡し場"}},
		{"id":"c","kind":"text","layer":3,"start":1.0,"end":5.0,"properties":{"text":"舟"}},
		{"id":"d","kind":"text","layer":4,"start":2.0,"end":7.0,"band_group":"second","properties":{"text":"対岸"}},
		{"id":"e","kind":"text","layer":5,"start":3.0,"end":8.0,"band_group":"second","properties":{"text":"灯り"}}]})
	board._timeline.select_group_on_click = true
	board.seek(3.5)
	board._select_preview_objects(PackedStringArray(["a", "b"]), "")
	await _settle()
	await _outside(board)
	await _locked_group(board)
	board.free()
	print("帯の右クリック対象 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


func _outside(board: Board) -> void:
	var selected := board._band_selection.duplicate()
	_check(board._ctrl_bands and selected.size() == 2 and board._band_targets(board.shot.tracks[2], true).size() == 3, "Ctrlドラッグでは3本が連動")
	var menu := await _open(board, 2)
	menu.position = Vector2i(680, 54)
	await _settle()
	for label: String in ["整列", "グループ化", "グループ解除"]:
		_check(_disabled(menu, label), "選択外の単独帯は無効 " + label)
	_check(_disabled(_sub(menu, "整列"), ALIGN) and not _disabled(menu, "コピー"), "整列の子は無効、単独のコピーは有効")
	_check(board._band_selection == selected and board._ctrl_bands, "開くだけではCtrl選択を変えない")
	var path := OS.get_environment("BAND_STATE_PNG")
	if not path.is_empty():
		_check(root.get_texture().get_image().save_png(path) == OK, "選択外の単独帯メニューを記録")
	menu.hide()
	await _settle()
	menu = await _open(board, 0)
	_check(not _disabled(menu, "整列") and not _disabled(menu, "グループ解除"), "選択内の組には整列と解除が有効")
	menu.hide()
	await _settle()
	var before := board.shot.duplicate(true)
	menu = await _open(board, 3)
	_check(not _disabled(menu, "整列") and _disabled(menu, "グループ化") and not _disabled(menu, "グループ解除"), "選択外の別組だけが対象")
	_choose(_sub(menu, "整列"), ALIGN)
	menu.hide()
	await _settle()
	var tracks: Array = board.shot.tracks
	_check(tracks[3].start == 2.0 and tracks[4].start == 2.0 and tracks[4].end == 8.0, "右クリックした別組の開始点を基準に整列")
	_check(tracks.slice(0, 3) == before.tracks.slice(0, 3), "整列の子から元のCtrl選択と単独帯を動かさない")


func _locked_group(board: Board) -> void:
	board._select_band(3, false)
	if not board._inspector.heading_active("upper", board.shot.tracks[3]):
		board._inspector.toggle_heading("upper")
	board._select_band(2, false)
	board.shot.tracks[4].locked = true
	var menu := await _open(board, 3)
	_check(menu.is_item_checked(_index(menu, PROTECTED[1])), "施錠中もチェックを表示")
	for label: String in PROTECTED:
		_check(_disabled(menu, label), "同組の別の帯に鍵があれば無効 " + label)
	menu.hide()
	await _settle()
	for label: String in PROTECTED:
		board.shot.tracks[4].locked = false
		menu = await _open(board, 3)
		_check(not _disabled(menu, label), "鍵を外すと有効 " + label)
		board.shot.tracks[4].locked = true
		var before := board.shot.duplicate(true)
		var history: int = board.get_edit_history().position
		# 表示時は有効だった項目の通知を、同組の施錠後に受け取る。
		menu.index_pressed.emit(_index(menu, label))
		menu.hide()
		await _settle()
		_check(board.shot == before and board.get_edit_history().position == history, "表示後の鍵で作品と履歴を保護 " + label)
		_check(board.find_child("StoryLayerName", true, false) == null and board.selected == 2, "施錠後は名前欄を開かず選択も維持 " + label)

	board._copy_bands()
	board.seek(6.0)
	var count: int = board.shot.tracks.size()
	await _press(await _open(board, 3), "貼り付け")
	_check(board.shot.tracks.size() == count + 1, "別の組の鍵は再生位置への貼り付けを妨げない")
