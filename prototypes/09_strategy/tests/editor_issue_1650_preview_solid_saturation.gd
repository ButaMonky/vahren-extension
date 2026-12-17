# #1650 通常図形の彩度。旧コード対照・論理描画色・実描画画素を分けて検査する。
extends "res://tests/editor_issue_1650_preview_solid_contrast.gd"
const BandMenu := preload("res://scripts/strategy/cutscene_band_menu.gd")
const SAT := "filter_00_06"
const SOURCE := {"warm":"#d0603080","cool":"#24a0d480","clear":"#d0603000"}
const GOLD := {
	"warm 100":[[Color8(64,48,48),Color8(226,180,156)],[Color8(64,48,48),Color8(226,180,156)]],
	"cool 100":[[Color8(21,64,89),Color8(183,196,197)],[Color8(21,64,89),Color8(183,196,197)]],
	"clear 100":[[Color8(16,32,48),Color8(232,208,192)],[Color8(16,32,48),Color8(232,208,192)]],
	"warm S0":[[Color8(64,48,48),Color8(226,180,156)],[Color8(43,55,67),Color8(205,187,175)]],
	"cool S0":[[Color8(21,64,89),Color8(183,196,197)],[Color8(44,56,68),Color8(206,188,176)]],
	"clear S0":[[Color8(16,32,48),Color8(232,208,192)],[Color8(16,32,48),Color8(232,208,192)]],
	"warm S200":[[Color8(64,48,48),Color8(226,180,156)],[Color8(76,41,36),Color8(238,173,144)]],
	"cool S200":[[Color8(21,64,89),Color8(183,196,197)],[Color8(12,72,100),Color8(174,204,208)]],
	"clear S200":[[Color8(16,32,48),Color8(232,208,192)],[Color8(16,32,48),Color8(232,208,192)]],
	"warm S125.25":[[Color8(64,48,48),Color8(226,180,156)],[Color8(70,46,43),Color8(231,178,151)]],
	"cool S125.25":[[Color8(21,64,89),Color8(183,196,197)],[Color8(15,66,94),Color8(177,198,202)]],
	"clear S125.25":[[Color8(16,32,48),Color8(232,208,192)],[Color8(16,32,48),Color8(232,208,192)]],
	"warm C50":[[Color8(54,52,58),Color8(216,184,166)],[Color8(54,52,58),Color8(216,184,166)]],
	"cool C50":[[Color8(33,60,79),Color8(194,192,186)],[Color8(33,60,79),Color8(194,192,186)]],
	"clear C50":[[Color8(16,32,48),Color8(232,208,192)],[Color8(16,32,48),Color8(232,208,192)]],
	"warm C50 S0":[[Color8(64,48,48),Color8(226,180,156)],[Color8(44,56,68),Color8(205,187,175)]],
	"cool C50 S0":[[Color8(21,64,89),Color8(183,196,197)],[Color8(44,56,68),Color8(206,188,176)]],
	"clear C50 S0":[[Color8(16,32,48),Color8(232,208,192)],[Color8(16,32,48),Color8(232,208,192)]],
	"warm C75 S200":[[Color8(64,48,48),Color8(226,180,156)],[Color8(75,45,39),Color8(237,177,147)]],
	"cool C75 S200":[[Color8(21,64,89),Color8(183,196,197)],[Color8(12,68,100),Color8(174,200,207)]],
	"clear C75 S200":[[Color8(16,32,48),Color8(232,208,192)],[Color8(16,32,48),Color8(232,208,192)]],
	"warm C50 S99.99":[[Color8(64,48,48),Color8(226,180,156)],[Color8(54,52,58),Color8(216,184,166)]],
	"cool C50 S99.99":[[Color8(21,64,89),Color8(183,196,197)],[Color8(33,60,79),Color8(194,192,186)]],
	"clear C50 S99.99":[[Color8(16,32,48),Color8(232,208,192)],[Color8(16,32,48),Color8(232,208,192)]],
	"warm C50 S100.01":[[Color8(64,48,48),Color8(226,180,156)],[Color8(54,52,58),Color8(216,184,166)]],
	"cool C50 S100.01":[[Color8(21,64,89),Color8(183,196,197)],[Color8(33,60,79),Color8(194,192,186)]],
	"clear C50 S100.01":[[Color8(16,32,48),Color8(232,208,192)],[Color8(16,32,48),Color8(232,208,192)]],
	"warm B150 C150 S0":[[Color8(76,60,54),Color8(238,192,162)],[Color8(66,78,90),Color8(228,210,198)]],
	"cool B150 C150 S0":[[Color8(26,84,100),Color8(187,216,208)],[Color8(69,81,93),Color8(231,213,201)]],
	"clear B150 C150 S0":[[Color8(16,32,48),Color8(232,208,192)],[Color8(16,32,48),Color8(232,208,192)]],
	"warm OFF":[[Color8(64,48,48),Color8(226,180,156)],[Color8(64,48,48),Color8(226,180,156)]],
	"cool OFF":[[Color8(21,64,89),Color8(183,196,197)],[Color8(21,64,89),Color8(183,196,197)]],
	"clear OFF":[[Color8(16,32,48),Color8(232,208,192)],[Color8(16,32,48),Color8(232,208,192)]],
}
const ROWS := [["100",100,100,100,"identity"],["S0",100,100,0,"identity"],["S200",100,100,200,"identity"],["S125.25",100,100,125.25,"identity"],["C50",100,50,100,"same"],["C50 S0",100,50,0,"identity"],["C75 S200",100,75,200,"identity"],["C50 S99.99",100,50,99.99,"identity"],["C50 S100.01",100,50,100.01,"identity"],["B150 C150 S0",150,150,0,"bright"],["OFF",100,100,100,"identity"]]

