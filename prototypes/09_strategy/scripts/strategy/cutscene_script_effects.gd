# スクリプト制御の obj.effect を、この作品の効果へ読み替える「対応表の係」（#2673 段階4a）。画面なしで動く static の関数だけ。
#   title_of  … 呼ばれた効果の、この作品での名前（古い名前・番号指定の読み替え後）
#   category  … 効果の種類（picture＝絵の効果、pose＝動きの効果、copy＝写しの効果、none＝無い効果）
#   item_of   … 帯に付けるフィルタ効果と同じ形の辞書（色・選択肢・古い項目名・ファイルの確かめつき）
#   grown_size … 効果を掛けた後の物の大きさ
# 循環を避けるため、効果の鎖（cutscene_object_filter_chain.gd）は初めて使う時に load() する（preload しない）。
extends RefCounted

const Fields := preload("cutscene_filter_fields.gd")
const Filters := preload("cutscene_filter_objects.gd")
const Assets := preload("cutscene_script_assets.gd")

# ---- 4.1 効果の種類の表 ----
const PICTURE := [
	"色調補正", "拡張色調補正", "単色化", "拡張色設定", "特定色域変換", "クロマキー", "カラーキー", "ルミナンスキー", "グラデーション",
	"グラデーションマップ", "反転", "ノイズ", "ノイズ(仮想バッファ)", "エッジ抽出", "色ずれ", "凸エッジ", "シャープ", "ノイズ除去", "モザイク",
	"インターレース解除",
	"ぼかし", "境界ぼかし", "方向ブラー", "放射ブラー", "レンズブラー", "拡散光", "発光", "グロー", "閃光", "ライト", "縁取り", "ドロップシャドウ",
	"クリッピング", "斜めクリッピング", "扇クリッピング", "マスク", "ワイプ", "リサイズ", "ローテーション", "画像ループ", "ミラー", "ラスター",
	"波紋", "極座標変換", "枠線", "領域拡張", "揺らぎ", "ディスプレイスメントマップ", "万華鏡", "画像合成", "簡易変形"]
const POSE := [
	"座標", "拡大率", "透明度", "回転", "振動", "震える", "振り子", "弾む", "反復移動", "画面外から登場", "ランダム方向から登場",
	"拡大縮小して登場", "ランダム間隔で落ちながら登場", "弾んで登場", "広がって登場", "起き上がって登場", "何処からともなく登場", "リール回転",
	"座標の拡大縮小(個別オブジェクト)", "座標の回転(個別オブジェクト)", "フェード", "点滅", "点滅して登場"]
const COPY := [
	"円形配置", "ランダム配置", "砕け散る", "メッシュ変形", "立方体(カメラ制御)", "球体(カメラ制御)", "簡易変形(カメラ制御)",
	"オブジェクト分割", "粒子化"]
# 無い効果（この作品に無い・スクリプトから呼べない）。ROWS に無い名前（標準描画・知らない名前）も無い効果として扱う。
const NONE := [
	"モーションブラー", "オフスクリーン描画", "スクリプト制御", "平行光源(カメラ制御)", "スポット光源(カメラ制御)", "点光源(カメラ制御)",
	"環境光(カメラ制御)", "ライトブルーム(カメラ制御)", "材質設定(カメラ制御)", "カメラ制御オプション", "手ぶれ", "目標中心回転",
	"目標サイズ固定視野角", "シーンチェンジ", "発光(シーンチェンジ)", "レンズブラー(シーンチェンジ)", "ドア(シーンチェンジ)",
	"起き上がる(シーンチェンジ)", "リール回転(シーンチェンジ)", "図形ワイプ(シーンチェンジ)", "図形で隠す(シーンチェンジ)",
	"図形で隠す(放射)(シーンチェンジ)", "砕け散る(シーンチェンジ)", "ページめくり(シーンチェンジ)", "スクリプト(シーンチェンジ)", "音量フェード", "モノラル化", "音量調整", "マウスに合わせて動く",
	"エコー", "残響", "音の高さ"]

