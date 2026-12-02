pragma Singleton
import Quickshell
import "anki_cards.js" as Cards

/**
 * Learning Japanese through Anki (anki_cards.js, plain code, tested under
 * node by tests/japanese.sh), for services/Anki.qml.
 */
Singleton {
    readonly property string kanaModel: Cards.KANA_MODEL
    readonly property string wordModel: Cards.WORD_MODEL
    function kana() { return Cards.kana() }
    function models() { return Cards.models() }
    function kanaDeck(base, script) { return Cards.kanaDeck(base, script) }
    function practiceDeck(base) { return Cards.practiceDeck(base) }
    function deckQuery(deck) { return Cards.deckQuery(deck) }
    function kanaNotes(base) { return Cards.kanaNotes(base) }
    function parseWords(text) { return Cards.parseWords(text) }
    function storiesOf(words) { return Cards.storiesOf(words) }
    function parseGrammar(text) { return Cards.parseGrammar(text) }
    function grammarEntry(g) { return Cards.grammarEntry(g) }
    function grammarNote(g, base) { return Cards.grammarNote(g, base) }
    function grammarDeck(base) { return Cards.grammarDeck(base) }
    function readingStage(reading) { return Cards.readingStage(reading) }
    function wordNote(word, base) { return Cards.wordNote(word, base) }
    function wordEntry(word) { return Cards.wordEntry(word) }
    function wordFields() { return Cards.WORD_FIELDS }
    function cleanField(html) { return Cards.cleanField(html) }
    function isKanaCard(card) { return Cards.isKanaCard(card) }
    function practiceCards(infos, count) { return Cards.practiceCards(infos, count) }
    function deckCounts(stats, deck) { return Cards.deckCounts(stats, deck) }
    function statsDecks(names, deck) { return Cards.statsDecks(names, deck) }
    function lockCard(cards, now) { return Cards.lockCard(cards, now) }
}
