# Nicegram in chat list v2 (`Sources/Nicegram/`)

Nicegram's additions to chat list v2, ported from the legacy list. Module notes: [`../../CLAUDE.md`](../../CLAUDE.md).

## Which screen opens

Nicegram adds nothing to the decision: `latchChatListV2` (`submodules/TelegramUI/Sources/SharedAccountContext.swift`)
is upstream's again. v2 opens unless the server's killswitch `ios_killswitch_disable_chat_list_v2` or Debug Settings ▸
"Chat list: legacy screen [Restart App]" says otherwise; a change takes effect at the next launch.

## What is where

- `ChatListV2NicegramState.swift`: the screen's Nicegram subscriptions (visibility, keywords, the current folder).
  `ChatListV2Screen+Nicegram.swift`: the folder the list reopens on, and the Hidden Chats tip.
- `submodules/ChatListUI/Sources/Nicegram/`: `ChatListNicegramSources.swift`, a screen's Nicegram data sources (pinned
  chats, the widget's height, hidden chats, visibility) and the values a page builds its rows from;
  `ChatListNicegramHeader.swift`, the Nicegram button and the Folder for Keywords tab. The tip is a
  `ChatListMenuHost` method, which both chat lists provide.
- The hooks: the `// Nicegram …` lines and blocks of this module's other files, and two in ChatListUI's legacy code
  (`ChatContextMenus.swift`, `ChatListController.swift`).

A hook copies a block of the legacy list, or is the plumbing a copy needs. Change a copy and its original together
while both screens ship, and keep an anchor true when a merge moves it. The lines a hook copies are named in its
comment as a `CLC:`/`CLCN:`/`CLN:` range in `ChatListController.swift`, `ChatListControllerNode.swift` or
`Node/ChatListNode.swift` under `submodules/ChatListUI/Sources`, but not every hook names them (the Business guards do
not). Every original is a block under a `// Nicegram …` marker there: grep it once a merge has moved the lines.
The remembered folder's are named `NCG-7102 bottom folders fix` (the reopen) and `Switch to filter id` (the write).

A capability both chat lists expose to outside code is a requirement of `ChatListController` or `ChatListMenuHost` —
the protocols that already reach both screens — never a Nicegram protocol the caller casts to.

## What the code cannot state

- **`NGSettings.lastFolder` is written on every folder selection** and used once, at the first folders emission of
  `reloadFolders()` (`initialSelection`, above the `let selected = …` line). The read must stay above that function's
  `shared.updateFolders(…)` calls: they set the current host, which `ChatListV2NicegramState.subscribeCurrentFolder`
  writes down on every value after the screen's first; a read below them finds the remembered folder overwritten.
- **`ChatListMenuHost.showTooltipOnAssistantButton` is `@MainActor`** because its caller, the Hide action in
  ChatListUI's `ChatContextMenus.swift`, runs in a `Task` that inherits no actor. Without the attribute the `await`
  there is a marker only, and the tip would touch views and present its screen off the main actor.
- **The rows, the tab and the button have no test** (this repository has none for them): they are checked against the
  legacy list on a device, reached through the Debug Settings row above.