# ---- 4.2 効果名の読み替え ----
# 名前だけの読み替え。拡張描画・標準再生は設定ファイルにある物。シャドー・画像ファイル合成は推測の目安（おおよそ）。
const OLD_NAMES := {"拡張描画": "標準描画", "標準再生": "音声再生", "シャドー": "ドロップシャドウ", "画像ファイル合成": "画像合成"}
# 番号（type）か名前（name）で効果を選ぶ旧い形。並びの番号が type。
const OLD_KINDS := {
	"アニメーション効果": ["震える", "振り子", "弾む", "座標の拡大縮小(個別オブジェクト)", "画面外から登場", "ランダム方向から登場",
		"拡大縮小して登場", "ランダム間隔で落ちながら登場", "弾んで登場", "広がって登場", "起き上がって登場", "何処からともなく登場",
		"反復移動", "座標の回転(個別オブジェクト)", "立方体(カメラ制御)", "球体(カメラ制御)", "砕け散る", "点滅", "点滅して登場", "簡易変形",
		"簡易変形(カメラ制御)", "リール回転", "万華鏡", "円形配置", "ランダム配置"],
	"カメラ効果": ["手ぶれ", "目標中心回転", "目標サイズ固定視野角"]}

# ---- 4.3 項目名と値 ----
# 効果ごとの古い項目名 → 新しい項目名（設定ファイルの [OldScript.効果名] の節の読み替え）。
const OLD_FIELDS := {
	"グラデーション": {"color": "開始色", "color2": "終了色", "no_color": "開始色", "no_color2": "終了色", "blend": "合成モード", "type": "形状"},
	"ノイズ": {"type": "ノイズの種類", "seed": "シード", "mode": "合成モード"},
	"単色化": {"color": "色"},
	"マスク": {"type": "マスクの種類"},
	"発光": {"color": "光色", "no_color": "光色"},
	"閃光": {"color": "光色", "no_color": "光色", "mode": "合成モード"},
	"色調補正": {"ｺﾝﾄﾗｽﾄ": "コントラスト"},
	"縁取り": {"color": "縁色"},
	"リサイズ": {"ドット数でサイズ指定": "ピクセル数でサイズ指定"},
	"ルミナンスキー": {"ぼかし": "輝度範囲", "type": "モード"},
	"カラーキー": {"color_yc": "基準色"},
	"クロマキー": {"color_yc": "基準色"},
	"特定色域変換": {"color_yc": "変換前の色", "color_yc2": "変換後の色"},
	"ドロップシャドウ": {"color": "影色"},
	"エッジ抽出": {"color": "色"},
	"ライト": {"color": "色"},
	"色ずれ": {"type": "色ずれの種類"},
	"ディスプレイスメントマップ": {"type": "変形方法", "name": "マップの種類", "param0": "変形X", "param1": "変形Y"},
	"グロー": {"color": "光色", "no_color": "光色", "type": "形状"},
	"ワイプ": {"type": "ワイプの種類", "name": "ワイプの種類"},
	"ミラー": {"type": "ミラーの方向"}}
# 値が真なら読み替えた先の色を「色なし」にする古い項目名。
const NO_COLOR_KEYS := ["no_color", "no_color2"]
# 名前は読み替えるが、値（旧い YC の色の形）は読まない古い項目名。
const YC_KEYS := ["color_yc", "color_yc2"]
# 旧い形（アニメーション効果・カメラ効果）の項目：trackN は数の項目の N 番目、check0 はチェックの項目の 0 番目（推測の目安）。
const TRACK_KEYS := ["track0", "track1", "track2", "track3"]
const CHECK_KEY := "check0"

