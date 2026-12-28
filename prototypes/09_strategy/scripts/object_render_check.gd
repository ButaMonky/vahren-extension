# 物の絵が戦闘の描き方で崩れそうな所を、素材の定義と絵だけから見つける（表示の不具合の下調べ）。
#   battle_view.gd の並べ方（足元・占めるマス・遮蔽の余裕）と同じ計算で、次を調べる。
#   ・遮蔽の余裕が描画の上限 4 を超える大きな物（手前の角の近くで、木やユニットとの前後が崩れやすい）
#   ・絵の下の端が占めるマスの手前の角より下に出る（地面に埋まって見える）・足元の点より上で終わる（浮いて見える）
#   ・絵が占めるマスより横に大きくはみ出す（横の物との前後が崩れやすい）
#   ・透明な余白が大きい（重い・下見で位置が分かりにくい）
#   ・子の物が占めるマスから大きく外れる、明かりの高さが絵の外
# どれも「崩れやすい」の知らせで、本当に崩れるかは試しの戦場で確かめる。描画本体の不具合は #3032 で扱う。
# 知らせには直し方 how（文）を付け、決まった値で直せるものは patch（定義に入れる値）か action（"trim"：余白を切る）も付ける。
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
		out.append(_p("warn", "占めるマスが大きく、遮蔽の余裕 %.1f が描画の上限 4 を超えます。手前の角の近くで、木やユニットとの前後が崩れることがあります（描画本体で対応中 #3032）" % float(g.margin),
			"絵を手前と奥の部品に分けて、組み物として置くと崩れにくくなります。置き位置（anchor）を占めるマスの右下へ寄せても余裕は減りますが、置いた位置がずれます"))
	if img != null and not img.is_empty() and def.has("foot"):
		var used := img.get_used_rect()
		if used.has_area():
			var bottom := float(used.end.y)
			var foot_off := false   # 足元の点がずれているときは、明かりの高さの直す値を出さない（足元を先に直す）
			if bottom > float(g.front) + 6.0 and not bool(def.get("above", false)):
				var down := int(round(bottom - float(g.front)))
				foot_off = true
				var foot_down: Array = [(g.foot as Vector2).x, (g.foot as Vector2).y + down]
				out.append(_p("warn", "絵の下の端が、占めるマスの手前の角より %d 画素下に出ています。地面に埋まって見えます（足元の点か占めるマスを確かめてください）" % down,
					"足元の点を %d 画素下げると、絵の下の端が手前の角にそろいます。影や台座の分だけ下に出しているなら、そのままで構いません" % down,
					{"foot": _round_pair(foot_down)}))
			elif bottom < (g.foot as Vector2).y - 6.0 and float(def.get("lift", 0)) <= 0.0:
				foot_off = true
				var up := int(round((g.foot as Vector2).y - bottom))
				out.append(_p("warn", "絵の下の端が足元の点より %d 画素上で終わっています。浮いて見えます" % up,
					"足元の点を %d 画素上げて、絵の下の端に合わせます。宙に浮かせたい物なら「浮かせる」（lift）を使ってください" % up,
					{"foot": _round_pair([(g.foot as Vector2).x, bottom])}))
			var over_l := float(g.left) - float(used.position.x)
			var over_r := float(used.end.x) - float(g.right)
			var over := maxf(over_l, over_r)
			if over > 20.0:
				out.append(_p("info", "絵が占めるマスより横に %d 画素はみ出しています。横に並べた物やユニットとの前後が崩れやすいので、試しの戦場で確かめてください" % int(over),
					"占めるマスを%sへ1列広げるか、はみ出す枝や屋根を別の物（子の物・手前に描く）に分けます" % ("左" if over_l >= over_r else "右")))
			var area := float(img.get_width() * img.get_height())
			# 見た目の場面（look）の絵は、光や影のために枠を広げてあるので知らせない
			if area >= 64.0 * 64.0 and float(used.get_area()) < area * 0.5 and not def.has("look"):
				out.append(_p("info", "絵の半分以上が透明な余白です（絵の道具の「余白を詰める」で軽くなります）",
					"「余白を切る」で透明な所を切り、足元の点も合わせます（絵のファイルを書き換えます）", {}, "trim"))
			var light: Variant = def.get("light")
			if light is Dictionary and (light as Dictionary).has("height"):
				var ly: float = (g.foot as Vector2).y - float(light.height)
				if ly < float(used.position.y) - 16.0 or ly > float(used.end.y) + 8.0:   # 明かりは絵の少し上（ランプの頭の上）でもよい
					var mid := int(round((g.foot as Vector2).y - float(used.get_center().y)))
					var fixed_light: Dictionary = (light as Dictionary).duplicate()
					fixed_light["height"] = mid
					out.append(_p("info", "明かりの高さが絵の外（%d 画素）です。光の位置がずれて見えます" % int(float(light.height)),
						"足元の点を先に直してから、明かりの高さを確かめてください" if foot_off else "明かりの高さを %d 画素（絵の真ん中）にします。ランプや窓の高さに合わせて、あとで細かく直してください" % mid,
						{} if foot_off else {"light": fixed_light}))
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
				out.append(_p("warn", "子 %d が親の占めるマスから離れています（ずれ %.1f, %.1f）。親と前後が合わないことがあります" % [i + 1, dx, dy],
					"子の物の欄で、ずれを親の占めるマスの中（0〜%d, 0〜%d）に収めます" % [mx + 1, my + 1]))
	return out


# level・text に、直し方 how と、直すときに定義へ入れる値 patch、決まった操作 action を付ける（無ければ省く）
static func _p(level: String, text: String, how := "", patch := {}, action := "") -> Dictionary:
	var p := {"level": level, "text": text}
	if how != "": p["how"] = how
	if not patch.is_empty(): p["patch"] = patch
	if action != "": p["action"] = action
	return p


static func _round_pair(v: Array) -> Array:
	return [int(round(float(v[0]))), int(round(float(v[1])))]
