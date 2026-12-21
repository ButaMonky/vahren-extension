# 実際の編集下見から「点滅して登場」を確認。GPU画素ではなく採時後の姿勢を観測する。
extends SceneTree

const Board := preload("res://scripts/strategy/cutscene_editor.gd")
const Menu := preload("res://scripts/strategy/cutscene_effect_menu.gd")
const Canvas := preload("res://scripts/strategy/cutscene_canvas.gd")
const Attached := preload("res://scripts/strategy/cutscene_attached_effects.gd")
const Alpha := preload("res://scripts/strategy/cutscene_object_alpha_effects.gd")
const Cuts := Board.Cuts
const ENTRY := "点滅して登場"
const TIME := "effect_67_01"
const INTERVAL := "effect_67_02"
const CONSTANT := "点滅間隔を一定にする"
# 配布資料から独立に照合した60コマ時の期待値。0が消灯、1が元の帯の不透明度。
const FRAMES := [0, 1, 5, 9, 10, 49, 50, 55, 60, 63, 5]
const VARIABLE_MASK := [0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 0]
const FIXED_MASK := [0, 0, 1, 1, 0, 1, 0, 1, 1, 1, 1]
var passed := 0
var failed := 0
var png := ""


func _initialize() -> void:
	run.call_deferred()


# 失敗した条件だけを既存ランナー用の集計と別に出す。
func check(ok: bool, label: String) -> bool:
	if ok:
		passed += 1
	else:
		failed += 1
		print("失敗: ", label)
	return ok


# 既存の表示欄の再構築と履歴の確定を待つ。
func settle() -> void:
	await process_frame
	await process_frame


# 実際の付加メニューから、現在有効な葉だけを選ぶ。
func choose(menu: PopupMenu, title: String) -> bool:
	for i in menu.item_count:
		var child := menu.get_item_submenu_node(i)
		if child != null:
			if choose(child, title):
				return true
		elif menu.get_item_text(i) == title and not menu.is_item_disabled(i):
			menu.index_pressed.emit(i)
			return true
	return false


# 元のスタックや保存操作の入口を飛ばさない。
func append_from_menu(board: Control, title: String) -> bool:
	var menu := Menu.build(board, board._current())
	var entered := choose(menu, title)
	menu.free()
	return entered


# 通常の静止PNGと四角形で、色・素材αと帯αを別の値にする。
func track(id: String, layer: int, figure: bool) -> Dictionary:
	var art := {"id":id, "layer":layer, "start":1.0, "end":3.0,
		"properties":{"x":450.0 + 250.0 * layer, "y":540.0, "scale":4.0, "opacity":.5}}
	if figure:
		art.kind = Cuts.FRAME_CLIP
		art.figure = {"type":"四角形", "rounded":false}
		art.properties.merge({"figure_size":72.0, "figure_line":4000.0, "color":"#b7442a80"})
	else:
		art.kind = "portrait"
		art.source = png
	return art


# 作品全体の時刻と帯のローカル時間が同じにならない初期値を使う。
func scene(tracks: Array) -> Dictionary:
	return {"duration":4.0, "layer_order":"free", "tracks":tracks}


# 実際に描画へ渡る個々の姿勢を選ぶ。入力の作品辞書を期待値に転用しない。
func pose(canvas: Control, id: String) -> Dictionary:
	for item: Dictionary in canvas._pose.get("portraits", []):
		if item.id == id:
			return item.pose.duplicate()
	return {}


# 観測される帯の合成αだけを返す。
func alpha(canvas: Control, id: String) -> float:
	return float(pose(canvas,id).get("opacity",-1.0))


# 既存UIの数値欄を使う。
func number(board: Control, id: String) -> SpinBox:
	return board._fields.find_child("StoryPropertyValue_attached_0_" + id, true, false) as SpinBox


# 既存UIの周期切替を使う。
func constant_option(board: Control) -> BaseButton:
	return board._fields.find_child("StoryFilter_attached_0_" + CONSTANT, true, false) as BaseButton


# 現在表示している帯から履歴復元後の付加を取り直す。
func current_effect(board: Control) -> Dictionary:
	return board._current().get("attached_effects", [])[0]


# 透明度以外の描画入力は旧来のものを維持する。
func shape(p: Dictionary) -> Dictionary:
	var result := p.duplicate()
	result.erase("opacity")
	return result


