# #808：新しい地図の窓で名前・最初の地形・高さを選べ、説明が結果と合う。名前のない地図は保存したファイル名がタブ名になる。
extends SceneTree

var ok := 0
var ng := 0

func check(label: String, passed: bool) -> void:
	if passed: ok += 1
	else: ng += 1
	print("OK " if passed else "NG ", label)

func settle() -> void:
	for i in 4: await process_frame

func _initialize() -> void:
	await process_frame
	root.size = Vector2i(1920, 1080)
	var ed = load("res://scenes/editor.tscn").instantiate()
	root.add_child(ed)
	await settle()
	ed._new_dialog()
	await settle()
	var d: ConfirmationDialog = ed.find_child("NewMapDialog", true, false)
	check("新しい地図の窓が開く", d != null and d.visible)
	var note: Label = d.find_child("NewMapNote", true, false)
	check("草地なら自動の物の説明がある", note.text.contains("草地・高さ4") and note.text.contains("自動の物"))
	(d.find_child("NewMapName", true, false) as LineEdit).text = "城の試し"
	(d.find_child("NewMapWidth", true, false) as SpinBox).value = 20
	(d.find_child("NewMapHeight", true, false) as SpinBox).value = 16
	var terrain: OptionButton = d.find_child("NewMapTerrain", true, false)
	terrain.select(ed.NEW_MAP_TERRAINS.find("dirt"))
	terrain.item_selected.emit(terrain.selected)
	(d.find_child("NewMapLevel", true, false) as SpinBox).value = 70
	await settle()
	check("土の道・高さ70の説明（自動の物の説明はない）：" + note.text, note.text.contains("土の道・高さ70") and not note.text.contains("自動の物"))
	d.confirmed.emit()
	await settle()
	check("名前つきで作る", ed.map.name == "城の試し" and ed.docs[ed.doc_i].title().begins_with("城の試し"))
	check("大きさ・地形・高さ", ed.map.width == 20 and ed.map.height == 16 and ed.map.terrain[5] == "dirt" and ed.map.heights[5] == 70)
	ed.new_tab(10, 10)
	var path := OS.get_user_data_dir().path_join("new_map_dialog_test.json")
	ed._save(path)
	await settle()
	check("名前のない地図は保存したファイル名がタブ名になる（%s）" % ed.map.name, ed.map.name == "new_map_dialog_test" and ed.docs[ed.doc_i].title().begins_with("new_map_dialog_test"))
	DirAccess.remove_absolute(path)
	ed.queue_free()
	await settle()
	print("新しい地図の窓の試験：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
