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

local function brightspace_url(meta)
  return pandoc.utils.stringify(meta.urls.brightspace)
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
-- would be read wrong — so its number comes from the "A4" that opens the
-- `title:` such an entry has to spell out anyway.
local function entry_id(entry)
  local path = entry.path and pandoc.utils.stringify(entry.path) or ""
  local number
  if path ~= "" and not is_url(path) then
    number = (path:match("([^/]+)$") or ""):match("^a(%d+)%-")
  else
    number = pandoc.utils.stringify(entry.title or ""):match("^A(%d+)")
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

local function render_reading(id, meta)
  local readings = meta.readings or {}
  local entry = (readings.items or {})[id]
  if entry == nil then
    error("reading: no entry '" .. id .. "' in config/readings.yml")
  end
  if entry.title == nil then
    error("reading: entry '" .. id .. "' has no `title:`")
  end

  local out, url = pandoc.Inlines({}), ""

  if entry.book ~= nil then
    local key = pandoc.utils.stringify(entry.book)
    local book = (readings.books or {})[key]
    if book == nil then
      error("reading: entry '" .. id .. "' names a book '" .. key ..
            "' that config/readings.yml does not define")
    end
    url = book.base and pandoc.utils.stringify(book.base) or ""
    out:insert(pandoc.Strong(pandoc.Inlines({
      pandoc.Str("[" .. pandoc.utils.stringify(book.label) .. "]") })))
    out:insert(pandoc.Space())
  end

  if entry.section ~= nil then
    out:insert(pandoc.Str(pandoc.utils.stringify(entry.section)))
    out:insert(pandoc.Str(" — "))
  end
  out:extend(to_inlines(entry.title))

  if entry.href ~= nil then
    url = url .. pandoc.utils.stringify(entry.href)
  end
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
local function expand_line(value, meta)
  return pandoc.utils.blocks_to_inlines(expand_prose(value, meta))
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

-- The bullets under a week's "Reading:" line, as a BulletList, plus whether
-- they are alternatives rather than a plain list — the caller words its label
-- differently for the two. Shared by {{< week >}} and {{< next-due-readings >}}
-- so the home page shows the reading itself rather than a second description of
-- it that can drift from the schedule's.
local function reading_sublist(readings, meta)
  local sub = pandoc.List({})

  -- `items:` is the plain case; `alternatives:` is "read either of these",
  -- which is the shape 230's week 1 needs and 240 uses for its Java and
  -- Python tracks. A group may name itself with `label:`.
  if readings.alternatives ~= nil then
    for _, alt in ipairs(readings.alternatives) do
      local line = pandoc.Inlines({})
      if alt.label ~= nil then
        line:extend(to_inlines(alt.label))
        line:insert(pandoc.Str(": "))
      end
      for i, item in ipairs(alt.items or {}) do
        if i > 1 then
          line:insert(pandoc.Str(", "))
        end
        line:extend(render_reading_item(item, meta))
      end
      sub:insert(pandoc.Blocks({ pandoc.Plain(line) }))
    end
    return pandoc.BulletList(sub), true
  end

  for _, item in ipairs(readings.items or {}) do
    sub:insert(pandoc.Blocks({
      pandoc.Plain(render_reading_item(item, meta)) }))
  end
  return pandoc.BulletList(sub), false
end

-- Every week that carries a reading deadline, soonest first. Used by
-- {{< next-due-readings >}} on the home page.
local function reading_deadlines(meta)
  local out = {}
  for _, entry in pairs(weeks()) do
    local readings = entry.readings
    if readings ~= nil and readings.due ~= nil then
      local due = pandoc.utils.stringify(readings.due)
      format_date(due, "week " .. pandoc.utils.stringify(entry.week) .. " reading")
      out[#out + 1] = {
        due = due,
        week = pandoc.utils.stringify(entry.week),
        topic = entry.topic and pandoc.utils.stringify(entry.topic) or "",
        readings = readings,
      }
    end
  end
  table.sort(out, function(a, b) return a.due < b.due end)
  return out
