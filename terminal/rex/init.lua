-- DO NOT MODIFY IN PLACE. Change in agent-rig (terminal/rex/) and run install.sh,
-- then: rex config check && rex config reload

-- Modifiers in caps-layer home-row order: ctrl, shift, alt, cmd. Layout: terminal/REX.md.

rex.bind("alt+cmd+s", "pane.split", { direction = "right" })
rex.bind("ctrl+alt+cmd+s", "pane.split", { direction = "down" })

for _, dir in ipairs({ "up", "down", "left", "right" }) do
  rex.bind("alt+cmd+" .. dir, "pane.focus", { direction = dir })
  -- amount is a percentage of the split (default 5), not Ghostty's pixels.
  rex.bind("shift+cmd+" .. dir, "pane.resize", { direction = dir })
end

require("panes")
require("sessions")

rex.bind("alt+cmd+z", "pane.zoom")
rex.bind("alt+cmd+0", "pane.balance")

rex.bind("cmd+up", "client.prompt.previous")
rex.bind("cmd+down", "client.prompt.next")

rex.bind("alt+cmd+pageup", "client.tab.previous")
rex.bind("alt+cmd+pagedown", "client.tab.next")
rex.bind("shift+alt+cmd+pageup", "client.tab.move.backward")
rex.bind("shift+alt+cmd+pagedown", "client.tab.move.forward")
rex.bind("shift+cmd+pageup", "client.navigate.back")
rex.bind("shift+cmd+pagedown", "client.navigate.forward")
rex.bind("shift+cmd+r", "client.tab.rename")
rex.bind("shift+cmd+b", "client.tab.move_to_new_window")

-- Overrides Rex's default ⌘K (Change Session).
rex.bind("cmd+k", "pane.go_to")
rex.bind("shift+cmd+k", "session.switch")

-- Back/forward in fresh; Rex's default is Focus Previous/Next Pane.
rex.unbind("cmd+[")
rex.unbind("cmd+]")

-- Server preview.25 lacks the documented built-in pi rule; drop this once it ships.
rex.set("resume.trust.pi", {
  command = { "pi", "--session", rex.match.uuid },
})

-- Block plugins need Rex server 1.1.0; without the guard an older one loses every binding above.
if rex.plugin then
  rex.plugin{ name = "dialogue", module = "dialogue" }
  rex.plugin{ name = "kaomoji", module = "kaomoji" }
  rex.plugin{ name = "usage", module = "usage" }

  local function popup(name, title, description, block)
    rex.action{
      name = name, title = title, description = description,
      run = function(ctx)
        local _, err = rex.session.new_split{
          anchor_id = ctx.block_id, direction = "horizontal", side = "after", ratio = 0.6, focus = true,
          layout = { block = block },
        }
        if err ~= nil then error(err, 0) end
      end,
    }
  end
  popup("kaomoji_pick", "Pick a Kaomoji", "Open the kaomoji picker beside this pane. It closes once you copy a face.",
    { flavor = "org.clabs.kaomoji.picker", options = { close_after_copy = true } })
  popup("agent_usage", "Agent Usage", "Show what Claude and pi used today and this week beside this pane. Escape closes it.",
    { flavor = "org.clabs.agent.usage" })

  -- ⌥⌘B is the prefix for opening blocks.
  rex.bind("alt+cmd+b>k", "kaomoji_pick")
  rex.bind("alt+cmd+b>u", "agent_usage")
end
