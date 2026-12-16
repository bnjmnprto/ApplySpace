import Foundation

struct EmployerWorkplaceEvidence: Codable, Hashable {var text:String;var source:String?;var field:String}
struct WorkplaceInfo: Codable, Hashable {
 var arrangement:String;var label:String;var evidence:[EmployerWorkplaceEvidence];var officeLocation:String?;var officeAttendance:String?;var timeZoneRequirements:[String];var residencyRequirements:[String];var geographicRestrictions:[String];var source:String?;var checkedAt:String?
}
struct WorkplaceAssessment: Codable, Hashable {var state:String;var alignment:String;var blocked:Bool;var label:String;var reasons:[String];var commuteKm:Double?;var distanceMethod:String;var officeAttendance:String?;var officeLocation:String?}
struct MatchDimension:Codable,Hashable,Identifiable {var name:String;var label:String;var percent:Int?;var weight:Double;var methodology:String;var candidateEvidence:[String];var employerEvidence:[String];var explanation:String;var id:String{name}}
struct MatchQualification:Codable,Hashable,Identifiable {var label:String;var status:String;var importance:String;var candidateEvidence:String;var employerEvidence:[String];var recommendation:String;var id:String{label}}
struct MatchGate:Codable,Hashable,Identifiable {var name:String;var status:String;var detail:String;var id:String{name}}
struct MatchHistory:Codable,Hashable,Identifiable {var fingerprint:String;var score:Int?;var evaluatedAt:String;var profileVersion:String;var id:String{fingerprint}}
struct CandidateAnalysis:Codable,Hashable {var fingerprint:String;var methodologyVersion:String;var score:Int?;var fitFive:Double?;var coverage:Int;var completeness:String;var evaluatedAt:String;var profileVersion:String;var profileSource:String;var source:String?;var title:String;var company:String;var components:[MatchDimension];var qualifications:[MatchQualification];var gates:[MatchGate];var workplace:WorkplaceInfo;var geography:WorkplaceAssessment;var limitations:[String];var history:[MatchHistory]?}
