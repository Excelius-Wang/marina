import Foundation

public enum HookMessageCodecError: Error, Equatable, Sendable {
  case payloadTooLarge(maximumBytes: Int)
  case unsupportedSchemaVersion(Int)
}

public enum HookMessageCodec {
  public static let currentSchemaVersion = 1
  public static let maximumEncodedSize = 64 * 1_024

  public static func encode(_ envelope: HookEnvelope) throws -> Data {
    guard envelope.schemaVersion == currentSchemaVersion else {
      throw HookMessageCodecError.unsupportedSchemaVersion(envelope.schemaVersion)
    }

    let encoder = JSONEncoder()
    encoder.dateEncodingStrategy = .custom { date, encoder in
      var container = encoder.singleValueContainer()
      let formatter = ISO8601DateFormatter()
      formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      try container.encode(formatter.string(from: date))
    }
    encoder.outputFormatting = [.sortedKeys]
    let data = try encoder.encode(envelope)
    guard data.count <= maximumEncodedSize else {
      throw HookMessageCodecError.payloadTooLarge(maximumBytes: maximumEncodedSize)
    }
    return data
  }

  public static func decode(_ data: Data) throws -> HookEnvelope {
    guard data.count <= maximumEncodedSize else {
      throw HookMessageCodecError.payloadTooLarge(maximumBytes: maximumEncodedSize)
    }

    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .custom { decoder in
      let container = try decoder.singleValueContainer()
      let value = try container.decode(String.self)

      let fractionalFormatter = ISO8601DateFormatter()
      fractionalFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
      if let date = fractionalFormatter.date(from: value) {
        return date
      }

      let legacyFormatter = ISO8601DateFormatter()
      legacyFormatter.formatOptions = [.withInternetDateTime]
      if let date = legacyFormatter.date(from: value) {
        return date
      }

      throw DecodingError.dataCorruptedError(
        in: container,
        debugDescription: "Expected an ISO-8601 date."
      )
    }
    let envelope = try decoder.decode(HookEnvelope.self, from: data)
    guard envelope.schemaVersion == currentSchemaVersion else {
      throw HookMessageCodecError.unsupportedSchemaVersion(envelope.schemaVersion)
    }
    return envelope
  }
}
