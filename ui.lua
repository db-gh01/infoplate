local M={}
local ig=vana.imgui
local widgets=require('ui_widgets')
local select=require('ui_select').new(ig)
local action_motion=require('action_motion')
local Model=require('model')
local gradients=require('text_gradient')
local previous_scale,window_width,window_height=nil,1120,820
local open={false}
local page='general'
local font,loaded=false,false
function M.toggle()
    open[1]=not open[1]
    if not open[1] then select.close() end
end
function M.is_open() return open[1] end
local labels={
 text_colors={'色とグラデーション','Colors and gradient'},
 text_gradient={'グラデーションを使用','Enable gradient'},
 start_color={'開始色 / 透明度','Start color / opacity'},
 gradient_end={'終了色 / 透明度','End color / opacity'},
 gradient_middle={'中央色を使用・色と透明度','Use middle color / opacity'},
 gradient_direction={'グラデーションの方向','Gradient direction'},
 gradient_note={'中央色は任意で、オンの場合は50%の位置に適用します。オフにしても選んだ色は保持します。縁取りの色・透明度は独立しています。','The optional middle color is placed at 50%. Disabling it keeps your chosen color. Stroke color and opacity stay independent.'},
 appearance={'外観','Appearance'},placement={'表示位置','Position'},typography={'文字と縁取り','Text and stroke'},
 appearance_target={'外観を設定する対象','Appearance group'},
 visibility={'表示対象','Visibility'},scanning={'広域スキャン','Widescan'},timing={'表示時間','Timing'},
 camera={'表示倍率と距離縮尺','Size and distance scaling'},
 title={'Infoplate 設定','Infoplate settings'},
 slider_note={'ドラッグ、または右の数値を入力して調整します。','Drag the slider or edit the number.'},
 general={'共通設定','General'},hp={'HPバー','HP bar'},level={'レベル表示','Level display'},
 action={'実行中のアクション','Current action'},
 language={'設定画面の言語','Settings language'},ui_scale={'設定画面の表示倍率','Settings scale'},
 enabled={'表示する','Show'},scale={'情報の表示倍率','Overlay scale'},distance={'ネームプレートの距離縮尺に追従','Follow nameplate distance scaling'},
 range={'対象の最大距離（自PCから）','Maximum range from player'},
 x={'横位置（右が正）','Horizontal offset'},y={'縦位置（下が正）','Vertical offset'},align={'座標に対する配置','Alignment at offset'},
 anchor={'ネームプレートの基準位置','Nameplate anchor'},
 self={'自PC','Self'},pc={'他PC','Other players'},mob={'モンスター','Monsters'},trust={'フェイス','Trusts'},
 hp_status_note={'「戦闘中の場合のみ表示」は対象自身の status が0以外のときに表示します。モンスターは自PCの敵対行動の結果を受信した時点から最大5秒、status更新前も表示します。戦闘不能（2）も表示対象です。','Combat only uses the entity status != 0. Monsters also show for up to 5 seconds after receiving a hostile action result from your character, bridging delayed status updates. Defeated entities (status 2) are included.'},
 width={'幅','Width'},height={'高さ','Height'},rounded={'両端を丸くする','Rounded ends'},
 color={'色 / 透明度','Color / opacity'},background={'バー背景の色 / 透明度','Bar background / opacity'},
 border={'枠の太さ','Border thickness'},border_color={'枠の色 / 透明度','Border color / opacity'},
 gradient={'バーを立体的にする','Bevel gradient on fill'},border_gradient={'枠を立体的にする','Bevel gradient on border'},
 horizontal_gradient={'バーを左右にグラデーション','Horizontal gradient on fill'},
 right_color={'右端の色 / 透明度','Right edge color / opacity'},
 horizontal_note={'ONでは「色 / 透明度」を左端の色として、右端の色へ変化させます。色の位置はバー全幅を基準にし、HPが減っても伸縮しません。立体表示と併用できます。','When enabled, Color / opacity is the left edge and blends into the right edge color. Colors stay fixed across the full bar as HP changes. Can be combined with the bevel.'},
 font={'フォント名','Font family'},size={'フォントサイズ','Font size'},stroke={'文字の縁取りの太さ','Text stroke width'},
 bold={'ボールド','Bold'},italic={'イタリック','Italic'},preview={'設定画面を開いている間プレビュー','Preview while settings are open'},
 preview_note={'選択中のターゲットに技ID=1099の名前を表示します。サブターゲット選択中はそちらに表示します。表示言語・位置・文字設定を反映し、設定画面を閉じると終了します。','Shows ability ID 1099 on the selected target (subtarget while selecting one). Uses the action language, position and text style. Ends when settings close.'},
 stroke_color={'縁取りの色 / 透明度','Stroke color / opacity'},format={'表示書式','Level format'},
 scan={'広域スキャンを自動実行','Automatic widescan'},
 level_note={'レベルは広域スキャンの結果から取得します。手動または自動で広域スキャンを実行すると、取得できたレベルが表示されます。','Levels come from widescan results. Run a widescan manually or automatically to display the levels it returns.'},
 scan_now={'広域スキャンを要求','Request widescan'},action_language={'アクション名の言語','Action name language'},
 hold={'完了・中断後の表示時間（秒）','Hold after completion / interruption (seconds)'},
 timeout={'実行中の最大表示時間（秒）','Maximum action duration (seconds)'},
 fade_in={'フェードイン時間（秒）','Fade-in duration (seconds)'},
 fade_out={'フェードアウト時間（秒）','Fade-out duration (seconds)'},
 slide_direction={'スライド表示方向','Slide direction'},
 slide_motion={'移動パターン','Movement pattern'},
 slide_in_distance={'フェードインの移動距離（px）','Fade-in travel (px)'},
 slide_out_distance={'フェードアウトの移動距離（px）','Fade-out travel (px)'},
 animation_note={'0秒は即時切替です。指定したフェードイン距離だけ手前から設定位置へ移動し、フェードアウト時は設定位置から指定した距離だけ同じ方向へ移動します。距離0または方向「なし」はフェードのみです。移動距離には情報の表示倍率・距離縮尺が掛かります。フェードアウトは表示時間の終了後に開始します。','Zero seconds switches instantly. Slides by the entry distance toward the configured position, then by the exit distance in the same direction. Distance 0 or direction None uses fading only. Travel follows overlay and distance scaling. Fade-out begins after the display duration ends.'},
 motion_note={'「減速・停止・加速」はフェードイン中に減速して設定位置で停止し、フェードアウト中に加速します。透明度は従来どおり一定の割合で変化します。移動パターンと距離の変更は次のフェード開始時から適用します。','Decelerate / pause / accelerate slows to a stop at the configured position during fade-in, then accelerates during fade-out. Opacity still changes linearly. Pattern and travel changes apply from the next fade transition.'},
 edge_anchor_note={'上端中央は要素の下端、下端中央は要素の上端が名前の端に接します。左右端は縦中央揃えです。Yで隙間や高さを調整します。','Top centre places the element above the name; bottom centre places it below. Left/right edges align their vertical centres. Adjust Y for the gap or height.'},
 inline_note={'名前の左にLvを置く例：基準「左端」、配置「右寄せ」、X=-4、Y=0。名前の右にHPバーを置く例：基準「右端」、配置「左寄せ」、X=4、Y=0。','For a level left of the name: anchor Left edge, alignment Right, X=-4, Y=0. For an HP bar to the right: anchor Right edge, alignment Left, X=4, Y=0.'},
 below_note={'名前の下にHPバーを置く例：基準「下端中央」、配置「中央寄せ」、X=0、Y=2。距離による名前の高さの変化には自動で追従します。','For an HP bar below the name: anchor Bottom centre, alignment Centre, X=0, Y=2. The anchor follows changes in name height with distance.'},
 scan_note={'自動実行は以下のすべてを満たす場合のみ行います。\n1. 自動広域スキャンがON\n2. レベル表示がON\n3. ログインキャラクターと自PC情報を取得済み\n4. ゾーニング中ではなく自PCのstatusが4以外\n5. ログイン・キャラクター・エリア変更時のリセットから10秒以上\n6. 手動・他アドオンを含む前回の広域スキャン送出から5秒以上\n7. 対象の最大距離内にレベル未取得のモンスターが存在（スキャンしても不明だった個体は除外）\n手動要求にも5秒の間隔を適用します。','Automatic widescan requires ALL conditions:\n1. Automatic widescan is ON\n2. Level display is ON\n3. Logged-in character and own entity are available\n4. Not zoning; own status is not 4\n5. At least 10 seconds since login/character/zone reset\n6. At least 5 seconds since ANY widescan was sent, including manual scans and other addons\n7. An unscanned monster with no known level is within Maximum range (monsters whose scan returned no level are excluded)\nManual requests also share the 5-second cooldown.'},
 font_note={'Windows または VanaCore/fonts のフォント名を指定します。','Use a Windows or VanaCore/fonts font family name.'},
 walls_note={'HP・アクションはエンティティの前面に描画し、カメラと対象の間に壁・地面などの地形がある場合は表示全体を隠します。衝突判定のない装飾物は透過します。地形判定を取得できない間も非表示です（D3D11/12が必要）。レベルは従来の深度判定を使います。すべてゲームUIの後ろに描画します。','HP and actions draw in front of entities. Zone collision (walls and floors) between the camera and target hides the whole element; decorations without collision do not block it. Hidden while collision is unavailable (requires D3D11/12). Levels retain scene depth testing. All elements stay behind the game UI.'},
 scale_note={'ONではVanaCore本体の nameplates.distance に従い、全要素が名前と同じ比率で縮小します。OFFでは情報の表示倍率を距離によらず維持します。','When enabled, every element follows VanaCore nameplates.distance. When disabled, overlay scale stays constant at every distance.'},
}
local function copy(t)
    if type(t)~='table' then return t end
    local r={}; for k,v in pairs(t) do r[k]=copy(v) end; return r
