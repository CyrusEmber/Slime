# 配乐制作工具

新曲从[制作流程](#制作流程)开始，配器时[按音色选音源](#按音色选音源)，交付前核对[导出与检查](#当前工程的导出与检查)。

## 文件管理

见[制作环境与原始录音校验清单](../../production/music/sources.json)。

[水、石、火的制作设计与还原步骤](music/element-themes.md)对应清单中新增的七条独奏录音。石与火第 03 版仍使用第 01 版的巴松与小提琴原件。

Git 同步游戏引用的音频、已验收并指定归档的原声专辑曲和制作资料（脚本、乐谱、参数、署名、音色目录）。原始录音、分轨、其他混音和试听对照保留在本机，跨电脑前另行备份。

默认成曲为 OGG Vorbis 可变码率，制作检查用 `--lossless` 生成本机 FLAC 基准。游戏运行无需这些基准。重新混音读取独奏和对齐分轨，导出游戏配乐需要本地无损分轨和 Salamander 采样。完整复核前先恢复与原制作版本匹配的基准。

### 版本迭代与本机空间

从仓库根目录运行 `python -B tools/music_production.py audit`。加 `--details` 查看每一步的输入与未登记的音频路径。统计范围为 `output/bgm`，另列本机缓存和复核目录。工具读取《星火追风》18 版重建配方、水主题 A27–A28 的依赖和制作清单中的原件哈希。未登记的文件一律保留。缺失的临时分轨可按报告中的阶段重做。

新曲目可参照[水主题配方](../../production/music/water.py)，按依赖顺序为完整演奏、混音、收尾分别声明 `Stage`，列出实际读取的谱面、脚本、录音、音源库和输出。所有输出都写入独立工作目录，交给[共用工具](../../production/music/shared.py)按输入内容、命令和环境版本校验缓存。分轨与混音分开，单改收尾时不重录乐器。不同配方请使用独立的缓存目录。

- **迭代中**可加 `--cache`，在 `production/.local/music-cache/water-28/` 每个阶段只存一份压缩结果。工具从 MuseSampler 的 `.config` 读取音色目录，缺少配置时使用用户目录下的 `Muse Hub/Instruments`。每次构建只对本次需要的音色包计算一次内容摘要。更新 Muse Strings 或 Muse Woodwinds 会重录使用该包的声部，更新 MuseSampler 会重录两类声部。缓存损坏会重做，也可用 `--fresh --cache` 强制刷新。单做一个声部可用 `--stage a27-crossing --cache`。具体命令见[水主题复核](music/water.md#制作与复核)。
- **结束迭代**先运行 `python -B tools/music_production.py clear-cache` 查看清单，再加 `--apply` 仅清除已登记阶段的 ZIP。不会清除复核版本和原始分轨。
- **整理旧版**可在 Windows NTFS 上运行下方试压命令。仅处理[历史目录清单](../../production/music/storage.py)中的 WAV，逐个试压并核对 SHA-256。确认后在 `--scratch $scratch` 后加 `--apply`，对有收益的文件启用透明压缩并再次校验。保留原路径与音频格式。单个文件可用 `compact.exe /U 文件路径` 解除压缩。

```powershell
./tools/with-temp.ps1 {
    param($scratch)
    python -B tools/music_production.py compact --scratch $scratch
    if ($LASTEXITCODE) { throw '旧版试压失败' }
}
```

## 专辑曲归档

**[《星火追风》18](../../output/bgm/dawdreamer/fire-18/fire-18.mp3)** · 火史莱姆正式 BGM · 2:00 · 48 kHz 双声道 MP3，256 kbps · −19.50 LUFS，−4.09 dBTP。[时间表与编曲选择](music/fire.md) · [音源署名与校验值](../../output/bgm/dawdreamer/fire-18/CREDITS.txt) · [重建脚本](../../output/bgm/dawdreamer/fire-18/rebuild.py)

18 版为正式曲目，[13 版](../../output/bgm/dawdreamer/fire-13/fire-13.mp3)和 [16 版](../../output/bgm/dawdreamer/fire-16/fire-16.mp3)保留为历史归档。归档独立于游戏播放逻辑。[资源检查](../../tools/check_resources.py)用路径和暂存内容的 SHA-256 核对三份原件。已安装旧版提交钩子的工作区在更新后运行 `python -B tools/install_resource_guard.py`，刷新本地检查脚本。

### 从乐谱还原《星火追风》

在仓库根目录运行下列 PowerShell 命令。18 版复核环境为 Python 3.12.14、NumPy 2.5.5、imageio-ffmpeg 0.8.2（FFmpeg 9.0.2），另需 `production/.local/instruments/` 下的 Salamander 与 ganjo-main。MuseScore Studio 4 需安装 Muse Strings 和 Muse Woodwinds。软件和音源库需在本机另行准备。

```powershell
./tools/with-temp.ps1 {
    param($scratch)
    python -B output/bgm/dawdreamer/fire-18/rebuild.py (Join-Path $scratch 'album') --musescore 'C:/Program Files/MuseScore 4/bin/MuseScore4.exe'
    if ($LASTEXITCODE -ne 0) { throw '专辑曲重建失败' }
}
```

脚本把所需配方与乐谱复制到新目录，按完整声部重录，运行结束后临时目录自动清理。省略 `--musescore` 时读取已有的八份本地 WAV 和对应的音源报告。要保留新导出，可将目标指定为独立的新目录。验收原件只用于比对。历史版可用 [13 版重建脚本](../../output/bgm/dawdreamer/fire-13/rebuild.py)单独还原。

| 步骤 | 使用的制作材料 |
|---|---|
| 弦乐与木管 | 09 的第二小提琴和第二大提琴、12 的第一大提琴、15 的单簧管和第一小提琴、中段接力的两条演奏、尾声单簧管。核对 Muse Strings 104、106 和 Muse Woodwinds 127。 |
| [15 版混音](../../output/bgm/dawdreamer/fire-15/mix.py) | 合并完整乐句与伴奏，单簧管提高 1.5 dB，班卓琴降低 2 dB 并柔化起音。生成中间 FLAC，保留尾声 A、C、D 回应。 |
| [16 版分段混音](../../output/bgm/dawdreamer/fire-16/mix.py) | 仅调整班卓琴。下列区间恢复自然起音，电平相对未处理的班卓琴分别为 0:12–0:24 和 0:52.5–0:54 −1.5 dB，1:00–1:12 −3.5 dB，1:12–1:24 −2 dB。其余区间保持 15 版。 |
| [17 版空间混音](../../output/bgm/dawdreamer/fire-17/mix.py) | 恢复全曲自然拨弦，按 16 版乐句校准强弱。反射相对直达声的电平为班卓琴 −0.5、单簧管 −1、小提琴 −3、大提琴 −7 dB。铃片单独加早期反射。 |
| [18 版定稿](../../output/bgm/dawdreamer/fire-18/mix.py) | 沿用 17 版的混响与音量曲线。以右减左计，班卓琴直达声 +3.5、单簧管 −1、第一和第二小提琴各 +1.5、−1.5 dB，大提琴居中。两把小提琴共用 2–5 kHz 动态均衡，最大衰减 1.8 dB。 |
| 复核 | 在独立目录依次重建 16、17、18 版，检查时长、响度、真峰值、单声道兼容性和尾音。归档时用八份本地录音重建，最终 MP3 的 SHA-256 与验收原件一致。软件或音源版本变化可能造成差异。 |

## 制作流程

1. **写谱与编曲**　用 Python 安排声部、速度和拍点。MIDI 传递音符，MusicXML 保留大提琴的连弓、力度和分句。做过的改动要保留在生成脚本里，避免下次写谱覆盖手改的乐谱。
2. **分别渲染**　《初生》和《远行》使用 Salamander 钢琴采样。MuseScore Studio 用 MuseSounds 渲染独奏大提琴、两种吉他与鼓组。《远行》的电贝斯由 [DawDreamer](https://dirt.design/DawDreamer/) 加载 Ample Bass P Lite II 演奏，电子声部由 NumPy 生成，班卓声部取自 Ganjo 采样。
3. **合轨与试听**　用 Python、Pedalboard 和 SoundFile 对齐、处理空间并输出成曲。看板用 Web Audio 在同一时钟播放各轨。先独听换音，再听合奏中的交接，最后边走边听。见[改动从哪里开始](music/adaptive.md#改动从哪里开始)。

### 弦乐与管乐的演奏规则

**弓弦与管乐按完整乐句演奏。试听小样、配器对照和成曲都禁止从旧独奏 WAV 中截取单音、移调、拼接或重做包络来演奏新谱。** 起弓、换弓、换气和音与音之间的过渡都属于演奏的一部分。均衡器只能改变音色，无法补回被剪掉的演奏细节。

1. **沿用原谱**时，可以直接重混已经认可的完整录音，保留起音、休止和尾音。允许截取连续乐句作试听对照。Salamander 钢琴、Ganjo 拨弦等专用采样库仍按各自的制作流程使用。
2. **改旋律、节奏或奏法**时，把分句、连弓、断奏、力度和呼吸写进 MusicXML。用 MuseScore Studio 4 和对应的 MuseSounds 音源重新渲染改动声部，保留 WAV 和实际音源报告。也可以录制完整演奏。
3. **先查音源，再听独奏。** 核对乐器轨实际使用的音源与独奏型号。乐器轨回退到 MS Basic 时，不作为 MuseSounds 试听交付。独听起音、换音、长音和收尾，再放回合奏检查。文件校验与响度检查不能代替听感验收。
4. **本机缺少软件或音源**时，明确列出缺项，保留乐谱。可以用钢琴草稿判断旋律与和声，注明代奏或省略了哪些声部。已有分轨可继续重混。

《星火追风》的音色参照为[小提琴原始独奏](../../output/bgm/dawdreamer/stone-fire-01/fire-lead.wav)和[大提琴原始独奏](../../output/bgm/dawdreamer/stone-fire-03/cello-lead.wav)。两者均已通过试听。复现火属性弦乐需 Muse Strings，单簧管需 Muse Woodwinds。具体音色见制作清单。

## 当前工程的导出与检查

从项目根目录运行。下表按依赖顺序列出已有入口，命令会覆盖同名产物。只运行改动涉及的步骤。工程依赖本机 `production/.local/instruments` 下的 Python 包、Salamander、Ganjo 和贝斯插件，以及 MuseScore 和相应音源。音源、处理及署名见[基础版记录](../../output/bgm/dawdreamer/Island-01/CREDITS.txt)与[三版记录](../../output/bgm/dawdreamer/Wanderer-ABC/CREDITS.txt)。

| 阶段 | 现有入口 | 交接时检查 |
|---|---|---|
| 大提琴谱 | [Island-01/render.py](../../output/bgm/dawdreamer/Island-01/render.py) 加 `--score` | 只生成 `Cello.musicxml`，仍读取旧 O5 乐谱的文件头。参照[独奏导出示例](#复现-muse-strings-独奏)在 MuseScore 导出 `Cello.wav` 和 `tracks.json`，核对 Violoncello (Solo) |
| 两首基础成曲 | 同一脚本不加参数做两首，`--only birth` 或 `--only wanderer` 单做一首。只更新大提琴用 `--only cello` | 生成 Birth、Wanderer 的 MIDI 和 OGG，以及《远行》的 Piano、Strings、Bass、Sky、Shore 浮点 WAV。后续读取的是已对齐的 Strings，原始 Cello 仍供重混使用 |
| 新增乐器 | [Wanderer-ABC/render.py](../../output/bgm/dawdreamer/Wanderer-ABC/render.py) 加 `--score` | 生成 Steel、Clean、Kit 的 MIDI。用 MuseScore 的 MuseSounds 配置分别导出同名 WAV 与 JSON，检查 Acoustic Steel Picked、Electric LP - Clean、Big Kit |
| 固定配器 | 后一脚本不加参数做三版，也可用 `--only A`、`--only B` 或 `--only C` | 分别输出 A-Field、B-Starlight、C-Horizon。只更新联听时用 `--only ABC`，读取当前工程内的三份成曲，剪出第 25–32 小节 |
| 动态配器 | 后一脚本加 `--lab` 做全部分轨，或用 `--layer clean` 只更新清音电吉他 | 单轨模式只写一份 FLAC。电子三轨共用合成过程。打开[看板](../../model-board.cmd)的「动态配乐」，试 B 加大海、奔跑转驻足、预约展开后取消 |
| 同步交付 | 后一脚本加 `--all` | 一次写出三版、联听、三份伴奏 MIDI 与 12 条实验室分轨。单独改成曲后，联听和实验室需按需更新 |

两个脚本都支持 `--out 目录`，只改变写入位置，原始录音仍从项目读取。后一脚本的 `--base 目录` 可指定另一套完整的五条基础分轨。

**一份曲谱数据。** [远行曲谱](../../output/bgm/dawdreamer/wanderer.json)统一速度、和声进行、首拍、段落和时长。两份制作脚本和看板读取同一份数据。钢琴与吉他保留各自的和弦排列，改曲式时仍要检查手写的旋律和力度曲线。段落编号从 0 开始，按 4/4 拍编写，小节总数取自和弦数量。当前演奏和跳段按 40 小节设计。

《初生》和《远行》的随机演奏细节互不影响。只改伴奏时可复用五条基础分轨，跳过贝斯插件。完整导出时，成曲和实验室共享伴奏处理，然后分别做母带和实时混音。C 版木吉他的力度与声像继续单独保留。三版联听从完成的 WAV 自动剪出，保留原来的起音、尾音和段间停顿。

### 怎样验证重构没有改变声音

在项目根目录运行[比对工具](../../tools/check_wanderer.py)。默认复用已有基础分轨，验证谱面、单轨、B 版和整体输出。加 `--full` 会重做两首基础版，用新分轨继续渲染三版与实验室。完整检查需要本机贝斯插件能读取音色库。若贝斯输出静音，检查会失败，不能用静音替代原录音。

```powershell
./tools/with-temp.ps1 {
    param($scratch)
    python -B tools/check_wanderer.py $scratch --full
    if ($LASTEXITCODE) { throw 'Audio comparison failed' }
}
```

比对基准是项目内当前文件，先检查再覆盖。工具检查各模式实际写出的文件集合、谱面字节、音频格式和所有解码样本，允许浮点 WAV 文件头的时间戳不同。它不重新录制 MuseScore 原始独奏，也不替代游戏内的试听。纯流程改动须保持所有解码样本一致。主动改编时只允许预期声部和依赖它的版本发生变化，试听通过后再更新项目文件。

**核对范围**　检查两份脚本、四份音源报告、9 份制作 WAV 和 18 份 FLAC。文件均为双声道，样本数值有限，采样峰值低于满刻度。MuseScore 的四条原始录音是 44.1 kHz，时长各异。混音时转成 48 kHz，保留开头休止，按谱面对齐。共用分轨已经含有 0.48 秒首拍偏移，不能再加一次。《远行》五条基础分轨与十二条实验室分轨均为每声道 5,568,000 帧，时长 116 秒，含尾音。长度相同仍需听第 1、9、17、25、33 小节的重拍与交接。

**容量和适用范围**　看板的 12 份 FLAC 合计约 35.7 MiB。按 48 kHz 双声道、每样本 4 字节计算，全曲全部解码约占 510 MiB，尚未计入浏览器额外开销。实验室用这部分内存换取任意独奏与即时切换。

### 游戏版音乐导出

在项目根目录运行[导出脚本](../../tools/export_music.py)。先更新需要改动的实验室分轨，再执行下列命令。它重做《初生》的纯音乐，跳过《远行》的 Shore，生成 12 份不循环的 48 kHz 立体声 Ogg Vorbis 及一份来自共享曲谱的段落表。让项目编辑器完成导入后再按 F5。

```powershell
./tools/with-temp.ps1 {
    param($scratch)
    python -B tools/export_music.py $scratch
    if ($LASTEXITCODE) { throw 'Music export failed' }
}
```

游戏内[配乐播放器](../../scripts/audio/adaptive_music.gd)用一个 AudioStreamSynchronized 同步《远行》的 11 个声部。静音声部仍随拍解码，环境声由海岛提供。当前两曲 Ogg 共约 18.3 MiB，这是压缩文件大小。目标硬件仍需检查解码负载与内存。用 `./verify.ps1 adaptive_music world_audio` 检查实机入口、音频信号、段落与环境声，再按[试玩步骤](music/adaptive.md#f5-海岛试玩)听一遍。

**音效另走一条路径**　风与浪来自游戏现有的 `wind.ogg`、`surf.ogg`。起跳、落地等短音效由[音效脚本](../../assets/audio/make_audio.py)按材质生成多个变体和随机播放资源。它的 `--preview` 会额外输出干声试听，同时仍会写入游戏资产。单纯比较听感时优先用看板「音效对比」，避免重写游戏文件。

## 已用过的工具

| 工具 | 在项目里做什么 |
|---|---|
| Python 3.12 | 运行制作脚本，安排声部、速度、力度和演奏时机。 |
| Mido 1.3.3 | 早期大提琴工程读取 MIDI。3152 工程在 `render.py` 中写谱，导出分轨 MIDI。 |
| MuseHub | 安装与管理 MuseScore Studio、Muse Strings。 |
| MuseScore Studio 4 | 读取弦乐谱，按连弓与力度标记渲染，导出 WAV 和实际音源报告。 |
| NumPy 2.3.5 | 处理采样波形，调整音高、音符衔接、渐强渐弱和揉弦。 |
| SciPy 1.16.3、SoundFile 0.14.0 | 3152 工程用 SciPy 做信号滤波，用 SoundFile 读写音频。 |
| DawDreamer 0.9.0 | 作为音频工作站引擎，接收各声部音频，调节比例、添加混响，离线渲染立体声。 |
| Faust | 早期电子小样用它合成音色。3152 的电子声部由 NumPy 生成，DawDreamer 内置的 Faust 处理器负责总线滤波。 |

## 按音色选音源

DawDreamer 负责把各轨声音组织起来。要做出自然的弦乐和钢琴，先选真实乐器录音，再用脚本控制演奏细节。做电子音乐时直接设计合成音色，避免用简单波形勉强模仿原声乐器。

| 需要的声音 | 已验证的做法 | 工作区示例 |
|---|---|---|
| 独奏大提琴 · 首选 | [Muse Strings](https://www.musehub.com/muse-sounds/muse-strings) 的 `Violoncello (Solo)`。按乐句划分连弓，在换弓处留出呼吸。其他弦乐可从同库试起，逐件试听。 | [新旧联听](../../output/bgm/dawdreamer/O5-cello-AB/A-B.ogg) · [试奏谱](../../output/bgm/dawdreamer/D-life-02/O5-cello-legato.musicxml) |
| 大提琴 · 旧工程 | [Karoryfer × bigcat Cello](https://shop.karoryfer.com/pages/free-karoryfer-x-bigcat-cello)，Kamila Borowiak 演奏。按力度和弓向选录音，用脚本控制单音衔接。保留用于复现早期作品。 | [固定力度](../../output/bgm/dawdreamer/vespers-flat.ogg) · [加入演奏处理](../../output/bgm/dawdreamer/vespers-celli.ogg) |
| 钢琴 | [Salamander Grand Piano](https://github.com/Tonejs/audio/blob/master/salamander/README)，Alexander Holm 录制的 Yamaha C5。使用时保留 [CC BY 3.0 署名及处理说明](../../output/bgm/dawdreamer/CREDITS.txt)。 | [双手 MIDI](../../output/bgm/dawdreamer/slime-piano.mid) · [钢琴试听](../../output/bgm/dawdreamer/slime-piano.ogg) |
| 电子乐 | 用 Faust 合成主旋律、低音、琶音和鼓，随时间改变泛音强度。无需另找乐器采样。 | [电子试听](../../output/bgm/dawdreamer/slime-electronic.ogg) |

## 大提琴音色对比

[连续试听 A → B](../../output/bgm/dawdreamer/O5-cello-AB/A-B.ogg) · [A 旧版 Karoryfer](../../output/bgm/dawdreamer/O5-cello-AB/A-Karoryfer.ogg) · [B 新版 Muse Strings](../../output/bgm/dawdreamer/O5-cello-AB/B-MuseStrings.ogg)

取《生命之歌》O5 第 33–38 小节，108 BPM。两段均为 48 kHz 立体声，响度对齐至 −19 LUFS，B 从第 14.25 秒开始。重点听第三小节 A2 → E3 → C3 → B2 的连续换音，以及下一小节 E3 → F♯3 后的长音。

**试听决定**　B 的换音更自然，听感更舒适，今后独奏大提琴优先用 B 的流程。新版也重写了连弓、力度和部分收音时值，因此这次比较反映整套演奏处理的差异。−19 LUFS 只用于本次对比，成曲中大提琴的音量跟随乐句职责调整。

### 复现 Muse Strings 独奏

在项目根目录用 PowerShell 运行以下片段。生成的原始 WAV 与报告只用于本次检查，在临时目录退出时清理。保留的试听文件见上方链接。

```powershell
./tools/with-temp.ps1 {
    param($scratch)
    $exe = 'C:\Program Files\MuseScore 4\bin\MuseScore4.exe'
    $score = (Resolve-Path 'output/bgm/dawdreamer/D-life-02/O5-cello-legato.musicxml').Path
    $wav = Join-Path $scratch 'solo.wav'
    $report = Join-Path $scratch 'tracks.json'
    $arguments = '--sound-profile MuseSounds --tracks-diff "{0}" -o "{1}" "{2}"' -f $report, $wav, $score
    $process = Start-Process -FilePath $exe -ArgumentList $arguments -WindowStyle Hidden -Wait -PassThru
    if ($process.ExitCode -ne 0 -or (Get-Item $wav).Length -le 44) { throw '大提琴导出失败' }
    $tracks = (Get-Content -LiteralPath $report -Raw | ConvertFrom-Json).newTracks
    $solo = $tracks | Where-Object { $_.instrumentId -eq 'violoncello' }
    if ($solo.category -ne 'Muse Strings' -or $solo.name -ne 'Violoncello (Solo)') {
        throw '请检查 Muse Strings 安装状态与独奏音色'
    }
    $solo | Select-Object category, name, soundId
}
```

核对[此次导出报告](../../output/bgm/dawdreamer/O5-cello-AB/source.json)时看大提琴轨。节拍器显示 `MS Basic` 属正常情况。若大提琴轨也显示 `MS Basic`，该次导出不能用作新版对照。原始导出为 44.1 kHz 浮点 WAV，联听版另做了重采样和响度匹配。

### 复现早期 Karoryfer 示例

1. 将[弦乐工程包](../../output/bgm/dawdreamer/hero1-cello-source.zip)解压到独立目录。包内有 `render.py`、`hero1-vespers.mid` 和说明，采样需单独下载。
2. 下载 [Karoryfer × bigcat Cello v1.001](https://github.com/sfzinstruments/karoryfer-bigcat.cello/releases/download/v1.001/Karoryfer_Bigcat_cello.v1.001.zip)，保持压缩包原样，改名为 `cello.zip`，与脚本放在一起。
3. 在上述 Python 3.12 环境中进入工程目录，执行以下命令。脚本会覆盖该目录下同名的两份 WAV。

```powershell
python -m pip install dawdreamer==0.9.0 mido==1.3.3 numpy==2.3.5
python render.py
```

输出为 48 kHz、16 位立体声的 `vespers-flat.wav` 和 `vespers-celli.wav`。对比前九个音，可以听出同一套采样在力度、换弓和揉弦处理上的差别。

## 备选工具（项目尚未实测）

- **电脑键盘试弹**　考虑用 Cakewalk Next 弹虚拟钢琴，通过 MIDI 把手弹的乐句交给 Python 脚本继续制作。
- **物理建模弦乐**　如果采样之间的过渡仍显生硬，可用 Bovo 对比同一句旋律。当前工程无需安装 Bovo 或购买 SWAM。
