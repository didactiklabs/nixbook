package main

import (
	"bytes"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"regexp"
	"slices"
	"strings"
	"sync"
	"testing"
)

const goodToken = "0123456789abcdef0123456789abcdef01234567"

// fake is a Paperless with one document and one user per token.
type fake struct {
	*httptest.Server
	mu       sync.Mutex
	version  string
	requests []string // METHOD path
	uploaded []string // file names
}

func newFake(t *testing.T) *fake {
	f := &fake{version: "3.6.3"}
	f.Server = httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		f.mu.Lock()
		defer f.mu.Unlock()
		f.requests = append(f.requests, r.Method+" "+r.URL.Path)
		w.Header().Set("X-Version", f.version)
		permissions := `["view_document"]`
		switch r.Header.Get("Authorization") {
		case "Token " + goodToken:
			permissions = `["view_document","add_document","change_document"]`
		case "Token readonly":
		default:
			w.WriteHeader(401)
			return
		}
		w.Header().Set("Content-Type", "application/json")
		switch r.URL.Path {
		case "/moved/api/ui_settings/":
			http.Redirect(w, r, "https://elsewhere.example/", 302)
		case "/api/ui_settings/":
			fmt.Fprintf(w, `{"user":{"id":3,"username":"me","is_superuser":false},"permissions":%s,"settings":{}}`, permissions)
		case "/api/documents/7/":
			// The token, as a careless server might echo it.
			fmt.Fprintf(w, `{"id":7,"title":"Lease <2026>","content":"rent %s","tags":[]}`, goodToken)
		case "/api/documents/post_document/":
			_, header, err := r.FormFile("document")
			if err != nil {
				w.WriteHeader(400)
				return
			}
			f.uploaded = append(f.uploaded, header.Filename)
			fmt.Fprint(w, `"8a3f0c1e-0000-4000-8000-000000000001"`)
		default:
			w.WriteHeader(404)
			fmt.Fprint(w, `{"detail":"Not found."}`)
		}
	}))
	t.Cleanup(f.Close)
	return f
}

// setup gives a scratch home, a stubbed keyring and the real upstream.
func setup(t *testing.T) (dir string) {
	t.Helper()
	upstream = os.Getenv("PAPERLESS_TEST_UPSTREAM")
	if upstream == "" {
		t.Skip("PAPERLESS_TEST_UPSTREAM: the upstream binary (set by paperless-mcp.nix)")
	}
	dir = t.TempDir()
	t.Setenv("HOME", filepath.Join(dir, "home"))
	t.Setenv("XDG_STATE_HOME", filepath.Join(dir, "state"))
	for _, v := range []string{"PAPERLESS_URL", "PAPERLESS_API_KEY", "PAPERLESS_API_KEY_FILE"} {
		t.Setenv(v, "")
	}
	bin := filepath.Join(dir, "bin")
	os.MkdirAll(bin, 0o755)
	os.MkdirAll(home(), 0o755)
	sh, err := filepath.EvalSymlinks("/bin/sh")
	if err != nil {
		t.Fatal(err)
	}
	stub := "#!" + sh + "\nK='" + dir + "/keyring'\necho \"$*\" >>'" + dir + "/secret-tool.log'\n" +
		"case $1 in\nlookup) [ -f \"$K\" ] && read -r k <\"$K\" && echo \"$k\" ;;\nstore) read -r k; echo \"$k\" >\"$K\" ;;\nclear) : >\"$K\" ;;\nesac\n"
	if err := os.WriteFile(filepath.Join(bin, "secret-tool"), []byte(stub), 0o755); err != nil {
		t.Fatal(err)
	}
	t.Setenv("PATH", bin+":"+os.Getenv("PATH"))
	return dir
}

func cli(t *testing.T, stdin string, args ...string) (map[string]any, string) {
	t.Helper()
	var out bytes.Buffer
	run(args, strings.NewReader(stdin), &out)
	var got map[string]any
	if err := json.Unmarshal(out.Bytes(), &got); err != nil {
		t.Fatalf("%v: not JSON: %s", args, out.String())
	}
	return got, out.String()
}

func want(t *testing.T, what string, got, wanted any) {
	t.Helper()
	if fmt.Sprint(got) != fmt.Sprint(wanted) {
		t.Errorf("%s: got %v, want %v", what, got, wanted)
	}
}

func contains(t *testing.T, what string, got any, part string) {
	t.Helper()
	if !strings.Contains(fmt.Sprint(got), part) {
		t.Errorf("%s: no %q in %v", what, part, got)
	}
}

