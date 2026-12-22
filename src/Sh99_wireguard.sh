#!/bin/sh
# Padavan / NEWIFI3 D2 - single-peer WireGuard client. Data files are never executed.
umask 077
export PATH=/usr/sbin:/usr/bin:/sbin:/bin
export WG_I_PREFER_BUGGY_USERSPACE_TO_POLISHED_KMOD=1 WG_PROCESS_FOREGROUND=1
D=/etc/storage/wireguard
T=/tmp/wireguard
SELF=$D/Sh99_wireguard.sh
CONF=$D/wg0.conf
WG=$D/bin/wg
GO=$T/wireguard-go
WEB=$D/panel.asp
SLOT=$(cat "$D/slot") || exit 1
case "$SLOT" in adbyby|app[0-9][0-9]) ;; *) exit 1;; esac
ASP_BASENAME=Advanced_Extensions_$SLOT.asp
HASH=4fdac856015d58d87f412e16b4d0900ccc123f88e7c6a17493abaac5eb93d1eb
URL=https://opt.cn2qq.com/opt-file/wireguard-go
[ ! -L "$T" ] || exit 1
[ ! -f "$D/removing" ] || exit 1
mkdir -p "$T" || exit 1
chmod 700 "$T"
cd "$T" || exit 1

log() {
    printf '%s  %s\n' "$(date '+%m-%d %H:%M:%S')" "$*" >> events
    tail -n 20 events > events.new && mv events.new events
    logger -t '【WireGuard】' "$*"
}
note() {
    if [ "$(cat message 2>/dev/null)" != "$*" ]; then log "$*"; fi
    printf '%s\n' "$*" > message
}
fail() { note "$*"; return 1; }
# A 512 MiB NEWIFI3 D2 may unpack almost 21 MiB into /etc. Leave room
# for unrelated services. Never change another mount layout or flash partitions.
reserve_space() {
    [ -f "$D/bin/wireguard-go" ] || return 0
    grep -q '^tmpfs /etc tmpfs rw,noatime,size=21452k ' /proc/mounts || return 0
    [ "$(awk '/^MemFree:/{print $2}' /proc/meminfo)" -gt 65536 ] || return 0
    [ "$(df -k /etc | awk 'END{print $4}')" -lt 1024 ] || return 0
    if mount -t tmpfs -o remount,rw,noatime,size=23500k tmpfs /etc; then
        touch "$T/extra-space"
    else
        log '请检查 /etc 剩余空间'
    fi
}
mount_ui() {
    reserve_space
    chmod 700 "$D" "$D/bin"
    # The firmware expands nvram_dump() from /tmp on each GET.
    [ -s "$WEB" ] || return 1
    if ! grep -q 'wg-ui-v2' "/www/$ASP_BASENAME" || [ "$1" = force ]; then
        cat "$WEB" > webui.asp || return 1
        chmod 600 webui.asp
        if ! grep -q " /www/$ASP_BASENAME " /proc/mounts; then
            mount -o bind "$T/webui.asp" "/www/$ASP_BASENAME" || return 1
        fi
        grep -q 'wg-ui-v2' "/www/$ASP_BASENAME" || return 1
    fi
    if ! grep -q WG_MENU_HOOK_V2 /www/state.js; then
        if grep -q ' /www/state.js ' /proc/mounts; then
            log '已有菜单扩展，保留现有菜单，请直接访问插件页面'
            return 0
        fi
        # Preserve all firmware menus. The previous version used a trailing JS hook.
        sed '/^\/\* WG_MENU_HOOK/,$d' /www/state.js > state.new || return 1
        cat >> state.new <<JSEOF

/* WG_MENU_HOOK_V2 */
(function(){
    if (typeof menuL2_title === 'undefined' || typeof menuL2_link === 'undefined') return;
    var path = '$ASP_BASENAME';
    var idx = menuL2_link.indexOf(path);
    if (idx < 0) idx = menuL2_title.length;
    menuL2_title[idx] = 'WireGuard';
    menuL2_link[idx] = path;
    if (location.pathname.split('/').pop() === path) window.wgMenuIndex = idx;
})();
JSEOF
        cat state.new > state.js || return 1
        rm -f state.new
        if ! grep -q WG_MENU_HOOK_V2 /www/state.js; then
        if grep -q ' /www/state.js ' /proc/mounts; then
            log '已有菜单扩展，保留现有菜单，请直接访问插件页面'
            return 0
        fi
            mount -o bind "$T/state.js" /www/state.js || return 1
        fi
    fi
}
valid_go() {
    [ -s "$1" ] && [ "$(openssl dgst -sha256 "$1" 2>/dev/null | awk '{print $NF}')" = "$HASH" ]
}
prepare() {
    if [ ! -c /dev/net/tun ]; then
        modprobe tun 2>/dev/null
        mkdir -p /dev/net
        [ -c /dev/net/tun ] || mknod /dev/net/tun c 10 200
    fi
    [ -x "$WG" ] && [ -c /dev/net/tun ] || { fail '缺少 wg 或 TUN 设备'; return 1; }
    mkdir -p /var/run/wireguard
    if ! valid_go "$GO"; then
        rm -f go.part
        if valid_go /usr/share/padavan-wireguard/bin/wireguard-go; then
            cp /usr/share/padavan-wireguard/bin/wireguard-go go.part || return 1
        elif valid_go "$D/bin/wireguard-go"; then
            cp "$D/bin/wireguard-go" go.part || return 1
        else
            note '正在从固件软件源下载 wireguard-go'
            wget -q -T 15 -O go.part "$URL" || { rm -f go.part; fail '下载失败，等待 WAN 可用后重试'; return 1; }
        fi
        valid_go go.part || { rm -f go.part; fail '软件包 SHA-256 与已验证版本不符，已拒绝运行'; return 1; }
        chmod 700 go.part && mv -f go.part "$GO" || return 1
    fi
    chmod 700 "$GO"
}
wan() {
    set -- $(ip -4 route show default | awk '$1=="default" && !/dev wg0 / {
        for(i=1;i<=NF;i++){if($i=="via") g=$(i+1); if($i=="dev") d=$(i+1)}
        if(g && d){print g,d;exit}
    }')
    GW=$1; DEV=$2
    [ -n "$DEV" ] && [ -n "$GW" ]
}
# Only consume well-defined data fields. Never source wg0.conf or a generated shell file.
parse() {
    rm -f cfg.err
    awk -v old="$CONF" '
    function bad(m) { print m > "cfg.err"; error=1; exit 1 }
    function trim(v){sub(/^[ \t]+/,"",v);sub(/[ \t]+$/,"",v);return v}
    function ip(v,    oct,count,j) {
        count=split(v,oct,"[.]"); if(count!=4)return 0
        for(j=1;j<=4;j++) if(oct[j]!~/^[0-9]+$/ || oct[j]+0>255 || oct[j]~/^0[0-9]/)return 0
        return 1
    }
    function cidr(v,    subnet){return split(v,subnet,"/")==2 && ip(subnet[1]) && subnet[2]~/^[0-9]+$/ && subnet[2]+0<=32}
    function port(v){return v~/^[0-9]+$/ && v+0>=1 && v+0<=65535}
    BEGIN {
        while((getline l<old)>0){
            sub(/#.*/,"",l); k=tolower(trim(substr(l,1,index(l,"=")-1)))
            if(k=="privatekey" || k=="presharedkey") secret[k]=trim(substr(l,index(l,"=")+1))
        }
        close(old)
    }
    {
        sub(/\r$/,""); raw=$0; sub(/#.*/,""); l=trim($0)
        if(!l){print raw;next}
        if(l=="[Interface]" && !sec){sec=1;print l;next}
        if(l=="[Peer]" && sec==1){sec=2;print l;next}
        pos=index(l,"=")
        if(!sec || !pos || substr(l,1,1)=="[") bad("仅支持一个 [Interface] 和一个 [Peer]")
        name=trim(substr(l,1,pos-1)); k=tolower(name); v=trim(substr(l,pos+1))
        if(seen[k]++) bad("字段重复，请合并同类配置")
        if(sec==1 && k !~ /^(privatekey|address|dns|mtu|listenport)$/)bad("Interface 包含不支持的字段")
        if(sec==2 && k !~ /^(publickey|presharedkey|allowedips|endpoint|persistentkeepalive)$/)bad("Peer 包含不支持的字段")
        if(k~/key$/){
            if(v=="__KEEP__") {v=secret[k]; raw=name " = " v}
            if(length(v)!=44 || v!~/^[A-Za-z0-9+\/]+[AEIMQUYcgkosw048]=$/ || v~/^A+=$/)bad("请检查密钥格式")
        }
        if(k=="address" && (!cidr(v) || v~/^(0\.|127\.|224\.|255\.)/))bad("Address 需要一个 IPv4 地址和前缀")
        if(k=="mtu" && (v!~/^[0-9]+$/ || v+0<576 || v+0>1500))bad("MTU 范围为 576 至 1500")
        if(k=="listenport" && !port(v))bad("ListenPort 无效")
        if(k=="persistentkeepalive" && v!="off" && v!="0" && !port(v))bad("保活间隔无效")
        if(k=="endpoint") {
            if(split(v,a,":")!=2 || !port(a[2]) || a[1]!~/^[A-Za-z0-9][A-Za-z0-9.-]*$/ || (a[1]~/^[0-9.]+$/ && !ip(a[1]))) bad("Endpoint 需要 IPv4 或域名及 UDP 端口")
        }
        if(k=="allowedips" || k=="dns"){
            if(v=="" || v~/,$/)bad("地址列表不能为空");n=split(v,a,",");v=""
            if(!n || n>(k=="dns"?3:32)) bad("请检查地址列表")
            for(i=1;i<=n;i++){
                a[i]=trim(a[i]);v=v (i>1?",":"") a[i]
                if(k=="dns" && !ip(a[i]))bad("DNS 需要 IPv4 地址")
                if(k=="allowedips" && (!cidr(a[i]) || (a[i]~/\/0$/ && (a[i]!="0.0.0.0/0" || n!=1))))bad("AllowedIPs 请使用 IPv4 网段，全局模式填写 0.0.0.0/0")
            }
        }
        data[k]=v; print raw
    }
    END {
        if(error)exit 1
        if(!seen["address"] || !seen["privatekey"] || !seen["publickey"] || !seen["endpoint"] || !seen["allowedips"])bad("缺少地址、密钥、Endpoint 或 AllowedIPs")
        print data["address"],(data["mtu"]?data["mtu"]:1380),data["endpoint"],data["allowedips"],(data["dns"]?data["dns"]:"-") > "cfg.fields"
    }' "$1" > candidate || { fail "$(cat cfg.err 2>/dev/null || echo 配置无效)"; return 1; }
    read ADDR MTU ENDPOINT ALLOWED DNS < cfg.fields
    HOST=${ENDPOINT%:*}; PORT=${ENDPOINT##*:}
    case "$HOST" in
        *[!0-9.]*)
            EP=$(nslookup "$HOST" 2>/dev/null | awk '/^Name:/{f=1} f && /^Address/{for(i=2;i<=NF;i++) if($i~/^[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$/){print $i;exit}}')
            [ -n "$EP" ] || { fail '节点域名解析失败'; return 1; };;
        *) EP=$HOST;;
    esac
    awk -v ep="$EP:$PORT" '{
        sub(/#.*/,""); k=tolower($0);sub(/^[ \t]+/,"",k)
        if(k~/^(address|mtu|dns)[ \t]*=/)next
        if(k~/^endpoint[ \t]*=/){print "Endpoint = " ep;next}
        print
    }' candidate > stripped
}
live() {
    PID=$(cat process.pid 2>/dev/null)
    [ -n "$PID" ] && [ "$(cat "/proc/$PID/comm" 2>/dev/null)" = wireguard-go ] &&
        [ -S /var/run/wireguard/wg0.sock ] && [ -e /sys/class/net/wg0 ]
}
hs() {
    HS=$("$WG" show wg0 latest-handshakes 2>/dev/null | awk 'NR==1{print $2+0}')
    NOW=$(date +%s)
    [ "${HS:-0}" -gt 0 ] && [ "$NOW" -ge "$HS" ] && [ $((NOW-HS)) -lt 190 ]
}

# Store just data needed to remove our own rules. Keep the original default route.
active_params() { read EP GW DEV MTU ALLOWED DNS LAN < active; }
rules() {
    op=$1; rule_no=0
    if [ "$ALLOWED" = 0.0.0.0/0 ]; then
        rule filter FORWARD -i br0 -o "$DEV" -j DROP
        if [ "$DNS" != "-" ]; then
            for protocol in udp tcp; do
                rule nat PREROUTING -i br0 -p "$protocol" --dport 53 -j DNAT --to-destination "$LAN:53"
            done
        fi
    fi
    rule nat POSTROUTING -o wg0 -j MASQUERADE
    rule filter FORWARD -i br0 -o wg0 -j ACCEPT
    rule filter FORWARD -i wg0 -o br0 -m state --state RELATED,ESTABLISHED -j ACCEPT
    for way in -o -i; do
        rule mangle FORWARD "$way" wg0 -p tcp --tcp-flags SYN,RST SYN -j TCPMSS --set-mss "$((MTU-40))"
    done
    [ "$rule_error" != 1 ]
}
rule() {
    tab=$1; shift
    # Keep ownership records for rules that existed before we started.
    rule_no=$((rule_no+1))
    marker="rule.$rule_no"
    if [ "$op" = del ]; then
        [ -e "$marker" ] || return 0
        rm -f "$marker"
        iptables -t "$tab" -D "$@" 2>/dev/null || :
    elif ! iptables -t "$tab" -C "$@" 2>/dev/null; then
        iptables -t "$tab" -I "$@" && touch "$marker" || rule_error=1
    fi
}
dns_apply() {
    [ "$ALLOWED" = 0.0.0.0/0 ] && [ "$DNS" != "-" ] || return 0
    { echo 'nameserver 127.0.0.1'; for server in $(echo "$DNS"|tr ',' ' '); do echo "nameserver $server"; done; } > dns.new
    if [ "$(md5sum < dns.new)" != "$(md5sum < /etc/resolv.conf)" ]; then
        cp /etc/resolv.conf dns.orig || return 1
        cat dns.new > /etc/resolv.conf && killall -HUP dnsmasq || return 1
    fi
}
detach() {
    if [ -s active ]; then
        active_params
        if [ -f dns.orig ] && [ -s dns.new ] && [ "$(md5sum < dns.new)" = "$(md5sum < /etc/resolv.conf)" ]; then
            cat dns.orig > /etc/resolv.conf
            killall -HUP dnsmasq 2>/dev/null
        fi
        rm -f dns.orig dns.new
        if [ -s routes ]; then
            while read prefix; do ip route del "$prefix" dev wg0 metric 55 2>/dev/null; done < routes
        fi
        [ ! -f pinned ] || ip route del "$EP/32" via "$GW" dev "$DEV" metric 55 2>/dev/null
        rules del
        rm -f pinned routes active
    fi
}
attach() {
    read ADDR MTU ENDPOINT ALLOWED DNS < current
    EP=$(cat peer.ip)
    wan || { fail '等待 WAN 网关'; return 1; }
    LAN=$(nvram get lan_ipaddr)
    [ -n "$LAN" ] || return 1
    echo "$EP $GW $DEV $MTU $ALLOWED $DNS $LAN" > active
    : > routes
    if ip route get "$EP" | head -n 1 | grep -q "via $GW dev $DEV"; then
        ip route add "$EP/32" via "$GW" dev "$DEV" metric 55 || return 1
        touch pinned
    fi
    rule_error=0
    rules add || return 1
    if [ "$ALLOWED" = 0.0.0.0/0 ]; then
        list='0.0.0.0/1 128.0.0.0/1'
    else
        list=$(echo "$ALLOWED" | tr ',' ' ')
    fi
    for prefix in $list; do
        ip route add "$prefix" dev wg0 metric 55 || return 1
        echo "$prefix" >> routes
    done
    if ip route get "$EP" | head -n 1 | grep -q 'dev wg0'; then return 1; fi
    dns_apply
}
stop_daemon() {
    PID=$(cat process.pid 2>/dev/null)
    if [ -n "$PID" ] && [ "$(cat "/proc/$PID/comm" 2>/dev/null)" = wireguard-go ] &&
        grep -q "$GO" "/proc/$PID/cmdline" 2>/dev/null; then
        kill "$PID" 2>/dev/null
        n=0
        while [ -e /sys/class/net/wg0 ] && [ "$n" -lt 30 ]; do usleep 100000; n=$((n+1)); done
    fi
    rm -f process.pid current peer.ip lastping
}
launch() {
    wan || { fail '等待 WAN 获取地址'; return 1; }
    prepare || return 1
    if [ -e /sys/class/net/wg0 ]; then fail 'wg0 已由其他进程占用'; return 1; fi
    rm -f /var/run/wireguard/wg0.sock
    nohup "$GO" -f wg0 </dev/null >go.log 2>&1 7>&- 8>&- 9>&- &
    echo $! > process.pid
    n=0
    while ! live && [ "$n" -lt 100 ]; do usleep 100000; n=$((n+1)); done
    if ! live; then stop_daemon; fail '创建 wg0 失败'; return 1; fi
    # Do not assign the connected subnet before receiving an authenticated handshake.
    if ! "$WG" setconf wg0 stripped 2>set.err || ! ip addr add "${ADDR%/*}/32" dev wg0 ||
        ! ip link set dev wg0 mtu "$MTU" up; then
        stop_daemon
        fail '加载配置失败，请检查密钥、地址和端口'
        return 1
    fi
    cp cfg.fields current
    echo "$EP" > peer.ip
    rm -f set.err
    if [ -s active ]; then note 'wg0 已重新创建，等待握手恢复路由'; else note 'wg0 已启动，等待首次握手。当前仍走原网络'; fi
    trigger
}
trigger() {
    read ADDR MTU ENDPOINT ALLOWED DNS < current
    target=$(echo "$ALLOWED" |cut -d, -f1 |cut -d/ -f1)
    [ "$ALLOWED" != 0.0.0.0/0 ] || target=119.29.29.29
    ping -I wg0 -c 1 -w 2 "$target" </dev/null >/dev/null 2>&1 7>&- 8>&- 9>&- &
    date +%s > triggered
}
maintain() {
    [ -e wanted ] || return 0
    if ! live; then
        if [ -f retry ]; then
            delay=$(( $(cat retry)-$(date +%s) ))
            if [ "$delay" -gt 0 ] && [ "$delay" -le 45 ]; then return 0; fi
        fi
        echo $(( $(date +%s)+45 )) > retry
        stop_daemon
        parse "$CONF" && launch || return 1
        rm -f retry
    fi
    if hs; then
        if [ -s active ]; then
            active_params
            prev="$GW $DEV"
            if ! wan || [ "$prev" != "$GW $DEV" ] || ! ip route show | grep -q 'dev wg0 .*metric 55'; then
                detach
            fi
        fi
        if [ ! -s active ]; then
            if attach; then
                note '握手成功，已按 AllowedIPs 启用路由'
            else
                detach
                fail '握手成功，但路由或防火墙应用失败，已回退'
                return 1
            fi
        else
            checked=$(cat lastcheck 2>/dev/null)
            if [ "$((NOW-${checked:-0}))" -ge 30 ] || [ "$NOW" -lt "${checked:-0}" ]; then
                echo "$NOW" > lastcheck
                rule_error=0
                rules add && dns_apply || { fail '维护防火墙或 DNS 失败'; return 1; }
            fi
            note '握手成功，已按 AllowedIPs 启用路由'
        fi
    else
        if [ -s active ]; then note '握手超时，正在重试。保留现有防火墙规则'; fi
        last=$(cat triggered 2>/dev/null)
        if [ "$((NOW-${last:-0}))" -ge 30 ] || [ "$NOW" -lt "${last:-0}" ]; then trigger; fi
    fi
}

b64() { base64 -w 0; }
snapshot() {
    wan
    status=stopped
    [ ! -f wanted ] || status=retry
    HS=0; rx=0; tx=0
    if live; then
        status=waiting
        if hs; then
            status=handshake
            [ ! -s active ] || status=online
        elif [ -s active ]; then status=stale; fi
        set -- $("$WG" show wg0 transfer 2>/dev/null | awk 'NR==1 {print $2,$3}')
        rx=${1:-0}; tx=${2:-0}
    fi
    auto=true
    [ ! -f "$D/disabled" ] || auto=false
    {
        printf '{"status":"%s","auto":%s,"hs":%s,"now":%s,"rx":%s,"tx":%s,' "$status" "$auto" "${HS:-0}" "$(date +%s)" "$rx" "$tx"
        printf '"config":"'
        awk '{sub(/#.*/,""); if(tolower($0)~/^[ \t]*(privatekey|presharedkey)[ \t]*=/){sub(/=.*/,"= __KEEP__")}print}' "$CONF" | b64
        printf '","wan":"'
        printf '%s %s' "$GW" "$DEV" | b64
        printf '","dns":"'
        awk '$1=="nameserver" && $2!="127.0.0.1" {print $2}' /etc/resolv.conf | b64
        printf '","note":"'; cat message 2>/dev/null | b64
        printf '","logs":"'
        {
            if [ -s lastping ]; then cat lastping; echo; fi
            echo '最近事件'
            tail -n 14 events 2>/dev/null
            echo
            if live; then
                "$WG" show wg0 2>/dev/null | awk '!/private key|preshared key|public key|peer:/'
            fi
        } | b64
        printf '","result":"'; cat result 2>/dev/null | b64
        printf '"}\n'
    } > ui.new && mv -f ui.new ui.txt
}
persist() {
    /sbin/mtd_storage.sh save >save.log 2>&1 &&
        grep -q -e 'Done\.' -e 'skip write' save.log
}
reconfigure() {
    parse "$1" || return 1
    prepare || return 1
    wan || { fail 'WAN 未就绪，未更改配置'; return 1; }
    if live && [ "$2" != restart ] && [ "$(md5sum < candidate)" = "$(md5sum < "$CONF")" ] &&
         [ -s current ] && [ "$(cat peer.ip)" = "$EP" ] && [ "$(cat cfg.fields)" = "$(cat current)" ]; then
        "$WG" syncconf wg0 stripped 2>set.err || { fail '重载失败'; return 1; }
        touch wanted
        if [ ! -s active ]; then note 'wg0 已启动，等待首次握手。当前仍走原网络'; fi
        trigger
        return 0
    fi
    NEWEP=$EP
    detach
    stop_daemon
    read ADDR MTU ENDPOINT ALLOWED DNS < cfg.fields
    EP=$NEWEP
    if ! launch; then
        rm -f retry
        return 1
    fi
    touch wanted
    rm -f retry
}
save_config() {
    [ -s upload ] && [ "$(cat upload.id)" = "$request" ] && [ "$(wc -c <upload)" -eq "$1" ] &&
        base64 -d <upload > incoming || { fail '上传不完整，原配置未改动'; return 1; }
    rm -f upload upload.id
    reconfigure incoming reload || return 1
    if [ "$(md5sum < candidate)" != "$(md5sum < "$CONF")" ]; then
        cp "$CONF" previous && cp candidate "$D/wg0.new" && chmod 600 "$D/wg0.new" &&
            mv "$D/wg0.new" "$CONF" && persist || {
                [ ! -s previous ] || cp previous "$CONF"
                detach; stop_daemon; rm -f retry
                fail '写入闪存失败，已回退配置'; return 1
            }
        log '配置已保存，等待握手确认'
    fi
}
set_auto() {
    if [ "$1" = enable ]; then
        [ -f "$D/disabled" ] || return 0
        rm -f "$D/disabled"
    else
        [ ! -f "$D/disabled" ] || return 0
        touch "$D/disabled"
    fi
    if ! persist; then
        if [ "$1" = enable ]; then touch "$D/disabled"; else rm -f "$D/disabled"; fi
        fail '自启设置保存失败'; return 1
    fi
    log '已保存自启设置'
}
perform() {
    case "$1" in
        boot|wan)
            mount_ui || log '页面挂载失败'
            if [ ! -f "$D/disabled" ] && [ ! -f manual_stop ]; then touch wanted; fi
            rm -f retry
            maintain;;
        start) touch wanted; rm -f manual_stop retry; maintain; if live; then trigger; fi;;
        reload|restart)
            reconfigure "$CONF" "$1" || return 1
            rm -f manual_stop;;
        stop)
            touch manual_stop
            rm -f wanted retry
            detach; stop_daemon
            if [ -e /sys/class/net/wg0 ]; then fail 'wg0 未正常退出'; return 1; fi
            note '已停止，未使用 WireGuard 路由';;
        save)
            save_config "$2" || return 1
            rm -f manual_stop;;
        ping)
            live || { fail 'wg0 未运行，未执行 Ping'; return 1; }
            if ping -I wg0 -c 3 -W 2 -w 6 119.29.29.29 >lastping 2>&1; then log '经 wg0 的 Ping 成功'
            else log '经 wg0 的 Ping 未收到回复'; return 1; fi;;
        firewall|dns)
            [ -s active ] && live || return 1
            active_params
            rule_error=0
            rules add && dns_apply || return 1
            log '已检查并恢复隧道规则';;
        enable|disable) set_auto "$1";;
        webui) mount_ui force;;
        tick) maintain;;
        status|json) :;;
        *) return 1;;
    esac
}
# Padavan runs a short SystemCmd only when console_response.asp is fetched.
# Queue long operations so the firmware HTTP process is never blocked by wget or ping.
case "$1" in
    validate)
        parse "$CONF"; rc=$?
        rm -f candidate stripped cfg.fields
        exit "$rc";;
    part|rpc|job)
        request=$2
        case "$request" in ''|*[!0-9a-f]*) exit 1;; esac
        [ "${#request}" -eq 10 ] || exit 1;;
