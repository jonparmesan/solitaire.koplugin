local Card = {}

-- Card suits and their properties
Card.SUITS = {
    {name = "hearts",   symbol = "♥", color = "red"},
    {name = "diamonds", symbol = "♦", color = "red"},
    {name = "clubs",    symbol = "♣", color = "black"},
    {name = "spades",   symbol = "♠", color = "black"},
}

Card.RANKS = {"A", "2", "3", "4", "5", "6", "7", "8", "9", "10", "J", "Q", "K"}

function Card.createCard(suit_idx, rank_idx, deck_id)
    return {
        suit = suit_idx,
        rank = rank_idx,
        face_up = false,
        deck_id = deck_id or 1,
    }
end

-- Create a standard deck. num_decks defaults to 1 (52 cards); pass 2 for 104-card games.
function Card.createDeck(num_decks)
    num_decks = num_decks or 1
    local deck = {}
    for d = 1, num_decks do
        for suit = 1, 4 do
            for rank = 1, 13 do
                table.insert(deck, Card.createCard(suit, rank, d))
            end
        end
    end
    return deck
end

-- Fisher-Yates shuffle
function Card.shuffle(deck)
    math.randomseed(os.time())
    for i = #deck, 2, -1 do
        local j = math.random(i)
        deck[i], deck[j] = deck[j], deck[i]
    end
    return deck
end

-- Deep copy a single card
function Card.copyCard(card)
    if not card then return nil end
    return {
        suit = card.suit,
        rank = card.rank,
        face_up = card.face_up,
        deck_id = card.deck_id,
    }
end

-- Deep copy a pile (array) of cards
function Card.copyPile(pile)
    local copy = {}
    for i, card in ipairs(pile) do
        copy[i] = Card.copyCard(card)
    end
    return copy
end

-- Get card color ("red" or "black")
function Card.getColor(card)
    return Card.SUITS[card.suit].color
end

-- Get display string for a card
function Card.getDisplay(card)
    if not card.face_up then
        return "▒▒▒"
    end
    return Card.RANKS[card.rank] .. Card.SUITS[card.suit].symbol
end

return Card
