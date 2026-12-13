# マップギミックの台本の「トラックの型」の定義（エディター用）。
# トラックの種類ごとに、名前・色・新しく作るときの中身・時間の幅・左の欄に出す設定の項目を決める。
# 種類を増やすときは、ここに足し、計算（gimmick_runner.gd）か見た目（gimmick_view.gd）に動きを書く。
extends RefCounted

# [種類, 名前, 色, 説明]
const TYPES := [
	["rain", "雨", "#7fb2ff", "雨の強さ（0〜1）をキーフレームで変える"],
	["screen", "画面の色", "#b8a0ff", "画面の暗さと色合い"],
	["lightning", "雷", "#fff27a", "雷が落ちる時刻（◆）"],
	["sound_each_lightning", "雷鳴", "#e8d870", "雷のたびに鳴らす音（時間なし）"],
	["sound", "音", "#7fe0c0", "効果音。鳴らし始めと音量の変化"],
	["shake", "画面の揺れ", "#ff9f7f", "揺れの大きさ（ピクセル）"],
	["flood", "氾濫", "#4fa3ff", "水位が上がり、つながった低い土地が水につかる（計算に効く）"],
	["terrain", "地形の変化", "#c49a6c", "土砂崩れなど。変化後の形を描いて作る（計算に効く）"],
	["particles", "粒子", "#d8c8a8", "土煙・かけらなど。範囲の地面から出す"],
	["sprite", "コマ送りの絵", "#e0a0d0", "転がる岩など。道筋に沿って動かす"],
	["object_change", "物・足場の差し替え", "#e9bc7e", "指定した時刻に物を別の素材へ変える"],
	["hazard", "当たり判定", "#ff5f5f", "中にいるユニットにダメージ・押し流し（計算に効く）"],
	["cutscene", "戦略演出", "#e4a5fb", "戦略イベントで作った演出をここで再生する"],
	["person_march", "人材の部隊を移動", "#a1dcac", "指定時刻に、戦闘中の人材の部隊へ区域の中央に移動する命令を出す"],
	["defeated_skill", "戦闘不能地点から発技", "#dca9f5", "倒れた本人の位置から技を使う。空欄では倒れた地点に設置。台本の開始条件に戦闘不能を指定できる"],
	["person_skill_area", "区域を狙って技を使う", "#ffaf8c", "区域の中央が照準。設置・範囲・光線・貫通弾・反射弾を使える"],
	["person_skill", "人材の技を使う", "#efa0a2", "指定した人材に向けて作品の技を使う。技IDが空なら術者に割り当てた技。射程・再使用待ち・発動条件が有効"],
	["deadline_change", "戦闘の残り時間を変更", "#ffe29a", "正の秒数で延長、負の秒数で短縮。残りが尽きると防衛側が勝利"],
	["person_arrival", "予備隊を登場させる", "#7edac8", "編成に含む人材を予備隊にし、指定時刻に区域へ登場させる"],
	["battle_finish", "戦闘の勝敗を決める", "#f7d981", "台本の指定時刻に戦闘を終える。攻め側と守り側のどちらが勝つかを選ぶ"],
	["person_withdraw", "人材の部隊を撤退させる", "#a9cbe4", "指定時刻に、人材の部隊の生存者が戦場を離れる。本人が倒れていても後任の隊長と残った兵は帰還する"],
	["person_follow", "人材の部隊を追従させる", "#98cdb5", "指定した部隊が味方または敵の人材本人を追う。プレイヤーや台本が別の移動を命じたとき、または追従先の本人が倒れるか撤退したときに追従を終える"],
	["person_release", "部隊の追従を解除する", "#c3cdb5", "指定した部隊の追従を終え、通常の行動に戻す"],
	["person_hold", "部隊の待機・解除", "#c3cdb5", "待機を始めると現在の移動を取り消し、自動進軍を止める。待機中も手動命令や近くの敵への応戦はできる。解除すると自動進軍を再び許可する"],
	["person_control", "部隊の操作権", "#c9b5df", "人材IDで出撃時の部隊を指定し、プレイヤーの移動・攻撃命令を禁止または許可する。すでに出した命令は続き、台本やAIからも命令できる。隊長が交代しても同じ部隊に適用する"],
]
const EASES := ["linear", "in", "out", "inout", "step"]
const EASE_NAMES := ["一定", "ゆっくり始まる", "ゆっくり終わる", "両方ゆっくり", "急に変わる"]


