"""Read Crest 5.10 simulation settings from a local Unity package. Requires PyYAML."""

import argparse
from copy import deepcopy
import hashlib
import json
from pathlib import Path
import re
import tarfile
import subprocess

import yaml

PREFIX = "Packages/com.waveharmonic.crest/"
DOCUMENT = re.compile(rb"^--- !u!(\d+) &(-?\d+).*?$", re.M)
SCRIPT = re.compile(rb"m_Script: .*?guid: ([a-f0-9]{32})")


class UnityLoader(yaml.SafeLoader):
    """Unity writes flags as byte strings and integers in decimal."""


def decimal(loader, node):
    raw = loader.construct_scalar(node)
    return int(raw, 10) if re.fullmatch(r"-?\d+", raw) else raw


UnityLoader.add_constructor("tag:yaml.org,2002:int", decimal)


def documents(data):
    chunks = DOCUMENT.split(data)
    for kind, file_id, blob in zip(chunks[1::3], chunks[2::3], chunks[3::3]):
        yield int(kind), int(file_id), blob


def pack(package, model_scales=None):
    entries = {}
    with tarfile.open(package, "r|gz") as archive:
        for entry in archive:
            if model_scales is not None and entry.isfile() and re.fullmatch(r"[a-f0-9]{32}/asset.meta", entry.name):
                meta = archive.extractfile(entry).read()
                if b"ModelImporter:" in meta:
                    scale = re.search(rb"    globalScale: ([0-9.e+-]+)", meta)
                    if scale:
                        # The package's centimetre FBX is converted to metres by Godot.
                        model_scales[entry.name[:32]] = float(scale[1]) * (100 if b"useFileScale: 0" in meta else 1)
            if entry.isfile() and re.fullmatch(r"[a-f0-9]{32}/(asset|pathname)", entry.name):
                entries[entry.name] = archive.extractfile(entry).read()
    paths = {key[:32]: data.decode().splitlines()[0].removeprefix(PREFIX)
             for key, data in entries.items() if key.endswith("/pathname")}
    return {guid: (name, entries.get(guid + "/asset", b"")) for guid, name in paths.items()}


def expand_refs(component):
    refs = {entry["rid"]: entry for entry in component.get("references", {}).get("RefIds", [])}
    values = {}
    for key, value in component.items():
        if not key.startswith("_"):
            continue
        if isinstance(value, dict) and "rid" in value:
            ref = refs.get(value["rid"])
            if ref is not None:
                value = ref.get("data", value)
            elif value["rid"] >= 0:
                raise ValueError(f"Missing managed reference {key} {value}")
        values[key] = value
    return values


def surface_defaults(blob):
    # Shader Graph serializes a sequence of JSON objects, including properties
    # that a Unity material inherits without listing them in m_SavedProperties.
    text = blob.decode("utf-8-sig")
    decoder = json.JSONDecoder()
    values = {}
    offset = 0
    while offset < len(text):
        if text[offset].isspace():
            offset += 1
            continue
        node, offset = decoder.raw_decode(text, offset)
        name = node.get("m_OverrideReferenceName") or node.get("m_DefaultReferenceName", "")
        if name.startswith("_Crest_") and "m_Value" in node:
            value = node["m_Value"]
            if isinstance(value, float) and value == float("inf"):
                value = "Infinity"
            values[name] = value
    return values


def transform_chain(poses, parent):
    chain = []
    seen = set()
    while parent in poses:
        if parent in seen:
            raise ValueError("Cyclic transform hierarchy")
        seen.add(parent)
        pose = poses[parent]
        chain.append(deepcopy(pose))
        parent = pose["parent"]["fileID"]
    return chain


