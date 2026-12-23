//
//  ClipInvite.swift
//  FamilyCourt · FamilyCourtClip
//
//  소환장 — 링크 하나로 앱 없이 사건을 보고 배심원으로 판결을 보낸다.
//  링크는 Apple 이 앱 클립마다 주는 기본 주소다. 앱이 깔려 있으면 앱이, 없으면 앱 클립이 열린다.
//  앱 클립은 기록을 쓸 곳이 없어서 판결도 링크로 돌아온다: 배심원이 고르면 '돌려보내는 링크'(v 가 있는 것)를
//  보내고, 부른 사람이 그것을 누르면 앱이 그 사건에 배심원 판결을 적는다 (→ Store.addJuryVote).
//

import Foundation

struct ClipInvite: Equatable, Identifiable {
    var caseId: String
    var isCriminal = false
    var caseNo = ""
    var title = ""
    var desc = ""
    var want = ""
    /// 피고가 적은 이야기 — 배심원이 양쪽 말을 다 보고 판결한다.
    var defense = ""
    var accuser = ""
    var accused = ""
    var court = ""
    /// 배심원이 고른 판결(`verdicts` 의 차례). 있으면 돌려보내는 링크다.
    var vote: Int?
    var juror = ""

    var id: String { caseId + (vote.map { "#\($0)" } ?? "") }
    var isReply: Bool { vote != nil }

    /// 판결의 표준 값 — 앱이 저장하는 값과 같다(`Vocab.verdictOptions`). 링크에는 차례만 싣는다.
    static func verdicts(criminal: Bool) -> [String] {
        criminal ? ["유죄", "무죄", "선처"] : ["원고 승소", "피고 승소", "화해 권고"]
    }

    private static let base = "https://appclip.apple.com/id?p=com.family.familycourt.Clip"
    private static let group = "group.com.family.familycourt"
    private static let handoffKey = "clipInvite"

    init(caseId: String, isCriminal: Bool = false, caseNo: String = "", title: String = "", desc: String = "",
         want: String = "", defense: String = "", accuser: String = "", accused: String = "", court: String = "",
         vote: Int? = nil, juror: String = "") {
        self.caseId = caseId
        self.isCriminal = isCriminal
        self.caseNo = caseNo
        self.title = title
        self.desc = desc
        self.want = want
        self.defense = defense
        self.accuser = accuser
        self.accused = accused
        self.court = court
        self.vote = vote
        self.juror = juror
    }

    init?(url: URL?) {
        guard let url, url.host == "appclip.apple.com",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems else { return nil }
        func value(_ name: String) -> String? { items.first { $0.name == name }?.value }
        guard let id = value("c"), (1...40).contains(id.count),
              id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }) else { return nil }
        caseId = id
        isCriminal = value("k") == "1"
        caseNo = Self.clean(value("n"), 30)
        title = Self.clean(value("t"), 60)
        desc = Self.clean(value("d"), 200, lines: true)
        want = Self.clean(value("w"), 60)
        defense = Self.clean(value("e"), 200, lines: true)
        accuser = Self.clean(value("a"), 24)
        accused = Self.clean(value("b"), 24)
        court = Self.clean(value("o"), 30)
        juror = Self.clean(value("j"), 24)
        if let raw = value("v") {
            guard let n = Int(raw), (0..<3).contains(n) else { return nil }
            vote = n
        }
        // 사건 내용이 없는 소환장은 보여 줄 것이 없다.
        guard vote != nil || !title.isEmpty else { return nil }
    }

    var url: URL {
        var parts = URLComponents(string: Self.base)!
        var items = parts.queryItems ?? []
        func add(_ name: String, _ value: String) { if !value.isEmpty { items.append(URLQueryItem(name: name, value: value)) } }
        add("c", caseId)
        if let vote {
            add("v", String(vote))
            add("j", Self.clean(juror, 24))
            add("t", Self.clean(title, 60))
        } else {
            if isCriminal { add("k", "1") }
            add("n", Self.clean(caseNo, 30))
            add("t", Self.clean(title, 60))
            add("d", Self.clean(desc, 200, lines: true))
            add("w", Self.clean(want, 60))
            add("e", Self.clean(defense, 200, lines: true))
            add("a", Self.clean(accuser, 24))
            add("b", Self.clean(accused, 24))
            add("o", Self.clean(court, 30))
        }
        parts.queryItems = items
        return parts.url!
    }

    /// 배심원이 고른 판결을 부른 사람에게 돌려보내는 링크.
    func reply(vote: Int, juror: String) -> ClipInvite {
        ClipInvite(caseId: caseId, isCriminal: isCriminal, title: title, vote: vote, juror: juror)
    }

    /// 보이지 않는 글자를 걷어 내고 길이를 자른다. 줄바꿈은 사건 내용에서만 남긴다.
    private static func clean(_ text: String?, _ limit: Int, lines: Bool = false) -> String {
        let kept = (text ?? "").unicodeScalars.filter { scalar in
            if scalar == "\n" { return lines }
            return !CharacterSet.controlCharacters.contains(scalar)
        }
        return String(String(kept).prefix(limit)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: 앱 클립 → 앱

    /// 앱 클립이 담아 둔다 — 앱을 받아 처음 열면 같은 소환장이 열린다.
    func keepForApp() {
        UserDefaults(suiteName: Self.group)?.set(url.absoluteString, forKey: Self.handoffKey)
    }

    /// 앱이 한 번 꺼내 간다.
    static func takeFromClip() -> ClipInvite? {
        guard let defaults = UserDefaults(suiteName: group), let text = defaults.string(forKey: handoffKey) else { return nil }
        defaults.removeObject(forKey: handoffKey)
        return ClipInvite(url: URL(string: text))
    }
}
