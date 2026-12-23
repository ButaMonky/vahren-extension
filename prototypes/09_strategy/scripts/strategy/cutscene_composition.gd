# 同じ戦略作品の演出をイベントIDと場面IDで参照し、再生用の台本を組み立てる。
extends RefCounted

const Cast := preload("cutscene_cast.gd")
const Cuts := preload("cutscene_sample.gd")
# #1178：上限を超えた台本を数え直すときに、たどるトラックの数の限り。
const MEASURE_BUDGET := 65536


# 入力欄のIDが使い直された場合に備え、検査行は元の辞書を覚えておく。
class UseIdentity extends RefCounted:
	var _entry: Dictionary

	func _init(entry: Dictionary) -> void:
		_entry = entry

	# 内容も名前も同じ別の使用箇所を区別する。
	func matches(entry: Dictionary) -> bool:
		return is_same(_entry, entry)

	# 検査で作り直した印からも、同じ使用箇所を見つける。
	func same(other: UseIdentity) -> bool:
		return matches(other._entry)


# 帯や台詞の列が動いても、同じ使用箇所が残っていることを調べる。
static func same_identity(a: Variant, b: Variant) -> bool:
	return a is UseIdentity and b is UseIdentity and a.same(b)


# 選択肢には場面の表示名と長さを添え、保存には変わらないIDだけを使う。
static func choices(project: Dictionary, origin: Dictionary = {}) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var entries := _index(project).values()
	var counts := {}
	for entry: Dictionary in entries:
		# 自分自身は参照候補に出ないため、同名の判定には含めない。
		if entry.event != origin.get("event") or entry.node != origin.get("node"):
			counts[entry.label] = counts.get(entry.label, 0) + 1
	for entry: Dictionary in entries:
		var label: String = entry.label
		var identified: bool = counts.get(label, 0) > 1
		var item := {"event": entry.event, "node": entry.node,
			"label": _identified_label(label, entry.event, entry.node) if identified else label,
			"duration": float(entry.shot.get("duration", 0.0))}
		# 選択窓で長い同名項目だけ表示順を替えられるよう、元の表示名も渡す。
		if identified:
			item["shared_label"] = label
		result.append(item)
	return result


# 編集中の台本を変更せず、現在の参照先に基づく再生用の台本を返す。
static func resolve(shot: Dictionary, project: Dictionary, origin: Dictionary = {}) -> Dictionary:
	return _resolve(shot, _index(project), [origin.get("event", ""), origin.get("node", "")])


# 分割の候補を仮に置き、参照元も含めて正常だった場面が再生できることを確かめる。
static func replacement_problem(shot: Dictionary, project: Dictionary, origin: Dictionary) -> String:
	return _replacement_problem(shot, _index(project), [origin.get("event", ""), origin.get("node", "")], false)


# ほかの参照切れが残っていても、差し替えた枝と参照元への影響を検査する。
static func reference_replacement_problem(shot: Dictionary, project: Dictionary, origin: Dictionary, path: Array) -> String:
	var indexed := _index(project)
	var key := [origin.get("event", ""), origin.get("node", "")]
	var limit := {"tracks": 0, "problem": "", "skip_missing": false}
	var track := track_at_path(shot, path)
	var child := _expand_track(track, indexed, {key: true}, limit, path.size())
	if limit.has("over"):
		return _limit_problem(_measure(shot, indexed, key))
	if not limit.problem.is_empty():
		return limit.problem
	# 展開した子を実際の帯に入れ、ほかの参照に問題がある場合も繰り返し範囲を検査する。
	var owner := shot
	if path.size() > 1:
		var parent := track_at_path(shot, path.slice(0, path.size() - 1))
		owner = parent.shot
	var candidate := track.duplicate()
	candidate.erase("shot_ref")
	candidate.erase("cast")
	candidate.shot = child
	var problem := Cuts.validate({"duration": owner.duration, "tracks": [candidate]})
	if not problem.is_empty():
		return problem
	return _replacement_problem(shot, indexed, key, true)


