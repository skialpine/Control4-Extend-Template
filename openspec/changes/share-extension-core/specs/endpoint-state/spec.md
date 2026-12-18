# Spec Delta

## Purpose

Keep shared setup, command feedback and recovery consistent across systems.

## ADDED Requirements

### Requirement: Explicit selection
Browsing SHALL preserve saved selections and pending edits until explicit confirmation.

#### Scenario: Filter a preview
- **WHEN** the installer changes a filter and returns
- **THEN** the edited room remains and no devices were created

### Requirement: Confirmed state
The shared interface SHALL distinguish command acceptance from a current observation and discard obsolete callbacks.

#### Scenario: Change targets during recovery
- **WHEN** a retired target reports success after reselection
- **THEN** the replacement stays unavailable until fresh evidence arrives

### Requirement: Recover from a late listener
Consumers SHALL use the base timer library to retry a retired connection after a transient failure. The retry interval SHALL increase up to 30 seconds. A retry SHALL initiate a fresh connection without replaying previous operations.

#### Scenario: Listener starts after the first attempt
- **WHEN** a saved connection times out before the listener starts
- **THEN** the adapter schedules a new attempt and resets the delay on success

#### Scenario: Installer cancels recovery
- **WHEN** an installer revokes a pairing or changes the selection during a pending retry
- **THEN** the previous connection attempt is cancelled and cannot reconnect the old selection

### Requirement: Native event delivery across device families
Every family SHALL forward each supported live source event immediately and independently of state feedback. The publisher SHALL preserve source ordering and reject stale sessions, snapshot replays and duplicate deliveries of the same occurrence. It SHALL NOT infer a native event from a command acknowledgment or suppress a new occurrence because its key or state repeats.

#### Scenario: Same event with unchanged feedback
- **WHEN** two successive occurrences have the same event key and state, and each frame arrives twice
- **THEN** the publisher fires the native Programming event once per occurrence without waiting for a timer

#### Scenario: First live event when initial state is unknown
- **WHEN** a bound source can establish the stream sequence but has no verified state
- **THEN** the destination accepts the sequence without sending a state notification or enabling control
- **AND** the first verified live transition reaches the bound consumer exactly once

### Requirement: Common room lookup
The extension library SHALL resolve a device's display room from its proxy when the platform provides GetRoomID and use the discovery room name when that API is absent or the lookup returns no usable room.

#### Scenario: Mixed controller versions
- **WHEN** a legacy controller exports a device to a newer controller
- **THEN** the source adapter can obtain its room and device labels without invoking an unavailable API
- **AND** a matching display label never grants access to another device

### Requirement: Shared light recovery and timing
The extension library SHALL implement the native light refresh callback and delegate whole-state reads to the selected transport. The base light library owns read deadlines. The shared timing collector SHALL keep bounded distributions per registered operation and leave messages and ordering unchanged.

#### Scenario: Stop with missing feedback
- **WHEN** the light library requests fresh state after a stop
- **THEN** the active transport requests the selected light's current state without issuing another control command

#### Scenario: Replay with diagnostics
- **WHEN** the same commands, level changes and gestures are replayed with diagnostics off and on
- **THEN** the same frames are delivered in the same order and level changes do not count as gestures

### Requirement: Shared revisioned catalog
Adapters SHALL share the versioned catalog envelope and validate complete revisions before publishing a new list. Each adapter SHALL define its own row schema and authorization.

#### Scenario: No change on refresh
- **WHEN** the producer recognizes the requested revision
- **THEN** it confirms the revision and counts without sending the rows again

#### Scenario: Interrupted refresh
- **WHEN** the pages contain different revisions or a duplicate identity
- **THEN** no partial list replaces the previous complete catalog

### Requirement: Shared setup picker
The extension template SHALL supply the device picker for both adapters, including room suggestions, filtering, edit retention and keyboard navigation.

#### Scenario: Fill empty destination rooms
- **WHEN** the installer fills empty rooms while some selected devices are filtered out
- **THEN** all selected devices without a room receive the choice and existing room choices are preserved
