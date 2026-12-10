# マップエディターのモードごとに、使える道具と下の窓を決める。
# 道具名は同じフォルダにあるスクリプトの拡張子を除いた名前。
extends RefCounted

const MODES := [
	{"id": "terrain", "name": "地形", "key": KEY_1, "tools": ["tool_terrain", "tool_edge", "tool_mask", "tool_select"], "bottom": ""},
	{"id": "height", "name": "高さ", "key": KEY_2, "tools": ["tool_height", "tool_shape", "tool_mask", "tool_select"], "bottom": "section"},
	{"id": "object", "name": "物", "key": KEY_3, "tools": ["tool_object", "tool_fort", "tool_select"], "bottom": ""},
	{"id": "region", "name": "区域・配置", "key": KEY_4, "tools": ["tool_point", "tool_area", "tool_zone", "tool_deploy", "tool_select"], "bottom": ""},
	{"id": "gimmick", "name": "ギミック", "key": KEY_5, "tools": ["tool_gimmick"], "bottom": "timeline"},
	{"id": "assets", "name": "素材", "key": KEY_6, "tools": ["tool_assets"], "bottom": ""},
	{"id": "terrain_maker", "name": "地形を作る", "key": KEY_7, "tools": ["tool_terrain_maker"], "bottom": ""},
	{"id": "object_maker", "name": "物を作る", "key": KEY_8, "tools": ["tool_object_maker"], "bottom": ""},
	{"id": "motion_maker", "name": "ボーン・動き", "key": KEY_9, "tools": ["tool_motion_maker"], "bottom": ""},
]

# 地図ではなく素材そのものを作るモード（タブで別の組に見せる）
const MAKER_MODES := ["terrain_maker", "object_maker", "motion_maker"]


# 共通の道具は、タブの順で最初に見つかるモードを返す。
static func mode_of_tool(script_name: String) -> String:
	for entry in MODES:
		if script_name in entry["tools"]:
			return entry["id"]
	return ""


# モードの識別子をタブの番号に直す。
static func index_of(id: String) -> int:
	for i in MODES.size():
		if MODES[i]["id"] == id:
			return i
	return -1


# 定義を編集するタブ（地図の代わりに作成画面を出す）。
static func is_maker(id: String) -> bool:
	return id in ["terrain_maker", "object_maker", "motion_maker"]

