import Foundation
@main struct NativeMetricsCheck {
 static func main() throws {
 let file=CommandLine.arguments[1],bytes=try Data(contentsOf:URL(fileURLWithPath:file)),data=try JSONDecoder().decode(AppData.self,from:bytes)
 let all=WorkspaceMetric.monitorDefault
 precondition(all.map(\.title)==["Saved opportunities","Active jobs","Active internships","Documents to review","Applications submitted","Evaluated opportunities","Interviews scheduled","Offers received","Rejections"])
 for m in WorkspaceMetric.allCases {precondition(data.population(m.population) != nil);precondition(m.count(data)==data.population(m.population)!.ids.count)}
 precondition(WorkspaceMetric.activeJobs.count(data)+WorkspaceMetric.internships.count(data)==data.count("active"))
 let defaults=UserDefaults(suiteName:"applyspace.metric-check."+UUID().uuidString)!,key="metrics"
 let selection:[WorkspaceMetric]=[.interviews,.activeJobs,.offers];defaults.set(WorkspaceMetric.encode(selection),forKey:key)
 precondition(WorkspaceMetric.decode(defaults.string(forKey:key)!,defaults:all)==selection)
 precondition(WorkspaceMetric.decode("broken",defaults:all)==all)
 precondition(WorkspaceMetric.decode("[]",defaults:all).isEmpty)
 precondition(WorkspaceMetric.decode("[\"internships\",\"internships\",\"future\"]",defaults:all)==[.internships]);defaults.removeObject(forKey:key)
 for m in all {print("\(m.title): \(m.count(data))")};print("PASS shared metric population counts, persisted selection/order, defaults and empty state")
 }
}
