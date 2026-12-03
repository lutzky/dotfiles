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

local function append_guess()
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local buf = vim.api.nvim_get_current_buf()

  -- Collect the current transaction block up to the next blank line (within 10 lines)
  local lines = vim.api.nvim_buf_get_lines(buf, row - 1, row + 10, false)
  local block_lines = {}
  local insert_row = row
  for i, line in ipairs(lines) do
    if line == "" then
      insert_row = row - 2 + i
      break
    end
    table.insert(block_lines, line)
    insert_row = row - 1 + i
  end
  local input = table.concat(block_lines, "\n") .. "\n"

  local budget_root = vim.fs.joinpath(vim.env.HOME, "budget")
  local guess_binary = vim.fs.joinpath(budget_root, "scripts/guess.py")
  local journal_file = vim.fs.joinpath(budget_root, "main.bean")

  vim.system({ guess_binary, "--file=" .. journal_file }, { stdin = input }, function(obj)
    vim.schedule(function()
      if obj.code == 0 then
        local guess_output = vim.split(obj.stdout, "\n", { trimempty = true })
        vim.api.nvim_buf_set_lines(buf, insert_row, insert_row, false, guess_output)
      else
        print("Error: " .. obj.stderr)
      end
    end)
  end)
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

      vim.keymap.set('n', '<leader>bg', append_guess,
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
