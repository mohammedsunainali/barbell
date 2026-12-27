import Foundation

/// Reads a typed message with fixed rules. `sure` is false when the words only half fit, which is
/// when the phone's language model, if there is one, gets a say.
public struct CoachReader {
    let library: ExerciseLibrary, near: [String]
    /// `active` first, then today, then the rest of the plan and what was trained before: "bench" means
    /// the bench press this person does.
    public init(_ state: AppState, active: ActiveWorkout? = nil, today: Day = .today) {
        library = state.library
        var seen = Set<String>()
        let ids = (active?.entries.map(\.exercise) ?? []) + state.routines(on: today).flatMap { $0.ex.map(\.id) } + state.routines.flatMap { $0.ex.map(\.id) } + state.workouts.suffix(40).reversed().flatMap { $0.entries.map(\.exercise) }
        near = ids.filter { seen.insert($0).inserted }
    }

    public func read(_ message: String) -> (intent: CoachIntent, sure: Bool) {
        // "dont", "don't" and "do not" read the same, and so do the usual texting shortcuts.
        let t = Self.short.reduce(CoachSafety.plain(message)) { $0.replacingOccurrences(of: $1.0, with: $1.1, options: .regularExpression) }
        func has(_ p: String) -> Bool { t.range(of: p, options: .regularExpression) != nil }
        var i = CoachIntent(.help)
        i.minutes = Self.minutes(t); i.days = Self.days(t); i.muscles = Self.muscles(t); i.kit = Self.kit(t)
        let named = exercises(in: t)
        i.exercise = named.first
        func done(_ k: CoachIntent.Kind, _ sure: Bool = true) -> (CoachIntent, Bool) { i.kind = k; return (i, sure) }

        let today = has(" (today|todays|tonight|this morning|now|rn) "), question = has(" (should|is|are|does|do|will|why|what|how|when|can|could|which|whats) ")
        let later = has(" (tomorrow|tmrw|tmr|tomoz|another day|later this week|next day|(on|to|for|until|till) (monday|tuesday|wednesday|thursday|friday|saturday|sunday|mon|tue|tues|wed|thu|thurs|fri|sat|sun)) ")
        let makes = has(" (give|make|create|build|generate|design|write|suggest|plan|need|want|get|do|put together|come up|looking for|got|have|show|recommend) ")
        let general = has(" (how (much|many|long|often)|is it (ok|okay|bad|good|better|worth|safe|fine)|does|do i need|difference|benefit|better than|vs|what is|whats|what are|should i be) ")
        let hurry = has(" (short (on|of) time|hurry|rush|rushed|no time|not (much|a lot of) time|less time|little time|running late|quick|quicker|quickly|shorter|shorten|speed (it|this) up|cut (it|this|todays?|today|my \\w+|the \\w+) (down|short)|condense|trim|tight on time|pressed for time|time crunch|squeeze|express|(got|have|need) to (leave|go|run|be|pick|get back)|leave early|leaving early|early|what (can|should|could) i (drop|cut|leave out|remove|skip)|bare minimum|essentials|most important|must do|priorit\\w*) ")
        let session = has(" (workout|workouts|session|circuit|routine|training|wod|exercises|something|day|sesh|pump|finisher) ")

        // Moving or leaving out today.
        if later, has(" (move|push|shift|postpone|reschedule|delay|bump|switch|swap|change|put|do|train|instead|save|leave|cant|cant|cannot|wont) "), !general, !has(" (what|which|should) "), named.isEmpty || has(" (move|postpone|reschedule|shift|bump) ") { return done(.move) }
        if has(" (postpone|reschedule) ") || has(" (move|shift|push|bump|delay) (it|this|that|today|todays|my|the|back|everything)( (workout|session|training|gym|one|day))?( (a|one|by|to|back|forward|until|till|along|over|out)|$| $)") || has(" (not|no|nah) (today|tonight),? (tomorrow|tmrw|tmr)|(do|train|go|workout) (it |this )?(tomorrow|tmrw|tmr) (instead)? "), !general, named.isEmpty { return done(.move) }
        if has(" (sit (this|it|today) (one )?out|(cant|couldnt|cannot|cba|not) (be )?(bothered|arsed|assed)|cba|(not|aint|isnt) happening (today|tonight)?|(im|am) (not|skipping|bailing|out)( going)? (today|tonight)|(drop|scrap|bin|ditch|forget|cancel|remove|delete|clear) (todays?|this|the) (workout|session|training)|(mark|log|count) (today|it|this) as (skipped|rest|a rest day|off|missed)|no (gym|workout|training|session) (for me )?(today|tonight)|(giving|give) (today|it) a miss|pass on (today|this)) "), !later { return done(.skip) }
        if has(" (skip|skipping|cancel|call off|bail on|bailing on) "), !has(" (weeks?|months?|if i|what happens|breakfast|warm|cardio|stretch\\w*|bad|okay|ok|days in a row) "), named.isEmpty { return done(.skip) }
        if has(" (not (training|working out|going to the gym|lifting|gonna train|going to train|going to make it|gonna make it)|cant (train|make it|work out|workout|go)|wont (train|make it)|no (training|gym|workout)|take (today|the day|a day|a rest day|today as a rest day)( off)?|taking (today|the day|a rest day)( off)?|(make|mark|set) (today|it) (as )?(a )?rest( day)?|day off|not feeling it|give me a rest day) "), !later, !has(" (should|when|how|gym near|no gym (at|equipment|access)) "), i.minutes == nil, !makes || has(" (today|off|rest day) ") { return done(.skip) }

        // A whole new week.
        let plan = has(" (plan|program|programme|split|schedule|(weekly|new|whole|entire|my|different) routine|week of training|training week|bro split|weekly (plan|routine|schedule|split)|ppl|push pull legs|upper lower) ")
        let changes = has(" (new|another|different|change|build|make|create|generate|give|want|need|redo|regenerate|rebuild|update|switch|adjust|start over|start again|design|write|rewrite|rebalance|redesign|set up|setup|bored|restart|fresh|get|put|rework|overhaul) ")
        if plan, changes, !has(" (should i|when should|how often should|is my|why|explain) "), !(today && !has(" (plan|program|programme|split) ")), !has(" todays (plan|routine) ") { return done(.plan) }
        if plan, i.days != nil, !question { return done(.plan) }
        if has(" (rewrite|redo|rebuild|change|rework) my (routine|routines|training|week|workouts) "), i.exercise == nil { return done(.plan) }
        if i.days != nil, !general, !has(" (is|enough|should|missed|ago|off|last) "), has(" (train|training|workout|work out|only|now|week|switch|go|lift|gym|want|make|can) ") { return done(.plan) }

        // One exercise for another.
        let away = has(" (swap|swop|replace|replacement|substitute|substitution|sub|alternative|alternatives|alternate|instead|something else|other (exercise|option)|different (exercise|one|movement|move)|another (exercise|one|option|movement)|change|switch|trade|hate|dont (like|want|have|enjoy|feel like)|do not (like|have)|cant (do|stand)|cannot do|taken|busy|in use|occupied|being used|someone (is|s) (on|using|hogging)|hogging|hogged|full|broken|out of order|no (free )?(bench|rack|barbell|cable|machine|squat rack)|sick of|bored of|bored with|tired of|other than|besides|get rid of|remove|similar to|equivalent) ")
        if away, !general || has(" (alternative|alternatives|instead|replace|substitute|swap|sub|replacement|similar to) ") {
            if named.count > 1, has(" (for|with|to|into|instead of|by|over) ") {
                // "swap A for B" names the old one first; "B instead of A" the new one.
                let reversed = has(" (instead of|over) ") && !has(" (swap|replace|switch|change|trade) ")
                i.exercise = named[reversed ? 1 : 0]; i.replacement = named[reversed ? 0 : 1]
            }
            if i.exercise != nil || has(" (swap|swop|replace|substitute|sub|alternative|alternatives|something else|exercise|machine|rack|bench|this one|this|it) ") { return done(.swap, i.exercise != nil || has(" (exercise|alternative|swap|replace|substitute) ")) }
        }

        // Why these numbers.
        let numbers = "(weights?|kg|kgs|kilos|lbs?|pounds|reps?|sets|heavy|heavier|light|lighter|numbers?|targets?|load|\\d+|percent|deload|increase\\w*|decrease\\w*|lower|higher|easier|harder|more|less|same)"
        if has(" (how come|what decided|what decides|who decided|who decides|how (do|does|did|are) (you|it|the app|barbell|these|this|the|my) (\\w+ )?(decide|decided|pick|picked|choose|chosen|calculate|calculated|set|come up with|know|work out)|where (do|does|did) (these|this|the|those|that|my) (\\w+ )?(come from|get)|whats (that|this|up with|with)( \\w+)?( about)?|what happened to|why (did|do|does|is|are|would|has|have|was|am|the|only|so|this|my|todays|no|not)?) (.* )?\(numbers) ") || has(" \(numbers) (.* )?(why|how come|whats that about|explain|says who|really|why (that|this|though|tho|so)) ") && i.minutes == nil || has(" (why|how come) \\d") || has(" where (do|does|did) (these|those|this|the|my) (numbers?|weights?|reps|targets?) ") {
            if !has(" (in general|usually|normally|sore|tired|stuck|plateau\\w*|protein|sleep|rest (for|between)|should i|better|muscle|good for|bad for) ") { return done(.target) }
        }
        if has(" why (is|am|are|do|does|did|has|have|you|only|the|so|this|not|would|was|isnt|didnt|dont|wont) .*(weights?|kg|kgs|kilos|lbs?|pounds|reps|heavier|lighter|more|less|same|target|suggest\\w*|up|down|number|numbers|sets|drop\\w*|lower|higher|increase\\w*|add\\w*|deload|go|light|heavy) ") || has(" (how much (weight )?(should|do) i (lift|use|do|put|squat|bench|press|deadlift|go|load|start)|what (weight|load)|how heavy should|how many (kg|kilos|pounds|lbs) (should|do)|where (does|do|did) .* (number|weight|target)|(explain|who chose) .*(weight|target|number|reps)|why \\d+) ") {
            if !has(" (in general|usually|normally|sore|tired) ") { return done(.target) }
        }

        if has(" (my (best|heaviest|max|highest|record|pr|1rm|one rep max|biggest|top)|(best|heaviest|max|highest|record|pr|1rm) (\\w+ ){0,2}(so far|ever|to date)|(have|did) i (ever )?(lift|lifted|bench|benched|squat|squatted|hit|done)|personal (best|record)) "), !general || has(" my ") { return done(.progress) }

        // How to do one.
        if has(" (how (do|to|should|would|can|does|d)( you| i| we| one)? ?(properly |correctly |even |actually )?(do|perform|use|set up|setup|grip|hold|execute|start|a|an|the|\\w+)|how to|show me|teach me|walk me through|explain|proper form|correct form|good form|form (for|on|check|tips|cues)|technique (for|on)|instructions?|tutorial|demo|demonstrate|technique|steps|form|proper|properly|correctly|never done|first time (doing|trying)|what is|whats|what does|what are|which muscles?|what muscles?|where should|cues|tips) "), i.exercise != nil, !has(" (difference|better|vs|or|often|many times|much|increase|improve|get better|stronger|long|many|rest|warm|up on|week|today|recover\\w*|ready) ") { return done(.explain) }

        // How it is going.
        if has("^ ?(my )?(progress|stats|results|prs?|streak|gains|report|recap|summary) ?(report|check|please|update|so far)? ?$") || has(" (hasnt|havent|not|isnt|stopped|barely|hardly|has|is|are|did|does|been) (\\w+ ){0,3}(moved|budged|changed|improved|gone up|going up|went up|increased|increasing|moving|progressing|progressed|improving|stalled|stalling|dropped|gone down|going down) "), !has(" (how do i|what (should|do) i do|why|protein|tips|break) ") { return done(.progress) }
        if has(" (how am i (doing|progressing|going|getting on)|how (is|are) (my|it|things|training|the)( \\w+){0,2} (going|progress|doing|looking|coming along|numbers|stats|lifts)|my (progress|stats|statistics|results|numbers|streak|records?|prs?|volume|history|gains|strength|best|1rm|log|trend)|progress (report|check|so far|update|this)|am i (getting|improving|progressing|stronger|stuck|making|on track|plateau\\w*|any stronger|lifting more)|(getting|got|gotten) (any )?stronger|have i (improved|got|gotten|made|been)|did i (improve|get|hit|beat|train|do)|how many (workouts|sessions|times|sets) (have|did) i|how (much|often) (have|did) i|(this|last|past) (week|month)( s)? (summary|recap|stats|progress|review)|(summary|recap|review|summarise|summarize|analy\\w+)( of)? (my|of|this|last|me)|(what is|whats) my (best|max|1rm|streak|heaviest|record|pr|progress)|show (me )?my|stalled|which lifts?|what have i (improved|done|achieved)|compared? to last|been slacking|weekly (summary|report|recap)|any (new )?(prs?|records?|progress)) "), !has(" (how (do|can) i|tips|what (should|do) i do|break) ") { return done(.progress) }

        // Asking for one session.
        let asks = makes && session || has(" (quick|short|fast|\\d+ ?(min|mins|minute|minutes)|little|home|hotel|hotel room|\\w+ (only|day)) (\\w+ )?(workout|session|circuit|finisher|sesh|pump|wod) ")
        let own = has(" (todays|todays|this|my|the|it|planned) (workout|session|training|routine|one|plan|shorter|down|quick|short|to|in|into|leg day|push day|pull day) ") || has(" (make|keep|cut|get|do|fit|squeeze|finish|shorten|trim|speed|condense) (it|this|today|everything|my|the) ")
        if hurry || i.minutes != nil, own, i.kit == nil, i.muscles.isEmpty || has(" (todays|my|this|the|todays) ") { return done(.shorten) }
        if asks, !general, !has(" (should i|whatshould|recovered|sore|ready) ") || !i.muscles.isEmpty && i.minutes != nil { return done(.workout, !i.muscles.isEmpty || i.minutes != nil || i.kit != nil || has(" (workout|session|circuit) ")) }
        if !i.muscles.isEmpty, has(" (something|anything|a thing|thing|stuff|blast|burner|destroy|smash|hit|quick one) "), !has(" (else|should i|instead|hurts?) ") { return done(.workout) }
        if !i.muscles.isEmpty, i.minutes != nil || i.kit != nil, !general, !question { return done(.workout) }
        if hurry && !general && !has(" (lose|gain|build|grow|results|weight loss|get (big|strong|fit|abs)) ") || i.minutes != nil && !general && !has(" (rest|between|sleep|cardio|run|running|walk|plank) ") { return done(.shorten) }

        // What to train, and whether.
        if has(" (recovered|recovery status|am i (ready|recovered|fresh|good to|ok to|okay to|too (sore|tired))|ready to (train|go|lift|squat)|should i (train|workout|work out|rest|go|lift|hit|take|still|be training|do)( \\w+){0,4} (today|now|tonight|again|gym|off|rest|sore|day)|should i rest|what (should|can|do|shall|could) i (train|work|do|hit|workout|work out)( on| out)?( today| next| now| tonight)?|whats (fresh|ready|next|on today|on for today|recovered)|which (muscles?|muscle groups?|body ?parts?)|what (muscles?|body ?part)|(legs?|arms?|chest|back|shoulders|body|quads|hammies|hamstrings|glutes|abs) (is|are|feel|feels|still) (\\w+ )?(dead|fried|destroyed|jelly|toast|cooked|fatigued|trashed|wrecked|smoked|done|shot|tired|recovered|fresh|ready|heavy)|(what is|whats) (today|todays|the plan|my workout|planned)( \\w+)*|train(ing)? (again )?today|(muscles?|everything) (need|needs|recover\\w*)|time to train|too soon) "), !has(" (protein|eat|how long|how many|warm) ") { return done(.recovery) }
        if has(" (everything|whole body|body|legs?|arms?|muscles) (\\w+ )?(aches?|aching|sore|hurts|dead|cooked|fried|wrecked|destroyed|toast|jelly) ") && !general || has(" rest day( today)? $") || has(" (rest|gym|train|lift|session|workout|off) or (rest|gym|train|lift|couch|not|off|skip|day off|session|recover) ") || has(" (feel|feeling|felt|im) (\\w+ )?(cooked|fried|wrecked|beat up|run down|fresh|recovered|dead|destroyed|smashed|knackered|shattered|battered) ") { return done(.recovery) }
        if today, has(" (sore|tired|exhausted|fatigued|drained|wiped) ") { return done(.recovery) }

        let hits = Knowledge.search(message)
        // One stray word in common is not a question the notes answer.
        if let top = hits.first?.score, top > 3.2 || general && top > 2.4 { return done(.knowledge, top > 5) }
        if has(" (progress|stats|results|stronger|streak) ") { return done(.progress, false) }
        if i.exercise != nil { return done(.explain, false) }
        if !i.muscles.isEmpty, !question { return done(.workout, false) }
        return done(.help, has(" (hi|hello|hey|help|thanks|thank|what can you do|yo) ") || t.count < 4)
    }

