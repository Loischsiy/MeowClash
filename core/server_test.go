//go:build !cgo

package main

import (
	"bufio"
	"bytes"
	"context"
	"encoding/json"
	"net"
	"os"
	"os/exec"
	"strconv"
	"strings"
	"testing"
	"time"
)

func TestServerActionRecovery(t *testing.T) {
	const childPort = "MEOWCLASH_TEST_SERVER_PORT"
	if port := os.Getenv(childPort); port != "" {
		startServer(port)
		return
	}

	listener, err := net.ListenTCP("tcp4", &net.TCPAddr{IP: net.IPv4(127, 0, 0, 1)})
	if err != nil {
		t.Fatal(err)
	}
	defer listener.Close()
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	deadline, _ := ctx.Deadline()
	if err := listener.SetDeadline(deadline); err != nil {
		t.Fatal(err)
	}

	cmd := exec.CommandContext(ctx, os.Args[0], "-test.run=^TestServerActionRecovery$")
	cmd.Env = append(os.Environ(), childPort+"="+strconv.Itoa(listener.Addr().(*net.TCPAddr).Port))
	var logs bytes.Buffer
	cmd.Stdout, cmd.Stderr = &logs, &logs
	if err := cmd.Start(); err != nil {
		t.Fatal(err)
	}
	t.Cleanup(func() {
		if cmd.ProcessState == nil {
			_ = cmd.Process.Kill()
			_ = cmd.Wait()
		}
		if t.Failed() {
			t.Logf("core output:\n%s", &logs)
		}
	})

	socket, err := listener.AcceptTCP()
	if err != nil {
		t.Fatal(err)
	}
	defer socket.Close()
	if err := socket.SetDeadline(deadline); err != nil {
		t.Fatal(err)
	}
	writer, reader := json.NewEncoder(socket), bufio.NewReader(socket)
	send := func(id string, method Method, data any) {
		t.Helper()
		if err := writer.Encode(Action{Id: id, Method: method, Data: data}); err != nil {
			t.Fatalf("send %s: %v", method, err)
		}
	}
	receive := func(id string, method Method, code int) any {
		t.Helper()
		line, err := reader.ReadBytes('\n')
		if err != nil {
			t.Fatalf("read response to %s: %v", id, err)
		}
		var result ActionResult
		if err := json.Unmarshal(line, &result); err != nil {
			t.Fatalf("invalid response %q: %v", line, err)
		}
		if result.Id != id || result.Method != method || result.Code != code {
			t.Fatalf("response to %s: %s", id, line)
		}
		return result.Data
	}

	send("early", updateConfigMethod, `{"mixed-port":0}`)
	if got := receive("early", updateConfigMethod, 0); got != "" {
		t.Fatalf("early update returned %v", got)
	}
	send("bad", updateConfigMethod, `not json`)
	if got, _ := receive("bad", updateConfigMethod, -1).(string); !strings.Contains(got, "invalid character") {
		t.Fatalf("malformed update error: %q", got)
	}
	send("panic", crashMethod, nil)
	receive("panic", crashMethod, 0) // The developer command acknowledges before panicking.
	if got := receive("panic", crashMethod, -1); got != "internal error: handle invoke crash" {
		t.Fatalf("panic response: %v", got)
	}
	send("after", getIsInitMethod, nil)
	if got := receive("after", getIsInitMethod, 0); got != false {
		t.Fatalf("query after panic returned %v", got)
	}

	_ = socket.Close()
	if err := cmd.Wait(); err != nil {
		t.Fatal(err)
	}
	if !strings.Contains(logs.String(), "panic while handling crash") || !strings.Contains(logs.String(), "runtime/debug.Stack") {
		t.Fatal("the core did not log the panic and its stack")
	}
}
