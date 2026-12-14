---
title: First test of the conversation evaluation on four weeks of meetings
brief: >-
  A test of section 6.1. One rater agent for each meeting scored my part of the transcript on
  10 dimensions. Haiku rated 189 meetings and Opus rated one week, each with and without the
  clock times. A single Haiku score is noisy. The mean of the "thinking" dimensions decreases
  during the day in all passes, also when the rater cannot see the time.
date: 2026-12-13
status: tested, hypothesis is a candidate
---

# First test of the conversation evaluation on four weeks of meetings

## The question

Can a language model read a meeting transcript and give scores that show my cognitive state?
If yes, the scores must decrease when I am tired, for example late in the day.

This is the first test of section 6.1 of the [project document](../docs/project.md).

## What was tested

| Item | Value |
|---|---|
| Source | Granola transcripts of my own recordings, read through the Granola connector |
| Period | 2026-11-16 to 2026-12-11, 20 work days |
| Meetings | 189 listed, 183 with sufficient speech from me |
| Excluded | Recordings that other people made, because their microphone line is not me |
| Subject | The lines with the label `Microphone` |
| Prompt | [`components/conversation-evaluation/prompt.md`](../components/conversation-evaluation/prompt.md), version 1 |
| Blind copy | [`components/conversation-evaluation/blind_transcript.py`](../components/conversation-evaluation/blind_transcript.py) |
| Analysis | [`components/conversation-evaluation/analyze.py`](../components/conversation-evaluation/analyze.py) |

The rating passes:

| Pass | Model | Meetings | The rater sees |
|---|---|---|---|
| `haiku-blind` | Claude Haiku 5.5 | all 189 | The text with minutes from the meeting start. No title, no date, no clock time |
| `opus-blind` | Claude Opus 5.5 | the 45 of the last week | The same |
| `haiku-a` | Claude Haiku 5.5 | all 189 | The transcript from the connector, with title, date, and clock times |
| `haiku-b` | Claude Haiku 5.5 | the 45 of the last week | The same as `haiku-a` |
| `opus` | Claude Opus 5.5 | the 45 of the last week | The same as `haiku-a` |

## How

- One agent rated one meeting. An agent did not see other meetings or other ratings.
- The agents did not know the hypothesis.
- Each agent read the prompt file and one transcript, and returned one JSON object. A schema
  checked the object.
- All agents completed. No rating was lost.
- The blind copies had file names in a random order, so a file name did not show the meeting.
- The ratings and the per-meeting scores are personal data. They are not in the repository.

The analysis uses three scores:

- `composite`: the mean of the 10 dimensions.
- `thinking`: the mean of `tracking`, `question_quality`, `reasoning`, `memory`, `engagement`.
- `delivery`: the mean of `clarity`, `structure`, `fluency`, `conciseness`, `word_precision`.

An adjusted score is the score minus the mean of its context: the same meeting type and the
same language. This is necessary because the context changes the score more than the hour does.
In the blind Haiku pass, team meetings score 5.02 and one-to-one meetings 4.68. English scores
5.00 and Turkish 4.62. One-to-one meetings in Turkish are early in the day, and interviews in
English are late.

## Result 1: how reliable are the scores?

The scale is 1 to 7. Spearman correlation between two ratings of the same meetings:

| Value | Haiku two times, 43 meetings | Haiku against Opus, 43 meetings | Haiku, with and without the clock, 183 meetings | Opus, with and without the clock, 43 meetings |
|---|---|---|---|---|
| `composite` | 0.64 | 0.58 | 0.61 | 0.77 |
| `thinking` | 0.61 | 0.66 | 0.52 | 0.77 |
| `delivery` | 0.49 | 0.48 | 0.63 | 0.78 |
| `overall` | 0.66 | 0.45 | 0.42 | 0.53 |
| `word_precision` | 0.62 | 0.67 | 0.60 | 0.86 |
| `engagement` | 0.51 | 0.51 | 0.60 | 0.72 |
| `question_quality` | 0.50 | 0.60 | 0.52 | 0.76 |
| `conciseness` | 0.48 | 0.45 | 0.50 | 0.77 |
| `reasoning` | 0.67 | 0.50 | 0.46 | 0.59 |
| `memory` | 0.35 | 0.49 | 0.42 | 0.70 |
| `fluency` | 0.27 | 0.32 | 0.40 | 0.72 |
| `structure` | 0.29 | 0.08 | 0.40 | 0.49 |
| `clarity` | 0.19 | 0.11 | 0.37 | 0.41 |
| `tracking` | 0.24 | 0.45 | 0.27 | 0.58 |
| lapse count | 0.27 | 0.40 | 0.50 | 0.77 |
| talk share | 0.83 | 0.91 | 0.79 | 0.96 |
| speech rate | 0.46 | 0.56 | 0.59 | 0.79 |

