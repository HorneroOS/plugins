.pragma library

function isLeap(year) {
    return (year % 4 === 0 && year % 100 !== 0) || year % 400 === 0;
}

function daysInYearFields(year) {
    return isLeap(year) ? 366 : 365;
}

function daysInMonth(year, month) {
    return new Date(Date.UTC(year, month + 1, 0)).getUTCDate();
}

function dayOfYearFields(year, month, day) {
    return Math.floor((Date.UTC(year, month, day) - Date.UTC(year, 0, 1)) / 86400000) + 1;
}

function isoWeekFields(year, month, day) {
    const date = new Date(Date.UTC(year, month, day));
    const dayNum = date.getUTCDay() || 7;
    date.setUTCDate(date.getUTCDate() + 4 - dayNum);
    const weekYear = date.getUTCFullYear();
    const week = Math.ceil(((date.getTime() - Date.UTC(weekYear, 0, 1)) / 86400000 + 1) / 7);
    return { "week": week, "weekYear": weekYear };
}

function quarterOf(month) {
    return Math.floor(month / 3) + 1;
}

function pad2(n) {
    return n < 10 ? "0" + String(n) : String(n);
}

function toEventArray(raw) {
    if (!raw || typeof raw.length !== "number")
        return [];
    const out = [];
    for (let i = 0; i < raw.length; i++) {
        const ev = raw[i];
        if (ev && typeof ev === "object")
            out.push(ev);
    }
    return out;
}

function eventDateKey(ev) {
    if (!ev)
        return "";
    if (typeof ev.date === "string" && ev.date.length >= 10)
        return ev.date.slice(0, 10);
    if (typeof ev.start === "string" && ev.start.length >= 10)
        return ev.start.slice(0, 10);
    if (typeof ev.startMs === "number" && isFinite(ev.startMs)) {
        const d = new Date(ev.startMs);
        return String(d.getFullYear()) + "-" + pad2(d.getMonth() + 1) + "-" + pad2(d.getDate());
    }
    return "";
}

function eventWhen(ev) {
    if (!ev)
        return "";
    const time = typeof ev.time === "string" ? ev.time : (typeof ev.startTime === "string" ? ev.startTime : "");
    const day = eventDateKey(ev);
    if (day && time)
        return day + " " + time;
    return time || day || "";
}
