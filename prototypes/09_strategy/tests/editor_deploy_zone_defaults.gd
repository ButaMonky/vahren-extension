# #836：配置区域の2つ目が前と同じ役割・方角にならないようにし、名前も重ならない形にする。
# 役割を右の欄で選び直すと、初期値のままの名前も付け替わる。
extends "res://tests/editor_region_workflow.gd"

const FIRST := Rect2i(4, 8, 3, 4)
const SECOND := Rect2i(14, 8, 3, 4)
const THIRD := Rect2i(22, 8, 3, 4)


func _initialize() -> void:
	await launch()
	ed.set_mode("region")
	ed._select_tool(7)
	ed.look_at_cell(Vector2(14, 10))
	await settle()
	var tool = ed.tools[7]
	ed.map.deploy.clear()
	tool.role = "attack"
	tool.dir = "west"
	await drag_region(FIRST.position, FIRST.end - Vector2i.ONE, "single")
	var first: Dictionary = ed.map.deploy[-1]
	check("1つ目は西の攻め側、名前は「西の攻め側」", first.role == "attack" and first.dir == "west" and first.name == "西の攻め側")
	check("引いた直後に、作った役割と変え方を知らせる", String(ed._notice).contains("西の攻め側") and String(ed._notice).contains("右の「役割」"))
	tool.role = "attack"
	tool.dir = "west"
	await drag_region(SECOND.position, SECOND.end - Vector2i.ONE, "single")
	var second: Dictionary = ed.map.deploy[-1]
	check("2つ目（守り側がまだ無い）は守り側になる", second.role == "defend" and second.name == "守り側")
	check("地図の札が同じ言葉を重ねない（「守り側」だけ）", ed.deploy_caption(second) == "守り側" and ed.deploy_caption(first) == "西の攻め側")
	check("右の欄も、選んだ2つ目（守り側）に合う", tool.role == "defend")
	var picker := ed.find_child("DeployQuickRole", true, false) as OptionButton
	var dir_picker := ed.find_child("DeployQuickDirection", true, false) as OptionButton
	check("区域の近くで役割を選び直せる", picker != null and picker.is_visible_in_tree()
		and picker.get_global_rect().get_center().distance_to(pos_at(SECOND.end - Vector2i.ONE)) < 280.0)
	if picker != null and dir_picker != null:
		await tap(picker.get_global_rect().get_center())
		check("役割の欄をマウスで開ける", picker.get_popup().visible)
		picker.get_popup().hide()
		picker.select(0)
		picker.item_selected.emit(0)
		check("区域のそばで攻め側に変えると方角の欄が出る", dir_picker.is_visible_in_tree())
		dir_picker.select(1)
		dir_picker.item_selected.emit(1)
		check("区域のそばで東を選ぶと札も更新される", second.dir == "east" and ed.deploy_caption(second) == "東の攻め側")
		# 下の履歴確認では、作った直後と同じ守り側から右の欄を試す。
		picker.select(1)
		picker.item_selected.emit(1)
	# 右の欄で「攻め側・東から」を選び直す。
	tool.role = "attack"
	tool.dir = "east"
	tool._apply_to_selected()
	await settle()
	check("右の欄で東の攻め側に変えると、名前も「東の攻め側」になる", second.role == "attack" and second.dir == "east" and second.name == "東の攻め側")
	ed.undo()
	await settle()
	check("元に戻すと選択を保って守り側とその名前に戻る", ed.map.deploy[-1].role == "defend"
		and tool.selected == ed.map.deploy.size() - 1 and tool.role == "defend" and tool._name_edit.text == "守り側")
	ed.redo()
	await settle()
	check("やり直すと選択を保って東の攻め側に戻る", tool.role == "attack" and tool.dir == "east"
		and tool._name_edit.text == "東の攻め側" and tool.selected == ed.map.deploy.size() - 1)
	# 名前を自分で付けた区域は、選び直しても名前を変えない。
	ed.map.deploy[-1].name = "城門の前"
	tool.choose_role(ed.map.deploy.size() - 1, "defend", "any")
	check("自分で付けた名前は選び直しても残る", ed.map.deploy[-1].name == "城門の前" and ed.map.deploy[-1].role == "defend")
	check("名前に役割の言葉が無ければ札に役割を添える", ed.deploy_caption(ed.map.deploy[-1]) == "城門の前（守り側）")
	tool.role = "attack"
	tool.dir = "west"
	await drag_region(THIRD.position, THIRD.end - Vector2i.ONE, "single")
	var third: Dictionary = ed.map.deploy[-1]
	check("守り側がもうあれば、選んでいる役割（西の攻め側）のまま。名前は「西の攻め側2」", third.role == "attack" and third.name == "西の攻め側2")
	var legacy := {"name": "攻め側2", "role": "attack", "dir": "west", "team": 0}
	check("旧地図の自動名に実際の方角と陣営を表示する", ed.deploy_caption(legacy) == "西の攻め側2（青）")
	first.name = "西門"
	tool.team = 0
	tool.choose_role(ed.map.deploy.size() - 1, "attack", "west")
	check("陣営だけを変えても既定名の連番を保つ", third.name == "西の攻め側2" and third.team == 0)
	var history_size: int = ed.history.undo_count()
	tool.choose_role(ed.map.deploy.size() - 1, "attack", "west")
	check("同じ値を指定した場合は履歴を増やさない", ed.history.undo_count() == history_size)
	third.name = "西の攻め側の高台"
	tool.choose_role(ed.map.deploy.size() - 1, "defend", "any")
	check("既定名で始まる作者名は役割を変えても維持", third.name == "西の攻め側の高台")
	check("札には作者名と実際の役割を出す", ed.deploy_caption(third) == "西の攻め側の高台（守り側・青）")
	first.name = "到着口の前"
	check("別の役割の言葉を含む作者名にも実際の方角を添える",
		ed.deploy_caption(first) == "到着口の前（攻め側・西から）")
	ed.split_view.set_enabled(true)
	ed.split_view.set_linked(true)
	ed.look_at_cell(Vector2(16, 13))
	await settle()
	for side: String in ["top", "iso"]:
		var first_cell := Vector2i(14, 12) if side == "top" else Vector2i(18, 15)
		var last_cell := first_cell + Vector2i(1, 1)
		var before: int = ed.map.deploy.size()
		await drag_region(first_cell, last_cell, side)
		var quick := ed.find_child("DeployQuickRole", true, false) as OptionButton
		check(side + "：区域を引いた側に簡易設定を表示", ed.map.deploy.size() == before + 1
			and quick != null and ed.split_view.area(side).has_point(quick.get_global_rect().get_center()))
	var iso_picker := ed.find_child("DeployQuickRole", true, false) as OptionButton
	if iso_picker != null:
		iso_picker.select(0)
		iso_picker.item_selected.emit(0)
		await settle()
	var capture := OS.get_environment("VAHREN_DEPLOY_DEFAULTS_CAPTURE")
	if not capture.is_empty():
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(capture)
	ed._select_tool(5)
	check("別の道具に移ると簡易設定を閉じる", ed.find_child("DeployQuickRole", true, false) == null)
	await finish("配置区域の役割と名前の初期値")
