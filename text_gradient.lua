-- Independent text gradient settings and cached raster generation.
local M = {}
local glyphs
local function color(value, fallback)
    local out={}
    for i=1,4 do
        local v=type(value)=='table' and value[i]
        if type(v)~='number' or v~=v or v==math.huge or v==-math.huge then v=fallback[i] end
        out[i]=math.max(0,math.min(1,v))
    end
    return out
end
function M.normalize(t)
    t.gradient=t.gradient==true
    t.gradient_middle=t.gradient_middle==true
    t.gradient_end=color(t.gradient_end,t.color)
    t.gradient_middle_color=color(t.gradient_middle_color,t.color)
    if t.gradient_direction~='horizontal' and t.gradient_direction~='diagonal' then t.gradient_direction='vertical' end
    return t
end
local function argb(c)
    local function byte(i) return math.floor(c[i]*255+.5) end
    return byte(4)*0x1000000+byte(1)*0x10000+byte(2)*0x100+byte(3)
end
function M.key(value,t)
    return table.concat({value,t.font,t.size,tostring(t.bold),tostring(t.italic),t.stroke,
        argb(t.color),argb(t.stroke_color),argb(t.gradient_end),t.gradient_direction,
        t.gradient_middle and argb(t.gradient_middle_color) or 'none'},'\1')
end
function M.render(value,t)
    glyphs=glyphs or require('glyph_raster')
    local source,err=glyphs.create({font_family=t.font,text=value,font_height=t.size*2,
        font_flags=(t.bold and 1 or 0)+(t.italic and 2 or 0),font_color=0xFFFFFFFF})
    if not source then error(err or 'Cannot rasterize text') end
    local image=require('glyph_outline').image(source,t.stroke*2,argb(t.color),argb(t.stroke_color),
        argb(t.gradient_end),t.gradient_direction,t.gradient_middle and argb(t.gradient_middle_color) or nil)
    local png=require('raster').png(image.width,image.height,function(x,y)
        local offset=(y*image.width+x)*4
        return tonumber(image.pixels[offset+2]),tonumber(image.pixels[offset+1]),
            tonumber(image.pixels[offset]),tonumber(image.pixels[offset+3])
    end)
    return png,image.width/2,image.height/2
end
function M.destroy() if glyphs then glyphs.destroy() end end
return M
