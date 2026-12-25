"""Run manually with a headless Chromium executable and websocket-client."""
import base64
import json
import subprocess
import sys
import tempfile
import threading
from pathlib import Path
from urllib.request import urlopen

import imageio_ffmpeg
import websocket
from PIL import Image

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
from tools.model_board import ROOT, server
from tools.model_records import Camera, Media, PRODUCTION, Revision, digest
from tools.review_media import HERO1_REVIEWS


def fixture(root):
    base = root / PRODUCTION / 'sample'
    base.mkdir(parents=True)
    (base.parent / '.gdignore').touch()
    source = root / 'sample.bin'
    source.write_bytes(b'board fixture')
    sha = digest(source)
    manifest = dict(id='sample', title='评审测试', sources={'original': dict(path=source.name, sha256=sha)})
    (base / 'model.json').write_text(json.dumps(manifest), encoding='utf-8')
    camera = Camera('front', 'Front', 'rest', [[1,0,0],[0,0,-1],[0,1,0]], 480, [0,0,480,960],
                    'studio', {'size': [480,960], 'center_mm': [120,18,325], 'samples': 8})
    for version in ('v2', 'v4', 'v9'):
        folder = base / 'parts/greave_l/history' / version
        folder.mkdir(parents=True)
        picture = folder / 'front.png'
        Image.new('RGBA', (480, 960), '#705434' if version == 'v2' else '#42768a').save(picture)
        media = [Media('front', 'render', camera.id, picture.name, digest(picture))]
        if version == 'v4':
            clip = folder / 'test.mp4'
            subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), '-loglevel', 'error', '-f', 'lavfi', '-i',
                            'testsrc2=size=320x180:rate=15', '-t', '4', '-c:v', 'libx264', '-pix_fmt', 'yuv420p',
                            '-movflags', '+faststart', str(clip)], check=True)
            media.append(Media('motion', 'video', camera.id, clip.name, digest(clip)))
            for name, duration in [('v1', '4'), ('v2', '2')]:
                target = root / 'screenshots/temporary/测试/demo' / name / 'motion.mp4'
                target.parent.mkdir(parents=True)
                subprocess.run([imageio_ffmpeg.get_ffmpeg_exe(), '-loglevel', 'error', '-i', str(clip),
                                '-t', duration, '-c', 'copy', str(target)], check=True)
        Revision('sample', 'greave_l', version, 'left', None, 'original', sha, 'base', 'design', {},
                 [camera], media, ['fixture'], {'seed': 1}, '查看所选版本', {}, [], '2026-12-17').publish(root)


