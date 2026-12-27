/// The song of the replay: a hymn whose words are in the public domain, charted with both verses before the one chorus. The recording's lines
/// are LRCLIB's answer for a studio recording of it at 118 BPM, with the second verse moved onto the recording's bars and the chorus sung
/// again after it, as `ChordTimingTests` has them. So its timing has beats and an order the chart does not write.
enum Hymn {
    static let title = "Great Is Thy Faithfulness", artist = "Traditional"

    static let chart = """
        {title: Great Is Thy Faithfulness}
        {key: D}
        {tempo: 118}
        {time: 4/4}
        {start_of_verse: Verse 1}
        [D]Great is Thy faith[G]fulness, O God my [D]Father
        There is no [A]shadow of turning with [D]Thee
        [D]Thou changest not, Thy [G]compassions they [A]fail not
        [D]As Thou hast been [A]Thou for[D]ever will be
        {end_of_verse}
        {start_of_verse: Verse 2}
        [D]Pardon for sin and a [G]peace that en[D]dureth
        [D]Thine own dear [A]presence to cheer and to [D]guide
        [D]Strength for today and [G]bright hope for to[A]morrow
        [G]Blessings all mine, with ten thousand [D]beside
        {end_of_verse}
        {start_of_chorus: Chorus}
        [G]Great is Thy faithfulness
        [D]Great is Thy faithfulness
        [A]Morning by morning new [D]mercies I see
        [G]All I have needed Thy [D]hand hath pro[A]vided
        [G]Great is Thy faith[D]fulness, Lord, un[A]to [D]me
        {end_of_chorus}
        """

    static let recordingsOrder = ["Verse 1", "Chorus", "Verse 2", "Chorus"]

    static let lrc = """
        [00:08.88]Great is Thy faithfulness, O God my Father
        [00:17.30]There is no shadow of turning with Thee
        [00:25.48]Thou changest not, Thy compassions they fail not
        [00:33.69]As Thou hast been Thou forever will be
        [00:41.85]Great is Thy faithfulness
        [00:46.04]Great is Thy faithfulness
        [00:50.29]Morning by morning new mercies I see
        [00:58.44]All I have needed Thy hand hath provided
        [01:06.51]Great is Thy faithfulness, Lord, unto me
        [01:22.71]Pardon for sin and a peace that endureth
        [01:30.85]Thine own dear presence to cheer and to guide
        [01:38.98]Strength for today and bright hope for tomorrow
        [01:47.12]Blessings all mine, with ten thousand beside
        [01:55.07]Great is Thy faithfulness
        [01:59.26]Great is Thy faithfulness
        [02:03.51]Morning by morning new mercies I see
        [02:11.66]All I have needed Thy hand hath provided
        [02:19.73]Great is Thy faithfulness, Lord, unto me
        """
}
