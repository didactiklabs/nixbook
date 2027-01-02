# What the shell's tools print for zsh at each start (`atuin init zsh`,
# `starship init zsh`…), written once at build time and compiled (zcompile):
# the output never changes for a given version, and running the programs took
# a third of the time to the first prompt. An update that changes what is
# replaced below fails the build.
{
  pkgs,
  lib,
  config,
}:
let
  inherit (config) programs;
  zsh = lib.getExe pkgs.zsh;
  initFile =
    name: script:
    pkgs.runCommand "zsh-init-${name}" { } ''
      export HOME=$TMPDIR
      mkdir $out
      ${script}
      test -s $out/init.zsh
      ${zsh} -fc "zcompile $out/init.zsh"
    '';
  # A plugin's package with each of its scripts compiled.
  compiled =
    package:
    pkgs.runCommand "${lib.getName package}-compiled" { meta = package.meta or { }; } ''
      cp -rL --no-preserve=mode ${package} $out
      find $out -name '*.zsh' -size +0 | while read -r f; do ${zsh} -fc "zcompile $f"; done
    '';
in
{
  inherit compiled;

  atuin = initFile "atuin" ''
    ${lib.getExe programs.atuin.package} init zsh ${lib.escapeShellArgs programs.atuin.flags} > $out/init.zsh
    # The session's id (a UUIDv7) made by zsh itself.
    substituteInPlace $out/init.zsh --replace-fail 'export ATUIN_SESSION=$(atuin uuid)' \
      '() {
            local ms r=
            (( ms = int(EPOCHREALTIME * 1000) ))
            if [[ -r /proc/sys/kernel/random/uuid ]]; then r=$(</proc/sys/kernel/random/uuid); fi
            r=''${r//-/}
            if [[ $#r -eq 32 ]]; then
                export ATUIN_SESSION=$(( [##16] ms ))
                export ATUIN_SESSION=''${(L)''${(l:12::0:)ATUIN_SESSION}}7''${r[14,16]}''${r[17,32]}
            else
                export ATUIN_SESSION=$(atuin uuid)
            fi
        }'
    sed -i '1i zmodload zsh/datetime zsh/mathfunc' $out/init.zsh
  '';

  starship = initFile "starship" ''
    ${lib.getExe programs.starship.package} init zsh --print-full-init > $out/init.zsh
    # The continuation prompt: asked for when one is shown, not at each start.
    substituteInPlace $out/init.zsh --replace-fail \
      'PROMPT2="$(${lib.getExe programs.starship.package} prompt --continuation)"' \
      "PROMPT2='\$(${lib.getExe programs.starship.package} prompt --continuation)'"
  '';

  direnv = initFile "direnv" "${lib.getExe programs.direnv.package} hook zsh > $out/init.zsh";

  zoxide = initFile "zoxide" ''
    ${lib.getExe programs.zoxide.package} init zsh ${lib.concatStringsSep " " programs.zoxide.options} > $out/init.zsh
  '';
}