def inspect(browser, url, output, real=False):
    port = None
    for line in browser.stderr:
        if 'DevTools listening on' in line:
            port = line.split('127.0.0.1:')[1].split('/')[0]
            break
    if not port:
        raise RuntimeError('Browser did not start')
    with urlopen(f'http://127.0.0.1:{port}/json/list', timeout=10) as response:
        page = next(p for p in json.load(response) if p['type'] == 'page')
    socket = websocket.create_connection(page['webSocketDebuggerUrl'], timeout=30, suppress_origin=True)
    sequence = 0

    def command(method, **params):
        nonlocal sequence
        sequence += 1
        socket.send(json.dumps(dict(id=sequence, method=method, params=params)))
        while True:
            message = json.loads(socket.recv())
            if message.get('id') == sequence:
                if 'error' in message:
                    raise RuntimeError(message)
                return message['result']

    def evaluate(script):
        result = command('Runtime.evaluate', expression=script, awaitPromise=True, returnByValue=True, userGesture=True)
        if 'exceptionDetails' in result:
            raise RuntimeError(result['exceptionDetails'])
        return result['result'].get('value')

    def wait(condition):
        evaluate('''new Promise((resolve,reject)=>{const end=performance.now()+15000;
          function check(){if(''' + condition + ''')resolve(true);else if(performance.now()>end)reject(Error(document.body.innerText));else requestAnimationFrame(check)}check()})''')

    command('Page.enable')
    command('Page.navigate', url=url)
    while json.loads(socket.recv()).get('method') != 'Page.loadEventFired':
        pass
    if real and '--performance' in sys.argv:
        evaluate("$('#perfOpen').click()")
        wait("$('#perfBoard').open && $('#perfContent tbody button')")
        assert evaluate("all('#perfContent table:first-of-type')[0].tBodies[0].rows.length===7")
        for index in range(7):
            evaluate(f"all('#perfContent tbody button')[{index}].click()")
            assert evaluate("$('#perfContent code').textContent.includes('tools/performance.py')")
            if '--full-baseline' in sys.argv:
                assert evaluate("$('#perfContent select').selectedOptions[0].textContent.includes('基线')")
                assert evaluate("$('#perfContent table:last-of-type') && all('#perfContent table')[1].tBodies[0].rows.length>0")
        evaluate("$('#perfRefresh').click()")
        wait("$('#perfContent tbody button')")
        evaluate("$('#perfClose').click()")
        assert evaluate("!$('#perfBoard').open")
        socket.close()
        return
    wait('window.document.querySelector("nav button")')
    assert evaluate("!part&&performance.getEntriesByType('resource').every(r=>!r.name.includes('/image/')&&!r.name.includes('/api/history'))")
    command('Page.bringToFront')
    evaluate("$('#audioButton').click()")
    assert evaluate("$('#audioMenu').matches(':popover-open')&&$('#listen').offsetWidth>0")
    evaluate("$('#audioMenu').hidePopover()")
    if real and '--storage' in sys.argv:
        evaluate("chooseModel('hero1','hands')")
        assert evaluate("b.revision==='v5'&&a.revision==='v4'&&b.state==='当前'&&$('#versions').textContent.includes('从此版恢复')")
        evaluate("$('#spatial').click()")
        wait("location.hash.includes('mode=3d')&&matchingSides().length===2")
        evaluate("choosePart(model.parts.find(p=>p.id==='shoulder_r'))")
        assert evaluate("[a,b].some(v=>v.version==='v24'&&v.state==='当前')&&part.name==='右肩甲'")
        evaluate("choosePart(model.parts.find(p=>p.id==='assembly'))")
        assert evaluate("[a,b].some(v=>v.state==='当前'&&!v.blocked&&v.revision==='v1')")
        print('Hands 3D, shoulder V24 and current assembly passed')
        socket.close()
        return
    if real and '--pairs' in sys.argv:
        hero_parts = {folder: key for key, (_, folder) in HERO1_REVIEWS.items()}
        subjects = sys.argv[sys.argv.index('--pairs')+1:]
        armor = ('game_hero1_lighting', 'game_hero1_material_polish', 'game_hero1_steel_ao', 'game_hero1_shoulders')
        if any(hero_parts.get(s) in armor for s in subjects):
            command('Emulation.setDeviceMetricsOverride', width=1840, height=1050, deviceScaleFactor=1, mobile=False)
        if hero_parts.keys() & set(subjects):
            labels = "all('nav button').map(b=>b.textContent)"
            evaluate("chooseModel('hero1')")
            assert evaluate("$('#categories [data-category=model]').ariaPressed==='true'")
            assert evaluate(labels) == evaluate("model.parts.filter(p=>!p.gallery).map(p=>p.name)")
            evaluate("$('#categories [data-category=game]').click()")
            assert evaluate(labels) == evaluate("model.parts.filter(p=>p.gallery).map(p=>p.name)")
            assert evaluate("!part&&location.hash.includes('category=game')")
        for subject in subjects:
            model = 'hero1' if subject in hero_parts else 'review-临时看板'
            part = hero_parts.get(subject, subject)
            evaluate(f"chooseModel({json.dumps(model)},{json.dumps(part)})")
            assert evaluate(f"part?.id==={json.dumps(part)}")
            if model == 'hero1':
                assert evaluate("$('#categories [data-category=game]').ariaPressed==='true'")
                assert evaluate("$('nav button[aria-pressed=true]').textContent===part.name")
            else:
                assert evaluate("$('#categories').hidden")
            assert evaluate("a.label==='v1'&&b.label==='v2'&&a.video&&b.video")
            assert evaluate("Object.keys(a.views).sort().join()===Object.keys(b.views).sort().join()")
            if part.startswith('game_gpu_'):
                assert evaluate("!$('#gpu').hidden&&[a,b].every(v=>v.gpu.chest.p50>0&&v.gpu.back.p95>0)")
                assert evaluate("all('#gpu tbody tr').length===2")
                if part == 'game_gpu_final':
                    assert evaluate("Object.keys(a.views).length===10&&$('#a').selectedOptions[0].text===a.caption")
                    assert evaluate("$('#gpuScope button').ariaPressed==='true'&&$('#gpu td span').textContent.startsWith(a.gpu.chest.solo.p50.toFixed(2))")
                    assert evaluate("$('#gpu tbody tr td:last-child').textContent.includes(((b.gpu.chest.solo.p50-a.gpu.chest.solo.p50)*100/a.gpu.chest.solo.p50).toFixed(1)+'%')")
                    evaluate("$('#gpu tbody button').click()")
                    wait("view==='单测胸甲'&&all('figure canvas').every(c=>c.current?.naturalWidth===3840)")
                    evaluate("$('#swap').click()")
                    assert evaluate("a.label==='v2'&&$('#gpu td span').textContent.startsWith(a.gpu.chest.solo.p50.toFixed(2))")
                    assert evaluate("$('#gpu tbody tr td:last-child').textContent.includes(((b.gpu.chest.solo.p50-a.gpu.chest.solo.p50)*100/a.gpu.chest.solo.p50).toFixed(1)+'%')")
                    evaluate("$('#swap').click();$('#gpuScope button:last-child').click()")
                    assert evaluate("$('#gpu td small').textContent.includes('P95')")
                    evaluate("$('#gpu tbody button').click()")
                    wait("view==='胸甲'&&all('figure canvas').every(c=>c.current?.naturalWidth===1920)")
                else:
                    assert evaluate("Object.keys(a.views).length===8&&$('#gpuScope').hidden")
                assert evaluate("$('#gpu td span').textContent.startsWith(a.gpu.chest.p50.toFixed(2))")
                print(part, evaluate("$('#gpu').innerText"))
            else:
                assert evaluate("$('#gpu').hidden")
            wait("all('figure canvas').every(canvas=>canvas.current?.naturalWidth)")
            if part in armor:
                views = [('胸甲', 'chest')] if part == 'game_hero1_shoulders' else [('全身', 'front'), ('胸甲', 'chest')]
                for title, slug in views:
                    evaluate(f"view={json.dumps(title)};compare()")
                    wait("$('#stage.with-art #reference canvas')?.current?.naturalWidth===1024"
                         "&&all('figure canvas').every(c=>c.current?.naturalWidth===2400)")
                    evaluate("Promise.all(all('#stage canvas').filter(c=>c.current).map(async c=>{"
                             "await c.current.decode();c.current.onload()}))")
                    evaluate("new Promise(done=>requestAnimationFrame(()=>requestAnimationFrame(()=>done(true))))")
                    assert evaluate("all('figure').map(f=>f.dataset.label).join()==='调整前,调整后'")
                    rect = evaluate("$('#stage').getBoundingClientRect().toJSON()")
                    clip = {field: rect[field] for field in ('x', 'y', 'width', 'height')}
                    data = command('Page.captureScreenshot', format='png', clip=dict(clip, scale=1))['data']
                    (output / f'{part}-{slug}.png').write_bytes(base64.b64decode(data))
            evaluate("$('#play').click()")
            wait("!video.paused&&!peer.paused&&video.currentTime>.4&&Math.abs(video.currentTime-peer.currentTime)<.12")
            evaluate("video.pause();video.currentTime=video.duration*.65")
            wait("peer.paused&&!peer.seeking&&!video.seeking&&Math.abs(peer.currentTime-video.duration*.65)<.05")
            print(subject, evaluate('[video.duration,peer.duration,video.currentTime,peer.currentTime]'))
            evaluate('stopVideo()')
            if model == 'hero1':
                evaluate("$('#directory').click()")
                assert evaluate("!part&&$('#categories [data-category=game]').ariaPressed==='true'")
        socket.close()
        return
    if real:
        evaluate("chooseModel('ashen_dawn','greave_l')")
        evaluate("a=ref;b=part.versions.find(v=>v.revision==='v4');compare(true)")
        assert evaluate("a===ref&&b.version==='v4'&&b.design==='tripo_v5'")
        assert evaluate("$('#a').selectedOptions[0].text.includes('Silver-HD')&&!b.refs.Right")
        evaluate("b=part.versions.find(v=>v.revision==='v2');compare(true)")
        assert evaluate("$('#a').selectedOptions[0].text.includes('Silver-HD')&&$('figure canvas').current.src.endsWith(b.refs.Front[0])")
        evaluate("a=b;b=part.versions.find(v=>v.revision==='v4');compare(true)")
        assert evaluate("!$('#provenance').hidden&&$('#provenance').textContent.includes('跨设计')&&$('figure canvas').current.src.endsWith(a.matched.v4.Front[0])")
    else:
        evaluate("choosePart(model.parts[0])")
        evaluate("a=part.versions.find(v=>v.rank===2);b=part.versions.find(v=>v.rank===9);compare(true)")
        command('Page.reload')
        while json.loads(socket.recv()).get('method') != 'Page.loadEventFired':
            pass
        wait("part&&!switching&&a&&b")
        assert evaluate("[a.rank,b.rank]") == [2, 9]
        wait("all('figure canvas').every(c=>c.current?.naturalWidth)")
        # Zoom must rasterize the original on both sides, not scale the fitted canvas.
        evaluate("""all('figure canvas').forEach(c=>{
          const ctx=c.getContext('2d'), draw=ctx.drawImage
          ctx.drawImage=function(img,...args){
            if(img===c.current)c.sampleHeight=args.at(-1)
            return draw.call(this,img,...args)
          }
        })""")
        evaluate("stage.dispatchEvent(new WheelEvent('wheel',{deltaY:-600,clientX:120,clientY:120}))")
        assert evaluate("zoom>1&&x!==0&&y!==0")
        assert evaluate("all('figure canvas').every(c=>c.sampleHeight>Math.min(c.height,c.width*2)*2)")
        evaluate("choosePart(part,true)")
        assert evaluate("zoom>1&&x!==0&&y!==0")
        evaluate("chooseModel('sample','greave_l')")
        assert evaluate("[x,y,zoom]") == [0, 0, 1]
        assert evaluate("!$('#management').open&&$('#management summary').offsetWidth>0")
        evaluate("$('#management summary').click()")
        assert evaluate("$('#versions').offsetHeight>0&&$('#versions').getBoundingClientRect().top>stage.getBoundingClientRect().bottom")
        evaluate("$('#management summary').click()")
        evaluate("a=part.versions.find(v=>v.rank===2);b=part.versions.find(v=>v.rank===9);compare(true)")
    evaluate("mode='overlay';compare()")
    for value in (0, 50, 100):
        evaluate(f"slider.value={value};slider.oninput()")
        assert evaluate("Number(getComputedStyle($('figure+figure')).opacity)") == value/100
        assert evaluate("new URL($('#export').href).searchParams.get('opacity')*100") == value
    evaluate("mode='pair';compare()")
    for width, height in [(1440, 1000), (390, 844)]:
        command('Emulation.setDeviceMetricsOverride', width=width, height=height, deviceScaleFactor=1, mobile=False)
        evaluate('choosePart(part,true)')
        wait("all('figure canvas').every(c=>c.current.complete&&c.current.naturalWidth&&c.width===c.clientWidth&&c.getContext('2d').getImageData(c.width/2,c.height/2,1,1).data[0]<245)")
        assert evaluate('document.documentElement.scrollWidth<=innerWidth')
        evaluate('new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(()=>resolve(true))))')
        data = command('Page.captureScreenshot', format='png', captureBeyondViewport=False)['data']
        (output / f'board-{width}.png').write_bytes(base64.b64decode(data))
    assert evaluate("$('#play').hidden")
    if real:
        command('Emulation.setDeviceMetricsOverride', width=1440, height=1000, deviceScaleFactor=1, mobile=False)
        for subject, source in [('whole', 'glb'), ('arms', 'ref'), ('arms', 'glb'), ('greave_l', 'ref')]:
            character = 'ashen_dawn' if subject == 'greave_l' else 'hero1'
            evaluate(f"chooseModel('{character}','{subject}')")
            evaluate(f"a={source};compare(true)")
            wait("all('figure canvas').every(c=>c.current.complete&&c.current.naturalWidth)")
            assert evaluate("view==='Front'&&$('figure canvas').current.src.endsWith((a===glb?b.projections:b.refs).Front[0])")
            evaluate('new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(()=>resolve(true))))')
            data = command('Page.captureScreenshot', format='png', captureBeyondViewport=False)['data']
            (output / f'{subject}-{source}.png').write_bytes(base64.b64decode(data))
        for group, slug in [('PCG 与材质', 'lod'), ('史莱姆', 'slime')]:
            evaluate(f"chooseModel('review-{group}')")
            evaluate("choosePart(model.parts[0])")
            wait("all('figure canvas').every(c=>c.current.complete&&c.current.naturalWidth)")
            assert evaluate("a===part.versions.at(-1)&&b===part.versions[0]&&$('#a').options.length===part.versions.length")
            evaluate("stage.dispatchEvent(new WheelEvent('wheel',{deltaY:-480,clientX:120,clientY:120}))")
            framing = "[x,y,zoom,...all('figure canvas').map(c=>c.style.transform)]"
            before = evaluate(framing)
            assert before[2] > 1 and before[0] and before[1]
            for side, other in [('b', 'a'), ('a', 'b')]:
                evaluate(f"$('#{side}').value=$('#{other}').value;$('#{side}').onchange()")
                assert evaluate(framing) == before
            if evaluate("all('#views button').length > 1"):
                original = evaluate("view")
                evaluate("$('#views button[aria-pressed=false]').click()")
                assert evaluate("view") != original
                assert evaluate(framing) == before
            evaluate("$('#reset').click()")
            assert evaluate("[x,y,zoom]") == [0, 0, 1]
            if slug == 'slime':
                evaluate("$('#play').click()")
                wait("!video.paused&&!peer.paused&&video.currentTime>.4&&peer.currentTime>.2")
                evaluate("video.pause();video.currentTime=1;video.playbackRate=.5")
                wait("peer.paused&&!peer.seeking&&Math.abs(peer.currentTime-1)<.05&&peer.playbackRate===.5")
            data = command('Page.captureScreenshot', format='png', captureBeyondViewport=False)['data']
            (output / f'{slug}.png').write_bytes(base64.b64decode(data))
        command('Emulation.setDeviceMetricsOverride', width=390, height=844, deviceScaleFactor=1, mobile=False)
        wait("peer.getBoundingClientRect().top>=video.getBoundingClientRect().bottom")
        assert evaluate("document.documentElement.scrollWidth<=innerWidth")
        (output / 'video-narrow.png').write_bytes(base64.b64decode(command('Page.captureScreenshot', format='png')['data']))
        evaluate("choosePart(model.parts[1])")
        command('Emulation.setDeviceMetricsOverride', width=1440, height=1000, deviceScaleFactor=1, mobile=False)
        assert evaluate("peer.hidden&&!peer.hasAttribute('src')&&video.hidden&&$('#play').hidden")
        evaluate("chooseModel('hero1','cloth')")
    else:
        evaluate("b=part.versions.find(v=>v.rank===4);compare(true)")
    evaluate("$('#play').click()")
    wait('video.readyState>=2&&!video.paused')
    evaluate("video.pause();video.currentTime=video.duration/2;$('#speed').value='1.5';$('#speed').onchange({target:$('#speed')});$('#loop').click()")
    wait('!video.seeking&&Math.abs(video.currentTime-video.duration/2)<.2')
    assert evaluate('video.playbackRate===1.5&&!video.loop')
    command('Emulation.clearDeviceMetricsOverride')
    evaluate("$('#loop').click();$('#fullscreen').scrollIntoView({block:'center'})")
    x, y = evaluate("(()=>{const r=$('#fullscreen').getBoundingClientRect();return [r.x+r.width/2,r.y+r.height/2]})()")
    for event in ('mousePressed', 'mouseReleased'):
        command('Input.dispatchMouseEvent', type=event, x=x, y=y, button='left', clickCount=1)
    wait("document.fullscreenElement===video||!$('#warning').hidden")
    fullscreen = evaluate('document.fullscreenElement===video')
    if fullscreen:
        evaluate('document.exitFullscreen()')
    else:
        print(evaluate("$('#warning').textContent"))
    evaluate("b=part.versions.find(v=>v!==b);compare(true)")
    assert evaluate("video.paused&&!video.hasAttribute('src')&&video.hidden")
    if not real:
        evaluate("chooseModel(model.id==='sample'?data.models.find(m=>m.gallery).id:'sample')")
        evaluate("choosePart(model.parts[0])")
        wait("!peer.hidden&&peer.duration<video.duration")
        evaluate("video.currentTime=peer.duration-.3;video.play()")
        wait("video.currentTime<.5&&!video.paused&&!peer.paused")
        evaluate("$('#loop').click();video.currentTime=peer.duration-.3")
        wait("video.paused&&peer.paused&&video.currentTime<video.duration-.5")
    print('desktop, narrow, still, seek, speed, loop, switch passed')
    socket.close()
    if not fullscreen:
        raise RuntimeError('Fullscreen not verified')


if __name__ == '__main__':
    real = '--real' in sys.argv
    with tempfile.TemporaryDirectory() as workspace, tempfile.TemporaryDirectory(ignore_cleanup_errors=True) as profile, server(ROOT if real else Path(workspace)) as http:
        if not real:
            fixture(Path(workspace))
        threading.Thread(target=http.serve_forever, daemon=True).start()
        browser = subprocess.Popen([sys.argv[1], '--headless=new', '--no-first-run', '--disable-background-networking',
                                    '--remote-debugging-port=0', '--user-data-dir='+profile, 'about:blank'],
                                   stderr=subprocess.PIPE, text=True, encoding='utf-8', errors='replace')
        try:
            output = Path(sys.argv[2]) if len(sys.argv) > 2 and sys.argv[2] != '--real' else Path(workspace)
            output.mkdir(parents=True, exist_ok=True)
            inspect(browser, f'http://127.0.0.1:{http.server_port}/', output, real)
        finally:
            browser.terminate()
            browser.wait(timeout=10)
            http.shutdown()
