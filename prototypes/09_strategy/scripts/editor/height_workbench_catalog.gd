# 高さモードの試作で比較する道具、メニュー、描画モードの表示順。
# 道具の識別名は自作アイコンのファイル名と共通。
extends RefCounted

const GROUPS := [
	["rect", "ellipse"], ["free", "scissors"], ["fuzzy", "by_color"],
	["brush", "pencil", "airbrush", "ink"], ["eraser"], ["fill", "gradient"],
	["stamp", "heal"], ["blur", "smudge", "dodge"], ["move", "crop"],
	["unified", "rotate", "scale", "shear", "flip", "perspective", "transform3d", "handles"], ["path"], ["path_height"], ["pick", "ruler", "zoom"],
	["ramp", "terrace", "fix"], ["shape"], ["footprint"], ["edge_slope"],
]

const TERRAIN_GROUPS := [
	["rect","ellipse"], ["free","scissors"], ["fuzzy","by_color"],
	["brush","pencil","airbrush","eraser"], ["fill","gradient"], ["stamp"],
	["move"], ["crop"], ["unified","rotate","scale","shear","flip","perspective","transform3d","handles"],
	["path"], ["path_terrain"], ["pick","ruler","zoom"], ["footprint"]
]
const TERRAIN_PAINT := ["brush","pencil","airbrush","eraser","fill","gradient","stamp"]

# 物のモードの道具箱。物を選ぶ・置く・散らす・消す・階段・砦（城壁を一度に）、地図の見方の道具。
const OBJECT_GROUPS := [
	["object_select"], ["object_place"], ["object_scatter"], ["object_erase"],
	["object_stairs"], ["object_wall"], ["object_prefab"], ["object_along"], ["fort"], ["pick","ruler","zoom"],
]
const OBJECT_TOOLS := ["object_select","object_place","object_scatter","object_erase","object_stairs","object_wall","object_prefab","object_along","fort"]

static func object_has(id: String) -> bool:
	for members: Array in OBJECT_GROUPS:
		if id in members: return true
	return false

# モードごとの道具箱の並び。
static func groups_for(mode: String) -> Array:
	match mode:
		"terrain": return TERRAIN_GROUPS
		"object": return OBJECT_GROUPS
	return GROUPS

# 地形モードの道具箱・メニュー・キーで同じ道具の可否を調べる。
static func terrain_has(id: String) -> bool:
	for members: Array in TERRAIN_GROUPS:
		if id in members: return true
	return false

const NAMES := {
	"legacy_select":"従来の範囲選択","edge":"岸の形",
	"rect":"矩形選択", "ellipse":"楕円選択", "free":"自由選択", "scissors":"電脳はさみ",
	"fuzzy":"ファジー選択", "by_color":"色域の選択", "pencil":"鉛筆", "brush":"ブラシ",
	"airbrush":"エアブラシ", "ink":"インク", "eraser":"消しゴム", "fill":"塗りつぶし",
	"gradient":"グラデーション", "stamp":"スタンプ", "heal":"修復ブラシ", "blur":"ぼかし/シャープ",
	"smudge":"にじみ", "dodge":"覆い焼き/焼き込み", "move":"移動", "crop":"地図の範囲の切り抜き",
	"unified":"統合変形", "perspective":"遠近法", "transform3d":"3D変形", "handles":"ハンドル変形", "rotate":"回転", "scale":"拡大縮小", "shear":"傾け", "flip":"反転", "path":"パス", "path_height":"ベジェパスで高さを決める", "path_terrain":"ベジェパスで地形を塗る",
	"pick":"スポイト", "ruler":"定規", "zoom":"ズーム", "ramp":"坂", "terrace":"段々",
	"fix":"段差をなおす", "shape":"形を作る", "mask":"守り", "footprint":"地図の形", "edge_slope":"坂/崖",
	"object_select":"物を選ぶ", "object_place":"物を置く", "object_scatter":"物を散らす", "object_erase":"物を消す",
	"object_stairs":"階段を引く", "object_wall":"城壁を引く", "object_prefab":"組み物を置く", "object_along":"道に沿って並べる", "fort":"砦を作る",
}

