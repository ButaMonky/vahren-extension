// 画面に描く物（ユニット・足元の影・飾り・オブジェクト・体力バー）を集めて並べ、
// MultiMesh（同じ四角をたくさん一度に描く仕組み）のバッファに詰める。表示のための部品で、計算には使わない。
//
//  - 絵は全部1枚の大きな画像（アトラス）に入っている。どこを切り取るかは「種類（kind）」ごとに覚えておく
//  - 毎フレーム：画面に映っている物だけを集め、奥行き（地図の x + y）の順に並べ、1つのバッファに詰めて渡す
//    → Godot は1回の描画で全部を描ける
//  - 1つ1つの違い（奥行き・種類・陣営・光る・余裕）は、四角の色に詰める（sprite_batch.gdshader が読み戻す）
#pragma once

#include "battle_native.h"

#include <godot_cpp/classes/ref_counted.hpp>
#include <godot_cpp/variant/dictionary.hpp>
#include <godot_cpp/variant/packed_float32_array.hpp>
#include <godot_cpp/variant/packed_int32_array.hpp>
#include <godot_cpp/variant/rect2.hpp>
#include <godot_cpp/variant/rid.hpp>
#include <godot_cpp/variant/vector2.hpp>

#include <vector>
#include <unordered_map>
#include <godot_cpp/variant/packed_vector2_array.hpp>
#include <godot_cpp/variant/rect2i.hpp>

namespace godot {

class SpriteBatcher : public RefCounted {
	GDCLASS(SpriteBatcher, RefCounted)

	struct Kind {
		float u = 0, v = 0, uw = 0, vh = 0;   // アトラスの中の場所（0〜1）
		float w = 0, h = 0;                   // 描く大きさ（ピクセル）
		float fx = 0, fy = 0;                 // 足元の点（画像の左上から）
	};
	struct Static {
		int kind = 0;
		float x = 0, y = 0;                   // 描く位置（左上）
		float depth = 0, margin = 0;
		float cos_scale = 1, sin_scale = 0;
		float key = -1e30f;                   // 描く順番の奥行き（無ければ depth）。広い建物は奥の角で先に描く
	};
	struct Scenery {
		int cell = 0, kind = 0;
		Vector2 foot;
		float cos_scale = 1, sin_scale = 0;
	};

	Ref<BattleNative> battle;
	std::vector<Kind> kinds;
	std::vector<Static> statics;
	std::vector<Scenery> scenery;
	std::unordered_map<int, size_t> scenery_slot;
	bool scenery_visible = true;
	Static projected(const Scenery &s, bool top, float cell_size, float height) const;
	void put_static(float *w, const Static &s, const float col[4]) const;
	// Per visible unit: atlas kind, local top-left, and two pixel-space basis vectors.
	std::unordered_map<int, PackedFloat32Array> motion_parts;
	int motion_part_count = 0;
	int motion_triangle_count = 0;
	std::vector<int> unit_kind;               // 兵種 × 2 + 陣営 → 種類
	std::vector<int> stone_kind;              // 同じ並び：石化したときの種類（-1 = 差し替えなし）
	int shadow_kind = -1;
	float off_x = 0, off_y = 0, hw = 16, hh = 8, step_px = 2, bias = 16;
	int gw = 0, gh = 0;
	std::vector<float> corners;               // マスごとに4つの角の高さ（上・右・下・左）
	std::vector<float> flash;                 // ユニットごとの、光る残り時間
	std::vector<uint8_t> selected;            // 部隊ごとに、選ばれているか
	std::vector<uint8_t> no_reveal;           // 種類ごとに、網点で抜かないか（1 = 抜かない）
	bool all_bars = false;
	struct Fx {
		float ax, ay, bx, by, ttl;
		bool ranged, high;
	};
	std::vector<Fx> fx;                       // 攻撃の線（当たった瞬間に少しだけ出す）
	PackedFloat32Array mini_buf;
	std::vector<uint64_t> keys;
	std::vector<float> px_, py_;              // ユニットの足元の画面の位置（毎回使い回す）。thread_local にすると Windows（MinGW）で終了時に落ちるので、メンバーにする
	PackedFloat32Array buf, bar_buf;
	// 下を通れる橋（#49）の板の絵。set_last_static_under で印を付けた動かない物だけ（下を通れる橋の無い地図では空）
	struct UnderDeck {
		uint32_t index;                       // statics の番号
		int x0, y0, x1, y1;                   // 占めるマスの四角（x1・y1 は含まない）
		float value;                          // 深度の絵に書くいちばん手前の奥行き（占めるマスの手前の角 x1 + y1）
	};
	std::vector<UnderDeck> under_decks;
	std::vector<int32_t> under_of_static;     // statics の番号 → under_decks の番号（-1 = 印なし）
	struct UnderKey {                         // 毎回：画面に映った、印の付いた板の絵
		size_t pos;                           // keys の中の場所
		float x0, y0, x1, y1;                 // 画面の四角
		int deck;                             // under_decks の番号
		uint64_t q;                           // 元の描く順（keys の上の桁）
	};
	struct UnderUnit {                        // 毎回：画面に映った、橋の下の兵（lv 2）
		size_t pos;
		uint32_t unit;
		bool covered;                         // 板が掛かる（板を兵の前へ回し、足元の影を描かない）
	};
	struct UnderLift {                        // 毎回：前へ回した板の上に立つ兵（lv 1）。その板より手前として比べる
		uint32_t unit;
		float value;
	};
	std::vector<UnderKey> under_keys_;
	std::vector<UnderUnit> under_units_;
	std::vector<UnderLift> under_lifts_;
	std::vector<uint64_t> under_qs_;          // 毎回：板を前へ回した描く順（兵の順）。並べた後、その順の中の板を元の順に直す
	std::vector<uint64_t> under_orig_;        // 毎回：under_decks の番号 → 元の描く順
	void order_moved_decks(uint32_t ns);       // 前へ回した板どうしを元の描く順（奥から）に並べる（#49）

