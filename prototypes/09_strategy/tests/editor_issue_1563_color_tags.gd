# #1563 台詞・テキストの色の印（<#RRGGBB>・<#RRGGBB,RRGGBB>・<#名前>・<#>）と、ゲームの色の名前の表を確かめる。
extends SceneTree

const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const Message := preload("res://scripts/strategy/cutscene_message.gd")
const ColorNames := preload("res://scripts/strategy/cutscene_color_names.gd")
const Hint := preload("res://scripts/strategy/cutscene_color_tag_hint.gd")
const Palettes := preload("res://scripts/strategy/cutscene_color_palettes.gd")
const Player := preload("res://scripts/strategy/scenario_event_view.gd")

var _checks := 0
var _failures := 0
var _table_file := ""


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_table_file = "user://test_color_names_%d.json" % Time.get_ticks_usec()
	ColorNames.write_file(_table_file, {"red": Color("ff0000"), "勇者": Color("3366cc")})
	ColorNames.use_file(_table_file)
	_parse()
	_unknown_and_literal()
	_reveal_counts()
	_segments()
	_bulk_input()
	_shipped_table()
	await _game_path()
	await _palette_share()
	await _hint()
	if "multicaret" in OS.get_cmdline_user_args() and DisplayServer.get_name() != "headless":
		await _multicaret_hint()
	ColorNames.use_file(ColorNames.FILE)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(_table_file))
	print("色の印　成功 %d、失敗 %d" % [_checks - _failures, _failures])
	quit(int(_failures > 0))


func _check(condition: bool, label: String) -> bool:
	_checks += 1
	if not condition:
		_failures += 1
		print("失敗：", label)
	return condition


func _settle() -> void:
	for i in 3:
		await process_frame


# <#ff0000>赤<#>白：印を除いた本文と色の区間。
func _parse() -> void:
	var words := Message.reveal_text("<#ff0000>赤<#>白", 0.0)
	_check(words.text == "赤白", "色の印を本文から除く")
	_check(words.colors == [{"at": 0, "color": Color("ff0000"), "edge": null}, {"at": 1, "color": null, "edge": null}],
		"<#ff0000> で赤、<#> で元の色に戻す")
	var upper := Message.reveal_text("あ<#00FF00>い", 0.0)
	_check(upper.text == "あい" and upper.colors == [{"at": 1, "color": Color("00ff00"), "edge": null}], "大文字の色コードも読む")
	var named := Message.reveal_text("<#red>赤<#勇者>青", 0.0)
	_check(named.text == "赤青" and named.colors.size() == 2 and named.colors[0].color == Color("ff0000")
		and named.colors[1].color == Color("3366cc"), "色の名前の表から <#red> と日本語の名前を読む")
	var edged := Message.reveal_text("<#ffffff,ff0000>縁<#00ff00>緑<#>元", 0.0)
	_check(edged.text == "縁緑元" and edged.colors.size() == 3, "<#RRGGBB,RRGGBB> を読む")
	if edged.colors.size() == 3:
		_check(edged.colors[0].color == Color.WHITE and edged.colors[0].edge == Color("ff0000"), "2つめの色は縁取りの色")
		_check(edged.colors[1].color == Color("00ff00") and edged.colors[1].edge == Color("ff0000"),
			"文字の色だけ変えた印は縁取りの色を保つ")
		_check(edged.colors[2].color == null and edged.colors[2].edge == null, "<#> は縁取りの色も元に戻す")
	var named_edge := Message.reveal_text("<#red,勇者>a", 0.0)
	_check(named_edge.colors.size() == 1 and named_edge.colors[0].edge == Color("3366cc"), "縁取りの色にも名前を使える")
	var doubled := Message.reveal_text("<#ff0000><#0000ff>青", 0.0)
	_check(doubled.colors == [{"at": 0, "color": Color("0000ff"), "edge": null}], "同じ位置の印は後の印にまとめる")
	var same := Message.reveal_text("<#red>赤<#ff0000>赤", 0.0)
	_check(same.colors.size() == 1, "同じ色が続く印は区間を増やさない")


