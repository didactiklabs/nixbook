{ pkgs }:
# Ente Photos with additions of nixbook's to its interface, which nixpkgs
# builds from source (ente-desktop/):
# - a timeline beside the gallery (TimelineBar.tsx), years and months to click
#   or drag, in place of the scrollbar;
# - the photos in their own proportions, in rows that fill the width
#   (justified-rows.ts, thumbnail-ratios.ts), in place of squares;
# - their size by Ctrl and the wheel, the day kept at the top (StickyDate.tsx),
#   the arrows from photo to photo, the gallery left where the viewer was, and
#   a video playing under the pointer (VideoPreview.tsx);
# - Undo after moving photos to the trash, back in every album they were in
#   (undo-trash.ts, UndoBar.tsx), and the Delete key;
# - in an open photo, squares on the faces of the people Ente found, with their
#   name under the pointer (face-boxes.ts, face-places.ts);
# - a person's profile picture, chosen in their menu (ProfilePictureDialog.tsx)
#   or in an open photo, which Ente only lets do on a phone;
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
      cp ${./ente-desktop/StickyDate.tsx} apps/photos/src/components/StickyDate.tsx
      cp ${./ente-desktop/VideoPreview.tsx} apps/photos/src/components/VideoPreview.tsx
      cp ${./ente-desktop/thumbnail-ratios.ts} apps/photos/src/components/thumbnail-ratios.ts
      cp ${./ente-desktop/justified-rows.ts} apps/photos/src/components/justified-rows.ts
      cp ${./ente-desktop/UndoBar.tsx} apps/photos/src/components/UndoBar.tsx
      cp ${./ente-desktop/undo-trash.ts} apps/photos/src/components/undo-trash.ts
      cp ${./ente-desktop/ProfilePictureDialog.tsx} packages/new/photos/components/gallery/ProfilePictureDialog.tsx
      cp ${./ente-desktop/face-boxes.ts} packages/gallery/components/viewer/face-boxes.ts
      cp ${./ente-desktop/face-places.ts} packages/gallery/components/viewer/face-places.ts
      cp ${./ente-desktop/face-places.ts} /build/face-places.ts
      cp ${./ente-desktop/face-places.test.mjs} /build/face-places.test.mjs
      node --experimental-strip-types /build/face-places.test.mjs
      cp ${./ente-desktop/undo-trash.ts} /build/undo-trash.ts
      cp ${./ente-desktop/undo-trash.test.mjs} /build/undo-trash.test.mjs
      node --experimental-strip-types /build/undo-trash.test.mjs
      cp ${./ente-desktop/justified-rows.ts} /build/justified-rows.ts
      cp ${./ente-desktop/justified-rows.test.mjs} /build/justified-rows.test.mjs
      node --experimental-strip-types /build/justified-rows.test.mjs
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
