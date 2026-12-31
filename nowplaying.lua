-- Detects the Now Playing item macOS 27.3+ puts in the menubar. It already shows
-- the cover, so the pill drops its own artwork while that item is up, and sits
-- next to it.
local module = {}

local AGENT_BUNDLE_ID = "com.apple.MenuBarAgent"
local ACTIVITY_PREFIX = "live-activity-pill-"
local ITEM_ID = ACTIVITY_PREFIX .. "com.apple.MediaRemoteUIService"
-- Accessibility reads are synchronous; never let a busy agent stall the menubar.
local TIMEOUT_SEC = 0.25
-- An element without the attribute is an answer; any other error is a failed read.
local UNSUPPORTED = "Attribute is not supported by target"

-- Returns the attribute's value and whether reading it failed.
local function read(element, attribute)
  element:setTimeout(TIMEOUT_SEC)
  local value, err = element:attributeValue(attribute)
  return value, err ~= nil and err ~= UNSUPPORTED
end

-- Returns { visible = bool, frame = rect }, or nil when the menubar could not be
-- read. `frame` is the rightmost live activity; macOS keeps them together to the
-- left of every status item, so nothing of ours can go between them.
module.state = function()
  local app = hs.application.applicationsForBundleID(AGENT_BUNDLE_ID)[1]
  if not app then return { visible = false } end
  local agent = hs.axuielement.applicationElement(app)
  local extras = agent and read(agent, "AXExtrasMenuBar")
  local items = extras and read(extras, "AXChildren")
  if not items then return nil end
  local visible, last = false, nil
  for _, item in ipairs(items) do
    local id, failed = read(item, "AXIdentifier")
    -- Stop at the first failure, so a busy agent costs one timeout, not one per item.
    if failed then return nil end
    if id and id:sub(1, #ACTIVITY_PREFIX) == ACTIVITY_PREFIX then
      visible = visible or id == ITEM_ID
      local frame, frameFailed = read(item, "AXFrame")
      if frameFailed then return nil end
      if frame and (not last or frame.x + frame.w > last.x + last.w) then last = frame end
    end
  end
  return { visible = visible, frame = visible and last or nil }
end

return module
