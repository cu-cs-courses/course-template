-- The deadline chip at the top of an assignment page.
--
-- Injected rather than written into the page, because the point is the error
-- below: a page in assignments/ with no `due:` stops the render, so an
-- assignment that forgets its deadline fails `make check` instead of
-- publishing without one. A shortcode could only ever check the pages that
-- remembered to call it, which is the wrong half — an assignment written from
-- older muscle memory simply never ran it and shipped silently undated.
--
-- The date is read from the page's own front matter. Quarto merges that
-- underneath the page's assignments.yml entry, so one date written here also
-- reaches the table on assignments.qmd and the "next due" block on the home
-- page, with no second copy to drift. A handout has no page to hold a date and
-- keeps its own in the YAML; nothing here applies to it.

-- Only assignments/<slug>.qmd, never assignments/<slug>/<page>.qmd: the pages
-- belonging to an assignment are rubrics and notes, which have no deadline of
-- their own and must not be forced to invent one.
local function is_assignment_page()
  local root, file = quarto.project.directory, quarto.doc.input_file
  if not (root and file) then return false end
  return file:sub(1, #root + 1) == root .. "/"
    and file:sub(#root + 2):match("^assignments/[^/]+%.qmd$") ~= nil
end

-- Formatted here rather than through os.date: `due` is a plain calendar date,
-- and routing it through a timestamp reintroduces exactly the UTC-offset shift
-- that quoting the date in the first place is there to avoid.
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun",
                 "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

local function format_date(iso)
  local y, m, d = iso:match("^(%d%d%d%d)-(%d%d)-(%d%d)$")
  if not y then
    error("due: expected a quoted YYYY-MM-DD date, got '" .. iso .. "'")
  end
  return string.format("%s %d, %s", MONTHS[tonumber(m)], tonumber(d), y)
end

function Pandoc(doc)
  if not is_assignment_page() then return nil end

  if doc.meta.due == nil then
    error("due: " .. quarto.doc.input_file:match("[^/]+$") ..
          " is an assignment page with no `due:` in its front matter")
  end

  local chip = pandoc.Span(
    pandoc.Inlines({ pandoc.Str("Due " .. format_date(pandoc.utils.stringify(doc.meta.due))) }),
    pandoc.Attr("", { "assignment-due" }))
  doc.blocks:insert(1, pandoc.Para(pandoc.Inlines({ chip })))
  return doc
end
