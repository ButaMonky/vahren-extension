# 素材ライブラリの物を一括検査し、報告（Markdown）を書き出す道具。
#   godot --headless --path prototypes/09_strategy --script res://tools/object_library_report.gd -- [書き出す先.md]
# 書き出す先を省くと画面に出す。直す所（error）が1つでもあれば終了コード 1。
extends SceneTree

const Audit := preload("res://scripts/editor/object_library_audit.gd")


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	var t0 := Time.get_ticks_msec()
	var result := Audit.run()
	var text := Audit.markdown(result)
	if args.is_empty():
		print(text)
	else:
		var f := FileAccess.open(args[0], FileAccess.WRITE)
		f.store_string(text)
		f.close()
		print("書き出しました：", args[0])
	var errors: int = (result.problems as Array).filter(func(p: Dictionary) -> bool: return p.level == "error").size()
	print("物 %d・問題 %d（直す所 %d）・%d ms" % [result.objects, result.problems.size(), errors, Time.get_ticks_msec() - t0])
	quit(int(errors > 0))
