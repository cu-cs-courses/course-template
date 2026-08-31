# Quizzes

One subdirectory per quiz, `qN-slug/`, holding whatever builds it: a generator
script, the file it emits, and notes on importing it into the LMS. The answer
key itself belongs in the course's class-plan file, not here, so that the plan
and the key cannot drift.

**Nothing in this directory may reach the built site.** The repo is private,
but the Pages site built from it is public, and a quiz carries an answer key.
Three things keep it out, and only the third is a check rather than a habit:

- `project.render` in `_quarto.yml` is `**/*.qmd`, so nothing here becomes a
  page.
- Nothing links here, so Quarto has no reason to copy it.
- **`make render` fails the build if `_site/quizzes/` exists.** Quarto copies
  any file a page *links to* into `_site` regardless of `project.render`, so a
  single stray link would publish a key. A `resources:` exclusion does not
  override that — it was tried, and a linked canary CSV still shipped.

So: do not link to anything in here from a `.qmd`. If the guard fires, find the
link and delete it rather than silencing the guard.
