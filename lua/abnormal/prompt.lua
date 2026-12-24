-- Keys and the hint of the prompt buffers. agentic.nvim owns the buffers themselves.
local actions = require("abnormal.actions")
local store = require("abnormal.store")

local api = vim.api
local M = {}

local namespace = api.nvim_create_namespace("abnormal_prompt")

function M.is_empty(buf)
  return api.nvim_buf_line_count(buf) == 1 and api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ""
end

function M.draw_hint(buf, session)
  api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
  if M.is_empty(buf) then
    api.nvim_buf_set_extmark(buf, namespace, 0, 0, { virt_text = { { "Message " .. session.agent, "AbDim" } }, virt_text_pos = "overlay" })
  end
end

-- Adds text below what is already written. previous is an older version of the text, which it replaces.
function M.add(buf, session, text, previous)
  local content = vim.trim(table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n"))
  local first, last = nil, nil
  if previous then
    first, last = content:find(previous, 1, true)
  end
  if first then
    content = content:sub(1, first - 1) .. text .. content:sub(last + 1)
  else
    content = content == "" and text or content .. "\n" .. text
  end
  local lines = vim.split(content, "\n", { plain = true })
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  M.draw_hint(buf, session)
  for _, win in ipairs(vim.fn.win_findbuf(buf)) do
    api.nvim_win_set_cursor(win, { #lines, #lines[#lines] })
  end
end

-- True when the selected item of the completion menu would change the text before the cursor.
local function completes_more()
  if vim.fn.pumvisible() == 0 then
    return false
  end
  local info = vim.fn.complete_info({ "selected", "items" })
  local item = info.items[info.selected + 1]
  local before = api.nvim_get_current_line():sub(1, api.nvim_win_get_cursor(0)[2])
  return item ~= nil and not vim.endswith(before, item.word)
end

-- agentic.nvim maps keys that open and close its own windows, which this workspace does not use.
local function remove_agentic_keys(buf)
  for _, mode in ipairs({ "n", "i", "x" }) do
    for _, map in ipairs(api.nvim_buf_get_keymap(buf, mode)) do
      if vim.startswith(map.desc or "", "Agentic:") and not map.desc:find("Paste image", 1, true) then
        pcall(vim.keymap.del, mode, map.lhs, { buffer = buf })
      end
    end
  end
end

function M.set_keys(buf, session)
  if vim.b[buf].abnormal_prompt then
    return
  end
  vim.b[buf].abnormal_prompt = true
  remove_agentic_keys(buf)
  actions.map_panel(buf, "prompt")
  actions.map_answers(buf, function()
    return M.is_empty(buf) and store.pending(session)[1]
  end)
  vim.keymap.set("i", "<C-s>", "<Cmd>lua require('abnormal.workspace').send_prompt()<CR>", { buffer = buf, desc = "Send the prompt" })
  vim.keymap.set("i", "<CR>", function()
    if completes_more() then
      return "<C-y>"
    end
    -- <C-y> closes the menu and keeps the chosen text. <C-e> would bring back what was typed.
    local close_menu = vim.fn.pumvisible() == 1 and "<C-y>" or ""
    return close_menu .. "<Cmd>lua require('abnormal.workspace').send_prompt()<CR>"
  end, { buffer = buf, expr = true, desc = "Accept the completion, or send the prompt" })
  for _, key in ipairs({ "<C-j>", "<S-CR>" }) do
    vim.keymap.set("i", key, "<CR>", { buffer = buf, desc = "New line" })
  end
  -- Without "popup", which draws a second window with the same text next to the menu.
  vim.bo[buf].completeopt = "menu,menuone,noinsert,fuzzy"
  -- Completion plugins would open a second menu over this one.
  vim.b[buf].completion = false
  api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    buffer = buf,
    callback = function()
      M.draw_hint(buf, session)
    end,
  })
end

return M
