local function element(y)
    return {enabled=true, x=0, y=y, align='center'}
end
local function text(y)
    local t=element(y)
    t.font='Yu Gothic'; t.size=14; t.color={1,1,1,1}; t.stroke=1; t.stroke_color={0,0,0,1}
    t.gradient=false; t.gradient_end={.5,.5,.5,1}; t.gradient_direction='vertical'
    t.gradient_middle=false; t.gradient_middle_color={1,1,1,1}
    return t
end
local hp=element(-4)
hp.anchor='center'
hp.appearance_target='players'
-- The monster appearance is initialized from saved HP appearance on load.
hp.self='always'; hp.pc='always'; hp.mob='always'; hp.trust='always'
hp.width=100; hp.height=8; hp.rounded=true
hp.color={0.25,0.85,0.35,1}; hp.background={0.04,0.04,0.06,0.8}
hp.horizontal_gradient=false; hp.right_color={0.6,1,0.35,1}
hp.border=1; hp.border_color={0.65,0.65,0.7,1}; hp.gradient=true; hp.border_gradient=true
local level=text(-17); level.format='Lv 99'; level.anchor='center'
level.bold=false; level.italic=false
local action=text(-34); action.language='ja'; action.hold=1.5; action.timeout=30; action.anchor='center'
action.bold=false; action.italic=false; action.preview=true
action.fade_in=0; action.fade_out=0; action.slide_direction='none'
action.slide_motion='linear'; action.slide_in_distance=24; action.slide_out_distance=24
return {language='ja', ui_scale=1, scale=1, distance=true,
    range=60, scan=false,
    hp=hp, level=level, action=action}
