# #730：試験のときは自動保存の置き場所を実行ごとに分け、前に止めた試験の自動保存で「復元できる作業」の窓が開かない。
extends SceneTree

var ok := 0
var ng := 0


func check(label: String, got, want) -> void:
	if got == want:
		ok += 1
		print("OK ", label)
	else:
		ng += 1
		print("NG ", label, "　結果=", got, "　期待=", want)


func settle() -> void:
	for frame in 3:
		await process_frame


func _initialize() -> void:
	var default_dir := ProjectSettings.globalize_path("user://autosave")
	DirAccess.make_dir_recursive_absolute(default_dir)
	# 止めた試験が残したような印（動いていない番号）と自動保存を、ふだんの置き場所に置く。
	var stale_mark := default_dir.path_join("running-999999.mark")
	var leftover := FileAccess.open(stale_mark, FileAccess.WRITE)
	leftover.store_string("0")
	leftover.close()
	# 古い試験の置き場所（さわられていない）を作る。古さは定数より古い時刻の印で表す。
	var old_folder := ProjectSettings.globalize_path("user://autosave-test/999998")
	DirAccess.make_dir_recursive_absolute(old_folder)
	var editor = load("res://scenes/editor.tscn").instantiate()
	var service = editor.autosave
	check("試験として起動している", service.running_as_test(), true)
	root.add_child(editor)
	await settle()
	check("試験では置き場所を実行ごとに分ける", service.directory, "user://autosave-test/%d" % OS.get_process_id())
	check("分けた印が付く", service.isolated, true)
	check("ふだんの置き場所の残り物では復元の窓を開かない", is_instance_valid(service.recovery) and service.recovery.visible, false)
	check("ふだんの置き場所の残り物はそのまま（ユーザーの物はさわらない）", FileAccess.file_exists(stale_mark), true)
	check("自分の置き場所に動いている印", FileAccess.file_exists(service.marker), true)
	check("さわられていない古い試験の置き場所は消える（中身が無い＝最終更新 0）", DirAccess.dir_exists_absolute(old_folder), false)
	var own := ProjectSettings.globalize_path(service.directory)
	editor.queue_free()
	await settle()
	check("終わったら自分の置き場所を消す", DirAccess.dir_exists_absolute(own), false)
	DirAccess.remove_absolute(stale_mark)
	print("試験の自動保存の分離：成功 %d、失敗 %d" % [ok, ng])
	quit(0 if ng == 0 else 1)
