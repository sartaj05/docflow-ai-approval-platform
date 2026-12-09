from datetime import datetime, time, timedelta, timezone as datetime_timezone
from zoneinfo import ZoneInfo, ZoneInfoNotFoundError

from django.utils import timezone


DEFAULT_WORKING_DAYS = {0, 1, 2, 3, 4}


def _calendar_timezone(calendar):
    try:
        return ZoneInfo(calendar.timezone)
    except (ZoneInfoNotFoundError, AttributeError):
        return datetime_timezone.utc


def _as_local_datetime(value, tz):
    if timezone.is_naive(value):
        value = timezone.make_aware(value, datetime_timezone.utc)
    return value.astimezone(tz)


def _next_day_start(current, calendar, tz):
    next_date = current.date() + timedelta(days=1)
    return datetime.combine(next_date, calendar.workday_start, tzinfo=tz)


def add_business_hours(start, hours, calendar=None):
    """Add SLA hours inside working windows and return an aware UTC value."""

    if not calendar or hours <= 0:
        return start + timedelta(hours=max(hours, 0))

    tz = _calendar_timezone(calendar)
    current = _as_local_datetime(start, tz)
    remaining_seconds = float(hours) * 60 * 60
    working_days = set(calendar.working_days or DEFAULT_WORKING_DAYS)
    holidays = set(calendar.holidays.values_list("date", flat=True))
    day_start_time = calendar.workday_start or time(9, 0)
    day_end_time = calendar.workday_end or time(17, 0)

    if day_end_time <= day_start_time:
        return start + timedelta(hours=max(hours, 0))

    while remaining_seconds > 0:
        if current.weekday() not in working_days or current.date() in holidays:
            current = _next_day_start(current, calendar, tz)
            continue

        day_start = datetime.combine(current.date(), day_start_time, tzinfo=tz)
        day_end = datetime.combine(current.date(), day_end_time, tzinfo=tz)

        if current < day_start:
            current = day_start
        elif current >= day_end:
            current = _next_day_start(current, calendar, tz)
            continue

        available_seconds = (day_end - current).total_seconds()
        if remaining_seconds <= available_seconds:
            current += timedelta(seconds=remaining_seconds)
            remaining_seconds = 0
        else:
            remaining_seconds -= available_seconds
            current = _next_day_start(current, calendar, tz)

    return current.astimezone(datetime_timezone.utc)
