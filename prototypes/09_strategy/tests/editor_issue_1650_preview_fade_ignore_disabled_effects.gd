# 通常図形の既存Fadeに、明示OFFの別付加が影響しないことを実Editorで検査する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Menu := preload("res://scripts/strategy/cutscene_effect_menu.gd")
const Attached := preload("res://scripts/strategy/cutscene_attached_effects.gd")
const FLIP_MARK := "_preview_orientation_flip"
const Cuts := Board.Cuts
const Alpha := preload("res://scripts/strategy/cutscene_object_alpha_effects.gd")
const IN := "effect_57_01"
const AT := .75
var passed := 0
var failed := 0

func _initialize() -> void:
	run.call_deferred()

func check(ok: bool, message: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("NG ",message)
	return ok

func settle() -> void:
	await process_frame
	await process_frame

func choose(menu: PopupMenu, name: String) -> bool:
	for i in menu.item_count:
		var kid := menu.get_item_submenu_node(i)
		if kid != null and choose(kid,name):
			return true
		if kid == null and menu.get_item_text(i) == name and not menu.is_item_disabled(i):
			menu.index_pressed.emit(i)
			return true
	return false

func add_from_ui(b: Control, name: String) -> bool:
	var menu := Menu.build(b,b._current())
	var result := choose(menu,name)
	menu.free()
	return result

func figure(id: String, layer_index: int, at_x: float, opacity: float) -> Dictionary:
	return {"id":id,"kind":Cuts.FRAME_CLIP,"layer":layer_index,"start":.5,"end":2.5,
		"figure":{"type":"四角形","rounded":false},
		"properties":{"x":at_x,"y":480.0,"scale":1.0,"figure_size":112.0,"figure_line":4000.0,
			"color":"#d0603080","opacity":opacity}}

func pose(b: Control, id: String) -> Dictionary:
	for item: Dictionary in b._canvas._pose.portraits:
		if item.id == id:
			return item.pose.duplicate()
	return {}

func as_draw(b: Control) -> Dictionary:
	var a := pose(b,"focus")
	var n := pose(b,"neighbor")
	return {"alpha":a.get("opacity",-1.0),"neighbor_alpha":n.get("opacity",-1.0),
		"rgb_a":a.get("color",Color.TRANSPARENT).to_html(),"pos":[a.get("x"),a.get("y")],
		"flip":a.get(FLIP_MARK,0),"surfaces":b._canvas._composition_count,
		"time":b.time,"history":b.get_edit_history().position}

func live_options(b: Control, index: int) -> BaseButton:
	var header: Node = b._fields.find_child("StoryEffectHeading_attached_%d"%index,true,false)
	return header.find_child("StoryHeadingVisible",true,false) as BaseButton if header != null else null

func effects(b: Control) -> Array:
	return b._current().get("attached_effects",[])

func stable(state: Dictionary) -> bool:
	return state.neighbor_alpha == .8 and state.rgb_a=="d0603080" and state.pos==[640.0,480.0] \
		and state.surfaces==0 and state.time==AT

# 反転が有効なときは、再生と同じ描き方で物を描画面に描いてから反転するので、描画面を1枚使う。
func stable_flipped(state: Dictionary) -> bool:
	var copy := state.duplicate()
	copy.surfaces = 0 if state.surfaces == 1 else -1
	return stable(copy)

func run() -> void:
	root.gui_embed_subwindows = true
	root.size = Vector2i(1366,768)
	var b := Board.new()
	root.add_child(b)
	b.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.edit_shot({"duration":3.0,"layer_order":"free","tracks":[figure("focus",1,640.0,.5),figure("neighbor",2,1150.0,.8)]})
	b.select_track(0)
	b.seek(AT)
	await settle()
	check(stable(as_draw(b)) and as_draw(b).alpha==.5,"基準: 元図形RGBA/帯αと対照帯")
	if not check(add_from_ui(b,"フェード"),"実既存メニューからフェード"):
		quit(3)
		return
	await settle()
	var inc := b._fields.find_child("StoryPropertyValue_attached_0_effect_57_01",true,false) as SpinBox
	var outc := b._fields.find_child("StoryPropertyValue_attached_0_effect_57_02",true,false) as SpinBox
	if not check(inc!=null and outc!=null,"実イン/アウト欄"):
		quit(3)
		return
	inc.value = 1.0
	await settle()
	outc = b._fields.find_child("StoryPropertyValue_attached_0_effect_57_02",true,false) as SpinBox
	outc.value = 0.0
	await settle()
	var single := as_draw(b)
	check(stable(single) and single.alpha==.125 and effects(b)[0].properties=={"effect_57_01":1.0,"effect_57_02":0.0},
		"陽性: フェード単独は帯α.5×.25=.125")
	if not check(add_from_ui(b,"反転"),"実既存メニューから別の反転"):
		quit(3)
		return
	await settle()
	var left := b._fields.find_child("StoryFilter_attached_1_左右反転",true,false) as BaseButton
	if not check(left!=null,"反転の実左右チェック"):
		quit(3)
		return
	left.button_pressed = true
	await settle()
	var active := as_draw(b)
	check(stable_flipped(active) and active.alpha==.125 and active.flip==0 and effects(b).size()==2
		and effects(b)[1].enabled and effects(b)[1].filter_options["左右反転"],
		"両方有効ならフェードも反転もかかる（AviUtl2 と同じ）")
	var history: int = b.get_edit_history().position
	var toggle := live_options(b,1)
	if not check(toggle!=null and not toggle.disabled,"実見出しの有効/無効釦"):
		quit(3)
		return
	toggle.pressed.emit()
	await settle()
	var inert := as_draw(b)
	var saved: Dictionary = b.shot.duplicate(true)
	check(stable(inert) and inert.alpha==.125 and inert.flip==0 and effects(b).size()==2
		and effects(b)[0].enabled and not effects(b)[1].enabled and inert.history==history+1
		and Attached.valid(effects(b)) and Cuts.validate(b.shot).is_empty(),
		"OFF復元: 反転の明示OFFでは元のフェードに戻る")
	b.seek(AT)
	check(b.shot==saved and as_draw(b)==inert,"停止時の再評価では値と履歴は不変")
	var undone: bool = b.undo_edit()
	await settle()
	check(undone and effects(b)[1].enabled and as_draw(b).alpha==.125 and as_draw(b).history==history,
		"Undoは別効果ONだけへ戻す（フェードはかかったまま）")
	var redone: bool = b.redo_edit()
	await settle()
	check(redone and not effects(b)[1].enabled and b.shot==saved and as_draw(b)==inert and as_draw(b).alpha==.125,
		"OFF復元: Redoは明示OFFと元のフェードだけを復元する")
	var with_no_active := saved.duplicate(true)
	with_no_active.tracks[0].attached_effects[0].enabled=false
	b.edit_shot(with_no_active)
	b.seek(AT)
	check(stable(as_draw(b)) and as_draw(b).alpha==.5 and as_draw(b).flip==0,"陰性: 有効0の素材は従来どおり")
	var reversed := saved.duplicate(true)
	reversed.tracks[0].attached_effects.reverse()
	b.edit_shot(reversed)
	b.seek(AT)
	check(stable(as_draw(b)) and as_draw(b).alpha==.125 and not reversed.tracks[0].attached_effects[0].enabled,
		"OFF復元: 明示OFFが先でも同じフェードに戻る")
	var flip_only := saved.duplicate(true)
	flip_only.tracks[0].attached_effects[0].enabled = false
	flip_only.tracks[0].attached_effects[1].enabled = true
	b.edit_shot(flip_only)
	b.seek(AT)
	check(stable_flipped(as_draw(b)) and as_draw(b).alpha==.5,"有効な異種効果だけではフェードを使わない")
	var two_fades := saved.duplicate(true)
	two_fades.tracks[0].attached_effects[1] = saved.tracks[0].attached_effects[0].duplicate(true)
	b.edit_shot(two_fades)
	b.seek(AT)
	check(stable(as_draw(b)) and is_equal_approx(as_draw(b).alpha,.03125),"有効なフェード2件は両方かかる（AviUtl2 と同じ）")
	var foreign := saved.duplicate(true)
	foreign.tracks[0] = {"id":"focus","kind":"text","layer":1,"start":.5,"end":2.5,
		"text_style":{"plain_default":true,"decoration":0},
		"properties":{"text":"地図の下見","x":640.0,"y":480.0,"opacity":.5},
		"attached_effects":saved.tracks[0].attached_effects.duplicate(true)}
	b.edit_shot(foreign)
	b.seek(AT)
	var tx: Array = b._canvas._pose.get("texts",[])
	check(Cuts.validate(foreign).is_empty() and tx.size()==1 and tx[0].pose.opacity==.125,
		"通常字幕にも有効なフェードだけがかかる")
	# 「背景」は図形の一種だが、今回の通常図形の複数付加には含めない。
	var full_stage := saved.duplicate(true)
	full_stage.tracks[0].figure.type = "背景"
	b.edit_shot(full_stage)
	b.seek(AT)
	var backdrop := as_draw(b)
	check(Cuts.validate(full_stage).is_empty() and backdrop.alpha==.125 and backdrop.neighbor_alpha==.8,
		"図形型『背景』にも有効なフェードだけがかかる")
	var backdrop_single := full_stage.duplicate(true)
	backdrop_single.tracks[0].attached_effects.pop_back()
	b.edit_shot(backdrop_single)
	b.seek(AT)
	check(Cuts.validate(backdrop_single).is_empty() and as_draw(b).alpha==.125,
		"図形型『背景』の既存単独フェードは維持")
	# 壊れた外部データは実Editorの操作や作品保存に通さず、描画用の姿勢だけで確認する。
	for bad: String in ["OFF値が真偽でない", "フェード秒数が正規範囲外"]:
		var unsafe_model := saved.duplicate(true)
		if bad == "OFF値が真偽でない":
			unsafe_model.tracks[0].attached_effects[1].enabled = "false"
		else:
			unsafe_model.tracks[0].attached_effects[0].properties[IN] = 96.0
		var canvas: Control = b._canvas
		var scratch: Dictionary = canvas._sample_frame(unsafe_model,AT,[],[],false,true)
		Alpha.apply(scratch)
		# 真偽でないOFF値の効果は数えない（フェードはかかる）。範囲外の秒数は AviUtl2 と同じく範囲の端（10秒）に収める。
		var want := .5 * Alpha.factor(unsafe_model.tracks[0], AT - float(unsafe_model.tracks[0].start))
		check(is_equal_approx(scratch.pose.portraits[0].pose.opacity,want) and want < .5,bad+"は AviUtl2 と同じ扱い")
	var deleted := saved.duplicate(true)
	deleted.tracks[0].attached_effects.pop_back()
	b.edit_shot(deleted)
	b.seek(AT)
	var positive := as_draw(b)
	check(stable(positive) and positive.alpha==.125, "独立対照: OFF項目だけを取り除いた別作品では同じ時刻に同じフェード")
	print("FADE_SINGLE ",JSON.stringify(single))
	print("FADE_BOTH_ON ",JSON.stringify(active))
	print("FADE_OTHER_OFF ",JSON.stringify(inert))
	print("FADE_OFF_RECORD_REMOVED ",JSON.stringify(positive))
	b.free()
	await settle()
	print("別効果OFF時の映像フェードの編集下見 成功 %d 件、失敗 %d 件"%[passed,failed])
	quit(int(failed!=0))