# 表に無い名前・壊れた印・「<」そのものは文字のまま見せる。
func _unknown_and_literal() -> void:
	_check(Message.reveal_text("<#nothing>あ", 0.0).text == "<#nothing>あ", "表に無い名前は文字のまま")
	_check(Message.reveal_text("<#zz>あ", 0.0).text == "<#zz>あ", "<#zz> は文字のまま")
	_check(Message.reveal_text("<#ff00>あ", 0.0).text == "<#ff00>あ", "桁の足りない色コードは文字のまま")
	_check(Message.reveal_text("<#ff0000,zz>あ", 0.0).text == "<#ff0000,zz>あ", "2つめの色が読めない印は文字のまま")
	_check(Message.reveal_text("<#ff0000,00ff00,0000ff>あ", 0.0).text == "<#ff0000,00ff00,0000ff>あ", "色が3つの印は文字のまま")
	_check(Message.reveal_text("1 < 2 <#ff0000", 0.0).text == "1 < 2 <#ff0000", "閉じない印と「<」そのもの")
	var escaped := Message.reveal_text("<<#ff0000>あ", 0.0)
	_check(escaped.text == "<#ff0000>あ" and escaped.colors.is_empty(), "<< で始まる印は文字のまま")
	_check(Message.reveal_text("<#ff\n0000>あ", 0.0).colors.is_empty(), "改行をまたぐ印は読まない")
	_check(Message.reveal_text("あ<w0.5>い", 0.0).colors.is_empty(), "色の印が無い本文に区間は無い")


# 文字送りとクリック待ちの文字数は印を数えない。
func _reveal_counts() -> void:
	var body := "<#ff0000>赤い<#>花<p>"
	var words := Message.reveal_text(body, 10.0, 0.25)
	_check(words.count == 3 and words.visible == 2, "印を除いた3文字のうち2文字を送る")
	_check(words.stops.size() == 1 and words.stops[0].chars == 3 and is_equal_approx(float(words.stops[0].time), 0.3),
		"クリック待ちの時刻と文字数に印を含めない")
	var waits := Message.reveal_text("<#red>あ<w0.5><#>い", 10.0)
	_check(waits.text == "あい" and is_equal_approx(float(waits.duration), 0.7), "<w> と色の印を並べても時間が合う")
	_check(waits.colors == [{"at": 0, "color": Color("ff0000"), "edge": null}, {"at": 1, "color": null, "edge": null}],
		"間の後の印の位置を数える")


# 描く文字の色：行ごとに区間を切り、元の透明度を保つ。
func _segments() -> void:
	var words := Message.reveal_text("白<#ff0000>赤赤<#>白", 0.0)
	var ink := Color(1, 1, 1, 0.5)
	var edge := Color(0, 0, 0, 1)
	var pieces := Message.color_segments(words.text, 0, words.colors, ink, edge)
	_check(pieces.size() == 3, "白・赤・白の3区間")
	if pieces.size() == 3:
		_check(pieces[0].from == 0 and pieces[0].to == 1 and pieces[0].ink == ink, "1文字目は元の色")
		_check(pieces[1].from == 1 and pieces[1].to == 3 and pieces[1].ink == Color(1, 0, 0, 0.5) and pieces[1].edge == edge,
			"2〜3文字目は赤（透明度は元のまま）")
		_check(pieces[2].from == 3 and pieces[2].ink == ink, "<# > の後は元の色")
	# 2行目（本文の3文字目から）だけを描くときも、前の行の色を引き継ぐ。
	var second := Message.color_segments("赤白", 2, words.colors, ink, edge)
	_check(second.size() == 2 and second[0].ink == Color(1, 0, 0, 0.5) and second[0].to == 1 and second[1].ink == ink,
		"行の途中から描いても色を引き継ぐ")
	var edged := Message.reveal_text("<#ffffff,00ff00>縁", 0.0)
	var outline := Message.color_segments(edged.text, 0, edged.colors, ink, Color(0, 0, 0, 0.25))
	_check(outline.size() == 1 and outline[0].edge == Color(0, 1, 0, 0.25), "縁取りの色を変え、透明度は元のまま")


