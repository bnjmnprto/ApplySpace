import Foundation
import SwiftUI

// MARK: - Data file (local/app/data.json, written by local/tools/app-data.mjs)

struct AppData: Codable {
    var generatedAt: String
    var workflowIntelligence: WorkflowIntelligence?
    var summary: Summary
    var charts: Charts
    var jobs: [Job]
    var activity: [Activity]
    var mail: Mail
    var search: SearchInfo
    var automation: Automation?
    var documents: [ReviewDocument]?
    var documentUploads: [UploadPlan]?
    var documentSettings: DocumentSettings?
    var tasks: [ContentTaskInfo]?
    var analytics: AnalyticsData?
    var providers: ProviderCatalog?
    var center: CenterData?
    var intelligence: IntelligenceSnapshot?
    var root: String
}

struct AgentInfo: Codable, Hashable { var loaded: Bool; var state: String?; var runs: Int?; var lastExit: String? }
struct CurrentEval: Codable, Hashable { var id: String; var company: String; var title: String; var step: String?; var startedAt: String? }
struct AutoError: Codable, Hashable, Identifiable { var at: String?; var source: String; var message: String; var id: String { (at ?? "") + source + message } }
struct Automation: Codable {
    struct Search: Codable { var running: Bool; var last: String?; var lastFound: Int; var lastNew: Int; var next: String?; var schedule: String }
    struct Evaluation: Codable { var running: Bool; var paused: Bool; var current: CurrentEval?; var done: Int; var total: Int; var pausedReason: String?; var lastRun: String?; var budgetUsed: Int; var budgetLimit: Int; var next: String?; var schedule: String }
    struct Sources: Codable { var employers: Int; var pendingEmployers: Int; var boards: [String]; var lastScanned: Int }
    var usage: UsageInfo?
    var mode: String?
    var control: SearchControlStatus?
    var workflow: WorkflowInfo?
    var agents: [String: AgentInfo]
    var search: Search
    var evaluation: Evaluation
    var sources: Sources
    var errors: [AutoError]
}

struct UsageRow: Codable { var label: String; var percent: Double; var resets: String? }
struct UsageInfo: Codable { var status: String; var checkedAt: String; var rows: [UsageRow] }

struct SearchControlStatus: Codable {
    var runId:String?;var state:String;var status:String;var step:String?;var detail:String?;var active:Bool;var workerCount:Int;var canRun:Bool;var canPause:Bool;var canResume:Bool;var canStop:Bool;var mode:String;var updatedAt:String?
    var needsLivenessCheck:Bool {
        guard active,let text=updatedAt else{return false}
        let formatter=ISO8601DateFormatter();formatter.formatOptions=[.withInternetDateTime,.withFractionalSeconds]
        guard let at=formatter.date(from:text) else{return false};return Date().timeIntervalSince(at)>5
    }
    static let idle=SearchControlStatus(state:"idle",status:"Idle",active:false,workerCount:0,canRun:true,canPause:false,canResume:false,canStop:false,mode:"on-demand")
}

struct WorkflowInfo: Codable { var state: String; var step: String?; var error: String?; var category: String? }

struct Summary: Codable {
    var scanned: Int? = 0, internships: Int? = 0, prepared: Int? = 0, awaitingReview: Int? = 0
    var discovered = 0, evaluated = 0, strong = 0, submitted = 0, interviews = 0, offers = 0, rejections = 0, followups = 0, pendingReview = 0
    var fresh: Int? = 0, screened: Int? = 0, expired: Int? = 0
}

struct DayCount: Codable, Identifiable { var date: String; var count: Int; var id: String { date } }
struct Bin: Codable, Identifiable { var label: String; var count: Int; var id: String { label } }
struct Charts: Codable {
    var discoveriesByDay: [DayCount]
    var statusCounts: [String: Int]
    var industryCounts: [String: Int]
    var scoreBins: [Bin]
}

struct RemoteInfo: Codable, Hashable { var verdict: String; var text: String }
struct Material: Codable, Hashable, Identifiable { var name: String; var path: String; var kind: String; var id: String { path } }
struct ReportInfo: Codable, Hashable {
    var path: String
    var decision: String?
    var verdict: String?
    var strengths: [String]
    var gaps: [String]
    var nextAction: String?
    var legitimacy: String?
    var archetype: String?
}

