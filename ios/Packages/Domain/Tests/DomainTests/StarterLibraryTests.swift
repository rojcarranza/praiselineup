import StarterSongs
import XCTest

@testable import ChordDiagrams
@testable import ChordKit
@testable import Domain
@testable import PracticeAudio

/// Intent (PLS-347, the captain's words "Approve all songs that we can use for free"): the approved starter songs of PLS-341's list
/// are bundled with chords, in the free version only, with the credit line the Creative Commons songs require; the four songs on
/// hold and the 32 that are not free stay out. PLS-724 (the scout's task 5, PLS-708) adds the four openly licensed modern songs: one under CC BY 4.0 and
/// three that their writers put in the public domain.
final class StarterLibraryTests: XCTestCase {
    /// The 85 free everywhere, the 7 free in one version without a hold, the 13 CC BY 3.0 songs of PLS-341's approved list, and PLS-724's four
    /// (Here I Am under CC BY 4.0; Christ Is Our Cornerstone, Where You Lead and I Place My Trust in God, public domain by their writers).
    private let approved: [String] = [
        "mighty-fortress", "all-hail", "praise-to-the-lord", "now-thank", "immortal",
        "o-worship", "our-help", "crown-him", "almighty-king", "fairest",
        "thousand-tongues", "rejoice", "love-divine", "doxology", "holy-god",
        "beauty-earth", "joyful", "fathers-world", "church-foundation", "dear-lord",
        "blessed-assurance", "to-god-glory", "what-a-friend", "nothing-but-blood", "need-thee",
        "tis-so-sweet", "trust-obey", "count-blessings", "surrender-all", "leaning",
        "power-blood", "promises", "get-to-heaven", "just-as-i-am", "softly-tenderly",
        "in-the-garden", "solid-rock", "stand-amazed", "since-jesus-came", "washed-blood",
        "grace-greater", "roll-called", "love-lifted", "when-i-survey", "rock-of-ages",
        "man-of-sorrows", "sacred-head", "christ-risen", "christ-arose", "abide",
        "nearer", "my-jesus", "take-my-life", "jesus-loves-me", "guide-me",
        "deep-love", "lover-soul", "lords-shepherd", "wondrous-love", "long-expected",
        "simple-gifts", "love-wilt-not", "faith-looks-up", "fountain", "marching-zion",
        "joy-world", "silent-night", "come-faithful", "hark-herald", "angels-heard",
        "first-noel", "what-child", "holy-night", "away-manger", "o-come-emmanuel",
        "bleak-midwinter", "three-kings", "midnight-clear", "god-rest", "good-christian",
        "angels-realms", "swing-low", "were-you-there", "old-time-religion", "go-down-moses",
        "jesus-paid", "little-town", "keep-singing", "michael-row", "go-tell",
        "circle", "whole-world", "pilato-home", "pilato-more", "pilato-yours",
        "pilato-risen", "pilato-let-sing", "pilato-praise", "pilato-gracious", "pilato-sing-to-you",
        "pilato-restore", "pilato-shepherd", "pilato-precious", "pilato-tongues", "pilato-feet",
        "hopkins-here-i-am", "cornerstone-pilato", "where-you-lead", "place-my-trust",
    ]
    /// Batch 1 of PLS-708's list of free songs (status A in 12 or more hymnals, both sources agreeing): all 290 of its songs. Five of the last
    /// seven (PLS-755) take their words from an older printing than the list's page, which prints newer words.
    private let batch1: [String] = [
        "come-ye-thankful-people-come", "jesus-shall-reign", "all-glory-laud-and-honor", "all-creatures-of-our-god-and-king",
        "breathe-on-me-breath-of-god", "glorious-things-of-thee-are-spoken", "how-firm-a-foundation", "all-people-that-on-earth-do-dwell",
        "jesus-calls-us", "praise-my-soul-the-king-of-heaven", "while-shepherds-watched-their-flocks", "eternal-father-strong-to-save",
        "i-heard-the-voice-of-jesus-say", "in-christ-there-is-no-east-or-west", "as-with-gladness-men-of-old",
        "break-thou-the-bread-of-life", "o-jesus-i-have-promised", "when-morning-gilds-the-skies", "at-the-name-of-jesus",
        "in-the-cross-of-christ-i-glory", "beneath-the-cross-of-jesus", "blest-be-the-tie-that-binds",
        "how-sweet-the-name-of-jesus-sounds", "jesus-the-very-thought-of-thee", "stand-up-stand-up-for-jesus", "the-strife-is-oer",
        "at-the-cross", "once-in-royal-davids-city", "sing-praise-to-god-who-reigns-above", "spirit-of-god-descend-upon-my-heart",
        "ye-servants-of-god", "all-things-bright-and-beautiful", "alleluia-sing-to-jesus", "i-love-to-tell-the-story",
        "i-sing-the-mighty-power-of-god", "let-all-mortal-flesh-keep-silence", "lo-he-comes-with-clouds-descending",
        "savior-like-a-shepherd-lead-us", "christ-is-made-the-sure-foundation", "of-the-fathers-love-begotten",
        "theres-a-wideness-in-gods-mercy", "god-be-with-you-till-we-meet-again", "hail-to-the-lords-anointed", "onward-christian-soldiers",
        "and-can-it-be-that-i-should-gain", "god-moves-in-a-mysterious-way", "infant-holy-infant-lowly", "rejoice-ye-pure-in-heart",
        "the-god-of-abraham-praise", "the-king-of-love-my-shepherd-is", "all-praise-to-thee-my-god-this-night",
        "christ-whose-glory-fills-the-skies", "he-leadeth-me", "jesus-christ-is-risen-today", "lead-on-o-king-eternal",
        "ride-on-ride-on-in-majesty", "the-day-of-resurrection", "we-gather-together", "have-thine-own-way-lord",
        "jesus-thou-joy-of-loving-hearts", "lord-speak-to-me", "praise-the-lord-ye-heavens-adore-him", "the-head-that-once-was-crowned",
        "the-day-thou-gavest-lord-is-ended", "god-of-our-fathers", "jesus-keep-me-near-the-cross", "lo-how-a-rose-eer-blooming",
        "my-song-is-love-unknown", "praise-him-praise-him", "come-christians-join-to-sing", "faith-of-our-fathers",
        "go-to-dark-gethsemane", "i-am-thine-o-lord", "jesus-priceless-treasure", "more-love-to-thee-o-christ",
        "o-master-let-me-walk-with-thee", "o-perfect-love", "stand-up-and-bless-the-lord", "there-is-a-balm-in-gilead",
        "hail-the-day-that-sees-him-rise", "i-know-whom-i-have-believed", "o-how-i-love-jesus",
        "o-love-how-deep-how-broad-how-high", "o-word-of-god-incarnate", "on-jordans-bank-the-baptists-cry", "ah-holy-jesus",
        "here-o-my-lord-i-see-thee-face-to-face", "i-love-thy-kingdom-lord", "savior-again-to-thy-dear-name-we-raise",
        "soldiers-of-christ-arise", "all-good-gifts-around-us", "all-the-way-my-savior-leads-me", "come-ye-sinners-poor-and-needy",
        "come-ye-faithful-raise-the-strain", "lord-dismiss-us-with-your-blessing", "o-sons-and-daughters-let-us-sing",
        "o-for-a-closer-walk-with-god", "open-my-eyes-that-i-may-see", "sweet-hour-of-prayer", "thou-didst-leave-thy-throne",
        "take-up-your-cross-the-savior-said", "am-i-a-soldier-of-the-cross", "brightest-and-best-of-the-sons-of-the-morning",
        "hosanna-loud-hosanna", "i-will-sing-of-my-redeemer", "jesus-saves", "o-zion-haste", "we-give-thee-but-thine-own",
        "break-forth-o-beauteous-heavenly-light", "hark-the-glad-sound-the-saviour-comes", "like-a-river-glorious",
        "may-the-mind-of-christ-my-savior", "wonderful-words-of-life", "alleluia-alleluia", "come-ye-disconsolate", "fight-the-good-fight",
        "from-all-that-dwell-below-the-skies", "i-will-sing-the-wondrous-story", "jesus-is-all-the-world-to-me", "lord-jesus-think-on-me",
        "near-to-the-heart-of-god", "o-happy-day", "pass-me-not-o-gentle-savior", "revive-us-again", "shall-we-gather-at-the-river",
        "take-time-to-be-holy", "the-lord-bless-you-and-keep-you", "a-charge-to-keep-i-have", "bread-of-the-world-in-mercy-broken",
        "day-by-day", "forth-in-thy-name-o-lord-i-go", "god-will-take-care-of-you", "i-know-that-my-redeemer-lives",
        "let-us-with-a-gladsome-mind", "lift-up-your-heads-ye-mighty-gates", "lord-i-want-to-be-a-christian",
        "my-faith-has-found-a-resting-place", "take-the-name-of-jesus-with-you", "hear-our-prayer-o-lord",
        "must-jesus-bear-the-cross-alone", "sun-of-my-soul", "there-is-a-green-hill-far-away", "where-cross-the-crowded-ways-of-life",
        "down-at-the-cross", "hail-thou-once-despised-jesus", "he-hideth-my-soul", "i-must-tell-jesus",
        "look-ye-saints-the-sight-is-glorious", "more-about-jesus", "our-great-savior", "this-is-the-day-the-lord-has-made",
        "awake-my-soul-and-with-the-sun", "blessed-jesus-at-your-word", "come-holy-ghost-our-souls-inspire",
        "creator-of-the-stars-of-night", "ill-praise-my-maker-while-ive-breath", "in-heavenly-love-abiding", "jerusalem-the-golden",
        "jesus-i-come", "love-came-down-at-christmas", "o-worship-the-lord-in-the-beauty-of-holiness", "only-trust-him",
        "songs-of-thankfulness-and-praise", "sweet-by-and-by", "where-he-leads-me", "at-the-lambs-high-feast-we-sing", "higher-ground",
        "holy-spirit-truth-divine", "i-am-his-and-he-is-mine", "no-not-one", "o-breath-of-life",
        "o-praise-ye-the-lord-praise-him-in-the-height", "peace-perfect-peace", "rescue-the-perishing",
        "there-shall-be-showers-of-blessing", "thou-art-the-way-by-thee-alone", "weve-a-story-to-tell-to-the-nations",
        "when-all-thy-mercies-o-my-god", "a-child-of-the-king", "close-to-thee", "come-let-us-join-our-cheerful-songs",
        "forty-days-and-forty-nights", "from-heaven-above-to-earth-i-come", "jesus-savior-pilot-me", "jesus-thy-blood-and-righteousness",
        "now-the-day-is-over", "o-sing-a-song-of-bethlehem", "redeemed", "rise-up-o-men-of-god", "thou-whose-almighty-word",
        "according-to-thy-gracious-word", "christ-for-the-world-we-sing", "fill-thou-my-life-o-lord-my-god",
        "give-to-our-god-immortal-praise", "he-keeps-me-singing", "his-eye-is-on-the-sparrow", "i-am-trusting-thee-lord-jesus",
        "jesus-is-calling", "jesus-i-my-cross-have-taken", "join-all-the-glorious-names", "lord-who-throughout-these-forty-days",
        "my-god-how-wonderful-thou-art", "o-for-a-heart-to-praise-my-god", "see-amid-the-winters-snow", "tell-me-the-story-of-jesus",
        "the-lily-of-the-valley", "christ-jesus-lay-in-deaths-strong-bands", "god-be-in-my-head", "holy-spirit-light-divine",
        "i-gave-my-life-for-thee", "i-lay-my-sins-on-jesus", "jesus-loves-the-little-children", "lord-enthroned-in-heavenly-splendour",
        "make-me-a-captive-lord", "something-for-thee", "tell-me-the-old-old-story", "the-spacious-firmament-on-high",
        "as-pants-the-hart-for-cooling-streams", "christ-is-our-cornerstone", "christians-awake-salute-the-happy-morn",
        "come-holy-spirit-dove-divine", "deck-thyself-my-soul-with-gladness", "face-to-face",
        "father-we-praise-thee-now-the-night-is-over", "gentle-mary-laid-her-child", "god-himself-is-with-us", "he-who-would-valiant-be",
        "ive-found-a-friend", "immortal-love-forever-full", "lord-im-coming-home", "o-that-will-be-glory",
        "prayer-is-the-souls-sincere-desire", "rejoice-rejoice-believers", "sunshine-in-my-soul", "the-race-that-long-in-darkness-pined",
        "thine-arm-o-lord-in-days-of-old", "thy-hand-o-god-has-guided", "trusting-jesus", "wake-awake-for-night-is-flying",
        "whiter-than-snow", "who-is-he-in-yonder-stall", "ye-watchers-and-ye-holy-ones", "yield-not-to-temptation",
        "a-shelter-in-the-time-of-storm", "all-my-heart-this-night-rejoices", "arise-my-soul-arise", "ask-ye-what-great-thing-i-know",
        "christ-we-do-all-adore-thee", "come-holy-spirit-heavenly-dove", "does-jesus-care", "footsteps-of-jesus",
        "gracious-spirit-holy-ghost", "hark-the-voice-of-jesus-calling", "hiding-in-thee", "holy-bible-book-divine", "jesus-loves-even-me",
        "let-the-whole-creation-cry", "o-gladsome-light", "o-thou-who-camest-from-above", "praise-the-savior", "send-the-light",
        "tell-me-the-stories-of-jesus", "we-have-an-anchor", "who-is-on-the-lords-side", "ye-holy-angels-bright",
        "tis-good-lord-to-be-here", "a-hymn-of-glory-let-us-sing", "faith-is-the-victory", "give-to-the-winds-your-fears",
        "i-greet-thee-who-my-sure-redeemer-art", "ill-live-for-him", "jesus-i-am-resting-resting", "king-of-glory-king-of-peace",
        "new-every-morning-is-the-love", "o-christ-our-hope-our-hearts-desire", "once-to-every-man-and-nation", "praise-ye-the-triune-god",
        "praise-to-the-holiest-in-the-height", "savior-of-the-nations-come", "sometimes-a-light-surprises", "steal-away-to-jesus",
        "through-all-the-changing-scenes-of-life", "when-i-can-read-my-title-clear",
        "glory-be-to-the-father", "brethren-we-have-met-to-worship", "built-on-the-rock", "if-thou-but-suffer-god-to-guide-thee",
        "that-eastertide-with-joy-was-bright", "this-joyful-eastertide", "i-bind-unto-myself-today",
    ]
    /// PLS-726 (task 7 of PLS-708): ten of the 26 popular songs the scout left unsettled pass both tests on a printing the crewmate read. Six
    /// spirituals (Let Us Break Bread 1925, Standin' in the Need of Prayer 1907, Give Me Jesus 1872, Rise Up, Shepherd, and Follow 1909, My Lord,
    /// What a Morning 1901), Lift Every Voice and Sing (1900), We Walk by Faith (Alford 1844, Reinagle's tune), O Splendor of God's Glory Bright
    /// (Benson's 1910 translation, as the page prints it beside the composite text), How Great Our Joy (Baker) and The Angel Gabriel from Heaven Came (1922).
    private let settled: [String] = [
        "let-us-break-bread-together-on-our-knees", "not-my-brother-nor-my-sister-but-its-me", "in-the-morning-when-i-rise-in-the-morn",
        "theres-a-star-in-the-east-on-christmas", "youll-hear-the-trumpet-sound", "lift-every-voice-and-sing", "we-walk-by-faith-and-not-by-sight",
        "o-splendor-of-gods-glory-bright-from-lig", "while-by-my-sheep-i-watched-at-night", "the-angel-gabriel-from-heaven-came",
    ]
    /// Batch 3 of PLS-708's list of free songs (status A in 2 to 4 hymnals, both sources agreeing): 389 of its 392 songs. Three stay out: a
    /// carol whose first printing is not shown on its page and two hymns of 28 and 32 stanzas, too long for a chart.
    private let batch3: [String] = [
        "tis-finished-the-messiah-dies", "a-brighter-dawn-is-breaking", "all-depends-on-our-possessing", "all-things-praise-thee",
        "art-thou-weary", "as-now-the-suns-declining-rays", "behold-the-amazing-gift-of-love", "behold-the-mountain-of-the-lord",
        "blest-be-the-everlasting-god", "chief-of-sinners-though-i-be", "come-to-calvarys-holy-mountain", "come-unto-me-ye-weary",
        "did-you-think-to-pray", "disposer-supreme-and-judge-of-the-earth", "father-i-know-that-all-my-life",
        "from-the-eastern-mountains", "from-thee-all-skill-and-science-flow", "give-me-thy-heart",
        "give-me-the-faith-which-can-remove", "god-loved-the-world-so-that-he-gave", "good-king-wenceslas",
        "gracious-savior-gentle-shepherd", "hold-the-fort", "holy-spirit-hear-us", "how-beauteous-are-their-feet",
        "how-brightly-gleams-the-morning-star", "i-am-coming-to-the-cross", "i-saw-the-cross-of-jesus",
        "i-vow-to-thee-my-country", "im-but-a-stranger-here", "in-his-temple-now-behold-him", "in-sweet-communion-lord-with-thee",
        "jerusalem-my-happy-home", "jesu-son-of-mary", "jesus-name-of-wondrous-love", "jesus-refuge-of-the-weary",
        "jesus-and-shall-it-ever-be", "let-all-the-people-praise-thee", "let-our-choir-new-anthems-raise",
        "lights-glittering-morn-bedecks-the-sky", "lord-you-love-the-cheerful-giver", "lord-it-belongs-not-to-my-care",
        "lord-with-glowing-heart-id-praise-thee", "my-anchor-holds", "my-sins-my-sins-my-savior", "my-soul-there-is-a-country",
        "nailed-to-the-cross", "no-not-despairingly", "o-bride-of-christ-rejoice", "o-come-my-soul-sing-praise-to-god",
        "o-god-to-us-show-mercy", "o-love-divine-how-sweet-thou-art", "o-savior-precious-savior", "o-trinity-of-blessed-light",
        "o-for-a-faith-that-will-not-shrink", "o-my-saviour-lifted", "oh-why-not-tonight", "pentecostal-power",
        "pour-out-thy-spirit-from-on-high", "praise-the-savior-now-and-ever", "praise-o-praise-our-god-and-king", "psalm-124",
        "rise-my-soul-to-watch-and-pray", "round-me-falls-the-night", "savior-breathe-an-evening-blessing", "seeking-the-lost",
        "shout-for-the-blessed-jesus-reigns", "sing-hallelujah-praise-the-lord", "sing-to-the-lord-sing-his-praise",
        "stars-of-the-morning-so-gloriously-bright", "still-still-with-thee", "sweet-peace-the-gift-of-gods-love",
        "sweet-will-of-god", "the-church-in-the-wildwood", "the-ends-of-all-the-earth-shall-hear",
        "the-god-of-love-my-shepherd-is", "the-last-mile-of-the-way", "the-lord-my-pasture-shall-prepare",
        "the-nail-scarred-hand", "singing-i-go", "thou-hidden-love-of-god", "thy-works-not-mine-o-christ",
        "tis-the-blessed-hour-of-prayer", "to-the-work", "we-have-not-known-thee-as-we-ought", "we-pray-thee-heavenly-father",
        "we-sing-the-glorious-conquest", "what-star-is-this-with-beams-so-bright", "whateer-my-god-ordains-is-right",
        "when-this-passing-world-is-done", "where-shall-i-be", "who-is-this-so-weak-and-helpless", "ye-must-be-born-again",
        "till-he-come", "all-mankind-fell-in-adams-fall", "all-things-are-thine", "all-ye-who-seek-for-sure-relief",
        "alleluia-song-of-gladness", "author-of-faith-eternal-word", "awake-my-heart-with-gladness",
        "awake-our-souls-away-our-fears", "blow-ye-the-trumpet-blow", "children-of-jerusalem", "children-of-the-heavnly-king",
        "christ-is-risen-hallelujah", "christ-above-all-glory-seated", "christ-from-whom-all-blessings-flow",
        "come-to-the-savior-now", "come-follow-me-the-savior-spake", "come-o-come-thou-quickening-spirit",
        "come-thou-redeemer-of-the-earth", "commit-thou-all-thy-ways", "dear-christians-one-and-all-rejoice",
        "dearest-jesu-we-are-here", "faith-of-our-mothers", "faithful-shepherd-feed-me", "father-most-holy-merciful-and-loving",
        "father-again-in-jesus-name-we-meet", "father-whose-everlasting-love", "give-me-the-bible",
        "gods-word-is-our-great-heritage", "god-my-king-thy-might-confessing", "hail-to-the-brightness-of-zions-glad-morning",
        "hallelujah-for-the-cross", "hark-the-sound-of-holy-voices", "his-yoke-is-easy", "hosanna-to-the-living-lord",
        "the-kings-business", "i-bring-my-sins-to-thee", "i-see-a-crimson-stream", "i-want-a-principle-within",
        "i-love-to-hear-the-story", "i-waited-for-the-lord-my-god", "ill-be-a-friend-to-jesus", "in-memory-of-the-saviors-love",
        "jesus-christ-my-sure-defense", "jesus-i-will-ponder-now", "jesus-master-whose-i-am", "let-others-see-jesus-in-you",
        "let-us-love-and-sing-and-wonder", "let-the-earth-now-praise-the-lord", "lo-god-is-here-let-us-adore",
        "lord-of-glory-you-have-bought-us", "lord-of-light", "lord-of-our-highest-love", "lord-of-the-worlds-above",
        "lord-thee-i-love-with-all-my-heart", "lord-in-the-strength-of-grace", "meet-me-there", "more-like-the-master",
        "my-dear-redeemer-and-my-lord", "my-times-are-in-thy-hand", "my-spirit-longs-for-thee", "o-come-and-mourn-with-me-awhile",
        "o-god-great-father-lord-and-king", "o-god-we-praise-thee", "o-jesus-thou-art-standing", "o-jesus-we-adore-thee",
        "o-lord-of-life-whereer-they-be", "o-perfect-life-of-love", "o-happy-band-of-pilgrims", "oh-blest-the-house",
        "on-my-heart-imprint-your-image", "on-our-way-rejoicing", "on-what-has-now-been-sown", "on-this-day-the-first-of-days",
        "once-he-came-in-blessing", "once-only-once-and-once-for-all", "only-a-sinner", "only-begotten-word-of-god-eternal",
        "open-the-wells-of-salvation", "palms-of-glory-raiment-bright", "pray-that-jerusalem-may-have", "ready",
        "round-the-lord-in-glory-seated", "savior-when-in-dust-to-you", "sing-to-the-lord-a-joyful-song", "sing-we-the-king",
        "softly-now-the-light-of-day", "spirit-holy", "strong-righteous-man-of-galilee", "summer-suns-are-glowing",
        "the-church-of-god-a-kingdom-is", "the-law-of-god-is-good-and-wise", "the-lord-is-risen-indeed",
        "the-rock-that-is-higher-than-i", "the-eternal-gifts-of-christ-the-king", "the-great-forerunner-of-the-morn",
        "the-gate-ajar-for-me", "theres-a-great-day-coming", "let-him-in", "thou-hallowed-chosen-morn-of-praise",
        "though-troubles-assail-us", "thy-word-have-i-hid-in-my-heart", "thy-way-not-mine-o-lord", "to-thee-our-god-we-fly",
        "today-your-mercy-calls-us", "tread-softly", "victim-divine-thy-grace-we-claim", "o-dearest-jesus",
        "when-christs-appearing-was-made-known", "where-he-leads-ill-follow", "where-high-the-heavenly-temple-stands",
        "wherefore-o-father-we-thy-humble-servants", "who-trusts-in-god-a-strong-abode", "why-do-you-wait",
        "a-few-more-years-shall-roll", "abide-with-me-tis-eventide", "again-the-lord-of-light-and-life",
        "all-glory-be-to-god-on-high", "all-glory-be-to-thee-most-high", "all-i-need", "all-praise-to-thee-eternal-lord",
        "alleluia-jesus-lives", "amidst-us-our-beloved-stands", "arise-o-god-and-shine", "asleep-in-jesus", "ave-maris-stella",
        "awake-and-sing-the-song", "awake-my-tongue-thy-tribute-bring", "because-you-have-said-do-this-for-my-sake",
        "behold-a-stranger-at-the-door", "beloved-let-us-love", "beulah-land", "beyond-this-land-of-parting",
        "beyond-the-sunsets-radiant-glow", "blessed-are-the-sons-of-god", "blessed-lord-in-thee-is-refuge",
        "blessed-feasts-of-blessed-martyrs", "blest-be-the-dear-uniting-love", "bring-your-vessels-not-a-few",
        "can-a-little-child-like-me", "cast-thy-burden-on-the-lord", "chosen-seed-and-zions-children",
        "christ-of-all-my-hopes-the-ground", "christian-dost-thou-see-them", "come-let-us-sing-the-song-of-songs",
        "come-sinners-to-the-gospel-feast", "come-let-us-join-our-friends-above", "come-let-us-use-the-grace-divine",
        "courage-brother-do-not-stumble", "a-glorious-church", "drawn-to-the-cross", "exalt-the-lord-his-praise-proclaim",
        "fair-waved-the-golden-corn", "father-and-friend-thy-light", "father-whatever-of-earthly-bliss",
        "for-christ-and-the-church", "for-thy-mercy-and-thy-grace", "forward-through-the-ages", "fountain-of-never-ceasing-grace",
        "from-greenlands-icy-mountains", "giver-of-the-perfect-gift", "glory-glory-hallelujah", "go-forward-christian-soldier",
        "god-is-the-fountain-whence", "god-of-our-strength", "god-in-the-gospel-of-his-son", "gracious-spirit-dove-divine",
        "great-god-how-infinite-art-thou", "great-king-of-nations-hear-our-prayer", "hail-o-source-of-every-blessing",
        "hark-the-gentle-voice", "have-you-not-known-have-you-not-heard", "he-died-for-me", "he-is-arisen-glorious-word",
        "he-sat-to-watch-oer-customs-paid", "he-wants-not-friends-that-hath-thy-love", "hear-my-pleading-lord",
        "hide-me-o-my-savior", "holy-father-cheer-our-way", "i-hear-the-words-of-love", "i-know-not-how-that-bethlehems-babe",
        "i-look-not-back", "i-believe-we-shall-win", "i-owe-the-lord-a-morning-song", "if-death-my-friend-and-me-divide",
        "in-the-desert-of-sorrow-and-sin", "in-the-morning-of-joy", "in-thy-holy-place-we-bow", "is-it-for-me",
        "is-my-name-written-there", "it-passeth-knowledge", "jesu-lord-of-life-and-glory", "jesu-our-hope-our-hearts-desire",
        "jesus-invites-his-saints", "jesus-is-coming-again", "jesus-is-mine", "jesus-thy-name-i-love", "joy-by-and-by",
        "where-the-gates-swing-outward-never", "lead-us-o-father-in-the-paths-of-peace", "let-us-ever-walk-with-jesus",
        "let-the-song-go-round-the-earth", "lift-our-glad-voices", "light-of-light-enlighten-me", "live-for-jesus",
        "lord-of-the-sabbath-hear-us-pray", "lord-my-weak-thought-in-vain-would-climb", "lord-send-a-revival",
        "lord-we-come-before-thee-now", "lord-who-the-night-you-were-betrayed", "love-consecrates-the-humblest-act",
        "love-for-all", "loyalty-to-christ", "may-we-your-precepts-lord-fulfill", "more-holiness-give-me",
        "my-father-for-another-night", "nearer-the-cross", "none-other-lamb-none-other-name",
        "nor-silver-nor-gold-hath-obtained-my-redemption", "sometime-well-understand", "now-all-the-woods-are-sleeping",
        "now-sing-we-now-rejoice", "now-unto-jehovah-ye-sons-of-the-mighty", "now-god-be-with-us",
        "o-christ-our-king-creator-lord", "none-but-christ", "o-father-all-creating", "o-god-what-offering-shall-i-give",
        "o-god-whom-neither-time-nor-space", "o-holy-ghost-thy-people-bless", "o-lamb-of-god-all-holy",
        "o-light-that-knew-no-dawn", "o-living-bread-from-heaven", "o-lord-who-through-this-holy-week",
        "o-thou-that-hearst-when-sinners-cry", "o-for-a-heart-whiter-than-snow", "o-quickly-come-dread-judge-of-all",
        "o-teach-me-what-it-meaneth", "on-zions-glorious-summit", "one-things-needful", "our-day-of-joy-is-here-again",
        "our-father-god-who-art-in-heaven", "out-of-the-depths-i-cry-to-you", "praise-our-great-and-gracious-lord",
        "rejoice-today-with-one-accord", "renew-me-o-eternal-light", "rise-to-arms-with-prayer-employ-you",
        "savior-blessed-savior", "savior-while-my-heart-is-tender", "see-how-great-a-flame-aspires",
        "send-out-the-gospel-let-it-sound", "send-o-lord-your-holy-spirit", "servant-of-god-well-done", "shine-thou-upon-us-lord",
        "sing-on", "sing-to-the-great-jehovahs-praise", "soldiers-of-christ-in-truth-arrayed", "souls-of-men-why-will-ye-scatter",
        "sowing-the-seed-of-the-kingdom", "spirit-of-faith-come-down", "strong-son-of-god-immortal-love", "sweeter-than-all",
        "the-death-of-jesus-christ-our-lord", "the-gloryland-way", "the-gospel-shows-the-fathers-grace",
        "the-lord-in-zion-reigneth", "the-old-account-settled-long-ago", "the-star-proclaims-the-king-is-here",
        "the-whole-bright-world-rejoices-now", "then-awake-then-awake", "the-sure-foundation", "there-is-a-happy-land",
        "theres-a-fountain-free", "the-pearly-white-city", "thy-ceaseless-unexhausted-love", "where-the-soul-never-dies",
        "unto-thy-temple-lord-we-come", "upon-the-cross-extended", "watch-ye-saints", "we-bless-the-name-of-christ-the-lord",
        "we-saw-thee-not", "we-would-see-jesus", "we-limit-not-the-truth-of-god", "what-shall-we-offer-our-good-lord",
        "when-his-salvation-bringing", "when-jesus-left-his-fathers-throne", "where-shall-my-wondering-soul-begin",
        "come-sinner-come", "why-not-now", "who-at-the-door-is-standing", "he-loved-me-so", "will-there-be-any-stars-in-my-crown",
        "with-songs-and-honors", "the-new-song", "within-the-fathers-house", "your-word-is-like-a-garden-lord",
        "zion-stands-by-hills-surrounded",
    ]
    /// Batch 2 of PLS-708's list (status A in 5 to 11 hymnals, both sources agreeing): all 292 of its songs. PLS-986 added the last 77, whose
    /// Cyber Hymnal page prints another tune than the one the list names, a modern rewording, or a writer the list lacks.
    private let batch2: [String] = [
        "tis-midnight-and-on-olives-brow", "angel-voices-ever-singing", "glory-be-to-jesus-who-in-bitter-pain",
        "god-the-omnipotent-king-who-ordainest", "i-love-thee-i-love-thee-i-love-thee-my",
        "i-sought-the-lord-and-afterward-i-knew", "it-is-good-to-sing-thy-praises",
        "jesus-stand-among-us-in-thy-risen-power", "jesus-thy-boundless-love-to-me",
        "lead-us-heavenly-father-lead-us-oer", "lead-kindly-light-amid-the-encircling-gl",
        "nearer-still-nearer-close-to-thy-heart", "not-what-these-hands-have-done",
        "nothing-between-my-soul-and-my-savior", "o-day-of-rest-and-gladness", "praise-the-lord-who-reigns-above-and",
        "i-have-a-song-i-love-to-sing-since-i-hav", "songs-of-praise-the-angels-sang",
        "when-the-storms-of-life-are-raging-stand", "teach-me-thy-way-o-lord-teach-me-thy-way",
        "i-must-needs-go-home-by-the-way-of-the-c", "under-his-wings-i-am-safely-abiding",
        "blest-are-the-pure-in-heart-for-they-sha", "cross-of-jesus-cross-of-sorrow",
        "father-of-heaven-whose-love-profound", "take-the-world-but-give-me-jesus-all-its",
        "give-of-your-best-to-the-master-give-of", "gracious-spirit-dwell-with-me",
        "walking-in-sunlight-all-of-my-journey", "i-have-a-savior-hes-pleading-in-glory",
        "i-am-resolved-no-longer-to-linger", "i-hear-thy-welcome-voice", "i-heard-the-bells-on-christmas-day",
        "judge-eternal-throned-in-splendor", "lord-thy-word-abideth", "majestic-sweetness-sits-enthroned",
        "o-thou-in-whose-presence-my-soul-takes-d", "o-what-their-joy-and-their-glory-must-be",
        "master-the-tempest-is-raging", "praise-him-praise-him-all-ye-little-chil", "the-great-physician-now-is-near",
        "thee-we-adore-o-hidden-savior-thee", "jesus-is-coming-to-earth-again-what-if",
        "far-away-in-the-depths-of-my-spirit-toni", "there-is-never-a-day-so-dreary-there-is",
        "all-for-jesus-all-for-jesus-all-my-being", "another-year-is-dawning",
        "blessing-and-honor-and-glory-and-power", "hark-tis-the-shepherds-voice-i-hear",
        "christ-is-coming-let-creation-bid-her-gr", "have-you-any-room-for-jesus-he-who-bore",
        "how-bright-appears-the-morningstar-w-mer", "i-know-that-my-redeemer-liveth-and-on",
        "when-i-saw-the-cleansing-fountain", "it-may-not-be-on-the-mountains-height",
        "it-may-be-in-the-valley-where-countless", "i-have-a-song-that-jesus-gave-me",
        "in-thee-is-gladness-amid-all-sadness", "you-have-longed-for-sweet-peace",
        "ive-a-home-prepared-where-the-saints", "if-you-are-tired-of-the-load-of-your-sin",
        "lord-jesus-christ-be-present-now", "when-my-lifework-is-ended-and-i-cross",
        "open-now-thy-gates-of-beauty-zion", "praise-the-lord-his-glories-show", "all-my-life-i-had-a-longing",
        "strengthen-for-service-lord-the-hands", "o-spread-the-tidings-round", "the-sands-of-time-are-sinking",
        "theres-a-song-in-the-air-theres-a-star", "we-are-climbing-jacobs-ladder-we-are-cli",
        "we-are-often-tossed-and-driven-on-the", "when-he-cometh-when-he-cometh",
        "ye-choirs-of-new-jerusalem-your-sweetest", "a-great-and-mighty-wonder", "is-there-a-heart-oerbound-by-sorrow",
        "and-now-o-father-mindful-of-the-love", "at-even-ere-the-sun-was-set",
        "at-the-cross-her-station-keeping-stood", "sinners-jesus-will-receive", "day-is-dying-in-the-west-heaven-is",
        "eternal-ruler-of-the-ceaseless-round", "from-every-stormy-wind-that-blows",
        "god-of-our-life-through-all-the-circling", "god-be-merciful-to-me-on-thy-grace",
        "great-god-of-wonders-all-thy-ways", "it-is-a-thing-most-wonderful", "just-when-i-need-him-jesus-is-near-just",
        "let-saints-below-in-concert-sing", "not-all-the-blood-of-beasts", "now-my-tongue-the-mystery-telling-of-the",
        "free-from-the-law-o-happy-condition", "ring-the-bells-of-heaven-there-is-joy-to",
        "savior-lead-me-lest-i-stray", "savior-more-than-life-to-me", "shepherd-of-souls-refresh-and-bless",
        "sound-the-battle-cry-see-the-foe-is", "unto-the-hills-around-do-i-lift-up-my-lo",
        "christ-has-for-sin-atonement-made", "whosoever-heareth-shout-shout-the-sound",
        "lift-up-your-hearts-we-lift-them-lord-to", "almost-persuaded-now-to-believe-almost-p",
        "be-present-at-our-table-lord", "begin-my-tongue-some-heavenly-theme", "sowing-in-the-morning-sowing-seeds",
        "christ-the-life-of-all-the-living", "hover-oer-me-holy-spirit", "glory-be-to-god-the-father-glory-be-to",
        "tis-the-grandest-theme-through-the-ages-", "so-precious-is-jesus-my-savior-my-king",
        "here-is-love-vast-as-the-ocean", "jesu-joy-of-mans-desiring", "jesus-bids-us-shine-with-a-pure-clear-li",
        "if-the-world-from-you-withhold-of-its-si", "brightly-beams-our-fathers-mercy", "lights-abode-celestial-salem",
        "ive-a-message-from-the-lord-hallelujah", "my-god-and-is-thy-table-spread", "o-god-of-earth-and-altar",
        "o-my-soul-bless-god-the-father-all-withi", "o-sacred-head-surrounded-by-crown-of-pie",
        "safe-in-the-arms-of-jesus", "i-wandered-in-the-shades-of-night", "are-you-weary-are-you-heavyhearted",
        "theres-a-royal-banner-given-for-display", "thy-kingdom-come-on-bended-knee",
        "thy-kingdom-come-o-god-thy-reign", "christ-our-redeemer-died-on-the-cross",
        "work-for-the-night-is-coming-work-throug", "ye-servants-of-the-lord-each-in-your-off",
        "bright-the-vision-that-delighted", "come-labor-on", "come-let-us-all-unite-to-sing-god-is-lov",
        "come-thou-holy-spirit-come", "come-ye-faithful-raise-an-anthem", "earth-has-many-a-noble-city",
        "lord-i-hear-of-showers-of-blessing", "down-in-the-valley-with-my-savior-i-woul",
        "from-glory-to-glory-advancing", "hark-my-soul-it-is-the-lord", "here-at-thy-table-lord-this-sacred-hour",
        "how-blest-is-he-whose-trespass", "i-to-the-hills-will-lift-mine-eyes-from", "in-the-hour-of-trial",
        "jesus-is-the-sweetest-name-i-know", "jesus-good-above-all-other", "lord-of-our-life-and-god-of-our-salva",
        "lord-keep-us-steadfast-in-your-word", "father-in-whom-we-live", "my-god-accept-my-heart-this-day",
        "o-god-unseen-yet-ever-near", "o-holy-spirit-enter-in", "o-holy-spirit-lord-of-grace",
        "only-believe-only-believe", "our-blest-redeemer-ere-he-breathed", "revive-thy-work-o-lord-thy-mighty-arm",
        "some-day-the-silver-cord-will-break-cros", "savior-teach-me-day-by-day",
        "ten-thousand-times-ten-thousand-in-spark", "far-and-near-the-fields-are-teeming",
        "my-soul-in-sad-exile-was-out-on", "though-your-sins-be-as-scarlet-crosby",
        "through-the-love-of-god-our-savior", "throw-out-the-life-line-across-the-dark-", "we-love-the-place-o-god",
        "i-was-once-a-sinner-but-i-came", "abide-o-dearest-jesus", "awake-my-soul-stretch-every-nerve",
        "be-thou-my-guardian-and-my-guide", "beams-of-heaven-as-i-go", "behold-the-great-creator-makes",
        "how-i-praise-thee-precious-savior", "city-of-god-how-broad-and-far", "come-let-us-sing-of-a-wonderful-love",
        "drop-drop-slow-tears", "in-the-resurrection-morning-when-the-tru", "happy-are-they-they-that-love-god",
        "happy-the-home-when-god-is-there-and-lov", "hark-the-voice-of-love-and-mercy",
        "i-am-so-happy-in-christ-today", "this-god-is-the-god-we-adore", "jesus-still-lead-on",
        "love-of-the-father-love-of-god-the-son", "is-your-life-a-channel-of-blessing",
        "most-glorious-lord-of-life-that-on-this", "my-latest-sun-is-sinking-fast", "my-soul-be-on-thy-guard",
        "in-the-land-of-fadeless-day", "not-unto-us-o-lord-of-heaven", "now-on-land-and-sea-descending",
        "o-morning-star-how-fair-and-bright-you-s", "o-thou-joyful-o-thou-wonderful", "o-food-of-men-wayfaring",
        "o-listen-to-our-wondrous-story-counted", "o-strength-and-stay-upholding-all-creati",
        "o-that-i-had-a-thousand-voices-to-praise", "put-thou-thy-trust-in-god", "rejoice-o-land-in-god-thy-might",
        "remember-not-o-god", "safely-through-another-week", "sing-with-all-the-sons-of-glory",
        "trying-to-walk-in-the-steps-of-the-savio", "teach-me-o-lord-thy-way-of-truth",
        "the-whole-world-was-lost-in-the-darkness", "there-were-ninety-and-nine-that-safely",
        "the-son-of-god-goes-forth-to-war", "the-duteous-day-now-closeth", "this-day-at-thy-creating-word",
        "throned-upon-the-awful-tree", "wake-o-wake-with-tidings-thrilling",
        "o-land-of-rest-for-thee-i-sigh-when-will", "where-is-this-stupendous-stranger",
        "when-jesus-comes-to-reward-his-servants", "with-grateful-heart-my-thanks-i-bring",
        "yesterday-today-forever-jesus-is-the",
        // PLS-986: the 77 held back at first, each charted from a score of the tune the list names (two from the page tune that fits).
        "come-gracious-spirit-heavenly-dove-with", "depth-of-mercy-can-there-be", "father-hear-the-prayer-we-offer-not-for",
        "for-the-bread-which-thou-hast-broken", "jesus-lives-thy-terrors-now", "lord-teach-us-how-to-pray-aright",
        "my-god-i-love-thee-not-because", "son-of-god-eternal-savior", "draw-nigh-and-take-the-body-of-the-lord",
        "give-me-the-wings-of-faith-to-rise", "god-of-mercy-god-of-grace-show-the", "jesus-whereer-thy-people-meet",
        "lord-of-all-being-throned-afar", "o-love-of-god-how-strong-and-true", "almighty-god-thy-word-is-cast", "author-of-life-divine",
        "all-praise-to-him-who-reigns-above-in-ma", "bread-of-heaven-on-thee-we-feed", "father-i-stretch-my-hands-to-thee-no-oth",
        "great-god-we-sing-that-mighty-hand", "im-not-ashamed-to-own-my-lord", "o-god-of-love-o-king-of-peace",
        "lord-who-at-thy-first-eucharist-didst-pr", "o-wondrous-type-o-vision-fair", "see-the-conqueror-mounts-in-triumph",
        "that-man-is-blest-who-fearing-god", "the-lord-will-come-and-not-be-slow", "the-royal-banners-forward-go",
        "there-is-a-land-of-pure-delight-where-sa", "who-are-these-like-stars-appearing-those", "approach-my-soul-the-mercy-seat",
        "come-my-soul-thy-suit-prepare", "how-bright-these-glorious-spirits-shine", "loving-shepherd-of-thy-sheep",
        "tis-not-that-i-did-choose-thee", "o-spirit-of-the-living-god-in-all-thy-pl", "o-dearest-lord-thy-sacred-head",
        "praise-to-god-immortal-praise-for-the-lo", "shepherd-of-tender-youth", "the-advent-of-our-king-our-prayers-must",
        "a-parting-hymn-we-sing", "come-holy-ghost-creator-blest", "firmly-i-believe-and-truly", "god-who-made-the-earth-the-air-the-sky-t",
        "i-would-be-true-for-there-are-those", "in-our-day-of-thanksgiving-one-psalm", "jesus-lord-we-look-to-thee",
        "ive-seen-the-lightning-flashing", "our-children-lord-in-faith-and-prayer", "to-thee-o-lord-our-hearts-we-raise",
        "watchman-tell-us-of-the-night", "we-rest-on-thee-our-shield-and-our-defen", "welcome-happy-morning-age-to-age-shall-s",
        "bless-thou-the-gifts-our-hands-have", "blessed-city-heavenly-salem-vision-dear", "father-lead-me-day-by-day",
        "from-east-to-west-from-shore-to-shore", "go-labor-on-spend-and-be-spent", "grace-tis-a-charming-sound",
        "hail-to-the-lord-who-comes", "jesu-grant-me-this-i-pray", "let-thy-blood-in-mercy-poured",
        "master-speak-thy-servant-heareth-waiting", "o-bless-the-lord-my-soul-let-all-within", "spirit-of-mercy-truth-and-love",
        "sweet-is-the-work-my-god-my-king", "this-child-we-dedicate-to-thee", "we-give-immortal-praise", "with-joy-we-meditate-the-grace",
        "teach-me-my-god-and-king-in-all-thi", "through-the-night-of-doubt-and-sorrow", "to-the-name-that-brings-salvation",
        "be-known-to-us-in-breaking-bread", "for-all-thy-saints-o-lord", "god-is-my-strong-salvation", "jesus-came-the-heavens-adoring",
        "my-song-forever-shall-record",
    ]
    /// Batch 4 of PLS-708's list (status B: the hymnals' credits agreed, a second source still to confirm): 87 of its 215 songs. Each is here
    /// because its Cyber Hymnal page prints the same text with its writers and translator, a second source dates each of them and the tune's
    /// composer to 1955 or earlier (a traditional or anonymous tune, or a text with no writer to date, passes on a publication date of 1930 or
    /// earlier), and the words, tune and harmony were published by 1930. Each chart was written from a printed score of the tune the list names
    /// (two hymns whose list entry is a first line keep the page's tune): 22 in PLS-723, 37 in PLS-1022 that PLS-723 had left out only for
    /// their charts, and 5 in PLS-1026 that PLS-1022 had not charted yet. The last 23 are from PLS-985, of the 58 the list found no Cyber
    /// Hymnal page for: their text comes from a Cyber Hymnal page under another title or first line, or from a printing by 1930. docs/PRD.md
    /// says how, and how the others were left out.
    private let batch4: [String] = [
        "have-mercy-on-us-god-most-high", "o-love-divine-what-hast-thou-done", "now-the-light-has-gone-away", "jesus-with-thy-church-abide",
        "we-sing-the-praise-of-him-who-died", "praise-we-the-lord-this-day", "thou-hidden-source-of-calm-repose", "thine-forever-god-of-love",
        "how-sweet-how-heavenly-is-the-sight", "come-dearest-lord-descend-and-dwell", "sweet-the-moments-rich-in-blessing",
        "thou-art-the-christ-o-lord", "lord-god-the-holy-ghost", "o-the-bitter-shame-and-sorrow", "father-of-peace-and-god-of-love",
        "a-little-child-the-savior-came", "awake-my-soul-in-joyful-lays", "god-who-madest-earth-and-heaven-darknes",
        "father-of-everlasting-grace-thy-goodness", "i-need-thee-precious-jesus-for-i-am-full", "i-think-when-i-read-that-sweet-story-of",
        "lord-while-for-all-mankind-we-pray",
        "captains-of-the-saintly-band", "the-king-shall-come-when-morning-dawns", "spirit-divine-attend-our-prayers", "all-my-hope-on-god-is-founded",
        "o-god-thou-faithful-god", "comfort-comfort-now-my-people", "call-jehovah-thy-salvation", "before-jehovahs-awful-throne",
        "come-holy-ghost-our-hearts-inspire-let-u", "when-in-the-hour-of-utmost-need", "o-god-of-bethel-by-whose-hand",
        "lo-what-a-glorious-sight-appears", "creator-spirit-by-whose-aid", "i-hunger-and-i-thirst", "how-shall-i-sing-that-majesty",
        "come-o-thou-traveller-unknown", "spread-o-spread-thou-mighty-winkworth", "praise-ye-the-lord-tis-good-to-raise",
        "captain-of-israels-host-and-guide", "god-is-the-refuge-of-his-saints-when-sto", "lord-i-have-made-thy-word-my-choice",
        "blest-are-the-humble-souls-that-see", "lamp-of-our-feet-whereby-we-trace", "jesus-these-eyes-have-never-seen",
        "may-the-grace-of-christ-our-savior-newto", "o-christ-our-true-and-only-light", "the-eternal-gates-lift-up-their-heads",
        "early-my-god-without-delay", "all-praise-to-our-redeeming-lord", "how-shall-the-young-secure-their-hearts",
        "the-lord-is-king-lift-up-thy-voice", "my-shepherd-will-supply-my-need", "the-lord-my-shepherd-is-i-shall-be-well-",
        "ye-gates-lift-up-your-heads-on-high", "thy-broken-body-gracious-lord", "o-holy-spirit-grant-us-grace-that-we",
        "jesus-my-lord-my-god-my-all-hear-me-bles",
        "jesus-the-name-high-over-all-in-hell-or", "the-heavens-declare-thy-glory-the-firm", "lord-be-thy-word-my-rule",
        "let-all-the-world-in-every-corner-sing", "what-various-hindrances-we-meet",
        "in-loving-kindness-jesus-came", "hark-a-thrilling-voice-is-sounding", "blessed-jesus-here-we-stand", "o-now-i-see-the-crimson-wave",
        "before-the-lord-we-bow", "jesus-in-thy-dying-woes", "o-that-the-lord-would-guide-my-ways", "yea-as-i-live-jehovah-saith-i-would-not-",
        "jesus-united-by-thy-grace", "lord-to-thee-i-make-confession", "o-rejoice-ye-christians-loudly",
        "o-brother-man-fold-to-thy-heart-thy-brot", "alleluia-alleluia-let-the-holy-anthem-ri", "jesus-the-loving-shepherd",
        "lullay-thou-little-tiny-child", "oft-in-danger-oft-in-woe", "the-spirit-breathes-upon-the-word", "jesus-my-highest-treasure",
        "love-god-with-all-your-soul-and-strength", "shall-we-not-love-thee-mother-dear", "her-virgin-eyes-saw-god-incarnate-born",
        "i-leave-all-things-to-gods-direction-he", "draw-us-to-thee-for-then-shall-we-walk",
    ]
    /// Never bundled: held (Thine Is the Glory until its 1930 printing is confirmed; Good Christians All, Rejoice and Sing, free from 1 January 2027, until a page
    /// that prints Alington's own words is read), not free, or batch 4 hymns left out
    /// for a different page text, an altered psalter text, an unnamed editor, a list tune composer with no confirmed lifespan, or a chart that
    /// could not be written from a printed score of the list tune.
    private let leftOut: [String] = [
        "thine-glory", "thine-is-the-glory-risen-conquering", "god-is-our-refuge-and-our-strength-our-e",
        "now-blessed-be-the-lord-our-god-the-god", "holy-ghost-dispel-our-sadness", "let-earth-and-heaven-agree-angels-and",
        "o-sing-a-new-song-to-the-lord-for-marvel",
        "faithfulness", "how-great", "rugged-cross", "be-still", "turn-eyes", "wonderful-grace",
        "living-for-jesus", "precious-memories", "love-of-god", "hold-me-fast", "before-throne", "chains-gone",
        "cornerstone", "townend-shepherd", "wonderful-cross", "glorious-day", "lord-of-dance", "happy-day",
        "fly-away", "he-lives", "spirit-living", "precious-lord", "closer-walk", "morning-broken",
        "wonder-wander", "drummer-boy", "seek-first", "give-thanks", "father-adore", "little-light",
        "kumbaya", "decided",
        // PLS-726: the 16 of the 26 popular songs that stay out. Failing or undated: I Have Decided, Alleluia, I Want Jesus to Walk with Me, Kyrie, Lord Have Mercy, Lamb of God, Dona Nobis Pacem, King of Kings, Rejoice in the Lord Always, Amen (no dated printing or a modern writer or translation); held for a later check: The Love of God (1919 printing unverified), Blessed Quietness (tune writer's death unknown), God Is Love, Come My Way; held to 2029: Sussex Carol; Every Time I Feel the Spirit (melody not matched to its 1907 printing).
        "i-have-decided-to-follow-jesus", "alleluia", "i-want-jesus-to-walk-with-me",
        "kyrie-eleison-christe-eleison", "lord-have-mercy-christ-have-mercy-kyrie", "lamb-of-god-you-take-away-the-sin-of-the",
        "dona-nobis-pacem-canon", "king-of-kings-and-lord-of-lords-glory", "rejoice-in-the-lord-always-and-again-i-s",
        "amens", "joys-are-flowing-like-a-river", "come-my-way-my-truth-my-life",
        "on-christmas-night-all-christians-sing", "upon-the-mountain-when-my-lord-spoke", "god-is-love-let-heaven-adore-him",
        "the-love-of-god-is-greater-far",
        // Batch 4: Behold the Throne of Grace, whose list tune composer has no confirmed lifespan.
        "behold-the-throne-of-grace",
        "good-christians-all-rejoice-and-sing",
        // Batch 4 hymns left out for their charts: the list tune does not fit the words, is plainsong, or has no harmony printed by 1930 or no
        // confirmed composer. docs/songbook-batch4-decisions.json gives each one's reason.
        "sing-to-the-lord-of-harvest", "my-heart-is-full-of-christ-and-longs", "if-god-himself-be-for-me-i-may-a-host",
        "what-shall-i-do-my-god-to-love", "sing-my-tongue-the-saviors-glory-of-his", "one-sweetly-solemn-thought",
        "nature-with-open-volume-stands", "come-away-to-the-skies", "let-every-heart-rejoice-and-sing-let-cho",
        "i-asked-the-lord-that-i-might-grow", "lo-round-the-throne-a-glorious-band", "o-saving-victim-opening-wide",
        "the-lord-ascendeth-up-on-high", "eternal-light-eternal-light",
        // Batch 4: no page ties the composer Isaac Smith to FALCON STREET, and the text of Hail, Gladdening Light is a reworking by an unnamed hand.
        "and-are-we-yet-alive", "hail-gladdening-light-of-his-pure-glory-",
        // PLS-985: the 35 of the 58 batch 4 hymns with no Cyber Hymnal page that stay out - a different or altered text, a text not printed by
        // 1930, a duplicate of a bundled song, a tune that cannot carry the words, or a chart not written yet. The decisions file gives each reason.
        "as-jacob-with-travel-was-weary-one-day", "thy-life-was-given-for-me", "beautiful-savior-king-of-creation",
        "now-to-him-who-loved-us-gave-us", "in-full-and-glad-surrender", "virgin-born-we-bow-before-thee",
        "soul-of-my-savior-sanctify-my-breast", "i-joyed-when-to-the-house-of-god", "come-thou-everlasting-spirit", "to-thy-temple-i-repair",
        "how-happy-are-they-who-their-savior-obey", "morning-star-o-cheering-sight", "open-lord-mine-inward-ear",
        "i-am-content-my-jesus-liveth-still", "give-rest-o-christ", "o-most-merciful-o-most-bountiful", "lead-me-lord-lead-me-in-thy-right",
        "when-jesus-wept-the-falling-tear", "jesus-we-thus-obey", "sweet-sacrament-divine", "i-have-the-joy-joy-joy-joy-down-in-my-h",
        "hail-this-joyful-days-return", "rejoice-my-heart-be-glad-and-sing", "to-god-with-the-lamb-and-the-dove",
        "awake-arise-lift-up-your-voice", "arise-o-christian-people", "baptized-into-thy-name-most-holy", "god-the-father-be-our-stay",
        "earth-and-heaven-repeat-the-cry", "spirit-working-in-creation", "grant-us-lord-the-grace-of-giving",
        "at-evening-when-the-sun-had-set", "christ-be-with-me-christ-within-me", "jesus-my-great-high-priest",
        "hail-the-blest-morn-see-the-great-mediat",
    ]
    /// PLS-725, PLS-708's task 6: the songs whose last writer died in 1956 or whose first printing is 1931, free from 1 January 2027 (life plus 70
    /// years in the EU, 95 years from publication in the United States). Lift High the Cross (Newbolt d. 1956, 1916), At Calvary (Newell d. 1956, 1895),
    /// One Day and Is It the Crowning Day? (the tune's writer Charles H. Marsh d. 1956; 1910 and 1911) and Lord of All Hopefulness (Struther d. 1953,
    /// printed in 1931). docs/PRD.md says where each one's words and chart came from.
    private let free2027: [String] = [
        "lift-high", "years-i-spent-in-vanity-and-pride", "one-day", "jesus-may-come-today-glad-day", "hopefulness",
    ]
    private var added123: Set<String> { Set(batch1 + batch2 + settled + batch3 + batch4 + free2027) }
    private var library: [Song] { StarterLibrary.songs }

