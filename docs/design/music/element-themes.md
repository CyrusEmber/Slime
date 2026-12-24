# 水、石、火 · 史莱姆属性主题曲

**《slime》是整个游戏的主旋律。每种属性的史莱姆都有自己的主题。** 火史莱姆正式版见[《星火追风》18](fire.md)。下文的火 03 版仅用于早期横向对照。

水史莱姆主题已定稿，见[《跳过溪石》A28](water.md)。下文的《溪水入海》02 保留作早期属性对照。

## 早期三首属性曲对照

水沿着溪流往外走，石头落地后笨拙地弹一下，火星追着风忽快忽慢。先用同一架钢琴单独弹出各自的乐句，听听拿掉《slime》和特色配器后，还能否认出是哪一种史莱姆。

| 版本与试听 | 开头留下什么 | 1:15 谁唱完整主题 | 制作文件 |
|---|---|---|---|
| [水 · 溪水入海 02](../../../output/bgm/dawdreamer/water-02/creek-to-sea-02.mp3) | 竖琴起波纹，钢琴先说两个音，稍后扩成四个 | 长笛，高八度 | [OGG](../../../output/bgm/dawdreamer/water-02/creek-to-sea-02.ogg) |
| [石 · 岩壳下的心跳 03](../../../output/bgm/dawdreamer/stone-fire-03/stone.mp3) | 马林巴独奏六音，余响落进低音拨弦 | 巴松，低八度 | [OGG](../../../output/bgm/dawdreamer/stone-fire-03/stone.ogg) |
| [火 · 星火追风 03](../../../output/bgm/dawdreamer/stone-fire-03/fire.mp3) | 单簧管一口气带过六音，弓弦接力 | 小提琴，高八度 | [OGG](../../../output/bgm/dawdreamer/stone-fire-03/fire.ogg) |

三首各 2:02，均为独立试听曲。此前的 3152 方案另行保留。这里记录的是属性主题的创作选择，尚未决定游戏内的触发、循环或切换方式。

写属性独奏时，预留几小节让它和《slime》一起演奏。各属性如何轮流领奏、何时完整同奏，见[《群星苏醒》的合奏设计](ensemble.md)。

## 属性主题的作曲方向

|       | 💧 水史莱姆  | 🪨 石史莱姆   | 🔥 火史莱姆    |
| ----- | -------- | --------- | ---------- |
| 核心性格  | 好奇、柔软、自在 | 笨拙、可靠、有弹性 | 顽皮、冲动、活跃   |
| 节奏型   | 连续、舒展    | 重拍、停顿、回弹  | 切分、短促、突然停顿 |
| 标志性音程 | 二度级进     | 四度、五度及回落  | 三度跳进、突然的大跳 |
| 旋律轮廓  | 波浪形      | 下落后小幅回升   | 锯齿形、快速上冲   |
| 演奏方式  | 连奏       | 带重量的断奏    | 轻巧的跳弓与短音   |
| 呼吸方式  | 长乐句      | 一句一顿      | 短句之间互相追逐   |

### 钢琴案例 01 · 同一个 A 怎样起句

按第 3 条「先听旋律，再做编曲」和第 10 条「允许主题只露出一部分」试写。三段都从 A4 开始，用同一架钢琴、6/8 拍，每分钟 80 个附点四分音符。每段八小节，演奏十二秒，另留两秒收声。暂时拿掉《slime》，听属性旋律单独能留下什么印象。

1. [先盲听十二秒](../../../output/bgm/dawdreamer/element-piano-01/quiz.mp3)。每四秒换一只，每只只弹两小节。先记下顺序，再试着哼出其中一句。
2. [听右手旋律](../../../output/bgm/dawdreamer/element-piano-01/melodies.mp3)，再[听双手合奏](../../../output/bgm/dawdreamer/element-piano-01/hands.mp3)。两版都按下表顺序播放，右手演奏相同。听听左手加入后，哪一段的性格更清楚，哪一段原来的停顿被填满了。