var base_mode := false
var case_count := 0
var proof_count := 0
var shape_name := "warm"
var size_count := {}
var logical_only := false
var target_gaps := 0

func _settle() -> void:
	await process_frame
	await process_frame
	await process_frame
	if not logical_only:
		await RenderingServer.frame_post_draw

func _channels_near(a: Color, b: Color, tolerance := DRAW_TOLERANCE) -> bool:
	return absi(a.r8-b.r8)<=tolerance and absi(a.g8-b.g8)<=tolerance and absi(a.b8-b.b8)<=tolerance and a.a8==255

func _effective_alpha(samples: Array) -> float:
	if samples.size()!=4:
		return -1.0
	var d: int = samples[3].r8-samples[2].r8
	return 1.0-(samples[1].r8-samples[0].r8)/float(d) if d > 200 else -1.0

func _observe_pixels(canvas: Playback, label: String, expected: Array, opposed: Array, must_split: bool) -> void:
	var vp := canvas.get_viewport()
	var img := vp.get_texture().get_image()
	var logical := Vector2(vp.get_visible_rect().size)
	if img==null or img.is_empty() or logical.x<=0.0 or logical.y<=0.0:
		_check(false,"INFRA "+label+" 採取画像なし")
		return
	var scale_to_image := Vector2(img.get_size())/logical
	var xf := canvas.get_global_transform_with_canvas()*canvas._stage_view()
	var locations: Array[Vector2i] = []
	var samples: Array[Color] = []
	for point: Vector2 in POINTS:
		var pos := Vector2i(((xf*point)*scale_to_image).round())
		if not Rect2i(Vector2i.ZERO,img.get_size()).has_point(pos) or pos in locations:
			_check(false,"INFRA "+label+" 採取範囲")
			return
		locations.append(pos)
		samples.append(img.get_pixelv(pos))
	var a := _effective_alpha(samples)
	var target_alpha := 0.0 if shape_name=="clear" else 64.0/255.0
	_check(absf(a-target_alpha)<=ALPHA_TOLERANCE,label+" 合成α")
	for i in [2,3]:
		_check(_channels_near(samples[i],BASE[i-2]),"INFRA "+label+" 別帯"+str(i))
	for i in [0,1]:
		_check(_channels_near(samples[i],expected[i]),label+" RGB "+str(i)+" got="+samples[i].to_html()+" expected="+expected[i].to_html())
	if must_split:
		var differs := not _channels_near(samples[0],opposed[0]) and not _channels_near(samples[1],opposed[1])
		_check(differs,label+" 期待される候補差")
		proof_count += int(differs)
	print("PIX ",label," image=",img.get_size()," points=",locations," rgba=",samples," alpha=",a)