# 選択肢の項目の値の並び（cutscene_filter_options.gd の CHOICES と同じ中身。あちらは画面の部品で重いので写す）。
const CHOICES := {
	"マウスに合わせて動く/動き方": ["マウスの場所へ寄る", "元の場所からずれる"],
	"マウスに合わせて動く/追う時": ["いつも", "左ボタンを押している間", "右ボタンを押している間"],
	"色調補正/色空間": ["YUV", "OKLAB"],
	"グラデーション/色補間": ["RGB", "OKLAB", "OKLCH", "OKLCH(+)", "OKLCH(-)"],
	"グラデーション/形状": ["線形", "円形", "矩形", "凸形", "円錐形"],
	"グラデーション/合成モード": ["通常", "加算", "減算", "乗算", "スクリーン", "オーバーレイ", "比較(明)", "比較(暗)", "輝度", "色差", "陰影", "明暗", "差分"],
	"グロー/形状": ["クロス(4本)", "クロス(6本)", "クロス(8本)", "クロス(10本)", "クロス(12本)", "ライン"],
	"レンズブラー/形状": ["円", "四角形", "三角形", "五角形", "六角形", "星型", "ハート", "背景"],
	"閃光/合成モード": ["前方に合成", "後方に合成"],
	"色ずれ/色ずれの種類": ["赤緑A", "赤青A", "緑青A", "赤緑B", "赤青B", "緑青B", "スペクトル"],
	"ディスプレイスメントマップ/変形方法": ["移動変形", "拡大変形", "回転変形"],
	"画像合成/配置": ["左寄せ[上]", "中央揃え[上]", "右寄せ[上]", "左寄せ[中]", "中央揃え[中]", "右寄せ[中]", "左寄せ[下]", "中央揃え[下]", "右寄せ[下]"],
	"画像合成/合成モード": ["色情報を上書き", "輝度をアルファ値として乗算", "輝度をアルファ値として上書き", "後方から合成", "前方から合成"],
	"ノイズ/合成モード": ["アルファ値と乗算", "明るさと乗算", "RGB毎に乗算"],
	"ノイズ/ノイズの種類": ["Type1", "Type2", "Type3", "Type4", "Type5", "Type6", "Type7", "Type8"],
	"インターレース解除/解除方法": ["奇数", "偶数", "二重化"],
	"シーンチェンジ/種類": ["クロスフェード", "暗転", "縮小回転", "回転", "押し出し", "スワップ", "ランダムライン", "スライド", "ホワイトアウト", "スライス", "放射ブラー", "キューブ回転", "ぼかし"],
	"ルミナンスキー/モード": ["暗い部分を透過", "明るい部分を透過", "明暗部分を透過", "明暗部分を透過(補間無し)", "基準部分を透過", "基準部分を透過(補間無し)"],
	"ミラー/ミラーの方向": ["上側", "下側", "左側", "右側"],
	"ワイプ/ワイプの種類": ["ワイプ(円)", "ワイプ(四角)", "ワイプ(星型)", "ワイプ(ハート)", "ワイプ(縦)", "ワイプ(横)", "ワイプ(時計)"],
	"ノイズ(仮想バッファ)/合成モード": ["RGB毎に乗算", "アルファ値と乗算", "明るさと乗算"],
	"ノイズ(仮想バッファ)/ノイズの種類": ["Type1", "Type2", "Type3", "Type4", "Type5", "Type6", "Type7", "Type8"],
	"カメラ制御オプション/オブジェクトの向き": ["標準", "カメラの方を向く", "カメラの方を向く(横方向のみ)", "カメラの方を向く(縦横方向のみ)"],
}
# 図形の名前の並び（cutscene_sample.gd の FIGURE_TYPES と同じ中身）。マスクの種類・マップの種類・図形名に使う。
const FIGURE_TYPES := ["背景", "円", "四角形", "三角形", "五角形", "六角形", "星型", "ハート"]
const FIGURE_FIELDS := ["マスクの種類", "マップの種類", "図形名"]
# 色の項目（数は 6桁の16進の文字に直す。空は色なし）。
const COLOR_FIELDS := ["開始色", "終了色", "暗部色", "明部色", "色", "光色", "縁色", "枠色", "影色", "基準色", "変換前の色", "変換後の色"]
# ファイルを指す項目。効果の鎖が絵やファイルを読むのはこの2つだけ（4a の試験10で漏れを捕まえる）。
const FILE_FIELDS := ["パターン画像", "画像"]
# ファイルを指さない文字の項目。効果の鎖はここからファイルを読まない。
const TEXT_FIELDS := ["座標"]

