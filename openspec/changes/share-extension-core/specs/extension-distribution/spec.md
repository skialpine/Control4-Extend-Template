# Spec Delta

## Purpose

Let each integration adopt shared behavior on its own release schedule.

## ADDED Requirements

### Requirement: Independent upgrades
Each consumer SHALL build from a verified pin without a sibling checkout or changes to upstream copies.

#### Scenario: Upgrade one integration
- **WHEN** Extend selects a newer release
- **THEN** Control4-HA builds unchanged and a mismatched shared file fails verification

### Requirement: Separate Copier ownership
Consumers SHALL keep independent answers and pins for both templates. An update SHALL preserve files outside the selected template.

#### Scenario: Add extensions to an existing base
- **WHEN** a maintainer renders the extension into a verified base
- **THEN** the original answers, libraries, build files and driver code remain unchanged
- **AND** extension choices and revision are recorded in `.copier-answers-extend.yml`

#### Scenario: Upgrade the base alone
- **WHEN** the Finite Labs version changes
- **THEN** the extension answers and generated extension files remain unchanged

### Requirement: Reproducible module selection
A tagged release SHALL render selected modules, dependencies and matching tests and resources. Examples and render fixtures SHALL stay outside consumer output.

#### Scenario: Remove optional button support
- **WHEN** a fixture changes from button support to endpoint state alone
- **THEN** its generated file set matches a clean minimal render and preserves the consumer adapter

### Requirement: Shared behavior from first use
Reusable behavior missing from Finite Labs SHALL ship with its tests in the extension template even when only one consumer initially selects it.

#### Scenario: Another adapter needs raw button classification
- **WHEN** a second consumer selects the same button module
- **THEN** it can classify raw edges without importing any code from the first consumer
