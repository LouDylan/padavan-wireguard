<!DOCTYPE html>
<html>
<head>
<title><#Web_Title#> - WireGuard 客户端</title>
<meta http-equiv="Content-Type" content="text/html; charset=utf-8">
<meta http-equiv="Pragma" content="no-cache">
<meta http-equiv="Expires" content="-1">
<link rel="shortcut icon" href="images/favicon.ico">
<link rel="icon" href="images/favicon.png">
<link rel="stylesheet" type="text/css" href="/bootstrap/css/bootstrap.min.css">
<link rel="stylesheet" type="text/css" href="/bootstrap/css/main.css">
<link rel="stylesheet" type="text/css" href="/bootstrap/css/engage.itoggle.css">
<script type="text/javascript" src="/jquery.js"></script>
<script type="text/javascript" src="/bootstrap/js/bootstrap.min.js"></script>
<script type="text/javascript" src="/bootstrap/js/engage.itoggle.min.js"></script>
<script type="text/javascript" src="/state.js"></script>
<script type="text/javascript" src="/general.js"></script>
<script type="text/javascript" src="/itoggle.js"></script>
<script type="text/javascript" src="/popup.js"></script>
<script type="text/javascript" src="/help.js"></script>
<style>
.wg-cards { display: flex; flex-wrap: wrap; gap: 10px; margin: 12px 0; }
.wg-card { flex: 1 1 160px; background: #f8fafc; border: 1px solid #dce3ec; border-radius: 6px; padding: 10px 12px; box-shadow: inset 0 1px 0 #fff; }
.wg-card-title { font-size: 12px; color: #64748b; margin-bottom: 4px; font-weight: bold; }
.wg-card-val { font-size: 16px; font-weight: bold; color: #1e293b; word-break: break-all; }
.wg-card-sub { font-size: 11px; color: #64748b; margin-top: 3px; }
.wg-badge { display: inline-block; padding: 2px 8px; border-radius: 12px; font-size: 12px; font-weight: bold; color: #fff; }
.wg-badge-up { background: #16a34a; }
.wg-badge-down { background: #dc2626; }
.wg-badge-warn { background: #d97706; }
.wg-btn-bar { display: flex; flex-wrap: wrap; gap: 6px; margin: 10px 0; align-items: center; }
.wg-log-box { width: 98%; height: 220px; font-family: Menlo, Monaco, Consolas, monospace; font-size: 12px; background: #0f172a; color: #e2e8f0; border: 1px solid #334155; border-radius: 4px; padding: 8px; line-height: 1.45; }
.wg-conf-box { width: 98%; height: 230px; font-family: Menlo, Monaco, Consolas, monospace; font-size: 13px; background: #fff; color: #0f172a; border: 1px solid #cbd5e1; border-radius: 4px; padding: 8px; line-height: 1.5; }
.wg-input { width: 92%; font-family: Menlo, Monaco, Consolas, monospace; font-size: 12px; }
.wg-card-sub {font-size:12px; line-height:1.5}
#hint {margin:10px 0; padding:8px 12px; color:#824300; border-left:3px solid #d97706; background:#fff7e6;line-height:1.7}
#hint.connected {background:#effbf5;border-color:#16a34a;color:#166534}
#st_wan {word-wrap:break-word}
.wg-input,.wg-conf-box,.wg-log-box {box-sizing:border-box!important}
.wg-input {height:32px!important;margin-bottom:0!important}
.wg-conf-box,.wg-log-box {padding:10px!important;line-height:1.6!important}
.wg-btn-bar .btn {white-space:nowrap}
.wg-badge {line-height:1.6}
</style>
<script>
// wg-ui-v2
<% login_state_hook(); %>
var $j = jQuery.noConflict(), pollTimer, last, pending, rawMode=false, inFlight=false;
var scriptPath = '/etc/storage/wireguard/Sh99_wireguard.sh ';
var fields = {Endpoint:'endpoint', Address:'address', MTU:'mtu', DNS:'dns', PrivateKey:'privkey',
    PublicKey:'pubkey', PresharedKey:'psk', AllowedIPs:'allowed', PersistentKeepalive:'keepalive'};
function initial(){
    try {show_banner(1);} catch(e){}
    try {show_menu(8,window.wgMenuIndex||0,0);} catch(e){}
    try {show_footer();} catch(e){}
    try { render(JSON.parse(document.getElementById('wg-state').textContent),true); }
    catch(e){ message('等待路由器更新状态…','warn'); }
    toggleAutoRefresh(true);
}
function toggleAutoRefresh(on){
    clearInterval(pollTimer);
    if(on) pollTimer=setInterval(function(){if(!pending&&!document.hidden)refreshStatus();},5000);
}
function bytes(n){
    var unit=['B','KB','MB','GB','TB'],i=0;
    while(n>=1024&&i<4){n/=1024;i++;}
    return n.toFixed(i?1:0)+' '+unit[i];
}
function decode(s){return decodeURIComponent(escape(atob(s||'')));}
function parseConfig(raw){
    var map={};
    raw.split(/\r?\n/).forEach(function(line){
        var m=line.match(/^\s*(\w+)\s*=\s*([^#]*)/);
        if(m)map[m[1].toLowerCase()]=$j.trim(m[2]);
    });
    return map;
}
function fillForm(raw){
    var map=parseConfig(raw);
    $j.each(fields,function(k,id){$j('#f_'+id).val(map[k.toLowerCase()]||'');});
}
function syncForm(){
    var raw=$j('#wg_conf_raw').val(), map=parseConfig(raw);
    $j.each(fields,function(k,id){
        var v=$j.trim($j('#f_'+id).val());
        if(v===(map[k.toLowerCase()]||''))return;
        var pattern=new RegExp('^[ \\t]*'+k+'[ \\t]*=.*$','im');
        if(pattern.test(raw)) raw=raw.replace(pattern,function(){return v?k+' = '+v:'';});
        else if(v) {
            var section=/^(Address|MTU|DNS|PrivateKey)$/.test(k)?'Interface':'Peer';
            raw=raw.replace(new RegExp('^\\['+section+'\\].*$','m'),function(line){return line+'\n'+k+' = '+v;});
        }
    });
    $j('#wg_conf_raw').val(raw);
}
function switchTab(mode){
    if(rawMode===(mode==='raw'))return;
    if(rawMode)fillForm($j('#wg_conf_raw').val());else syncForm();
    rawMode=mode==='raw';
    $j('#tab_form').toggle(!rawMode); $j('#tab_raw').toggle(rawMode);
    $j('#btn_tab_form').toggleClass('btn-info',!rawMode); $j('#btn_tab_raw').toggleClass('btn-info',rawMode);
}
function message(s,type){
    $j('#op_msg').text(s).css('color',type==='error'?'#b91c1c':type==='warn'?'#9a5800':'#127245');
}
function lock(on){
    $j('.wg-btn-bar button,#save,#tab_form input,#wg_conf_raw,#btn_tab_form,#btn_tab_raw').prop('disabled',on||!login_safe()||!last);
    if(!on&&last)$j('#fw').prop('disabled',!login_safe()||last.status!=='online');
}
function render(d,reload){
    var raw=decode(d.config), map=parseConfig(raw), text=decode(d.note);
    var labels={waiting:'等待握手 · 重试中',online:'已握手 · 路由生效',handshake:'已握手 · 路由未启用',
        stopped:'已停止',retry:'等待重试',stale:'握手超时 · 重试中'};
    var age=d.hs?Math.max(0,d.now-d.hs):0;
    $j('#st_badge').text(labels[d.status]||'未知状态').attr('class','wg-badge wg-badge-'+(d.status==='online'?'up':d.status==='stopped'?'down':'warn'));
    $j('#st_ep').text(map.endpoint||'—');
    $j('#st_addr').text('地址 '+(map.address||'—')+'  ·  MTU '+(map.mtu||'1380'));
    $j('#st_hs').text(d.hs?'最近握手 '+age+' 秒前':'尚无握手记录');
    $j('#st_wan').text('WAN  '+($j.trim(decode(d.wan))||'未就绪')+'   ·   当前 DNS  '+($j.trim(decode(d.dns)).replace(/\s+/g,', ')||'—'));
    if(d.status==='waiting'){
        text='正在重试握手，流量仍走原网络。';
        if(/:53$/.test(map.endpoint||''))text+='请检查上级网络是否接管 UDP 53。';
    }
    $j('#hint').text(text).toggleClass('connected',d.status==='online');
    $j('#btn_autostart').text(d.auto?'自启已开 · 点击关闭':'自启已关 · 点击开启');
    var dt=last?d.now-last.now:0;
    if(!last||dt!==0){
        var down=dt>0?Math.max(0,(d.rx-last.rx)/dt):0, up=dt>0?Math.max(0,(d.tx-last.tx)/dt):0;
        $j('#st_speed').text('↓ '+bytes(down)+'/s   ↑ '+bytes(up)+'/s');
    }
    $j('#st_total').text('累计接收 '+bytes(d.rx)+'  ·  发送 '+bytes(d.tx));
    $j('#wg_logs').val(decode(d.logs));
    if(reload||!last){$j('#wg_conf_raw').val(raw);fillForm(raw);}
    if(!last||last.now!==d.now)window.wgUpdated=Date.now();
    if(Date.now()-window.wgUpdated>25000)$j('#st_badge').text('状态更新超时').attr('class','wg-badge wg-badge-warn');
    last=d;
    if(!pending)lock(false);
    if(!login_safe())message('请通过可信局域网登录后操作。','error');
}
function refreshStatus(){
    if(inFlight)return;
    inFlight=true;
    $j.ajax({url:location.pathname,cache:false,dataType:'text',timeout:6500}).done(function(s){
        try{
            var m=s.match(/id="wg-state">(\{[^<]*?\})\s*<\/script>/);
            var d=JSON.parse(m[1]), result=$j.trim(decode(d.result)).split(' ');
            var done=pending && result[0]===pending.id && result[2]===pending.act;
            render(d,done&&result[1]==='0'&&pending.act==='save');
            if(done){
                var ok=result[1]==='0', t=pending.tip, act=pending.act;
                if(ok)finish((act==='ping'?'隧道 Ping 成功，详情见日志':'已'+t)+(d.status==='waiting'?'，等待握手':''),d.status==='waiting'?'warn':'ok');
                else finish(act==='ping'?'wg0 未收到 Ping 回复，请查看日志':t+'失败。'+$j.trim(decode(d.note)),'error');
            }
        }catch(e){$j('#st_badge').text('读取状态失败');}
    }).fail(function(){$j('#st_badge').text('管理页连接失败');}).always(function(){
        inFlight=false;
        if(pending&&pending.sent){
            if(Date.now()-pending.sent>240000)finish('未收到操作回执，请刷新核对。','error');
            else setTimeout(refreshStatus,900);
        }
    });
}
function finish(s,type){pending=null;lock(false);message(s,type);}
function send(cmd,expect,next){
    function failed(){finish('路由器未确认命令，操作结果未知，请刷新核对。','error');}
    if((scriptPath+cmd).length>127){failed();return;}
    $j.ajax({url:'/apply.cgi',type:'POST',dataType:'text',timeout:8000,data:{
        action_mode:' SystemCmd ',current_page:'console_response.asp',next_page:'console_response.asp',SystemCmd:scriptPath+cmd
    }}).done(function(){
        $j.ajax({url:'/console_response.asp',dataType:'text',timeout:10000,cache:false}).done(function(s){
            if($j.trim(s)===expect)next();else failed();
        }).fail(failed);
    }).fail(failed);
}
function doAction(act,tip,upload){
    if(pending||!last||!login_safe())return;
    var id=('0000000000'+Math.floor(Math.random()*1099511627776).toString(16)).slice(-10), pos=0;
    pending={id:id,act:act,tip:tip};lock(true);
    message('正在执行'+tip+'…'+(/^(save|enable|disable)$/.test(act)?' 写入闪存可能需要几分钟，请勿断电。':''),'warn');
    function step(){
        if(upload&&pos<upload.length){
            var chunk=upload.substr(pos,60);
            send('part '+id+' '+pos+' '+chunk,'WGOK-'+id+'-'+pos,function(){pos+=chunk.length;step();});
        }else{
            send('rpc '+id+' '+act+(upload?' '+upload.length:''),'WGOK-'+id,function(){
                pending.sent=Date.now();setTimeout(refreshStatus,450);
            });
        }
    }
    step();
}
function saveAndReloadConf(){
    if(!rawMode)syncForm();
    var raw=$j.trim($j('#wg_conf_raw').val()).replace(/\r/g,'')+'\n';
    if(!/^\[Interface\]/.test(raw)||(raw.match(/^\[Peer\]/gm)||[]).length!==1){
        message('请填写一个 [Interface] 和一个 [Peer]。','error');return;
    }
    var encoded=btoa(unescape(encodeURIComponent(raw)));
    if(encoded.length>10924){message('配置文件最大为 8 KB。','error');return;}
    doAction('save','保存并应用配置',encoded);
}
function toggleAutostart(){doAction(last.auto?'disable':'enable',last.auto?'关闭开机自启':'开启开机自启');}
function testPing(){doAction('ping','隧道 Ping');}
</script>
</head>

<body onload="initial();" onunload="toggleAutoRefresh(false);">
<div class="wrapper">
    <div class="container-fluid" style="padding-right: 0px">
        <div class="row-fluid">
            <div class="span3"><center><div id="logo"></div></center></div>
            <div class="span9"><div id="TopBanner"></div></div>
        </div>
    </div>

    <div id="Loading" class="popup_bg"></div>
    <iframe name="hidden_frame" id="hidden_frame" src="" width="0" height="0" frameborder="0"></iframe>

    <div class="container-fluid">
        <div class="row-fluid">
            <div class="span3">
                <div class="well sidebar-nav side_nav" style="padding: 0px;">
                    <ul id="mainMenu" class="clearfix"></ul>
                    <ul class="clearfix">
                        <li>
                            <div id="subMenu" class="accordion"></div>
                        </li>
                    </ul>
                </div>
            </div>

            <div class="span9">
                <div class="row-fluid">
                    <div class="span12">
                        <div id="tabMenu"></div><div class="box well grad_colour_dark_blue">
                            <h2 class="box_head round_top">WireGuard <small style="color:#d6e8ff;font-size:11px">CLIENT　/　1.0</small></h2>
                            <div class="round_bottom" style="padding: 12px;">

                                <!-- 实时状态卡片 -->
                                <div class="wg-cards">
                                    <div class="wg-card">
                                        <div class="wg-card-title">隧道状态</div>
                                        <div class="wg-card-val"><span id="st_badge" class="wg-badge wg-badge-warn">检测中...</span></div>
                                        <div class="wg-card-sub" id="st_addr">内网 IP: - | MTU: -</div>
                                    </div>
                                    <div class="wg-card">
                                        <div class="wg-card-title">远端节点 (Endpoint)</div>
                                        <div class="wg-card-val" id="st_ep">-</div>
                                        <div class="wg-card-sub" id="st_hs">最新握手: -</div>
                                    </div>
                                    <div class="wg-card">
                                        <div class="wg-card-title">实时速率 & 累计流量</div>
                                        <div class="wg-card-val" id="st_speed" style="color:#0284c7;">↓ 0 B/s   ↑ 0 B/s</div>
                                        <div class="wg-card-sub" id="st_total">累计接收: 0 B | 累计发送: 0 B</div>
                                    </div>
                                </div>
                                <div style="font-size:12px; color:#475569; margin-bottom:8px;" id="st_wan">上级 WAN: - | DNS: -</div>

                                <div id="hint" role="status">正在读取状态…</div>
                                <div class="wg-btn-bar">
                                    <button type="button" class="btn btn-success" onclick="doAction('start', '启动 WireGuard')">▶ 启动</button>
                                    <button type="button" class="btn btn-danger" onclick="doAction('stop', '停止 WireGuard')">■ 停止</button>
                                    <button type="button" class="btn btn-primary" onclick="doAction('restart', '重启 WireGuard')">↻ 重启隧道</button>
                                    <button type="button" class="btn btn-info" onclick="doAction('reload', '重新加载')">⚡ 重新加载</button>
                                    <button type="button" class="btn" id="fw" onclick="doAction('firewall', '恢复隧道规则')">🛡 恢复隧道规则</button>
                                    <button type="button" class="btn" onclick="testPing()">🔍 隧道 Ping</button>
                                    <button type="button" id="btn_autostart" class="btn btn-small" onclick="toggleAutostart()">开机自启: 检测中</button>
                                    <label style="margin-left:auto; font-size:12px; display:inline-flex; align-items:center; gap:4px;">
                                        <input type="checkbox" checked onchange="toggleAutoRefresh(this.checked)"> 每 5 秒刷新
                                    </label>
                                </div>
                                <div id="op_msg" style="min-height:20px; font-weight:bold; font-size:13px; margin:6px 0;"></div>

                                <!-- 配置编辑器 -->
                                <table width="100%" align="center" cellpadding="4" cellspacing="0" class="table" style="margin-top:8px;">
                                    <tr>
                                        <th colspan="2" style="background-color: #E3E3E3;">
                                            <div style="display:flex; justify-content:space-between; align-items:center;">
                                                <span>WireGuard 节点配置 (wg0.conf)</span>
                                                <div>
                                                    <button type="button" id="btn_tab_form" class="btn btn-small btn-info" onclick="switchTab('form')">表单</button>
                                                    <button type="button" id="btn_tab_raw" class="btn btn-small" onclick="switchTab('raw')">配置文本</button>
                                                </div>
                                            </div>
                                        </th>
                                    </tr>
                                    <tbody id="tab_form">
                                        <tr>
                                            <th width="28%">远端服务器 (Endpoint)</th>
                                            <td><input type="text" id="f_endpoint" class="input wg-input" placeholder="地址或域名:端口"></td>
                                        </tr>
                                        <tr>
                                            <th>客户端内网 IP (Address)</th>
                                            <td><input type="text" id="f_address" class="input wg-input" placeholder="如 10.8.0.2/32"></td>
                                        </tr>
                                        <tr>
                                            <th>隧道 MTU（推荐 1380）</th>
                                            <td><input type="text" id="f_mtu" class="input wg-input" placeholder="1380"></td>
                                        </tr>
                                        <tr>
                                            <th>隧道 DNS（全局模式）</th>
                                            <td><input type="text" id="f_dns" class="input wg-input" placeholder="119.29.29.29, 114.114.114.114"></td>
                                        </tr>
                                        <tr>
                                            <th>客户端私钥 (PrivateKey)</th>
                                            <td><input type="password" autocomplete="new-password" id="f_privkey" class="input wg-input"></td>
                                        </tr>
                                        <tr>
                                            <th>服务端公钥 (PublicKey)</th>
                                            <td><input type="text" id="f_pubkey" class="input wg-input"></td>
                                        </tr>
                                        <tr>
                                            <th>预共享密钥（可选）</th>
                                            <td><input type="password" autocomplete="new-password" id="f_psk" class="input wg-input" placeholder="无则留空"></td>
                                        </tr>
                                        <tr>
                                            <th>路由网段 (AllowedIPs)</th>
                                            <td><input type="text" id="f_allowed" class="input wg-input" placeholder="0.0.0.0/0"></td>
                                        </tr>
                                        <tr>
                                            <th>保活间隔（秒）</th>
                                            <td><input type="text" id="f_keepalive" class="input wg-input" placeholder="15"></td>
                                        </tr>
                                    </tbody>
                                    <tbody id="tab_raw" style="display:none;">
                                        <tr>
                                            <td colspan="2">
                                                <div style="font-size:12px; color:#64748b; margin-bottom:4px;">可粘贴单节点 IPv4 配置。原有私钥、预共享密钥用 __KEEP__ 代替。</div>
                                                <textarea id="wg_conf_raw" class="wg-conf-box" spellcheck="false"></textarea>
                                            </td>
                                        </tr>
                                    </tbody>
                                    <tr>
                                        <td colspan="2" style="text-align:center;">
                                            <p style="color:#475569;margin:3px 6px 12px;line-height:1.65">支持单节点 IPv4 配置。保留密钥字段原值即可沿用已存密钥。<br>0.0.0.0/0 会在握手后接管 IPv4 外网流量。修改密钥请使用可信网络。</p>
                                            <button type="button" class="btn btn-primary" id="save" style="width:240px; font-weight:bold;" onclick="saveAndReloadConf()">保存并应用配置</button>
                                        </td>
                                    </tr>
                                </table>

                                <!-- 实时日志与状态输出 -->
                                <table width="100%" align="center" cellpadding="4" cellspacing="0" class="table">
                                    <tr>
                                        <th style="background-color: #E3E3E3;">
                                            <div style="display:flex; justify-content:space-between; align-items:center;">
                                                <span>实时运行日志与隧道详情</span>
                                                <button type="button" class="btn btn-mini" onclick="refreshStatus(false)">刷新日志</button>
                                            </div>
                                        </th>
                                    </tr>
                                    <tr>
                                        <td>
                                            <textarea id="wg_logs" class="wg-log-box" readonly="readonly"></textarea>
                                        </td>
                                    </tr>
                                </table>

                            </div>
                        </div>
                    </div>
                </div>
            </div>
        </div>
    </div>
    <script type="application/json" id="wg-state"><% nvram_dump("wireguard/ui.txt",""); %></script>
    <div id="footer"></div>
</div>
</body>
</html>
