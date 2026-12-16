package com.rsmp3.player.economy

import java.security.SecureRandom

/** Shared random source for every game (iOS: `secureRandom`). */
val secureRandom = SecureRandom()

/** The v7.7 price rise: everything you buy costs 15 % more. */
object Prices {
    const val FACTOR = 1.15
    fun up(n: Int): Int = Math.round(n * FACTOR).toInt()
    fun up(n: Long): Long = Math.round(n * FACTOR)
}

/**
 * House luck for every gambling game: wins pay 5 % more (in [Economy.payout]) and every win
 * is about 10 % more likely. A chance p becomes min(p × 1.1, 1 − (1 − p) / 1.1).
 * New gambling games must use [win], [retry] or [rescue].
 */
object Luck {
    const val PAY_BOOST = 1.05
    const val WIN_BOOST = 1.10

    fun chance(p: Double): Double {
        if (p <= 0) return 0.0
        if (p >= 1) return 1.0
        return minOf(p * WIN_BOOST, 1 - (1 - p) / WIN_BOOST)
    }

    /** A win with the boosted chance. */
    fun win(p: Double): Boolean = secureRandom.nextDouble() < chance(p)

    /** After a losing round: true when the round should be rolled once more. */
    fun retry(p: Double): Boolean {
        if (p <= 0 || p >= 1) return false
        val r = minOf(1.0, (chance(p) - p) / (p * (1 - p)))
        return secureRandom.nextDouble() < r
    }

    /** After a losing round: true when luck turns it into a win. */
    fun rescue(p: Double): Boolean {
        if (p <= 0 || p >= 1) return false
        val q = (chance(p) - p) / (1 - p)
        return secureRandom.nextDouble() < q
    }
}

/** How much skill games pay (v8.1). */
object GamePay {
    const val BIG = 25_000
    const val BOOST = 70
}