# 時間で動く効果（効果の鎖が物の時刻を読んで描き方を変える。4c の試験で漏れが無いことを確かめる）。
const TIMED := ["ラスター", "波紋", "ワイプ", "ノイズ", "ノイズ(仮想バッファ)", "揺らぎ"]

const ROUND_EPSILON := 0.001
# 効果を掛けた後の物の縦横の上限（段階2の SIDE_LIMIT と同じ）。
const SIDE_LIMIT := 4096
# 1つの物の仮想バッファの画素の上限（描き手の OBJECT_PIXEL_LIMIT と同じ）。
const WEIGHT_LIMIT := 16777216
const CHAIN_PATH := "res://scripts/strategy/cutscene_object_filter_chain.gd"

# 効果の鎖・動きの効果・透明度の効果（初めて使う時に load して覚える。循環の preload を避けるため）。
static var _chain: Script = null
static var _motion: Script = null
static var _alpha: Script = null


static func chain() -> Script:
	if _chain == null:
		_chain = load(CHAIN_PATH) as Script
	return _chain


# 呼んだ効果の名前から、{title, entries}（読み替え後の名前と、項目の並び）を作る。
# entries の1つ＝{label, value, key}。key は旧い形で数の項目の行を直接指す時だけ入る（空なら項目名で探す）。
static func motion() -> Script:
	if _motion == null:
		_motion = load("res://scripts/strategy/cutscene_object_motion_effects.gd") as Script
	return _motion


static func alpha() -> Script:
	if _alpha == null:
		_alpha = load("res://scripts/strategy/cutscene_object_alpha_effects.gd") as Script
	return _alpha


static func _parse(call: Array) -> Dictionary:
	if call.is_empty():
		return {"title": "", "entries": []}
	var name := str(call[0]).strip_edges()
	var rest: Array = call.slice(1)
	if OLD_KINDS.has(name):
		return _parse_kind(name, rest)
	name = String(OLD_NAMES.get(name, name))
	var entries := []
	for i in range(0, rest.size() - 1, 2):
		entries.append({"label": str(rest[i]), "value": rest[i + 1], "key": ""})
	return {"title": name, "entries": entries}


# アニメーション効果・カメラ効果：type（番号）か name（文字）で効果を選び、trackN・check0 を項目に直す。
static func _parse_kind(kind: String, rest: Array) -> Dictionary:
	var names: Array = OLD_KINDS[kind]
	var title := ""
	var chosen := false
	var others := []
	for i in range(0, rest.size() - 1, 2):
		var label := str(rest[i])
		var value: Variant = rest[i + 1]
		if not chosen and label == "type":
			var number: Variant = _number(value)
			chosen = true
			if number != null and int(number) >= 0 and int(number) < names.size() and float(number) == floorf(float(number)):
				title = String(names[int(number)])
		elif not chosen and label == "name":
			chosen = true
			title = str(value).strip_edges()
			if not Fields.ROWS.has(title):
				title = ""
		else:
			others.append([label, value])
	var entries := []
	if title.is_empty():
		return {"title": "", "entries": entries}
	var rows: Array = Fields.ROWS.get(title, [])
	var number_keys := []
	var checks := []
	for key: String in rows:
		if Fields.NUMBERS.has(key):
			number_keys.append(key)
		elif Fields.OPTIONS.get(title, {}).get(key) is bool:
			checks.append(key)
	for pair: Array in others:
		var label := String(pair[0])
		if TRACK_KEYS.has(label):
			var n := TRACK_KEYS.find(label)
			if n < number_keys.size():
				entries.append({"label": "", "value": pair[1], "key": number_keys[n]})
		elif label == CHECK_KEY and not checks.is_empty():
			entries.append({"label": String(checks[0]), "value": pair[1], "key": ""})
	return {"title": title, "entries": entries}


