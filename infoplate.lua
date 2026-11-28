addon.name='infoplate'
addon.author='Codex'
addon.version='0.10.1'
addon.desc='Display HP bars, monster levels, actions around the original nameplates.'

local bit=require('bit')
local Model=require('model')
local action_motion=require('action_motion')
local packets=require('packets')
local raster=require('raster')
local gradients=require('text_gradient')
local cursor_target=require('cursor_target')
local item_names=require('item_names')
local store=vana.settings.register({defaults=require('config')})
local c=store.data
Model.hp_appearance(c.hp,'mob')
local tracker=Model.new()
local plates,entities,ids={}, {}, {}
local next_walk,zone,character=0,nil,nil
local last_preview_index
local image_cache,style_key={},nil
local text_cache,text_serial,frame={},0,0
local revision=0
local ui=require('ui')
local clock=vana.time.clock
local function rgba(v,opacity)
    return string.format('#%02X%02X%02X%02X',math.floor(v[1]*255+.5),math.floor(v[2]*255+.5),
        math.floor(v[3]*255+.5),math.floor(v[4]*(opacity or 1)*255+.5))
end
local function destroy(p)
    for _,box in pairs(p.boxes) do box:destroy() end
end
local function clear()
    for _,p in pairs(plates) do destroy(p) end
    plates,entities,ids={},{},{}
    next_walk=0
    last_preview_index=nil
end
local function reset()
    clear(); tracker:reset(clock())
end
local function hp_style(h)
    return table.concat({h.width,h.height,h.border,tostring(h.rounded),tostring(h.gradient),
        tostring(h.border_gradient),rgba(h.color),rgba(h.background),rgba(h.border_color),
        tostring(h.horizontal_gradient),rgba(h.right_color or h.color)},':')
end
local function bar_file(hpp,kind)
    local group=kind=='mob' and 'monsters' or 'players'
    local key=group..':'..hpp
    if image_cache[key] then return image_cache[key] end
    local filename='cache/bar_'..group..'_'..revision..'_'..hpp..'.png'
    local ok,err=vana.settings.write(filename,raster.bar(Model.hp_appearance(c.hp,kind),hpp))
    if not ok then error('infoplate: '..tostring(err)) end
    local path=store:path():gsub('[^/\\]+$','')..filename
    image_cache[key]=path
    return path
end
local function remove_cache()
    for _,path in pairs(image_cache) do vana.fs.remove(path) end
    image_cache={}
    for _,entry in pairs(text_cache) do vana.fs.remove(entry.file) end
    text_cache={}
end
local function text_image(value,opt)
    local key=gradients.key(value,opt)
    local entry=text_cache[key]
    if not entry then
        local png,width,height=gradients.render(value,opt)
        text_serial=text_serial+1
        local filename='cache/text_'..revision..'_'..text_serial..'.png'
        local ok,err=vana.settings.write(filename,png)
        if not ok then error('infoplate: '..tostring(err)) end
        entry={file=store:path():gsub('[^/\\]+$','')..filename,width=width,height=height}
        text_cache[key]=entry
    end
    entry.used=frame
    return entry
end
local function trim_text_cache()
    local count=0
    for _ in pairs(text_cache) do count=count+1 end
    while count>128 do
        local oldest_key,oldest
        for key,entry in pairs(text_cache) do
            if entry.used<frame and (not oldest or entry.used<oldest.used) then oldest_key,oldest=key,entry end
        end
        if not oldest then break end
        vana.fs.remove(oldest.file);text_cache[oldest_key]=nil;count=count-1
    end
end
local function box(p,key,kind,look)
    p.box_kinds=p.box_kinds or {}
    local b=p.boxes[key]
    if b and p.box_kinds[key]~=kind then b:destroy();p.boxes[key]=nil;b=nil end
    if not b then
        b=vana.ui[kind](look); p.boxes[key]=b
        p.box_kinds[key]=kind
        -- HP/actions bypass scene depth (including other entities). Terrain
        -- occlusion is checked separately with vana.world.visible below.
        vana.world.attach(b,p.index,{side='above',over_ui=false,walls=key=='level'})
        -- Attached widgets ignore layer and retain their first attachment
        -- order. A newly created HP/level widget must go below the action,
        -- even when the action existed before that widget became enabled.
        local action=p.boxes.action
        if key~='action' and action then
            vana.world.detach(action)
            vana.world.attach(action,p.index,{side='above',over_ui=false,walls=false})
            -- The action's normal placement is updated later in this frame.
        end
    else b:set(look) end
    return b
