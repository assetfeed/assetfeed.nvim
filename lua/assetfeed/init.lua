local core = require("assetfeed.core")

local M = {}

M.config = { api_key = nil, timeout = 60 }
M.ns = vim.api.nvim_create_namespace("assetfeed")

function M.setup(opts)
  M.config = vim.tbl_extend("force", M.config, opts or {})
end

local function api_key()
  local key = M.config.api_key
  if type(key) ~= "string" or vim.trim(key) == "" then
    key = vim.env.ASSETFEED_API_KEY
  end
  key = type(key) == "string" and vim.trim(key) or ""
  -- The key goes into a curl config line; refuse characters that would break out of it.
  if key == "" or key:find('[%c"\\]') then
    return nil
  end
  return key
end

local function notify(msg, level)
  vim.notify("AssetFeed: " .. msg, level or vim.log.levels.INFO)
end

--- POST the check with curl. The key is passed on stdin and the body through a
--- temporary file, so neither shows up in the process list. Calls cb(code, body);
--- code is 0 when curl could not run or reach the host.
function M._request(key, body, timeout, cb)
  local tmp = vim.fn.tempname()
  vim.fn.writefile({ body }, tmp, "b")
  local cmd = {
    "curl", "-sS", "--max-time", tostring(timeout), "-X", "POST",
    "-H", "Content-Type: application/json", "-H", "Accept: application/json",
    "--data-binary", "@" .. tmp, "-w", "\n%{http_code}", "-K", "-", core.ENDPOINT,
  }
  local function done(code, out)
    os.remove(tmp)
    vim.schedule(function()
      cb(code, out)
    end)
  end
  local started = pcall(vim.system, cmd, { stdin = ('header = "Authorization: Bearer %s"\n'):format(key), text = true }, function(res)
    local out, status = (res.stdout or ""):match("^(.*)\n(%d+)%s*$")
    if res.code ~= 0 or not status then
      return done(0, "")
    end
    done(tonumber(status), out)
  end)
  if not started then
    done(0, "")
  end
end

--- Check lines line1..line2 (1-based, inclusive) of the current buffer.
function M.check(line1, line2)
  local bufnr = vim.api.nvim_get_current_buf()
  local paragraphs = core.paragraphs(vim.api.nvim_buf_get_lines(bufnr, line1 - 1, line2, false), line1 - 1)
  if #paragraphs == 0 then
    return notify(core.messages.nothing, vim.log.levels.WARN)
  end
  local key = api_key()
  if not key then
    return notify(core.messages.no_key, vim.log.levels.ERROR)
  end

  local texts = {}
  for i, p in ipairs(paragraphs) do
    texts[i] = p.text
  end
  vim.diagnostic.reset(M.ns, bufnr)
  notify(core.messages.checking)

  M._request(key, vim.json.encode({ text = table.concat(texts, "\n") }), M.config.timeout, function(code, body)
    local result, err
    if code == 0 then
      err = core.messages.unreachable
    else
      result, err = core.parse(code, body)
    end
    if not result then
      return notify(err, vim.log.levels.ERROR)
    end
    if vim.api.nvim_buf_is_valid(bufnr) then
      local diagnostics = {}
      for _, item in ipairs(core.flagged(result.segments)) do
        local p = paragraphs[item.index + 1]
        if p then
          diagnostics[#diagnostics + 1] = {
            lnum = p.first,
            end_lnum = p.last,
            col = 0,
            severity = item.segment.verdict == "AI" and vim.diagnostic.severity.WARN or vim.diagnostic.severity.INFO,
            source = "AssetFeed",
            message = core.describe(item.segment),
          }
        end
      end
      vim.diagnostic.set(M.ns, bufnr, diagnostics)
    end
    vim.lsp.util.open_floating_preview(core.summary(result, paragraphs), "markdown", { border = "rounded", focus_id = "assetfeed" })
  end)
end

function M.clear()
  vim.diagnostic.reset(M.ns)
end

return M