    func testEveryApprovedSongIsBundledOnceAndNoOtherIsAdded() {
        XCTAssertEqual(approved.count, 109)
        XCTAssertEqual(batch1.count, 290)
        XCTAssertEqual(Set(batch1).count, batch1.count, "no batch 1 id repeats")
        XCTAssertEqual(settled.count, 10)
        XCTAssertEqual(batch2.count, 292)
        XCTAssertEqual(Set(batch2).count, batch2.count, "no batch 2 id repeats")
        XCTAssertTrue(Set(batch2).isDisjoint(with: batch1 + batch3), "no id is in two batches")
        XCTAssertEqual(batch3.count, 389)
        XCTAssertEqual(Set(batch3).count, batch3.count, "no batch 3 id repeats")
        XCTAssertEqual(batch4.count, 87)
        XCTAssertEqual(Set(batch4).count, batch4.count, "no batch 4 id repeats")
        XCTAssertTrue(Set(batch4).isDisjoint(with: batch1 + batch2 + settled + batch3), "no id is in two batches")
        XCTAssertEqual(free2027.count, 5)
        XCTAssertTrue(Set(free2027).isDisjoint(with: batch1 + batch2 + settled + batch3 + batch4), "no id is in two batches")
        XCTAssertEqual(library.map(\.id).sorted(), (approved + batch1 + batch2 + settled + batch3 + batch4 + free2027).sorted())
        XCTAssertEqual(Set(SampleGroup.bundled.map(\.id)).count, SampleGroup.bundled.count, "no id repeats across the eight retired songs and the library")
    }