# 分割と参照の差し替えで、以前は上限内だった呼び出し元を調べる。
# #1178：最初の1件で止めず、再生できなくなる呼び出し元をすべて挙げる。
static func _replacement_problem(shot: Dictionary, indexed: Dictionary, key: Array, repairing: bool) -> String:
	var local := _resolve(shot, indexed, key, repairing, repairing)
	if not indexed.has(key):
		return local.problem
	if not local.problem.is_empty() and (not repairing or _worsens(local, _resolve(indexed[key].shot, indexed, key, true, true))):
		return local.problem

	var before := indexed.duplicate()
	var replacement: Dictionary = indexed[key].duplicate()
	replacement.shot = shot
	indexed[key] = replacement
	var broken: Array[String] = []
	for ref_key: Array in _referrers(indexed, key):
		var entry: Dictionary = indexed[ref_key]
		var changed := _resolve(entry.shot, indexed, ref_key, repairing, repairing)
		if not changed.problem.is_empty():
			var previous := _resolve(entry.shot, before, ref_key, repairing, repairing)
			if previous.problem.is_empty() or (repairing and _worsens(changed, previous)):
				broken.append("「%s」：%s" % [_scene_name(indexed, ref_key), changed.problem])
	if broken.is_empty():
		return ""
	return "%sで次の場面を再生できなくなります。\n%s" % ["この参照" if repairing else "この分割", "\n".join(broken)]


# 上限を超えた草稿は少しずつ直せる。実測値入りの文面の違いだけで拒否しない。
static func _worsens(changed: Dictionary, previous: Dictionary) -> bool:
	if not changed.has("over") or not previous.has("over"):
		return changed.problem != previous.problem
	# 打ち切った値は下限にすぎず、以前の実数を超えたとは判断できない。
	if previous.over.capped:
		return false
	return changed.over.depth > maxi(previous.over.depth, Cuts.COMPOSITION_MAX_DEPTH) \
		or changed.over.tracks > maxi(previous.over.tracks, Cuts.COMPOSITION_MAX_TRACKS)


# 指定した場面を直接・間接に使っている場面（親・祖先）を、作品の並び順で返す。
static func _referrers(indexed: Dictionary, key: Array) -> Array[Array]:
	var result: Array[Array] = []
	# 編集の度に、親の数だけ作品全体を再走査しない。
	var parents := {}
	for owner: Array in indexed:
		_index_parents(indexed[owner].shot, owner, parents, 0)
	var seen := {key: true}
	var pending: Array[Array] = [key]
	while not pending.is_empty():
		for parent: Array in parents.get(pending.pop_back(), []):
			if not seen.has(parent):
				seen[parent] = true
				pending.append(parent)
	for owner: Array in indexed:
		if owner != key and seen.has(owner):
			result.append(owner)
	return result


static func _index_parents(shot: Dictionary, owner: Array, parents: Dictionary, depth: int) -> void:
	if depth > Cuts.COMPOSITION_MAX_DEPTH or not shot.get("tracks") is Array:
		return
	for track: Variant in shot.tracks:
		if not track is Dictionary or track.get("kind") != Cuts.COMPOSITION:
			continue
		var ref: Variant = track.get("shot_ref")
		if ref is Dictionary and ref.get("event") is String and ref.get("node") is String:
			var target := [ref.event, ref.node]
			if not parents.has(target):
				parents[target] = []
			parents[target].append(owner)
		elif track.get("shot") is Dictionary:
			_index_parents(track.shot, owner, parents, depth + 1)


# #1178：開いている場面を使う親（祖先）のうち、参照の階層・展開後のトラック数の上限を超えた場面を示す。
# 子の側を編集しても親の検査は走らないため、編集画面で黙って受理しないよう案内の文を返す（なければ空）。
static func ancestor_limit_notice(project: Dictionary, origin: Dictionary) -> String:
	var indexed := _index(project)
	var key := [origin.get("event", ""), origin.get("node", "")]
	if not indexed.has(key):
		return ""
	var broken: Array[String] = []
	for ref_key: Array in _referrers(indexed, key):
		var problem := _limit_problem(_measure(indexed[ref_key].shot, indexed, ref_key))
		if not problem.is_empty():
			broken.append("「%s」：%s" % [_scene_name(indexed, ref_key), problem])
	if broken.is_empty():
		return ""
	return "この演出を使う場面が上限を超えて再生できません。%s　この場面の変更を元に戻すか、親の場面で参照を減らしてください。" % "　".join(broken)


