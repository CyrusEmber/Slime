---
owner_files:
  - scripts/config/beach_props.gd
  - scripts/config/biome_environment.gd
  - scripts/config/cargo_ball.gd
  - scripts/config/carry.gd
  - scripts/config/combat.gd
  - scripts/config/companions.gd
  - scripts/config/course_pickup.gd
  - scripts/config/definition.gd
  - scripts/config/den.gd
  - scripts/config/environment.gd
  - scripts/config/form_station_config.gd
  - scripts/config/furniture.gd
  - scripts/config/gait.gd
  - scripts/config/growth.gd
  - scripts/config/habitats.gd
  - scripts/config/habitats_entry.gd
  - scripts/config/harvests.gd
  - scripts/config/harvests_entry.gd
  - scripts/config/hunt.gd
  - scripts/config/kiln_config.gd
  - scripts/config/mainland_trees.gd
  - scripts/config/materials.gd
  - scripts/config/plants.gd
  - scripts/config/plants_entry.gd
  - scripts/config/props.gd
  - scripts/config/recipes.gd
  - scripts/config/recipes_entry.gd
  - scripts/config/region.gd
  - scripts/config/render.gd
  - scripts/config/rock_profile.gd
  - scripts/config/stone_profile.gd
  - scripts/config/structures.gd
  - scripts/config/structures_entry.gd
  - scripts/config/training_course.gd
  - scripts/config/water_evolution_config.gd
  - scripts/config/water_profile.gd
  - scripts/config/wildlife_rule.gd
---
# Typed configuration resources

Edit exported values in the Inspector. The definition resource converts fields into an isolated runtime snapshot with `to_row()`. Double underscores separate nested keys. For example, `body__radius_m` becomes `row.body.radius_m`. A preview must read the snapshot rather than assuming the resource exposes a dictionary called `body`.

World generation uses the environment, region, habitat, vegetation, prop and structure settings. Creatures use gait, hunt, wildlife and companion settings. Course, harvest, growth, cargo, recipes and form profiles provide the corresponding gameplay inputs. Keep per-instance state in the owning simulation.

Run `./verify.ps1 -Quick` for ownership and resource checks. Run `./verify.ps1 world_object species_board` for preview and binding changes.
