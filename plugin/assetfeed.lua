if vim.g.loaded_assetfeed then
  return
end
vim.g.loaded_assetfeed = 1

vim.api.nvim_create_user_command("AssetFeedCheck", function(opts)
  local first, last = opts.line1, opts.line2
  if opts.range == 0 then
    first, last = 1, vim.api.nvim_buf_line_count(0)
  end
  require("assetfeed").check(first, last)
end, { range = true, desc = "Check the selected lines or the buffer for AI writing" })

vim.api.nvim_create_user_command("AssetFeedClear", function()
  require("assetfeed").clear()
end, { desc = "Clear AssetFeed diagnostics" })
