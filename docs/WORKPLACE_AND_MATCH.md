# Workplace preferences and Candidate Match Analysis

Workplace arrangements, geographic support, professional fit and action priority are separate fields. Remote is blue, hybrid purple, on-site teal and unspecified gray. These colors do not replace the red/orange/yellow/blue/gray priority hierarchy.

Open **Settings → Workplace & Location Preferences** or the application menu. The first-launch profile wizard uses the same editor. Choose Preferred, Acceptable or Excluded independently for Remote, Hybrid and On-site; Open to all is an explicit choice. Add countries, states/provinces, cities, postal codes and optional coordinate pairs for up to 20 locations. Specify commute distance in kilometers or miles, relocation willingness and domestic/international remote scope. Saving requires confirmation and privately checkpoints the prior profile. No saved opportunity, document or application history is deleted.

Legacy personal profiles are read through a compatibility adapter. The existing fully remote, Maryland-eligible requirement stays mandatory; no migration writes or broadens that profile. Fresh users have independent explicit preferences. Editing display filters does not change search preferences. The shared workplace chips support multiple selections and persist separately in personal, Beta and Demo preference namespaces across Opportunities, Internships, Application Center, Review Queue and Market Intelligence.

## Employer evidence and geography

Classification uses explicit employer workplace metadata, relevant title/location labels and role-specific description clauses. A city alone does not imply on-site work; remote-sensing job titles do not imply remote work. Conflicting/alternative evidence remains unspecified. Advertised office attendance/location, residency restrictions and time-zone clauses are retained with employer URL and check date. Source text is untrusted data, never executable instructions.

US state restrictions use the existing evidence classifier. Other configured countries/provinces require explicit supported employer wording; unknown or ambiguous geography requires review. Generic US remote is not permission for every state; international scope does not override explicit exclusions. Geographic support describes alignment with configured locations, not independently verified residency, work authorization or legal eligibility. Those remain separate review gates.

Commute distance is the Haversine great-circle distance between explicitly supplied location coordinates and captured employer coordinates. The minimum across configured origins is used. Missing coordinates produce Unknown, never an invented distance. Postal codes and city labels are not geocoded. This is not a driving distance or travel-time service; routes, traffic, time-zone compatibility and legal work rights require review. No addresses are transmitted to a geocoding service.

The native on-demand search invokes the existing ATS scanner through a per-run configuration. Legacy profiles retain their existing location filter. An explicit arrangement policy permits broader collection where needed; employer-evidence gates apply before AI evaluation or application preparation. Unknown records remain reviewable rather than being treated as confirmed eligible. Run/Pause/Resume/Stop ownership remains with the existing controller. No search is initiated by opening these preferences.

## Visual match analysis

Click the percentage/analysis control on opportunity cards or tables, in an opportunity inspector, Application Center, Review Queue, Skills Intelligence examples or Market Intelligence. The shared native analysis displays five expandable dimensions, evidence badges, gaps, independent eligibility panels and immutable prior analyses. Re-evaluate locally uses current saved employer text and reviewed candidate facts; it makes no model or network call.

Default weights are Technical skills 35%, Educational background 20%, Relevant experience 20%, Industry alignment 15%, Career objectives 10%. Adjust them through Candidate Profile & Matching Weights. The UI shows the total and the backend rejects totals other than 100%. Old explicit weights retain their meaning until edited. See MATCHING_METHODOLOGY.md for formulas and limitations.

The new percentage divided by 20 is its five-point evidence-fit equivalent: 88% = 4.4/5. Saved historical employer evaluation scores are preserved and labeled separately. Preliminary results can score highly with little evidence; completeness is disclosed weight coverage, never a confidence probability or hiring prediction. Unavailable degree/experience/industry evidence remains Unknown.

Market charts count actual saved records by workplace, industry, internship category, observed location and posting month. Advertised USD pay is grouped by workplace and period; different currencies/periods and missing pay are not silently combined. Posting-month differences are observed availability, not proof that employers changed arrangements. All cohorts are convenience samples with missing-data and coverage limitations. CSV/JSON exports include workplace dimensions.
