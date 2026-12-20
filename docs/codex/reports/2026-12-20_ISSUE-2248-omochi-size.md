# 作業報告: ISSUE-2248 Omochi初期表示寸法

担当3。2026-12-20 JST。起点 c9fd9d9e35fd653591ce5a4468502941fc373bb9。隔離環境。
ブランチ dot/2248-omochi-size。仕様 docs/codex/tasks/ISSUE-2248-omochi-size.md、#2248 / #228。

- Omochiの描画寸法だけ、原作で拡大されない更新では一段小さい表示に戻す。適用条件は指定参照、既存の描画印、素材名・寸法・次参照などの完全一致。既存getterが無い／該当行が無い／寸法が予想値と違う場合は元の描画。
- 戦闘やセーブ、素材、Native/DLLには変更なし。既存のRU光線とdtswkの判定順を保持。既存の更新単位の取得結果を共用し、キャッシュ寿命を変更しない。
- 製品3ファイルは scripts/battle_view.gd、scripts/classic_shot_looks.gd、scripts/classic_skill.gd。check_issue_2248_omochi_size.gd は素材なし。すべて prototypes/09_strategy 配下。仕様基準の変更範囲4件、NG0。
- Godot 4.7.2で素材なし19/19、先行RU描画90/90。AMD/OpenGLの実画素はOmochi 8/8と既存dtswk 8/8、近距離/遠距離・getter欠落含む。通常発火の3技×2距離、129更新の弾位置/判定寸法/発火順・子弾・HPのハッシュが旧/候補で全6組同一。
- 実素材や試験DLLは公開しない。原作の画面を録画した比較ではなく、原作の寸法実処理を基準とし、EXの通常発火行を標準の描画レイヤーで画素比較した。
- 仕様592c842。実装 6818a01。Draftで独立レビュー待ち。マージしない。
