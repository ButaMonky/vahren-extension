#include "paint_native.h"

#include <godot_cpp/core/class_db.hpp>
#include <algorithm>
#include <cmath>
#include <cstring>

namespace godot {
namespace {

double number(const Dictionary &options, const char *key, double fallback) {
	const double v = options.get(key, fallback);
	return std::isfinite(v) ? v : fallback;
}

vx::PaintOptions settings(const Dictionary &d, Vector2i size = {}) {
	vx::PaintOptions p;
	const String tool = d.get("tool", "brush");
	if (tool == "pencil") p.tool = vx::PaintTool::Pencil;
	else if (tool == "ink") p.tool = vx::PaintTool::Ink;
	else if (tool == "eraser") p.tool = vx::PaintTool::Eraser;
	const String mode = d.get("mode", "normal");
	if (mode == "lighten") p.mode = vx::PaintMode::Lighten;
	else if (mode == "darken") p.mode = vx::PaintMode::Darken;
	else if (mode == "add") p.mode = vx::PaintMode::Add;
	else if (mode == "subtract") p.mode = vx::PaintMode::Subtract;
	else if (mode == "multiply") p.mode = vx::PaintMode::Multiply;
	const String shape = d.get("shape", "round");
	if (shape == "square") p.shape = vx::PaintShape::Square;
	else if (shape == "diamond") p.shape = vx::PaintShape::Diamond;
	else if (shape == "ring") p.shape = vx::PaintShape::Ring;
	p.target = number(d, "target", p.target);
	p.factor = number(d, "factor", p.factor);
	p.diameter = number(d, "diameter", p.diameter);
	p.opacity = number(d, "opacity", p.opacity);
	p.flow = number(d, "flow", p.flow);
	p.hardness = number(d, "hardness", p.hardness);
	p.aspect = number(d, "aspect", p.aspect);
	p.angle = number(d, "angle", p.angle);
	p.spacing = number(d, "spacing", p.spacing);
	p.incremental = d.get("incremental", false);
	const String symmetry = d.get("symmetry", "none");
	p.mirror_x = symmetry == "four" || symmetry == "left_right";
	p.mirror_y = symmetry == "four" || symmetry == "up_down";
	const Vector2 center = d.get("symmetry_center", Vector2(size) * 0.5f);
	p.center_x = center.x;
	p.center_y = center.y;
	return p;
}

Rect2i godot_rect(vx::PaintRect r) { return Rect2i(r.x, r.y, r.w, r.h); }

PackedInt32Array pack_rect(const std::vector<int32_t> &buffer, int width, vx::PaintRect rect) {
	PackedInt32Array packed;
	if (rect.empty()) return packed;
	packed.resize(int64_t(rect.w) * rect.h);
	int32_t *out = packed.ptrw();
	for (int y = 0; y < rect.h; ++y) {
		const int i = (rect.y + y) * width + rect.x;
		std::memcpy(out + y * rect.w, buffer.data() + i, rect.w * sizeof(int32_t));
	}
	return packed;
}

} // namespace

void PaintNative::_bind_methods() {
	ClassDB::bind_method(D_METHOD("begin", "size", "heights", "sea", "selection", "options"), &PaintNative::begin);
	ClassDB::bind_method(D_METHOD("dab", "position"), &PaintNative::dab);
	ClassDB::bind_method(D_METHOD("line", "from", "to"), &PaintNative::line);
	ClassDB::bind_method(D_METHOD("end"), &PaintNative::end);
	ClassDB::bind_method(D_METHOD("get_heights"), &PaintNative::get_heights);
	ClassDB::bind_method(D_METHOD("get_height_bytes", "rect"), &PaintNative::get_height_bytes);
	ClassDB::bind_method(D_METHOD("get_dab_count"), &PaintNative::get_dab_count);
	ClassDB::bind_method(D_METHOD("get_changed_count"), &PaintNative::get_changed_count);
	ClassDB::bind_method(D_METHOD("apply_patch", "heights", "size", "rect", "values"), &PaintNative::apply_patch);
	ClassDB::bind_method(D_METHOD("preview", "original", "sea", "selection", "options"), &PaintNative::preview);
}

bool PaintNative::begin(Vector2i size, const PackedInt32Array &heights, int sea, const PackedFloat32Array &selection, const Dictionary &options) {
	const int64_t n = int64_t(size.x) * size.y;
	if (size.x <= 0 || size.y <= 0 || n != heights.size() || (!selection.is_empty() && n != selection.size())) {
		stroke = {};
		return false;
	}
	return stroke.begin(size.x, size.y, heights.ptr(), sea, selection.is_empty() ? nullptr : selection.ptr(), settings(options, size));
}

Rect2i PaintNative::dab(Vector2 position) { return godot_rect(stroke.dab(position.x, position.y)); }
Rect2i PaintNative::line(Vector2 from, Vector2 to) { return godot_rect(stroke.line(from.x, from.y, to.x, to.y)); }

Dictionary PaintNative::end() {
	const vx::PaintRect r = stroke.end();
	Dictionary result;
	result["rect"] = godot_rect(r);
	result["before"] = pack_rect(stroke.before(), stroke.width(), r);
	result["after"] = pack_rect(stroke.after(), stroke.width(), r);
	return result;
}

PackedInt32Array PaintNative::get_heights() const {
	PackedInt32Array out;
	out.resize(stroke.after().size());
	if (!out.is_empty()) std::memcpy(out.ptrw(), stroke.after().data(), stroke.after().size() * sizeof(int32_t));
	return out;
}

PackedByteArray PaintNative::get_height_bytes(Rect2i rect) const {
	rect = rect.intersection(Rect2i(0, 0, stroke.width(), stroke.height()));
	PackedByteArray bytes;
	if (!rect.has_area()) return bytes;
	bytes.resize(int64_t(rect.size.x) * rect.size.y);
	uint8_t *out = bytes.ptrw();
	for (int y = 0; y < rect.size.y; ++y) {
		const int start = (rect.position.y + y) * stroke.width() + rect.position.x;
		std::copy_n(stroke.after().data() + start, rect.size.x, out + y * rect.size.x);
	}
	return bytes;
}

PackedInt32Array PaintNative::apply_patch(PackedInt32Array heights, Vector2i size, Rect2i rect, const PackedInt32Array &values) const {
	if (size.x <= 0 || size.y <= 0 || int64_t(size.x) * size.y != heights.size() || !rect.has_area() ||
			!Rect2i(Vector2i(), size).encloses(rect) || int64_t(rect.size.x) * rect.size.y != values.size()) return heights;
	int32_t *out = heights.ptrw();
	const int32_t *src = values.ptr();
	for (int y = 0; y < rect.size.y; ++y) {
		std::memcpy(out + (rect.position.y + y) * size.x + rect.position.x, src + y * rect.size.x, rect.size.x * sizeof(int32_t));
	}
	return heights;
}

int PaintNative::preview(int original, int sea, double selection, const Dictionary &options) const {
	const vx::PaintTip tip(settings(options));
	const Vector2 offset = options.get("sample_offset", Vector2());
	return tip.blend(original, sea, tip.settings().flow * tip.weight(offset.x, offset.y), selection);
}

} // namespace godot
