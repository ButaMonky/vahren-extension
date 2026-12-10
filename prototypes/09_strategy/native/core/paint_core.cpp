#include "paint_core.h"
#include "layer_core.h"

#include <algorithm>
#include <cmath>
#include <limits>

namespace vx {

void PaintRect::include(int cx, int cy) {
	if (empty()) { x = cx; y = cy; w = h = 1; return; }
	const int end_x = std::max(x + w, cx + 1);
	const int end_y = std::max(y + h, cy + 1);
	x = std::min(x, cx);
	y = std::min(y, cy);
	w = end_x - x;
	h = end_y - y;
}

void PaintRect::include(PaintRect other) {
	if (other.empty()) return;
	include(other.x, other.y);
	include(other.x + other.w - 1, other.y + other.h - 1);
}

PaintTip::PaintTip(PaintOptions p) : options(p) {
	options.diameter = std::max(0.01, p.diameter);
	options.hardness = std::clamp(p.hardness, 0.0, 1.0);
	options.opacity = std::clamp(p.opacity, 0.0, 1.0);
	options.flow = std::clamp(p.flow, 0.0, 1.0);
	options.factor = std::clamp(p.factor, 0.0, 4.0);
	options.step_limit = std::max(0.0, p.step_limit);
	options.aspect = std::clamp(p.aspect, 0.01, 100.0);
	const double radians = p.angle * (3.14159265358979323846 / 180.0);
	cos_angle = std::cos(radians);
	sin_angle = std::sin(radians);
	const double rx = options.diameter * 0.5 * std::min(1.0, options.aspect);
	const double ry = options.diameter * 0.5 / std::max(1.0, options.aspect);
	inv_x = 1.0 / rx;
	inv_y = 1.0 / ry;
	bound_x = std::abs(cos_angle) * rx + std::abs(sin_angle) * ry;
	bound_y = std::abs(sin_angle) * rx + std::abs(cos_angle) * ry;
	spacing = std::max(0.01, options.diameter * std::clamp(p.spacing, 0.01, 1000.0) / 100.0);
}

double PaintTip::weight(double dx, double dy) const {
	const double local_x = (cos_angle * dx + sin_angle * dy) * inv_x;
	const double local_y = (-sin_angle * dx + cos_angle * dy) * inv_y;
	const double x = std::abs(local_x), y = std::abs(local_y);
	double d;
	switch (options.shape) {
		case PaintShape::Square: d = std::max(x, y); break;
		case PaintShape::Diamond: d = x + y; break;
		case PaintShape::Star: d = std::hypot(x, y) / (0.70 + 0.30 * std::cos(5 * (std::atan2(local_y, local_x) + 1.5707963267948966))); break;
		case PaintShape::Rough: {
			const double angle = std::atan2(local_y, local_x);
			d = std::hypot(x, y) / (0.78 + 0.13 * std::cos(13 * angle) + 0.09 * std::cos(23 * angle)); break;
		}
		case PaintShape::Ring: d = std::abs(std::sqrt(x * x + y * y) - 0.75) * 4.0; break;
		default: d = std::sqrt(x * x + y * y); break;
	}
	if (d > 1.0 + 1e-12) return 0.0;
	if (options.tool == PaintTool::Pencil || options.tool == PaintTool::Ink || options.hardness >= 1.0 || d <= options.hardness) return 1.0;
	const double t = std::clamp((d - options.hardness) / (1.0 - options.hardness), 0.0, 1.0);
	return 1.0 - t * t * (3.0 - 2.0 * t);
}

int PaintTip::blend(int original, int sea, double coverage, double selection) const {
	const double a = coverage * options.opacity * std::clamp(selection, 0.0, 1.0);
	return static_cast<int>(std::lround(blend_height(original, sea, a)));
}

double PaintTip::blend_height(double original, int sea, double a) const {
	const double target = options.tool == PaintTool::Eraser ? 0.0 : options.target;
	double toward = target - original;
	if (options.tool != PaintTool::Eraser && options.step_limit > 0.0)
		toward = std::clamp(toward, -options.step_limit, options.step_limit);
	const double normal = original + toward * a;
	double result = normal;
	switch (options.tool == PaintTool::Eraser ? PaintMode::Normal : options.mode) {
		case PaintMode::Lighten: result = std::max(double(original), normal); break;
		case PaintMode::Darken: result = std::min(double(original), normal); break;
		case PaintMode::Add: result = original + (target - sea) * a; break;
		case PaintMode::Subtract: result = original - (target - sea) * a; break;
		case PaintMode::Multiply: result = sea + (original - sea) * (1.0 + (options.factor - 1.0) * a); break;
		default: break;
	}
	return std::clamp(result, 0.0, 255.0);
}

bool PaintStroke::begin(int w, int h, const int32_t *heights, int sea_level, const float *selection, PaintOptions options) {
	if (!heights || !initialize(w, h, sea_level, selection, options)) return false;
	original.assign(heights, heights + w * h);
	current = original;
	return true;
}

bool PaintStroke::begin_layer(int w, int h, const float *heights, const float *influence, int sea_level, const float *selection, PaintOptions options) {
	if (!heights || !initialize(w, h, sea_level, selection, options, true)) return false;
	original.clear();
	current.clear();
	start_heights = heights;
	start_influence = influence;
	rows.resize(h);
	return true;
}

const float *PaintStroke::layer_row(int y, bool influence, bool before) const {
	const float *src = influence ? start_influence : start_heights;
	if (!src || y < 0 || y >= height_) return nullptr;
	const auto &row = rows[y];
	if (before || row.heights.empty()) return src + y * width_;
	return influence ? row.influence.data() : row.heights.data();
}

bool PaintStroke::initialize(int w, int h, int sea_level, const float *selection, PaintOptions options, bool layer) {
	active = false;
	const int64_t n = int64_t(w) * h;
	if (w <= 0 || h <= 0 || n > std::numeric_limits<int>::max()) return false;
	width_ = w;
	height_ = h;
	sea = sea_level;
	tip = PaintTip(options);
	mask.clear();
	if (selection) mask.assign(selection, selection + n);
	rows.clear();
	start_heights = start_influence = nullptr;
	coverage.assign(layer ? 0 : n, 0.0);
	changed_event.assign(layer ? 0 : n, 0);
	mirror_weight.clear();
	mirror_cells.clear();
	if (options.mirror_x || options.mirror_y) mirror_weight.assign(n, 0.0);
	dabs = changes = 0;
	dirty = stroke_rect = {};
	active = true;
	anchored = false;
	event = 0;
	return true;
}

void PaintStroke::new_event() {
	dirty = {};
	changes = 0;
	if (++event == 0) {
		std::fill(changed_event.begin(), changed_event.end(), 0);
		for (auto &row : rows) std::fill(row.changed.begin(), row.changed.end(), 0);
		event = 1;
	}
}

void PaintStroke::paint_cell(int x, int y, double weight) {
	const int i = y * width_ + x;
	const double selection = mask.empty() ? 1.0 : std::clamp(double(mask[i]), 0.0, 1.0);
	const auto &options = tip.settings();
	const double dab = weight * options.opacity * selection;
	if (dab <= 0.0) return;
	LayerRow *row = start_heights ? &rows[y] : nullptr;
	if (row && row->heights.empty()) {
		const int offset = y * width_;
		row->heights.assign(start_heights + offset, start_heights + offset + width_);
		if (start_influence) row->influence.assign(start_influence + offset, start_influence + offset + width_);
		row->coverage.resize(width_);
		row->changed.resize(width_);
	}
	double &covered = row ? row->coverage[x] : coverage[i];
	const double old = covered;
	double strength = std::max(old, dab);
	if (options.incremental) {
		if (options.tool != PaintTool::Eraser && (options.mode == PaintMode::Add || options.mode == PaintMode::Subtract))
			strength = old + dab;
		else if (options.tool != PaintTool::Eraser && options.mode == PaintMode::Multiply && options.factor != 1.0)
			strength = ((1.0 + (options.factor - 1.0) * old) * (1.0 + (options.factor - 1.0) * dab) - 1.0) / (options.factor - 1.0);
		else
			strength = old + (1.0 - old) * dab;
	}
	if (strength <= old) return;
	covered = strength;
	if (!row) {
		const int h = static_cast<int>(std::lround(tip.blend_height(original[i], sea, strength)));
		if (h == current[i]) return;
		current[i] = h;
	} else if (!start_influence) {
		const float h = static_cast<float>(std::lround(tip.blend_height(start_heights[i], sea, strength)));
		if (h == row->heights[x]) return;
		row->heights[x] = h;
	} else {
		if (strength <= 0.0) return;
		const bool erase = tip.settings().tool == PaintTool::Eraser;
		const float a = paint_influence(start_influence[i], std::min(1.0, strength), erase);
		const double base = start_influence[i] > 0 ? start_heights[i] : sea;
		const float h = erase ? start_heights[i] : static_cast<float>(tip.blend_height(base, sea, strength));
		if (h == row->heights[x] && a == row->influence[x]) return;
		row->heights[x] = h;
		row->influence[x] = a;
	}
	dirty.include(x, y);
	auto &last_event = row ? row->changed[x] : changed_event[i];
	if (last_event != event) {
		last_event = event;
		++changes;
	}
}

// 対称軸にまたがる筆先は、鏡像どうしの最大値を一度だけ重ねる。
void PaintStroke::stamp_copy(double x, double y, bool flip_x, bool flip_y, bool combine) {
	const int x0 = static_cast<int>(std::clamp(std::ceil(x - tip.x_extent() - 0.5 - 1e-10), 0.0, double(width_)));
	const int y0 = static_cast<int>(std::clamp(std::ceil(y - tip.y_extent() - 0.5 - 1e-10), 0.0, double(height_)));
	const int x1 = static_cast<int>(std::clamp(std::floor(x + tip.x_extent() - 0.5 + 1e-10) + 1, 0.0, double(width_)));
	const int y1 = static_cast<int>(std::clamp(std::floor(y + tip.y_extent() - 0.5 + 1e-10) + 1, 0.0, double(height_)));
	for (int cy = y0; cy < y1; ++cy) {
		for (int cx = x0; cx < x1; ++cx) {
			const double dx = cx + 0.5 - x;
			const double dy = cy + 0.5 - y;
			const double w = tip.settings().flow * tip.weight(flip_x ? -dx : dx, flip_y ? -dy : dy);
			if (w <= 0.0) continue;
			if (!combine) {
				paint_cell(cx, cy, w);
				continue;
			}
			const int i = cy * width_ + cx;
			if (mirror_weight[i] == 0.0) mirror_cells.push_back(i);
			mirror_weight[i] = std::max(mirror_weight[i], w);
		}
	}
}

void PaintStroke::stamp(double x, double y) {
	++dabs;
	const PaintOptions &p = tip.settings();
	const bool mirrored = p.mirror_x || p.mirror_y;
	stamp_copy(x, y, false, false, mirrored);
	if (!mirrored) return;
	const double mx = 2.0 * p.center_x - x, my = 2.0 * p.center_y - y;
	if (p.mirror_x) stamp_copy(mx, y, true, false, true);
	if (p.mirror_y) stamp_copy(x, my, false, true, true);
	if (p.mirror_x && p.mirror_y) stamp_copy(mx, my, true, true, true);
	for (int i : mirror_cells) {
		paint_cell(i % width_, i / width_, mirror_weight[i]);
		mirror_weight[i] = 0.0;
	}
	mirror_cells.clear();
}

PaintRect PaintStroke::dab(double x, double y) {
	new_event();
	if (!active || !std::isfinite(x) || !std::isfinite(y)) return dirty;
	stamp(x, y);
	last_x = x;
	last_y = y;
	anchored = true;
	remaining = tip.step();
	stroke_rect.include(dirty);
	return dirty;
}

PaintRect PaintStroke::line(double x0, double y0, double x1, double y1) {
	new_event();
	if (!active || !std::isfinite(x0) || !std::isfinite(y0) || !std::isfinite(x1) || !std::isfinite(y1)) return dirty;
	if (!anchored || std::abs(last_x - x0) > 1e-6 || std::abs(last_y - y0) > 1e-6) {
		stamp(x0, y0);
		anchored = true;
		remaining = tip.step();
	}
	const double dx = x1 - x0, dy = y1 - y0;
	const double length = std::hypot(dx, dy);
	if (length > 0.0) {
		double distance = remaining;
		while (distance <= length + 1e-9) {
			const double t = std::min(distance / length, 1.0);
			stamp(x0 + dx * t, y0 + dy * t);
			distance += tip.step();
		}
		remaining = distance - length;
	}
	last_x = x1;
	last_y = y1;
	stroke_rect.include(dirty);
	return dirty;
}

PaintRect PaintStroke::end() {
	if (!active) return {};
	active = false;
	return stroke_rect;
}

} // namespace vx