struct InternshipInfo: Codable, Hashable { var duration: String?; var hours: String?; var enrollment: String?; var verdict: String; var evidence: [String]; var deadline: String?; var start: String?; var graduation: String? }

struct Job: Codable, Identifiable, Hashable {
    var workplace: WorkplaceInfo?
    var workplaceAssessment: WorkplaceAssessment?
    var matchAnalysis: CandidateAnalysis?
    var sortEvidenceCoverage: Int { matchAnalysis?.coverage ?? -1 }
    var sortGeography: Int { ["verified":0,"unverified":1,"unknown":2,"ineligible":3][workplaceAssessment?.state ?? "unknown"] ?? 2 }
    var sortMatch: Double { Double(matchAnalysis?.score ?? -1) }
    var sortTechnical: Double { Double(matchAnalysis?.components.first{$0.name=="skills"}?.percent ?? -1) }
    var sortEducation: Double { Double(matchAnalysis?.components.first{$0.name=="education"}?.percent ?? -1) }
    var sortExperience: Double { Double(matchAnalysis?.components.first{$0.name=="experience"}?.percent ?? -1) }
    var withdrawn:Bool?
    var workflow: OpportunityWorkflow?
    var remoteEligibility: RemoteEligibility?
    var experienceRequirement: String?
    var logoPath: String?
    var actionPriority: ActionPriority?
    var sortPriority: Int { actionPriority?.rank ?? 2 }
    var sortDeadline:String {deadline ?? "9999"}
    var documentsApproved: Bool?
    var documentDrafts: Int?
    var followupDue: Bool?
    var category: String?
    var eligibility: InternshipInfo?
    var deadline: String?
    var start: String?
    var checkedAt: String?
    var liveness: String?
    var id: String
    var url: String?
    var trackerNum: Int?
    var company: String
    var title: String
    var location: String?
    var salary: String?
    var salaryMin: Double?
    var salaryMax: Double?
    var posted: String?
    var discovered: String?
    var industry: String?
    var remote: RemoteInfo
    var score: Double?
    var score100: Int?
    var status: String
    var displayStatus: String
    var notes: String?
    var report: ReportInfo?
    var reportNum: String?
    var materials: [Material]
    var source: String
    var approved: Bool
    var archived: Bool
    var fresh: Bool?
    var expired: Bool?
    var screenReason: String?
    var evaluating: Bool?

    // Non-optional keys for Table sorting.
    var sortScore: Double { score ?? -1 }
    var sortSalary: Double { salaryMax ?? salaryMin ?? -1 }
    var sortPosted: String { posted ?? discovered ?? "" }
    var sortIndustry: String { industry ?? "~" }
    var sortRemote: Int { ["eligible": 0, "likely": 1, "restricted": 2, "unknown": 3, "not-remote": 4][remote.verdict] ?? 5 }
    var salaryText: String {
        if let salary, (salary.localizedCaseInsensitiveContains("hour") || salary.contains("/hr")) { return salary }
        if let lo = salaryMin, let hi = salaryMax {
            let f = { (v: Double) in v >= 1000 ? "$\(Int((v / 1000).rounded()))k" : "$\(Int(v))" }
            return lo == hi ? f(lo) : "\(f(lo))–\(f(hi))"
        }
        return salary ?? "—"
    }
    var documentsReady: Bool { ["Résumé", "Cover letter"].allSatisfy { kind in [".pdf", ".docx"].allSatisfy { ext in materials.contains { $0.kind == kind && $0.name.hasSuffix(ext) } } } }
    var actionable: Bool { !(category == "Internship" && eligibility?.verdict == "Eligibility unverified") && remote.verdict == "eligible" && expired != true && !archived && !["Applied", "Responded", "Assessment", "Interview", "Offer", "Hired", "Rejected", "Discarded", "SKIP", "Screened out", "Expired"].contains(displayStatus) && !["Degree conflict", "Graduation conflict", "Return-to-school review"].contains(eligibility?.verdict ?? "") }
    var isTracked: Bool { trackerNum != nil }
}

