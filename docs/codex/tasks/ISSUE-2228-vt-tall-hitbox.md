# ISSUE-2228 原作互換の縦長弾だけ判定に描画の偏角を反映

- 作者決定（2026-12-20 06:39 JST）：原作互換の縦長弾だけ、見た目に合わせて当たり判定を回す。EX独自の技は現行どおり。EXの旧セーブデータ互換は不要。旧データ・セーブを変換、削除、修復しない。
- 親 #1491、対象 #2228、担当3番、起点 `9c3883236185d830080138cdd829a3d49c413e7d`、枝 `dot/2228-vt-tall-hitbox`。
- [CLASSIC-SKILL.md](CLASSIC-SKILL.md) §2.25 の「見た目だけ」は既定動作として維持。この文書の限定条件だけ当たり判定に反映する。

## 適用条件
- 明示の真偽値 `vt_d360_hitbox=true` がある部品だけを原作互換指定として扱う。欠落・falseは従来どおり。連鎖の指定 `vt_chain` は兼用しない。
- 既存の `d360` および縦長判定（既存 `LongShotBounds` が認識する寸法条件）を満たしたときだけ、既存の衝突矩形列の角度に描画偏角 `d360_adj` を反映。幅、中心、候補の並び、投射方向、相殺、発射時刻は変えない。原作の四頂点と当たり分割軸の局所実行比較5条件で同軸と確認。EXでも対象弾に限って判定のワールド軸をそのまま画面へ投影して表示し、等角投影後に角を足してずらさない。既定描画は従来どおり。
- 公開の製品コードは設定の受け口と検証のみ。移植ツール側の設定追加や生成済みデータは別に扱い、自作テスト以外の原作素材・データをこのPRに含めない。旧セーブ互換、移行、保存形式の変更は含めない。

## 受入
- 自作の24×196の縦長弾、同じ東・北の標的、通常 `Battle::step` で、明示ONの0°は東だけ、90°は北だけが同じダメージを受ける。現行本線で90°が失敗し、変更後に成功すること。
- 明示OFF・省略、非d360、非縦長は既存の当たり方を保つ。回転しても弾の進行方向と発生数は変わらない。
- 原作と同条件の0°/±45°/±90°では描画の長軸と当たり判定の長軸が一致する。軸の追加取得は対象弾がない場合は空、既存の弾データ形式は変えない。
- Godotの技データからWindows用GDExtensionに渡る通常の登録経路で同じ条件を確認。C++回帰、既存照合値7本、独立レビューの結果を報告。原作互換の明示ONで命中対象が変わることは許容する。既存EX独自の照合値は変えない。起点で既に再現する失敗は変更後の新規失敗と分け、期待値を変更しない。

```scope
allow: prototypes/09_strategy/scripts/classic_skill.gd
allow: prototypes/09_strategy/scripts/battle_view.gd
allow: prototypes/09_strategy/scripts/classic_shot_looks.gd
allow: prototypes/09_strategy/native/core/battle_core.h
allow: prototypes/09_strategy/native/godot/battle_native.h
allow: prototypes/09_strategy/native/godot/battle_native.cpp
allow: prototypes/09_strategy/native/core/classic_core.h
allow: prototypes/09_strategy/native/core/battle_classic.cpp
allow: prototypes/09_strategy/native/godot/battle_native_classic.cpp
allow: prototypes/09_strategy/tests/check_issue_2228_d360_hitbox.gd
allow: prototypes/09_strategy/tests/check_issue_2228_d360_hitbox.gd.uid
allow: prototypes/09_strategy/native/core_tests/issue_2228_d360_hitbox_test.cpp
allow: prototypes/09_strategy/bin/libbattle.windows.x86_64.dll
allow: docs/codex/tasks/ISSUE-2228-vt-tall-hitbox.md
allow: docs/codex/reports/2026-12-20_ISSUE-2228-vt-tall-hitbox.md
```
