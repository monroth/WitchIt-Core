-- EffectKit for a test's mocks: the real library (it calls the engine only when asked to draw, and asks for its
-- own systems as it starts: R.assets).
return function(R, C)
    R.packages = R.packages or {}
    R.on = R.on or function() end
    R.native = R.native or {}
    R.assets = R.assets or function() end
    R.asset = R.asset or function() end
    R.packages.EffectKit = dofile('candidate/runtime-source/EffectKit/package.lua')(R, C)
    return R.packages.EffectKit
end
