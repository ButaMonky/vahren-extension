// MMD の物理（剛体とジョイント）を Bullet で動かす中心。Godot に頼らない普通の C++。
// 値はすべて MMD の座標と単位のまま（変換は GDScript 側の骨の計算と同じ所でする）。
// 姿勢は「3×3 の回転（行ごと）＋位置」の 12 個の数で受け渡す。
#pragma once

#include <memory>
#include <vector>

class btDefaultCollisionConfiguration;
class btCollisionDispatcher;
class btBroadphaseInterface;
class btSequentialImpulseConstraintSolver;
class btDiscreteDynamicsWorld;
class btCollisionShape;
class btRigidBody;
class btMotionState;
class btTypedConstraint;

namespace vx {

struct MmdXf {
	float basis[9] = { 1, 0, 0, 0, 1, 0, 0, 0, 1 };  // 行ごと
	float origin[3] = { 0, 0, 0 };
};

struct MmdBodyDesc {
	int shape = 0;            // 0 球（半径＝size[0]）・1 箱（半分の大きさ）・2 カプセル（半径 size[0]、高さ size[1]）
	float size[3] = { 1, 1, 1 };
	MmdXf world;              // 始めの全体の姿勢
	float mass = 1;
	float linear_damping = 0, angular_damping = 0, restitution = 0, friction = 0.5f;
	bool kinematic = true;    // 骨に付いて動く（物理で動かない）
	int group = 0;            // 0〜15
	int mask = 0xFFFF;        // ぶつかる相手のグループ（ビット）
};

struct MmdJointDesc {
	int a = -1, b = -1;
	MmdXf world;
	float move_lower[3] = {}, move_upper[3] = {}, rotate_lower[3] = {}, rotate_upper[3] = {};
	float spring_move[3] = {}, spring_rotate[3] = {};
};

struct MmdWorldOptions {
	float gravity[3] = { 0, -98.0f, 0 };  // MMD の重力（9.8 × 10。MMD を読む他のプログラムと同じ値）
	bool ground = true;                    // 高さ 0 の床
	float fixed_step = 1.0f / 120.0f;      // 1 回の計算の時間
	int max_substeps = 12;
};

class MmdPhysics {
public:
	MmdPhysics();
	~MmdPhysics();
	MmdPhysics(const MmdPhysics &) = delete;
	MmdPhysics &operator=(const MmdPhysics &) = delete;

	bool setup(const std::vector<MmdBodyDesc> &bodies, const std::vector<MmdJointDesc> &joints, const MmdWorldOptions &options);
	void clear();
	int body_count() const { return int(bodies_.size()); }
	// 骨に付いて動く剛体の、次の計算での姿勢。
	void set_kinematic(int index, const MmdXf &xf);
	// すべての剛体をこの姿勢に置き、速さを 0 にする（時間を巻き戻したとき）。
	void reset(const std::vector<MmdXf> &xfs);
	// dt 秒すすめる（中では fixed_step ごとに計算する。同じ dt の並びなら同じ結果）。
	void step(float dt);
	MmdXf get_transform(int index) const;

private:
	struct Body;
	std::unique_ptr<btDefaultCollisionConfiguration> config_;
	std::unique_ptr<btCollisionDispatcher> dispatcher_;
	std::unique_ptr<btBroadphaseInterface> broadphase_;
	std::unique_ptr<btSequentialImpulseConstraintSolver> solver_;
	std::unique_ptr<btDiscreteDynamicsWorld> world_;
	std::vector<std::unique_ptr<Body>> bodies_;
	std::vector<std::unique_ptr<btTypedConstraint>> joints_;
	std::unique_ptr<btCollisionShape> ground_shape_;
	std::unique_ptr<btMotionState> ground_motion_;
	std::unique_ptr<btRigidBody> ground_;
	MmdWorldOptions options_;
	float pending_ = 0;
};

} // namespace vx
