import Foundation

/// Minimal AI client (raw HTTP): Claude (Anthropic) or OpenAI, selectable in the settings.
enum AIClient {
    enum Provider: String, CaseIterable, Identifiable {
        case claudeFast, claudeBest, openai
        var id: String { rawValue }
        var label: String {
            switch self {
            case .claudeFast: String(localized: "Claude Haiku – günstig (empfohlen)")
            case .claudeBest: String(localized: "Claude Opus – am genausten")
            case .openai: String(localized: "OpenAI (eigenes API-Guthaben)")
            }
        }
    }

    static var provider: Provider {
        Provider(rawValue: UserDefaults.standard.string(forKey: "aiProvider") ?? "") ?? .claudeFast
    }

    private static func setting(_ key: String) -> String {
        Secrets.get(key).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static var hasKey: Bool {
        provider == .openai ? !setting("openaiKey").isEmpty : !setting("anthropicKey").isEmpty
    }

    /// Language the AI should write in: the language the app is shown in.
    static var outputLanguage: String {
        switch String((Bundle.main.preferredLocalizations.first ?? "de").prefix(2)) {
        case "en": "Englisch (English)"
        case "fr": "Französisch (français)"
        case "it": "Italienisch (italiano)"
        case "es": "Spanisch (español)"
        default: Locale.current.region?.identifier == "CH" ? "Deutsch (Schweizer Schreibweise, kein ß)" : "Deutsch"
        }
    }

    struct Failure: LocalizedError {
        let message: String
        /// Worth trying again shortly (overload, rate limit)
        var retryable = false
        var retryAfter: Double? = nil
        /// Will fail again for every request (bad key, no credit)
        var fatal = false
        /// The answer did not fit – ask for less (fewer days / items) instead of repeating the same request
        var tooLong = false
        var errorDescription: String? { message }
    }

    /// Sends one request and returns the text output. With `schema`, the output is constrained to that JSON schema.
    static func send(system: String, user: String, schema: [String: Any]? = nil,
                     effort: String = "medium", maxTokens: Int = 16000) async throws -> String {
        guard hasKey else { throw Failure(message: String(localized: "Kein KI-Key hinterlegt (Einstellungen → KI-Erkennung).")) }
        return provider == .openai
            ? try await openAI(system: system, user: user, schema: schema)
            : try await claude(system: system, user: user, schema: schema, effort: effort, maxTokens: maxTokens)
    }

    // MARK: Claude

    private static func claude(system: String, user: String, schema: [String: Any]?, effort: String, maxTokens: Int) async throws -> String {
        let model = provider == .claudeBest ? "claude-opus-5-5" : "claude-haiku-5-5"
        var outputConfig: [String: Any] = ["effort": effort]
        if let schema { outputConfig["format"] = ["type": "json_schema", "schema": schema] }
        var body: [String: Any] = [
            "model": model,
            "max_tokens": maxTokens,
            "system": system,
            "messages": [["role": "user", "content": user]],
            "output_config": outputConfig,
        ]
        var request = URLRequest(url: URL(string: "https://api.anthropic.com/v1/messages")!)
        if provider == .claudeBest {
            body["fallbacks"] = "default"
            request.setValue("server-side-fallback-2026-07-01", forHTTPHeaderField: "anthropic-beta")
        }
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.setValue("application/json", forHTTPHeaderField: "content-type")
        request.setValue(setting("anthropicKey"), forHTTPHeaderField: "x-api-key")
        request.setValue("2026-10-21", forHTTPHeaderField: "anthropic-version")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let json = try await perform(request)
        switch json["stop_reason"] as? String {
        case "refusal": throw Failure(message: String(localized: "Die Anfrage wurde abgelehnt."))
        case "max_tokens": throw Failure(message: String(localized: "Antwort zu lang – bitte nochmal versuchen."), tooLong: true)
        default: break
        }
        let blocks = json["content"] as? [[String: Any]] ?? []
        let text = blocks.filter { $0["type"] as? String == "text" }.compactMap { $0["text"] as? String }.joined()
        guard !text.isEmpty else { throw Failure(message: String(localized: "Leere Antwort erhalten.")) }
        return text
    }

    // MARK: OpenAI

    private static func openAI(system: String, user: String, schema: [String: Any]?) async throws -> String {
        let model = setting("openaiModel").isEmpty ? "gpt-5-mini" : setting("openaiModel")
        var body: [String: Any] = [
            "model": model,
            "messages": [["role": "system", "content": system], ["role": "user", "content": user]],
        ]
        if let schema {
            body["response_format"] = ["type": "json_schema", "json_schema": ["name": "result", "strict": true, "schema": schema]]
        }
        var request = URLRequest(url: URL(string: "https://api.openai.com/v1/chat/completions")!)
        request.httpMethod = "POST"
        request.timeoutInterval = 600
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("Bearer \(setting("openaiKey"))", forHTTPHeaderField: "Authorization")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let json = try await perform(request)
        let choice = (json["choices"] as? [[String: Any]])?.first
        let message = choice?["message"] as? [String: Any]
        if let refusal = message?["refusal"] as? String, !refusal.isEmpty { throw Failure(message: String(localized: "Die Anfrage wurde abgelehnt.")) }
        switch choice?["finish_reason"] as? String {
        case "length": throw Failure(message: String(localized: "Antwort zu lang – bitte nochmal versuchen."), tooLong: true)
        case "content_filter": throw Failure(message: String(localized: "Die Anfrage wurde abgelehnt."))
        default: break
        }
        guard let text = message?["content"] as? String, !text.isEmpty else {
            throw Failure(message: String(localized: "Leere Antwort erhalten."))
        }
        return text
    }

    // MARK: Shared

    /// Sends the request; retries overload, rate limits and network hiccups up to 3 times with a pause.
    private static func perform(_ request: URLRequest) async throws -> [String: Any] {
        var attempt = 0
        while true {
            attempt += 1
            do {
                return try await performOnce(request)
            } catch let f as Failure where f.retryable && attempt < 4 {
                try await Task.sleep(for: .seconds(f.retryAfter ?? Double(attempt * attempt * 3)))
            } catch let e as URLError where attempt < 3 && [.timedOut, .networkConnectionLost, .notConnectedToInternet, .cannotConnectToHost].contains(e.code) {
                try await Task.sleep(for: .seconds(Double(attempt * 4)))
            }
        }
    }

    private static func performOnce(_ request: URLRequest) async throws -> [String: Any] {
        let (data, response) = try await URLSession.shared.data(for: request, delegate: NoRedirects.shared)
        let http = response as? HTTPURLResponse
        let status = http?.statusCode ?? 0
        guard let json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else {
            if (500...599).contains(status) || status == 429 { throw Failure(message: String(localized: "KI-Dienst überlastet – bitte später nochmal."), retryable: true) }
            // the answer itself is not kept: it could repeat parts of a mail
            throw Failure(message: String(localized: "Unlesbare Antwort vom KI-Dienst (HTTP \(status))."))
        }
        guard status == 200 else {
            // the service's own error text is only looked at, never kept or shown: it may quote the mail that was sent.
            // What is kept is the kind of error and the HTTP status.
            let err = json["error"] as? [String: Any]
            let raw = (err?["message"] as? String ?? "").lowercased()
            let kind = (err?["type"] as? String ?? err?["code"] as? String ?? "").filter { $0.isLetter || $0 == "_" }.prefix(40)
            let msg = kind.isEmpty ? "HTTP \(status)" : "\(kind), HTTP \(status)"
            let wait = http?.value(forHTTPHeaderField: "retry-after").flatMap(Double.init).map { $0.isFinite ? max(0, min($0, 60)) : 60 }
            switch status {
            case 401: throw Failure(message: String(localized: "API-Key ungültig."), fatal: true)
            case 402: throw Failure(message: String(localized: "Kein Guthaben mehr auf dem KI-Konto."), fatal: true)
            case 429 where raw.contains("quota") || raw.contains("credit") || raw.contains("billing"):
                throw Failure(message: String(localized: "Kein Guthaben mehr auf dem KI-Konto. (\(msg))"), fatal: true)
            case 429: throw Failure(message: String(localized: "Zu viele Anfragen – kurz warten. (\(msg))"), retryable: true, retryAfter: wait)
            case 408, 529, 500...599: throw Failure(message: String(localized: "KI-Dienst überlastet – bitte später nochmal."), retryable: true, retryAfter: wait)
            default: throw Failure(message: String(localized: "Der KI-Dienst hat die Anfrage abgelehnt (\(msg))."))
            }
        }
        return json
    }
}
