-- {{< meetings >}} — the course's meeting time, or one line per section.
--
-- Reads the `meetings:` block in _quarto.yml, which is either a single
-- `class:` time or a `sections:` list of `tag:`/`when:` pairs. A shortcode is
-- what makes the list case possible at all: {{< meta >}} resolves one scalar
-- and cannot loop.
--
-- Returns inlines, never blocks. A block return spliced into a list item gets
-- flattened, and the sections then run together on one line; inlines with
-- LineBreak between them also keep the Course info list tight, where an
-- indented block would force blank lines between every bullet.

-- The test is pandoc.utils.type and not `.t`, which is nil on a metadata value:
-- a quoted scalar is Inlines and a `|` scalar is Blocks. Reading `.t` sent both
-- to stringify, which silently dropped any markdown in the string.
local function to_inlines(value)
  local kind = pandoc.utils.type(value)
  if kind == "Inlines" then
    return value
  elseif kind == "Blocks" then
    return pandoc.utils.blocks_to_inlines(value)
  else
    return pandoc.Inlines({ pandoc.Str(pandoc.utils.stringify(value)) })
  end
end

-- ─── Reading assignments.yml ────────────────────────────────────────────────
--
-- Everything below is for {{< assignment >}}, and it reaches its data by
-- opening files rather than through `metadata-files:` the way {{< reading >}}
-- does. Two things force that, and both are worth knowing before anyone
-- "fixes" it:
--
--   • assignments.yml cannot be a metadata file. Quarto rejects one whose top
--     level is an array — "YAML value must be an object" — and stops the whole
--     render. The listings on assignments.qmd and index.qmd need exactly that
--     array; given a mapping they emit one empty row instead. Wrapping the
--     list under a key would trade one breakage for two, and keeping a second
--     copy of it under config/ would be precisely the rot this shortcode
--     exists to prevent.
--   • A draft is only visible in the file anyway. An assignment with a page
--     carries `draft: true` in that page's front matter, and a filter running
--     over the schedule cannot see another document's metadata at any price.

local function read_file(path)
  local handle = io.open(path, "r")
  if handle == nil then
    return nil
  end
  local text = handle:read("a")
  handle:close()
  return text
end

-- Resolved against the project root, because a shortcode runs with the
-- *document's* directory as its cwd: called from assignments/a1-flags.qmd, a
-- bare "assignments.yml" would be looked for inside assignments/.
local function project_file(relative)
  return (quarto.project.directory or ".") .. "/" .. relative
end

-- pandoc's Lua has no YAML parser, but pandoc's markdown reader has one: text
-- handed to it as a metadata block comes back parsed. That is a real parse
-- rather than a match over lines, which matters here — assignments/a5-trees.qmd
-- explains `draft: false` inside a comment in its own front matter, and any
-- line-wise search for the key would believe it.
local function parse_yaml(text)
  return pandoc.read("---\n" .. text .. "\n---\n", "markdown").meta
end

-- YAML `true` arrives as a Lua boolean; a quoted "true" would arrive as
-- inlines. Both mean drafted. No key at all means active — there is no
-- `draft: false` anywhere in this template, so absence is the normal case.
local function is_true(value)
  if value == nil or value == false then
    return false
  end
  if value == true then
    return true
  end
  return pandoc.utils.stringify(value) == "true"
end

local function is_url(path)
  return path:match("^%a[%w+.-]*:") ~= nil
end

-- The number an entry answers to. It is read off the file name, so
-- assignments/a7-graphs.qmd is A7 and nothing has to repeat the number. A
-- handout has no file name to read — `path:` is somebody else's URL, whose
-- shape promises nothing, and a1-recursion.pdf sitting under a /2024/ prefix
-- would be read wrong — so its number comes from the "Assignment 4" that opens
-- the `title:` such an entry has to spell out anyway.
local function entry_id(entry)
  local path = entry.path and pandoc.utils.stringify(entry.path) or ""
  local number
  if path ~= "" and not is_url(path) then
    number = (path:match("([^/]+)$") or ""):match("^a(%d+)%-")
  else
    number = pandoc.utils.stringify(entry.title or ""):match("^Assignment%s+(%d+)")
  end
  return number and ("a" .. number) or nil
end

-- assignments.yml as { a1 = <entry>, … }, read once and kept: a schedule names
-- most of a term's assignments, and re-reading the file per reference would be
-- one open per "A1" on the page.
local assignment_index = nil

local function assignments()
  if assignment_index ~= nil then
    return assignment_index
  end

  local path = project_file("assignments.yml")
  local text = read_file(path)
  if text == nil then
    error("assignment: cannot read " .. path)
  end

  -- A YAML block sequence may sit at its key's own indentation, so the file
  -- goes underneath `assignments:` exactly as written — nothing is
  -- re-indented, and a syntax error still reports the file's own line number.
  local entries = parse_yaml("assignments:\n" .. text).assignments or {}

  assignment_index = {}
  for _, entry in ipairs(entries) do
    local id = entry_id(entry)
    -- An entry that yields no number — a final project, an ungraded handout —
    -- is simply not referenceable. Raising here instead would fail every page
    -- in the site over an assignment nobody links to.
    if id ~= nil then
      if assignment_index[id] ~= nil then
        error("assignment: assignments.yml has two entries numbered " ..
              id:upper() .. "; one of them would silently win")
      end
      assignment_index[id] = entry
    end
  end
  return assignment_index
end

