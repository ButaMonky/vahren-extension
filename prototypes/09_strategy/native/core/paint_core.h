// 高さの一筆を計算する。マスの中心は (x + 0.5, y + 0.5)。地図の値と履歴は整数で受け渡す。
#pragma once

#include <cstdint>
#include <vector>

namespace vx {

struct PaintRect {
	int x = 0, y = 0, w = 0, h = 0;
	void include(int cx, int cy);
	void include(PaintRect other);
	bool empty() const { return w <= 0 || h <= 0; }
};

enum class PaintMode { Normal, Lighten, Darken, Add, Subtract, Multiply };
enum class PaintShape { Round, Square, Diamond, Ring, Star, Rough };
enum class PaintTool { Brush, Pencil, Ink, Eraser };

struct PaintOptions {
	PaintMode mode = PaintMode::Normal;
	PaintShape shape = PaintShape::Round;
	PaintTool tool = PaintTool::Brush;
	double target = 80.0, factor = 0.5, diameter = 1.0;
	double opacity = 1.0, flow = 1.0, hardness = 1.0, aspect = 1.0, angle = 0.0, spacing = 10.0;
	// 標準・比較（明/暗）で、一筆で変わる高さの上限。0 は制限なし（描画の高さまで一気に変える）。
	double step_limit = 0.0;
	bool incremental = false, mirror_x = false, mirror_y = false;
	double center_x = 0.0, center_y = 0.0;
};

// 筆先の変形は設定時に計算する。縦横比を変えても長い軸は直径を越えない。
class PaintTip {
public:
	explicit PaintTip(PaintOptions options = {});
	double weight(double dx, double dy) const;
	double blend_height(double original, int sea, double strength) const;
	int blend(int original, int sea, double coverage, double selection) const;
	const PaintOptions &settings() const { return options; }
	double step() const { return spacing; }
	double x_extent() const { return bound_x; }
	double y_extent() const { return bound_y; }

private:
	PaintOptions options;
	double cos_angle, sin_angle, inv_x, inv_y, bound_x, bound_y, spacing;
};

class PaintStroke {
public:
	bool begin(int w, int h, const int32_t *heights, int sea_level, const float *selection, PaintOptions options);
	// The caller retains the immutable layer arrays until the next begin or until the patch is read.
	bool begin_layer(int w, int h, const float *heights, const float *influence, int sea_level, const float *selection, PaintOptions options);
	PaintRect dab(double x, double y);
	PaintRect line(double x0, double y0, double x1, double y1);
	PaintRect end();
	int width() const { return width_; }
	int height() const { return height_; }
	int dab_count() const { return dabs; }
	int changed_count() const { return changes; }
	const std::vector<int32_t> &before() const { return original; }
	const std::vector<int32_t> &after() const { return current; }
	const float *layer_row(int y, bool influence, bool before) const;

private:
	bool initialize(int w, int h, int sea_level, const float *selection, PaintOptions options, bool layer = false);
	void new_event();
	void stamp(double x, double y);
	void stamp_copy(double x, double y, bool flip_x, bool flip_y, bool combine);
	void paint_cell(int x, int y, double weight);

	int width_ = 0, height_ = 0, sea = 0, changes = 0, dabs = 0;
	bool active = false, anchored = false;
	double last_x = 0, last_y = 0, remaining = 0;
	PaintTip tip;
	std::vector<int32_t> original, current;
	struct LayerRow {
		std::vector<float> heights, influence;
		std::vector<double> coverage;
		std::vector<uint32_t> changed;
	};
	const float *start_heights = nullptr, *start_influence = nullptr;
	std::vector<LayerRow> rows;
	std::vector<double> coverage, mirror_weight;
	std::vector<float> mask;
	std::vector<int> mirror_cells;
	std::vector<uint32_t> changed_event;
	uint32_t event = 0;
	PaintRect dirty, stroke_rect;
};

} // namespace vx
