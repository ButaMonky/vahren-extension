# マップエディター（雛形）。地形・高さ・岸の形を塗り、物を置き、地図ファイル（vahren-map 版1）に保存する。
#
# 画面
#   上：ファイル（新規・開く・保存）／元に戻す・やり直し／マス目
#   タブで作業モードを選び、その下の帯でブラシや道具の設定を変える。
#   左：今のモードの道具　右：詳しい設定とミニマップ（クリックでそこへ移動）
#   下：カーソルの下のマスの情報と、今の道具の使い方
# 操作
#   左ドラッグ：今の道具を使う　右クリック：スポイト（その場所の地形・高さなどを拾う）
#   中ドラッグ / WASD：画面を動かす　ホイール：拡大縮小　[ / ]：ブラシの大きさ
#   Ctrl+Z：元に戻す　Ctrl+Y（Ctrl+Shift+Z）：やり直し　Ctrl+S：保存　G：マス目
#
# 道具は scripts/editor/tool_*.gd に1つずつ分かれている。増やすときは TOOLS に足す。
extends Node2D

const PlaceRules := preload("res://scripts/object_place_rules.gd")
const DataLoader := preload("res://scripts/data_loader.gd")
const BattleMap := preload("res://scripts/battle_map.gd")
const BattleSim := preload("res://scripts/battle_sim.gd")
const BattleView := preload("res://scripts/battle_view.gd")
const TilesetRes := preload("res://scripts/tileset.gd")
const Minimap := preload("res://scripts/minimap.gd")
const BlockArt := preload("res://scripts/block_art.gd")
const DecalArt := preload("res://scripts/decal_art.gd")
const Library := preload("res://scripts/library.gd")
const EffectData := preload("res://scripts/effect_data.gd")

const EditorModes := preload("res://scripts/editor/editor_modes.gd")
const MapDoc := preload("res://scripts/editor/map_doc.gd")
const TopView := preload("res://scripts/editor/top_view.gd")
const SectionView := preload("res://scripts/editor/section_view.gd")
const MapBrush := preload("map_brush.gd")
const DeployTool := preload("res://scripts/editor/tool_deploy.gd")
const TOP_CELL := 16

const TOOLS := [
	preload("res://scripts/editor/tool_terrain.gd"),
	preload("res://scripts/editor/tool_height.gd"),
	preload("res://scripts/editor/tool_edge.gd"),
	preload("res://scripts/editor/tool_object.gd"),
	preload("res://scripts/editor/tool_fort.gd"),
	preload("res://scripts/editor/tool_select.gd"),
	preload("res://scripts/editor/tool_point.gd"),
	preload("res://scripts/editor/tool_area.gd"),
	preload("res://scripts/editor/tool_zone.gd"),
	DeployTool,
	preload("res://scripts/editor/tool_mask.gd"),
	preload("res://scripts/editor/tool_shape.gd"),
	preload("res://scripts/editor/tool_gimmick.gd"),
	preload("res://scripts/editor/tool_assets.gd"),
	preload("res://scripts/editor/tool_terrain_maker.gd"),
	preload("res://scripts/editor/tool_object_maker.gd"),
	preload("res://scripts/editor/tool_motion_maker.gd"),
]
const TEAM_COLORS := [Color("#5b9bff"), Color("#ff6a5e")]
const ZOOMS := [1, 2, 3, 4]
const UNDO_MAX := 200
const TOOL_STRIP_W := 150
const INSPECTOR_W := 380
var _inspector_grip: Control
var _asset_tools_toggle: Button
var _asset_tools_collapsed := false
const PANELS := [preload("res://scripts/editor/panel_map.gd"), preload("res://scripts/editor/panel_terrain_types.gd"), preload("res://scripts/editor/panel_effects.gd")]

var data := {}
var terrain_library_root:=Library.ROOT
var common_terrain_defs:Dictionary={}
var _tile_world:=""
var _tile_asset_model: Dictionary = {}
var _tile_root:=Library.ROOT
var tileset: TilesetRes
var map: BattleMap
var sim
var view
var view_mode := "iso"
var height_display_mode := "gray"
var terrain_blend_enabled := true
var top_view := TopView.new()
# 地図の遠景（#1793）。斜め表示の一画面のときだけ、地形の奥に画面固定で出す。
var backdrop := preload("res://scripts/map_backdrop_layer.gd").new()
var _deferred_height_rect := Rect2i()
var more_paint:=preload("more_paint.gd").new()
var autosave:=preload("autosave.gd").new()
var selection_extras:=preload("selection_extras.gd").new()
var path_tool:=preload("path_tool.gd").new()
var guides:=preload("canvas_guides.gd").new()
var split_view := preload("editor_split.gd").new()
var overview := preload("zoom_overview.gd").new()
var _top_button: Button
var camera := Camera2D.new()
var minimap := EditorMinimap.new()
var tools: Array = []
var tool_i := 0
var mode := "terrain"
var _last_tool := {}
var _tool_numbers := {}             # スクリプト名 → 従来の道具番号
var _folded := {}                    # 区画名 → 折りたたんでいるか
var brush_diameter := 3
# 従来の道具・呼び出し元には整数の半径を渡す。直接指定された半径は従来どおり奇数の直径にする。
var brush: int:
	get: return floori((brush_diameter - 1) * 0.5)
	set(radius): set_brush_diameter(radius * 2 + 1)
var zoom_i := 1
var zoom_alignment := ""   # 全体合わせ・縮小下限を使ったタブだけ、区画変更後も合わせ直す。
var clipboard := preload("clipboard.gd").new()
var docs: Array[MapDoc] = []
var doc_i := -1
var _map_tabs: TabBar
const EmptyWorkspace := preload("empty_workspace.gd")
var _empty_workspace: EmptyWorkspace
var _minimap_before_close := true
var _close_dialog: ConfirmationDialog
var _closing_doc: MapDoc
var _close_targets: Array[MapDoc] = []
var current_path := ""
var dirty := false                  # 保存していない変更があるか
var _original_docs := {}            # 外部台本は変更されたものだけ地図内に保存する
var gimmick_docs: Array = []        # マップギミックの台本 {"path": data からの相対パス, "data": 中身}
var _bottom_dock: PanelContainer
var _section: SectionView
# 断面の窓は閉じた状態で始め、ウィンドウ→断面の窓で開いたら道具を替えても開いたままにする（#813）。
var section_open := false
var _record_bar: PanelContainer
var _recording = null

var _ui: Control
var precision:=preload("precision.gd").new()
var tool_cursor:=preload("editor_cursors.gd").new()
var brush_tools:=preload("brush_tools.gd").new()
var edge_slope:=preload("edge_slope_tool.gd").new()
var footprint := preload("footprint_tool.gd").new()
var selection_ui := preload("height_selection_ui.gd").new()
var selection_outline := preload("selection_outline.gd").new()
var _selection_capture := false
var last_height_filter := {}
var transform_tools := preload("transform_tools.gd").new()
var layer_ops := preload("layer_ops.gd").new()
var layer_stack := preload("layer_stack.gd").new()
var paint_input := preload("height_paint_input.gd").new()
var _height_ui := preload("height_workbench.gd").new()
var _mode_tabs: TabBar
var _top_bar: HBoxContainer
var terrain_maker
var object_library_root := "res://library"   # 物を作るの保存先（試験では一時フォルダ）
var object_maker
var motion_maker
var _maker_page: PanelContainer
var _maker_minimap_visible := true
var _map_space: Control
var _map_panel
var _quick_bar: HBoxContainer
var _tool_strip: VBoxContainer
var _inspector: PanelContainer
var _options: VBoxContainer
var _brush_slider: SpinBox
var _brush_number: SpinBox
var _tool_buttons: Array[Button] = []
var _status: Label
var _title: Label
var _brush_label: Label
var _overlay: BrushOverlay
var _font: Font
var deploy_labels := preload("deploy_labels.gd").new()
var _top_label_bounds: Array[Rect2] = []
var _hover := Vector2i(-1, -1)
var _painting := false
const SYMMETRY_MODES := ["none", "left_right", "up_down", "four"]
var symmetry_mode := "none"
var symmetry_center := Vector2.ZERO
var _pick_symmetry_center := false
var _ruler := preload("map_ruler.gd").new()
var _ruler_held := false
var _click_before := {}
var _click_pos := Vector2.ZERO
var _panning := false
var _last_brush_center := Vector2i(-1, -1)
var _last_brush_diameter := 0
var _repeat_t := 0.0
var _stroke := {}                   # 塗っている間の「元に戻す」の記録：マス番号 → [地形, 高さ, 岸]
var _stroke_objects: Array = []
var _stroke_objects_changed := false
var _auto_marks_before: Variant = null
var _stroke_meta = null            # 塗り始めの「地点・区域・効果範囲・配置区域」の写し
var _stroke_meta_changed := false
var _meta_edit = null
var _changed: Array[Vector2i] = []
var _terrain_color_changed := false
var history := preload("history.gd").new()   # 元に戻す・やり直しの記録
var undo_button: Button
var redo_button: Button
var data_window: AcceptDialog
var _icons := {}
var display := preload("map_overlay.gd").new()
var mask := PackedByteArray()          # 守り（マスク）。1 = 守るマス。地図には保存しない
var mask_enabled := true
var selection_mask := preload("selection_mask.gd").new()
var files := preload("editor_files.gd").new()


# ひし形のミニマップを使い続け、真上の画面のクリック先と視野枠を合わせる。
class EditorMinimap extends Minimap:
	var growth_revision := -1
	var old_area := Rect2i()
	var latest_map: WeakRef
	var last_terrain: Array[String]
	var last_heights: PackedInt32Array
	var last_blocked: PackedByteArray
	var last_colors := {}

	func _remember_map(m) -> void:
		latest_map = weakref(m)
		growth_revision = editor.revision if editor != null else -1
		last_terrain = m.terrain.duplicate()
		last_heights = m.heights.duplicate()
		last_blocked = m.blocked.duplicate()
		last_colors.clear()
		for id in m.terrain_defs: last_colors[id] = m.terrain_defs[id].get("color","#808080")

	func prepare_growth(ed, shift: Vector2i) -> void:
		old_area = Rect2i()
		if growth_revision != ed.revision or latest_map == null or latest_map.get_ref() != ed.map: return
		if last_terrain != ed.map.terrain or last_heights != ed.map.heights or last_blocked != ed.map.blocked: return
		old_area = Rect2i(shift, Vector2i(ed.map.width,ed.map.height))

	func _reuse_growth(p_view, p_camera: Camera2D, old: Rect2i) -> bool:
		var m = p_view.sim.map
		var diag: int = m.width + m.height
		var k := maxi(2, floori(MAX_W / diag / 2.0) * 2)
		if old.get_area() >= 131072 or m.width*m.height >= 131072 or k != _k or p_view.sim.n or view.sim.n:
			return false
		for id in m.terrain_defs:
			if last_colors.get(id) != m.terrain_defs[id].get("color","#808080"): return false
		if maxi(1,255-p_view.headroom) != _maxh: return false
		var next_origin := Vector2i(m.height*k,0)
		var pos := next_origin - Vector2i(_origin) + Vector2i((old.position.x-old.position.y)*k,(old.position.x+old.position.y)*(k/2))
		var img := Image.create_empty(diag*k+1,diag*(k/2)+1,false,Image.FORMAT_RGBA8)
		img.blit_rect(_img, Rect2i(Vector2i.ZERO,_img.get_size()),pos)
		_img = img
		view = p_view
		camera = p_camera
		_origin = next_origin
		for y in m.height:
			if y < old.position.y or y >= old.end.y:
				for x in m.width: _paint(Vector2i(x,y))
			else:
				for x in old.position.x: _paint(Vector2i(x,y))
				for x in range(old.end.x,m.width): _paint(Vector2i(x,y))
		_tex = ImageTexture.create_from_image(img)
		_scale = MAX_W / img.get_width()
		custom_minimum_size = Vector2(img.get_size()) * _scale + Vector2.ONE*PAD*2
		size = custom_minimum_size
		return true

	# 最近傍拡大で、見本の各画素が最終画像のどこから始まるかを求める。
	# Godotで1行だけ拡大するので、端や半画素の丸めも元の画像処理とそろう。
	func _nearest_edges(samples:int, pixels:int) -> PackedInt32Array:
		var numbers := PackedFloat32Array()
		numbers.resize(samples)
		for i in samples: numbers[i] = i
		var strip := Image.create_from_data(samples,1,false,Image.FORMAT_RF,numbers.to_byte_array())
		strip.resize(pixels,1,Image.INTERPOLATE_NEAREST)
		var expanded := strip.get_data().to_float32_array()
		var edges := PackedInt32Array([0])
		for i in range(1,pixels):
			if expanded[i] != expanded[i-1]: edges.append(i)
		edges.append(pixels)
		return edges

	func setup(p_view,p_camera:Camera2D,terrain_defs:Dictionary) -> void:
		setup_map(p_view,p_camera,terrain_defs,-1)

	func setup_map(p_view,p_camera:Camera2D,terrain_defs:Dictionary,peak:int) -> void:
		var old := old_area
		old_area = Rect2i()
		growth_revision = -1
		if old.has_area() and _reuse_growth(p_view,p_camera,old):
			_remember_map(p_view.sim.map)
			return
		if p_view.sim.map.width*p_view.sim.map.height<131072:
			super.setup(p_view,p_camera,terrain_defs)
			_remember_map(p_view.sim.map)
			return
		view=p_view;camera=p_camera
		var m=view.sim.map
		_k=2
		var diag:int=m.width+m.height
		var pixels:=Vector2i(diag*2+1,diag+1)
		_origin=Vector2(m.height*2,0)
		_scale=MAX_W/pixels.x
		var reduced:=Vector2i(int(MAX_W),ceili(pixels.y*_scale))
		_img=Image.create_empty(pixels.x,pixels.y,false,Image.FORMAT_RGBA8)
		var left := _nearest_edges(reduced.x,pixels.x)
		var top := _nearest_edges(reduced.y,pixels.y)
		var width: int = m.width
		var height: int = m.height
		var heights: PackedInt32Array = m.heights
		var terrain: Array[String] = m.terrain
		var blocked: PackedByteArray = m.blocked
		# 読み込み時に、描画用に調べた最高点をミニマップでも使う。
		_maxh = maxi(1,peak)
		if peak < 0:
			for h: int in heights: _maxh = maxi(_maxh,h)
		var palette: Dictionary = {}
		for id in terrain_defs: palette[id] = Color(String(terrain_defs[id].get("color","#808080")))
		# 同じ画面列の座標を使い回し、各画素で地図の辞書を引き直す処理を省く。
		var differences := PackedFloat64Array()
		for x in reduced.x: differences.append(((x+.5)/_scale-_origin.x)/2.0)
		# 隣り合う画素が同じ地形・高さなら、色を一度だけ求めて一列まとめて描く。
		for y: int in reduced.y:
			var sum_y := (y+.5)/_scale
			var y0 := top[y]
			var span := top[y+1]-y0
			var run := -1
			var last_id := ""
			var last_height := 0
			var last_wall := 0
			var color := Color.TRANSPARENT
			for x: int in reduced.x:
				var diff := differences[x]
				var column := floori((sum_y+diff)*.5)
				var row := floori((sum_y-diff)*.5)
				if column<0 or column>=width or row<0 or row>=height:
					if run >= 0:
						_img.fill_rect(Rect2i(left[run],y0,left[x]-left[run],span),color)
						run = -1
						break
					continue
				var i := row*width+column
				var id := terrain[i]
				var level := heights[i]
				var wall := blocked[i]
				if run >= 0:
					if id == last_id and level == last_height and wall == last_wall: continue
					_img.fill_rect(Rect2i(left[run],y0,left[x]-left[run],span),color)
				run = x
				last_id = id
				last_height = level
				last_wall = wall
				color = palette.get(id,Color.GRAY)
				color = color.lightened(.35*clampf(float(level)/_maxh,0,1))
				if wall: color = color.darkened(.45)
			if run >= 0: _img.fill_rect(Rect2i(left[run],y0,pixels.x-left[run],span),color)
		_tex=ImageTexture.create_from_image(_img)
		custom_minimum_size=Vector2(pixels)*_scale+Vector2.ONE*PAD*2
		size=custom_minimum_size
		mouse_filter=Control.MOUSE_FILTER_STOP
		if _dots!=null:_dots.queue_free();_dots=null;_dots_mm=null

	var editor

	# ミニマップ内の点を地図の二つの軸に戻し、真上の描画座標に変換する。
	func _mini_to_world(mpos: Vector2) -> Vector2:
		if editor.view_mode == "iso":
			return super(mpos)
		var rel := (mpos - Vector2(PAD, PAD)) / _scale - _origin
		var diff := rel.x / _k
		var total := rel.y / (_k * 0.5)
		return editor.to_screen((total + diff) * 0.5, (total - diff) * 0.5, 0.0)

	# 四角い編集画面の隅が、ひし形の地図のどこに当たるかを求める。
	func _world_to_mini(wpos: Vector2) -> Vector2:
		if editor.view_mode == "iso":
			return super(wpos)
		var cell: Vector2 = editor.to_map(wpos)
		var rel := Vector2((cell.x - cell.y) * _k, (cell.x + cell.y) * _k * 0.5)
		return (rel + _origin) * _scale + Vector2(PAD, PAD)

	# 真上の画面の視野は、ひし形のミニマップ上では斜めの四辺形になる。
	func _draw() -> void:
		if editor.view_mode == "iso" and not editor.overview.visible:
			super()
			return
		if _tex == null:
			return
		var bounds := Rect2(Vector2.ZERO, size)
		draw_rect(bounds, Color(0, 0, 0, 0.55))
		draw_rect(bounds, Color(1, 1, 1, 0.35), false, 1.0)
		if editor.overview.visible:
			var transform := Transform2D(Vector2(_k,_k*0.5)*_scale,Vector2(-_k,_k*0.5)*_scale,Vector2(PAD,PAD)+_origin*_scale)
			draw_set_transform_matrix(transform)
			draw_texture(editor.overview.terrain_texture,Vector2.ZERO)
			draw_set_transform_matrix(Transform2D.IDENTITY)
		else:
			draw_texture_rect(_tex, Rect2(Vector2(PAD, PAD), _tex.get_size() * _scale), false)
		var extent := get_viewport_rect().size / camera.zoom
		var screen := Rect2(camera.position - extent * 0.5, extent)
		var frame := PackedVector2Array()
		var border := PackedVector2Array()
		for unit: Vector2 in [Vector2.ZERO, Vector2.RIGHT, Vector2.ONE, Vector2.DOWN]:
			frame.append(_world_to_mini(screen.position + screen.size * unit))
			border.append(bounds.size * unit)
		for polygon in Geometry2D.intersect_polygons(frame, border):
			polygon.append(polygon[0])
			draw_polyline(polygon, Color(1, 1, 1, 0.9), 1.0)


# ブラシの下のマスを地面に沿って描く
class BrushOverlay extends Node2D:
	var editor
	var _outline_key := []
	var _outlines: Array[PackedVector2Array] = []
	func _process(_d: float) -> void:
		queue_redraw()
	func _draw() -> void:
		var e = editor
		if e.view == null or e.map == null:
			return
		e.draw_overlays(self)
		e.precision.grid.draw(e,self,null,e.precision)
		e.precision.draw_marker(self,null)
		e.draw_markers(self)
		e.footprint.draw(e,self)
		e.edge_slope.draw(e,self)
		e._height_ui.surface_preview.draw(e,self)
		if e.mode in ["height","terrain"]:
			e.path_tool.draw(self)
			e.selection_extras.draw(self)
		e.layer_stack.groups.draw(e,self)
		e._draw_symmetry_axes(self)
		if e.selection_tool().selection_visible:
			var mask:EditorSelectionMask=e.selection_ui.display_mask(e)
			e.selection_outline.draw(self, e, mask)
			if e.mode in ["height","terrain"]: e.selection_ui.draw_handles(self, e)
		if e.mode in ["height","terrain"] and e._height_ui.selected_id in e.transform_tools.IDS: e.transform_tools.draw(self,e)
		if e.mode == "height":
			if e.brush_tools.enabled(e):e.brush_tools.draw(e,self)
			else:e.brush_tools.target(e,self)
			e.paint_input.draw_guide(self, e)
			e.paint_input.extra.draw_preview(self,e)
			if e._height_ui.selected_id in ["fill","gradient"]: return
		if not e._ruler.result.is_empty():
			e._ruler.draw(self, e)
			return
		if e.selection_tool().pasting:
			e.selection_tool().draw_paste_preview(self)
			return
		if e.brush_tools.enabled(e):
			if e.mode == "terrain": e.brush_tools.draw(e,self)
			return
		if e.mode in ["height","terrain"] and e._height_ui.gimp_selection_active:return
		if e._height_ui.is_preview():return
		e.tools[e.tool_i].draw_preview(self)
		if not e.tools[e.tool_i].uses_brush() or e.tools[e.tool_i].uses_shape() or e._hover.x<0:return
		var symmetric:bool=e._uses_symmetry()
		if e.brush_diameter > 17 or e.camera.zoom.x < 1.0:
			var mode: String = e.symmetry_mode if symmetric else "none"
			var key := [e._hover, e.brush_diameter, e.view_mode, e.camera.zoom.x, e.revision, mode, e.symmetry_center]
			if key != _outline_key:
				_outline_key = key
				_outlines.assign([e.get_brush_outline(e._hover)])
				if mode in ["left_right", "four"]: _outlines.append(MapBrush.outline(e, e._hover, Vector2i(1, 0)))
				if mode in ["up_down", "four"]: _outlines.append(MapBrush.outline(e, e._hover, Vector2i(0, 1)))
				if mode == "four": _outlines.append(MapBrush.outline(e, e._hover, Vector2i.ONE))
			for points in _outlines:
				if points.size() < 2: continue
				draw_polyline(points, Color("#222222"), 3.0 / e.camera.zoom.x)
				draw_polyline(points, Color("#fff394"), 1.5 / e.camera.zoom.x)
			return
		var verts := [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]
		var brush_sites := MapBrush.cells(e._hover, e.brush_diameter, e.map)
		if symmetric: brush_sites = e.symmetry_cells(brush_sites)
		for c in brush_sites:
			var hs: PackedFloat32Array = e.corners(c)
			var pts := PackedVector2Array()
			for k in 4:
				var v: Vector2i = c + verts[k]
				pts.append(e.to_screen(v.x, v.y, hs[k]))
			pts.append(pts[0])
			draw_colored_polygon(pts, Color(1, 1, 0.6, 0.18))
			draw_polyline(pts, Color(1, 1, 0.6, 0.9), 1.0)


