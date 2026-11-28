-- Small RGBA PNG encoder (uncompressed DEFLATE). No GDI/D3D or external tools.
local bit=require('bit')
local M={}
local function be(n)
    return string.char(math.floor(n/16777216)%256,math.floor(n/65536)%256,math.floor(n/256)%256,n%256)
end
local crc_table={}
for n=0,255 do
    local c=n
    for _=1,8 do c=bit.bxor(bit.rshift(c,1),bit.band(c,1)==1 and 0xEDB88320 or 0) end
    crc_table[n]=c
end
local function crc(s)
    local c=-1
    for i=1,#s do c=bit.bxor(bit.rshift(c,8),crc_table[bit.band(bit.bxor(c,s:byte(i)),255)]) end
    return bit.bxor(c,-1)%4294967296
end
local function chunk(kind,data)
    return be(#data)..kind..data..be(crc(kind..data))
end
function M.png(w,h,pixel)
    local rows={}
    for y=0,h-1 do
        local row={'\0'}
        for x=0,w-1 do row[#row+1]=string.char(pixel(x,y)) end
        rows[#rows+1]=table.concat(row)
    end
    local raw=table.concat(rows)
    local a,b=1,0
    for i=1,#raw do a=(a+raw:byte(i))%65521; b=(b+a)%65521 end
    local z={'\120\1'}
    for pos=1,#raw,65535 do
        local s=raw:sub(pos,pos+65534); local n=#s; local inv=65535-n
        z[#z+1]=string.char(pos+n>#raw and 1 or 0,n%256,math.floor(n/256),inv%256,math.floor(inv/256))..s
    end
    z[#z+1]=be(b*65536+a)
    return '\137PNG\13\10\26\10'..chunk('IHDR',be(w)..be(h)..'\8\6\0\0\0')
        ..chunk('IDAT',table.concat(z))..chunk('IEND','')
end
local function inside(x,y,w,h,r)
    if w<=0 or h<=0 or x<0 or y<0 or x>=w or y>=h then return false end
    r=math.min(r,w/2,h/2)
    local dx=math.max(r-x,0,x-(w-r)); local dy=math.max(r-y,0,y-(h-r))
    return dx*dx+dy*dy<=r*r
end
function M.bar(c,hp)
    local w,h=math.floor(c.width),math.floor(c.height)
    local border=math.min(c.border,w/2,h/2)
    local r=c.rounded and h/2 or 0
    return M.png(w,h,function(x,y)
        local px,py=x+0.5,y+0.5
        if not inside(px,py,w,h,r) then return 0,0,0,0 end
        local inner=inside(px-border,py-border,w-2*border,h-2*border,math.max(0,r-border))
        local fill=inner and px-border<(w-2*border)*hp/100
        local color=not inner and c.border_color or (fill and c.color or c.background)
        local red,green,blue,alpha=color[1],color[2],color[3],color[4]
        if fill and c.horizontal_gradient then
            -- Keep colours tied to the full bar, rather than stretching the
            -- gradient over the remaining HP each time the fill changes.
            local t=math.max(0,math.min(1,(px-border-.5)/math.max(1,w-2*border-1)))
            local right=c.right_color or c.color
            red=red+(right[1]-red)*t; green=green+(right[2]-green)*t
            blue=blue+(right[3]-blue)*t; alpha=alpha+(right[4]-alpha)*t
        end
        local gradient
        if not inner then gradient=c.border_gradient else gradient=fill and c.gradient end
        -- A bright upper face and a dark lower face give the bar a bevel.
        local shade=gradient and (1.35-0.65*py/h) or 1
        return math.floor(math.min(1,red*shade)*255+0.5),math.floor(math.min(1,green*shade)*255+0.5),
            math.floor(math.min(1,blue*shade)*255+0.5),math.floor(alpha*255+0.5)
    end)
end
return M
