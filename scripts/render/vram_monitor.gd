extends RefCounted
## Last published renderer counters. No GPU readback or device synchronization.
var texture_mib := 0.0
var buffer_mib := 0.0
var peak_mib := 0.0


func sample() -> void:
	texture_mib = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TEXTURE_MEM_USED) / 1048576.0
	buffer_mib = RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_BUFFER_MEM_USED) / 1048576.0
	peak_mib = maxf(peak_mib, texture_mib + buffer_mib)


func report() -> void:
	print("VRAM peak_mib=%.3f texture_mib=%.3f buffer_mib=%.3f" % [peak_mib, texture_mib, buffer_mib])
