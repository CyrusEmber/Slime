"""Opening only. Shared woodland reflections for clarinet and Ganjo."""
import numpy as np

from compare import HERE, N, SR, db, impulse, p, parts, q, read, rms


def reflect(track, index, delay_ms, send_db):
    h = impulse("clearing", index, delay_ms)
    size = 1 << (N + len(h) - 2).bit_length()
    signal = np.fft.rfft(track.mean(axis=1), size)
    wet = np.fft.irfft(signal[:, None] * np.fft.rfft(h, size, axis=0), size, axis=0)[:N]
    wet *= db(send_db) * rms(track) / rms(wet)
    assert abs(20*np.log10(rms(wet)/rms(track)) - send_db) < .01
    mixed = track + wet
    return mixed * (rms(track) / rms(mixed))


def main():
    ref, (reed, banjo, cello, piano) = parts()
    wind = reflect(reed, 0, 12, -4.5)
    picks = reflect(banjo, 1, 1, -3.5)
    result = wind + picks + cello + piano
    assert np.max(abs((result-wind-picks)-(ref-reed-banjo))) < 1e-5
    for x in (ref,result):
        x[:960] *= np.linspace(0,1,960)[:,None]
        x[-7200:] *= np.linspace(1,0,7200)[:,None]
        x *= db(-21-q.measure(x)[0])
    p.export("duet",result)
    p.export("duet-AB",np.concatenate([ref,result]))
    single = read(HERE/"duet.mp3")
    ab = read(HERE/"duet-AB.mp3")
    assert single.shape == (12*SR,2) and ab.shape == (24*SR,2)
    assert np.corrcoef(ab[N:].ravel(),single.ravel())[0,1] > .999
    stats = np.array([q.measure(x) for x in (ab[:N],ab[N:],single)])
    print("LUFS / dBTP", stats)
    assert np.ptp(stats[:,0]) < .15 and max(stats[:,1]) < -1
    mono = 20*np.log10(rms(single.mean(axis=1))/rms(single))
    print("Mono fold-down dB",mono)
    assert mono > -3


if __name__ == "__main__":
    main()