# ボーン・動きはその画面が受け取り、物の素材棚は専用の取り込みに渡す。
func _on_files_dropped(paths: PackedStringArray) -> void:
	if EditorModes.is_maker(mode):
		return
	var images := preload("image_layer_dialog.gd")
	if mode == "height":
		images.drop_images(paths, self)
		return
	if mode == "assets":
		var shelf = tools[_tool_numbers.tool_assets]
		if shelf.tab == 0 and map != null:
			var files := preload("image_drop_paths.gd").collect(paths)
			if not files.is_empty():
				shelf._import_objects(files)
			else:
				_message("取り込めるPNG画像がありませんでした")
			return
	if map != null and not paths.is_empty() and paths[0].get_extension().to_lower() in ["png", "jpg", "jpeg", "webp", "bmp"]:
		images.open_image(paths[0], self, mode == "terrain")


func _ready() -> void:
	get_window().files_dropped.connect(_on_files_dropped)
	data = {
		"rules": DataLoader.load_json("res://data/rules.json"),
		"terrains": EffectData.terrains_v2(DataLoader.load_json("res://data/terrains.json")),
		"units": DataLoader.load_json("res://data/units.json"),
		"objects": Library.load_objects(),
		"effects": EffectData.effects_v2(DataLoader.load_json("res://data/effects.json")),
		"tileset": Library.tileset_with_tiles(DataLoader.load_json("res://data/tileset.json")),
	}
	common_terrain_defs=data.terrains
	tileset = TilesetRes.new()
	tileset.setup(data["tileset"])
	view = BattleView.new()
	add_child(backdrop)
	add_child(view)
	tree_exiting.connect(tool_cursor.apply.bind("arrow"))
	top_view.name = "TopView"
	top_view.editor = self
	top_view.hide()
	add_child(top_view)
	add_child(overview)
	top_view.owner = self
	minimap.editor = self
	add_child(camera)
	_overlay = BrushOverlay.new()
	_overlay.editor = self
	_overlay.z_index = 4
	add_child(_overlay)
	# 既存の道具番号（地点から配置まで、および末尾の台本と素材）を保つ。
	var order := TOOLS.duplicate()
	order.erase(preload("tool_select.gd"))
	order.insert(order.find(preload("tool_gimmick.gd")), preload("tool_select.gd"))
	order.erase(preload("tool_fort.gd"))
	order.insert(order.find(preload("tool_gimmick.gd")), preload("tool_fort.gd"))
	for T in order:
		var tool = T.new()
		tool.editor = self
		_tool_numbers[T.resource_path.get_file().get_basename()] = tools.size()
		tools.append(tool)
	tools[_tool_numbers.tool_terrain].paint_engine.paint_target = _height_ui.terrain_target
	files.setup(self)
	precision.ed=self
	_build_ui()
	precision.setup(self)
	_height_ui.settings.precision_requested.connect(precision.settings)
	add_child(autosave)
	autosave.setup(self)
	var start := "res://data/maps/valley.json"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("map="):
			start = a.substr(4)
	if open_tab(start) < 0:
		new_tab(64, 48)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("tool="):
			for i in tools.size():
				if OS.get_keycode_string(tools[i].key) == arg.substr(5):
					_select_tool(i)
					break


# ---------- 地図を開く・作る・保存する ----------
# 最近の一覧とファイル選択からも同じタブの開き方を使う。バックアップは別名で保存する。
func _open_path(path: String, backup := false) -> void:
	if backup:
		_read_tab(path, true)
	elif not files.is_work_path(path) and FileAccess.file_exists(files.work_path_for(path)):
		var choice := ConfirmationDialog.new()
		choice.title = "開くファイルを選ぶ"
		choice.dialog_text = "「%s」にはレイヤーを含む作業ファイルもあります。" % path.get_file()
		choice.ok_button_text = "作業ファイルを開く"
		choice.cancel_button_text = "キャンセル"
		choice.add_button("ゲーム用の地図を開く", true, "game")
		choice.confirmed.connect(func() -> void:
			open_tab(files.work_path_for(path))
			choice.queue_free())
		choice.custom_action.connect(func(action: StringName) -> void:
			if action == &"game": open_tab(path)
			choice.queue_free())
		choice.canceled.connect(choice.queue_free)
		_ui.add_child(choice)
		choice.popup_centered()
	else:
		open_tab(path)


# 開いているファイルは今の編集内容のまま表示する。
func open_tab(path: String) -> int:
	var i := _find_path(path)
	if i >= 0:
		switch_tab(i)
		files.remember(path)
		return i
	return _read_tab(path, false)


# ダイアログの絶対パスと最近の一覧の res:// や user:// を同じファイルとして照合する。
func _find_path(path: String) -> int:
	if path.is_empty():
		return -1
	var target := ProjectSettings.globalize_path(path).simplify_path()
	for i in docs.size():
		var other := current_path if i == doc_i else docs[i].path
		if other.is_empty():
			continue
		other = ProjectSettings.globalize_path(other).simplify_path()
		if target == other or (OS.get_name() == "Windows" and target.nocasecmp_to(other) == 0):
			return i
	return -1


# 読み込みに成功してからタブを増やし、失敗時は現在の地図を保つ。
func _read_tab(path: String, backup: bool) -> int:
	if not FileAccess.file_exists(path):
		_message("開けませんでした：%s" % path)
		return -1
	var model = DataLoader.load_json(path)
	if not model is Dictionary or not model.has("size") or not model.has("terrain"):
		_message("地図を読み込めませんでした：%s" % path)
		return -1
	var is_work: bool = model.has("editor_layers")
	if (files.is_work_path(path) and not is_work) or (is_work and not model.editor_layers is Dictionary):
		_message("作業ファイルのレイヤーを読み込めませんでした：%s" % path)
		return -1
	var clip_assets := preload("res://scripts/battle_cutscene.gd").resolve_map(model, path)
	if not clip_assets.problem.is_empty():
		_message(clip_assets.problem)
		return -1
	var sprite_assets := preload("res://scripts/gimmick_sprite_assets.gd")
	sprite_assets.attach_origin(model, path)
	DataLoader.ObjectLoops.attach_origin(model, path)
	DataLoader.TerrainAssets.attach_origin(model, path)
	DataLoader.MapBackdrop.attach_origin(model, path)
	var missing_terrain := DataLoader.TerrainAssets.issues(model, path)
	for issue: Dictionary in missing_terrain:
		if issue.unsafe:
			_message(issue.message)
			return -1
	var previous := doc_i
	var i := _add_tab(model, "" if backup else path)
	if is_work:
		if model.get("editor_channels") is Array: docs[i].channels=model.editor_channels.duplicate(true)
		if model.get("editor_paths") is Array: docs[i].paths=model.editor_paths.duplicate(true)
		for g in model.get("editor_guides",[]):
			if g is Array and g.size()==2 and int(g[0]) in [0,1]: docs[i].guides.append([int(g[0]),int(g[1])])
	if is_work and not layer_stack.import_layers(self, preload("work_archive.gd").unpack(model.editor_layers)):
		close_tab(i, true)
		switch_tab(previous)
		_message("作業ファイルのレイヤーを読み込めませんでした：%s" % path)
		return -1
	_bind_layer_panel()
	if not backup:
		var doc := docs[i]
		doc.game_path = files.game_path_for(path)
		if is_work:
			doc.work_path = path
		elif not clip_assets.relative and not sprite_assets.has_references(model) and not DataLoader.ObjectLoops.has_references(model):
			doc.original_game_text = FileAccess.get_file_as_string(path)
			doc.original_game_digest = BattleMap.dict_to_text(map_for_save()).sha256_text()
		files.remember(path)
	var missing: Array[Dictionary] = sprite_assets.issues(model, path)
	if not missing.is_empty():
		_message(missing[0].message + "　続きは「この地図」の検査で確認できます。")
	elif not map.object_loop_issues.is_empty():
		_message(map.object_loop_issues[0].message)
	elif not missing_terrain.is_empty():
		_message(missing_terrain[0].message)
	elif not DataLoader.MapBackdrop.issue(model, path).is_empty():
		_message(DataLoader.MapBackdrop.issue(model, path))
	return i


# 指定した幅と高さの地図を新しいタブに開く。
func new_tab(w: int, h: int, map_name := "新しい地図", terrain_id := "grass", level := 4) -> int:
	if w <= 0 or h <= 0:
		return -1
	if map_name.strip_edges().is_empty(): map_name = "新しい地図"
	return _add_tab(BattleMap.blank_dict(w, h, map_name.strip_edges(), terrain_id, level), "")


# 編集中のタブをしまい、新しい地図の履歴と表示位置を初期化する。
func _add_tab(model: Dictionary, path: String) -> int:
	_store_active_doc()
	split_view.reset()
	var reopening := _empty_workspace.visible
	var doc := MapDoc.new()
	docs.append(doc)
	doc_i = docs.size() - 1
	history = doc.history
	history.max_steps = UNDO_MAX
	history.changed.connect(_update_history_buttons)
	current_path = path
	zoom_alignment = ""
	zoom_i = 1
	gimmick_docs = []
	_original_docs = {}
	doc.palette_group = str(model.get("editor_palette_group",""))
	_open_dict(model)
	_height_ui.palette.restore_group(doc.palette_group)
	if reopening:
		_empty_workspace.hide()
		var layout := _map_tabs.get_parent() as Control
		layout.process_mode = Node.PROCESS_MODE_INHERIT
		layout.show()
		_overlay.show()
		top_view.visible = view_mode == "top"
		minimap.set_process(true)
		minimap.visible = _minimap_before_close
	doc.restore_selection(self)
	doc.capture(self)
	_show_active_doc()
	return doc_i


# 塗り・断面・台本の一時状態は、元の地図がまだ表示されている間に終了する。
func _finish_map_input() -> void:
	if mode == "object" and tool_i == _tool_numbers.get("tool_object",-1):
		tools[tool_i].object_selection.clear()
	transform_tools.cancel(self)
	if layer_ops.dragging: layer_ops.finish_drag(self)
	_selection_capture = false
	selection_ui.reset(self)
	paint_input.reset(self)
	_clear_ruler()
	_click_before.clear()
	_section.finish_drag()
	if _painting:
		_end_stroke()
	if _recording != null:
		var previous := tool_i
		_recording.finish_record(false)
		_select_tool(previous)
	if tools[tool_i].has_method("stop"):
		tools[tool_i].stop()
	_panning = false


# 別のタブへ移る直前のカメラ・地図・範囲・履歴をまとめて覚える。
func _store_active_doc() -> void:
	_show_check_problems([])
	if doc_i >= 0:
		_finish_map_input()
		docs[doc_i].capture(self)


# モード・道具はそのまま、地図とその地図に属する編集状態を戻す。
func switch_tab(i: int) -> void:
	if i < 0 or i >= docs.size() or i == doc_i:
		return
	_store_active_doc()
	doc_i = i
	docs[i].restore(self)
	_show_active_doc()


# タブの増減と選択をひとまとまりで反映し、ボタンと設定欄も表示中の地図に合わせる。
func _show_active_doc() -> void:
	_map_tabs.set_block_signals(true)
	_map_tabs.clear_tabs()
	for doc in docs:
		_map_tabs.add_tab(doc.title())
	_map_tabs.current_tab = doc_i
	_map_tabs.tab_close_display_policy = TabBar.CLOSE_BUTTON_SHOW_ALWAYS
	_map_tabs.set_block_signals(false)
	_update_history_buttons()
	_update_title()
	_select_tool(tool_i)
	if mode == "terrain_maker" and terrain_maker != null: _show_maker(true)
	if mode == "object_maker" and object_maker != null: _show_maker(true)
	if mode == "motion_maker" and motion_maker != null: _show_maker(true)
	_refresh_zoom_limits()


# 未保存の地図は確認を挟む。最後の一枚はファイルの操作だけできる空の画面へ戻す。
func close_tab(i: int, force := false) -> bool:
	if i < 0 or i >= docs.size():
		return false
	var doc := docs[i]
	if i == doc_i:
		_finish_map_input()
		doc.sync_title(self)
	if doc.dirty and not force:
		_ask_close(doc)
		return false
	if _closing_doc == doc:
		_dismiss_close()
	if docs.size() == 1:
		docs.remove_at(i)
		_show_empty_workspace()
	else:
		if i == doc_i:
			switch_tab(i + 1 if i + 1 < docs.size() else i - 1)
		var active := docs[doc_i]
		docs.remove_at(i)
		doc_i = docs.find(active)
		_show_active_doc()
	if _close_targets.has(doc):
		_close_targets.erase(doc)
		_close_next.call_deferred()
	return true


# 地図・描画・履歴の参照を外し、閉じた地図に道具やパネルから触れない状態にする。
func _show_empty_workspace() -> void:
	_show_check_problems([])
	split_view.reset()
	doc_i = -1
	current_path = ""
	dirty = false
	_map_tabs.clear_tabs()
	_hover = Vector2i(-1,-1)
	_notice = ""
	_notice_until = 0
	history = preload("history.gd").new()
	selection_mask = preload("selection_mask.gd").new()
	selection_tool().reset_selection()
	mask.clear()
	display.clear()
	gimmick_docs.clear()
	_original_docs.clear()
	# 開いたままの寸法・データなどの窓から、閉じた地図を変更できないようにする。
	for window: Window in _ui.find_children("*", "Window", false, false):
		window.hide()
		window.queue_free()
	data_window = null
	_map_panel = null
	var layout := _map_tabs.get_parent() as Control
	layout.hide()
	layout.process_mode = Node.PROCESS_MODE_DISABLED
	_minimap_before_close = minimap.visible
	minimap.set_process(false)
	minimap.hide()
	minimap.view = null
	top_view.hide()
	_overlay.hide()
	# 次の地図は初回と同じ未設定の描画部品から組み立てる。
	var old_view = view
	view = BattleView.new()
	view.show_grid = old_view.show_grid
	view.show_zones = old_view.show_zones
	remove_child(old_view)
	old_view.queue_free()
	add_child(view)
	view.hide()
	map = null
	overview.sync(self)
	overview.source = null
	sim = null
	_empty_workspace.note.text = EmptyWorkspace.INITIAL_NOTE
	_empty_workspace.show()


# メニューを押した時点の地図だけを順に閉じる。確認で取り消したら残りを保つ。
func close_from_menu(all_tabs: bool) -> void:
	if not _close_targets.is_empty() or docs.is_empty():
		return
	if all_tabs:
		_close_targets.assign(docs)
		_close_targets.reverse()
	else:
		_close_targets.append(docs[doc_i])
	_close_next()


# 閉じた後の番号に左右されないように、地図そのものを使って次へ進む。
func _close_next() -> void:
	if not _close_targets.is_empty():
		close_tab(docs.find(_close_targets.front()))


# 保存せずに中断すると、後ろに残るタブも開いたままにする。
func _cancel_close() -> void:
	_close_targets.clear()
	_dismiss_close()


# 対象の地図を名前で示し、保存・破棄・キャンセルを選べるようにする。
func _ask_close(doc: MapDoc) -> void:
	if _closing_doc == doc:
		return
	_dismiss_close()
	_closing_doc = doc
	_close_dialog = ConfirmationDialog.new()
	_close_dialog.title = "地図を閉じる"
	_close_dialog.dialog_text = "「%s」の変更を保存しますか？" % doc.title()
	_close_dialog.ok_button_text = "保存"
	_close_dialog.cancel_button_text = "キャンセル"
	_close_dialog.add_button("保存せず閉じる", true, "discard")
	_close_dialog.confirmed.connect(_save_before_close.bind(doc))
	_close_dialog.custom_action.connect(func(action: StringName) -> void:
		if action == &"discard": close_tab(docs.find(doc), true))
	_close_dialog.canceled.connect(_cancel_close)
	_ui.add_child(_close_dialog)
	_close_dialog.popup_centered()


# 確認を取り消した時と、対象のタブを閉じた時に、同じ確認を残さない。
func _dismiss_close() -> void:
	if is_instance_valid(_close_dialog):
		_close_dialog.hide()
		_close_dialog.queue_free()
	_close_dialog = null
	_closing_doc = null


# 名前のない地図は保存先を聞き、書き込みに成功した場合だけ閉じる。
func _save_before_close(doc: MapDoc) -> void:
	_dismiss_close()
	var i := docs.find(doc)
	if i < 0:
		return
	switch_tab(i)
	if _work_destination().is_empty():
		_ask_save_as(true)
	elif _save(_work_destination()):
		close_tab(i, true)
	else:
		_cancel_close()


# タブ自体は保ったまま、渡された地図で編集内容と履歴を初期化する。
func _open_dict(m: Dictionary) -> void:
	# 置くときに浮かせる高さは地図ごとの道具の設定。別の地図を開いたら物の定義のまま（-1）に戻す（#814）。
	place_lift = -1
	_load_map(m)
	layer_stack = preload("layer_stack.gd").new()
	layer_stack.reset(self)
	_bind_layer_panel()
	gimmick_docs.clear()
	_original_docs.clear()
	for p in map.gimmicks:
		var loaded := DataLoader.load_gimmicks([p], map.gimmick_scripts,map.terrain_aliases)
		if not loaded.is_empty():
			if not map.gimmick_scripts.has(p):
				_original_docs[p] = loaded[0].duplicate(true)
			gimmick_docs.append({"path": String(p), "data": loaded[0]})
	camera.position = to_screen(map.width * 0.5, map.height * 0.5, 0.0)
	_apply_zoom()
	history.clear()
	dirty = false
	_update_title()

# 新しい地図・復元したタブの一覧を、現在のレイヤーに結び直す。
func _bind_layer_panel() -> void:
	if selection_extras.ed: selection_extras.refresh()
	if path_tool.ed: path_tool.refresh()
	if is_instance_valid(_height_ui.layer_panel):
		_height_ui.layer_panel.bind_stack()

# 地形と表示だけを構築し、台本・履歴は呼び出し元が管理する。
func _load_map(m: Dictionary, keep_mask := false, expanding_footprint := false) -> void:
	_finish_map_input()
	revision += 1
	_hover = Vector2i(-1,-1)
	for tool in tools:
		if tool.key == KEY_C: tool.reset_selection()
	display.clear()
	var large:bool=int(m.size[0])+int(m.size[1])>512
	if map != null or large:
		var grid: bool = view.show_grid
		var zones: bool = view.show_zones
		var previous_view = view
		remove_child(previous_view)
		view = preload("large_terrain_view.gd").new() if large else BattleView.new()
		if expanding_footprint and not large:
			view.inherit_batch_assets(previous_view)
		previous_view.queue_free()
		view.show_grid = grid
		view.show_zones = zones
		add_child(view)
	_deferred_height_rect = Rect2i()
	map = BattleMap.new()
	map.show_terrain_blend = terrain_blend_enabled
	map.setup(m, common_terrain_defs, data["rules"], data["objects"],terrain_library_root)
	_sync_world_assets()
	map.moves = data.get("move_types",{})
	var dimensions := Vector2i(map.width, map.height)
	if not keep_mask or selection_mask.dimensions != dimensions:
		selection_mask = preload("selection_mask.gd").new(dimensions)
	elif selection_mask.active:
		selection_tool().rect = selection_mask.bounds()
	symmetry_center = Vector2(map.width - 1, map.height - 1) * 0.5
	_pick_symmetry_center = false
	if not keep_mask or mask.size() != map.width * map.height:
		mask = PackedByteArray()
		mask.resize(map.width * map.height)
	sim = BattleSim.new()
	# 足場の拡張では部隊を配置しない。体力を持つ建物は従来通り部隊として描く。
	if expanding_footprint and not map.objects.any(func(ob): return ob["def"].has("hp") and not ob["def"].get("scenery",false)):
		sim.map = map
		map.moves = BattleSim.EffectData.move_types({})
		sim.rules = data["rules"]
		sim.native = ClassDB.instantiate("BattleNative")
	else:
		sim.setup(map, {"squads": []}, data["units"], data["rules"], 1, [], {}, {}, false)
	var maxh := 0
	for v in map.heights:
		maxh = maxi(maxh, v)
	view.headroom = 255 - maxh       # どこまで高くしても絵からはみ出さないように
	view.effect_defs = data["effects"]
	view.setup(sim, tileset)
	view.visible = view_mode == "iso"
	top_view.queue_redraw()
	minimap.setup_map(view, camera, map.terrain_defs,maxh)
	view.minimap = minimap
	_section.reset_map()
	_refresh_zoom_limits()


# 素材ライブラリの地形タイルが変わったら、タイルを読み直して描き直す（元に戻すの記録は変えない）
func reload_tileset() -> void:
	_tile_root=""
	if map != null:
		_load_map(map.to_dict(), true)


# 世界の地形定義と表示用タイルをそろえる。違う世界で使った同名のタイルは再利用しない。
func _sync_world_assets() -> void:
	var terrain_model: Dictionary = map.terrain_asset_model()
	if _tile_world != map.world or _tile_root != terrain_library_root or _tile_asset_model != terrain_model:
		_tile_world = map.world
		_tile_root = terrain_library_root
		_tile_asset_model = terrain_model
		data.tileset = DataLoader.TerrainAssets.tileset(terrain_model, DataLoader.load_json(DataLoader.TerrainAssets.TILESET), terrain_library_root)
		tileset=TilesetRes.new()
		tileset.setup(data.tileset)
	data.terrains=map.base_terrain_defs
	tileset.apply_terrain_definitions(map.terrain_defs)
	_height_ui.palette.sync_world(self)
	_height_ui.object_palette.sync_world(self)


# 作者の保存後と地図の世界変更後に、編集中のマス・レイヤー・履歴を保って表示を更新する。
func refresh_world_terrains() -> void:
	if map==null:return
	map.common_terrain_defs=common_terrain_defs
	map.base_terrain_defs = DataLoader.TerrainAssets.definitions(map.terrain_asset_model(), common_terrain_defs, terrain_library_root, map.terrain_aliases)
	map.refresh_terrain_overrides()
	_tile_root=""
	_sync_world_assets()
	view.setup(sim,tileset)
	minimap.setup(view,camera,map.terrain_defs)
	view.minimap=minimap
	overview.source=null
	revision+=1
	top_view.queue_redraw()
	_overlay.queue_redraw()