static func info(type: String) -> Array:
	for t in TYPES:
		if t[0] == type:
			return t
	return [type, type, "#aaaaaa", ""]


static func type_name(type: String) -> String:
	return info(type)[1]


static func color(type: String) -> Color:
	return Color(info(type)[2])


# 時間 t に新しく作るトラック
static func make(type: String, t: float, map) -> Dictionary:
	var cx: int = map.width / 2
	var cy: int = map.height / 2
	var area := [[cx - 5, cy - 5], [cx + 5, cy + 5]]
	match type:
		"rain": return {"type": type, "keys": [[t, 0, "in"], [t + 4, 1, "linear"], [t + 20, 1, "out"], [t + 26, 0]]}
		"screen": return {"type": type, "darken": [[t, 0, "inout"], [t + 4, 0.35, "linear"], [t + 20, 0.35, "inout"], [t + 26, 0]], "tint": [[t, "#ffffff", "inout"], [t + 4, "#b8c8e8"]]}
		"lightning": return {"type": type, "at": [t, t + 6]}
		"sound_each_lightning": return {"type": type, "sound": "thunder", "delay": 0.6, "volume": -2}
		"sound": return {"type": type, "at": t, "sound": "rain_loop", "loop": true, "volume": [[t, -30, "out"], [t + 3, -8]]}
		"shake": return {"type": type, "keys": [[t, 0, "out"], [t + 0.5, 5, "in"], [t + 3, 0]]}
		"flood": return {"type": type, "t0": t, "t1": t + 15, "ease": "inout", "area": [[0, 0], [map.width - 1, map.height - 1]], "rise": 2, "terrain": "shallow", "splash": true}
		"terrain": return {"type": type, "t0": t, "duration": 2.0, "ease": "in", "cells": []}
		"particles": return {"type": type, "preset": "dust", "t0": t, "t1": t + 4, "area": area, "rate": [[t, 0, "out"], [t + 0.8, 1, "linear"], [t + 3, 1, "in"], [t + 4, 0]]}
		"sprite": return {"type": type, "anim": "boulder", "fps": 14, "playback": "loop", "appearance": {"bounce": 3.0}, "paths": [[[t, cx - 4, cy], [t + 2, cx + 4, cy]]]}
		"object_change": return {"type": type, "at": t, "object": "", "area": "", "from": "", "to": ""}
		"cutscene": return {"type": type, "at": t, "shot": {}}
		"defeated_skill": return {"type": type, "at": t, "person": "", "skill": "", "target": "", "area": ""}
		"person_skill": return {"type": type, "at": t, "person": "", "target": "", "skill": "", "all_members": false}
		"person_skill_area": return {"type": type, "at": t, "person": "", "area": "", "skill": "", "all_members": false}
		"deadline_change": return {"type": type, "at": t, "seconds": 30}
		"battle_finish": return {"type": type, "at": t, "side": "attack"}
		"person_withdraw": return {"type": type, "at": t, "person": ""}
		"person_follow": return {"type": type, "at": t, "person": "", "target": ""}
		"person_release": return {"type": type, "at": t, "person": ""}
		"person_hold": return {"type": type, "at": t, "person": "", "hold": true}
		"person_control": return {"type": type, "at": t, "person": "", "allow": false}
		"person_march", "person_arrival": return {"type": type, "at": t, "person": "", "area": ""}
		"hazard": return {"type": type, "t0": t, "t1": t + 3, "shape": "rect", "rect": area, "dps": 20, "push": [0, 0]}
	return {"type": type}


