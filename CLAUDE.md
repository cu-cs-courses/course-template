# Working in this repo

A Quarto course-website template. Content is `.qmd` at the root, ancillary
config lives in `config/`, and GitHub Actions renders and publishes `_site/`
to Pages. The README explains *why* the pieces are arranged this way; this
file is the operational summary.

## Commands

The toolchain (quarto, lychee, make, actionlint) comes from `shell.nix`, not
the global PATH, and the build steps live in the `Makefile`, so everything
goes through `nix-shell`:

    nix-shell --run 'make preview'   # local server, live reload
    nix-shell --run 'make render'    # writes _site/
    nix-shell --run 'make lint'      # actionlint over .github/workflows/
    nix-shell --run 'make check'     # lint, clean render, then link check

The preview serves on a port of the course's own, 4000 and its number,
`project: preview: port:` in `_quarto.yml`: 4101 here, and a fork changes it.
Left to pick at random, Quarto once landed on 4190, which Firefox refuses.

## Before pushing

Run the full pass:

    nix-shell --run 'make check'

`make check` lints the workflows, renders from a clean `_site`, and fails on a
single dead link. CI runs this exact command, so the two cannot drift.

Always `make lint` after editing anything under `.github/workflows/`. A
workflow with an invalid expression — the classic being a `runner.*` reference
in workflow- or job-level `env:`, where only step-level `env:` can see that
context — fails in 0 seconds with no log to read, which is nearly opaque from
the Actions UI. actionlint names the line.

After pushing, wait for both workflows — "Deploy Quarto site to GitHub
Pages" and "Check links" — to go green before treating the work as done.
A render that succeeds locally can still fail to deploy.

CI prefers **self-hosted runners on the maintainer's own machine** over GitHub's
hosted pool, and **falls back to the hosted pool on its own when that box is
down.** Both workflows open with a `pick-runner` job — a reusable workflow in
`.github/workflows/pick-runner.yml` — which asks the API how many org runners
are online and hands back the `runs-on` value for everything after it.

- **The fallback needs one secret to work.** `RUNNER_STATUS_TOKEN`, an
  organization secret holding a fine-grained PAT with organization permission
  *Self-hosted runners: Read-only*. The built-in `GITHUB_TOKEN` **cannot** be
  used: `administration` is not one of the scopes the `permissions:` key can
  grant it. **Without the secret the workflows behave exactly as they did
  before** — everything on the box, no failover — and say so as a warning
  annotation on every run. A fork starts in that state, which is why it is the
  default rather than an error.
- **Do not reach for a canary job on the self-hosted runner.** It is the obvious
  design and it does not work: `timeout-minutes` bounds how long a job may
  *run*, not how long it may sit *queued*, and GitHub holds a job no runner has
  claimed for **24 hours** before failing it. A canary is therefore exactly as
  slow as the build it was meant to protect. The check has to come from a runner
  already known to be up.
- **A run that still sits queued means the token is missing or expired**, not
  that the box is down — the box being down is now handled. Check the run's
  annotations first; the `pick-runner` job says which branch it took.
- **The hosted path installs nix from scratch**, roughly 700MB of substitutes
  for quarto and texlive, so it is slower than the box — about 90 seconds for a
  link check. It is a fallback, not a second home. `workflow_dispatch` on either
  workflow takes a `runner` input — `auto`, `self-hosted` or `github-hosted` —
  which is how to exercise it without waiting for a real outage.