# まとめて入力の台詞：正しい色の印は残し、それ以外の「<」は文字にする。
func _bulk_input() -> void:
	var body := Message.script_body("<#red>勇者<#>と <#zz> 1<2", "click")
	_check(body == "<#red>勇者<#>と <<#zz> 1<<2<p>", "まとめて入力で色の印を残す")
	_check(Message.reveal_text(body, 0.0).text == "勇者と <#zz> 1<2", "まとめて入力の台詞の見え方")


# 同梱の表に既定のパレットと同じ8色がある。
func _shipped_table() -> void:
	var shipped := ColorNames.read_file(ColorNames.FILE)
	_check(shipped.get("red") == Color("ff0000") and shipped.get("white") == Color.WHITE and shipped.size() == 8,
		"ゲームのデータに既定の8色の名前がある")


# 遊ぶ画面：台詞の物を再生すると、表の名前の色が描く側へ届く。表を変えると読み直す。
func _game_path() -> void:
	var track := {"id": "t", "kind": "text", "start": 0.0, "end": 3.0, "speaker": "隊長",
		"properties": Message.LINE_DEFAULTS.merged({"text": "<#勇者>アルド<#>が来た<p>"})}
	var shot := {"duration": 3.0, "tracks": [track], "markers": []}
	var sampled: Dictionary = Cuts.sample(shot, 2.0).texts[0]
	_check(sampled.pose.text == "アルドが来た" and sampled.get("color_runs", []).size() == 2, "演出の見本に色の区間が入る")
	var document := {"id": "color_tags", "name": "色の印", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "shot": shot, "next": "done"}, {"id": "done", "kind": "end"}]}
	var player := Player.new()
	player.dialogue_receipt_path = ""
	root.add_child(player)
	if _check(player.begin(document, {}), "遊ぶ画面で演出を開く"):
		player.set_process(false)
		player._process(1.0)
		await _settle()
		var texts: Array = player._canvas._pose.get("texts", [])
		var runs: Array = texts[0].get("color_runs", []) if not texts.is_empty() else []
		_check(runs.size() == 2 and runs[0].color == Color("3366cc") and runs[1].color == null,
			"遊ぶ画面の台詞で <#勇者> を表の色にする")
	player.free()
	await _pixels()
	ColorNames.write_file(_table_file, {"red": Color("ff0000"), "勇者": Color("cc3333")})
	ColorNames.use_file(_table_file)
	var changed: Dictionary = Cuts.sample(shot, 2.0).texts[0]
	_check(changed.color_runs[0].color == Color("cc3333"), "表を直すと台詞の色も変わる")


# 実描画の環境（xvfb-run など）だけ：遊ぶ画面で描いた文字の画素の色を確かめる。
func _pixels() -> void:
	if DisplayServer.get_name() == "headless":
		print("実描画が無いため、画素の色の確認は省略")
		return
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	var track := {"id": "t", "kind": "text", "start": 0.0, "end": 3.0,
		"properties": Message.LINE_DEFAULTS.merged({"text": "<#red>ああああ<#>ああああ<p>", "reveal_speed": 0.0})}
	var document := {"id": "color_pixels", "name": "色の画素", "start": "shot", "nodes": [
		{"id": "shot", "kind": "shot", "shot": {"duration": 3.0, "tracks": [track], "markers": []}, "next": "done"},
		{"id": "done", "kind": "end"}]}
	var player := Player.new()
	player.dialogue_receipt_path = ""
	root.add_child(player)
	player.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if _check(player.begin(document, {}), "画素の確認用に演出を開く"):
		player.set_process(false)
		player._process(1.0)
		for i in 8:
			await process_frame
		var image := root.get_viewport().get_texture().get_image()
		var red_right := -1
		var white_left := 99999
		var red_count := 0
		var white_count := 0
		var scale := image.get_width() / 1920.0
		for y in range(roundi(820 * scale), roundi(880 * scale)):
			for x in range(roundi(180 * scale), roundi(800 * scale)):
				var c := image.get_pixel(x, y)
				if c.r > 0.8 and c.g < 0.3 and c.b < 0.3:
					red_count += 1
					red_right = maxi(red_right, x)
				elif c.r > 0.8 and c.g > 0.8 and c.b > 0.8:
					white_count += 1
					white_left = mini(white_left, x)
		_check(red_count > 50 and white_count > 50 and red_right < white_left,
			"前の4文字を赤、後の4文字を元の白で描く（赤%d・白%d）" % [red_count, white_count])
	player.free()


