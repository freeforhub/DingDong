import Foundation

// ICNS stores the PNG representations in big-endian length-prefixed chunks.
func chunk(_ type: String, _ bytes: Data) -> Data {
    var length = UInt32(bytes.count + 8).bigEndian
    return Data(type.utf8) + withUnsafeBytes(of: &length) { Data($0) } + bytes
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
var body = Data()
for (size, normal, retina) in [
    (16, "icp4", "ic11"), (32, "icp5", "ic12"),
    (128, "ic07", "ic13"), (256, "ic08", "ic14"), (512, "ic09", "ic10"),
] {
    for (suffix, type) in [("", normal), ("@2x", retina)] {
        let path = folder.appendingPathComponent("icon_\(size)x\(size)\(suffix).png")
        body.append(chunk(type, try Data(contentsOf: path)))
    }
}
try chunk("icns", body).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
