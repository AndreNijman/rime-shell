#!/usr/bin/env bash
# ─────────────────────────────────────────────────────────────────────────────
#  run-calendar-app-test.sh: Rime Calendar (app-calendar.qml), driven by a
#  finger.
#
#  On the rig of tests/lib/phone-app.sh, with tests/calendar-fake.py in the
#  place of rime-calendar. It asserts what a finger on a screen asked the
#  calendar service for, and that what the service says gets on the screen.
#
#    * the month, a week and its days, turning them with a finger, and today
#    * an event: what it says, an invitation's answer, deleting (which asks)
#    * a new one: its name, its time turned with a finger, day, repeats, reminder; changing one
#    * search, the calendars, adding one (and a wrong password), removing one
#    * what comes from outside: a reminder's event, a file of events
#    * in the phone's own shell: its icon, its keyboard, the swipe back, and
#      nothing drawn while nothing changes
#
#  `alone` or `phone` runs the first part or the last by itself.
#  SHOTS=<dir> keeps a picture of every screen. RIME_TOUCH_SHIM as in
#  run-mobile-shell-test.sh.
# ─────────────────────────────────────────────────────────────────────────────
set -uo pipefail
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/.." && pwd)"
. "$here/lib/headless.sh"
headless_require quickshell labwc wlr-randr python3 wtype node
app=rime-calendar-app target=calendar suite=run-calendar-app-test
# shellcheck source=tests/lib/phone-app.sh
. "$here/lib/phone-app.sh"
phone_app_begin

headless_rime_palette "${PALETTE:-dark}"
export LC_ALL=C.UTF-8 RIME_SHELL_DIR="$root"
# It is always the morning of the last day of 2026 here, whatever day it is, so
# that the workshop is at ten today and tomorrow is in another year.
clock="${RIME_CLOCK_SHIM:-}"
if [ -z "$clock" ]; then
    clock="$W/clock-shim.so"
    "${CC:-cc}" -shared -fPIC -O1 -o "$clock" "$here/clock-shim.c" || { echo "FAIL: the clock shim did not compile"; exit 1; }
fi
export TZ=UTC0
echo $(($(date -d '2026-12-31 09:05' +%s) - $(date +%s))) > "$W/shift"
export LD_PRELOAD="$clock" RIME_CLOCK_SHIFT="$W/shift"
[ "$(date +%F)" = 2026-12-31 ] || { echo "FAIL: the clock did not move (it is $(date))"; exit 1; }
# As the app says it: with the year, when that is not this one.
day() { date -d "$1" "+%A %-d %B$([ "$(date -d "$1" +%Y)" = "$(date +%Y)" ] || date -d "$1" "+ %Y")"; }
: > "$W/asked"
python3 "$here/calendar-fake.py" "$XDG_RUNTIME_DIR/rime-calendar.sock" "$W/asked" <> "$W/say" > "$W/fake.log" 2>&1 & fake=$!
trap 'kill "$fake" 2>/dev/null; cleanup' EXIT INT TERM

phone_app_start

if [ "${1:-}" != phone ]; then
echo "── the month ──"
"$root/bin/rime-calendar-app" > "$W/qs.log" 2>&1 & qs=$!
if until_ 20 is "s['pages'] == ['MonthPage'] and s['events'] > 3 and s['next'] == 'Robotics workshop'"; then ok "it opens on the month, with what is on"; else bad "it did not open (state: $(state))"; tail -20 "$W/qs.log"; exit 1; fi
until_ 5 grep -q "touchscreen added" "$W/comp.log" || { bad "the compositor has no touchscreen"; exit 1; }
mark=0; asked "it asks for the months around it" "v['t'] == 'watch' and v['end'] - v['start'] > 80 * 86400000"
# How long a swipe from page to page takes, in ms. A list moves from the first
# movement it sees, and a busy runner has read all of a 150 ms swipe in one frame:
# nothing moved. It is the way it goes that turns the page here, not its speed.
PAGE=600
sleep 0.4; shot month
swipe 360 400 60 400 $PAGE; want "a swipe turns to the next month" "s['month'] == 1"; shot month-next
swipe 60 400 360 400 $PAGE; want "and back" "s['month'] == 0"
swipe 60 400 360 400 $PAGE; want "or to the last" "s['month'] == -1"; press "Today"; want "and one tap to today" "s['month'] == 0 and s['day'] == 0"
swipe 360 400 330 400 400 200; want "a small one turns nothing" "s['month'] == 0 and s['pages'] == ['MonthPage']"

