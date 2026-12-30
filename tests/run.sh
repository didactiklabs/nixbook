#!/usr/bin/env bash
# Cheap regression checks: everything here evaluates, only tiny derivations
# are built. See docs/development/testing.md.
#
#   tests/run.sh repo                  repository consistency, custom packages, nixbook-shell unit
#                                      tests and self-containment
#   tests/run.sh shell                 nixbook-shell script tests (helper scripts,
#                                      desktop MCP server, nixbook-accounts,
#                                      its CalDAV/CardDAV provider against Radicale,
#                                      the Google Keep sync of the notes,
#                                      nixbook-improve against a local repository,
#                                      nixbook-mcp against fake MCP servers,
#                                      jellyfin-mcp against a fake Jellyfin,
#                                      sparkyfitness-mcp against a fake SparkyFitness,
#                                      dawarich-mcp and airtrail-mcp against fake servers,
#                                      paperless-mcp against a fake Paperless)
#   tests/run.sh iso                   the installer ISO evaluates
#   tests/run.sh docs                  docs/MODULES.md lists the modules' current options
#   tests/run.sh darwin [NAME...]      the macOS machines (darwin.nix) evaluate, on Linux
#                                      too, and keep their invariants (tests/darwin.nix);
#                                      the OmniWM settings merge
#   tests/run.sh hosts                 print the hive's node names (JSON)
#   tests/run.sh host NAME [--all-modules]
#                                      evaluate a machine + check its invariants
#   tests/run.sh all                   everything above, every host
#
# Needs: nix, jq, yq (mikefarah), python3; `host` also needs colmena and an
# /etc/nixos/hardware-configuration.nix (on a non-NixOS machine or a CI
# runner, install tests/hardware-stub.nix there, or point
# $NIXBOOK_HARDWARE_CONFIG at it).
set -euo pipefail

repo="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$repo"
export NIXPKGS_ALLOW_UNFREE=1

