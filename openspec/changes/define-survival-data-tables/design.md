# Survival data and model boundaries

## Source of truth

Collect item resources from `data/items/` and read the other tables from JSON arrays. Each row has a stable ID. Arrays preserve duplicate IDs for diagnostics. Resolve references once at survival startup. Validate before replacing the shore player. A failed load leaves the earlier routes available.

| Source relative to `data/tables/` | Key fields in addition to ID | Owns |
|---|---|---|
| `../items/**/*.tres` | label, category, description, tags, mass_kg, radius_m, buoyancy_density, nutrition, model_id, mesh_key, icon, tint | Item properties and inventory presentation |
| `plants.json` | model_id, harvest_id, growth_seconds, regrow_seconds | Growth cycle and yield reference |
| `harvests.json` | outputs keyed by item ID with integer counts, primary_item_id for multiple outputs, collection rule | Display, grant and depletion behavior |
| `habitats.json` | plant_id, anchors, renewal, optional harvest_id and regrow_seconds | Distribution on the existing island |
| `recipes.json` | process, inputs, retained tools, medium, required_work, priority, output | Conditions, costs and yield |
| `structures.json` | model_id, costs, prerequisites, behavior, capacity or plant_id and harvest_id | Construction, storage, feeding and cultivation |

`data/visuals/models.json` exposes the model ID, representation, primitive shape and color, or a shared pickup reference. The playable catalog supports `primitive` and `shared`. Reject other representations and undeclared asset paths until the art change supplies a validated adapter. Each row selects one representation. This change validates links and exposes gameplay state. Gameplay owns temporary primitive bindings for play and tests. These are not production registrations. Replace the representation under the same ID only after art approval. [The model change](../produce-survival-models/design.md) owns the approved art, production entries and production workflow.

### Example join

The normalized item row and its model binding illustrate the runtime join. Edit the item in [berry.tres](../../../data/items/berry.tres). The full inventory of planned rows is in [content.md](content.md).

```json
{
  "items": [
    {"id":"berry","label":"Sunberry","category":"Fruit","description":"Eat it to grow or leave it in the bowl for a young slime.","tags":["organic","fruit","bowl"],"mass_kg":0.05,"radius_m":0.145,"buoyancy_density":0.72,"nutrition":10,"model_id":"item_berry","mesh_key":"berry"}
  ],
  "models": [
    {"id":"item_berry","representation":"pickup","meshes":{"berry":"berry"},"color":"#ff953d"}
  ]
}
```

Keep the nominal collider on the item. A renderer may fit the same berry to a branch, a mouthful, the existing internal shader or a bowl. It cannot change the mass, reach, collision or reward. A harvested berry and a berry still on the branch share an appearance. A berry bush is a separate plant type.

## Runtime responsibilities

1. **Catalog.** Parse all rows, check uniqueness within each table, positive physical values and durations, nonnegative nutrition, valid counts, known behaviors, supported visuals, resource paths and every cross-reference. Reject cyclic construction prerequisites and ambiguous recipes. Publish a complete read-only catalog only after validation. Report table, row ID or index, field and faulty value.
2. **Instances.** Track live owner, transform and quantity per item, remaining output and regrowth clock per plant, batch progress per body, and contents or growth per facility. No shared mutable state in catalog rows. Persistence across launches is a separate decision.
3. **Transfers.** Reuse inventory slot, volume, reach and load checks. A transaction checks inputs and destination first, then applies one change and publishes one inventory update. A reserved serving, a visible fruit and a carried pickup cannot create duplicate food.
4. **Processing.** Sample motion, contacts and medium from the current body. Match eligible recipes by data. Resolve shared inputs by explicit priority and stable instance order. Reserve no additional ingredients across ticks. Revalidate identity at completion. Cancel work on lost ingredients or tools, never consume partial inputs. Use simulation time and ignore paused frames. No hotkey, manual target selection or crafting screen.
5. **Presentation.** Read state from instances. Share the mesh or shader definition and vary per-instance parameters only. Reuse the same model across growth, damage, maturity, harvest, storage and transfer. Icons and internal projections need no extra mesh. Existing terrain, characters, kiln and outpost retain their models.

## Source and accounting rules

- A habitat uses the plant's harvest unless it overrides the reference. Each anchor is an instance. Individual cycles begin on depletion, including the contested bush. Shared quotas use a periodic clock per habitat and count loose items including releases and death drops. Exclude the contested fruit, carrier, leaf and fruit attached to independent plants. Wild fungi yield two separately collectible items and renew after both leave. The bed explicitly selects its plant and mushroom-only harvest.
- One nutrition point equals 0.01 volume. Validate consumed input totals against the result at load time. The ordinary shell accepts one batch of berries or pulp. Its balance transfers in place to the pool. Retain excess pool nutrition at the cap. The ordinary bowl keeps its original final-meal behavior.
- A pod harvest carries a pending delivery flag through storage and conversions. Clear the flag on arrival or successful deposit of that item at the shell or pool, whichever comes first. Ordinary berries cannot confer credit.
- Whole physical items occupy one slot each. Validate combined inputs and tools, and each facility cost, against the shared carry slot limit. Match disjoint batches each tick in descending priority and stable bag order. Incompatible forms suspend progress. Leaving the bag cancels it, even for a same-frame return.

## Migration and ownership

| Work | Primary files or boundary | Dependency |
|---|---|---|
| Catalog and validation | Proposed tables, loader and data checks | Establish IDs and test fixtures first |
| Item and container transfer | `resources.gd`, inventory HUD, cargo state | Catalog |
| Habitat and harvest | Island course, `colony.gd`, `foraging.gd`, `resonance.gd` | Atomic transfers |
| Processing | `body_processing.gd`, cargo physics and the progress values consumed by the cargo view | Item ownership and body samples |
| Home | `homestead.gd`, facility state and companion feeding | Harvest and recipe outputs |

Migrate Sunberry first. Replace the inline definition in `data/phase_three.json` only after parity checks. Reuse shared Phase 1 and 2 item definitions via the inventory adapter. Keep only one authoritative value per property. Existing experimental garden and processing code needs reconciliation with these rules before acceptance. Do not treat its hardcoded inputs or key bindings as approved behavior.

## Decisions for playtesting

The first trial uses existing item slots and configurable whole batches to test the loop. The counts in the content plan are tuning suggestions. A later continuous-mass design may replace the unit representation without changing the model binding. Review crop identity, yield, work thresholds, facility costs and the harvest-to-home pace with the player before expanding the catalog.
