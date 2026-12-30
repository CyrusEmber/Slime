---
owner_files:
  - scripts/environment/crest_sky.gd
  - scripts/environment/crest_camera.gd
  - scripts/environment/optical_layers.gd
  - assets/shaders/environment/optical_layers.gdshaderinc
  - scripts/environment/crest_waterline.gd
  - assets/shaders/environment/crest_caustics.gdshaderinc
  - assets/shaders/environment/crest_surface.gdshader
  - assets/shaders/environment/crest_geometry.gdshaderinc
  - assets/shaders/environment/crest_underwater.gdshaderinc
  - assets/shaders/environment/crest_waterline.gdshaderinc
  - assets/shaders/environment/crest_volume.gdshader
---

# Crest 光学与水下合成

[水体入口与接触波](water.md) · [反射与天气](render-rig.md) · [水体性能记录](../performance/water/README.md)

## Optical ordering

主相机只收集本视口输入。网格接收体提供受光颜色和硬件深度。直视路径由体积合成，波面覆盖时依次处理近侧、水面和远侧，最后绘制弯月面。两条路径都用 `optical_layers.gdshaderinc`，只读原场景副本。每条光线最多弯折 4 次，后续透镜只保留深度测试。32 位访问掩码溢出时透镜退回普通网格，热场省略，接收体不占位。`crest_camera.optics.overflow` 只估算中心射线拥挤度，不能代表逐像素结果。

### 空气透明层

- 用 `Optics.register_air(geometry)` 注册第 20 层。只对永不受光、永不接收阴影的效果传第二参数 `true`。任一普通接收体都会恢复整个空气视口的阴影。蒸汽仍做硬件深度测试，水面和其他透明物体不进入捕获层。
- 水下可见天空时，用全分辨率 HDR 视口取第 1 层不透明深度。兼容的 Forward+ 预通道可省略不透明颜色，透明前只清颜色。`SLIME_AIR_SHADOWS=1` 强制阴影，`SLIME_AIR_DEPTH=0` 恢复原通道。
- 无来源时释放视口。停交 10 秒后释放全尺寸缓冲，超过 64 米时用 1.5 秒。干燥相机距透射阈值不超过一个近裁面时可额外保留匹配目标 500 毫秒。离开范围即结束，不重置时钟、不分配、不绘制。恢复时保持机位、顺序和绑定，先恢复尺寸。
- 干燥且有遮挡的菜单交接可在加载屏后预热 128 × 72，不激活 `air_active`。已有湿视口优先。零实例批次不能单独开启透射，粒子须考虑拖尾。`SLIME_AIR_WARMUP=0` 关闭预热。

### 复测

`./verify.ps1 optical_layers` 检查释放边界。`tools/profile_air_view.gd` 比较恢复首帧与同帧独立 4K HDR 视图。`-- --waterline` 在到期处隔五帧交替策略。`SLIME_AIR_RELEASE=0` 保持常驻，`SLIME_AIR_WATERLINE=0` 恢复原期限。分开记录切换调用和含 GPU 排队的整帧时间。

`python -B tools/shore_report.py <new-folder>` 做隐藏 4K 诊断，前 75 次绘制包含预热。`shore.csv` 记录接触、深度、编译、阴影、渲染和物理跨度，`shore.json` 按捕获帧记录切换与延迟 GPU 结果。探针拆分计算列表，不与常规计时混用。原终点 (0, 5) 是浅滩，末帧湿润会失败并保留诊断。`--dry-control` 改到 (0, 4)，要求连续 24 帧干燥。`--fixed` 固定输入时序。不同终点不能作优化对照。

## Island underwater rendering

When a transmitted sky ray leaves the perspective view, Crest samples a 512 × 512 HDR sky viewport by world direction. Its central perspective region contains the solar meshes. The outer ring maps the rest of the sky using the same cloud field and weather. Only the sky and solar meshes are available outside the screen. Near receivers, total internal reflection and in-frame solar depth keep their existing paths. Include both viewport GPU times when comparing underwater costs.

The offscreen sky and its projection axes refresh together after four rendered frames or 1/15 s of animation, whichever comes first. Re-entry, camera translation, light, eclipse, cloud and fog changes can refresh it sooner. Compare gradual changes against the last rendered snapshot. Lightning and the Ember solar pulse refresh on each active frame and once on return to normal. Camera rotation reuses the same world directions. Count actual updates when reporting amortized GPU cost.

The playable island owns a permanent indexed terrain occluder under `SandPoint/IslandOcclusion`. The PCG worker shares the sand surface positions across seams, keeps every island and inner lake triangle and caches the arrays by source geometry, revision and inset. The 0.80 m vertical inset keeps the proxy behind the clipped slope in the low camera tests. Waterline transitions leave it in place. The gameplay viewport controls native occlusion and the camera far plane stays unchanged. Check `world_occlusion`, `world_load` and the solar water comparison below for cache recovery, crossing stability and near-ground visibility.

The custom Forward+ renderer reserves the first two transparent priorities. At minimum priority the celestial corona and filaments blend into the scene HDR colour after the sky and before MSAA resolve. The disc and frame already supply depth. Crest refracts the combined colour once. Keep the corona out of the air attachment viewport. Check the direct ring and transmitted sky with `python tools/capture.py --fixed-fps 60 --script res://tools/check_solar_water.gd`.

With gel reflections off the player writes opaque colour and depth. With reflections on the player keeps its screen-reading skin and local probe through water crossings. At minimum priority plus one the renderer draws the reflective gel with depth writes before Crest and refreshes the scene copy, including its colour mip chain. Keep other transparent materials above these priorities.