need() {
  local missing=()
  for tool in "$@"; do command -v "$tool" >/dev/null || missing+=("$tool"); done
  if [ ${#missing[@]} -ne 0 ]; then
    echo "tests/run.sh: missing tools: ${missing[*]} (run inside \`devenv shell\`)" >&2
    exit 2
  fi
}

# Evaluation warnings become GitHub annotations in CI (stderr is passed on).
annotate() {
  if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
    sed -E 's/^evaluation warning: (.*)$/::warning title=Evaluation warning::\1/'
  else
    cat
  fi
}

section() {
  echo
  echo "== $*"
}

cmd_repo() {
  need nix-instantiate jq yq
  local failed=0 check

  section "repo: consistency, nixbook-shell lib.nix unit tests and self-containment"
  # --read-write-mode: shellStandalone copies nixbook-shell/ to the store.
  for check in machines orphans shellLib shellStandalone; do
    if nix-instantiate --eval --strict --json --read-write-mode tests/repo.nix -A "$check" >/dev/null 2> >(annotate >&2); then
      echo "ok   - $check"
    else
      echo "FAIL - $check" >&2
      failed=1
    fi
  done

  section "repo: every custom package instantiates"
  local pkg pkgs
  pkgs=$(nix-instantiate --eval --strict --json -E 'builtins.attrNames (import ./tests/repo.nix).packages' | jq -r '.[]') || {
    echo "FAIL - could not list the custom packages" >&2
    return 1
  }
  if [ -z "$pkgs" ]; then
    echo "FAIL - tests/repo.nix lists no custom packages" >&2
    return 1
  fi
  for pkg in $pkgs; do
    if nix-instantiate --eval --strict tests/repo.nix -A "packages.$pkg" >/dev/null 2>"$tmpdir/pkg.err"; then
      echo "ok   - customPkgs/$pkg"
    else
      echo "FAIL - customPkgs/$pkg" >&2
      grep -E '^\s*error:' "$tmpdir/pkg.err" | sed 's/^/       /' >&2
      failed=1
    fi
  done

  section "repo: CI and devenv agree with the hive and npins"
  local nodes matrix
  nodes=$(nix-instantiate --eval --strict --json tests/repo.nix -A hiveNodes | jq -c 'sort') || {
    echo "FAIL - could not list the hive nodes" >&2
    return 1
  }
  # push-cache builds the whole hive (no --on), so only the build matrix
  # has to list the nodes.
  matrix=$(yq -o=json '.jobs.build.strategy.matrix.profile' .github/workflows/build.yaml | jq -c 'sort')
  if [ "$matrix" = "$nodes" ]; then
    echo "ok   - build.yaml build matrix builds every hive node"
  else
    echo "FAIL - build.yaml build matrix $matrix != hive nodes $nodes" >&2
    failed=1
  fi
  local darwin_hosts darwin_matrix
  darwin_hosts=$(nix-instantiate --eval --strict --json tests/repo.nix -A darwinHosts | jq -c 'sort') || {
    echo "FAIL - could not list the darwin.nix hosts" >&2
    return 1
  }
  darwin_matrix=$(yq -o=json '.jobs."build-darwin".strategy.matrix.host' .github/workflows/build.yaml | jq -c 'sort')
  if [ "$darwin_matrix" = "$darwin_hosts" ]; then
    echo "ok   - build.yaml build-darwin matrix builds every darwin.nix host"
  else
    echo "FAIL - build.yaml build-darwin matrix $darwin_matrix != darwin.nix hosts $darwin_hosts" >&2
    failed=1
  fi
  tests/nixpkgs-sync.sh --check || failed=1
  return "$failed"
}

cmd_shell() {
  need nix-instantiate jq python3 curl socat
  local failed=0
  section "nixbook-shell scripts"
  bash nixbook-shell/tests/scripts.sh || failed=1
  section "nixbook-shell smart clipboard (what a copied text is)"
  bash nixbook-shell/tests/smart-clipboard.sh || failed=1
  section "nixbook-shell learning Japanese (the translation, its levels, the word widget)"
  bash nixbook-shell/tests/japanese.sh || failed=1
  bash nixbook-shell/tests/anki.sh || failed=1
  bash nixbook-shell/tests/anki-mcp.sh || failed=1
  bash nixbook-shell/tests/anki-words.sh || failed=1
  section "nixbook-shell YouTube links (opened by the shell)"
  bash nixbook-shell/tests/youtube-links.sh || failed=1
  section "nixbook-shell desktop control MCP server"
  bash nixbook-shell/tests/desktop-mcp.sh || failed=1
  section "nixbook-shell Kiroshi scan"
  bash nixbook-shell/tests/kiroshi.sh || failed=1
  section "nixbook-shell Electron apps' bridge (nixbook-electron-app)"
  bash nixbook-shell/tests/electron-bridge.sh || failed=1
  section "nixbook-shell side panel's Claude Code stream"
  bash nixbook-shell/tests/claude-stream.sh || failed=1
  bash nixbook-shell/tests/chat-blocks.sh || failed=1
  section "nixbook-shell calendar layout and notes"
  bash nixbook-shell/tests/calendar.sh || failed=1
  bash nixbook-shell/tests/notes.sh || failed=1
  section "nixbook-shell config assistant's answers"
  bash nixbook-shell/tests/config-assistant.sh || failed=1
  section 'nixbook-shell "Find it" (find_anything, nixbook-desktop-mcp find)'
  bash nixbook-shell/tests/find-anything.sh || failed=1
  section "nixbook-shell read_document (PDFs, scans through OCR, docx, odt)"
  bash nixbook-shell/tests/read-document.sh || failed=1
  bash nixbook-shell/tests/make-image.sh || failed=1
  section "nixbook-shell project contexts (nixbook-desktop-mcp project)"
  bash nixbook-shell/tests/projects.sh || failed=1
  section "nixbook-shell trust ladder (nixbook-desktop-mcp trust, the helper's /trust hook)"
  bash nixbook-shell/tests/trust.sh || failed=1
  section "nixbook-shell page code (Zen and the Electron apps)"
  bash nixbook-shell/tests/page.sh || failed=1
  section "nixbook-shell web pages in the shell's colours (Zen)"
  bash nixbook-shell/tests/zen-pages.sh || failed=1
  section "nixbook-shell privacy mask on papers (Paperless, read_document)"
  python3 nixbook-shell/tests/privacy-papers.py || failed=1
  section "nixbook-shell Actual Budget adapter (the budget and budget_edit tools)"
  bash nixbook-shell/tests/actual.sh || failed=1
  section "nixbook-shell Discord, Slack and YouTube Music adapters"
  bash nixbook-shell/tests/app-adapters.sh || failed=1
  section "nixbook-shell MCP servers added for DAI (nixbook-mcp) against fake servers"
  bash nixbook-shell/tests/mcp-servers.sh || failed=1
  section "jellyfin-mcp (customPkgs) against a fake Jellyfin"
  bash customPkgs/jellyfin-mcp/tests/test.sh || failed=1
  section "sparkyfitness-mcp (customPkgs) against a fake SparkyFitness"
  bash customPkgs/sparkyfitness-mcp/tests/test.sh || failed=1
  section "dawarich-mcp and airtrail-mcp (customPkgs/travel-mcp) against fake servers"
  bash customPkgs/travel-mcp/tests/test.sh || failed=1
  section "paperless-mcp (customPkgs) against a fake Paperless"
  # Its Go tests, with the upstream server it fronts: the package's own check.
  nix-build --no-out-link -E '(import ./lib/pkgs.nix { }).customPkgs.paperless-mcp' 2> >(annotate >&2) || failed=1
  section "nixbook-shell accounts backend (nixbook-accounts)"
  local accounts
  accounts=$(nix-build --no-out-link -E '(import ./nixbook-shell { pkgs = import ./lib/pkgs.nix { }; }).package.passthru.accounts' 2> >(annotate >&2)) &&
    NIXBOOK_ACCOUNTS="$accounts/bin/nixbook-accounts" bash nixbook-shell/tests/accounts.sh || failed=1
  section "nixbook-shell accounts: CalDAV/CardDAV against Radicale"
  local radicale
  radicale=$(nix-build --no-out-link -E '(import ./lib/pkgs.nix { }).radicale' 2> >(annotate >&2)) &&
    PATH="$radicale/bin:$PATH" NIXBOOK_ACCOUNTS="$accounts/bin/nixbook-accounts" bash nixbook-shell/tests/dav.sh || failed=1
  section "nixbook-shell Google Keep sync of the notes"
  local keep
  keep=$(nix-build --no-out-link -E '(import ./nixbook-shell { pkgs = import ./lib/pkgs.nix { }; }).package.passthru.keep.pythonEnv' 2> >(annotate >&2)) &&
    NIXBOOK_KEEP_PYTHON="$keep/bin/python3" bash nixbook-shell/tests/keep.sh || failed=1
  section "nixbook-shell YouTube Music in the background (nixbook-ytmusic)"
  local ytmusic
  ytmusic=$(nix-build --no-out-link -E '(import ./nixbook-shell { pkgs = import ./lib/pkgs.nix { }; }).package.passthru.ytmusic.pythonEnv' 2> >(annotate >&2)) &&
    NIXBOOK_YTMUSIC_PYTHON="$ytmusic/bin/python3" bash nixbook-shell/tests/ytmusic.sh || failed=1
  section "nixbook-shell fixes to nixbook (nixbook-improve)"
  local improve
  improve=$(nix-build --no-out-link -E '(import ./nixbook-shell { pkgs = import ./lib/pkgs.nix { }; }).package.passthru.improve' 2> >(annotate >&2)) &&
    NIXBOOK_IMPROVE="$improve/bin/nixbook-improve" bash nixbook-shell/tests/improve.sh || failed=1
  return "$failed"
}

cmd_iso() {
  need nix-instantiate
  section "installer ISO evaluates"
  nix-instantiate default.nix -A buildIso --add-root "$tmpdir/iso.drv" --indirect 2> >(annotate >&2)
}

cmd_docs() {
  need nix-build
  section "docs/MODULES.md is up to date"
  nix-build docs/generate-docs.nix -o "$tmpdir/docs" >/dev/null 2> >(annotate >&2) || return 1
  # Compare the structure (modules, options, types, defaults), not the prose,
  # and ignore whitespace and escapes: the committed file went through
  # prettier, whose output changes with its version.
  structure() { grep -E '^(#|- \*\*(Type|Default):)' "$1" | sed 's/[[:blank:]\\]//g'; }
  if diff -u <(structure docs/MODULES.md) <(structure "$tmpdir/docs/MODULES.md") >&2; then
    echo "ok   - every option is documented as currently defined"
  else
    # shellcheck disable=SC2016 # backticks are Markdown, not a substitution
    echo 'FAIL - docs/MODULES.md is stale: run `generate-docs` in `devenv shell` and commit the result' >&2
    return 1
  fi
}

cmd_hosts() {
  need nix-instantiate
  nix-instantiate --eval --strict --json tests/repo.nix -A hiveNodes
}

# The macOS machines (darwin.nix): evaluated here, on Linux too; built and
# activated on a macOS runner by build.yaml (tests/darwin-switch.sh).
cmd_darwin() {
  need nix-instantiate nix-store jq
  local failed=0 host hosts
  if [ $# -gt 0 ]; then
    hosts="$*"
  else
    hosts=$(nix-instantiate --eval --strict --json tests/repo.nix -A darwinHosts | jq -r '.[]') || return 1
  fi
  for host in $hosts; do
    section "darwin $host: evaluate + invariants"
    local result drv
    if ! result=$(nix-instantiate --eval --strict --json tests/darwin.nix --argstr host "$host" \
      --option allow-import-from-derivation false 2> >(annotate >&2)); then
      echo "FAIL - darwin $host does not evaluate" >&2
      failed=1
      continue
    fi
    jq -r '.checks | to_entries[] | "ok   - \(.key)"' <<<"$result"
    jq -r '.warnings[] | "nix-darwin warning: \(.)"' <<<"$result"
    # Instantiating builds nothing: it fails on a darwin derivation needed
    # while evaluating (import from derivation), which a Linux runner
    # couldn't build.
    if ! drv=$(nix-instantiate darwin.nix -A "$host.system" --add-root "$tmpdir/$host.drv" --indirect \
      --option allow-import-from-derivation false 2> >(annotate >&2)); then
      echo "FAIL - darwin $host does not instantiate without import from derivation" >&2
      failed=1
      continue
    fi
    echo "ok   - instantiates: $drv"
    # No Linux desktop in the system (niri, Sway, Quickshell, nixbook-shell…).
    local linux
    linux=$(nix-store -qR "$drv" | grep -E -- '-(niri|swayfx|sway|quickshell|nixbook-shell|wl-clipboard|xwayland|greetd)-[0-9]' || true)
    if [ -z "$linux" ]; then
      echo "ok   - no Linux desktop package in its closure"
    else
      echo "FAIL - Linux desktop packages in darwin $host's closure:" >&2
      while IFS= read -r line; do echo "       $line"; done <<<"$linux" >&2
      failed=1
    fi
  done
  section "darwin: OmniWM settings merge (homeManagerModules/omniwm/apply-settings.py)"
  bash tests/omniwm-settings.sh || failed=1
  return "$failed"
}

cmd_host() {
  local host="${1:?usage: tests/run.sh host NAME [--all-modules]}" all=false
  [ "${2:-}" = "--all-modules" ] && all=true
  need colmena nix-store jq
  if [ -z "${NIXBOOK_HARDWARE_CONFIG:-}" ] && [ ! -e /etc/nixos/hardware-configuration.nix ]; then
    echo "tests/run.sh: /etc/nixos/hardware-configuration.nix is missing; for an evaluation-only machine:" >&2
    echo "  NIXBOOK_HARDWARE_CONFIG=$repo/tests/hardware-stub.nix tests/run.sh host $host" >&2
    echo "  or: sudo install -D -m 644 tests/hardware-stub.nix /etc/nixos/hardware-configuration.nix" >&2
    exit 2
  fi

  section "host $host$([ "$all" = true ] && echo " (all optional modules on)"): evaluate + invariants"
  local result
  # Explicit `|| return 1`s: cmd_all calls this under `||`, which disables set -e.
  result=$(colmena eval -E "import $repo/tests/hosts.nix { host = \"$host\"; allModules = $all; }" \
    2> >(annotate >&2) | tail -n 1) || {
      echo "FAIL - host $host does not evaluate" >&2
      return 1
    }
  jq -e '.toplevel | type == "string" and length > 0' <<<"$result" >/dev/null 2>&1 || {
    echo "FAIL - host $host: colmena eval returned no toplevel: $result" >&2
    return 1
  }
  jq -r '"toplevel: \(.toplevel)", (.warnings[] | "NixOS warning: \(.)")' <<<"$result" || return 1
  if [ "${GITHUB_ACTIONS:-}" = "true" ]; then
    jq -r '.warnings[] | "::warning title=NixOS warning ('"$host"')::\(.)"' <<<"$result"
  fi

  section "host $host: build generated files"
  local drvs
  mapfile -t drvs < <(jq -r '.cheapBuilds[]' <<<"$result")
  if [ ${#drvs[@]} -eq 0 ]; then
    echo "FAIL - host $host: no generated files to build" >&2
    return 1
  fi
  nix-store --realise "${drvs[@]}" --add-root "$tmpdir/cheap" --indirect >/dev/null || return 1
  local drv out
  for drv in "${drvs[@]}"; do
    out=$(nix-store --query --outputs "$drv") || return 1
    case "$drv" in
    *projectGit.json.drv)
      # /etc/nixos/version: osupdate reads `.rev` from it.
      jq -e '.rev | type == "string" and length > 0' "$out" >/dev/null ||
        {
          echo "FAIL - /etc/nixos/version has no rev: $(cat "$out")" >&2
          return 1
        }
      ;;
    *.json.drv) jq -e . "$out" >/dev/null || {
      echo "FAIL - $out is not valid JSON" >&2
      return 1
    } ;;
    esac
    echo "ok   - ${out#/nix/store/*-}"
  done
}

cmd_all() {
  local failed=0 host hosts
  hosts=$(cmd_hosts | jq -r '.[]') || return 1
  [ -n "$hosts" ] || {
    echo "FAIL - the hive has no nodes" >&2
    return 1
  }
  cmd_repo || failed=1
  cmd_shell || failed=1
  cmd_iso || failed=1
  cmd_docs || failed=1
  cmd_darwin || failed=1
  for host in $hosts; do
    cmd_host "$host" || failed=1
  done
  cmd_host "${hosts%%$'\n'*}" --all-modules || failed=1
  return "$failed"
}

tmpdir=$(mktemp -d)
trap 'rm -rf "$tmpdir"' EXIT

case "${1:-}" in
repo | shell | iso | docs | hosts | all) "cmd_$1" ;;
darwin)
  shift
  cmd_darwin "$@"
  ;;
host)
  shift
  cmd_host "$@"
  ;;
*)
  # Usage: the header comment.
  awk 'NR > 1 && !/^#/ { exit } NR > 1 { sub(/^# ?/, ""); print }' "$0" >&2
  exit 2
  ;;
esac
