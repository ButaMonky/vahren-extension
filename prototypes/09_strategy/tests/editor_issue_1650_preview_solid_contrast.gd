# #1650限定。既存コントラスト欄で変えた値を同じ時刻の画素で検査する（編集下見と共有の再生Canvasの両方）。
extends "res://tests/editor_issue_1650_preview_solid_brightness.gd"

const CONTRAST := "filter_00_02"
const BRIGHTNESS := "filter_00_01"
const CONTRAST_GOLDEN := {
	"identity": [Color8(64,48,48),Color8(226,180,156)],
	"50": [Color8(54,52,58),Color8(216,184,166)],
	"0": [Color8(44,56,68),Color8(206,188,176)],
	"150": [Color8(74,44,38),Color8(236,176,146)],
	"200": [Color8(76,40,36),Color8(238,172,144)],
	"125.25": [Color8(69,46,43),Color8(231,178,151)],
	# 明るさ150で1を超えた赤は「飽和する」（既定）で一度1に止まり、その後にコントラスト50がかかる。
	"ordered": [Color8(60,58,61),Color8(222,190,169)],
	# 「飽和する」を外すと途中で止めないため、1.224 の赤がコントラストで 0.862 に戻る。
	"unclamped": [Color8(67,58,61),Color8(229,190,169)],
}


func _edit_number(key: String, value: float) -> bool:
	var control := host._fields.find_child("StoryPropertyValue_attached_0_"+key,true,false) as SpinBox
	if control == null or not control.is_visible_in_tree():
		_check(false,"既存の数値欄がない: "+key)
		return false
	control.value = value
	return true


# 別の文書参照を渡した共有Canvas（ゲーム内の再生と同じ）にも同じ色が出ることを比較する。
func _state(label: String, model: Dictionary, golden: String, position: int, total: int) -> void:
	var control_document: Dictionary = host.shot.duplicate(true)
	other.present(control_document)
	other.seek(1.0)
	surface.render_target_update_mode = SubViewport.UPDATE_ONCE
	await _settle()
	var track_state := host.get_edit_history()
	_check(is_same(host.shot,edit_document) and host.shot == model and Board.Cuts.validate(host.shot).is_empty(),
		label+" 作品と編集対象以外を変えない")
	_check(control_document == model and other.shot == model and other.seconds == 1.0,label+" 共有側の独立した文書")
	_check(track_state.position == position and track_state.labels.size() == total,label+" 履歴の件数と位置")
	_check(host._saved_model == saved_snapshot and host._last_model == model \
		and host.is_edit_dirty() == (model != saved_snapshot),label+" 保存基準と編集中の文書")
	_check(host.selected == 2 and host.time == 1.0 and host._canvas.seconds == 1.0 \
		and not host._playing and host._canvas._playing.is_empty() and other._playing.is_empty(),
		label+" 同時刻・選択・停止を維持")
	_probe_colors(other,label+" 共有",CONTRAST_GOLDEN[golden])
	var view: Viewport = host._canvas.get_viewport()
	var screen := view.get_texture().get_image()
	var logical := Vector2(view.get_visible_rect().size)
	if screen == null or screen.is_empty() or logical.x <= 0 or logical.y <= 0:
		_check(false,label+" 実画面なし")
		return
	var ratio := Vector2(screen.get_size())/logical
	var stage: Transform2D = host._canvas.get_global_transform_with_canvas() * host._canvas._stage_view()
	var pixels: Array[Color] = []
	var locations: Array[Vector2i] = []
	for point: Vector2 in POINTS:
		var at := Vector2i(((stage*point)*ratio).round())
		if not Rect2i(Vector2i.ZERO,screen.get_size()).has_point(at) or at in locations:
			_check(false,label+" 採取位置不正")
			return
		locations.append(at)
		pixels.append(screen.get_pixelv(at))
	print(label," logical=",logical," image=",screen.get_size()," probes=",locations," rgba=",pixels)
	for i in pixels.size():
		var actual: Color = pixels[i]
		var expected: Color = CONTRAST_GOLDEN[golden][i] if i < 2 else BASE[i-2]
		_check(absi(actual.r8-expected.r8)<=DRAW_TOLERANCE and absi(actual.g8-expected.g8)<=DRAW_TOLERANCE \
			and absi(actual.b8-expected.b8)<=DRAW_TOLERANCE and actual.a8==255,
			"%s 編集 点%d 実測=%s 期待=%s" % [label,i,actual.to_html(),expected.to_html()])
	var d := pixels[3].r8-pixels[2].r8
	if d <= 200:
		_check(false,label+" 独立の下地差")
		return
	var alpha := 1.0 - (pixels[1].r8-pixels[0].r8)/float(d)
	_check(absf(alpha-0.25098)<=ALPHA_TOLERANCE,label+" 素材αと帯不透明度を保存")