# 地図全体の交換を一回で元に戻せるようにする。
func replace_map(d: Dictionary, record := true, previous: Dictionary = {}, keep_footprint := false, keep_layers := false) -> void:
	# 交換前の地図で描いた断面を、その地図の履歴として先に確定する。
	_section.finish_drag()
	if record:
		_push_record({"layers_before":layer_stack.export_layers() if layer_stack.layers.size() > 1 else {}, "snapshot_before": map.to_dict().duplicate(true) if previous.is_empty() else previous.duplicate(true), "snapshot_after": d.duplicate(true),
			"selection_before": selection_mask.copy(), "rect_before": selection_tool().rect}, "地図の入れ替え")
	_load_map(d, false, keep_footprint)
	if not keep_layers: layer_stack.reset(self)
	if not keep_footprint:
		_select_tool(tool_i)
	dirty = true
	_update_title()


# プレビューや地形変化の下書き中でも、元の地形と編集済み台本を一緒に保存する。
var trim_void := true
var show_void := true
var expand_void := true

func map_for_save() -> Dictionary:
	_click_before.clear()
	var tool = tools[tool_i]
	var saved: Dictionary
	if tool.has_method("seek") and tool._preview:
		saved = tool.preview_map_for_save()
	elif _recording != null:
		saved = map.to_dict(_recording._record_terrain, _recording._record_heights)
	else:
		saved = map.to_dict()
	var embedded := {}
	for d in gimmick_docs:
		if not _original_docs.has(d.path) or _original_docs[d.path] != d.data:
			embedded[d.path] = d.data
	if embedded.is_empty(): saved.erase("gimmick_scripts")
	else: saved.gimmick_scripts = embedded
	if trim_void and not map.void_cells.is_empty():
		var box:=preload("../map_footprint.gd").ground_bounds(map)
		if box.size!=Vector2i(map.width,map.height):
			var working:=BattleMap.new()
			working.setup(saved,map.common_terrain_defs,map.rules,map.common_object_defs,map.terrain_library_root)
			saved=preload("resize_map.gd").model(working,box.size,-box.position,"grass",map.sea,false,false,[0,0,0,0,0])
	return saved


# 作業中の地図の保存先。初めてなら元の地図の隣に作る。
func _work_destination() -> String:
	var doc := docs[doc_i]
	if not doc.work_path.is_empty(): return doc.work_path
	return files.work_path_for(doc.game_path if current_path.is_empty() else current_path)


# 保存先のない新規地図だけ名前を聞く。
func _save_current() -> void:
	var path := _work_destination()
	if path.is_empty(): _ask_save_as()
	else: _save(path)


# レイヤーと台本を含む作業ファイルを保存し、このタブの未保存の印を消す。
func _save(path: String) -> bool:
	transform_tools.cancel(self)
	var other := _find_path(path)
	if other >= 0 and other != doc_i:
		_message("ほかのタブで開いています：%s" % path)
		return false
	# #808：名前を付けていない新しい地図は、保存したファイル名を地図の名前（タブの名前）にする。
	if map.name.strip_edges().is_empty() or map.name == "新しい地図":
		map.name = path.get_file().get_basename()
	var problem: String = files.write_work(path, true)
	if not problem.is_empty():
		_message("保存できませんでした：%s　%s" % [path, problem])
		return false
	var doc := docs[doc_i]
	if path != _work_destination() or doc.game_path.is_empty():
		doc.game_path = files.game_path_for(path)
	doc.work_path = path
	current_path = path
	files.remember(path)
	dirty = false
	_update_title()
	var probs: Array = preload("res://scripts/map_check.gd").run(map)
	if probs.is_empty():
		_message("保存しました：%s" % path)
	else:
		_message("保存しました：%s（地図の検査で注意が %d 件。右下の一覧から、その場所へ飛べます）" % [path, probs.size()])
	_show_check_problems(probs)
	return true


# 保存の時の地図の検査の注意を、右下の一覧に出す（無ければ閉じる、#823）。
func _show_check_problems(probs: Array) -> void:
	var panel = _ui.get_node_or_null("MapCheckProblems") if _ui != null else null
	if probs.is_empty():
		if panel != null:
			panel.clear_results()
		return
	if panel == null:
		panel = preload("map_check_problems.gd").new()
		panel.editor = self
		_ui.add_child(panel)
	panel.show_results(probs)


# 重ねた地図を従来の形式で書き出す。作業ファイルの未保存の印は保つ。
func _export_map(path: String) -> bool:
	transform_tools.cancel(self)
	if files.is_work_path(path) or (not docs[doc_i].work_path.is_empty() and _find_path(path) == doc_i):
		_message("ゲーム用の地図には作業ファイルと別の名前を指定してください")
		return false
	var other := _find_path(path)
	if other >= 0 and other != doc_i:
		_message("ほかのタブで開いています：%s" % path)
		return false
	var doc := docs[doc_i]
	var model := map_for_save()
	var sprite_assets := preload("res://scripts/gimmick_sprite_assets.gd")
	var plan := sprite_assets.plan_map(model, "", true)
	var problem: String = plan.problem
	if problem.is_empty():
		var loops := DataLoader.ObjectLoops.plan_map(model, "", map.common_object_defs)
		problem = loops.problem
		plan.sheets.merge(loops.sheets)
	if problem.is_empty():
		var terrain := DataLoader.TerrainAssets.plan_map(model, "", false)
		problem = terrain.problem
		plan.sheets.merge(terrain.sheets)
	if problem.is_empty():
		plan.sheets.merge(DataLoader.MapBackdrop.plan_map(model).sheets)
		problem = sprite_assets.write_sheets(plan.sheets, path)
	if not problem.is_empty():
		_message("書き出せませんでした：%s　%s" % [path, problem])
		return false
	var content := BattleMap.dict_to_text(model)
	if content.sha256_text() == doc.original_game_digest:
		content = doc.original_game_text
	if not files.write_text(path, content):
		_message("書き出せませんでした：%s" % path)
		return false
	doc.game_path = path
	_message("ゲーム用の地図を書き出しました：%s" % path)
	return true


# 初めての書き出しと名前を付けて書き出す操作は保存先を聞く。
func _export_current(choose := false) -> void:
	if choose or docs[doc_i].game_path.is_empty(): _ask_save_as(false, true)
	else: _export_map(docs[doc_i].game_path)


# 未保存の編集内容を独立した戦闘窓に渡す。読み終わった一時地図は子側で片付ける。
func _test_battle() -> void:
	_test_motion_battle({})


