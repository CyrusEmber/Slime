# Direct comparison

Use the CLI in SKILL.md. Skip the browser for image reviews. Read the PNG and report concrete differences in the requested region. Keep geometry and source media unchanged.

- For registered comparisons use explicit versions. Use `--a ref` for registered art or `--a glb` for a still projection. Default pair mode shows A left. Use overlay or diff only for aligned images. Keep warnings about design, pose, side, framing and calibration.
- For drafts use pair with a fresh output under the task scratch folder or a requested persistent evidence path. Verify view, side, pose, crop and lighting yourself. Matching dimensions alone cannot establish alignment. Report missing shots. Never substitute another revision or silently recapture.

Only when requested, start the model board with `python tools/model_board.py` and go directly to `/#model=<id>&part=<id>` (Hero01 assembly uses hero1/assembly). Verify the visible revision. For interactive 3D append `&mode=3d` and check A/B, side and mirror warnings. One mesh supports inspection only. A rest pose cannot certify clearance in motion.
