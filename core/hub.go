package main

import (
	"core/state"
	"encoding/json"
	"fmt"
	"net"
	"runtime"
	"runtime/debug"
	"sort"
	"strconv"
	"sync/atomic"
	"time"

	"github.com/metacubex/mihomo/adapter"
	"github.com/metacubex/mihomo/adapter/outboundgroup"
	"github.com/metacubex/mihomo/adapter/provider"
	"github.com/metacubex/mihomo/common/observable"
	"github.com/metacubex/mihomo/component/mmdb"
	"github.com/metacubex/mihomo/component/resolver"
	"github.com/metacubex/mihomo/component/updater"
	"github.com/metacubex/mihomo/config"
	"github.com/metacubex/mihomo/constant"
	cp "github.com/metacubex/mihomo/constant/provider"
	"github.com/metacubex/mihomo/hub/executor"
	"github.com/metacubex/mihomo/log"
	"github.com/metacubex/mihomo/tunnel"
	"github.com/metacubex/mihomo/tunnel/statistic"
)

var (
	isInit            = false
	externalProviders = map[string]cp.Provider{}
	logSubscriber     observable.Subscription[log.Event]
	healthCheckStopCh chan struct{}
	healthCheckSeen   = map[string]string{}
	// healthCheckResync asks the forwarder goroutine, the only owner of
	// healthCheckSeen while it runs, to forget what it already sent.
	healthCheckResync atomic.Bool
	requestStopCh     chan struct{}
	requestSeen       = map[string]bool{}
)

func handleInitClash(paramsString string) bool {
	var params = InitParams{}
	err := json.Unmarshal([]byte(paramsString), &params)
	if err != nil {
		return false
	}
	version = params.Version
	constant.SetHomeDir(params.HomeDir)
	if !isInit {
		isInit = true
	}
	return isInit
}

func handleStartListener() bool {
	runLock.Lock()
	defer runLock.Unlock()
	if isRunning {
		return true
	}
	isRunning = true
	if currentConfig != nil {
		// On Android TUN is driven by a file descriptor from VpnService in
		// handleStartTun, not by mihomo's internal TUN — keep cfg flag off.
		// On desktop, updateListeners() below will (re)create the TUN device.
		if runtime.GOOS == "android" || runtime.GOOS == "ios" {
			currentConfig.General.Tun.Enable = false
		} else {
			currentConfig.General.Tun.Enable = pendingTunEnable
		}
	}

	// setupConfig already ran executor.ApplyConfig when the profile was loaded,
	// so proxies/rules/DNS/providers are live. Starting only needs to (re)bind
	// listeners and (re)create the TUN device — calling ApplyConfig again would
	// re-run updateProxies, loadProvider(wg.Wait()), updateDNS and runtime.GC()
	// for no reason and was the main source of the long "start" delay.
	log.Infoln("[Listener] start")
	updateListeners()
	resolver.ResetConnection()
	startHealthCheckForwarder()
	startRequestForwarder()
	return true
}

func handleStopListener() bool {
	runLock.Lock()
	defer runLock.Unlock()
	isRunning = false
	log.Infoln("[Listener] stop")
	closeConnections()
	resolver.ResetConnection()
	// Keep health-check forwarder running so proxy pings stay fresh in the UI
	// while the VPN is off. It is torn down only on full shutdown.
	stopRequestForwarder()
	stopListeners()
	return true
}

func handleGetIsInit() bool {
	return isInit
}

func handleForceGc() {
	memoryReclaims.request(func() {
		log.Infoln("[APP] request force GC")
		debug.FreeOSMemory()
	})
}

func handleShutdown() bool {
	invalidateAppliedSetup()
	stopHealthCheckForwarder()
	stopRequestForwarder()
	stopListeners()
	executor.Shutdown()
	requestSeen = nil
	healthCheckResync.Store(true)
	externalProviders = nil
	debug.FreeOSMemory()
	isInit = false
	return true
}

