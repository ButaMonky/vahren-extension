# 試験用の MMD モデル（自作の箱人形）を PMX 2.0 と PMD で書き出す。原作や他人のモデルは使わない。
# 箱を骨ごとに置いただけの人形。骨（親子・IK・付与・固定軸）、重み（BDEF1/2/4・SDEF）、表情（頂点・UV・骨・材質・グループ）、
# 表示枠、剛体、ジョイントを一通り入れて、読み込みの試験に使う。
# 使い方：python3 tools/mmd/make_test_models.py   → tests/data/mmd/box_doll.pmx, box_doll.pmd
import math
import pathlib
import struct

OUT = pathlib.Path(__file__).resolve().parents[2] / "tests" / "data" / "mmd"

# 骨：名前, 英名, 位置, 親, 追加の設定
BONES = [
    ("全ての親", "master", (0, 0, 0), -1, {}),
    ("センター", "center", (0, 8, 0), 0, {"move": True}),
    ("下半身", "lower body", (0, 10, 0), 1, {}),
    ("上半身", "upper body", (0, 10, 0), 1, {}),
    ("首", "neck", (0, 15, 0), 3, {}),
    ("頭", "head", (0, 16, 0), 4, {}),
    ("左腕", "arm_L", (2, 14.5, 0), 3, {}),
    ("左ひじ", "elbow_L", (5, 14.5, 0), 6, {}),
    ("左手首", "wrist_L", (8, 14.5, 0), 7, {}),
    ("右腕", "arm_R", (-2, 14.5, 0), 3, {}),
    ("右ひじ", "elbow_R", (-5, 14.5, 0), 9, {}),
    ("右手首", "wrist_R", (-8, 14.5, 0), 10, {}),
    ("左足", "leg_L", (1, 10, 0), 2, {}),
    ("左ひざ", "knee_L", (1, 5, 0), 12, {}),
    ("左足首", "ankle_L", (1, 1, 0), 13, {}),
    ("右足", "leg_R", (-1, 10, 0), 2, {}),
    ("右ひざ", "knee_R", (-1, 5, 0), 15, {}),
    ("右足首", "ankle_R", (-1, 1, 0), 16, {}),
    ("左足ＩＫ", "leg IK_L", (1, 1, 0), 0, {"move": True, "ik": (14, [13, 12])}),
    ("右足ＩＫ", "leg IK_R", (-1, 1, 0), 0, {"move": True, "ik": (17, [16, 15])}),
    ("両目", "eyes", (0, 17.5, -2), 5, {}),
    ("左目", "eye_L", (0.5, 17, -1.2), 5, {"append": (20, 1.0)}),
    ("右目", "eye_R", (-0.5, 17, -1.2), 5, {"append": (20, 1.0)}),
    ("左腕捩", "arm twist_L", (3.5, 14.5, 0), 6, {"fixed_axis": (1, 0, 0)}),
]
B = {b[0]: i for i, b in enumerate(BONES)}
# 揺れ物の試験用（box_doll_hair.pmx だけ）：頭の後ろに垂れる髪の房 3 本と、物理の後で動く先端。
HAIR = [
    ("髪1", "hair1", (0, 17, 1.6), B["頭"], {}),
    ("髪2", "hair2", (0, 15, 1.6), len(BONES), {}),
    ("髪3", "hair3", (0, 13, 1.6), len(BONES) + 1, {}),
    ("髪先", "hair tip", (0, 11, 1.6), len(BONES) + 2, {"after_physics": True}),
]