| 联听位置 | 右手第一小节 | 听辨重点 | 双手 |
|---|---|---|---|
| 0:00 · [水](../../../output/bgm/dawdreamer/element-piano-01/water.mp3) | A4 B4 C5 B4 | 逐级上行，到 C5 稍停，顺着 B4 连到下一小节的 A4。试着一口气唱完前四小节。 | [水](../../../output/bgm/dawdreamer/element-piano-01/water-hands.mp3) |
| 0:14 · [石](../../../output/bgm/dawdreamer/element-piano-01/stone.mp3) | A4 D4 休 F4 休 | 下落纯五度，停一下，向上回弹小三度。听低音落下后，能否分辨较轻的第二跳。 | [石](../../../output/bgm/dawdreamer/element-piano-01/stone-hands.mp3) |
| 0:28 · [火](../../../output/bgm/dawdreamer/element-piano-01/fire.mp3) | A4 C5 A5 G5 E5 | 先跳小三度，再跳大六度。高音 A5 从第 3 格延续到第 4 格，抢在第二个大拍前冒出来。第 1、3、7 小节都回到这句。 | [火](../../../output/bgm/dawdreamer/element-piano-01/fire-hands.mp3) |

这些是独立的候选乐句，原曲保持不变。[制作脚本](../../../output/bgm/dawdreamer/element-piano-01/render.py) · [采样署名与盲听答案](../../../output/bgm/dawdreamer/element-piano-01/CREDITS.txt)

