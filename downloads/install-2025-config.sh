#!/bin/bash
# Install the Rec Room 2025 client + 2025 patch for recroomed
# Usage: bash install-2025-config.sh [client-dir]
# Default client dir: ~/recroom-2025

set -e

CLIENT_DIR="${1:-$HOME/recroom-2025}"
MIRROR="https://s3.g.megas4.com/2koayuyiwxv4groxzwdbbxg43cwustavrkvfb/recflare/2025/client.zip"
PATCH_URL="https://github.com/recflare/patch-2025/releases/download/v0.0.8/2025Patch-v0.0.8-x64.zip"
CLIENT_ZIP_MD5="6820e89bff41906ded7f5c066027f1d6"

mkdir -p "$CLIENT_DIR"
cd "$CLIENT_DIR"

if [ ! -f "Recroom_Release.exe" ]; then
  echo "Downloading Rec Room 2025 client (~6-8 GB) from mirror..."
  curl -fL -o client.zip "$MIRROR"
  echo "Extracting client..."
  unzip -o client.zip
  rm -f client.zip
  echo "Client extracted."
fi

echo "Writing steam_appid.txt..."
echo 480 > steam_appid.txt

if [ ! -f "2025Patch.dll" ]; then
  echo "Downloading 2025 patch..."
  curl -fsSL -o 2025Patch.zip "$PATCH_URL"
  unzip -o 2025Patch.zip
  rm -f 2025Patch.zip
fi

echo "Configuring 2025patch.ini for recroomed..."
if [ -f "2025patch.ini" ]; then
  sed -i 's/^ApiHost=.*/ApiHost=ns.rec.localhost/' 2025patch.ini
  sed -i 's/^PhotonHost=.*/PhotonHost=127.0.0.1/' 2025patch.ini
  sed -i 's/^PhotonPort=.*/PhotonPort=5058/' 2025patch.ini
else
  cat > 2025patch.ini <<'EOF'
[config]
ApiHost=ns.rec.localhost
PhotonHost=127.0.0.1
PhotonPort=5058
EnableConsole=false
BlockDeadHosts=true
SuppressDuidMismatch=true
EnableTracing=false
EOF
fi

echo ""
echo "2025 client setup complete in: $CLIENT_DIR"
echo "Launch with: wine RecRoomScreen.bat  (or run Injector.exe then Recroom_Release.exe)"
echo "Backend: ns.rec.localhost:8443  Photon: 127.0.0.1:5058"
