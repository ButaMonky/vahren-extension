# 物の絵が戦闘の描き方で崩れそうな所の検査（object_render_check.gd）：並べ方の数・埋まる・浮く・はみ出す・遮蔽の余裕・子の位置・明かり。
extends SceneTree

const RenderCheck := preload("res://scripts/object_render_check.gd")

var passed := 0
var failed := 0


func _initialize() -> void:
	# 1 マス、足元が絵の下の真ん中：手前の角は足元の 8 画素下（ひし形の下の角）
	var one := {"cells": [[0, 0]], "foot": [16, 40], "anchor": [0.5, 0.5]}
	var g := RenderCheck.geometry(one)
	_check(is_equal_approx(float(g.front), 48.0) and is_equal_approx(float(g.left), 0.0) and is_equal_approx(float(g.right), 32.0), "1 マスの手前の角と左右の端 %s" % str(g))
	_check(is_equal_approx(float(g.margin), 1.05), "1 マスの遮蔽の余裕（battle_view と同じ式）")
	var big := {"cells": [], "foot": [64, 80], "anchor": [0.5, 0.5]}
	for y in 4:
		for x in 4: (big.cells as Array).append([x, y])
	_check(_has(RenderCheck.problems(big), "遮蔽の余裕"), "4×4 は遮蔽の余裕が上限を超える")
	big["passable"] = true
	_check(not _has(RenderCheck.problems(big), "遮蔽の余裕"), "通れる物は前後の欠けに当たらないので知らせない")
	# 絵：下の端が足元より 30 画素下に出る → 埋まる
	var img := Image.create_empty(32, 80, false, Image.FORMAT_RGBA8)
	img.fill_rect(Rect2i(4, 10, 24, 70), Color.RED)
	_check(_has(RenderCheck.problems({"cells": [[0, 0]], "foot": [16, 40]}, img), "埋まって"), "絵の下が手前の角より下に出ると「埋まる」")
	_check(RenderCheck.problems({"cells": [[0, 0]], "foot": [16, 76]}, img).is_empty(), "足元が絵の下の近くなら知らせない")
	var short := Image.create_empty(32, 80, false, Image.FORMAT_RGBA8)
	short.fill_rect(Rect2i(4, 10, 24, 40), Color.RED)
	_check(_has(RenderCheck.problems({"cells": [[0, 0]], "foot": [16, 76]}, short), "浮いて"), "絵の下が足元より上で終わると「浮く」")
	_check(not _has(RenderCheck.problems({"cells": [[0, 0]], "foot": [16, 76], "lift": 20}, short), "浮いて"), "浮かせる物は知らせない")
	var wide := Image.create_empty(120, 40, false, Image.FORMAT_RGBA8)
	wide.fill_rect(Rect2i(0, 0, 120, 40), Color.RED)
	_check(_has(RenderCheck.problems({"cells": [[0, 0]], "foot": [60, 36]}, wide), "はみ出して"), "1 マスに横 120 画素の絵ははみ出す")
	var spare := Image.create_empty(128, 128, false, Image.FORMAT_RGBA8)
	spare.fill_rect(Rect2i(48, 80, 32, 40), Color.RED)
	_check(_has(RenderCheck.problems({"cells": [[0, 0]], "foot": [64, 118]}, spare), "透明な余白"), "大きな透明の余白")
	_check(_has(RenderCheck.problems({"cells": [[0, 0]], "foot": [16, 76], "light": {"height": 200}}, img), "明かりの高さ"), "明かりが絵の上の外")
	_check(_has(RenderCheck.problems({"cells": [[0, 0]], "children": [{"effect": "smoke", "dx": 4.0}]}), "子 1"), "子が親から離れている")
	_check(RenderCheck.problems({"decal": true, "cells": [[0, 0], [5, 5]]}).is_empty(), "地面に描く物は調べない")
	# 直し方：patch を入れて検査し直すと、その知らせが消える
	for case in [[{"cells": [[0, 0]], "foot": [16, 40]}, img, "埋まって"], [{"cells": [[0, 0]], "foot": [16, 76]}, short, "浮いて"],
			[{"cells": [[0, 0]], "foot": [16, 76], "light": {"height": 200, "radius": 3}}, img, "明かりの高さ"]]:
		var p: Dictionary = _find(RenderCheck.problems(case[0], case[1]), case[2])
		_check(p.has("how") and p.has("patch"), "「%s」に直し方と直す値がある" % case[2])
		var fixed: Dictionary = (case[0] as Dictionary).duplicate(true)
		fixed.merge(p.get("patch", {}), true)
		var after := RenderCheck.problems(fixed, case[1])
		_check(not _has(after, case[2]) and not _has(after, "埋まって") and not _has(after, "浮いて"), "「%s」は直すと消える %s" % [case[2], str(p.get("patch"))])
	_check(String(_find(RenderCheck.problems({"cells": [[0, 0]], "foot": [64, 118]}, spare), "透明な余白").get("action", "")) == "trim", "透明な余白は「余白を切る」で直す")
	_check(_find(RenderCheck.problems(big.merged({"passable": false}, true)), "遮蔽の余裕").has("how"), "遮蔽の余裕には分け方の案（自動では直さない）")
	# 素材台帳の共通の物は、知らせがあっても少ない（既存の素材を壊していない目安）
	var lib: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://library/共通/library.json"))
	var warns := 0
	for id: String in lib.objects:
		for p: Dictionary in RenderCheck.problems(lib.objects[id]):
			if p.level == "warn": warns += 1
	_check(warns <= 2, "共通の物の、絵を使わない調べの警告は少ない（%d）" % warns)
	print("物の表示の検査 成功 %d、失敗 %d" % [passed, failed])
	quit(int(failed > 0))


func _find(list: Array, word: String) -> Dictionary:
	for p: Dictionary in list:
		if String(p.text).contains(word): return p
	return {}


func _has(list: Array, word: String) -> bool:
	return list.any(func(p: Dictionary) -> bool: return String(p.text).contains(word))


func _check(ok: bool, label: String) -> void:
	if ok: passed += 1
	else: failed += 1
	print("OK " if ok else "NG ", label)
