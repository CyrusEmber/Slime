"""Local model production commands."""
import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest='command', required=True)
    inspect = commands.add_parser('inspect-glb', help='Read a local GLB without registration')
    inspect.add_argument('path', type=Path)
    inspect.add_argument('--topology', action='store_true', help='Check edges after exact position welding per primitive')
    inspect.add_argument('--parts', action='store_true', help='Include per-primitive measurements')
    inspect.add_argument('--components', action='store_true', help='Count exact-position connected regions per primitive')
    inspect.add_argument('--symmetry', choices=['x','y','z'], help='Search for an axis-aligned mirror plane by sampled vertex agreement')
    inspect.add_argument('--tolerance-mm', type=float, help='Mirror vertex match radius (default 1 percent of maximum extent)')
    inspect.add_argument('--sections', type=float, nargs='+', metavar='PERCENT',
                         help='Slice positions along projected bounds, e.g. 25 50 75')
    inspect.add_argument('--normal', type=float, nargs=3, default=[0,1,0], help='glTF XYZ plane normal')
    inspect.add_argument('--thickness', action='store_true', help='Sample inward normal chords on closed meshes')
    inspect.add_argument('--curvature', action='store_true', help='Sample principal and section curvature')
    inspect.add_argument('--radius-mm', type=float, help='Surface curvature fit radius in source millimeters')
    inspect.add_argument('--svg', type=Path, help='Write section plots to a new SVG')
    inspect.add_argument('--details', type=Path, help='Write full section coordinates and samples to new JSON')
    spatial = commands.add_parser('analyze', help='Measure the pinned original GLB')
    spatial.add_argument('model', choices=('hero1', 'ashen_dawn'))
    spatial.add_argument('--views', help='Comma-separated source projections, e.g. front,left')
    spatial.add_argument('--review', action='store_true', help='Build Hero1 board source views')
    art = commands.add_parser('register', help='Prepare annotated reference views')
    art.add_argument('model', choices=('hero1', 'ashen_dawn'))
    art.add_argument('--design', required=True)
    query = commands.add_parser('context', help='Read pinned images and spatial evidence')
    query.add_argument('model')
    query.add_argument('part')
    query.add_argument('--revision', help='Default latest, current for --brief')
    query.add_argument('--views', help='Default front,left, front for --brief')
    query.add_argument('--focus', help='Default silhouette,fit, silhouette for --brief')
    query.add_argument('--interval', nargs=2, type=float)
    query.add_argument('--frame', choices=('world', 'local'), default='world')
    query.add_argument('--design')
    query.add_argument('--feature', choices=('front',))
    query.add_argument('--brief', action='store_true', help='Return only task-specific part evidence')
    query.add_argument('--skip-originals', action='store_true', help='Use brief visual context without opening original models')
    pair = commands.add_parser('pair', help='Join two existing matched screenshots, A on the left')
    pair.add_argument('a', type=Path)
    pair.add_argument('b', type=Path)
    pair.add_argument('output', type=Path)
    export = commands.add_parser('compare', help='Export pinned review layers')
    export.add_argument('model')
    export.add_argument('part')
    export.add_argument('--a', default='ref')
    export.add_argument('--b', default='latest')
    export.add_argument('--view', default='front')
    export.add_argument('--mode', default='pair')
    export.add_argument('--opacity', type=float, default=.5)
    export.add_argument('--brief', action='store_true', help='Print export path, comparison limits and warnings')
    for command in (pair, export):
        command.add_argument('--crop', type=int, nargs=4, metavar=('X','Y','W','H'),
                             help='Same pixel rectangle per panel, measured from top left')
    assembly = commands.add_parser('assemble', help='Verify an Ashen Dawn assembly')
    assembly.add_argument('model', choices=('ashen_dawn',))
    assembly.add_argument('--revision', default='latest')
    assembly.add_argument('--confirmed', action='store_true')
    assembly.add_argument('--blender', default='blender')
    sync = commands.add_parser('sync', help='Sync a saved draft or re-render latest with changed settings. Use --watch for drafts.')
    sync.add_argument('model', nargs='?')
    sync.add_argument('part', nargs='?')
    sync.add_argument('--watch', action='store_true')
    sync.add_argument('--blender', default='blender')
    publish = commands.add_parser('publish', help='Submit draft.blend with required part views and GLBs. Use auto for the next version.')
    for key in ('model','part','version','blend'):
        publish.add_argument(key)
    publish.add_argument('--changes',required=True)
    publish.add_argument('--evidence',action='append',required=True)
    publish.add_argument('--blender',default='blender')
    commands.add_parser('audit',help='Verify catalog media and source availability')
    versions=commands.add_parser('version',help='Manage local model snapshots')
    versions.add_argument('action',choices=['draft','recover','discard','adopt','preview','video'])
    for name in ('model','part','version'):
        versions.add_argument(name)
    versions.add_argument('--blender',default='blender')
    args = parser.parse_args()
    if args.command == 'inspect-glb':
        import struct
        if __package__:
            from .model_spatial import inspect_glb
        else:
            from model_spatial import inspect_glb
        try:
            analysis = args if args.sections or args.thickness or args.curvature or args.svg or args.details or args.components or args.symmetry else None
            if args.tolerance_mm is not None and not args.symmetry:
                parser.error('--tolerance-mm requires --symmetry')
            if args.radius_mm is not None and not args.curvature:
                parser.error('--radius-mm requires --curvature')
            result = inspect_glb(args.path, parts=args.parts, topology=args.topology, analysis=analysis)
        except (ValueError, OSError, KeyError, IndexError, TypeError, OverflowError, struct.error) as error:
            parser.error(f'{args.path}: {error}')
    if args.command=='version':
        if __package__:
            from .model_storage import change
        else:
            from model_storage import change
        result=change(ROOT,args.model,args.part,args.version,args.action,args.blender)
    if args.command == 'sync':
        if __package__:
            from .model_sync import DraftWatcher, sync
        else:
            from model_sync import DraftWatcher, sync
        if args.watch:
            if args.model or args.part:
                parser.error('use sync --watch without a model or part')
            try:
                DraftWatcher(ROOT, args.blender).run()
            except KeyboardInterrupt:
                return
        if not args.model or not args.part:
            parser.error('use sync <model> <part> or sync --watch')
        result = sync(ROOT, args.model, args.part, args.blender)
    if args.command == 'publish':
        if __package__:
            from .model_publish import publish
        else:
            from model_publish import publish
        result = publish(ROOT,args.model,args.part,args.version,args.blend,args.changes,args.evidence,args.blender)
    if args.command == 'audit':
        if __package__:
            from .model_catalog import audit
        else:
            from model_catalog import audit
        result = audit(ROOT)
        if result['errors']:
            print(json.dumps(result,indent=2))
            raise SystemExit(1)
    if args.command == 'assemble':
        if __package__:
            from .model_assembly import assemble
        else:
            from model_assembly import assemble
        try:
            result = assemble(ROOT, args.blender, args.revision, args.confirmed)
        except (ValueError, OSError, KeyError) as error:
            parser.error(str(error))
        if result.get('issues'):
            print(json.dumps(result, indent=2))
            raise SystemExit(1)
    if args.command == 'pair':
        if __package__:
            from .model_compare import pair_files
        else:
            from model_compare import pair_files
        try:
            pair_files(args.a, args.b, args.output, args.crop)
        except (ValueError, OSError) as error:
            parser.error(str(error))
        result = dict(export=args.output.as_posix())
    if args.command == 'compare':
        if __package__:
            from .model_compare import compare, key, PRODUCTION, local
        else:
            from model_compare import compare, key, PRODUCTION, local
        try:
            result, png = compare(ROOT, args.model, args.part, args.a, args.b, args.view, args.mode, args.opacity,
                                  crop=args.crop)
            output = local(ROOT, Path('production/.local') / args.model / 'exports' / (key(result)+'.png'))
            output.parent.mkdir(parents=True, exist_ok=True)
            output.write_bytes(png)
            result['export'] = output.relative_to(ROOT).as_posix()
            if args.brief:
                result = {k: result[k] for k in ('export', 'limits', 'warnings') if k in result}
        except (ValueError, OSError, KeyError) as error:
            parser.error(str(error))
    if args.command == 'context':
        if __package__:
            from .model_context import context, working_context
        else:
            from model_context import context, working_context
        try:
            lookup = working_context if args.brief else context
            revision = args.revision or ('current' if args.brief else 'latest')
            views = args.views or ('front' if args.brief else 'front,left')
            focus = args.focus or ('silhouette' if args.brief else 'silhouette,fit')
            if args.skip_originals and (not args.brief or 'fit' in focus.split(',') or args.interval or args.feature):
                parser.error('--skip-originals requires --brief without fit or section measurements')
            result = lookup(ROOT, args.model, args.part, revision, views.split(','), focus.split(','),
                            args.interval, args.frame, args.design, args.feature, skip_originals=args.skip_originals)
        except (ValueError, OSError, KeyError) as error:
            parser.error(str(error))
        print(json.dumps(result, separators=(',', ':')))
        return
    if args.command == 'register':
        if __package__:
            from .model_art import register
        else:
            from model_art import register
        index = register(ROOT, args.model, args.design)
        result = dict(id=index['id'], views=len(index['views']), missing=[v['part']+'/'+v['view']
                      for v in index['views'] if v['visibility'] == 'missing'])
    if args.command == 'analyze':
        if __package__:
            from .model_spatial import analyze, write_baseline, write_record
            from .model_body import body, greave_sections
        else:
            from model_spatial import analyze, write_baseline, write_record
            from model_body import body, greave_sections
        report, surfaces = analyze(ROOT, args.model)
        path = write_baseline(ROOT, report)
        if args.review:
            if args.model != 'hero1':
                parser.error('--review requires hero1')
            if __package__:
                from .model_projection import hero_previews
            else:
                from model_projection import hero_previews
            hero_previews(path.parent, report, surfaces)
        record = body(report, surfaces)
        write_record(path.parent / (record['id'] + '.json'), record)
        result = dict(baseline=path.relative_to(ROOT).as_posix(), meshes=len(surfaces),
                      height_mm=report['height_mm'], grounding_error_mm=report['grounding_error_mm'],
                      max_error_mm=max(m['round_trip_error_mm'] for m in report['meshes']))
        result['body'] = record['id']
        if args.model == 'ashen_dawn':
            node = next(n['node'] for n in report['nodes'] if n['name'] == 'tripo_part_1')
            result['sections'] = greave_sections(path.parent, record, next(s for s in surfaces if s.node == node))
        if args.views:
            if __package__:
                from .model_projection import projection
            else:
                from model_projection import projection
            result['projections'] = {view: projection(path.parent, report, record, surfaces, view)
                                     for view in args.views.split(',')}
    json.dump(result, sys.stdout, indent=2)
    print()


if __name__ == '__main__':
    main()
