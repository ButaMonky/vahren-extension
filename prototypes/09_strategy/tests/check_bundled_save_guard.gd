extends SceneTree

var passed := 0
var failed := 0
const Guard := preload("res://scripts/strategy/bundled_path.gd")
const Doc := preload("res://scripts/strategy/scenario_authoring.gd")
const SAMPLE := "res://data/strategy/scenario.json"
const USER_PATH := "user://bundled_guard_user.json"
const TMP_PATH := "/tmp/bundled_guard_tmp.json"


func _initialize() -> void:
	call_deferred("_run")


func _fresh_editor() -> Node:
	var editor = load("res://scripts/strategy/strategy_map_editor.gd").new()
	root.add_child(editor)
	return editor


# 保存が別名保存（ファイル窓）へ進み、元ファイルが不変かを確かめる。
func _guarded(editor: Node, path: String, label: String) -> void:
	var before := FileAccess.get_sha256(SAMPLE)
	editor._set_document(path)
	editor.doc.data.bases[0].name = "上書き試験"
	editor.mark_dirty()
	var old := editor.get_children().size()
	editor._quick_save()
	await process_frame
	var dialog_shown := false
	for child in editor.get_children():
		if child is FileDialog and child.visible:
			dialog_shown = true
			child.hide()
			child.queue_free()
	_check(dialog_shown, "%s: 保存は別名保存へ" % label)
	_check(FileAccess.get_sha256(SAMPLE) == before, "%s: 元のハッシュ不変" % label)
	_check(editor._dirty, "%s: 未保存のまま" % label)


func _run() -> void:
	# 関数単体（Windows 表記は Linux でも文字列として試験）
	var win_root := "C:\\Work\\Proj\\prototypes\\09_strategy\\"
	_check(Guard.is_inside("C:\\Work\\Proj\\prototypes\\09_strategy\\data\\a.json", win_root, true), "Windows 絶対パス")
	_check(Guard.is_inside("c:/WORK/proj/Prototypes/09_Strategy/data/a.json", win_root, true), "大小文字・スラッシュ違い")
	_check(Guard.is_inside("C:\\Work\\Proj\\prototypes\\09_strategy\\x\\..\\data\\a.json", win_root, true), ".. を含む")
	_check(not Guard.is_inside("C:\\Work\\Proj\\prototypes\\09_strategy\\..\\other\\a.json", win_root, true), ".. で外へ出る")
	_check(not Guard.is_inside("C:\\Work\\Proj\\prototypes\\09_strategy_copy\\a.json", win_root, true), "前方一致だけの別フォルダー")
	_check(not Guard.is_inside("D:\\Work\\Proj\\prototypes\\09_strategy\\a.json", win_root, true), "別ドライブ")
	_check(not Guard.is_inside("/x/09_Strategy/a.json", "/x/09_strategy", false), "Linux は大小文字を区別")
	_check(not Guard.is_bundled(""), "空")
	_check(not Guard.is_bundled(USER_PATH), "user:// は対象外")

	var abs_root := ProjectSettings.globalize_path("res://").trim_suffix("/")
	var abs_sample := ProjectSettings.globalize_path(SAMPLE)
	var editor := _fresh_editor()
	await process_frame
	await _guarded(editor, SAMPLE, "(a) res://")
	await _guarded(editor, abs_sample, "(b) 絶対パス")
	var odd := abs_root + "/data/../data/strategy/./scenario.json"
	if OS.get_name() == "Windows":
		odd = odd.replace("/", "\\").to_upper()
	await _guarded(editor, odd, "(c) 表記違い")
	await _guarded(editor, "res://data/maps/../strategy/scenario.json", "(c) res:// と ..")

	# (d) 同梱外はふつうに上書き
	var data_doc = Doc.new()
	_check(data_doc.open(SAMPLE) == OK, "見本を開く")
	for path in [USER_PATH, TMP_PATH]:
		_check(data_doc.save(path) == OK, "複製を保存 %s" % path)
		_check(not Guard.is_bundled(path), "同梱外: %s" % path)
		editor._set_document(path)
		editor.doc.data.bases[0].name = "通常保存"
		editor.mark_dirty()
		editor._quick_save()
		await process_frame
		_check(not editor._dirty, "通常上書き %s" % path)
		# (f) 開き直して一致
		var again = Doc.new()
		again.open(path)
		_check(again.data.bases[0].name == "通常保存", "開き直して一致 %s" % path)
	# (e) 別名保存した後の保存は通常保存
	editor._set_document(SAMPLE)
	editor._save(TMP_PATH)
	_check(editor._path == TMP_PATH, "別名保存で保存先が移る")
	editor.doc.data.bases[0].name = "別名後"
	editor.mark_dirty()
	editor._quick_save()
	await process_frame
	_check(not editor._dirty, "別名保存後は通常保存")
	DirAccess.remove_absolute(TMP_PATH)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(USER_PATH))
	print("結果: 成功 %d / 失敗 %d" % [passed, failed])
	quit(1 if failed > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