func _open_test_battle_setup() -> void:
	if map == null or doc_i < 0:
		_message("試験戦闘に使う地図を開いてください")
		return
	# 先に出ている確認（復元できる作業など）に答えてから開く。窓を重ねない。
	var waiting = autosave.recovery
	if is_instance_valid(waiting) and waiting.visible:
		_message("先に「%s」に答えてください。答えると試験戦闘の編成を開きます" % waiting.title)
		waiting.grab_focus()
		if not waiting.visibility_changed.is_connected(_open_test_battle_setup):
			waiting.visibility_changed.connect(_open_test_battle_setup, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
		return
	var dialog := preload("test_battle_setup.gd").new()
	dialog.name = "TestBattleSetup"
	dialog.map = map
	var tool = tools[tool_i]
	if tool.has_method("seek") and tool._preview:
		# 台本を下見していても、試戦は編集中の元の地面から始まる。
		dialog.map = BattleMap.new()
		dialog.map.setup(tool.preview_map_for_save(), map.common_terrain_defs, map.rules, map.common_object_defs, map.terrain_library_root)
	dialog.units = DataLoader.units_for({})
	dialog.edit_deployment = _open_trial_deployment_tool
	dialog.launch = func(setup: Dictionary) -> bool: return _test_motion_battle({}, setup, dialog.work)
	add_child(dialog)
	dialog.popup_centered(Vector2i(620, 290))


# 編成の案内から、足りない側の配置区域を引く道具へ移る。
func _open_trial_deployment_tool(role: String, direction: String) -> void:
	var index: int = _tool_numbers.tool_deploy
	var tool = tools[index]
	tool.role = role
	tool.dir = direction
	tool.team = -1
	set_mode("region", index)


func _test_motion_battle(motion_preview: Dictionary, test_setup: Dictionary = {}, trial_work: Dictionary = {}) -> bool:
	if map == null or doc_i < 0:
		_message("試験戦闘に使う地図を開いてください")
		return false
	if not motion_preview.is_empty():
		var rig: Dictionary = motion_preview.get("data", {})
		var problem := preload("res://scripts/motion_rig.gd").validate(rig)
		if not problem.is_empty():
			_message(problem)
			return false
	var token := Crypto.new().generate_random_bytes(16).hex_encode()
	var path := "user://editor_preview_%s.json" % token
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_message("試験戦闘用の地図を作れませんでした")
		return false
	var snapshot := map_for_save()
	if not test_setup.is_empty():
		snapshot[DataLoader.TEST_BATTLE_SETUP_KEY] = test_setup
		if not trial_work.is_empty():
			snapshot[DataLoader.TEST_BATTLE_WORK_KEY] = DataLoader.test_battle_work(trial_work)
	if motion_preview.is_empty() and test_setup.is_empty() and not DataLoader.ObjectLoops.has_references(snapshot) \
			and not snapshot.has(DataLoader.TerrainAssets.FIELD) and not snapshot.has(DataLoader.MapBackdrop.SOURCE):
		file.store_string(BattleMap.dict_to_text(snapshot))
	else:
		if not motion_preview.is_empty(): snapshot["_motion_preview"] = motion_preview
		file.store_string(JSON.stringify(snapshot))
	file.flush()
	var error := file.get_error()
	file.close()
	var args := PackedStringArray(["--path", ProjectSettings.globalize_path("res://"), "res://scenes/main.tscn", "--", "editor_preview=" + token])
	if error != OK or _launch_test_battle(args) < 0:
		DirAccess.remove_absolute(path)
		_message("試験戦闘を起動できませんでした")
		return false
	_message("編集中の地図で試験戦闘を開きました")
	return true


func _launch_test_battle(args: PackedStringArray) -> int:
	return OS.create_process(OS.get_executable_path(), args)


func _ask_save_as(close_after := false, game := false) -> void:
	var doc := docs[doc_i]
	var d := FileDialog.new()
	d.file_mode = FileDialog.FILE_MODE_SAVE_FILE
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.filters = PackedStringArray(["*.json ; ゲーム用の地図" if game else "*.work.json ; 作業ファイル"])
	d.use_native_dialog = true
	d.title = "ゲーム用の地図を書き出す" if game else "地図を保存"
	var target := doc.game_path if game else _work_destination()
	if not target.is_empty():
		d.current_path = ProjectSettings.globalize_path(target)
	else:
		d.current_file = map.name.validate_filename() + (".json" if game else ".work.json")
	d.file_selected.connect(func(p: String) -> void:
		var i := docs.find(doc)
		if i >= 0:
			switch_tab(i)
			var saved := _export_map(p) if game else _save(files.work_path_for(p))
			if close_after:
				if saved: close_tab(i, true)
				else: _cancel_close()
		d.queue_free())
	if close_after: d.canceled.connect(_cancel_close)
	d.canceled.connect(d.queue_free)
	_ui.add_child(d)
	d.popup_centered(Vector2i(900, 600))


# 最近の一覧からの呼び出しも、今の地図をタブに残したまま開く。
func confirm_open(action: Callable) -> void:
	action.call()


func _ask_open() -> void:
	_open_dialog(false)


# 開く場所を通常の地図またはバックアップに合わせる。
func _open_dialog(backup: bool) -> void:
	var d := FileDialog.new()
	d.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	d.access = FileDialog.ACCESS_FILESYSTEM
	d.filters = PackedStringArray(["*.json ; 地図・作業ファイル", "*.work.json ; 作業ファイル"])
	d.use_native_dialog = true
	d.title = "バックアップを開く" if backup else "地図を開く"
	if backup:
		var dir := ProjectSettings.globalize_path(files.backup_dir)
		DirAccess.make_dir_recursive_absolute(dir)
		d.current_dir = dir
	d.file_selected.connect(func(p: String) -> void:
		_open_path(p,backup)
		d.queue_free())
	d.canceled.connect(d.queue_free)
	_ui.add_child(d)
	d.popup_centered(Vector2i(900, 600))


func _ask_new() -> void:
	_new_dialog()

# 新しい地図の名前・大きさ・最初の地形と高さを聞く（#808）。
const NEW_MAP_TERRAINS := ["grass", "dirt", "sand", "rock", "snow", "forest", "water"]

func _new_dialog() -> void:
	var d := ConfirmationDialog.new()
	d.title = "新しい地図"
	d.name = "NewMapDialog"
	var box := VBoxContainer.new()
	var name_field := LineEdit.new()
	name_field.name = "NewMapName"
	name_field.placeholder_text = "新しい地図"
	box.add_child(make_label("地図の名前（タブに出ます。空なら保存したファイル名）"))
	box.add_child(name_field)
	var w := _spin(8, 512, 64)
	w.name = "NewMapWidth"
	var h := _spin(8, 512, 48)
	h.name = "NewMapHeight"
	box.add_child(make_label("横のマス数"))
	box.add_child(w)
	box.add_child(make_label("縦のマス数"))
	box.add_child(h)
	var terrain := OptionButton.new()
	terrain.name = "NewMapTerrain"
	var defs: Dictionary = DataLoader.load_json("res://data/terrains.json")
	for id in NEW_MAP_TERRAINS:
		terrain.add_item(String(defs.get(id, {}).get("name", id)) if defs.get(id) is Dictionary else id)
	box.add_child(make_label("最初の地形"))
	box.add_child(terrain)
	var level := _spin(0, 255, 4)
	level.name = "NewMapLevel"
	box.add_child(make_label("最初の高さ（海面は 64）"))
	box.add_child(level)
	var note := make_note("")
	note.name = "NewMapNote"
	box.add_child(note)
	var describe := func(_i := 0) -> void:
		var id: String = NEW_MAP_TERRAINS[terrain.selected]
		var auto: bool = defs.get(id) is Dictionary and defs[id].has("auto_objects")
		note.text = "新しいタブに、全部「%s・高さ%d」の地図を作ります。" % [terrain.get_item_text(terrain.selected), int(level.value)]
		if auto: note.text += "\nこの地形には「自動の物」（木など）が決まっているので、最初から少し生えます。物モードの「自動の物」の欄で選んで消したり、固定したりできます。"
	terrain.item_selected.connect(describe)
	level.value_changed.connect(func(_v: float) -> void: describe.call())
	describe.call()
	d.add_child(box)
	d.ok_button_text = "作る"
	d.cancel_button_text = "やめる"
	d.confirmed.connect(func() -> void:
		new_tab(int(w.value), int(h.value), name_field.text, NEW_MAP_TERRAINS[terrain.selected], int(level.value))
		d.queue_free())
	d.canceled.connect(d.queue_free)
	_ui.add_child(d)
	d.popup_centered(Vector2i(460, 480))


# ---------- 道具から呼ぶもの ----------
# 地形を塗る一筆には、地面と一緒に覆い・崖の面の変更前後も残す。
func paint_material(cell: Vector2i,id: String,erase := false,channel := "") -> void:
	if not map.in_bounds(cell) or map.is_void(cell) or selection_weight(cell)<0.5: return
	if (mask_enabled and is_masked(cell)) or layer_stack.locked(self): return
	if layer_stack.layers.size()>1:
		layer_stack.edit_material(self,cell,id,erase,channel)
		return
	var i := map.idx(cell)
	var old: Array = _stroke.get(i,[map.terrain[i],map.heights[i],map.edge[i]])
	if old.size()==3: old=old+[map.cover.get(i,""),map.side.get(i,"")]
	if not _height_ui.terrain_target.write_map(self,cell,id,erase,channel): return
	_stroke[i]=old
	_terrain_color_changed=true
	map._edges.clear()
	_changed.append(cell)

# マス c を変える。terrain が "" なら地形はそのまま、h・e が -1 ならそのまま
func set_cell(c: Vector2i, terrain: String, h: int, e: int, erase_override = null) -> void:
	if not map.in_bounds(c):
		return
	var i := map.idx(c)
	if mask_enabled and i < mask.size() and mask[i] == 1:
		return
	var t0: String = map.terrain[i]
	var h0: int = map.heights[i]
	var e0: int = map.edge[i]
	var weight := selection_weight(c)
	if weight <= 0.0: return
	if (terrain != "" or h >= 0) and not layer_stack.layers.is_empty():
		if layer_stack.locked(self): return
		if layer_stack.layers.size() > 1:
			var erase: bool = terrain != "" and tool_i == _tool_numbers.tool_terrain and tools[tool_i].erasing
			layer_stack.edit_cell(self,c,terrain,h,weight,erase if erase_override == null else bool(erase_override))
			if e < 0: return
			h = -1
			terrain = ""
	var t1 := terrain if terrain != "" and weight >= 0.5 else t0
	var h1 := h if h >= 0 else h0
	if h >= 0 and weight < 1.0:
		# 同じ一筆で下見の目標値を何度更新しても、重みは元の高さに対し一度だけ掛ける。
		var base: int = _stroke[i][1] if _stroke.has(i) else h0
		h1 = clampi(base + roundi((h - base) * weight), 0, 255)
	var e1 := e if e >= 0 and weight >= 0.5 else e0
	if t1 == t0 and h1 == h0 and e1 == e0:
		return
	if not _stroke.has(i):
		_stroke[i] = [t0, h0, e0]
	if t0 != t1: _terrain_color_changed = true
	map.terrain[i] = t1
	map.heights[i] = h1
	map.edge[i] = e1
	_changed.append(c)


# ---------- 守り（マスク） ----------
func mask_count() -> int:
	return mask.count(1)


func is_masked(c: Vector2i) -> bool:
	return map.in_bounds(c) and mask[map.idx(c)] == 1


func mask_set(cells: Array[Vector2i], on: bool) -> void:
	var changed: Array = []
	for c in cells:
		if map.in_bounds(c):
			var i := map.idx(c)
			if mask[i] != int(on):
				mask[i] = int(on)
				changed.append(c)
	display.invalidate(changed)
	if not changed.is_empty(): _section.queue_redraw()


# pred(マス番号) が true のマスを、on（true 守る / false 外す / null 反転）にする
func mask_where(pred: Callable, on) -> void:
	var changed: Array = []
	for i in mask.size():
		if not pred.call(i):
			continue
		var v: int = (1 - mask[i]) if on == null else int(on)
		if mask[i] != v:
			mask[i] = v
			changed.append(Vector2i(i % map.width, i / map.width))
	display.invalidate(changed)
	if not changed.is_empty(): _section.queue_redraw()


# 個別の配置と砦の一括配置で同じ物のデータを作る。h=-1は素材の高さ。
# 置くときに浮かせる高さ（-1 は物の定義のまま。物の道具の設定で変える）
var place_lift := -1

func make_object(id: String, c: Vector2i, h: int, dir: int) -> Dictionary:
	var ob := {"id": id, "x": c.x, "y": c.y, "dx": 0.0, "dy": 0.0, "dir": dir, "h": h, "def": map.object_defs[id], "base": 0}
	if place_lift >= 0 and not map.object_defs[id].get("decal", false):
		ob["lift"] = place_lift
	return ob


# 個別の配置では足跡の重なりを調べてから登録する。
func place_object(id: String, c: Vector2i, h := -1, dir := 0) -> bool:
	var sites: Array[Vector2i] = [c]
	return place_object_line(id, sites, h, dir) == 1


# 足場、重複、複数マスの衝突を調べ、一回の地図再構築で確定する。
func place_object_line(id: String, sites: Array[Vector2i], h: int, dir: int) -> int:
	if not map.object_defs.has(id):
		return 0
	var index := _placement_index(id, h)
	var changed: Array[Vector2i] = []
	var count := 0
	for c in sites:
		var ob := make_object(id, c, h, dir)
		var cells := map.object_cells(ob)
		if not _can_place(index, c, cells):
			continue
		map.objects.append(ob)
		_record_placement(index, ob, cells)
		changed.append_array(cells)
		count += 1
	if count > 0:
		_after_objects(changed)
	return count


# 配置に使う占有マス。移動中の物だけは元の位置の占有から除く。
func _placement_index(id: String, h: int, skip := -1) -> Dictionary:
	var pdef: Dictionary = map.object_defs[id]
	var free := bool(pdef.get("overlap", false)) or place_lift > 0 or (place_lift < 0 and int(pdef.get("lift", 0)) > 0)
	return _index_core(id, h, skip, free)


# 置いてある物そのもの（浮かせる高さなどを含む）で置き場所を調べるとき
func _placement_index_for(ob: Dictionary, skip := -1, pending: Array = []) -> Dictionary:
	return _index_core(ob.id, int(ob.get("h", -1)), skip, map.overlaps_freely(ob), pending)


func _index_core(id: String, h: int, skip: int, free: bool, pending: Array = []) -> Dictionary:
	var occupied := {}
	var repeated := {}
	var support := {}
	var level := h if h >= 0 else int(map.object_defs[id].get("height", 0))
	# 地面に描く物どうしは重ねられる。地面に描く物は、ほかの物の置き場所をふさがない。
	# 「重ねて置ける物」（定義の overlap）や浮かせて置く物は、ほかの物と同じマスに置け、ほかの物もふさがない
	var pdef: Dictionary = map.object_defs[id]
	var placing_decal := bool(pdef.get("decal", false))
	var placing_free := placing_decal or free
	var placed: int = map.objects.size()
	for k in placed + pending.size():
		if k == skip: continue
		var existing: Dictionary = map.objects[k] if k < placed else pending[k - placed]
		if bool(existing.def.get("decal", false)) != placing_decal:
			continue
		if placing_free or map.overlaps_freely(existing):
			if existing.id == id:
				repeated[Vector3i(existing.x, existing.y, map.object_height(existing) if not placing_decal else 0)] = true
			continue
		if placing_decal:
			if existing.id == id:
				repeated[Vector3i(existing.x, existing.y, 0)] = true
			continue
		for e: Array in map.object_footprint(existing):
			if e[1] == "walk":
				support[e[0]] = int(existing.base) + int(e[2])
			else:
				occupied[e[0]] = true
		if existing.id == id:
			repeated[Vector3i(existing.x, existing.y, map.object_height(existing))] = true
	return {"occupied": occupied, "repeated": repeated, "support": support, "level": level, "def": pdef}


# 直線の下見も確定も、先に置けた物の足場と占有範囲を次の候補に反映する。
func _record_placement(index: Dictionary, ob: Dictionary, cells: Array[Vector2i]) -> void:
	index.repeated[Vector3i(ob.x, ob.y, map.object_height(ob))] = true
	if ob.def.get("decal", false) or map.overlaps_freely(ob): return
	var base := 0
	for cell in cells: base = maxi(base, int(index.support.get(cell, 0)))
	for e: Array in map.object_footprint(ob):
		if e[1] == "walk":
			index.support[e[0]] = base + int(e[2])
		else:
			index.occupied[e[0]] = true


# 下見の理由を確定時の判定にも使い、占有範囲の一部だけが空白や選択外の場合も防ぐ。
func _placement_reason(index: Dictionary, origin: Vector2i, cells: Array[Vector2i]) -> String:
	for cell in cells:
		if not map.in_bounds(cell): return "地図の外"
		if map.is_void(cell): return "足場がない"
		if selection_weight(cell) < 0.5: return "選択範囲の外"
		if index.occupied.has(cell): return "別の物と重なる"
	if index.repeated.has(Vector3i(origin.x,origin.y,index.level)): return "同じ高さに同じ物がある"
	return PlaceRules.reason(map, index.get("def", {}), cells)


func _can_place(index: Dictionary, origin: Vector2i, cells: Array[Vector2i]) -> bool:
	return _placement_reason(index, origin, cells).is_empty()


# つかんだマスからの移動量で移す。上に物が載った土台はその場に残す。
func move_object(k: int, delta: Vector2i) -> bool:
	if k < 0 or k >= map.objects.size() or delta == Vector2i.ZERO: return false
	var old: Dictionary = map.objects[k]
	var changed := map.object_cells(old)
	for cell in changed:
		if _object_at(cell) != k or selection_weight(cell) < 0.5: return false
	var dest := Vector2i(old.x, old.y) + delta
	var moved := old.duplicate()
	moved.x = dest.x
	moved.y = dest.y
	var cells := map.object_cells(moved)
	if not _can_place(_placement_index_for(old, k), dest, cells): return false
	map.objects.remove_at(k)
	map.objects.append(moved)
	changed.append_array(cells)
	_after_objects(changed)
	return true


# いちばん上に積まれた物を取り除く
func remove_object_at(c: Vector2i) -> void:
	var k := -1
	for i in map.objects.size():
		if map.object_cells(map.objects[i]).has(c):
			k = i
	if k < 0:
		var origin: int = map.auto_source_at(c) if map.show_auto_objects else -1
		if origin >= 0:
			for part in map.object_cells(map.auto_object_at(origin)):
				if selection_weight(part) < 0.5: return
			remember_auto_marks()
			if map.remove_auto_object(origin):
				_stroke_objects_changed = true
				_changed.append(c)
		return
	var cells: Array[Vector2i] = map.object_cells(map.objects[k])
	for cell in cells:
		if selection_weight(cell) < 0.5: return
	map.objects.remove_at(k)
	_after_objects(cells)


# 自動の物の位置を固定・削除する操作だけに、除外位置の履歴を持たせる。
func remember_auto_marks() -> void:
	if _auto_marks_before == null: _auto_marks_before = map.auto_exclusions.duplicate()

# マス c のいちばん上の物（無ければ -1）
func _object_at(c: Vector2i) -> int:
	var found := -1
	for k in map.objects.size():
		if map.object_cells(map.objects[k]).has(c):
			found = k
	return found


# 物の種類（"standing"・"decal"・"floating"）を一時的に隠す・出す。元に戻すの記録には入れない
func set_object_hidden(kind: String, hide: bool) -> void:
	if hide == map.editor_hidden.has(kind): return
	if hide: map.editor_hidden[kind] = true
	else: map.editor_hidden.erase(kind)
	map.rebuild_objects()
	for ob in map.objects:
		if map.object_kind(ob) != kind: continue
		for cc in map.object_cells(ob):
			if map.in_bounds(cc): _changed.append(cc)
	_flush()
	revision += 1
	if view.has_method("rebuild_batch"): view.rebuild_batch()
	if view.has_method("refresh_objects"): view.refresh_objects()
	_message("%sを%s" % [{"standing": "立つ物", "decal": "地面に描く物", "floating": "浮かせた物"}[kind], "隠しました（保存はされません）" if hide else "表示しました"])
	queue_redraw()


func _after_objects(cells: Array[Vector2i]) -> void:
	_stroke_objects_changed = true
	_rebuild_blocked()
	for cc in cells:
		if map.in_bounds(cc):
			_changed.append(cc)


func _rebuild_blocked() -> void:
	map.rebuild_objects()


# 中心はマス番号で表す。幅が偶数の地図では、初期軸が二つのマスの境を通る。
func symmetry_targets(c: Vector2i) -> Array[Vector2i]:
	var result: Array[Vector2i] = [c]
	if symmetry_mode == "none": return result
	var reflected := Vector2i((2.0 * symmetry_center).round()) - c
	var images: Array[Vector2i] = []
	if symmetry_mode in ["left_right", "four"]: images.append(Vector2i(reflected.x, c.y))
	if symmetry_mode in ["up_down", "four"]: images.append(Vector2i(c.x, reflected.y))
	if symmetry_mode == "four": images.append(reflected)
	for target in images:
		if map.in_bounds(target) and not result.has(target): result.append(target)
	return result


# 元の形が優先。鏡像と重なるマスも、同じ一回の適用中に二重には扱わない。
func symmetry_sources(originals: Array) -> Dictionary:
	var sources := {}
	for c in originals: sources[c] = c
	if symmetry_mode != "none":
		for c in originals:
			for target in symmetry_targets(c):
				if not sources.has(target): sources[target] = c
	return sources


# 一筆のブラシ・四角・直線・塗りつぶしへ対称なマスを加える。
func symmetry_cells(originals: Array[Vector2i]) -> Array[Vector2i]:
	if symmetry_mode == "none": return originals
	var sites: Array[Vector2i] = []
	sites.assign(symmetry_sources(originals).keys())
	return sites


# 地形の編集と守りだけが対称ブラシの下見を使う。
func _uses_symmetry() -> bool:
	return tool_i in [_tool_numbers.tool_terrain, _tool_numbers.tool_height, _tool_numbers.tool_edge, _tool_numbers.tool_mask, _tool_numbers.tool_shape]


# 格子上の中心軸を、斜面にも沿う点線で描く。
func _draw_symmetry_axes(node: Node2D, surface=null) -> void:
	if symmetry_mode == "none": return
	if surface==null:surface=self
	var center := symmetry_center + Vector2(0.5, 0.5)
	var ink := Color(1, 0.62, 0.93, 0.95)
	var unit := 1.0 / node.get_global_transform_with_canvas().get_scale().x
	for vertical: bool in [true, false]:
		if vertical and symmetry_mode == "up_down": continue
		if not vertical and symmetry_mode == "left_right": continue
		var previous:Vector2 = surface._g(center.x, 0) if vertical else surface._g(0, center.y)
		for i in range(1, (map.height if vertical else map.width) + 1):
			var point:Vector2 = surface._g(center.x, i) if vertical else surface._g(i, center.y)
			if previous != point:
				node.draw_dashed_line(previous, point, ink, 2 * unit, 4 * unit)
			previous = point


# 各道具が使う基本のブラシの範囲。
func brush_cells(center: Vector2i) -> Array[Vector2i]:
	if map == null: return []
	if brush_tools.terrain_brush(self) and tools[tool_i].tip_index != 0:
		return brush_tools.stamp_cells(self,center)
	var diameter := brush_diameter if tools[tool_i].uses_brush() else 1
	return MapBrush.cells(center, diameter, map)


# 縮小時にも読める筆先の外周を、真上または斜めの描画座標で返す。
func get_brush_outline(center: Vector2i) -> PackedVector2Array:
	return MapBrush.outline(self, center)


func terrain_ids() -> Array[String]:
	var out: Array[String] = []
	for id in data["terrains"]:
		if typeof(data["terrains"][id]) == TYPE_DICTIONARY:
			out.append(String(id))
	return out


# ---------- 塗る・元に戻す ----------
# クリックやキーによる一連の編集を記録する。
func begin_edit() -> void:
	layer_stack.touched.clear()
	_stroke = {}
	_stroke_objects = map.objects.duplicate()
	_auto_marks_before = null
	_stroke_objects_changed = false
	_stroke_meta = _meta_state()
	_stroke_meta_changed = false


func edit_selection() -> EditorSelectionMask:
	return selection_mask.binary_view() if mode == "terrain" else selection_mask


# 未選択なら全マスに、選択中ならそのマスの割合だけ編集を効かせる。
func selection_weight(c: Vector2i) -> float:
	if not selection_mask.active: return 1.0
	var weight := selection_mask.value(c)
	if mode == "terrain": return 1.0 if weight >= 0.5 else 0.0
	return weight


# 選択だけを履歴に残す。地図ファイルには保存しないため、未保存の印は変えない。
func apply_selection(next, label: String) -> void:
	if next.dimensions != Vector2i(map.width, map.height): return
	var old_rect: Rect2i = selection_tool().rect
	var new_rect: Rect2i = next.bounds() if next.active else Rect2i()
	if old_rect == new_rect and selection_mask.active == next.active and selection_mask.values == next.values: return
	var before = selection_mask.copy()
	var after = next.copy()
	_restore_selection(after, new_rect)
	history.push(label, _restore_selection.bind(before, old_rect), _restore_selection.bind(after, new_rect))


# 旧来の矩形を使うコピー・移動の道具にも、現在の選択の外接矩形を渡す。
func _restore_selection(saved, rect: Rect2i) -> void:
	selection_mask = saved.copy()
	selection_tool().rect = rect
	_overlay.queue_redraw()


# 選択の表示状態もこの地図の履歴に記録し、選択率と地図の保存状態は保つ。
func toggle_selection_visibility() -> void:
	var before: bool = selection_tool().selection_visible
	_set_selection_visibility(not before)
	history.push("選択の表示の切り替え", _set_selection_visibility.bind(before), _set_selection_visibility.bind(not before))


# 取り消し・やり直しも同じ表示の切り替えを使う。
func _set_selection_visibility(on: bool) -> void:
	selection_tool().selection_visible = on
	_overlay.queue_redraw()


# どの道具からでも共通の選択範囲と貼り付けを使う。
func selection_tool():
	return tools[_tool_numbers["tool_select"]]


# 指定したマスを左上にして、写した層を一件の履歴として貼る。
func paste_at(cell: Vector2i, options: Dictionary) -> int:
	return selection_tool().paste_at(cell, options)


func _captures_endpoint() -> bool:
	if not _painting:
		return false
	if mode == "region":
		return tools[tool_i].has_method("set_selected_bounds")
	return mode == "height" and _height_ui.selected_id in ["ramp", "terrace", "shape"]

func _begin_stroke() -> void:
	var selection = selection_tool()
	if selection.pasting:
		paste_at(_hover, {})
		selection.set_pasting(false)
		return
	if _section.is_visible_in_tree() and _section.pick_endpoint(_hover):
		return
	_section.finish_drag()
	begin_edit()
	_painting = true
	_repeat_t = 0.0
	_last_brush_center = Vector2i(-1, -1)
	_cell_tip_first=true
	tools[tool_i].begin_stroke(_hover)
	_apply_tool()


var _cell_tip_path:=preload("cell_brush_stroke.gd").new()
var _cell_tip_first:=true
var _cell_tip_center:=Vector2i.ZERO

func _apply_tool(held_seconds := 0.0) -> void:
	if tools[tool_i].uses_shape():
		return
	if brush_tools.terrain_brush(self) or (brush_tools.enabled(self) and _height_ui.selected_id in ["mask","fix"]):
		var centers:Array[Vector2i]=[]
		if _cell_tip_first:
			_cell_tip_first=false
			_cell_tip_path.begin(self,_hover)
			centers.append(_hover)
		else:
			centers=_cell_tip_path.advance(_hover)
		var spray: bool = mode == "terrain" and tools[tool_i].paint_kind == "airbrush"
		if spray and centers.is_empty(): centers.append(_hover)
		for center in centers:
			_cell_tip_center=center
			var sites := brush_cells(center) if mode == "terrain" else brush_tools.stamp_cells(self,center)
			if spray and held_seconds > 0: tools[tool_i].spray(sites,held_seconds / centers.size())
			else: tools[tool_i].apply(sites)
	else:
		tools[tool_i].apply(brush_cells(_hover))
	_last_brush_center = _hover
	_last_brush_diameter = brush_diameter
	_flush()


func _end_stroke() -> void:
	if not _painting:
		return
	# 解放までに次の描画フレームが来なくても、地形ブラシは終点まで塗る。
	if brush_tools.terrain_brush(self) and map.in_bounds(_hover) and _hover != _last_brush_center:
		_apply_tool(_repeat_t)
	tools[tool_i].end_stroke()
	_painting = false
	end_edit()
	_finish_click_record()

func _finish_click_record() -> void:
	if not _click_before.is_empty():
		var previous: Array = _click_before.past
		if not history._past.is_empty() and (previous.is_empty() or not is_same(previous.back(), history._past.back())):
			_click_before.record = history._past.back()


# ダブルクリックの一打目だけを戻す。上限で押し出された履歴と以前の「やり直し」も戻す。
func _remember_click(point: Vector2) -> void:
	_click_pos = point
	_click_before = {"past":history._past.duplicate(),"future":history._future.duplicate(),
		"dirty":dirty,"selection":selection_tool().rect}

func _revert_map_click() -> void:
	if _click_before.is_empty(): return
	if _click_before.has("record"):
		if history._past.is_empty() or not is_same(history._past.back(), _click_before.record): return
		history.undo()
		history._past.assign(_click_before.past)
		history._future.assign(_click_before.future)
		history.changed.emit()
		dirty = _click_before.dirty
		_update_title()
	selection_tool().rect = _click_before.selection


# 差分を一件の履歴として確定する。記録名を省略した道具では従来の道具名を使う。
func end_edit(label := "") -> void:
	if tools[_tool_numbers.tool_terrain].paint_engine.finish_fill(self, tools[tool_i].title if label.is_empty() else label): return
	flush()
	layer_stack.finish_cells(self,tools[tool_i].title if label.is_empty() else label)
	if _stroke.is_empty() and not _stroke_objects_changed and not _stroke_meta_changed:
		return
	var rec := {"cells": {}, "objects_before": _stroke_objects if _stroke_objects_changed else null,
		"objects_after": map.objects.duplicate() if _stroke_objects_changed else null,
		"meta_before": _stroke_meta if _stroke_meta_changed else null,
		"meta_after": _meta_state() if _stroke_meta_changed else null}
	if _auto_marks_before != null:
		rec.marks_before = _auto_marks_before
		rec.marks_after = map.auto_exclusions.duplicate()
	for i in _stroke:
		rec["cells"][i] = [_stroke[i], [map.terrain[i], map.heights[i], map.edge[i]]]
		if _stroke[i].size()>=5:
			rec["cells"][i][1].append_array([map.cover.get(i,""),map.side.get(i,"")])
	layer_stack.preview.emit()
	_push_record(rec, tools[tool_i].title if label.is_empty() else label)
	dirty = true
	_update_title()


# 元に戻す（塗っている途中は何もしない）
func undo() -> void:
	transform_tools.cancel(self)
	if not _painting:
		_section.finish_drag()
		history.undo()


# やり直す（塗っている途中は何もしない）
func redo() -> void:
	transform_tools.cancel(self)
	if not _painting:
		_section.finish_drag()
		history.redo()


# パネルなどが自分で変えた値を記録する（変更はもう済んでいる前提）
func push_custom(label: String, undo_func: Callable, redo_func: Callable) -> void:
	history.push(label, undo_func, redo_func)
	dirty = true
	_update_title()


# 地図の編集の記録（end_edit などで作る辞書）を history に入れる
func _push_record(rec: Dictionary, label: String) -> void:
	history.push(label, _apply_record.bind(rec, true), _apply_record.bind(rec, false))


# 元に戻す・やり直しのボタンを、押せるかどうかと説明に合わせる
func _update_history_buttons() -> void:
	history.byte_limit=_height_ui.settings.history_mb*1048576
	if is_instance_valid(_height_ui.history_panel): _height_ui.history_panel.refresh()
	if map != null and tool_i >= 0 and tool_i < tools.size() and tools[tool_i].has_method("refresh_after_history"):
		tools[tool_i].refresh_after_history()
	if undo_button == null:
		return
	undo_button.disabled = history.undo_count() == 0
	redo_button.disabled = history.redo_count() == 0
	undo_button.tooltip_text = ("元に戻す：" + history.undo_label()) if history.undo_count() > 0 else "元に戻す"
	undo_button.tooltip_text += "（Ctrl+Z）"
	redo_button.tooltip_text = ("やり直し：" + history.redo_label()) if history.redo_count() > 0 else "やり直し"
	redo_button.tooltip_text += "（Ctrl+Y）"


# 記録しておいた編集前または編集後の状態を地図に反映する。
func _apply_record(rec: Dictionary, use_before: bool) -> void:
	if rec.has("snapshot_before"):
		replace_map(rec["snapshot_before" if use_before else "snapshot_after"], false)
		if use_before and not rec.get("layers_before",{}).is_empty(): layer_stack.import_layers(self,rec.layers_before)
		if use_before and rec.has("selection_before"):
			_restore_selection(rec.selection_before, rec.rect_before)
		return
	for i in rec["cells"]:
		var v: Array = rec["cells"][i][0 if use_before else 1]
		if map.terrain[i] != v[0]: _terrain_color_changed = true
		map.terrain[i] = v[0]
		map.heights[i] = v[1]
		map.edge[i] = v[2]
		if v.size()>=5:
			for field in layer_stack.Surfaces.KEYS.size():
				var key: String = layer_stack.Surfaces.KEYS[field]
				if v[field+3]=="": map.get(key).erase(i)
				else: map.get(key)[i]=v[field+3]
			_terrain_color_changed=true
			map._edges.clear()
		_changed.append(Vector2i(i % map.width, i / map.width))
	var objs = rec["objects_before"] if use_before else rec["objects_after"]
	if objs != null:
		var cells: Array[Vector2i] = []
		for ob in map.objects + objs:
			cells.append_array(map.object_cells(ob))
		if rec.has("marks_before"):
			map.auto_exclusions = rec["marks_before" if use_before else "marks_after"].duplicate()
		map.objects = (objs as Array).duplicate()
		if rec.has("marks_before"): map.refresh_auto_objects()
		_rebuild_blocked()
		for cc in cells:
			if map.in_bounds(cc):
				_changed.append(cc)
	var meta = rec.get("meta_before") if use_before else rec.get("meta_after")
	if meta != null:
		_set_meta_state(meta)
		_select_tool(tool_i)   # 一覧を作り直す
	dirty = true
	_update_title()
	_flush()


# ---------- 地点・区域・効果範囲・配置区域 ----------
func _meta_state() -> Dictionary:
	return {"points": map.points.duplicate(), "areas": map.areas.duplicate(),
		"zones": map.zones.duplicate(true), "deploy": map.deploy.duplicate(true),
		"terrain_overrides": map.terrain_overrides.duplicate(true), "gimmicks": map.gimmicks.duplicate(), "docs": gimmick_docs.duplicate(true)}


func _set_meta_state(m: Dictionary) -> void:
	map.points = (m["points"] as Dictionary).duplicate()
	map.areas = (m["areas"] as Dictionary).duplicate()
	map.zones = (m["zones"] as Array).duplicate(true)
	map.deploy = (m["deploy"] as Array).duplicate(true)
	map.terrain_overrides = (m["terrain_overrides"] as Dictionary).duplicate(true)
	map.refresh_terrain_overrides()
	_sync_world_assets()
	display.clear()
	map.gimmicks = (m["gimmicks"] as Array).duplicate()
	gimmick_docs = (m["docs"] as Array).duplicate(true)
	if tools[tool_i].has_method("changed"):
		tools[tool_i].changed()


# 素材ライブラリを読み直す（素材を取り込んだ・性質を変えたとき）
func reload_library() -> void:
	data["objects"] = Library.load_objects()
	map.set_object_definitions(data["objects"], map.object_loop_model())
	var keep: Array = []
	for ob in map.objects:
		if map.object_defs.has(ob["id"]):
			ob["def"] = map.object_defs[ob["id"]]
			keep.append(ob)
	map.objects = keep
	map.rebuild_objects()
	map.refresh_auto_objects()
	_icons.clear()
	_ghost.clear()
	view.rebuild_batch()
	_section.queue_redraw()


# ---------- マップギミックの台本 ----------
func new_gimmick_doc(event_name := "新しいイベント", copied_data: Dictionary = {}) -> void:
	begin_meta_edit()
	var base := current_path.get_file().get_basename() if current_path != "" else "new_map"
	var names: Array = map.gimmicks.map(func(n): return String(n).trim_suffix(".json"))
	var path := unique_name("gimmicks/%s_gimmick" % base, names) + ".json"
	var data: Dictionary = copied_data if not copied_data.is_empty() else {
		"format": "vahren-gimmick", "version": 1, "name": event_name,
		"start": {"type": "time", "t": 0}, "tracks": []}
	gimmick_docs.append({"path": path, "data": data})
	map.gimmicks.append(path)
	end_meta_edit()


static func gimmick_to_text(d: Dictionary) -> String:
	var parts: Array[String] = []
	for k in ["format", "version", "name", "start", "trigger", "result_signal"]:
		if d.has(k):
			parts.append(' "%s": %s' % [k, JSON.stringify(d[k])])
	var rows: Array[String] = []
	for tr in d.get("tracks", []):
		if tr.get("cells") is Array and tr["cells"].size() > 0:
			var body: Dictionary = tr.duplicate()
			var cells: Array = body["cells"]
			body.erase("cells")
			var head := JSON.stringify(body)
			var cl: Array[String] = []
			for c in cells:
				cl.append("    " + JSON.stringify(c))
			rows.append("  " + head.substr(0, head.length() - 1) + ', "cells": [\n' + ",\n".join(cl) + "\n  ]}")
		else:
			rows.append("  " + JSON.stringify(tr))
	parts.append(' "tracks": [\n' + ",\n".join(rows) + "\n ]")
	return "{\n" + ",\n".join(parts) + "\n}\n"


# 下の欄（タイムライン）を出す・しまう
func set_bottom_panel(panel: Control) -> void:
	if panel != null and panel.get_parent() == null:
		_bottom_dock.add_child(panel)
		panel.owner = self
	for child in _bottom_dock.get_children():
		child.visible = child == panel
	_bottom_dock.visible = panel != null


# 地形の変化を描いて記録している間、上に「決定」「やめる」を出す
func begin_recording(tool) -> void:
	_recording = tool
	if _record_bar == null:
		_record_bar = PanelContainer.new()
		_record_bar.add_theme_stylebox_override("panel", _panel_style(Color(0.55, 0.25, 0.1, 0.95)))
		_record_bar.anchor_left = 0.5
		_record_bar.anchor_right = 0.5
		_record_bar.offset_left = -420
		_record_bar.offset_right = 420
		_record_bar.offset_top = _inspector.global_position.y + 12
		var row := HBoxContainer.new()
		var l := Label.new()
		l.text = "地形の変化を記録中：地形・高さの道具で「変化した後の形」を描いてください"
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		row.add_child(_button("決定", func() -> void: _recording.finish_record(true)))
		row.add_child(_button("やめる", func() -> void: _recording.finish_record(false)))
		_record_bar.add_child(row)
		# Place the modal recording controls after the minimap for drawing and GUI picking.
		_record_bar.theme = _ui.theme
		_ui.get_parent().add_child(_record_bar)
	_record_bar.visible = true


func end_recording() -> void:
	_recording = null
	if _record_bar != null:
		_record_bar.visible = false


# 道具がドラッグ中に地点などを変えたとき
func meta_changed() -> void:
	_stroke_meta_changed = true


# ボタンなど、ドラッグ以外で地点などを変えるときは、begin と end で挟む（元に戻すに記録される）
func begin_meta_edit() -> void:
	_meta_edit = _meta_state()


func end_meta_edit() -> void:
	if _meta_edit == null:
		return
	_push_record({"cells": {}, "objects_before": null, "objects_after": null, "meta_before": _meta_edit, "meta_after": _meta_state()}, "地点などの変更")
	_meta_edit = null
	dirty = true
	_update_title()


func unique_name(base: String, names: Array) -> String:
	if not names.has(base):
		return base
	var i := 2
	while names.has("%s%d" % [base, i]):
		i += 1
	return "%s%d" % [base, i]


# 地図上の座標を、現在の表示での描画位置に変換する。
func to_screen(x: float, y: float, h: float) -> Vector2:
	if view_mode == "top":
		return Vector2(x, y) * TOP_CELL
	return view.world(x, y, h)


# 描画位置から地図上の小数座標を求める。斜めでは従来どおり地面の高さを考慮する。
func to_map(p: Vector2) -> Vector2:
	if view_mode == "top":
		return p / TOP_CELL
	return view.screen_to_map(p)


# 道具が描く四隅の高さ。真上から見ると高さは描画位置に影響しない。
func corners(c: Vector2i) -> PackedFloat32Array:
	if view_mode == "top":
		return PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	if (overview.visible or split_view.enabled) and overview.source == map:
		var h := float(map.h_at(c))
		return PackedFloat32Array([h,h,h,h])
	return view.renderer.corners_of(c)


# カメラの中心にある地図上の位置を保って表示を切り替える。
func set_view_mode(m: String) -> void:
	if split_view.enabled and m in ["top","iso"]:
		split_view.activate_kind(m)
		return
	if m == view_mode or m not in ["iso", "top"]:
		return
	_section.finish_drag()
	if _painting: _end_stroke()
	var center := to_map(camera.position)
	view_mode = m
	view.visible = m == "iso"
	top_view.visible = m == "top"
	camera.position = _g(center.x, center.y)
	_refresh_zoom_limits()
	camera.force_update_scroll()
	_hover = Vector2i(-1, -1)
	_top_button.set_pressed_no_signal(top_view.visible)
	display.clear()
	_overlay.queue_redraw()
	_section.queue_redraw()
	minimap.queue_redraw()


# 編集表示の好みはタブを切り替えても保ち、通常・縮小・二画面を同じ状態にする。
func set_terrain_blend_enabled(enabled: bool) -> void:
	if terrain_blend_enabled == enabled: return
	terrain_blend_enabled = enabled
	if map == null: return
	map.show_terrain_blend = enabled
	view.set_blend_enabled(enabled)
	top_view.queue_redraw()
	overview.queue_redraw()
	if split_view.enabled: split_view._refresh_panes()


# 高さモードの見本を選ぶと、同じ地図を真上から指定の配色で見られる。
# 固定したマスまたは種が変わった地図全体の見た目を更新する。
func refresh_tile_variants(rect := Rect2i()) -> void:
	if not map: return
	view.refresh_tile_variants(rect)
	overview.refresh_tile_variants(rect)
	revision += 1
	top_view.queue_redraw()
	if split_view.enabled: split_view._refresh_panes()


func set_height_display_mode(id: String) -> void:
	if mode != "height" or id not in ["gray", "bands", "shade", "slope", "terrain"]:
		return
	height_display_mode = id
	set_view_mode("top")
	top_view.queue_redraw()


# 上の帯と F2 に共通の切り替え操作。
func _toggle_view_mode() -> void:
	set_view_mode("top" if view_mode == "iso" else "iso")


func look_at_cell(p: Vector2) -> void:
	if split_view.enabled:
		split_view.look_at(p)
		return
	camera.position = to_screen(p.x, p.y, view.renderer.ground_at(p.x, p.y))


func look_at_rect(r: Rect2i) -> void:
	look_at_cell(Vector2(r.position) + Vector2(r.size) / 2.0)


func deploy_label(d: Dictionary) -> String:
	var t := ""
	match String(d["role"]):
		"attack":
			t = "攻め側・%s" % {"north": "北から", "east": "東から", "south": "南から", "west": "西から", "any": "どこからでも"}.get(d["dir"], d["dir"])
		"defend":
			t = "守り側"
		"arrive":
			t = "到着"
	if int(d["team"]) >= 0:
		t += "・%s" % ["青", "赤"][int(d["team"])]
	return t


# 配置区域の札。作者が名前を付けていなければ（空や attack・defend のままなら）役割だけを出す。
func deploy_caption(d: Dictionary) -> String:
	var title := String(d.get("name", "")).strip_edges()
	if title.is_empty() or title in ["attack", "defend", "arrive"]:
		return deploy_label(d)
	# 旧地図の「攻め側2」も、表示では実際の方角と連番を出す。
	var default_title := DeployTool.name_for(String(d["role"]), String(d["dir"]))
	if d["role"] == "attack" and DeployTool.has_default_title(title, "攻め側"):
		title = default_title + title.substr("攻め側".length())
	if DeployTool.has_default_title(title, default_title):
		return title if int(d["team"]) < 0 else "%s（%s）" % [title, ["青", "赤"][int(d["team"])]]
	return "%s（%s）" % [title, deploy_label(d)]


func screen_at_ground(p:Vector2) -> Vector2:
	if split_view.enabled:
		var pane=split_view.pane(split_view.active)
		return pane.global_position+pane.project_ground(p)
	return get_canvas_transform()*_g(p.x,p.y)

func _g(x: float, y: float) -> Vector2:
	if view_mode == "top": return Vector2(x,y)*TOP_CELL
	var cx := clampf(x, 0.0, map.width - 0.001)
	var cy := clampf(y, 0.0, map.height - 0.001)
	if (overview.visible or split_view.enabled) and overview.source == map:
		return to_screen(x, y, map.h_at(Vector2i(cx,cy)))
	return to_screen(x, y, view.renderer.ground_at(cx, cy))


# 地面に沿って四角を描く（辺をマスごとに区切って、斜面でも浮かないように）
func draw_ground_rect(node: Node2D, r: Rect2i, line: Color, fill: Color, surface=null) -> void:
	if not r.has_area(): return
	if surface==null:surface=self
	if surface==self and view_mode == "top":
		var screen := Rect2(Vector2(r.position)*TOP_CELL,Vector2(r.size)*TOP_CELL)
		if fill.a > 0: node.draw_rect(screen,fill)
		node.draw_rect(screen,line,false,1.5)
		return
	var pts := PackedVector2Array()
	var x0 := float(r.position.x)
	var y0 := float(r.position.y)
	var x1 := float(r.end.x)
	var y1 := float(r.end.y)
	for i in r.size.x + 1:
		pts.append(surface._g(x0 + i, y0))
	for i in range(1, r.size.y + 1):
		pts.append(surface._g(x1, y0 + i))
	for i in range(1, r.size.x + 1):
		pts.append(surface._g(x1 - i, y1))
	for i in range(1, r.size.y + 1):
		pts.append(surface._g(x0, y1 - i))
	if fill.a > 0.0 and pts.size() >= 3:
		if not Geometry2D.triangulate_polygon(pts).is_empty():
			node.draw_colored_polygon(pts,fill)
		else:
			var visible:=r.intersection(display._bounds(self) if surface==self else surface._area)
			for y in range(visible.position.y,visible.end.y):
				for x in range(visible.position.x,visible.end.x):
					var h:PackedFloat32Array=surface.corners(Vector2i(x,y))
					var tile:=PackedVector2Array([surface.to_screen(x,y,h[0]),surface.to_screen(x+1,y,h[1]),surface.to_screen(x+1,y+1,h[2]),surface.to_screen(x,y+1,h[3])])
					node.draw_primitive(tile,PackedColorArray([fill]),PackedVector2Array())
	pts.append(pts[0])
	node.draw_polyline(pts, line, 1.5)


func draw_ground_circle(node: Node2D, c: Vector2, rad: float, line: Color, fill: Color, surface = null) -> void:
	if surface == null: surface = self
	var pts := PackedVector2Array()
	for i in 40:
		var a := TAU * i / 40.0
		pts.append(surface._g(c.x + cos(a) * rad, c.y + sin(a) * rad))
	if fill.a > 0.0 and not Geometry2D.triangulate_polygon(pts).is_empty():
		node.draw_colored_polygon(pts, fill)
	pts.append(pts[0])
	node.draw_polyline(pts, line, 1.5)


func _label(node: Node2D, at: Vector2, text: String, col: Color) -> void:
	if view_mode == "top":
		# 実際のフォントと縁取りで測り、既に描いた名前に重なる場合だけ下へ移す。
		var text_size := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13)
		var bounds := Rect2(at - Vector2(0, _font.get_ascent(13)), text_size).grow(4)
		var original_y := bounds.position.y
		# 下端の順なら、移動先が一度通り過ぎた名前に重なることはない。
		for occupied in _top_label_bounds:
			if bounds.intersects(occupied):
				bounds.position.y = occupied.end.y + 1
		var index := _top_label_bounds.bsearch_custom(bounds, func(a: Rect2, b: Rect2) -> bool: return a.end.y < b.end.y)
		_top_label_bounds.insert(index, bounds)
		at.y += bounds.position.y - original_y
	node.draw_string_outline(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, 4, Color(0, 0, 0, 0.85))
	node.draw_string(_font, at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, col)


