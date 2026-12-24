-- Keys and the hint of the prompt buffers. agentic.nvim owns the buffers themselves.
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

-- actions: send, stop, answer(block, key).
function M.set_keys(buf, session, actions)
  if vim.b[buf].abnormal_prompt then
    return
  end
  vim.b[buf].abnormal_prompt = true
  remove_agentic_keys(buf)
  for key = 1, 9 do
    -- With text in the prompt a number is still a count.
    vim.keymap.set("n", tostring(key), function()
      local request = store.pending(session)[1]
      if not request or not M.is_empty(buf) then
        return tostring(key)
      end
      vim.schedule(function()
        actions.answer(request, key)
      end)
      return ""
    end, { buffer = buf, expr = true, nowait = true, desc = "Answer the agent" })
  end
  vim.keymap.set("n", "<CR>", actions.send, { buffer = buf, desc = "Send the prompt" })
  vim.keymap.set("i", "<C-s>", actions.send, { buffer = buf, desc = "Send the prompt" })
  vim.keymap.set("i", "<CR>", function()
    if completes_more() then
      return "<C-y>"
    end
    -- <C-y> closes the menu and keeps the chosen text. <C-e> would bring back what was typed.
    local close_menu = vim.fn.pumvisible() == 1 and "<C-y>" or ""
    return close_menu .. "<Cmd>lua require('abnormal.workspace').send_prompt()<CR>"
  end, { buffer = buf, expr = true, desc = "Accept the completion, or send the prompt" })
  for _, key in ipairs({ "<C-j>", "<S-CR>", "<M-CR>" }) do
    vim.keymap.set("i", key, "<CR>", { buffer = buf, desc = "New line" })
  end
  -- Without "popup", which draws a second window with the same text next to the menu.
  vim.bo[buf].completeopt = "menu,menuone,noinsert,fuzzy"
  -- Completion plugins would open a second menu over this one.
  vim.b[buf].completion = false
  vim.keymap.set("n", "<C-c>", actions.stop, { buffer = buf, desc = "Stop the agent" })
  api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    buffer = buf,
    callback = function()
      M.draw_hint(buf, session)
    end,
  })
end

return M