esac
case "$1" in
    part)
        case "$3" in ''|*[!0-9]*) exit 1;; esac
        case "$4" in ''|*[!a-zA-Z0-9+/=]*) exit 1;; esac
        exec 7>transfer.lock
        flock -n 7 || exit 1
        if [ "$3" = 0 ]; then echo "$request" >upload.id; : >upload; fi
        [ "$(cat upload.id)" = "$request" ] && [ "$3" -le 10924 ] && [ "$(wc -c <upload)" -eq "$3" ] || exit 1
        printf '%s' "$4" >>upload && echo "WGOK-$request-$3"
        exit;;
    rpc)
        case "$3" in start|stop|restart|reload|enable|disable|firewall|ping|save) :;; *) exit 1;; esac
        nohup "$SELF" job "$request" "$3" "$4" </dev/null >job.log 2>&1 &
        echo "WGOK-$request"
        exit;;
    watch)
        exec 9>watch.lock
        flock -n 9 || exit 0
        echo $$ >watch.pid
        while [ -x "$SELF" ] && [ ! -e "$D/removing" ]; do
            sleep 5
            [ -x "$SELF" ] && [ ! -f "$D/removing" ] || break
            "$SELF" tick 9>&-
        done;;
    job) shift 2;;
esac
if [ "$1" != tick ] && [ "$1" != stop ]; then
    nohup "$SELF" watch </dev/null >/dev/null 2>&1 &
fi
exec 8>control.lock
if [ "$1" = tick ]; then flock -n 8 || exit 0; else flock 8 || exit 1; fi
if [ -f "$D/removing" ]; then exit 1; fi
if [ "$1" = save ]; then exec 7>transfer.lock; flock 7 || exit 1; fi
perform "$@"
rc=$?
if [ "$1" = start ] && ! live; then rc=1; fi
if [ -n "$request" ]; then
    printf '%s %s %s\n' "$request" "$rc" "$1" >result
fi
rm -f stripped candidate previous incoming cfg.fields set.err
if [ -f upload ] && [ "$(( $(date +%s)-$(stat -c %Y upload) ))" -gt 180 ]; then rm -f upload upload.id; fi
snapshot
case "$1" in
    json) cat ui.txt;;
    status)
        cat message 2>/dev/null
        if live; then "$WG" show wg0 2>/dev/null | awk '!/key|peer:|endpoint:/'; fi;;
esac
exit "$rc"
