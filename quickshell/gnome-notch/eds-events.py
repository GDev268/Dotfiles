#!/usr/bin/env python3
"""Query and optionally sync GNOME Calendar (Evolution Data Server) events."""

import argparse
import calendar
import datetime
import json

import gi

gi.require_version("EDataServer", "1.2")
gi.require_version("ECal", "2.0")
from gi.repository import ECal, EDataServer  # noqa: E402

NO_WAIT = 4294967295  # GLib.MAXUINT32: read local/cached backend without blocking


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--month", default=datetime.date.today().strftime("%Y-%m"))
    parser.add_argument("--sync", action="store_true", help="Refresh CalDAV/remote calendars")
    args = parser.parse_args()

    year, month = (int(x) for x in args.month.split("-"))
    last_day = calendar.monthrange(year, month)[1]
    month_start = datetime.date(year, month, 1)
    month_end = datetime.date(year, month, last_day)

    today = datetime.date.today()
    upcoming_end = today + datetime.timedelta(days=30)

    range_start = min(month_start, today)
    range_end = max(month_end, upcoming_end) + datetime.timedelta(days=1)

    start_ts = int(datetime.datetime.combine(range_start, datetime.time.min).timestamp())
    end_ts = int(datetime.datetime.combine(range_end, datetime.time.min).timestamp())

    marked_days: set[int] = set()
    events_by_day: dict[str, list[dict]] = {}
    upcoming: list[dict] = []

    try:
        registry = EDataServer.SourceRegistry.new_sync(None)
        sources = registry.list_sources(EDataServer.SOURCE_EXTENSION_CALENDAR)
    except Exception:
        print(json.dumps({"month": args.month, "markedDays": [], "eventsByDay": {}, "upcoming": []}))
        return 0

    for source in sources:
        if not source.get_enabled():
            continue
        cal_name = source.get_display_name() or "Calendar"
        try:
            client = ECal.Client.connect_sync(source, ECal.ClientSourceType.EVENTS, NO_WAIT, None)
            if args.sync and client.check_refresh_supported():
                try:
                    client.refresh_sync(None)
                except Exception:
                    pass
        except Exception:
            continue

        def on_instance(comp, istart, iend, _canc, _data):
            summary = comp.get_summary() or "(No title)"
            all_day = bool(istart.is_date())

            if all_day:
                s_date = datetime.date(istart.get_year(), istart.get_month(), istart.get_day())
                e_date = datetime.date(iend.get_year(), iend.get_month(), iend.get_day())
                if e_date <= s_date:
                    e_date = s_date + datetime.timedelta(days=1)
                cur = s_date
                while cur < e_date:
                    iso = cur.isoformat()
                    if cur.year == year and cur.month == month:
                        marked_days.add(cur.day)
                        events_by_day.setdefault(iso, []).append(
                            {
                                "summary": summary,
                                "time": "All day",
                                "calendar": cal_name,
                                "allDay": True,
                                "sortKey": -1,
                            }
                        )
                    if today <= cur <= upcoming_end and cur == s_date:
                        upcoming.append(
                            {
                                "date": iso,
                                "dateLabel": cur.strftime("%b %d"),
                                "summary": summary,
                                "time": "All day",
                                "calendar": cal_name,
                                "sortKey": int(datetime.datetime.combine(cur, datetime.time.min).timestamp()),
                            }
                        )
                    cur += datetime.timedelta(days=1)
            else:
                s_dt = datetime.datetime.fromtimestamp(istart.as_timet())
                e_dt = datetime.datetime.fromtimestamp(iend.as_timet())
                s_date = s_dt.date()
                e_date = e_dt.date()
                if e_dt.time() == datetime.time.min and e_date > s_date:
                    e_date -= datetime.timedelta(days=1)
                cur = s_date
                while cur <= e_date:
                    iso = cur.isoformat()
                    if cur.year == year and cur.month == month:
                        marked_days.add(cur.day)
                        events_by_day.setdefault(iso, []).append(
                            {
                                "summary": summary,
                                "time": s_dt.strftime("%H:%M") if cur == s_date else "Cont.",
                                "calendar": cal_name,
                                "allDay": False,
                                "sortKey": int(s_dt.timestamp()) if cur == s_date else 0,
                            }
                        )
                    if today <= cur <= upcoming_end and cur == s_date:
                        upcoming.append(
                            {
                                "date": iso,
                                "dateLabel": cur.strftime("%b %d"),
                                "summary": summary,
                                "time": s_dt.strftime("%H:%M"),
                                "calendar": cal_name,
                                "sortKey": int(s_dt.timestamp()),
                            }
                        )
                    cur += datetime.timedelta(days=1)
            return True

        try:
            client.generate_instances_sync(start_ts, end_ts, None, on_instance, None)
        except Exception:
            continue

    for iso, evs in events_by_day.items():
        evs.sort(key=lambda item: (item["sortKey"], item["summary"]))
        for ev in evs:
            ev.pop("sortKey", None)

    upcoming.sort(key=lambda item: (item["sortKey"], item["summary"]))
    for ev in upcoming:
        ev.pop("sortKey", None)

    print(
        json.dumps(
            {
                "month": args.month,
                "markedDays": sorted(marked_days),
                "eventsByDay": events_by_day,
                "upcoming": upcoming[:15],
            }
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