# 実Boardの停止シークを使い、出現・消灯・終了の境界を観測する。
func sample_mode(board: Control, key: String, expected: Array, before: Dictionary) -> void:
	var cached: Dictionary = board.shot.duplicate(true)
	var position: int = board.get_edit_history().position
	var values: Array[float] = []
	var other_ok := true
	var shape_ok := true
	for i in FRAMES.size():
		var at := 1.0 + float(FRAMES[i]) / 60.0
		board.seek(at)
		var value := alpha(board._canvas,"focus")
		values.append(value)
		check(value == .5 * float(expected[i]), "登場: %s コマ%d 帯α %s" % [key, FRAMES[i], value])
		other_ok = other_ok and alpha(board._canvas,"other") == .5
		shape_ok = shape_ok and shape(pose(board._canvas,"focus")) == before
	check(other_ok and shape_ok, key + " 他帯、元の色と描画位置")
	check(board.shot == cached and board.get_edit_history().position == position and not board._playing,
		key + " 停止シークは作品・履歴を変更しない")
	print("BLINK_ENTRY_ALPHA ", key, " ", values)


# 既存の描画キャッシュ判定では、同じ時刻を何度適用しても再描画や合成面が増えない。
func stopped(board: Control,key: String) -> void:
	var canvas: Control = board._canvas
	var at := 1.05
	board.seek(at)
	var repeated := 0
	for i in 350:
		var frame: Dictionary = canvas._sample_frame(canvas.shot,at,[],[],false,true)
		if not canvas._apply_frame(frame,canvas._composition_resolution(frame.count)):
			repeated += 1
	check(repeated == 350 and canvas._composition_count == 0 and not canvas._uses_portrait_outputs,
		key + " 同じ時刻350回、再描画と描画面を追加しない")


# 両周期、元α、2種類の素材、数値・切替欄、履歴を一つの操作列で照合。
func exercise(board: Control, figure: bool) -> Dictionary:
	var tag := "図形" if figure else "PNG"
	board.edit_shot(scene([track("focus",1,figure),track("other",2,false)]))
	board.select_track(0)
	board.seek(1.25)
	await settle()
	var original := pose(board._canvas,"focus")
	if not check(Cuts.validate(board.shot).is_empty() and original.get("opacity") == .5, tag + " 元の半透明帯"):
		return {}
	if not check(append_from_menu(board,ENTRY), tag + " 独立した既存メニューの入口"):
		return {}
	await settle()
	var stack: Array = board._current().get("attached_effects",[])
	if not check(stack.size() == 1 and Attached.valid(stack) and stack[0].filter_name == ENTRY, tag + " 既存のデータ形式"):
		return {}
	var field := number(board,INTERVAL)
	var time_field := number(board,TIME)
	var option := constant_option(board)
	if not check(field != null and time_field != null and option != null and not option.button_pressed
			and field.value == 1.0 and field.min_value == 1 and field.max_value == 5 and field.step == 1
			and time_field.value == 1.0 and time_field.min_value == -5.0 and time_field.max_value == 5.0,
			tag + " 時間・間隔・既定の変速を実際の欄で見つける"):
		return {}
	var h: int = board.get_edit_history().position
	field.value = 5.0
	await settle()
	check(current_effect(board).properties[INTERVAL] == 5.0 and board.get_edit_history().position == h + 1,
		tag + " 入口の間隔変更は一履歴")
	sample_mode(board,tag + " 変速",VARIABLE_MASK,shape(original))
	option = constant_option(board)
	option.button_pressed = true
	await settle()
	check(current_effect(board).filter_options[CONSTANT] and board.get_edit_history().position == h + 2,
		tag + " 一定への変更は別の一履歴")
	sample_mode(board,tag + " 一定",FIXED_MASK,shape(original))
	check(board.undo_edit() and not current_effect(board).filter_options[CONSTANT]
			and current_effect(board).properties[INTERVAL] == 5.0 and board.get_edit_history().position == h + 1,
		tag + " Undoは周期指定だけ")
	board.seek(1.0 + 5.0/60.0)
	check(alpha(board._canvas,"focus") == 0.0, "登場: %s Undoで変速の消灯だけを復元" % tag)
	check(board.redo_edit() and current_effect(board).filter_options[CONSTANT]
			and board.get_edit_history().position == h + 2, tag + " Redoは同じ設定")
	board.seek(1.0 + 5.0/60.0)
	check(alpha(board._canvas,"focus") == .5, tag + " Redoは一定の点灯を復元")
	stopped(board,tag)
	var out: Dictionary = board.shot.duplicate(true)
	if figure:
		var p := pose(board._canvas,"focus")
		check(p.color == Color("#b7442a80"),tag + " 挿絵の元RGBと元αは同一")
	else:
		var art: Texture2D = board._canvas._texture(png)
		var source: Image = art.get_image() if art != null else null
		check(source != null and source.get_size() == Vector2i(13,5) and source.get_pixel(0,0) == Color8(170,38,152,128)
			and source.get_pixel(5,2).a == 0.0,tag + " 元の半透明・透明穴は同一")
	return out