class Mesh:
    def __init__(self):
        self.verts = []  # (pos, normal, uv, weight)
        self.faces = []  # 材質ごとの三角形の一覧
        self.materials = []  # (名前, 色, 三角形の数)

    def box(self, lo, hi, weight, material_index):
        """箱を足す。weight は ("BDEF1", b) / ("BDEF2", b1, b2, w) / ("BDEF4", [b..], [w..]) / ("SDEF", b1, b2, w, c, r0, r1)。"""
        x0, y0, z0 = lo
        x1, y1, z1 = hi
        faces = [
            ((0, 0, -1), [(x0, y0, z0), (x0, y1, z0), (x1, y1, z0), (x1, y0, z0)]),  # 手前（-Z、MMD では正面）
            ((0, 0, 1), [(x1, y0, z1), (x1, y1, z1), (x0, y1, z1), (x0, y0, z1)]),
            ((-1, 0, 0), [(x0, y0, z1), (x0, y1, z1), (x0, y1, z0), (x0, y0, z0)]),
            ((1, 0, 0), [(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)]),
            ((0, 1, 0), [(x0, y1, z0), (x0, y1, z1), (x1, y1, z1), (x1, y1, z0)]),
            ((0, -1, 0), [(x0, y0, z1), (x0, y0, z0), (x1, y0, z0), (x1, y0, z1)]),
        ]
        first = []
        for normal, quad in faces:
            base = len(self.verts)
            for k, p in enumerate(quad):
                uv = [(0, 1), (0, 0), (1, 0), (1, 1)][k]
                self.verts.append((p, normal, uv, weight))
            # MMD（DirectX）は時計回りが表。左手系の座標で、見る側から時計回りに並べる。
            self.faces.append((material_index, [base, base + 1, base + 2, base, base + 2, base + 3]))
            first.append(base)
        return first


def build_mesh(hair=False):
    m = Mesh()
    m.materials = [("体", (0.95, 0.75, 0.8), 0), ("顔", (1.0, 0.88, 0.78), 0), ("目", (0.1, 0.1, 0.2), 0), ("口", (0.85, 0.2, 0.25), 0)]
    m.box((-1.5, 10, -1), (1.5, 15, 1), ("BDEF1", B["上半身"]), 0)
    m.box((-1.4, 8, -0.9), (1.4, 10, 0.9), ("BDEF4", [B["下半身"], B["センター"], B["左足"], B["右足"]], [0.7, 0.1, 0.1, 0.1]), 0)
    m.box((-1.2, 15.5, -1.1), (1.2, 18, 1.1), ("BDEF1", B["頭"]), 1)
    m.box((1.5, 14, -0.4), (5, 15, 0.4), ("BDEF1", B["左腕"]), 0)
    m.box((5, 14, -0.4), (8, 15, 0.4), ("BDEF2", B["左ひじ"], B["左腕"], 0.8), 1)
    m.box((-5, 14, -0.4), (-1.5, 15, 0.4), ("BDEF1", B["右腕"]), 0)
    m.box((-8, 14, -0.4), (-5, 15, 0.4), ("SDEF", B["右ひじ"], B["右腕"], 0.8, (-5, 14.5, 0), (-5, 14.5, 0), (-5, 14.5, 0)), 1)
    for side, x in (("左", 1), ("右", -1)):
        m.box((x - 0.5, 5, -0.5), (x + 0.5, 10, 0.5), ("BDEF1", B[side + "足"]), 0)
        m.box((x - 0.5, 1, -0.5), (x + 0.5, 5, 0.5), ("BDEF2", B[side + "ひざ"], B[side + "足"], 0.9), 0)
        m.box((x - 0.6, 0, -1.2), (x + 0.6, 1, 0.6), ("BDEF1", B[side + "足首"]), 0)
    m.box((0.3, 16.8, -1.2), (0.7, 17.2, -1.1), ("BDEF1", B["左目"]), 2)
    m.box((-0.7, 16.8, -1.2), (-0.3, 17.2, -1.1), ("BDEF1", B["右目"]), 2)
    mouth = m.box((-0.4, 16.0, -1.2), (0.4, 16.2, -1.1), ("BDEF1", B["頭"]), 3)
    if hair:
        for k in range(3):
            y = 17 - 2 * k
            m.box((-0.35, y - 2, 1.25), (0.35, y, 1.95), ("BDEF1", len(BONES) + k), 0)
    # 材質ごとに三角形をまとめる。
    ordered = []
    counts = []
    for mi in range(len(m.materials)):
        idx = [i for (k, tri) in m.faces if k == mi for i in tri]
        ordered += idx
        counts.append(len(idx))
    m.materials = [(n, c, counts[i]) for i, (n, c, _) in enumerate(m.materials)]
    # 「あ」：口の箱の下の頂点（y=16.0）を 0.4 下げる。
    mouth_verts = [i for f in mouth for i in range(f, f + 4)]
    morph_a = [(i, (0, -0.4, 0)) for i in mouth_verts if abs(m.verts[i][0][1] - 16.0) < 1e-6]
    return m, ordered, morph_a, mouth_verts


