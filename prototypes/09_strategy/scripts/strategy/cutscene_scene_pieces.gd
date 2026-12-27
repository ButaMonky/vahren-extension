# シーンチェンジで、図形や破片をたくさん描くもの（図形で隠す・図形で隠す(放射)・砕け散る）の描き手。
# シーンチェンジの段の子画面の中で、シェーダーで描いた場面の上に重ねて描く。
# pieces は {"source": "before"/"after"/"figure", "points": 描画面の画素の角, "uvs": 絵の 0〜1 の位置, "color": 色} の並び。
# indices（三角形の頂点番号）と colors（頂点ごとの色）があるものは、points を三角形の並びとして描く。
# 効果の鎖の中では、透過を掛けた色（premultiplied alpha）で重ねる material が付く（色もその形で渡す）。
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
		if piece.has("indices"):
			# たくさんの四角（パーティクル出力の粒など）は、三角形の並びにまとめて1回で描く。
			RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), piece.indices, points, piece.colors, piece.uvs,
				PackedInt32Array(), PackedFloat32Array(), image.get_rid())
			continue
		var color: Color = piece.get("color", Color.WHITE)
		if material != null:
			# 透過を掛けた色で重ねる（効果の鎖が付ける material）。頂点の色も同じ形にする。
			color = Color(color.r * color.a, color.g * color.a, color.b * color.a, color.a)
		var colors := PackedColorArray()
		colors.resize(points.size())
		colors.fill(color)
		draw_polygon(points, colors, piece.uvs, image)
