# Platform vision and roadmap

**One sentence.** A product team can ship a governed data product or a model endpoint in one day, without a ticket to the platform team.

## Who we build for

| User | Wants | Today | With the platform |
|---|---|---|---|
| Data team | Publish a table others trust | Weeks of tickets | One contract file and one SQL file |
| Application team | A model behind an API | Own GPU, own risk | One small YAML file |
| Security | Know who can read what | Spreadsheets | Git history and a catalog |
| Finance | Know what it costs | One big bill | Labels per team and layer |

## What we say no to

- A portal, before the files behind it work well.
- A second way to do the same thing, unless the first one is switched off.
- Exceptions without an end date.

## Roadmap

| Step | Result | Done when |
|---|---|---|
| 1 Foundation | No keys, changes only through pull requests | A new environment takes less than a day |
| 2 First product | One team in production | That team asks for a second one |
| 3 Paved road | `platformctl contract new` and templates | A team does it without us in the room |
| 4 Scale | A project per domain, cost shown per team | The platform team does not grow with the number of products |

## How we know it works

| Measure | Why this one |
|---|---|
| Days from idea to first product in production | The promise itself |
| Share of changes that needed help from us | Self-service, or not |
| Change failure rate, time to restore | Speed must not cost stability |
| Products whose contract was kept, per month | Trust |
| Cost per million tokens and per product | Money, in units people understand |

Do not measure the number of modules or dashboards. They are cost, not value.
