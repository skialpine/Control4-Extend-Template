# Control4-Extend-Template

A [Copier](https://copier.readthedocs.io/) extension for Control4 drivers
that connect devices across systems. Start with the
[Finite Labs template](https://github.com/finitelabs/control4-driver-template).
It supplies the driver libraries and build tools. This extension shares
device state, Programming events, Quick Setup and diagnostics between projects.

This template is free and open source. If it saves you time, a coffee is much
appreciated and helps support the work. Thank you!

[![Buy me a coffee](https://img.buymeacoffee.com/button-api/?text=Buy%20me%20a%20coffee&emoji=&slug=Jeff.Heller&button_colour=FFDD00&font_colour=000000&font_family=Cookie&outline_colour=000000&coffee_colour=ffffff)](https://buymeacoffee.com/jeff.heller)

## Apply the extension

Select `ui` in the Finite Labs base template's `vendor_modules`. If you enable
buttons, also select `light`, even for gestures alone. If a module is missing,
update the base with Copier first. Keep the other modules your project uses.

We tested the template with Copier 9.19.1 and
[Finite Labs v0.10.30](https://github.com/finitelabs/control4-driver-template/tree/v0.10.30).
Start in a clean project already rendered with that base.

```sh
uvx copier copy --vcs-ref v0.0.25 https://github.com/skialpine/Control4-Extend-Template.git .
```

Select buttons for paddle events and lighting, indicators for LED settings,
and binary for switches, relays and contacts. Keep the generated
`.copier-answers-extend.yml`, `src/extend/`, `test/extend/`,
`test/extend.test.mjs` and `resources/extend/` in your project.
Run `node --test test/extend.test.mjs` after applying either template to
check the installed modules and run the generated tests.
To update an existing installation to this version, use its own answers
file. Review the diff before committing.

```sh
uvx copier update --answers-file .copier-answers-extend.yml --vcs-ref v0.0.25
```

## Test the template

Install uv, Python 3, Node.js and LuaJIT. Run `make template-renders` to check all
eight module combinations. Run `make check BASE=../control4-driver-template`
to include the base library tests, example and upgrade checks described below.
In a rendered project, the base `make test` target runs the shared fixtures
through `test/extend.test.mjs` in an isolated Lua environment per file.

Pass `--base PATH` to `python3 tests/render.py` with a trusted Finite Labs
template checkout containing [Finite Labs v0.10.30](https://github.com/finitelabs/control4-driver-template/tree/v0.10.30).
Fetch the tag with `git fetch upstream tag v0.10.30` if needed.
The checks verify that the base files stay unchanged
and run the synthetic paddle example with the native event library. The example
uses a Lua shim and does not connect to a controller. The base checkout also
enables the retry tests against the pinned timer library in every render.

Add `--upgrades` with `--base` to run two disposable Git fixtures. Each
starts with v0.10.18 and all optional extension modules. One upgrades
the base first, the other the extension first. The synthetic extension
update replaces a required file and disables all optional modules. Each
step checks ownership. The final files must match a clean candidate minimal
render, including both answers and a consumer adapter. Restoring both
updates together must reproduce the starting files byte for byte. The
fixture tags exist only during the test.

## Adapter contract

- Select an endpoint explicitly. Retain its returned session in the subscription.
  Supply a fresh observation before commands. Disconnect invalidates the session.
  A reconnect starts without feedback. A successful send only indicates acceptance.
- Use one `Retry.new(timerName, connect)` per connection with a unique timer
  name. Call `schedule()` after retiring a failed connection only for transient
  errors. Delays double from one second to a maximum of 30 seconds. Call
  `reset()` on success, cancellation, configuration change, revocation or
  teardown. Reconnect from current settings. Never retry a rejected credential
  or replay a command or gesture.
- Pass everything a connection receives through its own
  `Frames.reader(deliver)`. A controller can deliver several messages as one
  chunk, even with a delimiter set. Create a new reader for each connection.
- When following another device's variables, call `Settle.start(reason)` with the
  reason `start` receives. Don't use a value until `Settle.ready(proxy)`. Call
  `Settle.reported(proxy)` when the value changes and `Settle.wait` for a device
  that doesn't change. After a restart Director shows wireless lights as off
  until they report.
- Enable buttons for raw edges. Use one classifier per button. Supply monotonically
  increasing millisecond timestamps, including equal times for ordered edges.
  Schedule advance at its returned absolute deadline and cancel on reset or loss.
  The caller supplies both timing intervals. The test intervals are examples.
  Use a numeric window for raw counting or `Button.new("native", hold, emit)`
  when the source classifies taps. In native mode pass each unique live tap
  count to `classified(count)`. Edges still support holds and releases.
  Numeric mode ignores classified reports. The adapter must exclude snapshots
  and duplicate deliveries before dispatch.
- Enable indicators for explicit paddle edits. The adapter checks supported
  capabilities and supplies uppercase RGB values. Send only the returned field
  and value. An omitted attachment state is unknown. Reconcile colors against
  source feedback. Keep native proxy settings and link notifications with the
  Finite Labs light library.

### Live Programming events for every family

Restore the base event library once in `OnDriverLateInit`. Create
`require("extend.publisher").new(endpoint, namespace)` and call
`declare(key, label)` for each supported event. Give each channel a distinct
key. This module is available even with buttons disabled.

Start each ordered stream with `endpoint:observe(session, state, sequence)`
using the latest occurrence number in the snapshot, or zero before the first.
Give every live occurrence a new sequence number across the stream, including
repeats with unchanged state. After validating the source and payload, call
`publish(session, sequence, key)` directly. It consumes the sequence once.
Disconnect invalidates the session. Reconnect with a fresh snapshot and
never replay old events. State updates and command replies alone fire nothing.

### Blinds, fans and color lights

Answer yes to **Include blinds and fans?** for `extend.fan`, `extend.blind` and
the modules that read them in a project. The `blind` base module is required.

`Fan.new(5001, side)` and `Blind.new(5001, side)` run the Control4 side. The
project supplies `side`, which gives the current state and sends requests. The
comments at the top of `src/extend/fan.lua` and `src/extend/blind.lua` list its
functions. Call `bind(install)` once and `Blind:start()` in `start`. Report each
new state with `Fan:publish(state, previous)` or
`Blind:publish(state, previous, source, answer)`, and `nil` when the connection
is lost. `source` names the original, so a blind notices when it changes. Embed
`fan-connections.xml` or `blind-step-connection.xml` in driver.xml for the
button links. A fan's number of speeds, and `can_reverse` for one with a
direction, come only from driver.xml, so make a package for each combination.

To share originals of any brand with another driver, `extend.observed_motion`
and `extend.observed_light` find, watch and command them, and
`extend.state_stream` carries a blind's or fan's state and requests over an
ordered connection.

For a light with color, pass `color` and `cct` to `Lighting:connect`. Commands
then have a `color`, and `feedback` takes the color it reports.

### Lifecycle and updates

`extend.foundation.install(adapter)` runs the same steps as the Finite Labs
example drivers, in the same order. `start` must set Driver Status, which shows
`Initializing` until then. Every property handler runs once before `start`. In a
handler that should act only when someone changes the property, return unless
`gInitialized` is set.

A DriverCentral build also needs the `Cloud Status`, `Automatic Updates` and
`Support Code` properties. Without a license, Driver Status says so. Supply
`licensed(allowed)` if the adapter must also stop its connection on `false` and
start it again on `true`.

For updates from GitHub releases, set `updates` in the driver that carries the
others, and only in an OSS build:

```lua
--#ifndef DRIVERCENTRAL
adapter.updates = require("extend.updates").new("owner/repo", { file = "Example.c4z" })
--#endif
```

Give that driver `Automatic Updates` and `Update Channel` properties and an
**Update Drivers** action with the command `Update_Drivers`. It checks every 30
minutes. A release needs to attach only that driver: when the new version
starts, its `lib.embedded` `install()` updates the others from the copies it
carries.

To leave the carried drivers off the release page and out of the ZIP, do this in
two releases:

1. Release an updater that asks only for the carrying driver: `extend.updates`
   from v0.0.20, or the same change in the project's own updater. Earlier ones
   refuse a release that lacks the file of any installed driver. Use each channel
   you publish: a pre-release doesn't reach copies on **Production**.
1. Give installed copies time to update, then add
   `include resources/extend/connector-only.mk` to `Makefile.local`. The carried
   drivers are still built. Checks that read them from `dist/<build>/c4z` must
   read `dist/<build>/carried` instead.

A project that misses the first release needs the carrying driver loaded by hand
once.

### Native paddle events

The standard `extend.foundation.install` restores values during initialization
and events before starting the adapter. For custom lifecycles with buttons
enabled, call the base event library's restore method once in
`OnDriverLateInit`, then create `require("extend.paddles").new(endpoint)` for
one companion. Map source IDs to `Top/down`, `Top/up`, `Top/press_1` through
`Top/press_3`, the matching `Bottom` keys and `level`. The publisher's `ids`
table contains the assigned destination IDs. Pass only validated live input
to `publish(session, sequence, key)`. The publisher checks the sequence itself.
The adapter owns transport authentication, stream identity and state feedback.

For a light, name its proxy: `Lighting.new(light, dims, 5001)` or
`Paddles.new(endpoint, 5001)`. The proxy then fires its own press, release,
single, double and triple tap events, and the driver has none. Set
`multi_click` to `True` in driver.xml, or Composer doesn't offer the taps. A
driver with its own gesture parser calls
`Paddles.native(proxy):publish(role, kind, count)`. `kind` is `press` with a
count of 1 to 3, `hold_start` or `release`. Anything else returns false.

Each accepted occurrence fires immediately through the base event library.
Use the native tap event for single, double or triple tap Programming. Director
can combine rapid repeats of the same push or release ID, so counting those
callbacks at the destination cannot reliably recover the gesture.

### Button links

Enable `buttons` for `extend.button_links`. Use it when a driver acts as a keypad
and its buttons link to lights or other devices.

```lua
local links = require("extend.button_links").new()
require("extend.foundation").install({
  init = function()
    links:add(200, "Button 1 Link")
  end,
  start = start,
  destroy = function()
    links:release()
  end,
})
```

- Call `add(id, name)` in the optional `init` phase for every saved link.
  Director drops the saved connection of a link that is missing when
  `OnDriverLateInit` runs. A newly configured keypad can add its links later.
- If the driver also uses `lib.bindings`, call its `restoreBindings()` first in
  `init`. It removes links it did not create, including these.
- Pass `down`, `hold_start` and `up` to `event(id, kind)`. A press sends
  `DO_PUSH`, then `DO_CLICK`, or `DO_RELEASE` after a hold. The adapter supplies
  the hold time through `extend.button_events`.
- Call `release()` when the source is lost, so a linked light stops ramping.

A dimmer or switch can control other lights with its paddles, like a keypad. Use
`extend.paddle_links` with `Lighting.new`, and declare the two connections in
driver.xml as consumers of class `BUTTON_LINK`:

```lua
companion.links = require("extend.paddle_links").new({ top = 203, bottom = 204 }, 290)
```

After `publish` accepts an event, pass the same key to
`companion:buttonAction(key)`. Each press sends `DO_PUSH`, then `DO_CLICK` when
let go, or `DO_RELEASE` if it was held longer than 290 ms. Taps only run
Programming. Call `companion:disconnect()` when the source is lost, so a linked
light stops ramping.

### Button lights

Enable `buttons` for `extend.link_lights` and `extend.keypad_lights`. The first
hears what a linked device says a button's light should be. The second shows it
on an older Control4 keypad (`control4_keypad_kpz-*.c4i`). They work alone or
together.

```lua
local borrowed = require("extend.keypad_lights")
local lights
lights = require("extend.link_lights").new(function(id, light)
  if light then
    borrowed.show(keypad, id - 200, light)
  else
    borrowed.restore(keypad, id - 200)
  end
end)
```

- Call `lights:add(id, { follow = true, on = "0000ff", off = "000000" })` beside
  each `links:add`, then `lights:start()` once in `start`. It handles the link's
  messages and connection changes. `set(id, field, value)` changes a setting.
- `light` is `{ on, off, lit }`, or nil when nothing linked reports a state. With
  `follow`, the linked device's colors replace `on` and `off`.
- `borrowed.show(keypad, button, light)` saves the keypad's own settings before
  its first change and returns false if it can't read them. The keypad's own
  links cannot change the light until `restore(keypad, button)`.
- A keypad on Control4's keypad proxy works too: call
  `borrowed.show(proxy, button, light, true)` with a button ID from
  `extend.observed_keypad`, which also gives each button's name and event IDs.
- Call `borrowed.release(keypad, ms)` when the connection is lost. It gives back
  what is not shown again in time. Call `borrowed.release(nil, ms)` in `start`
  and `borrowed.stop()` in `destroy`, so no keypad is left changed.
- A channel in `extend.exports` can supply `indicate(...)` for this. A session
  calls it only with a control grant and a subscription.

It sets both of the button's colors to the one to show. Only the keypad's own link
can switch the light, and the driver's reported color is no proof of what it
shows. This was checked on a physical two-button keypad on OS 3.3.0.

### Relay and contact bindings

Enable `binary` for the relay and contact modules. Use `extend.relay`
directly when the adapter already validates events, as Control4-HA does.

- `Relay.handler(actions, send)` routes only mapped commands. Map OPEN,
  CLOSE, TOGGLE and TRIGGER individually. A trigger supplies TIME in
  milliseconds. The legacy PULSE alias requires a TRIGGER mapping.
- `Relay.notify(binding, closed, transition)` publishes confirmed state.
  Pass false for initialization and true for a live transition. A command
  alone never publishes feedback. The adapter owns contact polarity.
- `Relay.momentary(adapter, binding, action, send)` supports trigger-only
  outputs. It initializes restored and new bindings as open, treats
  energize as one request and ignores release.

For a remote binding provider, create one `extend.binary`
instance per binding and select its endpoint. Call `snapshot` with the session,
stream baseline and confirmed closed flag, then `transition` for each live
occurrence. Use a separate sequence per channel. The bound consumer owns
Programming. Do not also fire a dynamic event for the same notification.

Use `extend.subscription.subscribe(device, keys, emit)` for a verified source
consumer and its event mapping. Call the returned stop function before changing
the selection, binding or session. A mapped false value is a valid open report.

Use `Binary.stream(subscribe, send)` on the source. The subscription returns
a stop function and a synchronous state reader for a supported binding.
Send the opening snapshot even if the reader returns nil. An unknown state
establishes the initial sequence without reporting open or closed. Stop the
subscription when the stream retires. Start a fresh stream on reconnect.

The subscription also receives a second callback, for a state that changes, is
verified or is lost without an event, for example after a restart. It sends a
snapshot at the current sequence when the state differs from the last one sent.
Call it shortly after the change, so that an event for the same change is sent
first and still fires Programming. Accept these snapshots on the destination at
the sequence it already has.

For adapter checks, add `--consumer PATH` to the render command with `--base`.
The full render runs the consumer's adapter tests with the rendered modules
first on the Lua search path.

The render matrix in `tests/template-renders/modules.json` lists required
modules and the additions for each option. Each module owns its source and
matching Lua test. The checks compare all generated paths and file contents
and verify that existing base files remain unchanged.

### Certificate storage

Configure `extend.credentials` with a table of fields defined by the
integration. Keep each field’s existing encrypted storage key and assign
a separate working filename. Set
`private = true` only for private keys. Omitted field arguments select `ca`.

```lua
local trust = require("extend.credentials")({
  ca = { key = "Example.Authority", file = "example-ca.pem" },
  cert = { key = "Example.Certificate", file = "example-cert.pem" },
  key = { key = "Example.PrivateKey", file = "example-key.pem", private = true },
})
```

Use `normalize` for pasted text and `readFile` for a path. These check PEM
structure only. The consumer must verify the chain, key match, validity and
peer before switching configurations. Save approved material with `save`.
An empty value clears the saved field. If removal of its working copy cannot
be confirmed, `save` returns `false, "cleanup"`. Report that failure and retry
clearing the field before continuing. Use `stored` to read a field and `path`
to restore it after updates. Treat an unwritable file as an error. Never log material
or silently fall back to an unverified connection. `managed` identifies
generated paths and `missingDriverFile` checks for lost local files.

### Certificate checks

`extend.certificate` reads a certificate without OpenSSL, which drivers can't
load before OS 3.4.1. `problem` returns `"dates"`, `"ca"`, `"authority"`,
`"purpose"`, `"address"` (IPv4 only) or `"key"`, or nil and the time the first
certificate expires. It raises an error on malformed text.

```lua
local ok, problem, expiry = pcall(certificate.problem, {
  ca = ca, cert = cert, key = key, role = "server", address = "192.0.2.2",
}, os.time())
```

It doesn't check signatures. Always verify the peer on the connection itself.
Only the first certificate in each text is read.

### Replacing older devices

`extend.scenes` moves a light's place in Advanced Lighting scenes to its
replacement. `directScenePlan` returns nil when a light is in no scene, belongs
to a load group or has settings it can't copy. Check the `read` result to tell
these apart. Pass true as its fourth argument to plan the scenes it can copy and
leave the rest for the installer. `moveDirectScenes` adds the replacement to every
scene, checks each against the scene agent, and only then removes the original.
If a check fails before that, it takes the replacement out again.
A controller can stop partway through. Call it again with the same plans to
continue, and pass `"own"` as `adopt` if your driver created the replacement.

`extend.programming` lists the Programming that still has to move. Drivers can
read Programming but can't change it, so the installer moves each script in
Composer. Call `read` before anything changes and save the result. Then call
`remaining` with a new `read` until the list is empty.

```lua
local saved = programming.read({ [lightId] = true })
-- Add the replacement and let the installer move the scripts, then:
local replaced = { [lightId] = replacementId }
local left = programming.remaining(saved, programming.read(replaced), replaced)
```

`read` returns nil when any Programming can't be read. Never treat that as none.

### Shared lighting checks

Run the complete adapter comparison from this checkout with the paths to
your base template and both consumers.

```sh
python3 tests/render.py --base ../control4-driver-template --consumer ../Control4-Extend-C4 --ha ../Control4-HA
```

The HA example uses the consumer's gesture parser on synthetic marketplace
events. It verifies classified counts, the selected paddle, duplicate rejection
and reconnect history. Both examples remove and restore double tap, then
check that the next occurrence uses the saved Programming ID. The Control4
example changes the source channel. The HA example reorders buttons and
gestures while preserving their keys. The HA example does not install a new HA driver. Use
`Paddles.tap(role, count)` only for validated top and bottom counts through
three. When a source provides opaque button IDs, use the general publisher
with the original button and gesture key. The example checks ten named events
across two such buttons. A label such as Top Button does not assign a native
role or authorize control of a linked light.

The shared lighting adapter uses the linked light command mapping and
confirmed brightness rules from Control4-HA. `Lighting.route` maps a
validated level and rate to commands supported by the target. Presets,
color formats and device-specific permission checks stay with each adapter.
`Lighting.report` requires a known level for a lit dimmer. `Lighting.brightness`
uses the base range helper and keeps a lit output above zero.

The lighting companion hands confirmed state to the Finite Labs light library.
Select the base light module when building a Light V2 driver. Start the
library during late initialization and restore events before constructing
the companion. A new stream must establish its baseline. Session loss calls
the library's lost method. State reports never synthesize a paddle action.

### Share a local source

Create one `require("extend.exports").new(channels)` for the local catalog.
Use one stable key per source channel. Each entry supplies its display
`name`, trusted `origin` and a `watch(emit)` function. Only the literal
origin `"local"` is eligible. Keep discovery and origin checks in the
adapter. Never use a catalog or permissions supplied by a remote request.

After authenticating a peer, call `catalog:open(approved)` with the saved
set of allowed keys, each mapped to `true`. Send only `session.list()` to
that peer. Call `session.subscribe(key, deliver)` to receive a snapshot
and subsequent live updates. It returns a stop function, or nil for a
denied, duplicate or unavailable subscription.

The first subscriber starts the watch. It returns a stop function and a
synchronous current-state reader. Each peer starts with a fresh read.
The last unsubscribe stops the watch. Call `session.close()` on link
loss or revocation and before replacing permissions. Close all sessions
before replacing the catalog. Opening a new session requires a new
authorization check by the adapter.

Sharing defaults to read-only. To grant control supply a second set of
keys to `catalog:open(approved, controls)` and a local `channel.command(current, ...)`
callback returning true on acceptance. `session.command(key, ...)` requires
a live subscription and a current reading. If control is denied or the
callback rejects the request, only the requesting listener receives
`"denied"` with that reading. Acceptance alone never changes observed state.

## Shared light, setup and timing tests

Select the base template's `light` and `ui` modules for these consumers.
`extend.lighting.proxy` installs the Light adapter, including its refresh callback.
Finite Labs controls the read deadline. A consumer implements `readState` and
`send` for its own transport. A request for fresh state must never send a load
command. A local cached value cannot stand in for a verified final reading.

`extend.source.describe` accepts a proxy ID and its discovery row. It uses
`GetRoomID` when available from OS 4.1 and falls back to `roomName`. Source
Room and Source Device are display labels. Only a verified selection identifies
the load. `extend.setup.commands` keeps a reply with the requesting setup page
and ignores a retired driver lifetime.

`extend.performance` accepts a table of permitted operation names. Each
integration owns its observation points. `extend.foundation.diagnostics`
provides the same opt-in property, print and reset actions. Reports keep
lifetime counts and a 64-sample percentile window per operation.

Use `test/extend/contracts.lua` from both consumer suites for power-only
lights, Max On and relay snapshots versus transitions. The base Light proxy
fake exercises command dispatch and recovery under a virtual clock. Keep
service payloads, transport frames and integration-specific permissions in
consumer tests. The render matrix also runs the timing and setup fixtures.

### Device catalogs

Use `extend.catalog` for the version 1 Home Assistant marketplace page
envelope. Adapters share revision and count validation. They own their row
schema, discovery and permissions. Sort stable metadata by identity before
calling `publish`. Keep live state and events outside the revision. Pass the
previous snapshot to `collect` and replace it only in its completion callback.
An unchanged refresh sends one confirmation without rows.

Use `extend.project.rooms()` for destination choices. Only call
`extend.project:addSelected` after confirmation. Keep the selection reserved
until the addition is reconciled using its exact receipt.

### Quick Setup

Embed `picker.css` after the base style sheet, `picker.html` below the
connection heading and `picker.js` after the base page script. Call
`createDevicePicker` with the adapter's catalog, pending state, family labels
and refresh callbacks. Supply rooms with `setRooms` and call `render` after
updating choices. Each choice uses its stable ID, original name and area.
Use `existing` to hide a mapping by default and `locked` when the adapter
cannot select it again. Read `selected` for review and remove confirmed IDs
after a partial save. Adapters retain ownership of permissions and writes.

On refresh, supply the complete list for the current scope in `catalog.seen`
before marking it ready. Unchanged rows keep their edited name, room and type.
Changed or missing selections block review until the installer clears them.

Supply `catalog.missing` only after confirming a saved source is absent.
The picker matches family and capability and excludes unavailable, assigned
and pending choices. The installer must select a replacement and confirm.
Use `setup.reviewedRepair` against a fresh revision and missing list. Each
adapter must recheck ownership and eligibility, save on the same device
and verify persistence before reporting success.

Composer can select each device as it is added, which closes the setup page.
Run a confirmed list with `extend.batch` so it goes on in the driver. Give it
one step per stage, such as creating every device before moving scenes. Return
its `state()` with the catalog and in a reply for the page to read. Embed
`batch.html` and `batch.js`, and call `watch` when the list starts and again
when a reopened page finds one running. Show the result, then `dismiss` it.
The list isn't saved, so after a driver restart the installer starts the
remaining devices again.

Push the state that `changed` gets to the page and pass it to the view's
`receive`. Answers to a page that asks can arrive too late on a busy controller.
Embed `ask.js` and make the page's requests with `createAsk`. Pass `read` for a
request that changes nothing, so it is asked again until the controller answers.

A device with a problem is left out of the later steps and the others go on.
Pass `true` as the third value to `done` when going on would be unsafe. Wait for
`project:afterAdd()` between adds and refresh the navigators once, in
`finished`. A refresh after every device keeps Director too busy to answer
Composer. Show `batchNotice` beside the start button, with the time from
`Batch.estimate`.

Name a replacement with `project.newName` until it takes over. Then give it the
old device's name and rename that one with `project.oldName`, so an installer
can always tell which device is the old one.

Run `python3 tests/repair.py CONNECTOR.c4z COORDINATOR.c4z` with Playwright
and Chromium to exercise both packaged pages with synthetic responses.

### Child packages and switch controls

Set the base answer `embedded_drivers` to the host and child folders.
Call `lib.embedded`'s `install()` during late initialization. The base
identifies the host even on older systems. Only the lowest numbered host
checks active children. Await `prepare(files)` before a confirmed addition.
It checks the host manifest, preserves current and newer versions, and
rejects unavailable packages by name. Browsing never stages a package.

With `binary`, use `extend.experience` for UI Button commands, relay and
button links, conditions and icon feedback. Each adapter owns confirmed
state and routes commands to its transport. With `buttons`, use
`extend.button_events` for per-button press and release subscriptions on
the source. Stop the subscription when retiring the session. Use native
classified events directly on models that supply them.

Pass `true` as the optional sixth argument to
`button_events.subscribe(device, layout, window, hold, emit, includeEdges)`
to publish each physical Press and Release through the same callback.
The callback receives `down` and `up` for transitions, alongside the existing
`press` with its tap count, `hold_start` and `release` after a hold.
For example, a double tap reports `down`, `up`, `down`, `up` and one
`press` with count 2. Use the classified event for tap Programming.
The default remains classified gestures only.

### Ownership and source notices

The development baseline includes the merged embedded package API in PR #355. Its example light and
`lib.light` own proxy dispatch, settings, transitions, groups and refresh
deadlines. Its event library restores Programming IDs. Its timers, persistence
and UI request handlers provide the underlying lifecycle. Use these APIs
directly and leave the base copies unchanged.

| Consumer input | Shared behavior | Consumer responsibility |
| --- | --- | --- |
| HA gesture contract or native paddle callback | Button roles, classified keys and live occurrence checks | Validate session, physical origin and existing Programming identity |
| Selected light or switch | Translate intent and request fresh state | Send service or project commands and supply observations |
| Relay or contact | Distinguish snapshots from live transitions | Validate bindings, availability and polarity |
| Catalog and setup | Revision checks, room suggestions and pending edits | Validate row schema, permissions and final writes |

The base and independently authored HA suite sources carry AGPL-3.0 terms.
Retain their licenses and credits. HA's source inventory records separate
terms for the JSON attribution, version library, XML license and Control4
helpers. Keep those notices with their respective sources. No predecessor
with unresolved terms qualifies for copying. Consumer adapters are test
inputs only and stay outside the render. This extension uses [AGPL-3.0](LICENSE). See [NOTICE](NOTICE) for credits.

### Reproduce consumer builds

The profile list in `tests/template-renders/profiles.json` selects module
groups from `modules.json`. Each render checks the complete file set,
source hashes and preservation of base files. The HA fixture selects buttons
and binary bindings. C4 also selects indicators.

Run the following with local source paths. First run `make init` in the HA
checkout to prepare the Python environment and packager.

```sh
python3 tests/render.py --base "$BASE" --ha "$HA" --consumer "$C4" --packages --upgrades
```

After rendering, the package check builds from temporary, self-contained
source trees. It uses the base Makefile with the extension notice rule.
The build phase requires neither Copier nor the original source trees.
Each consumer supplies its own `NOTICE` and unmodified `vendor/xml/LICENSE`
and includes `resources/extend/notices.mk` from `Makefile.local`. The check
compares both notices and the base license in each archive with the inputs.
It covers HA Light and Switch plus Extend Connector, Light, Switch, Relay,
Keypad and Contact/Relay Extender. These fixtures do not verify production
release pins or a complete suite release.

Run HA's existing `test/test_ha_gestures.lua` and
`test/test_ha_connected_light.lua` in the consumer to check saved event
IDs, labels, replay suppression, holds and linked actions. These tests own
the historical IDs. The shared example verifies assigned and opaque button
keys without duplicating that consumer contract.

### Candidate qualification on 2026-12-16

All eight module combinations passed. Both template update orders matched
a fresh render and rolled back to the starting files. A separate rehearsal
built the four Extend packages from a copy of the previous consumer,
checked the archives and restored the saved consumer tree. All 533 file
hashes and link targets matched the original inventory. This verifies
build rollback only. Restoring a deployed project requires separate testing.

Both consumers used Finite Labs v0.10.18 and the same untagged candidate.
The HA adoption change records its source digest in Source provenance.
The packaged pickers passed keyboard cancellation, conflicting assignment,
retry and refresh at 355 and 690 pixels wide. Both preserved a pending name
and room. The adapter fixtures separately verified saved identity and
rejected an unconfirmed write. Production release pins remain open.
