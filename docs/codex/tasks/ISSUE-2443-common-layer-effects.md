# ISSUE-2443：編集用エフェクトを帯単位の共通描画に通す（A案）

- [作業順と作者の選択 #2443](https://github.com/ButaMonky/vahren-extension/issues/2443)。実証起点 `934d27fd921f5b219b629ac5784e157d0d61e60f`。
- 画像・文字・図形と、デコード済み動画フレームのための入口を、一つの帯単位の契約で扱う。各帯の元の描画結果に効果を設定順で、他の帯との合成前に適用する。取り込める既存動画プレーヤーの実接続をこの試験で保証しない。
- 効果のない帯は素通り。元の画像を使えるときはそれを使い、作業面は必要な場合に限り局所に割り当てる。透明度、画面位置、隣の帯、旧効果のデータ、表示順を維持する。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_attached_effects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_menu.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_effect_selection.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_effects.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_layer_shape_stack.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_original_movie_effect_source.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_player_panel.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_preview_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_story_fade_canvas.gd
allow: prototypes/09_strategy/scripts/strategy/scenario_event_view.gd
allow: prototypes/09_strategy/shaders/cutscene_filter_copy_straight_rgba.gdshader
allow: prototypes/09_strategy/tests/acceptance/author_common_layer_effect_pixels.gd
allow: docs/codex/reports/2026-12-19_ISSUE-2443-common-layer-effects.md
```

## 対象
色調の彩度・輝度は両方を一つの既存色調処理へ渡す。PNGの影・縁取りは既存フィルタを再利用し、変化がなければ描画面を更新しない。通常の「＋」と直接挿入が同じ判定を使う。通常の帯に適用できる場合だけ選べるようにし、未対応の効果や組み合わせを勝手に有効にしない。編集と試遊の合成前入口のみを扱い、動画出力、PNG連番生成、保存機能、保存形式、既存作品、戦闘描画、保護試験は変更しない。

## 受入
- 通常の「＋」で画像・通常文字・図形に彩度0、輝度の上下。彩度0のまま輝度が変化することを、入力値でなく画素で確認。
- 通常PNGで影と縁取り、色調＋影、色調＋縁取りをそれぞれ確認。OFFで元に戻り隣の帯は変化しない。同じ条件・表示倍率の旧版と候補を比較する。
- 同じ確認で元の帯と描画資源の所有を維持し、終了時の実資源のエラーを区別して記録する。既知の旧終了エラーを候補の合格条件から隠さない。
- 動画の参照入口、通常試遊の実画面、性能は編集プレビュー試験とは別に報告し、元動画の再生や60fpsを単体試験から推定しない。保存や作品の再読込を受入に加えない。
