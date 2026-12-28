# 物の絵が戦闘の描き方で崩れそうな所を、素材の定義と絵だけから見つける（表示の不具合の下調べ）。
#   battle_view.gd の並べ方（足元・占めるマス・遮蔽の余裕）と同じ計算で、次を調べる。
#   ・遮蔽の余裕が描画の上限 4 を超える大きな物（手前の角の近くで、木やユニットとの前後が崩れやすい）
#   ・絵の下の端が占めるマスの手前の角より下に出る（地面に埋まって見える）・足元の点より上で終わる（浮いて見える）
#   ・絵が占めるマスより横に大きくはみ出す（横の物との前後が崩れやすい）
#   ・透明な余白が大きい（重い・下見で位置が分かりにくい）
#   ・子の物が占めるマスから大きく外れる、明かりの高さが絵の外
# どれも「崩れやすい」の知らせで、本当に崩れるかは試しの戦場で確かめる。描画本体の不具合は #3032 で扱う。
extends RefCounted

const CELL_W := 32.0   # 1 マスの画面の幅（ひし形）
const CELL_H := 16.0
const MARGIN_LIMIT := 4.0   # sprite_batch.gdshader の遮蔽の余裕の上限（info.a * 4）


# 物の並べ方の数（画素は絵の中の座標）。foot：足元の点、front：占めるマスの手前の角の縦の位置、
# left・right：占めるマスの左右の端、margin：遮蔽の余裕（battle_view.gd の _add_statics と同じ式）
static func geometry(def: Dictionary) -> Dictionary:
	var foot := Vector2.ZERO
	if def.get("foot") is Array and (def.foot as Array).size() >= 2: foot = Vector2(float(def.foot[0]), float(def.foot[1]))
	var an: Array = def.get("anchor", [0.5, 0.5]) if def.get("anchor") is Array else [0.5, 0.5]
	var ax := float(an[0])
	var ay := float(an[1])
	var mx := 0
	var my := 0
	var lo_x := INF
	var hi_x := -INF
	var hi_y := -INF
	for c in def.get("cells", [[0, 0]]):
		if not c is Array or (c as Array).size() < 2: continue
		var cx := float(c[0]) - ax
		var cy := float(c[1]) - ay
		mx = maxi(mx, int(c[0]))
		my = maxi(my, int(c[1]))
		# ひし形の四つの角（マスの左上・右上・右下・左下）を画面へ
		for k in [Vector2(cx, cy), Vector2(cx + 1, cy), Vector2(cx + 1, cy + 1), Vector2(cx, cy + 1)]:
			var sx: float = (k.x - k.y) * CELL_W * 0.5
			var sy: float = (k.x + k.y) * CELL_H * 0.5
			lo_x = minf(lo_x, sx)
			hi_x = maxf(hi_x, sx)
			hi_y = maxf(hi_y, sy)
	var margin := (mx + 1 - ax) + (my + 1 - ay) + 0.05
	if bool(def.get("walkable", false)): margin += 0.9
	return {"foot": foot, "front": foot.y + hi_y, "left": foot.x + lo_x, "right": foot.x + hi_x, "margin": margin}


# 知らせの一覧 [{"level", "text"}]。img が無ければ、絵を使わない調べだけ
static func problems(def: Dictionary, img: Image = null) -> Array:
	var out: Array = []
	if bool(def.get("decal", false)): return out
	var g := geometry(def)
	if float(g.margin) > MARGIN_LIMIT + 0.01 and not bool(def.get("passable", false)):
		out.append(_p("warn", "占めるマスが大きく、遮蔽の余裕 %.1f が描画の上限 4 を超えます。手前の角の近くで、木やユニットとの前後が崩れることがあります（描画本体で対応中 #3032）" % float(g.margin)))
	if img != null and not img.is_empty() and def.has("foot"):
		var used := img.get_used_rect()
		if used.has_area():
			var bottom := float(used.end.y)
			if bottom > float(g.front) + 6.0 and not bool(def.get("above", false)):
				out.append(_p("warn", "絵の下の端が、占めるマスの手前の角より %d 画素下に出ています。地面に埋まって見えます（足元の点か占めるマスを確かめてください）" % int(bottom - float(g.front))))
			elif bottom < (g.foot as Vector2).y - 6.0 and float(def.get("lift", 0)) <= 0.0:
				out.append(_p("warn", "絵の下の端が足元の点より %d 画素上で終わっています。浮いて見えます" % int((g.foot as Vector2).y - bottom)))
			var over_l := float(g.left) - float(used.position.x)
			var over_r := float(used.end.x) - float(g.right)
			var over := maxf(over_l, over_r)
			if over > 20.0:
				out.append(_p("info", "絵が占めるマスより横に %d 画素はみ出しています。横に並べた物やユニットとの前後が崩れやすいので、試しの戦場で確かめてください" % int(over)))
			var area := float(img.get_width() * img.get_height())
			if area >= 64.0 * 64.0 and float(used.get_area()) < area * 0.5:
				out.append(_p("info", "絵の半分以上が透明な余白です（絵の道具の「余白を詰める」で軽くなります）"))
			var light: Variant = def.get("light")
			if light is Dictionary and (light as Dictionary).has("height"):
				var ly: float = (g.foot as Vector2).y - float(light.height)
				if ly < float(used.position.y) - 8.0 or ly > float(used.end.y) + 8.0:
					out.append(_p("info", "明かりの高さが絵の外（%d 画素）です。光の位置がずれて見えます" % int(float(light.height))))
	var children: Variant = def.get("children")
	if children is Array:
		var mx := 0
		var my := 0
		for c in def.get("cells", [[0, 0]]):
			if c is Array and (c as Array).size() >= 2:
				mx = maxi(mx, int(c[0]))
				my = maxi(my, int(c[1]))
		for i in (children as Array).size():
			var s: Variant = children[i]
			if not s is Dictionary: continue
			var dx := float(s.get("dx", 0.0))
			var dy := float(s.get("dy", 0.0))
			if dx < -1.5 or dy < -1.5 or dx > mx + 1.5 or dy > my + 1.5:
				out.append(_p("warn", "子 %d が親の占めるマスから離れています（ずれ %.1f, %.1f）。親と前後が合わないことがあります" % [i + 1, dx, dy]))
	return out


static func _p(level: String, text: String) -> Dictionary:
	return {"level": level, "text": text}
