{ pkgs }:
# The user's Dawarich (https://github.com/Freika/dawarich, a self-hosted
# location history) and AirTrail (https://github.com/johanohly/AirTrail, a
# self-hosted flight log) for MCP clients: two servers, `dawarich-mcp` and
# `airtrail-mcp`, from one stdlib Python source in ./travel-mcp (no
# upstream). Each relays the server's own MCP endpoint and adds what it
# lacks from the REST API (Dawarich's is read-only: everything that writes
# is added here), with the API key from the keyring (service=dawarich-mcp,
# service=airtrail-mcp), so it never sits in a client's configuration. Given
# to the nixbook-shell side panel's DAI (assistant.mcpServers), not
# installed on the PATH.
pkgs.stdenvNoCC.mkDerivation {
  pname = "travel-mcp";
  version = "0.1.0";
  src = ./travel-mcp;

  nativeBuildInputs = [ pkgs.makeWrapper ];
  nativeInstallCheckInputs = [
    pkgs.python3
    pkgs.jq
  ];

  dontBuild = true;
  installPhase = ''
    runHook preInstall
    install -Dm644 server.py $out/share/travel-mcp/server.py
    ${pkgs.python3}/bin/python3 -m py_compile $out/share/travel-mcp/server.py
    for app in dawarich airtrail; do
      makeWrapper ${pkgs.python3}/bin/python3 $out/bin/$app-mcp \
        --add-flags "-I $out/share/travel-mcp/server.py $app" \
        --suffix PATH : ${pkgs.lib.makeBinPath [ pkgs.libsecret ]}
    done
    runHook postInstall
  '';

  # Every tool, the relay and the credentials against a fake Dawarich and a
  # fake AirTrail on the loopback (a stubbed secret-tool).
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    patchShebangs tests
    TRAVEL_MCP_BIN=$out/bin bash tests/test.sh
    runHook postInstallCheck
  '';

  meta = {
    description = "MCP servers for a Dawarich (location history) and an AirTrail (flight log)";
    license = pkgs.lib.licenses.mit;
  };
}
