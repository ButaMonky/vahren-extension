# #1650 汎用フィルタ：描画面の置き換え・終了時に使い終えた material を残さない

- 担当：Dot 3番。[担当・許可4ファイル](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7817263247)、[Windows比較の起点](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7830121181)、[提出の起点更新](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7831014596)。
- 正式枝 `dot/1650-cutscene-filter-pass-lifetime`。提出の起点 `32799cc44cf597888fdaccbd2aeb1d8087a5fdef`。この仕様書だけのコミットを先に作る。
- Windows実測起点は `bb13c05b30d6168788dced9175647a1325ac07a7`。公開比較では5ファイルの音声変更だけで、対象製品 `0650fc64d70953a4f04191103246fee5a6b50149`、標準ランナーおよび確認した隣接保護のGit blobは一致。実測データは最新起点の試験実施に読み替えない。

## 変更と不変

`cutscene_filters.gd::_step` の設定辞書が所有する `apply` からその辞書自身を捕捉しない。現役処理に必要な `ShaderMaterial` と既存の適用関数だけを保持する。同じ一箇所の製品結果 `6447be17462268f20c2194f23e9951ef6f5d79c7` を用い、shader、値、時刻、入力データ、既存呼出、Canvas、保存、既存試験/CIルールを変更しない。縁取り・シャドーの接続、停止中の描画回数削減、GPU画素やゲーム表示は別。

## 確認方法と合否

同じ専用試験 `5777fbfb74346abfdda3adbe664d0493ce5d361a` で差し替え（ぼかし→反転、反転→素材のみ）と、個別の `free`・`queue_free` を通す。各4経路で、退出したViewportを保持しないことと、退出したShaderMaterialを保持しないことを個別に判定。現役のuniform、連続キーフレーム、出力・余白、再入場に変化がないことを同じ試験で確かめる。別の実画素評価・正式CIと合算しない。旧17成功/狙った4失敗、新21成功/0失敗は承認されたbb13版Windows実測記録。標準ランナーの生結果、独立査読、最新起点の実Git範囲検査と公開CIは別々に示す。

```scope
allow: docs/codex/tasks/ISSUE-1650-cutscene-filter-pass-lifetime.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_filters.gd
allow: prototypes/09_strategy/tests/check_cutscene_filter_pass_lifetime.gd
allow: docs/codex/reports/2026-12-18_ISSUE-1650-cutscene-filter-pass-lifetime.md
```
