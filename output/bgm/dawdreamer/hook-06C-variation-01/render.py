"""One 06+C variation over the unmodified original bass part."""
from importlib.util import module_from_spec, spec_from_file_location
from pathlib import Path

HERE = Path(__file__).resolve().parent
spec = spec_from_file_location("answers", HERE.parent / "hook-06-answers-01" / "render.py")
source = module_from_spec(spec)
spec.loader.exec_module(source)
source.HERE = source.keys.HERE = HERE


def versions():
    answer, bass = source.ANSWERS["C"]
    call_bars = source.OPENING.split(" | ")
    reply_bars = answer.split(" | ")
    assert len(call_bars) == len(reply_bars) == 4
    # Release the sustained A through G, leaving space before the offbeat reply.
    call_bars[3] = "A4/F4:4:65 G4:1:52 r:1"
    # Extend the rising sequence to E5 before descending to the original D4.
    reply_bars[2] = "C5:2:73 E5:1:76 D5:2:68 C5:1:56"
    reply_bars[3] = "A4:2:63 F4:1:53 D4:3:58"
    original = [(source.OPENING, source.LEFT), (answer, bass)]
    variation = [(" | ".join(call_bars), source.LEFT), (" | ".join(reply_bars), bass)]
    return original, variation


if __name__ == "__main__":
    original, variation = versions()
    before = source.render("original", original)
    after = source.render("variation", variation)
    gain = .84 / max(abs(before).max(), abs(after).max())
    source.keys.export("variation.mp3", [after*gain], .13)
    source.keys.export("compare.mp3", [before*gain, after*gain], .13)
