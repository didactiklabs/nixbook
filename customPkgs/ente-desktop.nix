{ pkgs }:
# Ente Photos with three additions of nixbook's to its interface, which nixpkgs
# builds from source (ente-desktop/):
# - a timeline beside the gallery (TimelineBar.tsx), years and months to click
#   or drag, in place of the scrollbar;
# - "Use a self-hosted server" on the sign-in page, which only opened after
#   seven clicks on the page's background;
# - the storage card, a green picture, in the accent's hue (the rest follows
#   the shell's theme through homeManagerModules/ente).
# After an update of nixpkgs' Ente the patch may no longer apply: the build
# stops and says where. To make it again: the source's web/ copied twice, the
# patch applied to one, mended, then `diff -ru a b`.
# `testPages` (package.nix's own check by hand): pages added to the app.
let
  additions = testPages: old: {
    patches = (old.patches or [ ]) ++ [ ./ente-desktop/interface.patch ];
    postPatch = old.postPatch + ''
      cp ${./ente-desktop/TimelineBar.tsx} apps/photos/src/components/TimelineBar.tsx
      ${pkgs.lib.optionalString (testPages != null) "cp ${testPages}/* apps/photos/src/pages/"}
    '';
  };
  # ente-desktop builds its pages with `(ente-web.override …).overrideAttrs …`:
  # one whose overrideAttrs adds ours last.
  build =
    testPages:
    pkgs.ente-desktop.override {
      ente-web = pkgs.ente-web // {
        override =
          args:
          let
            web = pkgs.ente-web.override args;
          in
          web
          // {
            overrideAttrs = attrs: (web.overrideAttrs attrs).overrideAttrs (additions testPages);
          };
      };
    };
in
(build null).overrideAttrs (old: {
  passthru = (old.passthru or { }) // {
    withTestPages = build;
  };
})
