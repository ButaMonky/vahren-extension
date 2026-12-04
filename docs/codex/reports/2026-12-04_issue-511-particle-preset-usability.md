# #511 粒子プリセットの保存と一覧

## 1. まとめ

| 点検した操作 | 修正後 |
| --- | --- |
| 設定を後から使いたい | 「今の設定を保存…」で名前を付ける。見本を見ているときは、同じ窓で保存元を見本へ切り替えられる。 |
| 別の作者とファイルで受け渡したい | 「…」に「ファイルから読み込む…」と「選んだ設定を書き出す…」を置いた。 |
| 火の粉や水しぶきを見分けて使いたい | 名前の横に粒子の一場面を表示し、右で時間を動かして確認できる。「選んだ設定を適用」は右下に置いた。 |

最初の画面では「保存した設定に追加」が見本を指し、「名前を付けて保存」が今の帯を指していました。どちらの操作も自分用の一覧へ入るため、押す前に保存元が分かりづらい並びでした。「選んだ設定を適用」も読み込み・書き出しと隣り合い、選んだものを帯へ入れる入口を探す手間がありました。

- [修正前の画面](images/2026-12-04_issue-511-before.png)
- [修正後の画面](images/2026-12-04_issue-511-after.png)

## 2. 参考にした操作

- After Effectsは現在の設定の名前付き保存と、保存済みプリセットの閲覧・適用を別操作として扱います。この区別を使いました。 [Adobeの解説](https://helpx.adobe.com/after-effects/desktop/apply-effects-and-animation-presets/effects-and-animation-presets/effects-animation-presets-overview.html)
- Blenderの素材一覧ではプレビュー画像と名前で素材を探せます。同じように一覧の名前の横に粒子を描きました。 [Blenderの解説](https://docs.blender.org/manual/en/3.6/editors/asset_browser.html)

## 3. 手で確認

1. 演出の粒子帯を選び、設定の「素材と時間」で「プリセット」の窓を開く。
2. 「見本」で火の粉と水しぶきの小さな絵を見比べ、右の下見で再生する。
3. 「今の設定を保存…」を選び、名前を入力する。見本を保存するときは保存元を見本に切り替える。
4. 保存した設定を選び、右下の「選んだ設定を適用」を押す。JSONの受け渡しは「…」から行う。

## 4. 変更範囲

粒子プリセット窓の操作と下見、関連試験を変更しました。小さな絵は通常と同じ粒子描画を使い、検索結果に出た設定を順に描いて窓内で再利用します。一斉発生だけの設定は最初の発生後を写します。右側の下見で既存どおり全体を再生できます。帯への適用は一回の操作として履歴に入ります。

起点 2be7d3230e16ede49a92c7bb40f3d94c19064065。作業枝 codex/particle-preset-511。

## 5. 確認結果

| 試験 | 成功 | 失敗 |
| --- | ---: | ---: |
| 変更前の実画面 1920×1080 | 2 | 4 |
| 変更後の実画面 1920×1080 | 11 | 0 |
| 操作の画面なし試験 | 9 | 0 |
| 粒子プリセットの保存と複製 | 18 | 0 |
| 制作と持ち運び、同じPCの別プロフィールへの読み込み | 23 | 0 |
| 一覧の下見と戦闘への持ち運び | 28 | 0 |
| 画像付きの粒子 | 31 | 0 |

修正前は、保存の入口、ファイル操作のまとまり、適用ボタンの位置、サムネイルが専用試験の期待と一致しませんでした。修正後は、実画面のボタン座標を押して「今の設定を保存…」と確定を通しました。見本の4行はそれぞれ異なる粒子の絵を表示しました。

## 6. 範囲検査

~~~text
OK  docs/codex/reports/2026-12-04_issue-511-particle-preset-usability.md（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-511-after.png（いつでも可：docs/codex/reports/**）
OK  docs/codex/reports/images/2026-12-04_issue-511-before.png（いつでも可：docs/codex/reports/**）
OK  prototypes/09_strategy/scripts/strategy/cutscene_editor.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_editor.gd）
OK  prototypes/09_strategy/scripts/strategy/cutscene_particle_preview.gd（許可：prototypes/09_strategy/scripts/strategy/cutscene_particle_preview.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_particle_browser.gd（許可：prototypes/09_strategy/tests/editor_cutscene_particle_browser.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_particle_presets.gd（許可：prototypes/09_strategy/tests/editor_cutscene_particle_presets.gd）
OK  prototypes/09_strategy/tests/editor_cutscene_particle_sprites.gd（許可：prototypes/09_strategy/tests/editor_cutscene_particle_sprites.gd）
OK  prototypes/09_strategy/tests/editor_particle_preset_usability.gd（許可：prototypes/09_strategy/tests/editor_particle_preset_usability.gd）
結果：OK 9 件、NG 0 件
~~~