-- For the error message, so a bad reference names its alternatives. Sorted on
-- the number, or A10 would land between A1 and A2.
local function known_labels()
  local ids = {}
  for id, _ in pairs(assignments()) do
    ids[#ids + 1] = id
  end
  table.sort(ids, function(a, b) return tonumber(a:sub(2)) < tonumber(b:sub(2)) end)
  for i, id in ipairs(ids) do
    ids[i] = id:upper()
  end
  return ids
end

-- ─── Rendering one reading ──────────────────────────────────────────────────
--
-- Split out of {{< reading >}} so that {{< week >}} can render the same thing
-- inside a bullet, and so that a reading named in a week's prose looks like
-- one named on its own line.

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun",
                 "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

local function format_date(iso, what)
  local y, m, d = iso:match("^(%d%d%d%d)-(%d%d)-(%d%d)$")
  if y == nil then
    error(what .. ": '" .. iso .. "' is not a quoted YYYY-MM-DD date")
  end
  return string.format("%s %d, %s", MONTHS[tonumber(m)], tonumber(d), y)
end

-- ─── Dates as prose ─────────────────────────────────────────────────────────
--
-- format_date above is the table-cell spelling, "Sep 24, 2026". A sentence on
-- a page wants "Thursday, September 24", and the schedule's bullets have always
-- said "Thursday 09/24". All three come from one parse. The weekday is
-- arithmetic (Sakamoto's congruence) rather than os.date, for the reason
-- assignment-due.lua gives: a calendar date routed through a timestamp can
-- shift by a day west of Greenwich.
local LONG_MONTHS = { "January", "February", "March", "April", "May", "June",
                      "July", "August", "September", "October", "November",
                      "December" }
local WEEKDAYS = { "Sunday", "Monday", "Tuesday", "Wednesday", "Thursday",
                   "Friday", "Saturday" }

-- 0 for Sunday through 6 for Saturday.
local function weekday_of(y, m, d)
  local offsets = { 0, 3, 2, 5, 0, 3, 5, 1, 4, 6, 2, 4 }
  local yy = m < 3 and y - 1 or y
  return (yy + yy // 4 - yy // 100 + yy // 400 + offsets[m] + d) % 7
end

local function calendar(iso, what)
  local y, m, d = iso:match("^(%d%d%d%d)-(%d%d)-(%d%d)$")
  if y == nil then
    error(what .. ": '" .. iso .. "' is not a quoted YYYY-MM-DD date")
  end
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  return { y = y, m = m, d = d, weekday = WEEKDAYS[weekday_of(y, m, d) + 1] }
end

-- "Thursday, September 24": a date inside a sentence.
local function long_date(iso, what)
  local c = calendar(iso, what)
  return string.format("%s, %s %d", c.weekday, LONG_MONTHS[c.m], c.d)
end

-- "Thursday 09/24": the schedule's own spelling for its bullets.
local function short_date(iso, what)
  local c = calendar(iso, what)
  return string.format("%s %02d/%02d", c.weekday, c.m, c.d)
end

-- A reading's entry, its book's label (nil for a reading in no book) and its
-- URL ("" for none): what the full form below and the schedule table's short
-- one are both made of.
local function reading_parts(id, meta)
  local readings = meta.readings or {}
  local entry = (readings.items or {})[id]
  if entry == nil then
    error("reading: no entry '" .. id .. "' in config/readings.yml")
  end
  if entry.title == nil then
    error("reading: entry '" .. id .. "' has no `title:`")
  end

  local label, url = nil, ""
  if entry.book ~= nil then
    local key = pandoc.utils.stringify(entry.book)
    local book = (readings.books or {})[key]
    if book == nil then
      error("reading: entry '" .. id .. "' names a book '" .. key ..
            "' that config/readings.yml does not define")
    end
    label = pandoc.utils.stringify(book.label)
    url = book.base and pandoc.utils.stringify(book.base) or ""
  end
  if entry.href ~= nil then
    url = url .. pandoc.utils.stringify(entry.href)
  end
  return entry, label, url
end

local function render_reading(id, meta)
  local entry, label, url = reading_parts(id, meta)
  local out = pandoc.Inlines({})

  if label ~= nil then
    out:insert(pandoc.Strong(pandoc.Inlines({ pandoc.Str("[" .. label .. "]") })))
    out:insert(pandoc.Space())
  end

  if entry.section ~= nil then
    out:insert(pandoc.Str(pandoc.utils.stringify(entry.section)))
    out:insert(pandoc.Str(" — "))
  end
  out:extend(to_inlines(entry.title))

  -- Resolving to no URL is an answer, not an error. A paper book has no
  -- section page, so hanging its section number off the publisher's front
  -- door promises something that is not there, and the reader clicks it
  -- once. The label and the number *are* the reference: which book, and
  -- where in it.
  if url == "" then
    return out
  end

  return pandoc.Link(out, url)
end

-- Both renderers above return a Link when the thing has a URL and bare Inlines
-- when it does not — a book with no `base:`, which is how a paper book has to
-- render. A shortcode may return either, so nothing noticed until a caller
-- tried to splice one into a line it was building: an Inlines put through
-- `insert` becomes a single list element, and the Plain around it then holds a
-- list where an Inline belongs. 230's [YL] is the entry with no URL.
local function inlines_of(x)
  if pandoc.utils.type(x) == "Inline" then
    return pandoc.Inlines({ x })
  end
  return pandoc.Inlines(x)
end

-- A reading named in config/schedule.yml is either an id from readings.yml or
-- a `title:`/`href:` pair written out on the spot. The second form is what
-- will let 100 and 115 — whose readings are videos, podcasts and articles that
-- belong to no book — use the same file without a migration first.
--
-- The test is pandoc.utils.type again, not `.t`: a metadata map arrives as a
-- plain Lua table, so `.t` is nil and every written-out reading fell through
-- to the id branch, where stringify welded its title and href into one
-- nonexistent id. Nothing in the three courses uses this form, so only the
-- template's example data ever ran it.
local function render_reading_item(item, meta)
  if pandoc.utils.type(item) == "table" then
    if item.title == nil then
      error("week: a reading written out in config/schedule.yml needs a `title:`")
    end
    local label = to_inlines(item.title)
    if item.href == nil then
      return inlines_of(label)
    end
    return inlines_of(pandoc.Link(label, pandoc.utils.stringify(item.href)))
  end
  return inlines_of(render_reading(pandoc.utils.stringify(item), meta))
end

local function render_assignment(id)
  local entry = assignments()[id]
  if entry == nil then
    error("assignment: no " .. id:upper() .. " in assignments.yml, which has " ..
          table.concat(known_labels(), ", "))
  end

  local label = pandoc.Inlines({ pandoc.Str(id:upper()) })
  local path = entry.path and pandoc.utils.stringify(entry.path) or ""
  if path == "" then
    error("assignment: the entry for " .. id:upper() ..
          " in assignments.yml has no `path:`")
  end

  if is_true(entry.draft) then
    return label
  end
  if is_url(path) then
    return pandoc.Link(label, path)
  end

  local page = read_file(project_file(path))
  if page == nil then
    error("assignment: " .. id:upper() .. " points at '" .. path ..
          "', which is not a file in this project")
  end
  -- Front matter only. Reading the whole page would parse an assignment's
  -- worth of prose to answer a yes/no question, and would run its
  -- {{< due >}} through a second reader on the way.
  local front_matter = page:match("^%-%-%-\r?\n(.-)\r?\n%-%-%-%s*\r?\n")
  if front_matter ~= nil and is_true(parse_yaml(front_matter).draft) then
    return label
  end

  -- Rooted, so the same call works from a page in a subdirectory as well as
  -- from the schedule; Quarto rewrites the .qmd to the built .html.
  return pandoc.Link(label, "/" .. path)
end

-- ─── The dates a term is made of ────────────────────────────────────────────
--
-- An assignment's `published:`, `due:` and `presented:` live on its entry in
-- assignments.yml; an exam's `held:` lives on its entry in config/exams.yml.
-- The pages carry the text and nothing that changes between runs of the
-- course, so the next run edits two YAML files and no page — Artem,
-- 2026-09-25: "ideally, during the next run of the course, i'd change the file
-- with metadata and not the assignment file". Everything that says a date —
-- the schedule's bullets, the home page's cards, a sentence on a page — reads
-- it from the entry through the helpers below. A page's own front matter is
-- read only for a key its entry lacks, which is how a course that has not
-- moved its dates yet still renders. (`held`, not `date`: Quarto reserves
-- `date`, rewrites it into prose before any filter runs, and prints it under
-- the title as "Published".)
local function page_meta(relative, what)
  local page = read_file(project_file(relative))
  if page == nil then
    error(what .. ": '" .. relative .. "' is not a file in this project")
  end
  local front = page:match("^%-%-%-\r?\n(.-)\r?\n%-%-%-%s*\r?\n")
  if front == nil then
    error(what .. ": '" .. relative .. "' has no front matter")
  end
  return parse_yaml(front)
end

-- The keys that describe a thing across a term: entry first, page second.
local function merged(entry, page)
  local out = {}
  for _, key in ipairs({ "published", "due", "presented", "updated", "held",
                         "starts", "ends", "title", "description", "draft" }) do
    if entry[key] ~= nil then
      out[key] = entry[key]
    elseif page ~= nil and page[key] ~= nil then
      out[key] = page[key]
    end
  end
  return out
end

-- An assignment's dates and text. A handout's entry carries everything it
-- has; a page's entry carries the dates and the page carries the text.
local function assignment_meta(id, what)
  local entry = assignments()[id]
  if entry == nil then
    error(what .. ": no " .. id:upper() .. " in assignments.yml, which has " ..
          table.concat(known_labels(), ", "))
  end
  local path = entry.path and pandoc.utils.stringify(entry.path) or ""
  local page = nil
  if path ~= "" and not is_url(path) then
    page = page_meta(path, what)
  end
  return merged(entry, page)
end

-- The page being rendered, spelled the way its entry spells it.
local function current_path()
  local root, file = quarto.project.directory, quarto.doc.input_file
  if root and file and file:sub(1, #root + 1) == root .. "/" then
    return file:sub(#root + 2)
  end
  return nil
end

-- This page's own entry in assignments.yml, over its front matter.
local function current_assignment(meta, what)
  local here = current_path()
  for _, entry in pairs(assignments()) do
    local path = entry.path and pandoc.utils.stringify(entry.path) or ""
    if path == here then
      return merged(entry, meta)
    end
  end
  error(what .. ": " .. (here or "this page") .. " has no entry in assignments.yml")
end

-- config/exams.yml — `- path: exams/m1.qmd` with `held:` — read once and
-- kept, keyed by path because that is what the schedule names and what a
-- page knows about itself. Optional: a course with no exam yet has no file.
local exam_index = nil

local function exams()
  if exam_index ~= nil then
    return exam_index
  end
  exam_index = {}
  local text = read_file(project_file("config/exams.yml"))
  if text ~= nil then
    for _, entry in ipairs(parse_yaml("exams:\n" .. text).exams or {}) do
      local path = entry.path and pandoc.utils.stringify(entry.path) or ""
      if path ~= "" then
        exam_index[path] = entry
      end
    end
  end
  return exam_index
end

-- An exam by the name of its page under exams/: the entry's `held:` over the
-- page's `title:` and `description:`. Returns the path too, for the link.
local function exam_meta(id, what)
  local path = "exams/" .. id .. ".qmd"
  return merged(exams()[path] or {}, page_meta(path, what)), path
end

local function current_exam(meta, what)
  local here = current_path()
  if here == nil then
    error(what .. ": cannot tell which page this is")
  end
  return merged(exams()[here] or {}, meta)
end

local function meta_date(meta, key, what)
  if meta[key] == nil then
    error(what .. ": no `" .. key .. ":` in the front matter")
  end
  return pandoc.utils.stringify(meta[key])
end

-- Defined further down, with the schedule prose it belongs to; declared here
-- so the derived line below can expand a note that names an assignment.
local expand_line

-- `assignment: a4` and `presentation: a4` in config/schedule.yml: the line is
-- written here from the entry's dates rather than typed beside them. A
-- mapping adds a qualification after the date —
--
--   presentation:
--     assignment: a3
--     note: two students
--
-- — and the prose form still works, for a week with something else to say.
local function assignment_ref(value)
  if pandoc.utils.type(value) == "table" then
    local id = value.assignment and pandoc.utils.stringify(value.assignment)
    if id ~= nil and id:match("^a%d+$") then
      return id, value.note
    end
    return nil
  end
  local id = pandoc.utils.stringify(value)
  if id:match("^a%d+$") then
    return id, nil
  end
  return nil
end

local function derived_line(field, value, week_id, meta)
  local id, note = assignment_ref(value)
  local what = "week " .. week_id .. " " .. field
  local dates = assignment_meta(id, what)
  local line = inlines_of(render_assignment(id))
  if field == "assignment" then
    line:insert(pandoc.Str(
      " out " .. short_date(meta_date(dates, "published", what), what) ..
      ", due " .. short_date(meta_date(dates, "due", what), what)))
  else
    line:insert(pandoc.Str(
      " on " .. short_date(meta_date(dates, "presented", what), what)))
  end
  if note ~= nil then
    -- Through expand_line, not to_inlines: a `{{< assignment >}}` in the
    -- note was swapped for a placeholder when the file was read, and this is
    -- what swaps it back.
    line:insert(pandoc.Str(", "))
    line:extend(expand_line(note, meta))
  end
  line:insert(pandoc.Str("."))
  return line
end

-- `exam:` in config/schedule.yml is either the block it has always been —
-- `title:`, `due:`, `note:` — or the name of a page under exams/, `exam: m1`,
-- in which case the page's `title:` and `description:` and its entry's
-- `held:` are the block, and the line and the card both link to the page.
-- Prose and "None" pass through untouched.
local function exam_block(value, week_id)
  if value == nil or pandoc.utils.type(value) == "table" then
    return value
  end
  local id = pandoc.utils.stringify(value)
  local path = "exams/" .. id .. ".qmd"
  if id:match("^[%w-]+$") == nil or read_file(project_file(path)) == nil then
    return value
  end
  local what = "week " .. week_id .. " exam"
  local exam = exam_meta(id, what)
  local starts = exam.starts and pandoc.utils.stringify(exam.starts) or nil
  local ends = exam.ends and pandoc.utils.stringify(exam.ends) or nil
  if (starts == nil) ~= (ends == nil) then
    error(what .. ": `" .. path .. "` has one of `starts:` and `ends:` but not both")
  end
  for _, t in ipairs({ starts, ends }) do
    if t:match("^%d%d:%d%d$") == nil then
      error(what .. ": `" .. path .. "`'s hours are \"" .. t .. "\", not HH:MM")
    end
  end
  return { title = exam.title, due = meta_date(exam, "held", what),
           note = exam.description, href = "/" .. path,
           starts = starts, ends = ends }
end

-- ─── Prose carried in config/schedule.yml ───────────────────────────────────
--
-- `pretext:` and `posttext:` are markdown, and they name readings and
-- assignments the same way the schedule always has. Quarto does not re-scan a
-- shortcode's own output, so a {{< reading >}} left in that text would reach
-- the page as four literal words. Expanding it here is what keeps the prose
-- and the bullets above it referring to the same catalogue.
--
-- The call is swapped for a placeholder in the *raw file text*, before the YAML
-- is parsed at all, and the placeholder is swapped for real inlines afterwards
-- by walking the parsed tree.
--
-- Doing it that early is what preserves paragraphs. The obvious alternative —
-- stringify the prose and re-read it as markdown — silently welds a `|` block
-- scalar's paragraphs into one, because stringify concatenates without the
-- blank line. Letting pandoc parse the prose once, as part of the YAML, keeps
-- the structure the author wrote.
--
-- Building a markdown link out of the reading's label instead cannot work at
-- all: a label is "**[DIS]** 16.2 — Title", and those brackets end the link
-- text early.

local slot_calls, slot_n = {}, 0

local function stash_shortcodes(text)
  local function stash(kind)
    return function(id)
      slot_n = slot_n + 1
      local key = "wkslot" .. slot_n .. "wkslot"
      slot_calls[key] = { kind = kind, id = id }
      return key
    end
  end
  text = text:gsub("{{<%s*reading%s+([^%s>]+)%s*>}}", stash("reading"))
  text = text:gsub("{{<%s*assignment%s+([^%s>]+)%s*>}}", stash("assignment"))
  return text
end

local function slot_filter(meta)
  return {
    Str = function(str)
      -- Trailing punctuation sticks to the placeholder, because pandoc splits
      -- a Str on whitespace and nothing else: "…>}}." arrives as one word.
      local key, tail = str.text:match("^(wkslot%d+wkslot)(.*)$")
      local call = key and slot_calls[key]
      if call == nil then
        return nil
      end
      local out = pandoc.Inlines({})
      if call.kind == "reading" then
        out:extend(inlines_of(render_reading(call.id, meta)))
      else
        out:extend(inlines_of(render_assignment(call.id:lower())))
      end
      if tail ~= "" then
        out:insert(pandoc.Str(tail))
      end
      return out
    end,
  }
end

-- A multi-paragraph field — `pretext:`, `posttext:` — as Blocks.
--
-- The test is pandoc.utils.type and not `.t`, which is nil on both forms: a
-- quoted scalar arrives as Inlines and a `|` scalar as Blocks. Reading `.t`
-- sent every quoted string down the Blocks branch, where pandoc coerced each
-- Inline into a Plain of its own and blocks_to_inlines then separated them with
-- LineBreak — a one-line field printed one word per line.
local function expand_prose(value, meta)
  local blocks
  if pandoc.utils.type(value) == "Blocks" then
    blocks = value
  elseif pandoc.utils.type(value) == "Inlines" then
    blocks = pandoc.Blocks({ pandoc.Plain(value) })
  else
    blocks = pandoc.Blocks({ pandoc.Plain(pandoc.Inlines({
      pandoc.Str(pandoc.utils.stringify(value)) })) })
  end
  return blocks:walk(slot_filter(meta))
end

-- A one-line field — the text after "Assignment:", "Quiz:" — as Inlines.
--
-- Through the block walk and back rather than walking the inlines directly:
-- Inlines:walk stops after the first element the filter replaces with a list,
-- so a line naming two assignments expanded the first and printed the second's
-- placeholder. Blocks:walk has no such limit, and a `|` scalar arrives as
-- MetaBlocks anyway.
expand_line = function(value, meta)
  return pandoc.utils.blocks_to_inlines(expand_prose(value, meta))
end

-- `quiz:` and `exam:` in either of their two forms, as the text after the
-- label.
--
-- One line of free markdown — "None", or the thing named in prose — or a
-- mapping carrying `due:`, which is what puts it in the home page's "next due"
-- block. The rule is the one `readings:` already follows: structured exactly
-- when the home page has to read it, and free markdown when it is only
-- display. "None" is why the string form has to survive — a week with no quiz
-- says so, and that is not a date.
--
-- Both fields share this because they are the same shape and differ only in
-- weight; `field` names the one being read so the error says which line to fix.
local function dated_line(value, week_id, meta, field)
  if pandoc.utils.type(value) ~= "table" then
    return expand_line(value, meta)
  end
  if value.title == nil or value.due == nil then
    error("week " .. week_id .. ": a `" .. field ..
          ":` written as a block needs both `title:` and `due:`")
  end
  local line = to_inlines(value.title)
  if value.href ~= nil then
    line = pandoc.Inlines({ pandoc.Link(line, value.href) })
  end
  line:insert(pandoc.Str(", " .. format_date(pandoc.utils.stringify(value.due),
                                             "week " .. week_id .. " " .. field)))
  if value.note ~= nil then
    line:insert(pandoc.Str(" — "))
    line:extend(expand_line(value.note, meta))
  end
  return line
end

-- ─── Reading config/schedule.yml ────────────────────────────────────────────
--
-- Opened rather than merged through `metadata-files:`, for the reason
-- assignments.yml is: Quarto rejects a metadata file whose top level is an
-- array, and a bare list is what makes a week one movable block.

local week_index = nil

local function weeks()
  if week_index ~= nil then
    return week_index
  end

  local path = project_file("config/schedule.yml")
  local text = read_file(path)
  if text == nil then
    error("week: cannot read " .. path)
  end

  local entries = parse_yaml("weeks:\n" .. stash_shortcodes(text)).weeks or {}

  week_index = {}
  for _, entry in ipairs(entries) do
    if entry.week == nil then
      error("week: an entry in config/schedule.yml has no `week:` number")
    end
    local id = pandoc.utils.stringify(entry.week)
    if week_index[id] ~= nil then
      error("week: config/schedule.yml has two entries for week " .. id ..
            "; one of them would silently win")
    end
    week_index[id] = entry
  end
  return week_index
end

-- A week's readings, plus whether they are alternatives rather than a plain
-- list. Shared by {{< week >}} and {{< next-due-schedule >}} so the home page
-- shows the reading itself rather than a second description of it that can
-- drift from the schedule's.
--
-- The two cases return different things, which is the point. `items:` is an
-- "and" and comes back as Inlines to run on after the label, comma-separated:
-- a bullet per section turns three sections into three tasks and costs four
-- lines to say what fits on one. `alternatives:` is an "either", the shape
-- 230's parallel textbooks need and 240 uses for its Java and Python tracks,
-- and there a bullet each is what makes them read as a choice rather than a
-- sequence. A group may name itself with `label:`.
local function reading_items_line(items, meta)
  local line = pandoc.Inlines({})
  for i, item in ipairs(items or {}) do
    if i > 1 then
      line:insert(pandoc.Str(", "))
    end
    line:extend(render_reading_item(item, meta))
  end
  return line
end

local function reading_body(readings, meta)
  if readings.alternatives ~= nil then
    local sub = pandoc.List({})
    for _, alt in ipairs(readings.alternatives) do
      local line = pandoc.Inlines({})
      if alt.label ~= nil then
        line:extend(to_inlines(alt.label))
        line:insert(pandoc.Str(": "))
      end
      line:extend(reading_items_line(alt.items, meta))
      sub:insert(pandoc.Blocks({ pandoc.Plain(line) }))
    end
    return pandoc.BulletList(sub), true
  end

  return reading_items_line(readings.items, meta), false
end

-- Every week carrying a dated reading or a dated quiz, soonest first. Used by
-- {{< next-due-schedule >}} on the home page. A week can contribute both, and
-- on different days: the reading is due before a class and the quiz is written
-- in one.
local function schedule_deadlines(meta)
  local out = {}
  for _, entry in pairs(weeks()) do
    local id = pandoc.utils.stringify(entry.week)
    local topic = entry.topic and pandoc.utils.stringify(entry.topic) or ""

    local readings = entry.readings
    if readings ~= nil and readings.due ~= nil then
      local due = pandoc.utils.stringify(readings.due)
      format_date(due, "week " .. id .. " reading")
      out[#out + 1] = { kind = "reading", due = due, week = id, topic = topic,
                        readings = readings }
    end

    for _, field in ipairs({ "quiz", "exam" }) do
      local sat = entry[field]
      if field == "exam" then
        sat = exam_block(sat, id)
      end
      if pandoc.utils.type(sat) == "table" and sat.due ~= nil then
        local due = pandoc.utils.stringify(sat.due)
        format_date(due, "week " .. id .. " " .. field)
        out[#out + 1] = { kind = field, due = due, week = id, topic = topic,
                          sat = sat }
      end
    end
  end
  -- A reading and the quiz on it fall on the same day, and table.sort is not
  -- stable, so an unspecified tie would reorder the two for no visible reason.
  -- Reading first: it is the half you do before turning up.
  local rank = { reading = 1, exam = 2, quiz = 3 }
  table.sort(out, function(a, b)
    if a.due ~= b.due then
      return a.due < b.due
    end
    return rank[a.kind] < rank[b.kind]
  end)
  return out
end

-- The class's start and end as "HH:MM", read off `meetings: class:` — or the
-- first section's `when:` — so "MW 2–3:50 PM, Sutliff 105" is 14:00 and
-- 15:50. The home page's "next due" block turns a reading's day into the
-- moment the class it is due before begins, and a quiz's or an exam's into
-- the moment that class ends; without this, a reading due before Wednesday's
-- class still showed as coming up on Wednesday evening (Artem, 2026-10-14).
-- scripts/fetch.py reads the same string the same way for its own clock;
-- keep the two in step. nil when no time can be read, and the block then
-- counts whole days, as it did before.
local function class_times(meta)
  local m = meta.meetings or {}
  local text = m["class"]
  if text == nil and m.sections ~= nil and m.sections[1] ~= nil then
    text = m.sections[1].when
  end
  if text == nil then
    return nil
  end
  -- Lua patterns see bytes, and the dash in the string is usually the
  -- three-byte en dash, so it is folded to a hyphen before matching.
  text = pandoc.utils.stringify(text):gsub("–", "-"):gsub("—", "-")
  local h1, m1, h2, m2, meridiem =
    text:match("(%d%d?):?(%d?%d?)%s*%-%s*(%d%d?):?(%d?%d?)%s*([AaPp]?[Mm]?)")
  if h1 == nil then
    return nil
  end
  h1, h2 = tonumber(h1), tonumber(h2)
  m1 = m1 ~= "" and tonumber(m1) or 0
  m2 = m2 ~= "" and tonumber(m2) or 0
  meridiem = meridiem:upper()
  if meridiem == "AM" or meridiem == "PM" then
    -- The end carries the AM or PM; the start shares it unless the hours
    -- wrap, as in "11:30–12:45 PM", where the start is in the morning.
    local pm = meridiem == "PM"
    local s12, e12 = h1 % 12, h2 % 12
    local start_pm = pm
    if s12 > e12 then
      start_pm = not pm
    end
    h1 = s12 + (start_pm and 12 or 0)
    h2 = e12 + (pm and 12 or 0)
  end
  return { start = string.format("%02d:%02d", h1, m1),
           finish = string.format("%02d:%02d", h2, m2) }
end

-- "08:00" and "10:00" as "8:00 to 10:00 AM", the way the exam pages write
-- an exam's hours; "AM" or "PM" once when both ends share it.
local function clock_range(starts, ends)
  local function part(t)
    local h, m = t:match("^(%d%d):(%d%d)$")
    h = tonumber(h)
    local half = h < 12 and "AM" or "PM"
    local h12 = h % 12 == 0 and 12 or h % 12
    return h12 .. ":" .. m, half
  end
  local a, ha = part(starts)
  local b, hb = part(ends)
  if ha == hb then
    return a .. " to " .. b .. " " .. hb
  end
  return a .. " " .. ha .. " to " .. b .. " " .. hb
end

-- One card in the "next due" block, matching what config/next-due.ejs emits
-- for an assignment. `data-kind` is what lets the script in that template show
-- the next of each kind rather than the next thing overall.
--
-- `title` may be nil, and is for a reading short enough to fit on one line:
-- there the readings *are* the title, and a title above them would name the
-- same thing twice.
local function next_due_card(kind, when, due, week_id, title, description, href, due_at,
                             hours)
  -- `when` is "Due" or "In class"; an exam held outside the class's hours has
  -- none, and its `hours` follow the date instead.
  local line = format_date(due, kind)
  if when ~= nil then
    line = when .. " " .. line
  end
  if hours ~= nil then
    line = line .. ", " .. hours
  end
  local card = pandoc.Blocks({
    pandoc.Div(pandoc.Plain(pandoc.Str(line)), pandoc.Attr("", { "next-due-date" })),
  })
  if title ~= nil then
    -- A card for a thing with a page of its own — an exam named by id — links
    -- there; the rest link to their week on the schedule.
    card:insert(pandoc.Div(
      pandoc.Plain(pandoc.Link(title, href or ("schedule.html#week-" .. week_id))),
      pandoc.Attr("", { "next-due-title" })))
  end
  card:insert(pandoc.Div(description, pandoc.Attr("", { "next-due-description" })))

  -- `data-due-at` is the moment the card's day really ends, when the course's
  -- meeting time is known; the script in config/next-due.ejs prefers it to the
  -- date. An assignment's card has none, since its day runs to midnight.
  local attrs = { { "data-due", due }, { "data-kind", kind } }
  if due_at ~= nil then
    attrs[#attrs + 1] = { "data-due-at", due_at }
  end
  return pandoc.Div(card, pandoc.Attr("", { "next-due-item" }, attrs))
end

-- ─── The term at a glance ───────────────────────────────────────────────────
--
-- {{< schedule-table >}}: a row a week, first week first, as course sites
-- elsewhere open their schedules. Artem, 2026-11-19: "the standard scheduling
-- table that many course sites on the internet have ... Columns: Week # (the
-- number hyperlinks to the section of this page with the full info on the
-- week), Topic (short and sweet), Days (will hold the links to the In-class
-- pages under the dates), Assignment ("AX, due M/D"), Readings". Newest first
-- was tried the same day and taken back: "reverse chronological makes sense
-- only for what's already passed". Every cell is read
-- from what the week's own section is made of, so the two cannot disagree,
-- and nothing in it is typed a second time:
--
--   • Days are the class days inside the week's `dates:`, the weekdays read
--     off `meetings:` the way class_times reads the hours. A day links to the
--     in-class page whose title carries its date, else to the exam page held
--     that day, else to nothing yet. A day in the week's `no-class:` says so.
--   • Topic is the week's `short-topic:`, or its `topic:` when that is short
--     already: the heading's topic is a sentence in some courses, and a
--     sentence makes a cell four lines high.
--   • Assignment is the one the week issues, as its bullet names it, with the
--     deadline off its entry; Readings are the week's, as section numbers.

-- Inlines that a narrow column must not break: an assignment and its
-- deadline, a book's label and its first section.
local function unbroken(inlines)
  return pandoc.Span(inlines, pandoc.Attr("", {}, { { "style", "white-space: nowrap" } }))
end

-- For the links the table makes: Quarto gives a link in a table `word-break:
-- break-word`, and on a phone that let the browser squeeze the Topic column
-- until "Linear arrays" broke as "Linea / r array / s".
local WHOLE_WORDS = pandoc.Attr("", {}, { { "style", "word-break: normal" } })

-- Where a narrow column may break a cell's text: after a clause, at the space
-- that follows a comma, a semicolon or a colon, and inside a clause only when
-- the clause is longer than PHRASE characters. A clause that short is a name
-- or a pair of words, and breaking it read badly: "Progress Exam / 2", and
-- with the number bound, "Graphics; Progress / Exam 2" (Artem, 2026-11-19:
-- "now it wraps after Progress which also doesn't look nice"). Longer clauses
-- may still break, or the Topic column would grow too wide for a phone. A
-- token of one or two characters is bound to the word before it whatever the
-- clause. Every text the table writes goes through this, links included, as
-- no-break spaces; scripts/schedule-table-check.mjs checks both rules.
local PHRASE = 20

local function bind_phrases(inlines)
  return pandoc.Inlines(inlines):walk({
    -- Every link in the cell keeps whole words, wherever it was made: a
    -- reading written out in schedule.yml comes through render_reading_item,
    -- which knows nothing of tables.
    Link = function(link)
      link.attributes.style = "word-break: normal"
      return link
    end,
    Inlines = function(list)
      local out = pandoc.Inlines({})
      for _, el in ipairs(list) do
        out:insert(el)
      end
      -- The clauses, as ranges of indexes between the spaces a line may
      -- break at; a LineBreak ends one too.
      local function breakable(i)
        local before = out[i - 1]
        return out[i].t == "Space" and before ~= nil and before.t == "Str"
               and before.text:match("[,;:]$") ~= nil
      end
      local start = 1
      for i = 1, #out + 1 do
        if i > #out or breakable(i) or out[i].t == "LineBreak" then
          local clause = pandoc.Inlines({})
          for j = start, i - 1 do
            clause:insert(out[j])
          end
          if utf8.len(pandoc.utils.stringify(clause)) <= PHRASE then
            for j = start, i - 1 do
              if out[j].t == "Space" then
                out[j] = pandoc.Str("\u{A0}")
              end
            end
          end
          start = i + 1
        end
      end
      for i, el in ipairs(out) do
        local next_ = out[i + 1]
        if el.t == "Space" and not breakable(i) and next_ ~= nil and next_.t == "Str"
           and utf8.len(next_.text) <= 2 then
          out[i] = pandoc.Str("\u{A0}")
        end
      end
      return out
    end,
  })
end

-- The weeks the page being rendered gives a section, read off its own
-- {{< week N >}} calls. The table links a topic only to a section that is
-- there: a week sketched in config/schedule.yml before it is planned, dates
-- and topic for the table and no call on the page yet, is plain text. A
-- comment on the page names the shortcode in prose, so it is not counted.
local function weeks_on_page()
  local text = quarto.doc.input_file and read_file(quarto.doc.input_file) or ""
  local found = {}
  for id in text:gmatch("{{<%s*week%s+(%d+)%s*>}}") do
    found[id] = true
  end
  return found
end

local DAY_CODES = { Su = 0, M = 1, Tu = 2, W = 3, Th = 4, F = 5, Sa = 6,
                    T = 2, R = 4 }
local SHORT_WEEKDAYS = { "Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat" }

-- The weekdays the class meets, as a set of 0 (Sunday) to 6, read off the
-- letters that open `meetings: class:` — "MW", "TuTh", "MWF" — or the first
-- section's `when:`. nil when there are none to read.
local function meeting_days(meta)
  local m = meta.meetings or {}
  local text = m["class"]
  if text == nil and m.sections ~= nil and m.sections[1] ~= nil then
    text = m.sections[1].when
  end
  local letters = text and pandoc.utils.stringify(text):match("^%s*(%a+)")
  if letters == nil then
    return nil
  end
  local set, i = {}, 1
  while i <= #letters do
    local two, one = letters:sub(i, i + 1), letters:sub(i, i)
    if #two == 2 and DAY_CODES[two] ~= nil then
      set[DAY_CODES[two]], i = true, i + 2
    elseif DAY_CODES[one] ~= nil then
      set[DAY_CODES[one]], i = true, i + 1
    else
      return nil
    end
  end
  return set
end

-- The term's year, off `course.term` ("Fall 2026"): `dates:` writes none, and
-- a term runs inside one calendar year.
local function term_year(meta)
  local term = meta.course and meta.course.term
  local year = term and pandoc.utils.stringify(term):match("(%d%d%d%d)")
  return tonumber(year or os.date("%Y"))
end

local function days_in_month(y, m)
  if m == 2 and y % 4 == 0 and (y % 100 ~= 0 or y % 400 == 0) then
    return 29
  end
  return ({ 31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31 })[m]
end

local function iso_date(y, m, d)
  return string.format("%04d-%02d-%02d", y, m, d)
end

-- Every "M/D" in a string, as ISO dates of the term's year.
local function month_days(text, year)
  local out = {}
  for m, d in text:gmatch("(%d%d?)/(%d%d?)") do
    out[#out + 1] = iso_date(year, tonumber(m), tonumber(d))
  end
  return out
end

-- The in-class pages by the date in their titles, "Class 14 — Wednesday,
-- October 14", read once. A title that ends in no date is a render error, for
-- the reason an unknown reading is: the day would quietly lose its link.
local class_page_index = nil

local function class_pages(year)
  if class_page_index ~= nil then
    return class_page_index
  end
  class_page_index = {}
  local ok, names = pcall(pandoc.system.list_directory, project_file("in-class"))
  if not ok then
    return class_page_index   -- a course with no in-class pages yet
  end
  table.sort(names)
  for _, name in ipairs(names) do
    if name:match("^class%-%d+%.qmd$") then
      local path = "in-class/" .. name
      local meta = page_meta(path, "schedule-table")
      local title = pandoc.utils.stringify(meta.title or "")
      local month, day = title:match(",%s*(%a+)%s+(%d%d?)%s*$")
      local m = nil
      for i, name_of in ipairs(LONG_MONTHS) do
        if name_of == month then
          m = i
        end
      end
      if m == nil then
        error("schedule-table: the title of " .. path .. ", '" .. title ..
              "', does not end in its date, as in 'Wednesday, October 14'")
      end
      local key = iso_date(year, m, tonumber(day))
      if class_page_index[key] ~= nil then
        error("schedule-table: " .. class_page_index[key].path .. " and " ..
              path .. " are both dated " .. key)
      end
      class_page_index[key] = { path = path, draft = is_true(meta.draft),
                                description = meta.description }
    end
  end
  return class_page_index
end

-- config/exams.yml's entries by the day each is held.
local function exams_by_day()
  local out = {}
  for path, entry in pairs(exams()) do
    if entry.held ~= nil then
      out[pandoc.utils.stringify(entry.held)] = path
    end
  end
  return out
end

-- The Days cell: one line a class day, "Wed 11/18", each a link once it has a
-- page. Only a page that is published: a draft builds to an empty stub, which
-- is why {{< assignment >}} does not link one either.
local function days_cell(entry, week_id, meetdays, year)
  local out = pandoc.Inlines({})
  local span = month_days(entry.dates and pandoc.utils.stringify(entry.dates) or "", year)
  if #span == 0 then
    return out
  end
  local first, last = span[1], span[#span]
  if last < first then   -- a span across New Year
    last = (year + 1) .. last:sub(5)
  end

  local skipped = {}
  local no_class = entry["no-class"]
  if no_class ~= nil then
    local listed = pandoc.utils.type(no_class) == "List" and no_class or { no_class }
    for _, day in ipairs(listed) do
      for _, key in ipairs(month_days(pandoc.utils.stringify(day), year)) do
        skipped[key] = true
      end
    end
  end

  local pages, exam_days = class_pages(year), exams_by_day()
  local y, m, d = tonumber(first:sub(1, 4)), tonumber(first:sub(6, 7)), tonumber(first:sub(9, 10))
  for _ = 1, 62 do
    local key = iso_date(y, m, d)
    if key > last then
      break
    end
    local wday = weekday_of(y, m, d)
    local page, exam = pages[key], exam_days[key]
    -- A page or an exam on another day still counts: it is the record that
    -- the class met then.
    if meetdays[wday] or page ~= nil or exam ~= nil or skipped[key] then
      -- A no-break space, so that a narrow column never parts the weekday
      -- from its date.
      local label = pandoc.Inlines({ pandoc.Str(SHORT_WEEKDAYS[wday + 1] .. "\u{A0}" .. m .. "/" .. d) })
      if #out > 0 then
        out:insert(pandoc.LineBreak())
      end
      if skipped[key] then
        label:extend({ pandoc.Str(","), pandoc.Space(), pandoc.Str("no"),
                       pandoc.Space(), pandoc.Str("class") })
        out:insert(pandoc.Emph(label))
      elseif page ~= nil and not page.draft then
        out:insert(pandoc.Link(label, "/" .. page.path, "", WHOLE_WORDS))
      elseif exam ~= nil then
        out:insert(pandoc.Link(label, "/" .. exam, "", WHOLE_WORDS))
      else
        out:extend(label)
      end
    end
    d = d + 1
    if d > days_in_month(y, m) then
      d, m = 1, m + 1
      if m > 12 then
        m, y = 1, y + 1
      end
    end
  end
  return out
end

-- The Assignment cell: "A6, due 10/13", one line for each assignment the
-- week's `assignment:` names, by id or by {{< assignment >}} in its prose. A
-- prose line that names none, BankLab's in 230, is printed as written, and
-- "None" as nothing: in a table an empty cell says it.
local function assignment_cell(entry, week_id, meta)
  local value = entry.assignment
  if value == nil or pandoc.utils.stringify(value):match("^%s*[Nn]one%f[%W]") then
    return pandoc.Inlines({})
  end
  local ids = {}
  local single = assignment_ref(value)
  if single ~= nil then
    ids[1] = single
  else
    for key in pandoc.utils.stringify(value):gmatch("wkslot%d+wkslot") do
      local call = slot_calls[key]
      if call ~= nil and call.kind == "assignment" then
        ids[#ids + 1] = call.id:lower()
      end
    end
  end
  if #ids == 0 then
    return expand_line(value, meta)
  end
  local out = pandoc.Inlines({})
  for i, id in ipairs(ids) do
    local what = "week " .. week_id .. " assignment"
    local c = calendar(meta_date(assignment_meta(id, what), "due", what), what)
    if i > 1 then
      out:insert(pandoc.LineBreak())
    end
    local line = inlines_of(render_assignment(id))
    line:insert(pandoc.Str(", due " .. c.m .. "/" .. c.d))
    out:insert(unbroken(line))
  end
  return out
end

-- One reading, short: the entry's `short:`, else its section number, else its
-- title, as a link with the full title for a tooltip; and its book's label,
-- for the caller to print once per run of the same book. `short:` is for a
-- page with no section number and a long title, the tutorials 230 reads:
-- four of those made one cell of the table longer than the rest together.
local function brief_reading(item, meta)
  if pandoc.utils.type(item) == "table" then
    return nil, render_reading_item(item, meta)
  end
  local id = pandoc.utils.stringify(item)
  local entry, label, url = reading_parts(id, meta)
  local text
  if entry.short ~= nil then
    text = to_inlines(entry.short)
  elseif entry.section ~= nil then
    text = pandoc.Inlines({ pandoc.Str(pandoc.utils.stringify(entry.section)) })
  else
    text = to_inlines(entry.title)
  end
  if url == "" then
    return label, text
  end
  return label, pandoc.Inlines({
    pandoc.Link(text, url, pandoc.utils.stringify(entry.title), WHOLE_WORDS) })
end

-- "[DCIC] 5.1, 5.2; [CU] 3": the book's label once for a run of its sections.
local function brief_items(items, meta)
  local out, previous = pandoc.Inlines({}), false
  for i, item in ipairs(items or {}) do
    local label, text = brief_reading(item, meta)
    if i > 1 then
      out:insert(pandoc.Str(label == previous and "," or ";"))
      out:insert(pandoc.Space())
    end
    if label ~= nil and label ~= previous then
      local first = pandoc.Inlines({ pandoc.Str("[" .. label .. "]"), pandoc.Space() })
      first:extend(text)
      out:insert(unbroken(first))
    else
      out:extend(text)
    end
    previous = label
  end
  return out
end

-- The Readings cell: the items, or the alternatives a line each after the
-- first, opening "or", as the week's own bullet offers them.
local function readings_cell(readings, meta)
  if readings == nil then
    return pandoc.Inlines({})
  end
  if readings.alternatives == nil then
    return brief_items(readings.items, meta)
  end
  local out = pandoc.Inlines({})
  for i, alt in ipairs(readings.alternatives) do
    if i > 1 then
      -- Bound to what it offers, so no line ends in "or".
      out:extend({ pandoc.LineBreak(), pandoc.Str("or\u{A0}") })
    end
    if alt.label ~= nil then
      out:extend(to_inlines(alt.label))
      out:extend({ pandoc.Str(":"), pandoc.Space() })
    end
    out:extend(brief_items(alt.items, meta))
  end
  return out
end

-- One week's block, as the Schedule shows it: its heading, its prose, and its
-- assignment, presentation, exam, quiz and reading lines. Shared by {{< week >}}
-- on the Schedule and {{< this-week >}} on the home page, so the two cannot
-- drift apart.
local function week_block(id, meta, level, anchor, classes, brief, days)
  local entry = weeks()[id]
  if entry == nil then
    error("week: no entry for week " .. id .. " in config/schedule.yml")
  end

  local title = "Week " .. id
  if entry.dates ~= nil then
    title = title .. " (" .. pandoc.utils.stringify(entry.dates) .. ")"
  end
  if entry.topic ~= nil then
    title = title .. ": " .. pandoc.utils.stringify(entry.topic)
  end

  -- The identifier is set here because a Header built in Lua gets no
  -- automatic one, and without it the week is missing from "On this page".
  local out = pandoc.Blocks({
    pandoc.Header(level, pandoc.Inlines({ pandoc.Str(title) }),
                  pandoc.Attr(anchor, classes)),
  })

  -- The week's own prose belongs to the Schedule; the home page's `brief`
  -- block is the lines alone.
  if entry.pretext ~= nil and not brief then
    out:extend(expand_prose(entry.pretext, meta))
  end

  local bullets = pandoc.List({})


  -- Fixed labels and a fixed order, so a week reads the same way in every
  -- course; the text after the colon is free markdown, because these lines
  -- carry qualifications a list of ids cannot ("out Wed 09/02, due Tue
  -- 09/08", "a student picked at random walks us through their `sum`").
  -- The home page's `brief` block leaves presentations out: they are being
  -- phased out (Artem, 2026-12-14).
  for _, field in ipairs({ "assignment", "presentation" }) do
    if entry[field] ~= nil and not (brief and field == "presentation") then
      local line = pandoc.Inlines({
        pandoc.Str(field:sub(1, 1):upper() .. field:sub(2) .. ":"),
        pandoc.Space() })
      -- An id, alone or with a note, means "write it from the entry";
      -- anything else is prose.
      if assignment_ref(entry[field]) ~= nil then
        line:extend(derived_line(field, entry[field], id, meta))
      else
        line:extend(expand_line(entry[field], meta))
      end
      bullets:insert(pandoc.Blocks({ pandoc.Plain(line) }))
    end
  end

  -- Exam above quiz: it is the heavier artifact of the two, and a week
  -- carrying both should say so in that order.
  for _, field in ipairs({ "exam", "quiz" }) do
    -- The home page's `brief` block gives an exam its day's paragraph below
    -- the list, so it has no line here as well.
    if entry[field] ~= nil and not (brief and field == "exam") then
      local line = pandoc.Inlines({
        pandoc.Str(field:sub(1, 1):upper() .. field:sub(2) .. ":"),
        pandoc.Space() })
      local value = entry[field]
      if field == "exam" then
        value = exam_block(value, id)
      end
      line:extend(dated_line(value, id, meta, field))
      bullets:insert(pandoc.Blocks({ pandoc.Plain(line) }))
    end
  end

  local readings = entry.readings
  if readings ~= nil then
    local label = pandoc.Inlines({ pandoc.Str("Reading") })
    if readings.due ~= nil then
      local due = pandoc.utils.stringify(readings.due)
      label:insert(pandoc.Str(" (before " ..
                              format_date(due, "week " .. id .. " reading") .. ")"))
    end
    if brief then
      -- The home page's form: a sub-item for each reading, in the table's
      -- short form (a book's label, then the section number, linked with the
      -- full title as its tooltip); for a week with alternatives, a sub-item
      -- for each alternative, its readings run on. First in the list: the
      -- reading is what a week asks of a student before anything else
      -- (Artem, 2026-12-14).
      local items = pandoc.List({})
      if readings.alternatives == nil then
        for _, item in ipairs(readings.items or {}) do
          local book, text = brief_reading(item, meta)
          local line = pandoc.Inlines({})
          if book ~= nil then
            line:extend({ pandoc.Str("[" .. book .. "]"), pandoc.Space() })
          end
          line:extend(text)
          items:insert(pandoc.Blocks({ pandoc.Plain(unbroken(line)) }))
        end
        label:insert(pandoc.Str(":"))
      else
        for _, alt in ipairs(readings.alternatives) do
          local line = pandoc.Inlines({})
          if alt.label ~= nil then
            line:extend(to_inlines(alt.label))
            line:extend({ pandoc.Str(":"), pandoc.Space() })
          end
          line:extend(brief_items(alt.items, meta))
          items:insert(pandoc.Blocks({ pandoc.Plain(line) }))
        end
        label:insert(pandoc.Str(", either of:"))
      end
      bullets:insert(1, pandoc.Blocks({ pandoc.Plain(label), pandoc.BulletList(items) }))
    else
      local body, alternatives = reading_body(readings, meta)
      if alternatives then
        label:insert(pandoc.Str(", either of:"))
        bullets:insert(pandoc.Blocks({ pandoc.Plain(label), body }))
      else
        label:insert(pandoc.Str(": "))
        label:extend(body)
        bullets:insert(pandoc.Blocks({ pandoc.Plain(label) }))
      end
    end
  end

  -- The home page's class days, one sub-item each, after the reading.
  if days ~= nil and #days > 0 then
    local items = pandoc.List({})
    for _, line in ipairs(days) do
      items:insert(pandoc.Blocks({ pandoc.Plain(line) }))
    end
    local at = (brief and readings ~= nil) and 2 or 1
    bullets:insert(at, pandoc.Blocks({
      pandoc.Plain(pandoc.Inlines({ pandoc.Str("Classes:") })), pandoc.BulletList(items) }))
  end

  if #bullets > 0 then
    out:insert(pandoc.BulletList(bullets))
  end

  if entry.posttext ~= nil and not brief then
    out:extend(expand_prose(entry.posttext, meta))
  end

  return out
end

-- The home page's line for each day the class meets in a week: the date
-- in bold, linked to its class page, and the page's description. An exam day
-- links to the exam and says its description; a day off says so. A day
-- planned but not published, its page a draft, gives its description with no
-- link; a day with no page yet is "TBA". Built from the days the Schedule's
-- table shows, so the two agree on which days a week has.
local function day_lines(entry, meetdays, year)
  local out = pandoc.List({})
  local span = month_days(entry.dates and pandoc.utils.stringify(entry.dates) or "", year)
  if #span == 0 then
    return out
  end
  local first, last = span[1], span[#span]
  if last < first then
    last = (year + 1) .. last:sub(5)
  end
  local skipped = {}
  local no_class = entry["no-class"]
  if no_class ~= nil then
    local listed = pandoc.utils.type(no_class) == "List" and no_class or { no_class }
    for _, day in ipairs(listed) do
      for _, key in ipairs(month_days(pandoc.utils.stringify(day), year)) do
        skipped[key] = true
      end
    end
  end
  local pages, exam_days = class_pages(year), exams_by_day()
  local y, m, d = tonumber(first:sub(1, 4)), tonumber(first:sub(6, 7)), tonumber(first:sub(9, 10))
  for _ = 1, 62 do
    local key = iso_date(y, m, d)
    if key > last then
      break
    end
    local wday = weekday_of(y, m, d)
    local page, exam = pages[key], exam_days[key]
    if meetdays[wday] or page ~= nil or exam ~= nil or skipped[key] then
      local label = pandoc.Inlines({ pandoc.Str(SHORT_WEEKDAYS[wday + 1] .. "\u{A0}" .. m .. "/" .. d) })
      local line
      if skipped[key] then
        line = pandoc.Inlines({ pandoc.Strong(label), pandoc.Str(":"), pandoc.Space(),
                                pandoc.Str("no"), pandoc.Space(), pandoc.Str("class.") })
      elseif page ~= nil then
        if page.draft then
          line = pandoc.Inlines({ pandoc.Strong(label) })
        else
          line = pandoc.Inlines({ pandoc.Link(pandoc.Inlines({ pandoc.Strong(label) }),
                                              "/" .. page.path, "", WHOLE_WORDS) })
        end
        if page.description ~= nil then
          line:extend({ pandoc.Str(":"), pandoc.Space() })
          line:extend(to_inlines(page.description))
        end
      elseif exam ~= nil then
        local exam_page = page_meta(exam, "this-week")
        line = pandoc.Inlines({ pandoc.Link(pandoc.Inlines({ pandoc.Strong(label) }),
                                            "/" .. exam, "", WHOLE_WORDS),
                                pandoc.Str(":"), pandoc.Space() })
        line:extend(to_inlines(exam_page.title or "the exam"))
        if exam_page.description ~= nil then
          line:extend({ pandoc.Str("."), pandoc.Space() })
          line:extend(to_inlines(exam_page.description))
        end
      else
        line = pandoc.Inlines({ pandoc.Strong(label), pandoc.Str(":"), pandoc.Space(),
                                pandoc.Str("TBA.") })
      end
      out:insert(line)
    end
    d = d + 1
    if d > days_in_month(y, m) then
      d, m = 1, m + 1
      if m > 12 then
        m, y = 1, y + 1
      end
    end
  end
  return out
end

local shortcodes = {
  -- {{< reading dcic-3.3 >}} — one assigned reading, as a single link.
  --
  -- Renders "[DCIC] 3.3 — From Repeated Expressions to Functions", all of it
  -- pointing at that section's own page rather than the book's front door.
  -- Entries live in config/readings.yml, which _quarto.yml pulls in under
  -- `metadata-files:` — pandoc's Lua has no YAML parser, so the table has to
  -- reach here as document metadata. Per-book facts live in `books:`, so a
  -- book that moves host is a one-line fix, not one edit per section.
  --
  -- An unknown id is a render error, like `due` and `meetings`: a reading
  -- that quietly rendered as nothing would publish a schedule with a hole in
  -- it, which is worse than the raw text this replaces. Inlines, not blocks,
  -- for the reason at the top of this file — these sit inside list items.
  --
  -- `book:` and `section:` are optional, and so is any URL at all: a book with
  -- a `base:` but no per-section `href:` points every section at `base:`, and a
  -- book with neither renders as plain text.
  ["reading"] = function(args, kwargs, meta)
    local id = args[1] and pandoc.utils.stringify(args[1]) or ""
    if id == "" then
      error("reading: needs an id, as in {{< reading dcic-3.3 >}}")
    end
    return render_reading(id, meta)
  end,

  -- {{< assignment a1 >}} — one assignment, as a link labelled "A1".
  --
  -- The argument is the label the reader sees, so the call and its output read
  -- alike and there is nothing to look up before writing one. The two
  -- alternatives are worse: a bare `1` is a magic number in the middle of a
  -- sentence, easy to mistype into a valid other assignment and impossible to
  -- spot in a diff, while `a1-flags` would put the slug back on the schedule —
  -- and renaming a1-flags.qmd without touching anything else is the entire
  -- point of not writing the link by hand. Nothing here names a file, so the
  -- number is all the schedule ever has to know.
  --
  -- A number with no entry is a render error naming the ones that do exist,
  -- for the reason {{< reading >}} errors on an unknown id: a reference that
  -- quietly degraded to bare text would publish a schedule that looks finished
  -- and links nowhere. Which side the number comes from — file name or
  -- `title:` — is entry_id's problem, not the caller's.
  --
  -- A drafted assignment renders as plain text, not as a link. That is not
  -- politeness: a drafted page still builds, as an empty stub outside the
  -- sitemap and the search index, so the link would resolve, return 200 and
  -- show nothing, and lychee cannot object to a page that is genuinely there.
  -- The flag rides on the entry for a handout and in the page's own front
  -- matter otherwise, so both places are looked at before linking.
  ["assignment"] = function(args, kwargs, meta)
    local id = args[1] and pandoc.utils.stringify(args[1]):lower() or ""
    if id == "" then
      error("assignment: needs a number, as in {{< assignment a1 >}}")
    end
    return render_assignment(id)
  end,

  -- {{< week 2 >}} — one week of the schedule: its heading, its bullets, and
  -- whatever prose config/schedule.yml carries around them.
  --
  -- The heading is emitted here rather than left in schedule.qmd so that the
  -- dates exist in one place. The page still decides the *order* of the weeks,
  -- by the order it calls this in, which is what lets the published page run
  -- newest-first while the YAML runs forward.
  --
  -- Blocks, not inlines: this is a section, not a phrase.
  ["week"] = function(args, kwargs, meta)
    local id = args[1] and pandoc.utils.stringify(args[1]) or ""
    if id == "" then
      error("week: needs a number, as in {{< week 2 >}}")
    end

    return week_block(id, meta, 2, "week-" .. id, {})
  end,

  -- {{< schedule-table >}} — the term at a glance: Week, Topic, Days,
  -- Assignment, Readings, a row for every week in config/schedule.yml, first
  -- week first. See "The term at a glance" above for where each cell comes
  -- from. The Topic links to `#week-N`, the heading {{< week >}} gives the
  -- week's section, when this page calls it; so the table belongs on the
  -- page that calls those. The topic and not the number: Artem, 2026-11-19,
  -- "hyperlink the topic instead of the week id"; a number alone is a small
  -- thing to aim a finger at. The rest of the term is in the table from the
  -- start, sketched (Artem, the same day, on the weeks not yet written: "Yes.
  -- But I believe both 230/240 have plans for the rest"), and a sketched
  -- week's topic is plain until its section is on the page. Such a week shows
  -- its days and nothing else: Artem, the same day, "For future weeks we could
  -- omit readings and assignments".
  --
  -- The current week is marked in the reader's browser, by its own clock, as
  -- the home page's "next due" cards are, so it moves on its own with nothing
  -- to update and no rebuild: Artem, "make the current week glow or something
  -- and do it in a way that doesn't require manual updates". Each row carries
  -- its first and last class day; the current week is the last row begun by
  -- today, from its first day to the day before the next one begins, and none
  -- after the last week's last day.
  --
  -- A week that has not begun is put out of sight by the same script, even
  -- when it is planned in full: its section below and its line in "On this
  -- page" are hidden, and its row loses its topic's link, its assignment and
  -- its reading. Artem, on 120's weeks 14 and 15, written ahead and shown above
  -- the current week: "The table can have future but unlink and no sections
  -- for future weeks below it", and, of a daily rebuild that did it by the
  -- build's date, "Can't JS do that?" So the page is built whole and nothing
  -- waits on a build. `?today=2026-11-30` on the page's address shows any
  -- day, for checking and for a week planned ahead.
  -- {{< this-week >}} — the home page's "This week": the current week's block,
  -- the same as on the Schedule. Every week is written, hidden, each with its
  -- first and last day; the reader's clock shows the one that has begun most
  -- recently, as the Schedule's table marks it, and `?today=YYYY-MM-DD` shows
  -- any day. Before the first week it shows the first, and after the last a
  -- line that the term is over.
  ["this-week"] = function(args, kwargs, meta)
    local year, out = term_year(meta), pandoc.Blocks({})
    local meetdays = meeting_days(meta) or {}
    local all = weeks()
    local ids = {}
    for id, _ in pairs(all) do
      ids[#ids + 1] = id
    end
    table.sort(ids, function(a, b) return tonumber(a) < tonumber(b) end)
    for _, id in ipairs(ids) do
      local entry = all[id]
      local span = month_days(entry.dates and pandoc.utils.stringify(entry.dates) or "", year)
      if #span > 0 then
        local first, last = span[1], span[#span]
        if last < first then
          last = (year + 1) .. last:sub(5)
        end
        local block = week_block(id, meta, 3, "this-week-" .. id, { "unlisted" }, true,
                                 day_lines(entry, meetdays, year))
        out:insert(pandoc.Div(block,
          pandoc.Attr("", { "this-week" },
                      { ["data-week-start"] = first, ["data-week-end"] = last, hidden = "" })))
      end
    end
    out:insert(pandoc.Div(pandoc.Blocks({ pandoc.Para(pandoc.Inlines({
      pandoc.Str("Classes"), pandoc.Space(), pandoc.Str("are"), pandoc.Space(),
      pandoc.Str("over"), pandoc.Space(), pandoc.Str("for"), pandoc.Space(),
      pandoc.Str("the"), pandoc.Space(), pandoc.Str("term.") })) }),
      pandoc.Attr("", { "this-week-over" }, { hidden = "" })))
    if quarto.doc.is_format("html") then
      out:insert(pandoc.RawBlock("html", [[
<script>
(function () {
  var asked = /[?&]today=(\d{4}-\d{2}-\d{2})/.exec(location.search);
  var now = new Date();
  var today = asked ? asked[1] : now.getFullYear() + "-" +
    String(now.getMonth() + 1).padStart(2, "0") + "-" + String(now.getDate()).padStart(2, "0");
  var weeks = Array.prototype.slice.call(document.querySelectorAll(".this-week[data-week-start]"));
  weeks.sort(function (a, b) { return a.dataset.weekStart < b.dataset.weekStart ? -1 : 1; });
  var current = null;
  weeks.forEach(function (w) { if (w.dataset.weekStart <= today) current = w; });
  if (current === null && weeks.length) current = weeks[0];
  var last = weeks[weeks.length - 1];
  if (current === last && today > last.dataset.weekEnd) {
    document.querySelector(".this-week-over").hidden = false;
  } else if (current) {
    current.hidden = false;
  }
})();
</script>]]))
    end
    return out
  end,

  ["schedule-table"] = function(args, kwargs, meta)
    local meetdays = meeting_days(meta)
    if meetdays == nil then
      error("schedule-table: cannot read the class days from `meetings:` in " ..
            "_quarto.yml, which should open with them, as in \"MW 2–3:50 PM\"")
    end
    local year = term_year(meta)
    local sections = weeks_on_page()

    local ids = {}
    for id, _ in pairs(weeks()) do
      ids[#ids + 1] = id
    end
    table.sort(ids, function(a, b) return tonumber(a) < tonumber(b) end)

    local function cell(inlines)
      return pandoc.Blocks({ pandoc.Plain(inlines) })
    end
    local rows, spans = {}, {}
    for _, id in ipairs(ids) do
      local entry = weeks()[id]
      local span = month_days(entry.dates and pandoc.utils.stringify(entry.dates) or "", year)
      spans[#spans + 1] = span
      local topic = entry["short-topic"] or entry.topic
      -- A week with no topic has only its number to link; a week with no
      -- section on the page, nothing.
      -- A section is on the page when the page calls the week; only then is
      -- the row linked and given its assignment and readings. A week that has
      -- not begun loses all three in the reader's browser, below.
      local planned = sections[id] == true
      local week = pandoc.Inlines({ pandoc.Str(id) })
      local title = topic ~= nil and to_inlines(topic) or pandoc.Inlines({})
      if planned and topic ~= nil then
        title = pandoc.Inlines({ pandoc.Link(title, "#week-" .. id, "", WHOLE_WORDS) })
      elseif planned then
        week = pandoc.Inlines({ pandoc.Link(week, "#week-" .. id) })
      end
      -- The week's first and last day, for the script below, on a span in its
      -- Week cell: Quarto rebuilds a table's rows and drops their attributes.
      if #span > 0 then
        week = pandoc.Inlines({ pandoc.Span(week, pandoc.Attr("", { "week-days" },
          { { "data-week-start", span[1] }, { "data-week-end", span[#span] } })) })
      end
      rows[#rows + 1] = {
        cell(week),
        cell(bind_phrases(title)),
        cell(bind_phrases(days_cell(entry, id, meetdays, year))),
        cell(planned and bind_phrases(assignment_cell(entry, id, meta)) or pandoc.Inlines({})),
        cell(planned and bind_phrases(readings_cell(entry.readings, meta)) or pandoc.Inlines({})),
      }
    end

    local headers = {}
    for _, name in ipairs({ "Week", "Topic", "Days", "Assignment", "Readings" }) do
      headers[#headers + 1] = cell(pandoc.Inlines({ pandoc.Str(name) }))
    end
    local left = pandoc.AlignLeft
    local table_ = pandoc.utils.from_simple_table(pandoc.SimpleTable(
      pandoc.Inlines({}), { left, left, left, left, left }, { 0, 0, 0, 0, 0 },
      headers, rows))
    -- No box of its own to scroll in on a phone: Quarto makes a table there a
    -- block that scrolls sideways by itself, and the page stays put.
    local out = pandoc.Blocks({ table_ })
    if quarto.doc.is_format("html") then
      -- The mark: a tint of the course's link colour over Bootstrap's own row
      -- states, and a bar of it down the row's left edge. Not bold: the
      -- script runs after the table is laid out, and wider text would move
      -- the columns under the reader's eye.
      out:insert(pandoc.RawBlock("html", [[
<style>
tr.current-week {
  --bs-table-bg-state: color-mix(in srgb, var(--course-link, #0033aa) 13%, transparent);
}
tr.current-week > td:first-child {
  box-shadow: inset 4px 0 0 var(--course-link, #0033aa),
              inset 0 0 0 9999px var(--bs-table-bg-state);
}
</style>
<script>
(function () {
  var asked = /[?&]today=(\d{4}-\d{2}-\d{2})/.exec(location.search);
  var now = new Date();
  var today = asked ? asked[1] : now.getFullYear() + "-" +
    String(now.getMonth() + 1).padStart(2, "0") + "-" + String(now.getDate()).padStart(2, "0");
  var weeks = document.querySelectorAll("span.week-days"), current = null, hidden = [];
  weeks.forEach(function (week) {
    if (week.dataset.weekStart <= today) current = week;
    else hidden.push("week-" + week.textContent.trim());
  });
  if (current && current === weeks[weeks.length - 1] && today > current.dataset.weekEnd) current = null;
  if (current) current.closest("tr").classList.add("current-week");

  // Weeks not begun. Their sections are below this script and not built yet,
  // so a style hides them, and their lines in "On this page", as they arrive.
  // A line is found by its link's id: Quarto rewrites the link's href to the
  // page's full address once the page is served, and an href rule matched
  // nothing on the live site.
  if (!hidden.length) return;
  var style = document.createElement("style");
  style.textContent = hidden.map(function (id) {
    return "section#" + id + ", #TOC li:has(> a#toc-" + id + ")";
  }).join(", ") + " { display: none; }";
  document.head.appendChild(style);
  weeks.forEach(function (week) {
    var id = "week-" + week.textContent.trim(), row = week.closest("tr");
    if (hidden.indexOf(id) < 0) return;
    var link = row.cells[1].querySelector("a");
    if (link) {
      while (link.firstChild) link.parentNode.insertBefore(link.firstChild, link);
      link.remove();
    }
    row.cells[3].textContent = "";
    row.cells[4].textContent = "";
  });
})();
</script>]]))
    end
    return out
  end,

  -- {{< next-due-schedule >}} — the reading and quiz half of the home page's
  -- "next due" block. The assignment half comes from config/next-due.ejs.
  --
  -- Emits the same `.next-due-item` markup that template does, in a second
  -- `.next-due` container beside that listing's, so one stylesheet dresses both
  -- and the script in that template narrows across the two together. It emits
  -- *every* week for the same reason the template emits every assignment: which
  -- one is next is decided by the reader's clock, not at build time. See the
  -- header of config/next-due.ejs.
  --
  -- A card carries the reading list itself rather than a summary of it, because
  -- it is built from the same config/schedule.yml the Schedule page renders — a
  -- description written separately here would be a second copy free to drift
  -- from the first.
  ["next-due-schedule"] = function(args, kwargs, meta)
    local items = pandoc.Blocks({})
    local times = class_times(meta)

    for _, week in ipairs(schedule_deadlines(meta)) do
      local suffix = week.topic ~= "" and (" — " .. week.topic) or ""
      -- A reading is past once the class it is due before has begun; a quiz
      -- or an exam once that class has ended.
      local due_at = nil
      if times ~= nil then
        due_at = week.due .. "T" ..
          (week.kind == "reading" and times.start or times.finish)
      end

      if week.kind == "reading" then
        local body, alternatives = reading_body(week.readings, meta)

        if alternatives then
          -- The label is load bearing: without it the parallel tracks 230
          -- offers read as three things to do rather than one choice.
          items:insert(next_due_card(
            "reading", "Due", week.due, week.week,
            pandoc.Str("Readings, either of:"), pandoc.Blocks({ body }),
            nil, due_at))
        else
          -- One line, label included — "Readings for week 2 — Conditionals and
          -- booleans" over a two-section list said the week twice, and the
          -- heading it made of itself pushed the sections themselves down.
          local line = pandoc.Inlines({
            pandoc.Strong(pandoc.Inlines({
              pandoc.Link(pandoc.Str("Readings"),
                          "schedule.html#week-" .. week.week) })),
            pandoc.Str(":"), pandoc.Space() })
          line:extend(body)
          items:insert(next_due_card(
            "reading", "Due", week.due, week.week, nil,
            pandoc.Blocks({ pandoc.Plain(line) }), nil, due_at))
        end
      else
        -- "In class", not "Due": a quiz and an exam are both written in the
        -- room on the day, and a student who reads "due" plans to hand
        -- something in.
        local description = pandoc.Blocks({})
        if week.sat.note ~= nil then
          description:insert(pandoc.Plain(expand_line(week.sat.note, meta)))
        end

        local title = to_inlines(week.sat.title)
        -- The week's topic after a quiz's title says what it is on. An exam
        -- named by its page has a page to say that, and the week's topic
        -- ("Practice test, and Midterm Part 1") would repeat it.
        if week.sat.href == nil then
          title:insert(pandoc.Str(suffix))
        end
        -- An exam with hours of its own, the final in exam week, says them
        -- instead: "In class" sent a reader to the class's usual time. Artem,
        -- 2026-12-02, on 230's "In class Dec 9, 2026": "This In class is
        -- confusing." Its card ends when the exam does.
        local when, hours = "In class", nil
        if week.sat.starts ~= nil then
          when, hours = nil, clock_range(week.sat.starts, week.sat.ends)
          due_at = week.due .. "T" .. week.sat.ends
        end
        items:insert(next_due_card(
          week.kind, when, week.due, week.week, title, description,
          week.sat.href, due_at, hours))
      end
    end

    return pandoc.Div(items, pandoc.Attr("", { "next-due" }))
  end,

  -- {{< presented >}} — this assignment page's `presented:` as prose,
  -- "Thursday, September 24", for its Presentation section. {{< exam-date >}}
  -- is the same for an exam page's `held:`. Both read the page's own front
  -- matter, which is the one place the date is written; the schedule's lines
  -- and the home page's cards read the same key.
  ["presented"] = function(args, kwargs, meta)
    local what = "{{< presented >}}"
    local dates = current_assignment(meta, what)
    return pandoc.Str(long_date(meta_date(dates, "presented", what), what))
  end,

  ["exam-date"] = function(args, kwargs, meta)
    local what = "{{< exam-date >}}"
    local exam = current_exam(meta, what)
    return pandoc.Str(long_date(meta_date(exam, "held", what), what))
  end,

  -- {{< due a4 >}} — an assignment's deadline as prose, for an in-class page's
  -- "due tomorrow" line; with no argument, this page's own. The chip at the
  -- top of an assignment page is assignment-due.lua's and needs no call.
  ["due"] = function(args, kwargs, meta)
    local id = args[1] and pandoc.utils.stringify(args[1]):lower() or ""
    local what = id == "" and "{{< due >}}" or ("{{< due " .. id .. " >}}")
    local dates = id == "" and current_assignment(meta, what)
                           or assignment_meta(id, what)
    return pandoc.Str(long_date(meta_date(dates, "due", what), what))
  end,

  -- {{< exam m1 >}} — an exam by the name of its page under exams/: a link to
  -- the page, then its date. "Midterm Part 1, Tuesday, September 29".
  ["exam"] = function(args, kwargs, meta)
    local id = args[1] and pandoc.utils.stringify(args[1]) or ""
    if id == "" then
      error("exam: needs a page name, as in {{< exam m1 >}}")
    end
    local what = "{{< exam " .. id .. " >}}"
    local exam, path = exam_meta(id, what)
    local out = pandoc.Inlines({ pandoc.Link(to_inlines(exam.title), "/" .. path) })
    out:insert(pandoc.Str(", " .. long_date(meta_date(exam, "held", what), what)))
    return out
  end,

  ["meetings"] = function(args, kwargs, meta)
    local m = meta.meetings or {}
    local single, sections = m["class"], m.sections

    if (single ~= nil) == (sections ~= nil) then
      error("meetings: set exactly one of `class:` or `sections:` in _quarto.yml")
    end

    if single ~= nil then
      return to_inlines(single)
    end

    local out = pandoc.Inlines({})
    for _, section in ipairs(sections) do
      -- Leading break on every line, including the first: the sections then
      -- start in the same column instead of the first one trailing the label.
      out:insert(pandoc.LineBreak())
      out:insert(pandoc.Strong(to_inlines(section.tag)))
      out:insert(pandoc.Str(" — "))
      out:extend(to_inlines(section.when))
    end
    return out
  end,
}

-- {{< brightspace >}}, {{< discord >}}, {{< classroom50 >}} — one of the
-- course's external services, as a link labelled with the service's own name.
-- Each gets a `-url` sibling returning the bare URL, for the link whose text
-- is something else.
--
-- The `urls:` block in _quarto.yml is already the one place these live, so
-- what this buys over `[Discord]({{< meta urls.discord >}})` is the label:
-- written out at every mention, "where do we link Discord from" is a search
-- through prose, and a service that gets renamed is edited once per sentence.
-- Zoom and CU Succeed stay in the longhand form on the syllabus, because there
-- the link text is not the service's name and the shortcode has nothing to say.
--
-- Generated rather than written out three times — the pair is identical and
-- only the label differs. A service the current course has no URL for is
-- registered anyway and errors on use, which is what lets `classroom50` sit
-- here while only 230 hands assignments in that way.
for key, label in pairs({
  brightspace = "Brightspace",
  classroom50 = "Classroom50",
  discord     = "Discord",
}) do
  local url = function(meta)
    local value = meta.urls and meta.urls[key]
    if value == nil then
      error("{{< " .. key .. " >}} needs `urls." .. key .. "` in _quarto.yml")
    end
    return pandoc.utils.stringify(value)
  end

  shortcodes[key] = function(args, kwargs, meta)
    return pandoc.Link(pandoc.Inlines({ pandoc.Str(label) }), url(meta))
  end

  shortcodes[key .. "-url"] = function(args, kwargs, meta)
    return pandoc.Str(url(meta))
  end
end

return shortcodes
