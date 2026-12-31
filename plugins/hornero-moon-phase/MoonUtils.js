.pragma library

var CYCLE_DAYS = 29.530588853;
var KNOWN_NEW_MOON_MS = Date.UTC(2000, 0, 6, 18, 14);

function computeAgeDays(timeDate) {
    const nowMs = timeDate ? timeDate.getTime() : Date.now();
    const days = (nowMs - KNOWN_NEW_MOON_MS) / 86400000;
    return ((days % CYCLE_DAYS) + CYCLE_DAYS) % CYCLE_DAYS;
}

function illumination(ageDays) {
    return (1 - Math.cos(2 * Math.PI * ageDays / CYCLE_DAYS)) / 2;
}

function phaseIndex(ageDays) {
    return Math.floor(((ageDays / CYCLE_DAYS) * 8 + 0.5)) % 8;
}

function daysToNew(ageDays) {
    return CYCLE_DAYS - ageDays;
}

function daysToFull(ageDays) {
    return ((CYCLE_DAYS / 2 - ageDays) % CYCLE_DAYS + CYCLE_DAYS) % CYCLE_DAYS;
}

function isWaxing(ageDays) {
    return ageDays < CYCLE_DAYS / 2;
}
