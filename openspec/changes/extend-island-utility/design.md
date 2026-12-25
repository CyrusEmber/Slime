## Decisions

Use a shared LimboAI composite to register each child action with the meadow
selector once per actor. The tree stores scores and the species supplies
read-only eligibility checks. Only the winning child executes. Tree order breaks
ties. Initial scores preserve existing priorities, including the home-only roles.

Colony still prepares thermal responses, meals, jobs and nursery membership
before decisions. IslandOutpost still samples the player and advances the shared
cooldown before decisions, then resolves attacks. Neither preview may move an
actor, reserve a resource or advance a timer.

The porch guard inherits the resident tree. Renew its alarm only in the alert
action. The mill household directly registers its daily routine, investigation,
warning, flight and shelter with the resident's selector. Sample the player and
advance exposure once, then let sustained sight interrupt investigation.

## Meadow animals

Keep one selector per animal and dispatch the winner through the same manual
LimboAI composite. Roaming animals share one tree. Species recipes supply the
reaction and rest names, and distance increases the reaction score. Only the
terrace fox gets a hunting callback. The contested rabbit uses a separate tree
on its existing pose node with Foraging as its owner. Its pickup and timers stay
in Foraging. Active groups still sense together before any member moves.

## Risks

All eligible branches are considered even during interruptions. Skip sight
queries while incapacitated. Check that recovery and growth finish their step
without a second action, and that another actor's selection stays independent.