def resolve_instances(components, instances, hierarchies):
    """Expand scene records. Overrides belong to a specific instance."""
    def expand(guid, parents):
        if guid in parents:
            raise ValueError(f"Prefab dependency cycle at {guid}")
        records = deepcopy(components.get(guid, []))
        for row in records:
            row["source_guid"] = guid
        for instance in instances.get(guid, []):
            nested = expand(instance["source"], parents + (guid,))
            for row in nested:
                if row["id"] in instance["removed"]:
                    continue
                row["instance"] = [str(instance["id"]), *row.get("instance", [])]
                for edit in instance["edits"]:
                    target = edit["target"]
                    if target.get("guid") != row["source_guid"]:
                        continue
                    path = edit["propertyPath"]
                    fid = target["fileID"]
                    if path == "m_IsActive":
                        for parent in row.get("ancestors", []):
                            if parent.get("object_id") == str(fid):
                                parent["active"] = bool(int(edit["value"]))
                    if fid == row["game_object"]["fileID"]:
                        if path == "m_IsActive":
                            row["active"] = bool(int(edit["value"]))
                        elif path == "m_Name":
                            row["name"] = edit["value"]
                        continue
                    pose = next((node for node in [row.get("transform", {}), *row.get("ancestors", [])]
                                 if node.get("id") == fid), None)
                    if pose is not None:
                        field, _, axis = path.partition(".")
                        key = {"m_LocalPosition": "position", "m_LocalRotation": "rotation",
                               "m_LocalScale": "scale"}.get(field)
                        if key and axis in pose[key]:
                            pose[key][axis] = float(edit["value"])
                        continue
                    if fid != row["id"]:
                        continue
                    if path == "m_Enabled":
                        row["enabled"] = int(edit["value"])
                        continue
                    managed = re.fullmatch(r"managedReferences\[(-?\d+)\]\.(.*)", path)
                    if managed:
                        key = row.get("managed_keys", {}).get(managed[1])
                        if not key:
                            row.setdefault("unresolved_edits", []).append(edit)
                            continue
                        path = key + "." + managed[2]
                    node = row["settings"]
                    parts = path.split(".")
                    for part in parts[:-1]:
                        node = node.get(part, {}) if isinstance(node, dict) else {}
                    if isinstance(node, dict) and parts[-1] in node:
                        key = parts[-1]
                        if isinstance(node[key], dict):
                            node[key] = edit["objectReference"]
                        elif isinstance(node[key], (int, float)) and edit["value"] != "":
                            node[key] = float(edit["value"])
                        else:
                            node[key] = edit["value"]
                    elif path.startswith("_"):
                        row.setdefault("unresolved_edits", []).append(edit)
                row.setdefault("ancestors", []).extend(transform_chain(hierarchies[guid], instance["parent"]))
                records.append(row)
        return records

    scenes = {}
    for guid in instances:
        rows = expand(guid, ())
        for row in rows:
            if any(not pose.get("active", True) for pose in row.get("ancestors", [])):
                row["active"] = False
        if any(row["class"] == "WaterRenderer" for row in rows):
            scenes[guid] = rows
    return scenes


