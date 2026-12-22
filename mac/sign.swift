import CryptoKit
import Foundation
// sign key <file>                                       make a signing key if there is none; print its public half
// sign release <file> <index.html> <build> <version> <minShell>   print a signed update.json
let a = CommandLine.arguments, url = URL(fileURLWithPath: a[2])
if a[1] == "key", !FileManager.default.fileExists(atPath: url.path) {
    try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    FileManager.default.createFile(atPath: url.path, contents: Data(Curve25519.Signing.PrivateKey().rawRepresentation.base64EncodedString().utf8), attributes: [.posixPermissions: 0o600])
}
let key = try Curve25519.Signing.PrivateKey(rawRepresentation: Data(base64Encoded: String(contentsOf: url, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines))!)
if a[1] == "key" { print(key.publicKey.rawRepresentation.base64EncodedString()); exit(0) }
let sha = SHA256.hash(data: try Data(contentsOf: URL(fileURLWithPath: a[3]))).map { String(format: "%02x", $0) }.joined()
let sig = try key.signature(for: Data("sqe1-revision\n\(a[4])\n\(a[5])\n\(a[6])\n\(sha)".utf8)).base64EncodedString()
print("{\"build\":\(a[4]),\"version\":\"\(a[5])\",\"minShell\":\(a[6]),\"sha256\":\"\(sha)\",\"signature\":\"\(sig)\"}")
