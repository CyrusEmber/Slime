"""Sync Hero1 armor from its standalone projects using the board publisher."""
import argparse
from pathlib import Path

from model_sync import sync


PARTS = ('helmet', 'cuirass', 'shoulder_r', 'arms', 'hands', 'fauld', 'cuisse',
         'knee', 'greave_l', 'boot')


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--part', choices=PARTS)
    parser.add_argument('--blender', default='blender')
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    for part in (args.part,) if args.part else PARTS:
        result = sync(root, 'hero1', part, args.blender)
        print(result['id'], '已同步' if result.get('unchanged') else '已送审', flush=True)


if __name__ == '__main__':
    main()