Build with `./engine/build.ps1` and restart the editor after updating the engine overlay. Check submerged depth, off-centre coverage and camera crossings with `python tools/capture.py --fixed-fps 60 --script res://tools/check_gel_water_depth.gd`. For GPU comparisons set `SLIME_GEL_COPY=compare` in the measurement process and run `python tools/capture.py --fixed-fps 60 --script res://tools/measure_gel_pass.gd`. The comparison alternates full and bounded updates in ABBA order. Both resolve the full MSAA buffer. The bounded copy uses the projected deformed bounds with a three-pixel margin. Near-plane intersections, multiple views and unsupported storage paths use a full copy.

### 水线与体积路径

For submerged perspective views without spatial water fields, the host uses the displaced height margin, eye depth, field coverage and camera far plane to bound the crossing. At covered sky pixels the volume pass skips duplicate optics and fog. Down to 2 m it retains a scattering colour for exposed MSAA samples. Deeper views discard covered sky. Distance-culling, near-horizontal rays, depth receivers including reflective gel and meniscus pixels keep the full path. Run `tools/check_underwater_shafts.gd` with `--coverage` and optionally `--player` for paired GPU samples.

Crest publishes constant absorption, scattering and paint as 1×1 arrays with one layer per cascade. Spatial fields still use the full wave grid, including shadow alpha in both optical maps and clip alpha in paint. Shore distance reuses the normal scratch buffer when it fits. Larger jump-flood buffers are allocated during rebuilds and released after 0.5 seconds of simulation without another rebuild. The distance field stays resident.

With underwater rendering enabled and positive sampled camera depth, Island reuses uniform absorption and scattering coefficients, skips the empty paint and clip lookup and retains optical inputs. The shallow shader tests the displaced waterline at each near-plane pixel. Only depths exceeding 2 m use the unconditional underwater mask. Presets with ClipLod, AlbedoLod, AbsorptionLod, ScatteringLod or ShadowLod use the general shader. See the [comparison](../performance/water/README.md) for paired deep viewport timings.

For the same uniform Island fields, sampled depths strictly below −2 m select the above-water surface variant. It keeps the full optical, reflection and wave paths. At −2 m the displaced waterline test is still required.

The reference is Crest 5.10 URP with legacy underwater disabled. The camera draws the displaced interior mesh into a signed R32F height map centred on a 1.25 cm grid. The near-plane mask, surface facing and meniscus read that map. The underwater pass runs before transparent water. It uses scene eye depth minus the near distance, viewer optical coefficients and caustics at opaque receivers. The underside integrates fog to the displaced surface without a second caustics pass. The meniscus keeps its own refraction strength. The Crest follow camera and review camera use the 0.30 m near plane from Main and Wakes. The water material controls indirect radiance explicitly below the surface. Its final fog combines island depth fog and water attenuation after lighting, with a per-channel correction for direct specular, emission and diffuse light.

The surface and volume share Crest’s phase, ambient shadow and opacity functions. The island rig publishes a linear diffuse estimate as `island_diffuse` on its Sky each time daylight or cloud cover changes. Crest uses it immediately, including while scrubbing. External skies use the rendered panorama projection onto the constant part of the second-order diffuse spherical harmonics. The extinction distance comes from the active material. Local colour fields still control per-channel attenuation.

### 光照、裁剪与验收

In the water window, **Overview → Island · ShadowLod → Apply to ocean** rebuilds the Island GPU buffers while keeping the current tuning. The original Island profile starts with shadows off. The surface, underwater camera and ShadowLod share the weather key that lights the water layer. Character-only fills are excluded. The Forward+ receiver captures directional visibility. The simulation samples it at the displaced, jittered position, rejects terrain bleed and blends separate soft and hard histories. Water optics sample shadow at displaced XZ and colour at undisplaced XZ.

**Crest → Camera → Environment** enables depth-dependent lighting. The default is off with weight 1. The mean material absorption drives the sun, ambient energy, sky reflection energy and fog during rendering. The renderer restores them after the frame. Forward+ shares background and reflection energy for sky reflections. Additional lights contribute in the water surface shader. The fullscreen underwater pass has no additional light term, as in Crest URP.

**Cull tiles** defaults to on with a visibility limit of 0.001. At least 5 m below the sampled surface, the renderer drops index ranges whose closest expanded bounds lie beyond the visibility distance. This uses the weakest material absorption channel. Scattering also contributes to the separate out-scattering sphere.

The shallow solver classifies each 8 × 8 tile after velocity integration. The 1024² beach builds GPU dispatch lists for physics and display. A quiet 3 × 3 neighbourhood can restore intermediate values directly. With a matching 5 × 5 neighbourhood the interior also skips the intermediate writes. The solver retains a propagation border and reclassifies it every substep. It publishes a newly dry interior once and omits offshore display work where the blurred influence mask and its neighbours are zero. Zero and unit mask values do not need new incident samples after initialization because the pump weight is zero there. The wet history still fades for exposed sand. Level resets initialize the full domain. The river and partial workgroups keep the direct dispatch path.

Run `python tools/capture.py --fixed-fps 60 --script res://tools/measure_island_water.gd -- <label> --surface --underwater` to review the crossing, submerged views and return to air. The check requires a sky contribution above the fixed fill, a valid extinction length, signed wave motion, a visible submerged region in the split view, no warm horizon leaks and stronger red attenuation at depth. Append `--lighting` to exercise ShadowLod, environmental light restoration, a 6 m dive, resurfacing and a temporary point light with the additional term disabled and enabled.
