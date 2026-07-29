#!/usr/bin/env bash
set -euo pipefail

: "${SUB_URL:?Set SUB_URL to the subscription URL before running this script}"
MIHOMO_VERSION="${MIHOMO_VERSION:-v1.19.29}"
MIHOMO_ARCHIVE="mihomo-linux-amd64-compatible-${MIHOMO_VERSION}.gz"
MIHOMO_DIR="${MIHOMO_DIR:-/etc/mihomo}"
DATA_DIR="${DATA_DIR:-/var/lib/mihomo}"
PROXY_PORT="${PROXY_PORT:-7890}"
CONTROLLER="${CONTROLLER:-127.0.0.1:9090}"
SECRET="${MIHOMO_SECRET:-$(openssl rand -hex 16 2>/dev/null || date +%s)}"

install -d -m 0755 "$MIHOMO_DIR" "$DATA_DIR" "$DATA_DIR/ui"
tmpdir="$(mktemp -d)"
trap 'rm -rf "$tmpdir"' EXIT

curl -fL --retry 3 -o "$tmpdir/mihomo.gz" \
  "https://github.com/MetaCubeX/mihomo/releases/download/${MIHOMO_VERSION}/${MIHOMO_ARCHIVE}"
gzip -dc "$tmpdir/mihomo.gz" > /usr/local/bin/mihomo
chmod 0755 /usr/local/bin/mihomo

curl -fL --retry 3 -A 'clash-verge' \
  -H 'Accept: application/yaml,text/plain,application/json,*/*' \
  -H 'Client-Mark: clash-verge' "$SUB_URL" -o "$tmpdir/config.yaml"
grep -Eq '^[[:space:]]*(mixed-port|port|socks-port):' "$tmpdir/config.yaml" \
  || { echo 'Subscription response is not a Clash/Mihomo config'; exit 1; }
cp "$tmpdir/config.yaml" "$MIHOMO_DIR/config.yaml"
cat >> "$MIHOMO_DIR/config.yaml" <<EOF_CFG

external-controller: ${CONTROLLER}
external-ui: ${DATA_DIR}/ui
secret: '${SECRET}'
EOF_CFG

curl -fL --retry 3 -o "$tmpdir/metacubexd.tgz" \
  https://github.com/MetaCubeX/metacubexd/releases/download/v1.270.6/compressed-dist.tgz
rm -rf "$DATA_DIR/ui" && mkdir -p "$DATA_DIR/ui"
tar -xzf "$tmpdir/metacubexd.tgz" -C "$DATA_DIR/ui"

/usr/local/bin/mihomo -t -d "$DATA_DIR" -f "$MIHOMO_DIR/config.yaml"

cat > /etc/systemd/system/mihomo.service <<EOF_UNIT
[Unit]
Description=Mihomo proxy service
After=network-online.target
Wants=network-online.target
[Service]
Type=simple
ExecStart=/usr/local/bin/mihomo -d ${DATA_DIR} -f ${MIHOMO_DIR}/config.yaml
Restart=on-failure
RestartSec=5
LimitNOFILE=1048576
[Install]
WantedBy=multi-user.target
EOF_UNIT

cat > /usr/local/sbin/update-mihomo-subscription <<'EOF_UPDATE'
#!/usr/bin/env bash
set -euo pipefail
: "${SUB_URL:?Set SUB_URL before updating}"
config_dir="${MIHOMO_DIR:-/etc/mihomo}"
data_dir="${DATA_DIR:-/var/lib/mihomo}"
tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT
curl -fL --retry 3 -A 'clash-verge' \
  -H 'Accept: application/yaml,text/plain,application/json,*/*' \
  -H 'Client-Mark: clash-verge' "$SUB_URL" -o "$tmp"
grep -Eq '^[[:space:]]*(mixed-port|port|socks-port):' "$tmp"
grep -q '^external-controller:' "$tmp" || cat >> "$tmp" <<EOF_CFG
external-controller: 127.0.0.1:9090
external-ui: ${data_dir}/ui
secret: '${MIHOMO_SECRET:?Set MIHOMO_SECRET before updating}'
EOF_CFG
cp "$tmp" "$config_dir/config.yaml"
/usr/local/bin/mihomo -t -d "$data_dir" -f "$config_dir/config.yaml"
systemctl restart mihomo
EOF_UPDATE
chmod 0755 /usr/local/sbin/update-mihomo-subscription

cat > /etc/systemd/system/mihomo-subscription-update.service <<EOF_UPDATE_UNIT
[Unit]
Description=Refresh Mihomo subscription
[Service]
Type=oneshot
Environment=SUB_URL=${SUB_URL}
Environment=MIHOMO_DIR=${MIHOMO_DIR}
Environment=DATA_DIR=${DATA_DIR}
Environment=MIHOMO_SECRET=${SECRET}
ExecStart=/usr/local/sbin/update-mihomo-subscription
EOF_UPDATE_UNIT

cat > /etc/systemd/system/mihomo-subscription-update.timer <<'EOF_TIMER'
[Unit]
Description=Refresh Mihomo subscription every six hours
[Timer]
OnBootSec=10min
OnUnitActiveSec=6h
Persistent=true
[Install]
WantedBy=timers.target
EOF_TIMER

systemctl daemon-reload
systemctl enable --now mihomo
systemctl enable --now mihomo-subscription-update.timer
echo "Mihomo installed. Controller secret: ${SECRET}"
echo "Proxy: http://127.0.0.1:${PROXY_PORT}"
