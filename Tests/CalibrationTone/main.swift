import Foundation

func check(_ condition: @autoclosure () -> Bool, _ message: String) {
    guard condition() else {
        FileHandle.standardError.write(Data("Calibration signal: \(message)\n".utf8))
        exit(1)
    }
}

let wav = CalibrationTone.makeWAV()
let frameCount = 96_000
let bytesPerFrame = 4
let audioOffset = 44

func unsignedField(at offset: Int, bytes: Int) -> UInt32 {
    (0..<bytes).reduce(0) { value, index in
        value | (UInt32(wav[offset + index]) << (8 * index))
    }
}

func sample(at frame: Int, channel: Int) -> Int {
    let offset = audioOffset + frame * bytesPerFrame + channel * 2
    return Int(Int16(bitPattern: UInt16(unsignedField(at: offset, bytes: 2))))
}

func peak(in frames: Range<Int>, channel: Int) -> Int {
    frames.map { abs(sample(at: $0, channel: channel)) }.max() ?? 0
}

check(wav.count == audioOffset + frameCount * bytesPerFrame, "expected two seconds of stereo PCM")
check(wav.prefix(4) == Data("RIFF".utf8), "missing RIFF header")
check(wav[8..<16] == Data("WAVEfmt ".utf8), "missing PCM format header")
check(wav[36..<40] == Data("data".utf8), "missing data chunk")
check(unsignedField(at: 4, bytes: 4) == wav.count - 8, "RIFF chunk length mismatch")
check(unsignedField(at: 20, bytes: 2) == 1, "expected linear PCM")
check(unsignedField(at: 22, bytes: 2) == 2, "expected two channels")
check(unsignedField(at: 24, bytes: 4) == 48_000, "expected 48 kHz source sampling")
check(unsignedField(at: 34, bytes: 2) == 16, "expected 16 bits per sample")
check(unsignedField(at: 40, bytes: 4) == wav.count - audioOffset, "PCM data length mismatch")

let leftPulse = 0..<24_000
let rightPulse = 36_000..<60_000
let leftPeak = peak(in: leftPulse, channel: 0)
let rightPeak = peak(in: rightPulse, channel: 1)
check((3_000...4_100).contains(leftPeak), "left cue missing or outside level range")
check(leftPeak == rightPeak, "cue levels differ")
check(peak(in: 24_000..<frameCount, channel: 0) == 0, "left channel leaks beyond its cue")
check(peak(in: 0..<36_000, channel: 1) == 0, "right channel leaks before its cue")
check(peak(in: 60_000..<frameCount, channel: 1) == 0, "right channel leaks after its cue")
check(sample(at: 0, channel: 0) == 0 && sample(at: 23_999, channel: 0) == 0, "left cue starts or ends abruptly")
check(sample(at: 36_000, channel: 1) == 0 && sample(at: 59_999, channel: 1) == 0, "right cue starts or ends abruptly")
print("Verified 48 kHz stereo PCM, cue levels, silent intervals and left/right separation.")
