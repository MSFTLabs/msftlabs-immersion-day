#!/bin/bash
# LAB04 web tier: build eShopOnWeb from GitHub at a pinned commit and serve it through nginx on port 80.
# Runs as root, started by /opt/lab/bootstrap.sh from cloud-init. Reads /opt/lab/lab.env.
set -euo pipefail
. /opt/lab/lab.env

export HOME=/root DOTNET_NOLOGO=1 DOTNET_CLI_TELEMETRY_OPTOUT=1 DEBIAN_FRONTEND=noninteractive
COMMIT=4da8212117e87d808d4bbc7da6286fd2147ce606

apt-get update -y
apt-get install -y nginx git dotnet-sdk-8.0

rm -rf /opt/src && mkdir -p /opt/src && cd /opt/src
git init -q
git remote add origin https://github.com/dotnet-architecture/eShopOnWeb.git
git fetch -q --depth 1 origin "$COMMIT"
git checkout -q FETCH_HEAD
systemctl stop eshop 2>/dev/null || true
dotnet publish src/Web/Web.csproj -c Release -o /opt/eshop
chown -R www-data:www-data /opt/eshop

# The app reads its connection strings from Key Vault with the VM's managed identity.
cat >/etc/systemd/system/eshop.service <<EOF
[Unit]
Description=eShopOnWeb
After=network-online.target

[Service]
User=www-data
WorkingDirectory=/opt/eshop
ExecStart=/usr/bin/dotnet /opt/eshop/Web.dll
Restart=always
RestartSec=10
KillSignal=SIGTERM
Environment=ASPNETCORE_ENVIRONMENT=Production
Environment=ASPNETCORE_URLS=http://127.0.0.1:5000
Environment=AZURE_KEY_VAULT_ENDPOINT=https://${KEY_VAULT_NAME}.vault.azure.net/
Environment=AZURE_SQL_CATALOG_CONNECTION_STRING_KEY=eshop-catalog-connection
Environment=AZURE_SQL_IDENTITY_CONNECTION_STRING_KEY=eshop-identity-connection

[Install]
WantedBy=multi-user.target
EOF

cat >/etc/nginx/sites-available/eshop <<'EOF'
server {
  listen 80 default_server;
  server_name _;
  add_header X-Served-By $hostname always;

  location = /health {
    access_log off;
    proxy_pass http://127.0.0.1:5000/home_page_health_check;
    proxy_set_header Host 127.0.0.1;
  }

  location = /whoami {
    default_type text/plain;
    return 200 "$hostname\n";
  }

  location / {
    proxy_pass http://127.0.0.1:5000;
    proxy_set_header Host $host;
    proxy_set_header X-Forwarded-For $proxy_add_x_forwarded_for;
  }
}
EOF
ln -sf /etc/nginx/sites-available/eshop /etc/nginx/sites-enabled/eshop
rm -f /etc/nginx/sites-enabled/default

systemctl daemon-reload
systemctl enable --now eshop nginx
systemctl reload nginx

# The app can't start until the VM identity can read Key Vault, so wait for a healthy response.
for i in $(seq 1 60); do
  if curl -sf http://127.0.0.1/health >/dev/null; then echo "eShopOnWeb is healthy"; exit 0; fi
  sleep 20
done
echo "Not healthy after 20 minutes. Check: journalctl -u eshop --no-pager | tail -50"
exit 1
