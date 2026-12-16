package com.rsmp3.player.economy

enum class ShopCategory(val label: String, val emoji: String) {
    PET("Pet", "🍗"), OUTFITS("Outfits", "🎩"), SKINS("Skins", "🎨"), THEMES("Themes", "🌈"),
    BOSS("Boss gear", "⚔️"), BOOSTS("Boosts", "🚀"), SECRET("Black market", "🕶️")
}

/** Equip slots. [key] is the iOS raw value, used as the key in `Saved.equipped`. */
enum class EquipSlot(val key: String) {
    PET_HEAD("petHead"), PET_FACE("petFace"), PET_ROOM("petRoom"), SNAKE_HEAD("snakeHead"),
    SNAKE_FOOD("snakeFood"), FLAPPY("flappy"), CLICKER("clicker"), WEAPON("weapon"), ARMOR("armor"), INTRO("intro")
}

sealed interface ItemKind {
    /** Stacks, used up. */
    data object Consumable : ItemKind
    /** Bought once. */
    data object Permanent : ItemKind
    /** Bought once, can be worn / selected. */
    data class Equip(val slot: EquipSlot) : ItemKind
}

data class ShopItem(
    val id: String,
    val name: String,
    val emoji: String,
    /** Catalogue price before the v7.7 price rise. */
    val basePrice: Int,
    val category: ShopCategory,
    val desc: String,
    val kind: ItemKind,
    val minLevel: Int = 1,
    /** Glass colour themes. */
    val hex: String? = null,
) {
    /** What it costs now (+15 %). */
    val price: Int get() = Prices.up(basePrice)
    val isConsumable: Boolean get() = kind == ItemKind.Consumable
    val slot: EquipSlot? get() = (kind as? ItemKind.Equip)?.slot
}

/** What eating something does to the fox. */
data class FoodEffect(
    val hunger: Double = 0.0, val fun_: Double = 0.0, val energy: Double = 0.0,
    val hygiene: Double = 0.0, val health: Double = 0.0,
)