func _logical_color(canvas: Playback, label: String, reference: Color, target: Dictionary) -> bool:
	var subjects: Array = canvas._pose.portraits
	var ok := subjects.size()==3
	var rgb_ok := false
	for item: Dictionary in subjects:
		var pose: Dictionary = item.pose
		if item.id in ["dark","light"]:
			var idx := 0 if item.id=="dark" else 1
			ok = ok and pose.color.is_equal_approx(BASE[idx]) and pose.opacity==1.0 and not pose.has("_preview_tint")
		elif item.id=="test":
			var src := Color.from_string(SOURCE[shape_name],Color.TRANSPARENT)
			var actual: Color = pose.get("_preview_tint",Color(src.r,src.g,src.b))
			ok = ok and pose.color.is_equal_approx(src) and pose.opacity==.5 and item.track.attached_effects==target.attached_effects
			rgb_ok = is_equal_approx(actual.r,reference.r) and is_equal_approx(actual.g,reference.g) and is_equal_approx(actual.b,reference.b)
			if not rgb_ok:
				print("LOGIC_RGB ",label," got=",actual.to_html(false)," expected=",reference.to_html(false))
	_check(ok,label+" 元RGBA・帯不透明度・別帯・既存効果データ")
	_check(rgb_ok,"LOGIC_RGB "+label)
	return rgb_ok and ok

func _reference_rgb(src: Color, target: float, contrast: float, sat: float) -> Color:
	var v := Vector3(src.r,src.g,src.b)*(target/100.0)
	v = Vector3(.5,.5,.5).lerp(v,contrast/100.0)
	var gray := v.dot(Vector3(.299,.587,.114))
	var z := Vector3(gray,gray,gray).lerp(v,sat/100.0)
	return Color(clampf(z.x,0.0,1.0),clampf(z.y,0.0,1.0),clampf(z.z,0.0,1.0))

func _sample(key: String, expected: Dictionary, position: int, total: int, fallback := false) -> void:
	var local_copy: Dictionary = host.shot.duplicate(true)
	other.present(local_copy)
	other.seek(1.0)
	surface.render_target_update_mode=SubViewport.UPDATE_ONCE
	await _settle()
	var history := host.get_edit_history()
	if host.shot!=expected:
		print("MODEL_MISMATCH ",key," actual=",host.shot.tracks[2].attached_effects," expected=",expected.tracks[2].attached_effects)
	_check(is_same(host.shot,edit_document) and host.shot==expected and host._last_model==expected and Board.Cuts.validate(host.shot).is_empty(),key+" 保存元と入力 " + shape_name)
	_check(local_copy==expected and other.shot==expected and other.seconds==1.0,key+" 共用の独立文書と時刻")
	_check(host._saved_model==saved_snapshot and host.is_edit_dirty()==(expected!=saved_snapshot) and history.position==position and history.labels.size()==total,key+" 保存基準と履歴")
	_check(host.selected==2 and host.time==1.0 and host._canvas.seconds==1.0 and not host._playing and host._canvas._playing.is_empty() and other._playing.is_empty(),key+" 同じ選択・時点・停止状態")
	var reference: Array = GOLD[shape_name+" "+key]
	var pair_index := 0 if base_mode or fallback else 1
	var split := not fallback and not _channels_near(reference[0][0],reference[1][0]) and not _channels_near(reference[0][1],reference[1][1])
	var label := shape_name+" "+key+(" 非対象設定" if fallback else "")
	if logical_only:
		var source := Color.from_string(SOURCE[shape_name],Color.TRANSPARENT)
		_logical_color(other,label+" 共有",source,expected.tracks[2])
		var row: Array = ROWS.filter(func(value: Array) -> bool: return value[0]==key)[0]
		var values := [float(row[1]),float(row[2]),float(row[3])]
		if pair_index==0 and row[4]!="same":
			values=[150.0,100.0,100.0] if row[4]=="bright" else [100.0,100.0,100.0]
		var rgb := _reference_rgb(source,values[0],values[1],values[2])
		if _logical_color(host._canvas,label+" 編集",rgb,expected.tracks[2]):
			proof_count += int(split)
		else:
			target_gaps += 1
	else:
		_observe_pixels(other,label+" 共有",GOLD[shape_name+" 100"][0],[],false)
		_observe_pixels(host._canvas,label+" 編集",reference[pair_index],reference[1-pair_index],split)
	case_count += 1

