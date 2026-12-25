"""Deterministic source overlays for the pinned archive. Refuse ambiguous anchors."""
import argparse
import os
from pathlib import Path
from sun_shadows.patch import apply_sun

base = Path(__file__).resolve().parent
root = base / ".build/godot-4.7.2-stable"
physics = root / "thirdparty/jolt_physics/Jolt/Physics"
soft = physics / "SoftBody"
system = physics / "PhysicsSystem.cpp"
adapter = root / "modules/jolt_physics/objects/jolt_soft_body_3d.cpp"
space = root / "modules/jolt_physics/spaces/jolt_space_3d.cpp"


def include(name, folder=physics):
    return '#include "' + Path(os.path.relpath(base / "native" / name, folder)).as_posix() + '"'


serial_dispatch = """for (uint i = inThreadIndex; i < num_soft_bodies; i += ioContext->GetMaxConcurrency())
    {
        auto *contexts = ioContext->mSoftBodyUpdateContexts;
        if (contexts[i].mSlimeLeader == int(i))
            SlimeContactGroup::Solve(contexts, num_soft_bodies, i, *this, inThreadIndex);
    }

    """


changes = [
    # After driver shutdown there is no next mix to retire fading or paused streams.
    (root / "servers/audio/audio_server.cpp",
     "\tfor (int i = 0; i < buses.size(); i++) {\n\t\tmemdelete(buses[i]);\n\t}\n\n\tbuses.clear();",
     "\tfor (AudioStreamPlaybackListNode *playback : playback_list) {\n"
     "\t\t_delete_stream_playback_list_node(playback);\n"
     "\t}\n"
     "\tplayback_list.maybe_cleanup();\n\n"),
    (space.with_suffix(".h"), "float last_step = 0.0f;", "uint64_t slime_update_ns = 0;\n\t"),
    (space.with_suffix(".h"), "float get_last_step() const",
     "uint64_t get_slime_update_ns() const { return slime_update_ns; }\n\t"),
    (space, '#include "jolt_space_3d.h"', include("timing.h", space.parent) + "\n"),
    (space, "const JPH::EPhysicsUpdateError update_error = physics_system->Update",
     "const uint64_t slime_start = SlimeTiming::now();\n\t"),
    (space, "if ((update_error & JPH::EPhysicsUpdateError::ManifoldCacheFull)",
     "slime_update_ns = SlimeTiming::now() - slime_start;\n\t"),
    (soft / "SoftBodyMotionProperties.h", "JPH_NAMESPACE_BEGIN", include("timing.h", soft) + "\n"),
    (soft / "SoftBodyMotionProperties.cpp", "struct Collector : public CollideShapeBodyCollector",
     """const uint64 start = mSettings->mSlimeCage? SlimeTiming::now() : 0;
    JPH_SCOPE_EXIT([&] {
        if (start) {
            mSlimeTiming.stamp = SlimeTiming::now();
            mSlimeTiming.query = mSlimeTiming.stamp - start;
        }
    });
    """),
    (adapter, '#include "jolt_soft_body_3d.h"', include("snapshot.h", adapter.parent) + "\n"),
    (adapter, "jolt_body->AddForce(to_jolt(gravity) * mass);",
     "static_cast<JPH::SoftBodyMotionProperties &>(*jolt_body->GetMotionPropertiesUnchecked()).mSlimePlayer.gravity_force = to_jolt(gravity) * mass;\n\t"),
    (soft / "SoftBodyMotionProperties.cpp", "float prev_v_normal = prev_v.Dot(contact_normal);",
     """// Normal velocity has just been removed. Measure before restitution.
                        if (!mSlimePlayer.targets.empty() && contact_normal.GetY() > 0.55f)
                        {
                            const float scale = 1.0f / (v.mInvMass * inContext.mDeltaTime);
                            const Vec3 tangent = (v.mVelocity - v_tangential) * scale;
                            const float support = projected_distance / dt * scale;
                            const bool uphill = mSlimePlayer.shear_direction.GetY() > 0.0f && contact_normal.GetY() < 1.0f;
                            mSlimePlayer.floor_friction += inContext.mCenterOfMassTransform.Multiply3x3(tangent);
                            mSlimePlayer.floor_support += inContext.mCenterOfMassTransform.Multiply3x3(contact_normal * support);
                            mSlimePlayer.floor_grip += cs.mFriction * (uphill ? mSlimePlayer.uphill_grip : 1.0f) * support;
                            mSlimePlayer.floor_usage += tangent.Length();
                        }
                        """),
    (soft / "SoftBodyMotionProperties.cpp", "// Apply restitution (equation 35)\n\t\t\t\t\t\tv.mVelocity -= v_normal;",
     """if (!mSlimePlayer.targets.empty() && contact_normal.GetY() > 0.55f)
                        {
                            // Actual work removed by Jolt's static friction impulse over this substep.
                            const float after = (v.mVelocity - v_normal).LengthSq();
                            mSlimePlayer.floor_work += 0.5f * max(0.0f, v_tangential.LengthSq() - after) / v.mInvMass;
                            mSlimePlayer.contact_fraction += dt / (inContext.mDeltaTime * float(mSettings->mSlimeSurfaceCount));
                        }
                        """),
    (soft / "SoftBodyMotionProperties.h", "using Vertex = SoftBodyVertex;",
     include("diagnostics.inc", soft) + "\n\t"),
    (soft / "SoftBodyMotionProperties.cpp", "// Apply impulse to rigid body",
     """if (!mSlimeReactions.empty())
                            {
                                auto &sample = mSlimeReactions[v.mCollidingShapeIndex];
                                ++sample.hits;
                                sample.impulse += inContext.mCenterOfMassTransform.Multiply3x3(p);
                                sample.moment += inContext.mCenterOfMassTransform.Multiply3x3(r2.Cross(p));
                            }
                            """),
    (system, "// Update the position\n\t\tsb_ctx->mBody->SetPositionAndRotationInternal",
     "SlimeContactGroup::AfterWrite(*sb_ctx, GetBodyInterfaceNoLock());\n\t\t"),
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
    (soft / "SoftBodyUpdateContext.h", "/// Describes progress in the current update",
     "uint mSlimeQueryMembers = 0;\n\tatomic<uint> mSlimeQueriesDone { 0 };\n\t"),
    (soft / "SoftBodyUpdateContext.h", "// State of the update", "atomic<uint> mSlimeClaims { 0 };\n\t"),
    (soft / "SoftBodyMotionProperties.h", "/// Initialize the soft body motion properties", """Array<uint> mSlimePartners;
    Array<uint32> mSlimeTrace;
    """),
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
     "SlimeContactGroup::Dispatch(ioContext->mSoftBodyUpdateContexts, num_soft_bodies, "
     "*this, inThreadIndex, ioContext->GetMaxConcurrency());\n\n\t"),
    (system, "// To avoid trashing the cache too much, we prefer to stick to one soft body until we cannot progress it any further",
     """if (sb_ctx.mSlimeLeader >= 0)
            {
                status |= (uint)SoftBodyMotionProperties::EStatus::Done;
                continue;
            }

            """),
    (system, "// Apply the rigid body velocity deltas",
     "SlimeContactGroup::Finish(*sb_ctx, GetBodyInterfaceNoLock());\n\t\t"),
]


