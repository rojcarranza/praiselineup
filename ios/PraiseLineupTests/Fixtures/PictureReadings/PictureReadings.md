# Recorded picture readings

Each file holds what `PictureSheet.readLines` returned for one page of a real chord sheet, on an iPhone 18 Pro simulator with iOS 27.3.
`PictureSheetRecordedReadingTests` replays them, so the layouts are checked on computers without the sheets and stay the same when a later iOS version reads the sheets differently.

- `typed-scan-page-1.txt`: page 1 of a typed two-column sheet as the camera scan hands it over, with a large letter G in its top right corner.
- `two-column-photo.txt`: a photo of a two-column sheet with handwritten chords, whose title, one chord row and one long handwritten line reach across the gap between the columns.
- `handwritten-two-columns.txt`: a printed two-column sheet of typed words whose chords, dash runs, bars and repeat counts are written by hand, the last chord rows with the words they are played to beside them.
- `handwritten-three-columns.txt`: a printed sheet of typed words with handwritten chords, playing notes ("REPEAT 4X", "8 sec") and a third column that starts part-way down.

The first row is the page's width and height.
Every other row is one line the reader returned: its left, right, top and bottom edge, the reader's confidence, 1 when it came from a second look, then each word as `text@left,top,width,height`.
Every measure is in points of a page 612 points wide, from the top left.

The songs are under copyright, so every letter of a word is written as `x`.
Chords, section names, "Key", "Capo", "Page" and marks that hold no letter are as read.