- **The design trades one outage for another, and the trade is deliberate.** It
  covers the box being down. It cannot cover GitHub Actions being down, and
  nothing could: a self-hosted runner does not run jobs on its own, it long-polls
  GitHub for work, so the control plane was always a hard dependency and
  `pick-runner` adds none. What it *does* add is exposure to a third case —
  **Actions up, hosted pool degraded, box healthy** — where a push now waits on a
  three-second hosted job instead of going straight to the box. There is no way
  to bound that from inside, because `timeout-minutes` does not cover queue time,
  which is the same wall the canary hit.

  So the escape hatch is the mitigation, and it only works because
  `pick-runner`'s own `runs-on` is an expression:
  `${{ inputs.force == 'self-hosted' && 'self-hosted' || 'ubuntu-latest' }}`.
  Forcing the box runs the picking on the box too, which is sound because that
  path asks the API nothing. **Written as a plain `ubuntu-latest` the override is
  useless in exactly the outage it exists for**, since the job that reads it
  cannot be scheduled. Verified on 2026-09-17 from the job API, which reports
  `runner_name`: `auto` landed on `GitHub Actions 1000000330`, forced landed on
  the self-hosted box.
- **`shell.nix` is where the two paths silently disagree, so exercise the hosted
  one after touching it.** The first forced-hosted run failed, and the reason is
  the general shape of this bug: `shell.nix` declared texlive but no *fonts*, and
  `syllabus.qmd` asks LaTeX for `PT Sans` by family name. The NixOS box has it
  system-wide, so the PDF had been resolving through ambient system state for
  months and nothing local could tell. **Anything the box happens to provide is
  invisible until something else builds it** — fonts first, but the same goes for
  locales, certificates and any binary that is not in the `packages` list. The
  fix was `paratype` in the texlive package set, which lands the TTFs in
  `texmf-dist/fonts`, a directory nix's texlive wrapper already names in its own
  `FONTCONFIG_FILE`.

## Conventions