const SELECTION := ["rect", "ellipse", "free", "scissors", "fuzzy", "by_color"]
const ACTIVE_SELECTION := ["rect","ellipse","free","fuzzy","by_color"]
const PAINT := ["pencil", "brush", "airbrush", "ink", "eraser", "fill", "gradient", "stamp", "heal", "blur", "smudge", "dodge"]
const WORKING := ["rect", "brush", "ramp", "terrace", "fix", "shape", "mask"]
const VIEWS := ["白黒", "段彩", "陰影", "傾き", "地形の色"]
const VIEW_IDS := ["gray", "bands", "shade", "slope", "terrain"]
const BLENDS := [
	"標準", "ディザー合成", "後ろ", "色消しゴム", "消しゴム", "統合", "分割", "上書き",
	"比較（明）", "輝度のみ明るく", "スクリーン", "覆い焼き", "加算",
	"比較（暗）", "輝度のみ暗く", "乗算", "焼き込み", "線形", "オーバーレイ", "ソフトライト",
	"ハードライト", "ビビッドライト", "ピンライト", "リニアライト", "ハードミックス",
	"差の絶対値", "除外", "減算", "微粒取り出し", "微粒結合", "除算",
]
const PAINT_MODES := ["標準", "比較（明）", "比較（暗）", "加算", "減算", "乗算"]
const MODE_IDS := ["normal", "lighten", "darken", "add", "subtract", "multiply"]
const BRUSHES := ["丸", "四角", "ひし形", "輪", "星", "ざらざら"]
const BRUSH_IDS := ["round", "square", "diamond", "ring", "star", "rough"]
const MENUS := {
	"ファイル":["新規作成", "開く", "最近開いたファイル", "自動保存から開く", "保存", "名前を付けて保存", "閉じる", "すべて閉じる", "作業ファイルを開く", "作業ファイルとして保存", "ゲーム用の地図を書き出す", "名前を付けてゲーム用の地図を書き出す", "レイヤーとして開く", "高さを画像に書き出す"],
	"編集":["元に戻す", "やり直し", "履歴", "切り取り", "コピー", "貼り付け", "新しいレイヤーとして貼る", "消去", "選択範囲を塗りつぶす", "境界線を描く", "パスをなぞる", "道具の設定のプリセット", "エディターの設定", "キー操作の一覧"],
	"選択":["すべて選択", "選択の解除", "選択範囲の反転", "選択範囲のフロート化", "色域の選択", "パスを選択範囲に", "選択範囲エディター", "境界をぼかす", "境界の明確化", "選択範囲の縮小", "選択範囲の拡大", "縁取り選択", "穴の削除", "角を丸める", "選択範囲を歪める", "クイックマスク", "チャンネルに保存", "選択範囲をパスに", "選択の表示の切り替え", "空白にする", "地図にする","坂/崖"],
	"表示":["白黒", "段彩", "陰影", "傾き", "地形の色", "境目のなじませ", "マス目","吸着", "定規", "ガイドの表示", "ガイドに吸着", "真上/斜め", "1 画面", "2 画面（左に真上・右に斜め）", "見ている所を合わせる", "高さの色分け", "通れない所", "崖", "守った所", "等高線", "坂/崖の指定", "等高線の間隔", "拡大", "縮小", "1:1", "画面に合わせる", "中央に", "選択範囲", "陰影を重ねる", "基準の高さの線"],
	"地図":["新規作成", "キャンバスサイズの変更", "選択範囲で切り抜き", "内容で切り抜き", "ガイド", "グリッドの設定", "地図の設定", "地図の検査", "置かない印を消す", "対称に描く", "試験戦闘"],
	"レイヤー":preload("layer_ops.gd").MENU,
	"色":preload("height_adjust.gd").MENU,
	"ツール":[],
	"フィルター":["ぼかし各種", "シャープ", "エッジ強調", "ノイズで描く", "ノイズ", "地形", "模様", "パス", "パスに沿って彫る"],
	"ウィンドウ":["道具の設定", "ブラシ", "レイヤー", "履歴", "地形の種類", "効果", "断面の窓", "ミニマップ", "選択範囲エディター", "左のパネル", "右のパネル", "左右のパネルを隠す"],
	"ヘルプ":["キー操作の一覧", "使い方ガイド"],
}

