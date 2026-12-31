.pragma library

function daysInMonth(year, month) {
    return new Date(Date.UTC(year, month + 1, 0)).getUTCDate();
}

function firstWeekday(year, month) {
    return new Date(Date.UTC(year, month, 1)).getUTCDay();
}

function monthCells(year, month, weekStartDay) {
    const blanks = (firstWeekday(year, month) - weekStartDay + 7) % 7;
    const cells = [];
    for (let i = 0; i < blanks; i++)
        cells.push(0);
    const totalDays = daysInMonth(year, month);
    for (let day = 1; day <= totalDays; day++)
        cells.push(day);
    while (cells.length % 7 !== 0)
        cells.push(0);
    return cells;
}

function pad2(n) {
    return n < 10 ? "0" + String(n) : String(n);
}

function isoDateForDay(date, day) {
    if (day <= 0 || !date)
        return "";
    return String(date.getFullYear()) + "-" + pad2(date.getMonth() + 1) + "-" + pad2(day);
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
