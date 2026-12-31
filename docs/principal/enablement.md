# Helping other teams

A platform nobody uses is an expensive hobby.

## First month with a new team

| Week | What | Who holds the keyboard |
|---|---|---|
| 1 | 60 minutes: their problem, not our tools | Nobody |
| 1 | The golden path with their own data | They do |
| 2 to 3 | They build alone. Office hour twice a week | They do |
| 4 | Review together: what was hard? Fix the first item in the platform | We do |

## Reviews that teach

- Say **why**, and link the rule. "Use the smaller role, because this account also runs in prod."
- Mark each comment: *must*, *should* or *idea*. Only *must* blocks.
- The same comment three times? Write a check, and stop commenting.

## Architecture review: ten questions

1. Which problem does this solve, and for whom?
2. What happens when it runs twice?
3. What happens when it stops for a day? Who notices, and how?
4. How do we undo it?
5. Which identity does it use, and what is the most it could destroy?
6. Is there personal data in it? Where does it stop?
7. What does it cost at rest, at normal load and at ten times normal load?
8. Who gets the call at night, and with which playbook?
9. What did you decide against, and why?
10. How do we switch it off one day?

## A hard conversation, prepared

A team wants Owner on the project "only for this week".

- **Ask:** "What are you trying to do that you cannot do today?" It is usually one missing permission.
- **Offer:** that permission, on that resource, today.
- **Explain:** "With Owner, one wrong command can delete the data of four other teams."
- **Write down** what was missing. It belongs in the platform.
