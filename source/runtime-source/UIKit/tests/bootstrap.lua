local function strict(values)
    return setmetatable(values, {__index=function(_,key) error('Undeclared shared API: '..key) end})
end
local hooks={}
local R=strict({codes={LEFT_MOUSE=1,RIGHT_MOUSE=2,SHIFT=16,CTRL=17,ALT=18,ENTER=13,ESCAPE=27,DELETE=46},pre=function(path,fn) hooks[path]=fn end,post=function(path,fn) hooks[path]=fn end,
    on=function() end,key=function() end,key_where=function() end,valid=function(value) return value~=nil end,find_all=function() return {} end,
    settings=function(_,defaults) return defaults end,native={on_save=function() end,on_input=function() end},json={},
    options=function() end,save_settings=function() end,picture=function() return {} end})
local V=dofile('candidate/runtime-source/WitchItRuntime/Scripts/values.lua');R.values,R.text=V.values,V.text
local C=strict({HOST_WIDGET='/Game/UserInterface/Information/WB_EarlyVersionWatermark.WB_EarlyVersionWatermark_C',PIXEL_FONT='/Game/UserInterface/Fonts/PixelFont.PixelFont',mods={on_change=function()end},memory={on=function() return true end,set=function() end},on_session=function() end})
local U=dofile('candidate/runtime-source/UIKit/package.lua')(R,C)
for _, name in ipairs({'text','section','scroll','button','checkbox','slider','combo',
    'remove','clear','input','row','navigate','menu_entry','message','question','flow','fill','place_after','label','error_line','colour_place','on_colour_place','colour_changed','on_colour_change','on_press','on_any_press','under','overlay','colour','rgb','hsv','icon','close_colour','over_colour'}) do assert(type(U[name])=='function',name) end
local count=0; for _ in pairs(U) do count=count+1 end
assert(type(U.parts)=='table' and count==36 and type(U.save_report)=='function','UIKit exports only ARCH.md helpers')
assert(next(hooks),'bootstrap registers event-driven hooks')
print('UIKit fixed-API bootstrap passed')