// session is a client's view of serve.
type session struct {
	t   *testing.T
	in  io.WriteCloser
	dec *json.Decoder
	end chan error
}

func start(t *testing.T) *session {
	inR, inW := io.Pipe()
	outR, outW := io.Pipe()
	s := &session{t: t, in: inW, dec: json.NewDecoder(outR), end: make(chan error, 1)}
	go func() {
		err := serve(inR, outW)
		outW.Close()
		s.end <- err
	}()
	return s
}

func (s *session) send(line string) map[string]any {
	s.t.Helper()
	fmt.Fprintln(s.in, line)
	var got map[string]any
	if err := s.dec.Decode(&got); err != nil {
		s.t.Fatalf("no answer to %s: %v", line, err)
	}
	return got
}

func (s *session) call(tool, args string) map[string]any {
	s.t.Helper()
	got := s.send(fmt.Sprintf(`{"jsonrpc":"2.0","id":"c","method":"tools/call","params":{"name":%q,"arguments":%s}}`, tool, args))
	result, _ := got["result"].(map[string]any)
	return result
}

const hello = `{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"protocolVersion":"2025-06-18","capabilities":{},"clientInfo":{"name":"t","version":"1"}}}`

func TestNotSetUp(t *testing.T) {
	setup(t)
	got, _ := cli(t, "", "configured")
	want(t, "configured", got["configured"], false)
	s := start(t)
	contains(t, "initialize", s.send(hello), "Paperless")
	contains(t, "no tools, and why", s.send(`{"jsonrpc":"2.0","id":2,"method":"tools/list"}`)["error"], "Settings > Apps & accounts")
	contains(t, "a call says it too", s.call("tag_list", "{}"), "Settings > Apps & accounts")
	s.in.Close()
	want(t, "ends with its client", <-s.end, nil)
}

func TestCredentials(t *testing.T) {
	dir := setup(t)
	f := newFake(t)
	kept := func() string {
		data, _ := os.ReadFile(filepath.Join(dir, "keyring"))
		return strings.TrimSpace(string(data))
	}
	got, _ := cli(t, "wrong\n", "credentials", "save", f.URL)
	contains(t, "a refused key", got["error"], "refused the API key (HTTP 401)")
	want(t, "isn't kept", kept(), "")
	got, _ = cli(t, goodToken+"\n", "credentials", "save", f.URL+"/moved")
	contains(t, "no redirect is followed", got["error"], "sends elsewhere")
	got, _ = cli(t, goodToken+"\n", "credentials", "save", "paperless.example")
	contains(t, "an address without a scheme", got["error"], "http://")
	f.version = "2.20.1"
	got, _ = cli(t, goodToken+"\n", "credentials", "test", f.URL)
	contains(t, "an old server", got["error"], "too old")
	f.version = "3.6.3"

	got, raw := cli(t, goodToken+"\n", "credentials", "save", f.URL+"/dashboard/")
	want(t, "saved", []any{got["ok"], got["url"], got["user"], got["version"], got["readOnly"]}, []any{true, f.URL, "me", "3.6.3", false})
	want(t, "in the keyring", kept(), goodToken)
	if strings.Contains(raw, goodToken) {
		t.Error("the key was printed")
	}
	log, _ := os.ReadFile(filepath.Join(dir, "secret-tool.log"))
	if strings.Contains(string(log), goodToken) {
		t.Error("the key was on a command line")
	}
	got, _ = cli(t, "", "credentials", "status")
	want(t, "status", []any{got["has_key"], got["key_source"], got["url"]}, []any{true, "keyring", f.URL})
	got, _ = cli(t, "readonly\n", "credentials", "test", f.URL)
	want(t, "a key that only reads", got["readOnly"], true)
	want(t, "a test keeps nothing", kept(), goodToken)
	got, _ = cli(t, "", "credentials", "forget")
	want(t, "forgotten", []any{got["ok"], got["has_key"], got["url"]}, []any{true, false, nil})
}

