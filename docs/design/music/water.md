# 水史莱姆主题 · 《跳过溪石》

[本机试听 A16](../../../output/bgm/dawdreamer/water-ocarina-16/A16.mp3) · [无损 WAV](../../../output/bgm/dawdreamer/water-ocarina-16/A16.wav) · [水面参考 A11](../../../output/bgm/dawdreamer/water-ocarina-11/upper.mp3) · [属性主题对照](element-themes.md)

**A16 为本轮停点，尚未验收。** 42 小节，5/8 拍，含尾音约 1 分 31 秒。已完成本机立体声试听和导出检查。尚未归档为正式曲目，未接入游戏或设计循环。

陶笛先让人记住水史莱姆自己的旋律。下潜时它还在吹，听者能从同一个音色的变化感到水深。休息过后，弦乐分批加入，直到陶笛又在水面上唱出整段主题。

## A16 时间表

| 时间 | 小节 | 听什么 |
|---|---|---|
| 0:00–0:15 | 1–8 | 高音区 Peruvian 陶笛先吹 A–D–E–B。竖琴按 5/8 重新安排《slime》全部 25 个音，低音长笛从第二小节回应。 |
| 0:15–0:24 | 9–12 | 陶笛新写四小节下行句，清晰的直达声逐渐让位给柔化的反射声。末尾留出换气。 |
| 0:24–0:42 | 13–20 | 约 0:25 再听开头那次完整的陶笛演奏。高频收敛，反射声扩散。远处的长笛短答三次，钢琴有独立的早期反射和长尾。 |
| 0:42–1:00 | 21–28 | 大提琴先轻奏，约 0:51 加入中提琴，随后第二小提琴接上。钢琴渐退，长笛在远处回应。 |
| 1:00–1:08 | 29–32 | 第一小提琴展开高声部，低音提琴在高潮前进入。保留最后一小节的呼吸。 |
| 1:08–1:23 | 33–40 | 弦乐五部托起完整水主题。竖琴只在第 33–34、37–38 小节引用《slime》的开头和上行句，给陶笛留出位置。 |
| 1:23–结束 | 41–42 | 长笛收尾，弦乐与竖琴逐渐消散。 |

## 保留的判断

- **主题主次。** 水主题独立成曲。《slime》藏在竖琴里，初听能跟住陶笛，熟悉后能从伴奏认出共同主题。A12 把《slime》交给陶笛，家族旋律更显眼。创作者偏爱 A11 的分工。
- **空间。** A11 的陶笛叠加两层反射，主要衰减时间约 1.72 秒与 2.85 秒。A13 的统一空间更靠近，创作者更喜欢 A11 的距离感。保留 A11 的水面听感，在高潮密集处压低晚期混响，检查下一音的起奏。只在下潜和休息时让声音变得混沌。
- **配器。** A14 的低音长笛在水下领唱《slime》，失去了水主题的前后对照。A15 恢复陶笛，但下潜时停奏，弦乐进入又太突然。A16 补写下潜句，给上浮多留八小节。长笛负责远处的回答，低音长笛负责低声部。琉特琴暂未采用。

## 下次试听

先听 A16。对照 0:00 与 0:15–0:42，听下潜是否连续，长笛的三次回答是否能从钢琴余音里辨认。再从 0:42 听到 1:23，判断蓄势是否自然，弦乐最强时能否跟唱水主题并认出竖琴的两处引用。

## 制作与复核

[A16 脚本](../../../output/bgm/dawdreamer/water-ocarina-16/render.py) · [下潜陶笛谱](../../../output/bgm/dawdreamer/water-ocarina-16/lead.musicxml) · [长笛谱](../../../output/bgm/dawdreamer/water-ocarina-16/flute.musicxml) · [低音长笛谱](../../../output/bgm/dawdreamer/water-ocarina-16/bass.musicxml) · [弦乐谱](../../../output/bgm/dawdreamer/water-ocarina-16/strings.musicxml) · [制作规范](../music.md#弦乐与管乐的演奏规则)

从仓库根目录使用本机音乐制作环境。水面声部沿用 A07 完整录音和 A08 混音参考，依赖 A09、A11、A14 的脚本。下潜陶笛用 `render.py dive` 调用 Decent Sampler 与 Precisionsound Peruvian Ocarina。用 `render.py strings <scratch>` 在项目临时目录内生成 MuseScore 中间工程，导出弦乐和两支长笛。分别运行后再用 `render.py mix` 混音。采样、录音、试听文件均留在本机。

Muse Strings 91–95 分别为第一、第二小提琴组、中提琴组、大提琴组和低音提琴组。Muse Woodwinds 119、122 为长笛和低音长笛。竖琴采用 Etherealwinds 与 Versilian Studios 的 [Etherealwinds Harp II CE](https://versilian-studios.com/etherealwinds-harp/)（[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)），钢琴采用 Alexander Holm 的 [Salamander](https://github.com/Tonejs/audio/tree/master/salamander)（[CC BY 3.0](https://creativecommons.org/licenses/by/3.0/)）。采样经过音量、时值、衰减和空间处理。
