#include "mmd_physics_core.h"

#include <btBulletDynamicsCommon.h>

namespace vx {

namespace {

btTransform to_bt(const MmdXf &x) {
	btMatrix3x3 b(x.basis[0], x.basis[1], x.basis[2], x.basis[3], x.basis[4], x.basis[5], x.basis[6], x.basis[7], x.basis[8]);
	return btTransform(b, btVector3(x.origin[0], x.origin[1], x.origin[2]));
}

MmdXf from_bt(const btTransform &t) {
	MmdXf x;
	const btMatrix3x3 &b = t.getBasis();
	for (int r = 0; r < 3; r++) {
		for (int c = 0; c < 3; c++) {
			x.basis[r * 3 + c] = float(b[r][c]);
		}
	}
	x.origin[0] = float(t.getOrigin().x());
	x.origin[1] = float(t.getOrigin().y());
	x.origin[2] = float(t.getOrigin().z());
	return x;
}

// 骨に付いて動く剛体の姿勢を、Bullet が計算のたびに読みに来る。
// 1 コマのあいだの細かい計算では、前の姿勢から次の姿勢へ少しずつ動かす（急に飛ぶと周りの剛体を強くはじくため）。
class KinematicState : public btMotionState {
public:
	btTransform xf, from, to;
	explicit KinematicState(const btTransform &t) : xf(t), from(t), to(t) {}
	void begin(const btTransform &target) {
		from = xf;
		to = target;
	}
	void blend(float k) {
		btQuaternion a = from.getRotation(), b = to.getRotation();
		xf.setRotation(a.slerp(b, k));
		xf.setOrigin(from.getOrigin().lerp(to.getOrigin(), k));
	}
	void place(const btTransform &t) { xf = from = to = t; }
	void getWorldTransform(btTransform &out) const override { out = xf; }
	void setWorldTransform(const btTransform &) override {}
};

} // namespace

struct MmdPhysics::Body {
	std::unique_ptr<btCollisionShape> shape;
	std::unique_ptr<btMotionState> motion;
	std::unique_ptr<btRigidBody> body;
	bool kinematic = true;
};

MmdPhysics::MmdPhysics() {}

MmdPhysics::~MmdPhysics() { clear(); }

void MmdPhysics::clear() {
	if (world_) {
		for (auto &j : joints_) {
			world_->removeConstraint(j.get());
		}
		for (auto &b : bodies_) {
			world_->removeRigidBody(b->body.get());
		}
		if (ground_) {
			world_->removeRigidBody(ground_.get());
		}
	}
	joints_.clear();
	bodies_.clear();
	ground_.reset();
	ground_motion_.reset();
	ground_shape_.reset();
	world_.reset();
	solver_.reset();
	broadphase_.reset();
	dispatcher_.reset();
	config_.reset();
	pending_ = 0;
}

bool MmdPhysics::setup(const std::vector<MmdBodyDesc> &bodies, const std::vector<MmdJointDesc> &joints, const MmdWorldOptions &options) {
	clear();
	options_ = options;
	config_ = std::make_unique<btDefaultCollisionConfiguration>();
	dispatcher_ = std::make_unique<btCollisionDispatcher>(config_.get());
	broadphase_ = std::make_unique<btDbvtBroadphase>();
	solver_ = std::make_unique<btSequentialImpulseConstraintSolver>();
	world_ = std::make_unique<btDiscreteDynamicsWorld>(dispatcher_.get(), broadphase_.get(), solver_.get(), config_.get());
	world_->setGravity(btVector3(options.gravity[0], options.gravity[1], options.gravity[2]));
	if (options.ground) {
		ground_shape_ = std::make_unique<btStaticPlaneShape>(btVector3(0, 1, 0), 0);
		ground_motion_ = std::make_unique<btDefaultMotionState>(btTransform::getIdentity());
		btRigidBody::btRigidBodyConstructionInfo info(0, ground_motion_.get(), ground_shape_.get());
		ground_ = std::make_unique<btRigidBody>(info);
		world_->addRigidBody(ground_.get(), 1 << 15, 0xFFFF);
	}
	for (const MmdBodyDesc &d : bodies) {
		auto b = std::make_unique<Body>();
		switch (d.shape) {
			case 1:
				b->shape = std::make_unique<btBoxShape>(btVector3(d.size[0], d.size[1], d.size[2]));
				break;
			case 2:
				b->shape = std::make_unique<btCapsuleShape>(d.size[0], d.size[1]);
				break;
			default:
				b->shape = std::make_unique<btSphereShape>(d.size[0]);
				break;
		}
		btTransform start = to_bt(d.world);
		b->kinematic = d.kinematic;
		float mass = d.kinematic ? 0.0f : (d.mass > 0 ? d.mass : 1.0f);
		btVector3 inertia(0, 0, 0);
		if (mass > 0) {
			b->shape->calculateLocalInertia(mass, inertia);
			b->motion = std::make_unique<btDefaultMotionState>(start);
		} else {
			b->motion = std::make_unique<KinematicState>(start);
		}
		btRigidBody::btRigidBodyConstructionInfo info(mass, b->motion.get(), b->shape.get(), inertia);
		info.m_linearDamping = d.linear_damping;
		info.m_angularDamping = d.angular_damping;
		info.m_restitution = d.restitution;
		info.m_friction = d.friction;
		info.m_additionalDamping = true;  // MMD と同じく、小さな揺れを止める補助を使う
		b->body = std::make_unique<btRigidBody>(info);
		if (d.kinematic) {
			b->body->setCollisionFlags(b->body->getCollisionFlags() | btCollisionObject::CF_KINEMATIC_OBJECT);
		}
		b->body->setActivationState(DISABLE_DEACTIVATION);
		b->body->setSleepingThresholds(0, 0);
		world_->addRigidBody(b->body.get(), short(1 << (d.group & 15)), short(d.mask & 0xFFFF));
		bodies_.push_back(std::move(b));
	}
	for (const MmdJointDesc &d : joints) {
		if (d.a < 0 || d.b < 0 || d.a >= int(bodies_.size()) || d.b >= int(bodies_.size()) || d.a == d.b) {
			continue;
		}
		btRigidBody *a = bodies_[d.a]->body.get();
		btRigidBody *b = bodies_[d.b]->body.get();
		btTransform j = to_bt(d.world);
		btTransform in_a = a->getWorldTransform().inverse() * j;
		btTransform in_b = b->getWorldTransform().inverse() * j;
		auto c = std::make_unique<btGeneric6DofSpringConstraint>(*a, *b, in_a, in_b, true);
		c->setLinearLowerLimit(btVector3(d.move_lower[0], d.move_lower[1], d.move_lower[2]));
		c->setLinearUpperLimit(btVector3(d.move_upper[0], d.move_upper[1], d.move_upper[2]));
		c->setAngularLowerLimit(btVector3(d.rotate_lower[0], d.rotate_lower[1], d.rotate_lower[2]));
		c->setAngularUpperLimit(btVector3(d.rotate_upper[0], d.rotate_upper[1], d.rotate_upper[2]));
		for (int i = 0; i < 3; i++) {
			if (d.spring_move[i] != 0) {
				c->enableSpring(i, true);
				c->setStiffness(i, d.spring_move[i]);
			}
			if (d.spring_rotate[i] != 0) {
				c->enableSpring(i + 3, true);
				c->setStiffness(i + 3, d.spring_rotate[i]);
			}
		}
		// 限界で止める強さ（MMD の見た目に近づける値。three.js の MMD 物理と同じ）
		for (int i = 0; i < 6; i++) {
			c->setParam(BT_CONSTRAINT_STOP_ERP, 0.475f, i);
		}
		world_->addConstraint(c.get(), true);  // つないだ剛体どうしはぶつからない
		joints_.push_back(std::move(c));
	}
	return true;
}

void MmdPhysics::set_kinematic(int index, const MmdXf &xf) {
	if (index < 0 || index >= int(bodies_.size()) || !bodies_[index]->kinematic) {
		return;
	}
	static_cast<KinematicState *>(bodies_[index]->motion.get())->begin(to_bt(xf));
}

void MmdPhysics::reset(const std::vector<MmdXf> &xfs) {
	for (size_t i = 0; i < bodies_.size() && i < xfs.size(); i++) {
		Body &b = *bodies_[i];
		btTransform t = to_bt(xfs[i]);
		if (b.kinematic) {
			static_cast<KinematicState *>(b.motion.get())->place(t);
		} else {
			b.motion->setWorldTransform(t);
		}
		b.body->setWorldTransform(t);
		b.body->setInterpolationWorldTransform(t);
		b.body->setLinearVelocity(btVector3(0, 0, 0));
		b.body->setAngularVelocity(btVector3(0, 0, 0));
		b.body->setInterpolationLinearVelocity(btVector3(0, 0, 0));
		b.body->setInterpolationAngularVelocity(btVector3(0, 0, 0));
		b.body->clearForces();
	}
	if (world_) {
		world_->getBroadphase()->resetPool(dispatcher_.get());
		solver_->reset();
		for (auto &b : bodies_) {
			world_->getBroadphase()->getOverlappingPairCache()->cleanProxyFromPairs(b->body->getBroadphaseHandle(), dispatcher_.get());
		}
	}
	pending_ = 0;
}

void MmdPhysics::step(float dt) {
	if (!world_ || dt <= 0) {
		return;
	}
	// 自前で一定の時間ずつ進める（Bullet の補間を使わず、同じ dt の並びなら同じ結果）。
	pending_ += dt;
	int n = int(pending_ / options_.fixed_step + 0.001f);
	if (n > options_.max_substeps) {
		n = options_.max_substeps;
		pending_ = n * options_.fixed_step;
	}
	for (int k = 0; k < n; k++) {
		float t = float(k + 1) / float(n);
		for (auto &b : bodies_) {
			if (b->kinematic) {
				static_cast<KinematicState *>(b->motion.get())->blend(t);
			}
		}
		world_->stepSimulation(options_.fixed_step, 0, options_.fixed_step);
		pending_ -= options_.fixed_step;
	}
	if (n > 0) {
		// 次のコマの始まりは、今の目標の姿勢から。
		for (auto &b : bodies_) {
			if (b->kinematic) {
				auto *k = static_cast<KinematicState *>(b->motion.get());
				k->place(k->to);
			}
		}
	}
	if (pending_ < 0) {
		pending_ = 0;
	}
}

MmdXf MmdPhysics::get_transform(int index) const {
	if (index < 0 || index >= int(bodies_.size())) {
		return MmdXf();
	}
	const Body &b = *bodies_[index];
	if (b.kinematic) {
		return from_bt(static_cast<KinematicState *>(b.motion.get())->to);
	}
	return from_bt(b.body->getWorldTransform());
}

} // namespace vx
