# コマの幅と足元が違う木。古い輪郭を消し、新しい輪郭を含め、地表には触れない。
extends SceneTree

class Flat extends "res://scripts/slope_renderer.gd":
	func ground_at(_x: float, _y: float) -> float: return 0.0

class MapStub:
	func obj_props(ob): return ob.def
	func object_lift(_ob): return 0

class View extends "res://scripts/battle_view.gd":
	var events := []
	func ob_key(ob: Dictionary) -> String:
		for play in _break_plays:
			if is_same(ob,play.ob): return str(play.frame)
		return "ruin"
	func _break_frame_events(_play: Dictionary, first: int, last: int) -> void:
		events.append([first,last])

func _initialize():
	var v := View.new()
	v.renderer = Flat.new()
	v.sim = {"map":MapStub.new()}
	v.off = Vector2(90,80)
	v._terrain_windowed = true
	v._terrain_window = Rect2(0,0,200,200)
	v._depth_vp = SubViewport.new()
	v._depth_patch = View.PatchClip.new()
	v._depth_patch.make(v,true)
	v._depth_vp.add_child(v._depth_patch)
	var tree := {"x":0,"y":0,"dx":0,"dy":0,"base":0,"def":{"passable":false}}
	var clip := {"frames":[0,1,2],"fps":10.0}
	v._obj_img = {"0":Image.create(40,70,false,Image.FORMAT_RGBA8),"1":Image.create(28,28,false,Image.FORMAT_RGBA8),"ruin":Image.create(65,12,false,Image.FORMAT_RGBA8)}
	v._obj_foot = {"0":Vector2(20,70),"1":Vector2(5,22),"ruin":Vector2(8,10)}
	v._break_plays.append({"ob":tree,"clip":clip,"frame":0,"elapsed":0.0})
	var ok := v._advance_breaks(0.11)
	ok = ok and v._break_depth.encloses(Rect2(70,18,40,70)) and v._break_depth.encloses(Rect2(85,66,28,28))
	v._apply_terrain_changes()
	ok = ok and not v._break_depth.has_area() and v._depth_patch.obj.rect.has_point(Vector2(70,18))
	ok = ok and v._advance_breaks(0.11) and v._break_plays.is_empty()
	v._flush_break_depth(Rect2(0,0,10,10))
	ok = ok and v._depth_patch.obj.rect.encloses(Rect2(0,0,147,94))
	ok = ok and v.events == [[0,1],[1,2]] and v._pending_cells.is_empty()
	for x in [-100,100]:
		tree.x = x
		tree.y = -x
		v._mark_break_depth(tree)
	ok = ok and not v._break_depth.has_area()
	tree.x = 0
	tree.y = 0
	tree.def.passable = true
	v._break_plays.append({"ob":tree,"clip":clip,"frame":0,"elapsed":0.0})
	ok = ok and v._advance_breaks(0.3) and not v._break_depth.has_area() and v._pending_cells.is_empty()
	v._depth_vp.free()
	v.free()
	print("break depth ",ok)
	quit(0 if ok else 1)
