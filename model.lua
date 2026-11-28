local bit=require('bit')
local messages=require('ability_messages')
local M={}; M.__index=M
-- Completed action categories and hostile outcomes from Windower's local
-- libs/actions.lua and res/action_messages.lua. Starts and execution errors
-- are deliberately excluded; healing/beneficial results do not qualify.
local completed={[1]=true,[2]=true,[3]=true,[4]=true,[5]=true,[6]=true,[14]=true,[15]=true}
local hostile={}
for _,id in ipairs({1,2,14,15,30,31,32,33,63,66,67,69,70,77,85,110,123,125,127,129,137,141,142,144,153,
    157,158,185,187,188,197,225,226,227,228,231,236,237,242,243,245,248,252,264,265,274,275,281,282,
    283,284,317,323,324,352,353,354,355,379,413,522,529,533,534,535,536,576,577,592,593,594,595,596,
    597,598,599,648,650,653,654,655,656,658,736,737,746,747,748,749,750,751,752,753,757,792,802,803}) do hostile[id]=true end
-- Non-damaging spell results can also arrive as standalone 0x029 messages.
-- IDs/effects follow local res/action_messages.lua and res/buffs.lua.
local debuff_messages={}
for _,id in ipairs({75,82,83,85,236,237,283,284,329,330,331,332,333,334,335,341,342,
    533,534,653,654,655,656,659}) do debuff_messages[id]=true end
local function debuff_result(message,effect)
    if debuff_messages[message] then return true end
    -- Generic effect messages are shared with buffs. Only known negative
    -- statuses qualify here; Haste/Protect etc. must not start a bridge.
    if message~=203 and message~=205 and message~=230 then return false end
    return type(effect)=='number' and ((effect>=2 and effect<=23) or (effect>=28 and effect<=31)
        or (effect>=128 and effect<=142) or (effect>=144 and effect<=149) or effect==156)
end
function M.new() return setmetatable({actions={},levels={},unknown={},combat={},last_scan=-math.huge,ready=0},M) end
function M:reset(now)
    self.actions={}; self.levels={}; self.unknown={}; self.scan_pending=nil; self.combat={}; self.ready=now+10
    -- Preserve the cooldown across zoning and manual resets.
end
function M.kind(e,me,party)
    if e.id==me then return 'self' end
    if bit.band(e.spawn_flags,1)~=0 then return 'pc' end
    if bit.band(e.spawn_flags,0x10)~=0 then return 'mob' end
    -- Trusts are NPC party members; ordinary NPCs never receive information.
    if bit.band(e.spawn_flags,2)~=0 and party[e.id] then return 'trust' end
end
function M.hp_mode(value)
    -- Keep settings saved before the three-way selector compatible.
    if value==true then return 'always' end
    if value=='always' or value=='combat' then return value end
    return 'never'
end
local appearance_keys={'width','height','rounded','color','background','border','border_color',
    'gradient','border_gradient','horizontal_gradient','right_color'}
function M.hp_appearance(hp,kind)
    if kind~='mob' then return hp end
    -- Keep the existing flat appearance for players/trusts. Initialize the
    -- monster appearance from the user's saved values, not factory defaults.
    hp.monster_appearance=hp.monster_appearance or {}
    local style=hp.monster_appearance
    for _,key in ipairs(appearance_keys) do
        if style[key]==nil then
            local value=hp[key]
            if type(value)=='table' then
                local color={}; for i,v in ipairs(value) do color[i]=v end; value=color
            end
            style[key]=value
        end
    end
    return style
end
function M:track_combat(a,me,party,entity,now)
    if me==0 then return false end
    if a.actor~=me then return false end
    if not completed[a.category] then return false end
    local changed=false
    for _,target in ipairs(a.targets) do
        local hit_hostile=false
        for _,hit in ipairs(target.actions) do
            -- Provoke's successful result uses the generic "uses ability" message.
            if hostile[hit.message] or (a.category==4 and debuff_result(hit.message,hit.param))
                or (a.category==6 and a.param==35 and hit.message==100) then
                hit_hostile=true; break
            end
        end
        if hit_hostile then
            if self:mark_combat(a.actor,target.id,me,party,entity,now) then changed=true end
        end
    end
    return changed
