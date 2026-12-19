# シーンチェンジで、図形や破片をたくさん描くもの（図形で隠す・図形で隠す(放射)・砕け散る）の描き手。
# シーンチェンジの段の子画面の中で、シェーダーで描いた場面の上に重ねて描く。
# pieces は {"source": "before"/"after"/"figure", "points": 描画面の画素の角, "uvs": 絵の 0〜1 の位置, "color": 色} の並び。
extends Control

var pieces: Array = []
var before: Texture2D
var after: Texture2D
var figure: Texture2D


func show_pieces(list: Array, before_image: Texture2D, after_image: Texture2D, figure_image: Texture2D) -> void:
	pieces = list
	before = before_image
	after = after_image
	figure = figure_image
	queue_redraw()


func _draw() -> void:
	for piece: Dictionary in pieces:
		var image: Texture2D = figure
		match String(piece.get("source", "figure")):
			"before":
				image = before
			"after":
				image = after
		if image == null:
			continue
		var points: PackedVector2Array = piece.points
		var color: Color = piece.get("color", Color.WHITE)
		var colors := PackedColorArray()
		colors.resize(points.size())
		colors.fill(color)
		draw_polygon(points, colors, piece.uvs, image)
