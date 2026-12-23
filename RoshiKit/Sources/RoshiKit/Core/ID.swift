import Foundation

private let idAlphabet = Array("useandom-26T198340PX75pxJACKVERYMINDBUSHWOLF_GQZbfghjklqvwyzrict")

/// URL-safe random identifier, equivalent to `nanoid()` (21 characters).
public func makeID(length: Int = 21) -> String {
    var generator = SystemRandomNumberGenerator()
    return String((0..<length).map { _ in idAlphabet[Int(generator.next() % UInt64(idAlphabet.count))] })
}
