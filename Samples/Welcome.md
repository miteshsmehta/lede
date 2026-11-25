# Welcome to Lede

![Lede](images/lede-mark.svg)

Lede is a quiet place to read and write Markdown.[^quiet] Typography and color do the work, so the words come first.

## Why another Markdown app?

Most Markdown apps treat rendering as an afterthought. Lede treats it as the *whole point*: a comfortable line length, a warm serif for reading, and **clear, confident headings** that make structure obvious at a glance.

> The whole is greater than the sum of its parts. Good typography is invisible until it is missing.

### What works today

- Open and save `.md` files
- Editor, split and preview modes
- The **Paper** theme, in light and dark
- [Links](https://example.com) open in your browser

### Coming next

1. Syntax highlighting for code blocks
2. Math and diagrams
3. An outline sidebar and scroll sync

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

| Feature        | Status      | Milestone |
| -------------- | ----------- | --------- |
| Paper theme    | In progress | MVP       |
| Scroll sync    | Planned     | v1        |
| Quick Look     | Planned     | v1        |

---

##### Fine print

Inline `code`, ~~strikethrough~~, and task lists:

- [x] Pick a name
- [ ] Ship the MVP

[^quiet]: No toolbars shouting at you, no sidebars you did not ask for.
