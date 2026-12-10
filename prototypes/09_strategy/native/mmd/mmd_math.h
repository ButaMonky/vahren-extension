// MMD の骨の計算に使う小さな数学（Godot の Vector3・Quaternion・Basis・Transform3D と同じ式）。
// GDScript 版（mmd_bone_solver.gd）と同じ答えになるよう、Godot の中の計算の手順をそのまま写している。
#pragma once

#include <cmath>

namespace vx::mmd {

struct V3 {
	float x = 0, y = 0, z = 0;
	V3() {}
	V3(float a, float b, float c) : x(a), y(b), z(c) {}
	V3 operator+(const V3 &o) const { return V3(x + o.x, y + o.y, z + o.z); }
	V3 operator-(const V3 &o) const { return V3(x - o.x, y - o.y, z - o.z); }
	V3 operator*(float s) const { return V3(x * s, y * s, z * s); }
	V3 &operator+=(const V3 &o) { x += o.x; y += o.y; z += o.z; return *this; }
	float operator[](int i) const { return i == 0 ? x : (i == 1 ? y : z); }
	float dot(const V3 &o) const { return x * o.x + y * o.y + z * o.z; }
	V3 cross(const V3 &o) const { return V3(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x); }
	float length() const { return std::sqrt(x * x + y * y + z * z); }
	V3 normalized() const {
		float l = x * x + y * y + z * z;
		if (l == 0) return V3();
		l = std::sqrt(l);
		return V3(x / l, y / l, z / l);
	}
	float distance_to(const V3 &o) const { return (*this - o).length(); }
};

struct Q {
	float x = 0, y = 0, z = 0, w = 1;
	Q() {}
	Q(float a, float b, float c, float d) : x(a), y(b), z(c), w(d) {}
	// 軸と角度（Godot の Quaternion(axis, angle)）
	static Q axis_angle(const V3 &axis, float angle) {
		float d = axis.length();
		if (d == 0) return Q(0, 0, 0, 0);
		float s = std::sin(angle * 0.5f) / d;
		return Q(axis.x * s, axis.y * s, axis.z * s, std::cos(angle * 0.5f));
	}
	Q operator*(const Q &q) const {
		return Q(w * q.x + x * q.w + y * q.z - z * q.y,
				w * q.y + y * q.w + z * q.x - x * q.z,
				w * q.z + z * q.w + x * q.y - y * q.x,
				w * q.w - x * q.x - y * q.y - z * q.z);
	}
	float dot(const Q &q) const { return x * q.x + y * q.y + z * q.z + w * q.w; }
	float length_squared() const { return dot(*this); }
	Q normalized() const {
		float k = 1.0f / std::sqrt(length_squared());  // Godot と同じく、逆数を掛ける
		return Q(x * k, y * k, z * k, w * k);
	}
	Q inverse() const { return Q(-x, -y, -z, w); }
	Q slerp(const Q &to, float weight) const {
		Q to1;
		float cosom = dot(to);
		if (cosom < 0.0f) {
			cosom = -cosom;
			to1 = Q(-to.x, -to.y, -to.z, -to.w);
		} else {
			to1 = to;
		}
		float scale0, scale1;
		if ((1.0f - cosom) > 0.00001f) {
			float omega = std::acos(cosom);
			float sinom = std::sin(omega);
			scale0 = std::sin((1.0 - weight) * omega) / sinom;
			scale1 = std::sin(weight * omega) / sinom;
		} else {
			scale0 = 1.0f - weight;
			scale1 = weight;
		}
		return Q(scale0 * x + scale1 * to1.x, scale0 * y + scale1 * to1.y, scale0 * z + scale1 * to1.z, scale0 * w + scale1 * to1.w);
	}
};

struct M3 {
	float r[3][3] = { { 1, 0, 0 }, { 0, 1, 0 }, { 0, 0, 1 } };
	M3() {}
	explicit M3(const Q &q) {
		float d = q.length_squared();
		float s = 2.0f / d;
		float xs = q.x * s, ys = q.y * s, zs = q.z * s;
		float wx = q.w * xs, wy = q.w * ys, wz = q.w * zs;
		float xx = q.x * xs, xy = q.x * ys, xz = q.x * zs;
		float yy = q.y * ys, yz = q.y * zs, zz = q.z * zs;
		set(1.0f - (yy + zz), xy - wz, xz + wy,
				xy + wz, 1.0f - (xx + zz), yz - wx,
				xz - wy, yz + wx, 1.0f - (xx + yy));
	}
	void set(float a, float b, float c, float d, float e, float f, float g, float h, float i) {
		r[0][0] = a; r[0][1] = b; r[0][2] = c;
		r[1][0] = d; r[1][1] = e; r[1][2] = f;
		r[2][0] = g; r[2][1] = h; r[2][2] = i;
	}
	V3 xform(const V3 &v) const {
		return V3(r[0][0] * v.x + r[0][1] * v.y + r[0][2] * v.z,
				r[1][0] * v.x + r[1][1] * v.y + r[1][2] * v.z,
				r[2][0] * v.x + r[2][1] * v.y + r[2][2] * v.z);
	}
	M3 operator*(const M3 &m) const {
		M3 o;
		for (int i = 0; i < 3; i++) {
			for (int j = 0; j < 3; j++) {
				o.r[i][j] = r[i][0] * m.r[0][j] + r[i][1] * m.r[1][j] + r[i][2] * m.r[2][j];
			}
		}
		return o;
	}
	// Godot の Basis::inverse（余因子）
	M3 inverse() const {
#define CF(r1, c1, r2, c2) (r[r1][c1] * r[r2][c2] - r[r1][c2] * r[r2][c1])
		float co[3] = { CF(1, 1, 2, 2), CF(1, 2, 2, 0), CF(1, 0, 2, 1) };
		float det = r[0][0] * co[0] + r[0][1] * co[1] + r[0][2] * co[2];
		float s = 1.0f / det;
		M3 o;
		o.set(co[0] * s, CF(0, 2, 2, 1) * s, CF(0, 1, 1, 2) * s,
				co[1] * s, CF(0, 0, 2, 2) * s, CF(0, 2, 1, 0) * s,
				co[2] * s, CF(0, 1, 2, 0) * s, CF(0, 0, 1, 1) * s);
#undef CF
		return o;
	}
	// Godot の Basis::get_quaternion（回転の行列から）
	Q quaternion() const {
		float trace = r[0][0] + r[1][1] + r[2][2];
		float t[4];
		if (trace > 0.0f) {
			float s = std::sqrt(trace + 1.0f);
			t[3] = s * 0.5f;
			s = 0.5f / s;
			t[0] = (r[2][1] - r[1][2]) * s;
			t[1] = (r[0][2] - r[2][0]) * s;
			t[2] = (r[1][0] - r[0][1]) * s;
		} else {
			int i = r[0][0] < r[1][1] ? (r[1][1] < r[2][2] ? 2 : 1) : (r[0][0] < r[2][2] ? 2 : 0);
			int j = (i + 1) % 3;
			int k = (i + 2) % 3;
			float s = std::sqrt(r[i][i] - r[j][j] - r[k][k] + 1.0f);
			t[i] = s * 0.5f;
			s = 0.5f / s;
			t[3] = (r[k][j] - r[j][k]) * s;
			t[j] = (r[j][i] + r[i][j]) * s;
			t[k] = (r[k][i] + r[i][k]) * s;
		}
		return Q(t[0], t[1], t[2], t[3]);
	}
	// Godot の Basis::orthonormalized（列をグラム・シュミットで直交にそろえる）
	M3 orthonormalized() const {
		V3 x(r[0][0], r[1][0], r[2][0]), y(r[0][1], r[1][1], r[2][1]), z(r[0][2], r[1][2], r[2][2]);
		x = x.normalized();
		y = (y - x * x.dot(y)).normalized();
		z = (z - x * x.dot(z) - y * y.dot(z)).normalized();
		M3 m;
		m.set(x.x, y.x, z.x, x.y, y.y, z.y, x.z, y.z, z.z);
		return m;
	}
	// Godot の Basis::get_rotation_quaternion（列を直交にそろえてから）
	Q rotation_quaternion() const {
		V3 x(r[0][0], r[1][0], r[2][0]), y(r[0][1], r[1][1], r[2][1]), z(r[0][2], r[1][2], r[2][2]);
		x = x.normalized();
		y = (y - x * x.dot(y)).normalized();
		z = (z - x * x.dot(z) - y * y.dot(z)).normalized();
		M3 m;
		m.set(x.x, y.x, z.x, x.y, y.y, z.y, x.z, y.z, z.z);
		float det = m.r[0][0] * (m.r[1][1] * m.r[2][2] - m.r[2][1] * m.r[1][2]) - m.r[1][0] * (m.r[0][1] * m.r[2][2] - m.r[2][1] * m.r[0][2]) + m.r[2][0] * (m.r[0][1] * m.r[1][2] - m.r[1][1] * m.r[0][2]);
		if (det < 0) {
			for (auto &row : m.r) {
				for (float &v : row) v = -v;
			}
		}
		return m.quaternion();
	}
	// Godot の get_euler(EULER_ORDER_XYZ)
	V3 euler_xyz() const {
		V3 e;
		float sy = r[0][2];
		const float pi = 3.14159265358979323846f;
		if (sy < 1.0f - 0.00001f) {
			if (sy > -(1.0f - 0.00001f)) {
				if (r[1][0] == 0 && r[0][1] == 0 && r[1][2] == 0 && r[2][1] == 0 && r[1][1] == 1) {
					e.x = 0;
					e.y = std::atan2(r[0][2], r[0][0]);
					e.z = 0;
				} else {
					e.x = std::atan2(-r[1][2], r[2][2]);
					e.y = std::asin(sy);
					e.z = std::atan2(-r[0][1], r[0][0]);
				}
			} else {
				e.x = std::atan2(r[2][1], r[1][1]);
				e.y = -pi / 2.0f;
				e.z = 0;
			}
		} else {
			e.x = std::atan2(r[2][1], r[1][1]);
			e.y = pi / 2.0f;
			e.z = 0;
		}
		return e;
	}
	// Godot の Basis::from_euler(e, EULER_ORDER_XYZ) = X × (Y × Z)
	static M3 from_euler_xyz(const V3 &e) {
		float c = std::cos(e.x), s = std::sin(e.x);
		M3 xm;
		xm.set(1, 0, 0, 0, c, -s, 0, s, c);
		c = std::cos(e.y);
		s = std::sin(e.y);
		M3 ym;
		ym.set(c, 0, s, 0, 1, 0, -s, 0, c);
		c = std::cos(e.z);
		s = std::sin(e.z);
		M3 zm;
		zm.set(c, -s, 0, s, c, 0, 0, 0, 1);
		return xm * (ym * zm);
	}
};

struct X {
	M3 b;
	V3 o;
	X() {}
	X(const M3 &basis, const V3 &origin) : b(basis), o(origin) {}
	X operator*(const X &t) const { return X(b * t.b, b.xform(t.o) + o); }
	V3 xform(const V3 &v) const { return b.xform(v) + o; }
	X affine_inverse() const {
		M3 inv = b.inverse();
		V3 t = inv.xform(o);
		return X(inv, V3(-t.x, -t.y, -t.z));
	}
};

} // namespace vx::mmd
