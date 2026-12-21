## Why
Candidate renders currently replace game assets and make Git carry local review history.

## What Changes
Keep review data on the authoring machine. Make generation explicit and update adopted assets only on approval.

## Impact
Changes the board, model CLI, Hero1 exporter and Git index. Existing local files remain. No Git history rewrite or remote changes.
