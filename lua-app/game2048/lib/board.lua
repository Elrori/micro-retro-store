-- Cells store exponents. A move reads the old board without mutating it,
-- so both animation and undo can share that snapshot.
local M = {}
local axes = {
    left={1,4,1}, right={4,4,-1}, up={1,1,4}, down={13,1,-4}
}

function M.empty()
    return {0,0,0,0, 0,0,0,0, 0,0,0,0, 0,0,0,0}
end

function M.spawn(board)
    local free={}
    for i=1,16 do if board[i]==0 then free[#free+1]=i end end
    if #free==0 then return end
    local i=free[math.random(#free)]
    board[i]=math.random(10)==1 and 2 or 1
    return i
end

function M.can_move(b)
    for i=1,16 do
        if b[i]==0 or (i%4~=0 and b[i]==b[i+1]) or b[i]==b[i+4] then return true end
    end
    return false
end

function M.move(board,key)
    local axis=axes[key]
    if not axis then return end
    local out,paths,merged=M.empty(),{},{}
    local gain,changed=0,false
    for line=0,3 do
        local start=axis[1]+line*axis[2]
        local step=axis[3]
        local dst=start
        for col=0,3 do
            local src=start+col*step
            local v=board[src]
            if v>0 then
                local prev=dst-step
                if dst~=start and out[prev]==v and not merged[prev] then
                    out[prev]=v+1
                    merged[prev]=true
                    gain=gain+(1<<(v+1))
                    paths[src]=prev
                else
                    out[dst]=v
                    paths[src]=dst
                    dst=dst+step
                end
                changed=changed or paths[src]~=src
            end
        end
    end
    if changed then return out,paths,merged,gain end
end
return M
