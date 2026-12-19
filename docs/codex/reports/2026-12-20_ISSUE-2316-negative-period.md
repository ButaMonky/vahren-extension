# ISSUE-2316 検証結果

- 本線 `e6511daba` に追従し、ソース `847e3342` の Native build 50548901799 が出力したWindows x64 DLLを使用。SHA256 `98FB1479159E81857DDEC70D18B221B7406CCC828BAEC9C791BD2B3E07B34925`。
- Windows Godot 4.7.2：追撃10/10。互換ONでは−1が4発、−2が2発に復帰。0・互換OFFでは発生せず、正1/2は維持。原作互換の縦長弾9/9、残像の対照も成功。
- 同じソースHEADのLinux/Windows GoldenとWindowsネイティブDLL smokeは成功。対象は有限寿命の静止互換弾のみ。旧セーブ、永続弾、通常の動く弾は変更していません。
