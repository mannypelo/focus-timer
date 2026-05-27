#!/usr/bin/env python3
"""Focus Timer — terminal Pomodoro with progress bar and session log."""

import argparse
import json
import os
import sys
import time
import winsound
from datetime import datetime, date

SESSIONS_FILE = os.path.join(os.path.dirname(__file__), "sessions.json")
BAR_WIDTH = 40

WORK_DURATION = 25 * 60   # seconds
BREAK_DURATION = 5 * 60
LONG_BREAK_DURATION = 15 * 60

# ANSI helpers
RESET  = "\033[0m"
BOLD   = "\033[1m"
GREEN  = "\033[92m"
YELLOW = "\033[93m"
CYAN   = "\033[96m"
RED    = "\033[91m"
GRAY   = "\033[90m"
CLEAR_LINE = "\033[2K\r"


def supports_ansi():
    return sys.stdout.isatty()


def fmt(text, *codes):
    if not supports_ansi():
        return text
    return "".join(codes) + text + RESET


def progress_bar(elapsed, total):
    filled = int(BAR_WIDTH * elapsed / total)
    bar = "█" * filled + "░" * (BAR_WIDTH - filled)
    pct = int(100 * elapsed / total)
    return f"[{bar}] {pct:3d}%"


def format_time(seconds):
    m, s = divmod(int(seconds), 60)
    return f"{m:02d}:{s:02d}"


def beep_done():
    """Play a gentle completion chime using Windows beep."""
    try:
        for freq, dur in [(880, 150), (1100, 150), (1320, 300)]:
            winsound.Beep(freq, dur)
    except Exception:
        pass  # non-Windows or audio unavailable


def beep_tick():
    """Subtle tick every minute."""
    try:
        winsound.Beep(440, 50)
    except Exception:
        pass


def run_timer(label, duration_seconds, color):
    print()
    print(fmt(f"  {label}", BOLD, color))
    print(fmt(f"  Duration: {format_time(duration_seconds)}", GRAY))
    print()

    start = time.time()
    last_minute = -1

    try:
        while True:
            elapsed = time.time() - start
            remaining = duration_seconds - elapsed

            if remaining <= 0:
                break

            bar = progress_bar(elapsed, duration_seconds)
            time_str = format_time(remaining)

            line = f"  {fmt(bar, color)}  {fmt(time_str + ' remaining', BOLD)}"
            print(CLEAR_LINE + line, end="", flush=True)

            current_minute = int(elapsed // 60)
            if current_minute != last_minute and current_minute > 0:
                beep_tick()
                last_minute = current_minute

            time.sleep(0.5)

    except KeyboardInterrupt:
        print(CLEAR_LINE)
        print(fmt("  Session cancelled.", YELLOW))
        return False

    print(CLEAR_LINE + f"  {fmt(progress_bar(duration_seconds, duration_seconds), color)}  {fmt('00:00', BOLD)}")
    print()
    print(fmt("  Done! Great work.", BOLD, GREEN))
    beep_done()
    return True


def load_sessions():
    if os.path.exists(SESSIONS_FILE):
        with open(SESSIONS_FILE) as f:
            return json.load(f)
    return []


def save_session(session_type, duration_minutes):
    sessions = load_sessions()
    sessions.append({
        "date": date.today().isoformat(),
        "time": datetime.now().strftime("%H:%M"),
        "type": session_type,
        "minutes": duration_minutes,
    })
    with open(SESSIONS_FILE, "w") as f:
        json.dump(sessions, f, indent=2)


def show_stats():
    sessions = load_sessions()
    if not sessions:
        print(fmt("  No sessions logged yet. Start your first session!", GRAY))
        return

    today = date.today().isoformat()
    today_sessions = [s for s in sessions if s["date"] == today]
    work_sessions = [s for s in today_sessions if s["type"] == "work"]
    break_sessions = [s for s in today_sessions if s["type"] in ("break", "long break")]

    total_focus = sum(s["minutes"] for s in work_sessions)
    total_breaks = sum(s["minutes"] for s in break_sessions)

    print()
    print(fmt("  Today's Focus Stats", BOLD, CYAN))
    print(fmt("  " + "─" * 36, GRAY))
    print(f"  {fmt('Work sessions :', GRAY)}  {fmt(str(len(work_sessions)), BOLD, GREEN)}  ({total_focus} min)")
    print(f"  {fmt('Break sessions:', GRAY)}  {fmt(str(len(break_sessions)), BOLD, YELLOW)}  ({total_breaks} min)")
    print()

    if work_sessions:
        print(fmt("  Session log:", GRAY))
        for s in today_sessions:
            icon = "🍅" if s["type"] == "work" else "☕"
            # fallback icon for terminals that don't render emoji
            icon_txt = "[W]" if s["type"] == "work" else "[B]"
            label = s["type"].title()
            print(f"    {fmt(s['time'], GRAY)}  {icon_txt}  {label} — {s['minutes']} min")

    all_work = [s for s in sessions if s["type"] == "work"]
    all_total = sum(s["minutes"] for s in all_work)
    all_days = len({s["date"] for s in all_work})
    print()
    print(fmt(f"  All time: {len(all_work)} work sessions across {all_days} day(s) ({all_total} min total)", GRAY))
    print()


def main():
    # Enable ANSI on Windows
    if sys.platform == "win32":
        os.system("")

    parser = argparse.ArgumentParser(
        description="Focus Timer — Pomodoro for your terminal",
        formatter_class=argparse.RawDescriptionHelpFormatter,
        epilog="""
commands:
  work        25-min focus session  (default)
  break       5-min short break
  longbreak   15-min long break
  stats       show today's progress
        """,
    )
    parser.add_argument(
        "command",
        nargs="?",
        default="work",
        choices=["work", "break", "longbreak", "stats"],
    )
    parser.add_argument(
        "--minutes", "-m",
        type=int,
        help="override the duration in minutes",
    )
    args = parser.parse_args()

    if args.command == "stats":
        show_stats()
        return

    configs = {
        "work":      ("Work Session", WORK_DURATION, GREEN),
        "break":     ("Short Break",  BREAK_DURATION, YELLOW),
        "longbreak": ("Long Break",   LONG_BREAK_DURATION, CYAN),
    }

    label, duration, color = configs[args.command]
    if args.minutes:
        duration = args.minutes * 60

    print()
    print(fmt("  ╔══════════════════════╗", CYAN))
    print(fmt("  ║     FOCUS TIMER      ║", CYAN, BOLD))
    print(fmt("  ╚══════════════════════╝", CYAN))

    completed = run_timer(label, duration, color)

    if completed:
        save_session(args.command if args.command != "longbreak" else "long break", duration // 60)
        print(fmt("  Session saved. Run `python timer.py stats` to see your day.", GRAY))

    print()


if __name__ == "__main__":
    main()
