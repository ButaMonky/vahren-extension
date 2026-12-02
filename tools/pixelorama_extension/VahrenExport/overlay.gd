# 絵の上に、ひし形 32×16 の格子と足元の点を描く（Pixelorama の絵の座標＝1 ドット 1 単位）
#   足元の点は、地図のマスのひし形の中心に立つ位置。物やユニットはここを基準に置かれる
extends Node2D

const Exporter := preload("res://src/Extensions/VahrenExport/exporter.gd")
const HW := 16.0
const HH := 8.0

var api


func menu_item_clicked() -> void:
	visible = not visible
	queue_redraw()


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if api == null:
		return
	var project = api.project.current_project
	if project == null:
		return
	var s: Dictionary = Exporter.settings(project)
	var foot := Vector2(float(s.foot[0]) + 0.5, float(s.foot[1]) + 0.5)
	var size := Vector2(project.size)
	var faint := Color(0.5, 0.86, 0.78, 0.25)
	# 格子：足元を中心に、絵の広さを覆うだけ
	var n := int(ceil(maxf(size.x / HW, size.y / HH))) + 2
	for k in range(-n, n + 1):
		var a := foot + Vector2(k * HW, k * HH)
		draw_line(a - Vector2(n * HW, -n * HH), a + Vector2(n * HW, -n * HH), faint, 1.0)
		var b := foot + Vector2(k * HW, -k * HH)
		draw_line(b - Vector2(n * HW, n * HH), b + Vector2(n * HW, n * HH), faint, 1.0)
	# 足元のマス（はっきり）
	var pts := PackedVector2Array([foot + Vector2(0, -HH), foot + Vector2(HW, 0), foot + Vector2(0, HH), foot + Vector2(-HW, 0), foot + Vector2(0, -HH)])
	draw_polyline(pts, Color(0.5, 0.86, 0.78, 0.9), 1.0)
	draw_circle(foot, 1.5, Color(1.0, 0.7, 0.33))
