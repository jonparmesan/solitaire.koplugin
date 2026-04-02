local Blitbuffer = require("ffi/blitbuffer")
local Font = require("ui/font")
local TextWidget = require("ui/widget/textwidget")
local Card = require("lib/card")

local CardRenderer = {}

function CardRenderer:new(screen_width, screen_height, dpi, cols)
    cols = cols or 9
    local o = {}
    setmetatable(o, self)
    self.__index = self

    o.screen_width = screen_width
    o.screen_height = screen_height
    o.dpi = dpi

    local function px_to_pt(px)
        return math.floor(px * 72 / dpi)
    end

    -- Card dimensions
    o.card_width = math.floor(screen_width / (cols + 2))
    o.card_height = math.floor(o.card_width * 1.4)
    o.card_spacing = math.floor(o.card_width * 0.15)
    o.stack_offset = math.floor(o.card_height * 0.35)
    o.waste_fan_offset = math.floor(o.card_width * 0.3)
    o.margin = math.floor(screen_width * 0.02)

    -- Fonts
    local corner_px      = math.floor(o.card_width / 2)
    local center_suit_px = math.floor(o.card_width)
    local status_h       = math.floor(screen_height * 0.03)
    local status_pt      = math.floor(status_h * 1.45)

    o.rank_font        = Font:getFace("scfont", px_to_pt(corner_px))
    o.suit_font        = Font:getFace("scfont", px_to_pt(corner_px))
    o.suit_center_font = Font:getFace("scfont", px_to_pt(center_suit_px))
    o.small_font       = Font:getFace("scfont", px_to_pt(center_suit_px))
    o.status_font      = Font:getFace("scfont", px_to_pt(status_pt))

    return o
end

function CardRenderer:drawCard(bb, x, y, card, highlighted, is_top_card, is_stock)
    is_stock = is_stock or false
    local border_width = highlighted and 3 or 1

    bb:paintRect(x, y, self.card_width, self.card_height, Blitbuffer.COLOR_WHITE)
    bb:paintBorder(x, y, self.card_width, self.card_height, border_width, Blitbuffer.COLOR_BLACK)

    if card and card.face_up then
        local rank = Card.RANKS[card.rank]
        local suit = Card.SUITS[card.suit].symbol
        local color = Card.getColor(card)

        local text_color = Blitbuffer.COLOR_BLACK
        if color == "red" then
            text_color = Blitbuffer.COLOR_DARK_GRAY
        end

        local padding = 3

        local rank_widget = TextWidget:new{
            text = rank,
            face = self.rank_font,
            fgcolor = text_color,
        }
        rank_widget:paintTo(bb, x + padding, y)
        rank_widget:free()

        if is_top_card then
            local suit_center_widget = TextWidget:new{
                text = suit,
                face = self.suit_center_font,
                fgcolor = text_color,
            }
            local sw = suit_center_widget:getSize().w
            local sh = suit_center_widget:getSize().h
            local center_x = x + math.floor((self.card_width - sw) / 2)
            local center_y = y + math.floor((self.card_height - sh) / 2)
            suit_center_widget:paintTo(bb, center_x, center_y)
            suit_center_widget:free()
        else
            local suit_tr_widget = TextWidget:new{
                text = suit,
                face = self.suit_font,
                fgcolor = text_color,
            }
            local stw = suit_tr_widget:getSize().w
            if is_stock then
                suit_tr_widget:paintTo(bb, x + padding, y + self.card_height - stw - padding * 2)
            else
                suit_tr_widget:paintTo(bb, x + self.card_width - stw - padding, y)
            end
            suit_tr_widget:free()
        end

    elseif card then
        self:drawCardBackPattern(bb, x, y)
    end
end

function CardRenderer:drawCardBackPattern(bb, x, y)
    local pattern_color = Blitbuffer.COLOR_DARK_GRAY
    local density = 16
    local spacing = math.floor(self.card_width / density)
    local dot_size = math.max(1, math.floor(self.card_width * 0.03))

    for i = spacing, self.card_width - spacing + dot_size, spacing do
        for j = spacing, self.card_height - spacing + dot_size / 2, spacing do
            bb:paintRect(x + i - dot_size / 2, y + j - dot_size / 2, dot_size, dot_size, pattern_color)
        end
    end
end

function CardRenderer:drawEmptySlot(bb, x, y, label)
    bb:paintRect(x, y, self.card_width, self.card_height, Blitbuffer.COLOR_LIGHT_GRAY)
    bb:paintBorder(x, y, self.card_width, self.card_height, 1, Blitbuffer.COLOR_GRAY)

    if label then
        local text_widget = TextWidget:new{
            text = label,
            face = self.small_font,
            fgcolor = Blitbuffer.COLOR_DARK_GRAY,
        }
        local tw = text_widget:getSize().w
        local th = text_widget:getSize().h
        text_widget:paintTo(bb,
            x + (self.card_width - tw) / 2,
            y + (self.card_height - th) / 2)
        text_widget:free()
    end
end

return CardRenderer
