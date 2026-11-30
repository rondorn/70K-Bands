#!/usr/bin/env python3
from __future__ import annotations

import sys
import tempfile
import unittest
from datetime import datetime
from pathlib import Path

TOOLS_ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS_ROOT))

from reporting.models import FestivalConfig, UserRecord
from reporting.usage import (
    MonthlyUsageTracker,
    count_active_users_by_platform,
    count_active_users_for_report,
    get_year_over_year_data,
    load_app_data_archive,
    load_monthly_archive_totals,
    parse_archive_month,
    update_current_month_archive,
    update_yearly_archive_from_users,
    write_app_data_archive,
    yearly_app_data_path,
)


def _user(last_launch: str, userid: str, platform: str = "iOS") -> UserRecord:
    return UserRecord(
        num_bands_ranked=0,
        num_shows_marked=0,
        country="",
        language="",
        last_launch=last_launch,
        platform=platform,
        userid=userid,
        os_version="",
        app_version="",
        active_profiles="",
    )


class YearlyArchiveTests(unittest.TestCase):
    def test_parse_archive_month(self) -> None:
        self.assertEqual(parse_archive_month("January"), 1)
        self.assertEqual(parse_archive_month("Sep"), 9)
        self.assertEqual(parse_archive_month("10"), 10)
        self.assertEqual(parse_archive_month("2026-03"), 3)
        self.assertIsNone(parse_archive_month(""))
        self.assertIsNone(parse_archive_month("not-a-month"))

    def test_year_over_year_table(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            output_dir = Path(tmp)
            write_app_data_archive(
                yearly_app_data_path(output_dir, 2025),
                {1: 100, 2: 200},
            )
            write_app_data_archive(
                yearly_app_data_path(output_dir, 2026),
                {1: 125, 2: 180},
            )
            headers, rows = get_year_over_year_data(output_dir)
            self.assertEqual(headers, ["Month", "2025", "2026", "YoY Change"])
            self.assertEqual(rows[0], ["January", "100", "125", "+25.0%"])
            self.assertEqual(rows[1], ["February", "200", "180", "-10.0%"])

    def test_keeps_other_months_and_replaces_current_month_if_today_is_higher(self) -> None:
        now = datetime(2026, 1, 31, 18, 0, 0)
        with tempfile.TemporaryDirectory() as tmp:
            output_dir = Path(tmp)
            write_app_data_archive(
                yearly_app_data_path(output_dir, 2026),
                {1: 800, 2: 400},
            )
            update_current_month_archive(output_dir, 912, now)
            self.assertEqual(
                load_app_data_archive(yearly_app_data_path(output_dir, 2026)),
                {1: 912, 2: 400},
            )

    def test_keeps_stored_current_month_if_today_is_smaller(self) -> None:
        now = datetime(2026, 1, 31, 18, 0, 0)
        with tempfile.TemporaryDirectory() as tmp:
            output_dir = Path(tmp)
            write_app_data_archive(
                yearly_app_data_path(output_dir, 2026),
                {1: 912, 3: 500},
            )
            update_current_month_archive(output_dir, 815, now)
            self.assertEqual(
                load_app_data_archive(yearly_app_data_path(output_dir, 2026)),
                {1: 912, 3: 500},
            )

    def test_counts_utc_last_launch_after_local_now_like_platforms_tab(self) -> None:
        # lastLaunch is stored in UTC. 19:36 UTC is 12:36 PDT; a naive <= now
        # check would drop these users even though Platforms still counts them.
        now = datetime(2026, 9, 25, 12, 36, 0)
        users = [
            _user("2026-09-25 19:36:00", "utc-today"),
            _user("2026-09-20 08:00:00", "recent"),
            _user("2026-08-01 08:00:00", "too-old"),
        ]
        self.assertEqual(count_active_users_for_report(users, window_days=30, now=now), 2)

    def test_archive_uses_platforms_total_including_utc_afternoon_users(self) -> None:
        now = datetime(2026, 9, 25, 12, 36, 0)
        users = [_user("2026-09-25 19:36:00", f"user-{i}") for i in range(921)]
        with tempfile.TemporaryDirectory() as tmp:
            output_dir = Path(tmp)
            write_app_data_archive(
                yearly_app_data_path(output_dir, 2026),
                {9: 859},
            )
            update_yearly_archive_from_users(output_dir, users, now=now)
            self.assertEqual(
                load_app_data_archive(yearly_app_data_path(output_dir, 2026)),
                {9: 921},
            )

    def test_platform_split_matches_total(self) -> None:
        now = datetime(2026, 11, 29, 12, 0, 0)
        users = [
            *[_user("2026-11-20 10:00:00", f"ios-{i}", "iOS") for i in range(3)],
            *[_user("2026-11-20 10:00:00", f"and-{i}", "Android") for i in range(2)],
            _user("2026-09-01 10:00:00", "old", "iOS"),
        ]
        total, platforms = count_active_users_by_platform(users, window_days=30, now=now)
        self.assertEqual(total, 5)
        self.assertEqual(platforms, {"iOS": 3, "Android": 2})

    def test_monthly_usage_total_uses_yoy_archive_high(self) -> None:
        with tempfile.TemporaryDirectory() as tmp:
            output_dir = Path(tmp)
            write_app_data_archive(
                yearly_app_data_path(output_dir, 2026),
                {10: 935, 11: 882},
            )
            monthly_path = output_dir / "monthly_usage_history.json"
            monthly_path.write_text(
                '{"2026-11":{"max_users":214,"ios":101,"android":113},'
                '"2026-10":{"max_users":396,"ios":170,"android":226}}',
                encoding="utf-8",
            )
            config = FestivalConfig(
                id="70k",
                name="70K",
                pointer_url="",
                pointer_path=output_dir / "pointer.txt",
                public_data_dir=output_dir,
                data_dir=output_dir,
                output_dir=output_dir,
                firebase_export_url="",
                firebase_service_account=None,
                json_backup_path=output_dir / "data.json",
                reports_main="main.html",
                reports_full="full.html",
                reports_languages={},
                min_votes=50,
                active_user_days=30,
                total_user_base_for_attendance=2920,
                daily_history_path=output_dir / "daily.json",
                monthly_history_path=monthly_path,
                user_data_csv=output_dir / "userData.csv",
                ranking_data_csv=output_dir / "rankingData.csv",
                event_data_csv=output_dir / "eventData.csv",
            )
            self.assertEqual(
                load_monthly_archive_totals(output_dir),
                {"2026-10": 935, "2026-11": 882},
            )
            _headers, rows = MonthlyUsageTracker(config).get_monthly_usage_data()
            self.assertEqual(rows[0][0], "Nov 2026")
            self.assertEqual(rows[0][3], "882")
            self.assertEqual(rows[0][1], "47.2%")
            self.assertEqual(rows[1][0], "Oct 2026")
            self.assertEqual(rows[1][3], "935")


if __name__ == "__main__":
    unittest.main()