# パレットでプリセット名を付けると、ゲームの色の名前の表へ書き写す。
func _palette_share() -> void:
	# パレットは1つ1ファイル（#1563 パレットの保存）。試験用の一時フォルダを読む。
	var palette_file := "user://test_color_share_%d" % Time.get_ticks_usec()
	Palettes.use_folder(palette_file)
	var switch := Palettes.new()
	root.add_child(switch)
	_check(switch.names_path.is_empty(), "試験用のパレットは本来の表へ書かない")
	switch.names_path = _table_file
	# #1913 から、マスの右クリックはメニュー（現在の色を登録・プリセット名を設定・解除など）。
	await _cell(switch, 9, Color("ff8800"), switch.CELL_STORE)
	await _cell(switch, 9, Color("ff8800"), switch.CELL_NAME)
	switch.label_field.text = "炎"
	switch.dialog.confirmed.emit()
	await _settle()
	_check(ColorNames.lookup("炎") == Color("ff8800") and ColorNames.read_file(_table_file).get("炎") == Color("ff8800"),
		"プリセット名を表のファイルへ書き写す")
	_check(Message.reveal_text("<#炎>火", 0.0).colors.size() == 1, "書き写した名前をすぐ本文で使える")
	await _cell(switch, 9, Color("ff8800"), switch.CELL_UNNAME)
	_check(ColorNames.lookup("炎") == Color("ff8800"), "パレットの名前を外しても表には残す")
	await _cell(switch, 10, Color("123456"), switch.CELL_STORE)
	await _cell(switch, 10, Color("123456"), switch.CELL_NAME)
	switch.label_field.text = "a,b"
	switch.dialog.confirmed.emit()
	await _settle()
	_check(ColorNames.lookup("a,b") == null, "印に使えない名前は表へ書かない")
	switch.free()
	for entry in DirAccess.get_files_at(ProjectSettings.globalize_path(palette_file)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(palette_file.path_join(entry)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(palette_file))
	for extra in [palette_file + ".cfg", palette_file + "_old.cfg"]:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(extra))
	Palettes.use_folder("")


# マスの右クリックメニューで1つ選ぶ。
func _cell(switch: Node, index: int, color: Color, id: int) -> void:
	switch.edit_cell(index, color)
	await _settle()
	switch.cell_menu.id_pressed.emit(id)
	await _settle()


# テキスト編集の Ctrl＋Space：色の印の中だけ候補を出し、選んだ名前を入れる。
func _hint() -> void:
	_check(Hint.tag_range("あ<#re", 5) == {"from": 3, "to": 5, "close": true}, "閉じていない印の名前の範囲")
	_check(Hint.tag_range("<#red>あ", 3) == {"from": 2, "to": 5, "close": false}, "閉じた印の中では名前全体を置き換える")
	_check(Hint.tag_range("<#ffffff,b>", 9) == {"from": 9, "to": 10, "close": false}, "縁取りの色の名前の範囲")
	_check(Hint.tag_range("<<#re", 5).is_empty(), "<< の後は印ではない")
	_check(Hint.tag_range("<#red>あい", 8).is_empty(), "印の外では候補を出さない")
	_check(Hint.apply("あ<#re", {"from": 3, "to": 5, "close": true}, "red") == {"text": "あ<#red>", "caret": 7}, "名前を入れて閉じる")
	var box := TextEdit.new()
	box.size = Vector2(300, 100)
	root.add_child(box)
	box.text = "台詞<#"
	box.set_caret_column(4)
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.ctrl_pressed = true
	key.pressed = true
	_check(Hint.handle_key(box, key), "Ctrl＋Space を受け取る")
	var menu := box.get_node_or_null(NodePath(Hint.MENU_NAME)) as PopupMenu
	if _check(menu != null and menu.item_count == ColorNames.table().size(), "表の名前を候補に出す"):
		var names := ColorNames.table().keys()
		names.sort()
		menu.index_pressed.emit(names.find("red"))
		await _settle()
		_check(box.text == "台詞<#red>" and box.get_caret_column() == 8, "選んだ名前で印を閉じる")
	box.text = "普通の文"
	box.set_caret_column(2)
	_check(not Hint.handle_key(box, key), "印の外の Ctrl＋Space は受け取らない")
	box.free()


