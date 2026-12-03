# 作業報告：#276 基準の姿勢を保つ骨の付け替え

- 日付：2026-12-03
- 仕様：[Issue #276](https://github.com/ButaMonky/vahren-extension/issues/276)
- ブランチ：`codex/motion-bone-reparent`（元は `prototypes-02-09`）
- 開始コミット：`a6712ff6d433b006b0e7b9dd5f38c0deb287d77c`
- 作業場所：`C:/Users/Saito/AppData/Local/Temp/vahren-motion-reparent-dec03`

## 1. まとめ

ボーン工房の「組み立て」で「基準の姿勢を保つ」をオンにすると、「親の骨」の変更後も選んだ骨、子孫、取り付けた絵が元の基準姿勢に残る。親子が循環する指定や、現在の回転・拡縮だけでは表せない変形は理由を表示する。

![付け替え後の1920×1080の画面で、回転した親の下に子、孫、飾りが並ぶ](images/motion-bone-reparent.png)

## 2. 項目ごとの結果

| 項目 | 結果 | 確認したこと |
| --- | --- | --- |
| 回転した親への付け替え | 確認済み | 選んだ骨と子孫、取り付けた絵の位置・角度・拡縮を保持 |
| 取り消し・やり直し | 確認済み | 成功した操作を履歴1件にまとめ、取り消しとやり直しを確認 |
| 保存・再読込 | 確認済み | 付け替え後の親と基準姿勢、PNGを再読込して比較 |
| 拒否と理由 | 確認済み | 循環と表現できない変形を拒否し、選択を戻して履歴を維持 |

## 3. 変更したファイル

| ファイル（`prototypes/09_strategy/` 基準） | 変更 |
| --- | --- |
| `scripts/editor/motion_maker.gd` | 基準の姿勢を保つ設定、親欄と履歴への接続、拒否理由 |
| `scripts/motion_rig.gd` | `reparent_rest(rig, bone_id, parent_id)`。空の親IDは最上位。成功時は骨の基準姿勢と親を更新し、失敗時は理由を返す |
| `tests/check_motion_bone_reparent.gd` | 基準姿勢、保存、付け替え先の変換、境界入力を検査 |
| `tests/editor_motion_bone_reparent.gd` | 画面からの付け替え、履歴、再読込と描画を確認 |

- 「基準の姿勢を保つ」は初期状態でオフ。従来の親変更はオフのまま使える。
- 既存の `vahren-motion` 版1の親と座標・回転・拡縮に保存する。姿勢の保証は「組み立て」の基準姿勢。動きのキーは付け替え後の親の下で評価される。
- 新しい親の拡縮がゼロで座標を逆算できない場合も、理由を表示して付け替えを止める。骨組みの基準座標では0.001ピクセルまでの丸め差を許容し、軸はその大きさに応じた誤差で比較する。

## 4. 確認

Godot 4.7.2、Windows。画面は1920×1080の描画領域で自動操作し、付け替えの前後で飾りの3点が同じ画素に描かれることを確認した。

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| `check_motion_bone_reparent` | 21 | 0 |
| `editor_motion_bone_reparent`（描画、履歴、保存と再読込） | 15 | 0 |
| `check_motion_maker` | 18 | 0 |
| `check_motion_rig` | 21 | 0 |
| `check_motion_ik` | 14 | 0 |
| `check_motion_mesh_weights` | 21 | 0 |
| `editor_motion_ease` | 9 | 0 |
| `editor_motion_ik` | 13 | 0 |
| `editor_motion_key_select` | 18 | 0 |
| `editor_motion_sprite_atlas` | 28 | 0 |

試験用の「祭りの飾り」は `editor_motion_bone_reparent.gd` が生成する。手操作と別OSでの確認は未実施。

1. マップエディターの「ボーン・動き」タブを開き、「組み立て」で子孫と画像を持つ骨を選ぶ。
2. 「基準の姿勢を保つ」をオンにし、「親の骨」で回転した別の親を選ぶ。骨と絵がその場に残ることを確認する。
3. Ctrl+Z で取り消し、Ctrl+Y でやり直す。「保存」してから「開く…」でモーションを開き直す。
4. 「親の骨」で「子孫」と付いた候補を選び、循環の理由と元の親が表示されることを確認する。

## 5. 範囲検査と引き継ぎ

```text
OK  docs/codex/reports/2026-12-03_motion-bone-reparent.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/motion-bone-reparent.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/editor/motion_maker.gd（許可：prototypes/09_strategy/scripts/editor/motion_maker.gd）
OK  prototypes/09_strategy/scripts/motion_rig.gd（許可：prototypes/09_strategy/scripts/motion_rig.gd）
OK  prototypes/09_strategy/tests/check_motion_bone_reparent.gd（許可：prototypes/09_strategy/tests/check_motion_bone_reparent.gd）
OK  prototypes/09_strategy/tests/editor_motion_bone_reparent.gd（許可：prototypes/09_strategy/tests/editor_motion_bone_reparent.gd）
結果：OK 6 件、NG 0 件
```

実装と試験のコミットは 51d586a 基準の姿勢を保って骨の親を付け替える。
