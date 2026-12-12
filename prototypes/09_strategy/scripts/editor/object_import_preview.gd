# 取り込んだ絵の足元の点に、配置で使う占有マスを重ねる。
extends Control

const MARGIN := Vector2(18, 18)
const CORNERS := [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]

var tile_size := Vector2(32, 16)
var _texture: Texture2D
var _values: Dictionary


func _init() -> void:
	name = "ObjectImportPreview"
	custom_minimum_size = Vector2(360, 250)
	size_flags_horizontal = Control.SIZE_EXPAND_FILL
	size_flags_vertical = Control.SIZE_EXPAND_FILL
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	clip_contents = true
	resized.connect(queue_redraw)


func show_import(new_texture: Texture2D, values: Dictionary) -> void:
	_texture = new_texture
	update_settings(values)


# 同じ画像の設定を変えたときは、テクスチャを作り直さない。
func update_settings(values: Dictionary) -> void:
	_values = values.duplicate(true)
	queue_redraw()


# 画像の左上を原点に、地図と同じ anchor と foot で絵とマスをそろえる。
func _geometry(image_size: Vector2) -> Dictionary:
	var foot_px: Array = _values.get("foot", [image_size.x * 0.5, image_size.y])
	var foot := Vector2(float(foot_px[0]), float(foot_px[1]))
	var anchor_cell: Array = _values.get("anchor", [0.5, 0.5])
	var anchor := Vector2(float(anchor_cell[0]), float(anchor_cell[1]))
	var cells: Array[PackedVector2Array] = []
	var bounds := Rect2(Vector2.ZERO, image_size).expand(foot)
	var half_tile := tile_size * 0.5
	for cell: Array in _values.get("cells", [[0, 0]]):
		var relative := Vector2(float(cell[0]), float(cell[1])) - anchor
		var outline := PackedVector2Array()
		for corner: Vector2 in CORNERS:
			var point := relative + corner
			var projected := foot + Vector2(point.x - point.y, point.x + point.y) * half_tile
			outline.append(projected)
			bounds = bounds.expand(projected)
		cells.append(outline)
	return {"foot": foot, "cells": cells, "bounds": bounds}


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("#202830"))
	if _texture == null:
		return
	var image_size := _texture.get_size()
	var footprint := _geometry(image_size)
	var bounds: Rect2 = footprint.bounds
	var available := (size - MARGIN * 2.0).max(Vector2.ONE)
	var zoom := minf(4.0, minf(available.x / bounds.size.x, available.y / bounds.size.y))
	var offset := size * 0.5 - bounds.get_center() * zoom
	var transform := Transform2D(Vector2(zoom, 0), Vector2(0, zoom), offset)
	var cells: Array[PackedVector2Array] = footprint.cells
	var tint := Color("#8de0be") if bool(_values.get("passable", true)) else Color("#f4b68a")
	var image_rect := Rect2(offset, image_size * zoom)
	draw_rect(image_rect, Color("#303a43"))
	for cell in cells:
		draw_colored_polygon(transform * cell, Color(tint, 0.23))
	draw_texture_rect(_texture, image_rect, false)
	for cell in cells:
		var outline := transform * cell
		outline.append(outline[0])
		draw_polyline(outline, Color("#182128"), 3.0, true)
		draw_polyline(outline, tint, 1.25, true)
	var foot: Vector2 = transform * Vector2(footprint.foot)
	draw_circle(foot, 5.5, Color("#182128"), true, -1.0, true)
	draw_circle(foot, 4.0, Color("#ffe39a"), false, 1.5, true)
	draw_circle(foot, 1.5, Color("#ffe39a"), true, -1.0, true)
