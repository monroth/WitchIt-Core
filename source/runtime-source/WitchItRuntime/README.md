# Runtime rewrite

`Scripts/main.lua` enters the game thread once and injects the same ordinary R/C/U tables into Core, UIKit, FillAPotPlus, MatchRulesPlusPlus, BaseWorldPlus, then optional PrivateCosmetics. Package switches apply next launch. Errors remain visible in the engine log.

`R.valid` returns the normalized valid UObject or nil. Hook inputs are unwrapped; reflected OUT arguments remain writable `get`/`set` parameters. Native POST callbacks preserve the SDK's return-value argument after self. Blueprint PRE forwards the scalar/object arguments used by the retained call sites through the existing producer interceptor.

Actor, widget, and GameInstance queries use the current world. Other UObject queries are finite and filtered to that world. Class-construction notifications install hooks only; they do not run feature/UI initialization. One-shot work is cancelled at world departure, including already-published callbacks; `R.after(ms, fn, true)` survives it.

Native leaves: `spawn(class, world, placement, initialize)`, `spawn_local`, `destroy`, `await_asset(path, callback)` (the asset mechanism's own), `on_idle(callback)` (one delivery), `retain`, `capsule_probe(context, ignored, start, finish, radius, half_height)`, `on_overlap`, `on_input`, `on_pointer`, `skin_rpc`, clipboard get/set, `preset_names(widget, offset)`, `objective_pool`, `read_bytes`, `source_actors`, `release_source_levels`, teleporter pair/exit, and file read/write/list. Native subscriptions return cancel functions. Placement uses X/Y/Z, Yaw/Pitch/Roll, and ScaleX/Y/Z. Initial skin tuples use `{type='Skin', name=...}`. Features normally observe `layout_saved`/`layout_loaded`; Runtime attaches the native save/load callback pair once.

Settings live at `Saved/WitchItRuntime/PackageId/settings.json`. Runtime owns the shortcut inventory, conflict checks and overrides. R.hotkeys() returns id/mod/label/default/current rows; R.set_hotkey(id,chord) edits them, and R.capture_hotkey(fn) temporarily captures input exclusively. F5 is reserved. Each shortcut names the places it works in (place ids: menu, creative, playtest, match, host, a mode of a mod); the dispatcher runs it only there, and the key help and the conflict check read the same ids. Where the player is comes from Core's session, told by UIKit (R.key_where). UIKit owns presentation; feature callbacks own their tool conditions, not their place.

Run from the worktree root:

```
python3 candidate/runtime-source/WitchItRuntime/tests/run.py
```

The runner uses the installed Lua 5.4 interpreter library to compile every owned Lua file and execute three small engine-order tests. It does not certify live engine behavior.

Packages load immediately in manifest order. Game assets go one way (Scripts/assets.lua): a mod says the assets it uses once with `R.assets{paths}` as it starts; `R.asset(path)` is the asset in memory or nil, never a wait (one no mod said is asked for at that call, logged); `R.on_asset(path, fn)` calls fn when it is in. Nothing is asked of the game while it loads a level (LoadMap): those asks go when the level is in; `spawn` accepts a class object or class path. Menu changes issued by UIKit run through `R.next_frame`, outside Blueprint hooks. Wardrobe preview skins use `on_asset` and apply on the next frame.