func _exercise() -> void:
	var no_baseline_failure := failed
	host.edit_shot({"duration":4.0,"layer_order":"free","tracks":[
		_square("dark",1,480,960,"#102030ff",1),
		_square("light",2,1440,960,"#e8d0c0ff",1),
		_square("test",3,960,600,"#d0603080",0.5)]})
	host.select_track(2)
	host.seek(1.0)
	await _settle()
	var menu := await _open(host,2)
	if menu == null:
		_check(false,"帯の効果メニューを開けない")
		return
	_choose(_sub(_sub(menu,EFFECTS_MENU),"色調整"),"色調補正")
	menu.hide()
	await _settle()
	var field := host._fields.find_child("StoryPropertyValue_attached_0_"+CONTRAST,true,false) as SpinBox
	if field == null or not field.is_visible_in_tree() or field.value != 100.0 or field.min_value != 0.0 \
			or field.max_value != 200.0 or not is_equal_approx(field.step,0.01):
		_check(false,"100既定、0〜200、0.01刻みの既存欄")
		return
	if host._current().get("attached_effects",[]).size() != 1:
		_check(false,"単独の色調補正を追加できない")
		return
	host.mark_edit_saved(false)
	edit_document = host.shot
	saved_snapshot = host.shot.duplicate(true)
	var zero := saved_snapshot.duplicate(true)
	var position: int = host.get_edit_history().position
	await _state("100",zero,"identity",position,position)
	if failed != no_baseline_failure:
		print("100か対照が不成立。コントラストのREDには数えない。")
		return

	var soft := zero.duplicate(true)
	soft.tracks[2].attached_effects[0].properties[CONTRAST] = 50.0
	if not _edit_number(CONTRAST,50.0):
		return
	await _state("50",soft,"50",position+1,position+1)
	var order := soft.duplicate(true)
	order.tracks[2].attached_effects[0].properties[BRIGHTNESS] = 150.0
	if not _edit_number(BRIGHTNESS,150.0):
		return
	await _state("明るさ150/コントラスト50",order,"ordered",position+2,position+2)
	var off := order.duplicate(true)
	off.tracks[2].attached_effects[0].enabled = false
	var header := host._fields.find_child("StoryEffectHeading_attached_0",true,false)
	var visibility := header.get_node_or_null("StoryHeadingVisible") as Button if header != null else null
	if visibility == null:
		_check(false,"効果の有効・無効欄なし")
		return
	visibility.pressed.emit()
	await _state("無効",off,"identity",position+3,position+3)
	_check(host.undo_edit(),"無効の取消")
	await _state("取消後の明るさ150/コントラスト50",order,"ordered",position+2,position+3)
	_check(host.undo_edit(),"明るさの取消")
	await _state("取消後の50",soft,"50",position+1,position+3)
	_check(host.undo_edit(),"コントラストの取消")
	await _state("取消後の100",zero,"identity",position,position+3)
	if host._history.size() != position+3:
		_check(false,"3操作のUndo履歴がない")
		return
	_check(host._history[position].before == zero and host._history[position].after == soft \
		and host._history[position+1].before == soft and host._history[position+1].after == order \
		and host._history[position+2].before == order and host._history[position+2].after == off,
		"3操作の履歴スナップショットを保持")

	# 同じ形のコントラストを連続変更しても画像は追加しない。
	var entries: int = host._canvas._figure_renderer._cache.size()
	var retained: int = host._canvas._figure_renderer._pixels
	for row: Array in [[0.0,"0"],[150.0,"150"],[200.0,"200"],[125.25,"125.25"],[100.0,"identity"]]:
		var value: float = row[0]
		var changed := zero.duplicate(true)
		changed.tracks[2].attached_effects[0].properties[CONTRAST] = value
		if not _edit_number(CONTRAST,value):
			return
		var key: String = row[1]
		position += 1
		await _state("境界 "+str(value),changed,key,position,position)
	_check(host._canvas._figure_renderer._cache.size() == entries \
		and host._canvas._figure_renderer._pixels == retained,
		"数値変更は既にある形を利用し、保持画像と画素数を増やさない")

	# 明るさ・コントラストは RGB でかけるため、色空間（YUV / OKLAB）では変わらない。
	var test_combination := zero.duplicate(true)
	test_combination.tracks[2].attached_effects[0].properties[BRIGHTNESS] = 150.0
	test_combination.tracks[2].attached_effects[0].properties[CONTRAST] = 50.0
	if not _edit_number(BRIGHTNESS,150.0) or not _edit_number(CONTRAST,50.0):
		return
	var picker := host._fields.find_child("StoryFilter_attached_0_色空間",true,false) as OptionButton
	if picker == null or picker.item_count != 2 or picker.get_item_text(1) != "OKLAB":
		_check(false,"既定から切替する色空間欄")
		return
	picker.item_selected.emit(1)
	test_combination.tracks[2].attached_effects[0].filter_options["色空間"] = "OKLAB"
	await _state("OKLABでも明るさとコントラストは同じ",test_combination,"ordered",position+3,position+3)

	picker.item_selected.emit(0)
	var saturation := host._fields.find_child("StoryFilter_attached_0_飽和する",true,false) as BaseButton
	if saturation == null or not saturation.button_pressed:
		_check(false,"既定の飽和する欄")
		return
	saturation.button_pressed = false
	test_combination.tracks[2].attached_effects[0].filter_options["色空間"] = "YUV"
	test_combination.tracks[2].attached_effects[0].filter_options["飽和する"] = false
	await _state("飽和するを外すと途中で止めない",test_combination,"unclamped",position+5,position+5)