end
local function placement(b,key,opt,scale,dx,dy)
    local side=opt.anchor=='left' and 'left' or (opt.anchor=='right' and 'right'
        or (opt.anchor=='below' and 'below' or 'above'))
    -- Native left/right placement puts the widget's right/left edge at the
    -- name's edge. Compensate so alignment remains independent of that edge.
    local pivot=side=='left' and b.width/2 or (side=='right' and -b.width/2 or 0)
    vana.world.update(b,{side=side,x=(opt.x+Model.align(b.width,opt.align)+pivot+(dx or 0))*scale,
        y=(opt.y+(dy or 0))*scale,scale=scale,distance=c.distance,walls=key=='level',over_ui=false})
    b:show()
end
local function text(p,key,value,opt,scale,opacity,dx,dy)
    if value=='' then return end
    if opt.gradient then
        local entry=text_image(value,opt)
        local b=box(p,key,'image',{file=entry.file,width=entry.width,height=entry.height,
            color=rgba({1,1,1,1},opacity)})
        placement(b,key,opt,scale,dx,dy)
        return
    end
    local b=box(p,key,'text',{text=value,font=opt.font,size=opt.size,color=rgba(opt.color,opacity),
        bold=opt.bold==true,italic=opt.italic==true,
        padding=0,background='#00000000',stroke=opt.stroke,stroke_color=rgba(opt.stroke_color,opacity)})
    placement(b,key,opt,scale,dx,dy)
end
local names={}
local function action_name(a)
    local lang=c.action.language
    if a.kind=='paralyzed' then return lang=='ja' and '（麻痺）' or '(Paralyzed)' end
    if a.kind=='ranged' then return lang=='ja' and '遠隔攻撃' or 'Ranged attack' end
    local key=lang..a.kind..a.id
    if names[key] then return names[key] end
    local table_name,index
    if a.kind=='spell' then table_name,index='spells.names',a.id
    elseif a.kind=='ability' then table_name,index='abilities.names',a.id+512
    elseif a.kind=='ws' or a.id<=240 then table_name,index='abilities.names',a.id
    else table_name,index='monsters.abilities',a.id-256 end
    local name
    if a.kind=='item' then
        name=item_names.name(a.id,lang)
    else
        local raw=vana.ashita.string(table_name,index,lang=='ja' and 1 or 2)
        name=raw and vana.encoding.from_shift_jis(raw:gsub('%z.*','')) or ''
    end
    if name:match('^%s*%.%s*$') then
        names[key]=''
        return ''
    end
    -- Missing item resources can become available later; do not cache a miss.
    if name=='' then
        name=('%s #%d'):format(a.kind,a.id)
        if a.kind=='item' then return name end
    end
    names[key]=name
    return name
end
local function context()
    local party=vana.game.party()
    local members={}
    if party then
        for _,m in ipairs(party.members) do if m.active then members[m.id]=true end end
    end
    local me=party and party.members[1]
    return me and me.active and me.id or 0,members
end
local function entity_by_id(id)
    local index=ids[id]
    local e=index and vana.game.entity(index)
    if e and e.id==id then return e end
    for slot=1,vana.game.entity_count()-1 do
        e=vana.game.entity(slot)
        if e and e.id==id then return e end
    end
end
local function eligible(e,me,members)
    return e and e.id~=0 and e.name~='' and e.valid_target and (e.distance or math.huge)<=c.range*c.range
        and (Model.kind(e,me,members) or 'npc')
end
local function walk(now,me,members,preview_index)
    if preview_index~=last_preview_index then next_walk=0; last_preview_index=preview_index end
    if now<next_walk then return end
    next_walk=now+.25
    local seen={}
    ids={}
    for i=1,vana.game.entity_count()-1 do
        local e=vana.game.entity(i)
        local kind=eligible(e,me,members)
        if kind and (kind~='npc' or preview_index==i) then
            seen[i]=true; entities[i]=e; ids[e.id]=i
            if plates[i] and plates[i].id~=e.id then
                tracker.combat[plates[i].id]=nil; destroy(plates[i]); plates[i]=nil
            end
        end
    end
    for i,p in pairs(plates) do if not seen[i] then
        tracker.combat[p.id]=nil; destroy(p); plates[i]=nil
    end end
    for i in pairs(entities) do if not seen[i] then entities[i]=nil end end
