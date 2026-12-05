# SparkyFitness

Your self-hosted [SparkyFitness](https://github.com/CodeWithCJ/SparkyFitness)
(food diary, calories and macros, workouts, water, weight, sleep…) on the
desktop and in DAI: two desktop widgets, **Activity** and **Nutrition**, and
SparkyFitness's own tools for the assistant. Workouts and food are logged
where they already are (a watch's sync, the SparkyFitness app); the widgets
show them, and take the water you drink.

## Turning it on

**Settings → Apps & accounts → SparkyFitness**:

1. **Use SparkyFitness** (`sparkyFitness.enable`).
2. **SparkyFitness address**: the address of its web app, e.g.
   `https://fitness.example.org` (it serves both `/api` and `/mcp`; a trailing
   `/api` is dropped).
3. **API key**: make one in SparkyFitness under **Settings → API keys**. With
   a read-only key the widgets show everything but can't add water, and DAI
   reads but can't log.
4. **Save and check**: the key is tried on the server, then kept in your
   keyring (`service=sparkyfitness-mcp`), never in `config.json`.

The switch and the address can also be set in Nix (locked in the menu then);
the key still goes in from Settings:

```nix
customHomeManagerModules.nixbookShellConfig.settings.sparkyFitness = {
  enable = true;
  url = "https://fitness.example.org";
};
```

Nothing talks to SparkyFitness while the switch is off.

## The widgets

Right-click the desktop → **Widgets**, or **Settings → Desktop widgets**:

- **Activity**: today's minutes trained and calories burned, the minutes
  of the last 7 days, today's sessions (a workout with its exercises, or a run), your
  streak (days in a row with a session, counted from yesterday while today
  has none yet), how many of the last 7 days you trained, and a 12-week
  **heatmap** of the minutes trained each day, Monday at the top, today
  outlined. Hover a day for its numbers. The calories a device syncs on its
  own ("Active Calories") don't count as a workout.
- **Nutrition**: a ring of the calories eaten against the day's goal (what is
  left, or how much over), protein, carbs, fat and water against their
  goals, what training burned, and **water to add**: **+250 ml**, **+500 ml**,
  or an amount typed in the field (1 to 5000 ml; Enter or **+** adds it).
  Water is added to the day's total, as SparkyFitness's own water logging
  does; to take some back, edit the day in SparkyFitness.

Both are 2 columns of the [desktop's grid](./desktop-and-wallpapers#desktop-widgets) wide by default; drag their bottom-right corner to make them 3 or 4 (a column at a time), and they are 2 rows tall, or just what their content needs when more.

They read SparkyFitness when they come on screen and every 5 minutes while
they stay there (nothing while the screens are off). ↻ refreshes, ↗ opens
SparkyFitness in the browser.

## DAI

DAI gets every tool SparkyFitness's own MCP endpoint has (food and meals,
exercises and workouts, goals, water, weight and check-ins, sleep, fasting,
reports, coaching…), with your key: ask "what did I eat today?", "log 200 g
of chicken for lunch", "how many gym sessions this month?". Turn them off
for the chat in **Settings → Assistant → Apps it can use** (they're listed
only while SparkyFitness is on).

The tools come through `sparkyfitness-mcp` ([packages](../packages/#sparkyfitness-mcp)),
which relays the server's tool list and calls as they are, so they are always
your server's version's (SparkyFitness 1.13 or newer).

## Privacy

- **The API key** is in your keyring only (`service=sparkyfitness-mcp`), sent to your server as a bearer token, never printed, logged, put in a tool result or in a configuration file.
- **DAI's privacy mask** covers SparkyFitness's tools like the other apps': what they answer reaches Claude with known people's names as stand-ins (a family member's, say), and their arguments get the real names back on their way to your server.
- **Desktop agents** see your food and workouts only through those tools, which you can switch off for the chat (Settings → Assistant → Apps it can use): the widgets' own data (`ipc call sparkyFitness status`) is refused to them.
- **On this computer**: the day's data stays in the shell's memory; the workout history's totals per day (minutes, calories, sessions: no food, no names) are kept in `$XDG_RUNTIME_DIR` (memory, yours only, gone at logout) so a refresh doesn't read 12 weeks again; the tool list (no data of yours) in `~/.cache/sparkyfitness-mcp`.
- **On screen**: the widgets are on the desktop like the others, so a screenshot of the desktop or a screen share showing it shows them.

## Cost

The widgets read SparkyFitness only while one is on screen (not behind windows, not with the screens off), every 5 minutes: today's summary and the newest 30 workouts (the whole 12 weeks once an hour, or when the day changes). DAI's tool list is fetched once an hour at most, not at every message. Nothing animates.

## From the command line

```sh
nixbook-shell ipc call sparkyFitness status    # what the widgets have (JSON)
nixbook-shell ipc call sparkyFitness refresh
nixbook-shell ipc call sparkyFitness open      # the web app
```