    /// PLS-708's spec: every batch 1 to 4 song is public domain, names a tune or a composer after "Music: " (no year: the list's years are
    /// printing years, some after the composer died), and its chart opens on words.
    func testEveryBatch1To4SongNamesATuneOrComposerAndStartsWithItsWords() {
        let added = library.filter { added123.contains($0.id) }
        XCTAssertEqual(added.count, batch1.count + batch2.count + settled.count + batch3.count + batch4.count + free2027.count)
        for song in added {
            XCTAssertFalse(song.isOpenLicence, song.id)
            let parts = song.credits[0].components(separatedBy: " · Music: ")
            XCTAssertEqual(parts.count, 2, "\(song.id): credit names words and music")
            XCTAssertTrue(parts[0].hasPrefix("Words: "), song.id)
            let tune = parts.last ?? ""
            XCTAssertTrue(
                tune.count >= 4 && !tune.contains("[") && !tune.hasSuffix(")"), "\(song.id): music credit \"\(tune)\" is a tune or composer, with no year")
            let first = song.chart.sections.first?.lines.first
            XCTAssertFalse((first?.lyrics ?? "").trimmingCharacters(in: .whitespaces).isEmpty, "\(song.id): the chart opens on words")
        }
    }

    /// In compound time the tempo counts dotted quarters (`Meter.isCompound`), so a hymn sung at a walking pace sits near 60 there; a
    /// quarter-note value such as 100 would play the click about 1.5 times too fast. In 2/2 and 3/2 the click plays one beat per numerator
    /// unit, so the tempo counts half notes and the same value would play twice too fast. 75 is above every sensible hymn tempo in either.
    /// Batches 1 to 4 only: 75 is a ceiling for hymns. A contemporary song in compound time, such as Where You Lead, is correctly marked above it (93 dotted quarters).
    func testCompoundAndHalfNoteTimeSongsCountTheirTempoInTheirBeat() {
        for song in library where added123.contains(song.id) && (Meter(time: song.time).isCompound || Meter(time: song.time).denominator == 2) {
            XCTAssertLessThanOrEqual(song.bpm, 75, "\(song.id): \(song.time) at \(song.bpm) BPM is set in quarter notes")
        }
    }