end

return {
  -- {{< brightspace >}}     — "Brightspace" as a hyperlink.
  -- {{< brightspace-url >}} — the bare URL, for use inside custom link text.
  ["brightspace"] = function(args, kwargs, meta)
    return pandoc.Link(pandoc.Inlines({pandoc.Str("Brightspace")}), brightspace_url(meta))
  end,

  ["brightspace-url"] = function(args, kwargs, meta)
    return pandoc.Str(brightspace_url(meta))
  end,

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
      pandoc.Header(2, pandoc.Inlines({ pandoc.Str(title) }),
                    pandoc.Attr("week-" .. id)),
    })

    if entry.pretext ~= nil then
      out:extend(expand_prose(entry.pretext, meta))
    end

    local bullets = pandoc.List({})

    -- Fixed labels and a fixed order, so a week reads the same way in every
    -- course; the text after the colon is free markdown, because these lines
    -- carry qualifications a list of ids cannot ("out Wed 09/02, due Tue
    -- 09/08", "None", "a student picked at random walks us through their
    -- `sum`"). Only `readings:` below is structured, and only because the home
    -- page reads it — the rest is display, and typing it would buy nothing.
    for _, field in ipairs({ "assignment", "presentation", "quiz" }) do
      if entry[field] ~= nil then
        local line = pandoc.Inlines({
          pandoc.Str(field:sub(1, 1):upper() .. field:sub(2) .. ":"),
          pandoc.Space() })
        line:extend(expand_line(entry[field], meta))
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
      local sub, alternatives = reading_sublist(readings, meta)
      label:insert(pandoc.Str(alternatives and ", either of:" or ":"))

      bullets:insert(pandoc.Blocks({ pandoc.Plain(label), sub }))
    end

    if #bullets > 0 then
      out:insert(pandoc.BulletList(bullets))
    end

    if entry.posttext ~= nil then
      out:extend(expand_prose(entry.posttext, meta))
    end

    return out
  end,

  -- {{< next-due-readings >}} — the reading half of the home page's "next due"
  -- block.
  --
  -- Emits the same `.next-due-item` / `data-due` markup config/next-due.ejs
  -- emits for an assignment, in a second `.next-due` container beside that
  -- listing's, so one stylesheet dresses both and the script in that template
  -- narrows across the two together. It emits *every* week for the same reason
  -- the template emits every assignment: which one is next is decided by the
  -- reader's clock, not at build time. See the header of config/next-due.ejs.
  --
  -- The card carries the reading list itself rather than a summary of it,
  -- because it is built from the same config/schedule.yml the Schedule page
  -- renders — a description written separately here would be a second copy free
  -- to drift from the first.
  ["next-due-readings"] = function(args, kwargs, meta)
    local items = pandoc.Blocks({})
    for _, week in ipairs(reading_deadlines(meta)) do
      local label = "Reading for week " .. week.week
      if week.topic ~= "" then
        label = label .. " — " .. week.topic
      end

      local sub, alternatives = reading_sublist(week.readings, meta)
      local description = pandoc.Blocks({})
      -- Without this the three tracks 230 offers read as three things to do.
      -- The Schedule page says it in the bullet's own label, which this card
      -- does not have.
      if alternatives then
        description:insert(pandoc.Plain(pandoc.Emph(pandoc.Str("Either of:"))))
      end
      description:insert(sub)

      items:insert(pandoc.Div({
        pandoc.Div(pandoc.Plain(pandoc.Str("Due " .. format_date(week.due, "reading"))),
                   pandoc.Attr("", { "next-due-date" })),
        pandoc.Div(pandoc.Plain(pandoc.Link(pandoc.Str(label),
                                            "schedule.html#week-" .. week.week)),
                   pandoc.Attr("", { "next-due-title" })),
        pandoc.Div(description, pandoc.Attr("", { "next-due-description" })),
      }, pandoc.Attr("", { "next-due-item" }, { { "data-due", week.due } })))
    end
    return pandoc.Div(items, pandoc.Attr("", { "next-due" }))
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
