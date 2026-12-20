# #1638 / #2505: Explain the empty bookmark list

Registered in #228 comment-7858989066. Independent reproduction and management scope: #1638 comment-7883022762 and #228 comment-7883023086. The implementation belongs to the existing Draft #2505. #2504 is a separate address-entry change in the same file and must be integrated before synchronization.

```scope
allow: prototypes/09_strategy/scripts/strategy/cutscene_explorer_panel.gd
allow: prototypes/09_strategy/tests/acceptance/author_media_bookmark_empty.gd
```

Only opening the bookmarks menu by left-click when the current media pane has no saved bookmarks adds the disabled heading explaining future entries. Initial bookmarking remains usable. A populated menu must list the saved entries without the heading. The existing area context menu still removes a bookmark, and the empty left-click menu then shows the heading again.

Do not change path-entry errors, filename keyboard entry, right-click contents, navigation history under ordinary add/remove, other media panes, playback time, edit history, or the scene. The dedicated isolated real-GUI case must pass after updating to the merge base that already contains #2504.
