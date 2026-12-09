# Course website template

A minimal [Quarto](https://quarto.org) website for a single college course.
Uses the `cosmo` Bootswatch theme, a left sidebar (we were inspired by
Scribble and ReadTheDocs), and deploys to GitHub Pages via GitHub Actions.

Live demo: <https://cu-cs-courses.site/course-template/>

## Using this template

1. Click **Use this template → Create a new repository** on GitHub.
2. Clone your new repo.
3. Edit the parameters listed [below](#parameters-to-edit).
4. Push to `main`. The included workflow renders and publishes to Pages
   automatically. In your new repo, go to **Settings → Pages** and set
   **Source** to *GitHub Actions* (once).

## Design

```
.
├── index.qmd            # ── content ─────────────────────
│                        #    course info + the next assignment due
├── syllabus.qmd
├── syllabus/            #    page fragments pulled in with {{< include >}}
│   └── university-policies.md
├── schedule.qmd
├── assignments.qmd      #    the assignment table, exams, final project
├── resources.qmd
├── assignments.yml      #    every assignment, in the order shown
├── assignments/         #    the ones whose text lives on the site
│   ├── a1-setup.qmd
│   ├── a2-control-flow.qmd
│   ├── a3-higher-order.qmd
│   └── a5-trees.qmd     #    draft: true — written, not yet released
├── _quarto.yml          # ── config (must stay at root) ──
├── README.md
├── CLAUDE.md            #    same workflow, for coding agents
├── Makefile             #    render / check / preview, used by CI too
├── shell.nix
├── .gitignore
├── .github/workflows/   # publish.yml, link-check.yml
└── config/              # ── ancillary config ────────────
    ├── styles.css       #    referenced from _quarto.yml
    ├── breakpoints.scss #    the sidebar's 1200px, referenced from _quarto.yml
    ├── assignment-listing.ejs  # the table, referenced from assignments.qmd
    ├── next-due.ejs     #    the home page block, referenced from index.qmd
    ├── meetings.lua     #    {{< meetings >}}, referenced from _quarto.yml
    ├── cu-circle-maroon.png  # brand mark, referenced from _quarto.yml
    ├── nixpkgs.nix      #    the pin, referenced from shell.nix and NIX_PATH
    └── lychee.toml      #    referenced from link-check.yml
```

Choices worth knowing:

- **Content lives at the root; ancillary config in `config/`.** The files at
  the root that aren't `.qmd` are `assignments.yml` — content in its own
  right — and the ones various tools *require* there (Quarto's
  `_quarto.yml`, GitHub's `README.md` and `.github/`, Nix's `shell.nix`).
  Everything that *could* move is in `config/`, so scanning the root shows
  content first and required-at-root config second. New config goes there by
  default; a root file needs a reason of the form "tool X only looks here".
  `shell.nix` has one and stays, but the nixpkgs pin it reads does not, so
  that lives in `config/nixpkgs.nix`.
- **Assignments come from `assignments.yml`.** One file lists every
  assignment, and both the table on the Assignments page and the "next due"
  block on the home page are Quarto
  [listings](https://quarto.org/docs/websites/website-listings.html) reading
  it. An entry carries `published`, `due`, an optional `updated`, and a
  `path:` to the text — either a page in `assignments/` or a handout URL:

      - path: assignments/a1-setup.qmd
        published: "2026-09-01"
        due: "2026-09-10"

      - title: "A4 — Recursion"
        path: "https://example.edu/cs101/a4-recursion.pdf"
        published: "2026-09-22"
        due: "2026-10-01"
        description: |
          Write recursive solutions to five small problems.

  When `path` names a local `.qmd`, Quarto merges that file's front matter
  *underneath* the entry, so the page supplies its own `title` and
  `description` and there is no second copy to keep in step. That is the
  point of the arrangement: most assignments are handed out as a PDF, and
  the description is the one part that has to appear both on the listing and
  wherever the text lives. A handout has no front matter to merge, so it
  spells title and description out in the YAML instead.

  The file's order is the page's order — the listings set `sort: false`, so
  reordering means moving a block. Nothing is derived from dates or
  filenames, and there is no `order` key to keep in step.

  Dates are quoted so they stay strings. Unquoted, YAML reads them as
  timestamps and they print shifted by the local UTC offset.
- **An assignment you are still writing carries `draft: true`.** Write the
  whole term's worth up front, keep them all in `assignments.yml` in order,
  and release each by deleting one line. An entry with no `draft` key is
  active, and there is no `draft: false` to remember.

  Where the flag goes depends on where the text is, and the two are not
  interchangeable. For a page, it belongs in that page's front matter:

      ---
      title: "A5 — Trees"
      draft: true
      ---

  Quarto then drops the entry from both listings *and* builds the page to
  an empty stub — no title, no text — that it also leaves out of the
  sitemap and the search index. The URL still answers, so the withheld
  thing is the content, not the address; name files so the slug alone
  gives nothing away.

  A handout has no front matter to carry the flag, so it goes on the entry
  instead, where the templates filter it:

      - title: "A6 — Sorting"
        path: "https://example.edu/cs101/a6-sorting.pdf"
        draft: true

  Putting it there for a *local* `.qmd` hides the row but still publishes
  the page in full, which is the one way to get this wrong.

  `quarto preview` forces drafts visible, so you can write an assignment
  and see it in place while it stays absent from the built site. The
  corollary is that a preview never shows you what students see.
- **Both views are EJS templates in `config/`.** Quarto's built-in listing
  types give each field its own column, and the three dates are wanted
  stacked into one, so `assignments.qmd` and `index.qmd` each name a
  `template:`. That also switches the listing to "custom" mode, in which
  Quarto passes the template `items` but *not* the `listing` object — so the
  `listing.utilities.*` helpers the built-in templates use are unavailable
  and both files assemble their links and dates by hand.

  `config/next-due.ejs` emits every assignment and picks one in the browser,
  rather than picking at build time. A build-time answer is right only until
  the first deadline passes, and the site is rebuilt on push rather than on a
  schedule; a nightly rebuild would close the gap, but GitHub disables
  scheduled workflows in forks and this repo exists to be forked. With
  scripting off the block degrades to the full list.
- **Docked left sidebar for navigation.** Top-level entries are Home,
  Syllabus, Schedule, Resources, and Assignments. Assignments is a plain
  entry rather than a section: auto-listing the pages under it would index
  the assignments whose text happens to live on the site and silently omit
  every handout-only one, and a partial list of assignments is worse than
  none. The top navbar carries only the site title; the license notice lives
  in the footer. Adjust the tree in `website.sidebar.contents` in
  `_quarto.yml`.
- **No "source on GitHub" link.** Course repositories are usually private —
  they carry solutions, grading spreadsheets, and assignments not released
  yet — so for the student this site is written for, a source link is a
  404. The footer is therefore just the licence. If your course repo *is*
  public, add a `center:` entry back to `website.page-footer`. Keeping it out
  also means `make check` needs no GitHub credentials to pass on a private
  repo, so the local and CI runs stay identical.
- **Sections stay collapsed until you are inside them.** `collapse-level: 1`
  overrides Quarto's default of 2, which expands every section at once and so
  shows the children of pages the reader is not on. "Syllabus" carries an
  `href` of its own, so the section header *is* the HTML page — there is no
  child entry for it, and its one child (the PDF) only appears once you are on
  the syllabus. The header text navigates; the chevron beside it expands.
- **The sidebar runs the full height of the window.** Quarto's default lays a
  full-width navbar across the top and starts the sidebar underneath it, which
  spends the most valuable ~55px of the sidebar column on nothing.
  `config/styles.css` fixes the sidebar to the left edge at `top: 0` and insets
  the header and footer instead, so the brand mark sits at the very top of the
  window. `#quarto-content` is deliberately *not* inset: its grid keeps the
  left tracks that used to hold the sidebar, and insetting it too would clear
  the same 225px twice. Desktop only — below 1200px the sidebar is a drawer and
  the navbar goes back to full width.
- **The sidebar opens at 1200px, not Bootstrap's 992px.** Between the two
  it used to stay docked beside a text column about 600px wide, with the empty
  right-hand column on the other side, which is what a desktop browser at half
  a screen showed. `config/breakpoints.scss` moves Bootstrap's `lg` breakpoint
  to 1200px and is layered on both themes in `_quarto.yml`; below it the
  sidebar is the Menu drawer and `config/styles.css` centres the text. The
  stylesheet repeats the number in its media queries, since CSS cannot read
  an SCSS variable, so change the two together.
- **The page outline is on the right, where Quarto puts it.** `toc-location:
  right`, said explicitly in `_quarto.yml`. Artem, 2026-12-09: *"the page
  outline should be on the right margin as quarto puts it by default"*; from
  2026-08-16 it had been on the left, under the site nav. From 1200px up it is
  the third column, beside text capped at 44em. From 768px to 1200px, with the
  sidebar in the Menu drawer, Quarto's margin column is 150px and breaks most
  headings a word to a line, so `config/styles.css` gives the outline the
  spare width on the right as well. On a phone Quarto hides it.
- **The brand mark is declared twice and shown once.** `config/cu-circle-maroon.png`
  is the Commonwealth University CU Circle icon (maroon), set as *both*
  `navbar.logo` and `sidebar.logo`. Quarto tags the sidebar copy
  `d-none d-lg-inline`, so it disappears along with the sidebar below 1200px —
  declaring the navbar copy as well is what keeps the mark on screen at phone
  widths, and `config/styles.css` hides that copy from 1200px up so it never
  appears twice. Sizes are set there too: Quarto's defaults are `max-width: 90%`
  in the sidebar (≈200px, far too loud) and `max-height: 24px` in the navbar.
  **Forking to another institution?** Drop both `logo:` lines and delete the
  file. The university's style guide classes this icon as a *tertiary* mark
  that should never be the lead mark for the institution, which is why it sits
  beside the course title rather than above it.
- **Tables for structured info** (schedule, grading, assignments) so
  updates are one-line edits.
- **`cosmo` light / `darkly` dark themes.** Pairing two Bootswatch themes
  under `format.html.theme` makes Quarto add a toggle to the navbar, starting
  from the reader's OS preference. Delete the `dark:` line for a light-only
  site, or swap either for another Bootswatch theme (`flatly`, `litera`,
  `sandstone`, `slate`, …). The colours `config/styles.css` adds on top come
  from CSS variables defined once per scheme at the top of that file, so a
  new colour only needs adding in those two blocks.
- **The syllabus also renders to PDF, through LaTeX.** `syllabus.qmd` asks
  for both `html` and `pdf`, so `quarto render` writes `_site/syllabus.pdf`
  next to the page. The sidebar reaches both — the "Syllabus" header is the
  HTML, its one child is the PDF — so `format-links: false` turns off
  Quarto's own "Other Formats" block, which is hidden below 1200px anyway.
  Copy the `format:` block into any other `.qmd` to give it a PDF too.

  This is the one part of the template that is not self-contained: `pdf`
  means xelatex, so `shell.nix` carries a TeX Live (`texliveSmall` plus
  `soul`, which pandoc's default template needs and scheme-small omits),
  adding roughly 530MB to the closure. Declaring the packages is not
  optional — Quarto's fallback for a missing `.sty` is to fetch it with
  `tlmgr`, which cannot write to the read-only Nix store and so fails
  slowly and confusingly. `latex-auto-install: false` turns that fallback
  off, making a missing package an immediate, legible error against
  `shell.nix`. Links are coloured with `colorlinks` plus a hand-defined
  `\definecolor`, since the palette xcolor loads has no entry for the
  site's blue. Quarto also ships Typst, which needs none of this —
  `format: typst` is a drop-in swap if the LaTeX dependency ever costs
  more than it is worth.

  Because the page and the PDF are two artifacts of one file, a paragraph
  can be written for just one of them:

      ::: {.content-visible when-format="html"}
      This page is the version of record.
      :::

      ::: {.content-visible when-format="pdf"}
      This PDF is a snapshot; the version of record is on the web.
      :::

  The syllabus opens with exactly that pair, which is the case that
  actually comes up: a printed syllabus should say it might be stale. The
  block that does not match is dropped from the document rather than
  hidden with CSS, so the other format's text is not merely invisible but
  absent from the file. `when-format="pdf"` matches the LaTeX writer, and
  `.content-hidden` inverts the test; there is a `[span]{...}` form for a
  phrase mid-sentence.
- **The textbook list is written once and shown twice.**
  `syllabus/textbooks.md` is included by `syllabus.qmd` and again by
  `resources.qmd`, so a student reading either page sees the same list and the
  two cannot drift. The fragment carries no heading of its own: a heading in
  the file would fix its level and its wording for every page that pulls it
  in, and the resources page wants to keep saying something about lecture
  notes under the same heading. Each page writes the heading, the fragment
  writes the list.
- **University boilerplate is a separate include.** The mandated policy
  language lives in `syllabus/university-policies.md` and is pulled into the
  bottom of the syllabus with `{{< include >}}`, which runs before rendering
  and so reaches both the HTML and the PDF. Keeping it in its own file means
  each term's replacement text can be dropped in wholesale without touching
  the course's own policies above it. It needs no leading `_` to stay out of
  the site: `project.render` lists `**/*.qmd` only, so a `.md` under
  `syllabus/` is never built as a page. The text is the university's
  verbatim, with three deliberate departures worth re-applying to next
  term's copy: the top heading is retitled "University Policies" (theirs
  addresses faculty, not students), the Mansfield Disability Services
  address drops a stray `.edu` from its local part, and the closing
  "University Policies" link points at the policy index rather than
  repeating the Protection of Minors URL above it.

  The file then ends with something the university does *not* mandate: the
  State Social Justice Committee's optional syllabus language — four
  statements covering recording, academic freedom, anti-doxxing, and
  critical thinking. Being optional, it is the part a wholesale replacement
  is most likely to drop without anyone noticing, so a comment in the file
  marks where it starts and it needs re-applying along with the three
  corrections above.
- **Pages deploy uses the modern Actions integration** (no `gh-pages` branch).
  The workflow uploads `_site/` as a Pages artifact and calls
  `actions/deploy-pages@v5`.
- **CI builds through `nix-shell` and a `Makefile`, on self-hosted runners.**
  There is no `setup-quarto` step and no link-checker action: the workflows
  run `nix-shell --run 'make check'`, the same command you run locally, so CI
  cannot drift from your machine or silently upgrade the toolchain under you.
  What remains is first-party GitHub actions only — checkout, and the two
  Pages actions.

  This does mean the workflows expect a runner that has Nix and is labelled
  `self-hosted`. If you fork this template and have no such runner, set
  `runs-on:` back to `ubuntu-latest` and either add a Nix installer step or
  reinstate `quarto-dev/quarto-actions/setup`.

  Two wrinkles worth knowing if you run your own NixOS runners: the runner
  account is a systemd `DynamicUser` whose home is `/`, so Nix cannot write
  its evaluation cache and fails before it ever reads `shell.nix` — both
  workflows set `XDG_CACHE_HOME` to fix that. And the runner ships only
  Node 24, so actions still pinned to `node20` — `actions/checkout@v4` and
  `actions/deploy-pages@v4` among them — cannot run there at all.

## Running locally

Two options.

**With Nix.** `shell.nix` pins nixpkgs to `nixos-25.05` and brings in Quarto,
TeX Live, Lychee, Make and actionlint. It is pinned intentionally — the
quarto/pandoc pair on newer nixpkgs channels is currently broken (see
[Known issue](#known-issue)). The first run downloads TeX Live, so expect
it to take a while; later runs are cached.

```sh
nix-shell --run 'make preview'  # live-reload on http://localhost:XXXX
nix-shell --run 'make render'   # build static site into _site/
nix-shell --run 'make lint'     # actionlint over .github/workflows/
nix-shell --run 'make check'    # lint, clean render, then check links
```

Or drop into `nix-shell` once and run `make preview` / `make render` /
`make check` directly. `make check` is what CI runs, so a green result
locally is the real thing rather than an approximation of it.

**Without Nix.** Install Quarto (>= 1.4) from
<https://quarto.org/docs/get-started/>, a LaTeX distribution for the
syllabus PDF (`quarto install tinytex` is the least fuss), and
(optionally) Lychee from <https://github.com/lycheeverse/lychee>. Then run
`make` targets directly, or the underlying `quarto` / `lychee` commands
from the `Makefile`. TinyTeX fetches missing packages on demand, so drop
the `latex-auto-install: false` line from `syllabus.qmd` if you go that
route — it exists only because the Nix store is read-only.

No R, Python, or Jupyter is needed — the template contains only markdown.
Add them only if you introduce executable code chunks.

### Known issue

On nixpkgs `nixos-unstable` / `26.05` the packaged `quarto` (1.9.37 or
1.10.18) is paired with `pandoc` 3.7.0.2, and rendering *anything* fails
with:

```
Aeson exception:
Error in $: Unknown option "syntax-highlighting"
```

Quarto writes a pandoc-defaults YAML containing
`syntax-highlighting: …`, but pandoc 3.7 only accepts `highlight-style`.
Reproduced on a three-line `.qmd`. Upstream it is
[NixOS/nixpkgs#519484](https://github.com/NixOS/nixpkgs/issues/519484), and
the fix in review is
[NixOS/nixpkgs#569134](https://github.com/NixOS/nixpkgs/pull/569134). On
2026-10-05 that fix rendered this template and a course site whole, once
`shell.nix`'s texlive also had `lualatex-math`, `luacolor` and `lua-ul`:
Quarto 1.10 makes the PDF with lualatex. Meanwhile `config/nixpkgs.nix` pins
`nixos-25.05` (quarto 1.7.30 + pandoc 3.6), which renders cleanly.

## Parameters to edit

All the values that change from one course to the next live in the
`Course parameters` block at the top of `_quarto.yml`:

- `course.title`, `course.shorttitle`, `course.term`
- `instructor.name`, `instructor.office-hours`
- `meetings.class` *or* `meetings.sections`
- `urls.site`
- `copyright.year`, `copyright.holder`

Two of them flow back into `_quarto.yml` itself via YAML anchors — the
site title and `site-url`. The rest reach both the config and `.qmd`
content via `{{< meta ... >}}` shortcodes (the footer, the course info
table on the home page,
etc.). Edit them there once — the site rewires itself on the next
render.

`course.title` is the full catalogue title and `course.shorttitle` the
form that fits a navbar; the syllabus prints the first, the website wears
the second. A course whose title is already short enough collapses the
two onto one string — but the anchor has to go on `shorttitle`, since
that is the name `website:` dereferences:

```yaml
shorttitle: &course-shorttitle "CMSC 230: Advanced Java (Fall 2026)"
title: *course-shorttitle
```

Not the other way round. `shorttitle: &course-shorttitle *course-title`
looks like the natural shorthand, but YAML does not allow an alias node to
carry an anchor, and the render stops with "alias node should not have any
properties".

### Meeting times, with or without sections

A course that meets as one group gives a single time:

```yaml
meetings:
  class: "MWF 10:00–10:50, Room 201"
```

One that runs in sections gives those instead, each with the tag
students know it by:

```yaml
meetings:
  sections:
    - tag:  "001"
      when: "MWF 10:00–10:50, Room 201"
    - tag:  "002"
      when: "TR 09:30–10:45, Room 210"
```

Exactly one of the two keys, never both and never neither: the render
stops with a message naming the file rather than quietly picking one.
There is no separate lecture and lab time — a course that meets twice a
week in two rooms says so in the one string.

The syllabus prints whichever you set, through `{{< meetings >}}`. That
shortcode is `config/meetings.lua`, the one place in the template that
needs Lua: `{{< meta ... >}}` resolves a single value and cannot walk a
list.

Prose content still lives in its own file:

| File                       | Content                              |
|----------------------------|--------------------------------------|
| `syllabus.qmd`             | Description, objectives, grading, textbook |
| `schedule.qmd`             | Week-by-week table                   |
| `assignments.qmd`          | Exams and final project              |
| `assignments.yml`          | The assignment list, in display order |
| `assignments/*.qmd`        | Assignment texts kept on the site    |
| `resources.qmd`            | Software, books, help pointers       |

## References

Materials this template draws on:

- [Quarto — Website Basics](https://quarto.org/docs/websites/) — structure
  of `_quarto.yml`, navbar options, page layout.
- [Quarto — Publishing to GitHub Pages](https://quarto.org/docs/publishing/github-pages.html) —
  publishing approaches.
- [`actions/deploy-pages`](https://github.com/actions/deploy-pages) — the
  official Pages deploy action.
- [Self-hosted runners](https://docs.github.com/en/actions/hosting-your-own-runners) —
  what `runs-on: [self-hosted, Linux, X64]` in the workflows refers to.
- [Bootswatch cosmo](https://bootswatch.com/cosmo/) — the default theme.

## License

[Creative Commons Attribution 4.0 International](LICENSE) (CC BY 4.0).
You are free to share and adapt the template with attribution. For your
own course materials, replace this section with whatever license fits
(often CC BY / CC BY-SA for prose, MIT/Apache for code samples).
