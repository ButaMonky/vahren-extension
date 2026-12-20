# 実機2304の見出し右クリックから効果を登録し、図形に二通りの位置で再利用する。
# 効果ファイル・ラベル・メニューの表示設定は試験専用の場所に分ける。
extends "res://tests/editor_issue_1645_effect_selection.gd"

const Alias := preload("res://scripts/strategy/cutscene_alias.gd")
const AliasDialog := preload("res://scripts/strategy/cutscene_effect_alias_dialog.gd")
const Order := preload("res://scripts/strategy/cutscene_menu_order.gd")
const NAME := "調査2304色調"
const LABEL := "調査2304\\転換"


# 明るさ75の色調補正と元の値100とを区別する。
func _run() -> void:
	var old_directory := Alias.directory
	var old_labels := Alias.label_file
	var old_prefix := Order.prefix
	var folder := "user://effect_alias_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	Alias.directory = folder
	Alias.label_file = folder.path_join("labels.cfg")
	Order.prefix = folder.path_join("menu_")
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node("ScreenFit")
	if root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	root.size = Vector2i(1920, 1080)
	root.content_scale_size = root.size
	host = Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var items := []
	for label: String in ["色調補正", "ワイプ", "色調補正"]:
		var item := {"kind": Filters.EFFECT, "enabled": true}
		Filters.initialize(item, label)
		items.append(item)
	items[2].properties.filter_00_01 = 75.0
	host.edit_shot({"duration":8.0, "layer_order":"free", "tracks":[
		{"id":"circle","kind":Board.Cuts.FRAME_CLIP,"layer":1,"start":0.0,"end":4.0,
			"figure":{"type":"円","rounded":false},"properties":{"x":960.0,"y":540.0,"scale":1.0,"figure_size":100.0},
			"attached_effects":items}]})
	host.select_track(0)
	host.seek(1.0)
	await _settle()
	original = host.shot.duplicate(true)
	await _register_effect()
	var path := Alias.path_for(NAME, "effect")
	if FileAccess.file_exists(path):
		var digest := FileAccess.get_sha256(path)
		await _cancel_overwrite()
		await _append_alias()
		await _before_wipe()
		await _guard_targets()
		_check(FileAccess.get_sha256(path) == digest, "追加や編集で登録ファイルを変更しない")
	host.free()
	for file: String in [path, Alias.label_file, Order.file("object")]:
		if FileAccess.file_exists(file):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(file)) == OK, "試験用ファイルの削除 " + file.get_file())
	Alias.directory = old_directory
	Alias.label_file = old_labels
	Order.prefix = old_prefix
	if DirAccess.dir_exists_absolute(folder):
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(folder)) == OK, "試験用フォルダの削除")
	print("効果エイリアス 成功 %d 件、失敗 %d 件" % [passed, failed])
	quit(int(failed > 0))


# 通常のオブジェクトではなく、効果だけが名前とラベル付きで登録される。
func _register_effect() -> void:
	var history := host.get_edit_history().duplicate(true)
	await _context_action(2, "エイリアスを作成")
	var dialog := host.find_child("StoryEffectAliasDialog", true, false) as AliasDialog
	_check(dialog != null and dialog.visible, "末尾の効果から登録窓を開く")
	if dialog == null:
		return
	_check(dialog.title == "エイリアスを作成 - 色調補正" and dialog.size == Vector2i(393,105), "登録窓の題名と寸法 " + str(dialog.size))
	_check(dialog.fields.size() == 2 and dialog.fields[0].text.is_empty() and dialog.fields[1].text.is_empty(), "エイリアス名とラベルは空欄")
	print("入力欄 ",dialog.fields[0].get_rect(),dialog.fields[1].get_rect()," OK ",dialog.ok.get_rect())
	_check(dialog.fields[0].get_rect() == Rect2(81,12,300,25) and dialog.fields[1].get_rect() == Rect2(81,39,300,25), "入力欄の位置と寸法")
	_check(dialog.ok.get_rect() == Rect2(298,73,82,19), "OKの位置と寸法")
	var arrows := dialog.find_children("*","MenuButton",true,false)
	_check(arrows.size() == 2, "名前とラベルにドロップダウン")
	if arrows.size() == 2:
		var labels: PopupMenu = arrows[1].get_popup()
		_check(labels.item_count == 21 and labels.get_item_text(13) == "切り替え効果", "実機の標準ラベル21件")
		_choose(labels, "切り替え効果")
		_check(dialog.fields[1].text == "切り替え効果", "ラベルを選択")
	dialog.fields[0].grab_focus()
	dialog.fields[0].text = NAME
	dialog.fields[1].text = LABEL
	await _settle()
	var capture := OS.get_environment("EFFECT_ALIAS_PNG")
	if not capture.is_empty():
		_check(root.get_texture().get_image().save_png(capture) == OK, "名前とラベルを撮影")
	_check(not dialog.ok.disabled, "入力後はOKが有効")
	dialog.ok.pressed.emit()
	await _settle()
	_check(not is_instance_valid(dialog) or not dialog.visible, "登録窓を閉じる")
	var entries := Alias.entries("effect")
	_check(entries.size() == 1 and entries[0].name == NAME and entries[0].label == LABEL, "効果のラベルを復元")
	_check(FileAccess.file_exists(Alias.path_for(NAME, "effect")) and Alias.entries().is_empty(), "拡張子はeffectのみ")
	_check(host.shot == original and host.get_edit_history() == history, "登録時に作品と履歴を維持")


