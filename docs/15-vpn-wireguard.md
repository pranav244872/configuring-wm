# WireGuard VPN settings

The VPN tab uses NetworkManager, nmcli, Python with PyGObject and libnm, iproute2,
curl and coreutils. Zenity supplies the optional file picker. The helper travels
with the Quickshell configuration.

From the repository root, update the settings panes and top bar together.
Back up local edits to these files first.

```bash
(
  cd .config/quickshell || exit
  cp --parents modules/{qmldir,WindowCloseButton.qml} modules/settings/{*.qml,qmldir,vpn.py} \
    modules/topbar/{BatteryGauge,StatusIcons,TopBar}.qml \
    assets/icons/custom/{battery-*,settings-*,mode-*,vpn*}.svg ~/.config/quickshell/
)
qs ipc call settings openTab vpn
```

Reload Quickshell if it did not reload automatically. Choose **Add VPN**, paste
one or more WireGuard configurations or open a .conf file, then preview and
review names and routes. Ctrl+Enter advances the form. Escape cancels it.
The editor displays private keys. After import the clipboard button clears
unchanged clipboard contents. Clipboard managers may retain history.

The helper uses a private temporary directory in XDG_RUNTIME_DIR and libnm's
WireGuard importer. It rejects script hooks and custom routing directives.
New profiles have auto-connect off. Enabling it disables auto-connect on other
WireGuard profiles. Switching disconnects other WireGuard profiles first.
Replacement saves the new profile before deleting the old one. Batch operations
can partially succeed. Refresh the list after any failure.

While the page is open it samples routes and interface counters every five
seconds. The timer measures time observed on this page. When an active profile
appears, the page checks IPv4 connectivity via api.ipify.org using curl bound
to the VPN interface if the IPv4 route points there. The refresh button next to the exit IP repeats this request.
IPv6 status reflects a local route lookup only. Outside routes can be intentional
for split tunnels. Adding ::/0 requests IPv6 routing through the VPN. It does
not provide a firewall kill switch. Check both routes after connecting.

Run offline tests with `python -B -m unittest discover -s tests`.

The shield beside Wi-Fi appears when NetworkManager reports an activated
WireGuard or VPN connection. Hover to see the name and click to open VPN settings.
The shield indicates connection state only. The page manages WireGuard profiles.
The top bar listens for NetworkManager changes without polling or IP lookups.
