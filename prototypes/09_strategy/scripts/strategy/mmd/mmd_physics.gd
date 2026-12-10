# MMD の物理（段8）：剛体とジョイントで髪・スカートなどを揺らす。計算は C++ の MmdPhysicsNative（Bullet）。
#
# MMD の決まり：
#   ・剛体は骨に付く。種類は 3 つ：
#       骨追従（follow_bone）     … 骨の動きにそのまま付いていく（物理では動かない）。髪の付け根・体など。
#       物理演算（physics）       … 物理で動き、骨をその姿勢にする。髪の房・スカートの先など。
#       物理＋骨位置合わせ（physics_with_bone） … 回りは物理、位置は骨のまま（ちぎれて離れない）。
#   ・ジョイント（6 自由度＋ばね）で 2 つの剛体をつなぐ。動ける範囲（移動・回転の下限と上限）と、戻ろうとするばね。
#   ・剛体の回転は MMD のオイラー角（Y・X・Z の順に掛ける）。
#   ・衝突グループ（0〜15）と「ぶつかる相手」のビット。つないだ剛体どうしはぶつからない。
# 骨の計算の流れ：物理の前の骨 → 物理 → 物理の結果を骨へ → 物理の後の骨（MmdBoneSolver.solve が呼ぶ）。
# 値は MMD の座標と単位のまま扱う（骨の計算と同じ）。
extends RefCounted

const KINDS := {"follow_bone": 0, "physics": 1, "physics_with_bone": 2}

var native: RefCounted
var count := 0
var bones := PackedInt32Array()   # 剛体 → 骨（-1 は骨なし）
var kinds := PackedInt32Array()
var offsets: Array[Transform3D] = []   # 骨の全体の姿勢 → 剛体の姿勢
var inverse_offsets: Array[Transform3D] = []
var rest: Array[Transform3D] = []      # 骨なしの剛体の姿勢
var driven := {}                       # 物理で動かす骨 → 剛体の種類


static func available() -> bool:
	return ClassDB.class_exists("MmdPhysicsNative")


static func body_transform(r: Dictionary) -> Transform3D:
	var rot: Vector3 = r.rotation
	return Transform3D(Basis.from_euler(rot, EULER_ORDER_YXZ), r.position)


static func joint_transform(j: Dictionary) -> Transform3D:
	var rot: Vector3 = j.rotation
	return Transform3D(Basis.from_euler(rot, EULER_ORDER_YXZ), j.position)


# 剛体が無い・C++ の部品が無いときは null。
static func create(model: Dictionary, options := {}) -> RefCounted:
	var bodies: Array = model.get("rigid_bodies", [])
	if bodies.is_empty() or not available():
		return null
	var p := new()
	if not p._setup(model, options):
		return null
	return p


func _setup(model: Dictionary, options: Dictionary) -> bool:
	native = ClassDB.instantiate("MmdPhysicsNative")
	var bone_list: Array = model.bones
	var descs := []
	for r: Dictionary in model.rigid_bodies:
		var b := int(r.get("bone", -1))
		if b >= bone_list.size():
			b = -1
		var kind := int(KINDS.get(r.get("mode", "follow_bone"), 0))
		var world := body_transform(r)
		var bone_rest := Transform3D(Basis.IDENTITY, bone_list[b].position) if b >= 0 else Transform3D.IDENTITY
		var off := bone_rest.affine_inverse() * world
		bones.append(b)
		kinds.append(kind)
		offsets.append(off)
		inverse_offsets.append(off.affine_inverse())
		rest.append(world)
		if b >= 0 and kind != 0:
			driven[b] = kind
		var size: Vector3 = r.size
		descs.append({"shape": ["sphere", "box", "capsule"].find(r.get("shape", "sphere")), "size": size, "transform": world,
			"mass": float(r.mass), "linear_damping": float(r.linear_damping), "angular_damping": float(r.angular_damping),
			"restitution": float(r.restitution), "friction": float(r.friction), "kinematic": kind == 0,
			"group": int(r.group), "mask": int(r.no_collision)})
	count = descs.size()
	var joints := []
	for j: Dictionary in model.get("joints", []):
		joints.append({"a": int(j.a), "b": int(j.b), "transform": joint_transform(j),
			"move_lower": j.move_lower, "move_upper": j.move_upper, "rotate_lower": j.rotate_lower, "rotate_upper": j.rotate_upper,
			"spring_move": j.spring_move, "spring_rotate": j.spring_rotate})
	if not native.setup(descs, joints, options):
		return false
	# 骨の計算が C++ 版のときに、剛体と骨の受け渡しを C++ の中でできるよう、つながりを渡しておく。
	var off := PackedFloat32Array()
	var rst := PackedFloat32Array()
	for i in count:
		off.append_array(_flat(offsets[i]))
		rst.append_array(_flat(rest[i]))
	native.bind_rig(bones, kinds, off, rst, PackedInt32Array(driven.keys()))
	return true


static func _flat(x: Transform3D) -> PackedFloat32Array:
	var b := x.basis
	return PackedFloat32Array([b.x.x, b.y.x, b.z.x, b.x.y, b.y.y, b.z.y, b.x.z, b.y.z, b.z.z, x.origin.x, x.origin.y, x.origin.z])


# 骨の全体の姿勢から、剛体の置き場所。
func target(i: int, globals: Array[Transform3D]) -> Transform3D:
	var b := bones[i]
	return globals[b] * offsets[i] if b >= 0 else rest[i]


# 全部の剛体を今の骨の姿勢に置き直す（時間を巻き戻したとき・ポーズを変えたとき）。
func reset(globals: Array[Transform3D]) -> void:
	var list := []
	for i in count:
		list.append(target(i, globals))
	native.reset(list)


# 骨追従の剛体を骨に合わせ、dt 秒すすめる（dt が 0 なら進めない）。
func step(globals: Array[Transform3D], dt: float) -> void:
	for i in count:
		if kinds[i] == 0:
			native.set_kinematic(i, target(i, globals))
	if dt > 0.0:
		native.step(dt)


# 物理の結果を骨の全体の姿勢へ書く（剛体の番号の順。ふつう親の剛体が先）。
# 物理＋骨位置合わせの骨は、位置を「今の親の姿勢 × 動きで付けた局所の姿勢」にする（親が物理で回れば一緒に付いていく）。
func write_bones(globals: Array[Transform3D], locals: Array[Transform3D], parents: PackedInt32Array) -> void:
	for i in count:
		var b := bones[i]
		if b < 0 or kinds[i] == 0:
			continue
		var xf: Transform3D = native.get_transform(i) * inverse_offsets[i]
		if kinds[i] == 2:
			var p := parents[b]
			xf.origin = (globals[p] * locals[b]).origin if p >= 0 else locals[b].origin
		globals[b] = Transform3D(xf.basis.orthonormalized(), xf.origin)
