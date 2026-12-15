# 図形の末尾にある色調補正を右クリックし、実機2294の並びと2301の初期化を調べる。
# 初期値はこの試験だけのファイルに保存し、作品の履歴と区別する。
extends "res://tests/editor_issue_1645_effect_selection.gd"

const Context := preload("res://scripts/strategy/cutscene_effect_context.gd")
const RESET := "設定を初期化"
const SAVE := "現在の設定を初期値にする"
const STANDARD := "初期値を標準に戻す"
const HEADER := [
	"フィルタ効果を追加", "フィルタ効果を削除", "", "切り取り", "コピー", "貼り付け", "",
	"以降を切り取り", "以降をコピー", "", RESET, "設定を保存", "", "エイリアスを作成", "",
	"全ての項目を折りたたみ/展開", "", "オプション", "ウィンドウ配置",
]


# 既定値100と変更後75を同じ帯に置く。
func _run() -> void:
	var previous := Context.path
	var path := "user://effect_context_%d_%d.cfg" % [OS.get_process_id(), Time.get_ticks_usec()]
	Context.path = path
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
	await _inspect_header()
	await _defaults_roundtrip()
	await _insert_before()
	await _protect_locked()
	host.free()
	Context.path = previous
	if FileAccess.file_exists(path):
		_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(path)) == OK, "試験用初期値を片付ける")
	print("効果見出しメニュー 成功 ", passed, " 失敗 ", failed)
	quit(int(failed > 0))


# 実際の見出しにマウスを合わせ、右ボタンで開く。
func _header_menu(index: int) -> PopupMenu:
	var point := await _point(index)
	_mouse_at(point, MOUSE_BUTTON_RIGHT, true)
	_mouse_at(point, MOUSE_BUTTON_RIGHT, false)
	await _settle()
	return host.find_child("StoryInspectorMenu", true, false) as PopupMenu


# 空文字のコマンドと区切り線を区別する。
func _labels(menu: PopupMenu) -> Array:
	var result := []
	for i in menu.item_count:
		if menu.is_item_separator(i):
			result.append("")
		else:
			var text := menu.get_item_text(i)
			result.append(text if not text.is_empty() else "（空項目）")
	return result


# 6本の区切りと保存配下の区切りは実機の位置で照合する。
func _inspect_header() -> void:
	var menu := await _header_menu(2)
	_check(menu != null and menu.visible, "末尾の効果見出しから開く")
	if menu == null:
		return
	print("効果見出しメニュー 位置 ", menu.position, " 寸法 ", menu.size, " 実機 345×527")
	_check(menu.size == Vector2i(345,527), "見出しメニューの実測寸法")
	_check(_labels(menu) == HEADER, "項目の順序と区切り6本 " + str(_labels(menu)))
	_check(_index(menu, "オブジェクトの入力切替") < 0 and _index(menu, "オブジェクトの出力切替") < 0, "入出力切替を含めない")
	_check(_sub(menu, "フィルタ効果を追加").item_count == 15, "図形の効果15分類")
	var save := _sub(menu, "設定を保存")
	save.reset_size()
	print("保存の寸法 ",save.size)
	_check(save.size == Vector2i(330,87), "保存の実測寸法")
	_check(_labels(save) == [SAVE, "", STANDARD], "保存配下の順序と区切り")
	_check(not _disabled(save, SAVE) and not _disabled(save, STANDARD), "初期値の保存と標準復帰が有効")
	_check(_disabled(menu, "貼り付け") and not _disabled(menu, RESET), "未コピー時の貼り付けと初期化")
	var path := OS.get_environment("EFFECT_CONTEXT_PNG")
	if not path.is_empty():
		_check(root.get_texture().get_image().save_png(path) == OK, "効果見出しメニューを撮影")
	_choose(menu, RESET)
	menu.hide()
	await _settle()
	_check(_matches([0, 1, 0]), "選んだ色調補正だけ明るさ100に初期化")
	await _restore()


# 保存・標準復帰は既存の帯も作品の履歴も変更しない。
func _save_action(label: String) -> void:
	var history := host.get_edit_history().duplicate(true)
	var menu := await _header_menu(2)
	_check(menu != null, label + "のメニュー")
	if menu == null:
		return
	_choose(_sub(menu, "設定を保存"), label)
	menu.hide()
	await _settle()
	_check(host.shot == original and host.get_edit_history() == history, label + "で作品と履歴を維持")


# 既存効果と同じ種類を追加し、初期値の反映と取消を確認する。
func _append_at_default(source: int) -> void:
	var plus := host._inspector._effects_menu()
	_choose(_sub(plus, "色調整"), "色調補正")
	plus.free()
	await _settle()
	_check(_matches([0, 1, 2, source]), "追加した色調補正の初期値")
	await _restore()


# 保存した明るさ75を、追加時にも既存の効果の初期化にも使う。
func _defaults_roundtrip() -> void:
	await _save_action(SAVE)
	_check(FileAccess.file_exists(Context.path), "試験専用の設定ファイルに保存")
	await _append_at_default(2)
	await _context_action(0, RESET)
	_check(_matches([2, 1, 2]), "先頭の初期化に保存した75を使う")
	await _restore()
	await _save_action(STANDARD)
	await _append_at_default(0)
	await _context_action(2, RESET)
	_check(_matches([0, 1, 0]), "標準復帰後は100に初期化")
	await _restore()


# 開いた後に鍵が掛かった場合もメニューから変更できない。
func _protect_locked() -> void:
	var menu := await _header_menu(2)
	if menu == null:
		_check(false, "ロック前に開く")
		return
	var track := host._current()
	track.locked = true
	var history := host.get_edit_history().duplicate(true)
	menu.index_pressed.emit(_index(menu, RESET))
	menu.hide()
	await _settle()
	track.erase("locked")
	_check(host.shot == original and host.get_edit_history() == history, "ロック後の初期化を拒否")


# 実機のright3.aup2と同じくワイプの前へ。折り畳みはワイプに追従する。
func _insert_before() -> void:
	var panel := host._inspector
	panel.groups.attached_1.button.pressed.emit()
	await _settle()
	var menu := await _header_menu(1)
	_check(menu != null, "ワイプの右クリック")
	if menu == null:
		return
	_choose(_sub(_sub(menu, "フィルタ効果を追加"), "色調整"), "グラデーション")
	menu.hide()
	await _settle()
	var entries: Array = host._current().attached_effects
	_check(entries.map(func(e): return e.filter_name) == ["色調補正","グラデーション","ワイプ","色調補正"], "ワイプの直前に挿入")
	_check(panel.folded.get("attached_2", false) and not panel.folded.get("attached_1", false), "ワイプだけ閉じる")
	await _restore()
	_check(panel.folded.get("attached_1", false), "取消でワイプの開閉も復元")
