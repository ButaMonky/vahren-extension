# ISSUE-2522 原作式の弾の絵の拡大を線形補間にする（2026-12-19）

## 何を・なぜ
原作は弾の絵を拡大するとき線形補間（なめらかに補う）。Ex は 2 倍未満だとドットのままだったので、賢者の石の雲（32→48、1.5 倍）がドットだった。名前の直書きはせず、Ex 本体を原作の意味に合わせた。

- `scripts/classic_shot_looks.gd`：`SMOOTH_FROM_DEFAULT` を 1.0 に。比較は「倍率 > smooth_from + 0.0001」（`is_smooth_scale`）。ちょうど等倍と縮小は元の絵（最近傍）のまま。
- アニメの横並びを線形で描くときは、1 コマ分を切り出した絵（`linear_frame_texture`、CanvasTexture・LINEAR）で描き、隣のコマが混ざらない。`forget_textures` でキャッシュも消す。等倍・pixel・1 枚絵は今までどおり。
- `data/rules.json`：`classic_shot_smooth_from` を 1.0、コメントを更新。2.0 と書けば従来どおり。
- `docs/classic-adjustable-rules.md`：該当行が無かったので 1 行追加（拡大のしかた、後で変えられる場所）。

## 試験
- `check_issue_2053_shot_scale_filter`：期待を変更（既定 2.0→1.0、「2 倍未満は元の絵」→「等倍・縮小は元の絵、1.5 倍は線形」、しきい値 10 のとき 10.0 ちょうどは元の絵・10.5 で包み＝「以上」から「超える」へ）。新規：smooth_from=2.0 なら 1.5 倍は元の絵、コマ切り出しが 1 コマ分の大きさ・LINEAR・使い回し・等倍/pixel/1 枚絵は切り出さない。16 件成功。
- 関連 16 本（classic_shot_looks 71 件ほか）成功。`check_classic_pair_next` の 1 件「黒の加算は画像の色を残して通常合成」は失敗。`style()` の bright/color の検査で拡大には無関係のため、今回の変更とは別（元から失敗の疑い。元の版での再確認はしていない）。
- 照合値：check_determinism cb28a9fe94cc8b20、check_switch cff916ab0a8e1e91、ともに不変。

## 残り
- 描画中心の差は未対応（#2522 に残る）。
- Dot の差分にあった技の名前の直書き・他の直しは入れていない。

- 追加：check_classic_pair_next の「黒の加算」の期待を #2446（bright は印なしでも画像に色を足す描き方）に合わせて直した（基準でも失敗していた。10/0）。
