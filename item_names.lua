-- Item names use IItem resources, not a string table named items.names.
-- Layout follows the shipped Ashita 4.30 SDK and loottracker's item reader.
local M = {}
local ffi
local function initialize()
    if ffi then return end
    local library = require('ffi')
    library.cdef[[
        typedef struct { uint16_t id; int8_t level; uint8_t unknown; } infoplate_mon_ability;
        typedef struct {
          uint32_t Id; uint16_t Flags,StackSize,Type,ResourceId,Targets,Level,Slots,Races;
          uint32_t Jobs; uint16_t SuperiorLevel,ShieldSize; uint8_t MaxCharges;
          uint16_t CastTime,CastDelay; uint32_t RecastDelay; uint16_t BaseItemId,ItemLevel,Damage,Delay,DPS;
          uint8_t Skill,JugSize; uint32_t WeaponUnknown; uint8_t Range,AreaRange,AreaShapeType,AreaCursorTargetType;
          uint16_t Element; uint32_t Storage,AttachmentFlags; uint16_t InstinctCost,MonstrosityId;
          char MonstrosityName[32]; uint8_t MonstrosityData[10]; infoplate_mon_ability MonstrosityAbilities[16];
          uint16_t PuppetSlotId; uint32_t PuppetElements; uint8_t SlipData[70];
          uint16_t UsableData0; uint32_t UsableData1,UsableData2,Article; const char* Name[3];
        } infoplate_item_names;
    ]]
    ffi = library
end
function M.name(id, language)
    local ok, name = pcall(function()
        initialize()
        local raw = vana.ashita.item(id)
        if raw == nil then return '' end
        local item = ffi.cast('infoplate_item_names*', raw)
        if item == nil or item.Id ~= id then return '' end
        local pointer = item.Name[language == 'ja' and 1 or 2]
        if pointer == nil then return '' end
        return vana.encoding.from_shift_jis(ffi.string(pointer):gsub('%z.*', ''))
    end)
    return ok and type(name) == 'string' and name or ''
end
return M
