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
	# 右の欄で「攻め側・東から」を選び直す。
	tool.role = "attack"
	tool.dir = "east"
	tool._apply_to_selected()
	await settle()
	check("右の欄で東の攻め側に変えると、名前も「東の攻め側」になる", second.role == "attack" and second.dir == "east" and second.name == "東の攻め側")
	ed.undo()
	await settle()
	check("元に戻すと守り側に戻る", ed.map.deploy[-1].role == "defend")
	ed.redo()
	await settle()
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
	await finish("配置区域の役割と名前の初期値")
