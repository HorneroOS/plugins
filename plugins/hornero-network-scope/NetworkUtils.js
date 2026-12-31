.pragma library

function valid(v) {
    return v !== undefined && v !== null && isFinite(Number(v));
}

function fmt(bytes) {
    if (!valid(bytes))
        return "";
    const num = Number(bytes);
    if (num < 0)
        return "";
    const units = ["B", "KiB", "MiB", "GiB", "TiB", "PiB"];
    let v = num;
    let i = 0;
    while (v >= 1024 && i < units.length - 1) {
        v /= 1024;
        i++;
    }
    return (i === 0 ? Math.round(v) : v.toFixed(1)) + " " + units[i];
}

function peakOf(samples) {
    return samples && samples.length > 0 ? Math.max.apply(null, samples) : NaN;
}

function niceMax(peak) {
    if (!valid(peak) || peak <= 0)
        return 1024;
    const exp = Math.pow(10, Math.floor(Math.log(peak) / Math.LN10));
    const f = peak / exp;
    return (f <= 1 ? 1 : f <= 2 ? 2 : f <= 5 ? 5 : 10) * exp;
}

function fixedScaleBytes(scaleSetting) {
    if (scaleSetting === "1 MiB/s")
        return 1048576;
    if (scaleSetting === "10 MiB/s")
        return 10485760;
    if (scaleSetting === "100 MiB/s")
        return 104857600;
    return 0;
}
