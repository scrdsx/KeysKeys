# KeysKeys

Executor function tester. Like a UNC/sUNC check, but it tests **behaviour**, not just "does the global exist":
every check that fails is written down with what it expected and what it got, and the whole report is
**copied to your clipboard** when it finishes.

```lua
loadstring(game:HttpGet("https://raw.githubusercontent.com/scrdsx/KeysKeys/main/KeysKeys.lua"))()
```

## What you get (example, made-up numbers)

```
SCORE 141/158 (89.2%)
pass 128 | quirk 13 | bug 9 | timeout 1 | missing 7 | skipped 2

== BUGS (exists but broken) =====
[Closures] newcclosure
    x cannot yield (task.wait inside newcclosure): "attempt to yield across metamethod/C-call boundary"
[Debug] debug.getstack
    x local KK_1 not on the stack, got {"fail", 3}
```

Statuses:

| status | meaning |
|---|---|
| PASS | every check passed |
| QUIRK | works, but differs from what most executors / the UNC docs do (counts as passed) |
| BUG | the function exists but at least one check failed (`x` lines say which) |
| TIMEOUT | a call never returned (counts as a bug) |
| MISSING | not found under its name or any alias |
| SKIP | needs another function that is missing, or the network tests are off |

The report also lists functions that only exist under an alias (`hookfunction -> only as replaceclosure`), the
slowest tests, and an INFO block (crypt algorithms/modes that work, headers your executor's `request` sends).
It is saved to `workspace/KeysKeys/report_<time>.txt` too, and the last run is in `getgenv().KeysKeysLast`.

## Settings (optional, before the loadstring)

```lua
getgenv().KeysKeys = {
	Network = true,       -- request / game:HttpGet / WebSocket tests (httpbin.org, ws.postman-echo.com, echo.websocket.org)
	Timeout = 5,          -- seconds per test
	NetworkTimeout = 15,
	Categories = nil,     -- { "Closures", "Debug" } runs only those
	Only = nil,           -- { "hookfunction", "newcclosure" } runs only those tests
	Copy = true, SaveFile = true, PrintReport = false, FullList = false, Gui = true,
	RiskyHooks = false,   -- also hook game.__namecall/__index (broke game:HttpGet on Madium until rejoin)
}
```

## Safe by design

- Hooks (`hookmetamethod`, `hookfunction`) only touch objects/functions the test made (a `newproxy`, not `game`).
  The `game` hook test is opt-in (`RiskyHooks = true`): hooking and restoring `game.__namecall` left
  `game:HttpGet` returning the DataModel on Madium 4.0 until a rejoin.
- Files only go in `workspace/KeysKeys_tmp` (deleted after) and `workspace/KeysKeys`.
- Anything that would send input, fire to the server, block, or clear other scripts' state is presence-checked
  only (mouse/key input, fireclickdetector, firetouchinterest, fireproximityprompt, replicatesignal,
  queue_on_teleport, messagebox, rconsole*, cleardrawcache, setrbxclipboard).
- Identity and FPS cap are restored after their tests.

## Source layout

```
src/
  main.lua            runs the plan, builds + delivers the report
  config.lua          defaults + getgenv().KeysKeys overrides
  core/env.lua        finds functions/aliases in getgenv / script env / _G
  core/checks.lua     the `t` object tests use (ok, eq, soft, must, need, cleanup, ...)
  core/runner.lua     one thread per test, timeout, cleanup, status
  core/report.lua     the text report
  core/output.lua     clipboard -> file -> console
  core/ui.lua         progress bar
  core/info.lua       executor / identity / game header
  tests/*.lua         one file per category
tools/mock_env.lua    fake executor for the Luau CLI harness check
build.py              bundles src/ into KeysKeys.lua
```

Edit `src/`, then:

```
python build.py            # writes KeysKeys.lua
python build.py --check    # fails if KeysKeys.lua is stale
python build.py --test     # runs the bundle in the Luau CLI against tools/mock_env.lua (LUAU=path/to/luau.exe)
```

Adding a test: put `test("name", { "alias" }, function(t, fn) ... end)` in the right `tests/*.lua`.
