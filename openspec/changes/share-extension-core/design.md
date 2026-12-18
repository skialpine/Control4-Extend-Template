# Design

## Context

Control4-HA already translates declared gestures into stable Programming events. Its gesture contract also parses source timestamps and optional metadata. Its performance module imports HA endpoint families. Copying either module wholesale would couple the next integration to Home Assistant.

## Goals / Non-Goals

Share the meaning of a device, its current state and its physical events. Keep source protocols, credentials, hardware signal decoding, catalog row schemas, access checks and predecessor-specific mappings in each consumer. Share the revisioned catalog envelope, complete-page validation and searchable picker.

## Decisions

### Two Copier templates

Both development consumers use [Finite Labs PR #355](https://github.com/finitelabs/control4-driver-template/tree/bed92602b7a1400f6073f89398bf2f9d817e8ed7) pending release. The base owns child updates and selected package preparation. The base rejects unavailable files before an explicit addition. Both templates render into the consumer root with disjoint ownership.

| Owner | Files and responsibilities |
| --- | --- |
| Finite Labs | `.copier-answers.yml`, native libraries, vendor modules, build, packaging, workflows and upstream tests |
| Extend template | `.copier-answers-extend.yml`, `src/extend/`, `test/extend/`, `test/extend.test.mjs` and `resources/extend/` |
| Consumer | Driver wiring, source adapters, product documentation and OpenSpec |

- Root `copier.yml` selects `template/` as the render source. Set a dedicated answers filename and render it through `{{ _copier_conf.answers_file }}.jinja`. Ask only for extension choices. Leave project identity and upstream module selection with the base.
- Use conditional exclusions for optional modules and matching tests and resources. Include required dependencies. Start with endpoint state and optional button Programming.
- Keep a working synthetic adapter in `example-driver/` outside the render. Place render tests in `tests/` and expected file lists in `tests/template-renders/`.

### Generation and upgrades

Render the pinned base first or retain an existing verified base. Apply the tagged extension with its own answers file. Check in both answers and generated outputs. Normal builds require neither Copier nor sibling checkouts.

Update one template at a time using its answers file. Compare the result with a clean render, including deletions when optional modules change. Verify hashes, notices and ownership. Reject overlapping paths and changes outside the selected template. Roll back answers and outputs together. Test supported version pairs before tagging releases.

### Shared behavior

1. Use supported Finite Labs proxy, binding, event, page, persistence, deployment and update APIs first. Put missing reusable behavior and tests here from first use, even with one consumer. Keep only source-specific acquisition and translation in adapters. Implement shared tap classification for raw edges if needed. Already classified occurrences bypass counting.
2. Start with the Programming behavior exercised by Control4-HA's test_ha_gestures.lua. Feed a declared button, count or hold phase and current source event identity into one publisher. HA already supplies classified taps. Extend must classify raw input at its source when necessary. Counting already classified presses again would introduce delay and duplicates.
3. Separate the selected endpoint and its capabilities from current observations. Adapters supply source identity, stable device and channel keys, availability, snapshots, live changes and command results. Scope delivery to the current selection and connection. Use existing subscription identity where sufficient.
4. Own shared setup vocabulary, previews, mapping repair, migration orchestration and timing from their first use. Keep target selection independent of the physical button. Extract bounded timing statistics separately from operation names. Evaluate device-data.lua for repeated inventory reads only after measuring both consumers.

## Risks / Trade-offs

Moving event keys could break saved Programming. Compare IDs before and after adoption, including removed and restored buttons. A shared release could delay unrelated work, so test each consumer against its own base and roll back by restoring the prior pin. Review source licensing before redistribution. Adopt one capability at a time through a separate change in each consumer.

### Shared gesture contract

| Responsibility | Owner |
| --- | --- |
| Physical source mapping, hold repeats, button identity and count | HA Gesture Bridge or the native source driver |
| Marketplace revision, source readiness, history and session validation | HA gesture contract and consumer |
| Legacy light event IDs, variable selection and authenticated peer frames | Control4 project adapter |
| Classified top and bottom tap keys, live sequence checks and stable event declaration | Extend template |
| Light V2 state, offline handling, settings, groups and linked LEDs | Finite Labs light library |
| Existing Programming IDs, saved mappings and migration choices | Each existing consumer |

The HA Light and Switch adapters use the same classified gesture contract.
Keep physical occurrences independent from state feedback in both adapters.
Retain each installed interface until a separate compatibility change has
verified saved scripts. Share the meaning of classified gestures first.
Do not turn a classified tap back into presses or use level feedback as proof
of a physical gesture.

### Shared controls and diagnostics

The base light library owns native settings and refresh deadlines. The shared adapter passes fresh reads to the selected transport. The relay and contact modules separate restored values from live transitions, leaving Programming with bound consumers. The shared performance collector reports bounded local intervals. Consumers choose operation names and distinguish local publication from confirmed feedback.
