# #2349：WAVの取込確定時の表示窓と、履歴を戻した後の音源を合わせる

正式起点 `f72c5659d4c0f6ed9353a404603366116772cbfa`。[担当範囲 #228](https://github.com/ButaMonky/vahren-extension/issues/228#issuecomment-7844392004)。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_editor.gd
allow: prototypes/09_strategy/tests/acceptance/author_wav_short_full_view.gd
allow: prototypes/09_strategy/tests/acceptance/author_wav_drop_zoom_while_preparing.gd
allow: docs/codex/reports/2026-12-19_ISSUE-2349-wav-final-view-and-source-lifetime.md
```

## 挙動

- **取込後の幅・取込中のズーム。** 外部の通常PCM16 WAV 1本を通常のレイヤーに置く場合だけ、取り込み中に作った波形の窓・列と確定したものが異なっても、この取り込みで検査済みの同じPCMは再生と音源終端へ引き継ぐ。旧窓のピーク・列は渡さず、既存の精密波形処理で確定窓を計算する。窓の条件、素材照合、世代、配置、取消、従来経路への戻りを変更しない。検査済みPCMがない場合は現状どおり。
- **最後の参照のUndo。** 履歴を復元した場面に、正規化した同一パスの通常音声帯が一つもなければ、旧ドロップで保持したPCMを差し戻さない。別の帯で同じ素材を使っている間は保持する。同じパス・バイト数・整数更新秒でも、最後の参照がなくなった後に置換してRedoしたときは、元の帯IDを復元し、既存経路が現在の素材を使う。Undo/Redoをしていない外部上書きの監視や毎描画のファイル読取・ハッシュは追加しない。
- 変更はEditorの `_adopt_wav_drop` と `restore_edit_history_position` の2箇所のみ。#2431の非表示中の概要停止、32 MiB/600秒、対象形式、再生位置・同期・音量・定位、ゲーム、保存形式、素材・Reader・Canvas・Sample、既存の保護試験は維持する。

## 受入

1. 同一試験バイトを旧・新に置く。既存4秒WAV/通常PNGの全体表示（12秒→4秒）は旧4成功/2意図失敗→新6/0、120秒の取込中Ctrl＋ホイールと同名置換Redo（短い8 kHz対照を含む）は旧15/6→新21/0。元字幕・PNG、履歴・帯ID、PCM、先頭と90秒の確定窓、同名Bの後段ピークを分けて採点する。画素、表示速度、実音、読取回数の試験ではない。
2. 同じWAVのA1・A2を順に通常ドロップし、A2だけUndoする。A1が同じ正規化パスの通常音声帯として残り、A2の追加時に保持したAudioStreamWAVとA1のCanvasリソースが同一であることを確認。A1を選び直し、未要求の90秒窓が同PCMから得られ、別素材/字幕/履歴/再生停止を保つことを対照にする。最後の参照だけを外す対照は試験2で確認する。A2を外した直後の未選択A1を、新規精密窓の必須条件にしない。既存 `editor_issue_2349_wav_drop_first_visible.gd` の2帯入口と素材を使う。同期しない実操作の採点が必要なら私有プローブを別に承認し、新たな公開試験は増やさない。
3. 正規Godot 4.7.2 headless/Dummy、所有する空の `user://`、各実子の出口・標準エラー・両EOF・残留0を確認する。専用2本は明示 `--script` と `DOT2_WAV_SHORT_FULL_PRIVATE` / `DOT2_WAV_DROP_ZOOM_PRIVATE` の各公式起点値で実行し、既存のWAV下見（56/0）と定位（25/0）は無変更の既存スクリプトで別採点する。前提に未到達・未知診断・時間切れは判定保留。専用2葉は `tests/acceptance` へ同じバイトで置き、無引数の一括試験に環境必須の試験を混ぜない。

## 共有ファイルの順序

#2430の台詞欄だけの変更は行が交差しない。先に統合するなら公式差分が台詞欄だけであることを再確認し、起点を更新する。#1514は取り込み・配置の入口を変更するため、この修正と同時に積まない。#1514が先になる場合は、通常ドロップ・検査済みPCM・音源終端・同素材の参照寿命を新しい公式起点の実試験で再確認してから進む。
