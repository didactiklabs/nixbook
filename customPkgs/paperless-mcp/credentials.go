package main

import (
	"bytes"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"os/exec"
	"path/filepath"
	"slices"
	"strconv"
	"strings"
	"time"
)

const (
	service = "paperless-mcp"
	// The REST API version the upstream server speaks, and the first
	// Paperless-ngx release it was written for.
	apiVersion = "10"
	minMajor   = 3
	minMinor   = 5

	tokenWhere = "in Paperless: your user menu > My Profile > API Auth Token"
	notSetUp   = "Paperless isn't set up: turn it on and enter its address and an API key in Settings > " +
		"Apps & accounts > Paperless (or PAPERLESS_URL and PAPERLESS_API_KEY)."
)

func home() string {
	dir, _ := os.UserHomeDir()
	return dir
}

func statePath() string {
	base := os.Getenv("XDG_STATE_HOME")
	if base == "" {
		base = filepath.Join(home(), ".local", "state")
	}
	return filepath.Join(base, service, "login.json")
}

// cleanURL is the address of the web app, whatever page of it was pasted.
func cleanURL(raw string) (string, error) {
	raw = strings.TrimSpace(raw)
	if raw == "" {
		return "", nil
	}
	u, err := url.Parse(raw)
	if err != nil || (u.Scheme != "http" && u.Scheme != "https") || u.Host == "" {
		return "", errors.New("the Paperless address must start with http:// or https://")
	}
	if u.User != nil {
		return "", errors.New("the Paperless address can't hold a user name or a password")
	}
	path := strings.TrimRight(u.Path, "/")
	for _, tail := range []string{"/api", "/dashboard", "/documents", "/accounts/login"} {
		path = strings.TrimSuffix(path, tail)
	}
	return u.Scheme + "://" + u.Host + path, nil
}

func serverURL() string {
	raw := os.Getenv("PAPERLESS_URL")
	if strings.TrimSpace(raw) == "" {
		var saved struct{ URL string }
		if data, err := os.ReadFile(statePath()); err == nil && json.Unmarshal(data, &saved) == nil {
			raw = saved.URL
		}
	}
	clean, _ := cleanURL(raw)
	return clean
}

func saveURL(address string) error {
	path := statePath()
	if err := os.MkdirAll(filepath.Dir(path), 0o700); err != nil {
		return err
	}
	data, _ := json.Marshal(map[string]string{"url": address})
	tmp := path + "." + strconv.Itoa(os.Getpid()) + ".tmp"
	if err := os.WriteFile(tmp, data, 0o600); err != nil {
		return err
	}
	return os.Rename(tmp, path)
}

// keyring runs secret-tool; the secret, if any, goes on its stdin.
func keyring(secret string, args ...string) (string, error) {
	cmd := exec.Command("secret-tool", args...)
	var stderr bytes.Buffer
	cmd.Stdin, cmd.Stderr = strings.NewReader(secret), &stderr
	out, err := cmd.Output()
	if said := strings.TrimSpace(stderr.String()); err != nil && said != "" {
		err = errors.New(said)
	}
	return strings.TrimSpace(string(out)), err
}

// loadToken returns the token and where it comes from: env, file, keyring, or
// "" for none.
func loadToken() (token, source string) {
	if token = strings.TrimSpace(os.Getenv("PAPERLESS_API_KEY")); token != "" {
		return token, "env"
	}
	if path := strings.TrimSpace(os.Getenv("PAPERLESS_API_KEY_FILE")); path != "" {
		if rest, ok := strings.CutPrefix(path, "~/"); ok {
			path = filepath.Join(home(), rest)
		}
		if data, err := os.ReadFile(path); err == nil {
			if token = strings.TrimSpace(string(data)); token != "" {
				return token, "file"
			}
		}
	}
	if token, _ = keyring("", "lookup", "service", service); token != "" {
		return token, "keyring"
	}
	return "", ""
}

func status() map[string]any {
	result := map[string]any{"has_key": false, "key_source": nil, "url": nil}
	if token, source := loadToken(); token != "" {
		result["has_key"], result["key_source"] = true, source
	}
	if address := serverURL(); address != "" {
		result["url"] = address
	}
	return result
}