end
function M.draw(c,store,tracker,scan)
    gradients.normalize(c.level); gradients.normalize(c.action)
    Model.hp_appearance(c.hp,'mob')
    action_motion.normalize(c.action)
    c.action.fade_in=c.action.fade_in or 0
    c.action.fade_out=c.action.fade_out or 0
    c.action.slide_direction=c.action.slide_direction or 'none'
    if not open[1] then select.close(); return end
    if not loaded then
        local windows=os.getenv('WINDIR') or 'C:\\Windows'
        font=ig.AddFontFromFileTTF(windows..'\\Fonts\\YuGothB.ttc',20)
        loaded=true
        return -- Fonts become usable between frames.
    end
    select.begin_frame()
    -- Keep language and geometry fixed during this frame; edits apply next frame.
    local s,language=c.ui_scale,c.language
    widgets.set_scale(s)
    local S,P=widgets.S,widgets.P
    local function L(k) return labels[k] and labels[k][language=='ja' and 1 or 2] or k end
    local dirty=false
    local function note(key)
        ig.PushStyleColor(0,widgets.rgba(P.dim)); ig.TextWrapped(L(key)); ig.PopStyleColor()
    end
    local function section(key)
        ig.Spacing()
        local x,y=ig.GetCursorScreenPos()
        local width=ig.GetContentRegionAvail()
        local tw=ig.CalcTextSize(L(key))
        local dl=ig.GetWindowDrawList()
        widgets.text(dl,x,y+S(4),P.teal,L(key))
        widgets.rect(dl,x+tw+S(18),y+S(16),math.max(1,width-tw-S(18)),S(1),P.line)
        ig.Dummy({width,S(38)})
    end
    -- All setting rows share one right edge; labels wrap in the left column.
    local function row(k,label,draw,width)
        local x,y=ig.GetCursorScreenPos()
        local available=ig.GetContentRegionAvail()
        local control_width=S(290)
        ig.PushTextWrapPos(ig.GetCursorPosX()+math.max(S(120),available-control_width-S(24)))
        ig.TextWrapped(label or L(k)); ig.PopTextWrapPos()
        local _,label_end=ig.GetCursorScreenPos()
        local right=x+available-S(4)
        draw('##ip_'..page..'_'..k,right-(width or control_width),y,width or control_width)
        ig.SetCursorScreenPos({x,math.max(y+S(52),label_end+S(10))})
        ig.Dummy({available,S(1)})
    end
    local function toggle(t,k,label)
        row(k,label,function(id,x,y)
            local changed,value=widgets.switch(id,x,y+S(2),t[k])
            if changed then t[k]=value; dirty=true end
        end,S(46))
    end
    local function number(t,k,lo,hi,integer)
        row(k,nil,function(id,x,y,width)
            local changed,value=widgets.slider(id,x,y,width,t[k],{lo,hi},integer and '%.0f' or '%.2f',L('slider_note'))
            if changed then t[k]=value; dirty=true end
        end)
    end
    local function combo(id,t,k,values,display,width)
        local current=t[k]
        if k=='anchor' then current=current or 'center' end
        if k=='appearance_target' then current=current or 'players' end
        if page=='hp' and (k=='self' or k=='pc' or k=='mob' or k=='trust') then current=Model.hp_mode(current) end
        local options={}
        for i,v in ipairs(values) do options[#options+1]={v,display and display[i] or tostring(v)} end
        select.button(id,current,options,width,function(value) t[k]=value; dirty=true end,s)
    end
    local function choice(t,k,values,display,label)
        row(k,label,function(id,x,y,width)
            ig.SetCursorScreenPos({x,y}); combo(id,t,k,values,display,width)
        end)
    end
    local function color(t,k,label)
        row(k,label,function(id,x,y,width)
            ig.SetCursorScreenPos({x,y}); ig.SetNextItemWidth(width)
            local v=copy(t[k])
            -- No numeric inputs; the swatch opens an RGBA picker with alpha bar.
            if ig.ColorEdit4(id,v,32+65536+262144) then t[k]=v; dirty=true end
        end,S(46))
    end
    local function position(t)
        section('placement')
        choice(t,'anchor',{'left','center','right','below'},language=='ja' and {'左端','上端中央','右端','下端中央'} or {'Left edge','Top centre','Right edge','Bottom centre'})
        note('edge_anchor_note')
        number(t,'x',-400,400,true); number(t,'y',-250,250,true)
        choice(t,'align',{'left','center','right'},language=='ja' and {'左寄せ','中央寄せ','右寄せ'} or {'Left','Centre','Right'})
        if page=='hp' or page=='level' then note('inline_note') end
        if page=='hp' then note('below_note') end
    end
    local function text_style(t)
        section('typography')
        row('font',nil,function(id,x,y,width)
            ig.SetCursorScreenPos({x,y}); ig.SetNextItemWidth(width)
            local f={t.font}
            if ig.InputText(id,f,256) then t.font=f[1]; dirty=true end
        end)
        note('font_note')
        toggle(t,'bold'); toggle(t,'italic')
        number(t,'size',6,128,true); number(t,'stroke',0,8,true); color(t,'stroke_color')
        section('text_colors')
        color(t,'color',L('start_color')); toggle(t,'gradient',L('text_gradient'))
        if t.gradient then
            row('gradient_middle',nil,function(id,x,y)
                local changed,value=widgets.switch(id,x,y+S(2),t.gradient_middle)
                if changed then t.gradient_middle=value; dirty=true end
                ig.SetCursorScreenPos({x+S(66),y});ig.SetNextItemWidth(S(46))
                local v=copy(t.gradient_middle_color)
                if ig.ColorEdit4('##ip_'..page..'_gradient_middle_color',v,32+65536+262144) then
                    t.gradient_middle_color=v;dirty=true
                end
            end,S(112))
            color(t,'gradient_end')
            choice(t,'gradient_direction',{'vertical','horizontal','diagonal'},language=='ja'
                and {'上から下','左から右','左上から右下'} or {'Top to bottom','Left to right','Top left to bottom right'})
            note('gradient_note')
        end
    end
    if font then ig.PushFont(font,20*s) end
    widgets.push_style()
    if previous_scale~=s then
        local ratio=s/(previous_scale or 1)
        ig.SetNextWindowSize({window_width*ratio,window_height*ratio},1)
        previous_scale=s
    end
    ig.SetNextWindowSizeConstraints({S(1060),S(660)},{S(1800),S(1400)})
    if ig.Begin(L('title')..'###infoplate_settings',open) then
        window_width,window_height=ig.GetWindowSize()
        -- Preferences stay visible above every page, as in nameplates.
        local header_x,header_y=ig.GetCursorScreenPos()
        ig.Text(L('language')); ig.SameLine()
        combo('##ip_ui_language',c,'language',{'ja','en'},{'日本語','English'},S(110))
        ig.SameLine()
        local x,y=ig.GetCursorScreenPos()
        local width=ig.GetContentRegionAvail()
        ig.SetCursorScreenPos({x+math.max(0,width-S(330)),y})
        ig.Text(L('ui_scale')); ig.SameLine()
        if ig.Button('<##ip_scale_down',{S(28),S(30)}) then c.ui_scale=math.max(.5,c.ui_scale-.25); dirty=true end
        ig.SameLine()
        combo('##ip_ui_scale',c,'ui_scale',{.5,.75,1,1.25,1.5,1.75,2,2.25,2.5,2.75,3},
            {'50%','75%','100%','125%','150%','175%','200%','225%','250%','275%','300%'},S(90))
        ig.SameLine()
        if ig.Button('>##ip_scale_up',{S(28),S(30)}) then c.ui_scale=math.min(3,c.ui_scale+.25); dirty=true end
        ig.SetCursorScreenPos({header_x,header_y+S(42)}); ig.Dummy({1,1}); ig.Separator()
        local _,available_height=ig.GetContentRegionAvail()
        local body_height=math.max(S(180),available_height)
        ig.PushStyleColor(3,widgets.rgba(P.side))
        if ig.BeginChild('navigation',{S(260),body_height},false) then
            for i,key in ipairs({'general','hp','level','action'}) do
                local nx,ny=ig.GetCursorScreenPos()
                local dl=ig.GetWindowDrawList()
                local clicked,hovered=widgets.hit('##ip_category_'..key,nx,ny,S(248),S(48))
                local selected=page==key
                if selected or hovered then widgets.rect(dl,nx,ny,S(248),S(48),selected and P.active or P.hover,S(6)) end
                if selected then widgets.rect(dl,nx,ny+S(10),S(3),S(28),P.accent,S(2)) end
                widgets.text(dl,nx+S(12),ny+S(14),selected and P.accent or P.dim,('%02d'):format(i))
                widgets.text(dl,nx+S(44),ny+S(14),selected and P.text or P.dim,L(key))
                if clicked then page=key end
                ig.SetCursorScreenPos({nx,ny+S(54)}); ig.Dummy({S(248),1})
            end
        end
        ig.EndChild(); ig.PopStyleColor(); ig.SameLine()
        if ig.BeginChild('settings_'..page,{0,body_height},false) then
            ig.Text(L(page)); ig.Separator()
            if page=='level' then note('level_note') end
            if page=='general' then
                section('camera'); number(c,'scale',0.25,3,false)
                toggle(c,'distance')
                number(c,'range',10,100,true)
                note('scale_note'); note('walls_note')
            else
                local t=c[page]
                section('visibility'); toggle(t,'enabled')
                if page=='hp' then
                    for _,k in ipairs({'self','pc','mob','trust'}) do
                        choice(t,k,{'never','always','combat'},language=='ja'
                            and {'表示しない','常に表示','戦闘中の場合のみ表示'} or {'Never','Always','Combat only'})
                    end
                    note('hp_status_note')
                    position(t); section('appearance')
                    choice(t,'appearance_target',{'players','monsters'},language=='ja'
                        and {'自PC・他PC・フェイス','モンスター'} or {'Self / Other players / Trusts','Monsters'})
                    local h=Model.hp_appearance(t,t.appearance_target=='monsters' and 'mob' or 'pc')
                    number(h,'width',16,400,true); number(h,'height',2,64,true); toggle(h,'rounded')
                    color(h,'color'); color(h,'background'); toggle(h,'gradient')
                    toggle(h,'horizontal_gradient'); color(h,'right_color'); note('horizontal_note')
                    number(h,'border',0,8,true); color(h,'border_color'); toggle(h,'border_gradient')
                elseif page=='level' then
                    choice(t,'format',{'Lv 99','Lv99','99'}); position(t); text_style(t)
                    section('scanning'); toggle(c,'scan')
                    note('scan_note'); if ig.Button(L('scan_now')) then scan() end
                elseif page=='action' then
                    choice(t,'language',{'ja','en'},{'日本語','English'},L('action_language'))
                    toggle(t,'preview'); note('preview_note')
                    section('timing'); number(t,'hold',0,10,false); number(t,'timeout',5,180,true)
                    number(t,'fade_in',0,5,false); number(t,'fade_out',0,5,false)
                    choice(t,'slide_direction',{'none','up','down','left','right'},language=='ja'
                        and {'なし','上','下','左','右'} or {'None','Up','Down','Left','Right'})
                    choice(t,'slide_motion',{'linear','ease'},language=='ja'
                        and {'等速移動','減速・停止・加速'} or {'Constant speed','Decelerate / pause / accelerate'})
                    number(t,'slide_in_distance',0,500,false); number(t,'slide_out_distance',0,500,false)
                    note('animation_note')
                    note('motion_note')
                    position(t); text_style(t)
                end
            end
        end
        ig.EndChild()
    else select.close() end
    -- Native popup ownership and IDs belong to the settings root, after both panes.
    if open[1] then select.finish() else select.close() end
    ig.End(); widgets.pop_style()
    if font then ig.PopFont() end
    if dirty then store:save() end
end
return M