object Shop {
    val items: List<ShopItem> = buildList {
        // Pet food & care
        listOf(
            arrayOf("food.doner", "Döner", "🥙", 15, "Hunger +35, fun +5. His favourite."),
            arrayOf("food.apple", "Apple", "🍎", 6, "Hunger +12, health +5."),
            arrayOf("food.carrot", "Carrot", "🥕", 6, "Hunger +12, health +6."),
            arrayOf("food.grapes", "Grapes", "🍇", 9, "Hunger +15, fun +3."),
            arrayOf("food.pizza", "Pizza", "🍕", 22, "Hunger +40, fun +8, health −3."),
            arrayOf("food.burger", "Burger", "🍔", 25, "Hunger +45, fun +6, health −4."),
            arrayOf("food.chicken", "Chicken", "🍗", 30, "Hunger +50, energy +5."),
            arrayOf("food.sushi", "Sushi", "🍣", 45, "Hunger +40, health +10, fun +5."),
            arrayOf("food.cake", "Cake", "🍰", 35, "Fun +25, hunger +20, health −3."),
            arrayOf("food.choc", "Chocolate", "🍫", 12, "Fun +15, hunger +6."),
            arrayOf("food.icecream", "Ice cream", "🍦", 16, "Fun +20, hunger +8."),
            arrayOf("food.ayran", "Ayran", "🥛", 8, "Hunger +6, energy +8, health +3."),
            arrayOf("food.coffee", "Coffee", "☕", 20, "Energy +35, fun +2."),
            arrayOf("food.medicine", "Medicine", "💊", 60, "Health +50. Cures being sick."),
            arrayOf("food.vitamins", "Vitamins", "🧃", 25, "Health +15, energy +10."),
        ).forEach { f ->
            add(ShopItem(f[0] as String, f[1] as String, f[2] as String, f[3] as Int, ShopCategory.PET, f[4] as String, ItemKind.Consumable))
        }
        add(ShopItem("toy.ball", "Tennis ball", "🎾", 120, ShopCategory.PET, "Petting your fox gives twice the fun.", ItemKind.Permanent))
        add(ShopItem("toy.bed", "Fluffy bed", "🛏️", 400, ShopCategory.PET, "Your fox recharges energy twice as fast while sleeping.", ItemKind.Permanent, minLevel = 4))
        add(ShopItem("toy.bath", "Bubble bath", "🫧", 250, ShopCategory.PET, "Washing cleans twice as fast.", ItemKind.Permanent, minLevel = 3))

        // Rooms
        listOf(
            Row("room.sunset", "Sunset room", "🌅", 300, 2), Row("room.forest", "Forest room", "🌲", 450, 4),
            Row("room.night", "Night sky room", "🌌", 700, 6), Row("room.beach", "Beach room", "🏖️", 900, 8),
            Row("room.imbiss", "Imbiss room", "🏪", 1500, 12), Row("room.gold", "Golden palace", "🏰", 5000, 20),
        ).forEach { add(it.item(ShopCategory.PET, "New wallpaper for your fox's home.", ItemKind.Equip(EquipSlot.PET_ROOM))) }

        // Outfits
        listOf(
            Row("hat.bow", "Bow", "🎀", 100, 1), Row("hat.cap", "Cap", "🧢", 150, 1), Row("hat.top", "Top hat", "🎩", 300, 3),
            Row("hat.grad", "Graduation cap", "🎓", 400, 5), Row("hat.helmet", "Army helmet", "🪖", 350, 4),
            Row("hat.headphones", "Headphones", "🎧", 500, 6), Row("hat.flower", "Flower", "🌸", 120, 2),
            Row("hat.party", "Party hat", "🥳", 250, 3), Row("hat.crown", "Crown", "👑", 2500, 15),
            Row("hat.halo", "Halo", "😇", 6000, 25),
        ).forEach { add(it.item(ShopCategory.OUTFITS, "Something for your fox's head.", ItemKind.Equip(EquipSlot.PET_HEAD))) }
        listOf(
            Row("face.glasses", "Glasses", "👓", 120, 1), Row("face.sun", "Sunglasses", "🕶️", 250, 2),
            Row("face.goggles", "Goggles", "🥽", 200, 3), Row("face.monocle", "Monocle", "🧐", 900, 10),
            Row("face.mask", "Mask", "😷", 80, 1),
        ).forEach { add(it.item(ShopCategory.OUTFITS, "Something for your fox's face.", ItemKind.Equip(EquipSlot.PET_FACE))) }

        // Game skins
        listOf(
            Row("snake.head.wheel", "Manual wheelchair", "🧑‍🦽", 200, 2), Row("snake.head.motor", "Motor wheelchair", "🧑‍🦼", 350, 3),
            Row("snake.head.fox", "Fox", "🦊", 500, 5), Row("snake.head.snake", "Actual snake", "🐍", 300, 2),
            Row("snake.head.rocket", "Rocket", "🚀", 800, 8), Row("snake.head.ufo", "UFO", "🛸", 1500, 12),
        ).forEach { add(it.item(ShopCategory.SKINS, "Snake head.", ItemKind.Equip(EquipSlot.SNAKE_HEAD))) }
        listOf(
            Row("snake.food.pizza", "Pizza", "🍕", 150, 1), Row("snake.food.burrito", "Burrito", "🌯", 150, 1),
            Row("snake.food.burger", "Burger", "🍔", 200, 2), Row("snake.food.taco", "Taco", "🌮", 200, 2),
            Row("snake.food.donut", "Donut", "🍩", 250, 3),
            // drawn as the ♿ coin in the game, never as an emoji coin
            Row("snake.food.coin", "♿ coin", "♿", 1000, 10),
        ).forEach { add(it.item(ShopCategory.SKINS, "What the snake eats.", ItemKind.Equip(EquipSlot.SNAKE_FOOD))) }
        listOf(
            Row("flappy.fox", "Fox", "🦊", 400, 3), Row("flappy.bird", "Bird", "🐦", 200, 1),
            Row("flappy.heli", "Helicopter", "🚁", 600, 5), Row("flappy.ufo", "UFO", "🛸", 1200, 10),
            Row("flappy.dragon", "Dragon", "🐉", 3000, 18),
        ).forEach { add(it.item(ShopCategory.SKINS, "Who flies in Flappy.", ItemKind.Equip(EquipSlot.FLAPPY))) }

        // Themes: exclusive glass colours + intro styles
        listOf(
            arrayOf("Gold rush", "D4AF37", "👑", 400, 2), arrayOf("Toxic", "39FF14", "☢️", 500, 3),
            arrayOf("Blood moon", "8A0303", "🩸", 500, 3), arrayOf("Galaxy", "4B0082", "🌌", 700, 5),
            arrayOf("Rose gold", "B76E79", "🌹", 600, 4), arrayOf("Sakura", "FFB7C5", "🌸", 600, 4),
            arrayOf("Deep ocean", "003B5C", "🌊", 800, 6), arrayOf("Neon pink", "FF10F0", "💖", 900, 7),
            arrayOf("Sunset", "FF5E3A", "🌅", 900, 7), arrayOf("Emerald", "046307", "💚", 1200, 9),
            arrayOf("Ice queen", "A5F2F3", "🧊", 1500, 11), arrayOf("Döner brown", "8B5A2B", "🥙", 2000, 14),
            arrayOf("Royal purple", "7851A9", "👑", 3500, 20), arrayOf("Pure light", "FFFDE7", "✨", 8000, 30),
        ).forEach { t ->
            add(ShopItem("tint.${t[1]}", t[0] as String, t[2] as String, t[3] as Int, ShopCategory.THEMES,
                "Exclusive Liquid Glass colour. Shows up in Settings › Themes.", ItemKind.Permanent,
                minLevel = t[4] as Int, hex = t[1] as String))
        }
        listOf(
            Row("intro.rounded", "Rounded intro", "🔵", 300, 2), Row("intro.mono", "Typewriter intro", "⌨️", 400, 3),
            Row("intro.bold", "Bold intro", "🅱️", 400, 3), Row("intro.gold", "Golden intro", "🏆", 1500, 10),
            Row("intro.rainbow", "Rainbow intro", "🌈", 3000, 16),
        ).forEach { add(it.item(ShopCategory.THEMES, "New look for the \"welcome back.\" intro.", ItemKind.Equip(EquipSlot.INTRO))) }

        // Boss gear
        listOf(
            Row("weapon.sauce", "Sauce cannon", "🧴", 800, 5, "Hits 60 % harder."),
            Row("weapon.chili", "Chili spreader", "🌶️", 2000, 7, "Shoots three at once."),
            Row("weapon.ayran", "Ayran laser", "🥛", 5000, 10, "Super fast, goes through everything."),
            Row("weapon.knife", "Knife storm", "🔪", 12000, 15, "Five knives at once, hits hard."),
        ).forEach { add(it.item(ShopCategory.BOSS, it.desc, ItemKind.Equip(EquipSlot.WEAPON))) }
        listOf(
            Row("armor.shield", "Pita shield", "🛡️", 1000, 5, "+1 heart."),
            Row("armor.helmet", "Onion-proof helmet", "⛑️", 2500, 8, "+2 hearts."),
            Row("armor.vest", "Garlic-proof vest", "🦺", 6000, 12, "+3 hearts."),
        ).forEach { add(it.item(ShopCategory.BOSS, it.desc, ItemKind.Equip(EquipSlot.ARMOR))) }
        add(ShopItem("boss.potion", "Health potion", "🧪", 150, ShopCategory.BOSS, "Heals 2 hearts during a boss fight.", ItemKind.Consumable, minLevel = 5))
        add(ShopItem("boss.bomb", "Garlic bomb", "💣", 300, ShopCategory.BOSS, "Clears every bullet and hits the boss hard.", ItemKind.Consumable, minLevel = 5))
        add(ShopItem("boss.slow", "Slow-mo", "⏱️", 250, ShopCategory.BOSS, "Everything slows down for 6 seconds.", ItemKind.Consumable, minLevel = 5))

        // Boosts
        add(ShopItem("boost.xp", "XP potion", "🧬", 500, ShopCategory.BOOSTS, "Double XP for 30 minutes.", ItemKind.Consumable, minLevel = 3))
        add(ShopItem("boost.coins", "Coin magnet", "🧲", 600, ShopCategory.BOOSTS, "Double coins from listening for 1 hour.", ItemKind.Consumable, minLevel = 3))
        add(ShopItem("boost.lucky", "Lucky clover", "🍀", 1500, ShopCategory.BOOSTS, "Your next 10 gambling wins pay 10 % more.", ItemKind.Consumable, minLevel = 6))
    }

