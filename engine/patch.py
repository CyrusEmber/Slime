"""Deterministic source overlays for the pinned archive. Refuse ambiguous anchors."""
import argparse
import os
from pathlib import Path

base = Path(__file__).resolve().parent
root = base / ".build/godot-4.7.2-stable"
physics = root / "thirdparty/jolt_physics/Jolt/Physics"
soft = physics / "SoftBody"
system = physics / "PhysicsSystem.cpp"
adapter = root / "modules/jolt_physics/objects/jolt_soft_body_3d.cpp"


def include(name, folder=physics):
    return '#include "' + Path(os.path.relpath(base / "native" / name, folder)).as_posix() + '"'


changes = [
    (soft / "SoftBodyMotionProperties.cpp", "local_bounds.ExpandBy(Vec3::sReplicate(mVertexRadius));",
     """// Include actuator travel that the velocity predictor cannot see.
    if (!mCage.edges.empty())
        local_bounds.ExpandBy(Vec3::sReplicate(4.0f * inContext.mDeltaTime * mLocalBounds.GetExtent().Length()));
    """),
    (soft / "SoftBodyMotionProperties.h", "/// Initialize the update context. Not part of the public API.",
     """struct CageMotion {
        Array<SoftBodySharedSettings::Edge> edges;
        float height = 1, softness = 1, min_volume = 1;
        float slip_loss = 0;
        uint64 steps = 0, contacts = 0;
        bool confined = false;
    } mCage;

    """),
    (adapter, "_apply_environmental_forces(p_step);", include("controls.inc", adapter.parent) + "\n\t"),
    (soft / "SoftBodySharedSettings.h", "friend class SoftBodyMotionProperties;",
     "friend class SlimeContactGroup;\n\t"),
    (soft / "SoftBodySharedSettings.h", "/// Calculates the initial volume of all tetrahedra of this soft body",
     """bool mSlimeCage = false;
    float mSlimeRadius = 0;
    uint mSlimeSurfaceCount = 0;
    struct SlimeFace { uint32 mVertex[4]; float mSixRestVolume; };
    Array<SlimeFace> mSlimeBoundary;
    Array<Vec3> mSlimeNormals;

    """),
    (adapter, "return settings;", include("reference.inc", adapter.parent) + "\n\t"),
    (soft / "SoftBodyUpdateContext.h", "// Input", "int mSlimeLeader = -1;\n\t"),
    (soft / "SoftBodyMotionProperties.h", "friend class SoftBodyManifold;",
     "friend class SlimeContactGroup;\n\t"),
    (adapter, "float multiplier = 1.0f - shrinking_factor;",
     include("cage.inc", adapter.parent) + '\n\t'),
    (system, "JPH_NAMESPACE_BEGIN", '#include <Jolt/Physics/SoftBody/SoftBodyUpdateContext.h>\n'),
    (system, "static const Color cColorSoftBodyPrepare", include("contact.inc") + "\n\n"),
    (system, "// Sort to get a deterministic update order\n\t\tQuickSort(active_bodies.begin(), active_bodies.end());",
     "SlimeContactGroup::Wake(active_bodies, mBodyManager, *this, ioContext->mStepDeltaTime);\n\t\t"),
    (system, "// We're ready to collide the first soft body",
     "SlimeContactGroup::Prepare(ioContext->mSoftBodyUpdateContexts, ioContext->mNumSoftBodies, *this);\n\t"),
    (system, "// Keep running partial updates until everything has been updated",
     """for (uint i = inThreadIndex; i < num_soft_bodies; i += ioContext->GetMaxConcurrency())
    {
        auto *contexts = ioContext->mSoftBodyUpdateContexts;
        if (contexts[i].mSlimeLeader == int(i))
            SlimeContactGroup::Solve(contexts, num_soft_bodies, i, *this);
    }

    """),
    (system, "// To avoid trashing the cache too much, we prefer to stick to one soft body until we cannot progress it any further",
     """if (sb_ctx.mSlimeLeader >= 0)
            {
                status |= (uint)SoftBodyMotionProperties::EStatus::Done;
                continue;
            }

            """),
]


def apply(reverse):
    sources = {}
    for file, anchor, hook in changes:
        src = sources.get(file, file.read_bytes())
        a, h = anchor.encode(), hook.encode()
        if src.count(a) != 1:
            raise ValueError(f"Upstream changed in {file.name}: {anchor}")
        if reverse:
            src = src.replace(h+a, a)
        elif h+a not in src:
            src = src.replace(a, h+a)
        sources[file] = src
    solver = soft / "SoftBodyMotionProperties.cpp"
    original = b"mSettings->mEdgeConstraints.data()"
    dynamic = b"(mCage.edges.empty() ? mSettings->mEdgeConstraints : mCage.edges).data()"
    content = sources[solver]
    if content.count(original) + content.count(dynamic) != 2:
        raise ValueError("Check upstream edge loop")
    sources[solver] = content.replace(dynamic, original) if reverse else content.replace(original, dynamic)
    volume = b"abs(x1x2.Cross(x1x3).Dot(x1x4)) - v->mSixRestVolume"
    signed = (b"x1x2.Cross(x1x3).Dot(x1x4);\n\t\tc = (mSettings->mSlimeCage ? c : abs(c))"
              b" - v->mSixRestVolume")
    if sources[solver].count(volume) + sources[solver].count(signed) != 1:
        raise ValueError("Check upstream volume sign convention")
    sources[solver] = sources[solver].replace(signed, volume) if reverse else sources[solver].replace(volume, signed)
    for path, src in sources.items():
        if path.read_bytes() != src:
            path.write_bytes(src)
            print(path.relative_to(root))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--reverse", action="store_true")
    apply(parser.parse_args().reverse)
