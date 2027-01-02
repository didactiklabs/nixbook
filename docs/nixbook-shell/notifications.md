# Notifications

nixbook-shell is the session's notification server. Popups appear at the top of the screen (one card per notification by default, so messages from different people in one app don't merge — `notifications.splitPopups`), and the **right sidebar** (Mod+N) holds the notification centre.

While the right sidebar shows its **Notifications** page (and the screen is on and unlocked), what arrives just appears there: no popup and no cut-in. The sound still plays. The open sidebar on another page also holds popups back, unless it is pinned.

## Acting on notifications

- **Left click** runs the notification's default action (opens the conversation…), **right click** hides the popup, **middle click** discards it.
- **In the centre** (the right panel), the same left click opens what it is about and closes the panel; several from one app are unfolded first. Five or fewer are shown in full; hover one to copy or close it.
- Hovering pauses the timeout; nixbook keeps popups on screen for 15 s.
- **Mark as read** hides the popup but keeps it in the centre, and triggers the app's own mark-as-read action when it has one.
- **Delete** discards it.
- **Reply**: apps that support inline replies get a reply box in the card (Enter sends, Esc cancels); otherwise _Reply_ runs the app's reply action or opens the conversation.
- Notifications are grouped and expandable to show every message.

## Keep on screen

`notifications.persistent` keeps matching popups on screen longer than the others — useful for chat apps: `timeout` is how long in ms, whatever the app asked (60000 by default, 0 until you dismiss them; Settings → Notifications → Keep on screen). They stay in the notification centre after that, and the rule also gives those messages their Reply button. nixbook keeps Discord Phoenix and notifications mentioning Discord, Slack, WhatsApp, Instagram, Facebook or Messenger in their app name or title.

## Cut-ins

Important notifications get the theme's **full-screen cut-in**: the Persona dialogue box with the message typed out, the Chiikawa character popping up with a speech bubble, a Cyberpunk holocall glitching in, or a Ghibli card drifting in on a gust of wind. Click for the default action; Esc, Enter or Space dismiss; you can **reply** from the cut-in.

Which notifications cut in is configured in **Settings → Notifications → Cut-ins** (`notifications.cutIn`): critical urgency, chosen apps, and **rules**:

| Rule syntax               | Matches                                                         |
| ------------------------- | --------------------------------------------------------------- |
| `word`                    | The word anywhere (app name, title, text, hints)                |
| `"word"`                  | The whole word                                                  |
| `a + b`                   | Both                                                            |
| `!x`                      | `x` absent                                                      |
| `app:`, `title:`, `body:` | One field                                                       |
| `last:`                   | The last sender's messages                                      |
| `line:`                   | The body's last line (the newest message of a re-posted thread) |
| `hint:`                   | The notification's hints (e.g. `hint:calendar.google.com`)      |

A **blacklist** of rules vetoes cut-ins (nixbook skips the echo of your own replies). The settings page has a live tester showing which rule decided for the latest notifications; from a terminal:

```bash
nixbook-shell ipc call personaCutIn test "Name" "Message"   # preview
nixbook-shell ipc call personaCutIn explain                 # why the last one did or didn't cut in
```

## Quiet rules

`notifications.quiet` (Settings → Notifications → Quiet) keeps matching notifications out of popups, cut-ins and the chime — they still reach the centre and history. nixbook quiets the copies of calendar reminders that the phone (via KDE Connect) and the browser also send, so only the shell's own reminder pops up.

## Duplicates

`notifications.deduplicate` drops copies: a notification **relayed from your phone** (KDE Connect, GSConnect) of a message a desktop app already showed — within 30 minutes by default, matched strictly on the message — is expired unseen, or replaced by the desktop one if it came first. Bursts of the same app, title and text within 2 seconds are dropped too; the same notification again later in the window (a web app repeating "You have unseen notifications.", a phone re-posting a message) replaces the earlier copy, and a thread re-posted with new lines replaces the old popup. Each message is logged once in the history, and the history is cleaned of duplicates by the same rules when the shell starts or the window changes (`nixbook-shell ipc call notificationHistory dedupe` does it on demand and prints how many it removed). The window used to default to 2 minutes; a config still on that value is raised to 30 minutes once.

## History

Every notification is kept in a **history** (`notifications.history`, 30 days by default, 0 = forever), even after you dismiss it from the centre: the centre's history button shows it with search, day headers and per-entry delete, plus "older than 7 / 30 days" and "delete all". The same controls and the retention are in Settings → Notifications → History.

```bash
nixbook-shell ipc call notificationHistory count
nixbook-shell ipc call notificationHistory deleteOlderThan 7
nixbook-shell ipc call notificationHistory dedupe
```

AI coding workspaces can read it with the [`notification-history` ocm module](/user/ai-workspaces#modules-for-workspaces), and desktop agents with their `notifications` tool.

## Do Not Disturb

Do Not Disturb silences popups and sounds, including calendar reminders. Notifications still reach the notification centre.

- **For a while**: right click the bell in the bar (a menu right under it), the Notifications quick toggle (or its arrow when it is wide), or click the notification centre's Do Not Disturb button (a dialog in the right panel): they offer 30 minutes, 1, 2 or 4 hours, until tomorrow morning (8:00) or until you turn it off. A timed one ends by itself, shows when (the quick toggle says _Silent until 17:06_, the bell's card too) and lasts through a shell restart; one with no end doesn't.
- **On and off**: a click on the quick toggle turns it on with no end, or off.
- **From a script**: `nixbook-shell ipc call notifications dndFor 60` (minutes, `0` for no end), `dnd on|off|status`, `dndMenu` (the right panel's dialog).