func startHealthCheckForwarder() {
	if healthCheckStopCh != nil {
		return
	}
	healthCheckStopCh = make(chan struct{})
	go func(stopCh chan struct{}) {
		ticker := time.NewTicker(3 * time.Second)
		defer ticker.Stop()
		for {
			select {
			case <-ticker.C:
				forwardHealthCheckDelays()
			case <-stopCh:
				return
			}
		}
	}(healthCheckStopCh)
}

func stopHealthCheckForwarder() {
	if healthCheckStopCh == nil {
		return
	}
	close(healthCheckStopCh)
	healthCheckStopCh = nil
}

func resetHealthCheckForwarderState() {
	healthCheckResync.Store(true)
}

func forwardHealthCheckDelays() {
	// Nobody listens while the Android UI is closed: skip the walk over every
	// proxy instead of formatting delays nobody receives.
	if !hasMessageListener() {
		return
	}
	if healthCheckResync.Swap(false) || healthCheckSeen == nil {
		healthCheckSeen = map[string]string{}
	}
	runLock.Lock()
	if currentConfig == nil {
		runLock.Unlock()
		return
	}
	// Observing delay history must not mark every provider as used. Doing so
	// defeats mihomo's lazy health checks even when the VPN is idle/off.
	proxies := proxiesWithProviders()
	runLock.Unlock()

	for name, proxy := range proxies {
		emitLatestDelay(name, "", proxy.DelayHistory())
		for url, state := range proxy.ExtraDelayHistories() {
			emitLatestDelay(name, url, state.History)
		}
	}
}

// runInitialProviderHealthChecks kicks off one HealthCheck per proxy provider
// in background goroutines, so the UI has pings right after profile load
// without waiting for the provider's own healthcheck-interval to elapse.
// HealthCheck blocks until every URL test finishes, so each provider gets
// its own goroutine to avoid serialising them.
func runInitialProviderHealthChecks() {
	for _, p := range tunnel.Providers() {
		pp, ok := p.(*provider.ProxySetProvider)
		if !ok {
			continue
		}
		go pp.HealthCheck()
	}
}

// startRequestForwarder polls the statistic manager for newly opened trackers
// and pushes each one to Flutter via a RequestMessage. Upstream mihomo does
// not expose the statistic.DefaultRequestNotify hook our old Clash.Meta fork
// relied on, so we emulate it with a short-interval poll.
func startRequestForwarder() {
	if requestStopCh != nil {
		return
	}
	requestSeen = map[string]bool{}
	requestStopCh = make(chan struct{})
	go func(stopCh chan struct{}) {
		ticker := time.NewTicker(1 * time.Second)
		defer ticker.Stop()
		for {
			select {
			case <-ticker.C:
				forwardNewRequests()
			case <-stopCh:
				return
			}
		}
	}(requestStopCh)
}

func stopRequestForwarder() {
	if requestStopCh == nil {
		return
	}
	close(requestStopCh)
	requestStopCh = nil
	requestSeen = map[string]bool{}
}

func forwardNewRequests() {
	// Without a listener every new connection would still be serialized and
	// pushed into the service isolate once a second, for nothing. Leaving
	// requestSeen untouched lets a reattached UI receive the live connections.
	if !hasMessageListener() {
		return
	}
	alive := make(map[string]bool, len(requestSeen))
	statistic.DefaultManager.Range(func(c statistic.Tracker) bool {
		id := c.ID()
		alive[id] = true
		if requestSeen[id] {
			return true
		}
		requestSeen[id] = true
		sendMessage(Message{
			Type: RequestMessage,
			Data: c.Info(),
		})
		return true
	})
	// Drop ids that were closed so short-lived reused ids do not accumulate
	// and a later reconnection with the same id can still be reported.
	for id := range requestSeen {
		if !alive[id] {
			delete(requestSeen, id)
		}
	}
}

func emitLatestDelay(proxyName string, testURL string, history []constant.DelayHistory) {
	if len(history) == 0 {
		return
	}
	latest := history[len(history)-1]
	key := proxyName + "|" + testURL
	signature := fmt.Sprintf("%d:%d", latest.Time.UnixNano(), latest.Delay)
	if healthCheckSeen[key] == signature {
		return
	}
	healthCheckSeen[key] = signature

	delayValue := int32(latest.Delay)
	if latest.Delay == 0 {
		delayValue = -1
	}
	sendMessage(Message{
		Type: DelayMessage,
		Data: &Delay{
			Url:   testURL,
			Name:  proxyName,
			Value: delayValue,
		},
	})
}

