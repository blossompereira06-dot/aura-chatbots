"""Deterministic date-range resolution. The LLM only picks a period NAME; Python does the dates."""
from datetime import date, timedelta

PERIODS = ["today", "last_7_days", "last_30_days", "this_month", "last_month",
           "this_quarter", "this_year", "all_time"]


def resolve_period(name: str, today: date | None = None) -> tuple[date, date, str]:
    today = today or date.today()
    if name == "today":
        return today, today, "today"
    if name == "last_7_days":
        return today - timedelta(days=6), today, "last 7 days"
    if name == "last_30_days":
        return today - timedelta(days=29), today, "last 30 days"
    if name == "this_month":
        return today.replace(day=1), today, "this month"
    if name == "last_month":
        end = today.replace(day=1) - timedelta(days=1)
        return end.replace(day=1), end, "last month"
    if name == "this_quarter":
        q_start_month = 3 * ((today.month - 1) // 3) + 1
        return date(today.year, q_start_month, 1), today, "this quarter"
    if name == "this_year":
        return date(today.year, 1, 1), today, "this year"
    if name == "all_time":
        return date(2000, 1, 1), today, "all time"
    raise ValueError(f"unknown period '{name}'")
