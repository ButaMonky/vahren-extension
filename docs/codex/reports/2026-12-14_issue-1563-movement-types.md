# #1563 トラックバーの移動方法：未実装の4種を入れる

- ブランチ：`claude-duet/movement-types`（`prototypes-02-09` から）
- 元にした仕様：解析のメモ「トラックバーの移動方法：未実装の4種」（movement-types.md）。AviUtl2 の文章やコードは写していない。

## したこと
移動方法メニューで灰色だった4項目を選べるようにし、値の計算を足した。

| メニューの名前 | 保存名 | 動き |
|---|---|---|
| 直線移動(回転) | `linear_rot` | X/Y/Z軸回転の3つの組を1つの「向き」にして、最短の回り方で直線的に補間（slerp）。組でなければ普通の直線移動 |
| 補間移動(時間制御) | `spline_curve` | 補間移動と同じ曲線の上を、時間制御の曲線の進み具合で通る。中間点の時刻は使わない |
| 補間移動(回転) | `spline_rot` | 3つの組を向きにして、前後の点も使う滑らかな向きの曲線（Godot の球面3次補間）。組でなければ普通の補間移動 |
| 回転 | `rotate` | 終了点を中心に、開始点から円を描く。角度（初期 360°、正で画面上の時計回り、360 超で何周も）。時間制御も使える |

- 「組」は、同じ帯の `rot_x`・`rot_y`・`rot_z` が同じ時刻に中間点を持ち、その区間で同じ方法を使っているとき（今は演出の3D板の回転）。
- 加速・減速（設定 `{"accel": true}` / `{"decel": true}`）は回転の2種だけで読み、加速はまとまりの最初の区間、減速は最後の区間にだけ3次の曲線で効く。設定する画面はまだ無い。
- 時間制御が使える方法（直線移動(時間制御)・補間移動(時間制御)・回転）どうしで切り替えると、制御点を引き継ぐ。
- 回転の角度は、オブジェクト設定の移動方法の下に「回転角（度）」の欄を出して変えられる。
- ゲーム側の再生（cutscene_sample.gd の立ち絵・文字・カメラ・粒の位置、3D板）も、同じ帯の他の項目を渡して同じ計算で動く。
- 保存の版は上げていない。新しい方法名を足しただけ。

## 変えたファイル
- `scripts/strategy/cutscene_motion.gd`：4種の計算、設定の確かめ、`timing()`（制御点の読み出し）。`sample()` に省略できる引数 `lanes`・`channel` を足した。
- `scripts/strategy/cutscene_movement_menu.gd`：ITEMS の4項目に保存名を入れた。`set_method` に初期値と制御点の引き継ぎ。
- `scripts/strategy/cutscene_editor.gd`（Codex の担当範囲）：3行だけ。回転角の欄（2行）と、今の値を読むときに同じ帯の他の項目を渡す（1行）。
- `scripts/strategy/cutscene_sample.gd`・`cutscene_3d.gd`：`Motion.sample` に同じ帯の項目を渡すだけ（7行）。
- `data/system/terms.json`：4種の呼び名。
- `tests/editor_issue_1563_movement_types.gd`（新しい）、`tests/editor_issue_1643_movement_menu.gd`（「未接続」の確かめを 直線移動(回転) から 参照式 に変えた）。

## 試験
| 試験 | 結果 |
|---|---|
| editor_issue_1563_movement_types（新しい、画面つき） | 61 / 失敗 0 |
| check_cutscene_motion | 2772 / 失敗 0 |
| editor_cutscene_motion_methods | 59 / 失敗 0 |
| editor_issue_1643_movement_menu | 44 / 失敗 0 |
| editor_issue_1643_curve_menu・curve_presets・curve_targets | 27・38・32 / 失敗 0 |
| check_cutscene_camera_path・motion_trails・run_during_wait、cutscene_3d_lights、editor_cutscene_particles・masks | 全部 失敗 0 |
| check_strategy | hash=9d4e0516a15f36f1（変わらず） |
| check_determinism | CHECKSUM tick=2942 winner=1 hash=cb28a9fe94cc8b20（変わらず） |

## 未確認（実機で測って直す点）
- **3軸をまとめる順番**：`cutscene_motion.gd` の `ROTATION_ORDER` 1行で決めている。今は 3D板の見せ方（符号を反転して YXZ）に合わせて ZXY。AviUtl2 の順番が分かったらここだけ直す。
- **補間移動(時間制御)で中間点を置く場所**（リンクしていないとき）：`SPLINE_CURVE_MIDPOINTS` 1行で切り替えられる。今は説明書の「中間点の時間は無視」に合わせて「等間隔」。`"time"` にすると元の中間点時刻の比率になる。時間制御の曲線は、まとまりの最初の点のものを使う。
- **回転を X・Y 以外（Z など）に付けたとき**：今は開始点の値のまま動かさない。

## 残り（今回はしていない）
- 補間移動(時間制御) の制御点を時間制御編集の画面で直接いじる接続（今は直線移動(時間制御) で作った曲線を、切り替えで引き継ぐ形）。
- 回転の2種の加速・減速を入れる画面。
- 「回転」で終了点ちょうどの時刻は、次の区間のために終了点（円の中心）の値になる。
