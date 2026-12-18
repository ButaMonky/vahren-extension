# Bridges an already decoded, opaque MP4 texture to the common visible-layer
# input. One instance belongs to one Canvas/preview owner. Neither creates nor
# clocks a player; audio, decode buffers and device IO belong to existing code.
extends RefCounted

const LayerEffects := preload("cutscene_layer_effects.gd")

var _layer_id: String = ""
var _source_id: String = ""
var _epoch: int = -1
var _generation: int = -1
var _last_serial: int = -1
var _last_pts_us: int = -1
var _revision: int = 0
var _open: bool = false
var _source: Dictionary = {}


# The renderer's owner allocates an increasing epoch when opening/replacing the
# source or binding a new player instance. Within it, every trusted transport
# generation change is a seek/stop boundary; never infer it from arriving data.
func begin(layer_id: String, source_id: String, playback_epoch: int, generation: int) -> bool:
	if layer_id.is_empty() or source_id.is_empty() or playback_epoch < 0 or generation < 0 \
			or playback_epoch < _epoch:
		return false
	if playback_epoch == _epoch:
		if not _open or layer_id != _layer_id or source_id != _source_id or generation < _generation:
			return false
		if generation == _generation:
			return true
	_epoch = playback_epoch
	_generation = generation
	_layer_id = layer_id
	_source_id = source_id
	_open = true
	_clear_frame()
	return true


# Direct transport state(id), not the test/UI telemetry dictionary. Use its
# Texture2D as-is; a later serial may update the same resource in place.
func accept(surface: Dictionary) -> bool:
	if not _open or surface.get("source") != _source_id:
		return false
	var generation: Variant = surface.get("generation")
	var serial: Variant = surface.get("serial")
	var pts_us: Variant = surface.get("pts_us")
	var held: Variant = surface.get("texture")
	if not held is Texture2D or typeof(generation) != TYPE_INT or generation != _generation \
			or typeof(serial) != TYPE_INT or serial < 0 or typeof(pts_us) != TYPE_INT or pts_us < 0 \
			or serial < _last_serial or pts_us < _last_pts_us:
		return false
	var texture: Texture2D = held
	if serial == _last_serial:
		return pts_us == _last_pts_us and is_same(_source.get("texture"), texture) \
			and _source.get("size_px") == Vector2i(texture.get_width(), texture.get_height())
	var next: Dictionary = LayerEffects.make_source(_layer_id, texture, _revision + 1, Vector2.ZERO, &"opaque")
	if next.is_empty() or not is_same(next.get("texture"), texture):
		return false
	if not next.is_read_only():
		next.make_read_only()
	_source = next
	_last_serial = int(serial)
	_last_pts_us = int(pts_us)
	_revision += 1
	return true


# Paint/compose this packet synchronously through the existing owner. Never
# retain it as a frame-history queue: a VideoStream may mutate the texture.
func current() -> Dictionary:
	return _source


func retire(playback_epoch: int) -> void:
	if playback_epoch < 0 or playback_epoch < _epoch:
		return
	_epoch = playback_epoch
	_open = false
	_layer_id = ""
	_source_id = ""
	_generation = -1
	_clear_frame()


func _clear_frame() -> void:
	_source = {}
	_last_serial = -1
	_last_pts_us = -1