func _run() -> void:
	if DisplayServer.get_name()=="headless":
		print("実描画が必要")
		quit(2)
		return
	root.mode = Window.MODE_WINDOWED
	root.gui_embed_subwindows = true
	var fit := root.get_node_or_null("ScreenFit")
	if fit != null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	host = Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface = SubViewport.new()
	surface.size = Vector2i(480,270)
	surface.render_target_update_mode = SubViewport.UPDATE_DISABLED
	root.add_child(surface)
	other = Playback.new()
	other.size = Vector2(surface.size)
	surface.add_child(other)
	var sizes := {}
	for extent in [Vector2i(1920,1080),Vector2i(1366,768)]:
		root.size = extent
		root.content_scale_size = extent
		await _settle()
		var logical := root.get_visible_rect().size
		var physical := root.get_texture().get_size()
		sizes[[logical,physical]] = true
		print("要求解像度 ",extent," 実窓 ",root.size," 論理 ",logical," 画像 ",physical,
			" DPI ",DisplayServer.screen_get_dpi(root.current_screen))
		var beforehand := failed
		await _exercise()
		print("この解像度の失敗 ",failed-beforehand)
	_check(sizes.size()==2,"異なる2つの描画サイズ")
	host.free()
	surface.free()
	print("編集下見のコントラスト 成功 ",passed," 失敗 ",failed)
	quit(int(failed>0))