# 呼ばれた効果の、この作品での名前（読み替え後）。旧い形で効果が決まらない時は空の文字。
static func title_of(call: Array) -> String:
	return String(_parse(call).title)


# "picture"（絵の効果）・"pose"（動きの効果）・"copy"（写しの効果）・"none"（無い効果）。
static func category(name: String) -> String:
	if PICTURE.has(name):
		return "picture"
	if POSE.has(name):
		return "pose"
	if COPY.has(name):
		return "copy"
	return "none"


# 選択肢の並び（無ければ空）。画面の部品（cutscene_filter_options.gd の _choices）と同じ決まり。
static func choices_for(title: String, label: String) -> Array:
	match label:
		"色空間":
			return CHOICES["色調補正/色空間"]
		"色補間":
			return CHOICES["グラデーション/色補間"]
	if FIGURE_FIELDS.has(label):
		return FIGURE_TYPES
	return CHOICES.get(title + "/" + label, [])


# 数（または数に読める文字）を float にする。読めなければ null。
static func _number(value: Variant) -> Variant:
	if value is float or value is int:
		return float(value) if is_finite(float(value)) else null
	if value is String:
		var text := String(value).strip_edges()
		if text.is_valid_float():
			var number := text.to_float()
			return number if is_finite(number) else null
	return null


# 真偽（真偽・数・"0"・"1"）。読めなければ null。
static func _flag(value: Variant) -> Variant:
	if value is bool:
		return value
	if value is float or value is int:
		return float(value) != 0.0
	if value is String and (value == "0" or value == "1"):
		return value == "1"
	return null


# 色の項目の値。数は6桁の16進の文字に、6桁の16進の文字と空の文字はそのまま。それ以外は null（無視）。
static func _color(value: Variant) -> Variant:
	if value is float or value is int:
		if not is_finite(float(value)):
			return null
		return "%06x" % clampi(int(value), 0, 0xffffff)
	if value is String:
		var text := String(value)
		if text.is_empty() or (text.length() == 6 and text.is_valid_hex_number()):
			return text
	return null


# 選択肢の項目の値。名前の文字は並びにあればそのまま、数は並びの番号（0 から）。それ以外は null。
static func _choice(value: Variant, choices: Array) -> Variant:
	if value is String:
		return value if choices.has(value) else null
	if value is float or value is int:
		if not is_finite(float(value)):
			return null
		return choices[clampi(int(value), 0, choices.size() - 1)]
	return null


static func _note(log: Array, text: String) -> void:
	if not log.has(text):
		log.append(text)


