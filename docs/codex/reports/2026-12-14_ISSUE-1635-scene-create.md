# #1635 シーンリストの＋・－と「シーンを作成」

## 1. 概要
wave1226/vahren-extension、codex/1635-scene-create。起点 f15d0278。仕様 1b06d2a4、7d5d51b7。#1563 第1段階。

## 2. 実機照合
専用の隔離デスクトップでAviUtl2 2.1.21aのシーンリスト見出しをクリック。作成窓のクライアント446×367、欄の位置と候補を測定した。初期名Scene1を選択。解像度7件、フレームレート11件、サンプリングレート8件。幅と高さの両方が解像度の組を持つ。実機でOK後の作品は display.scene=1、Rootの帯は増えずScene1に切替。空のScene1で－を押すと確認画面なしでRootに戻った。

![実機と開発版の作成窓](images/issue-1635-scene-create.png)

## 3. 実装・操作
- cutscene_scene_dialog.gd の open、cutscene_scene_heading.gd、cutscene_list_panel.gd。＋、一覧メニュー、時間軸のシーン名メニューから作成。名前、ラベル、解像度、レートと背景色を指定してOK。閉じると破棄。
- cutscene_scene_navigation.gd の next_title、create_scene、current_scene、branch、switch_scene、delete_scene。既存の埋め込み帯と区別し、編集用の独立面をRootの editor_scenes に置く。尺はRootと同じ値を採用。一覧で切替、－は独立面だけ。削除はRootの履歴で取り消す。
- cutscene_editor.gd、cutscene_sample.gd。独立面を起点に別窓の子の編集と入力検査を行う。独立面自体は再生用の埋め込みの深さに数えない。

## 4. 検証
Godot 4.7.2、別デスクトップ、音声Dummy。1920×1080、1366×768。初回は埋め込み窓の座標を誤り、親画面を通したマウス入力に修正。別窓、同名2面、履歴、親の帯・時刻の維持、解像度候補を確認。独立レビューで指摘された子の反映経路、独立面の入力検査、名前の二重保持を修正し再レビュー済み。

- editor_issue_1635_scene_create 48、panel_lists 18、scene_heading 36、open_child 74、editor_cutscene_compositions 32。
- check_cutscene_compositions 23、composition_refs 11、composition_loop 17。合計259件成功、構文7ファイル成功。

## 5. 残り
設定値は編集用に保持。再生の寸法・時間・音声処理、独立面の帯としての配置、配布用の素材収集とは未接続。動画出力は対象外で下部の出力欄は無効表示。プリセットも未接続。文字の太さ、プリセットボタン、選択枠は差が残る。シーンの並べ替え、複製、設定の再編集はこのPRに含まない。
