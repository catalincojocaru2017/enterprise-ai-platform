# The golden path: from idea to product in a day

For a team that has data and wants others to use it. The platform team is not needed for any step, except the review.

## 1. Create the two files

```bash
python3 -m platformctl contract new orders-daily --domain sales --owner sales-data@example.com
```

You get a contract and a SQL file that already pass every check.

## 2. Write down the promise

Edit `data-products/orders-daily.yaml`: what one row is, which columns, how fresh. Write for a person who does not know your team.

## 3. Write the SQL

Edit the file in `data/dataform/definitions/products/`. Read from staging, never from raw.

```bash
python3 -m platformctl contract check
mkdir -p out && npx @dataform/cli@3.4.0 compile data/dataform --json > out/dataform.json
```

## 4. Open a pull request

CI checks the contract, the SQL and the plan. A reviewer from your domain checks the meaning, somebody from the platform team checks the access list.

## 5. Publish

After the first run has built the tables, add the product to `published_products`. It appears in the catalog with its quality results.

## What you can count on

| You do | The platform does |
|---|---|
| Name an owner, keep the promise | Dataset, permissions, quality scan, catalog entry |
| Announce a breaking change | Blocks one without a new major version |
| Answer consumers | Tells you first when a rule fails |

## You do not fit on the path?

Fine. Open an RFC. Two teams with the same need, and we extend the path.
