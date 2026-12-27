local tiers = {"compact","nanite","quantum","singularity"}
local items_per_tier = settings.startup["omnicompression_multiplier"].value
local SA = script.active_mods["space-age"]

local function find_tier(class_name)
    for index, tier in pairs(tiers) do
        if class_name:find(tier .. "$") then -- Only look at end
            return index, tier
        end
    end
end

local function flying_text(player, string)
    player.create_local_flying_text{
        text = string,
        create_at_cursor = true
    }
end

local function in_table(element, tab)
    for _, t in pairs(tab) do
        if element == t then return true end
    end
    return false
end

script.on_event("decompress-stack", function(event)
    local player = game.players[event.player_index]
    if player.force.technologies["compression-hand"].researched == true then
        if player.cursor_stack and player.cursor_stack.valid_for_read then
            local item = player.cursor_stack 
            if item.name:find("^compressed%-") then
                local decompressed = item.name:gsub("^compressed%-", "")
                if player.can_insert(decompressed) then
                    flying_text(player, "+[img=item."..decompressed.."]")
                    --flying_text(player, "-[img=item."..item.name.."]")
                    if item.count > 1 then
                        item.count=item.count-1
                    else
                        item.clear()
                    end
                    player.insert({
                        name = decompressed,
                        count = math.min(prototypes.item[decompressed].stack_size, 65535)
                    })-- Defaults to a stack?
                    return -- Don't bother continuing
                end
            end
            local tier_num, tier_name = find_tier(item.name)
            if tier_num and tiers[tier_num-1] then-- Remove tier, repl with previous tier
                local decompressed = item.name:gsub(tier_name .. "$", tiers[tier_num-1])
                if player.can_insert(decompressed) then
                    flying_text(player, "+[img=item."..decompressed.."]")
                    --flying_text(player, "-[img=item."..item.name.."]")
                    if item.count > 1 then
                        item.count=item.count-1
                    else
                        item.clear()
                    end
                    player.insert({
                        name = decompressed,
                        count = items_per_tier
                    })-- Defaults to a stack?
                end
            end
        end
    end
end)

local function compression_planner(event, log_only)
    if event.item == "compression-planner" then
        local player = game.players[event.player_index]
        local surface = player.surface
        local entities = prototypes.entity
        local items = prototypes.item
        local remainder, iremainder = 0, 0
        local result_table = {}
        for key, entity in pairs(event.entities) do
            if entity.valid and entity.type == "resource" and #entity.prototype.mineable_properties.products > 0 and not
            (entity.name:find("^compressed") or entity.name:find("^concentrated")) then
                local results = entity.prototype.mineable_properties.products
                local result = results[1]
                -- Store the relevant entity properties, we'll add to this table as we calculate
                local ent = {
                    position = entity.position,
                    force = entity.force
                }
                local size
                local min = entity.initial_amount
                local amount = entity.amount
                local output_amount = amount
                if result.type == "item" and entities["compressed-resource-"..entity.name] then
                    size = items[result.name].stack_size
                    ent.name = "compressed-resource-" .. entity.name
                elseif result.type == "fluid" and entities["concentrated-resource-"..entity.name] then
                    size = 50
                    ent.name = "concentrated-resource-" .. entity.name
                end

                if size then -- We have valid output, continue
                    -- Do our final division
                    if min then
                        output_amount = (amount / min) * min
                        min = min / size
                        iremainder = iremainder + (min % 1) -- New remainder, add what floor removes
                        if iremainder > 1 then -- We'll add if we're greater than 1
                            min = min + math.floor(iremainder)
                            iremainder = iremainder % 1
                        end
                        min = math.floor(min)
                    end
                    output_amount = output_amount / size
                    if result.type == "item" then -- If not infinite, we'll add to our remainder.
                        remainder = remainder + (output_amount % 1) -- New remainder, add what floor removes
                        if remainder > 1 then -- We'll add if we're greater than 1
                            output_amount = output_amount + math.floor(remainder)
                            remainder = remainder % 1
                        end
                        output_amount = math.floor(output_amount)
                    end
                    -- Floor our actual output
                    --output_amount = math.max(1, math.floor(output_amount))
                    -- Apply to infinite or non-infinite respectively
                    ent.initial_amount = min
                    ent.amount = output_amount
                    if not log_only then-- Actually do the thing
                        entity.destroy()
                        if output_amount >= 1 then
                            local res = surface.create_entity(ent)
                            if ent.initial_amount and ent.initial_amount > 0 then
                                res.initial_amount = ent.initial_amount
                            end
                        end
                    else -- Or don't do the thing
                        result_table[result.name] = result_table[result.name] or {}
                        -- Alias and store
                        local res_table = result_table[result.name]
                        res_table.source_amount = (res_table.source_amount or 0) + entity.amount
                        res_table.dest_name = (
                            result.type == "item" and "compressed-" .. result.name or
                            "concentrated-" .. result.name
                        )
                        res_table.dest_amount = (res_table.dest_amount or 0) + (output_amount >= 1 and ent.amount or 0)
                        res_table.type = result.type
                    end
                end
            end
        end
        if log_only then
            for source_name, properties in pairs(result_table) do
                if properties.dest_amount >= 1 then
                    player.print(string.format(
                        "[img=entity.%s](%d)->[img=%s.%s](%d), ratio is %d:1.",
                        source_name,
                        properties.source_amount,
                        properties.type,
                        properties.dest_name,
                        properties.dest_amount,
                        math.floor(properties.source_amount/properties.dest_amount+0.5)--Equiv to rounding
                    ))
                end
            end
        end
    end
