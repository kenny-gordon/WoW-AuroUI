-- AuroFishing's data: the fishing spell, what counts as a fishing pole, and
-- the lures with their skill bonus and the skill they need (EverFishing 0.4.1).
local _, fishing = ...

fishing.Data = {
    MAIN_HAND = 16,
    -- Weapons (2): fishing poles (20; 25 as EverFishing also accepts).
    POLE_CLASS = 2,
    POLE_SUBCLASSES = { [20] = true, [25] = true },
    SPELLS = { 7620, 131474 },
    LURES = {
        { id = 6529, bonus = 25, skill = 1 },     -- Shiny Bauble
        { id = 6530, bonus = 50, skill = 50 },    -- Nightcrawlers
        { id = 6811, bonus = 50, skill = 50 },    -- Aquadynamic Fish Lens
        { id = 6532, bonus = 75, skill = 100 },   -- Bright Baubles
        { id = 7307, bonus = 75, skill = 100 },   -- Flesh Eating Worm
        { id = 6533, bonus = 100, skill = 100 },  -- Aquadynamic Fish Attractor
    },
}