# 地点・区域・効果範囲・配置区域の印。今の道具のものは濃く、ほかは薄く描く
# 表示メニューで選んだ地形情報を印の下に描く。
func draw_overlays(node: Node2D) -> void:
	if not overview.visible:display.draw(self,node)


# 地点と区域を重ねる。
func draw_markers(node: Node2D) -> void:
	_top_label_bounds.clear()
	var t: String = tools[tool_i].title
	var k_area := 1.0 if t == "区域" else 0.45
	var k_zone := 1.0 if t == "効果範囲" else 0.45
	var k_dep := 1.0 if t == "配置区域" else 0.45
	var k_pt := 1.0 if t == "地点" else 0.6
	for n in map.areas:
		var r: Rect2i = map.areas[n]
		var col := Color(1.0, 0.85, 0.3)
		draw_ground_rect(node, r, Color(col, 0.9 * k_area), Color(col, 0.08 * k_area))
		_label(node, _g(r.position.x, r.position.y) + Vector2(4, 14), "区域：" + String(n), Color(col, k_area))
	for z in map.zones:
		var col: Color = view.effect_color(String(z["effect"]))
		var def = data["effects"].get(z["effect"], {})
		var en: String = String(def.get("name", z["effect"])) if typeof(def) == TYPE_DICTIONARY else String(z["effect"])
		if z["shape"] == "circle":
			var c: Vector2 = z["center"]
			draw_ground_circle(node, c, float(z["radius"]), Color(col, 0.95 * k_zone), Color(col, 0.18 * k_zone))
			_label(node, _g(c.x, c.y), "%s（%s）" % [z["name"], en], Color(col.lightened(0.4), k_zone))
		else:
			var r: Rect2i = z["rect"]
			draw_ground_rect(node, r, Color(col, 0.95 * k_zone), Color(col, 0.18 * k_zone))
			_label(node, _g(r.position.x, r.position.y) + Vector2(4, 14), "%s（%s）" % [z["name"], en], Color(col.lightened(0.4), k_zone))
	for d in map.deploy:
		var col := Color(0.8, 0.8, 0.85)
		if int(d["team"]) >= 0:
			col = TEAM_COLORS[int(d["team"])]
		elif d["role"] == "defend":
			col = Color(0.95, 0.6, 0.3)
		var r: Rect2i = d["rect"]
		draw_ground_rect(node, r, Color(col, 0.95 * k_dep), Color(col, 0.12 * k_dep))

	for n in map.points:
		var p: Vector2 = map.points[n]
		var foot := _g(p.x, p.y)
		var col := Color(1.0, 0.95, 0.5, k_pt)
		node.draw_line(foot, foot + Vector2(0, -22), Color(0.2, 0.15, 0.1, k_pt), 2.0)
		node.draw_colored_polygon(PackedVector2Array([foot + Vector2(0, -22), foot + Vector2(12, -18), foot + Vector2(0, -14)]), col)
		node.draw_circle(foot, 2.5, col)
		_label(node, foot + Vector2(6, -24), String(n), Color(1, 1, 1, k_pt))
	deploy_labels.draw(self, self, node)


# 地形表示と下書きを現在の内容に合わせる。
func flush() -> void:
	_flush()

var revision := 0
# 大きな筆は矩形のまま画像へ送る。詳しい斜面と物の絵は必要になった時に更新する。
func refresh_height_patch(rect: Rect2i, bytes: PackedByteArray, changed_count: int) -> void:
	revision += 1
	display.invalidate_height_rect(rect)
	precision.grid.invalidate(rect)
	if (overview.visible or split_view.enabled) and overview.source == map:
		overview.update_height_patch(rect,bytes,changed_count)
	else:
		overview.source = null
	if view_mode == "iso" and not split_view.enabled and not overview.visible:
		_queue_height_rect(rect)
	else:
		view.ambient_cells.invalidate(rect.grow(1))
		_deferred_height_rect = rect if not _deferred_height_rect.has_area() else rect.merge(_deferred_height_rect)
	_section.height_patch_changed(rect)

func _queue_height_rect(rect: Rect2i) -> void:
	# 大きな地図は画面の周りだけを保持しているので、矩形のまま更新できる。
	if view.has_method("terrain_rect_changed"):
		view.terrain_rect_changed(rect)
		return
	var cells: Array[Vector2i] = []
	for y in range(rect.position.y,rect.end.y):
		for x in range(rect.position.x,rect.end.x):
			cells.append(Vector2i(x,y))
	view.terrain_changed(cells)

func _flush() -> void:
	layer_stack.flush_cells(self)
	if _changed.is_empty():
		return
	var start_usec := Time.get_ticks_usec()
	revision += 1
	if _terrain_color_changed:
		var area := Rect2i(_changed[0],Vector2i.ONE)
		for cell in _changed: area = area.merge(Rect2i(cell,Vector2i.ONE))
		map.refresh_auto_objects(area)
	display.invalidate(_changed)
	if not precision.grid.chunks.is_empty():
		var dirty:=Rect2i(_changed[0],Vector2i.ONE)
		for c in _changed:dirty=dirty.merge(Rect2i(c,Vector2i.ONE))
		precision.grid.invalidate(dirty)
	if not view.batch_has_all_objects():
		view.rebuild_batch()   # 新しい高さ・向きの箱の物の絵を作る
	view.terrain_changed(_changed)
	if (overview.visible or split_view.enabled) and overview.source == map:
		overview.update_cells(_changed,_terrain_color_changed)
		overview.last_update_ms = (Time.get_ticks_usec() - start_usec) / 1000.0
	elif overview.source == map:
		overview.source = null
	_terrain_color_changed = false
	_changed = []


# 画面の点から視線に沿って手前からマスをたどる。高い崖の天面・正面もそのマスを選ぶ。
func ground_cell_at(point: Vector2) -> Vector2i:
	if split_view.enabled:
		var pane = split_view.pane(split_view.active)
		return pane.pick(get_canvas_transform() * point - pane.global_position)
	if view_mode == "top":
		var cell := Vector2i(to_map(point).floor())
		return cell if map.in_bounds(cell) else Vector2i(-1, -1)
	var rel: Vector2 = point - view.off
	var diff: float = rel.x / (tileset.tile_w * 0.5)
	var total: float = rel.y / (tileset.tile_h * 0.5)
	var floor_pos := Vector2(total + diff, total - diff) * 0.5
	var rise := float(view.step) / tileset.tile_h
	var start := maxf(0.0, maxf(-floor_pos.x, -floor_pos.y))
	var end := minf(255.0 * rise, minf(map.width - floor_pos.x, map.height - floor_pos.y))
	var first := floor_pos + Vector2.ONE * end
	var cell := Vector2i(ceili(first.x) - 1, ceili(first.y) - 1)
	while end >= start:
		var near := floor_pos + Vector2.ONE * end
		if not map.in_bounds(cell):
			break
		var back := maxf(start, maxf(cell.x - floor_pos.x, cell.y - floor_pos.y))
		var far := floor_pos + Vector2.ONE * back
		var heights := corners(cell)
		# 視線上ではマスの対角線を横切らないので、面と視線の高さの差は一次式。
		var a := near - Vector2(cell)
		var b := far - Vector2(cell)
		var grad: Vector2
		if a.x >= a.y:
			grad = Vector2(heights[1] - heights[0], heights[2] - heights[1])
		else:
			grad = Vector2(heights[2] - heights[3], heights[3] - heights[0])
		if end / rise <= heights[0] + grad.dot(a) + 0.0001 or back / rise <= heights[0] + grad.dot(b) + 0.0001:
			return cell
		if back <= start: break
		if cell.x - floor_pos.x >= back: cell.x -= 1
		if cell.y - floor_pos.y >= back: cell.y -= 1
		end = back
	return Vector2i(-1, -1)


# ---------- 毎フレーム ----------
# 遠景は斜め表示の一画面だけ。真上・二画面・素材作りの画面・地図を閉じた後は出さない。
func sync_backdrop() -> void:
	var shown := map != null and view_mode == "iso" and not split_view.enabled and not EditorModes.is_maker(mode)
	backdrop.sync(map, shown)


func _process(delta: float) -> void:
	sync_backdrop()
	if EditorModes.is_maker(mode): return
	precision.sync_document()
	tool_cursor.poll(self)
	if view!=null and is_instance_valid(view._grid_layer):view._grid_layer.modulate.a=0. if mode=="height" and view_mode=="iso" else 1.
	if map == null: return
	if paint_input.extra.active_id == "airbrush": paint_input.extra.advance(self,delta)
	if split_view.enabled:
		if overview.source != map: overview._build(self)
		view.hide()
		top_view.hide()
		overview.hide()
		# 真上と斜めは、一つの時刻を読んでから両方を描く。
		view.anim_time += delta
		split_view.sync()
	else:
		overview.sync(self)
	var detailed_iso := view_mode == "iso" and not split_view.enabled and not overview.visible
	if detailed_iso and _deferred_height_rect.has_area():
		_queue_height_rect(_deferred_height_rect)
		_deferred_height_rect = Rect2i()
	var pan := Vector2(float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W)))
	if mode not in ["height","terrain"] and not Input.is_key_pressed(KEY_CTRL):
		camera.position += pan * 700.0 * delta / camera.zoom.x
	var vs := get_viewport_rect().size / camera.zoom
	view.cull_rect = Rect2(camera.position - vs / 2 - Vector2(64, 64), vs + Vector2(128, 200))
	var over_ui := get_viewport().gui_get_hovered_control() != null
	var hover := Vector2i(-1, -1)
	if not over_ui and map != null and (not split_view.enabled or split_view.area(split_view.active).has_point(get_viewport().get_mouse_position())):
		hover = ground_cell_at(get_global_mouse_position())
	if not _captures_endpoint():
		_hover = hover
	if _painting and _hover.x >= 0 and not tools[tool_i].uses_shape():
		var iv: float = tools[tool_i].repeat_interval()
		_repeat_t += delta
		var moved := _hover != _last_brush_center or brush_diameter != _last_brush_diameter
		if moved or (iv > 0.0 and _repeat_t >= iv):
			_apply_tool(_repeat_t)
			_repeat_t = 0.0
	tools[tool_i].process(delta)
	if detailed_iso: view.advance(delta)
	if top_view.visible and not split_view.enabled:
		top_view.queue_redraw()
	minimap.position = Vector2(_map_space.get_global_rect().end.x - minimap.size.x - 12, _map_space.global_position.y + 8)
	_update_status()