end
local function scan_mob(e)
    return e and e.id~=0 and e.name~='' and e.valid_target and bit.band(e.spawn_flags,0x10)~=0
        and (e.distance or math.huge)<=c.range*c.range
end
local function scan_targets()
    local targets={}
    for index=1,vana.game.entity_count()-1 do
        local e=vana.game.entity(index)
        if scan_mob(e) then targets[index]=e.id end
    end
    return targets
end
local function scan(manual)
    local now=clock()
    if not c.level.enabled or (not manual and not c.scan) or vana.game.zoning() or not vana.game.character() then return end
    local party=vana.game.party(); local me=party and party.members[1]
    local e=me and me.active and vana.game.entity(me.target_index)
    if not e or e.id==0 or e.id~=me.id or e.status==4 or not tracker:scan_allowed(now) then return end
    -- Poll the native history as well: covers other addons loaded after us.
    local _,at=vana.packets.last(false,0x0F4)
    if at then tracker.last_scan=math.max(tracker.last_scan,at) end
    if not tracker:scan_allowed(now) then return end
    if not manual then
        local needed=false
        for index in pairs(entities) do
            local mob=vana.game.entity(index)
            if scan_mob(mob) and tracker:needs_scan(mob) then needed=true; break end
        end
        if not needed then return end
    end
    tracker.last_scan=now
    tracker.scan_pending=scan_targets()
    vana.packets.inject(false,0x0F4,'\0\0\0\0\1\0\0\0')
