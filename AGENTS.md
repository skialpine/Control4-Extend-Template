# Project instructions

Before any work in this repository, read
[the shared instructions](template/resources/extend/agents.md) in full and
follow them. This file adds what is specific to this repository, and wins where
the two differ. In particular, never merge a pull request without a clean audit
of its final code commit.

# This template

- The files under `template/` are this repository's own code. The rule against
  editing template files covers the Finite Labs template here.
- Keep Home Assistant, project-to-project and other source-specific behavior out
  of `template/`. The project passes it in through an adapter.
- A change must not break a project that updates. Check the callers in
  Control4-HA and Control4-Extend-C4, or say in `CHANGELOG.md` what they must
  change.
- Run `make check` with `BASE` set to a checkout of the pinned Finite Labs
  release, as `README.md` describes.

# Releases

The release pull request (`release: v<version>`) also links each entry's pull
request and updates the version in `README.md`. Tag the commit that merges it.
Projects take changes only from a tag.
