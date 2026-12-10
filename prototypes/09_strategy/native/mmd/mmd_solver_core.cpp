#include "mmd_solver_core.h"

#include <algorithm>
#include <limits>
#include <tuple>

namespace vx::mmd {

namespace {
const float LIMIT_EPSILON = 1e-4f;

float clampf(float v, float lo, float hi) { return v < lo ? lo : (v > hi ? hi : v); }
}  // namespace

void BoneSolver::setup(const std::vector<BoneDesc> &bones, const std::vector<MorphDesc> &morphs) {
	bones_ = bones;
	morphs_ = morphs;
	int n = int(bones_.size());
	for (BoneDesc &b : bones_) {
		if (b.parent < 0 || b.parent >= n) b.parent = -1;
	}
	for (int i = 0; i < n; i++) {
		if (bones_[i].parent == i) bones_[i].parent = -1;
	}
	rest_local_.assign(n, V3());
	children_.assign(n, {});
	for (int i = 0; i < n; i++) {
		int p = bones_[i].parent;
		rest_local_[i] = bones_[i].position - (p >= 0 ? bones_[p].position : V3());
		if (p >= 0) children_[p].push_back(i);
	}
	order_.resize(n);
	for (int i = 0; i < n; i++) order_[i] = i;
	std::stable_sort(order_.begin(), order_.end(), [this](int a, int b) {
		return std::make_tuple(bones_[a].after_physics ? 1 : 0, bones_[a].layer, a) < std::make_tuple(bones_[b].after_physics ? 1 : 0, bones_[b].layer, b);
	});
	split_ = n;
	for (int k = 0; k < n; k++) {
		if (bones_[order_[k]].after_physics) {
			split_ = k;
			break;
		}
	}
	local_xf.assign(n, X());
	global_xf.assign(n, X());
	user_move_.assign(n, V3());
	user_rotate_.assign(n, Q());
	anim_move_.assign(n, V3());
	append_move_.assign(n, V3());
	anim_rotate_.assign(n, Q());
	ik_rotate_.assign(n, Q());
	append_rotate_.assign(n, Q());
	ik_enabled_.assign(n, 1);
	morph_weights_.assign(morphs_.size(), 0.0f);
}

void BoneSolver::clear_pose() {
	std::fill(user_move_.begin(), user_move_.end(), V3());
	std::fill(user_rotate_.begin(), user_rotate_.end(), Q());
}

void BoneSolver::set_bone(int index, const V3 &move, const Q &rotate) {
	if (index < 0 || index >= count()) return;
	user_move_[index] = move;
	user_rotate_[index] = rotate.normalized();
}

void BoneSolver::set_morph_weights(const std::vector<float> &weights) {
	morph_weights_.assign(morphs_.size(), 0.0f);
	for (size_t i = 0; i < weights.size() && i < morphs_.size(); i++) morph_weights_[i] = weights[i];
}

void BoneSolver::set_ik_enabled(int bone, bool on) {
	if (bone >= 0 && bone < count()) ik_enabled_[bone] = on ? 1 : 0;
}

void BoneSolver::clear_ik_enabled() { std::fill(ik_enabled_.begin(), ik_enabled_.end(), 1); }

void BoneSolver::solve_before_physics() {
	int n = count();
	for (int i = 0; i < n; i++) {
		anim_move_[i] = user_move_[i];
		Q q = user_rotate_[i];
		if (bones_[i].has_fixed_axis) q = twist(q, bones_[i].fixed_axis.normalized());
		anim_rotate_[i] = q;
		ik_rotate_[i] = Q();
		append_rotate_[i] = Q();
		append_move_[i] = V3();
	}
	apply_bone_morphs();
	for (int k = 0; k < split_; k++) solve_bone(order_[k]);
}

void BoneSolver::solve_after_physics() {
	for (int k = split_; k < count(); k++) solve_bone(order_[k]);
}

void BoneSolver::apply_physics(const std::vector<int> &driven, const std::vector<X> &globals) {
	std::vector<char> is_driven(count(), 0);
	for (size_t k = 0; k < driven.size() && k < globals.size(); k++) {
		int b = driven[k];
		if (b < 0 || b >= count()) continue;
		global_xf[b] = globals[k];
		is_driven[b] = 1;
	}
	for (int k = 0; k < split_; k++) {
		int i = order_[k];
		if (is_driven[i]) {
			int p = bones_[i].parent;
			local_xf[i] = p >= 0 ? global_xf[p].affine_inverse() * global_xf[i] : global_xf[i];
		} else {
			update_global(i);
		}
	}
}

void BoneSolver::solve_bone(int i) {
	update_append(i);
	update_local(i);
	update_global(i);
	if (bones_[i].has_ik && ik_enabled_[i]) solve_ik(i);
}

void BoneSolver::apply_bone_morphs() {
	std::vector<std::vector<std::pair<const BoneMorphOffset *, float>>> collected(count());
	for (size_t mi = 0; mi < morphs_.size(); mi++) {
		float w = morph_weights_[mi];
		if (w != 0.0f) collect_bone_morph(int(mi), w, collected, 0);
	}
	for (int b = 0; b < count(); b++) {
		for (auto &entry : collected[b]) {
			const BoneMorphOffset &o = *entry.first;
			float w = entry.second;
			anim_move_[b] += o.move * w;
			anim_rotate_[b] = anim_rotate_[b] * Q().slerp(o.rotate.normalized(), clampf(w, 0.0f, 1.0f));
		}
	}
}

void BoneSolver::collect_bone_morph(int index, float weight, std::vector<std::vector<std::pair<const BoneMorphOffset *, float>>> &out, int depth) {
	if (depth > 8 || index < 0 || index >= int(morphs_.size())) return;
	const MorphDesc &m = morphs_[index];
	if (m.kind == 1) {
		for (const BoneMorphOffset &o : m.bones) {
			if (o.bone >= 0 && o.bone < count()) out[o.bone].push_back({ &o, weight });
		}
	} else if (m.kind == 2) {
		for (auto &g : m.group) collect_bone_morph(g.first, weight * g.second, out, depth + 1);
	}
}

void BoneSolver::update_append(int i) {
	const BoneDesc &b = bones_[i];
	if (!b.has_append) return;
	int src = b.append_parent;
	if (src < 0 || src >= count() || src == i) return;
	const BoneDesc &sb = bones_[src];
	if (b.append_rotate) {
		Q q;
		if (b.append_local) {
			q = anim_rotate_[src];
		} else if (sb.has_append) {
			q = append_rotate_[src] * anim_rotate_[src];
		} else {
			q = anim_rotate_[src];
		}
		q = ik_rotate_[src] * q;
		append_rotate_[i] = scale_rotation(q, b.append_ratio);
	}
	if (b.append_translate) {
		V3 t;
		if (b.append_local) {
			t = anim_move_[src];
		} else if (sb.has_append) {
			t = append_move_[src] + anim_move_[src];
		} else {
			t = anim_move_[src];
		}
		append_move_[i] = t * b.append_ratio;
	}
}

void BoneSolver::update_local(int i) {
	Q q = ik_rotate_[i] * anim_rotate_[i] * append_rotate_[i];
	local_xf[i] = X(M3(q.normalized()), rest_local_[i] + anim_move_[i] + append_move_[i]);
}

void BoneSolver::update_global(int i) {
	int p = bones_[i].parent;
	global_xf[i] = p >= 0 ? global_xf[p] * local_xf[i] : local_xf[i];
}

void BoneSolver::update_subtree(int i) {
	update_local(i);
	update_global(i);
	std::vector<int> stack(children_[i]);
	while (!stack.empty()) {
		int c = stack.back();
		stack.pop_back();
		update_global(c);
		stack.insert(stack.end(), children_[c].begin(), children_[c].end());
	}
}

void BoneSolver::solve_ik(int ik_bone) {
	const BoneDesc &b = bones_[ik_bone];
	int target = b.ik_target;
	if (target < 0 || target >= count()) return;
	float limit_angle = b.ik_limit;
	int loops = std::min(std::max(b.ik_loop, 1), 255);
	std::vector<double> plane_angles(count(), 0.0);
	for (const IkLink &link : b.links) {
		if (link.bone >= 0 && link.bone < count()) {
			ik_rotate_[link.bone] = Q();
			plane_angles[link.bone] = 0.0;
			update_subtree(link.bone);
		}
	}
	double best = std::numeric_limits<double>::infinity();
	std::vector<std::pair<int, Q>> saved;
	for (int iteration = 0; iteration < loops; iteration++) {
		ccd_step(ik_bone, target, b.links, limit_angle, iteration, plane_angles);
		double dist = global_xf[ik_bone].o.distance_to(global_xf[target].o);
		if (dist < best) {
			best = dist;
			saved.clear();
			for (const IkLink &link : b.links) {
				if (link.bone >= 0 && link.bone < count()) saved.push_back({ link.bone, ik_rotate_[link.bone] });
			}
		} else {
			// 遠くなったら、いちばん近かった時に戻して終わる。
			for (auto &s : saved) ik_rotate_[s.first] = s.second;
			for (const IkLink &link : b.links) {
				if (link.bone >= 0 && link.bone < count()) update_subtree(link.bone);
			}
			break;
		}
		if (dist < 1e-4) break;
	}
}

void BoneSolver::ccd_step(int ik_bone, int target, const std::vector<IkLink> &links, float limit_angle, int iteration, std::vector<double> &plane_angles) {
	V3 ik_pos = global_xf[ik_bone].o;
	for (const IkLink &link : links) {
		int li = link.bone;
		if (li < 0 || li >= count() || li == target) continue;
		int axis_only = single_axis(link);
		if (axis_only >= 0) {
			solve_plane(li, target, ik_pos, link, axis_only, limit_angle, iteration, plane_angles);
			continue;
		}
		X inv = global_xf[li].affine_inverse();
		V3 to_ik = inv.xform(ik_pos).normalized();
		V3 to_target = inv.xform(global_xf[target].o).normalized();
		double dot = std::min(std::max(double(to_target.dot(to_ik)), -1.0), 1.0);
		double angle = std::min(std::acos(dot), double(limit_angle));
		if (angle < 1e-3) continue;
		V3 axis = to_target.cross(to_ik);
		if (axis.length() < 1e-8f) continue;
		Q rot = Q::axis_angle(axis.normalized(), float(angle));
		Q chain = ik_rotate_[li] * anim_rotate_[li] * rot;
		if (link.limited) chain = limit_euler(chain, link.lower, link.upper);
		ik_rotate_[li] = (chain * anim_rotate_[li].inverse()).normalized();
		update_subtree(li);
	}
}

int BoneSolver::single_axis(const IkLink &link) const {
	if (!link.limited) return -1;
	int found = -1, n = 0;
	for (int k = 0; k < 3; k++) {
		if (std::fabs(link.lower[k]) > LIMIT_EPSILON || std::fabs(link.upper[k]) > LIMIT_EPSILON) {
			if (found < 0) found = k;
			n++;
		}
	}
	return n == 1 ? found : -1;
}

void BoneSolver::solve_plane(int li, int target, const V3 &ik_pos, const IkLink &link, int axis_index, float limit_angle, int iteration, std::vector<double> &plane_angles) {
	V3 axis(axis_index == 0 ? 1.0f : 0.0f, axis_index == 1 ? 1.0f : 0.0f, axis_index == 2 ? 1.0f : 0.0f);
	X inv = global_xf[li].affine_inverse();
	V3 to_ik = inv.xform(ik_pos).normalized();
	V3 to_target = inv.xform(global_xf[target].o).normalized();
	double dot = std::min(std::max(double(to_target.dot(to_ik)), -1.0), 1.0);
	double angle = std::min(std::acos(dot), double(limit_angle));
	if (angle < 1e-3) return;
	double lo = link.lower[axis_index];
	double hi = link.upper[axis_index];
	double current = plane_angles[li];
	double best_angle = current;
	double best_dist = std::numeric_limits<double>::infinity();
	for (double sign : { 1.0, -1.0 }) {
		double next = current + angle * sign;
		if (iteration == 0 && (next < lo || next > hi)) next = current - angle * sign;
		next = std::min(std::max(next, lo), hi);
		Q q = Q::axis_angle(axis, float(next));
		X test_local(M3((q * anim_rotate_[li] * append_rotate_[li]).normalized()), local_xf[li].o);
		int p = bones_[li].parent;
		X test_global = p >= 0 ? global_xf[p] * test_local : test_local;
		V3 tip = test_global.xform(global_xf[li].affine_inverse().xform(global_xf[target].o));
		double d = tip.distance_to(ik_pos);
		if (d < best_dist) {
			best_dist = d;
			best_angle = next;
		}
	}
	plane_angles[li] = best_angle;
	ik_rotate_[li] = Q::axis_angle(axis, float(best_angle));
	update_subtree(li);
}

Q BoneSolver::limit_euler(const Q &q, const V3 &lower, const V3 &upper) {
	V3 e = M3(q.normalized()).euler_xyz();
	e = V3(clampf(e.x, lower.x, upper.x), clampf(e.y, lower.y, upper.y), clampf(e.z, lower.z, upper.z));
	return M3::from_euler_xyz(e).rotation_quaternion();
}

Q BoneSolver::twist(const Q &q, const V3 &axis) {
	V3 v(q.x, q.y, q.z);
	V3 p = axis * v.dot(axis);
	Q t(p.x, p.y, p.z, q.w);
	return t.length_squared() > 1e-12f ? t.normalized() : Q();
}

Q BoneSolver::scale_rotation(const Q &q, float ratio) {
	if (ratio >= 0.0f) return Q().slerp(q, ratio);
	return Q().slerp(q.inverse(), -ratio);
}

} // namespace vx::mmd
