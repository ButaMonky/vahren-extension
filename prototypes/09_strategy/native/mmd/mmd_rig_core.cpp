#include "mmd_rig_core.h"

namespace vx::mmd {

namespace {

MmdXf to_phys(const X &x) {
	MmdXf o;
	for (int r = 0; r < 3; r++) {
		for (int c = 0; c < 3; c++) o.basis[r * 3 + c] = x.b.r[r][c];
	}
	o.origin[0] = x.o.x;
	o.origin[1] = x.o.y;
	o.origin[2] = x.o.z;
	return o;
}

X from_phys(const MmdXf &x) {
	M3 b;
	b.set(x.basis[0], x.basis[1], x.basis[2], x.basis[3], x.basis[4], x.basis[5], x.basis[6], x.basis[7], x.basis[8]);
	return X(b, V3(x.origin[0], x.origin[1], x.origin[2]));
}

X target(const BoneSolver &solver, const RigBinding &rig, size_t i) {
	int b = rig.bones[i];
	return b >= 0 && b < solver.count() ? solver.global_xf[b] * rig.offsets[i] : rig.rest[i];
}

} // namespace

void step_rig(MmdPhysics &physics, BoneSolver &solver, const RigBinding &rig, float dt, bool reset) {
	size_t n = rig.bones.size();
	if (reset) {
		std::vector<MmdXf> list;
		for (size_t i = 0; i < n; i++) list.push_back(to_phys(target(solver, rig, i)));
		physics.reset(list);
	}
	for (size_t i = 0; i < n; i++) {
		if (rig.kinds[i] == 0) physics.set_kinematic(int(i), to_phys(target(solver, rig, i)));
	}
	if (dt > 0.0f) physics.step(dt);
	// 剛体の番号の順に骨へ書く（ふつう親の剛体が先）。骨位置合わせは「今の親 × 動きで付けた局所の姿勢」の位置。
	std::vector<X> &globals = solver.global_xf;
	for (size_t i = 0; i < n; i++) {
		int b = rig.bones[i];
		if (b < 0 || b >= solver.count() || rig.kinds[i] == 0) continue;
		X xf = from_phys(physics.get_transform(int(i))) * rig.inverse_offsets[i];
		if (rig.kinds[i] == 2) {
			int p = solver.parent(b);
			xf.o = p >= 0 ? (globals[p] * solver.local_xf[b]).o : solver.local_xf[b].o;
		}
		globals[b] = X(xf.b.orthonormalized(), xf.o);
	}
	std::vector<X> driven_globals;
	for (int b : rig.driven) driven_globals.push_back(globals[b]);
	solver.apply_physics(rig.driven, driven_globals);
}

} // namespace vx::mmd
