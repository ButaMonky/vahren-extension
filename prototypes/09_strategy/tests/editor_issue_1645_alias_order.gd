# 実機2304の登録後の一覧。帯別名と効果別名が同名でも、設定と追加先を分ける。
extends "res://tests/editor_issue_1645_effect_alias.gd"

const UPDATED := "演出\\明るさ"
const BAND_FOLDER := "図形素材"


# 親の試験専用フォルダを使う。後続の見出し操作は元のラベルで検査する。
func _append_alias() -> void:
	var bands: Array[Dictionary] = [host._current().duplicate(true)]
	_check(Alias.save(NAME, BAND_FOLDER, bands).is_empty(), "効果と同名の帯を保存")
	await _settings_cycle()
	for file: String in [Alias.path_for(NAME), Order.file("object")]:
		if FileAccess.file_exists(file):
			_check(DirAccess.remove_absolute(ProjectSettings.globalize_path(file)) == OK, "専用の帯と並び設定を片付ける")
	await super._append_alias()


# 動かした行が設定画面を開き直した後も同じ効果を指すことを確かめる。
func _settings_cycle() -> void:
	for step in 4:
		var dialog := Order.open(host, "object")
		await _settle()
		var effect: Control
		var band: Control
		for row in dialog.rows.get_children():
			if row.get_child(1).text == NAME:
				if row.get_meta(&"menu_key", "") == "effect:" + NAME:
					effect = row
				else:
					band = row
		_check(effect != null and band != null, "同名の帯と効果が別々の行に表示される")
		if effect == null or band == null:
			dialog.hide()
			return
		_check(band.get_child(2).text == BAND_FOLDER and band.get_child(0).button_pressed, "帯の階層と表示を維持")
		if step == 0:
			_check(effect.get_child(2).text == LABEL, "登録した効果の階層を表示")
			var names_path := OS.get_environment("ALIAS_ORDER_ROWS")
			if not names_path.is_empty():
				var output := FileAccess.open(names_path, FileAccess.WRITE)
				if output != null:
					for entry in dialog.rows.get_children():
						output.store_line(entry.get_child(1).text)
					output.close()
				_check(output != null, "実機比較用の一覧を記録")
			dialog.search.text = "２３０４色調"
			dialog.search.text_changed.emit(dialog.search.text)
			_check(dialog.hits == [band, effect], "全角数字でも同名の二行が一致")
			dialog.search.get_parent().get_child(2).pressed.emit()
			_check(dialog.current == 1, "次の一致")
			dialog.search.get_parent().get_child(2).pressed.emit()
			_check(dialog.current == 0, "末尾から先頭に戻る")
			dialog.search.get_parent().get_child(1).pressed.emit()
			_check(dialog.current == 1, "前の一致")
			dialog.search.text = BAND_FOLDER
			dialog.search.text_changed.emit(BAND_FOLDER)
			_check(dialog.hits == [band], "ラベルだけで検索")
			effect.get_child(2).text = BAND_FOLDER
			effect.get_child(2).text_changed.emit(BAND_FOLDER)
			_check(dialog.hits == [band, effect], "ラベル変更で一致を追加")
			# 帯はメディア末尾、効果は全体の末尾にある。隣接させてから一行上げる。
			dialog.rows.move_child(effect, band.get_index() + 1)
			dialog._action(0, effect)
			_check(dialog.hits == [effect, band], "上に移動した順で一致")
			dialog.search.clear()
			dialog.search.text_changed.emit("")
			_check(dialog.hits.is_empty(), "検索解除")
			dialog.rows.move_child(effect, 0)
			dialog.scroll.scroll_vertical = 0
			effect.get_child(2).text = UPDATED
			await _settle()
			dialog.search.text = "調査2304"
			dialog.search.text_changed.emit(dialog.search.text)
			await _settle()
			_check(dialog.scroll.scroll_vertical == 0 and dialog.hits[0] == effect, "先頭の一致にスクロール")
			_check(effect.size.y == 21 and dialog.search.size == Vector2(530, 23), "実機の行高と検索欄")
			var capture := OS.get_environment("ALIAS_ORDER_PNG")
			if not capture.is_empty():
				_check(root.get_texture().get_image().save_png(capture) == OK, "先頭へ移動した効果を撮影")
			dialog.search.text = "グループ制御"
			dialog.search.text_changed.emit(dialog.search.text)
			await _settle()
			_check(dialog.hits.size() >= 2 and dialog.scroll.scroll_vertical == int(dialog.hits[0].position.y), "グループ制御の先頭行に移動")
			var ok := dialog.get_ok_button()
			print("OK ", ok.get_global_rect(), " 一覧 ", dialog.scroll.get_global_rect())
			if not capture.is_empty():
				_check(root.get_texture().get_image().save_png(capture.get_basename() + "-group.png") == OK, "実機と同じ検索語で撮影")
		else:
			_check(effect.get_index() == 0 and effect.get_child(2).text == UPDATED, "順序と新しい二階層を復元")
			_check(effect.get_child(0).button_pressed == (step != 2), "効果の表示状態を復元")
			if step == 3:
				dialog.hide()
				break
			dialog._action(2, effect)
		dialog.confirmed.emit()
		await _settle()
		_check(not dialog.visible and host.shot == original, "並び設定を保存しても作品は変わらない")
		var plus := host._inspector._effects_menu()
		_check(_index(plus, "調査2304") < 0 and _index(plus, BAND_FOLDER) < 0, "変更前の階層と帯は追加候補に混ぜない")
		if step == 1:
			_check(_index(plus, "演出") < 0, "非表示で空になる階層を除く")
		else:
			_check(_index(plus, "演出") == 0, "先頭の効果階層")
			if _index(plus, "演出") == 0:
				var leaf := _sub(_sub(plus, "演出"), "明るさ")
				_check(_index(leaf, NAME) == 0, "表示名に保存用の識別子を出さない")
				if step == 2:
					_choose(leaf, NAME)
		plus.free()
		await _settle()
		if step == 2:
			_check(_matches([0,1,2,2]), "再表示した効果を既存帯に追加")
			await _restore()
		_check_blank_menu()


# 空白側にはメディア用の帯だけが残り、効果の候補に同名の別名は出ない。
func _check_blank_menu() -> void:
	var tree: Array = JSON.parse_string(FileAccess.get_file_as_string(Order.BLANK_MENU))
	for entry: Variant in tree:
		if entry is Array and entry[0] in [Alias.MEDIA, "フィルタ効果を追加"]:
			var items := Order.object_tree(entry[0], Alias.extend_tree(entry[0], entry[1]))
			var found := {}
			Alias._collect(items, found)
			_check(found.has(NAME) == (entry[0] == Alias.MEDIA), "空白メニューの候補 " + entry[0])
