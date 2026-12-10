# Spec Delta

## ADDED Requirements

### Requirement: Seeded recipes generate reusable prop Mesh variants

Grass, stone and tree recipes SHALL generate Mesh variants from a seed and variant index. Placements using the same variant SHALL reuse its Mesh resources within the scene build.

#### Scenario: The same recipe is rebuilt
- **WHEN** the same seed, recipe and variant index are built twice
- **THEN** the generated geometry matches

#### Scenario: Two variants are placed repeatedly
- **WHEN** placements use both variants of a grass, stone or tree recipe
- **THEN** the variants differ in geometry and placements using the same variant share its Mesh resources

#### Scenario: A prop recipe is invalid
- **WHEN** a recipe has an invalid field or refers to an unknown material id
- **THEN** validation reports the recipe id and field before creating a batch

#### Scenario: JSON contains whole-number recipe fields
- **WHEN** the recipe loader receives JSON with valid whole-number seed, variant count and blade count fields
- **THEN** it accepts the values and uses them as integers

#### Scenario: A recipe exceeds its geometry limit
- **WHEN** a recipe requests more than 16 variants or a grass recipe requests more than 64 blades per tuft
- **THEN** validation reports the recipe id and field before generating any mesh

### Requirement: Props batch by Mesh variant part and material

Each populated pair of Mesh variant part and material id SHALL use one `MultiMeshInstance3D` per batch build. Each part of a multi-part prop SHALL inherit the same placement transform. The batch builder SHALL create rendering nodes only. The caller owns all physics bodies and collision shapes.

#### Scenario: Multiple rules use the same stone
- **WHEN** two placement rules emit instances of the same stone variant and material
- **THEN** their placements appear in the same batch

#### Scenario: Palms use separate surface materials
- **WHEN** a palm variant uses a trunk and a crown Mesh
- **THEN** the two batches use their respective materials and match each palm's trunk and crown transforms

#### Scenario: Rendering is built without a physics caller
- **WHEN** placements are sent directly to the batch builder
- **THEN** no physics bodies or collision shapes are created

### Requirement: Instance data controls prop appearance

The batch builder SHALL support instance tint and shader custom data while sharing one material resource per material id within the scene.

#### Scenario: Grass tint varies within a batch
- **WHEN** two grass placements use the same Mesh and material with different tints
- **THEN** the batch carries both tints and the respective grass instances show the configured difference in a Forward+ render

#### Scenario: Grass shader consumes custom data
- **WHEN** a grass instance is rendered with custom data x at 0 and 1, holding mesh, material, tint and lighting fixed
- **THEN** the same grass pixels darken at 1 while the instance keeps the same material resource
