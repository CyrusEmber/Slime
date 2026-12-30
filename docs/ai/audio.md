# Audio

For in-game triggers and regression checks see [runtime audio](../modules/audio.md).

Choose the one matching row. Stay with the requested cue or track. Do not open recordings, other scores, mix histories or production reports unless needed for that task.

For individual track documents, follow [《星火追风》](../design/music/fire.md). Lead with the current version, listening link and acceptance scope, then cover the musical idea, arrangement and lessons behind key choices. Include a timeline when useful. Keep only open questions with a listening test. Fold superseded auditions into the lessons and link to production instructions.

When reviewing music or discussing a proposed change, follow the [five discussion rules](../design/bgm.md#配乐讨论规则). Give an independent judgment, cite evidence from the current score, explain the expected benefit and possible loss, and distinguish musical principles from taste. If your recommendation changes, say what changed your mind.

For bowed strings and winds, follow the [phrase rendering rule](../design/music.md#弦乐与管乐的演奏规则) even for previews. Never slice notes from previous performances to build a new part. If the required sounds are unavailable, label a piano sketch or omit the part.

| Question | Start here | If needed |
|---|---|---|
| Contact sounds, surface materials and sample selection | [Sound effects design](../design/sound-effects.md) | `scripts/audio/impact_audio.gd` and `tests/test_impact_audio.gd` |
| Cue file, gain or distance | `python -B tools/ai_context.py audio surf` (replace surf) | `scripts/audio/sound_mix.gd` for live overrides |
| Playback trigger | Search the cue in `scripts/audio/course_audio.gd` or its named caller | Matching test in `tests/` |
| Dynamic game music | Relevant transition in `scripts/audio/adaptive_music.gd` | Track list in `assets/music/wanderer.json` |
| In-game editor | `scripts/audio/audio_editor.gd` | Persistence in `sound_mix.gd` |
| Board audition | Relevant endpoint in `tools/model_board.py` | Its caller in the requested HTML page |
| Composition | Named piece in [music design](../design/bgm.md) | Requested instrument or phrase only |
| Render or restore | Matching step in [production](../design/music.md#当前工程的导出与检查) | Matching entry in `production/music/sources.json` or the cue's render script |

Start with the affected check, e.g. `./verify.ps1 world_audio` for ambience or `./verify.ps1 adaptive_music` for music transitions. Include affected callers when editing shared mixing or playback. Playback work does not require rendering or rebuilding music. Git holds game audio, production recipes and explicitly accepted [album tracks](../design/music.md#专辑曲归档). Keep recordings, stems, alternate mixes and auditions local.
