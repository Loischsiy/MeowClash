package main

import "testing"

// updateConfig before the first successful setupConfig used to dereference
// the nil currentConfig and panic, killing the core process. It must
// instead initialize the default config and apply the update.
func TestUpdateConfigInitializesDefaultWhenConfigMissing(t *testing.T) {
	savedConfig, savedRunning, savedPending := currentConfig, isRunning, pendingTunEnable
	t.Cleanup(func() {
		currentConfig, isRunning, pendingTunEnable = savedConfig, savedRunning, savedPending
		invalidateAppliedSetup()
	})
	currentConfig = nil
	isRunning = false // updateListeners is a no-op while stopped
	pendingTunEnable = false

	if err := updateConfig(&UpdateParams{}); err != nil {
		t.Fatalf("updateConfig with no currentConfig: %v", err)
	}
	if currentConfig == nil {
		t.Fatal("updateConfig must initialize a default currentConfig")
	}
	if currentConfig.General == nil {
		t.Fatal("initialized default config must have General")
	}

	// A second call reuses the initialized config and applies fields.
	mixedPort := 17890
	if err := updateConfig(&UpdateParams{MixedPort: &mixedPort}); err != nil {
		t.Fatalf("second updateConfig: %v", err)
	}
	if currentConfig.General.MixedPort != mixedPort {
		t.Fatalf("MixedPort = %d, want %d", currentConfig.General.MixedPort, mixedPort)
	}

	// A partially populated Tun update must not dereference nil fields.
	device := "MeowClash"
	if err := updateConfig(&UpdateParams{Tun: &tunSchema{Enable: true, Device: &device}}); err != nil {
		t.Fatalf("updateConfig with partial Tun: %v", err)
	}
	if !currentConfig.General.Tun.Enable || currentConfig.General.Tun.Device != device {
		t.Fatalf("Tun update not applied: %+v", currentConfig.General.Tun)
	}
	if !pendingTunEnable {
		t.Fatal("pendingTunEnable must follow Tun.Enable")
	}

	if err := updateConfig(nil); err == nil {
		t.Fatal("updateConfig(nil) must return an error, not panic")
	}
}

func TestHandleUpdateConfigBeforeSetup(t *testing.T) {
	savedConfig, savedRunning, savedPending := currentConfig, isRunning, pendingTunEnable
	t.Cleanup(func() {
		currentConfig, isRunning, pendingTunEnable = savedConfig, savedRunning, savedPending
		invalidateAppliedSetup()
	})
	currentConfig = nil
	isRunning = false
	pendingTunEnable = false

	if msg := handleUpdateConfig([]byte(`{}`)); msg != "" {
		t.Fatalf("handleUpdateConfig before setupConfig returned %q", msg)
	}
	if currentConfig == nil {
		t.Fatal("handleUpdateConfig must initialize a default currentConfig")
	}
	if msg := handleUpdateConfig([]byte(`not json`)); msg == "" {
		t.Fatal("handleUpdateConfig must report malformed JSON as an error string")
	}
}