# 既存の編集操作を、帯と同じ名前・動作に結び付ける。
const COMMANDS := {
	"自動保存から開く":"autosaves",
	"選択範囲のフロート化":"float_selection","チャンネルに保存":"save_channel","選択範囲エディター":"mask_editor","選択範囲を歪める":"distort_selection",
	"パスをなぞる":"stroke_path","パスに沿って彫る":"carve_path", "パスを選択範囲に":"path_selection","選択範囲をパスに":"selection_path",
	"定規":"rulers", "ガイドの表示":"show_guides", "ガイドに吸着":"snap_guides", "ガイド":"guides",
	"空白にする":"make_void", "地図にする":"make_ground",
	"新規作成":"new", "開く":"open", "保存":"save", "名前を付けて保存":"save_as",
	"作業ファイルを開く":"open", "作業ファイルとして保存":"save_as",
	"ゲーム用の地図を書き出す":"export", "名前を付けてゲーム用の地図を書き出す":"export_as",
	"閉じる":"close", "すべて閉じる":"close_all", "元に戻す":"undo", "やり直し":"redo",
	"切り取り":"cut", "コピー":"copy", "貼り付け":"paste", "マス目":"grid", "境目のなじませ":"terrain_blend", "真上/斜め":"view",
	"拡大":"zoom_in", "縮小":"zoom_out", "1:1":"zoom_one", "画面に合わせる":"fit", "中央に":"center",
	"キャンバスサイズの変更":"resize", "地図の設定":"map_settings", "地図の検査":"check_map", "置かない印を消す":"clear_auto_marks",
	"対称に描く":"symmetry", "試験戦闘":"battle", "地形の種類":"terrain_types", "効果":"effects",
	"断面の窓":"section", "ミニマップ":"minimap", "左右のパネルを隠す":"panels",
	"キー操作の一覧":"help", "使い方ガイド":"guide", "消去":"erase_height",
	"選択範囲を塗りつぶす":"fill_fg", "すべて選択":"select_all", "選択の解除":"select_none",
	"選択範囲の反転":"invert", "選択範囲":"selection_visible", "選択の表示の切り替え":"selection_visible", "クイックマスク":"quick_mask",
	"境界をぼかす":"feather", "境界の明確化":"sharpen", "選択範囲の縮小":"shrink", "選択範囲の拡大":"grow",
	"縁取り選択":"border", "穴の削除":"remove_holes", "角を丸める":"round",
}
const OVERLAYS := ["高さの色分け", "通れない所", "崖", "守った所", "等高線", "坂/崖の指定"]

# 高さモードの道具。修飾キーを含む値をキーにすると通常押しと区別できる。
const TOOL_KEYS := {
	KEY_MASK_SHIFT | KEY_Y: "footprint",
	KEY_R: "rect", KEY_E: "ellipse", KEY_F: "free", KEY_U: "fuzzy", KEY_MASK_SHIFT | KEY_O: "by_color",
	KEY_I: "scissors", KEY_MASK_SHIFT | KEY_B: "fill", KEY_G: "gradient", KEY_N: "pencil",
	KEY_P: "brush", KEY_MASK_SHIFT | KEY_E: "eraser", KEY_A: "airbrush", KEY_K: "ink",
	KEY_C: "stamp", KEY_H: "heal", KEY_MASK_SHIFT | KEY_U: "blur", KEY_S: "smudge",
	KEY_MASK_SHIFT | KEY_D: "dodge", KEY_M: "move", KEY_MASK_SHIFT | KEY_C: "crop",
	KEY_MASK_SHIFT | KEY_T: "unified", KEY_MASK_SHIFT | KEY_P: "perspective", KEY_MASK_SHIFT | KEY_W: "transform3d", KEY_MASK_SHIFT | KEY_L: "handles",
	KEY_MASK_SHIFT | KEY_R: "rotate", KEY_MASK_SHIFT | KEY_S: "scale", KEY_MASK_SHIFT | KEY_H: "shear",
	KEY_MASK_SHIFT | KEY_F: "flip", KEY_B: "path", KEY_O: "pick", KEY_MASK_SHIFT | KEY_M: "ruler", KEY_Z: "zoom",
}
const MOVED_TOOLS := {
	KEY_O: "tool_object", KEY_E: "tool_edge", KEY_H: "tool_height", KEY_C: "tool_select",
	KEY_P: "tool_point", KEY_R: "tool_area", KEY_Z: "tool_zone", KEY_B: "tool_deploy",
	KEY_K: "tool_fort", KEY_M: "tool_gimmick",
}

