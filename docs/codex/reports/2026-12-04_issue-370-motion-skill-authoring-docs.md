# #370 姿勢・演出・技の粒子の作者ガイド

## 1. まとめ

姿勢を写して別の動きで使う手順、メッシュの頂点と面、複数のキーと帯の時間編集、台詞と音楽の確認を「自分の絵を動かし、演出を作って渡す」に追記した。戦略シナリオのガイドには通常戦闘で使う粒子の欄と挙動を追記した。対応表には制作と試遊の確認結果、および残る確認を記録した。

## 2. 確認

| 操作 | 確認したもの |
| --- | --- |
| 姿勢・メッシュ | `motion_maker.gd` のボタン名と、#354・#355・#362の実行記録 |
| 一括編集・音 | `cutscene_editor.gd` のボタン名と、#356・#360・#367の実行記録 |
| 技の粒子 | `combat_skill.gd` と技の画面の欄、#347・#357・#363・#365の通常戦闘記録 |
| 製品・試験 | `git diff --exit-code -- prototypes/09_strategy/scripts prototypes/09_strategy/tests` の差分なし |
| 変更範囲 | `check_scope.py` はOK 4件・NG 0件 |

文書差分のみなのでゲームの試験は行っていない。操作の実行結果は対応表から元のPRをたどれる。

起点 `4a60339ada106ffef6e92795ee51cafb8ee697a7`、枝 `codex/docs-motion-skill-authoring`、作業先 `%LOCALAPPDATA%/Temp/vahren-motion-skill-authoring-docs-370`。