func credentials(args []string, in io.Reader) (map[string]any, error) {
	switch {
	case slices.Equal(args, []string{"status"}):
		return status(), nil
	case slices.Equal(args, []string{"forget"}):
		// secret-tool also fails when there was nothing to clear.
		_, err := keyring("", "clear", "service", service)
		if _, source := loadToken(); source == "keyring" {
			return nil, fmt.Errorf("couldn't take it out of the keyring: %v", err)
		}
		os.Remove(statePath())
		return status(), nil
	case len(args) == 2 && (args[0] == "save" || args[0] == "test"):
		return tryToken(args[0] == "save", args[1], firstLine(in))
	}
	return nil, errors.New("usage: paperless-mcp credentials status | save URL | test URL (API key on stdin) | forget")
}

func tryToken(save bool, raw, typed string) (map[string]any, error) {
	address, err := cleanURL(raw)
	if err != nil {
		return nil, err
	}
	if address == "" {
		return nil, errors.New("the Paperless address is needed")
	}
	token := typed
	if token == "" {
		token, _ = loadToken()
	}
	if token == "" {
		return nil, fmt.Errorf("an API key is needed (%s)", tokenWhere)
	}
	user, release, readOnly, err := whoIs(address, token)
	if err != nil {
		return nil, err
	}
	tools, err := listTools(address, token)
	if err != nil {
		return nil, err
	}
	if save {
		if typed != "" {
			if _, err := keyring(typed, "store", "--label=Paperless API key ("+service+")", "service", service, "kind", "apikey"); err != nil {
				return nil, fmt.Errorf("couldn't save it in the keyring: %s", hide(err.Error(), typed))
			}
		}
		if err := saveURL(address); err != nil {
			return nil, err
		}
	}
	result := status()
	for k, v := range map[string]any{
		"url": address, "has_key": true, "server": address, "user": user,
		"version": release, "tools": len(tools), "readOnly": readOnly,
	} {
		result[k] = v
	}
	return result, nil
}

// whoIs tries the token: whose it is, the server's release, and whether it
// can only read. The token goes to that address alone, never where a redirect
// sends.
func whoIs(address, token string) (user, release string, readOnly bool, err error) {
	req, err := http.NewRequest("GET", address+"/api/ui_settings/", nil)
	if err != nil {
		return "", "", false, err
	}
	req.Header.Set("Authorization", "Token "+token)
	req.Header.Set("Accept", "application/json; version="+apiVersion)
	client := &http.Client{Timeout: 30 * time.Second, CheckRedirect: func(*http.Request, []*http.Request) error {
		return http.ErrUseLastResponse
	}}
	resp, err := client.Do(req)
	if err != nil {
		var wrapped *url.Error
		if errors.As(err, &wrapped) {
			err = wrapped.Err
		}
		return "", "", false, fmt.Errorf("couldn't reach Paperless at %s: %s", address, hide(err.Error(), token))
	}
	defer resp.Body.Close()
	release = resp.Header.Get("X-Version")
	switch code := resp.StatusCode; {
	case code == 401 || code == 403:
		return "", "", false, fmt.Errorf("Paperless refused the API key (HTTP %d): check it (%s)", code, tokenWhere)
	case code == 406 || tooOld(release):
		return "", "", false, fmt.Errorf("this Paperless-ngx (%s) is too old: %d.%d or newer is needed", orUnknown(release), minMajor, minMinor)
	case code >= 300 && code < 400:
		return "", "", false, fmt.Errorf("%s sends elsewhere (%s): enter that address if it is the right one", address, resp.Header.Get("Location"))
	case code != 200:
		return "", "", false, fmt.Errorf("Paperless answered HTTP %d: is the address right?", code)
	}
	var about struct {
		User struct {
			Username    string
			IsSuperuser bool `json:"is_superuser"`
		}
		Permissions []string
	}
	if err := json.NewDecoder(io.LimitReader(resp.Body, 8<<20)).Decode(&about); err != nil || about.User.Username == "" {
		return "", "", false, fmt.Errorf("%s didn't answer as Paperless does: is the address right?", address)
	}
	readOnly = !about.User.IsSuperuser && len(about.Permissions) > 0 &&
		!slices.Contains(about.Permissions, "add_document") && !slices.Contains(about.Permissions, "change_document")
	return about.User.Username, release, readOnly, nil
}

func orUnknown(release string) string {
	if release == "" {
		return "unknown version"
	}
	return release
}

// tooOld is false for a release it can't read (a development build).
func tooOld(release string) bool {
	var major, minor int
	if n, _ := fmt.Sscanf(release, "%d.%d", &major, &minor); n != 2 {
		return false
	}
	return major < minMajor || (major == minMajor && minor < minMinor)
}

func hide(text, token string) string {
	if token == "" {
		return text
	}
	return strings.ReplaceAll(text, token, "***")
}
