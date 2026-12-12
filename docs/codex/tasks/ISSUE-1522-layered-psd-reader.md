# ISSUE-1522 PSDのレイヤーとクリッピング情報を読む

担当 Codex。起点 95a434b2、枝 codex/1522-layered-psd-reader。親 #1160、関連 #1517。

Adobe PSDとPSBの8ビットRGB画像を、ファイルの奥から手前のレイヤー順で読む。RGBA画像、名前、ピクセル矩形、表示状態、不透明度、合成モード、グループ境界、同じグループのクリッピング先を保持する。RAW・PackBits・ZIP・8ビットZIP予測の実バイト列を試験する。レイヤーマスクや効果のデータは識別情報を返し、合成とタイムラインへの適用は後続で扱う。追加のランタイムや外部コマンドは使わない。

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_psd_reader.gd
allow: prototypes/09_strategy/scripts/strategy/cutscene_psd_reader.gd.uid
allow: prototypes/09_strategy/tests/check_cutscene_psd_reader.gd
allow: prototypes/09_strategy/tests/check_cutscene_psd_reader.gd.uid
allow: docs/codex/reports/2026-12-12_ISSUE-1522-layered-psd-reader.md
```