# キーフレームの並びを持つ項目の名前
static func key_lists(tr: Dictionary) -> Array:
	var out: Array = []
	for k in ["keys", "darken", "tint", "volume", "rate"]:
		if tr.has(k) and tr[k] is Array:
			out.append(k)
	return out


# 時刻欄の下に出す説明（#1166）。入力前に丸める単位を示し、確定した値が実際に使われる秒を示す。
# 刻みで判定する欄（tick_rate が 1 以上）は、戦闘の何刻み目に当たるかも示す。値や丸め方は変えない。
static func time_step_note(seconds: float, step: float, tick_rate := 0) -> String:
	var unit := "1/%d秒（戦闘の1刻み）" % tick_rate if tick_rate > 0 else "%s秒" % seconds_text(step)
	var used := "%s秒" % seconds_text(seconds)
	if tick_rate > 0:
		used += "（%d刻み目）" % roundi(seconds * tick_rate)
	return "%sごとに丸めます。使われる時刻：%s" % [unit, used]


# 秒を小数4桁までで短く書く（整数でも「1.0」のように小数点を付ける）。
static func seconds_text(seconds: float) -> String:
	var text := String.num(seconds, 4)
	return text if text.contains(".") else text + ".0"


# 当たり判定は終わりのコマを含まない。戦闘側の刻みと同じ範囲を下見に出す。
static func hazard_active_at(track: Dictionary, tick: int, rate: int) -> bool:
	return tick >= roundi(float(track.get("t0", 0.0)) * rate) and tick < roundi(float(track.get("t1", 0.0)) * rate)


# 流れの当たり判定（#817）の道筋を、マスの中心の点（マス単位）にする。戦闘側（gimmick_runner）と同じ。
static func flow_points(track: Dictionary) -> PackedVector2Array:
	var out := PackedVector2Array()
	var path: Variant = track.get("path", [])
	if path is Array:
		for p: Variant in path:
			if p is Array and p.size() >= 2:
				out.append(Vector2(float(p[0]) + 0.5, float(p[1]) + 0.5))
	return out


# 流れの道筋の点（[[横, 縦], ...]）と、欄に書く文字「横,縦 横,縦」の相互の変換。読めない組は飛ばす。
static func points_text(points: Variant) -> String:
	var parts := PackedStringArray()
	if points is Array:
		for p: Variant in points:
			if p is Array and p.size() >= 2:
				parts.append("%s,%s" % [_num_text(float(p[0])), _num_text(float(p[1]))])
	return " ".join(parts)


static func parse_points(text: String) -> Array:
	var out: Array = []
	for part in text.replace("、", " ").replace("，", ",").split(" ", false):
		var xy := part.split(",")
		if xy.size() == 2 and xy[0].is_valid_float() and xy[1].is_valid_float():
			out.append([_num_value(float(xy[0])), _num_value(float(xy[1]))])
	return out


static func _num_text(v: float) -> String:
	return str(int(v)) if v == floorf(v) else str(v)


static func _num_value(v: float) -> Variant:
	return int(v) if v == floorf(v) else v


# 流れの前線の位置（下見で描く）。始まる前・道筋が無いときは Vector2(-1, -1)、前線の速さ 0 以下なら終点。
static func flow_front(track: Dictionary, tick: int, rate: int) -> Vector2:
	var pts := flow_points(track)
	var t0 := roundi(float(track.get("t0", 0.0)) * rate)
	if pts.size() < 2 or tick < t0:
		return Vector2(-1, -1)
	var speed := float(track.get("front_speed", 0.0))
	var left := INF if speed <= 0.0 else speed * float(tick - t0) / float(rate)
	for i in pts.size() - 1:
		var length := pts[i].distance_to(pts[i + 1])
		if left <= length:
			return pts[i].lerp(pts[i + 1], left / length) if length > 0.0 else pts[i]
		left -= length
	return pts[pts.size() - 1]


