import hashlib
import json
import tempfile
import threading
import unittest
from pathlib import Path
from urllib.error import HTTPError
from urllib.request import Request, urlopen

from tools import model_board as board
from tools.review_media import PREVIOUS_HOODS


class ModelBoardTest(unittest.TestCase):
    def setUp(self):
        self.root = Path(self.enterContext(tempfile.TemporaryDirectory()))

    def test_unregistered_output_is_ignored(self):
        stale=self.root/'output/hero1_helmet_v99'
        stale.mkdir(parents=True)
        (stale/'Front.png').write_bytes(b'old')
        self.assertFalse(board.scan(self.root)[0]['models'])

    def test_runs_follow_assembly_and_expire_old_clips(self):
        home = self.root / 'production/models/hero1'
        latest = home / 'assembly/latest'
        latest.mkdir(parents=True)
        (home / 'model.json').write_text(json.dumps(dict(
            id='hero1', title='Hero', sources={}, parts=dict(run=dict(
                assembly_runs=[dict(source='run_front', label='Front', rank=1)])))))
        query = dict(model=['hero1'], part=['run'], key=['sheet1'])

        def refresh(version):
            mesh = latest / 'center.glb'
            mesh.write_bytes(version.encode())
            sha = hashlib.sha256(mesh.read_bytes()).hexdigest()
            (latest / 'revision.json').write_text(json.dumps(dict(version=version)))
            (latest / 'preview.json').write_text(json.dumps(dict(
                source=f'production/.local/hero1/assembly/{version}/model.blend',
                profile=dict(frame='hero1/assembly'), files=dict(center=dict(file='center.glb', sha256=sha)))))
            return self.root / 'production/.local/hero1/run' / sha / 'run_front.mp4'

        before, _ = board.board_data(self.root, '/api/history',
                                    dict(model=['hero1'], part=['run']), board.Inputs())
        self.assertEqual(before['versions'], [])
        self.assertFalse((latest/'revision.json').exists())
        movie = refresh('v10')
        movie.parent.mkdir(parents=True)
        movie.write_bytes(b'clip')
        inputs = board.Inputs()
        data, media = board.board_data(self.root, '/api/detail', query, inputs)
        self.assertEqual(media[data['rows']['sheet1']['video']], movie)
        refresh('v11')
        self.assertTrue(inputs.changed())
        data, media = board.board_data(self.root, '/api/detail', query, board.Inputs())
        row = data['rows']['sheet1']
        self.assertIn('V11', row['label'])
        self.assertNotIn('video', row)
        self.assertEqual(media[row['meshes']['center']['key']].read_bytes(), b'v11')

    def test_review_media(self):
        base = self.root / 'screenshots'
        subject = base / 'temporary/移动/跳跃'
        for version in ('v2', 'v10', 'draft'):
            path = subject / version
            path.mkdir(parents=True)
            (path / 'motion.mp4').write_bytes(b'movie')
        for name in ('base', 'trial', 'broken'):
            folder = base / 'islet' / name
            folder.mkdir(parents=True)
            (folder / 'hero.png').touch()
        (folder / 'meta.json').write_text('{')
        meta = base / 'islet/trial/meta.json'
        meta.write_text(json.dumps(dict(label='trial', baseline='base', shots=['hero', '../escape'])))
        data, images = board.scan(self.root)
        rounds, temporary = [m for m in data['models'] if m.get('gallery')]
        a, b = rounds['parts'][0]['versions']
        self.assertEqual(set(a['views']), {'hero'})
        self.assertEqual(images[b['views']['hero'][0]], base / 'islet/base/hero.png')
        self.assertEqual(temporary['parts'][0]['id'], '移动/跳跃')
        versions = temporary['parts'][0]['versions']
        self.assertEqual([v['label'] for v in versions], ['v10', 'v2'])
        self.assertTrue(all(not v['views'] and v['video'] for v in versions))
        self.assertEqual(images[versions[0]['video']], subject / 'v10/motion.mp4')
        meta.write_text(json.dumps(dict(label='trial', baseline='../base', shots=['hero'])))
        self.assertEqual([m['name'] for m in board.scan(self.root)[0]['models'] if m.get('gallery')], ['临时看板'])

    def test_discard_temporary_only(self):
        base = self.root / 'screenshots'
        for folder in ('review/demo', 'temporary/demo', 'temporary/战斗/demo', 'temporary/移动/demo'):
            for version in ('v1-轻扑', 'v2-蓄力'):
                path = base / folder / version
                path.mkdir(parents=True)
                (path / 'motion.mp4').touch()
        http = self.enterContext(board.server(self.root))
        threading.Thread(target=http.serve_forever, daemon=True).start()
        self.addCleanup(http.shutdown)
        url = f'http://127.0.0.1:{http.server_port}'
        model = 'review-临时看板'

        def remove(part, group=model, origin=url):
            payload = json.dumps(dict(model=group, part=part)).encode()
            request = Request(url+'/api/temporary/delete', data=payload,
                              headers={'Content-Type': 'application/json', 'Origin': origin})
            with urlopen(request, timeout=5) as response:
                self.assertTrue(json.load(response))

        def index():
            with urlopen(url+'/api/index', timeout=5) as response:
                return [m['id'] for m in json.load(response)['models']]

        self.assertEqual(index(), [model])
        extra = base / 'temporary/战斗/demo/v1-轻扑/notes.txt'
        extra.touch()
        for part, group, origin, status in [('战斗/demo', model, 'https://example.org', 403),
                                            ('战斗/demo', 'review-环境', url, 409),
                                            ('../review/demo', model, url, 409),
                                            ('战斗/demo', model, url, 409)]:
            with self.assertRaises(HTTPError) as error:
                remove(part, group, origin)
            self.assertEqual(error.exception.code, status)
            error.exception.close()
        self.assertTrue(extra.with_name('motion.mp4').exists())
        extra.unlink()
        remove('战斗/demo')
        self.assertFalse((base/'temporary/战斗/demo').exists())
        self.assertEqual(index(), [model])
        remove('移动/demo')
        self.assertEqual(index(), [])
        self.assertTrue((base/'review/demo/v1-轻扑/motion.mp4').exists())
        self.assertTrue((base/'temporary/demo/v2-蓄力/motion.mp4').exists())

    def test_shoreline_comparison_only_appears_under_environment(self):
        folder = self.root / 'screenshots/review/20261221-182527-water-shoreline'
        for version in ('v1', 'v2'):
            path = folder / version
            path.mkdir(parents=True)
            (path / 'motion.mp4').touch()
            (path / '022.png').touch()
        data, media = board.scan(self.root)
        self.assertEqual([m['name'] for m in data['models'] if m.get('gallery')], ['环境'])
        item = next(m for m in data['models'] if m['name'] == '环境')['parts'][0]
        self.assertEqual(item['name'], '浅水 · 岸线近景')
        for row, version, label in zip(item['versions'], ('v2', 'v1'), ('优化后', '优化前'), strict=True):
            self.assertEqual(row['label'], label)
            self.assertEqual(media[row['video']], folder / version / 'motion.mp4')
            self.assertEqual(media[row['views']['沙滩水线 1'][0]], folder / version / '022.png')

    def test_hero1_game_reviews_share_model_menu_only(self):
        home = self.root / 'production/models/hero1'
        home.mkdir(parents=True)
        (home.parent / '.gdignore').touch()
        sheet = dict(label='V1', rank=1, views={}, refs={}, projections={})
        manifest = dict(id='hero1', title='灰烬朝圣者', sources={}, parts=dict(helmet=dict(sheets=[sheet])))
        (home / 'model.json').write_text(json.dumps(manifest))
        base = self.root / 'screenshots/review'
        halo = base / '20261219-225455-hero1-run-ember'
        for folder in (halo, base / 'demo'):
            for version in ('v1', 'v2'):
                path = folder / version
                path.mkdir(parents=True)
                (path / 'front.png').touch()
                (path / 'motion.mp4').touch()

        def request(route, **params):
            return board.board_data(self.root, '/api/'+route, {k: [v] for k, v in params.items()}, board.Inputs())

        for data, _ in (board.scan(self.root), request('index')):
            hero, = data['models']
            self.assertEqual(hero['id'], 'hero1')
            self.assertFalse(hero.get('gallery'))
            helmet, effect = hero['parts']
            self.assertFalse(helmet.get('gallery'))
            self.assertEqual(effect['id'], 'game_halo')
            self.assertTrue(effect['gallery'])
        menu, _ = request('gallery', model='review-自定义对比')
        self.assertEqual(menu['parts'], [])
        item, media = request('history', model='hero1', part='game_halo')
        self.assertEqual([v['label'] for v in item['versions']], ['v2', 'v1'])
        for row in item['versions']:
            self.assertEqual(media[row['views']['正面'][0]], halo / row['label'] / 'front.png')
            self.assertEqual(media[row['video']], halo / row['label'] / 'motion.mp4')

        polish = base / '20261222-124056-hero1-material-polish'
        shots = ('front', 'face', 'chest', 'arm', 'hands', 'belt', 'legs', 'boots', 'back', 'sword')
        for label in ('v1', 'v2'):
            folder = polish / label
            folder.mkdir(parents=True)
            for stem in shots:
                (folder / (stem + '.png')).touch()
            (folder / 'motion.mp4').touch()
        key = 'game_hero1_material_polish'
        index, _ = request('index')
        hero = next(m for m in index['models'] if m['id'] == 'hero1')
        self.assertIn(key, [p['id'] for p in hero['parts'] if p.get('gallery')])
        item, media = request('history', model='hero1', part=key)
        for row, label in zip(item['versions'], ('v2', 'v1'), strict=True):
            self.assertEqual([media[v[0]] for v in row['views'].values()],
                             [polish / label / (stem + '.png') for stem in shots])
            self.assertEqual(media[row['video']], polish / label / 'motion.mp4')

        perf = base / board.HERO1_REVIEWS['game_gpu_final'][1]
        for label in ('v1', 'v2'):
            folder = perf / label
            folder.mkdir(parents=True)
            for name in ('02-chest.png', 'solo-chest.png', 'solo-back.png', 'motion.mp4'):
                (folder / name).touch()
        results = dict(v1=dict(chest=dict(p50=15, solo=dict(p50=4))),
                       v2=dict(chest=dict(p50=14, solo=dict(p50=3))))
        (perf / 'gpu.json').write_text(json.dumps(dict(results=results, device='RTX', frames=480,
                                                      captions=dict(v1='Baseline', v2='Final'))))
        item, media = request('history', model='hero1', part='game_gpu_final')
        self.assertEqual(item['benchmark'], dict(device='RTX', frames=480))
        for row, label, caption in zip(item['versions'], ('v2', 'v1'), ('Final', 'Baseline'), strict=True):
            self.assertEqual(row['label'], label)
            self.assertEqual(row['caption'], caption)
            self.assertEqual(row['gpu'], results[label])
            self.assertEqual(media[row['views']['单测胸甲'][0]], perf / label / 'solo-chest.png')
            self.assertEqual(media[row['views']['单测披风'][0]], perf / label / 'solo-back.png')

        assembly = base / board.HERO1_REVIEWS['game_assembly_island'][1]
        for version in ('v1', 'v2', 'vespers'):
            path = assembly / version
            path.mkdir(parents=True)
            for name in ('front.png', 'bust.png', 'play.png', 'motion.mp4'):
                (path / name).touch()
        item, media = request('history', model='hero1', part='game_assembly_island')
        self.assertEqual([v['label'] for v in item['versions']], ['v2', '持剑 · 环绕', 'v1'])
        for row, folder in zip(item['versions'], ('v2', 'vespers', 'v1')):
            self.assertEqual(media[row['views']['半身'][0]], assembly / folder / 'bust.png')
            self.assertEqual(media[row['views']['主场景'][0]], assembly / folder / 'play.png')
            self.assertEqual(media[row['video']], assembly / folder / 'motion.mp4')

        original = self.root / 'ref/models/hero1/artwork/定稿四视图-V3/01-front.png'
        original.parent.mkdir(parents=True)
        original.touch()
        for key in ('game_hood', 'game_hood_island'):
            current = base / board.HERO1_REVIEWS[key][1]
            hem = base / PREVIOUS_HOODS[key]['帽口']
            wool = base / PREVIOUS_HOODS[key]['羊毛']
            variants = ('v1', 'v2', 'rim', 'caban', 'shell', 'fibres', 'herringbone', 'drape')
            pairs = [folder / v for folder in (current, hem) for v in ('v1', 'v2')]
            for path in pairs + [wool / v for v in variants]:
                path.mkdir(parents=True)
                (path / 'front.png').touch()
                (path / 'oblique.png').touch()
                (path / 'motion.mp4').touch()
            item, media = request('history', model='hero1', part=key)
            self.assertEqual([row['label'] for row in item['versions'][:6]],
                             ['v2', 'v1', '帽口 · v2', '帽口 · v1', '羊毛 · v2', '羊毛 · v1'])
            self.assertEqual([Path(row['id']).name for row in item['versions'][6:]],
                             ['drape', 'rim', 'caban', 'herringbone', 'shell', 'fibres'])
            for row in item['versions']:
                self.assertEqual(media[row['video']], self.root / row['id'] / 'motion.mp4')
            self.assertEqual(list(item['artwork']), ['正面'])
            art = item['artwork']['正面']
            self.assertEqual(media[art['art'][0]], original)
            self.assertEqual(art['art'][1], [343, 16, 338, 338])
            self.assertEqual(art['crop'], [374, 90, 532, 532] if key == 'game_hood' else [340, 50, 600, 600])

        lighting = base / '20261222-143410-hero1-armor-light'
        for label in ('v1', 'v2'):
            folder = lighting / label
            folder.mkdir(parents=True)
            for stem in ('front', 'back', 'left', 'right', 'face', 'chest', 'legs', 'play'):
                (folder / (stem + '.png')).touch()
            (folder / 'motion.mp4').touch()
        item, media = request('history', model='hero1', part='game_hero1_lighting')
        self.assertEqual(set(item['artwork']), {'全身', '头盔兜帽', '胸甲', '腿甲'})
        for side in ('02-left.png', '03-right.png', '04-back.png'):
            (original.parent / side).touch()
        item, media = request('history', model='hero1', part='game_hero1_lighting')
        self.assertEqual([v['caption'] for v in item['versions']], ['调整后', '调整前'])
        self.assertEqual(set(item['artwork']), set(item['versions'][0]['views']) - {'游戏距离'})
        for title, name in [('全身', '01-front.png'), ('左侧', '02-left.png'),
                            ('右侧', '03-right.png'), ('背面披风', '04-back.png')]:
            self.assertEqual(media[item['artwork'][title]['art'][0]], original.parent / name)
        item, media = request('history', model='hero1', part='game_hero1_material_polish')
        self.assertEqual(set(item['artwork']), set(item['versions'][0]['views']) - {'剑与护手'})
        self.assertEqual(media[item['artwork']['胸甲']['art'][0]], original)
        menu, _ = request('gallery', model='review-自定义对比')
        self.assertEqual(menu['parts'], [])

    def test_bgm_streams_selected_electronic_mix_only(self):
        folder = self.root / 'output/bgm/dawdreamer'
        for version in ('3152-01', '3152-I-122'):
            (folder / version).mkdir(parents=True)
            (folder / version / 'I.ogg').write_bytes(version.encode())
        http = self.enterContext(board.server(self.root))
        threading.Thread(target=http.serve_forever, daemon=True).start()
        self.addCleanup(http.shutdown)
        base = f'http://127.0.0.1:{http.server_port}/bgm/'
        with urlopen(f'http://127.0.0.1:{http.server_port}/api/bgm', timeout=5) as response:
            self.assertEqual(json.load(response), ['/bgm/I.ogg'])
        with urlopen(Request(base+'I.ogg', headers={'Range': 'bytes=-3'}), timeout=5) as response:
            self.assertEqual(response.status, 206)
            self.assertEqual(response.headers['Content-Type'], 'audio/ogg')
            self.assertEqual(response.read(), b'122')
        for missing in ('O.ogg', '3152-01/I.ogg'):
            with self.assertRaises(HTTPError) as error:
                urlopen(base+missing, timeout=5)
            self.assertEqual(error.exception.code, 404)
            error.exception.close()

    def test_sfx_only_lists_and_streams_registered_recordings(self):
        for name in ('assets/audio/crawl.ogg', 'output/sonniss-primitive-v1/crawl.wav',
                     'output/sonniss-primitive-v1/private.wav'):
            path = self.root / name
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_bytes(b'test-audio')
        http = self.enterContext(board.server(self.root))
        threading.Thread(target=http.serve_forever, daemon=True).start()
        self.addCleanup(http.shutdown)
        base = f'http://127.0.0.1:{http.server_port}'
        with urlopen(base+'/api/sfx', timeout=5) as response:
            catalog = json.load(response)
        self.assertEqual(sum(map(len, catalog.values())), 2)
        for clip, mime in zip(catalog['蠕动摩擦'], ('audio/ogg', 'audio/wav'), strict=True):
            request = Request(base+clip['url'], headers={'Range': 'bytes=5-'})
            with urlopen(request, timeout=5) as response:
                self.assertEqual(response.status, 206)
                self.assertEqual(response.headers['Content-Type'], mime)
                self.assertEqual(response.read(), b'audio')
        with urlopen(base+'/sfx', timeout=5) as response:
            self.assertIn(b'/api/sfx', response.read())
        for missing in ('/sfx/0/0', '/sfx/../private.wav', '/sfx/2/2'):
            with self.assertRaises(HTTPError) as error:
                urlopen(base+missing, timeout=5)
            self.assertEqual(error.exception.code, 404)
            error.exception.close()

    def test_instrument_catalog_and_seek(self):
        folder = self.root / board.INSTRUMENTS
        folder.mkdir(parents=True)
        (folder / 'catalog.json').write_text('[{"id":106},{"id":404}]', encoding='utf8')
        (folder / '106.wav').write_bytes(b'RIFFtest')
        (folder / 'other.wav').write_bytes(b'private')
        http = self.enterContext(board.server(self.root))
        threading.Thread(target=http.serve_forever, daemon=True).start()
        self.addCleanup(http.shutdown)
        base = f'http://127.0.0.1:{http.server_port}'
        with urlopen(base+'/api/instruments', timeout=5) as response:
            self.assertEqual(json.load(response), [{'id':106}])
        with urlopen(Request(base+'/instruments/106.wav', headers={'Range':'bytes=4-'}), timeout=5) as response:
            self.assertEqual(response.status, 206)
            self.assertEqual(response.headers['Content-Type'], 'audio/wav')
            self.assertEqual(response.read(), b'test')
        for name in ('other.wav', '404.wav', '../106.wav', 'catalog.json'):
            with self.assertRaises(HTTPError) as error:
                urlopen(base+'/instruments/'+name, timeout=5)
            self.assertEqual(error.exception.code, 404)
            error.exception.close()

    def test_video_ranges(self):
        folder = self.root / 'screenshots/temporary/测试/demo/v1'
        folder.mkdir(parents=True)
        second=folder.with_name('v2')
        second.mkdir()
        (second/'motion.mp4').write_bytes(b'0123456789')
        (folder / 'motion.mp4').write_bytes(b'0123456789')
        http = self.enterContext(board.server(self.root))
        threading.Thread(target=http.serve_forever, daemon=True).start()
        self.addCleanup(http.shutdown)
        base = f'http://127.0.0.1:{http.server_port}'
        with urlopen(base + '/api', timeout=5) as response:
            clip = json.load(response)['models'][0]['parts'][0]['versions'][0]['video']
        for spec, expected in [('2-5', b'2345'), ('8-', b'89'), ('-3', b'789')]:
            with urlopen(Request(base+'/video/'+clip, headers={'Range': 'bytes='+spec}), timeout=5) as response:
                self.assertEqual(response.status, 206)
                self.assertEqual(response.headers['Accept-Ranges'], 'bytes')
                self.assertEqual(response.read(), expected)
        for endpoint, status in [('/video/'+clip, 416), ('/image/'+clip, 404), ('/video/unregistered', 404)]:
            with self.assertRaises(HTTPError) as error:
                urlopen(Request(base+endpoint, headers={'Range': 'bytes=10-'}), timeout=5)
            self.assertEqual(error.exception.code, status)
            error.exception.close()


        for action in ('archive','restore'):
            request=Request(base+'/'+action,data=b'{}',headers={'Content-Type':'application/json','Origin':base})
            with self.assertRaises(HTTPError) as error:
                urlopen(request,timeout=5)
            self.assertEqual(error.exception.code,403)
            error.exception.close()
