extends "res://tests/editor_issue_1645_layer_snap.gd"

const FIXED := "メディアオブジェクトの長さ補正時に開始位置を固定する"


func _option(board: Control, route: int, expected: bool) -> void:
	if route == 0:
		board._open_add_menu(4, 1.0)
	else:
		preload("res://scripts/strategy/cutscene_ruler_menu.gd").open(board._timeline, 200 if route == 1 else -1)
	await _settle()
	var menu := board.find_child(["StoryAddObjectMenu","StoryRulerMenu","StoryScaleMenu"][route],true,false) as PopupMenu
	var options := menu.get_item_submenu_node(_index(menu,"オプション"))
	var index := _index(options,FIXED)
	check(index >= 0 and options.is_item_checkable(index) and not options.is_item_disabled(index) and options.is_item_checked(index)==expected,"設定の共有 %d"%route)
	options.index_pressed.emit(index)
	menu.hide()
	await _settle()


func run() -> void:
	root.mode = Window.MODE_WINDOWED
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var file := ProjectSettings.globalize_path("user://quiet.wav")
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 44100
	var pcm := PackedByteArray()
	pcm.resize(44100*4)
	wav.data = pcm
	check(wav.save_to_wav(file)==OK,"2秒の音声")
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line := board._timeline
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		var track := {"kind":"audio","id":"voice","source":file,"layer":1,"start":80.0/30,"end":110.0/30,"source_in":0.5}
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[track]})
		board.select_track(0)
		await _settle()
		line.set_scale_level(18)
		line.scroll_to_time(0.0)
		await _settle()
		check(not line.fixed_media_start,"既定OFF")
		for fixed in [false,true]:
			if fixed:
				await _option(board,0,false)
			var full := band(board,"voice").duplicate(true)
			full.source_in = 0.0
			full.end = 140.0/30
			var range_left := board._band_drag_time(full,Board.Timeline.BandHit.LEFT_EDGE,-1.0)
			var range_right := board._band_drag_time(full,Board.Timeline.BandHit.RIGHT_EDGE,1.0)
			check(roundi(range_left[0]*30)==(50 if fixed else 80) and roundi(range_left[1]*30)==(110 if fixed else 140),"全長を使用中の左端 " + str([fixed,full.start,range_left]))
			check(is_equal_approx(range_right[1],full.end),"全長を使用中の右端")
			for sample in [[true,-60,50 if fixed else 65,95 if fixed else 110,0.0],[true,20,90,110,0.5+1.0/3],[false,60,80,125,0.5],[false,-20,80,100,0.5]]:
				var original := board.shot.duplicate(true)
				var origin := Vector2(line.pixel((160.0 if sample[0] else 219.0)/60),row_y(board,"voice"))
				var to := origin + Vector2(sample[1],0)
				button(line,origin,true)
				move(line,to)
				var tag := str([extent.x,fixed,sample[0],sample[1]])
				var preview: Dictionary = line._edge_preview.get(0,{})
				check(roundi(line._band_guide[0]*30)==sample[2] and roundi(line._band_guide[1]*30)==sample[3],"両端の予告 "+tag+str(line._band_guide))
				check(not preview.is_empty() and is_equal_approx(preview.source_in,sample[4]) and is_equal_approx(preview.end,line._band_guide[1]) and board.shot==original,"素材の予告 "+tag)
				if path and fixed and sample[1]==-60 and extent.x==1920:
					await _settle()
					root.get_texture().get_image().save_png(path)
				button(line,to,false)
				var actual := band(board,"voice")
				check(roundi(actual.start*30)==sample[2] and roundi(actual.end*30)==sample[3] and is_equal_approx(actual.source_in,sample[4]),"確定 "+tag)
				check(board.undo_edit() and board.shot==original and not board.can_undo_edit(),"一度で戻る "+tag)
				await _settle()
		await _option(board,1,true)
		await _option(board,2,false)
		await _option(board,0,true)
		var before := {"kind":"text","id":"before","layer":1,"start":0.0,"end":2.0,"properties":{"text":"前"}}
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[before,track]})
		line.fixed_media_start = true
		var span := board._band_drag_time(band(board,"voice"),Board.Timeline.BandHit.LEFT_EDGE,-1.0)
		check(is_equal_approx(span[0],2.0) and is_equal_approx(span[1],3.5),"前の帯までに収める")
		var keyed := {"kind":"audio","id":"voice","source":file,"layer":1,"start":0.9,"end":1.1,
			"source_in":0.0,"keys":{"volume":[[0.0,1.0],[0.2,0.0]]}}
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[keyed]})
		var before_keys := board.shot.duplicate(true)
		var guide := board._band_drag_time(band(board,"voice"),Board.Timeline.BandHit.LEFT_EDGE,-0.1)
		board._commit_band_drag(0,Board.Timeline.BandHit.LEFT_EDGE,guide,0.8)
		var moved := band(board,"voice")
		check(is_equal_approx(moved.start,0.8) and is_equal_approx(moved.end,1.0) and moved.keys==keyed.keys,"両端と音量キーを保持")
		check(Board.Cuts.validate(board.shot).is_empty(),"0.2秒の末尾キーを範囲内に保持")
		check(board.undo_edit() and board.shot==before_keys,"補正と末尾キーを一回で戻す")
		keyed = {"kind":"audio","id":"voice","source":file,"layer":1,"start":1.0,"end":3.0,
			"source_in":0.0,"keys":{"volume":[[0.0,1.0],[2.0,0.0]]},"midpoints":[0.5]}
		board.edit_shot({"duration":8.0,"layer_order":"free","tracks":[keyed]})
		var combined := board._band_drag_time(band(board,"voice"),Board.Timeline.BandHit.LEFT_EDGE,-0.1)
		board._commit_band_drag(0,Board.Timeline.BandHit.LEFT_EDGE,combined,0.9)
		var both := band(board,"voice")
		check(is_equal_approx(both.start,0.9) and is_equal_approx(both.end,2.9) and is_equal_approx(both.start+both.midpoints[0],1.5),"末尾キーは帯と移動し中間点だけ残す")
		check(Board.Cuts.validate(board.shot).is_empty() and board.undo_edit(),"中間点と音量キーを保持して戻す")
		line.fixed_media_start = false
	board.free()
	print("音声帯の補正 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))
