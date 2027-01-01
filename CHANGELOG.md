# Changelog

## v0.0.27 (2027-01-01)

- `extend.frames` splits long messages without delay. The time grew with the square of a message's length, and a 12,000-byte message held up an older controller for 4.4 s ([#56](https://github.com/skialpine/Control4-Extend-Template/pull/56)).

## v0.0.26 (2026-12-31)

- Lights in projects with **Default Off Toggle** scenes can be migrated through the parent lighting scene. Full verification includes newly created scenes even when the saved project list lags ([#54](https://github.com/skialpine/Control4-Extend-Template/pull/54)).

## v0.0.25 (2026-12-31)

- Full lighting verification now reads membership from the lighting agent even when saved scene members are unreadable. Trace identifies unexpected XML rows without printing their values ([#52](https://github.com/skialpine/Control4-Extend-Template/pull/52)).

## v0.0.24 (2026-12-26)

- Added `extend.observed_keypad`, which finds the keypads of any brand that use Control4's keypad proxy, with their buttons and event IDs. An incomplete answer from a keypad gives no buttons ([#48](https://github.com/skialpine/Control4-Extend-Template/pull/48), [#50](https://github.com/skialpine/Control4-Extend-Template/pull/50)).
- `extend.keypad_lights` borrows the button lights of those keypads too. Pass `true` as the last argument of `show` ([#48](https://github.com/skialpine/Control4-Extend-Template/pull/48)).
- `extend.button_links` and `extend.link_lights` can remove a link ([#48](https://github.com/skialpine/Control4-Extend-Template/pull/48)).

## v0.0.23 (2026-12-26)

- `extend.fan` can turn a fan on at its preset speed. Pass `startsAtPreset` in the options ([#46](https://github.com/skialpine/Control4-Extend-Template/pull/46)).
- `extend.binary` can show and switch the reverse of its original. Set it with `target:invert(inverted)`, show `target:showing()` and send `target:asks(action)`. `changed` gets what the target shows ([#46](https://github.com/skialpine/Control4-Extend-Template/pull/46)).

## v0.0.22 (2026-12-26)

- `extend.fan` offers a fan's direction when `driver.xml` declares `can_reverse`: it takes `SET_DIRECTION` and `TOGGLE_DIRECTION`, asks for it with `side:request({ reverse = … })` and shows `state.reversed`. `extend.observed_motion` reports which fans can reverse, their direction, and changes it ([#44](https://github.com/skialpine/Control4-Extend-Template/pull/44)).
- `extend.observed_light` finds any light, not only one with color. `Observed.light(proxy)` replaces `Observed.colored(proxy)` and says what the light can do. It remembers a light's capabilities until its capabilities variable changes ([#44](https://github.com/skialpine/Control4-Extend-Template/pull/44)).
- `extend.binary` calls `target.changed(closed)`, if there is one, when a contact or relay changes, but not when it reports its state after connecting ([#44](https://github.com/skialpine/Control4-Extend-Template/pull/44)).

## v0.0.21 (2026-12-26)

- Added blinds and fans. Copier asks **Include blinds and fans?** (`motion`), which needs the `blind` base module ([#42](https://github.com/skialpine/Control4-Extend-Template/pull/42)):
  - `extend.fan` and `extend.blind` run the Control4 side of a fan or blind. The project supplies its state and sends its requests. `fan-connections.xml` and `blind-step-connection.xml` hold the button links. The fan and the one-button blind come from Control4-Extend-HA.
  - `extend.observed_motion` finds the blinds and fans of any brand in a project, reports their state and commands them.
  - `extend.state_stream` carries such a state and its requests between two drivers over an ordered connection.
- Added `extend.observed_light`, which reads and commands a light of any brand, with its color ([#42](https://github.com/skialpine/Control4-Extend-Template/pull/42)).
- `extend.lighting` takes the color and white range of a light in `connect`, and sends and reports its color ([#42](https://github.com/skialpine/Control4-Extend-Template/pull/42)).
- `extend.source` can visit every device of some proxies with `Source.each` ([#42](https://github.com/skialpine/Control4-Extend-Template/pull/42)).
- Fixed `extend.lighting` stopping the light library with an error when a transport's `send` returned `true`. From its first command on, that light no longer showed what the original reported, until the driver restarted ([#42](https://github.com/skialpine/Control4-Extend-Template/pull/42)).

## v0.0.20 (2026-12-25)

- `extend.updates` asks a release only for the driver that carries the others, so a release page can list that one driver. The others are updated from the copies it carries when it starts, with `lib.embedded`. It used to refuse the whole update when a release lacked the file of any installed driver ([#39](https://github.com/skialpine/Control4-Extend-Template/pull/39)).
- Added `resources/extend/connector-only.mk`. Include it from `Makefile.local` to leave the carried drivers off the release page and out of the ZIP. Publish a release with the change above first, or installed copies can't update ([#39](https://github.com/skialpine/Control4-Extend-Template/pull/39)).

## v0.0.19 (2026-12-25)

- `extend.keypad_lights` can also show and give back the button lights of an older dimmer or switch. Pass its physical driver's ID and `"TOP"` or `"BOTTOM"`. A color left out of the value is the button's own, so `extend.link_lights` can be used without colors ([#37](https://github.com/skialpine/Control4-Extend-Template/pull/37)).
- Fixed `extend.keypad_lights` saving a borrowed color as the button's own when a button was given back and shown again at once ([#37](https://github.com/skialpine/Control4-Extend-Template/pull/37)).

## v0.0.18 (2026-12-24)

- Added `extend.paddle_links`, so a dimmer or switch can control other lights with its paddles through button connections, like a keypad. Set `links` on the companion from `Lighting.new`, and pass each accepted event to its `buttonAction` ([#35](https://github.com/skialpine/Control4-Extend-Template/pull/35)).

## v0.0.17 (2026-12-24)

- `foundation.install` now runs the whole lifecycle of the Finite Labs example drivers ([#33](https://github.com/skialpine/Control4-Extend-Template/pull/33)):
  - It opens the Lua window in an OSS build. A DriverCentral build keeps it closed and starts the client, the license gate and the Support Code. The window was closed in both.
  - Every property handler runs before `start`, and Driver Status shows `Initializing` until then. Check `gInitialized` in a handler that should act only on a change.
  - A changed update setting reaches every item of the repo's drivers.
- Added `extend.updates`, which updates a repo's drivers from its GitHub releases. Adapted from Control4-HA ([#33](https://github.com/skialpine/Control4-Extend-Template/pull/33)).
- Added `resources/extend/agents.md`, the instructions for agents that Control4-HA, Control4-Extend-C4 and this template share. Point the project's `AGENTS.md` to it, and keep only what is specific to the project there ([#34](https://github.com/skialpine/Control4-Extend-Template/pull/34)).
- Added `extend.batch`, which adds or replaces a confirmed list of devices in the driver, so it goes on when Composer selects a new device and closes the setup page. `batch.html` and `batch.js` show its progress when the page is opened again. The approach comes from Control4-HA ([#33](https://github.com/skialpine/Control4-Extend-Template/pull/33)).
  - A device with a problem doesn't hold up the others.
  - `batchNotice` says how long the list takes before it starts and that Composer opens each new device. The progress shows the time left.
- Added `ask.js`, whose `createAsk` keeps asking a busy controller for what a page reads, and says when an answer is slow. A request that changes something goes out once ([#33](https://github.com/skialpine/Control4-Extend-Template/pull/33)).
- Added `project:afterAdd()`, the pause between adds, and the names of a replacement and the device it replaces, from Control4-HA ([#33](https://github.com/skialpine/Control4-Extend-Template/pull/33)).
- `extend.paddles` fires the light proxy's own press, release and tap events when `Paddles.new` or `Lighting.new` names the proxy, as a native dimmer does. The driver's copies of those events are removed, so move Programming off them first. Declare `multi_click` as `True` in driver.xml, or Composer doesn't offer the taps. `Paddles.native` does the same for a driver with its own gesture parser. The approach comes from Control4-HA ([#33](https://github.com/skialpine/Control4-Extend-Template/pull/33)).
- `extend.experience` also serves a relay without an app button. Leave `proxy` and `links` out of its `ids` ([#33](https://github.com/skialpine/Control4-Extend-Template/pull/33)).
- Fixed `extend.scenes` failing to move a light whose scene uses an On or Off preset, or leaves it at 100% without one. The copy kept the wrong preset, so it never matched ([#33](https://github.com/skialpine/Control4-Extend-Template/pull/33)).
- Fixed `extend.scenes` failing to move a light that a scene dims or turns on with a color fade unlike its level fade, although the scene leaves color alone. Director overwrites that fade on every edit ([#33](https://github.com/skialpine/Control4-Extend-Template/pull/33)).

## v0.0.16 (2026-12-24)

- `Binary.stream` passes a second callback to the subscription. It sends the state of a relay or contact that changes, is verified or is lost without an event ([#31](https://github.com/skialpine/Control4-Extend-Template/pull/31)).

## v0.0.15 (2026-12-23)

- `extend.scenes` no longer plans to move a light whose scene flashes, delays, ignores its ramp or leaves the level alone. Director's commands can't copy these, so such a move always failed ([#29](https://github.com/skialpine/Control4-Extend-Template/pull/29)).
- Added a `partial` option to `extend.scenes.directScenePlan`, which plans the scenes that can be moved and leaves the rest ([#29](https://github.com/skialpine/Control4-Extend-Template/pull/29)).

## v0.0.14 (2026-12-23)

- Fixed a keypad button ignoring its next press after a wireless keypad lost a release ([#27](https://github.com/skialpine/Control4-Extend-Template/pull/27)).

## v0.0.13 (2026-12-23)

- Added `adopt = "own"` to `extend.scenes.moveDirectScenes`, so a scene move that stopped before a new light's settings were written can continue ([#25](https://github.com/skialpine/Control4-Extend-Template/pull/25)).

## v0.0.12 (2026-12-23)

- Added `extend.scenes`, which moves a light's Advanced Lighting scenes to its replacement and verifies each one. Adapted from Control4-HA ([#23](https://github.com/skialpine/Control4-Extend-Template/pull/23)).
- Added `extend.programming`, which lists the Composer Programming that still has to move to a replacement ([#23](https://github.com/skialpine/Control4-Extend-Template/pull/23)).

## v0.0.11 (2026-12-22)

- Added `extend.certificate`, which says what is wrong with a certificate on controllers whose OS gives drivers no OpenSSL ([#21](https://github.com/skialpine/Control4-Extend-Template/pull/21)).
- Verified the template against Finite Labs v0.10.28 ([#21](https://github.com/skialpine/Control4-Extend-Template/pull/21)).

## v0.0.10 (2026-12-22)

- Fixed `extend.frames` delivering the end of an oversized message as a message of its own ([#19](https://github.com/skialpine/Control4-Extend-Template/pull/19)).

## v0.0.9 (2026-12-22)

- Added `extend.frames`, which splits data from a connection into its messages. A controller can deliver several at once ([#17](https://github.com/skialpine/Control4-Extend-Template/pull/17)).
- Added `extend.settle`, which treats a wireless device's state as unknown after a controller restart until the device has reported. Director shows it as off until then ([#17](https://github.com/skialpine/Control4-Extend-Template/pull/17)).
- `extend.foundation` passes an adapter's `start` the reason that Director loaded the driver ([#17](https://github.com/skialpine/Control4-Extend-Template/pull/17)).

## v0.0.8 (2026-12-22)

- Fixed borrowed keypad lights, which a physical keypad kept on the off color. Both of its colors are now set to the one to show ([#15](https://github.com/skialpine/Control4-Extend-Template/pull/15)).

## v0.0.7 (2026-12-22)

- Fixed borrowed keypad lights returning too soon when the connection drops shortly after a start. Each release now keeps its own wait ([#13](https://github.com/skialpine/Control4-Extend-Template/pull/13)).

## v0.0.6 (2026-12-22)

- Added button lights for keypad drivers: hear what a linked device wants shown, and show it on an older Control4 keypad, then give the keypad its own settings back ([#11](https://github.com/skialpine/Control4-Extend-Template/pull/11)).
- Added `indicate` to `extend.exports`, so a paired project can set an indicator that has no state to read ([#11](https://github.com/skialpine/Control4-Extend-Template/pull/11)).

## v0.0.5 (2026-12-22)

- Added button links for keypad drivers, which send taps and holds to linked devices ([#9](https://github.com/skialpine/Control4-Extend-Template/pull/9)).
- Added an optional startup phase to `extend.foundation.install`, so saved links stay connected after a controller restart ([#9](https://github.com/skialpine/Control4-Extend-Template/pull/9)).

## v0.0.4 (2026-12-20)

- Verified the template against Finite Labs v0.10.25 ([#7](https://github.com/skialpine/Control4-Extend-Template/pull/7)). Generated driver code is unchanged.

## v0.0.3 (2026-12-18)

- Let keypad drivers expose Press and Release separately from taps and holds ([#5](https://github.com/skialpine/Control4-Extend-Template/pull/5)).

## v0.0.2 (2026-12-18)

- Restore saved certificates and keys after driver updates ([#3](https://github.com/skialpine/Control4-Extend-Template/pull/3)).

## v0.0.1 (2026-12-18)

- Share device setup, gestures and feedback across Control4 integrations ([#1](https://github.com/skialpine/Control4-Extend-Template/pull/1)).