func _fixture_one() -> void:
	host.edit_shot({"duration":4.0,"layer_order":"free","tracks":[
		_square("dark",1,480,960,"#102030ff",1),
		_square("light",2,1440,960,"#e8d0c0ff",1),
		_square("test",3,960,600,SOURCE[shape_name],.5)]})
	host.select_track(2)
	host.seek(1.0)
	await _settle()
	var menu: PopupMenu
	if logical_only:
		menu=BandMenu.build(host,2)
		root.add_child(menu)
	else:
		menu=await _open(host,2)
	if menu==null:
		_check(false,"INFRA 実メニューが開かない")
		return
	var colors := _sub(_sub(menu,EFFECTS_MENU),"色調整")
	_check(not _disabled(colors,"色調補正"),"対象は既存の選択可能な色調補正")
	_choose(colors,"色調補正")
	if logical_only:
		menu.queue_free()
	else:
		menu.hide()
	await _settle()
	var field := host._fields.find_child("StoryPropertyValue_attached_0_"+SAT,true,false) as SpinBox
	if field==null or not field.is_visible_in_tree() or field.value!=100.0 or field.min_value!=0.0 or field.max_value!=200.0 or not is_equal_approx(field.step,.01):
		_check(false,"INFRA 彩度の既存数値欄なし")
		return
	host.mark_edit_saved(false)
	edit_document = host.shot
	saved_snapshot = host.shot.duplicate(true)
	var model: Dictionary = saved_snapshot.duplicate(true)
	var position: int = host.get_edit_history().position
	var first_fail := failed
	await _sample("100",model,position,position)
	if failed != first_fail:
		_check(false,"INFRA 基準失敗時に候補差と見なさない")
		return
	var entries := -1
	var cache_pixels := -1
	for row: Array in ROWS.slice(1,ROWS.size()-1):
		for i in [1,2,3]:
			var attr: String = [BRIGHTNESS,CONTRAST,SAT][i-1]
			var properties: Dictionary = model.tracks[2].attached_effects[0].properties
			if properties[attr] != float(row[i]):
				if not _edit_number(attr,float(row[i])):
					return
				properties[attr] = float(row[i])
				position += 1
		await _sample(row[0],model,position,position)
		var pixels: int = host._canvas._figure_renderer._pixels
		var count: int = host._canvas._figure_renderer._cache.size()
		if not logical_only and row[0]=="C50":
			entries=count
			cache_pixels=pixels
		elif entries>=0:
			_check(count==entries and pixels==cache_pixels,row[0]+" キャッシュ枚数と画素数")
	var header := host._fields.find_child("StoryEffectHeading_attached_0",true,false)
	var toggle := header.get_node_or_null("StoryHeadingVisible") as Button if header!=null else null
	if toggle==null:
		_check(false,"INFRA 効果の切替")
		return
	toggle.pressed.emit()
	model.tracks[2].attached_effects[0].enabled = false
	await _sample("OFF",model,position+1,position+1)
	_check(host.undo_edit(),"無効の取り消し")
	model.tracks[2].attached_effects[0].enabled = true
	await _sample("B150 C150 S0",model,position,position+1)
	for row: Array in [["filter_00_03",10.0],["filter_00_04",10.0],["filter_00_05",80.0]]:
		var work := model.duplicate(true)
		work.tracks[2].attached_effects[0].properties[row[0]]=row[1]
		if not _edit_number(row[0],row[1]):
			return
		await _sample("B150 C150 S0",work,position+1,position+1,true)
		_check(host.undo_edit(),"対象外数値を取り消す")
		await _settle()
	var picker := host._fields.find_child("StoryFilter_attached_0_色空間",true,false) as OptionButton
	if picker==null or picker.item_count!=2 or picker.get_item_text(1)!="OKLAB":
		_check(false,"INFRA 色空間の既存設定")
		return
	var different := model.duplicate(true)
	picker.item_selected.emit(1)
	different.tracks[2].attached_effects[0].filter_options["色空間"]="OKLAB"
	await _sample("B150 C150 S0",different,position+1,position+1,true)
	_check(host.undo_edit(),"色空間を取り消す")
	await _settle()
	var clipping := host._fields.find_child("StoryFilter_attached_0_飽和する",true,false) as BaseButton
	if clipping==null or not clipping.button_pressed:
		_check(false,"INFRA 飽和するの既存設定")
		return
	clipping.button_pressed=false
	different=model.duplicate(true)
	different.tracks[2].attached_effects[0].filter_options["飽和する"]=false
	await _sample("B150 C150 S0",different,position+1,position+1,true)
	_check(host.undo_edit(),"飽和するを取り消す")

