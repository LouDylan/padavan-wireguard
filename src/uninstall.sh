#!/bin/sh
set -eu
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
D=/etc/storage/wireguard
T=/tmp/wireguard
SELF=$D/Sh99_wireguard.sh
[ -x "$SELF" ] && [ -s "$D/version" ] || exit 1
slot=$(cat "$D/slot")
case "$slot" in app[0-9][0-9]|adbyby) ;; *) exit 1;; esac
page=/www/Advanced_Extensions_$slot.asp
test ! -e /tmp/.storage_locked || exit 1
hooks="started_script.sh post_iptables_script.sh post_wan_script.sh"
cd /etc/storage
tmp=/tmp/pwg-remove.$$
mkdir "$tmp"
for hook in $hooks; do
    grep -q '^# END padavan-wireguard$' "$hook" || exit 1
    cp -p "$hook" "$tmp/$hook"
done
"$SELF" stop
touch "$D/removing"
exec 8>"$T/control.lock"
flock 8
if [ -s "$T/watch.pid" ]; then
    pid=$(cat "$T/watch.pid")
    if grep -q "$SELF" "/proc/$pid/cmdline" 2>/dev/null; then kill "$pid" || :; fi
fi
if [ "$page" -ef "$T/webui.asp" ]; then umount "$page"; fi
if [ /www/state.js -ef "$T/state.js" ]; then umount /www/state.js; fi
for hook in $hooks; do
    sed -i '/^# BEGIN padavan-wireguard$/,/^# END padavan-wireguard$/d' "$hook"
    sh -n "$hook"
done
mv "$D" "$tmp/removed"
if ! /sbin/mtd_storage.sh save >"$tmp/save.log" 2>&1 || ! grep -q -e 'Done\.' -e 'skip write' "$tmp/save.log"; then
    mv "$tmp/removed" "$D"
    rm "$D/removing"
    for hook in $hooks; do cp -p "$tmp/$hook" "$hook"; done
    echo "Flash save failed. Files restored, tunnel stopped." >&2
    exit 1
fi
# Delete only files owned by this installation.
cd "$tmp/removed"
for file in bin/wg bin/wireguard-go wg0.conf slot version runtime disabled removing panel.asp Sh99_wireguard.sh uninstall.sh; do
    if [ -f "$file" ]; then rm "$file"; fi
done
cd /tmp
if [ -f "$T/extra-space" ] && grep -q '^tmpfs /etc tmpfs rw,noatime,size=23500k ' /proc/mounts &&
    [ "$(df -k /etc | awk 'END{print $3}')" -lt 20428 ]; then
    mount -t tmpfs -o remount,rw,noatime,size=21452k tmpfs /etc || :
fi
rmdir "$tmp/removed/bin" "$tmp/removed" 2>/dev/null || echo "Unrecognized files retained under $tmp/removed"
for hook in $hooks; do rm "$tmp/$hook"; done
rm "$tmp/save.log"
rmdir "$tmp" 2>/dev/null || :
[ ! -L "$T" ] || exit 1
find "$T" -type f -exec rm '{}' ';'
rmdir "$T" || :
echo 'Padavan WireGuard removed'
