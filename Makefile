GODOT   ?= godot
BLENDER ?= blender
SHELL   := /bin/bash
TEST_LOG := .godot/test.log
TOUR_OUT ?= $(CURDIR)/.godot/tour

BLENDER_SCRIPTS := $(wildcard blender_scripts/generate_*.py)

.PHONY: assets audio import world test tour run clean

## Generate .glb models from the Blender scripts into assets/models/.
assets:
	@for script in $(BLENDER_SCRIPTS); do \
		echo "==> $$script"; \
		$(BLENDER) --background --factory-startup --python "$$script" || exit 1; \
	done

## Synthesize the ambient, voice and effect sounds into assets/audio/ (Python stdlib only).
audio:
	python3 tools/generate_audio.py

## Import all resources (glb, csv translations) headlessly.
import:
	$(GODOT) --headless --path . --import

## Rebuild building wrappers, main_world.tscn and its navmesh from tools/build_main_world.gd.
world: import
	$(GODOT) --headless --path . --script res://tools/build_main_world.gd

## Parse-check every script and run all headless tests; engine or script errors printed
## while the tests run (e.g. a runtime SCRIPT ERROR in a scene) also fail the target.
test: import
	@set -o pipefail; $(GODOT) --headless --path . --script res://tests/run_tests.gd 2>&1 | tee $(TEST_LOG)
	@if grep -qE "SCRIPT ERROR|^ERROR:|USER ERROR" $(TEST_LOG); then \
		echo "Engine errors were printed during the tests (see $(TEST_LOG))."; exit 1; fi

## Windowed GDD §7 walkthrough: prints PASS/FAIL checks, saves screenshots to TOUR_OUT.
tour: import
	$(GODOT) --path . --resolution 1280x720 --script res://tools/visual_tour.gd -- --out=$(TOUR_OUT)

## Launch the game.
run:
	$(GODOT) --path .

## Remove the Godot import cache and generated translations.
clean:
	rm -rf .godot
	rm -f assets/i18n/*.translation
