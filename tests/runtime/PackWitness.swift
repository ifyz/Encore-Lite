// Compile with -Xfrontend -disable-preallocated-instantiation-caches as well
// as with the default caches. Exercise both resilient and ordinary tables.
private struct Row<each Item> {
    let index: Int
}

extension Row: Equatable where repeat each Item: Equatable {
    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.index == rhs.index
    }
}

extension Row: Hashable where repeat each Item: Hashable {
    func hash(into hasher: inout Hasher) {
        hasher.combine(index)
    }
}

private protocol Tally {
    static var weight: Int { get }
}

extension Int: Tally { static var weight: Int { 1 } }
extension Bool: Tally { static var weight: Int { 2 } }
extension Row: Tally where repeat each Item: Tally {
    static var weight: Int {
        var sum = 0
        repeat sum += (each Item).weight
        return sum
    }
}

@inline(never)
private func check<T: Hashable & Tally>(_ a: T, _ b: T, _ c: T, weight: Int) {
    precondition(a == b && a != c && a.hashValue == b.hashValue)
    precondition(T.weight == weight)
}

@_optimize(none)
private func run<each Item: Hashable & Tally>(_ types: repeat (each Item).Type, weight: Int) {
    typealias R = Row<repeat each Item>
    check(R(index: 5), R(index: 5), R(index: 8), weight: weight)
}

@main struct PackWitness {
    static func main() {
        for _ in 0..<64 {
            run(weight: 0)
            run(Int.self, weight: 1)
            run(Bool.self, Int.self, weight: 3)
            run(Int.self, Bool.self, Bool.self, Int.self, weight: 6)
        }
        print("Pack witness tables passed 64 rounds with four pack shapes")
    }
}
