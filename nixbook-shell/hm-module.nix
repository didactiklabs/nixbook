{
  config,
  options,
  pkgs,
  lib,
  osConfig ? null,
  ...
}:
# programs.nixbook-shell: runs nixbook-shell as a user service, publishes the
# settings set in Nix (applied on every activation and locked in the shell's
# Settings menu) and the machine context its AI chat and config assistant use.
let
  cfg = config.programs.nixbook-shell;
  # Imported directly, not taken from cfg.package: the `settings` option type
  # is generated from it, and option types can't depend on config.
  settingsLib = import ./lib.nix { inherit lib; };
  inherit (cfg.package.passthru) configName;

  jsonFormat = pkgs.formats.json { };

  # Options that became shell settings (editable in the menu too): set in
  # Nix, they are forwarded to `settings`, with a warning.
  renamedToSettings = [
    {
      from = "splash.enable";
      to = "appearance.loadingScreen.early";
      value = cfg.splash.enable;
    }
    {
      from = "echoCancel.callApps";
      to = "audio.calls.apps";
      value = cfg.echoCancel.callApps;
    }
    {
      from = "echoCancel.callSites";
      to = "audio.calls.sites";
      value = cfg.echoCancel.callSites;
    }
  ];
  splashCondition = pkgs.writeShellScript "nixbook-shell-splash-condition" ''
    ! ${pkgs.systemd}/bin/systemctl --user is-active --quiet nixbook-shell.service || exit 1
    # The shell already started in this niri session (its loading screen left
    # the session's niri socket here): a switch restarting this unit while the
    # shell restarts too, or a shell crash. No loading screen over the desktop.
    marker="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/nixbook-shell/boot-splash-shown"
    if [ -n "''${NIRI_SOCKET:-}" ] && [ -s "$marker" ] \
      && [ "$(cat "$marker" 2>/dev/null)" = "$NIRI_SOCKET" ]; then
      exit 1
    fi
    settings="''${XDG_CONFIG_HOME:-$HOME/.config}/nixbook-shell/config.json"
    [ ! -s "$settings" ] && exit 0
    # Off only when the setting says so (an unreadable file: shown).
    [ "$(${lib.getExe pkgs.jq} -r '.appearance.loadingScreen.early' "$settings" 2>/dev/null)" != false ]
  '';
  # The agents' preferences moved from desktopMcp.settings to the shell's
  # settings (ai.agents; scripts/desktop-mcp/00-core.py SHELL_PREFERENCES).
  movedAgentKeys = lib.intersectLists (lib.attrNames cfg.desktopMcp.settings) [
    "tools"
    "askBeforeSending"
    "actionsPerMinute"
    "screenshotMaxEdge"
    "screenshotFormat"
    "screenshotQuality"
    "ocrLanguages"
    "memoryPromptChars"
    "memoryMaxNotes"
    "memoryLearn"
    "memoryModel"
    "personalPromptChars"
    "personalMaxEntries"
    "personalContacts"
    "personalContactsAccount"
    "initiativeMaxPerDay"
    "initiativeGapMinutes"
    "initiativeQuietHours"
    "initiativeCallsPerDay"
    "routineAgentPerDay"
    "routineModel"
    "habitsKeepDays"
    "habitsAgents"
    "habitsWeeklyReport"
    "habitsTheme"
    "habitsOpenAtUsualTime"
    "habitsMusic"
    "habitsMusicKeepDays"
  ];

  # Everything set in Nix: applied on every activation with Nix winning, and
  # locked in the Settings menu. Keys Nix doesn't set are never touched: they
  # keep the shell's built-in default or the value chosen from the menu.
  pinnedSettings = settingsLib.pinnedSettings cfg.settings;
  pinnedPaths = settingsLib.flattenPaths [ ] pinnedSettings;
  pinnedFile = jsonFormat.generate "nixbook-shell-pinned.json" pinnedSettings;
  nixManagedFile = jsonFormat.generate "nix-managed.json" {
    paths = pinnedPaths;
  };

  # Where the running shell renders the apps' colours (services/AppTheming.qml,
  # which apps is up to Settings > Appearance): the Qt palette qt6ct/qt5ct read.
  appsDir = "${config.xdg.stateHome}/quickshell/user/generated/apps";
  terminalThemeDir = "${config.xdg.stateHome}/quickshell/user/generated/terminal";
  # A new interactive shell in a terminal other than kitty (which includes
  # the theme itself) starts with the generated colours. `$(<file)` is read
  # by the shell itself, without running cat.
  replayTerminalColors = ''
    if [[ $- == *i* && -t 1 && "$TERM" != xterm-kitty && -r "${terminalThemeDir}/sequences.txt" ]]; then
      printf '%s' "$(<"${terminalThemeDir}/sequences.txt")"
    fi
  '';

  # A failed command, for Claude (ai.initiative.terminal / recentContext,
  # src/services/RecentContext.qml): the last one, written to the shell's
  # runtime dir only while the shell made terminal-on there; the command
  # and its exit code, never its output; not Ctrl+C, nor a command starting
  # with a space.
  failedCommandZsh = ''
    if [[ -o interactive ]]; then
      zmodload zsh/datetime 2>/dev/null
      __nixbook_cmd=""
      __nixbook_preexec() { __nixbook_cmd="$1"; }
      __nixbook_precmd() {
        local code=$? cmd=$__nixbook_cmd dir="''${XDG_RUNTIME_DIR:-/run/user/$UID}/nixbook-shell"
        __nixbook_cmd=""
        [[ -n $cmd && $cmd != " "* && -e $dir/terminal-on ]] || return 0
        (( code != 0 && code != 130 && code != 148 )) || return 0
        cmd=''${cmd//$'\n'/ }
        printf '%s\t%s\t%s\t%s\n' "$EPOCHSECONDS" "$code" "$PWD" "''${cmd//$'\t'/ }" >| "$dir/terminal-failed"
      }
      autoload -Uz add-zsh-hook
      add-zsh-hook preexec __nixbook_preexec
      add-zsh-hook precmd __nixbook_precmd
    fi
  '';
  failedCommandBash = ''
    if [[ $- == *i* ]]; then
      __nixbook_last=""
      __nixbook_precmd() {
        local code=$? dir="''${XDG_RUNTIME_DIR:-/run/user/$UID}/nixbook-shell" n cmd
        [[ -e $dir/terminal-on ]] || return 0
        read -r n cmd < <(HISTTIMEFORMAT= history 1)
        # No new command (an empty line), or one kept out of the history.
        [[ $n != "$__nixbook_last" ]] || return 0
        __nixbook_last=$n
        [[ -n $cmd ]] || return 0
        (( code != 0 && code != 130 && code != 148 )) || return 0
        printf '%s\t%s\t%s\t%s\n' "$(date +%s)" "$code" "$PWD" "''${cmd//$'\t'/ }" >| "$dir/terminal-failed"
      }
      PROMPT_COMMAND="__nixbook_precmd''${PROMPT_COMMAND:+;$PROMPT_COMMAND}"
    fi
  '';

  # Neovim keymaps from an evaluated nixvim configuration
  # (`programs.nixvim`, when its Home Manager module is imported): read after
  # every override, so they are the keys Neovim really gets. Only these
  # fields are read (a keymap's removed `lua` option throws when touched).
  nixvim = config.programs.nixvim or null;
  nixvimEnabled = nixvim != null && (nixvim.enable or false);
  nixvimKeymap =
    scope: km:
    let
      action = km.action or null;
      lspBuf = km.lspBufAction or null;
    in
    {
      inherit (km) key;
      inherit scope;
      mode = km.mode or "n";
      action =
        if lspBuf != null then
          "vim.lsp.buf.${lspBuf}()"
        else if builtins.isAttrs action then
          action.__raw or (builtins.toJSON action)
        else
          action;
      lua = lspBuf != null || builtins.isAttrs action;
      desc = km.options.desc or null;
    };
  # "after/ftplugin/markdown.lua" -> "filetype:markdown"
  nixvimFileScope =
    name:
    let
      ft = builtins.match "(after/)?ftplugin/([^/]+)\\.(lua|vim)" name;
    in
    if ft != null then "filetype:${builtins.elemAt ft 1}" else "file:${name}";
  nixvimKeymaps = lib.optionals nixvimEnabled (
    map (nixvimKeymap null) (nixvim.keymaps or [ ])
    ++ lib.concatLists (
      lib.mapAttrsToList (event: map (nixvimKeymap "event:${event}")) (nixvim.keymapsOnEvents or { })
    )
    ++ map (nixvimKeymap "event:LspAttach") (nixvim.lsp.keymaps or [ ])
    ++ lib.concatLists (
      lib.mapAttrsToList (name: file: map (nixvimKeymap (nixvimFileScope name)) (file.keymaps or [ ])) (
        nixvim.files or { }
      )
    )
  );

  names = pkgList: lib.unique (lib.sort lib.lessThan (map lib.getName pkgList));

  # The operating system as configured, for questions about it ("which
  # kernel?", "is bluetooth on?", "what is my keyboard layout?"). Read from
  # the evaluated NixOS (osConfig) and Home Manager configurations; every
  # lookup has a fallback, so it evaluates on any NixOS release and under
  # standalone Home Manager (no osConfig: only the Home Manager part).
  os = osConfig;
  # Which VPN CLIs the package bundles: those the NixOS system runs, or both
  # under standalone Home Manager (no osConfig to ask).
  vpnClients = {
    withTailscale = os == null || (os.services.tailscale.enable or false);
    withNetbird = os == null || (os.services.netbird.enable or false);
  };
  osGet = path: default: if os == null then default else lib.attrByPath path default os;
  hmGet = path: default: lib.attrByPath path default config;
  osUser = config.home.username;
  pkgName =
    p:
    if p == null then
      null
    else if lib.isDerivation p then
      lib.getName p
    else
      baseNameOf (toString p);
  experimental = osGet [ "nix" "settings" "experimental-features" ] [ ];
  firstLayout = l: if l == null || l == "" then null else lib.head (lib.splitString "," l);
  # Every option set with an `enable` option, on or off (toggles.nix): the
  # NixOS ones from nixbook-shell's NixOS module (nixos-module.nix) when it is
  # imported, the Home Manager ones from this configuration's options.
  osToggles = osGet [ "nixbook-shell" "toggles" ] [ ];
  hmToggles = (import ./toggles.nix { inherit lib; }) {
    inherit options config;
    scope = "home-manager";
  };
  osInfo = {
    nixos = os != null;
    host = osGet [ "networking" "hostName" ] null;
    user = osUser;
    release = osGet [ "system" "nixos" "release" ] null;
    codeName = osGet [ "system" "nixos" "codeName" ] null;
    platform = pkgs.stdenv.hostPlatform.system;
    kernel = if os == null then null else os.boot.kernelPackages.kernel.version;
    timeZone = osGet [ "time" "timeZone" ] null;
    autoTimeZone = osGet [ "services" "automatic-timezoned" "enable" ] false;
    locale = osGet [ "i18n" "defaultLocale" ] null;
    # The compositor's own layout first (niri), else the system's.
    keyboard =
      let
        niri = hmGet [ "programs" "niri" "settings" "input" "keyboard" "xkb" ] { };
        xkb = osGet [ "services" "xserver" "xkb" ] { };
        layout = firstLayout (niri.layout or null);
      in
      if layout != null then
        {
          inherit layout;
          variant = niri.variant or "";
        }
      else
        {
          layout = firstLayout (xkb.layout or null);
          variant = xkb.variant or "";
        };
    bootloader =
      if osGet [ "boot" "lanzaboote" "enable" ] false then
        "systemd-boot (Secure Boot, lanzaboote)"
      else if osGet [ "boot" "loader" "systemd-boot" "enable" ] false then
        "systemd-boot"
      else if osGet [ "boot" "loader" "grub" "enable" ] false then
        "GRUB"
      else
        null;
    shell = pkgName (osGet [ "users" "users" osUser "shell" ] null);
    editor =
      let
        e = hmGet [ "home" "sessionVariables" "EDITOR" ] (
          osGet [ "environment" "variables" "EDITOR" ] null
        );
      in
      if e == null then null else baseNameOf (toString e);
    nix =
      let
        p = osGet [ "nix" "package" ] null;
      in
      if p == null then null else "${lib.getName p} ${lib.getVersion p}";
    flakes = lib.elem "flakes" (
      if builtins.isList experimental then experimental else lib.splitString " " experimental
    );
    users = lib.attrNames (
      lib.filterAttrs (_: u: u.isNormalUser or false) (osGet [ "users" "users" ] { })
    );
    toggles = osToggles ++ hmToggles;
  };

  # How the calendars, contacts and to-do list sync, through the shell's
  # accounts (nixbook-accounts): for the config assistant and the AI chat.
  calendarHowTo = {
    calendarConnect = {
      en = "To sync the shell's calendar, contacts and tasks with Google, open the accounts window (the person icon in a calendar or to-do widget, the Contacts or Calendar window, or `nixbook-shell ipc call accounts launch`) and add Google. Unless the system provides a Google app (nixbook does: you just sign in), the first time it walks you through making your own Google Cloud app (about 5 minutes: a project with the People, Tasks and Calendar APIs, a published app, a Desktop client whose JSON you download); then the browser opens Google's sign-in. iCloud, Fastmail, Nextcloud or another CalDAV/CardDAV server are added in the same window with a user name and an app password. Tokens and passwords are kept in the keyring.";
      fr = "Pour synchroniser le calendrier, les contacts et les tâches du shell avec Google, ouvrez la fenêtre des comptes (l'icône de personne d'un widget calendrier ou tâches, la fenêtre Contacts ou Agenda, ou `nixbook-shell ipc call accounts launch`) et ajoutez Google. Sauf si le système fournit une application Google (nixbook le fait : il suffit de se connecter), la première fois elle vous guide pour créer votre propre application Google Cloud (environ 5 minutes : un projet avec les API People, Tasks et Calendar, une application publiée, un client Desktop dont vous téléchargez le JSON) ; ensuite le navigateur ouvre la connexion Google. iCloud, Fastmail, Nextcloud ou un autre serveur CalDAV/CardDAV s'ajoutent dans la même fenêtre avec un nom d'utilisateur et un mot de passe d'application. Jetons et mots de passe sont gardés dans le trousseau.";
      de = "Um Kalender, Kontakte und Aufgaben der Shell mit Google zu synchronisieren, öffne das Kontenfenster (das Personensymbol in einem Kalender- oder Aufgaben-Widget, das Kontakte- oder Kalenderfenster, oder `nixbook-shell ipc call accounts launch`) und füge Google hinzu. Sofern das System keine Google-App mitbringt (nixbook tut es: du meldest dich nur an), führt es dich beim ersten Mal durch das Anlegen einer eigenen Google-Cloud-App (etwa 5 Minuten: ein Projekt mit den People-, Tasks- und Calendar-APIs, eine veröffentlichte App, ein Desktop-Client, dessen JSON du herunterlädst); danach öffnet der Browser die Google-Anmeldung. iCloud, Fastmail, Nextcloud oder ein anderer CalDAV/CardDAV-Server werden im selben Fenster mit Benutzername und App-Passwort hinzugefügt. Tokens und Passwörter liegen im Schlüsselbund.";
      vi = "Để đồng bộ lịch, danh bạ và công việc của shell với Google, mở cửa sổ tài khoản (biểu tượng người trong widget lịch hoặc công việc, cửa sổ Danh bạ hoặc Lịch, hoặc `nixbook-shell ipc call accounts launch`) và thêm Google. Trừ khi hệ thống đã cung cấp sẵn một ứng dụng Google (nixbook có: bạn chỉ cần đăng nhập), lần đầu cửa sổ hướng dẫn bạn tạo ứng dụng Google Cloud của riêng mình (khoảng 5 phút: một dự án bật các API People, Tasks và Calendar, một ứng dụng đã xuất bản, một client Desktop có tệp JSON để tải về); sau đó trình duyệt mở trang đăng nhập Google. iCloud, Fastmail, Nextcloud hoặc máy chủ CalDAV/CardDAV khác được thêm trong cùng cửa sổ bằng tên người dùng và mật khẩu ứng dụng. Token và mật khẩu được giữ trong keyring.";
    };
    calendarOtherAccounts = {
      en = "Accounts are added and removed in the accounts window (`nixbook-shell ipc call accounts launch`): Google, iCloud, Fastmail, Nextcloud or any CalDAV/CardDAV server (a user name and an app password; iCloud and Fastmail need an app password made in their settings). Several accounts work together: their calendars, contacts and task lists show side by side. Removing an account takes its data out of the shell, not out of the account. From a terminal: `nixbook-accounts status`, `nixbook-accounts add google`, `nixbook-accounts remove <account>`.";
      fr = "Les comptes s'ajoutent et se retirent dans la fenêtre des comptes (`nixbook-shell ipc call accounts launch`) : Google, iCloud, Fastmail, Nextcloud ou tout serveur CalDAV/CardDAV (un nom d'utilisateur et un mot de passe d'application ; iCloud et Fastmail demandent un mot de passe d'application créé dans leurs réglages). Plusieurs comptes fonctionnent ensemble : leurs calendriers, contacts et listes de tâches s'affichent côte à côte. Retirer un compte enlève ses données du shell, pas du compte. Depuis un terminal : `nixbook-accounts status`, `nixbook-accounts add google`, `nixbook-accounts remove <compte>`.";
      de = "Konten werden im Kontenfenster hinzugefügt und entfernt (`nixbook-shell ipc call accounts launch`): Google, iCloud, Fastmail, Nextcloud oder jeder CalDAV/CardDAV-Server (Benutzername und App-Passwort; iCloud und Fastmail brauchen ein App-Passwort aus ihren Einstellungen). Mehrere Konten arbeiten zusammen: ihre Kalender, Kontakte und Aufgabenlisten erscheinen nebeneinander. Ein Konto zu entfernen nimmt seine Daten aus der Shell, nicht aus dem Konto. Im Terminal: `nixbook-accounts status`, `nixbook-accounts add google`, `nixbook-accounts remove <konto>`.";
      vi = "Tài khoản được thêm và gỡ trong cửa sổ tài khoản (`nixbook-shell ipc call accounts launch`): Google, iCloud, Fastmail, Nextcloud hoặc bất kỳ máy chủ CalDAV/CardDAV nào (tên người dùng và mật khẩu ứng dụng; iCloud và Fastmail cần mật khẩu ứng dụng tạo trong phần cài đặt của chúng). Nhiều tài khoản dùng cùng lúc: lịch, danh bạ và danh sách công việc của chúng hiện cạnh nhau. Gỡ một tài khoản chỉ xóa dữ liệu khỏi shell, không xóa khỏi tài khoản. Từ terminal: `nixbook-accounts status`, `nixbook-accounts add google`, `nixbook-accounts remove <tài-khoản>`.";
    };
    calendarEvents = {
      en = "Calendar events show as dots in the sidebar, desktop and bar clock calendars; the Next Event bar widget and desktop widget (desktop right click > Widgets) show the next ones, with a Join button for meetings. The Calendar window (launcher entry Calendar, a click on the bar clock or a calendar day, `nixbook-shell ipc call calendar launch`) shows the month and each day's events; an event opens in its editor (title, time, calendar, repeat, reminders, place; for a recurring event, this occurrence or all of them), New (Ctrl+N) adds one. Changes go to the event's account at once; the shell syncs every 30 minutes (setting `calendar.refreshMinutes`), and the sync button (the sidebar calendar's header, the Calendar window, F5) syncs now.";
      fr = "Les événements du calendrier apparaissent en points dans les calendriers du panneau latéral, du bureau et de l'horloge de la barre ; le widget de barre et le widget de bureau Prochain événement (clic droit sur le bureau > Widgets) montrent les prochains, avec un bouton Rejoindre pour les réunions. La fenêtre Agenda (entrée Calendar du lanceur, un clic sur l'horloge de la barre ou un jour du calendrier, `nixbook-shell ipc call calendar launch`) montre le mois et les événements de chaque jour ; un événement s'ouvre dans son éditeur (titre, heure, calendrier, répétition, rappels, lieu ; pour un événement récurrent, cette occurrence ou toutes), Nouveau (Ctrl+N) en ajoute un. Les modifications partent tout de suite vers le compte de l'événement ; le shell synchronise toutes les 30 minutes (réglage `calendar.refreshMinutes`), et le bouton de synchronisation (en-tête du calendrier du panneau latéral, fenêtre Agenda, F5) synchronise tout de suite.";
      de = "Kalendertermine erscheinen als Punkte in den Kalendern der Seitenleiste, des Desktops und der Leistenuhr; das Leisten- und das Desktop-Widget Nächster Termin (Rechtsklick auf den Desktop > Widgets) zeigen die nächsten, mit einem Beitreten-Knopf für Besprechungen. Das Kalenderfenster (Starter-Eintrag Calendar, ein Klick auf die Leistenuhr oder einen Kalendertag, `nixbook-shell ipc call calendar launch`) zeigt den Monat und die Termine jedes Tages; ein Termin öffnet sich im Editor (Titel, Zeit, Kalender, Wiederholung, Erinnerungen, Ort; bei wiederkehrenden Terminen dieses Vorkommen oder alle), Neu (Strg+N) legt einen an. Änderungen gehen sofort an das Konto des Termins; die Shell synchronisiert alle 30 Minuten (Einstellung `calendar.refreshMinutes`), und der Synchronisieren-Knopf (Kopf des Seitenleisten-Kalenders, Kalenderfenster, F5) synchronisiert sofort.";
      vi = "Sự kiện lịch hiện thành chấm trong lịch ở thanh bên, màn hình nền và đồng hồ trên thanh; widget Sự kiện tiếp theo trên thanh và trên màn hình nền (chuột phải màn hình nền > Widgets) hiện các sự kiện sắp tới, có nút Tham gia cho cuộc họp. Cửa sổ Lịch (mục Calendar trong trình khởi chạy, bấm vào đồng hồ trên thanh hoặc một ngày trong lịch, `nixbook-shell ipc call calendar launch`) hiện cả tháng và sự kiện từng ngày; một sự kiện mở trong trình chỉnh sửa (tiêu đề, thời gian, lịch, lặp lại, nhắc nhở, địa điểm; với sự kiện lặp lại: lần này hoặc tất cả), Mới (Ctrl+N) thêm sự kiện. Thay đổi được gửi ngay đến tài khoản của sự kiện; shell đồng bộ mỗi 30 phút (cài đặt `calendar.refreshMinutes`), và nút đồng bộ (đầu lịch thanh bên, cửa sổ Lịch, F5) đồng bộ ngay.";
    };
    calendarReminders = {
      en = "Calendar reminders are the shell's own notifications (app \"Calendar\"): one at each reminder time of an event (its own reminders, else its calendar's defaults, as set in Google Calendar or on the server), with Join (a meeting link), Snooze 5 min and Open (the Calendar window on that day); it stays until handled and respects Do Not Disturb. An event's reminders are set in its editor (none, at the start, 5, 10, 30 minutes, 1 hour, 1 day before). A reminder missed while the shell wasn't running shows if at most 10 minutes late.";
      fr = "Les rappels du calendrier sont des notifications du shell lui-même (application « Calendar ») : une à chaque horaire de rappel d'un événement (ses propres rappels, sinon ceux par défaut de son calendrier, tels que réglés dans Google Agenda ou sur le serveur), avec Rejoindre (lien de réunion), Reporter 5 min et Ouvrir (la fenêtre Agenda sur ce jour) ; elle reste jusqu'à ce qu'on la traite et respecte Ne pas déranger. Les rappels d'un événement se règlent dans son éditeur (aucun, au début, 5, 10, 30 minutes, 1 heure, 1 jour avant). Un rappel manqué pendant que le shell ne tournait pas s'affiche s'il a au plus 10 minutes de retard.";
      de = "Kalendererinnerungen sind Benachrichtigungen der Shell selbst (App „Calendar“): eine zu jeder Erinnerungszeit eines Termins (seine eigenen Erinnerungen, sonst die Standardwerte seines Kalenders, wie in Google Kalender oder auf dem Server eingestellt), mit Beitreten (Besprechungslink), 5 Min. schlummern und Öffnen (das Kalenderfenster an diesem Tag); sie bleibt, bis sie erledigt ist, und respektiert Nicht stören. Die Erinnerungen eines Termins stellst du in seinem Editor ein (keine, zu Beginn, 5, 10, 30 Minuten, 1 Stunde, 1 Tag vorher). Eine verpasste Erinnerung, während die Shell nicht lief, erscheint, wenn sie höchstens 10 Minuten zu spät ist.";
      vi = "Nhắc nhở lịch là thông báo của chính shell (ứng dụng \"Calendar\"): một thông báo vào mỗi thời điểm nhắc của sự kiện (nhắc nhở riêng của sự kiện, nếu không thì mặc định của lịch, như đã đặt trong Google Lịch hoặc trên máy chủ), có nút Tham gia (liên kết họp), Báo lại 5 phút và Mở (cửa sổ Lịch vào ngày đó); thông báo ở lại đến khi được xử lý và tôn trọng chế độ Không làm phiền. Nhắc nhở của sự kiện được đặt trong trình chỉnh sửa (không có, lúc bắt đầu, 5, 10, 30 phút, 1 giờ, 1 ngày trước). Nhắc nhở bị lỡ khi shell không chạy vẫn hiện nếu trễ không quá 10 phút.";
    };
    calendarTasks = {
      en = "The to-do list (sidebar, desktop widget, bar clock popup, the launcher's add task) is your accounts' task lists (Google Tasks, the to-do lists of a CalDAV server such as iCloud's Reminders) once an account is added: adding, ticking, moving and deleting a task changes it in its account, new tasks go to the first task list, and finished tasks stay listed for 14 days. Without an account it is a local list.";
      fr = "La liste de tâches (panneau latéral, widget du bureau, popup de l'horloge, l'ajout de tâche du lanceur) est formée des listes de tâches de vos comptes (Google Tasks, les listes de tâches d'un serveur CalDAV comme les Rappels d'iCloud) dès qu'un compte est ajouté : ajouter, cocher, déplacer ou supprimer une tâche la modifie dans son compte, les nouvelles tâches vont dans la première liste, et les tâches terminées restent affichées 14 jours. Sans compte, c'est une liste locale.";
      de = "Die Aufgabenliste (Seitenleiste, Desktop-Widget, Uhr-Popup der Leiste, Aufgabe hinzufügen im Starter) besteht aus den Aufgabenlisten deiner Konten (Google Tasks, die Aufgabenlisten eines CalDAV-Servers wie die Erinnerungen von iCloud), sobald ein Konto hinzugefügt ist: Hinzufügen, Abhaken, Verschieben und Löschen ändert die Aufgabe in ihrem Konto, neue Aufgaben landen in der ersten Aufgabenliste, und erledigte bleiben 14 Tage sichtbar. Ohne Konto ist es eine lokale Liste.";
      vi = "Danh sách công việc (thanh bên, widget màn hình nền, popup đồng hồ trên thanh, thêm công việc từ trình khởi chạy) là các danh sách công việc của tài khoản bạn (Google Tasks, danh sách việc của máy chủ CalDAV như Lời nhắc của iCloud) khi đã thêm tài khoản: thêm, đánh dấu xong, chuyển và xóa công việc sẽ thay đổi trong tài khoản của nó, công việc mới vào danh sách đầu tiên, và công việc đã xong vẫn hiện trong 14 ngày. Khi chưa có tài khoản, đó là danh sách cục bộ.";
    };
    calendarTroubleshoot = {
      en = "If the calendar, contacts or to-do list aren't synced, open the accounts window (`nixbook-shell ipc call accounts launch`): an account that needs signing in again says so (Sign in). From a terminal, `nixbook-accounts status` shows each account and its last sync failure, and `nixbook-accounts calendar sync`, `contacts sync` or `tasks sync` sync now (their error, if any, is printed). The local copies are in ~/.local/state/nixbook-accounts/.";
      fr = "Si le calendrier, les contacts ou la liste de tâches ne se synchronisent pas, ouvrez la fenêtre des comptes (`nixbook-shell ipc call accounts launch`) : un compte à reconnecter le signale (Se connecter). Depuis un terminal, `nixbook-accounts status` montre chaque compte et son dernier échec de synchronisation, et `nixbook-accounts calendar sync`, `contacts sync` ou `tasks sync` synchronisent tout de suite (en affichant l'erreur s'il y en a une). Les copies locales sont dans ~/.local/state/nixbook-accounts/.";
      de = "Wenn Kalender, Kontakte oder Aufgabenliste nicht synchronisiert werden, öffne das Kontenfenster (`nixbook-shell ipc call accounts launch`): ein Konto, das neu angemeldet werden muss, sagt es (Anmelden). Im Terminal zeigt `nixbook-accounts status` jedes Konto und seinen letzten Synchronisierungsfehler, und `nixbook-accounts calendar sync`, `contacts sync` oder `tasks sync` synchronisieren sofort (mit dem Fehler, falls einer auftritt). Die lokalen Kopien liegen in ~/.local/state/nixbook-accounts/.";
      vi = "Nếu lịch, danh bạ hoặc danh sách công việc không đồng bộ, mở cửa sổ tài khoản (`nixbook-shell ipc call accounts launch`): tài khoản cần đăng nhập lại sẽ báo (Đăng nhập). Từ terminal, `nixbook-accounts status` hiện từng tài khoản và lỗi đồng bộ gần nhất, và `nixbook-accounts calendar sync`, `contacts sync` hoặc `tasks sync` đồng bộ ngay (in ra lỗi nếu có). Bản sao cục bộ nằm trong ~/.local/state/nixbook-accounts/.";
    };
  };

  # The shell's own features (themes, notifications, the chat panel): for
  # the config assistant and the AI chat. Keep these up to date with every
  # feature added or changed (AGENTS.md).
  shellHowTo = {
    settingsPages = {
      en = "How the shell's Settings window (Mod+Escape) is laid out: its sidebar groups the pages as Look & feel (Quick; Appearance: colour generation, transparency, fonts; Themes: the theme, its variants and their wallpapers, each theme's style; Wallpaper: desktop, lock and login wallpapers and the selector; Desktop widgets), Shell (Bar; Notifications: popups, cut-ins, keep on screen, quiet rules, history; Panels; Lock screen; Window layouts), AI assistant (Assistant: AI features, desktop control, DAI in the side panel, the AI chat; Privacy & trust; On its own: talking first, the smart clipboard, routines; Memory; Self-improvement), Connected (Mesh; Apps & accounts: Google Keep, Jellyfin, YouTube Music) and System (General: time, battery, language; Sound: sounds, ringtones, echo cancellation; Services: network, launcher search, save paths, updates, weather; Niri). Click a group's name to fold it; Ctrl+F searches every setting.";
      fr = "Comment est organisée la fenêtre Paramètres du shell (Mod+Échap) : sa barre latérale regroupe les pages en Look & feel (Quick ; Appearance : génération des couleurs, transparence, polices ; Themes : le thème, ses variantes et leurs fonds d'écran, le style de chaque thème ; Wallpaper : fonds d'écran du bureau, du verrouillage et de la connexion, et le sélecteur ; Desktop widgets), Shell (Bar ; Notifications : popups, cut-ins, garder à l'écran, règles de silence, historique ; Panels ; Lock screen ; Window layouts), AI assistant (Assistant : fonctions d'IA, contrôle du bureau, DAI dans le panneau latéral, le chat IA ; Privacy & trust ; On its own : parler de lui-même, le presse-papiers intelligent, les routines ; Memory ; Self-improvement), Connected (Mesh ; Apps & accounts : Google Keep, Jellyfin, YouTube Music) et System (General : heure, batterie, langue ; Sound : sons, sonneries, annulation d'écho ; Services : réseau, recherche du lanceur, chemins d'enregistrement, mises à jour, météo ; Niri). Cliquez sur le nom d'un groupe pour le replier ; Ctrl+F cherche dans tous les réglages.";
      de = "Wie das Einstellungsfenster der Shell (Mod+Escape) aufgebaut ist: seine Seitenleiste gruppiert die Seiten in Look & feel (Quick; Appearance: Farberzeugung, Transparenz, Schriften; Themes: das Design, seine Varianten und ihre Hintergrundbilder, der Stil jedes Designs; Wallpaper: Hintergrundbilder für Desktop, Sperr- und Anmeldebildschirm und die Auswahl; Desktop widgets), Shell (Bar; Notifications: Popups, Cut-ins, auf dem Bildschirm halten, Ruheregeln, Verlauf; Panels; Lock screen; Window layouts), AI assistant (Assistant: KI-Funktionen, Desktop-Steuerung, DAI in der Seitenleiste, der KI-Chat; Privacy & trust; On its own: von sich aus reden, die intelligente Zwischenablage, Routinen; Memory; Self-improvement), Connected (Mesh; Apps & accounts: Google Keep, Jellyfin, YouTube Music) und System (General: Zeit, Akku, Sprache; Sound: Töne, Klingeltöne, Echounterdrückung; Services: Netzwerk, Starter-Suche, Speicherpfade, Updates, Wetter; Niri). Ein Klick auf den Namen einer Gruppe klappt sie ein; Strg+F durchsucht alle Einstellungen.";
      vi = "Cách bố trí cửa sổ Cài đặt của shell (Mod+Escape): thanh bên nhóm các trang thành Look & feel (Quick; Appearance: tạo màu, độ trong suốt, phông chữ; Themes: chủ đề, các biến thể và hình nền của chúng, phong cách của từng chủ đề; Wallpaper: hình nền màn hình, màn hình khóa và đăng nhập, cùng trình chọn; Desktop widgets), Shell (Bar; Notifications: cửa sổ bật lên, cut-in, giữ trên màn hình, quy tắc im lặng, lịch sử; Panels; Lock screen; Window layouts), AI assistant (Assistant: tính năng AI, điều khiển máy tính, DAI trong bảng bên, chat AI; Privacy & trust; On its own: tự lên tiếng, bộ nhớ tạm thông minh, thói quen tự động; Memory; Self-improvement), Connected (Mesh; Apps & accounts: Google Keep, Jellyfin, YouTube Music) và System (General: giờ, pin, ngôn ngữ; Sound: âm thanh, nhạc chuông, khử tiếng vọng; Services: mạng, tìm kiếm của trình khởi chạy, đường dẫn lưu, cập nhật, thời tiết; Niri). Bấm vào tên một nhóm để thu gọn; Ctrl+F tìm trong mọi cài đặt.";
    };
    agentsHeadless = {
      en = "How DAI and the other desktop agents do things: the most direct way that needs no mouse or keyboard first — a tool made for it (an app's or service's own MCP tools: calendar, notes, music, Jellyfin, the phone; Discord, the shell, windows and apps), then the app itself without input (web pages in Zen and the bridged apps through the page, other apps through their accessibility tree), then keyboard shortcuts, and mouse clicks only last. The first ways work in the background: your mouse, keyboard and focus stay yours while it works.";
      fr = "Comment DAI et les autres agents du bureau font les choses : d'abord le moyen le plus direct, sans souris ni clavier — un outil fait pour ça (les outils MCP d'une application ou d'un service : agenda, notes, musique, Jellyfin, le téléphone ; Discord, le shell, les fenêtres et les applications), puis l'application elle-même sans saisie (les pages web dans Zen et les applications reliées par la page, les autres par leur arbre d'accessibilité), puis les raccourcis clavier, et les clics de souris en dernier. Les premiers moyens travaillent en arrière-plan : votre souris, votre clavier et le focus restent à vous pendant qu'il travaille.";
      de = "Wie DAI und die anderen Desktop-Agenten vorgehen: zuerst der direkteste Weg ohne Maus und Tastatur — ein Werkzeug dafür (die MCP-Werkzeuge einer App oder eines Dienstes: Kalender, Notizen, Musik, Jellyfin, das Telefon; Discord, die Shell, Fenster und Apps), dann die App selbst ohne Eingabe (Webseiten in Zen und die angebundenen Apps über die Seite, andere Apps über ihren Barrierefreiheitsbaum), dann Tastenkürzel und Mausklicks erst zuletzt. Die ersten Wege laufen im Hintergrund: Maus, Tastatur und Fokus bleiben bei dir, während es arbeitet.";
      vi = "Cách DAI và các tác tử máy tính khác làm việc: trước hết là cách trực tiếp nhất không cần chuột hay bàn phím — một công cụ dành cho việc đó (công cụ MCP của ứng dụng hay dịch vụ: lịch, ghi chú, nhạc, Jellyfin, điện thoại; Discord, shell, cửa sổ và ứng dụng), rồi đến chính ứng dụng mà không cần nhập (trang web trong Zen và các ứng dụng được nối qua trang, ứng dụng khác qua cây trợ năng), rồi phím tắt, và nhấp chuột là cuối cùng. Các cách đầu chạy ở nền: chuột, bàn phím và tiêu điểm vẫn là của bạn khi nó làm việc.";
    };
    alwaysAllow = {
      en = "How to stop being asked for permission for one thing: before an agent sends, reacts, pays or deletes in your name, a notification asks you; click Always allow there, and that one thing (sending in that Discord channel, that button on that site) is done without asking from then on. To take it back: Settings > Assistant > Desktop control > Things it no longer asks, then Ask again (or Ask again for all of them).";
      fr = "Comment ne plus être sollicité pour une chose : avant qu'un agent envoie, réagisse, paie ou supprime en votre nom, une notification vous le demande ; cliquez sur Toujours autoriser (Always allow), et cette seule chose (envoyer dans ce salon Discord, ce bouton sur ce site) se fait ensuite sans demander. Pour revenir en arrière : Paramètres > Assistant > Contrôle du bureau > Ce qu'il ne demande plus, puis Redemander (ou tout redemander).";
      de = "Wie du für eine Sache nicht mehr gefragt wirst: bevor ein Agent in deinem Namen sendet, reagiert, bezahlt oder löscht, fragt eine Benachrichtigung; klicke dort auf Immer erlauben (Always allow), und genau diese Sache (in diesem Discord-Kanal senden, dieser Knopf auf dieser Seite) geschieht danach ohne Nachfrage. Zurücknehmen: Einstellungen > Assistent > Desktop-Steuerung > Was er nicht mehr fragt, dann Wieder fragen (oder alle wieder fragen).";
      vi = "Cách để không bị hỏi lại cho một việc: trước khi tác tử gửi, thả cảm xúc, thanh toán hay xóa thay bạn, một thông báo sẽ hỏi bạn; bấm Luôn cho phép (Always allow) ở đó, và đúng việc đó (gửi trong kênh Discord đó, nút đó trên trang đó) sẽ được làm mà không hỏi nữa. Để rút lại: Cài đặt > Trợ lý > Điều khiển máy tính > Những việc không còn hỏi, rồi Hỏi lại (hoặc hỏi lại tất cả).";
    };
    privatePeople = {
      en = "How DAI keeps people private: names, emails, phones, addresses and the words you list (Settings > Privacy & trust > Private details) are hidden before any model reads them, and come back on this computer. A person is shown to the model as a stand-in name, always the same and never one of your contacts' (Alan might be Brisa to it): it then writes that name instead of making one up, and you and the tools get the real one (searching Discord for Brisa finds Alan). Emails, phones, a Discord name a contact's notes give and the rest stay placeholders like ⟦Email 1⟧. In Discord and Slack everyone it reads is hidden, contact or not (bots aside). Turn off People as stand-in names for placeholders everywhere.";
      fr = "Comment DAI garde les gens privés : noms, e-mails, téléphones, adresses et les mots que vous listez (Paramètres > Confidentialité et confiance > Détails privés) sont cachés avant qu'un modèle ne les lise, et reviennent sur cet ordinateur. Une personne est montrée au modèle sous un nom de remplacement, toujours le même et jamais celui d'un de vos contacts (Alan peut être Brisa pour lui) : il écrit alors ce nom au lieu d'en inventer un, et vous comme les outils recevez le vrai (chercher Brisa sur Discord trouve Alan). E-mails, téléphones, un pseudo Discord noté dans un contact et le reste restent des repères comme ⟦Email 1⟧. Dans Discord et Slack, tous ceux qu'il lit sont cachés, contacts ou non (sauf les bots). Désactivez Personnes sous un nom de remplacement pour des repères partout.";
      de = "Wie DAI Personen privat hält: Namen, E-Mails, Telefonnummern, Adressen und die Wörter, die du einträgst (Einstellungen > Datenschutz & Vertrauen > Private Angaben), werden versteckt, bevor ein Modell sie liest, und kommen auf diesem Computer zurück. Eine Person sieht das Modell unter einem Ersatznamen, immer demselben und nie dem eines deiner Kontakte (Alan ist für es vielleicht Brisa): es schreibt dann diesen Namen, statt einen zu erfinden, und du wie die Werkzeuge bekommt den echten (Brisa auf Discord suchen findet Alan). E-Mails, Telefonnummern, ein Discord-Name aus den Notizen eines Kontakts und der Rest bleiben Platzhalter wie ⟦Email 1⟧. In Discord und Slack wird jeder versteckt, den es liest, Kontakt oder nicht (außer Bots). Schalte Personen unter Ersatznamen aus für Platzhalter überall.";
      vi = "DAI giữ riêng tư cho mọi người thế nào: tên, email, số điện thoại, địa chỉ và các từ bạn liệt kê (Cài đặt > Riêng tư & tin cậy > Thông tin riêng tư) được ẩn trước khi mô hình nào đọc, và trở lại trên máy này. Một người được hiện cho mô hình bằng một tên thay thế, luôn giống nhau và không bao giờ là tên của một liên hệ của bạn (Alan có thể là Brisa với nó): nó viết tên đó thay vì tự bịa ra, còn bạn và các công cụ nhận tên thật (tìm Brisa trên Discord sẽ thấy Alan). Email, số điện thoại, tên Discord ghi trong ghi chú của một liên hệ và phần còn lại vẫn là ký hiệu như ⟦Email 1⟧. Trong Discord và Slack, mọi người nó đọc đều được ẩn, liên hệ hay không (trừ bot). Tắt Người dưới tên thay thế để dùng ký hiệu ở mọi nơi.";
    };
    privateWindowsIncognito = {
      en = "Private windows and the desktop agents: a private browsing (incognito) window, a password manager and a password prompt are never shown to DAI or any agent. They are listed by their app only, without their title; they can't be read (ui_read) or used through the page tools, and no screenshot or screen reading is taken while one is in view on that monitor (a floating one: only where it is). Move it to another workspace and screenshots work again. One-time codes and bank, payment or password-manager notifications are never read either: DAI only sees that one came. Nor is a password, a code or a key you copied: the clipboard is refused when it looks like a secret (a commit hash or a UUID is read). A Kiroshi scan (Mod+K) still sends the picture of the screen you asked it to read.";
      fr = "Les fenêtres privées et les agents du bureau : une fenêtre de navigation privée, un gestionnaire de mots de passe et une demande de mot de passe ne sont jamais montrés à DAI ni à un agent. Ils sont listés par leur application seulement, sans leur titre ; ils ne peuvent pas être lus (ui_read) ni utilisés par les outils de page, et aucune capture ni lecture d'écran n'est faite tant qu'il y en a une visible sur cet écran (une fenêtre flottante : seulement là où elle est). Déplacez-la vers un autre espace et les captures reviennent. Les codes à usage unique et les notifications de banque, de paiement ou de gestionnaire de mots de passe ne sont jamais lus non plus : DAI voit seulement qu'il y en a eu une. Pas plus qu'un mot de passe, un code ou une clé que vous avez copié : le presse-papiers est refusé quand il ressemble à un secret (un hash de commit ou un UUID est lu). Un scan Kiroshi (Mod+K) envoie tout de même l'image de l'écran que vous lui demandez de lire.";
      de = "Private Fenster und die Desktop-Agenten: ein privates Browserfenster, ein Passwortmanager und eine Passwortabfrage werden DAI oder einem Agenten nie gezeigt. Sie werden nur mit ihrer App aufgeführt, ohne Titel; sie können nicht gelesen (ui_read) oder über die Seitenwerkzeuge benutzt werden, und es wird kein Screenshot und keine Bildschirmlesung gemacht, solange eines auf diesem Monitor zu sehen ist (ein schwebendes: nur dort, wo es ist). Verschiebe es auf einen anderen Arbeitsbereich, und Screenshots gehen wieder. Einmalcodes und Benachrichtigungen von Banken, Zahlungen oder Passwortmanagern werden ebenfalls nie gelesen: DAI sieht nur, dass eine kam. Ebenso wenig ein Passwort, ein Code oder ein Schlüssel, den du kopiert hast: die Zwischenablage wird abgelehnt, wenn sie wie ein Geheimnis aussieht (ein Commit-Hash oder eine UUID wird gelesen). Ein Kiroshi-Scan (Mod+K) schickt trotzdem das Bild des Bildschirms, den du lesen lässt.";
      vi = "Cửa sổ riêng tư và các tác nhân màn hình: cửa sổ duyệt riêng tư, trình quản lý mật khẩu và hộp hỏi mật khẩu không bao giờ được hiện cho DAI hay tác nhân nào. Chúng chỉ được liệt kê theo ứng dụng, không có tiêu đề; không thể đọc (ui_read) hay dùng qua các công cụ trang, và không có ảnh chụp hay đọc màn hình nào khi một cửa sổ như vậy đang hiện trên màn hình đó (cửa sổ nổi: chỉ ở chỗ nó nằm). Chuyển nó sang không gian làm việc khác là chụp lại được. Mã dùng một lần và thông báo của ngân hàng, thanh toán hay trình quản lý mật khẩu cũng không bao giờ được đọc: DAI chỉ biết là có một thông báo đến. Mật khẩu, mã hay khóa bạn vừa sao chép cũng vậy: bộ nhớ tạm bị từ chối khi trông giống một bí mật (mã commit hay UUID thì vẫn đọc được). Quét Kiroshi (Mod+K) vẫn gửi hình màn hình mà bạn bảo nó đọc.";
    };
    themeSwitch = {
      en = "To change the shell's theme, open Settings > Themes (or right click the desktop > Theme) and pick Material (colours from the wallpaper), Persona (Persona 5 Royal, 3 Reload or 4 Revival) Chiikawa (Chiikawa, Usagi or Momonga), Cyberpunk 2077 (Yellow, Red or Cyan) or Studio Ghibli (My Neighbor Totoro, Spirited Away or Princess Mononoke), then its variant. Each theme keeps its own variant and options (palette, animations, shapes, fonts); in Nix it is programs.nixbook-shell.settings.appearance.theme and appearance.<theme>.variant. The Cyberpunk 2077 theme also draws HUD frames behind the panels (cut corners, rulers, tags): switch them off with HUD frames on panels in Settings > Themes > Cyberpunk 2077 style. Every theme but Persona has the Liquid Glass look (after macOS Tahoe): panels with a light specular rim and a soft shadow, macOS-style switches and sliders, the Inter font, calm springs; each theme tunes it (Chiikawa glossy, Cyberpunk neon, Ghibli soft) and it goes with the theme's shapes option. How round the corners are, whatever the theme: Settings > Appearance > Corners > Corner roundness (0 square, 1 the theme's own; pills and round buttons stay round).";
      fr = "Pour changer le thème du shell, ouvrez Paramètres > Thèmes (ou clic droit sur le bureau > Thème) et choisissez Material (couleurs du fond d'écran), Persona (Persona 5 Royal, 3 Reload ou 4 Revival) Chiikawa (Chiikawa, Usagi ou Momonga), Cyberpunk 2077 (Yellow, Red ou Cyan) ou Studio Ghibli (Mon voisin Totoro, Le Voyage de Chihiro ou Princesse Mononoké), puis sa variante. Chaque thème garde sa variante et ses options (palette, animations, formes, polices) ; dans Nix, c'est programs.nixbook-shell.settings.appearance.theme et appearance.<thème>.variant. Le thème Cyberpunk 2077 dessine aussi des cadres HUD derrière les panneaux (coins coupés, règles, étiquettes) : désactivez-les avec HUD frames on panels dans Paramètres > Thèmes > Cyberpunk 2077 style. Tous les thèmes sauf Persona ont l'apparence Liquid Glass (d'après macOS Tahoe) : panneaux avec un liseré lumineux et une ombre douce, interrupteurs et curseurs façon macOS, la police Inter, des animations souples ; chaque thème l'ajuste (Chiikawa brillant, Cyberpunk néon, Ghibli doux) et elle suit l'option Formes du thème. L'arrondi des coins, quel que soit le thème : Paramètres > Apparence > Coins > Arrondi des coins (0 carrés, 1 celui du thème ; les pilules et boutons ronds restent ronds).";
      de = "Um das Design der Shell zu ändern, öffne Einstellungen > Designs (oder Rechtsklick auf den Desktop > Design) und wähle Material (Farben aus dem Hintergrundbild), Persona (Persona 5 Royal, 3 Reload oder 4 Revival) Chiikawa (Chiikawa, Usagi oder Momonga), Cyberpunk 2077 (Yellow, Red oder Cyan) oder Studio Ghibli (Mein Nachbar Totoro, Chihiros Reise ins Zauberland oder Prinzessin Mononoke), dann seine Variante. Jedes Design behält seine Variante und Optionen (Palette, Animationen, Formen, Schriften); in Nix ist es programs.nixbook-shell.settings.appearance.theme und appearance.<design>.variant. Das Cyberpunk-2077-Theme zeichnet außerdem HUD-Rahmen hinter die Panels (abgeschnittene Ecken, Lineale, Etiketten): abschalten mit HUD frames on panels unter Einstellungen > Designs > Cyberpunk 2077 style. Alle Designs außer Persona haben den Liquid-Glass-Look (nach macOS Tahoe): Bedienfelder mit hellem Glanzrand und weichem Schatten, Schalter und Schieberegler wie unter macOS, die Schrift Inter, ruhige Federbewegungen; jedes Design stimmt ihn ab (Chiikawa glänzend, Cyberpunk Neon, Ghibli sanft), und er folgt der Formen-Option des Designs. Wie rund die Ecken sind, bei jedem Design: Einstellungen > Darstellung > Ecken > Eckenrundung (0 eckig, 1 die des Designs; Pillen und runde Knöpfe bleiben rund).";
      vi = "Để đổi giao diện (theme) của shell, mở Cài đặt > Chủ đề (hoặc chuột phải màn hình nền > Theme) và chọn Material (màu theo hình nền), Persona (Persona 5 Royal, 3 Reload hoặc 4 Revival) Chiikawa (Chiikawa, Usagi hoặc Momonga), Cyberpunk 2077 (Yellow, Red hoặc Cyan) hoặc Studio Ghibli (Hàng xóm của tôi là Totoro, Vùng đất linh hồn hoặc Công chúa Mononoke), rồi chọn biến thể. Mỗi theme giữ biến thể và tùy chọn riêng (bảng màu, hiệu ứng, hình dạng, phông chữ); trong Nix là programs.nixbook-shell.settings.appearance.theme và appearance.<theme>.variant. Theme Cyberpunk 2077 còn vẽ khung HUD sau các bảng (góc vát, thước đo, nhãn): tắt bằng HUD frames on panels trong Cài đặt > Chủ đề > Cyberpunk 2077 style. Mọi chủ đề trừ Persona đều có giao diện Liquid Glass (theo macOS Tahoe): bảng có viền sáng bóng và bóng đổ mềm, công tắc và thanh trượt kiểu macOS, phông Inter, chuyển động mượt; mỗi chủ đề tinh chỉnh riêng (Chiikawa bóng bẩy, Cyberpunk neon, Ghibli dịu nhẹ) và nó đi theo tùy chọn hình dạng của chủ đề. Độ bo góc, với mọi theme: Cài đặt > Giao diện > Góc > Độ bo góc (0 là góc vuông, 1 là của theme; nút tròn và dạng viên thuốc vẫn tròn).";
    };
    themeWallpaper = {
      en = "Each theme variant keeps its own desktop, lock screen and login screen wallpapers: switching theme or variant puts them back (the Chiikawa, Cyberpunk and Studio Ghibli variants start with their own desktop wallpaper), and a wallpaper picked while in a variant becomes that variant's. Settings > Themes has a table of every variant: click a cell to choose its desktop, lock or login wallpaper, the × to unset it (the lock screen then uses the desktop wallpaper, the login screen the lock screen's). A switch there turns it off (appearance.wallpaperPerTheme).";
      fr = "Chaque variante de thème garde ses fonds d'écran du bureau, de l'écran de verrouillage et de l'écran de connexion : changer de thème ou de variante les remet (les variantes Chiikawa, Cyberpunk et Studio Ghibli commencent avec leur propre fond de bureau), et un fond choisi dans une variante devient le sien. Paramètres > Thèmes contient un tableau de toutes les variantes : cliquez sur une case pour choisir son fond de bureau, de verrouillage ou de connexion, sur le × pour le retirer (le verrouillage reprend alors le fond du bureau, la connexion celui du verrouillage). Un interrupteur le désactive (appearance.wallpaperPerTheme).";
      de = "Jede Designvariante behält ihre eigenen Hintergrundbilder für Desktop, Sperrbildschirm und Anmeldebildschirm: Beim Wechsel von Design oder Variante kommen sie zurück (die Chiikawa-, Cyberpunk- und Studio-Ghibli-Varianten starten mit ihrem eigenen Desktop-Bild), und ein in einer Variante gewähltes Bild wird zu ihrem. Einstellungen > Designs enthält eine Tabelle aller Varianten: Klick auf eine Zelle wählt ihr Desktop-, Sperr- oder Anmeldebild, das × entfernt es (der Sperrbildschirm nutzt dann das Desktop-Bild, die Anmeldung das des Sperrbildschirms). Ein Schalter schaltet es ab (appearance.wallpaperPerTheme).";
      vi = "Mỗi biến thể theme giữ hình nền riêng cho màn hình nền, màn hình khóa và màn hình đăng nhập: đổi theme hoặc biến thể sẽ đặt lại chúng (các biến thể Chiikawa, Cyberpunk và Studio Ghibli bắt đầu với hình nền riêng), và hình chọn khi đang ở một biến thể sẽ thành của biến thể đó. Cài đặt > Chủ đề có bảng mọi biến thể: bấm vào ô để chọn hình nền màn hình nền, khóa hoặc đăng nhập, bấm × để bỏ (màn hình khóa khi đó dùng hình nền màn hình nền, màn hình đăng nhập dùng hình của màn hình khóa). Một công tắc để tắt (appearance.wallpaperPerTheme).";
    };
    wallpaperFolders = {
      en = "In the wallpaper selector (Mod+W), click a folder to open it; the back arrow beside the title goes back to the previous folder (also Alt+Left or the mouse's back button), Alt+Right goes forward again and Alt+Up opens the parent folder.";
      fr = "Dans le sélecteur de fonds d'écran (Mod+W), cliquez sur un dossier pour l'ouvrir ; la flèche retour à côté du titre revient au dossier précédent (aussi Alt+Gauche ou le bouton précédent de la souris), Alt+Droite avance de nouveau et Alt+Haut ouvre le dossier parent.";
      de = "In der Hintergrundbild-Auswahl (Mod+W) öffnet ein Klick einen Ordner; der Zurück-Pfeil neben dem Titel geht zum vorherigen Ordner zurück (auch Alt+Links oder die Zurück-Taste der Maus), Alt+Rechts wieder vorwärts und Alt+Hoch öffnet den übergeordneten Ordner.";
      vi = "Trong trình chọn hình nền (Mod+W), bấm vào một thư mục để mở; mũi tên quay lại cạnh tiêu đề trở về thư mục trước (hoặc Alt+Trái, hay nút quay lại của chuột), Alt+Phải đi tiếp và Alt+Lên mở thư mục cha.";
    };
    liveWallpapers = {
      en = "Live (video) wallpapers are picked like images: the wallpaper selector (Mod+W) lists videos (mp4, webm, mkv, avi, mov) beside the images, with a thumbnail and a Live badge; click one to apply it (the arrow keys preview its first frame). The transition goes to its first frame, then the video starts playing from it. Settings > Wallpaper > Live Wallpaper Folder adds a Live button among the selector's folders. For quality and battery, the videos of the wallpaper folders are prepared ahead of time in the background (only while plugged in): a copy for each screen at exactly its size (sharp scaling) and at 60 fps (a slower video is motion-interpolated to 60); one not prepared yet plays as it is. Switching from one live wallpaper to another is instant: the video player stays and only changes file. The video pauses whenever its desktop can't be seen (windows over the whole screen, or over all the room a pinned side panel leaves: the video then holds still behind the panel; the lock screen, screens off) and in power-saver mode or on a low battery; unplugging stops the conversion at once (it resumes when plugged in). A charger too weak to keep up (the battery emptying while plugged in) counts as unplugged: a notification says so, the conversion stops and the video pauses until the battery charges again.";
      fr = "Les fonds d'écran animés (vidéo) se choisissent comme des images : le sélecteur de fonds d'écran (Mod+W) liste les vidéos (mp4, webm, mkv, avi, mov) à côté des images, avec une miniature et un badge Live ; cliquez sur l'une pour l'appliquer (les flèches prévisualisent sa première image). La transition va vers sa première image, puis la vidéo démarre à partir d'elle. Paramètres > Fond d'écran > Live Wallpaper Folder ajoute un bouton Live parmi les dossiers du sélecteur. Pour la qualité et la batterie, les vidéos des dossiers de fonds d'écran sont préparées à l'avance en arrière-plan (seulement sur secteur) : une copie pour chaque écran, exactement à sa taille (mise à l'échelle nette) et à 60 i/s (une vidéo plus lente est interpolée à 60) ; une vidéo pas encore préparée passe telle quelle. Passer d'un fond animé à un autre est instantané : le lecteur vidéo reste et change seulement de fichier. La vidéo se met en pause dès que son bureau n'est plus visible (fenêtres sur tout l'écran, ou sur toute la place que laisse un panneau latéral épinglé : la vidéo reste alors figée derrière le panneau ; écran de verrouillage, écrans éteints) et en mode économie d'énergie ou batterie faible ; débrancher arrête aussitôt la conversion (elle reprend une fois rebranché). Un chargeur trop faible (la batterie se vide alors qu'il est branché) compte comme débranché : une notification le signale, la conversion s'arrête et la vidéo se met en pause jusqu'à ce que la batterie recharge.";
      de = "Live-Hintergründe (Videos) werden wie Bilder gewählt: Die Hintergrundbild-Auswahl (Mod+W) listet Videos (mp4, webm, mkv, avi, mov) neben den Bildern, mit Vorschaubild und Live-Abzeichen; ein Klick setzt es (die Pfeiltasten zeigen sein erstes Bild als Vorschau). Der Übergang geht zu seinem ersten Bild, dann läuft das Video von dort an. Einstellungen > Hintergrundbild > Live Wallpaper Folder fügt eine Live-Schaltfläche unter den Ordnern der Auswahl hinzu. Für Qualität und Akku werden die Videos der Hintergrundordner im Voraus im Hintergrund vorbereitet (nur am Netzteil): eine Kopie pro Bildschirm in genau seiner Größe (scharf skaliert) und mit 60 fps (ein langsameres Video wird auf 60 interpoliert); ein noch nicht vorbereitetes läuft wie es ist. Der Wechsel von einem Live-Hintergrund zum anderen ist sofort: Der Videoplayer bleibt und wechselt nur die Datei. Das Video pausiert, sobald sein Desktop nicht zu sehen ist (Fenster über dem ganzen Bildschirm oder über dem ganzen Platz neben einer angehefteten Seitenleiste: das Video steht dann hinter der Leiste still; Sperrbildschirm, Bildschirme aus), sowie im Energiesparmodus oder bei schwachem Akku; Abstecken beendet die Umwandlung sofort (sie geht am Netzteil weiter). Ein zu schwaches Netzteil (der Akku leert sich trotz Netzteil) zählt wie abgesteckt: eine Benachrichtigung sagt es, die Umwandlung stoppt und das Video pausiert, bis der Akku wieder lädt.";
      vi = "Hình nền động (video) được chọn như ảnh: trình chọn hình nền (Mod+W) liệt kê video (mp4, webm, mkv, avi, mov) cạnh các ảnh, có ảnh thu nhỏ và nhãn Live; bấm vào một video để áp dụng (phím mũi tên xem trước khung hình đầu). Hiệu ứng chuyển đi tới khung hình đầu, rồi video bắt đầu phát từ đó. Cài đặt > Hình nền > Live Wallpaper Folder thêm nút Live vào các thư mục của trình chọn. Để có chất lượng tốt và tiết kiệm pin, các video trong thư mục hình nền được chuẩn bị trước ở chế độ nền (chỉ khi đang cắm sạc): một bản sao cho mỗi màn hình đúng kích thước (thu phóng sắc nét) và ở 60 khung hình/giây (video chậm hơn được nội suy lên 60); video chưa được chuẩn bị thì phát nguyên bản. Chuyển từ hình nền động này sang hình nền động khác là tức thì: trình phát video giữ nguyên và chỉ đổi tệp. Video tạm dừng khi màn hình nền không còn nhìn thấy (cửa sổ phủ kín màn hình, hoặc phủ kín phần còn lại bên cạnh một thanh bên đang ghim: khi đó video đứng yên phía sau thanh bên; màn hình khóa, màn hình tắt) và ở chế độ tiết kiệm điện hoặc khi pin yếu; rút sạc sẽ dừng ngay việc chuyển đổi (tiếp tục khi cắm sạc lại). Bộ sạc quá yếu (pin vẫn tụt dù đang cắm sạc) được coi như đã rút sạc: một thông báo cho biết, việc chuyển đổi dừng lại và video tạm dừng cho đến khi pin sạc lên lại.";
    };
    barStyles = {
      en = "The bar is set up in Settings > Bar: Bar position puts it at the top, bottom, left or right; on the left or right it is read bottom-up by default (the end of the layout, power and battery, on top; the launcher and workspaces at the bottom; switch Read the side bar bottom-up off for the other order). Bar style is its shape (Hug, the default, flush with the screen edge; Float, Islands, M3, Panel) and Group style how its widget groups are drawn (none, the default; Pills; Separated; Segmented). In Nix: programs.nixbook-shell.settings.bar.vertical, .bottom, .verticalReversed, .cornerStyle (0 to 4) and .borderless.";
      fr = "La barre se règle dans Paramètres > Barre : Position de la barre la met en haut, en bas, à gauche ou à droite ; à gauche ou à droite elle se lit de bas en haut par défaut (la fin de la disposition, alimentation et batterie, en haut ; le lanceur et les espaces de travail en bas ; désactivez Lire la barre latérale de bas en haut pour l'autre ordre). Style de barre est sa forme (Hug, par défaut, collée au bord de l'écran ; Float, Islands, M3, Panel) et Style des groupes la façon de dessiner ses groupes de widgets (aucun, par défaut ; Pills ; Separated ; Segmented). En Nix : programs.nixbook-shell.settings.bar.vertical, .bottom, .verticalReversed, .cornerStyle (0 à 4) et .borderless.";
      de = "Die Leiste wird unter Einstellungen > Leiste eingerichtet: Leistenposition setzt sie oben, unten, links oder rechts; links oder rechts wird sie standardmäßig von unten nach oben gelesen (das Ende des Layouts, Ein/Aus und Akku, oben; Starter und Arbeitsbereiche unten; schalte Seitenleiste von unten nach oben lesen für die andere Reihenfolge aus). Leistenstil ist ihre Form (Hug, Standard, bündig am Bildschirmrand; Float, Islands, M3, Panel) und Gruppenstil, wie ihre Widget-Gruppen gezeichnet werden (keiner, Standard; Pills; Separated; Segmented). In Nix: programs.nixbook-shell.settings.bar.vertical, .bottom, .verticalReversed, .cornerStyle (0 bis 4) und .borderless.";
      vi = "Thanh được chỉnh trong Cài đặt > Thanh: Vị trí thanh đặt nó ở trên, dưới, trái hoặc phải; ở trái hoặc phải nó mặc định đọc từ dưới lên (cuối bố cục, nút nguồn và pin, ở trên; trình khởi chạy và không gian làm việc ở dưới; tắt Đọc thanh bên từ dưới lên để có thứ tự kia). Kiểu thanh là hình dạng của nó (Hug, mặc định, sát mép màn hình; Float, Islands, M3, Panel) và Kiểu nhóm là cách vẽ các nhóm widget (không, mặc định; Pills; Separated; Segmented). Trong Nix: programs.nixbook-shell.settings.bar.vertical, .bottom, .verticalReversed, .cornerStyle (0 đến 4) và .borderless.";
    };
    rightSidebar = {
      en = "The right sidebar (Mod+N) has your name and the system buttons at the top (edit toggles, reload, Settings, session), then the quick toggles and the brightness, volume and microphone sliders. Below them, one page at a time: Notifications, Mesh, Jellyfin (once Jellyfin is signed in: up next and recently added, a click plays it in mpv on this computer; a series, or an episode's list button, shows its episodes to pick one), Calendar, To Do and Timer, picked in the tab strip (Ctrl+Page Up/Down too); a badge on the bell counts your notifications from another page, and one on the Mesh tab your unread mesh messages, and the panel opens on Notifications when something arrived while it was closed. The Calendar page lists today's events under the month: click a day to list its events, click it again to go back to today. The tabs other than Notifications can be turned off in Settings > Panels > Right Sidebar. The pin in its header (or Ctrl+P inside it) keeps it open beside your windows, which make room for it, on that monitor, even after a reboot; click the pin again to unpin it. Escape and clicks elsewhere don't close it while pinned, but Mod+N does, freeing its room, and Mod+N again opens it pinned (on that monitor). Notification popups still show while it is pinned, unless it shows its Notifications page. A pinned panel goes away while a window is fullscreen on its screen (a film, a game) and comes back after.";
      fr = "Le panneau de droite (Mod+N) affiche votre nom et les boutons système en haut (modifier les bascules, recharger, Paramètres, session), puis les bascules rapides et les curseurs de luminosité, de volume et de micro. En dessous, une page à la fois : Notifications, Mesh, Jellyfin (une fois connecté à Jellyfin : à suivre et ajouts récents, un clic le lance dans mpv sur cet ordinateur ; une série, ou le bouton liste d'un épisode, montre ses épisodes pour en choisir un), Calendrier, À faire et Minuteur, choisies dans la barre d'onglets (ou Ctrl+Page préc./suiv.) ; un badge sur la cloche compte vos notifications depuis une autre page, et un sur l'onglet Mesh vos messages mesh non lus, et le panneau s'ouvre sur Notifications si quelque chose est arrivé pendant qu'il était fermé. La page Calendrier liste les événements du jour sous le mois : cliquez sur un jour pour lister ses événements, cliquez de nouveau pour revenir à aujourd'hui. Les onglets autres que Notifications se désactivent dans Paramètres > Panneaux > Right Sidebar. L'épingle de son en-tête (ou Ctrl+P dedans) le garde ouvert à côté de vos fenêtres, qui lui font de la place, sur cet écran, même après un redémarrage ; cliquez de nouveau sur l'épingle pour le détacher. Échap et les clics ailleurs ne le ferment pas tant qu'il est épinglé, mais Mod+N oui, en libérant sa place, et Mod+N à nouveau le rouvre épinglé (sur cet écran). Les notifications s'affichent toujours en popup quand il est épinglé, sauf s'il montre sa page Notifications. Un panneau épinglé disparaît tant qu'une fenêtre est en plein écran sur son écran (un film, un jeu) et revient ensuite.";
      de = "Die rechte Seitenleiste (Mod+N) zeigt oben deinen Namen und die Systemknöpfe (Schalter bearbeiten, neu laden, Einstellungen, Sitzung), dann die Schnellschalter und die Regler für Helligkeit, Lautstärke und Mikrofon. Darunter eine Seite nach der anderen: Benachrichtigungen, Mesh, Jellyfin (sobald Jellyfin angemeldet ist: als Nächstes und neu hinzugefügt, ein Klick spielt es in mpv auf diesem Rechner; eine Serie oder der Listenknopf einer Folge zeigt ihre Folgen zur Auswahl), Kalender, Aufgaben und Timer, ausgewählt in der Tableiste (auch Strg+Bild auf/ab); ein Zähler an der Glocke zeigt auf anderen Seiten deine Benachrichtigungen, einer am Mesh-Tab deine ungelesenen Mesh-Nachrichten, und die Leiste öffnet sich auf Benachrichtigungen, wenn etwas kam, während sie geschlossen war. Die Kalenderseite listet die heutigen Termine unter dem Monat: Klicke auf einen Tag, um seine Termine zu sehen, und noch einmal, um zu heute zurückzukehren. Die Tabs außer Benachrichtigungen lassen sich unter Einstellungen > Panels > Right Sidebar ausschalten. Die Stecknadel in ihrem Kopf (oder Strg+P darin) hält sie neben deinen Fenstern offen, die ihr Platz machen, auf diesem Bildschirm, auch nach einem Neustart; ein erneuter Klick löst sie. Esc und Klicks daneben schließen sie angeheftet nicht, Mod+N aber schon und gibt ihren Platz frei, und Mod+N öffnet sie wieder angeheftet (auf diesem Bildschirm). Benachrichtigungen erscheinen weiter als Popup, solange sie angeheftet ist, außer sie zeigt ihre Seite Benachrichtigungen. Eine angeheftete Leiste verschwindet, solange ein Fenster auf ihrem Bildschirm im Vollbild ist (ein Film, ein Spiel), und kommt danach zurück.";
      vi = "Thanh bên phải (Mod+N) có tên của bạn và các nút hệ thống ở trên cùng (sửa nút bật tắt, tải lại, Cài đặt, phiên), rồi đến các nút bật tắt nhanh và thanh trượt độ sáng, âm lượng, micrô. Bên dưới là từng trang một: Thông báo, Mesh, Jellyfin (khi đã đăng nhập Jellyfin: xem tiếp và mới thêm, bấm để phát trong mpv trên máy này; một bộ phim, hoặc nút danh sách của một tập, hiện các tập để chọn), Lịch, Việc cần làm và Hẹn giờ, chọn ở dải thẻ (hoặc Ctrl+Page Up/Down); huy hiệu trên chuông đếm thông báo khi bạn ở trang khác, huy hiệu trên thẻ Mesh đếm tin nhắn mesh chưa đọc, và bảng mở ở trang Thông báo nếu có gì đến trong lúc nó đóng. Trang Lịch liệt kê sự kiện hôm nay dưới tháng: bấm vào một ngày để xem sự kiện của ngày đó, bấm lại để về hôm nay. Có thể tắt các thẻ khác ngoài Thông báo trong Cài đặt > Bảng > Right Sidebar. Nút ghim ở đầu bảng (hoặc Ctrl+P trong bảng) giữ bảng mở cạnh các cửa sổ, các cửa sổ sẽ chừa chỗ cho nó, trên màn hình đó, kể cả sau khi khởi động lại; bấm lại nút ghim để bỏ ghim. Khi đang ghim, Esc hay bấm ra ngoài không đóng bảng, nhưng Mod+N thì đóng và trả lại chỗ trống, nhấn Mod+N lần nữa sẽ mở lại ở trạng thái ghim (trên màn hình đó). Thông báo vẫn hiện popup khi bảng được ghim, trừ khi bảng đang mở trang Thông báo. Bảng đã ghim sẽ ẩn đi khi có cửa sổ toàn màn hình trên màn hình đó (phim, trò chơi) và hiện lại sau đó.";
    };
    sidebarEdges = {
      en = "The side panels also open from the middle of the left and right screen edges: click the pill to open one to stay, or hold the pointer against the edge a moment for a peek. A peek is only a glance until you use it, by moving into it and staying a moment or by clicking it: until then your keyboard stays with your window, and moving off the panel closes it at once. To make it less eager, raise the hover delay in Settings > Panels, or turn Open sidebars on hover off there. With the bar on the left or right, push the pointer against the screen's own edge, over the bar: it still opens; the pill shows just beside the bar.";
      fr = "Les panneaux latéraux s'ouvrent aussi depuis le milieu des bords gauche et droit de l'écran : cliquez sur la pastille pour en ouvrir un durablement, ou maintenez le pointeur contre le bord un instant pour un aperçu. Un aperçu n'est qu'un coup d'œil tant que vous ne l'utilisez pas, en y entrant et en y restant un instant ou en cliquant dedans : d'ici là, votre clavier reste à votre fenêtre, et quitter le panneau le ferme aussitôt. Pour le rendre moins réactif, augmentez le délai de survol dans Paramètres > Panneaux, ou désactivez-y l'ouverture au survol. Avec la barre à gauche ou à droite, poussez le pointeur contre le bord même de l'écran, sur la barre : ça ouvre toujours ; la pastille s'affiche juste à côté de la barre.";
      de = "Die Seitenleisten öffnen sich auch von der Mitte des linken und rechten Bildschirmrands: Klicke auf die Pille, um eine dauerhaft zu öffnen, oder halte den Zeiger einen Moment an den Rand für einen kurzen Blick. Ein kurzer Blick bleibt nur das, bis du ihn benutzt, indem du hineinfährst und kurz bleibst oder hineinklickst: Bis dahin bleibt deine Tastatur bei deinem Fenster, und wenn du die Leiste verlässt, schließt sie sich sofort. Damit sie weniger schnell reagiert, erhöhe die Hover-Verzögerung unter Einstellungen > Panels oder schalte dort das Öffnen beim Hovern aus. Mit der Leiste links oder rechts schiebst du den Zeiger an den Bildschirmrand selbst, über die Leiste: Es öffnet sich trotzdem; die Pille erscheint direkt neben der Leiste.";
      vi = "Các bảng bên cũng mở từ giữa cạnh trái và phải của màn hình: nhấp vào viên thuốc để mở cố định, hoặc giữ con trỏ sát cạnh một lúc để xem nhanh. Xem nhanh chỉ là liếc qua cho đến khi bạn dùng nó, bằng cách di vào và ở lại một lúc hoặc nhấp vào: trước đó bàn phím vẫn ở cửa sổ của bạn, và rời khỏi bảng sẽ đóng nó ngay. Để bớt nhạy hơn, hãy tăng độ trễ khi di chuột trong Cài đặt > Bảng, hoặc tắt mở khi di chuột ở đó. Khi thanh ở bên trái hoặc phải, đẩy con trỏ sát mép màn hình, trên thanh: vẫn mở được; viên nhỏ hiện ngay cạnh thanh.";
    };
    themeSounds = {
      en = "Each theme has its own notification sounds: Persona 5's chime and cut-in effect in Material and Persona 5 (the Velvet Room's chime and the Evoker in Persona 3 Reload, the Midnight Channel's TV in Persona 4), the characters' chimes and little voices in Chiikawa, a message ping and an alert in Cyberpunk 2077, the films' own sounds recreated in Studio Ghibli (raindrops on an umbrella and the forest spirit's roar, the bathhouse bell and drum, the kodama's rattle and the wolf's howl). A sound file set in Settings > Sound > Sounds (notification) or in the cut-in settings replaces the theme's.";
      fr = "Chaque thème a ses propres sons de notification : le carillon et l'effet de cut-in de Persona 5 en Material et Persona 5 (le carillon de la Velvet Room et l'Evoker dans Persona 3 Reload, la télé de la Midnight Channel dans Persona 4), les carillons et petites voix des personnages en Chiikawa, un bip de message et une alerte en Cyberpunk 2077, les sons des films recréés en Studio Ghibli (gouttes de pluie sur un parapluie et rugissement de l'esprit de la forêt, cloche et tambour des bains, crécelle des kodamas et hurlement du loup). Un fichier son choisi dans Paramètres > Son > Sons (notification) ou dans les réglages du cut-in remplace celui du thème.";
      de = "Jedes Design hat eigene Benachrichtigungstöne: Persona 5s Glockenton und Cut-in-Effekt in Material und Persona 5 (der Klang des Velvet Room und der Evoker in Persona 3 Reload, der Fernseher des Midnight Channel in Persona 4), die Töne und kleinen Stimmen der Figuren in Chiikawa, ein Nachrichtenton und ein Alarmton in Cyberpunk 2077, die Klänge der Filme nachgebaut in Studio Ghibli (Regentropfen auf einem Schirm und das Brüllen des Waldgeists, Glocke und Trommel des Badehauses, das Klappern der Kodama und das Heulen des Wolfs). Eine in Einstellungen > Ton > Töne (Benachrichtigung) oder in den Cut-in-Einstellungen gesetzte Tondatei ersetzt den des Designs.";
      vi = "Mỗi theme có âm thanh thông báo riêng: tiếng chuông và hiệu ứng cut-in của Persona 5 ở Material và Persona 5 (tiếng chuông Velvet Room và Evoker ở Persona 3 Reload, chiếc TV Midnight Channel ở Persona 4), tiếng chuông và giọng nói nhỏ của các nhân vật ở Chiikawa, tiếng báo tin nhắn và tiếng cảnh báo ở Cyberpunk 2077, âm thanh của các bộ phim được tái tạo ở Studio Ghibli (giọt mưa trên ô và tiếng gầm của thần rừng, chuông và trống nhà tắm, tiếng lắc lư của kodama và tiếng sói hú). Tệp âm thanh đặt trong Cài đặt > Âm thanh (thông báo) hoặc trong cài đặt cut-in sẽ thay âm thanh của theme.";
    };
    themeCutIns = {
      en = "Important notifications (critical ones and those matching the cut-in rules in Settings > Notifications > Cut-ins) take over the screen: a Persona cut-in in the Persona theme, the character popping up with a speech bubble in the Chiikawa theme, an incoming holocall glitching in in the Cyberpunk 2077 theme, a frosted-glass card drifting in on the wind with the film's spirit in the Studio Ghibli theme. Click runs the notification's action, right click or Escape dismisses it; the Preview button shows one. When a desktop agent clicks, types or presses keys on your desktop, a cut-in on screen is dismissed the same way so it doesn't get in its way (it stays in the notification centre).";
      fr = "Les notifications importantes (critiques, ou correspondant aux règles de cut-in dans Paramètres > Notifications > Cut-ins) prennent l'écran : un cut-in Persona dans le thème Persona, le personnage qui surgit avec une bulle dans le thème Chiikawa, un holoappel entrant qui apparaît en glitch dans le thème Cyberpunk 2077, une carte en verre dépoli portée par le vent avec l'esprit du film dans le thème Studio Ghibli. Un clic lance l'action de la notification, un clic droit ou Échap la ferme ; le bouton Aperçu en montre un. Quand un agent du bureau clique, tape ou appuie sur des touches sur votre bureau, un cut-in affiché est fermé de la même façon pour ne pas le gêner (il reste dans le centre de notifications).";
      de = "Wichtige Benachrichtigungen (kritische und solche, die zu den Cut-in-Regeln unter Einstellungen > Benachrichtigungen > Cut-ins passen) übernehmen den Bildschirm: ein Persona-Cut-in im Persona-Design, die Figur mit einer Sprechblase im Chiikawa-Design, ein eingehender Holoanruf mit Glitch im Cyberpunk-2077-Design, eine Milchglas-Karte, die mit dem Geist des Films im Wind hereinschwebt, im Studio-Ghibli-Design. Klick führt die Aktion aus, Rechtsklick oder Escape schließt; der Vorschau-Knopf zeigt eines. Wenn ein Desktop-Agent auf deinem Desktop klickt, tippt oder Tasten drückt, wird ein angezeigtes Cut-in genauso geschlossen, damit es ihm nicht im Weg ist (es bleibt in der Benachrichtigungszentrale).";
      vi = "Thông báo quan trọng (khẩn cấp, hoặc khớp quy tắc cut-in trong Cài đặt > Thông báo > Cut-ins) chiếm màn hình: cut-in Persona ở theme Persona, nhân vật hiện lên với bong bóng thoại ở theme Chiikawa, cuộc gọi holo đến kèm hiệu ứng glitch ở theme Cyberpunk 2077, một tấm thẻ kính mờ bay vào theo gió cùng linh hồn của bộ phim ở theme Studio Ghibli. Bấm để chạy hành động của thông báo, chuột phải hoặc Escape để đóng; nút Xem trước hiển thị một ví dụ. Khi một tác nhân màn hình bấm, gõ hoặc nhấn phím trên màn hình của bạn, cut-in đang hiện sẽ được đóng như vậy để không cản đường nó (thông báo vẫn còn trong trung tâm thông báo).";
    };
    notificationDuplicates = {
      en = "Duplicate notifications are filtered (Settings > Notifications > Duplicates, notifications.deduplicate): your phone's copy (KDE Connect) of a message a desktop app already showed is dropped, the same notification again within the window (30 minutes) replaces the earlier one, and a re-posted chat thread replaces the old one. The history is cleaned by the same rules when the shell starts; run `nixbook-shell ipc call notificationHistory dedupe` to clean it now.";
      fr = "Les notifications en double sont filtrées (Paramètres > Notifications > Doublons, notifications.deduplicate) : la copie de votre téléphone (KDE Connect) d'un message déjà affiché par une application du bureau est ignorée, la même notification revenue dans la fenêtre (30 minutes) remplace la précédente, et une conversation renvoyée remplace l'ancienne. L'historique est nettoyé selon les mêmes règles au démarrage du shell ; `nixbook-shell ipc call notificationHistory dedupe` le nettoie tout de suite.";
      de = "Doppelte Benachrichtigungen werden gefiltert (Einstellungen > Benachrichtigungen > Duplikate, notifications.deduplicate): die Kopie deines Telefons (KDE Connect) einer Nachricht, die eine Desktop-App schon gezeigt hat, wird verworfen, dieselbe Benachrichtigung innerhalb des Zeitfensters (30 Minuten) ersetzt die frühere, und ein erneut gesendeter Chatverlauf ersetzt den alten. Der Verlauf wird beim Start der Shell nach denselben Regeln bereinigt; `nixbook-shell ipc call notificationHistory dedupe` bereinigt ihn sofort.";
      vi = "Thông báo trùng lặp được lọc (Cài đặt > Thông báo > Trùng lặp, notifications.deduplicate): bản sao từ điện thoại (KDE Connect) của tin nhắn mà ứng dụng trên máy tính đã hiện sẽ bị bỏ, cùng một thông báo lặp lại trong khoảng thời gian (30 phút) sẽ thay thế thông báo trước, và cuộc trò chuyện được gửi lại sẽ thay thế bản cũ. Lịch sử được dọn theo cùng quy tắc khi shell khởi động; chạy `nixbook-shell ipc call notificationHistory dedupe` để dọn ngay.";
    };
    loginScreen = {
      en = "The login screen is nixbook-shell's own (on a machine with customNixOSModules.greetd enabled, it is the default as soon as a user runs nixbook-shell; customNixOSModules.greetd.greeter = \"tuigreet\" keeps the text login): it has your theme, palette, fonts, account picture, cursor and login screen wallpaper. Click an account picture under the card (or press Up / Down) to switch account, click or scroll the session pill to switch session, type the password and press Enter (a security key or fingerprint works too; the eye button shows what you typed, Esc clears it); the buttons in the corner suspend, reboot or power off. It remembers the last account and session. If it can't start, tuigreet (a text login) takes over.";
      fr = "L'écran de connexion est celui de nixbook-shell (sur une machine avec customNixOSModules.greetd, c'est le choix par défaut dès qu'un utilisateur utilise nixbook-shell ; customNixOSModules.greetd.greeter = \"tuigreet\" garde la connexion texte) : il reprend votre thème, palette, polices, photo de compte, curseur et fond d'écran de connexion. Cliquez une photo de compte sous la carte (ou Haut / Bas) pour changer de compte, cliquez ou faites défiler la pastille de session pour changer de session ; tapez le mot de passe puis Entrée (une clé de sécurité ou l'empreinte fonctionnent aussi ; le bouton œil affiche la saisie, Échap l'efface) ; les boutons dans le coin mettent en veille, redémarrent ou éteignent. Il retient le dernier compte et la dernière session. S'il ne peut pas démarrer, tuigreet (connexion en mode texte) prend le relais.";
      de = "Der Anmeldebildschirm ist der von nixbook-shell (auf einer Maschine mit customNixOSModules.greetd ist er Standard, sobald ein Benutzer nixbook-shell nutzt; customNixOSModules.greetd.greeter = \"tuigreet\" behält die Textanmeldung): mit deinem Design, deiner Palette, Schriften, Kontobild, Mauszeiger und Anmelde-Hintergrundbild. Klicke ein Kontobild unter der Karte (oder Hoch / Runter), um das Konto zu wechseln, klicke oder scrolle auf der Sitzungs-Pille, um die Sitzung zu wechseln, gib das Passwort ein und drücke Enter (Sicherheitsschlüssel oder Fingerabdruck gehen auch; der Augen-Knopf zeigt die Eingabe, Esc löscht sie); die Knöpfe in der Ecke versetzen in Bereitschaft, starten neu oder schalten aus. Er merkt sich das letzte Konto und die letzte Sitzung. Startet er nicht, übernimmt tuigreet (Textanmeldung).";
      vi = "Màn hình đăng nhập là của nixbook-shell (trên máy bật customNixOSModules.greetd, nó là mặc định ngay khi có người dùng chạy nixbook-shell; customNixOSModules.greetd.greeter = \"tuigreet\" giữ đăng nhập dạng chữ): có theme, bảng màu, phông chữ, ảnh tài khoản, con trỏ và hình nền đăng nhập của bạn. Bấm ảnh tài khoản dưới thẻ (hoặc phím Lên / Xuống) để đổi tài khoản, bấm hoặc cuộn nút phiên để đổi phiên, nhập mật khẩu rồi Enter (khóa bảo mật hoặc vân tay cũng được; nút con mắt hiện mật khẩu đã gõ, Esc xóa nó); các nút ở góc để ngủ, khởi động lại hoặc tắt máy. Nó nhớ tài khoản và phiên gần nhất. Nếu không khởi động được, tuigreet (đăng nhập dạng chữ) sẽ thay thế.";
    };
    chatPanel = {
      en = "The AI chat panel (left sidebar) has buttons for its shortcuts under its tabs: Extend (Ctrl+O) makes it wider, Pin (Ctrl+P) keeps it open beside your windows (Mod+Space still closes it, freeing its room, and opens it pinned again), Detach (Ctrl+D) opens the chat in a window of its own (Ctrl+D again, or Attach, puts it back). Ctrl+PageUp/PageDown switch between the chat and the translator.";
      fr = "Le panneau du chat IA (panneau latéral gauche) a sous ses onglets des boutons pour ses raccourcis : Étendre (Ctrl+O) l'élargit, Épingler (Ctrl+P) le garde ouvert à côté des fenêtres (Mod+Space le ferme quand même, en libérant sa place, et le rouvre épinglé), Détacher (Ctrl+D) ouvre le chat dans sa propre fenêtre (Ctrl+D à nouveau, ou Rattacher, le remet). Ctrl+PageHaut/PageBas passent du chat au traducteur.";
      de = "Das KI-Chat-Panel (linke Seitenleiste) hat unter seinen Tabs Knöpfe für seine Tastenkürzel: Erweitern (Strg+O) macht es breiter, Anheften (Strg+P) hält es neben den Fenstern offen (Mod+Space schließt es trotzdem und gibt den Platz frei, und öffnet es wieder angeheftet), Lösen (Strg+D) öffnet den Chat in einem eigenen Fenster (nochmals Strg+D oder Andocken holt ihn zurück). Strg+Bild auf/ab wechseln zwischen Chat und Übersetzer.";
      vi = "Bảng chat AI (thanh bên trái) có các nút phím tắt dưới các tab: Mở rộng (Ctrl+O) làm bảng rộng hơn, Ghim (Ctrl+P) giữ bảng mở cạnh cửa sổ (Mod+Space vẫn đóng được, trả lại chỗ trống, và mở lại ở trạng thái ghim), Tách (Ctrl+D) mở chat trong cửa sổ riêng (nhấn lại Ctrl+D hoặc Gắn lại để đưa về). Ctrl+PageUp/PageDown chuyển giữa chat và trình dịch.";
    };
    echoCancel = {
      en = "Echo cancellation keeps what plays on this computer (music, a film, the other side of a call) out of your microphone, and reduces background noise: for calls, or listening together in the Mesh while calling. It is for every app: turn it on in Settings > Sound > Echo cancellation, with the Echo cancellation quick toggle (add it from the quick toggles' edit mode), the switch in the audio input dialog (right click the microphone toggle), or the button in the Mesh's listening-together bar. While it is on, the Echo-cancelled microphone is your default input; off, your microphone comes back. It stays on across logins until you turn it off. To change the microphone while it is on, pick it in the audio input dialog: the canceller moves onto it. It rests while nothing records the microphone (it only runs during a call or a recording), so leaving it on costs no battery while you just listen to music.";
      fr = "L'annulation d'écho garde ce que joue cet ordinateur (musique, film, l'autre côté d'un appel) hors de votre micro, et réduit le bruit de fond : pour les appels, ou pour écouter ensemble dans le Mesh tout en appelant. Elle vaut pour toutes les applications : activez-la dans Paramètres > Son > Echo cancellation, avec la tuile rapide Echo cancellation (à ajouter en mode édition des tuiles rapides), l'interrupteur de la fenêtre d'entrée audio (clic droit sur la tuile du micro), ou le bouton de la barre d'écoute partagée du Mesh. Tant qu'elle est active, le micro « Echo-cancelled microphone » est votre entrée par défaut ; désactivée, votre micro revient. Elle reste active d'une session à l'autre jusqu'à ce que vous la coupiez. Pour changer de micro pendant qu'elle est active, choisissez-le dans la fenêtre d'entrée audio : l'annulation d'écho passe dessus. Elle se repose tant que rien n'enregistre le micro (elle ne tourne que pendant un appel ou un enregistrement) : la laisser active ne coûte pas de batterie quand vous écoutez seulement de la musique.";
      de = "Die Echounterdrückung hält, was auf diesem Computer spielt (Musik, ein Film, die andere Seite eines Anrufs), aus deinem Mikrofon heraus und mindert Hintergrundgeräusche: für Anrufe, oder um im Mesh zusammen zu hören und dabei zu telefonieren. Sie gilt für alle Apps: schalte sie unter Einstellungen > Ton > Echo cancellation ein, mit der Schnelleinstellung Echo cancellation (im Bearbeitungsmodus der Schnelleinstellungen hinzufügen), mit dem Schalter im Audioeingang-Dialog (Rechtsklick auf die Mikrofon-Kachel) oder mit dem Knopf in der Zusammen-hören-Leiste des Mesh. Solange sie an ist, ist das Echo-cancelled microphone dein Standardeingang; aus, kommt dein Mikrofon zurück. Sie bleibt über Anmeldungen hinweg an, bis du sie ausschaltest. Um das Mikrofon zu wechseln, während sie läuft, wähle es im Audioeingangs-Dialog: die Echounterdrückung wechselt darauf. Sie ruht, solange nichts das Mikrofon aufnimmt (sie läuft nur während eines Anrufs oder einer Aufnahme): sie eingeschaltet zu lassen kostet keinen Akku, wenn du nur Musik hörst.";
      vi = "Khử tiếng vọng giữ những gì máy này đang phát (nhạc, phim, tiếng người bên kia cuộc gọi) không lọt vào micro của bạn, và giảm tiếng ồn nền: dùng khi gọi điện, hoặc khi nghe nhạc cùng nhau trong Mesh mà vẫn đang gọi. Áp dụng cho mọi ứng dụng: bật trong Cài đặt > Âm thanh > Echo cancellation, bằng ô cài đặt nhanh Echo cancellation (thêm nó trong chế độ sửa các ô cài đặt nhanh), công tắc trong hộp thoại đầu vào âm thanh (chuột phải vào ô micro), hoặc nút trong thanh nghe cùng nhau của Mesh. Khi bật, Echo-cancelled microphone là đầu vào mặc định; tắt đi thì micro của bạn quay lại. Nó vẫn bật qua các lần đăng nhập cho đến khi bạn tắt. Để đổi micro khi tính năng đang bật, chọn micro trong hộp thoại đầu vào âm thanh: bộ khử vọng sẽ chuyển sang micro đó. Nó nghỉ khi không có gì đang thu micro (chỉ chạy trong cuộc gọi hoặc khi ghi âm), nên để nó bật không tốn pin khi bạn chỉ nghe nhạc.";
    };
    clearVoices = {
      en = "Voices in calls are made clearer without AI while echo cancellation is on (Settings > Sound > Echo cancellation), by two switches there, both on by default. \"Clearer voice in calls: mine, for the others\": before call apps record you, your voice is equalized for speech (less rumble and boxiness, more presence) and evened out, a quiet voice coming up. \"Clearer voices in calls: the others', for me\": call apps (Discord or Vesktop, Slack, Zoom, Teams and the like; the list is in Settings > Sound > Echo cancellation, Call apps) play through a \"Call voices\" output with the same treatment for listening, quiet speakers brought up, and never through the music equalizer; it has its own line, Call voices, in the volume mixer. Changing a switch restarts echo cancellation, about a second without microphone. Calls in the web browser count too in Zen and other Firefox-based browsers: a tab titled like a call site (Google Meet, Jitsi Meet, Microsoft Teams; the list is Call sites, there too) plays on Call voices, while a YouTube or music tab isn't touched. If the others find your voice too processed, turn the first switch off, or turn off the call app's own noise suppression and automatic gain.";
      fr = "Les voix des appels sont rendues plus claires sans IA tant que l'annulation d'écho est active (Paramètres > Son > Echo cancellation), par deux interrupteurs à cet endroit, activés par défaut. « Clearer voice in calls: mine, for the others » : avant que les applications d'appel ne vous enregistrent, votre voix est égalisée pour la parole (moins de grave sourd et d'effet de boîte, plus de présence) et nivelée, une voix faible étant remontée. « Clearer voices in calls: the others', for me » : les applications d'appel (Discord ou Vesktop, Slack, Zoom, Teams et semblables ; la liste est dans Paramètres > Son > Echo cancellation, Call apps) jouent à travers une sortie « Call voices » avec le même traitement pour l'écoute, les voix faibles remontées, et jamais à travers l'égaliseur de musique ; elle a sa propre ligne, Call voices, dans le mixeur de volume. Changer un interrupteur redémarre l'annulation d'écho, environ une seconde sans micro. Les appels dans le navigateur web comptent aussi dans Zen et les autres navigateurs basés sur Firefox : un onglet dont le titre est celui d'un site d'appel (Google Meet, Jitsi Meet, Microsoft Teams ; la liste est Call sites, au même endroit) joue sur Call voices, alors qu'un onglet YouTube ou de musique n'est pas touché. Si les autres trouvent votre voix trop traitée, coupez le premier interrupteur, ou coupez la suppression de bruit et le gain automatique de l'application d'appel.";
      de = "Stimmen in Anrufen werden ohne KI klarer gemacht, solange die Echounterdrückung an ist (Einstellungen > Ton > Echo cancellation), durch zwei Schalter dort, beide standardmäßig an. „Clearer voice in calls: mine, for the others“: bevor Anruf-Apps dich aufnehmen, wird deine Stimme für Sprache entzerrt (weniger Dröhnen und Kistenklang, mehr Präsenz) und ausgeglichen, eine leise Stimme wird angehoben. „Clearer voices in calls: the others', for me“: Anruf-Apps (Discord oder Vesktop, Slack, Zoom, Teams und ähnliche; die Liste steht unter Einstellungen > Ton > Echo cancellation, Call apps) spielen über eine Ausgabe „Call voices“ mit derselben Behandlung fürs Zuhören, leise Sprecher werden angehoben, und nie über den Musik-Equalizer; sie hat ihre eigene Zeile, Call voices, im Lautstärkemixer. Einen Schalter umzulegen startet die Echounterdrückung neu, etwa eine Sekunde ohne Mikrofon. Anrufe im Webbrowser zählen in Zen und anderen Firefox-basierten Browsern auch: ein Tab, dessen Titel der einer Anrufseite ist (Google Meet, Jitsi Meet, Microsoft Teams; die Liste ist Call sites, ebenda), spielt über Call voices, während ein YouTube- oder Musik-Tab unberührt bleibt. Finden die anderen deine Stimme zu stark bearbeitet, schalte den ersten Schalter aus, oder schalte die Rauschunterdrückung und die automatische Verstärkung der Anruf-App aus.";
      vi = "Giọng nói trong cuộc gọi được làm rõ hơn mà không dùng AI khi khử tiếng vọng đang bật (Cài đặt > Âm thanh > Echo cancellation), bằng hai công tắc ở đó, mặc định đều bật. “Clearer voice in calls: mine, for the others”: trước khi ứng dụng gọi điện thu âm bạn, giọng bạn được cân bằng cho lời nói (bớt ù và bớt tiếng hộp, thêm độ rõ) và được làm đều, giọng nhỏ được nâng lên. “Clearer voices in calls: the others', for me”: các ứng dụng gọi điện (Discord hoặc Vesktop, Slack, Zoom, Teams và tương tự; danh sách ở Cài đặt > Âm thanh > Echo cancellation, Call apps) phát qua đầu ra “Call voices” với cùng cách xử lý cho việc nghe, người nói nhỏ được nâng lên, và không bao giờ qua bộ cân bằng nhạc; nó có dòng riêng, Call voices, trong bộ trộn âm lượng. Đổi một công tắc sẽ khởi động lại khử tiếng vọng, khoảng một giây không có micro. Cuộc gọi trong trình duyệt web cũng được tính trong Zen và các trình duyệt dựa trên Firefox khác: một thẻ có tiêu đề của trang gọi điện (Google Meet, Jitsi Meet, Microsoft Teams; danh sách là Call sites, cũng ở đó) sẽ phát qua Call voices, còn thẻ YouTube hay thẻ nhạc thì không bị đụng tới. Nếu người khác thấy giọng bạn bị xử lý quá nhiều, hãy tắt công tắc thứ nhất, hoặc tắt tính năng khử ồn và tự động tăng âm của chính ứng dụng gọi điện.";
    };
    visualizer = {
      en = "The music visualizer is a desktop widget: turn it on from the desktop's right-click menu > Widgets, or in Settings > Desktop widgets > Visualizer (style: bars, aurora, ring, dots, mirror; colours from the theme or the cover; height or ring size). It moves only while music plays on this computer (not for music playing on your phone, which KDE Connect only relays) and it can be seen: with 'Pause while windows cover the desktop' on (the default), it fades out on a workspace that has a tiled window, or under a floating window, and the audio analyser (cava) stops with it; go to an empty workspace to see it. If it does not appear, or stays flat, while music plays on an empty workspace, run nixbook-shell ipc call mediaControls visualizerStatus: it says which player the shell follows and whether it plays, whether a visualizer can be seen, and whether cava runs (it is started again by itself when the audio output changes).";
      fr = "Le visualiseur de musique est un widget du bureau : activez-le depuis le menu clic droit du bureau > Widgets, ou dans Paramètres > Desktop widgets > Visualizer (style : barres, aurore, anneau, points, miroir ; couleurs du thème ou de la pochette ; hauteur ou taille de l'anneau). Il ne bouge que si de la musique joue sur cet ordinateur (pas pour celle qui joue sur votre téléphone, que KDE Connect ne fait que relayer) et qu'il est visible : avec « Pause while windows cover the desktop » (activé par défaut), il s'efface sur un espace de travail qui a une fenêtre en mosaïque, ou sous une fenêtre flottante, et l'analyseur audio (cava) s'arrête avec lui ; allez sur un espace de travail vide pour le voir. S'il n'apparaît pas, ou reste plat, alors que la musique joue sur un espace vide, lancez nixbook-shell ipc call mediaControls visualizerStatus : la commande indique quel lecteur le shell suit et s'il joue, si un visualiseur est visible, et si cava tourne (il est relancé tout seul quand la sortie audio change).";
      de = "Der Musik-Visualizer ist ein Desktop-Widget: schalte ihn im Rechtsklick-Menü des Desktops > Widgets ein, oder unter Einstellungen > Desktop widgets > Visualizer (Stil: Balken, Aurora, Ring, Punkte, Spiegel; Farben vom Thema oder vom Cover; Höhe oder Ringgröße). Er bewegt sich nur, wenn Musik auf diesem Computer läuft (nicht bei Musik auf dem Handy, die KDE Connect nur weiterreicht) und er zu sehen ist: mit „Pause while windows cover the desktop“ (Standard) blendet er auf einem Arbeitsbereich mit gekacheltem Fenster oder unter einem schwebenden Fenster aus, und der Audio-Analysator (cava) hält mit an; wechsle auf einen leeren Arbeitsbereich, um ihn zu sehen. Erscheint er nicht oder bleibt er flach, obwohl auf einem leeren Arbeitsbereich Musik läuft, führe nixbook-shell ipc call mediaControls visualizerStatus aus: es zeigt, welchem Player die Shell folgt und ob er spielt, ob ein Visualizer zu sehen ist und ob cava läuft (es wird von selbst neu gestartet, wenn die Audioausgabe wechselt).";
      vi = "Trình hiển thị nhạc (visualizer) là một widget trên màn hình nền: bật nó từ menu chuột phải của màn hình nền > Widgets, hoặc trong Cài đặt > Desktop widgets > Visualizer (kiểu: thanh, cực quang, vòng, chấm, gương; màu theo chủ đề hoặc theo bìa nhạc; chiều cao hoặc cỡ vòng). Nó chỉ chuyển động khi có nhạc đang phát trên máy tính này (không tính nhạc đang phát trên điện thoại, KDE Connect chỉ chuyển tiếp) và khi nhìn thấy được: với “Pause while windows cover the desktop” (mặc định bật), nó mờ đi trên không gian làm việc có cửa sổ xếp ô, hoặc dưới một cửa sổ nổi, và bộ phân tích âm thanh (cava) cũng dừng theo; hãy sang một không gian làm việc trống để thấy nó. Nếu nó không hiện, hoặc vẫn phẳng, dù nhạc đang phát trên không gian trống, chạy nixbook-shell ipc call mediaControls visualizerStatus: lệnh cho biết shell đang theo trình phát nào và nó có đang phát không, có visualizer nào đang hiển thị không, và cava có đang chạy không (nó tự khởi động lại khi đầu ra âm thanh thay đổi).";
    };
    desktopWidgetsPeek = {
      en = "Desktop widgets live on the wallpaper, behind your windows, and never take a click there. To see them over the windows, peek: the Widgets quick toggle in the right panel (add it from the quick toggles' edit mode if it isn't there), Mod+Shift+D, or nixbook-shell ipc call widgetsPeek toggle. They come up on every screen with the windows dimmed behind them, and work as on the desktop (drag them, type in a note, tick a task). A click on the empty space, Escape, the toggle again, a workspace switch, another popup or the lock puts them back behind the windows.";
      fr = "Les widgets du bureau sont sur le fond d'écran, derrière vos fenêtres, et n'y prennent jamais de clic. Pour les voir par-dessus les fenêtres, jetez-y un œil : la tuile rapide Widgets du panneau de droite (ajoutez-la en mode édition des tuiles rapides si elle n'y est pas), Mod+Maj+D, ou nixbook-shell ipc call widgetsPeek toggle. Ils apparaissent sur chaque écran, les fenêtres assombries derrière, et fonctionnent comme sur le bureau (les déplacer, écrire dans une note, cocher une tâche). Un clic dans le vide, Échap, la tuile à nouveau, un changement d'espace de travail, une autre fenêtre surgissante ou le verrouillage les remet derrière les fenêtres.";
      de = "Desktop-Widgets liegen auf dem Hintergrundbild, hinter deinen Fenstern, und nehmen dort nie einen Klick an. Um sie über den Fenstern zu sehen, wirf einen Blick darauf: die Schnelleinstellung Widgets im rechten Panel (im Bearbeitungsmodus der Schnelleinstellungen hinzufügen, falls sie fehlt), Mod+Umschalt+D, oder nixbook-shell ipc call widgetsPeek toggle. Sie erscheinen auf jedem Bildschirm, die Fenster dahinter abgedunkelt, und funktionieren wie auf dem Desktop (verschieben, in eine Notiz schreiben, eine Aufgabe abhaken). Ein Klick ins Leere, Escape, die Kachel noch einmal, ein Arbeitsbereichswechsel, ein anderes Popup oder die Sperre legt sie wieder hinter die Fenster.";
      vi = "Các widget màn hình nền nằm trên hình nền, phía sau cửa sổ, và không bao giờ nhận cú nhấp ở đó. Để xem chúng trên các cửa sổ, hãy xem nhanh: ô cài đặt nhanh Widgets trong bảng bên phải (thêm nó trong chế độ sửa các ô cài đặt nhanh nếu chưa có), Mod+Shift+D, hoặc nixbook-shell ipc call widgetsPeek toggle. Chúng hiện trên mọi màn hình, các cửa sổ phía sau tối đi một chút, và dùng như trên màn hình nền (kéo chúng, viết vào ghi chú, đánh dấu công việc). Nhấp vào chỗ trống, Escape, nhấn ô đó lần nữa, đổi không gian làm việc, một cửa sổ bật lên khác hoặc khóa màn hình sẽ đưa chúng về sau các cửa sổ.";
    };
    barStatusIcons = {
      en = "In the bar, the volume, the muted microphone, the network and Bluetooth icons are each their own button. A click opens that one's dialog in the right panel (sound output, microphones, Wi-Fi networks, Bluetooth devices; again closes it), a right click mutes or unmutes, or turns Wi-Fi or Bluetooth on or off, and scrolling on the volume changes it. The bell next to them opens the right panel on your notifications (again: closes it), and a right click on it turns Do not disturb on or off; it shows how many are unread. Hover any of them for what it shows and does. The bell is the Notifications bar widget: Settings > Bar to move or remove it.";
      fr = "Dans la barre, les icônes du volume, du micro coupé, du réseau et du Bluetooth sont chacune leur propre bouton. Un clic ouvre sa fenêtre dans le panneau de droite (sortie son, micros, réseaux Wi-Fi, appareils Bluetooth ; à nouveau la ferme), un clic droit coupe ou rétablit le son, ou allume ou éteint le Wi-Fi ou le Bluetooth, et la molette sur le volume le change. La cloche à côté ouvre le panneau de droite sur vos notifications (à nouveau : le ferme), et un clic droit dessus active ou coupe Ne pas déranger ; elle affiche le nombre de non lues. Survolez-les pour voir ce qu'elles montrent et font. La cloche est le widget de barre Notifications : Paramètres > Bar pour la déplacer ou l'enlever.";
      de = "In der Leiste sind die Symbole für Lautstärke, stummes Mikrofon, Netzwerk und Bluetooth jeweils ein eigener Knopf. Ein Klick öffnet dessen Dialog im rechten Panel (Tonausgabe, Mikrofone, WLAN-Netze, Bluetooth-Geräte; noch einmal schließt ihn), ein Rechtsklick schaltet stumm oder laut, oder WLAN bzw. Bluetooth ein oder aus, und Scrollen über der Lautstärke ändert sie. Die Glocke daneben öffnet das rechte Panel bei deinen Benachrichtigungen (noch einmal: schließt es), ein Rechtsklick darauf schaltet Nicht stören ein oder aus; sie zeigt, wie viele ungelesen sind. Fahre darüber, um zu sehen, was sie zeigen und tun. Die Glocke ist das Leisten-Widget Notifications: Einstellungen > Bar, um sie zu verschieben oder zu entfernen.";
      vi = "Trên thanh, các biểu tượng âm lượng, micro đang tắt, mạng và Bluetooth là mỗi cái một nút riêng. Nhấp mở hộp thoại của nó trong bảng bên phải (đầu ra âm thanh, micro, mạng Wi-Fi, thiết bị Bluetooth; nhấp lần nữa để đóng), chuột phải tắt hoặc bật tiếng, hoặc bật tắt Wi-Fi hay Bluetooth, và cuộn trên âm lượng để chỉnh nó. Cái chuông bên cạnh mở bảng bên phải ở mục thông báo (nhấp lần nữa: đóng lại), chuột phải vào nó bật hoặc tắt Không làm phiền; nó hiện số thông báo chưa đọc. Di chuột lên để xem chúng hiển thị và làm gì. Cái chuông là widget thanh Notifications: Cài đặt > Bar để di chuyển hoặc bỏ nó.";
    };
    batteryPanel = {
      en = "The battery widget of the bar opens the battery panel when you hover or click it: charge, time left, health and power draw, and two things to choose. Power profile: Power saver, Balanced or Performance (the same profiles as the power profile quick toggle; saver is cooler and slower, performance hotter and faster). Charge limit: 60%, 80% or 100%, the level at which the battery stops charging; a battery kept below full on the charger lasts longer, so keep 80% day to day and pick 100% before a trip. The choice is kept across reboots. The row only shows on laptops whose battery has such a limit, and on nixbook the limit a machine starts with is customNixOSModules.laptopProfile.chargeLimit. While the charger is plugged in and the limit is reached, the panel says \"Plugged in · held at 80%\": that is the limit working, not a charging problem.";
      fr = "Le widget batterie de la barre ouvre le panneau de la batterie au survol ou au clic : charge, temps restant, santé et consommation, et deux réglages. Power profile (profil d'alimentation) : Power saver, Balanced ou Performance (les mêmes profils que la tuile rapide du profil d'alimentation ; l'économie chauffe moins et va moins vite, la performance l'inverse). Charge limit (limite de charge) : 60 %, 80 % ou 100 %, le niveau auquel la batterie arrête de charger ; une batterie gardée sous le plein sur secteur dure plus longtemps : gardez 80 % au quotidien et choisissez 100 % avant un déplacement. Le choix est conservé après un redémarrage. La ligne n'apparaît que sur les portables dont la batterie a une telle limite, et sur nixbook la limite de départ d'une machine est customNixOSModules.laptopProfile.chargeLimit. Chargeur branché et limite atteinte, le panneau indique « Plugged in · held at 80% » : c'est la limite qui agit, pas un problème de charge.";
      de = "Das Akku-Widget der Leiste öffnet beim Überfahren oder Klicken das Akku-Panel: Ladestand, Restzeit, Zustand und Verbrauch, dazu zwei Einstellungen. Power profile (Energieprofil): Power saver, Balanced oder Performance (dieselben Profile wie die Schnelleinstellung für das Energieprofil; Sparen ist kühler und langsamer, Performance wärmer und schneller). Charge limit (Ladegrenze): 60 %, 80 % oder 100 %, der Stand, bei dem der Akku aufhört zu laden; ein Akku, der am Netzteil unter voll bleibt, hält länger: im Alltag 80 % lassen und vor einer Reise 100 % wählen. Die Wahl bleibt über Neustarts erhalten. Die Zeile erscheint nur auf Laptops, deren Akku eine solche Grenze hat, und auf nixbook ist die Grenze, mit der eine Maschine startet, customNixOSModules.laptopProfile.chargeLimit. Ist das Netzteil angeschlossen und die Grenze erreicht, zeigt das Panel „Plugged in · held at 80%“: das ist die Grenze bei der Arbeit, kein Ladeproblem.";
      vi = "Widget pin trên thanh mở bảng pin khi bạn rê chuột hoặc nhấp vào: mức pin, thời gian còn lại, sức khỏe pin và công suất tiêu thụ, cùng hai lựa chọn. Power profile (chế độ nguồn): Power saver, Balanced hoặc Performance (cùng các chế độ với ô cài đặt nhanh chế độ nguồn; tiết kiệm thì mát và chậm hơn, hiệu năng thì nóng và nhanh hơn). Charge limit (giới hạn sạc): 60%, 80% hoặc 100%, mức mà pin ngừng sạc; pin được giữ dưới mức đầy khi cắm sạc sẽ bền hơn: hằng ngày để 80%, chọn 100% trước một chuyến đi. Lựa chọn được giữ sau khi khởi động lại. Dòng này chỉ hiện trên laptop mà pin có giới hạn như vậy, và trên nixbook giới hạn ban đầu của máy là customNixOSModules.laptopProfile.chargeLimit. Khi đang cắm sạc và đã tới giới hạn, bảng ghi \"Plugged in · held at 80%\": đó là giới hạn đang hoạt động, không phải lỗi sạc.";
    };
    soundOutput = {
      en = "To choose where the sound plays (speakers, headphones, a Bluetooth or USB headset): right click the sound quick toggle in the right panel and pick the output at the bottom of the dialog; the volume slider and the volume keys then set that device's volume. EasyEffects' own sink is not in that list on purpose: with EasyEffects running, apps still pass through it (equalizer) and it plays on the output you picked. If it ever becomes the default output (chosen in another mixer such as pavucontrol), the shell switches back to a real device after a second, because with it as the default the sound could go to another device than the one chosen, or stay silent under a muted device with nothing showing it. When the device EasyEffects plays on goes away (Bluetooth earbuds switched off), EasyEffects stays on it and nothing is heard: the shell restarts EasyEffects after 5 seconds, and it plays on the default output again. If the volume popup stops appearing or the output reads \"Unknown\", the shell finds the default output again by itself after a few seconds. No sound? Check the output picked there, that it isn't muted, and its volume.";
      fr = "Pour choisir où le son sort (haut-parleurs, casque, casque Bluetooth ou USB) : clic droit sur la tuile rapide du son dans le panneau de droite, puis choisissez la sortie en bas de la fenêtre ; le curseur et les touches de volume règlent alors le volume de cet appareil. Le sink d'EasyEffects n'est volontairement pas dans cette liste : quand EasyEffects tourne, les applications passent toujours par lui (égaliseur) et il joue sur la sortie choisie. S'il devient un jour la sortie par défaut (choisi dans un autre mixeur comme pavucontrol), le shell revient à un vrai appareil après une seconde, car avec lui par défaut le son pouvait partir sur un autre appareil que celui choisi, ou rester muet sous un appareil coupé sans que rien ne le montre. Quand l'appareil sur lequel EasyEffects joue disparaît (écouteurs Bluetooth éteints), EasyEffects reste dessus et on n'entend plus rien : le shell redémarre EasyEffects après 5 secondes, et il rejoue sur la sortie par défaut. Si la fenêtre du volume ne s'affiche plus ou que la sortie indique « Unknown », le shell retrouve la sortie par défaut tout seul après quelques secondes. Pas de son ? Vérifiez la sortie choisie à cet endroit, qu'elle n'est pas coupée, et son volume.";
      de = "So wählst du, wo der Ton herauskommt (Lautsprecher, Kopfhörer, ein Bluetooth- oder USB-Headset): Rechtsklick auf die Ton-Schnelleinstellung im rechten Panel und unten im Dialog die Ausgabe wählen; der Lautstärkeregler und die Lautstärketasten stellen dann die Lautstärke dieses Geräts ein. Der Sink von EasyEffects steht absichtlich nicht in dieser Liste: läuft EasyEffects, gehen die Apps weiterhin durch ihn (Equalizer), und er spielt auf der gewählten Ausgabe. Wird er doch einmal zur Standardausgabe (in einem anderen Mixer wie pavucontrol gewählt), wechselt die Shell nach einer Sekunde zurück auf ein echtes Gerät, denn mit ihm als Standard konnte der Ton auf einem anderen Gerät als dem gewählten landen oder unter einem stummgeschalteten Gerät still bleiben, ohne dass etwas darauf hinwies. Verschwindet das Gerät, auf dem EasyEffects spielt (Bluetooth-Kopfhörer ausgeschaltet), bleibt EasyEffects darauf und nichts ist zu hören: die Shell startet EasyEffects nach 5 Sekunden neu, und es spielt wieder auf der Standardausgabe. Erscheint die Lautstärkeanzeige nicht mehr oder heißt die Ausgabe „Unknown“, findet die Shell die Standardausgabe nach ein paar Sekunden von selbst wieder. Kein Ton? Prüfe die dort gewählte Ausgabe, dass sie nicht stumm ist, und ihre Lautstärke.";
      vi = "Để chọn nơi phát âm thanh (loa, tai nghe, tai nghe Bluetooth hoặc USB): chuột phải vào ô cài đặt nhanh âm thanh trong bảng bên phải rồi chọn đầu ra ở cuối hộp thoại; thanh trượt và các phím âm lượng khi đó chỉnh âm lượng của thiết bị ấy. Sink của EasyEffects cố ý không có trong danh sách này: khi EasyEffects chạy, các ứng dụng vẫn đi qua nó (bộ cân bằng) và nó phát ra đầu ra bạn đã chọn. Nếu có lúc nó trở thành đầu ra mặc định (được chọn trong một bộ trộn khác như pavucontrol), shell sẽ chuyển lại sang một thiết bị thật sau một giây, vì khi nó là mặc định, âm thanh có thể sang thiết bị khác với thiết bị đã chọn, hoặc im lặng dưới một thiết bị đang tắt tiếng mà không có gì cho thấy. Khi thiết bị mà EasyEffects đang phát biến mất (tai nghe Bluetooth tắt), EasyEffects vẫn ở lại trên đó và không nghe thấy gì: shell khởi động lại EasyEffects sau 5 giây, và nó lại phát ra đầu ra mặc định. Nếu khung âm lượng không còn hiện hoặc đầu ra ghi \"Unknown\", shell tự tìm lại đầu ra mặc định sau vài giây. Không có tiếng? Hãy kiểm tra đầu ra đã chọn ở đó, xem nó có bị tắt tiếng không, và âm lượng của nó.";
    };
    mesh = {
      en = "The mesh lets you talk with the people you choose, desktop to desktop over the internet: messages to everyone or to one person, and everyone's status (free, in a meeting, gaming, busy, do not disturb, away; never which app). To join, paste the invite code someone gave you in Settings > Mesh and click Join: that's all. The server's admin invites people from the same place (People: type their name, Invite, send them the code privately; Remove takes someone out). Talk in the right sidebar's Mesh tab (Mod+N): pick Everyone or a person and type; the ✨ button beside the field sends a nudge (Love you, Thinking of you, a hug, Good night, On my way…, and your own quick messages), which the other person gets as a cut-in with your picture and the emoji (Settings > Mesh turns that off); the bar's mesh icon shows how many are around and unread messages (hover it for everyone's status). Your own status, as the others see it, shows at the top of the Mesh tab and first when hovering the bar icon; each desktop keeps the last 500 messages (scroll up). To reply to a message, hover it and click the reply arrow: the answer shows it quoted (click the quote to go to it). Links in messages open with a click; drag over a message to select its text (Ctrl+C copies), or hover it and click the copy button. To react to a message, hover it, click the smiley and pick an emoji (click a reaction under a message to add or take back yours; hover it to see who). Everyone sees your account picture (Settings > Profile) beside your messages, unless you turn off Show my account picture to the others in Settings > Mesh. To delete a message, hover it, click the bin, then click again to confirm: your own are deleted for everyone (every desktop shows \"deleted\" in its place, and its file and notification go too; nobody can delete someone else's message), anyone else's only on your computer. The server keeps its encrypted copy until it expires, and whoever already read it has read it. A message to you alone gets a notification with Reply; while the Mesh tab is on screen there is no cut-in, and the conversation open there gets no notification. Files go too: the clip button beside the field (several at once), drop files on the Mesh tab, or Ctrl+V a copied image or file; they wait above the field and leave with the next message (Esc drops them). Images and GIFs show in the conversation (click one to open it, right click or its button to save a copy in Downloads); other files show as a card with Open and Save. Hover the clip button for the largest file the server takes. A file is encrypted on your computer before it leaves. Each desktop downloads a file up to 250 MB as soon as its message arrives; a bigger one shows a Download button. The server keeps files a year on nixbook's (up to 10 GB each), then deletes them. Listen together: the headphones button in a conversation's header shares what your YouTube Music plays (only YouTube Music: not Spotify nor a browser tab); the others get Listen along, which plays the same song in their own player at the same moment and follows your pauses, seeks and next songs (Stop ends it, Leave stops listening along; playing something else or pausing leaves too). Listening along uses the YouTube Music app, never its website, or the background player (no window) once you are signed in to YouTube Music in the background. The film button next to it (Watch together) shares what mpv plays from Jellyfin, and only that: the others get Watch along, the same film or episode on their own mpv from the same moment (each with their own Jellyfin account, signed in in Settings > Apps & accounts > Jellyfin — no AI needed; on another server it is found by its IMDb/TMDb/TVDb ids or its name and episode). The film button shares a YouTube video watched in mpv too (one opened from the YouTube tab): the others get Watch along, the same video in their own mpv at the same moment, following your pauses, seeks and next videos. Everything is encrypted on your computer: messages to everyone with the mesh's key (every member reads them), a message to one person also with that person's own key, so no one else in the mesh can read it; the server only passes on what it can't read. If someone's key changes (a new computer), their private conversation asks you to Trust the new key. Turn status sharing or the notifications off in the same settings. Nudges that came while you were away (the computer off or offline, or the screen locked) make one Welcome back cut-in when you are back: a line per sender and kind with how many (Head pats ×30), shown once. A friend's song shown in the conversation (while they share their music, listening along or not) can go into your own YouTube Music playlists: the playlist button on their card, then one of your playlists (Liked Music likes it) or New playlist; you need to be signed in to YouTube Music in the background. DAI can join or leave listening along for you; it asks you before sharing what you listen to. The picker's How I feel row sends your mood the same way (Sleepy, So tired, Happy today, Stressed, A bit sad…). Listening along forgives clicking around: pausing holds you (press play or Catch up to get back with them), clicking Listen along or share again changes nothing, and a restart or a short drop on either side doesn't end it. If the Mesh tab says the server refused the access token (401), ask the server's admin for a new invite (the admin types your same name and clicks Invite) and paste it in Settings > Mesh, which shows the invite field again: you stay the same person and keep your conversations. To be left alone without leaving the mesh, click your status line at the top of the Mesh tab: Online, Appear offline (still connected: you get and send messages, but the others see you offline and get no read receipts until you are back), or Disconnect (nothing comes in or goes out until you click Reconnect; you stay a member, and what was sent meanwhile arrives then). Also in Settings > Mesh, or nixbook-shell ipc call mesh mode online|invisible|disconnected.";
      fr = "Le mesh permet de parler avec les personnes que vous choisissez, de bureau à bureau par internet : des messages à tout le monde ou à une personne, et le statut de chacun (libre, en réunion, en jeu, occupé, ne pas déranger, absent ; jamais quelle application). Pour rejoindre, collez le code d'invitation reçu dans Paramètres > Mesh et cliquez sur Join : c'est tout. L'administrateur du serveur invite depuis le même endroit (People : tapez le nom, Invite, envoyez le code en privé ; Remove retire quelqu'un). Parlez dans l'onglet Mesh du panneau latéral droit (Mod+N) : choisissez Everyone ou une personne et tapez ; le bouton ✨ à côté du champ envoie un petit mot (Je t'aime, Je pense à toi, un câlin, Bonne nuit, J'arrive…, et vos messages rapides), que l'autre reçoit en cut-in avec votre photo et l'emoji (désactivable dans Paramètres > Mesh) ; l'icône mesh de la barre montre combien de personnes sont là et les messages non lus (survolez-la pour le statut de chacun). Votre propre statut, tel que les autres le voient, s'affiche en haut de l'onglet Mesh et en premier au survol de l'icône de la barre ; chaque bureau garde les 500 derniers messages (faites défiler vers le haut). Pour répondre à un message, survolez-le et cliquez sur la flèche de réponse : la réponse le cite (cliquez la citation pour y aller). Les liens des messages s'ouvrent d'un clic ; glissez sur un message pour en sélectionner le texte (Ctrl+C copie), ou survolez-le et cliquez sur le bouton copier. Pour réagir à un message, survolez-le, cliquez sur le smiley et choisissez un emoji (cliquez une réaction sous un message pour ajouter ou retirer la vôtre ; survolez-la pour voir qui). Tout le monde voit votre photo de compte (Paramètres > Profil) à côté de vos messages, sauf si vous désactivez Show my account picture to the others dans Paramètres > Mesh. Pour supprimer un message, survolez-le, cliquez sur la corbeille, puis encore pour confirmer : les vôtres sont supprimés pour tout le monde (chaque bureau affiche « supprimé » à sa place, son fichier et sa notification partent aussi ; personne ne peut supprimer le message de quelqu'un d'autre), ceux des autres seulement sur votre ordinateur. Le serveur garde sa copie chiffrée jusqu'à son expiration, et qui l'a déjà lu l'a lu. Un message pour vous seul arrive en notification avec Répondre ; tant que l'onglet Mesh est à l'écran, pas de cut-in, et la conversation ouverte n'en reçoit pas. Les fichiers aussi : le bouton trombone à côté du champ (plusieurs à la fois), déposez des fichiers sur l'onglet Mesh, ou Ctrl+V d'une image ou d'un fichier copié ; ils attendent au-dessus du champ et partent avec le prochain message (Échap les retire). Les images et les GIF s'affichent dans la conversation (cliquez pour l'ouvrir, clic droit ou son bouton pour en garder une copie dans Téléchargements) ; les autres fichiers s'affichent en carte avec Ouvrir et Enregistrer. Survolez le trombone pour la taille maximale acceptée par le serveur. Un fichier est chiffré sur votre ordinateur avant de partir. Chaque bureau télécharge un fichier jusqu'à 250 Mo dès que son message arrive ; un plus gros affiche un bouton Télécharger. Le serveur garde les fichiers un an sur celui de nixbook (jusqu'à 10 Go chacun), puis les supprime. Écouter ensemble : le bouton casque en haut d'une conversation partage ce que joue votre YouTube Music (seulement YouTube Music : ni Spotify ni un onglet de navigateur) ; les autres ont Listen along, qui joue le même morceau dans leur propre lecteur au même moment et suit vos pauses, avances et morceaux suivants (Stop arrête, Leave quitte ; jouer autre chose ou mettre en pause quitte aussi). L'écoute ensemble utilise l'application YouTube Music, jamais son site web, ou le lecteur d'arrière-plan (sans fenêtre) une fois connecté à YouTube Music en arrière-plan. Le bouton film à côté (Watch together) partage ce que mpv joue depuis Jellyfin, et seulement cela : les autres ont Watch along, le même film ou épisode sur leur propre mpv au même moment (chacun avec son compte Jellyfin, connecté dans Paramètres > Applications et comptes > Jellyfin — sans IA ; sur un autre serveur il est retrouvé par ses identifiants IMDb/TMDb/TVDb ou son nom et son épisode). Le bouton film partage aussi une vidéo YouTube regardée dans mpv (ouverte depuis l'onglet YouTube) : les autres ont Regarder ensemble, la même vidéo dans leur propre mpv au même moment, qui suit vos pauses, sauts et vidéos suivantes. Tout est chiffré sur votre ordinateur : les messages à tout le monde avec la clé du mesh (chaque membre les lit), un message à une personne aussi avec la clé de cette personne, que personne d'autre dans le mesh ne peut lire ; le serveur ne transmet que ce qu'il ne peut pas lire. Si la clé de quelqu'un change (un nouvel ordinateur), sa conversation privée vous demande Trust the new key. Désactivez le partage du statut ou les notifications dans les mêmes paramètres. Les nudges reçus pendant votre absence (ordinateur éteint ou hors ligne, ou écran verrouillé) font un seul cut-in Welcome back à votre retour : une ligne par expéditeur et par type avec leur nombre (Head pats ×30), montré une seule fois. Le morceau d'un ami affiché dans la conversation (pendant qu'il partage sa musique, que vous l'écoutiez avec lui ou non) peut aller dans vos propres playlists YouTube Music : le bouton playlist sur sa carte, puis une de vos playlists (Titres likés le like) ou Nouvelle playlist ; il faut être connecté à YouTube Music en arrière-plan. DAI peut rejoindre ou quitter l'écoute à plusieurs pour vous ; il vous demande avant de partager ce que vous écoutez. La rangée How I feel du sélecteur envoie votre humeur de la même façon (Sleepy, So tired, Happy today, Stressed, A bit sad…). L'écoute à plusieurs pardonne les clics : une pause vous met en attente (Play ou Catch up pour les rejoindre), recliquer sur Listen along ou partager ne change rien, et un redémarrage ou une courte coupure d'un côté ou de l'autre n'y met pas fin. Si l'onglet Mesh dit que le serveur a refusé le jeton d'accès (401), demandez une nouvelle invitation à l'administrateur du serveur (il tape votre même nom et clique sur Invite) et collez-la dans Paramètres > Mesh, qui affiche de nouveau le champ d'invitation : vous restez la même personne et gardez vos conversations. Pour être tranquille sans quitter le mesh, cliquez sur votre ligne de statut en haut de l'onglet Mesh : Online, Appear offline (toujours connecté : vous recevez et envoyez des messages, mais les autres vous voient hors ligne et ne reçoivent pas d'accusé de lecture jusqu'à votre retour), ou Disconnect (rien n'arrive ni ne part jusqu'à ce que vous cliquiez sur Reconnect ; vous restez membre, et ce qui a été envoyé entre-temps arrive alors). Aussi dans Paramètres > Mesh, ou nixbook-shell ipc call mesh mode online|invisible|disconnected.";
      de = "Mit dem Mesh sprichst du mit Menschen deiner Wahl, von Desktop zu Desktop über das Internet: Nachrichten an alle oder an eine Person, und der Status aller (frei, im Meeting, beim Spielen, beschäftigt, nicht stören, abwesend; nie welche App). Zum Beitreten den erhaltenen Einladungscode unter Einstellungen > Mesh einfügen und auf Join klicken: das ist alles. Der Admin des Servers lädt am selben Ort ein (People: Namen eingeben, Invite, den Code privat schicken; Remove nimmt jemanden heraus). Geschrieben wird im Tab Mesh der rechten Seitenleiste (Mod+N): Everyone oder eine Person wählen und tippen; der ✨-Knopf neben dem Feld schickt einen Gruß (Hab dich lieb, Denk an dich, eine Umarmung, Gute Nacht, Bin unterwegs… und deine Schnellnachrichten), den die andere Person als Cut-in mit deinem Bild und dem Emoji bekommt (abschaltbar unter Einstellungen > Mesh); das Mesh-Symbol in der Leiste zeigt, wie viele da sind, und ungelesene Nachrichten (darüberfahren zeigt den Status aller). Dein eigener Status, wie ihn die anderen sehen, steht oben im Tab Mesh und als Erstes beim Darüberfahren über das Symbol in der Leiste; jeder Desktop behält die letzten 500 Nachrichten (nach oben scrollen). Auf eine Nachricht antworten: darüberfahren und auf den Antwort-Pfeil klicken; die Antwort zeigt sie zitiert (ein Klick auf das Zitat springt hin). Links in Nachrichten öffnen sich mit einem Klick; über eine Nachricht ziehen markiert ihren Text (Strg+C kopiert), oder darüberfahren und auf den Kopieren-Knopf klicken. Auf eine Nachricht reagieren: darüberfahren, auf den Smiley klicken und ein Emoji wählen (eine Reaktion unter einer Nachricht anklicken fügt deine hinzu oder nimmt sie zurück; darüberfahren zeigt, wer). Alle sehen dein Kontobild (Einstellungen > Profil) neben deinen Nachrichten, außer du schaltest Show my account picture to the others unter Einstellungen > Mesh ab. Eine Nachricht löschen: darüberfahren, auf den Papierkorb klicken, dann noch einmal zum Bestätigen: deine eigenen werden für alle gelöscht (jeder Desktop zeigt an ihrer Stelle „gelöscht“, ihre Datei und Benachrichtigung verschwinden auch; niemand kann die Nachricht eines anderen löschen), die der anderen nur auf deinem Rechner. Der Server behält seine verschlüsselte Kopie, bis sie abläuft, und wer sie schon gelesen hat, hat sie gelesen. Eine Nachricht nur an dich kommt als Benachrichtigung mit Antworten; solange der Mesh-Tab zu sehen ist, ohne Cut-in, und das dort offene Gespräch bekommt keine. Auch Dateien: die Büroklammer neben dem Feld (mehrere auf einmal), Dateien auf den Mesh-Tab ziehen oder ein kopiertes Bild oder eine kopierte Datei mit Strg+V einfügen; sie warten über dem Feld und gehen mit der nächsten Nachricht (Esc entfernt sie). Bilder und GIFs erscheinen im Gespräch (Klick öffnet, Rechtsklick oder ihr Knopf legt eine Kopie in Downloads ab); andere Dateien erscheinen als Karte mit Öffnen und Speichern. Fahre über die Büroklammer, um die größte Datei zu sehen, die der Server annimmt. Eine Datei wird auf deinem Rechner verschlüsselt, bevor sie geht. Jeder Desktop lädt eine Datei bis 250 MB herunter, sobald ihre Nachricht ankommt; eine größere zeigt einen Herunterladen-Knopf. Der Server behält Dateien auf dem von nixbook ein Jahr (bis 10 GB pro Datei) und löscht sie dann. Zusammen hören: der Kopfhörer-Knopf oben in einem Gespräch teilt, was dein YouTube Music spielt (nur YouTube Music: weder Spotify noch ein Browser-Tab); die anderen bekommen Listen along, das denselben Titel im selben Moment in ihrem eigenen Player spielt und deinen Pausen, Sprüngen und nächsten Titeln folgt (Stop beendet, Leave steigt aus; etwas anderes spielen oder pausieren steigt auch aus). Zusammen hören nutzt die YouTube-Music-App, nie ihre Website, oder den Hintergrund-Player (ohne Fenster), sobald du bei YouTube Music im Hintergrund angemeldet bist. Der Film-Knopf daneben (Watch together) teilt, was mpv aus Jellyfin spielt, und nur das: die anderen bekommen Watch along, denselben Film oder dieselbe Folge im selben Moment in ihrem eigenen mpv (jeder mit seinem Jellyfin-Konto, angemeldet unter Einstellungen > Apps & Konten > Jellyfin — ohne KI; auf einem anderen Server über die IMDb/TMDb/TVDb-IDs oder Name und Folge gefunden). Der Film-Knopf teilt auch ein YouTube-Video, das in mpv läuft (aus dem YouTube-Tab geöffnet): die anderen bekommen Mitschauen, dasselbe Video in ihrem eigenen mpv im selben Moment, das deinen Pausen, Sprüngen und nächsten Videos folgt. Alles wird auf deinem Rechner verschlüsselt: Nachrichten an alle mit dem Schlüssel des Mesh (jedes Mitglied liest sie), eine Nachricht an eine Person zusätzlich mit deren eigenem Schlüssel, sodass sonst niemand im Mesh sie lesen kann; der Server reicht nur weiter, was er nicht lesen kann. Ändert sich jemandes Schlüssel (ein neuer Rechner), fragt die private Unterhaltung nach Trust the new key. Status-Teilen oder Benachrichtigungen schaltest du in denselben Einstellungen ab. Nudges, die kamen, während du weg warst (Computer aus oder offline, oder Bildschirm gesperrt), ergeben bei deiner Rückkehr einen einzigen Welcome-back-Cut-in: eine Zeile pro Absender und Art mit ihrer Anzahl (Head pats ×30), nur einmal gezeigt. Den Titel eines Freundes in der Unterhaltung (während er seine Musik teilt, ob du mithörst oder nicht) kannst du in deine eigenen YouTube-Music-Playlists aufnehmen: der Playlist-Knopf auf seiner Karte, dann eine deiner Playlists (Lieblingssongs liked ihn) oder Neue Playlist; dafür musst du bei YouTube Music im Hintergrund angemeldet sein. DAI kann für dich beim Mithören einsteigen oder aussteigen; bevor es teilt, was du hörst, fragt es dich. Die Reihe How I feel der Auswahl schickt deine Stimmung genauso (Sleepy, So tired, Happy today, Stressed, A bit sad…). Mithören verzeiht Herumklicken: Pausieren hält dich an (Play oder Catch up bringt dich zurück zu ihnen), erneutes Klicken auf Listen along oder Teilen ändert nichts, und ein Neustart oder ein kurzer Abbruch auf einer Seite beendet es nicht. Meldet der Mesh-Tab, dass der Server das Zugriffstoken abgelehnt hat (401), bitte den Admin des Servers um eine neue Einladung (er gibt denselben Namen ein und klickt auf Invite) und füge sie unter Einstellungen > Mesh ein, wo das Einladungsfeld wieder erscheint: du bleibst dieselbe Person und behältst deine Unterhaltungen. Um Ruhe zu haben, ohne das Mesh zu verlassen, klicke auf deine Statuszeile oben im Tab Mesh: Online, Appear offline (weiter verbunden: du bekommst und sendest Nachrichten, aber die anderen sehen dich offline und erhalten keine Lesebestätigungen, bis du zurück bist) oder Disconnect (nichts kommt an oder geht raus, bis du auf Reconnect klickst; du bleibst Mitglied, und was inzwischen gesendet wurde, kommt dann an). Auch unter Einstellungen > Mesh, oder nixbook-shell ipc call mesh mode online|invisible|disconnected.";
      vi = "Mesh cho phép bạn trò chuyện với những người bạn chọn, từ máy này sang máy kia qua internet: tin nhắn cho mọi người hoặc cho một người, và trạng thái của mỗi người (rảnh, đang họp, đang chơi game, bận, không làm phiền, vắng mặt; không bao giờ cho biết ứng dụng nào). Để tham gia, dán mã mời bạn nhận được vào Cài đặt > Mesh rồi bấm Join: chỉ vậy thôi. Quản trị máy chủ mời người khác cũng ở đó (People: nhập tên, Invite, gửi mã riêng cho họ; Remove để đưa ai đó ra). Trò chuyện trong thẻ Mesh của thanh bên phải (Mod+N): chọn Everyone hoặc một người rồi gõ; nút ✨ cạnh ô nhập gửi một lời nhắn nhanh (Thương bạn, Nhớ bạn, một cái ôm, Chúc ngủ ngon, Đang tới…, và các tin nhắn nhanh của bạn), người kia nhận được dưới dạng cut-in kèm ảnh của bạn và emoji (tắt trong Cài đặt > Mesh); biểu tượng mesh trên thanh cho biết có bao nhiêu người đang có mặt và tin chưa đọc (di chuột lên để xem trạng thái mọi người). Trạng thái của chính bạn, như người khác thấy, hiện ở đầu thẻ Mesh và đầu tiên khi di chuột lên biểu tượng trên thanh; mỗi máy giữ 500 tin nhắn gần nhất (cuộn lên để xem). Để trả lời một tin nhắn, di chuột lên nó và bấm mũi tên trả lời: câu trả lời hiện kèm trích dẫn tin đó (bấm vào trích dẫn để tới tin gốc). Liên kết trong tin nhắn mở bằng một cú bấm; kéo chuột qua tin nhắn để chọn chữ (Ctrl+C để chép), hoặc di chuột lên và bấm nút chép. Để thả cảm xúc cho một tin nhắn, di chuột lên nó, bấm biểu tượng mặt cười rồi chọn một emoji (bấm một cảm xúc dưới tin nhắn để thêm hoặc bỏ của bạn; di chuột lên để xem ai). Mọi người thấy ảnh tài khoản của bạn (Cài đặt > Hồ sơ) bên cạnh tin nhắn của bạn, trừ khi bạn tắt Show my account picture to the others trong Cài đặt > Mesh. Để xoá một tin nhắn, di chuột lên nó, bấm thùng rác, rồi bấm lần nữa để xác nhận: tin của bạn bị xoá cho mọi người (mỗi máy hiện \"đã xoá\" ở chỗ đó, tệp và thông báo của nó cũng mất; không ai xoá được tin của người khác), tin của người khác chỉ bị xoá trên máy bạn. Máy chủ giữ bản đã mã hoá cho đến khi hết hạn, và ai đã đọc thì đã đọc rồi. Tin nhắn chỉ gửi cho bạn sẽ hiện thông báo kèm Trả lời; khi thẻ Mesh đang hiện trên màn hình thì không có cut-in, và cuộc trò chuyện đang mở ở đó không có thông báo. Gửi tệp cũng được: nút kẹp giấy cạnh ô nhập (nhiều tệp cùng lúc), kéo thả tệp vào thẻ Mesh, hoặc Ctrl+V một ảnh hay tệp đã sao chép; chúng chờ phía trên ô nhập và được gửi cùng tin nhắn tiếp theo (Esc để bỏ). Ảnh và GIF hiện ngay trong cuộc trò chuyện (bấm để mở, chuột phải hoặc nút của nó để lưu bản sao vào Downloads); các tệp khác hiện dạng thẻ với Mở và Lưu. Di chuột lên nút kẹp giấy để xem kích thước tệp lớn nhất máy chủ nhận. Tệp được mã hóa trên máy bạn trước khi gửi. Mỗi máy tự tải tệp đến 250 MB ngay khi tin nhắn đến; tệp lớn hơn hiện nút Tải về. Máy chủ của nixbook giữ tệp một năm (tối đa 10 GB mỗi tệp), rồi xóa. Nghe nhạc cùng nhau: nút tai nghe ở đầu cuộc trò chuyện chia sẻ bài YouTube Music bạn đang phát (chỉ YouTube Music: không phải Spotify hay một thẻ trình duyệt); người khác có nút Listen along, phát cùng bài trên trình phát của họ cùng lúc và theo bạn khi tạm dừng, tua hay chuyển bài (Stop để dừng, Leave để thôi nghe theo; phát bài khác hoặc tạm dừng cũng là thôi nghe theo). Nghe cùng dùng ứng dụng YouTube Music, không bao giờ dùng trang web, hoặc trình phát nền (không cửa sổ) khi bạn đã đăng nhập YouTube Music phát nền. Nút phim bên cạnh (Watch together) chỉ chia sẻ phim mpv đang phát từ Jellyfin: người khác có Watch along, cùng phim hoặc tập phim trên mpv của họ cùng lúc (mỗi người dùng tài khoản Jellyfin riêng, đăng nhập trong Cài đặt > Ứng dụng & tài khoản > Jellyfin — không cần AI; trên máy chủ khác thì tìm theo mã IMDb/TMDb/TVDb hoặc tên và số tập). Nút phim cũng chia sẻ được video YouTube đang xem trong mpv (mở từ thẻ YouTube): những người khác có Xem cùng, cùng video trong mpv của họ ở cùng thời điểm, theo các lần tạm dừng, tua và video tiếp theo của bạn. Mọi thứ được mã hóa ngay trên máy bạn: tin nhắn cho mọi người bằng khóa của mesh (mọi thành viên đều đọc được), tin nhắn cho một người còn được mã hóa bằng khóa riêng của người đó, nên không ai khác trong mesh đọc được; máy chủ chỉ chuyển những gì nó không đọc được. Nếu khóa của ai đó thay đổi (máy mới), cuộc trò chuyện riêng sẽ hỏi bạn Trust the new key. Tắt chia sẻ trạng thái hoặc thông báo trong cùng phần cài đặt. Các nudge đến khi bạn vắng mặt (máy tắt hoặc mất mạng, hoặc màn hình đang khóa) tạo một cut-in Welcome back duy nhất khi bạn quay lại: mỗi người gửi và mỗi loại một dòng kèm số lần (Head pats ×30), chỉ hiện một lần. Bài hát của bạn bè hiện trong cuộc trò chuyện (khi họ chia sẻ nhạc, dù bạn có nghe cùng hay không) có thể thêm vào danh sách phát YouTube Music của riêng bạn: nút danh sách phát trên thẻ của họ, rồi chọn một danh sách (Bài hát đã thích sẽ thích bài đó) hoặc Danh sách mới; bạn cần đăng nhập YouTube Music phát nền. DAI có thể vào hoặc rời nghe cùng giúp bạn; nó hỏi bạn trước khi chia sẻ những gì bạn nghe. Hàng How I feel của bộ chọn gửi tâm trạng của bạn theo cách tương tự (Sleepy, So tired, Happy today, Stressed, A bit sad…). Nghe cùng không sợ bấm nhầm: tạm dừng chỉ giữ bạn lại (bấm phát hoặc Catch up để theo kịp họ), bấm lại Listen along hay chia sẻ không thay đổi gì, và khởi động lại hay mất mạng ngắn ở bên nào cũng không làm nó kết thúc. Nếu thẻ Mesh báo máy chủ từ chối mã truy cập (401), hãy xin quản trị máy chủ một mã mời mới (họ nhập đúng tên cũ của bạn rồi bấm Invite) và dán vào Cài đặt > Mesh, nơi ô mã mời hiện lại: bạn vẫn là cùng một người và giữ nguyên các cuộc trò chuyện. Để được yên mà không rời mesh, bấm vào dòng trạng thái của bạn ở đầu thẻ Mesh: Online, Appear offline (vẫn kết nối: bạn vẫn nhận và gửi tin nhắn, nhưng người khác thấy bạn ngoại tuyến và không nhận được báo đã đọc cho tới khi bạn trở lại), hoặc Disconnect (không có gì đến hay đi cho tới khi bạn bấm Reconnect; bạn vẫn là thành viên, và những gì được gửi trong lúc đó sẽ tới khi ấy). Cũng có trong Cài đặt > Mesh, hoặc nixbook-shell ipc call mesh mode online|invisible|disconnected.";
    };
    screenshot = {
      en = "To take a screenshot, open the screenshot selector (the Print key, or nixbook-shell ipc call region screenshot): drag a rectangle, then left click copies it to the clipboard and right click opens it for annotation. To take a whole window or a whole screen without drawing, pick Window or Screen in the toolbar at the bottom (or press W or S in the selector; press it again to go back to the rectangle): hovering a window or a screen selects it, and a click takes it. A window is captured whole, even where it is covered or off screen. Esc cancels. When a screenshot you copy holds a QR code, a second notification shows what it says, with Open link (a web link, in your browser) and Copy text (a Wi-Fi code, for instance); nothing happens until you click. Screenshots are also saved to ~/Pictures/Screenshots (created if missing); change the folder, or empty it to only copy, in Settings > Services > Screenshot Path.";
      fr = "Pour faire une capture d'écran, ouvrez le sélecteur de capture (la touche Impr. écran, ou nixbook-shell ipc call region screenshot) : tracez un rectangle, puis clic gauche le copie dans le presse-papiers et clic droit l'ouvre pour l'annoter. Pour capturer une fenêtre entière ou un écran entier sans tracer, choisissez Fenêtre ou Écran dans la barre d'outils en bas (ou appuyez sur W ou S dans le sélecteur ; à nouveau pour revenir au rectangle) : survoler une fenêtre ou un écran le sélectionne, un clic le capture. Une fenêtre est capturée en entier, même cachée ou hors de l'écran. Échap annule. Quand une capture copiée contient un QR code, une seconde notification montre ce qu'il dit, avec Ouvrir le lien (un lien web, dans votre navigateur) et Copier le texte (un code Wi-Fi par exemple) ; rien ne se passe sans un clic. Les captures sont aussi enregistrées dans ~/Pictures/Screenshots (créé s'il manque) ; changez le dossier, ou videz-le pour seulement copier, dans Paramètres > Services > Screenshot Path.";
      de = "Für einen Screenshot öffne die Bildschirmauswahl (die Druck-Taste, oder nixbook-shell ipc call region screenshot): Ziehe ein Rechteck, dann kopiert ein Linksklick es in die Zwischenablage und ein Rechtsklick öffnet es zum Beschriften. Um ein ganzes Fenster oder einen ganzen Bildschirm ohne Zeichnen aufzunehmen, wähle Fenster oder Bildschirm in der Werkzeugleiste unten (oder drücke W oder S in der Auswahl; nochmals für das Rechteck): Mit der Maus über einem Fenster oder Bildschirm wird es ausgewählt, ein Klick nimmt es auf. Ein Fenster wird vollständig aufgenommen, auch wenn es verdeckt oder außerhalb des Bildschirms ist. Esc bricht ab. Enthält ein kopierter Screenshot einen QR-Code, zeigt eine zweite Benachrichtigung, was er enthält, mit Link öffnen (ein Weblink, in deinem Browser) und Text kopieren (etwa ein WLAN-Code); ohne Klick passiert nichts. Screenshots werden auch in ~/Pictures/Screenshots gespeichert (wird bei Bedarf angelegt); den Ordner ändern, oder leeren, um nur zu kopieren, unter Einstellungen > Dienste > Screenshot Path.";
      vi = "Để chụp màn hình, mở bộ chọn chụp màn hình (phím Print, hoặc nixbook-shell ipc call region screenshot): kéo một hình chữ nhật, rồi chuột trái sao chép vào bộ nhớ tạm và chuột phải mở để chú thích. Để chụp cả một cửa sổ hoặc cả một màn hình mà không cần kéo, chọn Cửa sổ hoặc Màn hình trên thanh công cụ phía dưới (hoặc nhấn W hoặc S trong bộ chọn; nhấn lại để quay về hình chữ nhật): di chuột lên cửa sổ hoặc màn hình sẽ chọn nó, bấm chuột để chụp. Cửa sổ được chụp trọn vẹn, kể cả phần bị che hoặc nằm ngoài màn hình. Esc để hủy. Khi ảnh chụp được sao chép có mã QR, một thông báo thứ hai hiện nội dung của nó, với Mở liên kết (liên kết web, trong trình duyệt) và Sao chép văn bản (ví dụ mã Wi-Fi); không có gì xảy ra nếu bạn không bấm. Ảnh chụp cũng được lưu vào ~/Pictures/Screenshots (tự tạo nếu chưa có); đổi thư mục, hoặc để trống để chỉ sao chép, trong Cài đặt > Dịch vụ > Screenshot Path.";
    };
    screenRecord = {
      en = "To record the screen, press Shift+Print or click the record button in the bar (or the Record region button of the overlay, or nixbook-shell ipc call region recordWithSound): the same selector as for screenshots opens. Drag a rectangle, or pick Window or Screen in the toolbar at the bottom (or press W or S): hovering a window or a screen selects it, a click starts recording it. A window is recorded where it is shown on screen when you click (move it and the recording keeps that area); a screen is recorded whole. The desktop audio (what plays on the default output) is recorded too. Press Shift+Print or click the record button again (or the stop button) to stop: the video is then copied to the clipboard as a file (paste it into a file manager or a chat). Recordings are saved to ~/Videos; change the folder in Settings > Services > Video Recording Path.";
      fr = "Pour enregistrer l'écran, appuyez sur Maj+Impr. écran ou cliquez sur le bouton d'enregistrement de la barre (ou le bouton Enregistrer une zone de l'overlay, ou nixbook-shell ipc call region recordWithSound) : le même sélecteur que pour les captures s'ouvre. Tracez un rectangle, ou choisissez Fenêtre ou Écran dans la barre d'outils en bas (ou appuyez sur W ou S) : survoler une fenêtre ou un écran le sélectionne, un clic lance son enregistrement. Une fenêtre est enregistrée là où elle est affichée au moment du clic (si elle bouge, l'enregistrement garde cette zone) ; un écran est enregistré en entier. Le son du bureau (ce qui joue sur la sortie par défaut) est aussi enregistré. Appuyez à nouveau sur Maj+Impr. écran ou cliquez sur le bouton d'enregistrement (ou le bouton stop) pour arrêter : la vidéo est alors copiée dans le presse-papiers comme fichier (à coller dans un gestionnaire de fichiers ou un chat). Les enregistrements sont dans ~/Videos ; changez le dossier dans Paramètres > Services > Video Recording Path.";
      de = "Um den Bildschirm aufzunehmen, drücke Umschalt+Druck oder klicke auf den Aufnahmeknopf in der Leiste (oder den Knopf Bereich aufnehmen im Overlay, oder nixbook-shell ipc call region recordWithSound): Es öffnet sich dieselbe Auswahl wie für Screenshots. Ziehe ein Rechteck, oder wähle Fenster oder Bildschirm in der Werkzeugleiste unten (oder drücke W oder S): Mit der Maus über einem Fenster oder Bildschirm wird es ausgewählt, ein Klick startet die Aufnahme. Ein Fenster wird dort aufgenommen, wo es beim Klick angezeigt wird (wird es verschoben, bleibt die Aufnahme bei diesem Bereich); ein Bildschirm wird vollständig aufgenommen. Der Desktop-Ton (was auf der Standardausgabe spielt) wird mit aufgenommen. Drücke erneut Umschalt+Druck oder klicke auf den Aufnahmeknopf (oder den Stoppknopf), um zu beenden: Das Video wird dann als Datei in die Zwischenablage kopiert (in einen Dateimanager oder Chat einfügen). Aufnahmen werden in ~/Videos gespeichert; den Ordner ändern unter Einstellungen > Dienste > Video Recording Path.";
      vi = "Để quay màn hình, nhấn Shift+Print hoặc bấm nút quay trên thanh (hoặc nút Quay vùng trong overlay, hoặc nixbook-shell ipc call region recordWithSound): bộ chọn giống như khi chụp màn hình sẽ mở ra. Kéo một hình chữ nhật, hoặc chọn Cửa sổ hoặc Màn hình trên thanh công cụ phía dưới (hoặc nhấn W hoặc S): di chuột lên cửa sổ hoặc màn hình sẽ chọn nó, bấm chuột để bắt đầu quay. Cửa sổ được quay tại vị trí nó hiển thị lúc bấm (nếu di chuyển cửa sổ, bản quay vẫn giữ vùng đó); màn hình được quay toàn bộ. Âm thanh của máy (những gì phát ra ở đầu ra mặc định) cũng được thu. Nhấn lại Shift+Print hoặc bấm lại nút quay (hoặc nút dừng) để dừng: video sau đó được sao chép vào bộ nhớ tạm dưới dạng tệp (dán vào trình quản lý tệp hoặc cuộc trò chuyện). Bản quay được lưu vào ~/Videos; đổi thư mục trong Cài đặt > Dịch vụ > Video Recording Path.";
    };
    desktopControlStop = {
      en = "To stop the AI agents controlling the desktop (DAI, the AI chat, any agent using nixbook-desktop-mcp), press Mod+Shift+Escape, or click the robot in the bar (it turns into a red hand), or use the switch in Settings > Assistant > Desktop control: every agent's desktop tools are refused until you press or click again. Desktop control is paused until you first allow it, and keeps the position you left it in across reboots. In the AI chat, the send button becomes a stop button while an answer is being written, and /stop does the same.";
      fr = "Pour arrêter les agents IA qui contrôlent le bureau (DAI, le chat IA, tout agent utilisant nixbook-desktop-mcp), appuyez sur Mod+Maj+Échap, ou cliquez sur le robot dans la barre (il devient une main rouge), ou utilisez l'interrupteur dans Paramètres > Assistant > Contrôle du bureau : les outils du bureau sont refusés à tous les agents jusqu'à un nouvel appui ou clic. Le contrôle du bureau est en pause tant que vous ne l'avez pas autorisé, et garde la position choisie après un redémarrage. Dans le chat IA, le bouton d'envoi devient un bouton d'arrêt pendant qu'une réponse s'écrit, et /stop fait de même.";
      de = "Um die KI-Agenten zu stoppen, die den Desktop steuern (DAI, der KI-Chat, jeder Agent über nixbook-desktop-mcp), drücke Mod+Umschalt+Escape, klicke auf den Roboter in der Leiste (er wird zu einer roten Hand) oder nutze den Schalter unter Einstellungen > Assistent > Desktop-Steuerung: Die Desktop-Werkzeuge werden allen Agenten verweigert, bis du erneut drückst oder klickst. Die Desktop-Steuerung ist pausiert, bis du sie zum ersten Mal erlaubst, und behält deine Einstellung auch nach einem Neustart. Im KI-Chat wird der Senden-Knopf zum Stopp-Knopf, während eine Antwort geschrieben wird, und /stop tut dasselbe.";
      vi = "Để dừng các tác nhân AI đang điều khiển màn hình (DAI, chat AI, mọi tác nhân dùng nixbook-desktop-mcp), nhấn Mod+Shift+Escape, hoặc bấm vào robot trên thanh (nó thành bàn tay đỏ), hoặc dùng công tắc trong Cài đặt > Trợ lý > Điều khiển máy tính: công cụ điều khiển màn hình bị từ chối với mọi tác nhân cho đến khi bạn nhấn hoặc bấm lại. Điều khiển màn hình tạm dừng cho đến khi bạn cho phép lần đầu, và giữ nguyên lựa chọn của bạn sau khi khởi động lại. Trong chat AI, nút gửi thành nút dừng khi câu trả lời đang được viết, và /stop cũng vậy.";
    };
    windowLayouts = {
      en = "To save and restore window layouts (where every window is: monitor, workspace, column and size, and the apps to reopen), press Mod+G: pick a saved layout to restore it, or type a new name to save the windows as they are. The desktop's right-click menu has a Window layouts submenu, and Settings > Window layouts lists them to restore, update, rename or delete. AI agents can save and restore them too.";
      fr = "Pour enregistrer et restaurer des dispositions de fenêtres (où est chaque fenêtre : écran, espace de travail, colonne et taille, et les applications à rouvrir), appuyez sur Mod+G : choisissez une disposition enregistrée pour la restaurer, ou tapez un nouveau nom pour enregistrer les fenêtres telles qu'elles sont. Le menu du clic droit sur le bureau a un sous-menu Dispositions de fenêtres, et Paramètres > Dispositions de fenêtres les liste pour restaurer, mettre à jour, renommer ou supprimer. Les agents IA peuvent aussi les enregistrer et les restaurer.";
      de = "Um Fensteranordnungen zu speichern und wiederherzustellen (wo jedes Fenster ist: Bildschirm, Arbeitsbereich, Spalte und Größe, und welche Apps wieder zu öffnen sind), drücke Mod+G: Wähle eine gespeicherte Anordnung zum Wiederherstellen oder gib einen neuen Namen ein, um die Fenster so zu speichern, wie sie sind. Das Rechtsklickmenü des Desktops hat ein Untermenü Fensteranordnungen, und Einstellungen > Fensteranordnungen listet sie zum Wiederherstellen, Aktualisieren, Umbenennen oder Löschen. KI-Agenten können sie ebenfalls speichern und wiederherstellen.";
      vi = "Để lưu và khôi phục bố cục cửa sổ (vị trí của từng cửa sổ: màn hình, không gian làm việc, cột và kích thước, và các ứng dụng cần mở lại), nhấn Mod+G: chọn một bố cục đã lưu để khôi phục, hoặc gõ tên mới để lưu các cửa sổ như hiện tại. Menu chuột phải trên màn hình nền có menu con Bố cục cửa sổ, và Cài đặt > Bố cục cửa sổ liệt kê chúng để khôi phục, cập nhật, đổi tên hoặc xóa. Tác nhân AI cũng có thể lưu và khôi phục chúng.";
    };
    japaneseLearning = {
      en = "Learning Japanese: Settings > General > Language > Interface in Japanese puts the whole interface in Japanese, every menu, panel and message, in place of the interface language; with Romaji under the Japanese (on by default) any Japanese on screen has how to read it in small romaji, as you type it with Mozc (設定 / settei): under it where there is room (settings, menus, panels, notifications), beside it in a chip or a tab that keeps its height, and in the bar, which can't take a second line, in a pill over the text while you point at it. Songs, window titles and dates get theirs too once the reading helper nixbook-ja-reading is installed (with the switch set in Nix, or added to home.packages). Off, the interface looks exactly as before. Every text keeps the width of the English, so menus keep their size. To see what something says in your language: press Mod+Shift+J (or the あ button in the bar, or the one at the bottom of Settings) and the whole interface is back in your language at once; press it again to go back to Japanese. In Settings, hovering a setting shows at the bottom the Japanese, its romaji and your language. Dates are Japanese too (11月29日(日)) unless you set your own date format. From a terminal: nixbook-shell ipc call japanese set on|off|toggle. Flashcards: with Anki turned on (Settings > Apps & accounts > Anki), Anki deck for Japanese (Japanese by default, under Interface in Japanese) is where Japanese is learnt. Not reading kana yet? Press Add the kana deck to Anki there, or Add the kana on the Anki widget: 211 cards, hiragana row by row (あいうえお, かきくけこ…), then katakana, in the order Anki teaches them. Practise (on the Anki widget, /japanese in DAI's chat, a right click on the bar's あ button, or nixbook-shell ipc call japanese practice) opens a conversation with DAI in the left panel: it talks with you in Japanese, written as the interface is (romaji under each line), at your pace, uses your Anki cards and corrects your sentences, aiming at everyday casual Japanese as well as です/ます: say \"recap\" for a summary (its new words go into Anki, Japanese::DAI practice), \"easier\", \"harder\", \"more casual\" or \"no corrections\" to steer it. Kanji are drawn with the Japanese font (Noto Sans CJK JP).";
      fr = "Apprendre le japonais : Paramètres > Général > Langue > « Interface in Japanese » met toute l'interface en japonais, chaque menu, panneau et message, à la place de la langue de l'interface ; avec « Romaji under the Japanese » (activé par défaut), tout texte japonais à l'écran a sa lecture en petit rōmaji, comme on le tape avec Mozc (設定 / settei) : en dessous là où il y a la place (paramètres, menus, panneaux, notifications), à côté dans une pastille ou un onglet qui garde sa hauteur, et dans la barre, qui ne peut pas prendre une deuxième ligne, dans une bulle sur le texte quand vous le survolez. Les morceaux, titres de fenêtres et dates ont aussi la leur une fois installé l'assistant de lecture nixbook-ja-reading (avec l'interrupteur réglé dans Nix, ou ajouté à home.packages). Désactivé, l'interface est exactement comme avant. Chaque texte garde la largeur de l'anglais, donc les menus gardent leur taille. Pour voir ce que dit quelque chose dans votre langue : appuyez sur Mod+Shift+J (ou le bouton あ de la barre, ou celui en bas des Paramètres) et toute l'interface revient d'un coup dans votre langue ; appuyez encore pour revenir au japonais. Dans les Paramètres, survoler un réglage affiche en bas le japonais, son rōmaji et votre langue. Les dates sont aussi en japonais (11月29日(日)), sauf si vous avez choisi votre propre format de date. Depuis un terminal : nixbook-shell ipc call japanese set on|off|toggle. Cartes mémoire : avec Anki activé (Paramètres > Applications et comptes > Anki), « Anki deck for Japanese » (Japanese par défaut, sous « Interface in Japanese ») est le paquet où s'apprend le japonais. Vous ne lisez pas encore les kana ? Appuyez là sur « Add the kana deck to Anki », ou sur « Add the kana » sur le widget Anki : 211 cartes, les hiragana ligne par ligne (あいうえお, かきくけこ…), puis les katakana, dans l'ordre où Anki les enseigne. « Practise » (sur le widget Anki, /japanese dans le chat de DAI, un clic droit sur le bouton あ de la barre, ou nixbook-shell ipc call japanese practice) ouvre une conversation avec DAI dans le panneau gauche : il vous parle japonais, écrit comme l'interface (le rōmaji sous chaque ligne), à votre rythme, utilise vos cartes Anki et corrige vos phrases, en visant le japonais familier de tous les jours autant que です/ます : dites « recap » pour un résumé (ses mots nouveaux vont dans Anki, Japanese::DAI practice), « easier », « harder », « more casual » ou « no corrections » pour le diriger. Les kanji sont dessinés avec la police japonaise (Noto Sans CJK JP).";
      de = "Japanisch lernen: Einstellungen > Allgemein > Sprache > „Interface in Japanese“ stellt die ganze Oberfläche auf Japanisch um, jedes Menü, jedes Panel und jede Meldung, anstelle der Sprache der Oberfläche; mit „Romaji under the Japanese“ (standardmäßig an) steht bei jedem japanischen Text auf dem Bildschirm klein in Rōmaji, wie man ihn liest, so wie man es mit Mozc tippt (設定 / settei): darunter, wo Platz ist (Einstellungen, Menüs, Panels, Benachrichtigungen), daneben in einem Chip oder Tab, der seine Höhe behält, und in der Leiste, die keine zweite Zeile hat, in einer Blase über dem Text, solange du darauf zeigst. Lieder, Fenstertitel und Daten bekommen ihres auch, sobald der Lesehelfer nixbook-ja-reading installiert ist (mit dem Schalter in Nix gesetzt oder in home.packages). Aus sieht die Oberfläche genau wie vorher aus. Jeder Text behält die Breite des Englischen, Menüs behalten also ihre Größe. Um zu sehen, was etwas in deiner Sprache heißt: drück Mod+Shift+J (oder den あ-Knopf in der Leiste oder den unten in den Einstellungen), und die ganze Oberfläche ist sofort wieder in deiner Sprache; noch einmal drücken führt zurück zum Japanischen. In den Einstellungen zeigt das Überfahren einer Einstellung unten das Japanische, sein Rōmaji und deine Sprache. Auch die Daten sind japanisch (11月29日(日)), außer du hast ein eigenes Datumsformat gewählt. Im Terminal: nixbook-shell ipc call japanese set on|off|toggle. Karteikarten: mit eingeschaltetem Anki (Einstellungen > Apps und Konten > Anki) ist „Anki deck for Japanese“ (standardmäßig Japanese, unter „Interface in Japanese“) das Deck, in dem Japanisch gelernt wird. Du liest noch keine Kana? Drück dort „Add the kana deck to Anki“ oder „Add the kana“ am Anki-Widget: 211 Karten, die Hiragana Reihe für Reihe (あいうえお, かきくけこ…), dann die Katakana, in der Reihenfolge, in der Anki sie lehrt. „Practise“ (am Anki-Widget, /japanese im Chat von DAI, ein Rechtsklick auf den あ-Knopf der Leiste oder nixbook-shell ipc call japanese practice) öffnet ein Gespräch mit DAI im linken Panel: es spricht Japanisch mit dir, geschrieben wie die Oberfläche (Rōmaji unter jeder Zeile), in deinem Tempo, benutzt deine Anki-Karten und korrigiert deine Sätze, mit dem alltäglichen lockeren Japanisch genauso wie です/ます: sag „recap“ für eine Zusammenfassung (seine neuen Wörter kommen in Anki, Japanese::DAI practice), „easier“, „harder“, „more casual“ oder „no corrections“, um es zu lenken. Kanji werden mit der japanischen Schrift gezeichnet (Noto Sans CJK JP).";
      vi = "Học tiếng Nhật: Cài đặt > Chung > Ngôn ngữ > \"Interface in Japanese\" chuyển toàn bộ giao diện sang tiếng Nhật, mọi menu, bảng và thông báo, thay cho ngôn ngữ giao diện; với \"Romaji under the Japanese\" (bật sẵn), mọi chữ tiếng Nhật trên màn hình đều có cách đọc bằng romaji chữ nhỏ, như khi gõ với Mozc (設定 / settei): ở dưới khi có chỗ (cài đặt, menu, bảng, thông báo), bên cạnh trong chip hoặc tab giữ nguyên chiều cao, và trên thanh, nơi không có dòng thứ hai, trong một ô nhỏ đè lên chữ khi bạn rê chuột vào. Bài hát, tiêu đề cửa sổ và ngày tháng cũng có cách đọc khi trình đọc nixbook-ja-reading được cài (khi công tắc được đặt trong Nix, hoặc thêm vào home.packages). Khi tắt, giao diện trông y như trước. Mỗi chữ giữ độ rộng của bản tiếng Anh, nên menu giữ nguyên kích thước. Để xem một chỗ nghĩa là gì trong ngôn ngữ của bạn: nhấn Mod+Shift+J (hoặc nút あ trên thanh, hoặc nút ở cuối Cài đặt) và toàn bộ giao diện trở về ngôn ngữ của bạn ngay lập tức; nhấn lần nữa để quay lại tiếng Nhật. Trong Cài đặt, rê chuột lên một mục sẽ hiện ở phía dưới tiếng Nhật, romaji và ngôn ngữ của bạn. Ngày tháng cũng viết theo kiểu Nhật (11月29日(日)), trừ khi bạn đã chọn định dạng ngày riêng. Từ terminal: nixbook-shell ipc call japanese set on|off|toggle. Thẻ ghi nhớ: khi Anki đã bật (Cài đặt > Ứng dụng và tài khoản > Anki), \"Anki deck for Japanese\" (mặc định Japanese, dưới \"Interface in Japanese\") là bộ thẻ để học tiếng Nhật. Chưa đọc được kana? Bấm \"Add the kana deck to Anki\" ở đó, hoặc \"Add the kana\" trên tiện ích Anki: 211 thẻ, hiragana theo từng hàng (あいうえお, かきくけこ…), rồi katakana, theo thứ tự Anki dạy. \"Practise\" (trên tiện ích Anki, /japanese trong khung chat của DAI, nhấp chuột phải vào nút あ trên thanh, hoặc nixbook-shell ipc call japanese practice) mở một cuộc trò chuyện với DAI ở bảng bên trái: nó nói tiếng Nhật với bạn, viết như giao diện (romaji dưới mỗi dòng), theo nhịp của bạn, dùng các thẻ Anki của bạn và sửa câu của bạn, nhắm tới tiếng Nhật thân mật hằng ngày cũng như です/ます: nói \"recap\" để có bản tóm tắt (từ mới được thêm vào Anki, Japanese::DAI practice), \"easier\", \"harder\", \"more casual\" hoặc \"no corrections\" để điều chỉnh. Kanji được vẽ bằng phông tiếng Nhật (Noto Sans CJK JP).";
    };
    anki = {
      en = "Anki: flashcards for anything you learn (languages, medicine, code…), with Anki's own scheduler, its phone apps and AnkiWeb sync. Turn it on in Settings > Apps & accounts > Anki (Use Anki), or in Nix (settings.anki.enable = true), which also installs Anki with its AnkiConnect add-on; turned on from the menu, add AnkiConnect (code 2055492159) in your Anki's Tools > Add-ons. Deck to study (empty: every deck) is what the Anki desktop widget (Settings > Desktop widgets, or the desktop menu > Widgets) counts: today's new, learning and due cards; Study opens Anki's review, starting Anki when it is closed. A card on the lock screen shows one of your recent cards there, another each hour. To have your cards on Anki's phone apps too, press Sign in to AnkiWeb there: Anki's own sign-in window opens (your password goes to Anki only), then it syncs; Sync now and Sign out are there after, and the widget has a sync button. The shell talks to Anki only on this computer and only while it is open; learning Japanese uses it too (Settings > General > Language).";
      fr = "Anki : des cartes mémoire pour tout ce que vous apprenez, avec le planificateur d'Anki, ses applications mobiles et la synchronisation AnkiWeb. Activez-le dans Paramètres > Applications et comptes > Anki (« Use Anki »), ou dans Nix (settings.anki.enable = true), ce qui installe aussi Anki avec son module AnkiConnect ; activé depuis le menu, ajoutez AnkiConnect (code 2055492159) dans Outils > Modules de votre Anki. « Deck to study » (vide : tous les paquets) est ce que compte le widget Anki (Paramètres > Widgets du bureau, ou le menu du bureau > Widgets) : les cartes nouvelles, en cours et à revoir du jour ; « Study » ouvre la révision d'Anki, en lançant Anki s'il est fermé. « A card on the lock screen » montre une de vos cartes récentes sur l'écran de verrouillage, une autre chaque heure. Pour avoir vos cartes aussi dans les applications mobiles d'Anki, appuyez là sur « Sign in to AnkiWeb » : la fenêtre de connexion d'Anki s'ouvre (votre mot de passe ne va qu'à Anki), puis il synchronise ; « Sync now » et « Sign out » sont là ensuite, et le widget a un bouton de synchronisation. La shell ne parle à Anki que sur cet ordinateur et seulement quand il est ouvert ; l'apprentissage du japonais l'utilise aussi (Paramètres > Général > Langue).";
      de = "Anki: Karteikarten für alles, was du lernst, mit Ankis eigener Planung, seinen Handy-Apps und der AnkiWeb-Synchronisierung. Schalte es unter Einstellungen > Apps und Konten > Anki ein („Use Anki“) oder in Nix (settings.anki.enable = true), was auch Anki mit seinem Add-on AnkiConnect installiert; im Menü eingeschaltet, füge AnkiConnect (Code 2055492159) unter Extras > Add-ons in deinem Anki hinzu. „Deck to study“ (leer: alle Decks) zählt das Anki-Widget (Einstellungen > Desktop-Widgets oder das Desktop-Menü > Widgets): die neuen, lernenden und fälligen Karten des Tages; „Study“ öffnet Ankis Wiederholung und startet Anki, wenn es geschlossen ist. „A card on the lock screen“ zeigt eine deiner letzten Karten auf dem Sperrbildschirm, jede Stunde eine andere. Um deine Karten auch in Ankis Handy-Apps zu haben, drück dort „Sign in to AnkiWeb“: Ankis eigenes Anmeldefenster öffnet sich (dein Passwort geht nur an Anki), dann wird synchronisiert; danach gibt es „Sync now“ und „Sign out“, und das Widget hat einen Sync-Knopf. Die Shell spricht mit Anki nur auf diesem Computer und nur, solange es offen ist; Japanisch lernen nutzt es auch (Einstellungen > Allgemein > Sprache).";
      vi = "Anki: thẻ ghi nhớ cho mọi thứ bạn học, với bộ lập lịch của chính Anki, ứng dụng điện thoại và đồng bộ AnkiWeb. Bật trong Cài đặt > Ứng dụng và tài khoản > Anki (\"Use Anki\"), hoặc trong Nix (settings.anki.enable = true), cách này cũng cài Anki cùng tiện ích bổ sung AnkiConnect; bật từ menu thì hãy thêm AnkiConnect (mã 2055492159) trong Công cụ > Tiện ích bổ sung của Anki. \"Deck to study\" (để trống: mọi bộ thẻ) là bộ mà tiện ích Anki (Cài đặt > Tiện ích màn hình, hoặc menu màn hình > Tiện ích) đếm: thẻ mới, đang học và đến hạn hôm nay; \"Study\" mở phần ôn của Anki, khởi động Anki nếu nó đang đóng. \"A card on the lock screen\" hiện một thẻ bạn vừa học trên màn hình khóa, mỗi giờ một thẻ khác. Để có thẻ của bạn trên ứng dụng điện thoại của Anki, bấm \"Sign in to AnkiWeb\" ở đó: cửa sổ đăng nhập của chính Anki mở ra (mật khẩu chỉ gửi cho Anki), rồi nó đồng bộ; sau đó có \"Sync now\" và \"Sign out\", và tiện ích có nút đồng bộ. Shell chỉ nói chuyện với Anki trên máy này và chỉ khi Anki đang mở; việc học tiếng Nhật cũng dùng nó (Cài đặt > Chung > Ngôn ngữ).";
    };
    smartClipboard = {
      en = "The smart clipboard: copy something and the right action shows for about 8 seconds as chips at the top left, beside DAI's speech bubble, for example \"Copied a tracking number — Track it · Not now\". Click a chip, or press Mod+Alt+V for the first one; it never takes the keyboard. What it recognizes: a tracking number (UPS, FedEx, DHL, La Poste, Colissimo, Chronopost: Track it), an address (Directions, Show on the map), a date or time like \"next Tuesday 3pm\" or \"le 12 novembre à 14h\" (Add to calendar: the Calendar's editor opens filled in, you save it; a time said in another time zone, like \"Nov 4 at 9:00 PM ET\", \"15:00 UTC\" or \"3pm Pacific Time\", is put in your local time, and the chip shows both), text in another language (Translate), an error or a stack trace (Explain it, Fix it), a link (Summarize the page, Open), a phone number (Call or Text from the phone, with KDE Connect), an e-mail address (Write to…), a long text (Summarize, Rewrite), code (Explain) and an amount (Convert). It is read on this computer in plain code; only the AI actions (✦) send the text to DAI (Claude), with private details hidden, and DAI answers in its bubble. Never from a password manager, never passwords, one-time codes, keys or card numbers. Quiet in Do Not Disturb, meetings and fullscreen apps: the clipboard history (Mod+Q) still offers the action. A kind you ignore 5 times in a row is no longer offered, and what you use comes first. Settings > On its own > Smart clipboard: the switch, one switch per kind, and Offer them again.";
      fr = "Le presse-papiers intelligent : copiez quelque chose et la bonne action s'affiche environ 8 secondes en pastilles en haut à gauche, à côté de la bulle de DAI, par exemple « Numéro de suivi copié — Suivre · Pas maintenant ». Cliquez une pastille, ou appuyez sur Mod+Alt+V pour la première ; il ne prend jamais le clavier. Ce qu'il reconnaît : un numéro de suivi (UPS, FedEx, DHL, La Poste, Colissimo, Chronopost : Suivre), une adresse (Itinéraire, Voir sur la carte), une date ou une heure comme « le 12 novembre à 14h » ou « next Tuesday 3pm » (Ajouter à l'agenda : l'éditeur de l'Agenda s'ouvre rempli, vous l'enregistrez ; une heure donnée dans un autre fuseau, comme « Nov 4 at 9:00 PM ET », « 15h UTC » ou « 3pm Pacific Time », est convertie dans votre heure locale, et la pastille montre les deux), un texte dans une autre langue (Traduire), une erreur ou une trace de pile (Expliquer, Corriger), un lien (Résumer la page, Ouvrir), un numéro de téléphone (Appeler ou Envoyer un SMS depuis le téléphone, avec KDE Connect), une adresse e-mail (Écrire à…), un long texte (Résumer, Reformuler), du code (Expliquer) et un montant (Convertir). C'est lu sur cet ordinateur, en code simple ; seules les actions IA (✦) envoient le texte à DAI (Claude), détails privés masqués, et DAI répond dans sa bulle. Jamais depuis un gestionnaire de mots de passe, jamais de mots de passe, codes à usage unique, clés ou numéros de carte. Silencieux en Ne pas déranger, en réunion et devant une application plein écran : l'historique du presse-papiers (Mod+Q) propose toujours l'action. Un type ignoré 5 fois de suite n'est plus proposé, et ce que vous utilisez passe en premier. Paramètres > De lui-même > Presse-papiers intelligent : l'interrupteur, un interrupteur par type, et Les proposer à nouveau.";
      de = "Die intelligente Zwischenablage: Kopiere etwas, und die passende Aktion erscheint etwa 8 Sekunden lang als Chips oben links, neben der Sprechblase von DAI, zum Beispiel „Sendungsnummer kopiert — Verfolgen · Nicht jetzt“. Klicke auf einen Chip oder drücke Mod+Alt+V für den ersten; sie nimmt nie die Tastatur. Was sie erkennt: eine Sendungsnummer (UPS, FedEx, DHL, La Poste, Colissimo, Chronopost: Verfolgen), eine Adresse (Route, Auf der Karte zeigen), ein Datum oder eine Uhrzeit wie „nächsten Dienstag um 15 Uhr“ oder „le 12 novembre à 14h“ (Zum Kalender hinzufügen: der Editor des Kalenders öffnet sich ausgefüllt, du speicherst; eine Uhrzeit in einer anderen Zeitzone wie „Nov 4 at 9:00 PM ET“, „15 Uhr UTC“ oder „3pm Pacific Time“ wird in deine Ortszeit umgerechnet, der Chip zeigt beides), Text in einer anderen Sprache (Übersetzen), einen Fehler oder einen Stacktrace (Erklären, Beheben), einen Link (Seite zusammenfassen, Öffnen), eine Telefonnummer (Vom Handy anrufen oder eine SMS schreiben, mit KDE Connect), eine E-Mail-Adresse (Schreiben an…), einen langen Text (Zusammenfassen, Umformulieren), Code (Erklären) und einen Betrag (Umrechnen). Gelesen wird auf diesem Computer, in einfachem Code; nur die KI-Aktionen (✦) schicken den Text an DAI (Claude), private Angaben verborgen, und DAI antwortet in seiner Sprechblase. Nie aus einem Passwortmanager, nie Passwörter, Einmalcodes, Schlüssel oder Kartennummern. Still bei Nicht stören, in Besprechungen und vor Vollbild-Apps: der Zwischenablage-Verlauf (Mod+Q) bietet die Aktion trotzdem an. Eine Art, die du 5-mal hintereinander ignorierst, wird nicht mehr angeboten, und was du nutzt, kommt zuerst. Einstellungen > Von sich aus > Intelligente Zwischenablage: der Schalter, ein Schalter pro Art und Wieder anbieten.";
      vi = "Bộ nhớ tạm thông minh: sao chép một thứ gì đó và hành động phù hợp hiện ra khoảng 8 giây dưới dạng các nút nhỏ ở góc trên bên trái, cạnh bong bóng của DAI, ví dụ \"Đã sao chép mã vận đơn — Theo dõi · Để sau\". Bấm một nút, hoặc nhấn Mod+Alt+V cho nút đầu tiên; nó không bao giờ chiếm bàn phím. Những gì nó nhận ra: mã vận đơn (UPS, FedEx, DHL, La Poste, Colissimo, Chronopost: Theo dõi), địa chỉ (Chỉ đường, Xem trên bản đồ), ngày giờ như \"3 giờ chiều ngày mai\" hay \"next Tuesday 3pm\" (Thêm vào lịch: trình soạn của Lịch mở ra đã điền sẵn, bạn lưu; giờ ghi theo múi giờ khác, như \"Nov 4 at 9:00 PM ET\", \"15:00 UTC\" hay \"3pm Pacific Time\", được đổi sang giờ địa phương của bạn, và nút hiện cả hai), văn bản bằng ngôn ngữ khác (Dịch), lỗi hoặc stack trace (Giải thích, Sửa), liên kết (Tóm tắt trang, Mở), số điện thoại (Gọi hoặc Nhắn tin từ điện thoại, qua KDE Connect), địa chỉ e-mail (Viết cho…), văn bản dài (Tóm tắt, Viết lại), code (Giải thích) và số tiền (Quy đổi). Việc nhận dạng diễn ra trên máy này, bằng code đơn giản; chỉ các hành động AI (✦) mới gửi văn bản cho DAI (Claude), thông tin riêng tư được che, và DAI trả lời trong bong bóng của nó. Không bao giờ từ trình quản lý mật khẩu, không bao giờ mật khẩu, mã dùng một lần, khóa hay số thẻ. Im lặng khi Không làm phiền, khi họp và trước ứng dụng toàn màn hình: lịch sử bộ nhớ tạm (Mod+Q) vẫn có hành động đó. Loại bạn bỏ qua 5 lần liên tiếp sẽ không được đề xuất nữa, và thứ bạn dùng được đưa lên trước. Cài đặt > Tự chủ động > Bộ nhớ tạm thông minh: công tắc, một công tắc cho mỗi loại, và Đề xuất lại.";
    };
    findAnything = {
      en = "To find something you saw or kept without knowing where (\"that speech PDF I downloaded Monday\", \"the link Alex sent about dinner\", \"what did I ask DAI yesterday\"), Find it: type ~ in the launcher (Mod+D) and then your words. It searches, on this computer and without any AI model, your recent files (Downloads, Documents, Desktop and your screenshots: their names, and the text of small text files and PDFs), the pages and bookmarks of Zen, the clipboard history, past notifications (messages and the links in them) and your past conversations with DAI. Time words narrow it: today, yesterday, Monday, last week, 3 days ago, this month (also in French, German and Vietnamese). Enter opens what was found (a file with its app, a link in the browser, a conversation in the side panel); its buttons copy it or show the file in its folder. Or just ask DAI \"find…\", \"where is…\": it uses the same search. Secrets (codes, keys, password managers, banks), hidden folders and the sites agents may not use are never shown. The prefix is in Settings > Services > Search > Prefixes; nothing is searched while AI features are off.";
      fr = "Pour retrouver quelque chose vu ou gardé sans savoir où (« le PDF du discours téléchargé lundi », « le lien qu'Alex a envoyé pour le dîner », « ce que j'ai demandé à DAI hier »), Retrouver : tapez ~ dans le lanceur (Mod+D) puis vos mots. La recherche se fait sur cet ordinateur, sans modèle d'IA, dans vos fichiers récents (Téléchargements, Documents, Bureau et vos captures d'écran : leurs noms, et le texte des petits fichiers texte et des PDF), les pages et favoris de Zen, l'historique du presse-papiers, les notifications passées (messages et leurs liens) et vos conversations passées avec DAI. Les mots de temps la restreignent : aujourd'hui, hier, lundi, la semaine dernière, il y a 3 jours, ce mois-ci (aussi en anglais, allemand et vietnamien). Entrée ouvre ce qui est trouvé (un fichier avec son application, un lien dans le navigateur, une conversation dans le panneau latéral) ; ses boutons le copient ou montrent le fichier dans son dossier. Ou demandez simplement à DAI « retrouve… », « où est… » : il utilise la même recherche. Les secrets (codes, clés, gestionnaires de mots de passe, banques), les dossiers cachés et les sites interdits aux agents ne sont jamais montrés. Le préfixe se règle dans Paramètres > Services > Recherche > Préfixes ; rien n'est cherché quand les fonctions d'IA sont désactivées.";
      de = "Um etwas wiederzufinden, das du gesehen oder behalten hast, ohne zu wissen wo („das Rede-PDF, das ich Montag heruntergeladen habe“, „der Link, den Alex wegen des Abendessens geschickt hat“, „was ich DAI gestern gefragt habe“): Wiederfinden – tippe ~ im Starter (Mod+D) und dann deine Worte. Gesucht wird auf diesem Rechner, ohne KI-Modell, in deinen neuen Dateien (Downloads, Dokumente, Schreibtisch und Bildschirmfotos: ihre Namen und der Text kleiner Textdateien und PDFs), den Seiten und Lesezeichen von Zen, dem Verlauf der Zwischenablage, früheren Benachrichtigungen (Nachrichten und ihre Links) und deinen früheren Gesprächen mit DAI. Zeitwörter grenzen ein: heute, gestern, Montag, letzte Woche, vor 3 Tagen, diesen Monat (auch auf Englisch, Französisch und Vietnamesisch). Enter öffnet das Gefundene (eine Datei mit ihrer App, einen Link im Browser, ein Gespräch in der Seitenleiste); seine Knöpfe kopieren es oder zeigen die Datei in ihrem Ordner. Oder frag DAI einfach „finde…“, „wo ist…“: DAI nutzt dieselbe Suche. Geheimnisse (Codes, Schlüssel, Passwortmanager, Banken), versteckte Ordner und für Agenten gesperrte Seiten werden nie gezeigt. Das Präfix steht unter Einstellungen > Dienste > Suche > Präfixe; bei ausgeschalteten KI-Funktionen wird nichts gesucht.";
      vi = "Để tìm lại thứ bạn đã thấy hay đã giữ mà không nhớ ở đâu (\"tệp PDF bài phát biểu tôi tải về hôm thứ hai\", \"đường dẫn Alex gửi về bữa tối\", \"hôm qua tôi đã hỏi DAI gì\"), Tìm lại: gõ ~ trong trình khởi chạy (Mod+D) rồi gõ lời của bạn. Việc tìm diễn ra trên máy này, không dùng mô hình AI nào, trong các tệp gần đây (Tải về, Tài liệu, Màn hình nền và ảnh chụp màn hình: tên tệp, và chữ trong các tệp văn bản nhỏ và PDF), các trang và dấu trang của Zen, lịch sử bộ nhớ tạm, các thông báo cũ (tin nhắn và đường dẫn trong đó) và các cuộc trò chuyện cũ với DAI. Từ chỉ thời gian thu hẹp kết quả: hôm nay, hôm qua, thứ hai, tuần trước, 3 ngày trước, tháng này (cả tiếng Anh, Pháp và Đức). Enter mở thứ tìm được (tệp bằng ứng dụng của nó, đường dẫn trong trình duyệt, cuộc trò chuyện trong bảng bên); các nút của nó sao chép hoặc mở thư mục chứa tệp. Hoặc chỉ cần hỏi DAI \"tìm…\", \"… ở đâu\": nó dùng cùng cách tìm này. Bí mật (mã, khóa, trình quản lý mật khẩu, ngân hàng), thư mục ẩn và các trang cấm tác nhân không bao giờ hiện ra. Tiền tố nằm trong Cài đặt > Dịch vụ > Tìm kiếm > Tiền tố; không tìm gì khi các tính năng AI bị tắt.";
    };
    readDocument = {
      en = "DAI can read and summarize documents: PDFs of any size (scanned ones through OCR, in the languages set in Settings > Assistant > Desktop control > What agents see), Word, OpenDocument, PowerPoint, EPUB and text files in your home. Ask \"summarize this PDF\" with its path, or click Summarize it on the bubble when a document lands in Downloads. Long documents are read 30 pages at a time (10 scanned pages), DAI asks for the rest; files in hidden folders or named like keys or passwords are refused.";
      fr = "DAI sait lire et résumer des documents : des PDF de toute taille (les scannés par OCR, dans les langues réglées dans Paramètres > Assistant > Desktop control > What agents see), Word, OpenDocument, PowerPoint, EPUB et fichiers texte de votre dossier personnel. Demandez « résume ce PDF » avec son chemin, ou cliquez sur Summarize it dans la bulle quand un document arrive dans Téléchargements. Les longs documents se lisent 30 pages à la fois (10 pages scannées), DAI demande la suite ; les fichiers des dossiers cachés ou nommés comme des clés ou des mots de passe sont refusés.";
      de = "DAI kann Dokumente lesen und zusammenfassen: PDFs jeder Größe (gescannte per OCR, in den Sprachen aus Einstellungen > Assistent > Desktop control > What agents see), Word, OpenDocument, PowerPoint, EPUB und Textdateien in deinem Home-Ordner. Frag „fasse dieses PDF zusammen“ mit seinem Pfad, oder klick in der Blase auf Summarize it, wenn ein Dokument in Downloads landet. Lange Dokumente werden 30 Seiten auf einmal gelesen (10 gescannte Seiten), DAI holt den Rest; Dateien in versteckten Ordnern oder mit Namen wie Schlüssel oder Passwörter werden abgelehnt.";
      vi = "DAI có thể đọc và tóm tắt tài liệu: PDF mọi kích cỡ (bản quét qua OCR, theo các ngôn ngữ đặt ở Cài đặt > Trợ lý > Desktop control > What agents see), Word, OpenDocument, PowerPoint, EPUB và tệp văn bản trong thư mục nhà. Hãy hỏi \"tóm tắt tệp PDF này\" kèm đường dẫn, hoặc bấm Summarize it trên bong bóng khi một tài liệu vừa tải về Downloads. Tài liệu dài được đọc 30 trang mỗi lần (10 trang quét), DAI sẽ đọc tiếp phần còn lại; tệp trong thư mục ẩn hoặc có tên như khóa hay mật khẩu bị từ chối.";
    };
    daiEfficiency = {
      en = "Why DAI answers fast and uses few tokens: its prompt carries only a short summary of this machine (host, shell, enabled modules, key bindings). When you ask how something works on this computer, the matching part of the machine's reference (how-tos, packages, Neovim keymaps) is sent with your message, so it answers at once; anything else it looks up with its machine_help tool. The desktop tools used most are ready up front; the others and your connectors' are loaded when a request needs them. It is just as capable: what it knows is sent when it matters, not with every message. What it remembers (its notes about the desktop and what it knows about you) comes once, with a conversation's first message. Each claude.ai connector costs tokens in every message, used or not: turn off the ones DAI doesn't need in Settings > Assistant, under Use your claude.ai connectors.";
      fr = "Pourquoi DAI répond vite et consomme peu de jetons : son prompt ne contient qu'un court résumé de cette machine (hôte, shell, modules activés, raccourcis). Quand vous demandez comment faire quelque chose sur cet ordinateur, la partie correspondante de la référence de la machine (procédures, paquets, raccourcis Neovim) est envoyée avec votre message, il répond donc tout de suite ; le reste, il le cherche avec son outil machine_help. Les outils du bureau les plus utilisés sont prêts d'emblée ; les autres et ceux de vos connecteurs sont chargés quand une demande en a besoin. Il n'en est pas moins capable : ce qu'il sait est envoyé quand c'est utile, pas avec chaque message. Ce dont il se souvient (ses notes sur le bureau et ce qu'il sait de vous) arrive une fois, avec le premier message d'une conversation. Chaque connecteur claude.ai coûte des jetons à chaque message, utilisé ou non : désactivez ceux dont DAI n'a pas besoin dans Paramètres > Assistant, sous Use your claude.ai connectors.";
      de = "Warum DAI schnell antwortet und wenig Tokens braucht: Sein Prompt enthält nur eine kurze Zusammenfassung dieses Rechners (Host, Shell, aktivierte Module, Tastenkürzel). Fragst du, wie etwas auf diesem Computer geht, wird der passende Teil der Referenz des Rechners (Anleitungen, Pakete, Neovim-Tastenbelegungen) mit deiner Nachricht geschickt, also antwortet es sofort; alles andere schlägt es mit seinem Werkzeug machine_help nach. Die meistgenutzten Desktop-Werkzeuge sind sofort bereit; die anderen und die deiner Konnektoren werden geladen, wenn eine Anfrage sie braucht. Es kann genauso viel: Was es weiß, wird geschickt, wenn es zählt, nicht mit jeder Nachricht. Woran es sich erinnert (seine Notizen zum Desktop und was es über dich weiß), kommt einmal, mit der ersten Nachricht einer Unterhaltung. Jeder claude.ai-Konnektor kostet Tokens in jeder Nachricht, ob benutzt oder nicht: Schalte unter Einstellungen > Assistent, bei Use your claude.ai connectors, die aus, die DAI nicht braucht.";
      vi = "Vì sao DAI trả lời nhanh và tốn ít token: lời nhắc của nó chỉ chứa một bản tóm tắt ngắn về máy này (máy chủ, shell, các module đang bật, phím tắt). Khi bạn hỏi cách làm gì đó trên máy tính này, phần tương ứng trong tài liệu tham khảo của máy (hướng dẫn, gói, phím Neovim) được gửi kèm tin nhắn, nên nó trả lời ngay; phần còn lại nó tra bằng công cụ machine_help. Các công cụ màn hình dùng nhiều nhất có sẵn ngay; các công cụ khác và của các connector được tải khi yêu cầu cần đến. Nó vẫn thông minh như cũ: những gì nó biết được gửi khi cần, không phải với mọi tin nhắn. Những gì nó ghi nhớ (ghi chú của nó về màn hình và những điều nó biết về bạn) được gửi một lần, cùng tin nhắn đầu tiên của cuộc trò chuyện. Mỗi connector claude.ai tốn token ở mọi tin nhắn, dù có dùng hay không: hãy tắt những cái DAI không cần trong Cài đặt > Trợ lý, dưới Use your claude.ai connectors.";
    };
    claudePanel = {
      en = "To use DAI in the AI chat (left sidebar), with your own Claude account and no API key: install Claude Code and log in once (run claude in a terminal), then pick DAI with /model dai or the button in Settings > Assistant > DAI in the side panel, where you also choose the model (Sonnet is faster) whether it may search the web, and which folders it may read (none by default: it reads none of your files unless you list a folder, or attach a file to a message). It can see and drive the desktop; it runs no commands and edits no files unless you turn on Command line there: it then runs commands as you (never in your terminal windows), only in the folders you allow (a sandbox; turn off Only in the allowed folders for full access), and asks in the chat before anything that changes the system or your files.";
      fr = "Pour utiliser DAI dans le chat IA (panneau de gauche), avec votre propre compte Claude et sans clé API : installez Claude Code et connectez-vous une fois (lancez claude dans un terminal), puis choisissez DAI avec /model dai ou le bouton dans Paramètres > Assistant > DAI dans le panneau latéral, où vous choisissez aussi le modèle (Sonnet est plus rapide) s'il peut chercher sur le web, et les dossiers qu'il peut lire (aucun par défaut : il ne lit aucun de vos fichiers sauf dans un dossier que vous ajoutez, ou un fichier joint à un message). Il peut voir et piloter le bureau ; il ne lance aucune commande et ne modifie aucun fichier, sauf si vous y activez Ligne de commande : il lance alors des commandes en votre nom (jamais dans vos fenêtres de terminal), seulement dans les dossiers autorisés (un bac à sable ; désactivez Seulement dans les dossiers autorisés pour un accès complet), et demande dans le chat avant tout ce qui modifie le système ou vos fichiers.";
      de = "Um DAI im KI-Chat (linke Seitenleiste) mit deinem eigenen Claude-Konto und ohne API-Schlüssel zu nutzen: Installiere Claude Code und melde dich einmal an (claude in einem Terminal starten), dann wähle DAI mit /model dai oder dem Knopf unter Einstellungen > Assistent > DAI in der Seitenleiste, wo du auch das Modell (Sonnet ist schneller) die Websuche und die Ordner festlegst, die DAI lesen darf (standardmäßig keine: es liest keine deiner Dateien, außer in Ordnern, die du einträgst, oder eine an eine Nachricht angehängte Datei). DAI kann den Desktop sehen und steuern; es führt keine Befehle aus und bearbeitet keine Dateien, außer du schaltest dort Kommandozeile ein: Dann führt es Befehle als du aus (nie in deinen Terminalfenstern), nur in den erlaubten Ordnern (eine Sandbox; schalte Nur in den erlaubten Ordnern aus für vollen Zugriff), und fragt im Chat, bevor es etwas am System oder an deinen Dateien ändert.";
      vi = "Để dùng DAI trong chat AI (thanh bên trái), với tài khoản Claude của bạn và không cần khóa API: cài Claude Code và đăng nhập một lần (chạy claude trong terminal), rồi chọn DAI bằng /model dai hoặc nút trong Cài đặt > Trợ lý > DAI trong bảng bên, nơi bạn cũng chọn mô hình (Sonnet nhanh hơn) có cho phép tìm kiếm web không, và những thư mục nó được đọc (mặc định không có: nó không đọc tệp nào của bạn, trừ trong thư mục bạn thêm vào hoặc tệp bạn đính kèm vào tin nhắn). Nó có thể xem và điều khiển màn hình; nó không chạy lệnh hay sửa tệp nào, trừ khi bạn bật Dòng lệnh ở đó: khi đó nó chạy lệnh với quyền của bạn (không bao giờ trong cửa sổ terminal của bạn), chỉ trong các thư mục được phép (một sandbox; tắt Chỉ trong thư mục được phép để có toàn quyền), và hỏi trong chat trước mọi việc thay đổi hệ thống hoặc tệp của bạn.";
    };
    assistantName = {
      en = "The desktop assistant is called DAI: it answers in its speech bubble (Mod+C), in the side panel (Settings > Assistant > DAI in the side panel) and speaks first in the \"From DAI\" tab. DAI runs on Anthropic's Claude through Claude Code, on your own Claude account; its notifications come as \"DAI\" (older ones as \"Claude\", its former name).";
      fr = "L'assistant du bureau s'appelle DAI : il répond dans sa bulle (Mod+C), dans le panneau latéral (Paramètres > Assistant > DAI dans le panneau latéral) et prend la parole dans l'onglet « From DAI ». DAI fonctionne avec Claude d'Anthropic via Claude Code, sur votre propre compte Claude ; ses notifications arrivent sous le nom « DAI » (les anciennes sous « Claude », son ancien nom).";
      de = "Der Desktop-Assistent heißt DAI: Er antwortet in seiner Sprechblase (Mod+C), in der Seitenleiste (Einstellungen > Assistent > DAI in der Seitenleiste) und spricht zuerst im Tab „From DAI“. DAI läuft mit Anthropics Claude über Claude Code, auf deinem eigenen Claude-Konto; seine Benachrichtigungen kommen als „DAI“ (ältere als „Claude“, sein früherer Name).";
      vi = "Trợ lý màn hình tên là DAI: nó trả lời trong bong bóng thoại (Mod+C), trong bảng bên (Cài đặt > Trợ lý > DAI trong bảng bên) và chủ động lên tiếng trong thẻ \"From DAI\". DAI chạy trên Claude của Anthropic qua Claude Code, bằng tài khoản Claude của bạn; thông báo của nó mang tên \"DAI\" (thông báo cũ mang tên \"Claude\", tên cũ của nó).";
    };
    projectContexts = {
      en = "How projects work (whole contexts to come back to): a project keeps its window layout, the Zen tabs of its window, Do Not Disturb on or off while it is open and a focus timer. Save one from Settings > Window layouts > Projects (type a name, Save: the desktop as it is now), or tell DAI \"save this as the hackathon project\". Say \"work on the hackathon\" (or pick it with # in the launcher) and it comes back as you left it in one go: the windows where they were (apps not open started), its tabs that aren't open, DND and its timer. Say \"pause the hackathon\" and it is saved as it is now, then its pause rule: leave it all open or close its tabs, and DND and the timer go back as they were. Each project's DND, timer and pause rule are set with one click in Settings > Window layouts > Projects.";
      fr = "Comment marchent les projets (des contextes entiers à retrouver) : un projet garde sa disposition de fenêtres, les onglets Zen de sa fenêtre, Ne pas déranger activé ou non pendant qu'il est ouvert et un minuteur de concentration. Enregistrez-en un dans Paramètres > Dispositions des fenêtres > Projets (un nom, Enregistrer : le bureau tel qu'il est), ou dites à DAI « enregistre ça comme projet hackathon ». Dites « travaille sur le hackathon » (ou choisissez-le avec # dans le lanceur) et il revient comme vous l'avez laissé, d'un coup : fenêtres à leur place (applications fermées relancées), ses onglets qui ne sont pas ouverts, Ne pas déranger et son minuteur. Dites « mets le hackathon en pause » et il est enregistré tel quel, puis sa règle de pause : tout laisser ouvert ou fermer ses onglets, et Ne pas déranger et le minuteur reviennent comme avant. Ne pas déranger, le minuteur et la règle de pause de chaque projet se règlent d'un clic dans Paramètres > Dispositions des fenêtres > Projets.";
      de = "Wie Projekte funktionieren (ganze Kontexte zum Zurückkehren): Ein Projekt merkt sich seine Fensteranordnung, die Zen-Tabs seines Fensters, ob Nicht stören an oder aus ist, solange es offen ist, und einen Fokus-Timer. Speichere eines unter Einstellungen > Fensteranordnungen > Projekte (ein Name, Speichern: der Desktop, wie er jetzt ist), oder sag DAI „speicher das als Projekt Hackathon“. Sag „arbeite am Hackathon“ (oder wähle es mit # im Starter) und es kommt in einem Zug zurück, wie du es verlassen hast: die Fenster an ihrem Platz (nicht offene Apps gestartet), seine Tabs, die nicht offen sind, Nicht stören und sein Timer. Sag „pausiere den Hackathon“ und es wird so gespeichert, wie es ist, dann gilt seine Pausenregel: alles offen lassen oder seine Tabs schließen, und Nicht stören und der Timer kommen wie vorher zurück. Nicht stören, Timer und Pausenregel jedes Projekts stellst du mit einem Klick unter Einstellungen > Fensteranordnungen > Projekte ein.";
      vi = "Dự án hoạt động thế nào (cả một bối cảnh để quay lại): một dự án nhớ bố cục cửa sổ, các thẻ Zen trong cửa sổ của nó, bật hay tắt Không làm phiền khi đang mở và một bộ hẹn giờ tập trung. Lưu một dự án trong Cài đặt > Bố cục cửa sổ > Dự án (đặt tên, Lưu: màn hình như hiện tại), hoặc nói với DAI \"lưu cái này thành dự án hackathon\". Nói \"làm việc với hackathon\" (hoặc chọn nó bằng # trong trình khởi chạy) và nó trở lại như lúc bạn rời đi, chỉ một lần: cửa sổ về đúng chỗ (ứng dụng chưa mở được khởi động), các thẻ chưa mở, Không làm phiền và bộ hẹn giờ. Nói \"tạm dừng hackathon\" thì nó được lưu như hiện tại, rồi theo quy tắc tạm dừng: để nguyên hoặc đóng các thẻ, và Không làm phiền với bộ hẹn giờ trở lại như trước. Không làm phiền, bộ hẹn giờ và quy tắc tạm dừng của từng dự án chỉnh bằng một cú bấm trong Cài đặt > Bố cục cửa sổ > Dự án.";
    };
    budgetQuestions = {
      en = "Money questions: with Actual Budget running (started from the launcher, so it goes through nixbook's bridge) and your budget open, ask DAI \"how much did I spend on food this month?\", \"what's left in groceries?\", \"what did I spend at Carrefour since September?\" or \"what's on my checking account?\". DAI reads Actual through its own client, not its window, and changes it the same way, never with the mouse or keyboard: \"I spent 12.50 at the bakery\" adds a transaction, \"put that in restaurants\" changes one, \"budget 450 for groceries this month\" or \"move 50 from rent to restaurants\" sets the budget, and it can do anything else Actual can: transfers and split transactions, schedules (\"add Netflix 13.49 every month on the 15th\", skip or post the next one), rules, payees, accounts, categories and groups, carryover and holding money for next month, sync and bank sync. Deleting, closing an account or merging payees asks you first in a notification. A name it isn't sure of is asked back with the choices. It never loads, closes, deletes, imports or downloads a budget file. A category is found by the name you use (food finds the Food group, grocery the Groceries category). Payees go through the privacy mask like everything sent to the model. If Actual isn't open, DAI says how to open it.";
      fr = "Questions d'argent : avec Actual Budget ouvert (lancé depuis le lanceur, pour qu'il passe par le pont de nixbook) et votre budget ouvert, demandez à DAI « combien j'ai dépensé en nourriture ce mois-ci ? », « qu'est-ce qui reste dans les courses ? », « combien j'ai dépensé chez Carrefour depuis septembre ? » ou « qu'est-ce qu'il y a sur mon compte courant ? ». DAI lit Actual par son propre client, pas sa fenêtre, et le modifie de la même façon, jamais à la souris ni au clavier : « j'ai dépensé 12,50 à la boulangerie » ajoute une transaction, « mets-la dans restaurants » en modifie une, « budget de 450 pour les courses ce mois-ci » ou « déplace 50 du loyer vers les restaurants » règle le budget, et il peut faire tout le reste de ce que fait Actual : virements et transactions ventilées, échéances (« ajoute Netflix 13,49 tous les mois le 15 », sauter ou passer la prochaine), règles, bénéficiaires, comptes, catégories et groupes, report et mise de côté pour le mois suivant, synchronisation et synchro bancaire. Supprimer, clôturer un compte ou fusionner des bénéficiaires vous est d'abord demandé par une notification. Un nom dont il n'est pas sûr vous est redemandé avec les choix. Il ne charge, ne ferme, ne supprime, n'importe ni ne télécharge jamais un fichier de budget. Une catégorie est trouvée par le nom que vous employez (food trouve le groupe Food, grocery la catégorie Groceries). Les bénéficiaires passent par le masque de confidentialité comme tout ce qui est envoyé au modèle. Si Actual n'est pas ouvert, DAI dit comment l'ouvrir.";
      de = "Geldfragen: Wenn Actual Budget läuft (aus dem Starter geöffnet, damit es über nixbooks Brücke geht) und dein Budget offen ist, frage DAI „wie viel habe ich diesen Monat für Essen ausgegeben?“, „was ist bei Lebensmitteln noch übrig?“, „was habe ich seit September bei Carrefour ausgegeben?“ oder „was ist auf meinem Girokonto?“. DAI liest Actual über dessen eigenen Client, nicht über sein Fenster, und ändert es auf dieselbe Weise, nie mit Maus oder Tastatur: „ich habe 12,50 beim Bäcker ausgegeben“ fügt eine Buchung hinzu, „leg das unter Restaurants“ ändert eine, „450 für Lebensmittel diesen Monat“ oder „schieb 50 von Miete zu Restaurants“ setzt das Budget, und es kann alles andere, was Actual kann: Umbuchungen und aufgeteilte Buchungen, Zeitpläne („füge Netflix 13,49 jeden Monat am 15. hinzu“, die nächste überspringen oder jetzt buchen), Regeln, Zahlungsempfänger, Konten, Kategorien und Gruppen, Übertrag und Zurückhalten für den nächsten Monat, Synchronisierung und Banksynchronisierung. Löschen, ein Konto schließen oder Zahlungsempfänger zusammenführen wird vorher per Benachrichtigung erfragt. Einen Namen, bei dem es unsicher ist, fragt es mit den Möglichkeiten nach. Es lädt, schließt, löscht, importiert oder lädt nie eine Budgetdatei herunter. Eine Kategorie wird über den Namen gefunden, den du benutzt (food findet die Gruppe Food, grocery die Kategorie Groceries). Zahlungsempfänger gehen wie alles, was an das Modell geht, durch die Datenschutzmaske. Ist Actual nicht offen, sagt DAI, wie man es öffnet.";
      vi = "Câu hỏi về tiền: khi Actual Budget đang chạy (mở từ trình khởi chạy để đi qua cầu nối của nixbook) và ngân sách của bạn đang mở, hãy hỏi DAI \"tháng này tôi đã chi bao nhiêu cho ăn uống?\", \"mục đi chợ còn lại bao nhiêu?\", \"từ tháng chín tôi đã chi bao nhiêu ở Carrefour?\" hoặc \"tài khoản thanh toán của tôi còn bao nhiêu?\". DAI đọc Actual qua chính client của nó, không qua cửa sổ, và sửa nó cũng theo cách đó, không bao giờ bằng chuột hay bàn phím: \"tôi vừa tiêu 12,50 ở tiệm bánh\" thêm một giao dịch, \"chuyển nó sang nhà hàng\" sửa một giao dịch, \"ngân sách 450 cho đi chợ tháng này\" hoặc \"chuyển 50 từ tiền nhà sang nhà hàng\" đặt ngân sách, và nó làm được mọi việc khác Actual làm: chuyển khoản và giao dịch chia nhỏ, lịch thanh toán (\"thêm Netflix 13,49 mỗi tháng vào ngày 15\", bỏ qua hoặc ghi ngay lần tới), quy tắc, người nhận tiền, tài khoản, danh mục và nhóm, chuyển dư và giữ tiền cho tháng sau, đồng bộ và đồng bộ ngân hàng. Xóa, đóng tài khoản hay gộp người nhận tiền thì nó hỏi bạn trước bằng một thông báo. Tên nào nó không chắc, nó hỏi lại kèm các lựa chọn. Nó không bao giờ mở, đóng, xóa, nhập hay tải về một tệp ngân sách. Một danh mục được tìm theo tên bạn dùng (food tìm nhóm Food, grocery tìm danh mục Groceries). Người nhận tiền đi qua mặt nạ riêng tư như mọi thứ gửi tới mô hình. Nếu Actual chưa mở, DAI sẽ nói cách mở nó.";
    };
    zenWebsites = {
      en = "Websites in the theme's colours: turn on Settings > Appearance > Color generation > Apps > Websites (Zen). Every page you open in Zen then takes the theme's surface, text and accent colours (a dark theme makes pages dark, a light one light), through Dark Reader's engine in nixbook's Zen extension; a new wallpaper or theme reaches open pages at once. Private windows are left alone, and sites with their own dark mode may look different. Zen's own window follows the theme with the Zen Browser switch (it reads it when it starts). Turn the switch off to get pages as their sites draw them.";
      fr = "Les sites web aux couleurs du thème : activez Réglages > Apparence > Génération des couleurs > Apps > Sites web (Zen). Chaque page ouverte dans Zen prend alors la surface, le texte et l'accent du thème (un thème sombre rend les pages sombres, un clair claires), grâce au moteur de Dark Reader dans l'extension Zen de nixbook ; un nouveau fond d'écran ou thème atteint aussitôt les pages ouvertes. Les fenêtres privées ne sont pas touchées, et les sites qui ont leur propre mode sombre peuvent rendre différemment. La fenêtre de Zen elle-même suit le thème avec l'interrupteur Zen Browser (lu au démarrage). Désactivez l'interrupteur pour retrouver les pages telles que leurs sites les dessinent.";
      de = "Webseiten in den Farben des Themas: schalte Einstellungen > Erscheinungsbild > Farbgenerierung > Apps > Websites (Zen) ein. Jede in Zen geöffnete Seite übernimmt dann Fläche, Text und Akzent des Themas (ein dunkles Thema macht Seiten dunkel, ein helles hell), über Dark Readers Engine in nixbooks Zen-Erweiterung; ein neues Hintergrundbild oder Thema erreicht offene Seiten sofort. Private Fenster bleiben unberührt, und Seiten mit eigenem Dunkelmodus können anders aussehen. Zens eigenes Fenster folgt dem Thema über den Schalter Zen Browser (beim Start gelesen). Schalte ihn aus, um Seiten so zu sehen, wie sie gestaltet sind.";
      vi = "Trang web theo màu chủ đề: bật Cài đặt > Giao diện > Tạo màu > Ứng dụng > Websites (Zen). Mọi trang mở trong Zen sẽ dùng màu nền, chữ và màu nhấn của chủ đề (chủ đề tối làm trang tối, chủ đề sáng làm trang sáng), nhờ bộ máy của Dark Reader trong tiện ích Zen của nixbook; hình nền hoặc chủ đề mới áp dụng ngay cho các trang đang mở. Cửa sổ riêng tư không bị đổi, và trang có chế độ tối riêng có thể trông khác. Cửa sổ của chính Zen theo chủ đề qua công tắc Zen Browser (đọc khi khởi động). Tắt công tắc để xem trang đúng như trang web vẽ.";
    };
    gmailMail = {
      en = "Mail: DAI reads and sorts your Gmail through Gmail's own API, never by clicking. Connect your Google account in the Accounts window (Settings > Apps & accounts; if it was connected before mail was added, connect it again and allow Gmail; the Gmail API must be enabled in your Google Cloud project). Then ask \"what's new in my mail?\", \"find the invoice Bob sent last week\", \"archive the newsletters\", \"label these Travel\", \"draft a reply to Ana saying yes\" or \"make a filter that skips the inbox for news@shop.com\": every Google account connected is searched, merged. Sending, sending a draft, moving to the trash or spam, deleting a label and any change to Gmail's filters ask you first in a notification (Always allow is offered for sending to one address); filters that forward mail are never made. Reading and sorting your mail happens in Meru, Gmail's desktop app: DAI can open a conversation there (\"show it to me\") or read the one you have open (\"what does this mail say?\"). Mail links (mailto:) open in Meru too. In Settings > Appearance > Color generation > Apps, \"Gmail (Meru)\" puts Gmail in the theme's colours, live, in every account's page.";
      fr = "Le courrier : DAI lit et range votre Gmail par l'API de Gmail elle-même, jamais en cliquant. Connectez votre compte Google dans la fenêtre Comptes (Réglages > Apps et comptes ; s'il était connecté avant l'ajout du courrier, reconnectez-le et autorisez Gmail ; l'API Gmail doit être activée dans votre projet Google Cloud). Demandez ensuite « quoi de neuf dans mes mails ? », « trouve la facture que Bob a envoyée la semaine dernière », « archive les newsletters », « étiquette-les Voyage », « prépare une réponse à Ana pour dire oui » ou « crée un filtre qui sort news@shop.com de la boîte de réception » : tous les comptes Google connectés sont cherchés ensemble. Envoyer, envoyer un brouillon, mettre à la corbeille ou en spam, supprimer un libellé et tout changement des filtres de Gmail vous sont demandés d'abord dans une notification (« Toujours autoriser » est proposé pour l'envoi à une adresse) ; un filtre qui transfère le courrier n'est jamais créé. Vous lisez et triez vos mails dans Meru, l'application de bureau de Gmail : DAI peut y ouvrir une conversation (« montre-la-moi ») ou lire celle que vous avez ouverte (« que dit ce mail ? »). Les liens mailto: s'ouvrent aussi dans Meru. Dans Réglages > Apparence > Génération des couleurs > Apps, « Gmail (Meru) » met Gmail aux couleurs du thème, en direct, dans la page de chaque compte.";
      de = "E-Mail: DAI liest und sortiert dein Gmail über Gmails eigene API, nie durch Klicken. Verbinde dein Google-Konto im Konten-Fenster (Einstellungen > Apps & Konten; war es schon vor der E-Mail verbunden, verbinde es neu und erlaube Gmail; die Gmail API muss in deinem Google-Cloud-Projekt aktiviert sein). Dann frag „was gibt's Neues in meiner Post?“, „finde die Rechnung, die Bob letzte Woche geschickt hat“, „archiviere die Newsletter“, „beschrifte die mit Reisen“, „entwirf eine Antwort an Ana, dass ich zusage“ oder „mach einen Filter, der news@shop.com am Posteingang vorbeileitet“: alle verbundenen Google-Konten werden zusammen durchsucht. Senden, einen Entwurf senden, in den Papierkorb oder Spam verschieben, ein Label löschen und jede Änderung an Gmails Filtern fragt dich zuerst in einer Benachrichtigung („Immer erlauben“ gibt es für das Senden an eine Adresse); Filter, die E-Mails weiterleiten, werden nie angelegt. Lesen und sortieren tust du in Meru, Gmails Desktop-App: DAI kann dort eine Unterhaltung öffnen („zeig sie mir“) oder die geöffnete lesen („was steht in dieser Mail?“). mailto:-Links öffnen sich auch in Meru. Unter Einstellungen > Erscheinungsbild > Farbgenerierung > Apps färbt „Gmail (Meru)“ Gmail live in den Farben des Themas, in der Seite jedes Kontos.";
      vi = "Thư: DAI đọc và sắp xếp Gmail của bạn qua chính API của Gmail, không bao giờ bằng cách bấm chuột. Kết nối tài khoản Google trong cửa sổ Tài khoản (Cài đặt > Ứng dụng & tài khoản; nếu tài khoản đã kết nối trước khi có thư, hãy kết nối lại và cho phép Gmail; Gmail API phải được bật trong dự án Google Cloud của bạn). Rồi hỏi \"thư của tôi có gì mới?\", \"tìm hóa đơn Bob gửi tuần trước\", \"lưu trữ các bản tin\", \"gắn nhãn Du lịch cho chúng\", \"soạn thư trả lời Ana là đồng ý\" hoặc \"tạo bộ lọc để thư của news@shop.com không vào hộp thư đến\": mọi tài khoản Google đã kết nối đều được tìm cùng lúc. Gửi thư, gửi bản nháp, chuyển vào thùng rác hoặc thư rác, xóa nhãn và mọi thay đổi bộ lọc của Gmail đều hỏi bạn trước bằng một thông báo (có \"Luôn cho phép\" khi gửi đến một địa chỉ); bộ lọc chuyển tiếp thư thì không bao giờ được tạo. Bạn đọc và sắp xếp thư trong Meru, ứng dụng Gmail cho máy tính: DAI có thể mở một cuộc hội thoại ở đó (\"cho tôi xem\") hoặc đọc thư bạn đang mở (\"thư này nói gì?\"). Liên kết mailto: cũng mở trong Meru. Trong Cài đặt > Giao diện > Tạo màu > Ứng dụng, \"Gmail (Meru)\" đổi Gmail sang màu của chủ đề, trực tiếp, trong trang của mọi tài khoản.";
    };
    trustLadder = {
      en = "How DAI decides to ask before acting (the trust ladder): each kind of action (a tool, its action, the app it acts on, like closing a Firefox window or cancelling a Seerr request) is either asked about first (Allow / Always / No, in the side panel or the bubble), done and told after (a \"Did: …\" line), or done silently. Reading never asks. By default it asks before what deletes, sends, pays or cancels and tells after the rest. After three yeses in a row for the same kind it offers \"Stop asking before …?\". Always, beside Allow, never asks again for that kind, even for sending a message (those are then told after, never silent). Saying no puts a kind back to asking. Only you change a kind, in Settings > Privacy & trust > Trust (Ask, Tell after, Silent per kind); an agent never can. Turn the ladder off there too.";
      fr = "Comment DAI décide de demander avant d'agir (l'échelle de confiance) : chaque type d'action (un outil, son action, l'application visée, comme fermer une fenêtre de Firefox ou annuler une demande Seerr) est soit demandé d'abord (Autoriser / Toujours / Non, dans le panneau latéral ou la bulle), soit fait puis signalé (une ligne « Fait : … »), soit fait en silence. Lire ne demande jamais. Par défaut il demande avant ce qui supprime, envoie, paie ou annule, et signale le reste. Après trois oui de suite pour le même type, il propose « Ne plus demander avant … ? ». Toujours, à côté d'Autoriser, ne redemande plus jamais pour ce type, même pour envoyer un message (signalé après, jamais en silence). Un non le remet à demander. Vous seul changez un type, dans Paramètres > Confidentialité et confiance > Confiance (Demander, Signaler après, En silence) ; un agent ne le peut jamais. L'échelle se désactive au même endroit.";
      de = "Wie DAI entscheidet, vor dem Handeln zu fragen (die Vertrauensleiter): jede Art von Aktion (ein Werkzeug, seine Aktion, die App, etwa ein Firefox-Fenster schließen oder eine Seerr-Anfrage abbrechen) wird entweder vorher gefragt (Erlauben / Immer / Nein, im Seitenpanel oder in der Blase), erledigt und danach gemeldet (eine Zeile „Erledigt: …“) oder still erledigt. Lesen fragt nie. Standardmäßig fragt es vor Löschen, Senden, Bezahlen oder Abbrechen und meldet den Rest. Nach drei Ja hintereinander für dieselbe Art bietet es „Nicht mehr fragen vor …?“ an. Immer, neben Erlauben, fragt für diese Art nie wieder, auch beim Senden einer Nachricht (dann danach gemeldet, nie still). Ein Nein stellt es wieder auf Fragen. Nur du änderst eine Art, unter Einstellungen > Datenschutz & Vertrauen > Vertrauen (Fragen, Danach melden, Still); ein Agent kann es nie. Dort lässt sich die Leiter auch ausschalten.";
      vi = "Cách DAI quyết định có hỏi trước khi làm không (thang tin cậy): mỗi loại hành động (một công cụ, thao tác của nó, ứng dụng nó tác động, như đóng một cửa sổ Firefox hay hủy một yêu cầu Seerr) hoặc được hỏi trước (Cho phép / Luôn luôn / Không, trong bảng bên hoặc bong bóng), hoặc làm rồi báo sau (một dòng \"Đã làm: …\"), hoặc làm im lặng. Đọc thì không bao giờ hỏi. Mặc định nó hỏi trước khi xóa, gửi, thanh toán hay hủy, và báo sau phần còn lại. Sau ba lần đồng ý liền cho cùng một loại, nó đề nghị \"Thôi hỏi trước khi …?\". Luôn luôn, cạnh Cho phép, sẽ không bao giờ hỏi lại cho loại đó, kể cả gửi tin nhắn (khi đó báo sau, không bao giờ im lặng). Từ chối sẽ đưa nó về hỏi lại. Chỉ bạn thay đổi một loại, trong Cài đặt > Riêng tư & tin cậy > Tin cậy (Hỏi, Báo sau, Im lặng); tác nhân không bao giờ làm được. Tắt thang tin cậy cũng ở đó.";
    };
    desktopMemory = {
      en = "AI agents keep a memory of this desktop so repeated tasks go faster: notes they write (app shortcuts, where things are), recipes (steps that worked, run again in one call; a recipe that worked on three days becomes a macro), app names they learned and what gets used. A note gets stronger when the tasks it was given for go well and weaker when they fail; notes unused for months move to an archive, where agents find them again when needed; once a week a small model merges notes on the same app. Every agent receives the part about its task when it connects, as hints. Review, delete or clear it in Settings > Memory > Desktop memory, or with nixbook-desktop-mcp memory show.";
      fr = "Les agents IA gardent une mémoire de ce bureau pour aller plus vite sur les tâches répétées : des notes qu'ils écrivent (raccourcis d'applications, où sont les choses), des recettes (les étapes qui ont marché, relancées en un appel ; une recette qui a marché trois jours devient une macro), les noms d'applications appris et ce qui est utilisé. Une note se renforce quand les tâches pour lesquelles elle a servi réussissent et s'affaiblit quand elles échouent ; les notes inutilisées depuis des mois passent dans une archive, où les agents les retrouvent au besoin ; une fois par semaine un petit modèle fusionne les notes sur la même application. Chaque agent reçoit en se connectant la partie qui concerne sa tâche, comme des indications. Consultez-la, supprimez ou effacez-la dans Paramètres > Mémoire > Mémoire du bureau, ou avec nixbook-desktop-mcp memory show.";
      de = "KI-Agenten führen ein Gedächtnis dieses Desktops, damit wiederholte Aufgaben schneller gehen: Notizen, die sie schreiben (App-Tastenkürzel, wo Dinge sind), Rezepte (Schritte, die funktioniert haben, mit einem Aufruf wiederholt; ein Rezept, das an drei Tagen funktioniert hat, wird ein Makro), gelernte App-Namen und was genutzt wird. Eine Notiz wird stärker, wenn die Aufgaben, für die sie gegeben wurde, gelingen, und schwächer, wenn sie scheitern; monatelang ungenutzte Notizen wandern in ein Archiv, wo Agenten sie bei Bedarf wiederfinden; einmal pro Woche führt ein kleines Modell Notizen zur selben App zusammen. Jeder Agent bekommt beim Verbinden den Teil zu seiner Aufgabe als Hinweise. Ansehen, löschen oder leeren unter Einstellungen > Gedächtnis > Desktop-Gedächtnis oder mit nixbook-desktop-mcp memory show.";
      vi = "Các tác nhân AI giữ một bộ nhớ về màn hình này để các việc lặp lại nhanh hơn: ghi chú chúng viết (phím tắt ứng dụng, vị trí các thứ), công thức (các bước đã chạy được, chạy lại trong một lệnh; công thức chạy được trong ba ngày thành macro), tên ứng dụng đã học và những gì được dùng. Ghi chú mạnh lên khi các việc nó được dùng cho thành công và yếu đi khi thất bại; ghi chú không dùng nhiều tháng chuyển vào kho lưu trữ, nơi tác nhân tìm lại khi cần; mỗi tuần một mô hình nhỏ gộp các ghi chú về cùng một ứng dụng. Mỗi tác nhân nhận phần liên quan đến việc của nó khi kết nối, dưới dạng gợi ý. Xem, xóa hoặc dọn sạch trong Cài đặt > Bộ nhớ > Bộ nhớ màn hình, hoặc bằng nixbook-desktop-mcp memory show.";
    };
    agentReminders = {
      en = "Ask DAI (or any agent) \"remind me when I open Gmail to label the invoices\", \"next time I open Discord, remind me…\" or \"remind me at 18:00…\": the reminder comes as a notification when that app or window is focused, or at that time, once (or every day if you ask). See or delete reminders in Settings > Memory > Desktop memory > Reminders.";
      fr = "Demandez à DAI (ou à un agent) « rappelle-moi quand j'ouvre Gmail de trier les factures », « la prochaine fois que j'ouvre Discord, rappelle-moi… » ou « rappelle-moi à 18h00… » : le rappel arrive en notification quand cette application ou fenêtre a le focus, ou à cette heure, une fois (ou chaque jour si vous le demandez). Voyez ou supprimez les rappels dans Paramètres > Mémoire > Mémoire du bureau > Rappels.";
      de = "Bitte DAI (oder einen Agenten): „erinnere mich, wenn ich Gmail öffne, die Rechnungen zu sortieren“, „wenn ich Discord das nächste Mal öffne, erinnere mich…“ oder „erinnere mich um 18:00…“: Die Erinnerung kommt als Benachrichtigung, wenn diese App oder dieses Fenster den Fokus hat, oder zu dieser Zeit, einmal (oder täglich, wenn gewünscht). Erinnerungen ansehen oder löschen unter Einstellungen > Gedächtnis > Desktop-Gedächtnis > Erinnerungen.";
      vi = "Hãy nhờ DAI (hoặc một tác nhân) \"nhắc tôi khi mở Gmail để phân loại hóa đơn\", \"lần tới tôi mở Discord, nhắc tôi…\" hoặc \"nhắc tôi lúc 18:00…\": lời nhắc hiện thành thông báo khi ứng dụng hoặc cửa sổ đó được chọn, hoặc vào giờ đó, một lần (hoặc mỗi ngày nếu bạn muốn). Xem hoặc xóa lời nhắc trong Cài đặt > Bộ nhớ > Bộ nhớ màn hình > Nhắc nhở.";
    };
    agentInitiative = {
      en = "Turn on Settings > On its own > Talk to me on its own and DAI speaks first when it can help: when you come back (your day, a plan coming up or just past, your usual setup), when a recipe it knows broke, when it learned something, and with Read my notifications also on, about notifications (advice or a suggestion). Time-critical things come as its own speech bubble on the left under the bar, in your theme's look (answer right in it and DAI answers there; paste an image with Ctrl+V, drop a file on the reply box or click its clip to send it along; the expand button moves the talk to the side panel; Not now, Don't tell me this; at most 8 a day, none at night or in a meeting); the rest waits as a bubble beside the robot in the bar, with a count of how many you haven't read (it goes down as you read, answer or dismiss them): click it to bring it back, right-click for not now. Don't tell me this silences only that: for a notification, the notifications like it (the same app and title, numbers aside), never the whole app; Settings > On its own lists each one with Tell me again, and a button undoes them all. With Be curious also on, it watches what you do (the app and window title in front; never password managers or private windows), learns it once a day through the small model, saves it to what it knows about you and tells you what it learned in its bubble; reply to correct it. It asks only what it can't tell.";
      fr = "Activez Paramètres > De lui-même > Me parler de lui-même et DAI prend la parole quand il peut aider : à votre retour (votre journée, un projet proche ou passé, votre installation habituelle), quand une recette qu'il connaît est cassée, quand il a appris quelque chose, et avec Lire mes notifications activé, à propos des notifications (un conseil ou une suggestion). L'urgent arrive dans sa propre bulle, à gauche sous la barre, aux couleurs de votre thème (répondez directement dedans et DAI y répond ; collez une image avec Ctrl+V, déposez un fichier sur la zone de réponse ou cliquez son trombone pour le joindre ; le bouton agrandir passe la conversation au panneau latéral ; Pas maintenant, Ne plus me dire ça ; 8 par jour au plus, rien la nuit ni en réunion) ; le reste attend sous forme de bulle à côté du robot dans la barre, avec le nombre de messages non lus (il baisse quand vous les lisez, y répondez ou les écartez) : cliquez pour la rouvrir, clic droit pour plus tard. Ne me dis plus ça ne fait taire que cela : pour une notification, celles qui lui ressemblent (même application et même titre, chiffres à part), jamais toute l'application ; Paramètres > De lui-même les liste une à une avec Redis-le-moi, et un bouton les annule toutes. Avec Être curieux activé aussi, il observe ce que vous faites (l'application et le titre de la fenêtre au premier plan ; jamais les gestionnaires de mots de passe ni les fenêtres privées), l'apprend une fois par jour via le petit modèle, l'enregistre dans ce qu'il sait de vous et vous dit ce qu'il a appris dans sa bulle ; répondez pour le corriger. Il ne demande que ce qu'il ne peut pas deviner.";
      de = "Schalte Einstellungen > Von sich aus > Von sich aus mit mir reden ein, und DAI spricht zuerst, wenn es helfen kann: wenn du zurückkommst (dein Tag, ein Plan bald oder gerade vorbei, dein übliches Setup), wenn ein Rezept, das es kennt, kaputt ist, wenn es etwas gelernt hat, und mit Meine Benachrichtigungen lesen auch zu Benachrichtigungen (ein Rat oder ein Vorschlag). Dringendes kommt als eigene Sprechblase links unter der Leiste, im Stil deines Themes (antworte direkt darin, und DAI antwortet dort; füge ein Bild mit Strg+V ein, zieh eine Datei auf das Antwortfeld oder klicke seine Büroklammer, um sie mitzuschicken; der Vergrößern-Knopf verlegt das Gespräch ins Seitenpanel; Nicht jetzt, Sag mir das nicht mehr; höchstens 8 am Tag, nachts und in Besprechungen nichts); der Rest wartet als Sprechblase neben dem Roboter in der Leiste, mit der Zahl des noch Ungelesenen (sie sinkt, wenn du liest, antwortest oder wegklickst): Klick holt sie zurück, Rechtsklick für später. Sag mir das nicht mehr bringt nur das zum Schweigen: bei einer Benachrichtigung die ähnlichen (gleiche App und gleicher Titel, Zahlen außen vor), nie die ganze App; Einstellungen > Von sich aus listet jede einzeln mit Sag es mir wieder, und ein Knopf hebt alle auf. Mit Neugierig sein beobachtet es außerdem, was du tust (App und Fenstertitel im Vordergrund; nie Passwortmanager oder private Fenster), lernt es einmal am Tag über das kleine Modell, speichert es in dem, was es über dich weiß, und sagt dir in seiner Sprechblase, was es gelernt hat; antworte, um es zu korrigieren. Es fragt nur, was es nicht erraten kann.";
      vi = "Bật Cài đặt > Tự chủ động > Tự nói chuyện với tôi và DAI sẽ chủ động lên tiếng khi có thể giúp: khi bạn quay lại (ngày của bạn, một kế hoạch sắp tới hoặc vừa qua, thiết lập quen thuộc), khi một công thức nó biết bị hỏng, khi nó học được điều gì, và khi bật thêm Đọc thông báo của tôi, về các thông báo (lời khuyên hoặc gợi ý). Việc gấp hiện trong bong bóng riêng ở bên trái dưới thanh, theo phong cách giao diện của bạn (trả lời ngay trong đó và DAI trả lời tại đó; dán ảnh bằng Ctrl+V, kéo thả tệp vào ô trả lời hoặc bấm biểu tượng ghim để gửi kèm; nút mở rộng chuyển cuộc trò chuyện sang bảng bên; Để sau, Đừng nói điều này nữa; tối đa 8 lần một ngày, không vào ban đêm hay khi họp); phần còn lại chờ dưới dạng bong bóng cạnh robot trên thanh, kèm số tin chưa đọc (giảm dần khi bạn đọc, trả lời hoặc bỏ qua): bấm để mở lại, chuột phải để để sau. Đừng nói điều này nữa chỉ tắt đúng điều đó: với thông báo, là các thông báo giống nó (cùng ứng dụng và tiêu đề, bỏ qua con số), không bao giờ cả ứng dụng; Cài đặt > Tự chủ động liệt kê từng mục với Nói lại cho tôi, và một nút để bỏ tất cả. Khi bật thêm Tò mò, nó quan sát bạn làm gì (ứng dụng và tiêu đề cửa sổ đang mở; không bao giờ trình quản lý mật khẩu hay cửa sổ riêng tư), mỗi ngày một lần học điều đó qua mô hình nhỏ, lưu vào những gì nó biết về bạn và cho bạn biết nó đã học được gì trong bong bóng; trả lời để sửa lại. Nó chỉ hỏi những gì nó không tự đoán được.";
    };
    agentRoutines = {
      en = "Ask DAI for a routine: \"whenever the music ends, play something I like\", \"when my headphones connect, resume the music\", \"when a PDF lands in Downloads, open it\", \"every weekday at 9:00, restore my work layout\". It does it on its own when that happens (music, apps, window titles, notifications, coming back, the lock, a time, battery and power, Wi-Fi, VPN, audio output, monitors, Downloads, calendar events). It never fights you: music you stop stays stopped, and a routine you undo twice turns itself off. See, switch off or delete them in Settings > On its own > Routines. With Learn routines from my habits (Suggest or On its own) it also finds routines by itself from what you usually do (it needs usage habits on), and asks first or just starts doing them. A routine DAI adds stays off until you answer Yes, do it to its bubble, which says what it would do. It also reacts to no music for a while, an app in front, the first time at the computer each day, a long sitting, fullscreen, Do Not Disturb, the battery charged, Bluetooth, your phone, a USB drive, a full disk, rain and screenshots; and once a day it may suggest a routine that would help you, from what it knows about you. A routine about a kind of music (\"whenever Persona 3 or cyberpunk music plays, switch to its theme\") has each new track checked against it by a small model, which counts soundtracks, covers, remixes and the artists behind them; a track is judged once, all such routines together, and it stays quiet when it isn't one.";
      fr = "Demandez une routine à DAI : « quand la musique s'arrête, mets quelque chose que j'aime », « quand mon casque se connecte, reprends la musique », « quand un PDF arrive dans Téléchargements, ouvre-le », « en semaine à 9h, remets ma disposition de travail ». Il le fait tout seul quand cela arrive (musique, applications, titres de fenêtres, notifications, retour, verrouillage, une heure, batterie et alimentation, Wi-Fi, VPN, sortie audio, écrans, Téléchargements, événements du calendrier). Il ne vous contredit jamais : la musique que vous arrêtez reste arrêtée, et une routine annulée deux fois se désactive. Voyez, désactivez ou supprimez-les dans Paramètres > De lui-même > Routines. Avec Apprendre des routines de mes habitudes (Suggérer ou Tout seul), il en trouve aussi lui-même à partir de ce que vous faites d'habitude (il faut les habitudes d'utilisation activées), et demande d'abord ou s'y met directement. Une routine ajoutée par DAI reste désactivée tant que vous n'avez pas répondu Oui, fais-le à sa bulle, qui dit ce qu'elle ferait. Il réagit aussi à l'absence de musique un moment, à une application au premier plan, à la première fois devant l'ordinateur de la journée, à une longue session, au plein écran, au mode Ne pas déranger, à la batterie chargée, au Bluetooth, à votre téléphone, à une clé USB, à un disque plein, à la pluie et aux captures d'écran ; et une fois par jour il peut vous suggérer une routine utile, d'après ce qu'il sait de vous. Une routine sur un genre de musique (« quand de la musique de Persona 3 ou cyberpunk passe, mets son thème ») fait vérifier chaque nouveau morceau par un petit modèle, qui compte les bandes originales, reprises, remix et leurs artistes ; un morceau n'est jugé qu'une fois, pour toutes ces routines à la fois, et elle ne dit rien quand ce n'en est pas.";
      de = "Bitte DAI um eine Routine: „wenn die Musik endet, spiel etwas, das ich mag“, „wenn sich mein Kopfhörer verbindet, setz die Musik fort“, „wenn ein PDF in Downloads landet, öffne es“, „werktags um 9:00 stell mein Arbeitslayout her“. Es macht das von selbst, wenn es passiert (Musik, Apps, Fenstertitel, Benachrichtigungen, Zurückkommen, Sperre, eine Uhrzeit, Akku und Strom, WLAN, VPN, Audioausgang, Monitore, Downloads, Kalendertermine). Es arbeitet nie gegen dich: Musik, die du stoppst, bleibt aus, und eine Routine, die du zweimal rückgängig machst, schaltet sich ab. Ansehen, abschalten oder löschen unter Einstellungen > Von sich aus > Routinen. Mit Routinen aus meinen Gewohnheiten lernen (Vorschlagen oder Von selbst) findet es auch selbst Routinen aus dem, was du gewöhnlich tust (Nutzungsgewohnheiten müssen an sein), und fragt zuerst oder legt einfach los. Eine Routine, die DAI hinzufügt, bleibt aus, bis du in ihrer Sprechblase Ja, mach es antwortest; sie sagt, was sie tun würde. Es reagiert auch auf eine Weile ohne Musik, eine App im Vordergrund, das erste Mal am Rechner am Tag, lange Sitzungen, Vollbild, Nicht stören, geladenen Akku, Bluetooth, dein Handy, einen USB-Stick, eine volle Festplatte, Regen und Screenshots; und einmal am Tag kann es dir eine hilfreiche Routine vorschlagen, nach dem, was es über dich weiß. Eine Routine zu einer Musikart („wenn Persona-3- oder Cyberpunk-Musik läuft, wechsle zu ihrem Theme“) lässt jeden neuen Titel von einem kleinen Modell prüfen, das Soundtracks, Cover, Remixe und ihre Künstler mitzählt; ein Titel wird nur einmal beurteilt, für alle solchen Routinen zugleich, und sie bleibt still, wenn er nicht passt.";
      vi = "Hãy nhờ DAI tạo một thói quen tự động: \"khi nhạc hết, phát bài tôi thích\", \"khi tai nghe kết nối, phát tiếp nhạc\", \"khi có PDF trong Tải xuống, mở nó\", \"các ngày trong tuần lúc 9:00, khôi phục bố cục làm việc\". Nó tự làm khi điều đó xảy ra (nhạc, ứng dụng, tiêu đề cửa sổ, thông báo, khi bạn quay lại, khóa màn hình, một giờ cố định, pin và nguồn, Wi-Fi, VPN, đầu ra âm thanh, màn hình, Tải xuống, sự kiện lịch). Nó không bao giờ làm ngược ý bạn: nhạc bạn tắt sẽ không bị bật lại, và thói quen bạn hoàn tác hai lần sẽ tự tắt. Xem, tắt hoặc xóa trong Cài đặt > Tự chủ động > Thói quen tự động. Với Học thói quen từ thói quen sử dụng của tôi (Gợi ý hoặc Tự làm), nó còn tự tìm thói quen từ những gì bạn thường làm (cần bật thói quen sử dụng), rồi hỏi trước hoặc tự bắt đầu làm. Thói quen do DAI thêm sẽ tắt cho đến khi bạn trả lời Có, làm đi trong bong bóng của nó, nơi ghi rõ nó sẽ làm gì. Nó cũng phản ứng khi không có nhạc một lúc, khi một ứng dụng ở phía trước, lần đầu ngồi vào máy trong ngày, ngồi lâu, toàn màn hình, chế độ Không làm phiền, pin đã sạc, Bluetooth, điện thoại của bạn, ổ USB, ổ đĩa đầy, trời mưa và ảnh chụp màn hình; và mỗi ngày một lần nó có thể gợi ý một thói quen hữu ích, dựa trên những gì nó biết về bạn. Một thói quen theo một loại nhạc (\"khi nhạc Persona 3 hoặc nhạc cyberpunk phát, đổi sang giao diện của nó\") cho một mô hình nhỏ kiểm tra từng bài mới, tính cả nhạc phim, bản cover, remix và nghệ sĩ của chúng; mỗi bài chỉ được đánh giá một lần, cho mọi thói quen như vậy cùng lúc, và nó im lặng khi không phải.";
    };
    aiOff = {
      en = "To turn every AI feature off at once, switch off Settings > Assistant > AI features (the same as Settings > Panels > AI: No). Then nothing calls a model and no agent acts: no chat in the side panel, DAI never speaks on its own (Mod+C included), no routine runs, no memory pass, no fix, the equalizer agent rests, and every agent's desktop tools are refused. What agents remember stays, and each feature keeps its own switch for when you turn AI back on. AI: Local keeps only what never goes to an online model like Claude.";
      fr = "Pour désactiver toutes les fonctions d'IA d'un coup, désactivez Paramètres > Assistant > Fonctions d'IA (comme Paramètres > Panneaux > IA : Non). Alors rien n'appelle de modèle et aucun agent n'agit : pas de chat dans le panneau latéral, DAI ne parle jamais de lui-même (Mod+C compris), aucune routine ne tourne, pas de passe de mémoire, pas de correction, l'agent de l'égaliseur se repose, et les outils du bureau sont refusés à tout agent. Ce que les agents ont retenu reste, et chaque fonction garde son propre interrupteur pour quand vous réactivez l'IA. IA : Local ne garde que ce qui ne passe jamais par un modèle en ligne comme Claude.";
      de = "Um alle KI-Funktionen auf einmal auszuschalten, schalte Einstellungen > Assistent > KI-Funktionen aus (wie Einstellungen > Panels > KI: Nein). Dann ruft nichts mehr ein Modell auf und kein Agent handelt: kein Chat in der Seitenleiste, DAI spricht nie von sich aus (Mod+C eingeschlossen), keine Routine läuft, kein Gedächtnisdurchlauf, keine Korrektur, der Equalizer-Agent ruht, und die Desktop-Werkzeuge werden jedem Agenten verweigert. Was die Agenten sich gemerkt haben, bleibt, und jede Funktion behält ihren eigenen Schalter für später. KI: Lokal behält nur, was nie an ein Online-Modell wie Claude geht.";
      vi = "Để tắt mọi tính năng AI cùng lúc, tắt Cài đặt > Trợ lý > Tính năng AI (giống Cài đặt > Bảng > AI: Không). Khi đó không gì gọi mô hình và không tác nhân nào hành động: không có trò chuyện ở bảng bên, DAI không tự nói (kể cả Mod+C), không chạy thói quen tự động, không có lượt ghi nhớ, không có bản sửa, tác nhân bộ cân bằng âm nghỉ, và công cụ màn hình bị từ chối với mọi tác nhân. Những gì tác nhân đã nhớ vẫn còn, và mỗi tính năng giữ công tắc riêng cho lúc bạn bật lại AI. AI: Cục bộ chỉ giữ những gì không bao giờ gửi tới mô hình trực tuyến như Claude.";
    };
    agentFixes = {
      en = "Turn on Settings > Self-improvement > Fixes it makes itself > Make fixes on its own and DAI fixes nixbook itself: fixes and polish only (a bug, a rough edge, wording); a new feature, or a fix it finds too big, goes to Features it builds (ask how features are built). Tell an agent something is broken (\"report this\") or type it in that section; it also picks up the errors the shell prints, the desktop tools' crashes, failed services and errors in the logs of what nixbook defines, a failed update, CI failing on main and crashes of nixbook's programs (what isn't nixbook's, like another app's crash or the kernel, is only listed, never sent to DAI unless you press Fix now). Each fix is made in a clone of the repository by a session that can only edit files there, checked (its size, the tests, the shell started headless), committed with a changelog entry and opened as a pull request. Once CI passes you get a notification with Merge, Look and Drop (also in Settings). Nothing reaches main without you, unless you let fixes merge on their own once CI passes (docs-only ones, or every one: a fix touching what agents may do always waits for you). What a merged fix breaks (main's checks, the updated shell) is never reverted: it is queued as a fix of its own. One it can't do (a place off limits, credentials, hardware, or its change failing twice) is dropped with why and what would make it doable: you get a notification with Retry, As a feature and Dismiss, and it waits in the section's Dropped list with the same buttons, never tried again unless you press Retry. At most 2 a day on its own by default: set Fixes a day on its own in that section (0: no limit; Most a fix may spend still caps each one); Fix now starts one at once; pressed while another is being made (Queue then), or asked of an agent, it waits in a queue shared with the features instead: Queued, #N, with Earlier, Later and Unqueue buttons, each starting on its own once the one before it is done. It reaches GitHub only with its own token, set in that section (a fine-grained token for the repository, Contents and Pull requests), never your gh login; DAI never sees it. Only machines whose Nix configuration enables it have it.";
      fr = "Activez Paramètres > Auto-amélioration > Corrections qu'il fait lui-même > Faire des corrections de lui-même et DAI corrige nixbook lui-même : corrections et finitions uniquement (un bogue, un défaut, une formulation) ; une nouvelle fonctionnalité, ou une correction trouvée trop grosse, va dans Fonctionnalités qu'il construit. Dites à un agent que quelque chose est cassé (« signale ça ») ou écrivez-le dans cette section ; il relève aussi les erreurs que le shell affiche, les plantages des outils du bureau, les services en échec et les erreurs dans les journaux de ce que nixbook définit, une mise à jour échouée, la CI en échec sur main et les plantages des programmes de nixbook (ce qui n'est pas à nixbook, comme le plantage d'une autre application ou le noyau, est seulement listé, jamais envoyé à DAI sauf si vous appuyez sur Corriger maintenant). Chaque correction est faite dans un clone du dépôt par une session qui ne peut modifier que les fichiers de ce clone, vérifiée (sa taille, les tests, le shell démarré sans écran), commitée avec une entrée de journal des modifications et ouverte en pull request. Quand la CI passe, une notification propose Fusionner, Voir et Abandonner (aussi dans les Paramètres). Rien n'arrive sur main sans vous, sauf si vous laissez les corrections fusionner seules une fois la CI passée (celles de documentation seulement, ou toutes : une correction touchant ce que les agents peuvent faire attend toujours votre accord). Ce qu'une correction fusionnée casse (les vérifications de main, le shell mis à jour) n'est jamais annulé : c'est mis en file comme une correction à part. Celle qu'il ne peut pas faire (un endroit interdit, des identifiants, du matériel, ou sa modification refusée deux fois) est abandonnée avec la raison et ce qui la rendrait faisable : une notification propose Réessayer, En fonctionnalité et Ignorer, et elle attend dans la liste Abandonnées de la section avec les mêmes boutons, jamais réessayée sauf si vous appuyez sur Réessayer. Au plus 2 par jour de lui-même par défaut : réglez Corrections par jour de lui-même dans cette section (0 : sans limite ; Dépense maximale par correction plafonne toujours chacune) ; Corriger maintenant en lance une tout de suite ; pendant qu'une autre est en cours (le bouton devient Mettre en file), ou demandée à un agent, elle attend dans une file partagée avec les fonctionnalités : En file, n° N, avec les boutons Plus tôt, Plus tard et Retirer de la file, chacune démarrant seule quand la précédente est finie. Il n'accède à GitHub qu'avec son propre jeton, défini dans cette section (un jeton à granularité fine pour le dépôt, Contents et Pull requests), jamais votre connexion gh ; DAI ne le voit jamais. Seules les machines dont la configuration Nix l'active l'ont.";
      de = "Schalte Einstellungen > Selbstverbesserung > Korrekturen, die es selbst macht > Selbst Korrekturen machen ein, und DAI korrigiert nixbook selbst: nur Fehlerbehebungen und Feinschliff (ein Fehler, eine Unebenheit, eine Formulierung); eine neue Funktion, oder eine Korrektur, die sich als zu groß erweist, kommt zu Funktionen, die es baut. Sag einem Agenten, dass etwas kaputt ist („melde das“), oder schreib es in diesen Abschnitt; es greift auch die Fehler auf, die die Shell ausgibt, Abstürze der Desktop-Werkzeuge, fehlgeschlagene Dienste und Fehler in den Logs dessen, was nixbook definiert, ein fehlgeschlagenes Update, rote CI auf main und Abstürze von nixbooks Programmen (was nicht zu nixbook gehört, etwa der Absturz einer anderen App oder der Kernel, wird nur aufgelistet, nie an DAI geschickt, außer du drückst Jetzt korrigieren). Jede Korrektur entsteht in einem Klon des Repositorys durch eine Sitzung, die nur dort Dateien bearbeiten kann, wird geprüft (ihre Größe, die Tests, die Shell ohne Bildschirm gestartet), mit einem Changelog-Eintrag committet und als Pull Request geöffnet. Sobald die CI durchläuft, bekommst du eine Benachrichtigung mit Zusammenführen, Ansehen und Verwerfen (auch in den Einstellungen). Nichts landet ohne dich auf main, außer du lässt Korrekturen nach bestandener CI von selbst zusammenführen (nur Doku-Korrekturen oder alle: eine Korrektur an dem, was Agenten dürfen, wartet immer auf dich). Was eine zusammengeführte Korrektur kaputt macht (die Prüfungen von main, die aktualisierte Shell), wird nie zurückgenommen: es kommt als eigene Korrektur in die Warteschlange. Eine, die es nicht schafft (ein gesperrter Ort, Zugangsdaten, Hardware, oder ihre Änderung zweimal abgelehnt), wird mit Grund und dem, was sie machbar machen würde, aufgegeben: eine Benachrichtigung bietet Erneut versuchen, Als Funktion und Verwerfen, und sie wartet in der Liste Aufgegeben des Abschnitts mit denselben Knöpfen, nie wieder versucht, außer du drückst Erneut versuchen. Standardmäßig höchstens 2 am Tag von selbst: stell Korrekturen pro Tag von selbst in diesem Abschnitt ein (0: keine Grenze; Höchstausgabe pro Korrektur begrenzt weiter jede); Jetzt korrigieren startet eine sofort; während eine andere läuft (der Knopf heißt dann Einreihen), oder von einem Agenten verlangt, wartet sie in einer mit den Funktionen geteilten Warteschlange: In der Warteschlange, Nr. N, mit den Knöpfen Früher, Später und Aus der Warteschlange, jede startet von selbst, sobald die vorige fertig ist. Es greift nur mit seinem eigenen Token auf GitHub zu, das in diesem Abschnitt gesetzt wird (ein Fine-grained-Token für das Repository, Contents und Pull requests), nie mit deiner gh-Anmeldung; DAI sieht es nie. Nur Rechner, deren Nix-Konfiguration es aktiviert, haben es.";
      vi = "Bật Cài đặt > Tự cải thiện > Tự sửa lỗi > Tự sửa lỗi và DAI sẽ tự sửa nixbook: chỉ sửa lỗi và chỉnh chu (một lỗi, một chỗ chưa mượt, câu chữ); một tính năng mới, hoặc một bản sửa quá lớn, sẽ chuyển sang Tính năng nó xây dựng. Hãy nói với một tác nhân rằng có gì đó bị hỏng (\"báo lỗi này\") hoặc gõ vào mục đó; nó cũng ghi nhận các lỗi mà shell in ra, các lần công cụ màn hình bị sập, các dịch vụ bị lỗi và lỗi trong nhật ký của những gì nixbook định nghĩa, một lần cập nhật thất bại, CI lỗi trên main và các lần chương trình của nixbook bị sập (những gì không thuộc nixbook, như một ứng dụng khác bị sập hay nhân hệ điều hành, chỉ được liệt kê, không bao giờ gửi cho DAI trừ khi bạn bấm Sửa ngay). Mỗi bản sửa được làm trong một bản sao của kho mã bởi một phiên chỉ được sửa tệp trong đó, được kiểm tra (kích thước, các bài kiểm thử, shell khởi động không màn hình), commit kèm mục nhật ký thay đổi và mở thành pull request. Khi CI qua, bạn nhận thông báo với Hợp nhất, Xem và Bỏ (cũng có trong Cài đặt). Không gì vào main mà không có bạn, trừ khi bạn cho phép các bản sửa tự hợp nhất khi CI qua (chỉ bản sửa tài liệu, hoặc tất cả: bản sửa đụng tới quyền của tác nhân luôn chờ bạn). Những gì một bản sửa đã gộp làm hỏng (kiểm tra của main, shell sau khi cập nhật) không bao giờ bị hoàn tác: nó được xếp hàng thành một bản sửa riêng. Bản sửa nó không làm được (một chỗ bị cấm, thông tin đăng nhập, phần cứng, hoặc thay đổi bị từ chối hai lần) bị bỏ kèm lý do và điều gì sẽ giúp làm được: bạn nhận thông báo với Thử lại, Thành tính năng và Bỏ qua, và nó chờ trong danh sách Đã bỏ của mục đó với cùng các nút, không bao giờ thử lại trừ khi bạn bấm Thử lại. Mặc định tối đa 2 lần mỗi ngày tự động: đặt Số bản sửa mỗi ngày trong mục đó (0: không giới hạn; Chi tối đa mỗi bản sửa vẫn giới hạn từng bản); Sửa ngay bắt đầu một bản sửa ngay lập tức; nếu đang có một cái khác chạy (nút khi đó là Xếp hàng), hoặc khi nhờ một tác nhân, nó sẽ chờ trong hàng đợi chung với các tính năng: Đang xếp hàng, số N, với các nút Sớm hơn, Muộn hơn và Bỏ khỏi hàng đợi, mỗi cái tự bắt đầu khi cái trước xong. Nó chỉ truy cập GitHub bằng token riêng, đặt trong mục đó (một fine-grained token cho kho mã, Contents và Pull requests), không bao giờ dùng đăng nhập gh của bạn; DAI không bao giờ thấy token. Chỉ những máy có cấu hình Nix bật tính năng này mới có nó.";
    };
    agentFeatures = {
      en = "Turn on Settings > Self-improvement > Features it builds > Build the features I ask for and DAI builds what you ask nixbook to do (a new widget, setting, shortcut or behaviour), apart from the fixes. Ask an agent (\"I wish the bar showed…\", \"add a way to…\": it files it with its request_feature tool) or type it in that section; a fix it finds too big for a fix comes there too, with what it found (a too-big one from before gets an As a feature button). Ask an agent \"did you file it?\" or \"how is my feature going?\" and its list_requests tool shows each fix and feature request: when and by whom it was filed, and whether it is queued, building, a pull request (its link and checks), merged, dropped or too big. With Settings > On its own > Propose fixes and features on (and Talk to me on its own), the agent may also offer one itself every two days at most, from what it saw go wrong or get in your way (what failed in its memory, routines you undid, its tools' errors, the apps it saw you in): Yes, do it files it, Don't tell me this never proposes it again. Each feature is built like a fix (a clone of the repository, a session that can only edit files there, the same checks and off-limits places) but may be bigger (15 files and 600 lines by default, new files allowed), committed as feat(…) and opened as a pull request. It is never merged on its own: once CI passes you get Merge, Look and Drop. One it can't do (a design choice only you can make, more than it may change, a place off limits, credentials, hardware, or its change failing twice) is dropped with why and what would make it doable: you get a notification with Retry and Dismiss, and it waits in the section's Dropped list, never tried again unless you press Retry. It uses the GitHub token and model set in Fixes it makes itself; at most 1 a day on its own by default (Features a day on its own in that section, 0: no limit; Most a feature may spend caps each one), Build now starts one at once (while another is being made, it waits in the queue shared with the fixes and starts on its own after). Say \"build it now\" (or later \"start building that feature\") and the agent starts it the same way; \"fix it now\" does so for a fix, and asking how it goes gives where it stands (queued, being made, pull request open, CI passed). Only machines whose Nix configuration enables the fixer have it.";
      fr = "Activez Paramètres > Auto-amélioration > Fonctionnalités qu'il construit > Construire les fonctionnalités que je demande et DAI construit ce que vous demandez à nixbook (un nouveau widget, réglage, raccourci ou comportement), à part des corrections. Demandez-le à un agent (« j'aimerais que la barre affiche… », « ajoute un moyen de… » : il le dépose avec son outil request_feature) ou écrivez-le dans cette section ; une correction qu'il trouve trop grosse y arrive aussi, avec ce qu'il a trouvé (une ancienne a un bouton En fonctionnalité). Demandez à un agent « tu l'as déposé ? » ou « où en est ma fonctionnalité ? » et son outil list_requests montre chaque correction et demande de fonctionnalité : quand et par qui elle a été déposée, et si elle est en attente, en construction, en pull request (son lien et ses vérifications), fusionnée, abandonnée ou trop grosse. Avec Paramètres > De lui-même > Proposer des corrections et des fonctionnalités (et Me parler de lui-même), l'agent peut aussi en proposer une lui-même, au plus tous les deux jours, d'après ce qu'il a vu échouer ou vous gêner (ce qui a échoué dans sa mémoire, les routines que vous avez annulées, les erreurs de ses outils, les applications où l'accompagnement vous a vu) : Oui, fais-le la dépose, Ne me dis plus ça ne la propose plus jamais. Chaque fonctionnalité est construite comme une correction (un clone du dépôt, une session qui ne peut modifier que les fichiers de ce clone, les mêmes vérifications et zones interdites) mais peut être plus grande (15 fichiers et 600 lignes par défaut, nouveaux fichiers permis), commitée en feat(…) et ouverte en pull request. Elle n'est jamais fusionnée seule : quand la CI passe, vous avez Fusionner, Voir et Abandonner. Celle qu'il ne peut pas faire (un choix de conception qui vous revient, plus qu'il ne peut changer, un endroit interdit, des identifiants, du matériel, ou sa modification refusée deux fois) est abandonnée avec la raison et ce qui la rendrait faisable : une notification propose Réessayer et Ignorer, et elle attend dans la liste Abandonnées de la section, jamais réessayée sauf si vous appuyez sur Réessayer. Elle utilise le jeton GitHub et le modèle de Corrections qu'il fait lui-même ; au plus 1 par jour de lui-même par défaut (Fonctionnalités par jour de lui-même dans cette section, 0 : sans limite ; Dépense maximale par fonctionnalité plafonne chacune), Construire maintenant en lance une tout de suite (pendant qu'une autre est en cours, elle attend dans la file partagée avec les corrections et démarre seule ensuite). Dites « construis-la maintenant » (ou plus tard « commence à construire cette fonctionnalité ») et l'agent la lance de même ; « corrige-le maintenant » fait pareil pour une correction, et demander où elle en est donne son état (en attente, en cours, pull request ouverte, CI réussie). Seules les machines dont la configuration Nix active le correcteur l'ont.";
      de = "Schalte Einstellungen > Selbstverbesserung > Funktionen, die es baut > Die Funktionen bauen, die ich wünsche ein, und DAI baut, was du dir von nixbook wünschst (ein neues Widget, eine Einstellung, ein Tastenkürzel oder Verhalten), getrennt von den Korrekturen. Sag es einem Agenten („ich hätte gern, dass die Leiste … zeigt“, „füg eine Möglichkeit hinzu, …“: er reicht es mit seinem Werkzeug request_feature ein) oder schreib es in diesen Abschnitt; eine Korrektur, die sich als zu groß erweist, landet auch dort, mit dem, was es gefunden hat (eine ältere bekommt einen Knopf Als Funktion). Frag einen Agenten „hast du es eingereicht?“ oder „wie steht es um meine Funktion?“, und sein Werkzeug list_requests zeigt jede Korrektur und jeden Funktionswunsch: wann und von wem eingereicht, und ob er wartet, gebaut wird, ein Pull Request ist (sein Link und seine Prüfungen), zusammengeführt, verworfen oder zu groß ist. Mit Einstellungen > Von sich aus > Korrekturen und Funktionen vorschlagen (und Von selbst mit mir reden) kann der Agent auch selbst eine vorschlagen, höchstens alle zwei Tage, nach dem, was er schiefgehen oder dich stören sah (was in seinem Gedächtnis fehlschlug, Routinen, die du rückgängig gemacht hast, Fehler seiner Werkzeuge, die Apps, in denen ihn das Begleiten dich sah): Ja, mach das reicht sie ein, Sag mir das nicht mehr schlägt sie nie wieder vor. Jede Funktion wird wie eine Korrektur gebaut (ein Klon des Repositorys, eine Sitzung, die nur dort Dateien bearbeiten kann, dieselben Prüfungen und Sperrbereiche), darf aber größer sein (standardmäßig 15 Dateien und 600 Zeilen, neue Dateien erlaubt), wird als feat(…) committet und als Pull Request geöffnet. Sie wird nie von selbst zusammengeführt: sobald die CI durchläuft, bekommst du Zusammenführen, Ansehen und Verwerfen. Eine, die es nicht schafft (eine Designentscheidung, die bei dir liegt, mehr als es ändern darf, ein gesperrter Ort, Zugangsdaten, Hardware, oder ihre Änderung zweimal abgelehnt), wird mit Grund und dem, was sie machbar machen würde, aufgegeben: eine Benachrichtigung bietet Erneut versuchen und Verwerfen, und sie wartet in der Liste Aufgegeben des Abschnitts, nie wieder versucht, außer du drückst Erneut versuchen. Sie nutzt das GitHub-Token und das Modell aus Korrekturen, die es selbst macht; standardmäßig höchstens 1 am Tag von selbst (Funktionen pro Tag von selbst in diesem Abschnitt, 0: keine Grenze; Höchstausgabe pro Funktion begrenzt jede), Jetzt bauen startet eine sofort (während eine andere läuft, wartet sie in der mit den Korrekturen geteilten Warteschlange und startet danach von selbst). Sag „bau es jetzt“ (oder später „fang an, diese Funktion zu bauen“), und der Agent startet sie genauso; „korrigier das jetzt“ tut das für eine Korrektur, und auf die Frage, wie es läuft, nennt er den Stand (wartet, wird gebaut, Pull Request offen, CI bestanden). Nur Rechner, deren Nix-Konfiguration den Korrektor aktiviert, haben es.";
      vi = "Bật Cài đặt > Tự cải thiện > Tính năng nó xây dựng > Xây dựng các tính năng tôi yêu cầu và DAI sẽ xây dựng những gì bạn muốn nixbook làm (một widget, cài đặt, phím tắt hay hành vi mới), tách riêng với các bản sửa lỗi. Hãy nhờ một tác nhân (\"tôi muốn thanh trên cùng hiển thị…\", \"thêm cách để…\": nó ghi lại bằng công cụ request_feature) hoặc gõ vào mục đó; một bản sửa mà nó thấy quá lớn cũng chuyển sang đó, kèm điều nó tìm thấy (bản cũ có nút Thành tính năng). Hỏi một tác nhân \"bạn đã ghi lại chưa?\" hoặc \"tính năng của tôi thế nào rồi?\" và công cụ list_requests của nó cho thấy từng bản sửa và yêu cầu tính năng: được ghi lại khi nào và bởi ai, và nó đang chờ, đang xây dựng, là một pull request (đường dẫn và các bước kiểm tra), đã hợp nhất, đã bỏ hay quá lớn. Khi bật Cài đặt > Tự chủ động > Đề xuất sửa lỗi và tính năng (và Tự nói chuyện với tôi), tác nhân cũng có thể tự đề xuất một cái, tối đa hai ngày một lần, từ những gì nó thấy hỏng hoặc làm phiền bạn (điều thất bại trong bộ nhớ, các thói quen tự động bạn đã hủy, lỗi của công cụ, các ứng dụng mà chế độ đồng hành thấy bạn dùng): Có, làm đi sẽ ghi lại, Đừng nói điều này nữa sẽ không bao giờ đề xuất lại. Mỗi tính năng được xây như một bản sửa (một bản sao kho mã, một phiên chỉ được sửa tệp trong đó, cùng các bước kiểm tra và vùng cấm) nhưng có thể lớn hơn (mặc định 15 tệp và 600 dòng, được thêm tệp mới), commit dạng feat(…) và mở thành pull request. Nó không bao giờ tự hợp nhất: khi CI qua, bạn có Hợp nhất, Xem và Bỏ. Tính năng nó không làm được (một lựa chọn thiết kế chỉ bạn quyết, nhiều hơn mức được phép thay đổi, một chỗ bị cấm, thông tin đăng nhập, phần cứng, hoặc thay đổi bị từ chối hai lần) bị bỏ kèm lý do và điều gì sẽ giúp làm được: bạn nhận thông báo với Thử lại và Bỏ qua, và nó chờ trong danh sách Đã bỏ của mục đó, không bao giờ thử lại trừ khi bạn bấm Thử lại. Nó dùng token GitHub và mô hình đặt ở Tự sửa lỗi; mặc định tối đa 1 lần mỗi ngày tự động (Số tính năng mỗi ngày trong mục đó, 0: không giới hạn; Chi tối đa mỗi tính năng giới hạn từng cái), Xây ngay bắt đầu một cái ngay lập tức (nếu đang có một cái khác chạy, nó chờ trong hàng đợi chung với các bản sửa và tự bắt đầu sau đó). Nói \"xây ngay đi\" (hoặc sau đó \"bắt đầu xây tính năng đó\") và tác nhân sẽ bắt đầu y như vậy; \"sửa ngay đi\" làm thế cho một bản sửa, và hỏi tiến độ sẽ cho biết trạng thái (đang chờ, đang làm, pull request đã mở, CI đã qua). Chỉ những máy có cấu hình Nix bật trình sửa lỗi mới có nó.";
    };
    personalMemory = {
      en = "DAI in the side panel remembers what you tell it about your life (events, plans, people, interests) across conversations: it keeps the meaningful parts, one entry per subject, and gets only what a conversation needs (your profile, events coming up, the entries about what you talk about). Ask it to remember or forget something; review or delete entries in Settings > Memory > About you, or with nixbook-desktop-mcp personal show.";
      fr = "DAI dans le panneau latéral se souvient de ce que vous lui dites de votre vie (événements, projets, proches, centres d'intérêt) d'une conversation à l'autre : il garde l'essentiel, une entrée par sujet, et ne reçoit que ce dont une conversation a besoin (votre profil, les événements à venir, les entrées sur ce dont vous parlez). Demandez-lui de retenir ou d'oublier quelque chose ; consultez ou supprimez les entrées dans Paramètres > Mémoire > À propos de vous, ou avec nixbook-desktop-mcp personal show.";
      de = "DAI in der Seitenleiste merkt sich über Gespräche hinweg, was du ihm über dein Leben erzählst (Ereignisse, Pläne, Menschen, Interessen): Es behält das Wesentliche, einen Eintrag pro Thema, und bekommt nur, was ein Gespräch braucht (dein Profil, anstehende Ereignisse, die Einträge zu dem, worüber du sprichst). Bitte es, sich etwas zu merken oder zu vergessen; Einträge ansehen oder löschen unter Einstellungen > Gedächtnis > Über dich oder mit nixbook-desktop-mcp personal show.";
      vi = "DAI trong bảng bên ghi nhớ những gì bạn kể về cuộc sống của mình (sự kiện, kế hoạch, người thân, sở thích) qua các cuộc trò chuyện: nó giữ những phần quan trọng, mỗi chủ đề một mục, và chỉ nhận những gì cuộc trò chuyện cần (hồ sơ của bạn, sự kiện sắp tới, các mục về điều bạn đang nói). Hãy bảo nó nhớ hoặc quên điều gì đó; xem hoặc xóa các mục trong Cài đặt > Bộ nhớ > Về bạn, hoặc bằng nixbook-desktop-mcp personal show.";
    };
    kiroshiScan = {
      en = "Kiroshi scan (Mod+K): DAI reads the focused screen with what you are doing and shows a brief over it: what you are in the middle of, the one thing that matters now, and what matters framed on the screen by urgency. Click a frame or press its number for the facts, why it matters and the next step, and up to three offers that save real work (A, B, C): a calendar event, a task, a reminder, a note, a reply drafted for you (it waits for Send), notifications cleared, or a bigger task DAI does in its bubble. Enter takes the best offer, Tell me more explains that part of the screen, Handle the routine ones does the easy ones at once, Esc closes. It needs Claude Code and AI on.";
      fr = "Le scan Kiroshi (Mod+K) : DAI lit l'écran actif avec ce que vous faites et affiche un résumé par-dessus : ce que vous êtes en train de faire, la chose qui compte maintenant, et l'important encadré sur l'écran selon l'urgence. Cliquez un cadre ou tapez son numéro pour les faits, pourquoi c'est important et la prochaine étape, et jusqu'à trois propositions qui font gagner du temps (A, B, C) : un événement, une tâche, un rappel, une note, une réponse rédigée pour vous (elle attend Envoyer), des notifications effacées, ou une tâche plus grande que DAI fait dans sa bulle. Entrée prend la meilleure, Dis-m'en plus explique cette partie de l'écran, Gérer les routinières fait les simples d'un coup, Échap ferme. Il faut Claude Code et l'IA activée.";
      de = "Der Kiroshi-Scan (Mod+K): DAI liest den aktiven Bildschirm samt dem, was du gerade tust, und legt eine Übersicht darüber: woran du bist, das eine, was jetzt zählt, und das Wichtige auf dem Bildschirm eingerahmt, nach Dringlichkeit. Klick einen Rahmen oder drück seine Nummer für die Fakten, warum es zählt und den nächsten Schritt, und bis zu drei Angebote, die echte Arbeit sparen (A, B, C): ein Termin, eine Aufgabe, eine Erinnerung, eine Notiz, eine vorformulierte Antwort (sie wartet auf Senden), Benachrichtigungen gelöscht oder eine größere Aufgabe, die DAI in seiner Sprechblase erledigt. Enter nimmt das beste Angebot, Mehr dazu erklärt diesen Teil des Bildschirms, Routinesachen erledigen macht die einfachen auf einmal, Esc schließt. Es braucht Claude Code und eingeschaltete KI.";
      vi = "Quét Kiroshi (Mod+K): DAI đọc màn hình đang dùng cùng việc bạn đang làm và hiện bản tóm tắt lên trên: bạn đang làm dở việc gì, điều quan trọng nhất lúc này, và những thứ quan trọng được đóng khung trên màn hình theo mức khẩn cấp. Bấm một khung hoặc nhấn số của nó để xem sự việc, vì sao quan trọng và bước tiếp theo, cùng tối đa ba đề xuất giúp tiết kiệm công sức (A, B, C): một sự kiện lịch, một việc cần làm, một lời nhắc, một ghi chú, một câu trả lời soạn sẵn (chờ bạn bấm Gửi), xóa thông báo, hoặc một việc lớn hơn DAI làm trong bong bóng của nó. Enter chọn đề xuất tốt nhất, Nói thêm giải thích phần màn hình đó, Xử lý việc lặt vặt làm các việc dễ cùng lúc, Esc đóng. Cần Claude Code và bật AI.";
    };
    agentsInParallel = {
      en = "The desktop agents can work while you do, without taking your mouse or keyboard: in Zen they act in the page itself (reading pages, clicking, typing, filling forms) in any tab, in the background or in another workspace, through nixbook's Zen extension; in other apps they use the app's own controls through its accessibility tree, on any workspace. Off limits in Zen: private windows, password fields, the Banking container, password managers, your Google account, PayPal and banks. A click on Send, Pay or Order is asked first (a notification with Allow / No).";
      fr = "Les agents du bureau peuvent travailler pendant que vous travaillez, sans prendre votre souris ni votre clavier : dans Zen ils agissent dans la page elle-même (lire, cliquer, écrire, remplir des formulaires) dans n'importe quel onglet, en arrière-plan ou dans un autre espace, grâce à l'extension Zen de nixbook ; dans les autres applications ils passent par leurs propres commandes via l'arbre d'accessibilité, sur n'importe quel espace. Interdit dans Zen : les fenêtres privées, les champs de mot de passe, le conteneur Banking, les gestionnaires de mots de passe, votre compte Google, PayPal et les banques. Un clic sur Envoyer, Payer ou Commander est demandé avant (une notification avec Autoriser / Non).";
      de = "Die Desktop-Agenten können arbeiten, während du arbeitest, ohne Maus oder Tastatur zu übernehmen: in Zen handeln sie in der Seite selbst (lesen, klicken, tippen, Formulare ausfüllen) in jedem Tab, im Hintergrund oder in einem anderen Arbeitsbereich, über nixbooks Zen-Erweiterung; in anderen Apps über deren eigene Bedienelemente per Barrierefreiheitsbaum, auf jedem Arbeitsbereich. In Zen tabu: private Fenster, Passwortfelder, der Banking-Container, Passwortmanager, dein Google-Konto, PayPal und Banken. Ein Klick auf Senden, Bezahlen oder Bestellen wird vorher erfragt (eine Benachrichtigung mit Erlauben / Nein).";
      vi = "Các tác nhân màn hình có thể làm việc cùng lúc với bạn mà không chiếm chuột hay bàn phím: trong Zen chúng thao tác ngay trong trang (đọc, bấm, gõ, điền biểu mẫu) ở bất kỳ thẻ nào, chạy nền hoặc ở không gian làm việc khác, nhờ tiện ích Zen của nixbook; trong ứng dụng khác chúng dùng chính các điều khiển của ứng dụng qua cây trợ năng, ở bất kỳ không gian nào. Trong Zen không được đụng: cửa sổ riêng tư, ô mật khẩu, container Banking, trình quản lý mật khẩu, tài khoản Google, PayPal và ngân hàng. Bấm Gửi, Thanh toán hay Đặt hàng thì sẽ hỏi trước (một thông báo với Cho phép / Không).";
    };
    zenHistory = {
      en = "DAI can find a page you visited or bookmarked in Zen (\"find that flat I looked at yesterday\", \"open my bookmark for the bank's opening hours\") and search the web with Zen's own search engine, in a tab in the background, then read the results for you; all without your mouse or keyboard. Sites agents may not use (banks, password managers…) are left out. To keep your history to yourself: browser.history = false in desktopMcp.settings.";
      fr = "DAI peut retrouver une page que vous avez visitée ou mise en favori dans Zen (« retrouve l'appartement que j'ai regardé hier », « ouvre mon favori des horaires de la banque ») et chercher sur le web avec le moteur de recherche de Zen, dans un onglet en arrière-plan, puis vous lire les résultats ; le tout sans votre souris ni votre clavier. Les sites interdits aux agents (banques, gestionnaires de mots de passe…) sont exclus. Pour garder votre historique pour vous : browser.history = false dans desktopMcp.settings.";
      de = "DAI kann eine Seite finden, die du in Zen besucht oder als Lesezeichen gespeichert hast („finde die Wohnung von gestern“, „öffne mein Lesezeichen für die Öffnungszeiten der Bank“), und mit Zens eigener Suchmaschine im Web suchen, in einem Tab im Hintergrund, und dir dann die Ergebnisse vorlesen; alles ohne Maus und Tastatur. Seiten, die Agenten nicht nutzen dürfen (Banken, Passwortmanager…), bleiben außen vor. Um deinen Verlauf für dich zu behalten: browser.history = false in desktopMcp.settings.";
      vi = "DAI có thể tìm một trang bạn đã xem hoặc đánh dấu trong Zen (\"tìm căn hộ hôm qua tôi đã xem\", \"mở dấu trang giờ mở cửa của ngân hàng\") và tìm trên web bằng công cụ tìm kiếm của Zen, trong một thẻ chạy nền, rồi đọc kết quả cho bạn; tất cả không cần chuột hay bàn phím. Các trang tác tử không được dùng (ngân hàng, trình quản lý mật khẩu…) bị loại ra. Để giữ lịch sử cho riêng bạn: browser.history = false trong desktopMcp.settings.";
    };
    appsThroughThePage = {
      en = "The desktop agents also work inside Electron apps nixbook starts through its bridge (nixbook-electron-app: Discord in Vesktop, Slack, YouTube Music, Actual Budget, Gmail in Meru), like Zen's tabs: they read the app's page, click, type (even in Discord's message box) and press keys in the page itself, its window in the background or on another workspace, without your mouse or keyboard (page_list, page_read, page_act). Discord, Slack and YouTube Music also have their own tools, through each app's own client: Discord (messages, edit and delete, threads, pins, search, files, friends, status, voice, and any other call of its API), Slack (every workspace: read, search, send, schedule, edit, delete, react, upload, status, DND, channels, reminders, and any other Web API method) and YouTube Music's library (playlists: create, add, remove, rename, delete; likes, subscriptions, history); every message, edit, deletion, file or reaction in your name is asked first (a notification with Allow / No), and so is Enter in Discord's or Slack's message box. YouTube Music: playing and the queue go through its own MCP server, the page for the rest (lyrics, the library). An app that runs without the bridge (it restarted itself to update, an autostart entry or another launcher started it) is put back on it: one that has just started is restarted through it at once, otherwise (or during a call) you get a notification with Restart with bridge; it is never closed unasked. Password managers are never bridged; customHomeManagerModules.nixbookShellConfig.electronBridge turns it off or picks the apps. Automating your own account may break Discord's or Slack's terms.";
      fr = "Les agents du bureau travaillent aussi dans les applications Electron que nixbook lance par son pont (nixbook-electron-app : Discord dans Vesktop, Slack, YouTube Music, Actual Budget, Gmail dans Meru), comme dans les onglets de Zen : ils lisent la page de l'application, cliquent, écrivent (même dans la zone de message de Discord) et appuient sur des touches dans la page elle-même, sa fenêtre en arrière-plan ou dans un autre espace, sans votre souris ni votre clavier (page_list, page_read, page_act). Discord, Slack et YouTube Music ont aussi leurs propres outils, par le client de chaque application : Discord (messages, modifier et supprimer, fils, épingles, recherche, fichiers, amis, statut, vocal, et tout autre appel de son API), Slack (tous les espaces de travail : lire, chercher, envoyer, programmer, modifier, supprimer, réagir, téléverser, statut, ne pas déranger, canaux, rappels, et toute autre méthode de l'API Web) et la bibliothèque YouTube Music (playlists : créer, ajouter, retirer, renommer, supprimer ; j'aime, abonnements, historique) ; chaque message, modification, suppression, fichier ou réaction en votre nom est demandé avant (une notification avec Autoriser / Non), comme Entrée dans la zone de message de Discord ou de Slack. YouTube Music : la lecture et la file passent par son propre serveur MCP, la page pour le reste (paroles, bibliothèque). Une application lancée sans le pont (elle s'est relancée pour une mise à jour, une entrée de démarrage automatique ou un autre lanceur l'a ouverte) y est remise : si elle vient de démarrer, elle est relancée par le pont aussitôt, sinon (ou pendant un appel) une notification propose Redémarrer avec le pont ; elle n'est jamais fermée sans vous demander. Les gestionnaires de mots de passe ne passent jamais par le pont ; customHomeManagerModules.nixbookShellConfig.electronBridge le désactive ou choisit les applications. Automatiser votre propre compte peut enfreindre les conditions de Discord ou de Slack.";
      de = "Die Desktop-Agenten arbeiten auch in Electron-Apps, die nixbook über seine Brücke startet (nixbook-electron-app: Discord in Vesktop, Slack, YouTube Music, Actual Budget, Gmail in Meru), wie in Zens Tabs: Sie lesen die Seite der App, klicken, tippen (sogar in Discords Nachrichtenfeld) und drücken Tasten in der Seite selbst, ihr Fenster im Hintergrund oder auf einem anderen Arbeitsbereich, ohne deine Maus oder Tastatur (page_list, page_read, page_act). Discord, Slack und YouTube Music haben auch eigene Werkzeuge, über den Client der jeweiligen App: Discord (Nachrichten, bearbeiten und löschen, Threads, Pins, Suche, Dateien, Freunde, Status, Sprachkanäle und jeder andere Aufruf seiner API), Slack (alle Arbeitsbereiche: lesen, suchen, senden, planen, bearbeiten, löschen, reagieren, hochladen, Status, Nicht stören, Kanäle, Erinnerungen und jede andere Web-API-Methode) und die YouTube-Music-Bibliothek (Playlists: erstellen, hinzufügen, entfernen, umbenennen, löschen; Likes, Abos, Verlauf); jede Nachricht, Bearbeitung, Löschung, Datei oder Reaktion in deinem Namen wird vorher erfragt (eine Benachrichtigung mit Erlauben / Nein), ebenso Enter in Discords oder Slacks Nachrichtenfeld. YouTube Music: Wiedergabe und Warteschlange über seinen eigenen MCP-Server, die Seite für den Rest (Songtexte, Bibliothek). Eine App, die ohne die Brücke läuft (sie hat sich für ein Update neu gestartet, ein Autostart-Eintrag oder ein anderer Starter hat sie geöffnet), kommt wieder auf sie: gerade gestartet wird sie sofort über die Brücke neu gestartet, sonst (oder während eines Anrufs) fragt eine Benachrichtigung mit Mit Brücke neu starten; sie wird nie ungefragt geschlossen. Passwortmanager laufen nie über die Brücke; customHomeManagerModules.nixbookShellConfig.electronBridge schaltet sie ab oder wählt die Apps. Das eigene Konto zu automatisieren kann gegen Discords oder Slacks Bedingungen verstoßen.";
      vi = "Các tác nhân màn hình cũng làm việc trong các ứng dụng Electron mà nixbook mở qua cầu nối của nó (nixbook-electron-app: Discord trong Vesktop, Slack, YouTube Music, Actual Budget, Gmail trong Meru), giống như các thẻ của Zen: chúng đọc trang của ứng dụng, bấm, gõ (cả trong ô tin nhắn của Discord) và nhấn phím ngay trong trang, cửa sổ chạy nền hoặc ở không gian khác, không cần chuột hay bàn phím của bạn (page_list, page_read, page_act). Discord, Slack và YouTube Music cũng có công cụ riêng, qua chính client của từng ứng dụng: Discord (tin nhắn, sửa và xóa, chuỗi thảo luận, ghim, tìm kiếm, tệp, bạn bè, trạng thái, kênh thoại, và mọi lệnh khác của API), Slack (mọi workspace: đọc, tìm, gửi, hẹn giờ gửi, sửa, xóa, thả cảm xúc, tải tệp, trạng thái, không làm phiền, kênh, nhắc nhở, và mọi phương thức Web API khác) và thư viện YouTube Music (playlist: tạo, thêm, bớt, đổi tên, xóa; thích, đăng ký, lịch sử); mỗi tin nhắn, chỉnh sửa, xóa, tệp hay cảm xúc dưới tên bạn đều được hỏi trước (một thông báo với Cho phép / Không), cũng như phím Enter trong ô tin nhắn của Discord hay Slack. YouTube Music: phát nhạc và hàng chờ qua máy chủ MCP riêng của nó, trang cho phần còn lại (lời bài hát, thư viện). Ứng dụng chạy mà không có cầu nối (nó tự khởi động lại để cập nhật, do mục tự khởi động hoặc trình mở khác mở) sẽ được đưa lại vào cầu nối: nếu vừa mới mở thì được khởi động lại qua cầu nối ngay, nếu không (hoặc đang trong cuộc gọi) bạn nhận một thông báo với nút Khởi động lại với cầu nối; nó không bao giờ bị đóng mà không hỏi bạn. Trình quản lý mật khẩu không bao giờ qua cầu nối; customHomeManagerModules.nixbookShellConfig.electronBridge để tắt hoặc chọn ứng dụng. Tự động hóa tài khoản của chính bạn có thể vi phạm điều khoản của Discord hoặc Slack.";
    };
    youtubeMusicBackground = {
      en = "YouTube Music can play in the background, without a window: the right sidebar's YouTube Music tab (Mod+N) lists your playlists (Liked Music first); click one, then Play, Shuffle or a song to start from. The search field above them searches all of YouTube Music (songs, then videos: covers, live versions) once you stop typing, or on Enter; click a result to play it, the rest of its list after it; Escape or the cross clears it. Offline listening: a song heard 30 seconds is downloaded to this computer, and a playlist's download button keeps all of it; \"On this computer\" lists them, and without network the playlists show as they were and only those songs play. The download button next to Refresh opens the space it may use (1 to 32 GB, 4 by default; when it is full the songs played longest ago go, never a kept playlist's), the switch for heard songs, the kept playlists, Free space and Remove everything. The song playing has a seek bar with its time, and the dock's media card a thin line you can click to seek. It plays in mpv, audio only, shown like any player (the bar, the media controls, the media keys, synced lyrics); the tab has shuffle, previous, play/pause, next, repeat (off, the playlist, one song) and the lyrics. To sign in: sign in to YouTube Music in your browser (Zen, Firefox, Chrome, Brave, Vivaldi, Edge, Opera…) or in the YouTube Music app, then click Use my browser's session (in the tab, or Settings > Apps & accounts > YouTube Music); pick one when several have a login. That session stays in your keyring; Sign out takes it out. Last.fm: Sign in to Last.fm opens Last.fm's page where you allow it, then click I've allowed it (on a computer without the YouTube Music app, create a free API key first: Create an API key, then paste the key and the secret); or Use the YouTube Music app's sign-in. Listening along in the Mesh plays the friend's song in this background player once you are signed in. The volume slider under its controls sets this player's own volume (not the system's), and the lyrics button shows the lyrics of the song it plays, timed by YouTube Music's own lyrics for that recording when it has them (lrclib otherwise, the entry of the song's length). The playlist button beside the lyrics adds the song playing to one of your playlists (Liked Music likes it, New playlist makes a private one). To take a song out of one of your playlists, open the playlist, hover the song and click its remove button, then once more within 3 seconds to confirm (in Liked Music that unlikes it); playlists that aren't yours have no such button. DAI can do all of it too: ask it to play something, find a song, set this player's volume or add the song to a playlist. To end the music instead of pausing it, press Stop (the square) beside the play buttons: the player lets go of its song and leaves the media controls. The YouTube tab's video card, the Jellyfin tab's playing bar and the media player's controls have the same Stop button. To delete one of your playlists, open it and click the bin beside Play, then again within 3 seconds (no undo; not Liked Music). What plays there goes in your YouTube history (Settings > Apps & accounts > YouTube Music turns it off).";
      fr = "YouTube Music peut jouer en arrière-plan, sans fenêtre : l'onglet YouTube Music du panneau latéral droit (Mod+N) liste vos playlists (Titres likés en premier) ; cliquez-en une, puis Play, Shuffle ou un morceau d'où partir. Le champ de recherche au-dessus cherche dans tout YouTube Music (morceaux, puis vidéos : reprises, versions live) dès que vous arrêtez de taper, ou avec Entrée ; cliquez un résultat pour le jouer, suivi du reste de sa liste ; Échap ou la croix l'efface. Écoute hors ligne : un morceau écouté 30 secondes est téléchargé sur cet ordinateur, et le bouton de téléchargement d'une playlist la garde entière ; « On this computer » les liste, et sans réseau les playlists s'affichent telles qu'elles étaient et seuls ces morceaux jouent. Le bouton de téléchargement à côté de Refresh ouvre l'espace autorisé (1 à 32 Go, 4 par défaut ; plein, les morceaux écoutés il y a le plus longtemps partent, jamais ceux d'une playlist gardée), l'interrupteur des morceaux écoutés, les playlists gardées, Free space et Remove everything. Le morceau en cours a une barre de lecture avec son temps, et la carte média du dock une fine ligne où cliquer pour avancer. La lecture se fait dans mpv, en audio seul, affichée comme tout lecteur (la barre, les contrôles média, les touches média, les paroles synchronisées) ; l'onglet a lecture aléatoire, précédent, lecture/pause, suivant, répétition (désactivée, la playlist, un morceau) et les paroles. Pour se connecter : connectez-vous à YouTube Music dans votre navigateur (Zen, Firefox, Chrome, Brave, Vivaldi, Edge, Opera…) ou dans l'application YouTube Music, puis cliquez sur Use my browser's session (dans l'onglet, ou Paramètres > Applications et comptes > YouTube Music) ; choisissez-en un s'il y en a plusieurs. Cette session reste dans votre trousseau ; Sign out la retire. Last.fm : Sign in to Last.fm ouvre la page de Last.fm où vous l'autorisez, puis cliquez sur I've allowed it (sur un ordinateur sans l'application YouTube Music, créez d'abord une clé d'API gratuite : Create an API key, puis collez la clé et le secret) ; ou Use the YouTube Music app's sign-in. L'écoute ensemble du Mesh joue le morceau de votre ami dans ce lecteur d'arrière-plan une fois connecté. Le curseur de volume sous ses commandes règle le volume de ce lecteur seulement (pas celui du système), et le bouton paroles affiche les paroles du morceau qu'il joue, calées sur les paroles de YouTube Music pour cet enregistrement quand il en a (sinon lrclib, l'entrée de la durée du morceau). Le bouton playlist à côté des paroles ajoute le morceau en cours à une de vos playlists (Titres likés le like, Nouvelle playlist en crée une privée). Pour retirer un morceau d'une de vos playlists, ouvrez-la, survolez le morceau et cliquez son bouton de retrait, puis encore une fois dans les 3 secondes pour confirmer (dans Titres likés, cela retire le like) ; les playlists qui ne sont pas à vous n'ont pas ce bouton. DAI peut aussi tout faire : demandez-lui de jouer quelque chose, de trouver un morceau, de régler le volume de ce lecteur ou d'ajouter le morceau à une playlist. Pour arrêter la musique au lieu de la mettre en pause, appuyez sur Stop (le carré) à côté des boutons de lecture : le lecteur lâche son morceau et quitte les contrôles multimédias. La carte vidéo de l'onglet YouTube, la barre de lecture de l'onglet Jellyfin et les contrôles du lecteur multimédia ont le même bouton Stop. Pour supprimer une de vos playlists, ouvrez-la et cliquez sur la corbeille à côté de Play, puis encore dans les 3 secondes (sans retour ; pas les Titres likés). Ce qui y joue va dans votre historique YouTube (Paramètres > Applications et comptes > YouTube Music le désactive).";
      de = "YouTube Music kann im Hintergrund spielen, ohne Fenster: der Tab YouTube Music der rechten Seitenleiste (Mod+N) listet deine Playlists (Lieblingssongs zuerst); eine anklicken, dann Play, Shuffle oder einen Titel, ab dem es losgeht. Das Suchfeld darüber durchsucht ganz YouTube Music (Titel, dann Videos: Cover, Live-Versionen), sobald du aufhörst zu tippen, oder mit Enter; ein Ergebnis anklicken spielt es, danach den Rest seiner Liste; Escape oder das Kreuz leert es. Offline hören: ein 30 Sekunden gehörter Titel wird auf diesen Computer geladen, und der Download-Knopf einer Playlist behält sie ganz; „On this computer“ listet sie, und ohne Netz erscheinen die Playlists wie zuletzt und nur diese Titel spielen. Der Download-Knopf neben Refresh öffnet den erlaubten Platz (1 bis 32 GB, 4 vorgegeben; voll, gehen die am längsten nicht gespielten Titel, nie die einer behaltenen Playlist), den Schalter für gehörte Titel, die behaltenen Playlists, Free space und Remove everything. Der laufende Titel hat eine Suchleiste mit seiner Zeit, die Medienkarte im Dock eine dünne Linie zum Anklicken. Gespielt wird in mpv, nur Ton, angezeigt wie jeder Player (die Leiste, die Mediensteuerung, die Medientasten, synchronisierte Songtexte); der Tab hat Zufallswiedergabe, zurück, Play/Pause, weiter, Wiederholen (aus, die Playlist, ein Titel) und die Songtexte. Anmelden: bei YouTube Music in deinem Browser (Zen, Firefox, Chrome, Brave, Vivaldi, Edge, Opera…) oder in der YouTube-Music-App anmelden, dann auf Use my browser's session klicken (im Tab oder unter Einstellungen > Apps & Konten > YouTube Music); bei mehreren mit Anmeldung einen wählen. Diese Sitzung bleibt in deinem Schlüsselbund; Sign out nimmt sie heraus. Last.fm: Sign in to Last.fm öffnet die Seite von Last.fm, auf der du es erlaubst, dann auf I've allowed it klicken (auf einem Rechner ohne die YouTube-Music-App zuerst einen kostenlosen API-Schlüssel anlegen: Create an API key, dann Schlüssel und Secret einfügen); oder Use the YouTube Music app's sign-in. Zusammen hören im Mesh spielt den Titel deines Freundes in diesem Hintergrund-Player, sobald du angemeldet bist. Der Lautstärkeregler unter den Bedienelementen stellt nur die Lautstärke dieses Players ein (nicht die des Systems), und der Songtext-Knopf zeigt den Text des Titels, den er spielt, zeitlich nach YouTube Musics eigenem Songtext für diese Aufnahme, wenn es einen gibt (sonst lrclib, der Eintrag mit der Länge des Titels). Der Playlist-Knopf neben dem Songtext fügt den laufenden Titel einer deiner Playlists hinzu (Lieblingssongs liked ihn, Neue Playlist legt eine private an). Um einen Titel aus einer deiner Playlists zu entfernen, die Playlist öffnen, mit der Maus über den Titel fahren und seinen Entfernen-Knopf klicken, dann innerhalb von 3 Sekunden noch einmal zum Bestätigen (in den Lieblingssongs nimmt das das Like zurück); Playlists, die nicht dir gehören, haben diesen Knopf nicht. DAI kann das alles auch: bitte es, etwas abzuspielen, einen Titel zu finden, die Lautstärke dieses Players einzustellen oder den Titel einer Playlist hinzuzufügen. Um die Musik zu beenden statt zu pausieren, drücke Stop (das Quadrat) neben den Wiedergabetasten: der Player gibt seinen Titel frei und verschwindet aus den Mediensteuerungen. Die Videokarte des YouTube-Tabs, die Wiedergabeleiste des Jellyfin-Tabs und die Steuerung des Medienplayers haben dieselbe Stop-Taste. Um eine deiner Playlists zu löschen, öffne sie und klicke auf den Papierkorb neben Play, dann innerhalb von 3 Sekunden noch einmal (kein Rückgängig; nicht Lieblingssongs). Was dort spielt, landet in deinem YouTube-Verlauf (Einstellungen > Apps und Konten > YouTube Music schaltet es ab).";
      vi = "YouTube Music có thể phát nền, không cần cửa sổ: thẻ YouTube Music của thanh bên phải (Mod+N) liệt kê danh sách phát của bạn (Bài hát đã thích đứng đầu); bấm một danh sách, rồi Play, Shuffle hoặc bài để bắt đầu. Ô tìm kiếm phía trên tìm trong toàn bộ YouTube Music (bài hát, rồi video: bản cover, bản live) khi bạn ngừng gõ, hoặc khi nhấn Enter; bấm một kết quả để phát, tiếp theo là phần còn lại của danh sách đó; Escape hoặc dấu chéo để xóa. Nghe ngoại tuyến: bài nghe được 30 giây sẽ được tải về máy này, và nút tải của một danh sách giữ lại cả danh sách; \"On this computer\" liệt kê chúng, và khi không có mạng các danh sách hiện như lần cuối và chỉ những bài đó phát được. Nút tải cạnh Refresh mở dung lượng được dùng (1 đến 32 GB, mặc định 4; khi đầy, bài lâu chưa nghe nhất bị xóa trước, không bao giờ bài của danh sách được giữ), công tắc cho bài đã nghe, các danh sách được giữ, Free space và Remove everything. Bài đang phát có thanh tua kèm thời gian, và thẻ media ở dock có một đường mảnh để bấm tua. Nhạc phát bằng mpv, chỉ âm thanh, hiện như mọi trình phát (thanh trên cùng, điều khiển media, phím media, lời bài hát đồng bộ); thẻ có phát ngẫu nhiên, bài trước, phát/tạm dừng, bài sau, lặp lại (tắt, cả danh sách, một bài) và lời bài hát. Để đăng nhập: đăng nhập YouTube Music trong trình duyệt (Zen, Firefox, Chrome, Brave, Vivaldi, Edge, Opera…) hoặc trong ứng dụng YouTube Music, rồi bấm Use my browser's session (trong thẻ, hoặc Cài đặt > Ứng dụng & tài khoản > YouTube Music); chọn một nếu có nhiều nơi đã đăng nhập. Phiên đó nằm trong keyring của bạn; Sign out để gỡ nó ra. Last.fm: Sign in to Last.fm mở trang Last.fm để bạn cho phép, rồi bấm I've allowed it (trên máy không có ứng dụng YouTube Music, hãy tạo một khóa API miễn phí trước: Create an API key, rồi dán khóa và secret); hoặc Use the YouTube Music app's sign-in. Nghe cùng nhau trong Mesh sẽ phát bài của bạn bè trong trình phát nền này khi bạn đã đăng nhập. Thanh âm lượng dưới các nút điều khiển chỉnh âm lượng riêng của trình phát này (không phải của hệ thống), và nút lời bài hát hiện lời của bài nó đang phát, theo thời gian của lời do chính YouTube Music cung cấp cho bản thu đó khi có (nếu không thì lrclib, mục có độ dài của bài). Nút danh sách phát cạnh lời bài hát thêm bài đang phát vào một danh sách của bạn (Bài hát đã thích sẽ thích bài đó, Danh sách mới tạo một danh sách riêng tư). Để bỏ một bài khỏi danh sách phát của bạn, mở danh sách, rê chuột lên bài và bấm nút xóa của nó, rồi bấm lần nữa trong vòng 3 giây để xác nhận (trong Bài hát đã thích, việc đó bỏ thích bài); danh sách không phải của bạn không có nút này. DAI cũng làm được tất cả: nhờ nó phát nhạc, tìm bài, chỉnh âm lượng trình phát này hoặc thêm bài vào danh sách phát. Để dừng hẳn nhạc thay vì tạm dừng, bấm Stop (hình vuông) cạnh các nút phát: trình phát bỏ bài đang phát và rời khỏi phần điều khiển phương tiện. Thẻ video của thẻ YouTube, thanh đang phát của thẻ Jellyfin và phần điều khiển của trình phát phương tiện cũng có nút Stop như vậy. Để xóa một danh sách phát của bạn, mở nó và bấm thùng rác cạnh Play, rồi bấm lại trong 3 giây (không hoàn tác được; không áp dụng cho Bài hát đã thích). Những gì phát ở đó được thêm vào lịch sử YouTube của bạn (Cài đặt > Ứng dụng và tài khoản > YouTube Music để tắt).";
    };
    youtubeVideos = {
      en = "YouTube videos: the right sidebar's YouTube tab (Mod+N) shows your YouTube home page (Home) and the channels you're subscribed to (Subscriptions: click one for its latest videos), and its search field finds any video (or paste a YouTube link there, then Enter: it plays that video, from the link's time). New shows your subscriptions' videos you haven't seen yet, newest first (the last 30 days), its count on the chip and on each channel in Subscriptions (\"2 new\"); on a channel's page, Home or a search, such a video carries a NEW badge: a video leaves New once it is in your YouTube watch history, once you play it from the tab, or when you hover it and click the tick (Mark as seen); the double tick marks every one seen. Each video shows when it came out (approximate, as YouTube says it; not for shorts). Click a video to play it in mpv, with your mpv settings, in a window as wide as the free space, as Mod+Z would make it (f for fullscreen), at the quality set in Settings > Apps & accounts > YouTube videos (Best, or 2160p down to 360p; the gear button in mpv's control bar changes it for the video playing: one line per size, and every format behind Every format…); the music playing in the background pauses. While it plays, a card on top of the tab shows it with play/pause and its own volume slider (the next video starts at that volume). Click a video's channel name to open its page: tabs Latest, Popular (its most viewed), Shorts, Live and Playlists (a playlist opens its videos), and the search field searches in that channel while it is open (the arrow goes back); a channel's page has Subscribe, or Subscribed (click it twice to unsubscribe). Hover a video or a channel for a button copying its link; the playing video's card copies its link at the current moment. Home and Subscriptions use the YouTube session YouTube Music signs in with (Settings > Apps & accounts > YouTube Music > Use my browser's session); searching works without it. More videos at the end of the list loads 30 more; the refresh button asks YouTube again. Turn the tab off in Settings > Panels. DAI can do the same for you (its youtube_videos tool): ask it to find or play a video, show a channel's latest, pause or change the video's volume. A video you play goes in your YouTube history, is marked watched once you reach its end, and opens again where you stopped (kept on this computer: YouTube doesn't take a resume point from another player).";
      fr = "Vidéos YouTube : l'onglet YouTube du panneau latéral droit (Mod+N) montre votre page d'accueil YouTube (Accueil) et les chaînes auxquelles vous êtes abonné (Abonnements : cliquez-en une pour ses dernières vidéos), et son champ de recherche trouve n'importe quelle vidéo (ou collez-y un lien YouTube, puis Entrée : la vidéo se lance, au moment indiqué dans le lien). Nouveautés montre les vidéos de vos abonnements que vous n'avez pas encore vues, les plus récentes d'abord (les 30 derniers jours), leur nombre sur la puce et sur chaque chaîne dans Abonnements (« 2 new ») ; sur la page d'une chaîne, l'accueil ou une recherche, une telle vidéo porte un badge NEW : une vidéo sort des nouveautés dès qu'elle est dans votre historique YouTube, dès que vous la lancez depuis l'onglet, ou quand vous la survolez et cliquez la coche (Marquer comme vue) ; la double coche les marque toutes comme vues. Chaque vidéo indique quand elle est sortie (approximatif, comme YouTube le dit ; pas pour les shorts). Cliquez une vidéo pour la lire dans mpv, avec vos réglages mpv, dans une fenêtre aussi large que l'espace libre, comme avec Mod+Z (f pour le plein écran), à la qualité réglée dans Paramètres > Apps & accounts > YouTube videos (Best, ou de 2160p à 360p ; la roue dentée de la barre de mpv la change pour la vidéo en cours : une ligne par taille, et tous les formats derrière Every format…) ; la musique en arrière-plan se met en pause. Pendant la lecture, une carte en haut de l'onglet la montre avec lecture/pause et son propre réglage du volume (la vidéo suivante démarre à ce volume). Cliquez le nom de la chaîne d'une vidéo pour ouvrir sa page : onglets Récentes, Populaires (les plus vues), Shorts, En direct et Playlists (une playlist ouvre ses vidéos), et le champ de recherche cherche dans cette chaîne tant qu'elle est ouverte (la flèche revient en arrière) ; la page d'une chaîne a S'abonner, ou Abonné (cliquez deux fois pour se désabonner). Survolez une vidéo ou une chaîne pour un bouton qui copie son lien ; la carte de la vidéo en cours copie son lien au moment présent. Accueil et Abonnements utilisent la session YouTube avec laquelle YouTube Music se connecte (Paramètres > Applications et comptes > YouTube Music > Utiliser la session de mon navigateur) ; la recherche marche sans. Plus de vidéos, en bas de la liste, en charge 30 de plus ; le bouton actualiser redemande à YouTube. L'onglet se désactive dans Paramètres > Panneaux. DAI peut faire de même pour vous (son outil youtube_videos) : demandez-lui de trouver ou lire une vidéo, de montrer les dernières vidéos d'une chaîne, de mettre en pause ou de changer le volume de la vidéo. Une vidéo lue va dans votre historique YouTube, est marquée comme vue une fois arrivée à la fin, et reprend là où vous vous êtes arrêté (gardé sur cet ordinateur : YouTube ne prend pas de point de reprise d'un autre lecteur).";
      de = "YouTube-Videos: Der Tab YouTube der rechten Seitenleiste (Mod+N) zeigt deine YouTube-Startseite (Startseite) und die Kanäle, die du abonniert hast (Abos: einen anklicken zeigt seine neuesten Videos), und sein Suchfeld findet jedes Video (oder dort einen YouTube-Link einfügen, dann Enter: das Video startet, ab der Zeit im Link). Neu zeigt die Videos deiner Abos, die du noch nicht gesehen hast, die neuesten zuerst (die letzten 30 Tage), ihre Anzahl auf dem Chip und bei jedem Kanal unter Abos („2 new“); auf der Seite eines Kanals, der Startseite oder in einer Suche trägt so ein Video ein NEW-Abzeichen: ein Video verschwindet aus Neu, sobald es in deinem YouTube-Verlauf ist, sobald du es aus dem Tab abspielst, oder wenn du darüberfährst und auf den Haken klickst (Als gesehen markieren); der Doppelhaken markiert alle als gesehen. Jedes Video zeigt, wann es erschienen ist (ungefähr, wie YouTube es angibt; nicht bei Shorts). Ein Video anklicken spielt es in mpv ab, mit deinen mpv-Einstellungen, in einem Fenster so breit wie der freie Platz, wie mit Mod+Z (f für Vollbild), in der Qualität aus Einstellungen > Apps & accounts > YouTube videos (Best oder 2160p bis 360p; das Zahnrad in mpvs Leiste ändert sie für das laufende Video: eine Zeile je Größe, alle Formate hinter Every format…); die Musik im Hintergrund pausiert. Während es läuft, zeigt eine Karte oben im Tab das Video mit Play/Pause und seiner eigenen Lautstärke (das nächste Video startet mit dieser Lautstärke). Den Kanalnamen eines Videos anklicken öffnet seine Seite: Tabs Neueste, Beliebt (die meistgesehenen), Shorts, Live und Playlists (eine Playlist zeigt ihre Videos), und das Suchfeld sucht in diesem Kanal, solange er offen ist (der Pfeil geht zurück); die Seite eines Kanals hat Abonnieren oder Abonniert (zweimal klicken, um das Abo zu beenden). Über einem Video oder Kanal erscheint ein Knopf, der seinen Link kopiert; die Karte des laufenden Videos kopiert seinen Link an der aktuellen Stelle. Startseite und Abos nutzen die YouTube-Sitzung, mit der YouTube Music angemeldet ist (Einstellungen > Apps & Konten > YouTube Music > Sitzung meines Browsers verwenden); die Suche geht auch ohne. Mehr Videos am Ende der Liste lädt 30 weitere; der Aktualisieren-Knopf fragt YouTube erneut. Der Tab lässt sich unter Einstellungen > Panels ausschalten. DAI kann das auch für dich (sein Werkzeug youtube_videos): bitte es, ein Video zu finden oder abzuspielen, die neuesten Videos eines Kanals zu zeigen, zu pausieren oder die Lautstärke des Videos zu ändern. Ein abgespieltes Video landet in deinem YouTube-Verlauf, gilt am Ende als angesehen und startet wieder dort, wo du aufgehört hast (auf diesem Computer gespeichert: YouTube übernimmt keinen Fortsetzungspunkt von einem anderen Player).";
      vi = "Video YouTube: thẻ YouTube của thanh bên phải (Mod+N) hiện trang chủ YouTube của bạn (Trang chủ) và các kênh bạn đăng ký (Kênh đăng ký: bấm một kênh để xem video mới nhất của kênh), ô tìm kiếm của nó tìm được mọi video (hoặc dán một liên kết YouTube vào đó rồi Enter: video phát, từ thời điểm trong liên kết). Mục Mới hiện các video của những kênh bạn đăng ký mà bạn chưa xem, mới nhất trước (30 ngày gần đây), số lượng hiện trên nút và trên từng kênh trong Kênh đăng ký (\"2 new\"); trên trang của kênh, Trang chủ hay khi tìm kiếm, video đó có nhãn NEW: một video rời khỏi Mới khi nó có trong lịch sử xem YouTube của bạn, khi bạn phát nó từ thẻ, hoặc khi bạn rê chuột lên rồi bấm dấu tích (Đánh dấu đã xem); dấu tích kép đánh dấu tất cả là đã xem. Mỗi video hiện thời điểm đăng (gần đúng, như YouTube ghi; không có với shorts). Bấm một video để phát trong mpv, với cài đặt mpv của bạn, trong cửa sổ rộng bằng phần màn hình còn trống, như khi bấm Mod+Z (f để toàn màn hình), ở chất lượng đặt trong Cài đặt > Apps & accounts > YouTube videos (Best, hoặc từ 2160p đến 360p; nút bánh răng trên thanh điều khiển của mpv đổi chất lượng cho video đang phát: mỗi kích thước một dòng, mọi định dạng nằm sau Every format…); nhạc đang phát nền sẽ tạm dừng. Khi đang phát, một thẻ ở đầu tab hiện video với phát/tạm dừng và thanh âm lượng riêng (video tiếp theo bắt đầu ở mức âm lượng đó). Bấm tên kênh của một video để mở trang kênh: các thẻ Mới nhất, Phổ biến (xem nhiều nhất), Shorts, Trực tiếp và Danh sách phát (một danh sách mở các video của nó), ô tìm kiếm sẽ tìm trong kênh đó khi kênh đang mở (mũi tên để quay lại); trang của kênh có Đăng ký, hoặc Đã đăng ký (bấm hai lần để hủy đăng ký). Rê chuột lên một video hoặc kênh để có nút sao chép liên kết; thẻ video đang phát sao chép liên kết ở thời điểm hiện tại. Trang chủ và Kênh đăng ký dùng phiên YouTube mà YouTube Music đăng nhập (Cài đặt > Ứng dụng & tài khoản > YouTube Music > Dùng phiên của trình duyệt); tìm kiếm thì không cần. Thêm video ở cuối danh sách tải thêm 30 video; nút làm mới hỏi lại YouTube. Tắt thẻ trong Cài đặt > Bảng điều khiển. DAI cũng làm được giúp bạn (công cụ youtube_videos): nhờ nó tìm hoặc phát video, hiện video mới nhất của một kênh, tạm dừng hoặc chỉnh âm lượng video. Video bạn phát được thêm vào lịch sử YouTube, được đánh dấu đã xem khi xem đến cuối, và mở lại ở chỗ bạn dừng (lưu trên máy này: YouTube không nhận điểm tiếp tục từ trình phát khác).";
    };
    codeMode = {
      en = "DAI does work of several steps (going through every playlist, mail, window or event, reading many things to act on a few) in one short script instead of one tool call at a time: the script calls its tools itself and only the result comes back to DAI, which made such a task about nine times cheaper and three to five times faster when measured. You may see run_script in what it did. The script runs in a sandbox without network or your files, and every step it takes is checked as DAI's own would be: the trust ladder asks, tells or lets it go as you set it, and what sends, pays or deletes still asks you first.";
      fr = "DAI fait le travail en plusieurs étapes (passer en revue chaque playlist, mail, fenêtre ou événement, lire beaucoup de choses pour agir sur quelques-unes) dans un court script plutôt qu'un appel d'outil à la fois : le script appelle ses outils lui-même et seul le résultat revient à DAI, ce qui a rendu une telle tâche environ neuf fois moins chère et trois à cinq fois plus rapide une fois mesurée. Vous pouvez voir run_script dans ce qu'il a fait. Le script tourne dans un bac à sable sans réseau ni vos fichiers, et chacune de ses étapes est vérifiée comme celles de DAI : l'échelle de confiance demande, informe ou laisse faire comme vous l'avez réglé, et ce qui envoie, paie ou supprime vous demande toujours d'abord.";
      de = "DAI erledigt Arbeit in mehreren Schritten (jede Playlist, Mail, jedes Fenster oder Ereignis durchgehen, vieles lesen, um auf weniges zu reagieren) in einem kurzen Skript statt einem Werkzeugaufruf nach dem anderen: das Skript ruft seine Werkzeuge selbst auf und nur das Ergebnis kommt zu DAI zurück, was eine solche Aufgabe gemessen etwa neunmal günstiger und drei- bis fünfmal schneller machte. Du siehst eventuell run_script unter dem, was es getan hat. Das Skript läuft in einer Sandbox ohne Netzwerk und ohne deine Dateien, und jeder seiner Schritte wird geprüft wie DAIs eigene: die Vertrauensleiter fragt, sagt Bescheid oder lässt es laufen, wie du es eingestellt hast, und was sendet, bezahlt oder löscht, fragt dich weiterhin zuerst.";
      vi = "DAI làm việc nhiều bước (duyệt từng playlist, thư, cửa sổ hay sự kiện, đọc nhiều thứ để xử lý vài thứ) trong một đoạn script ngắn thay vì từng lần gọi công cụ: script tự gọi các công cụ và chỉ kết quả quay về DAI, nhờ vậy khi đo, một việc như thế rẻ hơn khoảng chín lần và nhanh hơn ba đến năm lần. Bạn có thể thấy run_script trong những gì nó đã làm. Script chạy trong hộp cát không có mạng và không có tệp của bạn, và mỗi bước nó làm đều được kiểm tra như của chính DAI: thang tin cậy hỏi, báo hoặc để làm theo cách bạn đặt, và việc gửi, trả tiền hay xóa vẫn hỏi bạn trước.";
    };
    agentTools = {
      en = "Which tools the agents can use: Settings > Privacy & trust > What agents can use, for DAI, Claude Code and any agent using nixbook-desktop-mcp. It lists each kind of tool: seeing windows, screenshots, moving windows, typing and clicking, the shell, notes, personal memory, apps' accessibility, web pages; and asking you before anything is sent, paid or deleted in your name. How much they do: Settings > Assistant > Desktop control > What agents see (screenshot size, format and quality, the languages read on screen, actions a minute), On its own (messages a day, minutes apart, quiet hours; routines' Claude runs and model), Memory (what is sent when an agent connects, notes and entries kept, learning, usage habits: days kept, what agents get, the weekly report, theme suggestions, music taste). All of them can also be set in Nix (nixbookShellConfig.settings.ai.agents), which locks them in the menu. The rules keeping agents out of password managers, terminals, banks and private windows are in the Nix configuration only (programs.nixbook-shell.desktopMcp.settings).";
      fr = "Ce que les agents du bureau (DAI, Claude Code, tout agent utilisant nixbook-desktop-mcp) peuvent utiliser et dans quelle mesure : Paramètres > Confidentialité et confiance > What agents can use (chaque type d'outil : voir les fenêtres, captures d'écran, déplacer les fenêtres, taper et cliquer, le shell, les notes, la mémoire personnelle, l'accessibilité des applications, les pages web ; et vous demander avant tout envoi, paiement ou suppression en votre nom), Paramètres > Assistant > Desktop control > What agents see (taille, format et qualité des captures, langues lues à l'écran, actions par minute), De lui-même (messages par jour, minutes d'écart, heures calmes ; exécutions Claude des routines et modèle), Mémoire (ce qui est envoyé à la connexion d'un agent, notes et entrées gardées, apprentissage, habitudes : jours gardés, ce que les agents en reçoivent, le rapport hebdomadaire, les suggestions de thème, les goûts musicaux). Tout cela peut aussi être réglé en Nix (nixbookShellConfig.settings.ai.agents), ce qui le verrouille dans le menu. Les règles qui tiennent les agents à l'écart des gestionnaires de mots de passe, terminaux, banques et fenêtres privées sont dans la configuration Nix seulement (programs.nixbook-shell.desktopMcp.settings).";
      de = "Welche Werkzeuge die Agenten nutzen dürfen: Einstellungen > Datenschutz & Vertrauen > What agents can use, für DAI, Claude Code und jeden Agenten mit nixbook-desktop-mcp. Dort steht jede Art von Werkzeug: Fenster sehen, Bildschirmfotos, Fenster bewegen, tippen und klicken, die Shell, Notizen, persönliches Gedächtnis, die Barrierefreiheit der Apps, Webseiten; und dich fragen, bevor in deinem Namen etwas gesendet, bezahlt oder gelöscht wird. Wie viel sie tun: Einstellungen > Assistent > Desktop control > What agents see (Größe, Format und Qualität der Bildschirmfotos, auf dem Bildschirm gelesene Sprachen, Aktionen pro Minute), Von selbst (Nachrichten pro Tag, Minuten Abstand, Ruhezeiten; Claude-Läufe der Routinen und Modell), Gedächtnis (was beim Verbinden eines Agenten gesendet wird, behaltene Notizen und Einträge, Lernen, Nutzungsgewohnheiten: Tage behalten, was Agenten bekommen, der Wochenbericht, Themenvorschläge, Musikgeschmack). Alles lässt sich auch in Nix setzen (nixbookShellConfig.settings.ai.agents), was es im Menü sperrt. Die Regeln, die Agenten von Passwortmanagern, Terminals, Banken und privaten Fenstern fernhalten, stehen nur in der Nix-Konfiguration (programs.nixbook-shell.desktopMcp.settings).";
      vi = "Những gì các tác tử trên máy (DAI, Claude Code, mọi tác tử dùng nixbook-desktop-mcp) được dùng và bao nhiêu: Cài đặt > Riêng tư & tin cậy > What agents can use (từng loại công cụ: xem cửa sổ, chụp màn hình, di chuyển cửa sổ, gõ và bấm, shell, ghi chú, bộ nhớ cá nhân, trợ năng của ứng dụng, trang web; và hỏi bạn trước khi gửi, trả tiền hay xóa gì thay bạn), Cài đặt > Trợ lý > Desktop control > What agents see (kích thước, định dạng và chất lượng ảnh chụp, các ngôn ngữ đọc trên màn hình, số thao tác mỗi phút), Tự hoạt động (số tin nhắn mỗi ngày, số phút cách nhau, giờ yên lặng; số lần chạy Claude của các thói quen và mô hình), Bộ nhớ (những gì gửi khi tác tử kết nối, số ghi chú và mục giữ lại, việc học, thói quen sử dụng: số ngày giữ, tác tử nhận được gì, báo cáo hằng tuần, gợi ý giao diện, gu âm nhạc). Tất cả cũng đặt được bằng Nix (nixbookShellConfig.settings.ai.agents), khi đó bị khóa trong menu. Các quy tắc giữ tác tử tránh xa trình quản lý mật khẩu, terminal, ngân hàng và cửa sổ riêng tư chỉ nằm trong cấu hình Nix (programs.nixbook-shell.desktopMcp.settings).";
    };
    loadingScreen = {
      en = "The loading screen shown from the moment you log in until the shell is up: Settings > Appearance > Loading screen turns it on or off (from the next login), or appearance.loadingScreen.early in the shell's Nix settings, which locks it in the menu. Off, the screen after the login screen stays the compositor's colour while the desktop draws itself, until the shell's own loading screen shows. Only at login: when the shell restarts later in the same session (a system update or switch, a crash) it comes back in the background, with no loading screen, the bar and wallpaper reappearing and the panels built quietly.";
      fr = "L'écran de chargement affiché dès la connexion jusqu'à ce que le shell soit prêt : Paramètres > Apparence > Loading screen l'active ou le désactive (à la prochaine connexion), ou appearance.loadingScreen.early dans les réglages Nix du shell, qui le verrouille dans le menu. Désactivé, l'écran après la connexion garde la couleur du compositeur pendant que le bureau se dessine, jusqu'à l'écran de chargement du shell lui-même. Seulement à la connexion : quand le shell redémarre plus tard dans la même session (une mise à jour ou un switch du système, un plantage), il revient en arrière-plan, sans écran de chargement, la barre et le fond d'écran réapparaissant et les panneaux préparés discrètement.";
      de = "Der Ladebildschirm ab der Anmeldung, bis die Shell bereit ist: Einstellungen > Darstellung > Loading screen schaltet ihn ein oder aus (ab der nächsten Anmeldung), oder appearance.loadingScreen.early in den Nix-Einstellungen der Shell, was ihn im Menü sperrt. Aus bleibt der Bildschirm nach der Anmeldung in der Farbe des Compositors, während sich der Desktop aufbaut, bis der eigene Ladebildschirm der Shell erscheint. Nur bei der Anmeldung: Startet die Shell später in derselben Sitzung neu (ein Systemupdate oder Switch, ein Absturz), kommt sie im Hintergrund zurück, ohne Ladebildschirm; Leiste und Hintergrundbild erscheinen wieder und die Panels werden leise vorbereitet.";
      vi = "Màn hình tải hiện từ lúc bạn đăng nhập đến khi shell sẵn sàng: Cài đặt > Giao diện > Loading screen bật hoặc tắt nó (từ lần đăng nhập sau), hoặc appearance.loadingScreen.early trong cài đặt Nix của shell, khi đó bị khóa trong menu. Khi tắt, màn hình sau khi đăng nhập giữ màu của trình tổng hợp trong lúc màn hình nền tự vẽ, cho đến khi màn hình tải riêng của shell hiện ra. Chỉ khi đăng nhập: khi shell khởi động lại sau đó trong cùng phiên (một lần cập nhật hay switch hệ thống, một sự cố), nó trở lại ở chế độ nền, không có màn hình tải, thanh và hình nền hiện lại còn các bảng được chuẩn bị âm thầm.";
    };
    autoUpdates = {
      en = "Automatic system updates: Settings > Services > System updates > Install updates automatically (off by default; updates.auto.enable in the shell's Nix settings locks it). Once a check finds a newer revision of the repository, the update starts on its own in the background, but only when main's build of it is done for this machine and pushed to the cache (so it downloads instead of compiling, and a revision whose build failed is never installed; for a repository whose build can't be asked, an hour after it appeared), on the charger (Also on battery: over 50%), with no fullscreen window (a game, a film) and no meeting, on a system deployed from main without local changes. The shell restarts once during it, with no loading screen. You get a notification when it starts and when it ends; one that fails isn't tried again on its own (Execute in the Updates widget retries it). The Updates widget's hover card and panel say what an update is waiting for. To leave the running system alone, turn on Only from the next restart: the update is installed as the system the next boot starts, nothing restarts until then. By hand, the Updates panel's Next restart button does the same (Apply now then switches to it at once).";
      fr = "Mises à jour automatiques du système : Paramètres > Services > System updates > Install updates automatically (désactivé par défaut ; updates.auto.enable dans les réglages Nix du shell le verrouille). Quand une vérification trouve une révision plus récente du dépôt, la mise à jour démarre seule en arrière-plan, mais seulement quand la compilation de main est terminée pour cette machine et envoyée au cache (elle télécharge au lieu de compiler, et une révision dont la compilation a échoué n'est jamais installée ; pour un dépôt dont on ne peut pas interroger la compilation, une heure après son apparition), sur secteur (Also on battery : au-dessus de 50 %), sans fenêtre plein écran (un jeu, un film) ni réunion, sur un système déployé depuis main sans modifications locales. Le shell redémarre une fois pendant ce temps, sans écran de chargement. Une notification au début et à la fin ; une mise à jour qui échoue n'est pas retentée seule (Execute dans le widget Updates la relance). La carte au survol et le panneau du widget Updates disent ce qu'une mise à jour attend. Pour ne pas toucher au système en cours, activez Only from the next restart : la mise à jour est installée comme le système que lance le prochain démarrage, rien ne redémarre d'ici là. À la main, le bouton Next restart du panneau Updates fait de même (Apply now bascule ensuite tout de suite).";
      de = "Automatische Systemupdates: Einstellungen > Dienste > System updates > Install updates automatically (standardmäßig aus; updates.auto.enable in den Nix-Einstellungen der Shell sperrt es). Findet eine Prüfung eine neuere Revision des Repositorys, startet das Update von selbst im Hintergrund, aber erst wenn der Build von main für diesen Rechner fertig und in den Cache geschoben ist (es lädt herunter statt zu kompilieren, und eine Revision mit fehlgeschlagenem Build wird nie installiert; bei einem Repository, dessen Build sich nicht abfragen lässt, eine Stunde nach ihrem Erscheinen), am Netzteil (Also on battery: über 50 %), ohne Vollbildfenster (ein Spiel, ein Film) und ohne Besprechung, auf einem von main ohne lokale Änderungen bereitgestellten System. Die Shell startet dabei einmal neu, ohne Ladebildschirm. Eine Benachrichtigung beim Start und am Ende; ein fehlgeschlagenes Update wird nicht von selbst wiederholt (Execute im Updates-Widget wiederholt es). Hover-Karte und Panel des Updates-Widgets sagen, worauf ein Update wartet. Um das laufende System nicht anzufassen, schalte Only from the next restart ein: das Update wird als das System installiert, das der nächste Start lädt; bis dahin startet nichts neu. Von Hand macht die Schaltfläche Next restart im Updates-Panel dasselbe (Apply now wechselt danach sofort).";
      vi = "Tự động cập nhật hệ thống: Cài đặt > Dịch vụ > System updates > Install updates automatically (mặc định tắt; updates.auto.enable trong cài đặt Nix của shell sẽ khóa nó). Khi một lần kiểm tra thấy bản mới hơn của kho mã, việc cập nhật tự bắt đầu ở chế độ nền, nhưng chỉ khi bản build của main cho máy này đã xong và đã đẩy lên cache (nó tải về thay vì biên dịch, và một bản có build thất bại sẽ không bao giờ được cài; với kho mã không hỏi được bản build, một giờ sau khi bản mới xuất hiện), khi đang cắm sạc (Also on battery: trên 50%), không có cửa sổ toàn màn hình (một trò chơi, một bộ phim) và không trong cuộc họp, trên hệ thống được triển khai từ main không có thay đổi cục bộ. Shell khởi động lại một lần trong lúc đó, không có màn hình tải. Có thông báo khi bắt đầu và khi xong; một lần cập nhật thất bại không tự thử lại (Execute trong widget Updates sẽ chạy lại). Thẻ khi rê chuột và bảng của widget Updates cho biết bản cập nhật đang chờ gì. Để không đụng đến hệ thống đang chạy, bật Only from the next restart: bản cập nhật được cài làm hệ thống cho lần khởi động sau, không có gì khởi động lại cho đến lúc đó. Làm tay, nút Next restart trong bảng Updates làm việc tương tự (sau đó Apply now chuyển sang ngay).";
    };
    youtubeLinks = {
      en = "YouTube links opened by the shell instead of the browser: turn it on in Settings > Apps & accounts > YouTube links (Open YouTube links here; off by default, or set media.youtubeLinks.enable in the shell's Nix settings, which locks it in the menu). Then a YouTube video link (youtube.com/watch, live, youtu.be) clicked in Zen, typed there, or opened by any other app (Discord, Slack, mail, a terminal) opens the video's page in Zen as usual, so you can read its description first, and pressing play on that page's player plays it in mpv from where it is (the page itself doesn't play on its own; Shorts play in the page), and the right sidebar's YouTube tab shows it; to send video links straight to mpv without the page, turn off \"Open the video's page in the browser first\" on the same page (media.youtubeLinks.onPlay); a YouTube Music song or playlist link (music.youtube.com) plays in the background player and the right sidebar opens on its YouTube Music tab (a song from a playlist plays that playlist from the song). With that turned off, clicking a video inside youtube.com in Zen plays it in mpv too; Ctrl+click or middle click too. Other YouTube pages (the home page, channels, searches, youtube.com playlists) open in the browser as before, and so does a link the shell can't take (the shell not running; a playlist while YouTube Music isn't signed in). Private windows are left alone. To watch one in the browser anyway, open it in a private window. The same page turns each part off (video links in mpv, YouTube Music links in the background player, opening the right panel): links turned off open in the browser or app as before.";
      fr = "Liens YouTube ouverts par le shell au lieu du navigateur : activez-le dans Paramètres > Applications et comptes > Liens YouTube (désactivé par défaut, ou media.youtubeLinks.enable dans les réglages Nix du shell, qui le verrouille dans le menu). Ensuite un lien de vidéo YouTube (youtube.com/watch, live, youtu.be) cliqué dans Zen, tapé dans Zen ou ouvert par n'importe quelle autre application (Discord, Slack, mail, un terminal) ouvre sa page dans Zen comme d'habitude (pour lire sa description), et seul le bouton lecture de cette page la passe à mpv, là où elle en est (la page ne démarre pas seule ; les Shorts restent dans la page), et l'onglet YouTube du panneau latéral droit la montre ; pour tout envoyer directement à mpv sans la page, désactivez « Ouvrir d'abord la page dans le navigateur » sur la même page (media.youtubeLinks.onPlay) ; un lien de morceau ou de playlist YouTube Music (music.youtube.com) se lit dans le lecteur en arrière-plan et le panneau latéral droit s'ouvre sur son onglet YouTube Music (un morceau joué depuis une playlist lance cette playlist à partir du morceau). Sinon, un clic dans youtube.com dans Zen passe aussi à mpv ; Ctrl+clic ou clic du milieu aussi. Les autres pages YouTube (l'accueil, les chaînes, les recherches, les playlists youtube.com) s'ouvrent dans le navigateur comme avant, ainsi qu'un lien que le shell ne peut pas prendre (shell arrêté ; une playlist alors que YouTube Music n'est pas connecté). Les fenêtres privées ne sont pas touchées. Pour en regarder une dans le navigateur quand même, ouvrez-la dans une fenêtre privée. La même page désactive chaque partie (liens de vidéos dans mpv, liens YouTube Music dans le lecteur en arrière-plan, ouverture du panneau droit) : les liens désactivés s'ouvrent dans le navigateur ou l'application comme avant.";
      de = "YouTube-Links, die die Shell statt des Browsers öffnet: schalte es unter Einstellungen > Apps & Konten > YouTube-Links ein (standardmäßig aus, oder media.youtubeLinks.enable in den Nix-Einstellungen der Shell, was es im Menü sperrt). Dann öffnet ein YouTube-Videolink (youtube.com/watch, Live, youtu.be), in Zen angeklickt, dort eingetippt oder von einer anderen App geöffnet (Discord, Slack, Mail, ein Terminal), die Seite des Videos wie gewohnt in Zen, damit du die Beschreibung lesen kannst, und erst Play im Player dieser Seite spielt es in mpv ab der aktuellen Stelle (die Seite startet nicht von selbst; Shorts laufen in der Seite), und der Tab YouTube der rechten Seitenleiste zeigt es; um Videolinks ohne die Seite direkt an mpv zu geben, schalte auf derselben Seite „Zuerst die Seite des Videos im Browser öffnen“ aus (media.youtubeLinks.onPlay); ein YouTube-Music-Song- oder Playlist-Link (music.youtube.com) läuft im Hintergrund-Player, und die rechte Seitenleiste öffnet sich auf ihrem Tab YouTube Music (ein Song aus einer Playlist spielt diese Playlist ab dem Song). Ist das ausgeschaltet, spielt auch ein Klick auf ein Video innerhalb von youtube.com in Zen es in mpv; Strg+Klick oder Mittelklick auch. Andere YouTube-Seiten (Startseite, Kanäle, Suchen, youtube.com-Playlists) öffnen sich wie bisher im Browser, ebenso ein Link, den die Shell nicht nehmen kann (Shell läuft nicht; eine Playlist, solange YouTube Music nicht angemeldet ist). Private Fenster bleiben unberührt. Um eines trotzdem im Browser zu sehen, öffne es in einem privaten Fenster. Dieselbe Seite schaltet jeden Teil aus (Videolinks in mpv, YouTube-Music-Links im Hintergrund-Player, Öffnen der rechten Seitenleiste): ausgeschaltete Links öffnen sich wie bisher im Browser oder in der App.";
      vi = "Liên kết YouTube do shell mở thay cho trình duyệt: bật trong Cài đặt > Ứng dụng & tài khoản > Liên kết YouTube (mặc định tắt, hoặc đặt media.youtubeLinks.enable trong cài đặt Nix của shell, khi đó bị khóa trong menu). Sau đó một liên kết video YouTube (youtube.com/watch, live, youtu.be) được bấm trong Zen, gõ trong Zen hoặc được mở bởi bất kỳ ứng dụng nào khác (Discord, Slack, mail, terminal) sẽ mở trang của video trong Zen như thường lệ để đọc mô tả, và chỉ khi bấm phát trong trình phát của trang đó video mới phát trong mpv từ chỗ đang dừng (trang không tự phát; Shorts phát trong trang), và thẻ YouTube của thanh bên phải hiện video đó; muốn gửi liên kết video thẳng vào mpv mà không mở trang thì tắt \"Mở trang video trong trình duyệt trước\" trên cùng trang đó (media.youtubeLinks.onPlay); một liên kết bài hát hoặc danh sách phát YouTube Music (music.youtube.com) phát trong trình phát nền và thanh bên phải mở ở thẻ YouTube Music (một bài hát phát từ một danh sách sẽ phát danh sách đó từ bài hát này). Khi tắt tùy chọn đó, bấm một video bên trong youtube.com trong Zen cũng phát trong mpv; Ctrl+bấm hoặc bấm chuột giữa cũng thế. Các trang YouTube khác (trang chủ, kênh, tìm kiếm, danh sách phát youtube.com) vẫn mở trong trình duyệt như trước, cũng như một liên kết mà shell không nhận được (shell không chạy; một danh sách phát khi YouTube Music chưa đăng nhập). Cửa sổ riêng tư không bị ảnh hưởng. Muốn xem trong trình duyệt thì mở nó trong cửa sổ riêng tư. Cùng trang đó tắt từng phần (liên kết video trong mpv, liên kết YouTube Music trong trình phát nền, mở thanh bên phải): liên kết bị tắt sẽ mở trong trình duyệt hoặc ứng dụng như trước.";
    };
    jellyfin = {
      en = "Jellyfin: in Settings > Assistant > Apps it can use, turn Jellyfin on, enter your server, then sign in with your own Jellyfin username and password (no admin or API key needed; with two-factor authentication such as the JellyfinSecurity plugin, an app password made for it). That signs in DAI and the player of this computer, each with its own login; the password isn't kept, and Sign out ends DAI's session on the server. Films and episodes then play in an mpv window on this computer, as wide as the free space, as Mod+Z would make it (f for fullscreen). Say or type \"play Edgerunners season 1 episode 2\" in DAI's bubble to start one at once; DAI only plays through this player, never on Moonfin or the TV. Audio and subtitles: say them (\"play Edgerunners season 1 episode 2 in Japanese with English subtitles\", \"without subtitles\"; the next episodes keep them), ask DAI to switch them while it plays, or to set your defaults for every player (\"always Japanese audio with English subtitles\": Jellyfin's audio and subtitle language preferences, subtitle mode Smart). An admin's API key still works: Use an admin API key instead. Volume: while something plays, the Jellyfin tab of the right sidebar (Mod+N) shows it at the bottom with pause and a volume slider. That is the player's own volume (not the computer's), and it is remembered for the next film. Links: with Settings > Apps & accounts > Jellyfin links on (off by default, or media.jellyfinLinks.enable in Nix), a link to a film, an episode or a series of your Jellyfin server plays in mpv on this computer instead of opening Jellyfin's web page, from any app and from Zen. Browsing inside Jellyfin's own web page stays in the browser.";
      fr = "Jellyfin : dans Paramètres > Assistant > Applications utilisables, activez Jellyfin, saisissez votre serveur, puis connectez-vous avec votre propre nom d'utilisateur et mot de passe Jellyfin (ni administrateur ni clé d'API nécessaire ; avec une authentification à deux facteurs comme le plugin JellyfinSecurity, un mot de passe d'application créé pour cela). Cela connecte DAI et le lecteur de cet ordinateur, chacun avec sa propre session ; le mot de passe n'est pas gardé, et Se déconnecter ferme la session de DAI sur le serveur. Films et épisodes se lancent alors dans une fenêtre mpv sur cet ordinateur, aussi large que l'espace libre, comme avec Mod+Z (f pour le plein écran). Dites ou tapez « lance Edgerunners saison 1 épisode 2 » dans la bulle de DAI pour en lancer un tout de suite ; DAI ne lit que par ce lecteur, jamais sur Moonfin ni sur la télé. Audio et sous-titres : dites-les (« lance Edgerunners saison 1 épisode 2 en japonais sous-titré en anglais », « en VOSTFR », « en VF », « sans sous-titres » ; les épisodes suivants les gardent), demandez à DAI de les changer pendant la lecture, ou de régler vos choix par défaut pour tous les lecteurs (« toujours l'audio japonais avec les sous-titres anglais » : les préférences de langue audio et de sous-titres de Jellyfin, mode de sous-titres Intelligent). Une clé d'API d'administrateur marche toujours : Utiliser plutôt une clé d'API d'administrateur. Volume : pendant une lecture, l'onglet Jellyfin du panneau de droite (Mod+N) l'affiche en bas avec pause et un curseur de volume. C'est le volume du lecteur lui-même (pas celui de l'ordinateur), retenu pour le film suivant. Liens : avec Paramètres > Applications et comptes > Jellyfin links activé (désactivé par défaut, ou media.jellyfinLinks.enable dans Nix), un lien vers un film, un épisode ou une série de votre serveur Jellyfin se lit dans mpv sur cet ordinateur au lieu d'ouvrir la page web de Jellyfin, depuis n'importe quelle application et depuis Zen. Naviguer dans la page web de Jellyfin elle-même reste dans le navigateur.";
      de = "Jellyfin: Unter Einstellungen > Assistent > Nutzbare Apps Jellyfin einschalten, den Server eingeben und dich mit deinem eigenen Jellyfin-Benutzernamen und Passwort anmelden (kein Admin und kein API-Schlüssel nötig; mit Zwei-Faktor-Authentifizierung wie dem JellyfinSecurity-Plugin ein dafür erstelltes App-Passwort). Damit werden DAI und der Player dieses Computers angemeldet, jeder mit eigener Sitzung; das Passwort wird nicht gespeichert, und Abmelden beendet Claudes Sitzung auf dem Server. Filme und Folgen laufen dann in einem mpv-Fenster auf diesem Computer, so breit wie der freie Platz, wie mit Mod+Z (f für Vollbild). Sag oder tippe „spiel Edgerunners Staffel 1 Folge 2“ in Claudes Sprechblase, um sofort eine zu starten; DAI spielt nur über diesen Player ab, nie auf Moonfin oder dem Fernseher. Ton und Untertitel: sag sie („spiel Edgerunners Staffel 1 Folge 2 auf Japanisch mit englischen Untertiteln“, „als OmU“, „ohne Untertitel“; die nächsten Folgen behalten sie), bitte DAI, sie während der Wiedergabe zu wechseln, oder deine Standards für alle Player einzustellen („immer japanischer Ton mit englischen Untertiteln“: Jellyfins Ton- und Untertitelsprache, Untertitelmodus Smart). Ein Admin-API-Schlüssel geht weiterhin: Stattdessen einen Admin-API-Schlüssel verwenden. Lautstärke: Während etwas läuft, zeigt der Jellyfin-Tab der rechten Seitenleiste (Mod+N) es unten mit Pause und einem Lautstärkeregler. Das ist die Lautstärke des Players selbst (nicht die des Computers) und wird für den nächsten Film behalten. Links: Ist Einstellungen > Apps & Konten > Jellyfin links an (standardmäßig aus, oder media.jellyfinLinks.enable in Nix), spielt ein Link zu einem Film, einer Folge oder einer Serie deines Jellyfin-Servers in mpv auf diesem Computer, statt Jellyfins Webseite zu öffnen, aus jeder App und aus Zen. Das Stöbern in Jellyfins eigener Webseite bleibt im Browser.";
      vi = "Jellyfin: trong Cài đặt > Trợ lý > Ứng dụng có thể dùng, bật Jellyfin, nhập máy chủ, rồi đăng nhập bằng tên người dùng và mật khẩu Jellyfin của chính bạn (không cần quản trị viên hay khóa API; nếu có xác thực hai lớp như plugin JellyfinSecurity, dùng một mật khẩu ứng dụng tạo cho việc này). Việc đó đăng nhập cho DAI và trình phát của máy này, mỗi bên một phiên riêng; mật khẩu không được lưu, và Đăng xuất sẽ kết thúc phiên của DAI trên máy chủ. Phim và tập phim sẽ phát trong cửa sổ mpv trên máy này, rộng bằng phần màn hình còn trống, như khi bấm Mod+Z (f để toàn màn hình). Nói hoặc gõ \"xem Edgerunners mùa 1 tập 2\" trong bong bóng của DAI để phát ngay; DAI chỉ phát qua trình phát này, không bao giờ trên Moonfin hay TV. Âm thanh và phụ đề: hãy nói ra (\"xem Edgerunners mùa 1 tập 2 tiếng Nhật phụ đề tiếng Anh\", \"không phụ đề\"; các tập sau giữ nguyên), nhờ DAI đổi khi đang phát, hoặc đặt mặc định cho mọi trình phát (\"luôn âm thanh tiếng Nhật với phụ đề tiếng Anh\": tùy chọn ngôn ngữ âm thanh và phụ đề của Jellyfin, chế độ phụ đề Thông minh). Khóa API của quản trị viên vẫn dùng được: Dùng khóa API quản trị viên thay thế. Âm lượng: khi đang phát, thẻ Jellyfin của thanh bên phải (Mod+N) hiện nội dung đó ở dưới cùng với nút tạm dừng và thanh âm lượng. Đó là âm lượng của riêng trình phát (không phải của máy tính), và được nhớ cho phim tiếp theo. Liên kết: khi bật Cài đặt > Ứng dụng & tài khoản > Jellyfin links (mặc định tắt, hoặc media.jellyfinLinks.enable trong Nix), liên kết tới một phim, một tập hay một bộ phim trên máy chủ Jellyfin của bạn sẽ phát trong mpv trên máy này thay vì mở trang web Jellyfin, từ mọi ứng dụng và từ Zen. Duyệt bên trong trang web của Jellyfin vẫn ở trong trình duyệt.";
    };
    seerr = {
      en = "Seerr (Overseerr / Jellyseerr): DAI requests films and series you don't have yet, and tells you how far your requests are. Set it up in Settings > Assistant > Apps it can use: turn Seerr on, enter its server, then sign in as yourself, no admin key: Open Seerr in my browser, sign in there as usual (OpenID Connect too) in Zen, Firefox, Chrome, Chromium or Brave, then Use my browser's login. Only Seerr's session is copied, into your keyring; DAI then acts as you, with your permissions and quota. When that login ends, do it again; Sign out forgets it here only. Or Use an admin API key instead (Seerr: Settings > General > API Key) with Request as: your Seerr user. Ask \"request Dune Part Two\", \"add season 2 of Edgerunners\", \"where are my requests?\", \"what's trending?\"; something already available is played from Jellyfin instead.";
      fr = "Seerr (Overseerr / Jellyseerr) : DAI demande les films et séries que vous n'avez pas encore, et vous dit où en sont vos demandes. À configurer dans Paramètres > Assistant > Applications utilisables : activez Seerr, saisissez son serveur, puis connectez-vous en votre nom, sans clé d'administrateur : Ouvrir Seerr dans mon navigateur, connectez-vous comme d'habitude (OpenID Connect aussi) dans Zen, Firefox, Chrome, Chromium ou Brave, puis Utiliser la connexion de mon navigateur. Seule la session de Seerr est copiée, dans votre trousseau ; DAI agit alors en votre nom, avec vos droits et votre quota. Quand cette connexion expire, recommencez ; Se déconnecter l'oublie ici seulement. Ou Utiliser plutôt une clé d'API d'administrateur (Seerr : Paramètres > Général > Clé API) avec Demander en tant que : votre utilisateur Seerr. Demandez « demande Dune deuxième partie », « ajoute la saison 2 d'Edgerunners », « où en sont mes demandes ? », « qu'est-ce qui est tendance ? » ; ce qui est déjà disponible se lance depuis Jellyfin.";
      de = "Seerr (Overseerr / Jellyseerr): DAI fordert Filme und Serien an, die du noch nicht hast, und sagt dir, wie weit deine Anfragen sind. Einrichten unter Einstellungen > Assistent > Nutzbare Apps: Seerr einschalten, den Server eingeben, dann als du selbst anmelden, ohne Admin-Schlüssel: Seerr in meinem Browser öffnen, dort wie gewohnt anmelden (auch OpenID Connect) in Zen, Firefox, Chrome, Chromium oder Brave, dann Anmeldung meines Browsers verwenden. Nur Seerrs Sitzung wird kopiert, in deinen Schlüsselbund; DAI handelt dann als du, mit deinen Rechten und deinem Kontingent. Läuft die Anmeldung ab, wiederhole es; Abmelden vergisst sie nur hier. Oder Stattdessen einen Admin-API-Schlüssel verwenden (Seerr: Einstellungen > Allgemein > API-Schlüssel) mit Anfragen als: dein Seerr-Benutzer. Frag „fordere Dune Teil zwei an“, „füge Staffel 2 von Edgerunners hinzu“, „wie weit sind meine Anfragen?“, „was ist gerade angesagt?“; Verfügbares wird stattdessen aus Jellyfin abgespielt.";
      vi = "Seerr (Overseerr / Jellyseerr): DAI yêu cầu phim và phim bộ bạn chưa có, và cho bạn biết các yêu cầu đến đâu rồi. Thiết lập trong Cài đặt > Trợ lý > Ứng dụng có thể dùng: bật Seerr, nhập máy chủ, rồi đăng nhập bằng chính bạn, không cần khóa quản trị: Mở Seerr trong trình duyệt, đăng nhập như thường lệ (cả OpenID Connect) trong Zen, Firefox, Chrome, Chromium hoặc Brave, rồi Dùng đăng nhập của trình duyệt. Chỉ phiên của Seerr được sao chép, vào chùm khóa của bạn; DAI khi đó hành động như bạn, với quyền và hạn mức của bạn. Khi phiên đăng nhập hết hạn, làm lại; Đăng xuất chỉ quên nó ở đây. Hoặc Dùng khóa API quản trị thay thế (Seerr: Settings > General > API Key) với Yêu cầu với tư cách: người dùng Seerr của bạn. Hỏi \"yêu cầu Dune phần hai\", \"thêm mùa 2 của Edgerunners\", \"yêu cầu của tôi đến đâu rồi?\", \"đang thịnh hành gì?\"; nội dung đã có sẽ phát từ Jellyfin.";
    };
    jellyfinTranscoding = {
      en = "Jellyfin playback on this computer plays files as they are (direct play): mpv plays almost anything, and nixbook lifts jellyfin-mpv-shim's 10 Mbit/s limit for servers it doesn't see on the local network (behind a public address, a reverse proxy or a VPN), which made the server transcode most 1080p and every 4K file. A limit can still come from Settings > Apps & accounts > Jellyfin (Streaming limit away from home, 0 = none) or from the server: Dashboard > Users > the user > Internet streaming bitrate limit, or Dashboard > Playback > Streaming. Ask DAI \"why is it transcoding?\": it reads the server's reasons (ContainerBitrateExceedsLimit is a bitrate limit). To lower the quality of the film playing (a slow link): the gear button in mpv's control bar lists the copies the server can make on the fly, 1080p 20 Mbps down to 320p; it goes on from the same moment, Original (direct play) goes back, and the next film starts as the file is again.";
      fr = "La lecture Jellyfin sur cet ordinateur lit les fichiers tels quels (lecture directe) : mpv lit presque tout, et nixbook lève la limite de 10 Mbit/s de jellyfin-mpv-shim pour les serveurs qu'il ne voit pas sur le réseau local (derrière une adresse publique, un proxy inverse ou un VPN), qui faisait transcoder au serveur la plupart des fichiers 1080p et tous les 4K. Une limite peut encore venir de Paramètres > Applications et comptes > Jellyfin (Streaming limit away from home, 0 = aucune) ou du serveur : Tableau de bord > Utilisateurs > l'utilisateur > Limite de débit de streaming Internet, ou Tableau de bord > Lecture > Streaming. Demandez à DAI « pourquoi ça transcode ? » : il lit les raisons du serveur (ContainerBitrateExceedsLimit est une limite de débit). Pour baisser la qualité du film en cours (connexion lente) : la roue dentée de la barre de mpv liste les copies que le serveur peut produire à la volée, de 1080p 20 Mbps à 320p ; la lecture reprend au même moment, Original (direct play) revient au fichier, et le film suivant repart du fichier tel quel.";
      de = "Jellyfin spielt auf diesem Computer Dateien so ab, wie sie sind (Direktwiedergabe): mpv spielt fast alles, und nixbook hebt jellyfin-mpv-shims Grenze von 10 Mbit/s für Server auf, die es nicht im lokalen Netz sieht (hinter einer öffentlichen Adresse, einem Reverse-Proxy oder einem VPN), wegen der der Server die meisten 1080p- und alle 4K-Dateien transkodierte. Eine Grenze kann noch von Einstellungen > Apps & Konten > Jellyfin (Streaming limit away from home, 0 = keine) oder vom Server kommen: Dashboard > Benutzer > der Benutzer > Bitratenlimit für Internet-Streaming, oder Dashboard > Wiedergabe > Streaming. Frag DAI „warum wird transkodiert?“: Es liest die Gründe des Servers (ContainerBitrateExceedsLimit ist eine Bitratengrenze). Um die Qualität des laufenden Films zu senken (langsame Verbindung): das Zahnrad in mpvs Leiste listet die Kopien, die der Server live erzeugen kann, von 1080p 20 Mbps bis 320p; es geht an derselben Stelle weiter, Original (direct play) kehrt zur Datei zurück, und der nächste Film startet wieder mit der Datei selbst.";
      vi = "Jellyfin trên máy này phát tệp nguyên bản (phát trực tiếp): mpv phát được gần như mọi thứ, và nixbook bỏ giới hạn 10 Mbit/s của jellyfin-mpv-shim cho máy chủ không nằm trong mạng nội bộ (sau địa chỉ công khai, reverse proxy hay VPN), giới hạn khiến máy chủ chuyển mã phần lớn tệp 1080p và mọi tệp 4K. Giới hạn vẫn có thể đến từ Cài đặt > Ứng dụng & tài khoản > Jellyfin (Streaming limit away from home, 0 = không giới hạn) hoặc từ máy chủ: Bảng điều khiển > Người dùng > người dùng đó > Giới hạn bitrate phát trực tuyến qua Internet, hoặc Bảng điều khiển > Phát lại > Phát trực tuyến. Hỏi DAI \"sao lại chuyển mã?\": nó đọc lý do của máy chủ (ContainerBitrateExceedsLimit là giới hạn bitrate). Để giảm chất lượng của phim đang phát (mạng chậm): nút bánh răng trên thanh điều khiển của mpv liệt kê các bản mà máy chủ có thể chuyển mã tức thời, từ 1080p 20 Mbps đến 320p; phim tiếp tục từ đúng thời điểm đó, Original (direct play) quay lại tệp gốc, và phim tiếp theo lại bắt đầu bằng tệp gốc.";
    };
    jellyfinOffline = {
      en = "To download a Jellyfin film or episode and watch it offline: in the right sidebar's Jellyfin tab, click the download arrow on its card or poster, or on an episode's row in a series' episodes (the button beside Play next downloads the whole season shown). It is kept on this computer as the server has it (no conversion, its subtitles with it), downloaded in the background one at a time, and a download that stopped goes on from where it was. Downloads, at the top of the tab, lists them with their size, how each download goes and the free space; a click plays one, the bin removes it (a second click confirms), the cross cancels a download. What is downloaded plays from its file in mpv, where you stopped, with or without the server: without a network the tab shows your downloads by itself. How far you watched is sent to Jellyfin the next time it can be reached, and what you watched elsewhere comes back. Watching along in the Mesh needs the server's player: remove the download to share that one.";
      fr = "Pour télécharger un film ou un épisode Jellyfin et le regarder hors ligne : dans l'onglet Jellyfin du panneau de droite, cliquez sur la flèche de téléchargement de sa carte ou de son affiche, ou sur la ligne d'un épisode dans les épisodes d'une série (le bouton à côté de Play next télécharge toute la saison affichée). Il est gardé sur cet ordinateur tel que le serveur l'a (sans conversion, avec ses sous-titres), téléchargé en arrière-plan un à la fois, et un téléchargement interrompu reprend où il en était. Downloads, en haut de l'onglet, les liste avec leur taille, l'avancement de chaque téléchargement et l'espace libre ; un clic en lance un, la corbeille le supprime (un second clic confirme), la croix annule un téléchargement. Ce qui est téléchargé se lit depuis son fichier dans mpv, là où vous vous étiez arrêté, avec ou sans le serveur : sans réseau, l'onglet affiche de lui-même vos téléchargements. Votre progression est envoyée à Jellyfin dès qu'il est de nouveau joignable, et ce que vous avez regardé ailleurs revient. Regarder ensemble dans le Mesh passe par le lecteur du serveur : supprimez le téléchargement pour partager celui-là.";
      de = "Einen Jellyfin-Film oder eine Folge herunterladen und offline ansehen: Im Jellyfin-Tab der rechten Seitenleiste auf den Download-Pfeil seiner Karte oder seines Posters klicken, oder in den Folgen einer Serie auf den der Zeile (der Knopf neben Play next lädt die ganze gezeigte Staffel). Die Datei bleibt auf diesem Computer, so wie der Server sie hat (ohne Umwandlung, mit ihren Untertiteln), wird im Hintergrund nacheinander geladen, und ein unterbrochener Download macht dort weiter, wo er war. Downloads oben im Tab listet sie mit Größe, Fortschritt und freiem Platz; ein Klick spielt eine ab, der Papierkorb entfernt sie (ein zweiter Klick bestätigt), das Kreuz bricht einen Download ab. Heruntergeladenes spielt aus seiner Datei in mpv, dort wo du aufgehört hast, mit oder ohne Server: ohne Netz zeigt der Tab von selbst deine Downloads. Wie weit du geschaut hast, geht an Jellyfin, sobald es wieder erreichbar ist, und was du anderswo geschaut hast, kommt zurück. Gemeinsam schauen im Mesh braucht den Player des Servers: entferne den Download, um das zu teilen.";
      vi = "Để tải một phim hay một tập Jellyfin về và xem ngoại tuyến: trong thẻ Jellyfin của thanh bên phải, bấm mũi tên tải xuống trên thẻ hoặc áp phích của nó, hoặc trên dòng của một tập trong danh sách tập của phim bộ (nút cạnh Play next tải cả mùa đang hiện). Tệp được giữ trên máy này đúng như máy chủ có (không chuyển đổi, kèm phụ đề), tải trong nền từng cái một, và lượt tải bị dừng sẽ tiếp tục từ chỗ cũ. Downloads ở đầu thẻ liệt kê chúng với dung lượng, tiến độ tải và chỗ trống; bấm để phát, thùng rác để xóa (bấm lần hai để xác nhận), dấu chéo để hủy lượt tải. Thứ đã tải phát từ tệp của nó trong mpv, từ chỗ bạn dừng, có hay không có máy chủ: khi không có mạng, thẻ tự hiện các bản tải của bạn. Bạn xem đến đâu sẽ được gửi cho Jellyfin khi kết nối lại được, và những gì bạn xem ở nơi khác sẽ được cập nhật về. Xem cùng nhau trong Mesh cần trình phát của máy chủ: hãy xóa bản tải để chia sẻ.";
    };
    keepSync = {
      en = "To sync your notes with Google Keep, open the Notes window and click Keep (next to New): give it your Google account's email and its master token (the button beside the field opens gpsoauth's alternative flow, which explains how to get one). The two are kept in the keyring, never in the notes nor in the settings. What you change in the shell is pushed to Keep, what changes in Keep comes back (when both changed, the newer one wins); deletions are not synced: a note deleted in one place stays in the other. The shell syncs every keep.refreshMinutes (15) when keep.enable is on, and Sync now syncs at once. Settings > Apps & accounts > Google Keep has the interval and the two directions (keep.push sends the shell's new notes to Keep, keep.pull brings Keep's new notes in). Google has no public Keep API, so this goes through an unofficial client (gkeepapi).";
      fr = "Pour synchroniser vos notes avec Google Keep, ouvrez la fenêtre Notes et cliquez sur Keep (à côté de Nouveau) : donnez-lui l'email de votre compte Google et son master token (le bouton à côté du champ ouvre le flux alternatif de gpsoauth, qui explique comment l'obtenir). Les deux sont gardés dans le trousseau, jamais dans les notes ni dans les réglages. Ce que vous changez dans le shell est envoyé à Keep, ce qui change dans Keep revient ici (si les deux changent, le plus récent gagne) ; les suppressions ne sont pas synchronisées : une note supprimée d'un côté reste de l'autre. Le shell synchronise toutes les keep.refreshMinutes (15) si keep.enable est actif, et Synchroniser maintenant le fait tout de suite. Paramètres > Applications et comptes > Google Keep a l'intervalle et les deux sens (keep.push envoie les nouvelles notes du shell à Keep, keep.pull ramène les nouvelles notes de Keep). Google n'a pas d'API Keep publique, donc tout passe par un client non officiel (gkeepapi).";
      de = "Um deine Notizen mit Google Keep zu synchronisieren, öffne das Notizen-Fenster und klicke auf Keep (neben Neu): gib die E-Mail deines Google-Kontos und dessen Master-Token ein (der Knopf neben dem Feld öffnet gpsoauths alternativen Ablauf, der erklärt, wie man eines bekommt). Beides liegt im Schlüsselbund, nie in den Notizen und nie in den Einstellungen. Was du in der Shell änderst, wird zu Keep geschickt, was sich in Keep ändert, kommt zurück (ändern sich beide, gewinnt das neuere); Löschungen werden nicht synchronisiert: eine gelöschte Notiz bleibt an der anderen Stelle. Die Shell synchronisiert alle keep.refreshMinutes (15), wenn keep.enable an ist, und Jetzt synchronisieren macht es sofort. Einstellungen > Apps & Konten > Google Keep hat das Intervall und beide Richtungen (keep.push sendet die neuen Notizen der Shell an Keep, keep.pull holt Keeps neue Notizen). Google hat keine öffentliche Keep-API, das läuft also über einen inoffiziellen Client (gkeepapi).";
      vi = "Để đồng bộ ghi chú của bạn với Google Keep, mở cửa sổ Ghi chú và bấm Keep (cạnh nút Mới): nhập email tài khoản Google và master token của tài khoản (nút cạnh ô có nhập mở luồng thay thế của gpsoauth, giải thích cách lấy token này). Cả hai được giữ trong keyring, không bao giờ nằm trong ghi chú hay trong cài đặt. Những gì bạn sửa trong shell sẽ được gửi sang Keep, những gì đổi trong Keep sẽ quay lại (nếu cả hai đều đổi, bên nào mới hơn thắng); việc xóa không được đồng bộ: ghi chú bị xóa ở một nơi vẫn còn ở nơi kia. Shell đồng bộ mỗi keep.refreshMinutes (15) khi keep.enable bật, và nút Đồng bộ ngay làm ngay lập tức. Cài đặt > Ứng dụng & tài khoản > Google Keep có khoảng thời gian và hai chiều (keep.push gửi ghi chú mới của shell sang Keep, keep.pull lấy ghi chú mới từ Keep về). Google không có API Keep công khai, nên việc này đi qua một thư viện không chính thức (gkeepapi).";
    };
  };

  # Generic answers to "how do I …" questions; the configuration's own way
  # of doing it (a deploy tool, an update script) overrides one by name.
  defaultHowTo =
    calendarHowTo
    // shellHowTo
    // (
      if os != null then
        {
          apply = {
            en = "To apply a change to the NixOS configuration, run `sudo nixos-rebuild switch`.";
            fr = "Pour appliquer une modification de la configuration NixOS, lancez `sudo nixos-rebuild switch`.";
            de = "Um eine Änderung der NixOS-Konfiguration anzuwenden, führe `sudo nixos-rebuild switch` aus.";
            vi = "Để áp dụng thay đổi cấu hình NixOS, chạy `sudo nixos-rebuild switch`.";
          };
          update = {
            en = "To update the system, update nixpkgs (`sudo nix-channel --update`, or `nix flake update` for a flake) and run `sudo nixos-rebuild switch`.";
            fr = "Pour mettre à jour le système, mettez à jour nixpkgs (`sudo nix-channel --update`, ou `nix flake update` pour un flake) puis lancez `sudo nixos-rebuild switch`.";
            de = "Um das System zu aktualisieren, aktualisiere nixpkgs (`sudo nix-channel --update` oder `nix flake update` bei einem Flake) und führe `sudo nixos-rebuild switch` aus.";
            vi = "Để cập nhật hệ thống, cập nhật nixpkgs (`sudo nix-channel --update`, hoặc `nix flake update` với flake) rồi chạy `sudo nixos-rebuild switch`.";
          };
          rollback = {
            en = "To roll back (undo) the last system change, run `sudo nixos-rebuild switch --rollback`, or choose an older generation in the boot menu.";
            fr = "Pour revenir en arrière (annuler) la dernière modification du système, lancez `sudo nixos-rebuild switch --rollback`, ou choisissez une génération plus ancienne dans le menu de démarrage.";
            de = "Um die letzte Systemänderung zurückzusetzen (rückgängig zu machen), führe `sudo nixos-rebuild switch --rollback` aus oder wähle im Bootmenü eine ältere Generation.";
            vi = "Để quay lại (hoàn tác) thay đổi hệ thống gần nhất, chạy `sudo nixos-rebuild switch --rollback`, hoặc chọn một thế hệ (generation) cũ hơn trong menu khởi động.";
          };
          generations = {
            en = "To list the system generations (previous versions of the system), run `nixos-rebuild list-generations`.";
            fr = "Pour lister les générations du système (versions précédentes du système), lancez `nixos-rebuild list-generations`.";
            de = "Um die Systemgenerationen (frühere Versionen des Systems) aufzulisten, führe `nixos-rebuild list-generations` aus.";
            vi = "Để liệt kê các thế hệ (generation, phiên bản trước) của hệ thống, chạy `nixos-rebuild list-generations`.";
          };
          gc = {
            en = "To free disk space, delete old generations and unused packages with `sudo nix-collect-garbage -d` (garbage collection), then apply the configuration again to clean the boot menu.";
            fr = "Pour libérer de l'espace disque, supprimez les anciennes générations et les paquets inutilisés avec `sudo nix-collect-garbage -d` (ramasse-miettes), puis appliquez de nouveau la configuration pour nettoyer le menu de démarrage.";
            de = "Um Speicherplatz freizugeben, lösche alte Generationen und ungenutzte Pakete mit `sudo nix-collect-garbage -d` (Garbage Collection) und wende die Konfiguration erneut an, um das Bootmenü aufzuräumen.";
            vi = "Để giải phóng dung lượng đĩa, xóa các thế hệ cũ và gói không dùng bằng `sudo nix-collect-garbage -d` (dọn rác), rồi áp dụng lại cấu hình để dọn menu khởi động.";
          };
          search = {
            en = "To find a package, run `nix search nixpkgs <name>` or search https://search.nixos.org/packages.";
            fr = "Pour trouver un paquet, lancez `nix search nixpkgs <nom>` ou cherchez sur https://search.nixos.org/packages.";
            de = "Um ein Paket zu finden, führe `nix search nixpkgs <name>` aus oder suche auf https://search.nixos.org/packages.";
            vi = "Để tìm một gói, chạy `nix search nixpkgs <tên>` hoặc tìm trên https://search.nixos.org/packages.";
          };
          try = {
            en = "To try a program without installing it, run `nix shell nixpkgs#<name>` (or `nix run nixpkgs#<name>`).";
            fr = "Pour essayer un programme sans l'installer, lancez `nix shell nixpkgs#<nom>` (ou `nix run nixpkgs#<nom>`).";
            de = "Um ein Programm ohne Installation auszuprobieren, führe `nix shell nixpkgs#<name>` (oder `nix run nixpkgs#<name>`) aus.";
            vi = "Để dùng thử một chương trình mà không cài, chạy `nix shell nixpkgs#<tên>` (hoặc `nix run nixpkgs#<tên>`).";
          };
          install = {
            en = "To install a program for good, add it to environment.systemPackages (system) or home.packages (Home Manager) in the configuration, then apply it.";
            fr = "Pour installer un programme durablement, ajoutez-le à environment.systemPackages (système) ou home.packages (Home Manager) dans la configuration, puis appliquez-la.";
            de = "Um ein Programm dauerhaft zu installieren, füge es in der Konfiguration zu environment.systemPackages (System) oder home.packages (Home Manager) hinzu und wende sie an.";
            vi = "Để cài một chương trình lâu dài, thêm nó vào environment.systemPackages (hệ thống) hoặc home.packages (Home Manager) trong cấu hình, rồi áp dụng.";
          };
          logs = {
            en = "To see a service's logs, run `journalctl -u <service>` (`journalctl --user -u <service>` for a user service); `systemctl status <service>` shows whether it is running.";
            fr = "Pour voir les journaux (logs) d'un service, lancez `journalctl -u <service>` (`journalctl --user -u <service>` pour un service utilisateur) ; `systemctl status <service>` indique s'il tourne.";
            de = "Um die Protokolle (Logs) eines Dienstes zu sehen, führe `journalctl -u <dienst>` aus (`journalctl --user -u <dienst>` für einen Benutzerdienst); `systemctl status <dienst>` zeigt, ob er läuft.";
            vi = "Để xem nhật ký (log) của một dịch vụ, chạy `journalctl -u <dịch vụ>` (`journalctl --user -u <dịch vụ>` với dịch vụ người dùng); `systemctl status <dịch vụ>` cho biết nó có đang chạy không.";
          };
          options = {
            en = "To look up configuration options, run `man configuration.nix` (NixOS) or `man home-configuration.nix` (Home Manager), or search https://search.nixos.org/options.";
            fr = "Pour chercher des options de configuration, lancez `man configuration.nix` (NixOS) ou `man home-configuration.nix` (Home Manager), ou cherchez sur https://search.nixos.org/options.";
            de = "Um Konfigurationsoptionen nachzuschlagen, führe `man configuration.nix` (NixOS) oder `man home-configuration.nix` (Home Manager) aus oder suche auf https://search.nixos.org/options.";
            vi = "Để tra cứu tùy chọn cấu hình, chạy `man configuration.nix` (NixOS) hoặc `man home-configuration.nix` (Home Manager), hoặc tìm trên https://search.nixos.org/options.";
          };
        }
      else
        {
          apply = {
            en = "To apply a change to the Home Manager configuration, run `home-manager switch`.";
            fr = "Pour appliquer une modification de la configuration Home Manager, lancez `home-manager switch`.";
            de = "Um eine Änderung der Home-Manager-Konfiguration anzuwenden, führe `home-manager switch` aus.";
            vi = "Để áp dụng thay đổi cấu hình Home Manager, chạy `home-manager switch`.";
          };
          generations = {
            en = "To list the Home Manager generations (previous versions), run `home-manager generations`; run a generation's `activate` script to roll back to it.";
            fr = "Pour lister les générations Home Manager (versions précédentes), lancez `home-manager generations` ; lancez le script `activate` d'une génération pour y revenir.";
            de = "Um die Home-Manager-Generationen (frühere Versionen) aufzulisten, führe `home-manager generations` aus; das `activate`-Skript einer Generation setzt auf sie zurück.";
            vi = "Để liệt kê các thế hệ Home Manager (phiên bản trước), chạy `home-manager generations`; chạy script `activate` của một thế hệ để quay lại nó.";
          };
          gc = {
            en = "To free disk space, run `home-manager expire-generations '-30 days'` then `nix-collect-garbage` (garbage collection).";
            fr = "Pour libérer de l'espace disque, lancez `home-manager expire-generations '-30 days'` puis `nix-collect-garbage` (ramasse-miettes).";
            de = "Um Speicherplatz freizugeben, führe `home-manager expire-generations '-30 days'` und dann `nix-collect-garbage` (Garbage Collection) aus.";
            vi = "Để giải phóng dung lượng đĩa, chạy `home-manager expire-generations '-30 days'` rồi `nix-collect-garbage` (dọn rác).";
          };
          search = {
            en = "To find a package, run `nix search nixpkgs <name>` or search https://search.nixos.org/packages.";
            fr = "Pour trouver un paquet, lancez `nix search nixpkgs <nom>` ou cherchez sur https://search.nixos.org/packages.";
            de = "Um ein Paket zu finden, führe `nix search nixpkgs <name>` aus oder suche auf https://search.nixos.org/packages.";
            vi = "Để tìm một gói, chạy `nix search nixpkgs <tên>` hoặc tìm trên https://search.nixos.org/packages.";
          };
          try = {
            en = "To try a program without installing it, run `nix shell nixpkgs#<name>` (or `nix run nixpkgs#<name>`).";
            fr = "Pour essayer un programme sans l'installer, lancez `nix shell nixpkgs#<nom>` (ou `nix run nixpkgs#<nom>`).";
            de = "Um ein Programm ohne Installation auszuprobieren, führe `nix shell nixpkgs#<name>` (oder `nix run nixpkgs#<name>`) aus.";
            vi = "Để dùng thử một chương trình mà không cài, chạy `nix shell nixpkgs#<tên>` (hoặc `nix run nixpkgs#<tên>`).";
          };
          install = {
            en = "To install a program for good, add it to home.packages in the Home Manager configuration, then run `home-manager switch`.";
            fr = "Pour installer un programme durablement, ajoutez-le à home.packages dans la configuration Home Manager, puis lancez `home-manager switch`.";
            de = "Um ein Programm dauerhaft zu installieren, füge es in der Home-Manager-Konfiguration zu home.packages hinzu und führe `home-manager switch` aus.";
            vi = "Để cài một chương trình lâu dài, thêm nó vào home.packages trong cấu hình Home Manager, rồi chạy `home-manager switch`.";
          };
          logs = {
            en = "To see a user service's logs, run `journalctl --user -u <service>`; `systemctl --user status <service>` shows whether it is running.";
            fr = "Pour voir les journaux (logs) d'un service utilisateur, lancez `journalctl --user -u <service>` ; `systemctl --user status <service>` indique s'il tourne.";
            de = "Um die Protokolle (Logs) eines Benutzerdienstes zu sehen, führe `journalctl --user -u <dienst>` aus; `systemctl --user status <dienst>` zeigt, ob er läuft.";
            vi = "Để xem nhật ký (log) của dịch vụ người dùng, chạy `journalctl --user -u <dịch vụ>`; `systemctl --user status <dịch vụ>` cho biết nó có đang chạy không.";
          };
          options = {
            en = "To look up Home Manager options, run `man home-configuration.nix` or search https://home-manager-options.extranix.com.";
            fr = "Pour chercher des options Home Manager, lancez `man home-configuration.nix` ou cherchez sur https://home-manager-options.extranix.com.";
            de = "Um Home-Manager-Optionen nachzuschlagen, führe `man home-configuration.nix` aus oder suche auf https://home-manager-options.extranix.com.";
            vi = "Để tra cứu tùy chọn Home Manager, chạy `man home-configuration.nix` hoặc tìm trên https://home-manager-options.extranix.com.";
          };
        }
    );
  packages =
    config.home.packages ++ lib.optionals (osConfig != null) osConfig.environment.systemPackages;

  # The Neovim keymaps, for scripts/assistant-facts.py.
  nvimInfo = {
    inherit (cfg.assistant.nixvim) leader localLeader keymaps;
  };
  # What scripts/assistant-facts.py turns into facts and the AI context.
  howTo = lib.filterAttrs (_: v: v != null) cfg.assistant.howTo;
  contextInfo = {
    nvim = nvimInfo;
    os = cfg.assistant.os;
    inherit howTo;
  };

  # Machine context for the Intelligence tab's system prompt
  # (services/Ai.qml appends it while ai.includeSystemContext is on), plus the
  # niri keybinds and Neovim keymaps when there are any. No secrets: it is a
  # store path.
  systemContextFile =
    pkgs.runCommand "nixbook-shell-system-context.md"
      {
        header = cfg.assistant.context;
        niriKdl = cfg.assistant.niriConfig;
        info = builtins.toJSON contextInfo;
        passAsFile = [
          "header"
          "niriKdl"
          "info"
        ];
        nativeBuildInputs = [ pkgs.python3 ];
      }
      ''
        {
          printf '# About this machine (reference)\n'
          printf 'The sections below are generated from this machine'"'"'s configuration. Use them as reference together with your own knowledge: they do not limit what you can answer. Answer any question; when you are not sure, say so.\n\n'
          cat "$headerPath"
        } > "$out"
        if [ -s "$niriKdlPath" ]; then
          {
            printf '\n## Keyboard shortcuts (niri, rendered from the configuration)\n'
            printf 'The niri keybinds as configured (Mod = the Super/Windows key; a spawn of nixbook-shell ipc call <target> <fn> opens a shell panel).\n```kdl\n'
            # Store paths only add noise: /nix/store/<hash>-kitty-0.49/bin/kitty -> kitty
            ${lib.getExe pkgs.gawk} '/^binds \{/,/^\}/' "$niriKdlPath" \
              | ${lib.getExe pkgs.gnused} -E 's#/nix/store/[a-z0-9]{32}-[^/ "]*/bin/##g'
            printf '```\n'
          } >> "$out"
        fi
        python3 ${./scripts/assistant-facts.py} --markdown "$infoPath" >> "$out"
      '';

  # The short version DAI's system prompt carries (services/Ai.qml, the
  # bubble and the side panel): host, shell, enabled modules, the OS's main
  # facts and the niri binds one line each, at most 6000 characters; the
  # rest (how-tos, packages, Neovim keymaps…) is searched with the desktop
  # server's machine_help tool, in the whole file above. Deterministic, so
  # the prompt stays byte-stable for the model's prompt cache.
  systemContextSummaryFile =
    pkgs.runCommand "nixbook-shell-system-context-summary.md"
      {
        nativeBuildInputs = [ pkgs.python3 ];
      }
      ''
        python3 ${./scripts/context-summary.py} ${systemContextFile} 6000 > "$out"
      '';

  # The same, as retrievable one-sentence facts for the chat's config
  # assistant (services/ConfigAssistant.qml, no AI: it answers from these —
  # keys, modules, installed packages, settings). Built by
  # scripts/assistant-facts.py.
  systemFactsFile =
    let
      info = {
        host = if osConfig != null then osConfig.networking.hostName else "unknown";
        user = config.home.username;
        inherit (cfg.assistant) coreFacts modules;
        pinned = lib.genAttrs pinnedPaths (
          path: lib.attrByPath (lib.splitString "." path) null pinnedSettings
        );
        packages = names packages;
        # Every setting the shell has (answers naming another are flagged).
        settingPaths = settingsLib.flattenPaths [ ] settingsLib.builtinDefaults ++ settingsLib.liveKeys;
        inherit (contextInfo) nvim os howTo;
      };
    in
    pkgs.runCommand "nixbook-shell-system-facts.json"
      {
        info = builtins.toJSON info;
        niriKdl = cfg.assistant.niriConfig;
        passAsFile = [
          "info"
          "niriKdl"
        ];
        nativeBuildInputs = [ pkgs.python3 ];
      }
      ''
        ${lib.getExe pkgs.gawk} '/^binds \{/,/^\}/' "$niriKdlPath" \
          | ${lib.getExe pkgs.gnused} -E 's#/nix/store/[a-z0-9]{32}-[^/ "]*/bin/##g' > binds.kdl
        python3 ${./scripts/assistant-facts.py} "$infoPath" binds.kdl > "$out"
      '';

  # Four-language sentence, as scripts/assistant-facts.py expects.
  factType = lib.types.submodule {
    options = lib.genAttrs [ "en" "fr" "de" "vi" ] (lang: lib.mkOption { type = lib.types.str; });
  };
in
{
  # The apps coloured like the shell are switched on from the Settings menu
  # now (appearance.wallpaperTheming.apps), live.
  imports =
    map
      (
        app:
        lib.mkRemovedOptionModule [ "programs" "nixbook-shell" "appTheming" app ] ''
          The apps coloured from the shell's palette are switched on and off in
          the shell: Settings > Appearance > Color generation > Apps.
        ''
      )
      [
        "vesktop"
        "youtubeMusic"
        "zen"
      ];

  options.programs.nixbook-shell = {
    enable = lib.mkEnableOption ''
      nixbook-shell, a Quickshell (QML) desktop shell (bar, dock, sidebars,
      launcher, notifications, lock screen, desktop widgets). It runs as the
      `nixbook-shell` user service, bound to `graphical-session.target`, under
      niri; bind keys to `nixbook-shell ipc call <target> <function>`
      to drive its panels'';

    package = lib.mkOption {
      type = lib.types.package;
      default =
        (import ./default.nix {
          inherit pkgs;
          inherit (vpnClients) withTailscale withNetbird;
        }).package;
      defaultText = lib.literalExpression "(import ./nixbook-shell { inherit pkgs; }).package";
      description = ''
        The `nixbook-shell` launcher. Build it with your own quickshell pin
        through `import ./nixbook-shell { inherit pkgs quickshellSrc; }`.
        Under NixOS, the tailscale / netbird CLIs are only bundled when the
        system enables `services.tailscale` / `services.netbird`
        (`withTailscale` / `withNetbird`); standalone, both are.
      '';
    };

    settings = lib.mkOption {
      type = lib.types.submodule settingsLib.settingsModule;
      default = { };
      # ~450 generated leaves: document the option, not every leaf.
      visible = "shallow";
      example = lib.literalExpression ''
        {
          bar.bottom = true;
          background.screenList = [ "eDP-1" ];
          appearance.theme = "persona";
          appearance.persona.variant = "p3r";
        }
      '';
      description = ''
        nixbook-shell settings (the dot-paths of
        `~/.config/nixbook-shell/config.json`, as nested attributes).

        Every key set here is applied on each activation and **locked** in the
        shell's Settings menu (red lock, control disabled); every key left unset
        stays editable from the menu and persists across restarts, reboots and
        switches. Removing a key unlocks it in the running shell after the next
        switch.

        The keys are typed options generated from the shell's built-in
        defaults (`builtin-defaults.json`), so a misspelt key fails
        evaluation. `nixbook-shell config diff` prints the settings changed
        from the menu as Nix lines; `nixbook-shell config pinned` lists the
        locked keys. Runtime state (wallpaper path, accent colour, avatar,
        preset metadata) has no option: the shell and its scripts own it.
      '';
    };

    selfImprove.enable = lib.mkEnableOption ''
      the desktop agent fixing this configuration's repository itself
      (`nixbook-improve`, services/SelfImprove.qml): fixes and polish only,
      each a pull request made with its own GitHub token (set in Settings >
      Self-improvement, kept in the keyring; never the user's gh login or ssh
      key), and apart the features asked for (never merged on its own).
      Without it the Settings sections, the agents' `report_problem`,
      `request_feature` and `list_requests` tools, their improvement ideas
      and `nixbook-improve`
      are absent or refuse; with it both stay off until turned on in
      Settings (`ai.improve.enable`, `ai.improve.features.enable`)'';

    ytmusic.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        YouTube Music in the background, without a window (`nixbook-ytmusic`):
        the side panel's YouTube Music tab lists the playlists of the YouTube
        session signed in from the browser, and the `nixbook-ytmusic` user
        unit (started when something plays) plays them with mpv, audio only,
        as an MPRIS player, scrobbled to Last.fm once signed in there;
        listening along (Mesh) follows a friend's song with it.
      '';
    };
    youtubeLinks.available = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether something on this machine brings YouTube links to the shell:
        the Zen extension `package.passthru.youtubeLinks` (with its native
        host), and `nixbook-youtube-link URL` in the http(s) link handler
        (nixbook's zenBrowserConfig installs both). Settings > Apps &
        accounts > YouTube links shows its switches only then. Whether the
        shell takes the links is the setting `media.youtubeLinks.enable` (off
        by default; from the menu, or `settings` here, which locks it there).
      '';
    };
    echoCancel.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Echo cancellation, toggled from the shell (quick toggle, the audio
        input dialog, the Mesh's listening-together bar): the
        `nixbook-echo-cancel` user unit runs PipeWire's WebRTC echo canceller
        with noise suppression, an "Echo-cancelled microphone" made the
        default input while it runs, so the computer's own sound stays out
        of calls. Needs PipeWire.

        The same unit makes voices clearer in calls, without AI (two
        switches in Settings > Sound, on by default): yours for the others
        (a speech equalizer, a compressor and a limiter before call apps
        record you), and theirs for you (a "Call voices" output with the
        same three, where the call apps play: `settings.audio.calls.apps`
        and `.sites`, also in that menu).
      '';
    };
    # Renamed to shell settings (editable in the menu too): forwarded, with a
    # warning (see `renamedToSettings` below).
    echoCancel.callApps = lib.mkOption {
      type = lib.types.nullOr (lib.types.listOf (lib.types.strMatching "[A-Za-z0-9 ._-]+"));
      default = null;
      visible = false;
      description = "Renamed: `settings.audio.calls.apps`.";
    };
    echoCancel.callSites = lib.mkOption {
      type = lib.types.nullOr (lib.types.listOf (lib.types.strMatching ''[^"\\]+''));
      default = null;
      visible = false;
      description = "Renamed: `settings.audio.calls.sites`.";
    };

    accounts.googleClient = lib.mkOption {
      type = lib.types.nullOr lib.types.path;
      default = null;
      description = ''
        A Google OAuth client (a "Desktop app" client's downloaded JSON) the
        accounts window uses when the user set none up themselves: they add
        a Google account with no Google Cloud project of their own. Installed
        as `~/.config/nixbook-accounts/google-client.json`. A desktop app's
        client secret isn't confidential (Google's own words): anyone with
        it can start a sign-in under that app's name, never into someone's
        account without them.
      '';
    };

    cliphist.enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Run the cliphist store daemon the shell's clipboard history (search
        `clipboardToggle`) reads from. Turn it off if something else already
        runs `cliphist store`.
      '';
    };

    splash.enable = lib.mkOption {
      type = lib.types.nullOr lib.types.bool;
      default = null;
      visible = false;
      description = "Renamed: `settings.appearance.loadingScreen.early`.";
    };

    # "The shell's palette": the one it shows, the wallpaper's or a theme
    # variant's own (Persona, Chiikawa, Cyberpunk…), light or dark. Which apps
    # follow it is chosen in the shell (Settings > Appearance > Color
    # generation > Apps); only what has to be set up outside it is here.
    appTheming = {
      qt.enable = lib.mkEnableOption ''
        Qt apps following the shell's palette when "Qt & KDE" is on in the
        shell's Settings (Appearance > Color generation > Apps): Qt goes
        through qt6ct/qt5ct with the Breeze style and a custom palette (the
        colour scheme the shell generates). KDE apps (Dolphin…) get the same
        scheme in ~/.config/kdeglobals from the shell alone. Running apps
        follow palette changes. Sets `qt.*`: turn off anything else theming Qt
        (e.g. stylix's `qt` target)
      '';
    };

    desktopMcp = {
      settings = lib.mkOption {
        type = (pkgs.formats.json { }).type;
        default = { };
        example = lib.literalExpression ''
          {
            inputDenyApps = [ "^org\\.gnome\\.Nautilus$" ];
            browser.blockedSites = [ "://([^/]*\\.)?mybank\\." ];
          }
        '';
        description = ''
          The safety rules of `nixbook-desktop-mcp`, the desktop control MCP
          server AI agents (Claude Code, opencode, the shell's AI chat…) use
          to see and drive the desktop, written to
          `~/.config/nixbook-shell/desktop-mcp.json`: Nix-only on purpose, so
          nothing that changes the shell's settings can loosen them.
          `inputDenyApps`, `inputDenyTitles` (regexes: no keyboard or pointer
          input into those windows; set to replace the defaults, which cover
          terminals, password managers and password prompts),
          `shellIpcDenyTargets`, `allowSuperKey`, `maxTextLength` (typed text and
          tasks), `maxNoteLength` (a note), `notifyOnControl` (the default of
          the menu's "Notify when an agent starts driving the desktop"),
          `browser.blockedSites` / `browser.blockedContainers`,
          `pages.blockedApps`, `habitsIgnoreApps`, `habitsIgnoreTitles`,
          `habitsMusicIgnorePlayers`, `privateIgnoreApps`, `privateIgnoreTitles`.

          The agents' preferences are shell settings instead, editable in
          Settings > AI assistant or set here in `settings.ai.agents` (then
          locked in the menu): the tool groups (`tools`: observe, screen,
          windows, input, shell, memory, personal, ui, pages),
          `askBeforeSending`, `actionsPerMinute`, the screenshots, OCR
          languages, memory, initiative, routine and habits limits.
          `nixbook-desktop-mcp config` prints the effective settings.
        '';
      };

      http = {
        enable = lib.mkEnableOption ''
          the desktop control MCP server over HTTP, for agents that can't
          start it themselves (the `nixbook-desktop-mcp` user service). It
          listens on 127.0.0.1 only, so nothing off this machine can reach
          it and no firewall port is opened; clients need the bearer token
          from `nixbook-desktop-mcp token`, and must run as this user'';
        port = lib.mkOption {
          type = lib.types.port;
          default = 7823;
          description = "Port on 127.0.0.1 of the HTTP MCP endpoint (`/mcp`).";
        };
      };

      browserAccessibility = lib.mkOption {
        type = lib.types.bool;
        default = true;
        description = ''
          The `ui` tools in Firefox-based and Chromium/Electron apps: sets
          `GNOME_ACCESSIBILITY` and `ACCESSIBILITY_ENABLED` in the session so
          they publish their accessibility tree (GTK and Qt apps always do).
          They then keep it up to date on every page change, all session long:
          more CPU, memory and scrolling jank in heavy pages. Off, agents read
          those apps with screenshots. Apps started before need a restart.
          Electron apps' pages also need `--force-renderer-accessibility` on
          their command line (the variables alone leave them empty): nixbook
          wraps Vesktop, Slack and YouTube Music with it
          (nixbookShellConfig.electronAccessibility, which follows this).
        '';
      };

      habits.enable = lib.mkEnableOption ''
        usage habits for good (otherwise Settings > Memory turns them
        on and off): the `nixbook-habits` user service counts, on this
        machine and without any model, which app has the focus and for how
        long, the windows opened, the layouts restored and the themes chosen
        (app ids and times only: never window titles, files or input, but
        the cues of learned routines keep device and network names, and the
        music taste each track's artist, title and album, a year;
        nothing while locked, while an agent acts, for password managers or
        private browser windows). The launcher ranks apps with it, a weekly
        report sums it up, a theme switched at the same hour is suggested
        then, and agents get a short summary. Tune it in Settings > Memory >
        Usage habits, or `settings.ai.agents`: `habitsKeepDays` (28),
        `habitsAgents` (`digest`, `timeline` or `off`), `habitsTheme`
        (`suggest`, `auto` or `off`), `habitsWeeklyReport`,
        `habitsOpenAtUsualTime` (desktop ids opened at their usual time),
        `habitsMusic` (the music every player plays teaches agents the
        user's taste), `habitsMusicKeepDays` (365); what is never recorded:
        `desktopMcp.settings` `habitsIgnoreApps`, `habitsIgnoreTitles`,
        `habitsMusicIgnorePlayers`'';
    };

    electronBridge.apps = lib.mkOption {
      type = lib.types.listOf (
        lib.types.submodule {
          options = {
            app = lib.mkOption {
              type = lib.types.strMatching "[a-z0-9][a-z0-9-]{0,31}";
              description = "The name agents know it by (`discord`).";
            };
            command = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              description = "The app's own command (not the bridged wrapper).";
            };
            markers = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              description = "Its store paths: a process naming one is the app.";
            };
            a11y = lib.mkOption {
              type = lib.types.bool;
              default = true;
              description = "With its accessibility tree on.";
            };
            openHosts = lib.mkOption {
              type = lib.types.listOf lib.types.str;
              default = [ ];
              description = "The hosts of the links it opens itself (`--open-host`).";
            };
          };
        }
      );
      default = [ ];
      description = ''
        The Electron apps started through `nixbook-electron-app`
        (`package.passthru.electronBridge`) on this machine. When it lists
        any, the `nixbook-electron-watch` user service watches them: one
        that runs without the bridge (it restarted itself, an autostart
        entry or another launcher started it) is restarted through it when
        it has just started and isn't in a call, otherwise you get a
        notification with "Restart with bridge" (never stopped unasked).
        Written to `~/.config/nixbook-shell/electron-bridge.json`. nixbook
        fills it from the apps lib/electronA11y.nix bridges.
      '';
    };

    assistant = {
      context = lib.mkOption {
        type = lib.types.lines;
        default = ''
          ## Desktop shell: nixbook-shell
          The bar, dock, sidebars, launcher, notifications, lock screen and desktop
          widgets are nixbook-shell, a Quickshell (QML) shell configured by the Home
          Manager module `programs.nixbook-shell`. Its settings live in
          `~/.config/nixbook-shell/config.json` and are edited from its Settings
          window ("Shell settings" in the launcher). Settings set in Nix
          (`programs.nixbook-shell.settings`) are locked in that window; everything
          else is editable there. `nixbook-shell config diff` prints the settings
          changed from the menu as Nix lines, `nixbook-shell ipc call <target>
          <function>` drives panels.

          Settings set in Nix on this machine:
          ${cfg.assistant.pinnedLines}

          ## Packages installed (Home Manager${lib.optionalString (osConfig != null) " and NixOS"})
          ${lib.concatStringsSep ", " (names packages)}
        '';
        defaultText = lib.literalMD "a description of the shell, the settings set in Nix and the installed packages";
        description = ''
          Markdown appended to the AI chat's system prompt while
          `ai.includeSystemContext` is on: what the assistant should know about
          this machine and how its configuration is changed. The niri keybinds
          (`assistant.niriConfig`) and Neovim keymaps (`assistant.nixvim`) are
          appended to it.
        '';
      };

      mcpServers = lib.mkOption {
        type = lib.types.attrsOf (pkgs.formats.json { }).type;
        default = {
          nixos.command = lib.getExe pkgs.mcp-nixos;
        };
        defaultText = lib.literalExpression "{ nixos.command = lib.getExe pkgs.mcp-nixos; }";
        example = lib.literalExpression ''
          {
            nixos.command = lib.getExe pkgs.mcp-nixos;
            trek = { type = "http"; url = "https://trek.example.org/mcp"; };
          }
        '';
        description = ''
          MCP servers DAI (the AI chat's assistant) gets besides the desktop one,
          in Claude Code's `mcpServers` format, written to
          `~/.config/nixbook-shell/assistant-mcp.json`. All their tools are
          allowed. Not given while the chat's tools are disabled. The default,
          [MCP-NixOS](https://mcp-nixos.io), answers from the real NixOS,
          Home Manager and nix-darwin package and option data instead of
          guessing. `desktop` is reserved. The file is in the Nix store,
          which every user can read: no tokens or secrets in `env` or
          `headers` (point the server at a file of its own instead).
        '';
      };

      pinnedLines = lib.mkOption {
        type = lib.types.str;
        readOnly = true;
        internal = true;
        default = lib.concatStringsSep "\n" (
          map (
            path:
            "- `${path}` = `${builtins.toJSON (lib.attrByPath (lib.splitString "." path) null pinnedSettings)}`"
          ) pinnedPaths
        );
        description = "The settings set in Nix, one Markdown list item each (for `assistant.context`).";
      };

      coreFacts = lib.mkOption {
        type = lib.types.listOf factType;
        default = [
          {
            en = "Shell settings (bar, dock, widgets, notifications, theme) set in Nix are in programs.nixbook-shell.settings of the Home Manager configuration; the others are changed in the shell's Settings window.";
            fr = "Les réglages du shell (barre, dock, widgets, notifications, thème) définis dans Nix sont dans programs.nixbook-shell.settings de la configuration Home Manager ; les autres se changent dans la fenêtre des paramètres du shell.";
            de = "In Nix gesetzte Shell-Einstellungen (Leiste, Dock, Widgets, Benachrichtigungen, Design) stehen in programs.nixbook-shell.settings der Home-Manager-Konfiguration; die übrigen werden im Einstellungsfenster der Shell geändert.";
            vi = "Thiết lập shell (thanh, dock, widget, thông báo, giao diện) đặt trong Nix nằm ở programs.nixbook-shell.settings của cấu hình Home Manager; các thiết lập khác đổi trong cửa sổ cài đặt của shell.";
          }
        ];
        description = ''
          Core statements for the config assistant (no AI), in English, French,
          German and Vietnamese: where and how this machine's configuration is
          changed and applied.
        '';
      };

      modules = {
        all = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "Configuration modules the config assistant knows of.";
        };
        enabled = lib.mkOption {
          type = lib.types.listOf lib.types.str;
          default = [ ];
          description = "The enabled ones among `modules.all`.";
        };
      };

      niriConfig = lib.mkOption {
        type = lib.types.str;
        default = "";
        example = lib.literalExpression "config.programs.niri.finalConfig";
        description = ''
          The rendered niri configuration (KDL): its `binds { … }` block
          becomes keybind facts and is appended to the AI context. Empty: no
          keybinds.
        '';
      };

      os = lib.mkOption {
        type = lib.types.attrsOf lib.types.anything;
        default = osInfo;
        defaultText = lib.literalMD "read from the evaluated NixOS (`osConfig`) and Home Manager configurations";
        description = ''
          The operating system as configured (NixOS release, kernel, host, time
          zone, locale, keyboard layout, bootloader, shell, editor, Nix,
          accounts, and `toggles`: every NixOS and Home Manager option set with
          a real `enable` option, discovered from the options trees, on or off
          — the NixOS ones need nixbook-shell's NixOS module), for the
          config assistant ("which kernel?", "is bluetooth enabled?", "which
          services are enabled?") and the AI context. Built from the evaluated
          configuration; override a key to correct or hide it (null).
        '';
      };

      howTo = lib.mkOption {
        type = lib.types.attrsOf (lib.types.nullOr factType);
        default = { };
        description = ''
          Answers to "how do I …" questions about the system, by name: `apply`,
          `update`, `rollback`, `generations`, `gc`, `search`, `try`,
          `install`, `logs`, `options` (generic NixOS ones by default, Home
          Manager ones without NixOS), and how the calendars, contacts and
          to-do list sync through the shell's accounts: `calendarConnect`,
          `calendarOtherAccounts`, `calendarEvents`, `calendarReminders`, `calendarTasks`,
          `calendarTroubleshoot`. Set one to your configuration's own way
          (a deploy tool, an update script), or to null to drop it; the others
          keep their default.
        '';
      };

      nixvim = {
        keymaps = lib.mkOption {
          type = lib.types.listOf (
            lib.types.submodule {
              options = {
                key = lib.mkOption {
                  type = lib.types.str;
                  description = "The key sequence, as in nixvim (`<leader>ff`, `<C-p>`, `gd`).";
                };
                mode = lib.mkOption {
                  type = with lib.types; either str (listOf str);
                  default = "n";
                  description = "Mode(s), as in nixvim (`\"\"` = normal, visual and operator-pending).";
                };
                action = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "The mapped keys or command (`:bnext<CR>`), or Lua code when `lua`.";
                };
                lua = lib.mkOption {
                  type = lib.types.bool;
                  default = false;
                  description = "Whether `action` is Lua code.";
                };
                desc = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  description = "What it does (else it is described from `action`).";
                };
                scope = lib.mkOption {
                  type = lib.types.nullOr lib.types.str;
                  default = null;
                  example = "filetype:markdown";
                  description = ''
                    Where it applies: null (everywhere), `event:<Event>`
                    (`event:LspAttach`: buffers with an LSP server),
                    `filetype:<ft>` or `file:<runtime file>`.
                  '';
                };
              };
            }
          );
          default = nixvimKeymaps;
          defaultText = lib.literalMD ''
            the keymaps of the evaluated `programs.nixvim` configuration when
            nixvim's Home Manager module is imported and enabled (`keymaps`,
            `keymapsOnEvents`, `lsp.keymaps`, `files.<name>.keymaps`), else `[ ]`
          '';
          description = ''
            Neovim keymaps for the config assistant (listed and looked up by key,
            "what does <leader>ff do in vim?") and the AI context. Read from the
            final nixvim configuration, so an override anywhere shows here as
            Neovim gets it. A later keymap for the same key, modes and scope
            replaces an earlier one.
          '';
        };
        leader = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = if nixvimEnabled then nixvim.globals.mapleader or null else null;
          defaultText = lib.literalExpression "config.programs.nixvim.globals.mapleader or null";
          description = "Neovim's `mapleader` (null: its default, backslash).";
        };
        localLeader = lib.mkOption {
          type = lib.types.nullOr lib.types.str;
          default = if nixvimEnabled then nixvim.globals.maplocalleader or null else null;
          defaultText = lib.literalExpression "config.programs.nixvim.globals.maplocalleader or null";
          description = "Neovim's `maplocalleader` (null: its default, backslash).";
        };
      };
    };
  };

  config = lib.mkIf cfg.enable (
    lib.mkMerge [
      {
        warnings =
          map (
            key:
            "programs.nixbook-shell.settings.${key} was removed (it did nothing) and is ignored: remove it."
          ) (settingsLib.removedKeysSet cfg.settings)
          ++ lib.concatMap (
            r:
            lib.optional (r.value != null)
              "programs.nixbook-shell.${r.from} is now the shell setting `settings.${r.to}` (also editable in the Settings menu while not set in Nix): set that instead."
          ) renamedToSettings
          ++ lib.optional (cfg.settings.appearance.persona.enable != null) ''
            programs.nixbook-shell.settings.appearance.persona.enable is deprecated: use
            appearance.theme = "${
              if cfg.settings.appearance.persona.enable then "persona" else "material"
            }" (the themes are in nixbook-shell/src/modules/common/themes.json).
          '';

        assertions = [
          {
            assertion = movedAgentKeys == [ ];
            message = ''
              programs.nixbook-shell.desktopMcp.settings sets ${lib.concatStringsSep ", " movedAgentKeys}:
              the agents' preferences are shell settings now (Settings > AI assistant),
              set in Nix as programs.nixbook-shell.settings.ai.agents.<key>.
            '';
          }
        ];
        programs.nixbook-shell.settings = lib.mkMerge (
          map (
            r: lib.mkIf (r.value != null) (lib.setAttrByPath (lib.splitString "." r.to) r.value)
          ) renamedToSettings
        );

        # Defaults one by one, so setting one answer keeps the others.
        programs.nixbook-shell.assistant.howTo = lib.mapAttrs (_: lib.mkDefault) defaultHowTo;

        xdg.configFile."quickshell/${configName}".source = cfg.package.passthru.shell;

        # Kanji drawn by the shell in their Japanese forms: Inter has no CJK
        # glyphs, and fontconfig's own fallback for them was Noto Sans CJK KR
        # (Korean shapes of the same characters), wrong for a Japanese
        # interface (language.japanese.enable) and the Anki cards. Only the
        # shell's process (prgname quickshell, .quickshell-wrapped): other
        # apps keep their fallback.
        xdg.configFile."fontconfig/conf.d/56-nixbook-shell-japanese.conf".text = ''
          <?xml version="1.0"?>
          <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
          <fontconfig>
            <match target="pattern">
              <test name="prgname" compare="contains"><string>quickshell</string></test>
              <edit name="family" mode="append" binding="strong"><string>Noto Sans CJK JP</string></edit>
            </match>
          </fontconfig>
        '';

        # Terminal theming (appearance.wallpaperTheming.enableTerminal,
        # scripts/colors/applycolor.sh): kitty reads the generated theme,
        # last so it wins over stylix's colours (`include`: kitty skips it,
        # with a log line, while theming is off and the file is gone; its
        # globinclude takes no absolute path), and reloads it on SIGUSR1;
        # other terminals get the colours as escape sequences, written to the
        # open ones and replayed by each new interactive shell.
        programs.kitty.extraConfig = lib.mkIf config.programs.kitty.enable (
          lib.mkAfter "include ${terminalThemeDir}/kitty-theme.conf"
        );
        programs.zsh.initContent = lib.mkIf config.programs.zsh.enable (
          lib.mkAfter (replayTerminalColors + failedCommandZsh)
        );
        programs.bash.initExtra = lib.mkIf config.programs.bash.enable (
          lib.mkAfter (replayTerminalColors + failedCommandBash)
        );

        # The manifest the shell reads to know which settings Nix owns: every
        # pinned leaf path. Drives the red lock icon and the disabled control in
        # the Settings menu (src/modules/common/NixManaged.qml).
        xdg.configFile."nixbook-shell/nix-managed.json".source = nixManagedFile;
        xdg.configFile."nixbook-accounts/google-client.json" =
          lib.mkIf (cfg.accounts.googleClient != null)
            {
              source = cfg.accounts.googleClient;
            };
        # ...and their values: NixManaged.qml restores any pinned key that gets
        # changed at runtime (menu, QuickConfig, IPC, scripts); `nixbook-shell config`
        # reads them too.
        xdg.configFile."nixbook-shell/nix-pinned-values.json".source = pinnedFile;
        # Machine context for the AI assistant (see above).
        xdg.configFile."nixbook-shell/system-context.md".source = systemContextFile;
        xdg.configFile."nixbook-shell/system-context-summary.md".source = systemContextSummaryFile;
        xdg.configFile."nixbook-shell/system-facts.json".source = systemFactsFile;
        # Whether the machine sends YouTube links here (services/YouTubeMusic.qml).
        xdg.configFile."nixbook-shell/youtube-links.json".text = builtins.toJSON {
          inherit (cfg.youtubeLinks) available;
        };
        # Desktop control for AI agents (scripts/desktop-mcp.py).
        xdg.configFile."nixbook-shell/desktop-mcp.json".source =
          (pkgs.formats.json { }).generate "desktop-mcp.json"
            (
              cfg.desktopMcp.settings
              // {
                http.port = cfg.desktopMcp.http.port;
                habits = cfg.desktopMcp.habits.enable;
                # The fixer's availability: report_problem, request_feature,
                # list_requests, improvement ideas, Settings, nixbook-improve.
                improve = cfg.selfImprove.enable;
              }
            );
        # The AI chat's other MCP servers (assistant.mcpServers, services/Ai.qml).
        xdg.configFile."nixbook-shell/assistant-mcp.json".source =
          (pkgs.formats.json { }).generate "assistant-mcp.json"
            { inherit (cfg.assistant) mcpServers; };
        # The ui tools: Firefox-based and Chromium/Electron apps publish their
        # accessibility tree only when asked to (GTK and Qt apps always do).
        systemd.user.sessionVariables = lib.mkIf cfg.desktopMcp.browserAccessibility {
          GNOME_ACCESSIBILITY = "1";
          ACCESSIBILITY_ENABLED = "1";
        };

        # Launcher entry for the Settings window (nixbook-shell's own launcher, fuzzel…).
        xdg.desktopEntries.nixbook-shell-settings = {
          name = "Shell settings";
          genericName = "Desktop shell settings";
          comment = "Settings of the nixbook-shell desktop shell (bar, dock, widgets, theme…)";
          exec = "${lib.getExe cfg.package} ipc call settings open";
          icon = "preferences-desktop";
          terminal = false;
          categories = [
            "Settings"
            "DesktopSettings"
          ];
          settings.Keywords = "settings;preferences;shell;nixbook;bar;dock;theme;wallpaper;persona;";
        };

        # Launcher entry for the Tasks window (the to-do list, Google Tasks-like).
        xdg.desktopEntries.nixbook-shell-tasks = {
          name = "Tasks";
          genericName = "To-do list";
          comment = "Your tasks and their deadlines (Google Tasks once an account is connected)";
          exec = "${lib.getExe cfg.package} ipc call tasks open";
          icon = "x-office-calendar";
          terminal = false;
          categories = [
            "Office"
            "ProjectManagement"
          ];
          settings.Keywords = "tasks;todo;to-do;google tasks;deadline;checklist;";
        };

        # Launcher entry for the Notes window (the notes widget's notes).
        xdg.desktopEntries.nixbook-shell-notes = {
          name = "Notes";
          genericName = "Notes";
          comment = "Your desktop notes, searchable, pinned first";
          exec = "${lib.getExe cfg.package} ipc call notes launch";
          icon = "accessories-text-editor";
          terminal = false;
          categories = [
            "Office"
            "Utility"
          ];
          settings.Keywords = "notes;note;memo;sticky;jot;";
        };

        # Launcher entry for the Calendar window (every account's events,
        # through nixbook-accounts).
        xdg.desktopEntries.nixbook-shell-calendar = {
          name = "Calendar";
          genericName = "Calendar";
          comment = "Your calendars: the month, each day's events, new events";
          exec = "${lib.getExe cfg.package} ipc call calendar launch";
          icon = "x-office-calendar";
          terminal = false;
          categories = [
            "Office"
            "Calendar"
          ];
          settings.Keywords = "calendar;events;agenda;meeting;appointment;schedule;google calendar;icloud;";
        };

        # Launcher entry for the Contacts window (Google Contacts, through
        # nixbook-accounts).
        xdg.desktopEntries.nixbook-shell-contacts = {
          name = "Contacts";
          genericName = "Contacts";
          comment = "Your contacts: search, call, write, edit";
          exec = "${lib.getExe cfg.package} ipc call contacts launch";
          icon = "x-office-address-book";
          terminal = false;
          categories = [
            "Office"
            "ContactManagement"
          ];
          settings.Keywords = "contacts;people;address book;phone;email;google contacts;birthday;";
        };

        # Anki with the AnkiConnect add-on when Anki is turned on in Nix
        # (settings.anki.enable): the Anki desktop widget, the lock screen's
        # card and learning Japanese talk to it on 127.0.0.1:8765, which
        # answers local programs and http://localhost pages only. Turned on
        # from the menu, the shell uses any Anki with AnkiConnect added by
        # hand.
        # The romaji of Japanese text that isn't the shell's own (a song, a
        # window title) when learning Japanese is turned on in Nix
        # (settings.language.japanese.enable): MeCab and its dictionary,
        # ~320 MB. From the menu only, the shell's own strings still get
        # theirs (ja_JP@reading.json, made at build time).
        home.packages =
          lib.optional (cfg.settings.language.japanese.enable == true) cfg.package.passthru.jaReading
          ++ lib.optional (cfg.settings.anki.enable == true) (
            pkgs.anki.withAddons [
              pkgs.ankiAddons.anki-connect
              # The AnkiWeb account from the shell's settings.
              cfg.package.passthru.ankiAddon
            ]
          )
          ++ [
            cfg.package
            cfg.package.passthru.quickshell
            # `nixbook-accounts status|add|remove…` from a terminal too.
            cfg.package.passthru.accounts
            # The faces appearance.fonts names (fonts.nix).
            cfg.package.passthru.fonts
            # Condensed display face used by the optional Persona theme
            # (appearance.persona.fonts) for titles and numbers.
            pkgs.oswald
            # Rounded face used by the optional Chiikawa theme
            # (appearance.chiikawa.fonts, themes.json style.fonts).
            pkgs.nunito
            # Japanese (language.japanese.enable, the Anki cards): the face
            # the font rule below falls back to.
            pkgs.noto-fonts-cjk-sans
            # (Rajdhani, the Cyberpunk 2077 theme's condensed tech face, and
            # Zen Maru Gothic and Klee One, the Studio Ghibli theme's faces, are
            # in fonts.nix: nixpkgs doesn't ship them.)
            # `nixbook-desktop-mcp`: the desktop control MCP server, for
            # `claude mcp add` and the like, and its pause/resume kill switch.
            cfg.package.passthru.desktopMcp
          ];

        # The shell writes its settings, generated Material You palette and
        # wallpaper state into these; nothing creates them for us on a fresh user.
        #
        # config.json itself stays a real file (the shell rewrites it live from the
        # Settings panel, so it cannot be an xdg.configFile): every key Nix sets is
        # merged into it on each activation (Nix wins), every other key is left
        # alone. Runs after linkGeneration so the running shell, told to reload,
        # sees the new lock manifest too.
        home.activation.nixbookShellDirs = lib.hm.dag.entryAfter [ "writeBoundary" "linkGeneration" ] ''
          run mkdir -p \
            "''${XDG_CONFIG_HOME:-$HOME/.config}/nixbook-shell" \
            "''${XDG_STATE_HOME:-$HOME/.local/state}/quickshell/user/generated/wallpaper" \
            "''${XDG_CACHE_HOME:-$HOME/.cache}/quickshell/user/generated"

          shell_config="''${XDG_CONFIG_HOME:-$HOME/.config}/nixbook-shell/config.json"

          shell_tmp=$(mktemp -d)
          echo '{}' > "$shell_tmp/empty.json"
          shell_live="$shell_tmp/empty.json"
          shell_ok=1
          if [ -s "$shell_config" ]; then
            if ${lib.getExe pkgs.jq} -e 'type == "object"' "$shell_config" >/dev/null 2>&1; then
              shell_live="$shell_config"
            else
              warnEcho "nixbook-shell: $shell_config is not a valid JSON object, leaving it alone"
              shell_ok=0
            fi
          fi
          if [ "$shell_ok" = 1 ]; then
            if ${lib.getExe pkgs.jq} -n \
                  --slurpfile live "$shell_live" \
                  --slurpfile pinned ${pinnedFile} \
                  '$live[0] * $pinned[0]' > "$shell_tmp/config.json"; then
              # The user's only (their location, shared folders…).
              run install -m600 "$shell_tmp/config.json" "$shell_config"
            else
              warnEcho "nixbook-shell: failed to merge settings into $shell_config"
            fi
          fi
          rm -rf "$shell_tmp"

          # A running shell doesn't notice the swapped symlinks: have it re-read
          # the lock manifest, the pinned values and config.json. No-op when the
          # shell isn't running.
          if [ -z "''${DRY_RUN:-}" ]; then
            XDG_RUNTIME_DIR="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}" \
              ${lib.getExe cfg.package} ipc call nixManaged reload >/dev/null 2>&1 || true
          fi
        '';

        systemd.user.services.nixbook-shell = {
          Unit = {
            Description = "nixbook-shell Quickshell desktop shell";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
          };
          Service = {
            ExecStart = lib.getExe cfg.package;
            Restart = "on-failure";
            RestartSec = 2;
            # The shell itself ends at once; a helper it started that doesn't
            # (a live wallpaper's mpvpaper stuck in its own exit) held a
            # restart for systemd's 90 s, with no bar or panels meanwhile.
            TimeoutStopSec = 5;
            Slice = "app.slice";
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };

        # Started before the shell (Before=): a small instance that is up well
        # before the shell's QML has loaded. It quits by itself once the shell's
        # BootSplash is on screen (the marker below), or after 20 s.
        systemd.user.services.nixbook-shell-splash = {
          Unit = {
            Description = "nixbook-shell loading screen (until the shell is up)";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
            Before = [ "nixbook-shell.service" ];
          };
          Service = {
            Type = "simple";
            # Only while the shell isn't up yet (session start), never when a
            # switch (re)starts this unit under a running shell; and unless
            # the shell's setting appearance.loadingScreen.early is off.
            ExecCondition = toString splashCondition;
            # A marker left by the previous shell start in this session.
            ExecStartPre = "${pkgs.coreutils}/bin/rm -f %t/nixbook-shell/boot-splash-shown";
            ExecStart = "${lib.getExe cfg.package} splash";
            Restart = "no";
            Slice = "app.slice";
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };

        # The desktop control MCP server over HTTP (desktopMcp.http). It binds
        # 127.0.0.1 itself; the unit also keeps it off IPv6 and any socket
        # family but loopback TCP and Unix sockets (niri, Wayland, ydotoold).
        # The Electron apps' bridge watcher (electronBridge.apps): an app
        # running without its bridge, restarted through it while it is young
        # and not in a call, otherwise the user asked (notification).
        xdg.configFile."nixbook-shell/electron-bridge.json" = lib.mkIf (cfg.electronBridge.apps != [ ]) {
          text = builtins.toJSON { inherit (cfg.electronBridge) apps; };
        };
        systemd.user.services.nixbook-electron-watch = lib.mkIf (cfg.electronBridge.apps != [ ]) {
          Unit = {
            Description = "nixbook-shell: Electron apps running without their bridge";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
            X-Restart-Triggers = [ (builtins.toJSON cfg.electronBridge.apps) ];
          };
          Service = {
            ExecStart = "${cfg.package.passthru.electronBridge}/bin/nixbook-electron-app watch";
            Restart = "on-failure";
            RestartSec = 5;
            Slice = "app.slice";
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };

        systemd.user.services.nixbook-desktop-mcp = lib.mkIf cfg.desktopMcp.http.enable {
          Unit = {
            Description = "nixbook-shell desktop control MCP server (127.0.0.1 only)";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
          };
          Service = {
            ExecStart = "${lib.getExe cfg.package.passthru.desktopMcp} serve --http --port ${toString cfg.desktopMcp.http.port}";
            Restart = "on-failure";
            RestartSec = 2;
            Slice = "app.slice";
            NoNewPrivileges = true;
            RestrictAddressFamilies = [
              "AF_UNIX"
              "AF_INET"
            ];
            UMask = "0077";
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };

        # Usage habits: the recorder reads niri's event stream and writes
        # ~/.local/state/nixbook-shell/habits.* (0600). It needs no network
        # at all. On from Settings > Memory (`habits on`: the flag
        # file, and the unit started), or always with desktopMcp.habits.enable.
        systemd.user.services.nixbook-habits = {
          Unit = {
            Description = "nixbook-shell usage habits (counted locally, no model)";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
            ConditionPathExists = lib.mkIf (
              !cfg.desktopMcp.habits.enable
            ) "${config.xdg.stateHome}/nixbook-shell/habits-enabled";
          };
          Service = {
            ExecStart = "${lib.getExe cfg.package.passthru.desktopMcp} habits watch";
            Restart = "on-failure";
            RestartSec = 5;
            Slice = "background.slice";
            NoNewPrivileges = true;
            # AF_UNIX only already keeps it off the network (IPAddressDeny
            # needs root's BPF firewall: a user unit only logged a warning).
            RestrictAddressFamilies = [ "AF_UNIX" ];
            UMask = "0077";
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };

        # Started and stopped by the shell (services/EchoCancel.qml), not
        # at login by itself: the shell starts it again when it was on.
        # Started by `nixbook-ytmusic` when something plays (not at login).
        systemd.user.services.nixbook-ytmusic = lib.mkIf cfg.ytmusic.enable {
          Unit = {
            Description = "YouTube Music in the background (nixbook-shell)";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
          };
          Service = {
            ExecStart = "${lib.getExe cfg.package.passthru.ytmusic} serve";
            Restart = "on-failure";
            RestartSec = 3;
            Slice = "app.slice";
          };
        };

        systemd.user.services.nixbook-echo-cancel = lib.mkIf cfg.echoCancel.enable {
          Unit = {
            Description = "Echo cancellation for the microphone (nixbook-shell)";
            PartOf = [ "graphical-session.target" ];
            After = [
              "pipewire.service"
              "wireplumber.service"
            ];
          };
          Service = {
            ExecStart = "${lib.getExe cfg.package.passthru.echoCancel} run";
            ExecStartPost = "${lib.getExe cfg.package.passthru.echoCancel} post";
            ExecStopPost = "${lib.getExe cfg.package.passthru.echoCancel} restore";
            Restart = "on-failure";
            RestartSec = 3;
            Slice = "session.slice";
          };
        };

        systemd.user.services.cliphist = lib.mkIf cfg.cliphist.enable {
          Unit = {
            Description = "Clipboard history store for nixbook-shell (cliphist)";
            PartOf = [ "graphical-session.target" ];
            After = [ "graphical-session.target" ];
          };
          Service = {
            ExecStart = "${cfg.package.passthru.cliphistWatch}";
            Restart = "on-failure";
            RestartSec = 2;
            Slice = "background.slice";
            # The clipboard history (passwords copied, too): kept the user's
            # only, and off the network (it only talks to the compositor).
            NoNewPrivileges = true;
            RestrictAddressFamilies = [ "AF_UNIX" ];
            UMask = "0077";
          };
          Install.WantedBy = [ "graphical-session.target" ];
        };
      }

      # appTheming.qt: qt6ct/qt5ct pointed at the palette the shell renders.
      (lib.mkIf cfg.appTheming.qt.enable {
        qt =
          let
            appearance.Appearance = {
              custom_palette = true;
              color_scheme_path = "${appsDir}/qt-colors.conf";
              style = "Breeze";
            };
          in
          {
            enable = true;
            platformTheme.name = "qtct";
            style.name = "breeze";
            qt5ctSettings = appearance;
            qt6ctSettings = appearance;
          };
      })
    ]
  );
}
