# Invoicer

Generate invoice PDFs from JSON files with [Typst](https://typst.app).

## Setup

1. Install [mise](https://mise.jdx.dev) and run `mise install`.
2. Copy `example/` to `private/` and fill in your own data.

`private/` is ignored by git.

To keep your data somewhere else (for example Google Drive), copy `.env.example` to `.env` and set `INVOICER_DATA`.

## Usage

```sh
mise run new     # create next month's invoice in the data folder
mise run build   # build the latest invoice into <data folder>/output/
```

Build a specific invoice by name, or by file path:

```sh
mise run build 2026-06
mise run build example/invoices/2026-01.json
```

## Data

- `profile.json`: your details, clients, payment methods and default rate.
- `invoices/*.json`: one file per invoice. `client` and `payment` pick one from the profile.

Items:

- `{ "title": "Design", "hours": 10 }`: hours × rate. Add `"rate"` to override the default.
- `{ "title": "Service fee", "percent": 5 }`: a percentage of all hourly items. Fees never apply to other fees.

Payment methods (`type`):

- `crypto`: `currency`, `network`, `address`
- `bank`: `accountHolder`, `iban`, `bic`, `bankName`
- `paypal`: `email`

Add `"qr": "qr.png"` to show a QR code image, or `"qr": true` to generate one from `address`.

To change payment details for one invoice, override fields in the invoice:

```json
"payment": { "method": "usdc", "address": "0x…", "qr": "qr/000007.png" }
```

Optional invoice fields:

- `revision`: `2` or higher adds `-V2` to the file name.
- `dueDate`: defaults to the second Friday after `issueDate`.

Amounts are rounded to whole numbers.

## Font

[Montserrat](https://fonts.google.com/specimen/Montserrat) (SIL Open Font License).
