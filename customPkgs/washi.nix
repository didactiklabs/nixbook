{ pkgs }:
# Washi, our reader for a Komga server (https://github.com/RPCU/washi, a hard
# fork of MangaBox): its own repository has the package and its checks.
import (import ../npins).washi { inherit pkgs; }