echo "── a week and its days ──"
press "Week"; want "today's week, with today's events" "s['week'] and s['day'] == 0"
until_ 4 place "Robotics workshop, 10:00 to 12:00, Hall 2" >/dev/null && ok "the next one on top" || bad "no workshop"; shot week
swipe 360 500 60 500 $PAGE; want "a swipe over them is the next day" "s['day'] == 1"; shot week-tomorrow
swipe 60 500 360 500 $PAGE; want "and back" "s['day'] == 0"
swipe 360 180 60 180 $PAGE; want "a swipe over the week is the next week" "s['day'] == 7"; press "Today"; want "and one tap to today" "s['day'] == 0"
wtype -s 120 -M alt -k Left -m alt; want "Alt+Left, the side swipe, goes back to the month" "not s['week'] and s['pages'] == ['MonthPage']"
press "$(day today)"; want "a day in the month opens its week" "s['week'] and s['day'] == 0"

echo "── an event ──"
fresh; press "Robotics workshop, 10:00 to 12:00, Hall 2"; page "tapped, it opens" EventPage
asked "and is asked for whole" "v['t'] == 'event' and v['id'] == '1'"; until_ 4 place "Change" >/dev/null; shot event
fresh; press "Delete"; never "deleting asks first" "v['t'] == 'remove'"; shot event-delete
press "Keep"; never "and can be left" "v['t'] == 'remove'"; press "Back"; page "back" MonthPage
press "Family dinner, 13:00 to 15:00, you are invited"; page "an invitation" EventPage; until_ 4 place "Going" >/dev/null; shot invitation
fresh; [ -z "$(place "Change")" ] && ok "cannot be changed, being somebody else's" || bad "it can be changed"; press "Going"; asked "is answered with a tap" "v['t'] == 'answer' and v['answer'] == 'yes'"; press "Back"; page "back" MonthPage
press "Robotics workshop, 10:00 to 12:00, Hall 2"; press "Delete"; press "And later"; fresh; press "Delete it"; asked "a repeating one goes from that day on, if that is what was chosen" "v['t'] == 'remove' and v['id'] == '1' and v['which'] == 'later'"
page "and its page goes" MonthPage; want "and it is off the week" "s['next'] == 'Pick up the drawings'"

