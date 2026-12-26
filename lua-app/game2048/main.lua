-- Fixed tile ranks, themed chrome • 240 x 240
local d,sys,kv=require("display"),require("system"),require("storage")
local grid=require("board")
local tiles,score,best,won,previous,dialog
local anim,age,waiting,saveIn,mask
local bonus,bonusAge=0,0
local SLIDE,END=110,245
local theme=require("mrui")
local ink,muted,paper=theme.text,theme.muted,theme.bg
local palette={0xfff8e9,0xffe099,0xffb563,0xfa864a,0xf56140,0xdf4146,
               0xf59c25,0xd47923,0x36a594,0x247c81,0x146462,0x61518a}
local xs,ys={},{}
local round=function(n) return math.floor(n+0.5) end
local function center(x,y,s,c,size)
    d.text(x-d.text_width(s,size)//2,y,s,c,size)
end

-- Commit one snapshot after the last move, never in the middle of a slide.
local function save()
    if not saveIn then return end
    local s=string.format("%d:%d:%d:",score,best,won and 1 or 0)
    for i=1,16 do s=s..string.char(65+tiles[i]) end
    if kv.set("round",s) then saveIn=nil else saveIn=5000 end
end
local function load()
    local s,b,w,board=kv.get("round",""):match("^(%d+):(%d+):([01]):([A-R]+)$")
    if not board or #board~=16 or #s>8 or #b>8 then return false end
    tiles=grid.empty()
    local count=0
    for i=1,16 do
        tiles[i]=board:byte(i)-65
        if tiles[i]>0 then count=count+1 end
    end
    if count<2 then return false end
    score,won=tonumber(s),w=="1"
    best=math.max(score,tonumber(b))
    return true
end
local function result()
    if not won then
        for i=1,16 do if tiles[i]>=11 then return "win" end end
    end
    if not grid.can_move(tiles) then return "over" end
end
local function fresh()
    bonus=0
    score,won,tiles=0,false,grid.empty()
    local first=grid.spawn(tiles)
    local second=grid.spawn(tiles)
    previous,waiting,dialog=nil,nil,nil
    anim,age,saveIn={new=second,first=first},SLIDE,1200
end
function on_start()
    sys.set_fps(60)
    mask=assert(asset("numbers"))
    local x0,y0=(d.width()-188)//2+4,(d.height()-240)//2+39
    for i=1,16 do
        xs[i]=x0+((i-1)%4)*46
        ys[i]=y0+((i-1)//4)*46
    end
    best=0
    if load() then dialog=result() else fresh() end
end
local function move(key)
    local nextBoard,paths,merged,gain=grid.move(tiles,key)
    if not nextBoard then return end
    previous={board=tiles,score=score,won=won}
    anim={old=tiles,paths=paths,merged=merged,new=grid.spawn(nextBoard),gain=gain}
    tiles,score=nextBoard,score+gain
    best=math.max(best,score)
    if gain>0 then bonus,bonusAge=gain,0 end
    age,saveIn=0,1200
end
local function undo()
    if not previous then return end
    tiles,score,won=previous.board,previous.score,previous.won
    previous,anim,waiting,dialog=nil,nil,nil,nil
    bonus,saveIn=0,1200
end
local directions={left=true,right=true,up=true,down=true}
function on_button(key,event)
    if event~="press" then return end
    d.invalidate()
    if dialog=="reset" then
        if key=="a" then fresh() elseif key=="b" then dialog=nil end
    elseif key=="b" then
        save()
        sys.home()
    elseif dialog=="win" then
        if key=="a" then won,saveIn=true,1200; dialog=result() end
    elseif dialog=="over" then
        if key=="a" then fresh() elseif key=="l" then undo() end
    elseif key=="a" then undo()
    elseif key=="start" then
        anim,waiting=nil,nil
        dialog=result() or "reset"
    elseif directions[key] then
        if anim then waiting=key else move(key) end
    end
end
local dialogAge=0
function on_tick(dt)
    if dialog and theme.animations and dialogAge<160 then
        dialogAge=math.min(160,dialogAge+dt)
        d.invalidate()
    elseif not dialog then dialogAge=0 end
    if saveIn then
        saveIn=saveIn-dt
        if saveIn<=0 then save() end
    end
    if bonus>0 then
        bonusAge=bonusAge+dt
        if bonusAge>=480 then bonus=0 end
        if not anim then return true end
    end
    if not anim then return false end
    age=age+dt
    -- A buffered direction can cut short the bounce, never the slide.
    if age>=END or (waiting and age>=SLIDE+50) then
        local nextKey=waiting
        anim,waiting=nil,nil
        dialog=result()
        if nextKey and not dialog then move(nextKey) end
    end
    return true
end
function on_exit() save() end

local function tile(x,y,v,pad)
    local size=42+pad*2
    if size<=0 then return end
    d.round_rect(x-pad,y-pad,size,size,math.min(7,size//2),palette[v] or 0x443958)
    if size>=30 then
        local c=v<=3 and 0x583c34 or 0xfffdf5
        d.image_tinted(mask,x,y+6,c,((v-1)%4)*42,((v-1)//4)*30,42,30)
    end
end
local function board()
    d.round_rect(26,37,188,188,13,theme.edge)
    d.round_rect(26,35,188,188,13,theme.track)
    for i=1,16 do
        if tiles[i]==0 or anim then d.round_rect(xs[i],ys[i],42,42,7,theme.edge) end
    end
    if anim and age<SLIDE then
        local t=age/SLIDE
        local u=t*t*(3-2*t)
        for i=1,16 do
            local j=anim.paths[i]
            if j then
                tile(round(xs[i]+(xs[j]-xs[i])*u),round(ys[i]+(ys[j]-ys[i])*u),anim.old[i],0)
            end
        end
        return
    end
    for i=1,16 do
        if tiles[i]>0 then
            local pad=0
            if anim then
                local t=(age-SLIDE)/(END-SLIDE)
                if i==anim.new or i==anim.first then
                    pad=round(-20*(1-t)^3+3*math.sin(t*math.pi))
                elseif anim.merged and anim.merged[i] then
                    pad=round(2*math.sin(t*math.pi))
                end
            end
            tile(xs[i],ys[i],tiles[i],pad)
        end
    end
end
local function header()
    d.round_rect(8,5,61,25,8,theme.focus)
    center(38,5,"2048",theme.onFocus,"normal")
    for k=1,2 do
        local cx=109+(k-1)*83
        local label=tostring(k==1 and score or best)
        d.round_rect(cx-36,5,76,25,8,theme.soft)
        if k==1 then
            for i=0,2 do d.round_rect(cx-29+i*4,19-i*3,3,5+i*3,1,theme.focus) end
        else
            for i=0,2 do d.circle(cx-30+i*6,14+(i%2==0 and 1 or -1),2,theme.gold) end
            d.round_rect(cx-30,16,13,7,2,theme.gold)
        end
        if k==2 or bonus==0 or bonusAge<SLIDE or dialog then
            center(cx+8,9,label,ink,"small")
        end
    end
end
function on_render()
    d.clear(paper)
    header()
    board()
    if bonus>0 and bonusAge>=SLIDE and not dialog then
        local t=(bonusAge-SLIDE)/(480-SLIDE)
        local s="+"..bonus
        local w=math.max(51,d.text_width(s,"small")+12)
        local x,y=117-w//2,round(26-19*(1-(1-t)^3))
        d.round_rect(x,y,w,19,8,theme.focus)
        center(117,y+1,s,theme.onFocus,"small")
    end
    if not dialog then center(120,224,"A 撤销   START 重开   B 返回",muted,"small") end
    if dialog then
        local title,hint="重新开始？","A 确认     B 取消"
        if dialog=="win" then title,hint="2048 !","A 继续挑战    B 返回"
        elseif dialog=="over" then
            title="游戏结束"
            hint=previous and "A 重开   L 撤销   B 返回" or "A 重开   B 返回"
        end
        local dy=theme.animations and round(15*(1-dialogAge/160)^3) or 0
        d.round_rect(20,87+dy,200,89,16,theme.edge)
        d.round_box(20,84+dy,200,89,16,paper,theme.focus,2)
        center(120,98+dy,title,ink,"large")
        center(120,141+dy,hint,muted,"small")
    end
end
