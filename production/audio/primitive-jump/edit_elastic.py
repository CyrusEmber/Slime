"""Cut only the generated body sounds. No field recordings enter these clips."""
from pathlib import Path
import hashlib
import json
import sys
import wave

import numpy as np

elastic, matte, output = map(Path, sys.argv[1:])
RATE = 48000


def read_reel(source, name):
    recipe = json.loads(Path(__file__).with_name(name).read_text())
    if hashlib.sha256(source.read_bytes()).hexdigest() != recipe["sha256"]:
        raise ValueError(f"Unexpected Sound reel for {name}")
    with wave.open(str(source)) as reel:
        data = np.frombuffer(reel.readframes(reel.getnframes()), "<i2")
        return data.reshape(-1, reel.getnchannels()).mean(axis=1)


ball = read_reel(matte, "matte.json")
flex = read_reel(elastic, "elastic.json")


def take(reel, onset, speed, t):
    clip = reel[round((onset - .012) * RATE):round((onset + .16) * RATE)]
    x = np.interp(t * RATE * speed, np.arange(len(clip)), clip, right=0)
    return x / np.max(abs(x))


def render(action, contacts, accents, speed, amount):
    t = np.arange(round(.20 * RATE)) / RATE
    for index, (contact, accent) in enumerate(zip(contacts, accents)):
        # Let the soft impact lead. Keep the quicker flex inside the same contact.
        x = take(ball, contact, speed, t)
        x += amount * take(flex, accent, speed, t - .009)
        x *= np.minimum(1, np.minimum(t / .005, (t[-1] - t) / .085))
        x *= .77 * 32767 / np.max(abs(x))
        with wave.open(str(output / f"body_{action}_{index}.wav"), "wb") as stream:
            stream.setparams((1, 2, RATE, 0, "NONE", ""))
            stream.writeframes(np.rint(x).astype("<i2").tobytes())


render("lift", [2.125, 3.875, 5.77], [.23, 2.07, 3.69], 1.09, .28)
render("land", [7.54, 11.02, 12.885], [5.42, 7.10, 8.94], .88, .16)
