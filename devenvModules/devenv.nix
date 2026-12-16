{ pkgs, ... }:
{
  # prek >= 0.6 registers its hooks in git's config (`hook.<name>.*`, git >= 2.54)
  # instead of writing .git/hooks/<stage>, and devenv's installer then fails
  # ("git-hooks installer did not create every expected hook").
  git-hooks.package = pkgs.pre-commit;
  git-hooks.hooks = {
    shellcheck.enable = true;
    mdsh.enable = true;
    treefmt = {
      enable = true;
      settings.fail-on-change = false;
    };
  };

  difftastic.enable = true;
  treefmt = {
    enable = true;
    config.programs = {
      nixfmt.enable = true;
      prettier = {
        enable = true;
        excludes = [
          ".git"
          ".devenv"
        ];
        settings = {
          proseWrap = "preserve";
        };
      };
      shfmt.enable = true;
      gofumpt.enable = true;
    };
  };
}