**第一轮试听反馈**　火最像史莱姆，旋律也好记。三段作为音乐都还不够好听。保留火的起句[继续试写](fire.md#五音动机与配器)，水和石暂未选定。

### 把《slime》融进每种属性的节奏

先听属性动机怎样起句、停顿、回落，再从《slime》里挑合适的材料。可以只循环几个音，改变音高、音区或时值，也可以把片段交给另一个声部。各属性可以借不同的乐句。完整的《slime》仍留给高潮。

**第一次试写**　先听[三段合奏](../../../output/bgm/dawdreamer/slime-echo-01/together.mp3)，再听[原句与变奏对照](../../../output/bgm/dawdreamer/slime-echo-01/pairs.mp3)。对照每组八秒，前四秒听《slime》片段，后四秒听改写。最后听[单旋律](../../../output/bgm/dawdreamer/slime-echo-01/melodies.mp3)，留意火的拨弦退去之后还剩下什么。

| 合奏 | 对照 | 从哪里借，怎样变 |
|---|---|---|
| 0:00 · [水](../../../output/bgm/dawdreamer/slime-echo-01/water.mp3) | 0:00 | 借第 5–6 小节的 F G A F、G A B G。把句首的休止换成长一点的起音，让两句沿着竖琴的分解和弦连起来。 |
| 0:14 · [石](../../../output/bgm/dawdreamer/slime-echo-01/stone.mp3) | 0:08 | 取开头 D4 A4 C5 A4，只把 D4 提高八度。先向下落纯四度，空一格，再轻弹 C5 A4，低音拨弦跟着落点。 |
| 0:28 · [火](../../../output/bgm/dawdreamer/slime-echo-01/fire.mp3) | 0:16 | 保留已选的五音动机和 B 版钢琴。第 4、8 小节，班卓琴把结尾 C A G F E D 降低八度、时值减半，在钢琴落到 D5 时一起落到 D3。 |

本轮只比较写法，水和石的主题仍待选定。[制作脚本](../../../output/bgm/dawdreamer/slime-echo-01/render.py) · [音源与处理](../../../output/bgm/dawdreamer/slime-echo-01/CREDITS.txt)

**试听反馈**　最喜欢火的这版伴奏。后续编曲保留[班卓琴在第 4、8 小节接唱《slime》尾句的版本](../../../output/bgm/dawdreamer/slime-echo-01/fire.mp3)作参考。三段里最不喜欢石，具体原因待听辨。

### 石属性对照 02 · 落地以后谁来接

[三版联听](../../../output/bgm/dawdreamer/stone-echo-02/ABC.mp3)每段十四秒。先比较 A、B 的伴奏，再比较 B、C 的主旋律。

| 时间 | 版本 | 听辨重点 |
|---|---|---|
| 0:00 | [A 原版](../../../output/bgm/dawdreamer/slime-echo-01/stone.mp3) | 主旋律落下时，低音也在同一刻加重。 |
| 0:14 | [B 换伴奏](../../../output/bgm/dawdreamer/stone-echo-02/B.mp3) | 保留 A 的右手。低音先落，左手在第 1、3 小节弹 D3 A3 C4 A3，听主旋律停顿时还有谁在唱。 |
| 0:28 | [C 换主旋律](../../../output/bgm/dawdreamer/stone-echo-02/C.mp3) | 沿用 B 的伴奏。右手先把 A4 唱满一大拍，再落到 D4，停一下，由 F4 轻轻弹回。 |

[制作脚本](../../../output/bgm/dawdreamer/stone-echo-02/render.py) · [采样署名](../../../output/bgm/dawdreamer/stone-echo-02/CREDITS.txt)

## 一句旋律怎样定下来

先听[《slime》钢琴原句](../../../output/bgm/dawdreamer/hook-06-answers-01/C.mp3)，再听[石与火的开头和高潮对照](../../../output/bgm/dawdreamer/stone-fire-03/six-and-full.mp3)。对照里石头在 0:00 和 0:09 出现，火在 0:24 和 0:33 出现。

**先选能哼出来的前句。** 最初试过沿 3152 继续写长句，也试过加厚右手和声。和声悦耳，关掉伴奏后却很难指出哪一句最想再听。于是放开四音限制，从[十条钢琴短句](../../../output/bgm/dawdreamer/hooks-01/10-hooks.mp3)中选了第 06 条。开头的 D 跳到 A，摸到 C 又折回，接着把 B 和 G 拉长。短促的起跳和后半句的舒展，换了乐器仍然容易认。

**再给它一个能落地的后句。** [五个后句](../../../output/bgm/dawdreamer/hook-06-answers-01/06-A-E.mp3)共用同一前句。选中的 C 连续两次让开强拍，短音一问一答，最后从高音 C 走回 D。这里的 C 指后句编号，和[五种和声演奏](../../../output/bgm/dawdreamer/hook-06C-harmony-03/06C-expressive.mp3)里的字母无关。五种和声都保留作参考。右手可以有轻重、收音和装饰，少量双音就够，先让听者听清最上面那条线。

| 读谱 | 第 1–2 小节 | 第 3–4 小节 | 第 5–6 小节 | 第 7–8 小节 |
|---|---|---|---|---|
| [原调主旋律 MIDI](../../../output/bgm/dawdreamer/hook-06-answers-01/C.mid) | D4 A4 C5 A4 ／ B4 G4 | D4 A4 D5 C5 ／ A4 延长 | 休 F4 G4 A4 F4 ／ 休 G4 A4 B4 G4 | C5 A4 G4 F4 E4 ／ D4 延长 |
| 以八分音符为一格 | 1 2 2 1 ／ 3 3 | 1 2 2 1 ／ 6 | 1 1 1 2 1 ／ 1 1 1 2 1 | 2 1 1 1 1 ／ 6 |

表中仅写最高旋律，B 是还原 B。《slime》的前句和后句各占四小节，共 25 个旋律起音。石和火开头只取前两小节，刚好三秒。停在 G，把下一次起跳留到高潮。

## 把完整主题留到第 51 小节

三首都用 6/8 拍，每分钟 80 个附点四分音符，每小节 1.5 秒。80 小节占两分钟，另外留两秒收声。混音首拍偏移约 0.18 秒，完整主题实际从 1:15.18 开始。这个时间点来自这组三首的编排，换场景时可以重新安排。

| 时间与小节 | 水 · 流动 | 石 · 落地与回弹 | 火 · 追逐 |
|---|---|---|---|
| 0:00 · 1–8 | 竖琴先走，0:03.20 钢琴轻点 D、A | 马林巴六音后，低弦落地，巴松短短回应 | 单簧管六音后，大提琴短弓和班卓琴接上 |
| 0:12 · 9–24 | 长笛舒展，末尾顺着水势下行 | 巴松重拍后接两个短音，圆号让空间变宽 | 小提琴重复同一个音再向上冲，拨弦插在空拍 |
| 0:36 · 25–40 | 钢琴走到前面，0:59.45 起提示 D、A、C、A | 马林巴唱新句，给低音声部换气 | 单簧管接住小提琴让出的几个空位 |
| 1:00 · 41–50 | 长笛上行，最后空出一口气 | 两次撞击越靠越近，圆号上行后收住 | 短弓加密，长音突然截断，留出起跳的空隙 |
| **1:15 · 51–58** | **长笛奏出《slime》全句** | **巴松奏出《slime》全句** | **小提琴奏出《slime》全句** |
| 1:27 · 59–80 | 高处回应，钢琴与长笛回到溪流 | 再滚一圈，拨弦的回弹越来越轻 | 高音冲出后散成短小的余火 |

## 为什么用这几件乐器

**水 · 让人先听见距离。** 竖琴的分解音连续起伏，钢琴偶尔从中探出来，长笛可以一口气把线拉远。两次钢琴提示从两个音长到四个音，长笛第一次完整唱出时，听者才有机会把之前的片段接起来。[水的两版对照](../../../output/bgm/dawdreamer/water-02/compare.mp3)依次播放旧开头、新开头、旧上行、新上行。后半段的高潮保持原样。

**石 · 重量里要听得见弹性。** 低音塔格尔琴用拨奏给出落点，巴松的短音像落地后的第二跳。马林巴的清亮起音把小小的反弹托到高处，圆号用长音撑开岩壳下的空间。高潮时巴松比开头低一个八度，听起来像同一句话突然有了重量。这里用的是圆号。

**火 · 让乐器互相追赶。** 六弦班卓琴拨在弓弦之间，大提琴把重心推向下一拍。单簧管开头能听见气息，中段在小提琴的空隙里接话。高潮换到高八度的小提琴，音区和弓压同时抬高，旋律一下子亮起来。

### 石与火为什么保留三版

| 编曲 | 石 | 火 | 这一版回答的问题 |
|---|---|---|---|
| 01 · 带钢琴 | [石 01](../../../output/bgm/dawdreamer/stone-fire-01/stone.mp3) | [火 01](../../../output/bgm/dawdreamer/stone-fire-01/fire.mp3) | 钢琴能把段落连起来，三种属性的伴奏也容易听起来相似。 |
| 02 · 二重奏 | [石 02](../../../output/bgm/dawdreamer/stone-fire-02/stone.mp3) | [火 02](../../../output/bgm/dawdreamer/stone-fire-02/fire.mp3) | 拿掉钢琴后，主奏与拨弦的性格更清楚，长段落里两件乐器却要反复承担同样的角色。 |
| 03 · 四重奏 | [石 03](../../../output/bgm/dawdreamer/stone-fire-03/stone.mp3) | [火 03](../../../output/bgm/dawdreamer/stone-fire-03/fire.mp3) | 保持无钢琴，新增一件能独立接话的乐器和一件托住低声部或长音的乐器。让它们轮流出现，给高潮留位置。 |

石与火第 03 版撤掉了旧的中段主题提示。六音只在开头独奏和完整主题的开头出现。水保留原先更含蓄的两次提示，可以用它对照“什么时候认出来”对高潮的影响。

## 下一轮怎么听

- 从头听到 0:36 暂停。除了开头六音，还能不能哼出水、石、火各自的句子？
- 从 1:06 开始听到 1:36。留意主题进来前的呼吸，再听最响的一刻还能否跟着主奏把后句唱完。
- 对照石与火的 02、03 版。新增乐器在谁停下时接话？如果一段只听见伴奏更响，先减少重叠，再判断需不需要更多声部。

## 制作与还原

本节对应完整制作库。轻量试听包只用于听曲和查阅设计。音频按工程相对路径存放，MP3 用于试听，OGG 为 48 kHz 双声道混音。请在独立目录解压后操作，重混会写回同名成曲。

1. 核对 [制作清单](../../../production/music/sources.json) 中的七份属性主题原始 WAV。水 02 读取 water-01 的长笛，石与火 03 读取 stone-fire-01 的巴松、小提琴，以及 stone-fire-03 的马林巴、圆号、单簧管和大提琴。保留原录音前的休止。
2. 在解压根目录准备 Python、NumPy、SoundFile、mido。已有录音可直接重混。水运行 `python -B output/bgm/dawdreamer/water-02/render.py`，石与火运行 `python -B output/bgm/dawdreamer/stone-fire-03/mix.py`。后者复用二重奏的拨弦处理和初版的独奏处理。
3. 需要改谱时先改对应的 Python 生成脚本，再导出 MusicXML。用 MuseScore Studio 4 和 MuseSounds 单独渲染改过的声部，检查录音为 44.1 kHz 双声道。圆号按 F 调、单簧管按降 B 调记谱，核对实际音高和乐器轨的音源。重新渲染需要另行安装这些音源。
4. 音源与处理记录见[钢琴原句](../../../output/bgm/dawdreamer/hook-06-answers-01/CREDITS.txt)、[水原件](../../../output/bgm/dawdreamer/water-01/CREDITS.txt)、[水修订](../../../output/bgm/dawdreamer/water-02/CREDITS.txt)、[石与火初版](../../../output/bgm/dawdreamer/stone-fire-01/CREDITS.txt)、[二重奏](../../../output/bgm/dawdreamer/stone-fire-02/CREDITS.txt)和[四重奏](../../../output/bgm/dawdreamer/stone-fire-03/CREDITS.txt)。水使用 Etherealwinds Harp II Community Edition 与 Alexander Holm 的 Salamander 钢琴采样。石和火分别使用 Horse Pulse 与 Ganjo 的拨弦采样。
