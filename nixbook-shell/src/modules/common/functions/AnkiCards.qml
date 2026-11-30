pragma Singleton
import Quickshell
import "anki_cards.js" as Cards

/**
 * Reading the user's Anki decks (anki_cards.js, plain code, tested under
 * node by tests/japanese.sh), for services/Anki.qml.
 */
Singleton {
    function deckQuery(deck) { return Cards.deckQuery(deck) }
    function cleanField(html) { return Cards.cleanField(html) }
    function isKanaCard(card) { return Cards.isKanaCard(card) }
    function practiceCards(infos, count) { return Cards.practiceCards(infos, count) }
    function deckCounts(stats, deck) { return Cards.deckCounts(stats, deck) }
    function statsDecks(names, deck) { return Cards.statsDecks(names, deck) }
    function lockCard(cards, now) { return Cards.lockCard(cards, now) }
}
