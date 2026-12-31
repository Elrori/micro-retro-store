-- MicroRetro DeskClock | three vector dials for a square display
local D,T,K=require("display"),require("time"),require("storage")
local S,W,B,sys=require("screen"),require("wifi"),require("battery"),require("system")
local ui=require("ui")
local themes={
 {"晨光",0xfff2dc,0xfffcf6,0x583622,0xe75c2d,0xfad7aa},
 {"海风",0xdff4f4,0xf9ffff,0x17475b,0x008477,0xaedddf},
 {"星夜",0x131e39,0x223256,0xffefcd,0xffb870,0x384a73}}
local skin,zone,epoch,origin,sync,now,info,power,editor,focus,dirty,errorText
local labels={"时区","年","月","日","时","分"}
local week={"日","一","二","三","四","五","六"}
local function read(k,default,min,max)
    local n=math.tointeger(tonumber(K.get(k,"")) or default)
    return n and n>=min and n<=max and n or default
end
local function write(k,v)
    if not K.set(k,tostring(v)) then errorText="保存失败" end
end
local function days(y,m)
    if m==2 then return y%4==0 and 29 or 28 end -- 2000 through 2099
    return (m==4 or m==6 or m==9 or m==11) and 30 or 31
end
local function seconds(f)
    local daysTotal=10957+f[4]-1
    for y=2000,f[2]-1 do daysTotal=daysTotal+337+days(y,2) end
    for m=1,f[3]-1 do daysTotal=daysTotal+days(f[2],m) end
    return ((daysTotal*24+f[5])*60+f[6]-f[1])*60
end
local function refresh()
    info=T.status()
    if epoch and info.last_sync and info.last_sync~=sync then epoch=nil end
    local t=epoch and epoch+(T.millis()-origin)//1000 or T.now()
    now=t and T.date(t,zone)
    power=B.percent()
    D.invalidate()
end
function on_start()
    skin=read("theme",1,1,3)
    zone=read("offset",480,-720,840)
    S.keep_on(true)
    sys.set_fps(10)
    refresh()
end
local stamp
function on_tick()
    local t=T.millis()//1000
    if stamp~=t then stamp=t;refresh() end
    return false
end
function on_exit() S.keep_on(false) end
function on_button(k,e)
    if editor and e=="long" and k=="a" then
        if not W.status().connected and W.has_saved() then W.connect() end
        return
    end
    if e~="click" then return end
    errorText=nil
    local dir=k=="left" and -1 or k=="right" and 1 or 0
    if not editor then
        if dir~=0 then skin=(skin-1+dir)%3+1;write("theme",skin)
        elseif k=="b" then sys.exit()
        elseif k=="a" then
            local c=now or T.date(read("editor_epoch",1767225600,946684800,4102444799),zone)
            editor={zone,math.min(2099,math.max(2000,c.year)),c.month,c.day,c.hour,c.min}
            focus,dirty=5,false
        end
    elseif dir~=0 then focus=(focus-1+dir)%6+1
    elseif k=="b" then editor=nil
    elseif k=="a" then
        zone=editor[1];write("offset",zone)
        if dirty then
            epoch,origin,sync=seconds(editor),T.millis(),T.status().last_sync
            write("editor_epoch",epoch)
        end
        if not errorText then editor=nil end
        refresh()
    elseif k=="up" or k=="down" then
        local f=editor
        local lo=({-720,2000,1,1,0,0})[focus]
        local hi=({840,2099,12,days(f[2],f[3]),23,59})[focus]
        local step=focus==1 and 15 or 1
        f[focus]=lo+(f[focus]-lo+(k=="up" and step or -step))%(hi-lo+step)
        f[4]=math.min(f[4],days(f[2],f[3]))
        dirty=dirty or focus~=1
    end
    D.invalidate()
end
local function text(x,y,s,c,size)
    size=size or "small"
    D.text(x-D.text_width(s,size)//2,y,s,c,size)
end
local function radial(t,a,b,width,c)
    local dx,dy=math.sin(t*math.pi/30),-math.cos(t*math.pi/30)
    D.line(120+a*dx,87+a*dy,120+b*dx,87+b*dy,width,c)
end
function on_render()
    local name,bg,face,ink,accent,shade=table.unpack(themes[skin])
    D.clear(bg)
    local state=epoch and "手动" or info.sync_state=="error" and "校时异常" or
        info.synced and (info.connected and "已校时" or "离线") or now and "系统时间" or "等待校时"
    if editor then
        ui.label(120,18,"时间设置",ink,"normal")
        for i,v in ipairs(editor) do
            local x,y=8+(i-1)%3*76,39+(i-1)//3*60
            D.round_rect(x,y,72,54,12,focus==i and accent or face)
            local c=focus==i and bg or ink
            ui.label(x+36,y+15,labels[i],c)
            ui.label(x+36,y+37,i==1 and string.format("%s%02d:%02d",v<0 and "-" or "+",math.abs(v)//60,math.abs(v)%60) or string.format("%02d",v),c)
        end
        ui.label(120,170,ui.fit(errorText or state.." · 手动时间仅本次有效",224),ink)
        text(120,181,"左右选择  上下调整",ink)
        text(120,201,"A 保存  B 返回",ink)
        text(120,220,"长按 A 连接已保存的网络",accent)
        return
    end
    text(32,7,name,accent)
    text(120,7,state,ink)
    text(207,7,power>=0 and power.."%" or "--",ink)
    D.circle(120,90,61,shade)
    D.circle(120,87,60,face)
    for j=0,59 do
        if j%5==0 then radial(j,47,54,3,j%15==0 and accent or ink)
        elseif skin~=2 then radial(j,53,54,1,shade) end
    end
    if skin==1 then
        D.circle(120,62,9,accent)
        for i=0,2 do D.round_rect(106+i*3,63+i*4,28-6*i,2,1,face) end
    elseif skin==2 then
        for j=0,2 do
            for i=0,15 do
                local function wave(n) return 99+j*5+2*math.sin(n*.6+j) end
                D.line(96+i*3,wave(i),99+i*3,wave(i+1),2,j==1 and accent or shade)
            end
        end
    else
        D.circle(120,62,11,accent);D.circle(125,58,10,face)
        for i=1,11 do D.circle(88+i*5,67+(i*13)%37,1,shade) end
    end
    if now then
        radial(now.hour*5+now.min/12,-4,27,5,ink)
        radial(now.min+now.sec/60,-6,42,3,ink)
        radial(now.sec,-10,46,1.5,accent)
        D.circle(120,87,4,accent)
    end
    text(120,151,now and string.format("%02d:%02d:%02d",now.hour,now.min,now.sec) or "--:--:--",ink,"large")
    text(120,184,now and string.format("%d月%d日  星期%s",now.month,now.day,week[now.wday%7+1]) or "请联网或手动设置",ink)
    text(120,201,errorText or (now and (now.hour<6 and "夜深了，早点休息" or now.hour<12 and "早安，新的一天" or now.hour<18 and "下午好，喝杯水" or "晚上好，放松一下") or "联网后自动校时"),accent)
    text(120,221,"左右换表盘  A 设置  B 退出",ink)
end
