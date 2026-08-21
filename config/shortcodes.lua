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

return {
  -- {{< brightspace >}}     — "Brightspace" as a hyperlink.
  -- {{< brightspace-url >}} — the bare URL, for use inside custom link text.
  ["brightspace"] = function(args, kwargs, meta)
    return pandoc.Link(pandoc.Inlines({pandoc.Str("Brightspace")}), brightspace_url(meta))
  end,

  ["brightspace-url"] = function(args, kwargs, meta)
    return pandoc.Str(brightspace_url(meta))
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
