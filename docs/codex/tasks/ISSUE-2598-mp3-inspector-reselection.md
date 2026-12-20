# ISSUE-2598 準備済みMP3帯の再選択で設定欄を再利用

担当5番、開始 `a3bab37f5d852479f90b3895aaffcd298aaf904e`、隔離 `codex/2598-mp3-inspector-reselection`。#2349、#2590、#2595と関係するが、帯を離す操作や波形の計算は対象外。

すでに設定欄を開いた有効・準備済みの通常外部MP3帯を、入力値・音源が変わらない状態で再選択する場合だけ、既存キャッシュの欄を再利用する。信号が別の帯を編集しないこと。初回・読み込み・欠損・素材差替・変更・Undo・台詞/ループ・別形式は既存確定経路。通常編集で1本/4本・波形表示有無・値変更と音量・素材差替、再生PCMと画面次描画を比較する。原素材、音源/波形処理、保存形式は変えない。

```scope
allow: docs/codex/tasks/ISSUE-2598-mp3-inspector-reselection.md
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_inspector_cache.gd
allow: prototypes/09_strategy/tests/editor_issue_2349_mp3_inspector_reselection.gd
```
