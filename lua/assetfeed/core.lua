-- Pure helpers: paragraph splitting, response parsing, result text. No editor state.
local M = {}

M.ENDPOINT = "https://api.assetfeed.com/api/v1/ai-detector/checks"

M.messages = {
  no_key = "Add your AssetFeed API key: call require('assetfeed').setup({ api_key = '...' }) or set ASSETFEED_API_KEY.",
  nothing = "There is no text to check.",
  checking = "Checking for AI writing...",
  unreachable = "Could not reach the AI detector.",
  failed = "The AI check failed.",
  too_short = "The text is too short. The detector needs at least 50 words.",
  unsupported_language = "The detector supports English text only.",
  cannot_score = "The detector could not score this text.",
  http = {
    [401] = "The AI check needs a valid AssetFeed API key.",
    [402] = "Not enough credits for this check.",
    [429] = "Too many checks at once. Try again in a minute.",
    [503] = "The detector is busy. Try again in a minute.",
  },
  title = "AI writing check",
  share = "AI-written share",
  verdict = "Verdict",
  words = "Words checked",
  verdicts = { AI = "Likely AI-written", HUMAN = "Likely human-written", UNSURE = "Unsure" },
  flagged = "Flagged paragraphs",
  none_flagged = "No paragraphs were flagged.",
  disclaimer = "This is a probabilistic estimate, not proof.",
}

--- Blank-line separated blocks of `lines`, whitespace collapsed. `first` is the 0-based
--- buffer line of lines[1]. The detector reads one paragraph per line of the request text.
function M.paragraphs(lines, first)
  local out, cur = {}, nil
  for i, line in ipairs(lines) do
    local lnum = first + i - 1
    if line:match("^%s*$") then
      cur = nil
    else
      if not cur then
        cur = { parts = {}, first = lnum }
        out[#out + 1] = cur
      end
      cur.parts[#cur.parts + 1] = vim.trim(line)
      cur.last = lnum
    end
  end
  for _, p in ipairs(out) do
    p.text = (table.concat(p.parts, " "):gsub("%s+", " "))
    p.parts = nil
  end
  return out
end

local RANK = { HUMAN = 0, UNSURE = 1, AI = 2 }

local function verdict_of(v)
  local up = type(v) == "string" and v:upper() or ""
  return RANK[up] ~= nil and up or nil
end

local function num(v)
  return type(v) == "number" and v or nil
end

--- Turn an HTTP status and body into a result table, or nil plus a message.
function M.parse(code, body)
  local msgs = M.messages
  if code >= 400 then
    return nil, msgs.http[code] or msgs.failed
  end
  local ok, decoded = pcall(vim.json.decode, body)
  local data = ok and type(decoded) == "table" and decoded.data or nil
  if type(data) ~= "table" or type(data.status) ~= "string" then
    return nil, msgs.failed
  end
  if data.status == "too_short" then
    return nil, msgs.too_short
  elseif data.status == "unsupported_language" then
    return nil, msgs.unsupported_language
  elseif data.status ~= "ok" then
    return nil, msgs.cannot_score
  end

  local segments = {}
  if type(data.windows) == "table" then
    for _, w in ipairs(data.windows) do
      local v = type(w) == "table" and verdict_of(w.verdict) or nil
      if v then
        local paragraphs = {}
        for _, idx in ipairs(type(w.paragraphs) == "table" and w.paragraphs or {}) do
          if type(idx) == "number" then
            paragraphs[#paragraphs + 1] = idx
          end
        end
        local score = num(w.score)
        segments[#segments + 1] = {
          paragraphs = paragraphs,
          score = score and math.min(1, math.max(0, score)) or nil,
          verdict = v,
        }
      end
    end
  end
  return {
    verdict = verdict_of(data.verdict),
    ai_fraction = math.min(1, math.max(0, num(data.ai_fraction) or 0)),
    words = math.max(0, math.floor(num(data.words) or 0)),
    segments = segments,
  }
end

--- Paragraph indexes (0-based) covered by an AI or unsure segment, each with its
--- strongest segment, in document order.
function M.flagged(segments)
  local best = {}
  for _, s in ipairs(segments) do
    if s.verdict ~= "HUMAN" then
      for _, i in ipairs(s.paragraphs) do
        if not best[i] or RANK[s.verdict] > RANK[best[i].verdict] then
          best[i] = s
        end
      end
    end
  end
  local out = {}
  for i, s in pairs(best) do
    out[#out + 1] = { index = i, segment = s }
  end
  table.sort(out, function(a, b)
    return a.index < b.index
  end)
  return out
end

--- One line describing a flagged paragraph, for diagnostics and the result window.
function M.describe(segment)
  local label = M.messages.verdicts[segment.verdict]
  if segment.score then
    return ("%s. AI score %d%%"):format(label, math.floor(segment.score * 100 + 0.5))
  end
  return label
end

--- Lines for the result window.
function M.summary(result, paragraphs)
  local m = M.messages
  local lines = {
    m.title,
    "",
    ("%s: %d%%"):format(m.share, math.floor(result.ai_fraction * 100 + 0.5)),
    ("%s: %s"):format(m.verdict, m.verdicts[result.verdict or "UNSURE"]),
    ("%s: %d"):format(m.words, result.words),
    "",
    m.flagged,
  }
  local items = M.flagged(result.segments)
  local shown = 0
  for _, item in ipairs(items) do
    local p = paragraphs[item.index + 1]
    if p then
      shown = shown + 1
      lines[#lines + 1] = ("Lines %d-%d: %s."):format(p.first + 1, p.last + 1, M.describe(item.segment))
    end
  end
  if shown == 0 then
    lines[#lines + 1] = m.none_flagged
  end
  lines[#lines + 1] = ""
  lines[#lines + 1] = m.disclaimer
  return lines
end

return M
