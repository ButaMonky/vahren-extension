# 復元できる作業の窓の使いやすさ（#610）：名前・元のファイル・大きさ・新しさ・縮小絵・捨てる前の確認。
extends SceneTree

const Autosave := preload("res://scripts/editor/autosave.gd")

var passed := 0
var failed := 0


func check(label: String, ok: bool) -> void:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ", label)


func _initialize() -> void:
	call_deferred("_run")


func _run() -> void:
	var folder := ProjectSettings.globalize_path("user://recovery-ux-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(folder)
	# 平らな地図の縮小絵が真っ黒にならない。
	var flat := {"height": ["0000", "0000"]}
	var picture := Autosave.thumbnail(flat, Vector2i(2, 2))
	check("平らな地図でも縮小絵は真っ黒にならない", picture.get_pixel(10, 10).get_luminance() > 0.2)
	var hill := {"height": ["0010", "1020"]}
	var shaded := Autosave.thumbnail(hill, Vector2i(2, 2))
	check("高い所ほど明るい", shaded.get_pixel(50, 35).get_luminance() > shaded.get_pixel(2, 2).get_luminance())
	# 同じ大きさ・同じ高さでも、地形が違えば絵が違う。
	var colors := {"grass": Color("#5f9e4c"), "snow": Color("#eef2f6")}
	var grass := {"height": ["0404", "0404"], "terrain_palette": {"g": "grass"}, "terrain": ["gg", "gg"]}
	var snow := {"height": ["0404", "0404"], "terrain_palette": {"s": "snow"}, "terrain": ["ss", "ss"]}
	check("同じ高さでも草地と雪原の地図は絵で見分けられる",
		Autosave.thumbnail(grass, Vector2i(2, 2), colors).get_pixel(20, 20) != Autosave.thumbnail(snow, Vector2i(2, 2), colors).get_pixel(20, 20))
	# 元のファイルより新しい自動保存。
	var source := folder.path_join("valley.json")
	_write(source, "{}")
	OS.delay_msec(1100)
	var work := folder.path_join("doc1-1-1.work.json")
	_write(work, "{}")
	_write(work.trim_suffix(".work.json") + ".meta", JSON.stringify({"name": "嵐の谷", "source": source, "size": [16, 12]}))
	var info: Dictionary = Autosave.describe(work)
	check("名前・元のファイル・大きさを出す", info.text.begins_with("嵐の谷") and info.text.contains("元：valley.json")
		and info.text.contains("16×12 マス"))
	check("保存した版より新しいと分かる", info.newer and info.text.contains("保存した版より新しい"))
	check("ツールチップに元のファイルの場所", info.tooltip.contains(source))
	# 名前がなければ元のファイル名で補う。元のファイルより古い・見つからない場合も結果を出す。
	var nameless := folder.path_join("doc5-1-1.work.json")
	_write(nameless, "{}")
	_write(nameless.trim_suffix(".work.json") + ".meta", JSON.stringify({"name": "", "source": source, "size": [4, 4]}))
	OS.delay_msec(1100)
	_write(source, "{\"later\": true}")
	var older: Dictionary = Autosave.describe(nameless)
	check("名前がなければ元のファイル名で補う", older.text.begins_with("valley"))
	check("元のファイルより古い自動保存はそう出す", older.text.contains("保存した版より古い") and not older.newer)
	var lost := folder.path_join("doc6-1-1.work.json")
	_write(lost, "{}")
	_write(lost.trim_suffix(".work.json") + ".meta", JSON.stringify({"name": "消えた谷", "source": folder.path_join("gone.json"), "size": [4, 4]}))
	check("元のファイルが見つからなければそう出す", Autosave.describe(lost).text.contains("元のファイルが見つかりません"))
	var old := folder.path_join("doc2-1-1.work.json")
	_write(old, "{}")
	_write(old.trim_suffix(".work.json") + ".meta", "古い形式の名前")
	var legacy: Dictionary = Autosave.describe(old)
	check("古い形式の名前だけの記録も読め、元のファイルは「記録なし」", legacy.text.begins_with("古い形式の名前")
		and legacy.text.contains("記録なし") and not legacy.text.contains("まだ保存していない"))
	var unsaved := folder.path_join("doc3-1-1.work.json")
	_write(unsaved, "{}")
	_write(unsaved.trim_suffix(".work.json") + ".meta", JSON.stringify({"name": "新しい地図", "source": "", "size": [8, 8]}))
	check("新しい形式で保存先が空なら「まだ保存していない地図」", Autosave.describe(unsaved).text.contains("まだ保存していない地図"))
	var broken := folder.path_join("doc4-1-1.work.json")
	_write(broken, "{}")
	_write(broken.trim_suffix(".work.json") + ".meta", "{\"name\": \"途中で切れ")
	check("壊れた記録でも読み取りを止めない", not Autosave.describe(broken).text.is_empty())
	# 同じ地図の古い自動保存（doc1 の古い版）。一覧では一番新しいものにまとめる。
	var older_work := folder.path_join("doc1-0-1.work.json")
	_write(older_work, "{}")
	_write(older_work.trim_suffix(".work.json") + ".meta", JSON.stringify({"name": "嵐の谷", "source": source, "size": [16, 12]}))
	check("ファイル名から地図のまとまりを取り出す", Autosave.group_of("doc1-0-1.work.json") == "doc1"
		and Autosave.group_of("a-b-12-34.work.json") == "a-b")
	# 窓：捨てる前に確認。
	var editor = load("res://scenes/editor.tscn").instantiate()
	root.add_child(editor)
	for i in 3:
		await process_frame
	var service = editor.autosave
	if is_instance_valid(service.recovery):
		service.recovery.hide()
		await process_frame
	service.directory = folder
	service.open_list(false)
	await process_frame
	var list := service.recovery.find_child("RecoveryList", true, false) as ItemList
	check("一覧に6件の作業が並ぶ", list != null and list.item_count == 6)
	var grouped := -1
	for i in list.item_count:
		if list.get_item_text(i).begins_with("嵐の谷"):
			grouped = i
	check("同じ地図の古い自動保存は1行にまとめ、件数を出す", grouped >= 0 and list.get_item_text(grouped).contains("古い自動保存 1件"))
	var prune := service.recovery.find_child("RecoveryPrune", true, false) as Button
	var prune_confirm := service.recovery.find_child("RecoveryPruneConfirm", true, false) as ConfirmationDialog
	check("古い自動保存をまとめて捨てるボタンがある", prune != null and not prune.disabled)
	prune.pressed.emit()
	await process_frame
	check("まとめて捨てる前に確認を出す", prune_confirm.visible and FileAccess.file_exists(older_work))
	prune_confirm.hide()
	prune_confirm.confirmed.emit()
	check("確認すると古い自動保存だけ捨て、新しいものは残す", not FileAccess.file_exists(older_work)
		and FileAccess.file_exists(work) and prune.disabled and not list.get_item_text(grouped).contains("古い自動保存"))
	var later := service.recovery.find_child("RecoveryLaterNote", true, false) as Label
	check("手で開いた一覧では、次回の再表示を約束しない", later != null and later.text.contains("自動保存から開く")
		and not later.text.contains("もう一度聞きます"))
	var legacy_index := -1
	for i in list.item_count:
		if list.get_item_text(i).begins_with("古い形式の名前"):
			legacy_index = i
	check("古い版の行は絵を出さず、古い版と分かる", legacy_index >= 0 and list.get_item_icon(legacy_index) == null
		and list.get_item_text(legacy_index).contains("古い版"))
	var discard: Button = null
	for button: Button in service.recovery.find_children("*", "Button", true, false):
		if button.text == "捨てる…":
			discard = button
	var confirm := service.recovery.find_child("RecoveryDiscardConfirm", true, false) as ConfirmationDialog
	discard.pressed.emit()
	await process_frame
	check("捨てる前に確認を出す", confirm.visible and list.item_count == 6)
	confirm.hide()
	confirm.canceled.emit()
	check("やめると捨てない", list.item_count == 6)
	discard.pressed.emit()
	await process_frame
	confirm.hide()
	confirm.confirmed.emit()
	check("捨てるを押すと一覧から消える", list.item_count == 5)
	service.recovery.hide()
	await process_frame
	editor.queue_free()
	await process_frame
	for file in DirAccess.get_files_at(folder):
		DirAccess.remove_absolute(folder.path_join(file))
	DirAccess.remove_absolute(folder)
	print("復元できる作業の窓　成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _write(path: String, text: String) -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	file.store_string(text)
	file.close()
