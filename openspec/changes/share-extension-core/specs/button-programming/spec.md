# Spec Delta

## Purpose

Give installers stable physical button events across source integrations.

## ADDED Requirements

### Requirement: Stable event identity
The publisher SHALL preserve semantic event IDs for supported single, double and triple taps, hold and release across updates.

#### Scenario: Reorder capabilities
- **WHEN** an adapter changes declaration order
- **THEN** existing double-tap Programming still refers to the same button and gesture

### Requirement: Live occurrences only
A completed live gesture SHALL fire once. Snapshots and duplicate deliveries SHALL fire nothing.

#### Scenario: Reconnect after a press
- **WHEN** a snapshot contains the previous triple tap and the user then repeats it
- **THEN** only the new triple tap fires
