import Foundation

/// The order a story of each kind is easiest to tell in. Each part says what to show and asks one question.
public enum StoryShapes {
    public struct Beat: Sendable, Equatable {
        public var name: String, see: String, ask: String
        /// 3 is always in, 1 only when there is room.
        public var weight: Int
        init(_ name: String, _ see: String, _ ask: String, _ weight: Int = 2) { self.name = name; self.see = see; self.ask = ask; self.weight = weight }
    }

    public static func beats(for kind: Idea.Kind) -> [Beat] {
        switch kind {
        case .person: [
            Beat("Meet them", "Their face, or their hands at work", "Who is this, in one sentence?", 3),
            Beat("Where it happens", "The place from outside", "Where do you picture them?", 3),
            Beat("Early days", "An old photo", "How did it all begin?"),
            Beat("An ordinary day", "Something they do every day", "What does a normal day look like for them?", 3),
            Beat("The small things", "Something they always have with them", "What do they always say or do?"),
            Beat("At work", "Close up on what they make or fix", "What are they better at than anyone?"),
            Beat("A hard time", "An empty chair, a closed door, a quiet room", "When was it difficult?", 1),
            Beat("Together", "You two, or the family", "What do you do together?"),
            Beat("What they taught you", "Something they gave you", "What did you learn from them?", 3),
            Beat("Now", "How they look today", "What are they doing these days?", 1),
            Beat("Thank you", "The best photo you have of them", "What would you like to tell them?", 3),
        ]
        case .child: [
            Beat("The very beginning", "The first photo you have", "How did it feel to meet them?", 3),
            Beat("So small", "Hands, feet, a sleeping face", "What do you remember from the first days?"),
            Beat("The first time", "A first step, a first tooth, a first day", "Which first will you never forget?", 3),
            Beat("Favorite things", "A toy, a blanket, a book", "What did they never let go of?"),
            Beat("With you", "You two, or the family", "What do you do together?"),
            Beat("Making you laugh", "Their funniest face", "What did they do that made you laugh?", 3),
            Beat("Look at them now", "A photo from this week", "What are they like now?", 3),
            Beat("One day", "The photo you'd show them when they're grown", "What would you like them to know when they're older?", 3),
        ]
        case .explain: [
            Beat("The question", "The thing itself, as people know it", "What are we about to find out?", 3),
            Beat("What people think", "A face that doesn't know", "What do most people believe?"),
            Beat("The short answer", "The clearest picture you have", "What is the answer, in one sentence?", 3),
            Beat("How it works", "A close look at the main part", "What happens first?", 3),
            Beat("And then", "The next part, up close", "What does that lead to?"),
            Beat("An example", "Something from everyday life", "Where can people see this for themselves?", 3),
            Beat("The surprising part", "Something unexpected", "What did you find most surprising?"),
            Beat("Remember this", "The first picture again", "What should people remember?", 3),
        ]
        case .memory: [
            Beat("Today", "Where you are now", "Where are you now, and what brings it back?", 3),
            Beat("A small reminder", "A message, a photo, an old thing", "What made you think of it?"),
            Beat("How it started", "The first photo you have", "How did you all meet?", 3),
            Beat("Every day", "The place you always went", "What did you do every day without thinking about it?"),
            Beat("The group", "Everyone together", "Who was there?", 3),
            Beat("That one time", "The photo everyone still talks about", "Which story do you always tell?", 3),
            Beat("Something funny", "Someone laughing", "What still makes you laugh?"),
            Beat("The last day", "The last photo from then", "How did it end?"),
            Beat("The years between", "A window, a road, a train", "What has happened since?", 1),
            Beat("What you miss", "Someone's face up close", "What do you miss most?"),
            Beat("Again", "All of you now, or a new plan", "What would you like to happen next?", 3),
        ]
        case .trip: [
            Beat("Setting off", "Bags, the car, the train", "Where were you going, and why?", 3),
            Beat("On the way", "The road or the view from the window", "What was the trip like?"),
            Beat("First look", "The first thing you saw", "What did you notice first?", 3),
            Beat("The place", "A wide view", "How would you describe it to a friend?", 3),
            Beat("Food", "What you ate", "What was the best thing you ate?", 1),
            Beat("People", "Someone you met, or your group", "Who was with you?"),
            Beat("Getting lost", "A sign, a map, a street", "What didn't go to plan?", 1),
            Beat("The best hour", "Your favorite photo", "Which hour would you live again?", 3),
            Beat("Small details", "Hands, shoes, a ticket", "What small thing do you remember?"),
            Beat("Evening", "The sky, lights, the view at dusk", "How did the days end?"),
            Beat("Heading home", "The last look back", "What did you take home with you?", 3),
        ]
        case .day: [
            Beat("Before it starts", "Getting ready", "What was everyone waiting for?", 3),
            Beat("The place", "The room or the street before people arrive", "Where was it?"),
            Beat("Arriving", "The first people through the door", "Who came?"),
            Beat("The first smile", "A face up close", "Who was the happiest, and why?"),
            Beat("The big moment", "The photo everyone took", "What was the moment everyone will remember?", 3),
            Beat("Up close", "Hands, food, flowers, lights", "Which small thing did you love?", 1),
            Beat("Laughing", "People laughing", "What made everyone laugh?"),
            Beat("All together", "The whole group", "Who is in this picture?", 3),
            Beat("Later on", "The end of the evening", "How did it end?"),
            Beat("One last look", "The photo you'd frame", "What would you like to say to them?", 3),
        ]
        case .story: [
            Beat("Once", "Where the story takes place", "Who is this about, and where are they?", 3),
            Beat("Every day", "What they normally do", "What does a normal day look like for them?"),
            Beat("The wish", "Their face up close", "What do they want more than anything?", 3),
            Beat("Until one day", "The moment everything changes", "What happens?", 3),
            Beat("Setting out", "Them, leaving", "What do they decide to do?"),
            Beat("Trouble", "Something in the way", "What goes wrong?"),
            Beat("Help", "Someone new", "Who helps them?", 1),
            Beat("The hardest part", "The darkest picture in the film", "What do they have to face?", 3),
            Beat("The turn", "One small brave thing", "What do they do that they couldn't before?"),
            Beat("After", "The same place as the beginning, changed", "What is different now?", 3),
            Beat("The end", "The last thing we see", "What is the last line?"),
        ]
        case .thing: [
            Beat("The problem", "How it is without it", "What annoys people before they have this?", 3),
            Beat("Here it is", "The thing itself, on its own", "What is it called, and what is it?", 3),
            Beat("In the hand", "Someone using it", "What is it like to use?"),
            Beat("Up close", "The best detail", "Which detail are you proudest of?"),
            Beat("How it's made", "Making it", "Who makes it, and how?", 1),
            Beat("What changes", "A happy person using it", "What is better afterwards?", 3),
            Beat("From someone who has it", "A real customer", "What do people tell you about it?", 1),
            Beat("Where to get it", "The name, large and clear", "Where can people find it?", 3),
        ]
        case .howTo: [
            Beat("What you'll get", "The finished result", "What will people be able to do at the end?", 3),
            Beat("What you need", "Everything laid out", "What do you need before you start?", 3),
            Beat("Step one", "Hands doing the first step", "What is the first thing to do?", 3),
            Beat("Step two", "Hands doing the next step", "And then?", 3),
            Beat("Step three", "Hands doing the next step", "What comes after that?"),
            Beat("Watch out", "The part that goes wrong", "Where do people make a mistake?"),
            Beat("Step four", "Hands doing the next step", "What is left to do?", 1),
            Beat("The trick", "The detail that matters", "What do you know that others don't?", 1),
            Beat("Done", "The result again, up close", "How do you know it worked?", 3),
        ]
        case .message: [
            Beat("The question", "One person, alone", "What is hard right now?", 3),
            Beat("It's not just you", "Other people going through it", "Who else feels this way?"),
            Beat("What people say", "A crowd, a street", "What do people usually say about it?", 1),
            Beat("What's true", "Something simple and still", "What do you believe instead?", 3),
            Beat("An example", "Someone doing it", "When have you seen this work?", 3),
            Beat("One small step", "A hand, a door, a first step", "What could someone do today?", 3),
            Beat("Keep going", "Someone moving forward", "What do you say to yourself on a bad day?"),
            Beat("The line to remember", "A wide, open view", "If they remember one line, which one?", 3),
        ]
        case .pet: [
            Beat("Meet them", "Their best photo", "What's their name, and how did they get it?", 3),
            Beat("The first day", "The first photo you have", "How did they come to you?", 3),
            Beat("Morning", "Waking up", "What do they do first thing?"),
            Beat("The favorite thing", "The toy, the spot, the walk", "What do they love most?", 3),
            Beat("Up to no good", "The evidence", "What's the worst thing they've done?"),
            Beat("Outside", "Running, digging, watching birds", "What are they like outside?"),
            Beat("Asleep", "Asleep somewhere silly", "Where do they sleep?", 1),
            Beat("With you", "The two of you", "What would you miss?", 3),
        ]
        case .general: [
            Beat("The first look", "The one picture that says it best", "What should people see first?", 3),
            Beat("Where we are", "The place, from further back", "Where does this happen?"),
            Beat("Who it's about", "A face, or the thing itself", "Who or what is this about?", 3),
            Beat("Up close", "A small detail", "Which detail would people miss?"),
            Beat("What happens", "Something happening", "What happens here?", 3),
            Beat("Why it matters", "The picture you like most", "Why does it matter to you?", 3),
            Beat("A surprise", "Something people don't expect", "What would surprise people?", 1),
            Beat("What changed", "Before, or after", "What is different now?"),
            Beat("The people", "Everyone involved", "Who else is part of it?", 1),
            Beat("The last look", "The picture to end on", "What should people think about when it's over?", 3),
        ]
        }
    }
}

/// Ideas for someone who doesn't know where to begin.
public struct Starter: Identifiable, Sendable, Equatable {
    public var id: String { name }
    public var name: String, line: String, length: Double, shape: Shape
}
public enum Starters {
    public static let all: [Starter] = [
        Starter(name: "Someone you love", line: "A film about my grandmother and what she taught me", length: 60, shape: .wide),
        Starter(name: "A trip", line: "A film about our weekend in the mountains", length: 45, shape: .tall),
        Starter(name: "Old friends", line: "A film about my college friends and the summer we graduated", length: 90, shape: .wide),
        Starter(name: "A big day", line: "A film about my sister's wedding day", length: 60, shape: .wide),
        Starter(name: "Your pet", line: "A film about my dog and his favorite spot", length: 30, shape: .tall),
        Starter(name: "Something you make", line: "A short film about the candles I make and sell", length: 30, shape: .square),
        Starter(name: "How it's done", line: "How to make my mother's rasam, step by step", length: 60, shape: .tall),
        Starter(name: "A bedtime story", line: "The story of a little fox who is afraid of the dark", length: 90, shape: .wide),
        Starter(name: "A few honest words", line: "A message for anyone who feels stuck right now", length: 45, shape: .tall),
    ]
}
