# Audio

Choose the one matching row. Stay with the requested cue or track. Do not open recordings, other scores, mix histories or production reports unless needed for that task.

| Question | Start here | If needed |
|---|---|---|
| Cue file, gain or distance | `python -B tools/ai_context.py audio surf` (replace surf) | `scripts/audio/sound_mix.gd` for live overrides |
| Playback trigger | Search the cue in `scripts/audio/course_audio.gd` or its named caller | Matching test in `tests/` |
| Dynamic game music | Relevant transition in `scripts/audio/adaptive_music.gd` | Track list in `assets/music/wanderer.json` |
| In-game editor | `scripts/audio/audio_editor.gd` | Persistence in `sound_mix.gd` |
| Board audition | Relevant endpoint in `tools/model_board.py` | Its caller in the requested HTML page |
| Composition | Named piece in [music design](../design/bgm.md) | Requested instrument or phrase only |
| Render or restore | Matching step in [production](../design/music.md#当前工程的导出与检查) | Matching entry in `production/music/sources.json` or the cue's render script |

Start with the affected check, e.g. `./verify.ps1 world_audio` for ambience or `./verify.ps1 adaptive_music` for music transitions. Include affected callers when editing shared mixing or playback. Playback work does not require rendering or rebuilding music. Keep only game-referenced audio and production recipes in Git. Recordings, stems, finished mixes and auditions stay local.