struct Activity: Codable, Identifiable, Hashable {
    var at: String; var kind: String; var text: String
    var id: String { at + text }
}

struct MailProposal: Codable, Identifiable, Hashable {
    var id: String; var company: String; var role: String?; var from_status: String; var to_status: String; var subject: String?; var date: String?
}
struct Mail: Codable { var enabled: Bool; var pending: [MailProposal] }
struct SearchInfo: Codable { var running: Bool; var lastDaily: String? }

// MARK: - Visual vocabulary

enum Palette {
    static func status(_ s: String) -> Color {
        switch s {
        case "Discovered": return Color(red: 0.38, green: 0.54, blue: 0.90)
        case "Needs JD": return .orange
        case "Evaluated": return .blue
        case "Approved": return .teal
        case "Applied": return .indigo
        case "Responded": return .cyan
        case "Assessment": return .purple
        case "Interview": return Color(red: 0.95, green: 0.55, blue: 0.10)
        case "Offer", "Hired": return .green
        case "Rejected", "Expired": return .red
        case "Screened out": return Color(red: 0.55, green: 0.55, blue: 0.58)
        default: return .gray
        }
    }
    static func remote(_ v: String) -> Color {
        switch v {
        case "eligible": return .green
        case "likely": return .orange
        case "restricted": return .orange
        case "not-remote", "excluded": return .red
        default: return .gray
        }
    }
    static func remoteLabel(_ v: String) -> String {
        switch v {
        case "eligible": return "State confirmed"
        case "likely": return "Confirm state"
        case "restricted": return "Confirm state"
        case "not-remote": return "Not fully remote"
        case "excluded": return "State excluded"
        default: return "Unknown"
        }
    }
    static func score(_ s: Double?) -> Color {
        guard let s else { return .secondary }
        return s >= 4.5 ? .green : s >= 4.0 ? Color(red: 0.20, green: 0.65, blue: 0.35) : s >= 3.5 ? .orange : .red
    }
    static func monogram(_ name: String) -> Color {
        let colors: [Color] = [.blue, .indigo, .purple, .teal, .pink, .orange, .green, .cyan]
        let h = name.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7fffffff }
        return colors[h % colors.count]
    }
}

enum Fmt {
    static let iso: ISO8601DateFormatter = { let f = ISO8601DateFormatter(); f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]; return f }()
    static let isoPlain = ISO8601DateFormatter()
    static func date(_ s: String?) -> Date? {
        guard let s, !s.isEmpty else { return nil }
        if let d = iso.date(from: s) ?? isoPlain.date(from: s) { return d }
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX")
        for p in ["yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd"] { f.dateFormat = p; if let d = f.date(from: String(s.prefix(p == "yyyy-MM-dd" ? 10 : 19))) { return d } }
        return nil
    }
    static func short(_ s: String?) -> String {
        guard let d = date(s) else { return s ?? "—" }
        return d.formatted(.dateTime.month(.abbreviated).day().year())
    }
    static func relative(_ s: String?) -> String {
        guard let d = date(s) else { return s ?? "" }
        return d.formatted(.relative(presentation: .named))
    }
}

struct LocalValidation: Codable { var correct: Int; var total: Int; var passed: Bool; var model: String; var checkedAt: String; var scope: String }
struct ProviderCatalog: Codable { var localValidation: LocalValidation?; var selected: String?; var providers: [ProviderHealth] }
struct ProviderHealth: Codable, Identifiable { var id: String; var name: String; var available: Bool; var status: String; var reason: String; var checkedAt: String?; var rows: [UsageRow]; var models: [String]?; var model: String? }
struct AnalyticsCount: Codable, Identifiable { var label: String; var count: Int; var id: String { label } }
struct AnalyticsGroup: Codable, Identifiable { var label: String; var total: Int; var submitted: Int; var responded: Int; var interviews: Int; var offers: Int; var medianResponseDays: Double?; var datedResponses: Int; var id: String { label } }
struct CompensationGroup: Codable, Identifiable { var label: String; var count: Int; var median: Double?; var id: String { label } }
struct AnalyticsData: Codable {
    var scoreBands: [AnalyticsGroup]?
    var resumeVersions: [AnalyticsGroup]?
    var rejections: Int?
    var submitted: Int; var responded: Int; var interviews: Int; var offers: Int
    var responseRate: Double?; var interviewRate: Double?; var offerRate: Double?; var medianResponseDays: Double?
    var responseDateCoverage: Int; var funnel: [AnalyticsCount]
    var industries: [AnalyticsGroup]; var employers: [AnalyticsGroup]; var sources: [AnalyticsGroup]; var categories: [AnalyticsGroup]
    var compensationBins: [CompensationBin]; var compensation: [CompensationGroup]; var skills: [AnalyticsCount]; var gaps: [AnalyticsCount]
    var jdCoverage: Int; var totalRecords: Int; var sourceErrors: Int; var notes: String
}

