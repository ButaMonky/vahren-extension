# #1563 数値欄の計算式・参照式・エイリアスを確かめる。
# 計算機の記号の意味（Lua と同じ）、本物の数値欄への入力、参照式の下見とゲーム側の計算、
# エイリアスの作成 → ファイル → 追加メニューから足す、までを実際の画面部品で通す。
extends "res://tests/editor_issue_1640_object_inspector.gd"

const Calc := preload("res://scripts/strategy/cutscene_calc.gd")
const Refs := preload("res://scripts/strategy/cutscene_reference.gd")
const Alias := preload("res://scripts/strategy/cutscene_alias.gd")
const Cuts := preload("res://scripts/strategy/cutscene_sample.gd")
const MenuOrder := preload("res://scripts/strategy/cutscene_menu_order.gd")
const MovementMenuScript := preload("res://scripts/strategy/cutscene_movement_menu.gd")
const ALIAS_DIR := "user://test_1563_expressions_aliases"
const ALIAS_LABELS := "user://test_1563_expressions_alias_labels.cfg"


func _run() -> void:
	root.mode = Window.MODE_WINDOWED
	root.size = Vector2i(1920, 1080)
	root.gui_embed_subwindows = true
	await _settle()
	_parser()
	await _number_field()
	await _reference_editor()
	_reference_game()
	Alias.directory = ALIAS_DIR
	Alias.label_file = ALIAS_LABELS
	_clean()
	await _alias()
	_clean()
	await _track_alias()
	_clean()
	print("計算式・参照式・エイリアス 成功 %d 失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _value(text: String) -> float:
	var result := Calc.number_field(text)
	return result.value if result.ok else NAN


# 計算機だけ。記号の強さ、括弧、符号、べき乗と余りの意味、0 で割る、読めない文字、関数。
func _parser() -> void:
	_check(_value("100*2+5") == 205.0, "掛け算が足し算より先")
	_check(_value("100*(2+5)") == 700.0, "括弧の中が先")
	_check(_value("((1+2))*3") == 9.0, "括弧の重なり")
	_check(_value("-3+5") == 2.0 and _value("-(2+3)") == -5.0 and _value("2*-3") == -6.0, "符号のマイナス")
	_check(_value("+5") == 5.0, "＋の付いた表示もそのまま確定できる")
	_check(_value("2^3") == 8.0 and _value("2^3^2") == 512.0 and _value("2^-1") == 0.5, "^ はべき乗で右から先")
	_check(_value("-2^2") == -4.0, "-2^2 は -(2^2)（Lua と同じ）")
	_check(_value("7%3") == 1.0 and _value("-1%3") == 2.0 and _value("5.5%2") == 1.5, "% は床方向の余り")
	_check(_value("7/2") == 3.5, "/ は小数の割り算")
	_check(_value("1.5e2") == 150.0, "指数表記（数を文字にしたときの形）")
	for bad in ["1/0", "5%0", "(-8)^0.5"]:
		_check(not Calc.number_field(bad).ok, "答えが数にならない式は失敗：" + bad)
	for bad in ["", "1+", "(1+2", "1+2)", "1..2", "abc", "1,2", "sqrt(4)", "2 3"]:
		_check(not Calc.number_field(bad).ok, "読めない式は失敗：" + bad)
	var names := func(name: String) -> Variant: return {"X": 10.0, "above.X": 4.0}.get(name)
	_check(Calc.evaluate("@max(X, 3, 12)", names).value == 12.0, "@max は一番大きい値")
	_check(Calc.evaluate("@min(X, above.X)", names).value == 4.0, "@min と別の物の項目")
	_check(Calc.evaluate("@clamp(X*5, 0, 30)", names).value == 30.0, "@clamp（AviUtl2 独自）")
	_check(Calc.evaluate("@abs(-X)+@floor(2.7)", names).value == 12.0, "@abs と @floor")
	_check(is_equal_approx(Calc.evaluate("@pi", names).value, PI), "@pi")
	_check(not Calc.evaluate("@system(1)", names).ok, "知らない関数は失敗")
	_check(not Calc.evaluate("@max", names).ok and not Calc.evaluate("@clamp(1,2)", names).ok, "関数の括弧と値の数")
	_check(not Calc.evaluate("Y+1", names).ok, "知らない名前は無効な項目")


func _board(document: Dictionary) -> Control:
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	board.edit_shot(document)
	return board


# 本物の数値欄に式を打って確定すると、答えの数が帯に入る。
func _number_field() -> void:
	var board := _board({"duration": 8.0, "layer_order": "free", "tracks": []})
	board.add_short_text()
	await _settle()
	var history: int = board.get_edit_history().labels.size()
	var slider: SpinBox = board._property_rows.x.input
	slider._edit()
	var field := slider.get_line_edit()
	await _type(field, "100*2+5")
	_check(field.text == "100*2+5", "式の記号は打てる")
	_enter(field)
	await _settle()
	_check(is_equal_approx(_x(board), 205.0), "100*2+5 を Enter で確定すると 205 が入る")
	_check(board.get_edit_history().labels.size() == history + 1, "確定は履歴に一回")
	slider = board._property_rows.x.input
	_check(is_equal_approx(slider.value, 205.0) and not slider.editing, "欄の表示も 205")
	# 欄の外を押して確定したとき（フォーカスが外れたとき）も計算する。
	slider._edit()
	field = slider.get_line_edit()
	await _type(field, "2^3*10")
	field.release_focus()
	await _settle()
	await _settle()
	_check(is_equal_approx(_x(board), 80.0), "フォーカスが外れたときも 2^3*10 = 80")
	# 読めない式・0 で割る式は値を変えない。
	for bad in ["1+", "5/0", "(3"]:
		slider = board._property_rows.x.input
		slider._edit()
		field = slider.get_line_edit()
		await _type(field, bad)
		_enter(field)
		await _settle()
		_check(is_equal_approx(_x(board), 80.0), "読めない式 %s では値が変わらない" % bad)
	# 文字は打てない（AviUtl2 の数値欄と同じ）。
	slider = board._property_rows.x.input
	slider._edit()
	field = slider.get_line_edit()
	await _type(field, "1a2")
	_check(field.text == "12", "記号と数字以外は打っても入らない")
	_enter(field)
	await _settle()
	_check(is_equal_approx(_x(board), 12.0), "残った数字で確定")
	board.free()
	await _settle()


func _x(board: Control) -> float:
	return float(board._current().get("properties", {}).get("x", NAN))


# 本物のキー入力で打つ（全部選んだ状態から打ち直す）。
func _type(field: LineEdit, text: String) -> void:
	# 実際の操作と同じく、直接入力に入ってから次のコマで打つ。
	await _settle()
	field.select_all()
	for character in text:
		var key := InputEventKey.new()
		key.pressed = true
		key.unicode = character.unicode_at(0)
		root.push_input(key)
	await _settle()


func _enter(field: LineEdit) -> void:
	var key := InputEventKey.new()
	key.keycode = KEY_ENTER
	key.pressed = true
	field.gui_input.emit(key)


func _two_texts() -> Dictionary:
	return {"duration": 8.0, "layer_order": "free", "tracks": [
		{"id": "lead", "kind": "text", "layer": 1, "start": 0.0, "end": 8.0, "properties": {"text": "先", "x": 300.0, "y": 200.0},
			"keys": {"x": [[0.0, 300.0, "linear"], [8.0, 1100.0, "linear"]]}},
		{"id": "follow", "kind": "text", "layer": 2, "start": 0.0, "end": 8.0, "properties": {"text": "後", "x": 40.0, "y": 600.0}},
		{"id": "third", "kind": "text", "layer": 3, "start": 2.0, "end": 8.0, "properties": {"text": "三", "x": 0.0, "y": 0.0}}]}


func _pose(document: Dictionary, id: String, at: float) -> Dictionary:
	for frame: Dictionary in Cuts.sample(document, at, false).texts:
		if frame.id == id:
			return frame.pose
	return {}


# 移動方法メニューの「参照式」から式を付け、下見の値が毎コマ式の答えになる。
func _reference_editor() -> void:
	var board := _board(_two_texts())
	board.select_track(1)
	await _settle()
	var menu := MovementMenuScript.new()
	menu.setup(board, "x")
	var index := menu.get_item_index(13)
	_check(menu.get_item_text(index) == "参照式" and not menu.is_item_disabled(index), "参照式の行が使える")
	_check(not menu.is_item_checked(index), "まだ式は無い")
	menu.id_pressed.emit(13)
	menu.free()
	await _settle()
	var dialog := board.find_child("StoryReferenceDialog", true, false) as Window
	_check(dialog != null and dialog.title == "参照式", "参照式の入力窓が開く")
	if dialog == null:
		board.free()
		return
	var history: int = board.get_edit_history().labels.size()
	dialog.fields[0].text = "above.X + "
	dialog.accept()
	_check(not dialog.is_queued_for_deletion() and not dialog.message.text.is_empty(), "途中で切れた式は理由を出して窓を残す")
	dialog.fields[0].text = "abovex.X"
	dialog.accept()
	_check(dialog.message.text.contains("無効な項目"), "知らない名前は無効な項目")
	dialog.fields[0].text = "above.X + $ / 2"
	dialog.accept()
	await _settle()
	var track: Dictionary = board._current()
	_check(track.get("ref_expr", {}).get("x") == "above.X + $ / 2", "帯の ref_expr に式が入る")
	_check(board.get_edit_history().labels.size() == history + 1 and board.get_edit_history().labels.back() == "参照式を変更", "履歴に一回")
	menu = MovementMenuScript.new()
	menu.setup(board, "x")
	_check(menu.is_item_checked(menu.get_item_index(13)), "式を付けた項目は印が付く")
	menu.free()
	# 上の物（直線移動）に毎コマ付いていく。$ は自分の式を付ける前の値（40）。
	for at in [0.0, 4.0, 6.0]:
		var expected := lerpf(300.0, 1100.0, at / 8.0) + 20.0
		_check(is_equal_approx(float(_pose(board.shot, "follow", at).x), expected), "%.0f 秒の X は上の物の X + 20" % at)
	_check(Cuts.validate(board.shot).is_empty(), "式を付けた演出も検査を通る")
	_check(board.undo_edit() and not board._current().has("ref_expr"), "元に戻すと式が外れる")
	_check(board.redo_edit() and board._current().has("ref_expr"), "やり直すと式が戻る")
	# 空にすると外れる。
	var reopened := MovementMenuScript.open_reference(board, board._current(), "x")
	_check(reopened.fields[0].text == "above.X + $ / 2", "入力窓に今の式が出る")
	reopened.fields[0].text = ""
	reopened.accept()
	await _settle()
	_check(not board._current().has("ref_expr"), "空にすると参照式を外す")
	_check(is_equal_approx(float(_pose(board.shot, "follow", 4.0).x), 40.0), "外すと元の値")
	board.free()
	await _settle()


# ゲーム側：保存した JSON を読み直して、再生と同じ sample() で計算する。
func _reference_game() -> void:
	var document := _two_texts()
	document.tracks[1]["ref_expr"] = {"x": "layer1.X - 100", "y": "@max(under.Y, 50) + X*0"}
	document.tracks[2]["ref_expr"] = {"x": "above2.X + above.$", "y": "above.y * 0 + 7"}
	document.layer_names = {"1": "主役"}
	var saved: Dictionary = JSON.parse_string(JSON.stringify(document))
	_check(Cuts.validate(saved).is_empty(), "保存した形で検査を通る")
	var early := _pose(saved, "follow", 1.0)
	_check(is_equal_approx(float(early.x), 300.0 + 100.0 - 100.0), "layer1.X で 1段目を指す")
	_check(is_equal_approx(float(early.y), 600.0), "1秒には下の物が無いので式を付ける前の値（失敗はそのまま）")
	var later := _pose(saved, "follow", 4.0)
	_check(is_equal_approx(float(later.y), 50.0), "下の物が出たら @max(under.Y, 50)")
	var third := _pose(saved, "third", 4.0)
	_check(is_equal_approx(float(third.x), 700.0 + 600.0), "above2.X と above.$（上の物の式も計算した値）")
	_check(is_equal_approx(float(third.y), 7.0), "項目のIDでも指せる")
	saved.tracks[1].ref_expr.x = "主役.X * 2"
	_check(is_equal_approx(float(_pose(saved, "follow", 0.0).x), 600.0), "段の名前で指せる")
	# 循環（2段目が3段目を、3段目が2段目を見る）でも止まらず、循環した先は式を付ける前の値。
	saved.tracks[1].ref_expr = {"x": "under.X + 1"}
	saved.tracks[2].ref_expr = {"x": "above.X + 1"}
	_check(is_equal_approx(float(_pose(saved, "follow", 4.0).x), 1.0 + 40.0 + 1.0), "循環しても計算が終わる")
	var broken := _two_texts()
	broken.tracks[1]["ref_expr"] = {"x": "1+"}
	_check(not Cuts.validate(broken).is_empty(), "形の崩れた式は検査で止める")
	broken.tracks[1]["ref_expr"] = {"text": "1"}
	_check(not Cuts.validate(broken).is_empty(), "数でない項目には付けられない")


# エイリアス：作る → ファイル → 追加メニューに並ぶ → 選ぶとカーソルの段・時刻に同じ物が出る。
func _alias() -> void:
	var document := _two_texts()
	document.tracks[1]["ref_expr"] = {"x": "above.X + 10"}
	var board := _board(document)
	await _settle()
	var count: int = board.shot.tracks.size()
	board._open_band_menu(1)
	await _settle()
	var menu := board.find_child("StoryBandMenu", true, false) as PopupMenu
	var at := _index(menu, "エイリアスを作成")
	_check(at >= 0 and not menu.is_item_disabled(at), "帯の右クリックの「エイリアスを作成」が使える")
	menu.index_pressed.emit(at)
	menu.hide()
	await _settle()
	var dialog := board.find_child("StoryAliasDialog", true, false) as Window
	_check(dialog != null and dialog.title == "エイリアスを作成", "エイリアスを作成の窓")
	if dialog == null:
		board.free()
		return
	_check(dialog.fields[1].text == Alias.DEFAULT_LABEL, "ラベルの既定")
	for bad in ["", "a/b", "テキスト"]:
		dialog.fields[0].text = bad
		dialog.accept()
		_check(not dialog.message.text.is_empty() and not dialog.is_queued_for_deletion(), "使えない名前は理由を出す：" + bad)
	dialog.fields[0].text = "付いていく"
	dialog.fields[1].text = "人物\\登場"
	dialog.accept()
	await _settle()
	var path := Alias.path_for("付いていく")
	_check(FileAccess.file_exists(path), "エイリアスのファイルができる")
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	_check(data is Dictionary and data.kind == "object" and data.tracks.size() == 1 and data.tracks[0].properties.text == "後", "中身は選んだ帯")
	_check(not FileAccess.get_file_as_string(path).contains("人物"), "ラベルはファイルに書かない")
	var list := Alias.entries()
	_check(list.size() == 1 and list[0].label == "人物\\登場", "一覧にラベル付きで並ぶ")
	# 追加メニュー：メディアオブジェクトを追加 → 人物 → 登場 → 付いていく。
	board._open_add_menu(4, 3.0)
	await _settle()
	var add := board.find_child("StoryAddObjectMenu", true, false) as PopupMenu
	var media := _sub(add, Alias.MEDIA)
	var people := _sub(media, "人物") if _index(media, "人物") >= 0 else null
	var arrive := _sub(people, "登場") if people != null and _index(people, "登場") >= 0 else null
	_check(arrive != null and _index(arrive, "付いていく") >= 0, "追加メニューのラベルの階層に並ぶ")
	if arrive != null:
		var item := _index(arrive, "付いていく")
		_check(not arrive.is_item_disabled(item), "選べる")
		arrive.index_pressed.emit(item)
	add.hide()
	await _settle()
	_check(board.shot.tracks.size() == count + 1, "帯が1本増える")
	var added: Dictionary = board._current()
	_check(added.get("layer") == 4 and is_equal_approx(float(added.start), 3.0) and is_equal_approx(float(added.end), 11.0), "右クリックした段・時刻に置く")
	_check(added.properties.text == "後" and added.properties.x == 40.0 and added.get("ref_expr", {}).get("x") == "above.X + 10", "同じ設定（参照式も）")
	_check(added.id != "follow" and board.get_edit_history().labels.back() == "エイリアスを追加", "新しいIDで、履歴に残る")
	# 同じ名前で作ると上書きを確かめる。「いいえ」なら入力に戻る。
	var second := Alias.open_create(board, {"lead": true})
	second.fields[0].text = "付いていく"
	second.fields[1].text = ""
	second.accept()
	await _settle()
	var confirm := board.find_child("StoryAliasOverwrite", true, false) as ConfirmationDialog
	_check(confirm != null and confirm.visible, "同じ名前なら上書きを確かめる")
	if confirm != null:
		confirm.get_cancel_button().pressed.emit()
		await _settle()
		var back := board.find_child("StoryAliasDialog", true, false) as Window
		_check(back != null and back.fields[0].text == "付いていく", "「いいえ」で名前の入力に戻る")
		_check(JSON.parse_string(FileAccess.get_file_as_string(path)).tracks[0].id == "follow", "「いいえ」ではファイルを変えない")
		if back != null:
			back.accept()
			await _settle()
			confirm = board.find_child("StoryAliasOverwrite", true, false) as ConfirmationDialog
			if confirm != null:
				confirm.get_ok_button().pressed.emit()
				await _settle()
	_check(JSON.parse_string(FileAccess.get_file_as_string(path)).tracks[0].id == "lead", "「はい」で上書き")
	_check(Alias.entries()[0].label == "", "ラベルを空にすると階層なし")
	# 一つ下のフォルダも読む。ラベルが無ければフォルダ名を階層にする。
	DirAccess.make_dir_recursive_absolute(ALIAS_DIR.path_join("戦闘"))
	DirAccess.copy_absolute(path, ALIAS_DIR.path_join("戦闘/切り込み.object"))
	DirAccess.make_dir_recursive_absolute(ALIAS_DIR.path_join("戦闘/深い"))
	DirAccess.copy_absolute(path, ALIAS_DIR.path_join("戦闘/深い/読まない.object"))
	list = Alias.entries()
	var names := list.map(func(entry: Dictionary) -> String: return entry.name)
	_check(names.has("切り込み") and not names.has("読まない"), "一つ下のフォルダまで読む")
	_check(list[names.find("切り込み")].label == "戦闘", "フォルダ名が既定の階層")
	board._open_add_menu(5, 0.0)
	await _settle()
	add = board.find_child("StoryAddObjectMenu", true, false) as PopupMenu
	media = _sub(add, Alias.MEDIA)
	_check(_index(media, "付いていく") >= 0 and _index(media, "戦闘") >= 0, "一覧の変化が次に開いたメニューに出る")
	add.hide()
	await _settle()
	var labels: Array = MenuOrder._labels(board, "object").labels
	_check(labels.has("付いていく") and labels.has("切り込み"), "オブジェクト追加メニューの設定にも並ぶ")
	board.free()
	await _settle()


# 移動方法のエイリアス：名前メニューの「エイリアスを作成」で今の区間の方法と設定を書き、
# 別の物の名前メニューに並んだものを選ぶと同じ方法・設定になる。
func _track_alias() -> void:
	var board := _board(_two_texts())
	board.select_track(1)
	await _settle()
	var menu := MovementMenuScript.new()
	menu.setup(board, "x")
	menu.id_pressed.emit(10)
	menu.free()
	var key: Array = board._current().keys.x[0]
	_check(key[2] == "repeat", "反復移動にする")
	key[3].period = 2.5
	key[3].range = 30.0
	menu = MovementMenuScript.new()
	menu.setup(board, "x")
	var create := menu.get_item_index(14)
	_check(menu.get_item_text(create) == "エイリアスを作成" and not menu.is_item_disabled(create) and not menu.is_item_checkable(create), "名前メニューの「エイリアスを作成」が使える")
	menu.id_pressed.emit(14)
	menu.free()
	await _settle()
	var dialog := board.find_child("StoryAliasDialog", true, false) as Window
	_check(dialog != null and dialog.fields[1].text == Alias.TRACK_LABEL, "移動方法の既定のラベル")
	if dialog == null:
		board.free()
		return
	dialog.fields[0].text = "直線移動"
	dialog.accept()
	_check(not dialog.message.text.is_empty(), "メニューにある名前は使えない")
	dialog.fields[0].text = "ゆっくり往復"
	dialog.accept()
	await _settle()
	var stored := Alias.load_track(Alias.path_for("ゆっくり往復", Alias.TRACK))
	_check(stored.get("method") == "repeat" and stored.settings.period == 2.5 and stored.settings.range == 30.0, ".track に方法と設定が入る")
	_check(Alias.entries().is_empty() and Alias.entries(Alias.TRACK).size() == 1, "物のエイリアスとは別に数える")
	# 別の物（1段目）の Y に使う。
	board.select_track(0)
	await _settle()
	menu = MovementMenuScript.new()
	menu.setup(board, "y")
	var folder := -1
	for i in menu.item_count:
		if menu.get_item_text(i) == Alias.TRACK_LABEL:
			folder = i
	var child: PopupMenu = menu.get_item_submenu_node(folder) if folder >= 0 else null
	_check(child != null and child.get_item_text(0) == "ゆっくり往復", "名前メニューのラベルの階層に並ぶ")
	if child != null:
		child.id_pressed.emit(child.get_item_id(0))
	menu.free()
	var lane: Array = board._current().get("keys", {}).get("y", [])
	_check(not lane.is_empty() and lane[0][2] == "repeat" and lane[0][3].period == 2.5 and lane[0][3].range == 30.0, "選ぶと同じ方法・設定になる")
	_check(board.get_edit_history().labels.back() == "移動方法を変更", "履歴に残る")
	board.free()
	await _settle()


func _index(menu: PopupMenu, label: String) -> int:
	for i in menu.item_count:
		if menu.get_item_text(i) == label:
			return i
	return -1


func _sub(parent: PopupMenu, label: String) -> PopupMenu:
	return parent.get_item_submenu_node(_index(parent, label))


func _clean() -> void:
	_remove(ALIAS_DIR)
	if FileAccess.file_exists(ALIAS_LABELS):
		DirAccess.remove_absolute(ALIAS_LABELS)


func _remove(folder: String) -> void:
	if not DirAccess.dir_exists_absolute(folder):
		return
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	for child in DirAccess.get_directories_at(folder):
		_remove(folder.path_join(child))
	DirAccess.remove_absolute(folder)
