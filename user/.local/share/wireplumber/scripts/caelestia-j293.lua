-- The J293 speaker sink has a link-group of its own. WirePlumber 0.5.21
-- skips smart filters when the selected device is a non-smart filter.
local linking = require("linking-utils")
local filter = require("filter-utils")
local contour = "caelestia.j293.contour"

SimpleEventHook {
  name = "linking/caelestia-j293",
  after = "linking/get-filter-from-target",
  before = "linking/prepare-link",
  interests = { EventInterest { Constraint { "event.type", "=", "select-target" } } },
  execute = function(event)
    local _, om, stream, props, flags, target = linking:unwrap_select_target_event(event)
    if not target or target.properties["node.name"] ~= "audio_effect.j293-convolver" then return end
    local node = stream:get_associated_proxy("node")
    if not node or node.properties["media.class"] ~= "Stream/Output/Audio"
        or node.properties["node.link-group"] == contour
        or node.properties["node.name"] == contour .. ".out" then return end
    if not filter.is_filter_smart("input", contour) or filter.is_filter_disabled("input", contour) then return end
    local dest = filter.get_filter_target("input", contour)
    if not dest or dest.id ~= target.id then return end
    for candidate in om:iterate { type = "SiLinkable" } do
      if candidate.properties["node.name"] == contour and linking.canLink(props, candidate) then
        local compatible, passthrough = linking.checkPassthroughCompatibility(stream, candidate)
        if compatible then
          flags.can_passthrough = passthrough
          event:set_data("target", candidate)
        end
        return
      end
    end
  end
}:register ()
