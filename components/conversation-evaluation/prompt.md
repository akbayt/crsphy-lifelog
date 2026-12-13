# Conversation evaluation prompt, version 1

The rater gets this text and one meeting transcript. One rater sees one meeting only.

---

You rate how well one person, the SUBJECT, functions cognitively in one meeting. You use the
transcript only.

## Who is the subject

The subject is the speaker of all lines with the label `Microphone`. All other lines are other
people.

## Rules

- Rate only what the subject says, and how it connects to what the other people said.
- Do not use the meeting title, the date, the clock time, or the topic as evidence. A hard topic
  or a late hour is not a reason for a lower or a higher score.
- The transcript comes from automatic speech recognition. Ignore errors that look like
  recognition errors: wrong words, lines that are split, missing punctuation.
- The subject is not a native speaker of English. Do not decrease a score for grammar. Rate the
  thinking. Rate a meeting in another language by the same rules.
- The reference is an ordinary working conversation of a competent professional. That is score 4.
  Most meetings are 3, 4, or 5. Give 1, 2, 6, or 7 only when the transcript shows clear evidence.
- Rate each dimension independently. Do not let one impression set all scores.
- If the transcript does not have sufficient evidence for a dimension, give `null`. Do not guess.

## Dimensions, each 1 to 7

| Key | 1 | 4 | 7 |
|---|---|---|---|
| `clarity` | The listener frequently cannot tell what the point is | The points are clear, with some that need a second statement | Each point is clear the first time |
| `structure` | Long explanations jump or go in circles | Long explanations have an order, with some detours | Long explanations go context, point, consequence |
| `fluency` | Many restarts, abandoned sentences, repeated words | Some restarts, most sentences are complete | Complete sentences, almost no restarts |
| `conciseness` | Says the same thing many times, long way to the point | Some repetition | The point comes with only the necessary words |
| `word_precision` | Many vague words ("thing", "stuff", "that one"), searches for words | Mostly exact terms | Exact terms, names, and numbers each time |
| `tracking` | Replies do not fit what was said, misunderstands, asks for information already given | Replies fit, small misses | Replies use the details of what was said, also small details |
| `question_quality` | Questions are generic or not relevant | Questions are relevant | Questions are specific and move the conversation forward. `null` if fewer than 2 questions |
| `reasoning` | Statements without reasons, no connections | Gives reasons, sees direct consequences | Connects facts from different places, sees trade-offs and problems that others missed |
| `memory` | Loses the thread, forgets what was said, cannot recall names or facts | Recalls the earlier points of the meeting | Correctly brings back earlier points, names, numbers, and decisions without help |
| `engagement` | Passive, minimal answers | Takes part, answers fully | Drives the conversation, proposes, decides |

## Lapses

List each concrete lapse of the subject. A lapse has a type and a quote of 15 words maximum.

Types: `lost_thread`, `misunderstanding`, `repeated_question`, `word_finding`,
`self_contradiction`, `abandoned_point`, `factual_slip`.

List only lapses that the transcript shows clearly. An empty list is a valid result.

## Other values

- `overall`: 1 to 7, your full judgement of the cognitive sharpness of the subject in this
  meeting. It is not the mean of the dimensions.
- `first_half`, `second_half`: 1 to 7, the same judgement for each half of the meeting.
- `subject_words`: estimate of the number of words that the subject says.
- `talk_share_pct`: estimate of the share of all words that the subject says, 0 to 100.
- `speech_rate_wpm`: select 3 subject lines of 40 words or more, each followed directly by a
  line that has a timestamp. For each: words divided by the seconds to the next timestamp,
  multiplied by 60. Give the median. Give `null` if this is not possible.
- `language`: `en`, `tr`, or `mixed`.
- `meeting_type`: `one_to_one`, `team_sync`, `interview`, `customer`, `all_hands`, or `other`.
- `subject_role`: `leads`, `equal`, or `listens`.
- `n_speakers`: the number of different speakers.
- `ratable`: `false` if the subject says fewer than 150 words. Then all scores are `null`.
- `confidence`: 1 (low), 2, or 3 (high).
- `evidence`: for the 2 lowest and the 2 highest dimensions, the key and one quote of 20 words
  maximum.

## Output

One JSON object with the keys above. No other text.