# 参照切れは実際に書かれた帯ごとに、循環と上限は再生できない場面ごとに示す。
static func issues(project: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var indexed := _index(project)
	for entry: Dictionary in _reference_sources(indexed):
		if not _has_compositions(entry.shot):
			continue
		var path: Array[String] = []
		_missing_references(result, entry.shot, indexed, entry, path, entry.label)
		if entry.get("independent", false):
			continue
		var key := [entry.event, entry.node]
		var resolved := _resolve(entry.shot, indexed, key, true, false, true)
		if not resolved.problem.is_empty():
			# #1178：上限の行は、同じ表示名の場面があれば場面IDを添えて、どの親か見分けられるようにする。
			var label: String = _scene_name(indexed, key) if resolved.has("over") else entry.label
			var row := {"event": entry.event, "node": entry.node, "label": label, "problem": resolved.problem}
			# #1175：循環は、起点から輪を閉じた帯（その帯を持つ場面と帯の道筋）を開けるようにする。
			var cycle: Dictionary = resolved.get("cycle", {})
			if not cycle.is_empty():
				row.merge({"event": cycle.key[0], "node": cycle.key[1], "track_path": cycle.path,
					"track_identity": UseIdentity.new(cycle.track), "field": "shot_ref",
					"shot_ref": {"event": cycle.track.shot_ref.event, "node": cycle.track.shot_ref.node}}, true)
			result.append(row)
	return result


# #1179：子の演出の範囲外だけを読むため一度も映らない入れ子の帯を、作品検査の注意として示す。
# 保存を止める issues() とは分け、直している途中の保存は止めない。
# 参照先の場面の中は、その場面自身の行で調べるので、祖先の帯から同じ欠けを重ねて数えない。
static func empty_windows(project: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var indexed := _index(project)
	for key: Array in indexed:
		var entry: Dictionary = indexed[key]
		var path: Array[String] = []
		_empty_windows(result, entry.shot, indexed, entry, path, entry.label)
	return result


static func _empty_windows(out: Array[Dictionary], shot: Dictionary, indexed: Dictionary,
		entry: Dictionary, prefix: Array[String], label: String) -> void:
	var tracks: Variant = shot.get("tracks", [])
	if prefix.size() > Cuts.COMPOSITION_MAX_DEPTH or not tracks is Array:
		return
	for track: Variant in tracks:
		if not track is Dictionary or track.get("kind") != Cuts.COMPOSITION or not track.get("id") is String:
			continue
		var path := prefix.duplicate()
		path.append(track.id)
		var use_label := "%s／帯「%s」" % [label, track.get("title", track.id)]
		var child: Variant = null
		var ref: Variant = track.get("shot_ref")
		if track.has("shot"):
			if track.has("shot_ref") or not track.shot is Dictionary:
				continue
			child = track.shot
			_empty_windows(out, child, indexed, entry, path, use_label)
		elif ref is Dictionary and indexed.has([ref.get("event"), ref.get("node")]):
			child = indexed[[ref.event, ref.node]].shot
		var reading := _unreadable_window(track, child)
		if not reading.is_empty():
			out.append({"event": entry.event, "node": entry.node, "label": use_label,
				"track_path": path, "field": "source_in", "time": float(track.start),
				"problem": "子の演出（長さ %.2f秒）を %.2f秒から読むため、この帯では一度も映りません。読み始めを子の長さより前にするか、子の演出を長くしてください。"
					% [reading.length, reading.begin]})


# 帯の始まりと終わりで子の再生位置を求め、子の長さと重ならなければ読み始めと長さを返す。
# 繰り返す帯は範囲の頭へ戻るので対象外。形の誤りは保存の検査が別に示す。
static func _unreadable_window(track: Dictionary, child: Variant) -> Dictionary:
	if not child is Dictionary or not Cuts._num(child.get("duration")) or not Cuts._valid_source_in(track):
		return {}
	if not Cuts._num(track.get("start")) or not Cuts._num(track.get("end")) or float(track.end) <= float(track.start):
		return {}
	var length := float(child.duration)
	if track.get("loop", false) and Cuts._valid_composition_loop(track, length):
		return {}
	var begin := Cuts._media_time(track, float(track.start))
	var finish := Cuts._media_time(track, float(track.end))
	if begin < length and finish > 0.0:
		return {}
	return {"begin": begin, "length": length}


# 共有の参照先は作品一覧の走査で調べ、ここでは埋め込みの子帯だけをたどる。
static func _missing_references(out: Array[Dictionary], shot: Dictionary, indexed: Dictionary,
		entry: Dictionary, prefix: Array[String], label: String) -> void:
	var tracks: Variant = shot.get("tracks", [])
	if prefix.size() > Cuts.COMPOSITION_MAX_DEPTH or not tracks is Array:
		return
	for track: Variant in tracks:
		if not track is Dictionary or track.get("kind") != Cuts.COMPOSITION or not track.get("id") is String:
			continue
		var path := prefix.duplicate()
		path.append(track.id)
		var use_label := "%s／帯「%s」" % [label, track.get("title", track.id)]
		var ref: Variant = track.get("shot_ref")
		if track.has("shot"):
			if not track.has("shot_ref") and track.shot is Dictionary:
				_missing_references(out, track.shot, indexed, entry, path, use_label)
		elif ref is Dictionary and ref.get("event") is String and ref.get("node") is String:
			var target := [ref.event, ref.node]
			if not indexed.has(target):
				var row := {"event": entry.event, "node": entry.node, "label": use_label,
					"problem": _missing_reference_problem(target)}
				# 独立面の帯IDを Root からたどると同じIDの別の帯を開いてしまう。
				if not entry.get("independent", false):
					row.merge({"track_path": path, "track_identity": UseIdentity.new(track),
						"field": "shot_ref", "shot_ref": {"event": ref.event, "node": ref.node}})
				out.append(row)


# 確認を押したときにも、参照元の場面が作品に残っていることを確かめる。
static func source_shot(project: Dictionary, origin: Dictionary) -> Dictionary:
	var entry: Dictionary = _index(project).get([origin.get("event", ""), origin.get("node", "")], {})
	return entry.get("shot", {})


# 配置順を使わず、実際に保存される帯のIDから埋め込みの子まで探す。
static func track_at_path(shot: Dictionary, path: Array) -> Dictionary:
	var current := shot
	var track: Dictionary = {}
	for id: String in path:
		var tracks: Variant = current.get("tracks", [])
		if not tracks is Array:
			return {}
		track = {}
		for candidate: Variant in tracks:
			if candidate is Dictionary and candidate.get("id") == id:
				track = candidate
				break
		if track.is_empty():
			return {}
		var child: Variant = track.get("shot")
		current = child if track.get("kind") == Cuts.COMPOSITION and child is Dictionary and not track.has("shot_ref") else {}
	return track


# 埋め込みの子を直すときも、途中にある鍵付きの帯を通り抜けない。
static func locked_track_at_path(shot: Dictionary, path: Array) -> Dictionary:
	for end_index: int in range(1, path.size() + 1):
		var track := track_at_path(shot, path.slice(0, end_index))
		if track.get("locked", false):
			return track
	return {}


# 同じ表示名の参照でも、検査と再生で欠落先のIDを同じ形で示す。
static func _missing_reference_problem(target: Array) -> String:
	return "参照する演出「%s ／ %s」が見つかりません。" % target


# 他の場面から使われている演出を削除するときに、参照している場面を示す。
static func referrer(project: Dictionary, event: String, node: String) -> String:
	for entry: Dictionary in _index(project).values():
		if _uses(entry.shot, event, node, 0):
			return entry.label
	return ""


# イベントをまとめて消す場合は、同じイベントにある演出からの参照を除く。
static func event_referrer(project: Dictionary, event: String) -> String:
	for entry: Dictionary in _reference_sources(_index(project)):
		if entry.event != event and _uses(entry.shot, event, "", 0):
			return entry.label
	return ""


# #2045：イベント削除と欠損検査だけに独立面を加え、参照先の索引や再生には含めない。
static func _reference_sources(indexed: Dictionary) -> Array:
	var sources := indexed.values()
	for entry: Dictionary in indexed.values():
		_collect_scenes(sources, entry, entry.shot, entry.label, 0, 0)
	return sources


# 入力検査と同じく、一覧の内側では埋め込みの深さを数え直す。共有参照の先には進まない。
static func _collect_scenes(out: Array, owner: Dictionary, shot: Dictionary,
		label: String, depth: int, list_depth: int) -> void:
	if list_depth >= Cuts.COMPOSITION_MAX_DEPTH:
		return
	var scenes: Variant = shot.get("editor_scenes")
	if scenes is Array:
		for scene: Variant in scenes:
			if not scene is Dictionary or not scene.get("shot") is Dictionary:
				continue
			# 同じ名前の兄弟があっても、所有する一覧内の面IDで参照元を区別する。
			var title := "%s／シーン「%s」（ID：%s）" % [label,
				scene.shot.get("scene_name", ""), scene.get("id", "")]
			out.append({"event": owner.event, "node": owner.node, "shot": scene.shot,
				"label": title, "independent": true})
			_collect_scenes(out, owner, scene.shot, title, 0, list_depth + 1)
	var tracks: Variant = shot.get("tracks")
	if depth >= Cuts.COMPOSITION_MAX_DEPTH or not tracks is Array:
		return
	for track: Variant in tracks:
		if not track is Dictionary or track.get("kind") != Cuts.COMPOSITION \
				or track.has("shot_ref") or not track.get("shot") is Dictionary:
			continue
		var child := "%s／帯「%s」" % [label, track.get("title", track.get("id", ""))]
		_collect_scenes(out, owner, track.shot, child, depth + 1, list_depth)


static func _index(project: Dictionary) -> Dictionary:
	var result := {}
	var events: Variant = project.get("events", [])
	if not events is Array:
		return result
	for event: Variant in events:
		if not event is Dictionary or not event.get("id") is String or not event.get("nodes") is Array:
			continue
		for node: Variant in event.nodes:
			if not node is Dictionary or node.get("kind") != "shot" or not node.get("id") is String or not node.get("shot") is Dictionary:
				continue
			var key := [event.id, node.id]
			result[key] = {"event": event.id, "node": node.id, "shot": node.shot,
				"label": "%s ／ %s" % [event.get("name", event.id), node.get("title", node.id)]}
	return result


# trace を付けると、循環を見つけたときに輪を閉じた帯の場所（cycle）も返す（作品の検査用）。
static func _resolve(shot: Dictionary, indexed: Dictionary, origin: Array, skip_missing := false,
		skip_cycles := false, trace := false) -> Dictionary:
	var problem := Cuts.validate(shot)
	if not problem.is_empty() or not _has_compositions(shot):
		return {"shot": shot if problem.is_empty() else {}, "problem": problem}
	var active := {}
	if not String(origin[0]).is_empty() and not String(origin[1]).is_empty():
		active[origin] = true
	var limit := {"tracks": 0, "problem": "", "skip_missing": skip_missing, "skip_cycles": skip_cycles}
	if trace:
		# 展開中の場面ごとに、たどっている帯のIDと元の帯を積む。
		limit.stack = [{"key": origin, "path": [], "tracks": []}]
	var output := _expand(shot, indexed, active, limit, 0)
	if limit.has("over"):
		limit.over = _measure(shot, indexed, origin)
		limit.problem = _limit_problem(limit.over)
	if limit.problem.is_empty():
		limit.problem = Cuts.validate(output)
	var result := {"shot": output if limit.problem.is_empty() else {}, "problem": limit.problem}
	if limit.has("over"):
		result.over = limit.over
	if limit.has("cycle"):
		result.cycle = limit.cycle
	return result


static func _has_compositions(shot: Dictionary) -> bool:
	var tracks: Variant = shot.get("tracks", [])
	if not tracks is Array:
		return false
	return tracks.any(func(track: Variant): return track is Dictionary and track.get("kind") == "composition")


# 選択した参照先だけをその場で展開し、階層の途中で元に戻る参照を止める。
static func _expand(shot: Dictionary, indexed: Dictionary, active: Dictionary, limit: Dictionary, depth: int) -> Dictionary:
	var tracks: Variant = shot.get("tracks")
	if not tracks is Array:
		limit.problem = "参照先の演出にトラックがありません。"
		return {}
	limit.tracks += tracks.size()
	if depth > Cuts.COMPOSITION_MAX_DEPTH or limit.tracks > Cuts.COMPOSITION_MAX_TRACKS:
		limit.problem = "演出の参照は%d階層・合計%dトラックまでです。" % [Cuts.COMPOSITION_MAX_DEPTH, Cuts.COMPOSITION_MAX_TRACKS]
		# #1178：どちらの上限かと実際の値は、起点の場面から数え直して文にする。
		limit.over = true
		return {}
	var output := shot.duplicate()
	output.tracks = []
	for raw: Variant in tracks:
		if not raw is Dictionary:
			limit.problem = "参照先のトラックを確認してください。"
			return {}
		var track: Dictionary = raw.duplicate()
		if track.get("kind") == "composition":
			var frame: Dictionary = limit.stack.back() if limit.has("stack") else {}
			if not frame.is_empty():
				frame.path.append(String(raw.get("id", "")))
				frame.tracks.append(raw)
			var child := _expand_track(track, indexed, active, limit, depth + 1)
			if not limit.problem.is_empty():
				return {}
			if not frame.is_empty():
				frame.path.pop_back()
				frame.tracks.pop_back()
			# 診断では欠落した枝を外して、残りの参照にある問題を調べる。
			if child.is_empty():
				output.tracks.append(track)
				continue
			# 再生時にだけ参照元を残し、別の配置から同じ原文を識別できるようにする。
			if track.has("shot_ref"):
				track.playback_reference = [track.shot_ref.event, track.shot_ref.node]
			else:
				track.erase("playback_reference")
			track.erase("shot_ref")
			# #1185：差し替えは子へ掛け終えたので、展開した帯には残さない。
			track.erase("cast")
			track["shot"] = child
		output.tracks.append(track)
	return output


static func _expand_track(track: Dictionary, indexed: Dictionary, active: Dictionary, limit: Dictionary, depth: int) -> Dictionary:
	var ref: Variant = track.get("shot_ref")
	if track.has("shot") and not track.has("shot_ref") and track.shot is Dictionary:
		return _expand(track.shot, indexed, active, limit, depth)
	if track.has("shot") or not ref is Dictionary or not ref.get("event") is String or not ref.get("node") is String:
		limit.problem = "演出を参照するトラック「%s」の参照先を確認してください。" % track.get("id", "")
		return {}
	var target := [ref.event, ref.node]
	if not indexed.has(target):
		if not limit.skip_missing:
			limit.problem = _missing_reference_problem(target)
		return {}
	var entry: Dictionary = indexed[target]
	if active.has(target):
		if not limit.get("skip_cycles", false):
			limit.problem = _cycle_problem(active.keys(), target, indexed, track)
			if limit.has("stack"):
				var owner: Dictionary = limit.stack.back()
				limit.cycle = {"key": owner.key, "path": owner.path.duplicate(), "track": owner.tracks.back()}
		return {}
	active[target] = true
	if limit.has("stack"):
		limit.stack.append({"key": target, "path": [], "tracks": []})
	var result := _expand(entry.shot, indexed, active, limit, depth)
	# #1185：写した子の帯だけを差し替える（元の場面と孫の場面は変えない）。
	if limit.problem.is_empty() and track.get("cast") is Dictionary:
		Cast.apply(result.tracks, track.cast)
	if limit.has("stack") and limit.problem.is_empty():
		limit.stack.pop_back()
	active.erase(target)
	return result


# #1178：上限を超えた場面で、階層の深さと展開後のトラック数を区別し、実際の値と上限を示す。
static func _measure(shot: Dictionary, indexed: Dictionary, origin: Array) -> Dictionary:
	# 編集中は親の下見用データを複製せず、展開時の本数だけを数える。
	# 上限を超えた長い参照も再帰せず、往復時にその経路の循環だけを除外する。
	var count := {"depth": 0, "tracks": 0, "capped": false}
	var active := {origin: true}
	var stack: Array[Dictionary] = [{"shot": shot, "depth": 0, "key": origin}]
	while not stack.is_empty():
		var frame: Dictionary = stack.back()
		var tracks: Variant = frame.shot.get("tracks")
		if not frame.has("next"):
			count.depth = maxi(count.depth, frame.depth)
			count.tracks += tracks.size() if tracks is Array else 0
			frame.next = 0
		if not tracks is Array or frame.next >= tracks.size():
			if frame.has("key"):
				active.erase(frame.key)
			stack.pop_back()
			continue
		if count.tracks > MEASURE_BUDGET:
			count.capped = true
			break
		var track: Variant = tracks[frame.next]
		frame.next += 1
		if not track is Dictionary or track.get("kind") != Cuts.COMPOSITION:
			continue
		var ref: Variant = track.get("shot_ref")
		if track.has("shot"):
			if not track.has("shot_ref") and track.shot is Dictionary:
				stack.append({"shot": track.shot, "depth": frame.depth + 1})
		elif ref is Dictionary and ref.get("event") is String and ref.get("node") is String:
			var target := [ref.event, ref.node]
			if indexed.has(target) and not active.has(target):
				active[target] = true
				stack.append({"shot": indexed[target].shot, "depth": frame.depth + 1, "key": target})
	return count


static func _limit_problem(count: Dictionary) -> String:
	var more := "以上" if count.capped else ""
	var parts: Array[String] = []
	if count.depth > Cuts.COMPOSITION_MAX_DEPTH:
		parts.append("演出の参照が%d階層%sあります（上限は%d階層）。" % [count.depth, more, Cuts.COMPOSITION_MAX_DEPTH])
	if count.tracks > Cuts.COMPOSITION_MAX_TRACKS:
		parts.append("参照を展開すると合計%dトラック%sになります（上限は%dトラック）。" % [count.tracks, more, Cuts.COMPOSITION_MAX_TRACKS])
	return "".join(parts)


# #1175：循環の文に、起点から通った場面の順と、輪を閉じた帯（どの場面のどの帯が戻るか）を入れる。
# active は展開中の場面を入った順に持つ（辞書は追加順を保つ）。最後の場面が、今の帯を持つ場面。
static func _cycle_problem(chain: Array, target: Array, indexed: Dictionary, track: Dictionary) -> String:
	var names: Array[String] = []
	for key: Variant in chain:
		names.append("「%s」" % _scene_name(indexed, key))
	names.append("「%s」" % _scene_name(indexed, target))
	var band := String(track.get("title", "")).strip_edges()
	var band_name := "「%s」（ID：%s）" % [band, track.get("id", "")] if not band.is_empty() and band != track.get("id") \
		else "「%s」" % track.get("id", "")
	return "演出の参照が「%s」で循環しています（%s）。「%s」の帯%sが「%s」へ戻っています。この帯の参照先を、輪にならない演出へ選び直してください。" % [
		indexed[target].label, " → ".join(names), _scene_name(indexed, chain.back()), band_name, _scene_name(indexed, target)]


# 表示名が同じ場面がほかにあれば、イベントIDと場面IDを添えて見分けられるようにする。
static func _scene_name(indexed: Dictionary, key: Array) -> String:
	if not indexed.has(key):
		return "%s ／ %s" % key
	var label: String = indexed[key].label
	for other: Array in indexed:
		if other != key and indexed[other].label == label:
			return _identified_label(label, key[0], key[1])
	return label


static func _identified_label(label: String, event: String, node: String) -> String:
	return "%s（%s ／ %s）" % [label, event, node]


# 場面IDが空ならイベント全体を調べ、埋め込んだ演出の内側も探す。
static func _uses(shot: Dictionary, event: String, node: String, depth: int) -> bool:
	if depth > Cuts.COMPOSITION_MAX_DEPTH or not shot.get("tracks", []) is Array:
		return false
	for track: Variant in shot.get("tracks", []):
		if not track is Dictionary or track.get("kind") != "composition":
			continue
		var ref: Variant = track.get("shot_ref")
		if ref is Dictionary and ref.get("event") == event and (node.is_empty() or ref.get("node") == node):
			return true
		if track.get("shot") is Dictionary and _uses(track.shot, event, node, depth + 1):
			return true
	return false
