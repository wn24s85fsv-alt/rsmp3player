import Foundation

/// The games screen (games, coins, levels, pet, shop …) was removed in 9.0.
/// This deletes everything it had saved on the device, once, before anything else loads.
/// It never talks to the sync database, so the Quest app keeps its own save.
enum GamesRemoval {
    private static let doneKey = "gamesRemoved.1"

    private static let files = ["economy.json", "quests.json", "empire.json", "finance.json", "duel.json",
                                "selfbets.json", "plinko-background.jpg", "plinko-balls.png", "plinko-pins.png"]

    private static let keys = ["doner.save", "pet.state", "fortune.today", "economy.freshStart.1", "safetyNet",
                               "gift.donerDrop.1", "games.titleColor", "guess.playlists", "pusher.pile",
                               "pour.perfects", "flappy.best", "double.best", "snake.best", "stack.best",
                               "rush.best", "slicer.best", "roller.best", "memory.best", "hoops.best",
                               "sauce.best", "juggle.best", "maze.best", "spinner.best", "drop.best",
                               "invaders.best", "catch.best", "2048.best", "jumper.best"]

    private static let prefixes = ["plinko.look.", "sync."]

    static func runOnce() {
        let defaults = UserDefaults.standard
        guard !defaults.bool(forKey: doneKey) else { return }
        let fm = FileManager.default
        let dir = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]

        // the intro style lived in the coin save; keep the one that was picked
        if let data = try? Data(contentsOf: dir.appendingPathComponent("economy.json")),
           let save = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let equipped = save["equipped"] as? [String: String],
           let intro = equipped["intro"].flatMap(IntroStyle.init(rawValue:)) {
            defaults.set(intro.rawValue, forKey: IntroStyle.key)
        }

        var clean = true
        for name in files {
            let url = dir.appendingPathComponent(name)
            guard fm.fileExists(atPath: url.path) else { continue }
            do { try fm.removeItem(at: url) } catch { clean = false }
        }
        for key in keys { defaults.removeObject(forKey: key) }
        for key in defaults.dictionaryRepresentation().keys where prefixes.contains(where: { key.hasPrefix($0) }) {
            defaults.removeObject(forKey: key)
        }
        // if a file couldn't be deleted, try again on the next start
        if clean { defaults.set(true, forKey: doneKey) }
    }
}