    func testTheHeldAndTheNotFreeSongsAreLeftOut() {
        let ids = Set(SampleGroup.bundled.map(\.id))
        for id in leftOut { XCTAssertFalse(ids.contains(id), "\(id) must not be bundled") }
    }

    func testEverySongIsAStarterWithChordsOnEveryLineAndADiagramForEveryChord() {
        let shapes = ChordShapes.shared
        for song in library {
            XCTAssertTrue(song.starter, song.id)
            XCTAssertFalse(song.title.isEmpty || song.artist.isEmpty, song.id)
            XCTAssertNotNil(Note.parse(song.key.hasSuffix("m") ? String(song.key.dropLast()) : song.key), "\(song.id): key \(song.key)")
            let lines = song.chart.sections.flatMap(\.lines)
            XCTAssertGreaterThanOrEqual(lines.count, 4, "\(song.id) has its words")
            XCTAssertTrue(lines.allSatisfy(\.hasChords), "\(song.id): a line has no chord")
            XCTAssertTrue(song.chart.sections.allSatisfy { !$0.lines.isEmpty || $0.repeatOf != nil }, song.id)
            // The chart writes its chords in ChordPro's spelling ("Eb") and the song names its key as the Key button does ("E♭").
            XCTAssertTrue(song.chart.chords.contains { Chord.parse($0)?.name() == song.key }, "\(song.id) uses its own key chord \(song.key)")
            for chord in song.chart.chords {
                let name = ChordDisplay(writtenKey: song.key, key: song.key).name(for: chord)
                XCTAssertFalse(shapes.shapes(forName: name).isEmpty, "\(song.id): \(chord) has no diagram")
            }
        }
    }

