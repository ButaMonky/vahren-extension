# 連番PNGも既存のシートも、同じ足元を共有するコマ列として一度だけ用意する。
extends RefCounted

const Library := preload("res://scripts/library.gd")
static var _clips := {}

static func get_clip(id:String) -> Dictionary:
	if id.is_empty(): return {}
	if _clips.has(id): return _clips[id]
	var art:=Library.load_anim(id)
	if art.is_empty(): return {}
	_clips[id]=from_art(art)
	return _clips[id]


# 地図固有の画像は世界共通のIDキャッシュに加えない。
static func from_art(art: Dictionary) -> Dictionary:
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
	var clip := timing(art, count)
	clip.merge({"frames":frames, "images":images, "foot":Vector2(foot[0],foot[1])})
	return clip


# タイミングだけ使う場面では、画像を展開せずに同じ補間なしの時刻を用意する。
static func timing(art: Dictionary, count: int) -> Dictionary:
	var fps:=maxf(0.01,float(art.get("fps",12)))
	# コマごとの表示時間（秒）。durations_ms が無ければ 1/fps ずつ
	var times:Array[float]=[]
	var ms:Array=art.get("durations_ms",[])
	for i in count:
		times.append(maxf(0.001,float(ms[i])/1000.0) if i<ms.size() else 1.0/fps)
	return {"fps":fps,"times":times,"tags":art.get("tags",{})}


# 時刻 t（秒）に見せるコマの番号。loop なら繰り返す。tag（区切りの名前）があれば、その範囲だけを使う
static func frame_at(clip:Dictionary, t:float, loop:=true, tag:="") -> int:
	var times:Array=clip.get("times",[])
	if times.is_empty(): return 0
	var first:=0
	var last:=times.size()-1
	var tags:Dictionary=clip.get("tags",{})
	if tag!="" and tags.has(tag):
		var r:Array=tags[tag]
		first=clampi(int(r[0]),0,last)
		last=clampi(int(r[1]),first,last)
	var total:=0.0
	for i in range(first,last+1): total+=float(times[i])
	if total<=0.0: return first
	if loop: t=fposmod(t,total)
	elif t>=total: return last
	for i in range(first,last+1):
		t-=float(times[i])
		if t<0.0: return i
	return last


static func invalidate() -> void:
	_clips.clear()
