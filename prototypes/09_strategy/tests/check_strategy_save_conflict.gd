extends SceneTree

var passed := 0
var failed := 0
const PATH := "user://save_conflict_test.json"
const Doc := preload("res://scripts/strategy/scenario_authoring.gd")


func _initialize() -> void:
	call_deferred("_run")


func _dialog(editor: Node) -> ConfirmationDialog:
	return editor.get_node_or_null("StrategySaveConflict") as ConfirmationDialog


func _fresh(editor: Node) -> void:
	var d := _dialog(editor)
	if d != null:
		d.hide()
		d.free()
	editor._conflict_dialog = null


# 別の作者ドキュメントで同じファイルを開き、名前だけ変えて先に保存する。
func _external_edit(label: String) -> void:
	var other = Doc.new()
	_check(other.open(PATH) == OK, "別経路で開く")
	other.data.bases[0].name = label
	_check(other.save(PATH) == OK, "別経路で保存")


func _run() -> void:
	var script: Script = load("res://scripts/strategy/strategy_map_editor.gd")
	var editor = script.new()
	root.add_child(editor)
	await process_frame
	_check(editor.doc.save(PATH) == OK, "試験用に保存")
	editor._set_document(PATH)
	# (e) 外部変更なし: 確認なしで保存、続けてもう一度も出ない
	editor.doc.data.bases[0].name = "自分の編集1"
	editor.mark_dirty()
	editor._quick_save()
	await process_frame
	_check(_dialog(editor) == null and not editor._dirty, "外部変更なしは確認なしで保存")
	editor.doc.data.bases[0].name = "自分の編集2"
	editor.mark_dirty()
	editor._quick_save()
	await process_frame
	_check(_dialog(editor) == null and not editor._dirty, "続けて保存しても確認は出ない")
	# (f) 開き直すと一致
	var reopened = Doc.new()
	reopened.open(PATH)
	_check(reopened.data.bases[0].name == "自分の編集2", "保存して開き直すと一致")
	# (a) 外部更新 → Ctrl+S で確認
	_external_edit("先に保存")
	var theirs := FileAccess.get_sha256(PATH)
	editor.doc.data.bases[0].name = "自分の編集3"
	editor.mark_dirty()
	editor._quick_save()
	await process_frame
	_check(_dialog(editor) != null, "外部更新後の保存で確認が出る")
	_check(FileAccess.get_sha256(PATH) == theirs, "確認中はファイルは不変")
	# (d) やめる
	_dialog(editor).canceled.emit()
	await process_frame
	_check(_dialog(editor) == null and FileAccess.get_sha256(PATH) == theirs
		and editor._dirty and editor.doc.data.bases[0].name == "自分の編集3", "やめるで何も変わらない")
	# (b) 別名で保存: 確認の［別名で保存…］は名前を付けて保存の窓を開く。ファイルは不変・編集は保持
	editor._quick_save()
	await process_frame
	_dialog(editor).confirmed.emit()
	await process_frame
	var has_file_dialog: bool = editor.get_children().any(func(c): return c is FileDialog)
	_check(has_file_dialog, "別名で保存は保存窓を開く")
	_check(FileAccess.get_sha256(PATH) == theirs and editor._dirty
		and editor.doc.data.bases[0].name == "自分の編集3", "別名の選択前も先のファイルと編集は保たれる")
	var alt := "user://save_conflict_alt.json"
	editor._save(alt)
	var a = Doc.new()
	a.open(alt)
	var o = Doc.new()
	o.open(PATH)
	_check(a.data.bases[0].name == "自分の編集3" and o.data.bases[0].name == "先に保存"
		and FileAccess.get_sha256(PATH) == theirs, "別名保存で両方が残る")
	# 別名保存後は新しい保存先が基準になり、確認は出ない
	editor.doc.data.bases[0].name = "別名の続き"
	editor.mark_dirty()
	editor._quick_save()
	await process_frame
	_check(_dialog(editor) == null and not editor._dirty, "別名保存後は新しい保存先で通常保存")
	# (c) このまま上書き
	editor._set_document(PATH)
	_external_edit("先に保存2")
	editor.doc.data.bases[0].name = "上書きする"
	editor.mark_dirty()
	editor._quick_save()
	await process_frame
	_check(_dialog(editor) != null, "再び確認が出る")
	_dialog(editor).custom_action.emit(&"overwrite")
	await process_frame
	var w = Doc.new()
	w.open(PATH)
	_check(w.data.bases[0].name == "上書きする" and not editor._dirty, "このまま上書きで書き込む")
	editor.doc.data.bases[0].name = "上書き後"
	editor.mark_dirty()
	editor._quick_save()
	await process_frame
	_check(_dialog(editor) == null and not editor._dirty, "上書き後は確認なし")
	# ファイルが消えた場合
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PATH))
	editor.doc.data.bases[0].name = "消えた後"
	editor.mark_dirty()
	editor._quick_save()
	await process_frame
	_check(_dialog(editor) != null and not FileAccess.file_exists(PATH), "ファイルが消えていたら確認が出る")
	_dialog(editor).canceled.emit()
	await process_frame
	# 試遊からの戻り: 指紋を引き継ぐ
	var session: Dictionary = editor.work_session()
	_check(session.has("disk_hash"), "セッションに指紋を含む")
	editor.doc.save(PATH)
	var e2 = script.new()
	e2.initial_data = editor.doc.data.duplicate(true)
	e2.initial_session = session
	root.add_child(e2)
	await process_frame
	e2.doc.data.bases[0].name = "戻り後"
	e2.mark_dirty()
	e2._quick_save()
	await process_frame
	_check(e2.get_node_or_null("StrategySaveConflict") != null, "試遊から戻っても指紋を引き継ぎ確認が出る")
	var e3 = script.new()
	var s2 := session.duplicate()
	s2.erase("disk_hash")
	e3.initial_data = editor.doc.data.duplicate(true)
	e3.initial_session = s2
	root.add_child(e3)
	await process_frame
	e3.mark_dirty()
	e3._quick_save()
	await process_frame
	_check(e3.get_node_or_null("StrategySaveConflict") == null, "指紋なしの戻りは比較しない")
	print("save_conflict: passed=%d failed=%d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("FAIL: ", label)
