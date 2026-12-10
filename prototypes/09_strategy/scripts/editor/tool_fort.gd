# ドラッグした敷地に既存の城壁・塔・階段・門を配置する。
# 完成後は通常の物として扱う。地図には設計専用の情報を追加しない。
extends "editor_tool.gd"

const WALL := "wall_stone"
const TOWER := "wall_tower"
const GATE := "gate_wood"
const STAIRS := "stairs_stone"
const FLOORS := ["fort_06", "street_05", "dirt", "grass"]

var side := 0
var gate_width := 2
var wall_height := 18
var floor_id := "fort_06"
enum Mode { BUILD, GATE_WIDTH, WALL_LINE }
var mode := Mode.BUILD
var start := Vector2i(-1,-1)


func _init() -> void:
	title = "砦を作る"
	key = KEY_K
	hint = "ドラッグで砦の対角を指定（敷地はマスの向きに沿った四角。斜め画面では画面の左右にドラッグすると正方形に近くなる）　右クリック・Escで下書きを取消"


func uses_shape() -> bool:
	return true


func uses_brush() -> bool:
	return false


func build_options(box: VBoxContainer) -> void:
	var modes := OptionButton.new()
	modes.add_item("敷地を囲んで砦を作る")
	modes.add_item("既存の門幅を変更")
	modes.add_item("直線の城壁を引く")
	modes.select(mode)
	modes.item_selected.connect(func(i: int): mode = i; editor._select_tool(editor.tool_i))
	box.add_child(modes)
	if mode == Mode.WALL_LINE:
		_number(box,"城壁の高さ",8,36,wall_height,func(v: float): wall_height = int(v))
		box.add_child(editor.make_note("縦か横にドラッグします。次の線を前の端から引くと、折れ曲がった外壁を作れます。"))
		return
	_number(box,"門幅（マス）",1,20,gate_width,func(v: float): gate_width = int(v))
	if mode == Mode.GATE_WIDTH:
		box.add_child(editor.make_note("木の門をクリックすると、両側の角塔の中央に指定した幅の通路を作ります。"))
		return
	var direction := OptionButton.new()
	for label_text in ["南側","東側","北側","西側"]:
		direction.add_item(label_text)
	direction.select(side)
	direction.item_selected.connect(func(i: int): side = i)
	box.add_child(editor.make_label("門を置く辺"))
	box.add_child(direction)
	_number(box,"城壁の高さ",8,36,wall_height,func(v: float): wall_height = int(v))
	var floor_choice := OptionButton.new()
	for id in FLOORS:
		if editor.data.terrains.has(id):
			floor_choice.add_item(editor.data.terrains[id].name)
			var n := floor_choice.item_count-1
			floor_choice.set_item_metadata(n,id)
			if id == floor_id: floor_choice.select(n)
	floor_choice.item_selected.connect(func(i: int): floor_id = floor_choice.get_item_metadata(i))
	box.add_child(editor.make_label("中庭の地面"))
	box.add_child(floor_choice)
	box.add_child(editor.make_note("始点の高さに敷地全体を整地します。門の反対側には城壁に上がる階段が付きます。"))


func _number(box: VBoxContainer, caption: String, lo: int, hi: int, value: int, change: Callable) -> void:
	box.add_child(editor.make_label(caption))
	var spin: SpinBox = editor._spin(lo,hi,value)
	spin.value_changed.connect(change)
	box.add_child(spin)


func begin_stroke(c: Vector2i) -> void:
	if mode == Mode.GATE_WIDTH:
		_resize_gate(c)
	else:
		start = c


func deactivate() -> void:
	start = Vector2i(-1,-1)


func pick(_c: Vector2i) -> void:
	deactivate()


func handle_key(event: InputEventKey) -> bool:
	if event.keycode != KEY_ESCAPE or start.x < 0: return false
	deactivate()
	return true


func _bounds(c: Vector2i) -> Rect2i:
	var first := start.min(c)
	return Rect2i(first,start.max(c)-first+Vector2i.ONE)


# 門に平行な座標uと、奥の壁から門への座標vを、地図の座標に変える。
func _cell(r: Rect2i, u: int, v: int) -> Vector2i:
	match side:
		1: return r.position+Vector2i(v,u)
		2: return Vector2i(r.position.x+u,r.end.y-1-v)
		3: return Vector2i(r.end.x-1-v,r.position.y+u)
	return r.position+Vector2i(u,v)


