# 連番PNGも既存のシートも、同じ足元を共有するコマ列として一度だけ用意する。
extends RefCounted

const Library := preload("res://scripts/library.gd")
static var _clips := {}

static func get_clip(id:String) -> Dictionary:
	if id.is_empty(): return {}
	if _clips.has(id): return _clips[id]
	var art:=Library.load_anim(id)
	if art.is_empty(): return {}
	var image:Image=art._img
	var atlas:=ImageTexture.create_from_image(image)
	var count:=int(art.frames)
	var width:=image.get_width()/count
	var frames:Array[AtlasTexture]=[]
	var images:Array[Image]=[]
	for i in count:
		var frame:=AtlasTexture.new()
		frame.atlas=atlas
		frame.region=Rect2(i*width,0,width,image.get_height())
		frame.filter_clip=true
		frames.append(frame)
		images.append(image.get_region(Rect2i(frame.region)))
	var foot:Array=art.get("foot",[width/2,image.get_height()-1])
	_clips[id]={"frames":frames,"images":images,"fps":maxf(0.01,float(art.get("fps",12))),"foot":Vector2(foot[0],foot[1])}
	return _clips[id]


static func invalidate() -> void:
	_clips.clear()
