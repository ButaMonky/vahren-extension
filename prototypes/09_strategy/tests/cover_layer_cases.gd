# 覆いと崖の面をレイヤー単位で重ね、作業用データの往復と部分更新を検査する。
# 描画のない編集環境でも実際のレイヤー・地図・保存形式を使う。
extends RefCounted

const Stack := preload("res://scripts/editor/layer_stack.gd")
const Archive := preload("res://scripts/editor/work_archive.gd")
const Resize := preload("res://scripts/editor/resize_map.gd")

class EditorStub:
	var map := preload("res://scripts/battle_map.gd").new()
	var layer_stack := Stack.new()
	var tools := []
	var overview := {"source":null}
	var _height_ui

	# 地図を3マスの岩場で初期化する。
	func _init() -> void:
		_height_ui = self
		map.width = 3
		map.height = 1
		map.heights = PackedInt32Array([64,64,64])
		map.terrain.assign(["rock","rock","rock"])
		map.cover = {0:"snow",1:"snow"}
		map.side = {0:"rock",2:"rock"}
		layer_stack.reset(self)

	# すべてのマスの高さとそろえた基準面。
	func sea_level() -> int: return 64

	# 描画を省き、合成された地図を試験側で照合する。
	func refresh_height_patch(_area, _bytes, _count) -> void: pass

# 実行元と同じ合否カウンターへ、調べた項目を渡す。
static func run(check: Callable) -> void:
	var ed := EditorStub.new()
	var s := ed.layer_stack
	var bounds := Rect2i(0,0,3,1)
	var group := s.sheet("親",bounds.size)
	group.group_id = "group"
	group.mask = PackedFloat32Array([1,1,0])
	var upper := s.sheet("覆いと面",Vector2i(2,1))
	upper.parent = "group"
	upper.offset = Vector2i(1,0)
	upper.cover = {0:"moss",1:"moss"}
	upper.side = {0:"ice",1:"ice"}
	upper.opacity = 0.5
	s.layers.append(group)
	s.layers.append(upper)
	s.compose(ed,bounds)
	check.call("高さの影響度ゼロでも位置・親マスク・不透明度を反映する",
		ed.map.cover == {0:"snow",1:"moss"} and ed.map.side == {0:"rock",1:"ice",2:"rock"}
		and ed.map.terrain == ["rock","rock","rock"] and ed.map.heights == PackedInt32Array([64,64,64]))
	var cell := Rect2i(0,0,1,1)
	var patch := s.snapshot_rect(upper,cell)
	upper.cover.erase(0)
	s.compose(ed,Rect2i(1,0,1,1))
	check.call("覆いなしは下の雪を見せ、同じマスの崖の指定は残す",ed.map.cover[1]=="snow" and ed.map.side[1]=="ice")
	s.restore_patch(ed,upper,cell,patch)
	check.call("部分履歴から覆いと崖の指定を戻す",ed.map.cover[1]=="moss" and ed.map.side[1]=="ice")
	var corners := PackedVector2Array([Vector2(2,0),Vector2(0,0),Vector2(0,1),Vector2(2,1)])
	var moving := upper.duplicate(true)
	moving.cover.erase(1)
	moving.side.erase(0)
	var flipped: Dictionary = s.compositor().warp_layer(moving,corners,Rect2i(0,0,2,1),0)
	check.call("左右反転で覆いと崖の番号も地形と同じ座標を使う",
		flipped.cover=={1:"moss"} and flipped.side=={0:"ice"})
	var snap = Archive.stack_snapshot(s)
	var game = Archive.map_snapshot(ed.map)
	upper.cover[0]="snow"
	ed.map.side.erase(0)
	check.call("保存中の写しをその後の編集から独立させる",snap.layers[2].cover[0]=="moss" and game.side.has(0))
	var stored := Archive.unpack(Archive.pack(snap.export_layers(true)))
	check.call("圧縮作業データを開き直して元の各レイヤーを復元する",
		s.import_layers(ed,stored) and ed.map.cover=={0:"snow",1:"moss"} and ed.map.side==game.side
		and s.layers[2].side=={0:"ice",1:"ice"})
	var plain: Dictionary = JSON.parse_string(JSON.stringify(s.export_layers()))
	check.call("圧縮しない作業データでも整数番号に戻る",s.import_layers(ed,plain) and ed.map.cover[1]=="moss")
	var resized := Resize.layer_data(ed,Vector2i(4,1),Vector2i.RIGHT)
	check.call("地図の寸法変更で背景の覆いと崖と上のレイヤーが一緒に動く",
		resized.layers[0].cover==[[1,"snow"],[2,"snow"]] and resized.layers[0].side==[[1,"rock"],[3,"rock"]]
		and resized.layers[2].offset==[2,0])
	for row in plain.layers:
		row.erase("cover")
		row.erase("side")
	check.call("旧作業ファイルは覆い・崖なしで開き、空の項目を保存しない",
		s.import_layers(ed,plain) and ed.map.cover.is_empty() and ed.map.side.is_empty()
		and not s.export_layers().layers[0].has("cover") and not s.export_layers().layers[2].has("side"))
	s.editor=null
	ed._height_ui=null
