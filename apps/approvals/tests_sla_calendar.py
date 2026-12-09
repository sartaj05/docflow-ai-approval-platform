from datetime import datetime, time
from zoneinfo import ZoneInfo

from django.test import TestCase

from apps.approvals.models import (
    ApprovalBusinessCalendar,
    ApprovalBusinessHoliday,
)
from apps.approvals.services.business_calendar import add_business_hours
from apps.organizations.models import Organization


class BusinessCalendarTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Calendar Org",
            email="calendar@example.com",
        )
        self.calendar = ApprovalBusinessCalendar.objects.create(
            organization=self.organization,
            name="India Working Hours",
            timezone="Asia/Kolkata",
            workday_start=time(9, 0),
            workday_end=time(17, 0),
            working_days=[0, 1, 2, 3, 4],
        )
        ApprovalBusinessHoliday.objects.create(
            calendar=self.calendar,
            date=datetime(2027, 1, 1).date(),
            name="New Year holiday",
        )

    def test_deadline_skips_weekends_and_holidays_in_calendar_timezone(self):
        start = datetime(2026, 12, 31, 16, 0, tzinfo=ZoneInfo("Asia/Kolkata"))

        deadline = add_business_hours(start, 2, self.calendar)

        self.assertEqual(deadline.astimezone(ZoneInfo("Asia/Kolkata")).date().isoformat(), "2027-01-04")
        self.assertEqual(deadline.astimezone(ZoneInfo("Asia/Kolkata")).hour, 10)

    def test_elapsed_hours_are_preserved_without_calendar(self):
        start = datetime(2026, 12, 31, 16, 0, tzinfo=ZoneInfo("UTC"))

        deadline = add_business_hours(start, 2)

        self.assertEqual(deadline, datetime(2026, 12, 31, 18, 0, tzinfo=ZoneInfo("UTC")))
