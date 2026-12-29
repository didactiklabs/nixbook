# Paperless

Your papers, in DAI: your self-hosted
[Paperless-ngx](https://docs.paperless-ngx.com) (letters, invoices, contracts,
payslips, scanned and filed). DAI finds and reads documents, files new ones,
and sorts and tags them, in the chat. It needs Paperless-ngx 3.5 or newer.

## Turning it on

In **Settings → Apps & accounts → Paperless**:

1. **Let DAI use Paperless** (`paperless.enable`).
2. The address, filled in with nixbook's own
   (`https://vhang.paperless.production.rpcu.lan`); type another one for your
   own server.
3. **API key**: in Paperless, your user menu → **My Profile → API Auth
   Token**. DAI can do there what your user can.
4. **Save and check**: the key is tried on the server, then kept in your
   keyring, never in `config.json`.

The switch and the address can also be set in Nix (locked in the menu then);
the key still goes in from Settings:

```nix
customHomeManagerModules.nixbookShellConfig.settings.paperless = {
  enable = true;
  url = "https://paperless.example.org";
};
```

While the switch is off, DAI doesn't know the server is there and nothing talks
to it.

## What to ask

- "Find my rental contract", "When does the warranty of the dishwasher end?"
- "How much did I pay for electricity this year, month by month?"
- "File ~/Downloads/invoice.pdf in Paperless, from the plumber"
- "Tag last month's invoices taxes 2026", "What is still in the inbox?"
- "Download my last three payslips": they go to `~/Downloads/Paperless`

## What it may do

- Reading goes through unasked. Filing, tagging and changing shows up in the
  chat.
- Deleting, merging, emailing a document, making a public link, mail rules,
  workflows (they can email, delete or send documents elsewhere) and emptying
  the trash **ask you first**, each time unless you allow it on the
  [trust ladder](./desktop-agents#trust-ladder). Deleted documents stay in
  Paperless's trash until it is emptied.
- Only files of your home, outside hidden folders, can be filed.
- Never from DAI: users, groups, your profile, mail accounts and the server's
  configuration. Change those in Paperless.
- What DAI reads goes to Claude, like the rest of the chat, with names, phone
  numbers, streets, bank accounts and identity numbers
  [hidden](./ai-assistant#private-details); what a paper says (amounts, dates,
  a diagnosis) isn't. Give DAI the key of a Paperless user who can't see the
  papers no model should read, or leave Paperless off.

The server and its command line are described under
[Custom packages](../packages/#paperless-mcp).
