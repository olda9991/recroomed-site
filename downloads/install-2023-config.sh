#!/bin/bash
# Install the 2023 client config into BepInEx/config/
# Run this script with: sudo bash install-2023-config.sh
# Or manually: sudo cp ~/recroomed/net.rec.plugin.cfg /var/home/olda/.local/share/Steam/steamapps/common/RecRoom/BepInEx/config/

set -e

SRC1="/var/home/olda/recroomed/net.rec.plugin.cfg"
SRC2="/var/home/olda/recroomed/vanilla.net.patch.cfg"
DST_DIR="/var/home/olda/.local/share/Steam/steamapps/common/RecRoom/BepInEx/config/"

if [ ! -d "$DST_DIR" ]; then
    echo "ERROR: Destination directory not found: $DST_DIR"
    exit 1
fi

for src in "$SRC1" "$SRC2"; do
    if [ -f "$src" ]; then
        fname=$(basename "$src")
        cp "$src" "$DST_DIR/$fname"
        chmod 644 "$DST_DIR/$fname"
        echo "Installed: $DST_DIR/$fname"
    fi
done

echo ""
echo "2023 client config installed successfully."
echo ""
echo "Now launch Rec Room via Steam. The 2023 client will:"
echo "  - Connect to Luxon Photon at 127.0.0.1:5058"
echo "  - Connect to recflare backend at ns.rec.localhost:8443"
echo "  - Voice chat should work (2023 client is compatible with Luxon)"
