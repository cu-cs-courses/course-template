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

local function to_inlines(value)
  if value.t == "MetaInlines" then
    return value
  elseif value.t == "MetaBlocks" then
    return pandoc.utils.blocks_to_inlines(value)
  else
    return pandoc.Inlines({ pandoc.Str(pandoc.utils.stringify(value)) })
  end
end

local function brightspace_url(meta)
  return pandoc.utils.stringify(meta.urls.brightspace)
end

-- Formatted here rather than through os.date: `due` is a plain calendar date,
-- and routing it through a timestamp reintroduces exactly the UTC-offset
-- shift that quoting the date in the first place is there to avoid.
local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun",
                 "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }

local function format_date(iso)
  local y, m, d = iso:match("^(%d%d%d%d)-(%d%d)-(%d%d)$")
  if not y then
    error("due: expected a quoted YYYY-MM-DD date, got '" .. iso .. "'")
  end
  return string.format("%s %d, %s", MONTHS[tonumber(m)], tonumber(d), y)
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

  -- {{< due >}} — the assignment's deadline, from the page's own `due:`.
  --
  -- An assignment's dates live in its page front matter, not in its
  -- assignments.yml entry: Quarto merges a page's front matter underneath
  -- that entry, so a date written on the page still reaches the table on
  -- assignments.qmd and the "next due" block on the home page. One date, one
  -- place, and no way for the page and the table to disagree. A handout has
  -- no page to hold it, so those entries keep their dates in the YAML.
  ["due"] = function(args, kwargs, meta)
    if meta.due == nil then
      error("due: this page has no `due:` in its front matter")
    end
    return pandoc.Span(
      pandoc.Inlines({ pandoc.Str("Due " .. format_date(pandoc.utils.stringify(meta.due))) }),
      pandoc.Attr("", { "assignment-due" }))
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