func _update_status() -> void:
	var s := ""
	if _hover.x >= 0:
		var i := map.idx(_hover)
		var terrain_id: String = map.effective_terrain_at(_hover)
		var def: Dictionary = map.terrain_defs.get(terrain_id, {})
		s = "マス (%d, %d)　高さ %d　地形 %s　岸 %s" % [_hover.x, _hover.y, map.heights[i], String(def.get("name", terrain_id)),
			"段差を残す" if map.edge[i] == 1 else "なだらか"]
		if map.obj_add[i] > 0:
			s += "　歩ける面 %d（物の上）" % map.surface_at(i)
		var k := _object_at(_hover)
		if k >= 0:
			s += "　物 %s" % String(map.objects[k]["def"].get("name", map.objects[k]["id"]))
	else:
		s = "（地図の外）"
	if mode == "height" and map.in_bounds(_hover):
		var absolute: int = map.h_at(_hover)
		s = "高さ %+d〔%d〕　" % [absolute - _height_ui.sea_level(), absolute] + s
		if _height_ui.selected_id in paint_input.NATIVE_TOOLS:
			s += "　%d → %d" % [absolute,paint_input.stroke.preview(self,_hover)]
	if mode == "height" and paint_input.guide.x >= 0:
		s = "長さ %.1f マス、角度 %.0f°　" % [Vector2(paint_input.guide - paint_input.anchor).length(), paint_input.angle] + s
	if Time.get_ticks_msec() < _notice_until:
		s = _notice + "　｜　" + s
		_status.tooltip_text = _notice
	else:
		_status.tooltip_text = ""
	if _height_ui.surface_preview.active(self):
		_height_ui.surface_preview.refresh(self)
		s += "　｜　崖の面 %d か所" % _height_ui.surface_preview.count
	# 前の上の帯の右にあった地図の大きさは、どのモードでも下の帯に出す（#755、作者の決定）。
	s += "　｜　地図 %d×%d マス" % [map.width, map.height]
	s += "　｜　描き直し %.1f ms" % view.patch_ms
	var ts: String = tools[tool_i].status_text()
	if ts != "":
		s = ts + "　｜　" + s
	if selection_tool().pasting:
		_status.text = s + "\n[左クリック] 貼り付け　[R] 右回転　[H/V] 左右・上下反転　[ホイール] 高さ±1　[Shift+ホイール] 高さ±6　[Esc] やめる"
		return
	if not _ruler.result.is_empty():
		_status.text = _ruler.result.text + "\n[左ボタン／Uを離す] ものさしを閉じる"
		return
	if mode in ["height","terrain"] and _height_ui.selected_id in ["pick", "ruler"]:
		var pick_hint := "地図をクリックして地形を拾う" if mode=="terrain" else "地図をクリックして高さを採る"
		_status.text = s + "\n" + (pick_hint if _height_ui.selected_id == "pick" else "地図を左ドラッグして距離と段差を測る")
		return
	if mode == "height" and _height_ui.selected_id in paint_input.EXTRA_TOOLS:
		var hints := {"airbrush":"[左長押し] 少しずつ吹く","fill":"[クリック] 塗りつぶす","gradient":"[左ドラッグ] 下見　[離す] 確定","blur":"[左ドラッグ] ぼかす　[Ctrl＋左ドラッグ] シャープ"}
		_status.text = s + "\n" + hints[_height_ui.selected_id]
		return
	if mode == "height" and _height_ui.selected_id in paint_input.NATIVE_TOOLS:
		_status.text = s + "\n[左ドラッグ] 描く　[Shift] 直線　[Ctrl+Shift] 15度刻み　[Ctrl+クリック] 高さを採る"
		return
	if mode in ["height","terrain"] and _height_ui.gimp_selection_active:
		_status.text = s + "\n" + selection_ui.hint(self)
		return
	if _height_ui.is_preview():
		_status.text = s + "\n" + str(_height_ui.Catalog.NAMES[_height_ui.selected_id])
		return
	var navigation := "[中ドラッグ/WASD] 動かす　[ホイール] 拡大"
	if mode in ["height","terrain"]: navigation = "[矢印/Space+ドラッグ] 動かす　[Ctrl+ホイール] 拡大縮小"
	_status.text = s + "\n" + tools[tool_i].hint + "　" + navigation + "　[ / ] ブラシ　Ctrl+Z 元に戻す　Ctrl+Y やり直し　Ctrl+S 保存"


# 計測中だけ両端・距離・高低差・最大段差・登れるかを返す。
func measurement() -> Dictionary:
	return _ruler.result.duplicate()


# 地図を切り替えたときや別の窓へ移ったときも、キー解放を取り逃がさない。
func _clear_ruler() -> void:
	_ruler_held = false
	_ruler.result.clear()


# 窓の外で U を離した場合に次の編集を計測扱いしない。
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		split_view.clear_pointer()
		if mode == "object" and tool_i == _tool_numbers.get("tool_object",-1):
			tools[tool_i].object_selection.drag_surface_end()
		if _selection_capture:
			_selection_capture = false
			selection_ui.reset(self)
		_clear_ruler()
		if mode in ["height","terrain"] and paint_input != null:
			paint_input.space = false
			paint_input.finish(self)


# ---------- 入力 ----------
# ドラッグ中に地図の外へ出たら、その方角の端までを選択する。
func _selection_drag_cell(position_on_screen: Vector2) -> Vector2i:
	if split_view.enabled:
		var pane=split_view.pane(split_view.active)
		var local:Vector2=position_on_screen-pane.global_position
		var hit:Vector2i=pane.pick(local)
		if map.in_bounds(hit):return hit
		return Vector2i(pane.ground_plane(local).floor()).clamp(Vector2i.ZERO,Vector2i(map.width-1,map.height-1))
	var point := get_canvas_transform().affine_inverse() * position_on_screen
	var cell := ground_cell_at(point)
	if map.in_bounds(cell): return cell
	return Vector2i(to_map(point).floor()).clamp(Vector2i.ZERO, Vector2i(map.width - 1, map.height - 1))


# 地形の四角選択だけが余白からドラッグできる。貼付・移動には実在するマスが必要。
func _terrain_rectangle() -> bool:
	if mode != "terrain" or tools[tool_i] != selection_tool(): return false
	var tool = selection_tool()
	return tool.terrain_choice == 0 and not tool.pasting and not tool.moving


# 欄の上でボタンを離してもドラッグの記録を閉じる。
# 道具ボタンにフォーカスが残っていても、地図を矢印で動かせる。
func _pan_arrow(event: InputEventKey, dedicated: bool) -> bool:
	if map == null or not event.pressed or event.meta_pressed: return false
	if event.ctrl_pressed != dedicated or event.alt_pressed != dedicated: return false
	var direction := preload("height_commands.gd").direction_for_key(event.keycode)
	if direction == Vector2.ZERO: return false
	var focus := get_viewport().gui_get_focus_owner()
	if focus is LineEdit or focus is TextEdit: return false
	if not dedicated:
		if focus != null and (not focus is Button or focus is OptionButton): return false
		if mode in ["height","terrain"] and (_height_ui.selected_id == "move" or transform_tools.active): return false
		if _painting or paint_input.drawing or _section.is_dragging(): return false
	preload("height_commands.gd").pan(self, direction, event.shift_pressed)
	get_viewport().set_input_as_handled()
	return true


