extends Resource
## 史莱姆共用镜头手感。保存资源后重新运行游戏。各形态的基础距离、俯角和视野角由形态配置提供。

@export_group("基础镜头")
## 跟随响应倍率。100% 沿用当前形态的速度，数值越大跟得越紧。
@export_range(25, 200, 1, "suffix:%") var follow_percent: float = 100
## 换形时距离、俯角、视野和跟随速度的过渡时间倍率。0 立即切换。
@export_range(0, 200, 1, "suffix:%") var transition_percent: float = 100
## 游玩时的横向偏移。正值向右，0 居中。
@export_range(-1, 1, 0.01, "suffix:m") var shoulder_offset: float = 0
## 游玩时的注视点高度。横向偏移和注视点高度均为 0 时保留全部构图留白，偏移越大留白越少。
@export_range(-0.5, 1.5, 0.01, "suffix:m") var look_height: float = 0
## 俯视时给前方道路留出的额外画面高度。默认 10%，主体约在画面高度的 60%。
@export_range(0, 20, 1, "suffix:%") var framing_percent: float = 10
## 临界阻尼跟随。关闭后使用一阶平滑。
@export var critically_damped := true

@export_subgroup("室内构图")
## 穿过门口后限制的镜头距离。
@export_range(1.6, 4, 0.01, "suffix:m") var interior_distance: float = 2.05
## 室内额外抬高镜头的距离。
@export_range(0, 1, 0.01, "suffix:m") var interior_lift: float = 0.52
## 室内额外抬高注视点的距离。
@export_range(0, 1, 0.01, "suffix:m") var interior_focus: float = 0.38

@export_group("地形适应")
## 后坡抬升镜头的响应速度，数值越大越快。
@export_range(1, 30, 0.5, "suffix:1/s") var grade_response: float = 14
## 跟随身体离地高度变化的响应速度。数值越小，过滤的起伏越多。
@export_range(0.5, 15, 0.1, "suffix:1/s") var height_response: float = 3
## 过滤身体上下起伏的最大幅度。0 保留全部起伏。
@export_range(0, 0.3, 0.01, "suffix:m") var max_bob: float = 0.14

@export_group("避障恢复")
## 靠近障碍时自动收镜的速度。即将穿墙时优先保证视线安全。
@export_range(4, 24, 0.1, "suffix:m/s") var retract_speed: float = 16.8
## 离开遮挡后，恢复镜头距离的最高速度。
@export_range(1, 18, 0.1, "suffix:m/s") var return_speed: float = 12
## 空间连续畅通多久才拉远。增加此值可忽略短暂缝隙。
@export_range(0, 0.5, 0.01, "suffix:s") var recovery_delay: float = 0.10
## 拉远时加速和减速所用的时间。
@export_range(0.01, 0.4, 0.01, "suffix:s") var recovery_ramp: float = 0.08
## 近距离绕障与离开低顶时的转向速率。
@export_range(0.5, 6, 0.1, "suffix:rad/s") var close_turn_rate: float = 3.5

@export_group("动作镜头")
## 扑击满蓄时缩短正常距离的比例。随蓄力逐渐收近，0 关闭收镜。
@export_range(0, 25, 1, "suffix:%") var pounce_zoom_percent: float = 15
## 满蓄释放后回到正常距离所需时间。
@export_range(120, 450, 10, "suffix:ms") var pounce_release_ms: float = 250
## 扑击命中震动强度。0 只关闭扑击震动。
@export_range(0, 150, 1, "suffix:%") var pounce_shake_percent: float = 100
## 所有撞击震动的持续时间，强度逐渐衰减。
@export_range(0.05, 0.5, 0.01, "suffix:s") var shake_duration: float = 0.18
## 撞击震动频率。提高频率会使震动更密。
@export_range(2, 20, 0.5, "suffix:Hz") var shake_frequency: float = 10

@export_group("叙事镜头")
@export_subgroup("洞内苏醒")
## 起始朝向与重生时朝向洞口的俯角。
@export_range(-10, 30, 0.5, "degrees") var opening_pitch: float = 2
## 苏醒特写视野角。移动或转头后恢复形态视野。
@export_range(30, 85, 0.5, "degrees") var opening_fov: float = 43.5
## 特写时额外增加的俯角。
@export_range(0, 25, 0.5, "degrees") var opening_lift: float = 11.5
## 特写时额外抬高注视点的距离。
@export_range(0, 1.5, 0.01, "suffix:m") var opening_focus: float = 0.94
## 从起点移动多远后退出特写。
@export_range(0.5, 8, 0.1, "suffix:m") var opening_release: float = 4

@export_subgroup("首次出洞")
## 是否在出洞停步后尝试环绕。关闭不影响主题曲和共鸣。
@export var vista_enabled := true
## 停稳后等待的拍数，随后从下一个主题曲拍点起镜。
@export_range(0, 8, 1) var vista_wait_beats: int = 1
## 最大环绕角度。遇到遮挡自动缩短，安全弧线不足时放弃。
@export_range(45, 180, 5, "degrees") var vista_arc: float = 120
## 从开始到抵达最远机位的时长。
@export_range(1, 20, 0.1, "suffix:s") var vista_out: float = 8
## 在最远处停留的时长。
@export_range(0, 5, 0.1, "suffix:s") var vista_hold: float = 0.6
## 从最远处返回原构图的时长。默认总时长为 13.5 秒。
@export_range(1, 15, 0.1, "suffix:s") var vista_return: float = 4.9
## 展开时最多额外拉远的距离。
@export_range(0, 6, 0.1, "suffix:m") var vista_distance: float = 2.1
## 环绕时尝试达到的俯角。保留已经更高的观察位置。
@export_range(0, 55, 0.5, "degrees") var vista_pitch: float = 23
## 手动接管时消除额外拉远距离的速度。
@export_range(1, 12, 0.1, "suffix:m/s") var vista_release_speed: float = 4