	float unit_ground(const vx::Unit &u) const;   // ユニットの足元の高さ（橋の下は下の面、#49）
	void unit_rect(size_t ui, float r[4]) const;   // ユニットの絵が画面で占める四角（x0, y0, x1, y1）
	void sort_under(uint32_t ns, size_t first_unit);   // 橋の下の兵と、それに掛かる板の絵の描く順を決める（#49）
	float ground_at(float cx, float cy) const;
	void body_xy(const vx::Unit &u, float &x, float &y) const;
	void put_line(float *w, float ax, float ay, float bx, float by, float width, const float col[4]) const;
	void put(float *w, float tx, float ty, float sx, float sy, const float col[4], const Kind &k) const;
	void pack(float out[4], float depth, int kind_code, int team, bool lit, float margin) const;

protected:
	static void _bind_methods();

public:
	void set_battle(const Ref<BattleNative> &p_battle);
	void set_projection(Vector2 off, float p_hw, float p_hh, float p_step, float p_bias);
	void set_ground(int w, int h, const PackedFloat32Array &p_corners);
	// 地形が途中で変わったとき：四角 (x0, y0, rw, rh) の中のマスの角の高さだけ入れ直す（マスごとに4つ）
	void set_ground_rect(int x0, int y0, int rw, int rh, const PackedFloat32Array &p_corners);
	int add_kind(Rect2 uv, Vector2 size, Vector2 foot);
	void set_unit_kinds(const PackedInt32Array &k);
	void set_stone_kinds(const PackedInt32Array &k);
	void set_motion_parts(const Dictionary &parts);
	bool set_motion_triangle_count(int count);
	bool supports_motion_corner_pins() const { return true; }
	void set_shadow_kind(int k) { shadow_kind = k; }
	// 連番の行番号と全件登録時の長さを照合してから、表示種類と左上を一括変更する。
	int static_count() const { return int(statics.size()); }
	bool patch_static_frames(int count, const PackedInt32Array &pairs, const PackedVector2Array &positions);
	void add_static(int kind, Vector2 pos, float depth, float margin);
	// 後ろのユニットを見せるために網点で抜かない絵（固い物・湯気など）。種類の番号の一覧で受け取る
	void set_no_reveal_kinds(const PackedInt32Array &k);
	// 直前に足した動かない物の、描く順番の奥行きだけを変える（広い建物を先に描き、前後は画素ごとの奥行きで決めるため）
	void set_last_static_order(float key_depth);
	void clear_statics() { statics.clear(); under_decks.clear(); under_of_static.clear(); }
	// 直前に足した動かない物が、下を通れる橋の板だと印を付ける（#49）。cells = 占めるマスの四角、depth = 深度の絵に書くいちばん手前の奥行き
	void set_last_static_under(Rect2i cells, float depth);
	void add_transformed_static(int kind, Vector2 foot, float depth, float margin, float scale, float angle);
	void set_scenery_region(Rect2i region, int width, const PackedInt32Array &types, const PackedVector2Array &points, const PackedVector2Array &transforms, const PackedInt32Array &kind_by_type);
	void clear_scenery() { scenery.clear(); scenery_slot.clear(); }
	void set_scenery_visible(bool on) { scenery_visible = on; }
	PackedFloat32Array scenery_buffer(bool top, float cell_size, const PackedInt32Array &heights) const;
	void add_flash(int unit, float t);
	void set_selected(const PackedInt32Array &squads);
	void set_all_bars(bool on) { all_bars = on; }
	// 計算の1刻みのあとに呼ぶ：その刻みの出来事（当たった）から、光る・攻撃の線を作る
	void consume_events();
	// ミニマップのユニットの点を MultiMesh に詰める（地図の (x, y) → ((x - y) * k, (x + y) * k / 2) + origin を scale 倍して pad を足す）
	int fill_minimap(RID mm, Vector2 origin, float k, float scale, Vector2 pad);
	// 描く物を集めてバッファに詰める。返り値 = [描いた四角の数, 体力バーと攻撃の線の四角の数]
	PackedInt32Array update(Rect2 cull, float delta, RID sprites, RID bars);
	int capacity() const;
	int bar_capacity() const;
};

} // namespace godot
