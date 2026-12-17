"""Local model production commands."""
import argparse
import json
import sys
from pathlib import Path

if __package__:
    from .model_inventory import inventory
else:
    from model_inventory import inventory

ROOT = Path(__file__).resolve().parents[1]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest='command', required=True)
    scan = commands.add_parser('inventory', help='Read-only legacy inventory')
    scan.add_argument('--blender', help='Inspect embedded dependencies in background Blender')
    scan.add_argument('--summary', action='store_true')
    rehearsal = commands.add_parser('rehearse', help='Test a full output restore in temporary storage')
    rehearsal.add_argument('--blender', required=True)
    work = commands.add_parser('stage-work', help='Copy legacy builder work without replacing existing files')
    work.add_argument('--blender', required=True)
    spatial = commands.add_parser('analyze', help='Measure the pinned original GLB')
    spatial.add_argument('model', choices=('hero1', 'ashen_dawn'))
    spatial.add_argument('--views', help='Comma-separated source projections, e.g. front,left')
    spatial.add_argument('--review', action='store_true', help='Build Hero1 board source views')
    art = commands.add_parser('register', help='Prepare annotated reference views')
    art.add_argument('model', choices=('hero1', 'ashen_dawn'))
    art.add_argument('--design', required=True)
    pilot = commands.add_parser('stage-pilot', help='Copy and verify the Ashen Dawn snapshots')
    pilot.add_argument('--blender', required=True)
    query = commands.add_parser('context', help='Read pinned images and spatial evidence')
    query.add_argument('model')
    query.add_argument('part')
    query.add_argument('--revision', default='latest')
    query.add_argument('--views', default='front,left')
    query.add_argument('--focus', default='silhouette,fit')
    query.add_argument('--interval', nargs=2, type=float)
    query.add_argument('--frame', choices=('world', 'local'), default='world')
    query.add_argument('--design')
    query.add_argument('--feature', choices=('front',))
    export = commands.add_parser('compare', help='Export pinned review layers')
    export.add_argument('model')
    export.add_argument('part')
    export.add_argument('--a', default='ref')
    export.add_argument('--b', default='latest')
    export.add_argument('--view', default='front')
    export.add_argument('--mode', default='pair')
    export.add_argument('--opacity', type=float, default=.5)
    assembly = commands.add_parser('assemble', help='Verify an Ashen Dawn assembly')
    assembly.add_argument('model', choices=('ashen_dawn',))
    assembly.add_argument('--revision', default='latest')
    assembly.add_argument('--confirmed', action='store_true')
    assembly.add_argument('--blender', default='blender')
    args = parser.parse_args()
    if args.command == 'stage-work':
        if __package__:
            from .model_migration import stage_work
        else:
            from model_migration import stage_work
        result = stage_work(ROOT, args.blender)
    if args.command == 'rehearse':
        if __package__:
            from .model_migration import rehearse
        else:
            from model_migration import rehearse
        result = rehearse(ROOT, args.blender)
        if result['unresolved_links'] or result['missing_inputs'] or result['active_writes']:
            print(json.dumps(result, indent=2))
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
        if result['issues']:
            print(json.dumps(result, indent=2))
            raise SystemExit(1)
    if args.command == 'compare':
        if __package__:
            from .model_compare import compare, key, PRODUCTION, local
        else:
            from model_compare import compare, key, PRODUCTION, local
        try:
            result, png = compare(ROOT, args.model, args.part, args.a, args.b, args.view, args.mode, args.opacity)
            output = local(ROOT, PRODUCTION / args.model / 'exports' / (key(result)+'.png'))
            output.parent.mkdir(parents=True, exist_ok=True)
            output.write_bytes(png)
            result['export'] = output.relative_to(ROOT).as_posix()
        except (ValueError, OSError, KeyError) as error:
            parser.error(str(error))
    if args.command == 'context':
        if __package__:
            from .model_context import context
        else:
            from model_context import context
        try:
            result = context(ROOT, args.model, args.part, args.revision, args.views.split(','),
                             args.focus.split(','), args.interval, args.frame, args.design, args.feature)
        except (ValueError, OSError, KeyError) as error:
            parser.error(str(error))
        print(json.dumps(result, separators=(',', ':')))
        return
    if args.command == 'stage-pilot':
        if __package__:
            from .model_pilot import stage
        else:
            from model_pilot import stage
        result = stage(ROOT, args.blender)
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
    if args.command == 'inventory':
        result = inventory(ROOT, args.blender)
        if args.summary:
            result = result['summary']
    json.dump(result, sys.stdout, indent=2)
    print()


if __name__ == '__main__':
    main()
