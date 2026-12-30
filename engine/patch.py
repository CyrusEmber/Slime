"""Deterministic source overlays for the pinned archive. Refuse ambiguous anchors."""
import argparse
import os
from pathlib import Path
from sun_shadows.patch import apply_sun
from sun_shadows.shelter import apply_shelter
from gel_pass import apply_gel
from local_shadows.patch import apply_local
from local_shadows.visibility import apply_visibility

base = Path(__file__).resolve().parent
root = base / ".build/godot-4.7.2-stable"
physics = root / "thirdparty/jolt_physics/Jolt/Physics"
soft = physics / "SoftBody"
system = physics / "PhysicsSystem.cpp"
adapter = root / "modules/jolt_physics/objects/jolt_soft_body_3d.cpp"
soft_node = root / "scene/3d/physics/soft_body_3d.cpp"
space = root / "modules/jolt_physics/spaces/jolt_space_3d.cpp"
viewport = root / "servers/rendering/renderer_viewport.cpp"
forward = viewport.parent / "renderer_rd/forward_clustered/render_forward_clustered.cpp"
temporal = "../modules/slime_jolt/slime_temporal.h"
air_view = "../modules/slime_jolt/slime_air_view.h"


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
    # ClearAir keeps the opaque depth and clears colour before blending the
    # attachments. Fall back if the viewport ever needs an opaque colour copy.
    (forward, '#include "servers/rendering/renderer_rd/framebuffer_cache_rd.h"', include(air_view, forward.parent) + "\n"),
    (forward, "\t\t\t_render_list_with_draw_list(&render_list_params, opaque_framebuffer, ",
     """			if (depth_pre_pass && !is_reflection_probe && !use_msaa && !using_motion_pass &&
					!using_separate_specular && !using_ssr && !using_ssil && !scene_state.used_screen_texture &&
					rb_data.is_valid() && rb->get_view_count() == 1 && SlimeAirView::clear_color_only(rb->get_render_target())) {
				render_list_params.element_count = 0;
			}
"""),
    # The default FSR2 adapter leaves reset_accumulation false even on a cut.
    # Keys are per-target and only exist for viewports that opt in.
    (viewport, '#include "core/config/project_settings.h"', include(temporal, viewport.parent) + "\n"),
    (forward, '#include "core/config/project_settings.h"', include(temporal, forward.parent) + "\n"),
    (viewport, "\tviewport->camera = p_camera;",
     "\tif (viewport->camera != p_camera) {\n\t\tSlimeTemporal::cut(viewport->render_target);\n\t}\n"),
    (viewport, "\tviewport->scenario = p_scenario;",
     "\tif (viewport->scenario != p_scenario) {\n\t\tSlimeTemporal::cut(viewport->render_target);\n\t}\n"),
    (forward, "\t\t\t\tfsr2_effect->upscale(params);",
     "\t\t\t\tparams.reset_accumulation = SlimeTemporal::consume(rb->get_render_target(), prev_transform, cur_transform,\n"
     "\t\t\t\t\t\tMath::abs(prev_proj[1][1] - cur_proj[1][1]) > 0.12f * Math::abs(cur_proj[1][1]));\n"),
    # The probe capture cube owns its six face views. RD frees those dependencies
    # when the atlas drops the cube on resize or world teardown.
    (root / "servers/rendering/renderer_rd/storage_rd/light_storage.cpp",
     "\tRD::get_singleton()->free_rid(p_reflection_atlas->depth_buffer);",
     "\tif (p_reflection_atlas->color_buffer.is_valid()) {\n"
     "\t\tRD::get_singleton()->free_rid(p_reflection_atlas->color_buffer);\n"
     "\t\tp_reflection_atlas->color_buffer = RID();\n"
     "\t}\n\n"),
    # MovieWriter advances the dummy driver after AudioServer::update() clears
    # the built-in counter. Read that exact interval on the next process frame.
    (root / "servers/audio/audio_server.cpp",
     '\tClassDB::bind_method(D_METHOD("set_bus_count", "amount"), &AudioServer::set_bus_count);',
     '#ifdef DEBUG_ENABLED\n'
     '\tClassDB::bind_static_method("AudioServer", D_METHOD("_slime_mix_usec"), +[]() -> uint64_t {\n'
     '\t\treturn AudioServer::get_singleton()->prof_time.get();\n'
     '\t});\n'
     '#endif\n'),
    # After driver shutdown there is no next mix to retire fading or paused streams.
    (root / "servers/audio/audio_server.cpp",
     "\tfor (int i = 0; i < buses.size(); i++) {\n\t\tmemdelete(buses[i]);\n\t}\n\n\tbuses.clear();",
     "\tfor (AudioStreamPlaybackListNode *playback : playback_list) {\n"
     "\t\t_delete_stream_playback_list_node(playback);\n"
     "\t}\n"
     "\tplayback_list.maybe_cleanup();\n\n"),
    (space.with_suffix(".h"), "class JoltArea3D;", include("cage_template.h", space.parent) + "\n\n"),
    (space.with_suffix(".h"), "\tMutex pending_objects_mutex;",
     "\tfriend class JoltSoftBody3D;\n\tSlimeCageTemplate slime_cage_template;\n"),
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
    (soft_node, "\t\tif (owned_mesh != mesh_rid) {",
     """		extern bool slime_claim_surface(ObjectID, RID);
		if (slime_claim_surface(get_instance_id(), mesh_rid)) {
			owned_mesh = mesh_rid;
		}
"""),
    # Godot sets the project radius on detach only. Apply it to the first
    # player creation too, so there is no need to detach and build it again.
    (adapter, "\tjolt_settings->mSettings = shared_settings;",
     """	extern bool slime_uses_project_radius(ObjectID);
	if (shared_settings->mSlimeCage && slime_uses_project_radius(get_instance_id())) {
		jolt_settings->mVertexRadius = JoltProjectSettings::soft_body_point_radius;
		jolt_settings->mMakeRotationIdentity = true;
	}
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
    (system, "JPH_NAMESPACE_BEGIN", '#include <Jolt/Physics/SoftBody/SoftBodyUpdateContext.h>\n'),
    (system, "static const Color cColorSoftBodyPrepare", include("contact.inc") + "\n\n"),
    (system, "// Sort to get a deterministic update order\n\t\tQuickSort(active_bodies.begin(), active_bodies.end());",
     "SlimeContactGroup::Wake(active_bodies, mBodyManager, *this, ioContext->mStepDeltaTime);\n\t\t"),
    (system, "// We're ready to collide the first soft body",
     "SlimeContactGroup::Prepare(ioContext->mSoftBodyUpdateContexts, ioContext->mNumSoftBodies, *this);\n\t"),
    (system, "// Create finalize job\n\tioStep->mSoftBodyFinalize",
     """const bool single_cage = ioContext->mNumSoftBodies == 1 && ioContext->mSoftBodyUpdateContexts[0].mSlimeLeader == 0;
	if (single_cage)
		num_soft_body_jobs = SlimeContactGroup::QueryJobs(ioContext->mSoftBodyUpdateContexts[0], num_soft_body_jobs);

	"""),
    (system, "// Create collision jobs\n\tioStep->mSoftBodyCollide",
     """// A single broad-phase item has no parallel work. Keep the normal
	// simulate/finalize barrier and release its handles in one queue operation.
	if (single_cage)
	{
		JobSoftBodyCollide(ioContext);
		JobHandle::sRemoveDependencies(ioStep->mSoftBodySimulate, num_soft_body_jobs);
		return;
	}

	"""),
    (physics / "Collision/Shape/MeshShape.cpp",
     "// Scale the bounding boxes of this node\n\t\t\tVec4 bounds_min_x, bounds_min_y, bounds_min_z, bounds_max_x, bounds_max_y, bounds_max_z;\n"
     "\t\t\tAABox4Scale(mScale, inBoundsMinX, inBoundsMinY, inBoundsMinZ, inBoundsMaxX, inBoundsMaxY, inBoundsMaxZ, "
     "bounds_min_x, bounds_min_y, bounds_min_z, bounds_max_x, bounds_max_y, bounds_max_z);\n\n\t\t\t// Get distance to vertex",
     """// Static world triangles normally have unit scale. Keep Jolt's
			// distance, traversal order and tie handling exactly the same.
			if (mScale == Vec3::sReplicate(1.0f))
			{
				Vec4 distances = AABox4DistanceSqToPoint(mLocalPosition, inBoundsMinX, inBoundsMinY, inBoundsMinZ, inBoundsMaxX, inBoundsMaxY, inBoundsMaxZ);
				return SortReverseAndStore(distances, mClosestDistanceSq, ioProperties, &mDistanceStack[inStackTop]);
			}

			"""),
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
    # Early builds used the header rewritten by apply_gel. Remove every copy
    # there before installing the include at its independent anchor.
    sources[forward] = forward.read_bytes().replace((include(air_view, forward.parent) + "\n").encode(), b"")
    # Older players generated a complete set of surface springs before the
    # explicit tetrahedron branch discarded them. Upgrade that insertion too.
    cage_include = include("cage.inc", adapter.parent)
    create_skin = "settings->CreateConstraints(&vertex_attrib, 1, JPH::SoftBodySharedSettings::EBendType::None);"
    sources[adapter] = adapter.read_bytes().replace(
        (create_skin + "\n\t" + cage_include).encode(), create_skin.encode())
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
    for path, original, optimized in (
        (adapter, create_skin, cage_include),
        (soft_node, "RenderingServerTypes::SurfaceData surface_data = RS::get_singleton()->mesh_get_surface(mesh, surface);",
         """RenderingServerTypes::SurfaceData surface_data;
	extern bool slime_take_initial_buffer(RID, RenderingServerTypes::SurfaceData &);
	if (surface != 0 || !slime_take_initial_buffer(mesh, surface_data)) {
		surface_data = RS::get_singleton()->mesh_get_surface(mesh, surface);
	}"""),
        (adapter, "const Array mesh_data = rendering->mesh_surface_get_arrays(mesh, 0);",
         """extern Array slime_rest_surface(ObjectID, RID, bool);
	Array mesh_data = slime_rest_surface(get_instance_id(), mesh, true);
	if (mesh_data.is_empty()) {
		mesh_data = rendering->mesh_surface_get_arrays(mesh, 0);
	}"""),
    ):
        stock, fast = original.encode(), optimized.encode()
        content = sources[path]
        if content.count(stock) + content.count(fast) != 1:
            raise ValueError(f"Check soft body initialization in {path.name}")
        sources[path] = content.replace(fast, stock) if reverse else content.replace(stock, fast)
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
    apply_gel(root, sources, reverse)
    apply_local(root, sources, reverse)
    apply_shelter(root, sources, reverse)
    apply_visibility(root, sources, reverse)
    for path, src in sources.items():
        if path.read_bytes() != src:
            path.write_bytes(src)
            print(path.relative_to(root))


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--reverse", action="store_true")
    apply(parser.parse_args().reverse)
