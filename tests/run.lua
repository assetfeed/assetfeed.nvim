-- Run: nvim --headless -u NONE -l tests/run.lua   (from the repository root)
vim.opt.runtimepath:prepend(vim.fn.getcwd())
vim.cmd("runtime plugin/assetfeed.lua")

local af = require("assetfeed")
local core = require("assetfeed.core")

local failed = 0
local function eq(name, got, want)
  if not vim.deep_equal(got, want) then
    failed = failed + 1
    print(("FAIL %s\n  got:  %s\n  want: %s"):format(name, vim.inspect(got), vim.inspect(want)))
  else
    print("ok   " .. name)
  end
end

-- paragraphs
local p = core.paragraphs({ "a  b", "c", "", "", "d" }, 10)
eq("paragraph split", { #p, p[1].text, p[1].first, p[1].last, p[2].text, p[2].first }, { 2, "a b c", 10, 11, "d", 14 })

-- parse
local body = vim.json.encode({
  success = true,
  data = {
    status = "ok", verdict = "AI", ai_fraction = 0.6, words = 120,
    windows = {
      { paragraphs = { 0 }, words = 60, score = 0.91, verdict = "AI" },
      { paragraphs = { 1 }, words = 60, score = 0.2, verdict = "HUMAN" },
      { paragraphs = { 1, 2 }, words = 60, score = 0.5, verdict = "UNSURE" },
    },
  },
})
local r = core.parse(200, body)
eq("parse share+verdict", { r.ai_fraction, r.verdict, r.words }, { 0.6, "AI", 120 })
local f = core.flagged(r.segments)
eq("flagged order", { #f, f[1].index, f[1].segment.verdict, f[2].index, f[2].segment.verdict }, { 3, 0, "AI", 1, "UNSURE" })
eq("401", select(2, core.parse(401, "")), core.messages.http[401])
eq("402", select(2, core.parse(402, "")), core.messages.http[402])
eq("429", select(2, core.parse(429, "")), core.messages.http[429])
eq("500 generic", select(2, core.parse(500, "")), core.messages.failed)
eq("too_short", select(2, core.parse(200, '{"data":{"status":"too_short"}}')), core.messages.too_short)
eq("language", select(2, core.parse(200, '{"data":{"status":"unsupported_language"}}')), core.messages.unsupported_language)
eq("bad json", select(2, core.parse(200, "nope")), core.messages.failed)

-- check() with a mocked transport: diagnostics land on the right lines
local sent
af._request = function(key, req, _, cb)
  sent = { key = key, req = vim.json.decode(req) }
  cb(200, body)
end
af.setup({ api_key = "k-test" })
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "intro", "", "first para", "continues", "", "third para", "x" })
vim.cmd("2,7AssetFeedCheck")
vim.wait(500, function()
  return #vim.diagnostic.get(0, { namespace = af.ns }) > 0
end)
local d = vim.diagnostic.get(0, { namespace = af.ns })
eq("request text", sent.req.text, "first para continues\nthird para x")
eq("request key", sent.key, "k-test")
eq("diagnostic count", #d, 2)
eq("diagnostic lines", { d[1].lnum, d[1].end_lnum, d[2].lnum }, { 2, 3, 5 })
eq("diagnostic text", d[1].message, "Likely AI-written. AI score 91%")
vim.cmd("AssetFeedClear")
eq("cleared", #vim.diagnostic.get(0, { namespace = af.ns }), 0)

-- real transport path with a fake curl on PATH: key must not appear in argv
local dir = vim.fn.tempname()
vim.fn.mkdir(dir, "p")
local script = dir .. "/curl"
vim.fn.writefile({
  "#!/bin/sh",
  'echo "$@" > "' .. dir .. '/argv"',
  'cat > "' .. dir .. '/stdin"',
  "printf '%s\\n%s' '{\"data\":{\"status\":\"ok\",\"verdict\":\"HUMAN\",\"ai_fraction\":0,\"words\":80,\"windows\":[]}}' 402",
}, script)
vim.fn.setfperm(script, "rwxr-xr-x")
vim.env.PATH = dir .. ":" .. vim.env.PATH
local got
af._request = nil
package.loaded["assetfeed"] = nil
af = require("assetfeed")
af._request("secret-key", '{"text":"hi"}', 5, function(code, out)
  got = { code, out }
end)
vim.wait(2000, function()
  return got ~= nil
end)
eq("curl output parsed", got[1], 402)
eq("key not in argv", table.concat(vim.fn.readfile(dir .. "/argv"), " "):find("secret-key", 1, true), nil)
eq("key on stdin", table.concat(vim.fn.readfile(dir .. "/stdin"), "\n"), 'header = "Authorization: Bearer secret-key"')

-- curl missing or failing -> code 0
vim.env.PATH = "/nonexistent"
got = nil
af._request("k", "{}", 5, function(code)
  got = { code }
end)
vim.wait(2000, function()
  return got ~= nil
end)
eq("curl missing", got[1], 0)

print(failed == 0 and "ALL PASSED" or (failed .. " FAILED"))
vim.cmd(failed == 0 and "qa!" or "cq!")
