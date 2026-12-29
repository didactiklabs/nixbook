// paperless-mcp: the user's Paperless-ngx (their scanned and filed documents)
// for MCP clients.
//
//	paperless-mcp [serve]          the MCP server (stdio)
//	paperless-mcp configured       {"configured"}; exit 1 when not configured
//	paperless-mcp credentials status|forget
//	paperless-mcp credentials save|test URL
//	                               the API token on stdin (empty: the saved
//	                               one), checked on the server; save keeps it
//	                               in the keyring, the URL in its state file
//	paperless-mcp tools            the tools, as JSON
//	paperless-mcp call TOOL [JSON] one of them
//
// The tools are freeformz/paperless-ngx-mcp's (the whole REST API), run as a
// child process. This program is what stands in front of it: the token comes
// from the keyring instead of a client's configuration, and every call goes
// through check (relay.go), which refuses what an assistant has no business
// doing there and files outside the visible part of the home.
//
// The server is PAPERLESS_URL, else the URL `credentials save` kept
// ($XDG_STATE_HOME/paperless-mcp/login.json). The token (Paperless: the user
// menu > My Profile > API Auth Token) is PAPERLESS_API_KEY, else the file
// PAPERLESS_API_KEY_FILE names, else the keyring's service=paperless-mcp
// secret. It is never printed, logged, put in a tool result or on a command
// line.
package main

import (
	"bufio"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"os"
	"strings"
)

const version = "0.1.0"

const usage = "usage: paperless-mcp [serve] | configured | credentials status|save URL|test URL|forget | tools | call TOOL [JSON]"

func main() {
	args := os.Args[1:]
	if len(args) == 0 {
		args = []string{"serve"}
	}
	os.Exit(run(args, os.Stdin, os.Stdout))
}

func run(args []string, in io.Reader, out io.Writer) int {
	switch cmd, rest := args[0], args[1:]; {
	case cmd == "serve" && len(rest) == 0:
		if err := serve(in, out); err != nil {
			fmt.Fprintln(os.Stderr, "paperless-mcp:", err)
			return 1
		}
		return 0
	case cmd == "configured" && len(rest) == 0:
		token, _ := loadToken()
		ok := token != "" && serverURL() != ""
		return answer(out, ok, map[string]any{"configured": ok})
	case cmd == "credentials":
		result, err := credentials(rest, in)
		return report(out, result, err)
	case cmd == "tools" && len(rest) == 0:
		tools, err := listTools(serverURL(), first(loadToken()))
		return report(out, map[string]any{"tools": tools}, err)
	case cmd == "call" && (len(rest) == 1 || len(rest) == 2):
		arguments := json.RawMessage("{}")
		if len(rest) == 2 {
			var object map[string]any
			if json.Unmarshal([]byte(rest[1]), &object) != nil || object == nil {
				return report(out, nil, errors.New("the arguments must be a JSON object"))
			}
			arguments = json.RawMessage(rest[1])
		}
		result, err := callTool(rest[0], arguments)
		if err != nil {
			return report(out, nil, err)
		}
		return answer(out, result["isError"] != true, result)
	case cmd == "version" || cmd == "--version":
		fmt.Fprintln(out, version)
		return 0
	}
	fmt.Fprintln(os.Stderr, usage)
	return 2
}

func first[A, B any](a A, _ B) A { return a }

// report prints {ok, …} or {ok: false, error}.
func report(out io.Writer, result map[string]any, err error) int {
	if err != nil {
		return answer(out, false, map[string]any{"error": err.Error()})
	}
	return answer(out, true, result)
}

func answer(out io.Writer, ok bool, result map[string]any) int {
	result["ok"] = ok
	enc := json.NewEncoder(out)
	enc.SetEscapeHTML(false)
	enc.Encode(result)
	if ok {
		return 0
	}
	return 1
}

func firstLine(in io.Reader) string {
	if f, ok := in.(*os.File); ok {
		if info, err := f.Stat(); err != nil || info.Mode()&os.ModeCharDevice != 0 {
			return ""
		}
	}
	line, _ := bufio.NewReader(in).ReadString('\n')
	return strings.TrimSpace(line)
}
