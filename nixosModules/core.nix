{
  config,
  pkgs,
  lib,
  sources,
  ...
}:
let
  cfg = config.customNixOSModules;
in
{
  options.customNixOSModules.core = {
    amdgpuPsr = lib.mkOption {
      type = lib.types.enum [
        "off"
        "no-su"
        "on"
      ];
      default = "off";
      description = ''
        AMD Panel Self Refresh (eDP panels): lets the display pipe sleep while
        the screen content is static, a real idle-battery saving on laptops.
        - "off": PSR disabled (amdgpu.dcdebugmask=0x10), the long-standing
          workaround for amdgpu freezes (commit ac1c7574 "amd freeze").
        - "no-su": PSR on, only Selective Update disabled (dcdebugmask=0x200),
          the part behind most Rembrandt/Phoenix freezes and flicker.
        - "on": the kernel default.
        Ignored with the AMD gaming profile, which sets its own dcdebugmask.
      '';
    };
    enable = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Whether to enable the core NixOS module.

        This is the foundational system module that configures:
        - Boot: systemd-boot UEFI loader, plymouth splash screen (silent boot:
          only errors on the console, no cursor), latest kernel,
          LVM support, LUKS dm-crypt modules, keyboard backlight on initrd, IOMMU,
          NTFS + exFAT filesystem support for external drives
        - Kernel hardening: sysctl security settings (restrict BPF, perf events,
          ICMP redirects, source routing, suid dumps, kexec, TTY ldisc autoload,
          mmap ASLR entropy, etc.) and boot parameters (slab_nomerge,
          page allocator randomisation)
        - Boot: kernel command-line editor disabled (systemd-boot and lanzaboote)
        - Locale: Europe/Paris timezone, en_US locale for everything (messages,
          dates, numbers, units), French keyboard layout
        - Audio: PipeWire with ALSA and PulseAudio compatibility (PulseAudio disabled)
        - Hardware: firmware, Intel/AMD CPU microcode, Bluetooth (bluez), uinput
        - Security: rtkit, polkit (power actions without a password for the local user), U2F PAM (login + sudo), passwordless sudo for wheel,
          sudo executable by wheel members only
        - XDG portals: enabled (backends come from the compositor modules)
        - Nix daemon: lix package, weekly GC via nh clean (keeps the last 5 generations and 7d), store optimisation at 03:45,
          nix-command + flakes features, custom S3 binary cache, OOM-managed nix-daemon slice,
          builds at idle CPU/IO priority (no desktop stutter during updates)
        - Display: xserver disabled (Wayland-only), fonts dir enabled
        - Env: NIXOS_OZONE_WL=1, NIXPKGS_ALLOW_UNFREE=1
        - System state version: 24.05
      '';
    };
  };

  config = lib.mkIf cfg.core.enable {
    boot = {
      initrd = {
        availableKernelModules = [
          "nvme"
          "xhci_pci"
          "ahci"
          "usb_storage"
          "sd_mod"
          "ata_piix"
          "dm_crypt"
        ];
        services.lvm.enable = true;
      };
      # Bootloader.
      kernelModules = [
        "uinput"
        "usbhid"
      ];
      kernel = {
        sysctl = {
          # zram tuning (swap is compressed RAM, see zramSwap below): prefer
          # compressing cold pages early over dropping page cache, read swap
          # back one page at a time (no readahead: zram has no seek cost), and
          # avoid watermark-boost reclaim storms. Keeps the desktop responsive
          # under memory pressure. Values follow Pop!_OS / Fedora zram guidance.
          "vm.swappiness" = 180;
          "vm.page-cluster" = 0;
          "vm.watermark_boost_factor" = 0;
          "vm.watermark_scale_factor" = 125;

          # Restricts /dev/kmsg and dmesg(1) to root.
          # Defends against: information leakage of kernel addresses, loaded modules,
          # hardware layout — useful recon data for local privilege escalation.
          # Side effects: non-root users cannot read kernel boot messages; tools like
          # `journalctl -k` still work for wheel users via systemd.
          "kernel.dmesg_restrict" = 1;

          # Hides kernel symbol addresses (/proc/kallsyms, /proc/modules) from
          # non-root even when they have CAP_SYSLOG.
          # Defends against: KASLR bypass — knowing kernel symbol addresses is a
          # prerequisite for most kernel exploit chains.
          # Side effects: none for normal use; kernel developers/debuggers need root.
          "kernel.kptr_restrict" = 2;

          # Caps the maximum PID to 65536 (default on most distros already).
          # Defends against: PID wrap-around attacks where a process waits for a
          # privileged PID to be recycled and hijacks it.
          # Side effects: limits to ~65k concurrent processes — irrelevant on a laptop.
          "kernel.pid_max" = 65536;

          # Limits the CPU time the perf subsystem may consume to 1 %.
          # Defends against: perf-based side-channel attacks (e.g. Spectre variants
          # that abuse hardware performance counters) and DoS via perf event floods.
          # Side effects: profiling with `perf` will be throttled; use as root or
          # temporarily raise if doing serious performance work.
          "kernel.perf_cpu_time_max_percent" = 1;
          "kernel.perf_event_max_sample_rate" = 1;

          # Restricts access to perf_event_open(2) to root (paranoid = 2).
          # Defends against: hardware PMU side-channels (Spectre-v1/v2, Meltdown
          # variants) and covert channels between processes.
          # Side effects: unprivileged `perf stat/record` will fail; needs root or
          # a temporary sysctl override for profiling sessions.
          "kernel.perf_event_paranoid" = 2;

          # Triggers a kernel panic on any oops instead of attempting to continue.
          # Defends against: exploits that deliberately trigger oopses to reach a
          # partially corrupted but exploitable kernel state.
          # Side effects: a buggy driver oops will hard-reboot the machine instead
          # of just killing the offending process. Rare in practice with stable kernels.
          "kernel.panic_on_oops" = 1;
          # Reboot 10 s after a panic: the default (0) waits forever, so with
          # panic_on_oops a single driver oops froze the machine until a
          # manual power cycle.
          "kernel.panic" = 10;

          # Hardens the BPF JIT compiler against JIT spraying attacks.
          # Value 2 = randomise JIT image addresses AND disable unprivileged JIT.
          "net.core.bpf_jit_harden" = 2;

          # Disables acceptance of ICMP redirect messages on all interfaces.
          "net.ipv4.conf.all.accept_redirects" = 0;
          "net.ipv4.conf.default.accept_redirects" = 0;

          # Disables "secure" ICMP redirects (from known gateways only).
          "net.ipv4.conf.all.secure_redirects" = 0;
          "net.ipv4.conf.default.secure_redirects" = 0;

          # Disables shared-media assumption on interfaces.
          "net.ipv4.conf.all.shared_media" = 0;
          "net.ipv4.conf.default.shared_media" = 0;

          # Disables IP source routing (loose and strict).
          "net.ipv4.conf.all.accept_source_route" = 0;
          "net.ipv4.conf.default.accept_source_route" = 0;

          # Enables ARP filtering: only reply to ARP requests for addresses
          # assigned to the incoming interface.
          "net.ipv4.conf.all.arp_filter" = 1;

          # Restricts ARP replies to requests targeting the exact address of
          # the receiving interface (mode 1).
          "net.ipv4.conf.all.arp_ignore" = 1;

          # Enables reverse-path filtering (strict mode).
          "net.ipv4.conf.default.rp_filter" = 1;
          "net.ipv4.conf.all.rp_filter" = 1;

          # Prevents the kernel from sending ICMP redirects to other hosts.
          "net.ipv4.conf.default.send_redirects" = 0;
          "net.ipv4.conf.all.send_redirects" = 0;

          # Silently discards bogus ICMP error responses (RFC 1122).
          "net.ipv4.icmp_ignore_bogus_error_responses" = 1;

          # Protects against TCP TIME-WAIT assassination (RFC 1337).
          "net.ipv4.tcp_rfc1337" = 1;

          # Prevents suid/sgid processes from dumping core files.
          "fs.suid_dumpable" = 0;

          # Restricts creation of FIFOs in world-writable sticky directories.
          "fs.protected_fifos" = 2;

          # Restricts creation of regular files in world-writable sticky directories.
          "fs.protected_regular" = 2;

          # Prevents creating hard links to files you do not own.
          "fs.protected_hardlinks" = 1;

          # Prevents following symlinks in world-writable sticky directories
          # unless the symlink owner matches the follower or directory owner.
          "fs.protected_symlinks" = 1;

          # Restricts ptrace(2) to processes in a parent-child relationship.
          "kernel.yama.ptrace_scope" = 1;

          # Disables kexec, which can boot an unsigned kernel and bypass Secure Boot.
          # Side effects: `systemctl kexec` no longer works (never used here).
          "kernel.kexec_load_disabled" = 1;

          # Only root may load TTY line disciplines; unprivileged autoloading of
          # rarely-used ldisc modules has been a recurring source of kernel CVEs.
          "dev.tty.ldisc_autoload" = 0;

          # Unprivileged BPF is already off by default (2); 1 also prevents
          # turning it back on at runtime.
          "kernel.unprivileged_bpf_disabled" = 1;

          # Maximum ASLR entropy for mmap base addresses (x86_64 upper bounds,
          # compat = 32-bit processes such as Wine/Steam games).
          "vm.mmap_rnd_bits" = 32;
          "vm.mmap_rnd_compat_bits" = 16;

          # IPv6: disables ICMP redirect acceptance.
          "net.ipv6.conf.all.accept_redirects" = 0;
          "net.ipv6.conf.default.accept_redirects" = 0;

          # IPv6: disables source routing.
          "net.ipv6.conf.all.accept_source_route" = 0;
          "net.ipv6.conf.default.accept_source_route" = 0;

          # Enable IPv4 forwarding for VPN subnet routing (Tailscale, NetBird).
          "net.ipv4.ip_forward" = 1;
        };
      };
      kernelParams = [
        "intel_iommu=on"
        "iommu=pt"
        "quiet"
        "splash"
        # Silent boot: nothing printed over the plymouth splash or in the
        # gap between it and the login screen (no text, no blinking cursor).
        # Errors still reach the journal.
        "rd.udev.log_level=3"
        "udev.log_level=3"
        "rd.systemd.show_status=auto"
        "systemd.show_status=auto"
        "vt.global_cursor_default=0"
        # Keeps slab caches separate so a heap overflow in one object type
        # cannot corrupt objects of another type sharing the same cache.
        "slab_nomerge"
        # Randomise the page allocator free lists, making memory layout harder
        # to predict. (init_on_alloc and randomize_kstack_offset are already
        # on by default in the NixOS kernel.)
        "page_alloc.shuffle=1"
      ]
      # Panel Self Refresh (core.amdgpuPsr). The AMD gaming profile sets its
      # own dcdebugmask, which includes the 0x10 bit (only one
      # amdgpu.dcdebugmask= takes effect: the last one).
      ++ lib.optional (
        !(cfg.gamingConfig.enable && cfg.gamingConfig.gpu == "amd") && cfg.core.amdgpuPsr != "on"
      ) "amdgpu.dcdebugmask=${if cfg.core.amdgpuPsr == "off" then "0x10" else "0x200"}";
      kernelPackages = pkgs.linuxPackages_latest;
      plymouth.enable = true;
      # Kernel messages below "error" stay off the console (dmesg keeps them).
      consoleLogLevel = 3;
      loader = {
        systemd-boot = {
          enable = true;
          configurationLimit = 10;
          # The boot menu's command-line editor gives anyone at the keyboard a
          # root shell via `init=/bin/sh`. lanzaboote's loader.conf inherits it.
          editor = false;
        };
        # The menu waited the default 5 s on every boot; 1 s is still enough to
        # press a key and pick an older generation. lanzaboote inherits it.
        timeout = lib.mkDefault 1;

        efi.canTouchEfiVariables = true;
      };
      tmp = {
        useTmpfs = false;
        tmpfsSize = "30%";
      };
      # Enable extra filesystems for external hard drives / USB disks:
      # - ntfs (Windows): read + write via ntfs3g and the in-kernel ntfs3 driver.
      # - exfat (cross-platform): read + write.
      # - hfs / hfsplus (Mac OS Extended): read + write via the in-kernel driver.
      #   Write access needs a clean journal; run `fsck.hfsplus -f` (from
      #   hfsprogs, added below) if the drive was not ejected cleanly on macOS.
      # - apfs (modern macOS, default since 2017): READ-ONLY via apfs-fuse
      #   (added below), mounted by hand. Not listed here: "apfs" adds the
      #   out-of-tree linux-apfs-rw module, which lags behind
      #   linuxPackages_latest (it failed to build against 7.3).
      # The others are automounted by udisks2/udiskie.
      supportedFilesystems = [
        "ntfs"
        "exfat"
        "hfs"
        "hfsplus"
      ];
    };
    # The ESP root-only: the generated hardware-configuration.nix mounts it
    # 0022, and bootctl warns every boot that the random seed on it is world
    # readable. mkAfter: vfat takes the last fmask/dmask given, so these win
    # over the generated ones. Applies at the next mount (reboot).
    fileSystems."/boot".options = lib.mkAfter [
      "fmask=0077"
      "dmask=0077"
    ];
    # Userspace tools for the Mac filesystems enabled above:
    # - hfsprogs: fsck.hfsplus / mkfs.hfsplus (repair a dirty HFS+ journal so it
    #   mounts read-write, or reformat as HFS+).
    # - apfs-fuse: read-only FUSE driver for APFS volumes.
    environment.systemPackages = with pkgs; [
      hfsprogs
      apfs-fuse
      # Bluetooth manager (GTK4): opened by nixbook-shell's Bluetooth
      # "Details" button and quick toggle right-click (apps.bluetooth).
      overskride
    ];
    services = {
      # AMD's firmware TPM stops answering random-number requests after s2idle:
      # the kernel's hwrng thread then logged "tpm tpm0: A TPM error (256)
      # occurred attempting get random" every 10 s until the next reboot
      # (~3,800 lines a day on totoro). No hardware RNG source: the thread
      # stops, the kernel CRNG keeps RDSEED/RDRAND and jitter entropy.
      # rng_core.default_quality=0 doesn't help (the thread runs regardless),
      # and the TPM registers its hwrng before its own uevent, so this runs after.
      udev.extraRules = ''
        ACTION=="add", SUBSYSTEM=="tpm", KERNEL=="tpm[0-9]*", TEST=="/sys/class/misc/hw_random/rng_current", RUN+="${pkgs.runtimeShell} -c 'echo none > /sys/class/misc/hw_random/rng_current'"
      '';
      # The journal reached 3 GB (journald's default cap is 10% of the
      # filesystem, up to 4 GB); 1 GB still keeps weeks of boots.
      journald.settings.Journal.SystemMaxUse = "1G";
      # Auto-detect your time zone.
      automatic-timezoned.enable = true;
      chrony = {
        enable = true;
        # RTC trimming (the default) needs RTC interrupts, which some laptops
        # (totoro) don't provide: "RTC driver could not be initialised" every
        # boot. rtcsync instead: the kernel copies the system time to the RTC
        # every 11 minutes (the module adds nothing in its place).
        enableRTCTrimming = false;
        extraConfig = "rtcsync";
      };

      fprintd.enable = true;
      accounts-daemon.enable = true;
      # System-side GNOME Keyring support (Secret Service for all machines):
      # - installs the org.freedesktop.secrets D-Bus activation files and the
      #   gcr prompter (unlock dialogs when the keyring is locked, e.g. after
      #   a fingerprint/U2F login where PAM gets no password)
      # - registers the gnome-keyring Secret portal backend
      #   (org.freedesktop.impl.portal.Secret), routed per-compositor in the
      #   niri/sway modules
      # - unlocks the keyring on TTY password logins (PAM login service)
      # - adds a cap_ipc_lock wrapper so the daemon can mlock() its memory
      # The per-user daemon itself is started by Home Manager
      # (services.gnome-keyring in lib/userConfig.nix mkUser).
      gnome.gnome-keyring.enable = true;
      fwupd.enable = true;
      upower.enable = true;
      pcscd.enable = true; # yubikey smart card mode
      pipewire = {
        enable = true;
        alsa.enable = true;
        alsa.support32Bit = true;
        pulse.enable = true;
      };
      resolved.enable = true;
      xserver = {
        enable = false;
        xkb.layout = "fr";
        xkb.variant = "oss_latin9";
      };

      pulseaudio.enable = false;
    };

    # Select internationalisation properties.
    # en_US for every category; only the keyboard is French (xkb layout above,
    # console keymap). The former fr_FR LC_* settings never applied: an
    # LC_ALL=C.UTF-8 beside them overrode every category (and LANG), so all
    # apps ran in the C locale.
    i18n.defaultLocale = "en_US.UTF-8";
    console.keyMap = "fr";

    xdg = {
      # Backends are added per compositor: sway (nixpkgs module) brings the
      # wlr portal, niri uses gnome + gtk.
      portal.enable = true;
    };

    hardware = {
      enableAllFirmware = true;
      enableRedistributableFirmware = true;
      cpu.intel.updateMicrocode = true;
      cpu.amd.updateMicrocode = true;
      bluetooth = {
        enable = true;
        powerOnBoot = false;
        package = pkgs.bluez;
      };
      uinput.enable = true;
    };

    security = {
      rtkit.enable = true;
      polkit = {
        enable = true;
        extraConfig = ''
          polkit.addRule(function(action, subject) {
            if (action.id == "net.reactivated.fprint.device.enroll" &&
                subject.isInGroup("wheel")) {
              return polkit.Result.YES;
            }
          });
          // Power menu (nixbook-shell, fuzzel, keybinds): the person at the
          // machine powers it off / reboots / suspends without a password,
          // even when logind sees another session (greeter, SSH, a second
          // login) or an app's shutdown inhibitor, which otherwise needs admin
          // authentication.
          polkit.addRule(function(action, subject) {
            var power = [
              "org.freedesktop.login1.power-off",
              "org.freedesktop.login1.power-off-multiple-sessions",
              "org.freedesktop.login1.power-off-ignore-inhibit",
              "org.freedesktop.login1.reboot",
              "org.freedesktop.login1.reboot-multiple-sessions",
              "org.freedesktop.login1.reboot-ignore-inhibit",
              "org.freedesktop.login1.suspend",
              "org.freedesktop.login1.suspend-multiple-sessions",
              "org.freedesktop.login1.suspend-ignore-inhibit",
              "org.freedesktop.login1.hibernate",
              "org.freedesktop.login1.hibernate-multiple-sessions",
              "org.freedesktop.login1.hibernate-ignore-inhibit",
              "org.freedesktop.login1.set-reboot-to-firmware-setup"
            ];
            if (power.indexOf(action.id) >= 0 && subject.local && subject.active &&
                subject.isInGroup("users")) {
              return polkit.Result.YES;
            }
          });
          polkit.addRule(function(action, subject) {
            if (action.id == "org.freedesktop.systemd1.manage-units" &&
                (action.lookup("unit") == "nixos-upgrade-manual.service" ||
                 action.lookup("unit") == "nixos-upgrade-boot.service") &&
                subject.isInGroup("wheel")) {
              return polkit.Result.YES;
            }
          });
        '';
      };
      sudo = {
        wheelNeedsPassword = lib.mkDefault false;
        # Only wheel members may execute the sudo binary at all, shrinking the
        # setuid attack surface for system service accounts.
        execWheelOnly = true;
      };
      pam = {
        services = {
          login.u2f.enable = true;
          sudo.u2f.enable = true;
        };
        u2f = {
          enable = true;
          # Have pam_u2f announce when it is waiting for a touch: a PAM info
          # message the nixbook-shell lock screen shows as "Touch your security key",
          # tuigreet (greetd) prints, and sudo writes to the terminal.
          settings = {
            cue = true;
            cue_prompt = "Touch your security key";
          };
        };
      };
    };

    # Yubico's 70-u2f.rules set GROUP="plugdev", a group NixOS doesn't create:
    # udev logged ~100 "Failed to resolve group 'plugdev'" lines on every USB
    # event (~6,600 per boot). Access itself comes from the rules' uaccess tag.
    users.groups.plugdev = { };

    nix = {
      # Pin <nixpkgs> (used by nix-shell -p) to the npins-pinned revision
      nixPath = [
        "nixpkgs=${sources.nixpkgs}"
      ];
      # Pin the flake registry (used by nix shell nixpkgs#) to the same revision
      registry.nixpkgs = {
        exact = true;
        to = {
          type = "path";
          path = "${sources.nixpkgs}";
        };
      };
      package = pkgs.lixPackageSets.stable.lix;
      # Builds (rebuilds, nix-shell, CI-like evals) only get the CPU and disk
      # time the desktop leaves: no stutter while a system update compiles.
      # Builds still run at full speed on an otherwise idle machine.
      daemonCPUSchedPolicy = "idle";
      daemonIOSchedClass = "idle";
      optimise = {
        automatic = true;
        dates = [ "03:45" ];
      };
      settings = {
        trusted-users = [
          "root"
          "@wheel"
        ];
        experimental-features = [
          "nix-command"
          "flakes"
        ];
        # nixpkgs itself still has this old syntax: Lix warned of each place at
        # every evaluation (a dozen lines before anything of ours).
        # Nix itself (nishinoya) has no such setting, and refuses the file.
        deprecated-features = lib.mkIf (lib.getName config.nix.package == "lix") [
          "broken-string-escape"
          "broken-string-indentation"
          "or-as-identifier"
        ];
        substituters = [ "https://s3.didactiklabs.io/nix-cache" ];
        trusted-public-keys = [
          "didactiklabs-nixcache:PxLKN0+ZkP07M8g8/B6xbP6A4MYpqQg6LH7V3muiy/0="
        ];
        # Fetch even the outputs of allowSubstitutes = false derivations
        # (wrappers, symlink joins, FHS envs) when a cache has them: building
        # those locally re-downloaded their sources (AppImages, the gcloud
        # components) on every update.
        always-allow-substitutes = true;
        # The defaults (max-jobs = auto, cores = 0) run one build per CPU,
        # each using every CPU: up to 16 × 16 compiler threads on totoro's
        # 14 GiB. A rebuild of the custom Go/Rust packages then ran out of
        # memory spawning threads (Go "failed to create new OS thread
        # (errno=12)", rustc "failed to spawn work thread … Resource
        # temporarily unavailable") and failed the whole switch. 4 × 4 still
        # fills the CPUs.
        max-jobs = lib.mkDefault 4;
        cores = lib.mkDefault 4;
      };
      extraOptions = ''
        fallback = true
        # Give up quickly on an unreachable substituter (then build or use
        # cache.nixos.org) instead of stalling on the default 300 s timeout.
        connect-timeout = 5
        # Below 10 GiB free during a build, collect garbage up to 30 GiB free:
        # with both at 10 GiB it stopped right at the threshold and collected
        # again at the next dip.
        min-free = ${toString (10240 * 1024 * 1024)}
        max-free = ${toString (30720 * 1024 * 1024)}
      '';
    };

    # Weekly GC of old system and Home Manager generations that always keeps
    # the last 5 (plain nix.gc --delete-older-than 7d left a host not updated
    # for a week with no generation to roll back to).
    programs.nh.clean = {
      enable = true;
      dates = "daily";
      extraArgs = "--keep 5 --keep-since 7d";
    };
    # The timer is Persistent: a laptop asleep at the hour runs it at the next
    # boot or resume, as root outside nix-daemon's idle priority. Idle CPU/IO
    # (and on AC only), so deleting the store paths doesn't stall login. Tried
    # every day, done once a week: a day it finds the laptop on battery counts
    # as the timer's run, and weekly ones were mostly skipped.
    systemd.services.nh-clean = {
      unitConfig.ConditionACPower = true;
      serviceConfig = {
        Nice = 19;
        CPUSchedulingPolicy = "idle";
        IOSchedulingClass = "idle";
        StateDirectory = "nh-clean";
        ExecCondition = "${pkgs.writeShellScript "nh-clean-due" ''
          ! ${pkgs.findutils}/bin/find /var/lib/nh-clean/done -mmin -8640 2>/dev/null | ${pkgs.gnugrep}/bin/grep -q .
        ''}";
        ExecStartPost = "${pkgs.coreutils}/bin/touch /var/lib/nh-clean/done";
      };
    };
    systemd.timers.nh-clean.timerConfig.RandomizedDelaySec = "1h";

    # Chromium — so every Electron app: Vesktop, Slack, YouTube Music… — never
    # reconnects to PulseAudio: once pipewire-pulse restarts (a switch that
    # changes PipeWire) its audio process keeps the dead connection, lists no
    # microphone and plays nothing until the app is restarted ("pa_operation
    # is nullptr" in its log; Vesktop said "No Input Devices", 2026-11-11).
    # Each time pipewire-pulse starts, the audio processes older than it are
    # ended; Chromium starts a new one at its next sound, the app keeps going.
    systemd.user.services.chromium-audio-reconnect = {
      description = "Chromium-based apps reconnected to a restarted PulseAudio server";
      wantedBy = [ "pipewire-pulse.service" ];
      after = [ "pipewire-pulse.service" ];
      path = [
        pkgs.procps
        pkgs.coreutils
        config.systemd.package
      ];
      serviceConfig.Type = "oneshot";
      script = ''
        pulse=$(systemctl --user show -p MainPID --value pipewire-pulse.service)
        [ -n "$pulse" ] && [ "$pulse" != 0 ] || exit 0
        up=$(ps -o etimes= -p "$pulse" | tr -d ' ')
        [ -n "$up" ] || exit 0
        for pid in $(pgrep -u "$(id -u)" -f -- '--utility-sub-type=audio\.mojom\.AudioService'); do
          age=$(ps -o etimes= -p "$pid" | tr -d ' ')
          # Older than this server (by more than a moment): connected to the last one.
          if [ -n "$age" ] && [ "$age" -gt $((up + 5)) ]; then
            echo "reconnecting $(ps -o args= -p "$(ps -o ppid= -p "$pid" | tr -d ' ')" | cut -c1-120)"
            kill "$pid" || true
          fi
        done
      '';
    };

    # zram swap (compressed RAM) with disk fallback
    zramSwap = {
      enable = true;
      algorithm = "zstd";
      memoryPercent = 50;
    };
    swapDevices = [
      {
        device = "/swapfile";
        size = 8 * 1024; # 8GB fallback in MB
        priority = 0; # lower priority than zram
      }
    ];

    networking.firewall.enable = lib.mkDefault false;
    networking.networkmanager.enable = true;

    # Coredumps took 1.8 GB (mostly crashing test shells in ocm
    # containers); keep the most recent ones within 500 MB, and don't
    # store a single dump over 200 MB (it is still logged with its stack).
    # (No `systemd = { services = … }` beside the systemd.services.* above:
    # Lix 2.91 refuses the two, "attribute 'services' already defined".)
    systemd.coredump.settings.Coredump = {
      MaxUse = "500M";
      ExternalSizeMax = "200M";
    };
    # Create a separate slice for nix-daemon that is
    # memory-managed by the userspace systemd-oomd killer
    systemd.slices."nix-daemon".sliceConfig = {
      ManagedOOMMemoryPressure = "kill";
      ManagedOOMMemoryPressureLimit = "50%";
    };
    systemd.services."nix-daemon".serviceConfig = {
      Slice = "nix-daemon.slice";
      # If a kernel-level OOM event does occur anyway,
      # strongly prefer killing nix-daemon child processes
      OOMScoreAdjust = 1000;
    };

    system.stateVersion = "24.05";

    environment.variables = {
      NIXOS_OZONE_WL = "1";
      NIXPKGS_ALLOW_UNFREE = 1;
    };

    fonts.fontDir.enable = true;
  };
}
