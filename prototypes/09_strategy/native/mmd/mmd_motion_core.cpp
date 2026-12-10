#include "mmd_motion_core.h"

#include <cmath>

namespace vx::mmd {

namespace {

// Godot の is_equal_approx（GDScript の浮動小数点数は倍精度）
bool approx(double a, double b) {
	if (a == b) return true;
	double tolerance = 0.00001 * std::fabs(a);
	if (tolerance < 0.00001) tolerance = 0.00001;
	return std::fabs(a - b) < tolerance;
}

double cubic(double c1, double c2, double s) {
	double r = 1.0 - s;
	return 3.0 * r * r * s * c1 + 3.0 * r * s * s * c2 + s * s * s;
}

double lerp(double a, double b, double w) { return a + (b - a) * w; }

// mmd_vmd.gd の _pair と同じ（前後のキーの番号）。
template <typename K>
void pair(const std::vector<K> &list, double frame, size_t &lo, size_t &hi) {
	if (frame <= double(list.front().frame)) {
		lo = hi = 0;
		return;
	}
	if (frame >= double(list.back().frame)) {
		lo = hi = list.size() - 1;
		return;
	}
	lo = 0;
	hi = list.size() - 1;
	while (hi - lo > 1) {
		size_t mid = (lo + hi) / 2;
		if (double(list[mid].frame) <= frame) {
			lo = mid;
		} else {
			hi = mid;
		}
	}
}

} // namespace

double Motion::bezier(const float p[4], double t) {
	if (approx(p[0], p[1]) && approx(p[2], p[3])) return t;
	double lo = 0.0, hi = 1.0, s = t;
	for (int i = 0; i < 24; i++) {
		double x = cubic(p[0], p[2], s);
		if (std::fabs(x - t) < 1e-5) break;
		if (x < t) {
			lo = s;
		} else {
			hi = s;
		}
		s = (lo + hi) * 0.5;
	}
	return cubic(p[1], p[3], s);
}

bool Motion::sample_bone(const BoneTrack &track, double frame, V3 &move, Q &rotate) const {
	if (track.keys.empty()) return false;
	size_t lo, hi;
	pair(track.keys, frame, lo, hi);
	const BoneKey &a = track.keys[lo];
	const BoneKey &b = track.keys[hi];
	if (lo == hi) {
		move = a.move;
		rotate = a.rotate;
		return true;
	}
	double t = (frame - double(a.frame)) / double(b.frame - a.frame);
	// 補間の曲線は「次の」キーが持つ
	move = V3(float(lerp(a.move.x, b.move.x, bezier(b.curves[0], t))),
			float(lerp(a.move.y, b.move.y, bezier(b.curves[1], t))),
			float(lerp(a.move.z, b.move.z, bezier(b.curves[2], t))));
	rotate = a.rotate.slerp(b.rotate, float(bezier(b.curves[3], t)));
	return true;
}

void Motion::apply_bones(BoneSolver &solver, double frame) const {
	for (const BoneTrack &track : bones) {
		if (track.bone < 0) continue;
		V3 move;
		Q rotate;
		if (sample_bone(track, frame, move, rotate)) solver.set_bone(track.bone, move, rotate);
	}
}

float Motion::sample_morph(int index, double frame) const {
	if (index < 0 || index >= int(morphs.size()) || morphs[index].empty()) return 0.0f;
	const std::vector<MorphKey> &list = morphs[index];
	size_t lo, hi;
	pair(list, frame, lo, hi);
	if (lo == hi) return list[lo].weight;
	return float(lerp(list[lo].weight, list[hi].weight, (frame - list[lo].frame) / double(list[hi].frame - list[lo].frame)));
}

} // namespace vx::mmd