end

script.on_event(defines.events.on_rocket_launched, function(event)
--script.on_event(defines.events.on_cargo_pod_finished_ascending, function(event)
    log(serpent.block(event))
    if not SA then
        local rocket = event.rocket
        if not rocket then
            return
        end
        --Silo has packs, rocket has satellite
        local cargo_pod = rocket.cargo_pod
        --local cargo_pod = event.cargo_pod
        local cargo_inv = cargo_pod.get_inventory(defines.inventory.cargo_unit)
        local cargo_dest = cargo_pod.cargo_pod_destination

        if cargo_inv then --and silo_inv then
            -- There can be many things!
            for _, satellite in pairs(cargo_inv.get_contents()) do
                if satellite.name:find("^compressed%-") and #prototypes.item[satellite.name].rocket_launch_products > 0 then
                    -- Naughty naughty!
                    if not rocket.prototype.name:find("^compressed%-") then
                        local result_array = prototypes.item[satellite.name].rocket_launch_products or {}
                        local uncomp_satellite = satellite.name:gsub("^compressed%-", "")
                        local uncomp_result_array = prototypes.item[uncomp_satellite].rocket_launch_products
                        local has_spilled_satellites = false

                        --Stop launch productsfrom being transformed
                        cargo_pod.cargo_pod_destination = { station = cargo_dest.station, transform_launch_products = false, type = cargo_dest.type}
                        -- Time to spill
                        for i, result in pairs(result_array) do
                            -- Science
                            local normal_result = uncomp_result_array[i]
                            --Insert uncompressed science
                            cargo_inv.insert({name = normal_result.name, count = normal_result.amount})
                            cargo_dest.transform_launch_products = false
                            -- Satellites, if we haven't already
                            if not has_spilled_satellites then
                                local satellite_remainder = prototypes.item[normal_result.name].stack_size * result.amount -- Convert to uncompressed count
                                satellite_remainder = satellite_remainder / normal_result.amount -- Divide by result size
                                satellite_remainder = math.max(0, satellite_remainder - 1) -- Get our actual remainder

                                --Remove compressed satellite
                                cargo_inv.remove(satellite.name)

                                cargo_inv.insert({name = uncomp_satellite, count = satellite_remainder})
                                has_spilled_satellites = true
                            end
                        end
                    end
                end
            end
        end
    end
end )

if settings.startup["omnicompression_resource_compression"].value then
    script.on_event(defines.events.on_player_selected_area, compression_planner)

    script.on_event(defines.events.on_player_alt_selected_area, function(event)
        compression_planner(event, true)
    end)

    -------------------------
    ---Planner spawn logic---
    -------------------------

    local function get_planner_status(player)
        --return ["compression-mining"].researched
        return not not player.force.technologies["compression-mining"].researched
    end

    local function refresh_planner_status()
        for _, ply in pairs(game.players) do
            ply.set_shortcut_available("compression-planner-shortcut", get_planner_status(ply))
        end
    end

    local function spawn_planner(player_index)
        local player = game.players[player_index]
        local stack = player.cursor_stack
        --check if the cursor is valid and clear it before inserting (lets not void held items :) )
        if stack and stack.valid then
            player.clear_cursor()
            player.cursor_stack.set_stack({type="selection-tool",name = "compression-planner",count=1})
        end
    end

    --unlock compression planner after the tech is researtched
    script.on_event(defines.events.on_research_finished, function(event)
        local research = event.research
        if research.name == "compression-mining" then
            refresh_planner_status()
        end
    end)

    --Refresh planner activation when a player is created (doesnt work for sp, thanks cutscene)
    script.on_event(defines.events.on_player_created, function(event)
        refresh_planner_status()
    end)

    --Refresh planner activation when the cutscene is canceled
    script.on_event(defines.events.on_cutscene_cancelled, function(event)
        refresh_planner_status()
    end)

    --Refresh planner activation when tech effects are reset
    script.on_event(defines.events.on_technology_effects_reset, function(event)
        refresh_planner_status()
    end)

    --Refresh planner activation when omnidate is activated
    script.on_event(defines.events.on_console_chat, function(event)
        if event.player_index and game.players[event.player_index] then
            if event.message == "omnidate" then
                refresh_planner_status()
            end
        end
    end)

    --spawn compression planner when a player clicks the shortcut
    script.on_event(defines.events.on_lua_shortcut, function(event)
        -- dont need to check unlock status here since we enable/disable the button
        if event.prototype_name and event.prototype_name == "compression-planner-shortcut" then 
            spawn_planner(event.player_index)
        end
    end)

    --spawn compression planner when the hotkey is pressed (check unlock status)
    script.on_event("give-compression-planner", function(event)
        if get_planner_status(game.players[event.player_index]) == true then
            spawn_planner(event.player_index)
        end
    end)
