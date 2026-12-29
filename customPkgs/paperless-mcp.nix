{ pkgs }:
# The user's Paperless-ngx (https://docs.paperless-ngx.com, their scanned and
# filed documents) for MCP clients: `paperless-mcp`. The tools are
# freeformz/paperless-ngx-mcp's (Go, the whole REST API, Paperless-ngx 3.5+;
# passthru.upstream); ./paperless-mcp, ours, stands in front of it: the API
# token from the keyring (service=paperless-mcp) rather than a client's
# configuration, `credentials` for nixbook-shell's Settings, and refusals
# (accounts, roles and the server's configuration; uploads from outside the
# visible home). Given to the nixbook-shell side panel's DAI
# (assistant.mcpServers), not installed on the PATH.
let
  src = (import ../npins).paperless-ngx-mcp;

  upstream = pkgs.buildGoModule {
    pname = "paperless-ngx-mcp";
    inherit (src) version;
    inherit src;
    vendorHash = "sha256-OVYYv+U2SuItSIxKg+DjDPuftKW/k2t2qKHVf2ol5yM=";
    env.CGO_ENABLED = 0;
    subPackages = [ "." ];
    ldflags = [
      "-s"
      "-w"
      "-X main.version=${src.version}"
    ];
    meta = {
      homepage = "https://github.com/freeformz/paperless-ngx-mcp";
      description = "MCP server for Paperless-ngx document management";
      license = pkgs.lib.licenses.mit;
      mainProgram = "paperless-ngx-mcp";
    };
  };
in
pkgs.buildGoModule {
  pname = "paperless-mcp";
  version = "0.1.0";
  src = ./paperless-mcp;
  vendorHash = null;
  env.CGO_ENABLED = 0;
  ldflags = [
    "-s"
    "-w"
    "-X main.upstream=${pkgs.lib.getExe upstream}"
  ];

  nativeBuildInputs = [ pkgs.makeWrapper ];
  postInstall = ''
    wrapProgram $out/bin/paperless-mcp \
      --suffix PATH : ${pkgs.lib.makeBinPath [ pkgs.libsecret ]}
  '';

  # main_test.go: the relay, the refusals and the credentials with the real
  # upstream against a fake Paperless on the loopback (a stubbed secret-tool).
  preCheck = ''
    export PAPERLESS_TEST_UPSTREAM=${pkgs.lib.getExe upstream}
  '';

  passthru = { inherit upstream; };
  meta = {
    description = "MCP server for the user's Paperless-ngx, its API token in the keyring";
    license = pkgs.lib.licenses.mit;
    mainProgram = "paperless-mcp";
  };
}
