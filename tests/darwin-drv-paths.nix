/*
  The system derivation (toplevel .drv) of every macOS machine (darwin.nix),
  as build.yaml's `build-darwin` job builds it (`withUser HOST runner`, the
  GitHub macOS runner's account), without building anything: the
  counterpart of drv-paths.nix for tests/changed-hosts.sh, so a change that
  doesn't touch a Mac's system doesn't rebuild it (an hour or more on a
  macOS runner, nothing cached). Evaluates on Linux (no import from a darwin
  derivation: tests/run.sh darwin checks that).

    nix-instantiate --eval --strict --json tests/darwin-drv-paths.nix --arg repo ./.

  getRevision is switched off, as in drv-paths.nix.
*/
{
  repo ? ../.,
  user ? "runner",
}:
let
  machines = import (repo + "/darwin.nix");
  hosts = builtins.filter (n: n != "withUser") (builtins.attrNames machines);
in
builtins.listToAttrs (
  map (host: {
    name = host;
    value =
      ((machines.withUser host user).extendModules {
        modules = [ { customNixOSModules.getRevision.enable = false; } ];
      }).config.system.build.toplevel.drvPath;
  }) hosts
)
