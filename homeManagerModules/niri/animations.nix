# niri's motion, the same as nixbook-shell's (its Appearance.qml): a window comes and
# goes as the shell's panels do, with their curves and times, and what you move by hand
# follows one spring. No colours in it, so nothing to keep in step with the theme.
let
  # Appearance.animationCurves.emphasizedDecel and .exit, elementMoveEnter and Exit.
  enter = {
    duration-ms = 300;
    curve = "cubic-bezier";
    curve-args = [
      0.16
      1.0
      0.3
      1.0
    ];
  };
  exit = {
    duration-ms = 150;
    curve = "cubic-bezier";
    curve-args = [
      0.4
      0.0
      0.7
      1.0
    ];
  };

  # Settles without a bounce, and keeps a touchpad swipe's speed.
  follow.kind.spring = {
    damping-ratio = 1.0;
    stiffness = 800;
    epsilon = 0.0001;
  };

  # The window fading in or out, its edges `travel` pixels further in at the far end:
  # pixels and not a share of the size, or a wide window would rush and a small one
  # barely move.
  grow = travel: ''
    vec4 grow(vec3 coords_geo, vec3 size_geo, float shown, float alpha) {
        float longest = max(size_geo.x, size_geo.y);
        float scale = 1.0 - (1.0 - shown) * min(2.0 * ${travel} / longest, 0.15);
        vec3 tex = niri_geo_to_tex * vec3((coords_geo.xy - 0.5) / scale + 0.5, 1.0);
        if (any(lessThan(tex.st, vec2(0.0))) || any(greaterThan(tex.st, vec2(1.0)))) {
            return vec4(0.0);
        }
        return texture2D(niri_tex, tex.st) * alpha;
    }
  '';
in
{
  window-open = {
    kind.easing = enter;
    custom-shader = ''
      ${grow "28.0"}
      vec4 open_color(vec3 coords_geo, vec3 size_geo) {
          float shown = niri_clamped_progress;
          return grow(coords_geo, size_geo, shown, shown);
      }
    '';
  };
  window-close = {
    kind.easing = exit;
    custom-shader = ''
      ${grow "18.0"}
      vec4 close_color(vec3 coords_geo, vec3 size_geo) {
          float shown = 1.0 - niri_clamped_progress;
          return grow(coords_geo, size_geo, shown, shown);
      }
    '';
  };

  workspace-switch = follow;
  horizontal-view-movement = follow;
  window-movement = follow;
  window-resize = follow;
  overview-open-close = follow;

  config-notification-open-close.kind.spring = {
    damping-ratio = 0.8;
    stiffness = 800;
    epsilon = 0.001;
  };
}
