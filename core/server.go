//go:build !cgo

package main

import (
	"bufio"
	"encoding/json"
	"fmt"
	"net"
	"runtime/debug"
	"strconv"

	"github.com/metacubex/mihomo/log"
)

var conn net.Conn

func (result ActionResult) send() {
	data, err := result.Json()
	if err != nil {
		return
	}
	send(data)
}

func sendMessage(message Message) {
	result := ActionResult{
		Method: messageMethod,
		Data:   message,
	}
	result.send()
}

func send(data []byte) {
	if conn == nil {
		return
	}
	_, _ = conn.Write(append(data, []byte("\n")...))
}

func startServer(arg string) {

	_, err := strconv.Atoi(arg)

	if err != nil {
		conn, err = net.Dial("unix", arg)
	} else {
		conn, err = net.Dial("tcp", fmt.Sprintf("127.0.0.1:%s", arg))
	}
	if err != nil {
		panic(err.Error())
	}

	defer func(conn net.Conn) {
		_ = conn.Close()
	}(conn)

	reader := bufio.NewReader(conn)

	for {
		data, err := reader.ReadString('\n')
		if err != nil {
			return
		}
		var action = &Action{}

		err = json.Unmarshal([]byte(data), action)

		if err != nil {
			return
		}

		result := ActionResult{
			Id:     action.Id,
			Method: action.Method,
		}

		go func(action *Action, result ActionResult) {
			// A panic in one action handler must not kill the whole core
			// process (and with it every live connection). Recover in the
			// same goroutine that runs handleAction, log the stack, and
			// report the failure to the client instead.
			defer func() {
				if r := recover(); r != nil {
					log.Errorln("[Core] panic while handling %s: %v\n%s", action.Method, r, debug.Stack())
					result.error(fmt.Sprintf("internal error: %v", r))
				}
			}()
			handleAction(action, result)
		}(action, result)
	}
}

func nextHandle(action *Action, result ActionResult) bool {
	return false
}

// hasMessageListener: this platform has no detachable message port, so the
// forwarders always run.
func hasMessageListener() bool {
	return true
}
