# Mihomo VPN Server Deployment

Reusable deployment for a headless Linux server with a Clash/Mihomo subscription. It installs Mihomo, configures a local HTTP proxy, enables the MetaCubeXD Web UI, and refreshes the subscription through systemd.

## Security

Never commit a subscription URL, proxy credential, or account password. The subscription URL is passed through `SUB_URL` at install/update time.

## Install

The tested target is CentOS 7 x86_64. The script also works on most systemd Linux servers with `curl`, `tar`, and `systemctl` available.

```bash
export SUB_URL='https://example.invalid/your-clash-subscription'
sudo -E bash install_mihomo.sh
```

The subscription endpoint must return Clash YAML or a compatible configuration. Some providers return an incorrect `text/html` content type, so validation is based on the response body and Mihomo's own config parser.

## Ports

- HTTP/mixed proxy: `127.0.0.1:7890`
- Controller and Web UI: `127.0.0.1:9090`

The controller is intentionally bound to localhost and is not exposed publicly.

## Web UI

Create a secure SSH tunnel:

```bash
ssh -N -L 9090:127.0.0.1:9090 root@YOUR_SERVER_IP
```

Open `http://127.0.0.1:9090/ui/`, connect to `http://127.0.0.1:9090`, and enter the secret printed by the installer. Set `MIHOMO_SECRET` to choose your own value.

## Verify

```bash
systemctl status mihomo
curl -x http://127.0.0.1:7890 https://api.ipify.org
curl -x http://127.0.0.1:7890 https://example.com -o /dev/null -w '%{http_code}\n'
```

The installer creates `mihomo-subscription-update.timer`, refreshing the subscription every six hours. Manual refresh:

```bash
systemctl start mihomo-subscription-update.service
journalctl -u mihomo-subscription-update.service -n 50 --no-pager
```

For Playwright or other applications, use the proxy server `http://127.0.0.1:7890`. Do not pass old IPROYAL credentials when using the server VPN.
