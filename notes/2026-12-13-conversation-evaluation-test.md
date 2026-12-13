---
title: First test of the conversation evaluation on four weeks of meetings
brief: >-
  A test of section 6.1. One rater agent for each meeting scored my part of the transcript on
  10 dimensions. Haiku rated 189 meetings, and a second Haiku pass and an Opus pass rated one
  week again. A single score is noisy. The mean of the "thinking" dimensions is usable, and it
  decreases during the day in all three passes.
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
| Analysis | [`components/conversation-evaluation/analyze.py`](../components/conversation-evaluation/analyze.py) |

The rating passes:

| Pass | Model | Meetings | Purpose |
|---|---|---|---|
| `haiku-a` | Claude Haiku 5.5 | all 189 | The main data |
| `haiku-b` | Claude Haiku 5.5 | the 45 of the last week | The same model a second time |
| `opus` | Claude Opus 5.5 | the 45 of the last week | A stronger model as the reference |

## How

- One agent rated one meeting. An agent did not see other meetings or other ratings.
- The agents did not know the hypothesis. The prompt tells them not to use the title, the date,
  or the clock time.
- Each agent read the prompt file, fetched one transcript with timestamps, and returned one
  JSON object. A schema checked the object.
- All agents completed. No rating was lost.
- The ratings and the per-meeting scores are personal data. They are not in the repository.

The analysis uses three scores:

- `composite`: the mean of the 10 dimensions.
- `thinking`: the mean of `tracking`, `question_quality`, `reasoning`, `memory`, `engagement`.
- `delivery`: the mean of `clarity`, `structure`, `fluency`, `conciseness`, `word_precision`.

An adjusted score is the score minus the mean of its context: the same meeting type and the
same language. This is necessary because the context changes the score more than the hour does.
Team meetings score 5.11 and one-to-one meetings 4.78. English scores 5.05 and Turkish 4.74.
One-to-one meetings in Turkish are early in the day, and interviews in English are late.

## Result 1: can Haiku generate the data reliably?

Partly. The scale is 1 to 7. Spearman correlation on the 43 meetings of the last week:

| Value | Haiku against Haiku | Haiku against Opus |
|---|---|---|
| `composite` | 0.64 | 0.58 |
| `thinking` | 0.61 | 0.66 |
| `delivery` | 0.49 | 0.48 |
| `overall` | 0.66 | 0.45 |
| `reasoning` | 0.67 | 0.50 |
| `word_precision` | 0.62 | 0.67 |
| `question_quality` | 0.50 | 0.60 |
| `engagement` | 0.51 | 0.51 |
| `conciseness` | 0.48 | 0.45 |
| `memory` | 0.35 | 0.49 |
| `fluency` | 0.27 | 0.32 |
| `structure` | 0.29 | 0.08 |
| `tracking` | 0.24 | 0.45 |
| `clarity` | 0.19 | 0.11 |
| lapse count | 0.27 | 0.40 |
| talk share | 0.83 | 0.91 |
| speech rate | 0.46 | 0.56 |

- **One score of one meeting is not reliable.** The scores are in a narrow band: the composite
  has a mean of 4.95 and a standard deviation of 0.40. Two passes on the same meeting differ by
  0.26. The noise is almost as large as the signal.
- **Means of many meetings are usable.** The noise is random, so it decreases in a mean.
- **`thinking` is the best score.** It agrees between Haiku and Opus at 0.66.
- **`clarity`, `structure`, `fluency`, and `tracking` are not usable from Haiku.**
- **Haiku gives higher scores than Opus:** 5.05 against 4.44. Opus finds two times more lapses.
  Scores of different models must not be mixed.
- **The lapse count is not reliable.** Longer meetings and Turkish meetings get more lapses.
- **The speech rate from a model is not reliable.** Haiku returned values to 600 words per
  minute. This is a calculation, and a script must do it.
- **The context labels are stable.** Language agrees in 41 of 43, meeting type in 36 of 43.

## Result 2: is there a pattern during the day?

Yes, a small one, and only in `thinking`.

Adjusted `thinking`, mean for each group:

| Start hour | Haiku, 4 weeks | n | Opus, 1 week | n |
|---|---|---|---|---|
| 11 to 13 | +0.10 | 28 | +0.22 | 6 |
| 14 to 16 | +0.08 | 54 | +0.07 | 12 |
| 17 to 19 | -0.05 | 66 | -0.04 | 17 |
| 20 to 23 | -0.11 | 35 | -0.17 | 8 |

| Position in the day | Haiku, 4 weeks | n | Opus, 1 week | n |
|---|---|---|---|---|
| Meeting 1 to 3 | +0.18 | 58 | +0.15 | 15 |
| Meeting 4 to 6 | -0.02 | 49 | -0.07 | 12 |
| Meeting 7 to 9 | -0.07 | 40 | +0.02 | 9 |
| Meeting 10 and later | -0.19 | 36 | -0.21 | 7 |

Spearman correlation of adjusted `thinking`, with the permutation p-value:

| Pass | With the start hour | With the position in the day |
|---|---|---|
| `haiku-a`, 183 meetings | -0.22 (0.003) | -0.35 (below 0.001) |
| `haiku-b`, 44 meetings | -0.32 (0.035) | -0.41 (0.009) |
| `opus`, 43 meetings | -0.35 (0.022) | -0.32 (0.038) |

The correlation stays when each day is compared only with itself: -0.30 to -0.42 for the hour.

- **`thinking` decreases during the day in all three passes.** The size is approximately 0.2 to
  0.4 points from the first meetings to the last meetings.
- **The number of meetings before is a stronger signal than the clock.** In the large pass,
  the position in the day gives -0.35 and the hour gives -0.22.
- **`delivery` shows no stable pattern.** Haiku gives a small decrease and Opus gives an
  increase.
- **The raw composite shows nothing.** By hour it is 4.95, 4.92, 4.97, 4.95. The context hides
  the pattern, and only the adjusted scores show it.
- **There is no decrease inside a meeting.** The second half is not lower than the first half.
- **Week and weekday show no clear pattern** after the adjustment.

## Limits

- The raters saw the clock times in the transcript. The instruction not to use them is not a
  guarantee. A rater that expects tired speech at night can cause this pattern.
- The adjustment is coarse. The topic and the other person also change with the hour.
- There is no reference outside the model. A model can agree with another model and be wrong.
- Four weeks and one person. The reference pass has one week.
- A transcript does not have pauses, tone, or true speech rate.
- The recognition quality is different for Turkish and English.

Thus the pattern is a candidate, not a confirmed result.

## Next steps

1. Remove the clock times and the title before the rating. Give the rater relative times only.
   Then run the same meetings again. If the pattern stays, the rater did not cause it.
2. Calculate speech rate, talk share, pause length, and filler rate in a script.
3. Collect the "Was I sharp?" tap after meetings as the reference.
4. In version 2 of the prompt: remove or replace `clarity`, `structure`, `fluency`, and
   `tracking`, give the lapses a rule that does not depend on the meeting length, and ask for a
   quote for each score.
5. Rate each meeting two or three times and use the mean.
6. Do the same test on the voice typing data when it is available.

## How to run it again

1. For each meeting, give one agent the prompt and one transcript. Keep the result as one JSON
   line with `meeting_id`, `at`, and `tag`.
2. Run `python3 components/conversation-evaluation/analyze.py ratings.jsonl --main <tag>
   --retest <tag> --reference <tag>`.
