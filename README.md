# Before you blink

Ten tiny games in about 20 seconds, and a small open study on how people react. Not a competition.

Play: https://attributedata.github.io/before-you-blink/

- One page, no build step. Open `index.html` to run it.
- Add `#beat-3200` to the link to set a time to beat.
- Each game is one entry in `G` in `index.html`: an instruction, a colour, a drawing, and what happens on each frame and tap.
- No analytics and no third-party scripts. The only outside connection is to Supabase, for the tally board and the two forms.
- `db/` holds the tables and functions. `supabase/functions/blink-enquiry` emails the team about each enquiry and thanks the person. Recipients are kept in the database, not here.
- The optional study keeps answers in bands, apart from names. For analysis: `select * from private.blink_study_data;`. Compare first attempts, and split by `input` and `hz`, because devices add their own delay.
- People in the study get a dashboard after a run and from the start screen. `blink_dashboard` builds it and holds back any group result until ten people are behind it.
- `gender` counts stay hidden below ten, unlike the other groups.
- Half of all runs say "Tap not the cat" and half say "Tap the duck" (`cat_wording`), chosen at random. `price_gap` holds the durian gap.
- People in the study are asked about last night's sleep once a day.
- The study's method, data columns and analysis script are in `study/`. Raise `VERSION` in `index.html` whenever instructions, pictures, timing or scoring change.
- Several people can share a device: "Someone else playing?" on the start screen gives each player their own passes.
- Under 13, the study needs a parent or guardian's tick, and the database checks for it.
- The board adds up each total itself from the ten rounds, so a bare made-up total is refused. Someone determined could still fake ten believable rounds; hide those with `update private.blink_scores set hidden = true where name = 'Exact Name';`.
- Fonts: Bowlby One and Figtree, SIL Open Font License (see `FONT-LICENSES.txt`).
