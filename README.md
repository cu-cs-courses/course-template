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
├── _quarto.yml       # site config: navbar, theme, footer, site-url
├── index.qmd         # landing page: course info + announcements
├── contents/         # course content pages (edit these)
│   ├── syllabus.qmd
│   ├── schedule.qmd
│   ├── assignments.qmd
│   └── resources.qmd
├── syllabus.qmd → contents/syllabus.qmd      # render shims (symlinks)
├── schedule.qmd → contents/schedule.qmd
├── assignments.qmd → contents/assignments.qmd
├── resources.qmd → contents/resources.qmd
├── styles.css        # small CSS overlay on top of cosmo
└── .github/workflows/publish.yml  # render + deploy to Pages on push
```

Choices worth knowing:

- **Content in `contents/`, symlinks at the root.** Editors work in
  `contents/`; Quarto renders through the root-level symlinks so URLs
  stay flat (`/syllabus.html`, not `/contents/syllabus.html`). The
  `project.render` block in `_quarto.yml` restricts rendering to root
  `.qmd` files so `contents/` isn't rendered twice.
- **Navbar, not sidebar.** Five top-level pages read cleanly across the top;
  a sidebar suits book-length material.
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
lychee --config lychee.toml _site README.md   # check links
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
| `contents/syllabus.qmd`  | Description, objectives, grading  | Whole file                                         |
| `contents/syllabus.qmd`  | Textbook                          | *Composing Programs*                               |
| `contents/schedule.qmd`  | Week-by-week table                | Whole table                                        |
| `contents/assignments.qmd` | Problem sets, exams, project    | Whole file                                         |
| `contents/resources.qmd` | Software, books, help pointers    | Whole file                                         |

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

No license file is included. Add one appropriate to your course materials
(e.g. CC BY 4.0 for prose, MIT for code samples).
