# Dawarich & AirTrail

Where you have been and what you have flown, in DAI: your self-hosted
[Dawarich](https://github.com/Freika/dawarich) (location history) and
[AirTrail](https://github.com/johanohly/AirTrail) (flight log). DAI reads
them, adds to them, corrects them and deletes from them, in the chat.

## Turning them on

Each has its own switch in **Settings → Apps & accounts**:

1. **Let DAI use Dawarich** (`dawarich.enable`) or **Let DAI use AirTrail**
   (`airtrail.enable`).
2. The address, filled in with nixbook's own (`https://dawarich.rpcu.io`,
   `https://airtrail.rpcu.io`); type another one for your own server.
3. **API key**:
   - Dawarich: the key on your account page.
   - AirTrail: **Settings → Security → API Keys**. Give it full access for DAI
     to add and change flights; with a read-only one it only looks.
4. **Save and check**: the key is tried on the server, then kept in your
   keyring, never in `config.json`.

The switches and addresses can also be set in Nix (locked in the menu then);
the keys still go in from Settings:

```nix
customHomeManagerModules.nixbookShellConfig.settings.dawarich = {
  enable = true;
  url = "https://dawarich.example.org";
};
```

While a switch is off, DAI doesn't know the server is there and nothing talks
to it.

## What to ask

- "Where was I on 3 May?", "How many days was I in Japan this year?"
- "Add a visit to the dentist yesterday from 2 to 3 pm", "Confirm last week's
  suggested visits, except the petrol station"
- "Make a trip of my week in Lisbon", "That ride on Monday was a train, not a
  car"
- "Import ~/Downloads/walk.gpx into Dawarich"
- "Add my flight AF1234 tomorrow, seat 12A", "What did I fly most this year?"
- "Which of my AirTrail flights have no visit in Dawarich that day?"

With [code mode](./desktop-agents#code-mode) on (the default), DAI sees only
the tools' names and works from a script: a year of visits is gone through
there, and only the answer comes back to the model.

## What it may do

- Reading goes through unasked. Adding and changing shows up in the chat.
- Deleting, merging visits, public shares (AirTrail), webhooks (Dawarich) and
  anything done through the general API tool **ask you first**, each time
  unless you allow it on the [trust ladder](./desktop-agents#trust-ladder).
  Deletions are for good on both servers.
- Never from DAI: your account, password, sign-ins and roles, and the
  addresses and keys of the other servers Dawarich uses (Immich,
  PhotoPrism…). Change those in Dawarich or AirTrail.
- What DAI reads goes to Claude, like the rest of the chat. Your location
  history says a lot about you: leave Dawarich off if you'd rather it didn't.

The servers' tools and command line are described under
[Custom packages](../packages/#travel-mcp).
