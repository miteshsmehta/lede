# Welcome to Lede

![Lede](images/lede-mark.svg)

Lede is a quiet place to read and write Markdown.[^quiet] Typography and color do the work, so the words come first.

## Made for reading

Lede gives Markdown a comfortable line length, a warm serif for reading, and **clear, confident headings** that make structure obvious at a glance.

> The whole is greater than the sum of its parts. Good typography is invisible until it is missing.

### What you can do

- Read with the editor, the preview, or both side by side
- Follow along in the contents panel as you scroll
- Pick a typeface and Light, Sepia or Dark from the **Aa** button
- Export to PDF or HTML, or print

### Try it

1. Press ⌘B or ⌘I in the editor to format a word
2. Hover the diagram below and expand it
3. Press ⌘F in the preview to find any part of a word

## A little code

```swift
// Render Markdown to HTML
let renderer = HTMLRenderer()
let html = renderer.render("# Hello, Lede")
print(html.count, "characters")
```

## A diagram

```mermaid
flowchart LR
    A[Write Markdown] --> B{Preview}
    B -->|Looks good| C[Share]
    B -->|Needs work| A
```

## A simple table

| Typeface | Headings          | Body           |
| -------- | ----------------- | -------------- |
| Paper    | Outfit            | Alegreya       |
| Folio    | Manrope           | Literata       |
| Ledger   | Plus Jakarta Sans | Source Serif 4 |

---

##### Fine print

Inline `code`, ~~strikethrough~~, and task lists:

- [x] Pick a name
- [x] Ship the first release
- [ ] Pick a favourite typeface

[^quiet]: Just the page, with the tools there when you want them.