# 棒として描く時間の幅（無ければ Vector2(-1, -1)）
static func span(tr: Dictionary) -> Vector2:
	match String(tr["type"]):
		"flood", "particles", "hazard":
			return Vector2(float(tr["t0"]), float(tr["t1"]))
		"cutscene":
			var start := float(tr.get("at", 0.0))
			var shot: Variant = tr.get("shot")
			var duration: float = float(shot.get("duration", 0.0)) if shot is Dictionary else 0.0
			return Vector2(start, start + duration)
		"terrain":
			var md := 0.0
			for c in tr.get("cells", []):
				if c.size() > 4:
					md = maxf(md, float(c[4]))
			return Vector2(float(tr["t0"]), float(tr["t0"]) + float(tr["duration"]) + md)
		"sound":
			var e := float(tr["at"]) + 2.0
			for k in tr.get("volume", []):
				e = maxf(e, float(k[0]))
			return Vector2(float(tr["at"]), e)
		"sprite":
			var a := INF
			var b := -INF
			for path in tr.get("paths", []):
				for p in path:
					a = minf(a, float(p[0]))
					b = maxf(b, float(p[0]))
			return Vector2(a, b) if a < INF else Vector2(-1, -1)
		"rain", "shake", "screen":
			var ks: Array = tr.get("keys", tr.get("darken", []))
			if ks.size() > 0:
				return Vector2(float(ks[0][0]), float(ks[ks.size() - 1][0]))
	return Vector2(-1, -1)


# ◆ で描く時刻（ドラッグで動かせる）。[項目の名前, 番号, 時刻] の並び
static func marks(tr: Dictionary) -> Array:
	var out: Array = []
	if tr["type"] == "object_change":
		return [["object_change_at", 0, float(tr.get("at", 0.0))]]
	if tr["type"] == "deadline_change":
		return [["deadline_change_at", 0, float(tr.get("at", 0.0))]]
	if tr["type"] == "battle_finish":
		return [["battle_finish_at", 0, float(tr.get("at", 0.0))]]
	if tr["type"] in ["person_march", "person_arrival", "person_skill", "person_skill_area", "defeated_skill", "person_withdraw", "person_follow", "person_release", "person_hold", "person_control"]:
		return [["person_march_at", 0, float(tr.get("at", 0.0))]]
	if tr["type"] == "lightning":
		for i in tr["at"].size():
			out.append(["at", i, float(tr["at"][i])])
		return out
	for k in key_lists(tr):
		if k == "tint":
			continue
		for i in tr[k].size():
			out.append([k, i, float(tr[k][i][0])])
	return out


static func set_mark_time(tr: Dictionary, list: String, i: int, t: float) -> void:
	t = maxf(0.0, snappedf(t, 0.1))
	if list in ["object_change_at", "person_march_at", "deadline_change_at", "battle_finish_at"]:
		tr["at"] = t
		return
	if list == "at":
		tr["at"][i] = t
		return
	tr[list][i][0] = t
	tr[list].sort_custom(func(a, b): return float(a[0]) < float(b[0]))


# トラック全体の時間をずらす
static func shift(tr: Dictionary, dt: float, rate := 30) -> void:
	if tr.type == "hazard":
		var start_tick := roundi(float(tr.t0) * rate)
		var length := maxi(1, roundi(float(tr.t1) * rate) - start_tick)
		var next := maxi(0, start_tick + roundi(dt * rate))
		tr.t0 = float(next) / rate
		tr.t1 = float(next + length) / rate
		return
	for k in ["t0", "t1", "at"]:
		if tr.has(k) and not (tr[k] is Array):
			tr[k] = maxf(0.0, snappedf(float(tr[k]) + dt, 0.1))
	if tr.get("at") is Array:
		for i in tr["at"].size():
			tr["at"][i] = maxf(0.0, snappedf(float(tr["at"][i]) + dt, 0.1))
	for k in key_lists(tr):
		for key in tr[k]:
			key[0] = maxf(0.0, snappedf(float(key[0]) + dt, 0.1))
	if tr["type"] == "sprite":
		for path in tr["paths"]:
			for p in path:
				p[0] = maxf(0.0, snappedf(float(p[0]) + dt, 0.1))


