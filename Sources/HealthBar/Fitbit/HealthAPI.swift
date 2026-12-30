import Foundation

// Client for the Google Health API v4 (the Fitbit successor).
// Reads the data types the widget needs: steps, active minutes,
// resting heart rate, sleep. Tokens refresh automatically on 401.
final class HealthAPI {

    private var access: String
    private var refresh: String
    private var clientID: String { UserDefaults.standard.string(forKey: "fitbitClientID") ?? "" }

    private let base = "https://health.googleapis.com/v4"
    private static let sleepFmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH:mm:ssX"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f
    }()
    private let session: URLSession

    init() {
        access = ""
        refresh = ""
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        session = URLSession(configuration: cfg)
    }

    func setToken(_ token: OAuthFlow.Token) {
        access = token.access
        refresh = token.refresh
    }

    // Verifies the user's Google account is linked to Google Health.
    // Throws .notLinked if the user still needs to sign up.
    func verify() async throws {
        _ = try await get("/users/me/identity")
    }

    // Steps today — uses dailyRollUp for accurate sum.
    func stepsToday() async throws -> [Int] {
        let cal = Calendar.current
        let d = cal.dateComponents([.year, .month, .day], from: Date())
        let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.date(from: d)!)!
        let td = cal.dateComponents([.year, .month, .day], from: tomorrow)
        let json = try await post("/users/me/dataTypes/steps/dataPoints:dailyRollUp", body: [
            "range": [
                "start": ["date": ["year": d.year!, "month": d.month!, "day": d.day!]],
                "end": ["date": ["year": td.year!, "month": td.month!, "day": td.day!]],
            ],
            "windowSizeDays": 1,
        ])
        guard let points = json["rollupDataPoints"] as? [[String: Any]] else {
            return [0] + [Int](repeating: 0, count: 23)
        }
        for point in points {
            guard let cs = point["civilStartTime"] as? [String: Any],
                  let ds = cs["date"] as? [String: Any],
                  let pd = ds["day"] as? Int,
                  pd == d.day else { continue }
            if let steps = point["steps"] as? [String: Any],
               let count = Int(steps["countSum"] as? String ?? "") {
                print("[api] steps today: \(count)")
                return [count] + [Int](repeating: 0, count: 23)
            }
        }
        return [0] + [Int](repeating: 0, count: 23)
    }

    // Steps for each of the last `days` calendar days, oldest first.
    func stepsLast7Days() async throws -> [Int] {
        let cal = Calendar.current
        // Find Monday of current week (weekday 2 = Monday in iOS Calendar)
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today)
        let mondayOffset = weekday - 2  // Monday is 2 in iOS calendar
        let sundayOffset = 6 - mondayOffset
        let monday = cal.date(byAdding: .day, value: -mondayOffset, to: today) ?? today
        let sunday = cal.date(byAdding: .day, value: sundayOffset, to: today) ?? today

        func civil(_ date: Date) -> [String: Any] {
            let c = cal.dateComponents([.year, .month, .day], from: date)
            return ["date": [
                "year": c.year ?? 0,
                "month": c.month ?? 1,
                "day": c.day ?? 1,
            ], "time": ["hours": 0, "minutes": 0]]
        }

        let body: [String: Any] = [
            "range": ["start": civil(monday), "end": civil(cal.date(byAdding: .day, value: 1, to: sunday) ?? sunday)],
            "windowSizeDays": 1,
            "dataSourceFamily": "users/me/dataSourceFamilies/google-sources",
        ]

        let json = try await post("/users/me/dataTypes/steps/dataPoints:dailyRollUp", body: body)
        var perDay = Array(repeating: 0, count: 7)
        let points = json["rollupDataPoints"] as? [[String: Any]] ?? []
        for point in points {
            guard let civilStart = point["civilStartTime"] as? [String: Any],
                  let d = civilStart["date"] as? [String: Any],
                  let y = d["year"] as? Int, let m = d["month"] as? Int, let day = d["day"] as? Int else { continue }
            var comps = DateComponents()
            comps.year = y; comps.month = m; comps.day = day
            guard let date = cal.date(from: comps) else { continue }
            let offset = cal.dateComponents([.day], from: monday, to: date).day ?? 0
            guard (0..<7).contains(offset) else { continue }
            // steps can be countSum (number) or countTotal (string)
            let stepsRaw = point["steps"] as? [String: Any]
            let count = stepsRaw?["countSum"] as? String ?? stepsRaw?["count"] as? String ?? ""
            let steps = Int(count) ?? 0
            perDay[offset] = steps
        }
        return perDay
    }

    // Active minutes today (fat-burn and up).
    func activeMinutes() async throws -> Int? {
        let today = todayString()
        let json = try await get("/users/me/dataTypes/active-minutes/dataPoints?filter=active_minutes.interval.civil_start_time >= \"\(today)T00:00:00\" AND active_minutes.interval.civil_start_time < \"\(tomorrowString())\"")
        var total = 0
        for point in dataPoints(json) {
            guard let am = point["activeMinutes"] as? [String: Any],
                  let levels = am["activeMinutesByActivityLevel"] as? [[String: Any]] else { continue }
            for level in levels {
                if let mins = Int(level["activeMinutes"] as? String ?? "") {
                    total += mins
                }
            }
        }
        return total > 0 ? total : nil
    }

    // Resting heart rate for today (daily record).
    func restingHR() async throws -> Int? {
        let json = try await get("/users/me/dataTypes/daily-resting-heart-rate/dataPoints?filter=daily_resting_heart_rate.date >= \"\(todayString())\"")
        for point in dataPoints(json) {
            guard let drhr = point["dailyRestingHeartRate"] as? [String: Any] else { continue }
            if let bpm = Int(drhr["beatsPerMinute"] as? String ?? "") {
                return bpm
            }
        }
        return nil
    }

    // Previously slept minutes (latest session ending this morning).
    func sleepMinutes() async throws -> Int? {
        let yesterday = daysAgoString(1)
        print("[api] fetching sleep...")
        let json = try await get("/users/me/dataTypes/sleep/dataPoints:reconcile?filter=sleep.interval.civil_end_time >= \"\(yesterday)\"")
        var best: Int?
        for point in dataPoints(json) {
            guard let sleep = point["sleep"] as? [String: Any],
                  let interval = sleep["interval"] as? [String: Any],
                  let startStr = interval["startTime"] as? String,
                  let endStr = interval["endTime"] as? String else {
                print("[api] sleep: missing interval data")
                continue
            }
            let fmt = DateFormatter()
            fmt.dateFormat = "yyyy-MM-dd'T'HH:mm:ssX"
            fmt.locale = Locale(identifier: "en_US_POSIX")
            guard let start = fmt.date(from: startStr),
                  let end = fmt.date(from: endStr) else {
                print("[api] sleep: failed to parse dates '\(startStr)' '\(endStr)'")
                continue
            }
            let minutes = Int(end.timeIntervalSince(start) / 60)
            print("[api] sleep session: \(startStr) -> \(endStr) = \(minutes) min")
            if minutes > 0 { best = max(best ?? 0, minutes) }
        }
        print("[api] sleep total: \(best.map { "\($0) min" } ?? "none")")
        return best
    }

    // Sleep minutes for each of the last 7 days (manual aggregation from reconcile).
    func sleepLast7Days() async throws -> [Int] {
        let cal = Calendar.current
        // Find Monday of current week
        let today = cal.startOfDay(for: Date())
        let weekday = cal.component(.weekday, from: today)
        let mondayOffset = weekday - 2
        let monday = cal.date(byAdding: .day, value: -mondayOffset, to: today) ?? today
        let mondayStr = daysAgoForDate(monday)

        // Fetch sleep data for this week
        let filter = "sleep.interval.civil_end_time >= \"\(mondayStr)\""
        print("[api] sleep 7d filter: \(filter)")
        let json = try await get("/users/me/dataTypes/sleep/dataPoints:reconcile?filter=\(filter)")
        var perDay = [Int](repeating: 0, count: 7)
        print("[api] sleep 7d: processing \(dataPoints(json).count) points")
        for point in dataPoints(json) {
            guard let sleep = point["sleep"] as? [String: Any],
                  let interval = sleep["interval"] as? [String: Any],
                  let endStr = interval["endTime"] as? String,
                  let startStr = interval["startTime"] as? String else {
                print("[api] sleep 7d: skipping point - missing data")
                continue
            }
            guard let end = HealthAPI.sleepFmt.date(from: endStr),
                  let start = HealthAPI.sleepFmt.date(from: startStr) else {
                print("[api] sleep 7d: failed to parse \(startStr) -> \(endStr)")
                continue
            }
            let ed = cal.dateComponents([.year, .month, .day], from: end)
            let dayOfSess = cal.date(from: ed) ?? end
            let dayOffset = cal.dateComponents([.day], from: monday, to: dayOfSess).day ?? 0
            guard (0..<7).contains(dayOffset) else {
                print("[api] sleep 7d: dayOffset=\(dayOffset) out of range for end=\(endStr)")
                continue
            }
            let mins = Int(end.timeIntervalSince(start) / 60)
            print("[api] sleep 7d: day=\(dayOffset) mins=\(mins) end=\(endStr)")
            if mins > 0 { perDay[dayOffset] = max(perDay[dayOffset], mins) }
        }
        print("[api] sleep 7d result: \(perDay)")
        return perDay
    }

    private func daysAgoForDate(_ date: Date) -> String {
        let cal = Calendar.current
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.calendar = cal
        return f.string(from: cal.startOfDay(for: date))
    }

    // "Who the coach is talking to" — profile from Google Health.
    struct Profile {
        var age: Int?
        var weightKg: Double?
        var heightCm: Double?
        var bodyFat: Double?
        var strideLengthMm: Int?
    }

    func profile() async throws -> Profile {
        var p = Profile()
        let prof = try? await get("/users/me/profile")
        if let age = prof?["age"] as? Int, age > 0 {
            print("[api] profile age: \(age)")
            p.age = age
        }
        // stride length
        if let stride = prof?["strideLength"] as? [String: Any],
           let mm = stride["millimeters"] as? Int {
            print("[api] stride length: \(mm)mm")
            p.strideLengthMm = mm
        } else {
            print("[api] no stride length in profile")
        }
        // weight / height / body fat come from data points the user logged
        let since = daysAgoString(30)

        let weight = try? await get("/users/me/dataTypes/weight/dataPoints?\(encodedFilter("weight", since))")
        for point in dataPoints(weight ?? [:]) {
            guard let w = point["weight"] as? [String: Any],
                  let grams = w["weightGrams"] as? Double else { continue }
            p.weightKg = grams / 1000
            break
        }

        let height = try? await get("/users/me/dataTypes/height/dataPoints?\(encodedFilter("height", since))")
        for point in dataPoints(height ?? [:]) {
            guard let h = point["height"] as? [String: Any],
                  let mm = Int(h["heightMillimeters"] as? String ?? "") else { continue }
            p.heightCm = Double(mm) / 10
            break
        }

        let fat = try? await get("/users/me/dataTypes/body-fat/dataPoints?\(encodedFilter("body_fat", since))")
        for point in dataPoints(fat ?? [:]) {
            guard let bf = point["bodyFat"] as? [String: Any],
                  let pct = bf["percentage"] as? Double else { continue }
            p.bodyFat = pct
            break
        }

        return p
    }

    private func encodedFilter(_ dataType: String, _ since: String) -> String {
        let filter = "\(dataType).sample_time.civil_time >= \"\(since)\""
        return "filter=\(filter.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? filter)"
    }

    private func dataPoints(_ json: [String: Any]) -> [[String: Any]] {
        let points = json["dataPoints"] as? [[String: Any]] ?? []
        // reconcile returns dataPointName instead of name, same rest shape
        return points.reversed() // newest first
    }

    private func civilHour(_ interval: [String: Any]?) -> Int {
        guard let interval,
              let civil = interval["civilStartTime"] as? [String: Any],
              let time = civil["time"] as? [String: Any] else { return 0 }
        return time["hours"] as? Int ?? 0
    }

    private func todayString() -> String { daysAgoString(0) }

    private func daysAgoString(_ days: Int) -> String {
        let cal = Calendar.current
        let date = cal.date(byAdding: .day, value: -days, to: Date()) ?? Date()
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.calendar = cal
        return f.string(from: date)
    }

    private func tomorrowString() -> String {
        let cal = Calendar.current
        let date = cal.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.calendar = cal
        return f.string(from: date)
    }

    private func get(_ path: String) async throws -> [String: Any] {
        try await request(method: "GET", path: path, body: nil)
    }

    private func post(_ path: String, body: [String: Any]) async throws -> [String: Any] {
        try await request(method: "POST", path: path, body: body)
    }

    private func request(method: String, path: String, body: [String: Any]?) async throws -> [String: Any] {
        var req = URLRequest(url: URL(string: base + path)!)
        req.httpMethod = method
        req.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode == 401 {
            print("[api] 401, refreshing token...")
            try await refreshToken()
            var retry = URLRequest(url: URL(string: base + path)!)
            retry.httpMethod = method
            retry.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
            retry.setValue("application/json", forHTTPHeaderField: "Accept")
            if let body {
                retry.setValue("application/json", forHTTPHeaderField: "Content-Type")
                retry.httpBody = try JSONSerialization.data(withJSONObject: body)
            }
            let (data2, resp2) = try await session.data(for: retry)
            print("[api] retry status: \((resp2 as? HTTPURLResponse)?.statusCode ?? -1)")
            try ensureOK(resp2, data2)
            return try JSONSerialization.jsonObject(with: data2) as? [String: Any] ?? [:]
        }
        print("[api] \(method) \(path) -> \(httpStatus(resp))")
        try ensureOK(resp, data)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }

    private func refreshToken() async throws {
        print("[api] refreshing refresh token...")
        let token = try await OAuthFlow.refresh(
            clientID: clientID,
            clientSecret: UserDefaults.standard.string(forKey: "fitbitClientSecret") ?? "",
            refreshToken: refresh
        )
        access = token.access
        refresh = token.refresh
        Secrets.write("fitbit-token", token.raw)
        print("[api] refresh ok")
    }

    private func httpStatus(_ resp: URLResponse) -> Int {
        (resp as? HTTPURLResponse)?.statusCode ?? -1
    }

    private func ensureOK(_ resp: URLResponse, _ data: Data) throws {
        guard let http = resp as? HTTPURLResponse else { return }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 400 || http.statusCode == 412,
               String(data: data, encoding: .utf8)?.contains("ACCOUNT_NOT_LINKED") == true {
                throw APIError.notLinked
            }
            throw APIError.http(http.statusCode, String(data: data, encoding: .utf8) ?? "")
        }
    }

    enum APIError: LocalizedError {
        case http(Int, String)
        case notLinked

        var errorDescription: String? {
            switch self {
            case .http(let code, let body):
                return "Google Health API error \(code): \(String(body.prefix(200)))"
            case .notLinked:
                return "Your Google account is not linked to Google Health yet"
            }
        }
    }
}