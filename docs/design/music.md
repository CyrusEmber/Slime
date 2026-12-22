# 配乐制作工具

## 文件管理

见[制作环境与原始录音校验清单](../../production/music/sources.json)。

[水、石、火的制作设计与还原步骤](music/element-themes.md)对应清单中新增的七条独奏录音。石与火第 03 版仍使用第 01 版的巴松与小提琴原件。

Git 只同步游戏引用的音频和制作资料（脚本、乐谱、参数、署名、音色目录）。独奏原件、分轨、成曲和试听录音均在本机，跨电脑前另行备份。曲目链接依赖本地文件。

默认成曲为 OGG Vorbis 可变码率，制作检查用 `--lossless` 生成本机 FLAC 基准。游戏运行无需这些基准。重新混音读取独奏和对齐分轨，导出游戏配乐需要本地无损分轨和 Salamander 采样。完整复核前先恢复与原制作版本匹配的基准。

## 制作流程

1. **写谱与编曲**　用 Python 安排声部、速度和拍点。MIDI 传递音符，MusicXML 保留大提琴的连弓、力度和分句。做过的改动要保留在生成脚本里，避免下次写谱覆盖手改的乐谱。
2. **分别渲染**　《初生》和《远行》使用 Salamander 钢琴采样。MuseScore Studio 用 MuseSounds 渲染独奏大提琴、两种吉他与鼓组。《远行》的电贝斯由 [DawDreamer](https://dirt.design/DawDreamer/) 加载 Ample Bass P Lite II 演奏，电子声部由 NumPy 生成，班卓声部取自 Ganjo 采样。
3. **合轨与试听**　用 Python、Pedalboard 和 SoundFile 对齐、处理空间并输出成曲。看板用 Web Audio 在同一时钟播放各轨。先独听换音，再听合奏中的交接，最后边走边听。见[改动从哪里开始](bgm.md#改动从哪里开始)。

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

两个脚本都支持 `--out 目录`，只改变写入位置，原始录音仍从项目读取。后一脚本的 `--base 目录` 可指定另一套完整的五条基础分轨。修改[共享曲谱](../../output/bgm/dawdreamer/wanderer.json)时注意段落编号从 0 开始，按 4/4 拍编写，小节总数取自和弦数量。当前演奏和跳段按 40 小节设计。

### 怎样验证重构没有改变声音

在项目根目录运行[比对工具](../../tools/check_wanderer.py)。默认复用已有基础分轨，验证谱面、单轨、B 版和整体输出。加 `--full` 会重做两首基础版，用新分轨继续渲染三版与实验室。完整检查需要本机贝斯插件能读取音色库。若贝斯输出静音，检查会失败，不能用静音替代原录音。

```powershell
./tools/with-temp.ps1 {
    param($scratch)
    python -B tools/check_wanderer.py $scratch --full
    if ($LASTEXITCODE) { throw 'Audio comparison failed' }
}
```

比对基准是项目内当前文件，先检查再覆盖。工具检查各模式实际写出的文件集合、谱面字节、音频格式和所有解码样本，允许浮点 WAV 文件头的时间戳不同。它不重新录制 MuseScore 原始独奏，也不替代游戏内的试听。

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

游戏内[配乐播放器](../../scripts/audio/adaptive_music.gd)用一个 AudioStreamSynchronized 同步《远行》的 11 个声部。静音声部仍随拍解码，环境声由海岛提供。当前两曲 Ogg 共约 18.3 MiB，这是压缩文件大小。目标硬件仍需检查解码负载与内存。用 `./verify.ps1 adaptive_music world_audio` 检查实机入口、音频信号、段落与环境声，再按[试玩步骤](bgm.md#f5-海岛试玩)听一遍。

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
