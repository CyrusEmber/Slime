---
owner_files:
  - scripts/audio/game_audio.gd
  - scripts/audio/virtual_voices.gd
  - scripts/audio/course_audio.gd
  - scripts/audio/shore_audio.gd
  - scripts/audio/impact_audio.gd
  - scripts/audio/primitive_jump_audio.gd
  - scripts/audio/impact_resonance.gd
  - scripts/audio/adaptive_music.gd
  - scripts/audio/sound_mix.gd
  - scripts/audio/audio_editor.gd
  - scripts/audio/bus_mixer.gd
  - scripts/audio/mix_dynamics.gd
  - scripts/audio/mixer_panel.gd
  - data/GameAudio.tres
---

# 运行时声音

[声音工作入口](../ai/audio.md)用于找音源和制作流程。修改默认音色、距离和增益时从 [GameAudio.tres](../../data/GameAudio.tres) 开始。

## 触发与生命周期

- [CourseAudio](../../scripts/audio/course_audio.gd) 随关卡存活。换身体时清除接触历史，保留唯一的[自适应配乐](../../scripts/audio/adaptive_music.gd)。`transformed` 表示换形成功，`form_changed` 还会在成长、受伤和出生时触发。
- 软体摩擦取每千克摩擦功、径向应变率和接地比例变化。以局部摩擦力大小之和乘底层点平均切向位移限制摩擦功，避免把静摩擦抵消的位移算成滑动。休眠、离地或浸水时淡出。硬体滚动只采接地速度。
- 游泳取相对水流的水平运动和水下腹部速度，水下循环还跟随竖向速度。交叉淡化允许划水时短暂下沉身体半径的 20%。
- 蓄力跟随有支撑的进度。硬体先判破墙，软体撞击要求减速且邻近墙壁。受伤要等体积修改成功，致死和出界使用居中的死亡与复活音。采集、战斗和建造只在成功时发声。
- 营火和着火角色各有空间循环，燃烧植被只播放最近的一处。雨、风和雪受天气与遮蔽影响。

## 编辑与验证

- F3 → Audio opens the live editor. `sound_mix.gd` binds preview and game voices by cue, preserving the speed and impact modulation when a trim changes. The F5 game loads local file paths and trims from `user://slime_audio.json`. Headless checks use the project defaults. Run `./verify.ps1 audio world_audio event_audio action_audio body_audio weather_atmosphere`.
- F3 → Audio → Bus mixer controls the [native bus layout](../../default_bus_layout.tres). `bus_mixer.gd` owns monitoring and three presets in `user://slime_mixer.cfg`. `CourseAudio` feeds movement, submersion, menus and impacts to `mix_dynamics.gd`. Its offsets clear on respawn and exit. See [mix settings](../design/sound-effects.md#f3-混音台) and run `./verify.ps1 audio_mixer adaptive_music action_audio`.

- 接触、睡眠与压缩用 `./verify.ps1 shore_rest xpbd_player`。
- [海岛配乐](../design/music/adaptive.md#f5-海岛试玩)用 `./verify.ps1 adaptive_music world_audio`。
