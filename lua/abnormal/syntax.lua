-- Syntax colours for text that is not in a buffer of its own.
--
-- Compiling the highlight query of a language can block Neovim for 60 to 250 ms. So the query is cut into
-- small parts that compile one by one, text is first shown without colours, and on_load tells who has to
-- draw again.
local M = {}

local max_lines = 2000
local patterns_per_part = 8
local pause = 15

local loaded, loading = {}, {}
local listeners = {}

function M.on_load(listener)
  listeners[#listeners + 1] = listener
end

local function has_parser(language)
  local ok, added = pcall(vim.treesitter.language.add, language)
  return ok and added == true
end

local function new_parser(text, language)
  -- Without its own injections query, which is slow to load and has no use here.
  return vim.treesitter.get_string_parser(text, language, { injections = { [language] = "" } })
end

-- The patterns of the highlight query, in groups that compile in a few milliseconds each.
local function query_parts(language)
  local sources = vim.tbl_map(function(path)
    return table.concat(vim.fn.readfile(path), "\n")
  end, vim.treesitter.query.get_files(language, "highlights"))
  local text = table.concat(sources, "\n")
  local patterns = {}
  for node in new_parser(text, "query"):parse()[1]:root():iter_children() do
    if node:named() and node:type() ~= "comment" then
      patterns[#patterns + 1] = vim.treesitter.get_node_text(node, text)
    end
  end
  local parts = {}
  for index = 1, #patterns, patterns_per_part do
    parts[#parts + 1] = table.concat(patterns, "\n", index, math.min(index + patterns_per_part - 1, #patterns))
  end
  return parts
end

local function finish(language, queries)
  loaded[language] = #queries > 0 and queries
  for _, listener in ipairs(listeners) do
    listener()
  end
end

local function load(language)
  local ok, parts = pcall(query_parts, language)
  local queries = {}
  local function compile_next()
    local part = ok and parts[#queries + 1]
    if not part then
      finish(language, queries)
      return
    end
    local compiled, query = pcall(vim.treesitter.query.parse, language, part)
    if not compiled then
      -- The query was written for another version of the parser.
      finish(language, {})
      return
    end
    queries[#queries + 1] = query
    vim.defer_fn(compile_next, pause)
  end
  vim.defer_fn(compile_next, pause)
end

-- Agents label code with a language or with a file extension, such as javascript or js.
function M.language_of_label(label)
  local language = vim.treesitter.language.get_lang(label)
  return language and has_parser(language) and language or M.language_of("file." .. label)
end

function M.language_of(path)
  local filetype = path and vim.filetype.match({ filename = path })
  return filetype and vim.treesitter.language.get_lang(filetype)
end

-- Joins sorted line numbers into { first, last } ranges.
local function ranges_of(wanted)
  local ranges = {}
  for _, line in ipairs(wanted) do
    local range = ranges[#ranges]
    if range and line <= range[2] + 1 then
      range[2] = line
    else
      ranges[#ranges + 1] = { line, line }
    end
  end
  return ranges
end

-- Adds one mark for every line that the node covers.
local function add_marks(result, lines, range, node, highlight)
  local first, from, last, to = node:range()
  for row = first, math.min(last, range[2] - range[1]) do
    local line = row + range[1]
    local start = row == first and from or 0
    local stop = row == last and to or #lines[line]
    if stop > start then
      result[line] = result[line] or {}
      table.insert(result[line], { start, stop, highlight, #result[line] })
    end
  end
end

-- The last mark wins where marks overlap, so inner nodes and later patterns come last.
local function outer_first(marks)
  table.sort(marks, function(a, b)
    if a[1] ~= b[1] then
      return a[1] < b[1]
    elseif a[2] ~= b[2] then
      return a[2] > b[2]
    end
    return a[4] < b[4]
  end)
end

-- Returns { [line] = { { from, to, highlight }, ... } } for the wanted lines, or for all lines.
-- The second result is true when colours will be available after on_load.
function M.marks(lines, language, wanted)
  local result = {}
  if not language or #lines == 0 or #(wanted or lines) > max_lines or loaded[language] == false or not has_parser(language) then
    return result, false
  end
  local queries = loaded[language]
  if not queries then
    if not loading[language] then
      loading[language] = true
      vim.schedule(function()
        load(language)
      end)
    end
    return result, true
  end

  -- Each range is parsed on its own, so a small change in a long file stays cheap.
  for _, range in ipairs(wanted and ranges_of(wanted) or { { 1, #lines } }) do
    local text = table.concat(lines, "\n", range[1], range[2])
    local root = new_parser(text, language):parse()[1]:root()
    for _, query in ipairs(queries) do
      for id, node in query:iter_captures(root, text) do
        local name = query.captures[id]
        if name:sub(1, 1) ~= "_" and name ~= "spell" and name ~= "nospell" then
          add_marks(result, lines, range, node, "@" .. name .. "." .. language)
        end
      end
    end
  end
  for _, marks in pairs(result) do
    outer_first(marks)
  end
  return result, false
end

return M