func _dimensions(r: Rect2i) -> Vector2i:
	return r.size if side%2 == 0 else Vector2i(r.size.y,r.size.x)


func _steps() -> int:
	return ceili(float(wall_height)/maxi(1,int(editor.data.rules.max_step)))-1


func _size_error(r: Rect2i) -> String:
	var dims := _dimensions(r)
	if dims.x < maxi(5,gate_width+4) or dims.y < maxi(5,_steps()+4):
		return "敷地が狭すぎます。門に沿って%d、奥行き%dマス以上が必要です。" % [maxi(5,gate_width+4),maxi(5,_steps()+4)]
	return ""


# ドラッグしている所に出す短い知らせ：大きさと、足りない向き（#822）。
func size_hint(r: Rect2i) -> String:
	var dims := _dimensions(r)
	var need := Vector2i(maxi(5,gate_width+4),maxi(5,_steps()+4))
	var lacking: Array[String] = []
	if dims.x < need.x: lacking.append("門に沿ってあと%dマス" % (need.x-dims.x))
	if dims.y < need.y: lacking.append("奥行きあと%dマス" % (need.y-dims.y))
	var text := "%d×%dマス" % [r.size.x,r.size.y]
	if not lacking.is_empty():
		text += "　足りません：" + "・".join(lacking)
	return text


func status_text() -> String:
	if start.x < 0 or not editor.map.in_bounds(editor._hover): return ""
	if mode == Mode.WALL_LINE: return "城壁 %dマス" % _wall_run(editor._hover).get_area()
	var r := _bounds(editor._hover)
	return "%d×%dマス　%s" % [r.size.x,r.size.y,_size_error(r)]


func draw_preview(node: Node2D) -> void:
	if start.x < 0 or not editor.map.in_bounds(editor._hover): return
	if mode == Mode.WALL_LINE:
		editor.draw_ground_rect(node,_wall_run(editor._hover),Color.LIGHT_GREEN,Color(0.4,0.8,0.4,0.2))
		return
	var r := _bounds(editor._hover)
	var valid := _size_error(r).is_empty()
	editor.draw_ground_rect(node,r,Color.LIGHT_GREEN if valid else Color.SALMON,Color(0.4,0.8,0.4,0.12))
	# 大きさと足りない向きを、ドラッグしているマスのそばに出す。
	editor._label(node,editor._g(editor._hover.x+1.0,editor._hover.y+1.0)+Vector2(10,6),size_hint(r),Color.LIGHT_GREEN if valid else Color("#ff9d8a"))
	if valid:
		var dims := _dimensions(r)
		var first := (dims.x-gate_width)/2
		var a := _cell(r,first,dims.y-1)
		var b := _cell(r,first+gate_width-1,dims.y-1)
		editor.draw_ground_rect(node,Rect2i(a.min(b),a.max(b)-a.min(b)+Vector2i.ONE),Color.GOLD,Color(1,0.8,0.2,0.45))


# すべての条件を検査してから一度の編集として配置する。
func end_stroke() -> void:
	if start.x < 0: return
	var first := start
	var end: Vector2i = editor._hover
	if not editor.map.in_bounds(end):
		deactivate()
		return
	if mode == Mode.WALL_LINE:
		var run := _wall_run(end)
		deactivate()
		_build_wall(run)
		return
	var r := _bounds(end)
	deactivate()
	var error := _size_error(r)
	if not error.is_empty():
		editor._message(error)
		return
	for id in [WALL,TOWER,GATE,STAIRS]:
		if not editor.map.object_defs.has(id):
			editor._message("砦に必要な素材がありません："+id)
			return
	for ob in editor.map.objects:
		for c in editor.map.object_cells(ob):
			if r.has_point(c):
				editor._message("敷地に物があります。空き地を選ぶか、先に物を移してください。")
				return
	var level: int = editor.map.h_at(first)
	var dims := _dimensions(r)
	var gate_start := (dims.x-gate_width)/2
	var steps := _steps()
	var changed: Array[Vector2i] = []
	for u in dims.x:
		for v in dims.y:
			var c := _cell(r,u,v)
			editor.set_cell(c,floor_id,level,0)
			var on_side := u == 0 or u == dims.x-1
			var on_end := v == 0 or v == dims.y-1
			if on_side and on_end:
				_add(TOWER,c,wall_height+mini(4,int(editor.data.rules.max_step)),0)
			elif v == dims.y-1 and u >= gate_start and u < gate_start+gate_width:
				_add(GATE,c,-1,0)
			elif on_side or on_end:
				_add(WALL,c,wall_height,0)
			elif u == dims.x/2 and v <= steps:
				_add(STAIRS,c,roundi(float(wall_height)*(steps+1-v)/(steps+1)),[3,2,1,0][side])
			else:
				continue
			changed.append(c)
	editor._after_objects(changed)
	editor._message("砦を配置しました。範囲選択（C）でまとめて移動できます。")


