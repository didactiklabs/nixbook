# Calendar & tasks

nixbook-shell's calendars, reminders and to-do lists come from your [accounts](./accounts) (Google, iCloud, Fastmail, Nextcloud or any CalDAV server), through its own backend, `nixbook-accounts`. Several accounts show together; without any, everything is kept on this computer ([This computer](./accounts#without-sync-this-computer)).

## Connect an account

Every calendar widget has the same button: it opens the Calendar window; right-click syncs now. Accounts are added from the [accounts window](./accounts#add-an-account) (the Calendar window's account button, or `nixbook-shell ipc call accounts launch`).

## The Calendar window

Open it from the launcher (**Calendar**), a click on the bar clock or on a day of the desktop calendar, a calendar widget's button, or `nixbook-shell ipc call calendar launch` (`open YYYY-MM-DD` for a day).

- **Four views**, the last one used kept: **Day** (D), **Week** (W), **Month** (M) and **Agenda** (A). Events have their calendar's colour as a tint under readable text; a red line marks now, all-day events and trips are bars above the hours (three rows, then "+N").
- **Drag** over the empty hours to make an event of that length (a double click makes an hour). Drag an event to **move** it, to another day too, or its lower edge to change its **end**; in the month, drag it to another day. It moves at once and **Undo** stays for 6 seconds. An occurrence of a series moves alone.
- **Click an event** to read it on the right: when, place (opens the map), notes, reminders, calendar, and **Join** for a meeting. **Edit** (E) opens the editor: title, all day, start and end, calendar, repeat, reminders (or the calendar's own), place or meeting link, notes; for a recurring event, **This event** or **All events** (changing all from one occurrence moves each the same way). **Delete** (Del) asks first. Events of a read-only calendar can't be moved nor edited.
- **Search** (/ or Ctrl+F): title, place, notes and calendar, accents aside, from a year back to a year ahead; what is to come first.
- **The left side** (the menu button hides it): **New event**, a small month to jump to a day, and every calendar of every account, Google's subscribed ones included. A click turns a calendar off: its events are hidden everywhere (the window, the widgets, the next events), it has no reminders, and Google's aren't fetched any more. Each starts as in Google Calendar; your choice is kept on this computer and Google Calendar's own selection doesn't change.

| Key                     | Action                                                       |
| ----------------------- | ------------------------------------------------------------ |
| `D` `W` `M` `A`         | Day, week, month, agenda                                     |
| `T`                     | Today                                                        |
| `Page Up` / `Page Down` | The day, week or month before / after (`K` / `J` too)        |
| `Left` / `Right`        | The day before / after (`Up` / `Down`: a week, in the month) |
| `N`                     | New event                                                    |
| `Enter`                 | The day's events (in the month)                              |
| `E` / `Del`             | Edit / delete the event shown                                |
| `/`                     | Search                                                       |
| `F5`                    | Sync                                                         |
| `Esc`                   | Close the right side, then the search                        |

In a narrow window the left side slides over the view, the week shows three days, and an event takes the whole width.

Changes go to the event's account at once. The shell syncs every `calendar.refreshMinutes` (30), and on demand.

## Where events show up

- **Calendars**: dots on the days of the sidebar, desktop and bar-clock calendars. The sidebar's Calendar page lists the day's events under the month, with an _add event_ button: today's, or those of the day you click.
- **Next events**: the bar clock popup lists them, and so do:
  - the **Next Event** bar widget — "in 12 min" and the title, the following ones on hover; click **joins the meeting** when it starts within 10 minutes, otherwise opens the Calendar window;
  - the **Next Event** desktop widget — the next event large with a _Join_ button, and the three after it.

## Tasks

The **to-do list** — in the sidebar, as a desktop widget, in the bar clock popup, and from the launcher's _add task_ — is your accounts' task lists: Google Tasks, the to-do lists of a CalDAV server such as iCloud's Reminders, and those kept on [this computer](./accounts#without-sync-this-computer). The **Tasks** window shows each list as a column, subtasks under their parent, and a _Deadlines_ column.

## Reminders

Reminders are the shell's own notifications (app **Calendar**): one at each reminder time of an event (its own reminders, else its calendar's, as set in Google Calendar or on the server), with **Join** (a meeting link), **Snooze** (5 minutes) and **Open** (the Calendar window on that day). They stay until handled and are silenced by Do Not Disturb; the Persona theme shows them as a cut-in (rule `app:^"Calendar"`). A reminder missed while the shell wasn't running still shows if it is at most 10 minutes late. Copies of the same reminder from your phone or browser can be [quieted](./notifications#quiet-rules).

## Ask the assistant

The [config assistant](./ai-assistant) answers questions such as "how do I sync my Google calendar?", and desktop agents read and change your calendar through the [`calendar` tool](./desktop-agents#what-agents-can-do): the next events, a day, the calendars, creating, changing and deleting events (they ask you before deleting), and turning calendars on or off ("hide the holidays").
