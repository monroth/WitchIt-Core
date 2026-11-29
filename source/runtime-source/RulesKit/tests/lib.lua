-- RulesKit for a test's mocks: the real rulebook, with what it needs filled in when missing, as
-- R.packages.RulesKit; given U and I (UIKit's), its tabs and screens too.
return function(R, C, U, I)
    C.memory = C.memory or {}
    C.memory.register = C.memory.register or function() end
    C.mods = C.mods or {}
    C.mods.config = C.mods.config or {}
    C.net = C.net or {}
    C.net.watch = C.net.watch or function() end
    C.net.publish = C.net.publish or function() end
    C.on_session = C.on_session or function() end
    R.on = R.on or function() end
    R.save_settings = R.save_settings or function() end
    R.valid = R.valid or function(v) return v end
    C.state = C.state or function() end
    local K = {}
    dofile('candidate/runtime-source/RulesKit/rulebook.lua')(R, C, K)
    if U then
        dofile('candidate/runtime-source/RulesKit/tabs.lua')(R, C, U, I, K)
        dofile('candidate/runtime-source/RulesKit/screens.lua')(R, C, U, I, K)
    end
    R.packages = R.packages or {}
    R.packages.RulesKit = K
    return K
end
