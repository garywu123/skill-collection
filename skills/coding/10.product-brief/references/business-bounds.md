# Business Bounds

Business bounds decide how much machinery later code needs. Without a recorded
tolerance, an implementer may build 1e-10 arithmetic where a cent or a
centimetre serves the product; without a recorded maximum, every count becomes
unbounded. Precision, range and exactness are business decisions, so ask them
here, in user terms, before anything is designed.

## Procedure

1. Walk each confirmed core flow. List the quantities it computes or shows
   (money, time, position, counts, measurements), the inputs it admits (files,
   messages, user entries, device readings), the data it stores, and who or
   what reads each output. For each quantity, list separately:
   - where it is entered, stored, shown, and acted on, since each place may
     need its own precision (a price typed to 4 decimals, shown to 2);
   - a derived value that people act on in whole units (packs to buy,
     minutes to book): is it rounded, and which way;
   - a setting that changes it (decimal places, units): the setting's range;
   - a time: may it lie in the past, the future, or both.
   For each program that sends or reads data (API client, add-on, import,
   export), list what it sends and what it relies on reading.
2. For each item, pick the categories below whose answer would change design
   or acceptance. Skip a category that would change nothing for this product.
3. Ask in rounds of up to five related questions, most decisive first:
   consumers, exactness and tolerance, input range, trust boundary, then
   scale.
4. For each question give its plain meaning, one concrete scenario from this
   product showing what the answer changes, and exactly one recommended answer
   with the reason. A list of options without a recommendation is not a
   question the user can approve.
5. Record only the user's answer. "Unknown" is valid and stays an open
   question; a recommendation the user did not accept is not a bound.
6. Before writing, check coverage: every category picked in step 2 has been
   asked, answered earlier in the conversation, or named as skipped with the
   reason. If any remains, ask another round; the five-question limit sizes a
   round, not the interview.

## Categories

The examples come from different products; build the scenario from the
product at hand.

| Category | Ask | Example scenario |
|---|---|---|
| Consumers | Who or what reads each output today, and which work is scheduled. Name every future caller the user mentioned or the domain suggests (plugin, partner API, reporting, mobile app) and ask whether it is scheduled; an unscheduled caller is not a consumer. | An invoicing tool: "Accounting export was mentioned. Is it scheduled? If not, the stored format serves this App only." |
| Fidelity | What the product must reproduce and what it may approximate. | A logistics simulator: plausible travel time per route, or real traffic and vehicle dynamics? |
| Exact versus close enough | Which values must be exact (identity, order, counts, money, authorisation), and the tolerance, with unit, for each close-enough quantity. | A clinic scheduler: appointment slots exact to the minute; a travel-time estimate within ±5 min is fine. |
| Input range | The realistic range of each admitted quantity: size, length, magnitude, unit, precision. A finite or positive check in existing code is not a range. | A sensor dashboard: temperatures from −40 to 125 °C at 0.1 °C; a file of 2 GB, or 20 MB at most? |
| Trust boundary | Where abnormal input is rejected, and whether inner code may trust admitted values. Ask separately for each program that writes data: a client may send what the UI never would. | A CSV price import: reject a row with a negative price at import naming the row, or guard every calculation? |
| Scale | Counts, sizes and durations, and whether each is a maximum to admit or a minimum to support. | A shop catalogue of 50,000 products: reject the 50,001st, or only measure performance there? |
| Failure consequence | What a wrong or partial result costs, and whether a manual retry is acceptable. | One bank feed times out: show a smaller balance, or fail the report? |
| Persistence and compatibility | What must survive a crash; what happens to an older or incompatible file; after an upgrade, whether a changed setting or default keeps the old behaviour; for each program consumer, which output changes are allowed and when (any release, or only a major one). | A project saved by an earlier version: migrate it, or refuse it with a clear message? |
| Operation | Continuous run time, concurrent users, and who changes which setting, when. | Must a nightly job finish within 2 hours? Does a config change apply live or after restart? |

Typical recommendations: design for current and scheduled consumers only;
take a tolerance from what users can see or act on; take an input range from
the real data the user names, with headroom stated; treat a stated count as a
maximum to admit unless the user names it a performance target; validate once
where input enters; refuse incompatible stored data unless a user needs it.

## Recording

Write each answered bound as subject, condition, value or rule, and source.
List exact rules apart from tolerances. A bound states the product's need, not
an algorithm: "displayed amount exact to the cent" or "visible position within
±0.01 m" does not prescribe the internal arithmetic or its guards.