end

-- Init Disco science ╰(*°▽°*)╯
local function init_discoscience()
    if
        not remote.interfaces.DiscoScience 
        or not remote.interfaces.DiscoScience.setIngredientColor 
        or not remote.interfaces.DiscoScience.getIngredientColor
    then
        log("DiscoScience not found, skipping compat")
        return
    end
    local sciencePackPrototypes = prototypes.get_item_filtered({{
        filter = "type",
        type = "tool"
    }})
    for name, proto in pairs(sciencePackPrototypes) do
        if not name:find("^compressed%-") then goto continue end

        local uncompressed_pack = sciencePackPrototypes[name:gsub("^compressed%-","")]
        if not uncompressed_pack then goto continue end

        local original_color = remote.call("DiscoScience", "getIngredientColor", uncompressed_pack.name)
        if not original_color then goto continue end

        log("Registering DiscoScience color for " .. name)
        remote.call("DiscoScience", "setIngredientColor", name, original_color)

        ::continue::
    end
end

----------------------
---Event functions---
----------------------

local function offshore_pump_placed(entity)
    local surface = entity.surface
    local pump_name = entity.name
    local f_tile_pos = entity.get_fluid_source_tile()
    local f_tile = surface.get_tile(f_tile_pos)

    --Get pump compression level
    local compr_tier = pump_name:match("([^-]*)$")
    if not in_table(compr_tier, tiers) then
        --Normal pump placed, do nothing
        return false
    end

    --Place compressed tile
    local compr_f_tile = f_tile.name.."-concentrated-grade-"..compr_tier
    if prototypes.tile[compr_f_tile] then
        surface.set_tiles(
            {{position = f_tile_pos, name = compr_f_tile}},
            true, --correct tiles
            false --remove colliding entities
        )

        --Replace offshore pump as the fluid to pump is only reset on placement
        local pump_data = {
            name = entity.name,
            position = entity.position,
            direction = entity.direction,
            force = entity.force,
            quality = entity.quality,
            player = entity.last_user,
            raise_built = false
        }
        if entity.valid then  -- set_tiles can remove colliding entities
            entity.destroy({ raise_destroy = false })
        end
        local new_pump = surface.create_entity(pump_data)
        if new_pump then
            return new_pump
        end
    end
end

local function offshore_pump_removed(entity)
    local surface = entity.surface
    local pump_name = entity.name
    local f_tile_pos = entity.get_fluid_source_tile()
    local f_tile = surface.get_tile(f_tile_pos)

    --Get pump compression level
    local compr_tier = pump_name:match("([^-]*)$")
    if not in_table(compr_tier, tiers) then
        --Normal pump removed, do nothing
        return false
    end

    --Place uncompressed tile
    local uncompr_f_tile = f_tile.name:gsub("%-concentrated%-grade%-"..compr_tier, "")
    if prototypes.tile[uncompr_f_tile] then
        surface.set_tiles(
            {{position = f_tile_pos, name = uncompr_f_tile}},
            true, --correct tiles
            false --remove colliding entities
        )
    end
end

local function on_init()
    init_discoscience()
end

local function on_entity_created(event)
    local entity = event.entity
    if entity and entity.valid and entity.type == "offshore-pump"then
        offshore_pump_placed(entity)
    end
end

local function on_entity_removed(event)
    local entity = event.entity
    if entity and entity.valid and entity.type == "offshore-pump" then
        offshore_pump_removed(entity)
    end
end

--Init
script.on_init(function() on_init() end)
script.on_configuration_changed(function() on_init() end)

--Entity creation
script.on_event(defines.events.on_built_entity, on_entity_created)
script.on_event(defines.events.on_robot_built_entity, on_entity_created)
script.on_event(defines.events.script_raised_built, on_entity_created)
script.on_event(defines.events.script_raised_revive, on_entity_created)

--Entity removal
script.on_event(defines.events.on_entity_died, on_entity_removed)
script.on_event(defines.events.on_pre_player_mined_item, on_entity_removed)
script.on_event(defines.events.on_player_mined_item, on_entity_removed)
script.on_event(defines.events.on_robot_pre_mined, on_entity_removed)
script.on_event(defines.events.on_robot_mined, on_entity_removed)
script.on_event(defines.events.script_raised_destroy, on_entity_removed)