# Core rewrite

Core receives R and returns the C table in ARCH.md. It installs no widgets and has no gameplay effects by itself. Session references are cleared on world departure and rebound by world/controller/game events.

`C.net` (net.lua) carries mod data between the host and its guests over the controller RPC pair, one JSON value per message (up to 4 MiB), cut into chunks; long messages go in paced bursts with acknowledgements. State topics (`publish`/`watch`) keep their latest value, give it to a guest who joins later, and a newer value replaces an older one still on its way; the host's own watchers hear its publish. Event topics (`event`/`on_event`) are one-shot: never kept, replayed or replaced. Requests (`request`/`on_request`) go to the machine that runs the match. A value for the host's level waits on a guest until it arrives there. See the header of net.lua.

`C.mods` (mods.lua and its mods_* parts): what is installed (`status()`: each mod's name, version and source, the updater's state), what a hosted session advertises (`identity`: its packages, the required ones, vanilla, mode, sources), the join handshake (a guest whose mods differ from the required ones is refused with the reason; a guest sees it as `message`) and the host's mods for the Modded browser (`prepare_host`, `take_host`, `relaunch`). A mod says when guests need it with `require(when)`. Switching mods on and off, versions and presets are the launcher's.

Hosting (CreateSession) fixes the session's identity: with the mode's Vanilla server box checked nothing is required and the server is vanilla; otherwise every installed public mod whose `require` says so for the options is required at its version, and an empty set stays vanilla. Changing the box takes a new hosting.

File paths are `PackageId/relative/path`, rooted at `Saved/WitchItRuntime`; `saved_root(pkg)` exposes the package root. Preset and layout schemas/imports belong to their feature owners. Layout events originate at successful physical native save and completed reader/application boundaries.

Integration and live verification are recorded in evidence/rwint/reply.md.

The mods' rules are RulesKit's (`R.packages.RulesKit`), the maps MapKit's (`R.packages.MapKit`).
