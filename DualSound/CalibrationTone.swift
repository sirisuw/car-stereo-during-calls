import Foundation
#if canImport(Darwin)
import Darwin
#elseif canImport(Glibc)
import Glibc
#endif

enum CalibrationTone {
    static let sampleRate = 48_000
    static let channelCount = 2
    static let cachedWAV: Data = makeWAV()

    // The same steady test tone plays on the left and right in turn, with silence between them.
    static func makeWAV() -> Data {
        let frameCount = sampleRate * 2
        let toneLength = sampleRate / 2
        let rightStartsAt = sampleRate * 3 / 4
        let fadeLength = sampleRate / 100
        let bytesPerFrame = channelCount * MemoryLayout<Int16>.size
        let pcmBytes = frameCount * bytesPerFrame

        var wav = Data(capacity: 44 + pcmBytes)
        wav.append(contentsOf: "RIFF".utf8)
        wav.appendLittleEndian(UInt32(36 + pcmBytes))
        wav.append(contentsOf: "WAVEfmt ".utf8)
        wav.appendLittleEndian(UInt32(16))
        wav.appendLittleEndian(UInt16(1)) // Linear PCM
        wav.appendLittleEndian(UInt16(channelCount))
        wav.appendLittleEndian(UInt32(sampleRate))
        wav.appendLittleEndian(UInt32(sampleRate * bytesPerFrame))
        wav.appendLittleEndian(UInt16(bytesPerFrame))
        wav.appendLittleEndian(UInt16(16))
        wav.append(contentsOf: "data".utf8)
        wav.appendLittleEndian(UInt32(pcmBytes))

        let radiansPerFrame = 2 * Double.pi * 997 / Double(sampleRate)
        let peak = Double(Int16.max) * 0.12
        let pulse: [Int16] = (0..<toneLength).map { frame in
            let framesFromEdge = min(frame, toneLength - 1 - frame)
            let fade = min(Double(framesFromEdge) / Double(fadeLength), 1)
            return Int16((sin(Double(frame) * radiansPerFrame) * peak * fade).rounded())
        }

        for frame in 0..<frameCount {
            let rightFrame = frame - rightStartsAt
            wav.appendLittleEndian(frame < toneLength ? pulse[frame] : Int16(0))
            wav.appendLittleEndian(pulse.indices.contains(rightFrame) ? pulse[rightFrame] : Int16(0))
        }
        return wav
    }
}

private extension Data {
    mutating func appendLittleEndian<T: FixedWidthInteger>(_ value: T) {
        var field = value.littleEndian
        Swift.withUnsafeBytes(of: &field) { append(contentsOf: $0) }
    }
}
