"""Make a blind copy of a transcript for the rater.

Input (stdin): transcript text. Each line that starts a speaker turn has a clock time in
brackets, for example `[17:20:28] Microphone: Hi`. A date before the time is permitted.

Output (stdout): the same text with each clock time replaced by the minutes and seconds from
the first line, for example `[0:00] Microphone: Hi`. Give the rater only this text: no title,
no date, no file name that shows the meeting.

Usage:
    python3 blind_transcript.py < transcript.txt > blind.txt
"""
import re
import sys

STAMP = re.compile(r"^\[[^\]]*?(\d\d):(\d\d):(\d\d)[^\]]*\] ?", re.M)


def blind(text):
    start = previous = None
    days = 0

    def relative(m):
        nonlocal start, previous, days
        seconds = int(m[1]) * 3600 + int(m[2]) * 60 + int(m[3]) + days
        if previous is not None and seconds < previous - 43200:  # the meeting passed midnight
            days += 86400
            seconds += 86400
        previous = seconds
        if start is None:
            start = seconds
        return f"[{(seconds - start) // 60}:{(seconds - start) % 60:02d}] "

    return STAMP.sub(relative, text)


if __name__ == "__main__":
    sys.stdout.write(blind(sys.stdin.read()))