# 実機と同じ二段のラベルをたどる。
func _alias_menu(menu: PopupMenu) -> PopupMenu:
	var branch := menu
	for label: String in LABEL.split("\\"):
		var index := _index(branch, label)
		if index < 0 or branch.get_item_submenu_node(index) == null:
			_check(false, "ラベル " + label)
			return null
		branch = branch.get_item_submenu_node(index)
	_check(_index(branch, NAME) >= 0, "登録した名前を表示")
	return branch


# ＋では末尾に追加。複製側だけを編集して二段階で戻す。
func _append_alias() -> void:
	var plus := host._inspector._effects_menu()
	_check(_index(plus, "調査2304") == 15, "標準15分類の後に登録ラベル")
	var menu := _alias_menu(plus)
	if menu != null:
		_choose(menu, NAME)
	plus.free()
	await _settle()
	_check(_matches([0,1,2,2]), "末尾へ明るさ75の色調補正を追加")
	if not _matches([0,1,2,2]):
		return
	var effects: Array = host._current().attached_effects
	_check(not is_same(effects[2].filter_options, effects[3].filter_options), "選択肢を共有しない")
	var field := host._fields.find_child("StoryPropertyValue_attached_3_filter_00_01", true, false) as Range
	_check(field != null and field.value == 75.0, "追加した側の数値欄")
	if field != null:
		field.value = 51.0
		_check(effects[2].properties.filter_00_01 == 75.0 and effects[3].properties.filter_00_01 == 51.0, "追加側だけ変更")
		_check(host.undo_edit() and _matches([0,1,2,2]), "編集だけを取り消す")
	await _restore()


# 見出しからなら対象の直前に挿入し、登録時の設定を再び使う。
func _before_wipe() -> void:
	var point := await _point(1)
	_mouse_at(point, MOUSE_BUTTON_RIGHT, true)
	_mouse_at(point, MOUSE_BUTTON_RIGHT, false)
	await _settle()
	var context := host.find_child("StoryInspectorMenu", true, false) as PopupMenu
	_check(context != null and context.visible, "ワイプを右クリック")
	if context == null:
		return
	var menu := _alias_menu(_sub(context, "フィルタ効果を追加"))
	if menu != null:
		_choose(menu, NAME)
	context.hide()
	await _settle()
	_check(_matches([0,2,1,2]), "ワイプの直前に明るさ75を挿入")
	await _restore()


# メニュー表示後のロックと、音声への画像効果の混入を防ぐ。
func _guard_targets() -> void:
	var plus := host._inspector._effects_menu()
	var menu := _alias_menu(plus)
	var track := host._current()
	track.locked = true
	if menu != null and _index(menu, NAME) >= 0:
		menu.index_pressed.emit(_index(menu, NAME))
	track.erase("locked")
	plus.free()
	_check(host.shot == original, "ロック後は追加できない")
	var shot := original.duplicate(true)
	shot.tracks.append({"id":"sound","kind":"audio","layer":2,"start":0.0,"end":4.0,"source":"","properties":{}})
	host.edit_shot(shot)
	host.select_track(1)
	await _settle()
	plus = host._inspector._effects_menu()
	_check(_index(plus, "音声効果") >= 0 and _index(plus, "調査2304") < 0, "音声の候補に色調補正を含めない")
	plus.free()


# 別の効果で同じ名前を入力しても、上書きを断れば元の設定を維持する。
func _cancel_overwrite() -> void:
	await _context_action(0, "エイリアスを作成")
	var dialog := host.find_child("StoryEffectAliasDialog", true, false) as AliasDialog
	if dialog == null:
		_check(false, "再登録窓")
		return
	var buttons := dialog.find_children("*","MenuButton",true,false)
	var labels: PopupMenu = buttons[1].get_popup()
	_check(_index(labels, LABEL) >= 0, "保存した階層を候補に追加")
	dialog.fields[0].text = NAME
	dialog.accept()
	await _settle()
	var confirm := dialog._confirm
	_check(is_instance_valid(confirm) and confirm.visible, "上書きの確認")
	if is_instance_valid(confirm):
		confirm.hide()
		await _settle()
	_check(dialog.visible, "登録窓に戻る")
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	dialog.window_input.emit(event)
	await _settle()
	_check(not is_instance_valid(dialog) or not dialog.visible, "Escで登録を中止")
