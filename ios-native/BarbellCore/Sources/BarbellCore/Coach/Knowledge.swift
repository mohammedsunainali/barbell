import Foundation

/// The coach's reference notes. Written for BARBELL in plain words; they state common training
/// guidance, not research results. A qualified trainer should review them before public release.
public struct KnowledgeNote: Sendable, Identifiable {
    public let id: String, title: String, text: String, keys: String
    public var source: CoachSource { CoachSource(id: "note-" + id, title: title, detail: "BARBELL training notes, version \(Knowledge.version)") }
}
public enum Knowledge {
    public static let version = "1"
    public static let notes: [KnowledgeNote] = [
        n("rest", "Rest between sets", "Rest long enough to repeat your effort. Two to three minutes suits heavy compound lifts, and 60 to 90 seconds is usually enough for smaller exercises. If your reps drop sharply from set to set, rest longer.", "rest resting between sets break pause wait long minutes seconds timer recover"),
        n("reps", "How many reps", "Sets of about 5 to 30 reps can all build muscle when they are hard enough. Lower reps with heavier weight train strength more directly. Most people do well with 6 to 12 on big lifts and 10 to 15 on smaller ones.", "reps rep range repetitions how many high low heavy light sets of"),
        n("effort", "How hard to push", "Finish most sets with one to three good reps left. That is hard enough to progress and leaves you able to train again soon. Going to failure now and then is fine on small exercises, less so on heavy squats and deadlifts.", "effort failure rir rpe reserve hard intensity push limit tank close"),
        n("warmup", "Warming up", "Start with a few minutes of easy movement. Then do one to three lighter sets of your first lift, adding weight each time and stopping well before you get tired. Later exercises that use the same muscles need less.", "warm warmup warming up before lifting first set lighter prepare cold"),
        n("deload", "Taking an easier week", "If lifts stall, sleep is poor and everything feels heavy, take an easier week: keep the exercises, and cut sets or weight by roughly a third to a half. Many people do this every four to eight weeks, or simply when they need it.", "deload easy easier light week back off run down burnt burned out overtraining overtrained fatigue tired"),
        n("plateau", "When a lift stops moving", "First check sleep, food and rest between sets. Then change one thing: add a set, use a slightly different rep range, or drop the weight about 10% and build back up. Give a change three to four weeks before judging it.", "plateau stuck stall stalled stalling not going up same weight weeks progress stopped increase break through"),
        n("soreness", "Muscle soreness", "Soreness usually peaks one to two days after something new or harder than usual, then fades. It is not a measure of a good session. Light movement helps, and you can train a mildly sore muscle. Sharp pain or pain in a joint is different: stop and have it checked.", "sore soreness doms ache aching stiff after workout legs next day muscles"),
        n("sleep", "Sleep and training", "Most adults need seven to nine hours. Short sleep makes sets feel harder and slows recovery. After a bad night, train as planned if you feel able, and stop each set a rep or two earlier.", "sleep sleeping slept hours night tired insomnia bed nap"),
        n("protein", "Protein", "A common guideline for people who lift is 1.6 to 2.2 grams of protein per kilogram of body weight a day, spread over your meals. Ordinary food can cover it. If you have kidney disease or another condition, ask your doctor first.", "protein eat eating food diet grams shake whey powder nutrition meal chicken creatine before after carbs"),
        n("frequency", "How often to train", "Two to four sessions a week is enough for most people. Training each muscle about twice a week works well. The best number is the one you keep: three sessions you do beat five you skip.", "often frequency times week days per many daily every day how much split twice"),
        n("volume", "How many sets", "About 10 hard sets per muscle a week is a good target, and beginners grow on fewer. Add a set or two only when you recover well and progress has slowed. More sets help only if you can still do them well.", "volume sets many weekly per muscle enough too much exercises junk"),
        n("cardio", "Cardio and lifting", "Both fit in one week. On the same day, lift first if strength or muscle is your main goal. Easy cardio such as brisk walking or cycling interferes little. General health guidelines suggest at least 150 minutes of moderate activity a week.", "cardio running run cycling treadmill walking hiit conditioning kill gains before after lifting steps bike"),
        n("missed", "After a break", "Missing a session changes nothing: carry on with the next one. After two weeks or more off, start with about 10 to 20% less weight and one set fewer. Strength comes back much faster than it was built.", "missed miss break weeks off holiday vacation away return coming back restart skipped haven trained while gap lose gains"),
        n("overload", "Getting stronger over time", "Do slightly more as you adapt: one more rep, a little more weight, or another set. BARBELL does this for you. When you reach the top of a rep range in every set, it suggests more weight next time.", "progressive overload increase weight add when more heavier go up progress stronger jump"),
        n("form", "Good technique", "Use a weight you can control the whole way, lower it slowly, and move through the full range that feels comfortable. If your shape changes to finish a rep, the set is over. Filming a set from the side shows a lot.", "form technique posture correct properly full range motion control slow tempo cheat cheating film video ego"),
        n("superset", "Supersets", "A superset is two exercises done back to back, then a rest. Pair muscles that do not compete, such as chest and back. It saves time. Keep heavy squats and deadlifts on their own.", "superset supersets back to back pair two exercises save time circuit"),
        n("dropset", "Drop sets and rest-pause", "In a drop set you lower the weight about 20% when you finish and carry on without rest. In rest-pause you rest 10 to 20 seconds and squeeze out a few more reps. Both save time and are tiring, so keep them for the last set of a small exercise.", "drop set dropset drops rest pause burst intensity technique myo"),
        n("stretching", "Stretching", "Save long, still stretches for after training or another day, because holding them just before heavy lifting can take the edge off your strength. Before lifting, move through the positions you are about to use. Lifting through a full range also builds flexibility.", "stretch stretching flexible flexibility mobility static dynamic foam roll rolling yoga tight cool down"),
        n("fatloss", "Losing fat while lifting", "Keep lifting with the same weights to hold on to muscle, eat a little less than you burn, and keep protein up. Losing around half a percent to one percent of body weight a week is a steady pace. You cannot choose where fat comes off first.", "fat loss lose losing weight cut cutting belly lean calories deficit slim abs visible toned tone burn spot"),
        n("muscle", "Building muscle", "Train each muscle about twice a week with around 10 hard sets, add weight or reps over time, eat enough, and sleep. Visible change takes months. If your logged weights rise, it is working.", "build muscle bigger size bulk bulking grow growth hypertrophy mass gain gains how long see results take skinny"),
        n("strength", "Building strength", "Practise the big lifts often with heavier weights for 3 to 6 reps, rest two to four minutes, and stop before your technique breaks. Smaller exercises for the same muscles support them.", "strength strong stronger max power powerlifting heavy triples singles five 5x5"),
        n("beginner", "Starting out", "Pick a full-body plan two or three days a week, choose weights that leave two or three reps in hand, and repeat the same exercises long enough to learn them. Progress comes quickly in the first months. Consistency matters more than the perfect plan.", "beginner start starting new newbie first time gym never lifted where begin nervous machines free weights"),
        n("orm", "One-rep max", "Your one-rep max is the most you can lift once. BARBELL estimates it from sets of 12 reps or fewer, so you never have to test it. Treat it as a trend: it is less accurate at higher reps.", "one rep max 1rm estimate estimated calculate calculated test maximum e1rm accurate"),
        n("bodyweight", "Training without equipment", "Body-weight training builds muscle and strength if the sets are hard. Make it harder by adding reps, slowing down, pausing, or moving to a tougher version, such as from knee push-ups to push-ups. Pulling is the hardest part to cover without a bar or band.", "body weight bodyweight calisthenics home without equipment no gym push ups pull ups harder"),
        n("hydration", "Drinking", "Drink when you are thirsty and start your session well hydrated. Water is enough for most workouts. Take more in the heat or when you sweat a lot.", "water drink drinking hydration hydrate thirsty electrolytes litres liters sweat coffee caffeine preworkout pre"),
        n("older", "Training as you get older", "Strength training is useful at any age. Start lighter, take a little longer to warm up and recover, and build up gradually. Balance work helps too. If you have a health condition or have not trained for years, talk to your doctor first.", "older old age aged aging ageing over 40 50 60 70 sixty fifty seventy years senior too late grandma dad mum"),
    ]
    private static func n(_ id: String, _ title: String, _ text: String, _ keys: String) -> KnowledgeNote { KnowledgeNote(id: id, title: title, text: text, keys: keys) }

