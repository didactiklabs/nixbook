{ pkgs }:
# The user's SparkyFitness (https://github.com/CodeWithCJ/SparkyFitness, a
# self-hosted calorie, macro, exercise and health tracker) for MCP clients
# and nixbook-shell's desktop widgets. Stdlib Python, the source in
# ./sparkyfitness-mcp (no upstream). The MCP server relays every tool of the
# server's own MCP endpoint (/mcp, SparkyFitness 1.13+: food, exercises and
# workouts, goals, water, check-ins, reports…) with the API key from the
# keyring (service=sparkyfitness-mcp), so it never sits in a client's
# configuration; the CLI gives the widgets the day, 84 days of activity and
# calories, and logs a workout or water. Given to the nixbook-shell side
# panel's DAI (assistant.mcpServers), not installed on the PATH.
pkgs.stdenvNoCC.mkDerivation {
  pname = "sparkyfitness-mcp";
  version = "0.1.0";
  src = ./sparkyfitness-mcp;

  nativeBuildInputs = [ pkgs.makeWrapper ];
  nativeInstallCheckInputs = [
    pkgs.python3
    pkgs.jq
  ];

  dontBuild = true;
  installPhase = ''
    runHook preInstall
    install -Dm644 server.py $out/share/sparkyfitness-mcp/server.py
    ${pkgs.python3}/bin/python3 -m py_compile $out/share/sparkyfitness-mcp/server.py
    makeWrapper ${pkgs.python3}/bin/python3 $out/bin/sparkyfitness-mcp \
      --add-flags "-I $out/share/sparkyfitness-mcp/server.py" \
      --suffix PATH : ${pkgs.lib.makeBinPath [ pkgs.libsecret ]}
    runHook postInstall
  '';

  # The relay, the credentials and the widgets' commands against a fake
  # SparkyFitness on the loopback (a stubbed secret-tool).
  doInstallCheck = true;
  installCheckPhase = ''
    runHook preInstallCheck
    patchShebangs tests
    SPARKYFITNESS_MCP=$out/bin/sparkyfitness-mcp bash tests/test.sh
    runHook postInstallCheck
  '';

  meta = {
    description = "MCP server and widget helper for a SparkyFitness server: food, macros, workouts, health";
    license = pkgs.lib.licenses.mit;
    mainProgram = "sparkyfitness-mcp";
  };
}
