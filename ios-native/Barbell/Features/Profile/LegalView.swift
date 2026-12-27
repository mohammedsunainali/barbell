import SwiftUI

/// The licence asks for the source to be offered with the app, and the same place answers questions.
enum Links {
    static let source = URL(string: "https://github.com/mohammedsunainali/barbell")!
    static let help = URL(string: "https://github.com/mohammedsunainali/barbell/issues")!
}
/// Written from what this app does, so it can only claim what the code does. `docs/PRIVACY.md` carries the same words.
enum LegalPage: String, CaseIterable, Identifiable, Hashable {
    case privacy, terms, licences
    var id: String { rawValue }
    var title: LocalizedStringKey { switch self { case .privacy: "Privacy"; case .terms: "Terms"; case .licences: "Licences" } }
    /// Both licences ask for their full text to travel with the app.
    private static func file(_ name: String) -> String { Bundle.main.url(forResource: name, withExtension: "txt").flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? "" }
    var items: [(String, String)] {
        switch self {
        case .privacy: [
            ("What BARBELL stores", "Your name if you give one, your goals and training preferences, your plan, your workouts, your body weight and height if you enter them, and your conversations with the coach. All of it is stored on this iPhone, inside the app."),
            ("What leaves your iPhone", "Nothing, unless you send it yourself. BARBELL has no account, no server, no ads and no analytics, and it works without an internet connection. When you export a backup or share a workout, you choose where it goes. If another app on this iPhone asked for a workout, the button that sends it back passes on its times, type and sets."),
            ("The coach", "It runs on this iPhone. Where Apple Intelligence is available and turned on, BARBELL uses Apple’s on-device model to understand your words. Your messages are not sent to BARBELL or to anyone else."),
            ("iPhone backups", "If you back up your iPhone with iCloud or a computer, that backup can include BARBELL’s data, like other apps. Apple’s terms apply to it."),
            ("Notifications", "Rest alerts and training-day reminders are created on the phone. BARBELL asks before sending any."),
            ("Deleting your data", "Profile, then Reset everything, erases the data BARBELL keeps on this iPhone, including its recovery copies. Files you exported stay where you put them. Deleting the app also deletes its data."),
            ("Questions", "Profile, then Help and feedback, opens the project’s public page in your browser. What you write there is public, so leave out personal details."),
        ]
        case .terms: [
            ("What BARBELL is", "A tool for planning and logging your own training. Plans come from fixed rules applied to your answers. The coach suggests; you decide."),
            ("Not medical advice", "BARBELL does not know your health. Ask a doctor or a qualified trainer before starting if you are injured, pregnant, unwell or unsure. Stop if something hurts."),
            ("Your choices", "You decide which exercises to do and how much to lift. No result is promised."),
            ("Your data", "It is yours and it lives on this iPhone. If you lose the phone without a backup, it cannot be recovered. Export a backup from time to time."),
            ("Open source", "BARBELL is free software under the GNU AGPL v3, provided as is and without warranty. Profile, then Source code, shows how it is made."),
        ]
        case .licences: [
            ("BARBELL", "Based on openGym by Duarte Santos. GNU Affero General Public License v3 or later, with an app store exception."),
            ("Exercise names and instructions", "hasaneyldrm/exercises-dataset, MIT License. Copyright (c) 2026 Hasan Emir Yıldırım. The text originates from ExerciseDB."),
            ("Body diagram", "MuscleMap, MIT License. Copyright (c) 2026 Melih Colpan. Changed for BARBELL: converted to data, with smaller muscle parts left out."),
            ("Typeface", "Poppins by the Poppins Project Authors, SIL Open Font License 1.1."),
            ("MIT License", Self.file("MIT")),
            ("SIL Open Font License", Self.file("Poppins-OFL")),
        ]
        }
    }
}
struct LegalView: View {
    let page: LegalPage
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.xl) {
                ForEach(page.items, id: \.0) { h, t in VStack(alignment: .leading, spacing: Space.xs) { Text(h).style(.headline).accessibilityAddTraits(.isHeader); Text(t).style(.body, Palette.secondary) } }
            }
            .frame(maxWidth: .infinity, alignment: .leading).padding(Space.page).column()
        }
        .page().navigationTitle(page.title).navigationBarTitleDisplayMode(.inline)
    }
}
