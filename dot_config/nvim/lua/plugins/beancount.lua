-- cSpell: words rledger rustledger
local enable_beancount = vim.fn.has("nvim-0.11") == 1

local function check_beancount_deps()
  local fidget = require("fidget")

  if vim.fn.executable('rledger-lsp') == 0 then
    fidget.notify(
      'Warning: rledger-lsp not found in PATH.',
      vim.log.levels.WARN,
      { ttl = 30 }
    )
  end
end

local guess_ns = vim.api.nvim_create_namespace("beancount_guess")

local function apply_guess()
  local buf = vim.api.nvim_get_current_buf()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local idx = row - 1
  local line_count = vim.api.nvim_buf_line_count(buf)

  local cur = vim.api.nvim_buf_get_lines(buf, idx, idx + 1, false)[1]
  if not cur or cur == "" then
    vim.notify("Cursor is not on a transaction block", vim.log.levels.WARN)
    return
  end

  -- Find exact [start_row, end_row) of the transaction block around the cursor
  local start_row = idx
  while start_row > 0 do
    local prev = vim.api.nvim_buf_get_lines(buf, start_row - 1, start_row, false)[1]
    if prev == "" then break end
    start_row = start_row - 1
  end

  local end_row = idx + 1
  while end_row < line_count do
    local next_line = vim.api.nvim_buf_get_lines(buf, end_row, end_row + 1, false)[1]
    if next_line == "" then break end
    end_row = end_row + 1
  end

  local block_lines = vim.api.nvim_buf_get_lines(buf, start_row, end_row, false)
  local input = table.concat(block_lines, "\n") .. "\n"
  local before_tick = vim.api.nvim_buf_get_changedtick(buf)

  local budget_root = vim.fs.joinpath(vim.env.HOME, "budget")
  local guess_binary = vim.fs.joinpath(budget_root, "scripts/guess.py")
  local journal_file = vim.fs.joinpath(budget_root, "main.bean")

  vim.system(
    { guess_binary, "--json", "--file=" .. journal_file },
    { stdin = input },
    function(obj)
      vim.schedule(function()
        if not vim.api.nvim_buf_is_valid(buf) then
          return
        end
        if obj.code ~= 0 then
          vim.notify("guess.py error: " .. obj.stderr, vim.log.levels.ERROR)
          return
        end
        if vim.api.nvim_buf_get_changedtick(buf) ~= before_tick then
          vim.notify("Buffer changed while guessing; skipped", vim.log.levels.WARN)
          return
        end

        local ok, data = pcall(vim.json.decode, obj.stdout)
        if not ok or type(data) ~= "table" then
          vim.notify("Failed to parse guess.py JSON output", vim.log.levels.ERROR)
          return
        end

        if not data.matched then
          vim.notify(data.message or "No match found", vim.log.levels.INFO)
          return
        end

        -- Replace the incomplete block in-place with the clean guessed entry
        vim.api.nvim_buf_set_lines(buf, start_row, end_row, false, data.guessed_lines)

        -- Show matched historical entry as virtual lines above (auto-clears on move/undo/edit)
        vim.api.nvim_buf_clear_namespace(buf, guess_ns, 0, -1)
        local virt_lines = {}
        for _, line in ipairs(data.matched_lines) do
          table.insert(virt_lines, { { line, "Comment" } })
        end
        table.insert(virt_lines, { { "; (move on to keep, or press u to undo)", "DiagnosticHint" } })

        vim.api.nvim_buf_set_extmark(buf, guess_ns, start_row, 0, {
          virt_lines = virt_lines,
          virt_lines_above = true,
        })

        local after_tick = vim.api.nvim_buf_get_changedtick(buf)
        local after_cursor = vim.api.nvim_win_get_cursor(0)
        local group = vim.api.nvim_create_augroup("BeancountGuessPreview_" .. buf, { clear = true })
        vim.api.nvim_create_autocmd(
          { "CursorMoved", "CursorMovedI", "InsertEnter", "TextChanged", "BufLeave" },
          {
            group = group,
            buffer = buf,
            callback = function(ev)
              if ev.event == "TextChanged" and vim.api.nvim_buf_get_changedtick(buf) == after_tick then
                return false
              end
              if ev.event == "CursorMoved" then
                local pos = vim.api.nvim_win_get_cursor(0)
                if pos[1] == after_cursor[1] and pos[2] == after_cursor[2] then
                  return false
                end
              end
              vim.api.nvim_buf_clear_namespace(buf, guess_ns, 0, -1)
              return true
            end,
          }
        )
      end)
    end
  )
end

return {
  {
    "nathangrigg/vim-beancount", -- cspell:disable-line
    lazy = true,
    ft = { "beancount" },
    dependencies = {
      -- cspell:disable
      "j-hui/fidget.nvim",
      "neovim/nvim-lspconfig",
      "saghen/blink.cmp",
      -- cspell:enable
    },
    cond = enable_beancount,

    config = function()
      vim.api.nvim_create_autocmd('FileType', {
        pattern = 'beancount',
        callback = function()
          check_beancount_deps()
          vim.opt_local.foldmethod = "manual"
        end,
      })

      vim.keymap.set('n', '<leader>bg', apply_guess,
        { desc = "Budget: Guess account" })

      -- Disable beancount-language-server because we use rledger now.
      vim.lsp.enable('beancount', false)

      vim.lsp.config('rledger', {
        cmd = { 'rledger-lsp' },
        filetypes = { 'beancount' },
        root_markers = { '.git', 'main.bean' },
        settings = {},
      })
      vim.lsp.enable('rledger')
    end
  },
}