echo "── a new one ──"
press "New event"; page "has a page" EditPage; until_ 4 is "s['typing']" && ok "ready for its name" || bad "no cursor"; shot new
typed "Science fair"; sleep 0.2
read -r x y <<<"$(place "Hour, 10")"; swipe "$x" $((y + 30)) "$x" $((y - 48)) 400 150
want "its hour turns with a finger, right there" "s['draft']['start'] >= $(date -d 'today 11:00' +%s)000 and s['pages'][-1] == 'EditPage'"
read -r x y <<<"$(place "Minute, 00")"; t tap "$x" $((y + 40)); want "and a tap takes it five minutes on" "s['draft']['start'] // 60000 % 60 == 5"; shot new-time
want "it stays an hour long" "s['draft']['end'] - s['draft']['start'] == 3600000"
end="$(state | python3 -c 'import json,sys,time; print(time.strftime("%H:%M", time.localtime(json.load(sys.stdin)["draft"]["end"] / 1000)))')"
press "Until $end"; page "another end has a page" EndPage; shot end; read -r x y <<<"$(place "Minute, 05")"; t tap "$x" $((y + 40)); want "where it is turned too" "s['draft']['end'] - s['draft']['start'] == 3900000"; press "Done"; page "back" EditPage
press "2 h"; want "how long is a tap" "s['draft']['end'] - s['draft']['start'] == 7200000"
press "$(day today), Today"; page "its day" DayPage; shot day; press "$(day tomorrow)"; press "Done"; page "back" EditPage
want "is the one that was tapped" "s['draft']['start'] >= $(date -d 'tomorrow 00:00' +%s)000"
press "Other repeats"; page "its repeats" RepeatPage; press "Every month"; press "Done"; page "back" EditPage
press "Reminder 1 day before"; sleep 0.3; shot new-done
fresh; press "Save"; asked "saved as it was set" "v['t'] == 'save' and not v.get('id') and v['title'] == 'Science fair' and v['repeat'] == 'monthly' and v['reminders'] == [1440] and v['end'] - v['start'] == 7200000 and v['calendar'] == 'home'"
page "and back" MonthPage; want "on its day" "s['week'] and s['day'] == 1"; until_ 4 is "s['events'] > 3"; shot saved

echo "── changing one ──"
press "Today"; press "Pick up the drawings, 12:30 to 13:00, on the way home"; press "Change"; page "opens the same page" EditPage
want "with what it was" "s['draft']['title'] == 'Pick up the drawings' and s['draft']['calendar'] == 'club'"
press "All day"; want "it can be all day" "s['draft']['allDay']"; sleep 0.4; shot change-allday
fresh; press "Save"; asked "and is saved as the same one" "v['t'] == 'save' and v['id'] == '2' and v['allDay'] and v['title'] == 'Pick up the drawings'"
page "and back to its day" MonthPage
press "New event"; page "one that was not wanted" EditPage; fresh; typed "Nothing"; press "Back"; page "is left" MonthPage; never "and not saved" "v['t'] == 'save'"

echo "── search ──"
press "Search"; page "has a page" SearchPage; until_ 4 is "s['typing']"; fresh; typed "fair"; asked "it looks as it is typed" "v['t'] == 'search' and v['text'] == 'fair'"
until_ 4 place "Science fair" >/dev/null; sleep 0.3; shot search; press "Back"; page "back" MonthPage

echo "── the calendars ──"
press "Calendars"; page "are on a page" CalendarsPage; sleep 0.3; shot calendars
press "Club"; page "each has one" CalendarPage; shot calendar; fresh; press "Hidden, no reminders"; asked "it can be hidden" "v['t'] == 'show' and v['id'] == 'club' and v['on'] is False"
press "Shown"; asked "and shown" "v['t'] == 'show' and v['on']"; press "Use for new events"; asked "and get the new events" "v['t'] == 'prefer' and v['id'] == 'club'"; press "Back"; page "back" CalendarsPage
press "Add a calendar"; page "one more" AddPage; sleep 0.3; shot add; press "iCloud"; page "from an account" AccountPage; until_ 4 is "s['typing']"
typed "kim@example.org"; press "Password"; typed "wrong"; fresh; press "Add"; asked "asks its server" "v['t'] == 'caldav' and v['server'] == 'icloud' and v['user'] == 'kim@example.org' and v['password']"
until_ 4 place "That name or password isn't right" >/dev/null && ok "and says what is wrong, on the page" || bad "it does not say"; shot account-wrong
press "Password"; wtype -s 120 -M ctrl -k a -m ctrl; typed "secret"; press "Add"; page "with the right one it is added" CalendarsPage; until_ 4 place "Work" >/dev/null && ok "with its calendars" || bad "no Work"; sleep 0.3; shot calendars-more
fresh; press "Remove"; page "removing asks first" RemovePage; never "and does nothing by itself" "v['t'] == 'remove_calendar'"; shot remove
press "Remove"; asked "then does" "v['t'] == 'remove_calendar' and v['id'] == 'acc'"; page "and goes back" CalendarsPage; press "Back"; page "back" MonthPage

