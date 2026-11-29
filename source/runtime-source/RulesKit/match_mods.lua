-- Match mods (TODO 171, user 21.11): which synced mods the next session plays with. A window of its own, no rule of a
-- match (user 27.11, 29.11: not a tab of Match Rules +, not a list on Custom Match): a button of Custom Match, in its
-- bottom row beside Match Rules + (user 27.11), opens the Game Rules screen on this page alone (K.tab alone) - each
-- mod these options need on every guest, on or off (Core's C.mods.set_match_off), and one row for all. A mod off
-- plays as on a vanilla server on every machine, and no guest needs it. A session keeps its mods from its start to its
-- end, synced once (user 29.11): the button is grey while the server is vanilla and in a session - the next match's
-- settings of the session hosted too - and the rows can be changed only outside one (Core refuses a change there as
-- well, C.mods.match_editable).
return function(R,C,U,I,K)
    local function names(ids) table.sort(ids,function(a,b) return R.mod_name(a)<R.mod_name(b) end);return ids end
    local function wanted()
        local options=C.options()
        local ids={}
        for id in pairs(options and C.mods.wanted(options) or {}) do if id~='Core' then ids[#ids+1]=id end end
        return names(ids)
    end
    local page=K.tab(function(rows)
        local function build()
            U.clear(rows)
            local ids=wanted()
            if #ids==0 then U.text(rows,{text='These options need no mods on the guests'});return end
            local editable=C.mods.match_editable()
            local function every() for _,id in ipairs(ids) do if C.mods.match_off[id] then return false end end return true end
            local sets={}
            local _,all=U.checkbox(rows,{label='All mods',value=every(),default=true,enabled=editable,on_change=function(on)
                for _,id in ipairs(ids) do C.mods.set_match_off(id,not on);sets[id](not C.mods.match_off[id]) end
                all(every())
            end})
            for _,id in ipairs(ids) do
                local _,set=U.checkbox(rows,{label=R.mod_name(id),value=not C.mods.match_off[id],default=true,enabled=editable,
                    on_change=function(on) C.mods.set_match_off(id,not on);sets[id](not C.mods.match_off[id]);all(every()) end})
                sets[id]=set
            end
        end
        build()
        return build
    end,{label='Match mods',alone=true})
    local custom=I.play..'WB_Custommatch.WB_Custommatch_C'
    local function button(screen)
        local state=I.state(screen)
        if not (state.match_mods and R.valid(state.match_mods)) then
            local anchor=screen.Button_GameRules
            local widget=U.button(anchor:GetParent(),{label='Match mods',class=anchor:GetClass(),on_click=function(origin) K.open(origin,page) end})
            I.slot_apply(widget.Slot,I.slot_values(anchor.Slot))
            U.place_after(widget,anchor)
            state.match_mods=widget
        end
        local options=C.options()
        local why=not options and 'no options' or C.mods.vanilla(options) and 'a vanilla server'
            or not C.mods.match_editable() and 'a session keeps its mods to its end' or nil
        C.state('RulesKit','Match mods button',why and 'grey - '..why or 'can be opened')
        state.match_mods:SetIsEnabled(why==nil)
    end
    for _,event in ipairs({'Construct','LoadCustomMatchOptions','UpdateWidgetVisibility'}) do R.post(custom..':'..event,button) end
    C.on_session(function() for _,screen in ipairs(R.find_all(custom)) do button(screen) end end)
end
