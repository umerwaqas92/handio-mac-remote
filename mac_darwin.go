package main

/*

#cgo LDFLAGS: -framework QuartzCore -framework ApplicationServices -framework Cocoa -framework CoreImage -framework ScreenCaptureKit -framework CoreWLAN -framework CoreGraphics
#include <stdlib.h>
char *wifi(void);
void runUI(const char *);
void control(const char *,int,int,const char *);
void *capture(int *,int);
void setRemote(const char *,const char *);
void setWeb(int);
void cursor(int *,int *);
int controlsAllowed(void);
void setConnected(int);
void relaunchApp(void);
*/
import "C"
import "unsafe"

func address() string { p := C.wifi(); defer C.free(unsafe.Pointer(p)); return C.GoString(p) }
func ui(s string)     { p := C.CString(s); defer C.free(unsafe.Pointer(p)); C.runUI(p) }

//export goRemoteOn
func goRemoteOn(host *C.char) { go remoteOn(C.GoString(host)) }

//export goRemoteOff
func goRemoteOff() { go remoteOff() }

// Tell the window what is happening: a link once it works, else a message.
func remoteState(link, message string) {
	l, m := C.CString(link), C.CString(message)
	defer C.free(unsafe.Pointer(l))
	defer C.free(unsafe.Pointer(m))
	C.setRemote(l, m)
}
func webConnected(on bool) {
	n := C.int(0)
	if on {
		n = 1
	}
	C.setWeb(n)
}
func allowed() bool { return C.controlsAllowed() != 0 }
func relaunch()     { C.relaunchApp() }
func connected(on bool) {
	n := C.int(0)
	if on {
		n = 1
	}
	C.setConnected(n)
}
func input(e Event) {
	k, t := C.CString(e.K), C.CString(e.T)
	defer C.free(unsafe.Pointer(k))
	defer C.free(unsafe.Pointer(t))
	C.control(k, C.int(e.X), C.int(e.Y), t)
}
func cursor() (int, int) {
	var x, y C.int
	C.cursor(&x, &y)
	return int(x), int(y)
}
func frame(width int) []byte {
	var n C.int
	p := C.capture(&n, C.int(width))
	if p == nil {
		return nil
	}
	defer C.free(p)
	return C.GoBytes(p, n)
}