# 棒の終わりを動かす（長さを変える）
static func set_end(tr: Dictionary, t1: float, rate := 30) -> void:
	match String(tr["type"]):
		"hazard":
			tr.t1 = float(maxi(roundi(float(tr.t0) * rate) + 1, roundi(t1 * rate))) / rate
		"flood", "particles":
			tr["t1"] = maxf(float(tr["t0"]) + 0.1, snappedf(t1, 0.1))
		"terrain":
			var md := span(tr).y - float(tr["t0"]) - float(tr["duration"])
			tr["duration"] = maxf(0.1, snappedf(t1 - float(tr["t0"]) - md, 0.1))


# 左の欄に出す設定の項目
#   kind：number（数）/ text（文字）/ choice（選ぶ）/ bool（はい・いいえ）/ rect（地図の四角）/ keys（キーフレーム）/ times（時刻の並び）/ vec2（2つの数）
#         / points（マスの点の並び。流れの道筋）。当たり判定の "flow" が true の欄は形が流れのときだけ、false の欄は流れ以外のときだけ出す
static func fields(type: String) -> Array:
	match type:
		"cutscene":
			return [{"key": "at", "label": "始める時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1}]
		"defeated_skill":
			return [{"key": "at", "label": "技を使う時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "person", "label": "倒れた人材ID", "kind": "text"},
				{"key": "skill", "label": "作品の技ID（空欄で装備中の技）", "kind": "text"},
				{"key": "target", "label": "狙う人材ID（空欄で区域）", "kind": "text"},
				{"key": "area", "label": "狙う区域（なしで倒れた地点）", "kind": "choice", "choices": "named_areas"}]
		"person_skill_area":
			return [{"key": "at", "label": "技を使う時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "person", "label": "技を使う人材ID", "kind": "text"},
			{"key": "skill", "label": "作品の技ID（空欄で装備中の技）", "kind": "text"},
				{"key": "area", "label": "狙う区域", "kind": "choice", "choices": "named_areas"},
				{"key": "all_members", "label": "生存している部隊員も技を使う", "kind": "bool"}]
		"person_skill":
			return [{"key": "at", "label": "技を使う時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "person", "label": "技を使う人材ID", "kind": "text"},
			{"key": "skill", "label": "作品の技ID（空欄で装備中の技）", "kind": "text"},
				{"key": "target", "label": "狙う人材ID", "kind": "text"},
				{"key": "all_members", "label": "生存している部隊員も技を使う", "kind": "bool"}]
		"deadline_change":
			return [{"key": "at", "label": "変更する時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "seconds", "label": "残り時間の増減（秒）", "kind": "number", "min": -3600, "max": 3600, "step": 1}]
		"battle_finish":
			return [{"key": "at", "label": "勝敗を決める時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "side", "label": "勝つ側", "kind": "choice", "choices": "battle_sides"}]
		"person_withdraw":
			return [{"key": "at", "label": "撤退する時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "person", "label": "撤退する部隊の人材ID", "kind": "text"}]
		"person_follow":
			return [{"key": "at", "label": "追従を始める時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "person", "label": "追従する部隊の人材ID", "kind": "text"},
				{"key": "target", "label": "追従先の人材ID（味方・敵）", "kind": "text"}]
		"person_release":
			return [{"key": "at", "label": "追従を終える時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "person", "label": "追従を解除する部隊の人材ID", "kind": "text"}]
		"person_hold":
			return [{"key": "at", "label": "待機・解除の時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "person", "label": "部隊を率いる人材ID", "kind": "text"},
				{"key": "hold", "label": "自動進軍を止める（外すと解除）", "kind": "bool"}]
		"person_control":
			return [{"key": "at", "label": "操作権を切り替える時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "person", "label": "出撃時の隊長の人材ID", "kind": "text"},
				{"key": "allow", "label": "プレイヤー操作を許可", "kind": "bool"}]
		"person_march", "person_arrival":
			return [{"key": "at", "label": "時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "person", "label": "人材ID", "kind": "text"},
				{"key": "area", "label": "行き先の区域", "kind": "choice", "choices": "named_areas"}]
		"rain":
			return [{"key": "keys", "label": "雨の強さ", "kind": "keys", "min": 0, "max": 1, "step": 0.05}]
		"screen":
			return [{"key": "darken", "label": "暗さ（0〜1）", "kind": "keys", "min": 0, "max": 1, "step": 0.02},
				{"key": "tint", "label": "色合い", "kind": "keys", "color": true}]
		"lightning":
			return [{"key": "at", "label": "雷の時刻（秒）", "kind": "times"}]
		"sound_each_lightning":
			return [{"key": "sound", "label": "音", "kind": "choice", "choices": "sounds"},
				{"key": "delay", "label": "光ってから鳴るまで（秒）", "kind": "number", "min": 0, "max": 5, "step": 0.1},
				{"key": "volume", "label": "音量（dB）", "kind": "number", "min": -60, "max": 12, "step": 1}]
		"sound":
			return [{"key": "sound", "label": "音", "kind": "choice", "choices": "sounds"},
				{"key": "at", "label": "鳴らし始め（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "loop", "label": "くり返す", "kind": "bool"},
				{"key": "volume", "label": "音量（dB）", "kind": "keys", "min": -60, "max": 12, "step": 1}]
		"shake":
			return [{"key": "keys", "label": "揺れの大きさ（ピクセル）", "kind": "keys", "min": 0, "max": 30, "step": 0.5}]
		"flood":
			return [{"key": "t0", "label": "始まり（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "t1", "label": "終わり（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "ease", "label": "水位の上がり方", "kind": "choice", "choices": "eases"},
				{"key": "rise", "label": "上がる段数（高さ）", "kind": "number", "min": 1, "max": 30, "step": 1},
				{"key": "terrain", "label": "つかった所の地形", "kind": "choice", "choices": "terrains"},
				{"key": "area", "label": "広がってよい範囲", "kind": "rect"},
				{"key": "splash", "label": "しぶきを出す", "kind": "bool"}]
		"terrain":
			return [{"key": "t0", "label": "始まり（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "duration", "label": "1マスが変わりきる時間（秒）", "kind": "number", "min": 0.1, "max": 60, "step": 0.1},
				{"key": "ease", "label": "変わり方", "kind": "choice", "choices": "eases"},
				{"key": "cells", "label": "変わるマス", "kind": "cells"}]
		"particles":
			return [{"key": "preset", "label": "種類", "kind": "choice", "choices": "presets"},
				{"key": "t0", "label": "始まり（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "t1", "label": "終わり（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.1},
				{"key": "area", "label": "出す範囲", "kind": "rect"},
				{"key": "rate", "label": "出す量（0〜1）", "kind": "keys", "min": 0, "max": 1, "step": 0.05}]
		"sprite":
			return [{"key": "anim", "label": "絵", "kind": "choice", "choices": "anims"},
				{"key": "fps", "label": "1秒のコマ数", "kind": "number", "min": 1, "max": 60, "step": 1},
				{"key": "paths", "label": "道筋", "kind": "paths"}]
		"object_change":
			return [{"key": "at", "label": "差し替える時刻（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.05},
				{"key": "object", "label": "名前付きの物（個別に変える場合）", "kind": "choice", "choices": "named_objects"},
				{"key": "area", "label": "区域（物の指定が空のとき）", "kind": "choice", "choices": "named_areas"},
				{"key": "from", "label": "変更前の素材で絞る", "kind": "choice", "choices": "object_materials"},
				{"key": "to", "label": "変更後の素材", "kind": "choice", "choices": "object_materials"},
				{"key": "result_signal", "label": "差し替え成功時に章へ返す合図", "kind": "result_signal"}]
		"hazard":
			return [{"key": "t0", "label": "始まり（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.0333333333333333},
				{"key": "t1", "label": "終わり（秒）", "kind": "number", "min": 0, "max": 9999, "step": 0.0333333333333333},
				{"key": "shape", "label": "形", "kind": "choice", "choices": "hazard_shapes", "rebuild": true},
				{"key": "rect", "label": "範囲", "kind": "rect", "flow": false},
				{"key": "path", "label": "流れの道筋（マスの番号「横,縦」を空白で区切る）", "kind": "points", "flow": true},
				{"key": "front_speed", "label": "前線の速さ（マス/秒、0 で道筋全体が最初から）", "kind": "number", "min": 0,
					"max": 60, "step": 0.1, "flow": true},
				{"key": "width", "label": "流れの幅（マス）", "kind": "number", "min": 0.5, "max": 30, "step": 0.5,
					"default": 1, "flow": true},
				{"key": "strength", "label": "押し流す強さ（マス/秒、道筋の向きに押す）", "kind": "number", "min": 0, "max": 30,
					"step": 0.1, "flow": true},
				{"key": "tail", "label": "前線が通ってから当たる秒数（0 で終わりまで）", "kind": "number", "min": 0, "max": 9999,
					"step": 0.1, "flow": true},
				{"key": "dps", "label": "1秒あたりのダメージ", "kind": "number", "min": 0, "max": 9999, "step": 1},
				{"key": "push", "label": "押し流す向き（マス/秒）", "kind": "vec2", "flow": false},
				{"key": "sweep", "label": "中にいる間の歩き（流され方）", "kind": "choice", "choices": "sweep_modes"},
				{"key": "walk_scale", "label": "歩きが弱まるときの倍率（0〜1）", "kind": "number", "min": 0, "max": 1, "step": 0.05,
					"default": 0.3},
				{"key": "hit_fly", "label": "飛んでいるユニットにも当たる", "kind": "bool"}]
	return []


static func choices(name: String, editor) -> Array:
	match name:
		"battle_sides":
			return [["attack", "攻め側の勝ち"], ["defend", "守り側の勝ち"]]
		"eases":
			var out: Array = []
			for i in EASES.size():
				out.append([EASES[i], EASE_NAMES[i]])
			return out
		"named_areas":
			var out: Array = [["", "なし"]]
			var names: Array = editor.map.areas.keys()
			names.sort()
			for label in names:
				out.append([label, label])
			return out
		"named_objects":
			var out: Array = [["", "なし"]]
			for instance: Dictionary in editor.map.objects:
				var label := String(instance.get("event_name", ""))
				if not label.is_empty():
					out.append([label, label])
			return out
		"object_materials":
			var out: Array = [["", "指定なし"]]
			var ids: Array = editor.map.object_defs.keys()
			ids.sort()
			for id in ids:
				out.append([id, String(editor.map.object_defs[id].get("name", id))])
			return out
		"terrains":
			var out: Array = []
			for id in editor.terrain_ids():
				out.append([id, String(editor.data["terrains"][id].get("name", id))])
			return out
		"presets":
			return [["dust", "土煙"], ["debris", "土砂のかけら"]]
		"hazard_shapes":   # 流れ（#817）は道筋に沿って前線が進む。円の中心と半径はデータで書く
			return [["rect", "四角"], ["flow", "流れ（道筋に沿って前線が進む）"], ["circle", "円（中心と半径はデータで）"]]
		"sweep_modes":   # 当たり判定の中にいる間の自分の歩き（#818）。欄が無ければ "none"
			return [["none", "押されながら歩ける（今まで通り）"], ["weaken", "歩きが弱まる（倍率をかける）"],
				["carry", "流される（自分で歩けない）"]]
		"anims":
			var out: Array = []
			var anims: Dictionary = preload("res://scripts/library.gd").load_anims()
			for id in anims:
				out.append([id, "%s（%s）" % [String(anims[id].get("name", id)), anims[id].get("world", "")]])
			if out.is_empty():
				out.append(["boulder", "転がる岩"])
			return out
		"sounds":
			var out: Array = []
			var snd: Dictionary = preload("res://scripts/library.gd").sound_paths()
			for id in snd:
				out.append([id, id])
			return out
	return []
