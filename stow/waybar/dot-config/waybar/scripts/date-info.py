#!/usr/bin/env python3
"""Output the date (unpadded day) plus a month-calendar tooltip for Waybar."""

import calendar
import datetime
import json
import locale

try:
    locale.setlocale(locale.LC_TIME, "")
except locale.Error:
    pass

TODAY_STYLE = "<span background='#81A1C1' foreground='#2E3440'><b>{}</b></span>"

now = datetime.datetime.now()
text = now.strftime("%a %-d %b")

# Week starts on Sunday (en_US), matching Waybar's locale-derived calendar.
cal = calendar.TextCalendar(firstweekday=6)

lines = [now.strftime("%B %Y"), cal.formatweekheader(2).rstrip()]
for week in cal.monthdatescalendar(now.year, now.month):
    cells = []
    for d in week:
        if d.month != now.month:
            cells.append("  ")
        elif d.day == now.day:
            cells.append(TODAY_STYLE.format(f"{d.day:2d}"))
        else:
            cells.append(f"{d.day:2d}")
    lines.append(" ".join(cells).rstrip())

tooltip = "<tt><big>{}</big></tt>".format("\n".join(lines))

print(json.dumps({"text": text, "tooltip": tooltip}))
