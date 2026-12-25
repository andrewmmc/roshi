import Foundation

private let variablePattern = try! NSRegularExpression(pattern: #"\{\{\s*([A-Za-z_][A-Za-z0-9_.-]*)\s*\}\}"#)
private let secretKeyPattern = try! NSRegularExpression(
    pattern: #"(?:^|_)(?:api[_-]?key|secret|token|password|passwd|auth|credential|private)(?:$|_)"#,
    options: [.caseInsensitive])

public struct InterpolationResult: Sendable, Hashable {
    public var value: String
    public var missingVariables: [String]
}

public struct ComposerInterpolationResult: Sendable, Hashable {
    public var messages: [NormalizedMessage]
    public var systemPrompt: String
    public var customHeaders: [HeaderEntry]
    public var missingVariables: [String]
}

public enum EnvironmentVariableStatus: String, Sendable, Hashable {
    case resolved, missing, unused
}

public struct EnvironmentVariablePreview: Sendable, Hashable, Identifiable {
    public var key: String
    public var status: EnvironmentVariableStatus
    public var resolvedValue: String?
    public var masked: Bool
    public var id: String { key }
}

public struct EnvironmentPreview: Sendable, Hashable {
    public var environmentName: String?
    public var variables: [EnvironmentVariablePreview]
    public var missingVariables: [String]
    public var hasPlaceholders: Bool
}

private func unique(_ values: [String]) -> [String] {
    var seen = Set<String>()
    return values.filter { seen.insert($0).inserted }
}

private func variableMatches(_ input: String) -> [(range: NSRange, name: String)] {
    let ns = input as NSString
    return variablePattern.matches(in: input, range: NSRange(location: 0, length: ns.length)).map {
        ($0.range, ns.substring(with: $0.range(at: 1)))
    }
}

public func isSecretVariableKey(_ key: String) -> Bool {
    let normalized = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased().replacingOccurrences(
        of: "-", with: "_")
    let range = NSRange(location: 0, length: (normalized as NSString).length)
    return secretKeyPattern.firstMatch(in: normalized, range: range) != nil
}

public func maskSecretValue(_ value: String) -> String {
    if value.isEmpty { return "" }
    return String(repeating: "•", count: min(max(value.count, 6), 12))
}

public func extractVariableReferences(_ input: String) -> [String] {
    unique(variableMatches(input).map(\.name))
}

public func collectComposerVariableReferences(
    messages: [NormalizedMessage], systemPrompt: String, customHeaders: [HeaderEntry]
) -> [String] {
    var references: [String] = []
    for message in messages { references += extractVariableReferences(message.content) }
    references += extractVariableReferences(systemPrompt)
    for header in customHeaders {
        references += extractVariableReferences(header.key)
        references += extractVariableReferences(header.value)
    }
    return unique(references)
}

/// Secret environment values that an eval run interpolated, so a saved run can redact them.
public func executionRedactionSecrets(_ environment: Environment?) -> [String] {
    var seen = Set<String>()
    var secrets: [String] = []
    for variable in environment?.variables ?? [] {
        guard !variable.value.isEmpty, isSecretVariableKey(variable.key), seen.insert(variable.value).inserted
        else { continue }
        secrets.append(variable.value)
    }
    return secrets
}

public func environmentToVariableMap(_ environment: Environment?) -> [String: String] {
    var variables: [String: String] = [:]
    for variable in environment?.variables ?? [] {
        let key = variable.key.trimmingCharacters(in: .whitespacesAndNewlines)
        if !key.isEmpty { variables[key] = variable.value }
    }
    return variables
}

public func buildEnvironmentPreview(
    messages: [NormalizedMessage], systemPrompt: String, customHeaders: [HeaderEntry],
    environment: Environment?
) -> EnvironmentPreview {
    let referenced = collectComposerVariableReferences(
        messages: messages, systemPrompt: systemPrompt, customHeaders: customHeaders)
    let variableMap = environmentToVariableMap(environment)
    let referencedSet = Set(referenced)
    var variables: [EnvironmentVariablePreview] = []

    for key in referenced {
        let hasValue = variableMap[key] != nil
        variables.append(
            EnvironmentVariablePreview(
                key: key, status: hasValue ? .resolved : .missing, resolvedValue: variableMap[key],
                masked: hasValue && isSecretVariableKey(key)))
    }

    for variable in environment?.variables ?? [] {
        let key = variable.key.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.isEmpty || referencedSet.contains(key) { continue }
        variables.append(
            EnvironmentVariablePreview(
                key: key, status: .unused, resolvedValue: variable.value, masked: isSecretVariableKey(key)))
    }

    return EnvironmentPreview(
        environmentName: environment?.name,
        variables: variables,
        missingVariables: variables.filter { $0.status == .missing }.map(\.key),
        hasPlaceholders: !referenced.isEmpty)
}

public func interpolateVariables(_ input: String, variables: [String: String]) -> InterpolationResult {
    let ns = input as NSString
    var output = ""
    var cursor = 0
    var missing: [String] = []
    for match in variableMatches(input) {
        output += ns.substring(with: NSRange(location: cursor, length: match.range.location - cursor))
        if let value = variables[match.name] {
            output += value
        } else {
            missing.append(match.name)
            output += ns.substring(with: match.range)
        }
        cursor = match.range.location + match.range.length
    }
    output += ns.substring(from: cursor)
    return InterpolationResult(value: output, missingVariables: unique(missing))
}

public func interpolateComposerFields(
    messages: [NormalizedMessage], systemPrompt: String, customHeaders: [HeaderEntry],
    environment: Environment?
) -> ComposerInterpolationResult {
    let variables = environmentToVariableMap(environment)
    var missing: [String] = []
    func interpolate(_ input: String) -> String {
        let result = interpolateVariables(input, variables: variables)
        missing += result.missingVariables
        return result.value
    }
    return ComposerInterpolationResult(
        messages: messages.map { message in
            var next = message
            next.content = interpolate(message.content)
            return next
        },
        systemPrompt: interpolate(systemPrompt),
        customHeaders: customHeaders.map { header in
            var next = header
            next.key = interpolate(header.key)
            next.value = interpolate(header.value)
            return next
        },
        missingVariables: unique(missing))
}

/// Message and follow-up shown when a request or eval still contains unresolved `{{variables}}`.
public func missingEnvironmentVariablesNotice(
    names: [String], hasEnvironment: Bool
) -> (message: String, detail: String) {
    (
        L10n.string("request.missingEnvVariables", ["variables": names.joined(separator: ", ")]),
        L10n.string(hasEnvironment ? "request.missingEnvVarsWithEnv" : "request.missingEnvVarsNoEnv")
    )
}

/// True when an environment editor draft differs from the saved environment.
public func environmentDraftIsDirty(
    original: Environment, name: String, variables: [EnvironmentVariable]
) -> Bool {
    if name != original.name { return true }
    if variables.count != original.variables.count { return true }
    return variables.enumerated().contains { index, variable in
        variable.key != original.variables[index].key || variable.value != original.variables[index].value
    }
}
