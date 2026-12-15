# 実寸比較1642/帯表示2320 の figure.log、sound.log と効果分類の展開画像を照合。
extends "res://tests/editor_issue_1645_band_menu.gd"

const Alias := preload("res://scripts/strategy/cutscene_alias.gd")
const Order := preload("res://scripts/strategy/cutscene_menu_order.gd")
const FILTER := "オブジェクトにフィルタ効果を追加"
const PRESET := "オブジェクトにプリセットを適用"
const COMMON := ["切り取り", "コピー", "貼り付け", "削除", "複製", "分割", "",
	"左側に詰める", "切り取りして詰める", "切り出し", "長さを変更", "", "整列", "",
	"オブジェクト名を変更", FILTER, PRESET, "", "中間点を追加", "中間点を削除", "",
	"グループ化", "グループ解除", ""]
const VISUAL := ["上のオブジェクトでクリッピング", "クリッピングオブジェクト", "カメラ制御の対象", ""]
const LAST := ["エイリアスをファイルに保存", "エイリアスを作成"]
const CATEGORIES := ["色調整", "クリッピング", "ぼかし", "光効果", "装飾", "抽出", "変形", "加工",
	"オフスクリーン描画", "配置", "切り替え効果", "アニメーション効果", "仮想バッファ", "カメラ制御", "基本効果"]


func _run() -> void:
	var directory := Alias.directory
	var labels := Alias.label_file
	var prefix := Order.prefix
	# 登録済みの別名や並べ替え設定を読み込まず、初期状態で測る。
	Alias.directory = "user://band_layout_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	Alias.label_file = Alias.directory.path_join("labels.cfg")
	Order.prefix = Alias.directory.path_join("menu_")
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	await _settle()
	for kind: String in ["figure", "audio_buffer"]:
		var board := Board.new()
		root.add_child(board)
		board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		board.edit_shot({"duration": 8.0, "layer_order": "free", "tracks": []})
		board.add_track(kind)
		board.select_track(0)
		board.seek(0.5)
		await _settle()
		var original := board.shot.duplicate(true)
		await _layout(board, kind == "figure")
		_check(board.shot == original, "メニューの展開で作品を変更しない")
		board.free()
	Alias.directory = directory
	Alias.label_file = labels
	Order.prefix = prefix
	print("帯メニューの寸法 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


func _items(menu: PopupMenu) -> Array:
	var names := []
	for i in menu.item_count:
		names.append("" if menu.is_item_separator(i) else menu.get_item_text(i))
	return names


func _layout(board: Board, figure: bool) -> void:
	var title := "図形" if figure else "オーディオバッファ"
	_check(board._object_kind_name(board._current()) == title, title + " の初期状態")
	var menu := await _open(board, 0)
	menu.position = Vector2i(170, 54)
	var expected := COMMON + VISUAL + LAST if figure else COMMON + LAST
	_check(_items(menu) == expected, title + " の項目と区切り " + str(_items(menu)))
	var align := _sub(menu, "整列")
	_check(align.item_count == 8 and align.is_item_separator(3) and align.is_item_separator(6), "整列は3件目と5件目の後を区切る")
	for label in ["貼り付け", "切り出し", "整列", "中間点を削除", "グループ化", "グループ解除"]:
		_check(_disabled(menu, label), title + " で無効 " + label)
	if figure:
		_check(menu.is_item_checked(_index(menu, "カメラ制御の対象")), "図形のカメラ制御の対象にチェック")
	var preset := _index(menu, PRESET)
	var child := menu.get_item_submenu_node(preset) if preset >= 0 else null
	_check(child != null and child.item_count == 0 and menu.is_item_disabled(preset), "未対応のプリセットは空の無効な階層")
	var index := _index(menu, FILTER)
	var effects := menu.get_item_submenu_node(index) if index >= 0 else null
	_check(effects != null, title + " の効果分類")
	if effects == null:
		menu.hide()
		return
	menu.set_focused_item(index)
	var key := InputEventKey.new()
	key.keycode = KEY_RIGHT
	key.pressed = true
	root.push_input(key, true)
	await create_timer(0.35).timeout
	await _settle()
	var size := Vector2i(362, 888 if figure else 772)
	print(title, " 親 ", menu.size, " 分類 ", effects.size)
	_check(menu.visible and menu.position == Vector2i(170, 54) and menu.size == size, title + " の位置と寸法")
	_check(effects.visible and _items(effects) == (CATEGORIES if figure else ["音声効果"]), title + " の分類と順序")
	if figure:
		_check(effects.size == Vector2i(260, 531), "図形の効果分類の寸法")
		var path := OS.get_environment("BAND_LAYOUT_PNG")
		if not path.is_empty():
			_check(root.get_texture().get_image().save_png(path) == OK, "図形の効果分類を記録")
	else:
		_check(effects.size == Vector2i(204, 41), "音声効果1行の実機寸法")
	menu.hide()
	await _settle()
