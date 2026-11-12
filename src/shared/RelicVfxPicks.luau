-- The owner's VFX choice per relic, made in Studio with /vfxassign (walk up to an effect, press E to
-- take it, walk up to a relic, press E to put it on). `/vfxassign export` prints this table; paste it
-- here. The tool starts from these picks next time. Template names are the purchased-pack candidates
-- in ServerStorage.VfxCandidates (P### = +150VFX pack, A## = "Aura 1" pack).

local RelicVfxPicks = {}

-- stylua: ignore
RelicVfxPicks.Picks = {
} :: { [string]: string }

return RelicVfxPicks
