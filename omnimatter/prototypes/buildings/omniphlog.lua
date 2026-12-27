--Burner
local phlog_cost = {}
if mods["angelsindustries"] and angelsmods.industries.components then
    phlog_cost = {
        {name="block-construction-1", amount=3, type = "item"},
        {name="block-electronics-0", amount=1, type = "item"},
        {name="block-fluidbox-1", amount=2, type = "item"},
        {name="block-omni-0", amount=1, type = "item"}
    }
else
    phlog_cost = {
        {name = "omnicium-plate", amount = 8, type = "item"},
        {name = "copper-plate", amount = 4, type = "item"},
        {name = "omnite-brick", amount = 4, type = "item"},
    }
end

local circuit_con = data.raw["assembling-machine"]["assembling-machine-1"].circuit_connector

BuildGen:create("omnimatter","burner-omniphlog"):
    noTech():
    setIcons({"omniphlog", 32}):
    setBurner(0.75,1):
    setEmissions(5.5):
    setStacksize(50):
    setWeight(40000):
    setSubgroup("omniphlog"):
    setOrder("a[omniphlog-burner]"):
    setReplace("omniphlog"):
    setNextUpgrade("omniphlog-1"):
    setSize(3):
    setEnergy(5):
    setCrafting("omniphlog"):
    setFluidBox("XWX.XXX.XKX", true):
    setUsage(300):
    setGraphics({
        animation = {
            layers = {
                {
                    filename = "__omnimatter__/graphics/entity/buildings/omniphlog.png",
                    priority = "extra-high",
                    width = 160,
                    height = 160,
                    frame_count = 36,
                    line_length = 6,
                    shift = {0.00, -0.05},
                    scale = 0.90,
                    animation_speed = 0.5
                },
            }
        }
    }):
    setIngredients(phlog_cost):
    setEnabled():
    setCircuitConnector(circuit_con):
    setCircuitMaxDistance(9):
    extend()

--Electric
local cost = OmniGen:create():
        building():
        setMissConstant(3):
        setPreRequirement("burner-omniphlog")

if mods["angelsindustries"] and angelsmods.industries.components then
    cost:setQuant("construction-block",5):
    setQuant("electric-block",2):
    setQuant("fluid-block",5):
    setQuant("logistic-block",1):
    setQuant("omni-block",1)
else
    cost:setQuant("omniplate",10):
    setQuant("plates",20):
    setQuant("gear-box",15)
end

BuildChain:create("omnimatter","omniphlog"):
    setSubgroup("omniphlog"):
    setLocName("omniphlog"):
    setIngredients(cost:ingredients()):
    setIcons({"omniphlog", 32}):
    setEnergy(5):
    setUsage(function(level,grade) return (200+100*grade).."kW" end):
    setEmissions(function(level,grade) return math.max(3.8 - ((grade-1) * 0.2), 0.1) end):
    addElectricIcon():
    setReplace("omniphlog"):
    setStacksize(50):
    setWeight(40000):
    setSize(3):
    setTechName("omnitech-omnitractor-electric"):
    setFluidBox("XWX.XXX.XKX", true):
    setLevel(omni.max_tier):
    setSoundWorking("ore-crusher"):
    setSoundVolume(2):
    setModSlots(function(levels,grade) return grade end):
    setCrafting("omniphlog"):
    setSpeed(function(levels,grade) return 0.5+grade/2 end):
    setGraphics({
        animation = {
            layers = {
                {
                    filename = "__omnimatter__/graphics/entity/buildings/omniphlog.png",
                    priority = "extra-high",
                    width = 160,
                    height = 160,
                    frame_count = 36,
                    line_length = 6,
                    shift = {0.00, -0.05},
                    scale = 0.90,
                    animation_speed = 0.5
                },
            }
        }
    }):
    setOverlay("tractor-over"):
    setCircuitConnector(circuit_con):
    setCircuitMaxDistance(9):
    extend()

local fbox_positions = {
    {
        {
            0.0,
            -0.8--    --0.8
        },
        {
            0.95,--     0.95,
            0.0
        },
        {
            0.0,
            1.0,--      1.0
        },
        {
            -1.0,--     -1.0,
            0.0
        }
    },
    {
        {
            0.0,
            1.0,--      1.0
        },
        {
            -1.0,--     -1.0,
            0.0
        },
        {
            0.0,
            -0.8--     -0.8
        },
        {
            0.95,--      0.95,
            0.0
        }
    }
}
local shift = {
    north = {0, 0.0},
    east = {0.015, 0},
    south = {0, 0},
    west = {0, 0}
}

-- Adds an offset to a sprite, tolerating a missing shift, {x=,y=} shifts and layered sprites
local function shift_sprite(sprite, offset)
    if sprite.layers then
        for _, layer in pairs(sprite.layers) do shift_sprite(layer, offset) end
        return
    end
    local sh = sprite.shift or {0, 0}
    local x = sh[1] or sh.x or 0
    local y = sh[2] or sh.y or 0
    sprite.shift = {x + offset[1], y + offset[2]}
end

local function modify_fluidboxes(proto)
    local fboxes = proto.fluid_boxes
    proto.use_mirroring = true
    for I=1, #fboxes do
        -- Covers = no active connection
        fboxes[I].pipe_covers = pipecoverspictures()
        -- Move the north cover up a little
        fboxes[I].pipe_covers.north.layers[1].shift = {0, -0.05}
        -- Only south should draw "on top"
        fboxes[I].secondary_draw_orders = {
            north = -1,
            east = -1,
            south = 2,
            west = -1
        }
        -- Offset fluidbox
        fboxes[I].pipe_connections[1].positions = fbox_positions[I]
        -- Remove the "one size fits all" position table
        fboxes[I].pipe_connections[1].position = nil
        fboxes[I].pipe_picture = table.deepcopy(require("__base__/prototypes/entity/assembler-pictures").assembler3pipepictures)
        for dir, picture in pairs(fboxes[I].pipe_picture) do
            shift_sprite(picture, shift[dir] or {0, 0})
            -- Override the "assembler 3" tint
            picture.tint = {1, 0.9, 1, 1}
        end
    end
end

local is_comp_mode = mods["angelsindustries"] and angelsmods.industries.components
for i=1,settings.startup["omnimatter-max-tier"].value do
    if is_comp_mode then
        -- Remove previous tier buildings from the recipes
        if i == 1 then
            omni.lib.remove_recipe_ingredient("omniphlog-1", "burner-omniphlog")
        else
            omni.lib.remove_recipe_ingredient("omniphlog-"..i, "omniphlog-"..i-1)
        end
    end
    -- Modify our fluid boxes
    modify_fluidboxes(data.raw["assembling-machine"]["omniphlog-"..i])
end

-- Burner as well
modify_fluidboxes(data.raw["assembling-machine"]["burner-omniphlog"])