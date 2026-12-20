# #2443 / #1650: Attached outline at zero width — independent Windows evidence

Existing Draft #2502 (b69428dd) changes the opacity guard in the existing vertical stroke shader and adds its dedicated test; its source changes were not modified. Base ff3ab30c with the one-line shader delta only for the green pass. Tested Godot 4.7.2, isolated Windows AMD Radeon/OpenGL Compatibility, 1920×1080, Dummy audio. Launcher's active desktop stayed Default; no user project, data, or material was opened or saved.

| Render entry | Width 0 disabled | Stock width 0 enabled | Candidate width 0 enabled | Maximum RGB gap, stock → candidate |
|---|---|---|---|---|
| Game Canvas | #9d2c2e | #996626 | #9d2c2e | 58 → 0 |
| Editor Preview Canvas | #9d2c2e | #996626 | #9d2c2e | 58 → 0 |
| Full author Workbench preview | #992626 | #996626 | #992626 | 64 → 0 |

The above-half-alpha original patch has alpha 191/255. Width 9 continued to show a green outline outside the source, and lower-alpha (102/255), a transparent hole, an opaque spot, and a separate blue band were unchanged in all three checks. The test compared composited RGB (not an independently sampled source alpha). The original script recorded expected-red exit 1; the candidate recorded green exit 0. Both canvases and the author UI retired their owned instances. The input PNG remained unchanged.

The first two routes used the exact existing dedicated test, and the Workbench was a private supplemental copy opened through edit_shot / seek with authored fixture values. The Workbench itself was real, but mouse effect placement, interactive width entry, a normal launched game title, user hardware coverage beyond this device and publishing were not tested. No modification to the existing protected parent test or authoring/rendering Canvas sources.

Existing protected cutscene_object_filters_shape.gd at 38b05e5eed56754dbfd76437332371340c735bd5: 102/102 on both the baseline and the one-line candidate shader, each exit 0. The script was run as-is, including its own direct game / editor preview canvas coverage.
