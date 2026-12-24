"""Four takes of bars 73-80. Change only the last Ganjo response."""
import numpy as np

from preview import BAR, HERE, SR, landing, p, q, read, v


def main():
    _, original = landing()
    echo, v5 = v["recipe"]["echo"], v["recipe"]["v5"]
    ref = echo.strings("fire", v5["picks"](1, v5["groups"][1][0]))
    gain = .022 * 10**(5.06/20) / q.rms(ref)

    def phrase(pickup, last):
        return gain * echo.strings("fire", [[], [], [], [], [], pickup, last, []])[:8*BAR]

    bed = original - phrase([], [(2, 50, .51)])
    # Lower-register G-E-D reply, then the alternative opening pickup A-C
    # resolving up by a step to D4 rather than leaping up to A4.
    reply = phrase([(1, 55, .46), (4, 52, .36)], [(1.5, 50, .28)])
    recall = phrase([(3.5, 57, .43), (4.5, 60, .38)], [(.5, 62, .40)])
    takes = [original, bed, bed+reply, bed+recall]
    names = ["A-landing", "B-fade", "C-reply", "D-recall"]
    shared = int(7.9*SR)
    assert all(abs(x[:shared] - original[:shared]).max() < 1e-8 for x in takes)
    fade = np.ones((12*SR, 1))
    fade[:2400, 0] = np.linspace(0,1,2400)
    fade[-7200:, 0] = np.linspace(1,0,7200)
    clips = [x*fade*10**((-21-q.measure(x*fade)[0])/20) for x in takes]
    for name, x in zip(names, clips, strict=True):
        p.export(name, x)
    a = read(HERE/"A-landing.mp3")
    old = read(HERE/"02-landing-B.mp3")
    assert np.corrcoef(a.ravel(), old.ravel())[0,1] > .99999
    for label, seconds in [("endings-ABCD", 12), ("last-five-ABCD", 5)]:
        excerpts = [x[-seconds*SR:].copy() for x in clips]
        if seconds < 12:
            for x in excerpts:
                x[:2400] *= np.linspace(0,1,2400)[:,None]
        p.export(label, np.concatenate(excerpts))
        decoded = read(HERE/(label+".mp3"))
        assert decoded.shape == (4*seconds*SR, 2)
        stats = np.array([q.measure(x) for x in np.split(decoded, 4)])
        print(label, stats)
        assert stats[:,1].max() < -1
        if seconds == 12:
            assert np.ptp(stats[:,0]) < .25
            for name, clip in zip(names, np.split(decoded, 4), strict=True):
                single = read(HERE/(name+".mp3"))
                assert np.corrcoef(single.ravel(), clip.ravel())[0,1] > .999


if __name__ == "__main__":
    main()
