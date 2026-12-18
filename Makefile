BASE ?= ../control4-driver-template

.PHONY: help template-renders check test
help:
	@echo 'make template-renders    Check all module combinations with no base checkout'
	@echo 'make check BASE=path     Test against the Finite Labs base, including upgrades and rollback'

template-renders:
	python3 tests/render.py

check:
	python3 tests/render.py --base "$(BASE)" --upgrades

test: check