- **Every code listing is numbered.** `code-line-numbers: true` under
  `format: html:` in `_quarto.yml`; a listing opts out with
  ```` ```{.java code-line-numbers="false"} ````. A block with no language is
  plain text to Pandoc and never numbered, so give one a language, `text` for
  output, to number it. The numbers are CSS counters, so copying a listing
  leaves them behind.
- **Four things Quarto 1.7's markup leaves to us, for the keyboard and for a
  screen reader.** The target is WCAG 2.1 AA; Artem, 2026-12-21, on all seven
  sites. `config/a11y-fixes.html`, the third item of `include-after-body`,
  names the search button, makes the sidebar's section toggles buttons that
  Tab reaches and Enter or Space opens (a section with no page of its own,
  "Exams", could not be opened without a mouse), and takes the empty link at
  the start of every numbered line out of the tab order. `config/styles.css`
  underlines links in running text, because the blue is only 1.6:1 against
  the text beside it; hides each copy of the logo's link with its image; and
  gives the Menu button's label its colour under a selector that beats
  Quarto's. **After a Quarto upgrade, look again:** 1.10 names the line links
  and 1.11 makes the toggles real buttons, and the selectors then match
  nothing. Under 1.11 a section with no page of its own is one button holding
  its name and its chevron, so `styles.css` keeps the chevron's square for a
  toggle that is not also `.sidebar-item-text`; checked on 2026-12-26, when
  this template moved to 1.11.9.
- **Every listing can be shown alone, large, for a projector.**
  `config/maximize-listings.html`, the second item of `include-after-body`,
  puts a button beside Quarto's copy button that scales the listing to fill
  the screen and asks for full screen; Esc puts it back. Both buttons are
  always drawn, the copy button by `code-copy: true`. It must stay after
  the copy button in the `<pre>`, which copies the element just before itself.
  Shown alone, dragging draws a highlight behind the code; clicking one
  removes it, Backspace the last, `c` all, without leaving the view. The
  button is placed by measuring the copy button, so it is placed again
  whenever the listing changes size: one in a collapsed callout or a hidden
  tab measures 0 until it shows. Shown alone, a listing is only as wide as
  its longest line, so its first line, level with the buttons, keeps room
  for them after it.
- **Shown alone, a listing scrolls past its last line,** until that line sits
  where the first one started, so the last lines can be brought up from the
  bottom of a projector's screen. The room is a `::after` below the listing,
  which `fit()` measures without.
- **On a touch screen, shown alone, a finger scrolls and never draws,** the
  button that puts the listing back stays at the screen's top right, the copy
  button waits for the page, there is no browser full screen, and below 768
  pixels wide the text is the page's size rather than half again. Back puts
  the listing back on any screen: showing it adds a history entry. Until
  2026-11-15 a phone could neither scroll a listing shown alone nor reach the
  way out, which sat off to the right.
- **On the page a listing is at most twenty lines high,** and scrolls past
  that with both buttons riding at its top right; shown alone or printed it
  is whole. The same script measures the cut off the listing's own lines; a
  block with no language gets twenty line heights in CSS.
- **Quarto 1.9 and later lay a listing out differently,** with the copy
  button in a wrapper outside the `<pre>`, and the script moves it back in.
  This template and the spring 2027 sites build with 1.11.9 and the older
  sites with 1.7.30, and all share the script: without the move it draws no
  button on the newer one, so a change to it is tested under both.
- **New config files go in `config/`, not the root.** The root is for content
  plus the handful of files a tool insists on finding there — `_quarto.yml`,
  `Makefile`, `shell.nix`, `README.md`, `.github/`. Anything else needs a
  reason of the form "tool X only looks here"; absent one, put it in
  `config/` and reference it by path. The nixpkgs pin is the worked example:
  `shell.nix` must sit at the root, but the pin it reads is
  `config/nixpkgs.nix`.
- **Edit course parameters in one place.** The `course:`, `instructor:`,
  `meetings:`, `urls:` and `copyright:` block at the top of `_quarto.yml`
  feeds both YAML anchors and document metadata, so pages reference it as
  `{{< meta course.title >}}`. Nothing below that block normally needs
  touching when forking.
- **`course.title` is the full title, `course.shorttitle` the navbar one.**
  The syllabus prints `title` as its subtitle; `website.title` takes
  `shorttitle`, so that anchor must exist even when the two strings agree.
  Collapse them by anchoring `shorttitle` and aliasing `title` to it, never
  the reverse: `shorttitle: &course-shorttitle *course-title` reads like the
  obvious shorthand but YAML forbids anchoring an alias node, and Quarto
  stops with "alias node should not have any properties".
- **Meeting times are either `meetings.class:` or `meetings.sections:`,**
  exactly one — `config/shortcodes.lua` raises a render error on both or
  neither, so a misconfigured fork fails in `make check` rather than
  printing something half-right. Sections are `tag:`/`when:` pairs. There
  is no separate lecture and lab time. The syllabus prints them with
  `{{< meetings >}}`, which exists because `{{< meta ... >}}` resolves one
  scalar and cannot loop; it is registered as a top-level `shortcodes:` in
  `_quarto.yml` so it reaches the PDF too.
  It returns inlines separated by `LineBreak`, never blocks: a block
  spliced into a list item is flattened, and the sections then run
  together on one line.
- **The Schedule opens with the term at a glance, `{{< schedule-table >}}`,**
  above the table of a week's shape: a row a week, first week first, with
  Week, Topic, Days, Assignment and Readings, all read from
  `config/schedule.yml` and the files it names. Days are the class days
  between the first and last M/D of a week's `dates:`, on the weekdays
  `meetings:` opens with, each linked to the in-class page whose title ends
  in that date, or else to the exam `config/exams.yml` holds that day. A
  week's `no-class:` marks a holiday inside its dates, `short-topic:` stands
  in for a long `topic:`, and a reading's `short:` in `readings.yml` for a
  long title with no section number. On a phone the table scrolls sideways
  by itself, as Quarto makes every table do there. A narrow column breaks a
  cell only after a comma, semicolon or colon, or inside a clause longer than
  20 characters, and links keep whole words; `~/edu/scripts/schedule-table-
  check.mjs` checks it in Chromium and Firefox. A week not yet planned may be
  sketched in `schedule.yml`, dates and topic, with no call on the page: a
  row of the table with its days and an unlinked topic, and not yet a
  section. A script marks the current week and hides each week
  not yet begun, its section, its "On this page" line and its row's link,
  assignment and reading, all from the reader's clock;
  `schedule.html?today=YYYY-MM-DD` shows any day.
- **Assignments are entries in `assignments.yml`.** Add one with a `path:` to
  the text — either an `assignments/aN-slug.qmd` on the site or a handout
  URL. Both the table on `assignments.qmd` and the "next due" block on
  `index.qmd` read that file, and both set `sort: false`, so the file's order
  is the display order; move a block to reorder. A local `.qmd` has its front
  matter merged *underneath* the entry, so give the page its `title`,
  `description` and dates and do not repeat them in the YAML. Keep dates
  quoted — unquoted, YAML makes them timestamps and they print shifted by the
  local UTC offset. "Problem set" and "PS" are not used anywhere on the site.
- **A `title:` opens with `Assignment N —`, prose says `A1`.** The long form is
  what the page's own heading, the Assignments table and the home-page card all
  print, and it is there so the card reads beside "Quiz 2" and "Readings"
  rather than as an abbreviation among two spelled-out labels. `{{< assignment
  a1 >}}` still renders "A1", which is what a reference mid-sentence wants. A
  handout entry has no file name for its number to be read off, so that opening
  is also what `entry_id` parses — rewording it past `Assignment N` makes the
  handout unreferenceable.
- **An assignment's dates live on its page, not in its entry.** `published`,
  `due` and the optional `updated` go in the `.qmd` front matter, which is
  where `config/assignment-due.lua` looks for the deadline; the merge above
  carries them up to the table and the home page anyway, so there is still
  only one copy. Written in the entry instead they *win* over the page and the
  two silently disagree — reach for that override only to bend one term's
  dates without touching the text. A handout entry has no page to hold them
  and keeps its dates in the YAML.
- **The deadline chip is injected, not written.** `config/assignment-due.lua`
  is a project-level `filters:` entry that puts the page's own `due:` under
  the title, styled by `.assignment-due` in `config/styles.css`. It is a
  filter rather than a shortcode on purpose: a shortcode only checks the pages
  that remember to call it, so an assignment written from older habits ships
  undated and nothing fails. This runs on every `assignments/<slug>.qmd` and
  **errors when the page has no `due:`**, or when the date is not a quoted
  `YYYY-MM-DD` — including on a `draft: true` page, so a draft needs a
  placeholder date to render. Do not add a date line to the body; it would be
  a second copy, and the chip is already there. It formats the date itself
  rather than going through `os.date`, for the same reason the strings are
  quoted: a timestamp round-trip reintroduces the UTC-offset shift.
  Pages *under* an assignment (`assignments/<slug>/rubric.qmd`) are exempt —
  they have no deadline of their own and are not asked for one.
- **An unreleased assignment is marked `draft: true`,** on the page when it
  has one and on the YAML entry when the text is a handout. Absent means
  active; there is no `draft: false`. The two spots are not interchangeable:
  the flag on a page is what makes Quarto drop the entry *and* build that
  page to an empty stub, out of the sitemap and the search index, while the
  flag on an entry only hides the row — put it there for a `.qmd` and the
  page still publishes in full. `quarto preview` forces `draft-mode:
  visible`, so drafts show locally and vanish in CI; never conclude from a
  preview that something is published.
- **`config/brightspace.yml` says how assignments look on Brightspace.** It
  holds only the course's standing choices: a folder or only a grade item,
  what they are called, when a folder opens, and whether it starts hidden.
  `~/edu/scripts/brightspace.py setup COURSE aN` takes everything else from
  the site's own files: the dates from the assignment's entry or page, and the
  link from `urls.site`. So nothing about one assignment is written twice. The
  values here are 120's; 230, which hands in elsewhere, has `folder: false`.
- **Supporting pages live in a subdirectory and need no registration.**
  `project.render` is `**/*.qmd`, so a `.qmd` anywhere is built: extra pages
  for the Resources section go in `resources/`, and pages belonging to one
  assignment go in `assignments/<slug>/`, beside that assignment's own
  `<slug>.qmd`. A file and a directory may share a stem. Link them by
  relative path to the `.qmd` — `[rubric](a1-setup/rubric.qmd)` — and Quarto
  rewrites it to the built `.html`, so `make check` link-checks it like any
  other. Drafting does not inherit: `draft: true` on an assignment leaves the
  pages in its directory publishing in full, so set the flag on both.
- **Only `resources/` is globbed into the sidebar, and only alongside a
  fixed child.** `- auto: "resources/*.qmd"` is what saves registering each
  new page, but a glob matching no file collapses its section — as the sole
  child it takes the whole Resources entry down with it, silently, since the
  page still builds and link-checks clean. The `Main` entry beside it is
  load-bearing, not decoration. Nesting the glob under its own sub-section
  does not help: an empty one renders as a dead, unclickable label. There is
  no equivalent for assignments, because a glob cannot express "belongs to
  this assignment" without naming every assignment in the sidebar, which is
  the duplication of `assignments.yml` that the note beside that entry
  rejects; link assignment sub-pages from the assignment text instead.
- **The two listings render through EJS templates in `config/`.** Naming a
  `template:` puts Quarto's listing in "custom" mode, where it passes the
  template `items` but *not* `listing` — so `listing.utilities.*`, which
  every built-in template leans on, does not exist and links and dates are
  built by hand. `config/next-due.ejs` emits all the assignments and hides
  all but one in the browser: the site is rebuilt on push, so choosing at
  build time would go stale at the first deadline. Neither template carries
  `class="list"`, which is what stops Quarto's List.js from attaching and
  re-sorting the rows.
- **The brand mark is declared as both `navbar.logo` and `sidebar.logo`**
  on purpose, and `config/styles.css` hides whichever copy the current
  breakpoint doesn't want. Dropping either declaration silently removes the
  mark on one side of the 1200px breakpoint, which a desktop-only check
  will not catch.
- **The sidebar folds into the Menu drawer below 1200px, not Bootstrap's
  992px.** Artem, 2026-10-20, on a desktop browser in half a screen: *"It
  should go much earlier than it currently does."* Between 992 and 1200 the
  docked sidebar kept its 225px and `toc-location: left`, as it then was, left
  the right-hand column empty, so the text sat about 600px wide in the middle
  of the window.
  `config/breakpoints.scss` moves Bootstrap's `lg` to 1200px, and `xl` to
  1201px since the map must ascend, which keeps every layout from 1200 up as
  it was; it is layered on both themes, `light: [cosmo,
  config/breakpoints.scss]` and the same for `dark:`, because a theme listed
  once reaches one scheme only. Below 1200, `config/styles.css` centres the
  text column instead of leaving it in the sidebar's tracks. **The CSS cannot
  read the SCSS map,** so `styles.css` repeats the number as `1200px` and
  `1199.98px` in its media queries: change the two files together.
- **A table's row is tinted under the mouse**, so a row can be followed across
  a wide table and pointed at in class: the last rule of `config/styles.css`,
  a tint of `--course-link` through Bootstrap's row state, as the Schedule's
  current-week mark is, and inside `@media (hover: hover)` so a tap on a touch
  screen leaves nothing lit. Headless Chromium reports no mouse, so a
  screenshot shows no tint unless the rule is applied without its condition.
  Artem, 2026-12-07, from 120's Class 28: *"Can table row glow on hover?"*
- **Colours go through the CSS variables** at the top of
  `config/styles.css`, which are defined once for light and once for
  `.quarto-dark`. Hardcoding a colour in a rule is how the two schemes
  drift apart. One colour necessarily sits outside that system: the
  syllabus PDF's link blue is a `\definecolor` in `syllabus.qmd`, which
  cannot read a CSS variable and so repeats `--course-link` literally.
  Change the two together.
- **`syllabus/*.md` are page fragments, not pages.** `project.render` lists
  `**/*.qmd` only, so a `.md` there never builds on its own; it reaches a page
  through `{{< include >}}`, which runs before rendering and so lands in the
  PDF too. `syllabus/textbooks.md` is included twice — by `syllabus.qmd` and
  by `resources.qmd` — so the textbook list is written once. It carries no
  heading: each page supplies its own, since the two word it differently.
- **`syllabus/university-policies.md` is mandated boilerplate**, included verbatim
  at the bottom of `syllabus.qmd` so it reaches the PDF as well as the
  page. Replace it wholesale each term rather than editing around it; the
  README records the corrections applied to the current copy.
- **The syllabus renders to PDF through lualatex.** The TeX packages come
  from `shell.nix` like everything else, so a missing `.sty` is a
  `shell.nix` edit, never a `tlmgr` call — `tlmgr` cannot write to the Nix
  store, and `latex-auto-install: false` in `syllabus.qmd` is what stops
  Quarto trying it. Adding a LaTeX package means adding it to the
  `texliveSmall.withPackages` list.
- **The nixpkgs pin lives in `config/nixpkgs.nix`,** read both by `shell.nix`
  and by the `NIX_PATH` the two workflows set. It is a commit plus a
  `sha256`, which makes it a fixed-output derivation nix resolves from the
  store without fetching; drop the hash and every CI job re-downloads
  nixpkgs, because `XDG_CACHE_HOME` points at a per-job temp dir. Bump it
  with the new branch head and `nix-prefetch-url --unpack <tarball>`. Do not
  put a tarball URL in `NIX_PATH` — that form takes no hash and would
  reintroduce the per-job fetch; pointing at the file keeps one store path
  for both lookups.
- **Text meant for only one syllabus format goes in a `content-visible`
  div**, `::: {.content-visible when-format="html"}` or `when-format="pdf"`
  (`.content-hidden` inverts it, and there is a `[span]{...}` form). The
  filter deletes the non-matching block instead of hiding it, so the check
  is `grep` on the built file, not a screenshot. `pdf` also matches the
  LaTeX writer and `html` also matches epub and revealjs, so prefer
  `unless-format` if a third format is ever added. Do not put these in
  `syllabus/university-policies.md` — that file is replaced verbatim each term.
- **`quizzes/` is in the repo and must never reach the site.** One
  subdirectory per quiz, `quizzes/qN-slug/`, holding whatever builds it — a
  generator, the file it emits, and notes on importing it. The template ships
  the directory empty apart from its `README.md`, because the guard below is
  the part worth inheriting. The repo is private, but **the Pages site built
  from it is public**, so this is the one directory where a wrong build step
  is a disclosure rather than a bad render. Three things keep it out, and only
  the third is load bearing:
    - `project.render` is `**/*.qmd`, so nothing here is built as a page.
    - Nothing links to it, so Quarto has no reason to copy it.
    - **The `render` target in the `Makefile` fails the build if
      `_site/quizzes/` exists**, or any other directory listed in its `KEYS`:
      an exam's key, rubrics, reference solutions, each added to the list the
      day it is made. This is the guard, because the first two are
      conventions and this is a check. `publish.yml` runs `make render` while
      only `link-check.yml` runs `make check`, which is why it hangs off
      `render` and not `check` — put it on `check` and the deploy would happily
      publish a key the link job later complains about.

    **A `resources:` exclusion does not work and was tried.** Quarto copies any
    file a page *links to* into `_site` regardless of `project.render`, and
    `resources: ["!quizzes/**"]` does not override that: a canary CSV linked
    from a page still landed in `_site/quizzes/`. So the check has to be on the
    output. If the guard ever fires, find the link and delete it — do not
    silence the guard.

## Checking layout changes

Verify rendered pages in a browser rather than by reading the stylesheet.
Headless Chromium is enough:

    nix-shell -p chromium --run 'chromium --headless --disable-gpu --no-sandbox \
      --hide-scrollbars --window-size=1280,1500 --screenshot=/tmp/page.png _site/syllabus.html'

Quarto's own sidebar chrome is set with high-specificity selectors and
some `!important` — `nav.sidebar.sidebar-navigation:not(.rollup)` sets both
the background and the right border. A plain `.sidebar` override there
silently does nothing, so confirm the rendered pixel rather than trusting
the rule:

    nix-shell -p imagemagick --run 'magick /tmp/page.png \
      -format "%[pixel:p{112,300}]\n" info:'

Screenshots are the ground truth. DOM probes via `--dump-dom` clamp the
layout viewport to a 500px minimum and misreport the width of out-of-flow
boxes, so they will disagree with the render on exactly the mobile cases
worth checking. Below 1200px the sidebar collapses into a drawer and the
"On this page" outline narrows to the right margin, hidden below 768px, so
check both sides of each breakpoint.

## Pages and files added from the courses, 2026-12-13

Carried back from CMSC 120, 230 and 240, which had grown them since forking:

- **Exams.** One page per exam under `exams/`, its date in
  `config/exams.yml`, and an Exams group in the sidebar listed by hand,
  newest first. `make check` runs `sidebar`, which fails on a page under
  `exams/` with no `href:` line (`SIDEBAR_DIRS` in the `Makefile`). An exam
  held outside the class's hours gives `starts:` and `ends:`, and the home
  page's card then shows those hours and ends with the exam.
- **`journal-quotes.qmd`**, lines from a class's reflection prompt read back
  with no names, kept out of the search; its sidebar entry is a comment until
  the course has quotes.
- **`class-plans/`**, never rendered: `00-intro.org` for what is true now and
  `99-future.org` for what to change next run, each opening with its charter.
- **The syllabus's Assessment and Grades sections**, with the rule that the
  total is rounded before the letter.
- **Two styles:** a quote in italic rather than the theme's faint gray, and
  `.side-by-side`, two code blocks read across, stacking on a narrow screen.

**The sample assignments carry code, one listing of each kind the listing
script handles**, since 2026-12-26 (Artem: *"Add code pages to the
template"*). A2 has a short Python listing, a command with its line numbers
turned off, and two outputs as `text`. A3 has a listing over twenty lines,
which the page cuts and scrolls; a `.side-by-side` pair; and a listing in a
collapsed callout, which measures 0 until it opens. So a Quarto upgrade can
be checked on the template alone. They are assignment pages and not in-class
pages because every fork has assignments, and Julia's sites have no in-class
pages. A fork replaces them with its own, as it does the rest of the sample
content.

**The home page's "This week"** replaced its Coming up cards the same day
(Artem: *"more or less just the info of the current week like it's presented
in the schedule page"*). `{{< this-week >}}` writes every week, hidden, and the
reader's browser shows the one begun most recently, by the Schedule's own
rule; `?today=YYYY-MM-DD` shows any day. A week is the Schedule's block
(`week_block` in `config/shortcodes.lua`, shared with `{{< week >}}`) as a
list alone, without its prose and without presentations, which are being
phased out: the reading first, a sub-item for each reading (or each
alternative) written in full as the Schedule writes it; then Classes, a
sub-item for each class day, the date, linked to the class page, and
the page's `description:` (a draft page's description with no link; no page,
"TBA"; an exam day, the exam's page and description; a day off, "no class");
then the assignment and the quiz. The cards'
`config/next-due.ejs` and `{{< next-due-schedule >}}` are no longer used here.

