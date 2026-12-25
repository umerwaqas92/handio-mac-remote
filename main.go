package main

import (
	"bufio"
	"crypto/ecdsa"
	"crypto/elliptic"
	"crypto/rand"
	"crypto/sha256"
	"crypto/subtle"
	"crypto/tls"
	"crypto/x509"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"math/big"
	"net"
	"os"
	"path/filepath"
	"runtime"
	"sync"
	"time"
)

type Event struct {
	K    string
	X, Y int
	T    string
}

// Pairing is saved so the phone only has to scan the code once.
type Pairing struct {
	Key, Cert []byte
	Secret    string
}

const port = "47800"

var (
	mu     sync.Mutex
	active net.Conn
)

// The newest phone wins, so a dropped connection never blocks reconnecting.
func takeOver(c net.Conn) {
	mu.Lock()
	defer mu.Unlock()
	if active != nil {
		active.Close()
	}
	active = c
	input(Event{K: "up"})
	connected(true)
}

func release(c net.Conn) {
	mu.Lock()
	defer mu.Unlock()
	if active == c {
		active = nil
		input(Event{K: "up"})
		connected(false)
	}
}

func serve(c net.Conn, secret string) {
	defer c.Close()
	c.SetDeadline(time.Now().Add(7 * time.Second))
	s := bufio.NewScanner(c)
	s.Buffer(make([]byte, 4096), 16384)
	if !s.Scan() || subtle.ConstantTimeCompare(s.Bytes(), []byte(secret)) != 1 {
		return
	}
	if _, err := c.Write([]byte("OK")); err != nil {
		return
	}
	takeOver(c)
	defer release(c)

	// Each reply is a length then that many JPEG bytes.
	// Negative lengths are status: -1 controls allowed, -2 controls not allowed,
	// and -1000 or less is the pointer position: -1000 - (x*1001 + y), in thousandths.
	var out sync.Mutex
	reply := func(n int32, b []byte) {
		out.Lock()
		defer out.Unlock()
		c.SetWriteDeadline(time.Now().Add(20 * time.Second))
		if binary.Write(c, binary.BigEndian, n) != nil {
			c.Close()
			return
		}
		if len(b) > 0 {
			if _, err := c.Write(b); err != nil {
				c.Close()
			}
		}
	}
	status := func() {
		if allowed() {
			reply(-1, nil)
		} else {
			reply(-2, nil)
		}
	}
	status()
	// Screenshots are taken separately so they never hold up the pointer.
	views := make(chan bool, 1)
	defer close(views)
	go func() {
		for range views {
			b := frame(1920)
			if x, y := cursor(); x >= 0 && len(b) > 0 {
				reply(int32(-1000-(x*1001+y)), nil)
			}
			reply(int32(len(b)), b)
		}
	}()
	for {
		c.SetReadDeadline(time.Now().Add(20 * time.Second))
		if !s.Scan() {
			return
		}
		var e Event
		if json.Unmarshal(s.Bytes(), &e) != nil {
			return
		}
		switch e.K {
		case "view":
			select {
			case views <- true:
			default:
			}
		case "ping":
			go status()
		default:
			input(e)
		}
	}
}

func palmDir() (string, error) {
	dir, err := os.UserConfigDir()
	if err != nil {
		return "", err
	}
	dir = filepath.Join(dir, "Palm")
	return dir, os.MkdirAll(dir, 0700)
}

// Load the saved pairing, or make a new one.
func pairing() Pairing {
	dir, err := palmDir()
	check(err)
	file := filepath.Join(dir, "pairing.json")
	var p Pairing
	if b, err := os.ReadFile(file); err == nil && json.Unmarshal(b, &p) == nil && len(p.Secret) == 48 {
		if _, err := x509.ParseECPrivateKey(p.Key); err == nil {
			return p
		}
	}
	key, err := ecdsa.GenerateKey(elliptic.P256(), rand.Reader)
	check(err)
	cert := &x509.Certificate{SerialNumber: big.NewInt(1), NotBefore: time.Now().Add(-time.Hour), NotAfter: time.Now().AddDate(10, 0, 0), KeyUsage: x509.KeyUsageDigitalSignature, ExtKeyUsage: []x509.ExtKeyUsage{x509.ExtKeyUsageServerAuth}}
	p.Cert, err = x509.CreateCertificate(rand.Reader, cert, cert, &key.PublicKey, key)
	check(err)
	p.Key, err = x509.MarshalECPrivateKey(key)
	check(err)
	token := make([]byte, 24)
	_, err = rand.Read(token)
	check(err)
	p.Secret = hex.EncodeToString(token)
	b, err := json.Marshal(p)
	check(err)
	check(os.WriteFile(file, b, 0600))
	return p
}

// Restart when the Mac joins a network or its address changes, so the code stays right.
func watch(host string) {
	last := host
	for {
		time.Sleep(4 * time.Second)
		now := address()
		if now != "" && now != host && now == last {
			relaunch()
			return
		}
		last = now
	}
}

func listen(host string, cfg *tls.Config) net.Listener {
	var err error
	for i := 0; i < 10; i++ {
		var l net.Listener
		if l, err = tls.Listen("tcp4", net.JoinHostPort(host, port), cfg); err == nil {
			return l
		}
		time.Sleep(300 * time.Millisecond)
	}
	return nil
}

func check(err error) {
	if err != nil {
		panic(err)
	}
}
func init() { runtime.LockOSThread() }
func main() {
	runtime.LockOSThread()
	host := address()
	go watch(host)
	if host == "" {
		ui("Connect this Mac to your home Wi-Fi. Handio will continue by itself.")
		return
	}
	p := pairing()
	paired = p
	key, err := x509.ParseECPrivateKey(p.Key)
	check(err)
	l := listen(host, &tls.Config{MinVersion: tls.VersionTLS13, Certificates: []tls.Certificate{{Certificate: [][]byte{p.Cert}, PrivateKey: key}}})
	if l == nil {
		ui("Another app is using port " + port + ". Is Handio already running? Quit it, then open Handio again.")
		return
	}
	go func() {
		for {
			c, err := l.Accept()
			if err != nil {
				time.Sleep(time.Second)
				continue
			}
			go serve(c, p.Secret)
		}
	}()
	ui(fmt.Sprintf("PALM2|%s|%x|%s", l.Addr(), sha256.Sum256(p.Cert), p.Secret))
}