    func testPublicDomainSongsCarryTheirCreditAndTheStarterLine() {
        for song in library where !song.isOpenLicence {
            XCTAssertEqual(song.credits.first(where: { $0.hasPrefix("Public domain") }), "Public domain · Songbook", song.id)
            XCTAssertFalse(song.credits.first?.contains("(d. ") ?? true, "\(song.id): credits carry no death dates")
        }
    }

    /// The writer\'s own title: the library adds a note to "Precious Lord (not Dorsey\'s song)" so it is not mistaken for Dorsey\'s hymn.
    private func writersTitle(_ song: Song) -> String { song.id == "pilato-precious" ? "Precious Lord" : song.title }

    /// CC BY asks for the writer, the title, the licence name with its link, and a note that the chart is an adaptation. The version
    /// each song is licensed under is typed here, from its source: Pilato's repository says 3.0, Keith T Hopkins's page says 4.0.
    func testEveryCreativeCommonsSongShowsItsRequiredCreditLine() {
        let open = library.filter(\.isOpenLicence)
        XCTAssertEqual(open.count, 14)
        let licence = { (version: String) in (name: "CC BY \(version)", link: "https://creativecommons.org/licenses/by/\(version)/") }
        for song in open {
            let isHopkins = song.id == "hopkins-here-i-am"
            XCTAssertTrue(isHopkins || song.id.hasPrefix("pilato-"), song.id)
            let version = licence(isHopkins ? "4.0" : "3.0")
            XCTAssertEqual(song.credits.count, 3, song.id)
            XCTAssertTrue(song.credits[0].contains(isHopkins ? "Keith T Hopkins" : "Pilato"), "\(song.id): writer named")
            XCTAssertTrue(
                song.credits[1].contains("\u{201C}\(writersTitle(song))\u{201D}") && song.credits[1].contains(version.name)
                    && song.credits[1].contains(version.link), "\(song.id): title, licence and link")
            XCTAssertTrue(song.credits[2].hasPrefix("Chart adapted for PraiseLineup"), "\(song.id): adaptation note")
        }
    }