# ---------- PMX ----------
def text(s):
    b = s.encode("utf-16-le")
    return struct.pack("<i", len(b)) + b


def write_pmx(path, hair=False):
    bones = BONES + HAIR if hair else BONES
    m, indices, morph_a, mouth_verts = build_mesh(hair)
    out = bytearray()
    out += b"PMX " + struct.pack("<f", 2.0)
    # 0 文字コード（0=UTF16）、1 追加UV、2 頂点・3 テクスチャ・4 材質・5 骨・6 表情・7 剛体の番号の大きさ
    out += struct.pack("<B8B", 8, 0, 0, 2, 1, 1, 1, 1, 1)
    out += text("箱人形") + text("box doll") + text("試験用の自作モデル") + text("self-made test model")
    out += struct.pack("<i", len(m.verts))
    for pos, normal, uv, w in m.verts:
        out += struct.pack("<3f3f2f", *pos, *normal, *uv)
        kind = w[0]
        if kind == "BDEF1":
            out += struct.pack("<Bb", 0, w[1])
        elif kind == "BDEF2":
            out += struct.pack("<Bbbf", 1, w[1], w[2], w[3])
        elif kind == "BDEF4":
            out += struct.pack("<B4b4f", 2, *w[1], *w[2])
        elif kind == "SDEF":
            out += struct.pack("<Bbbf9f", 3, w[1], w[2], w[3], *w[4], *w[5], *w[6])
        out += struct.pack("<f", 1.0)  # 輪郭の太さの倍率
    out += struct.pack("<i", len(indices))
    out += b"".join(struct.pack("<H", i) for i in indices)
    out += struct.pack("<i", 0)  # テクスチャ無し
    out += struct.pack("<i", len(m.materials))
    for name, color, count in m.materials:
        out += text(name) + text("")
        out += struct.pack("<4f3ff3f", *color, 1.0, 0.2, 0.2, 0.2, 10.0, color[0] * 0.5, color[1] * 0.5, color[2] * 0.5)
        out += struct.pack("<B4ff", 0x01 | 0x10, 0.1, 0.05, 0.1, 1.0, 1.0)  # 両面描画＋輪郭、輪郭の色と太さ
        out += struct.pack("<bbB", -1, -1, 0)  # テクスチャ、スフィア、スフィアの重ね方
        out += struct.pack("<Bb", 1, 0)  # 共有トゥーン 0 番
        out += text("") + struct.pack("<i", count)
    out += struct.pack("<i", len(bones))
    for name, en, pos, parent, extra in bones:
        flags = 0x0002 | 0x0008 | 0x0010  # 回せる・見える・操作できる
        if extra.get("after_physics"):
            flags |= 0x1000
        if extra.get("move"):
            flags |= 0x0004
        if "ik" in extra:
            flags |= 0x0020
        if "append" in extra:
            flags |= 0x0100
        if "fixed_axis" in extra:
            flags |= 0x0400
        out += text(name) + text(en) + struct.pack("<3fbi", *pos, parent, 1 if "ik" in extra else 0)
        out += struct.pack("<H", flags)
        out += struct.pack("<3f", 0, 1, 0)  # 先端は位置で指定（0x0001 を立てない）
        if "append" in extra:
            out += struct.pack("<bf", extra["append"][0], extra["append"][1])
        if "fixed_axis" in extra:
            out += struct.pack("<3f", *extra["fixed_axis"])
        if "ik" in extra:
            target, links = extra["ik"]
            out += struct.pack("<bif", target, 40, 2.0)
            out += struct.pack("<i", len(links))
            for k, link in enumerate(links):
                if k == 0:  # ひざは前にだけ曲がる（x 軸 -180〜-0.5 度）
                    out += struct.pack("<bB3f3f", link, 1, math.radians(-180), 0, 0, math.radians(-0.5), 0, 0)
                else:
                    out += struct.pack("<bB", link, 0)
    morphs = []
    morphs.append(("あ", 3, 1, b"".join(struct.pack("<H3f", i, *d) for i, d in morph_a), len(morph_a)))
    morphs.append(("口UV", 3, 3, b"".join(struct.pack("<H4f", i, 0.5, 0, 0, 0) for i in mouth_verts), len(mouth_verts)))
    morphs.append(("うなずき", 1, 2, struct.pack("<b3f4f", B["頭"], 0, 0, 0, *quat_x(math.radians(20))), 1))
    # 材質の表情：目（材質 2）の色に (1,0,0,1) を掛ける（赤くなる）。ほかの項目は 1 を掛ける（変えない）。
    mat_values = [1, 0, 0, 1] + [1, 1, 1] + [1] + [1, 1, 1] + [1, 1, 1, 1] + [1] + [1] * 12
    morphs.append(("目の色", 1, 8, struct.pack("<bB28f", 2, 0, *mat_values), 1))
    morphs.append(("あうなずき", 3, 0, struct.pack("<bf", 0, 1.0) + struct.pack("<bf", 2, 0.5), 2))
    out += struct.pack("<i", len(morphs))
    for name, panel, kind, data, n in morphs:
        out += text(name) + text("") + struct.pack("<BBi", panel, kind, n) + data
    # 表示枠：Root と 表情、それに体の骨
    out += struct.pack("<i", 3)
    out += text("Root") + text("Root") + struct.pack("<Bi", 1, 1) + struct.pack("<Bb", 0, 0)
    out += text("表情") + text("Exp") + struct.pack("<Bi", 1, len(morphs)) + b"".join(struct.pack("<Bb", 1, k) for k in range(len(morphs)))
    body = [B["センター"], B["上半身"], B["頭"]]
    out += text("体") + text("body") + struct.pack("<Bi", 0, len(body)) + b"".join(struct.pack("<Bb", 0, k) for k in body)
    # 剛体：頭・上半身（骨追従）。髪のときは髪の房 3 つ（髪1・髪2 は物理＋骨位置合わせ、髪3 は物理）を足す。
    bodies = [("頭", B["頭"], 0, (1.3, 0, 0), (0, 16.8, 0), (0, 0, 0), 0, 0, 0xFFFF), ("上半身", B["上半身"], 1, (1.5, 2.5, 1), (0, 12.5, 0), (0, 0, 0), 0, 0, 0xFFFF)]
    joints = [("首", 0, 1, (0, 15, 0), (0, 0, 0), (0, 0, 0), (0, 0, 0), (-0.2, -0.2, -0.2), (0.2, 0.2, 0.2), (0, 0, 0), (0, 0, 0))]
    if hair:
        for k in range(3):
            # 髪の房はグループ 1、髪どうしはぶつからない。カプセルは縦向き（半径 0.35、高さ 1.2）。
            bodies.append(("髪%d" % (k + 1), len(BONES) + k, 2, (0.35, 1.2, 0), (0, 16 - 2 * k, 1.6), (0, 0, 0), 2 if k < 2 else 1, 1, 0xFFFF & ~(1 << 1)))
            a = 0 if k == 0 else 1 + k
            joints.append(("髪%d" % (k + 1), a, 2 + k, (0, 17 - 2 * k, 1.6), (0, 0, 0), (0, 0, 0), (0, 0, 0),
                           (-math.radians(60), -math.radians(20), -math.radians(30)), (math.radians(60), math.radians(20), math.radians(30)), (0, 0, 0), (5, 5, 5)))
    out += struct.pack("<i", len(bodies))
    for name, bone, shape, size, pos, rot, mode, group, mask in bodies:
        mass = 1.0 if mode == 0 else 0.4
        out += text(name) + text("") + struct.pack("<bBH B3f3f3f 5f B", bone, group, mask, shape, *size, *pos, *rot, mass, 0.5, 0.5, 0.0, 0.5, mode)
    out += struct.pack("<i", len(joints))
    for name, a, b, pos, rot, mlo, mhi, rlo, rhi, sm, sr in joints:
        out += text(name) + text("") + struct.pack("<B bb 3f3f 3f3f3f3f 3f3f", 0, a, b, *pos, *rot, *mlo, *mhi, *rlo, *rhi, *sm, *sr)
    path.write_bytes(out)
    return len(m.verts), len(indices)


