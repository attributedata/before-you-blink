# How the study works, and how to repeat it

Before you blink is a voluntary online game with an optional study attached. This page holds everything needed to run it again: the task, the instructions, the rules for including data, the hypotheses and the analysis. It was written on 25 December 2026, before any group result was looked at. Git keeps every later change, with its date.

It is for a company article by Attribute Data. It is not academic research and has not been reviewed by an ethics board. It is not a competition: nobody is ranked, and no prizes depend on a time.

## Questions

1. Which kinds of task slow people down?
2. Does that differ by age, gender, work, exercise, gaming or sleep?

## The task

Ten rounds in a random order, one after another, about 20 seconds in all. The exact pictures, timing and scoring are in [`index.html`](../index.html), in the block named `G`. The game's version is stored with every run. It goes up whenever instructions, pictures, timing or scoring change.

| Round | On screen | What the player does | What is recorded |
| --- | --- | --- | --- |
| Toast | Grab the toast | Tap when it pops, after a random wait | Time from pop to tap |
| Mozzie | Swat the mozzie | Tap it when it appears at a random spot | Time from appearing to tap |
| Green light | Go on green | Tap on green, after amber | Time from green to tap |
| Red button | Don't touch it | Nothing, for about two and a half seconds | Held or touched |
| Kopi | Stop at the line | Tap when the cup is filled to the line | How far off, early or late |
| Bus | Stop it in the box | Tap when the bus reaches the box | How far off, early or late |
| Odd duck | Odd duck out | Tap the one facing the other way, out of six | Time from picture to tap |
| Cat or duck | Tap not the cat, or Tap the duck | Tap the duck. The wording is chosen at random | Time from picture to tap |
| Bubbles | Pop all three | Tap three bubbles | Time to the third |
| Durian | Tap the cheaper one | Tap the lower of two prices, $1 to $9 apart at random | Time from picture to tap |

A wrong tap, an early tap or no tap is a miss, stored as 1,000. A reaction under 100 ms on Toast, Mozzie or Green light counts as a false start and is also a miss.

## Instructions every player sees before starting

> Ten tiny games in about 20 seconds. It's not a competition. It's a look at how people react.
>
> - Hold your phone the way you usually do, somewhere quiet, and use the same finger all the way.
> - Read the words at the top, then tap as soon as you can.
> - Some rounds make you wait. Tapping too early counts as a miss.
> - Missed one? Carry on. The next round starts by itself.

There is no practice round.

## Who takes part

Anyone who plays can join after a run. Under 13, a parent or guardian has to agree. Joining needs a consent tick. All questions are optional: age group, gender, main type of work, weekly exercise, how often they play video games, whether they had played before on another device, and last night's sleep. Sleep is asked again once a day.

## Which runs count

- Main results use a player's **first attempt**, from people who said they had **not played before** on another device.
- Runs from the latest major version only. Runs before version 1.0 are left out.
- Missed rounds are left out of times, and reported as a share for the red button.
- Results for people are shown separately for touch and mouse.
- A group with fewer than ten people is held back.
- Nothing else is removed. There is no trimming of slow times.

## Hypotheses

| | Hypothesis | How it is checked |
| --- | --- | --- |
| H1 | Mozzie is slower than Toast | Same player, difference |
| H2 | Green light is slower than Toast | Same player, difference |
| H3 | Kopi error is smaller than reaction time | Same player, difference |
| H4 | People accurate on Kopi are accurate on Bus | Correlation |
| H5 | "Tap not the cat" is slower than "Tap the duck" | Two groups at random, difference |
| H6 | Durian is slower when prices are closer | Correlation with the price gap |
| H7 | Choice rounds slow with age through adulthood, while simple reaction changes little until about 50 | Age groups |
| H8 | Children get faster from Under 10 to 13 to 17 | Age groups |
| H9 | Younger players touch the red button more often than adults | Age groups, share |
| H10 | Under 5 hours of sleep is slower than 7 to 8 | Sleep groups |
| H11 | Total time drops most between runs 1 and 2 | Same player, difference |

Gender, work, exercise, gaming, and touch against mouse on Bubbles are exploratory. No direction is predicted.

## Analysis

[`analyse.py`](analyse.py) does all of it, with plain Python and nothing to install. Results are medians with 95% bootstrap intervals (2,000 draws, fixed seed). An interval that includes zero is reported as no clear difference. With this many comparisons, some will look real by chance, so any surprise needs checking with new players before it is called a finding.

    python3 analyse.py --check       # finds known effects in made-up data
    python3 analyse.py runs.csv      # runs on an export

To make the export, run `select * from private.blink_study_data order by played_on, person, attempt;` in Supabase and download it as CSV.

Aim for at least 64 people in each group being compared, which is enough to detect a medium difference. Detecting a small one takes about 394.

## Columns in the export

| Column | Meaning |
| --- | --- |
| person | Random code for one player. Not linked to a name |
| version, attempt | Game version, and which run this was for that player on that device |
| played_before | Said they had played on another device before joining |
| age, gender, work, active, games | Their answers. Blank means skipped |
| sleep | Last night's sleep, for that day's runs |
| input, hz | Touch, mouse, pen or keyboard, and how many times a second the screen redraws |
| cat_wording | `not` for "Tap not the cat", `do` for "Tap the duck" |
| price_gap | Dollars between the two durians |
| reaction | Average of Toast, Mozzie and Green light, hits only |
| toast to durian | Each round in ms. 1000 is a miss. For button, 0 is held and 1000 is touched |
| total_ms, round_order, played_on | Sum of the ten rounds, the order they came in, and the date |

## Repeating it

1. Copy this repository at the version you want to repeat. Version 1.0 is commit [`662631d`](https://github.com/attributedata/before-you-blink/tree/662631d), live from 25 December 2026.
2. Set up your own Supabase project with the files in `db/` that start "Before you blink", and change `API` and `KEY` in `index.html`. The tables use a `private` schema and three helpers from Hold the light's setup: `private.hash_token`, `private.blocked_words` and the `net` and `cron` extensions.
3. Collect new players, export, and run `analyse.py`.

Individual rows are not published, because players agreed to group results only.

## Limits

People choose to take part, answer for themselves and use their own devices. Touchscreens can add 50 to 200 ms of delay, so differences between groups are weaker evidence than differences within one player. One try at each round says little about any one person. Nothing here measures health, ability or attention, or shows what causes a difference.