    /// CC BY 4.0 section 3(a)(1)(A) asks to keep the copyright notice the writer supplies, and where practical a link to the source.
    func testHereIAmKeepsItsWritersCopyrightNoticeAndSourceLink() throws {
        let credit = try XCTUnwrap(library.first { $0.id == "hopkins-here-i-am" }).credits[1]
        XCTAssertTrue(credit.contains("© 2002 Keith T Hopkins"))
        XCTAssertTrue(credit.contains("https://worshipcommons.org/songs/here-i-am-A-wDXmIW9VI/"))
    }

    /// CC BY 4.0 is a new licence for the Songbook: its link is recognised, and the song shares as text with the 4.0 credit line.
    func testACcBy40SongSharesAsTextWithItsLicenceLine() throws {
        let song = try XCTUnwrap(library.first { $0.id == "hopkins-here-i-am" })
        XCTAssertTrue(song.isOpenLicence)
        XCTAssertTrue(song.sharedText.hasPrefix("Here I Am\nKeith T Hopkins\n"))
        XCTAssertTrue(song.sharedText.contains("CC BY 4.0 · https://creativecommons.org/licenses/by/4.0/"))
        XCTAssertFalse(song.sharedText.contains("CC BY 3.0"))
    }

    /// The licence forbids locking a song away, so an openly licensed song can be shared as text with its chords and credits.
    func testAnOpenlyLicensedSongSharesAsTextWithChordsAndCredits() throws {
        let song = try XCTUnwrap(library.first { $0.id == "pilato-home" })
        XCTAssertTrue(song.isOpenLicence)
        XCTAssertTrue(song.sharedText.hasPrefix("Home\n"))
        XCTAssertTrue(song.sharedText.contains(song.chordPro))
        XCTAssertTrue(song.sharedText.contains("CC BY 3.0"))
        XCTAssertFalse(try XCTUnwrap(library.first { $0.id == "mighty-fortress" }).isOpenLicence)
    }

