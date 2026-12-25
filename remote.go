package main

// Optional remote access: a web page for any phone, reached through Cloudflare.
// Nothing here runs until the user turns it on.

import (
	"bufio"
	"context"
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	_ "embed"
	"encoding/hex"
	"encoding/json"
	"errors"
	"io"
	"net"
	"net/http"
	"os"
	"os/exec"
	"path/filepath"
	"regexp"
	"strconv"
	"strings"
	"sync"
	"time"
)

//go:embed web.html
var page []byte

var (
	paired     Pairing
	remoteLock sync.Mutex
	remoteStop context.CancelFunc
	quickLink  = regexp.MustCompile(`https://[a-z0-9-]+\.trycloudflare\.com`)
	validHost  = regexp.MustCompile(`^([a-z0-9]([a-z0-9-]*[a-z0-9])?\.)+[a-z]{2,}$`)
)

func remoteOff() {
	remoteLock.Lock()
	defer remoteLock.Unlock()
	if remoteStop != nil {
		remoteStop()
		remoteStop = nil
	}
	remoteState("", "")
}

// An empty host makes a temporary link. Otherwise host is a name on the user's own Cloudflare domain.
func remoteOn(host string) {
	remoteOff()
	remoteLock.Lock()
	defer remoteLock.Unlock()
	ctx, cancel := context.WithCancel(context.Background())
	remoteStop = cancel
	remoteState("", "Starting…")
	go func() {
		err := runRemote(ctx, cancel, strings.ToLower(strings.TrimSpace(host)))
		if ctx.Err() == nil || errors.Is(err, errGuesses) {
			remoteState("", err.Error())
		}
		cancel()
	}()
}

var errGuesses = errors.New("Turned off: someone tried too many wrong codes.")

func runRemote(ctx context.Context, cancel context.CancelFunc, host string) error {
	bin := cloudflared()
	if bin == "" {
		return errors.New("Handio needs Cloudflare's free helper. Install cloudflared, then try again.")
	}
	// A temporary link gets a new code each time. A permanent one keeps its code until phones are unpaired.
	token := make([]byte, 24)
	if _, err := rand.Read(token); err != nil {
		return err
	}
	if host != "" {
		m := hmac.New(sha256.New, []byte(paired.Secret))
		m.Write([]byte("web " + host))
		token = m.Sum(nil)[:24]
	}
	code := hex.EncodeToString(token)

	// Only this Mac can reach the page directly. Everyone else comes through the tunnel.
	l, err := net.Listen("tcp4", "127.0.0.1:0")
	if err != nil {
		return err
	}
	guessed := make(chan bool, 1)
	srv := &http.Server{Handler: webHandler(ctx, code, guessed), ReadTimeout: 20 * time.Second, WriteTimeout: 40 * time.Second}
	go srv.Serve(l)
	defer srv.Close()

	dir, err := palmDir()
	if err != nil {
		return err
	}
	// An empty config keeps Handio apart from any tunnels already set up on this Mac.
	config := filepath.Join(dir, "cloudflared.yml")
	if err := os.WriteFile(config, []byte("{}\n"), 0600); err != nil {
		return err
	}
	local := "http://" + l.Addr().String()
	args := []string{"tunnel", "--config", config, "--no-autoupdate", "--url", local}
	link := ""
	if host != "" {
		if args, err = ownTunnel(ctx, bin, config, dir, host, local); err != nil {
			return err
		}
		link = "https://" + host
	}

	go func() {
		select {
		case <-ctx.Done():
		case <-guessed:
			remoteState("", errGuesses.Error())
			cancel()
		}
	}()
	// Cloudflare sometimes does not answer the first time.
	problem := ""
	for try := 0; try < 4 && ctx.Err() == nil; try++ {
		if try > 0 {
			remoteState("", "Cloudflare is slow to answer. Trying again…")
		}
		ready, why, err := runTunnel(ctx, bin, args, link, code)
		if err != nil {
			return err
		}
		if ready {
			return errors.New("The link stopped working. Turn remote access on again.")
		}
		problem = why
	}
	return errors.New(strings.TrimSpace("Cloudflare did not answer. Check the internet and try again. " + problem))
}