func handleValidateConfig(bytes []byte) string {
	normalized := normalizeSubscription(bytes)
	_, err := config.UnmarshalRawConfig(normalized)
	if err != nil {
		return err.Error()
	}
	return ""
}

// handleConvertSubscription returns the input as a clash YAML profile.
//
// If the input is already a clash YAML it is returned unchanged.
// If it is a V2Ray-style subscription (base64 or plain text list of
// vless://, vmess://, trojan://, ss://, hysteria:// ... URIs) it is
// converted to a minimal clash YAML containing the parsed proxies.
//
// Callers can use this to normalize a downloaded subscription before
// persisting it to disk so that subsequent loads succeed.
func handleConvertSubscription(bytes []byte) string {
	return string(normalizeSubscription(bytes))
}

func handleGetProxies() interface{} {
	runLock.Lock()
	defer runLock.Unlock()
	return proxiesWithDescriptions()
}

func handleChangeProxy(data string, fn func(string string)) {
	runLock.Lock()
	go func() {
		defer runLock.Unlock()
		var params = &ChangeProxyParams{}
		err := json.Unmarshal([]byte(data), params)
		if err != nil {
			fn(err.Error())
			return
		}
		groupName := *params.GroupName
		proxyName := *params.ProxyName
		proxies := proxiesWithProviders()
		group, ok := proxies[groupName]
		if !ok {
			fn("Not found group")
			return
		}
		adapterProxy := group.(*adapter.Proxy)
		selector, ok := adapterProxy.ProxyAdapter.(outboundgroup.SelectAble)
		if !ok {
			fn("Group is not selectable")
			return
		}
		if proxyName == "" {
			selector.ForceSet(proxyName)
		} else {
			err = selector.Set(proxyName)
		}
		if err != nil {
			fn(err.Error())
			return
		}

		fn("")
		return
	}()
}

func handleGetTraffic() string {
	up, down := statistic.DefaultManager.Now()
	traffic := map[string]int64{
		"up":   up,
		"down": down,
	}
	data, err := json.Marshal(traffic)
	if err != nil {
		fmt.Println("Error:", err)
		return ""
	}
	return string(data)
}

func handleGetTotalTraffic() string {
	up, down := statistic.DefaultManager.Total()
	traffic := map[string]int64{
		"up":   up,
		"down": down,
	}
	data, err := json.Marshal(traffic)
	if err != nil {
		fmt.Println("Error:", err)
		return ""
	}
	return string(data)
}

func handleResetTraffic() {
	statistic.DefaultManager.ResetStatistic()
}

func handleGetConnections() string {
	runLock.Lock()
	defer runLock.Unlock()
	snapshot := statistic.DefaultManager.Snapshot()
	data, err := json.Marshal(snapshot)
	if err != nil {
		fmt.Println("Error:", err)
		return ""
	}
	return string(data)
}

func handleCloseConnections() bool {
	runLock.Lock()
	defer runLock.Unlock()
	closeConnections()
	return true
}

func closeConnections() {
	statistic.DefaultManager.Range(func(c statistic.Tracker) bool {
		err := c.Close()
		if err != nil {
			return false
		}
		return true
	})
}

func handleResetConnections() bool {
	runLock.Lock()
	defer runLock.Unlock()
	resolver.ResetConnection()
	return true
}

func handleCloseConnection(connectionId string) bool {
	runLock.Lock()
	defer runLock.Unlock()
	c := statistic.DefaultManager.Get(connectionId)
	if c == nil {
		return false
	}
	_ = c.Close()
	return true
}

func handleGetExternalProviders() string {
	runLock.Lock()
	defer runLock.Unlock()
	externalProviders = getExternalProvidersRaw()
	eps := make([]ExternalProvider, 0)
	for _, p := range externalProviderCandidates() {
		externalProvider, err := toExternalProvider(p)
		if err != nil {
			continue
		}
		eps = append(eps, *externalProvider)
	}
	sort.Sort(ExternalProviders(eps))
	data, err := json.Marshal(eps)
	if err != nil {
		return ""
	}
	return string(data)
}

