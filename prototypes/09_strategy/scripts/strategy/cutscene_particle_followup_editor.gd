# 粒子連鎖の候補を画面で検査し、適用が押された時だけ帯へ渡す。
extends VBoxContainer

const Cuts := preload("cutscene_sample.gd")
const Followups := preload("cutscene_particle_followups.gd")

var _shot: Dictionary
var _track: Dictionary
var _saved: Dictionary
var _apply_link: Callable
var _parent := OptionButton.new()
var _trigger := OptionButton.new()
var _count := SpinBox.new()
var _status := Label.new()
var _apply := Button.new()


func build(shot: Dictionary, track: Dictionary, apply_link: Callable) -> void:
	_shot = shot
	_track = track
	_saved = track.get("followup", {})
	_apply_link = apply_link
	var heading := Label.new()
	heading.text = "粒子の連鎖"
	add_child(heading)
	_parent.name = "ParticleFollowupParent"
	_parent.add_item("この帯から発生")
	_parent.set_item_metadata(0, "")
	for other: Dictionary in shot.tracks:
		if other.kind != Cuts.PARTICLE or other.id == track.id:
			continue
		var title := String(other.get("title", "")).strip_edges()
		_parent.add_item(other.id if title.is_empty() else "%s（%s）" % [title, other.id])
		_parent.set_item_metadata(_parent.item_count - 1, other.id)
	_select(_parent, _saved.get("parent", ""))
	_add_row("元の帯", _parent)
	_trigger.name = "ParticleFollowupTrigger"
	for id: String in Followups.TRIGGERS:
		_trigger.add_item(Followups.TRIGGERS[id])
		_trigger.set_item_metadata(_trigger.item_count - 1, id)
	_select(_trigger, _saved.get("on", "death"))
	_add_row("粒を出す時点", _trigger)
	_count.name = "ParticleFollowupCount"
	_count.min_value = 1
	_count.max_value = Followups.MAX_PER_EVENT
	_count.step = 1
	_count.value = float(_saved.get("count", 1))
	_add_row("1回に出す粒", _count)
	_status.name = "ParticleFollowupStatus"
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	add_child(_status)
	_apply.name = "ParticleFollowupApply"
	_apply.text = "連鎖を適用"
	_apply.pressed.connect(_apply_candidate)
	add_child(_apply)
	_parent.item_selected.connect(func(_index: int): _refresh())
	_trigger.item_selected.connect(func(_index: int): _refresh())
	_count.value_changed.connect(func(_value: float): _refresh())
	_refresh()


func _add_row(caption: String, control: Control) -> void:
	var row := HBoxContainer.new()
	var label := Label.new()
	label.text = caption
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(label)
	row.add_child(control)
	add_child(row)


func _select(choice: OptionButton, value: String) -> void:
	for i in choice.item_count:
		if choice.get_item_metadata(i) == value:
			choice.select(i)
			return
	choice.add_item("見つからない帯（%s）" % value)
	choice.set_item_metadata(choice.item_count - 1, value)
	choice.select(choice.item_count - 1)


func _candidate() -> Dictionary:
	var parent: String = _parent.get_selected_metadata()
	return {} if parent.is_empty() else {"parent":parent, "on":_trigger.get_selected_metadata(), "count":int(_count.value)}


# 元の辞書は触らず、別帯への影響と上限を先に確認する。
func _preview(link: Dictionary) -> Dictionary:
	var candidate := _shot.duplicate()
	var tracks: Array = _shot.tracks.duplicate()
	candidate.tracks = tracks
	for i in tracks.size():
		if tracks[i].id != _track.id:
			continue
		var copy: Dictionary = tracks[i].duplicate()
		tracks[i] = copy
		if link.is_empty():
			copy.erase("followup")
		else:
			copy.followup = link
		break
	return Cuts.particle_followup_plan(candidate)


func _refresh() -> void:
	var link := _candidate()
	_trigger.disabled = link.is_empty()
	_count.editable = not link.is_empty()
	var result := _preview(link)
	_apply.disabled = link == _saved or not result.problem.is_empty()
	var limits := "最深%d段 / %d段、計算対象は最大%d / %d粒" % [
		result.depth, Followups.MAX_DEPTH, result.candidates, Followups.MAX_CANDIDATES]
	var guide := "位置と座標の基準は元の粒から引き継ぎます。" if not link.is_empty() else ""
	if result.problem.is_empty():
		_status.text = limits if guide.is_empty() else limits + "\n" + guide
	else:
		_status.text = result.problem + "\n" + limits


func _apply_candidate() -> void:
	_refresh()
	if not _apply.disabled:
		_apply_link.call(_candidate())
