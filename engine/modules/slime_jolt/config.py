def can_build(env, platform):
    env.module_add_dependencies("slime_jolt", ["jolt_physics"])
    return True


def configure(env):
    pass