def apply(reverse):
    sources = {}
    solver = soft / "SoftBodyMotionProperties.cpp"
    # Upgrade both the contact response and its force readout in existing builds.
    sources[solver] = solver.read_bytes().replace(
        b"cs.mFriction * (uphill ? 1.25f : 1.0f)",
        b"cs.mFriction * (uphill ? mSlimePlayer.uphill_grip : 1.0f)")
    # Upgrade checkouts that already contain the original job hook.
    previous = b"SlimeContactGroup::Solve(contexts, num_soft_bodies, i, *this);"
    current = b"SlimeContactGroup::Solve(contexts, num_soft_bodies, i, *this, inThreadIndex);"
    sources[system] = system.read_bytes().replace(previous, current)
    sources[system] = sources[system].replace(serial_dispatch.encode(), b"")
    sources[system] = sources[system].replace(b"SlimeContactGroup::Finish(*sb_ctx);",
                                           b"SlimeContactGroup::Finish(*sb_ctx, GetBodyInterfaceNoLock());")
    for file, anchor, hook in changes:
        src = sources.get(file, file.read_bytes())
        a, h = anchor.encode(), hook.encode()
        if anchor == "// Apply impulse to rigid body":
            previous = h.replace(b"!mSlimeReactions.empty()", b"mSettings->mSlimeCage")
            src = src.replace(previous + a, a)
        if src.count(a) != 1:
            raise ValueError(f"Upstream changed in {file.name}: {anchor}")
        if reverse:
            src = src.replace(h+a, a)
        elif h+a not in src:
            src = src.replace(a, h+a)
        sources[file] = src
    # Only the walking stroke has an uphill shear axis. Keep the original
    # no-slip clamp and material friction, including frictionless surfaces.
    friction = b"v.mVelocity -= v_tangential * min(cs.mFriction * projected_distance / (v_tangential_length * dt), 1.0f);"
    grip_prefix = b"""{
                            const bool uphill = mSlimePlayer.shear_direction.GetY() > 0.0f &&
                                    contact_normal.GetY() > 0.55f && contact_normal.GetY() < 1.0f;
                            const float friction = cs.mFriction * (uphill ? mSlimePlayer.uphill_grip : 1.0f);"""
    previous_grip = grip_prefix + b"""
                            v.mVelocity -= v_tangential * min(friction * projected_distance / (v_tangential_length * dt), 1.0f);
                        }"""
    # On a driven incline the compliant target is reconstructed every substep.
    # Preserve the no-slip displacement as well as the final tangential velocity.
    grip = grip_prefix + b"""
                            const Vec3 removed = v_tangential * min(friction * projected_distance / (v_tangential_length * dt), 1.0f);
                            v.mVelocity -= removed;
                            if (!mSlimePlayer.targets.empty() && (uphill || mSlimePlayer.rest_height < 1.0f)
                                    && contact_normal.GetY() > 0.55f && contact_normal.GetY() < 1.0f)
                                v.mPosition -= removed * dt;
                        }"""
    sources[solver] = sources[solver].replace(previous_grip, grip)
    if sources[solver].count(friction) + sources[solver].count(grip) != 1:
        raise ValueError("Check upstream static friction response")
    sources[solver] = sources[solver].replace(grip, friction) if reverse else sources[solver].replace(friction, grip)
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
    # A derived GDScript's final reference can own the next script in the
    # intrusive list. Advance only after releasing that reference.
    language = root / "modules/gdscript/gdscript.cpp"
    advance = b"\t\ts = s->next();\n\t}\n\tscript_list.clear();\n\tfunction_list.clear();"
    drain = (b"\t\ts->remove_from_list();\n"
             b"\t\tscr.unref(); // May destroy the next script as well.\n"
             b"\t\ts = script_list.first();\n\t}\n\tfunction_list.clear();")
    content = language.read_bytes()
    if content.count(advance) + content.count(drain) != 1:
        raise ValueError("Check upstream GDScriptLanguage::finish traversal")
    sources[language] = content.replace(drain, advance) if reverse else content.replace(advance, drain)
    apply_sun(root, sources, reverse)
    for path, src in sources.items():
        if path.read_bytes() != src:
            path.write_bytes(src)
            print(path.relative_to(root))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--reverse", action="store_true")
    apply(parser.parse_args().reverse)
