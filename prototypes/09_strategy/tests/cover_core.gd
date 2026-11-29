# 覆いの有無と崖の面の保存、旧地図の全内容、戦闘とレイヤーの優先順を確認する。
extends SceneTree

const Map := preload("res://scripts/battle_map.gd")
const Data := preload("res://scripts/data_loader.gd")
# 316bc06 の従来のエディターで各地図を開いて保存した内容。
const LEGACY := {
	"castle.json": "45303bc895a8c1788dcaa908bdc752caf1097b22be0878327f3b844d5244594d",
	"fort_workshop.json": "a00860a8f0a8496510b4f1c49178a163f3ab3009cbfac8a0264830e9b3c3e0ff",
	"god_castle.json": "97a86f95a9e3b32deb701832876599ff7e78057d175c3fe17050282286daba0f",
	"meadow_demo.json": "042f6e7c796d754b4c7041d45240fc90401031c84b3abc1073f11a95feb82acb",
	"shrine.json": "eb155fac4544cf912e6cc30740fde6edd8c1bc56bfe51a234e0e4e3ffb10b48e",
	"st_castle.json": "237ce1a471a4a6ceb024056a3aa33a6f238d134b16fa8d34aeac92fd7156cf01",
	"st_castle_winter.json": "70bd636f53fd6b063c6bf93c77e79044b74c8ab3b55440cc6fa83bcc944ff4a1",
	"st_field.json": "9e510298d1318def84120c7066fd6ec2d486d70525c5fa62c1342b1b0633098c",
	"st_field_winter.json": "b10f86095b0cf7f52fdfafb4c9b08851661f7d5b75ffdfbff994ac5002ffdcf3",
	"terrain_edges_demo.json": "aea9e410f0ec9870ed2cf0e384614beeb5d2740ec4056bac8a0223b86ec86880",
	"terrain_gallery.json": "5e8db351f0e6a8f150bbb232f834d04f7761fc5a044df945281d14b6304c8be6",
	"valley.json": "3e5bd5485f100613f1a5c2ef8f8434a396487b059af4b923116b7c9279270693",
}

var ok := 0
var ng := 0


func check(label: String, actual, expected = true) -> void:
	if actual == expected:
		ok += 1
	else:
		ng += 1
		print("NG ", label)


func _initialize() -> void:
	var defs: Dictionary = Data.load_json("res://data/terrains.json")
	var rules: Dictionary = Data.load_json("res://data/rules.json")
	var objects := preload("res://scripts/library.gd").load_objects()
	for file: String in LEGACY:
		var model := Map.new()
		model.setup(Data.load_json("res://data/maps/" + file), defs, rules, objects)
		var exported := model.to_dict()
		check(file + " に覆い・面を追加しない", not exported.has("cover") and not exported.has("side"))
		check(file + " の全保存内容が従来と同一", Map.dict_to_text(exported).sha256_text(), LEGACY[file])
	var data := Map.blank_dict(3, 2)
	data.terrain_palette = {"r":"rock"}
	data.terrain = ["rrr", "rrr"]
	data.version = 2
	data.cover = [[4,"snow"]]
	data.side = [[1,"rock"], [4,"rock"]]
	var map := Map.new()
	map.setup(data, defs, rules, {})
	var cell := Vector2i(1, 1)
	check("覆うと地面は岩のまま", map.terrain[4], "rock")
	check("覆いの雪が有効", map.effective_terrain_at(cell), "snow")
	check("崖面は独立", map.side_terrain_at(cell), "rock")
	var saved := map.to_dict()
	check("独立に版2の番号と地形を保存", saved.version==2 and saved.cover==data.cover and saved.side==data.side)
	var restored := Map.new()
	restored.setup(JSON.parse_string(Map.dict_to_text(saved)), defs, rules, {})
	check("保存往復で全マスを復元", restored.cover==map.cover and restored.side==map.side and restored.terrain==map.terrain)
	check("覆いを外すと岩に戻る", map.set_cover_at(cell, "") and map.effective_terrain_at(cell)=="rock")
	check("面だけの場合も版2", map.to_dict().version, 2)
	map.side.clear()
	check("使わないときは版1の保存に戻る", map.to_dict().version, 1)
	check("覆いにできない地形を拒む", not map.set_cover_at(cell, "rock") and map.cover.is_empty())
	check("雪は再び覆いにできる", map.set_cover_at(cell, "snow"))
	preload("cover_battle_cases.gd").run(check)
	preload("cover_layer_cases.gd").run(check)
	print("地面・覆い・崖の面：成功 %d、失敗 %d" % [ok,ng])
	quit(int(ng != 0))
