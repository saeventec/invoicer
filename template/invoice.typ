// Invoice template: A4, 20 mm margins, content flows top to bottom.
//
// Compiled with the data folder as root, so all paths below are inside it.
// Inputs (passed with --input):
//   invoice  invoice file name inside invoices/, without ".json"
//   title    PDF title (the output file name)

#import "@preview/cades:0.3.1": qr-code

// ---------- Data ----------

#let profile = json("/profile.json")
#let invoice = json("/invoices/" + sys.inputs.invoice + ".json")
#let client = profile.clients.at(invoice.client)

// "payment": "usdc" uses a profile method as is.
// "payment": { "method": "usdc", "address": "..." } overrides some of its fields.
#let payment = if type(invoice.payment) == str {
  profile.payments.at(invoice.payment)
} else {
  profile.payments.at(invoice.payment.at("method", default: ""), default: (:)) + invoice.payment
}

#let parse-date(s) = {
  let (y, m, d) = s.split("-").map(int)
  datetime(year: y, month: m, day: d)
}

// Default due date: the second Friday after the invoice date.
#let second-friday-after(date) = date + duration(days: calc.rem(11 - date.weekday(), 7) + 8)

#let period = parse-date(invoice.period + "-01")
#let issued = parse-date(invoice.issueDate)
#let due = if "dueDate" in invoice { parse-date(invoice.dueDate) } else { second-friday-after(issued) }

// 2756 -> "€2,756"
#let money(value) = {
  let digits = str(value)
  let out = ""
  for (i, digit) in digits.clusters().enumerate() {
    if i > 0 and calc.rem(digits.len() - i, 3) == 0 { out += "," }
    out += digit
  }
  profile.currency + out
}

// Hourly item: hours × rate.
#let hourly(item) = {
  let rate = item.at("rate", default: profile.rate)
  (title: item.title, quantity: str(item.hours) + "h", rate: money(rate) + "/h",
   amount: int(calc.round(item.hours * rate)))
}

// Fee item: a percentage of all hourly items (fees never apply to other fees).
#let base = invoice.items.filter(item => "hours" in item).map(item => hourly(item).amount).sum(default: 0)
#let fee(item) = (title: item.title, quantity: "", rate: str(item.percent) + "%",
  amount: int(calc.round(base * item.percent / 100)))

#let rows = invoice.items.map(item => if "percent" in item { fee(item) } else { hourly(item) })
#let total = rows.map(row => row.amount).sum()

// "qr": "file.png" uses an image from the data folder, "qr": true generates one from the address.
#let qr = {
  let source = payment.at("qr", default: none)
  if type(source) == str { image("/" + source, width: 30mm) }
  else if source == true { qr-code(payment.address, width: 30mm) }
}

// ---------- Style ----------

#let accent = rgb("#3E5470")   // from the logo
#let ink = rgb("#111111")
#let muted = rgb("#5F6672")
#let hairline = rgb("#E3E5E8")
#let panel = rgb("#F3F4F6")
#let gutter = 8mm
#let card-inset = 16pt

// The right-hand column (invoice details, "Billed to", second payment column) starts
// at the same place everywhere. It fits two dates side by side: the longest,
// "30 September 2026", is about 38.5 mm wide.
#let side = 88mm
#let two-columns = (1fr, side - card-inset)   // inside a card

#set document(title: sys.inputs.at("title", default: "Invoice"), author: profile.sender.name)
#set page(paper: "a4", margin: 20mm)
// No ligatures or hyphenation, so copied text is exactly the original text.
#set text(font: "Montserrat", size: 10.5pt, fill: ink, number-width: "tabular", ligatures: false, hyphenate: false)
#set par(leading: 0.75em)
#show strong: set text(weight: "extrabold")

#let label(body) = text(size: 8pt, fill: muted, tracking: 0.06em, upper(body))
#let field(name, body) = stack(spacing: 8pt, label(name), body)
#let card(body) = block(width: 100%, fill: panel, radius: 4pt, inset: card-inset, body)
#let party(p) = [*#p.name* \ #p.address \ #p.email]
#let date(d) = d.display("[day padding:none] [month repr:long] [year]")
#let pad(n, width) = "0" * (width - str(n).len()) + str(n)

// ---------- Layout ----------

// Header: logo and invoice details. The details line up with "Billed to" below.
#grid(
  columns: (1fr, side),
  align: horizon,
  box(width: 28mm, height: 28mm, radius: 5pt, clip: true, image("/" + profile.logo, width: 100%, height: 100%)),
  grid(
    columns: (1fr, 1fr),
    column-gutter: 6mm,
    row-gutter: 14pt,
    field("Period", strong(period.display("[month repr:long] [year]"))),
    field("Invoice no.", pad(invoice.number, 6)),
    field("Invoice date", date(issued)),
    field("Due date", date(due)),
  ),
)

#v(10mm)

// Sender and client
#card(grid(
  columns: two-columns,
  column-gutter: gutter,
  field("From", party(profile.sender)),
  field("Billed to", party(client)),
))

#v(10mm)

// Items and total. Fixed column widths, so nothing moves between invoices.
#table(
  columns: (1fr, 28mm, 28mm, 32mm),
  inset: (x: 0pt, y: 10pt),
  align: (left, right, right, right),
  stroke: (_, y) => if y == 0 { (bottom: 1pt + ink) } else if y <= rows.len() { (bottom: 0.75pt + hairline) },
  table.header(label("Item"), label("Quantity"), label("Rate"), label("Amount")),
  ..rows.map(row => (row.title, row.quantity, row.rate, money(row.amount))).flatten(),
  [], [],
  table.cell(inset: (top: 16pt), align: right + horizon, label("Total")),
  table.cell(inset: (top: 16pt), text(size: 16pt, weight: "extrabold", fill: accent, money(total))),
)

#v(10mm)

// Payment: one column next to a QR code, two columns otherwise.
// Long values (address, IBAN) always get a full row, so they never overflow.
#let columns = if qr == none { two-columns } else { (1fr,) }
#let wide(name, value) = grid.cell(x: 0, colspan: columns.len(), field(name, value))

#let payment-fields = if payment.type == "crypto" {
  (field("Method", payment.currency + " (" + payment.network + ")"),
   wide("Wallet address", payment.address))
} else if payment.type == "bank" {
  (field("Method", "Bank transfer"),
   field("Account holder", payment.accountHolder),
   field("Bank", payment.bankName),
   field("BIC", payment.bic),
   wide("IBAN", payment.iban))
} else if payment.type == "paypal" {
  (field("Method", "PayPal"),
   field("PayPal email", payment.email))
} else {
  panic("Unknown payment type: " + payment.type)
}

#let fields = grid(
  columns: columns,
  column-gutter: gutter,
  row-gutter: 14pt,
  ..payment-fields,
)
#card[
  #text(size: 11pt, weight: "extrabold")[Payment details]
  #v(12pt)
  #if qr == none { fields } else {
    grid(columns: (1fr, auto), column-gutter: gutter, align: horizon, fields, qr)
  }
]