# obj.effect の1回分（[名前, 項目名, 値, ...]）を、帯に付けるフィルタ効果と同じ形にする。
# 無い効果・空は {}。log を渡すと、断った・読まなかった項目の説明を（同じ文を重ねず）足す。
static func item_of(call: Array, log: Array = []) -> Dictionary:
	var parsed := _parse(call)
	var title := String(parsed.title)
	if title.is_empty() or category(title) == "none" or Filters.kind_for(title, true) != Filters.EFFECT:
		return {}
	var item := {"kind": Filters.EFFECT, "enabled": true}
	Filters.initialize(item, title)
	var rows: Array = Fields.ROWS.get(title, [])
	var renames: Dictionary = OLD_FIELDS.get(title, {})
	for entry: Dictionary in parsed.entries:
		var label := String(entry.label)
		var value: Variant = entry.value
		var key := String(entry.key)
		if key.is_empty():
			if renames.has(label):
				var old := label
				label = String(renames[label])
				if YC_KEYS.has(old):
					_note(log, "%s の「%s」は旧い色の形なので読みません（おおよそ）" % [title, old])
					continue
				if NO_COLOR_KEYS.has(old):
					if _flag(value) == true and item.filter_options.has(label):
						item.filter_options[label] = ""
					continue
			for row: String in rows:
				if Fields.NUMBERS.has(row) and Fields.NUMBERS[row][0] == label:
					key = row
					break
		if not key.is_empty():
			var number: Variant = _number(value)
			if number != null:
				var spec: Array = Fields.NUMBERS[key]
				item.properties[key] = clampf(float(number), float(spec[1]), float(spec[2]))
			continue
		if not item.filter_options.has(label):
			continue
		_apply_option(item, title, label, value, log)
	return item


# 数の項目でない項目（チェック・数・文字）を入れる。
static func _apply_option(item: Dictionary, title: String, label: String, value: Variant, log: Array) -> void:
	var current: Variant = item.filter_options[label]
	if current is bool:
		var flag: Variant = _flag(value)
		if flag != null:
			item.filter_options[label] = flag
	elif current is float or current is int:
		var number: Variant = _number(value)
		if number != null:
			item.filter_options[label] = number
	elif current is String:
		if COLOR_FIELDS.has(label):
			var color: Variant = _color(value)
			if color != null:
				item.filter_options[label] = color
		elif not choices_for(title, label).is_empty():
			var choice: Variant = _choice(value, choices_for(title, label))
			if choice != null:
				item.filter_options[label] = choice
		elif FILE_FIELDS.has(label):
			if value is String:
				var text := String(value).strip_edges()
				var path := Assets.resolve(text) if not text.is_empty() else ""
				if path.is_empty() and not text.is_empty():
					_note(log, "%s の「%s」のファイルは読めません: %s" % [title, label, text])
				item.filter_options[label] = path
		elif TEXT_FIELDS.has(label):
			if value is String:
				item.filter_options[label] = value
			else:
				var number: Variant = _number(value)
				if number != null:
					item.filter_options[label] = str(value)


# 効果を掛けた後の物の大きさ（4.5）。物の画像の範囲に効果の鎖の grown_rect を掛け、中心から遠い側に合わせて
# 上下（左右）同じだけの大きさにする。範囲が無くなったら 0×0。
static func grown_size(item: Dictionary, w: int, h: int) -> Vector2i:
	if item.is_empty():
		return Vector2i(w, h)
	var rect := Rect2(-w / 2.0, -h / 2.0, w, h)
	var rects: Array = chain().grown_rect([item], rect)
	var after: Rect2 = rects[rects.size() - 1]
	if not after.has_area():
		return Vector2i.ZERO
	var half_x := maxf(absf(after.position.x), absf(after.end.x))
	var half_y := maxf(absf(after.position.y), absf(after.end.y))
	return Vector2i(ceili(half_x * 2.0 - ROUND_EPSILON), ceili(half_y * 2.0 - ROUND_EPSILON))


# 効果の段の数（効果の鎖の stage_count。root を含む。#2673 段階4c）。
static func stage_count(item: Dictionary) -> int:
	return int(chain().stage_count(item))


# 時間で動く効果か（効果の鎖が物の時刻を読む）。
static func timed(item: Dictionary) -> bool:
	return TIMED.has(String(item.get("filter_name", "")))