func _input(event: InputEvent) -> void:
	# 下見中は地図で測点を選べる。親窓のほかの道具は確定・取消まで休止する。
	var form = path_tool.profile_window
	if is_instance_valid(form) and form.active and form.visible:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			var pos: Vector2 = event.position
			if split_view.enabled:
				var kind := split_view.kind_at(pos)
				if not kind.is_empty():
					var pane := split_view.pane(kind)
					path_tool.pick_profile_station(pane.get_global_transform_with_canvas().affine_inverse() * pos, pane)
			elif _map_space.get_global_rect().has_point(pos) and not (minimap.is_visible_in_tree() and minimap.get_global_rect().has_point(pos)):
				path_tool.pick_profile_station(get_canvas_transform().affine_inverse() * pos)
		elif event is InputEventKey and event.pressed and not event.echo and not (event.ctrl_pressed or event.meta_pressed or event.shift_pressed or event.alt_pressed):
			if event.keycode in [KEY_ENTER, KEY_KP_ENTER]: form.finish(true)
			elif event.keycode == KEY_ESCAPE: form.finish(false)
		get_viewport().set_input_as_handled()
		return
	if EditorModes.is_maker(mode): return
	if event is InputEventKey and _pan_arrow(event, true): return
	var split_drag := split_view.enabled and event is InputEventMouse and split_view.constrain_drag(event)
	if precision.input(event):get_viewport().set_input_as_handled();return
	tool_cursor.event(self,event)
	if guides.ed!=null and guides.input(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouse and mode in ["height","terrain"] and guides.ed!=null and guides.needs_snap(event.shift_pressed) and not precision.bypass and not event.ctrl_pressed:
		event.position=guides.snap(event.position)
	# 始めた画面の投影を保ち、窓の外から戻った場合も最後の入力位置を終点に使う。
	if _captures_endpoint():
		if event is InputEventMouseMotion:
			_hover = _selection_drag_cell(event.position)
			if mode == "region": _apply_tool()
			if _click_pos.distance_to(event.position) >= 3: _click_before.clear()
			get_viewport().set_input_as_handled()
			return
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_hover = _selection_drag_cell(event.position)
			if mode == "region": _apply_tool()
			_end_stroke()
			get_viewport().set_input_as_handled()
			return
	if _painting and _terrain_rectangle() and selection_tool().dragging and event is InputEventMouse:
		if event is InputEventMouseMotion or (event.button_index == MOUSE_BUTTON_LEFT and not event.pressed):
			var hit := ground_cell_at(get_canvas_transform().affine_inverse() * event.position)
			selection_tool().drag_to(preload("selection_projection.gd").cell_at(self,event.position,hit))
			if event is InputEventMouseButton: _end_stroke()
			get_viewport().set_input_as_handled()
			return
	if _height_ui.panels.consume_input(event):
		get_viewport().set_input_as_handled()
		return
	if split_view.enabled and event is InputEventMouse and not split_drag:
		split_view.begin_pointer(event)
	if mode == "object" and tool_i == _tool_numbers.get("tool_object",-1) and tools[tool_i].selection_pointer(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.pressed and event.double_click and event.button_index==MOUSE_BUTTON_RIGHT and _section.is_visible_in_tree() and _map_space.get_global_rect().has_point(event.position):
		var target:=ground_cell_at(get_canvas_transform().affine_inverse()*event.position)
		if map.in_bounds(target):
			_section.move_through(target)
			get_viewport().set_input_as_handled()
			return
	if (selection_extras.before!=null or selection_extras.held>=0) and event is InputEventMouse and selection_extras.pointer(event):
		get_viewport().set_input_as_handled()
		return
	if more_paint.dragging and event is InputEventMouse and more_paint.pointer(self,event):
		get_viewport().set_input_as_handled()
		return
	if path_tool.drag!="" and event is InputEventMouse and path_tool.pointer(event):
		get_viewport().set_input_as_handled()
		return
	if edge_slope.dragging and event is InputEventMouse and edge_slope.pointer(self,event):
		get_viewport().set_input_as_handled()
		return
	if footprint.painting and event is InputEventMouse and footprint.pointer(self,event):
		get_viewport().set_input_as_handled()
		return
	if transform_tools.dragging and event is InputEventMouse and transform_tools.on_canvas(self,event):
		get_viewport().set_input_as_handled()
		return
	if layer_ops.dragging and event is InputEventMouse:
		if layer_ops.pointer(self,event,_selection_drag_cell(event.position)):
			get_viewport().set_input_as_handled()
			return
	if map == null: return
	if mode in ["height","terrain"]:
		if _selection_capture and event is InputEventMouseMotion:
			var cell := ground_cell_at(get_canvas_transform().affine_inverse() * event.position)
			if selection_ui.motion(self, event, cell):
				get_viewport().set_input_as_handled()
				return
		if _selection_capture and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			_selection_capture = false
			var cell := ground_cell_at(get_canvas_transform().affine_inverse() * event.position)
			if selection_ui.button(self, event, cell):
				paint_input.finish(self)
				get_viewport().set_input_as_handled()
				return
		if event is InputEventKey:
			var owner := get_viewport().gui_get_focus_owner()
			if not (owner is LineEdit or owner is TextEdit) and paint_input.modifier(self, event):
				get_viewport().set_input_as_handled()
				return
			if _selection_capture and event.keycode in [KEY_SHIFT, KEY_CTRL]:
				selection_ui.key(self, event)
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
			var was_drawing := paint_input.drawing or paint_input.panning
			paint_input.finish(self)
			if was_drawing:
				get_viewport().set_input_as_handled()
				return
	# 地図を離れて操作欄に移った後の解放でも線は消す。
	if _ruler_held and event is InputEventKey and event.keycode == KEY_U and not event.pressed:
		_clear_ruler()
		get_viewport().set_input_as_handled()
		return
	if not _ruler.result.is_empty() and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_ruler.result.clear()
		get_viewport().set_input_as_handled()
		return
	# 単クリックは通常どおりすぐ反映し、次の押下がダブルクリックだった場合だけ一打目を取り消す。
	if not _click_before.is_empty():
		if event is InputEventMouseMotion and (_painting or paint_input.drawing) and _click_pos.distance_to(event.position) >= 3:
			_click_before.clear()
		elif (event is InputEventMouseButton or event is InputEventKey) and event.pressed:
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.double_click and not event.alt_pressed and not _ruler_held and get_viewport().gui_get_hovered_control() == null:
				_revert_map_click()
			_click_before.clear()
	if event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed and event.alt_pressed and event.keycode==KEY_O:
		preload("image_layer_dialog.gd").choose(self,mode=="terrain")
		get_viewport().set_input_as_handled()
		return
	if mode in ["height", "terrain"] and event is InputEventKey and event.pressed and event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
		if _height_ui.selected_id == "scissors":
			selection_extras.commit_scissors()
			get_viewport().set_input_as_handled()
			return
		if mode == "height" and not selection_extras.floating.is_empty():
			selection_extras.floating.name="選択範囲"
			selection_extras.floating={}
			layer_stack.changed.emit()
			get_viewport().set_input_as_handled()
			return
	if mode in ["height","terrain"] and event is InputEventKey and _height_ui.selected_id in path_tool.TOOL_IDS and path_tool.pointer(event):
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and _pan_arrow(event, false): return
	if _tab_shortcut(event):
		return
	# Tab は操作欄内のフォーカス移動に先立って左右の列を切り替える。
	if mode in ["height", "terrain"] and event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_TAB and not event.ctrl_pressed and not event.alt_pressed and not event.shift_pressed and not event.meta_pressed:
		var focus := get_viewport().gui_get_focus_owner()
		if not (focus is LineEdit or focus is TextEdit):
			height_command("panels")
			get_viewport().set_input_as_handled()
			return
	# 操作欄の上で離した場合も端をつかんだままにしない。
	if _section != null and _section.is_moving_endpoint() and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_section.finish_drag()
		get_viewport().set_input_as_handled()
		return
	if _panning and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_MIDDLE and not event.pressed:
		_panning = false
	if _painting and event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and not event.pressed:
		_hover = ground_cell_at(get_canvas_transform().affine_inverse()*event.position) if get_viewport().gui_get_hovered_control()==null else Vector2i(-1,-1)
		_end_stroke()

# 欄やタブにキーボードの操作先がある場合も、前後の地図に移れるようにする。
func _tab_shortcut(event: InputEvent) -> bool:
	if event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed and event.keycode == KEY_TAB and not docs.is_empty():
		switch_tab(posmod(doc_i + (-1 if event.shift_pressed else 1), docs.size()))
		get_viewport().set_input_as_handled()
		return true
	return false


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouse and mode in ["height","terrain"] and guides.ed!=null and guides.needs_snap(event.shift_pressed): event.position=guides.snap(event.position)
	if map == null:
		if event is InputEventKey and event.pressed and not event.echo and event.ctrl_pressed and not (event.alt_pressed or event.shift_pressed or event.meta_pressed):
			match event.keycode:
				KEY_N: _ask_new()
				KEY_O: _ask_open()
				_: return
			get_viewport().set_input_as_handled()
		return
	if _tab_shortcut(event):
		return
	if EditorModes.is_maker(mode):
		if event is InputEventKey and event.pressed and not event.echo:
			var owner := get_viewport().gui_get_focus_owner()
			if event.ctrl_pressed and event.keycode == KEY_S:
				if mode == "object_maker": object_maker.save_current()
				elif mode == "motion_maker": motion_maker.save_current()
				else: terrain_maker.save_current()
				get_viewport().set_input_as_handled()
			elif mode in ["motion_maker", "object_maker"] and event.ctrl_pressed and not (owner is LineEdit or owner is TextEdit):
				if event.keycode in [KEY_Z, KEY_Y]:
					var target = motion_maker if mode == "motion_maker" else object_maker
					if event.keycode == KEY_Y or event.shift_pressed: target.redo()
					else: target.undo()
					get_viewport().set_input_as_handled()
			elif not (owner is LineEdit or owner is TextEdit or event.ctrl_pressed or event.alt_pressed or event.meta_pressed):
				for definition in EditorModes.MODES:
					if event.keycode == definition.key:
						set_mode(definition.id)
						get_viewport().set_input_as_handled()
						break
		return
	if paint_input.drawing and event is InputEventKey: return
	if mode == "assets" and event is InputEventKey and event.pressed and event.ctrl_pressed and event.keycode in [KEY_Z, KEY_Y]:
		var owner := get_viewport().gui_get_focus_owner()
		if not (owner is LineEdit or owner is TextEdit or event.alt_pressed or event.meta_pressed):
			tools[tool_i].undo_settings(event.keycode == KEY_Y or event.shift_pressed)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and event.echo and event.ctrl_pressed and not event.alt_pressed and not event.meta_pressed and event.keycode in [KEY_Y,KEY_Z]:
		var owner:=get_viewport().gui_get_focus_owner()
		if owner is LineEdit or owner is TextEdit or _painting or _section.is_dragging():return
		if event.keycode==KEY_Y or event.shift_pressed:redo()
		else:undo()
		get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo:
		var k := event as InputEventKey
		var focus := get_viewport().gui_get_focus_owner()
		if focus is LineEdit or focus is TextEdit:
			return
		if mode in ["height","terrain"] and transform_tools.active and transform_tools.on_canvas(self,k):
			get_viewport().set_input_as_handled()
			return
		if mode=="height" and k.ctrl_pressed and not k.alt_pressed and k.keycode==KEY_F and not last_height_filter.is_empty():
			if last_height_filter.name=="ノイズで描く": preload("height_noise.gd").show_noise(self,last_height_filter.options,not k.shift_pressed)
			elif last_height_filter.name in preload("terrain_filters.gd").NAMES: preload("terrain_filters.gd").show_filter(self,last_height_filter.name,last_height_filter.options,not k.shift_pressed)
			else: preload("height_adjust.gd").open(self,last_height_filter.name,last_height_filter.options,not k.shift_pressed)
			get_viewport().set_input_as_handled()
			return
		if not _section.is_dragging() and layer_ops.key(self,k):
			get_viewport().set_input_as_handled()
			return
		if k.keycode == KEY_F4 and not (k.shift_pressed or k.ctrl_pressed or k.alt_pressed or k.meta_pressed) and mode == "terrain" and _height_ui.is_surface_tool():
			_height_ui.cycle_target()
			get_viewport().set_input_as_handled()
			return
		if k.keycode == KEY_F2 and k.shift_pressed and not (k.ctrl_pressed or k.alt_pressed or k.meta_pressed):
			split_view.toggle()
			get_viewport().set_input_as_handled()
			return
		if mode in ["height", "terrain"] and not selection_tool().pasting and selection_ui.key(self, k):
			get_viewport().set_input_as_handled()
			return
		if mode in ["height", "terrain"] and selection_tool().pasting and not k.ctrl_pressed and not k.alt_pressed and k.keycode in [KEY_R, KEY_H, KEY_F, KEY_V, KEY_ESCAPE]:
			selection_tool().handle_clip_key(k)
			get_viewport().set_input_as_handled()
			return
		if mode in ["height", "terrain"] and not _painting and not _section.is_dragging() and preload("height_commands.gd").shortcut(self, k):
			get_viewport().set_input_as_handled()
			return
		if _pick_symmetry_center and k.keycode == KEY_ESCAPE:
			_pick_symmetry_center = false
			get_viewport().set_input_as_handled()
			return
		if k.keycode == KEY_U and not k.ctrl_pressed and not k.alt_pressed and not k.meta_pressed and not _painting and not _section.is_dragging():
			_ruler_held = true
			get_viewport().set_input_as_handled()
			return
		if not _painting and _section.handle_section_key(k, _hover):
			get_viewport().set_input_as_handled()
			return
		# 断面の一筆を記録中は、地図の道具が別の編集を始めるキーを受け取らない。
		if mode == "object" and not _painting and tools[tool_i].has_method("selection_key") and tools[tool_i].selection_key(k):
			get_viewport().set_input_as_handled()
			return
		if not _section.is_dragging() and selection_tool().handle_clip_key(k):
			return
		if not _height_ui.is_preview() and not _section.is_dragging() and tools[tool_i].handle_key(k):
			return
		if _painting:
			return
		if k.ctrl_pressed:
			match k.keycode:
				KEY_Z:
					if k.shift_pressed:
						redo()
					else:
						undo()
				KEY_Y: redo()
				KEY_S:
					if k.shift_pressed: _ask_save_as()
					else: _save_current()
				KEY_E: _export_current(k.shift_pressed)
				KEY_O: _ask_open()
				KEY_N: _ask_new()
			return
		for definition in EditorModes.MODES:
			if k.keycode == definition.key and not k.alt_pressed and not k.meta_pressed:
				set_mode(definition.id)
				return
		match k.keycode:
			KEY_BRACKETLEFT: change_brush_size(-1)
			KEY_BRACKETRIGHT: change_brush_size(1)
			KEY_F1: _help()
			KEY_F2: _toggle_view_mode()
			KEY_G: view.set_grid(not view.show_grid)
			KEY_SPACE:
				if tools[tool_i].has_method("toggle_play"):
					tools[tool_i].toggle_play()
			KEY_Q:
				if "dir" in tools[tool_i]:
					tools[tool_i].dir = (int(tools[tool_i].dir) + 1) % 4
					_select_tool(tool_i)
			_:
				for i in tools.size():
					if tools[i].key == k.keycode:
						_select_tool(i)
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if _bottom_dock.is_visible_in_tree() and _bottom_dock.get_global_rect().has_point(mb.position):
			return
		var selection = selection_tool()
		if mode in ["height","terrain"] and _ruler_held and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not selection.pasting:
			var ruler_cell := ground_cell_at(get_canvas_transform().affine_inverse() * mb.position)
			if map.in_bounds(ruler_cell): _ruler.measure(map, ruler_cell, ruler_cell, data.rules.max_step)
			get_viewport().set_input_as_handled()
			return
		if mode in ["height","terrain"] and not selection.pasting and not _pick_symmetry_center and not _section._picking:
			var cell := ground_cell_at(get_canvas_transform().affine_inverse() * mb.position)
			if not paint_input.space and selection_extras.pointer(mb):
				get_viewport().set_input_as_handled()
				return
			if mode == "height" and not paint_input.space and _height_ui.selected_id in more_paint.IDS and more_paint.pointer(self,mb):
				get_viewport().set_input_as_handled()
				return
			if not paint_input.space and _height_ui.selected_id in path_tool.TOOL_IDS and path_tool.pointer(mb):
				get_viewport().set_input_as_handled()
				return
			if not paint_input.space and _height_ui.selected_id == "edge_slope" and edge_slope.pointer(self,mb):
				get_viewport().set_input_as_handled()
				return
			if not paint_input.space and _height_ui.selected_id == "footprint" and footprint.pointer(self,mb):
				get_viewport().set_input_as_handled()
				return
			if not paint_input.space and transform_tools.on_canvas(self,mb):
				get_viewport().set_input_as_handled()
				return
			if not paint_input.space and selection_ui.button(self, mb, cell):
				_selection_capture = mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT
				get_viewport().set_input_as_handled()
				return
			if mode == "height" and _height_ui.selected_id in paint_input.NATIVE_TOOLS and _section.is_visible_in_tree() and map.in_bounds(cell) and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT and not (mb.alt_pressed or mb.shift_pressed or mb.ctrl_pressed or paint_input.space):
				if mb.double_click:
					_section.center_on_map_cell(cell)
					get_viewport().set_input_as_handled()
					return
				if _section.begin_endpoint_drag(mb.position):
					get_viewport().set_input_as_handled()
					return
				_remember_click(mb.position)
			if _height_ui.selected_id == "move" and map.in_bounds(cell) and layer_ops.pointer(self,mb,cell):
				get_viewport().set_input_as_handled()
				return
			if mode == "terrain" and paint_input.space and mb.button_index == MOUSE_BUTTON_LEFT:
				paint_input.panning = mb.pressed
				get_viewport().set_input_as_handled()
				return
			if mode == "height" and paint_input.press(self, mb, cell):
				get_viewport().set_input_as_handled()
				return
		if mode in ["height","terrain"] and _height_ui.selected_id == "zoom" and mb.button_index == MOUSE_BUTTON_LEFT and not selection.pasting:
			if mb.pressed: height_command("zoom_out" if mb.ctrl_pressed else "zoom_in")
			get_viewport().set_input_as_handled()
			return
		if mode in ["height","terrain"] and _height_ui.selected_id in ["pick", "ruler"] and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT] and not selection.pasting and not _pick_symmetry_center:
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				_hover = ground_cell_at(get_canvas_transform().affine_inverse() * mb.position)
				if map.in_bounds(_hover):
					if _height_ui.selected_id == "pick":
						if mode == "terrain": tools[_tool_numbers.tool_terrain].pick(_hover)
						else: tools[_tool_numbers.tool_height].sample_cell(_hover)
						_height_ui.select_tool("pick")
					else:
						_ruler.measure(map, _hover, _hover, data.rules.max_step)
			get_viewport().set_input_as_handled()
			return
		if mode in ["height","terrain"] and _height_ui.gimp_selection_active and not selection.pasting and mb.button_index == MOUSE_BUTTON_RIGHT:
			get_viewport().set_input_as_handled()
			return
		if not selection.pasting and not _pick_symmetry_center and _height_ui.is_preview() and mb.button_index in [MOUSE_BUTTON_LEFT, MOUSE_BUTTON_RIGHT]:
			if mode == "height" and mb.pressed: _height_ui._unavailable(_height_ui.Catalog.NAMES[_height_ui.selected_id])
			get_viewport().set_input_as_handled()
			return
		if selection.pasting and mb.pressed:
			if mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
				var direction := 1 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else -1
				selection.set_offset(selection.offset + direction * (6 if mb.shift_pressed else 1))
				return
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				selection.set_pasting(false)
				return
		if mode in ["height","terrain"] and preload("height_commands.gd").wheel(self, mb):
			get_viewport().set_input_as_handled()
			return
		match mb.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					step_zoom(true)
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					step_zoom(false)
			MOUSE_BUTTON_MIDDLE:
				_panning = mb.pressed
			MOUSE_BUTTON_LEFT:
				if mb.pressed and not _panning:
					_hover = ground_cell_at(get_canvas_transform().affine_inverse() * mb.position)
					if _pick_symmetry_center and not mb.alt_pressed and not _ruler_held:
						if map.in_bounds(_hover):
							symmetry_center = Vector2(_hover)
							_pick_symmetry_center = false
						get_viewport().set_input_as_handled()
						return
					if mb.ctrl_pressed and mode == "terrain" and tool_i == _tool_numbers.tool_terrain and not selection.pasting:
						if map.in_bounds(_hover): tools[tool_i].sample_terrain(_hover)
						get_viewport().set_input_as_handled()
						return
					if mb.alt_pressed or _ruler_held:
						if map.in_bounds(_hover):
							if mb.alt_pressed: tools[tool_i].sample_cell(_hover)
							else: _ruler.measure(map, _hover, _hover, data.rules.max_step)
						get_viewport().set_input_as_handled()
						return
					if not selection.pasting and _section.is_visible_in_tree() and get_viewport().gui_get_hovered_control() == null and not _section._picking:
						if mb.double_click and map.in_bounds(_hover):
							_section.center_on_map_cell(_hover)
						elif _section.begin_endpoint_drag(mb.position):
							pass
						elif map.in_bounds(_hover):
							_remember_click(mb.position)
							_begin_stroke()
						get_viewport().set_input_as_handled()
						return
					if _terrain_rectangle() and _map_space.get_global_rect().has_point(mb.position):
						_hover = preload("selection_projection.gd").cell_at(self,mb.position,_hover)
						_begin_stroke()
					elif map.in_bounds(_hover): _begin_stroke()
				elif not mb.pressed and _painting:
					_end_stroke()
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_hover = ground_cell_at(get_canvas_transform().affine_inverse() * mb.position)
					if mode == "terrain" and map.in_bounds(_hover) and preload("tile_pin_menu.gd").open(self,_hover):
						get_viewport().set_input_as_handled()
						return
					if _hover.x >= 0: tools[tool_i].pick(_hover)
	elif event is InputEventMouseMotion:
		if mode in ["height","terrain"] and _height_ui.gimp_selection_active and not _selection_capture and not paint_input.panning and not selection_tool().pasting:
			var cell := ground_cell_at(get_canvas_transform().affine_inverse() * event.position)
			if selection_ui.motion(self, event, cell):
				get_viewport().set_input_as_handled()
				return
		if (mode == "height" or (mode == "terrain" and paint_input.panning)) and paint_input.motion(self, event):
			get_viewport().set_input_as_handled()
			return
		if not _ruler.result.is_empty():
			var c := ground_cell_at(get_canvas_transform().affine_inverse() * event.position)
			if c != _ruler.result.end and map.in_bounds(c):
				_ruler.measure(map, _ruler.result.start, c, data.rules.max_step)
			get_viewport().set_input_as_handled()
			return
		if _section.is_moving_endpoint() and get_viewport().gui_get_hovered_control() == null:
			_section.move_endpoint(ground_cell_at(get_canvas_transform().affine_inverse() * event.position))
			get_viewport().set_input_as_handled()
		elif _panning:
			camera.position -= (event as InputEventMouseMotion).relative / camera.zoom.x


# 高度0の外周と、各マスの実際の位置・高さを包む。台座の飾りは含めない。
func _projected_map_bounds() -> Rect2:
	var bounds := Rect2(to_screen(0,0,0),Vector2.ZERO)
	for x in [0,map.width]:
		for y in [0,map.height]:
			bounds = bounds.expand(to_screen(x,y,0))
	if view_mode == "top": return bounds
	# 高さで変わるのは画面の上端だけ。手前に進んで最高高度255でも
	# 既に見つけた上端に届かなくなれば、残りのマスを調べる必要はない。
	var origin_y: float = view.off.y
	var half_tile_y: float = tileset.tile_h * 0.5
	var top := bounds.position.y
	for y in map.height:
		if origin_y + y * half_tile_y - 255.0 * view.step >= top: break
		for x in map.width:
			var ground_y := origin_y + (x + y) * half_tile_y
			if ground_y - 255.0 * view.step >= top: break
			var h: int = map.heights[y * map.width + x]
			top = minf(top, ground_y - h * view.step)
	return bounds.expand(Vector2(bounds.position.x, top))


# 左右の道具と下の断面を除いた区画に、ちょうど地図が収まる倍率。
func _scale_to_canvas() -> float:
	if _map_space == null or not _map_space.get_rect().has_area(): return camera.zoom.x
	var bounds := _projected_map_bounds()
	var canvas: Vector2 = split_view.area(split_view.active).size if split_view.enabled else _map_space.size
	return minf(canvas.x / bounds.size.x, canvas.y / bounds.size.y)


func fit_zoom() -> float:
	return minf(float(ZOOMS.back()), _scale_to_canvas())


# 地図がごく小さい時も、拡大の上限だけは従来のままにする。
func minimum_zoom() -> float:
	return minf(float(ZOOMS.back()), _scale_to_canvas() * 0.5)


# 倍率そのものを保存し、旧来の整数倍率の番号も互換用に合わせる。
func set_zoom_scale(requested: float) -> void:
	var minimum := minimum_zoom()
	var scale_value := clampf(requested,minimum,float(ZOOMS.back()))
	zoom_alignment = "minimum" if scale_value <= minimum else ""
	camera.zoom = Vector2.ONE * scale_value
	zoom_i = 0
	for i in ZOOMS.size():
		if ZOOMS[i] <= scale_value: zoom_i = i
	if zoom_alignment == "minimum": _center_map()
	camera.force_update_scroll()


# 等倍未満の段階は半分ずつ追加し、最後の段階だけ地図固有の下限にそろえる。
func step_zoom(expand: bool) -> void:
	var lower := minimum_zoom()
	var levels: Array[float] = [lower]
	var small := 0.5
	while small > lower:
		levels.append(small)
		small *= 0.5
	levels.sort()
	for level: int in ZOOMS:
		if level > lower: levels.append(float(level))
	var current := camera.zoom.x
	if not expand: levels.reverse()
	for level in levels:
		if is_equal_approx(level,current): continue
		if (expand and level > current) or (not expand and level < current):
			set_zoom_scale(level)
			return
	if not expand: set_zoom_scale(lower)


# 画面の中央と編集区画の中央がずれる分を、世界のカメラ位置に戻す。
func _center_map() -> void:
	var area: Rect2 = split_view.area(split_view.active) if split_view.enabled else _map_space.get_global_rect()
	var shift := get_viewport_rect().get_center() - area.get_center()
	camera.position = _projected_map_bounds().get_center() + shift / camera.zoom
	camera.force_update_scroll()


# 全体合わせでは倍率も変え、中央に戻すだけの操作では倍率を保つ。
func frame_map(fit: bool) -> void:
	if fit:
		set_zoom_scale(fit_zoom())
		zoom_alignment = "fit"
	_center_map()


# タブ・視点・地図寸法や実際の描画区画が変わった時の下限を適用する。
func _refresh_zoom_limits() -> void:
	if map == null or _map_space == null or not _map_space.get_rect().has_area(): return
	if zoom_alignment == "fit": frame_map(true)
	elif zoom_alignment == "minimum" or camera.zoom.x < minimum_zoom():
		set_zoom_scale(minimum_zoom())


# 旧来の整数の段階を指定する呼び出しも同じ下限を使う。
func _apply_zoom() -> void:
	set_zoom_scale(float(ZOOMS[zoom_i]))


# 地図を開く前は現在値を保ち、地図を開いたら長い方の辺を上限にする。
func brush_limit() -> int:
	return maxi(map.width, map.height) if map != null else maxi(1, brush_diameter)


# 従来の半径を受け取る道具と試験に、同じ筆先を保つ。
func _set_brush(radius: int) -> void:
	set_brush_diameter(radius * 2 + 1)


# 大きい筆先ほど一回のキーで大きく動かす。
func change_brush_size(direction: int) -> void:
	var step := maxi(1, roundi(brush_diameter * 0.1))
	set_brush_diameter(brush_diameter + direction * step)


# 帯・数値入力・高さ道具のサイズを同じ直径にそろえる。
func set_brush_diameter(value: int) -> void:
	var limit := brush_limit()
	brush_diameter = clampi(value, 1, limit)
	_height_ui.sync_brush_size(brush_diameter)
	if _brush_number != null:
		_brush_slider.max_value = (limit - 1) * 0.5
		_brush_slider.set_value_no_signal((brush_diameter - 1) * 0.5)
		_brush_number.max_value = limit
		_brush_number.set_value_no_signal(brush_diameter)


# モードの道具を仕様の順に並べ、前回使った道具を復元する。
var _document_tools := {}

func set_mode(id: String, requested_tool := -1) -> void:
	if _empty_workspace != null and _empty_workspace.visible: return
	if mode in ["height","terrain","object"]: _document_tools[mode] = _height_ui.selected_id
	if mode in ["height","terrain"] and id != mode:
		if _painting: _end_stroke()
		transform_tools.cancel(self)
		_selection_capture = false
		selection_ui.reset(self)
		paint_input.reset(self)
	var index := EditorModes.index_of(id)
	if index < 0:
		return
	var definition: Dictionary = EditorModes.MODES[index]
	mode = id
	_top_bar.get_parent().visible = (not EditorModes.is_maker(mode)
		and mode not in ["height", "terrain", "object"] + _height_ui.MAP_MENU_MODES)
	_map_tabs.visible = mode != "motion_maker"
	_status.get_parent().visible = not EditorModes.is_maker(mode)
	_top_bar.get_node("TerrainFileMenu").visible = mode=="terrain"
	if mode != "height":
		_tool_strip.get_parent().show()
		_inspector.show()
	_height_ui.activate(mode in ["height","terrain","object"])
	_sync_inspector_grip()
	_sync_asset_tools()
	_mode_tabs.set_block_signals(true)
	_mode_tabs.current_tab = index
	_mode_tabs.set_block_signals(false)
	for button in _tool_buttons:
		button.hide()
	for pos in definition.tools.size():
		var number: int = _tool_numbers[definition.tools[pos]]
		var button := _tool_buttons[number]
		_tool_strip.move_child(button, pos)
		button.show()
	_select_tool(requested_tool if requested_tool >= 0 else _last_tool.get(id, _tool_numbers[definition.tools[0]]))
	if requested_tool < 0 and _document_tools.has(id): _height_ui.select_tool(_document_tools[id])
	_show_maker(EditorModes.is_maker(id))


# モードのタブと地図タブを残し、中央の作業領域を定義の編集に切り替える。
func _show_maker(on: bool) -> void:
	if on:
		if not _maker_page.visible: _maker_minimap_visible = minimap.visible
		if object_maker != null: object_maker.hide()
		if terrain_maker != null: terrain_maker.hide()
		if motion_maker != null:
			motion_maker.pause()
			motion_maker.hide()
		match mode:
			"object_maker":
				if object_maker == null:
					object_maker = preload("object_maker.gd").new()
					_maker_page.add_child(object_maker)
					object_maker.setup(self)
				object_maker.show()
				object_maker.open()
			"motion_maker":
				if motion_maker == null:
					motion_maker = preload("motion_maker.gd").new()
					_maker_page.add_child(motion_maker)
					motion_maker.setup(self)
				motion_maker.show()
			_:
				if terrain_maker == null:
					terrain_maker = preload("terrain_maker.gd").new()
					_maker_page.add_child(terrain_maker)
					terrain_maker.setup(self)
				terrain_maker.show()
				terrain_maker.open()
		minimap.hide()
		_quick_bar.get_parent().hide()
	elif _maker_page.visible:
		if motion_maker != null: motion_maker.pause()
		minimap.visible = _maker_minimap_visible
	_maker_page.visible = on
	_map_space.get_parent().visible = not on


# タブを押したときも、キーと同じ処理でモードを選ぶ。
func _on_mode_tab(index: int) -> void:
	set_mode(EditorModes.MODES[index].id)


# どのモードからでも従来の道具番号で選べるようにする。
func _select_tool(i: int) -> void:
	if paint_input.drawing: paint_input.finish(self)
	if _empty_workspace != null and _empty_workspace.visible: return
	_click_before.clear()
	_pick_symmetry_center = false
	var script_name: String = tools[i].get_script().resource_path.get_file().get_basename()
	var definition: Dictionary = EditorModes.MODES[EditorModes.index_of(mode)]
	if not definition.tools.has(script_name):
		var target := EditorModes.mode_of_tool(script_name)
		set_mode(target,i)
		return
	_section.finish_drag()
	if _painting: _end_stroke()
	if i != tool_i:
		tools[tool_i].deactivate()
		tool_i = i
		tools[i].activate()
	match definition.bottom:
		"section": set_bottom_panel(tools[i].curve_panel() if script_name == "tool_shape" else (_section if section_open else null))
		"": set_bottom_panel(null)
	if mode in ["height","terrain","object"]: _height_ui.sync_tool(script_name)
	_last_tool[mode] = i
	for k in _tool_buttons.size():
		_tool_buttons[k].set_pressed_no_signal(k == i)
	_build_tool_options()
	_height_ui.place_swatches(script_name)


# 道具の切替や設定の変更に合わせて、上の帯と右の区画を作り直す。
func _build_tool_options() -> void:
	set_brush_diameter(brush_diameter)
	for child in _quick_bar.get_children():
		if child != _brush_label and child != _brush_slider and child != _brush_number:
			_quick_bar.remove_child(child)
			child.queue_free()
	for child in _options.get_children():
		# コードから折りたたんだ場合も、今の状態を持ち越す。
		_folded[child.title] = child.folded
		_options.remove_child(child)
		child.queue_free()
	var tool = tools[tool_i]
	var selection = selection_tool()
	_brush_label.visible = tool.uses_brush() and not selection.pasting
	_brush_slider.visible = _brush_label.visible
	_brush_number.visible = _brush_label.visible
	if mode=="terrain":
		_height_ui.build_terrain_quick(tool,selection)
	elif selection.pasting:
		selection.build_paste_quick(_quick_bar)
	else:
		tool.build_quick(_quick_bar)
		if mode != "height" and (_uses_symmetry() or _section.is_visible_in_tree()):
			_build_symmetry_bar(_quick_bar)
	for section in tool.sections():
		var fold := FoldableContainer.new()
		fold.title = section[0]
		fold.folded = _folded.get(fold.title, false)
		fold.folding_changed.connect(_on_section_folded.bind(fold.title))
		_options.add_child(fold)
		var box := VBoxContainer.new()
		fold.add_child(box)
		var build: Callable = section[1]
		build.call(box)


# 同名の設定区画に戻ったとき、直前の開閉状態を復元する。
func _build_symmetry_bar(bar: Container) -> void:
	bar.add_child(make_label("対称"))
	var options := OptionButton.new()
	options.name = "SymmetryMode"
	for caption in ["なし", "左右", "上下", "4方向"]: options.add_item(caption)
	options.select(SYMMETRY_MODES.find(symmetry_mode))
	options.item_selected.connect(func(i: int) -> void:
		symmetry_mode = SYMMETRY_MODES[i]
		_section.queue_redraw())
	bar.add_child(options)
	var center := _button("中心をここに", func() -> void:
		_pick_symmetry_center = true
		_message("対称の中心にするマスをクリック（Esc で取消）"))
	bar.add_child(center)


# 区画を開いた状態を覚えておく。
func _on_section_folded(folded: bool, section_title: String) -> void:
	_folded[section_title] = folded


# ---------- 画面の部品 ----------
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 2
	add_child(layer)
	_ui = Control.new()
	_ui.set_anchors_preset(Control.PRESET_FULL_RECT)
	_ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Yu Gothic UI", "Meiryo", "Noto Sans CJK JP", "sans-serif"])
	_font = font
	var theme := Theme.new()
	theme.default_font = font
	theme.default_font_size = 16
	_ui.theme = theme
	layer.add_child(_ui)
	layer.add_child(minimap)
	var layout := VBoxContainer.new()
	layout.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layout.add_theme_constant_override("separation", 0)
	layout.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ui.add_child(layout)
	# 上の帯
	var top := PanelContainer.new()
	top.custom_minimum_size = Vector2(0, 44)
	top.add_theme_stylebox_override("panel", _panel_style(Color(0.13, 0.14, 0.17)))
	layout.add_child(top)
	var bar := HBoxContainer.new()
	_top_bar = bar
	bar.add_theme_constant_override("separation", 6)
	top.add_child(bar)
	for e in [["新規", _ask_new], ["開く", _ask_open], ["保存", _save_current],
			["名前を付けて保存", _ask_save_as], ["ゲーム用に書き出す", _export_current]]:
		var button := _button(e[0], e[1])
		var caption: String = {"新規":"新規作成","ゲーム用に書き出す":"ゲーム用の地図を書き出す"}.get(e[0],e[0])
		button.tooltip_text = _height_ui.Catalog.hint(e[0], _height_ui.Catalog.menu_key(caption, mode))
		bar.add_child(button)
	bar.add_child(VSeparator.new())
	undo_button = _button("元に戻す", undo)
	redo_button = _button("やり直し", redo)
	bar.add_child(undo_button)
	bar.add_child(redo_button)
	bar.add_child(_button("データ", open_data_window))
	_update_history_buttons()
	bar.add_child(VSeparator.new())
	_top_button = _button("真上", _toggle_view_mode)
	_top_button.toggle_mode = true
	_top_button.tooltip_text = "真上／斜めに切り替える（F2）"
	bar.add_child(_top_button)
	var grid_button := _button("マス目", func() -> void: view.set_grid(not view.show_grid))
	grid_button.tooltip_text = "マス目（G）"
	bar.add_child(grid_button)
	bar.add_child(_button("大きさ", preload("resize_map.gd").ask.bind(self)))
	bar.add_child(VSeparator.new())
	_title = Label.new()
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(display.menu(self))
	bar.add_child(files.menu)
	var terrain_file := MenuButton.new()
	terrain_file.name="TerrainFileMenu"
	terrain_file.text="ファイル"
	terrain_file.get_popup().add_item("画像から地形を作る")
	terrain_file.get_popup().id_pressed.connect(func(_id): preload("image_layer_dialog.gd").choose(self,true))
	bar.add_child(terrain_file)
	var battle_button := _button("試験戦闘", _test_battle)
	battle_button.name = "TestBattle"
	bar.add_child(battle_button)
	var roster_button := _button("試験戦闘の編成…", _open_test_battle_setup)
	roster_button.name = "TestBattleRoster"
	bar.add_child(roster_button)
	bar.add_child(_title)
	var help_button := _button("？",_help)
	help_button.tooltip_text = "キー操作の一覧（F1）"
	bar.add_child(help_button)
	_map_tabs = TabBar.new()
	_map_tabs.name = "MapTabs"
	_map_tabs.custom_minimum_size.y = 32
	layout.add_child(_map_tabs)
	_map_tabs.owner = self
	_map_tabs.tab_changed.connect(switch_tab)
	_map_tabs.tab_close_pressed.connect(close_tab)
	_build_mode_layout(layout)
	_height_ui.setup(self, layout)
	# 下の帯
	var bottom := PanelContainer.new()
	bottom.custom_minimum_size.y = 60
	bottom.add_theme_stylebox_override("panel", _panel_style(Color(0.10, 0.11, 0.13)))
	layout.add_child(bottom)
	_status = Label.new()
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_status.mouse_filter = Control.MOUSE_FILTER_PASS
	bottom.add_child(_status)
	_empty_workspace = EmptyWorkspace.new()
	_ui.add_child(_empty_workspace)
	_empty_workspace.setup(self)
	_empty_workspace.hide()
	set_mode(mode)


# 素材を作るモードのタブの前に区切り線を引き、下に琥珀色の帯を敷いて組を見分けやすくする。
func _draw_mode_groups() -> void:
	var first := -1
	for k in _mode_tabs.tab_count:
		if EditorModes.MODES[k].id in EditorModes.MAKER_MODES:
			if first < 0: first = k
			var r := _mode_tabs.get_tab_rect(k)
			_mode_tabs.draw_rect(Rect2(r.position.x, r.end.y - 3, r.size.x, 3), Color(0.85, 0.62, 0.25, 0.85))
	if first > 0:
		var x := _mode_tabs.get_tab_rect(first).position.x - 1
		_mode_tabs.draw_line(Vector2(x, 4), Vector2(x, _mode_tabs.size.y - 4), Color(0.85, 0.62, 0.25), 2.0)


# 道具を置く左右の列を分け、地図の中央には入力を通す。
func _build_mode_layout(layout: VBoxContainer) -> void:
	var tab_panel := PanelContainer.new()
	var tab_background := StyleBoxFlat.new()
	tab_background.bg_color = Color(0.13, 0.14, 0.17)
	tab_panel.add_theme_stylebox_override("panel", tab_background)
	layout.add_child(tab_panel)
	_mode_tabs = TabBar.new()
	_mode_tabs.name = "ModeTabs"
	_mode_tabs.custom_minimum_size.y = 36
	var active_tab := _panel_style(Color(0.23, 0.28, 0.33))
	active_tab.border_width_bottom = 2
	active_tab.border_color = Color(0.61, 0.77, 0.88)
	_mode_tabs.add_theme_stylebox_override("tab_selected", active_tab)
	tab_panel.add_child(_mode_tabs)
	for definition in EditorModes.MODES:
		_mode_tabs.add_tab(definition.name)
	# #815：「この地図を作るモード」と「素材そのものを作るモード」を区切り線と色で2組に分ける。
	for k in _mode_tabs.tab_count:
		var maker: bool = EditorModes.MODES[k].id in EditorModes.MAKER_MODES
		_mode_tabs.set_tab_tooltip(k, ("素材を作る：この地図ではなく、地形・物・動きの素材そのものを作ります（どの地図でも使えます）" if maker else "この地図を編集します"))
	_mode_tabs.draw.connect(_draw_mode_groups)
	_mode_tabs.tab_changed.connect(_on_mode_tab)
	var quick_panel := PanelContainer.new()
	var quick_style := _panel_style(Color(0.13, 0.14, 0.17))
	quick_style.content_margin_top = 0
	quick_style.content_margin_bottom = 0
	quick_panel.add_theme_stylebox_override("panel", quick_style)
	layout.add_child(quick_panel)
	_quick_bar = HBoxContainer.new()
	_quick_bar.name = "QuickBar"
	_quick_bar.custom_minimum_size.y = 44
	_quick_bar.add_theme_constant_override("separation", 8)
	quick_panel.add_child(_quick_bar)
	_brush_label = make_label("ブラシの大きさ")
	_quick_bar.add_child(_brush_label)
	_brush_slider = preload("number_slider.gd").new()
	_brush_slider.custom_minimum_size.x = 140
	_brush_slider.name = "BrushSlider"
	_brush_slider.step = 0.5
	_brush_slider.value_changed.connect(func(v: float) -> void: set_brush_diameter(roundi(v * 2 + 1)))
	_quick_bar.add_child(_brush_slider)
	_brush_number = _spin(1, brush_limit(), brush_diameter)
	_brush_number.name = "BrushDiameter"
	_brush_number.suffix = "マス"
	_brush_number.value_changed.connect(func(v: float) -> void: set_brush_diameter(roundi(v)))
	_quick_bar.add_child(_brush_number)
	set_brush_diameter(brush_diameter)

	var middle := HBoxContainer.new()
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	middle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layout.add_child(middle)
	var left := PanelContainer.new()
	left.custom_minimum_size.x = TOOL_STRIP_W
	var side_style := _panel_style(Color(0.13, 0.14, 0.17))
	var strip_style: StyleBoxFlat = side_style.duplicate()
	strip_style.content_margin_left = 0
	strip_style.content_margin_right = 0
	left.add_theme_stylebox_override("panel", strip_style)
	middle.add_child(left)
	_tool_strip = VBoxContainer.new()
	_tool_strip.name = "ToolStrip"
	left.add_child(_tool_strip)
	for i in tools.size():
		var button := _button(tools[i].title, _select_tool.bind(i))
		button.tooltip_text = "%s（%s）" % [tools[i].title, OS.get_keycode_string(tools[i].key)]
		button.toggle_mode = true
		button.custom_minimum_size.y = 40
		_tool_strip.add_child(button)
		_tool_buttons.append(button)
	_asset_tools_toggle = _button("", _toggle_asset_tools)
	_asset_tools_toggle.name = "AssetToolsToggle"
	_asset_tools_toggle.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	_asset_tools_toggle.custom_minimum_size = Vector2(26, 32)
	middle.add_child(_asset_tools_toggle)
	_map_space = Control.new()
	_map_space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_map_space.mouse_filter = Control.MOUSE_FILTER_IGNORE
	middle.add_child(_map_space)
	split_view.setup(self,_map_space)
	_map_space.add_child(guides)
	guides.setup(self)
	_map_space.resized.connect(_refresh_zoom_limits)
	_inspector = PanelContainer.new()
	_inspector.name = "Inspector"
	_inspector.custom_minimum_size.x = _saved_inspector_width()
	_inspector.add_theme_stylebox_override("panel", side_style)
	_inspector_grip = _make_inspector_grip()
	middle.add_child(_inspector_grip)
	middle.add_child(_inspector)
	_inspector.visibility_changed.connect(_sync_inspector_grip)
	var scroll := ScrollContainer.new()
	# 横には流さず、欄の幅に合わせて折り返す（右で切れないようにする）。
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_inspector.add_child(scroll)
	_options = VBoxContainer.new()
	_options.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_options.add_theme_constant_override("separation", 6)
	scroll.add_child(_options)

	_maker_page = PanelContainer.new()
	_maker_page.name = "TerrainMakerPage"
	_maker_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_maker_page.add_theme_stylebox_override("panel", _panel_style(Color("#20232a")))
	layout.add_child(_maker_page)
	_maker_page.hide()
	_bottom_dock = PanelContainer.new()
	_bottom_dock.name = "BottomDock"
	_bottom_dock.custom_minimum_size.y = 300
	_bottom_dock.add_theme_stylebox_override("panel", _panel_style(Color(0.11, 0.12, 0.14)))
	layout.add_child(_bottom_dock)
	_section = SectionView.new()
	_section.name = "SectionView"
	_section.editor = self
	_bottom_dock.add_child(_section)
	_section.owner = self
	# 静止した帯は Godot の描画命令を再利用し、断面が変わった時だけ組み直す。
	var band_overlay := Node2D.new()
	band_overlay.show_behind_parent = true
	_overlay.add_child(band_overlay)
	band_overlay.draw.connect(_section.draw_map_influence.bind(band_overlay))
	_section.draw.connect(band_overlay.queue_redraw)
	_section.visibility_changed.connect(band_overlay.queue_redraw)
	# find_child の既定の検索でたどれるよう、五つの区画とその親を登録する。
	for region in [_mode_tabs, _quick_bar, _tool_strip, _inspector, _bottom_dock]:
		var part: Node = region
		while part != self and part.owner != self:
			part.owner = self
			part = part.get_parent()


func _update_title() -> void:
	if _title == null:
		return
	if doc_i >= 0:
		docs[doc_i].sync_title(self)
		if doc_i < _map_tabs.tab_count:
			_map_tabs.set_tab_title(doc_i, docs[doc_i].title())
	var n := current_path.get_file() if current_path != "" else "（まだ保存していない地図）"
	_title.text = "　%s%s　%d×%d マス" % [n, "＊" if dirty else "", map.width if map else 0, map.height if map else 0]


var _notice := ""
var _notice_until := 0
func _message(s: String) -> void:
	_notice = s
	_notice_until = Time.get_ticks_msec() + 4000
	print(s)
	if _empty_workspace != null and _empty_workspace.visible:
		_empty_workspace.note.text = s
	if _title != null:
		_title.text = "　" + s


# データパネルをタブに並べ、すでに開いた窓は再利用する。
func open_data_window(tab := -1) -> void:
	if is_instance_valid(data_window):
		if tab >= 0: data_window.get_node("Tabs").current_tab = tab
		_popup_data_window()
		return
	data_window = AcceptDialog.new()
	data_window.title = "データ"
	var tabs := TabContainer.new()
	tabs.name = "Tabs"
	tabs.custom_minimum_size = Vector2(720, 480)
	data_window.add_child(tabs)
	for panel_script in PANELS:
		var panel = panel_script.new()
		panel.editor = self
		if panel_script == PANELS[0]: _map_panel = panel
		# 中身が長いタブはタブの中でスクロールし、窓の高さを中身に合わせて伸ばさない（#772）。
		var scroll := ScrollContainer.new()
		scroll.name = panel.title
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		tabs.add_child(scroll)
		var box := VBoxContainer.new()
		box.name = "Content"
		box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(box)
		panel.build(box)
	_ui.add_child(data_window)
	if tab >= 0: tabs.current_tab = tab
	_popup_data_window()


# 画面の 85% までの大きさで真ん中に開く。OK ボタンが画面の外に出ないようにする（#772）。
func _popup_data_window() -> void:
	var screen := get_viewport().get_visible_rect().size
	var limit := Vector2i((screen * 0.85).floor())
	data_window.max_size = limit
	data_window.popup_centered_clamped(Vector2i(960, 720), 0.85)
	data_window.size = data_window.size.min(limit)
	data_window.position = Vector2i(((screen - Vector2(data_window.size)) * 0.5).floor())


# 高さモードのメニューとショートカットを同じ操作に結び付ける。
func height_command(action: String, value = null) -> void:
	if map == null and action not in ["new", "open", "recent", "backup","autosaves"]: return
	preload("height_commands.gd").run(self, action, value)


func _button(text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(0, 34)
	b.pressed.connect(cb)
	return b


func _spin(lo: float, hi: float, v: float) -> SpinBox:
	var s := preload("number_slider.gd").new()
	s.min_value = lo
	s.max_value = hi
	s.value = v
	return s


func _panel_style(c: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = c
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


func make_label(s: String) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_color_override("font_color", Color(0.85, 0.9, 1.0))
	return l


# 右の設定の欄の幅は、左端の区切りをドラッグして変えられ、次に開いたときも同じ幅にする。
const INSPECTOR_SETTINGS := "user://editor_layout.cfg"
const INSPECTOR_MIN_W := 320.0
const INSPECTOR_MAX_W := 760.0


func _saved_inspector_width() -> float:
	var stored := ConfigFile.new()
	stored.load(INSPECTOR_SETTINGS)
	return clampf(float(stored.get_value("inspector", "width", INSPECTOR_W)), INSPECTOR_MIN_W, INSPECTOR_MAX_W)


func set_inspector_width(width: float, remember := true) -> void:
	_inspector.custom_minimum_size.x = clampf(width, INSPECTOR_MIN_W, INSPECTOR_MAX_W)
	if remember:
		var stored := ConfigFile.new()
		stored.load(INSPECTOR_SETTINGS)
		stored.set_value("inspector", "width", _inspector.custom_minimum_size.x)
		stored.save(INSPECTOR_SETTINGS)


# 高さ・地形・物では開閉ボタンと一体の区切りを使う。
func _sync_inspector_grip() -> void:
	_inspector_grip.visible = _inspector.visible and mode not in ["height", "terrain", "object"] and not EditorModes.is_maker(mode)


# 素材を選ぶ列だけ畳む。ここから同じ地図・道具へ戻れる。
func _toggle_asset_tools() -> void:
	_asset_tools_collapsed = not _asset_tools_collapsed
	_sync_asset_tools()


# ほかのモードの道具箱の表示は、それぞれの設定に任せる。
func _sync_asset_tools() -> void:
	_asset_tools_toggle.visible = mode == "assets"
	if mode != "assets":
		return
	_tool_strip.get_parent().visible = not _asset_tools_collapsed
	_asset_tools_toggle.text = "›" if _asset_tools_collapsed else "‹"
	_asset_tools_toggle.tooltip_text = "素材の道具を表示" if _asset_tools_collapsed else "素材の道具をたたむ"


# 既定の設定欄に、幅を変えるつかみ手を付ける。
func _make_inspector_grip() -> Control:
	var grip := ColorRect.new()
	grip.name = "InspectorGrip"
	grip.color = Color(0.2, 0.22, 0.27, 0.95)
	grip.custom_minimum_size.x = 12
	grip.mouse_default_cursor_shape = Control.CURSOR_HSIZE
	grip.tooltip_text = "ドラッグで右の欄の幅を変えます。ダブルクリックで元の幅に戻します。"
	var dragging := [false]
	grip.gui_input.connect(func(event: InputEvent) -> void:
		var button := event as InputEventMouseButton
		if button != null and button.button_index == MOUSE_BUTTON_LEFT:
			if button.double_click:
				set_inspector_width(INSPECTOR_W)
			dragging[0] = button.pressed and not button.double_click
			if not button.pressed:
				set_inspector_width(_inspector.custom_minimum_size.x)
			grip.color = Color(0.45, 0.6, 0.75) if button.pressed else Color(0.2, 0.22, 0.27, 0.95)
			grip.accept_event()
		var motion := event as InputEventMouseMotion
		if motion != null and dragging[0]:
			set_inspector_width(_inspector.custom_minimum_size.x - motion.relative.x, false)
			grip.accept_event())
	grip.mouse_entered.connect(func() -> void:
		if not dragging[0]:
			grip.color = Color(0.32, 0.4, 0.5))
	grip.mouse_exited.connect(func() -> void:
		if not dragging[0]:
			grip.color = Color(0.2, 0.22, 0.27, 0.95))
	return grip


func make_note(s: String) -> Label:
	var l := Label.new()
	l.text = s
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(250, 0)
	l.add_theme_font_size_override("font_size", 13)
	l.add_theme_color_override("font_color", Color(0.7, 0.72, 0.78))
	return l


func swatch(c: Color) -> ImageTexture:
	var img := Image.create_empty(18, 18, false, Image.FORMAT_RGBA8)
	img.fill(c)
	for i in 18:
		for j in [0, 17]:
			img.set_pixel(i, j, Color(0, 0, 0, 0.6))
			img.set_pixel(j, i, Color(0, 0, 0, 0.6))
	return ImageTexture.create_from_image(img)


# 物の絵（そのままの大きさ）。箱の物は高さと向きに合わせて作る
func object_image(id: String, h := -1, dir := 0) -> Image:
	var def: Dictionary = map.object_defs[id]
	if def.get("decal", false):
		return DecalArt.preview(def, 0, dir)[0]
	if def.has("block"):
		return BlockArt.make(def, h if h >= 0 else int(def.get("height", 6)), dir)[0]
	if def.has("_img"):
		return def["_img"]
	return TilesetRes.load_png(String(def.get("image", "")))


var _ghost := {}
func object_texture(id: String, h := -1, dir := 0) -> Texture2D:
	var key := "%s|%d|%d" % [id, h, dir]
	if not _ghost.has(key):
		var img := object_image(id, h, dir)
		_ghost[key] = ImageTexture.create_from_image(img) if img != null else null
	return _ghost[key]


func object_foot(id: String, h := -1, dir := 0) -> Vector2:
	var def: Dictionary = map.object_defs[id]
	if def.get("decal", false):
		return DecalArt.preview(def, 0, dir)[1]
	if def.has("block"):
		var key := "足|%s|%d|%d" % [id, h, dir]
		if not _ghost.has(key):
			_ghost[key] = BlockArt.make(def, h if h >= 0 else int(def.get("height", 6)), dir)[1]
		return _ghost[key]
	return Vector2(def["foot"][0], def["foot"][1])


func object_icon(id: String) -> Texture2D:
	if _icons.has(id):
		return _icons[id]
	var img: Image = object_image(id)
	if img == null:
		return null
	img = img.duplicate()
	var s := 32.0 / maxf(img.get_width(), img.get_height())
	img.resize(maxi(1, int(img.get_width() * s)), maxi(1, int(img.get_height() * s)), Image.INTERPOLATE_NEAREST)
	_icons[id] = ImageTexture.create_from_image(img)
	return _icons[id]

# 現在の道具から操作一覧を作る。
func _help() -> void:
	var dialog := AcceptDialog.new()
	dialog.title = "操作の一覧"
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(640,360)
	var box := VBoxContainer.new()
	scroll.add_child(box)
	dialog.add_child(scroll)
	box.add_child(make_label("共通の操作"))
	box.add_child(make_note("Ctrl+Tab 次の地図・Ctrl+Shift+Tab 前の地図・Ctrl+N 新規・Ctrl+O 開く・Ctrl+S 作業ファイルに保存・Ctrl+Shift+S 名前を付けて保存・Ctrl+E ゲーム用の地図を書き出す・Ctrl+Shift+E 名前を付けて書き出す・Ctrl+Z 元に戻す・Ctrl+Y / Ctrl+Shift+Z やり直し・F2 真上／斜め・F4 地形の塗り先（天井／崖の面／両方）・中ドラッグ 移動・[ ] ブラシ・F1 操作一覧。貼付中は R 回転・H / F 左右反転・V 上下反転・右クリック / Esc 中止。"))
	if mode == "height":
		var catalog := preload("height_workbench_catalog.gd")
		box.add_child(make_label("高さモードの操作"))
		box.add_child(make_note("矢印 移動（長押しで連続、Shift で速く）。点・レイヤーの編集中は Ctrl+Alt+矢印 で画面移動・ホイール 上下・Shift+ホイール 左右・Ctrl+ホイール 拡大縮小・+ / - 拡大縮小・1 等倍・` 前の倍率・Shift+J 中央・Ctrl+Shift+J 全体表示・Tab 左右のパネル・F11 全画面・/ コマンドの検索。"))
		box.add_child(make_note("Ctrl+1〜9 最近の地図・Ctrl+W 閉じる・Ctrl+Shift+W すべて閉じる。Ctrl+C / X / V コピー・切り取り・貼り付け・Ctrl+Alt+V 同じ位置に貼り付け・Delete 選択範囲を高さ0にする・Ctrl+, 描画の高さで塗る・Ctrl+. 背景の高さで塗る。"))
		box.add_child(make_note("X 描画と背景を交換・D 初期化・Shift+クリック 直線・Ctrl+Shift+クリック 15度刻み・Ctrl+クリック 高さを採る。Ctrl+A すべて選択・Ctrl+Shift+A 解除・Ctrl+I 反転・Ctrl+T 選択の表示・Shift+Q クイックマスク（準備中）。"))
		box.add_child(make_label("道具のキー"))
		for code in catalog.TOOL_KEYS:
			box.add_child(make_note(OS.get_keycode_string(code) + "　" + catalog.NAMES[catalog.TOOL_KEYS[code]]))
		box.add_child(make_label("高さモードで移したキー"))
		box.add_child(make_note("地形モード 1 → Alt+1・マス目 G → Alt+G・断面の指定 I → Alt+I・断面の向きを切り替えて指定 Shift+I → Alt+Shift+I・一時ものさし U → Alt+U・選んだ物を消す Delete → Alt+Delete・画面移動 WASD → 矢印・倍率 ホイール → Ctrl+ホイール。"))
		for code in catalog.MOVED_TOOLS:
			var tool = tools[_tool_numbers[catalog.MOVED_TOOLS[code]]]
			var old_key := OS.get_keycode_string(code)
			box.add_child(make_note("%s　%s → Alt+%s" % [tool.title, old_key, old_key]))
	else:
		if mode=="terrain":
			box.add_child(make_label("地形モードの操作"))
			box.add_child(make_note("1〜9・0 パレットの先頭から10番目までを選ぶ（0は10番目）・Alt+1 等倍・X 直前の地形と交換・Ctrl＋クリック 地形を拾う・Shift+E 消しゴム。モードの切り替えは上のタブで行えます。"))
		for t in tools:
			box.add_child(make_label("%s（%s）" % [t.title,OS.get_keycode_string(t.key)]))
			box.add_child(make_note(t.hint))
		if mode=="terrain":
			box.add_child(make_note("U を押しながら地図を左ドラッグすると、ものさしで距離と段差を測れます。矢印 移動・Ctrl+ホイール 拡大縮小。"))
		else:
			box.add_child(make_note("Alt＋左クリックで地形・高さ・形の下の高さ・物の種類を採る。U を押しながら地図を左ドラッグすると、ものさしで距離と段差を測れる。1〜6 モード切替・WASD 移動・ホイール 拡大縮小・G マス目・Q 物の向き・Space 再生・Esc 選択解除・Delete 物を削除。"))
	dialog.confirmed.connect(dialog.queue_free)
	dialog.canceled.connect(dialog.queue_free)
	_ui.add_child(dialog)
	dialog.popup_centered()


# パレットの右クリックなどから、物を「物を作る」で開く。
func open_object_maker(id: String) -> void:
	if EditorModes.index_of("object_maker") < 0:
		_message("「物を作る」はまだありません")
		return
	set_mode("object_maker")
	if object_maker != null: object_maker.open_record(id)
