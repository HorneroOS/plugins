.pragma library

function clampBandCount(raw) {
    const value = Math.floor(Number(raw));
    return isFinite(value) ? Math.max(4, Math.min(24, value)) : 24;
}

function computeBands(rawSpectrum, bandCount) {
    if (!rawSpectrum || rawSpectrum.length === undefined)
        return [];
    const source = [];
    const n = Math.min(24, rawSpectrum.length);
    for (let i = 0; i < n; i++)
        source.push(Math.max(0, Math.min(1, Number(rawSpectrum[i]) || 0)));
    const want = Math.min(bandCount, source.length);
    if (want <= 0)
        return [];
    if (want >= source.length)
        return source;
    const out = [];
    for (let b = 0; b < want; b++) {
        const from = Math.floor(b * source.length / want);
        const to = Math.max(from + 1, Math.floor((b + 1) * source.length / want));
        let sum = 0;
        for (let i = from; i < to; i++)
            sum += source[i];
        out.push(sum / (to - from));
    }
    return out;
}
