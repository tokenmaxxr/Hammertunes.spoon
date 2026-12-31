local t = require("helper")

local PILL_ID = "live-activity-pill-com.apple.MediaRemoteUIService"

local function item(id, x, w, err)
  return {
    setTimeout = function() end,
    attributeValue = function(_, name)
      if name == "AXIdentifier" then return id, err end
      return name == "AXFrame" and x and { x = x, w = w } or nil
    end,
  }
end

-- `world.apps` is what the bundle-id lookup returns; `world.items` is the extras
-- bar's children, or nil when the accessibility read fails.
local function withMenuBar(fn)
  local savedHs = hs
  local world = { apps = { {} }, items = {} }
  _G.hs = {
    application = { applicationsForBundleID = function(id)
      t.eq(id, "com.apple.MenuBarAgent")
      return world.apps
    end },
    axuielement = { applicationElement = function()
      return {
        setTimeout = function() end,
        attributeValue = function(_, name)
          if name ~= "AXExtrasMenuBar" or not world.items then return nil end
          return { setTimeout = function() end, attributeValue = function(_, child)
            return child == "AXChildren" and world.items or nil
          end }
        end,
      }
    end },
  }
  local ok, err = pcall(function() fn(t.loadModule("nowplaying.lua"), world) end)
  _G.hs = savedHs
  if not ok then error(err, 0) end
end

t.test("nowplaying: detects only the Now Playing item", function()
  withMenuBar(function(nowplaying, world)
    t.eq(nowplaying.state(), { visible = false })
    world.items = { item("live-activity-pill-com.apple.other", 10, 20), item(nil) }
    t.eq(nowplaying.state().visible, false)
    world.items[#world.items + 1] = item(PILL_ID, 40, 60)
    t.eq(nowplaying.state(), { visible = true, frame = { x = 40, w = 60 } })
  end)
end)

t.test("nowplaying: the frame is the rightmost live activity", function()
  withMenuBar(function(nowplaying, world)
    world.items = { item(PILL_ID, 40, 60), item("live-activity-pill-com.apple.other", 110, 20),
      item("com.apple.menuextra.clock", 500, 30) }
    t.eq(nowplaying.state(), { visible = true, frame = { x = 110, w = 20 } })
  end)
end)

t.test("nowplaying: absent on macOS versions without the menu bar agent", function()
  withMenuBar(function(nowplaying, world)
    world.apps = {}
    t.eq(nowplaying.state(), { visible = false })
  end)
end)

t.test("nowplaying: a failed accessibility read is unknown, not absent", function()
  withMenuBar(function(nowplaying, world)
    world.items = nil
    t.eq(nowplaying.state(), nil)
  end)
end)

t.test("nowplaying: a display left of the primary has negative positions", function()
  withMenuBar(function(nowplaying, world)
    world.items = { item(PILL_ID, -700, 60), item("live-activity-pill-com.apple.other", -770, 60) }
    t.eq(nowplaying.state().frame, { x = -700, w = 60 })
  end)
end)

t.test("nowplaying: a failed item read is unknown, but a missing identifier is not", function()
  withMenuBar(function(nowplaying, world)
    world.items = { item(nil, nil, nil, "Attribute is not supported by target"), item(PILL_ID, 40, 60) }
    t.eq(nowplaying.state().visible, true)
    world.items[1] = item(nil, nil, nil, "Messaging failed")
    t.eq(nowplaying.state(), nil)
  end)
end)