struct ContentTaskInfo: Codable, Identifiable { var id: String; var jobId: String; var kind: String; var status: String; var step: String; var provider: String; var error: String?; var updatedAt: String? }

struct CompensationBin: Codable, Identifiable { var period: String; var label: String; var count: Int; var id: String { period + label } }

struct DocumentSettings: Codable { var mode: String; var bulkPaused: Bool }
struct WordChangeSegment: Codable { var text: String; var kind: String }
struct WordChange: Codable { var label: String; var before: String; var after: String; var reason: String; var segments: [WordChangeSegment] }
struct ReviewDocument: Codable, Identifiable {
    var id: String; var jobId: String; var company: String; var title: String; var kind: String; var mode: String; var revision: Int; var status: String; var sample: Bool; var restored: Bool
    var masterDocx: String; var masterPdf: String; var docx: String; var pdf: String; var pages: Int; var docxHash: String; var pdfHash: String; var approved: Bool; var needsRefresh: Bool; var changes: [WordChange]; var history: [DocumentRevision]?; var syncMessage: String?
    var label: String { kind == "resume" ? "Résumé" : "Cover letter" }
}

struct DocumentRevision: Codable, Identifiable { var revision: Int; var docx: String; var pdf: String; var status: String; var id: String { docx + pdf } }
struct UploadRule: Codable { var format: String?; var evidence: String?; var include: Bool? }
struct UploadRequirements: Codable { var resume: UploadRule?; var cover: UploadRule? }
struct UploadFile: Codable, Identifiable { var documentId: String; var kind: String; var label: String; var revision: Int; var format: String; var name: String; var path: String; var sha256: String; var id: String { documentId + format } }
struct UploadPlan: Codable { var jobId: String; var requirements: UploadRequirements; var files: [UploadFile]; var errors: [String]; var ready: Bool; var token: String }

