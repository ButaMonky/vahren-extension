# 地図の遠景を、地形・建物・ユニットより奥に画面固定で描く（#1793）。
# カメラの移動・拡大には付いていかない。窓の大きさが変わったら、画面を覆う大きさに置き直す。
extends CanvasLayer

const Backdrop := preload("res://scripts/map_backdrop.gd")
const LAYER := -100   # 戦場（0）より奥

var sprite := Sprite2D.new()
var source := ""          # いま出している画像の場所（同じなら読み直さない）


func _init() -> void:
	name = "MapBackdrop"
	layer = LAYER
	sprite.name = "Image"
	sprite.centered = false
	add_child(sprite)
	visible = false


func _ready() -> void:
	get_viewport().size_changed.connect(layout)
	layout()


# 地図（BattleMap）の遠景を出す。show が false のとき（真上表示など）や画像が無いときは隠す。
func sync(battle_map, show: bool) -> void:
	var next := ""
	if battle_map != null and not String(battle_map.backdrop_image).is_empty():
		next = String(battle_map.backdrop_source)
	if next != source:
		source = next
		var image := Backdrop.read_image(source)
		sprite.texture = ImageTexture.create_from_image(image) if image != null else null
		layout()
	visible = show and sprite.texture != null


func has_image() -> bool:
	return sprite.texture != null


# 画面を覆うように置く。計算は Backdrop.cover_rect の1か所だけ。
func layout() -> void:
	if sprite.texture == null or not is_inside_tree():
		return
	var image_size := Vector2(sprite.texture.get_size())
	var rect := Backdrop.cover_rect(image_size, get_viewport().get_visible_rect().size)
	sprite.position = rect.position
	sprite.scale = rect.size / image_size if rect.has_area() else Vector2.ONE
