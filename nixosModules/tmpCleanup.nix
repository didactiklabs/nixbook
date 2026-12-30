# /tmp emptied at boot without holding it: `boot.tmp.cleanOnBoot` deletes
# before anything else starts (14 s for 12 GB of leftovers). Here what is
# in it is only set aside then (a rename), and deleted once the system is up.
{
  config,
  lib,
  pkgs,
  ...
}:
{
  config = lib.mkIf config.customNixOSModules.core.enable {
    systemd.services.tmp-set-aside = {
      description = "Set aside what the last boot left in /tmp";
      unitConfig = {
        DefaultDependencies = false;
        RequiresMountsFor = "/tmp";
      };
      wantedBy = [ "sysinit.target" ];
      after = [ "local-fs.target" ];
      before = [
        "systemd-tmpfiles-setup.service"
        "sysinit.target"
        "shutdown.target"
      ];
      conflicts = [ "shutdown.target" ];
      restartIfChanged = false;
      serviceConfig = {
        Type = "oneshot";
        RemainAfterExit = true;
      };
      path = [
        pkgs.findutils
        pkgs.util-linux
        config.systemd.package
      ];
      script = ''
        # Only while booting: a switch starts what is new in sysinit.target
        # too, and /tmp is in use by then.
        if systemctl is-active --quiet basic.target; then exit 0; fi
        old=$(mktemp -d /tmp/.last-boot.XXXXXXXXXX)
        find /tmp -mindepth 1 -maxdepth 1 ! -path "$old" \
          ! -exec mountpoint -q -- {} \; -exec mv -t "$old" -- {} + || true
      '';
    };
    systemd.services.tmp-delete-old = {
      description = "Delete what the last boot left in /tmp";
      wantedBy = [ "multi-user.target" ];
      after = [
        "tmp-set-aside.service"
        "multi-user.target"
      ];
      restartIfChanged = false;
      serviceConfig = {
        # (Not oneshot: the boot would count as unfinished until it is done.)
        Type = "exec";
        Nice = 19;
        IOSchedulingClass = "idle";
        CPUWeight = "idle";
      };
      path = [ pkgs.findutils ];
      script = ''
        find /tmp -mindepth 1 -maxdepth 1 -name '.last-boot.*' -user root -exec rm -rf --one-file-system -- {} +
      '';
    };
  };
}