    private static let stop: Set<String> = Set("a an and are as at be been but by can could did do does doing for from get give got had has have how i if im in is it its just like me my need of on or should so some than that the their them then there these they this to too was we what when where which who why will with would you your am any about good best better really much ok okay".split(separator: " ").map(String.init))
    static func terms(_ s: String) -> [String] {
        CoachSafety.plain(s).split(separator: " ").map(String.init).filter { !stop.contains($0) }.map { w in
            for end in ["ing", "ed", "es", "s"] where w.hasSuffix(end) && w.count - end.count >= 3 { return String(w.dropLast(end.count)) }
            return w
        }
    }
    private struct Index: Sendable { let docs: [(note: KnowledgeNote, counts: [String: Double], length: Double)], idf: [String: Double], mean: Double }
    private static let index: Index = {
        let docs = notes.map { n -> (KnowledgeNote, [String: Double], Double) in
            var c: [String: Double] = [:]
            for (text, w) in [(n.title, 3.0), (n.keys, 2.0), (n.text, 1.0)] { for t in terms(text) { c[t, default: 0] += w } }
            return (n, c, c.values.reduce(0, +))
        }
        var df: [String: Double] = [:]
        for d in docs { for t in d.1.keys { df[t, default: 0] += 1 } }
        let count = Double(docs.count)
        return Index(docs: docs.map { (note: $0.0, counts: $0.1, length: $0.2) }, idf: df.mapValues { log(1 + (count - $0 + 0.5) / ($0 + 0.5)) }, mean: docs.reduce(0) { $0 + $1.2 } / count)
    }()
    /// BM25 over title, search words and text. Nothing is returned for a question the notes do not cover.
    public static func search(_ question: String, limit: Int = 3) -> [(note: KnowledgeNote, score: Double)] {
        let q = Set(terms(question))
        guard !q.isEmpty else { return [] }
        return index.docs.map { d in
            (note: d.note, score: q.reduce(0.0) { sum, t in
                guard let f = d.counts[t], let idf = index.idf[t] else { return sum }
                return sum + idf * f * 2.2 / (f + 1.2 * (0.25 + 0.75 * d.length / index.mean))
            })
        }
        .filter { $0.score > 1.6 }.sorted { $0.score > $1.score }.prefix(limit).map { $0 }
    }
}
