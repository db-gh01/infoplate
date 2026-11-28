-- Render-only animation state. The packet tracker keeps its original timing.
local M={}
local directions={none={0,0},up={0,-1},down={0,1},left={-1,0},right={1,0}}
local function duration(opt,key) return math.max(0,tonumber(opt[key]) or 0) end
local function distance(opt,key)
    local n=tonumber(opt[key])
    if not n or n~=n or n==math.huge or n==-math.huge then n=24 end
    return math.max(0,math.min(500,n))
end
function M.normalize(opt)
    opt.slide_motion=opt.slide_motion=='ease' and 'ease' or 'linear'
    opt.slide_in_distance=distance(opt,'slide_in_distance')
    opt.slide_out_distance=distance(opt,'slide_out_distance')
    return opt
end
local function sample(s,now)
    if not s then return 0,0,0,true end
    local t=s.duration>0 and math.max(0,math.min(1,(now-s.since)/s.duration)) or 1
    local travel=t
    if s.curve=='decelerate' then travel=t*(2-t)
    elseif s.curve=='accelerate' then travel=t*t end
    -- Opacity stays linear; only the position uses the velocity ramp.
    return s.alpha+(s.target_alpha-s.alpha)*t,
        s.x+(s.target_x-s.x)*travel,s.y+(s.target_y-s.y)*travel,t>=1
end
local function transition(value,phase,now,seconds,alpha,x,y,target_alpha,tx,ty,eased)
    return {value=value,phase=phase,since=now,duration=seconds,
        curve=eased and (phase=='in' and 'decelerate' or 'accelerate') or nil,
        alpha=alpha,x=x,y=y,target_alpha=target_alpha,target_x=tx,target_y=ty}
end

-- Returns state, displayed text, opacity, X/Y offset in unscaled UI pixels.
-- On replacement the previous label exits first; only the latest label enters.
function M.update(s,value,now,opt)
    if value=='' then value=nil end
    local enter,leave=duration(opt,'fade_in'),duration(opt,'fade_out')
    local direction=directions[opt.slide_direction] or directions.none
    local entry,exit=distance(opt,'slide_in_distance'),distance(opt,'slide_out_distance')
    local dx,dy=direction[1]*exit,direction[2]*exit
    local eased=opt.slide_motion=='ease'
    local alpha,x,y,done=sample(s,now)
    if s and done then
        if s.phase=='out' then s=nil
        else s.phase='hold' end
    end
    if s and value~=s.value then
        if leave==0 then s=nil
        elseif s.phase~='out' then
            s=transition(s.value,'out',now,leave,alpha,x,y,0,dx,dy,eased)
        end
    elseif s and s.phase=='out' then
        -- The same label returned before its exit completed: reverse smoothly.
        s=transition(s.value,'in',now,enter,alpha,x,y,1,0,0,eased)
    end
    if not s and value then
        s=transition(value,'in',now,enter,0,-direction[1]*entry,-direction[2]*entry,1,0,0,eased)
    end
    if not s then return nil,nil,0,0,0 end
    -- Setting a duration to zero also ends an already running transition.
    if (s.phase=='in' and enter==0) or (s.phase=='out' and leave==0) then s.duration=0 end
    alpha,x,y=sample(s,now)
    return s,s.value,alpha,x,y
end
return M