// Runs until the tunnel ends. Reports whether it ever worked, and if not, why.
func runTunnel(ctx context.Context, bin string, args []string, link, code string) (ready bool, problem string, err error) {
	// The shell ends the tunnel when Handio closes this pipe, even if Handio is force quit.
	cmd := exec.Command("/bin/sh", append([]string{"-c", `"$0" "$@" </dev/null & p=$!; exec 2>/dev/null; cat >/dev/null; kill $p`, bin}, args...)...)
	alive, err := cmd.StdinPipe()
	if err != nil {
		return
	}
	log, err := cmd.StderrPipe()
	if err != nil {
		return
	}
	if err = cmd.Start(); err != nil {
		return
	}
	stop := context.AfterFunc(ctx, func() { alive.Close() })
	defer stop()
	slow := time.AfterFunc(45*time.Second, func() { alive.Close() })
	defer slow.Stop()
	for s := bufio.NewScanner(log); s.Scan(); {
		line := s.Text()
		if link == "" {
			link = quickLink.FindString(line)
			if link == "https://api.trycloudflare.com" {
				link = "" // the service itself, named in error messages
			}
		}
		if strings.Contains(line, " ERR ") || strings.HasPrefix(line, "failed") {
			problem = lastLine([]byte(line))
		}
		if !ready && link != "" && strings.Contains(line, "Registered tunnel connection") {
			ready = true
			slow.Stop()
			remoteState(link+"/#"+code, "")
		}
	}
	alive.Close()
	cmd.Wait()
	return
}

// Sign in, create a tunnel only for Handio, and point the host at it. Later starts reuse it.
func ownTunnel(ctx context.Context, bin, config, dir, host, local string) ([]string, error) {
	if !validHost.MatchString(host) {
		return nil, errors.New("That address is not valid. Use something like mac.example.com.")
	}
	home, err := os.UserHomeDir()
	if err != nil {
		return nil, err
	}
	if _, err := os.Stat(filepath.Join(home, ".cloudflared", "cert.pem")); err != nil {
		remoteState("", "Sign in to Cloudflare in your browser and choose your domain…")
		if err := exec.CommandContext(ctx, bin, "tunnel", "--config", config, "login").Run(); err != nil {
			return nil, errors.New("Cloudflare sign-in did not finish. Try again.")
		}
	}
	remoteState("", "Setting up "+host+"…")
	sum := sha256.Sum256(paired.Cert)
	host8 := sha256.Sum256([]byte(host))
	name := "palm-" + hex.EncodeToString(sum[:4]) + "-" + hex.EncodeToString(host8[:4])
	creds := filepath.Join(dir, name+".json")
	// The marker is written last, so an interrupted setup starts over.
	done := creds + ".ok"
	if _, err := os.Stat(done); err != nil {
		if os.Remove(creds) == nil {
			exec.CommandContext(ctx, bin, "tunnel", "--config", config, "delete", name).Run()
		}
		if out, err := exec.CommandContext(ctx, bin, "tunnel", "--config", config, "create", "--credentials-file", creds, name).CombinedOutput(); err != nil {
			return nil, errors.New("Cloudflare could not create the tunnel: " + lastLine(out))
		}
		// Never replaces a DNS record that is already there.
		out, err := exec.CommandContext(ctx, bin, "tunnel", "--config", config, "route", "dns", name, host).CombinedOutput()
		if err != nil || !strings.Contains(string(out), " "+host+" ") {
			os.Remove(creds)
			exec.CommandContext(ctx, bin, "tunnel", "--config", config, "delete", name).Run()
			return nil, errors.New("Could not use " + host + ". Pick an unused name on the domain you signed in with. " + lastLine(out))
		}
		if err := os.WriteFile(done, nil, 0600); err != nil {
			return nil, err
		}
	}
	return []string{"tunnel", "--config", config, "--no-autoupdate", "run", "--credentials-file", creds, "--url", local, name}, nil
}

