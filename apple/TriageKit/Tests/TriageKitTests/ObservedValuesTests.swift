import Observation
import Testing

@testable import TriageKit

@MainActor
struct ObservedValuesTests {
    @Observable
    final class Counter {
        var count = 0
        var other = 0
    }

    @Test func givesTheValueNowAndAfterEachChange() async {
        let counter = Counter()
        var values = observedValues { counter.count }.makeAsyncIterator()
        #expect(await values.next() == 0)
        counter.count = 1
        #expect(await values.next() == 1)
        // Something that is not read gives no value.
        counter.other = 5
        counter.count = 2
        #expect(await values.next() == 2)
    }

    @Test func severalChangesAtOnceGiveTheLastValue() async {
        let counter = Counter()
        var values = observedValues { counter.count }.makeAsyncIterator()
        #expect(await values.next() == 0)
        for count in 1...5 { counter.count = count }
        #expect(await values.next() == 5)
    }

    @Test func aListenerThatEndedKeepsNothing() async {
        weak var observed: Counter?
        do {
            let counter = Counter()
            observed = counter
            let values = observedValues { [weak counter] in counter?.count ?? 0 }
            let listener = Task { for await _ in values {} }
            listener.cancel()
            await listener.value
        }
        #expect(observed == nil)
    }
}
