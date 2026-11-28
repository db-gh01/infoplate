-- Bounded packet decoding. Offsets include the four-byte packet header.
-- Action fields match Ashita's unpack_be and the Windower packet field layout.
local M = {}
function M.uint(data, offset, bytes)
    if type(data) ~= 'string' or offset < 0 or offset + bytes > #data then return nil end
    local v = 0
    for i = bytes - 1, 0, -1 do v = v * 256 + data:byte(offset + i + 1) end
    return v
end
function M.action(size, read)
    local offset, valid = 40, true
    local function take(n)
        if not valid or offset + n > size * 8 then valid = false; return 0 end
        local v = read(offset, n); offset = offset + n; return v
    end
    local a = {actor = take(32), targets = {}}
    local count = take(6); take(4)
    a.category, a.param = take(4), take(16)
    take(16); take(32)
    if count == 0 then return nil end
    for _ = 1, count do
        local t = {id = take(32), actions = {}}
        local n = take(4)
        if n == 0 then return nil end
        for _ = 1, n do
            take(5); take(12); take(7); take(3)
            local hit = {param = take(17), message = take(10)}
            take(31)
            if take(1) == 1 then
                take(10); hit.additional = {param = take(17), message = take(10)}
            end
            if take(1) == 1 then
                take(10); hit.spikes = {param = take(14), message = take(10)}
            end
            t.actions[#t.actions + 1] = hit
        end
        a.targets[#a.targets + 1] = t
    end
    if valid and a.actor ~= 0 then return a end
end
-- Least-significant bit first, including fields crossing byte boundaries.
function M.decode(data)
    return M.action(#data,function(offset,count)
        local value=0
        for i=0,count-1 do
            local pos=offset+i
            value=value+math.floor(data:byte(math.floor(pos/8)+1)/2^(pos%8))%2*2^i
        end
        return value
    end)
end
return M
