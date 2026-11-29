pragma Singleton
import Quickshell
import "japanese_srs.js" as Srs

/**
 * The word widget's spaced repetition (japanese_srs.js, plain code, tested
 * under node by tests/japanese.sh), for services/JapaneseWords.qml.
 */
Singleton {
    function learningOrder(deck) { return Srs.learningOrder(deck) }
    function normalize(state) { return Srs.normalize(state) }
    function pick(deck, order, state, now, newPerDay) { return Srs.pick(deck, order, state, now, newPerDay) }
    function grade(state, id, known, now) { return Srs.grade(state, id, known, now) }
    function enqueue(deck, state, words) { return Srs.enqueue(deck, state, words) }
    function nextDue(state, now) { return Srs.nextDue(state, now) }
    function stats(state, now) { return Srs.stats(state, now) }
    function practiceWords(deck, state, count) { return Srs.practiceWords(deck, state, count) }
    function display(word, level) { return Srs.display(word, level) }
    function practiceForm(word, level) { return Srs.practiceForm(word, level) }
}
