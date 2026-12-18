# Proposal

## Why

The Home Assistant integration (`Control4-HA`, planned as `Control4-Extend-HA`) and the Control4 bridge (`Control4-Extend-C4`) need the same native behavior when the source of a device changes. Duplicating gesture and recovery logic would let the two diverge.

## What Changes

Publish a second Copier template following the Finite Labs design. Deliver reusable behavior from its first use, starting with gestures and endpoint state. Provide optional modules, a working example and verified independent upgrades.

## Capabilities

### New Capabilities

- `extension-distribution` — Independent pins and reproducible builds.
- `endpoint-state` — Stable selection, confirmed state and recovery.
- `button-programming` — Consistent physical gestures and Programming identities.

### Modified Capabilities

None.

## Impact

Both consumers adopt releases independently. Existing HA installations must retain their bindings and Programming. This change owns no system transport.