# 同じ敷地内の大量の物を、一度の通行判定更新で扱う。
func _add(id: String,c: Vector2i,h: int,direction: int) -> void:
	editor.map.objects.append(editor.make_object(id,c,h,direction))


# 既存の塔の間の一辺を検出する。別の物が載った部分は交換しない。
func _resize_gate(c: Vector2i) -> void:
	var occupied := {}
	for ob in editor.map.objects:
		for pos in editor.map.object_cells(ob):
			if not occupied.has(pos): occupied[pos] = []
			occupied[pos].append(ob)
	if _base_id(occupied,c) != GATE:
		editor._message("幅を変える木の門をクリックしてください。")
		return
	for axis: Vector2i in [Vector2i.RIGHT,Vector2i.DOWN]:
		var a := c
		var b := c
		while _base_id(occupied,a-axis) in [WALL,GATE]: a -= axis
		while _base_id(occupied,b+axis) in [WALL,GATE]: b += axis
		if _base_id(occupied,a-axis) != TOWER or _base_id(occupied,b+axis) != TOWER: continue
		var count := absi(b.x-a.x)+absi(b.y-a.y)+1
		if gate_width+2 > count:
			editor._message("この辺の門幅は最大%dマスです。" % (count-2))
			return
		var first := (count-gate_width)/2
		var changed: Array[Vector2i] = []
		var remove := {}
		var height := -1
		for i in count:
			var pos := a+i*axis
			var ob: Dictionary = occupied[pos][0]
			if ob.id == WALL: height = int(ob.h)
			if (ob.id == GATE) == (i >= first and i < first+gate_width): continue
			if occupied[pos].size() > 1:
				editor._message("変更する壁の上に物があります。先に移してください。")
				return
			remove[pos] = true
			changed.append(pos)
		if changed.is_empty(): return
		for k in range(editor.map.objects.size()-1,-1,-1):
			var ob: Dictionary = editor.map.objects[k]
			if remove.has(Vector2i(ob.x,ob.y)): editor.map.objects.remove_at(k)
		for pos in changed:
			if _base_id(occupied,pos) == WALL: _add(GATE,pos,-1,0)
			else: _add(WALL,pos,height,0)
		editor._after_objects(changed)
		editor._message("門幅を%dマスに変更しました。" % gate_width)
		return
	editor._message("両端に角塔がある、直線の城壁に置いた門を選んでください。")


func _base_id(occupied: Dictionary,c: Vector2i) -> String:
	if not occupied.has(c): return ""
	return occupied[c][0].id

# ドラッグの長い方の軸に合わせて、隙間のない城壁を作る。
func _wall_run(end: Vector2i) -> Rect2i:
	var delta := end-start
	if absi(delta.x) >= absi(delta.y): end.y = start.y
	else: end.x = start.x
	return _bounds(end)


# 既存の壁と塔で接続できる。門や別の物を横切るときは全体を取り消す。
func _build_wall(run: Rect2i) -> void:
	if not editor.map.object_defs.has(WALL):
		editor._message("石の城壁の素材がありません。")
		return
	var existing := {}
	for ob in editor.map.objects:
		for c in editor.map.object_cells(ob):
			if not run.has_point(c): continue
			if ob.id in [WALL,TOWER]: existing[c] = true
			elif not existing.has(c):
				editor._message("城壁の予定地に別の物があります。")
				return
	var changed: Array[Vector2i] = []
	for y in range(run.position.y,run.end.y):
		for x in range(run.position.x,run.end.x):
			var c := Vector2i(x,y)
			if existing.has(c): continue
			_add(WALL,c,wall_height,0)
			changed.append(c)
	if not changed.is_empty():
		editor._after_objects(changed)
