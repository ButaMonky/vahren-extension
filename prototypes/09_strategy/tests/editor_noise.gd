extends "res://tests/editor_paint_engine.gd"
const NoiseDialog := preload("res://scripts/editor/height_noise.gd")
func _initialize() -> void:
	await settle()
	temp_dir=OS.get_temp_dir().path_join("noise-%d"%OS.get_process_id())
	DirAccess.make_dir_recursive_absolute(temp_dir)
	await start_editor()
	await fresh_map()
	var mask:=EditorSelectionMask.new(Vector2i(ed.map.width,ed.map.height))
	mask.set_value(Vector2i(1,0),0.5)
	mask.set_value(Vector2i(2,0),1)
	ed.apply_selection(mask,"選択")
	var zero:={"points":[[0,0,false],[1,0,false]]}
	NoiseDialog.show_noise(ed,{"low":10,"high":40,"curve":zero,"blend":3,"opacity":50},true)
	var l: Dictionary=ed.layer_stack.layers[1]
	check("新層・加算・不透明度・曲線の高さ",l.name=="ノイズ" and l.mode=="add" and l.opacity==0.5 and l.heights[2]==ed._height_ui.sea_level()+10)
	check("選択の外・半分・中",l.influence[0]==0 and l.influence[1]==0.5 and l.influence[2]==1)
	var before: PackedFloat32Array=l.heights.duplicate()
	NoiseDialog.show_noise(ed,{"target":1,"blend":0,"curve":zero,"low":20},true)
	check("選んだ層に適用",ed.layer_stack.layers.size()==2 and ed.layer_stack.layers[1].heights[2]==ed._height_ui.sea_level()+20)
	ed.undo()
	check("取り消し",ed.layer_stack.layers[1].heights==before)
	check_live_noise()
	await check_top_preview()
	ed.queue_free()
	await settle()
	print("ノイズフィルターの試験：成功 %d、失敗 %d"%[ok,ng])
	quit(int(ng!=0))

# 設定を何度変えても開始時の層から適用し、取り消すと高さと影響度の両方が戻る。
func check_live_noise() -> void:
	var stack=ed.layer_stack
	var layer:Dictionary=stack.layers[1]
	var heights:PackedFloat32Array=layer.heights.duplicate()
	var influence:PackedFloat32Array=layer.influence.duplicate()
	var ground:PackedInt32Array=ed.map.heights.duplicate()
	NoiseDialog.show_noise(ed,{"target":1,"parts":[{"op":13}],"low":0,"high":120,"blend":0})
	var dialog=ed.get_child(-1)
	dialog.opts.opacity=35
	dialog.refresh()
	var first:PackedFloat32Array=dialog.result.heights.duplicate()
	dialog.opts.opacity=80
	dialog.refresh()
	check("不透明度を変えて地図への適用量が変わる",first!=dialog.result.heights)
	dialog.opts.opacity=35
	dialog.refresh()
	check("同じ不透明度に戻すと同じ高さ",first==dialog.result.heights)
	dialog.opts.parts[0].op=21
	dialog.refresh()
	check("同じ部品の設定を変えると模様を再生成",first!=dialog.result.heights)
	check("下見の間も元の層の画素を保持",layer.heights==heights and layer.influence==influence)
	dialog.finish(false)
	check("下見の取り消しで層と地図を復元",stack.layers[1].heights==heights and stack.layers[1].influence==influence and ed.map.heights==ground)
	var panel=ed._height_ui.layer_panel
	ed._height_ui.panels.set_state("right","normal")
	ed._height_ui.dock_tabs.current_tab=0
	panel._refresh()
	var icon:Texture2D=panel._rows[1].get_icon(1)
	stack.set_property(ed,1,"visible",false)
	check("表示変更で高さの見本を再利用",not stack.layers[1].visible and panel._rows[1].get_icon(1)==icon)
	ed.undo()
	check("表示変更を戻して合成結果を復元",stack.layers[1].visible and ed.map.heights==ground)
	ed.redo()
	check("表示変更をやり直す",not stack.layers[1].visible)

# 真上の編集中は斜め用の地面を組み立てず、斜めに戻したとき最新の高さを描く。
func check_top_preview() -> void:
	await fresh_map()
	ed.set_mode("height")
	ed.set_view_mode("top")
	ed.camera.zoom=Vector2.ONE
	await settle()
	var base:int=ed.map.h_at(Vector2i(8,8))
	var constant:={"points":[[0,0,false],[1,0,false]]}
	NoiseDialog.show_noise(ed,{"low":12,"high":40,"curve":constant,"blend":3},true)
	await settle()
	check("真上は合成済み、斜めの更新範囲は保留",ed.map.h_at(Vector2i(8,8))==base+12 and ed._deferred_height_rect.has_point(Vector2i(8,8)))
	ed.set_view_mode("iso")
	await settle()
	check("斜めに戻ると合成後の高さを表示",not ed._deferred_height_rect.has_area() and is_equal_approx(ed.view.renderer.ground_at(8.5,8.5),float(base+12)))
