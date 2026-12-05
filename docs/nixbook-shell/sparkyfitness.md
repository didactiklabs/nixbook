# SparkyFitness

Your self-hosted [SparkyFitness](https://github.com/CodeWithCJ/SparkyFitness)
(food diary, calories and macros, workouts, water, weight, sleep…) on the
desktop and in DAI: two desktop widgets, **Activity** and **Nutrition**, and
SparkyFitness's own tools for the assistant. Workouts and food are logged
where they already are (a watch's sync, the SparkyFitness app); the widgets
only show them.

## Turning it on

**Settings → Apps & accounts → SparkyFitness**:

1. **Use SparkyFitness** (`sparkyFitness.enable`).
2. **SparkyFitness address**: the address of its web app, e.g.
   `https://fitness.example.org` (it serves both `/api` and `/mcp`; a trailing
   `/api` is dropped).
3. **API key**: make one in SparkyFitness under **Settings → API keys**. A
   read-only key is enough for the widgets; DAI then reads but can't log.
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
  goals, what training burned, and a 12-week **heatmap** of the calories
  eaten against the goal: full colour within 10 % of it, lighter under it,
  the error colour over it, empty when nothing was logged; with the days on
  target and the days logged.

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

## From the command line

```sh
nixbook-shell ipc call sparkyFitness status    # what the widgets have (JSON)
nixbook-shell ipc call sparkyFitness refresh
nixbook-shell ipc call sparkyFitness open      # the web app
```
