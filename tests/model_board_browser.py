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
        folder = base / 'parts/greave_l' / version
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
    wait('window.document.querySelector("nav button")')
    command('Page.bringToFront')
    if real:
        evaluate("chooseModel('ashen_dawn');choosePart(model.parts.find(p=>p.id==='greave_l'))")
        assert evaluate("a===ref&&b.version==='v4'&&b.design==='tripo_v5'")
        assert evaluate("$('#a').selectedOptions[0].text.includes('Silver-HD')&&!b.refs.Right")
        evaluate("b=part.versions.find(v=>v.version==='v2');compare(true)")
        assert evaluate("$('#a').selectedOptions[0].text.includes('Silver-HD')&&$('figure canvas').current.src.endsWith(b.refs.Front[0])")
        evaluate("a=b;b=part.versions.find(v=>v.version==='v4');compare(true)")
        assert evaluate("!$('#provenance').hidden&&$('#provenance').textContent.includes('跨设计')&&$('figure canvas').current.src.endsWith(a.matched.v4.Front[0])")
    else:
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
            evaluate(f"chooseModel('{character}');choosePart(model.parts.find(p=>p.id==='{subject}'));a={source};compare(true)")
            wait("all('figure canvas').every(c=>c.current.complete&&c.current.naturalWidth)")
            assert evaluate("view==='Front'&&$('figure canvas').current.src.endsWith((a===glb?b.projections:b.refs).Front[0])")
            evaluate('new Promise(resolve=>requestAnimationFrame(()=>requestAnimationFrame(()=>resolve(true))))')
            data = command('Page.captureScreenshot', format='png', captureBeyondViewport=False)['data']
            (output / f'{subject}-{source}.png').write_bytes(base64.b64decode(data))
        evaluate("chooseModel('hero1');choosePart(model.parts.find(p=>p.id==='cloth'));$('#play').click()")
    else:
        evaluate("b=part.versions.find(v=>v.rank===4);compare(true);$('#play').click()")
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
