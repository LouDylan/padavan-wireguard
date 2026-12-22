#!/bin/sh
# Last step after building the Padavan root filesystem, before mksquashfs.
set -eu
[ "$#" -eq 2 ] || { echo "Usage: sh tools/integrate.sh ROOTFS BINARY_DIR" >&2; exit 2; }
base=$(cd "$(dirname "$0")/.." && pwd)
root=$(cd "$1" && pwd -P)
bin=$(cd "$2" && pwd -P)
[ "$root" != / ] && [ -d "$root/www" ] && [ -f "$root/sbin/mtd_storage.sh" ] ||
    { echo "Expected a staged Padavan root filesystem" >&2; exit 2; }
[ ! -L "$root/usr" ] && [ ! -L "$root/usr/share" ] || exit 2
dst=$root/usr/share/padavan-wireguard
[ ! -e "$dst" ] && [ ! -L "$dst" ] || { echo "Overlay exists" >&2; exit 1; }
check() {
    actual=$(openssl dgst -sha256 "$bin/$1" | awk '{print $NF}')
    [ "$actual" = "$2" ] || { echo "Unexpected $1 digest" >&2; exit 1; }
}
check wg dc53af1abd1648aa99f9436dcc85c077bf25a5ffbe86e8a1522caa280d4acf54
check wireguard-go 4fdac856015d58d87f412e16b4d0900ccc123f88e7c6a17493abaac5eb93d1eb
mkdir -p "$dst/bin"
for f in install.sh uninstall.sh Sh99_wireguard.sh panel.asp; do
    cp "$base/src/$f" "$dst/$f"
done
cp "$bin/wg" "$bin/wireguard-go" "$dst/bin/"
chmod 755 "$dst" "$dst/bin" "$dst/bin/"* "$dst/"*.sh
chmod 644 "$dst/panel.asp"
echo 'Staged under /usr/share/padavan-wireguard. Supply wg0.conf on the router after boot.'