end
function M:mark_combat(actor,target,me,party,entity,now)
    if me==0 then return false end
    if actor~=me then return false end
    if party[target] then return false end
    local e=entity(target)
    if not e or e.id~=target then return false end
    if bit.band(e.spawn_flags,0x10)==0 then return false end
    self.combat[e.id]={index=e.index,expires=now+5}
    return true
end
function M:track_combat_message(actor,target,message,effect,me,party,entity,now)
    if not debuff_result(message,effect) then return false end
    return self:mark_combat(actor,target,me,party,entity,now)
end
function M:in_combat(e,now)
    local pending=self.combat[e.id]
    if pending and (pending.index~=e.index or now>=pending.expires or e.status~=0) then
        self.combat[e.id]=nil; pending=nil
    end
    return e.status~=0 or pending~=nil
end
function M:paralyzed(id,now,c)
    self.actions[id]={kind='paralyzed',id=0,started=false,expires=now+c.hold}
end
function M:track(a,pc,now,c)
    -- Action messages 29/84 say the actor is paralyzed, not that the target
    -- received paralysis. Their param fields are not usable action IDs.
    for _,target in ipairs(a.targets) do
        for _,hit in ipairs(target.actions) do
            if hit.message==29 or hit.message==84 then
                self:paralyzed(a.actor,now,c)
                return
            end
        end
    end
    local cat=a.category
    local first=a.targets[1] and a.targets[1].actions[1]
    local starts=cat==7 or cat==8 or cat==9 or cat==12
    local old=self.actions[a.actor]
    if starts and a.param==28787 then
        if old then old.started=false; old.expires=now+c.hold end
        return
    end
    if not first then return end
    local id=starts and first.param or a.param
    local kind
    if cat==4 or cat==8 then kind='spell'
    elseif cat==5 or cat==9 then kind='item'
    elseif cat==2 or cat==12 then kind='ranged'; id=0
    elseif cat==6 or cat==14 or cat==15 then kind='ability'
    elseif cat==7 or cat==3 or cat==11 or cat==13 then
        kind=messages[first.message] and 'ability' or (pc and 'ws' or 'monster')
    end
    if kind then self.actions[a.actor]={kind=kind,id=id,started=starts,expires=now+(starts and c.timeout or c.hold)} end
end
function M:cleanup(now)
    for id,a in pairs(self.actions) do if now>=a.expires then self.actions[id]=nil end end
    for id,pending in pairs(self.combat) do if now>=pending.expires then self.combat[id]=nil end end
end
function M:scan_allowed(now)
    return now>=self.ready and now-self.last_scan>=5
end
function M:needs_scan(e)
    return not self:level(e.index,e.id) and self.unknown[e.index]~=e.id
end
function M:scan_finished(entity)
    -- Only mark identities present when this request was sent. New arrivals
    -- and reused slots have not yet had a chance to appear in its results.
    for index,id in pairs(self.scan_pending or {}) do
        local e=entity(index)
        if e and e.id==id and not self:level(index,id) then self.unknown[index]=id end
    end
    self.scan_pending=nil
end
function M:forget_entity(id,index)
    self.actions[id]=nil; self.combat[id]=nil
    local level=self.levels[index]
    if level and (not level.id or level.id==id) then self.levels[index]=nil end
    if self.unknown[index]==id then self.unknown[index]=nil end
    if self.scan_pending and self.scan_pending[index]==id then self.scan_pending[index]=nil end
end
function M:level(index,id)
    local e=self.levels[index]
    return e and (not e.id or e.id==id) and e.level or nil
end
function M.level_text(n,format)
    return format=='99' and tostring(n) or (format=='Lv99' and 'Lv' or 'Lv ')..n
end
function M.align(width,align)
    return align=='left' and width/2 or (align=='right' and -width/2 or 0)
end
return M