def quat_x(a):
    return (math.sin(a / 2), 0.0, 0.0, math.cos(a / 2))


# ---------- PMD ----------
def sjis(s, n):
    b = s.encode("cp932")[: n - 1]
    return b + b"\x00" + b"\xfd" * (n - len(b) - 1)


def write_pmd(path):
    m, indices, morph_a, _mouth = build_mesh()
    out = bytearray(b"Pmd" + struct.pack("<f", 1.0) + sjis("箱人形", 20) + sjis("試験用の自作モデル", 256))
    out += struct.pack("<I", len(m.verts))
    for pos, normal, uv, w in m.verts:
        if w[0] == "BDEF1":
            b0, b1, wt = w[1], w[1], 100
        elif w[0] in ("BDEF2", "SDEF"):
            b0, b1, wt = w[1], w[2], int(round(w[3] * 100))
        else:
            b0, b1, wt = w[1][0], w[1][1], 100
        out += struct.pack("<3f3f2fHHBB", *pos, *normal, *uv, b0, b1, wt, 0)
    out += struct.pack("<I", len(indices)) + b"".join(struct.pack("<H", i) for i in indices)
    out += struct.pack("<I", len(m.materials))
    for name, color, count in m.materials:
        out += struct.pack("<3fff3f3fBBI", *color, 1.0, 10.0, 0.2, 0.2, 0.2, color[0] * 0.5, color[1] * 0.5, color[2] * 0.5, 0, 1, count) + sjis("", 20)
    pmd_bones = [b for b in BONES if b[0] != "左腕捩"]
    out += struct.pack("<H", len(pmd_bones))
    for name, en, pos, parent, extra in pmd_bones:
        kind = 2 if "ik" in extra else (1 if extra.get("move") else 0)
        out += sjis(name, 20) + struct.pack("<HHBH3f", 0xFFFF if parent < 0 else parent, 0, kind, 0, *pos)
    iks = [(i, b[4]["ik"]) for i, b in enumerate(pmd_bones) if "ik" in b[4]]
    out += struct.pack("<H", len(iks))
    for bone, (target, links) in iks:
        out += struct.pack("<HHBHf", bone, target, len(links), 40, 0.5) + b"".join(struct.pack("<H", k) for k in links)
    # 表情：base（口の頂点の元の位置）と「あ」
    mouth = [i for i, _ in morph_a]
    out += struct.pack("<H", 2)
    out += sjis("base", 20) + struct.pack("<IB", len(mouth), 0) + b"".join(struct.pack("<I3f", i, *m.verts[i][0]) for i in mouth)
    out += sjis("あ", 20) + struct.pack("<IB", len(mouth), 3) + b"".join(struct.pack("<I3f", k, *d) for k, (_, d) in enumerate(morph_a))
    out += struct.pack("<B", 1) + struct.pack("<H", 1)  # 表情の表示枠
    out += struct.pack("<B", 1) + sjis("体", 50)  # 骨の表示枠の名前
    out += struct.pack("<I", 2) + struct.pack("<HB", 1, 1) + struct.pack("<HB", 3, 1)
    out += struct.pack("<B", 0)  # 英名なし
    out += b"".join(sjis("toon%02d.bmp" % (k + 1), 100) for k in range(10))
    out += struct.pack("<I", 0) + struct.pack("<I", 0)  # 剛体・ジョイントなし
    path.write_bytes(out)


