GODOT   ?= godot
BLENDER ?= blender

BLENDER_SCRIPTS := $(wildcard blender_scripts/generate_*.py)

.PHONY: assets import world test run clean

## Generate .glb models from the Blender scripts into assets/models/.
assets:
	@for script in $(BLENDER_SCRIPTS); do \
		echo "==> $$script"; \
		$(BLENDER) --background --factory-startup --python "$$script" || exit 1; \
	done

## Import all resources (glb, csv translations) headlessly.
import:
	$(GODOT) --headless --path . --import

## Rebuild building wrappers, main_world.tscn and its navmesh from tools/build_main_world.gd.
world: import
	$(GODOT) --headless --path . --script res://tools/build_main_world.gd

## Parse-check every script and run all headless tests.
test: import
	$(GODOT) --headless --path . --script res://tests/run_tests.gd

## Launch the game.
run:
	$(GODOT) --path .

## Remove the Godot import cache and generated translations.
clean:
	rm -rf .godot
	rm -f assets/i18n/*.translation