# RGB の実測とは別。丸め前の補間を 8 ビット量子化する独立計算で、定数と判定器を検査。
func _oracle_rgb(src: String, target: float, contrast: float, sat: float, underlay: Color) -> Color:
	var c := Color.from_string(src,Color.TRANSPARENT)
	var out := underlay.lerp(_reference_rgb(c,target,contrast,sat),c.a*.5)
	return Color8(out.r8,out.g8,out.b8)

func _selfcheck() -> void:
	var n := 0
	var distinguishes := 0
	for kind: String in SOURCE:
		for row: Array in ROWS:
			var references: Array = GOLD[kind+" "+row[0]]
			var source: String = SOURCE[kind]
			for j in [0,1]:
				var unchanged_b: float = float(row[1]) if row[4] in ["same","bright"] else 100.0
				var unchanged_c: float = float(row[2]) if row[4]=="same" else 100.0
				var unchanged_s: float = float(row[3]) if row[4]=="same" else 100.0
				var first := _oracle_rgb(source,unchanged_b,unchanged_c,unchanged_s,BASE[j])
				var second := _oracle_rgb(source,row[1],row[2],row[3],BASE[j])
				_check(_channels_near(first,references[0][j],0) and _channels_near(second,references[1][j],0),kind+" "+row[0]+" 参照定数 "+str(j))
				n += 1
			var alpha_ref: float = 0.0 if kind=="clear" else 64.0/255.0
			for probe: Array in references:
				var a := _effective_alpha([probe[0],probe[1],BASE[0],BASE[1]])
				_check(absf(a-alpha_ref)<=ALPHA_TOLERANCE,kind+" "+row[0]+" α式")
			if not _channels_near(references[0][0],references[1][0]) and not _channels_near(references[0][1],references[1][1]):
				distinguishes += 1
	_check(distinguishes==16,"透明対照に偽陽性なし、有彩色2標本×8対象変更")
	var mutated_alpha := _effective_alpha([Color8(112,64,48),Color8(220,152,120),BASE[0],BASE[1]])
	_check(absf(mutated_alpha-0.5)<.001 and absf(mutated_alpha-64.0/255.0)>ALPHA_TOLERANCE,"α倍加を拒否する")
	_check(_effective_alpha([BASE[0],BASE[1],BASE[1],BASE[0]])<0.0,"背景誤採取を拒否する")
	print("ORACLE_ONLY references=",n," distinguish=",distinguishes," validations=",passed," failures=",failed," real_pixels=0")
	print("彩度補正の検査 成功 %d、失敗 %d" % [passed,failed])
	quit(int(failed>0))

func _run() -> void:
	var args := OS.get_cmdline_user_args()
	if "--oracle-self-check" in args:
		_selfcheck()
		return
	logical_only = "--logical" in args
	if DisplayServer.get_name()=="headless" and not logical_only:
		print("NO_RENDERER, graphical comparisons not run")
		quit(2)
		return
	base_mode = "--baseline" in args
	root.mode=Window.MODE_WINDOWED
	root.gui_embed_subwindows=true
	var fit := root.get_node_or_null("ScreenFit")
	if fit!=null and root.size_changed.is_connected(fit.fit):
		root.size_changed.disconnect(fit.fit)
	host=Board.new()
	root.add_child(host)
	host.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	surface=SubViewport.new()
	surface.size=Vector2i(480,270)
	surface.render_target_update_mode=SubViewport.UPDATE_DISABLED
	root.add_child(surface)
	other=Playback.new()
	other.size=Vector2(480,270)
	surface.add_child(other)
	var extents := [Vector2i(1920,1080)] if logical_only else [Vector2i(1920,1080),Vector2i(1366,768)]
	for extent: Vector2i in extents:
		root.size=extent
		root.content_scale_size=extent
		await _settle()
		if logical_only:
			size_count[root.get_visible_rect().size]=true
		else:
			var img := root.get_texture().get_image()
			if img!=null and not img.is_empty():
				size_count[img.get_size()]=true
		for kind: String in SOURCE:
			shape_name=kind
			await _fixture_one()
	_check(size_count.size()==extents.size(),"別々の寸法")
	_check(case_count==51*extents.size(),"全ての状態を検査した")
	_check(proof_count==18*extents.size(),"変化を区別できる状態を全件確認した")
	host.free()
	surface.free()
	print("SUMMARY logical=",logical_only," baseline=",base_mode," observations=",case_count," distinguish=",proof_count," target_gaps=",target_gaps," pass=",passed," fail=",failed)
	quit(int(failed>0))
