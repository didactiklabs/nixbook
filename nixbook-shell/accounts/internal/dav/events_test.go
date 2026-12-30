package dav

import (
	"strings"
	"testing"

	ical "github.com/emersion/go-ical"

	"github.com/didactiklabs/nixbook/nixbook-shell/accounts/internal/calendar"
)

func decode(t *testing.T, lines ...string) *ical.Calendar {
	t.Helper()
	head := []string{"BEGIN:VCALENDAR", "VERSION:2.0", "PRODID:x"}
	cal, err := ical.NewDecoder(strings.NewReader(strings.Join(append(append(head, lines...), "END:VCALENDAR", ""), "\r\n"))).Decode()
	if err != nil {
		t.Fatal(err)
	}
	return cal
}

func TestZoneNames(t *testing.T) {
	for id, want := range map[string]string{
		"Europe/Paris": "Europe/Paris", "W. Europe Standard Time": "Europe/Berlin",
		"/freeassociation.sourceforge.net/Europe/Paris": "Europe/Paris", "Somewhere": "", "": "",
	} {
		if got := zoneName(id); got != want {
			t.Errorf("%q: %q, want %q", id, got, want)
		}
	}
	cal := decode(t, "BEGIN:VEVENT", "UID:a", "DTSTAMP:20270101T000000Z",
		"DTSTART;TZID=W. Europe Standard Time:20270705T090000", "DTEND;TZID=W. Europe Standard Time:20270705T100000", "END:VEVENT")
	if e := fromVEvent("/a.ics", "/", master(cal)); e.Start != "2027-07-05T09:00:00+02:00" || e.TimeZone != "Europe/Berlin" {
		t.Fatalf("an Outlook event: %+v", e)
	}
}

// A series moved keeps its occurrences deleted or changed alone.
func TestSeriesMovedWithItsExceptions(t *testing.T) {
	cal := decode(t, "BEGIN:VEVENT", "UID:a", "DTSTAMP:20270101T000000Z", "SEQUENCE:5",
		"DTSTART;TZID=Europe/Paris:20270104T090000", "DTEND;TZID=Europe/Paris:20270104T100000", "RRULE:FREQ=WEEKLY",
		"EXDATE;TZID=Europe/Paris:20270111T090000,20270705T090000", "END:VEVENT",
		"BEGIN:VEVENT", "UID:a", "DTSTAMP:20270101T000000Z", "RECURRENCE-ID;TZID=Europe/Paris:20270118T090000",
		"DTSTART;TZID=Europe/Paris:20270119T150000", "DTEND;TZID=Europe/Paris:20270119T160000", "END:VEVENT")
	series := master(cal)
	f, err := calendar.ParseFields(map[string]any{"start": "2027-01-05T10:30:00+01:00", "end": "2027-01-05T11:30:00+01:00", "timeZone": "Europe/Paris"}, false)
	if err != nil {
		t.Fatal(err)
	}
	before, allDay, _ := icalTime(series.Props.Get(ical.PropDateTimeStart))
	applyFields(series, f, true)
	moveExceptions(cal, series, before, allDay)
	got := []string{}
	for _, p := range series.Props.Values(ical.PropExceptionDates) {
		got = append(got, p.Value)
	}
	got = append(got, cal.Children[1].Props.Get(ical.PropRecurrenceID).Value, cal.Children[1].Props.Get(ical.PropDateTimeStart).Value,
		series.Props.Get(ical.PropSequence).Value)
	if s := strings.Join(got, " "); s != "20270112T103000 20270706T103000 20270119T103000 20270119T150000 6" {
		t.Fatal(s)
	}
}