    /// The free version only (PLS-341's conditions): each of these protected additions must be absent from the chart.
    func testTheFreeVersionLeavesOutTheProtectedAdditions() throws {
        func text(_ id: String) throws -> String {
            try XCTUnwrap(library.first { $0.id == id }).chordPro.replacingOccurrences(of: "\\[[^\\]]*\\]", with: "", options: .regularExpression)
        }
        XCTAssertFalse(try text("jesus-paid").contains("paid my debt"), "the 2006 bridge")
        XCTAssertFalse(try text("keep-singing").contains("tyrants"), "Doris Plenn's verse")
        XCTAssertFalse(try text("keep-singing").lowercased().contains("since love is lord"), "Doris Plenn's wording of verse 2")
        XCTAssertFalse(try text("fathers-world").contains("Crawford"), "the 1972 verse")
        XCTAssertFalse(try text("joyful").lowercased().contains("alleluia, alleluia"), "no added chorus")
        XCTAssertFalse(try text("when-i-survey").contains("Oh the wonderful cross"), "Tomlin's chorus")
        XCTAssertFalse(try text("solid-rock").contains("Christ alone"), "Hillsong's chorus")
    }

    /// Fault on main: Dearest Jesu, We Are Here was keyed E minor and its lines opened on B7, but its tune LIEBSTER JESU is in G major. The
    /// chords are typed from the four parts of the score its Cyber Hymnal page links (Ahle, 1664, in G): one on each strong beat, and on the
    /// held note that closes a line the chord leading into its last one (D after the Dsus4, D7 after the Am7). Every verse carries them on the
    /// same syllables.
    func testDearestJesuWeAreHereFollowsItsLiebsterJesuScoreInG() throws {
        let song = try XCTUnwrap(library.first { $0.id == "dearest-jesu-we-are-here" })
        XCTAssertEqual(song.key, "G")
        let score = [
            ["G", "D", "G", "D"],
            ["Em", "C", "Am", "D", "G"],
            ["G", "D", "G", "D"],
            ["Em", "C", "Am", "D7", "G"],
            ["G", "Em", "G", "D"],
            ["G", "D", "Am", "D", "G"],
        ]
        XCTAssertEqual(song.chart.sections.map(\.label), ["Verse 1", "Verse 2", "Verse 3"])
        for verse in song.chart.sections {
            XCTAssertEqual(verse.lines.map { $0.segments.compactMap(\.chord) }, score, verse.label ?? "")
        }
    }

