local _ = require("gettext")

return {
    { id = "klondike",   name = _("Klondike"),    description = _("Classic solitaire with draw-1/draw-3 modes"),   ui_path = "games/klondike/ui" },
    { id = "freecell",   name = _("FreeCell"),     description = _("Strategic game with 4 free cells"),            ui_path = "games/freecell/ui" },
    { id = "spider",     name = _("Spider"),       description = _("Build same-suit sequences with 2 decks"),      ui_path = "games/spider/ui" },
    { id = "yukon",      name = _("Yukon"),        description = _("Move any face-up group, no stock pile"),       ui_path = "games/yukon/ui" },
    { id = "golf",       name = _("Golf"),         description = _("Clear the tableau by playing +/-1 cards"),     ui_path = "games/golf/ui" },
    { id = "tri_peaks",  name = _("Tri Peaks"),    description = _("Clear three peaks with chain combos"),         ui_path = "games/tri_peaks/ui" },
    { id = "pyramid",    name = _("Pyramid"),      description = _("Remove pairs of cards that sum to 13"),        ui_path = "games/pyramid/ui" },
}
