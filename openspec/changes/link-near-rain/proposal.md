## Why
Near rain currently falls independently of surface splashes, and terrain sampling spends physics queries on ordinary ground.
## What Changes
Link the final flight, bounce and wet-film wave to a common world cell and cycle. Sample generated terrain directly. Reserve physics queries for structures and rocks.
## Impact
Render rig, generated terrain sampling and near rain only. Preserve distant precipitation, snow and Crest water.
