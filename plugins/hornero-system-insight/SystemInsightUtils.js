.pragma library

function pct(v) {
    return isFinite(Number(v)) ? Math.round(Math.max(0, Math.min(1, Number(v))) * 100) + " %" : "—";
}

// Display conversion only; the provider reports Celsius.
function temp(celsius, fahrenheit) {
    return Math.round(fahrenheit ? Number(celsius) * 9 / 5 + 32 : Number(celsius)).toString();
}

function gib(kib) {
    return (kib / 1048576).toFixed(1);
}

function clampWarnPercent(raw) {
    const value = Number(raw);
    return isFinite(value) && value >= 50 ? Math.min(100, Math.floor(value)) : 85;
}
