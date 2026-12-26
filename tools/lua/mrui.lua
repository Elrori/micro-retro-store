-- Shared 240 x 240 controls. Colours come from the same source as Home.
local d,sys=require("display"),require("system")
local themes=require("mrpalette")
local id,animate="apricot",true
if sys.theme then id,animate=sys.theme() end
local p=themes[1]
for _,entry in ipairs(themes) do if entry.id==id then p=entry;break end end
local M={id=p.id,name=p.name,animations=animate~=false,
    bg=p.deep,surface=p.ink,text=p.white,muted=p.grey,edge=p.rim,soft=p.soft,
    focus=p.mint,accent=p.accent,onFocus=p.ink,danger=p.coral,info=p.blue,
    gold=p.gold,positive=p.aqua,track=p.off}
local R=d.round_rect

-- Anchor by visible glyph bounds, including mixed Chinese and ASCII.
function M.label(x,y,s,c,size)
    size=size or "small"
    local m=d.text_metrics(s,size)
    d.text(x-m.ink_x-m.ink_w/2,y-m.ink_y-m.ink_h/2,s,c or M.text,size)
end
function M.fit(s,w,size)
    size=size or "small"
    if d.text_width(s,size)<=w then return s end
    local lo,hi=0,utf8.len(s) or 0
    while lo<hi do
        local mid=(lo+hi+1)//2
        local part=s:sub(1,utf8.offset(s,mid+1)-1).."…"
        if d.text_width(part,size)<=w then lo=mid else hi=mid-1 end
    end
    return s:sub(1,utf8.offset(s,lo+1)-1).."…"
end
function M.card(x,y,w,h)
    R(x,y+2,w,h,15,M.edge)
    R(x,y,w,h,15,M.surface)
end
function M.header(title,status,dot)
    d.clear(M.bg)
    d.text(13,6,title,M.text,"normal")
    if not status then return end
    local w=d.text_width(status,"small")+30
    R(229-w,6,w,23,11,M.soft)
    d.circle(240-w,17,3,dot or M.focus)
    M.label(234-w/2,17,status,M.focus)
end
function M.key(cx,cy,key,label)
    local w=math.max(20,d.text_width(key,"small")+8)
    local width=d.text_width(label,"small")
    local x=math.floor(cx-(w+4+width)/2)
    R(x,cy-8,w,19,6,M.edge)
    R(x,cy-9,w,18,6,M.focus)
    M.label(x+w/2,cy,key,M.onFocus)
    M.label(x+w+4+width/2,cy,label)
end
function M.footer(a,b,sel)
    R(9,205,222,29,14,M.surface)
    if a then M.key(sel and 42 or b and 65 or 120,219,"A",a) end
    if b then M.key(sel and 112 or a and 175 or 120,219,"B",b) end
    if sel then M.key(190,219,"SEL",sel) end
end
function M.progress(x,y,w,ratio)
    local n=math.floor(w*math.min(1,math.max(0,ratio))+.5)
    R(x,y,w,4,2,M.edge)
    if n>0 then R(x,y,math.max(4,n),4,2,M.focus) end
end
return M