- **One Haiku score of one meeting is not reliable.** The scores are in a narrow band: the
  composite has a mean of 4.88 and a standard deviation of 0.43. Two Haiku ratings of the same
  meeting differ by 0.26. The noise is almost as large as the signal.
- **Opus is more stable.** Two Opus ratings agree at 0.77 on the three mean scores and differ
  by 0.16.
- **Means of many meetings are usable** with Haiku. The noise is random, so it decreases in a
  mean.
- **`clarity`, `structure`, and `tracking` are weak in both models.**
- **Haiku gives higher scores than Opus:** 5.05 against 4.44 on the same meetings. Opus finds
  two times more lapses. Scores of different models must not be mixed.
- **The `overall` score is less stable than the mean of the dimensions.**
- **The speech rate from a model is not reliable.** Haiku returned values to 600 words per
  minute. This is a calculation, and a script must do it.

## Result 2: is there a pattern during the day?

Yes, a small one, and only in `thinking`.

Adjusted `thinking` in the blind passes, mean for each group:

| Start hour | Haiku, 4 weeks | n | Opus, 1 week | n |
|---|---|---|---|---|
| 11 to 13 | +0.13 | 28 | +0.17 | 6 |
| 14 to 16 | +0.06 | 54 | +0.06 | 12 |
| 17 to 19 | -0.06 | 67 | -0.05 | 17 |
| 20 to 23 | -0.07 | 35 | -0.11 | 8 |

| Position in the day | Haiku, 4 weeks | n | Opus, 1 week | n |
|---|---|---|---|---|
| Meeting 1 to 3 | +0.15 | 58 | +0.14 | 15 |
| Meeting 4 to 6 | +0.02 | 49 | 0.00 | 12 |
| Meeting 7 to 9 | -0.04 | 40 | -0.08 | 9 |
| Meeting 10 and later | -0.21 | 37 | -0.21 | 7 |

Spearman correlation of adjusted `thinking`, with the permutation p-value:

| Pass | Meetings | With the start hour | With the position in the day |
|---|---|---|---|
| `haiku-blind` | 184 | -0.21 (0.006) | -0.29 (0.001) |
| `opus-blind` | 43 | -0.34 (0.028) | -0.48 (0.001) |
| `haiku-a`, clock visible | 183 | -0.22 (0.003) | -0.35 (below 0.001) |
| `haiku-b`, clock visible | 44 | -0.32 (0.035) | -0.41 (0.009) |
| `opus`, clock visible | 43 | -0.35 (0.022) | -0.32 (0.038) |

- **`thinking` decreases during the day in all five passes.** The size is approximately 0.2 to
  0.4 points from the first meetings to the last meetings.
- **The rater does not cause the pattern.** The blind passes give the same correlation as the
  passes that show the clock.
- **The number of meetings before is a stronger signal than the clock.**
- **By hour of work, the first hours are the best.** With hour 1 at the first meeting of the
  day, the adjusted score is +0.11 to +0.15 in hours 1 to 3 and -0.18 in hour 5. Hours 8 to 10
  are also low, at -0.15 to -0.21, but they have few meetings.
- **`delivery` shows no stable pattern.** Haiku gives no change and Opus gives a small increase.
- **The raw composite shows nothing.** By hour it is 4.84, 4.86, 4.91, 4.91. The context hides
  the pattern, and only the adjusted scores show it.
- **There is no decrease inside a meeting.** The second half is not lower than the first half.
- **Week and weekday show no clear pattern** after the adjustment.

## Limits

- The words of a meeting can show the time, for example "good evening". The blind copy does
  not remove them.
- The adjustment is coarse. The topic and the other person also change with the hour. Late
  meetings can ask for less reasoning from me, and the rater cannot give a high score for
  reasoning that the meeting did not need.
- There is no reference outside the model. A model can agree with another model and be wrong.
- Four weeks and one person. The Opus passes have one week.
- A transcript does not have pauses, tone, or true speech rate.
- The recognition quality is different for Turkish and English.

Thus the pattern is a candidate, not a confirmed result.

## Next steps

1. Collect the "Was I sharp?" tap after meetings as the reference.
2. Calculate speech rate, talk share, pause length, and filler rate in a script.
3. In version 2 of the prompt: remove or replace `clarity`, `structure`, and `tracking`, and
   ask for a quote for each score.
4. Use Opus, or rate each meeting two or three times with Haiku and use the mean.
5. Compare the same recurring meeting at different hours, to separate the hour from the
   content of the meeting.
6. Do the same test on the voice typing data when it is available.

## How to run it again

1. Make a blind copy of each transcript with `blind_transcript.py`. Give each copy a file name
   that does not show the meeting.
2. For each copy, give one agent the prompt and the copy. Keep the result as one JSON line
   with `meeting_id`, `at` (the local start time), and `tag` (the name of the pass).
3. Run `python3 components/conversation-evaluation/analyze.py ratings.jsonl --main <tag>
   --retest <tag> --reference <tag>`.