# 既存の保護対象の組み合わせ、その付加を使わない設定と共通Canvasの対照。
func unchanged(board: Control, model: Dictionary) -> void:
	for rule in ["時間0","範囲外正時間","負時間","無効","待ち","二つ","分割","グループ","カメラ"]:
		var work := model.duplicate(true)
		var eff: Dictionary = work.tracks[0].attached_effects[0]
		var id := "focus"
		var at := 1.05
		match rule:
			"時間0": eff.properties[TIME] = 0.0
			"範囲外正時間": eff.properties[TIME] = 0.05
			"負時間": eff.properties[TIME] = -1.0
			"無効": eff.enabled = false
			"待ち": work.markers = [{"kind":"stop","time":1.05,"name":"待ち","preview_wait":2.0}]
			"二つ": work.tracks[0].attached_effects.append({"kind":"effect_band","filter_name":"点滅","enabled":true,
				"filter_options":{},"properties":{"effect_75_01":1.0,"effect_75_02":50.0,"effect_75_03":100.0,"effect_75_04":75.0}})
			"分割":
				var split := Cuts.split_track(work,0,1.02,"right")
				check(split.problem.is_empty(), "元の分割操作が成立")
				if not split.problem.is_empty():
					continue
				work = split.shot
				id = "right"
			"グループ": work.tracks.append({"kind":Cuts.GROUP_CONTROL,"id":"group","layer":3,"start":1.0,"end":3.0,
				"properties":{"layers":1.0}})
			"カメラ": work.tracks.append({"kind":"camera","id":"cam","layer":3,"start":1.0,"end":3.0})
		check(Cuts.validate(work).is_empty(), rule + " 検証用の作品が有効")
		board.edit_shot(work)
		board.seek(at)
		# AviUtl2 では待ち・分割・グループ・カメラ・負の時間でも同じスクリプトの式でかかる。
		var want := expected(work,id,at)
		check(is_equal_approx(alpha(board._canvas,id),want),rule + " AviUtl2 と同じ透明度 want="+str(want)+" actual="+str(alpha(board._canvas,id)))
	var child := scene([model.tracks[0].duplicate(true)])
	var parent := model.duplicate(true)
	parent.tracks.append({"kind":Cuts.COMPOSITION,"id":"nested","layer":3,"start":0.0,"end":4.0,"shot":child})
	check(Cuts.validate(parent).is_empty(), "子画面の対照が有効")
	board.edit_shot(parent)
	board.seek(1.05)
	var vp: SubViewport = board._canvas._compositions.get("nested")
	var inside := expected(model,"focus",1.05)
	check(vp != null and is_equal_approx(alpha(vp.get_child(0),"focus"),inside) and is_equal_approx(alpha(board._canvas,"focus"),inside),
		"子画面の中でも親でも同じ透明度")
	var common := Canvas.new()
	root.add_child(common)
	common.size = Vector2(root.size)
	common.present(model)
	common.seek(1.05)
	check(is_equal_approx(alpha(common,"focus"),expected(model,"focus",1.05)),"ゲーム内の再生も同じ透明度")
	common.free()
	# 両方の名前が別の帯にある時も、既存「点滅」の元の時刻指定を守る。
	board.edit_shot(model)
	board.select_track(1)
	check(append_from_menu(board,"点滅"),"別帯に通常「点滅」を実際に追加")
	await settle()
	board.seek(1.25)
	check(alpha(board._canvas,"other") == .5,"通常点滅の点灯は従来のまま")
	board.seek(1.75)
	check(alpha(board._canvas,"other") == 0.0 and alpha(board._canvas,"focus") == .5,
		"通常点滅の消灯と他帯の登場は別々")