func handleGetExternalProvider(externalProviderName string) string {
	runLock.Lock()
	defer runLock.Unlock()
	externalProvider, exist := externalProviders[externalProviderName]
	if !exist {
		return ""
	}
	e, err := toExternalProvider(externalProvider)
	if err != nil {
		return ""
	}
	data, err := json.Marshal(e)
	if err != nil {
		return ""
	}
	return string(data)
}

func handleUpdateGeoData(geoType string, geoName string, fn func(value string)) {
	go func() {
		var err error
		switch geoType {
		case "MMDB":
			err = updater.UpdateMMDB()
		case "ASN":
			err = updater.UpdateASN()
		case "GeoIp":
			err = updater.UpdateGeoIp()
		case "GeoSite":
			err = updater.UpdateGeoSite()
		}
		if err != nil {
			fn(err.Error())
			return
		}
		// The UI reapplies the profile to load the new files; that setup must
		// not be skipped as unchanged.
		invalidateAppliedSetup()
		fn("")
	}()
}

func handleUpdateExternalProvider(providerName string, fn func(value string)) {
	go func() {
		externalProvider, exist := externalProviders[providerName]
		if !exist {
			fn("external provider is not exist")
			return
		}
		err := externalProvider.Update()
		if err != nil {
			fn(err.Error())
			return
		}
		fn("")
	}()
}

func handleSideLoadExternalProvider(providerName string, data []byte, fn func(value string)) {
	go func() {
		runLock.Lock()
		defer runLock.Unlock()
		externalProvider, exist := externalProviders[providerName]
		if !exist {
			fn("external provider is not exist")
			return
		}
		err := sideUpdateExternalProvider(externalProvider, data)
		if err != nil {
			fn(err.Error())
			return
		}
		fn("")
	}()
}

func handleStartLog() {
	if logSubscriber != nil {
		log.UnSubscribe(logSubscriber)
		logSubscriber = nil
	}
	logSubscriber = log.Subscribe()
	go func() {
		for logData := range logSubscriber {
			if logData.LogLevel < log.Level() {
				continue
			}
			message := &Message{
				Type: LogMessage,
				Data: logData,
			}
			sendMessage(*message)
		}
	}()
}

func handleStopLog() {
	if logSubscriber != nil {
		log.UnSubscribe(logSubscriber)
		logSubscriber = nil
	}
}

func handleGetCountryCode(ip string, fn func(value string)) {
	go func() {
		runLock.Lock()
		defer runLock.Unlock()
		codes := mmdb.IPInstance().LookupCode(net.ParseIP(ip))
		if len(codes) == 0 {
			fn("")
			return
		}
		fn(codes[0])
	}()
}

func handleGetMemory(fn func(value string)) {
	go func() {
		fn(strconv.FormatUint(statistic.DefaultManager.Memory(), 10))
	}()
}

func handleSetState(params string) {
	invalidateAppliedSetup()
	_ = json.Unmarshal([]byte(params), state.CurrentState)
}

func handleGetConfig(path string) (*config.RawConfig, error) {
	bytes, err := readFile(path)
	if err != nil {
		return nil, err
	}
	prof, err := config.UnmarshalRawConfig(bytes)
	if err != nil {
		return nil, err
	}
	return prof, nil
}

func handleCrash() {
	panic("handle invoke crash")
}

func handleUpdateConfig(bytes []byte) string {
	var params = &UpdateParams{}
	err := json.Unmarshal(bytes, params)
	if err != nil {
		return err.Error()
	}
	if err := updateConfig(params); err != nil {
		return err.Error()
	}
	return ""
}

func handleSetupConfig(bytes []byte) string {
	var params = defaultSetupParams()
	err := UnmarshalJson(bytes, params)
	if err != nil {
		log.Errorln("unmarshalRawConfig error %v", err)
		_ = setupConfig(defaultSetupParams())
		return err.Error()
	}
	err = setupConfig(params)
	if err != nil {
		return err.Error()
	}
	return ""
}
