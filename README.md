# assetfeed.nvim

Checks the selected lines or the current buffer with the AssetFeed AI Detector. It shows the AI-written share and the verdict in a floating window, and marks the paragraphs the detector flagged as diagnostics.

## Install

Requires Neovim 0.10 or newer and `curl`.

```lua
-- lazy.nvim
{
  "assetfeed/assetfeed.nvim",
  opts = { api_key = nil }, -- or set the ASSETFEED_API_KEY environment variable
}
```

## Use

1. Create an API key at [assetfeed.com/api-keys](https://assetfeed.com/api-keys?utm_source=assetfeed.nvim&utm_medium=readme). Set `ASSETFEED_API_KEY`, or pass `api_key` to `setup()`.
2. Run `:AssetFeedCheck` to check the whole buffer. Select lines in visual mode and run `:'<,'>AssetFeedCheck` to check only those lines.
3. A window shows the AI-written share, the verdict and the flagged paragraphs. The same paragraphs appear as diagnostics, with the AI score in the message. Run `:AssetFeedClear` to remove them.

The detector reads English text only and needs at least 50 words. The result is a probabilistic estimate, not proof. Paragraphs are the blocks of text separated by blank lines.

## Setup options

```lua
require("assetfeed").setup({
  api_key = nil, -- falls back to the ASSETFEED_API_KEY environment variable
  timeout = 60,  -- seconds to wait for the response
})
```

## Network use and privacy

- The text you check is sent to `https://api.assetfeed.com/api/v1/ai-detector/checks` with `curl`. Nothing is sent until you run `:AssetFeedCheck`.
- An AssetFeed API key is required. It is sent as a bearer token and is not written to disk by this plugin. It is passed to `curl` on standard input, so it does not appear in the process list.
- Checks made with an API key are not stored and are not used for training, see the [inference data policy](https://assetfeed.com/inference-data-policy?utm_source=assetfeed.nvim&utm_medium=readme).
- Each check uses AssetFeed credits. A text that can't be scored, such as one that is too short or not in English, is not charged. Free accounts get 100 credits a month. Pricing: [assetfeed.com/pricing](https://assetfeed.com/pricing?utm_source=assetfeed.nvim&utm_medium=readme).
- To try the detector without a key, use the free check in the browser: [assetfeed.com/ai-content-detector](https://assetfeed.com/ai-content-detector?utm_source=assetfeed.nvim&utm_medium=readme).
- API details: [assetfeed.com/ai-content-detector/api](https://assetfeed.com/ai-content-detector/api?utm_source=assetfeed.nvim&utm_medium=readme). Privacy policy: [assetfeed.com/privacy-policy](https://assetfeed.com/privacy-policy?utm_source=assetfeed.nvim&utm_medium=readme).

## Develop

`nvim --headless -u NONE -l tests/run.lua` runs the tests with a mocked transport. `luacheck .` runs the linter.

## License

MIT. Made by [AssetFeed](https://assetfeed.com?utm_source=assetfeed.nvim&utm_medium=readme).