# メニュー右端と入力判定で共有する。別の入力担当がある操作は表示だけ対応づける。
const CTRL := KEY_MASK_CTRL
const SHIFT := KEY_MASK_SHIFT
const ACTION_KEYS := {
	CTRL | KEY_A:"select_all", CTRL | SHIFT | KEY_A:"select_none", CTRL | KEY_I:"invert",
	CTRL | SHIFT | KEY_L:"float_selection", SHIFT | KEY_V:"path_selection", SHIFT | KEY_Q:"quick_mask",
	CTRL | KEY_T:"selection_visible", CTRL | SHIFT | KEY_T:"show_guides", CTRL | SHIFT | KEY_R:"rulers",
	CTRL | KEY_COMMA:"fill_fg", CTRL | KEY_PERIOD:"fill_bg", KEY_DELETE:"erase_height",
	CTRL | KEY_N:"new", CTRL | KEY_O:"open", CTRL | KEY_S:"save", CTRL | SHIFT | KEY_S:"save_as",
	CTRL | KEY_W:"close", CTRL | SHIFT | KEY_W:"close_all", CTRL | KEY_E:"export", CTRL | SHIFT | KEY_E:"export_as",
	CTRL | KEY_Z:"undo", CTRL | KEY_Y:"redo", CTRL | SHIFT | KEY_Z:"redo",
	KEY_PLUS:"zoom_in", KEY_KP_ADD:"zoom_in", SHIFT | KEY_EQUAL:"zoom_in", SHIFT | KEY_PLUS:"zoom_in",
	KEY_MINUS:"zoom_out", KEY_KP_SUBTRACT:"zoom_out", KEY_1:"zoom_one", KEY_QUOTELEFT:"previous_zoom",
	SHIFT | KEY_J:"center", CTRL | SHIFT | KEY_J:"fit", KEY_F1:"help", KEY_F2:"view", KEY_TAB:"panels",
	KEY_F11:"fullscreen", KEY_SLASH:"search", KEY_X:"swap_values", KEY_D:"reset_values",
}
const MENU_KEYS := {
	"切り取り":CTRL | KEY_X, "コピー":CTRL | KEY_C, "貼り付け":CTRL | KEY_V,
	"マス目":KEY_MASK_ALT | KEY_G, "色域の選択":SHIFT | KEY_O,
	"新しいレイヤーの追加":CTRL | SHIFT | KEY_N, "レイヤーの複製":CTRL | SHIFT | KEY_D,
	"固定":CTRL | KEY_H, "見えているレイヤーの統合":CTRL | KEY_M, "レイヤーとして開く":CTRL | KEY_MASK_ALT | KEY_O,
	"画像から地形を作る":CTRL | KEY_MASK_ALT | KEY_O,
}

static func tool_key(id: String) -> int:
	var chord = TOOL_KEYS.find_key(id)
	return int(chord) if chord != null else 0

static func menu_key(caption: String, mode: String) -> int:
	if caption == "1:1" and mode == "terrain": return KEY_MASK_ALT | KEY_1
	if MENU_KEYS.has(caption): return MENU_KEYS[caption]
	var chord = ACTION_KEYS.find_key(COMMANDS.get(caption, ""))
	return int(chord) if chord != null else 0

static func hint(label: String, chord: int) -> String:
	return label if chord == 0 else "%s（%s）" % [label, OS.get_keycode_string(chord)]

static func menu_hint(popup: PopupMenu, index: int, chord: int, description := "") -> void:
	if chord == 0: return
	popup.set_item_accelerator(index, chord)
	var label := popup.get_item_text(index) if description.is_empty() else description
	popup.set_item_tooltip(index, hint(label, chord))