func lastLine(b []byte) string {
	lines := strings.Split(strings.TrimSpace(string(b)), "\n")
	s := lines[len(lines)-1]
	if len(s) > 160 {
		s = s[:160]
	}
	return s
}

func cloudflared() string {
	for _, p := range []string{"/opt/homebrew/bin/cloudflared", "/usr/local/bin/cloudflared"} {
		if _, err := os.Stat(p); err == nil {
			return p
		}
	}
	p, _ := exec.LookPath("cloudflared")
	return p
}

func webHandler(ctx context.Context, code string, guessed chan<- bool) http.Handler {
	var lock, shot sync.Mutex
	wrong, live, seen := 0, false, time.Time{}
	idle := func(limit time.Duration) {
		lock.Lock()
		defer lock.Unlock()
		if live && time.Since(seen) > limit {
			live = false
			input(Event{K: "up"}) // never leave a drag stuck
			webConnected(false)
		}
	}
	go func() {
		t := time.NewTicker(2 * time.Second)
		defer t.Stop()
		for {
			select {
			case <-ctx.Done():
				idle(0)
				return
			case <-t.C:
				idle(10 * time.Second)
			}
		}
	}()
	allow := func(w http.ResponseWriter, r *http.Request) bool {
		given := r.Header.Get("X-Palm")
		lock.Lock()
		defer lock.Unlock()
		if ctx.Err() != nil || subtle.ConstantTimeCompare([]byte(given), []byte(code)) != 1 {
			if given != "" {
				if wrong++; wrong == 20 {
					guessed <- true
				}
			}
			http.Error(w, "wrong code", http.StatusUnauthorized)
			return false
		}
		seen = time.Now()
		if !live {
			live = true
			webConnected(true)
		}
		return true
	}
	mux := http.NewServeMux()
	mux.HandleFunc("GET /{$}", func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "text/html; charset=utf-8")
		w.Write(page)
	})
	mux.HandleFunc("POST /event", func(w http.ResponseWriter, r *http.Request) {
		if !allow(w, r) {
			return
		}
		b, err := io.ReadAll(http.MaxBytesReader(w, r.Body, 64<<10))
		var events []Event
		if err != nil || json.Unmarshal(b, &events) != nil {
			http.Error(w, "bad request", http.StatusBadRequest)
			return
		}
		for _, e := range events {
			input(e)
		}
		w.Header().Set("Content-Type", "application/json")
		json.NewEncoder(w).Encode(map[string]bool{"allowed": allowed()})
	})
	mux.HandleFunc("GET /frame", func(w http.ResponseWriter, r *http.Request) {
		if !allow(w, r) {
			return
		}
		width, _ := strconv.Atoi(r.FormValue("w"))
		shot.Lock()
		b := frame(min(1920, max(640, width)))
		shot.Unlock()
		if len(b) == 0 {
			w.WriteHeader(http.StatusNoContent)
			return
		}
		x, y := cursor()
		w.Header().Set("X-Cursor", strconv.Itoa(x)+","+strconv.Itoa(y))
		w.Header().Set("Content-Type", "image/jpeg")
		w.Write(b)
	})
	return http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		h := w.Header()
		h.Set("Cache-Control", "no-store")
		h.Set("Referrer-Policy", "no-referrer")
		h.Set("X-Content-Type-Options", "nosniff")
		h.Set("X-Robots-Tag", "noindex")
		h.Set("Content-Security-Policy", "default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; img-src blob:; connect-src 'self'; frame-ancestors 'none'; base-uri 'none'; form-action 'none'")
		mux.ServeHTTP(w, r)
	})
}
