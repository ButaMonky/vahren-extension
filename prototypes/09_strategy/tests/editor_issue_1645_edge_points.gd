# 実機の端ドラッグを同じフレーム座標で再現する。
# 通常時の中間点と、Shiftで同じ側の端をそろえた組の移動を比較する。
extends "res://tests/editor_issue_1645_layer_snap.gd"


# 実機の最終表示139は開発版の終了境界140に相当する。
func run() -> void:
	root.mode = Window.MODE_WINDOWED
	var path := OS.get_environment("VAHREN_BAND_CAPTURE")
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var line := board._timeline
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		for grouped in [false,true]:
			var a := {"id":"a","kind":"text","layer":1,"start":100.0/60,"end":140.0/60,"midpoints":[20.0/60],"properties":{"text":"船着き場","y":300.0}}
			var b := {"id":"b","kind":"text","layer":2,"start":100.0/60,"end":170.0/60,"properties":{"text":"対岸"}}
			if grouped:
				a.band_group = "pair"
				b.band_group = "pair"
			board.edit_shot({"duration":10.0,"layer_order":"free","tracks":[a,b]})
			board.select_track(0)
			await _settle()
			line.set_scale_level(18)
			line.scroll_to_time(0.0)
			await _settle()
			for left in [true,false]:
				for shift in [false,true]:
					for dx in [9,-9,27,-27]:
						var origin := Vector2(line.pixel((100.0 if left else 139.0)/60),row_y(board,"a"))
						var target := origin + Vector2(dx,0)
						button(line,origin,true)
						move(line,target,shift)
						var amount := mini(dx,19) if left else maxi(dx,-18)
						# 右端167は別段の170に吸着する。実機はShiftの有無によらず最終表示169。
						if not left and dx == 27:
							amount = 30
						var first := 100 + (amount if left or shift else 0)
						var last := 140 + (amount if not left or shift else 0)
						var middle := 120 + (amount if shift else 0)
						var tag := str([extent.x,grouped,left,shift,dx])
						check(roundi(line._band_guide[0]*60)==first and roundi(line._band_guide[1]*60)==last, "予告 " + tag)
						var preview: Dictionary = line._edge_preview[0]
						check(roundi((Board.Cuts.key_origin(preview)+preview.midpoints[0])*60)==middle,"中間点の予告 " + tag)
						check(not board.can_undo_edit(), "離すまで変更しない " + tag)
						if path and grouped and shift and left and dx==9:
							await _settle()
							root.get_texture().get_image().save_png(path if extent.x==1920 else path.get_basename()+"-small.png")
						button(line,target,false,shift)
						var track := band(board,"a")
						var other := band(board,"b")
						check(roundi(track.start*60)==first and roundi(track.end*60)==last,"両端 " + tag)
						check(roundi((Board.Cuts.key_origin(track)+track.midpoints[0])*60)==middle,"中間点 " + tag)
						check(roundi(other.start*60)==(100+amount if grouped and left else 100) and roundi(other.end*60)==(170+amount if grouped and left and shift else 170),"組 " + tag)
						check(board.undo_edit() and not board.can_undo_edit(),"一回で戻る " + tag)
	board.free()
	print("端と中間点 成功 %d 失敗 %d" % [passed,failed])
	quit(int(failed>0))