def write_vpd(path):
    """試験用のポーズ（Shift_JIS）。センターを下げ、左腕を下ろし、左足ＩＫを上げて前へ、「あ」を半分。"""
    a = math.radians(-60)
    lines = [
        "Vocaloid Pose Data file",
        "",
        "箱人形.osm;\t\t// 親ファイル名",
        "3;\t\t\t\t// 総ポーズボーン数",
        "",
        "Bone0{センター",
        "  0.000000,-1.000000,0.000000;\t\t\t\t// trans x,y,z",
        "  0.000000,0.000000,0.000000,1.000000;\t\t// Quaternion x,y,z,w",
        "}",
        "",
        "Bone1{左腕",
        "  0.000000,0.000000,0.000000;",
        "  0.000000,0.000000,%.6f,%.6f;" % (math.sin(a / 2), math.cos(a / 2)),
        "}",
        "",
        "Bone2{左足ＩＫ",
        "  0.000000,3.000000,-2.000000;",
        "  0.000000,0.000000,0.000000,1.000000;",
        "}",
        "",
        "Morph0{あ",
        "  0.500000;",
        "}",
        "",
    ]
    path.write_bytes("\r\n".join(lines).encode("cp932"))


def write_vmd(path):
    """試験用の動き：左腕を 0→30 フレームで下ろす（0〜15 はまっすぐ、15〜30 はゆっくり始まる曲線）、
    センターを 0→30 で上へ、表情「あ」0→1、20 フレームで左足ＩＫを切る、カメラ 2 つと光 2 つ。"""
    def sj(s, n):
        b = s.encode("cp932")[:n]
        return b + b"\x00" * (n - len(b))

    def interp(curves):
        # curves: [(x1,y1,x2,y2)] × 4（X, Y, Z, 回転）。最初の 16 バイトに 4 バイトおき、残りは 0。
        raw = bytearray(64)
        for c, (x1, y1, x2, y2) in enumerate(curves):
            raw[c], raw[4 + c], raw[8 + c], raw[12 + c] = x1, y1, x2, y2
        return bytes(raw)

    linear = [(20, 20, 107, 107)] * 4
    ease_in = [(127, 0, 127, 127)] * 4  # ゆっくり始まる
    a = math.radians(-60)
    q_down = (0, 0, math.sin(a / 2), math.cos(a / 2))
    q_half = (0, 0, math.sin(a / 4), math.cos(a / 4))
    bones = [
        ("左腕", 0, (0, 0, 0), (0, 0, 0, 1), linear),
        ("左腕", 15, (0, 0, 0), q_half, linear),
        ("左腕", 30, (0, 0, 0), q_down, ease_in),
        ("センター", 0, (0, 0, 0), (0, 0, 0, 1), linear),
        ("センター", 30, (0, 3, 0), (0, 0, 0, 1), linear),
        ("左足ＩＫ", 0, (0, 2, -1), (0, 0, 0, 1), linear),
    ]
    out = bytearray(b"Vocaloid Motion Data 0002".ljust(30, b"\x00")) + sj("箱人形", 20)
    out += struct.pack("<I", len(bones))
    for name, frame, pos, rot, curves in bones:
        out += sj(name, 15) + struct.pack("<I3f4f", frame, *pos, *rot) + interp(curves)
    morphs = [("あ", 0, 0.0), ("あ", 30, 1.0)]
    out += struct.pack("<I", len(morphs))
    for name, frame, w in morphs:
        out += sj(name, 15) + struct.pack("<If", frame, w)
    cams = [(0, -30.0, (0, 10, 0), (0, 0, 0), 30), (30, -30.0, (0, 10, 0), (0, math.radians(90), 0), 40)]
    out += struct.pack("<I", len(cams))
    for frame, dist, interest, rot, fov in cams:
        out += struct.pack("<If3f3f", frame, dist, *interest, *rot) + bytes([20, 107, 20, 107] * 6) + struct.pack("<IB", fov, 0)
    lights = [(0, (0.6, 0.6, 0.6), (-0.5, -1.0, 0.5)), (30, (1.0, 0.4, 0.2), (0.5, -1.0, 0.5))]
    out += struct.pack("<I", len(lights))
    for frame, color, direction in lights:
        out += struct.pack("<I3f3f", frame, *color, *direction)
    out += struct.pack("<I", 0)  # セルフ影
    iks = [(0, 1, [("左足ＩＫ", 1), ("右足ＩＫ", 1)]), (20, 1, [("左足ＩＫ", 0)])]
    out += struct.pack("<I", len(iks))
    for frame, show, entries in iks:
        out += struct.pack("<IBI", frame, show, len(entries))
        for name, on in entries:
            out += sj(name, 20) + struct.pack("<B", on)
    path.write_bytes(out)


def write_sphere_png(path):
    """試験用のスフィアの絵（32×32）：真ん中が白く、外へ行くほど黒い。自作。"""
    import zlib
    size = 32
    rows = b""
    for y in range(size):
        row = b"\x00"
        for x in range(size):
            d = math.hypot(x + 0.5 - 16, y + 0.5 - 16) / 16.0
            v = max(0, min(255, int(255 * (1.0 - d))))
            row += bytes([v, v, v])
        rows += row
    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 2, 0, 0, 0)) + chunk(b"IDAT", zlib.compress(rows, 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    v, i = write_pmx(OUT / "box_doll.pmx")
    write_pmx(OUT / "box_doll_hair.pmx", hair=True)
    write_pmd(OUT / "box_doll.pmd")
    write_vpd(OUT / "box_doll_pose.vpd")
    write_vmd(OUT / "box_doll_motion.vmd")
    write_sphere_png(OUT / "box_sphere.png")
    print("PMX: 頂点 %d、面の番号 %d" % (v, i))
