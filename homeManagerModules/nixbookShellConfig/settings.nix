# nixbook-shell settings shared by every machine running the shell (the defaults of
# customHomeManagerModules.nixbookShellConfig.settings; a profile's own `settings`
# override them key by key). Every key here, and every key in a profile's
# `nixbookShellConfig.settings`, is applied on each
# activation and shown LOCKED in the Settings menu (red lock, control
# disabled). The lock list is generated from these attrsets at build time, so
# deleting a line here (or in a profile) unlocks that setting in the running
# shell after the next switch; anything not set in Nix keeps the shell's
# built-in default and stays editable from the menu, persisting across
# restarts and switches.
#
# Only list values that differ from the shell's built-in defaults
# (nixbook-shell/builtin-defaults.json, i.e. src/modules/common/Config.qml).
# `nixbook-shell config diff` prints the settings you changed from the menu as Nix
# lines, ready to paste here or into a profile's `nixbookShellConfig.settings`.
{ pkgs }:
{
  appearance = {
    # Color generation (appearance.palette.type and
    # appearance.wallpaperTheming.*) is left to the menu (Settings >
    # Appearance > Color generation, the scheme button of the wallpaper
    # picker): it applies live. Terminal theming recolours open terminals
    # over stylix's colours (stylixConfig.nix + kittyConfig.nix) until it is
    # turned off again.
    transparency = {
      enable = true;
    };
  };
  apps = {
    # By its store path: the power menu starts it through niri, whose
    # environment hasn't the shell's PATH (a bare `btop` wasn't found).
    taskManager = "kitty -1 -e ${pkgs.btop}/bin/btop";
  };
  background = {
    centeredWallpaperShape = "Heart";
    # wallpaperAnimation: chosen in the menu (Settings > Wallpaper).
  };
  # bar and dock: the shell's built-in defaults (Config.qml) are nixbook's
  # bar and dock, so they stay editable from the menu. Set one in a
  # profile's `nixbookShellConfig.settings` to pin it there.
  lock = {
    blur = {
      enable = false;
    };
  };
  notifications = {
    # Popup duration in ms (built-in 7000) for notifications that don't set
    # their own expiry; hovering a popup still pauses it.
    timeout = 15000;
    # Messages from people stay on screen longer (persistent.timeout, built-in
    # 60 s; editable in Settings), and their Reply button needs this rule.
    # Matched on the app name (exact) or keywords in the app name / title / notification hints
    # (not the message text), case-insensitive — browser notifications come
    # from the browser (e.g. "Twilight") with the site in the title.
    persistent = {
      apps = [
        "Vesktop"
        "Slack"
      ];
      keywords = [
        "Discord"
        "Slack"
        "WhatsApp"
        "Instagram"
        "Facebook"
        "Messenger"
        # SMS through Google Messages in the browser (the title is the
        # phone number; the site is in the notification hints).
        "messages.google.com"
        # The mesh's messages (services/Mesh.qml: hint x-nixbook-mesh).
        "nixbook-mesh"
      ];
    };
    # No popup, cut-in or chime (still in the notification centre and the
    # history): calendar reminders the shell already shows, as the
    # phone's Google Calendar app mirrors them (KDE Connect, title
    # "Calendar"/"Agenda") and as Google Calendar in the browser does
    # (the site in the notification hints).
    quiet.keywords = [
      "app:KDE Connect + title:^\"Calendar\""
      "app:KDE Connect + title:^\"Agenda\""
      "hint:calendar.google.com"
    ];
    # Persona style: full-screen cut-in for critical notifications and
    # calendar reminders (the shell's own, app "Calendar"; the other copies
    # are quiet above);
    # people (friends, mentions of the user) are personal and
    # added per user profile (e.g. profiles/totoro/khoa). Rules are matched
    # case-insensitively on app name, title, text and hints; "a + b" needs
    # both, "!a" absent, "app:/title:/body:/hint:" one field, quotes a whole
    # word, "^" the start of the field (NotificationUtils.ruleMatches). Test
    # them live in Settings → Notifications → Persona cut-in.
    cutIn.keywords = [
      "app:^\"Calendar\""
      # A mesh message to you alone (not one to everyone).
      "hint:\"nixbook-mesh-direct\""
    ];
    # Never a cut-in, whatever matched above: my own replies. The phone
    # updates the chat notification with the message I just sent and KDE
    # Connect mirrors it (the whole thread, my message last), so it would
    # match the friend's rule. "last:" is that last message; mine start with
    # "You: …" (or the user's own name, in the profile).
    cutIn.blacklist = [
      "last:^\"You:\""
      "last:^\"Vous:\""
      "last:^\"Bạn:\""
    ];
  };
  # The mesh between our desktops (services/Mesh.qml): the ntfy server on
  # the RPCU production cluster (../atlas, clusters/production/ntfy). Each
  # person's access token and the mesh key are set in Settings > Mesh
  # (keyring), never here.
  mesh = {
    server = "https://ntfy.rpcu.io";
  };
  overlay = {
    openingZoomAnimation = false;
  };
  sidebar = {
    cornerOpen = {
      clicklessCornerEnd = false;
      enable = false;
    };
    quickSliders = {
      showMic = true;
    };
  };
  sounds = {
    battery = true;
  };
  time = {
    secondPrecision = true;
  };
  # The bar's update indicator (UpdatesCount) compares /etc/nixos/version
  # with this repository's main branch.
  updates = {
    repoUrl = "https://github.com/didactiklabs/nixbook";
  };
}