struct CenterData: Codable { var profile: String; var entries: [ReadinessEntry]; var library: [AnswerMetadata]; var skills: SkillsSnapshot; var calendar: [ReadinessEntry]; var notes: String }
struct ATSSupport: Codable { var name: String; var assisted: Bool; var message: String }
struct ReadinessEntry: Codable, Identifiable {
    var withdrawn:Bool?;var withdrawnAt:String?;var notes:String?;var history:[ApplicationHistoryItem]?;var confirmations:[ApplicationHistoryItem]?;var checklist: [ChecklistItem]?; var qualificationsReviewed: Bool?; var supportingReviewed: Bool?; var finalReviewed: Bool?
    var jobId: String; var key: String; var labels: [String]; var blockers: [String]; var ready: Bool; var submitted: Bool; var deadline: String?; var days: Int?; var profile: String; var screeningReviewed: Bool; var remoteEvidence: String; var academicEvidence: String; var staleReview: Bool; var outdatedDocuments: [String]; var outdatedEvaluation: Bool; var deferredUntil: String?; var skipped: Bool; var priority: Double; var ats: ATSSupport; var answerCount: Int; var practiceCount: Int; var followupDue: String?; var followupReminderDue: Bool?; var id: String { jobId }
}
struct AnswerMetadata: Codable, Identifiable { var id: String; var question: String; var scope: String; var context: String; var jobId: String?; var source: String; var status: String; var revision: Int; var personalReview: Bool }
struct PrivateAnswer: Codable, Identifiable { var id: String; var question: String; var value: String; var scope: String; var context: String; var jobId: String?; var source: String; var status: String; var revision: Int; var personalReview: Bool }
struct SkillsSnapshot: Codable { var industryCounts: [AnalyticsCount]?; var denominator: Int; var total: Int; var rows: [SkillFinding]; var notes: String }
struct SkillMonth:Codable,Identifiable {var month:String;var sample:Int;var mentions:Int;var id:String {month}}
struct SkillFinding: Codable, Identifiable { var monthlyMentions:[SkillMonth]?; var industryMentions: [AnalyticsCount]?; var label: String; var category: String; var count: Int; var documented: Bool; var evidence: String; var industries: [String]; var examples: [SkillExample]; var recommendation: String; var id: String { label } }
struct SkillExample: Codable { var company: String; var url: String; var excerpt: String }
struct InterviewQuestion: Codable, Hashable, Identifiable { var category: String; var question: String; var id: String { question } }
struct PracticeTurn: Codable, Identifiable { var question: String; var answer: String; var at: String; var feedback: String; var id: String { at + question } }
struct FollowupDraft: Codable { var due: String; var draft: String }
struct StarDraft: Codable, Identifiable { var title: String; var source: String; var situation: String; var task: String; var action: String; var result: String; var id: String {title} }
struct InterviewPackage: Codable { var starDrafts: [StarDraft]?; var jobId: String; var source: String; var employerSummary: String; var questions: [InterviewQuestion]; var evidence: [String]; var star: String; var practice: [PracticeTurn]; var followup: FollowupDraft }

struct IntelligenceSnapshot: Codable { var generatedAt: String; var counts: [AnalyticsCount]; var sections: [IntelligenceSection]; var learning: LearningSnapshot; var jdCoverage: Int }
struct IntelligenceSection: Codable, Identifiable { var id: String; var title: String; var summary: String; var items: [IntelligenceItem] }
struct IntelligenceItem: Codable, Identifiable { var id: String; var title: String; var subtitle: String; var details: [String]; var tags: [String]; var jobId: String?; var url: String?; var score: Int? }
struct LearningSnapshot: Codable { var enabled: Bool; var weights: [LearningWeight]; var decisions: Int }
struct LearningWeight: Codable, Identifiable { var label: String; var value: Int; var id: String {label} }
struct NetworkContact: Codable, Identifiable { var id: String; var name: String; var employer: String; var role: String?; var email: String?; var profile: String?; var source: String?; var notes: String?; var due: String?; var draft: String?; var referral: String? }

struct ActionPriority: Codable, Hashable {
    var level: String; var label: String; var rank: Int; var color: String
    var reason: String; var nextAction: String; var facets: [String]; var deadlineDays: Int?; var qualificationScore: Double?; var readinessUnchanged: Bool?
}

struct Population: Codable, Identifiable {var id:String;var label:String;var definition:String;var count:Int;var ids:[String]}
struct WorkflowIntelligence: Codable {var populations:[String:Population];var pipeline:[Population];var stages:[Population]}
struct ChecklistItem: Codable, Hashable, Identifiable {var id:String;var label:String;var state:String;var target:String;var detail:String}
struct ReviewTask: Codable, Hashable, Identifiable {var id:String;var label:String;var target:String;var state:String}
struct OpportunityWorkflow: Codable, Hashable {var stage:String;var active:Bool;var reviewQueue:Bool;var tasks:[ReviewTask];var checklist:[ChecklistItem]}
struct RemoteEligibility: Codable, Hashable {var state:String;var label:String;var evidence:String;var source:String?;var checkedAt:String?}
extension AppData {
    func population(_ id:String)->Population? {workflowIntelligence?.populations[id]}
    func count(_ id:String)->Int {population(id)?.count ?? 0}
    func contains(_ id:String,_ job:Job)->Bool {population(id)?.ids.contains(job.id) ?? false}
}

struct ApplicationHistoryItem:Codable,Identifiable {var at:String;var text:String;var id:String{at+text}}