    private val extra = mutableListOf<ShopItem>()

    /**
     * Other features add their own items here (e.g. the black market from SecretShop.swift,
     * which also sells "boost.golden", "boost.megaxp" and "boost.safety"). Call once at start-up.
     */
    fun register(more: List<ShopItem>) {
        extra.removeAll { e -> more.any { it.id == e.id } }
        extra += more
    }

    /** Everything that can be owned: the shop plus registered extras. */
    val everything: List<ShopItem> get() = items + extra

    fun item(id: String): ShopItem? = everything.firstOrNull { it.id == id }

    val foodEffects: Map<String, FoodEffect> = mapOf(
        "food.doner" to FoodEffect(hunger = 35.0, fun_ = 5.0), "food.apple" to FoodEffect(hunger = 12.0, health = 5.0),
        "food.carrot" to FoodEffect(hunger = 12.0, health = 6.0), "food.grapes" to FoodEffect(hunger = 15.0, fun_ = 3.0),
        "food.pizza" to FoodEffect(hunger = 40.0, fun_ = 8.0, health = -3.0), "food.burger" to FoodEffect(hunger = 45.0, fun_ = 6.0, health = -4.0),
        "food.chicken" to FoodEffect(hunger = 50.0, energy = 5.0), "food.sushi" to FoodEffect(hunger = 40.0, fun_ = 5.0, health = 10.0),
        "food.cake" to FoodEffect(hunger = 20.0, fun_ = 25.0, health = -3.0), "food.choc" to FoodEffect(hunger = 6.0, fun_ = 15.0),
        "food.icecream" to FoodEffect(hunger = 8.0, fun_ = 20.0), "food.ayran" to FoodEffect(hunger = 6.0, energy = 8.0, health = 3.0),
        "food.coffee" to FoodEffect(fun_ = 2.0, energy = 35.0), "food.medicine" to FoodEffect(health = 50.0),
        "food.vitamins" to FoodEffect(energy = 10.0, health = 15.0),
        "food.golden" to FoodEffect(40.0, 40.0, 40.0, 40.0, 40.0),
        "food.phoenix" to FoodEffect(energy = 100.0, health = 100.0),
    )

    private class Row(val id: String, val name: String, val emoji: String, val price: Int, val level: Int, val desc: String = "") {
        fun item(cat: ShopCategory, desc: String, kind: ItemKind) =
            ShopItem(id, name, emoji, price, cat, desc, kind, minLevel = level)
    }
}
