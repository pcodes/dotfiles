-- The lang.markdown extra enables marksman. Its wiki-link and heading
-- completions aren't worth a language server for the markdown I write, so it
-- stays off; `enabled = false` also keeps mason from installing it.
return {
  {
    "neovim/nvim-lspconfig",
    opts = {
      servers = {
        marksman = { enabled = false },
      },
    },
  },
}