end
vana.on('packet_out',function(e)
    if e.id==0x0F4 and not e.blocked then
        tracker.last_scan=clock()
        tracker.scan_pending=scan_targets()
    end
end)
vana.on('packet_in',function(e)
    if e.blocked then return end
    local now=clock()
    local data=type(e.data_modified)=='string' and #e.data_modified>=4 and e.data_modified or e.data
    -- Chat filters can zero action messages in data_modified. Combat state
    -- must reflect the server result, independently of battle-log formatting.
    local combat_data=type(e.data)=='string' and e.data or data
    if e.id==0x00A or e.id==0x00B then reset(); return end
    if vana.game.zoning() then return end
    -- NPC-update mask bit 5 removes a mob from the client (death/despawn or
    -- leaving visibility range). Animation "kesu" is not sent for every removal.
    if e.id==0x00E and #combat_data>=11 and bit.band(combat_data:byte(11),0x20)~=0 then
        local id,index=packets.uint(combat_data,4,4),packets.uint(combat_data,8,2)
        if id~=0 and index>0 and index<vana.game.entity_count() then tracker:forget_entity(id,index) end
    elseif e.id==0x028 then
        local a=packets.decode(data)
        local server_action=combat_data==data and a or packets.decode(combat_data)
        if a or server_action then
            a=a or server_action
            local me,party=context()
            local actor=entity_by_id(a.actor)
            -- Party membership includes trusts; only the PC spawn flag selects
            -- player WS resources. Resolve uncached actors before classifying.
            tracker:track(a,actor and bit.band(actor.spawn_flags,1)~=0,now,c.action)
            if server_action and tracker:track_combat(server_action,me,party,entity_by_id,now) then next_walk=0 end
        end
    elseif e.id==0x029 and #data>=28 then
        local id=packets.uint(data,4,4)
        local msg=packets.uint(data,24,2)%32768
        local me,party=context()
        local server_actor=packets.uint(combat_data,4,4)
        local server_msg=packets.uint(combat_data,24,2)
        local target,effect=packets.uint(combat_data,8,4),packets.uint(combat_data,12,4)
        local marked=false
        if server_msg then
            server_msg=server_msg%32768
            marked=tracker:track_combat_message(server_actor,target,server_msg,effect,me,party,entity_by_id,now)
        end
        if marked then next_walk=0 end
        -- The action-message interruption family (spell/item unable to finish).
        if msg==29 or msg==84 then
            tracker:paralyzed(id,now,c.action)
        elseif msg==16 or msg==62 then
            local a=tracker.actions[id]
            if a then a.started=false; a.expires=now+c.action.hold end
        end
    elseif e.id==0x0F4 and #data>=8 then
        local index,level=packets.uint(data,4,2),data:byte(7)
        if index>0 and index<vana.game.entity_count() and level>0 then
            local entity=vana.game.entity(index)
            tracker.levels[index]={level=level,id=entity and entity.id~=0 and entity.id or nil}
            tracker.unknown[index]=nil
        elseif index>0 and index<vana.game.entity_count() and level==0 then
            local entity=vana.game.entity(index)
            if scan_mob(entity) then tracker.unknown[index]=entity.id end
        end
    elseif e.id==0x0F6 and #data>=8 then
        local mark=packets.uint(data,4,4)
        if mark==1 and not tracker.scan_pending then tracker.scan_pending=scan_targets()
        elseif mark==2 then tracker:scan_finished(vana.game.entity) end
    elseif e.id==0x038 and #combat_data>=20 and combat_data:sub(13,16)=='kesu' then
        local id,index=packets.uint(combat_data,4,4),packets.uint(combat_data,16,2)
        if id~=0 and index>0 and index<vana.game.entity_count() then tracker:forget_entity(id,index) end
    end
end)
vana.on('present',function()
    frame=frame+1
    gradients.normalize(c.level); gradients.normalize(c.action)
    ui.draw(c,store,tracker,function() scan(true) end)
    local now=clock()
    local who=vana.game.character()
    if not who or vana.game.zoning() then
        if next(plates) then clear() end
        return
    end
    local _,current_zone=vana.game.self()
    if character~=who.id or zone~=current_zone then
        reset(); character=who.id; zone=current_zone
    end
    local new_style=hp_style(c.hp)..'|'..hp_style(Model.hp_appearance(c.hp,'mob'))
    if new_style~=style_key then
        clear(); remove_cache(); revision=revision+1; style_key=new_style
    end
    tracker:cleanup(now)
    local me,members=context()
    local preview_index
    if ui.is_open() and c.action.enabled and c.action.preview~=false then
        preview_index=cursor_target.read()
    end
    walk(now,me,members,preview_index)
    for index,cached in pairs(entities) do
        local e=vana.game.entity(index)
        local kind=eligible(e,me,members)
        local p=plates[index]
        if not kind or e.id~=cached.id then
            tracker.combat[cached.id]=nil
            if p then destroy(p); plates[index]=nil end
            entities[index]=nil
        else
            if not p then p={index=index,id=e.id,boxes={}}; plates[index]=p end
            for _,b in pairs(p.boxes) do b:hide() end
            local scale=c.scale
            -- Native attachment distance scaling follows the name itself,
            -- including VanaCore's nameplates.distance setting.
            local hp_mode=Model.hp_mode(c.hp[kind])
            local in_combat=tracker:in_combat(e,now)
            local show_hp=c.hp.enabled and (hp_mode=='always' or (hp_mode=='combat' and in_combat))
            -- The zone collision excludes PCs and monsters. Share one query
            -- between HP/actions per entity/frame; unknown visibility stays
            -- hidden rather than leaking through terrain before collision loads.
            local terrain_clear
            if show_hp then terrain_clear=vana.world.visible(e.x,e.y,e.z)==true end
            if show_hp and terrain_clear then
                local hpp=math.max(0,math.min(100,math.floor(e.hpp or 0)))
                local h=Model.hp_appearance(c.hp,kind)
                local b=box(p,'hp','image',{file=bar_file(hpp,kind),width=h.width,height=h.height})
                placement(b,'hp',c.hp,scale)
            end
            local level=kind=='mob' and tracker:level(index,e.id)
            if c.level.enabled and level then text(p,'level',Model.level_text(level,c.level.format),c.level,scale) end
            local a=tracker.actions[e.id]
            local value
            if index==preview_index then
                -- Render-only override: never inject a packet or alter live action history.
                value=action_name({kind='monster',id=1099})
            elseif c.action.enabled and a and kind~='npc' then value=action_name(a) end
            if not c.action.enabled then
                p.action_motion=nil
            else
                local shown,opacity,dx,dy
                p.action_motion,shown,opacity,dx,dy=action_motion.update(p.action_motion,value,now,c.action)
                if shown then
                    if terrain_clear==nil then terrain_clear=vana.world.visible(e.x,e.y,e.z)==true end
                    if terrain_clear then text(p,'action',shown,c.action,scale,opacity,dx,dy) end
                end
            end
        end
    end
    scan(false)
    trim_text_cache()
end)
vana.on('command',function(e)
    local verb,command=e.command:lower():match('^/(%S+)%s*(.-)%s*$')
    if verb~='infoplate' then return end
    if command=='scan' then scan(true)
    elseif command=='clear' then tracker.levels={}; tracker.unknown={}; tracker.scan_pending=nil; tracker.actions={}
    elseif command=='reload' then store:reload()
    else ui.toggle() end
    return true
end)
vana.on('unload',function() clear(); remove_cache(); gradients.destroy(); store:save() end)