echo "── from outside ──"
say_ '{"t":"open","id":"4","offer":null}'; page "a reminder opens its event" EventPage; until_ 4 place "Change" >/dev/null && ok "whole" || bad "no event"
say_ '{"t":"open","id":"3","offer":null}'; page "one that is gone goes back to the calendar" MonthPage; until_ 4 place "That event isn't there any more" >/dev/null && ok "which says so" || bad "it says nothing"; shot gone
say_ '{"t":"open","id":"","offer":{"path":"/tmp/x.ics","count":1,"events":[{"id":"x","calendar":"","title":"From a file","place":"Library","start":1798700400000,"end":1798704000000,"allDay":false,"answer":"","cancelled":false}]}}'
page "a file of events shows what is in it" OfferPage; fresh; sleep 0.4; shot offer; press "Add"; asked "and is added with a tap" "v['t'] == 'take' and v['path'] == '/tmp/x.ics' and v['calendar']"; page "to the calendar" MonthPage
kill "$fake"; wait "$fake" 2>/dev/null; want "without its service it says so" "not s['available']"; until_ 4 place "Start it" >/dev/null && ok "and offers to start it" || bad "no way to start it"; sleep 0.4; shot no-service

echo "── the log ──"
if grep -E "TypeError|ReferenceError|is not a type|Binding loop|Unable to assign|Cannot (read|assign|call|open)|src/apps/.*(WARN|rror)" "$W/qs.log"; then bad "QML complaints (above)"; else ok "no QML complaint in the whole run"; fi
[ -z "$(headless_privileged_calls)" ] && ok "no privilege helper was called" || bad "privileged calls: $(headless_privileged_calls)"
python3 "$here/calendar-fake.py" "$XDG_RUNTIME_DIR/rime-calendar.sock" "$W/asked" <> "$W/say" > "$W/fake.log" 2>&1 & fake=$!
fi

if [ "${1:-}" != alone ]; then
echo "── in the phone's shell ──"
phone_shell_start "$root/dots-extra/calendar-app/org.rimeos.Calendar.desktop"
press() { phone_press "$1"; }
shot phone-home; p tap 134 2195
if until_ 15 phone "s['view'] == 'app' and s['apps'] == ['org.rimeos.Calendar'] and not s['moving']"; then ok "its icon opens it, under its own name"; else bad "the icon (the shell: $("$root/bin/rime-shell-mobile" ipc call mobile status 2>/dev/null))"; fi
want "on the month" "s['pages'] == ['MonthPage'] and s['events'] > 3"; sleep 0.5; shot phone-month
still "which draws nothing while nothing changes"
press "Week"; want "a week" "s['week']"; sleep 0.6; shot phone-week
still "nor does a week"
press "New event"; page "a new event" EditPage; until_ 4 phone "s['keyboard']" && ok "brings the phone's keyboard" || bad "no keyboard"
sleep 0.4; for c in f a i r; do key "$c"; done; sleep 0.4; shot phone-new
still "nor does the keyboard and its cursor"
fresh; press "Save"; asked "which types its name" "v['t'] == 'save' and v['title'].lower() == 'fair'"; page "and back" MonthPage
until_ 4 phone "not s['keyboard']" && ok "and the keyboard goes" || bad "the keyboard stayed"
press "Search"; page "a page" SearchPage; until_ 4 phone "s['keyboard']"; sleep 0.4
p swipe 5 1000 400 1000 150; until_ 4 phone "not s['keyboard']"; want "a swipe from the side puts the keyboard away" "s['pages'][-1] == 'SearchPage'"
p swipe 5 1000 400 1000 150; page "and the next goes back" MonthPage
p swipe 5 1200 400 1200 150; want "again, from the week to the month" "not s['week'] and s['pages'] == ['MonthPage']"
fi
phone_app_end
