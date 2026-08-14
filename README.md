# Course website template

A minimal [Quarto](https://quarto.org) website for a single college course.
Uses the `cosmo` Bootswatch theme, a top navbar (no sidebar), and deploys to
GitHub Pages via GitHub Actions.

Live demo: <https://cu-cs-classes.github.io/course-template/>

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
│                        #    course info + listing of posts
├── syllabus.qmd
├── schedule.qmd
├── assignments.qmd
├── resources.qmd
├── posts/               #    weekly assignments, one .qmd each
│   ├── 2026-09-01-ps1-setup.qmd
│   ├── 2026-09-08-ps2-control-flow.qmd
│   └── 2026-09-15-ps3-higher-order.qmd
├── _quarto.yml          # ── config (must stay at root) ──
├── README.md
├── shell.nix
├── .gitignore
├── .github/workflows/   # publish.yml, link-check.yml
└── config/              # ── ancillary config ────────────
    ├── styles.css       #    referenced from _quarto.yml
    └── lychee.toml      #    referenced from link-check.yml
```

Choices worth knowing:

- **Content lives at the root; ancillary config in `config/`.** The
  files at the root that aren't `.qmd` are the ones various tools *require*
  there (Quarto's `_quarto.yml`, GitHub's `README.md` and `.github/`,
  Nix's `shell.nix`). Everything that *could* move is in `config/`, so
  scanning the root shows content first and required-at-root config
  second.
- **Assignments are blog posts in `posts/`.** The home page uses a
  Quarto [listing](https://quarto.org/docs/websites/website-listings.html)
  block to show them newest-first. Add a new assignment by dropping a
  `posts/YYYY-MM-DD-slug.qmd` with `title`, `date`, and `description` in
  the frontmatter.
- **Docked left sidebar for navigation.** Top-level entries are Home,
  Syllabus, Schedule, Resources, and an "Assignments" section (overview
  + auto-listed posts). The top navbar is minimal — just the site title
  and a GitHub icon, and it doesn't collapse on mobile. Adjust the tree
  in `website.sidebar.contents` in `_quarto.yml`.
- **Tables for structured info** (schedule, grading, assignments) so
  updates are one-line edits.
- **`cosmo` theme** — neutral, high-contrast, no config needed. Swap for
  another Bootswatch theme in `_quarto.yml` (`flatly`, `litera`, `sandstone`,
  …).
- **Pages deploy uses the modern Actions integration** (no `gh-pages` branch).
  The workflow uploads `_site/` as a Pages artifact and calls
  `actions/deploy-pages@v4`.

## Running locally

Two options.

**With Nix.** `shell.nix` pins nixpkgs to `nixos-25.05` and brings in
Quarto and Lychee. It is pinned intentionally — the quarto/pandoc pair
on newer nixpkgs channels is currently broken (see [Known issue](#known-issue)).

```sh
nix-shell                       # drop into a shell with quarto + lychee
quarto preview                  # live-reload on http://localhost:XXXX
quarto render                   # build static site into _site/
lychee --config config/lychee.toml _site README.md   # check links
```

**Without Nix.** Install Quarto (>= 1.4) from
<https://quarto.org/docs/get-started/> and (optionally) Lychee from
<https://github.com/lycheeverse/lychee>, then run the same `quarto` /
`lychee` commands.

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
Reproduced on a three-line `.qmd`. Filing this upstream is a TODO.
Meanwhile `shell.nix` pins `nixos-25.05` (quarto 1.7.30 + pandoc 3.6),
which renders cleanly.

## Parameters to edit

Search-and-replace these when you fork the template. Line numbers are
approximate.

| Where                    | What                              | Current placeholder                                |
|--------------------------|-----------------------------------|----------------------------------------------------|
| `_quarto.yml`            | Site title                        | `CS 101: Intro to Computer Science`                |
| `_quarto.yml`            | Site description                  | `Fall 2026 course website`                         |
| `_quarto.yml`            | `site-url`                        | `https://cu-cs-classes.github.io/course-template`   |
| `_quarto.yml`            | GitHub link in navbar             | `https://github.com/cu-cs-classes/course-template`  |
| `_quarto.yml`            | Footer copyright                  | `© 2026 Your Name`                                 |
| `index.qmd`              | Course title + term               | `CS 101…` / `Fall 2026`                            |
| `index.qmd`              | Instructor name and email         | `Prof. Jane Doe` / `jdoe@example.edu`              |
| `index.qmd`              | Meeting times and rooms           | Lecture / Lab / Office Hours rows                  |
| `syllabus.qmd`           | Description, objectives, grading  | Whole file                                         |
| `syllabus.qmd`           | Textbook                          | *Composing Programs*                               |
| `schedule.qmd`           | Week-by-week table                | Whole table                                        |
| `assignments.qmd`        | Exams and final project           | Static sections; problem sets live in `posts/`     |
| `posts/*.qmd`            | Individual weekly assignments     | Three sample problem sets                          |
| `resources.qmd`          | Software, books, help pointers    | Whole file                                         |

## References

Materials this template draws on:

- [Quarto — Website Basics](https://quarto.org/docs/websites/) — structure
  of `_quarto.yml`, navbar options, page layout.
- [Quarto — Publishing to GitHub Pages](https://quarto.org/docs/publishing/github-pages.html) —
  publishing approaches.
- [`quarto-dev/quarto-actions`](https://github.com/quarto-dev/quarto-actions) —
  the setup/render GitHub Actions used by the workflow.
- [`actions/deploy-pages`](https://github.com/actions/deploy-pages) — the
  official Pages deploy action.
- [Bootswatch cosmo](https://bootswatch.com/cosmo/) — the default theme.

## License

[Creative Commons Attribution 4.0 International](LICENSE) (CC BY 4.0).
You are free to share and adapt the template with attribution. For your
own course materials, replace this section with whatever license fits
(often CC BY / CC BY-SA for prose, MIT/Apache for code samples).
