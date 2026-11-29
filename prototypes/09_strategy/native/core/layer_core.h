// 高さをレイヤーの順に重ね、筆による影響度の変化を計算する。
// Godot の配列や画面座標には依存しない。
#pragma once

#include "paint_core.h"

namespace vx {
double compose_height(PaintMode mode, double lower, double upper, double sea, double alpha);
void compose_normal_row(double *row, const float *upper, const float *mask, double opacity, int count);
bool covers_terrain(double alpha);
float paint_influence(float original, double strength, bool erase);
}
