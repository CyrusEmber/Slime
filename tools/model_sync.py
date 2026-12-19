"""Submit saved local drafts, coalescing saves per model and part."""
import sys
import time
from pathlib import Path
from threading import Event, Thread

if __package__:
    from .model_publish import publish
    from .model_records import LOCAL, PRODUCTION, local
    from .model_storage import paths
else:
    from model_publish import publish
    from model_records import LOCAL, PRODUCTION, local
    from model_storage import paths


QUIET_SECONDS = 10


def sync(root, model, part, blender='blender'):
    _, store = paths(root, model, part)
    draft = local(store, 'draft.blend')
    return publish(root, model, part, 'auto', draft.relative_to(root).as_posix(),
                   None, None, blender, automatic=True)


def signature(root, model, part):
    home, store = paths(root, model, part)
    files = [local(store, 'draft.blend'), local(store, 'draft.json'),
             local(home, 'part.json'), local(root, PRODUCTION/model/'model.json')]
    result = []
    for path in files:
        try:
            info = path.stat()
            result.append((info.st_mtime_ns, info.st_size, info.st_ino))
        except FileNotFoundError:
            result.append(None)
    return tuple(result)


class DraftWatcher:
    def __init__(self, root, blender='blender'):
        self.root = root
        self.blender = blender
        self.seen = {}
        self.due = {}
        self.status = {}
        self.stop = Event()

    def poll(self):
        drafts = local(self.root, LOCAL).glob('*/*/draft.blend')
        subjects = {(p.parent.parent.name, p.parent.name) for p in drafts}
        for key in self.seen.keys() - subjects:
            self.seen.pop(key)
            self.due.pop(key, None)
            self.status.pop(key, None)
        for key in sorted(subjects):
            if self.stop.is_set():
                break
            previous_status = self.status.get(key)
            try:
                saved = signature(self.root, *key)
                now = time.monotonic()
                if self.seen.get(key) != saved:
                    self.seen[key] = saved
                    self.due[key] = now + QUIET_SECONDS
                    self.status[key] = '正在等待草稿保存完成'
                if key not in self.due or now < self.due[key]:
                    continue
                self.due.pop(key)
                self.status[key] = '正在生成候选版…'
                result = sync(self.root, *key, self.blender)
                self.status.pop(key, None)
                if not result.get('unchanged'):
                    print('Published', result['id'], flush=True)
            except Exception as error:
                # A second board or manual publication may already hold this unit's lock.
                if isinstance(error, FileExistsError) and Path(error.filename or '').name == '.publish.lock':
                    self.due[key] = time.monotonic() + QUIET_SECONDS
                    self.status[key] = '等待送审'
                    if previous_status != self.status[key]:
                        print('/'.join(key), self.status[key], flush=True)
                    continue
                message = '草稿自动送审失败 · ' + str(error)[-400:]
                if self.status.get(key) != message:
                    print('/'.join(key), message, file=sys.stderr, flush=True)
                self.status[key] = message

    def run(self):
        while not self.stop.is_set():
            self.poll()
            self.stop.wait(2)

    def __enter__(self):
        self.thread = Thread(target=self.run, name='model-drafts')
        self.thread.start()
        return self

    def __exit__(self, *exc):
        self.stop.set()
        self.thread.join()
