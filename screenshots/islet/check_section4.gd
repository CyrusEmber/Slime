extends SceneTree

func _initialize():
    check.call_deferred()

func check():
    var scene = load("res://scenes/islet_graybox.tscn").instantiate()
    root.add_child(scene)
    for shot in scene.camera_settings["shots"]:
        if shot["name"] == "beach":
            scene.aim_camera(shot)
    var rects = scene.find_children("*", "ColorRect", true, false)
    var grade = rects[0]
    var env = scene.get_world_3d().environment
    print("Filmic=",env.tonemap_mode == Environment.TONE_MAPPER_FILMIC," white=",env.tonemap_white," exposure=",env.tonemap_exposure," glow=",env.glow_enabled," threshold=",env.glow_hdr_threshold," intensity=",env.glow_intensity," softlight=",env.glow_blend_mode == Environment.GLOW_BLEND_MODE_SOFTLIGHT," adjustment=",env.adjustment_enabled," sat=",env.adjustment_saturation," contrast=",env.adjustment_contrast)
    print("SSAO=",env.ssao_enabled," SSIL=",env.ssil_enabled," SSR=",env.ssr_enabled," camera attributes=",scene.camera.attributes," world attributes=",scene.get_world_3d().camera_attributes," ColorRects=",rects.size()," shader=",grade.material.shader.resource_path)
    var folder = OS.get_cmdline_user_args()[0]
    DirAccess.make_dir_recursive_absolute(folder)
    for label in ["grade-on", "grade-off", "glow-off"]:
        grade.visible = label != "grade-off"
        env.glow_enabled = label != "glow-off"
        for frame in 35:
            await RenderingServer.frame_post_draw
        root.get_texture().get_image().save_png(folder.path_join(label + ".png"))
    quit()
