extends SceneTree

const Terms := preload("res://scripts/editor/editor_terms.gd")
var passed := 0
var failed := 0


func check(ok: bool, title: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG: " + title)
	return ok


func done(title: String) -> void:
	print("%s　成功 %d、失敗 %d" % [title, passed, failed])
	quit(int(failed > 0))



func _initialize() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(Terms.TERMS_PATH))
	var prior := Terms.style()
	var path := "user://terms-test-%d.json" % Time.get_ticks_usec()
	for id: String in data.terms:
		var entry: Dictionary = data.terms[id]
		check(entry.has("aviutl") and entry.has("ae"), "両方の呼び名 " + id)
		for style: String in data.styles:
			Terms.set_style(style, path)
			check(Terms.text(id) == entry[style], "切り替えた呼び名 " + id)
	check(Terms.text("missing.term") == "missing.term", "定義にない語はIDのまま")
	var saved: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(path))
	check(saved.term_style == "ae", "選んだ呼び名が個人設定に保存される")
	var source := FileAccess.get_file_as_string("res://scripts/strategy/cutscene_editor.gd")
	for id: String in data.terms:
		if id.begins_with("motion.") or id.begins_with("marker.") or id.begins_with("track."):
			for label: String in data.terms[id].values():
				check(not ('"' + label + '"') in source, "画面表示で直書きせずに用語表から引く " + id)
	Terms.set_style(prior, path)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	done("演出の呼び名")