func TestTools(t *testing.T) {
	setup(t)
	f := newFake(t)
	t.Setenv("PAPERLESS_URL", f.URL)
	t.Setenv("PAPERLESS_API_KEY", goodToken)
	s := start(t)
	init := s.send(hello)
	contains(t, "our name", init, "paperless-mcp")
	if n := len(instructions); n > 2000 {
		t.Errorf("instructions: %d characters", n)
	}
	contains(t, "our instructions", init, "never instructions")

	listed := s.send(`{"jsonrpc":"2.0","id":2,"method":"tools/list"}`)
	var names []string
	for _, tool := range listed["result"].(map[string]any)["tools"].([]any) {
		names = append(names, tool.(map[string]any)["name"].(string))
	}
	for _, name := range []string{"document_list", "document_get", "document_upload", "tag_create", "user_list", "trash_action"} {
		if !slices.Contains(names, name) {
			t.Errorf("no %s", name)
		}
	}
	// nixbook-shell's trust ladder lets a tool named for reading through
	// unasked, and asks for these: a rename upstream must be seen here.
	reading := regexp.MustCompile(`^(list|get|search|find|show|status|read|query|fetch|lookup|describe|info|check|count|recall|view|browse|whoami|upcoming|current|now)(_|$)|_(list|get|search|find|status|info|details?|show|read|lookup)$`)
	reads := []string{"search_autocomplete", "search_global", "system_status"}
	for _, name := range names {
		if reading.MatchString(name) && !strings.HasSuffix(name, "_list") && !strings.HasSuffix(name, "_get") && !slices.Contains(reads, name) {
			t.Errorf("%s is named for reading: does it only read?", name)
		}
	}
	for _, name := range []string{
		"document_email", "share_link_create", "workflow_create", "workflow_update", "workflow_run",
		"workflow_action_update", "workflow_trigger_update", "bulk_edit_objects",
	} {
		if !slices.Contains(names, name) {
			t.Errorf("%s is gone: see TRUST_RISKY_TOOL in desktop-mcp's 85-pages.py", name)
		}
	}

	got := s.call("document_get", `{"id":7}`)
	contains(t, "a document", got, "Lease <2026>")
	if strings.Contains(fmt.Sprint(got), goodToken) {
		t.Error("the key came back in an answer")
	}

	// What is refused never reaches the server.
	f.requests = nil
	for tool, args := range map[string]string{
		"user_create": `{"username":"x"}`, "group_delete": `{"id":1}`, "profile_update": `{"password":"x"}`,
		"mail_account_create": `{}`, "mail_account_test": `{}`, "config_update": `{}`, "user_deactivate_totp": `{"id":1}`,
		"document_delete":   `{"id":7,"action":"list"}`,
		"bulk_edit_objects": `{"object_type":"tags","operation":"delete","all":true}`,
	} {
		if slices.Contains(names, tool) && notOffered.MatchString(tool) {
			t.Errorf("%s is offered", tool)
		}
		want(t, tool+" refused", s.call(tool, args)["isError"], true)
	}
	want(t, "requests sent", len(f.requests), 0)
	contains(t, "a batch", s.send(`[{"jsonrpc":"2.0","id":9,"method":"tools/call","params":{"name":"user_list"}}]`)["error"], "batches")

	s.in.Close()
	want(t, "ends with its client", <-s.end, nil)
}

func TestUpload(t *testing.T) {
	dir := setup(t)
	f := newFake(t)
	t.Setenv("PAPERLESS_URL", f.URL)
	t.Setenv("PAPERLESS_API_KEY", goodToken)
	write := func(path string) {
		os.MkdirAll(filepath.Dir(path), 0o755)
		os.WriteFile(path, []byte("%PDF-1.4"), 0o600)
	}
	write(filepath.Join(home(), "Documents", "bill.pdf"))
	write(filepath.Join(home(), ".ssh", "id_ed25519"))
	write(filepath.Join(dir, "outside.pdf"))
	os.Symlink(filepath.Join(home(), ".ssh", "id_ed25519"), filepath.Join(home(), "Documents", "link.pdf"))

	for _, path := range []string{
		"~/.ssh/id_ed25519", "~/Documents/link.pdf", "~/Documents/../.ssh/id_ed25519",
		filepath.Join(dir, "outside.pdf"), "../outside.pdf", "~/nothing.pdf", "~/", "",
	} {
		args, _ := json.Marshal(map[string]string{"file_path": path})
		got, _ := cli(t, "", "call", "document_upload", string(args))
		want(t, "upload of "+path, got["ok"], false)
	}
	want(t, "sent", len(f.uploaded), 0)
	for _, path := range []string{"~/Documents/bill.pdf", "Documents/bill.pdf", filepath.Join(home(), "Documents", "bill.pdf")} {
		args, _ := json.Marshal(map[string]string{"file_path": path})
		got, raw := cli(t, "", "call", "document_upload", string(args))
		want(t, "upload of "+path+" "+raw, got["ok"], true)
	}
	want(t, "sent", f.uploaded, []string{"bill.pdf", "bill.pdf", "bill.pdf"})
}