    /// Fault on main: these 24 batch 3 charts were keyed in a minor key, but each tune, in the score its Cyber Hymnal page links, is in that
    /// key's relative major. The key and the first line's chords are typed from each score's four parts: one chord on each strong beat, and on
    /// the notes that close a line the chord leading into its last one. St. Catherine's score is in F; Faith of Our Mothers takes it a tone
    /// up, to G, the relative major of the E minor it was keyed in. The key is spelled as the Key button names it (E♭), the chords as
    /// ChordPro writes them (Eb).
    func testBatch3ChartsKeyedMinorFollowTheirTunesScoresInTheRelativeMajor() throws {
        let scores: [String: (key: String, firstLine: [String])] = [
            "a-brighter-dawn-is-breaking": ("A", ["A", "E", "A"]),  // NUN LASST UNS GOTT DEM HERREN
            "in-his-temple-now-behold-him": ("G", ["G", "C", "D", "D7"]),  // WESTMINSTER ABBEY
            "jesus-refuge-of-the-weary": ("G", ["G", "C", "Dsus4", "D"]),  // O DU LIEBE MEINER LIEBE
            "lord-you-love-the-cheerful-giver": ("B♭", ["Bb", "Eb", "Bb", "F7", "Bb"]),  // BEECHER
            "o-savior-precious-savior": ("D", ["D", "G", "A7", "D"]),  // EWING
            "round-me-falls-the-night": ("G", ["G", "D", "Em", "G", "D", "G"]),  // SEELENBRÄUTIGAM
            "still-still-with-thee": ("E♭", ["Eb", "Bb7", "Cm7", "F7", "Dm7", "Eb", "Bb"]),  // CONSOLATION (Mendelssohn)
            "pray-that-jerusalem-may-have": ("F", ["F", "Eb", "Dm", "Am", "C"]),  // YORK
            "softly-now-the-light-of-day": ("F", ["F", "Bb", "Fdim7", "F", "C"]),  // SEYMOUR
            "amidst-us-our-beloved-stands": ("F", ["F", "Gm", "C", "F"]),  // HAMBURG
            "exalt-the-lord-his-praise-proclaim": ("A♭", ["Ab", "Eb", "Ab", "Bbm", "Eb"]),  // CREATION
            "giver-of-the-perfect-gift": ("E♭", ["Eb", "Cm", "Ab", "F7", "Bb"]),  // WIGAN (Graham)
            "he-sat-to-watch-oer-customs-paid": ("A", ["A", "D", "Bm", "C#", "F#m"]),  // BRESLAU
            "let-the-song-go-round-the-earth": ("C", ["C", "F", "G7", "C"]),  // its own tune (Stock)
            "o-thou-that-hearst-when-sinners-cry": ("F", ["F", "Gm", "C", "F"]),  // HAMBURG
            "renew-me-o-eternal-light": ("A", ["A", "D", "Bm", "C#", "F#m"]),  // BRESLAU
            "spirit-of-faith-come-down": ("A", ["A", "E7", "A"]),  // BEALOTH
            "the-death-of-jesus-christ-our-lord": ("G", ["G", "Am", "D", "Em", "D"]),  // GOTTLOB, ES GEHT NUNMEHR ZU ENDE
            "the-old-account-settled-long-ago": ("A♭", ["Ab"]),  // its own tune (Graham)
            "we-would-see-jesus": ("G", ["G", "D7", "G", "D7", "G", "D7"]),  // VISIO DOMINI
            "who-at-the-door-is-standing": ("F", ["F", "Bb"]),  // its own tune
            "the-new-song": ("B♭", ["Bb"]),  // THE NEW SONG (Pierson)
            "faith-of-our-mothers": ("G", ["G", "Am", "D7", "G"]),  // ST. CATHERINE (Walton)
            "ave-maris-stella": ("E", ["E", "B", "B7", "E"]),  // AVE MARIS STELLA
        ]
        for (id, score) in scores {
            let song = try XCTUnwrap(library.first { $0.id == id }, id)
            XCTAssertEqual(song.key, score.key, id)
            let verses = song.chart.sections.filter { $0.label?.hasPrefix("Verse") ?? false }
            XCTAssertEqual(verses.first?.lines.first?.segments.compactMap(\.chord), score.firstLine, id)
            let first = verses.first?.lines.map { $0.segments.compactMap(\.chord) }
            for verse in verses {
                XCTAssertEqual(verse.lines.map { $0.segments.compactMap(\.chord) }, first, "\(id) \(verse.label ?? "")")
            }
        }
    }

    /// Fault on main: Awake and Sing the Song was keyed E minor and its lines opened on Bm and Am, but its tune ST. ETHELWALD is in a major key.
    /// The chords are typed from the four parts of the tune's first printing, Hymns Ancient and Modern (1861), no. 181, in G: each line's first
    /// note, each strong beat, and on the held note that closes a line the chord leading into it (Dsus4 resolving to D7 before the last line's
    /// close). Every one of the 14 verses carries them on the same syllables.
    func testAwakeAndSingTheSongFollowsItsStEthelwaldScoreInG() throws {
        let song = try XCTUnwrap(library.first { $0.id == "awake-and-sing-the-song" })
        XCTAssertEqual(song.key, "G")
        let score = [
            ["G", "Am", "C", "D7", "G"],
            ["G", "D", "Em", "A7", "D"],
            ["D", "C", "Em", "Am", "B"],
            ["E", "Am", "Dsus4", "D7", "G"],
        ]
        XCTAssertEqual(song.chart.sections.map(\.label), (1...14).map { "Verse \($0)" })
        for verse in song.chart.sections {
            XCTAssertEqual(verse.lines.map { $0.segments.compactMap(\.chord) }, score, verse.label ?? "")
        }
    }

    /// Fault on main: verse 2 of Round Me Falls the Night read "Let my hear Thee", a slip copied from its Cyber Hymnal page. Common Praise
    /// (2000), no. 19, has "let me hear thee softly speaking". The chords stay on the syllables the re-chart from the score put them on.
    func testRoundMeFallsTheNightVerse2AsksToHearTheeWithItsChordsInPlace() throws {
        let song = try XCTUnwrap(library.first { $0.id == "round-me-falls-the-night" })
        let verse = try XCTUnwrap(song.chart.sections.first { $0.label == "Verse 2" })
        let line = try XCTUnwrap(verse.lines.dropFirst(2).first)
        XCTAssertEqual(line.lyrics, "Let me hear Thee softly speaking;")
        XCTAssertEqual(line.segments.compactMap(\.chord), ["Em", "G", "Em", "B"])
        XCTAssertEqual(line.segments.map(\.text), ["Let me ", "hear Thee ", "softly speak", "ing;"])
    }
}