# 全画面の図形「背景」は登場だけ除外し、既にある通常点滅は保つ。
func backdrop(board: Control) -> void:
	var bg := track("backdrop",1,true)
	bg.figure.type = "背景"
	board.edit_shot(scene([bg]))
	board.select_track(0)
	board.seek(1.0)
	await settle()
	var original := pose(board._canvas,"backdrop")
	check(Cuts.validate(board.shot).is_empty() and original.get("opacity") == .5
		and original.get("color") == Color("#b7442a80"),"全画面図形の元αと色を実下見から読む")
	if not check(append_from_menu(board,ENTRY),"背景で既存の登場メニューは選択できる"):
		return
	await settle()
	var interval := number(board,INTERVAL)
	var constant := constant_option(board)
	if not check(interval != null and constant != null and not constant.button_pressed,
			"背景の登場設定は既存の間隔欄と周期欄"):
		return
	interval.value = 5.0
	await settle()
	var h: int = board.get_edit_history().position
	var input: Dictionary = board.shot.duplicate(true)
	board.seek(1.0)
	var variable := alpha(board._canvas,"backdrop")
	check(is_equal_approx(variable,expected(board.shot,"backdrop",1.0)),"背景にも変速の登場がかかる")
	check(shape(pose(board._canvas,"backdrop")) == shape(original)
		and board.shot == input and board.get_edit_history().position == h,
		"背景の元色と位置、保存入力・履歴を変えない")
	constant = constant_option(board)
	constant.button_pressed = true
	await settle()
	board.seek(1.0)
	var fixed := alpha(board._canvas,"backdrop")
	check(is_equal_approx(fixed,expected(board.shot,"backdrop",1.0)),"背景にも一定の登場がかかる")
	board.seek(2.0)
	check(pose(board._canvas,"backdrop") == original,"背景の登場終了後は元の姿勢")
	check(board.undo_edit() and not current_effect(board).filter_options[CONSTANT]
		and board.get_edit_history().position == h,"背景でも既存周期欄のUndoを保つ")
	board.seek(1.0)
	var after_undo := alpha(board._canvas,"backdrop")
	check(is_equal_approx(after_undo,expected(board.shot,"backdrop",1.0)),"背景のUndo後も同じ式")
	var legacy := track("backdrop",1,true)
	legacy.figure.type = "背景"
	board.edit_shot(scene([legacy]))
	board.select_track(0)
	check(append_from_menu(board,"点滅"),"背景で従来の通常点滅を実追加")
	await settle()
	board.seek(1.25)
	var legacy_on := alpha(board._canvas,"backdrop")
	board.seek(1.75)
	var legacy_off := alpha(board._canvas,"backdrop")
	check(legacy_on == .5 and legacy_off == 0.0
		and shape(pose(board._canvas,"backdrop")) == shape(original),
		"背景の従来の通常点滅だけは点灯と消灯を保つ")
	print("BLINK_BACKDROP ",[variable,fixed,after_undo,legacy_on,legacy_off])


# 自作の小さなPNGを使い、実ユーザー作品やGPUは使わない。
func run() -> void:
	if not OS.get_cmdline_user_args().is_empty() or preload("res://scripts/strategy/cutscene_scene_values.gd").RATE_DEFAULT != 60.0:
		print("BLINK_ENTRY_STOP: invalid mode or timeline clock")
		quit(3)
		return
	root.gui_embed_subwindows = true
	png = ProjectSettings.globalize_path("user://dot3-blink-entry-%d.png" % OS.get_process_id())
	var source := Image.create_empty(13,5,false,Image.FORMAT_RGBA8)
	source.fill(Color8(170,38,152,128))
	source.set_pixel(5,2,Color.TRANSPARENT)
	if not check(source.save_png(png) == OK,"検査専用の透明PNGを書き出す"):
		quit(3)
		return
	var original_image := FileAccess.get_sha256(png)
	var board := Board.new()
	root.add_child(board)
	board.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.size = Vector2i(1366,768)
	var work := await exercise(board,false)
	root.size = Vector2i(1920,1080)
	await exercise(board,true)
	if not work.is_empty():
		await unchanged(board,work)
	await backdrop(board)
	check(FileAccess.get_sha256(png) == original_image,"元素材の生バイトは不変")
	board.free()
	DirAccess.remove_absolute(png)
	await settle()
	print("点滅して登場の編集下見 成功 %d 件、失敗 %d 件" % [passed,failed])
	quit(int(failed != 0))


# AviUtl2 のスクリプトと同じ式で求めた、帯 id の時刻 at での透明度（元は 0.5）。
func expected(work: Dictionary, id: String, at: float) -> float:
	for row: Dictionary in work.tracks:
		if row.get("id") == id:
			return .5 * Alpha.factor(row, at - float(row.get("key_start", row.get("start", 0.0))))
	return -1.0
