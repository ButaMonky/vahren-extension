# 同じ位置の別個体、同じ物の複数再生、終了後の瓦礫を全探索と比較する。
extends SceneTree

const View := preload("res://scripts/battle_view.gd")


func _initialize() -> void:
	var view := View.new()
	view._break_clips["clip"] = {"frames":range(9)}
	var failures := 0
	for n in [1, 11, 12, 32, 128, 512]:
		var objects := []
		view._break_plays.clear()
		for j in n * 2:
			var ob := {"id":"tree", "state":"broken", "def":{"break_anim":"clip"}, "x":floori(j * 0.5) - 4, "y":2.5}
			objects.append(ob)
			if j % 2 == 0:
				view._break_plays.append({"ob":ob, "clip_id":"clip", "frame":j % 7})
		# 同一個体の最初の再生が優先され、置換済みなら元の連番を参照する。
		objects[0]._initial_id = "before"
		view._break_plays[0].clip_id = "first"
		var plain := []
		var indexed := []
		for k in 5:
			var expected := []
			var actual := []
			var start := Time.get_ticks_usec()
			for ob in objects: expected.append(view.ob_key(ob))
			var middle := Time.get_ticks_usec()
			view._index_break_plays()
			for ob in objects: actual.append(view.ob_key(ob))
			if view._break_at.is_empty() != (n < 12): failures += 1
			view._break_at.clear()
			var finish := Time.get_ticks_usec()
			if actual != expected or actual[0] != "@break/first/0" or actual[1] != "@break/clip/8": failures += 1
			plain.append(middle - start)
			indexed.append(finish - middle)
		view._break_plays.append({"ob":objects[0], "clip_id":"later", "frame":7})
		view._index_break_plays()
		if view.ob_key(objects[0]) != "@break/first/0": failures += 1
		view._break_at.clear()
		plain.sort()
		indexed.sort()
		print("BREAK_INDEX ", n, " ", plain[2], " ", indexed[2])
	view.free()
	print("BREAK_FAILURES ", failures)
	quit(int(failures != 0))
