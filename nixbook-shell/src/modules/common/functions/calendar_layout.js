.pragma library

// Where events go in the Calendar window's day and week views
// (modules/ii/calendarApp/TimeGrid.qml), in plain code: tests/calendar.sh
// runs it under node.

var DAY = 86400000;

function midnight(date) {
    return new Date(date.getFullYear(), date.getMonth(), date.getDate());
}
function addDays(date, n) {
    return new Date(date.getFullYear(), date.getMonth(), date.getDate() + n);
}
// Whole days from a to b, whatever the clock changes between them.
function daysBetween(a, b) {
    return Math.round((midnight(b) - midnight(a)) / DAY);
}
// An event, or one occurrence of a series.
function key(event) {
    return event.id + "@" + (event.occurrence || event.start.getTime());
}
// Shown in the row above the hours: all-day events, and timed ones of a day
// or more (a trip), which would fill whole columns.
function inTopRow(event) {
    return event.allDay || event.end - event.start >= DAY;
}
// The first of a week holding `date`; firstDay: 0 Sunday, 1 Monday…
function weekStart(date, firstDay) {
    return addDays(date, -((date.getDay() - firstDay % 7 + 7) % 7));
}
// Minutes since midnight on the clock.
function minutesOf(date) {
    return date.getHours() * 60 + date.getMinutes();
}
// `minutes` on the clock of a day (0-1440).
function at(day, minutes) {
    return new Date(day.getFullYear(), day.getMonth(), day.getDate(), 0, minutes);
}

// The part of start-end on a day: {from, to} in minutes, null when none is.
function span(start, end, day) {
    var next = addDays(day, 1);
    if (start >= next || (end <= day && +start !== +day)) return null;
    var from = start < day ? 0 : minutesOf(start);
    return { from: from, to: Math.max(from, end >= next ? 1440 : minutesOf(end)) };
}

// The timed events of each day: [[{event, from, to (minutes), ends (that
// day, not past its midnight), column, columns}]], one list per day. Overlapping ones share the width; `least`
// is the shortest an event is drawn, in minutes, so that short ones don't
// cover each other.
function timed(events, days, least) {
    return days.map(function (day) {
        var slots = [];
        events.forEach(function (e) {
            var part = inTopRow(e) ? null : span(e.start, e.end, day);
            if (part) slots.push({ event: e, from: part.from, to: part.to, ends: e.end <= addDays(day, 1), column: 0, columns: 1 });
        });
        slots.sort(function (a, b) {
            return a.from - b.from || b.to - a.to;
        });
        var group = [], ends = [], groupEnd = -1;
        function close() {
            group.forEach(function (s) { s.columns = ends.length; });
            group = [];
            ends = [];
        }
        slots.forEach(function (s) {
            var end = Math.max(s.to, s.from + least);
            if (s.from >= groupEnd) {
                close();
                groupEnd = -1;
            }
            var column = 0;
            while (column < ends.length && ends[column] > s.from) column++;
            ends[column] = end;
            s.column = column;
            group.push(s);
            groupEnd = Math.max(groupEnd, end);
        });
        close();
        return slots;
    });
}

// The row above the hours: [{event, first, last (day indexes), lane, before,
// after (it goes on out of view)}], each event one bar over its days, the
// longest first, in as few lanes as hold them.
function topRow(events, days) {
    var first = midnight(days[0]), end = addDays(days[days.length - 1], 1);
    var lanes = [];
    return events.filter(function (e) {
        return inTopRow(e) && e.start < end && e.end > first;
    }).map(function (e) {
        // The end is exclusive: one at midnight ends the day before.
        var last = daysBetween(first, new Date(e.end - 1));
        return {
            event: e,
            first: Math.max(0, daysBetween(first, e.start)),
            last: Math.min(days.length - 1, last),
            before: e.start < first,
            after: e.end > end,
            lane: 0
        };
    }).sort(function (a, b) {
        return a.first - b.first || (b.last - b.first) - (a.last - a.first) || (a.event.summary < b.event.summary ? -1 : 1);
    }).map(function (bar) {
        var lane = 0;
        while (lane < lanes.length && lanes[lane] >= bar.first) lane++;
        lanes[lane] = bar.last;
        bar.lane = lane;
        return bar;
    });
}

// The times of an event dragged by whole days and minutes: its length on the
// clock stays, and it doesn't start before its day nor after 23:45.
function moved(event, dayDelta, minuteDelta) {
    if (event.allDay)
        return { start: addDays(event.start, dayDelta), end: addDays(event.end, dayDelta) };
    var from = Math.max(0, Math.min(1425, minutesOf(event.start) + minuteDelta));
    var start = at(addDays(event.start, dayDelta), from);
    var length = daysBetween(event.start, event.end) * 1440 + minutesOf(event.end) - minutesOf(event.start);
    return { start: start, end: at(start, from + length) };
}
// Its end dragged: at least 15 minutes long, at most to the midnight after
// it (an event over midnight still ends the next day).
function resized(event, minuteDelta) {
    var from = minutesOf(event.start);
    var to = daysBetween(event.start, event.end) * 1440 + minutesOf(event.end);
    var last = Math.ceil(to / 1440) * 1440;
    return { start: event.start, end: at(event.start, Math.max(from + 15, Math.min(last, to + minuteDelta))) };
}
