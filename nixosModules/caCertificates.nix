{
  config,
  pkgs,
  lib,
  ...
}:
let
  cfg = config.customNixOSModules;
  caFiles =
    lib.optional cfg.caCertificates.rpcu.enable ../assets/certs/rpcu-ca.crt
    ++ lib.optional cfg.caCertificates.bealv.enable ../assets/certs/bealv-ca.crt
    ++ lib.optional cfg.caCertificates.didactiklabs.enable ../assets/certs/didactiklabs-ca.crt
    ++ lib.optional cfg.caCertificates.logicmg.enable ../assets/certs/logicmg-ca.crt;
  # A PEM file's body is its certificate in base64 DER, the form Chrome's
  # CACertificates policy takes (one certificate per file in assets/certs).
  pemBody =
    file:
    lib.concatStrings (
      lib.filter (line: line != "" && !lib.hasPrefix "-----" line) (
        lib.splitString "\n" (builtins.readFile file)
      )
    );
  # Chrome and Chromium keep their own trust settings and Firefox its own
  # store: their enterprise policies add these CAs. Chrome/Chromium merge
  # every JSON file of their managed policy folder, so this one stands beside
  # programs.chromium's; unused when the browser isn't installed.
  chromePolicy = builtins.toJSON { CACertificates = map pemBody caFiles; };
  firefoxCerts = map (file: "${file}") caFiles;
in
{
  options.customNixOSModules.caCertificates = {
    rpcu.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to install the RPCU internal CA certificate system-wide.

        Adds assets/certs/rpcu-ca.crt (RPCU VPN CA 2027, limited to
        *.rpcu.vpn names) to the system PKI trust store and exposes it at
        /etc/ssl/certs/rpcu-ca.crt so tools like curl, git, and browsers
        trust internal RPCU HTTPS endpoints without warnings. Zen, Firefox,
        Chrome and Chromium get every CA turned on here through their
        enterprise policies.
      '';
    };
    bealv.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to install the Bealv internal CA certificate system-wide.

        Adds assets/certs/bealv-ca.crt to the system PKI trust store and
        exposes it at /etc/ssl/certs/bealv-ca.crt so tools like curl, git,
        and browsers trust internal Bealv HTTPS endpoints without warnings.
      '';
    };
    didactiklabs.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to install the DidactikLabs internal CA certificate system-wide.

        Adds assets/certs/didactiklabs-ca.crt to the system PKI trust store
        and exposes it at /etc/ssl/certs/didactiklabs-ca.crt so all system
        tools trust internal DidactikLabs HTTPS endpoints (e.g. the Atuin
        sync server, private container registries, etc.).
      '';
    };
    logicmg.enable = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Whether to install the LogicMG internal CA certificate system-wide.

        Adds assets/certs/logicmg-ca.crt to the system PKI trust store so
        all system tools trust internal LogicMG HTTPS endpoints.

        Used on: nishinoya (aamoyel's machine).
      '';
    };
  };
  config = {
    # NixOS builds the trust store from pkgs.cacert already: list only the
    # extra internal CAs here (listing cacert's bundle duplicated every root).
    security.pki.certificateFiles = caFiles;
    # Firefox managed by NixOS: through its module (it owns policies.json).
    programs.firefox.policies = lib.mkIf (caFiles != [ ] && config.programs.firefox.enable) {
      Certificates.Install = firefoxCerts;
    };
    environment.etc = {
      "opt/chrome/policies/managed/nixbook-ca-certificates.json" = lib.mkIf (caFiles != [ ]) {
        text = chromePolicy;
      };
      "chromium/policies/managed/nixbook-ca-certificates.json" = lib.mkIf (caFiles != [ ]) {
        text = chromePolicy;
      };
      # Firefox from a plain package (pkgs.firefox) reads this file.
      "firefox/policies/policies.json" = lib.mkIf (caFiles != [ ] && !config.programs.firefox.enable) {
        text = builtins.toJSON { policies.Certificates.Install = firefoxCerts; };
      };
      "ssl/certs/ca-certs.crt" = {
        source = "${pkgs.cacert}/etc/ssl/certs/ca-bundle.crt";
        mode = "0644";
      };
      "ssl/certs/didactiklabs-ca.crt" = lib.mkIf cfg.caCertificates.didactiklabs.enable {
        source = ../assets/certs/didactiklabs-ca.crt;
        mode = "0644";
      };
      "ssl/certs/rpcu-ca.crt" = lib.mkIf cfg.caCertificates.rpcu.enable {
        source = ../assets/certs/rpcu-ca.crt;
        mode = "0644";
      };
      "ssl/certs/bealv-ca.crt" = lib.mkIf cfg.caCertificates.bealv.enable {
        source = ../assets/certs/bealv-ca.crt;
        mode = "0644";
      };
    };
  };
}
