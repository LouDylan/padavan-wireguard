#!/bin/sh
# Run from the private staging directory, after uploading via SSH.
set -eu
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
cd "$(dirname "$0")"
HERE=$PWD
STORE=/etc/storage
D=$STORE/wireguard
T=/tmp/wireguard
SELF=$D/Sh99_wireguard.sh
slot=${1:-app01}
conf=${2:-$HERE/wg0.conf}
policy=${3:-auto}
hooks="started_script.sh post_wan_script.sh post_iptables_script.sh"
abort() { echo "Installation stopped: $*" >&2; exit 1; }
digest() { openssl dgst -sha256 "$1" | awk '{print $NF}'; }
case "$slot" in app[0-9][0-9]|adbyby) ;; *) abort "unknown slot";; esac
case "$policy" in auto|flash|ram) ;; *) abort "expected auto, flash or ram";; esac
grep -q 'MT7621' /proc/cpuinfo || abort "this release targets MT7621"
test -s "$conf" || abort "provide a wg0.conf"
test "$(wc -c < "$conf")" -le 8192 || abort "8 KiB config limit"
test -x /sbin/mtd_storage.sh && test -w "$STORE" || abort "Padavan storage unavailable"
test ! -e /tmp/.storage_locked || abort "storage busy"
for util in base64 openssl flock usleep nohup ip iptables bzip2 awk sort stat; do
    which "$util" >/dev/null || abort "missing $util"
done
for dir in "$D" "$T" /sys/class/net/wg0 /var/run/wireguard/wg0.sock; do
    [ ! -e "$dir" ] && [ ! -L "$dir" ] || abort "already exists: $dir"
done
for hook in $hooks; do
    [ -f "$STORE/$hook" ] && [ ! -L "$STORE/$hook" ] || abort "$hook missing"
    if grep -q Sh99_wireguard.sh "$STORE/$hook"; then abort "existing WireGuard hook"; fi
done
page=/www/Advanced_Extensions_$slot.asp
[ -f "$page" ] && [ ! -L "$page" ] || abort "no usable ASP slot"
if grep -q " $page " /proc/mounts; then abort "page occupied"; fi
if [ "$slot" = adbyby ]; then
    [ "$(nvram get adbyby_enable)" = 0 ] || abort "Adbyby in use"
else
    [ "$(wc -c < "$page")" -le 16 ] || abort "extension slot not empty"
fi
grep -q syscmd /www/console_response.asp || abort "console API missing"
[ "$(digest bin/wg)" = dc53af1abd1648aa99f9436dcc85c077bf25a5ffbe86e8a1522caa280d4acf54 ] || abort "wg checksum"
[ "$(digest bin/wireguard-go)" = 4fdac856015d58d87f412e16b4d0900ccc123f88e7c6a17493abaac5eb93d1eb ] || abort "wireguard-go checksum"
partition=$(awk '$4=="\"Storage\"" {print $2;exit}' /proc/mtd)
[ -n "$partition" ] || abort "Storage partition not found"
capacity=$((0x$partition))
available=$(df -k /etc | awk 'END {print $4}')
[ "$available" -ge 300 ] || abort "low /etc space"
tmp=/tmp/pwg-setup.$$
mkdir "$tmp"
for hook in $hooks; do cp -p "$STORE/$hook" "$tmp/$hook"; done
done_ok=no
rollback() {
    trap - EXIT HUP INT TERM
    if [ "$done_ok" = no ]; then
        echo "Reverting installation" >&2
        for hook in $hooks; do cp -p "$tmp/$hook" "$STORE/$hook"; done
        if [ -x "$SELF" ] && [ -f "$D/slot" ]; then "$SELF" stop >/dev/null 2>&1 || :; fi
        if [ -s "$T/watch.pid" ]; then
            pid=$(cat "$T/watch.pid")
            if grep -q "$SELF" "/proc/$pid/cmdline" 2>/dev/null; then kill "$pid" || :; fi
        fi
        if grep -q 'wg-ui-v2' "$page"; then umount "$page" || :; fi
        if [ /www/state.js -ef "$T/state.js" ] 2>/dev/null; then umount /www/state.js || :; fi
        if [ -d "$D" ]; then mv "$D" "$tmp/incomplete"; fi
        if [ -d "$T" ]; then mv "$T" "$tmp/run"; fi
    fi
    # tmp is a private directory created for this invocation only.
    find "$tmp" -type f -exec rm '{}' ';'
    rmdir "$tmp/incomplete/bin" "$tmp/incomplete" "$tmp/run" "$tmp" 2>/dev/null || :
}
trap rollback EXIT
trap 'exit 1' HUP INT TERM
mkdir "$D" "$D/bin" "$T"
cp Sh99_wireguard.sh panel.asp uninstall.sh "$D/"
cp bin/wg "$D/bin/"
cp "$conf" "$D/wg0.conf"
echo "$slot" > "$D/slot"
echo 1.0.0 > "$D/version"
chmod 700 "$SELF" "$D/bin/wg" "$D/uninstall.sh"
chmod 600 "$D/wg0.conf"
cp bin/wireguard-go "$T/wireguard-go"
chmod 700 "$T/wireguard-go"
"$D/bin/wg" --version
"$T/wireguard-go" --version
"$SELF" validate || { cat "$T/message"; exit 1; }
add_hook() {
    printf '\n# BEGIN padavan-wireguard\n%s%s %s </dev/null >/dev/null 2>&1 &\n# END padavan-wireguard\n' "$3" "$SELF" "$2" >> "$STORE/$1"
    sh -n "$STORE/$1"
}
add_hook started_script.sh boot ''
add_hook post_wan_script.sh wan '[ "$1" = "up" ] && '
add_hook post_iptables_script.sh firewall ''
# Measure the actual directory with the same tool chain used by Padavan.
cd "$STORE"
find * ! -type d -print0 | sort -z | xargs -0 tar -cf "$tmp/estimate.tar"
bzip2 -9 "$tmp/estimate.tar"
size=$(stat -c %s "$tmp/estimate.tar.bz2")
[ "$size" -gt 1000 ] && [ "$((size+65536))" -lt "$capacity" ] || abort "insufficient flash"
if [ "$HERE" = /usr/share/padavan-wireguard ]; then
    mode=rom
elif [ "$policy" != ram ] && [ "$available" -ge 1900 ] && [ "$((size+1800000))" -lt "$capacity" ]; then
    cp "$HERE/bin/wireguard-go" "$D/bin/"
    chmod 700 "$D/bin/wireguard-go"
    mode=flash
elif [ "$policy" = flash ]; then
    abort "cannot keep offline runtime with safety margin"
else
    mode=ram
fi
echo "$mode" > "$D/runtime"
"$SELF" webui
"$SELF" start || { cat "$T/message"; exit 1; }
[ -S /var/run/wireguard/wg0.sock ] || abort "wg0 startup"
grep -q 'wg-ui-v2' "$page" || abort "page not mounted"
/sbin/mtd_storage.sh save > "$tmp/save.log" 2>&1 || abort "flash write failed"
grep -q -e 'Done\.' -e 'skip write' "$tmp/save.log" || abort "no flash confirmation"
done_ok=yes
echo "Installed /Advanced_Extensions_$slot.asp (runtime: $mode)"
cat "$T/message"
