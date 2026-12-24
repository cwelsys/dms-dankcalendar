#!/usr/bin/env bash
set -euo pipefail

repo_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd)
fake_bin=$(mktemp -d)
trap 'rm -rf -- "$fake_bin"' EXIT

cat >"$fake_bin/dcal" <<'SH'
#!/usr/bin/env bash
start=$(date -u -d '+10 minutes' +%Y-%m-%dT%H:%M:%SZ)
end=$(date -u -d '+40 minutes' +%Y-%m-%dT%H:%M:%SZ)
jq -nc --arg start "$start" --arg end "$end" '{events:[{
  summary:"Planning = review", start:$start, end:$end, allDay:false,
  location:"Room 2", description:"First line\nSecond line",
  meetingUrl:"https://meet.invalid/example", url:"https://calendar.invalid/event"
}]}'
SH
chmod +x "$fake_bin/dcal"

payload=$(PATH="$fake_bin:$PATH" "$repo_dir/get-next-event" 1 5)
jq -e '
  .summary == "Planning = review" and
  .allDay == false and
  .location == "Room 2" and
  .description == "First line\nSecond line" and
  .meetingUrl == "https://meet.invalid/example" and
  .url == "https://calendar.invalid/event"
' <<<"$payload" >/dev/null

cat >"$fake_bin/dcal" <<'SH'
#!/usr/bin/env bash
if [ "$2" = calendars.list ]; then
    echo '[{"id":"secret","hidden":true},{"id":"work","hidden":false}]'
    exit
fi
at() { date -u -d "+$1 minutes" +%Y-%m-%dT%H:%M:%SZ; }
jq -nc --arg day "$(date -u -d tomorrow +%Y-%m-%dT00:00:00Z)" --arg a "$(at 5)" --arg b "$(at 10)" --arg c "$(at 15)" --arg d "$(at 2000)" --arg e "$(at 2030)" '{events:[
  {summary:"Hidden", calendarId:"secret", start:$a, end:$e},
  {summary:"Focus time", calendarId:"work", start:$b, end:$e, transparency:"transparent"},
  {summary:"Rebecca'"'"'s Office Hours", calendarId:"work", start:$c, end:$e},
  {summary:"Holiday", calendarId:"work", start:$day, end:$day, allDay:true, transparency:"transparent"},
  {summary:"Review", calendarId:"work", start:$d, end:$e}
]}'
SH

next() { PATH="$fake_bin:$PATH" "$repo_dir/get-next-event" 3 5 | jq -r .summary; }
expect() { [ "$1" = "$2" ] || { printf 'expected %s, got %s\n' "$2" "$1" >&2; exit 1; }; }
expect "$(next)" "Focus time"
expect "$(SKIP_FREE=1 next)" "Rebecca's Office Hours"
expect "$(SKIP_FREE=1 SKIP_TITLES=' office hours , ,lunch' next)" "Review"
expect "$(SKIP_TITLES='focus,office' next)" "Holiday"
expect "$(SKIP_ALL_DAY=1 SKIP_TITLES='focus,office' next)" "Review"
expect "$(PATH="$fake_bin:$PATH" "$repo_dir/get-agenda-events" 1 7 | jq -r '[.events[].summary] | length')" 4

printf '%s\n' 'next-event tests: ok'
