package main

import (
	"fmt"
	"os"
)

var curX, curY = 500, 500

func address() string { return "127.0.0.1" }
func ui(s string) {
	fmt.Println(s)
	if h, ok := os.LookupEnv("REMOTE"); ok {
		remoteOn(h)
	}
	select {}
}
func frame(width int) []byte { b, _ := os.ReadFile("test.jpg"); return b }
func input(e Event) {
	fmt.Println(e)
	if e.K == "move" {
		curX, curY = min(999, max(0, curX+e.X)), min(999, max(0, curY+e.Y))
	}
}
func cursor() (int, int)               { return curX, curY }
func allowed() bool                    { return os.Getenv("DENY") == "" }
func relaunch()                        {}
func connected(on bool)                { fmt.Println("connected", on) }
func webConnected(on bool)             { fmt.Println("web connected", on) }
func remoteState(link, message string) { fmt.Println("remote", link, message) }
