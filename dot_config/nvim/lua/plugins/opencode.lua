return {
  "https://github.com/sudo-tee/opencode.nvim",
  cond = function()
    return vim.fn.executable("opencode") == 1
  end,
  dependencies = {
    "nvim-telescope/telescope.nvim",
    "MeanderingProgrammer/render-markdown.nvim",
    "saghen/blink.cmp",
  },
  opts = {
    server = {
      url = "http://localhost",
      port = 4096,
      password = "local_password",
    },
  },
}