func _multicaret_hint() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080) if "wide" in OS.get_cmdline_user_args() else Vector2i(1366, 768)
	var board := preload("res://scripts/strategy/cutscene_editor.gd").new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var before := "<#re>A\nsteady"
	for scenario in [0, 1, 2]:
		var multi: bool = scenario != 0
		board.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[
			{"id":"a", "kind":"text", "layer":1, "start":0.0, "end":8.0, "properties":{"text":before}},
			{"id":"b", "kind":"text", "layer":2, "start":0.0, "end":8.0, "properties":{"text":"unrelated"}}]})
		board.select_track(0)
		board._panel_layout._set_open("text", true)
		await _settle()
		var box: TextEdit = board._text_panel.text_box
		_check(box.is_visible_in_tree() and box.text == before, "ordinary panel contents")
		box.grab_focus()
		box.set_caret_line(0)
		box.set_caret_column(4)
		_check(not multi or box.add_caret(1, 3) >= 0, "distinct secondary caret exists")
		var count := box.get_caret_count()
		if scenario == 2:
			box.select(1, 2, 1, 4, 1)
		for pressed in [true, false]:
			var key := InputEventKey.new()
			key.keycode = KEY_SPACE
			key.ctrl_pressed = true
			key.pressed = pressed
			root.push_input(key, true)
		await _settle()
		var menu: PopupMenu = null
		for entry in box.get_children():
			if entry is PopupMenu and entry.visible:
				menu = entry
		_check(menu != null and menu.visible, "Ctrl+Space actually opens color menu")
		if menu == null:
			continue
		var index := -1
		for i in menu.item_count:
			if menu.get_item_text(i) == "red":
				index = i
		_check(index >= 0, "normal menu offers red")
		if index < 0:
			continue
		menu.index_pressed.emit(index)
		if is_instance_valid(menu):
			menu.hide()
		await _settle()
		var model: String = board.shot.tracks[0].properties.text
		print("MULTICOLOR multi=",multi," caret=",count," editor=",JSON.stringify(box.text)," model=",JSON.stringify(model))
		_check(box.text == "<#red>A\nsteady", "color completes only its own tag")
		_check(box.get_caret_count() == count and (scenario != 2 or box.get_selected_text(1) == "ea"),
			"secondary caret and its selection are preserved")
		_check(model == box.text and board.shot.tracks[1].properties.text == "unrelated", "model agrees and other track stays")
		box.undo()
		await _settle()
		_check(box.text == before and board.shot.tracks[0].properties.text == before, "one local Undo restores exact text")
		if multi:
			box.deselect()
			box.remove_secondary_carets()
			box.set_caret_line(0)
			box.set_caret_column(0)
			box.add_caret(1, 0)
			var key := InputEventKey.new()
			key.keycode = KEY_X
			key.unicode = 120
			key.pressed = true
			root.push_input(key, true)
			await _settle()
			_check(box.text == "x<#re>A\nxsteady", "ordinary typing still applies to both carets")
			box.undo()
			await _settle()
			_check(box.text == before, "ordinary multi-caret typing remains one undo")
	board.free()
