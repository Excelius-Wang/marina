import Foundation
import MarinaHookIPC

if CommandLine.arguments.contains("--version") {
  print("marina-hook schema \(HookMessageCodec.currentSchemaVersion)")
} else if CommandLine.arguments.count == 1, let input = readBoundedStandardInput() {
  _ = HookCommand.process(input: input) { envelope in
    try HookEventSocketClient.send(envelope)
  }
}

private func readBoundedStandardInput() -> Data? {
  var input = Data()
  let standardInput = FileHandle.standardInput

  while input.count <= HookCommand.maximumInputSize {
    let remaining = HookCommand.maximumInputSize + 1 - input.count
    guard
      let chunk = try? standardInput.read(upToCount: min(64 * 1_024, remaining)),
      !chunk.isEmpty
    else {
      return input
    }
    input.append(chunk)
  }
  return nil
}