def read(package, output_folder=None):
    model_scales = {}
    entries = pack(package, model_scales)
    by_path = {path: data for path, data in entries.values()}
    version = json.loads(by_path["package.json"].decode("utf-8-sig"))["version"]
    if version != "5.10.0":
        raise ValueError(f"Expected Crest 5.10.0, got {version}")
    if output_folder is not None:
        # Local material input for the optional live preview.
        output_folder.mkdir(parents=True, exist_ok=True)
        (output_folder / "foam.png").write_bytes(by_path["Runtime/Textures/Foam (Packed).png"])
        (output_folder / "normals.png").write_bytes(by_path["Runtime/Textures/WaveNormals/WaveNormals.png"])
        (output_folder / "caustics.png").write_bytes(by_path["Runtime/Textures/Caustics/Caustics.png"])
    source = by_path["Runtime/Scripts/WaterRenderer.cs"].decode("utf-8-sig")
    order = re.findall(r"Simulations\.Add\(_(\w+Lod)\)", source)
    if len(set(order)) != 11:
        raise ValueError("Unexpected simulation registry")
    result = {"version": version, "order": order, "assets": {}, "components": {},
              "materials": {}, "paths": {guid: path for guid, (path, _) in entries.items()}, "overrides": {}}
    result["surface_defaults"] = surface_defaults(by_path["Runtime/Shaders/Surface/Water.shadergraph"])
    objects_by_file = {}
    examples = []
    result["animations"] = {}
    for guid, (path, blob) in entries.items():
        if not path.endswith(".controller"):
            continue
        for kind, _, data in documents(blob):
            if kind != 1102:
                continue
            motion = yaml.load(data, Loader=UnityLoader)["AnimatorState"]["m_Motion"]
            if motion.get("guid") in entries:
                clip = next(documents(entries[motion["guid"]][1]))[2]
                animation = yaml.load(clip, Loader=UnityLoader)["AnimationClip"]
                result["animations"][guid] = animation["m_PositionCurves"][0]["curve"]["m_Curve"]
    result["prop_materials"] = {}
    if output_folder:
        for path, blob in by_path.items():
            if not path.startswith("Samples~/Examples/Audio/") or not path.endswith((".flac", ".wav")):
                continue
            target = output_folder / (Path(path).stem + ".wav")
            if path.endswith(".wav"):
                target.write_bytes(blob)
            else:
                try:
                    from imageio_ffmpeg import get_ffmpeg_exe
                except ImportError:
                    print("Install imageio-ffmpeg to convert the example audio.")
                    continue
                subprocess.run([get_ffmpeg_exe(), "-loglevel", "error", "-y", "-f", "flac", "-i", "pipe:0",
                                "-c:a", "pcm_s16le", str(target)], input=blob, check=True)
        (output_folder / "Logomark.png").write_bytes(by_path["Editor/Icons/Logomark.png"])
        (output_folder / "Island.fbx").write_bytes(by_path["Samples~/Main/Props/Island/Island.fbx"])
    instances = {}
    hierarchies = {}
    result["material_shaders"] = {}
    material_parents = {}
    missing = set()
    for guid, (path, data) in entries.items():
        if path.endswith(".mat"):
            for kind, _, blob in documents(data):
                if kind == 21:
                    material = yaml.load(blob, Loader=UnityLoader)["Material"]
                    shader_guid = material.get("m_Shader", {}).get("guid")
                    result["material_shaders"][guid] = entries.get(shader_guid, ("",))[0]
                    parent = material.get("m_Parent", {}).get("guid")
                    if parent:
                        material_parents[guid] = parent
                    saved = material.get("m_SavedProperties", {})
                    result["prop_materials"][guid] = {
                        key: value for field in ("m_Colors", "m_Floats")
                        for item in saved.get(field, []) for key, value in item.items()
                        if key in ("_Color", "_BaseColor", "_Smoothness", "_Metallic")}
                    result["materials"][guid] = {key: value for field in ("m_Colors", "m_Floats", "m_Ints")
                                                 for item in saved.get(field, []) for key, value in item.items()
                                                 if key.startswith("_Crest_") or key in ("_Amplitude", "_Frequency", "_Speed")}
            continue
        if not path.endswith((".asset", ".prefab", ".unity")):
            continue
        objects = {}
        transforms = {}
        renderers = {}
        meshes = {}
        host_rows = objects_by_file.setdefault(guid, [])
        for kind, file_id, blob in documents(data):
            if kind == 1:
                if b"  m_Name:" not in blob and b"m_CorrespondingSourceObject:" in blob:
                    alias = yaml.load(blob, Loader=UnityLoader)["GameObject"]
                    objects[file_id] = {"owner_instance": str(alias["m_PrefabInstance"]["fileID"]),
                                        "owner_object": str(alias["m_CorrespondingSourceObject"]["fileID"])}
                    continue
                name = re.search(rb"^  m_Name: (.*)$", blob, re.M)
                objects[file_id] = {"name": name[1].decode() if name else "",
                                    "active": b"  m_IsActive: 0" not in blob}
                continue
            if kind == 4 and b"  m_LocalPosition:" in blob:
                pose = yaml.load(blob, Loader=UnityLoader)["Transform"]
                transforms[pose["m_GameObject"]["fileID"]] = {
                    "id": file_id, "parent": pose["m_Father"], "position": pose["m_LocalPosition"],
                    "rotation": pose["m_LocalRotation"], "scale": pose["m_LocalScale"]}
                continue
            if kind in (96, 198, 199):
                label, item = next(iter(yaml.load(blob, Loader=UnityLoader).items()))
                if kind == 96:
                    settings = {"lifetime": item["m_Time"], "spacing": item["m_MinVertexDistance"],
                                "width": item["m_Parameters"]["widthMultiplier"],
                                "curve": item["m_Parameters"]["widthCurve"]["m_Curve"]}
                elif kind == 198:
                    initial = item["InitialModule"]
                    settings = {"rate": item["EmissionModule"]["rateOverDistance"]["scalar"],
                                "time_scale": item["simulationSpeed"], "drag": item["ClampVelocityModule"]["drag"]["scalar"],
                                "lifetime": initial["startLifetime"]["scalar"], "size": initial["startSize"]["scalar"],
                                "speed": initial["startSpeed"]["scalar"], "local": item["moveWithTransform"]}
                else:
                    settings = {"materials": item["m_Materials"]}
                host_rows.append({"class": label, "id": file_id, "game_object": item["m_GameObject"],
                                  "enabled": item.get("m_Enabled", 1), "settings": settings})
            if kind in (20, 23, 54, 65, 82, 95, 108, 135, 136) and b"  m_GameObject:" in blob:
                name, props = next(iter(yaml.load(blob, Loader=UnityLoader).items()))
                host_rows.append({"class": name, "id": file_id, "game_object": props["m_GameObject"],
                                  "enabled": props.get("m_Enabled", 1), "settings": props})
            if kind == 23 and b"  m_Materials:" in blob:
                renderer = yaml.load(blob, Loader=UnityLoader)["MeshRenderer"]
                renderers[file_id] = renderer
                continue
            if kind == 33 and b"  m_Mesh:" in blob:
                mesh = yaml.load(blob, Loader=UnityLoader)["MeshFilter"]
                meshes[mesh["m_GameObject"]["fileID"]] = mesh["m_Mesh"]
                continue
            if kind == 1001:
                instance = yaml.load(blob, Loader=UnityLoader)["PrefabInstance"]
                mod = instance["m_Modification"]
                edits = mod["m_Modifications"]
                source_guid = instance["m_SourcePrefab"].get("guid")
                if entries.get(source_guid, ("",))[0].endswith("/Island.fbx"):
                    # Unity model prefabs expose their root components through instance edits.
                    material = next(e for e in edits if e["propertyPath"] == "m_Materials.Array.data[0]")
                    obj = next(e["target"]["fileID"] for e in edits if e["propertyPath"] == "m_Name")
                    root = next(e["target"]["fileID"] for e in edits if e["propertyPath"] == "m_LocalPosition.x")
                    objects_by_file[source_guid] = [{
                        "class": "MeshRenderer", "id": material["target"]["fileID"], "enabled": 1,
                        "game_object": {"fileID": obj}, "mesh": {"guid": source_guid, "scale": model_scales[source_guid]},
                        "settings": {"m_Materials": [material["objectReference"]]},
                        "transform": {"id": root, "position": dict(x=0,y=0,z=0),
                                      "rotation": dict(x=0,y=0,z=0,w=1), "scale": dict(x=1,y=1,z=1)}}]
                instances.setdefault(guid, []).append({
                    "id": file_id, "source": instance["m_SourcePrefab"].get("guid"),
                    "parent": mod.get("m_TransformParent", {}).get("fileID", 0),
                    "edits": edits, "removed": [obj["fileID"] for obj in mod.get("m_RemovedComponents", [])]})
                edits = [edit for edit in edits if edit["propertyPath"].startswith("_")]
                if edits:
                    result["overrides"][f"{guid}:{file_id}"] = edits
                continue
            match = SCRIPT.search(blob) if kind == 114 else None
            if not match:
                continue
            script = entries.get(match[1].decode(), ("",))[0]
            if Path(script).stem == "ExamplesController":
                controller = yaml.load(blob, Loader=UnityLoader)["MonoBehaviour"]
                examples = [item["guid"] for item in controller["_Prefabs"]]
            if Path(script).stem in ("SimpleMotion", "RandomMotion", "RippleGenerator", "PlayerControl"):
                props = yaml.load(blob, Loader=UnityLoader)["MonoBehaviour"]
                host_rows.append({"class": Path(script).stem, "id": file_id, "game_object": props["m_GameObject"],
                                  "enabled": props.get("m_Enabled", 1), "settings": expand_refs(props)})
            if not script.startswith("Runtime/Scripts/"):
                continue
            # Byte masks can look like octal numbers to a YAML 1.1 reader.
            blob = re.sub(rb"(_PowerDisabled: )([01]{28})", rb'\1"\2"', blob)
            component = yaml.load(blob, Loader=UnityLoader)["MonoBehaviour"]
            settings = expand_refs(component)
            if "_PowerDisabled" in settings:
                settings["_PowerDisabled"] = list(bytes.fromhex(settings["_PowerDisabled"]))
            record = {"game_object": component.get("m_GameObject"), "class": Path(script).stem, "id": file_id, "settings": settings,
                      "enabled": component.get("m_Enabled", 1)}
            managed = {str(v["rid"]): k for k, v in component.items()
                       if k.startswith("_") and isinstance(v, dict) and "rid" in v}
            if managed:
                record["managed_keys"] = managed
            if path.endswith(".asset"):
                result["assets"][guid] = record
            else:
                result["components"].setdefault(guid, []).append(record)
            for ref in re.findall(rb"guid: ([a-f0-9]{32})", blob):
                if ref.decode() not in entries and not ref.startswith(b"00000000"):
                    missing.add(ref.decode())
        for obj, pose in transforms.items():
            pose["active"] = objects.get(obj, {}).get("active", True)
            pose["object_id"] = str(obj)
        hierarchies[guid] = {pose["id"]: pose for pose in transforms.values()}
        for component in result["components"].get(guid, []) + host_rows:
            obj = component["game_object"]["fileID"]
            component.update(objects.get(obj, {}))
            if component["class"] == "MeshRenderer":
                component["mesh"] = meshes.get(obj, {})
            if obj in transforms:
                component["transform"] = transforms[obj]
                component["ancestors"] = transform_chain(hierarchies[guid], transforms[obj]["parent"]["fileID"])
            source = component["settings"].get("_Data") or {}
            if isinstance(source, dict):
                renderer = renderers.get(source.get("_Renderer", {}).get("fileID"))
                if renderer:
                    component["mesh"] = meshes.get(renderer["m_GameObject"]["fileID"], {})
                    component["materials"] = renderer["m_Materials"]
    # ShapeWaves.DefaultSpectrum constructs WaveSpectrum when the asset is unset.
    wave_source = by_path["Runtime/Scripts/Waves/WaveSpectrum.cs"].decode("utf-8-sig")
    defaults = {"_PowerDisabled": [0] * 14, "_Version": 0, "_ShowAdvancedControls": 0, "_Model": 0}
    for key in ("_Multiplier", "_Chop", "_GravityScale", "_WaveDirectionVariance"):
        defaults[key] = float(re.search(key + r" = ([-0-9.]+)f;", wave_source)[1])
    for key in ("_PowerLogarithmicScales", "_ChopScales", "_GravityScales", "_Attenuation"):
        values = re.search(key + r" = new float\[k_NumberOfOctaves\] \{([^}]+)\}", wave_source)[1]
        defaults[key] = [float(x.strip().rstrip("f")) for x in values.split(",")]
        if len(defaults[key]) != 14:
            raise ValueError("Invalid default octave count")
    result["default_spectrum"] = defaults
    result["examples"] = examples
    if examples:
        shell = next(g for g, (p, _) in entries.items() if p.endswith("/Examples.unity"))
        for example in examples:
            instances.setdefault(example, []).extend(instances[shell])
    combined = {g: result["components"].get(g, []) + rows for g, rows in objects_by_file.items()}
    expanded = resolve_instances(combined, instances, hierarchies)
    host_classes = {row["class"] for rows in objects_by_file.values() for row in rows}
    result["scenes"] = {g: [r for r in rows if r["class"] not in host_classes]
                        for g, rows in expanded.items()}
    result["objects"] = {g: [r for r in rows if r["class"] in host_classes]
                         for g, rows in expanded.items() if entries[g][0].endswith(".unity") or g in examples}
    result["material_parents"] = material_parents
    for guid in material_parents:
        seen = {guid}
        current = guid
        while current in material_parents:
            current = material_parents[current]
            if current in seen:
                raise ValueError(f"Material parent cycle at {current}")
            seen.add(current)
            if current not in result["materials"]:
                if current not in entries:
                    missing.add(current)
                break
            result["prop_materials"][guid] = {**result["prop_materials"][current], **result["prop_materials"][guid]}
            result["materials"][guid] = {**result["materials"][current], **result["materials"][guid]}
    result["external_guids"] = sorted(missing)
    result["sha256"] = hashlib.sha256(package.read_bytes()).hexdigest()
    return result


def preserve_ids(value):
    # JSON numbers in Godot cannot represent Unity's 64-bit IDs exactly.
    if isinstance(value, list):
        return [preserve_ids(item) for item in value]
    if isinstance(value, dict):
        return {k: str(v) if k in ("id", "rid", "fileID") else preserve_ids(v)
                for k, v in value.items()}
    return value


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("package", type=Path)
    parser.add_argument("--output", type=Path, default=Path("production/.local/crest510/settings.json"))
    args = parser.parse_args()
    data = preserve_ids(read(args.package, args.output.parent))
    args.output.parent.mkdir(parents=True, exist_ok=True)
    args.output.write_text(json.dumps(data, allow_nan=False, indent=2) + "\n", encoding="utf-8")
    print({key: len(data[key]) for key in ("assets", "components", "overrides", "external_guids")})


if __name__ == "__main__":
    main()