# 動きの効果の1回分（4.4）。「0 の物の値」に1つ分の計算を掛け、変わった分を返す。
# ox・oy・oz・rx・ry・rz は足す量、zoom・alpha・sx・sy は掛ける倍率。
static func pose_change(call: Array, time: float, length: float, seed: int, ox: float, oy: float) -> Dictionary:
	var item := item_of(call)
	var out := {"kind": "pose", "ox": 0.0, "oy": 0.0, "oz": 0.0, "rx": 0.0, "ry": 0.0, "rz": 0.0,
		"zoom": 1.0, "alpha": 1.0, "sx": 1.0, "sy": 1.0}
	if item.is_empty():
		return out
	var pose := {"x": 0.0, "y": 0.0, "z": 0.0, "rotation": 0.0, "rotation_x": 0.0, "rotation_y": 0.0,
		"scale": 1.0, "opacity": 1.0, "aspect": 0.0}
	var title := String(item.get("filter_name", ""))
	var chain_script: Script = chain()
	match title:
		"フェード":
			pose.opacity = alpha().fade(chain_script.number(item, "effect_57_01"), chain_script.number(item, "effect_57_02"), time, length)
		"点滅":
			pose.opacity = alpha().blink(chain_script.number(item, "effect_75_01"), chain_script.number(item, "effect_75_02"),
				chain_script.number(item, "effect_75_03"), chain_script.number(item, "effect_75_04"), time)
		"点滅して登場":
			pose.opacity = alpha().blink_entry(chain_script.number(item, "effect_67_01"), chain_script.number(item, "effect_67_02"),
				bool(chain_script.option(item, "点滅間隔を一定にする")), time, length)
		"座標の拡大縮小(個別オブジェクト)", "座標の回転(個別オブジェクト)":
			# 今の ox・oy（効果でずらした量）を中心の回りに拡大・回転した差。
			var moved := {"x": ox, "y": oy}
			motion()._arrange(item, moved, Vector2.ZERO)
			pose.x = float(moved.x) - ox
			pose.y = float(moved.y) - oy
		_:
			motion()._one("", item, pose, time, length, seed)
	out["ox"] = float(pose.x)
	out["oy"] = float(pose.y)
	out["oz"] = float(pose.z)
	out["rx"] = float(pose.rotation_x)
	out["ry"] = float(pose.rotation_y)
	out["rz"] = float(pose.rotation)
	out["zoom"] = float(pose.scale)
	out["alpha"] = float(pose.opacity)
	var aspect := clampf(float(pose.aspect), -100.0, 100.0) / 100.0
	out["sx"] = 1.0 - maxf(aspect, 0.0)
	out["sy"] = 1.0 + minf(aspect, 0.0)
	return out


# Lua の obj.effect が呼ぶ入口（3.4）。種類と、絵の効果なら掛けた後の大きさ、動きの効果なら obj の値の変わり方を返す。
# call は Lua の表（配列か 1 からの辞書）。数は float で届くので floori する。middle が 0 でなければ途中の effect。
static func lua_effect(call: Variant, w: float, h: float, time: float, length: float, seed: float, ox: float, oy: float, middle: float) -> Dictionary:
	var arguments: Array = Assets._arguments(call)
	var title := title_of(arguments)
	var kind := category(title)
	if kind == "pose":
		return pose_change(arguments, time, length, floori(seed), ox, oy)
	if kind == "copy":
		return {"kind": "copy", "name": title}
	if kind == "picture":
		var item := item_of(arguments)
		if item.is_empty():
			return {"kind": "none", "name": title}
		var grown := grown_size(item, floori(w), floori(h))
		if grown.x > SIDE_LIMIT or grown.y > SIDE_LIMIT:
			return {"kind": "picture", "skip": true, "w": floori(w), "h": floori(h), "name": title}
		# 1回分で重さ（幅×高さ×(1＋段の数)）が上限を超える効果は、途中の effect なら先に断る（前置きは見ない）。
		if middle != 0.0 and int(grown.x) * int(grown.y) * (1 + stage_count(item)) > WEIGHT_LIMIT:
			return {"kind": "picture", "skip": true, "w": floori(w), "h": floori(h), "name": title}
		return {"kind": "picture", "w": grown.x, "h": grown.y, "name": title}
	return {"kind": "none", "name": title}
