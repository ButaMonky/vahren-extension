# 512四方を二画面で開き、地形の筆を動かす間の地図変更から実描画までを計る。
# 縁を付けた状態と外した状態の画像を比較し、両方の画面に境界が描かれていることも確認する。
extends "res://tests/editor_split_view.gd"


# 一筆で帯を延ばす。前の場所には手を加えないので、各回に実際の境界が増える。
func paint_band(x: int, y: int) -> void:
	var cells: Array[Vector2i] = []
	for dy in range(-2, 3):
		for dx in 2: cells.append(Vector2i(x + dx, y + dy))
	var tool = ed.tools[ed._tool_numbers.tool_terrain]
	tool.paint_engine.paint(ed, cells, "sand")
	ed.flush()


# 一つの編集のまま六回の入力を行い、実際に描画した六フレームの時間を残す。
func _initialize() -> void:
	await settle()
	root.size = Vector2i(1920,1080)
	temp_dir = OS.get_temp_dir().path_join("terrain-blend-%d" % Time.get_ticks_usec())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	var raw := ed.BattleMap.blank_dict(512,512)
	raw.terrain_overrides = {"grass":{"blend_priority":0},"sand":{"blend_priority":10,"blend_width":6,"blend_shape":"jagged"}}
	ed.replace_map(raw,false)
	ed.set_mode("terrain")
	ed.set_view_mode("top")
	split = ed.split_view
	split.set_enabled(true)
	split.look_at(Vector2(256,256))
	ed._height_ui.select_tool("brush")
	ed._height_ui.set_paint_terrain("sand")
	await settle()
	ed.begin_edit()
	paint_band(248,256)
	await settle()
	var times: Array[float] = []
	var revisions: int = ed.overview.update_count
	for i in 6:
		await RenderingServer.frame_post_draw
		var start := Time.get_ticks_usec()
		paint_band(250 + i*2, 256 + i%2)
		await RenderingServer.frame_post_draw
		times.append((Time.get_ticks_usec()-start)/1000.0)
	ed.end_edit("砂地の境目を描く")
	check("全七か所が塗られ、六回とも共有画面を更新",ed.map.terrain.count("sand") == 70 and ed.overview.update_count == revisions+6)
	print("512×512・二画面の一筆　描き直し6回（ms） ",times)
	check("境目を描く全フレームが16ms以内",times.max() <= 16.0)
	await settle()
	var on: Image = await rendered()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("blend_capture="): on.save_png(arg.trim_prefix("blend_capture="))
	ed.set_terrain_blend_enabled(false)
	await settle()
	var off: Image = await rendered()
	for side: String in SIDES:
		var area := local_patch(side,Vector2i(256,256),96)
		check(("真上" if side == "top" else "斜め")+"の同じ境界が表示切替で変わる", changed_pixels(on,off,area) > 8)
	ed.queue_free()
	await settle()
	print("境目の実描画　成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng>0))