    private static let short: [(String, String)] = [(" (don|can|won|isn|hasn|didn|doesn|haven|shouldn|couldn|wouldn|aren) t ", " $1t "), (" (\\w+) s ", " $1s "), (" i m ", " im "), (" i ve ", " ive "), (" i ll ", " ill go "), (" u ", " you "), (" ur ", " your "), (" how 2 ", " how to "), (" thru ", " through "), (" (gotta|gta) ", " got to "), (" wanna ", " want to "), (" gonna ", " going to "), (" gimme ", " give me "), (" (pls|plz) ", " please "), (" bc ", " because "), (" (2day|tdy|tday) ", " today "), (" (2mrw|2moro|tmw|tomorow|tommorow|tommorrow|tomorro) ", " tomorrow "), (" (excercise|exersize|excersise|exercize) ", " exercise "), (" (w o|wo|workouts?) ", " workout "), (" w ", " with "), (" (programe|prog) ", " program "), (" (sched|scedule|shedule) ", " schedule ")]

    // MARK: Details

    private static let numbers = ["one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "ten": 10, "fifteen": 15, "twenty": 20, "twenty five": 25, "thirty": 30, "forty": 40, "forty five": 45, "fifty": 50, "sixty": 60, "ninety": 90]
    private static let numberWords = numbers.keys.sorted { $0.count > $1.count }.joined(separator: "|")
    private static func capture(_ t: String, _ pattern: String) -> String? {
        guard let r = try? NSRegularExpression(pattern: pattern), let m = r.firstMatch(in: t, range: NSRange(t.startIndex..., in: t)), m.numberOfRanges > 1, let g = Range(m.range(at: 1), in: t) else { return nil }
        return String(t[g])
    }
    private static func value(_ s: String?) -> Int? { s.flatMap { Int($0) ?? numbers[$0] } }
    static func minutes(_ t: String) -> Int? {
        if t.contains(" hour and a half ") || t.contains(" 90 min") { return 90 }
        if t.contains(" half an hour ") || t.contains(" half hour ") || t.contains(" half a hour ") { return 30 }
        if t.contains(" quarter of an hour ") { return 15 }
        if let v = value(capture(t, " (\\d{1,3}|\(numberWords)) ?(?:m|min|mins|minute|minutes|minuets|mintues|minits) ")), (5...180).contains(v) { return v }
        if let h = value(capture(t, " (\\d|one|two) ?(?:h|hr|hrs|hour|hours) ")), (1...3).contains(h) { return h * 60 }
        return t.range(of: " (an|1) hour ", options: .regularExpression) != nil && !t.contains(" hour a ") ? 60 : nil
    }
    static func days(_ t: String) -> Int? {
        let v = value(capture(t, " (\\d|\(numberWords)) ?(?:x|days?|times|sessions|workouts)(?: (?:a|per|each|every))? (?:week|wk|weekly|split|plan|program|programme|routine|schedule|bro|training|upper|full|push|ppl) "))
            ?? (t.range(of: " (upper|lower|split|plan|program|programme|routine|schedule|weekly|ppl|train|gym) ", options: .regularExpression) != nil ? value(capture(t, " (\\d|\(numberWords)) ?days? ")) : nil) ?? value(capture(t, " (?:only|just|train|do|to|have|go|got|plan (?:for|with)|program (?:for|with)) (\\d|\(numberWords)) (?:days|sessions) ")) ?? (t.contains(" twice a week ") ? 2 : t.contains(" once a week ") ? 1 : nil)
        return v.flatMap { (1...7).contains($0) ? min($0, 6) : nil }
    }
    private static let muscleWords: [(String, String)] = [("chest|pecs?|tits", "chest"), ("back|lats?|traps", "back"), ("shoulders?|delts?|boulders", "shoulders"), ("biceps?|bis|bi", "biceps"), ("triceps?|tris", "triceps"), ("arms?|guns", "arms"),
        ("legs?|quads?|hamstrings?|hammies|thighs?", "legs"), ("glutes?|butt|booty|bum|ass", "glutes"), ("core|abs?|abdominals|stomach|obliques", "core"), ("calves|calf", "calves"), ("upper body|upper", "upper"), ("lower body|lower", "lower"), ("full body|whole body|total body|fullbody", "full"), ("push", "push"), ("pull", "pull")]
    static func muscles(_ t: String) -> [String] {
        // "Lower back", "push ups", "back to", "leg press": the word is there, the muscle is not meant.
        let c = t.replacingOccurrences(of: " (come|coming|came|get|getting|go|going|cut|push|back|pull|chin|sit|warm|be|i m|im) (back|ups?|down) | back (to|in|from|at|after|off|and forth) | (my|the) back (hurts|pain) |push (it|this|today|my|the) | pull ?ups? | push ?ups? ", with: " ", options: .regularExpression)
        return muscleWords.filter { c.range(of: " (\($0.0)) ", options: .regularExpression) != nil }.map(\.1)
    }
    static func kit(_ t: String) -> [String]? {
        if t.range(of: " (no equipment|no weights|without (any )?(equipment|weights|gear|a gym)|no gym|bodyweight|body weight|no kit|(with|have|got|using) nothing|nothing but \\w+|no gear|hotel room|zero equipment|equipment free) ", options: .regularExpression) != nil, t.range(of: " (track|log|gain|lose|my body ?weight) ", options: .regularExpression) == nil { return [] }
        let words = [("dumbbells?|dumbells?|dumbell|dbs?", "dumbbell"), ("barbells?", "barbell"), ("(resistance )?bands?", "band"), ("kettlebells?|kettle ?bells?|kbs?", "kettlebell"), ("cables?", "cable"), ("machines?", "machine")]
        let found = words.filter { t.range(of: " (with|using|only|just|have|got|a|an|some|pair of|and|for|two|2|my|quick|short|only|minute|min|\\d+) (\\w+ )?(\($0.0)) | (\($0.0)) (only|workout|session|circuit|routine|legs?|arms?|chest|back|shoulder|shoulders|full|upper|lower|and) ", options: .regularExpression) != nil }.map(\.1)
        return found.isEmpty ? nil : found
    }

    // MARK: Exercise names

    private static let heads: Set<String> = ["squat", "deadlift", "row", "lunge", "plank", "burpee", "curl", "dip", "crunch", "shrug", "bench", "thrust", "rdl", "pulldown", "raise", "fly", "snatch", "clean", "press", "pull", "push", "pullup", "pushup", "chin", "sit", "extension", "kickback", "swing", "bridge", "pushdown", "pullover", "climber", "jack", "getup", "twist", "face", "jerk", "situp", "skullcrusher", "skull", "crusher", "hyperextension", "goodmorning", "march", "treadmill", "bike", "elliptical", "jump"]
    /// What people call the common lifts, in the title Hevy uses for them.
    static let nick: [String: String] = [
        "bench": "bench press (barbell)", "bench press": "bench press (barbell)", "squat": "squat (barbell)", "back squat": "squat (barbell)", "deadlift": "deadlift (barbell)", "rdl": "romanian deadlift (barbell)", "romanian deadlift": "romanian deadlift (barbell)",
        "overhead press": "overhead press (barbell)", "shoulder press": "shoulder press (dumbbell)", "military press": "overhead press (barbell)", "row": "bent over row (barbell)", "bent row": "bent over row (barbell)", "pull up": "pull up", "chin up": "chin up", "push up": "push up", "sit up": "3/4 sit-up",
        "dip": "triceps dip", "lunge": "lunge (dumbbell)", "curl": "bicep curl (dumbbell)", "bicep curl": "bicep curl (dumbbell)", "hammer curl": "hammer curl (dumbbell)", "lateral raise": "lateral raise (dumbbell)", "side raise": "lateral raise (dumbbell)", "leg press": "leg press (machine)", "lat pulldown": "lat pulldown (cable)", "pulldown": "lat pulldown (cable)",
        "leg extension": "leg extension (machine)", "leg curl": "lying leg curl (machine)", "hamstring curl": "lying leg curl (machine)", "hip thrust": "glute bridge (barbell)", "calf raise": "standing calf raise (machine)", "incline bench": "incline bench press (barbell)", "plank": "plank", "crunch": "crunch", "burpee": "burpee", "goblet squat": "goblet squat", "fly": "chest fly (dumbbell)", "chest fly": "chest fly (dumbbell)",
        "chest press": "chest press (machine)", "shrug": "shrug (dumbbell)", "face pull": "face pull", "tricep pushdown": "triceps pushdown", "pushdown": "triceps pushdown", "split squat": "bulgarian split squat (dumbbell)", "bulgarian split squat": "bulgarian split squat (dumbbell)", "front squat": "front squat", "glute bridge": "low glute bridge on floor", "skullcrusher": "skullcrusher (dumbbell)", "cable row": "seated cable row - v grip (cable)", "seated row": "seated cable row - v grip (cable)", "mountain climber": "mountain climber", "kettlebell swing": "kettlebell swing", "hanging leg raise": "hanging leg raise", "leg raise": "lying leg raise",
    ]
    private static let vocabulary: Set<String> = Set(ExerciseLibrary.builtIn.flatMap { ImportNames.words($0.n) })
    private static let spelling = ["deadlifts": "deadlift", "dead lift": "deadlift", "dead lifts": "deadlift", "squats": "squat", "rows": "row", "lunges": "lunge", "planks": "plank", "burpees": "burpee", "pullups": "pull up", "pullup": "pull up", "pushups": "push up", "pushup": "push up", "chinups": "chin up", "chinup": "chin up", "situps": "sit up", "situp": "sit up", "rdls": "romanian deadlift", "rdl": "romanian deadlift", "ohp": "overhead press", "benching": "bench press", "squatting": "squat", "deadlifting": "deadlift", "flys": "fly", "flyes": "fly", "crunches": "crunch", "thrusts": "thrust", "extensions": "extension", "pulldowns": "pulldown", "skullcrushers": "skullcrusher", "skull crushers": "skullcrusher", "skull crusher": "skullcrusher", "shrugs": "shrug", "swings": "swing", "bridges": "bridge", "biceps curl": "bicep curl", "pec dec": "pec deck", "bulgarians": "bulgarian split squat", "side raises": "lateral raise", "lat raise": "lateral raise", "lat raises": "lateral raise", "lat pull down": "lat pulldown", "lat pull downs": "lat pulldown", "push downs": "pushdown", "pushdowns": "pushdown", "push down": "pushdown", "climbers": "climber", "benchpress": "bench press", "deadlfit": "deadlift", "deadlit": "deadlift", "sqaut": "squat", "sqauts": "squat", "calve raise": "calf raise", "calve raises": "calf raise", "good mornings": "good morning"]

    /// Exercises a sentence names, in order. Longest name first at each place, so "leg press" is not a press.
    func exercises(in plain: String) -> [String] {
        var t = plain
        for (from, to) in Self.spelling.sorted(by: { $0.key.count > $1.key.count }) { t = t.replacingOccurrences(of: " \(from) ", with: " \(to) ") }
        // "for the press" keeps its article out; "a" and "the" never belong to a name.
        let w = t.split(separator: " ").map(String.init).filter { !["a", "the", "my", "an"].contains($0) }.map { s in
            Self.vocabulary.contains(s) ? s : s.hasSuffix("s") && Self.vocabulary.contains(String(s.dropLast())) ? String(s.dropLast()) : s
        }
        let own = near.compactMap { id in library[id].map { (id, Set(ImportNames.words($0.n))) } }
        var out: [String] = [], i = 0
        while i < w.count {
            var step = 1
            for n in stride(from: min(6, w.count - i), through: 1, by: -1) {
                let part = Array(w[i..<(i + n)]), phrase = part.joined(separator: " "), words = ImportNames.words(phrase)
                guard part.contains(where: Self.heads.contains), !words.isEmpty, words.allSatisfy({ Self.vocabulary.contains($0) }) || Self.nick[phrase] != nil else { continue }
                if n == 1, ["pull", "push", "press", "raise", "extension", "chin", "sit", "face", "skull", "jump", "march", "twist", "jack", "bridge", "clean", "swing"].contains(part[0]) { continue }
                if n > 1, Self.nick[phrase] == nil, let edge = part.last, ["up", "on", "one", "to", "with", "in", "over", "and"].contains(edge) && !["pull up", "push up", "chin up", "sit up"].contains(part.suffix(2).joined(separator: " ")) { continue }
                let set = Set(words)
                let mine = own.filter { set.isSubset(of: $0.1) }.min { $0.1.count < $1.1.count }?.0
                if let id = mine ?? Self.nick[phrase].flatMap({ ImportNames.hevy($0) ?? ImportNames.match($0) }) ?? ImportNames.hevy(phrase) ?? ImportNames.match(phrase) ?? (n > 1 ? loose(set) : nil) { if !out.contains(id) { out.append(id) }; step = n; break }
            }
            i += step
        }
        return out
    }
    private func loose(_ words: Set<String>) -> String? {
        ExerciseLibrary.builtIn.lazy.map { ($0.id, Set(ImportNames.words($0.n))) }.filter { words.isSubset(of: $0.1) && $0.1.count - words.count <= 2 }
            .min { (PlanPool.ids.contains($0.0) ? 0 : 1, $0.1.count, $0.0) < (PlanPool.ids.contains($1.0) ? 0 : 1, $1.1.count, $1.0) }?.0
    }
}
