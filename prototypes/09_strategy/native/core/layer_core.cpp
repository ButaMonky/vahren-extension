#include "layer_core.h"

#include <algorithm>

namespace vx {

double compose_height(PaintMode mode, double lower, double upper, double sea, double alpha) {
	double mixed = upper;
	switch (mode) {
		case PaintMode::Lighten: mixed = std::max(lower, upper); break;
		case PaintMode::Darken: mixed = std::min(lower, upper); break;
		case PaintMode::Add: mixed = lower + upper - sea; break;
		case PaintMode::Subtract: mixed = lower - (upper - sea); break;
		case PaintMode::Multiply: mixed = sea + (lower - sea) * (1.0 + (upper - sea) / 32.0); break;
		default: break;
	}
	return std::clamp(lower + (mixed - lower) * alpha, 0.0, 255.0);
}

void compose_normal_row(double *row, const float *upper, const float *mask, double opacity, int count) {
	for (int x = 0; x < count; ++x) {
		const double alpha = mask ? mask[x] * opacity : opacity;
		if (alpha > 0.0) row[x] = std::clamp(row[x] + (upper[x] - row[x]) * alpha, 0.0, 255.0);
	}
}

bool covers_terrain(double alpha) { return alpha >= 0.5; }

float paint_influence(float original, double strength, bool erase) {
	return static_cast<float>(erase ? original * (1.0 - strength) : original + strength * (1.0 - original));
}

}
